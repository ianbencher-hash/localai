[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$WorkspaceRoot)

Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$WorkspaceRoot=[System.IO.Path]::GetFullPath($WorkspaceRoot)
$checks=New-Object System.Collections.ArrayList
function Add-Check([string]$Name,[bool]$Passed,[string]$Detail='') {
    [void]$script:checks.Add([pscustomobject]@{Name=$Name;Passed=$Passed;Detail=$Detail})
    if (-not $Passed) { Write-Host ('[FAIL] '+$Name+' - '+$Detail) -ForegroundColor Red }
    else { Write-Host ('[PASS] '+$Name) -ForegroundColor Green }
}
function Get-Commands([string]$Path) {
    $tokens=$null;$errors=$null
    $ast=[System.Management.Automation.Language.Parser]::ParseFile($Path,[ref]$tokens,[ref]$errors)
    if (@($errors).Count -gt 0) { throw ('Parser error in '+$Path+': '+(@($errors|ForEach-Object{$_.Message}) -join '; ')) }
    return @($ast.FindAll({param($node)$node -is [System.Management.Automation.Language.CommandAst]},$true) | ForEach-Object {$_.GetCommandName()})
}
$pipeline=Join-Path $WorkspaceRoot 'Launcher\Modules\PipelineRunner\run.ps1'
$standalone=Join-Path $WorkspaceRoot 'Launcher\Modules\StandaloneBenchmarks\run.ps1'
$queueUtility=Join-Path $WorkspaceRoot 'Launcher\Engine\Benchmarks\StandaloneBenchmarkUtilities.ps1'
$executionCampaign=Join-Path $WorkspaceRoot 'Launcher\Engine\Benchmarks\ExecutionCampaignEngine.ps1'
$thermal=Join-Path $WorkspaceRoot 'Launcher\Engine\Compute\ThermalPacing.ps1'
foreach ($path in @($pipeline,$standalone,$queueUtility,$executionCampaign,$thermal)) { if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw ('Required thermal caller file missing: '+$path) } }

$pipelineText=Get-Content -LiteralPath $pipeline -Raw -Encoding UTF8
$pipelineCommands=Get-Commands -Path $pipeline
Add-Check 'PipelineRunner sources shared workload pacing' ($pipelineText.Contains('Compute\ThermalPacing.ps1') -and $pipelineCommands -contains 'Get-LocalAIThermalPacingDecision' -and $pipelineCommands -contains 'Wait-LocalAIThermalPacing') 'Benchmark stages must invoke the shared decision and wait helpers.'
Add-Check 'PipelineRunner does not coerce missing token counts to zero' (-not $pipelineText.Contains('-PromptTokens ([int]$result.PromptTokens)') -and -not $pipelineText.Contains('-CompletionTokens ([int]$result.CompletionTokens)')) 'Nullable measurements must reach the shared policy unchanged.'
Add-Check 'Ordinary interactive PipelineRunner stages remain unpaced' ($pipelineText.Contains('Adaptive pacing is enabled for benchmark runs, not ordinary interactive pipelines.') -and $pipelineText.Contains('if ($NonInteractiveBenchmarkRun -or -not [string]::IsNullOrWhiteSpace($BenchmarkCampaignId))')) 'Shared pacing is reserved for benchmark-only execution paths.'

$standaloneText=Get-Content -LiteralPath $standalone -Raw -Encoding UTF8
$standaloneCommands=Get-Commands -Path $standalone
Add-Check 'Standalone Workbench invokes shared workload decision' ($standaloneCommands -contains 'Get-LocalAIThermalPacingDecision') 'Standalone runs must use ThermalPacing.ps1.'
Add-Check 'Standalone legacy queue intervals remain minimum floors' ($standaloneText.Contains("PostRunIdlePolicy -eq 'LegacyFixedMinimum'") -and $standaloneText.Contains('$Job.RequestedPostRunIdleSeconds') -and $standaloneText.Contains('RequestedIdleMinimumSeconds $requestedMinimum')) 'Existing configured intervals remain minimums rather than being overwritten by adaptive values.'
Add-Check 'Standalone new jobs preserve requested interval metadata' ($standaloneText.Contains("PostRunIdlePolicy='AdaptiveWorkload'") -and $standaloneText.Contains('RequestedPostRunIdleSeconds=$idleSeconds')) 'New queue entries must persist their explicit requested minimum.'
Add-Check 'Standalone saved pacing intervals remain resumable' ($standaloneText.Contains('PostRunIdleUntil') -and $standaloneText.Contains("PostRunIdleStatus -in @('CoolingDown','Pacing')") -and $standaloneText.Contains('Resume-StandalonePostRunCooldowns') -and $standaloneText.Contains('Wait-StandalonePostRunCooldown')) 'An interrupted pacing interval must resume from its persisted deadline.'
Add-Check 'Standalone completion tokens remain nullable in the run and stage records' (-not $standaloneText.Contains('$run.CompletionTokens = [int]$result.CompletionTokens') -and -not $standaloneText.Contains('CompletionTokens=[int]$result.CompletionTokens')) 'Null usage must not be converted to zero.'
Add-Check 'Standalone failure pacing does not invent token counts' (-not $standaloneText.Contains('-PromptTokens 0 -CompletionTokens 0') -and $standaloneText.Contains('-PromptTokens $run.PromptTokens -CompletionTokens $run.CompletionTokens')) 'Failed runs must pass only known token values.'

$utilityText=Get-Content -LiteralPath $queueUtility -Raw -Encoding UTF8
Add-Check 'Standalone queue creation keeps new jobs in adaptive policy' ($utilityText.Contains("PostRunIdlePolicy='AdaptiveWorkload'") -and $utilityText.Contains('RequestedPostRunIdleSeconds=$PostRunIdleSeconds')) 'Queue utility must persist the original requested interval.'

$executionCampaignText=Get-Content -LiteralPath $executionCampaign -Raw -Encoding UTF8
Add-Check 'ExecutionCampaign passes nullable token usage into the shared policy' (-not $executionCampaignText.Contains('-PromptTokens ([int]$result.PromptTokens)') -and -not $executionCampaignText.Contains('-CompletionTokens ([int]$result.CompletionTokens)') -and $executionCampaignText.Contains('-PromptTokens $result.PromptTokens -CompletionTokens $result.CompletionTokens')) 'Unknown API usage must not be coerced to measured zero.'
Add-Check 'ExecutionCampaign evidence records token sources and usage completeness' ($executionCampaignText.Contains('PromptTokenSource=[string]$result.PromptTokenSource') -and $executionCampaignText.Contains('CompletionTokenSource=[string]$result.CompletionTokenSource') -and $executionCampaignText.Contains('TokenUsageStatus=')) 'Persist measurement provenance alongside the pacing record.'
Add-Check 'ExecutionCampaign Qwen path leaves absent completion usage null' ($executionCampaignText.Contains('$pacingCompletionTokens=$null') -and $executionCampaignText.Contains('-CompletionTokens $pacingCompletionTokens') -and -not $executionCampaignText.Contains('else{0}) -ConsecutiveHeavyRuns')) 'Missing Qwen response usage must not become zero in the shared decision.'
Add-Check 'ExecutionCampaign Qwen pacing records actual versus preflight token sources' ($executionCampaignText.Contains('PacingPromptTokenSource=$pacingPromptTokenSource') -and $executionCampaignText.Contains('PacingCompletionTokenSource=$pacingCompletionTokenSource') -and $executionCampaignText.Contains('PacingTokenUsageStatus=$pacingTokenUsageStatus')) 'Pacing evidence must distinguish response usage from tokenizer preflight.'
$passed=@($checks | Where-Object {$_.Passed}).Count
$failed=$checks.Count-$passed
Write-Host ("Workload pacing caller contracts: PASS={0}; FAIL={1}" -f $passed,$failed)
if ($failed -gt 0) { exit 1 }
exit 0
