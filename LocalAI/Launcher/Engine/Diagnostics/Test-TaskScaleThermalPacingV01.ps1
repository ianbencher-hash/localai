[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$RepositoryRoot)

Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$script:Checks=New-Object System.Collections.ArrayList
$script:Events=New-Object System.Collections.ArrayList
$script:CheckpointSnapshots=New-Object System.Collections.ArrayList
$script:WaitCount=0

function Add-Check([string]$Name,[bool]$Passed,[string]$Detail='') {
    [void]$script:Checks.Add([pscustomobject]@{Name=$Name;Passed=$Passed;Detail=$Detail})
    if (-not $Passed) { Write-Host ('[FAIL] '+$Name+' - '+$Detail) -ForegroundColor Red }
    else { Write-Host ('[PASS] '+$Name) -ForegroundColor Green }
}

$root=[System.IO.Path]::GetFullPath($RepositoryRoot)
$workspace=Join-Path $root 'LocalAI'
$runner=Join-Path $workspace 'Launcher\Modules\TaskScaleDrift\run.ps1'
if (-not (Test-Path -LiteralPath $runner -PathType Leaf)) { throw ('TaskScale runner not found: '+$runner) }

# Dot-source in TestOnly mode. It loads source functions and configuration only;
# it does not discover, start, stop, or contact a model/runtime/API endpoint.
. $runner -WorkspaceRoot $workspace -ModuleRoot (Split-Path -Parent $runner) -TestOnly

function Save-TaskScaleCheckpoint {
    param($Record)
    [void]$script:Events.Add('Checkpoint')
    $status='NotAvailable'
    $workload=$null
    if ($Record.TaskScaleCases.Count -gt 0) {
        $last=$Record.TaskScaleCases[$Record.TaskScaleCases.Count-1]
        if ($null -ne $last.ThermalPacingWait) { $status=[string]$last.ThermalPacingWait.Status }
        if ($null -ne $last.ThermalPacingDecision) { $workload=[string]$last.ThermalPacingDecision.WorkloadClass }
    }
    [void]$script:CheckpointSnapshots.Add([pscustomobject]@{WaitStatus=$status;WorkloadClass=$workload;RunId=[string]$Record.RunId})
}
function Wait-LocalAIThermalPacing {
    param([Parameter(Mandatory=$true)]$Decision,[string]$Label='Test')
    $script:WaitCount++
    [void]$script:Events.Add('Wait')
    return [pscustomobject]@{RequestedSeconds=[int]$Decision.EffectiveIdleSeconds;ActualSeconds=[double]$Decision.EffectiveIdleSeconds;Status='Completed';StartedAt='2026-12-27T00:00:00Z';CompletedAt='2026-12-27T00:00:01Z';TestOnly=$true;Label=$Label}
}


$run=[ordered]@{
    RunId='THERMAL-TEST'
    ThermalConsecutiveHeavyRuns=0
    ThermalPacingHistory=(New-Object System.Collections.ArrayList)
    TaskScaleCases=(New-Object System.Collections.ArrayList)
}
$partial=[ordered]@{
    CaseId='partial-usage'
    DurationSeconds=5.0
    PromptTokens=250
    CompletionTokens=$null
    PromptTokenSource='KoboldCppTokenCountPreflight'
    CompletionTokenSource='Unavailable'
    CooldownReason='NotTriggered'
    CooldownRequestedSeconds=0
    CooldownActualSeconds=0
    CooldownStatus='NotTriggered'
    CooldownTelemetryStatus='Unavailable_TimerFallback'
}
[void]$run.TaskScaleCases.Add($partial)
$null=Invoke-TaskScalePostInferencePacing -Run $run -Entry $partial -Label 'partial usage'
Add-Check 'TaskScale uses shared conservative policy for partial usage' ($partial.ThermalPacingDecision.PolicyId -eq 'WorkloadAwareThermalPacing_v1' -and $partial.ThermalPacingDecision.TokenUsageStatus -eq 'Partial' -and $partial.ThermalPacingDecision.WorkloadClass -eq 'Moderate' -and $partial.ThermalPacingDecision.EffectiveIdleSeconds -eq 12) ($partial.ThermalPacingDecision | ConvertTo-Json -Compress)
Add-Check 'TaskScale records token source and leaves missing completion count null' ($partial.PromptTokenSource -eq 'KoboldCppTokenCountPreflight' -and $partial.CompletionTokenSource -eq 'Unavailable' -and $null -eq $partial.CompletionTokens -and $null -eq $partial.ThermalPacingDecision.CompletionTokens) 'Missing API usage must remain null in run and decision records.'
Add-Check 'TaskScale persists decision before pacing wait and completed wait after' ($script:CheckpointSnapshots.Count -eq 2 -and $script:CheckpointSnapshots[0].WaitStatus -eq 'Pending' -and $script:CheckpointSnapshots[1].WaitStatus -eq 'Completed' -and (@($script:Events) -join ',') -eq 'Checkpoint,Wait,Checkpoint') (@($script:Events) -join ',')

$heavyOne=[ordered]@{CaseId='heavy-1';DurationSeconds=90.0;PromptTokens=1000;CompletionTokens=2200;PromptTokenSource='KoboldCppTokenCountPreflight';CompletionTokenSource='ResponseUsage';CooldownReason='';CooldownRequestedSeconds=0;CooldownActualSeconds=0;CooldownStatus='';CooldownTelemetryStatus=''}
[void]$run.TaskScaleCases.Add($heavyOne)
$null=Invoke-TaskScalePostInferencePacing -Run $run -Entry $heavyOne -Label 'heavy one'
Add-Check 'TaskScale records measured heavy workload inputs' ($heavyOne.ThermalPacingDecision.TokenUsageStatus -eq 'Complete' -and $heavyOne.ThermalPacingDecision.WorkloadClass -eq 'Heavy' -and $heavyOne.ThermalPacingDecision.WeightedTokenWork -eq 2450) ($heavyOne.ThermalPacingDecision | ConvertTo-Json -Compress)
Add-Check 'TaskScale heavy-run counter increments after a heavy generation' ($run.ThermalConsecutiveHeavyRuns -eq 1 -and $heavyOne.ThermalPacingDecision.ConsecutiveHeavyRunsBeforeThisRun -eq 0) ([string]$run.ThermalConsecutiveHeavyRuns)

$heavyTwo=[ordered]@{CaseId='heavy-2';DurationSeconds=90.0;PromptTokens=1000;CompletionTokens=2200;PromptTokenSource='KoboldCppTokenCountPreflight';CompletionTokenSource='ResponseUsage';CooldownReason='';CooldownRequestedSeconds=0;CooldownActualSeconds=0;CooldownStatus='';CooldownTelemetryStatus=''}
[void]$run.TaskScaleCases.Add($heavyTwo)
$null=Invoke-TaskScalePostInferencePacing -Run $run -Entry $heavyTwo -Label 'heavy two'
Add-Check 'TaskScale escalates consecutive heavy workload pacing' ($heavyTwo.ThermalPacingDecision.ConsecutiveHeavyRunsBeforeThisRun -eq 1 -and $heavyTwo.ThermalPacingDecision.EffectiveIdleSeconds -eq 29 -and $run.ThermalConsecutiveHeavyRuns -eq 2) ($heavyTwo.ThermalPacingDecision | ConvertTo-Json -Compress)

$unknown=[ordered]@{CaseId='unknown-usage';DurationSeconds=8.0;PromptTokens=$null;CompletionTokens=$null;PromptTokenSource='Unavailable';CompletionTokenSource='Unavailable';CooldownReason='';CooldownRequestedSeconds=0;CooldownActualSeconds=0;CooldownStatus='';CooldownTelemetryStatus=''}
[void]$run.TaskScaleCases.Add($unknown)
$null=Invoke-TaskScalePostInferencePacing -Run $run -Entry $unknown -Label 'unknown usage'
Add-Check 'TaskScale unavailable usage is not converted to zero or classified light' ($unknown.ThermalPacingDecision.TokenUsageStatus -eq 'Unavailable' -and $null -eq $unknown.ThermalPacingDecision.WeightedTokenWork -and $unknown.ThermalPacingDecision.WorkloadClass -eq 'Moderate' -and $unknown.ThermalPacingDecision.EffectiveIdleSeconds -eq 12) ($unknown.ThermalPacingDecision | ConvertTo-Json -Compress)
Add-Check 'TaskScale resets consecutive-heavy streak after moderate work' ($run.ThermalConsecutiveHeavyRuns -eq 0) ([string]$run.ThermalConsecutiveHeavyRuns)
Add-Check 'TaskScale pacing records one decision and wait per completed inference' ($run.ThermalPacingHistory.Count -eq 4 -and $script:WaitCount -eq 4 -and @($run.ThermalPacingHistory | Where-Object {$_.Wait.Status -ne 'Completed'}).Count -eq 0) ([string]$run.ThermalPacingHistory.Count)

$taskText=Get-Content -LiteralPath $runner -Raw -Encoding UTF8
Add-Check 'TaskScale no longer calls legacy fixed cooldown gate' (-not $taskText.Contains('Get-LocalAIThermalCooldownDecision') -and -not $taskText.Contains('Wait-LocalAIThermalCooldown') -and -not $taskText.Contains('ThermalCooldownGate.ps1')) 'TaskScale must use ThermalPacing.ps1 only.'
$policy=Get-Content -LiteralPath (Join-Path $workspace 'Config\Benchmarks\TaskScaleDrift\ExecutionPolicy.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$policyProperties=@($policy.PSObject.Properties | ForEach-Object {[string]$_.Name})
$fixedCooldownFieldsAbsent=($policyProperties -notcontains 'CooldownAfterEveryInferenceSeconds' -and $policyProperties -notcontains 'LongGenerationThresholdSeconds' -and $policyProperties -notcontains 'AdditionalCooldownSecondsAfterLongGeneration')
Add-Check 'TaskScale policy remains serial and has no fixed cooldown defaults' ($policy.ExecutionMode -eq 'Serial' -and $policy.MaxConcurrentGenerations -eq 1 -and $fixedCooldownFieldsAbsent -and $policy.WorkloadPacingPolicyId -eq 'WorkloadAwareThermalPacing_v1') ($policy | ConvertTo-Json -Compress)

$passed=@($script:Checks | Where-Object {$_.Passed}).Count
$failed=$script:Checks.Count-$passed
Write-Host ('TaskScale thermal pacing diagnostics: PASS={0}; FAIL={1}' -f $passed,$failed)
if ($failed -gt 0) { exit 1 }
exit 0
