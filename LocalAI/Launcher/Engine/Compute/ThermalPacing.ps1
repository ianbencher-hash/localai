# LocalAI workload-aware thermal pacing.
# Windows PowerShell 5.1 compatible.
#
# This helper schedules short transition intervals based on measured generation
# work. It does not claim to measure temperature. Sensor inputs are accepted only
# when a caller has separately qualified the source and passes TelemetryStatus=Validated.
# No fan, BIOS, OMEN Gaming Hub, driver or global power-plan controls are used.

function Get-LocalAIThermalPacingDecision {
    [CmdletBinding()]
    param(
        [double]$GenerationSeconds = 0,
        [object]$PromptTokens = $null,
        [object]$CompletionTokens = $null,
        [int]$ConsecutiveHeavyRuns = 0,
        [int]$RequestedIdleMinimumSeconds = 0,
        [ValidateSet('Unavailable_TimerFallback','Validated')][string]$TelemetryStatus = 'Unavailable_TimerFallback',
        [object]$CpuTemperatureC = $null,
        [object]$GpuTemperatureC = $null,
        [object]$FanRpm = $null
    )

    if ($GenerationSeconds -lt 0) { $GenerationSeconds = 0 }
    foreach ($tokenInput in @(@{Name='PromptTokens';Value=$PromptTokens},@{Name='CompletionTokens';Value=$CompletionTokens})) {
        if ($null -ne $tokenInput.Value) {
            if ($tokenInput.Value -is [bool]) { throw ($tokenInput.Name + ' must be a non-negative whole-number measurement or null.') }
            $typeCode = [System.Type]::GetTypeCode($tokenInput.Value.GetType())
            $numericCodes = @([System.TypeCode]::SByte,[System.TypeCode]::Byte,[System.TypeCode]::Int16,[System.TypeCode]::UInt16,[System.TypeCode]::Int32,[System.TypeCode]::UInt32,[System.TypeCode]::Int64,[System.TypeCode]::UInt64,[System.TypeCode]::Single,[System.TypeCode]::Double,[System.TypeCode]::Decimal)
            if ($numericCodes -notcontains $typeCode) { throw ($tokenInput.Name + ' must be a non-negative whole-number measurement or null.') }
            $numericValue = [double]$tokenInput.Value
            if ($numericValue -lt 0 -or [Math]::Floor($numericValue) -ne $numericValue -or $numericValue -gt [int]::MaxValue) {
                throw ($tokenInput.Name + ' must be a non-negative whole-number measurement within the supported range.')
            }
        }
    }
    if ($ConsecutiveHeavyRuns -lt 0) { $ConsecutiveHeavyRuns = 0 }
    if ($RequestedIdleMinimumSeconds -lt 0 -or $RequestedIdleMinimumSeconds -gt 3600) {
        throw 'Requested idle minimum must be between 0 and 3600 seconds.'
    }

    $promptKnown = ($null -ne $PromptTokens)
    $completionKnown = ($null -ne $CompletionTokens)
    if ($promptKnown -and $completionKnown) { $tokenUsageStatus = 'Complete' }
    elseif ($promptKnown -or $completionKnown) { $tokenUsageStatus = 'Partial' }
    else { $tokenUsageStatus = 'Unavailable' }

    # Approximate compute work: prefill tokens contribute less than generated
    # tokens, while actual generation wall time captures backend/offload costs.
    # These are workload proxies, not watts, joules or measured die temperature.
    if ($tokenUsageStatus -eq 'Complete') {
        $weightedTokens = [double]([int]$PromptTokens * 0.25 + [int]$CompletionTokens)
        $timeUnits = [double]($GenerationSeconds / 75.0)
        $tokenUnits = [double]($weightedTokens / 1800.0)
        $workIndex = [Math]::Max($timeUnits,$tokenUnits)
        $workloadIndexBasis = 'DurationAndTokenUsage'
        if ($GenerationSeconds -lt 15 -and $weightedTokens -lt 700) {
            $workloadClass = 'Light'; $baseSeconds = 5; $reason = 'Short generation and low weighted token work'
        } elseif ($GenerationSeconds -lt 60 -and $weightedTokens -lt 3000) {
            $workloadClass = 'Moderate'; $baseSeconds = 12; $reason = 'Moderate generation duration or token work'
        } elseif ($GenerationSeconds -lt 150 -and $weightedTokens -lt 8000) {
            $workloadClass = 'Heavy'; $baseSeconds = 25; $reason = 'Long generation or high token work'
        } else {
            $workloadClass = 'VeryHeavy'; $baseSeconds = 38; $reason = 'Very long generation or very high token work'
        }
        $workAssessment = 'MeasuredDurationAndTokenUsage'
    } else {
        # Missing token usage must never be silently converted to zero and then
        # called Light. Use the measured fields as a lower bound, without filling
        # the missing fields. Because an unknown field could raise total work,
        # sub-60s incomplete records cannot be classified Light; at 60s or more
        # they cannot prove the <8000-token condition required for Heavy.
        $knownWeightedLowerBound = 0.0
        if ($promptKnown) { $knownWeightedLowerBound += [double]$PromptTokens * 0.25 }
        if ($completionKnown) { $knownWeightedLowerBound += [double]$CompletionTokens }
        $timeUnits = [double]($GenerationSeconds / 75.0)
        $knownTokenUnits = [double]($knownWeightedLowerBound / 1800.0)
        $workIndex = [Math]::Max($timeUnits,$knownTokenUnits)
        $workloadIndexBasis = if ($tokenUsageStatus -eq 'Unavailable') { 'GenerationDurationOnly' } else { 'GenerationDurationAndKnownTokenLowerBound' }
        if ($GenerationSeconds -ge 60 -or $knownWeightedLowerBound -ge 8000) {
            $workloadClass = 'VeryHeavy'; $baseSeconds = 38
        } elseif ($knownWeightedLowerBound -ge 3000) {
            $workloadClass = 'Heavy'; $baseSeconds = 25
        } else {
            $workloadClass = 'Moderate'; $baseSeconds = 12
        }
        $reason = ('Token usage {0}; conservative classification using duration and any known token lower bound' -f $tokenUsageStatus)
        $workAssessment = if ($tokenUsageStatus -eq 'Unavailable') { 'DurationOnlyConservative' } else { 'DurationAndKnownTokenLowerBoundConservative' }
    }

    # A run of heavy jobs needs progressively longer transitions, but the timer
    # remains bounded. The intent is to soften abrupt consecutive load changes,
    # not to drive the laptop all the way back to idle temperature between calls.
    if ($workloadClass -in @('Heavy','VeryHeavy')) {
        $streakIncrement = [Math]::Min(3,$ConsecutiveHeavyRuns)
        $streakSeconds = $streakIncrement * 4
    } else {
        $streakSeconds = 0
    }
    $policySeconds = [int][Math]::Min(50,($baseSeconds + $streakSeconds))
    $effectiveSeconds = [int][Math]::Max($policySeconds,$RequestedIdleMinimumSeconds)

    $trustedTemperature = $false
    if ($TelemetryStatus -eq 'Validated') {
        $trustedTemperature = ($null -ne $CpuTemperatureC -or $null -ne $GpuTemperatureC)
        if (-not $trustedTemperature) {
            throw 'TelemetryStatus=Validated requires at least one qualified CPU/GPU temperature reading.'
        }
        $highObserved = (($null -ne $CpuTemperatureC -and [double]$CpuTemperatureC -ge 90) -or
                         ($null -ne $GpuTemperatureC -and [double]$GpuTemperatureC -ge 85))
        if ($highObserved) {
            $effectiveSeconds = [int][Math]::Min(60,[Math]::Max($effectiveSeconds,45))
            $reason += '; qualified high-temperature observation'
        }
    }

    return [pscustomobject]@{
        SchemaVersion = 1
        PolicyId = 'WorkloadAwareThermalPacing_v1'
        WorkloadClass = $workloadClass
        WorkloadAssessment = $workAssessment
        WorkloadIndexBasis = $workloadIndexBasis
        WorkloadIndex = [Math]::Round($workIndex,3)
        GenerationSeconds = [Math]::Round($GenerationSeconds,2)
        PromptTokens = if ($promptKnown) { [int]$PromptTokens } else { $null }
        CompletionTokens = if ($completionKnown) { [int]$CompletionTokens } else { $null }
        TokenUsageStatus = $tokenUsageStatus
        WeightedTokenWork = if ($tokenUsageStatus -eq 'Complete') { [Math]::Round($weightedTokens,1) } else { $null }
        KnownWeightedTokenLowerBound = if ($tokenUsageStatus -eq 'Complete') { [Math]::Round($weightedTokens,1) } elseif ($tokenUsageStatus -eq 'Partial') { [Math]::Round($knownWeightedLowerBound,1) } else { $null }
        ConsecutiveHeavyRunsBeforeThisRun = $ConsecutiveHeavyRuns
        BaseIntervalSeconds = $baseSeconds
        ConsecutiveHeavyAdditionSeconds = $streakSeconds
        RequestedIdleMinimumSeconds = $RequestedIdleMinimumSeconds
        EffectiveIdleSeconds = $effectiveSeconds
        TelemetryStatus = $TelemetryStatus
        TrustedTemperatureObserved = $trustedTemperature
        CpuTemperatureC = if ($trustedTemperature) { $CpuTemperatureC } else { $null }
        GpuTemperatureC = if ($trustedTemperature) { $GpuTemperatureC } else { $null }
        FanRpm = if ($trustedTemperature) { $FanRpm } else { $null }
        Reason = $reason
        Intent = 'Bounded load-transition pacing; not a target-temperature cooldown.'
    }
}
function Wait-LocalAIThermalPacing {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)]$Decision,
        [string]$Label = 'LocalAI generation'
    )
    $seconds = [int]$Decision.EffectiveIdleSeconds
    if ($seconds -le 0) {
        return [pscustomobject]@{RequestedSeconds=0;ActualSeconds=0;Status='Skipped';StartedAt=$null;CompletedAt=$null}
    }

    $start = [DateTimeOffset]::Now
    Write-Host ('Thermal pacing after {0}: {1}s | workload={2} | telemetry={3}. This is a bounded transition, not a deep cool-down.' -f $Label,$seconds,$Decision.WorkloadClass,$Decision.TelemetryStatus) -ForegroundColor DarkYellow
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    while ($watch.Elapsed.TotalSeconds -lt $seconds) {
        $remaining = [int][Math]::Ceiling($seconds - $watch.Elapsed.TotalSeconds)
        if ($remaining -le 5 -or ($remaining % 10) -eq 0) {
            Write-Host ('  Transition interval remaining: {0}s' -f $remaining) -ForegroundColor DarkGray
        }
        Start-Sleep -Seconds ([int][Math]::Min(5,$remaining))
    }
    $watch.Stop()
    return [pscustomobject]@{
        RequestedSeconds = $seconds
        ActualSeconds = [Math]::Round($watch.Elapsed.TotalSeconds,2)
        Status = 'Completed'
        StartedAt = $start.ToString('o')
        CompletedAt = [DateTimeOffset]::Now.ToString('o')
    }
}
