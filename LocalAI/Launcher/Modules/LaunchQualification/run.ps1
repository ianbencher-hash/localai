[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$WorkspaceRoot,
    [Parameter(Mandatory=$true)][string]$ModuleRoot
)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$WorkspaceRoot=[System.IO.Path]::GetFullPath($WorkspaceRoot)
$enginePath=Join-Path $WorkspaceRoot 'Launcher\Engine\PipelineEngine.ps1'
$utilityPath=Join-Path $WorkspaceRoot 'Launcher\Engine\Benchmarks\StandaloneBenchmarkUtilities.ps1'
$runtimePath=Join-Path $WorkspaceRoot 'Launcher\Modules\RuntimeManager\run.ps1'
$registryPath=Join-Path $WorkspaceRoot 'Config\Benchmarks\Standalone\Registry.json'
$queuePath=Join-Path $WorkspaceRoot 'Launcher\State\StandaloneBenchmarkQueue.json'
$qualificationRoot=Join-Path $WorkspaceRoot 'Launcher\State\LaunchQualification'
$planPath=Join-Path $qualificationRoot 'NightlyPlan.json'
$runRoot=Join-Path $WorkspaceRoot 'Logs\Benchmarks\StandaloneModel'
$diagnosticRoot=Join-Path $WorkspaceRoot 'Logs\Diagnostics\LaunchQualification'
$variantRoot=Join-Path $WorkspaceRoot 'Config\ModelProfiles\KoboldCpp\Variants'
foreach($path in @($qualificationRoot,$runRoot,$diagnosticRoot,$variantRoot,(Split-Path -Parent $queuePath))){
    if(-not(Test-Path -LiteralPath $path -PathType Container)){New-Item -ItemType Directory -Path $path -Force|Out-Null}
}
foreach($path in @($enginePath,$utilityPath,$runtimePath,$registryPath)){
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw "Required LocalAI source is missing: $path"}
}
. $enginePath
. $utilityPath
. $runtimePath -WorkspaceRoot $WorkspaceRoot -ModuleRoot (Split-Path -Parent $runtimePath) -LibraryMode
$config=Get-LocalAIJsonFile -Path (Join-Path $WorkspaceRoot 'Config\Launcher.json')
$apiHost='127.0.0.1';$apiPort=5001;$apiKey=''
if($config.PSObject.Properties.Name -contains 'KoboldCppHost' -and $config.KoboldCppHost){$apiHost=[string]$config.KoboldCppHost}
if($config.PSObject.Properties.Name -contains 'KoboldCppPort' -and $config.KoboldCppPort){$apiPort=[int]$config.KoboldCppPort}
if($config.PSObject.Properties.Name -contains 'KoboldCppApiKey' -and $config.KoboldCppApiKey){$apiKey=[string]$config.KoboldCppApiKey}
if($apiHost -notin @('127.0.0.1','localhost')){throw 'Qualification requires a loopback KoboldCpp endpoint.'}
$baseUrl='http://{0}:{1}/v1' -f $apiHost,$apiPort
$registry=Get-LocalAIJsonFile -Path $registryPath
if([int]$registry.SchemaVersion -ne 1 -or [string]$registry.RegistryId -ne 'LocalAI_Standalone_Model_Benchmarks'){throw 'Standalone benchmark registry identity mismatch.'}
if(@($registry.Models).Count -ne 5){throw 'The 100-run qualification design expects exactly five active registered model packs. Review the registry before changing this assumption.'}
$script:SleepAfterSmokeSeconds=30
$script:LongRunThresholdSeconds=1800

function Get-ContainedWorkspacePath {
    param([string]$RelativePath,[string]$Label)
    if([string]::IsNullOrWhiteSpace($RelativePath) -or [System.IO.Path]::IsPathRooted($RelativePath)){throw "$Label must be a non-empty workspace-relative path."}
    $full=[System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot $RelativePath))
    $prefix=$WorkspaceRoot.TrimEnd('\')+'\'
    if(-not $full.StartsWith($prefix,[System.StringComparison]::OrdinalIgnoreCase)){throw "$Label resolves outside the LocalAI workspace."}
    return $full
}
function Get-VariantDirectory {
    param([string]$ModelFullPath)
    $stem=[System.IO.Path]::GetFileNameWithoutExtension($ModelFullPath)
    $safe=$stem -replace '[^A-Za-z0-9_-]','_'
    return Join-Path $variantRoot $safe
}
function Get-VariantPath {
    param([string]$ModelFullPath,[string]$ProfileId)
    if($ProfileId -notmatch '^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$'){throw 'Launch profile ID must contain 1-64 letters, numbers, underscores or hyphens.'}
    $dir=[System.IO.Path]::GetFullPath((Get-VariantDirectory -ModelFullPath $ModelFullPath))
    $path=[System.IO.Path]::GetFullPath((Join-Path $dir ($ProfileId+'.json')))
    $prefix=$dir.TrimEnd('\')+'\'
    if(-not $path.StartsWith($prefix,[System.StringComparison]::OrdinalIgnoreCase)){throw 'Launch profile path escaped its model-specific directory.'}
    return $path
}
function Get-ModelBinding {
    param([Parameter(Mandatory=$true)]$Pack)
    $definition=Get-LocalAIModelProfileDefinitionById -WorkspaceRoot $WorkspaceRoot -ProfileId ([string]$Pack.ProfileId)
    if(-not [bool]$definition.Profile.ReadyForGeneration){throw "Generation profile is not ready: $($Pack.ProfileId)"}
    $relative=Resolve-LocalAIModelFileForProfile -WorkspaceRoot $WorkspaceRoot -ProfileDefinition $definition
    $full=Get-ContainedWorkspacePath -RelativePath $relative -Label 'GGUF path'
    if(-not(Test-Path -LiteralPath $full -PathType Leaf)){throw "GGUF not found: $relative"}
    $info=Get-Item -LiteralPath $full
    return [pscustomobject]@{Definition=$definition;Profile=$definition.Profile;ProfilePath=$definition.Path;ModelFile=$relative;FullPath=$full;Length=[long]$info.Length;LastWriteUtc=$info.LastWriteTimeUtc.ToString('o')}
}
function Ensure-LaunchProfileVariant {
    param([Parameter(Mandatory=$true)]$Binding,[Parameter(Mandatory=$true)][string]$ProfileId,[Parameter(Mandatory=$true)][int]$ContextSize,[string]$Notes='')
    $basePath=Get-OrCreateKoboldLaunchProfile -ModelFile $Binding.ModelFile -FullModelPath $Binding.FullPath
    $base=Get-LocalAIJsonFile -Path $basePath
    $dir=Get-VariantDirectory -ModelFullPath $Binding.FullPath
    if(-not(Test-Path -LiteralPath $dir -PathType Container)){New-Item -ItemType Directory -Path $dir -Force|Out-Null}
    $path=Get-VariantPath -ModelFullPath $Binding.FullPath -ProfileId $ProfileId
    $profile=[ordered]@{
        SchemaVersion=1
        ProfileId=$ProfileId
        ProfileName=$ProfileId
        ModelFile=$Binding.ModelFile
        VisionProjectorFile=[string]$base.VisionProjectorFile
        Backend=[string]$base.Backend
        ContextSize=$ContextSize
        GpuLayers=[int]$base.GpuLayers
        Port=$apiPort
        Host=$apiHost
        LaunchBrowser=$false
        Threads=$base.Threads
        Notes=$Notes
        CreatedBy='LocalAI Launch Qualification v0.1.0'
        ImmutableExperimentProfile=$true
    }
    if(Test-Path -LiteralPath $path -PathType Leaf){
        $existing=Get-LocalAIJsonFile -Path $path
        foreach($field in @('ProfileId','ModelFile','Backend','ContextSize','GpuLayers','Port','Host')){
            if([string]$existing.$field -cne [string]$profile[$field]){throw "Existing launch profile differs from the proposed immutable definition: $path ($field). Rename it or review it manually; it was not overwritten."}
        }
    }else{
        Write-LocalAIJsonAtomically -Path $path -InputObject $profile -Depth 20
    }
    $verified=Get-LocalAIJsonFile -Path $path
    return [pscustomobject]@{ProfileId=$ProfileId;ProfilePath=$path;Profile=$verified;SHA256=(Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant()}
}
function Get-PresetById {
    param($Pack,[string]$PresetId)
    $hits=@($Pack.Presets|Where-Object{[string]$_.Id -eq $PresetId})
    if($hits.Count -ne 1){throw "Preset not found or ambiguous for $($Pack.ModelId): $PresetId"}
    return $hits[0]
}
function Get-PresetCandidate {
    param($Pack,[string]$Role)
    $map=@{
        'Phi-4-mini-instruct'=@{Candidate='P1-Greedy';High='P3-Moderate';Conservative='P1-Greedy'}
        'Nemotron-3-Nano-4B'=@{Candidate='N1-HighTopP';High='N1-HighTopP';Conservative='N2-ObservedTopP'}
        'Gemma-4-26B-A4B'=@{Candidate='G0-Observed';High='G3-Temp07';Conservative='G0-Observed'}
        'DeepSeek-R1-Distill-Llama-8B-Uncensored'=@{Candidate='D1-Low';High='D2-High';Conservative='D1-Low'}
        'L3-8B-Stheno-v3.2'=@{Candidate='S2-Conservative';High='S1-Moderate';Conservative='S2-Conservative'}
    }
    if(-not $map.ContainsKey([string]$Pack.ModelId)){throw "No reviewed preset candidate mapping exists for $($Pack.ModelId)."}
    $id=[string]$map[[string]$Pack.ModelId][$Role]
    return Get-PresetById -Pack $Pack -PresetId $id
}
function Get-SceneDefinition {
    param([string]$BenchmarkId)
    $hits=@($registry.Benchmarks|Where-Object{[string]$_.BenchmarkId -eq $BenchmarkId})
    if($hits.Count -ne 1){throw "Benchmark scene missing or ambiguous: $BenchmarkId"}
    $relative=[string]$hits[0].SceneFile
    if([string]::IsNullOrWhiteSpace($relative) -or [System.IO.Path]::IsPathRooted($relative)){throw "Scene path is invalid: $BenchmarkId"}
    $path=[System.IO.Path]::GetFullPath((Join-Path (Split-Path -Parent $registryPath) $relative.Replace('/','\')))
    $scenePrefix=[System.IO.Path]::GetFullPath((Join-Path (Split-Path -Parent $registryPath) 'Scenes')).TrimEnd('\')+'\'
    if(-not $path.StartsWith($scenePrefix,[System.StringComparison]::OrdinalIgnoreCase)){throw "Scene path escapes the registered scenes root: $BenchmarkId"}
    $scene=Get-LocalAIJsonFile -Path $path
    if([string]$scene.BenchmarkId -ne $BenchmarkId){throw "Scene identity mismatch: $BenchmarkId"}
    return [pscustomobject]@{Definition=$hits[0];Scene=$scene;Path=$path;SHA256=(Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant()}
}
function Get-QueueObject {
    if(-not(Test-Path -LiteralPath $queuePath -PathType Leaf)){return [pscustomobject]@{SchemaVersion=1;QueueId='StandaloneModelBenchmarkQueue';CreatedAt=(Get-Date).ToString('o');UpdatedAt=(Get-Date).ToString('o');Jobs=@()}}
    $q=Get-LocalAIJsonFile -Path $queuePath
    if([int]$q.SchemaVersion -ne 1 -or $null -eq $q.Jobs){throw 'Active standalone queue is invalid; it was not overwritten.'}
    if($null -eq $q.PSObject.Properties['NightlyPlan']){$q|Add-Member -NotePropertyName NightlyPlan -NotePropertyValue $null}
    foreach($job in @($q.Jobs)){
        if($null -eq $job.PSObject.Properties['LaunchProfileId']){$job|Add-Member -NotePropertyName LaunchProfileId -NotePropertyValue 'Default'}
        if([string]::IsNullOrWhiteSpace([string]$job.LaunchProfileId)){$job.LaunchProfileId='Default'}
    }
    return $q
}
function Get-PlanHash {
    param($Plan)
    $copy=[ordered]@{}
    foreach($property in $Plan.PSObject.Properties){
        if($property.Name -notin @('PlanHash','PreflightStatus','PreflightAt','PreflightReportPath','PreflightSourceHash')){$copy[$property.Name]=$property.Value}
    }
    $json=ConvertTo-Json -InputObject $copy -Depth 60 -Compress
    $bytes=(New-Object System.Text.UTF8Encoding($false)).GetBytes($json)
    $sha=[System.Security.Cryptography.SHA256]::Create()
    try{return ([BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-','').ToLowerInvariant()}finally{$sha.Dispose()}
}
function Build-NightlyPlan {
    $eligible=New-Object System.Collections.ArrayList
    $excluded=New-Object System.Collections.ArrayList
    foreach($pack in @($registry.Models)){
        try{[void]$eligible.Add([pscustomobject]@{Pack=$pack;Binding=(Get-ModelBinding -Pack $pack)})}
        catch{[void]$excluded.Add([pscustomobject]@{ModelId=[string]$pack.ModelId;DisplayName=[string]$pack.DisplayName;Reason=$_.Exception.Message})}
    }
    $expected=@($registry.Models).Count
    if($eligible.Count -ne $expected){throw ("Nightly matrix requires all five registered model packs to resolve to exact, present GGUF files. Eligible={0}; excluded={1}. No 80-run or padded plan was queued." -f $eligible.Count,$excluded.Count)}
    if($eligible.Count -ne 5){throw 'The planned matrix target is 100 runs (five eligible models x four scenes x five conditions).'}
    $jobs=New-Object System.Collections.ArrayList
    $conditions=New-Object System.Collections.ArrayList
    foreach($entry in @($eligible)){
        $pack=$entry.Pack;$binding=$entry.Binding
        $baselinePreset=$pack.Presets[0]
        $candidate=Get-PresetCandidate -Pack $pack -Role 'Candidate'
        $high=Get-PresetCandidate -Pack $pack -Role 'High'
        $conservative=Get-PresetCandidate -Pack $pack -Role 'Conservative'
        $v3072=Ensure-LaunchProfileVariant -Binding $binding -ProfileId 'Context-3072' -ContextSize 3072 -Notes 'Controlled context comparison; all other launch parameters inherit from the model starter profile.'
        $v6144=Ensure-LaunchProfileVariant -Binding $binding -ProfileId 'Context-6144' -ContextSize 6144 -Notes 'Exploratory higher-context condition; retain only if preflight proves model/runtime fit.'
        $baseHash=(Get-FileHash -LiteralPath (Get-OrCreateKoboldLaunchProfile -ModelFile $binding.ModelFile -FullModelPath $binding.FullPath) -Algorithm SHA256).Hash.ToLowerInvariant()
        $modelHash=(Get-FileHash -LiteralPath $binding.FullPath -Algorithm SHA256).Hash.ToLowerInvariant()
        $generationHash=(Get-FileHash -LiteralPath $binding.ProfilePath -Algorithm SHA256).Hash.ToLowerInvariant()
        $profileRoot=Join-Path $WorkspaceRoot 'Config\ModelProfiles\KoboldCpp'
        $baseLaunchPath=Join-Path $profileRoot (([IO.Path]::GetFileNameWithoutExtension($binding.FullPath) -replace '[^A-Za-z0-9_-]','_')+'.json')
        $baseLaunchHash=(Get-FileHash -LiteralPath $baseLaunchPath -Algorithm SHA256).Hash.ToLowerInvariant()
        $conditionSpecs=@(
            [pscustomobject]@{Id='C0-CONTROL';Label='Native baseline';LaunchProfileId='Default';Preset=$baselinePreset;Hypothesis='Control: existing 4096-context model starter profile and first registered sampler preset.';RepeatRole='PrimaryControl'},
            [pscustomobject]@{Id='C1-CANDIDATE';Label='Best-supported sampler candidate';LaunchProfileId='Default';Preset=$candidate;Hypothesis=('Candidate sampler comparison: '+[string]$candidate.Id+' against native baseline.');RepeatRole=$(if($candidate.Id -eq $baselinePreset.Id){'ControlRepeat'}else{'Candidate'})},
            [pscustomobject]@{Id='C2-CONTEXT-3072';Label='Controlled 3072 context';LaunchProfileId='Context-3072';Preset=$baselinePreset;Hypothesis='Only context size changes from the baseline launch profile; sampler remains the native control.';RepeatRole='ControlledLaunchComparison'},
            [pscustomobject]@{Id='C3-CONTEXT-6144-HIGH';Label='6144 context plus higher-diversity sampler';LaunchProfileId='Context-6144';Preset=$high;Hypothesis=('Exploratory combined condition: 6144 context plus '+[string]$high.Id+'. Any improvement is a combined effect, not a causal attribution to one setting.');RepeatRole='ExploratoryCombined'},
            [pscustomobject]@{Id='C4-CONTEXT-3072-CONSERVATIVE';Label='3072 context plus conservative sampler';LaunchProfileId='Context-3072';Preset=$conservative;Hypothesis=('Exploratory combined condition: 3072 context plus '+[string]$conservative.Id+'. If this repeats the control sampler, treat it as an explicit control replicate.');RepeatRole=$(if($conservative.Id -eq $baselinePreset.Id){'ControlRepeat'}else{'ExploratoryCombined'})
        )
        foreach($condition in $conditionSpecs){[void]$conditions.Add([pscustomobject]@{ModelId=[string]$pack.ModelId;ConditionId=$condition.Id;Label=$condition.Label;LaunchProfileId=$condition.LaunchProfileId;PresetId=[string]$condition.Preset.Id;Hypothesis=$condition.Hypothesis;RepeatRole=$condition.RepeatRole})}
        foreach($benchmarkId in @($pack.Assignments)){
            $scene=Get-SceneDefinition -BenchmarkId ([string]$benchmarkId)
            foreach($condition in $conditionSpecs){
                $launchHash=$baseHash
                if($condition.LaunchProfileId -eq 'Context-3072'){$launchHash=$v3072.SHA256}
                elseif($condition.LaunchProfileId -eq 'Context-6144'){$launchHash=$v6144.SHA256}
                [void]$jobs.Add([pscustomobject]@{
                    JobId=[Guid]::NewGuid().ToString('N')
                    PlannedRunId=((Get-Date -Format 'yyyyMMdd_HHmmss')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,10))
                    PlanId=$null
                    ModelId=[string]$pack.ModelId
                    BenchmarkId=[string]$benchmarkId
                    PresetId=[string]$condition.Preset.Id
                    LaunchProfileId=[string]$condition.LaunchProfileId
                    ConditionId=[string]$condition.Id
                    ConditionLabel=[string]$condition.Label
                    ConditionHypothesis=[string]$condition.Hypothesis
                    RepeatRole=[string]$condition.RepeatRole
                    ModelFile=[string]$binding.ModelFile
                    ModelLength=[long]$binding.Length
                    ModelLastWriteUtc=[string]$binding.LastWriteUtc
                    ModelSHA256=$modelHash
                    GenerationProfileId=[string]$binding.Profile.Id
                    GenerationProfileSHA256=$generationHash
                    LaunchProfileSHA256=$launchHash
                    SceneSHA256=$scene.SHA256
                    AddedAt=(Get-Date).ToString('o')
                    StartedAt=$null;CompletedAt=$null;Status='Pending';Attempts=0;LastRunId=$null;LastError=$null;AttemptHistory=@()
                    PostRunIdleSeconds=30;PostRunIdleStatus='NotStarted';PostRunIdleStartedAt=$null;PostRunIdleUntil=$null;PostRunIdleCompletedAt=$null
                })
            }
        }
    }
    $planId=[Guid]::NewGuid().ToString('N')
    foreach($job in $jobs){$job.PlanId=$planId}
    $plan=[pscustomobject]@{
        SchemaVersion=1
        PlanType='LocalAI_SingleModel_LaunchQualification'
        PlanVersion='0.1.0'
        PlanId=$planId
        CreatedAt=(Get-Date).ToString('o')
        RepositoryCommit='2cc193f7f52bdc3a37d9fdcb12b3182cafdfcc63'
        RegistrySHA256=(Get-FileHash -LiteralPath $registryPath -Algorithm SHA256).Hash.ToLowerInvariant()
        EligibleModelCount=$eligible.Count
        ExcludedModels=@($excluded)
        TargetRunCount=$jobs.Count
        ExecutionPolicy=[pscustomobject]@{ConcurrentGenerations=1;FreshRequestPerJob=$true;CheckpointAfterEachJob=$true;DefaultCooldownSeconds=30;LongRunThresholdSeconds=1800;LongRunCooldownSeconds=60;StopOnRuntimeFailure=$true;StopOnTruncation=$true}
        Conditions=@($conditions)
        Jobs=@($jobs)
        PlanHash=$null
        PreflightStatus='Required'
        PreflightAt=$null
        PreflightReportPath=$null
        PreflightSourceHash=$null
    }
    if($plan.TargetRunCount -lt 90 -or $plan.TargetRunCount -gt 110){throw "Matrix contains $($plan.TargetRunCount) runs; permitted planning range is 90-110."}
    $plan.PlanHash=Get-PlanHash -Plan $plan
    return $plan
}
function Queue-NightlyPlan {
    $plan=Build-NightlyPlan
    $queue=Get-QueueObject
    $busy=@($queue.Jobs|Where-Object{[string]$_.Status -in @('Pending','Running','Interrupted')})
    if($busy.Count -gt 0){throw "Existing queue contains $($busy.Count) pending/running/interrupted jobs. Archive or finish that queue before adding a sealed nightly plan."}
    if($null -ne $queue.NightlyPlan -and [string]$queue.NightlyPlan.PlanHash -ne [string]$plan.PlanHash -and [string]$queue.NightlyPlan.Status -eq 'Running'){throw 'A different nightly plan is running; it was not replaced.'}
    foreach($job in @($plan.Jobs)){if($null -ne $job.PSObject.Properties['AttemptHistory']){$job.AttemptHistory=@()}}
    $queue.Jobs=@($plan.Jobs)
    $queue.NightlyPlan=$plan
    Write-LocalAIJsonAtomically -Path $planPath -InputObject $plan -Depth 60
    Write-LocalAIJsonAtomically -Path $queuePath -InputObject $queue -Depth 60
    $verifyPlan=Get-LocalAIJsonFile -Path $planPath
    $verifyQueue=Get-QueueObject
    if([string]$verifyPlan.PlanHash -ne [string]$plan.PlanHash -or @($verifyQueue.Jobs).Count -ne $plan.TargetRunCount){throw 'Nightly plan/queue write-read verification failed.'}
    Write-Host ("Created sealed plan {0}: {1} runs, {2} models, 4 scenes x 5 conditions per model." -f $plan.PlanId,$plan.TargetRunCount,$plan.EligibleModelCount) -ForegroundColor Green
    Write-Host ('Plan hash: '+$plan.PlanHash) -ForegroundColor DarkGray
    Write-Host 'Queue is pending and cannot run until full preflight passes.' -ForegroundColor Yellow
}
function Test-PlanStatic {
    $plan=Get-LocalAIJsonFile -Path $planPath
    if([string](Get-PlanHash -Plan $plan) -ne [string]$plan.PlanHash){throw 'Nightly plan hash mismatch; the plan was modified after creation.'}
    if((Get-FileHash -LiteralPath $registryPath -Algorithm SHA256).Hash.ToLowerInvariant() -ne [string]$plan.RegistrySHA256){throw 'Standalone registry changed after plan creation. Rebuild the plan.'}
    $queue=Get-QueueObject
    if($null -eq $queue.NightlyPlan -or [string]$queue.NightlyPlan.PlanId -ne [string]$plan.PlanId -or [string]$queue.NightlyPlan.PlanHash -ne [string]$plan.PlanHash){throw 'Active queue does not match the sealed nightly plan.'}
    if(@($queue.Jobs).Count -ne [int]$plan.TargetRunCount){throw 'Queue job count does not match the sealed plan.'}
    $modelChecks=@{}
    foreach($job in @($plan.Jobs)){
        $packHits=@($registry.Models|Where-Object{[string]$_.ModelId -eq [string]$job.ModelId})
        if($packHits.Count -ne 1){throw "Plan references an unregistered model: $($job.ModelId)"}
        $binding=Get-ModelBinding -Pack $packHits[0]
        if([string]$binding.ModelFile -cne [string]$job.ModelFile -or [long]$binding.Length -ne [long]$job.ModelLength){throw "Model identity/size changed: $($job.ModelId)"}
        if(-not $modelChecks.ContainsKey([string]$job.ModelId)){
            $hash=(Get-FileHash -LiteralPath $binding.FullPath -Algorithm SHA256).Hash.ToLowerInvariant()
            if($hash -ne [string]$job.ModelSHA256){throw "Model GGUF hash changed: $($job.ModelId)"}
            $profileHash=(Get-FileHash -LiteralPath $binding.ProfilePath -Algorithm SHA256).Hash.ToLowerInvariant()
            if($profileHash -ne [string]$job.GenerationProfileSHA256){throw "Generation profile changed: $($job.ModelId)"}
            $modelChecks[[string]$job.ModelId]=$true
        }
        $scene=Get-SceneDefinition -BenchmarkId ([string]$job.BenchmarkId)
        if($scene.SHA256 -ne [string]$job.SceneSHA256){throw "Benchmark scene changed after plan creation: $($job.BenchmarkId)"}
        $preset=Get-PresetById -Pack $packHits[0] -PresetId ([string]$job.PresetId)
        foreach($prop in @($preset.Parameters.PSObject.Properties)){[void](ConvertTo-LocalAIStandaloneSamplerNumber -Value $prop.Value -FieldName ([string]$prop.Name))}
        if([string]$job.LaunchProfileId -ne 'Default'){
            $variant=Get-VariantPath -ModelFullPath $binding.FullPath -ProfileId ([string]$job.LaunchProfileId)
            if(-not(Test-Path -LiteralPath $variant -PathType Leaf)){throw "Launch profile missing: $variant"}
            $vhash=(Get-FileHash -LiteralPath $variant -Algorithm SHA256).Hash.ToLowerInvariant()
            if($vhash -ne [string]$job.LaunchProfileSHA256){throw "Launch profile changed after plan creation: $($job.LaunchProfileId)"}
        }
    }
    return [pscustomobject]@{Plan=$plan;Queue=$queue;ModelCount=$modelChecks.Count;JobCount=@($plan.Jobs).Count}
}
function Save-PreflightReport {
    param($Report)
    $path=Join-Path $diagnosticRoot ('NightlyPreflight_'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.json')
    Write-LocalAIJsonAtomically -Path $path -InputObject $Report -Depth 60
    $check=Get-LocalAIJsonFile -Path $path
    if([string]$check.PlanHash -ne [string]$Report.PlanHash){throw 'Preflight report failed readback verification.'}
    return $path
}
function Invoke-FullPreflight {
    $static=Test-PlanStatic
    $plan=$static.Plan
    $report=[pscustomobject]@{SchemaVersion=1;StartedAt=(Get-Date).ToString('o');CompletedAt=$null;PlanId=$plan.PlanId;PlanHash=$plan.PlanHash;Status='Running';StaticStatus='Passed';RuntimeChecks=@();SmokeChecks=@();BudgetChecks=@();EvidenceWriteRead='Pending';ErrorMessage=$null}
    try{
        $testPath=Join-Path $diagnosticRoot ('write-read-'+[Guid]::NewGuid().ToString('N')+'.json')
        $testObject=[pscustomobject]@{Probe='LaunchQualification';Nonce=[Guid]::NewGuid().ToString('N');Timestamp=(Get-Date).ToString('o')}
        Write-LocalAIJsonAtomically -Path $testPath -InputObject $testObject -Depth 10
        $readback=Get-LocalAIJsonFile -Path $testPath
        if([string]$readback.Nonce -ne [string]$testObject.Nonce){throw 'Evidence write/read test failed.'}
        $report.EvidenceWriteRead='Passed'
        $seen=@{}
        foreach($job in @($plan.Jobs)){
            $key=[string]$job.ModelId+'|'+[string]$job.LaunchProfileId
            if($seen.ContainsKey($key)){continue}
            $seen[$key]=$true
            $pack=@($registry.Models|Where-Object{[string]$_.ModelId -eq [string]$job.ModelId})[0]
            $binding=Get-ModelBinding -Pack $pack
            Write-Host ("Preflight loading {0} / {1}" -f $job.ModelId,$job.LaunchProfileId) -ForegroundColor Cyan
            $loaded=Start-OrSwitchModel -TargetModelFile $binding.ModelFile -LaunchProfileId $job.LaunchProfileId -Quiet
            if(-not $loaded){throw "Runtime Manager could not load/verify $($job.ModelId) / $($job.LaunchProfileId)."}
            $context=Get-LocalAIActiveModelContext -WorkspaceRoot $WorkspaceRoot -BaseUrl $baseUrl -Port $apiPort
            if(-not [string]::Equals([string]$context.ModelFile,[string]$binding.ModelFile,[System.StringComparison]::OrdinalIgnoreCase)){throw "Active GGUF verification mismatch for $($job.ModelId)."}
            $resolved=Get-LocalAIModelGenerationProfile -WorkspaceRoot $WorkspaceRoot -ModelContext $context
            if(-not [string]::Equals([string]$resolved.Profile.Id,[string]$binding.Profile.Id,[System.StringComparison]::OrdinalIgnoreCase)){throw "Generation profile identity mismatch for $($job.ModelId)."}
            $report.RuntimeChecks+=@([pscustomobject]@{ModelId=$job.ModelId;LaunchProfileId=$job.LaunchProfileId;Status='Passed';ModelFile=$context.ModelFile;ApiModelId=$context.ModelId;GenerationProfileId=$resolved.Profile.Id;CheckedAt=(Get-Date).ToString('o')})
            $presetIds=@($plan.Jobs|Where-Object{[string]$_.ModelId -eq [string]$job.ModelId -and [string]$_.LaunchProfileId -eq [string]$job.LaunchProfileId}|Select-Object -ExpandProperty PresetId -Unique)
            foreach($presetId in $presetIds){
                $preset=Get-PresetById -Pack $pack -PresetId $presetId
                $testPreset=[pscustomobject]@{Id=[string]$preset.Id;Name=[string]$preset.Name;Status=[string]$preset.Status;Provenance=[string]$preset.Provenance;Parameters=$preset.Parameters}
                $started=Get-Date
                $smoke=Invoke-LocalAIChatCompletion -BaseUrl $baseUrl -ModelId ([string]$context.ModelId) -SystemPrompt 'You are performing a runtime preflight. Follow the exact output instruction.' -UserPrompt 'Reply with the single word READY and nothing else.' -Preset $testPreset -ModelProfile $resolved.Profile -MaxTokens 64 -TimeoutSeconds 180 -ApiKey $apiKey
                $duration=[math]::Round(((Get-Date)-$started).TotalSeconds,2)
                if([string]::IsNullOrWhiteSpace([string]$smoke.Text) -or [bool]$smoke.WasTruncated){throw "Preset smoke test failed or truncated: $($job.ModelId) / $presetId"}
                $report.SmokeChecks+=@([pscustomobject]@{ModelId=$job.ModelId;LaunchProfileId=$job.LaunchProfileId;PresetId=$presetId;Status='Passed';Output=[string]$smoke.Text;DurationSeconds=$duration;PromptTokens=[int]$smoke.PromptTokens;CompletionTokens=[int]$smoke.CompletionTokens;FinishReason=[string]$smoke.FinishReason})
                $cooldown=30
                if($duration -ge $script:LongRunThresholdSeconds){$cooldown=60}
                Start-Sleep -Seconds $cooldown
            }
            foreach($benchmarkId in @($pack.Assignments)){
                $scene=Get-SceneDefinition -BenchmarkId ([string]$benchmarkId)
                $messages=@(@{role='system';content=[string]$scene.Scene.SystemPrompt},@{role='user';content=[string]$scene.Scene.UserPrompt})
                $contextLimit=Get-LocalAIKoboldContextLimit -BaseUrl $baseUrl
                $promptTokens=Get-LocalAIKoboldMessageTokenCount -BaseUrl $baseUrl -Messages $messages
                $budget=Get-LocalAIOutputBudgetPlan -ContextLimitTokens $contextLimit -PromptTokens $promptTokens -SafetyMarginTokens 192 -RequestedMaxTokens ([int]$scene.Scene.MaxTokens) -MinimumOutputTokens 192
                if([int]$budget.AppliedMaxTokens -lt 192){throw "Output budget below minimum for $($job.ModelId) / $benchmarkId"}
                $report.BudgetChecks+=@([pscustomobject]@{ModelId=$job.ModelId;LaunchProfileId=$job.LaunchProfileId;BenchmarkId=$benchmarkId;PromptTokens=$promptTokens;ContextLimitTokens=$contextLimit;RequestedMaxTokens=$scene.Scene.MaxTokens;AppliedMaxTokens=$budget.AppliedMaxTokens;Status='Passed'})
            }
            Start-Sleep -Seconds 30
        }
        $report.Status='Passed'
    }catch{
        $report.Status='Failed';$report.ErrorMessage=$_.Exception.Message
    }
    $report.CompletedAt=(Get-Date).ToString('o')
    $reportPath=Save-PreflightReport -Report $report
    $plan=Get-LocalAIJsonFile -Path $planPath
    $plan.PreflightStatus=$report.Status
    $plan.PreflightAt=$report.CompletedAt
    $plan.PreflightReportPath=$reportPath
    $plan.PreflightSourceHash=$plan.PlanHash
    $queue=Get-QueueObject
    $queue.NightlyPlan=$plan
    Write-LocalAIJsonAtomically -Path $planPath -InputObject $plan -Depth 60
    Write-LocalAIJsonAtomically -Path $queuePath -InputObject $queue -Depth 60
    if($report.Status -eq 'Passed'){Write-Host 'Full preflight PASSED. The queue is eligible for deliberate unattended execution.' -ForegroundColor Green}
    else{Write-Host ('Full preflight FAILED: '+$report.ErrorMessage) -ForegroundColor Red}
    Write-Host ('Preflight report: '+$reportPath) -ForegroundColor DarkGray
    return $report
}
function Search-QualificationEvidence {
    $indexPath=Join-Path $runRoot 'QualificationIndex.jsonl'
    $reviewPath=Join-Path $runRoot 'QualificationReviews.jsonl'
    if(-not(Test-Path -LiteralPath $indexPath -PathType Leaf)){Write-Host 'No qualification index has been created yet.' -ForegroundColor Yellow;return}
    $query=Read-Host 'Search model, scene, preset, launch profile, run ID or status (blank lists latest 25)'
    $records=@()
    foreach($line in Get-Content -LiteralPath $indexPath -Encoding UTF8){
        if([string]::IsNullOrWhiteSpace($line)){continue}
        try{$r=$line|ConvertFrom-Json}catch{continue}
        if([string]::IsNullOrWhiteSpace($query) -or (($r|ConvertTo-Json -Depth 10 -Compress) -match [regex]::Escape($query))){$records+=,$r}
    }
    $records=@($records|Select-Object -Last 25)
    foreach($r in $records){Write-Host ('{0} | {1} | {2} | {3} | {4} | schema={5} | review={6}' -f $r.RunId,$r.ModelId,$r.BenchmarkId,$r.ConditionId,$r.PresetId,$r.SchemaSuccess,$r.ReviewStatus)}
    if($records.Count -eq 0){Write-Host 'No matching evidence records.' -ForegroundColor Yellow;return}
    $runId=Read-Host 'Run ID to add a human qualification review (blank returns)'
    if([string]::IsNullOrWhiteSpace($runId)){return}
    $match=@($records|Where-Object{[string]$_.RunId -eq $runId})
    if($match.Count -ne 1){throw 'Run ID must match exactly one displayed evidence record.'}
    $reviewStatus=Read-Host 'Review status: PASS / FAIL / INCONCLUSIVE'
    if($reviewStatus -notin @('PASS','FAIL','INCONCLUSIVE')){throw 'Invalid review status.'}
    $notes=Read-Host 'Reviewer notes (required)'
    if([string]::IsNullOrWhiteSpace($notes)){throw 'Reviewer notes are required.'}
    $review=[pscustomobject]@{SchemaVersion=1;ReviewId=[Guid]::NewGuid().ToString('N');RunId=$runId;ReviewStatus=$reviewStatus;Reviewer='Local operator';ReviewedAt=(Get-Date).ToString('o');Notes=$notes;SourceIndexRunJsonPath=[string]$match[0].RunJsonPath}
    $json=$review|ConvertTo-Json -Depth 15 -Compress
    $utf8=New-Object System.Text.UTF8Encoding($false)
    $stream=New-Object System.IO.FileStream($reviewPath,[System.IO.FileMode]::Append,[System.IO.FileAccess]::Write,[System.IO.FileShare]::Read)
    try{$writer=New-Object System.IO.StreamWriter($stream,$utf8);$writer.WriteLine($json);$writer.Flush()}finally{$stream.Dispose()}
    Write-Host ('Review appended to '+$reviewPath) -ForegroundColor Green
}
function Show-PlanStatus {
    if(-not(Test-Path -LiteralPath $planPath -PathType Leaf)){Write-Host 'No nightly plan exists.' -ForegroundColor Yellow;return}
    $p=Get-LocalAIJsonFile -Path $planPath
    Write-Host ('Plan ID: '+$p.PlanId)
    Write-Host ('Runs: '+$p.TargetRunCount)
    Write-Host ('Plan hash: '+$p.PlanHash)
    Write-Host ('Preflight: '+$p.PreflightStatus)
    $q=Get-QueueObject
    if($q.NightlyPlan){Write-Host ('Queue plan status: '+$q.NightlyPlan.PreflightStatus)}
    foreach($condition in @($p.Conditions|Select-Object -Unique ConditionId,Label)){Write-Host ('{0} | {1}' -f $condition.ConditionId,$condition.Label)}
}
while($true){
    Clear-Host
    Write-Host '============================================================' -ForegroundColor DarkCyan
    Write-Host '     SINGLE-MODEL LAUNCH & QUALIFICATION WORKBENCH' -ForegroundColor Cyan
    Write-Host '============================================================' -ForegroundColor DarkCyan
    Write-Host 'Profiles are immutable, model-specific variants. Benchmark execution remains serial.'
    Write-Host ''
    Write-Host ' 1. Create/verify 3072 and 6144 launch-profile variants for registered models'
    Write-Host ' 2. Build the sealed 100-run nightly matrix (does not start inference)'
    Write-Host ' 3. Run full static, model-load, sampler-smoke and token-budget preflight'
    Write-Host ' 4. Search run evidence / append human qualification review'
    Write-Host ' 5. Show plan and preflight status'
    Write-Host ' 0. Return'
    $choice=Read-Host 'Select an option'
    try{
        switch($choice){
            '1'{
                foreach($pack in @($registry.Models)){
                    $binding=Get-ModelBinding -Pack $pack
                    $a=Ensure-LaunchProfileVariant -Binding $binding -ProfileId 'Context-3072' -ContextSize 3072 -Notes 'Controlled context comparison; inherits all other starter launch settings.'
                    $b=Ensure-LaunchProfileVariant -Binding $binding -ProfileId 'Context-6144' -ContextSize 6144 -Notes 'Exploratory higher-context condition; requires full preflight before use.'
                    Write-Host ('{0}: {1} | {2}' -f $pack.ModelId,$a.ProfilePath,$b.ProfilePath) -ForegroundColor Green
                }
                [void](Read-Host 'Press Enter to return')
            }
            '2'{
                if(Test-Path -LiteralPath $planPath -PathType Leaf){$confirm=Read-Host 'A plan file already exists. Type REPLACE to create a new plan and archive the current one; otherwise cancel';if($confirm -cne 'REPLACE'){Write-Host 'Cancelled; existing plan preserved.';break};$archive=$planPath+'.'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.bak';Copy-Item -LiteralPath $planPath -Destination $archive -ErrorAction Stop}
                Queue-NightlyPlan
                [void](Read-Host 'Press Enter to return')
            }
            '3'{
                if(-not(Test-Path -LiteralPath $planPath -PathType Leaf)){throw 'Build the nightly plan first.'}
                $confirm=Read-Host 'Full preflight loads models sequentially and sends short sampler smoke requests. Type PREFLIGHT to proceed'
                if($confirm -ceq 'PREFLIGHT'){[void](Invoke-FullPreflight)}
                [void](Read-Host 'Press Enter to return')
            }
            '4'{Search-QualificationEvidence;[void](Read-Host 'Press Enter to return')}
            '5'{Show-PlanStatus;[void](Read-Host 'Press Enter to return')}
            '0'{return}
            default{Write-Host 'Invalid selection.' -ForegroundColor Yellow;Start-Sleep -Milliseconds 700}
        }
    }catch{Write-Host '';Write-Host ('Qualification workbench error: '+$_.Exception.Message) -ForegroundColor Red;try{Add-Content -LiteralPath (Join-Path $diagnosticRoot 'errors.log') -Value ('{0} | {1}' -f (Get-Date -Format 'o'),$_.Exception.Message) -Encoding UTF8}catch{};[void](Read-Host 'Press Enter to return')}
}