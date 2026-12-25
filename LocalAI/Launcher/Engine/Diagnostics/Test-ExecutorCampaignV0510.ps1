[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$WorkspaceRoot)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$WorkspaceRoot=[System.IO.Path]::GetFullPath($WorkspaceRoot)
$checks=New-Object System.Collections.ArrayList
function Add-Check([string]$Name,[bool]$Passed,[string]$Detail){
    [void]$script:checks.Add([pscustomobject]@{Name=$Name;Passed=$Passed;Detail=$Detail})
    if($Passed){Write-Host ('[PASS] '+$Name) -ForegroundColor Green}else{Write-Host ('[FAIL] '+$Name+' - '+$Detail) -ForegroundColor Red}
}
function Read-LocalAIJson([string]$Relative){
    $path=Join-Path $WorkspaceRoot $Relative
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw ('Required regression file missing: '+$path)}
    return (Get-Content -LiteralPath $path -Raw -Encoding UTF8|ConvertFrom-Json)
}
function Read-LocalAIText([string]$Relative){
    $path=Join-Path $WorkspaceRoot $Relative
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw ('Required regression script missing: '+$path)}
    return (Get-Content -LiteralPath $path -Raw -Encoding UTF8)
}
function Get-CountByLane($Jobs){
    $counts=@{}
    foreach($job in @($Jobs)){
        $lane=[string]$job.LaneId
        if(-not $counts.ContainsKey($lane)){$counts[$lane]=0}
        $counts[$lane]++
    }
    return $counts
}
function Compare-KestrelStageContracts($Original,$Repair){
    if(@($Original.Stages).Count -ne @($Repair.Stages).Count){return $false}
    for($i=0;$i -lt @($Original.Stages).Count;$i++){
        $a=$Original.Stages[$i];$b=$Repair.Stages[$i]
        foreach($property in @('Id','MaxTokens','MinimumOutputTokens','SystemPrompt','UserPromptTemplate')){
            $av='';$bv=''
            if($null -ne $a.PSObject.Properties[$property]){$av=[string]$a.PSObject.Properties[$property].Value}
            if($null -ne $b.PSObject.Properties[$property]){$bv=[string]$b.PSObject.Properties[$property].Value}
            if($av -cne $bv){return $false}
        }
        $aValidation=ConvertTo-Json -InputObject $a.OutputValidation -Depth 30 -Compress
        $bValidation=ConvertTo-Json -InputObject $b.OutputValidation -Depth 30 -Compress
        if($aValidation -cne $bValidation){return $false}
    }
    return $true
}

$requiredScripts=@(
 'Launcher\Modules\PipelineRunner\run.ps1',
 'Launcher\Engine\PipelineEngine.ps1',
 'Launcher\Engine\Compute\ResourceSampling.ps1',
 'Launcher\Engine\Compute\ContextMemoryGate.ps1',
 'Launcher\Modules\KoboldCpp\run.ps1',
 'Launcher\Modules\RuntimeManager\run.ps1',
 'Launcher\Modules\ExecutionCampaignCenter\run.ps1',
 'Launcher\Modules\Qwen35Inference\RustingStrataLifecycle.ps1',
 'Launcher\Modules\Qwen35Inference\Qwen36SemanticCampaign.ps1',
 'Launcher\Modules\Qwen4PleInference\run.ps1',
 'Launcher\Modules\Qwen4PleInference\Qwen4PleLifecycle.ps1',
 'Launcher\Modules\Qwen4PleInference\Qwen4SemanticPilot.ps1',
 'Launcher\Engine\Diagnostics\Test-ExecutorCampaignV0510.ps1'
)
foreach($relative in $requiredScripts){
    $file=Join-Path $WorkspaceRoot $relative
    if(-not(Test-Path -LiteralPath $file -PathType Leaf)){Add-Check ('Required script '+$relative) $false 'File missing';continue}
    $tokens=$null;$errors=$null
    [void][System.Management.Automation.Language.Parser]::ParseFile($file,[ref]$tokens,[ref]$errors)
    Add-Check ('Windows PowerShell 5.1 syntax '+$relative) (@($errors).Count -eq 0) (@($errors|ForEach-Object{$_.Message}) -join '; ')
}

$campaignRoot='Config\Benchmarks\Campaigns\'
$first=Read-LocalAIJson ($campaignRoot+'InitialStandalone18_SourceRecovery_v0.1.json')
Add-Check 'Initial standalone first-wave 18 is separate and not fabricated' ([int]$first.DeclaredJobCount -eq 18 -and @($first.Jobs).Count -eq 0 -and [string]$first.Status -eq 'BlockedMissingAuthority') 'Expected 18 declared, zero invented jobs, explicit source-recovery blocker.'
$legacy=Read-LocalAIJson ($campaignRoot+'LegacyTargetedCore42_v0.5.1.json')
$laneCounts=Get-CountByLane $legacy.Jobs
$legacyCountsOk=(@($legacy.Jobs).Count -eq 42 -and $laneCounts['GEMMA-SYNTH-LADDER-12'] -eq 12 -and $laneCounts['GEMMA-SEMANTIC-CROSSVALIDATION-6'] -eq 6 -and $laneCounts['PHI-AUDIT-LADDER-9'] -eq 9 -and $laneCounts['PHI-SEMANTIC-CROSSVALIDATION-6'] -eq 6 -and $laneCounts['NEMO-CHRON-6'] -eq 6 -and $laneCounts['DEEPSEEK-TRACE-3'] -eq 3)
$laneSummary=@($laneCounts.GetEnumerator()|Sort-Object Name|ForEach-Object{('{0}={1}' -f $_.Name,$_.Value)}) -join ', '
Add-Check 'Legacy targeted core has exactly 42 jobs in the specified lanes' $legacyCountsOk ('Actual total={0}; {1}' -f @($legacy.Jobs).Count,$laneSummary)
$conditional=Read-LocalAIJson ($campaignRoot+'NemotronConditionalOneFactor6_v0.5.1.json')
$conditionalOk=(@($conditional.Jobs).Count -eq 6 -and [int]$legacy.JobCount -eq 42 -and @($legacy.Jobs|Where-Object{$_.LaneId -eq 'NEMO-N4-ONE-FACTOR-6'}).Count -eq 0)
Add-Check 'Nemotron conditional six are outside the 42-request core' $conditionalOk 'Conditional N4 one-factor jobs must remain in their own held manifest.'

$historic=Read-LocalAIJson 'Archive\BenchmarkCampaign_v0160\State\PipelineBenchmarkCampaign_v0160.json'
$historicCompleted=@($historic.Jobs|Where-Object{$_.Status -eq 'Completed'}).Count
$historicFailed=@($historic.Jobs|Where-Object{$_.Status -eq 'Failed'}).Count
Add-Check 'Historic v0.16.0 pipeline evidence stays 18 cells, 12 complete, 6 failed' (@($historic.Jobs).Count -eq 18 -and $historicCompleted -eq 12 -and $historicFailed -eq 6) ('Actual cells={0}; completed={1}; failed={2}' -f @($historic.Jobs).Count,$historicCompleted,$historicFailed)

$origK=Read-LocalAIJson 'Archive\BenchmarkCampaign_v0160\Pipelines\Pilot_Kestrel_GemmaControl_v0160.json'
$newK=Read-LocalAIJson 'Config\Pipelines\Pilot_Kestrel_GemmaControl_v0161.json'
$origPhi=Read-LocalAIJson 'Archive\BenchmarkCampaign_v0160\Pipelines\Pilot_Kestrel_PhiSpecialists_v0160.json'
$newPhi=Read-LocalAIJson 'Config\Pipelines\Pilot_Kestrel_PhiSpecialists_v0161.json'
Add-Check 'Kestrel Gemma v0.16.1 preserves original prompts, contracts and budgets' (Compare-KestrelStageContracts $origK $newK) 'Original stage ids, prompts, validators, MaxTokens and MinimumOutputTokens must be byte-equivalent as text.'
Add-Check 'Kestrel Phi v0.16.1 preserves original prompts, contracts and budgets' (Compare-KestrelStageContracts $origPhi $newPhi) 'Original stage ids, prompts, validators, MaxTokens and MinimumOutputTokens must be byte-equivalent as text.'
$contextPlansOk=$true
foreach($stage in @($newK.Stages)+@($newPhi.Stages)){
    if($null -eq $stage.ContextPlan -or [int]$stage.ContextPlan.ContextTokens -ne 6144 -or $stage.ContextPlan.RequiresTargetMeasuredApproval -ne $true){$contextPlansOk=$false}
}
Add-Check 'Kestrel 6144 contexts are candidate-only and fail closed' $contextPlansOk 'No stage may use 6144 until exact target approval exists.'
$repairs=@($newPhi.Stages|Where-Object{$null -ne $_.PSObject.Properties['ContractRepair']})
$repairOk=($repairs.Count -eq 1 -and [int]$repairs[0].ContractRepair.MaxAttempts -eq 1 -and $repairs[0].ContractRepair.RequireSameMaxTokens -eq $true -and $repairs[0].ContractRepair.FailurePolicy -eq 'Stop')
Add-Check 'Kestrel Phi repair is one attempt at unchanged output allowance' $repairOk 'Repair must stop if the original word/output contract still fails.'

$q36Pilot88=Read-LocalAIJson ($campaignRoot+'Qwen36_1.8.8_SemanticPilot7_v0.5.1.json')
$q36Pilot89=Read-LocalAIJson ($campaignRoot+'Qwen36_1.8.9_SemanticPilot7_v0.5.1.json')
$q36Long88=Read-LocalAIJson ($campaignRoot+'Qwen36_1.8.8_FullMatrix48_v0.5.1.json')
$q36Long89=Read-LocalAIJson ($campaignRoot+'Qwen36_1.8.9_FullMatrix48_v0.5.1.json')
Add-Check 'Qwen3.6 runtime versions have independent seven-request pilots' (@($q36Pilot88.Jobs).Count -eq 7 -and @($q36Pilot89.Jobs).Count -eq 7 -and [string]$q36Pilot88.Runtime.Version -eq '1.8.8' -and [string]$q36Pilot89.Runtime.Version -eq '1.8.9' -and [string]$q36Pilot88.Runtime.RuntimeSha256 -ne [string]$q36Pilot89.Runtime.RuntimeSha256) 'The two runtime lanes must not be pooled.'
Add-Check 'Qwen3.6 long matrices are 48 each and gated' (@($q36Long88.Jobs).Count -eq 48 -and @($q36Long89.Jobs).Count -eq 48 -and [string]$q36Long88.Status -match 'Gated' -and [string]$q36Long89.Status -match 'Gated') 'Both 48-generation lanes remain blocked pending review.'
$q36Expected=@(
 @{id='QWEN36-THINK-BASE';temperature=1.0;top_p=0.95;top_k=20;min_p=0.0;presence_penalty=1.5;repetition_penalty=1.0},
 @{id='Q36-SPEC-A-REASONING';temperature=0.70;top_p=0.95;top_k=40;min_p=0.02;presence_penalty=0.80;repetition_penalty=1.05},
 @{id='Q36-SPEC-B-WRITING';temperature=1.05;top_p=0.97;top_k=40;min_p=0.03;presence_penalty=0.20;repetition_penalty=1.05},
 @{id='Q36-SPEC-C-FOCUSED';temperature=0.45;top_p=0.90;top_k=30;min_p=0.0;presence_penalty=0.20;repetition_penalty=1.02}
)
$q36SamplerOk=$true
foreach($expected in $q36Expected){
    $selected=@($q36Pilot89.Jobs|Where-Object{$_.PresetId -eq $expected.id})
    if($selected.Count -ne 1){$q36SamplerOk=$false;continue}
    foreach($key in @('temperature','top_p','top_k','min_p','presence_penalty','repetition_penalty')){
        if([double]$selected[0].SamplerOverrides.$key -ne [double]$expected[$key]){$q36SamplerOk=$false}
    }
    if([string]$selected[0].Thinking -ne 'On'){$q36SamplerOk=$false}
}
Add-Check 'Qwen3.6 baseline and compound sampler values match capability v0.2' $q36SamplerOk 'All sampler fields must be exact and thinking remains enabled.'

$q4Runtime=Read-LocalAIJson ($campaignRoot+'Qwen4_RuntimeEntry_v0.5.1.json')
$q4Pilot=Read-LocalAIJson ($campaignRoot+'Qwen4_SemanticPilot7_v0.5.1.json')
$q4Long=Read-LocalAIJson ($campaignRoot+'Qwen4_FullMatrix48_v0.5.1.json')
Add-Check 'Qwen4 pilot7 and long48 are separate gated lanes' (@($q4Pilot.Jobs).Count -eq 7 -and @($q4Long.Jobs).Count -eq 48 -and [string]$q4Pilot.Status -match 'Held' -and [string]$q4Long.Status -match 'Gated') 'Qwen4 is independent from Qwen3.6.'
$q4ReasoningOk=$true
foreach($job in @($q4Pilot.Jobs)){if([string]$job.ReasoningEffort -ne 'high' -or [string]$job.Thinking -ne 'On'){$q4ReasoningOk=$false}}
Add-Check 'Qwen4 pilot retains high reasoning and thinking' $q4ReasoningOk 'All seven semantic requests must explicitly retain both.'
$registry=Read-LocalAIJson 'Config\InferenceRuntimes\Qwen35RuntimeRegistry.json'
$q4Model=@($registry.Models|Where-Object{$_.ModelId -eq 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS'})
$q4IdentityOk=($q4Model.Count -eq 1 -and [string]$q4Model[0].KnownFirstShardSha256 -eq 'f16bc2bd2fec98d1b9157920e7d02cd7aa7aa5f6d7fa950d97e5a02ca3ec1a8c' -and [string]$q4Model[0].KnownSecondShardSha256 -eq '7acac59cc1bc60d702b85cb99bee81f9912a011b91e6051f836af5d45f70ad49' -and [string]$q4Model[0].PleSha256 -eq '537fac733dd303202d4d13e517fd27eb0726b4e6452a45ae6540fa5db067ba0e')
Add-Check 'Qwen4 first GGUF shard, second shard and separate Q8_0 PLE hashes are explicit' $q4IdentityOk 'All three source identities must remain separate and exact.'

$q4Lifecycle=Read-LocalAIText 'Launcher\Modules\Qwen4PleInference\Qwen4PleLifecycle.ps1'
$q4Run=Read-LocalAIText 'Launcher\Modules\Qwen4PleInference\run.ps1'
$q4PilotScript=Read-LocalAIText 'Launcher\Modules\Qwen4PleInference\Qwen4SemanticPilot.ps1'
Add-Check 'Qwen4 PLE lifecycle uses disk rows, q8 KV, owner checks and unload-before-stop' ($q4Lifecycle.Contains('--ple-rows') -and $q4Lifecycle.Contains("'disk'") -and $q4Lifecycle.Contains("'q8'") -and $q4Lifecycle.Contains('Invoke-Qwen4Unload') -and $q4Lifecycle.Contains('Test-Qwen4OwnedProcess') -and $q4Lifecycle.Contains('Stop-Qwen4OwnedProcess'))
Add-Check 'Qwen4 technical load requires both split GGUF shards' ($q4Run.Contains('Qwen4 GGUF shard2 is missing') -and $q4Run.Contains('KnownSecondShardSha256'))
Add-Check 'Qwen4 technical and semantic paths do not write to E:\RAG' (-not ($q4Lifecycle -match '(?i)(Copy-Item|Move-Item|Rename-Item|Set-Content|Add-Content|Remove-Item).{0,160}E:\\RAG') -and -not ($q4PilotScript -match '(?i)(Copy-Item|Move-Item|Rename-Item|Set-Content|Add-Content|Remove-Item).{0,160}E:\\RAG'))
Add-Check 'Qwen4 semantic pilot requires Passed technical gate and exact prompt-token parity' ($q4PilotScript.Contains("Status) -ne 'Passed'") -and $q4PilotScript.Contains('usage.prompt_tokens') -and $q4PilotScript.Contains('FailedTemplateTokenParity') -and $q4PilotScript.Contains("reasoning_effort='high'") -and $q4PilotScript.Contains('enable_thinking=$true'))

$q36Script=Read-LocalAIText 'Launcher\Modules\Qwen35Inference\Qwen36SemanticCampaign.ps1'
Add-Check 'Qwen3.6 pilot probes exact chat-completions prompt tokens and preserves scene MaxTokens' ($q36Script.Contains('usage.prompt_tokens') -and $q36Script.Contains('max_tokens=1') -and $q36Script.Contains('max_tokens=[int]$Scene.MaxTokens') -and $q36Script.Contains('FailedTemplateTokenParity') -and $q36Script.Contains('enable_thinking=$true'))
Add-Check 'Qwen3.6 runner records actual sampler status without implying unsupported application' ($q36Script.Contains('actual-applied status unverified') -and $q36Script.Contains('Unqualified') -and $q36Script.Contains('PendingHumanReview'))

$resource=Read-LocalAIText 'Launcher\Engine\Compute\ResourceSampling.ps1'
Add-Check 'Resource sampler leaves unverified temperatures unavailable' ($resource.Contains("Status='NotMapped'") -and $resource.Contains('ValueCelsius=$null') -and $resource.Contains('DedicatedMemoryFreeBytes'))
$contextGate=Read-LocalAIText 'Launcher\Engine\Compute\ContextMemoryGate.ps1'
Add-Check 'Context override requires exact model/profile/host and memory reservations' ($contextGate.Contains('LaunchProfileSHA256') -and $contextGate.Contains('ModelSha256') -and $contextGate.Contains('ComputerName') -and $contextGate.Contains('MinimumGpuFreeBytes') -and $contextGate.Contains('MaximumCommitPercent'))
$pipeline=Read-LocalAIText 'Launcher\Modules\PipelineRunner\run.ps1'
Add-Check 'DeepSeek handoff uses only API reasoning_content and records its SHA' ($pipeline.Contains('ReasoningText') -and $pipeline.Contains('EffectiveHandoffOutputSha256') -and $pipeline.Contains('ReasoningSource'))
Add-Check 'Pipeline output repair is one same-budget attempt then stop' ($pipeline.Contains('ContractRepair') -and $pipeline.Contains('MaxAttempts') -and $pipeline.Contains('RequireFullOutputBudget') -and $pipeline.Contains('Output contract remained failed'))
$center=Read-LocalAIText 'Launcher\Modules\ExecutionCampaignCenter\run.ps1'
Add-Check 'Review Last Campaign writes human and machine report and can read archived state' ($center.Contains('Review_Last_Campaign.json') -and $center.Contains('Review_Last_Campaign.md') -and $center.Contains('HistoricalPipelineStatePath') -and $center.Contains('NextAvailableAction'))

$fixture=Join-Path ([System.IO.Path]::GetTempPath()) ('LocalAI-ContextGate-'+[Guid]::NewGuid().ToString('N'))
try{
    $modelDir=Join-Path $fixture 'Models\GGUF';$profileDir=Join-Path $fixture 'Config\ModelProfiles\KoboldCpp';$stateDir=Join-Path $fixture 'Launcher\State'
    foreach($d in @($modelDir,$profileDir,$stateDir)){New-Item -ItemType Directory -Path $d -Force|Out-Null}
    $modelPath=Join-Path $modelDir 'GateTest.gguf';[System.IO.File]::WriteAllBytes($modelPath,[byte[]](1,2,3,4))
    $relative='Models\GGUF\GateTest.gguf';$profilePath=Join-Path $profileDir 'GateTest.json'
    [pscustomobject]@{ModelFile=$relative;ContextSize=4096}|ConvertTo-Json|Set-Content -LiteralPath $profilePath -Encoding UTF8
    $modelHash=(Get-FileHash -LiteralPath $modelPath -Algorithm SHA256).Hash.ToLowerInvariant()
    $profileHash=(Get-FileHash -LiteralPath $profilePath -Algorithm SHA256).Hash.ToLowerInvariant()
    $approval=[pscustomobject]@{
        ApprovalId='fixture-pass';Status='Approved';ModelFile=$relative;ModelSha256=$modelHash;LaunchProfileSha256=$profileHash
        ContextTokens=6144;ComputerName=$env:COMPUTERNAME;MeasurementMethod='Target measured fixture'
        MinimumAvailableRamBytes=3GB;ObservedPeakWorkingSetBytes=2GB;MinimumGpuFreeBytes=2GB;MaximumCommitPercent=75
    }
    [pscustomobject]@{Approvals=@($approval)}|ConvertTo-Json -Depth 10|Set-Content -LiteralPath (Join-Path $stateDir 'ContextMemoryApprovals.json') -Encoding UTF8
    . (Join-Path $WorkspaceRoot 'Launcher\Engine\Compute\ContextMemoryGate.ps1')
    $accepted=Get-LocalAIContextMemoryApproval -WorkspaceRoot $fixture -ModelFile $relative -ContextTokens 6144
    Add-Check 'Context gate accepts exact model/profile/machine/context measured approval' ([bool]$accepted.Approved) ([string]$accepted.Reason)
    $denied=Get-LocalAIContextMemoryApproval -WorkspaceRoot $fixture -ModelFile $relative -ContextTokens 8192
    Add-Check 'Context gate rejects an unapproved context size' (-not [bool]$denied.Approved) ([string]$denied.Status)
    $approval.MinimumGpuFreeBytes=0
    [pscustomobject]@{Approvals=@($approval)}|ConvertTo-Json -Depth 10|Set-Content -LiteralPath (Join-Path $stateDir 'ContextMemoryApprovals.json') -Encoding UTF8
    $deniedGpu=Get-LocalAIContextMemoryApproval -WorkspaceRoot $fixture -ModelFile $relative -ContextTokens 6144
    Add-Check 'Context gate rejects inadequate GPU free-memory reserve' (-not [bool]$deniedGpu.Approved) ([string]$deniedGpu.Status)
}finally{
    if(Test-Path -LiteralPath $fixture -PathType Container){Remove-Item -LiteralPath $fixture -Recurse -Force}
}
$passed=@($checks|Where-Object{$_.Passed}).Count;$failed=$checks.Count-$passed
Write-Host ("Executor campaign v0.5.1 diagnostics: PASS={0}; FAIL={1}" -f $passed,$failed)
if($failed -gt 0){exit 1}
exit 0
