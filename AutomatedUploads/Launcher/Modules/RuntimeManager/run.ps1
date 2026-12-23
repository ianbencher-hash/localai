# LocalAI SingleModelLaunchQualification integration v0.1.0
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$WorkspaceRoot,
    [Parameter(Mandatory = $true)][string]$ModuleRoot,
    [switch]$LibraryMode
)

Set-StrictMode -Version 2.0
# Verified descendant recovery shutdown v0.5.3
$ErrorActionPreference = 'Stop'
$WorkspaceRoot = [System.IO.Path]::GetFullPath($WorkspaceRoot)

function Get-JsonConfig {
    param([string]$Path, [string]$Label)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw ("{0} not found: {1}" -f $Label, $Path) }
    try { return (Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json) }
    catch { throw ("{0} contains invalid JSON: {1}" -f $Label, $_.Exception.Message) }
}

function Get-OptionalValue {
    param($Object, [string]$Name, $Default)
    if ($null -ne $Object -and $Object.PSObject.Properties.Name -contains $Name) {
        $value = $Object.$Name
        if ($null -ne $value -and -not ($value -is [string] -and [string]::IsNullOrWhiteSpace($value))) { return $value }
    }
    return $Default
}

$launcherConfig = Get-JsonConfig -Path (Join-Path $WorkspaceRoot 'Config\Launcher.json') -Label 'Launcher configuration'
$runtimeConfigPath = Join-Path $WorkspaceRoot 'Config\RuntimeManager.json'
if (Test-Path -LiteralPath $runtimeConfigPath -PathType Leaf) {
    $runtimeConfig = Get-JsonConfig -Path $runtimeConfigPath -Label 'Runtime manager configuration'
} else {
    $runtimeConfig = [pscustomobject]@{ ShutdownTimeoutSeconds = 30; StartupTimeoutSeconds = 1200; PollIntervalSeconds = 3; RequireLauncherManagedProcess = $true }
}

$hostAddress = [string](Get-OptionalValue -Object $launcherConfig -Name 'KoboldCppHost' -Default '127.0.0.1')
$port = [int](Get-OptionalValue -Object $launcherConfig -Name 'KoboldCppPort' -Default 5001)
$startupTimeout = [int](Get-OptionalValue -Object $runtimeConfig -Name 'StartupTimeoutSeconds' -Default (Get-OptionalValue -Object $launcherConfig -Name 'KoboldCppStartupTimeoutSeconds' -Default 1200))
$shutdownTimeout = [int](Get-OptionalValue -Object $runtimeConfig -Name 'ShutdownTimeoutSeconds' -Default 30)
$pollInterval = [int](Get-OptionalValue -Object $runtimeConfig -Name 'PollIntervalSeconds' -Default 3)
$exeRelative = [string](Get-OptionalValue -Object $launcherConfig -Name 'KoboldCppExecutable' -Default 'Applications\KoboldCpp\koboldcpp-nocuda.exe')
$exePath = [System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot $exeRelative))
$stateRoot = Join-Path $WorkspaceRoot 'Launcher\State'
$stateFile = Join-Path $stateRoot ('koboldcpp-port-{0}.json' -f $port)
$koboldModule = Join-Path $WorkspaceRoot 'Launcher\Modules\KoboldCpp\run.ps1'
$logRoot = Join-Path $WorkspaceRoot 'Logs\RuntimeManager'
$logFile = Join-Path $logRoot 'runtime-manager.log'
$apiUri = 'http://{0}:{1}/v1/models' -f $hostAddress, $port

if ($hostAddress -notin @('127.0.0.1', 'localhost')) { throw 'Runtime Manager only permits loopback KoboldCpp hosts.' }
if ($port -lt 1024 -or $port -gt 65535) { throw 'KoboldCppPort must be between 1024 and 65535.' }
if ($startupTimeout -lt 30 -or $startupTimeout -gt 3600) { throw 'Startup timeout must be between 30 and 3600 seconds.' }
if ($shutdownTimeout -lt 5 -or $shutdownTimeout -gt 180) { throw 'Shutdown timeout must be between 5 and 180 seconds.' }
if ($pollInterval -lt 1 -or $pollInterval -gt 15) { throw 'Poll interval must be between 1 and 15 seconds.' }
foreach ($path in @($stateRoot, $logRoot)) {
    if (-not (Test-Path -LiteralPath $path -PathType Container)) { New-Item -ItemType Directory -Path $path -Force | Out-Null }
}

function Write-RuntimeLog {
    param([string]$Message)
    $line = '{0}  {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message
    try { Add-Content -LiteralPath $logFile -Value $line -Encoding UTF8 } catch { }
}

function Get-PortOwnerProcessId {
    param([int]$LocalPort)
    try {
        $connections = @(Get-NetTCPConnection -LocalPort $LocalPort -State Listen -ErrorAction SilentlyContinue)
        if ((@($connections)).Count -gt 0) { return [int]$connections[0].OwningProcess }
    } catch { }
    try {
        $lines = & netstat.exe -ano -p tcp 2>$null
        foreach ($line in $lines) {
            if ($line -match (':{0}\s+.*LISTENING\s+(\d+)\s*$' -f $LocalPort)) { return [int]$Matches[1] }
        }
    } catch { }
    return 0
}

function Get-ProcessDetails {
    param([int]$ProcessId)
    if ($ProcessId -le 0) { return $null }
    try {
        return (Get-CimInstance Win32_Process -Filter ('ProcessId = {0}' -f $ProcessId) -ErrorAction Stop | Select-Object -First 1 ProcessId, ParentProcessId, ExecutablePath, CommandLine, CreationDate)
    } catch { return $null }
}

function Get-ProcessCreationStamp {
    param($ProcessDetails)
    if ($null -eq $ProcessDetails -or $null -eq $ProcessDetails.CreationDate) { return '' }
    try {
        if ($ProcessDetails.CreationDate -is [datetime]) {
            $created = [datetime]$ProcessDetails.CreationDate
        } else {
            $created = [System.Management.ManagementDateTimeConverter]::ToDateTime([string]$ProcessDetails.CreationDate)
        }
        return $created.ToUniversalTime().Ticks.ToString([System.Globalization.CultureInfo]::InvariantCulture)
    } catch { return '' }
}

function Get-VerifiedProcessTreeSnapshot {
    param([Parameter(Mandatory=$true)][int]$RootProcessId)
    # Capture process identity before termination. This lets us safely recognize
    # a listener child that becomes orphaned when the KoboldCpp root exits.
    $all = @(Get-CimInstance -ClassName Win32_Process -ErrorAction Stop)
    $roots = @($all | Where-Object { [int]$_.ProcessId -eq $RootProcessId })
    if ($roots.Count -ne 1) { throw ('Could not uniquely identify verified KoboldCpp root PID {0} before shutdown.' -f $RootProcessId) }

    $childrenByParent = @{}
    foreach ($proc in $all) {
        $parentKey = [string]([int]$proc.ParentProcessId)
        if (-not $childrenByParent.ContainsKey($parentKey)) {
            $childrenByParent[$parentKey] = New-Object System.Collections.ArrayList
        }
        [void]$childrenByParent[$parentKey].Add($proc)
    }

    $queue = New-Object System.Collections.Queue
    $queue.Enqueue([pscustomobject]@{ Process=$roots[0]; Depth=0 })
    $seen = @{}
    $snapshot = New-Object System.Collections.ArrayList
    while ($queue.Count -gt 0) {
        $entry = $queue.Dequeue()
        $proc = $entry.Process
        $pidValue = [int]$proc.ProcessId
        $pidKey = [string]$pidValue
        if ($seen.ContainsKey($pidKey)) { continue }
        $seen[$pidKey] = $true
        $stamp = Get-ProcessCreationStamp -ProcessDetails $proc
        if ([string]::IsNullOrWhiteSpace($stamp) -or [string]::IsNullOrWhiteSpace([string]$proc.ExecutablePath) -or [string]::IsNullOrWhiteSpace([string]$proc.CommandLine)) {
            throw ('Cannot capture a complete process identity for PID {0}; safe descendant recovery is unavailable.' -f $pidValue)
        }
        [void]$snapshot.Add([pscustomobject]@{
            ProcessId=$pidValue
            ParentProcessId=[int]$proc.ParentProcessId
            ExecutablePath=[string]$proc.ExecutablePath
            CommandLine=[string]$proc.CommandLine
            CreationStamp=$stamp
            Depth=[int]$entry.Depth
        })
        if ($snapshot.Count -gt 128) { throw 'KoboldCpp process tree exceeds the safety limit of 128 tracked processes.' }
        if ($childrenByParent.ContainsKey($pidKey)) {
            foreach ($child in $childrenByParent[$pidKey]) {
                $queue.Enqueue([pscustomobject]@{ Process=$child; Depth=([int]$entry.Depth + 1) })
            }
        }
    }
    return $snapshot.ToArray()
}

function Test-ProcessSnapshotIdentity {
    param([Parameter(Mandatory=$true)]$SnapshotItem)
    $current = Get-ProcessDetails -ProcessId ([int]$SnapshotItem.ProcessId)
    if (-not $current) { return $false }
    $stamp = Get-ProcessCreationStamp -ProcessDetails $current
    if ([string]::IsNullOrWhiteSpace($stamp) -or $stamp -ne [string]$SnapshotItem.CreationStamp) { return $false }
    if (-not (Test-PathEquals -Actual ([string]$current.ExecutablePath) -Expected ([string]$SnapshotItem.ExecutablePath))) { return $false }
    if (-not [string]::Equals([string]$current.CommandLine, [string]$SnapshotItem.CommandLine, [System.StringComparison]::Ordinal)) { return $false }
    return $true
}

function Get-ProcessSnapshotItem {
    param([object[]]$Snapshot, [int]$ProcessId)
    foreach ($item in @($Snapshot)) {
        if ([int]$item.ProcessId -eq $ProcessId) { return $item }
    }
    return $null
}

function Stop-VerifiedSnapshotSurvivors {
    param([Parameter(Mandatory=$true)][object[]]$Snapshot)
    # taskkill /T should normally remove the whole tree. If Windows leaves an
    # already-verified descendant alive, terminate only the exact PID/process
    # identity captured before shutdown. PID reuse or identity changes are never
    # followed by a kill.
    $survivors = @($Snapshot | Sort-Object Depth -Descending)
    foreach ($item in $survivors) {
        if (-not (Test-ProcessSnapshotIdentity -SnapshotItem $item)) { continue }
        try {
            Write-RuntimeLog ('Verified process-tree survivor: PID={0}; parent={1}; depth={2}; exe={3}' -f $item.ProcessId,$item.ParentProcessId,$item.Depth,$item.ExecutablePath)
            Stop-Process -Id ([int]$item.ProcessId) -Force -ErrorAction Stop
        } catch {
            Write-RuntimeLog ('Could not stop verified survivor PID {0}: {1}' -f $item.ProcessId,$_.Exception.Message)
        }
    }
}

function Wait-ForProcessTreeAndPortRelease {
    param([Parameter(Mandatory=$true)][object[]]$Snapshot, [int]$TimeoutSeconds)
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    while ($watch.Elapsed.TotalSeconds -lt $TimeoutSeconds) {
        $trackedAlive = $false
        foreach ($item in @($Snapshot)) {
            if (Test-ProcessSnapshotIdentity -SnapshotItem $item) { $trackedAlive = $true; break }
        }
        $owner = Get-PortOwnerProcessId -LocalPort $port
        if (-not $trackedAlive -and $owner -eq 0) { return $true }
        Start-Sleep -Milliseconds 500
    }
    return $false
}

function Test-PathEquals {
    param([string]$Actual, [string]$Expected)
    if ([string]::IsNullOrWhiteSpace($Actual) -or [string]::IsNullOrWhiteSpace($Expected)) { return $false }
    try {
        return [string]::Equals([System.IO.Path]::GetFullPath($Actual), [System.IO.Path]::GetFullPath($Expected), [System.StringComparison]::OrdinalIgnoreCase)
    } catch { return $false }
}

function Test-ProcessDescendsFrom {
    param([int]$ProcessId, [int]$AncestorProcessId)
    $currentId = $ProcessId
    $seen = @{}
    for ($depth = 0; $depth -lt 12; $depth++) {
        if ($currentId -le 0 -or $seen.ContainsKey([string]$currentId)) { return $false }
        $seen[[string]$currentId] = $true
        $details = Get-ProcessDetails -ProcessId $currentId
        if (-not $details) { return $false }
        $parentId = [int]$details.ParentProcessId
        if ($parentId -eq $AncestorProcessId) { return $true }
        $currentId = $parentId
    }
    return $false
}

function Get-ApiModelInfo {
    try {
        $response = Invoke-RestMethod -Uri $apiUri -Method Get -TimeoutSec 5
        if ($null -eq $response.data -or @($response.data).Count -eq 0) { return $null }
        $ids = @($response.data | ForEach-Object { [string]$_.id } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
        if ((@($ids)).Count -eq 0) { return $null }
        return [pscustomobject]@{ Ready = $true; ModelIds = $ids }
    } catch { return $null }
}

function Get-CurrentRuntime {
    $ownerPid = Get-PortOwnerProcessId -LocalPort $port
    $api = Get-ApiModelInfo
    $state = $null
    $stateExists = Test-Path -LiteralPath $stateFile -PathType Leaf
    if ($stateExists) {
        try { $state = Get-Content -LiteralPath $stateFile -Raw -Encoding UTF8 | ConvertFrom-Json }
        catch { return [pscustomobject]@{ Exists = ($ownerPid -gt 0 -or $null -ne $api); ApiReady = ($null -ne $api); OwnerPid = $ownerPid; SafeToManage = $false; Reason = 'The launcher state file is invalid JSON.'; State = $null; ModelIds = $(if ($api) { $api.ModelIds } else { @() }) } }
    }

    $hasService = ($ownerPid -gt 0 -or $null -ne $api)
    if (-not $state) {
        return [pscustomobject]@{ Exists = $hasService; ApiReady = ($null -ne $api); OwnerPid = $ownerPid; SafeToManage = $false; Reason = 'No matching LocalAI launcher state record exists. This may be a manually started or externally managed server.'; State = $null; ModelIds = $(if ($api) { $api.ModelIds } else { @() }) }
    }

    $pidNumber = 0
    if ($state.PSObject.Properties.Name -contains 'ProcessId') { $pidNumber = [int]$state.ProcessId }
    $managed = ($state.PSObject.Properties.Name -contains 'ManagedByLauncher' -and [bool]$state.ManagedByLauncher)
    $details = Get-ProcessDetails -ProcessId $pidNumber
    $reason = ''
    $safe = $false
    if (-not $managed) { $reason = 'The state record does not identify this process as launcher-managed.' }
    elseif (-not $details) { $reason = 'The recorded process no longer exists.' }
    elseif (-not (Test-PathEquals -Actual ([string]$details.ExecutablePath) -Expected $exePath)) { $reason = 'The recorded PID executable does not match the configured KoboldCpp executable.' }
    elseif ([string]::IsNullOrWhiteSpace([string]$state.ModelFile)) { $reason = 'The state record does not contain the exact model file path.' }
    elseif ([System.IO.Path]::IsPathRooted([string]$state.ModelFile)) { $reason = 'The state record model path is not workspace-relative.' }
    else {
        $modelFull = [System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot ([string]$state.ModelFile)))
        $workspacePrefix = $WorkspaceRoot.TrimEnd('\') + '\'
        if (-not $modelFull.StartsWith($workspacePrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
            $reason = 'The recorded model path resolves outside the LocalAI workspace.'
        } else {
        $commandLine = [string]$details.CommandLine
        if ([string]::IsNullOrWhiteSpace($commandLine) -or $commandLine.IndexOf($modelFull, [System.StringComparison]::OrdinalIgnoreCase) -lt 0) {
            $reason = 'The process command line does not confirm the model path recorded by LocalAI.'
        } elseif ($ownerPid -gt 0 -and $ownerPid -ne $pidNumber -and -not (Test-ProcessDescendsFrom -ProcessId $ownerPid -AncestorProcessId $pidNumber)) {
            $reason = ('The configured port is owned by PID {0}, which is not the recorded model process or one of its child processes (PID {1}).' -f $ownerPid, $pidNumber)
        } else {
            $safe = $true
            if ($ownerPid -eq 0 -and $null -eq $api) { $reason = 'The launcher-managed process exists but its API is not listening yet.' }
            elseif ($ownerPid -gt 0 -and $ownerPid -ne $pidNumber) { $reason = 'The model process is verified and the port owner is a descendant in its process tree.' }
            else { $reason = 'Process path, command line, launcher state and port ownership checks passed.' }
        }
        }
    }

    return [pscustomobject]@{
        Exists = $hasService -or ($null -ne $details)
        ApiReady = ($null -ne $api)
        OwnerPid = $ownerPid
        SafeToManage = $safe
        Reason = $reason
        State = $state
        ProcessDetails = $details
        ModelIds = $(if ($api) { $api.ModelIds } else { @() })
    }
}

function Find-VerifiedRuntimeOnOtherPort {
    foreach ($candidateFile in @(Get-ChildItem -LiteralPath $stateRoot -Filter 'koboldcpp-port-*.json' -File -ErrorAction SilentlyContinue)) {
        if ([string]::Equals($candidateFile.FullName, $stateFile, [System.StringComparison]::OrdinalIgnoreCase)) { continue }
        try {
            $candidate = Get-Content -LiteralPath $candidateFile.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
            $candidatePort = [int]$candidate.Port
            $candidatePid = [int]$candidate.ProcessId
            if ($candidatePort -eq $port -or $candidatePid -le 0 -or -not [bool]$candidate.ManagedByLauncher) { continue }
            $details = Get-ProcessDetails -ProcessId $candidatePid
            if (-not $details -or -not (Test-PathEquals -Actual ([string]$details.ExecutablePath) -Expected $exePath)) { continue }
            $candidateModel = [System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot ([string]$candidate.ModelFile)))
            if ([string]::IsNullOrWhiteSpace([string]$details.CommandLine) -or $details.CommandLine.IndexOf($candidateModel, [System.StringComparison]::OrdinalIgnoreCase) -lt 0) { continue }
            return [pscustomobject]@{ Port = $candidatePort; ProcessId = $candidatePid; ModelFile = [string]$candidate.ModelFile }
        } catch { continue }
    }
    return $null
}

function Show-RuntimeStatus {
    $runtime = Get-CurrentRuntime
    Write-Host ''
    Write-Host 'KoboldCpp runtime status' -ForegroundColor Cyan
    Write-Host ('Endpoint: http://{0}:{1}' -f $hostAddress, $port)
    if (-not $runtime.Exists) {
        Write-Host 'Runtime: not running' -ForegroundColor DarkGray
    } else {
        if ($runtime.ApiReady) { Write-Host 'API: responding' -ForegroundColor Green }
        else { Write-Host 'API: not ready / not responding' -ForegroundColor Yellow }
        if ($runtime.State) {
            Write-Host ('Recorded model: {0}' -f [string]$runtime.State.ModelFile)
            Write-Host ('Recorded PID:   {0}' -f [string]$runtime.State.ProcessId)
        }
        if ((@($runtime.ModelIds)).Count -gt 0) { Write-Host ('API model ID:   {0}' -f ($runtime.ModelIds -join ', ')) }
        if ($runtime.OwnerPid -gt 0) { Write-Host ('Port owner PID: {0}' -f $runtime.OwnerPid) }
        if ($runtime.SafeToManage) { Write-Host 'Management:     verified launcher-managed process' -ForegroundColor Green }
        else { Write-Host 'Management:     NOT verified; stop/switch disabled' -ForegroundColor Red }
        Write-Host ('Verification:   {0}' -f $runtime.Reason) -ForegroundColor DarkGray
    }
    Write-Host ''
    [void](Read-Host 'Press Enter to return')
}

function Wait-ForPortRelease {
    param([int]$ProcessId, [int]$TimeoutSeconds)
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    while ($watch.Elapsed.TotalSeconds -lt $TimeoutSeconds) {
        $process = Get-Process -Id $ProcessId -ErrorAction SilentlyContinue
        $owner = Get-PortOwnerProcessId -LocalPort $port
        if (-not $process -and $owner -eq 0) { return $true }
        Start-Sleep -Seconds 1
    }
    return $false
}

function Stop-CurrentManagedRuntime {
    param([switch]$Quiet)
    $runtime = Get-CurrentRuntime
    if (-not $runtime.Exists) {
        if (-not $Quiet) { Write-Host 'No KoboldCpp runtime is currently detected.' -ForegroundColor DarkGray }
        return $true
    }
    if (-not $runtime.SafeToManage -or -not $runtime.State) {
        Write-Host 'Safety check failed. The Runtime Manager will not stop this process.' -ForegroundColor Red
        Write-Host $runtime.Reason -ForegroundColor DarkGray
        Write-RuntimeLog ('Refused stop: {0}' -f $runtime.Reason)
        return $false
    }

    $pidNumber = [int]$runtime.State.ProcessId
    $modelFile = [string]$runtime.State.ModelFile
    if (-not $Quiet) {
        Write-Host ('Current model: {0}' -f $modelFile) -ForegroundColor Yellow
        $answer = Read-Host ('Stop launcher-managed KoboldCpp process tree rooted at PID {0}? Open WebUI will remain running but temporarily lose its model backend. (Y/N)' -f $pidNumber)
        if ($answer -notmatch '^(?i)y$') { Write-Host 'Cancelled. The current model remains loaded.' -ForegroundColor DarkGray; return $false }
    }

    $recheck = Get-CurrentRuntime
    if (-not $recheck.SafeToManage -or -not $recheck.State -or
        [int]$recheck.State.ProcessId -ne $pidNumber -or
        -not [string]::Equals([string]$recheck.State.ModelFile, $modelFile, [System.StringComparison]::OrdinalIgnoreCase)) {
        Write-Host 'Ownership changed during shutdown preparation. No process was stopped.' -ForegroundColor Red
        Write-RuntimeLog ('Refused tree stop after revalidation mismatch. Original PID={0}; current reason={1}' -f $pidNumber, [string]$recheck.Reason)
        return $false
    }

    try { $treeSnapshot = @(Get-VerifiedProcessTreeSnapshot -RootProcessId $pidNumber) }
    catch {
        Write-Host ('Could not safely snapshot the KoboldCpp process tree. Nothing was stopped: {0}' -f $_.Exception.Message) -ForegroundColor Red
        Write-RuntimeLog ('Refused tree stop: process snapshot failed: {0}' -f $_.Exception.Message)
        return $false
    }
    $rootSnapshot = Get-ProcessSnapshotItem -Snapshot $treeSnapshot -ProcessId $pidNumber
    if (-not $rootSnapshot -or -not (Test-ProcessSnapshotIdentity -SnapshotItem $rootSnapshot)) {
        Write-Host 'The verified KoboldCpp root changed during process-tree capture. Nothing was stopped.' -ForegroundColor Red
        Write-RuntimeLog ('Refused tree stop: root identity did not match snapshot for PID {0}.' -f $pidNumber)
        return $false
    }

    $ownerBefore = Get-PortOwnerProcessId -LocalPort $port
    if ($ownerBefore -gt 0) {
        $ownerSnapshot = Get-ProcessSnapshotItem -Snapshot $treeSnapshot -ProcessId $ownerBefore
        if (-not $ownerSnapshot -or -not (Test-ProcessSnapshotIdentity -SnapshotItem $ownerSnapshot)) {
            Write-Host ('Port {0} is owned by PID {1}, which is not a verified member of the captured KoboldCpp process tree. No process was stopped.' -f $port, $ownerBefore) -ForegroundColor Red
            Write-RuntimeLog ('Refused tree stop: port owner PID {0} was not a verified process-tree member of root PID {1}.' -f $ownerBefore,$pidNumber)
            return $false
        }
    }

    Write-RuntimeLog ('Verified pre-shutdown process snapshot: root PID={0}; tracked process count={1}; port owner={2}; model={3}' -f $pidNumber,$treeSnapshot.Count,$ownerBefore,$modelFile)
    $taskkillPath = Join-Path $env:SystemRoot 'System32\taskkill.exe'
    if (-not (Test-Path -LiteralPath $taskkillPath -PathType Leaf)) {
        Write-Host 'Windows taskkill.exe was not found. No process was stopped.' -ForegroundColor Red
        Write-RuntimeLog 'Tree stop unavailable: taskkill.exe not found.'
        return $false
    }

    try {
        $killOutput = @(& $taskkillPath /PID ([string]$pidNumber) /T /F 2>&1)
        $killExitCode = $LASTEXITCODE
        foreach ($line in $killOutput) { if (-not [string]::IsNullOrWhiteSpace([string]$line)) { Write-RuntimeLog ('taskkill: {0}' -f [string]$line) } }
        Write-RuntimeLog ('Initial tree stop requested: root PID={0}; port owner before stop={1}; tracked processes={2}; taskkill exit={3}' -f $pidNumber,$ownerBefore,$treeSnapshot.Count,$killExitCode)
    } catch {
        Write-RuntimeLog ('taskkill invocation failed for verified PID {0}: {1}' -f $pidNumber,$_.Exception.Message)
    }

    # Allow normal process-tree termination to complete before using the
    # captured identities for any fallback action.
    Start-Sleep -Milliseconds 1200
    $remainingOwner = Get-PortOwnerProcessId -LocalPort $port
    $ownerItem = if ($remainingOwner -gt 0) { Get-ProcessSnapshotItem -Snapshot $treeSnapshot -ProcessId $remainingOwner } else { $null }
    if ($remainingOwner -gt 0 -and (-not $ownerItem -or -not (Test-ProcessSnapshotIdentity -SnapshotItem $ownerItem))) {
        $details = Get-ProcessDetails -ProcessId $remainingOwner
        Write-Host ('Port {0} is now owned by PID {1}, which does not match any verified pre-shutdown process identity. It will not be terminated.' -f $port,$remainingOwner) -ForegroundColor Red
        Write-Host ('Executable: {0}' -f [string]$(if ($details) { $details.ExecutablePath } else { '<unavailable>' })) -ForegroundColor DarkGray
        Write-RuntimeLog ('Refused fallback kill: port owner PID {0} does not match captured process tree. Executable={1}; commandLine={2}' -f $remainingOwner,[string]$(if ($details) { $details.ExecutablePath } else { '' }),[string]$(if ($details) { $details.CommandLine } else { '' }))
        return $false
    }

    # Recover any surviving captured descendants/root. Identity comparison
    # includes creation timestamp, executable path and full command line, so a
    # recycled PID is never treated as the original KoboldCpp child.
    Stop-VerifiedSnapshotSurvivors -Snapshot $treeSnapshot

    if (-not (Wait-ForProcessTreeAndPortRelease -Snapshot $treeSnapshot -TimeoutSeconds $shutdownTimeout)) {
        $remainingOwner = Get-PortOwnerProcessId -LocalPort $port
        $rootStillRunning = [bool](Test-ProcessSnapshotIdentity -SnapshotItem $rootSnapshot)
        $ownerDetails = if ($remainingOwner -gt 0) { Get-ProcessDetails -ProcessId $remainingOwner } else { $null }
        Write-Host 'The verified KoboldCpp process tree or listener did not fully release before the timeout. No replacement model will be started.' -ForegroundColor Red
        Write-Host ('Root PID {0} still running: {1}; port {2} owner: {3}' -f $pidNumber,$rootStillRunning,$port,$remainingOwner) -ForegroundColor DarkGray
        if ($ownerDetails) { Write-Host ('Port owner executable: {0}' -f [string]$ownerDetails.ExecutablePath) -ForegroundColor DarkGray }
        Write-Host 'The manager did not terminate any process whose identity was not captured and verified.' -ForegroundColor Yellow
        Write-RuntimeLog ('Verified tree shutdown timeout: root PID={0}; rootStillRunning={1}; port={2}; remainingOwner={3}; ownerCommandLine={4}' -f $pidNumber,$rootStillRunning,$port,$remainingOwner,[string]$(if ($ownerDetails) { $ownerDetails.CommandLine } else { '' }))
        return $false
    }

    if (Test-Path -LiteralPath $stateFile -PathType Leaf) { Remove-Item -LiteralPath $stateFile -Force }
    Write-Host 'KoboldCpp process tree stopped and port released.' -ForegroundColor Green
    Write-RuntimeLog ('Stopped verified process tree rooted at PID {0}; {1} captured processes exited; port {2} released; state record removed.' -f $pidNumber,$treeSnapshot.Count,$port)
    return $true
}

function Get-OrCreateKoboldLaunchProfile {
    param(
        [Parameter(Mandatory=$true)][string]$ModelFile,
        [Parameter(Mandatory=$true)][string]$FullModelPath
    )
    $profileRoot = Join-Path $WorkspaceRoot 'Config\ModelProfiles\KoboldCpp'
    if (-not (Test-Path -LiteralPath $profileRoot -PathType Container)) {
        New-Item -ItemType Directory -Path $profileRoot -Force | Out-Null
    }

    $normalizedTarget = $ModelFile.Replace('/','\').TrimStart('\')
    $exactMatches = New-Object System.Collections.ArrayList
    foreach ($candidateFile in @(Get-ChildItem -LiteralPath $profileRoot -Filter '*.json' -File | Sort-Object Name)) {
        try {
            $candidate = Get-Content -LiteralPath $candidateFile.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
        } catch {
            Write-RuntimeLog ('Skipped unreadable unrelated launch profile during exact-model lookup: {0}; {1}' -f $candidateFile.FullName,$_.Exception.Message)
            continue
        }
        if ($candidate.PSObject.Properties.Name -contains 'ModelFile') {
            $candidateModelFile = ([string]$candidate.ModelFile).Replace('/','\').TrimStart('\')
            if ([string]::Equals($candidateModelFile,$normalizedTarget,[System.StringComparison]::OrdinalIgnoreCase)) {
                [void]$exactMatches.Add($candidateFile.FullName)
            }
        }
    }
    if ($exactMatches.Count -gt 1) {
        throw ('More than one KoboldCpp launch profile points to the exact target model {0}. Remove the duplicate profiles before running a pipeline.' -f $ModelFile)
    }
    if ($exactMatches.Count -eq 1) { return [string]$exactMatches[0] }

    $stem = [System.IO.Path]::GetFileNameWithoutExtension($FullModelPath)
    $safe = $stem -replace '[^A-Za-z0-9_-]', '_'
    $canonicalPath = Join-Path $profileRoot ($safe + '.json')
    if (Test-Path -LiteralPath $canonicalPath -PathType Leaf) {
        throw ('The expected launch profile already exists but does not identify the exact requested model: {0}. It was not overwritten.' -f $canonicalPath)
    }

    # These are the same starter values used by KoboldCpp\run.ps1 New-DefaultProfile.
    # The profile is created only for an existing, uniquely resolved GGUF target.
    $defaultProfile = [ordered]@{
        ModelFile = $normalizedTarget
        VisionProjectorFile = ''
        Backend = 'Vulkan'
        ContextSize = 4096
        GpuLayers = -1
        Port = $port
        Host = $hostAddress
        LaunchBrowser = $true
        Threads = $null
        Notes = 'Starter profile automatically generated by Runtime Manager using the same defaults as the LocalAI KoboldCpp module. Not benchmarked for this model. Review ContextSize, Backend, GPU layers and projector settings before repeated use.'
    }
    $defaultProfile | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $canonicalPath -Encoding UTF8
    Write-RuntimeLog ('Created missing KoboldCpp starter launch profile for exact target model: {0}; path={1}' -f $normalizedTarget,$canonicalPath)
    Write-Host ('Created a default KoboldCpp launch profile for this model: {0}' -f $canonicalPath) -ForegroundColor Yellow
    Write-Host 'Defaults: Vulkan, 4096 context, AutoFit GPU layers (-1). Review this profile after the first successful load.' -ForegroundColor DarkGray
    return $canonicalPath
}

function Test-TargetModelFile {
    param([Parameter(Mandatory=$true)][string]$ModelFile,[string]$LaunchProfilePath='')
    if ([string]::IsNullOrWhiteSpace($ModelFile) -or [System.IO.Path]::IsPathRooted($ModelFile)) { throw 'A non-empty workspace-relative ModelFile is required.' }
    $modelRootRelative = [string](Get-OptionalValue -Object $launcherConfig -Name 'ModelRoot' -Default 'Models\GGUF')
    $modelRootPath = [System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot $modelRootRelative))
    $targetPath = [System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot $ModelFile))
    $rootPrefix = $modelRootPath.TrimEnd('\') + '\'
    if (-not $targetPath.StartsWith($rootPrefix, [System.StringComparison]::OrdinalIgnoreCase)) { throw 'Target model must be inside the configured GGUF model directory.' }
    if (-not (Test-Path -LiteralPath $targetPath -PathType Leaf)) { throw ('Target GGUF not found: {0}' -f $targetPath) }
    if ([string]::IsNullOrWhiteSpace($LaunchProfilePath)) {
        $launchProfilePath = Get-OrCreateKoboldLaunchProfile -ModelFile $ModelFile -FullModelPath $targetPath
    } else {
        if ([System.IO.Path]::IsPathRooted($LaunchProfilePath)) { $launchProfilePath = [System.IO.Path]::GetFullPath($LaunchProfilePath) }
        else { $launchProfilePath = [System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot $LaunchProfilePath)) }
        $profileRoot = [System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot 'Config\ModelProfiles\KoboldCpp')).TrimEnd('\') + '\'
        if (-not $launchProfilePath.StartsWith($profileRoot,[System.StringComparison]::OrdinalIgnoreCase)) { throw 'Selected launch profile must be inside Config\ModelProfiles\KoboldCpp.' }
        if (-not (Test-Path -LiteralPath $launchProfilePath -PathType Leaf)) { throw ('Selected launch profile not found: ' + $launchProfilePath) }
    }
    $launchProfile = Get-JsonConfig -Path $launchProfilePath -Label 'KoboldCpp model launch profile'
    if (-not [string]::Equals([string]$launchProfile.ModelFile, $ModelFile, [System.StringComparison]::OrdinalIgnoreCase)) { throw 'KoboldCpp launch profile ModelFile does not exactly match the requested pipeline model.' }
    if ([string]$launchProfile.Backend -notin @('Vulkan','CPU')) { throw 'Launch profile Backend must be Vulkan or CPU.' }
    if ([int]$launchProfile.ContextSize -lt 256 -or [int]$launchProfile.ContextSize -gt 524288) { throw 'Launch profile ContextSize is outside 256..524288.' }
    if ([int]$launchProfile.GpuLayers -lt -1 -or [int]$launchProfile.GpuLayers -gt 999) { throw 'Launch profile GpuLayers is outside -1..999.' }
    if ([int]$launchProfile.Port -ne $port) { throw ('Target model profile uses port {0}, but Runtime Manager is configured for port {1}. No process was changed.' -f [int]$launchProfile.Port, $port) }
    if ([string]$launchProfile.Host -notin @('127.0.0.1','localhost')) { throw 'Target model launch profile must use a loopback host.' }
    return [pscustomobject]@{ ModelFile=$ModelFile; FullPath=$targetPath; ProfilePath=$launchProfilePath; LaunchProfile=$launchProfile; LaunchProfileSHA256=(Get-FileHash -LiteralPath $launchProfilePath -Algorithm SHA256).Hash.ToLowerInvariant() }
}

function Start-OrSwitchModel {
    param([string]$TargetModelFile = '', [string]$LaunchProfilePath = '', [switch]$Quiet)
    $targetInfo = $null
    if (-not [string]::IsNullOrWhiteSpace($TargetModelFile)) { $targetInfo = Test-TargetModelFile -ModelFile $TargetModelFile -LaunchProfilePath $LaunchProfilePath }

    $runtime = Get-CurrentRuntime
    $stateLaunchPath = ''
    $stateLaunchHash = ''
    if ($runtime.State -and $runtime.State.PSObject.Properties.Name -contains 'LaunchProfilePath' -and $runtime.State.LaunchProfilePath) {
        if ([System.IO.Path]::IsPathRooted([string]$runtime.State.LaunchProfilePath)) { $stateLaunchPath=[System.IO.Path]::GetFullPath([string]$runtime.State.LaunchProfilePath) }
        else { $stateLaunchPath=[System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot ([string]$runtime.State.LaunchProfilePath))) }
    }
    if ($runtime.State -and $runtime.State.PSObject.Properties.Name -contains 'LaunchProfileSHA256') { $stateLaunchHash=[string]$runtime.State.LaunchProfileSHA256 }
    $sameTarget = ($targetInfo -and $runtime.State -and [string]::Equals([string]$runtime.State.ModelFile, $TargetModelFile, [System.StringComparison]::OrdinalIgnoreCase) -and [string]::Equals($stateLaunchPath,[string]$targetInfo.ProfilePath,[System.StringComparison]::OrdinalIgnoreCase) -and [string]::Equals($stateLaunchHash,[string]$targetInfo.LaunchProfileSHA256,[System.StringComparison]::OrdinalIgnoreCase))
    if ($sameTarget -and $runtime.ApiReady -and $runtime.SafeToManage) {
        Write-RuntimeLog ('Requested model already loaded and verified: {0}' -f $TargetModelFile)
        return $true
    }
    if ($runtime.Exists) {
        if (-not $runtime.SafeToManage) {
            Write-Host 'A server or process already exists, but its ownership could not be verified.' -ForegroundColor Red
            Write-Host $runtime.Reason -ForegroundColor DarkGray
            Write-Host 'Nothing was stopped. Close the unmanaged instance manually before a pipeline can switch models.' -ForegroundColor Yellow
            Write-RuntimeLog ('Refused pipeline/model switch: {0}' -f $runtime.Reason)
            return $false
        }
        if (-not $sameTarget) {
            if (-not (Stop-CurrentManagedRuntime -Quiet:$Quiet)) { return $false }
        }
    } elseif (Test-Path -LiteralPath $stateFile -PathType Leaf) {
        try {
            $stale = Get-Content -LiteralPath $stateFile -Raw -Encoding UTF8 | ConvertFrom-Json
            $stalePid = [int]$stale.ProcessId
            if ((-not (Get-Process -Id $stalePid -ErrorAction SilentlyContinue)) -and (Get-PortOwnerProcessId -LocalPort $port) -eq 0) {
                Remove-Item -LiteralPath $stateFile -Force
                Write-RuntimeLog ('Removed stale state record for PID {0}.' -f $stalePid)
            }
        } catch {
            Write-Host 'A stale or unreadable state file exists. It was not removed automatically.' -ForegroundColor Yellow
            Write-RuntimeLog 'Refused model launch because the state file is stale or unreadable.'
            return $false
        }
    }

    if (-not (Test-Path -LiteralPath $koboldModule -PathType Leaf)) { throw ('KoboldCpp module not found: {0}' -f $koboldModule) }
    $koboldScript = Get-Content -LiteralPath $koboldModule -Raw -Encoding UTF8
    if ($koboldScript -notmatch '\[switch\]\s*\$CoordinatorMode' -or $koboldScript -notmatch '\$TargetModelFile') {
        throw 'The installed KoboldCpp module lacks exact-target CoordinatorMode support. Apply the multi-model pipeline update first.'
    }
    if (-not (Test-Path -LiteralPath $exePath -PathType Leaf)) { throw ('KoboldCpp executable not found: {0}' -f $exePath) }

    if (-not ($sameTarget -and $runtime.Exists -and $runtime.SafeToManage)) {
        Write-Host ''
        if ($targetInfo) { Write-Host ('Loading exact pipeline model: {0}' -f $TargetModelFile) -ForegroundColor Cyan }
        else { Write-Host 'Opening the existing KoboldCpp model selector.' -ForegroundColor Cyan; Write-Host 'Select the GGUF to load.' -ForegroundColor DarkGray }
        Write-RuntimeLog ('Invoking KoboldCpp selector; target={0}' -f $TargetModelFile)
        if ($targetInfo) {
            $relativeLaunchProfilePath = $targetInfo.ProfilePath.Substring($WorkspaceRoot.TrimEnd('\').Length).TrimStart('\')
            & $koboldModule -WorkspaceRoot $WorkspaceRoot -ModuleRoot (Split-Path -Parent $koboldModule) -CoordinatorMode -TargetModelFile $TargetModelFile -TargetLaunchProfilePath $relativeLaunchProfilePath
        } else {
            & $koboldModule -WorkspaceRoot $WorkspaceRoot -ModuleRoot (Split-Path -Parent $koboldModule) -CoordinatorMode
        }
    }

    $deadline = [DateTime]::UtcNow.AddSeconds($startupTimeout)
    $lastNotice = -1
    while ([DateTime]::UtcNow -lt $deadline) {
        $current = Get-CurrentRuntime
        if ($current.ApiReady -and $current.SafeToManage -and $current.State) {
            if ($targetInfo -and -not [string]::Equals([string]$current.State.ModelFile, $TargetModelFile, [System.StringComparison]::OrdinalIgnoreCase)) {
                Write-RuntimeLog ('Target verification mismatch. Requested={0}; actual={1}' -f $TargetModelFile, [string]$current.State.ModelFile)
                Write-Host 'The model that became ready does not match the exact model requested by this pipeline. The pipeline will stop.' -ForegroundColor Red
                return $false
            }
            $verifiedStateLaunchPath = ''
            $verifiedStateLaunchHash = ''
            if ($current.State.PSObject.Properties.Name -contains 'LaunchProfilePath') { $verifiedStateLaunchPath=[string]$current.State.LaunchProfilePath }
            if ($current.State.PSObject.Properties.Name -contains 'LaunchProfileSHA256') { $verifiedStateLaunchHash=[string]$current.State.LaunchProfileSHA256 }
            if ($targetInfo -and (-not [string]::Equals($verifiedStateLaunchPath,($targetInfo.ProfilePath.Substring($WorkspaceRoot.TrimEnd('\').Length).TrimStart('\')),[System.StringComparison]::OrdinalIgnoreCase) -or -not [string]::Equals($verifiedStateLaunchHash,[string]$targetInfo.LaunchProfileSHA256,[System.StringComparison]::OrdinalIgnoreCase))) {
                Write-RuntimeLog 'Selected runtime launch profile identity/hash did not match the active process state.'
                Write-Host 'The runtime became ready, but its recorded launch profile does not match the requested profile. The model switch is not accepted.' -ForegroundColor Red
                return $false
            }
            Write-Host ''
            Write-Host 'Model loaded and verified.' -ForegroundColor Green
            Write-Host ('GGUF: {0}' -f [string]$current.State.ModelFile)
            Write-Host ('API model ID: {0}' -f ($current.ModelIds -join ', '))
            Write-Host ('PID: {0}; port: {1}' -f [string]$current.State.ProcessId, $port)
            Write-RuntimeLog ('Model ready: {0}; model ID={1}; PID={2}' -f [string]$current.State.ModelFile, ($current.ModelIds -join ','), [string]$current.State.ProcessId)
            if (-not $Quiet) { Write-Host 'Open WebUI can remain running. Refresh its browser tab if the new model does not immediately appear.' -ForegroundColor DarkGray; [void](Read-Host 'Press Enter to return') }
            return $true
        }
        $owner = Get-PortOwnerProcessId -LocalPort $port
        $recordExists = Test-Path -LiteralPath $stateFile -PathType Leaf
        if (-not $recordExists) {
            $otherPort = Find-VerifiedRuntimeOnOtherPort
            if ($otherPort) { Write-Host ('A verified KoboldCpp instance is running on port {0}, not configured port {1}.' -f $otherPort.Port, $port) -ForegroundColor Yellow; Write-RuntimeLog ('Detected verified KoboldCpp on other port {0}.' -f $otherPort.Port); return $false }
            if ($owner -gt 0) { Write-Host ('Port {0} is occupied by PID {1}, without a matching launcher state record. No process was changed.' -f $port, $owner) -ForegroundColor Red; Write-RuntimeLog ('Port {0} held by PID {1} without state record.' -f $port, $owner); return $false }
            Write-Host 'No model launch was recorded. The selection may have been cancelled or launch may have failed.' -ForegroundColor Yellow
            Write-RuntimeLog 'Model selector returned without state record.'
            return $false
        }
        if ($owner -gt 0 -and -not $current.SafeToManage) { Write-Host ('Port ownership could not be verified: {0}' -f $current.Reason) -ForegroundColor Red; Write-RuntimeLog ('Port ownership verification failed: {0}' -f $current.Reason); return $false }
        if ($recordExists -and $owner -eq 0 -and $null -eq $current.State) { Write-Host 'State file is unreadable; left untouched.' -ForegroundColor Red; return $false }
        if ($recordExists -and $owner -eq 0 -and $current.State) {
            $recordedPid = [int]$current.State.ProcessId
            if (-not (Get-Process -Id $recordedPid -ErrorAction SilentlyContinue)) { Remove-Item -LiteralPath $stateFile -Force; Write-RuntimeLog ('Model process PID {0} exited before API readiness.' -f $recordedPid); return $false }
        }
        $elapsed = [int]($startupTimeout - ($deadline - [DateTime]::UtcNow).TotalSeconds)
        if (($elapsed - $lastNotice) -ge 15) { Write-Host ('Waiting for KoboldCpp model readiness... {0}/{1} seconds' -f $elapsed, $startupTimeout) -ForegroundColor DarkGray; $lastNotice = $elapsed }
        Start-Sleep -Seconds $pollInterval
    }
    Write-Host 'Startup timeout. The Runtime Manager will not kill the process automatically.' -ForegroundColor Red
    Write-RuntimeLog ('Startup timeout after {0} seconds.' -f $startupTimeout)
    return $false
}

function Open-RuntimeLogs {
    if (-not (Test-Path -LiteralPath $logRoot -PathType Container)) { New-Item -ItemType Directory -Path $logRoot -Force | Out-Null }
    Start-Process -FilePath 'explorer.exe' -ArgumentList ('"' + $logRoot + '"') | Out-Null
}

if (-not $LibraryMode) {
while ($true) {
    Clear-Host
    Write-Host '============================================================' -ForegroundColor DarkCyan
    Write-Host '                   MODEL RUNTIME MANAGER' -ForegroundColor Cyan
    Write-Host '============================================================' -ForegroundColor DarkCyan
    Write-Host ('KoboldCpp endpoint: http://{0}:{1}' -f $hostAddress, $port) -ForegroundColor DarkGray
    $runtime = Get-CurrentRuntime
    if ($runtime.ApiReady -and $runtime.SafeToManage -and $runtime.State) {
        Write-Host ('Loaded: {0}' -f [string]$runtime.State.ModelFile) -ForegroundColor Green
    } elseif ($runtime.Exists) {
        Write-Host 'Runtime detected, but management is not verified.' -ForegroundColor Yellow
    } else {
        Write-Host 'No active KoboldCpp runtime detected.' -ForegroundColor DarkGray
    }
    Write-Host ''
    Write-Host '  1. Load a model / switch the loaded model'
    Write-Host '  2. Show runtime status and ownership checks'
    Write-Host '  3. Unload the active model'
    Write-Host '  4. Open Runtime Manager logs'
    Write-Host '  0. Return to main launcher'
    Write-Host ''
    $choice = Read-Host 'Select an option'
    try {
        switch ($choice) {
            '1' { [void](Start-OrSwitchModel) }
            '2' { Show-RuntimeStatus }
            '3' { [void](Stop-CurrentManagedRuntime); [void](Read-Host 'Press Enter to return') }
            '4' { Open-RuntimeLogs }
            '0' { return }
            default { Write-Host 'Invalid selection.' -ForegroundColor Yellow; Start-Sleep -Milliseconds 700 }
        }
    } catch {
        Write-RuntimeLog ('Runtime Manager error: {0}' -f $_.Exception.Message)
        Write-Host ('Runtime Manager error: {0}' -f $_.Exception.Message) -ForegroundColor Red
        [void](Read-Host 'Press Enter to return')
    }
}
}
