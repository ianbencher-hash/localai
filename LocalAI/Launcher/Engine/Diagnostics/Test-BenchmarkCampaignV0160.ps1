[CmdletBinding()]
param([string]$WorkspaceRoot = '')
$ErrorActionPreference='Stop'
if ([string]::IsNullOrWhiteSpace($WorkspaceRoot)) {
    $WorkspaceRoot=Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $PSScriptRoot))
}
$WorkspaceRoot=[System.IO.Path]::GetFullPath($WorkspaceRoot)
$pipelineRunner=Join-Path $WorkspaceRoot 'Launcher\Modules\PipelineRunner\run.ps1'
$standaloneRunner=Join-Path $WorkspaceRoot 'Launcher\Modules\StandaloneBenchmarks\run.ps1'
$thermalEngine=Join-Path $WorkspaceRoot 'Launcher\Engine\Compute\ThermalPacing.ps1'
$pipelineEngine=Join-Path $WorkspaceRoot 'Launcher\Engine\PipelineEngine.ps1'
$thermalTest=Join-Path $WorkspaceRoot 'Launcher\Engine\Diagnostics\Test-ThermalPacing.ps1'
$manifestTest=Join-Path $WorkspaceRoot 'Launcher\Engine\Diagnostics\Test-MatchedPipelinePilot.ps1'
$files=@($pipelineRunner,$standaloneRunner,$thermalEngine,$pipelineEngine,$thermalTest,$manifestTest)
foreach($path in $files){if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw "Required benchmark campaign file missing: $path"}}
$checks=New-Object System.Collections.ArrayList
function Add-Check([string]$Name,[bool]$Passed,[string]$Detail) {
    [void]$script:checks.Add([pscustomobject]@{Name=$Name;Passed=$Passed;Detail=$Detail})
    if(-not $Passed){Write-Host "[FAIL] $Name - $Detail" -ForegroundColor Red}
    else{Write-Host "[PASS] $Name" -ForegroundColor Green}
}
foreach($path in @($pipelineRunner,$standaloneRunner,$thermalEngine,$thermalTest,$manifestTest)){
    $tokens=$null;$parseErrors=$null
    [void][System.Management.Automation.Language.Parser]::ParseFile($path,[ref]$tokens,[ref]$parseErrors)
    Add-Check ("PowerShell 5.1 syntax: "+(Split-Path -Leaf $path)) (@($parseErrors).Count -eq 0) (@($parseErrors|ForEach-Object{$_.Message}) -join '; ')
}
$pipelineText=Get-Content -LiteralPath $pipelineRunner -Raw -Encoding UTF8
$standaloneText=Get-Content -LiteralPath $standaloneRunner -Raw -Encoding UTF8
$thermalText=Get-Content -LiteralPath $thermalEngine -Raw -Encoding UTF8
$pipelineEngineText=Get-Content -LiteralPath $pipelineEngine -Raw -Encoding UTF8
Add-Check 'Pipeline runner uses benchmark-only preset overlays' ($pipelineText.Contains('Get-LocalAIPipelineBenchmarkPreset') -and $pipelineText.Contains('BenchmarkPresetSetId')) 'Temporary sampler values must be applied at request time without modifying profile files.'
Add-Check 'Benchmark-only pipelines hidden from normal menu' ($pipelineText.Contains('BenchmarkOnly') -and $pipelineText.Contains('$normalDefinitionFiles')) 'Pilot definitions should only be accessible through explicit campaign ID.'
Add-Check 'Pipeline campaign is checkpointed and resumable' ($pipelineText.Contains('Invoke-PipelineBenchmarkCampaign') -and $pipelineText.Contains('Save-PipelineBenchmarkCampaignState')) 'Campaign runner and state writer must exist.'
Add-Check 'Matched campaign supports explicit independent replication' ($pipelineText.Contains("Type REPEAT") -and $pipelineText.Contains('BenchmarkReplicationIndex') -and $pipelineText.Contains('ReplicationIndex')) 'A completed first-pass matrix can be repeated without overwriting prior RunIds.'
Add-Check 'Pipeline campaign has a menu entry' ($pipelineText.Contains("12. Run/resume matched multi-scenario support-model pilot") -and $pipelineText.Contains("'12' { Invoke-PipelineBenchmarkCampaign }")) 'Pipeline menu option 12 is reserved for the pilot.'
Add-Check 'DeepSeek trace must be API reasoning_content' ($pipelineText.Contains('ReasoningSourceRequired') -and $pipelineText.Contains('required reasoning source')) 'The exact source field must be verified before handoff.'
Add-Check 'Standalone benchmark runner invokes adaptive pacing' ($standaloneText.Contains('Get-LocalAIThermalPacingDecision') -and $standaloneText.Contains('Wait-StandalonePostRunCooldown') -and $standaloneText.Contains("PostRunIdlePolicy='AdaptiveWorkload'")) 'Adaptive pacing decision and serialized queue wait must be connected.'
Add-Check 'Legacy queue idle values are preserved as minimums' ($standaloneText.Contains("'LegacyFixedMinimum'") -and $standaloneText.Contains('RequestedPostRunIdleSeconds')) 'Existing jobs are migrated without removing their configured idle interval.'
$legacyMinimumMatches=[regex]::Matches($standaloneText,'LegacyFixedMinimum''\)\s*\{\s*\$requestedMinimum\s*=\s*\[int\]\$Job\.RequestedPostRunIdleSeconds\s*\}')
Add-Check 'Legacy minimum is not compounded from prior adaptive intervals' ($legacyMinimumMatches.Count -eq 2) ('Expected two branches using the original RequestedPostRunIdleSeconds value; found '+$legacyMinimumMatches.Count+'.')
Add-Check 'Thermal policy does not claim temperature telemetry by default' ($thermalText.Contains("Unavailable_TimerFallback") -and $thermalText.Contains('TelemetryStatus = $TelemetryStatus')) 'Unknown sensor data remains explicitly unavailable.'
Add-Check 'Shared completion engine has opt-in strict output-budget gate' ($pipelineEngineText.Contains('[switch]$RequireFullOutputBudget') -and $pipelineEngineText.Contains('Strict benchmark budget rejected before dispatch') -and $pipelineEngineText.Contains("['GenerationDispatched']") -and $pipelineEngineText.Contains('$false')) 'Benchmark callers must refuse dispatch rather than silently shrink max_tokens.'
Add-Check 'Pipeline campaign opts into strict output-budget gate' ($pipelineText.Contains('-RequireFullOutputBudget:$NonInteractiveBenchmarkRun')) 'Only non-interactive campaign runs enable strict full-output fit.'
Add-Check 'Standalone benchmark path opts into strict output-budget gate' ($standaloneText.Contains('-RequireFullOutputBudget')) 'Standalone benchmark output budgets must remain unchanged.'
$passed=@($checks|Where-Object{$_.Passed}).Count
$failed=$checks.Count-$passed
Write-Host ("Campaign integration diagnostics: PASS={0}; FAIL={1}" -f $passed,$failed)
if($failed -gt 0){exit 1}
exit 0
