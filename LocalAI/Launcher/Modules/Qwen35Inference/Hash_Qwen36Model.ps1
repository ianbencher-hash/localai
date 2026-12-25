[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$Path,
    [Parameter(Mandatory=$true)][string]$ProgressPath,
    [Parameter(Mandatory=$true)][string]$ResultPath
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$lifecyclePath = Join-Path $PSScriptRoot 'RustingStrataLifecycle.ps1'
if (-not (Test-Path -LiteralPath $lifecyclePath -PathType Leaf)) {
    throw ('Required lifecycle functions are missing: '+$lifecyclePath)
}
. $lifecyclePath

$startedAt = (Get-Date).ToString('o')
$before = Get-Qwen36SystemSnapshot
$record = $null
try {
    $actual = Get-Qwen36Sha256 -Path $Path -ProgressActivity 'Qwen3.6 isolated model SHA-256' -ProgressPath $ProgressPath
    $after = Get-Qwen36SystemSnapshot
    $record = [pscustomobject]@{
        SchemaVersion=1
        Status='Completed'
        Phase='ModelSha256'
        ModelPath=$Path
        ActualSha256=[string]$actual
        StartedAt=$startedAt
        CompletedAt=(Get-Date).ToString('o')
        WorkerProcessId=$PID
        WorkerIs64Bit=[Environment]::Is64BitProcess
        SystemBefore=$before
        SystemAfter=$after
        HashMethod='Explicit asynchronous sequential SHA-256; fixed 1 MiB buffer'
        ResourceScope='This worker owns the model stream and hash object. Process exit releases its process-local memory and handles.'
    }
    Write-Qwen36Json -Record $record -Path $ResultPath
    exit 0
} catch {
    $failureMessage = $_.Exception.Message
    $failureType = $_.Exception.GetType().FullName
    $after = $null
    try { $after = Get-Qwen36SystemSnapshot } catch { }
    $record = [pscustomobject]@{
        SchemaVersion=1
        Status='Failed'
        Phase='ModelSha256'
        ModelPath=$Path
        FailureType=$failureType
        Failure=$failureMessage
        StartedAt=$startedAt
        FailedAt=(Get-Date).ToString('o')
        WorkerProcessId=$PID
        WorkerIs64Bit=[Environment]::Is64BitProcess
        SystemBefore=$before
        SystemAfterFailure=$after
        HashMethod='Explicit asynchronous sequential SHA-256; fixed 1 MiB buffer'
        ResourceScope='Only this short-lived worker is failed. No inference process or system-wide cache is terminated or purged.'
    }
    try { Write-Qwen36Json -Record $record -Path $ResultPath } catch { }
    [Console]::Error.WriteLine(('HASH_WORKER_FAILURE: {0}: {1}' -f $failureType,$failureMessage))
    exit 2
}
