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
    param([string]$Phase,[string]$ModelId,[string]$SceneId,[string]$PresetId,$Parameters,[int]$Repetition=1,[string]$LaneType='Core',[string]$Status='Queued',[string]$HoldReason='')
    $laneId=$ModelId+'|'+$SceneId+'|'+$PresetId
    $jobId=$Phase+'|'+$ModelId+'|'+$SceneId+'|'+$PresetId+'|R'+$Repetition
    return [pscustomobject]@{
        JobId=$jobId;Phase=$Phase;LaneId=$laneId;LaneType=$LaneType;ModelId=$ModelId;SceneId=$SceneId
        PresetId=$PresetId;Parameters=$Parameters;Repetition=$Repetition;ReplicationIndex=1;Status=$Status
        Attempts=0;CreatedAt=(Get-Date).ToString('o');StartedAt=$null;CompletedAt=$null;RunId='';EvidencePath=''
        LastError='';HoldReason=$HoldReason;AttemptHistory=@();ContextTokens=0;ContextPlanHash='';ReviewStatus='Pending';ReuseFromPilotRunId=''
    }
}
function Add-ECConditionJobs {
    param([System.Collections.ArrayList]$Jobs,[string]$Phase,[string]$ModelId,[string]$SceneId,[object[]]$Conditions,[int]$Repetitions,[string]$LaneType='Core')
    foreach($condition in $Conditions){
        $status=[string](Get-ECProperty -Object $condition -Name 'InitialStatus' -Default 'Queued')
        $reason=[string](Get-ECProperty -Object $condition -Name 'Note' -Default '')
        for($r=1;$r -le $Repetitions;$r++){
            [void]$Jobs.Add((New-ECJob -Phase $Phase -ModelId $ModelId -SceneId $SceneId -PresetId ([string]$condition.Id) -Parameters $condition.Parameters -Repetition $r -LaneType $LaneType -Status $status -HoldReason $reason))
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
    $state=[pscustomobject]@{
        SchemaVersion=1;CampaignId=[string]$script:ECManifest.CampaignId;CampaignVersion=[string]$script:ECManifest.CampaignVersion
        ManifestSHA256=$script:ECManifestHash;RunnerSHA256=$script:ECRunnerHash;CreatedAt=(Get-Date).ToString('o');UpdatedAt=(Get-Date).ToString('o')
        Status='Prepared';ExecutionPolicy=$script:ECManifest.ExecutionPolicy;PilotReviews=[pscustomobject]@{};WinnerSelections=[pscustomobject]@{}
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
    param([string]$ModelId,[string]$ModelFile,$Profile,$SceneInfo)
    $scene=$SceneInfo.Scene
    $key=$ModelId+'|'+$SceneInfo.SHA256+'|'+[string]$Profile.SystemPromptPolicy
    if($script:ECContextCache.ContainsKey($key)){return $script:ECContextCache[$key]}
    $messages=Get-ECMessages -Profile $Profile -Scene $scene
    $promptTokens=Get-LocalAIKoboldMessageTokenCount -BaseUrl $script:ECBaseUrl -Messages $messages
    $liveContext=Get-LocalAIKoboldContextLimit -BaseUrl $script:ECBaseUrl
    $launchProfilePath=Get-OrCreateKoboldLaunchProfile -ModelFile $ModelFile -FullModelPath ([System.IO.Path]::GetFullPath((Join-Path $script:ECWorkspace $ModelFile)))
    $launchProfile=Get-LocalAIJsonFile -Path $launchProfilePath
    $originalContext=[int]$launchProfile.ContextSize
    $required=[int]$promptTokens+[int]$scene.MaxTokens+[int]$script:ECManifest.ContextPlanner.SafetyMarginTokens
    $candidates=@($script:ECManifest.ContextPlanner.KoboldSupportedContextTiers|ForEach-Object {[int]$_}|Where-Object {$_ -le $originalContext -and $_ -le $liveContext -and $_ -ge $required}|Sort-Object)
    if($candidates.Count -eq 0){throw ('ContextFitFailure: '+$ModelId+'/'+$scene.BenchmarkId+' requires '+$required+' tokens; available configured context='+$originalContext+'. Output cap was not reduced.')}
    $chosen=[int]$candidates[0]
    if($chosen -ne $liveContext){
        if(-not(Start-OrSwitchModel -TargetModelFile $ModelFile -Quiet -ContextSizeOverride $chosen)){throw 'Runtime Manager could not safely reload the model at the planned lower context.'}
        $liveContext=Get-LocalAIKoboldContextLimit -BaseUrl $script:ECBaseUrl
        if($liveContext -ne $chosen){throw ('AppliedContextMismatch: expected '+$chosen+'; actual '+$liveContext)}
        $promptTokens=Get-LocalAIKoboldMessageTokenCount -BaseUrl $script:ECBaseUrl -Messages $messages
        if(([int]$promptTokens+[int]$scene.MaxTokens+[int]$script:ECManifest.ContextPlanner.SafetyMarginTokens) -gt $liveContext){throw 'ContextFitFailureAfterReload: no request was dispatched.'}
    }
    $plan=[pscustomobject]@{ModelId=$ModelId;ModelFile=$ModelFile;SceneId=[string]$scene.BenchmarkId;SceneSHA256=$SceneInfo.SHA256;PromptSHA256=(Get-ECHashText -Text (([string]$scene.SystemPrompt)+[Environment]::NewLine+[string]$scene.UserPrompt));PromptTokens=[int]$promptTokens;ContextTokens=$chosen;MaxTokens=[int]$scene.MaxTokens;SafetyMarginTokens=[int]$script:ECManifest.ContextPlanner.SafetyMarginTokens;TokenMethod='KoboldCpp /api/extra/tokencount on the exact OpenAI message array'}
    $plan|Add-Member -NotePropertyName PlanSHA256 -NotePropertyValue (Get-ECHashText -Text (ConvertTo-ECJson -Object $plan))
    $script:ECContextCache[$key]=$plan
    return $plan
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
    param($Job,$Model,$Binding)
    $sceneInfo=Get-ECScene -SceneId ([string]$Job.SceneId)
    $runtimeContext=Get-LocalAIActiveModelContext -WorkspaceRoot $script:ECWorkspace -BaseUrl $script:ECBaseUrl -Port ([int]([uri]$script:ECBaseUrl).Port)
    if(-not [string]::Equals([string]$runtimeContext.ModelFile,[string]$Binding.ModelFile,[StringComparison]::OrdinalIgnoreCase)){throw 'Runtime API/model identity mismatch.'}
    $resolved=Get-LocalAIModelGenerationProfile -WorkspaceRoot $script:ECWorkspace -ModelContext $runtimeContext
    $plan=Get-ECContextPlan -ModelId ([string]$Job.ModelId) -ModelFile ([string]$Binding.ModelFile) -Profile $resolved.Profile -SceneInfo $sceneInfo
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
        ModelId=$Job.ModelId;ModelFile=$Binding.ModelFile;ModelPath=$Binding.FullPath;ModelBytes=[Int64]$Binding.FileInfo.Length;ModelLastWriteTimeUtc=$Binding.FileInfo.LastWriteTimeUtc.ToString('o')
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
    return (Save-ECRunRecord -Record $record)
}
function Invoke-ECLegacyPhase {
    param([string]$Phase='LEGACY_CORE')
    Assert-ECNoQwenRuntime
    $state=Get-ECState
    $queued=@($state.Jobs|Where-Object {$_.Phase -eq $Phase -and $_.Status -eq 'Queued'})
    if($queued.Count -eq 0){Write-Host ('No queued jobs in '+$Phase+'.') -ForegroundColor Yellow;return}
    $ceiling=$null
    if($queued.Count -ge 6 -and (Test-Path -LiteralPath $script:ECCeilingPath -PathType Leaf)){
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
                    if(-not(Start-OrSwitchModel -TargetModelFile ([string]$binding.ModelFile) -Quiet)){throw 'Runtime Manager could not safely load/verify the exact requested model.'}
                    $result=Invoke-ECLegacyJob -Job $job -Model $model -Binding $binding
                    $job.RunId=$result.RunId;$job.EvidencePath=$result.EvidencePath;$job.CompletedAt=(Get-Date).ToString('o')
                    if($result.Status -eq 'Completed'){$job.Status='Completed'}else{$job.Status='CompletedWithWarnings';$job.LastError=$result.Failure}
                    $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;RunId=$job.RunId;Status=$job.Status;EvidencePath=$job.EvidencePath;CompletedAt=$job.CompletedAt;Error=$job.LastError})
                    Save-ECCampaignState -State $live
                    if($job.Status -eq 'CompletedWithWarnings'){
                        foreach($sibling in @($live.Jobs|Where-Object {$_.ModelId -eq $modelId -and $_.SceneId -eq $job.SceneId -and $_.Status -eq 'Queued'})){$sibling.Status='HeldForRepair';$sibling.HoldReason='Same-scene output/context warning; review before further runs.'}
                        Save-ECCampaignState -State $live
                    }
                }catch{
                    $job.Status='HeldForRepair';$job.LastError=$_.Exception.Message;$job.CompletedAt=(Get-Date).ToString('o')
                    $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;Status='HeldForRepair';Error=$job.LastError;CompletedAt=$job.CompletedAt})
                    $shared=($job.LastError -match '(?i)runtime manager|ownership|api model|port.*unmanaged|server.*not ready')
                    if($shared){foreach($dependent in @($live.Jobs|Where-Object {$_.ModelId -eq $modelId -and $_.Status -eq 'Queued'})){$dependent.Status='HeldForRepair';$dependent.HoldReason='Shared model/runtime ownership or identity failure.'}}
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
function Get-ECListenerPid {
    param([int]$Port)
    try{
        $rows=@(Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction Stop)
        if($rows.Count -gt 0){return [int]$rows[0].OwningProcess}
    }catch{
        try{
            $matches=@(netstat.exe -ano -p tcp 2>$null|Select-String -Pattern (':'+$Port+'\s+.*LISTENING\s+(\d+)
    param([string]$ModelId)
    $hits=@($script:ECManifest.QwenModels|Where-Object {$_.ModelId -eq $ModelId})
    if($hits.Count -ne 1){throw ('Qwen model is not uniquely registered: '+$ModelId)}
    return $hits[0]
}
function Get-ECQwenRuntimeInfo {
    param([string]$ModelId)
    if($ModelId -like 'Qwen3.6*'){
        $life=Join-Path $script:ECQwenModuleRoot 'RustingStrataLifecycle.ps1'
        $gatePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen36RustingStrata189Gate.json'
        $statePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen36RustingStrata189Server.json'
        if(-not(Test-Path -LiteralPath $life -PathType Leaf)){throw 'Qwen3.6 RustingStrata lifecycle module is missing.'}
        . $life
        $gate=Test-Qwen36Gate -GatePath $gatePath
        if([string]$gate.RuntimeId -ne 'RustingStrata-1.8.9-Vulkan'){throw 'Qwen3.6 runtime gate is not the required 1.8.9 Vulkan target.'}
        return [pscustomobject]@{Kind='Qwen36';Api='http://127.0.0.1:8081';Gate=$gate;GatePath=$gatePath;StatePath=$statePath;ModelApiName='Qwen3.6-35B-A3B-UD-Q2_K_XL';RuntimeId=$gate.RuntimeId;RuntimeSHA256=$gate.RuntimeSha256;ModelSHA256=$gate.ModelSha256;Context=4096}
    }
    $life=Join-Path $script:ECQwenModuleRoot 'Qwen4RustingStrataLifecycle.ps1'
    $gatePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataGate.json'
    $statePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataServer.json'
    if(-not(Test-Path -LiteralPath $life -PathType Leaf)){throw 'Qwen4 RustingStrata lifecycle module is missing.'}
    . $life
    $model=Get-ECQwenDefinition -ModelId $ModelId
    $gate=Test-Qwen4Gate -GatePath $gatePath -WorkspaceRoot $script:ECWorkspace -ModelDefinition $model
    return [pscustomobject]@{Kind='Qwen4';Api='http://127.0.0.1:8081';Gate=$gate;GatePath=$gatePath;StatePath=$statePath;ModelApiName='Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS';RuntimeId=$gate.RuntimeId;RuntimeSHA256=$gate.Runtime.Sha256;ModelSHA256=$gate.FirstShard.Sha256;Context=4096}
}
function Start-ECQwenRuntime {
    param($Runtime)
    Assert-ECNoKoboldRuntime
    if($Runtime.Kind -eq 'Qwen36'){[void](Start-Qwen36Server -GatePath $Runtime.GatePath -StatePath $Runtime.StatePath -RunRoot $script:ECRunRoot -ContextTokens 4096)}
    else{[void](Start-Qwen4Server -WorkspaceRoot $script:ECWorkspace -GatePath $Runtime.GatePath -StatePath $Runtime.StatePath -RunRoot $script:ECRunRoot -ContextTokens 4096)}
    $modelList=Invoke-RestMethod -Uri ($Runtime.Api+'/v1/models') -Method Get -TimeoutSec 20
    $data=@(Get-ECProperty -Object $modelList -Name 'data' -Default @())
    if($data.Count -lt 1){throw 'Qwen server did not expose an API model identity.'}
    $apiModel=[string](Get-ECProperty -Object $data[0] -Name 'id' -Default '')
    if($apiModel.IndexOf([string]$Runtime.ModelApiName,[StringComparison]::OrdinalIgnoreCase) -lt 0){throw ('Qwen API model identity mismatch: '+$apiModel)}
    $props=Invoke-RestMethod -Uri ($Runtime.Api+'/props') -Method Get -TimeoutSec 20
    $settings=Get-ECProperty -Object $props -Name 'default_generation_settings' -Default $null
    $ctx=[int](Get-ECProperty -Object $settings -Name 'n_ctx' -Default 0)
    if($ctx -ne 4096){throw ('Qwen context must be 4096; found '+$ctx)}
    if($null -ne $props.PSObject.Properties['total_slots'] -and [int]$props.total_slots -ne 1){throw ('Serial campaign requires one model slot; found '+$props.total_slots)}
    $Runtime|Add-Member -NotePropertyName ApiModelId -NotePropertyValue $apiModel -Force
    return $Runtime
}
function Stop-ECQwenRuntime {
    param($Runtime)
    if($Runtime.Kind -eq 'Qwen36'){Stop-Qwen36Server -StatePath $Runtime.StatePath}
    else{Stop-Qwen4Server -StatePath $Runtime.StatePath}
}
function Get-ECQwenTokenCount {
    param($Runtime,$Scene)
    $body=@{content=([string]$Scene.SystemPrompt+[Environment]::NewLine+[Environment]::NewLine+[string]$Scene.UserPrompt);add_special=$true;with_pieces=$false}
    $r=Invoke-RestMethod -Uri ($Runtime.Api+'/tokenize') -Method Post -ContentType 'application/json' -Body ($body|ConvertTo-Json -Depth 10) -TimeoutSec 60
    $tokens=Get-ECProperty -Object $r -Name 'tokens' -Default $null
    if($null -eq $tokens){throw 'RustingStrata /tokenize omitted its tokens field.'}
    if($tokens -is [int] -or $tokens -is [long]){$count=[int]$tokens}else{$count=@($tokens).Count}
    if($count -lt 1){throw 'RustingStrata /tokenize returned no tokens.'}
    return $count
}
function Invoke-ECQwenJob {
    param($Runtime,$Job,$SceneInfo)
    $scene=$SceneInfo.Scene
    $tokenCount=Get-ECQwenTokenCount -Runtime $Runtime -Scene $scene
    $reserve=[int]$script:ECManifest.ContextPlanner.PromptTemplateReserveTokens
    $safety=[int]$script:ECManifest.ContextPlanner.SafetyMarginTokens
    $required=$tokenCount+$reserve+[int]$scene.MaxTokens+$safety
    if($required -gt [int]$Runtime.Context){throw ('ContextFitFailure: tokenize('+ $tokenCount +') + template reserve '+$reserve+' + requested output '+$scene.MaxTokens+' + safety '+$safety+' exceeds context '+$Runtime.Context+'.')}
    $body=[ordered]@{
        model=[string]$Runtime.ApiModelId
        messages=@(@{role='system';content=[string]$scene.SystemPrompt},@{role='user';content=[string]$scene.UserPrompt})
        max_tokens=[int]$scene.MaxTokens
        stream=$false
    }
    foreach($p in $Job.Parameters.PSObject.Properties){$body[$p.Name]=$p.Value}
    $requestJson=ConvertTo-ECJson -Object $body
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
    if($null -ne $actualPrompt){$actualFit=([int]$actualPrompt+[int]$scene.MaxTokens+$safety -le [int]$Runtime.Context)}
    $warnings=New-Object System.Collections.ArrayList
    if($finish -ne 'stop'){[void]$warnings.Add(('finish_reason is not stop: '+$finish))}
    if($null -eq $actualPrompt){[void]$warnings.Add('usage.prompt_tokens absent; template fit remains provisional.')}
    elseif(-not $actualFit){[void]$warnings.Add('Actual prompt usage plus requested output and safety exceeds qualified context.')}
    if([string]::IsNullOrWhiteSpace($visible)){[void]$warnings.Add('Visible assistant content is empty.')}
    $status='Completed';if($warnings.Count -gt 0){$status='CompletedWithWarnings'}
    $generationSeconds=((Get-Date)-$start).TotalSeconds
    $pacingDecision=Get-LocalAIThermalPacingDecision -GenerationSeconds $generationSeconds -PromptTokens $(if($null -ne $actualPrompt){[int]$actualPrompt}else{[int]$tokenCount}) -CompletionTokens $(if($null -ne $completion){[int]$completion}else{0}) -ConsecutiveHeavyRuns $script:ECConsecutiveHeavyRuns -TelemetryStatus 'Unavailable_TimerFallback'
    if($pacingDecision.WorkloadClass -in @('Heavy','VeryHeavy')){$script:ECConsecutiveHeavyRuns++}else{$script:ECConsecutiveHeavyRuns=0}
    $pacingWait=Wait-LocalAIThermalPacing -Decision $pacingDecision -Label ($Job.ModelId+'/'+$Job.SceneId)
    $runId=(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
    $promptHash=Get-ECHashText -Text (([string]$scene.SystemPrompt)+[Environment]::NewLine+[string]$scene.UserPrompt)
    $record=[pscustomobject]@{
        SchemaVersion=1;RunId=$runId;CampaignId=$script:ECManifest.CampaignId;Phase=$Job.Phase;LaneId=$Job.LaneId;LaneType=$Job.LaneType
        ModelId=$Job.ModelId;ModelSHA256=$Runtime.ModelSHA256;RuntimeId=$Runtime.RuntimeId;RuntimeSHA256=$Runtime.RuntimeSHA256;ApiModelId=$Runtime.ApiModelId
        SceneId=$Job.SceneId;ScenePath=$SceneInfo.Path;SceneSHA256=$SceneInfo.SHA256;PromptSHA256=$promptHash
        PresetId=$Job.PresetId;PresetParameters=$Job.Parameters;PresetApplicationStatus='Request fields serialized; runtime effect not independently confirmed'
        Repetition=$Job.Repetition;ContextTokens=$Runtime.Context;TokenizerContentTokens=$tokenCount;TemplateReserveTokens=$reserve;ActualPromptTokens=$actualPrompt
        RequestedMaxTokens=$scene.MaxTokens;CompletionTokens=$completion;ContextFitConfirmed=[bool]$actualFit
        Request=$body;RequestJSON=$requestJson;RequestSHA256=(Get-ECHashText -Text $requestJson);Response=$response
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
    if($queued.Count -eq 0){Write-Host ('No queued Qwen jobs in '+$Phase+'.') -ForegroundColor Yellow;return}
    $models=@($queued|Select-Object -ExpandProperty ModelId -Unique)
    foreach($modelId in $models){
        $runtime=Get-ECQwenRuntimeInfo -ModelId $modelId
        $modelJobs=@($queued|Where-Object {$_.ModelId -eq $modelId})
        $ceiling=Start-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace -MaximumPerformancePercent ([int]$script:ECManifest.ExecutionPolicy.ProcessorMaximumPerformanceCeilingPercent)
        $started=$false
        try{
            $runtime=Start-ECQwenRuntime -Runtime $runtime
            $started=$true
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
                        foreach($sibling in @($live.Jobs|Where-Object {$_.ModelId -eq $modelId -and $_.SceneId -eq $job.SceneId -and $_.Status -eq 'Queued'})){$sibling.Status='HeldForRepair';$sibling.HoldReason='Same-scene warning/truncation/context-fit failure; review before further repeats.'}
                        Save-ECCampaignState -State $live
                    }
                }catch{
                    $job.Status='HeldForRepair';$job.LastError=$_.Exception.Message;$job.CompletedAt=(Get-Date).ToString('o')
                    $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;Status='HeldForRepair';Error=$job.LastError;CompletedAt=$job.CompletedAt})
                    $shared=($job.LastError -match '(?i)model identity|api identity|ownership|pid.*mismatch|port.*owner|process.*changed')
                    if($shared){foreach($dependent in @($live.Jobs|Where-Object {$_.ModelId -eq $modelId -and $_.Status -eq 'Queued'})){$dependent.Status='HeldForRepair';$dependent.HoldReason='Shared runtime identity/ownership failure; dependent model lane held.'}}
                    else{foreach($sibling in @($live.Jobs|Where-Object {$_.ModelId -eq $modelId -and $_.SceneId -eq $job.SceneId -and $_.Status -eq 'Queued'})){$sibling.Status='HeldForRepair';$sibling.HoldReason='Scene-specific context/prompt/transport failure.'}}
                    Save-ECCampaignState -State $live
                    Write-Host ('Held '+$job.LaneId+': '+$job.LastError) -ForegroundColor Red
                }
            }
        }finally{
            if($started){try{Stop-ECQwenRuntime -Runtime $runtime|Out-Null}catch{Write-Host ('CRITICAL: explicit unload/stop not confirmed; server state retained. '+$_.Exception.Message) -ForegroundColor Red}}
            try{$restore=Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace;Write-Host ('Processor ceiling restore: '+$restore.Status+' | '+$restore.Message) -ForegroundColor Green}
            catch{Write-Host ('CRITICAL: exact processor ceiling restore failed; recovery journal preserved: '+$_.Exception.Message) -ForegroundColor Red;throw}
        }
    }
}
function Release-ECQwenFullQueue {
    param([string]$ModelId)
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
    if($core.Count -ne 6 -or @($core|Where-Object {$_.Status -ne 'Completed' -or $_.ReviewStatus -ne 'APPROVE'}).Count -gt 0){throw 'All six Nemotron N0/N4 core outputs must complete and be individually reviewed APPROVE before conditional release.'}
    $n4=@($core|Where-Object {$_.PresetId -eq 'NEMO-N4-SPECB'})
    $n0=@($core|Where-Object {$_.PresetId -eq 'NEMO-N0-BASE'})
    if($n4.Count -ne 3 -or $n0.Count -ne 3){throw 'Expected three N0 baseline and three N4 candidate core results.'}
    $jobs=@($state.Jobs|Where-Object {$_.Phase -eq 'NEMOTRON_CONDITIONAL' -and $_.Status -eq 'HeldForReview'})
    if($jobs.Count -ne 6){throw 'Conditional Nemotron batch not found or already released.'}
    $rationale=Read-Host 'Record why N4 is repeatably better than N0 without a hard provenance/constraint failure'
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
    $result=Invoke-Qwen4TechnicalQualification -WorkspaceRoot $script:ECWorkspace -ModelDefinition $model -GatePath $gatePath -StatePath $statePath -RunRoot $script:ECRunRoot
    $state=Get-ECState
    foreach($job in @($state.Jobs|Where-Object {$_.Phase -eq 'QWEN_PILOT_Q4' -and $_.Status -eq 'HeldForRepair'})){$job.Status='Queued';$job.HoldReason='Technical Qwen4 exact-input/runtime/API/unload/stop qualification passed.'}
    Save-ECCampaignState -State $state
    Write-Host 'Qwen4 cleared for its seven-request semantic pilot only.' -ForegroundColor Green
    }finally{
        $restore=Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace
        Write-Host ('Qwen4 qualification processor ceiling restore: '+$restore.Status+' | '+$restore.Message) -ForegroundColor Green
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
    $packet=[pscustomobject]@{CampaignId=$state.CampaignId;CreatedAt=(Get-Date).ToString('o');ManifestSHA256=$script:ECManifestHash;RunnerSHA256=$script:ECRunnerHash;PilotReviews=$state.PilotReviews;WinnerSelections=$state.WinnerSelections;Runs=$records}
    $path=Join-Path $script:ECReviewRoot ('CampaignReview_'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.json')
    Write-ECJson -Object $packet -Path $path -NoOverwrite
    Write-Host ('Review packet created: '+$path) -ForegroundColor Green
    Start-Process -FilePath 'explorer.exe' -ArgumentList ('"'+$script:ECReviewRoot+'"')|Out-Null
}
function Invoke-ECQwenPilot36 {Invoke-ECQwenPhase -Phase 'QWEN_PILOT_Q36'}
function Invoke-ECQwenPilot4 {Invoke-ECQwenPhase -Phase 'QWEN_PILOT_Q4'}
function Invoke-ECQwenFull36 {Invoke-ECQwenPhase -Phase 'QWEN_FULL_Q36'}
function Invoke-ECQwenFull4 {Invoke-ECQwenPhase -Phase 'QWEN_FULL_Q4'}
))
            if($matches.Count -gt 0 -and $matches[0].Matches.Count -gt 0){return [int]$matches[0].Matches[0].Groups[1].Value}
        }catch{}
    }
    return 0
}
function Assert-ECNoQwenRuntime {
    $pid8081=Get-ECListenerPid -Port 8081
    $processes=@(Get-Process -ErrorAction SilentlyContinue|Where-Object {$_.ProcessName -match '^(rustingstrata|llama-server)
    param([string]$ModelId)
    $hits=@($script:ECManifest.QwenModels|Where-Object {$_.ModelId -eq $ModelId})
    if($hits.Count -ne 1){throw ('Qwen model is not uniquely registered: '+$ModelId)}
    return $hits[0]
}
function Get-ECQwenRuntimeInfo {
    param([string]$ModelId)
    if($ModelId -like 'Qwen3.6*'){
        $life=Join-Path $script:ECQwenModuleRoot 'RustingStrataLifecycle.ps1'
        $gatePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen36RustingStrata189Gate.json'
        $statePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen36RustingStrata189Server.json'
        if(-not(Test-Path -LiteralPath $life -PathType Leaf)){throw 'Qwen3.6 RustingStrata lifecycle module is missing.'}
        . $life
        $gate=Test-Qwen36Gate -GatePath $gatePath
        if([string]$gate.RuntimeId -ne 'RustingStrata-1.8.9-Vulkan'){throw 'Qwen3.6 runtime gate is not the required 1.8.9 Vulkan target.'}
        return [pscustomobject]@{Kind='Qwen36';Api='http://127.0.0.1:8081';Gate=$gate;GatePath=$gatePath;StatePath=$statePath;ModelApiName='Qwen3.6-35B-A3B-UD-Q2_K_XL';RuntimeId=$gate.RuntimeId;RuntimeSHA256=$gate.RuntimeSha256;ModelSHA256=$gate.ModelSha256;Context=4096}
    }
    $life=Join-Path $script:ECQwenModuleRoot 'Qwen4RustingStrataLifecycle.ps1'
    $gatePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataGate.json'
    $statePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataServer.json'
    if(-not(Test-Path -LiteralPath $life -PathType Leaf)){throw 'Qwen4 RustingStrata lifecycle module is missing.'}
    . $life
    $model=Get-ECQwenDefinition -ModelId $ModelId
    $gate=Test-Qwen4Gate -GatePath $gatePath -WorkspaceRoot $script:ECWorkspace -ModelDefinition $model
    return [pscustomobject]@{Kind='Qwen4';Api='http://127.0.0.1:8081';Gate=$gate;GatePath=$gatePath;StatePath=$statePath;ModelApiName='Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS';RuntimeId=$gate.RuntimeId;RuntimeSHA256=$gate.Runtime.Sha256;ModelSHA256=$gate.FirstShard.Sha256;Context=4096}
}
function Start-ECQwenRuntime {
    param($Runtime)
    if($Runtime.Kind -eq 'Qwen36'){[void](Start-Qwen36Server -GatePath $Runtime.GatePath -StatePath $Runtime.StatePath -RunRoot $script:ECRunRoot -ContextTokens 4096)}
    else{[void](Start-Qwen4Server -WorkspaceRoot $script:ECWorkspace -GatePath $Runtime.GatePath -StatePath $Runtime.StatePath -RunRoot $script:ECRunRoot -ContextTokens 4096)}
    $modelList=Invoke-RestMethod -Uri ($Runtime.Api+'/v1/models') -Method Get -TimeoutSec 20
    $data=@(Get-ECProperty -Object $modelList -Name 'data' -Default @())
    if($data.Count -lt 1){throw 'Qwen server did not expose an API model identity.'}
    $apiModel=[string](Get-ECProperty -Object $data[0] -Name 'id' -Default '')
    if($apiModel.IndexOf([string]$Runtime.ModelApiName,[StringComparison]::OrdinalIgnoreCase) -lt 0){throw ('Qwen API model identity mismatch: '+$apiModel)}
    $props=Invoke-RestMethod -Uri ($Runtime.Api+'/props') -Method Get -TimeoutSec 20
    $settings=Get-ECProperty -Object $props -Name 'default_generation_settings' -Default $null
    $ctx=[int](Get-ECProperty -Object $settings -Name 'n_ctx' -Default 0)
    if($ctx -ne 4096){throw ('Qwen context must be 4096; found '+$ctx)}
    if($null -ne $props.PSObject.Properties['total_slots'] -and [int]$props.total_slots -ne 1){throw ('Serial campaign requires one model slot; found '+$props.total_slots)}
    $Runtime|Add-Member -NotePropertyName ApiModelId -NotePropertyValue $apiModel -Force
    return $Runtime
}
function Stop-ECQwenRuntime {
    param($Runtime)
    if($Runtime.Kind -eq 'Qwen36'){Stop-Qwen36Server -StatePath $Runtime.StatePath}
    else{Stop-Qwen4Server -StatePath $Runtime.StatePath}
}
function Get-ECQwenTokenCount {
    param($Runtime,$Scene)
    $body=@{content=([string]$Scene.SystemPrompt+[Environment]::NewLine+[Environment]::NewLine+[string]$Scene.UserPrompt);add_special=$true;with_pieces=$false}
    $r=Invoke-RestMethod -Uri ($Runtime.Api+'/tokenize') -Method Post -ContentType 'application/json' -Body ($body|ConvertTo-Json -Depth 10) -TimeoutSec 60
    $tokens=Get-ECProperty -Object $r -Name 'tokens' -Default $null
    if($null -eq $tokens){throw 'RustingStrata /tokenize omitted its tokens field.'}
    if($tokens -is [int] -or $tokens -is [long]){$count=[int]$tokens}else{$count=@($tokens).Count}
    if($count -lt 1){throw 'RustingStrata /tokenize returned no tokens.'}
    return $count
}
function Invoke-ECQwenJob {
    param($Runtime,$Job,$SceneInfo)
    $scene=$SceneInfo.Scene
    $tokenCount=Get-ECQwenTokenCount -Runtime $Runtime -Scene $scene
    $reserve=[int]$script:ECManifest.ContextPlanner.PromptTemplateReserveTokens
    $safety=[int]$script:ECManifest.ContextPlanner.SafetyMarginTokens
    $required=$tokenCount+$reserve+[int]$scene.MaxTokens+$safety
    if($required -gt [int]$Runtime.Context){throw ('ContextFitFailure: tokenize('+ $tokenCount +') + template reserve '+$reserve+' + requested output '+$scene.MaxTokens+' + safety '+$safety+' exceeds context '+$Runtime.Context+'.')}
    $body=[ordered]@{
        model=[string]$Runtime.ApiModelId
        messages=@(@{role='system';content=[string]$scene.SystemPrompt},@{role='user';content=[string]$scene.UserPrompt})
        max_tokens=[int]$scene.MaxTokens
        stream=$false
    }
    foreach($p in $Job.Parameters.PSObject.Properties){$body[$p.Name]=$p.Value}
    $requestJson=ConvertTo-ECJson -Object $body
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
    if($null -ne $actualPrompt){$actualFit=([int]$actualPrompt+[int]$scene.MaxTokens+$safety -le [int]$Runtime.Context)}
    $warnings=New-Object System.Collections.ArrayList
    if($finish -ne 'stop'){[void]$warnings.Add(('finish_reason is not stop: '+$finish))}
    if($null -eq $actualPrompt){[void]$warnings.Add('usage.prompt_tokens absent; template fit remains provisional.')}
    elseif(-not $actualFit){[void]$warnings.Add('Actual prompt usage plus requested output and safety exceeds qualified context.')}
    if([string]::IsNullOrWhiteSpace($visible)){[void]$warnings.Add('Visible assistant content is empty.')}
    $status='Completed';if($warnings.Count -gt 0){$status='CompletedWithWarnings'}
    $pacingDecision=Get-LocalAIThermalPacingDecision -GenerationSeconds ((Get-Date)-$start).TotalSeconds -PromptTokens $(if($null -ne $actualPrompt){[int]$actualPrompt}else{[int]$tokenCount}) -CompletionTokens $(if($null -ne $completion){[int]$completion}else{0}) -ConsecutiveHeavyRuns $script:ECConsecutiveHeavyRuns -TelemetryStatus 'Unavailable_TimerFallback'
    if($pacingDecision.WorkloadClass -in @('Heavy','VeryHeavy')){$script:ECConsecutiveHeavyRuns++}else{$script:ECConsecutiveHeavyRuns=0}
    $pacingWait=Wait-LocalAIThermalPacing -Decision $pacingDecision -Label ($Job.ModelId+'/'+$Job.SceneId)
    $runId=(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
    $promptHash=Get-ECHashText -Text (([string]$scene.SystemPrompt)+[Environment]::NewLine+[string]$scene.UserPrompt)
    $record=[pscustomobject]@{
        SchemaVersion=1;RunId=$runId;CampaignId=$script:ECManifest.CampaignId;Phase=$Job.Phase;LaneId=$Job.LaneId;LaneType=$Job.LaneType
        ModelId=$Job.ModelId;ModelSHA256=$Runtime.ModelSHA256;RuntimeId=$Runtime.RuntimeId;RuntimeSHA256=$Runtime.RuntimeSHA256;ApiModelId=$Runtime.ApiModelId
        SceneId=$Job.SceneId;ScenePath=$SceneInfo.Path;SceneSHA256=$SceneInfo.SHA256;PromptSHA256=$promptHash
        PresetId=$Job.PresetId;PresetParameters=$Job.Parameters;PresetApplicationStatus='Request fields serialized; runtime effect not independently confirmed'
        Repetition=$Job.Repetition;ContextTokens=$Runtime.Context;TokenizerContentTokens=$tokenCount;TemplateReserveTokens=$reserve;ActualPromptTokens=$actualPrompt
        RequestedMaxTokens=$scene.MaxTokens;CompletionTokens=$completion;ContextFitConfirmed=[bool]$actualFit
        Request=$body;RequestJSON=$requestJson;RequestSHA256=(Get-ECHashText -Text $requestJson);Response=$response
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
    if($queued.Count -eq 0){Write-Host ('No queued Qwen jobs in '+$Phase+'.') -ForegroundColor Yellow;return}
    $models=@($queued|Select-Object -ExpandProperty ModelId -Unique)
    foreach($modelId in $models){
        $runtime=Get-ECQwenRuntimeInfo -ModelId $modelId
        $modelJobs=@($queued|Where-Object {$_.ModelId -eq $modelId})
        $ceiling=Start-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace -MaximumPerformancePercent ([int]$script:ECManifest.ExecutionPolicy.ProcessorMaximumPerformanceCeilingPercent)
        $started=$false
        try{
            $runtime=Start-ECQwenRuntime -Runtime $runtime
            $started=$true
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
                        foreach($sibling in @($live.Jobs|Where-Object {$_.ModelId -eq $modelId -and $_.SceneId -eq $job.SceneId -and $_.Status -eq 'Queued'})){$sibling.Status='HeldForRepair';$sibling.HoldReason='Same-scene warning/truncation/context-fit failure; review before further repeats.'}
                        Save-ECCampaignState -State $live
                    }
                }catch{
                    $job.Status='HeldForRepair';$job.LastError=$_.Exception.Message;$job.CompletedAt=(Get-Date).ToString('o')
                    $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;Status='HeldForRepair';Error=$job.LastError;CompletedAt=$job.CompletedAt})
                    $shared=($job.LastError -match '(?i)model identity|api identity|ownership|pid.*mismatch|port.*owner|process.*changed')
                    if($shared){foreach($dependent in @($live.Jobs|Where-Object {$_.ModelId -eq $modelId -and $_.Status -eq 'Queued'})){$dependent.Status='HeldForRepair';$dependent.HoldReason='Shared runtime identity/ownership failure; dependent model lane held.'}}
                    else{foreach($sibling in @($live.Jobs|Where-Object {$_.ModelId -eq $modelId -and $_.SceneId -eq $job.SceneId -and $_.Status -eq 'Queued'})){$sibling.Status='HeldForRepair';$sibling.HoldReason='Scene-specific context/prompt/transport failure.'}}
                    Save-ECCampaignState -State $live
                    Write-Host ('Held '+$job.LaneId+': '+$job.LastError) -ForegroundColor Red
                }
            }
        }finally{
            if($started){try{Stop-ECQwenRuntime -Runtime $runtime|Out-Null}catch{Write-Host ('CRITICAL: explicit unload/stop not confirmed; server state retained. '+$_.Exception.Message) -ForegroundColor Red}}
            try{$restore=Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace;Write-Host ('Processor ceiling restore: '+$restore.Status+' | '+$restore.Message) -ForegroundColor Green}
            catch{Write-Host ('CRITICAL: exact processor ceiling restore failed; recovery journal preserved: '+$_.Exception.Message) -ForegroundColor Red;throw}
        }
    }
}
function Release-ECQwenFullQueue {
    param([string]$ModelId)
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
    $jobs=@($state.Jobs|Where-Object {$_.Phase -eq 'NEMOTRON_CONDITIONAL' -and $_.Status -eq 'HeldForReview'})
    if($jobs.Count -ne 6){throw 'Conditional Nemotron batch not found or already released.'}
    $answer=Read-Host 'After reviewing N0 vs N4, type APPROVE to release six one-factor follow-ups'
    if($answer -cne 'APPROVE'){return}
    foreach($job in $jobs){$job.Status='Queued';$job.HoldReason='Human review approved the conditional one-factor follow-up.'}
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
    $review=[pscustomobject]@{RunId=$RunId;Decision=$Decision;Comment=$Comment;ReviewedAt=(Get-Date).ToString('o');Reviewer='Local operator'}
    $reviewPath=Join-Path $script:ECReviewRoot ($RunId+'.review.json')
    Write-ECJson -Object $review -Path $reviewPath -NoOverwrite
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
    $model=Get-ECQwenDefinition -ModelId 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS'
    $life=Join-Path $script:ECQwenModuleRoot 'Qwen4RustingStrataLifecycle.ps1'
    if(-not(Test-Path -LiteralPath $life -PathType Leaf)){throw 'Qwen4 lifecycle adapter is missing.'}
    . $life
    $gatePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataGate.json'
    $statePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataServer.json'
    $result=Invoke-Qwen4TechnicalQualification -WorkspaceRoot $script:ECWorkspace -ModelDefinition $model -GatePath $gatePath -StatePath $statePath -RunRoot $script:ECRunRoot
    $state=Get-ECState
    foreach($job in @($state.Jobs|Where-Object {$_.Phase -eq 'QWEN_PILOT_Q4' -and $_.Status -eq 'HeldForRepair'})){$job.Status='Queued';$job.HoldReason='Technical Qwen4 exact-input/runtime/API/unload/stop qualification passed.'}
    Save-ECCampaignState -State $state
    Write-Host 'Qwen4 cleared for its seven-request semantic pilot only.' -ForegroundColor Green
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
    $packet=[pscustomobject]@{CampaignId=$state.CampaignId;CreatedAt=(Get-Date).ToString('o');ManifestSHA256=$script:ECManifestHash;RunnerSHA256=$script:ECRunnerHash;PilotReviews=$state.PilotReviews;WinnerSelections=$state.WinnerSelections;Runs=$records}
    $path=Join-Path $script:ECReviewRoot ('CampaignReview_'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.json')
    Write-ECJson -Object $packet -Path $path -NoOverwrite
    Write-Host ('Review packet created: '+$path) -ForegroundColor Green
    Start-Process -FilePath 'explorer.exe' -ArgumentList ('"'+$script:ECReviewRoot+'"')|Out-Null
}
function Invoke-ECQwenPilot36 {Invoke-ECQwenPhase -Phase 'QWEN_PILOT_Q36'}
function Invoke-ECQwenPilot4 {Invoke-ECQwenPhase -Phase 'QWEN_PILOT_Q4'}
function Invoke-ECQwenFull36 {Invoke-ECQwenPhase -Phase 'QWEN_FULL_Q36'}
function Invoke-ECQwenFull4 {Invoke-ECQwenPhase -Phase 'QWEN_FULL_Q4'}
})
    if($pid8081 -gt 0 -or $processes.Count -gt 0){
        $details=@()
        if($pid8081 -gt 0){$details+=('8081 listener PID '+$pid8081)}
        foreach($p in $processes){$details+=($p.ProcessName+' PID '+$p.Id)}
        throw ('Qwen/RustingStrata runtime is still active or has ambiguous ownership. No KoboldCpp/pipeline generation was started: '+($details -join '; '))
    }
}
function Assert-ECNoKoboldRuntime {
    $pid5001=Get-ECListenerPid -Port 5001
    $processes=@(Get-Process -ErrorAction SilentlyContinue|Where-Object {$_.ProcessName -match '^koboldcpp(-.*)?
    param([string]$ModelId)
    $hits=@($script:ECManifest.QwenModels|Where-Object {$_.ModelId -eq $ModelId})
    if($hits.Count -ne 1){throw ('Qwen model is not uniquely registered: '+$ModelId)}
    return $hits[0]
}
function Get-ECQwenRuntimeInfo {
    param([string]$ModelId)
    if($ModelId -like 'Qwen3.6*'){
        $life=Join-Path $script:ECQwenModuleRoot 'RustingStrataLifecycle.ps1'
        $gatePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen36RustingStrata189Gate.json'
        $statePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen36RustingStrata189Server.json'
        if(-not(Test-Path -LiteralPath $life -PathType Leaf)){throw 'Qwen3.6 RustingStrata lifecycle module is missing.'}
        . $life
        $gate=Test-Qwen36Gate -GatePath $gatePath
        if([string]$gate.RuntimeId -ne 'RustingStrata-1.8.9-Vulkan'){throw 'Qwen3.6 runtime gate is not the required 1.8.9 Vulkan target.'}
        return [pscustomobject]@{Kind='Qwen36';Api='http://127.0.0.1:8081';Gate=$gate;GatePath=$gatePath;StatePath=$statePath;ModelApiName='Qwen3.6-35B-A3B-UD-Q2_K_XL';RuntimeId=$gate.RuntimeId;RuntimeSHA256=$gate.RuntimeSha256;ModelSHA256=$gate.ModelSha256;Context=4096}
    }
    $life=Join-Path $script:ECQwenModuleRoot 'Qwen4RustingStrataLifecycle.ps1'
    $gatePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataGate.json'
    $statePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataServer.json'
    if(-not(Test-Path -LiteralPath $life -PathType Leaf)){throw 'Qwen4 RustingStrata lifecycle module is missing.'}
    . $life
    $model=Get-ECQwenDefinition -ModelId $ModelId
    $gate=Test-Qwen4Gate -GatePath $gatePath -WorkspaceRoot $script:ECWorkspace -ModelDefinition $model
    return [pscustomobject]@{Kind='Qwen4';Api='http://127.0.0.1:8081';Gate=$gate;GatePath=$gatePath;StatePath=$statePath;ModelApiName='Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS';RuntimeId=$gate.RuntimeId;RuntimeSHA256=$gate.Runtime.Sha256;ModelSHA256=$gate.FirstShard.Sha256;Context=4096}
}
function Start-ECQwenRuntime {
    param($Runtime)
    if($Runtime.Kind -eq 'Qwen36'){[void](Start-Qwen36Server -GatePath $Runtime.GatePath -StatePath $Runtime.StatePath -RunRoot $script:ECRunRoot -ContextTokens 4096)}
    else{[void](Start-Qwen4Server -WorkspaceRoot $script:ECWorkspace -GatePath $Runtime.GatePath -StatePath $Runtime.StatePath -RunRoot $script:ECRunRoot -ContextTokens 4096)}
    $modelList=Invoke-RestMethod -Uri ($Runtime.Api+'/v1/models') -Method Get -TimeoutSec 20
    $data=@(Get-ECProperty -Object $modelList -Name 'data' -Default @())
    if($data.Count -lt 1){throw 'Qwen server did not expose an API model identity.'}
    $apiModel=[string](Get-ECProperty -Object $data[0] -Name 'id' -Default '')
    if($apiModel.IndexOf([string]$Runtime.ModelApiName,[StringComparison]::OrdinalIgnoreCase) -lt 0){throw ('Qwen API model identity mismatch: '+$apiModel)}
    $props=Invoke-RestMethod -Uri ($Runtime.Api+'/props') -Method Get -TimeoutSec 20
    $settings=Get-ECProperty -Object $props -Name 'default_generation_settings' -Default $null
    $ctx=[int](Get-ECProperty -Object $settings -Name 'n_ctx' -Default 0)
    if($ctx -ne 4096){throw ('Qwen context must be 4096; found '+$ctx)}
    if($null -ne $props.PSObject.Properties['total_slots'] -and [int]$props.total_slots -ne 1){throw ('Serial campaign requires one model slot; found '+$props.total_slots)}
    $Runtime|Add-Member -NotePropertyName ApiModelId -NotePropertyValue $apiModel -Force
    return $Runtime
}
function Stop-ECQwenRuntime {
    param($Runtime)
    if($Runtime.Kind -eq 'Qwen36'){Stop-Qwen36Server -StatePath $Runtime.StatePath}
    else{Stop-Qwen4Server -StatePath $Runtime.StatePath}
}
function Get-ECQwenTokenCount {
    param($Runtime,$Scene)
    $body=@{content=([string]$Scene.SystemPrompt+[Environment]::NewLine+[Environment]::NewLine+[string]$Scene.UserPrompt);add_special=$true;with_pieces=$false}
    $r=Invoke-RestMethod -Uri ($Runtime.Api+'/tokenize') -Method Post -ContentType 'application/json' -Body ($body|ConvertTo-Json -Depth 10) -TimeoutSec 60
    $tokens=Get-ECProperty -Object $r -Name 'tokens' -Default $null
    if($null -eq $tokens){throw 'RustingStrata /tokenize omitted its tokens field.'}
    if($tokens -is [int] -or $tokens -is [long]){$count=[int]$tokens}else{$count=@($tokens).Count}
    if($count -lt 1){throw 'RustingStrata /tokenize returned no tokens.'}
    return $count
}
function Invoke-ECQwenJob {
    param($Runtime,$Job,$SceneInfo)
    $scene=$SceneInfo.Scene
    $tokenCount=Get-ECQwenTokenCount -Runtime $Runtime -Scene $scene
    $reserve=[int]$script:ECManifest.ContextPlanner.PromptTemplateReserveTokens
    $safety=[int]$script:ECManifest.ContextPlanner.SafetyMarginTokens
    $required=$tokenCount+$reserve+[int]$scene.MaxTokens+$safety
    if($required -gt [int]$Runtime.Context){throw ('ContextFitFailure: tokenize('+ $tokenCount +') + template reserve '+$reserve+' + requested output '+$scene.MaxTokens+' + safety '+$safety+' exceeds context '+$Runtime.Context+'.')}
    $body=[ordered]@{
        model=[string]$Runtime.ApiModelId
        messages=@(@{role='system';content=[string]$scene.SystemPrompt},@{role='user';content=[string]$scene.UserPrompt})
        max_tokens=[int]$scene.MaxTokens
        stream=$false
    }
    foreach($p in $Job.Parameters.PSObject.Properties){$body[$p.Name]=$p.Value}
    $requestJson=ConvertTo-ECJson -Object $body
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
    if($null -ne $actualPrompt){$actualFit=([int]$actualPrompt+[int]$scene.MaxTokens+$safety -le [int]$Runtime.Context)}
    $warnings=New-Object System.Collections.ArrayList
    if($finish -ne 'stop'){[void]$warnings.Add(('finish_reason is not stop: '+$finish))}
    if($null -eq $actualPrompt){[void]$warnings.Add('usage.prompt_tokens absent; template fit remains provisional.')}
    elseif(-not $actualFit){[void]$warnings.Add('Actual prompt usage plus requested output and safety exceeds qualified context.')}
    if([string]::IsNullOrWhiteSpace($visible)){[void]$warnings.Add('Visible assistant content is empty.')}
    $status='Completed';if($warnings.Count -gt 0){$status='CompletedWithWarnings'}
    $pacingDecision=Get-LocalAIThermalPacingDecision -GenerationSeconds ((Get-Date)-$start).TotalSeconds -PromptTokens $(if($null -ne $actualPrompt){[int]$actualPrompt}else{[int]$tokenCount}) -CompletionTokens $(if($null -ne $completion){[int]$completion}else{0}) -ConsecutiveHeavyRuns $script:ECConsecutiveHeavyRuns -TelemetryStatus 'Unavailable_TimerFallback'
    if($pacingDecision.WorkloadClass -in @('Heavy','VeryHeavy')){$script:ECConsecutiveHeavyRuns++}else{$script:ECConsecutiveHeavyRuns=0}
    $pacingWait=Wait-LocalAIThermalPacing -Decision $pacingDecision -Label ($Job.ModelId+'/'+$Job.SceneId)
    $runId=(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
    $promptHash=Get-ECHashText -Text (([string]$scene.SystemPrompt)+[Environment]::NewLine+[string]$scene.UserPrompt)
    $record=[pscustomobject]@{
        SchemaVersion=1;RunId=$runId;CampaignId=$script:ECManifest.CampaignId;Phase=$Job.Phase;LaneId=$Job.LaneId;LaneType=$Job.LaneType
        ModelId=$Job.ModelId;ModelSHA256=$Runtime.ModelSHA256;RuntimeId=$Runtime.RuntimeId;RuntimeSHA256=$Runtime.RuntimeSHA256;ApiModelId=$Runtime.ApiModelId
        SceneId=$Job.SceneId;ScenePath=$SceneInfo.Path;SceneSHA256=$SceneInfo.SHA256;PromptSHA256=$promptHash
        PresetId=$Job.PresetId;PresetParameters=$Job.Parameters;PresetApplicationStatus='Request fields serialized; runtime effect not independently confirmed'
        Repetition=$Job.Repetition;ContextTokens=$Runtime.Context;TokenizerContentTokens=$tokenCount;TemplateReserveTokens=$reserve;ActualPromptTokens=$actualPrompt
        RequestedMaxTokens=$scene.MaxTokens;CompletionTokens=$completion;ContextFitConfirmed=[bool]$actualFit
        Request=$body;RequestJSON=$requestJson;RequestSHA256=(Get-ECHashText -Text $requestJson);Response=$response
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
    if($queued.Count -eq 0){Write-Host ('No queued Qwen jobs in '+$Phase+'.') -ForegroundColor Yellow;return}
    $models=@($queued|Select-Object -ExpandProperty ModelId -Unique)
    foreach($modelId in $models){
        $runtime=Get-ECQwenRuntimeInfo -ModelId $modelId
        $modelJobs=@($queued|Where-Object {$_.ModelId -eq $modelId})
        $ceiling=Start-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace -MaximumPerformancePercent ([int]$script:ECManifest.ExecutionPolicy.ProcessorMaximumPerformanceCeilingPercent)
        $started=$false
        try{
            $runtime=Start-ECQwenRuntime -Runtime $runtime
            $started=$true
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
                        foreach($sibling in @($live.Jobs|Where-Object {$_.ModelId -eq $modelId -and $_.SceneId -eq $job.SceneId -and $_.Status -eq 'Queued'})){$sibling.Status='HeldForRepair';$sibling.HoldReason='Same-scene warning/truncation/context-fit failure; review before further repeats.'}
                        Save-ECCampaignState -State $live
                    }
                }catch{
                    $job.Status='HeldForRepair';$job.LastError=$_.Exception.Message;$job.CompletedAt=(Get-Date).ToString('o')
                    $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;Status='HeldForRepair';Error=$job.LastError;CompletedAt=$job.CompletedAt})
                    $shared=($job.LastError -match '(?i)model identity|api identity|ownership|pid.*mismatch|port.*owner|process.*changed')
                    if($shared){foreach($dependent in @($live.Jobs|Where-Object {$_.ModelId -eq $modelId -and $_.Status -eq 'Queued'})){$dependent.Status='HeldForRepair';$dependent.HoldReason='Shared runtime identity/ownership failure; dependent model lane held.'}}
                    else{foreach($sibling in @($live.Jobs|Where-Object {$_.ModelId -eq $modelId -and $_.SceneId -eq $job.SceneId -and $_.Status -eq 'Queued'})){$sibling.Status='HeldForRepair';$sibling.HoldReason='Scene-specific context/prompt/transport failure.'}}
                    Save-ECCampaignState -State $live
                    Write-Host ('Held '+$job.LaneId+': '+$job.LastError) -ForegroundColor Red
                }
            }
        }finally{
            if($started){try{Stop-ECQwenRuntime -Runtime $runtime|Out-Null}catch{Write-Host ('CRITICAL: explicit unload/stop not confirmed; server state retained. '+$_.Exception.Message) -ForegroundColor Red}}
            try{$restore=Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace;Write-Host ('Processor ceiling restore: '+$restore.Status+' | '+$restore.Message) -ForegroundColor Green}
            catch{Write-Host ('CRITICAL: exact processor ceiling restore failed; recovery journal preserved: '+$_.Exception.Message) -ForegroundColor Red;throw}
        }
    }
}
function Release-ECQwenFullQueue {
    param([string]$ModelId)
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
    $jobs=@($state.Jobs|Where-Object {$_.Phase -eq 'NEMOTRON_CONDITIONAL' -and $_.Status -eq 'HeldForReview'})
    if($jobs.Count -ne 6){throw 'Conditional Nemotron batch not found or already released.'}
    $answer=Read-Host 'After reviewing N0 vs N4, type APPROVE to release six one-factor follow-ups'
    if($answer -cne 'APPROVE'){return}
    foreach($job in $jobs){$job.Status='Queued';$job.HoldReason='Human review approved the conditional one-factor follow-up.'}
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
    $review=[pscustomobject]@{RunId=$RunId;Decision=$Decision;Comment=$Comment;ReviewedAt=(Get-Date).ToString('o');Reviewer='Local operator'}
    $reviewPath=Join-Path $script:ECReviewRoot ($RunId+'.review.json')
    Write-ECJson -Object $review -Path $reviewPath -NoOverwrite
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
    $model=Get-ECQwenDefinition -ModelId 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS'
    $life=Join-Path $script:ECQwenModuleRoot 'Qwen4RustingStrataLifecycle.ps1'
    if(-not(Test-Path -LiteralPath $life -PathType Leaf)){throw 'Qwen4 lifecycle adapter is missing.'}
    . $life
    $gatePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataGate.json'
    $statePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataServer.json'
    $result=Invoke-Qwen4TechnicalQualification -WorkspaceRoot $script:ECWorkspace -ModelDefinition $model -GatePath $gatePath -StatePath $statePath -RunRoot $script:ECRunRoot
    $state=Get-ECState
    foreach($job in @($state.Jobs|Where-Object {$_.Phase -eq 'QWEN_PILOT_Q4' -and $_.Status -eq 'HeldForRepair'})){$job.Status='Queued';$job.HoldReason='Technical Qwen4 exact-input/runtime/API/unload/stop qualification passed.'}
    Save-ECCampaignState -State $state
    Write-Host 'Qwen4 cleared for its seven-request semantic pilot only.' -ForegroundColor Green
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
    $packet=[pscustomobject]@{CampaignId=$state.CampaignId;CreatedAt=(Get-Date).ToString('o');ManifestSHA256=$script:ECManifestHash;RunnerSHA256=$script:ECRunnerHash;PilotReviews=$state.PilotReviews;WinnerSelections=$state.WinnerSelections;Runs=$records}
    $path=Join-Path $script:ECReviewRoot ('CampaignReview_'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.json')
    Write-ECJson -Object $packet -Path $path -NoOverwrite
    Write-Host ('Review packet created: '+$path) -ForegroundColor Green
    Start-Process -FilePath 'explorer.exe' -ArgumentList ('"'+$script:ECReviewRoot+'"')|Out-Null
}
function Invoke-ECQwenPilot36 {Invoke-ECQwenPhase -Phase 'QWEN_PILOT_Q36'}
function Invoke-ECQwenPilot4 {Invoke-ECQwenPhase -Phase 'QWEN_PILOT_Q4'}
function Invoke-ECQwenFull36 {Invoke-ECQwenPhase -Phase 'QWEN_FULL_Q36'}
function Invoke-ECQwenFull4 {Invoke-ECQwenPhase -Phase 'QWEN_FULL_Q4'}
})
    if($pid5001 -gt 0 -or $processes.Count -gt 0){
        $details=@()
        if($pid5001 -gt 0){$details+=('5001 listener PID '+$pid5001)}
        foreach($p in $processes){$details+=($p.ProcessName+' PID '+$p.Id)}
        throw ('KoboldCpp is still active or has ambiguous ownership. No RustingStrata Qwen process was started: '+($details -join '; '))
    }
}
function Get-ECQwenDefinition {
    param([string]$ModelId)
    $hits=@($script:ECManifest.QwenModels|Where-Object {$_.ModelId -eq $ModelId})
    if($hits.Count -ne 1){throw ('Qwen model is not uniquely registered: '+$ModelId)}
    return $hits[0]
}
function Get-ECQwenRuntimeInfo {
    param([string]$ModelId)
    if($ModelId -like 'Qwen3.6*'){
        $life=Join-Path $script:ECQwenModuleRoot 'RustingStrataLifecycle.ps1'
        $gatePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen36RustingStrata189Gate.json'
        $statePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen36RustingStrata189Server.json'
        if(-not(Test-Path -LiteralPath $life -PathType Leaf)){throw 'Qwen3.6 RustingStrata lifecycle module is missing.'}
        . $life
        $gate=Test-Qwen36Gate -GatePath $gatePath
        if([string]$gate.RuntimeId -ne 'RustingStrata-1.8.9-Vulkan'){throw 'Qwen3.6 runtime gate is not the required 1.8.9 Vulkan target.'}
        return [pscustomobject]@{Kind='Qwen36';Api='http://127.0.0.1:8081';Gate=$gate;GatePath=$gatePath;StatePath=$statePath;ModelApiName='Qwen3.6-35B-A3B-UD-Q2_K_XL';RuntimeId=$gate.RuntimeId;RuntimeSHA256=$gate.RuntimeSha256;ModelSHA256=$gate.ModelSha256;Context=4096}
    }
    $life=Join-Path $script:ECQwenModuleRoot 'Qwen4RustingStrataLifecycle.ps1'
    $gatePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataGate.json'
    $statePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataServer.json'
    if(-not(Test-Path -LiteralPath $life -PathType Leaf)){throw 'Qwen4 RustingStrata lifecycle module is missing.'}
    . $life
    $model=Get-ECQwenDefinition -ModelId $ModelId
    $gate=Test-Qwen4Gate -GatePath $gatePath -WorkspaceRoot $script:ECWorkspace -ModelDefinition $model
    return [pscustomobject]@{Kind='Qwen4';Api='http://127.0.0.1:8081';Gate=$gate;GatePath=$gatePath;StatePath=$statePath;ModelApiName='Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS';RuntimeId=$gate.RuntimeId;RuntimeSHA256=$gate.Runtime.Sha256;ModelSHA256=$gate.FirstShard.Sha256;Context=4096}
}
function Start-ECQwenRuntime {
    param($Runtime)
    if($Runtime.Kind -eq 'Qwen36'){[void](Start-Qwen36Server -GatePath $Runtime.GatePath -StatePath $Runtime.StatePath -RunRoot $script:ECRunRoot -ContextTokens 4096)}
    else{[void](Start-Qwen4Server -WorkspaceRoot $script:ECWorkspace -GatePath $Runtime.GatePath -StatePath $Runtime.StatePath -RunRoot $script:ECRunRoot -ContextTokens 4096)}
    $modelList=Invoke-RestMethod -Uri ($Runtime.Api+'/v1/models') -Method Get -TimeoutSec 20
    $data=@(Get-ECProperty -Object $modelList -Name 'data' -Default @())
    if($data.Count -lt 1){throw 'Qwen server did not expose an API model identity.'}
    $apiModel=[string](Get-ECProperty -Object $data[0] -Name 'id' -Default '')
    if($apiModel.IndexOf([string]$Runtime.ModelApiName,[StringComparison]::OrdinalIgnoreCase) -lt 0){throw ('Qwen API model identity mismatch: '+$apiModel)}
    $props=Invoke-RestMethod -Uri ($Runtime.Api+'/props') -Method Get -TimeoutSec 20
    $settings=Get-ECProperty -Object $props -Name 'default_generation_settings' -Default $null
    $ctx=[int](Get-ECProperty -Object $settings -Name 'n_ctx' -Default 0)
    if($ctx -ne 4096){throw ('Qwen context must be 4096; found '+$ctx)}
    if($null -ne $props.PSObject.Properties['total_slots'] -and [int]$props.total_slots -ne 1){throw ('Serial campaign requires one model slot; found '+$props.total_slots)}
    $Runtime|Add-Member -NotePropertyName ApiModelId -NotePropertyValue $apiModel -Force
    return $Runtime
}
function Stop-ECQwenRuntime {
    param($Runtime)
    if($Runtime.Kind -eq 'Qwen36'){Stop-Qwen36Server -StatePath $Runtime.StatePath}
    else{Stop-Qwen4Server -StatePath $Runtime.StatePath}
}
function Get-ECQwenTokenCount {
    param($Runtime,$Scene)
    $body=@{content=([string]$Scene.SystemPrompt+[Environment]::NewLine+[Environment]::NewLine+[string]$Scene.UserPrompt);add_special=$true;with_pieces=$false}
    $r=Invoke-RestMethod -Uri ($Runtime.Api+'/tokenize') -Method Post -ContentType 'application/json' -Body ($body|ConvertTo-Json -Depth 10) -TimeoutSec 60
    $tokens=Get-ECProperty -Object $r -Name 'tokens' -Default $null
    if($null -eq $tokens){throw 'RustingStrata /tokenize omitted its tokens field.'}
    if($tokens -is [int] -or $tokens -is [long]){$count=[int]$tokens}else{$count=@($tokens).Count}
    if($count -lt 1){throw 'RustingStrata /tokenize returned no tokens.'}
    return $count
}
function Invoke-ECQwenJob {
    param($Runtime,$Job,$SceneInfo)
    $scene=$SceneInfo.Scene
    $tokenCount=Get-ECQwenTokenCount -Runtime $Runtime -Scene $scene
    $reserve=[int]$script:ECManifest.ContextPlanner.PromptTemplateReserveTokens
    $safety=[int]$script:ECManifest.ContextPlanner.SafetyMarginTokens
    $required=$tokenCount+$reserve+[int]$scene.MaxTokens+$safety
    if($required -gt [int]$Runtime.Context){throw ('ContextFitFailure: tokenize('+ $tokenCount +') + template reserve '+$reserve+' + requested output '+$scene.MaxTokens+' + safety '+$safety+' exceeds context '+$Runtime.Context+'.')}
    $body=[ordered]@{
        model=[string]$Runtime.ApiModelId
        messages=@(@{role='system';content=[string]$scene.SystemPrompt},@{role='user';content=[string]$scene.UserPrompt})
        max_tokens=[int]$scene.MaxTokens
        stream=$false
    }
    foreach($p in $Job.Parameters.PSObject.Properties){$body[$p.Name]=$p.Value}
    $requestJson=ConvertTo-ECJson -Object $body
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
    if($null -ne $actualPrompt){$actualFit=([int]$actualPrompt+[int]$scene.MaxTokens+$safety -le [int]$Runtime.Context)}
    $warnings=New-Object System.Collections.ArrayList
    if($finish -ne 'stop'){[void]$warnings.Add(('finish_reason is not stop: '+$finish))}
    if($null -eq $actualPrompt){[void]$warnings.Add('usage.prompt_tokens absent; template fit remains provisional.')}
    elseif(-not $actualFit){[void]$warnings.Add('Actual prompt usage plus requested output and safety exceeds qualified context.')}
    if([string]::IsNullOrWhiteSpace($visible)){[void]$warnings.Add('Visible assistant content is empty.')}
    $status='Completed';if($warnings.Count -gt 0){$status='CompletedWithWarnings'}
    $pacingDecision=Get-LocalAIThermalPacingDecision -GenerationSeconds ((Get-Date)-$start).TotalSeconds -PromptTokens $(if($null -ne $actualPrompt){[int]$actualPrompt}else{[int]$tokenCount}) -CompletionTokens $(if($null -ne $completion){[int]$completion}else{0}) -ConsecutiveHeavyRuns $script:ECConsecutiveHeavyRuns -TelemetryStatus 'Unavailable_TimerFallback'
    if($pacingDecision.WorkloadClass -in @('Heavy','VeryHeavy')){$script:ECConsecutiveHeavyRuns++}else{$script:ECConsecutiveHeavyRuns=0}
    $pacingWait=Wait-LocalAIThermalPacing -Decision $pacingDecision -Label ($Job.ModelId+'/'+$Job.SceneId)
    $runId=(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
    $promptHash=Get-ECHashText -Text (([string]$scene.SystemPrompt)+[Environment]::NewLine+[string]$scene.UserPrompt)
    $record=[pscustomobject]@{
        SchemaVersion=1;RunId=$runId;CampaignId=$script:ECManifest.CampaignId;Phase=$Job.Phase;LaneId=$Job.LaneId;LaneType=$Job.LaneType
        ModelId=$Job.ModelId;ModelSHA256=$Runtime.ModelSHA256;RuntimeId=$Runtime.RuntimeId;RuntimeSHA256=$Runtime.RuntimeSHA256;ApiModelId=$Runtime.ApiModelId
        SceneId=$Job.SceneId;ScenePath=$SceneInfo.Path;SceneSHA256=$SceneInfo.SHA256;PromptSHA256=$promptHash
        PresetId=$Job.PresetId;PresetParameters=$Job.Parameters;PresetApplicationStatus='Request fields serialized; runtime effect not independently confirmed'
        Repetition=$Job.Repetition;ContextTokens=$Runtime.Context;TokenizerContentTokens=$tokenCount;TemplateReserveTokens=$reserve;ActualPromptTokens=$actualPrompt
        RequestedMaxTokens=$scene.MaxTokens;CompletionTokens=$completion;ContextFitConfirmed=[bool]$actualFit
        Request=$body;RequestJSON=$requestJson;RequestSHA256=(Get-ECHashText -Text $requestJson);Response=$response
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
    if($queued.Count -eq 0){Write-Host ('No queued Qwen jobs in '+$Phase+'.') -ForegroundColor Yellow;return}
    $models=@($queued|Select-Object -ExpandProperty ModelId -Unique)
    foreach($modelId in $models){
        $runtime=Get-ECQwenRuntimeInfo -ModelId $modelId
        $modelJobs=@($queued|Where-Object {$_.ModelId -eq $modelId})
        $ceiling=Start-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace -MaximumPerformancePercent ([int]$script:ECManifest.ExecutionPolicy.ProcessorMaximumPerformanceCeilingPercent)
        $started=$false
        try{
            $runtime=Start-ECQwenRuntime -Runtime $runtime
            $started=$true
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
                        foreach($sibling in @($live.Jobs|Where-Object {$_.ModelId -eq $modelId -and $_.SceneId -eq $job.SceneId -and $_.Status -eq 'Queued'})){$sibling.Status='HeldForRepair';$sibling.HoldReason='Same-scene warning/truncation/context-fit failure; review before further repeats.'}
                        Save-ECCampaignState -State $live
                    }
                }catch{
                    $job.Status='HeldForRepair';$job.LastError=$_.Exception.Message;$job.CompletedAt=(Get-Date).ToString('o')
                    $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;Status='HeldForRepair';Error=$job.LastError;CompletedAt=$job.CompletedAt})
                    $shared=($job.LastError -match '(?i)model identity|api identity|ownership|pid.*mismatch|port.*owner|process.*changed')
                    if($shared){foreach($dependent in @($live.Jobs|Where-Object {$_.ModelId -eq $modelId -and $_.Status -eq 'Queued'})){$dependent.Status='HeldForRepair';$dependent.HoldReason='Shared runtime identity/ownership failure; dependent model lane held.'}}
                    else{foreach($sibling in @($live.Jobs|Where-Object {$_.ModelId -eq $modelId -and $_.SceneId -eq $job.SceneId -and $_.Status -eq 'Queued'})){$sibling.Status='HeldForRepair';$sibling.HoldReason='Scene-specific context/prompt/transport failure.'}}
                    Save-ECCampaignState -State $live
                    Write-Host ('Held '+$job.LaneId+': '+$job.LastError) -ForegroundColor Red
                }
            }
        }finally{
            if($started){try{Stop-ECQwenRuntime -Runtime $runtime|Out-Null}catch{Write-Host ('CRITICAL: explicit unload/stop not confirmed; server state retained. '+$_.Exception.Message) -ForegroundColor Red}}
            try{$restore=Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace;Write-Host ('Processor ceiling restore: '+$restore.Status+' | '+$restore.Message) -ForegroundColor Green}
            catch{Write-Host ('CRITICAL: exact processor ceiling restore failed; recovery journal preserved: '+$_.Exception.Message) -ForegroundColor Red;throw}
        }
    }
}
function Release-ECQwenFullQueue {
    param([string]$ModelId)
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
    $jobs=@($state.Jobs|Where-Object {$_.Phase -eq 'NEMOTRON_CONDITIONAL' -and $_.Status -eq 'HeldForReview'})
    if($jobs.Count -ne 6){throw 'Conditional Nemotron batch not found or already released.'}
    $answer=Read-Host 'After reviewing N0 vs N4, type APPROVE to release six one-factor follow-ups'
    if($answer -cne 'APPROVE'){return}
    foreach($job in $jobs){$job.Status='Queued';$job.HoldReason='Human review approved the conditional one-factor follow-up.'}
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
    $review=[pscustomobject]@{RunId=$RunId;Decision=$Decision;Comment=$Comment;ReviewedAt=(Get-Date).ToString('o');Reviewer='Local operator'}
    $reviewPath=Join-Path $script:ECReviewRoot ($RunId+'.review.json')
    Write-ECJson -Object $review -Path $reviewPath -NoOverwrite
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
    $model=Get-ECQwenDefinition -ModelId 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS'
    $life=Join-Path $script:ECQwenModuleRoot 'Qwen4RustingStrataLifecycle.ps1'
    if(-not(Test-Path -LiteralPath $life -PathType Leaf)){throw 'Qwen4 lifecycle adapter is missing.'}
    . $life
    $gatePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataGate.json'
    $statePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataServer.json'
    $result=Invoke-Qwen4TechnicalQualification -WorkspaceRoot $script:ECWorkspace -ModelDefinition $model -GatePath $gatePath -StatePath $statePath -RunRoot $script:ECRunRoot
    $state=Get-ECState
    foreach($job in @($state.Jobs|Where-Object {$_.Phase -eq 'QWEN_PILOT_Q4' -and $_.Status -eq 'HeldForRepair'})){$job.Status='Queued';$job.HoldReason='Technical Qwen4 exact-input/runtime/API/unload/stop qualification passed.'}
    Save-ECCampaignState -State $state
    Write-Host 'Qwen4 cleared for its seven-request semantic pilot only.' -ForegroundColor Green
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
    $packet=[pscustomobject]@{CampaignId=$state.CampaignId;CreatedAt=(Get-Date).ToString('o');ManifestSHA256=$script:ECManifestHash;RunnerSHA256=$script:ECRunnerHash;PilotReviews=$state.PilotReviews;WinnerSelections=$state.WinnerSelections;Runs=$records}
    $path=Join-Path $script:ECReviewRoot ('CampaignReview_'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.json')
    Write-ECJson -Object $packet -Path $path -NoOverwrite
    Write-Host ('Review packet created: '+$path) -ForegroundColor Green
    Start-Process -FilePath 'explorer.exe' -ArgumentList ('"'+$script:ECReviewRoot+'"')|Out-Null
}
function Invoke-ECQwenPilot36 {Invoke-ECQwenPhase -Phase 'QWEN_PILOT_Q36'}
function Invoke-ECQwenPilot4 {Invoke-ECQwenPhase -Phase 'QWEN_PILOT_Q4'}
function Invoke-ECQwenFull36 {Invoke-ECQwenPhase -Phase 'QWEN_FULL_Q36'}
function Invoke-ECQwenFull4 {Invoke-ECQwenPhase -Phase 'QWEN_FULL_Q4'}
