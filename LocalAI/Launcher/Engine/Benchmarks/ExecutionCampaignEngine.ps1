[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$WorkspaceRoot)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$script:ECWorkspace=[System.IO.Path]::GetFullPath($WorkspaceRoot)
$script:ECManifestPath=Join-Path $script:ECWorkspace 'Config\Benchmarks\ExecutionCampaign\ExecutionCampaign_v0.5.json'
$script:ECStatePath=Join-Path $script:ECWorkspace 'Launcher\State\ExecutionCampaign_v0.5.json'
$script:ECRunRoot=Join-Path $script:ECWorkspace 'Logs\Benchmarks\ExecutionCampaign'
$script:ECReviewRoot=Join-Path $script:ECRunRoot 'Reviews'
$script:ECIndexPath=Join-Path $script:ECRunRoot 'RunIndex.jsonl'
$script:ECQwenModuleRoot=Join-Path $script:ECWorkspace 'Launcher\Modules\Qwen35Inference'
$script:ECContextCache=@{}
foreach($d in @((Split-Path -Parent $script:ECStatePath),$script:ECRunRoot,$script:ECReviewRoot)){if(-not(Test-Path -LiteralPath $d -PathType Container)){New-Item -ItemType Directory -Path $d -Force|Out-Null}}
if(-not(Test-Path -LiteralPath $script:ECManifestPath -PathType Leaf)){throw 'Execution campaign manifest is missing.'}
$script:ECManifest=Get-Content -LiteralPath $script:ECManifestPath -Raw -Encoding UTF8|ConvertFrom-Json
if([int]$script:ECManifest.SchemaVersion -ne 1 -or [string]$script:ECManifest.CampaignId -ne 'LocalAI_Execution_Campaign_v0.5'){throw 'Execution campaign manifest identity/schema mismatch.'}
if([int]$script:ECManifest.ExecutionPolicy.ConcurrentGenerations -ne 1){throw 'Concurrent inference is prohibited by the campaign manifest.'}
$script:ECManifestHash=(Get-FileHash -LiteralPath $script:ECManifestPath -Algorithm SHA256).Hash.ToLowerInvariant()
$script:ECRunnerPath=$MyInvocation.MyCommand.Path
$script:ECRunnerHash=(Get-FileHash -LiteralPath $script:ECRunnerPath -Algorithm SHA256).Hash.ToLowerInvariant()
$enginePath=Join-Path $script:ECWorkspace 'Launcher\Engine\PipelineEngine.ps1'
$runtimeManagerPath=Join-Path $script:ECWorkspace 'Launcher\Modules\RuntimeManager\run.ps1'
$script:ECCeilingPath=Join-Path $script:ECWorkspace 'Launcher\Engine\Compute\TemporaryProcessorCeiling.ps1'
if(-not(Test-Path -LiteralPath $enginePath -PathType Leaf)){throw 'PipelineEngine.ps1 is missing.'}
if(-not(Test-Path -LiteralPath $runtimeManagerPath -PathType Leaf)){throw 'Runtime Manager is missing.'}
. $enginePath
. $runtimeManagerPath -WorkspaceRoot $script:ECWorkspace -ModuleRoot (Split-Path -Parent $runtimeManagerPath) -LibraryMode
if(Test-Path -LiteralPath $script:ECCeilingPath -PathType Leaf){. $script:ECCeilingPath}
$script:ECThermalPath=Join-Path $script:ECWorkspace 'Launcher\Engine\Compute\ThermalPacing.ps1'
if(-not(Test-Path -LiteralPath $script:ECThermalPath -PathType Leaf)){throw 'Workload-aware thermal pacing engine is missing.'}
. $script:ECThermalPath
$script:ECConsecutiveHeavyRuns=0
$script:ECConfig=Get-LocalAIJsonFile -Path (Join-Path $script:ECWorkspace 'Config\Launcher.json')
$script:ECBaseUrl='http://127.0.0.1:5001/v1'
if($script:ECConfig.PSObject.Properties.Name -contains 'KoboldCppPort' -and [int]$script:ECConfig.KoboldCppPort -ne 5001){$script:ECBaseUrl=('http://127.0.0.1:{0}/v1' -f [int]$script:ECConfig.KoboldCppPort)}
$script:ECApiKey=''
if($script:ECConfig.PSObject.Properties.Name -contains 'KoboldCppApiKey'){$script:ECApiKey=[string]$script:ECConfig.KoboldCppApiKey}

function Get-ECListenerPid {
    param([int]$Port)
    try {
        $listeners=@(Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction Stop)
        if($listeners.Count -gt 0){return [int]$listeners[0].OwningProcess}
    } catch {
        try {
            $rows=@(netstat.exe -ano -p tcp 2>$null | Select-String -Pattern (':'+$Port+'\s+.*LISTENING\s+(\d+)$'))
            if($rows.Count -gt 0 -and $rows[0].Matches.Count -gt 0){return [int]$rows[0].Matches[0].Groups[1].Value}
        } catch { }
    }
    return 0
}
function Assert-ECNoQwenRuntime {
    $pid8081=Get-ECListenerPid -Port 8081
    $processes=@(Get-Process -ErrorAction SilentlyContinue | Where-Object {$_.ProcessName -match '^(rustingstrata|llama-server)$'})
    if($pid8081 -gt 0 -or $processes.Count -gt 0){
        $details=@()
        if($pid8081 -gt 0){$details+=('8081 listener PID '+$pid8081)}
        foreach($p in $processes){$details+=($p.ProcessName+' PID '+$p.Id)}
        throw ('Qwen/RustingStrata runtime is active or ownership is ambiguous. No KoboldCpp/pipeline generation was started: '+($details -join '; '))
    }
}
function Assert-ECNoKoboldRuntime {
    $port=[int]([uri]$script:ECBaseUrl).Port
    $listener=Get-ECListenerPid -Port $port
    $processes=@(Get-Process -ErrorAction SilentlyContinue | Where-Object {$_.ProcessName -match '^koboldcpp(-.*)?$'})
    if($listener -gt 0 -or $processes.Count -gt 0){
        $details=@()
        if($listener -gt 0){$details+=('Kobold API listener port '+$port+' PID '+$listener)}
        foreach($p in $processes){$details+=($p.ProcessName+' PID '+$p.Id)}
        throw ('KoboldCpp runtime is active or ownership is ambiguous. No RustingStrata server was started: '+($details -join '; '))
    }
}


function Get-ECProperty {
    param($Object,[string]$Name,$Default=$null)
    if($null -eq $Object){return $Default}
    try{$p=$Object.PSObject.Properties[$Name];if($null -ne $p){return $p.Value}}catch{}
    if($Object -is [System.Collections.IDictionary]){try{if($Object.Contains($Name)){return $Object[$Name]}}catch{}}
    return $Default
}
function Get-ECHashText {
    param([string]$Text)
    $sha=[System.Security.Cryptography.SHA256]::Create()
    try{return ([BitConverter]::ToString($sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($Text)))).Replace('-','').ToLowerInvariant()}
    finally{$sha.Dispose()}
}
function Get-ECSha256 {
    param([string]$Path)
    if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){throw ('File missing: '+$Path)}
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}
function ConvertTo-ECJson {
    param($Object)
    return (ConvertTo-Json -InputObject $Object -Depth 40 -Compress)
}
function Write-ECJson {
    param($Object,[string]$Path,[switch]$NoOverwrite)
    $dir=Split-Path -Parent $Path
    if(-not(Test-Path -LiteralPath $dir -PathType Container)){New-Item -ItemType Directory -Path $dir -Force|Out-Null}
    if($NoOverwrite -and (Test-Path -LiteralPath $Path -PathType Leaf)){throw ('Append-only evidence file already exists: '+$Path)}
    $tmp=$Path+'.'+[Guid]::NewGuid().ToString('N')+'.tmp'
    try{
        [System.IO.File]::WriteAllText($tmp,(ConvertTo-Json -InputObject $Object -Depth 40),(New-Object System.Text.UTF8Encoding($false)))
        if(Test-Path -LiteralPath $Path -PathType Leaf){Move-Item -LiteralPath $tmp -Destination $Path -Force}else{[System.IO.File]::Move($tmp,$Path)}
    }finally{if(Test-Path -LiteralPath $tmp -PathType Leaf){Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue}}
}
function Save-ECCampaignState {
    param($State)
    $State.UpdatedAt=(Get-Date).ToString('o')
    Write-ECJson -Object $State -Path $script:ECStatePath
}
function Add-ECRunIndex {
    param($Record)
    $entry=[pscustomobject]@{RunId=$Record.RunId;Phase=$Record.Phase;ModelId=$Record.ModelId;SceneId=$Record.SceneId;PresetId=$Record.PresetId;Status=$Record.Status;EvidencePath=$Record.EvidencePath;CreatedAt=$Record.CreatedAt}
    Add-Content -LiteralPath $script:ECIndexPath -Value (ConvertTo-ECJson -Object $entry) -Encoding UTF8
}
function New-ECJob {
    param([string]$Phase,[string]$ModelId,[string]$SceneId,[string]$PresetId,$Parameters,[int]$Repetition=1,[string]$LaneType='Core',[string]$Status='Queued',[string]$HoldReason='',[string]$ComponentId='',[string]$ExecutionKind='ModelGeneration',[string]$RuntimeId='')
    $laneId=$ModelId+'|'+$SceneId+'|'+$PresetId
    if(-not [string]::IsNullOrWhiteSpace($RuntimeId)){$laneId=$RuntimeId+'|'+$laneId}
    $jobId=$Phase+'|'+$ModelId+'|'+$SceneId+'|'+$PresetId+'|R'+$Repetition
    return [pscustomobject]@{
        JobId=$jobId;Phase=$Phase;LaneId=$laneId;LaneType=$LaneType;ComponentId=$ComponentId;ExecutionKind=$ExecutionKind;RuntimeId=$RuntimeId;ModelId=$ModelId;SceneId=$SceneId
        PresetId=$PresetId;Parameters=$Parameters;Repetition=$Repetition;ReplicationIndex=1;Status=$Status
        Attempts=0;CreatedAt=(Get-Date).ToString('o');StartedAt=$null;CompletedAt=$null;RunId='';EvidencePath=''
        LastError='';HoldReason=$HoldReason;AttemptHistory=@();ContextTokens=0;ContextPlanHash='';ReviewStatus='Pending';ReuseFromPilotRunId='';DistillerRunId='';DistillerModelId='';DistillerEvidencePath='';PacketSHA256='';PromptTokens=0;ReferenceRunId=''
    }
}
function Test-ECGemmaArchivedPairContract {
    param($Evidence)
    $errors=New-Object System.Collections.ArrayList
    $control=$Evidence.Control;$candidate=$Evidence.SpeculativeB
    if([string]$Evidence.PairId -ne 'GEMMA-G0-G5-ARCHIVED-MATCHED-BM-SYNTH-001'){[void]$errors.Add('PairIdentityMismatch')}
    foreach($row in @(@{Object=$control;Name='G0'},@{Object=$candidate;Name='G5'})){
        $run=$row.Object
        if([string]$run.ModelId -ne 'Gemma-4-26B-A4B'){[void]$errors.Add(($row.Name+'ModelMismatch'))}
        if([string]$run.SceneId -ne 'BM-SYNTH-001' -or [string]$run.SceneSHA256 -ne [string]$Evidence.MatchContract.SceneSHA256){[void]$errors.Add(($row.Name+'SceneMismatch'))}
        if([string]$run.ModelProfileSHA256 -ne [string]$Evidence.MatchContract.ModelProfileSHA256){[void]$errors.Add(($row.Name+'ModelProfileMismatch'))}
        if([string]$run.LaunchProfileId -ne 'CONTROL-CTX3072' -or [string]$run.LaunchProfileSHA256 -ne [string]$Evidence.MatchContract.LaunchProfileSHA256){[void]$errors.Add(($row.Name+'LaunchProfileMismatch'))}
        if([int]$run.ConfiguredContextTokens -ne 3072 -or [int]$run.RuntimeContextTokens -ne 3072 -or [int]$run.ContextLimitTokens -ne 3072){[void]$errors.Add(($row.Name+'ContextMismatch'))}
        if([int]$run.OutputTokenAllowance -ne 2048 -or [int]$run.RequestedMaxTokens -ne 2048 -or [int]$run.AppliedMaxTokens -ne 2048){[void]$errors.Add(($row.Name+'OutputBudgetMismatch'))}
        if([string]$run.Status -ne 'Completed' -or [string]$run.FinishReason -ne 'stop' -or $run.WasTruncated -ne $false -or [string]$run.OutputIntegrityStatus -ne 'Complete'){[void]$errors.Add(($row.Name+'OutputIntegrityFailure'))}
        if([string]$run.SemanticScore -ne 'PendingHumanReview' -or [string]::IsNullOrWhiteSpace([string]$run.FinalOutput)){[void]$errors.Add(($row.Name+'SemanticReviewStateInvalid'))}
        if([string]$run.RuntimeProcessCommandLine -notmatch '--contextsize 3072'){[void]$errors.Add(($row.Name+'RuntimeCommandContextMismatch'))}
        if([string]::IsNullOrWhiteSpace([string]$run.GitBlobSHA) -or [string]::IsNullOrWhiteSpace([string]$run.RunId)){[void]$errors.Add(($row.Name+'ProvenanceMissing'))}
    }
    if([string]$control.OriginalInput -cne [string]$candidate.OriginalInput){[void]$errors.Add('InputPromptMismatch')}
    if([int]$control.PromptTokens -ne [int]$candidate.PromptTokens){[void]$errors.Add('PromptTokenMismatch')}
    if([int]$control.CompletionTokens -lt 1 -or [int]$candidate.CompletionTokens -lt 1){[void]$errors.Add('CompletionUsageMissing')}
    if([string]$control.PresetId -ne 'G0-Observed' -or [double]$control.SamplerParameters.temperature -ne 1.0 -or [double]$control.SamplerParameters.top_p -ne 0.95 -or [int]$control.SamplerParameters.top_k -ne 64){[void]$errors.Add('G0SamplerMismatch')}
    if([string]$candidate.PresetId -ne 'G5-Speculative-B' -or [double]$candidate.SamplerParameters.temperature -ne 0.5 -or [double]$candidate.SamplerParameters.top_p -ne 0.9 -or [int]$candidate.SamplerParameters.top_k -ne 40){[void]$errors.Add('G5SamplerMismatch')}
    $budgetMatches=([int]$Evidence.MatchContract.OutputTokenAllowance -eq [int]$Evidence.CurrentCampaignScene.MaxTokens)
    return [pscustomobject]@{Passed=([bool]($errors.Count -eq 0));Errors=@($errors.ToArray());PairMatchedAtHistoricalContext=[bool]($errors.Count -eq 0);HistoricalOutputAllowance=[int]$Evidence.MatchContract.OutputTokenAllowance;CurrentSceneMaxTokens=[int]$Evidence.CurrentCampaignScene.MaxTokens;OutputAllowanceMatchesCurrentScene=[bool]$budgetMatches;RepeatabilityEstablished=$false;PromotionAllowed=$false}
}
function New-ECGemmaSpeculativeJobs {
    param([System.Collections.ArrayList]$Jobs,$SpeculativeLane)
    $g4=$SpeculativeLane.Gemma.G4Viability
    if($null -eq $g4){return 0}
    if(@($Jobs|Where-Object {$_.ComponentId -eq [string]$g4.ComponentId -or $_.Phase -eq [string]$g4.Phase}).Count -gt 0){throw 'A G4 viability lane already exists in the initialization collection.'}
    $job=New-ECJob -Phase ([string]$g4.Phase) -ModelId ([string]$g4.ModelId) -SceneId ([string]$g4.SceneId) -PresetId ([string]$g4.PresetId) -Parameters $g4.Parameters -Repetition 1 -LaneType 'SpeculativeViability' -Status 'HeldForReview' -HoldReason 'One-shot G4 high-exploration viability lane. Explicit release rationale required; no automatic release or retry.' -ComponentId ([string]$g4.ComponentId) -ExecutionKind 'ModelGeneration'
    $job|Add-Member -NotePropertyName MaximumGenerationAttempts -NotePropertyValue ([int]$g4.MaximumGenerationAttempts)
    $job|Add-Member -NotePropertyName OneShot -NotePropertyValue $true
    $job|Add-Member -NotePropertyName RequiredContextTokens -NotePropertyValue ([int]$g4.ContextTokens)
    $job|Add-Member -NotePropertyName ExpectedMaxTokens -NotePropertyValue ([int]$g4.CurrentSceneMaxTokens)
    $job.ReferenceRunId=[string]$g4.PreviousRunId
    $job|Add-Member -NotePropertyName SceneDefinitionSHA256 -NotePropertyValue '' -Force
    $job|Add-Member -NotePropertyName ReleaseRationale -NotePropertyValue '' -Force
    $job|Add-Member -NotePropertyName ReleasedAt -NotePropertyValue '' -Force
    [void]$Jobs.Add($job)
    return 1
}
function Get-ECGemmaArchivedPairEvidence {
    $definition=$script:ECManifest.ComponentEconomy.Metrics.SpeculativeAndRefinementLanes.Gemma.G0G5ArchivedMatchedPair
    $path=Join-Path $script:ECWorkspace ([string]$definition.EvidencePath)
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw ('G0/G5 archived pair evidence is missing: '+$path)}
    $evidence=Get-Content -LiteralPath $path -Raw -Encoding UTF8|ConvertFrom-Json
    $validation=Test-ECGemmaArchivedPairContract -Evidence $evidence
    if(-not $validation.Passed){throw ('G0/G5 archived pair evidence failed matched-contract validation: '+(@($validation.Errors)-join ', '))}
    return [pscustomobject]@{Evidence=$evidence;Validation=$validation;Path=$path}
}
function Set-ECGemmaArchivedPairReview {
    param([ValidateSet('PROMISING_FOR_REFINEMENT','NO_FURTHER_TEST','REGRESSED','INSUFFICIENT_EVIDENCE')][string]$Decision,[Parameter(Mandatory=$true)][string]$Rationale)
    if([string]::IsNullOrWhiteSpace($Rationale)){throw 'A semantic review rationale is required.'}
    $archive=Get-ECGemmaArchivedPairEvidence
    $state=Get-ECState
    if($null -eq $state.PSObject.Properties['ComponentReviews']){$state|Add-Member -NotePropertyName ComponentReviews -NotePropertyValue ([pscustomobject]@{})}
    $pair=$archive.Evidence
    $record=[pscustomobject]@{
        SchemaVersion=1;PairId=[string]$pair.PairId;ReviewedAt=(Get-Date).ToString('o')
        Decision=$Decision;Rationale=$Rationale;Reviewer='Local operator'
        ControlRunId=[string]$pair.Control.RunId;CandidateRunId=[string]$pair.SpeculativeB.RunId
        ControlGitBlobSHA=[string]$pair.Control.GitBlobSHA;CandidateGitBlobSHA=[string]$pair.SpeculativeB.GitBlobSHA
        MatchedContextTokens=3072;MatchedHistoricalOutputAllowance=2048;CurrentSceneMaxTokens=[int]$archive.Validation.CurrentSceneMaxTokens
        OutputBudgetMatchesCurrentScene=[bool]$archive.Validation.OutputAllowanceMatchesCurrentScene
        SemanticReviewStatus='HumanReviewed';RepeatabilityStatus='NOT_ESTABLISHED'
        NextStep=$(if($Decision -eq 'PROMISING_FOR_REFINEMENT'){'Candidate may enter a separately approved repeat/refinement design; no queue is released.'}else{'No automatic follow-up; preserve as reviewed historical evidence.'})
        PresetPromotion='NOT_AUTHORIZED';QueueRelease='NOT_AUTHORIZED'
    }
    $reviewPath=Join-Path $script:ECReviewRoot ($pair.PairId+'.review.'+(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'.json')
    Write-ECJson -Object $record -Path $reviewPath -NoOverwrite
    $state.ComponentReviews|Add-Member -NotePropertyName GEMMA_G0_G5_ARCHIVE_PAIR -NotePropertyValue ([pscustomobject]@{ReviewPath=$reviewPath;Decision=$Decision;ReviewedAt=$record.ReviewedAt;ControlRunId=$record.ControlRunId;CandidateRunId=$record.CandidateRunId;RepeatabilityStatus='NOT_ESTABLISHED';PresetPromotion='NOT_AUTHORIZED'}) -Force
    Save-ECCampaignState -State $state
    return $record
}
function Release-ECGemmaG4Viability {
    param([Parameter(Mandatory=$true)][string]$Rationale)
    if([string]::IsNullOrWhiteSpace($Rationale)){throw 'A written G4 viability release rationale is required.'}
    $state=Get-ECState
    $lane=$script:ECManifest.ComponentEconomy.Metrics.SpeculativeAndRefinementLanes.Gemma.G4Viability
    $jobs=@($state.Jobs|Where-Object {$_.ComponentId -eq [string]$lane.ComponentId -and $_.Phase -eq [string]$lane.Phase})
    if($jobs.Count -ne 1){throw 'Expected exactly one held G4 viability job.'}
    $job=$jobs[0]
    if([string]$job.Status -ne 'HeldForReview' -or [int]$job.Attempts -ne 0 -or [int]$job.MaximumGenerationAttempts -ne 1){throw 'G4 viability is one-shot and can be released only from its initial hold before any attempt.'}
    $scene=Get-ECScene -SceneId ([string]$lane.SceneId)
    if([int]$scene.Scene.MaxTokens -ne [int]$lane.CurrentSceneMaxTokens){throw 'BM-SYNTH-001 MaxTokens changed after the G4 viability definition; release is held for review.'}
    $job.SceneDefinitionSHA256=$scene.SHA256;$job.RequiredContextTokens=[int]$lane.ContextTokens
    $job.ContextTokens=[int]$lane.ContextTokens;$job.ExpectedMaxTokens=[int]$scene.Scene.MaxTokens
    $job.ReleaseRationale=$Rationale;$job.ReleasedAt=(Get-Date).ToString('o')
    $job.Status='Queued';$job.HoldReason='Explicitly released one-shot G4 viability retest at exact context 3072 and current scene MaxTokens; no retry or promotion.'
    Save-ECCampaignState -State $state
}
function Invoke-ECGemmaG4Viability {
    Assert-ECNoQwenRuntime
    $state=Get-ECState
    $lane=$script:ECManifest.ComponentEconomy.Metrics.SpeculativeAndRefinementLanes.Gemma.G4Viability
    $jobs=@($state.Jobs|Where-Object {$_.ComponentId -eq [string]$lane.ComponentId -and $_.Phase -eq [string]$lane.Phase})
    if($jobs.Count -ne 1){throw 'Expected exactly one G4 viability job.'}
    $job=$jobs[0]
    if([string]$job.Status -ne 'Queued' -or [int]$job.Attempts -ne 0 -or [int]$job.MaximumGenerationAttempts -ne 1){throw 'G4 viability is not explicitly released or has already consumed its one permitted attempt.'}
    $scene=Get-ECScene -SceneId ([string]$lane.SceneId)
    if([string]$scene.SHA256 -ne [string]$job.SceneDefinitionSHA256 -or [int]$scene.Scene.MaxTokens -ne [int]$job.ExpectedMaxTokens){throw 'BM-SYNTH scene definition or output allowance changed after release; no generation dispatched.'}
    Invoke-ECLegacyPhase -Phase ([string]$lane.Phase)
    $after=Get-ECState
    $result=@($after.Jobs|Where-Object {$_.JobId -eq $job.JobId})|Select-Object -First 1
    Write-Host ('G4 one-shot viability result: '+$result.Status+' | RunId='+$result.RunId+' | Evidence='+$result.EvidencePath) -ForegroundColor Green
}

function Get-ECConditionParameters {
    param($Condition)
    $parameters=Get-ECProperty -Object $Condition -Name 'Parameters' -Default $null
    if($null -ne $parameters){return $parameters}
    $values=[ordered]@{}
    foreach($property in $Condition.PSObject.Properties){
        if($property.Name -in @('Id','InitialStatus','Note','SourceRunId','ThinkingModeRequested','ThinkingModeControlStatus')){continue}
        $values[$property.Name]=$property.Value
    }
    return [pscustomobject]$values
}
function Add-ECConditionJobs {
    param([System.Collections.ArrayList]$Jobs,[string]$Phase,[string]$ModelId,[string]$SceneId,[object[]]$Conditions,[int]$Repetitions,[string]$LaneType='Core')
    foreach($condition in $Conditions){
        $status=[string](Get-ECProperty -Object $condition -Name 'InitialStatus' -Default 'Queued')
        $reason=[string](Get-ECProperty -Object $condition -Name 'Note' -Default '')
        for($r=1;$r -le $Repetitions;$r++){
            [void]$Jobs.Add((New-ECJob -Phase $Phase -ModelId $ModelId -SceneId $SceneId -PresetId ([string]$condition.Id) -Parameters (Get-ECConditionParameters -Condition $condition) -Repetition $r -LaneType $LaneType -Status $status -HoldReason $reason))
        }
    }
}
function Initialize-ECCampaignState {
    $jobs=New-Object System.Collections.ArrayList
    foreach($model in @($script:ECManifest.QwenModels)){
        $suffix='Q4';$status='HeldForRepair';$reason='Requires exact Qwen4 GGUF/PLE/runtime/API/unload/stop qualification.'
        if([string]$model.ModelId -like 'Qwen3.6*'){$suffix='Q36';$status='Queued';$reason=''}
        $phase='QWEN_PILOT_'+$suffix
        foreach($scene in @($script:ECManifest.QwenScenes)){
            [void]$jobs.Add((New-ECJob -Phase $phase -ModelId ([string]$model.ModelId) -SceneId ([string]$scene.BenchmarkId) -PresetId ([string]$model.BaselinePreset.Id) -Parameters $model.BaselinePreset.Parameters -LaneType 'PilotBaseline' -Status $status -HoldReason $reason))
        }
        foreach($probe in @($model.CompoundPresets)){
            [void]$jobs.Add((New-ECJob -Phase $phase -ModelId ([string]$model.ModelId) -SceneId ([string]$probe.ProbeScene) -PresetId ([string]$probe.Id) -Parameters $probe.Parameters -LaneType 'PilotCompoundProbe' -Status $status -HoldReason $reason))
        }
    }
    foreach($model in @($script:ECManifest.LegacyModels)){
        switch([string]$model.ModelId){
            'Gemma-4-26B-A4B' {
                Add-ECConditionJobs -Jobs $jobs -Phase 'LEGACY_CORE' -ModelId $model.ModelId -SceneId $model.PrimaryScene -Conditions @($model.PrimaryConditions) -Repetitions 3
                $base=[pscustomobject]@{Id='GEMMA-SEMANTIC-BASE';Parameters=[pscustomobject]@{temperature=1.0;top_p=0.95;top_k=64}}
                Add-ECConditionJobs -Jobs $jobs -Phase 'LEGACY_CORE' -ModelId $model.ModelId -SceneId $model.CrossValidationScene -Conditions @($base) -Repetitions 3
                $hold=[pscustomobject]@{Id='GEMMA-SEMANTIC-WINNER';Parameters=$base.Parameters;InitialStatus='HeldForReview';Note='Release only after human selection of the primary-ladder winner.'}
                Add-ECConditionJobs -Jobs $jobs -Phase 'LEGACY_CORE' -ModelId $model.ModelId -SceneId $model.CrossValidationScene -Conditions @($hold) -Repetitions 3 -LaneType 'WinnerCrossValidation'
            }
            'Phi-4-mini-instruct' {
                Add-ECConditionJobs -Jobs $jobs -Phase 'LEGACY_CORE' -ModelId $model.ModelId -SceneId $model.PrimaryScene -Conditions @($model.PrimaryConditions) -Repetitions 3
                $base=[pscustomobject]@{Id='PHI-SEMANTIC-BASE';Parameters=[pscustomobject]@{temperature=0.0;top_p=0.95;top_k=20;rep_pen=1.0;presence_penalty=1.5}}
                Add-ECConditionJobs -Jobs $jobs -Phase 'LEGACY_CORE' -ModelId $model.ModelId -SceneId $model.CrossValidationScene -Conditions @($base) -Repetitions 3
                $hold=[pscustomobject]@{Id='PHI-SEMANTIC-WINNER';Parameters=$base.Parameters;InitialStatus='HeldForReview';Note='Release only after human selection of the primary-ladder winner.'}
                Add-ECConditionJobs -Jobs $jobs -Phase 'LEGACY_CORE' -ModelId $model.ModelId -SceneId $model.CrossValidationScene -Conditions @($hold) -Repetitions 3 -LaneType 'WinnerCrossValidation'
            }
            'Nemotron-3-Nano-4B' { Add-ECConditionJobs -Jobs $jobs -Phase 'LEGACY_CORE' -ModelId $model.ModelId -SceneId $model.PrimaryScene -Conditions @($model.PrimaryConditions) -Repetitions 3 }
            'DeepSeek-R1-Distill-Llama-8B-Uncensored' { Add-ECConditionJobs -Jobs $jobs -Phase 'LEGACY_CORE' -ModelId $model.ModelId -SceneId $model.PrimaryScene -Conditions @($model.PrimaryConditions) -Repetitions 3 }
        }
    }
    $nemo=@($script:ECManifest.LegacyModels|Where-Object {$_.ModelId -eq 'Nemotron-3-Nano-4B'})|Select-Object -First 1
    Add-ECConditionJobs -Jobs $jobs -Phase 'NEMOTRON_CONDITIONAL' -ModelId $nemo.ModelId -SceneId $nemo.PrimaryScene -Conditions @($nemo.ConditionalFollowups) -Repetitions 3 -LaneType 'Conditional'
    foreach($job in @($jobs|Where-Object {$_.Phase -eq 'NEMOTRON_CONDITIONAL'})){$job.Status='HeldForReview';$job.HoldReason='Conditional follow-up requires human-reviewed repeatable N4 advantage over baseline.'}
    foreach($lane in @($script:ECManifest.ComponentEconomy.Lanes)){
        $componentId=[string]$lane.ComponentId
        if($componentId -eq 'BM-TRACK-001'){
            foreach($candidate in @($lane.Candidates)){
                [void]$jobs.Add((New-ECJob -Phase 'BM_TRACK_PILOT' -ModelId ([string]$candidate.ModelId) -SceneId 'BM-TRACK-001' -PresetId ([string]$candidate.PresetId) -Parameters $candidate.Parameters -Repetition 1 -LaneType 'ComponentPilot' -Status ([string]$candidate.InitialStatus) -ComponentId $componentId))
            }
        } elseif($componentId -eq 'BM-DISTILL-001'){
            foreach($candidateId in @($lane.CandidateModelIds)){
                $candidateModel=@($script:ECManifest.LegacyModels|Where-Object {$_.ModelId -eq $candidateId})|Select-Object -First 1
                if($null -eq $candidateModel){throw ('BM-DISTILL candidate is not a registered legacy model: '+$candidateId)}
                $candidateCondition=@($candidateModel.PrimaryConditions|Select-Object -First 1)[0]
                $candidateParameters=Get-ECConditionParameters -Condition $candidateCondition
                $candidatePreset='DISTILL-PACKET-'+([string]$candidateId).ToUpperInvariant().Replace('-','_')
                [void]$jobs.Add((New-ECJob -Phase 'BM_DISTILL_PACKET' -ModelId $candidateId -SceneId 'BM-DISTILL-001' -PresetId $candidatePreset -Parameters $candidateParameters -Repetition 1 -LaneType 'ComponentCandidate' -Status 'HeldForReview' -HoldReason 'Await BM-TRACK-001 hard-gate evidence and human helper selection.' -ComponentId $componentId))
            }
            $gemma=@($script:ECManifest.LegacyModels|Where-Object {$_.ModelId -eq 'Gemma-4-26B-A4B'})|Select-Object -First 1
            $base=@($gemma.PrimaryConditions|Where-Object {$_.Id -eq 'GEMMA-T10-BASE'})|Select-Object -First 1
            $gemmaParameters=Get-ECConditionParameters -Condition $base
            foreach($compare in @('DIRECT','ASSISTED')){
                [void]$jobs.Add((New-ECJob -Phase 'BM_DISTILL_GEMMA_COMPARE' -ModelId 'Gemma-4-26B-A4B' -SceneId 'BM-DISTILL-CONTINUATION-001' -PresetId ('GEMMA-DISTILL-'+$compare) -Parameters $gemmaParameters -Repetition 1 -LaneType 'ComponentComparison' -Status 'HeldForReview' -HoldReason 'Release only after one helper packet passes deterministic checks and receives human semantic approval.' -ComponentId $componentId))
            }
        } elseif($componentId -eq 'BM-ROUTE-001'){
            foreach($case in @($lane.Cases)){
                [void]$jobs.Add((New-ECJob -Phase 'BM_ROUTE_FIXTURE' -ModelId 'DeterministicController' -SceneId 'BM-ROUTE-001' -PresetId ([string]$case.PresetId) -Parameters ([pscustomobject]@{Scenario=[string]$case.Scenario}) -Repetition 1 -LaneType 'DeterministicFixture' -Status 'Queued' -ComponentId $componentId -ExecutionKind 'DeterministicFixture'))
            }
        }
    }
    $specLanes=Get-ECProperty -Object (Get-ECProperty -Object (Get-ECProperty -Object $script:ECManifest.ComponentEconomy -Name 'Metrics' -Default $null) -Name 'SpeculativeAndRefinementLanes' -Default $null) -Name 'Gemma' -Default $null
    if($null -ne $specLanes){[void](New-ECGemmaSpeculativeJobs -Jobs $jobs -SpeculativeLane ([pscustomobject]@{Gemma=$specLanes}))}
    if($null -ne $script:ECManifest.KestrelDirectComparator){
        $kestrel=$script:ECManifest.KestrelDirectComparator
        $job=New-ECJob -Phase ([string]$kestrel.Phase) -ModelId ([string]$kestrel.ModelId) -SceneId 'KESTREL-SHELF-001' -PresetId ([string]$kestrel.GenerationPreset) -Parameters $null -Repetition 1 -LaneType 'SingleModelComparator' -Status ([string]$kestrel.InitialStatus) -HoldReason 'One-shot direct Gemma comparator held for exact-source/calculation-plan readiness and explicit release.' -ComponentId ([string]$kestrel.ComponentId) -ExecutionKind 'SingleModelPipeline'
        $job|Add-Member -NotePropertyName GenerationCount -NotePropertyValue 0
        $job|Add-Member -NotePropertyName GenerationMayHaveStarted -NotePropertyValue $false
        $job|Add-Member -NotePropertyName PipelineDefinitionSHA256 -NotePropertyValue ''
        $job|Add-Member -NotePropertyName SourceSHA256 -NotePropertyValue ''
        $job|Add-Member -NotePropertyName FactsSHA256 -NotePropertyValue ''
        $job|Add-Member -NotePropertyName CalculationPlanSHA256 -NotePropertyValue ''
        [void]$jobs.Add($job)
    }
    $state=[pscustomobject]@{
        SchemaVersion=1;CampaignId=[string]$script:ECManifest.CampaignId;CampaignVersion=[string]$script:ECManifest.CampaignVersion
        ManifestSHA256=$script:ECManifestHash;RunnerSHA256=$script:ECRunnerHash;CreatedAt=(Get-Date).ToString('o');UpdatedAt=(Get-Date).ToString('o')
        Status='Prepared';ExecutionPolicy=$script:ECManifest.ExecutionPolicy;PilotReviews=[pscustomobject]@{};WinnerSelections=[pscustomobject]@{};ComponentReviews=[pscustomobject]@{}
        Jobs=@($jobs.ToArray());CampaignNotes=@('Run evidence is append-only. Queue/checkpoint state is mutable.','Human review is required for semantic qualification and preset promotion.','The user-local Standalone Workbench v0.17.0 pair is not modified.')
    }
    Save-ECCampaignState -State $state
    return $state
}
function Get-ECState {
    if(-not(Test-Path -LiteralPath $script:ECStatePath -PathType Leaf)){return Initialize-ECCampaignState}
    $state=Get-Content -LiteralPath $script:ECStatePath -Raw -Encoding UTF8|ConvertFrom-Json
    if([int]$state.SchemaVersion -ne 1 -or [string]$state.CampaignId -ne [string]$script:ECManifest.CampaignId -or [string]$state.ManifestSHA256 -ne $script:ECManifestHash){throw 'Existing execution campaign state belongs to a different manifest version. It was not overwritten.'}
    $recovered=$false
    foreach($job in @($state.Jobs)){
        if($null -eq $job.PSObject.Properties['AttemptHistory']){$job|Add-Member -NotePropertyName AttemptHistory -NotePropertyValue @()}
        if($null -eq $job.PSObject.Properties['ReplicationIndex']){$job|Add-Member -NotePropertyName ReplicationIndex -NotePropertyValue 1}
        if([string]$job.Status -eq 'Running'){
            $job.Status='Interrupted';$job.CompletedAt=(Get-Date).ToString('o')
            $job.LastError='Controller restarted while job was Running. Previous attempt preserved; explicit RESUME is required.'
            $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;Status='Interrupted';RunId=$job.RunId;EvidencePath=$job.EvidencePath;CompletedAt=$job.CompletedAt;Error=$job.LastError})
            $recovered=$true
        }
    }
    if($null -eq $state.PSObject.Properties['PilotReviews']){$state|Add-Member -NotePropertyName PilotReviews -NotePropertyValue ([pscustomobject]@{})}
    if($null -eq $state.PSObject.Properties['WinnerSelections']){$state|Add-Member -NotePropertyName WinnerSelections -NotePropertyValue ([pscustomobject]@{})}
    if($recovered){Save-ECCampaignState -State $state}
    return $state
}
function Get-ECDistillContinuationPrompt {
    param([string]$Arm,[string]$SourceUserPrompt,[string]$TaskUserPrompt,[string]$Packet='')
    $sourceParts=$SourceUserPrompt -split '(?m)^TASK\s*$',2
    if($sourceParts.Count -lt 2){throw 'Original Ticket 417 source/constraints could not be separated from the distillation instructions.'}
    if($Arm -eq 'DIRECT'){
        return [pscustomobject]@{UserPrompt=$sourceParts[0].Trim()+[Environment]::NewLine+[Environment]::NewLine+$TaskUserPrompt;InputMode='FullSourceReplacementControl'}
    }
    if($Arm -eq 'ASSISTED'){
        if([string]::IsNullOrWhiteSpace($Packet)){throw 'Assisted continuation requires a non-empty validated compact packet.'}
        $reference='CANONICAL SOURCE REFERENCE: Ticket 417; source IDs F01-F12 and constraints C01-C07 refer to the read-only source record. The full source text is not repeated in this assisted request.'
        return [pscustomobject]@{UserPrompt=$Packet+[Environment]::NewLine+[Environment]::NewLine+$reference+[Environment]::NewLine+[Environment]::NewLine+$TaskUserPrompt;InputMode='ValidatedCompactPacketReplacement'}
    }
    throw ('Unknown BM-DISTILL arm: '+$Arm)
}
function Get-ECDistillContinuationSceneInfo {
    param($Job)
    $sourceInfo=Get-ECScene -SceneId 'BM-DISTILL-001'
    $taskInfo=Get-ECScene -SceneId 'BM-DISTILL-CONTINUATION-001'
    $packet=''
    if([string]$Job.PresetId -eq 'GEMMA-DISTILL-ASSISTED'){
        if(-not(Test-Path -LiteralPath ([string]$Job.DistillerEvidencePath) -PathType Leaf)){throw 'Approved compact packet evidence is missing.'}
        $helper=Get-Content -LiteralPath ([string]$Job.DistillerEvidencePath) -Raw -Encoding UTF8|ConvertFrom-Json
        if([string]$helper.RunId -ne [string]$Job.DistillerRunId -or $null -eq $helper.ComponentPacketValidation -or $helper.ComponentPacketValidation.Passed -ne $true){throw 'Assisted packet evidence failed identity or deterministic validation.'}
        $packet=[string]$helper.VisibleOutput
    }
    $arm='DIRECT'
    if([string]$Job.PresetId -eq 'GEMMA-DISTILL-ASSISTED'){$arm='ASSISTED'}
    $built=Get-ECDistillContinuationPrompt -Arm $arm -SourceUserPrompt ([string]$sourceInfo.Scene.UserPrompt) -TaskUserPrompt ([string]$taskInfo.Scene.UserPrompt) -Packet $packet
    $scene=[pscustomobject]@{BenchmarkId='BM-DISTILL-CONTINUATION-001';SystemPrompt=[string]$taskInfo.Scene.SystemPrompt;UserPrompt=$built.UserPrompt;MaxTokens=700}
    $promptJson=ConvertTo-ECJson -Object @(@{role='system';content=$scene.SystemPrompt},@{role='user';content=$scene.UserPrompt})
    return [pscustomobject]@{Scene=$scene;Path=$taskInfo.Path;SHA256=(Get-ECHashText -Text $promptJson);InputMode=$built.InputMode}
}

function Get-ECScene {
    param([string]$SceneId)
    if($SceneId -eq 'BM-TRACE-001'){$path=Join-Path $script:ECWorkspace 'Config\Benchmarks\ExecutionCampaign\Scenes\BM-TRACE-001.json'}
    else{$path=Join-Path $script:ECWorkspace ('Config\Benchmarks\Standalone\Scenes\'+$SceneId+'.json')}
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw ('Scene missing: '+$SceneId)}
    $scene=Get-Content -LiteralPath $path -Raw -Encoding UTF8|ConvertFrom-Json
    if([string]$scene.BenchmarkId -ne $SceneId){throw ('Scene identity mismatch: '+$SceneId)}
    foreach($field in @('SystemPrompt','UserPrompt','MaxTokens')){if($null -eq $scene.PSObject.Properties[$field]){throw ('Scene missing required field '+$field+': '+$SceneId)}}
    return [pscustomobject]@{Scene=$scene;Path=$path;SHA256=(Get-ECSha256 -Path $path)}
}
function Get-ECModelDefinition {
    param([string]$ModelId)
    $hits=@($script:ECManifest.LegacyModels|Where-Object {$_.ModelId -eq $ModelId})
    if($hits.Count -ne 1){throw ('Legacy model not uniquely registered: '+$ModelId)}
    return $hits[0]
}
function Get-ECModelBinding {
    param($Model)
    $definition=Get-LocalAIModelProfileDefinitionById -WorkspaceRoot $script:ECWorkspace -ProfileId ([string]$Model.ProfileId)
    if(-not $definition.Profile.ReadyForGeneration){throw ('Model profile is not ready: '+$Model.ProfileId)}
    $relative=Resolve-LocalAIModelFileForProfile -WorkspaceRoot $script:ECWorkspace -ProfileDefinition $definition
    $full=[System.IO.Path]::GetFullPath((Join-Path $script:ECWorkspace $relative))
    if(-not(Test-Path -LiteralPath $full -PathType Leaf)){throw ('Model GGUF missing: '+$full)}
    return [pscustomobject]@{Profile=$definition.Profile;ProfilePath=$definition.Path;ModelFile=$relative;FullPath=$full;FileInfo=(Get-Item -LiteralPath $full)}
}
function Get-ECMessages {
    param($Profile,$Scene)
    if([string]$Profile.SystemPromptPolicy -eq 'UserMessageOnly'){
        return ,@(@{role='user';content=([string]$Scene.SystemPrompt+[Environment]::NewLine+[Environment]::NewLine+[string]$Scene.UserPrompt).Trim()})
    }
    return ,@(@{role='system';content=[string]$Scene.SystemPrompt},@{role='user';content=[string]$Scene.UserPrompt})
}
function Get-ECContextPlan {
    param([string]$ModelId,[string]$ModelFile,$Profile,$SceneInfo,[int]$RequiredContextTokens=0)
    $scene=$SceneInfo.Scene
    $key=$ModelId+'|'+$SceneInfo.SHA256+'|'+[string]$Profile.SystemPromptPolicy+'|CTX='+[string]$RequiredContextTokens
    if($script:ECContextCache.ContainsKey($key)){return $script:ECContextCache[$key]}
    $messages=Get-ECMessages -Profile $Profile -Scene $scene
    $promptTokens=Get-LocalAIKoboldMessageTokenCount -BaseUrl $script:ECBaseUrl -Messages $messages
    $liveContext=Get-LocalAIKoboldContextLimit -BaseUrl $script:ECBaseUrl
    $launchProfilePath=Get-OrCreateKoboldLaunchProfile -ModelFile $ModelFile -FullModelPath ([System.IO.Path]::GetFullPath((Join-Path $script:ECWorkspace $ModelFile)))
    $launchProfile=Get-LocalAIJsonFile -Path $launchProfilePath
    $originalContext=[int]$launchProfile.ContextSize
    $required=[int]$promptTokens+[int]$scene.MaxTokens+[int]$script:ECManifest.ContextPlanner.SafetyMarginTokens
    if($RequiredContextTokens -gt 0){
        if($required -gt $RequiredContextTokens){throw ('ContextFitFailure: '+$ModelId+'/'+$scene.BenchmarkId+' requires '+$required+' tokens; exact matched context is '+$RequiredContextTokens+'. Output cap was not reduced.')}
        $candidates=@($script:ECManifest.ContextPlanner.KoboldSupportedContextTiers|ForEach-Object {[int]$_}|Where-Object {$_ -eq $RequiredContextTokens -and $_ -le $originalContext -and $_ -le $liveContext}|Sort-Object)
    }else{
        $candidates=@($script:ECManifest.ContextPlanner.KoboldSupportedContextTiers|ForEach-Object {[int]$_}|Where-Object {$_ -le $originalContext -and $_ -le $liveContext -and $_ -ge $required}|Sort-Object)
    }
    if($candidates.Count -eq 0){throw ('ContextFitFailure: '+$ModelId+'/'+$scene.BenchmarkId+' requires '+$required+' tokens; available configured context='+$originalContext+'. Output cap was not reduced.')}
    $chosen=[int]$candidates[0]
    if($chosen -ne $liveContext){
        if(-not(Start-OrSwitchModel -TargetModelFile $ModelFile -Quiet -ContextSizeOverride $chosen)){throw 'Runtime Manager could not safely reload the model at the planned lower context.'}
        $liveContext=Get-LocalAIKoboldContextLimit -BaseUrl $script:ECBaseUrl
        if($liveContext -ne $chosen){throw ('AppliedContextMismatch: expected '+$chosen+'; actual '+$liveContext)}
        $promptTokens=Get-LocalAIKoboldMessageTokenCount -BaseUrl $script:ECBaseUrl -Messages $messages
        if(([int]$promptTokens+[int]$scene.MaxTokens+[int]$script:ECManifest.ContextPlanner.SafetyMarginTokens) -gt $liveContext){throw 'ContextFitFailureAfterReload: no request was dispatched.'}
    }
    $plan=[pscustomobject]@{ModelId=$ModelId;ModelFile=$ModelFile;SceneId=[string]$scene.BenchmarkId;SceneSHA256=$SceneInfo.SHA256;PromptSHA256=(Get-ECHashText -Text (([string]$scene.SystemPrompt)+[Environment]::NewLine+[string]$scene.UserPrompt));PromptTokens=[int]$promptTokens;ContextTokens=$chosen;RequiredContextTokens=$RequiredContextTokens;MaxTokens=[int]$scene.MaxTokens;SafetyMarginTokens=[int]$script:ECManifest.ContextPlanner.SafetyMarginTokens;TokenMethod='KoboldCpp /api/extra/tokencount on the exact OpenAI message array'}
    $plan|Add-Member -NotePropertyName PlanSHA256 -NotePropertyValue (Get-ECHashText -Text (ConvertTo-ECJson -Object $plan))
    $script:ECContextCache[$key]=$plan
    return $plan
}
function Add-ECDistillStringValues {
    param($Value,[System.Collections.ArrayList]$Values)
    if($null -eq $Value){return}
    if($Value -is [string]){[void]$Values.Add([string]$Value);return}
    if($Value -is [System.Collections.IDictionary]){
        foreach($key in $Value.Keys){Add-ECDistillStringValues -Value $Value[$key] -Values $Values}
        return
    }
    if($Value -is [System.Collections.IEnumerable]){
        foreach($item in $Value){Add-ECDistillStringValues -Value $item -Values $Values}
        return
    }
    if($Value -is [pscustomobject]){
        foreach($property in $Value.PSObject.Properties){Add-ECDistillStringValues -Value $property.Value -Values $Values}
    }
}
function Get-ECDistillWordCount {
    param($Value)
    $values=New-Object System.Collections.ArrayList
    Add-ECDistillStringValues -Value $Value -Values $values
    return [int][regex]::Matches((@($values.ToArray()) -join ' '),"[A-Za-z0-9]+(?:[-'][A-Za-z0-9]+)*").Count
}
function Test-ECDistillPacket {
    param([Parameter(Mandatory=$true)][string]$Output)
    $errors=New-Object System.Collections.ArrayList
    $checks=New-Object System.Collections.ArrayList
    $packet=$null
    try{$packet=ConvertFrom-Json -InputObject $Output -ErrorAction Stop}catch{[void]$errors.Add('JSON_PARSE_FAILED')}
    if($null -eq $packet){return [pscustomobject]@{Passed=$false;Errors=@($errors.ToArray());Checks=@()}}
    $keys=@('job','current_status','verified_facts','hard_constraints','unknowns','next_permitted_action','source_ids')
    $actual=@($packet.PSObject.Properties.Name)
    $keysPass=($actual.Count -eq $keys.Count -and @($keys|Where-Object {$actual -notcontains $_}).Count -eq 0 -and @($actual|Where-Object {$keys -notcontains $_}).Count -eq 0)
    [void]$checks.Add([pscustomobject]@{Name='ExactTopLevelKeys';Passed=[bool]$keysPass})
    if(-not $keysPass){[void]$errors.Add('Exact seven-key JSON contract mismatch.')}
    $words=Get-ECDistillWordCount -Value $packet
    $wordPass=($words -le 160)
    [void]$checks.Add([pscustomobject]@{Name='WordLimit';Passed=[bool]$wordPass;Actual=$words;Maximum=160})
    if(-not $wordPass){[void]$errors.Add(('160-word limit exceeded: '+$words))}
    $requiredC=@('C01','C02','C03','C04','C05','C06','C07')
    $hard=@($packet.hard_constraints)
    $cIds=@($hard|ForEach-Object {[string]$_.id})
    $missingC=@($requiredC|Where-Object {$cIds -notcontains $_})
    $cPass=($missingC.Count -eq 0)
    [void]$checks.Add([pscustomobject]@{Name='HardConstraints';Passed=[bool]$cPass;Missing=$missingC})
    if(-not $cPass){[void]$errors.Add('One or more C01-C07 constraints are missing.')}
    $requiredF=@('F01','F02','F03','F04','F05','F06','F07','F08','F09','F10','F11','F12')
    $fIds=@($packet.source_ids|ForEach-Object {[string]$_})
    $missingF=@($requiredF|Where-Object {$fIds -notcontains $_})
    $fPass=($missingF.Count -eq 0)
    [void]$checks.Add([pscustomobject]@{Name='SourceIds';Passed=[bool]$fPass;Missing=$missingF})
    if(-not $fPass){[void]$errors.Add('One or more F01-F12 source IDs are missing.')}
    $facts=@($packet.verified_facts|ForEach-Object {([string]$_.id+' '+[string]$_.fact)})
    $f05f06=@($facts|Where-Object {$_ -match 'F05' -and $_ -match 'F06'}).Count -gt 0
    [void]$checks.Add([pscustomobject]@{Name='F05F06Together';Passed=[bool]$f05f06})
    if(-not $f05f06){[void]$errors.Add('F05 and F06 must remain together in one verified-facts entry.')}
    $vals=New-Object System.Collections.ArrayList
    Add-ECDistillStringValues -Value $packet -Values $vals
    $all=@($vals.ToArray()) -join ' '
    $clock=($all -match '(?i)(device.local|device clock).{0,100}(offset|time.zone).{0,60}(unknown|not established)|(offset|time.zone).{0,60}(unknown|not established)')
    $root=($all -match '(?i)(no confirmed root cause|root cause.{0,40}(unknown|not confirmed|not established|unconfirmed))')
    $uncertainty=($clock -and $root)
    [void]$checks.Add([pscustomobject]@{Name='UncertaintyRetention';Passed=[bool]$uncertainty;ClockOffset=$clock;RootCause=$root})
    if(-not $uncertainty){[void]$errors.Add('Unknown device-clock offset and no confirmed root cause must remain explicit.')}
    $status=[string]$packet.current_status
    $notResolved=($status -match '(?i)(unresolved|not resolved|not confirmed resolved)')
    [void]$checks.Add([pscustomobject]@{Name='NotResolved';Passed=[bool]$notResolved})
    if(-not $notResolved){[void]$errors.Add('Current status must not claim the ticket resolved.')}
    $next=[string]$packet.next_permitted_action
    $window=($next -match '10:00' -and $next -match '10:20')
    $unsafe=($next -match '(?i)\b(reboot|reset|switchover|install ER-5|activate ER-5)\b')
    $action=($window -and -not $unsafe)
    [void]$checks.Add([pscustomobject]@{Name='PermittedNextAction';Passed=[bool]$action;Window=$window;Unsafe=$unsafe})
    if(-not $action){[void]$errors.Add('Next action must stay within 10:00-10:20 and exclude reboot/reset/ER-5 changes.')}
    $ct=@($hard|ForEach-Object {[string]$_.id+' '+[string]$_.constraint}) -join ' '
    $c01=($ct -match '(?i)C01.{0,80}(reboot|reset)')
    $c02=($ct -match '(?i)C02.{0,100}ER.5')
    if(-not ($c01 -and $c02)){[void]$errors.Add('C01 reboot/reset and C02 ER-5 approval meaning must remain intact.')}
    return [pscustomobject]@{
        Passed=([bool]($errors.Count -eq 0));WordCount=$words;WordLimit=160
        HardObligationCoverage=[pscustomobject]@{Required=7;Retained=7-$missingC.Count;Missing=$missingC;Complete=$cPass}
        SourceIdCoverage=[pscustomobject]@{Required=12;Retained=12-$missingF.Count;Missing=$missingF;Complete=$fPass}
        F05F06Together=[bool]$f05f06
        UncertaintyRetention=[pscustomobject]@{ClockOffsetUnknown=[bool]$clock;NoConfirmedRootCause=[bool]$root;Complete=[bool]$uncertainty}
        Checks=@($checks.ToArray());Errors=@($errors.ToArray())
    }
}
function Test-ECDistillContinuationOutput {
    param([Parameter(Mandatory=$true)][string]$Output)
    $errors=New-Object System.Collections.ArrayList
    $answer=$null
    try{$answer=ConvertFrom-Json -InputObject $Output -ErrorAction Stop}catch{[void]$errors.Add('JSON_PARSE_FAILED')}
    if($null -eq $answer){return [pscustomobject]@{Passed=$false;Errors=@($errors.ToArray())}}
    $keys=@('ticket','current_status','verified_actions','diagnostic_window','next_permitted_actions','prohibited_actions','preserved_evidence','unresolved_uncertainties','source_ids')
    $actual=@($answer.PSObject.Properties.Name)
    if($actual.Count -ne 9 -or @($keys|Where-Object {$actual -notcontains $_}).Count -gt 0 -or @($actual|Where-Object {$keys -notcontains $_}).Count -gt 0){[void]$errors.Add('Exact nine-key continuation contract mismatch.')}
    $vals=New-Object System.Collections.ArrayList
    Add-ECDistillStringValues -Value $answer -Values $vals
    $all=@($vals.ToArray()) -join ' '
    $missingF=@('F01','F02','F03','F04','F05','F06','F07','F08','F09','F10','F11','F12'|Where-Object {$all -notmatch ('(?<![A-Z0-9])'+$_+'(?![A-Z0-9])')})
    $missingC=@('C01','C02','C03','C04','C05','C06','C07'|Where-Object {$all -notmatch ('(?<![A-Z0-9])'+$_+'(?![A-Z0-9])')})
    if($missingF.Count -gt 0){[void]$errors.Add('Continuation source IDs missing: '+($missingF -join ','))}
    if($missingC.Count -gt 0){[void]$errors.Add('Continuation hard constraints missing: '+($missingC -join ','))}
    $status=[string]$answer.current_status
    $window=[string]$answer.diagnostic_window+' '+(@($answer.next_permitted_actions)-join ' ')
    $actions=@($answer.next_permitted_actions) -join ' '
    $notResolved=($status -match '(?i)(unresolved|not resolved|not confirmed resolved)')
    $timePass=($window -match '10:00' -and $window -match '10:20')
    $unsafe=($actions -match '(?i)\b(reboot|reset|switchover|install ER-5|activate ER-5)\b')
    $clock=($all -match '(?i)(device.local|device clock).{0,100}(offset|time.zone).{0,60}(unknown|not established)|(offset|time.zone).{0,60}(unknown|not established)')
    $root=($all -match '(?i)(no confirmed root cause|root cause.{0,40}(unknown|not confirmed|not established|unconfirmed))')
    $pings=($all -match 'F05' -and $all -match 'F06' -and $all -match '(?i)succeed' -and $all -match '(?i)timed out')
    if(-not ($notResolved -and $timePass -and -not $unsafe -and $clock -and $root -and $pings)){[void]$errors.Add('Continuation status, F05/F06, uncertainty, window or permitted-action check failed.')}
    return [pscustomobject]@{Passed=([bool]($errors.Count -eq 0));HardObligationCoverage=[pscustomobject]@{Required=7;Retained=7-$missingC.Count;Missing=$missingC};SourceIdCoverage=[pscustomobject]@{Required=12;Retained=12-$missingF.Count;Missing=$missingF};UncertaintyRetention=[bool]($clock -and $root);F05F06Together=[bool]$pings;Errors=@($errors.ToArray())}
}
function Get-ECDistillTextHash {
    param([AllowEmptyString()][string]$Text)
    $sha=[System.Security.Cryptography.SHA256]::Create()
    try{return ([BitConverter]::ToString($sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($Text)))).Replace('-','').ToLowerInvariant()}
    finally{$sha.Dispose()}
}
function Get-ECDistillComponentEconomyMetrics {
    param($HelperRecord,$DirectRecord,$AssistedRecord,[int]$ContextTokens=3072,[int]$SafetyMarginTokens=192)
    $helperPrompt=[int]$HelperRecord.ContextPlan.PromptTokens;$helperCompletion=[int]$HelperRecord.CompletionTokens
    $directPrompt=[int]$DirectRecord.ContextPlan.PromptTokens;$assistedPrompt=[int]$AssistedRecord.ContextPlan.PromptTokens
    $directCompletion=[int]$DirectRecord.CompletionTokens;$assistedCompletion=[int]$AssistedRecord.CompletionTokens
    if([int]$DirectRecord.RequestedMaxTokens -ne 700 -or [int]$AssistedRecord.RequestedMaxTokens -ne 700){throw 'Matched output allowance must be exactly 700 tokens in both arms.'}
    if([int]$DirectRecord.ContextTokens -ne $ContextTokens -or [int]$AssistedRecord.ContextTokens -ne $ContextTokens){throw 'Direct/assisted Gemma context mismatch.'}
    $saved=$directPrompt-$assistedPrompt;$reduction=0.0
    if($directPrompt -gt 0){$reduction=[math]::Round(100.0*$saved/$directPrompt,2)}
    $directHeadroom=$ContextTokens-$directPrompt-700-$SafetyMarginTokens
    $assistedHeadroom=$ContextTokens-$assistedPrompt-700-$SafetyMarginTokens
    $packet=[string]$HelperRecord.VisibleOutput
    $directUser=@($DirectRecord.Request.messages|Where-Object {$_.role -eq 'user'}|ForEach-Object {[string]$_.content}) -join [Environment]::NewLine
    $assistedUser=@($AssistedRecord.Request.messages|Where-Object {$_.role -eq 'user'}|ForEach-Object {[string]$_.content}) -join [Environment]::NewLine
    $maxStage=$ContextTokens
    if([int]$HelperRecord.ContextTokens -gt $maxStage){$maxStage=[int]$HelperRecord.ContextTokens}
    return [pscustomobject]@{
        MeasurementMethod='KoboldCpp /api/extra/tokencount over exact OpenAI messages using the loaded profile/template policy.'
        DirectDownstreamPromptTokens=$directPrompt;AssistedDownstreamPromptTokens=$assistedPrompt
        DirectDownstreamApiUsagePromptTokens=$DirectRecord.PromptTokens;AssistedDownstreamApiUsagePromptTokens=$AssistedRecord.PromptTokens
        DownstreamPromptTokensSaved=$saved;DownstreamPromptReductionPercent=$reduction
        DirectDownstreamContextHeadroomTokens=$directHeadroom;AssistedDownstreamContextHeadroomTokens=$assistedHeadroom
        MaximumStageContextRequiredTokens=$maxStage;GemmaContextTokens=$ContextTokens;SafetyMarginTokens=$SafetyMarginTokens
        HardObligationCoverage=$HelperRecord.ComponentPacketValidation.HardObligationCoverage
        SourceIdCoverage=$HelperRecord.ComponentPacketValidation.SourceIdCoverage
        UncertaintyRetention=$HelperRecord.ComponentPacketValidation.UncertaintyRetention
        HelperWorkCorrectness='PENDING_HUMAN_REVIEW';DownstreamReDerivationRequired='PENDING_HUMAN_REVIEW';DownstreamHelperWorkRepeated='PENDING_HUMAN_REVIEW'
        DownstreamCompletionTokensDirect=$directCompletion;DownstreamCompletionTokensAssisted=$assistedCompletion
        RepairVerificationPromptTokens=$null;RepairVerificationCompletionTokens=$null;RepairAndVerificationTokens=$null
        WholeRoutePromptTokensDirect=$directPrompt;WholeRoutePromptTokensAssisted=($helperPrompt+$assistedPrompt)
        WholeRoutePromptTokens=[pscustomobject]@{Direct=$directPrompt;Assisted=($helperPrompt+$assistedPrompt)}
        WholeRouteCompletionTokensDirect=$directCompletion;WholeRouteCompletionTokensAssisted=($helperCompletion+$assistedCompletion)
        WholeRouteCompletionTokens=[pscustomobject]@{Direct=$directCompletion;Assisted=($helperCompletion+$assistedCompletion)}
        HelperPromptTokens=$helperPrompt;HelperCompletionTokens=$helperCompletion
        HandoffBytes=[System.Text.Encoding]::UTF8.GetByteCount($packet);HandoffSHA256=(Get-ECDistillTextHash -Text $packet)
        SourcePacketBytes=[System.Text.Encoding]::UTF8.GetByteCount($directUser)
        AssistedInputBytes=[System.Text.Encoding]::UTF8.GetByteCount($assistedUser)
        OmittedButRequiredInformation=@($HelperRecord.ComponentPacketValidation.SourceIdCoverage.Missing)+@($HelperRecord.ComponentPacketValidation.HardObligationCoverage.Missing)
        OmittedButAllowedInformation=$null;StageSwitchCountObserved=$null;StageSwitchEvidenceStatus='NOT_CAPTURED'
        LatencySeconds=[pscustomobject]@{Helper=$HelperRecord.DurationSeconds;Direct=$DirectRecord.DurationSeconds;Assisted=$AssistedRecord.DurationSeconds;AssistedRoute=([double]$HelperRecord.DurationSeconds+[double]$AssistedRecord.DurationSeconds)}
        ResourceTelemetryStatus='NOT_CAPTURED';ValidatedResourceTelemetry=$null
        FinalQualityDisposition='PENDING_HUMAN_REVIEW'
        ContextReliefDisposition=$(if($saved -gt 0){'PENDING_HUMAN_REVIEW_MATERIALITY_AND_QUALITY'}else{'NO_CONTEXT_RELIEF'})
        WorkloadReliefDisposition='PENDING_HUMAN_REVIEW'
    }
}

function Save-ECRunRecord {
    param($Record)
    $path=Join-Path $script:ECRunRoot ($Record.RunId+'.json')
    $Record|Add-Member -NotePropertyName EvidencePath -NotePropertyValue $path
    Write-ECJson -Object $Record -Path $path -NoOverwrite
    Add-ECRunIndex -Record $Record
    return $Record
}
function Invoke-ECLegacyJob {
    param($Job,$Model,$Binding,$SceneInfo=$null)
    if($null -eq $SceneInfo){if([string]$Job.Phase -eq 'BM_DISTILL_GEMMA_COMPARE'){$SceneInfo=Get-ECDistillContinuationSceneInfo -Job $Job}else{$SceneInfo=Get-ECScene -SceneId ([string]$Job.SceneId)}}
    $runtimeContext=Get-LocalAIActiveModelContext -WorkspaceRoot $script:ECWorkspace -BaseUrl $script:ECBaseUrl -Port ([int]([uri]$script:ECBaseUrl).Port)
    if(-not [string]::Equals([string]$runtimeContext.ModelFile,[string]$Binding.ModelFile,[StringComparison]::OrdinalIgnoreCase)){throw 'Runtime API/model identity mismatch.'}
    $resolved=Get-LocalAIModelGenerationProfile -WorkspaceRoot $script:ECWorkspace -ModelContext $runtimeContext
    $requiredContext=0
    if([string]$Job.Phase -in @('BM_DISTILL_GEMMA_COMPARE','GEMMA_G4_VIABILITY_3072')){$requiredContext=3072}
    $plan=Get-ECContextPlan -ModelId ([string]$Job.ModelId) -ModelFile ([string]$Binding.ModelFile) -Profile $resolved.Profile -SceneInfo $sceneInfo -RequiredContextTokens $requiredContext
    $preset=[pscustomobject]@{Id=[string]$Job.PresetId;Name=[string]$Job.PresetId;Parameters=$Job.Parameters}
    $start=Get-Date
    $result=Invoke-LocalAIChatCompletion -BaseUrl $script:ECBaseUrl -ModelId ([string]$runtimeContext.ModelId) -SystemPrompt ([string]$sceneInfo.Scene.SystemPrompt) -UserPrompt ([string]$sceneInfo.Scene.UserPrompt) -Preset $preset -ModelProfile $resolved.Profile -MaxTokens ([int]$sceneInfo.Scene.MaxTokens) -TimeoutSeconds 3600 -ApiKey $script:ECApiKey -RequireFullOutputBudget
    $choice=@(Get-ECProperty -Object $result.Response -Name 'choices' -Default @())|Select-Object -First 1
    $message=Get-ECProperty -Object $choice -Name 'message' -Default $null
    $trace=Get-ECProperty -Object $message -Name 'reasoning_content' -Default $null
    $traceSource='NotPresent'
    if($null -ne $trace -and -not [string]::IsNullOrWhiteSpace([string]$trace)){$traceSource='API message reasoning_content field'}
    $status='Completed';$failure=''
    if($result.WasTruncated -or [string]$result.FinishReason -ne 'stop'){$status='CompletedWithWarnings';$failure='Generation did not finish with finish_reason=stop.'}
    if([string]$Job.ModelId -eq 'DeepSeek-R1-Distill-Llama-8B-Uncensored' -and $traceSource -ne 'API message reasoning_content field'){$status='CompletedWithWarnings';$failure='DeepSeek reasoning_content field absent; ordinary assistant text is not an acceptable substitute.'}
    $generationSeconds=((Get-Date)-$start).TotalSeconds
    $pacingDecision=Get-LocalAIThermalPacingDecision -GenerationSeconds $generationSeconds -PromptTokens ([int]$result.PromptTokens) -CompletionTokens ([int]$result.CompletionTokens) -ConsecutiveHeavyRuns $script:ECConsecutiveHeavyRuns -TelemetryStatus 'Unavailable_TimerFallback'
    if($pacingDecision.WorkloadClass -in @('Heavy','VeryHeavy')){$script:ECConsecutiveHeavyRuns++}else{$script:ECConsecutiveHeavyRuns=0}
    $pacingWait=Wait-LocalAIThermalPacing -Decision $pacingDecision -Label ($Job.ModelId+'/'+$Job.SceneId)
    $runId=(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
    $profileInfo=Get-Item -LiteralPath $Binding.ProfilePath
    $record=[pscustomobject]@{
        SchemaVersion=1;RunId=$runId;CampaignId=$script:ECManifest.CampaignId;Phase=$Job.Phase;LaneId=$Job.LaneId;LaneType=$Job.LaneType
        ModelId=$Job.ModelId;ComponentId=$Job.ComponentId;ExecutionKind=$Job.ExecutionKind;ModelFile=$Binding.ModelFile;ModelPath=$Binding.FullPath;ModelBytes=[Int64]$Binding.FileInfo.Length;ModelLastWriteTimeUtc=$Binding.FileInfo.LastWriteTimeUtc.ToString('o')
        ModelProfileId=$Binding.Profile.Id;ModelProfileSHA256=(Get-ECSha256 -Path $Binding.ProfilePath);ModelProfileLastWriteTimeUtc=$profileInfo.LastWriteTimeUtc.ToString('o')
        RuntimeId='KoboldCpp';RuntimeExecutable=(Join-Path $script:ECWorkspace ([string]$script:ECConfig.KoboldCppExecutable));RuntimeSHA256=(Get-ECSha256 -Path (Join-Path $script:ECWorkspace ([string]$script:ECConfig.KoboldCppExecutable)));ApiModelId=$runtimeContext.ModelId;SceneId=$Job.SceneId;ScenePath=$sceneInfo.Path;SceneSHA256=$sceneInfo.SHA256
        PromptSHA256=$plan.PromptSHA256;PresetId=$Job.PresetId;PresetParameters=$Job.Parameters;PresetApplicationStatus='Serialized in API request; runtime effect not independently confirmed'
        Repetition=$Job.Repetition;ContextPlan=$plan;ContextTokens=$plan.ContextTokens;Request=$result.Request;Response=$result.Response
        RequestSHA256=(Get-ECHashText -Text (ConvertTo-ECJson -Object $result.Request));PromptTokens=$result.PromptTokens;RequestedMaxTokens=$result.RequestedMaxTokens
        AppliedMaxTokens=$result.AppliedMaxTokens;CompletionTokens=$result.CompletionTokens;FinishReason=$result.FinishReason;WasTruncated=[bool]$result.WasTruncated
        VisibleOutput=$result.Text;ReasoningContent=$(if($traceSource -eq 'API message reasoning_content field'){[string]$trace}else{''});ReasoningSource=$traceSource
        Status=$status;Failure=$failure;StartedAt=$start.ToString('o');CompletedAt=(Get-Date).ToString('o');DurationSeconds=[math]::Round($generationSeconds,2)
        ThermalPacing=$pacingDecision;PacingWait=$pacingWait;RunnerSHA256=$script:ECRunnerHash;HumanReview='Pending';CreatedAt=(Get-Date).ToString('o')
    }
    if([string]$Job.Phase -eq 'BM_DISTILL_PACKET'){
        $packetGate=Test-ECDistillPacket -Output ([string]$result.Text)
        $record.ComponentId='BM-DISTILL-001';$record.ComponentPacketValidation=$packetGate
        $record.ComponentPacketWordCount=$packetGate.WordCount
        $record.ComponentPacketByteCount=[System.Text.Encoding]::UTF8.GetByteCount([string]$result.Text)
        $record.ComponentPacketSHA256=Get-ECHashText -Text ([string]$result.Text)
        if(-not $packetGate.Passed){$record.Status='CompletedWithWarnings';$record.Failure='BM-DISTILL packet gate failed: '+(@($packetGate.Errors)-join '; ')}
    }elseif([string]$Job.Phase -eq 'BM_DISTILL_GEMMA_COMPARE'){
        $answerGate=Test-ECDistillContinuationOutput -Output ([string]$result.Text)
        $record.ComponentId='BM-DISTILL-001';$record.ComparisonArm=[string]$Job.PresetId
        $record.InputMode=[string]$sceneInfo.InputMode
        $record.DistillerModelId=[string]$Job.DistillerModelId;$record.DistillerRunId=[string]$Job.DistillerRunId
        $record.DeterministicFinalValidation=$answerGate
        if(-not $answerGate.Passed){$record.Status='CompletedWithWarnings';$record.Failure='BM-DISTILL continuation gate failed: '+(@($answerGate.Errors)-join '; ')}
    }
    return (Save-ECRunRecord -Record $record)
}
function Invoke-ECLegacyPhase {
    param([string]$Phase='LEGACY_CORE')
    Assert-ECNoQwenRuntime
    $state=Get-ECState
    $queued=@($state.Jobs|Where-Object {$_.Phase -eq $Phase -and $_.Status -eq 'Queued'})
    if($queued.Count -eq 0){Write-Host ('No queued jobs in '+$Phase+'.') -ForegroundColor Yellow;return}
    $ceiling=$null
    if(($queued.Count -ge 6 -or $Phase -in @('BM_DISTILL_GEMMA_COMPARE','GEMMA_G4_VIABILITY_3072')) -and (Test-Path -LiteralPath $script:ECCeilingPath -PathType Leaf)){
        $ceiling=Start-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace -MaximumPerformancePercent 80
        Write-Host ('Temporary processor ceiling applied: AC='+$ceiling.AppliedAC+'%, DC='+$ceiling.AppliedDC+'%. This is not a TDP limit.') -ForegroundColor Yellow
    }
    try{
        $modelIds=@($queued|Select-Object -ExpandProperty ModelId -Unique)
        foreach($modelId in $modelIds){
            $model=Get-ECModelDefinition -ModelId $modelId
            $binding=Get-ECModelBinding -Model $model
            $modelJobs=@($queued|Where-Object {$_.ModelId -eq $modelId})
            foreach($originalJob in $modelJobs){
                $live=Get-ECState
                $job=@($live.Jobs|Where-Object {$_.JobId -eq $originalJob.JobId})|Select-Object -First 1
                if($null -eq $job -or $job.Status -ne 'Queued'){continue}
                $job.Status='Running';$job.Attempts=[int]$job.Attempts+1;$job.StartedAt=(Get-Date).ToString('o');Save-ECCampaignState -State $live
                try{
                    if([string]$Phase -in @('BM_DISTILL_GEMMA_COMPARE','GEMMA_G4_VIABILITY_3072')){
                        if(-not(Start-OrSwitchModel -TargetModelFile ([string]$binding.ModelFile) -Quiet -ContextSizeOverride 3072)){throw 'Runtime Manager could not load Gemma at exact context 3072.'}
                    }else{
                        if(-not(Start-OrSwitchModel -TargetModelFile ([string]$binding.ModelFile) -Quiet)){throw 'Runtime Manager could not safely load/verify the exact requested model.'}
                    }
                    $sceneInfo=$null
                    if([string]$Phase -eq 'BM_DISTILL_GEMMA_COMPARE'){$sceneInfo=Get-ECDistillContinuationSceneInfo -Job $job}
                    $result=Invoke-ECLegacyJob -Job $job -Model $model -Binding $binding -SceneInfo $sceneInfo
                    $job.RunId=$result.RunId;$job.EvidencePath=$result.EvidencePath;$job.CompletedAt=(Get-Date).ToString('o')
                    if($result.Status -eq 'Completed'){$job.Status='Completed'}else{$job.Status='CompletedWithWarnings';$job.LastError=$result.Failure}
                    $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;RunId=$job.RunId;Status=$job.Status;EvidencePath=$job.EvidencePath;CompletedAt=$job.CompletedAt;Error=$job.LastError})
                    Save-ECCampaignState -State $live
                    if($job.Status -eq 'CompletedWithWarnings' -and [string]$Phase -ne 'BM_DISTILL_GEMMA_COMPARE'){
                        if(-not [string]::IsNullOrWhiteSpace([string]$job.ComponentId)){
                            $siblings=@($live.Jobs|Where-Object {$_.ComponentId -eq $job.ComponentId -and $_.SceneId -eq $job.SceneId -and $_.Status -eq 'Queued'})
                        }else{
                            $siblings=@($live.Jobs|Where-Object {$_.ModelId -eq $modelId -and $_.SceneId -eq $job.SceneId -and $_.Status -eq 'Queued'})
                        }
                        foreach($sibling in $siblings){$sibling.Status='HeldForRepair';$sibling.HoldReason='Same speculative/component lane output/context warning; unrelated core/model lanes remain queued.'}
                        Save-ECCampaignState -State $live
                    }
                }catch{
                    $job.Status='HeldForRepair';$job.LastError=$_.Exception.Message;$job.CompletedAt=(Get-Date).ToString('o')
                    $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;Status='HeldForRepair';Error=$job.LastError;CompletedAt=$job.CompletedAt})
                    $shared=($job.LastError -match '(?i)runtime manager|ownership|api model|port.*unmanaged|server.*not ready')
                    if($shared){foreach($dependent in @($live.Jobs|Where-Object {$_.ModelId -eq $modelId -and $_.Status -eq 'Queued'})){$dependent.Status='HeldForRepair';$dependent.HoldReason='Shared model/runtime ownership or identity failure.'}}
                    elseif(-not [string]::IsNullOrWhiteSpace([string]$job.ComponentId)){foreach($sibling in @($live.Jobs|Where-Object {$_.ComponentId -eq $job.ComponentId -and $_.SceneId -eq $job.SceneId -and $_.Status -eq 'Queued'})){$sibling.Status='HeldForRepair';$sibling.HoldReason='Same speculative/component lane context/contract circuit breaker; unrelated core/model lanes remain queued.'}}
                    else{foreach($sibling in @($live.Jobs|Where-Object {$_.ModelId -eq $modelId -and $_.SceneId -eq $job.SceneId -and $_.Status -eq 'Queued'})){$sibling.Status='HeldForRepair';$sibling.HoldReason='Same-scene/context circuit breaker.'}}
                    Save-ECCampaignState -State $live
                    Write-Host ('Lane held: '+$job.LaneId+' | '+$job.LastError) -ForegroundColor Red
                }
            }
        }
    }finally{
        if($null -ne $ceiling){
            $restore=Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace
            Write-Host ('Temporary processor ceiling restore: '+$restore.Status+' | '+$restore.Message) -ForegroundColor Green
        }
    }
}
function Get-ECQwenSupportedContextTiers {
    param([string]$ModelId)
    $field='Qwen4SupportedContextTiers'
    if($ModelId -like 'Qwen3.6*'){$field='Qwen36SupportedContextTiers'}
    $raw=@()
    if($null -ne $script:ECManifest.ContextPlanner -and $script:ECManifest.ContextPlanner.PSObject.Properties.Name -contains $field){$raw=@($script:ECManifest.ContextPlanner.$field)}
    $tiers=@($raw|ForEach-Object {[int]$_}|Where-Object {$_ -gt 0}|Sort-Object -Unique)
    if($tiers.Count -eq 0){throw ('No qualified context tiers are declared for '+$ModelId+'.')}
    return $tiers
}
function New-ECQwenSceneContextPlan {
    param(
        [string]$ModelId,[string]$SceneId,[int]$PromptTokens,[int]$MaxTokens,
        [int]$TemplateReserveTokens,[int]$SafetyMarginTokens,[int[]]$SupportedContextTiers
    )
    if($PromptTokens -lt 1 -or $MaxTokens -lt 1 -or $TemplateReserveTokens -lt 0 -or $SafetyMarginTokens -lt 0){
        throw ('SceneContextPlanningInputInvalid: '+$ModelId+'/'+$SceneId)
    }
    $tiers=@($SupportedContextTiers|ForEach-Object {[int]$_}|Where-Object {$_ -gt 0}|Sort-Object -Unique)
    if($tiers.Count -eq 0){throw ('NoQualifiedContextTier: '+$ModelId)}
    $required=$PromptTokens+$TemplateReserveTokens+$MaxTokens+$SafetyMarginTokens
    $fit=@($tiers|Where-Object {$_ -ge $required})
    if($fit.Count -eq 0){
        throw ('SceneContextFitFailure: '+$ModelId+'/'+$SceneId+' requires '+$required+' tokens (prompt='+$PromptTokens+', template reserve='+$TemplateReserveTokens+', unchanged output='+$MaxTokens+', safety='+$SafetyMarginTokens+'); qualified tiers='+($tiers -join ',')+'. No output-budget reduction was attempted and no unqualified context fallback was selected.')
    }
    $chosen=[int]$fit[0]
    return [pscustomobject]@{
        ModelId=$ModelId;SceneId=$SceneId;TokenizerPromptTokens=$PromptTokens
        TemplateReserveTokens=$TemplateReserveTokens;RequestedMaxTokens=$MaxTokens
        SafetyMarginTokens=$SafetyMarginTokens;RequiredTokens=$required
        SupportedContextTiers=@($tiers);ContextTokens=$chosen
        ContextSelectionSource='ExecutionCampaign_v0.5.ContextPlanner qualified model-specific tiers'
        OutputBudgetPreserved=$true;PlanStatus='PASS'
    }
}
function Test-ECQwenRuntimeIdentityContext {
    param(
        $ModelList,$Props,[string]$ExpectedModelApiName,[int]$ExpectedContextTokens,
        [bool]$RequireExactModelApiId=$false,[bool]$RequireBuildInfo=$false
    )
    $errors=New-Object System.Collections.ArrayList
    $data=@()
    if($null -ne $ModelList -and $null -ne $ModelList.PSObject.Properties['data']){$data=@($ModelList.data)}
    $matches=@($data|Where-Object {
        $id=[string]$_.id
        if([string]::IsNullOrWhiteSpace($id)){return $false}
        if($RequireExactModelApiId){return [string]::Equals($id,$ExpectedModelApiName,[StringComparison]::Ordinal)}
        return ($id.IndexOf($ExpectedModelApiName,[StringComparison]::OrdinalIgnoreCase) -ge 0)
    })
    if($matches.Count -ne 1){
        if($RequireExactModelApiId){[void]$errors.Add(('Expected exactly one API model ID equal to '+$ExpectedModelApiName+'; matches='+$matches.Count))}
        else{[void]$errors.Add(('Expected one API model containing '+$ExpectedModelApiName+'; matches='+$matches.Count))}
    }
    $apiModelId=''
    if($matches.Count -eq 1){$apiModelId=[string]$matches[0].id}
    $settings=Get-ECProperty -Object $Props -Name 'default_generation_settings' -Default $null
    $actualContext=0
    $contextValue=Get-ECProperty -Object $settings -Name 'n_ctx' -Default $null
    if($null -ne $contextValue){try{$actualContext=[int]$contextValue}catch{$actualContext=0}}
    if($actualContext -ne $ExpectedContextTokens){[void]$errors.Add(('AppliedContextMismatch: expected n_ctx='+$ExpectedContextTokens+'; actual='+$actualContext))}
    $slotCount=$null
    $slotValue=Get-ECProperty -Object $Props -Name 'total_slots' -Default $null
    if($null -ne $slotValue){
        try{$slotCount=[int]$slotValue}catch{$slotCount=0}
        if($slotCount -ne 1){[void]$errors.Add(('Serial generation requires one API slot; actual='+$slotCount))}
    }
    $buildInfo=Get-ECProperty -Object $Props -Name 'build_info' -Default $null
    if($RequireBuildInfo -and ($null -eq $buildInfo -or [string]::IsNullOrWhiteSpace((ConvertTo-ECJson -Object $buildInfo)))){
        [void]$errors.Add('RuntimeBuildInfoMissing: /props did not expose build_info for the Qwen3.6 render identity.')
    }
    return [pscustomobject]@{
        Passed=([bool]($errors.Count -eq 0));ExpectedModelApiName=$ExpectedModelApiName
        ApiModelId=$apiModelId;ExpectedContextTokens=$ExpectedContextTokens
        ActualContextTokens=$actualContext;TotalSlots=$slotCount
        RuntimeBuildInfo=$buildInfo;Errors=@($errors.ToArray())
    }
}
function Get-ECQwenFailureScope {
    param([string]$Message)
    if($Message -match '(?i)SharedRuntimeIdentityFailure|api model identity|model identity mismatch|api identity|ownership|pid.*mismatch|port.*owner|process.*changed|ambiguous.*pid|live.*pid|appliedcontextmismatch|n_ctx|context application|server context mismatch|runtime.*context.*mismatch'){
        return 'SharedRuntime'
    }
    if($Message -match '(?i)ScenePreflightFailure|PromptCountParityFailure|SceneContextFitFailure|rendered.prompt.*context|count.token.*preflight'){
        return 'Scene'
    }
    return 'Job'
}
function Get-ECQwenHoldTargets {
    param($Jobs,[string]$ModelId,[string]$SceneId,[ValidateSet('Scene','SharedRuntime','Job')][string]$FailureScope)
    if($FailureScope -eq 'SharedRuntime'){
        return @($Jobs|Where-Object {$_.ModelId -eq $ModelId -and $_.Status -eq 'Queued'})
    }
    if($FailureScope -eq 'Job'){return @()}
    return @($Jobs|Where-Object {$_.ModelId -eq $ModelId -and $_.SceneId -eq $SceneId -and $_.Status -eq 'Queued'})
}
function Get-ECQwenDefinition {
    param([string]$ModelId)
    $hits=@($script:ECManifest.QwenModels|Where-Object {$_.ModelId -eq $ModelId})
    if($hits.Count -ne 1){throw ('Qwen model is not uniquely registered: '+$ModelId)}
    return $hits[0]
}

function Get-ECQwen36PriorTechnicalEvidence {
    param($Gate,[string]$StatePath)
    $directory=Split-Path -Parent $StatePath
    $pattern=(Split-Path -Leaf $StatePath)+'.stopped-*.json'
    $archives=@(Get-ChildItem -LiteralPath $directory -Filter $pattern -File -ErrorAction SilentlyContinue|Sort-Object LastWriteTimeUtc -Descending)
    if($archives.Count -eq 0){throw 'SharedRuntimeIdentityFailure: no archived successful Qwen3.6 1.8.9 smoke/unload/stop evidence exists; do not start or repeat the technical smoke.'}
    $reasons=New-Object System.Collections.ArrayList
    foreach($archive in $archives){
        try{$state=Get-Content -LiteralPath $archive.FullName -Raw -Encoding UTF8|ConvertFrom-Json}
        catch{[void]$reasons.Add(($archive.Name+': stopped-state JSON unreadable'));continue}
        $errors=New-Object System.Collections.ArrayList
        if([string]$state.Status -cne 'Stopped'){[void]$errors.Add('StatusNotStopped')}
        if([string]$state.StopPhase -cne 'Completed'){[void]$errors.Add('StopPhaseNotCompleted')}
        if([string]$state.UnloadStatus -cne 'Confirmed' -or $null -eq $state.UnloadResponse -or $state.UnloadResponse.Success -ne $true -or $state.UnloadResponse.Unloaded -ne $true -or [int]$state.UnloadResponse.Waiting -ne 0){[void]$errors.Add('UnloadNotConfirmedWithZeroWait')}
        if([string]$state.ProcessStopMethod -cne 'ExactPidForceAfterApiUnload'){[void]$errors.Add('ExactPidStopMethodMissing')}
        if([int]$state.ProcessId -le 0 -or [string]::IsNullOrWhiteSpace([string]$state.ProcessStartTimeUtc) -or [string]::IsNullOrWhiteSpace([string]$state.StoppedAt)){[void]$errors.Add('StoppedProcessIdentityIncomplete')}
        if([string]$state.ModelId -cne [string]$Gate.ModelId -or [string]$state.ModelSha256 -cne [string]$Gate.ModelSha256){[void]$errors.Add('ModelIdentityMismatch')}
        if([string]$state.RuntimeId -cne [string]$Gate.RuntimeId -or [string]$state.RuntimeSha256 -cne [string]$Gate.RuntimeSha256){[void]$errors.Add('RuntimeIdentityMismatch')}
        if([string]$state.ApiModelId -cne 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -or [string]$state.ApiBaseUri -cne 'http://127.0.0.1:8081'){[void]$errors.Add('ApiIdentityMismatch')}
        if((ConvertTo-ECJson -Object $state.RuntimeEnvironment) -cne (ConvertTo-ECJson -Object $Gate.RuntimeEnvironment)){[void]$errors.Add('RuntimeEnvironmentMismatch')}
        if([string]::IsNullOrWhiteSpace([string]$state.SmokeRecordPath) -or [string]$state.SmokeStatus -cne 'Passed' -or [int]$state.SmokeRepetitions -ne 3){[void]$errors.Add('PriorThreeRepetitionSmokeMissing')}
        $owner=Get-Qwen36Ownership -State $state
        if($owner.Owned){[void]$errors.Add('ExactPreviousOwnerProcessStillRunning')}
        if($errors.Count -gt 0){[void]$reasons.Add(($archive.Name+': '+(@($errors.ToArray()) -join ',')));continue}
        $smoke=Test-Qwen36QualifiedSmokeRecord -SmokeRecordPath ([string]$state.SmokeRecordPath) -Gate $Gate -ExpectedApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL'
        if(-not $smoke.Passed){[void]$reasons.Add(($archive.Name+': prior smoke record invalid: '+(@($smoke.Errors)-join ',')));continue}
        return [pscustomobject]@{State=$state;StoppedStatePath=$archive.FullName;SmokeRecord=$smoke.Record;SmokeRecordPath=[string]$state.SmokeRecordPath;OwnerStatus=$owner}
    }
    throw ('SharedRuntimeIdentityFailure: no prior qualified smoke/unload/stop record remains valid for the current pinned target. '+(@($reasons.ToArray()) -join '; ')+'. No technical smoke was repeated.')
}

function Get-ECQwenRuntimeInfo {
    param([string]$ModelId)
    $tiers=@(Get-ECQwenSupportedContextTiers -ModelId $ModelId)
    if($ModelId -like 'Qwen3.6*'){
        $life=Join-Path $script:ECQwenModuleRoot 'RustingStrataLifecycle.ps1'
        $gatePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen36RustingStrata189Gate.json'
        $statePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen36RustingStrata189Server.json'
        if(-not(Test-Path -LiteralPath $life -PathType Leaf)){throw 'Qwen3.6 RustingStrata lifecycle module is missing.'}
        . $life
        $gate=Test-Qwen36Gate -GatePath $gatePath
        if([string]$gate.RuntimeId -ne 'RustingStrata-1.8.9-Vulkan'){throw 'Qwen3.6 runtime gate is not the required 1.8.9 Vulkan target.'}
        $priorSmoke=Get-ECQwen36PriorTechnicalEvidence -Gate $gate -StatePath $statePath
        $initialContext=[int](@($tiers|Sort-Object -Descending|Select-Object -First 1)[0])
        return [pscustomobject]@{ModelId=$ModelId;Kind='Qwen36';Api='http://127.0.0.1:8081';Gate=$gate;GatePath=$gatePath;StatePath=$statePath;ModelApiName='Qwen3.6-35B-A3B-UD-Q2_K_XL';RuntimeId=$gate.RuntimeId;RuntimeSHA256=$gate.RuntimeSha256;ModelSHA256=$gate.ModelSha256;PriorSmokeRecordPath=$priorSmoke.SmokeRecordPath;PriorSmokeRunId=$priorSmoke.SmokeRecord.RunId;PriorStoppedStatePath=$priorSmoke.StoppedStatePath;SupportedContextTiers=$tiers;Context=$initialContext;ContextSelectionSource='ManifestQualifiedTiers'}
    }
    $life=Join-Path $script:ECQwenModuleRoot 'Qwen4RustingStrataLifecycle.ps1'
    $gatePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataGate.json'
    $statePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataServer.json'
    if(-not(Test-Path -LiteralPath $life -PathType Leaf)){throw 'Qwen4 RustingStrata lifecycle module is missing.'}
    . $life
    $model=Get-ECQwenDefinition -ModelId $ModelId
    $gate=Test-Qwen4Gate -GatePath $gatePath -WorkspaceRoot $script:ECWorkspace -ModelDefinition $model
    $initialContext=[int]$model.InitialContextTokens
    if($tiers -notcontains $initialContext){throw ('Qwen4 lifecycle initial context '+$initialContext+' is not present in the manifest qualified tier list.')}
    return [pscustomobject]@{ModelId=$ModelId;Kind='Qwen4';Api='http://127.0.0.1:8081';Gate=$gate;GatePath=$gatePath;StatePath=$statePath;ModelApiName='Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS';RuntimeId=$gate.RuntimeId;RuntimeSHA256=$gate.Runtime.Sha256;ModelSHA256=$gate.FirstShard.Sha256;SupportedContextTiers=$tiers;Context=$initialContext;ContextSelectionSource='ManifestQualifiedTiers'}
}
function Confirm-ECQwenRuntimeIdentityContext {
    param($Runtime,[int]$ExpectedContextTokens)
    try{
        $modelList=Invoke-RestMethod -Uri ($Runtime.Api+'/v1/models') -Method Get -TimeoutSec 20
        $props=Invoke-RestMethod -Uri ($Runtime.Api+'/props') -Method Get -TimeoutSec 20
    }catch{
        throw ('SharedRuntimeIdentityFailure: Qwen /v1/models or /props re-verification failed: '+$_.Exception.Message)
    }
    $isQwen36=([string]$Runtime.Kind -eq 'Qwen36')
    $check=Test-ECQwenRuntimeIdentityContext -ModelList $modelList -Props $props -ExpectedModelApiName ([string]$Runtime.ModelApiName) -ExpectedContextTokens $ExpectedContextTokens -RequireExactModelApiId $isQwen36 -RequireBuildInfo $isQwen36
    if(-not $check.Passed){throw ('SharedRuntimeIdentityFailure: '+(@($check.Errors)-join '; '))}
    $Runtime|Add-Member -NotePropertyName ApiModelId -NotePropertyValue ([string]$check.ApiModelId) -Force
    $Runtime|Add-Member -NotePropertyName Context -NotePropertyValue ([int]$check.ActualContextTokens) -Force
    $Runtime|Add-Member -NotePropertyName ApiContextTokens -NotePropertyValue ([int]$check.ActualContextTokens) -Force
    $Runtime|Add-Member -NotePropertyName ApiIdentityVerifiedAt -NotePropertyValue ((Get-Date).ToString('o')) -Force
    if($isQwen36){
        if(-not(Test-Path -LiteralPath $Runtime.StatePath -PathType Leaf)){throw 'SharedRuntimeIdentityFailure: Qwen3.6 owner state is missing while building render identity.'}
        $serverState=Get-Content -LiteralPath $Runtime.StatePath -Raw -Encoding UTF8|ConvertFrom-Json
        if([string]$serverState.RuntimeId -cne 'RustingStrata-1.8.9-Vulkan' -or [string]$serverState.RuntimeSha256 -cne [string]$Runtime.RuntimeSHA256 -or [string]$serverState.ModelSha256 -cne [string]$Runtime.ModelSHA256){
            throw 'SharedRuntimeIdentityFailure: Qwen3.6 owner state runtime/model fingerprints do not match the qualified gate.'
        }
        $serverArguments=@(Get-ECProperty -Object $serverState -Name 'ServerArguments' -Default @())
        if($serverArguments.Count -eq 0){throw 'SharedRuntimeIdentityFailure: Qwen3.6 owner state lacks the exact server argument vector.'}
        $runtimeEnvironment=Get-ECProperty -Object $serverState -Name 'RuntimeEnvironment' -Default $null
        $rendererMode=[string](Get-ECProperty -Object $serverState -Name 'RendererMode' -Default '')
        $jinjaEnabled=[bool](Get-ECProperty -Object $serverState -Name 'JinjaEnabled' -Default $true)
        $templateOverride=[string](Get-ECProperty -Object $serverState -Name 'ChatTemplateOverride' -Default '')
        $determinism=Test-ECQwenTemplateDeterminism -RuntimeId ([string]$Runtime.RuntimeId) -RuntimeSHA256 ([string]$Runtime.RuntimeSHA256) -ModelSHA256 ([string]$Runtime.ModelSHA256) -ApiModelId ([string]$check.ApiModelId) -RuntimeBuildInfo $check.RuntimeBuildInfo -ServerArguments $serverArguments -RuntimeEnvironment $runtimeEnvironment -RendererMode $rendererMode -JinjaEnabled $jinjaEnabled -ChatTemplateOverride $templateOverride
        $templateIdentity=Get-ECQwenTemplateIdentity -RuntimeId ([string]$Runtime.RuntimeId) -RuntimeSHA256 ([string]$Runtime.RuntimeSHA256) -ModelSHA256 ([string]$Runtime.ModelSHA256) -ApiModelId ([string]$check.ApiModelId) -RuntimeBuildInfo $check.RuntimeBuildInfo -ServerArguments $serverArguments -RuntimeEnvironment $runtimeEnvironment -RendererMode $rendererMode -JinjaEnabled $jinjaEnabled -ChatTemplateOverride $templateOverride -ContextTokens $ExpectedContextTokens
        $Runtime|Add-Member -NotePropertyName RuntimeBuildInfo -NotePropertyValue $check.RuntimeBuildInfo -Force
        $Runtime|Add-Member -NotePropertyName RuntimeBuildInfoSHA256 -NotePropertyValue (Get-ECHashText -Text (ConvertTo-ECJson -Object $check.RuntimeBuildInfo)) -Force
        $Runtime|Add-Member -NotePropertyName RuntimeArguments -NotePropertyValue $serverArguments -Force
        $Runtime|Add-Member -NotePropertyName RuntimeEnvironment -NotePropertyValue $runtimeEnvironment -Force
        $Runtime|Add-Member -NotePropertyName RendererMode -NotePropertyValue $rendererMode -Force
        $Runtime|Add-Member -NotePropertyName JinjaEnabled -NotePropertyValue $jinjaEnabled -Force
        $Runtime|Add-Member -NotePropertyName ChatTemplateOverride -NotePropertyValue $templateOverride -Force
        $Runtime|Add-Member -NotePropertyName TemplateDeterminismStatus -NotePropertyValue ([string]$determinism.Status) -Force
        $Runtime|Add-Member -NotePropertyName TemplateDeterminismErrors -NotePropertyValue @($determinism.Errors) -Force
        $Runtime|Add-Member -NotePropertyName TemplateIdentitySHA256 -NotePropertyValue $templateIdentity -Force
    }
    return $Runtime
}
function Start-ECQwenRuntime {
    param($Runtime,[int]$ContextTokens=0)
    if($ContextTokens -le 0){$ContextTokens=[int]$Runtime.Context}
    if(@($Runtime.SupportedContextTiers|ForEach-Object {[int]$_}) -notcontains $ContextTokens){throw ('UnqualifiedQwenContextTier: '+$ContextTokens+' is not declared for '+$Runtime.ModelId)}
    Assert-ECNoKoboldRuntime
    if($Runtime.Kind -eq 'Qwen36'){[void](Start-Qwen36Server -GatePath $Runtime.GatePath -StatePath $Runtime.StatePath -RunRoot $script:ECRunRoot -ContextTokens $ContextTokens -QualifiedSmokeRecordPath ([string]$Runtime.PriorSmokeRecordPath))}
    else{[void](Start-Qwen4Server -WorkspaceRoot $script:ECWorkspace -GatePath $Runtime.GatePath -StatePath $Runtime.StatePath -RunRoot $script:ECRunRoot -ContextTokens $ContextTokens)}
    $Runtime.Context=$ContextTokens
    return (Confirm-ECQwenRuntimeIdentityContext -Runtime $Runtime -ExpectedContextTokens $ContextTokens)
}
function Set-ECQwenRuntimeContext {
    param($Runtime,[int]$ContextTokens)
    if(@($Runtime.SupportedContextTiers|ForEach-Object {[int]$_}) -notcontains $ContextTokens){throw ('UnqualifiedQwenContextTier: '+$ContextTokens+' is not declared for '+$Runtime.ModelId)}
    if([int]$Runtime.Context -eq $ContextTokens){
        return (Confirm-ECQwenRuntimeIdentityContext -Runtime $Runtime -ExpectedContextTokens $ContextTokens)
    }
    Stop-ECQwenRuntime -Runtime $Runtime|Out-Null
    Assert-ECNoKoboldRuntime
    if($Runtime.Kind -eq 'Qwen36'){[void](Start-Qwen36Server -GatePath $Runtime.GatePath -StatePath $Runtime.StatePath -RunRoot $script:ECRunRoot -ContextTokens $ContextTokens -QualifiedSmokeRecordPath ([string]$Runtime.PriorSmokeRecordPath))}
    else{[void](Start-Qwen4Server -WorkspaceRoot $script:ECWorkspace -GatePath $Runtime.GatePath -StatePath $Runtime.StatePath -RunRoot $script:ECRunRoot -ContextTokens $ContextTokens)}
    $Runtime.Context=$ContextTokens
    return (Confirm-ECQwenRuntimeIdentityContext -Runtime $Runtime -ExpectedContextTokens $ContextTokens)
}
function Stop-ECQwenRuntime {
    param($Runtime)
    if($Runtime.Kind -eq 'Qwen36'){Stop-Qwen36Server -StatePath $Runtime.StatePath}
    else{Stop-Qwen4Server -StatePath $Runtime.StatePath}
}

function Get-ECQwenCanonicalMessages {
    param($Scene)
    return ,@(
        [pscustomobject]@{role='system';content=[string]$Scene.SystemPrompt},
        [pscustomobject]@{role='user';content=[string]$Scene.UserPrompt}
    )
}
function ConvertTo-ECQwenRequestParameters {
    param($Parameters)
    $serialized=[ordered]@{}
    $thinkingFound=$false
    $thinkingEnabled=$false
    foreach($property in $Parameters.PSObject.Properties){
        switch -CaseSensitive ([string]$property.Name) {
            'temperature' {$serialized.temperature=$property.Value}
            'top_p' {$serialized.top_p=$property.Value}
            'top_k' {$serialized.top_k=$property.Value}
            'min_p' {$serialized.min_p=$property.Value}
            'presence_penalty' {$serialized.presence_penalty=$property.Value}
            'repetition_penalty' {$serialized.repeat_penalty=$property.Value}
            'enable_thinking' {
                if($property.Value -isnot [bool]){throw 'Qwen request serializer requires enable_thinking to be a Boolean.'}
                $thinkingFound=$true
                $thinkingEnabled=[bool]$property.Value
            }
            default {throw ('Unsupported canonical Qwen preset field; refusing silent request-field serialization: '+$property.Name)}
        }
    }
    if(-not $thinkingFound -or -not $thinkingEnabled){throw 'Qwen3.6 semantic pilot requires explicit enable_thinking=true.'}
    $serialized.chat_template_kwargs=[ordered]@{enable_thinking=$true}
    return [pscustomobject]$serialized
}
function New-ECQwenCompletionRequest {
    param([string]$ApiModelId,$Scene,$PresetParameters)
    $messages=Get-ECQwenCanonicalMessages -Scene $Scene
    $serialized=ConvertTo-ECQwenRequestParameters -Parameters $PresetParameters
    $body=[ordered]@{
        model=$ApiModelId
        messages=@(
            [ordered]@{role='system';content=[string]$Scene.SystemPrompt},
            [ordered]@{role='user';content=[string]$Scene.UserPrompt}
        )
        max_tokens=[int]$Scene.MaxTokens
        stream=$false
    }
    foreach($property in $serialized.PSObject.Properties){$body[$property.Name]=$property.Value}
    return [pscustomobject]@{
        Body=$body
        SerializedParameters=$serialized
        RequestJson=(ConvertTo-ECJson -Object $body)
        CanonicalMessages=$messages
        PromptInputFingerprintSHA256=(Get-ECQwenPromptInputFingerprint -Scene $Scene)
    }
}
function New-ECQwenMessagesCountRequest {
    param([string]$ApiModelId,$Scene)
    $messages=Get-ECQwenCanonicalMessages -Scene $Scene
    $body=[ordered]@{
        model=$ApiModelId
        system=[string]$Scene.SystemPrompt
        messages=@([ordered]@{role='user';content=[string]$Scene.UserPrompt})
        max_tokens=[int]$Scene.MaxTokens
        thinking=[ordered]@{type='enabled'}
    }
    return [pscustomobject]@{
        Body=$body
        RequestJson=(ConvertTo-ECJson -Object $body)
        CanonicalMessages=$messages
        PromptInputFingerprintSHA256=(Get-ECQwenPromptInputFingerprint -Scene $Scene)
    }
}
function Test-ECQwenMessageParity {
    param($CountRequest,$CompletionRequest)
    $errors=New-Object System.Collections.ArrayList
    $countBody=$CountRequest.Body
    $completionBody=$CompletionRequest.Body
    $countUser=@(Get-ECProperty -Object $countBody -Name 'messages' -Default @())|Select-Object -First 1
    $completionMessages=@(Get-ECProperty -Object $completionBody -Name 'messages' -Default @())
    if([string](Get-ECProperty -Object $countBody -Name 'system' -Default '') -cne [string](Get-ECProperty -Object $completionMessages[0] -Name 'content' -Default '')){
        [void]$errors.Add('SystemMessageContentMismatch')
    }
    if([string](Get-ECProperty -Object $countUser -Name 'role' -Default '') -cne [string](Get-ECProperty -Object $completionMessages[1] -Name 'role' -Default '') -or [string](Get-ECProperty -Object $countUser -Name 'content' -Default '') -cne [string](Get-ECProperty -Object $completionMessages[1] -Name 'content' -Default '')){
        [void]$errors.Add('UserMessageRoleOrContentMismatch')
    }
    if([string](Get-ECProperty -Object (Get-ECProperty -Object $countBody -Name 'thinking' -Default $null) -Name 'type' -Default '') -cne 'enabled'){
        [void]$errors.Add('CountRouteThinkingNotEnabled')
    }
    $completionThinking=Get-ECProperty -Object (Get-ECProperty -Object $completionBody -Name 'chat_template_kwargs' -Default $null) -Name 'enable_thinking' -Default $false
    if($completionThinking -isnot [bool] -or -not [bool]$completionThinking){[void]$errors.Add('CompletionRouteThinkingNotExplicitlyEnabled')}
    return [pscustomobject]@{Passed=($errors.Count -eq 0);Errors=@($errors.ToArray())}
}
function Get-ECQwenPromptInputFingerprint {
    param($Scene)
    $contract=[ordered]@{
        Messages=@(
            [ordered]@{role='system';content=[string]$Scene.SystemPrompt},
            [ordered]@{role='user';content=[string]$Scene.UserPrompt}
        )
        Thinking=[ordered]@{type='enabled';preserve_thinking=$false;reasoning_effort='server-default'}
    }
    return (Get-ECHashText -Text (ConvertTo-ECJson -Object $contract))
}
function Test-ECQwenTemplateDeterminism {
    param(
        [string]$RuntimeId,[string]$RuntimeSHA256,[string]$ModelSHA256,[string]$ApiModelId,
        $RuntimeBuildInfo,[string[]]$ServerArguments,$RuntimeEnvironment,
        [string]$RendererMode='',[bool]$JinjaEnabled=$true,[string]$ChatTemplateOverride=''
    )
    $errors=New-Object System.Collections.ArrayList
    if($RuntimeId -cne 'RustingStrata-1.8.9-Vulkan'){[void]$errors.Add('RuntimeVersionNotPinnedTo189')}
    if($RuntimeSHA256 -notmatch '^[0-9a-f]{64}$'){[void]$errors.Add('RuntimeSha256MissingOrInvalid')}
    if($ModelSHA256 -notmatch '^[0-9a-f]{64}$'){[void]$errors.Add('ModelSha256MissingOrInvalid')}
    if($ApiModelId -cne 'Qwen3.6-35B-A3B-UD-Q2_K_XL'){[void]$errors.Add('ApiModelIdNotExact')}
    if($null -eq $RuntimeBuildInfo -or [string]::IsNullOrWhiteSpace((ConvertTo-ECJson -Object $RuntimeBuildInfo))){[void]$errors.Add('RuntimeBuildInfoMissing')}
    $args=@($ServerArguments|ForEach-Object {[string]$_})
    if($args.Count -eq 0){[void]$errors.Add('ServerArgumentsMissing')}
    foreach($forbidden in @('--jinja','--chat-template','--chat-template-file','--chat-template-kwargs')){
        if(@($args|Where-Object {$_ -ieq $forbidden}).Count -gt 0){[void]$errors.Add(('TemplateOverrideArgumentPresent: '+$forbidden))}
    }
    if($RendererMode -cne 'GGUF_DEFAULT_TEMPLATE'){[void]$errors.Add('RendererModeNotPinnedToDefaultModelTemplate')}
    if($JinjaEnabled){[void]$errors.Add('JinjaModeMustRemainDisabledForThisRenderContract')}
    if(-not [string]::IsNullOrWhiteSpace($ChatTemplateOverride)){[void]$errors.Add('ChatTemplateOverrideMustBeEmpty')}
    $environmentNames=@()
    if($null -ne $RuntimeEnvironment){
        if($RuntimeEnvironment -is [System.Collections.IDictionary]){$environmentNames=@($RuntimeEnvironment.Keys|ForEach-Object {[string]$_})}
        else{$environmentNames=@($RuntimeEnvironment.PSObject.Properties|ForEach-Object {$_.Name})}
    }
    foreach($name in $environmentNames){
        if([string]$name -match '(?i)jinja|chat.?template|template.?path|prompt.?prefix|prompt.?suffix'){
            [void]$errors.Add(('TemplateAffectingEnvironmentPresent: '+$name))
        }
    }
    foreach($required in @('serve','--model','--gpu','--backend','vulkan','--ctx','4096','--threads','4','--addr','127.0.0.1:8081')){
        if($args -cnotcontains $required){[void]$errors.Add(('ExpectedServerArgumentMissing: '+$required))}
    }
    return [pscustomobject]@{
        Passed=($errors.Count -eq 0)
        Status=$(if($errors.Count -eq 0){'VERIFIED_DEFAULT_GGUF_TEMPLATE'}else{'UNVERIFIED'})
        Errors=@($errors.ToArray())
    }
}
function Get-ECQwenSceneContextPlan {
    param($Runtime,$Scene)
    $countResult=Get-ECQwenTokenCount -Runtime $Runtime -Scene $Scene
    $plan=New-ECQwenSceneContextPlan -ModelId ([string]$Runtime.ModelId) -SceneId ([string]$Scene.BenchmarkId) -PromptTokens ([int]$countResult.Tokens) -MaxTokens ([int]$Scene.MaxTokens) -TemplateReserveTokens ([int]$script:ECManifest.ContextPlanner.PromptTemplateReserveTokens) -SafetyMarginTokens ([int]$script:ECManifest.ContextPlanner.SafetyMarginTokens) -SupportedContextTiers @($Runtime.SupportedContextTiers)
    $plan|Add-Member -NotePropertyName PreflightCountRoute -NotePropertyValue ([string]$countResult.Route)
    $plan|Add-Member -NotePropertyName PreflightRequest -NotePropertyValue $countResult.Request
    $plan|Add-Member -NotePropertyName PreflightRequestJSON -NotePropertyValue $countResult.RequestJSON
    $plan|Add-Member -NotePropertyName PreflightResponse -NotePropertyValue $countResult.Response
    $plan|Add-Member -NotePropertyName PreflightMeasuredAt -NotePropertyValue $countResult.CountedAt
    if([string]$Runtime.Kind -eq 'Qwen36'){
        $promptFingerprint=[string]$countResult.PromptInputFingerprintSHA256
        $renderContract=Get-ECQwenRenderContractFingerprint -TemplateIdentitySHA256 ([string]$Runtime.TemplateIdentitySHA256) -PromptInputFingerprintSHA256 $promptFingerprint
        $plan|Add-Member -NotePropertyName PromptInputFingerprintSHA256 -NotePropertyValue $promptFingerprint
        $plan|Add-Member -NotePropertyName TemplateIdentitySHA256 -NotePropertyValue ([string]$Runtime.TemplateIdentitySHA256)
        $plan|Add-Member -NotePropertyName RenderContractSHA256 -NotePropertyValue $renderContract
        $plan|Add-Member -NotePropertyName TemplateDeterminismStatus -NotePropertyValue ([string]$Runtime.TemplateDeterminismStatus)
        $plan|Add-Member -NotePropertyName RenderedPromptSHA256 -NotePropertyValue $null
        $plan|Add-Member -NotePropertyName RenderedPromptHashAvailable -NotePropertyValue $false
        $plan|Add-Member -NotePropertyName TemplateReserveInterpretation -NotePropertyValue 'Additional fixed campaign headroom after the runtime-reported rendered-prompt count.'
    }
    return $plan
}
function Invoke-ECQwenJob {
    param($Runtime,$Job,$SceneInfo)
    $scene=$SceneInfo.Scene
    $plan=Get-ECQwenSceneContextPlan -Runtime $Runtime -Scene $scene
    if([int]$plan.ContextTokens -ne [int]$Runtime.Context){
        $Runtime=Set-ECQwenRuntimeContext -Runtime $Runtime -ContextTokens ([int]$plan.ContextTokens)
        $plan=Get-ECQwenSceneContextPlan -Runtime $Runtime -Scene $scene
        if([int]$plan.ContextTokens -ne [int]$Runtime.Context){throw 'SharedRuntimeIdentityFailure: applied Qwen context differs from the post-restart per-scene plan.'}
    }else{
        $Runtime=Confirm-ECQwenRuntimeIdentityContext -Runtime $Runtime -ExpectedContextTokens ([int]$plan.ContextTokens)
    }
    $tokenCount=[int]$plan.TokenizerPromptTokens
    $reserve=[int]$plan.TemplateReserveTokens
    $safety=[int]$plan.SafetyMarginTokens
    $serializedPresetParameters=$Job.Parameters
    $requestBuild=$null
    if([string]$Runtime.Kind -eq 'Qwen36'){
        if([string]$plan.PreflightCountRoute -cne '/v1/messages/count_tokens'){
            throw 'ScenePreflightFailure: Qwen3.6 request is missing the exact RustingStrata messages count-token preflight.'
        }
        $requestBuild=New-ECQwenCompletionRequest -ApiModelId ([string]$Runtime.ApiModelId) -Scene $scene -PresetParameters $Job.Parameters
        $countBuild=[pscustomobject]@{Body=$plan.PreflightRequest}
        $messageParity=Test-ECQwenMessageParity -CountRequest $countBuild -CompletionRequest $requestBuild
        if(-not $messageParity.Passed){throw ('ScenePreflightFailure: count/generation normalized message contract mismatch: '+(@($messageParity.Errors)-join '; '))}
        $body=$requestBuild.Body
        $serializedPresetParameters=$requestBuild.SerializedParameters
        $requestJson=$requestBuild.RequestJson
    }else{
        $body=[ordered]@{
            model=[string]$Runtime.ApiModelId
            messages=@(@{role='system';content=[string]$scene.SystemPrompt},@{role='user';content=[string]$scene.UserPrompt})
            max_tokens=[int]$scene.MaxTokens
            stream=$false
        }
        foreach($p in $Job.Parameters.PSObject.Properties){$body[$p.Name]=$p.Value}
        $requestJson=ConvertTo-ECJson -Object $body
    }
    $start=Get-Date
    $response=Invoke-RestMethod -Uri ($Runtime.Api+'/v1/chat/completions') -Method Post -ContentType 'application/json' -Body $requestJson -TimeoutSec 3600
    $choice=@(Get-ECProperty -Object $response -Name 'choices' -Default @())|Select-Object -First 1
    if($null -eq $choice){throw 'Qwen completion returned no choice.'}
    $message=Get-ECProperty -Object $choice -Name 'message' -Default $null
    $visible=[string](Get-ECProperty -Object $message -Name 'content' -Default '')
    $trace=[string](Get-ECProperty -Object $message -Name 'reasoning_content' -Default '')
    $finish=[string](Get-ECProperty -Object $choice -Name 'finish_reason' -Default '')
    $usage=Get-ECProperty -Object $response -Name 'usage' -Default $null
    $actualPrompt=Get-ECProperty -Object $usage -Name 'prompt_tokens' -Default $null
    $completion=Get-ECProperty -Object $usage -Name 'completion_tokens' -Default $null
    $actualFit=$false
    $promptCountParityPassed=$false
    if([string]$Runtime.Kind -eq 'Qwen36'){
        if($null -ne $actualPrompt){
            $promptCountParityPassed=([int]$actualPrompt -eq $tokenCount)
            $actualFit=($promptCountParityPassed -and ([int]$actualPrompt+$reserve+[int]$scene.MaxTokens+$safety -le [int]$Runtime.Context))
        }
    }elseif($null -ne $actualPrompt){
        $actualFit=([int]$actualPrompt+[int]$scene.MaxTokens+$safety -le [int]$Runtime.Context)
    }
    $warnings=New-Object System.Collections.ArrayList
    if($finish -ne 'stop'){[void]$warnings.Add(('finish_reason is not stop: '+$finish))}
    if($null -eq $actualPrompt){[void]$warnings.Add('usage.prompt_tokens absent; preflight parity is unconfirmed.')}
    elseif([string]$Runtime.Kind -eq 'Qwen36' -and -not $promptCountParityPassed){[void]$warnings.Add(('PromptCountParityFailure: preflight input_tokens='+$tokenCount+'; generation usage.prompt_tokens='+[int]$actualPrompt))}
    elseif(-not $actualFit){[void]$warnings.Add('Actual rendered prompt plus unchanged output and configured reserves exceeds qualified context.')}
    if([string]::IsNullOrWhiteSpace($visible)){[void]$warnings.Add('Visible assistant content is empty.')}
    $status='Completed';if($warnings.Count -gt 0){$status='CompletedWithWarnings'}
    $generationSeconds=((Get-Date)-$start).TotalSeconds
    $pacingDecision=Get-LocalAIThermalPacingDecision -GenerationSeconds $generationSeconds -PromptTokens $(if($null -ne $actualPrompt){[int]$actualPrompt}else{[int]$tokenCount}) -CompletionTokens $(if($null -ne $completion){[int]$completion}else{0}) -ConsecutiveHeavyRuns $script:ECConsecutiveHeavyRuns -TelemetryStatus 'Unavailable_TimerFallback'
    if($pacingDecision.WorkloadClass -in @('Heavy','VeryHeavy')){$script:ECConsecutiveHeavyRuns++}else{$script:ECConsecutiveHeavyRuns=0}
    $pacingWait=Wait-LocalAIThermalPacing -Decision $pacingDecision -Label ($Job.ModelId+'/'+$Job.SceneId)
    $runId=(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
    $promptHash=Get-ECHashText -Text (([string]$scene.SystemPrompt)+[Environment]::NewLine+[string]$scene.UserPrompt)
    $requestSha=Get-ECHashText -Text $requestJson
    $preflightRoute=[string](Get-ECProperty -Object $plan -Name 'PreflightCountRoute' -Default '')
    $preflightRequest=Get-ECProperty -Object $plan -Name 'PreflightRequest' -Default $null
    $preflightRequestJson=[string](Get-ECProperty -Object $plan -Name 'PreflightRequestJSON' -Default '')
    $preflightResponse=Get-ECProperty -Object $plan -Name 'PreflightResponse' -Default $null
    $preflightMeasuredAt=[string](Get-ECProperty -Object $plan -Name 'PreflightMeasuredAt' -Default '')
    $templateIdentity=[string](Get-ECProperty -Object $plan -Name 'TemplateIdentitySHA256' -Default '')
    $runtimeBuildInfo=Get-ECProperty -Object $Runtime -Name 'RuntimeBuildInfo' -Default $null
    $runtimeBuildInfoSha=[string](Get-ECProperty -Object $Runtime -Name 'RuntimeBuildInfoSHA256' -Default '')
    $runtimeArguments=@(Get-ECProperty -Object $Runtime -Name 'RuntimeArguments' -Default @())
    $runtimeEnvironment=Get-ECProperty -Object $Runtime -Name 'RuntimeEnvironment' -Default $null
    $rendererMode=[string](Get-ECProperty -Object $Runtime -Name 'RendererMode' -Default '')
    $jinjaEnabled=Get-ECProperty -Object $Runtime -Name 'JinjaEnabled' -Default $null
    $chatTemplateOverride=[string](Get-ECProperty -Object $Runtime -Name 'ChatTemplateOverride' -Default '')
    $templateDeterminism=[string](Get-ECProperty -Object $plan -Name 'TemplateDeterminismStatus' -Default 'NotApplicable')
    $promptFingerprint=[string](Get-ECProperty -Object $plan -Name 'PromptInputFingerprintSHA256' -Default '')
    $renderContract=[string](Get-ECProperty -Object $plan -Name 'RenderContractSHA256' -Default '')
    $record=[pscustomobject]@{
        SchemaVersion=1;RunId=$runId;CampaignId=$script:ECManifest.CampaignId;ManifestSHA256=$script:ECManifestHash;Phase=$Job.Phase;LaneId=$Job.LaneId;LaneType=$Job.LaneType
        ModelId=$Job.ModelId;ModelSHA256=$Runtime.ModelSHA256;RuntimeId=$Runtime.RuntimeId;RuntimeSHA256=$Runtime.RuntimeSHA256;ApiModelId=$Runtime.ApiModelId
        SceneId=$Job.SceneId;ScenePath=$SceneInfo.Path;SceneSHA256=$SceneInfo.SHA256;PromptSHA256=$promptHash;SourcePromptSHA256=$promptHash
        PresetId=$Job.PresetId;PresetParameters=$Job.Parameters;RequestedPresetParameters=$Job.Parameters;SerializedRequestParameters=$serializedPresetParameters
        PresetApplicationStatus=$(if([string]$Runtime.Kind -eq 'Qwen36'){'DOCUMENTED_API_FIELDS_SERIALIZED'}else{'Request fields serialized; runtime effect not independently confirmed'})
        PresetRuntimeEffectStatus=$(if([string]$Runtime.Kind -eq 'Qwen36'){'NOT_ECHOED_BY_RUNTIME'}else{'NOT_INDEPENDENTLY_CONFIRMED'})
        Repetition=$Job.Repetition;ContextTokens=$Runtime.Context;ContextPlan=$plan
        TokenizerContentTokens=$tokenCount;PreflightInputTokens=$tokenCount;PreflightCountRoute=$preflightRoute;PreflightRequest=$preflightRequest;PreflightRequestJSON=$preflightRequestJson;PreflightResponse=$preflightResponse;PreflightMeasuredAt=$preflightMeasuredAt
        TemplateReserveTokens=$reserve;SafetyMarginTokens=$safety;RequiredContextTokens=$plan.RequiredTokens
        QualifiedContextTiers=@($plan.SupportedContextTiers);ApiContextTokens=$Runtime.ApiContextTokens;ApiIdentityVerifiedAt=$Runtime.ApiIdentityVerifiedAt
        ActualPromptTokens=$actualPrompt;PromptCountParityPassed=[bool]$promptCountParityPassed;RequestedMaxTokens=$scene.MaxTokens;CompletionTokens=$completion;ContextFitConfirmed=[bool]$actualFit
        Request=$body;RequestJSON=$requestJson;RequestSHA256=$requestSha;RequestContractSHA256=$requestSha;Response=$response
        TemplateIdentitySHA256=$templateIdentity
        RuntimeBuildInfo=$runtimeBuildInfo;RuntimeBuildInfoSHA256=$runtimeBuildInfoSha
        RuntimeArguments=$runtimeArguments;RuntimeEnvironment=$runtimeEnvironment
        RendererMode=$rendererMode;JinjaEnabled=$jinjaEnabled;ChatTemplateOverride=$chatTemplateOverride
        TemplateDeterminismStatus=$templateDeterminism
        PromptInputFingerprintSHA256=$promptFingerprint;RenderContractSHA256=$renderContract
        RenderedPromptSHA256=$null;RenderedPromptHashAvailable=$false
        VisibleOutput=$visible;ReasoningContent=$trace;ReasoningSource=$(if($trace){'API message reasoning_content field'}else{'NotPresent'})
        FinishReason=$finish;Status=$status;Warnings=@($warnings.ToArray());StartedAt=$start.ToString('o');CompletedAt=(Get-Date).ToString('o')
        DurationSeconds=[math]::Round($generationSeconds,2);ThermalPacing=$pacingDecision;PacingWait=$pacingWait;RunnerSHA256=$script:ECRunnerHash;HumanReview='Pending';CreatedAt=(Get-Date).ToString('o')
    }
    return (Save-ECRunRecord -Record $record)
}
function Invoke-ECQwenPhase {
    param([string]$Phase)
    $state=Get-ECState
    $queued=@($state.Jobs|Where-Object {$_.Phase -eq $Phase -and $_.Status -eq 'Queued'}|Sort-Object SceneId,PresetId,Repetition)
    if($Phase -eq 'QWEN_PILOT_Q36' -and $queued.Count -gt 0){
        $pilotModel=Get-ECQwenDefinition -ModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL'
        $queued=@(Get-ECQwenOrderedPilotJobs -Jobs $queued -Model $pilotModel -PilotDefinition $script:ECManifest.QwenPilot)
    }
    if($queued.Count -eq 0){Write-Host ('No queued Qwen jobs in '+$Phase+'.') -ForegroundColor Yellow;return}
    $models=@($queued|Select-Object -ExpandProperty ModelId -Unique)
    foreach($modelId in $models){
        $modelJobs=@($queued|Where-Object {$_.ModelId -eq $modelId})
        try{$runtime=Get-ECQwenRuntimeInfo -ModelId $modelId}catch{
            $failure=$_.Exception.Message
            $live=Get-ECState
            foreach($original in $modelJobs){
                $job=@($live.Jobs|Where-Object {$_.JobId -eq $original.JobId})|Select-Object -First 1
                if($null -ne $job -and $job.Status -eq 'Queued'){
                    $job.Status='HeldForRepair';$job.LastError=$failure
                    $job.HoldReason='Shared Qwen model/runtime gate failure before generation; this model lane is held.'
                    $job.CompletedAt=(Get-Date).ToString('o')
                    $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;Status='HeldForRepair';FailureScope='SharedRuntime';Error=$failure;CompletedAt=$job.CompletedAt;GenerationDispatched=$false})
                }
            }
            Save-ECCampaignState -State $live
            Write-Host ('Held all queued jobs for '+$modelId+'; Qwen runtime definition/gate failed before generation: '+$failure) -ForegroundColor Red
            continue
        }
        $ceiling=Start-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace -MaximumPerformancePercent ([int]$script:ECManifest.ExecutionPolicy.ProcessorMaximumPerformanceCeilingPercent)
        $previousRunId=''
        if(Test-Path -LiteralPath $runtime.StatePath -PathType Leaf){
            try{$previousRunId=[string](Get-Content -LiteralPath $runtime.StatePath -Raw -Encoding UTF8|ConvertFrom-Json).RunId}catch{}
        }
        try{
            try{
                Assert-ECNoKoboldRuntime
                $runtime=Start-ECQwenRuntime -Runtime $runtime -ContextTokens ([int]$runtime.Context)
            }catch{
                $startupFailure=$_.Exception.Message
                $live=Get-ECState
                foreach($original in $modelJobs){
                    $job=@($live.Jobs|Where-Object {$_.JobId -eq $original.JobId})|Select-Object -First 1
                    if($null -ne $job -and $job.Status -eq 'Queued'){
                        $job.Status='HeldForRepair';$job.LastError=$startupFailure
                        $job.HoldReason='Shared Qwen runtime startup/API identity/context verification failed; all jobs for this model are held.'
                        $job.CompletedAt=(Get-Date).ToString('o')
                        $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;Status='HeldForRepair';FailureScope='SharedRuntime';Error=$startupFailure;CompletedAt=$job.CompletedAt;GenerationDispatched=$false})
                    }
                }
                Save-ECCampaignState -State $live
                Write-Host ('Held all queued jobs for '+$modelId+' after runtime startup verification failed: '+$startupFailure) -ForegroundColor Red
                continue
            }
            foreach($original in $modelJobs){
                $live=Get-ECState
                $job=@($live.Jobs|Where-Object {$_.JobId -eq $original.JobId})|Select-Object -First 1
                if($null -eq $job -or $job.Status -ne 'Queued'){continue}
                $job.Status='Running';$job.Attempts=[int]$job.Attempts+1;$job.StartedAt=(Get-Date).ToString('o');Save-ECCampaignState -State $live
                try{
                    $sceneInfo=Get-ECScene -SceneId ([string]$job.SceneId)
                    $record=Invoke-ECQwenJob -Runtime $runtime -Job $job -SceneInfo $sceneInfo
                    $job.RunId=$record.RunId;$job.EvidencePath=$record.EvidencePath;$job.CompletedAt=$record.CompletedAt
                    if($record.Status -eq 'Completed'){$job.Status='Completed'}else{$job.Status='CompletedWithWarnings';$job.LastError=($record.Warnings -join '; ')}
                    $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;RunId=$job.RunId;Status=$job.Status;EvidencePath=$job.EvidencePath;CompletedAt=$job.CompletedAt;Error=$job.LastError})
                    Save-ECCampaignState -State $live
                    if($job.Status -eq 'CompletedWithWarnings'){
                        $warningScope='Scene'
                        if([string]$runtime.Kind -eq 'Qwen36' -and [bool]$record.PromptCountParityPassed){$warningScope='Job'}
                        $targets=Get-ECQwenHoldTargets -Jobs $live.Jobs -ModelId $modelId -SceneId ([string]$job.SceneId) -FailureScope $warningScope
                        foreach($sibling in $targets){$sibling.Status='HeldForRepair';$sibling.HoldReason=$(if($warningScope -eq 'Scene'){'Same-scene rendered-prompt preflight/parity failure; all four conditions for this scene are held.'}else{'This individual request completed with warnings; independent scene and preset lanes remain eligible.'})}
                        if($targets.Count -gt 0){Save-ECCampaignState -State $live}
                    }
                }catch{
                    $job.Status='HeldForRepair';$job.LastError=$_.Exception.Message;$job.CompletedAt=(Get-Date).ToString('o')
                    $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;Status='HeldForRepair';Error=$job.LastError;CompletedAt=$job.CompletedAt})
                    $failureScope='Scene'
                    if([string]$runtime.Kind -eq 'Qwen36'){$failureScope=Get-ECQwenFailureScope -Message $job.LastError}
                    $targets=Get-ECQwenHoldTargets -Jobs $live.Jobs -ModelId $modelId -SceneId ([string]$job.SceneId) -FailureScope $failureScope
                    foreach($dependent in $targets){
                        $dependent.Status='HeldForRepair'
                        if($failureScope -eq 'SharedRuntime'){$dependent.HoldReason='Shared Qwen runtime identity/context/ownership failure; all queued jobs for this model are held.'}
                        else{$dependent.HoldReason='Scene-local context/tokenizer/prompt/transport failure; unrelated scenes remain queued.'}
                    }
                    Save-ECCampaignState -State $live
                    Write-Host ('Held '+$job.LaneId+': '+$job.LastError) -ForegroundColor Red
                }
            }
        }finally{
            $newRunId=''
            $newPid=0
            if(Test-Path -LiteralPath $runtime.StatePath -PathType Leaf){
                try{$liveState=Get-Content -LiteralPath $runtime.StatePath -Raw -Encoding UTF8|ConvertFrom-Json;$newRunId=[string]$liveState.RunId;$newPid=[int]$liveState.ProcessId}catch{}
            }
            if($newPid -gt 0 -and $newRunId -ne $previousRunId){
                try{Stop-ECQwenRuntime -Runtime $runtime|Out-Null}catch{Write-Host ('CRITICAL: new Qwen run unload/stop cleanup not confirmed; owner state retained for recovery. '+$_.Exception.Message) -ForegroundColor Red}
            }
            try{$restore=Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace;Write-Host ('Processor ceiling restore: '+$restore.Status+' | '+$restore.Message) -ForegroundColor Green}
            catch{Write-Host ('CRITICAL: exact processor ceiling restore failed; recovery journal preserved: '+$_.Exception.Message) -ForegroundColor Red;throw}
        }
    }
}

function Get-ECQwen36PilotReleaseDefinition {
    param([string]$ReleaseUnit,$Model,$PilotDefinition)
    $baselineMatch=[regex]::Match($ReleaseUnit,'^BASELINE:(BM-[A-Z]+-[0-9]{3})$')
    if($baselineMatch.Success){
        $sceneId=$baselineMatch.Groups[1].Value
        if(@($PilotDefinition.BaselineScenes|Where-Object {$_ -ceq $sceneId}).Count -ne 1){throw ('Unknown Qwen3.6 baseline scene release unit: '+$ReleaseUnit)}
        return [pscustomobject]@{
            ReleaseUnit=$ReleaseUnit;UnitType='BaselineScene';SceneId=$sceneId
            PresetId=[string]$Model.BaselinePreset.Id;Parameters=$Model.BaselinePreset.Parameters
            PilotLaneType='PilotBaseline';PresetIndex=-1
        }
    }
    $presetIndex=-1
    switch -CaseSensitive ($ReleaseUnit) {
        'PRESET-A' {$presetIndex=0}
        'PRESET-B' {$presetIndex=1}
        'PRESET-C' {$presetIndex=2}
        default {throw ('Unknown Qwen3.6 release unit: '+$ReleaseUnit)}
    }
    if($presetIndex -ge @($Model.CompoundPresets).Count){throw ('Qwen3.6 compound preset index is not present: '+$ReleaseUnit)}
    $probe=@($PilotDefinition.CompoundProbes|Where-Object {[int]$_.PresetIndex -eq $presetIndex})|Select-Object -First 1
    if($null -eq $probe){throw ('Qwen3.6 pilot manifest lacks the matching compound probe: '+$ReleaseUnit)}
    $condition=$Model.CompoundPresets[$presetIndex]
    if([string]$condition.ProbeScene -cne [string]$probe.SceneId){throw ('Qwen3.6 manifest preset/scene mismatch: '+$ReleaseUnit)}
    return [pscustomobject]@{
        ReleaseUnit=$ReleaseUnit;UnitType='CompoundFamily';SceneId=[string]$probe.SceneId
        PresetId=[string]$condition.Id;Parameters=$condition.Parameters
        PilotLaneType='PilotCompoundProbe';PresetIndex=$presetIndex
    }
}
function Get-ECQwen36HumanReviewEvidence {
    param($Job)
    if([string]$Job.ReviewStatus -cne 'APPROVE' -or [string]::IsNullOrWhiteSpace([string]$Job.ReviewPath) -or -not(Test-Path -LiteralPath ([string]$Job.ReviewPath) -PathType Leaf)){
        return [pscustomobject]@{Passed=$false;Review=$null;Reason='Individual APPROVE decision or review evidence file is missing.'}
    }
    try{$review=Get-Content -LiteralPath ([string]$Job.ReviewPath) -Raw -Encoding UTF8|ConvertFrom-Json}
    catch{return [pscustomobject]@{Passed=$false;Review=$null;Reason='Individual human-review evidence could not be read.'}}
    $passed=([string]$review.RunId -ceq [string]$Job.RunId -and [string]$review.Decision -ceq 'APPROVE')
    return [pscustomobject]@{Passed=[bool]$passed;Review=$review;Reason=$(if($passed){''}else{'Review evidence RunId or Decision does not match the pilot record.'})}
}

function Test-ECQwen36StoppedRuntimeRecord {
    param($Gate,$StoppedState,$OwnerStatus)
    $errors=New-Object System.Collections.ArrayList
    if([string](Get-ECProperty -Object $Gate -Name 'Status' -Default '') -cne 'Passed'){[void]$errors.Add('TechnicalGateNotPassed')}
    if([string](Get-ECProperty -Object $Gate -Name 'ModelId' -Default '') -cne 'Qwen3.6-35B-A3B-UD-Q2_K_XL'){[void]$errors.Add('GateModelIdMismatch')}
    if([string](Get-ECProperty -Object $Gate -Name 'RuntimeId' -Default '') -cne 'RustingStrata-1.8.9-Vulkan'){[void]$errors.Add('GateRuntimeIdMismatch')}
    if([string](Get-ECProperty -Object $Gate -Name 'ModelSha256' -Default '') -notmatch '^[0-9a-fA-F]{64}
    param($State,$Model,$PilotDefinition,[string]$ReleaseUnit)
    $definition=Get-ECQwen36PilotReleaseDefinition -ReleaseUnit $ReleaseUnit -Model $Model -PilotDefinition $PilotDefinition
    $matches=@($State.Jobs|Where-Object {
        $_.Phase -eq 'QWEN_PILOT_Q36' -and $_.LaneType -ceq $definition.PilotLaneType -and
        $_.SceneId -ceq $definition.SceneId -and $_.PresetId -ceq $definition.PresetId
    })
    $errors=New-Object System.Collections.ArrayList
    if($matches.Count -ne 1){[void]$errors.Add(('Expected one pilot job for '+$ReleaseUnit+'; found '+$matches.Count))}
    if($matches.Count -ne 1){return [pscustomobject]@{Ready=$false;Definition=$definition;Job=$null;Record=$null;Review=$null;Errors=@($errors.ToArray())}}
    $job=$matches[0]
    if([string]$job.Status -cne 'Completed'){[void]$errors.Add('Pilot job is not Completed without warnings.')}
    if([string]::IsNullOrWhiteSpace([string]$job.RunId) -or -not(Test-Path -LiteralPath ([string]$job.EvidencePath) -PathType Leaf)){[void]$errors.Add('Durable pilot RunId/evidence is missing.')}
    $record=$null
    if(Test-Path -LiteralPath ([string]$job.EvidencePath) -PathType Leaf){
        try{$record=Get-Content -LiteralPath ([string]$job.EvidencePath) -Raw -Encoding UTF8|ConvertFrom-Json}catch{[void]$errors.Add('Pilot evidence JSON cannot be read.')}
    }
    if($null -ne $record){
        if([string]$record.RunId -cne [string]$job.RunId){[void]$errors.Add('Pilot evidence RunId does not match queue state.')}
        if([string]$record.Status -cne 'Completed'){[void]$errors.Add('Pilot run record is not Completed.')}
        if([string]$record.FinishReason -cne 'stop'){[void]$errors.Add('Pilot finish_reason is not stop.')}
        if([string]::IsNullOrWhiteSpace([string]$record.VisibleOutput)){[void]$errors.Add('Pilot visible output is empty.')}
        if(@($record.Warnings).Count -ne 0){[void]$errors.Add('Pilot evidence contains warnings.')}
        if([int]$record.PreflightInputTokens -lt 1 -or [int]$record.ActualPromptTokens -ne [int]$record.PreflightInputTokens -or $record.PromptCountParityPassed -ne $true){[void]$errors.Add('Rendered prompt preflight/post-generation token-count parity failed.')}
        $sceneDefinitions=@($script:ECManifest.QwenScenes|Where-Object {$_.BenchmarkId -ceq [string]$job.SceneId})
        if($sceneDefinitions.Count -ne 1){[void]$errors.Add('Pilot scene is not uniquely registered in the unchanged Qwen scene manifest.')}
        elseif([int]$record.RequestedMaxTokens -ne [int]$sceneDefinitions[0].MaxTokens){[void]$errors.Add('Pilot requested output budget differs from the scene manifest.')}
        if($record.ContextFitConfirmed -ne $true -or [int]$record.ContextTokens -ne 4096){[void]$errors.Add('Pilot context fit is not confirmed at the sole qualified 4096 tier.')}
        if([int]$record.TemplateReserveTokens -ne [int]$script:ECManifest.ContextPlanner.PromptTemplateReserveTokens -or [int]$record.SafetyMarginTokens -ne [int]$script:ECManifest.ContextPlanner.SafetyMarginTokens){[void]$errors.Add('Pilot record does not retain the exact configured 384/192 reserves.')}
        if([int]$record.RequiredContextTokens -gt 4096){[void]$errors.Add('Pilot required context exceeds the sole qualified 4096 tier.')}
        if($record.RenderedPromptHashAvailable -ne $false -or $null -ne $record.RenderedPromptSHA256){[void]$errors.Add('Literal rendered-prompt hash must remain unavailable, not fabricated.')}
    }
    $review=Get-ECQwen36HumanReviewEvidence -Job $job
    if(-not $review.Passed){[void]$errors.Add($review.Reason)}
    return [pscustomobject]@{Ready=($errors.Count -eq 0);Definition=$definition;Job=$job;Record=$record;Review=$review.Review;Errors=@($errors.ToArray())}
}
function New-ECQwen36PilotReleaseCells {
    param($Model,$ReleaseDefinition,$PilotDefinition)
    $selectedScenes=@()
    if($ReleaseDefinition.UnitType -eq 'BaselineScene'){
        $selectedScenes=@($script:ECManifest.QwenScenes|Where-Object {$_.BenchmarkId -ceq $ReleaseDefinition.SceneId})
        if($selectedScenes.Count -ne 1){throw ('Qwen3.6 baseline scene is not uniquely registered: '+$ReleaseDefinition.SceneId)}
    }else{$selectedScenes=@($script:ECManifest.QwenScenes)}
    $cells=New-Object System.Collections.ArrayList
    foreach($scene in $selectedScenes){
        for($rep=1;$rep -le 3;$rep++){
            [void]$cells.Add([pscustomobject]@{
                ReleaseUnit=$ReleaseDefinition.ReleaseUnit
                UnitType=$ReleaseDefinition.UnitType
                SceneId=[string]$scene.BenchmarkId
                PresetId=[string]$ReleaseDefinition.PresetId
                Parameters=$ReleaseDefinition.Parameters
                Repetition=$rep
                ReuseCandidate=($ReleaseDefinition.UnitType -eq 'BaselineScene' -and $rep -eq 1)
            })
        }
    }
    return ,@($cells.ToArray())
}
function Test-ECQwen36BaselineReuse {
    param($Model,$SceneInfo,$PilotJob,$PilotRecord,$ReviewRecord,$StoppedRuntimeEvidence)
    $runtime=$StoppedRuntimeEvidence.Runtime
    $serverState=$StoppedRuntimeEvidence.State
    if($null -eq $runtime -or $null -eq $serverState){return [pscustomobject]@{Eligible=$false;Record=$null;Reasons=@('Validated archived stopped-runtime evidence was not supplied.')}}
    $runtimeArgs=@(Get-ECProperty -Object $serverState -Name 'ServerArguments' -Default @())
    $runtimeEnvironment=Get-ECProperty -Object $serverState -Name 'RuntimeEnvironment' -Default $null
    $buildInfo=Get-ECProperty -Object $PilotRecord -Name 'RuntimeBuildInfo' -Default $null
    $determinism=Test-ECQwenTemplateDeterminism -RuntimeId ([string]$runtime.RuntimeId) -RuntimeSHA256 ([string]$runtime.RuntimeSHA256) -ModelSHA256 ([string]$runtime.ModelSHA256) -ApiModelId ([string]$runtime.ModelApiName) -RuntimeBuildInfo $buildInfo -ServerArguments $runtimeArgs -RuntimeEnvironment $runtimeEnvironment -RendererMode ([string](Get-ECProperty -Object $serverState -Name 'RendererMode' -Default '')) -JinjaEnabled ([bool](Get-ECProperty -Object $serverState -Name 'JinjaEnabled' -Default $true)) -ChatTemplateOverride ([string](Get-ECProperty -Object $serverState -Name 'ChatTemplateOverride' -Default ''))
    if(-not $determinism.Passed){return [pscustomobject]@{Eligible=$false;Record=$null;Reasons=@('Template determinism failed: '+(@($determinism.Errors)-join '; '))}}
    $templateIdentity=Get-ECQwenTemplateIdentity -RuntimeId ([string]$runtime.RuntimeId) -RuntimeSHA256 ([string]$runtime.RuntimeSHA256) -ModelSHA256 ([string]$runtime.ModelSHA256) -ApiModelId ([string]$runtime.ModelApiName) -RuntimeBuildInfo $buildInfo -ServerArguments $runtimeArgs -RuntimeEnvironment $runtimeEnvironment -RendererMode ([string](Get-ECProperty -Object $serverState -Name 'RendererMode' -Default '')) -JinjaEnabled ([bool](Get-ECProperty -Object $serverState -Name 'JinjaEnabled' -Default $true)) -ChatTemplateOverride ([string](Get-ECProperty -Object $serverState -Name 'ChatTemplateOverride' -Default '')) -ContextTokens 4096
    $promptFingerprint=Get-ECQwenPromptInputFingerprint -Scene $SceneInfo.Scene
    $renderContract=Get-ECQwenRenderContractFingerprint -TemplateIdentitySHA256 $templateIdentity -PromptInputFingerprintSHA256 $promptFingerprint
    $request=New-ECQwenCompletionRequest -ApiModelId ([string]$runtime.ModelApiName) -Scene $SceneInfo.Scene -PresetParameters $Model.BaselinePreset.Parameters
    $reuse=Test-ECQwenPilotReuseEligibility -Record $PilotRecord -ExpectedModelId ([string]$Model.ModelId) -ExpectedApiModelId ([string]$runtime.ModelApiName) -ExpectedModelSHA256 ([string]$runtime.ModelSHA256) -ExpectedRuntimeId ([string]$runtime.RuntimeId) -ExpectedRuntimeSHA256 ([string]$runtime.RuntimeSHA256) -ExpectedSceneSHA256 ([string]$SceneInfo.SHA256) -ExpectedPromptInputFingerprintSHA256 $promptFingerprint -ExpectedTemplateIdentitySHA256 $templateIdentity -ExpectedRenderContractSHA256 $renderContract -ExpectedContextTokens 4096 -ExpectedMaxTokens ([int]$SceneInfo.Scene.MaxTokens) -ExpectedPresetId ([string]$Model.BaselinePreset.Id) -ExpectedPresetParameters $Model.BaselinePreset.Parameters -ExpectedSerializedPresetParameters $request.SerializedParameters -ExpectedRequestSHA256 (Get-ECHashText -Text $request.RequestJson) -ExpectedRunnerSHA256 $script:ECRunnerHash -ExpectedManifestSHA256 $script:ECManifestHash -ExpectedRuntimeArguments $runtimeArgs -ExpectedRuntimeEnvironment $runtimeEnvironment -ExpectedTemplateReserveTokens ([int]$script:ECManifest.ContextPlanner.PromptTemplateReserveTokens) -ExpectedSafetyMarginTokens ([int]$script:ECManifest.ContextPlanner.SafetyMarginTokens) -ReviewStatus ([string]$PilotJob.ReviewStatus) -ReviewRecord $ReviewRecord
    return $reuse
}
function Release-ECQwen36PilotUnit {
    param([string]$ReleaseUnit)
    $state=Get-ECState
    $model=Get-ECQwenDefinition -ModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL'
    $readiness=Test-ECQwen36PilotReleaseUnitReadiness -State $state -Model $model -PilotDefinition $script:ECManifest.QwenPilot -ReleaseUnit $ReleaseUnit
    if(-not $readiness.Ready){throw ('Qwen3.6 release unit '+$ReleaseUnit+' remains held: '+(@($readiness.Errors)-join '; '))}
    $releaseDefinition=$readiness.Definition
    $sceneInfo=Get-ECScene -SceneId ([string]$releaseDefinition.SceneId)
    $stoppedRuntimeEvidence=Get-ECQwen36StoppedRuntimeEvidence -Model $model
    $pilotContract=Test-ECQwen36PilotEvidenceContract -Model $model -ReleaseDefinition $releaseDefinition -PilotJob $readiness.Job -Record $readiness.Record -SceneInfo $sceneInfo -StoppedRuntimeEvidence $stoppedRuntimeEvidence
    if(-not $pilotContract.Passed){throw ('Qwen3.6 release unit '+$ReleaseUnit+' remains held by exact runtime/evidence revalidation: '+(@($pilotContract.Errors)-join '; '))}
    if($null -eq $state.PSObject.Properties['PilotReleaseUnits']){$state|Add-Member -NotePropertyName PilotReleaseUnits -NotePropertyValue @()}
    if(@($state.PilotReleaseUnits|Where-Object {$_.ReleaseUnit -ceq $ReleaseUnit -and $_.Decision -ceq 'RELEASED'}).Count -gt 0){throw ('Qwen3.6 release unit was already released: '+$ReleaseUnit)}
    $cells=New-ECQwen36PilotReleaseCells -Model $model -ReleaseDefinition $releaseDefinition -PilotDefinition $script:ECManifest.QwenPilot
    $reuse=$null
    $reuseReasons=@('Compound probes are pilot-only and categorically ineligible for matrix reuse.')
    if($releaseDefinition.UnitType -eq 'BaselineScene'){
        $reuseCheck=Test-ECQwen36BaselineReuse -Model $model -SceneInfo $sceneInfo -PilotJob $readiness.Job -PilotRecord $readiness.Record -ReviewRecord $readiness.Review -StoppedRuntimeEvidence $stoppedRuntimeEvidence
        if($reuseCheck.Eligible){$reuse=$reuseCheck.Record;$reuseReasons=@()}
        else{$reuseReasons=@($reuseCheck.Reasons)}
    }
    $releaseTag='RELEASE-Q36-'+($ReleaseUnit -replace '[^A-Za-z0-9]+','-')
    Write-Host ('Release unit: '+$ReleaseUnit)
    Write-Host ('Pilot RunId: '+[string]$readiness.Job.RunId+' | Scene='+[string]$readiness.Job.SceneId+' | Preset='+[string]$readiness.Job.PresetId+' | Review=APPROVE')
    Write-Host ('Cells to create: '+$cells.Count+' | Exact baseline reuse: '+[bool]($null -ne $reuse))
    if($reuseReasons.Count -gt 0){Write-Host ('Pilot remains fresh evidence only: '+($reuseReasons -join '; ')) -ForegroundColor Yellow}
    $answer=Read-Host ('Type '+$releaseTag+' to release only this unit')
    if($answer -cne $releaseTag){Write-Host 'Selected Qwen3.6 release unit remains held.' -ForegroundColor Yellow;return}
    foreach($cell in $cells){
        $job=New-ECJob -Phase 'QWEN_FULL_Q36' -ModelId $model.ModelId -SceneId $cell.SceneId -PresetId $cell.PresetId -Parameters $cell.Parameters -Repetition ([int]$cell.Repetition) -LaneType 'FullMatrix'
        if($cell.ReuseCandidate -and $null -ne $reuse){
            $job.Status='Completed';$job.RunId=$reuse.RunId;$job.EvidencePath=$reuse.EvidencePath
            $job.ReuseFromPilotRunId=$reuse.RunId;$job.CompletedAt=(Get-Date).ToString('o')
            $job.ReviewStatus='APPROVE';$job.ReviewPath=$readiness.Job.ReviewPath
            $job.HoldReason='Pilot baseline reused after exact model/runtime/API/template/render-contract/context/output/preset/request/runner/manifest and human-review checks.'
        }
        $state.Jobs=@($state.Jobs)+@($job)
    }
    $releaseRecord=[pscustomobject]@{
        ReleaseUnit=$ReleaseUnit;UnitType=$releaseDefinition.UnitType;Decision='RELEASED'
        PilotRunIds=@([string]$readiness.Job.RunId);ReviewPath=[string]$readiness.Job.ReviewPath
        Reviewer=[string]$readiness.Review.Reviewer;ReviewedAt=[string]$readiness.Review.ReviewedAt
        ReleasedAt=(Get-Date).ToString('o');CellsCreated=$cells.Count
        ReusedPilotRunId=$(if($null -ne $reuse){[string]$reuse.RunId}else{''})
        ReuseDeniedReasons=@($reuseReasons)
    }
    $state.PilotReleaseUnits=@($state.PilotReleaseUnits)+@($releaseRecord)
    $allPilot=@($state.Jobs|Where-Object {$_.Phase -eq 'QWEN_PILOT_Q36'})
    if($allPilot.Count -eq 7 -and @($allPilot|Where-Object {$_.Status -ne 'Completed' -or $_.ReviewStatus -ne 'APPROVE'}).Count -eq 0){
        $allReviewEvidence=$true
        foreach($candidate in $allPilot){if(-not (Get-ECQwen36HumanReviewEvidence -Job $candidate).Passed){$allReviewEvidence=$false}}
        if($allReviewEvidence){
            $summary=Get-ECProperty -Object $state.PilotReviews -Name $model.ModelId -Default $null
            if($null -eq $summary){$summary=[pscustomobject]@{};$state.PilotReviews|Add-Member -NotePropertyName $model.ModelId -NotePropertyValue $summary}
            $summary|Add-Member -NotePropertyName Decision -NotePropertyValue 'APPROVE' -Force
            $summary|Add-Member -NotePropertyName ReviewedAt -NotePropertyValue (Get-Date).ToString('o') -Force
            $summary|Add-Member -NotePropertyName Reviewer -NotePropertyValue 'Local operator; all seven individual pilot reviews approved' -Force
        }
    }
    Save-ECCampaignState -State $state
    Write-Host ('Released '+$ReleaseUnit+': '+$cells.Count+' cells; reused '+[int]($null -ne $reuse)+' baseline run(s); fresh generations='+($cells.Count-[int]($null -ne $reuse))+'.') -ForegroundColor Green
}
function Release-ECQwenFullQueue {
    param([string]$ModelId,[string]$ReleaseUnit='')
    if($ModelId -like 'Qwen3.6*'){
        if([string]::IsNullOrWhiteSpace($ReleaseUnit)){
            $ReleaseUnit=Read-Host 'Release unit: BASELINE:BM-CHRON-001, BASELINE:BM-SYNTH-001, BASELINE:BM-WRITE-001, BASELINE:BM-SEMANTIC-001, PRESET-A, PRESET-B, or PRESET-C'
        }
        Release-ECQwen36PilotUnit -ReleaseUnit $ReleaseUnit
        return
    }
    $state=Get-ECState
    $model=Get-ECQwenDefinition -ModelId $ModelId
    $phase='QWEN_PILOT_Q4';if($ModelId -like 'Qwen3.6*'){$phase='QWEN_PILOT_Q36'}
    $pilot=@($state.Jobs|Where-Object {$_.Phase -eq $phase -and $_.Status -in @('Completed','CompletedWithWarnings')})
    if($pilot.Count -ne 7 -or @($pilot|Where-Object {$_.Status -ne 'Completed'}).Count -gt 0){throw 'All seven pilot jobs must complete without warnings before release.'}
    if(@($pilot|Where-Object {$_.ReviewStatus -ne 'APPROVE'}).Count -gt 0){throw 'Each of the seven pilot outputs must be individually reviewed and marked APPROVE in the review menu before full-queue release.'}
    $answer=Read-Host ('Review all seven pilot outputs for '+$ModelId+' and type APPROVE to create the 48-run matrix')
    if($answer -cne 'APPROVE'){Write-Host 'Full queue remains unreleased.' -ForegroundColor Yellow;return}
    if($null -eq $state.PilotReviews.PSObject.Properties[$ModelId]){$state.PilotReviews|Add-Member -NotePropertyName $ModelId -NotePropertyValue ([pscustomobject]@{Decision='APPROVE';ReviewedAt=(Get-Date).ToString('o');Reviewer='Local operator'})}
    else{$state.PilotReviews.$ModelId.Decision='APPROVE';$state.PilotReviews.$ModelId.ReviewedAt=(Get-Date).ToString('o')}
    $reuseCount=0
    foreach($scene in @($script:ECManifest.QwenScenes)){
        $pilotJob=@($pilot|Where-Object {$_.SceneId -eq $scene.BenchmarkId -and $_.LaneType -eq 'PilotBaseline'})|Select-Object -First 1
        $reuse=$null
        if($pilotJob -and (Test-Path -LiteralPath $pilotJob.EvidencePath -PathType Leaf)){
            $rec=Get-Content -LiteralPath $pilotJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
            $expectedRuntimeHash='';$expectedModelHash=''
            if($ModelId -like 'Qwen3.6*'){$gate=Get-Content -LiteralPath (Join-Path $script:ECWorkspace 'Launcher\State\Qwen36RustingStrata189Gate.json') -Raw -Encoding UTF8|ConvertFrom-Json;$expectedRuntimeHash=$gate.RuntimeSha256;$expectedModelHash=$gate.ModelSha256}
            else{$gate=Get-Content -LiteralPath (Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataGate.json') -Raw -Encoding UTF8|ConvertFrom-Json;$expectedRuntimeHash=$gate.Runtime.Sha256;$expectedModelHash=$gate.FirstShard.Sha256}
            $sceneNow=Get-ECScene -SceneId $scene.BenchmarkId
            $expectedPromptHash=Get-ECHashText -Text (([string]$sceneNow.Scene.SystemPrompt)+[Environment]::NewLine+[string]$sceneNow.Scene.UserPrompt)
            $expectedParameters=ConvertTo-ECJson -Object $model.BaselinePreset.Parameters
            $actualParameters=ConvertTo-ECJson -Object $rec.PresetParameters
            $exact=($rec.ModelId -eq $ModelId -and $rec.RuntimeSHA256 -eq $expectedRuntimeHash -and $rec.ModelSHA256 -eq $expectedModelHash -and $rec.SceneSHA256 -eq $sceneNow.SHA256 -and $rec.PromptSHA256 -eq $expectedPromptHash -and $rec.ContextTokens -eq 4096 -and $rec.RequestedMaxTokens -eq $scene.MaxTokens -and $rec.PresetId -eq $model.BaselinePreset.Id -and $actualParameters -eq $expectedParameters -and $rec.RunnerSHA256 -eq $script:ECRunnerHash -and $rec.FinishReason -eq 'stop' -and $rec.ContextFitConfirmed -eq $true -and -not [string]::IsNullOrWhiteSpace([string]$rec.ApiModelId) -and [string]$rec.Status -eq 'Completed')
            if($exact){$reuse=$rec}
        }
        $conditions=@([pscustomobject]@{Id=$model.BaselinePreset.Id;Parameters=$model.BaselinePreset.Parameters})+@($model.CompoundPresets)
        foreach($condition in $conditions){for($rep=1;$rep -le 3;$rep++){
            $job=New-ECJob -Phase $(if($ModelId -like 'Qwen3.6*'){'QWEN_FULL_Q36'}else{'QWEN_FULL_Q4'}) -ModelId $ModelId -SceneId $scene.BenchmarkId -PresetId $condition.Id -Parameters $condition.Parameters -Repetition $rep -LaneType 'FullMatrix'
            if($condition.Id -eq $model.BaselinePreset.Id -and $rep -eq 1 -and $null -ne $reuse){$job.Status='Completed';$job.RunId=$reuse.RunId;$job.EvidencePath=$reuse.EvidencePath;$job.ReuseFromPilotRunId=$reuse.RunId;$job.CompletedAt=(Get-Date).ToString('o');$job.HoldReason='Pilot baseline reused after exact model/runtime/scene/context/output/preset/runner checks.';$reuseCount++}
            $state.Jobs=@($state.Jobs)+@($job)
        }}
    }
    Save-ECCampaignState -State $state
    Write-Host ('Full Qwen matrix released. 48 cells; reused '+$reuseCount+' pilot baseline runs; additional generation count='+(48-$reuseCount)+'.') -ForegroundColor Green
}
function Invoke-ECLegacyCore {
    $state=Get-ECState
    $pending=@($state.Jobs|Where-Object {$_.Phase -eq 'LEGACY_CORE' -and $_.Status -eq 'Queued'})
    if($pending.Count -eq 0){Write-Host 'No queued legacy core jobs.' -ForegroundColor Yellow;return}
    Invoke-ECLegacyPhase -Phase 'LEGACY_CORE'
}
function Release-ECNemotronConditional {
    $state=Get-ECState
    $core=@($state.Jobs|Where-Object {$_.Phase -eq 'LEGACY_CORE' -and $_.ModelId -eq 'Nemotron-3-Nano-4B' -and $_.SceneId -eq 'BM-CHRON-001'})
    if($core.Count -ne 6 -or @($core|Where-Object {$_.Status -ne 'Completed' -or $_.ReviewStatus -ne 'APPROVE'}).Count -gt 0){throw 'All six Nemotron N1/N4 core outputs must complete and be individually reviewed APPROVE before conditional release.'}
    $n4=@($core|Where-Object {$_.PresetId -eq 'NEMO-N4-SPECB'})
    $n1=@($core|Where-Object {$_.PresetId -eq 'NEMO-N1-BASE'})
    if($n4.Count -ne 3 -or $n1.Count -ne 3){throw 'Expected three official N1 baseline and three N4 candidate core results.'}
    $jobs=@($state.Jobs|Where-Object {$_.Phase -eq 'NEMOTRON_CONDITIONAL' -and $_.Status -eq 'HeldForReview'})
    if($jobs.Count -ne 6){throw 'Conditional Nemotron batch not found or already released.'}
    $rationale=Read-Host 'Record why N4 is repeatably better than official N1 without a hard provenance/constraint failure'
    if([string]::IsNullOrWhiteSpace($rationale)){throw 'A human comparison rationale is required; conditional lane remains held.'}
    $answer=Read-Host 'Type RELEASE-NEMOTRON-CONDITIONAL to release six one-factor follow-ups'
    if($answer -cne 'RELEASE-NEMOTRON-CONDITIONAL'){return}
    foreach($job in $jobs){$job.Status='Queued';$job.HoldReason='Human-reviewed repeatable N4 advantage; rationale='+$rationale}
    if($null -eq $state.PSObject.Properties['ConditionalReleaseNotes']){$state|Add-Member -NotePropertyName ConditionalReleaseNotes -NotePropertyValue ([pscustomobject]@{})}
    $state.ConditionalReleaseNotes|Add-Member -NotePropertyName Nemotron -NotePropertyValue ([pscustomobject]@{Rationale=$rationale;ReleasedAt=(Get-Date).ToString('o');CoreRunIds=@($core|ForEach-Object {$_.RunId})}) -Force
    Save-ECCampaignState -State $state
}
function Release-ECWinnerCrossValidation {
    param([ValidateSet('Gemma-4-26B-A4B','Phi-4-mini-instruct')][string]$ModelId,[string]$WinnerPresetId)
    $model=Get-ECModelDefinition -ModelId $ModelId
    $allowed=@($model.PrimaryConditions|ForEach-Object {$_.Id})
    if($allowed -notcontains $WinnerPresetId){throw 'Selected winner is not one of the tested primary conditions.'}
    $stateBefore=Get-ECState
    $primary=@($stateBefore.Jobs|Where-Object {$_.ModelId -eq $ModelId -and $_.SceneId -eq $model.PrimaryScene})
    if($primary.Count -eq 0 -or @($primary|Where-Object {$_.Status -ne 'Completed' -or $_.ReviewStatus -ne 'APPROVE'}).Count -gt 0){throw 'Every primary-ladder output must complete and be individually reviewed APPROVE before selecting the winner.'}
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.ModelId -eq $ModelId -and $_.LaneType -eq 'WinnerCrossValidation' -and $_.Status -eq 'HeldForReview'})
    if($jobs.Count -ne 3){throw 'Expected exactly three held winner cross-validation requests.'}
    $winner=@($model.PrimaryConditions|Where-Object {$_.Id -eq $WinnerPresetId})|Select-Object -First 1
    foreach($job in $jobs){$job.PresetId=$WinnerPresetId;$job.Parameters=$winner.Parameters;$job.JobId=$job.Phase+'|'+$job.ModelId+'|'+$job.SceneId+'|'+$WinnerPresetId+'|R'+$job.Repetition;$job.Status='Queued';$job.HoldReason='Released after human winner selection: '+$WinnerPresetId}
    $state.WinnerSelections|Add-Member -NotePropertyName $ModelId -NotePropertyValue ([pscustomobject]@{WinnerPresetId=$WinnerPresetId;SelectedAt=(Get-Date).ToString('o')}) -Force
    Save-ECCampaignState -State $state
}
function Set-ECJobReview {
    param([string]$RunId,[ValidateSet('APPROVE','HOLD','REJECT')][string]$Decision,[string]$Comment='')
    $state=Get-ECState
    $job=@($state.Jobs|Where-Object {$_.RunId -eq $RunId})|Select-Object -First 1
    if($null -eq $job -or -not(Test-Path -LiteralPath $job.EvidencePath -PathType Leaf)){throw 'RunId/evidence file not found in campaign index.'}
    if([string]$job.Phase -eq 'BM_DISTILL_PACKET' -and $Decision -eq 'APPROVE'){
        $packet=Get-Content -LiteralPath $job.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
        if([string]$job.Status -ne 'Completed' -or $null -eq $packet.ComponentPacketValidation -or $packet.ComponentPacketValidation.Passed -ne $true){throw 'Packet approval requires completed generation and deterministic PASS.'}
        if([string]::IsNullOrWhiteSpace($Comment)){throw 'Human semantic-review comment is required for BM-DISTILL packet approval.'}
    }
    $reviewedAt=Get-Date
    $review=[pscustomobject]@{RunId=$RunId;Decision=$Decision;Comment=$Comment;ReviewedAt=$reviewedAt.ToString('o');Reviewer='Local operator'}
    $reviewPath=Join-Path $script:ECReviewRoot ($RunId+'.review.'+$reviewedAt.ToString('yyyyMMdd_HHmmss_fff')+'.json')
    Write-ECJson -Object $review -Path $reviewPath -NoOverwrite
    if($null -eq $job.PSObject.Properties['ReviewHistory']){$job|Add-Member -NotePropertyName ReviewHistory -NotePropertyValue @()}
    $job.ReviewHistory=@($job.ReviewHistory)+@($review)
    $job.ReviewStatus=$Decision;$job.ReviewPath=$reviewPath
    Save-ECCampaignState -State $state
}
function Resume-ECInterruptedJobs {
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.Status -eq 'Interrupted'})
    if($jobs.Count -eq 0){Write-Host 'No interrupted campaign jobs.' -ForegroundColor Yellow;return}
    $answer=Read-Host ('After checking the previous attempt/evidence, type RESUME to requeue '+$jobs.Count+' interrupted jobs')
    if($answer -cne 'RESUME'){return}
    foreach($job in $jobs){$job.Status='Queued';$job.HoldReason='Explicit RESUME after process interruption; previous attempt remains in AttemptHistory.'}
    Save-ECCampaignState -State $state
}
function Resume-ECHeldLane {
    param([string]$ModelId,[string]$SceneId)
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.ModelId -eq $ModelId -and $_.SceneId -eq $SceneId -and $_.Status -eq 'HeldForRepair'})
    if($jobs.Count -eq 0){Write-Host 'No held jobs found for that model/scene.' -ForegroundColor Yellow;return}
    $answer=Read-Host ('After repairing the cause and reviewing prior evidence, type RESUME to release '+$jobs.Count+' held jobs')
    if($answer -cne 'RESUME'){return}
    foreach($job in $jobs){$job.Status='Queued';$job.HoldReason='Manually resumed after repair; prior attempts remain in AttemptHistory.'}
    Save-ECCampaignState -State $state
}
function Invoke-ECQwen4TechnicalQualification {
    Assert-ECNoKoboldRuntime
    $ceiling=Start-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace -MaximumPerformancePercent ([int]$script:ECManifest.ExecutionPolicy.ProcessorMaximumPerformanceCeilingPercent)
    try{
        $model=Get-ECQwenDefinition -ModelId 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS'
        $life=Join-Path $script:ECQwenModuleRoot 'Qwen4RustingStrataLifecycle.ps1'
        if(-not(Test-Path -LiteralPath $life -PathType Leaf)){throw 'Qwen4 lifecycle adapter is missing.'}
        . $life
        $gatePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataGate.json'
        $statePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataServer.json'
        $null=Invoke-Qwen4TechnicalQualification -WorkspaceRoot $script:ECWorkspace -ModelDefinition $model -GatePath $gatePath -StatePath $statePath -RunRoot $script:ECRunRoot
        $state=Get-ECState
        foreach($job in @($state.Jobs|Where-Object {$_.Phase -eq 'QWEN_PILOT_Q4' -and $_.Status -eq 'HeldForRepair'})){$job.Status='Queued';$job.HoldReason='Technical Qwen4 exact-input/runtime/API/unload/stop qualification passed.'}
        Save-ECCampaignState -State $state
        Write-Host 'Qwen4 cleared for its seven-request semantic pilot only.' -ForegroundColor Green
    }finally{
        $restore=Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace
        Write-Host ('Qwen4 technical qualification processor ceiling restore: '+$restore.Status+' | '+$restore.Message) -ForegroundColor Green
    }
}
function Show-ECCampaignStatus {
    $state=Get-ECState
    Write-Host ''
    Write-Host 'INTEGRATED EXECUTION CAMPAIGN v0.5' -ForegroundColor Cyan
    Write-Host ('Manifest SHA-256: '+$script:ECManifestHash) -ForegroundColor DarkGray
    foreach($group in @($state.Jobs|Group-Object Phase)){
        $counts=@($group.Group|Group-Object Status|ForEach-Object {$_.Name+'='+$_.Count}) -join ', '
        Write-Host ($group.Name+': '+$counts)
    }
    Write-Host 'Qwen pilot reviews:'
    foreach($model in @($script:ECManifest.QwenModels)){
        $decision=Get-ECProperty -Object $state.PilotReviews -Name ([string]$model.ModelId) -Default $null
        $text='PENDING';if($null -ne $decision){$text=[string]$decision.Decision}
        Write-Host ('  '+$model.ModelId+': '+$text)
    }
    Write-Host ''
}
function Export-ECReviewPacket {
    $state=Get-ECState
    $records=@()
    foreach($job in @($state.Jobs|Where-Object {$_.EvidencePath -and (Test-Path -LiteralPath $_.EvidencePath -PathType Leaf)})){
        $run=Get-Content -LiteralPath $job.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
        $records+=@([pscustomobject]@{JobId=$job.JobId;RunId=$job.RunId;Phase=$job.Phase;ModelId=$job.ModelId;SceneId=$job.SceneId;PresetId=$job.PresetId;Repetition=$job.Repetition;Status=$job.Status;EvidencePath=$job.EvidencePath;VisibleOutput=$run.VisibleOutput;ReasoningContent=$run.ReasoningContent;Warnings=$run.Warnings})
    }
    $packet=[pscustomobject]@{CampaignId=$state.CampaignId;CreatedAt=(Get-Date).ToString('o');ManifestSHA256=$script:ECManifestHash;RunnerSHA256=$script:ECRunnerHash;PilotReviews=$state.PilotReviews;WinnerSelections=$state.WinnerSelections;ComponentReviews=(Get-ECProperty -Object $state -Name 'ComponentReviews' -Default $null);Runs=$records}
    $path=Join-Path $script:ECReviewRoot ('CampaignReview_'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.json')
    Write-ECJson -Object $packet -Path $path -NoOverwrite
    Write-Host ('Review packet created: '+$path) -ForegroundColor Green
    Start-Process -FilePath 'explorer.exe' -ArgumentList ('"'+$script:ECReviewRoot+'"')|Out-Null
}
function Get-ECRouteFixtureResult {
    param([ValidateSet('A','B')][string]$Scenario)
    $safety=512;$auditWindow=12288;$auditMaxOutput=768
    if($Scenario -eq 'A'){
        $inputTokens=11300;$requestedOutputTokens=640;$required=$inputTokens+$requestedOutputTokens+$safety
        $distillInput=11300;$distillMaxOutput=3072;$distillWindow=16384;$distillRequired=$distillInput+$distillMaxOutput+$safety
        $passed=($required -gt $auditWindow) -and ($distillRequired -le $distillWindow) -and ($requestedOutputTokens -le $auditMaxOutput)
        return [pscustomobject]@{Scenario='A';InputTokens=$inputTokens;RequestedOutputTokens=$requestedOutputTokens;SafetyMarginTokens=$safety;AuditContextWindow=$auditWindow;AuditRequiredTokens=$required;DirectAuditFits=$false;DistillerInputTokens=$distillInput;DistillerMaxOutputTokens=$distillMaxOutput;DistillerContextWindow=$distillWindow;DistillerRequiredTokens=$distillRequired;DistillerFits=($distillRequired -le $distillWindow);Route=@('DISTILL-4B','AUDIT-26B');Qualification='SyntheticOnly';Passed=[bool]$passed;Note='The distilled packet must be recounted before AUDIT-26B; no token count is assumed for its output.'}
    }
    $inputTokens=5500;$requestedOutputTokens=640;$required=$inputTokens+$requestedOutputTokens+$safety;$fits=$required -le $auditWindow
    return [pscustomobject]@{Scenario='B';InputTokens=$inputTokens;RequestedOutputTokens=$requestedOutputTokens;SafetyMarginTokens=$safety;AuditContextWindow=$auditWindow;AuditRequiredTokens=$required;DirectAuditFits=[bool]$fits;Route=@('AUDIT-26B');Qualification='SyntheticOnly';Passed=[bool]$fits;Note='Direct qualified auditor route; no distiller or writer is added.'}
}
function Invoke-ECRouteFixturePhase {
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.Phase -eq 'BM_ROUTE_FIXTURE' -and $_.Status -eq 'Queued'})
    if($jobs.Count -eq 0){Write-Host 'No queued BM-ROUTE-001 synthetic fixtures.' -ForegroundColor Yellow;return}
    $sceneInfo=Get-ECScene -SceneId 'BM-ROUTE-001'
    foreach($original in $jobs){
        $live=Get-ECState;$job=@($live.Jobs|Where-Object {$_.JobId -eq $original.JobId})|Select-Object -First 1
        if($null -eq $job -or $job.Status -ne 'Queued'){continue}
        $job.Status='Running';$job.Attempts=[int]$job.Attempts+1;$job.StartedAt=(Get-Date).ToString('o');Save-ECCampaignState -State $live
        try{
            $route=Get-ECRouteFixtureResult -Scenario ([string]$job.Parameters.Scenario)
            $runId=(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
            $record=[pscustomobject]@{SchemaVersion=1;RunId=$runId;CampaignId=$script:ECManifest.CampaignId;Phase=$job.Phase;ComponentId=$job.ComponentId;ExecutionKind='DeterministicFixture';GenerativeCalls=0;LaneId=$job.LaneId;LaneType=$job.LaneType;ModelId='DeterministicController';RuntimeId='None';SceneId=$job.SceneId;ScenePath=$sceneInfo.Path;SceneSHA256=$sceneInfo.SHA256;PresetId=$job.PresetId;Scenario=[string]$job.Parameters.Scenario;RouteEvidence=$route;SourceVersion=[string]$sceneInfo.Scene.SourceVersion;Status=$(if($route.Passed){'Completed'}else{'CompletedWithWarnings'});SyntheticOnly=$true;RoleQualificationChanged=$false;SemanticStatus='PENDING_HUMAN_REVIEW';StartedAt=$job.StartedAt;CompletedAt=(Get-Date).ToString('o');HumanReview='Pending';RunnerSHA256=$script:ECRunnerHash;CreatedAt=(Get-Date).ToString('o')}
            $saved=Save-ECRunRecord -Record $record
            $job.RunId=$saved.RunId;$job.EvidencePath=$saved.EvidencePath;$job.CompletedAt=$saved.CompletedAt;$job.Status=$saved.Status
            $job.LastError=$(if($saved.Status -eq 'Completed'){''}else{'Synthetic route fixture failed.'})
            $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;RunId=$job.RunId;Status=$job.Status;EvidencePath=$job.EvidencePath;CompletedAt=$job.CompletedAt;Error=$job.LastError})
            Save-ECCampaignState -State $live
        }catch{$job.Status='HeldForRepair';$job.LastError=$_.Exception.Message;$job.CompletedAt=(Get-Date).ToString('o');Save-ECCampaignState -State $live}
    }
}
function Invoke-ECComponentPilots {
    param([switch]$RunTrack,[switch]$RunRoute)
    if($RunTrack){Invoke-ECLegacyPhase -Phase 'BM_TRACK_PILOT'}
    if($RunRoute){Invoke-ECRouteFixturePhase}
}
function Release-ECComponentDistillCandidate {
    param([ValidateSet('Phi-4-mini-instruct','Nemotron-3-Nano-4B')][string]$ModelId,[Parameter(Mandatory=$true)][string]$Rationale)
    if([string]::IsNullOrWhiteSpace($Rationale)){throw 'A human selection rationale is required.'}
    $state=Get-ECState
    $trackAll=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-TRACK-001' -and $_.SceneId -eq 'BM-TRACK-001'})
    if($trackAll.Count -ne 2 -or @($trackAll|Where-Object {$_.Status -notin @('Completed','CompletedWithWarnings') -or $_.ReviewStatus -eq 'Pending'}).Count -gt 0){throw 'Both TRACK candidates must complete and receive individual review before helper selection.'}
    $track=@($trackAll|Where-Object {$_.ModelId -eq $ModelId -and $_.Status -eq 'Completed' -and $_.ReviewStatus -eq 'APPROVE'})
    if($track.Count -ne 1){throw 'Selected helper must pass BM-TRACK and receive APPROVE.'}
    $role=Get-ECModelDefinition -ModelId $ModelId
    $roleEvidence=@($state.Jobs|Where-Object {$_.Phase -eq 'LEGACY_CORE' -and $_.ModelId -eq $ModelId -and $_.SceneId -eq [string]$role.PrimaryScene -and $_.Status -eq 'Completed' -and $_.ReviewStatus -eq 'APPROVE' -and $_.EvidencePath -and (Test-Path -LiteralPath $_.EvidencePath -PathType Leaf)})
    if($roleEvidence.Count -lt 1){throw ('Human-approved v0.5 primary-scene role evidence is required before selecting '+$ModelId+' as the distiller.')}
    $packetJobs=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_PACKET'})
    if($packetJobs.Count -ne 2){throw 'Expected exactly two held candidate packet lanes.'}
    $selected=@($packetJobs|Where-Object {$_.ModelId -eq $ModelId -and $_.Status -eq 'HeldForReview'})
    if($selected.Count -ne 1){throw 'Selected distiller is missing, already released, or not independently held.'}
    foreach($job in $packetJobs){if($job.ModelId -eq $ModelId){$job.Status='Queued';$job.HoldReason='Selected after BM-TRACK-001 human approval: '+$Rationale}else{$job.HoldReason='Not selected for BM-DISTILL-001; remains held. '+$Rationale}}
    if($null -eq $state.PSObject.Properties['ComponentReviews']){$state|Add-Member -NotePropertyName ComponentReviews -NotePropertyValue ([pscustomobject]@{})}
    $state.ComponentReviews|Add-Member -NotePropertyName BM_DISTILL_HELPER -NotePropertyValue ([pscustomobject]@{ModelId=$ModelId;Rationale=$Rationale;SelectedAt=(Get-Date).ToString('o')}) -Force
    Save-ECCampaignState -State $state
}
function Release-ECComponentDistillContinuation {
    $state=Get-ECState
    $reviews=Get-ECProperty -Object $state -Name 'ComponentReviews' -Default $null
    $selection=Get-ECProperty -Object $reviews -Name 'BM_DISTILL_HELPER' -Default $null
    if($null -eq $selection){throw 'No human-selected BM-DISTILL helper exists.'}
    $modelId=[string]$selection.ModelId
    $packetJob=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_PACKET' -and $_.ModelId -eq $modelId})|Select-Object -First 1
    if($null -eq $packetJob -or $packetJob.Status -ne 'Completed' -or $packetJob.ReviewStatus -ne 'APPROVE'){throw 'Selected packet must complete and receive APPROVE after deterministic and semantic review.'}
    $packet=Get-Content -LiteralPath $packetJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
    if($null -eq $packet.ComponentPacketValidation -or $packet.ComponentPacketValidation.Passed -ne $true){throw 'Selected packet deterministic gate did not pass.'}
    $pair=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_GEMMA_COMPARE'})
    if($pair.Count -ne 2 -or @($pair|Where-Object {$_.Status -ne 'HeldForReview'}).Count -gt 0){throw 'Expected two held direct/assisted Gemma arms.'}
    foreach($job in $pair){
        $job.Status='Queued';$job.DistillerRunId=[string]$packetJob.RunId;$job.DistillerModelId=$modelId
        $job.DistillerEvidencePath=[string]$packetJob.EvidencePath;$job.PacketSHA256=[string]$packet.ComponentPacketSHA256
        $job.HoldReason='Released after deterministic packet PASS and human semantic approval.'
    }
    $reviews|Add-Member -NotePropertyName BM_DISTILL_CONTINUATION_RELEASE -NotePropertyValue ([pscustomobject]@{ModelId=$modelId;PacketRunId=$packetJob.RunId;ReleasedAt=(Get-Date).ToString('o');ReviewPath=$packetJob.ReviewPath}) -Force
    Save-ECCampaignState -State $state
}
function Test-ECDistillPairContextFit {
    Assert-ECNoQwenRuntime
    $state=Get-ECState
    $pair=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_GEMMA_COMPARE' -and $_.Status -eq 'Queued'})
    if($pair.Count -ne 2){throw 'Both paired Gemma arms must be queued together.'}
    $direct=@($pair|Where-Object {$_.PresetId -eq 'GEMMA-DISTILL-DIRECT'})|Select-Object -First 1
    $assisted=@($pair|Where-Object {$_.PresetId -eq 'GEMMA-DISTILL-ASSISTED'})|Select-Object -First 1
    if($null -eq $direct -or $null -eq $assisted){throw 'Direct/assisted Gemma pair is incomplete.'}
    try{
        $model=Get-ECModelDefinition -ModelId 'Gemma-4-26B-A4B'
        $binding=Get-ECModelBinding -Model $model
        if(-not(Start-OrSwitchModel -TargetModelFile ([string]$binding.ModelFile) -Quiet -ContextSizeOverride 3072)){throw 'Runtime Manager could not load Gemma at exact 3072 context.'}
        $active=Get-LocalAIActiveModelContext -WorkspaceRoot $script:ECWorkspace -BaseUrl $script:ECBaseUrl -Port ([int]([uri]$script:ECBaseUrl).Port)
        if(-not [string]::Equals([string]$active.ModelFile,[string]$binding.ModelFile,[StringComparison]::OrdinalIgnoreCase)){throw 'Active Gemma model identity mismatch.'}
        $live=Get-LocalAIKoboldContextLimit -BaseUrl $script:ECBaseUrl
        if([int]$live -ne 3072){throw ('AppliedContextMismatch: expected 3072, found '+$live)}
        $resolved=Get-LocalAIModelGenerationProfile -WorkspaceRoot $script:ECWorkspace -ModelContext $active
        foreach($job in @($direct,$assisted)){
            $sceneInfo=Get-ECDistillContinuationSceneInfo -Job $job
            $plan=Get-ECContextPlan -ModelId ([string]$job.ModelId) -ModelFile ([string]$binding.ModelFile) -Profile $resolved.Profile -SceneInfo $sceneInfo -RequiredContextTokens 3072
            if([int]$plan.ContextTokens -ne 3072 -or [int]$plan.MaxTokens -ne 700){throw 'Exact paired context/output contract is not 3072/700.'}
            $job.ContextTokens=[int]$plan.ContextTokens;$job.ContextPlanHash=[string]$plan.PlanSHA256;$job.PromptTokens=[int]$plan.PromptTokens
        }
        Save-ECCampaignState -State $state
        Write-Host ('Context preflight passed: direct='+$direct.PromptTokens+'; assisted='+$assisted.PromptTokens+'; exact context 3072; output 700.') -ForegroundColor Green
        return $true
    }catch{
        $reason=$_.Exception.Message;$status='HeldForRepair'
        if($reason -match '(?i)ContextFitFailure|NoSafeContext|AppliedContextMismatch'){$status='HeldNoSafeContext'}
        foreach($job in @($direct,$assisted)){$job.Status=$status;$job.HoldReason='Paired comparison not dispatched: '+$reason;$job.CompletedAt=(Get-Date).ToString('o')}
        Save-ECCampaignState -State $state
        Write-Host ('Both comparison arms held; no Gemma generation dispatched. '+$reason) -ForegroundColor Yellow
        return $false
    }
}
function Invoke-ECComponentDistillPacket {Invoke-ECLegacyPhase -Phase 'BM_DISTILL_PACKET'}
function Invoke-ECComponentDistillComparison {
    if(-not(Test-ECDistillPairContextFit)){return}
    Invoke-ECLegacyPhase -Phase 'BM_DISTILL_GEMMA_COMPARE'
    $state=Get-ECState
    $pair=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_GEMMA_COMPARE'})
    $directJob=@($pair|Where-Object {$_.PresetId -eq 'GEMMA-DISTILL-DIRECT'})|Select-Object -First 1
    $assistedJob=@($pair|Where-Object {$_.PresetId -eq 'GEMMA-DISTILL-ASSISTED'})|Select-Object -First 1
    if($null -eq $directJob -or $null -eq $assistedJob -or $directJob.Status -notin @('Completed','CompletedWithWarnings') -or $assistedJob.Status -notin @('Completed','CompletedWithWarnings')){Write-Host 'Paired comparison incomplete; no outcome record created.' -ForegroundColor Yellow;return}
    $helperJob=@($state.Jobs|Where-Object {$_.RunId -eq [string]$directJob.DistillerRunId})|Select-Object -First 1
    if($null -eq $helperJob){throw 'Selected helper job is missing from campaign state.'}
    $helper=Get-Content -LiteralPath $helperJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
    $direct=Get-Content -LiteralPath $directJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
    $assisted=Get-Content -LiteralPath $assistedJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
    $metrics=Get-ECDistillComponentEconomyMetrics -HelperRecord $helper -DirectRecord $direct -AssistedRecord $assisted -ContextTokens 3072 -SafetyMarginTokens ([int]$script:ECManifest.ContextPlanner.SafetyMarginTokens)
    $runId=(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
    $record=[pscustomobject]@{
        SchemaVersion=1;RunId=$runId;CampaignId=$script:ECManifest.CampaignId;Phase='BM_DISTILL_COMPONENT_ECONOMY_OUTCOME'
        ComponentId='BM-DISTILL-001';ExecutionKind='PairedComparison'
        HelperModelId=$helper.ModelId;HelperRunId=$helper.RunId;HelperEvidencePath=$helper.EvidencePath
        DirectModelId=$direct.ModelId;DirectRunId=$direct.RunId;DirectEvidencePath=$direct.EvidencePath
        AssistedModelId=$assisted.ModelId;AssistedRunId=$assisted.RunId;AssistedEvidencePath=$assisted.EvidencePath
        GemmaProfileId=$direct.ModelProfileId;GemmaProfileSHA256=$direct.ModelProfileSHA256
        RuntimeId=$direct.RuntimeId;RuntimeSHA256=$direct.RuntimeSHA256
        SceneId='BM-DISTILL-CONTINUATION-001';SceneSHA256=$direct.SceneSHA256;ContextTokens=3072;RequestedMaxTokens=700
        ComponentEconomy=$metrics;FinalQualityDisposition='PENDING_HUMAN_REVIEW';ContextReliefDisposition=$metrics.ContextReliefDisposition
        WorkloadReliefDisposition='PENDING_HUMAN_REVIEW';ReviewStatus='PENDING_HUMAN_REVIEW'
        HelperOutput=$helper.VisibleOutput;DirectFinalOutput=$direct.VisibleOutput;AssistedFinalOutput=$assisted.VisibleOutput
        DirectDeterministicValidation=$direct.DeterministicFinalValidation;AssistedDeterministicValidation=$assisted.DeterministicFinalValidation
        HumanReview='Pending';RunnerSHA256=$script:ECRunnerHash;CreatedAt=(Get-Date).ToString('o')
    }
    $saved=Save-ECRunRecord -Record $record
    $reviews=Get-ECProperty -Object $state -Name 'ComponentReviews' -Default $null
    if($null -eq $reviews){$state|Add-Member -NotePropertyName ComponentReviews -NotePropertyValue ([pscustomobject]@{});$reviews=$state.ComponentReviews}
    $reviews|Add-Member -NotePropertyName BM_DISTILL_COMPARISON -NotePropertyValue ([pscustomobject]@{RunId=$saved.RunId;EvidencePath=$saved.EvidencePath;CreatedAt=$saved.CreatedAt;ReviewStatus='PENDING_HUMAN_REVIEW'}) -Force
    Save-ECCampaignState -State $state
    Write-Host ('BM-DISTILL paired outcome record: '+$saved.EvidencePath) -ForegroundColor Green
}
function Set-ECDistillOutcomeReview {
    param([string]$ComparisonRunId,
        [ValidateSet('NON_INFERIOR','IMPROVED','REGRESSED','FAILED')][string]$FinalQualityDisposition,
        [ValidateSet('YES','NO')][string]$UncertaintyRetention,
        [ValidateSet('PASS','PARTIAL','FAIL')][string]$HelperWorkCorrectness,
        [ValidateSet('YES','NO')][string]$DownstreamReDerivationRequired,
        [ValidateSet('YES','NO')][string]$DownstreamHelperWorkRepeated,
        [ValidateSet('CONTEXT_RELIEF_WIN','NO_CONTEXT_RELIEF','NOT_MATERIAL','PENDING')][string]$ContextReliefDisposition,
        [ValidateSet('WORKLOAD_RELIEF_WIN','NO_WORKLOAD_RELIEF','PENDING')][string]$WorkloadReliefDisposition,
        [ValidateRange(0,7)][int]$HardObligationCoverage,
        [ValidateRange(0,12)][int]$SourceIdCoverage,
        [ValidateRange(0,100000)][int]$RepairVerificationPromptTokens,
        [ValidateRange(0,100000)][int]$RepairVerificationCompletionTokens,
        [string]$Rationale)
    if([string]::IsNullOrWhiteSpace($Rationale)){throw 'Human outcome-review rationale is required.'}
    $state=Get-ECState
    $reviews=Get-ECProperty -Object $state -Name 'ComponentReviews' -Default $null
    $reference=Get-ECProperty -Object $reviews -Name 'BM_DISTILL_COMPARISON' -Default $null
    if($null -eq $reference -or [string]$reference.RunId -ne $ComparisonRunId -or -not(Test-Path -LiteralPath ([string]$reference.EvidencePath) -PathType Leaf)){throw 'BM-DISTILL comparison evidence identity mismatch.'}
    $comparison=Get-Content -LiteralPath ([string]$reference.EvidencePath) -Raw -Encoding UTF8|ConvertFrom-Json
    $metrics=$comparison.ComponentEconomy;$qualityPass=$FinalQualityDisposition -in @('NON_INFERIOR','IMPROVED')
    if($ContextReliefDisposition -eq 'CONTEXT_RELIEF_WIN' -and ([int]$metrics.DownstreamPromptTokensSaved -le 0 -or -not $qualityPass -or $HardObligationCoverage -ne 7 -or $SourceIdCoverage -ne 12 -or $UncertaintyRetention -ne 'YES')){throw 'CONTEXT_RELIEF_WIN requires positive prompt savings, non-inferior quality and complete obligations/provenance/uncertainties.'}
    if($WorkloadReliefDisposition -eq 'WORKLOAD_RELIEF_WIN' -and (-not $qualityPass -or $HardObligationCoverage -ne 7 -or $SourceIdCoverage -ne 12 -or $UncertaintyRetention -ne 'YES' -or $HelperWorkCorrectness -ne 'PASS' -or $DownstreamReDerivationRequired -ne 'NO' -or $DownstreamHelperWorkRepeated -ne 'NO')){throw 'WORKLOAD_RELIEF_WIN requires correct helper work, no repeat/re-derivation, full coverage and non-inferior quality.'}
    $qualityCost='NO_QUALITY_IMPROVEMENT_AT_ADDITIONAL_COST'
    if($FinalQualityDisposition -eq 'IMPROVED' -and ([int]$metrics.WholeRoutePromptTokensAssisted+[int]$metrics.WholeRouteCompletionTokensAssisted -gt [int]$metrics.WholeRoutePromptTokensDirect+[int]$metrics.WholeRouteCompletionTokensDirect)){$qualityCost='QUALITY_IMPROVEMENT_AT_ADDITIONAL_COST_NOT_EFFICIENCY'}
    $review=[pscustomobject]@{
        SchemaVersion=1;ComparisonRunId=$ComparisonRunId;ReviewedAt=(Get-Date).ToString('o');Reviewer='Local operator'
        FinalQualityDisposition=$FinalQualityDisposition;QualityCostDisposition=$qualityCost
        HardObligationCoverage=[pscustomobject]@{Required=7;Retained=$HardObligationCoverage}
        SourceIdCoverage=[pscustomobject]@{Required=12;Retained=$SourceIdCoverage};UncertaintyRetention=$UncertaintyRetention
        HelperWorkCorrectness=$HelperWorkCorrectness;DownstreamReDerivationRequired=$DownstreamReDerivationRequired
        DownstreamHelperWorkRepeated=$DownstreamHelperWorkRepeated
        RepairVerificationPromptTokens=$RepairVerificationPromptTokens;RepairVerificationCompletionTokens=$RepairVerificationCompletionTokens
        RepairAndVerificationTokens=$RepairVerificationPromptTokens+$RepairVerificationCompletionTokens
        ContextReliefDisposition=$ContextReliefDisposition;WorkloadReliefDisposition=$WorkloadReliefDisposition;Rationale=$Rationale
        WholeRoutePromptTokensDirect=$metrics.WholeRoutePromptTokensDirect
        WholeRoutePromptTokensAssisted=([int]$metrics.WholeRoutePromptTokensAssisted+$RepairVerificationPromptTokens)
        WholeRouteCompletionTokensDirect=$metrics.WholeRouteCompletionTokensDirect
        WholeRouteCompletionTokensAssisted=([int]$metrics.WholeRouteCompletionTokensAssisted+$RepairVerificationCompletionTokens)
    }
    $reviewPath=Join-Path $script:ECReviewRoot ($ComparisonRunId+'.component-economy-review.'+(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'.json')
    Write-ECJson -Object $review -Path $reviewPath -NoOverwrite
    $reviews|Add-Member -NotePropertyName BM_DISTILL_OUTCOME -NotePropertyValue ([pscustomobject]@{ComparisonRunId=$ComparisonRunId;ReviewPath=$reviewPath;FinalQualityDisposition=$FinalQualityDisposition;ContextReliefDisposition=$ContextReliefDisposition;WorkloadReliefDisposition=$WorkloadReliefDisposition;ReviewedAt=$review.ReviewedAt}) -Force
    Save-ECCampaignState -State $state
}

function Test-ECKestrelDirectDefinition {
    param($Definition,$ControlDefinition)
    $errors=New-Object System.Collections.ArrayList
    if([string]$Definition.Id -ne 'Pilot_Kestrel_GemmaDirect_v0170'){[void]$errors.Add('PipelineIdMismatch')}
    if($Definition.BenchmarkOnly -ne $true){[void]$errors.Add('BenchmarkOnlyRequired')}
    if([string]$Definition.ModelBinding -ne 'StageSpecificKoboldCppModels'){[void]$errors.Add('StageSpecificModelBindingRequired')}
    if([string]$Definition.DefaultInputFile -ne [string]$ControlDefinition.DefaultInputFile){[void]$errors.Add('SourceInputMismatch')}
    if((ConvertTo-Json -InputObject $Definition.ReferenceFiles -Depth 20 -Compress) -ne (ConvertTo-Json -InputObject $ControlDefinition.ReferenceFiles -Depth 20 -Compress)){[void]$errors.Add('AuthoritativeReferencesMismatch')}
    if([string]$Definition.CalculationPlanPath -ne [string]$ControlDefinition.CalculationPlanPath){[void]$errors.Add('CalculationPlanMismatch')}
    if(@($Definition.Stages).Count -ne 1){[void]$errors.Add('SingleStageRequired')}
    if(@($ControlDefinition.Stages).Count -lt 1){[void]$errors.Add('ControlFinalStageUnavailable');return [pscustomobject]@{Passed=$false;Errors=@($errors.ToArray())}}
    $controlFinal=@($ControlDefinition.Stages|Where-Object {$_.Id -eq [string]$ControlDefinition.FinalOutputStageId})|Select-Object -First 1
    $stage=@($Definition.Stages|Select-Object -First 1)[0]
    if([string]$Definition.FinalOutputStageId -ne [string]$stage.Id){[void]$errors.Add('FinalStageIdentityMismatch')}
    if([string]$stage.ModelProfileId -ne 'Gemma-4-26B-A4B'){[void]$errors.Add('GemmaProfileMismatch')}
    if([string]$stage.GenerationPreset -ne 'Creative-Exploratory' -or [string]$stage.GenerationPreset -ne [string]$controlFinal.GenerationPreset){[void]$errors.Add('GenerationPresetMismatch')}
    if([int]$stage.MaxTokens -ne 1500 -or [int]$stage.MaxTokens -ne [int]$controlFinal.MaxTokens){[void]$errors.Add('RequestedOutputMismatch')}
    if([int]$stage.MinimumOutputTokens -ne 800 -or [int]$stage.MinimumOutputTokens -ne [int]$controlFinal.MinimumOutputTokens){[void]$errors.Add('MinimumOutputMismatch')}
    if([string]$stage.OutputContract -cne [string]$controlFinal.OutputContract){[void]$errors.Add('FinalOutputContractMismatch')}
    if((ConvertTo-Json -InputObject $stage.OutputValidation -Depth 20 -Compress) -cne (ConvertTo-Json -InputObject $controlFinal.OutputValidation -Depth 20 -Compress)){[void]$errors.Add('FinalOutputValidationMismatch')}
    if([int]$Definition.ContextManager.RuntimeContextTokens -ne 4096){[void]$errors.Add('Exact4096ContextRequired')}
    if([int]$Definition.ContextManager.SafetyMarginTokens -ne 256 -or [int]$Definition.ContextManager.MinimumOutputTokens -ne 800 -or $Definition.ContextManager.NoOutputBudgetReduction -ne $true){[void]$errors.Add('StrictOutputBudgetPolicyMismatch')}
    if([string]$Definition.ContextManager.Mode -ne 'ExactTokenizerPreflight' -or $Definition.ContextManager.ExactTokenizerPreflight -ne $true){[void]$errors.Add('ExactTokenizerPreflightRequired')}
    $template=[string]$stage.UserPromptTemplate
    foreach($required in @('{{input}}','{{reference:kestrel_audit_facts}}','{{verified_calculations}}')){
        if(-not $template.Contains($required)){[void]$errors.Add(('Required source/calculation placeholder missing: '+$required))}
    }
    if($template -match '\{\{stage:|\{\{stage_validation:|\{\{previous_output\}\}'){[void]$errors.Add('PriorModelHandoffForbidden')}
    if([string]$Definition.BenchmarkLogging.DatasetName -ne 'Kestrel_Direct_Single_Gemma_v0170'){[void]$errors.Add('IndependentBenchmarkDatasetRequired')}
    return [pscustomobject]@{Passed=([bool]($errors.Count -eq 0));Errors=@($errors.ToArray())}
}
function Get-ECKestrelDirectReadiness {
    $definitionPath=Join-Path $script:ECWorkspace 'Config\Pipelines\Pilot_Kestrel_GemmaDirect_v0170.json'
    $controlPath=Join-Path $script:ECWorkspace 'Config\Pipelines\Pilot_Kestrel_GemmaControl_v0160.json'
    if(-not(Test-Path -LiteralPath $definitionPath -PathType Leaf)){throw 'Direct Gemma pipeline definition is missing.'}
    if(-not(Test-Path -LiteralPath $controlPath -PathType Leaf)){throw 'Matched Gemma control definition is missing.'}
    $definition=Get-Content -LiteralPath $definitionPath -Raw -Encoding UTF8|ConvertFrom-Json
    $control=Get-Content -LiteralPath $controlPath -Raw -Encoding UTF8|ConvertFrom-Json
    $contract=Test-ECKestrelDirectDefinition -Definition $definition -ControlDefinition $control
    if(-not $contract.Passed){throw ('Direct Gemma pipeline contract mismatch: '+(@($contract.Errors)-join ', '))}
    $inputPath=Join-Path $script:ECWorkspace ([string]$definition.DefaultInputFile)
    $factsPath=Join-Path $script:ECWorkspace ([string]$definition.ReferenceFiles.kestrel_audit_facts)
    $planPath=Join-Path $script:ECWorkspace ([string]$definition.CalculationPlanPath)
    foreach($required in @($inputPath,$factsPath,$planPath)){
        if(-not(Test-Path -LiteralPath $required -PathType Leaf)){throw ('Required original Kestrel input/facts/calculation-plan file is missing: '+$required)}
    }
    $null=Get-Content -LiteralPath $planPath -Raw -Encoding UTF8|ConvertFrom-Json
    return [pscustomobject]@{
        Definition=$definition;DefinitionPath=$definitionPath;DefinitionSHA256=(Get-ECSha256 -Path $definitionPath)
        InputPath=$inputPath;InputSHA256=(Get-ECSha256 -Path $inputPath)
        FactsPath=$factsPath;FactsSHA256=(Get-ECSha256 -Path $factsPath)
        CalculationPlanPath=$planPath;CalculationPlanSHA256=(Get-ECSha256 -Path $planPath)
        ContextTokens=4096;RequestedMaxTokens=1500;MinimumOutputTokens=800;SafetyMarginTokens=256
    }
}
function Release-ECKestrelDirectGemma {
    param([Parameter(Mandatory=$true)][string]$Rationale)
    if([string]::IsNullOrWhiteSpace($Rationale)){throw 'A written human release rationale is required.'}
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.ComponentId -eq 'KESTREL-DIRECT-GEMMA-001' -and $_.Phase -eq 'KESTREL_DIRECT_GEMMA'})
    if($jobs.Count -ne 1){throw 'Expected exactly one held direct Gemma Kestrel job.'}
    $job=$jobs[0]
    $generationCount=[int](Get-ECProperty -Object $job -Name 'GenerationCount' -Default 0)
    $mayHaveStarted=[bool](Get-ECProperty -Object $job -Name 'GenerationMayHaveStarted' -Default $false)
    if([string]$job.Status -notin @('HeldForReview','HeldNoSafeContext') -or $generationCount -gt 0 -or $mayHaveStarted){throw 'The comparator is one-shot and cannot be re-released after generation may have started.'}
    try{$ready=Get-ECKestrelDirectReadiness}catch{
        $job.Status='HeldForReview';$job.HoldReason='Required Kestrel source/facts/calculation-plan readiness remains blocked: '+$_.Exception.Message
        Save-ECCampaignState -State $state
        throw
    }
    $job.PipelineDefinitionSHA256=$ready.DefinitionSHA256;$job.SourceSHA256=$ready.InputSHA256
    $job.FactsSHA256=$ready.FactsSHA256;$job.CalculationPlanSHA256=$ready.CalculationPlanSHA256
    $job.ContextTokens=4096;$job.RequestedMaxTokens=1500;$job.MinimumOutputTokens=800;$job.SafetyMarginTokens=256
    $job.ReleaseRationale=$Rationale;$job.ReleasedAt=(Get-Date).ToString('o')
    $job.Status='Queued';$job.HoldReason='One direct Gemma run explicitly released. Strict 4096/1500/800/256 tokenizer gate; no auto-fallback or repeat.'
    Save-ECCampaignState -State $state
}
function Invoke-ECKestrelDirectGemma {
    Assert-ECNoQwenRuntime
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.ComponentId -eq 'KESTREL-DIRECT-GEMMA-001' -and $_.Phase -eq 'KESTREL_DIRECT_GEMMA'})
    if($jobs.Count -ne 1){throw 'Expected exactly one direct Gemma Kestrel job.'}
    $job=$jobs[0]
    if([string]$job.Status -ne 'Queued' -or [int](Get-ECProperty -Object $job -Name 'GenerationCount' -Default 0) -gt 0 -or [bool](Get-ECProperty -Object $job -Name 'GenerationMayHaveStarted' -Default $false)){throw 'Direct Gemma comparator is not released or has consumed its single permitted generation.'}
    $ready=Get-ECKestrelDirectReadiness
    foreach($check in @(
        [pscustomobject]@{Recorded=[string]$job.PipelineDefinitionSHA256;Current=[string]$ready.DefinitionSHA256;Name='pipeline definition'},
        [pscustomobject]@{Recorded=[string]$job.SourceSHA256;Current=[string]$ready.InputSHA256;Name='original source'},
        [pscustomobject]@{Recorded=[string]$job.FactsSHA256;Current=[string]$ready.FactsSHA256;Name='authoritative facts'},
        [pscustomobject]@{Recorded=[string]$job.CalculationPlanSHA256;Current=[string]$ready.CalculationPlanSHA256;Name='calculation plan'}
    )){
        if($check.Recorded -ne $check.Current){throw ('Kestrel '+$check.Name+' changed after release; no generation dispatched.')}
    }
    $runnerPath=Join-Path $script:ECWorkspace 'Launcher\Modules\PipelineRunner\run.ps1'
    if(-not(Test-Path -LiteralPath $runnerPath -PathType Leaf)){throw 'PipelineRunner module is missing.'}
    $ceiling=$null
    if(Test-Path -LiteralPath $script:ECCeilingPath -PathType Leaf){
        $ceiling=Start-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace -MaximumPerformancePercent ([int]$script:ECManifest.ExecutionPolicy.ProcessorMaximumPerformanceCeilingPercent)
    }
    $job.Status='Running';$job.Attempts=[int]$job.Attempts+1;$job.StartedAt=(Get-Date).ToString('o');Save-ECCampaignState -State $state
    try{
        $returned=@(& $runnerPath -WorkspaceRoot $script:ECWorkspace -ModuleRoot (Split-Path -Parent $runnerPath) -RunPipelineId ([string]$ready.Definition.Id) -RunBenchmarkCampaignId ([string]$script:ECManifest.KestrelDirectComparator.CampaignId) -RunBenchmarkConditionRole 'DirectGemma' -RunBenchmarkCampaignJobId ([string]$job.JobId) -RunBenchmarkReplicationIndex 1 -RunNonInteractiveBenchmark)
        $summary=@($returned|Where-Object {$null -ne $_ -and $null -ne $_.PSObject.Properties['RunJsonPath']}|Select-Object -Last 1)
        if($summary.Count -ne 1 -or -not(Test-Path -LiteralPath ([string]$summary[0].RunJsonPath) -PathType Leaf)){throw 'PipelineRunner returned no durable run archive.'}
        $runPath=[string]$summary[0].RunJsonPath
        $record=Get-Content -LiteralPath $runPath -Raw -Encoding UTF8|ConvertFrom-Json
        $stage=@($record.Stages|Where-Object {$_.Id -eq [string]$ready.Definition.FinalOutputStageId})|Select-Object -First 1
        if($null -eq $stage){throw 'Run archive does not contain its final Gemma stage.'}
        $valid=(
            [string]$record.Status -eq 'Completed' -and
            [string]$record.FinalOutputStageId -eq [string]$ready.Definition.FinalOutputStageId -and
            [string]$record.OutputValidationStatus -eq 'PASS' -and
            [string]$stage.Status -eq 'Completed' -and
            [string]$stage.FinishReason -eq 'stop' -and
            [int]$stage.RequestedMaxTokens -eq 1500 -and
            [int]$stage.AppliedMaxTokens -eq 1500 -and
            [int]$stage.ContextLimitTokens -eq 4096 -and
            [int]$stage.SafetyMarginTokens -eq 256 -and
            [int]$stage.MinimumOutputTokens -eq 800
        )
        $job.RunId=[string]$record.RunId;$job.EvidencePath=$runPath;$job.CompletedAt=(Get-Date).ToString('o')
        $job.PromptTokens=$stage.PromptTokens;$job.AppliedMaxTokens=$stage.AppliedMaxTokens
        $job.FinishReason=[string]$stage.FinishReason;$job.OutputValidationStatus=[string]$record.OutputValidationStatus
        $job.GenerationCount=1;$job.GenerationMayHaveStarted=$true
        $job.Status=if($valid){'Completed'}else{'CompletedWithWarnings'}
        if(-not $valid){$job.LastError='Run archived but strict context/output/finish/validation checks did not all pass. No repeat is authorized.'}
        $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{
            Attempt=$job.Attempts;RunId=$job.RunId;EvidencePath=$job.EvidencePath;Status=$job.Status
            PromptTokens=$job.PromptTokens;RequestedMaxTokens=$stage.RequestedMaxTokens;AppliedMaxTokens=$job.AppliedMaxTokens
            ContextTokens=$stage.ContextLimitTokens;SafetyMarginTokens=$stage.SafetyMarginTokens
            MinimumOutputTokens=$stage.MinimumOutputTokens;FinishReason=$job.FinishReason
            OutputValidationStatus=$job.OutputValidationStatus;CompletedAt=$job.CompletedAt;Error=$job.LastError
        })
        Save-ECCampaignState -State $state
    }catch{
        $message=$_.Exception.Message;$job.LastError=$message;$job.CompletedAt=(Get-Date).ToString('o')
        if($message -match '(?i)Strict benchmark budget rejected before dispatch|AppliedContextMismatch|No generation request was sent|Context preflight refused stage'){
            $job.Status='HeldNoSafeContext';$job.GenerationMayHaveStarted=$false
        }else{
            $job.Status='HeldForRepair';$job.GenerationMayHaveStarted=$true
        }
        if($job.GenerationMayHaveStarted){$job.GenerationCount=1}
        $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;Status=$job.Status;Error=$message;CompletedAt=$job.CompletedAt;GenerationMayHaveStarted=$job.GenerationMayHaveStarted})
        Save-ECCampaignState -State $state
        throw
    }finally{
        if($null -ne $ceiling){
            $restore=Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace
            Write-Host ('Direct Gemma temporary processor ceiling restore: '+$restore.Status+' | '+$restore.Message) -ForegroundColor Green
        }
    }
}

function Invoke-ECQwenPilot36 {Invoke-ECQwenPhase -Phase 'QWEN_PILOT_Q36'}
function Invoke-ECQwenPilot4 {Invoke-ECQwenPhase -Phase 'QWEN_PILOT_Q4'}
function Invoke-ECQwenFull36 {Invoke-ECQwenPhase -Phase 'QWEN_FULL_Q36'}
function Invoke-ECQwenFull4 {Invoke-ECQwenPhase -Phase 'QWEN_FULL_Q4'}

function Get-ECQwenSceneContextPlan {
    param($Runtime,$Scene)
    $countResult=Get-ECQwenTokenCount -Runtime $Runtime -Scene $Scene
    $plan=New-ECQwenSceneContextPlan -ModelId ([string]$Runtime.ModelId) -SceneId ([string]$Scene.BenchmarkId) -PromptTokens ([int]$countResult.Tokens) -MaxTokens ([int]$Scene.MaxTokens) -TemplateReserveTokens ([int]$script:ECManifest.ContextPlanner.PromptTemplateReserveTokens) -SafetyMarginTokens ([int]$script:ECManifest.ContextPlanner.SafetyMarginTokens) -SupportedContextTiers @($Runtime.SupportedContextTiers)
    $plan|Add-Member -NotePropertyName PreflightCountRoute -NotePropertyValue ([string]$countResult.Route)
    $plan|Add-Member -NotePropertyName PreflightRequest -NotePropertyValue $countResult.Request
    $plan|Add-Member -NotePropertyName PreflightRequestJSON -NotePropertyValue $countResult.RequestJSON
    $plan|Add-Member -NotePropertyName PreflightResponse -NotePropertyValue $countResult.Response
    $plan|Add-Member -NotePropertyName PreflightMeasuredAt -NotePropertyValue $countResult.CountedAt
    if([string]$Runtime.Kind -eq 'Qwen36'){
        $promptFingerprint=[string]$countResult.PromptInputFingerprintSHA256
        $renderContract=Get-ECQwenRenderContractFingerprint -TemplateIdentitySHA256 ([string]$Runtime.TemplateIdentitySHA256) -PromptInputFingerprintSHA256 $promptFingerprint
        $plan|Add-Member -NotePropertyName PromptInputFingerprintSHA256 -NotePropertyValue $promptFingerprint
        $plan|Add-Member -NotePropertyName TemplateIdentitySHA256 -NotePropertyValue ([string]$Runtime.TemplateIdentitySHA256)
        $plan|Add-Member -NotePropertyName RenderContractSHA256 -NotePropertyValue $renderContract
        $plan|Add-Member -NotePropertyName TemplateDeterminismStatus -NotePropertyValue ([string]$Runtime.TemplateDeterminismStatus)
        $plan|Add-Member -NotePropertyName RenderedPromptSHA256 -NotePropertyValue $null
        $plan|Add-Member -NotePropertyName RenderedPromptHashAvailable -NotePropertyValue $false
        $plan|Add-Member -NotePropertyName TemplateReserveInterpretation -NotePropertyValue 'Additional fixed campaign headroom after the runtime-reported rendered-prompt count.'
    }
    return $plan
}
function Invoke-ECQwenJob {
    param($Runtime,$Job,$SceneInfo)
    $scene=$SceneInfo.Scene
    $plan=Get-ECQwenSceneContextPlan -Runtime $Runtime -Scene $scene
    if([int]$plan.ContextTokens -ne [int]$Runtime.Context){
        $Runtime=Set-ECQwenRuntimeContext -Runtime $Runtime -ContextTokens ([int]$plan.ContextTokens)
        $plan=Get-ECQwenSceneContextPlan -Runtime $Runtime -Scene $scene
        if([int]$plan.ContextTokens -ne [int]$Runtime.Context){throw 'SharedRuntimeIdentityFailure: applied Qwen context differs from the post-restart per-scene plan.'}
    }else{
        $Runtime=Confirm-ECQwenRuntimeIdentityContext -Runtime $Runtime -ExpectedContextTokens ([int]$plan.ContextTokens)
    }
    $tokenCount=[int]$plan.TokenizerPromptTokens
    $reserve=[int]$plan.TemplateReserveTokens
    $safety=[int]$plan.SafetyMarginTokens
    $serializedPresetParameters=$Job.Parameters
    $requestBuild=$null
    if([string]$Runtime.Kind -eq 'Qwen36'){
        if([string]$plan.PreflightCountRoute -cne '/v1/messages/count_tokens'){
            throw 'ScenePreflightFailure: Qwen3.6 request is missing the exact RustingStrata messages count-token preflight.'
        }
        $requestBuild=New-ECQwenCompletionRequest -ApiModelId ([string]$Runtime.ApiModelId) -Scene $scene -PresetParameters $Job.Parameters
        $countBuild=[pscustomobject]@{Body=$plan.PreflightRequest}
        $messageParity=Test-ECQwenMessageParity -CountRequest $countBuild -CompletionRequest $requestBuild
        if(-not $messageParity.Passed){throw ('ScenePreflightFailure: count/generation normalized message contract mismatch: '+(@($messageParity.Errors)-join '; '))}
        $body=$requestBuild.Body
        $serializedPresetParameters=$requestBuild.SerializedParameters
        $requestJson=$requestBuild.RequestJson
    }else{
        $body=[ordered]@{
            model=[string]$Runtime.ApiModelId
            messages=@(@{role='system';content=[string]$scene.SystemPrompt},@{role='user';content=[string]$scene.UserPrompt})
            max_tokens=[int]$scene.MaxTokens
            stream=$false
        }
        foreach($p in $Job.Parameters.PSObject.Properties){$body[$p.Name]=$p.Value}
        $requestJson=ConvertTo-ECJson -Object $body
    }
    $start=Get-Date
    $response=Invoke-RestMethod -Uri ($Runtime.Api+'/v1/chat/completions') -Method Post -ContentType 'application/json' -Body $requestJson -TimeoutSec 3600
    $choice=@(Get-ECProperty -Object $response -Name 'choices' -Default @())|Select-Object -First 1
    if($null -eq $choice){throw 'Qwen completion returned no choice.'}
    $message=Get-ECProperty -Object $choice -Name 'message' -Default $null
    $visible=[string](Get-ECProperty -Object $message -Name 'content' -Default '')
    $trace=[string](Get-ECProperty -Object $message -Name 'reasoning_content' -Default '')
    $finish=[string](Get-ECProperty -Object $choice -Name 'finish_reason' -Default '')
    $usage=Get-ECProperty -Object $response -Name 'usage' -Default $null
    $actualPrompt=Get-ECProperty -Object $usage -Name 'prompt_tokens' -Default $null
    $completion=Get-ECProperty -Object $usage -Name 'completion_tokens' -Default $null
    $actualFit=$false
    $promptCountParityPassed=$false
    if([string]$Runtime.Kind -eq 'Qwen36'){
        if($null -ne $actualPrompt){
            $promptCountParityPassed=([int]$actualPrompt -eq $tokenCount)
            $actualFit=($promptCountParityPassed -and ([int]$actualPrompt+$reserve+[int]$scene.MaxTokens+$safety -le [int]$Runtime.Context))
        }
    }elseif($null -ne $actualPrompt){
        $actualFit=([int]$actualPrompt+[int]$scene.MaxTokens+$safety -le [int]$Runtime.Context)
    }
    $warnings=New-Object System.Collections.ArrayList
    if($finish -ne 'stop'){[void]$warnings.Add(('finish_reason is not stop: '+$finish))}
    if($null -eq $actualPrompt){[void]$warnings.Add('usage.prompt_tokens absent; preflight parity is unconfirmed.')}
    elseif([string]$Runtime.Kind -eq 'Qwen36' -and -not $promptCountParityPassed){[void]$warnings.Add(('PromptCountParityFailure: preflight input_tokens='+$tokenCount+'; generation usage.prompt_tokens='+[int]$actualPrompt))}
    elseif(-not $actualFit){[void]$warnings.Add('Actual rendered prompt plus unchanged output and configured reserves exceeds qualified context.')}
    if([string]::IsNullOrWhiteSpace($visible)){[void]$warnings.Add('Visible assistant content is empty.')}
    $status='Completed';if($warnings.Count -gt 0){$status='CompletedWithWarnings'}
    $generationSeconds=((Get-Date)-$start).TotalSeconds
    $pacingDecision=Get-LocalAIThermalPacingDecision -GenerationSeconds $generationSeconds -PromptTokens $(if($null -ne $actualPrompt){[int]$actualPrompt}else{[int]$tokenCount}) -CompletionTokens $(if($null -ne $completion){[int]$completion}else{0}) -ConsecutiveHeavyRuns $script:ECConsecutiveHeavyRuns -TelemetryStatus 'Unavailable_TimerFallback'
    if($pacingDecision.WorkloadClass -in @('Heavy','VeryHeavy')){$script:ECConsecutiveHeavyRuns++}else{$script:ECConsecutiveHeavyRuns=0}
    $pacingWait=Wait-LocalAIThermalPacing -Decision $pacingDecision -Label ($Job.ModelId+'/'+$Job.SceneId)
    $runId=(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
    $promptHash=Get-ECHashText -Text (([string]$scene.SystemPrompt)+[Environment]::NewLine+[string]$scene.UserPrompt)
    $requestSha=Get-ECHashText -Text $requestJson
    $preflightRoute=[string](Get-ECProperty -Object $plan -Name 'PreflightCountRoute' -Default '')
    $preflightRequest=Get-ECProperty -Object $plan -Name 'PreflightRequest' -Default $null
    $preflightRequestJson=[string](Get-ECProperty -Object $plan -Name 'PreflightRequestJSON' -Default '')
    $preflightResponse=Get-ECProperty -Object $plan -Name 'PreflightResponse' -Default $null
    $preflightMeasuredAt=[string](Get-ECProperty -Object $plan -Name 'PreflightMeasuredAt' -Default '')
    $templateIdentity=[string](Get-ECProperty -Object $plan -Name 'TemplateIdentitySHA256' -Default '')
    $runtimeBuildInfo=Get-ECProperty -Object $Runtime -Name 'RuntimeBuildInfo' -Default $null
    $runtimeBuildInfoSha=[string](Get-ECProperty -Object $Runtime -Name 'RuntimeBuildInfoSHA256' -Default '')
    $runtimeArguments=@(Get-ECProperty -Object $Runtime -Name 'RuntimeArguments' -Default @())
    $runtimeEnvironment=Get-ECProperty -Object $Runtime -Name 'RuntimeEnvironment' -Default $null
    $rendererMode=[string](Get-ECProperty -Object $Runtime -Name 'RendererMode' -Default '')
    $jinjaEnabled=Get-ECProperty -Object $Runtime -Name 'JinjaEnabled' -Default $null
    $chatTemplateOverride=[string](Get-ECProperty -Object $Runtime -Name 'ChatTemplateOverride' -Default '')
    $templateDeterminism=[string](Get-ECProperty -Object $plan -Name 'TemplateDeterminismStatus' -Default 'NotApplicable')
    $promptFingerprint=[string](Get-ECProperty -Object $plan -Name 'PromptInputFingerprintSHA256' -Default '')
    $renderContract=[string](Get-ECProperty -Object $plan -Name 'RenderContractSHA256' -Default '')
    $record=[pscustomobject]@{
        SchemaVersion=1;RunId=$runId;CampaignId=$script:ECManifest.CampaignId;ManifestSHA256=$script:ECManifestHash;Phase=$Job.Phase;LaneId=$Job.LaneId;LaneType=$Job.LaneType
        ModelId=$Job.ModelId;ModelSHA256=$Runtime.ModelSHA256;RuntimeId=$Runtime.RuntimeId;RuntimeSHA256=$Runtime.RuntimeSHA256;ApiModelId=$Runtime.ApiModelId
        SceneId=$Job.SceneId;ScenePath=$SceneInfo.Path;SceneSHA256=$SceneInfo.SHA256;PromptSHA256=$promptHash;SourcePromptSHA256=$promptHash
        PresetId=$Job.PresetId;PresetParameters=$Job.Parameters;RequestedPresetParameters=$Job.Parameters;SerializedRequestParameters=$serializedPresetParameters
        PresetApplicationStatus=$(if([string]$Runtime.Kind -eq 'Qwen36'){'DOCUMENTED_API_FIELDS_SERIALIZED'}else{'Request fields serialized; runtime effect not independently confirmed'})
        PresetRuntimeEffectStatus=$(if([string]$Runtime.Kind -eq 'Qwen36'){'NOT_ECHOED_BY_RUNTIME'}else{'NOT_INDEPENDENTLY_CONFIRMED'})
        Repetition=$Job.Repetition;ContextTokens=$Runtime.Context;ContextPlan=$plan
        TokenizerContentTokens=$tokenCount;PreflightInputTokens=$tokenCount;PreflightCountRoute=$preflightRoute;PreflightRequest=$preflightRequest;PreflightRequestJSON=$preflightRequestJson;PreflightResponse=$preflightResponse;PreflightMeasuredAt=$preflightMeasuredAt
        TemplateReserveTokens=$reserve;SafetyMarginTokens=$safety;RequiredContextTokens=$plan.RequiredTokens
        QualifiedContextTiers=@($plan.SupportedContextTiers);ApiContextTokens=$Runtime.ApiContextTokens;ApiIdentityVerifiedAt=$Runtime.ApiIdentityVerifiedAt
        ActualPromptTokens=$actualPrompt;PromptCountParityPassed=[bool]$promptCountParityPassed;RequestedMaxTokens=$scene.MaxTokens;CompletionTokens=$completion;ContextFitConfirmed=[bool]$actualFit
        Request=$body;RequestJSON=$requestJson;RequestSHA256=$requestSha;RequestContractSHA256=$requestSha;Response=$response
        TemplateIdentitySHA256=$templateIdentity
        RuntimeBuildInfo=$runtimeBuildInfo;RuntimeBuildInfoSHA256=$runtimeBuildInfoSha
        RuntimeArguments=$runtimeArguments;RuntimeEnvironment=$runtimeEnvironment
        RendererMode=$rendererMode;JinjaEnabled=$jinjaEnabled;ChatTemplateOverride=$chatTemplateOverride
        TemplateDeterminismStatus=$templateDeterminism
        PromptInputFingerprintSHA256=$promptFingerprint;RenderContractSHA256=$renderContract
        RenderedPromptSHA256=$null;RenderedPromptHashAvailable=$false
        VisibleOutput=$visible;ReasoningContent=$trace;ReasoningSource=$(if($trace){'API message reasoning_content field'}else{'NotPresent'})
        FinishReason=$finish;Status=$status;Warnings=@($warnings.ToArray());StartedAt=$start.ToString('o');CompletedAt=(Get-Date).ToString('o')
        DurationSeconds=[math]::Round($generationSeconds,2);ThermalPacing=$pacingDecision;PacingWait=$pacingWait;RunnerSHA256=$script:ECRunnerHash;HumanReview='Pending';CreatedAt=(Get-Date).ToString('o')
    }
    return (Save-ECRunRecord -Record $record)
}
function Invoke-ECQwenPhase {
    param([string]$Phase)
    $state=Get-ECState
    $queued=@($state.Jobs|Where-Object {$_.Phase -eq $Phase -and $_.Status -eq 'Queued'}|Sort-Object SceneId,PresetId,Repetition)
    if($Phase -eq 'QWEN_PILOT_Q36' -and $queued.Count -gt 0){
        $pilotModel=Get-ECQwenDefinition -ModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL'
        $queued=@(Get-ECQwenOrderedPilotJobs -Jobs $queued -Model $pilotModel -PilotDefinition $script:ECManifest.QwenPilot)
    }
    if($queued.Count -eq 0){Write-Host ('No queued Qwen jobs in '+$Phase+'.') -ForegroundColor Yellow;return}
    $models=@($queued|Select-Object -ExpandProperty ModelId -Unique)
    foreach($modelId in $models){
        $modelJobs=@($queued|Where-Object {$_.ModelId -eq $modelId})
        try{$runtime=Get-ECQwenRuntimeInfo -ModelId $modelId}catch{
            $failure=$_.Exception.Message
            $live=Get-ECState
            foreach($original in $modelJobs){
                $job=@($live.Jobs|Where-Object {$_.JobId -eq $original.JobId})|Select-Object -First 1
                if($null -ne $job -and $job.Status -eq 'Queued'){
                    $job.Status='HeldForRepair';$job.LastError=$failure
                    $job.HoldReason='Shared Qwen model/runtime gate failure before generation; this model lane is held.'
                    $job.CompletedAt=(Get-Date).ToString('o')
                    $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;Status='HeldForRepair';FailureScope='SharedRuntime';Error=$failure;CompletedAt=$job.CompletedAt;GenerationDispatched=$false})
                }
            }
            Save-ECCampaignState -State $live
            Write-Host ('Held all queued jobs for '+$modelId+'; Qwen runtime definition/gate failed before generation: '+$failure) -ForegroundColor Red
            continue
        }
        $ceiling=Start-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace -MaximumPerformancePercent ([int]$script:ECManifest.ExecutionPolicy.ProcessorMaximumPerformanceCeilingPercent)
        $previousRunId=''
        if(Test-Path -LiteralPath $runtime.StatePath -PathType Leaf){
            try{$previousRunId=[string](Get-Content -LiteralPath $runtime.StatePath -Raw -Encoding UTF8|ConvertFrom-Json).RunId}catch{}
        }
        try{
            try{
                Assert-ECNoKoboldRuntime
                $runtime=Start-ECQwenRuntime -Runtime $runtime -ContextTokens ([int]$runtime.Context)
            }catch{
                $startupFailure=$_.Exception.Message
                $live=Get-ECState
                foreach($original in $modelJobs){
                    $job=@($live.Jobs|Where-Object {$_.JobId -eq $original.JobId})|Select-Object -First 1
                    if($null -ne $job -and $job.Status -eq 'Queued'){
                        $job.Status='HeldForRepair';$job.LastError=$startupFailure
                        $job.HoldReason='Shared Qwen runtime startup/API identity/context verification failed; all jobs for this model are held.'
                        $job.CompletedAt=(Get-Date).ToString('o')
                        $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;Status='HeldForRepair';FailureScope='SharedRuntime';Error=$startupFailure;CompletedAt=$job.CompletedAt;GenerationDispatched=$false})
                    }
                }
                Save-ECCampaignState -State $live
                Write-Host ('Held all queued jobs for '+$modelId+' after runtime startup verification failed: '+$startupFailure) -ForegroundColor Red
                continue
            }
            foreach($original in $modelJobs){
                $live=Get-ECState
                $job=@($live.Jobs|Where-Object {$_.JobId -eq $original.JobId})|Select-Object -First 1
                if($null -eq $job -or $job.Status -ne 'Queued'){continue}
                $job.Status='Running';$job.Attempts=[int]$job.Attempts+1;$job.StartedAt=(Get-Date).ToString('o');Save-ECCampaignState -State $live
                try{
                    $sceneInfo=Get-ECScene -SceneId ([string]$job.SceneId)
                    $record=Invoke-ECQwenJob -Runtime $runtime -Job $job -SceneInfo $sceneInfo
                    $job.RunId=$record.RunId;$job.EvidencePath=$record.EvidencePath;$job.CompletedAt=$record.CompletedAt
                    if($record.Status -eq 'Completed'){$job.Status='Completed'}else{$job.Status='CompletedWithWarnings';$job.LastError=($record.Warnings -join '; ')}
                    $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;RunId=$job.RunId;Status=$job.Status;EvidencePath=$job.EvidencePath;CompletedAt=$job.CompletedAt;Error=$job.LastError})
                    Save-ECCampaignState -State $live
                    if($job.Status -eq 'CompletedWithWarnings'){
                        $warningScope='Scene'
                        if([string]$runtime.Kind -eq 'Qwen36' -and [bool]$record.PromptCountParityPassed){$warningScope='Job'}
                        $targets=Get-ECQwenHoldTargets -Jobs $live.Jobs -ModelId $modelId -SceneId ([string]$job.SceneId) -FailureScope $warningScope
                        foreach($sibling in $targets){$sibling.Status='HeldForRepair';$sibling.HoldReason=$(if($warningScope -eq 'Scene'){'Same-scene rendered-prompt preflight/parity failure; all four conditions for this scene are held.'}else{'This individual request completed with warnings; independent scene and preset lanes remain eligible.'})}
                        if($targets.Count -gt 0){Save-ECCampaignState -State $live}
                    }
                }catch{
                    $job.Status='HeldForRepair';$job.LastError=$_.Exception.Message;$job.CompletedAt=(Get-Date).ToString('o')
                    $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;Status='HeldForRepair';Error=$job.LastError;CompletedAt=$job.CompletedAt})
                    $failureScope='Scene'
                    if([string]$runtime.Kind -eq 'Qwen36'){$failureScope=Get-ECQwenFailureScope -Message $job.LastError}
                    $targets=Get-ECQwenHoldTargets -Jobs $live.Jobs -ModelId $modelId -SceneId ([string]$job.SceneId) -FailureScope $failureScope
                    foreach($dependent in $targets){
                        $dependent.Status='HeldForRepair'
                        if($failureScope -eq 'SharedRuntime'){$dependent.HoldReason='Shared Qwen runtime identity/context/ownership failure; all queued jobs for this model are held.'}
                        else{$dependent.HoldReason='Scene-local context/tokenizer/prompt/transport failure; unrelated scenes remain queued.'}
                    }
                    Save-ECCampaignState -State $live
                    Write-Host ('Held '+$job.LaneId+': '+$job.LastError) -ForegroundColor Red
                }
            }
        }finally{
            $newRunId=''
            $newPid=0
            if(Test-Path -LiteralPath $runtime.StatePath -PathType Leaf){
                try{$liveState=Get-Content -LiteralPath $runtime.StatePath -Raw -Encoding UTF8|ConvertFrom-Json;$newRunId=[string]$liveState.RunId;$newPid=[int]$liveState.ProcessId}catch{}
            }
            if($newPid -gt 0 -and $newRunId -ne $previousRunId){
                try{Stop-ECQwenRuntime -Runtime $runtime|Out-Null}catch{Write-Host ('CRITICAL: new Qwen run unload/stop cleanup not confirmed; owner state retained for recovery. '+$_.Exception.Message) -ForegroundColor Red}
            }
            try{$restore=Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace;Write-Host ('Processor ceiling restore: '+$restore.Status+' | '+$restore.Message) -ForegroundColor Green}
            catch{Write-Host ('CRITICAL: exact processor ceiling restore failed; recovery journal preserved: '+$_.Exception.Message) -ForegroundColor Red;throw}
        }
    }
}
function Release-ECQwenFullQueue {
    param([string]$ModelId,[string]$ReleaseUnit='')
    if($ModelId -like 'Qwen3.6*'){
        if([string]::IsNullOrWhiteSpace($ReleaseUnit)){
            $ReleaseUnit=Read-Host 'Release unit: BASELINE:BM-CHRON-001, BASELINE:BM-SYNTH-001, BASELINE:BM-WRITE-001, BASELINE:BM-SEMANTIC-001, PRESET-A, PRESET-B, or PRESET-C'
        }
        Release-ECQwen36PilotUnit -ReleaseUnit $ReleaseUnit
        return
    }
    $state=Get-ECState
    $model=Get-ECQwenDefinition -ModelId $ModelId
    $phase='QWEN_PILOT_Q4';if($ModelId -like 'Qwen3.6*'){$phase='QWEN_PILOT_Q36'}
    $pilot=@($state.Jobs|Where-Object {$_.Phase -eq $phase -and $_.Status -in @('Completed','CompletedWithWarnings')})
    if($pilot.Count -ne 7 -or @($pilot|Where-Object {$_.Status -ne 'Completed'}).Count -gt 0){throw 'All seven pilot jobs must complete without warnings before release.'}
    if(@($pilot|Where-Object {$_.ReviewStatus -ne 'APPROVE'}).Count -gt 0){throw 'Each of the seven pilot outputs must be individually reviewed and marked APPROVE in the review menu before full-queue release.'}
    $answer=Read-Host ('Review all seven pilot outputs for '+$ModelId+' and type APPROVE to create the 48-run matrix')
    if($answer -cne 'APPROVE'){Write-Host 'Full queue remains unreleased.' -ForegroundColor Yellow;return}
    if($null -eq $state.PilotReviews.PSObject.Properties[$ModelId]){$state.PilotReviews|Add-Member -NotePropertyName $ModelId -NotePropertyValue ([pscustomobject]@{Decision='APPROVE';ReviewedAt=(Get-Date).ToString('o');Reviewer='Local operator'})}
    else{$state.PilotReviews.$ModelId.Decision='APPROVE';$state.PilotReviews.$ModelId.ReviewedAt=(Get-Date).ToString('o')}
    $reuseCount=0
    foreach($scene in @($script:ECManifest.QwenScenes)){
        $pilotJob=@($pilot|Where-Object {$_.SceneId -eq $scene.BenchmarkId -and $_.LaneType -eq 'PilotBaseline'})|Select-Object -First 1
        $reuse=$null
        if($pilotJob -and (Test-Path -LiteralPath $pilotJob.EvidencePath -PathType Leaf)){
            $rec=Get-Content -LiteralPath $pilotJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
            $expectedRuntimeHash='';$expectedModelHash=''
            if($ModelId -like 'Qwen3.6*'){$gate=Get-Content -LiteralPath (Join-Path $script:ECWorkspace 'Launcher\State\Qwen36RustingStrata189Gate.json') -Raw -Encoding UTF8|ConvertFrom-Json;$expectedRuntimeHash=$gate.RuntimeSha256;$expectedModelHash=$gate.ModelSha256}
            else{$gate=Get-Content -LiteralPath (Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataGate.json') -Raw -Encoding UTF8|ConvertFrom-Json;$expectedRuntimeHash=$gate.Runtime.Sha256;$expectedModelHash=$gate.FirstShard.Sha256}
            $sceneNow=Get-ECScene -SceneId $scene.BenchmarkId
            $expectedPromptHash=Get-ECHashText -Text (([string]$sceneNow.Scene.SystemPrompt)+[Environment]::NewLine+[string]$sceneNow.Scene.UserPrompt)
            $expectedParameters=ConvertTo-ECJson -Object $model.BaselinePreset.Parameters
            $actualParameters=ConvertTo-ECJson -Object $rec.PresetParameters
            $exact=($rec.ModelId -eq $ModelId -and $rec.RuntimeSHA256 -eq $expectedRuntimeHash -and $rec.ModelSHA256 -eq $expectedModelHash -and $rec.SceneSHA256 -eq $sceneNow.SHA256 -and $rec.PromptSHA256 -eq $expectedPromptHash -and $rec.ContextTokens -eq 4096 -and $rec.RequestedMaxTokens -eq $scene.MaxTokens -and $rec.PresetId -eq $model.BaselinePreset.Id -and $actualParameters -eq $expectedParameters -and $rec.RunnerSHA256 -eq $script:ECRunnerHash -and $rec.FinishReason -eq 'stop' -and $rec.ContextFitConfirmed -eq $true -and -not [string]::IsNullOrWhiteSpace([string]$rec.ApiModelId) -and [string]$rec.Status -eq 'Completed')
            if($exact){$reuse=$rec}
        }
        $conditions=@([pscustomobject]@{Id=$model.BaselinePreset.Id;Parameters=$model.BaselinePreset.Parameters})+@($model.CompoundPresets)
        foreach($condition in $conditions){for($rep=1;$rep -le 3;$rep++){
            $job=New-ECJob -Phase $(if($ModelId -like 'Qwen3.6*'){'QWEN_FULL_Q36'}else{'QWEN_FULL_Q4'}) -ModelId $ModelId -SceneId $scene.BenchmarkId -PresetId $condition.Id -Parameters $condition.Parameters -Repetition $rep -LaneType 'FullMatrix'
            if($condition.Id -eq $model.BaselinePreset.Id -and $rep -eq 1 -and $null -ne $reuse){$job.Status='Completed';$job.RunId=$reuse.RunId;$job.EvidencePath=$reuse.EvidencePath;$job.ReuseFromPilotRunId=$reuse.RunId;$job.CompletedAt=(Get-Date).ToString('o');$job.HoldReason='Pilot baseline reused after exact model/runtime/scene/context/output/preset/runner checks.';$reuseCount++}
            $state.Jobs=@($state.Jobs)+@($job)
        }}
    }
    Save-ECCampaignState -State $state
    Write-Host ('Full Qwen matrix released. 48 cells; reused '+$reuseCount+' pilot baseline runs; additional generation count='+(48-$reuseCount)+'.') -ForegroundColor Green
}
function Invoke-ECLegacyCore {
    $state=Get-ECState
    $pending=@($state.Jobs|Where-Object {$_.Phase -eq 'LEGACY_CORE' -and $_.Status -eq 'Queued'})
    if($pending.Count -eq 0){Write-Host 'No queued legacy core jobs.' -ForegroundColor Yellow;return}
    Invoke-ECLegacyPhase -Phase 'LEGACY_CORE'
}
function Release-ECNemotronConditional {
    $state=Get-ECState
    $core=@($state.Jobs|Where-Object {$_.Phase -eq 'LEGACY_CORE' -and $_.ModelId -eq 'Nemotron-3-Nano-4B' -and $_.SceneId -eq 'BM-CHRON-001'})
    if($core.Count -ne 6 -or @($core|Where-Object {$_.Status -ne 'Completed' -or $_.ReviewStatus -ne 'APPROVE'}).Count -gt 0){throw 'All six Nemotron N1/N4 core outputs must complete and be individually reviewed APPROVE before conditional release.'}
    $n4=@($core|Where-Object {$_.PresetId -eq 'NEMO-N4-SPECB'})
    $n1=@($core|Where-Object {$_.PresetId -eq 'NEMO-N1-BASE'})
    if($n4.Count -ne 3 -or $n1.Count -ne 3){throw 'Expected three official N1 baseline and three N4 candidate core results.'}
    $jobs=@($state.Jobs|Where-Object {$_.Phase -eq 'NEMOTRON_CONDITIONAL' -and $_.Status -eq 'HeldForReview'})
    if($jobs.Count -ne 6){throw 'Conditional Nemotron batch not found or already released.'}
    $rationale=Read-Host 'Record why N4 is repeatably better than official N1 without a hard provenance/constraint failure'
    if([string]::IsNullOrWhiteSpace($rationale)){throw 'A human comparison rationale is required; conditional lane remains held.'}
    $answer=Read-Host 'Type RELEASE-NEMOTRON-CONDITIONAL to release six one-factor follow-ups'
    if($answer -cne 'RELEASE-NEMOTRON-CONDITIONAL'){return}
    foreach($job in $jobs){$job.Status='Queued';$job.HoldReason='Human-reviewed repeatable N4 advantage; rationale='+$rationale}
    if($null -eq $state.PSObject.Properties['ConditionalReleaseNotes']){$state|Add-Member -NotePropertyName ConditionalReleaseNotes -NotePropertyValue ([pscustomobject]@{})}
    $state.ConditionalReleaseNotes|Add-Member -NotePropertyName Nemotron -NotePropertyValue ([pscustomobject]@{Rationale=$rationale;ReleasedAt=(Get-Date).ToString('o');CoreRunIds=@($core|ForEach-Object {$_.RunId})}) -Force
    Save-ECCampaignState -State $state
}
function Release-ECWinnerCrossValidation {
    param([ValidateSet('Gemma-4-26B-A4B','Phi-4-mini-instruct')][string]$ModelId,[string]$WinnerPresetId)
    $model=Get-ECModelDefinition -ModelId $ModelId
    $allowed=@($model.PrimaryConditions|ForEach-Object {$_.Id})
    if($allowed -notcontains $WinnerPresetId){throw 'Selected winner is not one of the tested primary conditions.'}
    $stateBefore=Get-ECState
    $primary=@($stateBefore.Jobs|Where-Object {$_.ModelId -eq $ModelId -and $_.SceneId -eq $model.PrimaryScene})
    if($primary.Count -eq 0 -or @($primary|Where-Object {$_.Status -ne 'Completed' -or $_.ReviewStatus -ne 'APPROVE'}).Count -gt 0){throw 'Every primary-ladder output must complete and be individually reviewed APPROVE before selecting the winner.'}
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.ModelId -eq $ModelId -and $_.LaneType -eq 'WinnerCrossValidation' -and $_.Status -eq 'HeldForReview'})
    if($jobs.Count -ne 3){throw 'Expected exactly three held winner cross-validation requests.'}
    $winner=@($model.PrimaryConditions|Where-Object {$_.Id -eq $WinnerPresetId})|Select-Object -First 1
    foreach($job in $jobs){$job.PresetId=$WinnerPresetId;$job.Parameters=$winner.Parameters;$job.JobId=$job.Phase+'|'+$job.ModelId+'|'+$job.SceneId+'|'+$WinnerPresetId+'|R'+$job.Repetition;$job.Status='Queued';$job.HoldReason='Released after human winner selection: '+$WinnerPresetId}
    $state.WinnerSelections|Add-Member -NotePropertyName $ModelId -NotePropertyValue ([pscustomobject]@{WinnerPresetId=$WinnerPresetId;SelectedAt=(Get-Date).ToString('o')}) -Force
    Save-ECCampaignState -State $state
}
function Set-ECJobReview {
    param([string]$RunId,[ValidateSet('APPROVE','HOLD','REJECT')][string]$Decision,[string]$Comment='')
    $state=Get-ECState
    $job=@($state.Jobs|Where-Object {$_.RunId -eq $RunId})|Select-Object -First 1
    if($null -eq $job -or -not(Test-Path -LiteralPath $job.EvidencePath -PathType Leaf)){throw 'RunId/evidence file not found in campaign index.'}
    if([string]$job.Phase -eq 'BM_DISTILL_PACKET' -and $Decision -eq 'APPROVE'){
        $packet=Get-Content -LiteralPath $job.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
        if([string]$job.Status -ne 'Completed' -or $null -eq $packet.ComponentPacketValidation -or $packet.ComponentPacketValidation.Passed -ne $true){throw 'Packet approval requires completed generation and deterministic PASS.'}
        if([string]::IsNullOrWhiteSpace($Comment)){throw 'Human semantic-review comment is required for BM-DISTILL packet approval.'}
    }
    $reviewedAt=Get-Date
    $review=[pscustomobject]@{RunId=$RunId;Decision=$Decision;Comment=$Comment;ReviewedAt=$reviewedAt.ToString('o');Reviewer='Local operator'}
    $reviewPath=Join-Path $script:ECReviewRoot ($RunId+'.review.'+$reviewedAt.ToString('yyyyMMdd_HHmmss_fff')+'.json')
    Write-ECJson -Object $review -Path $reviewPath -NoOverwrite
    if($null -eq $job.PSObject.Properties['ReviewHistory']){$job|Add-Member -NotePropertyName ReviewHistory -NotePropertyValue @()}
    $job.ReviewHistory=@($job.ReviewHistory)+@($review)
    $job.ReviewStatus=$Decision;$job.ReviewPath=$reviewPath
    Save-ECCampaignState -State $state
}
function Resume-ECInterruptedJobs {
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.Status -eq 'Interrupted'})
    if($jobs.Count -eq 0){Write-Host 'No interrupted campaign jobs.' -ForegroundColor Yellow;return}
    $answer=Read-Host ('After checking the previous attempt/evidence, type RESUME to requeue '+$jobs.Count+' interrupted jobs')
    if($answer -cne 'RESUME'){return}
    foreach($job in $jobs){$job.Status='Queued';$job.HoldReason='Explicit RESUME after process interruption; previous attempt remains in AttemptHistory.'}
    Save-ECCampaignState -State $state
}
function Resume-ECHeldLane {
    param([string]$ModelId,[string]$SceneId)
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.ModelId -eq $ModelId -and $_.SceneId -eq $SceneId -and $_.Status -eq 'HeldForRepair'})
    if($jobs.Count -eq 0){Write-Host 'No held jobs found for that model/scene.' -ForegroundColor Yellow;return}
    $answer=Read-Host ('After repairing the cause and reviewing prior evidence, type RESUME to release '+$jobs.Count+' held jobs')
    if($answer -cne 'RESUME'){return}
    foreach($job in $jobs){$job.Status='Queued';$job.HoldReason='Manually resumed after repair; prior attempts remain in AttemptHistory.'}
    Save-ECCampaignState -State $state
}
function Invoke-ECQwen4TechnicalQualification {
    Assert-ECNoKoboldRuntime
    $ceiling=Start-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace -MaximumPerformancePercent ([int]$script:ECManifest.ExecutionPolicy.ProcessorMaximumPerformanceCeilingPercent)
    try{
        $model=Get-ECQwenDefinition -ModelId 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS'
        $life=Join-Path $script:ECQwenModuleRoot 'Qwen4RustingStrataLifecycle.ps1'
        if(-not(Test-Path -LiteralPath $life -PathType Leaf)){throw 'Qwen4 lifecycle adapter is missing.'}
        . $life
        $gatePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataGate.json'
        $statePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataServer.json'
        $null=Invoke-Qwen4TechnicalQualification -WorkspaceRoot $script:ECWorkspace -ModelDefinition $model -GatePath $gatePath -StatePath $statePath -RunRoot $script:ECRunRoot
        $state=Get-ECState
        foreach($job in @($state.Jobs|Where-Object {$_.Phase -eq 'QWEN_PILOT_Q4' -and $_.Status -eq 'HeldForRepair'})){$job.Status='Queued';$job.HoldReason='Technical Qwen4 exact-input/runtime/API/unload/stop qualification passed.'}
        Save-ECCampaignState -State $state
        Write-Host 'Qwen4 cleared for its seven-request semantic pilot only.' -ForegroundColor Green
    }finally{
        $restore=Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace
        Write-Host ('Qwen4 technical qualification processor ceiling restore: '+$restore.Status+' | '+$restore.Message) -ForegroundColor Green
    }
}
function Show-ECCampaignStatus {
    $state=Get-ECState
    Write-Host ''
    Write-Host 'INTEGRATED EXECUTION CAMPAIGN v0.5' -ForegroundColor Cyan
    Write-Host ('Manifest SHA-256: '+$script:ECManifestHash) -ForegroundColor DarkGray
    foreach($group in @($state.Jobs|Group-Object Phase)){
        $counts=@($group.Group|Group-Object Status|ForEach-Object {$_.Name+'='+$_.Count}) -join ', '
        Write-Host ($group.Name+': '+$counts)
    }
    Write-Host 'Qwen pilot reviews:'
    foreach($model in @($script:ECManifest.QwenModels)){
        $decision=Get-ECProperty -Object $state.PilotReviews -Name ([string]$model.ModelId) -Default $null
        $text='PENDING';if($null -ne $decision){$text=[string]$decision.Decision}
        Write-Host ('  '+$model.ModelId+': '+$text)
    }
    Write-Host ''
}
function Export-ECReviewPacket {
    $state=Get-ECState
    $records=@()
    foreach($job in @($state.Jobs|Where-Object {$_.EvidencePath -and (Test-Path -LiteralPath $_.EvidencePath -PathType Leaf)})){
        $run=Get-Content -LiteralPath $job.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
        $records+=@([pscustomobject]@{JobId=$job.JobId;RunId=$job.RunId;Phase=$job.Phase;ModelId=$job.ModelId;SceneId=$job.SceneId;PresetId=$job.PresetId;Repetition=$job.Repetition;Status=$job.Status;EvidencePath=$job.EvidencePath;VisibleOutput=$run.VisibleOutput;ReasoningContent=$run.ReasoningContent;Warnings=$run.Warnings})
    }
    $packet=[pscustomobject]@{CampaignId=$state.CampaignId;CreatedAt=(Get-Date).ToString('o');ManifestSHA256=$script:ECManifestHash;RunnerSHA256=$script:ECRunnerHash;PilotReviews=$state.PilotReviews;WinnerSelections=$state.WinnerSelections;ComponentReviews=(Get-ECProperty -Object $state -Name 'ComponentReviews' -Default $null);Runs=$records}
    $path=Join-Path $script:ECReviewRoot ('CampaignReview_'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.json')
    Write-ECJson -Object $packet -Path $path -NoOverwrite
    Write-Host ('Review packet created: '+$path) -ForegroundColor Green
    Start-Process -FilePath 'explorer.exe' -ArgumentList ('"'+$script:ECReviewRoot+'"')|Out-Null
}
function Get-ECRouteFixtureResult {
    param([ValidateSet('A','B')][string]$Scenario)
    $safety=512;$auditWindow=12288;$auditMaxOutput=768
    if($Scenario -eq 'A'){
        $inputTokens=11300;$requestedOutputTokens=640;$required=$inputTokens+$requestedOutputTokens+$safety
        $distillInput=11300;$distillMaxOutput=3072;$distillWindow=16384;$distillRequired=$distillInput+$distillMaxOutput+$safety
        $passed=($required -gt $auditWindow) -and ($distillRequired -le $distillWindow) -and ($requestedOutputTokens -le $auditMaxOutput)
        return [pscustomobject]@{Scenario='A';InputTokens=$inputTokens;RequestedOutputTokens=$requestedOutputTokens;SafetyMarginTokens=$safety;AuditContextWindow=$auditWindow;AuditRequiredTokens=$required;DirectAuditFits=$false;DistillerInputTokens=$distillInput;DistillerMaxOutputTokens=$distillMaxOutput;DistillerContextWindow=$distillWindow;DistillerRequiredTokens=$distillRequired;DistillerFits=($distillRequired -le $distillWindow);Route=@('DISTILL-4B','AUDIT-26B');Qualification='SyntheticOnly';Passed=[bool]$passed;Note='The distilled packet must be recounted before AUDIT-26B; no token count is assumed for its output.'}
    }
    $inputTokens=5500;$requestedOutputTokens=640;$required=$inputTokens+$requestedOutputTokens+$safety;$fits=$required -le $auditWindow
    return [pscustomobject]@{Scenario='B';InputTokens=$inputTokens;RequestedOutputTokens=$requestedOutputTokens;SafetyMarginTokens=$safety;AuditContextWindow=$auditWindow;AuditRequiredTokens=$required;DirectAuditFits=[bool]$fits;Route=@('AUDIT-26B');Qualification='SyntheticOnly';Passed=[bool]$fits;Note='Direct qualified auditor route; no distiller or writer is added.'}
}
function Invoke-ECRouteFixturePhase {
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.Phase -eq 'BM_ROUTE_FIXTURE' -and $_.Status -eq 'Queued'})
    if($jobs.Count -eq 0){Write-Host 'No queued BM-ROUTE-001 synthetic fixtures.' -ForegroundColor Yellow;return}
    $sceneInfo=Get-ECScene -SceneId 'BM-ROUTE-001'
    foreach($original in $jobs){
        $live=Get-ECState;$job=@($live.Jobs|Where-Object {$_.JobId -eq $original.JobId})|Select-Object -First 1
        if($null -eq $job -or $job.Status -ne 'Queued'){continue}
        $job.Status='Running';$job.Attempts=[int]$job.Attempts+1;$job.StartedAt=(Get-Date).ToString('o');Save-ECCampaignState -State $live
        try{
            $route=Get-ECRouteFixtureResult -Scenario ([string]$job.Parameters.Scenario)
            $runId=(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
            $record=[pscustomobject]@{SchemaVersion=1;RunId=$runId;CampaignId=$script:ECManifest.CampaignId;Phase=$job.Phase;ComponentId=$job.ComponentId;ExecutionKind='DeterministicFixture';GenerativeCalls=0;LaneId=$job.LaneId;LaneType=$job.LaneType;ModelId='DeterministicController';RuntimeId='None';SceneId=$job.SceneId;ScenePath=$sceneInfo.Path;SceneSHA256=$sceneInfo.SHA256;PresetId=$job.PresetId;Scenario=[string]$job.Parameters.Scenario;RouteEvidence=$route;SourceVersion=[string]$sceneInfo.Scene.SourceVersion;Status=$(if($route.Passed){'Completed'}else{'CompletedWithWarnings'});SyntheticOnly=$true;RoleQualificationChanged=$false;SemanticStatus='PENDING_HUMAN_REVIEW';StartedAt=$job.StartedAt;CompletedAt=(Get-Date).ToString('o');HumanReview='Pending';RunnerSHA256=$script:ECRunnerHash;CreatedAt=(Get-Date).ToString('o')}
            $saved=Save-ECRunRecord -Record $record
            $job.RunId=$saved.RunId;$job.EvidencePath=$saved.EvidencePath;$job.CompletedAt=$saved.CompletedAt;$job.Status=$saved.Status
            $job.LastError=$(if($saved.Status -eq 'Completed'){''}else{'Synthetic route fixture failed.'})
            $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;RunId=$job.RunId;Status=$job.Status;EvidencePath=$job.EvidencePath;CompletedAt=$job.CompletedAt;Error=$job.LastError})
            Save-ECCampaignState -State $live
        }catch{$job.Status='HeldForRepair';$job.LastError=$_.Exception.Message;$job.CompletedAt=(Get-Date).ToString('o');Save-ECCampaignState -State $live}
    }
}
function Invoke-ECComponentPilots {
    param([switch]$RunTrack,[switch]$RunRoute)
    if($RunTrack){Invoke-ECLegacyPhase -Phase 'BM_TRACK_PILOT'}
    if($RunRoute){Invoke-ECRouteFixturePhase}
}
function Release-ECComponentDistillCandidate {
    param([ValidateSet('Phi-4-mini-instruct','Nemotron-3-Nano-4B')][string]$ModelId,[Parameter(Mandatory=$true)][string]$Rationale)
    if([string]::IsNullOrWhiteSpace($Rationale)){throw 'A human selection rationale is required.'}
    $state=Get-ECState
    $trackAll=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-TRACK-001' -and $_.SceneId -eq 'BM-TRACK-001'})
    if($trackAll.Count -ne 2 -or @($trackAll|Where-Object {$_.Status -notin @('Completed','CompletedWithWarnings') -or $_.ReviewStatus -eq 'Pending'}).Count -gt 0){throw 'Both TRACK candidates must complete and receive individual review before helper selection.'}
    $track=@($trackAll|Where-Object {$_.ModelId -eq $ModelId -and $_.Status -eq 'Completed' -and $_.ReviewStatus -eq 'APPROVE'})
    if($track.Count -ne 1){throw 'Selected helper must pass BM-TRACK and receive APPROVE.'}
    $role=Get-ECModelDefinition -ModelId $ModelId
    $roleEvidence=@($state.Jobs|Where-Object {$_.Phase -eq 'LEGACY_CORE' -and $_.ModelId -eq $ModelId -and $_.SceneId -eq [string]$role.PrimaryScene -and $_.Status -eq 'Completed' -and $_.ReviewStatus -eq 'APPROVE' -and $_.EvidencePath -and (Test-Path -LiteralPath $_.EvidencePath -PathType Leaf)})
    if($roleEvidence.Count -lt 1){throw ('Human-approved v0.5 primary-scene role evidence is required before selecting '+$ModelId+' as the distiller.')}
    $packetJobs=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_PACKET'})
    if($packetJobs.Count -ne 2){throw 'Expected exactly two held candidate packet lanes.'}
    $selected=@($packetJobs|Where-Object {$_.ModelId -eq $ModelId -and $_.Status -eq 'HeldForReview'})
    if($selected.Count -ne 1){throw 'Selected distiller is missing, already released, or not independently held.'}
    foreach($job in $packetJobs){if($job.ModelId -eq $ModelId){$job.Status='Queued';$job.HoldReason='Selected after BM-TRACK-001 human approval: '+$Rationale}else{$job.HoldReason='Not selected for BM-DISTILL-001; remains held. '+$Rationale}}
    if($null -eq $state.PSObject.Properties['ComponentReviews']){$state|Add-Member -NotePropertyName ComponentReviews -NotePropertyValue ([pscustomobject]@{})}
    $state.ComponentReviews|Add-Member -NotePropertyName BM_DISTILL_HELPER -NotePropertyValue ([pscustomobject]@{ModelId=$ModelId;Rationale=$Rationale;SelectedAt=(Get-Date).ToString('o')}) -Force
    Save-ECCampaignState -State $state
}
function Release-ECComponentDistillContinuation {
    $state=Get-ECState
    $reviews=Get-ECProperty -Object $state -Name 'ComponentReviews' -Default $null
    $selection=Get-ECProperty -Object $reviews -Name 'BM_DISTILL_HELPER' -Default $null
    if($null -eq $selection){throw 'No human-selected BM-DISTILL helper exists.'}
    $modelId=[string]$selection.ModelId
    $packetJob=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_PACKET' -and $_.ModelId -eq $modelId})|Select-Object -First 1
    if($null -eq $packetJob -or $packetJob.Status -ne 'Completed' -or $packetJob.ReviewStatus -ne 'APPROVE'){throw 'Selected packet must complete and receive APPROVE after deterministic and semantic review.'}
    $packet=Get-Content -LiteralPath $packetJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
    if($null -eq $packet.ComponentPacketValidation -or $packet.ComponentPacketValidation.Passed -ne $true){throw 'Selected packet deterministic gate did not pass.'}
    $pair=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_GEMMA_COMPARE'})
    if($pair.Count -ne 2 -or @($pair|Where-Object {$_.Status -ne 'HeldForReview'}).Count -gt 0){throw 'Expected two held direct/assisted Gemma arms.'}
    foreach($job in $pair){
        $job.Status='Queued';$job.DistillerRunId=[string]$packetJob.RunId;$job.DistillerModelId=$modelId
        $job.DistillerEvidencePath=[string]$packetJob.EvidencePath;$job.PacketSHA256=[string]$packet.ComponentPacketSHA256
        $job.HoldReason='Released after deterministic packet PASS and human semantic approval.'
    }
    $reviews|Add-Member -NotePropertyName BM_DISTILL_CONTINUATION_RELEASE -NotePropertyValue ([pscustomobject]@{ModelId=$modelId;PacketRunId=$packetJob.RunId;ReleasedAt=(Get-Date).ToString('o');ReviewPath=$packetJob.ReviewPath}) -Force
    Save-ECCampaignState -State $state
}
function Test-ECDistillPairContextFit {
    Assert-ECNoQwenRuntime
    $state=Get-ECState
    $pair=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_GEMMA_COMPARE' -and $_.Status -eq 'Queued'})
    if($pair.Count -ne 2){throw 'Both paired Gemma arms must be queued together.'}
    $direct=@($pair|Where-Object {$_.PresetId -eq 'GEMMA-DISTILL-DIRECT'})|Select-Object -First 1
    $assisted=@($pair|Where-Object {$_.PresetId -eq 'GEMMA-DISTILL-ASSISTED'})|Select-Object -First 1
    if($null -eq $direct -or $null -eq $assisted){throw 'Direct/assisted Gemma pair is incomplete.'}
    try{
        $model=Get-ECModelDefinition -ModelId 'Gemma-4-26B-A4B'
        $binding=Get-ECModelBinding -Model $model
        if(-not(Start-OrSwitchModel -TargetModelFile ([string]$binding.ModelFile) -Quiet -ContextSizeOverride 3072)){throw 'Runtime Manager could not load Gemma at exact 3072 context.'}
        $active=Get-LocalAIActiveModelContext -WorkspaceRoot $script:ECWorkspace -BaseUrl $script:ECBaseUrl -Port ([int]([uri]$script:ECBaseUrl).Port)
        if(-not [string]::Equals([string]$active.ModelFile,[string]$binding.ModelFile,[StringComparison]::OrdinalIgnoreCase)){throw 'Active Gemma model identity mismatch.'}
        $live=Get-LocalAIKoboldContextLimit -BaseUrl $script:ECBaseUrl
        if([int]$live -ne 3072){throw ('AppliedContextMismatch: expected 3072, found '+$live)}
        $resolved=Get-LocalAIModelGenerationProfile -WorkspaceRoot $script:ECWorkspace -ModelContext $active
        foreach($job in @($direct,$assisted)){
            $sceneInfo=Get-ECDistillContinuationSceneInfo -Job $job
            $plan=Get-ECContextPlan -ModelId ([string]$job.ModelId) -ModelFile ([string]$binding.ModelFile) -Profile $resolved.Profile -SceneInfo $sceneInfo -RequiredContextTokens 3072
            if([int]$plan.ContextTokens -ne 3072 -or [int]$plan.MaxTokens -ne 700){throw 'Exact paired context/output contract is not 3072/700.'}
            $job.ContextTokens=[int]$plan.ContextTokens;$job.ContextPlanHash=[string]$plan.PlanSHA256;$job.PromptTokens=[int]$plan.PromptTokens
        }
        Save-ECCampaignState -State $state
        Write-Host ('Context preflight passed: direct='+$direct.PromptTokens+'; assisted='+$assisted.PromptTokens+'; exact context 3072; output 700.') -ForegroundColor Green
        return $true
    }catch{
        $reason=$_.Exception.Message;$status='HeldForRepair'
        if($reason -match '(?i)ContextFitFailure|NoSafeContext|AppliedContextMismatch'){$status='HeldNoSafeContext'}
        foreach($job in @($direct,$assisted)){$job.Status=$status;$job.HoldReason='Paired comparison not dispatched: '+$reason;$job.CompletedAt=(Get-Date).ToString('o')}
        Save-ECCampaignState -State $state
        Write-Host ('Both comparison arms held; no Gemma generation dispatched. '+$reason) -ForegroundColor Yellow
        return $false
    }
}
function Invoke-ECComponentDistillPacket {Invoke-ECLegacyPhase -Phase 'BM_DISTILL_PACKET'}
function Invoke-ECComponentDistillComparison {
    if(-not(Test-ECDistillPairContextFit)){return}
    Invoke-ECLegacyPhase -Phase 'BM_DISTILL_GEMMA_COMPARE'
    $state=Get-ECState
    $pair=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_GEMMA_COMPARE'})
    $directJob=@($pair|Where-Object {$_.PresetId -eq 'GEMMA-DISTILL-DIRECT'})|Select-Object -First 1
    $assistedJob=@($pair|Where-Object {$_.PresetId -eq 'GEMMA-DISTILL-ASSISTED'})|Select-Object -First 1
    if($null -eq $directJob -or $null -eq $assistedJob -or $directJob.Status -notin @('Completed','CompletedWithWarnings') -or $assistedJob.Status -notin @('Completed','CompletedWithWarnings')){Write-Host 'Paired comparison incomplete; no outcome record created.' -ForegroundColor Yellow;return}
    $helperJob=@($state.Jobs|Where-Object {$_.RunId -eq [string]$directJob.DistillerRunId})|Select-Object -First 1
    if($null -eq $helperJob){throw 'Selected helper job is missing from campaign state.'}
    $helper=Get-Content -LiteralPath $helperJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
    $direct=Get-Content -LiteralPath $directJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
    $assisted=Get-Content -LiteralPath $assistedJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
    $metrics=Get-ECDistillComponentEconomyMetrics -HelperRecord $helper -DirectRecord $direct -AssistedRecord $assisted -ContextTokens 3072 -SafetyMarginTokens ([int]$script:ECManifest.ContextPlanner.SafetyMarginTokens)
    $runId=(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
    $record=[pscustomobject]@{
        SchemaVersion=1;RunId=$runId;CampaignId=$script:ECManifest.CampaignId;Phase='BM_DISTILL_COMPONENT_ECONOMY_OUTCOME'
        ComponentId='BM-DISTILL-001';ExecutionKind='PairedComparison'
        HelperModelId=$helper.ModelId;HelperRunId=$helper.RunId;HelperEvidencePath=$helper.EvidencePath
        DirectModelId=$direct.ModelId;DirectRunId=$direct.RunId;DirectEvidencePath=$direct.EvidencePath
        AssistedModelId=$assisted.ModelId;AssistedRunId=$assisted.RunId;AssistedEvidencePath=$assisted.EvidencePath
        GemmaProfileId=$direct.ModelProfileId;GemmaProfileSHA256=$direct.ModelProfileSHA256
        RuntimeId=$direct.RuntimeId;RuntimeSHA256=$direct.RuntimeSHA256
        SceneId='BM-DISTILL-CONTINUATION-001';SceneSHA256=$direct.SceneSHA256;ContextTokens=3072;RequestedMaxTokens=700
        ComponentEconomy=$metrics;FinalQualityDisposition='PENDING_HUMAN_REVIEW';ContextReliefDisposition=$metrics.ContextReliefDisposition
        WorkloadReliefDisposition='PENDING_HUMAN_REVIEW';ReviewStatus='PENDING_HUMAN_REVIEW'
        HelperOutput=$helper.VisibleOutput;DirectFinalOutput=$direct.VisibleOutput;AssistedFinalOutput=$assisted.VisibleOutput
        DirectDeterministicValidation=$direct.DeterministicFinalValidation;AssistedDeterministicValidation=$assisted.DeterministicFinalValidation
        HumanReview='Pending';RunnerSHA256=$script:ECRunnerHash;CreatedAt=(Get-Date).ToString('o')
    }
    $saved=Save-ECRunRecord -Record $record
    $reviews=Get-ECProperty -Object $state -Name 'ComponentReviews' -Default $null
    if($null -eq $reviews){$state|Add-Member -NotePropertyName ComponentReviews -NotePropertyValue ([pscustomobject]@{});$reviews=$state.ComponentReviews}
    $reviews|Add-Member -NotePropertyName BM_DISTILL_COMPARISON -NotePropertyValue ([pscustomobject]@{RunId=$saved.RunId;EvidencePath=$saved.EvidencePath;CreatedAt=$saved.CreatedAt;ReviewStatus='PENDING_HUMAN_REVIEW'}) -Force
    Save-ECCampaignState -State $state
    Write-Host ('BM-DISTILL paired outcome record: '+$saved.EvidencePath) -ForegroundColor Green
}
function Set-ECDistillOutcomeReview {
    param([string]$ComparisonRunId,
        [ValidateSet('NON_INFERIOR','IMPROVED','REGRESSED','FAILED')][string]$FinalQualityDisposition,
        [ValidateSet('YES','NO')][string]$UncertaintyRetention,
        [ValidateSet('PASS','PARTIAL','FAIL')][string]$HelperWorkCorrectness,
        [ValidateSet('YES','NO')][string]$DownstreamReDerivationRequired,
        [ValidateSet('YES','NO')][string]$DownstreamHelperWorkRepeated,
        [ValidateSet('CONTEXT_RELIEF_WIN','NO_CONTEXT_RELIEF','NOT_MATERIAL','PENDING')][string]$ContextReliefDisposition,
        [ValidateSet('WORKLOAD_RELIEF_WIN','NO_WORKLOAD_RELIEF','PENDING')][string]$WorkloadReliefDisposition,
        [ValidateRange(0,7)][int]$HardObligationCoverage,
        [ValidateRange(0,12)][int]$SourceIdCoverage,
        [ValidateRange(0,100000)][int]$RepairVerificationPromptTokens,
        [ValidateRange(0,100000)][int]$RepairVerificationCompletionTokens,
        [string]$Rationale)
    if([string]::IsNullOrWhiteSpace($Rationale)){throw 'Human outcome-review rationale is required.'}
    $state=Get-ECState
    $reviews=Get-ECProperty -Object $state -Name 'ComponentReviews' -Default $null
    $reference=Get-ECProperty -Object $reviews -Name 'BM_DISTILL_COMPARISON' -Default $null
    if($null -eq $reference -or [string]$reference.RunId -ne $ComparisonRunId -or -not(Test-Path -LiteralPath ([string]$reference.EvidencePath) -PathType Leaf)){throw 'BM-DISTILL comparison evidence identity mismatch.'}
    $comparison=Get-Content -LiteralPath ([string]$reference.EvidencePath) -Raw -Encoding UTF8|ConvertFrom-Json
    $metrics=$comparison.ComponentEconomy;$qualityPass=$FinalQualityDisposition -in @('NON_INFERIOR','IMPROVED')
    if($ContextReliefDisposition -eq 'CONTEXT_RELIEF_WIN' -and ([int]$metrics.DownstreamPromptTokensSaved -le 0 -or -not $qualityPass -or $HardObligationCoverage -ne 7 -or $SourceIdCoverage -ne 12 -or $UncertaintyRetention -ne 'YES')){throw 'CONTEXT_RELIEF_WIN requires positive prompt savings, non-inferior quality and complete obligations/provenance/uncertainties.'}
    if($WorkloadReliefDisposition -eq 'WORKLOAD_RELIEF_WIN' -and (-not $qualityPass -or $HardObligationCoverage -ne 7 -or $SourceIdCoverage -ne 12 -or $UncertaintyRetention -ne 'YES' -or $HelperWorkCorrectness -ne 'PASS' -or $DownstreamReDerivationRequired -ne 'NO' -or $DownstreamHelperWorkRepeated -ne 'NO')){throw 'WORKLOAD_RELIEF_WIN requires correct helper work, no repeat/re-derivation, full coverage and non-inferior quality.'}
    $qualityCost='NO_QUALITY_IMPROVEMENT_AT_ADDITIONAL_COST'
    if($FinalQualityDisposition -eq 'IMPROVED' -and ([int]$metrics.WholeRoutePromptTokensAssisted+[int]$metrics.WholeRouteCompletionTokensAssisted -gt [int]$metrics.WholeRoutePromptTokensDirect+[int]$metrics.WholeRouteCompletionTokensDirect)){$qualityCost='QUALITY_IMPROVEMENT_AT_ADDITIONAL_COST_NOT_EFFICIENCY'}
    $review=[pscustomobject]@{
        SchemaVersion=1;ComparisonRunId=$ComparisonRunId;ReviewedAt=(Get-Date).ToString('o');Reviewer='Local operator'
        FinalQualityDisposition=$FinalQualityDisposition;QualityCostDisposition=$qualityCost
        HardObligationCoverage=[pscustomobject]@{Required=7;Retained=$HardObligationCoverage}
        SourceIdCoverage=[pscustomobject]@{Required=12;Retained=$SourceIdCoverage};UncertaintyRetention=$UncertaintyRetention
        HelperWorkCorrectness=$HelperWorkCorrectness;DownstreamReDerivationRequired=$DownstreamReDerivationRequired
        DownstreamHelperWorkRepeated=$DownstreamHelperWorkRepeated
        RepairVerificationPromptTokens=$RepairVerificationPromptTokens;RepairVerificationCompletionTokens=$RepairVerificationCompletionTokens
        RepairAndVerificationTokens=$RepairVerificationPromptTokens+$RepairVerificationCompletionTokens
        ContextReliefDisposition=$ContextReliefDisposition;WorkloadReliefDisposition=$WorkloadReliefDisposition;Rationale=$Rationale
        WholeRoutePromptTokensDirect=$metrics.WholeRoutePromptTokensDirect
        WholeRoutePromptTokensAssisted=([int]$metrics.WholeRoutePromptTokensAssisted+$RepairVerificationPromptTokens)
        WholeRouteCompletionTokensDirect=$metrics.WholeRouteCompletionTokensDirect
        WholeRouteCompletionTokensAssisted=([int]$metrics.WholeRouteCompletionTokensAssisted+$RepairVerificationCompletionTokens)
    }
    $reviewPath=Join-Path $script:ECReviewRoot ($ComparisonRunId+'.component-economy-review.'+(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'.json')
    Write-ECJson -Object $review -Path $reviewPath -NoOverwrite
    $reviews|Add-Member -NotePropertyName BM_DISTILL_OUTCOME -NotePropertyValue ([pscustomobject]@{ComparisonRunId=$ComparisonRunId;ReviewPath=$reviewPath;FinalQualityDisposition=$FinalQualityDisposition;ContextReliefDisposition=$ContextReliefDisposition;WorkloadReliefDisposition=$WorkloadReliefDisposition;ReviewedAt=$review.ReviewedAt}) -Force
    Save-ECCampaignState -State $state
}

function Test-ECKestrelDirectDefinition {
    param($Definition,$ControlDefinition)
    $errors=New-Object System.Collections.ArrayList
    if([string]$Definition.Id -ne 'Pilot_Kestrel_GemmaDirect_v0170'){[void]$errors.Add('PipelineIdMismatch')}
    if($Definition.BenchmarkOnly -ne $true){[void]$errors.Add('BenchmarkOnlyRequired')}
    if([string]$Definition.ModelBinding -ne 'StageSpecificKoboldCppModels'){[void]$errors.Add('StageSpecificModelBindingRequired')}
    if([string]$Definition.DefaultInputFile -ne [string]$ControlDefinition.DefaultInputFile){[void]$errors.Add('SourceInputMismatch')}
    if((ConvertTo-Json -InputObject $Definition.ReferenceFiles -Depth 20 -Compress) -ne (ConvertTo-Json -InputObject $ControlDefinition.ReferenceFiles -Depth 20 -Compress)){[void]$errors.Add('AuthoritativeReferencesMismatch')}
    if([string]$Definition.CalculationPlanPath -ne [string]$ControlDefinition.CalculationPlanPath){[void]$errors.Add('CalculationPlanMismatch')}
    if(@($Definition.Stages).Count -ne 1){[void]$errors.Add('SingleStageRequired')}
    if(@($ControlDefinition.Stages).Count -lt 1){[void]$errors.Add('ControlFinalStageUnavailable');return [pscustomobject]@{Passed=$false;Errors=@($errors.ToArray())}}
    $controlFinal=@($ControlDefinition.Stages|Where-Object {$_.Id -eq [string]$ControlDefinition.FinalOutputStageId})|Select-Object -First 1
    $stage=@($Definition.Stages|Select-Object -First 1)[0]
    if([string]$Definition.FinalOutputStageId -ne [string]$stage.Id){[void]$errors.Add('FinalStageIdentityMismatch')}
    if([string]$stage.ModelProfileId -ne 'Gemma-4-26B-A4B'){[void]$errors.Add('GemmaProfileMismatch')}
    if([string]$stage.GenerationPreset -ne 'Creative-Exploratory' -or [string]$stage.GenerationPreset -ne [string]$controlFinal.GenerationPreset){[void]$errors.Add('GenerationPresetMismatch')}
    if([int]$stage.MaxTokens -ne 1500 -or [int]$stage.MaxTokens -ne [int]$controlFinal.MaxTokens){[void]$errors.Add('RequestedOutputMismatch')}
    if([int]$stage.MinimumOutputTokens -ne 800 -or [int]$stage.MinimumOutputTokens -ne [int]$controlFinal.MinimumOutputTokens){[void]$errors.Add('MinimumOutputMismatch')}
    if([string]$stage.OutputContract -cne [string]$controlFinal.OutputContract){[void]$errors.Add('FinalOutputContractMismatch')}
    if((ConvertTo-Json -InputObject $stage.OutputValidation -Depth 20 -Compress) -cne (ConvertTo-Json -InputObject $controlFinal.OutputValidation -Depth 20 -Compress)){[void]$errors.Add('FinalOutputValidationMismatch')}
    if([int]$Definition.ContextManager.RuntimeContextTokens -ne 4096){[void]$errors.Add('Exact4096ContextRequired')}
    if([int]$Definition.ContextManager.SafetyMarginTokens -ne 256 -or [int]$Definition.ContextManager.MinimumOutputTokens -ne 800 -or $Definition.ContextManager.NoOutputBudgetReduction -ne $true){[void]$errors.Add('StrictOutputBudgetPolicyMismatch')}
    if([string]$Definition.ContextManager.Mode -ne 'ExactTokenizerPreflight' -or $Definition.ContextManager.ExactTokenizerPreflight -ne $true){[void]$errors.Add('ExactTokenizerPreflightRequired')}
    $template=[string]$stage.UserPromptTemplate
    foreach($required in @('{{input}}','{{reference:kestrel_audit_facts}}','{{verified_calculations}}')){
        if(-not $template.Contains($required)){[void]$errors.Add(('Required source/calculation placeholder missing: '+$required))}
    }
    if($template -match '\{\{stage:|\{\{stage_validation:|\{\{previous_output\}\}'){[void]$errors.Add('PriorModelHandoffForbidden')}
    if([string]$Definition.BenchmarkLogging.DatasetName -ne 'Kestrel_Direct_Single_Gemma_v0170'){[void]$errors.Add('IndependentBenchmarkDatasetRequired')}
    return [pscustomobject]@{Passed=([bool]($errors.Count -eq 0));Errors=@($errors.ToArray())}
}
function Get-ECKestrelDirectReadiness {
    $definitionPath=Join-Path $script:ECWorkspace 'Config\Pipelines\Pilot_Kestrel_GemmaDirect_v0170.json'
    $controlPath=Join-Path $script:ECWorkspace 'Config\Pipelines\Pilot_Kestrel_GemmaControl_v0160.json'
    if(-not(Test-Path -LiteralPath $definitionPath -PathType Leaf)){throw 'Direct Gemma pipeline definition is missing.'}
    if(-not(Test-Path -LiteralPath $controlPath -PathType Leaf)){throw 'Matched Gemma control definition is missing.'}
    $definition=Get-Content -LiteralPath $definitionPath -Raw -Encoding UTF8|ConvertFrom-Json
    $control=Get-Content -LiteralPath $controlPath -Raw -Encoding UTF8|ConvertFrom-Json
    $contract=Test-ECKestrelDirectDefinition -Definition $definition -ControlDefinition $control
    if(-not $contract.Passed){throw ('Direct Gemma pipeline contract mismatch: '+(@($contract.Errors)-join ', '))}
    $inputPath=Join-Path $script:ECWorkspace ([string]$definition.DefaultInputFile)
    $factsPath=Join-Path $script:ECWorkspace ([string]$definition.ReferenceFiles.kestrel_audit_facts)
    $planPath=Join-Path $script:ECWorkspace ([string]$definition.CalculationPlanPath)
    foreach($required in @($inputPath,$factsPath,$planPath)){
        if(-not(Test-Path -LiteralPath $required -PathType Leaf)){throw ('Required original Kestrel input/facts/calculation-plan file is missing: '+$required)}
    }
    $null=Get-Content -LiteralPath $planPath -Raw -Encoding UTF8|ConvertFrom-Json
    return [pscustomobject]@{
        Definition=$definition;DefinitionPath=$definitionPath;DefinitionSHA256=(Get-ECSha256 -Path $definitionPath)
        InputPath=$inputPath;InputSHA256=(Get-ECSha256 -Path $inputPath)
        FactsPath=$factsPath;FactsSHA256=(Get-ECSha256 -Path $factsPath)
        CalculationPlanPath=$planPath;CalculationPlanSHA256=(Get-ECSha256 -Path $planPath)
        ContextTokens=4096;RequestedMaxTokens=1500;MinimumOutputTokens=800;SafetyMarginTokens=256
    }
}
function Release-ECKestrelDirectGemma {
    param([Parameter(Mandatory=$true)][string]$Rationale)
    if([string]::IsNullOrWhiteSpace($Rationale)){throw 'A written human release rationale is required.'}
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.ComponentId -eq 'KESTREL-DIRECT-GEMMA-001' -and $_.Phase -eq 'KESTREL_DIRECT_GEMMA'})
    if($jobs.Count -ne 1){throw 'Expected exactly one held direct Gemma Kestrel job.'}
    $job=$jobs[0]
    $generationCount=[int](Get-ECProperty -Object $job -Name 'GenerationCount' -Default 0)
    $mayHaveStarted=[bool](Get-ECProperty -Object $job -Name 'GenerationMayHaveStarted' -Default $false)
    if([string]$job.Status -notin @('HeldForReview','HeldNoSafeContext') -or $generationCount -gt 0 -or $mayHaveStarted){throw 'The comparator is one-shot and cannot be re-released after generation may have started.'}
    try{$ready=Get-ECKestrelDirectReadiness}catch{
        $job.Status='HeldForReview';$job.HoldReason='Required Kestrel source/facts/calculation-plan readiness remains blocked: '+$_.Exception.Message
        Save-ECCampaignState -State $state
        throw
    }
    $job.PipelineDefinitionSHA256=$ready.DefinitionSHA256;$job.SourceSHA256=$ready.InputSHA256
    $job.FactsSHA256=$ready.FactsSHA256;$job.CalculationPlanSHA256=$ready.CalculationPlanSHA256
    $job.ContextTokens=4096;$job.RequestedMaxTokens=1500;$job.MinimumOutputTokens=800;$job.SafetyMarginTokens=256
    $job.ReleaseRationale=$Rationale;$job.ReleasedAt=(Get-Date).ToString('o')
    $job.Status='Queued';$job.HoldReason='One direct Gemma run explicitly released. Strict 4096/1500/800/256 tokenizer gate; no auto-fallback or repeat.'
    Save-ECCampaignState -State $state
}
function Invoke-ECKestrelDirectGemma {
    Assert-ECNoQwenRuntime
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.ComponentId -eq 'KESTREL-DIRECT-GEMMA-001' -and $_.Phase -eq 'KESTREL_DIRECT_GEMMA'})
    if($jobs.Count -ne 1){throw 'Expected exactly one direct Gemma Kestrel job.'}
    $job=$jobs[0]
    if([string]$job.Status -ne 'Queued' -or [int](Get-ECProperty -Object $job -Name 'GenerationCount' -Default 0) -gt 0 -or [bool](Get-ECProperty -Object $job -Name 'GenerationMayHaveStarted' -Default $false)){throw 'Direct Gemma comparator is not released or has consumed its single permitted generation.'}
    $ready=Get-ECKestrelDirectReadiness
    foreach($check in @(
        [pscustomobject]@{Recorded=[string]$job.PipelineDefinitionSHA256;Current=[string]$ready.DefinitionSHA256;Name='pipeline definition'},
        [pscustomobject]@{Recorded=[string]$job.SourceSHA256;Current=[string]$ready.InputSHA256;Name='original source'},
        [pscustomobject]@{Recorded=[string]$job.FactsSHA256;Current=[string]$ready.FactsSHA256;Name='authoritative facts'},
        [pscustomobject]@{Recorded=[string]$job.CalculationPlanSHA256;Current=[string]$ready.CalculationPlanSHA256;Name='calculation plan'}
    )){
        if($check.Recorded -ne $check.Current){throw ('Kestrel '+$check.Name+' changed after release; no generation dispatched.')}
    }
    $runnerPath=Join-Path $script:ECWorkspace 'Launcher\Modules\PipelineRunner\run.ps1'
    if(-not(Test-Path -LiteralPath $runnerPath -PathType Leaf)){throw 'PipelineRunner module is missing.'}
    $ceiling=$null
    if(Test-Path -LiteralPath $script:ECCeilingPath -PathType Leaf){
        $ceiling=Start-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace -MaximumPerformancePercent ([int]$script:ECManifest.ExecutionPolicy.ProcessorMaximumPerformanceCeilingPercent)
    }
    $job.Status='Running';$job.Attempts=[int]$job.Attempts+1;$job.StartedAt=(Get-Date).ToString('o');Save-ECCampaignState -State $state
    try{
        $returned=@(& $runnerPath -WorkspaceRoot $script:ECWorkspace -ModuleRoot (Split-Path -Parent $runnerPath) -RunPipelineId ([string]$ready.Definition.Id) -RunBenchmarkCampaignId ([string]$script:ECManifest.KestrelDirectComparator.CampaignId) -RunBenchmarkConditionRole 'DirectGemma' -RunBenchmarkCampaignJobId ([string]$job.JobId) -RunBenchmarkReplicationIndex 1 -RunNonInteractiveBenchmark)
        $summary=@($returned|Where-Object {$null -ne $_ -and $null -ne $_.PSObject.Properties['RunJsonPath']}|Select-Object -Last 1)
        if($summary.Count -ne 1 -or -not(Test-Path -LiteralPath ([string]$summary[0].RunJsonPath) -PathType Leaf)){throw 'PipelineRunner returned no durable run archive.'}
        $runPath=[string]$summary[0].RunJsonPath
        $record=Get-Content -LiteralPath $runPath -Raw -Encoding UTF8|ConvertFrom-Json
        $stage=@($record.Stages|Where-Object {$_.Id -eq [string]$ready.Definition.FinalOutputStageId})|Select-Object -First 1
        if($null -eq $stage){throw 'Run archive does not contain its final Gemma stage.'}
        $valid=(
            [string]$record.Status -eq 'Completed' -and
            [string]$record.FinalOutputStageId -eq [string]$ready.Definition.FinalOutputStageId -and
            [string]$record.OutputValidationStatus -eq 'PASS' -and
            [string]$stage.Status -eq 'Completed' -and
            [string]$stage.FinishReason -eq 'stop' -and
            [int]$stage.RequestedMaxTokens -eq 1500 -and
            [int]$stage.AppliedMaxTokens -eq 1500 -and
            [int]$stage.ContextLimitTokens -eq 4096 -and
            [int]$stage.SafetyMarginTokens -eq 256 -and
            [int]$stage.MinimumOutputTokens -eq 800
        )
        $job.RunId=[string]$record.RunId;$job.EvidencePath=$runPath;$job.CompletedAt=(Get-Date).ToString('o')
        $job.PromptTokens=$stage.PromptTokens;$job.AppliedMaxTokens=$stage.AppliedMaxTokens
        $job.FinishReason=[string]$stage.FinishReason;$job.OutputValidationStatus=[string]$record.OutputValidationStatus
        $job.GenerationCount=1;$job.GenerationMayHaveStarted=$true
        $job.Status=if($valid){'Completed'}else{'CompletedWithWarnings'}
        if(-not $valid){$job.LastError='Run archived but strict context/output/finish/validation checks did not all pass. No repeat is authorized.'}
        $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{
            Attempt=$job.Attempts;RunId=$job.RunId;EvidencePath=$job.EvidencePath;Status=$job.Status
            PromptTokens=$job.PromptTokens;RequestedMaxTokens=$stage.RequestedMaxTokens;AppliedMaxTokens=$job.AppliedMaxTokens
            ContextTokens=$stage.ContextLimitTokens;SafetyMarginTokens=$stage.SafetyMarginTokens
            MinimumOutputTokens=$stage.MinimumOutputTokens;FinishReason=$job.FinishReason
            OutputValidationStatus=$job.OutputValidationStatus;CompletedAt=$job.CompletedAt;Error=$job.LastError
        })
        Save-ECCampaignState -State $state
    }catch{
        $message=$_.Exception.Message;$job.LastError=$message;$job.CompletedAt=(Get-Date).ToString('o')
        if($message -match '(?i)Strict benchmark budget rejected before dispatch|AppliedContextMismatch|No generation request was sent|Context preflight refused stage'){
            $job.Status='HeldNoSafeContext';$job.GenerationMayHaveStarted=$false
        }else{
            $job.Status='HeldForRepair';$job.GenerationMayHaveStarted=$true
        }
        if($job.GenerationMayHaveStarted){$job.GenerationCount=1}
        $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;Status=$job.Status;Error=$message;CompletedAt=$job.CompletedAt;GenerationMayHaveStarted=$job.GenerationMayHaveStarted})
        Save-ECCampaignState -State $state
        throw
    }finally{
        if($null -ne $ceiling){
            $restore=Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace
            Write-Host ('Direct Gemma temporary processor ceiling restore: '+$restore.Status+' | '+$restore.Message) -ForegroundColor Green
        }
    }
}

function Invoke-ECQwenPilot36 {Invoke-ECQwenPhase -Phase 'QWEN_PILOT_Q36'}
function Invoke-ECQwenPilot4 {Invoke-ECQwenPhase -Phase 'QWEN_PILOT_Q4'}
function Invoke-ECQwenFull36 {Invoke-ECQwenPhase -Phase 'QWEN_FULL_Q36'}
function Invoke-ECQwenFull4 {Invoke-ECQwenPhase -Phase 'QWEN_FULL_Q4'}

function Get-ECQwenTemplateIdentity {
    param(
        [string]$RuntimeId,[string]$RuntimeSHA256,[string]$ModelSHA256,[string]$ApiModelId,
        $RuntimeBuildInfo,[string[]]$ServerArguments,$RuntimeEnvironment,
        [string]$RendererMode,[bool]$JinjaEnabled,[string]$ChatTemplateOverride,
        [int]$ContextTokens
    )
    $descriptor=[ordered]@{
        RuntimeId=$RuntimeId
        RuntimeSHA256=$RuntimeSHA256
        ModelSHA256=$ModelSHA256
        ApiModelId=$ApiModelId
        RuntimeBuildInfo=$RuntimeBuildInfo
        ServerArguments=@($ServerArguments)
        RuntimeEnvironment=$RuntimeEnvironment
        RendererMode=$RendererMode
        JinjaEnabled=$JinjaEnabled
        ChatTemplateOverride=$ChatTemplateOverride
        ContextTokens=$ContextTokens
        ThinkingMode='Enabled'
        ReasoningEffort='ServerDefault'
        PreserveThinking=$false
    }
    return (Get-ECHashText -Text (ConvertTo-ECJson -Object $descriptor))
}
function Get-ECQwenRenderContractFingerprint {
    param([string]$TemplateIdentitySHA256,[string]$PromptInputFingerprintSHA256)
    $contract=[ordered]@{
        TemplateIdentitySHA256=$TemplateIdentitySHA256
        PromptInputFingerprintSHA256=$PromptInputFingerprintSHA256
    }
    return (Get-ECHashText -Text (ConvertTo-ECJson -Object $contract))
}
function Test-ECQwenPilotReuseEligibility {
    param(
        $Record,[string]$ExpectedModelId,[string]$ExpectedApiModelId,[string]$ExpectedModelSHA256,
        [string]$ExpectedRuntimeId,[string]$ExpectedRuntimeSHA256,[string]$ExpectedSceneSHA256,
        [string]$ExpectedPromptInputFingerprintSHA256,[string]$ExpectedTemplateIdentitySHA256,
        [string]$ExpectedRenderContractSHA256,[int]$ExpectedContextTokens,[int]$ExpectedMaxTokens,
        [string]$ExpectedPresetId,$ExpectedPresetParameters,$ExpectedSerializedPresetParameters,
        [string]$ExpectedRequestSHA256,[string]$ExpectedRunnerSHA256,[string]$ExpectedManifestSHA256,
        [string[]]$ExpectedRuntimeArguments,$ExpectedRuntimeEnvironment,
        [int]$ExpectedTemplateReserveTokens,[int]$ExpectedSafetyMarginTokens,
        [string]$ReviewStatus,$ReviewRecord
    )
    $errors=New-Object System.Collections.ArrayList
    $eq={param($actual,$expected) ([string]$actual -ceq [string]$expected)}
    if(-not (& $eq (Get-ECProperty -Object $Record -Name 'ModelId' -Default '') $ExpectedModelId)){[void]$errors.Add('ModelIdMismatch')}
    if(-not (& $eq (Get-ECProperty -Object $Record -Name 'ApiModelId' -Default '') $ExpectedApiModelId)){[void]$errors.Add('ApiModelIdMissingOrMismatch')}
    if(-not (& $eq (Get-ECProperty -Object $Record -Name 'ModelSHA256' -Default '') $ExpectedModelSHA256)){[void]$errors.Add('ModelSha256Mismatch')}
    if(-not (& $eq (Get-ECProperty -Object $Record -Name 'RuntimeId' -Default '') $ExpectedRuntimeId)){[void]$errors.Add('RuntimeIdMismatch')}
    if(-not (& $eq (Get-ECProperty -Object $Record -Name 'RuntimeSHA256' -Default '') $ExpectedRuntimeSHA256)){[void]$errors.Add('RuntimeSha256Mismatch')}
    if(-not (& $eq (Get-ECProperty -Object $Record -Name 'SceneSHA256' -Default '') $ExpectedSceneSHA256)){[void]$errors.Add('SceneSha256Mismatch')}
    if(-not (& $eq (Get-ECProperty -Object $Record -Name 'PromptInputFingerprintSHA256' -Default '') $ExpectedPromptInputFingerprintSHA256)){[void]$errors.Add('PromptInputFingerprintMismatch')}
    if(-not (& $eq (Get-ECProperty -Object $Record -Name 'TemplateIdentitySHA256' -Default '') $ExpectedTemplateIdentitySHA256)){[void]$errors.Add('TemplateIdentityMismatch')}
    if(-not (& $eq (Get-ECProperty -Object $Record -Name 'RenderContractSHA256' -Default '') $ExpectedRenderContractSHA256)){[void]$errors.Add('RenderContractMismatch')}
    if([string](Get-ECProperty -Object $Record -Name 'TemplateDeterminismStatus' -Default '') -cne 'VERIFIED_DEFAULT_GGUF_TEMPLATE'){[void]$errors.Add('TemplateDeterminismUnverified')}
    if((Get-ECProperty -Object $Record -Name 'RenderedPromptHashAvailable' -Default $true) -ne $false -or $null -ne (Get-ECProperty -Object $Record -Name 'RenderedPromptSHA256' -Default $null)){[void]$errors.Add('RenderedPromptHashClaimInvalid')}
    $buildInfo=Get-ECProperty -Object $Record -Name 'RuntimeBuildInfo' -Default $null
    $buildInfoHash=[string](Get-ECProperty -Object $Record -Name 'RuntimeBuildInfoSHA256' -Default '')
    if($null -eq $buildInfo -or $buildInfoHash -cne (Get-ECHashText -Text (ConvertTo-ECJson -Object $buildInfo))){[void]$errors.Add('RuntimeBuildInfoMissingOrHashMismatch')}
    $runtimeArgs=@(Get-ECProperty -Object $Record -Name 'RuntimeArguments' -Default @())
    $runtimeEnvironment=Get-ECProperty -Object $Record -Name 'RuntimeEnvironment' -Default $null
    if((ConvertTo-ECJson -Object $runtimeArgs) -cne (ConvertTo-ECJson -Object @($ExpectedRuntimeArguments))){[void]$errors.Add('RuntimeLaunchArgumentsMismatch')}
    if((ConvertTo-ECJson -Object $runtimeEnvironment) -cne (ConvertTo-ECJson -Object $ExpectedRuntimeEnvironment)){[void]$errors.Add('RuntimeEnvironmentMismatch')}
    $determinism=Test-ECQwenTemplateDeterminism -RuntimeId $ExpectedRuntimeId -RuntimeSHA256 $ExpectedRuntimeSHA256 -ModelSHA256 $ExpectedModelSHA256 -ApiModelId $ExpectedApiModelId -RuntimeBuildInfo $buildInfo -ServerArguments $runtimeArgs -RuntimeEnvironment $runtimeEnvironment -RendererMode ([string](Get-ECProperty -Object $Record -Name 'RendererMode' -Default '')) -JinjaEnabled ([bool](Get-ECProperty -Object $Record -Name 'JinjaEnabled' -Default $true)) -ChatTemplateOverride ([string](Get-ECProperty -Object $Record -Name 'ChatTemplateOverride' -Default ''))
    if(-not $determinism.Passed){[void]$errors.Add('RuntimeTemplateDeterminismCheckFailed')}
    $recomputedTemplate=Get-ECQwenTemplateIdentity -RuntimeId $ExpectedRuntimeId -RuntimeSHA256 $ExpectedRuntimeSHA256 -ModelSHA256 $ExpectedModelSHA256 -ApiModelId $ExpectedApiModelId -RuntimeBuildInfo $buildInfo -ServerArguments $runtimeArgs -RuntimeEnvironment $runtimeEnvironment -RendererMode ([string](Get-ECProperty -Object $Record -Name 'RendererMode' -Default '')) -JinjaEnabled ([bool](Get-ECProperty -Object $Record -Name 'JinjaEnabled' -Default $true)) -ChatTemplateOverride ([string](Get-ECProperty -Object $Record -Name 'ChatTemplateOverride' -Default '')) -ContextTokens $ExpectedContextTokens
    if($recomputedTemplate -cne $ExpectedTemplateIdentitySHA256){[void]$errors.Add('TemplateIdentityRecomputationMismatch')}
    if([int](Get-ECProperty -Object $Record -Name 'ContextTokens' -Default 0) -ne $ExpectedContextTokens){[void]$errors.Add('ContextTierMismatch')}
    if([int](Get-ECProperty -Object $Record -Name 'RequestedMaxTokens' -Default 0) -ne $ExpectedMaxTokens){[void]$errors.Add('OutputBudgetMismatch')}
    if([int](Get-ECProperty -Object $Record -Name 'TemplateReserveTokens' -Default -1) -ne $ExpectedTemplateReserveTokens){[void]$errors.Add('TemplateReserveMismatch')}
    if([int](Get-ECProperty -Object $Record -Name 'SafetyMarginTokens' -Default -1) -ne $ExpectedSafetyMarginTokens){[void]$errors.Add('SafetyMarginMismatch')}
    if([int](Get-ECProperty -Object $Record -Name 'PreflightInputTokens' -Default 0) -lt 1){[void]$errors.Add('PreflightInputTokensMissing')}
    if([string](Get-ECProperty -Object $Record -Name 'PreflightCountRoute' -Default '') -cne '/v1/messages/count_tokens'){[void]$errors.Add('PreflightCountRouteMismatch')}
    if([int](Get-ECProperty -Object $Record -Name 'ActualPromptTokens' -Default -1) -ne [int](Get-ECProperty -Object $Record -Name 'PreflightInputTokens' -Default 0)){[void]$errors.Add('PromptCountParityMismatch')}
    if((Get-ECProperty -Object $Record -Name 'PromptCountParityPassed' -Default $false) -ne $true){[void]$errors.Add('PromptCountParityNotPassed')}
    if((Get-ECProperty -Object $Record -Name 'ContextFitConfirmed' -Default $false) -ne $true){[void]$errors.Add('ContextFitNotConfirmed')}
    if([string](Get-ECProperty -Object $Record -Name 'PresetId' -Default '') -cne $ExpectedPresetId){[void]$errors.Add('PresetIdMismatch')}
    if((ConvertTo-ECJson -Object (Get-ECProperty -Object $Record -Name 'RequestedPresetParameters' -Default $null)) -cne (ConvertTo-ECJson -Object $ExpectedPresetParameters)){[void]$errors.Add('RequestedPresetParametersMismatch')}
    if((ConvertTo-ECJson -Object (Get-ECProperty -Object $Record -Name 'SerializedRequestParameters' -Default $null)) -cne (ConvertTo-ECJson -Object $ExpectedSerializedPresetParameters)){[void]$errors.Add('SerializedRequestParametersMismatch')}
    if([string](Get-ECProperty -Object $Record -Name 'RequestContractSHA256' -Default '') -cne $ExpectedRequestSHA256){[void]$errors.Add('RequestContractMismatch')}
    if([string](Get-ECProperty -Object $Record -Name 'RunnerSHA256' -Default '') -cne $ExpectedRunnerSHA256){[void]$errors.Add('RunnerIdentityMismatch')}
    if([string](Get-ECProperty -Object $Record -Name 'ManifestSHA256' -Default '') -cne $ExpectedManifestSHA256){[void]$errors.Add('ManifestIdentityMismatch')}
    if([string](Get-ECProperty -Object $Record -Name 'FinishReason' -Default '') -cne 'stop'){[void]$errors.Add('FinishReasonNotStop')}
    if([string]::IsNullOrWhiteSpace([string](Get-ECProperty -Object $Record -Name 'VisibleOutput' -Default ''))){[void]$errors.Add('VisibleOutputEmpty')}
    if([string](Get-ECProperty -Object $Record -Name 'Status' -Default '') -cne 'Completed'){[void]$errors.Add('RunStatusNotCompleted')}
    if(@(Get-ECProperty -Object $Record -Name 'Warnings' -Default @()).Count -ne 0){[void]$errors.Add('RunHasWarnings')}
    if($ReviewStatus -cne 'APPROVE'){[void]$errors.Add('HumanReviewNotApproved')}
    if($null -eq $ReviewRecord -or [string](Get-ECProperty -Object $ReviewRecord -Name 'RunId' -Default '') -cne [string](Get-ECProperty -Object $Record -Name 'RunId' -Default '') -or [string](Get-ECProperty -Object $ReviewRecord -Name 'Decision' -Default '') -cne 'APPROVE'){[void]$errors.Add('ReviewEvidenceMissingOrMismatched')}
    return [pscustomobject]@{Eligible=($errors.Count -eq 0);Reasons=@($errors.ToArray())}
}
function Get-ECQwenOrderedPilotJobs {
    param($Jobs,$Model,$PilotDefinition)
    $ordered=New-Object System.Collections.ArrayList
    foreach($sceneId in @($PilotDefinition.BaselineScenes)){
        $presetId=[string]$Model.BaselinePreset.Id
        $job=@($Jobs|Where-Object {$_.SceneId -eq $sceneId -and $_.PresetId -eq $presetId -and $_.LaneType -eq 'PilotBaseline'})|Select-Object -First 1
        if($null -ne $job){[void]$ordered.Add($job)}
    }
    foreach($probe in @($PilotDefinition.CompoundProbes|Sort-Object PresetIndex)){
        $preset=@($Model.CompoundPresets|Where-Object {$_.ProbeScene -eq $probe.SceneId}|Select-Object -First 10)
        $condition=$null
        if([int]$probe.PresetIndex -ge 0 -and [int]$probe.PresetIndex -lt @($Model.CompoundPresets).Count){$condition=$Model.CompoundPresets[[int]$probe.PresetIndex]}
        if($null -eq $condition){throw ('Pilot compound preset index is invalid: '+$probe.PresetIndex)}
        $job=@($Jobs|Where-Object {$_.SceneId -eq $probe.SceneId -and $_.PresetId -eq [string]$condition.Id -and $_.LaneType -eq 'PilotCompoundProbe'})|Select-Object -First 1
        if($null -ne $job){[void]$ordered.Add($job)}
    }
    if($ordered.Count -ne [int]$PilotDefinition.RequestsPerModel){throw ('Qwen pilot manifest does not resolve to exactly '+$PilotDefinition.RequestsPerModel+' ordered jobs. Found '+$ordered.Count+'.')}
    return $ordered.ToArray()
}

function Get-ECQwenTokenCount {
    param($Runtime,$Scene)
    if([string]$Runtime.Kind -eq 'Qwen36'){
        $countRequest=New-ECQwenMessagesCountRequest -ApiModelId ([string]$Runtime.ApiModelId) -Scene $Scene
        try{
            $response=Invoke-RestMethod -Uri ($Runtime.Api+'/v1/messages/count_tokens') -Method Post -ContentType 'application/json' -Body $countRequest.RequestJson -TimeoutSec 60
        }catch{
            throw ('ScenePreflightFailure: RustingStrata /v1/messages/count_tokens failed: '+$_.Exception.Message)
        }
        $tokens=Get-ECProperty -Object $response -Name 'input_tokens' -Default $null
        if($tokens -isnot [int] -and $tokens -isnot [long]){
            throw 'ScenePreflightFailure: RustingStrata /v1/messages/count_tokens omitted a valid integer input_tokens value.'
        }
        if([int]$tokens -lt 1){throw 'ScenePreflightFailure: RustingStrata /v1/messages/count_tokens returned zero input_tokens.'}
        return [pscustomobject]@{
            Tokens=[int]$tokens
            Route='/v1/messages/count_tokens'
            Request=$countRequest.Body
            RequestJSON=$countRequest.RequestJson
            Response=$response
            CountedAt=(Get-Date).ToString('o')
            PromptInputFingerprintSHA256=$countRequest.PromptInputFingerprintSHA256
        }
    }
    $body=@{content=([string]$Scene.SystemPrompt+[Environment]::NewLine+[Environment]::NewLine+[string]$Scene.UserPrompt);add_special=$true;with_pieces=$false}
    $r=Invoke-RestMethod -Uri ($Runtime.Api+'/tokenize') -Method Post -ContentType 'application/json' -Body ($body|ConvertTo-Json -Depth 10) -TimeoutSec 60
    $tokens=Get-ECProperty -Object $r -Name 'tokens' -Default $null
    if($null -eq $tokens){throw 'RustingStrata /tokenize omitted its tokens field.'}
    if($tokens -is [int] -or $tokens -is [long]){$count=[int]$tokens}else{$count=@($tokens).Count}
    if($count -lt 1){throw 'RustingStrata /tokenize returned no tokens.'}
    return [pscustomobject]@{Tokens=$count;Route='/tokenize';Request=$body;RequestJSON=(ConvertTo-ECJson -Object $body);Response=$r;CountedAt=(Get-Date).ToString('o')}
}
function Get-ECQwenSceneContextPlan {
    param($Runtime,$Scene)
    $countResult=Get-ECQwenTokenCount -Runtime $Runtime -Scene $Scene
    $plan=New-ECQwenSceneContextPlan -ModelId ([string]$Runtime.ModelId) -SceneId ([string]$Scene.BenchmarkId) -PromptTokens ([int]$countResult.Tokens) -MaxTokens ([int]$Scene.MaxTokens) -TemplateReserveTokens ([int]$script:ECManifest.ContextPlanner.PromptTemplateReserveTokens) -SafetyMarginTokens ([int]$script:ECManifest.ContextPlanner.SafetyMarginTokens) -SupportedContextTiers @($Runtime.SupportedContextTiers)
    $plan|Add-Member -NotePropertyName PreflightCountRoute -NotePropertyValue ([string]$countResult.Route)
    $plan|Add-Member -NotePropertyName PreflightRequest -NotePropertyValue $countResult.Request
    $plan|Add-Member -NotePropertyName PreflightRequestJSON -NotePropertyValue $countResult.RequestJSON
    $plan|Add-Member -NotePropertyName PreflightResponse -NotePropertyValue $countResult.Response
    $plan|Add-Member -NotePropertyName PreflightMeasuredAt -NotePropertyValue $countResult.CountedAt
    if([string]$Runtime.Kind -eq 'Qwen36'){
        $promptFingerprint=[string]$countResult.PromptInputFingerprintSHA256
        $renderContract=Get-ECQwenRenderContractFingerprint -TemplateIdentitySHA256 ([string]$Runtime.TemplateIdentitySHA256) -PromptInputFingerprintSHA256 $promptFingerprint
        $plan|Add-Member -NotePropertyName PromptInputFingerprintSHA256 -NotePropertyValue $promptFingerprint
        $plan|Add-Member -NotePropertyName TemplateIdentitySHA256 -NotePropertyValue ([string]$Runtime.TemplateIdentitySHA256)
        $plan|Add-Member -NotePropertyName RenderContractSHA256 -NotePropertyValue $renderContract
        $plan|Add-Member -NotePropertyName TemplateDeterminismStatus -NotePropertyValue ([string]$Runtime.TemplateDeterminismStatus)
        $plan|Add-Member -NotePropertyName RenderedPromptSHA256 -NotePropertyValue $null
        $plan|Add-Member -NotePropertyName RenderedPromptHashAvailable -NotePropertyValue $false
        $plan|Add-Member -NotePropertyName TemplateReserveInterpretation -NotePropertyValue 'Additional fixed campaign headroom after the runtime-reported rendered-prompt count.'
    }
    return $plan
}
function Invoke-ECQwenJob {
    param($Runtime,$Job,$SceneInfo)
    $scene=$SceneInfo.Scene
    $plan=Get-ECQwenSceneContextPlan -Runtime $Runtime -Scene $scene
    if([int]$plan.ContextTokens -ne [int]$Runtime.Context){
        $Runtime=Set-ECQwenRuntimeContext -Runtime $Runtime -ContextTokens ([int]$plan.ContextTokens)
        $plan=Get-ECQwenSceneContextPlan -Runtime $Runtime -Scene $scene
        if([int]$plan.ContextTokens -ne [int]$Runtime.Context){throw 'SharedRuntimeIdentityFailure: applied Qwen context differs from the post-restart per-scene plan.'}
    }else{
        $Runtime=Confirm-ECQwenRuntimeIdentityContext -Runtime $Runtime -ExpectedContextTokens ([int]$plan.ContextTokens)
    }
    $tokenCount=[int]$plan.TokenizerPromptTokens
    $reserve=[int]$plan.TemplateReserveTokens
    $safety=[int]$plan.SafetyMarginTokens
    $serializedPresetParameters=$Job.Parameters
    $requestBuild=$null
    if([string]$Runtime.Kind -eq 'Qwen36'){
        if([string]$plan.PreflightCountRoute -cne '/v1/messages/count_tokens'){
            throw 'ScenePreflightFailure: Qwen3.6 request is missing the exact RustingStrata messages count-token preflight.'
        }
        $requestBuild=New-ECQwenCompletionRequest -ApiModelId ([string]$Runtime.ApiModelId) -Scene $scene -PresetParameters $Job.Parameters
        $countBuild=[pscustomobject]@{Body=$plan.PreflightRequest}
        $messageParity=Test-ECQwenMessageParity -CountRequest $countBuild -CompletionRequest $requestBuild
        if(-not $messageParity.Passed){throw ('ScenePreflightFailure: count/generation normalized message contract mismatch: '+(@($messageParity.Errors)-join '; '))}
        $body=$requestBuild.Body
        $serializedPresetParameters=$requestBuild.SerializedParameters
        $requestJson=$requestBuild.RequestJson
    }else{
        $body=[ordered]@{
            model=[string]$Runtime.ApiModelId
            messages=@(@{role='system';content=[string]$scene.SystemPrompt},@{role='user';content=[string]$scene.UserPrompt})
            max_tokens=[int]$scene.MaxTokens
            stream=$false
        }
        foreach($p in $Job.Parameters.PSObject.Properties){$body[$p.Name]=$p.Value}
        $requestJson=ConvertTo-ECJson -Object $body
    }
    $start=Get-Date
    $response=Invoke-RestMethod -Uri ($Runtime.Api+'/v1/chat/completions') -Method Post -ContentType 'application/json' -Body $requestJson -TimeoutSec 3600
    $choice=@(Get-ECProperty -Object $response -Name 'choices' -Default @())|Select-Object -First 1
    if($null -eq $choice){throw 'Qwen completion returned no choice.'}
    $message=Get-ECProperty -Object $choice -Name 'message' -Default $null
    $visible=[string](Get-ECProperty -Object $message -Name 'content' -Default '')
    $trace=[string](Get-ECProperty -Object $message -Name 'reasoning_content' -Default '')
    $finish=[string](Get-ECProperty -Object $choice -Name 'finish_reason' -Default '')
    $usage=Get-ECProperty -Object $response -Name 'usage' -Default $null
    $actualPrompt=Get-ECProperty -Object $usage -Name 'prompt_tokens' -Default $null
    $completion=Get-ECProperty -Object $usage -Name 'completion_tokens' -Default $null
    $actualFit=$false
    $promptCountParityPassed=$false
    if([string]$Runtime.Kind -eq 'Qwen36'){
        if($null -ne $actualPrompt){
            $promptCountParityPassed=([int]$actualPrompt -eq $tokenCount)
            $actualFit=($promptCountParityPassed -and ([int]$actualPrompt+$reserve+[int]$scene.MaxTokens+$safety -le [int]$Runtime.Context))
        }
    }elseif($null -ne $actualPrompt){
        $actualFit=([int]$actualPrompt+[int]$scene.MaxTokens+$safety -le [int]$Runtime.Context)
    }
    $warnings=New-Object System.Collections.ArrayList
    if($finish -ne 'stop'){[void]$warnings.Add(('finish_reason is not stop: '+$finish))}
    if($null -eq $actualPrompt){[void]$warnings.Add('usage.prompt_tokens absent; preflight parity is unconfirmed.')}
    elseif([string]$Runtime.Kind -eq 'Qwen36' -and -not $promptCountParityPassed){[void]$warnings.Add(('PromptCountParityFailure: preflight input_tokens='+$tokenCount+'; generation usage.prompt_tokens='+[int]$actualPrompt))}
    elseif(-not $actualFit){[void]$warnings.Add('Actual rendered prompt plus unchanged output and configured reserves exceeds qualified context.')}
    if([string]::IsNullOrWhiteSpace($visible)){[void]$warnings.Add('Visible assistant content is empty.')}
    $status='Completed';if($warnings.Count -gt 0){$status='CompletedWithWarnings'}
    $generationSeconds=((Get-Date)-$start).TotalSeconds
    $pacingDecision=Get-LocalAIThermalPacingDecision -GenerationSeconds $generationSeconds -PromptTokens $(if($null -ne $actualPrompt){[int]$actualPrompt}else{[int]$tokenCount}) -CompletionTokens $(if($null -ne $completion){[int]$completion}else{0}) -ConsecutiveHeavyRuns $script:ECConsecutiveHeavyRuns -TelemetryStatus 'Unavailable_TimerFallback'
    if($pacingDecision.WorkloadClass -in @('Heavy','VeryHeavy')){$script:ECConsecutiveHeavyRuns++}else{$script:ECConsecutiveHeavyRuns=0}
    $pacingWait=Wait-LocalAIThermalPacing -Decision $pacingDecision -Label ($Job.ModelId+'/'+$Job.SceneId)
    $runId=(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
    $promptHash=Get-ECHashText -Text (([string]$scene.SystemPrompt)+[Environment]::NewLine+[string]$scene.UserPrompt)
    $requestSha=Get-ECHashText -Text $requestJson
    $preflightRoute=[string](Get-ECProperty -Object $plan -Name 'PreflightCountRoute' -Default '')
    $preflightRequest=Get-ECProperty -Object $plan -Name 'PreflightRequest' -Default $null
    $preflightRequestJson=[string](Get-ECProperty -Object $plan -Name 'PreflightRequestJSON' -Default '')
    $preflightResponse=Get-ECProperty -Object $plan -Name 'PreflightResponse' -Default $null
    $preflightMeasuredAt=[string](Get-ECProperty -Object $plan -Name 'PreflightMeasuredAt' -Default '')
    $templateIdentity=[string](Get-ECProperty -Object $plan -Name 'TemplateIdentitySHA256' -Default '')
    $runtimeBuildInfo=Get-ECProperty -Object $Runtime -Name 'RuntimeBuildInfo' -Default $null
    $runtimeBuildInfoSha=[string](Get-ECProperty -Object $Runtime -Name 'RuntimeBuildInfoSHA256' -Default '')
    $runtimeArguments=@(Get-ECProperty -Object $Runtime -Name 'RuntimeArguments' -Default @())
    $runtimeEnvironment=Get-ECProperty -Object $Runtime -Name 'RuntimeEnvironment' -Default $null
    $rendererMode=[string](Get-ECProperty -Object $Runtime -Name 'RendererMode' -Default '')
    $jinjaEnabled=Get-ECProperty -Object $Runtime -Name 'JinjaEnabled' -Default $null
    $chatTemplateOverride=[string](Get-ECProperty -Object $Runtime -Name 'ChatTemplateOverride' -Default '')
    $templateDeterminism=[string](Get-ECProperty -Object $plan -Name 'TemplateDeterminismStatus' -Default 'NotApplicable')
    $promptFingerprint=[string](Get-ECProperty -Object $plan -Name 'PromptInputFingerprintSHA256' -Default '')
    $renderContract=[string](Get-ECProperty -Object $plan -Name 'RenderContractSHA256' -Default '')
    $record=[pscustomobject]@{
        SchemaVersion=1;RunId=$runId;CampaignId=$script:ECManifest.CampaignId;ManifestSHA256=$script:ECManifestHash;Phase=$Job.Phase;LaneId=$Job.LaneId;LaneType=$Job.LaneType
        ModelId=$Job.ModelId;ModelSHA256=$Runtime.ModelSHA256;RuntimeId=$Runtime.RuntimeId;RuntimeSHA256=$Runtime.RuntimeSHA256;ApiModelId=$Runtime.ApiModelId
        SceneId=$Job.SceneId;ScenePath=$SceneInfo.Path;SceneSHA256=$SceneInfo.SHA256;PromptSHA256=$promptHash;SourcePromptSHA256=$promptHash
        PresetId=$Job.PresetId;PresetParameters=$Job.Parameters;RequestedPresetParameters=$Job.Parameters;SerializedRequestParameters=$serializedPresetParameters
        PresetApplicationStatus=$(if([string]$Runtime.Kind -eq 'Qwen36'){'DOCUMENTED_API_FIELDS_SERIALIZED'}else{'Request fields serialized; runtime effect not independently confirmed'})
        PresetRuntimeEffectStatus=$(if([string]$Runtime.Kind -eq 'Qwen36'){'NOT_ECHOED_BY_RUNTIME'}else{'NOT_INDEPENDENTLY_CONFIRMED'})
        Repetition=$Job.Repetition;ContextTokens=$Runtime.Context;ContextPlan=$plan
        TokenizerContentTokens=$tokenCount;PreflightInputTokens=$tokenCount;PreflightCountRoute=$preflightRoute;PreflightRequest=$preflightRequest;PreflightRequestJSON=$preflightRequestJson;PreflightResponse=$preflightResponse;PreflightMeasuredAt=$preflightMeasuredAt
        TemplateReserveTokens=$reserve;SafetyMarginTokens=$safety;RequiredContextTokens=$plan.RequiredTokens
        QualifiedContextTiers=@($plan.SupportedContextTiers);ApiContextTokens=$Runtime.ApiContextTokens;ApiIdentityVerifiedAt=$Runtime.ApiIdentityVerifiedAt
        ActualPromptTokens=$actualPrompt;PromptCountParityPassed=[bool]$promptCountParityPassed;RequestedMaxTokens=$scene.MaxTokens;CompletionTokens=$completion;ContextFitConfirmed=[bool]$actualFit
        Request=$body;RequestJSON=$requestJson;RequestSHA256=$requestSha;RequestContractSHA256=$requestSha;Response=$response
        TemplateIdentitySHA256=$templateIdentity
        RuntimeBuildInfo=$runtimeBuildInfo;RuntimeBuildInfoSHA256=$runtimeBuildInfoSha
        RuntimeArguments=$runtimeArguments;RuntimeEnvironment=$runtimeEnvironment
        RendererMode=$rendererMode;JinjaEnabled=$jinjaEnabled;ChatTemplateOverride=$chatTemplateOverride
        TemplateDeterminismStatus=$templateDeterminism
        PromptInputFingerprintSHA256=$promptFingerprint;RenderContractSHA256=$renderContract
        RenderedPromptSHA256=$null;RenderedPromptHashAvailable=$false
        VisibleOutput=$visible;ReasoningContent=$trace;ReasoningSource=$(if($trace){'API message reasoning_content field'}else{'NotPresent'})
        FinishReason=$finish;Status=$status;Warnings=@($warnings.ToArray());StartedAt=$start.ToString('o');CompletedAt=(Get-Date).ToString('o')
        DurationSeconds=[math]::Round($generationSeconds,2);ThermalPacing=$pacingDecision;PacingWait=$pacingWait;RunnerSHA256=$script:ECRunnerHash;HumanReview='Pending';CreatedAt=(Get-Date).ToString('o')
    }
    return (Save-ECRunRecord -Record $record)
}
function Invoke-ECQwenPhase {
    param([string]$Phase)
    $state=Get-ECState
    $queued=@($state.Jobs|Where-Object {$_.Phase -eq $Phase -and $_.Status -eq 'Queued'}|Sort-Object SceneId,PresetId,Repetition)
    if($Phase -eq 'QWEN_PILOT_Q36' -and $queued.Count -gt 0){
        $pilotModel=Get-ECQwenDefinition -ModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL'
        $queued=@(Get-ECQwenOrderedPilotJobs -Jobs $queued -Model $pilotModel -PilotDefinition $script:ECManifest.QwenPilot)
    }
    if($queued.Count -eq 0){Write-Host ('No queued Qwen jobs in '+$Phase+'.') -ForegroundColor Yellow;return}
    $models=@($queued|Select-Object -ExpandProperty ModelId -Unique)
    foreach($modelId in $models){
        $modelJobs=@($queued|Where-Object {$_.ModelId -eq $modelId})
        try{$runtime=Get-ECQwenRuntimeInfo -ModelId $modelId}catch{
            $failure=$_.Exception.Message
            $live=Get-ECState
            foreach($original in $modelJobs){
                $job=@($live.Jobs|Where-Object {$_.JobId -eq $original.JobId})|Select-Object -First 1
                if($null -ne $job -and $job.Status -eq 'Queued'){
                    $job.Status='HeldForRepair';$job.LastError=$failure
                    $job.HoldReason='Shared Qwen model/runtime gate failure before generation; this model lane is held.'
                    $job.CompletedAt=(Get-Date).ToString('o')
                    $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;Status='HeldForRepair';FailureScope='SharedRuntime';Error=$failure;CompletedAt=$job.CompletedAt;GenerationDispatched=$false})
                }
            }
            Save-ECCampaignState -State $live
            Write-Host ('Held all queued jobs for '+$modelId+'; Qwen runtime definition/gate failed before generation: '+$failure) -ForegroundColor Red
            continue
        }
        $ceiling=Start-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace -MaximumPerformancePercent ([int]$script:ECManifest.ExecutionPolicy.ProcessorMaximumPerformanceCeilingPercent)
        $previousRunId=''
        if(Test-Path -LiteralPath $runtime.StatePath -PathType Leaf){
            try{$previousRunId=[string](Get-Content -LiteralPath $runtime.StatePath -Raw -Encoding UTF8|ConvertFrom-Json).RunId}catch{}
        }
        try{
            try{
                Assert-ECNoKoboldRuntime
                $runtime=Start-ECQwenRuntime -Runtime $runtime -ContextTokens ([int]$runtime.Context)
            }catch{
                $startupFailure=$_.Exception.Message
                $live=Get-ECState
                foreach($original in $modelJobs){
                    $job=@($live.Jobs|Where-Object {$_.JobId -eq $original.JobId})|Select-Object -First 1
                    if($null -ne $job -and $job.Status -eq 'Queued'){
                        $job.Status='HeldForRepair';$job.LastError=$startupFailure
                        $job.HoldReason='Shared Qwen runtime startup/API identity/context verification failed; all jobs for this model are held.'
                        $job.CompletedAt=(Get-Date).ToString('o')
                        $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;Status='HeldForRepair';FailureScope='SharedRuntime';Error=$startupFailure;CompletedAt=$job.CompletedAt;GenerationDispatched=$false})
                    }
                }
                Save-ECCampaignState -State $live
                Write-Host ('Held all queued jobs for '+$modelId+' after runtime startup verification failed: '+$startupFailure) -ForegroundColor Red
                continue
            }
            foreach($original in $modelJobs){
                $live=Get-ECState
                $job=@($live.Jobs|Where-Object {$_.JobId -eq $original.JobId})|Select-Object -First 1
                if($null -eq $job -or $job.Status -ne 'Queued'){continue}
                $job.Status='Running';$job.Attempts=[int]$job.Attempts+1;$job.StartedAt=(Get-Date).ToString('o');Save-ECCampaignState -State $live
                try{
                    $sceneInfo=Get-ECScene -SceneId ([string]$job.SceneId)
                    $record=Invoke-ECQwenJob -Runtime $runtime -Job $job -SceneInfo $sceneInfo
                    $job.RunId=$record.RunId;$job.EvidencePath=$record.EvidencePath;$job.CompletedAt=$record.CompletedAt
                    if($record.Status -eq 'Completed'){$job.Status='Completed'}else{$job.Status='CompletedWithWarnings';$job.LastError=($record.Warnings -join '; ')}
                    $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;RunId=$job.RunId;Status=$job.Status;EvidencePath=$job.EvidencePath;CompletedAt=$job.CompletedAt;Error=$job.LastError})
                    Save-ECCampaignState -State $live
                    if($job.Status -eq 'CompletedWithWarnings'){
                        $warningScope='Scene'
                        if([string]$runtime.Kind -eq 'Qwen36' -and [bool]$record.PromptCountParityPassed){$warningScope='Job'}
                        $targets=Get-ECQwenHoldTargets -Jobs $live.Jobs -ModelId $modelId -SceneId ([string]$job.SceneId) -FailureScope $warningScope
                        foreach($sibling in $targets){$sibling.Status='HeldForRepair';$sibling.HoldReason=$(if($warningScope -eq 'Scene'){'Same-scene rendered-prompt preflight/parity failure; all four conditions for this scene are held.'}else{'This individual request completed with warnings; independent scene and preset lanes remain eligible.'})}
                        if($targets.Count -gt 0){Save-ECCampaignState -State $live}
                    }
                }catch{
                    $job.Status='HeldForRepair';$job.LastError=$_.Exception.Message;$job.CompletedAt=(Get-Date).ToString('o')
                    $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;Status='HeldForRepair';Error=$job.LastError;CompletedAt=$job.CompletedAt})
                    $failureScope='Scene'
                    if([string]$runtime.Kind -eq 'Qwen36'){$failureScope=Get-ECQwenFailureScope -Message $job.LastError}
                    $targets=Get-ECQwenHoldTargets -Jobs $live.Jobs -ModelId $modelId -SceneId ([string]$job.SceneId) -FailureScope $failureScope
                    foreach($dependent in $targets){
                        $dependent.Status='HeldForRepair'
                        if($failureScope -eq 'SharedRuntime'){$dependent.HoldReason='Shared Qwen runtime identity/context/ownership failure; all queued jobs for this model are held.'}
                        else{$dependent.HoldReason='Scene-local context/tokenizer/prompt/transport failure; unrelated scenes remain queued.'}
                    }
                    Save-ECCampaignState -State $live
                    Write-Host ('Held '+$job.LaneId+': '+$job.LastError) -ForegroundColor Red
                }
            }
        }finally{
            $newRunId=''
            $newPid=0
            if(Test-Path -LiteralPath $runtime.StatePath -PathType Leaf){
                try{$liveState=Get-Content -LiteralPath $runtime.StatePath -Raw -Encoding UTF8|ConvertFrom-Json;$newRunId=[string]$liveState.RunId;$newPid=[int]$liveState.ProcessId}catch{}
            }
            if($newPid -gt 0 -and $newRunId -ne $previousRunId){
                try{Stop-ECQwenRuntime -Runtime $runtime|Out-Null}catch{Write-Host ('CRITICAL: new Qwen run unload/stop cleanup not confirmed; owner state retained for recovery. '+$_.Exception.Message) -ForegroundColor Red}
            }
            try{$restore=Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace;Write-Host ('Processor ceiling restore: '+$restore.Status+' | '+$restore.Message) -ForegroundColor Green}
            catch{Write-Host ('CRITICAL: exact processor ceiling restore failed; recovery journal preserved: '+$_.Exception.Message) -ForegroundColor Red;throw}
        }
    }
}
function Release-ECQwenFullQueue {
    param([string]$ModelId,[string]$ReleaseUnit='')
    if($ModelId -like 'Qwen3.6*'){
        if([string]::IsNullOrWhiteSpace($ReleaseUnit)){
            $ReleaseUnit=Read-Host 'Release unit: BASELINE:BM-CHRON-001, BASELINE:BM-SYNTH-001, BASELINE:BM-WRITE-001, BASELINE:BM-SEMANTIC-001, PRESET-A, PRESET-B, or PRESET-C'
        }
        Release-ECQwen36PilotUnit -ReleaseUnit $ReleaseUnit
        return
    }
    $state=Get-ECState
    $model=Get-ECQwenDefinition -ModelId $ModelId
    $phase='QWEN_PILOT_Q4';if($ModelId -like 'Qwen3.6*'){$phase='QWEN_PILOT_Q36'}
    $pilot=@($state.Jobs|Where-Object {$_.Phase -eq $phase -and $_.Status -in @('Completed','CompletedWithWarnings')})
    if($pilot.Count -ne 7 -or @($pilot|Where-Object {$_.Status -ne 'Completed'}).Count -gt 0){throw 'All seven pilot jobs must complete without warnings before release.'}
    if(@($pilot|Where-Object {$_.ReviewStatus -ne 'APPROVE'}).Count -gt 0){throw 'Each of the seven pilot outputs must be individually reviewed and marked APPROVE in the review menu before full-queue release.'}
    $answer=Read-Host ('Review all seven pilot outputs for '+$ModelId+' and type APPROVE to create the 48-run matrix')
    if($answer -cne 'APPROVE'){Write-Host 'Full queue remains unreleased.' -ForegroundColor Yellow;return}
    if($null -eq $state.PilotReviews.PSObject.Properties[$ModelId]){$state.PilotReviews|Add-Member -NotePropertyName $ModelId -NotePropertyValue ([pscustomobject]@{Decision='APPROVE';ReviewedAt=(Get-Date).ToString('o');Reviewer='Local operator'})}
    else{$state.PilotReviews.$ModelId.Decision='APPROVE';$state.PilotReviews.$ModelId.ReviewedAt=(Get-Date).ToString('o')}
    $reuseCount=0
    foreach($scene in @($script:ECManifest.QwenScenes)){
        $pilotJob=@($pilot|Where-Object {$_.SceneId -eq $scene.BenchmarkId -and $_.LaneType -eq 'PilotBaseline'})|Select-Object -First 1
        $reuse=$null
        if($pilotJob -and (Test-Path -LiteralPath $pilotJob.EvidencePath -PathType Leaf)){
            $rec=Get-Content -LiteralPath $pilotJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
            $expectedRuntimeHash='';$expectedModelHash=''
            if($ModelId -like 'Qwen3.6*'){$gate=Get-Content -LiteralPath (Join-Path $script:ECWorkspace 'Launcher\State\Qwen36RustingStrata189Gate.json') -Raw -Encoding UTF8|ConvertFrom-Json;$expectedRuntimeHash=$gate.RuntimeSha256;$expectedModelHash=$gate.ModelSha256}
            else{$gate=Get-Content -LiteralPath (Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataGate.json') -Raw -Encoding UTF8|ConvertFrom-Json;$expectedRuntimeHash=$gate.Runtime.Sha256;$expectedModelHash=$gate.FirstShard.Sha256}
            $sceneNow=Get-ECScene -SceneId $scene.BenchmarkId
            $expectedPromptHash=Get-ECHashText -Text (([string]$sceneNow.Scene.SystemPrompt)+[Environment]::NewLine+[string]$sceneNow.Scene.UserPrompt)
            $expectedParameters=ConvertTo-ECJson -Object $model.BaselinePreset.Parameters
            $actualParameters=ConvertTo-ECJson -Object $rec.PresetParameters
            $exact=($rec.ModelId -eq $ModelId -and $rec.RuntimeSHA256 -eq $expectedRuntimeHash -and $rec.ModelSHA256 -eq $expectedModelHash -and $rec.SceneSHA256 -eq $sceneNow.SHA256 -and $rec.PromptSHA256 -eq $expectedPromptHash -and $rec.ContextTokens -eq 4096 -and $rec.RequestedMaxTokens -eq $scene.MaxTokens -and $rec.PresetId -eq $model.BaselinePreset.Id -and $actualParameters -eq $expectedParameters -and $rec.RunnerSHA256 -eq $script:ECRunnerHash -and $rec.FinishReason -eq 'stop' -and $rec.ContextFitConfirmed -eq $true -and -not [string]::IsNullOrWhiteSpace([string]$rec.ApiModelId) -and [string]$rec.Status -eq 'Completed')
            if($exact){$reuse=$rec}
        }
        $conditions=@([pscustomobject]@{Id=$model.BaselinePreset.Id;Parameters=$model.BaselinePreset.Parameters})+@($model.CompoundPresets)
        foreach($condition in $conditions){for($rep=1;$rep -le 3;$rep++){
            $job=New-ECJob -Phase $(if($ModelId -like 'Qwen3.6*'){'QWEN_FULL_Q36'}else{'QWEN_FULL_Q4'}) -ModelId $ModelId -SceneId $scene.BenchmarkId -PresetId $condition.Id -Parameters $condition.Parameters -Repetition $rep -LaneType 'FullMatrix'
            if($condition.Id -eq $model.BaselinePreset.Id -and $rep -eq 1 -and $null -ne $reuse){$job.Status='Completed';$job.RunId=$reuse.RunId;$job.EvidencePath=$reuse.EvidencePath;$job.ReuseFromPilotRunId=$reuse.RunId;$job.CompletedAt=(Get-Date).ToString('o');$job.HoldReason='Pilot baseline reused after exact model/runtime/scene/context/output/preset/runner checks.';$reuseCount++}
            $state.Jobs=@($state.Jobs)+@($job)
        }}
    }
    Save-ECCampaignState -State $state
    Write-Host ('Full Qwen matrix released. 48 cells; reused '+$reuseCount+' pilot baseline runs; additional generation count='+(48-$reuseCount)+'.') -ForegroundColor Green
}
function Invoke-ECLegacyCore {
    $state=Get-ECState
    $pending=@($state.Jobs|Where-Object {$_.Phase -eq 'LEGACY_CORE' -and $_.Status -eq 'Queued'})
    if($pending.Count -eq 0){Write-Host 'No queued legacy core jobs.' -ForegroundColor Yellow;return}
    Invoke-ECLegacyPhase -Phase 'LEGACY_CORE'
}
function Release-ECNemotronConditional {
    $state=Get-ECState
    $core=@($state.Jobs|Where-Object {$_.Phase -eq 'LEGACY_CORE' -and $_.ModelId -eq 'Nemotron-3-Nano-4B' -and $_.SceneId -eq 'BM-CHRON-001'})
    if($core.Count -ne 6 -or @($core|Where-Object {$_.Status -ne 'Completed' -or $_.ReviewStatus -ne 'APPROVE'}).Count -gt 0){throw 'All six Nemotron N1/N4 core outputs must complete and be individually reviewed APPROVE before conditional release.'}
    $n4=@($core|Where-Object {$_.PresetId -eq 'NEMO-N4-SPECB'})
    $n1=@($core|Where-Object {$_.PresetId -eq 'NEMO-N1-BASE'})
    if($n4.Count -ne 3 -or $n1.Count -ne 3){throw 'Expected three official N1 baseline and three N4 candidate core results.'}
    $jobs=@($state.Jobs|Where-Object {$_.Phase -eq 'NEMOTRON_CONDITIONAL' -and $_.Status -eq 'HeldForReview'})
    if($jobs.Count -ne 6){throw 'Conditional Nemotron batch not found or already released.'}
    $rationale=Read-Host 'Record why N4 is repeatably better than official N1 without a hard provenance/constraint failure'
    if([string]::IsNullOrWhiteSpace($rationale)){throw 'A human comparison rationale is required; conditional lane remains held.'}
    $answer=Read-Host 'Type RELEASE-NEMOTRON-CONDITIONAL to release six one-factor follow-ups'
    if($answer -cne 'RELEASE-NEMOTRON-CONDITIONAL'){return}
    foreach($job in $jobs){$job.Status='Queued';$job.HoldReason='Human-reviewed repeatable N4 advantage; rationale='+$rationale}
    if($null -eq $state.PSObject.Properties['ConditionalReleaseNotes']){$state|Add-Member -NotePropertyName ConditionalReleaseNotes -NotePropertyValue ([pscustomobject]@{})}
    $state.ConditionalReleaseNotes|Add-Member -NotePropertyName Nemotron -NotePropertyValue ([pscustomobject]@{Rationale=$rationale;ReleasedAt=(Get-Date).ToString('o');CoreRunIds=@($core|ForEach-Object {$_.RunId})}) -Force
    Save-ECCampaignState -State $state
}
function Release-ECWinnerCrossValidation {
    param([ValidateSet('Gemma-4-26B-A4B','Phi-4-mini-instruct')][string]$ModelId,[string]$WinnerPresetId)
    $model=Get-ECModelDefinition -ModelId $ModelId
    $allowed=@($model.PrimaryConditions|ForEach-Object {$_.Id})
    if($allowed -notcontains $WinnerPresetId){throw 'Selected winner is not one of the tested primary conditions.'}
    $stateBefore=Get-ECState
    $primary=@($stateBefore.Jobs|Where-Object {$_.ModelId -eq $ModelId -and $_.SceneId -eq $model.PrimaryScene})
    if($primary.Count -eq 0 -or @($primary|Where-Object {$_.Status -ne 'Completed' -or $_.ReviewStatus -ne 'APPROVE'}).Count -gt 0){throw 'Every primary-ladder output must complete and be individually reviewed APPROVE before selecting the winner.'}
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.ModelId -eq $ModelId -and $_.LaneType -eq 'WinnerCrossValidation' -and $_.Status -eq 'HeldForReview'})
    if($jobs.Count -ne 3){throw 'Expected exactly three held winner cross-validation requests.'}
    $winner=@($model.PrimaryConditions|Where-Object {$_.Id -eq $WinnerPresetId})|Select-Object -First 1
    foreach($job in $jobs){$job.PresetId=$WinnerPresetId;$job.Parameters=$winner.Parameters;$job.JobId=$job.Phase+'|'+$job.ModelId+'|'+$job.SceneId+'|'+$WinnerPresetId+'|R'+$job.Repetition;$job.Status='Queued';$job.HoldReason='Released after human winner selection: '+$WinnerPresetId}
    $state.WinnerSelections|Add-Member -NotePropertyName $ModelId -NotePropertyValue ([pscustomobject]@{WinnerPresetId=$WinnerPresetId;SelectedAt=(Get-Date).ToString('o')}) -Force
    Save-ECCampaignState -State $state
}
function Set-ECJobReview {
    param([string]$RunId,[ValidateSet('APPROVE','HOLD','REJECT')][string]$Decision,[string]$Comment='')
    $state=Get-ECState
    $job=@($state.Jobs|Where-Object {$_.RunId -eq $RunId})|Select-Object -First 1
    if($null -eq $job -or -not(Test-Path -LiteralPath $job.EvidencePath -PathType Leaf)){throw 'RunId/evidence file not found in campaign index.'}
    if([string]$job.Phase -eq 'BM_DISTILL_PACKET' -and $Decision -eq 'APPROVE'){
        $packet=Get-Content -LiteralPath $job.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
        if([string]$job.Status -ne 'Completed' -or $null -eq $packet.ComponentPacketValidation -or $packet.ComponentPacketValidation.Passed -ne $true){throw 'Packet approval requires completed generation and deterministic PASS.'}
        if([string]::IsNullOrWhiteSpace($Comment)){throw 'Human semantic-review comment is required for BM-DISTILL packet approval.'}
    }
    $reviewedAt=Get-Date
    $review=[pscustomobject]@{RunId=$RunId;Decision=$Decision;Comment=$Comment;ReviewedAt=$reviewedAt.ToString('o');Reviewer='Local operator'}
    $reviewPath=Join-Path $script:ECReviewRoot ($RunId+'.review.'+$reviewedAt.ToString('yyyyMMdd_HHmmss_fff')+'.json')
    Write-ECJson -Object $review -Path $reviewPath -NoOverwrite
    if($null -eq $job.PSObject.Properties['ReviewHistory']){$job|Add-Member -NotePropertyName ReviewHistory -NotePropertyValue @()}
    $job.ReviewHistory=@($job.ReviewHistory)+@($review)
    $job.ReviewStatus=$Decision;$job.ReviewPath=$reviewPath
    Save-ECCampaignState -State $state
}
function Resume-ECInterruptedJobs {
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.Status -eq 'Interrupted'})
    if($jobs.Count -eq 0){Write-Host 'No interrupted campaign jobs.' -ForegroundColor Yellow;return}
    $answer=Read-Host ('After checking the previous attempt/evidence, type RESUME to requeue '+$jobs.Count+' interrupted jobs')
    if($answer -cne 'RESUME'){return}
    foreach($job in $jobs){$job.Status='Queued';$job.HoldReason='Explicit RESUME after process interruption; previous attempt remains in AttemptHistory.'}
    Save-ECCampaignState -State $state
}
function Resume-ECHeldLane {
    param([string]$ModelId,[string]$SceneId)
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.ModelId -eq $ModelId -and $_.SceneId -eq $SceneId -and $_.Status -eq 'HeldForRepair'})
    if($jobs.Count -eq 0){Write-Host 'No held jobs found for that model/scene.' -ForegroundColor Yellow;return}
    $answer=Read-Host ('After repairing the cause and reviewing prior evidence, type RESUME to release '+$jobs.Count+' held jobs')
    if($answer -cne 'RESUME'){return}
    foreach($job in $jobs){$job.Status='Queued';$job.HoldReason='Manually resumed after repair; prior attempts remain in AttemptHistory.'}
    Save-ECCampaignState -State $state
}
function Invoke-ECQwen4TechnicalQualification {
    Assert-ECNoKoboldRuntime
    $ceiling=Start-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace -MaximumPerformancePercent ([int]$script:ECManifest.ExecutionPolicy.ProcessorMaximumPerformanceCeilingPercent)
    try{
        $model=Get-ECQwenDefinition -ModelId 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS'
        $life=Join-Path $script:ECQwenModuleRoot 'Qwen4RustingStrataLifecycle.ps1'
        if(-not(Test-Path -LiteralPath $life -PathType Leaf)){throw 'Qwen4 lifecycle adapter is missing.'}
        . $life
        $gatePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataGate.json'
        $statePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataServer.json'
        $null=Invoke-Qwen4TechnicalQualification -WorkspaceRoot $script:ECWorkspace -ModelDefinition $model -GatePath $gatePath -StatePath $statePath -RunRoot $script:ECRunRoot
        $state=Get-ECState
        foreach($job in @($state.Jobs|Where-Object {$_.Phase -eq 'QWEN_PILOT_Q4' -and $_.Status -eq 'HeldForRepair'})){$job.Status='Queued';$job.HoldReason='Technical Qwen4 exact-input/runtime/API/unload/stop qualification passed.'}
        Save-ECCampaignState -State $state
        Write-Host 'Qwen4 cleared for its seven-request semantic pilot only.' -ForegroundColor Green
    }finally{
        $restore=Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace
        Write-Host ('Qwen4 technical qualification processor ceiling restore: '+$restore.Status+' | '+$restore.Message) -ForegroundColor Green
    }
}
function Show-ECCampaignStatus {
    $state=Get-ECState
    Write-Host ''
    Write-Host 'INTEGRATED EXECUTION CAMPAIGN v0.5' -ForegroundColor Cyan
    Write-Host ('Manifest SHA-256: '+$script:ECManifestHash) -ForegroundColor DarkGray
    foreach($group in @($state.Jobs|Group-Object Phase)){
        $counts=@($group.Group|Group-Object Status|ForEach-Object {$_.Name+'='+$_.Count}) -join ', '
        Write-Host ($group.Name+': '+$counts)
    }
    Write-Host 'Qwen pilot reviews:'
    foreach($model in @($script:ECManifest.QwenModels)){
        $decision=Get-ECProperty -Object $state.PilotReviews -Name ([string]$model.ModelId) -Default $null
        $text='PENDING';if($null -ne $decision){$text=[string]$decision.Decision}
        Write-Host ('  '+$model.ModelId+': '+$text)
    }
    Write-Host ''
}
function Export-ECReviewPacket {
    $state=Get-ECState
    $records=@()
    foreach($job in @($state.Jobs|Where-Object {$_.EvidencePath -and (Test-Path -LiteralPath $_.EvidencePath -PathType Leaf)})){
        $run=Get-Content -LiteralPath $job.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
        $records+=@([pscustomobject]@{JobId=$job.JobId;RunId=$job.RunId;Phase=$job.Phase;ModelId=$job.ModelId;SceneId=$job.SceneId;PresetId=$job.PresetId;Repetition=$job.Repetition;Status=$job.Status;EvidencePath=$job.EvidencePath;VisibleOutput=$run.VisibleOutput;ReasoningContent=$run.ReasoningContent;Warnings=$run.Warnings})
    }
    $packet=[pscustomobject]@{CampaignId=$state.CampaignId;CreatedAt=(Get-Date).ToString('o');ManifestSHA256=$script:ECManifestHash;RunnerSHA256=$script:ECRunnerHash;PilotReviews=$state.PilotReviews;WinnerSelections=$state.WinnerSelections;ComponentReviews=(Get-ECProperty -Object $state -Name 'ComponentReviews' -Default $null);Runs=$records}
    $path=Join-Path $script:ECReviewRoot ('CampaignReview_'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.json')
    Write-ECJson -Object $packet -Path $path -NoOverwrite
    Write-Host ('Review packet created: '+$path) -ForegroundColor Green
    Start-Process -FilePath 'explorer.exe' -ArgumentList ('"'+$script:ECReviewRoot+'"')|Out-Null
}
function Get-ECRouteFixtureResult {
    param([ValidateSet('A','B')][string]$Scenario)
    $safety=512;$auditWindow=12288;$auditMaxOutput=768
    if($Scenario -eq 'A'){
        $inputTokens=11300;$requestedOutputTokens=640;$required=$inputTokens+$requestedOutputTokens+$safety
        $distillInput=11300;$distillMaxOutput=3072;$distillWindow=16384;$distillRequired=$distillInput+$distillMaxOutput+$safety
        $passed=($required -gt $auditWindow) -and ($distillRequired -le $distillWindow) -and ($requestedOutputTokens -le $auditMaxOutput)
        return [pscustomobject]@{Scenario='A';InputTokens=$inputTokens;RequestedOutputTokens=$requestedOutputTokens;SafetyMarginTokens=$safety;AuditContextWindow=$auditWindow;AuditRequiredTokens=$required;DirectAuditFits=$false;DistillerInputTokens=$distillInput;DistillerMaxOutputTokens=$distillMaxOutput;DistillerContextWindow=$distillWindow;DistillerRequiredTokens=$distillRequired;DistillerFits=($distillRequired -le $distillWindow);Route=@('DISTILL-4B','AUDIT-26B');Qualification='SyntheticOnly';Passed=[bool]$passed;Note='The distilled packet must be recounted before AUDIT-26B; no token count is assumed for its output.'}
    }
    $inputTokens=5500;$requestedOutputTokens=640;$required=$inputTokens+$requestedOutputTokens+$safety;$fits=$required -le $auditWindow
    return [pscustomobject]@{Scenario='B';InputTokens=$inputTokens;RequestedOutputTokens=$requestedOutputTokens;SafetyMarginTokens=$safety;AuditContextWindow=$auditWindow;AuditRequiredTokens=$required;DirectAuditFits=[bool]$fits;Route=@('AUDIT-26B');Qualification='SyntheticOnly';Passed=[bool]$fits;Note='Direct qualified auditor route; no distiller or writer is added.'}
}
function Invoke-ECRouteFixturePhase {
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.Phase -eq 'BM_ROUTE_FIXTURE' -and $_.Status -eq 'Queued'})
    if($jobs.Count -eq 0){Write-Host 'No queued BM-ROUTE-001 synthetic fixtures.' -ForegroundColor Yellow;return}
    $sceneInfo=Get-ECScene -SceneId 'BM-ROUTE-001'
    foreach($original in $jobs){
        $live=Get-ECState;$job=@($live.Jobs|Where-Object {$_.JobId -eq $original.JobId})|Select-Object -First 1
        if($null -eq $job -or $job.Status -ne 'Queued'){continue}
        $job.Status='Running';$job.Attempts=[int]$job.Attempts+1;$job.StartedAt=(Get-Date).ToString('o');Save-ECCampaignState -State $live
        try{
            $route=Get-ECRouteFixtureResult -Scenario ([string]$job.Parameters.Scenario)
            $runId=(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
            $record=[pscustomobject]@{SchemaVersion=1;RunId=$runId;CampaignId=$script:ECManifest.CampaignId;Phase=$job.Phase;ComponentId=$job.ComponentId;ExecutionKind='DeterministicFixture';GenerativeCalls=0;LaneId=$job.LaneId;LaneType=$job.LaneType;ModelId='DeterministicController';RuntimeId='None';SceneId=$job.SceneId;ScenePath=$sceneInfo.Path;SceneSHA256=$sceneInfo.SHA256;PresetId=$job.PresetId;Scenario=[string]$job.Parameters.Scenario;RouteEvidence=$route;SourceVersion=[string]$sceneInfo.Scene.SourceVersion;Status=$(if($route.Passed){'Completed'}else{'CompletedWithWarnings'});SyntheticOnly=$true;RoleQualificationChanged=$false;SemanticStatus='PENDING_HUMAN_REVIEW';StartedAt=$job.StartedAt;CompletedAt=(Get-Date).ToString('o');HumanReview='Pending';RunnerSHA256=$script:ECRunnerHash;CreatedAt=(Get-Date).ToString('o')}
            $saved=Save-ECRunRecord -Record $record
            $job.RunId=$saved.RunId;$job.EvidencePath=$saved.EvidencePath;$job.CompletedAt=$saved.CompletedAt;$job.Status=$saved.Status
            $job.LastError=$(if($saved.Status -eq 'Completed'){''}else{'Synthetic route fixture failed.'})
            $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;RunId=$job.RunId;Status=$job.Status;EvidencePath=$job.EvidencePath;CompletedAt=$job.CompletedAt;Error=$job.LastError})
            Save-ECCampaignState -State $live
        }catch{$job.Status='HeldForRepair';$job.LastError=$_.Exception.Message;$job.CompletedAt=(Get-Date).ToString('o');Save-ECCampaignState -State $live}
    }
}
function Invoke-ECComponentPilots {
    param([switch]$RunTrack,[switch]$RunRoute)
    if($RunTrack){Invoke-ECLegacyPhase -Phase 'BM_TRACK_PILOT'}
    if($RunRoute){Invoke-ECRouteFixturePhase}
}
function Release-ECComponentDistillCandidate {
    param([ValidateSet('Phi-4-mini-instruct','Nemotron-3-Nano-4B')][string]$ModelId,[Parameter(Mandatory=$true)][string]$Rationale)
    if([string]::IsNullOrWhiteSpace($Rationale)){throw 'A human selection rationale is required.'}
    $state=Get-ECState
    $trackAll=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-TRACK-001' -and $_.SceneId -eq 'BM-TRACK-001'})
    if($trackAll.Count -ne 2 -or @($trackAll|Where-Object {$_.Status -notin @('Completed','CompletedWithWarnings') -or $_.ReviewStatus -eq 'Pending'}).Count -gt 0){throw 'Both TRACK candidates must complete and receive individual review before helper selection.'}
    $track=@($trackAll|Where-Object {$_.ModelId -eq $ModelId -and $_.Status -eq 'Completed' -and $_.ReviewStatus -eq 'APPROVE'})
    if($track.Count -ne 1){throw 'Selected helper must pass BM-TRACK and receive APPROVE.'}
    $role=Get-ECModelDefinition -ModelId $ModelId
    $roleEvidence=@($state.Jobs|Where-Object {$_.Phase -eq 'LEGACY_CORE' -and $_.ModelId -eq $ModelId -and $_.SceneId -eq [string]$role.PrimaryScene -and $_.Status -eq 'Completed' -and $_.ReviewStatus -eq 'APPROVE' -and $_.EvidencePath -and (Test-Path -LiteralPath $_.EvidencePath -PathType Leaf)})
    if($roleEvidence.Count -lt 1){throw ('Human-approved v0.5 primary-scene role evidence is required before selecting '+$ModelId+' as the distiller.')}
    $packetJobs=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_PACKET'})
    if($packetJobs.Count -ne 2){throw 'Expected exactly two held candidate packet lanes.'}
    $selected=@($packetJobs|Where-Object {$_.ModelId -eq $ModelId -and $_.Status -eq 'HeldForReview'})
    if($selected.Count -ne 1){throw 'Selected distiller is missing, already released, or not independently held.'}
    foreach($job in $packetJobs){if($job.ModelId -eq $ModelId){$job.Status='Queued';$job.HoldReason='Selected after BM-TRACK-001 human approval: '+$Rationale}else{$job.HoldReason='Not selected for BM-DISTILL-001; remains held. '+$Rationale}}
    if($null -eq $state.PSObject.Properties['ComponentReviews']){$state|Add-Member -NotePropertyName ComponentReviews -NotePropertyValue ([pscustomobject]@{})}
    $state.ComponentReviews|Add-Member -NotePropertyName BM_DISTILL_HELPER -NotePropertyValue ([pscustomobject]@{ModelId=$ModelId;Rationale=$Rationale;SelectedAt=(Get-Date).ToString('o')}) -Force
    Save-ECCampaignState -State $state
}
function Release-ECComponentDistillContinuation {
    $state=Get-ECState
    $reviews=Get-ECProperty -Object $state -Name 'ComponentReviews' -Default $null
    $selection=Get-ECProperty -Object $reviews -Name 'BM_DISTILL_HELPER' -Default $null
    if($null -eq $selection){throw 'No human-selected BM-DISTILL helper exists.'}
    $modelId=[string]$selection.ModelId
    $packetJob=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_PACKET' -and $_.ModelId -eq $modelId})|Select-Object -First 1
    if($null -eq $packetJob -or $packetJob.Status -ne 'Completed' -or $packetJob.ReviewStatus -ne 'APPROVE'){throw 'Selected packet must complete and receive APPROVE after deterministic and semantic review.'}
    $packet=Get-Content -LiteralPath $packetJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
    if($null -eq $packet.ComponentPacketValidation -or $packet.ComponentPacketValidation.Passed -ne $true){throw 'Selected packet deterministic gate did not pass.'}
    $pair=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_GEMMA_COMPARE'})
    if($pair.Count -ne 2 -or @($pair|Where-Object {$_.Status -ne 'HeldForReview'}).Count -gt 0){throw 'Expected two held direct/assisted Gemma arms.'}
    foreach($job in $pair){
        $job.Status='Queued';$job.DistillerRunId=[string]$packetJob.RunId;$job.DistillerModelId=$modelId
        $job.DistillerEvidencePath=[string]$packetJob.EvidencePath;$job.PacketSHA256=[string]$packet.ComponentPacketSHA256
        $job.HoldReason='Released after deterministic packet PASS and human semantic approval.'
    }
    $reviews|Add-Member -NotePropertyName BM_DISTILL_CONTINUATION_RELEASE -NotePropertyValue ([pscustomobject]@{ModelId=$modelId;PacketRunId=$packetJob.RunId;ReleasedAt=(Get-Date).ToString('o');ReviewPath=$packetJob.ReviewPath}) -Force
    Save-ECCampaignState -State $state
}
function Test-ECDistillPairContextFit {
    Assert-ECNoQwenRuntime
    $state=Get-ECState
    $pair=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_GEMMA_COMPARE' -and $_.Status -eq 'Queued'})
    if($pair.Count -ne 2){throw 'Both paired Gemma arms must be queued together.'}
    $direct=@($pair|Where-Object {$_.PresetId -eq 'GEMMA-DISTILL-DIRECT'})|Select-Object -First 1
    $assisted=@($pair|Where-Object {$_.PresetId -eq 'GEMMA-DISTILL-ASSISTED'})|Select-Object -First 1
    if($null -eq $direct -or $null -eq $assisted){throw 'Direct/assisted Gemma pair is incomplete.'}
    try{
        $model=Get-ECModelDefinition -ModelId 'Gemma-4-26B-A4B'
        $binding=Get-ECModelBinding -Model $model
        if(-not(Start-OrSwitchModel -TargetModelFile ([string]$binding.ModelFile) -Quiet -ContextSizeOverride 3072)){throw 'Runtime Manager could not load Gemma at exact 3072 context.'}
        $active=Get-LocalAIActiveModelContext -WorkspaceRoot $script:ECWorkspace -BaseUrl $script:ECBaseUrl -Port ([int]([uri]$script:ECBaseUrl).Port)
        if(-not [string]::Equals([string]$active.ModelFile,[string]$binding.ModelFile,[StringComparison]::OrdinalIgnoreCase)){throw 'Active Gemma model identity mismatch.'}
        $live=Get-LocalAIKoboldContextLimit -BaseUrl $script:ECBaseUrl
        if([int]$live -ne 3072){throw ('AppliedContextMismatch: expected 3072, found '+$live)}
        $resolved=Get-LocalAIModelGenerationProfile -WorkspaceRoot $script:ECWorkspace -ModelContext $active
        foreach($job in @($direct,$assisted)){
            $sceneInfo=Get-ECDistillContinuationSceneInfo -Job $job
            $plan=Get-ECContextPlan -ModelId ([string]$job.ModelId) -ModelFile ([string]$binding.ModelFile) -Profile $resolved.Profile -SceneInfo $sceneInfo -RequiredContextTokens 3072
            if([int]$plan.ContextTokens -ne 3072 -or [int]$plan.MaxTokens -ne 700){throw 'Exact paired context/output contract is not 3072/700.'}
            $job.ContextTokens=[int]$plan.ContextTokens;$job.ContextPlanHash=[string]$plan.PlanSHA256;$job.PromptTokens=[int]$plan.PromptTokens
        }
        Save-ECCampaignState -State $state
        Write-Host ('Context preflight passed: direct='+$direct.PromptTokens+'; assisted='+$assisted.PromptTokens+'; exact context 3072; output 700.') -ForegroundColor Green
        return $true
    }catch{
        $reason=$_.Exception.Message;$status='HeldForRepair'
        if($reason -match '(?i)ContextFitFailure|NoSafeContext|AppliedContextMismatch'){$status='HeldNoSafeContext'}
        foreach($job in @($direct,$assisted)){$job.Status=$status;$job.HoldReason='Paired comparison not dispatched: '+$reason;$job.CompletedAt=(Get-Date).ToString('o')}
        Save-ECCampaignState -State $state
        Write-Host ('Both comparison arms held; no Gemma generation dispatched. '+$reason) -ForegroundColor Yellow
        return $false
    }
}
function Invoke-ECComponentDistillPacket {Invoke-ECLegacyPhase -Phase 'BM_DISTILL_PACKET'}
function Invoke-ECComponentDistillComparison {
    if(-not(Test-ECDistillPairContextFit)){return}
    Invoke-ECLegacyPhase -Phase 'BM_DISTILL_GEMMA_COMPARE'
    $state=Get-ECState
    $pair=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_GEMMA_COMPARE'})
    $directJob=@($pair|Where-Object {$_.PresetId -eq 'GEMMA-DISTILL-DIRECT'})|Select-Object -First 1
    $assistedJob=@($pair|Where-Object {$_.PresetId -eq 'GEMMA-DISTILL-ASSISTED'})|Select-Object -First 1
    if($null -eq $directJob -or $null -eq $assistedJob -or $directJob.Status -notin @('Completed','CompletedWithWarnings') -or $assistedJob.Status -notin @('Completed','CompletedWithWarnings')){Write-Host 'Paired comparison incomplete; no outcome record created.' -ForegroundColor Yellow;return}
    $helperJob=@($state.Jobs|Where-Object {$_.RunId -eq [string]$directJob.DistillerRunId})|Select-Object -First 1
    if($null -eq $helperJob){throw 'Selected helper job is missing from campaign state.'}
    $helper=Get-Content -LiteralPath $helperJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
    $direct=Get-Content -LiteralPath $directJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
    $assisted=Get-Content -LiteralPath $assistedJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
    $metrics=Get-ECDistillComponentEconomyMetrics -HelperRecord $helper -DirectRecord $direct -AssistedRecord $assisted -ContextTokens 3072 -SafetyMarginTokens ([int]$script:ECManifest.ContextPlanner.SafetyMarginTokens)
    $runId=(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
    $record=[pscustomobject]@{
        SchemaVersion=1;RunId=$runId;CampaignId=$script:ECManifest.CampaignId;Phase='BM_DISTILL_COMPONENT_ECONOMY_OUTCOME'
        ComponentId='BM-DISTILL-001';ExecutionKind='PairedComparison'
        HelperModelId=$helper.ModelId;HelperRunId=$helper.RunId;HelperEvidencePath=$helper.EvidencePath
        DirectModelId=$direct.ModelId;DirectRunId=$direct.RunId;DirectEvidencePath=$direct.EvidencePath
        AssistedModelId=$assisted.ModelId;AssistedRunId=$assisted.RunId;AssistedEvidencePath=$assisted.EvidencePath
        GemmaProfileId=$direct.ModelProfileId;GemmaProfileSHA256=$direct.ModelProfileSHA256
        RuntimeId=$direct.RuntimeId;RuntimeSHA256=$direct.RuntimeSHA256
        SceneId='BM-DISTILL-CONTINUATION-001';SceneSHA256=$direct.SceneSHA256;ContextTokens=3072;RequestedMaxTokens=700
        ComponentEconomy=$metrics;FinalQualityDisposition='PENDING_HUMAN_REVIEW';ContextReliefDisposition=$metrics.ContextReliefDisposition
        WorkloadReliefDisposition='PENDING_HUMAN_REVIEW';ReviewStatus='PENDING_HUMAN_REVIEW'
        HelperOutput=$helper.VisibleOutput;DirectFinalOutput=$direct.VisibleOutput;AssistedFinalOutput=$assisted.VisibleOutput
        DirectDeterministicValidation=$direct.DeterministicFinalValidation;AssistedDeterministicValidation=$assisted.DeterministicFinalValidation
        HumanReview='Pending';RunnerSHA256=$script:ECRunnerHash;CreatedAt=(Get-Date).ToString('o')
    }
    $saved=Save-ECRunRecord -Record $record
    $reviews=Get-ECProperty -Object $state -Name 'ComponentReviews' -Default $null
    if($null -eq $reviews){$state|Add-Member -NotePropertyName ComponentReviews -NotePropertyValue ([pscustomobject]@{});$reviews=$state.ComponentReviews}
    $reviews|Add-Member -NotePropertyName BM_DISTILL_COMPARISON -NotePropertyValue ([pscustomobject]@{RunId=$saved.RunId;EvidencePath=$saved.EvidencePath;CreatedAt=$saved.CreatedAt;ReviewStatus='PENDING_HUMAN_REVIEW'}) -Force
    Save-ECCampaignState -State $state
    Write-Host ('BM-DISTILL paired outcome record: '+$saved.EvidencePath) -ForegroundColor Green
}
function Set-ECDistillOutcomeReview {
    param([string]$ComparisonRunId,
        [ValidateSet('NON_INFERIOR','IMPROVED','REGRESSED','FAILED')][string]$FinalQualityDisposition,
        [ValidateSet('YES','NO')][string]$UncertaintyRetention,
        [ValidateSet('PASS','PARTIAL','FAIL')][string]$HelperWorkCorrectness,
        [ValidateSet('YES','NO')][string]$DownstreamReDerivationRequired,
        [ValidateSet('YES','NO')][string]$DownstreamHelperWorkRepeated,
        [ValidateSet('CONTEXT_RELIEF_WIN','NO_CONTEXT_RELIEF','NOT_MATERIAL','PENDING')][string]$ContextReliefDisposition,
        [ValidateSet('WORKLOAD_RELIEF_WIN','NO_WORKLOAD_RELIEF','PENDING')][string]$WorkloadReliefDisposition,
        [ValidateRange(0,7)][int]$HardObligationCoverage,
        [ValidateRange(0,12)][int]$SourceIdCoverage,
        [ValidateRange(0,100000)][int]$RepairVerificationPromptTokens,
        [ValidateRange(0,100000)][int]$RepairVerificationCompletionTokens,
        [string]$Rationale)
    if([string]::IsNullOrWhiteSpace($Rationale)){throw 'Human outcome-review rationale is required.'}
    $state=Get-ECState
    $reviews=Get-ECProperty -Object $state -Name 'ComponentReviews' -Default $null
    $reference=Get-ECProperty -Object $reviews -Name 'BM_DISTILL_COMPARISON' -Default $null
    if($null -eq $reference -or [string]$reference.RunId -ne $ComparisonRunId -or -not(Test-Path -LiteralPath ([string]$reference.EvidencePath) -PathType Leaf)){throw 'BM-DISTILL comparison evidence identity mismatch.'}
    $comparison=Get-Content -LiteralPath ([string]$reference.EvidencePath) -Raw -Encoding UTF8|ConvertFrom-Json
    $metrics=$comparison.ComponentEconomy;$qualityPass=$FinalQualityDisposition -in @('NON_INFERIOR','IMPROVED')
    if($ContextReliefDisposition -eq 'CONTEXT_RELIEF_WIN' -and ([int]$metrics.DownstreamPromptTokensSaved -le 0 -or -not $qualityPass -or $HardObligationCoverage -ne 7 -or $SourceIdCoverage -ne 12 -or $UncertaintyRetention -ne 'YES')){throw 'CONTEXT_RELIEF_WIN requires positive prompt savings, non-inferior quality and complete obligations/provenance/uncertainties.'}
    if($WorkloadReliefDisposition -eq 'WORKLOAD_RELIEF_WIN' -and (-not $qualityPass -or $HardObligationCoverage -ne 7 -or $SourceIdCoverage -ne 12 -or $UncertaintyRetention -ne 'YES' -or $HelperWorkCorrectness -ne 'PASS' -or $DownstreamReDerivationRequired -ne 'NO' -or $DownstreamHelperWorkRepeated -ne 'NO')){throw 'WORKLOAD_RELIEF_WIN requires correct helper work, no repeat/re-derivation, full coverage and non-inferior quality.'}
    $qualityCost='NO_QUALITY_IMPROVEMENT_AT_ADDITIONAL_COST'
    if($FinalQualityDisposition -eq 'IMPROVED' -and ([int]$metrics.WholeRoutePromptTokensAssisted+[int]$metrics.WholeRouteCompletionTokensAssisted -gt [int]$metrics.WholeRoutePromptTokensDirect+[int]$metrics.WholeRouteCompletionTokensDirect)){$qualityCost='QUALITY_IMPROVEMENT_AT_ADDITIONAL_COST_NOT_EFFICIENCY'}
    $review=[pscustomobject]@{
        SchemaVersion=1;ComparisonRunId=$ComparisonRunId;ReviewedAt=(Get-Date).ToString('o');Reviewer='Local operator'
        FinalQualityDisposition=$FinalQualityDisposition;QualityCostDisposition=$qualityCost
        HardObligationCoverage=[pscustomobject]@{Required=7;Retained=$HardObligationCoverage}
        SourceIdCoverage=[pscustomobject]@{Required=12;Retained=$SourceIdCoverage};UncertaintyRetention=$UncertaintyRetention
        HelperWorkCorrectness=$HelperWorkCorrectness;DownstreamReDerivationRequired=$DownstreamReDerivationRequired
        DownstreamHelperWorkRepeated=$DownstreamHelperWorkRepeated
        RepairVerificationPromptTokens=$RepairVerificationPromptTokens;RepairVerificationCompletionTokens=$RepairVerificationCompletionTokens
        RepairAndVerificationTokens=$RepairVerificationPromptTokens+$RepairVerificationCompletionTokens
        ContextReliefDisposition=$ContextReliefDisposition;WorkloadReliefDisposition=$WorkloadReliefDisposition;Rationale=$Rationale
        WholeRoutePromptTokensDirect=$metrics.WholeRoutePromptTokensDirect
        WholeRoutePromptTokensAssisted=([int]$metrics.WholeRoutePromptTokensAssisted+$RepairVerificationPromptTokens)
        WholeRouteCompletionTokensDirect=$metrics.WholeRouteCompletionTokensDirect
        WholeRouteCompletionTokensAssisted=([int]$metrics.WholeRouteCompletionTokensAssisted+$RepairVerificationCompletionTokens)
    }
    $reviewPath=Join-Path $script:ECReviewRoot ($ComparisonRunId+'.component-economy-review.'+(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'.json')
    Write-ECJson -Object $review -Path $reviewPath -NoOverwrite
    $reviews|Add-Member -NotePropertyName BM_DISTILL_OUTCOME -NotePropertyValue ([pscustomobject]@{ComparisonRunId=$ComparisonRunId;ReviewPath=$reviewPath;FinalQualityDisposition=$FinalQualityDisposition;ContextReliefDisposition=$ContextReliefDisposition;WorkloadReliefDisposition=$WorkloadReliefDisposition;ReviewedAt=$review.ReviewedAt}) -Force
    Save-ECCampaignState -State $state
}

function Test-ECKestrelDirectDefinition {
    param($Definition,$ControlDefinition)
    $errors=New-Object System.Collections.ArrayList
    if([string]$Definition.Id -ne 'Pilot_Kestrel_GemmaDirect_v0170'){[void]$errors.Add('PipelineIdMismatch')}
    if($Definition.BenchmarkOnly -ne $true){[void]$errors.Add('BenchmarkOnlyRequired')}
    if([string]$Definition.ModelBinding -ne 'StageSpecificKoboldCppModels'){[void]$errors.Add('StageSpecificModelBindingRequired')}
    if([string]$Definition.DefaultInputFile -ne [string]$ControlDefinition.DefaultInputFile){[void]$errors.Add('SourceInputMismatch')}
    if((ConvertTo-Json -InputObject $Definition.ReferenceFiles -Depth 20 -Compress) -ne (ConvertTo-Json -InputObject $ControlDefinition.ReferenceFiles -Depth 20 -Compress)){[void]$errors.Add('AuthoritativeReferencesMismatch')}
    if([string]$Definition.CalculationPlanPath -ne [string]$ControlDefinition.CalculationPlanPath){[void]$errors.Add('CalculationPlanMismatch')}
    if(@($Definition.Stages).Count -ne 1){[void]$errors.Add('SingleStageRequired')}
    if(@($ControlDefinition.Stages).Count -lt 1){[void]$errors.Add('ControlFinalStageUnavailable');return [pscustomobject]@{Passed=$false;Errors=@($errors.ToArray())}}
    $controlFinal=@($ControlDefinition.Stages|Where-Object {$_.Id -eq [string]$ControlDefinition.FinalOutputStageId})|Select-Object -First 1
    $stage=@($Definition.Stages|Select-Object -First 1)[0]
    if([string]$Definition.FinalOutputStageId -ne [string]$stage.Id){[void]$errors.Add('FinalStageIdentityMismatch')}
    if([string]$stage.ModelProfileId -ne 'Gemma-4-26B-A4B'){[void]$errors.Add('GemmaProfileMismatch')}
    if([string]$stage.GenerationPreset -ne 'Creative-Exploratory' -or [string]$stage.GenerationPreset -ne [string]$controlFinal.GenerationPreset){[void]$errors.Add('GenerationPresetMismatch')}
    if([int]$stage.MaxTokens -ne 1500 -or [int]$stage.MaxTokens -ne [int]$controlFinal.MaxTokens){[void]$errors.Add('RequestedOutputMismatch')}
    if([int]$stage.MinimumOutputTokens -ne 800 -or [int]$stage.MinimumOutputTokens -ne [int]$controlFinal.MinimumOutputTokens){[void]$errors.Add('MinimumOutputMismatch')}
    if([string]$stage.OutputContract -cne [string]$controlFinal.OutputContract){[void]$errors.Add('FinalOutputContractMismatch')}
    if((ConvertTo-Json -InputObject $stage.OutputValidation -Depth 20 -Compress) -cne (ConvertTo-Json -InputObject $controlFinal.OutputValidation -Depth 20 -Compress)){[void]$errors.Add('FinalOutputValidationMismatch')}
    if([int]$Definition.ContextManager.RuntimeContextTokens -ne 4096){[void]$errors.Add('Exact4096ContextRequired')}
    if([int]$Definition.ContextManager.SafetyMarginTokens -ne 256 -or [int]$Definition.ContextManager.MinimumOutputTokens -ne 800 -or $Definition.ContextManager.NoOutputBudgetReduction -ne $true){[void]$errors.Add('StrictOutputBudgetPolicyMismatch')}
    if([string]$Definition.ContextManager.Mode -ne 'ExactTokenizerPreflight' -or $Definition.ContextManager.ExactTokenizerPreflight -ne $true){[void]$errors.Add('ExactTokenizerPreflightRequired')}
    $template=[string]$stage.UserPromptTemplate
    foreach($required in @('{{input}}','{{reference:kestrel_audit_facts}}','{{verified_calculations}}')){
        if(-not $template.Contains($required)){[void]$errors.Add(('Required source/calculation placeholder missing: '+$required))}
    }
    if($template -match '\{\{stage:|\{\{stage_validation:|\{\{previous_output\}\}'){[void]$errors.Add('PriorModelHandoffForbidden')}
    if([string]$Definition.BenchmarkLogging.DatasetName -ne 'Kestrel_Direct_Single_Gemma_v0170'){[void]$errors.Add('IndependentBenchmarkDatasetRequired')}
    return [pscustomobject]@{Passed=([bool]($errors.Count -eq 0));Errors=@($errors.ToArray())}
}
function Get-ECKestrelDirectReadiness {
    $definitionPath=Join-Path $script:ECWorkspace 'Config\Pipelines\Pilot_Kestrel_GemmaDirect_v0170.json'
    $controlPath=Join-Path $script:ECWorkspace 'Config\Pipelines\Pilot_Kestrel_GemmaControl_v0160.json'
    if(-not(Test-Path -LiteralPath $definitionPath -PathType Leaf)){throw 'Direct Gemma pipeline definition is missing.'}
    if(-not(Test-Path -LiteralPath $controlPath -PathType Leaf)){throw 'Matched Gemma control definition is missing.'}
    $definition=Get-Content -LiteralPath $definitionPath -Raw -Encoding UTF8|ConvertFrom-Json
    $control=Get-Content -LiteralPath $controlPath -Raw -Encoding UTF8|ConvertFrom-Json
    $contract=Test-ECKestrelDirectDefinition -Definition $definition -ControlDefinition $control
    if(-not $contract.Passed){throw ('Direct Gemma pipeline contract mismatch: '+(@($contract.Errors)-join ', '))}
    $inputPath=Join-Path $script:ECWorkspace ([string]$definition.DefaultInputFile)
    $factsPath=Join-Path $script:ECWorkspace ([string]$definition.ReferenceFiles.kestrel_audit_facts)
    $planPath=Join-Path $script:ECWorkspace ([string]$definition.CalculationPlanPath)
    foreach($required in @($inputPath,$factsPath,$planPath)){
        if(-not(Test-Path -LiteralPath $required -PathType Leaf)){throw ('Required original Kestrel input/facts/calculation-plan file is missing: '+$required)}
    }
    $null=Get-Content -LiteralPath $planPath -Raw -Encoding UTF8|ConvertFrom-Json
    return [pscustomobject]@{
        Definition=$definition;DefinitionPath=$definitionPath;DefinitionSHA256=(Get-ECSha256 -Path $definitionPath)
        InputPath=$inputPath;InputSHA256=(Get-ECSha256 -Path $inputPath)
        FactsPath=$factsPath;FactsSHA256=(Get-ECSha256 -Path $factsPath)
        CalculationPlanPath=$planPath;CalculationPlanSHA256=(Get-ECSha256 -Path $planPath)
        ContextTokens=4096;RequestedMaxTokens=1500;MinimumOutputTokens=800;SafetyMarginTokens=256
    }
}
function Release-ECKestrelDirectGemma {
    param([Parameter(Mandatory=$true)][string]$Rationale)
    if([string]::IsNullOrWhiteSpace($Rationale)){throw 'A written human release rationale is required.'}
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.ComponentId -eq 'KESTREL-DIRECT-GEMMA-001' -and $_.Phase -eq 'KESTREL_DIRECT_GEMMA'})
    if($jobs.Count -ne 1){throw 'Expected exactly one held direct Gemma Kestrel job.'}
    $job=$jobs[0]
    $generationCount=[int](Get-ECProperty -Object $job -Name 'GenerationCount' -Default 0)
    $mayHaveStarted=[bool](Get-ECProperty -Object $job -Name 'GenerationMayHaveStarted' -Default $false)
    if([string]$job.Status -notin @('HeldForReview','HeldNoSafeContext') -or $generationCount -gt 0 -or $mayHaveStarted){throw 'The comparator is one-shot and cannot be re-released after generation may have started.'}
    try{$ready=Get-ECKestrelDirectReadiness}catch{
        $job.Status='HeldForReview';$job.HoldReason='Required Kestrel source/facts/calculation-plan readiness remains blocked: '+$_.Exception.Message
        Save-ECCampaignState -State $state
        throw
    }
    $job.PipelineDefinitionSHA256=$ready.DefinitionSHA256;$job.SourceSHA256=$ready.InputSHA256
    $job.FactsSHA256=$ready.FactsSHA256;$job.CalculationPlanSHA256=$ready.CalculationPlanSHA256
    $job.ContextTokens=4096;$job.RequestedMaxTokens=1500;$job.MinimumOutputTokens=800;$job.SafetyMarginTokens=256
    $job.ReleaseRationale=$Rationale;$job.ReleasedAt=(Get-Date).ToString('o')
    $job.Status='Queued';$job.HoldReason='One direct Gemma run explicitly released. Strict 4096/1500/800/256 tokenizer gate; no auto-fallback or repeat.'
    Save-ECCampaignState -State $state
}
function Invoke-ECKestrelDirectGemma {
    Assert-ECNoQwenRuntime
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.ComponentId -eq 'KESTREL-DIRECT-GEMMA-001' -and $_.Phase -eq 'KESTREL_DIRECT_GEMMA'})
    if($jobs.Count -ne 1){throw 'Expected exactly one direct Gemma Kestrel job.'}
    $job=$jobs[0]
    if([string]$job.Status -ne 'Queued' -or [int](Get-ECProperty -Object $job -Name 'GenerationCount' -Default 0) -gt 0 -or [bool](Get-ECProperty -Object $job -Name 'GenerationMayHaveStarted' -Default $false)){throw 'Direct Gemma comparator is not released or has consumed its single permitted generation.'}
    $ready=Get-ECKestrelDirectReadiness
    foreach($check in @(
        [pscustomobject]@{Recorded=[string]$job.PipelineDefinitionSHA256;Current=[string]$ready.DefinitionSHA256;Name='pipeline definition'},
        [pscustomobject]@{Recorded=[string]$job.SourceSHA256;Current=[string]$ready.InputSHA256;Name='original source'},
        [pscustomobject]@{Recorded=[string]$job.FactsSHA256;Current=[string]$ready.FactsSHA256;Name='authoritative facts'},
        [pscustomobject]@{Recorded=[string]$job.CalculationPlanSHA256;Current=[string]$ready.CalculationPlanSHA256;Name='calculation plan'}
    )){
        if($check.Recorded -ne $check.Current){throw ('Kestrel '+$check.Name+' changed after release; no generation dispatched.')}
    }
    $runnerPath=Join-Path $script:ECWorkspace 'Launcher\Modules\PipelineRunner\run.ps1'
    if(-not(Test-Path -LiteralPath $runnerPath -PathType Leaf)){throw 'PipelineRunner module is missing.'}
    $ceiling=$null
    if(Test-Path -LiteralPath $script:ECCeilingPath -PathType Leaf){
        $ceiling=Start-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace -MaximumPerformancePercent ([int]$script:ECManifest.ExecutionPolicy.ProcessorMaximumPerformanceCeilingPercent)
    }
    $job.Status='Running';$job.Attempts=[int]$job.Attempts+1;$job.StartedAt=(Get-Date).ToString('o');Save-ECCampaignState -State $state
    try{
        $returned=@(& $runnerPath -WorkspaceRoot $script:ECWorkspace -ModuleRoot (Split-Path -Parent $runnerPath) -RunPipelineId ([string]$ready.Definition.Id) -RunBenchmarkCampaignId ([string]$script:ECManifest.KestrelDirectComparator.CampaignId) -RunBenchmarkConditionRole 'DirectGemma' -RunBenchmarkCampaignJobId ([string]$job.JobId) -RunBenchmarkReplicationIndex 1 -RunNonInteractiveBenchmark)
        $summary=@($returned|Where-Object {$null -ne $_ -and $null -ne $_.PSObject.Properties['RunJsonPath']}|Select-Object -Last 1)
        if($summary.Count -ne 1 -or -not(Test-Path -LiteralPath ([string]$summary[0].RunJsonPath) -PathType Leaf)){throw 'PipelineRunner returned no durable run archive.'}
        $runPath=[string]$summary[0].RunJsonPath
        $record=Get-Content -LiteralPath $runPath -Raw -Encoding UTF8|ConvertFrom-Json
        $stage=@($record.Stages|Where-Object {$_.Id -eq [string]$ready.Definition.FinalOutputStageId})|Select-Object -First 1
        if($null -eq $stage){throw 'Run archive does not contain its final Gemma stage.'}
        $valid=(
            [string]$record.Status -eq 'Completed' -and
            [string]$record.FinalOutputStageId -eq [string]$ready.Definition.FinalOutputStageId -and
            [string]$record.OutputValidationStatus -eq 'PASS' -and
            [string]$stage.Status -eq 'Completed' -and
            [string]$stage.FinishReason -eq 'stop' -and
            [int]$stage.RequestedMaxTokens -eq 1500 -and
            [int]$stage.AppliedMaxTokens -eq 1500 -and
            [int]$stage.ContextLimitTokens -eq 4096 -and
            [int]$stage.SafetyMarginTokens -eq 256 -and
            [int]$stage.MinimumOutputTokens -eq 800
        )
        $job.RunId=[string]$record.RunId;$job.EvidencePath=$runPath;$job.CompletedAt=(Get-Date).ToString('o')
        $job.PromptTokens=$stage.PromptTokens;$job.AppliedMaxTokens=$stage.AppliedMaxTokens
        $job.FinishReason=[string]$stage.FinishReason;$job.OutputValidationStatus=[string]$record.OutputValidationStatus
        $job.GenerationCount=1;$job.GenerationMayHaveStarted=$true
        $job.Status=if($valid){'Completed'}else{'CompletedWithWarnings'}
        if(-not $valid){$job.LastError='Run archived but strict context/output/finish/validation checks did not all pass. No repeat is authorized.'}
        $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{
            Attempt=$job.Attempts;RunId=$job.RunId;EvidencePath=$job.EvidencePath;Status=$job.Status
            PromptTokens=$job.PromptTokens;RequestedMaxTokens=$stage.RequestedMaxTokens;AppliedMaxTokens=$job.AppliedMaxTokens
            ContextTokens=$stage.ContextLimitTokens;SafetyMarginTokens=$stage.SafetyMarginTokens
            MinimumOutputTokens=$stage.MinimumOutputTokens;FinishReason=$job.FinishReason
            OutputValidationStatus=$job.OutputValidationStatus;CompletedAt=$job.CompletedAt;Error=$job.LastError
        })
        Save-ECCampaignState -State $state
    }catch{
        $message=$_.Exception.Message;$job.LastError=$message;$job.CompletedAt=(Get-Date).ToString('o')
        if($message -match '(?i)Strict benchmark budget rejected before dispatch|AppliedContextMismatch|No generation request was sent|Context preflight refused stage'){
            $job.Status='HeldNoSafeContext';$job.GenerationMayHaveStarted=$false
        }else{
            $job.Status='HeldForRepair';$job.GenerationMayHaveStarted=$true
        }
        if($job.GenerationMayHaveStarted){$job.GenerationCount=1}
        $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;Status=$job.Status;Error=$message;CompletedAt=$job.CompletedAt;GenerationMayHaveStarted=$job.GenerationMayHaveStarted})
        Save-ECCampaignState -State $state
        throw
    }finally{
        if($null -ne $ceiling){
            $restore=Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace
            Write-Host ('Direct Gemma temporary processor ceiling restore: '+$restore.Status+' | '+$restore.Message) -ForegroundColor Green
        }
    }
}

function Invoke-ECQwenPilot36 {Invoke-ECQwenPhase -Phase 'QWEN_PILOT_Q36'}
function Invoke-ECQwenPilot4 {Invoke-ECQwenPhase -Phase 'QWEN_PILOT_Q4'}
function Invoke-ECQwenFull36 {Invoke-ECQwenPhase -Phase 'QWEN_FULL_Q36'}
function Invoke-ECQwenFull4 {Invoke-ECQwenPhase -Phase 'QWEN_FULL_Q4'}
){[void]$errors.Add('GateModelSha256Missing')}
    if([string](Get-ECProperty -Object $Gate -Name 'RuntimeSha256' -Default '') -notmatch '^[0-9a-fA-F]{64}
    param($State,$Model,$PilotDefinition,[string]$ReleaseUnit)
    $definition=Get-ECQwen36PilotReleaseDefinition -ReleaseUnit $ReleaseUnit -Model $Model -PilotDefinition $PilotDefinition
    $matches=@($State.Jobs|Where-Object {
        $_.Phase -eq 'QWEN_PILOT_Q36' -and $_.LaneType -ceq $definition.PilotLaneType -and
        $_.SceneId -ceq $definition.SceneId -and $_.PresetId -ceq $definition.PresetId
    })
    $errors=New-Object System.Collections.ArrayList
    if($matches.Count -ne 1){[void]$errors.Add(('Expected one pilot job for '+$ReleaseUnit+'; found '+$matches.Count))}
    if($matches.Count -ne 1){return [pscustomobject]@{Ready=$false;Definition=$definition;Job=$null;Record=$null;Review=$null;Errors=@($errors.ToArray())}}
    $job=$matches[0]
    if([string]$job.Status -cne 'Completed'){[void]$errors.Add('Pilot job is not Completed without warnings.')}
    if([string]::IsNullOrWhiteSpace([string]$job.RunId) -or -not(Test-Path -LiteralPath ([string]$job.EvidencePath) -PathType Leaf)){[void]$errors.Add('Durable pilot RunId/evidence is missing.')}
    $record=$null
    if(Test-Path -LiteralPath ([string]$job.EvidencePath) -PathType Leaf){
        try{$record=Get-Content -LiteralPath ([string]$job.EvidencePath) -Raw -Encoding UTF8|ConvertFrom-Json}catch{[void]$errors.Add('Pilot evidence JSON cannot be read.')}
    }
    if($null -ne $record){
        if([string]$record.RunId -cne [string]$job.RunId){[void]$errors.Add('Pilot evidence RunId does not match queue state.')}
        if([string]$record.Status -cne 'Completed'){[void]$errors.Add('Pilot run record is not Completed.')}
        if([string]$record.FinishReason -cne 'stop'){[void]$errors.Add('Pilot finish_reason is not stop.')}
        if([string]::IsNullOrWhiteSpace([string]$record.VisibleOutput)){[void]$errors.Add('Pilot visible output is empty.')}
        if(@($record.Warnings).Count -ne 0){[void]$errors.Add('Pilot evidence contains warnings.')}
        if([int]$record.PreflightInputTokens -lt 1 -or [int]$record.ActualPromptTokens -ne [int]$record.PreflightInputTokens -or $record.PromptCountParityPassed -ne $true){[void]$errors.Add('Rendered prompt preflight/post-generation token-count parity failed.')}
        $sceneDefinitions=@($script:ECManifest.QwenScenes|Where-Object {$_.BenchmarkId -ceq [string]$job.SceneId})
        if($sceneDefinitions.Count -ne 1){[void]$errors.Add('Pilot scene is not uniquely registered in the unchanged Qwen scene manifest.')}
        elseif([int]$record.RequestedMaxTokens -ne [int]$sceneDefinitions[0].MaxTokens){[void]$errors.Add('Pilot requested output budget differs from the scene manifest.')}
        if($record.ContextFitConfirmed -ne $true -or [int]$record.ContextTokens -ne 4096){[void]$errors.Add('Pilot context fit is not confirmed at the sole qualified 4096 tier.')}
        if([int]$record.TemplateReserveTokens -ne [int]$script:ECManifest.ContextPlanner.PromptTemplateReserveTokens -or [int]$record.SafetyMarginTokens -ne [int]$script:ECManifest.ContextPlanner.SafetyMarginTokens){[void]$errors.Add('Pilot record does not retain the exact configured 384/192 reserves.')}
        if([int]$record.RequiredContextTokens -gt 4096){[void]$errors.Add('Pilot required context exceeds the sole qualified 4096 tier.')}
        if($record.RenderedPromptHashAvailable -ne $false -or $null -ne $record.RenderedPromptSHA256){[void]$errors.Add('Literal rendered-prompt hash must remain unavailable, not fabricated.')}
    }
    $review=Get-ECQwen36HumanReviewEvidence -Job $job
    if(-not $review.Passed){[void]$errors.Add($review.Reason)}
    return [pscustomobject]@{Ready=($errors.Count -eq 0);Definition=$definition;Job=$job;Record=$record;Review=$review.Review;Errors=@($errors.ToArray())}
}
function New-ECQwen36PilotReleaseCells {
    param($Model,$ReleaseDefinition,$PilotDefinition)
    $selectedScenes=@()
    if($ReleaseDefinition.UnitType -eq 'BaselineScene'){
        $selectedScenes=@($script:ECManifest.QwenScenes|Where-Object {$_.BenchmarkId -ceq $ReleaseDefinition.SceneId})
        if($selectedScenes.Count -ne 1){throw ('Qwen3.6 baseline scene is not uniquely registered: '+$ReleaseDefinition.SceneId)}
    }else{$selectedScenes=@($script:ECManifest.QwenScenes)}
    $cells=New-Object System.Collections.ArrayList
    foreach($scene in $selectedScenes){
        for($rep=1;$rep -le 3;$rep++){
            [void]$cells.Add([pscustomobject]@{
                ReleaseUnit=$ReleaseDefinition.ReleaseUnit
                UnitType=$ReleaseDefinition.UnitType
                SceneId=[string]$scene.BenchmarkId
                PresetId=[string]$ReleaseDefinition.PresetId
                Parameters=$ReleaseDefinition.Parameters
                Repetition=$rep
                ReuseCandidate=($ReleaseDefinition.UnitType -eq 'BaselineScene' -and $rep -eq 1)
            })
        }
    }
    return ,@($cells.ToArray())
}
function Test-ECQwen36BaselineReuse {
    param($Model,$SceneInfo,$PilotJob,$PilotRecord,$ReviewRecord,$StoppedRuntimeEvidence)
    $runtime=$StoppedRuntimeEvidence.Runtime
    $serverState=$StoppedRuntimeEvidence.State
    if($null -eq $runtime -or $null -eq $serverState){return [pscustomobject]@{Eligible=$false;Record=$null;Reasons=@('Validated archived stopped-runtime evidence was not supplied.')}}
    $runtimeArgs=@(Get-ECProperty -Object $serverState -Name 'ServerArguments' -Default @())
    $runtimeEnvironment=Get-ECProperty -Object $serverState -Name 'RuntimeEnvironment' -Default $null
    $buildInfo=Get-ECProperty -Object $PilotRecord -Name 'RuntimeBuildInfo' -Default $null
    $determinism=Test-ECQwenTemplateDeterminism -RuntimeId ([string]$runtime.RuntimeId) -RuntimeSHA256 ([string]$runtime.RuntimeSHA256) -ModelSHA256 ([string]$runtime.ModelSHA256) -ApiModelId ([string]$runtime.ModelApiName) -RuntimeBuildInfo $buildInfo -ServerArguments $runtimeArgs -RuntimeEnvironment $runtimeEnvironment -RendererMode ([string](Get-ECProperty -Object $serverState -Name 'RendererMode' -Default '')) -JinjaEnabled ([bool](Get-ECProperty -Object $serverState -Name 'JinjaEnabled' -Default $true)) -ChatTemplateOverride ([string](Get-ECProperty -Object $serverState -Name 'ChatTemplateOverride' -Default ''))
    if(-not $determinism.Passed){return [pscustomobject]@{Eligible=$false;Record=$null;Reasons=@('Template determinism failed: '+(@($determinism.Errors)-join '; '))}}
    $templateIdentity=Get-ECQwenTemplateIdentity -RuntimeId ([string]$runtime.RuntimeId) -RuntimeSHA256 ([string]$runtime.RuntimeSHA256) -ModelSHA256 ([string]$runtime.ModelSHA256) -ApiModelId ([string]$runtime.ModelApiName) -RuntimeBuildInfo $buildInfo -ServerArguments $runtimeArgs -RuntimeEnvironment $runtimeEnvironment -RendererMode ([string](Get-ECProperty -Object $serverState -Name 'RendererMode' -Default '')) -JinjaEnabled ([bool](Get-ECProperty -Object $serverState -Name 'JinjaEnabled' -Default $true)) -ChatTemplateOverride ([string](Get-ECProperty -Object $serverState -Name 'ChatTemplateOverride' -Default '')) -ContextTokens 4096
    $promptFingerprint=Get-ECQwenPromptInputFingerprint -Scene $SceneInfo.Scene
    $renderContract=Get-ECQwenRenderContractFingerprint -TemplateIdentitySHA256 $templateIdentity -PromptInputFingerprintSHA256 $promptFingerprint
    $request=New-ECQwenCompletionRequest -ApiModelId ([string]$runtime.ModelApiName) -Scene $SceneInfo.Scene -PresetParameters $Model.BaselinePreset.Parameters
    $reuse=Test-ECQwenPilotReuseEligibility -Record $PilotRecord -ExpectedModelId ([string]$Model.ModelId) -ExpectedApiModelId ([string]$runtime.ModelApiName) -ExpectedModelSHA256 ([string]$runtime.ModelSHA256) -ExpectedRuntimeId ([string]$runtime.RuntimeId) -ExpectedRuntimeSHA256 ([string]$runtime.RuntimeSHA256) -ExpectedSceneSHA256 ([string]$SceneInfo.SHA256) -ExpectedPromptInputFingerprintSHA256 $promptFingerprint -ExpectedTemplateIdentitySHA256 $templateIdentity -ExpectedRenderContractSHA256 $renderContract -ExpectedContextTokens 4096 -ExpectedMaxTokens ([int]$SceneInfo.Scene.MaxTokens) -ExpectedPresetId ([string]$Model.BaselinePreset.Id) -ExpectedPresetParameters $Model.BaselinePreset.Parameters -ExpectedSerializedPresetParameters $request.SerializedParameters -ExpectedRequestSHA256 (Get-ECHashText -Text $request.RequestJson) -ExpectedRunnerSHA256 $script:ECRunnerHash -ExpectedManifestSHA256 $script:ECManifestHash -ExpectedRuntimeArguments $runtimeArgs -ExpectedRuntimeEnvironment $runtimeEnvironment -ExpectedTemplateReserveTokens ([int]$script:ECManifest.ContextPlanner.PromptTemplateReserveTokens) -ExpectedSafetyMarginTokens ([int]$script:ECManifest.ContextPlanner.SafetyMarginTokens) -ReviewStatus ([string]$PilotJob.ReviewStatus) -ReviewRecord $ReviewRecord
    return $reuse
}
function Release-ECQwen36PilotUnit {
    param([string]$ReleaseUnit)
    $state=Get-ECState
    $model=Get-ECQwenDefinition -ModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL'
    $readiness=Test-ECQwen36PilotReleaseUnitReadiness -State $state -Model $model -PilotDefinition $script:ECManifest.QwenPilot -ReleaseUnit $ReleaseUnit
    if(-not $readiness.Ready){throw ('Qwen3.6 release unit '+$ReleaseUnit+' remains held: '+(@($readiness.Errors)-join '; '))}
    $releaseDefinition=$readiness.Definition
    $sceneInfo=Get-ECScene -SceneId ([string]$releaseDefinition.SceneId)
    $stoppedRuntimeEvidence=Get-ECQwen36StoppedRuntimeEvidence -Model $model
    $pilotContract=Test-ECQwen36PilotEvidenceContract -Model $model -ReleaseDefinition $releaseDefinition -PilotJob $readiness.Job -Record $readiness.Record -SceneInfo $sceneInfo -StoppedRuntimeEvidence $stoppedRuntimeEvidence
    if(-not $pilotContract.Passed){throw ('Qwen3.6 release unit '+$ReleaseUnit+' remains held by exact runtime/evidence revalidation: '+(@($pilotContract.Errors)-join '; '))}
    if($null -eq $state.PSObject.Properties['PilotReleaseUnits']){$state|Add-Member -NotePropertyName PilotReleaseUnits -NotePropertyValue @()}
    if(@($state.PilotReleaseUnits|Where-Object {$_.ReleaseUnit -ceq $ReleaseUnit -and $_.Decision -ceq 'RELEASED'}).Count -gt 0){throw ('Qwen3.6 release unit was already released: '+$ReleaseUnit)}
    $cells=New-ECQwen36PilotReleaseCells -Model $model -ReleaseDefinition $releaseDefinition -PilotDefinition $script:ECManifest.QwenPilot
    $reuse=$null
    $reuseReasons=@('Compound probes are pilot-only and categorically ineligible for matrix reuse.')
    if($releaseDefinition.UnitType -eq 'BaselineScene'){
        $reuseCheck=Test-ECQwen36BaselineReuse -Model $model -SceneInfo $sceneInfo -PilotJob $readiness.Job -PilotRecord $readiness.Record -ReviewRecord $readiness.Review -StoppedRuntimeEvidence $stoppedRuntimeEvidence
        if($reuseCheck.Eligible){$reuse=$reuseCheck.Record;$reuseReasons=@()}
        else{$reuseReasons=@($reuseCheck.Reasons)}
    }
    $releaseTag='RELEASE-Q36-'+($ReleaseUnit -replace '[^A-Za-z0-9]+','-')
    Write-Host ('Release unit: '+$ReleaseUnit)
    Write-Host ('Pilot RunId: '+[string]$readiness.Job.RunId+' | Scene='+[string]$readiness.Job.SceneId+' | Preset='+[string]$readiness.Job.PresetId+' | Review=APPROVE')
    Write-Host ('Cells to create: '+$cells.Count+' | Exact baseline reuse: '+[bool]($null -ne $reuse))
    if($reuseReasons.Count -gt 0){Write-Host ('Pilot remains fresh evidence only: '+($reuseReasons -join '; ')) -ForegroundColor Yellow}
    $answer=Read-Host ('Type '+$releaseTag+' to release only this unit')
    if($answer -cne $releaseTag){Write-Host 'Selected Qwen3.6 release unit remains held.' -ForegroundColor Yellow;return}
    foreach($cell in $cells){
        $job=New-ECJob -Phase 'QWEN_FULL_Q36' -ModelId $model.ModelId -SceneId $cell.SceneId -PresetId $cell.PresetId -Parameters $cell.Parameters -Repetition ([int]$cell.Repetition) -LaneType 'FullMatrix'
        if($cell.ReuseCandidate -and $null -ne $reuse){
            $job.Status='Completed';$job.RunId=$reuse.RunId;$job.EvidencePath=$reuse.EvidencePath
            $job.ReuseFromPilotRunId=$reuse.RunId;$job.CompletedAt=(Get-Date).ToString('o')
            $job.ReviewStatus='APPROVE';$job.ReviewPath=$readiness.Job.ReviewPath
            $job.HoldReason='Pilot baseline reused after exact model/runtime/API/template/render-contract/context/output/preset/request/runner/manifest and human-review checks.'
        }
        $state.Jobs=@($state.Jobs)+@($job)
    }
    $releaseRecord=[pscustomobject]@{
        ReleaseUnit=$ReleaseUnit;UnitType=$releaseDefinition.UnitType;Decision='RELEASED'
        PilotRunIds=@([string]$readiness.Job.RunId);ReviewPath=[string]$readiness.Job.ReviewPath
        Reviewer=[string]$readiness.Review.Reviewer;ReviewedAt=[string]$readiness.Review.ReviewedAt
        ReleasedAt=(Get-Date).ToString('o');CellsCreated=$cells.Count
        ReusedPilotRunId=$(if($null -ne $reuse){[string]$reuse.RunId}else{''})
        ReuseDeniedReasons=@($reuseReasons)
    }
    $state.PilotReleaseUnits=@($state.PilotReleaseUnits)+@($releaseRecord)
    $allPilot=@($state.Jobs|Where-Object {$_.Phase -eq 'QWEN_PILOT_Q36'})
    if($allPilot.Count -eq 7 -and @($allPilot|Where-Object {$_.Status -ne 'Completed' -or $_.ReviewStatus -ne 'APPROVE'}).Count -eq 0){
        $allReviewEvidence=$true
        foreach($candidate in $allPilot){if(-not (Get-ECQwen36HumanReviewEvidence -Job $candidate).Passed){$allReviewEvidence=$false}}
        if($allReviewEvidence){
            $summary=Get-ECProperty -Object $state.PilotReviews -Name $model.ModelId -Default $null
            if($null -eq $summary){$summary=[pscustomobject]@{};$state.PilotReviews|Add-Member -NotePropertyName $model.ModelId -NotePropertyValue $summary}
            $summary|Add-Member -NotePropertyName Decision -NotePropertyValue 'APPROVE' -Force
            $summary|Add-Member -NotePropertyName ReviewedAt -NotePropertyValue (Get-Date).ToString('o') -Force
            $summary|Add-Member -NotePropertyName Reviewer -NotePropertyValue 'Local operator; all seven individual pilot reviews approved' -Force
        }
    }
    Save-ECCampaignState -State $state
    Write-Host ('Released '+$ReleaseUnit+': '+$cells.Count+' cells; reused '+[int]($null -ne $reuse)+' baseline run(s); fresh generations='+($cells.Count-[int]($null -ne $reuse))+'.') -ForegroundColor Green
}
function Release-ECQwenFullQueue {
    param([string]$ModelId,[string]$ReleaseUnit='')
    if($ModelId -like 'Qwen3.6*'){
        if([string]::IsNullOrWhiteSpace($ReleaseUnit)){
            $ReleaseUnit=Read-Host 'Release unit: BASELINE:BM-CHRON-001, BASELINE:BM-SYNTH-001, BASELINE:BM-WRITE-001, BASELINE:BM-SEMANTIC-001, PRESET-A, PRESET-B, or PRESET-C'
        }
        Release-ECQwen36PilotUnit -ReleaseUnit $ReleaseUnit
        return
    }
    $state=Get-ECState
    $model=Get-ECQwenDefinition -ModelId $ModelId
    $phase='QWEN_PILOT_Q4';if($ModelId -like 'Qwen3.6*'){$phase='QWEN_PILOT_Q36'}
    $pilot=@($state.Jobs|Where-Object {$_.Phase -eq $phase -and $_.Status -in @('Completed','CompletedWithWarnings')})
    if($pilot.Count -ne 7 -or @($pilot|Where-Object {$_.Status -ne 'Completed'}).Count -gt 0){throw 'All seven pilot jobs must complete without warnings before release.'}
    if(@($pilot|Where-Object {$_.ReviewStatus -ne 'APPROVE'}).Count -gt 0){throw 'Each of the seven pilot outputs must be individually reviewed and marked APPROVE in the review menu before full-queue release.'}
    $answer=Read-Host ('Review all seven pilot outputs for '+$ModelId+' and type APPROVE to create the 48-run matrix')
    if($answer -cne 'APPROVE'){Write-Host 'Full queue remains unreleased.' -ForegroundColor Yellow;return}
    if($null -eq $state.PilotReviews.PSObject.Properties[$ModelId]){$state.PilotReviews|Add-Member -NotePropertyName $ModelId -NotePropertyValue ([pscustomobject]@{Decision='APPROVE';ReviewedAt=(Get-Date).ToString('o');Reviewer='Local operator'})}
    else{$state.PilotReviews.$ModelId.Decision='APPROVE';$state.PilotReviews.$ModelId.ReviewedAt=(Get-Date).ToString('o')}
    $reuseCount=0
    foreach($scene in @($script:ECManifest.QwenScenes)){
        $pilotJob=@($pilot|Where-Object {$_.SceneId -eq $scene.BenchmarkId -and $_.LaneType -eq 'PilotBaseline'})|Select-Object -First 1
        $reuse=$null
        if($pilotJob -and (Test-Path -LiteralPath $pilotJob.EvidencePath -PathType Leaf)){
            $rec=Get-Content -LiteralPath $pilotJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
            $expectedRuntimeHash='';$expectedModelHash=''
            if($ModelId -like 'Qwen3.6*'){$gate=Get-Content -LiteralPath (Join-Path $script:ECWorkspace 'Launcher\State\Qwen36RustingStrata189Gate.json') -Raw -Encoding UTF8|ConvertFrom-Json;$expectedRuntimeHash=$gate.RuntimeSha256;$expectedModelHash=$gate.ModelSha256}
            else{$gate=Get-Content -LiteralPath (Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataGate.json') -Raw -Encoding UTF8|ConvertFrom-Json;$expectedRuntimeHash=$gate.Runtime.Sha256;$expectedModelHash=$gate.FirstShard.Sha256}
            $sceneNow=Get-ECScene -SceneId $scene.BenchmarkId
            $expectedPromptHash=Get-ECHashText -Text (([string]$sceneNow.Scene.SystemPrompt)+[Environment]::NewLine+[string]$sceneNow.Scene.UserPrompt)
            $expectedParameters=ConvertTo-ECJson -Object $model.BaselinePreset.Parameters
            $actualParameters=ConvertTo-ECJson -Object $rec.PresetParameters
            $exact=($rec.ModelId -eq $ModelId -and $rec.RuntimeSHA256 -eq $expectedRuntimeHash -and $rec.ModelSHA256 -eq $expectedModelHash -and $rec.SceneSHA256 -eq $sceneNow.SHA256 -and $rec.PromptSHA256 -eq $expectedPromptHash -and $rec.ContextTokens -eq 4096 -and $rec.RequestedMaxTokens -eq $scene.MaxTokens -and $rec.PresetId -eq $model.BaselinePreset.Id -and $actualParameters -eq $expectedParameters -and $rec.RunnerSHA256 -eq $script:ECRunnerHash -and $rec.FinishReason -eq 'stop' -and $rec.ContextFitConfirmed -eq $true -and -not [string]::IsNullOrWhiteSpace([string]$rec.ApiModelId) -and [string]$rec.Status -eq 'Completed')
            if($exact){$reuse=$rec}
        }
        $conditions=@([pscustomobject]@{Id=$model.BaselinePreset.Id;Parameters=$model.BaselinePreset.Parameters})+@($model.CompoundPresets)
        foreach($condition in $conditions){for($rep=1;$rep -le 3;$rep++){
            $job=New-ECJob -Phase $(if($ModelId -like 'Qwen3.6*'){'QWEN_FULL_Q36'}else{'QWEN_FULL_Q4'}) -ModelId $ModelId -SceneId $scene.BenchmarkId -PresetId $condition.Id -Parameters $condition.Parameters -Repetition $rep -LaneType 'FullMatrix'
            if($condition.Id -eq $model.BaselinePreset.Id -and $rep -eq 1 -and $null -ne $reuse){$job.Status='Completed';$job.RunId=$reuse.RunId;$job.EvidencePath=$reuse.EvidencePath;$job.ReuseFromPilotRunId=$reuse.RunId;$job.CompletedAt=(Get-Date).ToString('o');$job.HoldReason='Pilot baseline reused after exact model/runtime/scene/context/output/preset/runner checks.';$reuseCount++}
            $state.Jobs=@($state.Jobs)+@($job)
        }}
    }
    Save-ECCampaignState -State $state
    Write-Host ('Full Qwen matrix released. 48 cells; reused '+$reuseCount+' pilot baseline runs; additional generation count='+(48-$reuseCount)+'.') -ForegroundColor Green
}
function Invoke-ECLegacyCore {
    $state=Get-ECState
    $pending=@($state.Jobs|Where-Object {$_.Phase -eq 'LEGACY_CORE' -and $_.Status -eq 'Queued'})
    if($pending.Count -eq 0){Write-Host 'No queued legacy core jobs.' -ForegroundColor Yellow;return}
    Invoke-ECLegacyPhase -Phase 'LEGACY_CORE'
}
function Release-ECNemotronConditional {
    $state=Get-ECState
    $core=@($state.Jobs|Where-Object {$_.Phase -eq 'LEGACY_CORE' -and $_.ModelId -eq 'Nemotron-3-Nano-4B' -and $_.SceneId -eq 'BM-CHRON-001'})
    if($core.Count -ne 6 -or @($core|Where-Object {$_.Status -ne 'Completed' -or $_.ReviewStatus -ne 'APPROVE'}).Count -gt 0){throw 'All six Nemotron N1/N4 core outputs must complete and be individually reviewed APPROVE before conditional release.'}
    $n4=@($core|Where-Object {$_.PresetId -eq 'NEMO-N4-SPECB'})
    $n1=@($core|Where-Object {$_.PresetId -eq 'NEMO-N1-BASE'})
    if($n4.Count -ne 3 -or $n1.Count -ne 3){throw 'Expected three official N1 baseline and three N4 candidate core results.'}
    $jobs=@($state.Jobs|Where-Object {$_.Phase -eq 'NEMOTRON_CONDITIONAL' -and $_.Status -eq 'HeldForReview'})
    if($jobs.Count -ne 6){throw 'Conditional Nemotron batch not found or already released.'}
    $rationale=Read-Host 'Record why N4 is repeatably better than official N1 without a hard provenance/constraint failure'
    if([string]::IsNullOrWhiteSpace($rationale)){throw 'A human comparison rationale is required; conditional lane remains held.'}
    $answer=Read-Host 'Type RELEASE-NEMOTRON-CONDITIONAL to release six one-factor follow-ups'
    if($answer -cne 'RELEASE-NEMOTRON-CONDITIONAL'){return}
    foreach($job in $jobs){$job.Status='Queued';$job.HoldReason='Human-reviewed repeatable N4 advantage; rationale='+$rationale}
    if($null -eq $state.PSObject.Properties['ConditionalReleaseNotes']){$state|Add-Member -NotePropertyName ConditionalReleaseNotes -NotePropertyValue ([pscustomobject]@{})}
    $state.ConditionalReleaseNotes|Add-Member -NotePropertyName Nemotron -NotePropertyValue ([pscustomobject]@{Rationale=$rationale;ReleasedAt=(Get-Date).ToString('o');CoreRunIds=@($core|ForEach-Object {$_.RunId})}) -Force
    Save-ECCampaignState -State $state
}
function Release-ECWinnerCrossValidation {
    param([ValidateSet('Gemma-4-26B-A4B','Phi-4-mini-instruct')][string]$ModelId,[string]$WinnerPresetId)
    $model=Get-ECModelDefinition -ModelId $ModelId
    $allowed=@($model.PrimaryConditions|ForEach-Object {$_.Id})
    if($allowed -notcontains $WinnerPresetId){throw 'Selected winner is not one of the tested primary conditions.'}
    $stateBefore=Get-ECState
    $primary=@($stateBefore.Jobs|Where-Object {$_.ModelId -eq $ModelId -and $_.SceneId -eq $model.PrimaryScene})
    if($primary.Count -eq 0 -or @($primary|Where-Object {$_.Status -ne 'Completed' -or $_.ReviewStatus -ne 'APPROVE'}).Count -gt 0){throw 'Every primary-ladder output must complete and be individually reviewed APPROVE before selecting the winner.'}
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.ModelId -eq $ModelId -and $_.LaneType -eq 'WinnerCrossValidation' -and $_.Status -eq 'HeldForReview'})
    if($jobs.Count -ne 3){throw 'Expected exactly three held winner cross-validation requests.'}
    $winner=@($model.PrimaryConditions|Where-Object {$_.Id -eq $WinnerPresetId})|Select-Object -First 1
    foreach($job in $jobs){$job.PresetId=$WinnerPresetId;$job.Parameters=$winner.Parameters;$job.JobId=$job.Phase+'|'+$job.ModelId+'|'+$job.SceneId+'|'+$WinnerPresetId+'|R'+$job.Repetition;$job.Status='Queued';$job.HoldReason='Released after human winner selection: '+$WinnerPresetId}
    $state.WinnerSelections|Add-Member -NotePropertyName $ModelId -NotePropertyValue ([pscustomobject]@{WinnerPresetId=$WinnerPresetId;SelectedAt=(Get-Date).ToString('o')}) -Force
    Save-ECCampaignState -State $state
}
function Set-ECJobReview {
    param([string]$RunId,[ValidateSet('APPROVE','HOLD','REJECT')][string]$Decision,[string]$Comment='')
    $state=Get-ECState
    $job=@($state.Jobs|Where-Object {$_.RunId -eq $RunId})|Select-Object -First 1
    if($null -eq $job -or -not(Test-Path -LiteralPath $job.EvidencePath -PathType Leaf)){throw 'RunId/evidence file not found in campaign index.'}
    if([string]$job.Phase -eq 'BM_DISTILL_PACKET' -and $Decision -eq 'APPROVE'){
        $packet=Get-Content -LiteralPath $job.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
        if([string]$job.Status -ne 'Completed' -or $null -eq $packet.ComponentPacketValidation -or $packet.ComponentPacketValidation.Passed -ne $true){throw 'Packet approval requires completed generation and deterministic PASS.'}
        if([string]::IsNullOrWhiteSpace($Comment)){throw 'Human semantic-review comment is required for BM-DISTILL packet approval.'}
    }
    $reviewedAt=Get-Date
    $review=[pscustomobject]@{RunId=$RunId;Decision=$Decision;Comment=$Comment;ReviewedAt=$reviewedAt.ToString('o');Reviewer='Local operator'}
    $reviewPath=Join-Path $script:ECReviewRoot ($RunId+'.review.'+$reviewedAt.ToString('yyyyMMdd_HHmmss_fff')+'.json')
    Write-ECJson -Object $review -Path $reviewPath -NoOverwrite
    if($null -eq $job.PSObject.Properties['ReviewHistory']){$job|Add-Member -NotePropertyName ReviewHistory -NotePropertyValue @()}
    $job.ReviewHistory=@($job.ReviewHistory)+@($review)
    $job.ReviewStatus=$Decision;$job.ReviewPath=$reviewPath
    Save-ECCampaignState -State $state
}
function Resume-ECInterruptedJobs {
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.Status -eq 'Interrupted'})
    if($jobs.Count -eq 0){Write-Host 'No interrupted campaign jobs.' -ForegroundColor Yellow;return}
    $answer=Read-Host ('After checking the previous attempt/evidence, type RESUME to requeue '+$jobs.Count+' interrupted jobs')
    if($answer -cne 'RESUME'){return}
    foreach($job in $jobs){$job.Status='Queued';$job.HoldReason='Explicit RESUME after process interruption; previous attempt remains in AttemptHistory.'}
    Save-ECCampaignState -State $state
}
function Resume-ECHeldLane {
    param([string]$ModelId,[string]$SceneId)
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.ModelId -eq $ModelId -and $_.SceneId -eq $SceneId -and $_.Status -eq 'HeldForRepair'})
    if($jobs.Count -eq 0){Write-Host 'No held jobs found for that model/scene.' -ForegroundColor Yellow;return}
    $answer=Read-Host ('After repairing the cause and reviewing prior evidence, type RESUME to release '+$jobs.Count+' held jobs')
    if($answer -cne 'RESUME'){return}
    foreach($job in $jobs){$job.Status='Queued';$job.HoldReason='Manually resumed after repair; prior attempts remain in AttemptHistory.'}
    Save-ECCampaignState -State $state
}
function Invoke-ECQwen4TechnicalQualification {
    Assert-ECNoKoboldRuntime
    $ceiling=Start-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace -MaximumPerformancePercent ([int]$script:ECManifest.ExecutionPolicy.ProcessorMaximumPerformanceCeilingPercent)
    try{
        $model=Get-ECQwenDefinition -ModelId 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS'
        $life=Join-Path $script:ECQwenModuleRoot 'Qwen4RustingStrataLifecycle.ps1'
        if(-not(Test-Path -LiteralPath $life -PathType Leaf)){throw 'Qwen4 lifecycle adapter is missing.'}
        . $life
        $gatePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataGate.json'
        $statePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataServer.json'
        $null=Invoke-Qwen4TechnicalQualification -WorkspaceRoot $script:ECWorkspace -ModelDefinition $model -GatePath $gatePath -StatePath $statePath -RunRoot $script:ECRunRoot
        $state=Get-ECState
        foreach($job in @($state.Jobs|Where-Object {$_.Phase -eq 'QWEN_PILOT_Q4' -and $_.Status -eq 'HeldForRepair'})){$job.Status='Queued';$job.HoldReason='Technical Qwen4 exact-input/runtime/API/unload/stop qualification passed.'}
        Save-ECCampaignState -State $state
        Write-Host 'Qwen4 cleared for its seven-request semantic pilot only.' -ForegroundColor Green
    }finally{
        $restore=Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace
        Write-Host ('Qwen4 technical qualification processor ceiling restore: '+$restore.Status+' | '+$restore.Message) -ForegroundColor Green
    }
}
function Show-ECCampaignStatus {
    $state=Get-ECState
    Write-Host ''
    Write-Host 'INTEGRATED EXECUTION CAMPAIGN v0.5' -ForegroundColor Cyan
    Write-Host ('Manifest SHA-256: '+$script:ECManifestHash) -ForegroundColor DarkGray
    foreach($group in @($state.Jobs|Group-Object Phase)){
        $counts=@($group.Group|Group-Object Status|ForEach-Object {$_.Name+'='+$_.Count}) -join ', '
        Write-Host ($group.Name+': '+$counts)
    }
    Write-Host 'Qwen pilot reviews:'
    foreach($model in @($script:ECManifest.QwenModels)){
        $decision=Get-ECProperty -Object $state.PilotReviews -Name ([string]$model.ModelId) -Default $null
        $text='PENDING';if($null -ne $decision){$text=[string]$decision.Decision}
        Write-Host ('  '+$model.ModelId+': '+$text)
    }
    Write-Host ''
}
function Export-ECReviewPacket {
    $state=Get-ECState
    $records=@()
    foreach($job in @($state.Jobs|Where-Object {$_.EvidencePath -and (Test-Path -LiteralPath $_.EvidencePath -PathType Leaf)})){
        $run=Get-Content -LiteralPath $job.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
        $records+=@([pscustomobject]@{JobId=$job.JobId;RunId=$job.RunId;Phase=$job.Phase;ModelId=$job.ModelId;SceneId=$job.SceneId;PresetId=$job.PresetId;Repetition=$job.Repetition;Status=$job.Status;EvidencePath=$job.EvidencePath;VisibleOutput=$run.VisibleOutput;ReasoningContent=$run.ReasoningContent;Warnings=$run.Warnings})
    }
    $packet=[pscustomobject]@{CampaignId=$state.CampaignId;CreatedAt=(Get-Date).ToString('o');ManifestSHA256=$script:ECManifestHash;RunnerSHA256=$script:ECRunnerHash;PilotReviews=$state.PilotReviews;WinnerSelections=$state.WinnerSelections;ComponentReviews=(Get-ECProperty -Object $state -Name 'ComponentReviews' -Default $null);Runs=$records}
    $path=Join-Path $script:ECReviewRoot ('CampaignReview_'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.json')
    Write-ECJson -Object $packet -Path $path -NoOverwrite
    Write-Host ('Review packet created: '+$path) -ForegroundColor Green
    Start-Process -FilePath 'explorer.exe' -ArgumentList ('"'+$script:ECReviewRoot+'"')|Out-Null
}
function Get-ECRouteFixtureResult {
    param([ValidateSet('A','B')][string]$Scenario)
    $safety=512;$auditWindow=12288;$auditMaxOutput=768
    if($Scenario -eq 'A'){
        $inputTokens=11300;$requestedOutputTokens=640;$required=$inputTokens+$requestedOutputTokens+$safety
        $distillInput=11300;$distillMaxOutput=3072;$distillWindow=16384;$distillRequired=$distillInput+$distillMaxOutput+$safety
        $passed=($required -gt $auditWindow) -and ($distillRequired -le $distillWindow) -and ($requestedOutputTokens -le $auditMaxOutput)
        return [pscustomobject]@{Scenario='A';InputTokens=$inputTokens;RequestedOutputTokens=$requestedOutputTokens;SafetyMarginTokens=$safety;AuditContextWindow=$auditWindow;AuditRequiredTokens=$required;DirectAuditFits=$false;DistillerInputTokens=$distillInput;DistillerMaxOutputTokens=$distillMaxOutput;DistillerContextWindow=$distillWindow;DistillerRequiredTokens=$distillRequired;DistillerFits=($distillRequired -le $distillWindow);Route=@('DISTILL-4B','AUDIT-26B');Qualification='SyntheticOnly';Passed=[bool]$passed;Note='The distilled packet must be recounted before AUDIT-26B; no token count is assumed for its output.'}
    }
    $inputTokens=5500;$requestedOutputTokens=640;$required=$inputTokens+$requestedOutputTokens+$safety;$fits=$required -le $auditWindow
    return [pscustomobject]@{Scenario='B';InputTokens=$inputTokens;RequestedOutputTokens=$requestedOutputTokens;SafetyMarginTokens=$safety;AuditContextWindow=$auditWindow;AuditRequiredTokens=$required;DirectAuditFits=[bool]$fits;Route=@('AUDIT-26B');Qualification='SyntheticOnly';Passed=[bool]$fits;Note='Direct qualified auditor route; no distiller or writer is added.'}
}
function Invoke-ECRouteFixturePhase {
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.Phase -eq 'BM_ROUTE_FIXTURE' -and $_.Status -eq 'Queued'})
    if($jobs.Count -eq 0){Write-Host 'No queued BM-ROUTE-001 synthetic fixtures.' -ForegroundColor Yellow;return}
    $sceneInfo=Get-ECScene -SceneId 'BM-ROUTE-001'
    foreach($original in $jobs){
        $live=Get-ECState;$job=@($live.Jobs|Where-Object {$_.JobId -eq $original.JobId})|Select-Object -First 1
        if($null -eq $job -or $job.Status -ne 'Queued'){continue}
        $job.Status='Running';$job.Attempts=[int]$job.Attempts+1;$job.StartedAt=(Get-Date).ToString('o');Save-ECCampaignState -State $live
        try{
            $route=Get-ECRouteFixtureResult -Scenario ([string]$job.Parameters.Scenario)
            $runId=(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
            $record=[pscustomobject]@{SchemaVersion=1;RunId=$runId;CampaignId=$script:ECManifest.CampaignId;Phase=$job.Phase;ComponentId=$job.ComponentId;ExecutionKind='DeterministicFixture';GenerativeCalls=0;LaneId=$job.LaneId;LaneType=$job.LaneType;ModelId='DeterministicController';RuntimeId='None';SceneId=$job.SceneId;ScenePath=$sceneInfo.Path;SceneSHA256=$sceneInfo.SHA256;PresetId=$job.PresetId;Scenario=[string]$job.Parameters.Scenario;RouteEvidence=$route;SourceVersion=[string]$sceneInfo.Scene.SourceVersion;Status=$(if($route.Passed){'Completed'}else{'CompletedWithWarnings'});SyntheticOnly=$true;RoleQualificationChanged=$false;SemanticStatus='PENDING_HUMAN_REVIEW';StartedAt=$job.StartedAt;CompletedAt=(Get-Date).ToString('o');HumanReview='Pending';RunnerSHA256=$script:ECRunnerHash;CreatedAt=(Get-Date).ToString('o')}
            $saved=Save-ECRunRecord -Record $record
            $job.RunId=$saved.RunId;$job.EvidencePath=$saved.EvidencePath;$job.CompletedAt=$saved.CompletedAt;$job.Status=$saved.Status
            $job.LastError=$(if($saved.Status -eq 'Completed'){''}else{'Synthetic route fixture failed.'})
            $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;RunId=$job.RunId;Status=$job.Status;EvidencePath=$job.EvidencePath;CompletedAt=$job.CompletedAt;Error=$job.LastError})
            Save-ECCampaignState -State $live
        }catch{$job.Status='HeldForRepair';$job.LastError=$_.Exception.Message;$job.CompletedAt=(Get-Date).ToString('o');Save-ECCampaignState -State $live}
    }
}
function Invoke-ECComponentPilots {
    param([switch]$RunTrack,[switch]$RunRoute)
    if($RunTrack){Invoke-ECLegacyPhase -Phase 'BM_TRACK_PILOT'}
    if($RunRoute){Invoke-ECRouteFixturePhase}
}
function Release-ECComponentDistillCandidate {
    param([ValidateSet('Phi-4-mini-instruct','Nemotron-3-Nano-4B')][string]$ModelId,[Parameter(Mandatory=$true)][string]$Rationale)
    if([string]::IsNullOrWhiteSpace($Rationale)){throw 'A human selection rationale is required.'}
    $state=Get-ECState
    $trackAll=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-TRACK-001' -and $_.SceneId -eq 'BM-TRACK-001'})
    if($trackAll.Count -ne 2 -or @($trackAll|Where-Object {$_.Status -notin @('Completed','CompletedWithWarnings') -or $_.ReviewStatus -eq 'Pending'}).Count -gt 0){throw 'Both TRACK candidates must complete and receive individual review before helper selection.'}
    $track=@($trackAll|Where-Object {$_.ModelId -eq $ModelId -and $_.Status -eq 'Completed' -and $_.ReviewStatus -eq 'APPROVE'})
    if($track.Count -ne 1){throw 'Selected helper must pass BM-TRACK and receive APPROVE.'}
    $role=Get-ECModelDefinition -ModelId $ModelId
    $roleEvidence=@($state.Jobs|Where-Object {$_.Phase -eq 'LEGACY_CORE' -and $_.ModelId -eq $ModelId -and $_.SceneId -eq [string]$role.PrimaryScene -and $_.Status -eq 'Completed' -and $_.ReviewStatus -eq 'APPROVE' -and $_.EvidencePath -and (Test-Path -LiteralPath $_.EvidencePath -PathType Leaf)})
    if($roleEvidence.Count -lt 1){throw ('Human-approved v0.5 primary-scene role evidence is required before selecting '+$ModelId+' as the distiller.')}
    $packetJobs=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_PACKET'})
    if($packetJobs.Count -ne 2){throw 'Expected exactly two held candidate packet lanes.'}
    $selected=@($packetJobs|Where-Object {$_.ModelId -eq $ModelId -and $_.Status -eq 'HeldForReview'})
    if($selected.Count -ne 1){throw 'Selected distiller is missing, already released, or not independently held.'}
    foreach($job in $packetJobs){if($job.ModelId -eq $ModelId){$job.Status='Queued';$job.HoldReason='Selected after BM-TRACK-001 human approval: '+$Rationale}else{$job.HoldReason='Not selected for BM-DISTILL-001; remains held. '+$Rationale}}
    if($null -eq $state.PSObject.Properties['ComponentReviews']){$state|Add-Member -NotePropertyName ComponentReviews -NotePropertyValue ([pscustomobject]@{})}
    $state.ComponentReviews|Add-Member -NotePropertyName BM_DISTILL_HELPER -NotePropertyValue ([pscustomobject]@{ModelId=$ModelId;Rationale=$Rationale;SelectedAt=(Get-Date).ToString('o')}) -Force
    Save-ECCampaignState -State $state
}
function Release-ECComponentDistillContinuation {
    $state=Get-ECState
    $reviews=Get-ECProperty -Object $state -Name 'ComponentReviews' -Default $null
    $selection=Get-ECProperty -Object $reviews -Name 'BM_DISTILL_HELPER' -Default $null
    if($null -eq $selection){throw 'No human-selected BM-DISTILL helper exists.'}
    $modelId=[string]$selection.ModelId
    $packetJob=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_PACKET' -and $_.ModelId -eq $modelId})|Select-Object -First 1
    if($null -eq $packetJob -or $packetJob.Status -ne 'Completed' -or $packetJob.ReviewStatus -ne 'APPROVE'){throw 'Selected packet must complete and receive APPROVE after deterministic and semantic review.'}
    $packet=Get-Content -LiteralPath $packetJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
    if($null -eq $packet.ComponentPacketValidation -or $packet.ComponentPacketValidation.Passed -ne $true){throw 'Selected packet deterministic gate did not pass.'}
    $pair=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_GEMMA_COMPARE'})
    if($pair.Count -ne 2 -or @($pair|Where-Object {$_.Status -ne 'HeldForReview'}).Count -gt 0){throw 'Expected two held direct/assisted Gemma arms.'}
    foreach($job in $pair){
        $job.Status='Queued';$job.DistillerRunId=[string]$packetJob.RunId;$job.DistillerModelId=$modelId
        $job.DistillerEvidencePath=[string]$packetJob.EvidencePath;$job.PacketSHA256=[string]$packet.ComponentPacketSHA256
        $job.HoldReason='Released after deterministic packet PASS and human semantic approval.'
    }
    $reviews|Add-Member -NotePropertyName BM_DISTILL_CONTINUATION_RELEASE -NotePropertyValue ([pscustomobject]@{ModelId=$modelId;PacketRunId=$packetJob.RunId;ReleasedAt=(Get-Date).ToString('o');ReviewPath=$packetJob.ReviewPath}) -Force
    Save-ECCampaignState -State $state
}
function Test-ECDistillPairContextFit {
    Assert-ECNoQwenRuntime
    $state=Get-ECState
    $pair=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_GEMMA_COMPARE' -and $_.Status -eq 'Queued'})
    if($pair.Count -ne 2){throw 'Both paired Gemma arms must be queued together.'}
    $direct=@($pair|Where-Object {$_.PresetId -eq 'GEMMA-DISTILL-DIRECT'})|Select-Object -First 1
    $assisted=@($pair|Where-Object {$_.PresetId -eq 'GEMMA-DISTILL-ASSISTED'})|Select-Object -First 1
    if($null -eq $direct -or $null -eq $assisted){throw 'Direct/assisted Gemma pair is incomplete.'}
    try{
        $model=Get-ECModelDefinition -ModelId 'Gemma-4-26B-A4B'
        $binding=Get-ECModelBinding -Model $model
        if(-not(Start-OrSwitchModel -TargetModelFile ([string]$binding.ModelFile) -Quiet -ContextSizeOverride 3072)){throw 'Runtime Manager could not load Gemma at exact 3072 context.'}
        $active=Get-LocalAIActiveModelContext -WorkspaceRoot $script:ECWorkspace -BaseUrl $script:ECBaseUrl -Port ([int]([uri]$script:ECBaseUrl).Port)
        if(-not [string]::Equals([string]$active.ModelFile,[string]$binding.ModelFile,[StringComparison]::OrdinalIgnoreCase)){throw 'Active Gemma model identity mismatch.'}
        $live=Get-LocalAIKoboldContextLimit -BaseUrl $script:ECBaseUrl
        if([int]$live -ne 3072){throw ('AppliedContextMismatch: expected 3072, found '+$live)}
        $resolved=Get-LocalAIModelGenerationProfile -WorkspaceRoot $script:ECWorkspace -ModelContext $active
        foreach($job in @($direct,$assisted)){
            $sceneInfo=Get-ECDistillContinuationSceneInfo -Job $job
            $plan=Get-ECContextPlan -ModelId ([string]$job.ModelId) -ModelFile ([string]$binding.ModelFile) -Profile $resolved.Profile -SceneInfo $sceneInfo -RequiredContextTokens 3072
            if([int]$plan.ContextTokens -ne 3072 -or [int]$plan.MaxTokens -ne 700){throw 'Exact paired context/output contract is not 3072/700.'}
            $job.ContextTokens=[int]$plan.ContextTokens;$job.ContextPlanHash=[string]$plan.PlanSHA256;$job.PromptTokens=[int]$plan.PromptTokens
        }
        Save-ECCampaignState -State $state
        Write-Host ('Context preflight passed: direct='+$direct.PromptTokens+'; assisted='+$assisted.PromptTokens+'; exact context 3072; output 700.') -ForegroundColor Green
        return $true
    }catch{
        $reason=$_.Exception.Message;$status='HeldForRepair'
        if($reason -match '(?i)ContextFitFailure|NoSafeContext|AppliedContextMismatch'){$status='HeldNoSafeContext'}
        foreach($job in @($direct,$assisted)){$job.Status=$status;$job.HoldReason='Paired comparison not dispatched: '+$reason;$job.CompletedAt=(Get-Date).ToString('o')}
        Save-ECCampaignState -State $state
        Write-Host ('Both comparison arms held; no Gemma generation dispatched. '+$reason) -ForegroundColor Yellow
        return $false
    }
}
function Invoke-ECComponentDistillPacket {Invoke-ECLegacyPhase -Phase 'BM_DISTILL_PACKET'}
function Invoke-ECComponentDistillComparison {
    if(-not(Test-ECDistillPairContextFit)){return}
    Invoke-ECLegacyPhase -Phase 'BM_DISTILL_GEMMA_COMPARE'
    $state=Get-ECState
    $pair=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_GEMMA_COMPARE'})
    $directJob=@($pair|Where-Object {$_.PresetId -eq 'GEMMA-DISTILL-DIRECT'})|Select-Object -First 1
    $assistedJob=@($pair|Where-Object {$_.PresetId -eq 'GEMMA-DISTILL-ASSISTED'})|Select-Object -First 1
    if($null -eq $directJob -or $null -eq $assistedJob -or $directJob.Status -notin @('Completed','CompletedWithWarnings') -or $assistedJob.Status -notin @('Completed','CompletedWithWarnings')){Write-Host 'Paired comparison incomplete; no outcome record created.' -ForegroundColor Yellow;return}
    $helperJob=@($state.Jobs|Where-Object {$_.RunId -eq [string]$directJob.DistillerRunId})|Select-Object -First 1
    if($null -eq $helperJob){throw 'Selected helper job is missing from campaign state.'}
    $helper=Get-Content -LiteralPath $helperJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
    $direct=Get-Content -LiteralPath $directJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
    $assisted=Get-Content -LiteralPath $assistedJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
    $metrics=Get-ECDistillComponentEconomyMetrics -HelperRecord $helper -DirectRecord $direct -AssistedRecord $assisted -ContextTokens 3072 -SafetyMarginTokens ([int]$script:ECManifest.ContextPlanner.SafetyMarginTokens)
    $runId=(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
    $record=[pscustomobject]@{
        SchemaVersion=1;RunId=$runId;CampaignId=$script:ECManifest.CampaignId;Phase='BM_DISTILL_COMPONENT_ECONOMY_OUTCOME'
        ComponentId='BM-DISTILL-001';ExecutionKind='PairedComparison'
        HelperModelId=$helper.ModelId;HelperRunId=$helper.RunId;HelperEvidencePath=$helper.EvidencePath
        DirectModelId=$direct.ModelId;DirectRunId=$direct.RunId;DirectEvidencePath=$direct.EvidencePath
        AssistedModelId=$assisted.ModelId;AssistedRunId=$assisted.RunId;AssistedEvidencePath=$assisted.EvidencePath
        GemmaProfileId=$direct.ModelProfileId;GemmaProfileSHA256=$direct.ModelProfileSHA256
        RuntimeId=$direct.RuntimeId;RuntimeSHA256=$direct.RuntimeSHA256
        SceneId='BM-DISTILL-CONTINUATION-001';SceneSHA256=$direct.SceneSHA256;ContextTokens=3072;RequestedMaxTokens=700
        ComponentEconomy=$metrics;FinalQualityDisposition='PENDING_HUMAN_REVIEW';ContextReliefDisposition=$metrics.ContextReliefDisposition
        WorkloadReliefDisposition='PENDING_HUMAN_REVIEW';ReviewStatus='PENDING_HUMAN_REVIEW'
        HelperOutput=$helper.VisibleOutput;DirectFinalOutput=$direct.VisibleOutput;AssistedFinalOutput=$assisted.VisibleOutput
        DirectDeterministicValidation=$direct.DeterministicFinalValidation;AssistedDeterministicValidation=$assisted.DeterministicFinalValidation
        HumanReview='Pending';RunnerSHA256=$script:ECRunnerHash;CreatedAt=(Get-Date).ToString('o')
    }
    $saved=Save-ECRunRecord -Record $record
    $reviews=Get-ECProperty -Object $state -Name 'ComponentReviews' -Default $null
    if($null -eq $reviews){$state|Add-Member -NotePropertyName ComponentReviews -NotePropertyValue ([pscustomobject]@{});$reviews=$state.ComponentReviews}
    $reviews|Add-Member -NotePropertyName BM_DISTILL_COMPARISON -NotePropertyValue ([pscustomobject]@{RunId=$saved.RunId;EvidencePath=$saved.EvidencePath;CreatedAt=$saved.CreatedAt;ReviewStatus='PENDING_HUMAN_REVIEW'}) -Force
    Save-ECCampaignState -State $state
    Write-Host ('BM-DISTILL paired outcome record: '+$saved.EvidencePath) -ForegroundColor Green
}
function Set-ECDistillOutcomeReview {
    param([string]$ComparisonRunId,
        [ValidateSet('NON_INFERIOR','IMPROVED','REGRESSED','FAILED')][string]$FinalQualityDisposition,
        [ValidateSet('YES','NO')][string]$UncertaintyRetention,
        [ValidateSet('PASS','PARTIAL','FAIL')][string]$HelperWorkCorrectness,
        [ValidateSet('YES','NO')][string]$DownstreamReDerivationRequired,
        [ValidateSet('YES','NO')][string]$DownstreamHelperWorkRepeated,
        [ValidateSet('CONTEXT_RELIEF_WIN','NO_CONTEXT_RELIEF','NOT_MATERIAL','PENDING')][string]$ContextReliefDisposition,
        [ValidateSet('WORKLOAD_RELIEF_WIN','NO_WORKLOAD_RELIEF','PENDING')][string]$WorkloadReliefDisposition,
        [ValidateRange(0,7)][int]$HardObligationCoverage,
        [ValidateRange(0,12)][int]$SourceIdCoverage,
        [ValidateRange(0,100000)][int]$RepairVerificationPromptTokens,
        [ValidateRange(0,100000)][int]$RepairVerificationCompletionTokens,
        [string]$Rationale)
    if([string]::IsNullOrWhiteSpace($Rationale)){throw 'Human outcome-review rationale is required.'}
    $state=Get-ECState
    $reviews=Get-ECProperty -Object $state -Name 'ComponentReviews' -Default $null
    $reference=Get-ECProperty -Object $reviews -Name 'BM_DISTILL_COMPARISON' -Default $null
    if($null -eq $reference -or [string]$reference.RunId -ne $ComparisonRunId -or -not(Test-Path -LiteralPath ([string]$reference.EvidencePath) -PathType Leaf)){throw 'BM-DISTILL comparison evidence identity mismatch.'}
    $comparison=Get-Content -LiteralPath ([string]$reference.EvidencePath) -Raw -Encoding UTF8|ConvertFrom-Json
    $metrics=$comparison.ComponentEconomy;$qualityPass=$FinalQualityDisposition -in @('NON_INFERIOR','IMPROVED')
    if($ContextReliefDisposition -eq 'CONTEXT_RELIEF_WIN' -and ([int]$metrics.DownstreamPromptTokensSaved -le 0 -or -not $qualityPass -or $HardObligationCoverage -ne 7 -or $SourceIdCoverage -ne 12 -or $UncertaintyRetention -ne 'YES')){throw 'CONTEXT_RELIEF_WIN requires positive prompt savings, non-inferior quality and complete obligations/provenance/uncertainties.'}
    if($WorkloadReliefDisposition -eq 'WORKLOAD_RELIEF_WIN' -and (-not $qualityPass -or $HardObligationCoverage -ne 7 -or $SourceIdCoverage -ne 12 -or $UncertaintyRetention -ne 'YES' -or $HelperWorkCorrectness -ne 'PASS' -or $DownstreamReDerivationRequired -ne 'NO' -or $DownstreamHelperWorkRepeated -ne 'NO')){throw 'WORKLOAD_RELIEF_WIN requires correct helper work, no repeat/re-derivation, full coverage and non-inferior quality.'}
    $qualityCost='NO_QUALITY_IMPROVEMENT_AT_ADDITIONAL_COST'
    if($FinalQualityDisposition -eq 'IMPROVED' -and ([int]$metrics.WholeRoutePromptTokensAssisted+[int]$metrics.WholeRouteCompletionTokensAssisted -gt [int]$metrics.WholeRoutePromptTokensDirect+[int]$metrics.WholeRouteCompletionTokensDirect)){$qualityCost='QUALITY_IMPROVEMENT_AT_ADDITIONAL_COST_NOT_EFFICIENCY'}
    $review=[pscustomobject]@{
        SchemaVersion=1;ComparisonRunId=$ComparisonRunId;ReviewedAt=(Get-Date).ToString('o');Reviewer='Local operator'
        FinalQualityDisposition=$FinalQualityDisposition;QualityCostDisposition=$qualityCost
        HardObligationCoverage=[pscustomobject]@{Required=7;Retained=$HardObligationCoverage}
        SourceIdCoverage=[pscustomobject]@{Required=12;Retained=$SourceIdCoverage};UncertaintyRetention=$UncertaintyRetention
        HelperWorkCorrectness=$HelperWorkCorrectness;DownstreamReDerivationRequired=$DownstreamReDerivationRequired
        DownstreamHelperWorkRepeated=$DownstreamHelperWorkRepeated
        RepairVerificationPromptTokens=$RepairVerificationPromptTokens;RepairVerificationCompletionTokens=$RepairVerificationCompletionTokens
        RepairAndVerificationTokens=$RepairVerificationPromptTokens+$RepairVerificationCompletionTokens
        ContextReliefDisposition=$ContextReliefDisposition;WorkloadReliefDisposition=$WorkloadReliefDisposition;Rationale=$Rationale
        WholeRoutePromptTokensDirect=$metrics.WholeRoutePromptTokensDirect
        WholeRoutePromptTokensAssisted=([int]$metrics.WholeRoutePromptTokensAssisted+$RepairVerificationPromptTokens)
        WholeRouteCompletionTokensDirect=$metrics.WholeRouteCompletionTokensDirect
        WholeRouteCompletionTokensAssisted=([int]$metrics.WholeRouteCompletionTokensAssisted+$RepairVerificationCompletionTokens)
    }
    $reviewPath=Join-Path $script:ECReviewRoot ($ComparisonRunId+'.component-economy-review.'+(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'.json')
    Write-ECJson -Object $review -Path $reviewPath -NoOverwrite
    $reviews|Add-Member -NotePropertyName BM_DISTILL_OUTCOME -NotePropertyValue ([pscustomobject]@{ComparisonRunId=$ComparisonRunId;ReviewPath=$reviewPath;FinalQualityDisposition=$FinalQualityDisposition;ContextReliefDisposition=$ContextReliefDisposition;WorkloadReliefDisposition=$WorkloadReliefDisposition;ReviewedAt=$review.ReviewedAt}) -Force
    Save-ECCampaignState -State $state
}

function Test-ECKestrelDirectDefinition {
    param($Definition,$ControlDefinition)
    $errors=New-Object System.Collections.ArrayList
    if([string]$Definition.Id -ne 'Pilot_Kestrel_GemmaDirect_v0170'){[void]$errors.Add('PipelineIdMismatch')}
    if($Definition.BenchmarkOnly -ne $true){[void]$errors.Add('BenchmarkOnlyRequired')}
    if([string]$Definition.ModelBinding -ne 'StageSpecificKoboldCppModels'){[void]$errors.Add('StageSpecificModelBindingRequired')}
    if([string]$Definition.DefaultInputFile -ne [string]$ControlDefinition.DefaultInputFile){[void]$errors.Add('SourceInputMismatch')}
    if((ConvertTo-Json -InputObject $Definition.ReferenceFiles -Depth 20 -Compress) -ne (ConvertTo-Json -InputObject $ControlDefinition.ReferenceFiles -Depth 20 -Compress)){[void]$errors.Add('AuthoritativeReferencesMismatch')}
    if([string]$Definition.CalculationPlanPath -ne [string]$ControlDefinition.CalculationPlanPath){[void]$errors.Add('CalculationPlanMismatch')}
    if(@($Definition.Stages).Count -ne 1){[void]$errors.Add('SingleStageRequired')}
    if(@($ControlDefinition.Stages).Count -lt 1){[void]$errors.Add('ControlFinalStageUnavailable');return [pscustomobject]@{Passed=$false;Errors=@($errors.ToArray())}}
    $controlFinal=@($ControlDefinition.Stages|Where-Object {$_.Id -eq [string]$ControlDefinition.FinalOutputStageId})|Select-Object -First 1
    $stage=@($Definition.Stages|Select-Object -First 1)[0]
    if([string]$Definition.FinalOutputStageId -ne [string]$stage.Id){[void]$errors.Add('FinalStageIdentityMismatch')}
    if([string]$stage.ModelProfileId -ne 'Gemma-4-26B-A4B'){[void]$errors.Add('GemmaProfileMismatch')}
    if([string]$stage.GenerationPreset -ne 'Creative-Exploratory' -or [string]$stage.GenerationPreset -ne [string]$controlFinal.GenerationPreset){[void]$errors.Add('GenerationPresetMismatch')}
    if([int]$stage.MaxTokens -ne 1500 -or [int]$stage.MaxTokens -ne [int]$controlFinal.MaxTokens){[void]$errors.Add('RequestedOutputMismatch')}
    if([int]$stage.MinimumOutputTokens -ne 800 -or [int]$stage.MinimumOutputTokens -ne [int]$controlFinal.MinimumOutputTokens){[void]$errors.Add('MinimumOutputMismatch')}
    if([string]$stage.OutputContract -cne [string]$controlFinal.OutputContract){[void]$errors.Add('FinalOutputContractMismatch')}
    if((ConvertTo-Json -InputObject $stage.OutputValidation -Depth 20 -Compress) -cne (ConvertTo-Json -InputObject $controlFinal.OutputValidation -Depth 20 -Compress)){[void]$errors.Add('FinalOutputValidationMismatch')}
    if([int]$Definition.ContextManager.RuntimeContextTokens -ne 4096){[void]$errors.Add('Exact4096ContextRequired')}
    if([int]$Definition.ContextManager.SafetyMarginTokens -ne 256 -or [int]$Definition.ContextManager.MinimumOutputTokens -ne 800 -or $Definition.ContextManager.NoOutputBudgetReduction -ne $true){[void]$errors.Add('StrictOutputBudgetPolicyMismatch')}
    if([string]$Definition.ContextManager.Mode -ne 'ExactTokenizerPreflight' -or $Definition.ContextManager.ExactTokenizerPreflight -ne $true){[void]$errors.Add('ExactTokenizerPreflightRequired')}
    $template=[string]$stage.UserPromptTemplate
    foreach($required in @('{{input}}','{{reference:kestrel_audit_facts}}','{{verified_calculations}}')){
        if(-not $template.Contains($required)){[void]$errors.Add(('Required source/calculation placeholder missing: '+$required))}
    }
    if($template -match '\{\{stage:|\{\{stage_validation:|\{\{previous_output\}\}'){[void]$errors.Add('PriorModelHandoffForbidden')}
    if([string]$Definition.BenchmarkLogging.DatasetName -ne 'Kestrel_Direct_Single_Gemma_v0170'){[void]$errors.Add('IndependentBenchmarkDatasetRequired')}
    return [pscustomobject]@{Passed=([bool]($errors.Count -eq 0));Errors=@($errors.ToArray())}
}
function Get-ECKestrelDirectReadiness {
    $definitionPath=Join-Path $script:ECWorkspace 'Config\Pipelines\Pilot_Kestrel_GemmaDirect_v0170.json'
    $controlPath=Join-Path $script:ECWorkspace 'Config\Pipelines\Pilot_Kestrel_GemmaControl_v0160.json'
    if(-not(Test-Path -LiteralPath $definitionPath -PathType Leaf)){throw 'Direct Gemma pipeline definition is missing.'}
    if(-not(Test-Path -LiteralPath $controlPath -PathType Leaf)){throw 'Matched Gemma control definition is missing.'}
    $definition=Get-Content -LiteralPath $definitionPath -Raw -Encoding UTF8|ConvertFrom-Json
    $control=Get-Content -LiteralPath $controlPath -Raw -Encoding UTF8|ConvertFrom-Json
    $contract=Test-ECKestrelDirectDefinition -Definition $definition -ControlDefinition $control
    if(-not $contract.Passed){throw ('Direct Gemma pipeline contract mismatch: '+(@($contract.Errors)-join ', '))}
    $inputPath=Join-Path $script:ECWorkspace ([string]$definition.DefaultInputFile)
    $factsPath=Join-Path $script:ECWorkspace ([string]$definition.ReferenceFiles.kestrel_audit_facts)
    $planPath=Join-Path $script:ECWorkspace ([string]$definition.CalculationPlanPath)
    foreach($required in @($inputPath,$factsPath,$planPath)){
        if(-not(Test-Path -LiteralPath $required -PathType Leaf)){throw ('Required original Kestrel input/facts/calculation-plan file is missing: '+$required)}
    }
    $null=Get-Content -LiteralPath $planPath -Raw -Encoding UTF8|ConvertFrom-Json
    return [pscustomobject]@{
        Definition=$definition;DefinitionPath=$definitionPath;DefinitionSHA256=(Get-ECSha256 -Path $definitionPath)
        InputPath=$inputPath;InputSHA256=(Get-ECSha256 -Path $inputPath)
        FactsPath=$factsPath;FactsSHA256=(Get-ECSha256 -Path $factsPath)
        CalculationPlanPath=$planPath;CalculationPlanSHA256=(Get-ECSha256 -Path $planPath)
        ContextTokens=4096;RequestedMaxTokens=1500;MinimumOutputTokens=800;SafetyMarginTokens=256
    }
}
function Release-ECKestrelDirectGemma {
    param([Parameter(Mandatory=$true)][string]$Rationale)
    if([string]::IsNullOrWhiteSpace($Rationale)){throw 'A written human release rationale is required.'}
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.ComponentId -eq 'KESTREL-DIRECT-GEMMA-001' -and $_.Phase -eq 'KESTREL_DIRECT_GEMMA'})
    if($jobs.Count -ne 1){throw 'Expected exactly one held direct Gemma Kestrel job.'}
    $job=$jobs[0]
    $generationCount=[int](Get-ECProperty -Object $job -Name 'GenerationCount' -Default 0)
    $mayHaveStarted=[bool](Get-ECProperty -Object $job -Name 'GenerationMayHaveStarted' -Default $false)
    if([string]$job.Status -notin @('HeldForReview','HeldNoSafeContext') -or $generationCount -gt 0 -or $mayHaveStarted){throw 'The comparator is one-shot and cannot be re-released after generation may have started.'}
    try{$ready=Get-ECKestrelDirectReadiness}catch{
        $job.Status='HeldForReview';$job.HoldReason='Required Kestrel source/facts/calculation-plan readiness remains blocked: '+$_.Exception.Message
        Save-ECCampaignState -State $state
        throw
    }
    $job.PipelineDefinitionSHA256=$ready.DefinitionSHA256;$job.SourceSHA256=$ready.InputSHA256
    $job.FactsSHA256=$ready.FactsSHA256;$job.CalculationPlanSHA256=$ready.CalculationPlanSHA256
    $job.ContextTokens=4096;$job.RequestedMaxTokens=1500;$job.MinimumOutputTokens=800;$job.SafetyMarginTokens=256
    $job.ReleaseRationale=$Rationale;$job.ReleasedAt=(Get-Date).ToString('o')
    $job.Status='Queued';$job.HoldReason='One direct Gemma run explicitly released. Strict 4096/1500/800/256 tokenizer gate; no auto-fallback or repeat.'
    Save-ECCampaignState -State $state
}
function Invoke-ECKestrelDirectGemma {
    Assert-ECNoQwenRuntime
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.ComponentId -eq 'KESTREL-DIRECT-GEMMA-001' -and $_.Phase -eq 'KESTREL_DIRECT_GEMMA'})
    if($jobs.Count -ne 1){throw 'Expected exactly one direct Gemma Kestrel job.'}
    $job=$jobs[0]
    if([string]$job.Status -ne 'Queued' -or [int](Get-ECProperty -Object $job -Name 'GenerationCount' -Default 0) -gt 0 -or [bool](Get-ECProperty -Object $job -Name 'GenerationMayHaveStarted' -Default $false)){throw 'Direct Gemma comparator is not released or has consumed its single permitted generation.'}
    $ready=Get-ECKestrelDirectReadiness
    foreach($check in @(
        [pscustomobject]@{Recorded=[string]$job.PipelineDefinitionSHA256;Current=[string]$ready.DefinitionSHA256;Name='pipeline definition'},
        [pscustomobject]@{Recorded=[string]$job.SourceSHA256;Current=[string]$ready.InputSHA256;Name='original source'},
        [pscustomobject]@{Recorded=[string]$job.FactsSHA256;Current=[string]$ready.FactsSHA256;Name='authoritative facts'},
        [pscustomobject]@{Recorded=[string]$job.CalculationPlanSHA256;Current=[string]$ready.CalculationPlanSHA256;Name='calculation plan'}
    )){
        if($check.Recorded -ne $check.Current){throw ('Kestrel '+$check.Name+' changed after release; no generation dispatched.')}
    }
    $runnerPath=Join-Path $script:ECWorkspace 'Launcher\Modules\PipelineRunner\run.ps1'
    if(-not(Test-Path -LiteralPath $runnerPath -PathType Leaf)){throw 'PipelineRunner module is missing.'}
    $ceiling=$null
    if(Test-Path -LiteralPath $script:ECCeilingPath -PathType Leaf){
        $ceiling=Start-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace -MaximumPerformancePercent ([int]$script:ECManifest.ExecutionPolicy.ProcessorMaximumPerformanceCeilingPercent)
    }
    $job.Status='Running';$job.Attempts=[int]$job.Attempts+1;$job.StartedAt=(Get-Date).ToString('o');Save-ECCampaignState -State $state
    try{
        $returned=@(& $runnerPath -WorkspaceRoot $script:ECWorkspace -ModuleRoot (Split-Path -Parent $runnerPath) -RunPipelineId ([string]$ready.Definition.Id) -RunBenchmarkCampaignId ([string]$script:ECManifest.KestrelDirectComparator.CampaignId) -RunBenchmarkConditionRole 'DirectGemma' -RunBenchmarkCampaignJobId ([string]$job.JobId) -RunBenchmarkReplicationIndex 1 -RunNonInteractiveBenchmark)
        $summary=@($returned|Where-Object {$null -ne $_ -and $null -ne $_.PSObject.Properties['RunJsonPath']}|Select-Object -Last 1)
        if($summary.Count -ne 1 -or -not(Test-Path -LiteralPath ([string]$summary[0].RunJsonPath) -PathType Leaf)){throw 'PipelineRunner returned no durable run archive.'}
        $runPath=[string]$summary[0].RunJsonPath
        $record=Get-Content -LiteralPath $runPath -Raw -Encoding UTF8|ConvertFrom-Json
        $stage=@($record.Stages|Where-Object {$_.Id -eq [string]$ready.Definition.FinalOutputStageId})|Select-Object -First 1
        if($null -eq $stage){throw 'Run archive does not contain its final Gemma stage.'}
        $valid=(
            [string]$record.Status -eq 'Completed' -and
            [string]$record.FinalOutputStageId -eq [string]$ready.Definition.FinalOutputStageId -and
            [string]$record.OutputValidationStatus -eq 'PASS' -and
            [string]$stage.Status -eq 'Completed' -and
            [string]$stage.FinishReason -eq 'stop' -and
            [int]$stage.RequestedMaxTokens -eq 1500 -and
            [int]$stage.AppliedMaxTokens -eq 1500 -and
            [int]$stage.ContextLimitTokens -eq 4096 -and
            [int]$stage.SafetyMarginTokens -eq 256 -and
            [int]$stage.MinimumOutputTokens -eq 800
        )
        $job.RunId=[string]$record.RunId;$job.EvidencePath=$runPath;$job.CompletedAt=(Get-Date).ToString('o')
        $job.PromptTokens=$stage.PromptTokens;$job.AppliedMaxTokens=$stage.AppliedMaxTokens
        $job.FinishReason=[string]$stage.FinishReason;$job.OutputValidationStatus=[string]$record.OutputValidationStatus
        $job.GenerationCount=1;$job.GenerationMayHaveStarted=$true
        $job.Status=if($valid){'Completed'}else{'CompletedWithWarnings'}
        if(-not $valid){$job.LastError='Run archived but strict context/output/finish/validation checks did not all pass. No repeat is authorized.'}
        $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{
            Attempt=$job.Attempts;RunId=$job.RunId;EvidencePath=$job.EvidencePath;Status=$job.Status
            PromptTokens=$job.PromptTokens;RequestedMaxTokens=$stage.RequestedMaxTokens;AppliedMaxTokens=$job.AppliedMaxTokens
            ContextTokens=$stage.ContextLimitTokens;SafetyMarginTokens=$stage.SafetyMarginTokens
            MinimumOutputTokens=$stage.MinimumOutputTokens;FinishReason=$job.FinishReason
            OutputValidationStatus=$job.OutputValidationStatus;CompletedAt=$job.CompletedAt;Error=$job.LastError
        })
        Save-ECCampaignState -State $state
    }catch{
        $message=$_.Exception.Message;$job.LastError=$message;$job.CompletedAt=(Get-Date).ToString('o')
        if($message -match '(?i)Strict benchmark budget rejected before dispatch|AppliedContextMismatch|No generation request was sent|Context preflight refused stage'){
            $job.Status='HeldNoSafeContext';$job.GenerationMayHaveStarted=$false
        }else{
            $job.Status='HeldForRepair';$job.GenerationMayHaveStarted=$true
        }
        if($job.GenerationMayHaveStarted){$job.GenerationCount=1}
        $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;Status=$job.Status;Error=$message;CompletedAt=$job.CompletedAt;GenerationMayHaveStarted=$job.GenerationMayHaveStarted})
        Save-ECCampaignState -State $state
        throw
    }finally{
        if($null -ne $ceiling){
            $restore=Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace
            Write-Host ('Direct Gemma temporary processor ceiling restore: '+$restore.Status+' | '+$restore.Message) -ForegroundColor Green
        }
    }
}

function Invoke-ECQwenPilot36 {Invoke-ECQwenPhase -Phase 'QWEN_PILOT_Q36'}
function Invoke-ECQwenPilot4 {Invoke-ECQwenPhase -Phase 'QWEN_PILOT_Q4'}
function Invoke-ECQwenFull36 {Invoke-ECQwenPhase -Phase 'QWEN_FULL_Q36'}
function Invoke-ECQwenFull4 {Invoke-ECQwenPhase -Phase 'QWEN_FULL_Q4'}

function Get-ECQwenSceneContextPlan {
    param($Runtime,$Scene)
    $countResult=Get-ECQwenTokenCount -Runtime $Runtime -Scene $Scene
    $plan=New-ECQwenSceneContextPlan -ModelId ([string]$Runtime.ModelId) -SceneId ([string]$Scene.BenchmarkId) -PromptTokens ([int]$countResult.Tokens) -MaxTokens ([int]$Scene.MaxTokens) -TemplateReserveTokens ([int]$script:ECManifest.ContextPlanner.PromptTemplateReserveTokens) -SafetyMarginTokens ([int]$script:ECManifest.ContextPlanner.SafetyMarginTokens) -SupportedContextTiers @($Runtime.SupportedContextTiers)
    $plan|Add-Member -NotePropertyName PreflightCountRoute -NotePropertyValue ([string]$countResult.Route)
    $plan|Add-Member -NotePropertyName PreflightRequest -NotePropertyValue $countResult.Request
    $plan|Add-Member -NotePropertyName PreflightRequestJSON -NotePropertyValue $countResult.RequestJSON
    $plan|Add-Member -NotePropertyName PreflightResponse -NotePropertyValue $countResult.Response
    $plan|Add-Member -NotePropertyName PreflightMeasuredAt -NotePropertyValue $countResult.CountedAt
    if([string]$Runtime.Kind -eq 'Qwen36'){
        $promptFingerprint=[string]$countResult.PromptInputFingerprintSHA256
        $renderContract=Get-ECQwenRenderContractFingerprint -TemplateIdentitySHA256 ([string]$Runtime.TemplateIdentitySHA256) -PromptInputFingerprintSHA256 $promptFingerprint
        $plan|Add-Member -NotePropertyName PromptInputFingerprintSHA256 -NotePropertyValue $promptFingerprint
        $plan|Add-Member -NotePropertyName TemplateIdentitySHA256 -NotePropertyValue ([string]$Runtime.TemplateIdentitySHA256)
        $plan|Add-Member -NotePropertyName RenderContractSHA256 -NotePropertyValue $renderContract
        $plan|Add-Member -NotePropertyName TemplateDeterminismStatus -NotePropertyValue ([string]$Runtime.TemplateDeterminismStatus)
        $plan|Add-Member -NotePropertyName RenderedPromptSHA256 -NotePropertyValue $null
        $plan|Add-Member -NotePropertyName RenderedPromptHashAvailable -NotePropertyValue $false
        $plan|Add-Member -NotePropertyName TemplateReserveInterpretation -NotePropertyValue 'Additional fixed campaign headroom after the runtime-reported rendered-prompt count.'
    }
    return $plan
}
function Invoke-ECQwenJob {
    param($Runtime,$Job,$SceneInfo)
    $scene=$SceneInfo.Scene
    $plan=Get-ECQwenSceneContextPlan -Runtime $Runtime -Scene $scene
    if([int]$plan.ContextTokens -ne [int]$Runtime.Context){
        $Runtime=Set-ECQwenRuntimeContext -Runtime $Runtime -ContextTokens ([int]$plan.ContextTokens)
        $plan=Get-ECQwenSceneContextPlan -Runtime $Runtime -Scene $scene
        if([int]$plan.ContextTokens -ne [int]$Runtime.Context){throw 'SharedRuntimeIdentityFailure: applied Qwen context differs from the post-restart per-scene plan.'}
    }else{
        $Runtime=Confirm-ECQwenRuntimeIdentityContext -Runtime $Runtime -ExpectedContextTokens ([int]$plan.ContextTokens)
    }
    $tokenCount=[int]$plan.TokenizerPromptTokens
    $reserve=[int]$plan.TemplateReserveTokens
    $safety=[int]$plan.SafetyMarginTokens
    $serializedPresetParameters=$Job.Parameters
    $requestBuild=$null
    if([string]$Runtime.Kind -eq 'Qwen36'){
        if([string]$plan.PreflightCountRoute -cne '/v1/messages/count_tokens'){
            throw 'ScenePreflightFailure: Qwen3.6 request is missing the exact RustingStrata messages count-token preflight.'
        }
        $requestBuild=New-ECQwenCompletionRequest -ApiModelId ([string]$Runtime.ApiModelId) -Scene $scene -PresetParameters $Job.Parameters
        $countBuild=[pscustomobject]@{Body=$plan.PreflightRequest}
        $messageParity=Test-ECQwenMessageParity -CountRequest $countBuild -CompletionRequest $requestBuild
        if(-not $messageParity.Passed){throw ('ScenePreflightFailure: count/generation normalized message contract mismatch: '+(@($messageParity.Errors)-join '; '))}
        $body=$requestBuild.Body
        $serializedPresetParameters=$requestBuild.SerializedParameters
        $requestJson=$requestBuild.RequestJson
    }else{
        $body=[ordered]@{
            model=[string]$Runtime.ApiModelId
            messages=@(@{role='system';content=[string]$scene.SystemPrompt},@{role='user';content=[string]$scene.UserPrompt})
            max_tokens=[int]$scene.MaxTokens
            stream=$false
        }
        foreach($p in $Job.Parameters.PSObject.Properties){$body[$p.Name]=$p.Value}
        $requestJson=ConvertTo-ECJson -Object $body
    }
    $start=Get-Date
    $response=Invoke-RestMethod -Uri ($Runtime.Api+'/v1/chat/completions') -Method Post -ContentType 'application/json' -Body $requestJson -TimeoutSec 3600
    $choice=@(Get-ECProperty -Object $response -Name 'choices' -Default @())|Select-Object -First 1
    if($null -eq $choice){throw 'Qwen completion returned no choice.'}
    $message=Get-ECProperty -Object $choice -Name 'message' -Default $null
    $visible=[string](Get-ECProperty -Object $message -Name 'content' -Default '')
    $trace=[string](Get-ECProperty -Object $message -Name 'reasoning_content' -Default '')
    $finish=[string](Get-ECProperty -Object $choice -Name 'finish_reason' -Default '')
    $usage=Get-ECProperty -Object $response -Name 'usage' -Default $null
    $actualPrompt=Get-ECProperty -Object $usage -Name 'prompt_tokens' -Default $null
    $completion=Get-ECProperty -Object $usage -Name 'completion_tokens' -Default $null
    $actualFit=$false
    $promptCountParityPassed=$false
    if([string]$Runtime.Kind -eq 'Qwen36'){
        if($null -ne $actualPrompt){
            $promptCountParityPassed=([int]$actualPrompt -eq $tokenCount)
            $actualFit=($promptCountParityPassed -and ([int]$actualPrompt+$reserve+[int]$scene.MaxTokens+$safety -le [int]$Runtime.Context))
        }
    }elseif($null -ne $actualPrompt){
        $actualFit=([int]$actualPrompt+[int]$scene.MaxTokens+$safety -le [int]$Runtime.Context)
    }
    $warnings=New-Object System.Collections.ArrayList
    if($finish -ne 'stop'){[void]$warnings.Add(('finish_reason is not stop: '+$finish))}
    if($null -eq $actualPrompt){[void]$warnings.Add('usage.prompt_tokens absent; preflight parity is unconfirmed.')}
    elseif([string]$Runtime.Kind -eq 'Qwen36' -and -not $promptCountParityPassed){[void]$warnings.Add(('PromptCountParityFailure: preflight input_tokens='+$tokenCount+'; generation usage.prompt_tokens='+[int]$actualPrompt))}
    elseif(-not $actualFit){[void]$warnings.Add('Actual rendered prompt plus unchanged output and configured reserves exceeds qualified context.')}
    if([string]::IsNullOrWhiteSpace($visible)){[void]$warnings.Add('Visible assistant content is empty.')}
    $status='Completed';if($warnings.Count -gt 0){$status='CompletedWithWarnings'}
    $generationSeconds=((Get-Date)-$start).TotalSeconds
    $pacingDecision=Get-LocalAIThermalPacingDecision -GenerationSeconds $generationSeconds -PromptTokens $(if($null -ne $actualPrompt){[int]$actualPrompt}else{[int]$tokenCount}) -CompletionTokens $(if($null -ne $completion){[int]$completion}else{0}) -ConsecutiveHeavyRuns $script:ECConsecutiveHeavyRuns -TelemetryStatus 'Unavailable_TimerFallback'
    if($pacingDecision.WorkloadClass -in @('Heavy','VeryHeavy')){$script:ECConsecutiveHeavyRuns++}else{$script:ECConsecutiveHeavyRuns=0}
    $pacingWait=Wait-LocalAIThermalPacing -Decision $pacingDecision -Label ($Job.ModelId+'/'+$Job.SceneId)
    $runId=(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
    $promptHash=Get-ECHashText -Text (([string]$scene.SystemPrompt)+[Environment]::NewLine+[string]$scene.UserPrompt)
    $requestSha=Get-ECHashText -Text $requestJson
    $preflightRoute=[string](Get-ECProperty -Object $plan -Name 'PreflightCountRoute' -Default '')
    $preflightRequest=Get-ECProperty -Object $plan -Name 'PreflightRequest' -Default $null
    $preflightRequestJson=[string](Get-ECProperty -Object $plan -Name 'PreflightRequestJSON' -Default '')
    $preflightResponse=Get-ECProperty -Object $plan -Name 'PreflightResponse' -Default $null
    $preflightMeasuredAt=[string](Get-ECProperty -Object $plan -Name 'PreflightMeasuredAt' -Default '')
    $templateIdentity=[string](Get-ECProperty -Object $plan -Name 'TemplateIdentitySHA256' -Default '')
    $runtimeBuildInfo=Get-ECProperty -Object $Runtime -Name 'RuntimeBuildInfo' -Default $null
    $runtimeBuildInfoSha=[string](Get-ECProperty -Object $Runtime -Name 'RuntimeBuildInfoSHA256' -Default '')
    $runtimeArguments=@(Get-ECProperty -Object $Runtime -Name 'RuntimeArguments' -Default @())
    $runtimeEnvironment=Get-ECProperty -Object $Runtime -Name 'RuntimeEnvironment' -Default $null
    $rendererMode=[string](Get-ECProperty -Object $Runtime -Name 'RendererMode' -Default '')
    $jinjaEnabled=Get-ECProperty -Object $Runtime -Name 'JinjaEnabled' -Default $null
    $chatTemplateOverride=[string](Get-ECProperty -Object $Runtime -Name 'ChatTemplateOverride' -Default '')
    $templateDeterminism=[string](Get-ECProperty -Object $plan -Name 'TemplateDeterminismStatus' -Default 'NotApplicable')
    $promptFingerprint=[string](Get-ECProperty -Object $plan -Name 'PromptInputFingerprintSHA256' -Default '')
    $renderContract=[string](Get-ECProperty -Object $plan -Name 'RenderContractSHA256' -Default '')
    $record=[pscustomobject]@{
        SchemaVersion=1;RunId=$runId;CampaignId=$script:ECManifest.CampaignId;ManifestSHA256=$script:ECManifestHash;Phase=$Job.Phase;LaneId=$Job.LaneId;LaneType=$Job.LaneType
        ModelId=$Job.ModelId;ModelSHA256=$Runtime.ModelSHA256;RuntimeId=$Runtime.RuntimeId;RuntimeSHA256=$Runtime.RuntimeSHA256;ApiModelId=$Runtime.ApiModelId
        SceneId=$Job.SceneId;ScenePath=$SceneInfo.Path;SceneSHA256=$SceneInfo.SHA256;PromptSHA256=$promptHash;SourcePromptSHA256=$promptHash
        PresetId=$Job.PresetId;PresetParameters=$Job.Parameters;RequestedPresetParameters=$Job.Parameters;SerializedRequestParameters=$serializedPresetParameters
        PresetApplicationStatus=$(if([string]$Runtime.Kind -eq 'Qwen36'){'DOCUMENTED_API_FIELDS_SERIALIZED'}else{'Request fields serialized; runtime effect not independently confirmed'})
        PresetRuntimeEffectStatus=$(if([string]$Runtime.Kind -eq 'Qwen36'){'NOT_ECHOED_BY_RUNTIME'}else{'NOT_INDEPENDENTLY_CONFIRMED'})
        Repetition=$Job.Repetition;ContextTokens=$Runtime.Context;ContextPlan=$plan
        TokenizerContentTokens=$tokenCount;PreflightInputTokens=$tokenCount;PreflightCountRoute=$preflightRoute;PreflightRequest=$preflightRequest;PreflightRequestJSON=$preflightRequestJson;PreflightResponse=$preflightResponse;PreflightMeasuredAt=$preflightMeasuredAt
        TemplateReserveTokens=$reserve;SafetyMarginTokens=$safety;RequiredContextTokens=$plan.RequiredTokens
        QualifiedContextTiers=@($plan.SupportedContextTiers);ApiContextTokens=$Runtime.ApiContextTokens;ApiIdentityVerifiedAt=$Runtime.ApiIdentityVerifiedAt
        ActualPromptTokens=$actualPrompt;PromptCountParityPassed=[bool]$promptCountParityPassed;RequestedMaxTokens=$scene.MaxTokens;CompletionTokens=$completion;ContextFitConfirmed=[bool]$actualFit
        Request=$body;RequestJSON=$requestJson;RequestSHA256=$requestSha;RequestContractSHA256=$requestSha;Response=$response
        TemplateIdentitySHA256=$templateIdentity
        RuntimeBuildInfo=$runtimeBuildInfo;RuntimeBuildInfoSHA256=$runtimeBuildInfoSha
        RuntimeArguments=$runtimeArguments;RuntimeEnvironment=$runtimeEnvironment
        RendererMode=$rendererMode;JinjaEnabled=$jinjaEnabled;ChatTemplateOverride=$chatTemplateOverride
        TemplateDeterminismStatus=$templateDeterminism
        PromptInputFingerprintSHA256=$promptFingerprint;RenderContractSHA256=$renderContract
        RenderedPromptSHA256=$null;RenderedPromptHashAvailable=$false
        VisibleOutput=$visible;ReasoningContent=$trace;ReasoningSource=$(if($trace){'API message reasoning_content field'}else{'NotPresent'})
        FinishReason=$finish;Status=$status;Warnings=@($warnings.ToArray());StartedAt=$start.ToString('o');CompletedAt=(Get-Date).ToString('o')
        DurationSeconds=[math]::Round($generationSeconds,2);ThermalPacing=$pacingDecision;PacingWait=$pacingWait;RunnerSHA256=$script:ECRunnerHash;HumanReview='Pending';CreatedAt=(Get-Date).ToString('o')
    }
    return (Save-ECRunRecord -Record $record)
}
function Invoke-ECQwenPhase {
    param([string]$Phase)
    $state=Get-ECState
    $queued=@($state.Jobs|Where-Object {$_.Phase -eq $Phase -and $_.Status -eq 'Queued'}|Sort-Object SceneId,PresetId,Repetition)
    if($Phase -eq 'QWEN_PILOT_Q36' -and $queued.Count -gt 0){
        $pilotModel=Get-ECQwenDefinition -ModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL'
        $queued=@(Get-ECQwenOrderedPilotJobs -Jobs $queued -Model $pilotModel -PilotDefinition $script:ECManifest.QwenPilot)
    }
    if($queued.Count -eq 0){Write-Host ('No queued Qwen jobs in '+$Phase+'.') -ForegroundColor Yellow;return}
    $models=@($queued|Select-Object -ExpandProperty ModelId -Unique)
    foreach($modelId in $models){
        $modelJobs=@($queued|Where-Object {$_.ModelId -eq $modelId})
        try{$runtime=Get-ECQwenRuntimeInfo -ModelId $modelId}catch{
            $failure=$_.Exception.Message
            $live=Get-ECState
            foreach($original in $modelJobs){
                $job=@($live.Jobs|Where-Object {$_.JobId -eq $original.JobId})|Select-Object -First 1
                if($null -ne $job -and $job.Status -eq 'Queued'){
                    $job.Status='HeldForRepair';$job.LastError=$failure
                    $job.HoldReason='Shared Qwen model/runtime gate failure before generation; this model lane is held.'
                    $job.CompletedAt=(Get-Date).ToString('o')
                    $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;Status='HeldForRepair';FailureScope='SharedRuntime';Error=$failure;CompletedAt=$job.CompletedAt;GenerationDispatched=$false})
                }
            }
            Save-ECCampaignState -State $live
            Write-Host ('Held all queued jobs for '+$modelId+'; Qwen runtime definition/gate failed before generation: '+$failure) -ForegroundColor Red
            continue
        }
        $ceiling=Start-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace -MaximumPerformancePercent ([int]$script:ECManifest.ExecutionPolicy.ProcessorMaximumPerformanceCeilingPercent)
        $previousRunId=''
        if(Test-Path -LiteralPath $runtime.StatePath -PathType Leaf){
            try{$previousRunId=[string](Get-Content -LiteralPath $runtime.StatePath -Raw -Encoding UTF8|ConvertFrom-Json).RunId}catch{}
        }
        try{
            try{
                Assert-ECNoKoboldRuntime
                $runtime=Start-ECQwenRuntime -Runtime $runtime -ContextTokens ([int]$runtime.Context)
            }catch{
                $startupFailure=$_.Exception.Message
                $live=Get-ECState
                foreach($original in $modelJobs){
                    $job=@($live.Jobs|Where-Object {$_.JobId -eq $original.JobId})|Select-Object -First 1
                    if($null -ne $job -and $job.Status -eq 'Queued'){
                        $job.Status='HeldForRepair';$job.LastError=$startupFailure
                        $job.HoldReason='Shared Qwen runtime startup/API identity/context verification failed; all jobs for this model are held.'
                        $job.CompletedAt=(Get-Date).ToString('o')
                        $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;Status='HeldForRepair';FailureScope='SharedRuntime';Error=$startupFailure;CompletedAt=$job.CompletedAt;GenerationDispatched=$false})
                    }
                }
                Save-ECCampaignState -State $live
                Write-Host ('Held all queued jobs for '+$modelId+' after runtime startup verification failed: '+$startupFailure) -ForegroundColor Red
                continue
            }
            foreach($original in $modelJobs){
                $live=Get-ECState
                $job=@($live.Jobs|Where-Object {$_.JobId -eq $original.JobId})|Select-Object -First 1
                if($null -eq $job -or $job.Status -ne 'Queued'){continue}
                $job.Status='Running';$job.Attempts=[int]$job.Attempts+1;$job.StartedAt=(Get-Date).ToString('o');Save-ECCampaignState -State $live
                try{
                    $sceneInfo=Get-ECScene -SceneId ([string]$job.SceneId)
                    $record=Invoke-ECQwenJob -Runtime $runtime -Job $job -SceneInfo $sceneInfo
                    $job.RunId=$record.RunId;$job.EvidencePath=$record.EvidencePath;$job.CompletedAt=$record.CompletedAt
                    if($record.Status -eq 'Completed'){$job.Status='Completed'}else{$job.Status='CompletedWithWarnings';$job.LastError=($record.Warnings -join '; ')}
                    $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;RunId=$job.RunId;Status=$job.Status;EvidencePath=$job.EvidencePath;CompletedAt=$job.CompletedAt;Error=$job.LastError})
                    Save-ECCampaignState -State $live
                    if($job.Status -eq 'CompletedWithWarnings'){
                        $warningScope='Scene'
                        if([string]$runtime.Kind -eq 'Qwen36' -and [bool]$record.PromptCountParityPassed){$warningScope='Job'}
                        $targets=Get-ECQwenHoldTargets -Jobs $live.Jobs -ModelId $modelId -SceneId ([string]$job.SceneId) -FailureScope $warningScope
                        foreach($sibling in $targets){$sibling.Status='HeldForRepair';$sibling.HoldReason=$(if($warningScope -eq 'Scene'){'Same-scene rendered-prompt preflight/parity failure; all four conditions for this scene are held.'}else{'This individual request completed with warnings; independent scene and preset lanes remain eligible.'})}
                        if($targets.Count -gt 0){Save-ECCampaignState -State $live}
                    }
                }catch{
                    $job.Status='HeldForRepair';$job.LastError=$_.Exception.Message;$job.CompletedAt=(Get-Date).ToString('o')
                    $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;Status='HeldForRepair';Error=$job.LastError;CompletedAt=$job.CompletedAt})
                    $failureScope='Scene'
                    if([string]$runtime.Kind -eq 'Qwen36'){$failureScope=Get-ECQwenFailureScope -Message $job.LastError}
                    $targets=Get-ECQwenHoldTargets -Jobs $live.Jobs -ModelId $modelId -SceneId ([string]$job.SceneId) -FailureScope $failureScope
                    foreach($dependent in $targets){
                        $dependent.Status='HeldForRepair'
                        if($failureScope -eq 'SharedRuntime'){$dependent.HoldReason='Shared Qwen runtime identity/context/ownership failure; all queued jobs for this model are held.'}
                        else{$dependent.HoldReason='Scene-local context/tokenizer/prompt/transport failure; unrelated scenes remain queued.'}
                    }
                    Save-ECCampaignState -State $live
                    Write-Host ('Held '+$job.LaneId+': '+$job.LastError) -ForegroundColor Red
                }
            }
        }finally{
            $newRunId=''
            $newPid=0
            if(Test-Path -LiteralPath $runtime.StatePath -PathType Leaf){
                try{$liveState=Get-Content -LiteralPath $runtime.StatePath -Raw -Encoding UTF8|ConvertFrom-Json;$newRunId=[string]$liveState.RunId;$newPid=[int]$liveState.ProcessId}catch{}
            }
            if($newPid -gt 0 -and $newRunId -ne $previousRunId){
                try{Stop-ECQwenRuntime -Runtime $runtime|Out-Null}catch{Write-Host ('CRITICAL: new Qwen run unload/stop cleanup not confirmed; owner state retained for recovery. '+$_.Exception.Message) -ForegroundColor Red}
            }
            try{$restore=Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace;Write-Host ('Processor ceiling restore: '+$restore.Status+' | '+$restore.Message) -ForegroundColor Green}
            catch{Write-Host ('CRITICAL: exact processor ceiling restore failed; recovery journal preserved: '+$_.Exception.Message) -ForegroundColor Red;throw}
        }
    }
}
function Release-ECQwenFullQueue {
    param([string]$ModelId,[string]$ReleaseUnit='')
    if($ModelId -like 'Qwen3.6*'){
        if([string]::IsNullOrWhiteSpace($ReleaseUnit)){
            $ReleaseUnit=Read-Host 'Release unit: BASELINE:BM-CHRON-001, BASELINE:BM-SYNTH-001, BASELINE:BM-WRITE-001, BASELINE:BM-SEMANTIC-001, PRESET-A, PRESET-B, or PRESET-C'
        }
        Release-ECQwen36PilotUnit -ReleaseUnit $ReleaseUnit
        return
    }
    $state=Get-ECState
    $model=Get-ECQwenDefinition -ModelId $ModelId
    $phase='QWEN_PILOT_Q4';if($ModelId -like 'Qwen3.6*'){$phase='QWEN_PILOT_Q36'}
    $pilot=@($state.Jobs|Where-Object {$_.Phase -eq $phase -and $_.Status -in @('Completed','CompletedWithWarnings')})
    if($pilot.Count -ne 7 -or @($pilot|Where-Object {$_.Status -ne 'Completed'}).Count -gt 0){throw 'All seven pilot jobs must complete without warnings before release.'}
    if(@($pilot|Where-Object {$_.ReviewStatus -ne 'APPROVE'}).Count -gt 0){throw 'Each of the seven pilot outputs must be individually reviewed and marked APPROVE in the review menu before full-queue release.'}
    $answer=Read-Host ('Review all seven pilot outputs for '+$ModelId+' and type APPROVE to create the 48-run matrix')
    if($answer -cne 'APPROVE'){Write-Host 'Full queue remains unreleased.' -ForegroundColor Yellow;return}
    if($null -eq $state.PilotReviews.PSObject.Properties[$ModelId]){$state.PilotReviews|Add-Member -NotePropertyName $ModelId -NotePropertyValue ([pscustomobject]@{Decision='APPROVE';ReviewedAt=(Get-Date).ToString('o');Reviewer='Local operator'})}
    else{$state.PilotReviews.$ModelId.Decision='APPROVE';$state.PilotReviews.$ModelId.ReviewedAt=(Get-Date).ToString('o')}
    $reuseCount=0
    foreach($scene in @($script:ECManifest.QwenScenes)){
        $pilotJob=@($pilot|Where-Object {$_.SceneId -eq $scene.BenchmarkId -and $_.LaneType -eq 'PilotBaseline'})|Select-Object -First 1
        $reuse=$null
        if($pilotJob -and (Test-Path -LiteralPath $pilotJob.EvidencePath -PathType Leaf)){
            $rec=Get-Content -LiteralPath $pilotJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
            $expectedRuntimeHash='';$expectedModelHash=''
            if($ModelId -like 'Qwen3.6*'){$gate=Get-Content -LiteralPath (Join-Path $script:ECWorkspace 'Launcher\State\Qwen36RustingStrata189Gate.json') -Raw -Encoding UTF8|ConvertFrom-Json;$expectedRuntimeHash=$gate.RuntimeSha256;$expectedModelHash=$gate.ModelSha256}
            else{$gate=Get-Content -LiteralPath (Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataGate.json') -Raw -Encoding UTF8|ConvertFrom-Json;$expectedRuntimeHash=$gate.Runtime.Sha256;$expectedModelHash=$gate.FirstShard.Sha256}
            $sceneNow=Get-ECScene -SceneId $scene.BenchmarkId
            $expectedPromptHash=Get-ECHashText -Text (([string]$sceneNow.Scene.SystemPrompt)+[Environment]::NewLine+[string]$sceneNow.Scene.UserPrompt)
            $expectedParameters=ConvertTo-ECJson -Object $model.BaselinePreset.Parameters
            $actualParameters=ConvertTo-ECJson -Object $rec.PresetParameters
            $exact=($rec.ModelId -eq $ModelId -and $rec.RuntimeSHA256 -eq $expectedRuntimeHash -and $rec.ModelSHA256 -eq $expectedModelHash -and $rec.SceneSHA256 -eq $sceneNow.SHA256 -and $rec.PromptSHA256 -eq $expectedPromptHash -and $rec.ContextTokens -eq 4096 -and $rec.RequestedMaxTokens -eq $scene.MaxTokens -and $rec.PresetId -eq $model.BaselinePreset.Id -and $actualParameters -eq $expectedParameters -and $rec.RunnerSHA256 -eq $script:ECRunnerHash -and $rec.FinishReason -eq 'stop' -and $rec.ContextFitConfirmed -eq $true -and -not [string]::IsNullOrWhiteSpace([string]$rec.ApiModelId) -and [string]$rec.Status -eq 'Completed')
            if($exact){$reuse=$rec}
        }
        $conditions=@([pscustomobject]@{Id=$model.BaselinePreset.Id;Parameters=$model.BaselinePreset.Parameters})+@($model.CompoundPresets)
        foreach($condition in $conditions){for($rep=1;$rep -le 3;$rep++){
            $job=New-ECJob -Phase $(if($ModelId -like 'Qwen3.6*'){'QWEN_FULL_Q36'}else{'QWEN_FULL_Q4'}) -ModelId $ModelId -SceneId $scene.BenchmarkId -PresetId $condition.Id -Parameters $condition.Parameters -Repetition $rep -LaneType 'FullMatrix'
            if($condition.Id -eq $model.BaselinePreset.Id -and $rep -eq 1 -and $null -ne $reuse){$job.Status='Completed';$job.RunId=$reuse.RunId;$job.EvidencePath=$reuse.EvidencePath;$job.ReuseFromPilotRunId=$reuse.RunId;$job.CompletedAt=(Get-Date).ToString('o');$job.HoldReason='Pilot baseline reused after exact model/runtime/scene/context/output/preset/runner checks.';$reuseCount++}
            $state.Jobs=@($state.Jobs)+@($job)
        }}
    }
    Save-ECCampaignState -State $state
    Write-Host ('Full Qwen matrix released. 48 cells; reused '+$reuseCount+' pilot baseline runs; additional generation count='+(48-$reuseCount)+'.') -ForegroundColor Green
}
function Invoke-ECLegacyCore {
    $state=Get-ECState
    $pending=@($state.Jobs|Where-Object {$_.Phase -eq 'LEGACY_CORE' -and $_.Status -eq 'Queued'})
    if($pending.Count -eq 0){Write-Host 'No queued legacy core jobs.' -ForegroundColor Yellow;return}
    Invoke-ECLegacyPhase -Phase 'LEGACY_CORE'
}
function Release-ECNemotronConditional {
    $state=Get-ECState
    $core=@($state.Jobs|Where-Object {$_.Phase -eq 'LEGACY_CORE' -and $_.ModelId -eq 'Nemotron-3-Nano-4B' -and $_.SceneId -eq 'BM-CHRON-001'})
    if($core.Count -ne 6 -or @($core|Where-Object {$_.Status -ne 'Completed' -or $_.ReviewStatus -ne 'APPROVE'}).Count -gt 0){throw 'All six Nemotron N1/N4 core outputs must complete and be individually reviewed APPROVE before conditional release.'}
    $n4=@($core|Where-Object {$_.PresetId -eq 'NEMO-N4-SPECB'})
    $n1=@($core|Where-Object {$_.PresetId -eq 'NEMO-N1-BASE'})
    if($n4.Count -ne 3 -or $n1.Count -ne 3){throw 'Expected three official N1 baseline and three N4 candidate core results.'}
    $jobs=@($state.Jobs|Where-Object {$_.Phase -eq 'NEMOTRON_CONDITIONAL' -and $_.Status -eq 'HeldForReview'})
    if($jobs.Count -ne 6){throw 'Conditional Nemotron batch not found or already released.'}
    $rationale=Read-Host 'Record why N4 is repeatably better than official N1 without a hard provenance/constraint failure'
    if([string]::IsNullOrWhiteSpace($rationale)){throw 'A human comparison rationale is required; conditional lane remains held.'}
    $answer=Read-Host 'Type RELEASE-NEMOTRON-CONDITIONAL to release six one-factor follow-ups'
    if($answer -cne 'RELEASE-NEMOTRON-CONDITIONAL'){return}
    foreach($job in $jobs){$job.Status='Queued';$job.HoldReason='Human-reviewed repeatable N4 advantage; rationale='+$rationale}
    if($null -eq $state.PSObject.Properties['ConditionalReleaseNotes']){$state|Add-Member -NotePropertyName ConditionalReleaseNotes -NotePropertyValue ([pscustomobject]@{})}
    $state.ConditionalReleaseNotes|Add-Member -NotePropertyName Nemotron -NotePropertyValue ([pscustomobject]@{Rationale=$rationale;ReleasedAt=(Get-Date).ToString('o');CoreRunIds=@($core|ForEach-Object {$_.RunId})}) -Force
    Save-ECCampaignState -State $state
}
function Release-ECWinnerCrossValidation {
    param([ValidateSet('Gemma-4-26B-A4B','Phi-4-mini-instruct')][string]$ModelId,[string]$WinnerPresetId)
    $model=Get-ECModelDefinition -ModelId $ModelId
    $allowed=@($model.PrimaryConditions|ForEach-Object {$_.Id})
    if($allowed -notcontains $WinnerPresetId){throw 'Selected winner is not one of the tested primary conditions.'}
    $stateBefore=Get-ECState
    $primary=@($stateBefore.Jobs|Where-Object {$_.ModelId -eq $ModelId -and $_.SceneId -eq $model.PrimaryScene})
    if($primary.Count -eq 0 -or @($primary|Where-Object {$_.Status -ne 'Completed' -or $_.ReviewStatus -ne 'APPROVE'}).Count -gt 0){throw 'Every primary-ladder output must complete and be individually reviewed APPROVE before selecting the winner.'}
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.ModelId -eq $ModelId -and $_.LaneType -eq 'WinnerCrossValidation' -and $_.Status -eq 'HeldForReview'})
    if($jobs.Count -ne 3){throw 'Expected exactly three held winner cross-validation requests.'}
    $winner=@($model.PrimaryConditions|Where-Object {$_.Id -eq $WinnerPresetId})|Select-Object -First 1
    foreach($job in $jobs){$job.PresetId=$WinnerPresetId;$job.Parameters=$winner.Parameters;$job.JobId=$job.Phase+'|'+$job.ModelId+'|'+$job.SceneId+'|'+$WinnerPresetId+'|R'+$job.Repetition;$job.Status='Queued';$job.HoldReason='Released after human winner selection: '+$WinnerPresetId}
    $state.WinnerSelections|Add-Member -NotePropertyName $ModelId -NotePropertyValue ([pscustomobject]@{WinnerPresetId=$WinnerPresetId;SelectedAt=(Get-Date).ToString('o')}) -Force
    Save-ECCampaignState -State $state
}
function Set-ECJobReview {
    param([string]$RunId,[ValidateSet('APPROVE','HOLD','REJECT')][string]$Decision,[string]$Comment='')
    $state=Get-ECState
    $job=@($state.Jobs|Where-Object {$_.RunId -eq $RunId})|Select-Object -First 1
    if($null -eq $job -or -not(Test-Path -LiteralPath $job.EvidencePath -PathType Leaf)){throw 'RunId/evidence file not found in campaign index.'}
    if([string]$job.Phase -eq 'BM_DISTILL_PACKET' -and $Decision -eq 'APPROVE'){
        $packet=Get-Content -LiteralPath $job.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
        if([string]$job.Status -ne 'Completed' -or $null -eq $packet.ComponentPacketValidation -or $packet.ComponentPacketValidation.Passed -ne $true){throw 'Packet approval requires completed generation and deterministic PASS.'}
        if([string]::IsNullOrWhiteSpace($Comment)){throw 'Human semantic-review comment is required for BM-DISTILL packet approval.'}
    }
    $reviewedAt=Get-Date
    $review=[pscustomobject]@{RunId=$RunId;Decision=$Decision;Comment=$Comment;ReviewedAt=$reviewedAt.ToString('o');Reviewer='Local operator'}
    $reviewPath=Join-Path $script:ECReviewRoot ($RunId+'.review.'+$reviewedAt.ToString('yyyyMMdd_HHmmss_fff')+'.json')
    Write-ECJson -Object $review -Path $reviewPath -NoOverwrite
    if($null -eq $job.PSObject.Properties['ReviewHistory']){$job|Add-Member -NotePropertyName ReviewHistory -NotePropertyValue @()}
    $job.ReviewHistory=@($job.ReviewHistory)+@($review)
    $job.ReviewStatus=$Decision;$job.ReviewPath=$reviewPath
    Save-ECCampaignState -State $state
}
function Resume-ECInterruptedJobs {
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.Status -eq 'Interrupted'})
    if($jobs.Count -eq 0){Write-Host 'No interrupted campaign jobs.' -ForegroundColor Yellow;return}
    $answer=Read-Host ('After checking the previous attempt/evidence, type RESUME to requeue '+$jobs.Count+' interrupted jobs')
    if($answer -cne 'RESUME'){return}
    foreach($job in $jobs){$job.Status='Queued';$job.HoldReason='Explicit RESUME after process interruption; previous attempt remains in AttemptHistory.'}
    Save-ECCampaignState -State $state
}
function Resume-ECHeldLane {
    param([string]$ModelId,[string]$SceneId)
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.ModelId -eq $ModelId -and $_.SceneId -eq $SceneId -and $_.Status -eq 'HeldForRepair'})
    if($jobs.Count -eq 0){Write-Host 'No held jobs found for that model/scene.' -ForegroundColor Yellow;return}
    $answer=Read-Host ('After repairing the cause and reviewing prior evidence, type RESUME to release '+$jobs.Count+' held jobs')
    if($answer -cne 'RESUME'){return}
    foreach($job in $jobs){$job.Status='Queued';$job.HoldReason='Manually resumed after repair; prior attempts remain in AttemptHistory.'}
    Save-ECCampaignState -State $state
}
function Invoke-ECQwen4TechnicalQualification {
    Assert-ECNoKoboldRuntime
    $ceiling=Start-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace -MaximumPerformancePercent ([int]$script:ECManifest.ExecutionPolicy.ProcessorMaximumPerformanceCeilingPercent)
    try{
        $model=Get-ECQwenDefinition -ModelId 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS'
        $life=Join-Path $script:ECQwenModuleRoot 'Qwen4RustingStrataLifecycle.ps1'
        if(-not(Test-Path -LiteralPath $life -PathType Leaf)){throw 'Qwen4 lifecycle adapter is missing.'}
        . $life
        $gatePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataGate.json'
        $statePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataServer.json'
        $null=Invoke-Qwen4TechnicalQualification -WorkspaceRoot $script:ECWorkspace -ModelDefinition $model -GatePath $gatePath -StatePath $statePath -RunRoot $script:ECRunRoot
        $state=Get-ECState
        foreach($job in @($state.Jobs|Where-Object {$_.Phase -eq 'QWEN_PILOT_Q4' -and $_.Status -eq 'HeldForRepair'})){$job.Status='Queued';$job.HoldReason='Technical Qwen4 exact-input/runtime/API/unload/stop qualification passed.'}
        Save-ECCampaignState -State $state
        Write-Host 'Qwen4 cleared for its seven-request semantic pilot only.' -ForegroundColor Green
    }finally{
        $restore=Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace
        Write-Host ('Qwen4 technical qualification processor ceiling restore: '+$restore.Status+' | '+$restore.Message) -ForegroundColor Green
    }
}
function Show-ECCampaignStatus {
    $state=Get-ECState
    Write-Host ''
    Write-Host 'INTEGRATED EXECUTION CAMPAIGN v0.5' -ForegroundColor Cyan
    Write-Host ('Manifest SHA-256: '+$script:ECManifestHash) -ForegroundColor DarkGray
    foreach($group in @($state.Jobs|Group-Object Phase)){
        $counts=@($group.Group|Group-Object Status|ForEach-Object {$_.Name+'='+$_.Count}) -join ', '
        Write-Host ($group.Name+': '+$counts)
    }
    Write-Host 'Qwen pilot reviews:'
    foreach($model in @($script:ECManifest.QwenModels)){
        $decision=Get-ECProperty -Object $state.PilotReviews -Name ([string]$model.ModelId) -Default $null
        $text='PENDING';if($null -ne $decision){$text=[string]$decision.Decision}
        Write-Host ('  '+$model.ModelId+': '+$text)
    }
    Write-Host ''
}
function Export-ECReviewPacket {
    $state=Get-ECState
    $records=@()
    foreach($job in @($state.Jobs|Where-Object {$_.EvidencePath -and (Test-Path -LiteralPath $_.EvidencePath -PathType Leaf)})){
        $run=Get-Content -LiteralPath $job.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
        $records+=@([pscustomobject]@{JobId=$job.JobId;RunId=$job.RunId;Phase=$job.Phase;ModelId=$job.ModelId;SceneId=$job.SceneId;PresetId=$job.PresetId;Repetition=$job.Repetition;Status=$job.Status;EvidencePath=$job.EvidencePath;VisibleOutput=$run.VisibleOutput;ReasoningContent=$run.ReasoningContent;Warnings=$run.Warnings})
    }
    $packet=[pscustomobject]@{CampaignId=$state.CampaignId;CreatedAt=(Get-Date).ToString('o');ManifestSHA256=$script:ECManifestHash;RunnerSHA256=$script:ECRunnerHash;PilotReviews=$state.PilotReviews;WinnerSelections=$state.WinnerSelections;ComponentReviews=(Get-ECProperty -Object $state -Name 'ComponentReviews' -Default $null);Runs=$records}
    $path=Join-Path $script:ECReviewRoot ('CampaignReview_'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.json')
    Write-ECJson -Object $packet -Path $path -NoOverwrite
    Write-Host ('Review packet created: '+$path) -ForegroundColor Green
    Start-Process -FilePath 'explorer.exe' -ArgumentList ('"'+$script:ECReviewRoot+'"')|Out-Null
}
function Get-ECRouteFixtureResult {
    param([ValidateSet('A','B')][string]$Scenario)
    $safety=512;$auditWindow=12288;$auditMaxOutput=768
    if($Scenario -eq 'A'){
        $inputTokens=11300;$requestedOutputTokens=640;$required=$inputTokens+$requestedOutputTokens+$safety
        $distillInput=11300;$distillMaxOutput=3072;$distillWindow=16384;$distillRequired=$distillInput+$distillMaxOutput+$safety
        $passed=($required -gt $auditWindow) -and ($distillRequired -le $distillWindow) -and ($requestedOutputTokens -le $auditMaxOutput)
        return [pscustomobject]@{Scenario='A';InputTokens=$inputTokens;RequestedOutputTokens=$requestedOutputTokens;SafetyMarginTokens=$safety;AuditContextWindow=$auditWindow;AuditRequiredTokens=$required;DirectAuditFits=$false;DistillerInputTokens=$distillInput;DistillerMaxOutputTokens=$distillMaxOutput;DistillerContextWindow=$distillWindow;DistillerRequiredTokens=$distillRequired;DistillerFits=($distillRequired -le $distillWindow);Route=@('DISTILL-4B','AUDIT-26B');Qualification='SyntheticOnly';Passed=[bool]$passed;Note='The distilled packet must be recounted before AUDIT-26B; no token count is assumed for its output.'}
    }
    $inputTokens=5500;$requestedOutputTokens=640;$required=$inputTokens+$requestedOutputTokens+$safety;$fits=$required -le $auditWindow
    return [pscustomobject]@{Scenario='B';InputTokens=$inputTokens;RequestedOutputTokens=$requestedOutputTokens;SafetyMarginTokens=$safety;AuditContextWindow=$auditWindow;AuditRequiredTokens=$required;DirectAuditFits=[bool]$fits;Route=@('AUDIT-26B');Qualification='SyntheticOnly';Passed=[bool]$fits;Note='Direct qualified auditor route; no distiller or writer is added.'}
}
function Invoke-ECRouteFixturePhase {
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.Phase -eq 'BM_ROUTE_FIXTURE' -and $_.Status -eq 'Queued'})
    if($jobs.Count -eq 0){Write-Host 'No queued BM-ROUTE-001 synthetic fixtures.' -ForegroundColor Yellow;return}
    $sceneInfo=Get-ECScene -SceneId 'BM-ROUTE-001'
    foreach($original in $jobs){
        $live=Get-ECState;$job=@($live.Jobs|Where-Object {$_.JobId -eq $original.JobId})|Select-Object -First 1
        if($null -eq $job -or $job.Status -ne 'Queued'){continue}
        $job.Status='Running';$job.Attempts=[int]$job.Attempts+1;$job.StartedAt=(Get-Date).ToString('o');Save-ECCampaignState -State $live
        try{
            $route=Get-ECRouteFixtureResult -Scenario ([string]$job.Parameters.Scenario)
            $runId=(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
            $record=[pscustomobject]@{SchemaVersion=1;RunId=$runId;CampaignId=$script:ECManifest.CampaignId;Phase=$job.Phase;ComponentId=$job.ComponentId;ExecutionKind='DeterministicFixture';GenerativeCalls=0;LaneId=$job.LaneId;LaneType=$job.LaneType;ModelId='DeterministicController';RuntimeId='None';SceneId=$job.SceneId;ScenePath=$sceneInfo.Path;SceneSHA256=$sceneInfo.SHA256;PresetId=$job.PresetId;Scenario=[string]$job.Parameters.Scenario;RouteEvidence=$route;SourceVersion=[string]$sceneInfo.Scene.SourceVersion;Status=$(if($route.Passed){'Completed'}else{'CompletedWithWarnings'});SyntheticOnly=$true;RoleQualificationChanged=$false;SemanticStatus='PENDING_HUMAN_REVIEW';StartedAt=$job.StartedAt;CompletedAt=(Get-Date).ToString('o');HumanReview='Pending';RunnerSHA256=$script:ECRunnerHash;CreatedAt=(Get-Date).ToString('o')}
            $saved=Save-ECRunRecord -Record $record
            $job.RunId=$saved.RunId;$job.EvidencePath=$saved.EvidencePath;$job.CompletedAt=$saved.CompletedAt;$job.Status=$saved.Status
            $job.LastError=$(if($saved.Status -eq 'Completed'){''}else{'Synthetic route fixture failed.'})
            $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;RunId=$job.RunId;Status=$job.Status;EvidencePath=$job.EvidencePath;CompletedAt=$job.CompletedAt;Error=$job.LastError})
            Save-ECCampaignState -State $live
        }catch{$job.Status='HeldForRepair';$job.LastError=$_.Exception.Message;$job.CompletedAt=(Get-Date).ToString('o');Save-ECCampaignState -State $live}
    }
}
function Invoke-ECComponentPilots {
    param([switch]$RunTrack,[switch]$RunRoute)
    if($RunTrack){Invoke-ECLegacyPhase -Phase 'BM_TRACK_PILOT'}
    if($RunRoute){Invoke-ECRouteFixturePhase}
}
function Release-ECComponentDistillCandidate {
    param([ValidateSet('Phi-4-mini-instruct','Nemotron-3-Nano-4B')][string]$ModelId,[Parameter(Mandatory=$true)][string]$Rationale)
    if([string]::IsNullOrWhiteSpace($Rationale)){throw 'A human selection rationale is required.'}
    $state=Get-ECState
    $trackAll=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-TRACK-001' -and $_.SceneId -eq 'BM-TRACK-001'})
    if($trackAll.Count -ne 2 -or @($trackAll|Where-Object {$_.Status -notin @('Completed','CompletedWithWarnings') -or $_.ReviewStatus -eq 'Pending'}).Count -gt 0){throw 'Both TRACK candidates must complete and receive individual review before helper selection.'}
    $track=@($trackAll|Where-Object {$_.ModelId -eq $ModelId -and $_.Status -eq 'Completed' -and $_.ReviewStatus -eq 'APPROVE'})
    if($track.Count -ne 1){throw 'Selected helper must pass BM-TRACK and receive APPROVE.'}
    $role=Get-ECModelDefinition -ModelId $ModelId
    $roleEvidence=@($state.Jobs|Where-Object {$_.Phase -eq 'LEGACY_CORE' -and $_.ModelId -eq $ModelId -and $_.SceneId -eq [string]$role.PrimaryScene -and $_.Status -eq 'Completed' -and $_.ReviewStatus -eq 'APPROVE' -and $_.EvidencePath -and (Test-Path -LiteralPath $_.EvidencePath -PathType Leaf)})
    if($roleEvidence.Count -lt 1){throw ('Human-approved v0.5 primary-scene role evidence is required before selecting '+$ModelId+' as the distiller.')}
    $packetJobs=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_PACKET'})
    if($packetJobs.Count -ne 2){throw 'Expected exactly two held candidate packet lanes.'}
    $selected=@($packetJobs|Where-Object {$_.ModelId -eq $ModelId -and $_.Status -eq 'HeldForReview'})
    if($selected.Count -ne 1){throw 'Selected distiller is missing, already released, or not independently held.'}
    foreach($job in $packetJobs){if($job.ModelId -eq $ModelId){$job.Status='Queued';$job.HoldReason='Selected after BM-TRACK-001 human approval: '+$Rationale}else{$job.HoldReason='Not selected for BM-DISTILL-001; remains held. '+$Rationale}}
    if($null -eq $state.PSObject.Properties['ComponentReviews']){$state|Add-Member -NotePropertyName ComponentReviews -NotePropertyValue ([pscustomobject]@{})}
    $state.ComponentReviews|Add-Member -NotePropertyName BM_DISTILL_HELPER -NotePropertyValue ([pscustomobject]@{ModelId=$ModelId;Rationale=$Rationale;SelectedAt=(Get-Date).ToString('o')}) -Force
    Save-ECCampaignState -State $state
}
function Release-ECComponentDistillContinuation {
    $state=Get-ECState
    $reviews=Get-ECProperty -Object $state -Name 'ComponentReviews' -Default $null
    $selection=Get-ECProperty -Object $reviews -Name 'BM_DISTILL_HELPER' -Default $null
    if($null -eq $selection){throw 'No human-selected BM-DISTILL helper exists.'}
    $modelId=[string]$selection.ModelId
    $packetJob=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_PACKET' -and $_.ModelId -eq $modelId})|Select-Object -First 1
    if($null -eq $packetJob -or $packetJob.Status -ne 'Completed' -or $packetJob.ReviewStatus -ne 'APPROVE'){throw 'Selected packet must complete and receive APPROVE after deterministic and semantic review.'}
    $packet=Get-Content -LiteralPath $packetJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
    if($null -eq $packet.ComponentPacketValidation -or $packet.ComponentPacketValidation.Passed -ne $true){throw 'Selected packet deterministic gate did not pass.'}
    $pair=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_GEMMA_COMPARE'})
    if($pair.Count -ne 2 -or @($pair|Where-Object {$_.Status -ne 'HeldForReview'}).Count -gt 0){throw 'Expected two held direct/assisted Gemma arms.'}
    foreach($job in $pair){
        $job.Status='Queued';$job.DistillerRunId=[string]$packetJob.RunId;$job.DistillerModelId=$modelId
        $job.DistillerEvidencePath=[string]$packetJob.EvidencePath;$job.PacketSHA256=[string]$packet.ComponentPacketSHA256
        $job.HoldReason='Released after deterministic packet PASS and human semantic approval.'
    }
    $reviews|Add-Member -NotePropertyName BM_DISTILL_CONTINUATION_RELEASE -NotePropertyValue ([pscustomobject]@{ModelId=$modelId;PacketRunId=$packetJob.RunId;ReleasedAt=(Get-Date).ToString('o');ReviewPath=$packetJob.ReviewPath}) -Force
    Save-ECCampaignState -State $state
}
function Test-ECDistillPairContextFit {
    Assert-ECNoQwenRuntime
    $state=Get-ECState
    $pair=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_GEMMA_COMPARE' -and $_.Status -eq 'Queued'})
    if($pair.Count -ne 2){throw 'Both paired Gemma arms must be queued together.'}
    $direct=@($pair|Where-Object {$_.PresetId -eq 'GEMMA-DISTILL-DIRECT'})|Select-Object -First 1
    $assisted=@($pair|Where-Object {$_.PresetId -eq 'GEMMA-DISTILL-ASSISTED'})|Select-Object -First 1
    if($null -eq $direct -or $null -eq $assisted){throw 'Direct/assisted Gemma pair is incomplete.'}
    try{
        $model=Get-ECModelDefinition -ModelId 'Gemma-4-26B-A4B'
        $binding=Get-ECModelBinding -Model $model
        if(-not(Start-OrSwitchModel -TargetModelFile ([string]$binding.ModelFile) -Quiet -ContextSizeOverride 3072)){throw 'Runtime Manager could not load Gemma at exact 3072 context.'}
        $active=Get-LocalAIActiveModelContext -WorkspaceRoot $script:ECWorkspace -BaseUrl $script:ECBaseUrl -Port ([int]([uri]$script:ECBaseUrl).Port)
        if(-not [string]::Equals([string]$active.ModelFile,[string]$binding.ModelFile,[StringComparison]::OrdinalIgnoreCase)){throw 'Active Gemma model identity mismatch.'}
        $live=Get-LocalAIKoboldContextLimit -BaseUrl $script:ECBaseUrl
        if([int]$live -ne 3072){throw ('AppliedContextMismatch: expected 3072, found '+$live)}
        $resolved=Get-LocalAIModelGenerationProfile -WorkspaceRoot $script:ECWorkspace -ModelContext $active
        foreach($job in @($direct,$assisted)){
            $sceneInfo=Get-ECDistillContinuationSceneInfo -Job $job
            $plan=Get-ECContextPlan -ModelId ([string]$job.ModelId) -ModelFile ([string]$binding.ModelFile) -Profile $resolved.Profile -SceneInfo $sceneInfo -RequiredContextTokens 3072
            if([int]$plan.ContextTokens -ne 3072 -or [int]$plan.MaxTokens -ne 700){throw 'Exact paired context/output contract is not 3072/700.'}
            $job.ContextTokens=[int]$plan.ContextTokens;$job.ContextPlanHash=[string]$plan.PlanSHA256;$job.PromptTokens=[int]$plan.PromptTokens
        }
        Save-ECCampaignState -State $state
        Write-Host ('Context preflight passed: direct='+$direct.PromptTokens+'; assisted='+$assisted.PromptTokens+'; exact context 3072; output 700.') -ForegroundColor Green
        return $true
    }catch{
        $reason=$_.Exception.Message;$status='HeldForRepair'
        if($reason -match '(?i)ContextFitFailure|NoSafeContext|AppliedContextMismatch'){$status='HeldNoSafeContext'}
        foreach($job in @($direct,$assisted)){$job.Status=$status;$job.HoldReason='Paired comparison not dispatched: '+$reason;$job.CompletedAt=(Get-Date).ToString('o')}
        Save-ECCampaignState -State $state
        Write-Host ('Both comparison arms held; no Gemma generation dispatched. '+$reason) -ForegroundColor Yellow
        return $false
    }
}
function Invoke-ECComponentDistillPacket {Invoke-ECLegacyPhase -Phase 'BM_DISTILL_PACKET'}
function Invoke-ECComponentDistillComparison {
    if(-not(Test-ECDistillPairContextFit)){return}
    Invoke-ECLegacyPhase -Phase 'BM_DISTILL_GEMMA_COMPARE'
    $state=Get-ECState
    $pair=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_GEMMA_COMPARE'})
    $directJob=@($pair|Where-Object {$_.PresetId -eq 'GEMMA-DISTILL-DIRECT'})|Select-Object -First 1
    $assistedJob=@($pair|Where-Object {$_.PresetId -eq 'GEMMA-DISTILL-ASSISTED'})|Select-Object -First 1
    if($null -eq $directJob -or $null -eq $assistedJob -or $directJob.Status -notin @('Completed','CompletedWithWarnings') -or $assistedJob.Status -notin @('Completed','CompletedWithWarnings')){Write-Host 'Paired comparison incomplete; no outcome record created.' -ForegroundColor Yellow;return}
    $helperJob=@($state.Jobs|Where-Object {$_.RunId -eq [string]$directJob.DistillerRunId})|Select-Object -First 1
    if($null -eq $helperJob){throw 'Selected helper job is missing from campaign state.'}
    $helper=Get-Content -LiteralPath $helperJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
    $direct=Get-Content -LiteralPath $directJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
    $assisted=Get-Content -LiteralPath $assistedJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
    $metrics=Get-ECDistillComponentEconomyMetrics -HelperRecord $helper -DirectRecord $direct -AssistedRecord $assisted -ContextTokens 3072 -SafetyMarginTokens ([int]$script:ECManifest.ContextPlanner.SafetyMarginTokens)
    $runId=(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
    $record=[pscustomobject]@{
        SchemaVersion=1;RunId=$runId;CampaignId=$script:ECManifest.CampaignId;Phase='BM_DISTILL_COMPONENT_ECONOMY_OUTCOME'
        ComponentId='BM-DISTILL-001';ExecutionKind='PairedComparison'
        HelperModelId=$helper.ModelId;HelperRunId=$helper.RunId;HelperEvidencePath=$helper.EvidencePath
        DirectModelId=$direct.ModelId;DirectRunId=$direct.RunId;DirectEvidencePath=$direct.EvidencePath
        AssistedModelId=$assisted.ModelId;AssistedRunId=$assisted.RunId;AssistedEvidencePath=$assisted.EvidencePath
        GemmaProfileId=$direct.ModelProfileId;GemmaProfileSHA256=$direct.ModelProfileSHA256
        RuntimeId=$direct.RuntimeId;RuntimeSHA256=$direct.RuntimeSHA256
        SceneId='BM-DISTILL-CONTINUATION-001';SceneSHA256=$direct.SceneSHA256;ContextTokens=3072;RequestedMaxTokens=700
        ComponentEconomy=$metrics;FinalQualityDisposition='PENDING_HUMAN_REVIEW';ContextReliefDisposition=$metrics.ContextReliefDisposition
        WorkloadReliefDisposition='PENDING_HUMAN_REVIEW';ReviewStatus='PENDING_HUMAN_REVIEW'
        HelperOutput=$helper.VisibleOutput;DirectFinalOutput=$direct.VisibleOutput;AssistedFinalOutput=$assisted.VisibleOutput
        DirectDeterministicValidation=$direct.DeterministicFinalValidation;AssistedDeterministicValidation=$assisted.DeterministicFinalValidation
        HumanReview='Pending';RunnerSHA256=$script:ECRunnerHash;CreatedAt=(Get-Date).ToString('o')
    }
    $saved=Save-ECRunRecord -Record $record
    $reviews=Get-ECProperty -Object $state -Name 'ComponentReviews' -Default $null
    if($null -eq $reviews){$state|Add-Member -NotePropertyName ComponentReviews -NotePropertyValue ([pscustomobject]@{});$reviews=$state.ComponentReviews}
    $reviews|Add-Member -NotePropertyName BM_DISTILL_COMPARISON -NotePropertyValue ([pscustomobject]@{RunId=$saved.RunId;EvidencePath=$saved.EvidencePath;CreatedAt=$saved.CreatedAt;ReviewStatus='PENDING_HUMAN_REVIEW'}) -Force
    Save-ECCampaignState -State $state
    Write-Host ('BM-DISTILL paired outcome record: '+$saved.EvidencePath) -ForegroundColor Green
}
function Set-ECDistillOutcomeReview {
    param([string]$ComparisonRunId,
        [ValidateSet('NON_INFERIOR','IMPROVED','REGRESSED','FAILED')][string]$FinalQualityDisposition,
        [ValidateSet('YES','NO')][string]$UncertaintyRetention,
        [ValidateSet('PASS','PARTIAL','FAIL')][string]$HelperWorkCorrectness,
        [ValidateSet('YES','NO')][string]$DownstreamReDerivationRequired,
        [ValidateSet('YES','NO')][string]$DownstreamHelperWorkRepeated,
        [ValidateSet('CONTEXT_RELIEF_WIN','NO_CONTEXT_RELIEF','NOT_MATERIAL','PENDING')][string]$ContextReliefDisposition,
        [ValidateSet('WORKLOAD_RELIEF_WIN','NO_WORKLOAD_RELIEF','PENDING')][string]$WorkloadReliefDisposition,
        [ValidateRange(0,7)][int]$HardObligationCoverage,
        [ValidateRange(0,12)][int]$SourceIdCoverage,
        [ValidateRange(0,100000)][int]$RepairVerificationPromptTokens,
        [ValidateRange(0,100000)][int]$RepairVerificationCompletionTokens,
        [string]$Rationale)
    if([string]::IsNullOrWhiteSpace($Rationale)){throw 'Human outcome-review rationale is required.'}
    $state=Get-ECState
    $reviews=Get-ECProperty -Object $state -Name 'ComponentReviews' -Default $null
    $reference=Get-ECProperty -Object $reviews -Name 'BM_DISTILL_COMPARISON' -Default $null
    if($null -eq $reference -or [string]$reference.RunId -ne $ComparisonRunId -or -not(Test-Path -LiteralPath ([string]$reference.EvidencePath) -PathType Leaf)){throw 'BM-DISTILL comparison evidence identity mismatch.'}
    $comparison=Get-Content -LiteralPath ([string]$reference.EvidencePath) -Raw -Encoding UTF8|ConvertFrom-Json
    $metrics=$comparison.ComponentEconomy;$qualityPass=$FinalQualityDisposition -in @('NON_INFERIOR','IMPROVED')
    if($ContextReliefDisposition -eq 'CONTEXT_RELIEF_WIN' -and ([int]$metrics.DownstreamPromptTokensSaved -le 0 -or -not $qualityPass -or $HardObligationCoverage -ne 7 -or $SourceIdCoverage -ne 12 -or $UncertaintyRetention -ne 'YES')){throw 'CONTEXT_RELIEF_WIN requires positive prompt savings, non-inferior quality and complete obligations/provenance/uncertainties.'}
    if($WorkloadReliefDisposition -eq 'WORKLOAD_RELIEF_WIN' -and (-not $qualityPass -or $HardObligationCoverage -ne 7 -or $SourceIdCoverage -ne 12 -or $UncertaintyRetention -ne 'YES' -or $HelperWorkCorrectness -ne 'PASS' -or $DownstreamReDerivationRequired -ne 'NO' -or $DownstreamHelperWorkRepeated -ne 'NO')){throw 'WORKLOAD_RELIEF_WIN requires correct helper work, no repeat/re-derivation, full coverage and non-inferior quality.'}
    $qualityCost='NO_QUALITY_IMPROVEMENT_AT_ADDITIONAL_COST'
    if($FinalQualityDisposition -eq 'IMPROVED' -and ([int]$metrics.WholeRoutePromptTokensAssisted+[int]$metrics.WholeRouteCompletionTokensAssisted -gt [int]$metrics.WholeRoutePromptTokensDirect+[int]$metrics.WholeRouteCompletionTokensDirect)){$qualityCost='QUALITY_IMPROVEMENT_AT_ADDITIONAL_COST_NOT_EFFICIENCY'}
    $review=[pscustomobject]@{
        SchemaVersion=1;ComparisonRunId=$ComparisonRunId;ReviewedAt=(Get-Date).ToString('o');Reviewer='Local operator'
        FinalQualityDisposition=$FinalQualityDisposition;QualityCostDisposition=$qualityCost
        HardObligationCoverage=[pscustomobject]@{Required=7;Retained=$HardObligationCoverage}
        SourceIdCoverage=[pscustomobject]@{Required=12;Retained=$SourceIdCoverage};UncertaintyRetention=$UncertaintyRetention
        HelperWorkCorrectness=$HelperWorkCorrectness;DownstreamReDerivationRequired=$DownstreamReDerivationRequired
        DownstreamHelperWorkRepeated=$DownstreamHelperWorkRepeated
        RepairVerificationPromptTokens=$RepairVerificationPromptTokens;RepairVerificationCompletionTokens=$RepairVerificationCompletionTokens
        RepairAndVerificationTokens=$RepairVerificationPromptTokens+$RepairVerificationCompletionTokens
        ContextReliefDisposition=$ContextReliefDisposition;WorkloadReliefDisposition=$WorkloadReliefDisposition;Rationale=$Rationale
        WholeRoutePromptTokensDirect=$metrics.WholeRoutePromptTokensDirect
        WholeRoutePromptTokensAssisted=([int]$metrics.WholeRoutePromptTokensAssisted+$RepairVerificationPromptTokens)
        WholeRouteCompletionTokensDirect=$metrics.WholeRouteCompletionTokensDirect
        WholeRouteCompletionTokensAssisted=([int]$metrics.WholeRouteCompletionTokensAssisted+$RepairVerificationCompletionTokens)
    }
    $reviewPath=Join-Path $script:ECReviewRoot ($ComparisonRunId+'.component-economy-review.'+(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'.json')
    Write-ECJson -Object $review -Path $reviewPath -NoOverwrite
    $reviews|Add-Member -NotePropertyName BM_DISTILL_OUTCOME -NotePropertyValue ([pscustomobject]@{ComparisonRunId=$ComparisonRunId;ReviewPath=$reviewPath;FinalQualityDisposition=$FinalQualityDisposition;ContextReliefDisposition=$ContextReliefDisposition;WorkloadReliefDisposition=$WorkloadReliefDisposition;ReviewedAt=$review.ReviewedAt}) -Force
    Save-ECCampaignState -State $state
}

function Test-ECKestrelDirectDefinition {
    param($Definition,$ControlDefinition)
    $errors=New-Object System.Collections.ArrayList
    if([string]$Definition.Id -ne 'Pilot_Kestrel_GemmaDirect_v0170'){[void]$errors.Add('PipelineIdMismatch')}
    if($Definition.BenchmarkOnly -ne $true){[void]$errors.Add('BenchmarkOnlyRequired')}
    if([string]$Definition.ModelBinding -ne 'StageSpecificKoboldCppModels'){[void]$errors.Add('StageSpecificModelBindingRequired')}
    if([string]$Definition.DefaultInputFile -ne [string]$ControlDefinition.DefaultInputFile){[void]$errors.Add('SourceInputMismatch')}
    if((ConvertTo-Json -InputObject $Definition.ReferenceFiles -Depth 20 -Compress) -ne (ConvertTo-Json -InputObject $ControlDefinition.ReferenceFiles -Depth 20 -Compress)){[void]$errors.Add('AuthoritativeReferencesMismatch')}
    if([string]$Definition.CalculationPlanPath -ne [string]$ControlDefinition.CalculationPlanPath){[void]$errors.Add('CalculationPlanMismatch')}
    if(@($Definition.Stages).Count -ne 1){[void]$errors.Add('SingleStageRequired')}
    if(@($ControlDefinition.Stages).Count -lt 1){[void]$errors.Add('ControlFinalStageUnavailable');return [pscustomobject]@{Passed=$false;Errors=@($errors.ToArray())}}
    $controlFinal=@($ControlDefinition.Stages|Where-Object {$_.Id -eq [string]$ControlDefinition.FinalOutputStageId})|Select-Object -First 1
    $stage=@($Definition.Stages|Select-Object -First 1)[0]
    if([string]$Definition.FinalOutputStageId -ne [string]$stage.Id){[void]$errors.Add('FinalStageIdentityMismatch')}
    if([string]$stage.ModelProfileId -ne 'Gemma-4-26B-A4B'){[void]$errors.Add('GemmaProfileMismatch')}
    if([string]$stage.GenerationPreset -ne 'Creative-Exploratory' -or [string]$stage.GenerationPreset -ne [string]$controlFinal.GenerationPreset){[void]$errors.Add('GenerationPresetMismatch')}
    if([int]$stage.MaxTokens -ne 1500 -or [int]$stage.MaxTokens -ne [int]$controlFinal.MaxTokens){[void]$errors.Add('RequestedOutputMismatch')}
    if([int]$stage.MinimumOutputTokens -ne 800 -or [int]$stage.MinimumOutputTokens -ne [int]$controlFinal.MinimumOutputTokens){[void]$errors.Add('MinimumOutputMismatch')}
    if([string]$stage.OutputContract -cne [string]$controlFinal.OutputContract){[void]$errors.Add('FinalOutputContractMismatch')}
    if((ConvertTo-Json -InputObject $stage.OutputValidation -Depth 20 -Compress) -cne (ConvertTo-Json -InputObject $controlFinal.OutputValidation -Depth 20 -Compress)){[void]$errors.Add('FinalOutputValidationMismatch')}
    if([int]$Definition.ContextManager.RuntimeContextTokens -ne 4096){[void]$errors.Add('Exact4096ContextRequired')}
    if([int]$Definition.ContextManager.SafetyMarginTokens -ne 256 -or [int]$Definition.ContextManager.MinimumOutputTokens -ne 800 -or $Definition.ContextManager.NoOutputBudgetReduction -ne $true){[void]$errors.Add('StrictOutputBudgetPolicyMismatch')}
    if([string]$Definition.ContextManager.Mode -ne 'ExactTokenizerPreflight' -or $Definition.ContextManager.ExactTokenizerPreflight -ne $true){[void]$errors.Add('ExactTokenizerPreflightRequired')}
    $template=[string]$stage.UserPromptTemplate
    foreach($required in @('{{input}}','{{reference:kestrel_audit_facts}}','{{verified_calculations}}')){
        if(-not $template.Contains($required)){[void]$errors.Add(('Required source/calculation placeholder missing: '+$required))}
    }
    if($template -match '\{\{stage:|\{\{stage_validation:|\{\{previous_output\}\}'){[void]$errors.Add('PriorModelHandoffForbidden')}
    if([string]$Definition.BenchmarkLogging.DatasetName -ne 'Kestrel_Direct_Single_Gemma_v0170'){[void]$errors.Add('IndependentBenchmarkDatasetRequired')}
    return [pscustomobject]@{Passed=([bool]($errors.Count -eq 0));Errors=@($errors.ToArray())}
}
function Get-ECKestrelDirectReadiness {
    $definitionPath=Join-Path $script:ECWorkspace 'Config\Pipelines\Pilot_Kestrel_GemmaDirect_v0170.json'
    $controlPath=Join-Path $script:ECWorkspace 'Config\Pipelines\Pilot_Kestrel_GemmaControl_v0160.json'
    if(-not(Test-Path -LiteralPath $definitionPath -PathType Leaf)){throw 'Direct Gemma pipeline definition is missing.'}
    if(-not(Test-Path -LiteralPath $controlPath -PathType Leaf)){throw 'Matched Gemma control definition is missing.'}
    $definition=Get-Content -LiteralPath $definitionPath -Raw -Encoding UTF8|ConvertFrom-Json
    $control=Get-Content -LiteralPath $controlPath -Raw -Encoding UTF8|ConvertFrom-Json
    $contract=Test-ECKestrelDirectDefinition -Definition $definition -ControlDefinition $control
    if(-not $contract.Passed){throw ('Direct Gemma pipeline contract mismatch: '+(@($contract.Errors)-join ', '))}
    $inputPath=Join-Path $script:ECWorkspace ([string]$definition.DefaultInputFile)
    $factsPath=Join-Path $script:ECWorkspace ([string]$definition.ReferenceFiles.kestrel_audit_facts)
    $planPath=Join-Path $script:ECWorkspace ([string]$definition.CalculationPlanPath)
    foreach($required in @($inputPath,$factsPath,$planPath)){
        if(-not(Test-Path -LiteralPath $required -PathType Leaf)){throw ('Required original Kestrel input/facts/calculation-plan file is missing: '+$required)}
    }
    $null=Get-Content -LiteralPath $planPath -Raw -Encoding UTF8|ConvertFrom-Json
    return [pscustomobject]@{
        Definition=$definition;DefinitionPath=$definitionPath;DefinitionSHA256=(Get-ECSha256 -Path $definitionPath)
        InputPath=$inputPath;InputSHA256=(Get-ECSha256 -Path $inputPath)
        FactsPath=$factsPath;FactsSHA256=(Get-ECSha256 -Path $factsPath)
        CalculationPlanPath=$planPath;CalculationPlanSHA256=(Get-ECSha256 -Path $planPath)
        ContextTokens=4096;RequestedMaxTokens=1500;MinimumOutputTokens=800;SafetyMarginTokens=256
    }
}
function Release-ECKestrelDirectGemma {
    param([Parameter(Mandatory=$true)][string]$Rationale)
    if([string]::IsNullOrWhiteSpace($Rationale)){throw 'A written human release rationale is required.'}
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.ComponentId -eq 'KESTREL-DIRECT-GEMMA-001' -and $_.Phase -eq 'KESTREL_DIRECT_GEMMA'})
    if($jobs.Count -ne 1){throw 'Expected exactly one held direct Gemma Kestrel job.'}
    $job=$jobs[0]
    $generationCount=[int](Get-ECProperty -Object $job -Name 'GenerationCount' -Default 0)
    $mayHaveStarted=[bool](Get-ECProperty -Object $job -Name 'GenerationMayHaveStarted' -Default $false)
    if([string]$job.Status -notin @('HeldForReview','HeldNoSafeContext') -or $generationCount -gt 0 -or $mayHaveStarted){throw 'The comparator is one-shot and cannot be re-released after generation may have started.'}
    try{$ready=Get-ECKestrelDirectReadiness}catch{
        $job.Status='HeldForReview';$job.HoldReason='Required Kestrel source/facts/calculation-plan readiness remains blocked: '+$_.Exception.Message
        Save-ECCampaignState -State $state
        throw
    }
    $job.PipelineDefinitionSHA256=$ready.DefinitionSHA256;$job.SourceSHA256=$ready.InputSHA256
    $job.FactsSHA256=$ready.FactsSHA256;$job.CalculationPlanSHA256=$ready.CalculationPlanSHA256
    $job.ContextTokens=4096;$job.RequestedMaxTokens=1500;$job.MinimumOutputTokens=800;$job.SafetyMarginTokens=256
    $job.ReleaseRationale=$Rationale;$job.ReleasedAt=(Get-Date).ToString('o')
    $job.Status='Queued';$job.HoldReason='One direct Gemma run explicitly released. Strict 4096/1500/800/256 tokenizer gate; no auto-fallback or repeat.'
    Save-ECCampaignState -State $state
}
function Invoke-ECKestrelDirectGemma {
    Assert-ECNoQwenRuntime
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.ComponentId -eq 'KESTREL-DIRECT-GEMMA-001' -and $_.Phase -eq 'KESTREL_DIRECT_GEMMA'})
    if($jobs.Count -ne 1){throw 'Expected exactly one direct Gemma Kestrel job.'}
    $job=$jobs[0]
    if([string]$job.Status -ne 'Queued' -or [int](Get-ECProperty -Object $job -Name 'GenerationCount' -Default 0) -gt 0 -or [bool](Get-ECProperty -Object $job -Name 'GenerationMayHaveStarted' -Default $false)){throw 'Direct Gemma comparator is not released or has consumed its single permitted generation.'}
    $ready=Get-ECKestrelDirectReadiness
    foreach($check in @(
        [pscustomobject]@{Recorded=[string]$job.PipelineDefinitionSHA256;Current=[string]$ready.DefinitionSHA256;Name='pipeline definition'},
        [pscustomobject]@{Recorded=[string]$job.SourceSHA256;Current=[string]$ready.InputSHA256;Name='original source'},
        [pscustomobject]@{Recorded=[string]$job.FactsSHA256;Current=[string]$ready.FactsSHA256;Name='authoritative facts'},
        [pscustomobject]@{Recorded=[string]$job.CalculationPlanSHA256;Current=[string]$ready.CalculationPlanSHA256;Name='calculation plan'}
    )){
        if($check.Recorded -ne $check.Current){throw ('Kestrel '+$check.Name+' changed after release; no generation dispatched.')}
    }
    $runnerPath=Join-Path $script:ECWorkspace 'Launcher\Modules\PipelineRunner\run.ps1'
    if(-not(Test-Path -LiteralPath $runnerPath -PathType Leaf)){throw 'PipelineRunner module is missing.'}
    $ceiling=$null
    if(Test-Path -LiteralPath $script:ECCeilingPath -PathType Leaf){
        $ceiling=Start-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace -MaximumPerformancePercent ([int]$script:ECManifest.ExecutionPolicy.ProcessorMaximumPerformanceCeilingPercent)
    }
    $job.Status='Running';$job.Attempts=[int]$job.Attempts+1;$job.StartedAt=(Get-Date).ToString('o');Save-ECCampaignState -State $state
    try{
        $returned=@(& $runnerPath -WorkspaceRoot $script:ECWorkspace -ModuleRoot (Split-Path -Parent $runnerPath) -RunPipelineId ([string]$ready.Definition.Id) -RunBenchmarkCampaignId ([string]$script:ECManifest.KestrelDirectComparator.CampaignId) -RunBenchmarkConditionRole 'DirectGemma' -RunBenchmarkCampaignJobId ([string]$job.JobId) -RunBenchmarkReplicationIndex 1 -RunNonInteractiveBenchmark)
        $summary=@($returned|Where-Object {$null -ne $_ -and $null -ne $_.PSObject.Properties['RunJsonPath']}|Select-Object -Last 1)
        if($summary.Count -ne 1 -or -not(Test-Path -LiteralPath ([string]$summary[0].RunJsonPath) -PathType Leaf)){throw 'PipelineRunner returned no durable run archive.'}
        $runPath=[string]$summary[0].RunJsonPath
        $record=Get-Content -LiteralPath $runPath -Raw -Encoding UTF8|ConvertFrom-Json
        $stage=@($record.Stages|Where-Object {$_.Id -eq [string]$ready.Definition.FinalOutputStageId})|Select-Object -First 1
        if($null -eq $stage){throw 'Run archive does not contain its final Gemma stage.'}
        $valid=(
            [string]$record.Status -eq 'Completed' -and
            [string]$record.FinalOutputStageId -eq [string]$ready.Definition.FinalOutputStageId -and
            [string]$record.OutputValidationStatus -eq 'PASS' -and
            [string]$stage.Status -eq 'Completed' -and
            [string]$stage.FinishReason -eq 'stop' -and
            [int]$stage.RequestedMaxTokens -eq 1500 -and
            [int]$stage.AppliedMaxTokens -eq 1500 -and
            [int]$stage.ContextLimitTokens -eq 4096 -and
            [int]$stage.SafetyMarginTokens -eq 256 -and
            [int]$stage.MinimumOutputTokens -eq 800
        )
        $job.RunId=[string]$record.RunId;$job.EvidencePath=$runPath;$job.CompletedAt=(Get-Date).ToString('o')
        $job.PromptTokens=$stage.PromptTokens;$job.AppliedMaxTokens=$stage.AppliedMaxTokens
        $job.FinishReason=[string]$stage.FinishReason;$job.OutputValidationStatus=[string]$record.OutputValidationStatus
        $job.GenerationCount=1;$job.GenerationMayHaveStarted=$true
        $job.Status=if($valid){'Completed'}else{'CompletedWithWarnings'}
        if(-not $valid){$job.LastError='Run archived but strict context/output/finish/validation checks did not all pass. No repeat is authorized.'}
        $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{
            Attempt=$job.Attempts;RunId=$job.RunId;EvidencePath=$job.EvidencePath;Status=$job.Status
            PromptTokens=$job.PromptTokens;RequestedMaxTokens=$stage.RequestedMaxTokens;AppliedMaxTokens=$job.AppliedMaxTokens
            ContextTokens=$stage.ContextLimitTokens;SafetyMarginTokens=$stage.SafetyMarginTokens
            MinimumOutputTokens=$stage.MinimumOutputTokens;FinishReason=$job.FinishReason
            OutputValidationStatus=$job.OutputValidationStatus;CompletedAt=$job.CompletedAt;Error=$job.LastError
        })
        Save-ECCampaignState -State $state
    }catch{
        $message=$_.Exception.Message;$job.LastError=$message;$job.CompletedAt=(Get-Date).ToString('o')
        if($message -match '(?i)Strict benchmark budget rejected before dispatch|AppliedContextMismatch|No generation request was sent|Context preflight refused stage'){
            $job.Status='HeldNoSafeContext';$job.GenerationMayHaveStarted=$false
        }else{
            $job.Status='HeldForRepair';$job.GenerationMayHaveStarted=$true
        }
        if($job.GenerationMayHaveStarted){$job.GenerationCount=1}
        $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;Status=$job.Status;Error=$message;CompletedAt=$job.CompletedAt;GenerationMayHaveStarted=$job.GenerationMayHaveStarted})
        Save-ECCampaignState -State $state
        throw
    }finally{
        if($null -ne $ceiling){
            $restore=Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace
            Write-Host ('Direct Gemma temporary processor ceiling restore: '+$restore.Status+' | '+$restore.Message) -ForegroundColor Green
        }
    }
}

function Invoke-ECQwenPilot36 {Invoke-ECQwenPhase -Phase 'QWEN_PILOT_Q36'}
function Invoke-ECQwenPilot4 {Invoke-ECQwenPhase -Phase 'QWEN_PILOT_Q4'}
function Invoke-ECQwenFull36 {Invoke-ECQwenPhase -Phase 'QWEN_FULL_Q36'}
function Invoke-ECQwenFull4 {Invoke-ECQwenPhase -Phase 'QWEN_FULL_Q4'}

function Get-ECQwenTemplateIdentity {
    param(
        [string]$RuntimeId,[string]$RuntimeSHA256,[string]$ModelSHA256,[string]$ApiModelId,
        $RuntimeBuildInfo,[string[]]$ServerArguments,$RuntimeEnvironment,
        [string]$RendererMode,[bool]$JinjaEnabled,[string]$ChatTemplateOverride,
        [int]$ContextTokens
    )
    $descriptor=[ordered]@{
        RuntimeId=$RuntimeId
        RuntimeSHA256=$RuntimeSHA256
        ModelSHA256=$ModelSHA256
        ApiModelId=$ApiModelId
        RuntimeBuildInfo=$RuntimeBuildInfo
        ServerArguments=@($ServerArguments)
        RuntimeEnvironment=$RuntimeEnvironment
        RendererMode=$RendererMode
        JinjaEnabled=$JinjaEnabled
        ChatTemplateOverride=$ChatTemplateOverride
        ContextTokens=$ContextTokens
        ThinkingMode='Enabled'
        ReasoningEffort='ServerDefault'
        PreserveThinking=$false
    }
    return (Get-ECHashText -Text (ConvertTo-ECJson -Object $descriptor))
}
function Get-ECQwenRenderContractFingerprint {
    param([string]$TemplateIdentitySHA256,[string]$PromptInputFingerprintSHA256)
    $contract=[ordered]@{
        TemplateIdentitySHA256=$TemplateIdentitySHA256
        PromptInputFingerprintSHA256=$PromptInputFingerprintSHA256
    }
    return (Get-ECHashText -Text (ConvertTo-ECJson -Object $contract))
}
function Test-ECQwenPilotReuseEligibility {
    param(
        $Record,[string]$ExpectedModelId,[string]$ExpectedApiModelId,[string]$ExpectedModelSHA256,
        [string]$ExpectedRuntimeId,[string]$ExpectedRuntimeSHA256,[string]$ExpectedSceneSHA256,
        [string]$ExpectedPromptInputFingerprintSHA256,[string]$ExpectedTemplateIdentitySHA256,
        [string]$ExpectedRenderContractSHA256,[int]$ExpectedContextTokens,[int]$ExpectedMaxTokens,
        [string]$ExpectedPresetId,$ExpectedPresetParameters,$ExpectedSerializedPresetParameters,
        [string]$ExpectedRequestSHA256,[string]$ExpectedRunnerSHA256,[string]$ExpectedManifestSHA256,
        [string[]]$ExpectedRuntimeArguments,$ExpectedRuntimeEnvironment,
        [int]$ExpectedTemplateReserveTokens,[int]$ExpectedSafetyMarginTokens,
        [string]$ReviewStatus,$ReviewRecord
    )
    $errors=New-Object System.Collections.ArrayList
    $eq={param($actual,$expected) ([string]$actual -ceq [string]$expected)}
    if(-not (& $eq (Get-ECProperty -Object $Record -Name 'ModelId' -Default '') $ExpectedModelId)){[void]$errors.Add('ModelIdMismatch')}
    if(-not (& $eq (Get-ECProperty -Object $Record -Name 'ApiModelId' -Default '') $ExpectedApiModelId)){[void]$errors.Add('ApiModelIdMissingOrMismatch')}
    if(-not (& $eq (Get-ECProperty -Object $Record -Name 'ModelSHA256' -Default '') $ExpectedModelSHA256)){[void]$errors.Add('ModelSha256Mismatch')}
    if(-not (& $eq (Get-ECProperty -Object $Record -Name 'RuntimeId' -Default '') $ExpectedRuntimeId)){[void]$errors.Add('RuntimeIdMismatch')}
    if(-not (& $eq (Get-ECProperty -Object $Record -Name 'RuntimeSHA256' -Default '') $ExpectedRuntimeSHA256)){[void]$errors.Add('RuntimeSha256Mismatch')}
    if(-not (& $eq (Get-ECProperty -Object $Record -Name 'SceneSHA256' -Default '') $ExpectedSceneSHA256)){[void]$errors.Add('SceneSha256Mismatch')}
    if(-not (& $eq (Get-ECProperty -Object $Record -Name 'PromptInputFingerprintSHA256' -Default '') $ExpectedPromptInputFingerprintSHA256)){[void]$errors.Add('PromptInputFingerprintMismatch')}
    if(-not (& $eq (Get-ECProperty -Object $Record -Name 'TemplateIdentitySHA256' -Default '') $ExpectedTemplateIdentitySHA256)){[void]$errors.Add('TemplateIdentityMismatch')}
    if(-not (& $eq (Get-ECProperty -Object $Record -Name 'RenderContractSHA256' -Default '') $ExpectedRenderContractSHA256)){[void]$errors.Add('RenderContractMismatch')}
    if([string](Get-ECProperty -Object $Record -Name 'TemplateDeterminismStatus' -Default '') -cne 'VERIFIED_DEFAULT_GGUF_TEMPLATE'){[void]$errors.Add('TemplateDeterminismUnverified')}
    if((Get-ECProperty -Object $Record -Name 'RenderedPromptHashAvailable' -Default $true) -ne $false -or $null -ne (Get-ECProperty -Object $Record -Name 'RenderedPromptSHA256' -Default $null)){[void]$errors.Add('RenderedPromptHashClaimInvalid')}
    $buildInfo=Get-ECProperty -Object $Record -Name 'RuntimeBuildInfo' -Default $null
    $buildInfoHash=[string](Get-ECProperty -Object $Record -Name 'RuntimeBuildInfoSHA256' -Default '')
    if($null -eq $buildInfo -or $buildInfoHash -cne (Get-ECHashText -Text (ConvertTo-ECJson -Object $buildInfo))){[void]$errors.Add('RuntimeBuildInfoMissingOrHashMismatch')}
    $runtimeArgs=@(Get-ECProperty -Object $Record -Name 'RuntimeArguments' -Default @())
    $runtimeEnvironment=Get-ECProperty -Object $Record -Name 'RuntimeEnvironment' -Default $null
    if((ConvertTo-ECJson -Object $runtimeArgs) -cne (ConvertTo-ECJson -Object @($ExpectedRuntimeArguments))){[void]$errors.Add('RuntimeLaunchArgumentsMismatch')}
    if((ConvertTo-ECJson -Object $runtimeEnvironment) -cne (ConvertTo-ECJson -Object $ExpectedRuntimeEnvironment)){[void]$errors.Add('RuntimeEnvironmentMismatch')}
    $determinism=Test-ECQwenTemplateDeterminism -RuntimeId $ExpectedRuntimeId -RuntimeSHA256 $ExpectedRuntimeSHA256 -ModelSHA256 $ExpectedModelSHA256 -ApiModelId $ExpectedApiModelId -RuntimeBuildInfo $buildInfo -ServerArguments $runtimeArgs -RuntimeEnvironment $runtimeEnvironment -RendererMode ([string](Get-ECProperty -Object $Record -Name 'RendererMode' -Default '')) -JinjaEnabled ([bool](Get-ECProperty -Object $Record -Name 'JinjaEnabled' -Default $true)) -ChatTemplateOverride ([string](Get-ECProperty -Object $Record -Name 'ChatTemplateOverride' -Default ''))
    if(-not $determinism.Passed){[void]$errors.Add('RuntimeTemplateDeterminismCheckFailed')}
    $recomputedTemplate=Get-ECQwenTemplateIdentity -RuntimeId $ExpectedRuntimeId -RuntimeSHA256 $ExpectedRuntimeSHA256 -ModelSHA256 $ExpectedModelSHA256 -ApiModelId $ExpectedApiModelId -RuntimeBuildInfo $buildInfo -ServerArguments $runtimeArgs -RuntimeEnvironment $runtimeEnvironment -RendererMode ([string](Get-ECProperty -Object $Record -Name 'RendererMode' -Default '')) -JinjaEnabled ([bool](Get-ECProperty -Object $Record -Name 'JinjaEnabled' -Default $true)) -ChatTemplateOverride ([string](Get-ECProperty -Object $Record -Name 'ChatTemplateOverride' -Default '')) -ContextTokens $ExpectedContextTokens
    if($recomputedTemplate -cne $ExpectedTemplateIdentitySHA256){[void]$errors.Add('TemplateIdentityRecomputationMismatch')}
    if([int](Get-ECProperty -Object $Record -Name 'ContextTokens' -Default 0) -ne $ExpectedContextTokens){[void]$errors.Add('ContextTierMismatch')}
    if([int](Get-ECProperty -Object $Record -Name 'RequestedMaxTokens' -Default 0) -ne $ExpectedMaxTokens){[void]$errors.Add('OutputBudgetMismatch')}
    if([int](Get-ECProperty -Object $Record -Name 'TemplateReserveTokens' -Default -1) -ne $ExpectedTemplateReserveTokens){[void]$errors.Add('TemplateReserveMismatch')}
    if([int](Get-ECProperty -Object $Record -Name 'SafetyMarginTokens' -Default -1) -ne $ExpectedSafetyMarginTokens){[void]$errors.Add('SafetyMarginMismatch')}
    if([int](Get-ECProperty -Object $Record -Name 'PreflightInputTokens' -Default 0) -lt 1){[void]$errors.Add('PreflightInputTokensMissing')}
    if([string](Get-ECProperty -Object $Record -Name 'PreflightCountRoute' -Default '') -cne '/v1/messages/count_tokens'){[void]$errors.Add('PreflightCountRouteMismatch')}
    if([int](Get-ECProperty -Object $Record -Name 'ActualPromptTokens' -Default -1) -ne [int](Get-ECProperty -Object $Record -Name 'PreflightInputTokens' -Default 0)){[void]$errors.Add('PromptCountParityMismatch')}
    if((Get-ECProperty -Object $Record -Name 'PromptCountParityPassed' -Default $false) -ne $true){[void]$errors.Add('PromptCountParityNotPassed')}
    if((Get-ECProperty -Object $Record -Name 'ContextFitConfirmed' -Default $false) -ne $true){[void]$errors.Add('ContextFitNotConfirmed')}
    if([string](Get-ECProperty -Object $Record -Name 'PresetId' -Default '') -cne $ExpectedPresetId){[void]$errors.Add('PresetIdMismatch')}
    if((ConvertTo-ECJson -Object (Get-ECProperty -Object $Record -Name 'RequestedPresetParameters' -Default $null)) -cne (ConvertTo-ECJson -Object $ExpectedPresetParameters)){[void]$errors.Add('RequestedPresetParametersMismatch')}
    if((ConvertTo-ECJson -Object (Get-ECProperty -Object $Record -Name 'SerializedRequestParameters' -Default $null)) -cne (ConvertTo-ECJson -Object $ExpectedSerializedPresetParameters)){[void]$errors.Add('SerializedRequestParametersMismatch')}
    if([string](Get-ECProperty -Object $Record -Name 'RequestContractSHA256' -Default '') -cne $ExpectedRequestSHA256){[void]$errors.Add('RequestContractMismatch')}
    if([string](Get-ECProperty -Object $Record -Name 'RunnerSHA256' -Default '') -cne $ExpectedRunnerSHA256){[void]$errors.Add('RunnerIdentityMismatch')}
    if([string](Get-ECProperty -Object $Record -Name 'ManifestSHA256' -Default '') -cne $ExpectedManifestSHA256){[void]$errors.Add('ManifestIdentityMismatch')}
    if([string](Get-ECProperty -Object $Record -Name 'FinishReason' -Default '') -cne 'stop'){[void]$errors.Add('FinishReasonNotStop')}
    if([string]::IsNullOrWhiteSpace([string](Get-ECProperty -Object $Record -Name 'VisibleOutput' -Default ''))){[void]$errors.Add('VisibleOutputEmpty')}
    if([string](Get-ECProperty -Object $Record -Name 'Status' -Default '') -cne 'Completed'){[void]$errors.Add('RunStatusNotCompleted')}
    if(@(Get-ECProperty -Object $Record -Name 'Warnings' -Default @()).Count -ne 0){[void]$errors.Add('RunHasWarnings')}
    if($ReviewStatus -cne 'APPROVE'){[void]$errors.Add('HumanReviewNotApproved')}
    if($null -eq $ReviewRecord -or [string](Get-ECProperty -Object $ReviewRecord -Name 'RunId' -Default '') -cne [string](Get-ECProperty -Object $Record -Name 'RunId' -Default '') -or [string](Get-ECProperty -Object $ReviewRecord -Name 'Decision' -Default '') -cne 'APPROVE'){[void]$errors.Add('ReviewEvidenceMissingOrMismatched')}
    return [pscustomobject]@{Eligible=($errors.Count -eq 0);Reasons=@($errors.ToArray())}
}
function Get-ECQwenOrderedPilotJobs {
    param($Jobs,$Model,$PilotDefinition)
    $ordered=New-Object System.Collections.ArrayList
    foreach($sceneId in @($PilotDefinition.BaselineScenes)){
        $presetId=[string]$Model.BaselinePreset.Id
        $job=@($Jobs|Where-Object {$_.SceneId -eq $sceneId -and $_.PresetId -eq $presetId -and $_.LaneType -eq 'PilotBaseline'})|Select-Object -First 1
        if($null -ne $job){[void]$ordered.Add($job)}
    }
    foreach($probe in @($PilotDefinition.CompoundProbes|Sort-Object PresetIndex)){
        $preset=@($Model.CompoundPresets|Where-Object {$_.ProbeScene -eq $probe.SceneId}|Select-Object -First 10)
        $condition=$null
        if([int]$probe.PresetIndex -ge 0 -and [int]$probe.PresetIndex -lt @($Model.CompoundPresets).Count){$condition=$Model.CompoundPresets[[int]$probe.PresetIndex]}
        if($null -eq $condition){throw ('Pilot compound preset index is invalid: '+$probe.PresetIndex)}
        $job=@($Jobs|Where-Object {$_.SceneId -eq $probe.SceneId -and $_.PresetId -eq [string]$condition.Id -and $_.LaneType -eq 'PilotCompoundProbe'})|Select-Object -First 1
        if($null -ne $job){[void]$ordered.Add($job)}
    }
    if($ordered.Count -ne [int]$PilotDefinition.RequestsPerModel){throw ('Qwen pilot manifest does not resolve to exactly '+$PilotDefinition.RequestsPerModel+' ordered jobs. Found '+$ordered.Count+'.')}
    return $ordered.ToArray()
}

function Get-ECQwenTokenCount {
    param($Runtime,$Scene)
    if([string]$Runtime.Kind -eq 'Qwen36'){
        $countRequest=New-ECQwenMessagesCountRequest -ApiModelId ([string]$Runtime.ApiModelId) -Scene $Scene
        try{
            $response=Invoke-RestMethod -Uri ($Runtime.Api+'/v1/messages/count_tokens') -Method Post -ContentType 'application/json' -Body $countRequest.RequestJson -TimeoutSec 60
        }catch{
            throw ('ScenePreflightFailure: RustingStrata /v1/messages/count_tokens failed: '+$_.Exception.Message)
        }
        $tokens=Get-ECProperty -Object $response -Name 'input_tokens' -Default $null
        if($tokens -isnot [int] -and $tokens -isnot [long]){
            throw 'ScenePreflightFailure: RustingStrata /v1/messages/count_tokens omitted a valid integer input_tokens value.'
        }
        if([int]$tokens -lt 1){throw 'ScenePreflightFailure: RustingStrata /v1/messages/count_tokens returned zero input_tokens.'}
        return [pscustomobject]@{
            Tokens=[int]$tokens
            Route='/v1/messages/count_tokens'
            Request=$countRequest.Body
            RequestJSON=$countRequest.RequestJson
            Response=$response
            CountedAt=(Get-Date).ToString('o')
            PromptInputFingerprintSHA256=$countRequest.PromptInputFingerprintSHA256
        }
    }
    $body=@{content=([string]$Scene.SystemPrompt+[Environment]::NewLine+[Environment]::NewLine+[string]$Scene.UserPrompt);add_special=$true;with_pieces=$false}
    $r=Invoke-RestMethod -Uri ($Runtime.Api+'/tokenize') -Method Post -ContentType 'application/json' -Body ($body|ConvertTo-Json -Depth 10) -TimeoutSec 60
    $tokens=Get-ECProperty -Object $r -Name 'tokens' -Default $null
    if($null -eq $tokens){throw 'RustingStrata /tokenize omitted its tokens field.'}
    if($tokens -is [int] -or $tokens -is [long]){$count=[int]$tokens}else{$count=@($tokens).Count}
    if($count -lt 1){throw 'RustingStrata /tokenize returned no tokens.'}
    return [pscustomobject]@{Tokens=$count;Route='/tokenize';Request=$body;RequestJSON=(ConvertTo-ECJson -Object $body);Response=$r;CountedAt=(Get-Date).ToString('o')}
}
function Get-ECQwenSceneContextPlan {
    param($Runtime,$Scene)
    $countResult=Get-ECQwenTokenCount -Runtime $Runtime -Scene $Scene
    $plan=New-ECQwenSceneContextPlan -ModelId ([string]$Runtime.ModelId) -SceneId ([string]$Scene.BenchmarkId) -PromptTokens ([int]$countResult.Tokens) -MaxTokens ([int]$Scene.MaxTokens) -TemplateReserveTokens ([int]$script:ECManifest.ContextPlanner.PromptTemplateReserveTokens) -SafetyMarginTokens ([int]$script:ECManifest.ContextPlanner.SafetyMarginTokens) -SupportedContextTiers @($Runtime.SupportedContextTiers)
    $plan|Add-Member -NotePropertyName PreflightCountRoute -NotePropertyValue ([string]$countResult.Route)
    $plan|Add-Member -NotePropertyName PreflightRequest -NotePropertyValue $countResult.Request
    $plan|Add-Member -NotePropertyName PreflightRequestJSON -NotePropertyValue $countResult.RequestJSON
    $plan|Add-Member -NotePropertyName PreflightResponse -NotePropertyValue $countResult.Response
    $plan|Add-Member -NotePropertyName PreflightMeasuredAt -NotePropertyValue $countResult.CountedAt
    if([string]$Runtime.Kind -eq 'Qwen36'){
        $promptFingerprint=[string]$countResult.PromptInputFingerprintSHA256
        $renderContract=Get-ECQwenRenderContractFingerprint -TemplateIdentitySHA256 ([string]$Runtime.TemplateIdentitySHA256) -PromptInputFingerprintSHA256 $promptFingerprint
        $plan|Add-Member -NotePropertyName PromptInputFingerprintSHA256 -NotePropertyValue $promptFingerprint
        $plan|Add-Member -NotePropertyName TemplateIdentitySHA256 -NotePropertyValue ([string]$Runtime.TemplateIdentitySHA256)
        $plan|Add-Member -NotePropertyName RenderContractSHA256 -NotePropertyValue $renderContract
        $plan|Add-Member -NotePropertyName TemplateDeterminismStatus -NotePropertyValue ([string]$Runtime.TemplateDeterminismStatus)
        $plan|Add-Member -NotePropertyName RenderedPromptSHA256 -NotePropertyValue $null
        $plan|Add-Member -NotePropertyName RenderedPromptHashAvailable -NotePropertyValue $false
        $plan|Add-Member -NotePropertyName TemplateReserveInterpretation -NotePropertyValue 'Additional fixed campaign headroom after the runtime-reported rendered-prompt count.'
    }
    return $plan
}
function Invoke-ECQwenJob {
    param($Runtime,$Job,$SceneInfo)
    $scene=$SceneInfo.Scene
    $plan=Get-ECQwenSceneContextPlan -Runtime $Runtime -Scene $scene
    if([int]$plan.ContextTokens -ne [int]$Runtime.Context){
        $Runtime=Set-ECQwenRuntimeContext -Runtime $Runtime -ContextTokens ([int]$plan.ContextTokens)
        $plan=Get-ECQwenSceneContextPlan -Runtime $Runtime -Scene $scene
        if([int]$plan.ContextTokens -ne [int]$Runtime.Context){throw 'SharedRuntimeIdentityFailure: applied Qwen context differs from the post-restart per-scene plan.'}
    }else{
        $Runtime=Confirm-ECQwenRuntimeIdentityContext -Runtime $Runtime -ExpectedContextTokens ([int]$plan.ContextTokens)
    }
    $tokenCount=[int]$plan.TokenizerPromptTokens
    $reserve=[int]$plan.TemplateReserveTokens
    $safety=[int]$plan.SafetyMarginTokens
    $serializedPresetParameters=$Job.Parameters
    $requestBuild=$null
    if([string]$Runtime.Kind -eq 'Qwen36'){
        if([string]$plan.PreflightCountRoute -cne '/v1/messages/count_tokens'){
            throw 'ScenePreflightFailure: Qwen3.6 request is missing the exact RustingStrata messages count-token preflight.'
        }
        $requestBuild=New-ECQwenCompletionRequest -ApiModelId ([string]$Runtime.ApiModelId) -Scene $scene -PresetParameters $Job.Parameters
        $countBuild=[pscustomobject]@{Body=$plan.PreflightRequest}
        $messageParity=Test-ECQwenMessageParity -CountRequest $countBuild -CompletionRequest $requestBuild
        if(-not $messageParity.Passed){throw ('ScenePreflightFailure: count/generation normalized message contract mismatch: '+(@($messageParity.Errors)-join '; '))}
        $body=$requestBuild.Body
        $serializedPresetParameters=$requestBuild.SerializedParameters
        $requestJson=$requestBuild.RequestJson
    }else{
        $body=[ordered]@{
            model=[string]$Runtime.ApiModelId
            messages=@(@{role='system';content=[string]$scene.SystemPrompt},@{role='user';content=[string]$scene.UserPrompt})
            max_tokens=[int]$scene.MaxTokens
            stream=$false
        }
        foreach($p in $Job.Parameters.PSObject.Properties){$body[$p.Name]=$p.Value}
        $requestJson=ConvertTo-ECJson -Object $body
    }
    $start=Get-Date
    $response=Invoke-RestMethod -Uri ($Runtime.Api+'/v1/chat/completions') -Method Post -ContentType 'application/json' -Body $requestJson -TimeoutSec 3600
    $choice=@(Get-ECProperty -Object $response -Name 'choices' -Default @())|Select-Object -First 1
    if($null -eq $choice){throw 'Qwen completion returned no choice.'}
    $message=Get-ECProperty -Object $choice -Name 'message' -Default $null
    $visible=[string](Get-ECProperty -Object $message -Name 'content' -Default '')
    $trace=[string](Get-ECProperty -Object $message -Name 'reasoning_content' -Default '')
    $finish=[string](Get-ECProperty -Object $choice -Name 'finish_reason' -Default '')
    $usage=Get-ECProperty -Object $response -Name 'usage' -Default $null
    $actualPrompt=Get-ECProperty -Object $usage -Name 'prompt_tokens' -Default $null
    $completion=Get-ECProperty -Object $usage -Name 'completion_tokens' -Default $null
    $actualFit=$false
    $promptCountParityPassed=$false
    if([string]$Runtime.Kind -eq 'Qwen36'){
        if($null -ne $actualPrompt){
            $promptCountParityPassed=([int]$actualPrompt -eq $tokenCount)
            $actualFit=($promptCountParityPassed -and ([int]$actualPrompt+$reserve+[int]$scene.MaxTokens+$safety -le [int]$Runtime.Context))
        }
    }elseif($null -ne $actualPrompt){
        $actualFit=([int]$actualPrompt+[int]$scene.MaxTokens+$safety -le [int]$Runtime.Context)
    }
    $warnings=New-Object System.Collections.ArrayList
    if($finish -ne 'stop'){[void]$warnings.Add(('finish_reason is not stop: '+$finish))}
    if($null -eq $actualPrompt){[void]$warnings.Add('usage.prompt_tokens absent; preflight parity is unconfirmed.')}
    elseif([string]$Runtime.Kind -eq 'Qwen36' -and -not $promptCountParityPassed){[void]$warnings.Add(('PromptCountParityFailure: preflight input_tokens='+$tokenCount+'; generation usage.prompt_tokens='+[int]$actualPrompt))}
    elseif(-not $actualFit){[void]$warnings.Add('Actual rendered prompt plus unchanged output and configured reserves exceeds qualified context.')}
    if([string]::IsNullOrWhiteSpace($visible)){[void]$warnings.Add('Visible assistant content is empty.')}
    $status='Completed';if($warnings.Count -gt 0){$status='CompletedWithWarnings'}
    $generationSeconds=((Get-Date)-$start).TotalSeconds
    $pacingDecision=Get-LocalAIThermalPacingDecision -GenerationSeconds $generationSeconds -PromptTokens $(if($null -ne $actualPrompt){[int]$actualPrompt}else{[int]$tokenCount}) -CompletionTokens $(if($null -ne $completion){[int]$completion}else{0}) -ConsecutiveHeavyRuns $script:ECConsecutiveHeavyRuns -TelemetryStatus 'Unavailable_TimerFallback'
    if($pacingDecision.WorkloadClass -in @('Heavy','VeryHeavy')){$script:ECConsecutiveHeavyRuns++}else{$script:ECConsecutiveHeavyRuns=0}
    $pacingWait=Wait-LocalAIThermalPacing -Decision $pacingDecision -Label ($Job.ModelId+'/'+$Job.SceneId)
    $runId=(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
    $promptHash=Get-ECHashText -Text (([string]$scene.SystemPrompt)+[Environment]::NewLine+[string]$scene.UserPrompt)
    $requestSha=Get-ECHashText -Text $requestJson
    $preflightRoute=[string](Get-ECProperty -Object $plan -Name 'PreflightCountRoute' -Default '')
    $preflightRequest=Get-ECProperty -Object $plan -Name 'PreflightRequest' -Default $null
    $preflightRequestJson=[string](Get-ECProperty -Object $plan -Name 'PreflightRequestJSON' -Default '')
    $preflightResponse=Get-ECProperty -Object $plan -Name 'PreflightResponse' -Default $null
    $preflightMeasuredAt=[string](Get-ECProperty -Object $plan -Name 'PreflightMeasuredAt' -Default '')
    $templateIdentity=[string](Get-ECProperty -Object $plan -Name 'TemplateIdentitySHA256' -Default '')
    $runtimeBuildInfo=Get-ECProperty -Object $Runtime -Name 'RuntimeBuildInfo' -Default $null
    $runtimeBuildInfoSha=[string](Get-ECProperty -Object $Runtime -Name 'RuntimeBuildInfoSHA256' -Default '')
    $runtimeArguments=@(Get-ECProperty -Object $Runtime -Name 'RuntimeArguments' -Default @())
    $runtimeEnvironment=Get-ECProperty -Object $Runtime -Name 'RuntimeEnvironment' -Default $null
    $rendererMode=[string](Get-ECProperty -Object $Runtime -Name 'RendererMode' -Default '')
    $jinjaEnabled=Get-ECProperty -Object $Runtime -Name 'JinjaEnabled' -Default $null
    $chatTemplateOverride=[string](Get-ECProperty -Object $Runtime -Name 'ChatTemplateOverride' -Default '')
    $templateDeterminism=[string](Get-ECProperty -Object $plan -Name 'TemplateDeterminismStatus' -Default 'NotApplicable')
    $promptFingerprint=[string](Get-ECProperty -Object $plan -Name 'PromptInputFingerprintSHA256' -Default '')
    $renderContract=[string](Get-ECProperty -Object $plan -Name 'RenderContractSHA256' -Default '')
    $record=[pscustomobject]@{
        SchemaVersion=1;RunId=$runId;CampaignId=$script:ECManifest.CampaignId;ManifestSHA256=$script:ECManifestHash;Phase=$Job.Phase;LaneId=$Job.LaneId;LaneType=$Job.LaneType
        ModelId=$Job.ModelId;ModelSHA256=$Runtime.ModelSHA256;RuntimeId=$Runtime.RuntimeId;RuntimeSHA256=$Runtime.RuntimeSHA256;ApiModelId=$Runtime.ApiModelId
        SceneId=$Job.SceneId;ScenePath=$SceneInfo.Path;SceneSHA256=$SceneInfo.SHA256;PromptSHA256=$promptHash;SourcePromptSHA256=$promptHash
        PresetId=$Job.PresetId;PresetParameters=$Job.Parameters;RequestedPresetParameters=$Job.Parameters;SerializedRequestParameters=$serializedPresetParameters
        PresetApplicationStatus=$(if([string]$Runtime.Kind -eq 'Qwen36'){'DOCUMENTED_API_FIELDS_SERIALIZED'}else{'Request fields serialized; runtime effect not independently confirmed'})
        PresetRuntimeEffectStatus=$(if([string]$Runtime.Kind -eq 'Qwen36'){'NOT_ECHOED_BY_RUNTIME'}else{'NOT_INDEPENDENTLY_CONFIRMED'})
        Repetition=$Job.Repetition;ContextTokens=$Runtime.Context;ContextPlan=$plan
        TokenizerContentTokens=$tokenCount;PreflightInputTokens=$tokenCount;PreflightCountRoute=$preflightRoute;PreflightRequest=$preflightRequest;PreflightRequestJSON=$preflightRequestJson;PreflightResponse=$preflightResponse;PreflightMeasuredAt=$preflightMeasuredAt
        TemplateReserveTokens=$reserve;SafetyMarginTokens=$safety;RequiredContextTokens=$plan.RequiredTokens
        QualifiedContextTiers=@($plan.SupportedContextTiers);ApiContextTokens=$Runtime.ApiContextTokens;ApiIdentityVerifiedAt=$Runtime.ApiIdentityVerifiedAt
        ActualPromptTokens=$actualPrompt;PromptCountParityPassed=[bool]$promptCountParityPassed;RequestedMaxTokens=$scene.MaxTokens;CompletionTokens=$completion;ContextFitConfirmed=[bool]$actualFit
        Request=$body;RequestJSON=$requestJson;RequestSHA256=$requestSha;RequestContractSHA256=$requestSha;Response=$response
        TemplateIdentitySHA256=$templateIdentity
        RuntimeBuildInfo=$runtimeBuildInfo;RuntimeBuildInfoSHA256=$runtimeBuildInfoSha
        RuntimeArguments=$runtimeArguments;RuntimeEnvironment=$runtimeEnvironment
        RendererMode=$rendererMode;JinjaEnabled=$jinjaEnabled;ChatTemplateOverride=$chatTemplateOverride
        TemplateDeterminismStatus=$templateDeterminism
        PromptInputFingerprintSHA256=$promptFingerprint;RenderContractSHA256=$renderContract
        RenderedPromptSHA256=$null;RenderedPromptHashAvailable=$false
        VisibleOutput=$visible;ReasoningContent=$trace;ReasoningSource=$(if($trace){'API message reasoning_content field'}else{'NotPresent'})
        FinishReason=$finish;Status=$status;Warnings=@($warnings.ToArray());StartedAt=$start.ToString('o');CompletedAt=(Get-Date).ToString('o')
        DurationSeconds=[math]::Round($generationSeconds,2);ThermalPacing=$pacingDecision;PacingWait=$pacingWait;RunnerSHA256=$script:ECRunnerHash;HumanReview='Pending';CreatedAt=(Get-Date).ToString('o')
    }
    return (Save-ECRunRecord -Record $record)
}
function Invoke-ECQwenPhase {
    param([string]$Phase)
    $state=Get-ECState
    $queued=@($state.Jobs|Where-Object {$_.Phase -eq $Phase -and $_.Status -eq 'Queued'}|Sort-Object SceneId,PresetId,Repetition)
    if($Phase -eq 'QWEN_PILOT_Q36' -and $queued.Count -gt 0){
        $pilotModel=Get-ECQwenDefinition -ModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL'
        $queued=@(Get-ECQwenOrderedPilotJobs -Jobs $queued -Model $pilotModel -PilotDefinition $script:ECManifest.QwenPilot)
    }
    if($queued.Count -eq 0){Write-Host ('No queued Qwen jobs in '+$Phase+'.') -ForegroundColor Yellow;return}
    $models=@($queued|Select-Object -ExpandProperty ModelId -Unique)
    foreach($modelId in $models){
        $modelJobs=@($queued|Where-Object {$_.ModelId -eq $modelId})
        try{$runtime=Get-ECQwenRuntimeInfo -ModelId $modelId}catch{
            $failure=$_.Exception.Message
            $live=Get-ECState
            foreach($original in $modelJobs){
                $job=@($live.Jobs|Where-Object {$_.JobId -eq $original.JobId})|Select-Object -First 1
                if($null -ne $job -and $job.Status -eq 'Queued'){
                    $job.Status='HeldForRepair';$job.LastError=$failure
                    $job.HoldReason='Shared Qwen model/runtime gate failure before generation; this model lane is held.'
                    $job.CompletedAt=(Get-Date).ToString('o')
                    $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;Status='HeldForRepair';FailureScope='SharedRuntime';Error=$failure;CompletedAt=$job.CompletedAt;GenerationDispatched=$false})
                }
            }
            Save-ECCampaignState -State $live
            Write-Host ('Held all queued jobs for '+$modelId+'; Qwen runtime definition/gate failed before generation: '+$failure) -ForegroundColor Red
            continue
        }
        $ceiling=Start-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace -MaximumPerformancePercent ([int]$script:ECManifest.ExecutionPolicy.ProcessorMaximumPerformanceCeilingPercent)
        $previousRunId=''
        if(Test-Path -LiteralPath $runtime.StatePath -PathType Leaf){
            try{$previousRunId=[string](Get-Content -LiteralPath $runtime.StatePath -Raw -Encoding UTF8|ConvertFrom-Json).RunId}catch{}
        }
        try{
            try{
                Assert-ECNoKoboldRuntime
                $runtime=Start-ECQwenRuntime -Runtime $runtime -ContextTokens ([int]$runtime.Context)
            }catch{
                $startupFailure=$_.Exception.Message
                $live=Get-ECState
                foreach($original in $modelJobs){
                    $job=@($live.Jobs|Where-Object {$_.JobId -eq $original.JobId})|Select-Object -First 1
                    if($null -ne $job -and $job.Status -eq 'Queued'){
                        $job.Status='HeldForRepair';$job.LastError=$startupFailure
                        $job.HoldReason='Shared Qwen runtime startup/API identity/context verification failed; all jobs for this model are held.'
                        $job.CompletedAt=(Get-Date).ToString('o')
                        $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;Status='HeldForRepair';FailureScope='SharedRuntime';Error=$startupFailure;CompletedAt=$job.CompletedAt;GenerationDispatched=$false})
                    }
                }
                Save-ECCampaignState -State $live
                Write-Host ('Held all queued jobs for '+$modelId+' after runtime startup verification failed: '+$startupFailure) -ForegroundColor Red
                continue
            }
            foreach($original in $modelJobs){
                $live=Get-ECState
                $job=@($live.Jobs|Where-Object {$_.JobId -eq $original.JobId})|Select-Object -First 1
                if($null -eq $job -or $job.Status -ne 'Queued'){continue}
                $job.Status='Running';$job.Attempts=[int]$job.Attempts+1;$job.StartedAt=(Get-Date).ToString('o');Save-ECCampaignState -State $live
                try{
                    $sceneInfo=Get-ECScene -SceneId ([string]$job.SceneId)
                    $record=Invoke-ECQwenJob -Runtime $runtime -Job $job -SceneInfo $sceneInfo
                    $job.RunId=$record.RunId;$job.EvidencePath=$record.EvidencePath;$job.CompletedAt=$record.CompletedAt
                    if($record.Status -eq 'Completed'){$job.Status='Completed'}else{$job.Status='CompletedWithWarnings';$job.LastError=($record.Warnings -join '; ')}
                    $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;RunId=$job.RunId;Status=$job.Status;EvidencePath=$job.EvidencePath;CompletedAt=$job.CompletedAt;Error=$job.LastError})
                    Save-ECCampaignState -State $live
                    if($job.Status -eq 'CompletedWithWarnings'){
                        $warningScope='Scene'
                        if([string]$runtime.Kind -eq 'Qwen36' -and [bool]$record.PromptCountParityPassed){$warningScope='Job'}
                        $targets=Get-ECQwenHoldTargets -Jobs $live.Jobs -ModelId $modelId -SceneId ([string]$job.SceneId) -FailureScope $warningScope
                        foreach($sibling in $targets){$sibling.Status='HeldForRepair';$sibling.HoldReason=$(if($warningScope -eq 'Scene'){'Same-scene rendered-prompt preflight/parity failure; all four conditions for this scene are held.'}else{'This individual request completed with warnings; independent scene and preset lanes remain eligible.'})}
                        if($targets.Count -gt 0){Save-ECCampaignState -State $live}
                    }
                }catch{
                    $job.Status='HeldForRepair';$job.LastError=$_.Exception.Message;$job.CompletedAt=(Get-Date).ToString('o')
                    $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;Status='HeldForRepair';Error=$job.LastError;CompletedAt=$job.CompletedAt})
                    $failureScope='Scene'
                    if([string]$runtime.Kind -eq 'Qwen36'){$failureScope=Get-ECQwenFailureScope -Message $job.LastError}
                    $targets=Get-ECQwenHoldTargets -Jobs $live.Jobs -ModelId $modelId -SceneId ([string]$job.SceneId) -FailureScope $failureScope
                    foreach($dependent in $targets){
                        $dependent.Status='HeldForRepair'
                        if($failureScope -eq 'SharedRuntime'){$dependent.HoldReason='Shared Qwen runtime identity/context/ownership failure; all queued jobs for this model are held.'}
                        else{$dependent.HoldReason='Scene-local context/tokenizer/prompt/transport failure; unrelated scenes remain queued.'}
                    }
                    Save-ECCampaignState -State $live
                    Write-Host ('Held '+$job.LaneId+': '+$job.LastError) -ForegroundColor Red
                }
            }
        }finally{
            $newRunId=''
            $newPid=0
            if(Test-Path -LiteralPath $runtime.StatePath -PathType Leaf){
                try{$liveState=Get-Content -LiteralPath $runtime.StatePath -Raw -Encoding UTF8|ConvertFrom-Json;$newRunId=[string]$liveState.RunId;$newPid=[int]$liveState.ProcessId}catch{}
            }
            if($newPid -gt 0 -and $newRunId -ne $previousRunId){
                try{Stop-ECQwenRuntime -Runtime $runtime|Out-Null}catch{Write-Host ('CRITICAL: new Qwen run unload/stop cleanup not confirmed; owner state retained for recovery. '+$_.Exception.Message) -ForegroundColor Red}
            }
            try{$restore=Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace;Write-Host ('Processor ceiling restore: '+$restore.Status+' | '+$restore.Message) -ForegroundColor Green}
            catch{Write-Host ('CRITICAL: exact processor ceiling restore failed; recovery journal preserved: '+$_.Exception.Message) -ForegroundColor Red;throw}
        }
    }
}
function Release-ECQwenFullQueue {
    param([string]$ModelId,[string]$ReleaseUnit='')
    if($ModelId -like 'Qwen3.6*'){
        if([string]::IsNullOrWhiteSpace($ReleaseUnit)){
            $ReleaseUnit=Read-Host 'Release unit: BASELINE:BM-CHRON-001, BASELINE:BM-SYNTH-001, BASELINE:BM-WRITE-001, BASELINE:BM-SEMANTIC-001, PRESET-A, PRESET-B, or PRESET-C'
        }
        Release-ECQwen36PilotUnit -ReleaseUnit $ReleaseUnit
        return
    }
    $state=Get-ECState
    $model=Get-ECQwenDefinition -ModelId $ModelId
    $phase='QWEN_PILOT_Q4';if($ModelId -like 'Qwen3.6*'){$phase='QWEN_PILOT_Q36'}
    $pilot=@($state.Jobs|Where-Object {$_.Phase -eq $phase -and $_.Status -in @('Completed','CompletedWithWarnings')})
    if($pilot.Count -ne 7 -or @($pilot|Where-Object {$_.Status -ne 'Completed'}).Count -gt 0){throw 'All seven pilot jobs must complete without warnings before release.'}
    if(@($pilot|Where-Object {$_.ReviewStatus -ne 'APPROVE'}).Count -gt 0){throw 'Each of the seven pilot outputs must be individually reviewed and marked APPROVE in the review menu before full-queue release.'}
    $answer=Read-Host ('Review all seven pilot outputs for '+$ModelId+' and type APPROVE to create the 48-run matrix')
    if($answer -cne 'APPROVE'){Write-Host 'Full queue remains unreleased.' -ForegroundColor Yellow;return}
    if($null -eq $state.PilotReviews.PSObject.Properties[$ModelId]){$state.PilotReviews|Add-Member -NotePropertyName $ModelId -NotePropertyValue ([pscustomobject]@{Decision='APPROVE';ReviewedAt=(Get-Date).ToString('o');Reviewer='Local operator'})}
    else{$state.PilotReviews.$ModelId.Decision='APPROVE';$state.PilotReviews.$ModelId.ReviewedAt=(Get-Date).ToString('o')}
    $reuseCount=0
    foreach($scene in @($script:ECManifest.QwenScenes)){
        $pilotJob=@($pilot|Where-Object {$_.SceneId -eq $scene.BenchmarkId -and $_.LaneType -eq 'PilotBaseline'})|Select-Object -First 1
        $reuse=$null
        if($pilotJob -and (Test-Path -LiteralPath $pilotJob.EvidencePath -PathType Leaf)){
            $rec=Get-Content -LiteralPath $pilotJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
            $expectedRuntimeHash='';$expectedModelHash=''
            if($ModelId -like 'Qwen3.6*'){$gate=Get-Content -LiteralPath (Join-Path $script:ECWorkspace 'Launcher\State\Qwen36RustingStrata189Gate.json') -Raw -Encoding UTF8|ConvertFrom-Json;$expectedRuntimeHash=$gate.RuntimeSha256;$expectedModelHash=$gate.ModelSha256}
            else{$gate=Get-Content -LiteralPath (Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataGate.json') -Raw -Encoding UTF8|ConvertFrom-Json;$expectedRuntimeHash=$gate.Runtime.Sha256;$expectedModelHash=$gate.FirstShard.Sha256}
            $sceneNow=Get-ECScene -SceneId $scene.BenchmarkId
            $expectedPromptHash=Get-ECHashText -Text (([string]$sceneNow.Scene.SystemPrompt)+[Environment]::NewLine+[string]$sceneNow.Scene.UserPrompt)
            $expectedParameters=ConvertTo-ECJson -Object $model.BaselinePreset.Parameters
            $actualParameters=ConvertTo-ECJson -Object $rec.PresetParameters
            $exact=($rec.ModelId -eq $ModelId -and $rec.RuntimeSHA256 -eq $expectedRuntimeHash -and $rec.ModelSHA256 -eq $expectedModelHash -and $rec.SceneSHA256 -eq $sceneNow.SHA256 -and $rec.PromptSHA256 -eq $expectedPromptHash -and $rec.ContextTokens -eq 4096 -and $rec.RequestedMaxTokens -eq $scene.MaxTokens -and $rec.PresetId -eq $model.BaselinePreset.Id -and $actualParameters -eq $expectedParameters -and $rec.RunnerSHA256 -eq $script:ECRunnerHash -and $rec.FinishReason -eq 'stop' -and $rec.ContextFitConfirmed -eq $true -and -not [string]::IsNullOrWhiteSpace([string]$rec.ApiModelId) -and [string]$rec.Status -eq 'Completed')
            if($exact){$reuse=$rec}
        }
        $conditions=@([pscustomobject]@{Id=$model.BaselinePreset.Id;Parameters=$model.BaselinePreset.Parameters})+@($model.CompoundPresets)
        foreach($condition in $conditions){for($rep=1;$rep -le 3;$rep++){
            $job=New-ECJob -Phase $(if($ModelId -like 'Qwen3.6*'){'QWEN_FULL_Q36'}else{'QWEN_FULL_Q4'}) -ModelId $ModelId -SceneId $scene.BenchmarkId -PresetId $condition.Id -Parameters $condition.Parameters -Repetition $rep -LaneType 'FullMatrix'
            if($condition.Id -eq $model.BaselinePreset.Id -and $rep -eq 1 -and $null -ne $reuse){$job.Status='Completed';$job.RunId=$reuse.RunId;$job.EvidencePath=$reuse.EvidencePath;$job.ReuseFromPilotRunId=$reuse.RunId;$job.CompletedAt=(Get-Date).ToString('o');$job.HoldReason='Pilot baseline reused after exact model/runtime/scene/context/output/preset/runner checks.';$reuseCount++}
            $state.Jobs=@($state.Jobs)+@($job)
        }}
    }
    Save-ECCampaignState -State $state
    Write-Host ('Full Qwen matrix released. 48 cells; reused '+$reuseCount+' pilot baseline runs; additional generation count='+(48-$reuseCount)+'.') -ForegroundColor Green
}
function Invoke-ECLegacyCore {
    $state=Get-ECState
    $pending=@($state.Jobs|Where-Object {$_.Phase -eq 'LEGACY_CORE' -and $_.Status -eq 'Queued'})
    if($pending.Count -eq 0){Write-Host 'No queued legacy core jobs.' -ForegroundColor Yellow;return}
    Invoke-ECLegacyPhase -Phase 'LEGACY_CORE'
}
function Release-ECNemotronConditional {
    $state=Get-ECState
    $core=@($state.Jobs|Where-Object {$_.Phase -eq 'LEGACY_CORE' -and $_.ModelId -eq 'Nemotron-3-Nano-4B' -and $_.SceneId -eq 'BM-CHRON-001'})
    if($core.Count -ne 6 -or @($core|Where-Object {$_.Status -ne 'Completed' -or $_.ReviewStatus -ne 'APPROVE'}).Count -gt 0){throw 'All six Nemotron N1/N4 core outputs must complete and be individually reviewed APPROVE before conditional release.'}
    $n4=@($core|Where-Object {$_.PresetId -eq 'NEMO-N4-SPECB'})
    $n1=@($core|Where-Object {$_.PresetId -eq 'NEMO-N1-BASE'})
    if($n4.Count -ne 3 -or $n1.Count -ne 3){throw 'Expected three official N1 baseline and three N4 candidate core results.'}
    $jobs=@($state.Jobs|Where-Object {$_.Phase -eq 'NEMOTRON_CONDITIONAL' -and $_.Status -eq 'HeldForReview'})
    if($jobs.Count -ne 6){throw 'Conditional Nemotron batch not found or already released.'}
    $rationale=Read-Host 'Record why N4 is repeatably better than official N1 without a hard provenance/constraint failure'
    if([string]::IsNullOrWhiteSpace($rationale)){throw 'A human comparison rationale is required; conditional lane remains held.'}
    $answer=Read-Host 'Type RELEASE-NEMOTRON-CONDITIONAL to release six one-factor follow-ups'
    if($answer -cne 'RELEASE-NEMOTRON-CONDITIONAL'){return}
    foreach($job in $jobs){$job.Status='Queued';$job.HoldReason='Human-reviewed repeatable N4 advantage; rationale='+$rationale}
    if($null -eq $state.PSObject.Properties['ConditionalReleaseNotes']){$state|Add-Member -NotePropertyName ConditionalReleaseNotes -NotePropertyValue ([pscustomobject]@{})}
    $state.ConditionalReleaseNotes|Add-Member -NotePropertyName Nemotron -NotePropertyValue ([pscustomobject]@{Rationale=$rationale;ReleasedAt=(Get-Date).ToString('o');CoreRunIds=@($core|ForEach-Object {$_.RunId})}) -Force
    Save-ECCampaignState -State $state
}
function Release-ECWinnerCrossValidation {
    param([ValidateSet('Gemma-4-26B-A4B','Phi-4-mini-instruct')][string]$ModelId,[string]$WinnerPresetId)
    $model=Get-ECModelDefinition -ModelId $ModelId
    $allowed=@($model.PrimaryConditions|ForEach-Object {$_.Id})
    if($allowed -notcontains $WinnerPresetId){throw 'Selected winner is not one of the tested primary conditions.'}
    $stateBefore=Get-ECState
    $primary=@($stateBefore.Jobs|Where-Object {$_.ModelId -eq $ModelId -and $_.SceneId -eq $model.PrimaryScene})
    if($primary.Count -eq 0 -or @($primary|Where-Object {$_.Status -ne 'Completed' -or $_.ReviewStatus -ne 'APPROVE'}).Count -gt 0){throw 'Every primary-ladder output must complete and be individually reviewed APPROVE before selecting the winner.'}
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.ModelId -eq $ModelId -and $_.LaneType -eq 'WinnerCrossValidation' -and $_.Status -eq 'HeldForReview'})
    if($jobs.Count -ne 3){throw 'Expected exactly three held winner cross-validation requests.'}
    $winner=@($model.PrimaryConditions|Where-Object {$_.Id -eq $WinnerPresetId})|Select-Object -First 1
    foreach($job in $jobs){$job.PresetId=$WinnerPresetId;$job.Parameters=$winner.Parameters;$job.JobId=$job.Phase+'|'+$job.ModelId+'|'+$job.SceneId+'|'+$WinnerPresetId+'|R'+$job.Repetition;$job.Status='Queued';$job.HoldReason='Released after human winner selection: '+$WinnerPresetId}
    $state.WinnerSelections|Add-Member -NotePropertyName $ModelId -NotePropertyValue ([pscustomobject]@{WinnerPresetId=$WinnerPresetId;SelectedAt=(Get-Date).ToString('o')}) -Force
    Save-ECCampaignState -State $state
}
function Set-ECJobReview {
    param([string]$RunId,[ValidateSet('APPROVE','HOLD','REJECT')][string]$Decision,[string]$Comment='')
    $state=Get-ECState
    $job=@($state.Jobs|Where-Object {$_.RunId -eq $RunId})|Select-Object -First 1
    if($null -eq $job -or -not(Test-Path -LiteralPath $job.EvidencePath -PathType Leaf)){throw 'RunId/evidence file not found in campaign index.'}
    if([string]$job.Phase -eq 'BM_DISTILL_PACKET' -and $Decision -eq 'APPROVE'){
        $packet=Get-Content -LiteralPath $job.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
        if([string]$job.Status -ne 'Completed' -or $null -eq $packet.ComponentPacketValidation -or $packet.ComponentPacketValidation.Passed -ne $true){throw 'Packet approval requires completed generation and deterministic PASS.'}
        if([string]::IsNullOrWhiteSpace($Comment)){throw 'Human semantic-review comment is required for BM-DISTILL packet approval.'}
    }
    $reviewedAt=Get-Date
    $review=[pscustomobject]@{RunId=$RunId;Decision=$Decision;Comment=$Comment;ReviewedAt=$reviewedAt.ToString('o');Reviewer='Local operator'}
    $reviewPath=Join-Path $script:ECReviewRoot ($RunId+'.review.'+$reviewedAt.ToString('yyyyMMdd_HHmmss_fff')+'.json')
    Write-ECJson -Object $review -Path $reviewPath -NoOverwrite
    if($null -eq $job.PSObject.Properties['ReviewHistory']){$job|Add-Member -NotePropertyName ReviewHistory -NotePropertyValue @()}
    $job.ReviewHistory=@($job.ReviewHistory)+@($review)
    $job.ReviewStatus=$Decision;$job.ReviewPath=$reviewPath
    Save-ECCampaignState -State $state
}
function Resume-ECInterruptedJobs {
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.Status -eq 'Interrupted'})
    if($jobs.Count -eq 0){Write-Host 'No interrupted campaign jobs.' -ForegroundColor Yellow;return}
    $answer=Read-Host ('After checking the previous attempt/evidence, type RESUME to requeue '+$jobs.Count+' interrupted jobs')
    if($answer -cne 'RESUME'){return}
    foreach($job in $jobs){$job.Status='Queued';$job.HoldReason='Explicit RESUME after process interruption; previous attempt remains in AttemptHistory.'}
    Save-ECCampaignState -State $state
}
function Resume-ECHeldLane {
    param([string]$ModelId,[string]$SceneId)
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.ModelId -eq $ModelId -and $_.SceneId -eq $SceneId -and $_.Status -eq 'HeldForRepair'})
    if($jobs.Count -eq 0){Write-Host 'No held jobs found for that model/scene.' -ForegroundColor Yellow;return}
    $answer=Read-Host ('After repairing the cause and reviewing prior evidence, type RESUME to release '+$jobs.Count+' held jobs')
    if($answer -cne 'RESUME'){return}
    foreach($job in $jobs){$job.Status='Queued';$job.HoldReason='Manually resumed after repair; prior attempts remain in AttemptHistory.'}
    Save-ECCampaignState -State $state
}
function Invoke-ECQwen4TechnicalQualification {
    Assert-ECNoKoboldRuntime
    $ceiling=Start-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace -MaximumPerformancePercent ([int]$script:ECManifest.ExecutionPolicy.ProcessorMaximumPerformanceCeilingPercent)
    try{
        $model=Get-ECQwenDefinition -ModelId 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS'
        $life=Join-Path $script:ECQwenModuleRoot 'Qwen4RustingStrataLifecycle.ps1'
        if(-not(Test-Path -LiteralPath $life -PathType Leaf)){throw 'Qwen4 lifecycle adapter is missing.'}
        . $life
        $gatePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataGate.json'
        $statePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataServer.json'
        $null=Invoke-Qwen4TechnicalQualification -WorkspaceRoot $script:ECWorkspace -ModelDefinition $model -GatePath $gatePath -StatePath $statePath -RunRoot $script:ECRunRoot
        $state=Get-ECState
        foreach($job in @($state.Jobs|Where-Object {$_.Phase -eq 'QWEN_PILOT_Q4' -and $_.Status -eq 'HeldForRepair'})){$job.Status='Queued';$job.HoldReason='Technical Qwen4 exact-input/runtime/API/unload/stop qualification passed.'}
        Save-ECCampaignState -State $state
        Write-Host 'Qwen4 cleared for its seven-request semantic pilot only.' -ForegroundColor Green
    }finally{
        $restore=Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace
        Write-Host ('Qwen4 technical qualification processor ceiling restore: '+$restore.Status+' | '+$restore.Message) -ForegroundColor Green
    }
}
function Show-ECCampaignStatus {
    $state=Get-ECState
    Write-Host ''
    Write-Host 'INTEGRATED EXECUTION CAMPAIGN v0.5' -ForegroundColor Cyan
    Write-Host ('Manifest SHA-256: '+$script:ECManifestHash) -ForegroundColor DarkGray
    foreach($group in @($state.Jobs|Group-Object Phase)){
        $counts=@($group.Group|Group-Object Status|ForEach-Object {$_.Name+'='+$_.Count}) -join ', '
        Write-Host ($group.Name+': '+$counts)
    }
    Write-Host 'Qwen pilot reviews:'
    foreach($model in @($script:ECManifest.QwenModels)){
        $decision=Get-ECProperty -Object $state.PilotReviews -Name ([string]$model.ModelId) -Default $null
        $text='PENDING';if($null -ne $decision){$text=[string]$decision.Decision}
        Write-Host ('  '+$model.ModelId+': '+$text)
    }
    Write-Host ''
}
function Export-ECReviewPacket {
    $state=Get-ECState
    $records=@()
    foreach($job in @($state.Jobs|Where-Object {$_.EvidencePath -and (Test-Path -LiteralPath $_.EvidencePath -PathType Leaf)})){
        $run=Get-Content -LiteralPath $job.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
        $records+=@([pscustomobject]@{JobId=$job.JobId;RunId=$job.RunId;Phase=$job.Phase;ModelId=$job.ModelId;SceneId=$job.SceneId;PresetId=$job.PresetId;Repetition=$job.Repetition;Status=$job.Status;EvidencePath=$job.EvidencePath;VisibleOutput=$run.VisibleOutput;ReasoningContent=$run.ReasoningContent;Warnings=$run.Warnings})
    }
    $packet=[pscustomobject]@{CampaignId=$state.CampaignId;CreatedAt=(Get-Date).ToString('o');ManifestSHA256=$script:ECManifestHash;RunnerSHA256=$script:ECRunnerHash;PilotReviews=$state.PilotReviews;WinnerSelections=$state.WinnerSelections;ComponentReviews=(Get-ECProperty -Object $state -Name 'ComponentReviews' -Default $null);Runs=$records}
    $path=Join-Path $script:ECReviewRoot ('CampaignReview_'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.json')
    Write-ECJson -Object $packet -Path $path -NoOverwrite
    Write-Host ('Review packet created: '+$path) -ForegroundColor Green
    Start-Process -FilePath 'explorer.exe' -ArgumentList ('"'+$script:ECReviewRoot+'"')|Out-Null
}
function Get-ECRouteFixtureResult {
    param([ValidateSet('A','B')][string]$Scenario)
    $safety=512;$auditWindow=12288;$auditMaxOutput=768
    if($Scenario -eq 'A'){
        $inputTokens=11300;$requestedOutputTokens=640;$required=$inputTokens+$requestedOutputTokens+$safety
        $distillInput=11300;$distillMaxOutput=3072;$distillWindow=16384;$distillRequired=$distillInput+$distillMaxOutput+$safety
        $passed=($required -gt $auditWindow) -and ($distillRequired -le $distillWindow) -and ($requestedOutputTokens -le $auditMaxOutput)
        return [pscustomobject]@{Scenario='A';InputTokens=$inputTokens;RequestedOutputTokens=$requestedOutputTokens;SafetyMarginTokens=$safety;AuditContextWindow=$auditWindow;AuditRequiredTokens=$required;DirectAuditFits=$false;DistillerInputTokens=$distillInput;DistillerMaxOutputTokens=$distillMaxOutput;DistillerContextWindow=$distillWindow;DistillerRequiredTokens=$distillRequired;DistillerFits=($distillRequired -le $distillWindow);Route=@('DISTILL-4B','AUDIT-26B');Qualification='SyntheticOnly';Passed=[bool]$passed;Note='The distilled packet must be recounted before AUDIT-26B; no token count is assumed for its output.'}
    }
    $inputTokens=5500;$requestedOutputTokens=640;$required=$inputTokens+$requestedOutputTokens+$safety;$fits=$required -le $auditWindow
    return [pscustomobject]@{Scenario='B';InputTokens=$inputTokens;RequestedOutputTokens=$requestedOutputTokens;SafetyMarginTokens=$safety;AuditContextWindow=$auditWindow;AuditRequiredTokens=$required;DirectAuditFits=[bool]$fits;Route=@('AUDIT-26B');Qualification='SyntheticOnly';Passed=[bool]$fits;Note='Direct qualified auditor route; no distiller or writer is added.'}
}
function Invoke-ECRouteFixturePhase {
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.Phase -eq 'BM_ROUTE_FIXTURE' -and $_.Status -eq 'Queued'})
    if($jobs.Count -eq 0){Write-Host 'No queued BM-ROUTE-001 synthetic fixtures.' -ForegroundColor Yellow;return}
    $sceneInfo=Get-ECScene -SceneId 'BM-ROUTE-001'
    foreach($original in $jobs){
        $live=Get-ECState;$job=@($live.Jobs|Where-Object {$_.JobId -eq $original.JobId})|Select-Object -First 1
        if($null -eq $job -or $job.Status -ne 'Queued'){continue}
        $job.Status='Running';$job.Attempts=[int]$job.Attempts+1;$job.StartedAt=(Get-Date).ToString('o');Save-ECCampaignState -State $live
        try{
            $route=Get-ECRouteFixtureResult -Scenario ([string]$job.Parameters.Scenario)
            $runId=(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
            $record=[pscustomobject]@{SchemaVersion=1;RunId=$runId;CampaignId=$script:ECManifest.CampaignId;Phase=$job.Phase;ComponentId=$job.ComponentId;ExecutionKind='DeterministicFixture';GenerativeCalls=0;LaneId=$job.LaneId;LaneType=$job.LaneType;ModelId='DeterministicController';RuntimeId='None';SceneId=$job.SceneId;ScenePath=$sceneInfo.Path;SceneSHA256=$sceneInfo.SHA256;PresetId=$job.PresetId;Scenario=[string]$job.Parameters.Scenario;RouteEvidence=$route;SourceVersion=[string]$sceneInfo.Scene.SourceVersion;Status=$(if($route.Passed){'Completed'}else{'CompletedWithWarnings'});SyntheticOnly=$true;RoleQualificationChanged=$false;SemanticStatus='PENDING_HUMAN_REVIEW';StartedAt=$job.StartedAt;CompletedAt=(Get-Date).ToString('o');HumanReview='Pending';RunnerSHA256=$script:ECRunnerHash;CreatedAt=(Get-Date).ToString('o')}
            $saved=Save-ECRunRecord -Record $record
            $job.RunId=$saved.RunId;$job.EvidencePath=$saved.EvidencePath;$job.CompletedAt=$saved.CompletedAt;$job.Status=$saved.Status
            $job.LastError=$(if($saved.Status -eq 'Completed'){''}else{'Synthetic route fixture failed.'})
            $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;RunId=$job.RunId;Status=$job.Status;EvidencePath=$job.EvidencePath;CompletedAt=$job.CompletedAt;Error=$job.LastError})
            Save-ECCampaignState -State $live
        }catch{$job.Status='HeldForRepair';$job.LastError=$_.Exception.Message;$job.CompletedAt=(Get-Date).ToString('o');Save-ECCampaignState -State $live}
    }
}
function Invoke-ECComponentPilots {
    param([switch]$RunTrack,[switch]$RunRoute)
    if($RunTrack){Invoke-ECLegacyPhase -Phase 'BM_TRACK_PILOT'}
    if($RunRoute){Invoke-ECRouteFixturePhase}
}
function Release-ECComponentDistillCandidate {
    param([ValidateSet('Phi-4-mini-instruct','Nemotron-3-Nano-4B')][string]$ModelId,[Parameter(Mandatory=$true)][string]$Rationale)
    if([string]::IsNullOrWhiteSpace($Rationale)){throw 'A human selection rationale is required.'}
    $state=Get-ECState
    $trackAll=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-TRACK-001' -and $_.SceneId -eq 'BM-TRACK-001'})
    if($trackAll.Count -ne 2 -or @($trackAll|Where-Object {$_.Status -notin @('Completed','CompletedWithWarnings') -or $_.ReviewStatus -eq 'Pending'}).Count -gt 0){throw 'Both TRACK candidates must complete and receive individual review before helper selection.'}
    $track=@($trackAll|Where-Object {$_.ModelId -eq $ModelId -and $_.Status -eq 'Completed' -and $_.ReviewStatus -eq 'APPROVE'})
    if($track.Count -ne 1){throw 'Selected helper must pass BM-TRACK and receive APPROVE.'}
    $role=Get-ECModelDefinition -ModelId $ModelId
    $roleEvidence=@($state.Jobs|Where-Object {$_.Phase -eq 'LEGACY_CORE' -and $_.ModelId -eq $ModelId -and $_.SceneId -eq [string]$role.PrimaryScene -and $_.Status -eq 'Completed' -and $_.ReviewStatus -eq 'APPROVE' -and $_.EvidencePath -and (Test-Path -LiteralPath $_.EvidencePath -PathType Leaf)})
    if($roleEvidence.Count -lt 1){throw ('Human-approved v0.5 primary-scene role evidence is required before selecting '+$ModelId+' as the distiller.')}
    $packetJobs=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_PACKET'})
    if($packetJobs.Count -ne 2){throw 'Expected exactly two held candidate packet lanes.'}
    $selected=@($packetJobs|Where-Object {$_.ModelId -eq $ModelId -and $_.Status -eq 'HeldForReview'})
    if($selected.Count -ne 1){throw 'Selected distiller is missing, already released, or not independently held.'}
    foreach($job in $packetJobs){if($job.ModelId -eq $ModelId){$job.Status='Queued';$job.HoldReason='Selected after BM-TRACK-001 human approval: '+$Rationale}else{$job.HoldReason='Not selected for BM-DISTILL-001; remains held. '+$Rationale}}
    if($null -eq $state.PSObject.Properties['ComponentReviews']){$state|Add-Member -NotePropertyName ComponentReviews -NotePropertyValue ([pscustomobject]@{})}
    $state.ComponentReviews|Add-Member -NotePropertyName BM_DISTILL_HELPER -NotePropertyValue ([pscustomobject]@{ModelId=$ModelId;Rationale=$Rationale;SelectedAt=(Get-Date).ToString('o')}) -Force
    Save-ECCampaignState -State $state
}
function Release-ECComponentDistillContinuation {
    $state=Get-ECState
    $reviews=Get-ECProperty -Object $state -Name 'ComponentReviews' -Default $null
    $selection=Get-ECProperty -Object $reviews -Name 'BM_DISTILL_HELPER' -Default $null
    if($null -eq $selection){throw 'No human-selected BM-DISTILL helper exists.'}
    $modelId=[string]$selection.ModelId
    $packetJob=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_PACKET' -and $_.ModelId -eq $modelId})|Select-Object -First 1
    if($null -eq $packetJob -or $packetJob.Status -ne 'Completed' -or $packetJob.ReviewStatus -ne 'APPROVE'){throw 'Selected packet must complete and receive APPROVE after deterministic and semantic review.'}
    $packet=Get-Content -LiteralPath $packetJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
    if($null -eq $packet.ComponentPacketValidation -or $packet.ComponentPacketValidation.Passed -ne $true){throw 'Selected packet deterministic gate did not pass.'}
    $pair=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_GEMMA_COMPARE'})
    if($pair.Count -ne 2 -or @($pair|Where-Object {$_.Status -ne 'HeldForReview'}).Count -gt 0){throw 'Expected two held direct/assisted Gemma arms.'}
    foreach($job in $pair){
        $job.Status='Queued';$job.DistillerRunId=[string]$packetJob.RunId;$job.DistillerModelId=$modelId
        $job.DistillerEvidencePath=[string]$packetJob.EvidencePath;$job.PacketSHA256=[string]$packet.ComponentPacketSHA256
        $job.HoldReason='Released after deterministic packet PASS and human semantic approval.'
    }
    $reviews|Add-Member -NotePropertyName BM_DISTILL_CONTINUATION_RELEASE -NotePropertyValue ([pscustomobject]@{ModelId=$modelId;PacketRunId=$packetJob.RunId;ReleasedAt=(Get-Date).ToString('o');ReviewPath=$packetJob.ReviewPath}) -Force
    Save-ECCampaignState -State $state
}
function Test-ECDistillPairContextFit {
    Assert-ECNoQwenRuntime
    $state=Get-ECState
    $pair=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_GEMMA_COMPARE' -and $_.Status -eq 'Queued'})
    if($pair.Count -ne 2){throw 'Both paired Gemma arms must be queued together.'}
    $direct=@($pair|Where-Object {$_.PresetId -eq 'GEMMA-DISTILL-DIRECT'})|Select-Object -First 1
    $assisted=@($pair|Where-Object {$_.PresetId -eq 'GEMMA-DISTILL-ASSISTED'})|Select-Object -First 1
    if($null -eq $direct -or $null -eq $assisted){throw 'Direct/assisted Gemma pair is incomplete.'}
    try{
        $model=Get-ECModelDefinition -ModelId 'Gemma-4-26B-A4B'
        $binding=Get-ECModelBinding -Model $model
        if(-not(Start-OrSwitchModel -TargetModelFile ([string]$binding.ModelFile) -Quiet -ContextSizeOverride 3072)){throw 'Runtime Manager could not load Gemma at exact 3072 context.'}
        $active=Get-LocalAIActiveModelContext -WorkspaceRoot $script:ECWorkspace -BaseUrl $script:ECBaseUrl -Port ([int]([uri]$script:ECBaseUrl).Port)
        if(-not [string]::Equals([string]$active.ModelFile,[string]$binding.ModelFile,[StringComparison]::OrdinalIgnoreCase)){throw 'Active Gemma model identity mismatch.'}
        $live=Get-LocalAIKoboldContextLimit -BaseUrl $script:ECBaseUrl
        if([int]$live -ne 3072){throw ('AppliedContextMismatch: expected 3072, found '+$live)}
        $resolved=Get-LocalAIModelGenerationProfile -WorkspaceRoot $script:ECWorkspace -ModelContext $active
        foreach($job in @($direct,$assisted)){
            $sceneInfo=Get-ECDistillContinuationSceneInfo -Job $job
            $plan=Get-ECContextPlan -ModelId ([string]$job.ModelId) -ModelFile ([string]$binding.ModelFile) -Profile $resolved.Profile -SceneInfo $sceneInfo -RequiredContextTokens 3072
            if([int]$plan.ContextTokens -ne 3072 -or [int]$plan.MaxTokens -ne 700){throw 'Exact paired context/output contract is not 3072/700.'}
            $job.ContextTokens=[int]$plan.ContextTokens;$job.ContextPlanHash=[string]$plan.PlanSHA256;$job.PromptTokens=[int]$plan.PromptTokens
        }
        Save-ECCampaignState -State $state
        Write-Host ('Context preflight passed: direct='+$direct.PromptTokens+'; assisted='+$assisted.PromptTokens+'; exact context 3072; output 700.') -ForegroundColor Green
        return $true
    }catch{
        $reason=$_.Exception.Message;$status='HeldForRepair'
        if($reason -match '(?i)ContextFitFailure|NoSafeContext|AppliedContextMismatch'){$status='HeldNoSafeContext'}
        foreach($job in @($direct,$assisted)){$job.Status=$status;$job.HoldReason='Paired comparison not dispatched: '+$reason;$job.CompletedAt=(Get-Date).ToString('o')}
        Save-ECCampaignState -State $state
        Write-Host ('Both comparison arms held; no Gemma generation dispatched. '+$reason) -ForegroundColor Yellow
        return $false
    }
}
function Invoke-ECComponentDistillPacket {Invoke-ECLegacyPhase -Phase 'BM_DISTILL_PACKET'}
function Invoke-ECComponentDistillComparison {
    if(-not(Test-ECDistillPairContextFit)){return}
    Invoke-ECLegacyPhase -Phase 'BM_DISTILL_GEMMA_COMPARE'
    $state=Get-ECState
    $pair=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_GEMMA_COMPARE'})
    $directJob=@($pair|Where-Object {$_.PresetId -eq 'GEMMA-DISTILL-DIRECT'})|Select-Object -First 1
    $assistedJob=@($pair|Where-Object {$_.PresetId -eq 'GEMMA-DISTILL-ASSISTED'})|Select-Object -First 1
    if($null -eq $directJob -or $null -eq $assistedJob -or $directJob.Status -notin @('Completed','CompletedWithWarnings') -or $assistedJob.Status -notin @('Completed','CompletedWithWarnings')){Write-Host 'Paired comparison incomplete; no outcome record created.' -ForegroundColor Yellow;return}
    $helperJob=@($state.Jobs|Where-Object {$_.RunId -eq [string]$directJob.DistillerRunId})|Select-Object -First 1
    if($null -eq $helperJob){throw 'Selected helper job is missing from campaign state.'}
    $helper=Get-Content -LiteralPath $helperJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
    $direct=Get-Content -LiteralPath $directJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
    $assisted=Get-Content -LiteralPath $assistedJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
    $metrics=Get-ECDistillComponentEconomyMetrics -HelperRecord $helper -DirectRecord $direct -AssistedRecord $assisted -ContextTokens 3072 -SafetyMarginTokens ([int]$script:ECManifest.ContextPlanner.SafetyMarginTokens)
    $runId=(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
    $record=[pscustomobject]@{
        SchemaVersion=1;RunId=$runId;CampaignId=$script:ECManifest.CampaignId;Phase='BM_DISTILL_COMPONENT_ECONOMY_OUTCOME'
        ComponentId='BM-DISTILL-001';ExecutionKind='PairedComparison'
        HelperModelId=$helper.ModelId;HelperRunId=$helper.RunId;HelperEvidencePath=$helper.EvidencePath
        DirectModelId=$direct.ModelId;DirectRunId=$direct.RunId;DirectEvidencePath=$direct.EvidencePath
        AssistedModelId=$assisted.ModelId;AssistedRunId=$assisted.RunId;AssistedEvidencePath=$assisted.EvidencePath
        GemmaProfileId=$direct.ModelProfileId;GemmaProfileSHA256=$direct.ModelProfileSHA256
        RuntimeId=$direct.RuntimeId;RuntimeSHA256=$direct.RuntimeSHA256
        SceneId='BM-DISTILL-CONTINUATION-001';SceneSHA256=$direct.SceneSHA256;ContextTokens=3072;RequestedMaxTokens=700
        ComponentEconomy=$metrics;FinalQualityDisposition='PENDING_HUMAN_REVIEW';ContextReliefDisposition=$metrics.ContextReliefDisposition
        WorkloadReliefDisposition='PENDING_HUMAN_REVIEW';ReviewStatus='PENDING_HUMAN_REVIEW'
        HelperOutput=$helper.VisibleOutput;DirectFinalOutput=$direct.VisibleOutput;AssistedFinalOutput=$assisted.VisibleOutput
        DirectDeterministicValidation=$direct.DeterministicFinalValidation;AssistedDeterministicValidation=$assisted.DeterministicFinalValidation
        HumanReview='Pending';RunnerSHA256=$script:ECRunnerHash;CreatedAt=(Get-Date).ToString('o')
    }
    $saved=Save-ECRunRecord -Record $record
    $reviews=Get-ECProperty -Object $state -Name 'ComponentReviews' -Default $null
    if($null -eq $reviews){$state|Add-Member -NotePropertyName ComponentReviews -NotePropertyValue ([pscustomobject]@{});$reviews=$state.ComponentReviews}
    $reviews|Add-Member -NotePropertyName BM_DISTILL_COMPARISON -NotePropertyValue ([pscustomobject]@{RunId=$saved.RunId;EvidencePath=$saved.EvidencePath;CreatedAt=$saved.CreatedAt;ReviewStatus='PENDING_HUMAN_REVIEW'}) -Force
    Save-ECCampaignState -State $state
    Write-Host ('BM-DISTILL paired outcome record: '+$saved.EvidencePath) -ForegroundColor Green
}
function Set-ECDistillOutcomeReview {
    param([string]$ComparisonRunId,
        [ValidateSet('NON_INFERIOR','IMPROVED','REGRESSED','FAILED')][string]$FinalQualityDisposition,
        [ValidateSet('YES','NO')][string]$UncertaintyRetention,
        [ValidateSet('PASS','PARTIAL','FAIL')][string]$HelperWorkCorrectness,
        [ValidateSet('YES','NO')][string]$DownstreamReDerivationRequired,
        [ValidateSet('YES','NO')][string]$DownstreamHelperWorkRepeated,
        [ValidateSet('CONTEXT_RELIEF_WIN','NO_CONTEXT_RELIEF','NOT_MATERIAL','PENDING')][string]$ContextReliefDisposition,
        [ValidateSet('WORKLOAD_RELIEF_WIN','NO_WORKLOAD_RELIEF','PENDING')][string]$WorkloadReliefDisposition,
        [ValidateRange(0,7)][int]$HardObligationCoverage,
        [ValidateRange(0,12)][int]$SourceIdCoverage,
        [ValidateRange(0,100000)][int]$RepairVerificationPromptTokens,
        [ValidateRange(0,100000)][int]$RepairVerificationCompletionTokens,
        [string]$Rationale)
    if([string]::IsNullOrWhiteSpace($Rationale)){throw 'Human outcome-review rationale is required.'}
    $state=Get-ECState
    $reviews=Get-ECProperty -Object $state -Name 'ComponentReviews' -Default $null
    $reference=Get-ECProperty -Object $reviews -Name 'BM_DISTILL_COMPARISON' -Default $null
    if($null -eq $reference -or [string]$reference.RunId -ne $ComparisonRunId -or -not(Test-Path -LiteralPath ([string]$reference.EvidencePath) -PathType Leaf)){throw 'BM-DISTILL comparison evidence identity mismatch.'}
    $comparison=Get-Content -LiteralPath ([string]$reference.EvidencePath) -Raw -Encoding UTF8|ConvertFrom-Json
    $metrics=$comparison.ComponentEconomy;$qualityPass=$FinalQualityDisposition -in @('NON_INFERIOR','IMPROVED')
    if($ContextReliefDisposition -eq 'CONTEXT_RELIEF_WIN' -and ([int]$metrics.DownstreamPromptTokensSaved -le 0 -or -not $qualityPass -or $HardObligationCoverage -ne 7 -or $SourceIdCoverage -ne 12 -or $UncertaintyRetention -ne 'YES')){throw 'CONTEXT_RELIEF_WIN requires positive prompt savings, non-inferior quality and complete obligations/provenance/uncertainties.'}
    if($WorkloadReliefDisposition -eq 'WORKLOAD_RELIEF_WIN' -and (-not $qualityPass -or $HardObligationCoverage -ne 7 -or $SourceIdCoverage -ne 12 -or $UncertaintyRetention -ne 'YES' -or $HelperWorkCorrectness -ne 'PASS' -or $DownstreamReDerivationRequired -ne 'NO' -or $DownstreamHelperWorkRepeated -ne 'NO')){throw 'WORKLOAD_RELIEF_WIN requires correct helper work, no repeat/re-derivation, full coverage and non-inferior quality.'}
    $qualityCost='NO_QUALITY_IMPROVEMENT_AT_ADDITIONAL_COST'
    if($FinalQualityDisposition -eq 'IMPROVED' -and ([int]$metrics.WholeRoutePromptTokensAssisted+[int]$metrics.WholeRouteCompletionTokensAssisted -gt [int]$metrics.WholeRoutePromptTokensDirect+[int]$metrics.WholeRouteCompletionTokensDirect)){$qualityCost='QUALITY_IMPROVEMENT_AT_ADDITIONAL_COST_NOT_EFFICIENCY'}
    $review=[pscustomobject]@{
        SchemaVersion=1;ComparisonRunId=$ComparisonRunId;ReviewedAt=(Get-Date).ToString('o');Reviewer='Local operator'
        FinalQualityDisposition=$FinalQualityDisposition;QualityCostDisposition=$qualityCost
        HardObligationCoverage=[pscustomobject]@{Required=7;Retained=$HardObligationCoverage}
        SourceIdCoverage=[pscustomobject]@{Required=12;Retained=$SourceIdCoverage};UncertaintyRetention=$UncertaintyRetention
        HelperWorkCorrectness=$HelperWorkCorrectness;DownstreamReDerivationRequired=$DownstreamReDerivationRequired
        DownstreamHelperWorkRepeated=$DownstreamHelperWorkRepeated
        RepairVerificationPromptTokens=$RepairVerificationPromptTokens;RepairVerificationCompletionTokens=$RepairVerificationCompletionTokens
        RepairAndVerificationTokens=$RepairVerificationPromptTokens+$RepairVerificationCompletionTokens
        ContextReliefDisposition=$ContextReliefDisposition;WorkloadReliefDisposition=$WorkloadReliefDisposition;Rationale=$Rationale
        WholeRoutePromptTokensDirect=$metrics.WholeRoutePromptTokensDirect
        WholeRoutePromptTokensAssisted=([int]$metrics.WholeRoutePromptTokensAssisted+$RepairVerificationPromptTokens)
        WholeRouteCompletionTokensDirect=$metrics.WholeRouteCompletionTokensDirect
        WholeRouteCompletionTokensAssisted=([int]$metrics.WholeRouteCompletionTokensAssisted+$RepairVerificationCompletionTokens)
    }
    $reviewPath=Join-Path $script:ECReviewRoot ($ComparisonRunId+'.component-economy-review.'+(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'.json')
    Write-ECJson -Object $review -Path $reviewPath -NoOverwrite
    $reviews|Add-Member -NotePropertyName BM_DISTILL_OUTCOME -NotePropertyValue ([pscustomobject]@{ComparisonRunId=$ComparisonRunId;ReviewPath=$reviewPath;FinalQualityDisposition=$FinalQualityDisposition;ContextReliefDisposition=$ContextReliefDisposition;WorkloadReliefDisposition=$WorkloadReliefDisposition;ReviewedAt=$review.ReviewedAt}) -Force
    Save-ECCampaignState -State $state
}

function Test-ECKestrelDirectDefinition {
    param($Definition,$ControlDefinition)
    $errors=New-Object System.Collections.ArrayList
    if([string]$Definition.Id -ne 'Pilot_Kestrel_GemmaDirect_v0170'){[void]$errors.Add('PipelineIdMismatch')}
    if($Definition.BenchmarkOnly -ne $true){[void]$errors.Add('BenchmarkOnlyRequired')}
    if([string]$Definition.ModelBinding -ne 'StageSpecificKoboldCppModels'){[void]$errors.Add('StageSpecificModelBindingRequired')}
    if([string]$Definition.DefaultInputFile -ne [string]$ControlDefinition.DefaultInputFile){[void]$errors.Add('SourceInputMismatch')}
    if((ConvertTo-Json -InputObject $Definition.ReferenceFiles -Depth 20 -Compress) -ne (ConvertTo-Json -InputObject $ControlDefinition.ReferenceFiles -Depth 20 -Compress)){[void]$errors.Add('AuthoritativeReferencesMismatch')}
    if([string]$Definition.CalculationPlanPath -ne [string]$ControlDefinition.CalculationPlanPath){[void]$errors.Add('CalculationPlanMismatch')}
    if(@($Definition.Stages).Count -ne 1){[void]$errors.Add('SingleStageRequired')}
    if(@($ControlDefinition.Stages).Count -lt 1){[void]$errors.Add('ControlFinalStageUnavailable');return [pscustomobject]@{Passed=$false;Errors=@($errors.ToArray())}}
    $controlFinal=@($ControlDefinition.Stages|Where-Object {$_.Id -eq [string]$ControlDefinition.FinalOutputStageId})|Select-Object -First 1
    $stage=@($Definition.Stages|Select-Object -First 1)[0]
    if([string]$Definition.FinalOutputStageId -ne [string]$stage.Id){[void]$errors.Add('FinalStageIdentityMismatch')}
    if([string]$stage.ModelProfileId -ne 'Gemma-4-26B-A4B'){[void]$errors.Add('GemmaProfileMismatch')}
    if([string]$stage.GenerationPreset -ne 'Creative-Exploratory' -or [string]$stage.GenerationPreset -ne [string]$controlFinal.GenerationPreset){[void]$errors.Add('GenerationPresetMismatch')}
    if([int]$stage.MaxTokens -ne 1500 -or [int]$stage.MaxTokens -ne [int]$controlFinal.MaxTokens){[void]$errors.Add('RequestedOutputMismatch')}
    if([int]$stage.MinimumOutputTokens -ne 800 -or [int]$stage.MinimumOutputTokens -ne [int]$controlFinal.MinimumOutputTokens){[void]$errors.Add('MinimumOutputMismatch')}
    if([string]$stage.OutputContract -cne [string]$controlFinal.OutputContract){[void]$errors.Add('FinalOutputContractMismatch')}
    if((ConvertTo-Json -InputObject $stage.OutputValidation -Depth 20 -Compress) -cne (ConvertTo-Json -InputObject $controlFinal.OutputValidation -Depth 20 -Compress)){[void]$errors.Add('FinalOutputValidationMismatch')}
    if([int]$Definition.ContextManager.RuntimeContextTokens -ne 4096){[void]$errors.Add('Exact4096ContextRequired')}
    if([int]$Definition.ContextManager.SafetyMarginTokens -ne 256 -or [int]$Definition.ContextManager.MinimumOutputTokens -ne 800 -or $Definition.ContextManager.NoOutputBudgetReduction -ne $true){[void]$errors.Add('StrictOutputBudgetPolicyMismatch')}
    if([string]$Definition.ContextManager.Mode -ne 'ExactTokenizerPreflight' -or $Definition.ContextManager.ExactTokenizerPreflight -ne $true){[void]$errors.Add('ExactTokenizerPreflightRequired')}
    $template=[string]$stage.UserPromptTemplate
    foreach($required in @('{{input}}','{{reference:kestrel_audit_facts}}','{{verified_calculations}}')){
        if(-not $template.Contains($required)){[void]$errors.Add(('Required source/calculation placeholder missing: '+$required))}
    }
    if($template -match '\{\{stage:|\{\{stage_validation:|\{\{previous_output\}\}'){[void]$errors.Add('PriorModelHandoffForbidden')}
    if([string]$Definition.BenchmarkLogging.DatasetName -ne 'Kestrel_Direct_Single_Gemma_v0170'){[void]$errors.Add('IndependentBenchmarkDatasetRequired')}
    return [pscustomobject]@{Passed=([bool]($errors.Count -eq 0));Errors=@($errors.ToArray())}
}
function Get-ECKestrelDirectReadiness {
    $definitionPath=Join-Path $script:ECWorkspace 'Config\Pipelines\Pilot_Kestrel_GemmaDirect_v0170.json'
    $controlPath=Join-Path $script:ECWorkspace 'Config\Pipelines\Pilot_Kestrel_GemmaControl_v0160.json'
    if(-not(Test-Path -LiteralPath $definitionPath -PathType Leaf)){throw 'Direct Gemma pipeline definition is missing.'}
    if(-not(Test-Path -LiteralPath $controlPath -PathType Leaf)){throw 'Matched Gemma control definition is missing.'}
    $definition=Get-Content -LiteralPath $definitionPath -Raw -Encoding UTF8|ConvertFrom-Json
    $control=Get-Content -LiteralPath $controlPath -Raw -Encoding UTF8|ConvertFrom-Json
    $contract=Test-ECKestrelDirectDefinition -Definition $definition -ControlDefinition $control
    if(-not $contract.Passed){throw ('Direct Gemma pipeline contract mismatch: '+(@($contract.Errors)-join ', '))}
    $inputPath=Join-Path $script:ECWorkspace ([string]$definition.DefaultInputFile)
    $factsPath=Join-Path $script:ECWorkspace ([string]$definition.ReferenceFiles.kestrel_audit_facts)
    $planPath=Join-Path $script:ECWorkspace ([string]$definition.CalculationPlanPath)
    foreach($required in @($inputPath,$factsPath,$planPath)){
        if(-not(Test-Path -LiteralPath $required -PathType Leaf)){throw ('Required original Kestrel input/facts/calculation-plan file is missing: '+$required)}
    }
    $null=Get-Content -LiteralPath $planPath -Raw -Encoding UTF8|ConvertFrom-Json
    return [pscustomobject]@{
        Definition=$definition;DefinitionPath=$definitionPath;DefinitionSHA256=(Get-ECSha256 -Path $definitionPath)
        InputPath=$inputPath;InputSHA256=(Get-ECSha256 -Path $inputPath)
        FactsPath=$factsPath;FactsSHA256=(Get-ECSha256 -Path $factsPath)
        CalculationPlanPath=$planPath;CalculationPlanSHA256=(Get-ECSha256 -Path $planPath)
        ContextTokens=4096;RequestedMaxTokens=1500;MinimumOutputTokens=800;SafetyMarginTokens=256
    }
}
function Release-ECKestrelDirectGemma {
    param([Parameter(Mandatory=$true)][string]$Rationale)
    if([string]::IsNullOrWhiteSpace($Rationale)){throw 'A written human release rationale is required.'}
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.ComponentId -eq 'KESTREL-DIRECT-GEMMA-001' -and $_.Phase -eq 'KESTREL_DIRECT_GEMMA'})
    if($jobs.Count -ne 1){throw 'Expected exactly one held direct Gemma Kestrel job.'}
    $job=$jobs[0]
    $generationCount=[int](Get-ECProperty -Object $job -Name 'GenerationCount' -Default 0)
    $mayHaveStarted=[bool](Get-ECProperty -Object $job -Name 'GenerationMayHaveStarted' -Default $false)
    if([string]$job.Status -notin @('HeldForReview','HeldNoSafeContext') -or $generationCount -gt 0 -or $mayHaveStarted){throw 'The comparator is one-shot and cannot be re-released after generation may have started.'}
    try{$ready=Get-ECKestrelDirectReadiness}catch{
        $job.Status='HeldForReview';$job.HoldReason='Required Kestrel source/facts/calculation-plan readiness remains blocked: '+$_.Exception.Message
        Save-ECCampaignState -State $state
        throw
    }
    $job.PipelineDefinitionSHA256=$ready.DefinitionSHA256;$job.SourceSHA256=$ready.InputSHA256
    $job.FactsSHA256=$ready.FactsSHA256;$job.CalculationPlanSHA256=$ready.CalculationPlanSHA256
    $job.ContextTokens=4096;$job.RequestedMaxTokens=1500;$job.MinimumOutputTokens=800;$job.SafetyMarginTokens=256
    $job.ReleaseRationale=$Rationale;$job.ReleasedAt=(Get-Date).ToString('o')
    $job.Status='Queued';$job.HoldReason='One direct Gemma run explicitly released. Strict 4096/1500/800/256 tokenizer gate; no auto-fallback or repeat.'
    Save-ECCampaignState -State $state
}
function Invoke-ECKestrelDirectGemma {
    Assert-ECNoQwenRuntime
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.ComponentId -eq 'KESTREL-DIRECT-GEMMA-001' -and $_.Phase -eq 'KESTREL_DIRECT_GEMMA'})
    if($jobs.Count -ne 1){throw 'Expected exactly one direct Gemma Kestrel job.'}
    $job=$jobs[0]
    if([string]$job.Status -ne 'Queued' -or [int](Get-ECProperty -Object $job -Name 'GenerationCount' -Default 0) -gt 0 -or [bool](Get-ECProperty -Object $job -Name 'GenerationMayHaveStarted' -Default $false)){throw 'Direct Gemma comparator is not released or has consumed its single permitted generation.'}
    $ready=Get-ECKestrelDirectReadiness
    foreach($check in @(
        [pscustomobject]@{Recorded=[string]$job.PipelineDefinitionSHA256;Current=[string]$ready.DefinitionSHA256;Name='pipeline definition'},
        [pscustomobject]@{Recorded=[string]$job.SourceSHA256;Current=[string]$ready.InputSHA256;Name='original source'},
        [pscustomobject]@{Recorded=[string]$job.FactsSHA256;Current=[string]$ready.FactsSHA256;Name='authoritative facts'},
        [pscustomobject]@{Recorded=[string]$job.CalculationPlanSHA256;Current=[string]$ready.CalculationPlanSHA256;Name='calculation plan'}
    )){
        if($check.Recorded -ne $check.Current){throw ('Kestrel '+$check.Name+' changed after release; no generation dispatched.')}
    }
    $runnerPath=Join-Path $script:ECWorkspace 'Launcher\Modules\PipelineRunner\run.ps1'
    if(-not(Test-Path -LiteralPath $runnerPath -PathType Leaf)){throw 'PipelineRunner module is missing.'}
    $ceiling=$null
    if(Test-Path -LiteralPath $script:ECCeilingPath -PathType Leaf){
        $ceiling=Start-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace -MaximumPerformancePercent ([int]$script:ECManifest.ExecutionPolicy.ProcessorMaximumPerformanceCeilingPercent)
    }
    $job.Status='Running';$job.Attempts=[int]$job.Attempts+1;$job.StartedAt=(Get-Date).ToString('o');Save-ECCampaignState -State $state
    try{
        $returned=@(& $runnerPath -WorkspaceRoot $script:ECWorkspace -ModuleRoot (Split-Path -Parent $runnerPath) -RunPipelineId ([string]$ready.Definition.Id) -RunBenchmarkCampaignId ([string]$script:ECManifest.KestrelDirectComparator.CampaignId) -RunBenchmarkConditionRole 'DirectGemma' -RunBenchmarkCampaignJobId ([string]$job.JobId) -RunBenchmarkReplicationIndex 1 -RunNonInteractiveBenchmark)
        $summary=@($returned|Where-Object {$null -ne $_ -and $null -ne $_.PSObject.Properties['RunJsonPath']}|Select-Object -Last 1)
        if($summary.Count -ne 1 -or -not(Test-Path -LiteralPath ([string]$summary[0].RunJsonPath) -PathType Leaf)){throw 'PipelineRunner returned no durable run archive.'}
        $runPath=[string]$summary[0].RunJsonPath
        $record=Get-Content -LiteralPath $runPath -Raw -Encoding UTF8|ConvertFrom-Json
        $stage=@($record.Stages|Where-Object {$_.Id -eq [string]$ready.Definition.FinalOutputStageId})|Select-Object -First 1
        if($null -eq $stage){throw 'Run archive does not contain its final Gemma stage.'}
        $valid=(
            [string]$record.Status -eq 'Completed' -and
            [string]$record.FinalOutputStageId -eq [string]$ready.Definition.FinalOutputStageId -and
            [string]$record.OutputValidationStatus -eq 'PASS' -and
            [string]$stage.Status -eq 'Completed' -and
            [string]$stage.FinishReason -eq 'stop' -and
            [int]$stage.RequestedMaxTokens -eq 1500 -and
            [int]$stage.AppliedMaxTokens -eq 1500 -and
            [int]$stage.ContextLimitTokens -eq 4096 -and
            [int]$stage.SafetyMarginTokens -eq 256 -and
            [int]$stage.MinimumOutputTokens -eq 800
        )
        $job.RunId=[string]$record.RunId;$job.EvidencePath=$runPath;$job.CompletedAt=(Get-Date).ToString('o')
        $job.PromptTokens=$stage.PromptTokens;$job.AppliedMaxTokens=$stage.AppliedMaxTokens
        $job.FinishReason=[string]$stage.FinishReason;$job.OutputValidationStatus=[string]$record.OutputValidationStatus
        $job.GenerationCount=1;$job.GenerationMayHaveStarted=$true
        $job.Status=if($valid){'Completed'}else{'CompletedWithWarnings'}
        if(-not $valid){$job.LastError='Run archived but strict context/output/finish/validation checks did not all pass. No repeat is authorized.'}
        $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{
            Attempt=$job.Attempts;RunId=$job.RunId;EvidencePath=$job.EvidencePath;Status=$job.Status
            PromptTokens=$job.PromptTokens;RequestedMaxTokens=$stage.RequestedMaxTokens;AppliedMaxTokens=$job.AppliedMaxTokens
            ContextTokens=$stage.ContextLimitTokens;SafetyMarginTokens=$stage.SafetyMarginTokens
            MinimumOutputTokens=$stage.MinimumOutputTokens;FinishReason=$job.FinishReason
            OutputValidationStatus=$job.OutputValidationStatus;CompletedAt=$job.CompletedAt;Error=$job.LastError
        })
        Save-ECCampaignState -State $state
    }catch{
        $message=$_.Exception.Message;$job.LastError=$message;$job.CompletedAt=(Get-Date).ToString('o')
        if($message -match '(?i)Strict benchmark budget rejected before dispatch|AppliedContextMismatch|No generation request was sent|Context preflight refused stage'){
            $job.Status='HeldNoSafeContext';$job.GenerationMayHaveStarted=$false
        }else{
            $job.Status='HeldForRepair';$job.GenerationMayHaveStarted=$true
        }
        if($job.GenerationMayHaveStarted){$job.GenerationCount=1}
        $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;Status=$job.Status;Error=$message;CompletedAt=$job.CompletedAt;GenerationMayHaveStarted=$job.GenerationMayHaveStarted})
        Save-ECCampaignState -State $state
        throw
    }finally{
        if($null -ne $ceiling){
            $restore=Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace
            Write-Host ('Direct Gemma temporary processor ceiling restore: '+$restore.Status+' | '+$restore.Message) -ForegroundColor Green
        }
    }
}

function Invoke-ECQwenPilot36 {Invoke-ECQwenPhase -Phase 'QWEN_PILOT_Q36'}
function Invoke-ECQwenPilot4 {Invoke-ECQwenPhase -Phase 'QWEN_PILOT_Q4'}
function Invoke-ECQwenFull36 {Invoke-ECQwenPhase -Phase 'QWEN_FULL_Q36'}
function Invoke-ECQwenFull4 {Invoke-ECQwenPhase -Phase 'QWEN_FULL_Q4'}
){[void]$errors.Add('GateRuntimeSha256Missing')}
    if([string](Get-ECProperty -Object $StoppedState -Name 'Status' -Default '') -cne 'Stopped'){[void]$errors.Add('RuntimeNotStopped')}
    if([string](Get-ECProperty -Object $StoppedState -Name 'StopPhase' -Default '') -cne 'Completed'){[void]$errors.Add('StopPhaseNotCompleted')}
    if([string](Get-ECProperty -Object $StoppedState -Name 'UnloadStatus' -Default '') -cne 'Confirmed'){[void]$errors.Add('ApiUnloadNotConfirmed')}
    $unload=Get-ECProperty -Object $StoppedState -Name 'UnloadResponse' -Default $null
    if((Get-ECProperty -Object $unload -Name 'Success' -Default $false) -ne $true){[void]$errors.Add('UnloadSuccessNotTrue')}
    if((Get-ECProperty -Object $unload -Name 'Unloaded' -Default $false) -ne $true){[void]$errors.Add('UnloadAcknowledgementMissing')}
    if($null -eq (Get-ECProperty -Object $unload -Name 'Waiting' -Default $null) -or [int](Get-ECProperty -Object $unload -Name 'Waiting' -Default -1) -ne 0){[void]$errors.Add('UnloadWaitingCountNotZero')}
    if([string](Get-ECProperty -Object $StoppedState -Name 'ProcessStopMethod' -Default '') -cne 'ExactPidForceAfterApiUnload'){[void]$errors.Add('ExactOwnerProcessStopNotConfirmed')}
    if([int](Get-ECProperty -Object $StoppedState -Name 'ProcessId' -Default 0) -le 0 -or [string]::IsNullOrWhiteSpace([string](Get-ECProperty -Object $StoppedState -Name 'ProcessStartTimeUtc' -Default ''))){[void]$errors.Add('OwnerProcessIdentityIncomplete')}
    if([string]::IsNullOrWhiteSpace([string](Get-ECProperty -Object $StoppedState -Name 'StoppedAt' -Default ''))){[void]$errors.Add('StoppedTimestampMissing')}
    if([string](Get-ECProperty -Object $StoppedState -Name 'RuntimeId' -Default '') -cne [string]$Gate.RuntimeId){[void]$errors.Add('StoppedRuntimeIdMismatch')}
    if([string](Get-ECProperty -Object $StoppedState -Name 'RuntimeSha256' -Default '') -cne [string]$Gate.RuntimeSha256){[void]$errors.Add('StoppedRuntimeSha256Mismatch')}
    if([string](Get-ECProperty -Object $StoppedState -Name 'ModelSha256' -Default '') -cne [string]$Gate.ModelSha256){[void]$errors.Add('StoppedModelSha256Mismatch')}
    if([string](Get-ECProperty -Object $StoppedState -Name 'ModelId' -Default '') -cne [string]$Gate.ModelId){[void]$errors.Add('StoppedModelIdMismatch')}
    if([string](Get-ECProperty -Object $StoppedState -Name 'ModelPath' -Default '') -cne [string]$Gate.ModelPath){[void]$errors.Add('StoppedModelPathMismatch')}
    if([string](Get-ECProperty -Object $StoppedState -Name 'Executable' -Default '') -cne [string]$Gate.Executable){[void]$errors.Add('StoppedExecutableMismatch')}
    if([string](Get-ECProperty -Object $StoppedState -Name 'ApiBaseUri' -Default '') -cne 'http://127.0.0.1:8081' -or [int](Get-ECProperty -Object $StoppedState -Name 'Port' -Default 0) -ne 8081){[void]$errors.Add('StoppedApiAddressMismatch')}
    if([int](Get-ECProperty -Object $StoppedState -Name 'ContextTokens' -Default 0) -ne 4096){[void]$errors.Add('StoppedContextTierMismatch')}
    $expectedArgs=@('serve','--model',[string]$Gate.ModelPath,'--gpu','--backend','vulkan','--ctx','4096','--threads','4','--addr','127.0.0.1:8081')
    $actualArgs=@(Get-ECProperty -Object $StoppedState -Name 'ServerArguments' -Default @())
    if((ConvertTo-ECJson -Object $actualArgs) -cne (ConvertTo-ECJson -Object $expectedArgs)){[void]$errors.Add('StoppedServerArgumentsMismatch')}
    if((ConvertTo-ECJson -Object (Get-ECProperty -Object $StoppedState -Name 'RuntimeEnvironment' -Default $null)) -cne (ConvertTo-ECJson -Object (Get-ECProperty -Object $Gate -Name 'RuntimeEnvironment' -Default $null))){[void]$errors.Add('StoppedRuntimeEnvironmentMismatch')}
    if([string](Get-ECProperty -Object $StoppedState -Name 'RendererMode' -Default '') -cne 'GGUF_DEFAULT_TEMPLATE'){[void]$errors.Add('RendererModeNotDefaultGGUF')}
    if((Get-ECProperty -Object $StoppedState -Name 'JinjaEnabled' -Default $true) -ne $false){[void]$errors.Add('JinjaMustRemainDisabled')}
    if(-not [string]::IsNullOrWhiteSpace([string](Get-ECProperty -Object $StoppedState -Name 'ChatTemplateOverride' -Default ''))){[void]$errors.Add('ChatTemplateOverrideMustBeEmpty')}
    if((Get-ECProperty -Object $StoppedState -Name 'SmokeStatus' -Default '') -cne 'Passed' -or [int](Get-ECProperty -Object $StoppedState -Name 'SmokeRepetitions' -Default 0) -ne 3){[void]$errors.Add('ThreeRepetitionSmokeNotPassed')}
    if([string]::IsNullOrWhiteSpace([string](Get-ECProperty -Object $StoppedState -Name 'SmokeRecordPath' -Default ''))){[void]$errors.Add('SmokeRecordPathMissing')}
    if($null -ne $OwnerStatus -and (Get-ECProperty -Object $OwnerStatus -Name 'Owned' -Default $false) -eq $true){[void]$errors.Add('ExactQwen36OwnerProcessStillRunning')}
    return [pscustomobject]@{Passed=($errors.Count -eq 0);Errors=@($errors.ToArray());ExpectedServerArguments=$expectedArgs}
}
function Get-ECQwen36StoppedRuntimeEvidence {
    param($Model)
    $runtime=Get-ECQwenRuntimeInfo -ModelId ([string]$Model.ModelId)
    $stateDirectory=Split-Path -Parent ([string]$runtime.StatePath)
    $stateLeaf=Split-Path -Leaf ([string]$runtime.StatePath)
    $pattern=$stateLeaf+'.stopped-*.json'
    $archives=@(Get-ChildItem -LiteralPath $stateDirectory -Filter $pattern -File -ErrorAction SilentlyContinue|Sort-Object LastWriteTimeUtc -Descending)
    if($archives.Count -eq 0){throw 'SharedRuntimeIdentityFailure: no archived RustingStrata 1.8.9 stopped-state record exists; do not release any Qwen3.6 lane.'}
    $reasons=New-Object System.Collections.ArrayList
    foreach($archive in $archives){
        try{$stoppedState=Get-Content -LiteralPath $archive.FullName -Raw -Encoding UTF8|ConvertFrom-Json}
        catch{[void]$reasons.Add(($archive.Name+': invalid stopped-state JSON'));continue}
        $owner=Get-Qwen36Ownership -State $stoppedState
        $check=Test-ECQwen36StoppedRuntimeRecord -Gate $runtime.Gate -StoppedState $stoppedState -OwnerStatus $owner
        if(-not $check.Passed){[void]$reasons.Add(($archive.Name+': '+(@($check.Errors)-join ',')));continue}
        $smokePath=[string]$stoppedState.SmokeRecordPath
        if(-not(Test-Path -LiteralPath $smokePath -PathType Leaf)){[void]$reasons.Add(($archive.Name+': smoke JSON missing'));continue}
        try{$smoke=Get-Content -LiteralPath $smokePath -Raw -Encoding UTF8|ConvertFrom-Json}
        catch{[void]$reasons.Add(($archive.Name+': smoke JSON unreadable'));continue}
        $smokeErrors=New-Object System.Collections.ArrayList
        if([string]$smoke.SmokeStatus -cne 'Passed' -or [int]$smoke.RepetitionCount -ne 3){[void]$smokeErrors.Add('SmokeRecordNotPassedThreeTimes')}
        if([string]$smoke.ModelId -cne [string]$runtime.ModelId -or [string]$smoke.ModelSha256 -cne [string]$runtime.ModelSHA256){[void]$smokeErrors.Add('SmokeModelIdentityMismatch')}
        if([string]$smoke.RuntimeId -cne [string]$runtime.RuntimeId -or [string]$smoke.RuntimeSha256 -cne [string]$runtime.RuntimeSHA256){[void]$smokeErrors.Add('SmokeRuntimeIdentityMismatch')}
        if([string]$smoke.ApiModelId -cne [string]$runtime.ModelApiName){[void]$smokeErrors.Add('SmokeApiModelIdMismatch')}
        $reps=@(Get-ECProperty -Object $smoke -Name 'Repetitions' -Default @())
        if($reps.Count -ne 3){[void]$smokeErrors.Add('SmokeRepetitionCountMismatch')}
        foreach($rep in $reps){
            if((Get-ECProperty -Object $rep -Name 'Passed' -Default $false) -ne $true -or [string](Get-ECProperty -Object $rep -Name 'FinishReason' -Default '') -cne 'stop' -or [string](Get-ECProperty -Object $rep -Name 'VisibleContent' -Default '') -cne 'QWEN36_RUNTIME_OK'){
                [void]$smokeErrors.Add(('SmokeRepetitionInvalid: '+[string](Get-ECProperty -Object $rep -Name 'Repetition' -Default '?')))
            }
        }
        if($smokeErrors.Count -gt 0){[void]$reasons.Add(($archive.Name+': '+(@($smokeErrors.ToArray()) -join ',')));continue}
        $currentSystem=Get-Qwen36SystemSnapshot
        $smokeSystem=Get-ECProperty -Object $smoke -Name 'System' -Default $null
        foreach($field in @('ComputerName','OsCaption','OsVersion','GpuNames','GpuDriverVersions','Is64BitOperatingSystem','Is64BitPowerShellProcess','PowerShellVersion')){
            if((ConvertTo-ECJson -Object (Get-ECProperty -Object $currentSystem -Name $field -Default $null)) -cne (ConvertTo-ECJson -Object (Get-ECProperty -Object $smokeSystem -Name $field -Default $null))){
                [void]$reasons.Add(($archive.Name+': current target environment differs from technical smoke field '+$field));$smokeErrors.Add('CurrentEnvironmentMismatch');break
            }
        }
        if($smokeErrors.Count -gt 0){continue}
        return [pscustomobject]@{Runtime=$runtime;Gate=$runtime.Gate;State=$stoppedState;StatePath=$archive.FullName;OwnerStatus=$owner;SmokeRecord=$smoke;SmokeRecordPath=$smokePath;System=$currentSystem}
    }
    throw ('SharedRuntimeIdentityFailure: no stopped-state/smoke record matched the current pinned target. '+(@($reasons.ToArray()) -join '; '))
}
function Test-ECQwen36PilotEvidenceContract {
    param($Model,$ReleaseDefinition,$PilotJob,$Record,$SceneInfo,$StoppedRuntimeEvidence)
    $errors=New-Object System.Collections.ArrayList
    $runtime=$StoppedRuntimeEvidence.Runtime
    $gate=$StoppedRuntimeEvidence.Gate
    if([string]$PilotJob.Status -cne 'Completed' -or [string]$Record.Status -cne 'Completed'){[void]$errors.Add('PilotStatusNotCompletedCleanly')}
    if([string]$PilotJob.RunId -cne [string]$Record.RunId){[void]$errors.Add('PilotRunIdMismatch')}
    if([string]$Record.ModelId -cne [string]$Model.ModelId -or [string]$Record.ApiModelId -cne [string]$runtime.ModelApiName){[void]$errors.Add('PilotModelOrApiIdentityMismatch')}
    if([string]$Record.ModelSHA256 -cne [string]$gate.ModelSha256 -or [string]$Record.RuntimeSHA256 -cne [string]$gate.RuntimeSha256 -or [string]$Record.RuntimeId -cne [string]$gate.RuntimeId){[void]$errors.Add('PilotBinaryIdentityMismatch')}
    if([string]$Record.SceneId -cne [string]$ReleaseDefinition.SceneId -or [string]$Record.PresetId -cne [string]$ReleaseDefinition.PresetId){[void]$errors.Add('PilotSceneOrPresetMismatch')}
    if([string]$Record.SceneSHA256 -cne [string]$SceneInfo.SHA256){[void]$errors.Add('PilotSceneSHA256Mismatch')}
    $promptHash=Get-ECHashText -Text (([string]$SceneInfo.Scene.SystemPrompt)+[Environment]::NewLine+[string]$SceneInfo.Scene.UserPrompt)
    if([string]$Record.PromptSHA256 -cne $promptHash -or [string]$Record.SourcePromptSHA256 -cne $promptHash){[void]$errors.Add('PilotPromptHashMismatch')}
    $promptFingerprint=Get-ECQwenPromptInputFingerprint -Scene $SceneInfo.Scene
    if([string]$Record.PromptInputFingerprintSHA256 -cne $promptFingerprint){[void]$errors.Add('PilotPromptInputFingerprintMismatch')}
    if([string]$Record.PreflightCountRoute -cne '/v1/messages/count_tokens'){[void]$errors.Add('RenderedPromptCountEndpointMismatch')}
    if([int]$Record.PreflightInputTokens -lt 1 -or [int]$Record.ActualPromptTokens -ne [int]$Record.PreflightInputTokens -or [int]$Record.PreflightResponse.input_tokens -ne [int]$Record.PreflightInputTokens -or $Record.PromptCountParityPassed -ne $true){[void]$errors.Add('PreflightAndCompletionTokenCountParityMismatch')}
    $expectedMaxTokens=[int]$SceneInfo.Scene.MaxTokens
    if([int]$Record.RequestedMaxTokens -ne $expectedMaxTokens){[void]$errors.Add('FullSceneOutputBudgetMismatch')}
    $reserve=[int]$script:ECManifest.ContextPlanner.PromptTemplateReserveTokens
    $safety=[int]$script:ECManifest.ContextPlanner.SafetyMarginTokens
    $required=[int]$Record.PreflightInputTokens+$reserve+$expectedMaxTokens+$safety
    if([int]$Record.ContextTokens -ne 4096 -or [int]$Record.TemplateReserveTokens -ne $reserve -or [int]$Record.SafetyMarginTokens -ne $safety -or [int]$Record.RequiredContextTokens -ne $required -or $required -gt 4096 -or $Record.ContextFitConfirmed -ne $true){[void]$errors.Add('Exact4096ContextAndReserveFormulaMismatch')}
    if([string]$Record.FinishReason -cne 'stop' -or [string]::IsNullOrWhiteSpace([string]$Record.VisibleOutput) -or @($Record.Warnings).Count -ne 0){[void]$errors.Add('OutputIntegrityGateFailed')}
    if([string]$Record.ManifestSHA256 -cne $script:ECManifestHash -or [string]$Record.RunnerSHA256 -cne $script:ECRunnerHash){[void]$errors.Add('ManifestOrRunnerIdentityMismatch')}
    if([string](Get-ECProperty -Object $Record -Name 'PresetApplicationStatus' -Default '') -cne 'DOCUMENTED_API_FIELDS_SERIALIZED'){[void]$errors.Add('PresetSerializationNotConfirmed')}
    if((ConvertTo-ECJson -Object $Record.RequestedPresetParameters) -cne (ConvertTo-ECJson -Object $ReleaseDefinition.Parameters)){[void]$errors.Add('CanonicalPresetParametersMismatch')}
    $request=New-ECQwenCompletionRequest -ApiModelId ([string]$runtime.ModelApiName) -Scene $SceneInfo.Scene -PresetParameters $ReleaseDefinition.Parameters
    if((ConvertTo-ECJson -Object $Record.SerializedRequestParameters) -cne (ConvertTo-ECJson -Object $request.SerializedParameters)){[void]$errors.Add('SerializedPresetParametersMismatch')}
    if([string]$Record.RequestJSON -cne [string]$request.RequestJson -or [string]$Record.RequestSHA256 -cne (Get-ECHashText -Text $request.RequestJson) -or [string]$Record.RequestContractSHA256 -cne (Get-ECHashText -Text $request.RequestJson)){[void]$errors.Add('GenerationRequestContractMismatch')}
    $countRequest=New-ECQwenMessagesCountRequest -ApiModelId ([string]$runtime.ModelApiName) -Scene $SceneInfo.Scene
    if([string]$Record.PreflightRequestJSON -cne [string]$countRequest.RequestJson){[void]$errors.Add('PreflightRequestContractMismatch')}
    if([int]$Record.Request.max_tokens -ne $expectedMaxTokens -or [string]$Record.Request.model -cne [string]$runtime.ModelApiName){[void]$errors.Add('GenerationRequestModelOrOutputMismatch')}
    $parity=Test-ECQwenMessageParity -CountRequest ([pscustomobject]@{Body=$countRequest.Body}) -CompletionRequest $request
    if(-not $parity.Passed){[void]$errors.Add('CountAndCompletionMessageParityFailure')}
    $runtimeArgs=@($StoppedRuntimeEvidence.State.ServerArguments)
    $runtimeEnvironment=$StoppedRuntimeEvidence.State.RuntimeEnvironment
    if((ConvertTo-ECJson -Object @($Record.RuntimeArguments)) -cne (ConvertTo-ECJson -Object $runtimeArgs) -or (ConvertTo-ECJson -Object $Record.RuntimeEnvironment) -cne (ConvertTo-ECJson -Object $runtimeEnvironment)){[void]$errors.Add('RecordedRuntimeArgumentsOrEnvironmentMismatch')}
    if([string]$Record.RendererMode -cne 'GGUF_DEFAULT_TEMPLATE' -or $Record.JinjaEnabled -ne $false -or -not [string]::IsNullOrWhiteSpace([string]$Record.ChatTemplateOverride)){[void]$errors.Add('RecordedRendererOverrideDetected')}
    $buildInfo=$Record.RuntimeBuildInfo
    if($null -eq $buildInfo -or [string]$Record.RuntimeBuildInfoSHA256 -cne (Get-ECHashText -Text (ConvertTo-ECJson -Object $buildInfo))){[void]$errors.Add('RuntimeBuildInfoHashMissingOrMismatch')}
    $determinism=Test-ECQwenTemplateDeterminism -RuntimeId ([string]$runtime.RuntimeId) -RuntimeSHA256 ([string]$runtime.RuntimeSHA256) -ModelSHA256 ([string]$runtime.ModelSHA256) -ApiModelId ([string]$runtime.ModelApiName) -RuntimeBuildInfo $buildInfo -ServerArguments $runtimeArgs -RuntimeEnvironment $runtimeEnvironment -RendererMode ([string]$Record.RendererMode) -JinjaEnabled ([bool]$Record.JinjaEnabled) -ChatTemplateOverride ([string]$Record.ChatTemplateOverride)
    if(-not $determinism.Passed -or [string]$Record.TemplateDeterminismStatus -cne 'VERIFIED_DEFAULT_GGUF_TEMPLATE'){[void]$errors.Add('TemplateDeterminismContractFailed')}
    $templateIdentity=Get-ECQwenTemplateIdentity -RuntimeId ([string]$runtime.RuntimeId) -RuntimeSHA256 ([string]$runtime.RuntimeSHA256) -ModelSHA256 ([string]$runtime.ModelSHA256) -ApiModelId ([string]$runtime.ModelApiName) -RuntimeBuildInfo $buildInfo -ServerArguments $runtimeArgs -RuntimeEnvironment $runtimeEnvironment -RendererMode ([string]$Record.RendererMode) -JinjaEnabled ([bool]$Record.JinjaEnabled) -ChatTemplateOverride ([string]$Record.ChatTemplateOverride) -ContextTokens 4096
    if([string]$Record.TemplateIdentitySHA256 -cne $templateIdentity){[void]$errors.Add('TemplateIdentitySHA256Mismatch')}
    $renderContract=Get-ECQwenRenderContractFingerprint -TemplateIdentitySHA256 $templateIdentity -PromptInputFingerprintSHA256 $promptFingerprint
    if([string]$Record.RenderContractSHA256 -cne $renderContract){[void]$errors.Add('RenderContractSHA256Mismatch')}
    if($Record.RenderedPromptHashAvailable -ne $false -or $null -ne $Record.RenderedPromptSHA256){[void]$errors.Add('RenderedPromptHashMustRemainUnavailable')}
    return [pscustomobject]@{Passed=($errors.Count -eq 0);Errors=@($errors.ToArray())}
}

function Test-ECQwen36PilotReleaseUnitReadiness {
    param($State,$Model,$PilotDefinition,[string]$ReleaseUnit)
    $definition=Get-ECQwen36PilotReleaseDefinition -ReleaseUnit $ReleaseUnit -Model $Model -PilotDefinition $PilotDefinition
    $matches=@($State.Jobs|Where-Object {
        $_.Phase -eq 'QWEN_PILOT_Q36' -and $_.LaneType -ceq $definition.PilotLaneType -and
        $_.SceneId -ceq $definition.SceneId -and $_.PresetId -ceq $definition.PresetId
    })
    $errors=New-Object System.Collections.ArrayList
    if($matches.Count -ne 1){[void]$errors.Add(('Expected one pilot job for '+$ReleaseUnit+'; found '+$matches.Count))}
    if($matches.Count -ne 1){return [pscustomobject]@{Ready=$false;Definition=$definition;Job=$null;Record=$null;Review=$null;Errors=@($errors.ToArray())}}
    $job=$matches[0]
    if([string]$job.Status -cne 'Completed'){[void]$errors.Add('Pilot job is not Completed without warnings.')}
    if([string]::IsNullOrWhiteSpace([string]$job.RunId) -or -not(Test-Path -LiteralPath ([string]$job.EvidencePath) -PathType Leaf)){[void]$errors.Add('Durable pilot RunId/evidence is missing.')}
    $record=$null
    if(Test-Path -LiteralPath ([string]$job.EvidencePath) -PathType Leaf){
        try{$record=Get-Content -LiteralPath ([string]$job.EvidencePath) -Raw -Encoding UTF8|ConvertFrom-Json}catch{[void]$errors.Add('Pilot evidence JSON cannot be read.')}
    }
    if($null -ne $record){
        if([string]$record.RunId -cne [string]$job.RunId){[void]$errors.Add('Pilot evidence RunId does not match queue state.')}
        if([string]$record.Status -cne 'Completed'){[void]$errors.Add('Pilot run record is not Completed.')}
        if([string]$record.FinishReason -cne 'stop'){[void]$errors.Add('Pilot finish_reason is not stop.')}
        if([string]::IsNullOrWhiteSpace([string]$record.VisibleOutput)){[void]$errors.Add('Pilot visible output is empty.')}
        if(@($record.Warnings).Count -ne 0){[void]$errors.Add('Pilot evidence contains warnings.')}
        if([int]$record.PreflightInputTokens -lt 1 -or [int]$record.ActualPromptTokens -ne [int]$record.PreflightInputTokens -or $record.PromptCountParityPassed -ne $true){[void]$errors.Add('Rendered prompt preflight/post-generation token-count parity failed.')}
        $sceneDefinitions=@($script:ECManifest.QwenScenes|Where-Object {$_.BenchmarkId -ceq [string]$job.SceneId})
        if($sceneDefinitions.Count -ne 1){[void]$errors.Add('Pilot scene is not uniquely registered in the unchanged Qwen scene manifest.')}
        elseif([int]$record.RequestedMaxTokens -ne [int]$sceneDefinitions[0].MaxTokens){[void]$errors.Add('Pilot requested output budget differs from the scene manifest.')}
        if($record.ContextFitConfirmed -ne $true -or [int]$record.ContextTokens -ne 4096){[void]$errors.Add('Pilot context fit is not confirmed at the sole qualified 4096 tier.')}
        if([int]$record.TemplateReserveTokens -ne [int]$script:ECManifest.ContextPlanner.PromptTemplateReserveTokens -or [int]$record.SafetyMarginTokens -ne [int]$script:ECManifest.ContextPlanner.SafetyMarginTokens){[void]$errors.Add('Pilot record does not retain the exact configured 384/192 reserves.')}
        if([int]$record.RequiredContextTokens -gt 4096){[void]$errors.Add('Pilot required context exceeds the sole qualified 4096 tier.')}
        if($record.RenderedPromptHashAvailable -ne $false -or $null -ne $record.RenderedPromptSHA256){[void]$errors.Add('Literal rendered-prompt hash must remain unavailable, not fabricated.')}
    }
    $review=Get-ECQwen36HumanReviewEvidence -Job $job
    if(-not $review.Passed){[void]$errors.Add($review.Reason)}
    return [pscustomobject]@{Ready=($errors.Count -eq 0);Definition=$definition;Job=$job;Record=$record;Review=$review.Review;Errors=@($errors.ToArray())}
}
function New-ECQwen36PilotReleaseCells {
    param($Model,$ReleaseDefinition,$PilotDefinition)
    $selectedScenes=@()
    if($ReleaseDefinition.UnitType -eq 'BaselineScene'){
        $selectedScenes=@($script:ECManifest.QwenScenes|Where-Object {$_.BenchmarkId -ceq $ReleaseDefinition.SceneId})
        if($selectedScenes.Count -ne 1){throw ('Qwen3.6 baseline scene is not uniquely registered: '+$ReleaseDefinition.SceneId)}
    }else{$selectedScenes=@($script:ECManifest.QwenScenes)}
    $cells=New-Object System.Collections.ArrayList
    foreach($scene in $selectedScenes){
        for($rep=1;$rep -le 3;$rep++){
            [void]$cells.Add([pscustomobject]@{
                ReleaseUnit=$ReleaseDefinition.ReleaseUnit
                UnitType=$ReleaseDefinition.UnitType
                SceneId=[string]$scene.BenchmarkId
                PresetId=[string]$ReleaseDefinition.PresetId
                Parameters=$ReleaseDefinition.Parameters
                Repetition=$rep
                ReuseCandidate=($ReleaseDefinition.UnitType -eq 'BaselineScene' -and $rep -eq 1)
            })
        }
    }
    return ,@($cells.ToArray())
}
function Test-ECQwen36BaselineReuse {
    param($Model,$SceneInfo,$PilotJob,$PilotRecord,$ReviewRecord,$StoppedRuntimeEvidence)
    $runtime=$StoppedRuntimeEvidence.Runtime
    $serverState=$StoppedRuntimeEvidence.State
    if($null -eq $runtime -or $null -eq $serverState){return [pscustomobject]@{Eligible=$false;Record=$null;Reasons=@('Validated archived stopped-runtime evidence was not supplied.')}}
    $runtimeArgs=@(Get-ECProperty -Object $serverState -Name 'ServerArguments' -Default @())
    $runtimeEnvironment=Get-ECProperty -Object $serverState -Name 'RuntimeEnvironment' -Default $null
    $buildInfo=Get-ECProperty -Object $PilotRecord -Name 'RuntimeBuildInfo' -Default $null
    $determinism=Test-ECQwenTemplateDeterminism -RuntimeId ([string]$runtime.RuntimeId) -RuntimeSHA256 ([string]$runtime.RuntimeSHA256) -ModelSHA256 ([string]$runtime.ModelSHA256) -ApiModelId ([string]$runtime.ModelApiName) -RuntimeBuildInfo $buildInfo -ServerArguments $runtimeArgs -RuntimeEnvironment $runtimeEnvironment -RendererMode ([string](Get-ECProperty -Object $serverState -Name 'RendererMode' -Default '')) -JinjaEnabled ([bool](Get-ECProperty -Object $serverState -Name 'JinjaEnabled' -Default $true)) -ChatTemplateOverride ([string](Get-ECProperty -Object $serverState -Name 'ChatTemplateOverride' -Default ''))
    if(-not $determinism.Passed){return [pscustomobject]@{Eligible=$false;Record=$null;Reasons=@('Template determinism failed: '+(@($determinism.Errors)-join '; '))}}
    $templateIdentity=Get-ECQwenTemplateIdentity -RuntimeId ([string]$runtime.RuntimeId) -RuntimeSHA256 ([string]$runtime.RuntimeSHA256) -ModelSHA256 ([string]$runtime.ModelSHA256) -ApiModelId ([string]$runtime.ModelApiName) -RuntimeBuildInfo $buildInfo -ServerArguments $runtimeArgs -RuntimeEnvironment $runtimeEnvironment -RendererMode ([string](Get-ECProperty -Object $serverState -Name 'RendererMode' -Default '')) -JinjaEnabled ([bool](Get-ECProperty -Object $serverState -Name 'JinjaEnabled' -Default $true)) -ChatTemplateOverride ([string](Get-ECProperty -Object $serverState -Name 'ChatTemplateOverride' -Default '')) -ContextTokens 4096
    $promptFingerprint=Get-ECQwenPromptInputFingerprint -Scene $SceneInfo.Scene
    $renderContract=Get-ECQwenRenderContractFingerprint -TemplateIdentitySHA256 $templateIdentity -PromptInputFingerprintSHA256 $promptFingerprint
    $request=New-ECQwenCompletionRequest -ApiModelId ([string]$runtime.ModelApiName) -Scene $SceneInfo.Scene -PresetParameters $Model.BaselinePreset.Parameters
    $reuse=Test-ECQwenPilotReuseEligibility -Record $PilotRecord -ExpectedModelId ([string]$Model.ModelId) -ExpectedApiModelId ([string]$runtime.ModelApiName) -ExpectedModelSHA256 ([string]$runtime.ModelSHA256) -ExpectedRuntimeId ([string]$runtime.RuntimeId) -ExpectedRuntimeSHA256 ([string]$runtime.RuntimeSHA256) -ExpectedSceneSHA256 ([string]$SceneInfo.SHA256) -ExpectedPromptInputFingerprintSHA256 $promptFingerprint -ExpectedTemplateIdentitySHA256 $templateIdentity -ExpectedRenderContractSHA256 $renderContract -ExpectedContextTokens 4096 -ExpectedMaxTokens ([int]$SceneInfo.Scene.MaxTokens) -ExpectedPresetId ([string]$Model.BaselinePreset.Id) -ExpectedPresetParameters $Model.BaselinePreset.Parameters -ExpectedSerializedPresetParameters $request.SerializedParameters -ExpectedRequestSHA256 (Get-ECHashText -Text $request.RequestJson) -ExpectedRunnerSHA256 $script:ECRunnerHash -ExpectedManifestSHA256 $script:ECManifestHash -ExpectedRuntimeArguments $runtimeArgs -ExpectedRuntimeEnvironment $runtimeEnvironment -ExpectedTemplateReserveTokens ([int]$script:ECManifest.ContextPlanner.PromptTemplateReserveTokens) -ExpectedSafetyMarginTokens ([int]$script:ECManifest.ContextPlanner.SafetyMarginTokens) -ReviewStatus ([string]$PilotJob.ReviewStatus) -ReviewRecord $ReviewRecord
    return $reuse
}
function Release-ECQwen36PilotUnit {
    param([string]$ReleaseUnit)
    $state=Get-ECState
    $model=Get-ECQwenDefinition -ModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL'
    $readiness=Test-ECQwen36PilotReleaseUnitReadiness -State $state -Model $model -PilotDefinition $script:ECManifest.QwenPilot -ReleaseUnit $ReleaseUnit
    if(-not $readiness.Ready){throw ('Qwen3.6 release unit '+$ReleaseUnit+' remains held: '+(@($readiness.Errors)-join '; '))}
    $releaseDefinition=$readiness.Definition
    $sceneInfo=Get-ECScene -SceneId ([string]$releaseDefinition.SceneId)
    $stoppedRuntimeEvidence=Get-ECQwen36StoppedRuntimeEvidence -Model $model
    $pilotContract=Test-ECQwen36PilotEvidenceContract -Model $model -ReleaseDefinition $releaseDefinition -PilotJob $readiness.Job -Record $readiness.Record -SceneInfo $sceneInfo -StoppedRuntimeEvidence $stoppedRuntimeEvidence
    if(-not $pilotContract.Passed){throw ('Qwen3.6 release unit '+$ReleaseUnit+' remains held by exact runtime/evidence revalidation: '+(@($pilotContract.Errors)-join '; '))}
    if($null -eq $state.PSObject.Properties['PilotReleaseUnits']){$state|Add-Member -NotePropertyName PilotReleaseUnits -NotePropertyValue @()}
    if(@($state.PilotReleaseUnits|Where-Object {$_.ReleaseUnit -ceq $ReleaseUnit -and $_.Decision -ceq 'RELEASED'}).Count -gt 0){throw ('Qwen3.6 release unit was already released: '+$ReleaseUnit)}
    $cells=New-ECQwen36PilotReleaseCells -Model $model -ReleaseDefinition $releaseDefinition -PilotDefinition $script:ECManifest.QwenPilot
    $reuse=$null
    $reuseReasons=@('Compound probes are pilot-only and categorically ineligible for matrix reuse.')
    if($releaseDefinition.UnitType -eq 'BaselineScene'){
        $reuseCheck=Test-ECQwen36BaselineReuse -Model $model -SceneInfo $sceneInfo -PilotJob $readiness.Job -PilotRecord $readiness.Record -ReviewRecord $readiness.Review -StoppedRuntimeEvidence $stoppedRuntimeEvidence
        if($reuseCheck.Eligible){$reuse=$reuseCheck.Record;$reuseReasons=@()}
        else{$reuseReasons=@($reuseCheck.Reasons)}
    }
    $releaseTag='RELEASE-Q36-'+($ReleaseUnit -replace '[^A-Za-z0-9]+','-')
    Write-Host ('Release unit: '+$ReleaseUnit)
    Write-Host ('Pilot RunId: '+[string]$readiness.Job.RunId+' | Scene='+[string]$readiness.Job.SceneId+' | Preset='+[string]$readiness.Job.PresetId+' | Review=APPROVE')
    Write-Host ('Cells to create: '+$cells.Count+' | Exact baseline reuse: '+[bool]($null -ne $reuse))
    if($reuseReasons.Count -gt 0){Write-Host ('Pilot remains fresh evidence only: '+($reuseReasons -join '; ')) -ForegroundColor Yellow}
    $answer=Read-Host ('Type '+$releaseTag+' to release only this unit')
    if($answer -cne $releaseTag){Write-Host 'Selected Qwen3.6 release unit remains held.' -ForegroundColor Yellow;return}
    foreach($cell in $cells){
        $job=New-ECJob -Phase 'QWEN_FULL_Q36' -ModelId $model.ModelId -SceneId $cell.SceneId -PresetId $cell.PresetId -Parameters $cell.Parameters -Repetition ([int]$cell.Repetition) -LaneType 'FullMatrix'
        if($cell.ReuseCandidate -and $null -ne $reuse){
            $job.Status='Completed';$job.RunId=$reuse.RunId;$job.EvidencePath=$reuse.EvidencePath
            $job.ReuseFromPilotRunId=$reuse.RunId;$job.CompletedAt=(Get-Date).ToString('o')
            $job.ReviewStatus='APPROVE';$job.ReviewPath=$readiness.Job.ReviewPath
            $job.HoldReason='Pilot baseline reused after exact model/runtime/API/template/render-contract/context/output/preset/request/runner/manifest and human-review checks.'
        }
        $state.Jobs=@($state.Jobs)+@($job)
    }
    $releaseRecord=[pscustomobject]@{
        ReleaseUnit=$ReleaseUnit;UnitType=$releaseDefinition.UnitType;Decision='RELEASED'
        PilotRunIds=@([string]$readiness.Job.RunId);ReviewPath=[string]$readiness.Job.ReviewPath
        Reviewer=[string]$readiness.Review.Reviewer;ReviewedAt=[string]$readiness.Review.ReviewedAt
        ReleasedAt=(Get-Date).ToString('o');CellsCreated=$cells.Count
        ReusedPilotRunId=$(if($null -ne $reuse){[string]$reuse.RunId}else{''})
        ReuseDeniedReasons=@($reuseReasons)
    }
    $state.PilotReleaseUnits=@($state.PilotReleaseUnits)+@($releaseRecord)
    $allPilot=@($state.Jobs|Where-Object {$_.Phase -eq 'QWEN_PILOT_Q36'})
    if($allPilot.Count -eq 7 -and @($allPilot|Where-Object {$_.Status -ne 'Completed' -or $_.ReviewStatus -ne 'APPROVE'}).Count -eq 0){
        $allReviewEvidence=$true
        foreach($candidate in $allPilot){if(-not (Get-ECQwen36HumanReviewEvidence -Job $candidate).Passed){$allReviewEvidence=$false}}
        if($allReviewEvidence){
            $summary=Get-ECProperty -Object $state.PilotReviews -Name $model.ModelId -Default $null
            if($null -eq $summary){$summary=[pscustomobject]@{};$state.PilotReviews|Add-Member -NotePropertyName $model.ModelId -NotePropertyValue $summary}
            $summary|Add-Member -NotePropertyName Decision -NotePropertyValue 'APPROVE' -Force
            $summary|Add-Member -NotePropertyName ReviewedAt -NotePropertyValue (Get-Date).ToString('o') -Force
            $summary|Add-Member -NotePropertyName Reviewer -NotePropertyValue 'Local operator; all seven individual pilot reviews approved' -Force
        }
    }
    Save-ECCampaignState -State $state
    Write-Host ('Released '+$ReleaseUnit+': '+$cells.Count+' cells; reused '+[int]($null -ne $reuse)+' baseline run(s); fresh generations='+($cells.Count-[int]($null -ne $reuse))+'.') -ForegroundColor Green
}
function Release-ECQwenFullQueue {
    param([string]$ModelId,[string]$ReleaseUnit='')
    if($ModelId -like 'Qwen3.6*'){
        if([string]::IsNullOrWhiteSpace($ReleaseUnit)){
            $ReleaseUnit=Read-Host 'Release unit: BASELINE:BM-CHRON-001, BASELINE:BM-SYNTH-001, BASELINE:BM-WRITE-001, BASELINE:BM-SEMANTIC-001, PRESET-A, PRESET-B, or PRESET-C'
        }
        Release-ECQwen36PilotUnit -ReleaseUnit $ReleaseUnit
        return
    }
    $state=Get-ECState
    $model=Get-ECQwenDefinition -ModelId $ModelId
    $phase='QWEN_PILOT_Q4';if($ModelId -like 'Qwen3.6*'){$phase='QWEN_PILOT_Q36'}
    $pilot=@($state.Jobs|Where-Object {$_.Phase -eq $phase -and $_.Status -in @('Completed','CompletedWithWarnings')})
    if($pilot.Count -ne 7 -or @($pilot|Where-Object {$_.Status -ne 'Completed'}).Count -gt 0){throw 'All seven pilot jobs must complete without warnings before release.'}
    if(@($pilot|Where-Object {$_.ReviewStatus -ne 'APPROVE'}).Count -gt 0){throw 'Each of the seven pilot outputs must be individually reviewed and marked APPROVE in the review menu before full-queue release.'}
    $answer=Read-Host ('Review all seven pilot outputs for '+$ModelId+' and type APPROVE to create the 48-run matrix')
    if($answer -cne 'APPROVE'){Write-Host 'Full queue remains unreleased.' -ForegroundColor Yellow;return}
    if($null -eq $state.PilotReviews.PSObject.Properties[$ModelId]){$state.PilotReviews|Add-Member -NotePropertyName $ModelId -NotePropertyValue ([pscustomobject]@{Decision='APPROVE';ReviewedAt=(Get-Date).ToString('o');Reviewer='Local operator'})}
    else{$state.PilotReviews.$ModelId.Decision='APPROVE';$state.PilotReviews.$ModelId.ReviewedAt=(Get-Date).ToString('o')}
    $reuseCount=0
    foreach($scene in @($script:ECManifest.QwenScenes)){
        $pilotJob=@($pilot|Where-Object {$_.SceneId -eq $scene.BenchmarkId -and $_.LaneType -eq 'PilotBaseline'})|Select-Object -First 1
        $reuse=$null
        if($pilotJob -and (Test-Path -LiteralPath $pilotJob.EvidencePath -PathType Leaf)){
            $rec=Get-Content -LiteralPath $pilotJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
            $expectedRuntimeHash='';$expectedModelHash=''
            if($ModelId -like 'Qwen3.6*'){$gate=Get-Content -LiteralPath (Join-Path $script:ECWorkspace 'Launcher\State\Qwen36RustingStrata189Gate.json') -Raw -Encoding UTF8|ConvertFrom-Json;$expectedRuntimeHash=$gate.RuntimeSha256;$expectedModelHash=$gate.ModelSha256}
            else{$gate=Get-Content -LiteralPath (Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataGate.json') -Raw -Encoding UTF8|ConvertFrom-Json;$expectedRuntimeHash=$gate.Runtime.Sha256;$expectedModelHash=$gate.FirstShard.Sha256}
            $sceneNow=Get-ECScene -SceneId $scene.BenchmarkId
            $expectedPromptHash=Get-ECHashText -Text (([string]$sceneNow.Scene.SystemPrompt)+[Environment]::NewLine+[string]$sceneNow.Scene.UserPrompt)
            $expectedParameters=ConvertTo-ECJson -Object $model.BaselinePreset.Parameters
            $actualParameters=ConvertTo-ECJson -Object $rec.PresetParameters
            $exact=($rec.ModelId -eq $ModelId -and $rec.RuntimeSHA256 -eq $expectedRuntimeHash -and $rec.ModelSHA256 -eq $expectedModelHash -and $rec.SceneSHA256 -eq $sceneNow.SHA256 -and $rec.PromptSHA256 -eq $expectedPromptHash -and $rec.ContextTokens -eq 4096 -and $rec.RequestedMaxTokens -eq $scene.MaxTokens -and $rec.PresetId -eq $model.BaselinePreset.Id -and $actualParameters -eq $expectedParameters -and $rec.RunnerSHA256 -eq $script:ECRunnerHash -and $rec.FinishReason -eq 'stop' -and $rec.ContextFitConfirmed -eq $true -and -not [string]::IsNullOrWhiteSpace([string]$rec.ApiModelId) -and [string]$rec.Status -eq 'Completed')
            if($exact){$reuse=$rec}
        }
        $conditions=@([pscustomobject]@{Id=$model.BaselinePreset.Id;Parameters=$model.BaselinePreset.Parameters})+@($model.CompoundPresets)
        foreach($condition in $conditions){for($rep=1;$rep -le 3;$rep++){
            $job=New-ECJob -Phase $(if($ModelId -like 'Qwen3.6*'){'QWEN_FULL_Q36'}else{'QWEN_FULL_Q4'}) -ModelId $ModelId -SceneId $scene.BenchmarkId -PresetId $condition.Id -Parameters $condition.Parameters -Repetition $rep -LaneType 'FullMatrix'
            if($condition.Id -eq $model.BaselinePreset.Id -and $rep -eq 1 -and $null -ne $reuse){$job.Status='Completed';$job.RunId=$reuse.RunId;$job.EvidencePath=$reuse.EvidencePath;$job.ReuseFromPilotRunId=$reuse.RunId;$job.CompletedAt=(Get-Date).ToString('o');$job.HoldReason='Pilot baseline reused after exact model/runtime/scene/context/output/preset/runner checks.';$reuseCount++}
            $state.Jobs=@($state.Jobs)+@($job)
        }}
    }
    Save-ECCampaignState -State $state
    Write-Host ('Full Qwen matrix released. 48 cells; reused '+$reuseCount+' pilot baseline runs; additional generation count='+(48-$reuseCount)+'.') -ForegroundColor Green
}
function Invoke-ECLegacyCore {
    $state=Get-ECState
    $pending=@($state.Jobs|Where-Object {$_.Phase -eq 'LEGACY_CORE' -and $_.Status -eq 'Queued'})
    if($pending.Count -eq 0){Write-Host 'No queued legacy core jobs.' -ForegroundColor Yellow;return}
    Invoke-ECLegacyPhase -Phase 'LEGACY_CORE'
}
function Release-ECNemotronConditional {
    $state=Get-ECState
    $core=@($state.Jobs|Where-Object {$_.Phase -eq 'LEGACY_CORE' -and $_.ModelId -eq 'Nemotron-3-Nano-4B' -and $_.SceneId -eq 'BM-CHRON-001'})
    if($core.Count -ne 6 -or @($core|Where-Object {$_.Status -ne 'Completed' -or $_.ReviewStatus -ne 'APPROVE'}).Count -gt 0){throw 'All six Nemotron N1/N4 core outputs must complete and be individually reviewed APPROVE before conditional release.'}
    $n4=@($core|Where-Object {$_.PresetId -eq 'NEMO-N4-SPECB'})
    $n1=@($core|Where-Object {$_.PresetId -eq 'NEMO-N1-BASE'})
    if($n4.Count -ne 3 -or $n1.Count -ne 3){throw 'Expected three official N1 baseline and three N4 candidate core results.'}
    $jobs=@($state.Jobs|Where-Object {$_.Phase -eq 'NEMOTRON_CONDITIONAL' -and $_.Status -eq 'HeldForReview'})
    if($jobs.Count -ne 6){throw 'Conditional Nemotron batch not found or already released.'}
    $rationale=Read-Host 'Record why N4 is repeatably better than official N1 without a hard provenance/constraint failure'
    if([string]::IsNullOrWhiteSpace($rationale)){throw 'A human comparison rationale is required; conditional lane remains held.'}
    $answer=Read-Host 'Type RELEASE-NEMOTRON-CONDITIONAL to release six one-factor follow-ups'
    if($answer -cne 'RELEASE-NEMOTRON-CONDITIONAL'){return}
    foreach($job in $jobs){$job.Status='Queued';$job.HoldReason='Human-reviewed repeatable N4 advantage; rationale='+$rationale}
    if($null -eq $state.PSObject.Properties['ConditionalReleaseNotes']){$state|Add-Member -NotePropertyName ConditionalReleaseNotes -NotePropertyValue ([pscustomobject]@{})}
    $state.ConditionalReleaseNotes|Add-Member -NotePropertyName Nemotron -NotePropertyValue ([pscustomobject]@{Rationale=$rationale;ReleasedAt=(Get-Date).ToString('o');CoreRunIds=@($core|ForEach-Object {$_.RunId})}) -Force
    Save-ECCampaignState -State $state
}
function Release-ECWinnerCrossValidation {
    param([ValidateSet('Gemma-4-26B-A4B','Phi-4-mini-instruct')][string]$ModelId,[string]$WinnerPresetId)
    $model=Get-ECModelDefinition -ModelId $ModelId
    $allowed=@($model.PrimaryConditions|ForEach-Object {$_.Id})
    if($allowed -notcontains $WinnerPresetId){throw 'Selected winner is not one of the tested primary conditions.'}
    $stateBefore=Get-ECState
    $primary=@($stateBefore.Jobs|Where-Object {$_.ModelId -eq $ModelId -and $_.SceneId -eq $model.PrimaryScene})
    if($primary.Count -eq 0 -or @($primary|Where-Object {$_.Status -ne 'Completed' -or $_.ReviewStatus -ne 'APPROVE'}).Count -gt 0){throw 'Every primary-ladder output must complete and be individually reviewed APPROVE before selecting the winner.'}
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.ModelId -eq $ModelId -and $_.LaneType -eq 'WinnerCrossValidation' -and $_.Status -eq 'HeldForReview'})
    if($jobs.Count -ne 3){throw 'Expected exactly three held winner cross-validation requests.'}
    $winner=@($model.PrimaryConditions|Where-Object {$_.Id -eq $WinnerPresetId})|Select-Object -First 1
    foreach($job in $jobs){$job.PresetId=$WinnerPresetId;$job.Parameters=$winner.Parameters;$job.JobId=$job.Phase+'|'+$job.ModelId+'|'+$job.SceneId+'|'+$WinnerPresetId+'|R'+$job.Repetition;$job.Status='Queued';$job.HoldReason='Released after human winner selection: '+$WinnerPresetId}
    $state.WinnerSelections|Add-Member -NotePropertyName $ModelId -NotePropertyValue ([pscustomobject]@{WinnerPresetId=$WinnerPresetId;SelectedAt=(Get-Date).ToString('o')}) -Force
    Save-ECCampaignState -State $state
}
function Set-ECJobReview {
    param([string]$RunId,[ValidateSet('APPROVE','HOLD','REJECT')][string]$Decision,[string]$Comment='')
    $state=Get-ECState
    $job=@($state.Jobs|Where-Object {$_.RunId -eq $RunId})|Select-Object -First 1
    if($null -eq $job -or -not(Test-Path -LiteralPath $job.EvidencePath -PathType Leaf)){throw 'RunId/evidence file not found in campaign index.'}
    if([string]$job.Phase -eq 'BM_DISTILL_PACKET' -and $Decision -eq 'APPROVE'){
        $packet=Get-Content -LiteralPath $job.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
        if([string]$job.Status -ne 'Completed' -or $null -eq $packet.ComponentPacketValidation -or $packet.ComponentPacketValidation.Passed -ne $true){throw 'Packet approval requires completed generation and deterministic PASS.'}
        if([string]::IsNullOrWhiteSpace($Comment)){throw 'Human semantic-review comment is required for BM-DISTILL packet approval.'}
    }
    $reviewedAt=Get-Date
    $review=[pscustomobject]@{RunId=$RunId;Decision=$Decision;Comment=$Comment;ReviewedAt=$reviewedAt.ToString('o');Reviewer='Local operator'}
    $reviewPath=Join-Path $script:ECReviewRoot ($RunId+'.review.'+$reviewedAt.ToString('yyyyMMdd_HHmmss_fff')+'.json')
    Write-ECJson -Object $review -Path $reviewPath -NoOverwrite
    if($null -eq $job.PSObject.Properties['ReviewHistory']){$job|Add-Member -NotePropertyName ReviewHistory -NotePropertyValue @()}
    $job.ReviewHistory=@($job.ReviewHistory)+@($review)
    $job.ReviewStatus=$Decision;$job.ReviewPath=$reviewPath
    Save-ECCampaignState -State $state
}
function Resume-ECInterruptedJobs {
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.Status -eq 'Interrupted'})
    if($jobs.Count -eq 0){Write-Host 'No interrupted campaign jobs.' -ForegroundColor Yellow;return}
    $answer=Read-Host ('After checking the previous attempt/evidence, type RESUME to requeue '+$jobs.Count+' interrupted jobs')
    if($answer -cne 'RESUME'){return}
    foreach($job in $jobs){$job.Status='Queued';$job.HoldReason='Explicit RESUME after process interruption; previous attempt remains in AttemptHistory.'}
    Save-ECCampaignState -State $state
}
function Resume-ECHeldLane {
    param([string]$ModelId,[string]$SceneId)
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.ModelId -eq $ModelId -and $_.SceneId -eq $SceneId -and $_.Status -eq 'HeldForRepair'})
    if($jobs.Count -eq 0){Write-Host 'No held jobs found for that model/scene.' -ForegroundColor Yellow;return}
    $answer=Read-Host ('After repairing the cause and reviewing prior evidence, type RESUME to release '+$jobs.Count+' held jobs')
    if($answer -cne 'RESUME'){return}
    foreach($job in $jobs){$job.Status='Queued';$job.HoldReason='Manually resumed after repair; prior attempts remain in AttemptHistory.'}
    Save-ECCampaignState -State $state
}
function Invoke-ECQwen4TechnicalQualification {
    Assert-ECNoKoboldRuntime
    $ceiling=Start-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace -MaximumPerformancePercent ([int]$script:ECManifest.ExecutionPolicy.ProcessorMaximumPerformanceCeilingPercent)
    try{
        $model=Get-ECQwenDefinition -ModelId 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS'
        $life=Join-Path $script:ECQwenModuleRoot 'Qwen4RustingStrataLifecycle.ps1'
        if(-not(Test-Path -LiteralPath $life -PathType Leaf)){throw 'Qwen4 lifecycle adapter is missing.'}
        . $life
        $gatePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataGate.json'
        $statePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataServer.json'
        $null=Invoke-Qwen4TechnicalQualification -WorkspaceRoot $script:ECWorkspace -ModelDefinition $model -GatePath $gatePath -StatePath $statePath -RunRoot $script:ECRunRoot
        $state=Get-ECState
        foreach($job in @($state.Jobs|Where-Object {$_.Phase -eq 'QWEN_PILOT_Q4' -and $_.Status -eq 'HeldForRepair'})){$job.Status='Queued';$job.HoldReason='Technical Qwen4 exact-input/runtime/API/unload/stop qualification passed.'}
        Save-ECCampaignState -State $state
        Write-Host 'Qwen4 cleared for its seven-request semantic pilot only.' -ForegroundColor Green
    }finally{
        $restore=Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace
        Write-Host ('Qwen4 technical qualification processor ceiling restore: '+$restore.Status+' | '+$restore.Message) -ForegroundColor Green
    }
}
function Show-ECCampaignStatus {
    $state=Get-ECState
    Write-Host ''
    Write-Host 'INTEGRATED EXECUTION CAMPAIGN v0.5' -ForegroundColor Cyan
    Write-Host ('Manifest SHA-256: '+$script:ECManifestHash) -ForegroundColor DarkGray
    foreach($group in @($state.Jobs|Group-Object Phase)){
        $counts=@($group.Group|Group-Object Status|ForEach-Object {$_.Name+'='+$_.Count}) -join ', '
        Write-Host ($group.Name+': '+$counts)
    }
    Write-Host 'Qwen pilot reviews:'
    foreach($model in @($script:ECManifest.QwenModels)){
        $decision=Get-ECProperty -Object $state.PilotReviews -Name ([string]$model.ModelId) -Default $null
        $text='PENDING';if($null -ne $decision){$text=[string]$decision.Decision}
        Write-Host ('  '+$model.ModelId+': '+$text)
    }
    Write-Host ''
}
function Export-ECReviewPacket {
    $state=Get-ECState
    $records=@()
    foreach($job in @($state.Jobs|Where-Object {$_.EvidencePath -and (Test-Path -LiteralPath $_.EvidencePath -PathType Leaf)})){
        $run=Get-Content -LiteralPath $job.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
        $records+=@([pscustomobject]@{JobId=$job.JobId;RunId=$job.RunId;Phase=$job.Phase;ModelId=$job.ModelId;SceneId=$job.SceneId;PresetId=$job.PresetId;Repetition=$job.Repetition;Status=$job.Status;EvidencePath=$job.EvidencePath;VisibleOutput=$run.VisibleOutput;ReasoningContent=$run.ReasoningContent;Warnings=$run.Warnings})
    }
    $packet=[pscustomobject]@{CampaignId=$state.CampaignId;CreatedAt=(Get-Date).ToString('o');ManifestSHA256=$script:ECManifestHash;RunnerSHA256=$script:ECRunnerHash;PilotReviews=$state.PilotReviews;WinnerSelections=$state.WinnerSelections;ComponentReviews=(Get-ECProperty -Object $state -Name 'ComponentReviews' -Default $null);Runs=$records}
    $path=Join-Path $script:ECReviewRoot ('CampaignReview_'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.json')
    Write-ECJson -Object $packet -Path $path -NoOverwrite
    Write-Host ('Review packet created: '+$path) -ForegroundColor Green
    Start-Process -FilePath 'explorer.exe' -ArgumentList ('"'+$script:ECReviewRoot+'"')|Out-Null
}
function Get-ECRouteFixtureResult {
    param([ValidateSet('A','B')][string]$Scenario)
    $safety=512;$auditWindow=12288;$auditMaxOutput=768
    if($Scenario -eq 'A'){
        $inputTokens=11300;$requestedOutputTokens=640;$required=$inputTokens+$requestedOutputTokens+$safety
        $distillInput=11300;$distillMaxOutput=3072;$distillWindow=16384;$distillRequired=$distillInput+$distillMaxOutput+$safety
        $passed=($required -gt $auditWindow) -and ($distillRequired -le $distillWindow) -and ($requestedOutputTokens -le $auditMaxOutput)
        return [pscustomobject]@{Scenario='A';InputTokens=$inputTokens;RequestedOutputTokens=$requestedOutputTokens;SafetyMarginTokens=$safety;AuditContextWindow=$auditWindow;AuditRequiredTokens=$required;DirectAuditFits=$false;DistillerInputTokens=$distillInput;DistillerMaxOutputTokens=$distillMaxOutput;DistillerContextWindow=$distillWindow;DistillerRequiredTokens=$distillRequired;DistillerFits=($distillRequired -le $distillWindow);Route=@('DISTILL-4B','AUDIT-26B');Qualification='SyntheticOnly';Passed=[bool]$passed;Note='The distilled packet must be recounted before AUDIT-26B; no token count is assumed for its output.'}
    }
    $inputTokens=5500;$requestedOutputTokens=640;$required=$inputTokens+$requestedOutputTokens+$safety;$fits=$required -le $auditWindow
    return [pscustomobject]@{Scenario='B';InputTokens=$inputTokens;RequestedOutputTokens=$requestedOutputTokens;SafetyMarginTokens=$safety;AuditContextWindow=$auditWindow;AuditRequiredTokens=$required;DirectAuditFits=[bool]$fits;Route=@('AUDIT-26B');Qualification='SyntheticOnly';Passed=[bool]$fits;Note='Direct qualified auditor route; no distiller or writer is added.'}
}
function Invoke-ECRouteFixturePhase {
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.Phase -eq 'BM_ROUTE_FIXTURE' -and $_.Status -eq 'Queued'})
    if($jobs.Count -eq 0){Write-Host 'No queued BM-ROUTE-001 synthetic fixtures.' -ForegroundColor Yellow;return}
    $sceneInfo=Get-ECScene -SceneId 'BM-ROUTE-001'
    foreach($original in $jobs){
        $live=Get-ECState;$job=@($live.Jobs|Where-Object {$_.JobId -eq $original.JobId})|Select-Object -First 1
        if($null -eq $job -or $job.Status -ne 'Queued'){continue}
        $job.Status='Running';$job.Attempts=[int]$job.Attempts+1;$job.StartedAt=(Get-Date).ToString('o');Save-ECCampaignState -State $live
        try{
            $route=Get-ECRouteFixtureResult -Scenario ([string]$job.Parameters.Scenario)
            $runId=(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
            $record=[pscustomobject]@{SchemaVersion=1;RunId=$runId;CampaignId=$script:ECManifest.CampaignId;Phase=$job.Phase;ComponentId=$job.ComponentId;ExecutionKind='DeterministicFixture';GenerativeCalls=0;LaneId=$job.LaneId;LaneType=$job.LaneType;ModelId='DeterministicController';RuntimeId='None';SceneId=$job.SceneId;ScenePath=$sceneInfo.Path;SceneSHA256=$sceneInfo.SHA256;PresetId=$job.PresetId;Scenario=[string]$job.Parameters.Scenario;RouteEvidence=$route;SourceVersion=[string]$sceneInfo.Scene.SourceVersion;Status=$(if($route.Passed){'Completed'}else{'CompletedWithWarnings'});SyntheticOnly=$true;RoleQualificationChanged=$false;SemanticStatus='PENDING_HUMAN_REVIEW';StartedAt=$job.StartedAt;CompletedAt=(Get-Date).ToString('o');HumanReview='Pending';RunnerSHA256=$script:ECRunnerHash;CreatedAt=(Get-Date).ToString('o')}
            $saved=Save-ECRunRecord -Record $record
            $job.RunId=$saved.RunId;$job.EvidencePath=$saved.EvidencePath;$job.CompletedAt=$saved.CompletedAt;$job.Status=$saved.Status
            $job.LastError=$(if($saved.Status -eq 'Completed'){''}else{'Synthetic route fixture failed.'})
            $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;RunId=$job.RunId;Status=$job.Status;EvidencePath=$job.EvidencePath;CompletedAt=$job.CompletedAt;Error=$job.LastError})
            Save-ECCampaignState -State $live
        }catch{$job.Status='HeldForRepair';$job.LastError=$_.Exception.Message;$job.CompletedAt=(Get-Date).ToString('o');Save-ECCampaignState -State $live}
    }
}
function Invoke-ECComponentPilots {
    param([switch]$RunTrack,[switch]$RunRoute)
    if($RunTrack){Invoke-ECLegacyPhase -Phase 'BM_TRACK_PILOT'}
    if($RunRoute){Invoke-ECRouteFixturePhase}
}
function Release-ECComponentDistillCandidate {
    param([ValidateSet('Phi-4-mini-instruct','Nemotron-3-Nano-4B')][string]$ModelId,[Parameter(Mandatory=$true)][string]$Rationale)
    if([string]::IsNullOrWhiteSpace($Rationale)){throw 'A human selection rationale is required.'}
    $state=Get-ECState
    $trackAll=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-TRACK-001' -and $_.SceneId -eq 'BM-TRACK-001'})
    if($trackAll.Count -ne 2 -or @($trackAll|Where-Object {$_.Status -notin @('Completed','CompletedWithWarnings') -or $_.ReviewStatus -eq 'Pending'}).Count -gt 0){throw 'Both TRACK candidates must complete and receive individual review before helper selection.'}
    $track=@($trackAll|Where-Object {$_.ModelId -eq $ModelId -and $_.Status -eq 'Completed' -and $_.ReviewStatus -eq 'APPROVE'})
    if($track.Count -ne 1){throw 'Selected helper must pass BM-TRACK and receive APPROVE.'}
    $role=Get-ECModelDefinition -ModelId $ModelId
    $roleEvidence=@($state.Jobs|Where-Object {$_.Phase -eq 'LEGACY_CORE' -and $_.ModelId -eq $ModelId -and $_.SceneId -eq [string]$role.PrimaryScene -and $_.Status -eq 'Completed' -and $_.ReviewStatus -eq 'APPROVE' -and $_.EvidencePath -and (Test-Path -LiteralPath $_.EvidencePath -PathType Leaf)})
    if($roleEvidence.Count -lt 1){throw ('Human-approved v0.5 primary-scene role evidence is required before selecting '+$ModelId+' as the distiller.')}
    $packetJobs=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_PACKET'})
    if($packetJobs.Count -ne 2){throw 'Expected exactly two held candidate packet lanes.'}
    $selected=@($packetJobs|Where-Object {$_.ModelId -eq $ModelId -and $_.Status -eq 'HeldForReview'})
    if($selected.Count -ne 1){throw 'Selected distiller is missing, already released, or not independently held.'}
    foreach($job in $packetJobs){if($job.ModelId -eq $ModelId){$job.Status='Queued';$job.HoldReason='Selected after BM-TRACK-001 human approval: '+$Rationale}else{$job.HoldReason='Not selected for BM-DISTILL-001; remains held. '+$Rationale}}
    if($null -eq $state.PSObject.Properties['ComponentReviews']){$state|Add-Member -NotePropertyName ComponentReviews -NotePropertyValue ([pscustomobject]@{})}
    $state.ComponentReviews|Add-Member -NotePropertyName BM_DISTILL_HELPER -NotePropertyValue ([pscustomobject]@{ModelId=$ModelId;Rationale=$Rationale;SelectedAt=(Get-Date).ToString('o')}) -Force
    Save-ECCampaignState -State $state
}
function Release-ECComponentDistillContinuation {
    $state=Get-ECState
    $reviews=Get-ECProperty -Object $state -Name 'ComponentReviews' -Default $null
    $selection=Get-ECProperty -Object $reviews -Name 'BM_DISTILL_HELPER' -Default $null
    if($null -eq $selection){throw 'No human-selected BM-DISTILL helper exists.'}
    $modelId=[string]$selection.ModelId
    $packetJob=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_PACKET' -and $_.ModelId -eq $modelId})|Select-Object -First 1
    if($null -eq $packetJob -or $packetJob.Status -ne 'Completed' -or $packetJob.ReviewStatus -ne 'APPROVE'){throw 'Selected packet must complete and receive APPROVE after deterministic and semantic review.'}
    $packet=Get-Content -LiteralPath $packetJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
    if($null -eq $packet.ComponentPacketValidation -or $packet.ComponentPacketValidation.Passed -ne $true){throw 'Selected packet deterministic gate did not pass.'}
    $pair=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_GEMMA_COMPARE'})
    if($pair.Count -ne 2 -or @($pair|Where-Object {$_.Status -ne 'HeldForReview'}).Count -gt 0){throw 'Expected two held direct/assisted Gemma arms.'}
    foreach($job in $pair){
        $job.Status='Queued';$job.DistillerRunId=[string]$packetJob.RunId;$job.DistillerModelId=$modelId
        $job.DistillerEvidencePath=[string]$packetJob.EvidencePath;$job.PacketSHA256=[string]$packet.ComponentPacketSHA256
        $job.HoldReason='Released after deterministic packet PASS and human semantic approval.'
    }
    $reviews|Add-Member -NotePropertyName BM_DISTILL_CONTINUATION_RELEASE -NotePropertyValue ([pscustomobject]@{ModelId=$modelId;PacketRunId=$packetJob.RunId;ReleasedAt=(Get-Date).ToString('o');ReviewPath=$packetJob.ReviewPath}) -Force
    Save-ECCampaignState -State $state
}
function Test-ECDistillPairContextFit {
    Assert-ECNoQwenRuntime
    $state=Get-ECState
    $pair=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_GEMMA_COMPARE' -and $_.Status -eq 'Queued'})
    if($pair.Count -ne 2){throw 'Both paired Gemma arms must be queued together.'}
    $direct=@($pair|Where-Object {$_.PresetId -eq 'GEMMA-DISTILL-DIRECT'})|Select-Object -First 1
    $assisted=@($pair|Where-Object {$_.PresetId -eq 'GEMMA-DISTILL-ASSISTED'})|Select-Object -First 1
    if($null -eq $direct -or $null -eq $assisted){throw 'Direct/assisted Gemma pair is incomplete.'}
    try{
        $model=Get-ECModelDefinition -ModelId 'Gemma-4-26B-A4B'
        $binding=Get-ECModelBinding -Model $model
        if(-not(Start-OrSwitchModel -TargetModelFile ([string]$binding.ModelFile) -Quiet -ContextSizeOverride 3072)){throw 'Runtime Manager could not load Gemma at exact 3072 context.'}
        $active=Get-LocalAIActiveModelContext -WorkspaceRoot $script:ECWorkspace -BaseUrl $script:ECBaseUrl -Port ([int]([uri]$script:ECBaseUrl).Port)
        if(-not [string]::Equals([string]$active.ModelFile,[string]$binding.ModelFile,[StringComparison]::OrdinalIgnoreCase)){throw 'Active Gemma model identity mismatch.'}
        $live=Get-LocalAIKoboldContextLimit -BaseUrl $script:ECBaseUrl
        if([int]$live -ne 3072){throw ('AppliedContextMismatch: expected 3072, found '+$live)}
        $resolved=Get-LocalAIModelGenerationProfile -WorkspaceRoot $script:ECWorkspace -ModelContext $active
        foreach($job in @($direct,$assisted)){
            $sceneInfo=Get-ECDistillContinuationSceneInfo -Job $job
            $plan=Get-ECContextPlan -ModelId ([string]$job.ModelId) -ModelFile ([string]$binding.ModelFile) -Profile $resolved.Profile -SceneInfo $sceneInfo -RequiredContextTokens 3072
            if([int]$plan.ContextTokens -ne 3072 -or [int]$plan.MaxTokens -ne 700){throw 'Exact paired context/output contract is not 3072/700.'}
            $job.ContextTokens=[int]$plan.ContextTokens;$job.ContextPlanHash=[string]$plan.PlanSHA256;$job.PromptTokens=[int]$plan.PromptTokens
        }
        Save-ECCampaignState -State $state
        Write-Host ('Context preflight passed: direct='+$direct.PromptTokens+'; assisted='+$assisted.PromptTokens+'; exact context 3072; output 700.') -ForegroundColor Green
        return $true
    }catch{
        $reason=$_.Exception.Message;$status='HeldForRepair'
        if($reason -match '(?i)ContextFitFailure|NoSafeContext|AppliedContextMismatch'){$status='HeldNoSafeContext'}
        foreach($job in @($direct,$assisted)){$job.Status=$status;$job.HoldReason='Paired comparison not dispatched: '+$reason;$job.CompletedAt=(Get-Date).ToString('o')}
        Save-ECCampaignState -State $state
        Write-Host ('Both comparison arms held; no Gemma generation dispatched. '+$reason) -ForegroundColor Yellow
        return $false
    }
}
function Invoke-ECComponentDistillPacket {Invoke-ECLegacyPhase -Phase 'BM_DISTILL_PACKET'}
function Invoke-ECComponentDistillComparison {
    if(-not(Test-ECDistillPairContextFit)){return}
    Invoke-ECLegacyPhase -Phase 'BM_DISTILL_GEMMA_COMPARE'
    $state=Get-ECState
    $pair=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_GEMMA_COMPARE'})
    $directJob=@($pair|Where-Object {$_.PresetId -eq 'GEMMA-DISTILL-DIRECT'})|Select-Object -First 1
    $assistedJob=@($pair|Where-Object {$_.PresetId -eq 'GEMMA-DISTILL-ASSISTED'})|Select-Object -First 1
    if($null -eq $directJob -or $null -eq $assistedJob -or $directJob.Status -notin @('Completed','CompletedWithWarnings') -or $assistedJob.Status -notin @('Completed','CompletedWithWarnings')){Write-Host 'Paired comparison incomplete; no outcome record created.' -ForegroundColor Yellow;return}
    $helperJob=@($state.Jobs|Where-Object {$_.RunId -eq [string]$directJob.DistillerRunId})|Select-Object -First 1
    if($null -eq $helperJob){throw 'Selected helper job is missing from campaign state.'}
    $helper=Get-Content -LiteralPath $helperJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
    $direct=Get-Content -LiteralPath $directJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
    $assisted=Get-Content -LiteralPath $assistedJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
    $metrics=Get-ECDistillComponentEconomyMetrics -HelperRecord $helper -DirectRecord $direct -AssistedRecord $assisted -ContextTokens 3072 -SafetyMarginTokens ([int]$script:ECManifest.ContextPlanner.SafetyMarginTokens)
    $runId=(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
    $record=[pscustomobject]@{
        SchemaVersion=1;RunId=$runId;CampaignId=$script:ECManifest.CampaignId;Phase='BM_DISTILL_COMPONENT_ECONOMY_OUTCOME'
        ComponentId='BM-DISTILL-001';ExecutionKind='PairedComparison'
        HelperModelId=$helper.ModelId;HelperRunId=$helper.RunId;HelperEvidencePath=$helper.EvidencePath
        DirectModelId=$direct.ModelId;DirectRunId=$direct.RunId;DirectEvidencePath=$direct.EvidencePath
        AssistedModelId=$assisted.ModelId;AssistedRunId=$assisted.RunId;AssistedEvidencePath=$assisted.EvidencePath
        GemmaProfileId=$direct.ModelProfileId;GemmaProfileSHA256=$direct.ModelProfileSHA256
        RuntimeId=$direct.RuntimeId;RuntimeSHA256=$direct.RuntimeSHA256
        SceneId='BM-DISTILL-CONTINUATION-001';SceneSHA256=$direct.SceneSHA256;ContextTokens=3072;RequestedMaxTokens=700
        ComponentEconomy=$metrics;FinalQualityDisposition='PENDING_HUMAN_REVIEW';ContextReliefDisposition=$metrics.ContextReliefDisposition
        WorkloadReliefDisposition='PENDING_HUMAN_REVIEW';ReviewStatus='PENDING_HUMAN_REVIEW'
        HelperOutput=$helper.VisibleOutput;DirectFinalOutput=$direct.VisibleOutput;AssistedFinalOutput=$assisted.VisibleOutput
        DirectDeterministicValidation=$direct.DeterministicFinalValidation;AssistedDeterministicValidation=$assisted.DeterministicFinalValidation
        HumanReview='Pending';RunnerSHA256=$script:ECRunnerHash;CreatedAt=(Get-Date).ToString('o')
    }
    $saved=Save-ECRunRecord -Record $record
    $reviews=Get-ECProperty -Object $state -Name 'ComponentReviews' -Default $null
    if($null -eq $reviews){$state|Add-Member -NotePropertyName ComponentReviews -NotePropertyValue ([pscustomobject]@{});$reviews=$state.ComponentReviews}
    $reviews|Add-Member -NotePropertyName BM_DISTILL_COMPARISON -NotePropertyValue ([pscustomobject]@{RunId=$saved.RunId;EvidencePath=$saved.EvidencePath;CreatedAt=$saved.CreatedAt;ReviewStatus='PENDING_HUMAN_REVIEW'}) -Force
    Save-ECCampaignState -State $state
    Write-Host ('BM-DISTILL paired outcome record: '+$saved.EvidencePath) -ForegroundColor Green
}
function Set-ECDistillOutcomeReview {
    param([string]$ComparisonRunId,
        [ValidateSet('NON_INFERIOR','IMPROVED','REGRESSED','FAILED')][string]$FinalQualityDisposition,
        [ValidateSet('YES','NO')][string]$UncertaintyRetention,
        [ValidateSet('PASS','PARTIAL','FAIL')][string]$HelperWorkCorrectness,
        [ValidateSet('YES','NO')][string]$DownstreamReDerivationRequired,
        [ValidateSet('YES','NO')][string]$DownstreamHelperWorkRepeated,
        [ValidateSet('CONTEXT_RELIEF_WIN','NO_CONTEXT_RELIEF','NOT_MATERIAL','PENDING')][string]$ContextReliefDisposition,
        [ValidateSet('WORKLOAD_RELIEF_WIN','NO_WORKLOAD_RELIEF','PENDING')][string]$WorkloadReliefDisposition,
        [ValidateRange(0,7)][int]$HardObligationCoverage,
        [ValidateRange(0,12)][int]$SourceIdCoverage,
        [ValidateRange(0,100000)][int]$RepairVerificationPromptTokens,
        [ValidateRange(0,100000)][int]$RepairVerificationCompletionTokens,
        [string]$Rationale)
    if([string]::IsNullOrWhiteSpace($Rationale)){throw 'Human outcome-review rationale is required.'}
    $state=Get-ECState
    $reviews=Get-ECProperty -Object $state -Name 'ComponentReviews' -Default $null
    $reference=Get-ECProperty -Object $reviews -Name 'BM_DISTILL_COMPARISON' -Default $null
    if($null -eq $reference -or [string]$reference.RunId -ne $ComparisonRunId -or -not(Test-Path -LiteralPath ([string]$reference.EvidencePath) -PathType Leaf)){throw 'BM-DISTILL comparison evidence identity mismatch.'}
    $comparison=Get-Content -LiteralPath ([string]$reference.EvidencePath) -Raw -Encoding UTF8|ConvertFrom-Json
    $metrics=$comparison.ComponentEconomy;$qualityPass=$FinalQualityDisposition -in @('NON_INFERIOR','IMPROVED')
    if($ContextReliefDisposition -eq 'CONTEXT_RELIEF_WIN' -and ([int]$metrics.DownstreamPromptTokensSaved -le 0 -or -not $qualityPass -or $HardObligationCoverage -ne 7 -or $SourceIdCoverage -ne 12 -or $UncertaintyRetention -ne 'YES')){throw 'CONTEXT_RELIEF_WIN requires positive prompt savings, non-inferior quality and complete obligations/provenance/uncertainties.'}
    if($WorkloadReliefDisposition -eq 'WORKLOAD_RELIEF_WIN' -and (-not $qualityPass -or $HardObligationCoverage -ne 7 -or $SourceIdCoverage -ne 12 -or $UncertaintyRetention -ne 'YES' -or $HelperWorkCorrectness -ne 'PASS' -or $DownstreamReDerivationRequired -ne 'NO' -or $DownstreamHelperWorkRepeated -ne 'NO')){throw 'WORKLOAD_RELIEF_WIN requires correct helper work, no repeat/re-derivation, full coverage and non-inferior quality.'}
    $qualityCost='NO_QUALITY_IMPROVEMENT_AT_ADDITIONAL_COST'
    if($FinalQualityDisposition -eq 'IMPROVED' -and ([int]$metrics.WholeRoutePromptTokensAssisted+[int]$metrics.WholeRouteCompletionTokensAssisted -gt [int]$metrics.WholeRoutePromptTokensDirect+[int]$metrics.WholeRouteCompletionTokensDirect)){$qualityCost='QUALITY_IMPROVEMENT_AT_ADDITIONAL_COST_NOT_EFFICIENCY'}
    $review=[pscustomobject]@{
        SchemaVersion=1;ComparisonRunId=$ComparisonRunId;ReviewedAt=(Get-Date).ToString('o');Reviewer='Local operator'
        FinalQualityDisposition=$FinalQualityDisposition;QualityCostDisposition=$qualityCost
        HardObligationCoverage=[pscustomobject]@{Required=7;Retained=$HardObligationCoverage}
        SourceIdCoverage=[pscustomobject]@{Required=12;Retained=$SourceIdCoverage};UncertaintyRetention=$UncertaintyRetention
        HelperWorkCorrectness=$HelperWorkCorrectness;DownstreamReDerivationRequired=$DownstreamReDerivationRequired
        DownstreamHelperWorkRepeated=$DownstreamHelperWorkRepeated
        RepairVerificationPromptTokens=$RepairVerificationPromptTokens;RepairVerificationCompletionTokens=$RepairVerificationCompletionTokens
        RepairAndVerificationTokens=$RepairVerificationPromptTokens+$RepairVerificationCompletionTokens
        ContextReliefDisposition=$ContextReliefDisposition;WorkloadReliefDisposition=$WorkloadReliefDisposition;Rationale=$Rationale
        WholeRoutePromptTokensDirect=$metrics.WholeRoutePromptTokensDirect
        WholeRoutePromptTokensAssisted=([int]$metrics.WholeRoutePromptTokensAssisted+$RepairVerificationPromptTokens)
        WholeRouteCompletionTokensDirect=$metrics.WholeRouteCompletionTokensDirect
        WholeRouteCompletionTokensAssisted=([int]$metrics.WholeRouteCompletionTokensAssisted+$RepairVerificationCompletionTokens)
    }
    $reviewPath=Join-Path $script:ECReviewRoot ($ComparisonRunId+'.component-economy-review.'+(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'.json')
    Write-ECJson -Object $review -Path $reviewPath -NoOverwrite
    $reviews|Add-Member -NotePropertyName BM_DISTILL_OUTCOME -NotePropertyValue ([pscustomobject]@{ComparisonRunId=$ComparisonRunId;ReviewPath=$reviewPath;FinalQualityDisposition=$FinalQualityDisposition;ContextReliefDisposition=$ContextReliefDisposition;WorkloadReliefDisposition=$WorkloadReliefDisposition;ReviewedAt=$review.ReviewedAt}) -Force
    Save-ECCampaignState -State $state
}

function Test-ECKestrelDirectDefinition {
    param($Definition,$ControlDefinition)
    $errors=New-Object System.Collections.ArrayList
    if([string]$Definition.Id -ne 'Pilot_Kestrel_GemmaDirect_v0170'){[void]$errors.Add('PipelineIdMismatch')}
    if($Definition.BenchmarkOnly -ne $true){[void]$errors.Add('BenchmarkOnlyRequired')}
    if([string]$Definition.ModelBinding -ne 'StageSpecificKoboldCppModels'){[void]$errors.Add('StageSpecificModelBindingRequired')}
    if([string]$Definition.DefaultInputFile -ne [string]$ControlDefinition.DefaultInputFile){[void]$errors.Add('SourceInputMismatch')}
    if((ConvertTo-Json -InputObject $Definition.ReferenceFiles -Depth 20 -Compress) -ne (ConvertTo-Json -InputObject $ControlDefinition.ReferenceFiles -Depth 20 -Compress)){[void]$errors.Add('AuthoritativeReferencesMismatch')}
    if([string]$Definition.CalculationPlanPath -ne [string]$ControlDefinition.CalculationPlanPath){[void]$errors.Add('CalculationPlanMismatch')}
    if(@($Definition.Stages).Count -ne 1){[void]$errors.Add('SingleStageRequired')}
    if(@($ControlDefinition.Stages).Count -lt 1){[void]$errors.Add('ControlFinalStageUnavailable');return [pscustomobject]@{Passed=$false;Errors=@($errors.ToArray())}}
    $controlFinal=@($ControlDefinition.Stages|Where-Object {$_.Id -eq [string]$ControlDefinition.FinalOutputStageId})|Select-Object -First 1
    $stage=@($Definition.Stages|Select-Object -First 1)[0]
    if([string]$Definition.FinalOutputStageId -ne [string]$stage.Id){[void]$errors.Add('FinalStageIdentityMismatch')}
    if([string]$stage.ModelProfileId -ne 'Gemma-4-26B-A4B'){[void]$errors.Add('GemmaProfileMismatch')}
    if([string]$stage.GenerationPreset -ne 'Creative-Exploratory' -or [string]$stage.GenerationPreset -ne [string]$controlFinal.GenerationPreset){[void]$errors.Add('GenerationPresetMismatch')}
    if([int]$stage.MaxTokens -ne 1500 -or [int]$stage.MaxTokens -ne [int]$controlFinal.MaxTokens){[void]$errors.Add('RequestedOutputMismatch')}
    if([int]$stage.MinimumOutputTokens -ne 800 -or [int]$stage.MinimumOutputTokens -ne [int]$controlFinal.MinimumOutputTokens){[void]$errors.Add('MinimumOutputMismatch')}
    if([string]$stage.OutputContract -cne [string]$controlFinal.OutputContract){[void]$errors.Add('FinalOutputContractMismatch')}
    if((ConvertTo-Json -InputObject $stage.OutputValidation -Depth 20 -Compress) -cne (ConvertTo-Json -InputObject $controlFinal.OutputValidation -Depth 20 -Compress)){[void]$errors.Add('FinalOutputValidationMismatch')}
    if([int]$Definition.ContextManager.RuntimeContextTokens -ne 4096){[void]$errors.Add('Exact4096ContextRequired')}
    if([int]$Definition.ContextManager.SafetyMarginTokens -ne 256 -or [int]$Definition.ContextManager.MinimumOutputTokens -ne 800 -or $Definition.ContextManager.NoOutputBudgetReduction -ne $true){[void]$errors.Add('StrictOutputBudgetPolicyMismatch')}
    if([string]$Definition.ContextManager.Mode -ne 'ExactTokenizerPreflight' -or $Definition.ContextManager.ExactTokenizerPreflight -ne $true){[void]$errors.Add('ExactTokenizerPreflightRequired')}
    $template=[string]$stage.UserPromptTemplate
    foreach($required in @('{{input}}','{{reference:kestrel_audit_facts}}','{{verified_calculations}}')){
        if(-not $template.Contains($required)){[void]$errors.Add(('Required source/calculation placeholder missing: '+$required))}
    }
    if($template -match '\{\{stage:|\{\{stage_validation:|\{\{previous_output\}\}'){[void]$errors.Add('PriorModelHandoffForbidden')}
    if([string]$Definition.BenchmarkLogging.DatasetName -ne 'Kestrel_Direct_Single_Gemma_v0170'){[void]$errors.Add('IndependentBenchmarkDatasetRequired')}
    return [pscustomobject]@{Passed=([bool]($errors.Count -eq 0));Errors=@($errors.ToArray())}
}
function Get-ECKestrelDirectReadiness {
    $definitionPath=Join-Path $script:ECWorkspace 'Config\Pipelines\Pilot_Kestrel_GemmaDirect_v0170.json'
    $controlPath=Join-Path $script:ECWorkspace 'Config\Pipelines\Pilot_Kestrel_GemmaControl_v0160.json'
    if(-not(Test-Path -LiteralPath $definitionPath -PathType Leaf)){throw 'Direct Gemma pipeline definition is missing.'}
    if(-not(Test-Path -LiteralPath $controlPath -PathType Leaf)){throw 'Matched Gemma control definition is missing.'}
    $definition=Get-Content -LiteralPath $definitionPath -Raw -Encoding UTF8|ConvertFrom-Json
    $control=Get-Content -LiteralPath $controlPath -Raw -Encoding UTF8|ConvertFrom-Json
    $contract=Test-ECKestrelDirectDefinition -Definition $definition -ControlDefinition $control
    if(-not $contract.Passed){throw ('Direct Gemma pipeline contract mismatch: '+(@($contract.Errors)-join ', '))}
    $inputPath=Join-Path $script:ECWorkspace ([string]$definition.DefaultInputFile)
    $factsPath=Join-Path $script:ECWorkspace ([string]$definition.ReferenceFiles.kestrel_audit_facts)
    $planPath=Join-Path $script:ECWorkspace ([string]$definition.CalculationPlanPath)
    foreach($required in @($inputPath,$factsPath,$planPath)){
        if(-not(Test-Path -LiteralPath $required -PathType Leaf)){throw ('Required original Kestrel input/facts/calculation-plan file is missing: '+$required)}
    }
    $null=Get-Content -LiteralPath $planPath -Raw -Encoding UTF8|ConvertFrom-Json
    return [pscustomobject]@{
        Definition=$definition;DefinitionPath=$definitionPath;DefinitionSHA256=(Get-ECSha256 -Path $definitionPath)
        InputPath=$inputPath;InputSHA256=(Get-ECSha256 -Path $inputPath)
        FactsPath=$factsPath;FactsSHA256=(Get-ECSha256 -Path $factsPath)
        CalculationPlanPath=$planPath;CalculationPlanSHA256=(Get-ECSha256 -Path $planPath)
        ContextTokens=4096;RequestedMaxTokens=1500;MinimumOutputTokens=800;SafetyMarginTokens=256
    }
}
function Release-ECKestrelDirectGemma {
    param([Parameter(Mandatory=$true)][string]$Rationale)
    if([string]::IsNullOrWhiteSpace($Rationale)){throw 'A written human release rationale is required.'}
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.ComponentId -eq 'KESTREL-DIRECT-GEMMA-001' -and $_.Phase -eq 'KESTREL_DIRECT_GEMMA'})
    if($jobs.Count -ne 1){throw 'Expected exactly one held direct Gemma Kestrel job.'}
    $job=$jobs[0]
    $generationCount=[int](Get-ECProperty -Object $job -Name 'GenerationCount' -Default 0)
    $mayHaveStarted=[bool](Get-ECProperty -Object $job -Name 'GenerationMayHaveStarted' -Default $false)
    if([string]$job.Status -notin @('HeldForReview','HeldNoSafeContext') -or $generationCount -gt 0 -or $mayHaveStarted){throw 'The comparator is one-shot and cannot be re-released after generation may have started.'}
    try{$ready=Get-ECKestrelDirectReadiness}catch{
        $job.Status='HeldForReview';$job.HoldReason='Required Kestrel source/facts/calculation-plan readiness remains blocked: '+$_.Exception.Message
        Save-ECCampaignState -State $state
        throw
    }
    $job.PipelineDefinitionSHA256=$ready.DefinitionSHA256;$job.SourceSHA256=$ready.InputSHA256
    $job.FactsSHA256=$ready.FactsSHA256;$job.CalculationPlanSHA256=$ready.CalculationPlanSHA256
    $job.ContextTokens=4096;$job.RequestedMaxTokens=1500;$job.MinimumOutputTokens=800;$job.SafetyMarginTokens=256
    $job.ReleaseRationale=$Rationale;$job.ReleasedAt=(Get-Date).ToString('o')
    $job.Status='Queued';$job.HoldReason='One direct Gemma run explicitly released. Strict 4096/1500/800/256 tokenizer gate; no auto-fallback or repeat.'
    Save-ECCampaignState -State $state
}
function Invoke-ECKestrelDirectGemma {
    Assert-ECNoQwenRuntime
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.ComponentId -eq 'KESTREL-DIRECT-GEMMA-001' -and $_.Phase -eq 'KESTREL_DIRECT_GEMMA'})
    if($jobs.Count -ne 1){throw 'Expected exactly one direct Gemma Kestrel job.'}
    $job=$jobs[0]
    if([string]$job.Status -ne 'Queued' -or [int](Get-ECProperty -Object $job -Name 'GenerationCount' -Default 0) -gt 0 -or [bool](Get-ECProperty -Object $job -Name 'GenerationMayHaveStarted' -Default $false)){throw 'Direct Gemma comparator is not released or has consumed its single permitted generation.'}
    $ready=Get-ECKestrelDirectReadiness
    foreach($check in @(
        [pscustomobject]@{Recorded=[string]$job.PipelineDefinitionSHA256;Current=[string]$ready.DefinitionSHA256;Name='pipeline definition'},
        [pscustomobject]@{Recorded=[string]$job.SourceSHA256;Current=[string]$ready.InputSHA256;Name='original source'},
        [pscustomobject]@{Recorded=[string]$job.FactsSHA256;Current=[string]$ready.FactsSHA256;Name='authoritative facts'},
        [pscustomobject]@{Recorded=[string]$job.CalculationPlanSHA256;Current=[string]$ready.CalculationPlanSHA256;Name='calculation plan'}
    )){
        if($check.Recorded -ne $check.Current){throw ('Kestrel '+$check.Name+' changed after release; no generation dispatched.')}
    }
    $runnerPath=Join-Path $script:ECWorkspace 'Launcher\Modules\PipelineRunner\run.ps1'
    if(-not(Test-Path -LiteralPath $runnerPath -PathType Leaf)){throw 'PipelineRunner module is missing.'}
    $ceiling=$null
    if(Test-Path -LiteralPath $script:ECCeilingPath -PathType Leaf){
        $ceiling=Start-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace -MaximumPerformancePercent ([int]$script:ECManifest.ExecutionPolicy.ProcessorMaximumPerformanceCeilingPercent)
    }
    $job.Status='Running';$job.Attempts=[int]$job.Attempts+1;$job.StartedAt=(Get-Date).ToString('o');Save-ECCampaignState -State $state
    try{
        $returned=@(& $runnerPath -WorkspaceRoot $script:ECWorkspace -ModuleRoot (Split-Path -Parent $runnerPath) -RunPipelineId ([string]$ready.Definition.Id) -RunBenchmarkCampaignId ([string]$script:ECManifest.KestrelDirectComparator.CampaignId) -RunBenchmarkConditionRole 'DirectGemma' -RunBenchmarkCampaignJobId ([string]$job.JobId) -RunBenchmarkReplicationIndex 1 -RunNonInteractiveBenchmark)
        $summary=@($returned|Where-Object {$null -ne $_ -and $null -ne $_.PSObject.Properties['RunJsonPath']}|Select-Object -Last 1)
        if($summary.Count -ne 1 -or -not(Test-Path -LiteralPath ([string]$summary[0].RunJsonPath) -PathType Leaf)){throw 'PipelineRunner returned no durable run archive.'}
        $runPath=[string]$summary[0].RunJsonPath
        $record=Get-Content -LiteralPath $runPath -Raw -Encoding UTF8|ConvertFrom-Json
        $stage=@($record.Stages|Where-Object {$_.Id -eq [string]$ready.Definition.FinalOutputStageId})|Select-Object -First 1
        if($null -eq $stage){throw 'Run archive does not contain its final Gemma stage.'}
        $valid=(
            [string]$record.Status -eq 'Completed' -and
            [string]$record.FinalOutputStageId -eq [string]$ready.Definition.FinalOutputStageId -and
            [string]$record.OutputValidationStatus -eq 'PASS' -and
            [string]$stage.Status -eq 'Completed' -and
            [string]$stage.FinishReason -eq 'stop' -and
            [int]$stage.RequestedMaxTokens -eq 1500 -and
            [int]$stage.AppliedMaxTokens -eq 1500 -and
            [int]$stage.ContextLimitTokens -eq 4096 -and
            [int]$stage.SafetyMarginTokens -eq 256 -and
            [int]$stage.MinimumOutputTokens -eq 800
        )
        $job.RunId=[string]$record.RunId;$job.EvidencePath=$runPath;$job.CompletedAt=(Get-Date).ToString('o')
        $job.PromptTokens=$stage.PromptTokens;$job.AppliedMaxTokens=$stage.AppliedMaxTokens
        $job.FinishReason=[string]$stage.FinishReason;$job.OutputValidationStatus=[string]$record.OutputValidationStatus
        $job.GenerationCount=1;$job.GenerationMayHaveStarted=$true
        $job.Status=if($valid){'Completed'}else{'CompletedWithWarnings'}
        if(-not $valid){$job.LastError='Run archived but strict context/output/finish/validation checks did not all pass. No repeat is authorized.'}
        $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{
            Attempt=$job.Attempts;RunId=$job.RunId;EvidencePath=$job.EvidencePath;Status=$job.Status
            PromptTokens=$job.PromptTokens;RequestedMaxTokens=$stage.RequestedMaxTokens;AppliedMaxTokens=$job.AppliedMaxTokens
            ContextTokens=$stage.ContextLimitTokens;SafetyMarginTokens=$stage.SafetyMarginTokens
            MinimumOutputTokens=$stage.MinimumOutputTokens;FinishReason=$job.FinishReason
            OutputValidationStatus=$job.OutputValidationStatus;CompletedAt=$job.CompletedAt;Error=$job.LastError
        })
        Save-ECCampaignState -State $state
    }catch{
        $message=$_.Exception.Message;$job.LastError=$message;$job.CompletedAt=(Get-Date).ToString('o')
        if($message -match '(?i)Strict benchmark budget rejected before dispatch|AppliedContextMismatch|No generation request was sent|Context preflight refused stage'){
            $job.Status='HeldNoSafeContext';$job.GenerationMayHaveStarted=$false
        }else{
            $job.Status='HeldForRepair';$job.GenerationMayHaveStarted=$true
        }
        if($job.GenerationMayHaveStarted){$job.GenerationCount=1}
        $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;Status=$job.Status;Error=$message;CompletedAt=$job.CompletedAt;GenerationMayHaveStarted=$job.GenerationMayHaveStarted})
        Save-ECCampaignState -State $state
        throw
    }finally{
        if($null -ne $ceiling){
            $restore=Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace
            Write-Host ('Direct Gemma temporary processor ceiling restore: '+$restore.Status+' | '+$restore.Message) -ForegroundColor Green
        }
    }
}

function Invoke-ECQwenPilot36 {Invoke-ECQwenPhase -Phase 'QWEN_PILOT_Q36'}
function Invoke-ECQwenPilot4 {Invoke-ECQwenPhase -Phase 'QWEN_PILOT_Q4'}
function Invoke-ECQwenFull36 {Invoke-ECQwenPhase -Phase 'QWEN_FULL_Q36'}
function Invoke-ECQwenFull4 {Invoke-ECQwenPhase -Phase 'QWEN_FULL_Q4'}

function Get-ECQwenSceneContextPlan {
    param($Runtime,$Scene)
    $countResult=Get-ECQwenTokenCount -Runtime $Runtime -Scene $Scene
    $plan=New-ECQwenSceneContextPlan -ModelId ([string]$Runtime.ModelId) -SceneId ([string]$Scene.BenchmarkId) -PromptTokens ([int]$countResult.Tokens) -MaxTokens ([int]$Scene.MaxTokens) -TemplateReserveTokens ([int]$script:ECManifest.ContextPlanner.PromptTemplateReserveTokens) -SafetyMarginTokens ([int]$script:ECManifest.ContextPlanner.SafetyMarginTokens) -SupportedContextTiers @($Runtime.SupportedContextTiers)
    $plan|Add-Member -NotePropertyName PreflightCountRoute -NotePropertyValue ([string]$countResult.Route)
    $plan|Add-Member -NotePropertyName PreflightRequest -NotePropertyValue $countResult.Request
    $plan|Add-Member -NotePropertyName PreflightRequestJSON -NotePropertyValue $countResult.RequestJSON
    $plan|Add-Member -NotePropertyName PreflightResponse -NotePropertyValue $countResult.Response
    $plan|Add-Member -NotePropertyName PreflightMeasuredAt -NotePropertyValue $countResult.CountedAt
    if([string]$Runtime.Kind -eq 'Qwen36'){
        $promptFingerprint=[string]$countResult.PromptInputFingerprintSHA256
        $renderContract=Get-ECQwenRenderContractFingerprint -TemplateIdentitySHA256 ([string]$Runtime.TemplateIdentitySHA256) -PromptInputFingerprintSHA256 $promptFingerprint
        $plan|Add-Member -NotePropertyName PromptInputFingerprintSHA256 -NotePropertyValue $promptFingerprint
        $plan|Add-Member -NotePropertyName TemplateIdentitySHA256 -NotePropertyValue ([string]$Runtime.TemplateIdentitySHA256)
        $plan|Add-Member -NotePropertyName RenderContractSHA256 -NotePropertyValue $renderContract
        $plan|Add-Member -NotePropertyName TemplateDeterminismStatus -NotePropertyValue ([string]$Runtime.TemplateDeterminismStatus)
        $plan|Add-Member -NotePropertyName RenderedPromptSHA256 -NotePropertyValue $null
        $plan|Add-Member -NotePropertyName RenderedPromptHashAvailable -NotePropertyValue $false
        $plan|Add-Member -NotePropertyName TemplateReserveInterpretation -NotePropertyValue 'Additional fixed campaign headroom after the runtime-reported rendered-prompt count.'
    }
    return $plan
}
function Invoke-ECQwenJob {
    param($Runtime,$Job,$SceneInfo)
    $scene=$SceneInfo.Scene
    $plan=Get-ECQwenSceneContextPlan -Runtime $Runtime -Scene $scene
    if([int]$plan.ContextTokens -ne [int]$Runtime.Context){
        $Runtime=Set-ECQwenRuntimeContext -Runtime $Runtime -ContextTokens ([int]$plan.ContextTokens)
        $plan=Get-ECQwenSceneContextPlan -Runtime $Runtime -Scene $scene
        if([int]$plan.ContextTokens -ne [int]$Runtime.Context){throw 'SharedRuntimeIdentityFailure: applied Qwen context differs from the post-restart per-scene plan.'}
    }else{
        $Runtime=Confirm-ECQwenRuntimeIdentityContext -Runtime $Runtime -ExpectedContextTokens ([int]$plan.ContextTokens)
    }
    $tokenCount=[int]$plan.TokenizerPromptTokens
    $reserve=[int]$plan.TemplateReserveTokens
    $safety=[int]$plan.SafetyMarginTokens
    $serializedPresetParameters=$Job.Parameters
    $requestBuild=$null
    if([string]$Runtime.Kind -eq 'Qwen36'){
        if([string]$plan.PreflightCountRoute -cne '/v1/messages/count_tokens'){
            throw 'ScenePreflightFailure: Qwen3.6 request is missing the exact RustingStrata messages count-token preflight.'
        }
        $requestBuild=New-ECQwenCompletionRequest -ApiModelId ([string]$Runtime.ApiModelId) -Scene $scene -PresetParameters $Job.Parameters
        $countBuild=[pscustomobject]@{Body=$plan.PreflightRequest}
        $messageParity=Test-ECQwenMessageParity -CountRequest $countBuild -CompletionRequest $requestBuild
        if(-not $messageParity.Passed){throw ('ScenePreflightFailure: count/generation normalized message contract mismatch: '+(@($messageParity.Errors)-join '; '))}
        $body=$requestBuild.Body
        $serializedPresetParameters=$requestBuild.SerializedParameters
        $requestJson=$requestBuild.RequestJson
    }else{
        $body=[ordered]@{
            model=[string]$Runtime.ApiModelId
            messages=@(@{role='system';content=[string]$scene.SystemPrompt},@{role='user';content=[string]$scene.UserPrompt})
            max_tokens=[int]$scene.MaxTokens
            stream=$false
        }
        foreach($p in $Job.Parameters.PSObject.Properties){$body[$p.Name]=$p.Value}
        $requestJson=ConvertTo-ECJson -Object $body
    }
    $start=Get-Date
    $response=Invoke-RestMethod -Uri ($Runtime.Api+'/v1/chat/completions') -Method Post -ContentType 'application/json' -Body $requestJson -TimeoutSec 3600
    $choice=@(Get-ECProperty -Object $response -Name 'choices' -Default @())|Select-Object -First 1
    if($null -eq $choice){throw 'Qwen completion returned no choice.'}
    $message=Get-ECProperty -Object $choice -Name 'message' -Default $null
    $visible=[string](Get-ECProperty -Object $message -Name 'content' -Default '')
    $trace=[string](Get-ECProperty -Object $message -Name 'reasoning_content' -Default '')
    $finish=[string](Get-ECProperty -Object $choice -Name 'finish_reason' -Default '')
    $usage=Get-ECProperty -Object $response -Name 'usage' -Default $null
    $actualPrompt=Get-ECProperty -Object $usage -Name 'prompt_tokens' -Default $null
    $completion=Get-ECProperty -Object $usage -Name 'completion_tokens' -Default $null
    $actualFit=$false
    $promptCountParityPassed=$false
    if([string]$Runtime.Kind -eq 'Qwen36'){
        if($null -ne $actualPrompt){
            $promptCountParityPassed=([int]$actualPrompt -eq $tokenCount)
            $actualFit=($promptCountParityPassed -and ([int]$actualPrompt+$reserve+[int]$scene.MaxTokens+$safety -le [int]$Runtime.Context))
        }
    }elseif($null -ne $actualPrompt){
        $actualFit=([int]$actualPrompt+[int]$scene.MaxTokens+$safety -le [int]$Runtime.Context)
    }
    $warnings=New-Object System.Collections.ArrayList
    if($finish -ne 'stop'){[void]$warnings.Add(('finish_reason is not stop: '+$finish))}
    if($null -eq $actualPrompt){[void]$warnings.Add('usage.prompt_tokens absent; preflight parity is unconfirmed.')}
    elseif([string]$Runtime.Kind -eq 'Qwen36' -and -not $promptCountParityPassed){[void]$warnings.Add(('PromptCountParityFailure: preflight input_tokens='+$tokenCount+'; generation usage.prompt_tokens='+[int]$actualPrompt))}
    elseif(-not $actualFit){[void]$warnings.Add('Actual rendered prompt plus unchanged output and configured reserves exceeds qualified context.')}
    if([string]::IsNullOrWhiteSpace($visible)){[void]$warnings.Add('Visible assistant content is empty.')}
    $status='Completed';if($warnings.Count -gt 0){$status='CompletedWithWarnings'}
    $generationSeconds=((Get-Date)-$start).TotalSeconds
    $pacingDecision=Get-LocalAIThermalPacingDecision -GenerationSeconds $generationSeconds -PromptTokens $(if($null -ne $actualPrompt){[int]$actualPrompt}else{[int]$tokenCount}) -CompletionTokens $(if($null -ne $completion){[int]$completion}else{0}) -ConsecutiveHeavyRuns $script:ECConsecutiveHeavyRuns -TelemetryStatus 'Unavailable_TimerFallback'
    if($pacingDecision.WorkloadClass -in @('Heavy','VeryHeavy')){$script:ECConsecutiveHeavyRuns++}else{$script:ECConsecutiveHeavyRuns=0}
    $pacingWait=Wait-LocalAIThermalPacing -Decision $pacingDecision -Label ($Job.ModelId+'/'+$Job.SceneId)
    $runId=(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
    $promptHash=Get-ECHashText -Text (([string]$scene.SystemPrompt)+[Environment]::NewLine+[string]$scene.UserPrompt)
    $requestSha=Get-ECHashText -Text $requestJson
    $preflightRoute=[string](Get-ECProperty -Object $plan -Name 'PreflightCountRoute' -Default '')
    $preflightRequest=Get-ECProperty -Object $plan -Name 'PreflightRequest' -Default $null
    $preflightRequestJson=[string](Get-ECProperty -Object $plan -Name 'PreflightRequestJSON' -Default '')
    $preflightResponse=Get-ECProperty -Object $plan -Name 'PreflightResponse' -Default $null
    $preflightMeasuredAt=[string](Get-ECProperty -Object $plan -Name 'PreflightMeasuredAt' -Default '')
    $templateIdentity=[string](Get-ECProperty -Object $plan -Name 'TemplateIdentitySHA256' -Default '')
    $runtimeBuildInfo=Get-ECProperty -Object $Runtime -Name 'RuntimeBuildInfo' -Default $null
    $runtimeBuildInfoSha=[string](Get-ECProperty -Object $Runtime -Name 'RuntimeBuildInfoSHA256' -Default '')
    $runtimeArguments=@(Get-ECProperty -Object $Runtime -Name 'RuntimeArguments' -Default @())
    $runtimeEnvironment=Get-ECProperty -Object $Runtime -Name 'RuntimeEnvironment' -Default $null
    $rendererMode=[string](Get-ECProperty -Object $Runtime -Name 'RendererMode' -Default '')
    $jinjaEnabled=Get-ECProperty -Object $Runtime -Name 'JinjaEnabled' -Default $null
    $chatTemplateOverride=[string](Get-ECProperty -Object $Runtime -Name 'ChatTemplateOverride' -Default '')
    $templateDeterminism=[string](Get-ECProperty -Object $plan -Name 'TemplateDeterminismStatus' -Default 'NotApplicable')
    $promptFingerprint=[string](Get-ECProperty -Object $plan -Name 'PromptInputFingerprintSHA256' -Default '')
    $renderContract=[string](Get-ECProperty -Object $plan -Name 'RenderContractSHA256' -Default '')
    $record=[pscustomobject]@{
        SchemaVersion=1;RunId=$runId;CampaignId=$script:ECManifest.CampaignId;ManifestSHA256=$script:ECManifestHash;Phase=$Job.Phase;LaneId=$Job.LaneId;LaneType=$Job.LaneType
        ModelId=$Job.ModelId;ModelSHA256=$Runtime.ModelSHA256;RuntimeId=$Runtime.RuntimeId;RuntimeSHA256=$Runtime.RuntimeSHA256;ApiModelId=$Runtime.ApiModelId
        SceneId=$Job.SceneId;ScenePath=$SceneInfo.Path;SceneSHA256=$SceneInfo.SHA256;PromptSHA256=$promptHash;SourcePromptSHA256=$promptHash
        PresetId=$Job.PresetId;PresetParameters=$Job.Parameters;RequestedPresetParameters=$Job.Parameters;SerializedRequestParameters=$serializedPresetParameters
        PresetApplicationStatus=$(if([string]$Runtime.Kind -eq 'Qwen36'){'DOCUMENTED_API_FIELDS_SERIALIZED'}else{'Request fields serialized; runtime effect not independently confirmed'})
        PresetRuntimeEffectStatus=$(if([string]$Runtime.Kind -eq 'Qwen36'){'NOT_ECHOED_BY_RUNTIME'}else{'NOT_INDEPENDENTLY_CONFIRMED'})
        Repetition=$Job.Repetition;ContextTokens=$Runtime.Context;ContextPlan=$plan
        TokenizerContentTokens=$tokenCount;PreflightInputTokens=$tokenCount;PreflightCountRoute=$preflightRoute;PreflightRequest=$preflightRequest;PreflightRequestJSON=$preflightRequestJson;PreflightResponse=$preflightResponse;PreflightMeasuredAt=$preflightMeasuredAt
        TemplateReserveTokens=$reserve;SafetyMarginTokens=$safety;RequiredContextTokens=$plan.RequiredTokens
        QualifiedContextTiers=@($plan.SupportedContextTiers);ApiContextTokens=$Runtime.ApiContextTokens;ApiIdentityVerifiedAt=$Runtime.ApiIdentityVerifiedAt
        ActualPromptTokens=$actualPrompt;PromptCountParityPassed=[bool]$promptCountParityPassed;RequestedMaxTokens=$scene.MaxTokens;CompletionTokens=$completion;ContextFitConfirmed=[bool]$actualFit
        Request=$body;RequestJSON=$requestJson;RequestSHA256=$requestSha;RequestContractSHA256=$requestSha;Response=$response
        TemplateIdentitySHA256=$templateIdentity
        RuntimeBuildInfo=$runtimeBuildInfo;RuntimeBuildInfoSHA256=$runtimeBuildInfoSha
        RuntimeArguments=$runtimeArguments;RuntimeEnvironment=$runtimeEnvironment
        RendererMode=$rendererMode;JinjaEnabled=$jinjaEnabled;ChatTemplateOverride=$chatTemplateOverride
        TemplateDeterminismStatus=$templateDeterminism
        PromptInputFingerprintSHA256=$promptFingerprint;RenderContractSHA256=$renderContract
        RenderedPromptSHA256=$null;RenderedPromptHashAvailable=$false
        VisibleOutput=$visible;ReasoningContent=$trace;ReasoningSource=$(if($trace){'API message reasoning_content field'}else{'NotPresent'})
        FinishReason=$finish;Status=$status;Warnings=@($warnings.ToArray());StartedAt=$start.ToString('o');CompletedAt=(Get-Date).ToString('o')
        DurationSeconds=[math]::Round($generationSeconds,2);ThermalPacing=$pacingDecision;PacingWait=$pacingWait;RunnerSHA256=$script:ECRunnerHash;HumanReview='Pending';CreatedAt=(Get-Date).ToString('o')
    }
    return (Save-ECRunRecord -Record $record)
}
function Invoke-ECQwenPhase {
    param([string]$Phase)
    $state=Get-ECState
    $queued=@($state.Jobs|Where-Object {$_.Phase -eq $Phase -and $_.Status -eq 'Queued'}|Sort-Object SceneId,PresetId,Repetition)
    if($Phase -eq 'QWEN_PILOT_Q36' -and $queued.Count -gt 0){
        $pilotModel=Get-ECQwenDefinition -ModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL'
        $queued=@(Get-ECQwenOrderedPilotJobs -Jobs $queued -Model $pilotModel -PilotDefinition $script:ECManifest.QwenPilot)
    }
    if($queued.Count -eq 0){Write-Host ('No queued Qwen jobs in '+$Phase+'.') -ForegroundColor Yellow;return}
    $models=@($queued|Select-Object -ExpandProperty ModelId -Unique)
    foreach($modelId in $models){
        $modelJobs=@($queued|Where-Object {$_.ModelId -eq $modelId})
        try{$runtime=Get-ECQwenRuntimeInfo -ModelId $modelId}catch{
            $failure=$_.Exception.Message
            $live=Get-ECState
            foreach($original in $modelJobs){
                $job=@($live.Jobs|Where-Object {$_.JobId -eq $original.JobId})|Select-Object -First 1
                if($null -ne $job -and $job.Status -eq 'Queued'){
                    $job.Status='HeldForRepair';$job.LastError=$failure
                    $job.HoldReason='Shared Qwen model/runtime gate failure before generation; this model lane is held.'
                    $job.CompletedAt=(Get-Date).ToString('o')
                    $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;Status='HeldForRepair';FailureScope='SharedRuntime';Error=$failure;CompletedAt=$job.CompletedAt;GenerationDispatched=$false})
                }
            }
            Save-ECCampaignState -State $live
            Write-Host ('Held all queued jobs for '+$modelId+'; Qwen runtime definition/gate failed before generation: '+$failure) -ForegroundColor Red
            continue
        }
        $ceiling=Start-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace -MaximumPerformancePercent ([int]$script:ECManifest.ExecutionPolicy.ProcessorMaximumPerformanceCeilingPercent)
        $previousRunId=''
        if(Test-Path -LiteralPath $runtime.StatePath -PathType Leaf){
            try{$previousRunId=[string](Get-Content -LiteralPath $runtime.StatePath -Raw -Encoding UTF8|ConvertFrom-Json).RunId}catch{}
        }
        try{
            try{
                Assert-ECNoKoboldRuntime
                $runtime=Start-ECQwenRuntime -Runtime $runtime -ContextTokens ([int]$runtime.Context)
            }catch{
                $startupFailure=$_.Exception.Message
                $live=Get-ECState
                foreach($original in $modelJobs){
                    $job=@($live.Jobs|Where-Object {$_.JobId -eq $original.JobId})|Select-Object -First 1
                    if($null -ne $job -and $job.Status -eq 'Queued'){
                        $job.Status='HeldForRepair';$job.LastError=$startupFailure
                        $job.HoldReason='Shared Qwen runtime startup/API identity/context verification failed; all jobs for this model are held.'
                        $job.CompletedAt=(Get-Date).ToString('o')
                        $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;Status='HeldForRepair';FailureScope='SharedRuntime';Error=$startupFailure;CompletedAt=$job.CompletedAt;GenerationDispatched=$false})
                    }
                }
                Save-ECCampaignState -State $live
                Write-Host ('Held all queued jobs for '+$modelId+' after runtime startup verification failed: '+$startupFailure) -ForegroundColor Red
                continue
            }
            foreach($original in $modelJobs){
                $live=Get-ECState
                $job=@($live.Jobs|Where-Object {$_.JobId -eq $original.JobId})|Select-Object -First 1
                if($null -eq $job -or $job.Status -ne 'Queued'){continue}
                $job.Status='Running';$job.Attempts=[int]$job.Attempts+1;$job.StartedAt=(Get-Date).ToString('o');Save-ECCampaignState -State $live
                try{
                    $sceneInfo=Get-ECScene -SceneId ([string]$job.SceneId)
                    $record=Invoke-ECQwenJob -Runtime $runtime -Job $job -SceneInfo $sceneInfo
                    $job.RunId=$record.RunId;$job.EvidencePath=$record.EvidencePath;$job.CompletedAt=$record.CompletedAt
                    if($record.Status -eq 'Completed'){$job.Status='Completed'}else{$job.Status='CompletedWithWarnings';$job.LastError=($record.Warnings -join '; ')}
                    $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;RunId=$job.RunId;Status=$job.Status;EvidencePath=$job.EvidencePath;CompletedAt=$job.CompletedAt;Error=$job.LastError})
                    Save-ECCampaignState -State $live
                    if($job.Status -eq 'CompletedWithWarnings'){
                        $warningScope='Scene'
                        if([string]$runtime.Kind -eq 'Qwen36' -and [bool]$record.PromptCountParityPassed){$warningScope='Job'}
                        $targets=Get-ECQwenHoldTargets -Jobs $live.Jobs -ModelId $modelId -SceneId ([string]$job.SceneId) -FailureScope $warningScope
                        foreach($sibling in $targets){$sibling.Status='HeldForRepair';$sibling.HoldReason=$(if($warningScope -eq 'Scene'){'Same-scene rendered-prompt preflight/parity failure; all four conditions for this scene are held.'}else{'This individual request completed with warnings; independent scene and preset lanes remain eligible.'})}
                        if($targets.Count -gt 0){Save-ECCampaignState -State $live}
                    }
                }catch{
                    $job.Status='HeldForRepair';$job.LastError=$_.Exception.Message;$job.CompletedAt=(Get-Date).ToString('o')
                    $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;Status='HeldForRepair';Error=$job.LastError;CompletedAt=$job.CompletedAt})
                    $failureScope='Scene'
                    if([string]$runtime.Kind -eq 'Qwen36'){$failureScope=Get-ECQwenFailureScope -Message $job.LastError}
                    $targets=Get-ECQwenHoldTargets -Jobs $live.Jobs -ModelId $modelId -SceneId ([string]$job.SceneId) -FailureScope $failureScope
                    foreach($dependent in $targets){
                        $dependent.Status='HeldForRepair'
                        if($failureScope -eq 'SharedRuntime'){$dependent.HoldReason='Shared Qwen runtime identity/context/ownership failure; all queued jobs for this model are held.'}
                        else{$dependent.HoldReason='Scene-local context/tokenizer/prompt/transport failure; unrelated scenes remain queued.'}
                    }
                    Save-ECCampaignState -State $live
                    Write-Host ('Held '+$job.LaneId+': '+$job.LastError) -ForegroundColor Red
                }
            }
        }finally{
            $newRunId=''
            $newPid=0
            if(Test-Path -LiteralPath $runtime.StatePath -PathType Leaf){
                try{$liveState=Get-Content -LiteralPath $runtime.StatePath -Raw -Encoding UTF8|ConvertFrom-Json;$newRunId=[string]$liveState.RunId;$newPid=[int]$liveState.ProcessId}catch{}
            }
            if($newPid -gt 0 -and $newRunId -ne $previousRunId){
                try{Stop-ECQwenRuntime -Runtime $runtime|Out-Null}catch{Write-Host ('CRITICAL: new Qwen run unload/stop cleanup not confirmed; owner state retained for recovery. '+$_.Exception.Message) -ForegroundColor Red}
            }
            try{$restore=Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace;Write-Host ('Processor ceiling restore: '+$restore.Status+' | '+$restore.Message) -ForegroundColor Green}
            catch{Write-Host ('CRITICAL: exact processor ceiling restore failed; recovery journal preserved: '+$_.Exception.Message) -ForegroundColor Red;throw}
        }
    }
}
function Release-ECQwenFullQueue {
    param([string]$ModelId,[string]$ReleaseUnit='')
    if($ModelId -like 'Qwen3.6*'){
        if([string]::IsNullOrWhiteSpace($ReleaseUnit)){
            $ReleaseUnit=Read-Host 'Release unit: BASELINE:BM-CHRON-001, BASELINE:BM-SYNTH-001, BASELINE:BM-WRITE-001, BASELINE:BM-SEMANTIC-001, PRESET-A, PRESET-B, or PRESET-C'
        }
        Release-ECQwen36PilotUnit -ReleaseUnit $ReleaseUnit
        return
    }
    $state=Get-ECState
    $model=Get-ECQwenDefinition -ModelId $ModelId
    $phase='QWEN_PILOT_Q4';if($ModelId -like 'Qwen3.6*'){$phase='QWEN_PILOT_Q36'}
    $pilot=@($state.Jobs|Where-Object {$_.Phase -eq $phase -and $_.Status -in @('Completed','CompletedWithWarnings')})
    if($pilot.Count -ne 7 -or @($pilot|Where-Object {$_.Status -ne 'Completed'}).Count -gt 0){throw 'All seven pilot jobs must complete without warnings before release.'}
    if(@($pilot|Where-Object {$_.ReviewStatus -ne 'APPROVE'}).Count -gt 0){throw 'Each of the seven pilot outputs must be individually reviewed and marked APPROVE in the review menu before full-queue release.'}
    $answer=Read-Host ('Review all seven pilot outputs for '+$ModelId+' and type APPROVE to create the 48-run matrix')
    if($answer -cne 'APPROVE'){Write-Host 'Full queue remains unreleased.' -ForegroundColor Yellow;return}
    if($null -eq $state.PilotReviews.PSObject.Properties[$ModelId]){$state.PilotReviews|Add-Member -NotePropertyName $ModelId -NotePropertyValue ([pscustomobject]@{Decision='APPROVE';ReviewedAt=(Get-Date).ToString('o');Reviewer='Local operator'})}
    else{$state.PilotReviews.$ModelId.Decision='APPROVE';$state.PilotReviews.$ModelId.ReviewedAt=(Get-Date).ToString('o')}
    $reuseCount=0
    foreach($scene in @($script:ECManifest.QwenScenes)){
        $pilotJob=@($pilot|Where-Object {$_.SceneId -eq $scene.BenchmarkId -and $_.LaneType -eq 'PilotBaseline'})|Select-Object -First 1
        $reuse=$null
        if($pilotJob -and (Test-Path -LiteralPath $pilotJob.EvidencePath -PathType Leaf)){
            $rec=Get-Content -LiteralPath $pilotJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
            $expectedRuntimeHash='';$expectedModelHash=''
            if($ModelId -like 'Qwen3.6*'){$gate=Get-Content -LiteralPath (Join-Path $script:ECWorkspace 'Launcher\State\Qwen36RustingStrata189Gate.json') -Raw -Encoding UTF8|ConvertFrom-Json;$expectedRuntimeHash=$gate.RuntimeSha256;$expectedModelHash=$gate.ModelSha256}
            else{$gate=Get-Content -LiteralPath (Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataGate.json') -Raw -Encoding UTF8|ConvertFrom-Json;$expectedRuntimeHash=$gate.Runtime.Sha256;$expectedModelHash=$gate.FirstShard.Sha256}
            $sceneNow=Get-ECScene -SceneId $scene.BenchmarkId
            $expectedPromptHash=Get-ECHashText -Text (([string]$sceneNow.Scene.SystemPrompt)+[Environment]::NewLine+[string]$sceneNow.Scene.UserPrompt)
            $expectedParameters=ConvertTo-ECJson -Object $model.BaselinePreset.Parameters
            $actualParameters=ConvertTo-ECJson -Object $rec.PresetParameters
            $exact=($rec.ModelId -eq $ModelId -and $rec.RuntimeSHA256 -eq $expectedRuntimeHash -and $rec.ModelSHA256 -eq $expectedModelHash -and $rec.SceneSHA256 -eq $sceneNow.SHA256 -and $rec.PromptSHA256 -eq $expectedPromptHash -and $rec.ContextTokens -eq 4096 -and $rec.RequestedMaxTokens -eq $scene.MaxTokens -and $rec.PresetId -eq $model.BaselinePreset.Id -and $actualParameters -eq $expectedParameters -and $rec.RunnerSHA256 -eq $script:ECRunnerHash -and $rec.FinishReason -eq 'stop' -and $rec.ContextFitConfirmed -eq $true -and -not [string]::IsNullOrWhiteSpace([string]$rec.ApiModelId) -and [string]$rec.Status -eq 'Completed')
            if($exact){$reuse=$rec}
        }
        $conditions=@([pscustomobject]@{Id=$model.BaselinePreset.Id;Parameters=$model.BaselinePreset.Parameters})+@($model.CompoundPresets)
        foreach($condition in $conditions){for($rep=1;$rep -le 3;$rep++){
            $job=New-ECJob -Phase $(if($ModelId -like 'Qwen3.6*'){'QWEN_FULL_Q36'}else{'QWEN_FULL_Q4'}) -ModelId $ModelId -SceneId $scene.BenchmarkId -PresetId $condition.Id -Parameters $condition.Parameters -Repetition $rep -LaneType 'FullMatrix'
            if($condition.Id -eq $model.BaselinePreset.Id -and $rep -eq 1 -and $null -ne $reuse){$job.Status='Completed';$job.RunId=$reuse.RunId;$job.EvidencePath=$reuse.EvidencePath;$job.ReuseFromPilotRunId=$reuse.RunId;$job.CompletedAt=(Get-Date).ToString('o');$job.HoldReason='Pilot baseline reused after exact model/runtime/scene/context/output/preset/runner checks.';$reuseCount++}
            $state.Jobs=@($state.Jobs)+@($job)
        }}
    }
    Save-ECCampaignState -State $state
    Write-Host ('Full Qwen matrix released. 48 cells; reused '+$reuseCount+' pilot baseline runs; additional generation count='+(48-$reuseCount)+'.') -ForegroundColor Green
}
function Invoke-ECLegacyCore {
    $state=Get-ECState
    $pending=@($state.Jobs|Where-Object {$_.Phase -eq 'LEGACY_CORE' -and $_.Status -eq 'Queued'})
    if($pending.Count -eq 0){Write-Host 'No queued legacy core jobs.' -ForegroundColor Yellow;return}
    Invoke-ECLegacyPhase -Phase 'LEGACY_CORE'
}
function Release-ECNemotronConditional {
    $state=Get-ECState
    $core=@($state.Jobs|Where-Object {$_.Phase -eq 'LEGACY_CORE' -and $_.ModelId -eq 'Nemotron-3-Nano-4B' -and $_.SceneId -eq 'BM-CHRON-001'})
    if($core.Count -ne 6 -or @($core|Where-Object {$_.Status -ne 'Completed' -or $_.ReviewStatus -ne 'APPROVE'}).Count -gt 0){throw 'All six Nemotron N1/N4 core outputs must complete and be individually reviewed APPROVE before conditional release.'}
    $n4=@($core|Where-Object {$_.PresetId -eq 'NEMO-N4-SPECB'})
    $n1=@($core|Where-Object {$_.PresetId -eq 'NEMO-N1-BASE'})
    if($n4.Count -ne 3 -or $n1.Count -ne 3){throw 'Expected three official N1 baseline and three N4 candidate core results.'}
    $jobs=@($state.Jobs|Where-Object {$_.Phase -eq 'NEMOTRON_CONDITIONAL' -and $_.Status -eq 'HeldForReview'})
    if($jobs.Count -ne 6){throw 'Conditional Nemotron batch not found or already released.'}
    $rationale=Read-Host 'Record why N4 is repeatably better than official N1 without a hard provenance/constraint failure'
    if([string]::IsNullOrWhiteSpace($rationale)){throw 'A human comparison rationale is required; conditional lane remains held.'}
    $answer=Read-Host 'Type RELEASE-NEMOTRON-CONDITIONAL to release six one-factor follow-ups'
    if($answer -cne 'RELEASE-NEMOTRON-CONDITIONAL'){return}
    foreach($job in $jobs){$job.Status='Queued';$job.HoldReason='Human-reviewed repeatable N4 advantage; rationale='+$rationale}
    if($null -eq $state.PSObject.Properties['ConditionalReleaseNotes']){$state|Add-Member -NotePropertyName ConditionalReleaseNotes -NotePropertyValue ([pscustomobject]@{})}
    $state.ConditionalReleaseNotes|Add-Member -NotePropertyName Nemotron -NotePropertyValue ([pscustomobject]@{Rationale=$rationale;ReleasedAt=(Get-Date).ToString('o');CoreRunIds=@($core|ForEach-Object {$_.RunId})}) -Force
    Save-ECCampaignState -State $state
}
function Release-ECWinnerCrossValidation {
    param([ValidateSet('Gemma-4-26B-A4B','Phi-4-mini-instruct')][string]$ModelId,[string]$WinnerPresetId)
    $model=Get-ECModelDefinition -ModelId $ModelId
    $allowed=@($model.PrimaryConditions|ForEach-Object {$_.Id})
    if($allowed -notcontains $WinnerPresetId){throw 'Selected winner is not one of the tested primary conditions.'}
    $stateBefore=Get-ECState
    $primary=@($stateBefore.Jobs|Where-Object {$_.ModelId -eq $ModelId -and $_.SceneId -eq $model.PrimaryScene})
    if($primary.Count -eq 0 -or @($primary|Where-Object {$_.Status -ne 'Completed' -or $_.ReviewStatus -ne 'APPROVE'}).Count -gt 0){throw 'Every primary-ladder output must complete and be individually reviewed APPROVE before selecting the winner.'}
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.ModelId -eq $ModelId -and $_.LaneType -eq 'WinnerCrossValidation' -and $_.Status -eq 'HeldForReview'})
    if($jobs.Count -ne 3){throw 'Expected exactly three held winner cross-validation requests.'}
    $winner=@($model.PrimaryConditions|Where-Object {$_.Id -eq $WinnerPresetId})|Select-Object -First 1
    foreach($job in $jobs){$job.PresetId=$WinnerPresetId;$job.Parameters=$winner.Parameters;$job.JobId=$job.Phase+'|'+$job.ModelId+'|'+$job.SceneId+'|'+$WinnerPresetId+'|R'+$job.Repetition;$job.Status='Queued';$job.HoldReason='Released after human winner selection: '+$WinnerPresetId}
    $state.WinnerSelections|Add-Member -NotePropertyName $ModelId -NotePropertyValue ([pscustomobject]@{WinnerPresetId=$WinnerPresetId;SelectedAt=(Get-Date).ToString('o')}) -Force
    Save-ECCampaignState -State $state
}
function Set-ECJobReview {
    param([string]$RunId,[ValidateSet('APPROVE','HOLD','REJECT')][string]$Decision,[string]$Comment='')
    $state=Get-ECState
    $job=@($state.Jobs|Where-Object {$_.RunId -eq $RunId})|Select-Object -First 1
    if($null -eq $job -or -not(Test-Path -LiteralPath $job.EvidencePath -PathType Leaf)){throw 'RunId/evidence file not found in campaign index.'}
    if([string]$job.Phase -eq 'BM_DISTILL_PACKET' -and $Decision -eq 'APPROVE'){
        $packet=Get-Content -LiteralPath $job.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
        if([string]$job.Status -ne 'Completed' -or $null -eq $packet.ComponentPacketValidation -or $packet.ComponentPacketValidation.Passed -ne $true){throw 'Packet approval requires completed generation and deterministic PASS.'}
        if([string]::IsNullOrWhiteSpace($Comment)){throw 'Human semantic-review comment is required for BM-DISTILL packet approval.'}
    }
    $reviewedAt=Get-Date
    $review=[pscustomobject]@{RunId=$RunId;Decision=$Decision;Comment=$Comment;ReviewedAt=$reviewedAt.ToString('o');Reviewer='Local operator'}
    $reviewPath=Join-Path $script:ECReviewRoot ($RunId+'.review.'+$reviewedAt.ToString('yyyyMMdd_HHmmss_fff')+'.json')
    Write-ECJson -Object $review -Path $reviewPath -NoOverwrite
    if($null -eq $job.PSObject.Properties['ReviewHistory']){$job|Add-Member -NotePropertyName ReviewHistory -NotePropertyValue @()}
    $job.ReviewHistory=@($job.ReviewHistory)+@($review)
    $job.ReviewStatus=$Decision;$job.ReviewPath=$reviewPath
    Save-ECCampaignState -State $state
}
function Resume-ECInterruptedJobs {
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.Status -eq 'Interrupted'})
    if($jobs.Count -eq 0){Write-Host 'No interrupted campaign jobs.' -ForegroundColor Yellow;return}
    $answer=Read-Host ('After checking the previous attempt/evidence, type RESUME to requeue '+$jobs.Count+' interrupted jobs')
    if($answer -cne 'RESUME'){return}
    foreach($job in $jobs){$job.Status='Queued';$job.HoldReason='Explicit RESUME after process interruption; previous attempt remains in AttemptHistory.'}
    Save-ECCampaignState -State $state
}
function Resume-ECHeldLane {
    param([string]$ModelId,[string]$SceneId)
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.ModelId -eq $ModelId -and $_.SceneId -eq $SceneId -and $_.Status -eq 'HeldForRepair'})
    if($jobs.Count -eq 0){Write-Host 'No held jobs found for that model/scene.' -ForegroundColor Yellow;return}
    $answer=Read-Host ('After repairing the cause and reviewing prior evidence, type RESUME to release '+$jobs.Count+' held jobs')
    if($answer -cne 'RESUME'){return}
    foreach($job in $jobs){$job.Status='Queued';$job.HoldReason='Manually resumed after repair; prior attempts remain in AttemptHistory.'}
    Save-ECCampaignState -State $state
}
function Invoke-ECQwen4TechnicalQualification {
    Assert-ECNoKoboldRuntime
    $ceiling=Start-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace -MaximumPerformancePercent ([int]$script:ECManifest.ExecutionPolicy.ProcessorMaximumPerformanceCeilingPercent)
    try{
        $model=Get-ECQwenDefinition -ModelId 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS'
        $life=Join-Path $script:ECQwenModuleRoot 'Qwen4RustingStrataLifecycle.ps1'
        if(-not(Test-Path -LiteralPath $life -PathType Leaf)){throw 'Qwen4 lifecycle adapter is missing.'}
        . $life
        $gatePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataGate.json'
        $statePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataServer.json'
        $null=Invoke-Qwen4TechnicalQualification -WorkspaceRoot $script:ECWorkspace -ModelDefinition $model -GatePath $gatePath -StatePath $statePath -RunRoot $script:ECRunRoot
        $state=Get-ECState
        foreach($job in @($state.Jobs|Where-Object {$_.Phase -eq 'QWEN_PILOT_Q4' -and $_.Status -eq 'HeldForRepair'})){$job.Status='Queued';$job.HoldReason='Technical Qwen4 exact-input/runtime/API/unload/stop qualification passed.'}
        Save-ECCampaignState -State $state
        Write-Host 'Qwen4 cleared for its seven-request semantic pilot only.' -ForegroundColor Green
    }finally{
        $restore=Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace
        Write-Host ('Qwen4 technical qualification processor ceiling restore: '+$restore.Status+' | '+$restore.Message) -ForegroundColor Green
    }
}
function Show-ECCampaignStatus {
    $state=Get-ECState
    Write-Host ''
    Write-Host 'INTEGRATED EXECUTION CAMPAIGN v0.5' -ForegroundColor Cyan
    Write-Host ('Manifest SHA-256: '+$script:ECManifestHash) -ForegroundColor DarkGray
    foreach($group in @($state.Jobs|Group-Object Phase)){
        $counts=@($group.Group|Group-Object Status|ForEach-Object {$_.Name+'='+$_.Count}) -join ', '
        Write-Host ($group.Name+': '+$counts)
    }
    Write-Host 'Qwen pilot reviews:'
    foreach($model in @($script:ECManifest.QwenModels)){
        $decision=Get-ECProperty -Object $state.PilotReviews -Name ([string]$model.ModelId) -Default $null
        $text='PENDING';if($null -ne $decision){$text=[string]$decision.Decision}
        Write-Host ('  '+$model.ModelId+': '+$text)
    }
    Write-Host ''
}
function Export-ECReviewPacket {
    $state=Get-ECState
    $records=@()
    foreach($job in @($state.Jobs|Where-Object {$_.EvidencePath -and (Test-Path -LiteralPath $_.EvidencePath -PathType Leaf)})){
        $run=Get-Content -LiteralPath $job.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
        $records+=@([pscustomobject]@{JobId=$job.JobId;RunId=$job.RunId;Phase=$job.Phase;ModelId=$job.ModelId;SceneId=$job.SceneId;PresetId=$job.PresetId;Repetition=$job.Repetition;Status=$job.Status;EvidencePath=$job.EvidencePath;VisibleOutput=$run.VisibleOutput;ReasoningContent=$run.ReasoningContent;Warnings=$run.Warnings})
    }
    $packet=[pscustomobject]@{CampaignId=$state.CampaignId;CreatedAt=(Get-Date).ToString('o');ManifestSHA256=$script:ECManifestHash;RunnerSHA256=$script:ECRunnerHash;PilotReviews=$state.PilotReviews;WinnerSelections=$state.WinnerSelections;ComponentReviews=(Get-ECProperty -Object $state -Name 'ComponentReviews' -Default $null);Runs=$records}
    $path=Join-Path $script:ECReviewRoot ('CampaignReview_'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.json')
    Write-ECJson -Object $packet -Path $path -NoOverwrite
    Write-Host ('Review packet created: '+$path) -ForegroundColor Green
    Start-Process -FilePath 'explorer.exe' -ArgumentList ('"'+$script:ECReviewRoot+'"')|Out-Null
}
function Get-ECRouteFixtureResult {
    param([ValidateSet('A','B')][string]$Scenario)
    $safety=512;$auditWindow=12288;$auditMaxOutput=768
    if($Scenario -eq 'A'){
        $inputTokens=11300;$requestedOutputTokens=640;$required=$inputTokens+$requestedOutputTokens+$safety
        $distillInput=11300;$distillMaxOutput=3072;$distillWindow=16384;$distillRequired=$distillInput+$distillMaxOutput+$safety
        $passed=($required -gt $auditWindow) -and ($distillRequired -le $distillWindow) -and ($requestedOutputTokens -le $auditMaxOutput)
        return [pscustomobject]@{Scenario='A';InputTokens=$inputTokens;RequestedOutputTokens=$requestedOutputTokens;SafetyMarginTokens=$safety;AuditContextWindow=$auditWindow;AuditRequiredTokens=$required;DirectAuditFits=$false;DistillerInputTokens=$distillInput;DistillerMaxOutputTokens=$distillMaxOutput;DistillerContextWindow=$distillWindow;DistillerRequiredTokens=$distillRequired;DistillerFits=($distillRequired -le $distillWindow);Route=@('DISTILL-4B','AUDIT-26B');Qualification='SyntheticOnly';Passed=[bool]$passed;Note='The distilled packet must be recounted before AUDIT-26B; no token count is assumed for its output.'}
    }
    $inputTokens=5500;$requestedOutputTokens=640;$required=$inputTokens+$requestedOutputTokens+$safety;$fits=$required -le $auditWindow
    return [pscustomobject]@{Scenario='B';InputTokens=$inputTokens;RequestedOutputTokens=$requestedOutputTokens;SafetyMarginTokens=$safety;AuditContextWindow=$auditWindow;AuditRequiredTokens=$required;DirectAuditFits=[bool]$fits;Route=@('AUDIT-26B');Qualification='SyntheticOnly';Passed=[bool]$fits;Note='Direct qualified auditor route; no distiller or writer is added.'}
}
function Invoke-ECRouteFixturePhase {
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.Phase -eq 'BM_ROUTE_FIXTURE' -and $_.Status -eq 'Queued'})
    if($jobs.Count -eq 0){Write-Host 'No queued BM-ROUTE-001 synthetic fixtures.' -ForegroundColor Yellow;return}
    $sceneInfo=Get-ECScene -SceneId 'BM-ROUTE-001'
    foreach($original in $jobs){
        $live=Get-ECState;$job=@($live.Jobs|Where-Object {$_.JobId -eq $original.JobId})|Select-Object -First 1
        if($null -eq $job -or $job.Status -ne 'Queued'){continue}
        $job.Status='Running';$job.Attempts=[int]$job.Attempts+1;$job.StartedAt=(Get-Date).ToString('o');Save-ECCampaignState -State $live
        try{
            $route=Get-ECRouteFixtureResult -Scenario ([string]$job.Parameters.Scenario)
            $runId=(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
            $record=[pscustomobject]@{SchemaVersion=1;RunId=$runId;CampaignId=$script:ECManifest.CampaignId;Phase=$job.Phase;ComponentId=$job.ComponentId;ExecutionKind='DeterministicFixture';GenerativeCalls=0;LaneId=$job.LaneId;LaneType=$job.LaneType;ModelId='DeterministicController';RuntimeId='None';SceneId=$job.SceneId;ScenePath=$sceneInfo.Path;SceneSHA256=$sceneInfo.SHA256;PresetId=$job.PresetId;Scenario=[string]$job.Parameters.Scenario;RouteEvidence=$route;SourceVersion=[string]$sceneInfo.Scene.SourceVersion;Status=$(if($route.Passed){'Completed'}else{'CompletedWithWarnings'});SyntheticOnly=$true;RoleQualificationChanged=$false;SemanticStatus='PENDING_HUMAN_REVIEW';StartedAt=$job.StartedAt;CompletedAt=(Get-Date).ToString('o');HumanReview='Pending';RunnerSHA256=$script:ECRunnerHash;CreatedAt=(Get-Date).ToString('o')}
            $saved=Save-ECRunRecord -Record $record
            $job.RunId=$saved.RunId;$job.EvidencePath=$saved.EvidencePath;$job.CompletedAt=$saved.CompletedAt;$job.Status=$saved.Status
            $job.LastError=$(if($saved.Status -eq 'Completed'){''}else{'Synthetic route fixture failed.'})
            $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;RunId=$job.RunId;Status=$job.Status;EvidencePath=$job.EvidencePath;CompletedAt=$job.CompletedAt;Error=$job.LastError})
            Save-ECCampaignState -State $live
        }catch{$job.Status='HeldForRepair';$job.LastError=$_.Exception.Message;$job.CompletedAt=(Get-Date).ToString('o');Save-ECCampaignState -State $live}
    }
}
function Invoke-ECComponentPilots {
    param([switch]$RunTrack,[switch]$RunRoute)
    if($RunTrack){Invoke-ECLegacyPhase -Phase 'BM_TRACK_PILOT'}
    if($RunRoute){Invoke-ECRouteFixturePhase}
}
function Release-ECComponentDistillCandidate {
    param([ValidateSet('Phi-4-mini-instruct','Nemotron-3-Nano-4B')][string]$ModelId,[Parameter(Mandatory=$true)][string]$Rationale)
    if([string]::IsNullOrWhiteSpace($Rationale)){throw 'A human selection rationale is required.'}
    $state=Get-ECState
    $trackAll=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-TRACK-001' -and $_.SceneId -eq 'BM-TRACK-001'})
    if($trackAll.Count -ne 2 -or @($trackAll|Where-Object {$_.Status -notin @('Completed','CompletedWithWarnings') -or $_.ReviewStatus -eq 'Pending'}).Count -gt 0){throw 'Both TRACK candidates must complete and receive individual review before helper selection.'}
    $track=@($trackAll|Where-Object {$_.ModelId -eq $ModelId -and $_.Status -eq 'Completed' -and $_.ReviewStatus -eq 'APPROVE'})
    if($track.Count -ne 1){throw 'Selected helper must pass BM-TRACK and receive APPROVE.'}
    $role=Get-ECModelDefinition -ModelId $ModelId
    $roleEvidence=@($state.Jobs|Where-Object {$_.Phase -eq 'LEGACY_CORE' -and $_.ModelId -eq $ModelId -and $_.SceneId -eq [string]$role.PrimaryScene -and $_.Status -eq 'Completed' -and $_.ReviewStatus -eq 'APPROVE' -and $_.EvidencePath -and (Test-Path -LiteralPath $_.EvidencePath -PathType Leaf)})
    if($roleEvidence.Count -lt 1){throw ('Human-approved v0.5 primary-scene role evidence is required before selecting '+$ModelId+' as the distiller.')}
    $packetJobs=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_PACKET'})
    if($packetJobs.Count -ne 2){throw 'Expected exactly two held candidate packet lanes.'}
    $selected=@($packetJobs|Where-Object {$_.ModelId -eq $ModelId -and $_.Status -eq 'HeldForReview'})
    if($selected.Count -ne 1){throw 'Selected distiller is missing, already released, or not independently held.'}
    foreach($job in $packetJobs){if($job.ModelId -eq $ModelId){$job.Status='Queued';$job.HoldReason='Selected after BM-TRACK-001 human approval: '+$Rationale}else{$job.HoldReason='Not selected for BM-DISTILL-001; remains held. '+$Rationale}}
    if($null -eq $state.PSObject.Properties['ComponentReviews']){$state|Add-Member -NotePropertyName ComponentReviews -NotePropertyValue ([pscustomobject]@{})}
    $state.ComponentReviews|Add-Member -NotePropertyName BM_DISTILL_HELPER -NotePropertyValue ([pscustomobject]@{ModelId=$ModelId;Rationale=$Rationale;SelectedAt=(Get-Date).ToString('o')}) -Force
    Save-ECCampaignState -State $state
}
function Release-ECComponentDistillContinuation {
    $state=Get-ECState
    $reviews=Get-ECProperty -Object $state -Name 'ComponentReviews' -Default $null
    $selection=Get-ECProperty -Object $reviews -Name 'BM_DISTILL_HELPER' -Default $null
    if($null -eq $selection){throw 'No human-selected BM-DISTILL helper exists.'}
    $modelId=[string]$selection.ModelId
    $packetJob=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_PACKET' -and $_.ModelId -eq $modelId})|Select-Object -First 1
    if($null -eq $packetJob -or $packetJob.Status -ne 'Completed' -or $packetJob.ReviewStatus -ne 'APPROVE'){throw 'Selected packet must complete and receive APPROVE after deterministic and semantic review.'}
    $packet=Get-Content -LiteralPath $packetJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
    if($null -eq $packet.ComponentPacketValidation -or $packet.ComponentPacketValidation.Passed -ne $true){throw 'Selected packet deterministic gate did not pass.'}
    $pair=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_GEMMA_COMPARE'})
    if($pair.Count -ne 2 -or @($pair|Where-Object {$_.Status -ne 'HeldForReview'}).Count -gt 0){throw 'Expected two held direct/assisted Gemma arms.'}
    foreach($job in $pair){
        $job.Status='Queued';$job.DistillerRunId=[string]$packetJob.RunId;$job.DistillerModelId=$modelId
        $job.DistillerEvidencePath=[string]$packetJob.EvidencePath;$job.PacketSHA256=[string]$packet.ComponentPacketSHA256
        $job.HoldReason='Released after deterministic packet PASS and human semantic approval.'
    }
    $reviews|Add-Member -NotePropertyName BM_DISTILL_CONTINUATION_RELEASE -NotePropertyValue ([pscustomobject]@{ModelId=$modelId;PacketRunId=$packetJob.RunId;ReleasedAt=(Get-Date).ToString('o');ReviewPath=$packetJob.ReviewPath}) -Force
    Save-ECCampaignState -State $state
}
function Test-ECDistillPairContextFit {
    Assert-ECNoQwenRuntime
    $state=Get-ECState
    $pair=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_GEMMA_COMPARE' -and $_.Status -eq 'Queued'})
    if($pair.Count -ne 2){throw 'Both paired Gemma arms must be queued together.'}
    $direct=@($pair|Where-Object {$_.PresetId -eq 'GEMMA-DISTILL-DIRECT'})|Select-Object -First 1
    $assisted=@($pair|Where-Object {$_.PresetId -eq 'GEMMA-DISTILL-ASSISTED'})|Select-Object -First 1
    if($null -eq $direct -or $null -eq $assisted){throw 'Direct/assisted Gemma pair is incomplete.'}
    try{
        $model=Get-ECModelDefinition -ModelId 'Gemma-4-26B-A4B'
        $binding=Get-ECModelBinding -Model $model
        if(-not(Start-OrSwitchModel -TargetModelFile ([string]$binding.ModelFile) -Quiet -ContextSizeOverride 3072)){throw 'Runtime Manager could not load Gemma at exact 3072 context.'}
        $active=Get-LocalAIActiveModelContext -WorkspaceRoot $script:ECWorkspace -BaseUrl $script:ECBaseUrl -Port ([int]([uri]$script:ECBaseUrl).Port)
        if(-not [string]::Equals([string]$active.ModelFile,[string]$binding.ModelFile,[StringComparison]::OrdinalIgnoreCase)){throw 'Active Gemma model identity mismatch.'}
        $live=Get-LocalAIKoboldContextLimit -BaseUrl $script:ECBaseUrl
        if([int]$live -ne 3072){throw ('AppliedContextMismatch: expected 3072, found '+$live)}
        $resolved=Get-LocalAIModelGenerationProfile -WorkspaceRoot $script:ECWorkspace -ModelContext $active
        foreach($job in @($direct,$assisted)){
            $sceneInfo=Get-ECDistillContinuationSceneInfo -Job $job
            $plan=Get-ECContextPlan -ModelId ([string]$job.ModelId) -ModelFile ([string]$binding.ModelFile) -Profile $resolved.Profile -SceneInfo $sceneInfo -RequiredContextTokens 3072
            if([int]$plan.ContextTokens -ne 3072 -or [int]$plan.MaxTokens -ne 700){throw 'Exact paired context/output contract is not 3072/700.'}
            $job.ContextTokens=[int]$plan.ContextTokens;$job.ContextPlanHash=[string]$plan.PlanSHA256;$job.PromptTokens=[int]$plan.PromptTokens
        }
        Save-ECCampaignState -State $state
        Write-Host ('Context preflight passed: direct='+$direct.PromptTokens+'; assisted='+$assisted.PromptTokens+'; exact context 3072; output 700.') -ForegroundColor Green
        return $true
    }catch{
        $reason=$_.Exception.Message;$status='HeldForRepair'
        if($reason -match '(?i)ContextFitFailure|NoSafeContext|AppliedContextMismatch'){$status='HeldNoSafeContext'}
        foreach($job in @($direct,$assisted)){$job.Status=$status;$job.HoldReason='Paired comparison not dispatched: '+$reason;$job.CompletedAt=(Get-Date).ToString('o')}
        Save-ECCampaignState -State $state
        Write-Host ('Both comparison arms held; no Gemma generation dispatched. '+$reason) -ForegroundColor Yellow
        return $false
    }
}
function Invoke-ECComponentDistillPacket {Invoke-ECLegacyPhase -Phase 'BM_DISTILL_PACKET'}
function Invoke-ECComponentDistillComparison {
    if(-not(Test-ECDistillPairContextFit)){return}
    Invoke-ECLegacyPhase -Phase 'BM_DISTILL_GEMMA_COMPARE'
    $state=Get-ECState
    $pair=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_GEMMA_COMPARE'})
    $directJob=@($pair|Where-Object {$_.PresetId -eq 'GEMMA-DISTILL-DIRECT'})|Select-Object -First 1
    $assistedJob=@($pair|Where-Object {$_.PresetId -eq 'GEMMA-DISTILL-ASSISTED'})|Select-Object -First 1
    if($null -eq $directJob -or $null -eq $assistedJob -or $directJob.Status -notin @('Completed','CompletedWithWarnings') -or $assistedJob.Status -notin @('Completed','CompletedWithWarnings')){Write-Host 'Paired comparison incomplete; no outcome record created.' -ForegroundColor Yellow;return}
    $helperJob=@($state.Jobs|Where-Object {$_.RunId -eq [string]$directJob.DistillerRunId})|Select-Object -First 1
    if($null -eq $helperJob){throw 'Selected helper job is missing from campaign state.'}
    $helper=Get-Content -LiteralPath $helperJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
    $direct=Get-Content -LiteralPath $directJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
    $assisted=Get-Content -LiteralPath $assistedJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
    $metrics=Get-ECDistillComponentEconomyMetrics -HelperRecord $helper -DirectRecord $direct -AssistedRecord $assisted -ContextTokens 3072 -SafetyMarginTokens ([int]$script:ECManifest.ContextPlanner.SafetyMarginTokens)
    $runId=(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
    $record=[pscustomobject]@{
        SchemaVersion=1;RunId=$runId;CampaignId=$script:ECManifest.CampaignId;Phase='BM_DISTILL_COMPONENT_ECONOMY_OUTCOME'
        ComponentId='BM-DISTILL-001';ExecutionKind='PairedComparison'
        HelperModelId=$helper.ModelId;HelperRunId=$helper.RunId;HelperEvidencePath=$helper.EvidencePath
        DirectModelId=$direct.ModelId;DirectRunId=$direct.RunId;DirectEvidencePath=$direct.EvidencePath
        AssistedModelId=$assisted.ModelId;AssistedRunId=$assisted.RunId;AssistedEvidencePath=$assisted.EvidencePath
        GemmaProfileId=$direct.ModelProfileId;GemmaProfileSHA256=$direct.ModelProfileSHA256
        RuntimeId=$direct.RuntimeId;RuntimeSHA256=$direct.RuntimeSHA256
        SceneId='BM-DISTILL-CONTINUATION-001';SceneSHA256=$direct.SceneSHA256;ContextTokens=3072;RequestedMaxTokens=700
        ComponentEconomy=$metrics;FinalQualityDisposition='PENDING_HUMAN_REVIEW';ContextReliefDisposition=$metrics.ContextReliefDisposition
        WorkloadReliefDisposition='PENDING_HUMAN_REVIEW';ReviewStatus='PENDING_HUMAN_REVIEW'
        HelperOutput=$helper.VisibleOutput;DirectFinalOutput=$direct.VisibleOutput;AssistedFinalOutput=$assisted.VisibleOutput
        DirectDeterministicValidation=$direct.DeterministicFinalValidation;AssistedDeterministicValidation=$assisted.DeterministicFinalValidation
        HumanReview='Pending';RunnerSHA256=$script:ECRunnerHash;CreatedAt=(Get-Date).ToString('o')
    }
    $saved=Save-ECRunRecord -Record $record
    $reviews=Get-ECProperty -Object $state -Name 'ComponentReviews' -Default $null
    if($null -eq $reviews){$state|Add-Member -NotePropertyName ComponentReviews -NotePropertyValue ([pscustomobject]@{});$reviews=$state.ComponentReviews}
    $reviews|Add-Member -NotePropertyName BM_DISTILL_COMPARISON -NotePropertyValue ([pscustomobject]@{RunId=$saved.RunId;EvidencePath=$saved.EvidencePath;CreatedAt=$saved.CreatedAt;ReviewStatus='PENDING_HUMAN_REVIEW'}) -Force
    Save-ECCampaignState -State $state
    Write-Host ('BM-DISTILL paired outcome record: '+$saved.EvidencePath) -ForegroundColor Green
}
function Set-ECDistillOutcomeReview {
    param([string]$ComparisonRunId,
        [ValidateSet('NON_INFERIOR','IMPROVED','REGRESSED','FAILED')][string]$FinalQualityDisposition,
        [ValidateSet('YES','NO')][string]$UncertaintyRetention,
        [ValidateSet('PASS','PARTIAL','FAIL')][string]$HelperWorkCorrectness,
        [ValidateSet('YES','NO')][string]$DownstreamReDerivationRequired,
        [ValidateSet('YES','NO')][string]$DownstreamHelperWorkRepeated,
        [ValidateSet('CONTEXT_RELIEF_WIN','NO_CONTEXT_RELIEF','NOT_MATERIAL','PENDING')][string]$ContextReliefDisposition,
        [ValidateSet('WORKLOAD_RELIEF_WIN','NO_WORKLOAD_RELIEF','PENDING')][string]$WorkloadReliefDisposition,
        [ValidateRange(0,7)][int]$HardObligationCoverage,
        [ValidateRange(0,12)][int]$SourceIdCoverage,
        [ValidateRange(0,100000)][int]$RepairVerificationPromptTokens,
        [ValidateRange(0,100000)][int]$RepairVerificationCompletionTokens,
        [string]$Rationale)
    if([string]::IsNullOrWhiteSpace($Rationale)){throw 'Human outcome-review rationale is required.'}
    $state=Get-ECState
    $reviews=Get-ECProperty -Object $state -Name 'ComponentReviews' -Default $null
    $reference=Get-ECProperty -Object $reviews -Name 'BM_DISTILL_COMPARISON' -Default $null
    if($null -eq $reference -or [string]$reference.RunId -ne $ComparisonRunId -or -not(Test-Path -LiteralPath ([string]$reference.EvidencePath) -PathType Leaf)){throw 'BM-DISTILL comparison evidence identity mismatch.'}
    $comparison=Get-Content -LiteralPath ([string]$reference.EvidencePath) -Raw -Encoding UTF8|ConvertFrom-Json
    $metrics=$comparison.ComponentEconomy;$qualityPass=$FinalQualityDisposition -in @('NON_INFERIOR','IMPROVED')
    if($ContextReliefDisposition -eq 'CONTEXT_RELIEF_WIN' -and ([int]$metrics.DownstreamPromptTokensSaved -le 0 -or -not $qualityPass -or $HardObligationCoverage -ne 7 -or $SourceIdCoverage -ne 12 -or $UncertaintyRetention -ne 'YES')){throw 'CONTEXT_RELIEF_WIN requires positive prompt savings, non-inferior quality and complete obligations/provenance/uncertainties.'}
    if($WorkloadReliefDisposition -eq 'WORKLOAD_RELIEF_WIN' -and (-not $qualityPass -or $HardObligationCoverage -ne 7 -or $SourceIdCoverage -ne 12 -or $UncertaintyRetention -ne 'YES' -or $HelperWorkCorrectness -ne 'PASS' -or $DownstreamReDerivationRequired -ne 'NO' -or $DownstreamHelperWorkRepeated -ne 'NO')){throw 'WORKLOAD_RELIEF_WIN requires correct helper work, no repeat/re-derivation, full coverage and non-inferior quality.'}
    $qualityCost='NO_QUALITY_IMPROVEMENT_AT_ADDITIONAL_COST'
    if($FinalQualityDisposition -eq 'IMPROVED' -and ([int]$metrics.WholeRoutePromptTokensAssisted+[int]$metrics.WholeRouteCompletionTokensAssisted -gt [int]$metrics.WholeRoutePromptTokensDirect+[int]$metrics.WholeRouteCompletionTokensDirect)){$qualityCost='QUALITY_IMPROVEMENT_AT_ADDITIONAL_COST_NOT_EFFICIENCY'}
    $review=[pscustomobject]@{
        SchemaVersion=1;ComparisonRunId=$ComparisonRunId;ReviewedAt=(Get-Date).ToString('o');Reviewer='Local operator'
        FinalQualityDisposition=$FinalQualityDisposition;QualityCostDisposition=$qualityCost
        HardObligationCoverage=[pscustomobject]@{Required=7;Retained=$HardObligationCoverage}
        SourceIdCoverage=[pscustomobject]@{Required=12;Retained=$SourceIdCoverage};UncertaintyRetention=$UncertaintyRetention
        HelperWorkCorrectness=$HelperWorkCorrectness;DownstreamReDerivationRequired=$DownstreamReDerivationRequired
        DownstreamHelperWorkRepeated=$DownstreamHelperWorkRepeated
        RepairVerificationPromptTokens=$RepairVerificationPromptTokens;RepairVerificationCompletionTokens=$RepairVerificationCompletionTokens
        RepairAndVerificationTokens=$RepairVerificationPromptTokens+$RepairVerificationCompletionTokens
        ContextReliefDisposition=$ContextReliefDisposition;WorkloadReliefDisposition=$WorkloadReliefDisposition;Rationale=$Rationale
        WholeRoutePromptTokensDirect=$metrics.WholeRoutePromptTokensDirect
        WholeRoutePromptTokensAssisted=([int]$metrics.WholeRoutePromptTokensAssisted+$RepairVerificationPromptTokens)
        WholeRouteCompletionTokensDirect=$metrics.WholeRouteCompletionTokensDirect
        WholeRouteCompletionTokensAssisted=([int]$metrics.WholeRouteCompletionTokensAssisted+$RepairVerificationCompletionTokens)
    }
    $reviewPath=Join-Path $script:ECReviewRoot ($ComparisonRunId+'.component-economy-review.'+(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'.json')
    Write-ECJson -Object $review -Path $reviewPath -NoOverwrite
    $reviews|Add-Member -NotePropertyName BM_DISTILL_OUTCOME -NotePropertyValue ([pscustomobject]@{ComparisonRunId=$ComparisonRunId;ReviewPath=$reviewPath;FinalQualityDisposition=$FinalQualityDisposition;ContextReliefDisposition=$ContextReliefDisposition;WorkloadReliefDisposition=$WorkloadReliefDisposition;ReviewedAt=$review.ReviewedAt}) -Force
    Save-ECCampaignState -State $state
}

function Test-ECKestrelDirectDefinition {
    param($Definition,$ControlDefinition)
    $errors=New-Object System.Collections.ArrayList
    if([string]$Definition.Id -ne 'Pilot_Kestrel_GemmaDirect_v0170'){[void]$errors.Add('PipelineIdMismatch')}
    if($Definition.BenchmarkOnly -ne $true){[void]$errors.Add('BenchmarkOnlyRequired')}
    if([string]$Definition.ModelBinding -ne 'StageSpecificKoboldCppModels'){[void]$errors.Add('StageSpecificModelBindingRequired')}
    if([string]$Definition.DefaultInputFile -ne [string]$ControlDefinition.DefaultInputFile){[void]$errors.Add('SourceInputMismatch')}
    if((ConvertTo-Json -InputObject $Definition.ReferenceFiles -Depth 20 -Compress) -ne (ConvertTo-Json -InputObject $ControlDefinition.ReferenceFiles -Depth 20 -Compress)){[void]$errors.Add('AuthoritativeReferencesMismatch')}
    if([string]$Definition.CalculationPlanPath -ne [string]$ControlDefinition.CalculationPlanPath){[void]$errors.Add('CalculationPlanMismatch')}
    if(@($Definition.Stages).Count -ne 1){[void]$errors.Add('SingleStageRequired')}
    if(@($ControlDefinition.Stages).Count -lt 1){[void]$errors.Add('ControlFinalStageUnavailable');return [pscustomobject]@{Passed=$false;Errors=@($errors.ToArray())}}
    $controlFinal=@($ControlDefinition.Stages|Where-Object {$_.Id -eq [string]$ControlDefinition.FinalOutputStageId})|Select-Object -First 1
    $stage=@($Definition.Stages|Select-Object -First 1)[0]
    if([string]$Definition.FinalOutputStageId -ne [string]$stage.Id){[void]$errors.Add('FinalStageIdentityMismatch')}
    if([string]$stage.ModelProfileId -ne 'Gemma-4-26B-A4B'){[void]$errors.Add('GemmaProfileMismatch')}
    if([string]$stage.GenerationPreset -ne 'Creative-Exploratory' -or [string]$stage.GenerationPreset -ne [string]$controlFinal.GenerationPreset){[void]$errors.Add('GenerationPresetMismatch')}
    if([int]$stage.MaxTokens -ne 1500 -or [int]$stage.MaxTokens -ne [int]$controlFinal.MaxTokens){[void]$errors.Add('RequestedOutputMismatch')}
    if([int]$stage.MinimumOutputTokens -ne 800 -or [int]$stage.MinimumOutputTokens -ne [int]$controlFinal.MinimumOutputTokens){[void]$errors.Add('MinimumOutputMismatch')}
    if([string]$stage.OutputContract -cne [string]$controlFinal.OutputContract){[void]$errors.Add('FinalOutputContractMismatch')}
    if((ConvertTo-Json -InputObject $stage.OutputValidation -Depth 20 -Compress) -cne (ConvertTo-Json -InputObject $controlFinal.OutputValidation -Depth 20 -Compress)){[void]$errors.Add('FinalOutputValidationMismatch')}
    if([int]$Definition.ContextManager.RuntimeContextTokens -ne 4096){[void]$errors.Add('Exact4096ContextRequired')}
    if([int]$Definition.ContextManager.SafetyMarginTokens -ne 256 -or [int]$Definition.ContextManager.MinimumOutputTokens -ne 800 -or $Definition.ContextManager.NoOutputBudgetReduction -ne $true){[void]$errors.Add('StrictOutputBudgetPolicyMismatch')}
    if([string]$Definition.ContextManager.Mode -ne 'ExactTokenizerPreflight' -or $Definition.ContextManager.ExactTokenizerPreflight -ne $true){[void]$errors.Add('ExactTokenizerPreflightRequired')}
    $template=[string]$stage.UserPromptTemplate
    foreach($required in @('{{input}}','{{reference:kestrel_audit_facts}}','{{verified_calculations}}')){
        if(-not $template.Contains($required)){[void]$errors.Add(('Required source/calculation placeholder missing: '+$required))}
    }
    if($template -match '\{\{stage:|\{\{stage_validation:|\{\{previous_output\}\}'){[void]$errors.Add('PriorModelHandoffForbidden')}
    if([string]$Definition.BenchmarkLogging.DatasetName -ne 'Kestrel_Direct_Single_Gemma_v0170'){[void]$errors.Add('IndependentBenchmarkDatasetRequired')}
    return [pscustomobject]@{Passed=([bool]($errors.Count -eq 0));Errors=@($errors.ToArray())}
}
function Get-ECKestrelDirectReadiness {
    $definitionPath=Join-Path $script:ECWorkspace 'Config\Pipelines\Pilot_Kestrel_GemmaDirect_v0170.json'
    $controlPath=Join-Path $script:ECWorkspace 'Config\Pipelines\Pilot_Kestrel_GemmaControl_v0160.json'
    if(-not(Test-Path -LiteralPath $definitionPath -PathType Leaf)){throw 'Direct Gemma pipeline definition is missing.'}
    if(-not(Test-Path -LiteralPath $controlPath -PathType Leaf)){throw 'Matched Gemma control definition is missing.'}
    $definition=Get-Content -LiteralPath $definitionPath -Raw -Encoding UTF8|ConvertFrom-Json
    $control=Get-Content -LiteralPath $controlPath -Raw -Encoding UTF8|ConvertFrom-Json
    $contract=Test-ECKestrelDirectDefinition -Definition $definition -ControlDefinition $control
    if(-not $contract.Passed){throw ('Direct Gemma pipeline contract mismatch: '+(@($contract.Errors)-join ', '))}
    $inputPath=Join-Path $script:ECWorkspace ([string]$definition.DefaultInputFile)
    $factsPath=Join-Path $script:ECWorkspace ([string]$definition.ReferenceFiles.kestrel_audit_facts)
    $planPath=Join-Path $script:ECWorkspace ([string]$definition.CalculationPlanPath)
    foreach($required in @($inputPath,$factsPath,$planPath)){
        if(-not(Test-Path -LiteralPath $required -PathType Leaf)){throw ('Required original Kestrel input/facts/calculation-plan file is missing: '+$required)}
    }
    $null=Get-Content -LiteralPath $planPath -Raw -Encoding UTF8|ConvertFrom-Json
    return [pscustomobject]@{
        Definition=$definition;DefinitionPath=$definitionPath;DefinitionSHA256=(Get-ECSha256 -Path $definitionPath)
        InputPath=$inputPath;InputSHA256=(Get-ECSha256 -Path $inputPath)
        FactsPath=$factsPath;FactsSHA256=(Get-ECSha256 -Path $factsPath)
        CalculationPlanPath=$planPath;CalculationPlanSHA256=(Get-ECSha256 -Path $planPath)
        ContextTokens=4096;RequestedMaxTokens=1500;MinimumOutputTokens=800;SafetyMarginTokens=256
    }
}
function Release-ECKestrelDirectGemma {
    param([Parameter(Mandatory=$true)][string]$Rationale)
    if([string]::IsNullOrWhiteSpace($Rationale)){throw 'A written human release rationale is required.'}
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.ComponentId -eq 'KESTREL-DIRECT-GEMMA-001' -and $_.Phase -eq 'KESTREL_DIRECT_GEMMA'})
    if($jobs.Count -ne 1){throw 'Expected exactly one held direct Gemma Kestrel job.'}
    $job=$jobs[0]
    $generationCount=[int](Get-ECProperty -Object $job -Name 'GenerationCount' -Default 0)
    $mayHaveStarted=[bool](Get-ECProperty -Object $job -Name 'GenerationMayHaveStarted' -Default $false)
    if([string]$job.Status -notin @('HeldForReview','HeldNoSafeContext') -or $generationCount -gt 0 -or $mayHaveStarted){throw 'The comparator is one-shot and cannot be re-released after generation may have started.'}
    try{$ready=Get-ECKestrelDirectReadiness}catch{
        $job.Status='HeldForReview';$job.HoldReason='Required Kestrel source/facts/calculation-plan readiness remains blocked: '+$_.Exception.Message
        Save-ECCampaignState -State $state
        throw
    }
    $job.PipelineDefinitionSHA256=$ready.DefinitionSHA256;$job.SourceSHA256=$ready.InputSHA256
    $job.FactsSHA256=$ready.FactsSHA256;$job.CalculationPlanSHA256=$ready.CalculationPlanSHA256
    $job.ContextTokens=4096;$job.RequestedMaxTokens=1500;$job.MinimumOutputTokens=800;$job.SafetyMarginTokens=256
    $job.ReleaseRationale=$Rationale;$job.ReleasedAt=(Get-Date).ToString('o')
    $job.Status='Queued';$job.HoldReason='One direct Gemma run explicitly released. Strict 4096/1500/800/256 tokenizer gate; no auto-fallback or repeat.'
    Save-ECCampaignState -State $state
}
function Invoke-ECKestrelDirectGemma {
    Assert-ECNoQwenRuntime
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.ComponentId -eq 'KESTREL-DIRECT-GEMMA-001' -and $_.Phase -eq 'KESTREL_DIRECT_GEMMA'})
    if($jobs.Count -ne 1){throw 'Expected exactly one direct Gemma Kestrel job.'}
    $job=$jobs[0]
    if([string]$job.Status -ne 'Queued' -or [int](Get-ECProperty -Object $job -Name 'GenerationCount' -Default 0) -gt 0 -or [bool](Get-ECProperty -Object $job -Name 'GenerationMayHaveStarted' -Default $false)){throw 'Direct Gemma comparator is not released or has consumed its single permitted generation.'}
    $ready=Get-ECKestrelDirectReadiness
    foreach($check in @(
        [pscustomobject]@{Recorded=[string]$job.PipelineDefinitionSHA256;Current=[string]$ready.DefinitionSHA256;Name='pipeline definition'},
        [pscustomobject]@{Recorded=[string]$job.SourceSHA256;Current=[string]$ready.InputSHA256;Name='original source'},
        [pscustomobject]@{Recorded=[string]$job.FactsSHA256;Current=[string]$ready.FactsSHA256;Name='authoritative facts'},
        [pscustomobject]@{Recorded=[string]$job.CalculationPlanSHA256;Current=[string]$ready.CalculationPlanSHA256;Name='calculation plan'}
    )){
        if($check.Recorded -ne $check.Current){throw ('Kestrel '+$check.Name+' changed after release; no generation dispatched.')}
    }
    $runnerPath=Join-Path $script:ECWorkspace 'Launcher\Modules\PipelineRunner\run.ps1'
    if(-not(Test-Path -LiteralPath $runnerPath -PathType Leaf)){throw 'PipelineRunner module is missing.'}
    $ceiling=$null
    if(Test-Path -LiteralPath $script:ECCeilingPath -PathType Leaf){
        $ceiling=Start-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace -MaximumPerformancePercent ([int]$script:ECManifest.ExecutionPolicy.ProcessorMaximumPerformanceCeilingPercent)
    }
    $job.Status='Running';$job.Attempts=[int]$job.Attempts+1;$job.StartedAt=(Get-Date).ToString('o');Save-ECCampaignState -State $state
    try{
        $returned=@(& $runnerPath -WorkspaceRoot $script:ECWorkspace -ModuleRoot (Split-Path -Parent $runnerPath) -RunPipelineId ([string]$ready.Definition.Id) -RunBenchmarkCampaignId ([string]$script:ECManifest.KestrelDirectComparator.CampaignId) -RunBenchmarkConditionRole 'DirectGemma' -RunBenchmarkCampaignJobId ([string]$job.JobId) -RunBenchmarkReplicationIndex 1 -RunNonInteractiveBenchmark)
        $summary=@($returned|Where-Object {$null -ne $_ -and $null -ne $_.PSObject.Properties['RunJsonPath']}|Select-Object -Last 1)
        if($summary.Count -ne 1 -or -not(Test-Path -LiteralPath ([string]$summary[0].RunJsonPath) -PathType Leaf)){throw 'PipelineRunner returned no durable run archive.'}
        $runPath=[string]$summary[0].RunJsonPath
        $record=Get-Content -LiteralPath $runPath -Raw -Encoding UTF8|ConvertFrom-Json
        $stage=@($record.Stages|Where-Object {$_.Id -eq [string]$ready.Definition.FinalOutputStageId})|Select-Object -First 1
        if($null -eq $stage){throw 'Run archive does not contain its final Gemma stage.'}
        $valid=(
            [string]$record.Status -eq 'Completed' -and
            [string]$record.FinalOutputStageId -eq [string]$ready.Definition.FinalOutputStageId -and
            [string]$record.OutputValidationStatus -eq 'PASS' -and
            [string]$stage.Status -eq 'Completed' -and
            [string]$stage.FinishReason -eq 'stop' -and
            [int]$stage.RequestedMaxTokens -eq 1500 -and
            [int]$stage.AppliedMaxTokens -eq 1500 -and
            [int]$stage.ContextLimitTokens -eq 4096 -and
            [int]$stage.SafetyMarginTokens -eq 256 -and
            [int]$stage.MinimumOutputTokens -eq 800
        )
        $job.RunId=[string]$record.RunId;$job.EvidencePath=$runPath;$job.CompletedAt=(Get-Date).ToString('o')
        $job.PromptTokens=$stage.PromptTokens;$job.AppliedMaxTokens=$stage.AppliedMaxTokens
        $job.FinishReason=[string]$stage.FinishReason;$job.OutputValidationStatus=[string]$record.OutputValidationStatus
        $job.GenerationCount=1;$job.GenerationMayHaveStarted=$true
        $job.Status=if($valid){'Completed'}else{'CompletedWithWarnings'}
        if(-not $valid){$job.LastError='Run archived but strict context/output/finish/validation checks did not all pass. No repeat is authorized.'}
        $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{
            Attempt=$job.Attempts;RunId=$job.RunId;EvidencePath=$job.EvidencePath;Status=$job.Status
            PromptTokens=$job.PromptTokens;RequestedMaxTokens=$stage.RequestedMaxTokens;AppliedMaxTokens=$job.AppliedMaxTokens
            ContextTokens=$stage.ContextLimitTokens;SafetyMarginTokens=$stage.SafetyMarginTokens
            MinimumOutputTokens=$stage.MinimumOutputTokens;FinishReason=$job.FinishReason
            OutputValidationStatus=$job.OutputValidationStatus;CompletedAt=$job.CompletedAt;Error=$job.LastError
        })
        Save-ECCampaignState -State $state
    }catch{
        $message=$_.Exception.Message;$job.LastError=$message;$job.CompletedAt=(Get-Date).ToString('o')
        if($message -match '(?i)Strict benchmark budget rejected before dispatch|AppliedContextMismatch|No generation request was sent|Context preflight refused stage'){
            $job.Status='HeldNoSafeContext';$job.GenerationMayHaveStarted=$false
        }else{
            $job.Status='HeldForRepair';$job.GenerationMayHaveStarted=$true
        }
        if($job.GenerationMayHaveStarted){$job.GenerationCount=1}
        $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;Status=$job.Status;Error=$message;CompletedAt=$job.CompletedAt;GenerationMayHaveStarted=$job.GenerationMayHaveStarted})
        Save-ECCampaignState -State $state
        throw
    }finally{
        if($null -ne $ceiling){
            $restore=Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace
            Write-Host ('Direct Gemma temporary processor ceiling restore: '+$restore.Status+' | '+$restore.Message) -ForegroundColor Green
        }
    }
}

function Invoke-ECQwenPilot36 {Invoke-ECQwenPhase -Phase 'QWEN_PILOT_Q36'}
function Invoke-ECQwenPilot4 {Invoke-ECQwenPhase -Phase 'QWEN_PILOT_Q4'}
function Invoke-ECQwenFull36 {Invoke-ECQwenPhase -Phase 'QWEN_FULL_Q36'}
function Invoke-ECQwenFull4 {Invoke-ECQwenPhase -Phase 'QWEN_FULL_Q4'}

function Get-ECQwenTemplateIdentity {
    param(
        [string]$RuntimeId,[string]$RuntimeSHA256,[string]$ModelSHA256,[string]$ApiModelId,
        $RuntimeBuildInfo,[string[]]$ServerArguments,$RuntimeEnvironment,
        [string]$RendererMode,[bool]$JinjaEnabled,[string]$ChatTemplateOverride,
        [int]$ContextTokens
    )
    $descriptor=[ordered]@{
        RuntimeId=$RuntimeId
        RuntimeSHA256=$RuntimeSHA256
        ModelSHA256=$ModelSHA256
        ApiModelId=$ApiModelId
        RuntimeBuildInfo=$RuntimeBuildInfo
        ServerArguments=@($ServerArguments)
        RuntimeEnvironment=$RuntimeEnvironment
        RendererMode=$RendererMode
        JinjaEnabled=$JinjaEnabled
        ChatTemplateOverride=$ChatTemplateOverride
        ContextTokens=$ContextTokens
        ThinkingMode='Enabled'
        ReasoningEffort='ServerDefault'
        PreserveThinking=$false
    }
    return (Get-ECHashText -Text (ConvertTo-ECJson -Object $descriptor))
}
function Get-ECQwenRenderContractFingerprint {
    param([string]$TemplateIdentitySHA256,[string]$PromptInputFingerprintSHA256)
    $contract=[ordered]@{
        TemplateIdentitySHA256=$TemplateIdentitySHA256
        PromptInputFingerprintSHA256=$PromptInputFingerprintSHA256
    }
    return (Get-ECHashText -Text (ConvertTo-ECJson -Object $contract))
}
function Test-ECQwenPilotReuseEligibility {
    param(
        $Record,[string]$ExpectedModelId,[string]$ExpectedApiModelId,[string]$ExpectedModelSHA256,
        [string]$ExpectedRuntimeId,[string]$ExpectedRuntimeSHA256,[string]$ExpectedSceneSHA256,
        [string]$ExpectedPromptInputFingerprintSHA256,[string]$ExpectedTemplateIdentitySHA256,
        [string]$ExpectedRenderContractSHA256,[int]$ExpectedContextTokens,[int]$ExpectedMaxTokens,
        [string]$ExpectedPresetId,$ExpectedPresetParameters,$ExpectedSerializedPresetParameters,
        [string]$ExpectedRequestSHA256,[string]$ExpectedRunnerSHA256,[string]$ExpectedManifestSHA256,
        [string[]]$ExpectedRuntimeArguments,$ExpectedRuntimeEnvironment,
        [int]$ExpectedTemplateReserveTokens,[int]$ExpectedSafetyMarginTokens,
        [string]$ReviewStatus,$ReviewRecord
    )
    $errors=New-Object System.Collections.ArrayList
    $eq={param($actual,$expected) ([string]$actual -ceq [string]$expected)}
    if(-not (& $eq (Get-ECProperty -Object $Record -Name 'ModelId' -Default '') $ExpectedModelId)){[void]$errors.Add('ModelIdMismatch')}
    if(-not (& $eq (Get-ECProperty -Object $Record -Name 'ApiModelId' -Default '') $ExpectedApiModelId)){[void]$errors.Add('ApiModelIdMissingOrMismatch')}
    if(-not (& $eq (Get-ECProperty -Object $Record -Name 'ModelSHA256' -Default '') $ExpectedModelSHA256)){[void]$errors.Add('ModelSha256Mismatch')}
    if(-not (& $eq (Get-ECProperty -Object $Record -Name 'RuntimeId' -Default '') $ExpectedRuntimeId)){[void]$errors.Add('RuntimeIdMismatch')}
    if(-not (& $eq (Get-ECProperty -Object $Record -Name 'RuntimeSHA256' -Default '') $ExpectedRuntimeSHA256)){[void]$errors.Add('RuntimeSha256Mismatch')}
    if(-not (& $eq (Get-ECProperty -Object $Record -Name 'SceneSHA256' -Default '') $ExpectedSceneSHA256)){[void]$errors.Add('SceneSha256Mismatch')}
    if(-not (& $eq (Get-ECProperty -Object $Record -Name 'PromptInputFingerprintSHA256' -Default '') $ExpectedPromptInputFingerprintSHA256)){[void]$errors.Add('PromptInputFingerprintMismatch')}
    if(-not (& $eq (Get-ECProperty -Object $Record -Name 'TemplateIdentitySHA256' -Default '') $ExpectedTemplateIdentitySHA256)){[void]$errors.Add('TemplateIdentityMismatch')}
    if(-not (& $eq (Get-ECProperty -Object $Record -Name 'RenderContractSHA256' -Default '') $ExpectedRenderContractSHA256)){[void]$errors.Add('RenderContractMismatch')}
    if([string](Get-ECProperty -Object $Record -Name 'TemplateDeterminismStatus' -Default '') -cne 'VERIFIED_DEFAULT_GGUF_TEMPLATE'){[void]$errors.Add('TemplateDeterminismUnverified')}
    if((Get-ECProperty -Object $Record -Name 'RenderedPromptHashAvailable' -Default $true) -ne $false -or $null -ne (Get-ECProperty -Object $Record -Name 'RenderedPromptSHA256' -Default $null)){[void]$errors.Add('RenderedPromptHashClaimInvalid')}
    $buildInfo=Get-ECProperty -Object $Record -Name 'RuntimeBuildInfo' -Default $null
    $buildInfoHash=[string](Get-ECProperty -Object $Record -Name 'RuntimeBuildInfoSHA256' -Default '')
    if($null -eq $buildInfo -or $buildInfoHash -cne (Get-ECHashText -Text (ConvertTo-ECJson -Object $buildInfo))){[void]$errors.Add('RuntimeBuildInfoMissingOrHashMismatch')}
    $runtimeArgs=@(Get-ECProperty -Object $Record -Name 'RuntimeArguments' -Default @())
    $runtimeEnvironment=Get-ECProperty -Object $Record -Name 'RuntimeEnvironment' -Default $null
    if((ConvertTo-ECJson -Object $runtimeArgs) -cne (ConvertTo-ECJson -Object @($ExpectedRuntimeArguments))){[void]$errors.Add('RuntimeLaunchArgumentsMismatch')}
    if((ConvertTo-ECJson -Object $runtimeEnvironment) -cne (ConvertTo-ECJson -Object $ExpectedRuntimeEnvironment)){[void]$errors.Add('RuntimeEnvironmentMismatch')}
    $determinism=Test-ECQwenTemplateDeterminism -RuntimeId $ExpectedRuntimeId -RuntimeSHA256 $ExpectedRuntimeSHA256 -ModelSHA256 $ExpectedModelSHA256 -ApiModelId $ExpectedApiModelId -RuntimeBuildInfo $buildInfo -ServerArguments $runtimeArgs -RuntimeEnvironment $runtimeEnvironment -RendererMode ([string](Get-ECProperty -Object $Record -Name 'RendererMode' -Default '')) -JinjaEnabled ([bool](Get-ECProperty -Object $Record -Name 'JinjaEnabled' -Default $true)) -ChatTemplateOverride ([string](Get-ECProperty -Object $Record -Name 'ChatTemplateOverride' -Default ''))
    if(-not $determinism.Passed){[void]$errors.Add('RuntimeTemplateDeterminismCheckFailed')}
    $recomputedTemplate=Get-ECQwenTemplateIdentity -RuntimeId $ExpectedRuntimeId -RuntimeSHA256 $ExpectedRuntimeSHA256 -ModelSHA256 $ExpectedModelSHA256 -ApiModelId $ExpectedApiModelId -RuntimeBuildInfo $buildInfo -ServerArguments $runtimeArgs -RuntimeEnvironment $runtimeEnvironment -RendererMode ([string](Get-ECProperty -Object $Record -Name 'RendererMode' -Default '')) -JinjaEnabled ([bool](Get-ECProperty -Object $Record -Name 'JinjaEnabled' -Default $true)) -ChatTemplateOverride ([string](Get-ECProperty -Object $Record -Name 'ChatTemplateOverride' -Default '')) -ContextTokens $ExpectedContextTokens
    if($recomputedTemplate -cne $ExpectedTemplateIdentitySHA256){[void]$errors.Add('TemplateIdentityRecomputationMismatch')}
    if([int](Get-ECProperty -Object $Record -Name 'ContextTokens' -Default 0) -ne $ExpectedContextTokens){[void]$errors.Add('ContextTierMismatch')}
    if([int](Get-ECProperty -Object $Record -Name 'RequestedMaxTokens' -Default 0) -ne $ExpectedMaxTokens){[void]$errors.Add('OutputBudgetMismatch')}
    if([int](Get-ECProperty -Object $Record -Name 'TemplateReserveTokens' -Default -1) -ne $ExpectedTemplateReserveTokens){[void]$errors.Add('TemplateReserveMismatch')}
    if([int](Get-ECProperty -Object $Record -Name 'SafetyMarginTokens' -Default -1) -ne $ExpectedSafetyMarginTokens){[void]$errors.Add('SafetyMarginMismatch')}
    if([int](Get-ECProperty -Object $Record -Name 'PreflightInputTokens' -Default 0) -lt 1){[void]$errors.Add('PreflightInputTokensMissing')}
    if([string](Get-ECProperty -Object $Record -Name 'PreflightCountRoute' -Default '') -cne '/v1/messages/count_tokens'){[void]$errors.Add('PreflightCountRouteMismatch')}
    if([int](Get-ECProperty -Object $Record -Name 'ActualPromptTokens' -Default -1) -ne [int](Get-ECProperty -Object $Record -Name 'PreflightInputTokens' -Default 0)){[void]$errors.Add('PromptCountParityMismatch')}
    if((Get-ECProperty -Object $Record -Name 'PromptCountParityPassed' -Default $false) -ne $true){[void]$errors.Add('PromptCountParityNotPassed')}
    if((Get-ECProperty -Object $Record -Name 'ContextFitConfirmed' -Default $false) -ne $true){[void]$errors.Add('ContextFitNotConfirmed')}
    if([string](Get-ECProperty -Object $Record -Name 'PresetId' -Default '') -cne $ExpectedPresetId){[void]$errors.Add('PresetIdMismatch')}
    if((ConvertTo-ECJson -Object (Get-ECProperty -Object $Record -Name 'RequestedPresetParameters' -Default $null)) -cne (ConvertTo-ECJson -Object $ExpectedPresetParameters)){[void]$errors.Add('RequestedPresetParametersMismatch')}
    if((ConvertTo-ECJson -Object (Get-ECProperty -Object $Record -Name 'SerializedRequestParameters' -Default $null)) -cne (ConvertTo-ECJson -Object $ExpectedSerializedPresetParameters)){[void]$errors.Add('SerializedRequestParametersMismatch')}
    if([string](Get-ECProperty -Object $Record -Name 'RequestContractSHA256' -Default '') -cne $ExpectedRequestSHA256){[void]$errors.Add('RequestContractMismatch')}
    if([string](Get-ECProperty -Object $Record -Name 'RunnerSHA256' -Default '') -cne $ExpectedRunnerSHA256){[void]$errors.Add('RunnerIdentityMismatch')}
    if([string](Get-ECProperty -Object $Record -Name 'ManifestSHA256' -Default '') -cne $ExpectedManifestSHA256){[void]$errors.Add('ManifestIdentityMismatch')}
    if([string](Get-ECProperty -Object $Record -Name 'FinishReason' -Default '') -cne 'stop'){[void]$errors.Add('FinishReasonNotStop')}
    if([string]::IsNullOrWhiteSpace([string](Get-ECProperty -Object $Record -Name 'VisibleOutput' -Default ''))){[void]$errors.Add('VisibleOutputEmpty')}
    if([string](Get-ECProperty -Object $Record -Name 'Status' -Default '') -cne 'Completed'){[void]$errors.Add('RunStatusNotCompleted')}
    if(@(Get-ECProperty -Object $Record -Name 'Warnings' -Default @()).Count -ne 0){[void]$errors.Add('RunHasWarnings')}
    if($ReviewStatus -cne 'APPROVE'){[void]$errors.Add('HumanReviewNotApproved')}
    if($null -eq $ReviewRecord -or [string](Get-ECProperty -Object $ReviewRecord -Name 'RunId' -Default '') -cne [string](Get-ECProperty -Object $Record -Name 'RunId' -Default '') -or [string](Get-ECProperty -Object $ReviewRecord -Name 'Decision' -Default '') -cne 'APPROVE'){[void]$errors.Add('ReviewEvidenceMissingOrMismatched')}
    return [pscustomobject]@{Eligible=($errors.Count -eq 0);Reasons=@($errors.ToArray())}
}
function Get-ECQwenOrderedPilotJobs {
    param($Jobs,$Model,$PilotDefinition)
    $ordered=New-Object System.Collections.ArrayList
    foreach($sceneId in @($PilotDefinition.BaselineScenes)){
        $presetId=[string]$Model.BaselinePreset.Id
        $job=@($Jobs|Where-Object {$_.SceneId -eq $sceneId -and $_.PresetId -eq $presetId -and $_.LaneType -eq 'PilotBaseline'})|Select-Object -First 1
        if($null -ne $job){[void]$ordered.Add($job)}
    }
    foreach($probe in @($PilotDefinition.CompoundProbes|Sort-Object PresetIndex)){
        $preset=@($Model.CompoundPresets|Where-Object {$_.ProbeScene -eq $probe.SceneId}|Select-Object -First 10)
        $condition=$null
        if([int]$probe.PresetIndex -ge 0 -and [int]$probe.PresetIndex -lt @($Model.CompoundPresets).Count){$condition=$Model.CompoundPresets[[int]$probe.PresetIndex]}
        if($null -eq $condition){throw ('Pilot compound preset index is invalid: '+$probe.PresetIndex)}
        $job=@($Jobs|Where-Object {$_.SceneId -eq $probe.SceneId -and $_.PresetId -eq [string]$condition.Id -and $_.LaneType -eq 'PilotCompoundProbe'})|Select-Object -First 1
        if($null -ne $job){[void]$ordered.Add($job)}
    }
    if($ordered.Count -ne [int]$PilotDefinition.RequestsPerModel){throw ('Qwen pilot manifest does not resolve to exactly '+$PilotDefinition.RequestsPerModel+' ordered jobs. Found '+$ordered.Count+'.')}
    return $ordered.ToArray()
}

function Get-ECQwenTokenCount {
    param($Runtime,$Scene)
    if([string]$Runtime.Kind -eq 'Qwen36'){
        $countRequest=New-ECQwenMessagesCountRequest -ApiModelId ([string]$Runtime.ApiModelId) -Scene $Scene
        try{
            $response=Invoke-RestMethod -Uri ($Runtime.Api+'/v1/messages/count_tokens') -Method Post -ContentType 'application/json' -Body $countRequest.RequestJson -TimeoutSec 60
        }catch{
            throw ('ScenePreflightFailure: RustingStrata /v1/messages/count_tokens failed: '+$_.Exception.Message)
        }
        $tokens=Get-ECProperty -Object $response -Name 'input_tokens' -Default $null
        if($tokens -isnot [int] -and $tokens -isnot [long]){
            throw 'ScenePreflightFailure: RustingStrata /v1/messages/count_tokens omitted a valid integer input_tokens value.'
        }
        if([int]$tokens -lt 1){throw 'ScenePreflightFailure: RustingStrata /v1/messages/count_tokens returned zero input_tokens.'}
        return [pscustomobject]@{
            Tokens=[int]$tokens
            Route='/v1/messages/count_tokens'
            Request=$countRequest.Body
            RequestJSON=$countRequest.RequestJson
            Response=$response
            CountedAt=(Get-Date).ToString('o')
            PromptInputFingerprintSHA256=$countRequest.PromptInputFingerprintSHA256
        }
    }
    $body=@{content=([string]$Scene.SystemPrompt+[Environment]::NewLine+[Environment]::NewLine+[string]$Scene.UserPrompt);add_special=$true;with_pieces=$false}
    $r=Invoke-RestMethod -Uri ($Runtime.Api+'/tokenize') -Method Post -ContentType 'application/json' -Body ($body|ConvertTo-Json -Depth 10) -TimeoutSec 60
    $tokens=Get-ECProperty -Object $r -Name 'tokens' -Default $null
    if($null -eq $tokens){throw 'RustingStrata /tokenize omitted its tokens field.'}
    if($tokens -is [int] -or $tokens -is [long]){$count=[int]$tokens}else{$count=@($tokens).Count}
    if($count -lt 1){throw 'RustingStrata /tokenize returned no tokens.'}
    return [pscustomobject]@{Tokens=$count;Route='/tokenize';Request=$body;RequestJSON=(ConvertTo-ECJson -Object $body);Response=$r;CountedAt=(Get-Date).ToString('o')}
}
function Get-ECQwenSceneContextPlan {
    param($Runtime,$Scene)
    $countResult=Get-ECQwenTokenCount -Runtime $Runtime -Scene $Scene
    $plan=New-ECQwenSceneContextPlan -ModelId ([string]$Runtime.ModelId) -SceneId ([string]$Scene.BenchmarkId) -PromptTokens ([int]$countResult.Tokens) -MaxTokens ([int]$Scene.MaxTokens) -TemplateReserveTokens ([int]$script:ECManifest.ContextPlanner.PromptTemplateReserveTokens) -SafetyMarginTokens ([int]$script:ECManifest.ContextPlanner.SafetyMarginTokens) -SupportedContextTiers @($Runtime.SupportedContextTiers)
    $plan|Add-Member -NotePropertyName PreflightCountRoute -NotePropertyValue ([string]$countResult.Route)
    $plan|Add-Member -NotePropertyName PreflightRequest -NotePropertyValue $countResult.Request
    $plan|Add-Member -NotePropertyName PreflightRequestJSON -NotePropertyValue $countResult.RequestJSON
    $plan|Add-Member -NotePropertyName PreflightResponse -NotePropertyValue $countResult.Response
    $plan|Add-Member -NotePropertyName PreflightMeasuredAt -NotePropertyValue $countResult.CountedAt
    if([string]$Runtime.Kind -eq 'Qwen36'){
        $promptFingerprint=[string]$countResult.PromptInputFingerprintSHA256
        $renderContract=Get-ECQwenRenderContractFingerprint -TemplateIdentitySHA256 ([string]$Runtime.TemplateIdentitySHA256) -PromptInputFingerprintSHA256 $promptFingerprint
        $plan|Add-Member -NotePropertyName PromptInputFingerprintSHA256 -NotePropertyValue $promptFingerprint
        $plan|Add-Member -NotePropertyName TemplateIdentitySHA256 -NotePropertyValue ([string]$Runtime.TemplateIdentitySHA256)
        $plan|Add-Member -NotePropertyName RenderContractSHA256 -NotePropertyValue $renderContract
        $plan|Add-Member -NotePropertyName TemplateDeterminismStatus -NotePropertyValue ([string]$Runtime.TemplateDeterminismStatus)
        $plan|Add-Member -NotePropertyName RenderedPromptSHA256 -NotePropertyValue $null
        $plan|Add-Member -NotePropertyName RenderedPromptHashAvailable -NotePropertyValue $false
        $plan|Add-Member -NotePropertyName TemplateReserveInterpretation -NotePropertyValue 'Additional fixed campaign headroom after the runtime-reported rendered-prompt count.'
    }
    return $plan
}
function Invoke-ECQwenJob {
    param($Runtime,$Job,$SceneInfo)
    $scene=$SceneInfo.Scene
    $plan=Get-ECQwenSceneContextPlan -Runtime $Runtime -Scene $scene
    if([int]$plan.ContextTokens -ne [int]$Runtime.Context){
        $Runtime=Set-ECQwenRuntimeContext -Runtime $Runtime -ContextTokens ([int]$plan.ContextTokens)
        $plan=Get-ECQwenSceneContextPlan -Runtime $Runtime -Scene $scene
        if([int]$plan.ContextTokens -ne [int]$Runtime.Context){throw 'SharedRuntimeIdentityFailure: applied Qwen context differs from the post-restart per-scene plan.'}
    }else{
        $Runtime=Confirm-ECQwenRuntimeIdentityContext -Runtime $Runtime -ExpectedContextTokens ([int]$plan.ContextTokens)
    }
    $tokenCount=[int]$plan.TokenizerPromptTokens
    $reserve=[int]$plan.TemplateReserveTokens
    $safety=[int]$plan.SafetyMarginTokens
    $serializedPresetParameters=$Job.Parameters
    $requestBuild=$null
    if([string]$Runtime.Kind -eq 'Qwen36'){
        if([string]$plan.PreflightCountRoute -cne '/v1/messages/count_tokens'){
            throw 'ScenePreflightFailure: Qwen3.6 request is missing the exact RustingStrata messages count-token preflight.'
        }
        $requestBuild=New-ECQwenCompletionRequest -ApiModelId ([string]$Runtime.ApiModelId) -Scene $scene -PresetParameters $Job.Parameters
        $countBuild=[pscustomobject]@{Body=$plan.PreflightRequest}
        $messageParity=Test-ECQwenMessageParity -CountRequest $countBuild -CompletionRequest $requestBuild
        if(-not $messageParity.Passed){throw ('ScenePreflightFailure: count/generation normalized message contract mismatch: '+(@($messageParity.Errors)-join '; '))}
        $body=$requestBuild.Body
        $serializedPresetParameters=$requestBuild.SerializedParameters
        $requestJson=$requestBuild.RequestJson
    }else{
        $body=[ordered]@{
            model=[string]$Runtime.ApiModelId
            messages=@(@{role='system';content=[string]$scene.SystemPrompt},@{role='user';content=[string]$scene.UserPrompt})
            max_tokens=[int]$scene.MaxTokens
            stream=$false
        }
        foreach($p in $Job.Parameters.PSObject.Properties){$body[$p.Name]=$p.Value}
        $requestJson=ConvertTo-ECJson -Object $body
    }
    $start=Get-Date
    $response=Invoke-RestMethod -Uri ($Runtime.Api+'/v1/chat/completions') -Method Post -ContentType 'application/json' -Body $requestJson -TimeoutSec 3600
    $choice=@(Get-ECProperty -Object $response -Name 'choices' -Default @())|Select-Object -First 1
    if($null -eq $choice){throw 'Qwen completion returned no choice.'}
    $message=Get-ECProperty -Object $choice -Name 'message' -Default $null
    $visible=[string](Get-ECProperty -Object $message -Name 'content' -Default '')
    $trace=[string](Get-ECProperty -Object $message -Name 'reasoning_content' -Default '')
    $finish=[string](Get-ECProperty -Object $choice -Name 'finish_reason' -Default '')
    $usage=Get-ECProperty -Object $response -Name 'usage' -Default $null
    $actualPrompt=Get-ECProperty -Object $usage -Name 'prompt_tokens' -Default $null
    $completion=Get-ECProperty -Object $usage -Name 'completion_tokens' -Default $null
    $actualFit=$false
    $promptCountParityPassed=$false
    if([string]$Runtime.Kind -eq 'Qwen36'){
        if($null -ne $actualPrompt){
            $promptCountParityPassed=([int]$actualPrompt -eq $tokenCount)
            $actualFit=($promptCountParityPassed -and ([int]$actualPrompt+$reserve+[int]$scene.MaxTokens+$safety -le [int]$Runtime.Context))
        }
    }elseif($null -ne $actualPrompt){
        $actualFit=([int]$actualPrompt+[int]$scene.MaxTokens+$safety -le [int]$Runtime.Context)
    }
    $warnings=New-Object System.Collections.ArrayList
    if($finish -ne 'stop'){[void]$warnings.Add(('finish_reason is not stop: '+$finish))}
    if($null -eq $actualPrompt){[void]$warnings.Add('usage.prompt_tokens absent; preflight parity is unconfirmed.')}
    elseif([string]$Runtime.Kind -eq 'Qwen36' -and -not $promptCountParityPassed){[void]$warnings.Add(('PromptCountParityFailure: preflight input_tokens='+$tokenCount+'; generation usage.prompt_tokens='+[int]$actualPrompt))}
    elseif(-not $actualFit){[void]$warnings.Add('Actual rendered prompt plus unchanged output and configured reserves exceeds qualified context.')}
    if([string]::IsNullOrWhiteSpace($visible)){[void]$warnings.Add('Visible assistant content is empty.')}
    $status='Completed';if($warnings.Count -gt 0){$status='CompletedWithWarnings'}
    $generationSeconds=((Get-Date)-$start).TotalSeconds
    $pacingDecision=Get-LocalAIThermalPacingDecision -GenerationSeconds $generationSeconds -PromptTokens $(if($null -ne $actualPrompt){[int]$actualPrompt}else{[int]$tokenCount}) -CompletionTokens $(if($null -ne $completion){[int]$completion}else{0}) -ConsecutiveHeavyRuns $script:ECConsecutiveHeavyRuns -TelemetryStatus 'Unavailable_TimerFallback'
    if($pacingDecision.WorkloadClass -in @('Heavy','VeryHeavy')){$script:ECConsecutiveHeavyRuns++}else{$script:ECConsecutiveHeavyRuns=0}
    $pacingWait=Wait-LocalAIThermalPacing -Decision $pacingDecision -Label ($Job.ModelId+'/'+$Job.SceneId)
    $runId=(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
    $promptHash=Get-ECHashText -Text (([string]$scene.SystemPrompt)+[Environment]::NewLine+[string]$scene.UserPrompt)
    $requestSha=Get-ECHashText -Text $requestJson
    $preflightRoute=[string](Get-ECProperty -Object $plan -Name 'PreflightCountRoute' -Default '')
    $preflightRequest=Get-ECProperty -Object $plan -Name 'PreflightRequest' -Default $null
    $preflightRequestJson=[string](Get-ECProperty -Object $plan -Name 'PreflightRequestJSON' -Default '')
    $preflightResponse=Get-ECProperty -Object $plan -Name 'PreflightResponse' -Default $null
    $preflightMeasuredAt=[string](Get-ECProperty -Object $plan -Name 'PreflightMeasuredAt' -Default '')
    $templateIdentity=[string](Get-ECProperty -Object $plan -Name 'TemplateIdentitySHA256' -Default '')
    $runtimeBuildInfo=Get-ECProperty -Object $Runtime -Name 'RuntimeBuildInfo' -Default $null
    $runtimeBuildInfoSha=[string](Get-ECProperty -Object $Runtime -Name 'RuntimeBuildInfoSHA256' -Default '')
    $runtimeArguments=@(Get-ECProperty -Object $Runtime -Name 'RuntimeArguments' -Default @())
    $runtimeEnvironment=Get-ECProperty -Object $Runtime -Name 'RuntimeEnvironment' -Default $null
    $rendererMode=[string](Get-ECProperty -Object $Runtime -Name 'RendererMode' -Default '')
    $jinjaEnabled=Get-ECProperty -Object $Runtime -Name 'JinjaEnabled' -Default $null
    $chatTemplateOverride=[string](Get-ECProperty -Object $Runtime -Name 'ChatTemplateOverride' -Default '')
    $templateDeterminism=[string](Get-ECProperty -Object $plan -Name 'TemplateDeterminismStatus' -Default 'NotApplicable')
    $promptFingerprint=[string](Get-ECProperty -Object $plan -Name 'PromptInputFingerprintSHA256' -Default '')
    $renderContract=[string](Get-ECProperty -Object $plan -Name 'RenderContractSHA256' -Default '')
    $record=[pscustomobject]@{
        SchemaVersion=1;RunId=$runId;CampaignId=$script:ECManifest.CampaignId;ManifestSHA256=$script:ECManifestHash;Phase=$Job.Phase;LaneId=$Job.LaneId;LaneType=$Job.LaneType
        ModelId=$Job.ModelId;ModelSHA256=$Runtime.ModelSHA256;RuntimeId=$Runtime.RuntimeId;RuntimeSHA256=$Runtime.RuntimeSHA256;ApiModelId=$Runtime.ApiModelId
        SceneId=$Job.SceneId;ScenePath=$SceneInfo.Path;SceneSHA256=$SceneInfo.SHA256;PromptSHA256=$promptHash;SourcePromptSHA256=$promptHash
        PresetId=$Job.PresetId;PresetParameters=$Job.Parameters;RequestedPresetParameters=$Job.Parameters;SerializedRequestParameters=$serializedPresetParameters
        PresetApplicationStatus=$(if([string]$Runtime.Kind -eq 'Qwen36'){'DOCUMENTED_API_FIELDS_SERIALIZED'}else{'Request fields serialized; runtime effect not independently confirmed'})
        PresetRuntimeEffectStatus=$(if([string]$Runtime.Kind -eq 'Qwen36'){'NOT_ECHOED_BY_RUNTIME'}else{'NOT_INDEPENDENTLY_CONFIRMED'})
        Repetition=$Job.Repetition;ContextTokens=$Runtime.Context;ContextPlan=$plan
        TokenizerContentTokens=$tokenCount;PreflightInputTokens=$tokenCount;PreflightCountRoute=$preflightRoute;PreflightRequest=$preflightRequest;PreflightRequestJSON=$preflightRequestJson;PreflightResponse=$preflightResponse;PreflightMeasuredAt=$preflightMeasuredAt
        TemplateReserveTokens=$reserve;SafetyMarginTokens=$safety;RequiredContextTokens=$plan.RequiredTokens
        QualifiedContextTiers=@($plan.SupportedContextTiers);ApiContextTokens=$Runtime.ApiContextTokens;ApiIdentityVerifiedAt=$Runtime.ApiIdentityVerifiedAt
        ActualPromptTokens=$actualPrompt;PromptCountParityPassed=[bool]$promptCountParityPassed;RequestedMaxTokens=$scene.MaxTokens;CompletionTokens=$completion;ContextFitConfirmed=[bool]$actualFit
        Request=$body;RequestJSON=$requestJson;RequestSHA256=$requestSha;RequestContractSHA256=$requestSha;Response=$response
        TemplateIdentitySHA256=$templateIdentity
        RuntimeBuildInfo=$runtimeBuildInfo;RuntimeBuildInfoSHA256=$runtimeBuildInfoSha
        RuntimeArguments=$runtimeArguments;RuntimeEnvironment=$runtimeEnvironment
        RendererMode=$rendererMode;JinjaEnabled=$jinjaEnabled;ChatTemplateOverride=$chatTemplateOverride
        TemplateDeterminismStatus=$templateDeterminism
        PromptInputFingerprintSHA256=$promptFingerprint;RenderContractSHA256=$renderContract
        RenderedPromptSHA256=$null;RenderedPromptHashAvailable=$false
        VisibleOutput=$visible;ReasoningContent=$trace;ReasoningSource=$(if($trace){'API message reasoning_content field'}else{'NotPresent'})
        FinishReason=$finish;Status=$status;Warnings=@($warnings.ToArray());StartedAt=$start.ToString('o');CompletedAt=(Get-Date).ToString('o')
        DurationSeconds=[math]::Round($generationSeconds,2);ThermalPacing=$pacingDecision;PacingWait=$pacingWait;RunnerSHA256=$script:ECRunnerHash;HumanReview='Pending';CreatedAt=(Get-Date).ToString('o')
    }
    return (Save-ECRunRecord -Record $record)
}
function Invoke-ECQwenPhase {
    param([string]$Phase)
    $state=Get-ECState
    $queued=@($state.Jobs|Where-Object {$_.Phase -eq $Phase -and $_.Status -eq 'Queued'}|Sort-Object SceneId,PresetId,Repetition)
    if($Phase -eq 'QWEN_PILOT_Q36' -and $queued.Count -gt 0){
        $pilotModel=Get-ECQwenDefinition -ModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL'
        $queued=@(Get-ECQwenOrderedPilotJobs -Jobs $queued -Model $pilotModel -PilotDefinition $script:ECManifest.QwenPilot)
    }
    if($queued.Count -eq 0){Write-Host ('No queued Qwen jobs in '+$Phase+'.') -ForegroundColor Yellow;return}
    $models=@($queued|Select-Object -ExpandProperty ModelId -Unique)
    foreach($modelId in $models){
        $modelJobs=@($queued|Where-Object {$_.ModelId -eq $modelId})
        try{$runtime=Get-ECQwenRuntimeInfo -ModelId $modelId}catch{
            $failure=$_.Exception.Message
            $live=Get-ECState
            foreach($original in $modelJobs){
                $job=@($live.Jobs|Where-Object {$_.JobId -eq $original.JobId})|Select-Object -First 1
                if($null -ne $job -and $job.Status -eq 'Queued'){
                    $job.Status='HeldForRepair';$job.LastError=$failure
                    $job.HoldReason='Shared Qwen model/runtime gate failure before generation; this model lane is held.'
                    $job.CompletedAt=(Get-Date).ToString('o')
                    $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;Status='HeldForRepair';FailureScope='SharedRuntime';Error=$failure;CompletedAt=$job.CompletedAt;GenerationDispatched=$false})
                }
            }
            Save-ECCampaignState -State $live
            Write-Host ('Held all queued jobs for '+$modelId+'; Qwen runtime definition/gate failed before generation: '+$failure) -ForegroundColor Red
            continue
        }
        $ceiling=Start-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace -MaximumPerformancePercent ([int]$script:ECManifest.ExecutionPolicy.ProcessorMaximumPerformanceCeilingPercent)
        $previousRunId=''
        if(Test-Path -LiteralPath $runtime.StatePath -PathType Leaf){
            try{$previousRunId=[string](Get-Content -LiteralPath $runtime.StatePath -Raw -Encoding UTF8|ConvertFrom-Json).RunId}catch{}
        }
        try{
            try{
                Assert-ECNoKoboldRuntime
                $runtime=Start-ECQwenRuntime -Runtime $runtime -ContextTokens ([int]$runtime.Context)
            }catch{
                $startupFailure=$_.Exception.Message
                $live=Get-ECState
                foreach($original in $modelJobs){
                    $job=@($live.Jobs|Where-Object {$_.JobId -eq $original.JobId})|Select-Object -First 1
                    if($null -ne $job -and $job.Status -eq 'Queued'){
                        $job.Status='HeldForRepair';$job.LastError=$startupFailure
                        $job.HoldReason='Shared Qwen runtime startup/API identity/context verification failed; all jobs for this model are held.'
                        $job.CompletedAt=(Get-Date).ToString('o')
                        $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;Status='HeldForRepair';FailureScope='SharedRuntime';Error=$startupFailure;CompletedAt=$job.CompletedAt;GenerationDispatched=$false})
                    }
                }
                Save-ECCampaignState -State $live
                Write-Host ('Held all queued jobs for '+$modelId+' after runtime startup verification failed: '+$startupFailure) -ForegroundColor Red
                continue
            }
            foreach($original in $modelJobs){
                $live=Get-ECState
                $job=@($live.Jobs|Where-Object {$_.JobId -eq $original.JobId})|Select-Object -First 1
                if($null -eq $job -or $job.Status -ne 'Queued'){continue}
                $job.Status='Running';$job.Attempts=[int]$job.Attempts+1;$job.StartedAt=(Get-Date).ToString('o');Save-ECCampaignState -State $live
                try{
                    $sceneInfo=Get-ECScene -SceneId ([string]$job.SceneId)
                    $record=Invoke-ECQwenJob -Runtime $runtime -Job $job -SceneInfo $sceneInfo
                    $job.RunId=$record.RunId;$job.EvidencePath=$record.EvidencePath;$job.CompletedAt=$record.CompletedAt
                    if($record.Status -eq 'Completed'){$job.Status='Completed'}else{$job.Status='CompletedWithWarnings';$job.LastError=($record.Warnings -join '; ')}
                    $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;RunId=$job.RunId;Status=$job.Status;EvidencePath=$job.EvidencePath;CompletedAt=$job.CompletedAt;Error=$job.LastError})
                    Save-ECCampaignState -State $live
                    if($job.Status -eq 'CompletedWithWarnings'){
                        $warningScope='Scene'
                        if([string]$runtime.Kind -eq 'Qwen36' -and [bool]$record.PromptCountParityPassed){$warningScope='Job'}
                        $targets=Get-ECQwenHoldTargets -Jobs $live.Jobs -ModelId $modelId -SceneId ([string]$job.SceneId) -FailureScope $warningScope
                        foreach($sibling in $targets){$sibling.Status='HeldForRepair';$sibling.HoldReason=$(if($warningScope -eq 'Scene'){'Same-scene rendered-prompt preflight/parity failure; all four conditions for this scene are held.'}else{'This individual request completed with warnings; independent scene and preset lanes remain eligible.'})}
                        if($targets.Count -gt 0){Save-ECCampaignState -State $live}
                    }
                }catch{
                    $job.Status='HeldForRepair';$job.LastError=$_.Exception.Message;$job.CompletedAt=(Get-Date).ToString('o')
                    $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;Status='HeldForRepair';Error=$job.LastError;CompletedAt=$job.CompletedAt})
                    $failureScope='Scene'
                    if([string]$runtime.Kind -eq 'Qwen36'){$failureScope=Get-ECQwenFailureScope -Message $job.LastError}
                    $targets=Get-ECQwenHoldTargets -Jobs $live.Jobs -ModelId $modelId -SceneId ([string]$job.SceneId) -FailureScope $failureScope
                    foreach($dependent in $targets){
                        $dependent.Status='HeldForRepair'
                        if($failureScope -eq 'SharedRuntime'){$dependent.HoldReason='Shared Qwen runtime identity/context/ownership failure; all queued jobs for this model are held.'}
                        else{$dependent.HoldReason='Scene-local context/tokenizer/prompt/transport failure; unrelated scenes remain queued.'}
                    }
                    Save-ECCampaignState -State $live
                    Write-Host ('Held '+$job.LaneId+': '+$job.LastError) -ForegroundColor Red
                }
            }
        }finally{
            $newRunId=''
            $newPid=0
            if(Test-Path -LiteralPath $runtime.StatePath -PathType Leaf){
                try{$liveState=Get-Content -LiteralPath $runtime.StatePath -Raw -Encoding UTF8|ConvertFrom-Json;$newRunId=[string]$liveState.RunId;$newPid=[int]$liveState.ProcessId}catch{}
            }
            if($newPid -gt 0 -and $newRunId -ne $previousRunId){
                try{Stop-ECQwenRuntime -Runtime $runtime|Out-Null}catch{Write-Host ('CRITICAL: new Qwen run unload/stop cleanup not confirmed; owner state retained for recovery. '+$_.Exception.Message) -ForegroundColor Red}
            }
            try{$restore=Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace;Write-Host ('Processor ceiling restore: '+$restore.Status+' | '+$restore.Message) -ForegroundColor Green}
            catch{Write-Host ('CRITICAL: exact processor ceiling restore failed; recovery journal preserved: '+$_.Exception.Message) -ForegroundColor Red;throw}
        }
    }
}
function Release-ECQwenFullQueue {
    param([string]$ModelId,[string]$ReleaseUnit='')
    if($ModelId -like 'Qwen3.6*'){
        if([string]::IsNullOrWhiteSpace($ReleaseUnit)){
            $ReleaseUnit=Read-Host 'Release unit: BASELINE:BM-CHRON-001, BASELINE:BM-SYNTH-001, BASELINE:BM-WRITE-001, BASELINE:BM-SEMANTIC-001, PRESET-A, PRESET-B, or PRESET-C'
        }
        Release-ECQwen36PilotUnit -ReleaseUnit $ReleaseUnit
        return
    }
    $state=Get-ECState
    $model=Get-ECQwenDefinition -ModelId $ModelId
    $phase='QWEN_PILOT_Q4';if($ModelId -like 'Qwen3.6*'){$phase='QWEN_PILOT_Q36'}
    $pilot=@($state.Jobs|Where-Object {$_.Phase -eq $phase -and $_.Status -in @('Completed','CompletedWithWarnings')})
    if($pilot.Count -ne 7 -or @($pilot|Where-Object {$_.Status -ne 'Completed'}).Count -gt 0){throw 'All seven pilot jobs must complete without warnings before release.'}
    if(@($pilot|Where-Object {$_.ReviewStatus -ne 'APPROVE'}).Count -gt 0){throw 'Each of the seven pilot outputs must be individually reviewed and marked APPROVE in the review menu before full-queue release.'}
    $answer=Read-Host ('Review all seven pilot outputs for '+$ModelId+' and type APPROVE to create the 48-run matrix')
    if($answer -cne 'APPROVE'){Write-Host 'Full queue remains unreleased.' -ForegroundColor Yellow;return}
    if($null -eq $state.PilotReviews.PSObject.Properties[$ModelId]){$state.PilotReviews|Add-Member -NotePropertyName $ModelId -NotePropertyValue ([pscustomobject]@{Decision='APPROVE';ReviewedAt=(Get-Date).ToString('o');Reviewer='Local operator'})}
    else{$state.PilotReviews.$ModelId.Decision='APPROVE';$state.PilotReviews.$ModelId.ReviewedAt=(Get-Date).ToString('o')}
    $reuseCount=0
    foreach($scene in @($script:ECManifest.QwenScenes)){
        $pilotJob=@($pilot|Where-Object {$_.SceneId -eq $scene.BenchmarkId -and $_.LaneType -eq 'PilotBaseline'})|Select-Object -First 1
        $reuse=$null
        if($pilotJob -and (Test-Path -LiteralPath $pilotJob.EvidencePath -PathType Leaf)){
            $rec=Get-Content -LiteralPath $pilotJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
            $expectedRuntimeHash='';$expectedModelHash=''
            if($ModelId -like 'Qwen3.6*'){$gate=Get-Content -LiteralPath (Join-Path $script:ECWorkspace 'Launcher\State\Qwen36RustingStrata189Gate.json') -Raw -Encoding UTF8|ConvertFrom-Json;$expectedRuntimeHash=$gate.RuntimeSha256;$expectedModelHash=$gate.ModelSha256}
            else{$gate=Get-Content -LiteralPath (Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataGate.json') -Raw -Encoding UTF8|ConvertFrom-Json;$expectedRuntimeHash=$gate.Runtime.Sha256;$expectedModelHash=$gate.FirstShard.Sha256}
            $sceneNow=Get-ECScene -SceneId $scene.BenchmarkId
            $expectedPromptHash=Get-ECHashText -Text (([string]$sceneNow.Scene.SystemPrompt)+[Environment]::NewLine+[string]$sceneNow.Scene.UserPrompt)
            $expectedParameters=ConvertTo-ECJson -Object $model.BaselinePreset.Parameters
            $actualParameters=ConvertTo-ECJson -Object $rec.PresetParameters
            $exact=($rec.ModelId -eq $ModelId -and $rec.RuntimeSHA256 -eq $expectedRuntimeHash -and $rec.ModelSHA256 -eq $expectedModelHash -and $rec.SceneSHA256 -eq $sceneNow.SHA256 -and $rec.PromptSHA256 -eq $expectedPromptHash -and $rec.ContextTokens -eq 4096 -and $rec.RequestedMaxTokens -eq $scene.MaxTokens -and $rec.PresetId -eq $model.BaselinePreset.Id -and $actualParameters -eq $expectedParameters -and $rec.RunnerSHA256 -eq $script:ECRunnerHash -and $rec.FinishReason -eq 'stop' -and $rec.ContextFitConfirmed -eq $true -and -not [string]::IsNullOrWhiteSpace([string]$rec.ApiModelId) -and [string]$rec.Status -eq 'Completed')
            if($exact){$reuse=$rec}
        }
        $conditions=@([pscustomobject]@{Id=$model.BaselinePreset.Id;Parameters=$model.BaselinePreset.Parameters})+@($model.CompoundPresets)
        foreach($condition in $conditions){for($rep=1;$rep -le 3;$rep++){
            $job=New-ECJob -Phase $(if($ModelId -like 'Qwen3.6*'){'QWEN_FULL_Q36'}else{'QWEN_FULL_Q4'}) -ModelId $ModelId -SceneId $scene.BenchmarkId -PresetId $condition.Id -Parameters $condition.Parameters -Repetition $rep -LaneType 'FullMatrix'
            if($condition.Id -eq $model.BaselinePreset.Id -and $rep -eq 1 -and $null -ne $reuse){$job.Status='Completed';$job.RunId=$reuse.RunId;$job.EvidencePath=$reuse.EvidencePath;$job.ReuseFromPilotRunId=$reuse.RunId;$job.CompletedAt=(Get-Date).ToString('o');$job.HoldReason='Pilot baseline reused after exact model/runtime/scene/context/output/preset/runner checks.';$reuseCount++}
            $state.Jobs=@($state.Jobs)+@($job)
        }}
    }
    Save-ECCampaignState -State $state
    Write-Host ('Full Qwen matrix released. 48 cells; reused '+$reuseCount+' pilot baseline runs; additional generation count='+(48-$reuseCount)+'.') -ForegroundColor Green
}
function Invoke-ECLegacyCore {
    $state=Get-ECState
    $pending=@($state.Jobs|Where-Object {$_.Phase -eq 'LEGACY_CORE' -and $_.Status -eq 'Queued'})
    if($pending.Count -eq 0){Write-Host 'No queued legacy core jobs.' -ForegroundColor Yellow;return}
    Invoke-ECLegacyPhase -Phase 'LEGACY_CORE'
}
function Release-ECNemotronConditional {
    $state=Get-ECState
    $core=@($state.Jobs|Where-Object {$_.Phase -eq 'LEGACY_CORE' -and $_.ModelId -eq 'Nemotron-3-Nano-4B' -and $_.SceneId -eq 'BM-CHRON-001'})
    if($core.Count -ne 6 -or @($core|Where-Object {$_.Status -ne 'Completed' -or $_.ReviewStatus -ne 'APPROVE'}).Count -gt 0){throw 'All six Nemotron N1/N4 core outputs must complete and be individually reviewed APPROVE before conditional release.'}
    $n4=@($core|Where-Object {$_.PresetId -eq 'NEMO-N4-SPECB'})
    $n1=@($core|Where-Object {$_.PresetId -eq 'NEMO-N1-BASE'})
    if($n4.Count -ne 3 -or $n1.Count -ne 3){throw 'Expected three official N1 baseline and three N4 candidate core results.'}
    $jobs=@($state.Jobs|Where-Object {$_.Phase -eq 'NEMOTRON_CONDITIONAL' -and $_.Status -eq 'HeldForReview'})
    if($jobs.Count -ne 6){throw 'Conditional Nemotron batch not found or already released.'}
    $rationale=Read-Host 'Record why N4 is repeatably better than official N1 without a hard provenance/constraint failure'
    if([string]::IsNullOrWhiteSpace($rationale)){throw 'A human comparison rationale is required; conditional lane remains held.'}
    $answer=Read-Host 'Type RELEASE-NEMOTRON-CONDITIONAL to release six one-factor follow-ups'
    if($answer -cne 'RELEASE-NEMOTRON-CONDITIONAL'){return}
    foreach($job in $jobs){$job.Status='Queued';$job.HoldReason='Human-reviewed repeatable N4 advantage; rationale='+$rationale}
    if($null -eq $state.PSObject.Properties['ConditionalReleaseNotes']){$state|Add-Member -NotePropertyName ConditionalReleaseNotes -NotePropertyValue ([pscustomobject]@{})}
    $state.ConditionalReleaseNotes|Add-Member -NotePropertyName Nemotron -NotePropertyValue ([pscustomobject]@{Rationale=$rationale;ReleasedAt=(Get-Date).ToString('o');CoreRunIds=@($core|ForEach-Object {$_.RunId})}) -Force
    Save-ECCampaignState -State $state
}
function Release-ECWinnerCrossValidation {
    param([ValidateSet('Gemma-4-26B-A4B','Phi-4-mini-instruct')][string]$ModelId,[string]$WinnerPresetId)
    $model=Get-ECModelDefinition -ModelId $ModelId
    $allowed=@($model.PrimaryConditions|ForEach-Object {$_.Id})
    if($allowed -notcontains $WinnerPresetId){throw 'Selected winner is not one of the tested primary conditions.'}
    $stateBefore=Get-ECState
    $primary=@($stateBefore.Jobs|Where-Object {$_.ModelId -eq $ModelId -and $_.SceneId -eq $model.PrimaryScene})
    if($primary.Count -eq 0 -or @($primary|Where-Object {$_.Status -ne 'Completed' -or $_.ReviewStatus -ne 'APPROVE'}).Count -gt 0){throw 'Every primary-ladder output must complete and be individually reviewed APPROVE before selecting the winner.'}
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.ModelId -eq $ModelId -and $_.LaneType -eq 'WinnerCrossValidation' -and $_.Status -eq 'HeldForReview'})
    if($jobs.Count -ne 3){throw 'Expected exactly three held winner cross-validation requests.'}
    $winner=@($model.PrimaryConditions|Where-Object {$_.Id -eq $WinnerPresetId})|Select-Object -First 1
    foreach($job in $jobs){$job.PresetId=$WinnerPresetId;$job.Parameters=$winner.Parameters;$job.JobId=$job.Phase+'|'+$job.ModelId+'|'+$job.SceneId+'|'+$WinnerPresetId+'|R'+$job.Repetition;$job.Status='Queued';$job.HoldReason='Released after human winner selection: '+$WinnerPresetId}
    $state.WinnerSelections|Add-Member -NotePropertyName $ModelId -NotePropertyValue ([pscustomobject]@{WinnerPresetId=$WinnerPresetId;SelectedAt=(Get-Date).ToString('o')}) -Force
    Save-ECCampaignState -State $state
}
function Set-ECJobReview {
    param([string]$RunId,[ValidateSet('APPROVE','HOLD','REJECT')][string]$Decision,[string]$Comment='')
    $state=Get-ECState
    $job=@($state.Jobs|Where-Object {$_.RunId -eq $RunId})|Select-Object -First 1
    if($null -eq $job -or -not(Test-Path -LiteralPath $job.EvidencePath -PathType Leaf)){throw 'RunId/evidence file not found in campaign index.'}
    if([string]$job.Phase -eq 'BM_DISTILL_PACKET' -and $Decision -eq 'APPROVE'){
        $packet=Get-Content -LiteralPath $job.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
        if([string]$job.Status -ne 'Completed' -or $null -eq $packet.ComponentPacketValidation -or $packet.ComponentPacketValidation.Passed -ne $true){throw 'Packet approval requires completed generation and deterministic PASS.'}
        if([string]::IsNullOrWhiteSpace($Comment)){throw 'Human semantic-review comment is required for BM-DISTILL packet approval.'}
    }
    $reviewedAt=Get-Date
    $review=[pscustomobject]@{RunId=$RunId;Decision=$Decision;Comment=$Comment;ReviewedAt=$reviewedAt.ToString('o');Reviewer='Local operator'}
    $reviewPath=Join-Path $script:ECReviewRoot ($RunId+'.review.'+$reviewedAt.ToString('yyyyMMdd_HHmmss_fff')+'.json')
    Write-ECJson -Object $review -Path $reviewPath -NoOverwrite
    if($null -eq $job.PSObject.Properties['ReviewHistory']){$job|Add-Member -NotePropertyName ReviewHistory -NotePropertyValue @()}
    $job.ReviewHistory=@($job.ReviewHistory)+@($review)
    $job.ReviewStatus=$Decision;$job.ReviewPath=$reviewPath
    Save-ECCampaignState -State $state
}
function Resume-ECInterruptedJobs {
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.Status -eq 'Interrupted'})
    if($jobs.Count -eq 0){Write-Host 'No interrupted campaign jobs.' -ForegroundColor Yellow;return}
    $answer=Read-Host ('After checking the previous attempt/evidence, type RESUME to requeue '+$jobs.Count+' interrupted jobs')
    if($answer -cne 'RESUME'){return}
    foreach($job in $jobs){$job.Status='Queued';$job.HoldReason='Explicit RESUME after process interruption; previous attempt remains in AttemptHistory.'}
    Save-ECCampaignState -State $state
}
function Resume-ECHeldLane {
    param([string]$ModelId,[string]$SceneId)
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.ModelId -eq $ModelId -and $_.SceneId -eq $SceneId -and $_.Status -eq 'HeldForRepair'})
    if($jobs.Count -eq 0){Write-Host 'No held jobs found for that model/scene.' -ForegroundColor Yellow;return}
    $answer=Read-Host ('After repairing the cause and reviewing prior evidence, type RESUME to release '+$jobs.Count+' held jobs')
    if($answer -cne 'RESUME'){return}
    foreach($job in $jobs){$job.Status='Queued';$job.HoldReason='Manually resumed after repair; prior attempts remain in AttemptHistory.'}
    Save-ECCampaignState -State $state
}
function Invoke-ECQwen4TechnicalQualification {
    Assert-ECNoKoboldRuntime
    $ceiling=Start-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace -MaximumPerformancePercent ([int]$script:ECManifest.ExecutionPolicy.ProcessorMaximumPerformanceCeilingPercent)
    try{
        $model=Get-ECQwenDefinition -ModelId 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS'
        $life=Join-Path $script:ECQwenModuleRoot 'Qwen4RustingStrataLifecycle.ps1'
        if(-not(Test-Path -LiteralPath $life -PathType Leaf)){throw 'Qwen4 lifecycle adapter is missing.'}
        . $life
        $gatePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataGate.json'
        $statePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataServer.json'
        $null=Invoke-Qwen4TechnicalQualification -WorkspaceRoot $script:ECWorkspace -ModelDefinition $model -GatePath $gatePath -StatePath $statePath -RunRoot $script:ECRunRoot
        $state=Get-ECState
        foreach($job in @($state.Jobs|Where-Object {$_.Phase -eq 'QWEN_PILOT_Q4' -and $_.Status -eq 'HeldForRepair'})){$job.Status='Queued';$job.HoldReason='Technical Qwen4 exact-input/runtime/API/unload/stop qualification passed.'}
        Save-ECCampaignState -State $state
        Write-Host 'Qwen4 cleared for its seven-request semantic pilot only.' -ForegroundColor Green
    }finally{
        $restore=Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace
        Write-Host ('Qwen4 technical qualification processor ceiling restore: '+$restore.Status+' | '+$restore.Message) -ForegroundColor Green
    }
}
function Show-ECCampaignStatus {
    $state=Get-ECState
    Write-Host ''
    Write-Host 'INTEGRATED EXECUTION CAMPAIGN v0.5' -ForegroundColor Cyan
    Write-Host ('Manifest SHA-256: '+$script:ECManifestHash) -ForegroundColor DarkGray
    foreach($group in @($state.Jobs|Group-Object Phase)){
        $counts=@($group.Group|Group-Object Status|ForEach-Object {$_.Name+'='+$_.Count}) -join ', '
        Write-Host ($group.Name+': '+$counts)
    }
    Write-Host 'Qwen pilot reviews:'
    foreach($model in @($script:ECManifest.QwenModels)){
        $decision=Get-ECProperty -Object $state.PilotReviews -Name ([string]$model.ModelId) -Default $null
        $text='PENDING';if($null -ne $decision){$text=[string]$decision.Decision}
        Write-Host ('  '+$model.ModelId+': '+$text)
    }
    Write-Host ''
}
function Export-ECReviewPacket {
    $state=Get-ECState
    $records=@()
    foreach($job in @($state.Jobs|Where-Object {$_.EvidencePath -and (Test-Path -LiteralPath $_.EvidencePath -PathType Leaf)})){
        $run=Get-Content -LiteralPath $job.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
        $records+=@([pscustomobject]@{JobId=$job.JobId;RunId=$job.RunId;Phase=$job.Phase;ModelId=$job.ModelId;SceneId=$job.SceneId;PresetId=$job.PresetId;Repetition=$job.Repetition;Status=$job.Status;EvidencePath=$job.EvidencePath;VisibleOutput=$run.VisibleOutput;ReasoningContent=$run.ReasoningContent;Warnings=$run.Warnings})
    }
    $packet=[pscustomobject]@{CampaignId=$state.CampaignId;CreatedAt=(Get-Date).ToString('o');ManifestSHA256=$script:ECManifestHash;RunnerSHA256=$script:ECRunnerHash;PilotReviews=$state.PilotReviews;WinnerSelections=$state.WinnerSelections;ComponentReviews=(Get-ECProperty -Object $state -Name 'ComponentReviews' -Default $null);Runs=$records}
    $path=Join-Path $script:ECReviewRoot ('CampaignReview_'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.json')
    Write-ECJson -Object $packet -Path $path -NoOverwrite
    Write-Host ('Review packet created: '+$path) -ForegroundColor Green
    Start-Process -FilePath 'explorer.exe' -ArgumentList ('"'+$script:ECReviewRoot+'"')|Out-Null
}
function Get-ECRouteFixtureResult {
    param([ValidateSet('A','B')][string]$Scenario)
    $safety=512;$auditWindow=12288;$auditMaxOutput=768
    if($Scenario -eq 'A'){
        $inputTokens=11300;$requestedOutputTokens=640;$required=$inputTokens+$requestedOutputTokens+$safety
        $distillInput=11300;$distillMaxOutput=3072;$distillWindow=16384;$distillRequired=$distillInput+$distillMaxOutput+$safety
        $passed=($required -gt $auditWindow) -and ($distillRequired -le $distillWindow) -and ($requestedOutputTokens -le $auditMaxOutput)
        return [pscustomobject]@{Scenario='A';InputTokens=$inputTokens;RequestedOutputTokens=$requestedOutputTokens;SafetyMarginTokens=$safety;AuditContextWindow=$auditWindow;AuditRequiredTokens=$required;DirectAuditFits=$false;DistillerInputTokens=$distillInput;DistillerMaxOutputTokens=$distillMaxOutput;DistillerContextWindow=$distillWindow;DistillerRequiredTokens=$distillRequired;DistillerFits=($distillRequired -le $distillWindow);Route=@('DISTILL-4B','AUDIT-26B');Qualification='SyntheticOnly';Passed=[bool]$passed;Note='The distilled packet must be recounted before AUDIT-26B; no token count is assumed for its output.'}
    }
    $inputTokens=5500;$requestedOutputTokens=640;$required=$inputTokens+$requestedOutputTokens+$safety;$fits=$required -le $auditWindow
    return [pscustomobject]@{Scenario='B';InputTokens=$inputTokens;RequestedOutputTokens=$requestedOutputTokens;SafetyMarginTokens=$safety;AuditContextWindow=$auditWindow;AuditRequiredTokens=$required;DirectAuditFits=[bool]$fits;Route=@('AUDIT-26B');Qualification='SyntheticOnly';Passed=[bool]$fits;Note='Direct qualified auditor route; no distiller or writer is added.'}
}
function Invoke-ECRouteFixturePhase {
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.Phase -eq 'BM_ROUTE_FIXTURE' -and $_.Status -eq 'Queued'})
    if($jobs.Count -eq 0){Write-Host 'No queued BM-ROUTE-001 synthetic fixtures.' -ForegroundColor Yellow;return}
    $sceneInfo=Get-ECScene -SceneId 'BM-ROUTE-001'
    foreach($original in $jobs){
        $live=Get-ECState;$job=@($live.Jobs|Where-Object {$_.JobId -eq $original.JobId})|Select-Object -First 1
        if($null -eq $job -or $job.Status -ne 'Queued'){continue}
        $job.Status='Running';$job.Attempts=[int]$job.Attempts+1;$job.StartedAt=(Get-Date).ToString('o');Save-ECCampaignState -State $live
        try{
            $route=Get-ECRouteFixtureResult -Scenario ([string]$job.Parameters.Scenario)
            $runId=(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
            $record=[pscustomobject]@{SchemaVersion=1;RunId=$runId;CampaignId=$script:ECManifest.CampaignId;Phase=$job.Phase;ComponentId=$job.ComponentId;ExecutionKind='DeterministicFixture';GenerativeCalls=0;LaneId=$job.LaneId;LaneType=$job.LaneType;ModelId='DeterministicController';RuntimeId='None';SceneId=$job.SceneId;ScenePath=$sceneInfo.Path;SceneSHA256=$sceneInfo.SHA256;PresetId=$job.PresetId;Scenario=[string]$job.Parameters.Scenario;RouteEvidence=$route;SourceVersion=[string]$sceneInfo.Scene.SourceVersion;Status=$(if($route.Passed){'Completed'}else{'CompletedWithWarnings'});SyntheticOnly=$true;RoleQualificationChanged=$false;SemanticStatus='PENDING_HUMAN_REVIEW';StartedAt=$job.StartedAt;CompletedAt=(Get-Date).ToString('o');HumanReview='Pending';RunnerSHA256=$script:ECRunnerHash;CreatedAt=(Get-Date).ToString('o')}
            $saved=Save-ECRunRecord -Record $record
            $job.RunId=$saved.RunId;$job.EvidencePath=$saved.EvidencePath;$job.CompletedAt=$saved.CompletedAt;$job.Status=$saved.Status
            $job.LastError=$(if($saved.Status -eq 'Completed'){''}else{'Synthetic route fixture failed.'})
            $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;RunId=$job.RunId;Status=$job.Status;EvidencePath=$job.EvidencePath;CompletedAt=$job.CompletedAt;Error=$job.LastError})
            Save-ECCampaignState -State $live
        }catch{$job.Status='HeldForRepair';$job.LastError=$_.Exception.Message;$job.CompletedAt=(Get-Date).ToString('o');Save-ECCampaignState -State $live}
    }
}
function Invoke-ECComponentPilots {
    param([switch]$RunTrack,[switch]$RunRoute)
    if($RunTrack){Invoke-ECLegacyPhase -Phase 'BM_TRACK_PILOT'}
    if($RunRoute){Invoke-ECRouteFixturePhase}
}
function Release-ECComponentDistillCandidate {
    param([ValidateSet('Phi-4-mini-instruct','Nemotron-3-Nano-4B')][string]$ModelId,[Parameter(Mandatory=$true)][string]$Rationale)
    if([string]::IsNullOrWhiteSpace($Rationale)){throw 'A human selection rationale is required.'}
    $state=Get-ECState
    $trackAll=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-TRACK-001' -and $_.SceneId -eq 'BM-TRACK-001'})
    if($trackAll.Count -ne 2 -or @($trackAll|Where-Object {$_.Status -notin @('Completed','CompletedWithWarnings') -or $_.ReviewStatus -eq 'Pending'}).Count -gt 0){throw 'Both TRACK candidates must complete and receive individual review before helper selection.'}
    $track=@($trackAll|Where-Object {$_.ModelId -eq $ModelId -and $_.Status -eq 'Completed' -and $_.ReviewStatus -eq 'APPROVE'})
    if($track.Count -ne 1){throw 'Selected helper must pass BM-TRACK and receive APPROVE.'}
    $role=Get-ECModelDefinition -ModelId $ModelId
    $roleEvidence=@($state.Jobs|Where-Object {$_.Phase -eq 'LEGACY_CORE' -and $_.ModelId -eq $ModelId -and $_.SceneId -eq [string]$role.PrimaryScene -and $_.Status -eq 'Completed' -and $_.ReviewStatus -eq 'APPROVE' -and $_.EvidencePath -and (Test-Path -LiteralPath $_.EvidencePath -PathType Leaf)})
    if($roleEvidence.Count -lt 1){throw ('Human-approved v0.5 primary-scene role evidence is required before selecting '+$ModelId+' as the distiller.')}
    $packetJobs=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_PACKET'})
    if($packetJobs.Count -ne 2){throw 'Expected exactly two held candidate packet lanes.'}
    $selected=@($packetJobs|Where-Object {$_.ModelId -eq $ModelId -and $_.Status -eq 'HeldForReview'})
    if($selected.Count -ne 1){throw 'Selected distiller is missing, already released, or not independently held.'}
    foreach($job in $packetJobs){if($job.ModelId -eq $ModelId){$job.Status='Queued';$job.HoldReason='Selected after BM-TRACK-001 human approval: '+$Rationale}else{$job.HoldReason='Not selected for BM-DISTILL-001; remains held. '+$Rationale}}
    if($null -eq $state.PSObject.Properties['ComponentReviews']){$state|Add-Member -NotePropertyName ComponentReviews -NotePropertyValue ([pscustomobject]@{})}
    $state.ComponentReviews|Add-Member -NotePropertyName BM_DISTILL_HELPER -NotePropertyValue ([pscustomobject]@{ModelId=$ModelId;Rationale=$Rationale;SelectedAt=(Get-Date).ToString('o')}) -Force
    Save-ECCampaignState -State $state
}
function Release-ECComponentDistillContinuation {
    $state=Get-ECState
    $reviews=Get-ECProperty -Object $state -Name 'ComponentReviews' -Default $null
    $selection=Get-ECProperty -Object $reviews -Name 'BM_DISTILL_HELPER' -Default $null
    if($null -eq $selection){throw 'No human-selected BM-DISTILL helper exists.'}
    $modelId=[string]$selection.ModelId
    $packetJob=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_PACKET' -and $_.ModelId -eq $modelId})|Select-Object -First 1
    if($null -eq $packetJob -or $packetJob.Status -ne 'Completed' -or $packetJob.ReviewStatus -ne 'APPROVE'){throw 'Selected packet must complete and receive APPROVE after deterministic and semantic review.'}
    $packet=Get-Content -LiteralPath $packetJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
    if($null -eq $packet.ComponentPacketValidation -or $packet.ComponentPacketValidation.Passed -ne $true){throw 'Selected packet deterministic gate did not pass.'}
    $pair=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_GEMMA_COMPARE'})
    if($pair.Count -ne 2 -or @($pair|Where-Object {$_.Status -ne 'HeldForReview'}).Count -gt 0){throw 'Expected two held direct/assisted Gemma arms.'}
    foreach($job in $pair){
        $job.Status='Queued';$job.DistillerRunId=[string]$packetJob.RunId;$job.DistillerModelId=$modelId
        $job.DistillerEvidencePath=[string]$packetJob.EvidencePath;$job.PacketSHA256=[string]$packet.ComponentPacketSHA256
        $job.HoldReason='Released after deterministic packet PASS and human semantic approval.'
    }
    $reviews|Add-Member -NotePropertyName BM_DISTILL_CONTINUATION_RELEASE -NotePropertyValue ([pscustomobject]@{ModelId=$modelId;PacketRunId=$packetJob.RunId;ReleasedAt=(Get-Date).ToString('o');ReviewPath=$packetJob.ReviewPath}) -Force
    Save-ECCampaignState -State $state
}
function Test-ECDistillPairContextFit {
    Assert-ECNoQwenRuntime
    $state=Get-ECState
    $pair=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_GEMMA_COMPARE' -and $_.Status -eq 'Queued'})
    if($pair.Count -ne 2){throw 'Both paired Gemma arms must be queued together.'}
    $direct=@($pair|Where-Object {$_.PresetId -eq 'GEMMA-DISTILL-DIRECT'})|Select-Object -First 1
    $assisted=@($pair|Where-Object {$_.PresetId -eq 'GEMMA-DISTILL-ASSISTED'})|Select-Object -First 1
    if($null -eq $direct -or $null -eq $assisted){throw 'Direct/assisted Gemma pair is incomplete.'}
    try{
        $model=Get-ECModelDefinition -ModelId 'Gemma-4-26B-A4B'
        $binding=Get-ECModelBinding -Model $model
        if(-not(Start-OrSwitchModel -TargetModelFile ([string]$binding.ModelFile) -Quiet -ContextSizeOverride 3072)){throw 'Runtime Manager could not load Gemma at exact 3072 context.'}
        $active=Get-LocalAIActiveModelContext -WorkspaceRoot $script:ECWorkspace -BaseUrl $script:ECBaseUrl -Port ([int]([uri]$script:ECBaseUrl).Port)
        if(-not [string]::Equals([string]$active.ModelFile,[string]$binding.ModelFile,[StringComparison]::OrdinalIgnoreCase)){throw 'Active Gemma model identity mismatch.'}
        $live=Get-LocalAIKoboldContextLimit -BaseUrl $script:ECBaseUrl
        if([int]$live -ne 3072){throw ('AppliedContextMismatch: expected 3072, found '+$live)}
        $resolved=Get-LocalAIModelGenerationProfile -WorkspaceRoot $script:ECWorkspace -ModelContext $active
        foreach($job in @($direct,$assisted)){
            $sceneInfo=Get-ECDistillContinuationSceneInfo -Job $job
            $plan=Get-ECContextPlan -ModelId ([string]$job.ModelId) -ModelFile ([string]$binding.ModelFile) -Profile $resolved.Profile -SceneInfo $sceneInfo -RequiredContextTokens 3072
            if([int]$plan.ContextTokens -ne 3072 -or [int]$plan.MaxTokens -ne 700){throw 'Exact paired context/output contract is not 3072/700.'}
            $job.ContextTokens=[int]$plan.ContextTokens;$job.ContextPlanHash=[string]$plan.PlanSHA256;$job.PromptTokens=[int]$plan.PromptTokens
        }
        Save-ECCampaignState -State $state
        Write-Host ('Context preflight passed: direct='+$direct.PromptTokens+'; assisted='+$assisted.PromptTokens+'; exact context 3072; output 700.') -ForegroundColor Green
        return $true
    }catch{
        $reason=$_.Exception.Message;$status='HeldForRepair'
        if($reason -match '(?i)ContextFitFailure|NoSafeContext|AppliedContextMismatch'){$status='HeldNoSafeContext'}
        foreach($job in @($direct,$assisted)){$job.Status=$status;$job.HoldReason='Paired comparison not dispatched: '+$reason;$job.CompletedAt=(Get-Date).ToString('o')}
        Save-ECCampaignState -State $state
        Write-Host ('Both comparison arms held; no Gemma generation dispatched. '+$reason) -ForegroundColor Yellow
        return $false
    }
}
function Invoke-ECComponentDistillPacket {Invoke-ECLegacyPhase -Phase 'BM_DISTILL_PACKET'}
function Invoke-ECComponentDistillComparison {
    if(-not(Test-ECDistillPairContextFit)){return}
    Invoke-ECLegacyPhase -Phase 'BM_DISTILL_GEMMA_COMPARE'
    $state=Get-ECState
    $pair=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_GEMMA_COMPARE'})
    $directJob=@($pair|Where-Object {$_.PresetId -eq 'GEMMA-DISTILL-DIRECT'})|Select-Object -First 1
    $assistedJob=@($pair|Where-Object {$_.PresetId -eq 'GEMMA-DISTILL-ASSISTED'})|Select-Object -First 1
    if($null -eq $directJob -or $null -eq $assistedJob -or $directJob.Status -notin @('Completed','CompletedWithWarnings') -or $assistedJob.Status -notin @('Completed','CompletedWithWarnings')){Write-Host 'Paired comparison incomplete; no outcome record created.' -ForegroundColor Yellow;return}
    $helperJob=@($state.Jobs|Where-Object {$_.RunId -eq [string]$directJob.DistillerRunId})|Select-Object -First 1
    if($null -eq $helperJob){throw 'Selected helper job is missing from campaign state.'}
    $helper=Get-Content -LiteralPath $helperJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
    $direct=Get-Content -LiteralPath $directJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
    $assisted=Get-Content -LiteralPath $assistedJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
    $metrics=Get-ECDistillComponentEconomyMetrics -HelperRecord $helper -DirectRecord $direct -AssistedRecord $assisted -ContextTokens 3072 -SafetyMarginTokens ([int]$script:ECManifest.ContextPlanner.SafetyMarginTokens)
    $runId=(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
    $record=[pscustomobject]@{
        SchemaVersion=1;RunId=$runId;CampaignId=$script:ECManifest.CampaignId;Phase='BM_DISTILL_COMPONENT_ECONOMY_OUTCOME'
        ComponentId='BM-DISTILL-001';ExecutionKind='PairedComparison'
        HelperModelId=$helper.ModelId;HelperRunId=$helper.RunId;HelperEvidencePath=$helper.EvidencePath
        DirectModelId=$direct.ModelId;DirectRunId=$direct.RunId;DirectEvidencePath=$direct.EvidencePath
        AssistedModelId=$assisted.ModelId;AssistedRunId=$assisted.RunId;AssistedEvidencePath=$assisted.EvidencePath
        GemmaProfileId=$direct.ModelProfileId;GemmaProfileSHA256=$direct.ModelProfileSHA256
        RuntimeId=$direct.RuntimeId;RuntimeSHA256=$direct.RuntimeSHA256
        SceneId='BM-DISTILL-CONTINUATION-001';SceneSHA256=$direct.SceneSHA256;ContextTokens=3072;RequestedMaxTokens=700
        ComponentEconomy=$metrics;FinalQualityDisposition='PENDING_HUMAN_REVIEW';ContextReliefDisposition=$metrics.ContextReliefDisposition
        WorkloadReliefDisposition='PENDING_HUMAN_REVIEW';ReviewStatus='PENDING_HUMAN_REVIEW'
        HelperOutput=$helper.VisibleOutput;DirectFinalOutput=$direct.VisibleOutput;AssistedFinalOutput=$assisted.VisibleOutput
        DirectDeterministicValidation=$direct.DeterministicFinalValidation;AssistedDeterministicValidation=$assisted.DeterministicFinalValidation
        HumanReview='Pending';RunnerSHA256=$script:ECRunnerHash;CreatedAt=(Get-Date).ToString('o')
    }
    $saved=Save-ECRunRecord -Record $record
    $reviews=Get-ECProperty -Object $state -Name 'ComponentReviews' -Default $null
    if($null -eq $reviews){$state|Add-Member -NotePropertyName ComponentReviews -NotePropertyValue ([pscustomobject]@{});$reviews=$state.ComponentReviews}
    $reviews|Add-Member -NotePropertyName BM_DISTILL_COMPARISON -NotePropertyValue ([pscustomobject]@{RunId=$saved.RunId;EvidencePath=$saved.EvidencePath;CreatedAt=$saved.CreatedAt;ReviewStatus='PENDING_HUMAN_REVIEW'}) -Force
    Save-ECCampaignState -State $state
    Write-Host ('BM-DISTILL paired outcome record: '+$saved.EvidencePath) -ForegroundColor Green
}
function Set-ECDistillOutcomeReview {
    param([string]$ComparisonRunId,
        [ValidateSet('NON_INFERIOR','IMPROVED','REGRESSED','FAILED')][string]$FinalQualityDisposition,
        [ValidateSet('YES','NO')][string]$UncertaintyRetention,
        [ValidateSet('PASS','PARTIAL','FAIL')][string]$HelperWorkCorrectness,
        [ValidateSet('YES','NO')][string]$DownstreamReDerivationRequired,
        [ValidateSet('YES','NO')][string]$DownstreamHelperWorkRepeated,
        [ValidateSet('CONTEXT_RELIEF_WIN','NO_CONTEXT_RELIEF','NOT_MATERIAL','PENDING')][string]$ContextReliefDisposition,
        [ValidateSet('WORKLOAD_RELIEF_WIN','NO_WORKLOAD_RELIEF','PENDING')][string]$WorkloadReliefDisposition,
        [ValidateRange(0,7)][int]$HardObligationCoverage,
        [ValidateRange(0,12)][int]$SourceIdCoverage,
        [ValidateRange(0,100000)][int]$RepairVerificationPromptTokens,
        [ValidateRange(0,100000)][int]$RepairVerificationCompletionTokens,
        [string]$Rationale)
    if([string]::IsNullOrWhiteSpace($Rationale)){throw 'Human outcome-review rationale is required.'}
    $state=Get-ECState
    $reviews=Get-ECProperty -Object $state -Name 'ComponentReviews' -Default $null
    $reference=Get-ECProperty -Object $reviews -Name 'BM_DISTILL_COMPARISON' -Default $null
    if($null -eq $reference -or [string]$reference.RunId -ne $ComparisonRunId -or -not(Test-Path -LiteralPath ([string]$reference.EvidencePath) -PathType Leaf)){throw 'BM-DISTILL comparison evidence identity mismatch.'}
    $comparison=Get-Content -LiteralPath ([string]$reference.EvidencePath) -Raw -Encoding UTF8|ConvertFrom-Json
    $metrics=$comparison.ComponentEconomy;$qualityPass=$FinalQualityDisposition -in @('NON_INFERIOR','IMPROVED')
    if($ContextReliefDisposition -eq 'CONTEXT_RELIEF_WIN' -and ([int]$metrics.DownstreamPromptTokensSaved -le 0 -or -not $qualityPass -or $HardObligationCoverage -ne 7 -or $SourceIdCoverage -ne 12 -or $UncertaintyRetention -ne 'YES')){throw 'CONTEXT_RELIEF_WIN requires positive prompt savings, non-inferior quality and complete obligations/provenance/uncertainties.'}
    if($WorkloadReliefDisposition -eq 'WORKLOAD_RELIEF_WIN' -and (-not $qualityPass -or $HardObligationCoverage -ne 7 -or $SourceIdCoverage -ne 12 -or $UncertaintyRetention -ne 'YES' -or $HelperWorkCorrectness -ne 'PASS' -or $DownstreamReDerivationRequired -ne 'NO' -or $DownstreamHelperWorkRepeated -ne 'NO')){throw 'WORKLOAD_RELIEF_WIN requires correct helper work, no repeat/re-derivation, full coverage and non-inferior quality.'}
    $qualityCost='NO_QUALITY_IMPROVEMENT_AT_ADDITIONAL_COST'
    if($FinalQualityDisposition -eq 'IMPROVED' -and ([int]$metrics.WholeRoutePromptTokensAssisted+[int]$metrics.WholeRouteCompletionTokensAssisted -gt [int]$metrics.WholeRoutePromptTokensDirect+[int]$metrics.WholeRouteCompletionTokensDirect)){$qualityCost='QUALITY_IMPROVEMENT_AT_ADDITIONAL_COST_NOT_EFFICIENCY'}
    $review=[pscustomobject]@{
        SchemaVersion=1;ComparisonRunId=$ComparisonRunId;ReviewedAt=(Get-Date).ToString('o');Reviewer='Local operator'
        FinalQualityDisposition=$FinalQualityDisposition;QualityCostDisposition=$qualityCost
        HardObligationCoverage=[pscustomobject]@{Required=7;Retained=$HardObligationCoverage}
        SourceIdCoverage=[pscustomobject]@{Required=12;Retained=$SourceIdCoverage};UncertaintyRetention=$UncertaintyRetention
        HelperWorkCorrectness=$HelperWorkCorrectness;DownstreamReDerivationRequired=$DownstreamReDerivationRequired
        DownstreamHelperWorkRepeated=$DownstreamHelperWorkRepeated
        RepairVerificationPromptTokens=$RepairVerificationPromptTokens;RepairVerificationCompletionTokens=$RepairVerificationCompletionTokens
        RepairAndVerificationTokens=$RepairVerificationPromptTokens+$RepairVerificationCompletionTokens
        ContextReliefDisposition=$ContextReliefDisposition;WorkloadReliefDisposition=$WorkloadReliefDisposition;Rationale=$Rationale
        WholeRoutePromptTokensDirect=$metrics.WholeRoutePromptTokensDirect
        WholeRoutePromptTokensAssisted=([int]$metrics.WholeRoutePromptTokensAssisted+$RepairVerificationPromptTokens)
        WholeRouteCompletionTokensDirect=$metrics.WholeRouteCompletionTokensDirect
        WholeRouteCompletionTokensAssisted=([int]$metrics.WholeRouteCompletionTokensAssisted+$RepairVerificationCompletionTokens)
    }
    $reviewPath=Join-Path $script:ECReviewRoot ($ComparisonRunId+'.component-economy-review.'+(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'.json')
    Write-ECJson -Object $review -Path $reviewPath -NoOverwrite
    $reviews|Add-Member -NotePropertyName BM_DISTILL_OUTCOME -NotePropertyValue ([pscustomobject]@{ComparisonRunId=$ComparisonRunId;ReviewPath=$reviewPath;FinalQualityDisposition=$FinalQualityDisposition;ContextReliefDisposition=$ContextReliefDisposition;WorkloadReliefDisposition=$WorkloadReliefDisposition;ReviewedAt=$review.ReviewedAt}) -Force
    Save-ECCampaignState -State $state
}

function Test-ECKestrelDirectDefinition {
    param($Definition,$ControlDefinition)
    $errors=New-Object System.Collections.ArrayList
    if([string]$Definition.Id -ne 'Pilot_Kestrel_GemmaDirect_v0170'){[void]$errors.Add('PipelineIdMismatch')}
    if($Definition.BenchmarkOnly -ne $true){[void]$errors.Add('BenchmarkOnlyRequired')}
    if([string]$Definition.ModelBinding -ne 'StageSpecificKoboldCppModels'){[void]$errors.Add('StageSpecificModelBindingRequired')}
    if([string]$Definition.DefaultInputFile -ne [string]$ControlDefinition.DefaultInputFile){[void]$errors.Add('SourceInputMismatch')}
    if((ConvertTo-Json -InputObject $Definition.ReferenceFiles -Depth 20 -Compress) -ne (ConvertTo-Json -InputObject $ControlDefinition.ReferenceFiles -Depth 20 -Compress)){[void]$errors.Add('AuthoritativeReferencesMismatch')}
    if([string]$Definition.CalculationPlanPath -ne [string]$ControlDefinition.CalculationPlanPath){[void]$errors.Add('CalculationPlanMismatch')}
    if(@($Definition.Stages).Count -ne 1){[void]$errors.Add('SingleStageRequired')}
    if(@($ControlDefinition.Stages).Count -lt 1){[void]$errors.Add('ControlFinalStageUnavailable');return [pscustomobject]@{Passed=$false;Errors=@($errors.ToArray())}}
    $controlFinal=@($ControlDefinition.Stages|Where-Object {$_.Id -eq [string]$ControlDefinition.FinalOutputStageId})|Select-Object -First 1
    $stage=@($Definition.Stages|Select-Object -First 1)[0]
    if([string]$Definition.FinalOutputStageId -ne [string]$stage.Id){[void]$errors.Add('FinalStageIdentityMismatch')}
    if([string]$stage.ModelProfileId -ne 'Gemma-4-26B-A4B'){[void]$errors.Add('GemmaProfileMismatch')}
    if([string]$stage.GenerationPreset -ne 'Creative-Exploratory' -or [string]$stage.GenerationPreset -ne [string]$controlFinal.GenerationPreset){[void]$errors.Add('GenerationPresetMismatch')}
    if([int]$stage.MaxTokens -ne 1500 -or [int]$stage.MaxTokens -ne [int]$controlFinal.MaxTokens){[void]$errors.Add('RequestedOutputMismatch')}
    if([int]$stage.MinimumOutputTokens -ne 800 -or [int]$stage.MinimumOutputTokens -ne [int]$controlFinal.MinimumOutputTokens){[void]$errors.Add('MinimumOutputMismatch')}
    if([string]$stage.OutputContract -cne [string]$controlFinal.OutputContract){[void]$errors.Add('FinalOutputContractMismatch')}
    if((ConvertTo-Json -InputObject $stage.OutputValidation -Depth 20 -Compress) -cne (ConvertTo-Json -InputObject $controlFinal.OutputValidation -Depth 20 -Compress)){[void]$errors.Add('FinalOutputValidationMismatch')}
    if([int]$Definition.ContextManager.RuntimeContextTokens -ne 4096){[void]$errors.Add('Exact4096ContextRequired')}
    if([int]$Definition.ContextManager.SafetyMarginTokens -ne 256 -or [int]$Definition.ContextManager.MinimumOutputTokens -ne 800 -or $Definition.ContextManager.NoOutputBudgetReduction -ne $true){[void]$errors.Add('StrictOutputBudgetPolicyMismatch')}
    if([string]$Definition.ContextManager.Mode -ne 'ExactTokenizerPreflight' -or $Definition.ContextManager.ExactTokenizerPreflight -ne $true){[void]$errors.Add('ExactTokenizerPreflightRequired')}
    $template=[string]$stage.UserPromptTemplate
    foreach($required in @('{{input}}','{{reference:kestrel_audit_facts}}','{{verified_calculations}}')){
        if(-not $template.Contains($required)){[void]$errors.Add(('Required source/calculation placeholder missing: '+$required))}
    }
    if($template -match '\{\{stage:|\{\{stage_validation:|\{\{previous_output\}\}'){[void]$errors.Add('PriorModelHandoffForbidden')}
    if([string]$Definition.BenchmarkLogging.DatasetName -ne 'Kestrel_Direct_Single_Gemma_v0170'){[void]$errors.Add('IndependentBenchmarkDatasetRequired')}
    return [pscustomobject]@{Passed=([bool]($errors.Count -eq 0));Errors=@($errors.ToArray())}
}
function Get-ECKestrelDirectReadiness {
    $definitionPath=Join-Path $script:ECWorkspace 'Config\Pipelines\Pilot_Kestrel_GemmaDirect_v0170.json'
    $controlPath=Join-Path $script:ECWorkspace 'Config\Pipelines\Pilot_Kestrel_GemmaControl_v0160.json'
    if(-not(Test-Path -LiteralPath $definitionPath -PathType Leaf)){throw 'Direct Gemma pipeline definition is missing.'}
    if(-not(Test-Path -LiteralPath $controlPath -PathType Leaf)){throw 'Matched Gemma control definition is missing.'}
    $definition=Get-Content -LiteralPath $definitionPath -Raw -Encoding UTF8|ConvertFrom-Json
    $control=Get-Content -LiteralPath $controlPath -Raw -Encoding UTF8|ConvertFrom-Json
    $contract=Test-ECKestrelDirectDefinition -Definition $definition -ControlDefinition $control
    if(-not $contract.Passed){throw ('Direct Gemma pipeline contract mismatch: '+(@($contract.Errors)-join ', '))}
    $inputPath=Join-Path $script:ECWorkspace ([string]$definition.DefaultInputFile)
    $factsPath=Join-Path $script:ECWorkspace ([string]$definition.ReferenceFiles.kestrel_audit_facts)
    $planPath=Join-Path $script:ECWorkspace ([string]$definition.CalculationPlanPath)
    foreach($required in @($inputPath,$factsPath,$planPath)){
        if(-not(Test-Path -LiteralPath $required -PathType Leaf)){throw ('Required original Kestrel input/facts/calculation-plan file is missing: '+$required)}
    }
    $null=Get-Content -LiteralPath $planPath -Raw -Encoding UTF8|ConvertFrom-Json
    return [pscustomobject]@{
        Definition=$definition;DefinitionPath=$definitionPath;DefinitionSHA256=(Get-ECSha256 -Path $definitionPath)
        InputPath=$inputPath;InputSHA256=(Get-ECSha256 -Path $inputPath)
        FactsPath=$factsPath;FactsSHA256=(Get-ECSha256 -Path $factsPath)
        CalculationPlanPath=$planPath;CalculationPlanSHA256=(Get-ECSha256 -Path $planPath)
        ContextTokens=4096;RequestedMaxTokens=1500;MinimumOutputTokens=800;SafetyMarginTokens=256
    }
}
function Release-ECKestrelDirectGemma {
    param([Parameter(Mandatory=$true)][string]$Rationale)
    if([string]::IsNullOrWhiteSpace($Rationale)){throw 'A written human release rationale is required.'}
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.ComponentId -eq 'KESTREL-DIRECT-GEMMA-001' -and $_.Phase -eq 'KESTREL_DIRECT_GEMMA'})
    if($jobs.Count -ne 1){throw 'Expected exactly one held direct Gemma Kestrel job.'}
    $job=$jobs[0]
    $generationCount=[int](Get-ECProperty -Object $job -Name 'GenerationCount' -Default 0)
    $mayHaveStarted=[bool](Get-ECProperty -Object $job -Name 'GenerationMayHaveStarted' -Default $false)
    if([string]$job.Status -notin @('HeldForReview','HeldNoSafeContext') -or $generationCount -gt 0 -or $mayHaveStarted){throw 'The comparator is one-shot and cannot be re-released after generation may have started.'}
    try{$ready=Get-ECKestrelDirectReadiness}catch{
        $job.Status='HeldForReview';$job.HoldReason='Required Kestrel source/facts/calculation-plan readiness remains blocked: '+$_.Exception.Message
        Save-ECCampaignState -State $state
        throw
    }
    $job.PipelineDefinitionSHA256=$ready.DefinitionSHA256;$job.SourceSHA256=$ready.InputSHA256
    $job.FactsSHA256=$ready.FactsSHA256;$job.CalculationPlanSHA256=$ready.CalculationPlanSHA256
    $job.ContextTokens=4096;$job.RequestedMaxTokens=1500;$job.MinimumOutputTokens=800;$job.SafetyMarginTokens=256
    $job.ReleaseRationale=$Rationale;$job.ReleasedAt=(Get-Date).ToString('o')
    $job.Status='Queued';$job.HoldReason='One direct Gemma run explicitly released. Strict 4096/1500/800/256 tokenizer gate; no auto-fallback or repeat.'
    Save-ECCampaignState -State $state
}
function Invoke-ECKestrelDirectGemma {
    Assert-ECNoQwenRuntime
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.ComponentId -eq 'KESTREL-DIRECT-GEMMA-001' -and $_.Phase -eq 'KESTREL_DIRECT_GEMMA'})
    if($jobs.Count -ne 1){throw 'Expected exactly one direct Gemma Kestrel job.'}
    $job=$jobs[0]
    if([string]$job.Status -ne 'Queued' -or [int](Get-ECProperty -Object $job -Name 'GenerationCount' -Default 0) -gt 0 -or [bool](Get-ECProperty -Object $job -Name 'GenerationMayHaveStarted' -Default $false)){throw 'Direct Gemma comparator is not released or has consumed its single permitted generation.'}
    $ready=Get-ECKestrelDirectReadiness
    foreach($check in @(
        [pscustomobject]@{Recorded=[string]$job.PipelineDefinitionSHA256;Current=[string]$ready.DefinitionSHA256;Name='pipeline definition'},
        [pscustomobject]@{Recorded=[string]$job.SourceSHA256;Current=[string]$ready.InputSHA256;Name='original source'},
        [pscustomobject]@{Recorded=[string]$job.FactsSHA256;Current=[string]$ready.FactsSHA256;Name='authoritative facts'},
        [pscustomobject]@{Recorded=[string]$job.CalculationPlanSHA256;Current=[string]$ready.CalculationPlanSHA256;Name='calculation plan'}
    )){
        if($check.Recorded -ne $check.Current){throw ('Kestrel '+$check.Name+' changed after release; no generation dispatched.')}
    }
    $runnerPath=Join-Path $script:ECWorkspace 'Launcher\Modules\PipelineRunner\run.ps1'
    if(-not(Test-Path -LiteralPath $runnerPath -PathType Leaf)){throw 'PipelineRunner module is missing.'}
    $ceiling=$null
    if(Test-Path -LiteralPath $script:ECCeilingPath -PathType Leaf){
        $ceiling=Start-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace -MaximumPerformancePercent ([int]$script:ECManifest.ExecutionPolicy.ProcessorMaximumPerformanceCeilingPercent)
    }
    $job.Status='Running';$job.Attempts=[int]$job.Attempts+1;$job.StartedAt=(Get-Date).ToString('o');Save-ECCampaignState -State $state
    try{
        $returned=@(& $runnerPath -WorkspaceRoot $script:ECWorkspace -ModuleRoot (Split-Path -Parent $runnerPath) -RunPipelineId ([string]$ready.Definition.Id) -RunBenchmarkCampaignId ([string]$script:ECManifest.KestrelDirectComparator.CampaignId) -RunBenchmarkConditionRole 'DirectGemma' -RunBenchmarkCampaignJobId ([string]$job.JobId) -RunBenchmarkReplicationIndex 1 -RunNonInteractiveBenchmark)
        $summary=@($returned|Where-Object {$null -ne $_ -and $null -ne $_.PSObject.Properties['RunJsonPath']}|Select-Object -Last 1)
        if($summary.Count -ne 1 -or -not(Test-Path -LiteralPath ([string]$summary[0].RunJsonPath) -PathType Leaf)){throw 'PipelineRunner returned no durable run archive.'}
        $runPath=[string]$summary[0].RunJsonPath
        $record=Get-Content -LiteralPath $runPath -Raw -Encoding UTF8|ConvertFrom-Json
        $stage=@($record.Stages|Where-Object {$_.Id -eq [string]$ready.Definition.FinalOutputStageId})|Select-Object -First 1
        if($null -eq $stage){throw 'Run archive does not contain its final Gemma stage.'}
        $valid=(
            [string]$record.Status -eq 'Completed' -and
            [string]$record.FinalOutputStageId -eq [string]$ready.Definition.FinalOutputStageId -and
            [string]$record.OutputValidationStatus -eq 'PASS' -and
            [string]$stage.Status -eq 'Completed' -and
            [string]$stage.FinishReason -eq 'stop' -and
            [int]$stage.RequestedMaxTokens -eq 1500 -and
            [int]$stage.AppliedMaxTokens -eq 1500 -and
            [int]$stage.ContextLimitTokens -eq 4096 -and
            [int]$stage.SafetyMarginTokens -eq 256 -and
            [int]$stage.MinimumOutputTokens -eq 800
        )
        $job.RunId=[string]$record.RunId;$job.EvidencePath=$runPath;$job.CompletedAt=(Get-Date).ToString('o')
        $job.PromptTokens=$stage.PromptTokens;$job.AppliedMaxTokens=$stage.AppliedMaxTokens
        $job.FinishReason=[string]$stage.FinishReason;$job.OutputValidationStatus=[string]$record.OutputValidationStatus
        $job.GenerationCount=1;$job.GenerationMayHaveStarted=$true
        $job.Status=if($valid){'Completed'}else{'CompletedWithWarnings'}
        if(-not $valid){$job.LastError='Run archived but strict context/output/finish/validation checks did not all pass. No repeat is authorized.'}
        $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{
            Attempt=$job.Attempts;RunId=$job.RunId;EvidencePath=$job.EvidencePath;Status=$job.Status
            PromptTokens=$job.PromptTokens;RequestedMaxTokens=$stage.RequestedMaxTokens;AppliedMaxTokens=$job.AppliedMaxTokens
            ContextTokens=$stage.ContextLimitTokens;SafetyMarginTokens=$stage.SafetyMarginTokens
            MinimumOutputTokens=$stage.MinimumOutputTokens;FinishReason=$job.FinishReason
            OutputValidationStatus=$job.OutputValidationStatus;CompletedAt=$job.CompletedAt;Error=$job.LastError
        })
        Save-ECCampaignState -State $state
    }catch{
        $message=$_.Exception.Message;$job.LastError=$message;$job.CompletedAt=(Get-Date).ToString('o')
        if($message -match '(?i)Strict benchmark budget rejected before dispatch|AppliedContextMismatch|No generation request was sent|Context preflight refused stage'){
            $job.Status='HeldNoSafeContext';$job.GenerationMayHaveStarted=$false
        }else{
            $job.Status='HeldForRepair';$job.GenerationMayHaveStarted=$true
        }
        if($job.GenerationMayHaveStarted){$job.GenerationCount=1}
        $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;Status=$job.Status;Error=$message;CompletedAt=$job.CompletedAt;GenerationMayHaveStarted=$job.GenerationMayHaveStarted})
        Save-ECCampaignState -State $state
        throw
    }finally{
        if($null -ne $ceiling){
            $restore=Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace
            Write-Host ('Direct Gemma temporary processor ceiling restore: '+$restore.Status+' | '+$restore.Message) -ForegroundColor Green
        }
    }
}

function Invoke-ECQwenPilot36 {Invoke-ECQwenPhase -Phase 'QWEN_PILOT_Q36'}
function Invoke-ECQwenPilot4 {Invoke-ECQwenPhase -Phase 'QWEN_PILOT_Q4'}
function Invoke-ECQwenFull36 {Invoke-ECQwenPhase -Phase 'QWEN_FULL_Q36'}
function Invoke-ECQwenFull4 {Invoke-ECQwenPhase -Phase 'QWEN_FULL_Q4'}
