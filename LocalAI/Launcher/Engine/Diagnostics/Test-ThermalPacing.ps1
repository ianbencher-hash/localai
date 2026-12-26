[CmdletBinding()]
param([string]$WorkspaceRoot = (Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $PSScriptRoot))))
$ErrorActionPreference='Stop'
$thermalPath=Join-Path $WorkspaceRoot 'Launcher\Engine\Compute\ThermalPacing.ps1'
if (-not (Test-Path -LiteralPath $thermalPath -PathType Leaf)) { throw "Thermal pacing engine missing: $thermalPath" }
. $thermalPath
$checks=New-Object System.Collections.ArrayList
function Add-Check([string]$Name,[bool]$Passed,[string]$Detail) {
    [void]$script:checks.Add([pscustomobject]@{Name=$Name;Passed=$Passed;Detail=$Detail})
    if (-not $Passed) { Write-Host "[FAIL] $Name - $Detail" -ForegroundColor Red }
    else { Write-Host "[PASS] $Name" -ForegroundColor Green }
}
$light=Get-LocalAIThermalPacingDecision -GenerationSeconds 5 -PromptTokens 100 -CompletionTokens 80
$moderate=Get-LocalAIThermalPacingDecision -GenerationSeconds 30 -PromptTokens 500 -CompletionTokens 500
$heavy=Get-LocalAIThermalPacingDecision -GenerationSeconds 90 -PromptTokens 1000 -CompletionTokens 2200
$veryHeavy=Get-LocalAIThermalPacingDecision -GenerationSeconds 240 -PromptTokens 3000 -CompletionTokens 6000
Add-Check 'Light workload interval is 5 seconds' ($light.WorkloadClass -eq 'Light' -and $light.EffectiveIdleSeconds -eq 5) ($light | ConvertTo-Json -Compress)
Add-Check 'Moderate workload interval is 12 seconds' ($moderate.WorkloadClass -eq 'Moderate' -and $moderate.EffectiveIdleSeconds -eq 12) ($moderate | ConvertTo-Json -Compress)
Add-Check 'Heavy workload interval is 25 seconds' ($heavy.WorkloadClass -eq 'Heavy' -and $heavy.EffectiveIdleSeconds -eq 25) ($heavy | ConvertTo-Json -Compress)
Add-Check 'Very heavy workload interval is 38 seconds' ($veryHeavy.WorkloadClass -eq 'VeryHeavy' -and $veryHeavy.EffectiveIdleSeconds -eq 38) ($veryHeavy | ConvertTo-Json -Compress)
$streak=Get-LocalAIThermalPacingDecision -GenerationSeconds 90 -PromptTokens 1000 -CompletionTokens 2200 -ConsecutiveHeavyRuns 3
Add-Check 'Repeated heavy generations increase interval but remain bounded' ($streak.EffectiveIdleSeconds -eq 37 -and $streak.EffectiveIdleSeconds -le 50) ($streak | ConvertTo-Json -Compress)
$minimum=Get-LocalAIThermalPacingDecision -GenerationSeconds 5 -PromptTokens 100 -CompletionTokens 80 -RequestedIdleMinimumSeconds 20
Add-Check 'User-supplied interval is a floor, not an additive wait' ($minimum.EffectiveIdleSeconds -eq 20) ($minimum | ConvertTo-Json -Compress)
$missing=Get-LocalAIThermalPacingDecision -GenerationSeconds 5
$partial=Get-LocalAIThermalPacingDecision -GenerationSeconds 5 -PromptTokens 100
$partialHeavy=Get-LocalAIThermalPacingDecision -GenerationSeconds 5 -PromptTokens 20000
$durationHeavy=Get-LocalAIThermalPacingDecision -GenerationSeconds 75
$measuredZero=Get-LocalAIThermalPacingDecision -GenerationSeconds 5 -PromptTokens 0 -CompletionTokens 0
Add-Check 'Missing token usage is not misclassified as light work' ($missing.TokenUsageStatus -eq 'Unavailable' -and $missing.WorkloadClass -eq 'Moderate' -and $missing.EffectiveIdleSeconds -eq 12) ($missing | ConvertTo-Json -Compress)
Add-Check 'Unavailable token counts remain null, not zero' ($null -eq $missing.PromptTokens -and $null -eq $missing.CompletionTokens -and $null -eq $missing.WeightedTokenWork -and $missing.WorkloadIndexBasis -eq 'GenerationDurationOnly') ($missing | ConvertTo-Json -Compress)
Add-Check 'Partial token usage remains explicit and records its known lower bound' ($partial.TokenUsageStatus -eq 'Partial' -and $partial.WorkloadClass -eq 'Moderate' -and $null -eq $partial.WeightedTokenWork -and $partial.KnownWeightedTokenLowerBound -eq 25) ($partial | ConvertTo-Json -Compress)
Add-Check 'Known partial token work still raises the workload class' ($partialHeavy.TokenUsageStatus -eq 'Partial' -and $partialHeavy.WorkloadClass -eq 'Heavy' -and $partialHeavy.EffectiveIdleSeconds -eq 25 -and $partialHeavy.KnownWeightedTokenLowerBound -eq 5000) ($partialHeavy | ConvertTo-Json -Compress)
Add-Check 'Long duration without token counts receives conservative very-heavy pacing' ($durationHeavy.TokenUsageStatus -eq 'Unavailable' -and $durationHeavy.WorkloadClass -eq 'VeryHeavy' -and $durationHeavy.EffectiveIdleSeconds -eq 38) ($durationHeavy | ConvertTo-Json -Compress)
Add-Check 'Measured zero tokens remain distinguishable from unavailable usage' ($measuredZero.TokenUsageStatus -eq 'Complete' -and $measuredZero.WorkloadClass -eq 'Light' -and $measuredZero.WeightedTokenWork -eq 0) ($measuredZero | ConvertTo-Json -Compress)
$invalidTokenRejected=$false
try { [void](Get-LocalAIThermalPacingDecision -GenerationSeconds 10 -PromptTokens 'unknown' -CompletionTokens $null) } catch { $invalidTokenRejected=$true }
Add-Check 'Non-numeric token usage is rejected rather than coerced' $invalidTokenRejected 'Expected non-numeric token measurement to be rejected.'
Add-Check 'Fallback telemetry never invents temperatures' ($light.TelemetryStatus -eq 'Unavailable_TimerFallback' -and $null -eq $light.CpuTemperatureC -and $null -eq $light.GpuTemperatureC) ($light | ConvertTo-Json -Compress)
$rejected=$false
try { [void](Get-LocalAIThermalPacingDecision -GenerationSeconds 20 -TelemetryStatus 'Validated') } catch { $rejected=$true }
Add-Check 'Validated telemetry cannot be claimed without qualified readings' $rejected 'Expected the telemetry contract to reject a missing CPU/GPU temperature.'
$wait=Wait-LocalAIThermalPacing -Decision $light -Label 'Diagnostic test'
Add-Check 'Pacing wait executes its requested interval' ($wait.Status -eq 'Completed' -and $wait.ActualSeconds -ge 4.5 -and $wait.ActualSeconds -le 8) ($wait | ConvertTo-Json -Compress)
$passed=@($checks | Where-Object {$_.Passed}).Count
$failed=$checks.Count-$passed
Write-Host ("Thermal pacing diagnostics: PASS={0}; FAIL={1}" -f $passed,$failed)
if($failed -gt 0){exit 1}
exit 0
