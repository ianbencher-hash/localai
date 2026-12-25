[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$WorkspaceRoot,
    [Parameter(Mandatory=$true)][ValidateSet('1.8.8','1.8.9')][string]$RuntimeVersion
)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$WorkspaceRoot=[System.IO.Path]::GetFullPath($WorkspaceRoot)
$ModuleRoot=Join-Path $WorkspaceRoot 'Launcher\Modules\Qwen35Inference'
$registryPath=Join-Path $WorkspaceRoot 'Config\InferenceRuntimes\Qwen35RuntimeRegistry.json'
$launcherConfigPath=Join-Path $WorkspaceRoot 'Config\Launcher.json'
$lifecyclePath=Join-Path $ModuleRoot 'RustingStrataLifecycle.ps1'
$hashWorker=Join-Path $ModuleRoot 'Hash_Qwen36Model.ps1'
$resourcePath=Join-Path $WorkspaceRoot 'Launcher\Engine\Compute\ResourceSampling.ps1'
$gateEnginePath=Join-Path $WorkspaceRoot 'Launcher\Engine\Compute\ContextMemoryGate.ps1'
foreach($p in @($registryPath,$launcherConfigPath,$lifecyclePath,$hashWorker)){if(-not(Test-Path -LiteralPath $p -PathType Leaf)){throw ('Required Qwen3.6 file missing: '+$p)}}
. $lifecyclePath
if(Test-Path -LiteralPath $resourcePath -PathType Leaf){. $resourcePath}
$registry=Get-Content -LiteralPath $registryPath -Raw -Encoding UTF8|ConvertFrom-Json
$launcherConfig=Get-Content -LiteralPath $launcherConfigPath -Raw -Encoding UTF8|ConvertFrom-Json
$modelMatches=@($registry.Models|Where-Object{[string]$_.ModelId -eq 'Qwen3.6-35B-A3B-UD-Q2_K_XL'})
if($modelMatches.Count -ne 1){throw 'Registry must contain exactly one Qwen3.6 model entry.'}
$model=$modelMatches[0]
$runtimeId=if($RuntimeVersion -eq '1.8.8'){'RustingStrata-1.8.8-Vulkan'}else{'RustingStrata-1.8.9-Vulkan'}
$runtime=Get-Qwen36Runtime -Model $model -RuntimeId $runtimeId
$expectedRuntimeSha=([string]$runtime.ExpectedSha256).ToLowerInvariant()
$expectedModelSha=([string]$model.KnownSha256).ToLowerInvariant()
$modelRoot='Models\GGUF'
if($launcherConfig.PSObject.Properties.Name -contains 'ModelRoot' -and -not [string]::IsNullOrWhiteSpace([string]$launcherConfig.ModelRoot)){$modelRoot=[string]$launcherConfig.ModelRoot}
$modelRootPath=[System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot $modelRoot))
$modelFiles=@(Get-ChildItem -LiteralPath $modelRootPath -Filter ([string]$model.ExpectedFileName) -File -Recurse -ErrorAction SilentlyContinue)
if($modelFiles.Count -ne 1){throw ('Expected exactly one Qwen3.6 model file under {0}; found {1}. No model path was guessed.' -f $modelRootPath,$modelFiles.Count)}
$modelPath=[System.IO.Path]::GetFullPath($modelFiles[0].FullName)
$manifestPath=Join-Path $WorkspaceRoot ('Config\Benchmarks\Campaigns\Qwen36_'+$RuntimeVersion+'_SemanticPilot7_v0.5.1.json')
if(-not(Test-Path -LiteralPath $manifestPath -PathType Leaf)){throw ('Version-specific pilot manifest missing: '+$manifestPath)}
$manifest=Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8|ConvertFrom-Json
if([int]$manifest.JobCount -ne 7 -or @($manifest.Jobs).Count -ne 7){throw 'Qwen3.6 semantic pilot manifest must contain exactly seven jobs.'}
$runRoot=Join-Path $WorkspaceRoot 'Logs\Benchmarks\Qwen36Semantic'
$stateRoot=Join-Path $WorkspaceRoot 'Launcher\State'
foreach($d in @($runRoot,$stateRoot)){if(-not(Test-Path -LiteralPath $d -PathType Container)){New-Item -ItemType Directory -Path $d -Force|Out-Null}}
$versionKey=$RuntimeVersion.Replace('.','')
$gatePath=Join-Path $stateRoot ('Qwen36_'+$versionKey+'_PilotGate.json')
$serverStatePath=Join-Path $stateRoot ('Qwen36_'+$versionKey+'_PilotServer.json')
$campaignStatePath=Join-Path $stateRoot ('Qwen36_'+$versionKey+'_SemanticPilot7_v0510.json')
$contextApprovalPath=Join-Path $stateRoot 'Qwen36ContextMemoryApprovals.json'
$memorySafetyTokens=256
$baseApi='http://127.0.0.1:8081'

function Write-QwenPilotJson {
    param([string]$Path,$Object)
    $parent=Split-Path -Parent $Path
    if(-not(Test-Path -LiteralPath $parent -PathType Container)){New-Item -ItemType Directory -Path $parent -Force|Out-Null}
    $tmp=$Path+'.'+[Guid]::NewGuid().ToString('N')+'.tmp'
    try{
        $json=ConvertTo-Json -InputObject $Object -Depth 40
        [System.IO.File]::WriteAllText($tmp,$json,(New-Object System.Text.UTF8Encoding($false)))
        if(Test-Path -LiteralPath $Path -PathType Leaf){Move-Item -LiteralPath $tmp -Destination $Path -Force}else{[System.IO.File]::Move($tmp,$Path)}
    }finally{if(Test-Path -LiteralPath $tmp -PathType Leaf){Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue}}
}
function Get-HashText([string]$Value){
    $sha=[System.Security.Cryptography.SHA256]::Create()
    try{return ([BitConverter]::ToString($sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($Value)))).Replace('-','').ToLowerInvariant()}
    finally{$sha.Dispose()}
}
function Get-SceneFile([string]$SceneId){
    $p=Join-Path $WorkspaceRoot ('Config\Benchmarks\Standalone\Scenes\'+$SceneId+'.json')
    if(-not(Test-Path -LiteralPath $p -PathType Leaf)){throw ('Existing Qwen scene missing: '+$SceneId)}
    return $p
}
function Get-ContextApproval([int]$ContextTokens){
    if(-not(Test-Path -LiteralPath $contextApprovalPath -PathType Leaf)){return $null}
    $root=Get-Content -LiteralPath $contextApprovalPath -Raw -Encoding UTF8|ConvertFrom-Json
    $fileInfo=Get-Item -LiteralPath $modelPath
    $mHash=(Get-Qwen36Sha256 -Path $modelPath)
    $exe=[System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot ([string]$runtime.ExecutableRelativePath)))
    $rHash=(Get-Qwen36Sha256 -Path $exe)
    foreach($approval in @($root.Approvals)){
        if([string]$approval.Status -ne 'Approved'){continue}
        if([string]$approval.ModelSha256 -ine $mHash -or [string]$approval.RuntimeSha256 -ine $rHash){continue}
        if([string]$approval.RuntimeId -ine $runtimeId -or [string]$approval.ComputerName -ine $env:COMPUTERNAME){continue}
        if([int]$approval.ContextTokens -ne $ContextTokens){continue}
        if([long]$approval.MinimumAvailableRamBytes -lt 2147483648){continue}
        if([long]$approval.MinimumGpuFreeBytes -lt 1073741824){continue}
        if([double]$approval.MaximumCommitPercent -gt 85){continue}
        if([long]$approval.ObservedPeakWorkingSetBytes -le 0){continue}
        return $approval
    }
    return $null
}
function Ensure-QwenServerContext {
    param([int]$ContextTokens)
    $existing=$null
    if(Test-Path -LiteralPath $serverStatePath -PathType Leaf){
        $existing=Get-Content -LiteralPath $serverStatePath -Raw -Encoding UTF8|ConvertFrom-Json
    }
    if($existing -and [string]$existing.Status -eq 'Running' -and [int]$existing.ContextTokens -eq $ContextTokens){return $existing}
    if($existing){
        $owner=Get-Qwen36Ownership -State $existing
        if($owner.Exists -and -not $owner.Owned){throw ('Qwen server ownership ambiguous while changing context: '+$owner.Reason+'. No process was stopped.')}
        if($owner.Owned){Stop-Qwen36Server -StatePath $serverStatePath}
        elseif(Test-Path -LiteralPath $serverStatePath -PathType Leaf){throw 'Stale Qwen server state must be recovered and archived before another context can load.'}
    }
    Write-Host ('Starting {0} with per-scene context {1}.' -f $runtimeId,$ContextTokens) -ForegroundColor Cyan
    return (Start-Qwen36Server -GatePath $gatePath -StatePath $serverStatePath -RunRoot $runRoot -ContextTokens $ContextTokens)
}
function Invoke-QwenTokenProbe {
    param([string]$ApiModelId,$Scene,[string]$ScenePath,[int]$ContextTokens)
    $body=[ordered]@{
        model=$ApiModelId
        messages=@(
            [ordered]@{role='system';content=[string]$Scene.SystemPrompt},
            [ordered]@{role='user';content=[string]$Scene.UserPrompt}
        )
        max_tokens=1
        stream=$false
        enable_thinking=$true
        temperature=1.0
        top_p=0.95
        top_k=20
        min_p=0.0
        presence_penalty=1.5
        repetition_penalty=1.0
    }
    $serialized=ConvertTo-Json -InputObject $body -Depth 12 -Compress
    $started=(Get-Date).ToString('o')
    $response=$null;$failure=''
    try{$response=Invoke-RestMethod -Uri ($baseApi+'/v1/chat/completions') -Method Post -ContentType 'application/json' -Body $serialized -TimeoutSec 180}catch{$failure=$_.Exception.Message}
    $usage=$null;$promptTokens=$null;$finish='';$visible=''
    if($response){
        $usage=$response.usage
        if($usage -and $usage.PSObject.Properties['prompt_tokens']){$promptTokens=[int]$usage.prompt_tokens}
        if($response.choices -and $response.choices.Count -gt 0){$finish=[string]$response.choices[0].finish_reason;$visible=[string]$response.choices[0].message.content}
    }
    $probe=[pscustomobject]@{
        ProbeType='ExactServerChatTemplateTokenUsageProbe';SemanticBenchmarkGeneration=$false
        StartedAt=$started;CompletedAt=(Get-Date).ToString('o')
        RuntimeId=$runtimeId;RuntimeVersion=$RuntimeVersion;RuntimeSha256=$expectedRuntimeSha
        ModelId=[string]$model.ModelId;ModelSha256=$expectedModelSha;ApiModelId=$ApiModelId
        SceneId=[string]$Scene.BenchmarkId;ScenePath=$ScenePath;SceneSha256=(Get-FileHash -LiteralPath $ScenePath -Algorithm SHA256).Hash.ToLowerInvariant()
        SystemPromptSha256=Get-HashText ([string]$Scene.SystemPrompt);UserPromptSha256=Get-HashText ([string]$Scene.UserPrompt)
        Messages=$body.messages;SerializedRequest=$serialized;SerializedRequestSha256=Get-HashText $serialized
        MaxTokensProbe=1;UsagePromptTokens=$promptTokens;Usage=$usage;FinishReason=$finish;VisibleContent=$visible
        ContextTokens=$ContextTokens;Failure=$failure
        TemplateIdentity=('RustingStrata '+$RuntimeVersion+' /v1/chat/completions; exact underlying template is server-bound and not separately exposed')
        TemplateSha256=$null;TemplateHashStatus='NotExposedByCurrentAPI; long-matrix reuse is prohibited until resolved'
    }
    return $probe
}
function Write-QwenPilotJobRecord {
    param($Record)
    $dateFolder=Join-Path $runRoot (Get-Date -Format 'yyyy-MM-dd')
    if(-not(Test-Path -LiteralPath $dateFolder -PathType Container)){New-Item -ItemType Directory -Path $dateFolder -Force|Out-Null}
    $path=Join-Path $dateFolder ([string]$Record.RunId+'.json')
    Write-QwenPilotJson -Path $path -Object $Record
    return $path
}
function Get-QwenPilotSampler {
    param([string]$PresetId)
    switch($PresetId){
        'QWEN36-THINK-BASE'{return [ordered]@{temperature=1.0;top_p=0.95;top_k=20;min_p=0.0;presence_penalty=1.5;repetition_penalty=1.0}}
        'Q36-SPEC-A-REASONING'{return [ordered]@{temperature=0.70;top_p=0.95;top_k=40;min_p=0.02;presence_penalty=0.80;repetition_penalty=1.05}}
        'Q36-SPEC-B-WRITING'{return [ordered]@{temperature=1.05;top_p=0.97;top_k=40;min_p=0.03;presence_penalty=0.20;repetition_penalty=1.05}}
        'Q36-SPEC-C-FOCUSED'{return [ordered]@{temperature=0.45;top_p=0.90;top_k=30;min_p=0.0;presence_penalty=0.20;repetition_penalty=1.02}}
        default{throw ('Unknown Qwen3.6 sampler preset: '+$PresetId)}
    }
}
function Save-CampaignState {
    param($State)
    $State.UpdatedAtUtc=[DateTime]::UtcNow.ToString('o')
    Write-QwenPilotJson -Path $campaignStatePath -Object $State
}
function Invoke-QwenSemanticJob {
    param($Job,$Scene,$ScenePath,[string]$ApiModelId,[int]$ContextTokens,$Probe)
    $runId=Get-RunId
    $sampler=Get-QwenPilotSampler -PresetId ([string]$Job.PresetId)
    $body=[ordered]@{
        model=$ApiModelId
        messages=@(
            [ordered]@{role='system';content=[string]$Scene.SystemPrompt},
            [ordered]@{role='user';content=[string]$Scene.UserPrompt}
        )
        max_tokens=[int]$Scene.MaxTokens
        stream=$false
        enable_thinking=$true
    }
    foreach($key in $sampler.Keys){$body[$key]=$sampler[$key]}
    $serialized=ConvertTo-Json -InputObject $body -Depth 16 -Compress
    $resourceStart=$null;$resourceEnd=$null;$resourcePath=''
    $pid=[int](Get-Content -LiteralPath $serverStatePath -Raw -Encoding UTF8|ConvertFrom-Json).ProcessId
    if(Get-Command Get-LocalAIResourceSample -ErrorAction SilentlyContinue){
        $resourceStart=Get-LocalAIResourceSample -WorkspaceRoot $WorkspaceRoot -Label ($Job.JobId+':Start') -ProcessIds @($pid)
    }
    $started=(Get-Date).ToString('o');$response=$null;$failure=''
    try{$response=Invoke-RestMethod -Uri ($baseApi+'/v1/chat/completions') -Method Post -ContentType 'application/json' -Body $serialized -TimeoutSec 3600}catch{$failure=$_.Exception.Message}
    if(Get-Command Get-LocalAIResourceSample -ErrorAction SilentlyContinue){
        $resourceEnd=Get-LocalAIResourceSample -WorkspaceRoot $WorkspaceRoot -Label ($Job.JobId+':End') -ProcessIds @($pid)
    }
    $finished=(Get-Date).ToString('o')
    $choice=$null;$message=$null;$finish='';$visible='';$reasoning='';$usage=$null
    if($response){
        $usage=$response.usage
        if($response.choices -and $response.choices.Count -gt 0){$choice=$response.choices[0];$finish=[string]$choice.finish_reason;$message=$choice.message}
        if($message){$visible=[string]$message.content;$reasoning=[string]$message.reasoning_content}
    }
    $settingsEcho=$null
    if($response -and $response.PSObject.Properties['applied_generation_settings']){$settingsEcho=$response.applied_generation_settings}
    $settingsStatus=if($settingsEcho){'RuntimeEchoAvailable; compare each field to requested'}else{'RequestedInSerializedRequest; no response echo; actual-applied status unverified'}
    $actualPromptTokens=$null
    if($usage -and $usage.PSObject.Properties['prompt_tokens']){$actualPromptTokens=[int]$usage.prompt_tokens}
    $status='Failed'
    if($null -eq $actualPromptTokens -or $null -eq $Probe.UsagePromptTokens -or $actualPromptTokens -ne [int]$Probe.UsagePromptTokens){
        $status='FailedTemplateTokenParity'
        $failure=('Exact chat-template prompt-token parity mismatch. Probe={0}; actual generation={1}. This cell cannot qualify for pilot reuse.' -f $Probe.UsagePromptTokens,$actualPromptTokens)
    }elseif(-not $failure -and $finish -eq 'stop' -and -not [string]::IsNullOrWhiteSpace($visible)){$status='Completed'}
    elseif($finish -eq 'length'){$status='FailedTruncated'}
    elseif($failure -match '(?i)out of memory|allocation|vk_error|device lost|not enough memory'){$status='FailedResource'}
    $record=[pscustomobject]@{
        SchemaVersion=1;RunId=$runId;CampaignId=[string]$manifest.CampaignId;JobId=[string]$Job.JobId;LaneId=[string]$Job.LaneId;Status=$status
        ModelId=[string]$model.ModelId;ModelSha256=$expectedModelSha;RuntimeId=$runtimeId;RuntimeVersion=$RuntimeVersion;RuntimeSha256=$expectedRuntimeSha;ApiModelId=$ApiModelId
        SceneId=[string]$Job.SceneId;ScenePath=$ScenePath;SceneSha256=(Get-FileHash -LiteralPath $ScenePath -Algorithm SHA256).Hash.ToLowerInvariant()
        PromptSha256=(Get-HashText ([string]$Scene.UserPrompt));SystemPromptSha256=(Get-HashText ([string]$Scene.SystemPrompt))
        TemplateIdentity=$Probe.TemplateIdentity;TemplateSha256=$null;TemplateHashStatus=$Probe.TemplateHashStatus
        ContextTokens=$ContextTokens;Probe=$Probe;MaxOutputTokens=[int]$Scene.MaxTokens;Thinking='On'
        PresetId=[string]$Job.PresetId;RequestedSampler=$sampler;SerializedRequest=$serialized;SerializedRequestSha256=Get-HashText $serialized
        AppliedSamplerEcho=$settingsEcho;AppliedSamplerStatus=$settingsStatus
        StartedAt=$started;CompletedAt=$finished;ElapsedSeconds=([DateTime]::Parse($finished)-[DateTime]::Parse($started)).TotalSeconds
        PromptTokens=$(if($usage -and $usage.PSObject.Properties['prompt_tokens']){[int]$usage.prompt_tokens}else{$null})
        CompletionTokens=$(if($usage -and $usage.PSObject.Properties['completion_tokens']){[int]$usage.completion_tokens}else{$null})
        FinishReason=$finish;VisibleContent=$visible;ReasoningContent=$reasoning;Usage=$usage;Response=$response;Failure=$failure
        ResourceStart=$resourceStart;ResourceEnd=$resourceEnd;Temperature=$null;TemperatureStatus='NotMapped'
        SemanticReview='PendingHumanReview';TaskSuccess='NotScored';RoleQualification='Unqualified'
    }
    $recordPath=Write-QwenPilotJobRecord -Record $record
    if($resourceStart){$resourcePath=Save-LocalAIResourceSample -WorkspaceRoot $WorkspaceRoot -Sample $resourceStart -RunId $runId}
    if($resourceEnd){$resourcePath=Save-LocalAIResourceSample -WorkspaceRoot $WorkspaceRoot -Sample $resourceEnd -RunId $runId}
    return [pscustomobject]@{Record=$record;Path=$recordPath;ResourcePath=$resourcePath}
}
function Get-OrInitializeCampaignState {
    $state=$null
    if(Test-Path -LiteralPath $campaignStatePath -PathType Leaf){
        $state=Get-Content -LiteralPath $campaignStatePath -Raw -Encoding UTF8|ConvertFrom-Json
        if([string]$state.CampaignId -ne [string]$manifest.CampaignId -or [string]$state.RuntimeSha256 -ine $expectedRuntimeSha -or [string]$state.ModelSha256 -ine $expectedModelSha){
            throw 'Existing campaign state identity mismatch. It is preserved; no overwrite or rerun is allowed.'
        }
        foreach($job in @($state.Jobs)){
            if([string]$job.Status -eq 'Running'){
                $job.Status='Interrupted'
                $job.ErrorMessage='Process ended while this cell was marked Running. Immutable run records were searched for recovery.'
                $matching=$null
                if(Test-Path -LiteralPath $runRoot -PathType Container){
                    foreach($file in @(Get-ChildItem -LiteralPath $runRoot -Filter '*.json' -File -Recurse|Sort-Object LastWriteTime -Descending)){
                        try{
                            $candidate=Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8|ConvertFrom-Json
                            if([string]$candidate.JobId -eq [string]$job.JobId -and [string]$candidate.CampaignId -eq [string]$manifest.CampaignId -and [string]$candidate.RuntimeSha256 -ieq $expectedRuntimeSha -and [string]$candidate.ModelSha256 -ieq $expectedModelSha){$matching=[pscustomobject]@{Path=$file.FullName;Record=$candidate};break}
                        }catch{}
                    }
                }
                if($matching){
                    $job.RunId=[string]$matching.Record.RunId
                    $job.RunJsonPath=$matching.Path
                    $job.Status=[string]$matching.Record.Status
                    if($job.Status -eq 'Completed'){$job.ErrorMessage='Recovered a completed immutable run record; do not regenerate this exact pilot cell.'}
                    else{$job.ErrorMessage='Recovered immutable failed run record; failure remains visible and requires review.'}
                }
                $job.UpdatedAtUtc=[DateTime]::UtcNow.ToString('o')
            }
        }
        Save-CampaignState $state
        return $state
    }
    $jobs=@()
    foreach($sourceJob in @($manifest.Jobs)){
        $jobs+= [pscustomobject]@{
            JobId=[string]$sourceJob.JobId;SceneId=[string]$sourceJob.SceneId;PresetId=[string]$sourceJob.PresetId
            Status='Pending';Attempt=0;RunId=$null;RunJsonPath=$null;ErrorMessage='';ContextTokens=$null;AttemptHistory=@()
        }
    }
    $state=[pscustomobject]@{
        SchemaVersion=1;CampaignId=[string]$manifest.CampaignId;RuntimeVersion=$RuntimeVersion;RuntimeId=$runtimeId
        RuntimeSha256=$expectedRuntimeSha;ModelId=[string]$model.ModelId;ModelSha256=$expectedModelSha
        ManifestPath=$manifestPath;ManifestSha256=(Get-FileHash -LiteralPath $manifestPath -Algorithm SHA256).Hash.ToLowerInvariant()
        Status='Prepared';CreatedAtUtc=[DateTime]::UtcNow.ToString('o');UpdatedAtUtc=[DateTime]::UtcNow.ToString('o')
        ConcurrentGenerations=1;Jobs=$jobs;ModelStageGenerations=0;LastCompletionScreen=$null
    }
    Save-CampaignState $state
    return $state
}

# Validate the installed inference runtime and exact model identity before any server request.
$runtimePath=[System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot ([string]$runtime.ExecutableRelativePath)))
if(-not(Test-Path -LiteralPath $runtimePath -PathType Leaf)){throw ('RustingStrata '+$RuntimeVersion+' executable missing: '+$runtimePath)}
$actualRuntimeSha=Get-Qwen36Sha256 -Path $runtimePath
if($actualRuntimeSha -ine $expectedRuntimeSha){throw ('Runtime SHA-256 mismatch. Expected {0}; actual {1}' -f $expectedRuntimeSha,$actualRuntimeSha)}
$actualModelSha=Get-Qwen36Sha256 -Path $modelPath
if($actualModelSha -ine $expectedModelSha){throw ('Qwen3.6 model SHA-256 mismatch. Expected {0}; actual {1}' -f $expectedModelSha,$actualModelSha)}
$state=Get-OrInitializeCampaignState
$pending=@($state.Jobs|Where-Object{[string]$_.Status -eq 'Pending'})
$interrupted=@($state.Jobs|Where-Object{[string]$_.Status -eq 'Interrupted'})
$failed=@($state.Jobs|Where-Object{[string]$_.Status -like 'Failed*'})
Write-Host ''
Write-Host ('Qwen3.6 {0} semantic pilot: completed {1}; pending {2}; interrupted {3}; failed {4}' -f $RuntimeVersion,@($state.Jobs|Where-Object{$_.Status -eq 'Completed'}).Count,$pending.Count,$interrupted.Count,$failed.Count) -ForegroundColor Cyan
Write-Host ('Manifest: {0}' -f $manifestPath)
Write-Host ('State: {0}' -f $campaignStatePath)
if($pending.Count -eq 0 -and $interrupted.Count -eq 0){Write-Host 'No pending or interrupted semantic jobs. Existing evidence is preserved.';return}
$confirm=Read-Host 'Type RUN for pending jobs, RESUME for interrupted jobs only, or 0 to cancel'
if($confirm -ceq 'RESUME'){
    foreach($job in $interrupted){$job.Status='Pending';$job.ErrorMessage='Requeued by explicit RESUME; prior attempt preserved.'}
    Save-CampaignState $state
}elseif($confirm -cne 'RUN'){Write-Host 'No jobs started.';return}

# Gate and load server at 4096 for the exact API chat-template tokenizer probes.
if(-not(Test-Path -LiteralPath $gatePath -PathType Leaf) -or [string](Get-Content -LiteralPath $gatePath -Raw|ConvertFrom-Json).Status -ne 'Passed'){
    [void](Invoke-Qwen36Preflight -WorkspaceRoot $WorkspaceRoot -Model $model -ModelPath $modelPath -Runtime $runtime -RunRoot $runRoot -GatePath $gatePath -HashWorkerScriptPath $hashWorker)
}
$stateFile=$serverStatePath
$startState=Ensure-QwenServerContext -ContextTokens 4096
$apiModelId=[string]$startState.ApiModelId
if([string]::IsNullOrWhiteSpace($apiModelId)){throw 'Server state has no exact API model ID after technical smoke.'}

# Plan four scene contexts through the exact same /v1/chat/completions template.
$scenePlans=@{}
$preflightPath=Join-Path $runRoot ('Qwen36_'+$RuntimeVersion+'_pilot_context_preflight_'+(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'.json')
$sceneIds=@('BM-CHRON-001','BM-SYNTH-001','BM-WRITE-001','BM-SEMANTIC-001')
foreach($sceneId in $sceneIds){
    $scenePath=Get-SceneFile $sceneId
    $scene=Get-Content -LiteralPath $scenePath -Raw -Encoding UTF8|ConvertFrom-Json
    $probe=Invoke-QwenTokenProbe -ApiModelId $apiModelId -Scene $scene -ScenePath $scenePath -ContextTokens 4096
    if($null -eq $probe.UsagePromptTokens){
        $scenePlans[$sceneId]=[pscustomobject]@{Status='HeldExactChatTokenCountUnavailable';ContextTokens=$null;Probe=$probe;ScenePath=$scenePath}
        continue
    }
    $required=[int]$probe.UsagePromptTokens+[int]$scene.MaxTokens+$memorySafetyTokens
    $selected=0;$approval=$null
    foreach($candidate in @(4096,6144,8192)){
        if($required -gt $candidate){continue}
        if($candidate -eq 4096){$selected=4096;break}
        $approval=Get-ContextApproval -ContextTokens $candidate
        if($null -ne $approval){$selected=$candidate;break}
    }
    if($selected -eq 0){
        $scenePlans[$sceneId]=[pscustomobject]@{Status='HeldNoSafeMeasuredContext';ContextTokens=$null;RequiredContextTokens=$required;Probe=$probe;ScenePath=$scenePath;Reason='Prompt token count plus full scene output allowance and 256-token reserve exceeds 4096, and no exact target-measured approval exists for 6144/8192.'}
        continue
    }
    $scenePlans[$sceneId]=[pscustomobject]@{Status='Fit';ContextTokens=$selected;RequiredContextTokens=$required;Probe=$probe;ScenePath=$scenePath;Approval=$approval}
}
Write-QwenPilotJson -Path $preflightPath -Object ([pscustomobject]@{
    SchemaVersion=1;CampaignId=[string]$manifest.CampaignId;RuntimeId=$runtimeId;RuntimeSha256=$expectedRuntimeSha
    ModelId=[string]$model.ModelId;ModelSha256=$expectedModelSha;ApiModelId=$apiModelId
    CreatedAtUtc=[DateTime]::UtcNow.ToString('o');Scenes=$scenePlans;SafetyReserveTokens=$memorySafetyTokens
    Rule='Actual chat endpoint /v1/chat/completions usage.prompt_tokens, max_tokens=1, same two messages/template. This is a tokenizer probe only, not semantic work. Actual output allowance remains the scene MaxTokens.'
})
Write-Host ('Context preflight record: {0}' -f $preflightPath)
$pilotBlocked=@($scenePlans.GetEnumerator()|Where-Object{$_.Value.Status -ne 'Fit'})
if($pilotBlocked.Count -gt 0){
    foreach($item in $pilotBlocked){Write-Host ('HELD {0}: {1}' -f $item.Key,$item.Value.Status) -ForegroundColor Yellow}
    Write-Host 'At least one scene failed exact tokenizer or memory preflight. No semantic generation started. Review the per-scene preflight record.'
    Stop-Qwen36Server -StatePath $serverStatePath
    return
}

$sharedRuntimeFailure=$false
foreach($job in @($state.Jobs|Where-Object{$_.Status -eq 'Pending'})){
    $scenePath=Get-SceneFile ([string]$job.SceneId)
    $scene=Get-Content -LiteralPath $scenePath -Raw -Encoding UTF8|ConvertFrom-Json
    $plan=$scenePlans[[string]$job.SceneId]
    if($plan.ContextTokens -ne [int]$startState.ContextTokens){
        $startState=Ensure-QwenServerContext -ContextTokens ([int]$plan.ContextTokens)
        $apiModelId=[string]$startState.ApiModelId
    }
    if([int]$plan.ContextTokens -ne [int]$startState.ContextTokens){throw 'Runtime context identity mismatch before semantic dispatch.'}
    $job.Status='Running';$job.Attempt=[int]$job.Attempt+1;$job.ContextTokens=[int]$plan.ContextTokens;$job.StartedAtUtc=[DateTime]::UtcNow.ToString('o');$job.UpdatedAtUtc=$job.StartedAtUtc
    Save-CampaignState $state
    Write-Host ('[{0}/7] {1} | {2} | context={3} | max_tokens={4}' -f ([array]::IndexOf(@($manifest.Jobs.JobId),$job.JobId)+1),$job.SceneId,$job.PresetId,$plan.ContextTokens,$scene.MaxTokens) -ForegroundColor Cyan
    try{
        $result=Invoke-QwenSemanticJob -Job $job -Scene $scene -ScenePath $scenePath -ApiModelId $apiModelId -ContextTokens ([int]$plan.ContextTokens) -Probe $plan.Probe
        $job.Status=[string]$result.Record.Status;$job.RunId=[string]$result.Record.RunId;$job.RunJsonPath=[string]$result.Path;$job.ErrorMessage=[string]$result.Record.Failure;$job.CompletedAtUtc=[DateTime]::UtcNow.ToString('o')
        $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempt;Status=$job.Status;RunId=$job.RunId;RunJsonPath=$job.RunJsonPath;StartedAtUtc=$job.StartedAtUtc;CompletedAtUtc=$job.CompletedAtUtc;ErrorMessage=$job.ErrorMessage;SerializedRequestSha256=$result.Record.SerializedRequestSha256;SceneSha256=$result.Record.SceneSha256;ContextTokens=$job.ContextTokens})
        $state.ModelStageGenerations=[int]$state.ModelStageGenerations+1
        if($job.Status -like 'FailedResource'){$sharedRuntimeFailure=$true}
    }catch{
        $job.Status='Failed';$job.ErrorMessage=$_.Exception.Message;$job.CompletedAtUtc=[DateTime]::UtcNow.ToString('o')
        $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempt;Status='Failed';StartedAtUtc=$job.StartedAtUtc;CompletedAtUtc=$job.CompletedAtUtc;ErrorMessage=$job.ErrorMessage;ContextTokens=$job.ContextTokens})
        if($_.Exception.Message -match '(?i)device lost|vk_error|out of memory|server exited|port 8081'){$sharedRuntimeFailure=$true}
    }
    Save-CampaignState $state
    if($sharedRuntimeFailure){
        foreach($remaining in @($state.Jobs|Where-Object{$_.Status -eq 'Pending'})){$remaining.Status='HeldSharedRuntimeFailure';$remaining.ErrorMessage='Held after shared runtime failure; independent runtime lane is not affected.'}
        Save-CampaignState $state
        break
    }
}
$completed=@($state.Jobs|Where-Object{$_.Status -eq 'Completed'}).Count
$failedCount=@($state.Jobs|Where-Object{$_.Status -like 'Failed*'}).Count
$heldCount=@($state.Jobs|Where-Object{$_.Status -like 'Held*'}).Count
$interruptedCount=@($state.Jobs|Where-Object{$_.Status -eq 'Interrupted'}).Count
$pendingCount=@($state.Jobs|Where-Object{$_.Status -eq 'Pending'}).Count
$runIds=@($state.Jobs|ForEach-Object{[string]$_.RunId}|Where-Object{$_}|Select-Object -Unique)
$state.Status=if($pendingCount -eq 0 -and $heldCount -eq 0 -and $interruptedCount -eq 0){'CompletedWithCellFailuresOrPendingReview'}else{'IncompleteOrHeld'}
$state.LastCompletionScreen=[pscustomobject]@{CreatedAtUtc=[DateTime]::UtcNow.ToString('o');Completed=$completed;Failed=$failedCount;Held=$heldCount;Interrupted=$interruptedCount;Pending=$pendingCount;ModelStageGenerations=$state.ModelStageGenerations;RunIds=$runIds;ContextPreflightPath=$preflightPath;StatePath=$campaignStatePath;RunRoot=$runRoot;NextAction='Human semantic review of visible outputs; task success remains unscored; do not start 48-job matrix until Orchestrator approval.'}
Save-CampaignState $state
try{Stop-Qwen36Server -StatePath $serverStatePath}catch{Write-Warning ('Qwen server stop did not complete cleanly. State/logs are preserved: '+$_.Exception.Message)}
Write-Host ''
Write-Host ('QWEN3.6 {0} PILOT COMPLETE / HELD' -f $RuntimeVersion) -ForegroundColor Cyan
Write-Host ('Completed={0}; Failed={1}; Held={2}; Interrupted={3}; Pending={4}' -f $completed,$failedCount,$heldCount,$interruptedCount,$pendingCount)
Write-Host ('Model-stage generations: {0}' -f $state.ModelStageGenerations)
Write-Host ('RunIds: '+($runIds -join ', '))
Write-Host ('Preflight: '+$preflightPath)
Write-Host ('Campaign state: '+$campaignStatePath)
Write-Host ('Evidence root: '+$runRoot)
Write-Host 'Semantic review: pending. Task success: not scored. Role qualification: unqualified.'
Write-Host 'Next action: inspect outputs with Orchestrator. The 48-generation matrix remains gated.'
