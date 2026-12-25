[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$WorkspaceRoot)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$root=[System.IO.Path]::GetFullPath($WorkspaceRoot)
$script:Checks=New-Object System.Collections.ArrayList
function Add-Check {
    param([string]$Name,[bool]$Passed,[string]$Detail)
    [void]$script:Checks.Add([pscustomobject]@{Name=$Name;Passed=$Passed;Detail=$Detail})
    if($Passed){Write-Host ('[PASS] '+$Name) -ForegroundColor Green}
    else{Write-Host ('[FAIL] '+$Name+' - '+$Detail) -ForegroundColor Red}
}
function Get-LocalJson {
    param([string]$RelativePath)
    $path=Join-Path $root $RelativePath
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw ('Required campaign file missing: '+$RelativePath)}
    return (Get-Content -LiteralPath $path -Raw -Encoding UTF8|ConvertFrom-Json)
}
function Get-LocalText {
    param([string]$RelativePath)
    $path=Join-Path $root $RelativePath
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw ('Required campaign file missing: '+$RelativePath)}
    return (Get-Content -LiteralPath $path -Raw -Encoding UTF8)
}
$scriptPaths=@(
'Launcher\Engine\Benchmarks\ExecutionCampaignEngine.ps1',
'Launcher\Modules\ExecutionCampaign\run.ps1',
'Launcher\Modules\Qwen35Inference\Qwen4RustingStrataLifecycle.ps1',
'Launcher\Modules\Qwen35Inference\RustingStrataLifecycle.ps1',
'Launcher\Modules\Qwen35Inference\run.ps1',
'Launcher\Modules\RuntimeManager\run.ps1',
'Launcher\Modules\KoboldCpp\run.ps1',
'Launcher\Modules\PipelineRunner\run.ps1',
'Launcher\Engine\PipelineEngine.ps1',
'Launcher\Engine\Compute\ThermalPacing.ps1',
'Launcher\Engine\Compute\TemporaryProcessorCeiling.ps1'
)
$parseFailures=New-Object System.Collections.ArrayList
foreach($relative in $scriptPaths){
    $path=Join-Path $root $relative
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){[void]$parseFailures.Add('Missing: '+$relative);continue}
    $tokens=$null;$errors=$null
    [void][System.Management.Automation.Language.Parser]::ParseFile($path,[ref]$tokens,[ref]$errors)
    if(@($errors).Count -gt 0){[void]$parseFailures.Add(($relative+': '+(@($errors|ForEach-Object{$_.Message}) -join '; ')))}
}
Add-Check 'Execution campaign PowerShell 5.1 syntax' (@($parseFailures).Count -eq 0) (@($parseFailures) -join ' | ')
try{
    $campaign=Get-LocalJson 'Config\Benchmarks\ExecutionCampaign\ExecutionCampaign_v0.5.json'
    $registry=Get-LocalJson 'Config\Benchmarks\Standalone\Registry.json'
    $campaignModule=Get-LocalJson 'Launcher\Modules\ExecutionCampaign\module.json'
    $qwenModule=Get-LocalJson 'Launcher\Modules\Qwen35Inference\module.json'
    $pipeline=Get-LocalJson 'Config\Benchmarks\Pipelines\Matched_MultiModel_Support_Pilot_v0160.json'
    $sceneFailures=New-Object System.Collections.ArrayList
    foreach($scene in @($campaign.QwenScenes)){
        $sceneObj=Get-LocalJson ('Config\Benchmarks\Standalone\Scenes\'+$scene.BenchmarkId+'.json')
        if([string]$sceneObj.BenchmarkId -ne [string]$scene.BenchmarkId -or [int]$sceneObj.MaxTokens -ne [int]$scene.MaxTokens){[void]$sceneFailures.Add([string]$scene.BenchmarkId)}
    }
    $trace=Get-LocalJson 'Config\Benchmarks\ExecutionCampaign\Scenes\BM-TRACE-001.json'
    if([string]$trace.BenchmarkId -ne 'BM-TRACE-001' -or [int]$trace.MaxTokens -ne 2000){[void]$sceneFailures.Add('BM-TRACE-001')}
    Add-Check 'Four Qwen scenes and supplemental DeepSeek trace scene resolve exactly' (@($sceneFailures).Count -eq 0) (@($sceneFailures) -join ', ')
    Add-Check 'Campaign and module identities are versioned' ([int]$campaign.SchemaVersion -eq 1 -and [string]$campaign.CampaignId -eq 'LocalAI_Execution_Campaign_v0.5' -and [string]$campaignModule.Id -eq 'integrated-execution-campaign' -and [string]$campaignModule.Version -eq '0.5.0') 'Campaign/launcher module identity mismatch.'
    Add-Check 'Qwen pilot is 14 requests and full repeated matrices are 48 each' (@($campaign.QwenModels).Count -eq 2 -and @($campaign.QwenModels|Where-Object {@($_.CompoundPresets).Count -ne 3}).Count -eq 0 -and @($campaign.QwenScenes).Count -eq 4 -and ((@($campaign.QwenScenes).Count*(1+3)*3) -eq 48) -and ((@($campaign.QwenModels).Count*(4+3)) -eq 14)) 'Expected two 7-request pilots and two 48-request full matrices.'
    $legacy=0
    foreach($model in @($campaign.LegacyModels)){
        switch([string]$model.ModelId){
            'Gemma-4-26B-A4B'{$legacy+=((@($model.PrimaryConditions).Count*3)+3+3)}
            'Phi-4-mini-instruct'{$legacy+=((@($model.PrimaryConditions).Count*3)+3+3)}
            'Nemotron-3-Nano-4B'{$legacy+=(@($model.PrimaryConditions).Count*3)}
            'DeepSeek-R1-Distill-Llama-8B-Uncensored'{$legacy+=(@($model.PrimaryConditions).Count*3)}
        }
    }
    $conditional=@($campaign.LegacyModels|Where-Object {$_.ModelId -eq 'Nemotron-3-Nano-4B'}|Select-Object -First 1)
    $conditionalCount=0
    if($conditional.Count -eq 1){$conditionalCount=@($conditional[0].ConditionalFollowups).Count*3}
    Add-Check 'Legacy core and conditional lane totals are 42 plus 6' ($legacy -eq 42 -and $conditionalCount -eq 6 -and [int]$campaign.LegacyBatch.CoreCount -eq 42 -and [int]$campaign.LegacyBatch.ConditionalCount -eq 6) ('Calculated core='+$legacy+'; conditional='+$conditionalCount)
    Add-Check 'Official Nemotron N1 baseline matches its retained exact sampler record' (@($campaign.LegacyModels|Where-Object {$_.ModelId -eq 'Nemotron-3-Nano-4B' -and @($_.PrimaryConditions|Where-Object {$_.Id -eq 'NEMO-N1-BASE' -and $_.temperature -eq 1 -and $_.top_p -eq 1 -and $_.top_k -eq 20 -and $_.rep_pen -eq 1 -and $_.presence_penalty -eq 1.5}).Count -eq 1}).Count -eq 1) 'Official N1 sampler values differ from the retained source record.'
    Add-Check 'Original standalone-18 remains blocked without substitutes' ([string]$campaign.Standalone18Recovery.Status -eq 'BlockedMissingAuthority' -and [int]$campaign.Standalone18Recovery.DeclaredRequestCount -eq 18 -and [int]$campaign.Standalone18Recovery.RecoveredJobs -eq 0 -and $campaign.Standalone18Recovery.QueueRelease -eq $false -and @($campaign.Standalone18Recovery.ProhibitedSubstitutes).Count -ge 1) 'Do not reconstruct or substitute the original 18.'
    Add-Check 'Three component economy pilots are independently registered' (@($campaign.ComponentEconomy.Lanes|Where-Object {$_.ComponentId -eq 'BM-TRACK-001'}).Count -eq 1 -and @($campaign.ComponentEconomy.Lanes|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001'}).Count -eq 1 -and @($campaign.ComponentEconomy.Lanes|Where-Object {$_.ComponentId -eq 'BM-ROUTE-001' -and $_.ExecutionKind -eq 'DeterministicFixture' -and $_.GenerativeCalls -eq 0}).Count -eq 1) 'Missing TRACK, DISTILL or deterministic ROUTE lane.'
    $componentSceneFailures=@()
    foreach($sceneId in @('BM-TRACK-001','BM-DISTILL-001','BM-ROUTE-001')){
        $componentScenePath=Join-Path $WorkspaceRoot ('Config\Benchmarks\Standalone\Scenes\'+$sceneId+'.json')
        if(-not(Test-Path -LiteralPath $componentScenePath -PathType Leaf)){$componentSceneFailures+=@($sceneId);continue}
        $componentScene=Get-Content -LiteralPath $componentScenePath -Raw -Encoding UTF8|ConvertFrom-Json
        if([string]$componentScene.BenchmarkId -ne $sceneId){$componentSceneFailures+=@($sceneId)}
    }
    Add-Check 'Component pilot scenes preserve exact reviewed identities' (@($componentSceneFailures).Count -eq 0) (@($componentSceneFailures)-join ',')
    $engineComponentText=Get-LocalText 'Launcher\Engine\Benchmarks\ExecutionCampaignEngine.ps1'
    Add-Check 'Campaign engine supports deterministic routing and human-gated distiller selection' ($engineComponentText.Contains('Invoke-ECRouteFixturePhase') -and $engineComponentText.Contains('Release-ECComponentDistillCandidate') -and $engineComponentText.Contains("ExecutionKind='DeterministicFixture'") -and $engineComponentText.Contains('Get-ECConditionParameters')) 'Component lane execution helpers are absent.'
    Add-Check 'Component pilot holds do not hold unrelated campaign lanes' ([string]$campaign.ComponentEconomy.QueueIsolation -match 'do not hold unrelated') 'Component isolation policy must be explicit.'

    Add-Check 'DeepSeek trace lane requires API reasoning_content only' (@($campaign.LegacyModels|Where-Object {$_.ModelId -eq 'DeepSeek-R1-Distill-Llama-8B-Uncensored' -and $_.TraceOnly -eq $true -and $_.RequiredReasoningSource -eq 'API message reasoning_content field'}).Count -eq 1) 'DeepSeek source restriction is missing.'
    Add-Check 'Qwen4 remains explicitly unqualified until its technical gate passes' (@($campaign.QwenModels|Where-Object {$_.ModelId -like 'Swift-Qwen4*' -and $_.QualifiedStatus -eq 'UnqualifiedOnTarget'}).Count -eq 1) 'Qwen4 must not be pre-approved in the campaign manifest.'
    Add-Check 'Qwen model/runtime and external PLE fingerprints are pinned' (([string]$campaign.QwenModels[0].ModelSha256 -match '^[0-9a-f]{64}$') -and ([string]$campaign.QwenModels[0].RuntimeSha256 -match '^[0-9a-f]{64}$') -and ([string]$campaign.QwenModels[1].FirstShardSha256 -match '^[0-9a-f]{64}$') -and ([string]$campaign.QwenModels[1].PleSha256 -match '^[0-9a-f]{64}$') -and [string]$campaign.QwenModels[1].PlePath -eq 'E:\RAG\Qwen4-35B-A3B-ngram-Q8_0.gguf_file') 'One or more exact Qwen input/runtime/PLE fingerprints are missing.'
    Add-Check 'Single-generation and safe processor ceiling policy is explicit' ([int]$campaign.ExecutionPolicy.ConcurrentGenerations -eq 1 -and [int]$campaign.ExecutionPolicy.ProcessorMaximumPerformanceCeilingPercent -eq 80 -and $campaign.ExecutionPolicy.RestoreExactPriorProcessorCeiling -eq $true) 'Campaign must be serial and restore the prior exact AC/DC values.'
    Add-Check 'Matched pipeline campaign retains all three scenarios and 18 cells' (@($pipeline.Scenarios).Count -eq 3 -and @($pipeline.PresetSetIds).Count -eq 3 -and ((@($pipeline.Scenarios).Count*2*@($pipeline.PresetSetIds).Count) -eq 18) -and $pipeline.ExecutionPolicy.ConcurrentGenerations -eq 1) 'Expected 3 scenarios x control/candidate x 3 preset sets, serial execution.'
    Add-Check 'Existing user standalone role assignments are unchanged' (@($registry.Models|Where-Object {$_.ModelId -eq 'DeepSeek-R1-Distill-Llama-8B-Uncensored'}|Select-Object -ExpandProperty Assignments).Count -eq 4 -and @($registry.Benchmarks|Where-Object {$_.BenchmarkId -eq 'BM-TRACE-001'}).Count -eq 0) 'Supplemental trace scene must not rewrite the original DeepSeek workbench assignments.'
    $engineText=Get-LocalText 'Launcher\Engine\Benchmarks\ExecutionCampaignEngine.ps1'
    $qwen4Text=Get-LocalText 'Launcher\Modules\Qwen35Inference\Qwen4RustingStrataLifecycle.ps1'
    $qwen36Text=Get-LocalText 'Launcher\Modules\Qwen35Inference\RustingStrataLifecycle.ps1'
    $runtimeText=Get-LocalText 'Launcher\Modules\RuntimeManager\run.ps1'
    $koboldText=Get-LocalText 'Launcher\Modules\KoboldCpp\run.ps1'
    $pipelineRunnerText=Get-LocalText 'Launcher\Modules\PipelineRunner\run.ps1'
    Add-Check 'KoboldCpp context override is temporary and bounded by saved profile' ($runtimeText.Contains('ContextSizeOverride') -and $runtimeText.Contains('sameContext') -and $koboldText.Contains('ContextSizeOverride') -and $koboldText.Contains('ContextSize = [int]$contextSize')) 'Runtime context switching does not preserve exact applied context.'
    Add-Check 'Qwen3.6 start path pins the qualified 4096 context' ($qwen36Text.Contains('[int]$ContextTokens=4096') -and $qwen36Text.Contains(("'--ctx',[string]"+[char]36+"ContextTokens")) -and $qwen36Text.Contains('ContextTokens=[int]$ContextTokens')) 'Qwen3.6 context must be explicit in process args and state.'
    Add-Check 'Qwen4 owner-safe stop requires explicit unload acknowledgement' ($qwen4Text.Contains('/api/unload') -and $qwen4Text.Contains('$unload.success') -and $qwen4Text.Contains('$unload.unloaded') -and $qwen4Text.Contains('Test-Qwen4OwnedProcess') -and $qwen4Text.Contains('Stop-Process -Id')) 'Qwen4 must unload and revalidate exact process ownership before PID stop.'
    Add-Check 'Qwen4 technical gate is distinct from fingerprint-only preflight' ($qwen4Text.Contains('FingerprintPassed') -and $qwen4Text.Contains('PassedForSemanticPilot') -and $qwen4Text.Contains('AllowFingerprintGate') -and $qwen4Text.Contains('Invoke-Qwen4TechnicalSmoke')) 'Only a completed visible smoke/unload/stop qualifies Qwen4 for the semantic pilot.'
    Add-Check 'RustingStrata and KoboldCpp lanes cannot run concurrently' ($engineText.Contains('Assert-ECNoKoboldRuntime') -and $engineText.Contains('Assert-ECNoQwenRuntime') -and $engineText.Contains('function Get-ECListenerPid')) 'Cross-runtime listener/process exclusion is missing.'
    Add-Check 'Context fit uses tokenizer, fixed output caps and template reserves' ($engineText.Contains('/tokenize') -and $engineText.Contains('PromptTemplateReserveTokens') -and $engineText.Contains('ContextFitFailure') -and $engineText.Contains('max_tokens=[int]$scene.MaxTokens') -and $engineText.Contains('-RequireFullOutputBudget')) 'No exact tokenizer/context check or unchanged output contract.'
    Add-Check 'Pacing and processor ceiling are recorded and restored' ($engineText.Contains('Get-LocalAIThermalPacingDecision') -and $engineText.Contains('Wait-LocalAIThermalPacing') -and $engineText.Contains('Restore-LocalAITemporaryProcessorCeiling') -and $engineText.Contains('Unavailable_TimerFallback')) 'Transition pacing or reversible 80 percent ceiling is missing.'
    Add-Check 'Campaign state checkpoints and interrupted jobs are explicit' ($engineText.Contains('Save-ECCampaignState') -and $engineText.Contains("job.Status='Interrupted'") -and $engineText.Contains('Resume-ECInterruptedJobs') -and $engineText.Contains('AttemptHistory')) 'No crash recovery or attempt history.'
    Add-Check 'Pilot release and preset promotion require per-run human approval' ($engineText.Contains("ReviewStatus -ne 'APPROVE'") -and $engineText.Contains('Release-ECQwenFullQueue') -and $engineText.Contains('Release-ECWinnerCrossValidation') -and $engineText.Contains('Release-ECNemotronConditional')) 'Human review gate is missing.'
    Add-Check 'Pipeline runner can execute its matched campaign as a child module' ($pipelineRunnerText.Contains('[switch]$CampaignOnly') -and $pipelineRunnerText.Contains('Invoke-PipelineBenchmarkCampaign;return')) 'Campaign-only pipeline entry point is missing.'
    $requiredQwenPaths=@($qwenModule.RequiredPaths)
    Add-Check 'Qwen module declares the Qwen4 lifecycle dependency' ($requiredQwenPaths -contains 'Launcher\Modules\Qwen35Inference\Qwen4RustingStrataLifecycle.ps1') 'Qwen4 adapter would not be included by module preflight.'
    $missingCampaignPaths=@($campaignModule.RequiredPaths|Where-Object {-not(Test-Path -LiteralPath (Join-Path $root $_) -PathType Leaf) -and -not(Test-Path -LiteralPath (Join-Path $root $_) -PathType Container)})
    Add-Check 'Campaign module required paths resolve' (@($missingCampaignPaths).Count -eq 0) (@($missingCampaignPaths) -join ', ')
}catch{
    Add-Check 'Campaign manifest and static contracts load' $false $_.Exception.Message
}
$passed=@($script:Checks|Where-Object {$_.Passed}).Count
$failed=$script:Checks.Count-$passed
Write-Host ('Execution campaign v0.5 diagnostics: PASS={0}; FAIL={1}' -f $passed,$failed)
if($failed -gt 0){exit 1}
exit 0
