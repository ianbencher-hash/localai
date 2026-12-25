[CmdletBinding()]
param([string]$WorkspaceRoot='')
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
if([string]::IsNullOrWhiteSpace($WorkspaceRoot)){$WorkspaceRoot=Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $PSScriptRoot))}
$WorkspaceRoot=[System.IO.Path]::GetFullPath($WorkspaceRoot)
$moduleRoot=Join-Path $WorkspaceRoot 'Launcher\Modules\Qwen4PleInference'
. (Join-Path $moduleRoot 'Qwen4PleLifecycle.ps1')
$registryPath=Join-Path $WorkspaceRoot 'Config\InferenceRuntimes\Qwen35RuntimeRegistry.json'
$registry=Get-Content -LiteralPath $registryPath -Raw -Encoding UTF8|ConvertFrom-Json
$model=@($registry.Models|Where-Object{$_.ModelId -eq 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS'})
if($model.Count -ne 1){throw 'Qwen4 registry entry missing or ambiguous.'}
$model=$model[0]
$runtime=@($model.RuntimeCandidates|Where-Object{$_.RuntimeId -eq 'RustingStrata-1.8.9-Vulkan'})
if($runtime.Count -ne 1){throw 'Qwen4 RustingStrata 1.8.9 runtime entry missing.'}
$runtime=$runtime[0]
$manifestPath=Join-Path $WorkspaceRoot 'Config\Benchmarks\Campaigns\Qwen4_SemanticPilot7_v0.5.1.json'
$gatePath=Join-Path $WorkspaceRoot 'Launcher\State\Qwen4PleTechnicalGate.json'
if(-not(Test-Path -LiteralPath $manifestPath -PathType Leaf)){throw 'Qwen4 seven-request pilot manifest missing.'}
if(-not(Test-Path -LiteralPath $gatePath -PathType Leaf)){throw 'Qwen4 technical PLE gate has not passed.'}
$technicalGate=Get-Content -LiteralPath $gatePath -Raw -Encoding UTF8|ConvertFrom-Json
if([string]$technicalGate.Status -ne 'Passed'){throw ('Qwen4 semantic pilot blocked: technical gate status is '+[string]$technicalGate.Status)}
$manifest=Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8|ConvertFrom-Json
if([int]$manifest.JobCount -ne 7 -or @($manifest.Jobs).Count -ne 7){throw 'Qwen4 semantic pilot must contain exactly seven requests.'}
$modelRoot='Models\GGUF'
$launcher=Get-Content -LiteralPath (Join-Path $WorkspaceRoot 'Config\Launcher.json') -Raw -Encoding UTF8|ConvertFrom-Json
if($launcher.ModelRoot){$modelRoot=[string]$launcher.ModelRoot}
$modelRootPath=[System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot $modelRoot))
$firstMatches=@(Get-ChildItem -LiteralPath $modelRootPath -Filter ([string]$model.ExpectedFirstShard) -File -Recurse -ErrorAction SilentlyContinue)
if($firstMatches.Count -ne 1){throw ('Qwen4 first shard path ambiguous or missing. Found='+$firstMatches.Count)}
$modelPath=[System.IO.Path]::GetFullPath($firstMatches[0].FullName)
$secondPath=Join-Path (Split-Path -Parent $modelPath) ([string]$model.ExpectedSecondShardLink)
$plePath=[string]$model.PleSourcePath
$runtimePath=[System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot ([string]$runtime.ExecutableRelativePath)))
$expectedModelSha=[string]$model.KnownFirstShardSha256
$expectedSecondSha=[string]$model.KnownSecondShardSha256
$expectedRuntimeSha=[string]$runtime.ExpectedSha256
$expectedPleSha=[string]$model.PleSha256
if([string]$technicalGate.FirstShardSha256 -ine $expectedModelSha -or [string]$technicalGate.SecondShardSha256 -ine $expectedSecondSha -or [string]$technicalGate.PleSha256 -ine $expectedPleSha -or [string]$technicalGate.RuntimeSha256 -ine $expectedRuntimeSha){throw 'Qwen4 technical gate identity does not match the current two-shard model/PLE/runtime registry.'}
if((Get-Qwen4Sha256 $runtimePath) -ine $expectedRuntimeSha){throw 'Qwen4 runtime executable changed after technical gate.'}
if((Get-Qwen4Sha256 $modelPath) -ine $expectedModelSha){throw 'Qwen4 first GGUF shard changed after technical gate.'}
if(-not(Test-Path -LiteralPath $secondPath -PathType Leaf) -or (Get-Qwen4Sha256 $secondPath) -ine $expectedSecondSha){throw 'Qwen4 second GGUF shard missing or hash mismatch after technical gate.'}
if((Get-Qwen4Sha256 $plePath) -ine $expectedPleSha){throw 'External read-only PLE hash changed after technical gate.'}
$runRoot=Join-Path $WorkspaceRoot 'Logs\Benchmarks\Qwen4Semantic'
$stateRoot=Join-Path $WorkspaceRoot 'Launcher\State'
foreach($d in @($runRoot,$stateRoot)){if(-not(Test-Path -LiteralPath $d -PathType Container)){New-Item -ItemType Directory -Path $d -Force|Out-Null}}
$statePath=Join-Path $stateRoot 'Qwen4_SemanticPilot7_State.json'
$serverStatePath=Join-Path $stateRoot 'Qwen4PleRuntimeState.json'
$memoryApprovalPath=Join-Path $stateRoot 'Qwen4ContextMemoryApprovals.json'
$baseUrl='http://127.0.0.1:8081'
$safetyTokens=256

function Write-Q4Json([string]$Path,$Object){
    $dir=Split-Path -Parent $Path
    if(-not(Test-Path -LiteralPath $dir -PathType Container)){New-Item -ItemType Directory -Path $dir -Force|Out-Null}
    $tmp=$Path+'.'+[Guid]::NewGuid().ToString('N')+'.tmp'
    try{
        [System.IO.File]::WriteAllText($tmp,(ConvertTo-Json -InputObject $Object -Depth 40),(New-Object System.Text.UTF8Encoding($false)))
        if(Test-Path -LiteralPath $Path -PathType Leaf){Move-Item -LiteralPath $tmp -Destination $Path -Force}else{[System.IO.File]::Move($tmp,$Path)}
    }finally{if(Test-Path -LiteralPath $tmp -PathType Leaf){Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue}}
}
function Hash-Q4Text([string]$Text){
    $sha=[System.Security.Cryptography.SHA256]::Create()
    try{return ([BitConverter]::ToString($sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($Text)))).Replace('-','').ToLowerInvariant()}finally{$sha.Dispose()}
}
function Get-Q4Scene([string]$SceneId){
    $p=Join-Path $WorkspaceRoot ('Config\Benchmarks\Standalone\Scenes\'+$SceneId+'.json')
    if(-not(Test-Path -LiteralPath $p -PathType Leaf)){throw ('Qwen4 scene is missing: '+$SceneId)}
    return [pscustomobject]@{Path=$p;Scene=(Get-Content -LiteralPath $p -Raw -Encoding UTF8|ConvertFrom-Json)}
}
function Get-Q4ContextApproval([int]$ContextTokens){
    if(-not(Test-Path -LiteralPath $memoryApprovalPath -PathType Leaf)){return $null}
    $root=Get-Content -LiteralPath $memoryApprovalPath -Raw -Encoding UTF8|ConvertFrom-Json
    foreach($a in @($root.Approvals)){
        if([string]$a.Status -ne 'Approved'){continue}
        if([string]$a.ModelSha256 -ine $expectedModelSha -or [string]$a.SecondShardSha256 -ine $expectedSecondSha -or [string]$a.PleSha256 -ine $expectedPleSha -or [string]$a.RuntimeSha256 -ine $expectedRuntimeSha){continue}
        if([int]$a.ContextTokens -ne $ContextTokens -or [string]$a.ComputerName -ine $env:COMPUTERNAME){continue}
        if([long]$a.MinimumAvailableRamBytes -lt 6442450944 -or [long]$a.MinimumGpuFreeBytes -lt 1073741824 -or [double]$a.MaximumCommitPercent -gt 75){continue}
        if([long]$a.ObservedPeakWorkingSetBytes -le 0){continue}
        return $a
    }
    return $null
}
function Get-Q4Sampler($Job){
    if($null -eq $Job.SamplerOverrides){throw ('Qwen4 sampler missing for '+$Job.JobId)}
    return $Job.SamplerOverrides
}
function Save-Q4State($State){
    $State.UpdatedAtUtc=[DateTime]::UtcNow.ToString('o')
    Write-Q4Json -Path $statePath -Object $State
}
function Get-Q4State {
    if(Test-Path -LiteralPath $statePath -PathType Leaf){
        $st=Get-Content -LiteralPath $statePath -Raw -Encoding UTF8|ConvertFrom-Json
        if([string]$st.CampaignId -ne [string]$manifest.CampaignId -or [string]$st.ModelSha256 -ine $expectedModelSha -or [string]$st.SecondShardSha256 -ine $expectedSecondSha -or [string]$st.PleSha256 -ine $expectedPleSha -or [string]$st.RuntimeSha256 -ine $expectedRuntimeSha){throw 'Existing Qwen4 pilot state identity mismatch. It is preserved and not overwritten.'}
        foreach($j in @($st.Jobs)){
            if([string]$j.Status -eq 'Running'){
                $j.Status='Interrupted';$j.ErrorMessage='Process ended while this cell was marked Running. Searching immutable run records.'
                $match=$null
                if(Test-Path -LiteralPath $runRoot -PathType Container){
                    foreach($file in @(Get-ChildItem -LiteralPath $runRoot -Filter '*.json' -File -Recurse|Sort-Object LastWriteTime -Descending)){
                        try{
                            $candidate=Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8|ConvertFrom-Json
                            if([string]$candidate.JobId -eq [string]$j.JobId -and [string]$candidate.CampaignId -eq [string]$manifest.CampaignId -and [string]$candidate.RuntimeSha256 -ieq $expectedRuntimeSha -and [string]$candidate.ModelSha256 -ieq $expectedModelSha -and [string]$candidate.PleSha256 -ieq $expectedPleSha){$match=[pscustomobject]@{Path=$file.FullName;Record=$candidate};break}
                        }catch{}
                    }
                }
                if($match){$j.RunId=[string]$match.Record.RunId;$j.RunJsonPath=$match.Path;$j.Status=[string]$match.Record.Status;$j.ErrorMessage='Recovered immutable Qwen4 run record; no duplicate request is queued automatically.'}
            }
        }
        Save-Q4State $st
        return $st
    }
    $jobs=@()
    foreach($j in @($manifest.Jobs)){
        $jobs += [pscustomobject]@{JobId=[string]$j.JobId;SceneId=[string]$j.SceneId;PresetId=[string]$j.PresetId;Status='Pending';Attempt=0;RunId=$null;RunJsonPath=$null;ContextTokens=$null;ErrorMessage='';AttemptHistory=@()}
    }
    return [pscustomobject]@{SchemaVersion=1;CampaignId=[string]$manifest.CampaignId;ModelId=[string]$model.ModelId;ModelSha256=$expectedModelSha;SecondShardSha256=$expectedSecondSha;PlePath=$plePath;PleSha256=$expectedPleSha;RuntimeId=[string]$runtime.RuntimeId;RuntimeSha256=$expectedRuntimeSha;ApiModelId=[string]$technicalGate.ApiModelId;Status='Prepared';CreatedAtUtc=[DateTime]::UtcNow.ToString('o');UpdatedAtUtc=[DateTime]::UtcNow.ToString('o');ConcurrentGenerations=1;ModelStageGenerations=0;Jobs=$jobs}
}
function Invoke-Q4TokenProbe([string]$ApiModelId,$Scene,[string]$SceneId,[int]$Context){
    $sampler=[ordered]@{temperature=1.0;top_p=0.95;top_k=20;min_p=0.0;presence_penalty=0.0;repetition_penalty=1.0}
    $body=[ordered]@{
        model=$ApiModelId;messages=@([ordered]@{role='system';content=[string]$Scene.SystemPrompt},[ordered]@{role='user';content=[string]$Scene.UserPrompt})
        max_tokens=1;stream=$false;enable_thinking=$true;reasoning_effort='high'
    }
    foreach($k in $sampler.Keys){$body[$k]=$sampler[$k]}
    $json=ConvertTo-Json -InputObject $body -Depth 12 -Compress
    $response=$null;$failure=''
    try{$response=Invoke-RestMethod -Uri ($baseUrl+'/v1/chat/completions') -Method Post -ContentType 'application/json' -Body $json -TimeoutSec 180}catch{$failure=$_.Exception.Message}
    $tokens=$null;$usage=$null
    if($response){$usage=$response.usage;if($usage -and $usage.PSObject.Properties['prompt_tokens']){$tokens=[int]$usage.prompt_tokens}}
    return [pscustomobject]@{ProbeType='ExactChatTemplatePromptTokenUsage';SemanticGeneration=$false;SceneId=$SceneId;ContextTokens=$Context;PromptTokens=$tokens;Usage=$usage;SerializedRequest=$json;SerializedRequestSha256=Hash-Q4Text $json;TemplateIdentity='RustingStrata1.8.9 /v1/chat/completions server chat template';TemplateSha256=$null;TemplateHashStatus='NotExposedByAPI; no long-matrix reuse until separately resolved';Failure=$failure;CapturedAtUtc=[DateTime]::UtcNow.ToString('o')}
}
function Write-Q4JobRecord($Record){
    $folder=Join-Path $runRoot (Get-Date -Format 'yyyy-MM-dd')
    if(-not(Test-Path -LiteralPath $folder -PathType Container)){New-Item -ItemType Directory -Path $folder -Force|Out-Null}
    $p=Join-Path $folder ($Record.RunId+'.json')
    Write-Q4Json -Path $p -Object $Record
    return $p
}
function Invoke-Q4PilotJob($Job,$Scene,$ScenePath,[string]$ApiModelId,[int]$Context,$Probe){
    $sampler=Get-Q4Sampler $Job
    $body=[ordered]@{
        model=$ApiModelId;messages=@([ordered]@{role='system';content=[string]$Scene.SystemPrompt},[ordered]@{role='user';content=[string]$Scene.UserPrompt})
        max_tokens=[int]$Scene.MaxTokens;stream=$false;enable_thinking=$true;reasoning_effort='high'
    }
    foreach($k in $sampler.Keys){$body[$k]=$sampler[$k]}
    $serialized=ConvertTo-Json -InputObject $body -Depth 16 -Compress
    $resourceStart=Get-Qwen4SystemMemorySnapshot;$gpuStart=Get-Qwen4GpuSnapshot
    $started=[DateTime]::UtcNow.ToString('o');$response=$null;$failure=''
    try{$response=Invoke-RestMethod -Uri ($baseUrl+'/v1/chat/completions') -Method Post -ContentType 'application/json' -Body $serialized -TimeoutSec 3600}catch{$failure=$_.Exception.Message}
    $ended=[DateTime]::UtcNow.ToString('o');$resourceEnd=Get-Qwen4SystemMemorySnapshot;$gpuEnd=Get-Qwen4GpuSnapshot
    $choice=$null;$message=$null;$finish='';$visible='';$reasoning='';$usage=$null
    if($response){$usage=$response.usage;if($response.choices -and $response.choices.Count -gt 0){$choice=$response.choices[0];$finish=[string]$choice.finish_reason;$message=$choice.message};if($message){$visible=[string]$message.content;$reasoning=[string]$message.reasoning_content}}
    $actualPrompt=$null;if($usage -and $usage.PSObject.Properties['prompt_tokens']){$actualPrompt=[int]$usage.prompt_tokens}
    $status='Failed'
    if($null -eq $actualPrompt -or $null -eq $Probe.PromptTokens -or $actualPrompt -ne [int]$Probe.PromptTokens){$status='FailedTemplateTokenParity';$failure=('Exact chat-template prompt token parity mismatch: probe={0}; actual={1}' -f $Probe.PromptTokens,$actualPrompt)}
    elseif(-not $failure -and $finish -eq 'stop' -and -not [string]::IsNullOrWhiteSpace($visible)){$status='Completed'}
    elseif($finish -eq 'length'){$status='FailedTruncated'}
    elseif($failure -match '(?i)out of memory|device lost|vk_error|allocation'){$status='FailedResource'}
    $record=[pscustomobject]@{
        SchemaVersion=1;RunId=(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
        CampaignId=[string]$manifest.CampaignId;JobId=[string]$Job.JobId;Status=$status
        ModelId=[string]$model.ModelId;ModelSha256=$expectedModelSha;SecondShardSha256=$expectedSecondSha
        PlePath=$plePath;PleSha256=$expectedPleSha;RuntimeId=[string]$runtime.RuntimeId;RuntimeSha256=$expectedRuntimeSha;ApiModelId=$ApiModelId
        SceneId=[string]$Job.SceneId;ScenePath=$ScenePath;SceneSha256=(Get-Qwen4Sha256 $ScenePath)
        SystemPromptSha256=Hash-Q4Text ([string]$Scene.SystemPrompt);UserPromptSha256=Hash-Q4Text ([string]$Scene.UserPrompt)
        TemplateIdentity=$Probe.TemplateIdentity;TemplateSha256=$null;TemplateHashStatus=$Probe.TemplateHashStatus
        ContextTokens=$Context;PromptTokenProbe=$Probe;MaxOutputTokens=[int]$Scene.MaxTokens
        ReasoningEffort='high';Thinking='On';PresetId=[string]$Job.PresetId;RequestedSampler=$sampler
        SerializedRequest=$serialized;SerializedRequestSha256=Hash-Q4Text $serialized;AppliedSamplerEcho=$(if($response -and $response.PSObject.Properties['applied_generation_settings']){$response.applied_generation_settings}else{$null})
        AppliedSamplerStatus=$(if($response -and $response.PSObject.Properties['applied_generation_settings']){'Runtime echoed applied settings; field-by-field comparison required'}else{'Requested in serialized request; actual application unverified'})
        StartedAtUtc=$started;CompletedAtUtc=$ended;ElapsedSeconds=([DateTime]::Parse($ended)-[DateTime]::Parse($started)).TotalSeconds
        Usage=$usage;PromptTokens=$actualPrompt;CompletionTokens=$(if($usage -and $usage.PSObject.Properties['completion_tokens']){[int]$usage.completion_tokens}else{$null})
        FinishReason=$finish;VisibleContent=$visible;ReasoningContent=$reasoning;Response=$response;Failure=$failure
        ResourceStart=$resourceStart;ResourceEnd=$resourceEnd;GpuStart=$gpuStart;GpuEnd=$gpuEnd
        Temperature=[pscustomobject]@{Status='NotMapped';ValueCelsius=$null}
        HumanSemanticReview='Pending';TaskSuccess='NotScored';RoleQualification='Unqualified'
    }
    return [pscustomobject]@{Record=$record;Path=(Write-Q4JobRecord $record)}
}
$state=Get-Q4State
if(-not(Test-Path -LiteralPath $statePath -PathType Leaf)){Save-Q4State $state}
$pending=@($state.Jobs|Where-Object{$_.Status -eq 'Pending'});$interrupted=@($state.Jobs|Where-Object{$_.Status -eq 'Interrupted'})
if($pending.Count -eq 0 -and $interrupted.Count -eq 0){Write-Host 'No Qwen4 semantic pilot requests remain pending. Existing evidence is preserved.';return}
Write-Host ('Qwen4 semantic pilot: completed {0}; pending {1}; interrupted {2}' -f @($state.Jobs|Where-Object{$_.Status -eq 'Completed'}).Count,$pending.Count,$interrupted.Count) -ForegroundColor Cyan
Write-Host ('State: '+$statePath)
$confirm=Read-Host 'Type RUN for pending pilot cells, RESUME for interrupted cells, or 0 to cancel'
if($confirm -ceq 'RESUME'){foreach($j in $interrupted){$j.Status='Pending';$j.ErrorMessage='Requeued by explicit RESUME; prior attempt preserved.'};Save-Q4State $state}
elseif($confirm -cne 'RUN'){Write-Host 'No Qwen4 semantic cells started.';return}

$context=4096
$serverStatePath=Join-Path $stateRoot 'Qwen4PleRuntimeState.json'
$server=Start-Qwen4OwnedServer -ExecutablePath $runtimePath -ModelPath $modelPath -PlePath $plePath -RuntimeSha256 $expectedRuntimeSha -ModelSha256 $expectedModelSha -StatePath $serverStatePath -ContextTokens $context
$apiModelId=[string]$server.ApiModelId
$scenePlans=@{}
$preflightPath=Join-Path $runRoot ('Qwen4_context_preflight_'+(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'.json')
foreach($sceneId in @('BM-CHRON-001','BM-SYNTH-001','BM-WRITE-001','BM-SEMANTIC-001')){
    $sc=Get-Q4Scene $sceneId
    $probe=Invoke-Q4TokenProbe -ApiModelId $apiModelId -Scene $sc.Scene -SceneId $sceneId -Context $context
    if($null -eq $probe.PromptTokens){
        $largerApproval=Get-Q4ContextApproval 6144
        if($largerApproval){
            Stop-Qwen4Server -StatePath $serverStatePath
            $server=Start-Qwen4OwnedServer -ExecutablePath $runtimePath -ModelPath $modelPath -PlePath $plePath -RuntimeSha256 $expectedRuntimeSha -ModelSha256 $expectedModelSha -StatePath $serverStatePath -ContextTokens 6144
            $context=6144
            $apiModelId=[string]$server.ApiModelId
            $probe=Invoke-Q4TokenProbe -ApiModelId $apiModelId -Scene $sc.Scene -SceneId $sceneId -Context $context
        }
        if($null -eq $probe.PromptTokens){$scenePlans[$sceneId]=[pscustomobject]@{Status='HeldExactTokenCountUnavailable';Probe=$probe;ContextTokens=$null;ScenePath=$sc.Path};continue}
    }
    $required=[int]$probe.PromptTokens+[int]$sc.Scene.MaxTokens+$safetyTokens
    $selected=0;$approval=$null
    if($required -le $context){$selected=$context}
    elseif($required -le 6144){$approval=Get-Q4ContextApproval 6144;if($approval){$selected=6144}}
    elseif($required -le 8192){$approval=Get-Q4ContextApproval 8192;if($approval){$selected=8192}}
    if($selected -eq 0){$scenePlans[$sceneId]=[pscustomobject]@{Status='HeldNoSafeContextApproval';RequiredContextTokens=$required;Probe=$probe;ContextTokens=$null;ScenePath=$sc.Path}}
    else{$scenePlans[$sceneId]=[pscustomobject]@{Status='Fit';RequiredContextTokens=$required;Probe=$probe;ContextTokens=$selected;Approval=$approval;ScenePath=$sc.Path}}
}
Write-Q4Json -Path $preflightPath -Object ([pscustomobject]@{
    SchemaVersion=1;CampaignId=[string]$manifest.CampaignId;ModelId=[string]$model.ModelId;ModelSha256=$expectedModelSha;SecondShardSha256=$expectedSecondSha
    PlePath=$plePath;PleSha256=$expectedPleSha;RuntimeSha256=$expectedRuntimeSha;ApiModelId=$apiModelId
    ContextPlan=$scenePlans;SafetyReserveTokens=$safetyTokens;CreatedAtUtc=[DateTime]::UtcNow.ToString('o')
    Note='Per-scene exact prompt-token usage from /v1/chat/completions max_tokens=1 is an unscored tokenizer probe. Full scene MaxTokens remains unchanged.'
})
if(@($scenePlans.GetEnumerator()|Where-Object{$_.Value.Status -ne 'Fit'}).Count -gt 0){
    Write-Host 'At least one Qwen4 scene is held by tokenizer or memory gate. No semantic generation started.' -ForegroundColor Yellow
    Stop-Qwen4Server -StatePath $serverStatePath
    return
}
$sharedFailure=$false
foreach($job in @($state.Jobs|Where-Object{$_.Status -eq 'Pending'})){
    $sc=Get-Q4Scene ([string]$job.SceneId);$plan=$scenePlans[[string]$job.SceneId]
    if([int]$server.ContextTokens -ne [int]$plan.ContextTokens){
        Stop-Qwen4Server -StatePath $serverStatePath
        $server=Start-Qwen4OwnedServer -ExecutablePath $runtimePath -ModelPath $modelPath -PlePath $plePath -RuntimeSha256 $expectedRuntimeSha -ModelSha256 $expectedModelSha -StatePath $serverStatePath -ContextTokens ([int]$plan.ContextTokens)
    }
    $job.Status='Running';$job.Attempt=[int]$job.Attempt+1;$job.ContextTokens=[int]$plan.ContextTokens;$job.StartedAtUtc=[DateTime]::UtcNow.ToString('o');Save-Q4State $state
    try{
        $result=Invoke-Q4PilotJob -Job $job -Scene $sc.Scene -ScenePath $sc.Path -ApiModelId $apiModelId -Context ([int]$plan.ContextTokens) -Probe $plan.Probe
        $job.Status=[string]$result.Record.Status;$job.RunId=[string]$result.Record.RunId;$job.RunJsonPath=[string]$result.Path;$job.ErrorMessage=[string]$result.Record.Failure
        $job.CompletedAtUtc=[DateTime]::UtcNow.ToString('o')
        $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempt;Status=$job.Status;RunId=$job.RunId;RunJsonPath=$job.RunJsonPath;StartedAtUtc=$job.StartedAtUtc;CompletedAtUtc=$job.CompletedAtUtc;ContextTokens=$job.ContextTokens;SerializedRequestSha256=$result.Record.SerializedRequestSha256})
        $state.ModelStageGenerations=[int]$state.ModelStageGenerations+1
        if($job.Status -eq 'FailedResource'){$sharedFailure=$true}
    }catch{
        $job.Status='Failed';$job.ErrorMessage=$_.Exception.Message;$job.CompletedAtUtc=[DateTime]::UtcNow.ToString('o')
        $state.ModelStageGenerations=[int]$state.ModelStageGenerations+1
        $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempt;Status='Failed';StartedAtUtc=$job.StartedAtUtc;CompletedAtUtc=$job.CompletedAtUtc;ErrorMessage=$job.ErrorMessage})
        if($_.Exception.Message -match '(?i)device lost|vk_error|out of memory|server exited|8081'){$sharedFailure=$true}
    }
    Save-Q4State $state
    if($sharedFailure){foreach($rest in @($state.Jobs|Where-Object{$_.Status -eq 'Pending'})){$rest.Status='HeldSharedRuntimeFailure';$rest.ErrorMessage='Held after shared Qwen4 runtime failure.'};Save-Q4State $state;break}
}
$done=@($state.Jobs|Where-Object{$_.Status -eq 'Completed'}).Count;$fails=@($state.Jobs|Where-Object{$_.Status -like 'Failed*'}).Count;$held=@($state.Jobs|Where-Object{$_.Status -like 'Held*'}).Count
$runIds=@($state.Jobs|ForEach-Object{[string]$_.RunId}|Where-Object{$_}|Select-Object -Unique)
$state.LastCompletionScreen=[pscustomobject]@{CreatedAtUtc=[DateTime]::UtcNow.ToString('o');Completed=$done;Failed=$fails;Held=$held;RunIds=$runIds;ModelStageGenerations=$state.ModelStageGenerations;StatePath=$statePath;PreflightPath=$preflightPath;EvidenceRoot=$runRoot;SemanticReview='Pending';TaskSuccess='NotScored';Qualification='Unqualified';NextAction='Human semantic review with Orchestrator. The 48-generation Qwen4 matrix remains gated.'}
Save-Q4State $state
try{Stop-Qwen4Server -StatePath $serverStatePath}catch{Write-Warning ('Qwen4 server shutdown needs recovery; state preserved: '+$_.Exception.Message)}
Write-Host ''
Write-Host 'QWEN4 SEVEN-REQUEST SEMANTIC PILOT' -ForegroundColor Cyan
Write-Host ('Completed={0}; Failed={1}; Held={2}; RunIds={3}' -f $done,$fails,$held,($runIds -join ', '))
Write-Host ('State: '+$statePath);Write-Host ('Preflight: '+$preflightPath);Write-Host ('Evidence: '+$runRoot)
Write-Host 'Semantic review pending. Task success unscored. The 48-generation matrix remains gated.'
