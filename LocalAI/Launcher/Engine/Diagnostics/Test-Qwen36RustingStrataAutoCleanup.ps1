[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$WorkspaceRoot
)

$ErrorActionPreference = 'Stop'
$script:AssertionCount = 0
$script:FixtureRoot = Join-Path $env:TEMP ('LocalAI-Qwen36-AutoCleanup-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $script:FixtureRoot -Force | Out-Null

function Assert-Qwen36Cleanup {
    param([bool]$Condition,[string]$Message)
    $script:AssertionCount++
    if (-not $Condition) { throw ('ASSERTION FAILED: ' + $Message) }
}

function Get-Qwen36FunctionAst {
    param($Ast,[string]$Name)
    $matches = @($Ast.FindAll({
        param($node)
        $node -is [System.Management.Automation.Language.FunctionDefinitionAst]
    }, $true) | Where-Object { $_.Name -ceq $Name })
    if ($matches.Count -ne 1) { throw ('Expected exactly one function named ' + $Name + '; found ' + $matches.Count) }
    return $matches[0]
}

try {
    $runnerPath = Join-Path $WorkspaceRoot 'Launcher\Modules\Qwen35Inference\run.ps1'
    $runnerTokens = $null
    $runnerErrors = $null
    $runnerAst = [System.Management.Automation.Language.Parser]::ParseFile($runnerPath,[ref]$runnerTokens,[ref]$runnerErrors)
    if (@($runnerErrors).Count -gt 0) { throw ('Runner parser errors: ' + (@($runnerErrors | ForEach-Object { $_.Message }) -join '; ')) }
    $wrapperAst = Get-Qwen36FunctionAst -Ast $runnerAst -Name 'Start-RustingStrata189Qwen36'
    . ([scriptblock]::Create($wrapperAst.Extent.Text))

    $script:WorkspaceRoot = [System.IO.Path]::GetFullPath($WorkspaceRoot)
    $script:release189GatePath = Join-Path $script:FixtureRoot 'synthetic-release-gate.json'
    $script:release189StatePath = Join-Path $script:FixtureRoot 'Qwen36RustingStrata189Server.json'
    $script:runRoot = Join-Path $script:FixtureRoot 'runs'
    $script:confirmReady = $true
    $script:startMode = 'success'
    $script:stopShouldFail = $false
    $script:startCallCount = 0
    $script:stopCallCount = 0
    $script:startArguments = $null
    $script:stopArguments = @()
    $script:acceptedSmokeRunId = '20261225_064253_897_debbbe0a'
    $script:acceptedSmokePath = Join-Path $script:FixtureRoot ($script:acceptedSmokeRunId + '.api-smoke.json')

    function Confirm-BenchmarkEnvironment {
        return [bool]$script:confirmReady
    }
    function Get-Qwen36AcceptedTechnicalSmokeRunId {
        return $script:acceptedSmokeRunId
    }
    function Resolve-Qwen36AcceptedSmokeRecordPath {
        param([string]$WorkspaceRoot,[string]$RunId)
        if ($RunId -cne $script:acceptedSmokeRunId) { throw 'Unexpected accepted-smoke RunId.' }
        return $script:acceptedSmokePath
    }
    function Start-Qwen36Server {
        param(
            [string]$GatePath,
            [string]$StatePath,
            [string]$RunRoot,
            [string]$QualifiedSmokeRecordPath,
            [switch]$WaiveHistoricalEnvironmentMatch
        )
        $script:startCallCount++
        $script:startArguments = @{
            GatePath=$GatePath
            StatePath=$StatePath
            RunRoot=$RunRoot
            QualifiedSmokeRecordPath=$QualifiedSmokeRecordPath
            WaiveHistoricalEnvironmentMatch=[bool]$WaiveHistoricalEnvironmentMatch
        }
        if ($script:startMode -eq 'pre-state-failure') {
            throw 'synthetic gate/startup failure before lifecycle state creation'
        }
        # This file is a synthetic lifecycle-state sentinel, not a real process.
        [System.IO.File]::WriteAllText($StatePath,'{"Synthetic":true}')
        if ($script:startMode -eq 'validation-failure') {
            throw 'synthetic accepted-smoke validation failure'
        }
        return [pscustomobject]@{Status='Running';Synthetic=$true}
    }
    function Stop-Qwen36Server {
        param([string]$StatePath)
        $script:stopCallCount++
        $script:stopArguments += $StatePath
        if ($script:stopShouldFail) { throw 'synthetic cleanup refusal' }
        if (Test-Path -LiteralPath $StatePath -PathType Leaf) {
            Remove-Item -LiteralPath $StatePath -Force
        }
    }

    # Successful accepted-smoke reuse must start once, then invoke the exact stop
    # adapter once with the 1.8.9 state path.
    Start-RustingStrata189Qwen36
    Assert-Qwen36Cleanup ($script:startCallCount -eq 1) 'successful path did not invoke Start-Qwen36Server exactly once'
    Assert-Qwen36Cleanup ($script:stopCallCount -eq 1) 'successful path did not invoke Stop-Qwen36Server exactly once'
    Assert-Qwen36Cleanup ($script:stopArguments.Count -eq 1 -and $script:stopArguments[0] -ceq $script:release189StatePath) 'successful path passed the wrong state path to Stop-Qwen36Server'
    Assert-Qwen36Cleanup ($script:startArguments.GatePath -ceq $script:release189GatePath) 'start adapter received the wrong 1.8.9 gate path'
    Assert-Qwen36Cleanup ($script:startArguments.StatePath -ceq $script:release189StatePath) 'start adapter received the wrong 1.8.9 state path'
    Assert-Qwen36Cleanup ($script:startArguments.RunRoot -ceq $script:runRoot) 'start adapter received the wrong run root'
    Assert-Qwen36Cleanup ($script:startArguments.QualifiedSmokeRecordPath -ceq $script:acceptedSmokePath) 'accepted smoke evidence was not reused'
    Assert-Qwen36Cleanup ($script:startArguments.WaiveHistoricalEnvironmentMatch) '1.8.9 accepted-smoke compatibility switch was not passed'
    Assert-Qwen36Cleanup (-not (Test-Path -LiteralPath $script:release189StatePath)) 'successful synthetic cleanup did not remove its test sentinel'

    # A validation failure after the adapter wrote lifecycle state must still invoke
    # cleanup, and the original validation failure must remain the surfaced failure.
    $script:startCallCount = 0
    $script:stopCallCount = 0
    $script:stopArguments = @()
    $script:startMode = 'validation-failure'
    $script:stopShouldFail = $false
    $primaryOnlyFailure = $null
    try { Start-RustingStrata189Qwen36 } catch { $primaryOnlyFailure = $_ }
    Assert-Qwen36Cleanup ($null -ne $primaryOnlyFailure) 'validation failure was not surfaced'
    Assert-Qwen36Cleanup ($primaryOnlyFailure.Exception.Message -like '*synthetic accepted-smoke validation failure*') 'original validation error was replaced or lost'
    Assert-Qwen36Cleanup ($script:startCallCount -eq 1 -and $script:stopCallCount -eq 1) 'validation failure did not attempt cleanup exactly once'
    Assert-Qwen36Cleanup (-not (Test-Path -LiteralPath $script:release189StatePath)) 'successful recovery cleanup left the synthetic state sentinel'

    # A duplicate-start rejection with an unchanged pre-existing state must not
    # stop a server that was already running before this start attempt.
    $script:startCallCount = 0
    $script:stopCallCount = 0
    $script:stopArguments = @()
    $script:startMode = 'pre-state-failure'
    $preExistingStateText = '{"PreExisting":true}'
    [System.IO.File]::WriteAllText($script:release189StatePath,$preExistingStateText)
    $preStateFailure = $null
    try { Start-RustingStrata189Qwen36 } catch { $preStateFailure = $_ }
    Assert-Qwen36Cleanup ($null -ne $preStateFailure -and $preStateFailure.Exception.Message -like '*synthetic gate/startup failure*') 'pre-state startup failure was not preserved'
    Assert-Qwen36Cleanup ($script:startCallCount -eq 1 -and $script:stopCallCount -eq 0) 'duplicate-start rejection incorrectly invoked cleanup for an unchanged pre-existing server'
    Assert-Qwen36Cleanup ((Test-Path -LiteralPath $script:release189StatePath) -and [System.IO.File]::ReadAllText($script:release189StatePath) -ceq $preExistingStateText) 'duplicate-start rejection modified or deleted the pre-existing lifecycle state'
    Remove-Item -LiteralPath $script:release189StatePath -Force

    # If cleanup itself fails, both failures must remain visible and the state must
    # remain available for manual recovery.
    $script:startCallCount = 0
    $script:stopCallCount = 0
    $script:stopArguments = @()
    $script:startMode = 'validation-failure'
    $script:stopShouldFail = $true
    $combinedFailure = $null
    try { Start-RustingStrata189Qwen36 } catch { $combinedFailure = $_.Exception }
    Assert-Qwen36Cleanup ($null -ne $combinedFailure) 'combined start/cleanup failure was not surfaced'
    Assert-Qwen36Cleanup ($combinedFailure -is [System.AggregateException]) 'combined failures were not represented by AggregateException'
    Assert-Qwen36Cleanup ($combinedFailure.InnerExceptions.Count -eq 2) 'combined failure did not retain both inner exceptions'
    $primaryInnerMessage = [string]$combinedFailure.InnerExceptions[0].Message
    $cleanupInnerMessage = [string]$combinedFailure.InnerExceptions[1].Message
    Write-Host ('Primary operation failure retained: ' + $primaryInnerMessage) -ForegroundColor Yellow
    Write-Host ('Automatic cleanup failure retained: ' + $cleanupInnerMessage) -ForegroundColor Yellow
    Assert-Qwen36Cleanup ($primaryInnerMessage -like '*synthetic accepted-smoke validation failure*') 'combined failure lost the original startup/validation exception'
    Assert-Qwen36Cleanup ($cleanupInnerMessage -like '*synthetic cleanup refusal*') 'combined failure lost the automatic-cleanup exception'
    Assert-Qwen36Cleanup ($script:startCallCount -eq 1 -and $script:stopCallCount -eq 1) 'combined failure did not attempt cleanup exactly once'
    Assert-Qwen36Cleanup ((Test-Path -LiteralPath $script:release189StatePath -PathType Leaf)) 'cleanup refusal deleted the synthetic state needed for recovery'
    Remove-Item -LiteralPath $script:release189StatePath -Force

    # Cancellation occurs before the launch transaction and must not start or stop.
    $script:startCallCount = 0
    $script:stopCallCount = 0
    $script:stopArguments = @()
    $script:startMode = 'success'
    $script:stopShouldFail = $false
    $script:confirmReady = $false
    Start-RustingStrata189Qwen36
    Assert-Qwen36Cleanup ($script:startCallCount -eq 0) 'pre-launch cancellation invoked Start-Qwen36Server'
    Assert-Qwen36Cleanup ($script:stopCallCount -eq 0) 'pre-launch cancellation invoked Stop-Qwen36Server'

    # Load the real stop adapter and its real PID/process-start identity guard. Only
    # OS/process and network probes are stubbed; the test uses no real process or HTTP.
    $script:confirmReady = $true
    $lifecyclePath = Join-Path $WorkspaceRoot 'Launcher\Modules\Qwen35Inference\RustingStrataLifecycle.ps1'
    $lifecycleTokens = $null
    $lifecycleErrors = $null
    $lifecycleAst = [System.Management.Automation.Language.Parser]::ParseFile($lifecyclePath,[ref]$lifecycleTokens,[ref]$lifecycleErrors)
    if (@($lifecycleErrors).Count -gt 0) { throw ('Lifecycle parser errors: ' + (@($lifecycleErrors | ForEach-Object { $_.Message }) -join '; ')) }
    foreach ($functionName in @('Write-Qwen36Json','Initialize-Qwen36ServerState','Set-Qwen36StopPhase','Get-Qwen36Ownership','Stop-Qwen36Server')) {
        $functionAst = Get-Qwen36FunctionAst -Ast $lifecycleAst -Name $functionName
        . ([scriptblock]::Create($functionAst.Extent.Text))
    }

    $script:syntheticExecutable = Join-Path $script:FixtureRoot 'synthetic-strata-server.exe'
    $script:syntheticModelPath = Join-Path $script:FixtureRoot 'synthetic-model.gguf'
    [System.IO.File]::WriteAllText($script:syntheticModelPath,'synthetic model placeholder')
    $script:syntheticExpectedStart = [DateTime]::UtcNow.AddMinutes(-5)
    $script:syntheticActualStart = $script:syntheticExpectedStart.AddSeconds(15)
    $script:cimProbeCalls = 0
    $script:processProbeCalls = 0
    $script:stopProcessCalls = 0
    $script:httpCalls = 0
    $script:startProcessCalls = 0

    function Get-CimInstance {
        [CmdletBinding()]
        param([Parameter(Position=0)][string]$ClassName,[string]$Filter)
        $script:cimProbeCalls++
        return [pscustomobject]@{
            ExecutablePath=$script:syntheticExecutable
            CommandLine=('"'+$script:syntheticExecutable+'" serve --model "'+$script:syntheticModelPath+'" --addr 127.0.0.1:8081')
        }
    }
    function Get-Process {
        [CmdletBinding()]
        param([int]$Id)
        $script:processProbeCalls++
        return [pscustomobject]@{StartTime=$script:syntheticActualStart}
    }
    function Stop-Process {
        [CmdletBinding()]
        param([int]$Id,[switch]$Force)
        $script:stopProcessCalls++
        throw 'Unexpected attempt to terminate a synthetic/foreign process.'
    }
    function Invoke-RestMethod {
        [CmdletBinding()]
        param([string]$Uri,[string]$Method,[string]$ContentType,[string]$Body,[int]$TimeoutSec)
        $script:httpCalls++
        throw 'Unexpected HTTP request in identity-mismatch regression.'
    }
    function Start-Process {
        [CmdletBinding()]
        param([string]$FilePath,[string]$ArgumentList,[string]$WorkingDirectory,[switch]$PassThru)
        $script:startProcessCalls++
        throw 'Unexpected process creation in synthetic regression.'
    }

    $identityStatePath = Join-Path $script:FixtureRoot 'foreign-reused-pid-state.json'
    $expectedStartText = $script:syntheticExpectedStart.ToString('o')
    $identityState = [pscustomobject]@{
        SchemaVersion=1
        RunId='synthetic-foreign-reused-pid'
        Status='Running'
        ModelId='Synthetic-Qwen36'
        ModelPath=$script:syntheticModelPath
        RuntimeId='RustingStrata-1.8.9-Vulkan'
        Executable=$script:syntheticExecutable
        ProcessId=24680
        ProcessStartTimeUtc=$expectedStartText
        ApiBaseUri='http://127.0.0.1:8081'
        SmokeStatus='Passed'
        SmokeRepetitions=3
        SmokeRecordPath='synthetic-accepted-smoke.json'
        ApiModelId='Synthetic-Qwen36'
        LastHealthStatus='ok'
        StoppedAt=''
        StopPhase='NotStarted'
        StopFailurePhase=''
        StopFailure=''
        UnloadStatus='NotAttempted'
        UnloadResponse=$null
        ProcessStopMethod=''
        StopUpdatedAt=''
        StopMessage=''
    }
    $identityState | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $identityStatePath -Encoding UTF8

    $identityFailure = $null
    try { Stop-Qwen36Server -StatePath $identityStatePath } catch { $identityFailure = $_.Exception }
    Assert-Qwen36Cleanup ($null -ne $identityFailure) 'real stop adapter did not refuse the mismatched process-start identity'
    Assert-Qwen36Cleanup ($identityFailure.Message -like '*Process start time mismatch*') 'real stop adapter did not report the process-start identity mismatch'
    Assert-Qwen36Cleanup ($script:cimProbeCalls -eq 1 -and $script:processProbeCalls -eq 1) 'identity guard did not inspect the synthetic PID and process start time'
    Assert-Qwen36Cleanup ($script:stopProcessCalls -eq 0) 'foreign/reused PID was terminated despite process-start mismatch'
    Assert-Qwen36Cleanup ($script:httpCalls -eq 0) 'identity mismatch unexpectedly reached the HTTP unload adapter'
    Assert-Qwen36Cleanup ($script:startProcessCalls -eq 0) 'synthetic regression created a runtime process'
    Assert-Qwen36Cleanup ((Test-Path -LiteralPath $identityStatePath -PathType Leaf)) 'identity mismatch deleted lifecycle state needed for recovery'
    $retainedState = Get-Content -LiteralPath $identityStatePath -Raw -Encoding UTF8 | ConvertFrom-Json
    Assert-Qwen36Cleanup ([string]$retainedState.StopPhase -ceq 'Failed') 'identity refusal was not persisted in lifecycle state'
    Assert-Qwen36Cleanup ([string]$retainedState.StopFailurePhase -ceq 'InitialOwnershipCheck') 'identity refusal was recorded at the wrong stop phase'
    Assert-Qwen36Cleanup ([string]$retainedState.StopFailure -like '*Process start time mismatch*') 'persisted lifecycle state omitted the identity refusal reason'

    Write-Host ('QWEN36 RUSTINGSTRATA AUTO-CLEANUP PASS COUNT: ' + $script:AssertionCount) -ForegroundColor Green
} finally {
    if (Test-Path -LiteralPath $script:FixtureRoot -PathType Container) {
        Remove-Item -LiteralPath $script:FixtureRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}
