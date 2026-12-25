[CmdletBinding()]
param([string]$WorkspaceRoot='')
$ErrorActionPreference='Stop'
if([string]::IsNullOrWhiteSpace($WorkspaceRoot)){$WorkspaceRoot=Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $PSScriptRoot))}
$WorkspaceRoot=[System.IO.Path]::GetFullPath($WorkspaceRoot)
$checks=New-Object System.Collections.ArrayList
function Add-Check([string]$Name,[bool]$Passed,[string]$Detail){
    [void]$script:checks.Add([pscustomobject]@{Name=$Name;Passed=$Passed;Detail=$Detail})
    if($Passed){Write-Host ('[PASS] '+$Name) -ForegroundColor Green}else{Write-Host ('[FAIL] '+$Name+' - '+$Detail) -ForegroundColor Red}
}
function Read-Json([string]$Relative){
    $p=Join-Path $WorkspaceRoot $Relative
    if(-not(Test-Path -LiteralPath $p -PathType Leaf)){throw ('Required regression fixture missing: '+$p)}
    return (Get-Content -LiteralPath $p -Raw -Encoding UTF8|ConvertFrom-Json)
}
function Get-ScriptText([string]$Relative){$p=Join-Path $WorkspaceRoot $Relative;if(-not(Test-Path -LiteralPath $p -PathType Leaf)){throw ('Required script missing: '+$p)};return (Get-Content -LiteralPath $p -Raw -Encoding UTF8)}
$scriptPaths=@(
 'Launcher\Modules\PipelineRunner\run.ps1',
 'Launcher\Engine\PipelineEngine.ps1',
 'Launcher\Engine\Compute\ResourceSampling.ps1',
 'Launcher\Engine\Compute\ContextMemoryGate.ps1',
 'Launcher\Modules\KoboldCpp\run.ps1',
 'Launcher\Modules\RuntimeManager\run.ps1',
 'Launcher\Modules\ExecutionCampaignCenter\run.ps1',
 'Launcher\Modules\Qwen35Inference\run.ps1',
 'Launcher\Modules\Qwen35Inference\RustingStrataLifecycle.ps1',
 'Launcher\Modules\Qwen35Inference\Qwen36SemanticCampaign.ps1',
 'Launcher\Modules\Qwen4PleInference\run.ps1',
 'Launcher\Modules\Qwen4PleInference\Qwen4PleLifecycle.ps1',
 'Launcher\Modules\Qwen4PleInference\Qwen4SemanticPilot.ps1',
 'Launcher\Engine\Diagnostics\Test-ExecutorCampaignV0510.ps1'
)
foreach($relative in $scriptPaths){
    $path=Join-Path $WorkspaceRoot $relative
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){Add-Check ('Required script: '+$relative) $false 'File missing';continue}
    $tokens=$null;$errors=$null
    [void][System.Management.Automation.Language.Parser]::ParseFile($path,[ref]$tokens,[ref]$errors)
    Add-Check ('Windows PowerShell 5.1 syntax: '+$relative) (@($errors).Count -eq 0) (@($errors|ForEach-Object{$_.Message}) -join '; ')
}
$campaignRoot='Config\Benchmarks\Campaigns\'
$first=Read-Json ($campaignRoot+'InitialStandalone18_SourceRecovery_v0.1.json')
Add-Check 'Initial standalone 18 is separately preserved and not fabricated' ([int]$first.DeclaredJobCount -eq 18 -and @($first.Jobs).Count -eq 0 -and [string]$first.Status -eq 'BlockedMissingAuthority') 'Expected 18 declared, zero invented jobs, explicit blocker.'
$legacy=Read-Json ($campaignRoot+'LegacyTargetedCore42_v0.5.1.json')
$laneCounts=@{}
foreach($job in @($legacy.Jobs)){if(-not $laneCounts.ContainsKey([string]$job.LaneId)){$laneCounts[[string]$job.LaneId]=0};$laneCounts[[string]$job.LaneId]++}
$legacyCountsOk=(@($legacy.Jobs).Count -eq 42 -and $laneCounts['GEMMA-SYNTH-LADDER-12'] -eq 12 -and $laneCounts['GEMMA-SEMANTIC-CROSSVALIDATION-6'] -eq 6 -and $laneCounts['PHI-AUDIT-LADDER-9'] -eq 9 -and $laneCounts['PHI-SEMANTIC-CROSSVALIDATION-6'] -eq 6 -and $laneCounts['NEMO-CHRON-6'] -eq 6 -and $laneCounts['DEEPSEEK-TRACE-3'] -eq 3)
Add-Check 'Targeted legacy core is exactly 42 and lanes are separate' $legacyCountsOk ("Job count={0}; lanes={1}" -f @($legacy.Jobs).Count,($laneCounts.GetEnumerator()|%{'{0}={1}' -f $_.Key,$_.Value} -join ', '))
$conditional=Read-Json ($campaignRoot+'NemotronConditionalOneFactor6_v0.5.1.json')
Add-Check 'Nemotron conditional six are outside the core 42' (@($conditional.Jobs).Count -eq 6 -and [int]$legacy.JobCount -eq 42 -and -not (@($legacy.Jobs|Where-Object{$_.LaneId -eq 'NEMO-N4-ONE-FACTOR-6'}).Count -gt 0)) 'Conditional N4 one-factor cells must be a separate held manifest.'
$pipeState=Read-Json 'Archive\BenchmarkCampaign_v0160\State\PipelineBenchmarkCampaign_v0160.json'
$completed=@($pipeState.Jobs|Where-Object{$_.Status -eq 'Completed'}).Count
$failed=@($pipeState.Jobs|Where-Object{$_.Status -eq 'Failed'}).Count
Add-Check 'Historical v0.16.0 campaign remains 18 cells, 12 completed, 6 failed' (@($pipeState.Jobs).Count -eq 18 -and $completed -eq 12 -and $failed -eq 6) ("Actual count={0}, completed={1}, failed={2}" -f @($pipeState.Jobs).Count,$completed,$failed)
Add-Check 'Historical v0.16.0 is not queued for automatic rerun' ((Get-ScriptText 'Launcher\Modules\ExecutionCampaignCenter\run.ps1').Contains('No queue is started from this menu') -and (Get-ScriptText 'Launcher\Modules\PipelineRunner\run.ps1').Contains('Invoke-PipelineBenchmarkCampaign')) 'Historical state is only reviewable; new pipeline campaign remains separate.'
$originalK=Read-Json 'Archive\BenchmarkCampaign_v0160\Pipelines\Pilot_Kestrel_GemmaControl_v0160.json'
$repairK=Read-Json 'Config\Pipelines\Pilot_Kestrel_GemmaControl_v0161.json'
$originalPhi=Read-Json 'Archive\BenchmarkCampaign_v0160\Pipelines\Pilot_Kestrel_PhiSpecialists_v0160.json'
$repairPhi=Read-Json 'Config\Pipelines\Pilot_Kestrel_PhiSpecialists_v0161.json'
function Compare-StageContracts($a,$b){
    if(@($a.Stages).Count -ne @($b.Stages).Count){return $false}
    for($i=0;$i -lt @($a.Stages).Count;$i++){
        $x=$a.Stages[$i];$y=$b.Stages[$i]
        foreach($property in @('Id','MaxTokens','MinimumOutputTokens','SystemPrompt','UserPromptTemplate')){
            $xv='';$yv=''
            if($null -ne $x.PSObject.Properties[$property]){$xv=[string]$x.PSObject.Properties[$property].Value}
            if($null -ne $y.PSObject.Properties[$property]){$yv=[string]$y.PSObject.Properties[$property].Value}
            if($xv -cne $yv){return $false}
        }
        if((ConvertTo-Json -InputObject $x.OutputValidation -Depth 20 -Compress) -cne (ConvertTo-Json -InputObject $y.OutputValidation -Depth 20 -Compress)){return $false}
    }
    return $true
}
Add-Check 'Kestrel Gemma v0.16.1 preserves original prompts, contracts and output allowances' (Compare-StageContracts $originalK $repairK) 'Original prompt templates, stage IDs, OutputValidation, MaxTokens and MinimumOutputTokens must be identical.'
Add-Check 'Kestrel Phi v0.16.1 preserves original prompts, contracts and output allowances' (Compare-StageContracts $originalPhi $repairPhi) 'Original prompt templates, stage IDs, OutputValidation, MaxTokens and MinimumOutputTokens must be identical.'
$kestrelContextOk=$true
foreach($stage in @($repairK.Stages)+@($repairPhi.Stages)){
    if($null -eq $stage.ContextPlan -or [int]$stage.ContextPlan.ContextTokens -ne 6144 -or $stage.ContextPlan.RequiresTargetMeasuredApproval -ne $true){$kestrelContextOk=$false}
}
Add-Check 'Kestrel candidate 6144 contexts remain fail-closed pending target measurement' $kestrelContextOk 'A larger context is not considered safe without exact target approval.'
$repairStages=@($repairPhi.Stages|Where-Object{$_.ContractRepair.Enabled})
$repairOk=($repairStages.Count -eq 1 -and [int]$repairStages[0].ContractRepair.MaxAttempts -eq 1 -and $repairStages[0].ContractRepair.RequireSameMaxTokens -eq $true -and $repairStages[0].ContractRepair.FailurePolicy -eq 'Stop')
Add-Check 'Kestrel repair is one attempt at unchanged output allowance' $repairOk 'No word budget or max token reduction is permitted.'
$q36Pilot88=Read-Json ($campaignRoot+'Qwen36_1.8.8_SemanticPilot7_v0.5.1.json')
$q36Pilot89=Read-Json ($campaignRoot+'Qwen36_1.8.9_SemanticPilot7_v0.5.1.json')
$q36Long88=Read-Json ($campaignRoot+'Qwen36_1.8.8_FullMatrix48_v0.5.1.json')
$q36Long89=Read-Json ($campaignRoot+'Qwen36_1.8.9_FullMatrix48_v0.5.1.json')
Add-Check 'Qwen3.6 1.8.8 and 1.8.9 have independent seven-request pilots' (@($q36Pilot88.Jobs).Count -eq 7 -and @($q36Pilot89.Jobs).Count -eq 7 -and $q36Pilot88.Runtime.Version -eq '1.8.8' -and $q36Pilot89.Runtime.Version -eq '1.8.9' -and $q36Pilot88.Runtime.RuntimeSha256 -ne $q36Pilot89.Runtime.RuntimeSha256) 'The two runtime versions must have seven jobs each, not seven pooled.'
Add-Check 'Qwen3.6 long matrix is 48 per runtime and remains gated' (@($q36Long88.Jobs).Count -eq 48 -and @($q36Long89.Jobs).Count -eq 48 -and [string]$q36Long88.Status -match 'Gated' -and [string]$q36Long89.Status -match 'Gated') 'Both 48-generation lanes remain blocked before Orchestrator review.'
$q36Sampler=$q36Pilot89.Jobs
$q36Expected=@(
 @{id='QWEN36-THINK-BASE';temperature=1.0;top_p=0.95;top_k=20;min_p=0.0;presence_penalty=1.5;repetition_penalty=1.0},
 @{id='Q36-SPEC-A-REASONING';temperature=0.70;top_p=0.95;top_k=40;min_p=0.02;presence_penalty=0.80;repetition_penalty=1.05},
 @{id='Q36-SPEC-B-WRITING';temperature=1.05;top_p=0.97;top_k=40;min_p=0.03;presence_penalty=0.20;repetition_penalty=1.05},
 @{id='Q36-SPEC-C-FOCUSED';temperature=0.45;top_p=0.90;top_k=30;min_p=0.0;presence_penalty=0.20;repetition_penalty=1.02}
)
$q36SamplerOk=$true
foreach($expected in $q36Expected){
    $job=@($q36Sampler|Where-Object{$_.PresetId -eq $expected.id}|Select-Object -First 1)
    if($job.Count -ne 1){$q36SamplerOk=$false;continue}
    foreach($key in @('temperature','top_p','top_k','min_p','presence_penalty','repetition_penalty')){
        if([double]$job[0].SamplerOverrides.$key -ne [double]$expected[$key]){$q36SamplerOk=$false}
    }
    if([string]$job[0].Thinking -ne 'On'){$q36SamplerOk=$false}
}
Add-Check 'Qwen3.6 baseline and compound sampler values match v0.2 capability' $q36SamplerOk 'Exact field values and thinking enabled are required.'
$q4Pilot=Read-Json ($campaignRoot+'Qwen4_SemanticPilot7_v0.5.1.json')
$q4Long=Read-Json ($campaignRoot+'Qwen4_FullMatrix48_v0.5.1.json')
$q4Runtime=Read-Json ($campaignRoot+'Qwen4_RuntimeEntry_v0.5.1.json')
Add-Check 'Qwen4 has a separate seven-request pilot and 48-generation gated lane' (@($q4Pilot.Jobs).Count -eq 7 -and @($q4Long.Jobs).Count -eq 48 -and [string]$q4Pilot.Status -match 'Held' -and [string]$q4Long.Status -match 'Gated') 'Qwen4 is not pooled with Qwen3.6.'
$q4SamplerOk=$true
foreach($job in @($q4Pilot.Jobs)){
    if([string]$job.ReasoningEffort -ne 'high' -or [string]$job.Thinking -ne 'On'){$q4SamplerOk=$false}
}
Add-Check 'Qwen4 semantic jobs require high reasoning and thinking enabled' $q4SamplerOk 'All pilot conditions must explicitly retain high reasoning and thinking.'
$registry=Read-Json 'Config\InferenceRuntimes\Qwen35RuntimeRegistry.json'
$q4Model=@($registry.Models|Where-Object{$_.ModelId -eq 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS'})
$q4IdentityOk=($q4Model.Count -eq 1 -and [string]$q4Model[0].KnownFirstShardSha256 -eq 'f16bc2bd2fec98d1b9157920e7d02cd7aa7aa5f6d7fa950d97e5a02ca3ec1a8c' -and [string]$q4Model[0].KnownSecondShardSha256 -eq '7acac59cc1bc60d702b85cb99bee81f9912a011b91e6051f836af5d45f70ad49' -and [string]$q4Model[0].PleSha256 -eq '537fac733dd303202d4d13e517fd27eb0726b4e6452a45ae6540fa5db067ba0e')
Add-Check 'Qwen4 first shard, second shard and external read-only PLE identities are explicit' $q4IdentityOk 'Exact independently identified hashes must remain separate.'
$q4Lifecycle=Get-ScriptText 'Launcher\Modules\Qwen4PleInference\Qwen4PleLifecycle.ps1'
$q4PilotScript=Get-ScriptText 'Launcher\Modules\Qwen4PleInference\Qwen4SemanticPilot.ps1'
Add-Check 'Qwen4 PLE lifecycle uses disk rows, q8 KV and owner-aware unload/stop' ($q4Lifecycle.Contains('--ple-rows') -and $q4Lifecycle.Contains("'disk'") -and $q4Lifecycle.Contains("'q8'") -and $q4Lifecycle.Contains('Invoke-Qwen4Unload') -and $q4Lifecycle.Contains('Test-Qwen4OwnedProcess') -and $q4Lifecycle.Contains('Stop-Qwen4OwnedProcess')) 'Qwen4 must verify process identity and positive unload before stopping.'
Add-Check 'Qwen4 external PLE is never copied or moved by active lifecycle' (-not ($q4Lifecycle -match '(?i)(Copy-Item|Move-Item|Rename-Item|Set-Content|Add-Content|Remove-Item).{0,150}E:\\RAG') -and -not $q4PilotScript.Contains('Copy-Item')) 'PLE must remain read-only; only size/hash/read operations are permitted.'
Add-Check 'Qwen4 semantic pilot is blocked until technical gate Passed' ($q4PilotScript.Contains("Status) -ne 'Passed'") -and $q4PilotScript.Contains('ReasoningEffort') -and $q4PilotScript.Contains("reasoning_effort='high'") -and $q4PilotScript.Contains('enable_thinking=$true')) 'Pilot must require exact technical gate and high reasoning.'
$initialQwenRunner=Get-ScriptText 'Launcher\Modules\Qwen35Inference\Qwen36SemanticCampaign.ps1'
Add-Check 'Qwen3.6 pilot uses exact chat-completions prompt-token probe and scene output caps' ($initialQwenRunner.Contains('usage.prompt_tokens') -and $initialQwenRunner.Contains('max_tokens=1') -and $initialQwenRunner.Contains('max_tokens=[int]$Scene.MaxTokens') -and $initialQwenRunner.Contains('enable_thinking=$true')) 'Token probe is separate from semantic requests; full scene MaxTokens is preserved.'
$q36RunnerBody=$initialQwenRunner
Add-Check 'Qwen3.6 pilot logs requested versus echoed sampler and does not claim qualification' ($q36RunnerBody.Contains('actual-applied status unverified') -and $q36RunnerBody.Contains('Unqualified') -and $q36RunnerBody.Contains('PendingHumanReview')) 'Unsupported or un-echoed sampler fields remain unverified.'
$resource=Get-ScriptText 'Launcher\Engine\Compute\ResourceSampling.ps1'
Add-Check 'Resource sampler leaves temperature unmapped and unavailable counters null' ($resource.Contains("Status='NotMapped'") -and $resource.Contains('ValueCelsius=$null') -and $resource.Contains('DedicatedMemoryFreeBytes')) 'No sensor or performance field may be invented.'
$contextGate=Get-ScriptText 'Launcher\Engine\Compute\ContextMemoryGate.ps1'
Add-Check 'Context override requires exact model/profile/host and RAM/GPU/commit reserves' ($contextGate.Contains('LaunchProfileSHA256') -and $contextGate.Contains('ModelSha256') -and $contextGate.Contains('ComputerName') -and $contextGate.Contains('MinimumGpuFreeBytes') -and $contextGate.Contains('MaximumCommitPercent')) 'No larger context can launch without a matching target-measured approval.'
$pipeline=Get-ScriptText 'Launcher\Modules\PipelineRunner\run.ps1'
Add-Check 'DeepSeek reasoning-only handoff is stored and hashed from API reasoning_content' ($pipeline.Contains('ReasoningText') -and $pipeline.Contains('EffectiveHandoffOutputSha256') -and $pipeline.Contains('ReasoningSource')) 'The handoff output must not be the ordinary assistant answer.'
Add-Check 'Pipeline contract repair is one attempt at unchanged MaxTokens then Stop' ($pipeline.Contains('ContractRepair') -and $pipeline.Contains('MaxAttempts') -and $pipeline.Contains('RequireFullOutputBudget') -and $pipeline.Contains('Output contract remained failed')) 'Repair must not reduce output or leave unresolved failure downstream.'
$campaignCenter=Get-ScriptText 'Launcher\Modules\ExecutionCampaignCenter\run.ps1'
Add-Check 'Persistent Review Last Campaign produces human and machine reports' ($campaignCenter.Contains('Review_Last_Campaign.json') -and $campaignCenter.Contains('Review_Last_Campaign.md') -and $campaignCenter.Contains('NextAvailableAction')) 'Completion/review must persist before returning to the launcher.'
$passed=@($checks|Where-Object{$_.Passed}).Count;$failed=$checks.Count-$passed
Write-Host ("Executor campaign v0.5.1 diagnostics: PASS={0}; FAIL={1}" -f $passed,$failed)
if($failed -gt 0){exit 1}
exit 0
