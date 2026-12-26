# Shared LocalAI thermal cooldown gate. Windows PowerShell 5.1 compatible.
# Timer-only fallback is deliberately conservative. This does not read or alter
# fan controls, OMEN Gaming Hub, BIOS, GPU power limits or Windows power plans.
function Get-LocalAIThermalCooldownDecision {
    [CmdletBinding()]
    param(
        [double]$GenerationSeconds = 0,
        [bool]$ComputeHeavy = $false,
        [int]$RequestedIdleSeconds = 0,
        [int]$FallbackSeconds = 60,
        [int]$LongGenerationThresholdSeconds = 45
    )
    if ($GenerationSeconds -lt 0) { $GenerationSeconds = 0 }
    if ($RequestedIdleSeconds -lt 0 -or $RequestedIdleSeconds -gt 3600) { throw 'Requested idle seconds must be between 0 and 3600.' }
    if ($FallbackSeconds -lt 0 -or $FallbackSeconds -gt 3600) { throw 'Fallback cooldown must be between 0 and 3600 seconds.' }
    if ($LongGenerationThresholdSeconds -lt 1 -or $LongGenerationThresholdSeconds -gt 3600) { throw 'Long-generation threshold must be between 1 and 3600 seconds.' }
    $reasons = New-Object System.Collections.Generic.List[string]
    $policySeconds = 0
    if ($ComputeHeavy) { [void]$reasons.Add('ComputeHeavyStage'); $policySeconds = $FallbackSeconds }
    if ($GenerationSeconds -ge $LongGenerationThresholdSeconds) {
        [void]$reasons.Add('GenerationAtOrAboveThreshold')
        $policySeconds = [Math]::Max($policySeconds,$FallbackSeconds)
    }
    # Existing user-requested per-job idle time is a minimum, not an additional
    # timer. max() prevents the old 30s + 60s double-cooldown behaviour.
    $effective = [Math]::Max($policySeconds,$RequestedIdleSeconds)
    $reason = 'NoCooldownTrigger'
    if ($reasons.Count -gt 0) { $reason = $reasons -join '+' }
    if ($RequestedIdleSeconds -gt $policySeconds) {
        if ($reason -eq 'NoCooldownTrigger') { $reason = 'ConfiguredPostRunIdle' }
        else { $reason += '+ConfiguredPostRunIdleMinimum' }
    }
    return [pscustomobject]@{
        SchemaVersion = 1
        Triggered = ($effective -gt 0)
        Reason = $reason
        GenerationSeconds = [Math]::Round($GenerationSeconds,2)
        ComputeHeavy = $ComputeHeavy
        ThresholdSeconds = $LongGenerationThresholdSeconds
        PolicyFallbackSeconds = $FallbackSeconds
        RequestedIdleSeconds = $RequestedIdleSeconds
        EffectiveCooldownSeconds = [int]$effective
        TelemetryStatus = 'Unavailable_TimerFallback'
        TemperatureC = $null
        GpuUtilizationPercent = $null
        VramBytes = $null
        CpuUtilizationPercent = $null
    }
}
function Wait-LocalAIThermalCooldown {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)]$Decision,
        [string]$Label = 'LocalAI stage',
        [int]$TestOnlySeconds = -1
    )
    $seconds = [int]$Decision.EffectiveCooldownSeconds
    if ($TestOnlySeconds -ge 0) {
        if ($TestOnlySeconds -gt 30) { throw 'TestOnlySeconds is restricted to 0..30.' }
        $seconds = $TestOnlySeconds
    }
    if ($seconds -le 0) { return [pscustomobject]@{RequestedSeconds=0;ActualSeconds=0;Status='Skipped';StartedAt=$null;CompletedAt=$null} }
    $start = [DateTimeOffset]::Now
    Write-Host ('Thermal cooldown after {0}: {1}s; reason={2}; telemetry={3}. No inference is running.' -f $Label,$seconds,[string]$Decision.Reason,[string]$Decision.TelemetryStatus) -ForegroundColor DarkYellow
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    while ($watch.Elapsed.TotalSeconds -lt $seconds) {
        $remaining = [int][Math]::Ceiling($seconds - $watch.Elapsed.TotalSeconds)
        if ($remaining -le 5 -or ($remaining % 10) -eq 0) { Write-Host ('  Idle remaining: {0}s' -f $remaining) -ForegroundColor DarkGray }
        Start-Sleep -Seconds ([int][Math]::Min(5,$remaining))
    }
    $watch.Stop()
    return [pscustomobject]@{RequestedSeconds=$seconds;ActualSeconds=[Math]::Round($watch.Elapsed.TotalSeconds,2);Status='Completed';StartedAt=$start.ToString('o');CompletedAt=[DateTimeOffset]::Now.ToString('o')}
}
