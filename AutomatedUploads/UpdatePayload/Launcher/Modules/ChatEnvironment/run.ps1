[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$WorkspaceRoot,
    [Parameter(Mandatory = $true)][string]$ModuleRoot
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$WorkspaceRoot = [System.IO.Path]::GetFullPath($WorkspaceRoot)

$launcherConfigPath = Join-Path $WorkspaceRoot 'Config\Launcher.json'
if (-not (Test-Path -LiteralPath $launcherConfigPath -PathType Leaf)) {
    throw ('Launcher configuration was not found: {0}' -f $launcherConfigPath)
}
try {
    $config = Get-Content -LiteralPath $launcherConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
} catch {
    throw ('Config\Launcher.json is invalid: {0}' -f $_.Exception.Message)
}

function Get-ConfigValue {
    param([string]$Name, $DefaultValue)
    if ($config.PSObject.Properties.Name -contains $Name) {
        $value = $config.$Name
        if ($null -ne $value -and -not ($value -is [string] -and [string]::IsNullOrWhiteSpace($value))) {
            return $value
        }
    }
    return $DefaultValue
}

function Resolve-ConfiguredPath {
    param([string]$Value)
    if ([string]::IsNullOrWhiteSpace($Value)) { return $null }
    $expanded = [Environment]::ExpandEnvironmentVariables($Value.Trim())
    if ([System.IO.Path]::IsPathRooted($expanded)) {
        return [System.IO.Path]::GetFullPath($expanded)
    }
    return [System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot $expanded))
}

$koboldHost = [string](Get-ConfigValue -Name 'KoboldCppHost' -DefaultValue '127.0.0.1')
$koboldPort = [int](Get-ConfigValue -Name 'KoboldCppPort' -DefaultValue 5001)
$koboldTimeout = [int](Get-ConfigValue -Name 'KoboldCppStartupTimeoutSeconds' -DefaultValue 900)
$webHost = [string](Get-ConfigValue -Name 'OpenWebUIHost' -DefaultValue '127.0.0.1')
$webPort = [int](Get-ConfigValue -Name 'OpenWebUIPort' -DefaultValue 8080)
$webTimeout = [int](Get-ConfigValue -Name 'OpenWebUIStartupTimeoutSeconds' -DefaultValue 600)
$pythonPath = Resolve-ConfiguredPath -Value ([string](Get-ConfigValue -Name 'OpenWebUIPythonExecutable' -DefaultValue '%APPDATA%\open-webui\python\python.exe'))
$webWorkingDirectory = Resolve-ConfiguredPath -Value ([string](Get-ConfigValue -Name 'OpenWebUIWorkingDirectory' -DefaultValue '%USERPROFILE%'))
$embeddingPath = Resolve-ConfiguredPath -Value ([string](Get-ConfigValue -Name 'OpenWebUIEmbeddingModelPath' -DefaultValue 'Models\Embeddings\all-MiniLM-L6-v2'))
$autoUpdateValue = [bool](Get-ConfigValue -Name 'OpenWebUIAutoUpdateEmbeddingModel' -DefaultValue $false)

if ($koboldHost -notin @('127.0.0.1', 'localhost') -or $webHost -notin @('127.0.0.1', 'localhost')) {
    throw 'This Local Chat Environment module only permits loopback hosts (127.0.0.1 or localhost).'
}
if ($koboldPort -lt 1024 -or $koboldPort -gt 65535 -or $webPort -lt 1024 -or $webPort -gt 65535) {
    throw 'Configured service ports must be between 1024 and 65535.'
}
if ($koboldTimeout -lt 30 -or $koboldTimeout -gt 3600 -or $webTimeout -lt 30 -or $webTimeout -gt 3600) {
    throw 'Startup timeouts must be between 30 and 3600 seconds.'
}

$koboldExeRelative = [string](Get-ConfigValue -Name 'KoboldCppExecutable' -DefaultValue 'Applications\KoboldCpp\koboldcpp-nocuda.exe')
$koboldExe = Resolve-ConfiguredPath -Value $koboldExeRelative
$stateRoot = Join-Path $WorkspaceRoot 'Launcher\State'
$logRoot = Join-Path $WorkspaceRoot 'Logs\ChatEnvironment'
$webLogRoot = Join-Path $WorkspaceRoot 'Logs\OpenWebUI'
$webStateFile = Join-Path $stateRoot 'open-webui.json'
$koboldApiUri = 'http://{0}:{1}/v1/models' -f $koboldHost, $koboldPort
$webBaseUri = 'http://{0}:{1}' -f $webHost, $webPort
$webReadyUri = $webBaseUri + '/health'

foreach ($directory in @($stateRoot, $logRoot, $webLogRoot)) {
    if (-not (Test-Path -LiteralPath $directory -PathType Container)) {
        New-Item -ItemType Directory -Path $directory -Force | Out-Null
    }
}

$script:ChatLogFile = Join-Path $logRoot 'chat-environment.log'

function Write-ChatLog {
    param([string]$Message)
    $line = '{0}  {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message
    try { Add-Content -LiteralPath $script:ChatLogFile -Value $line -Encoding UTF8 } catch { }
}

function Get-PortOwnerProcessId {
    param([int]$Port)
    try {
        $connection = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($connection) { return [int]$connection.OwningProcess }
    } catch { }
    try {
        $lines = & netstat.exe -ano -p tcp 2>$null
        foreach ($line in $lines) {
            if ($line -match (':{0}\s+.*LISTENING\s+(\d+)\s*$' -f $Port)) { return [int]$Matches[1] }
        }
    } catch { }
    return 0
}

function Get-ProcessDetails {
    param([int]$ProcessId)
    if ($ProcessId -le 0) { return $null }
    try {
        return (Get-CimInstance Win32_Process -Filter ('ProcessId = {0}' -f $ProcessId) -ErrorAction Stop |
            Select-Object -First 1 ProcessId, ParentProcessId, ExecutablePath, CommandLine)
    } catch {
        return $null
    }
}

function Test-HttpEndpoint {
    param([string]$Uri)
    $response = $null
    try {
        $request = [System.Net.HttpWebRequest]::Create($Uri)
        $request.Method = 'GET'
        $request.Timeout = 4000
        $request.ReadWriteTimeout = 4000
        $request.AllowAutoRedirect = $true
        $response = $request.GetResponse()
        $status = [int]$response.StatusCode
        $response.Close()
        return ($status -ge 200 -and $status -lt 400)
    } catch [System.Net.WebException] {
        if ($_.Exception.Response) {
            try {
                $status = [int]$_.Exception.Response.StatusCode
                $_.Exception.Response.Close()
                return ($status -ge 200 -and $status -lt 400)
            } catch { return $false }
        }
        return $false
    } catch {
        if ($response) { try { $response.Close() } catch { } }
        return $false
    }
}

function Wait-ForHttpEndpoint {
    param(
        [string]$Uri,
        [int]$TimeoutSeconds,
        [string]$ServiceName
    )
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    $nextNotice = 0
    while ($watch.Elapsed.TotalSeconds -lt $TimeoutSeconds) {
        if (Test-HttpEndpoint -Uri $Uri) {
            Write-ChatLog ('{0} readiness check succeeded: {1}' -f $ServiceName, $Uri)
            return $true
        }
        $elapsed = [int]$watch.Elapsed.TotalSeconds
        if ($elapsed -ge $nextNotice) {
            Write-Host ('Waiting for {0}... {1}/{2} seconds' -f $ServiceName, $elapsed, $TimeoutSeconds) -ForegroundColor DarkGray
            $nextNotice = $elapsed + 15
        }
        Start-Sleep -Seconds 3
    }
    Write-ChatLog ('{0} readiness timeout after {1} seconds: {2}' -f $ServiceName, $TimeoutSeconds, $Uri)
    return $false
}

function Test-ProcessPathEquals {
    param([int]$ProcessId, [string]$ExpectedPath)
    $details = Get-ProcessDetails -ProcessId $ProcessId
    if (-not $details -or [string]::IsNullOrWhiteSpace([string]$details.ExecutablePath)) { return $false }
    try {
        return [string]::Equals(
            [System.IO.Path]::GetFullPath([string]$details.ExecutablePath),
            [System.IO.Path]::GetFullPath($ExpectedPath),
            [System.StringComparison]::OrdinalIgnoreCase
        )
    } catch { return $false }
}

function Test-KoboldStateProcess {
    $stateFile = Join-Path $stateRoot ('koboldcpp-port-{0}.json' -f $koboldPort)
    if (-not (Test-Path -LiteralPath $stateFile -PathType Leaf)) { return $false }
    try {
        $state = Get-Content -LiteralPath $stateFile -Raw -Encoding UTF8 | ConvertFrom-Json
        $pidNumber = [int]$state.ProcessId
        if (-not (Get-Process -Id $pidNumber -ErrorAction SilentlyContinue)) { return $false }
        return (Test-ProcessPathEquals -ProcessId $pidNumber -ExpectedPath $koboldExe)
    } catch { return $false }
}

function Start-KoboldCppIfNeeded {
    if (Test-HttpEndpoint -Uri $koboldApiUri) {
        Write-Host ('KoboldCpp API is already responding at http://{0}:{1}.' -f $koboldHost, $koboldPort) -ForegroundColor Green
        Write-ChatLog 'KoboldCpp already ready; reusing existing server.'
        return $true
    }

    $ownerPid = Get-PortOwnerProcessId -Port $koboldPort
    if ($ownerPid -gt 0) {
        if (Test-ProcessPathEquals -ProcessId $ownerPid -ExpectedPath $koboldExe) {
            Write-Host ('KoboldCpp is listening on port {0}; waiting for its API to become ready.' -f $koboldPort) -ForegroundColor Yellow
            if (Wait-ForHttpEndpoint -Uri $koboldApiUri -TimeoutSeconds $koboldTimeout -ServiceName 'KoboldCpp API') { return $true }
            Write-Host 'KoboldCpp did not become ready. Its own console contains the model-loading output.' -ForegroundColor Red
            return $false
        }
        $details = Get-ProcessDetails -ProcessId $ownerPid
        $otherPath = if ($details) { [string]$details.ExecutablePath } else { 'unavailable' }
        Write-Host ('Port {0} is already occupied by another process (PID {1}, executable: {2}). No process was changed.' -f $koboldPort, $ownerPid, $otherPath) -ForegroundColor Red
        Write-ChatLog ('Refused to start KoboldCpp because port {0} belongs to PID {1} ({2}).' -f $koboldPort, $ownerPid, $otherPath)
        return $false
    }

    if (-not (Test-Path -LiteralPath $koboldExe -PathType Leaf)) {
        Write-Host ('KoboldCpp executable not found: {0}' -f $koboldExe) -ForegroundColor Red
        return $false
    }

    $koboldModule = Join-Path $WorkspaceRoot 'Launcher\Modules\KoboldCpp\run.ps1'
    if (-not (Test-Path -LiteralPath $koboldModule -PathType Leaf)) {
        Write-Host ('KoboldCpp module not found: {0}' -f $koboldModule) -ForegroundColor Red
        return $false
    }

    Write-Host ''
    Write-Host 'KoboldCpp is not running. Select the model to start.' -ForegroundColor Cyan
    Write-Host 'The model selector will return here after starting the process.' -ForegroundColor DarkGray
    try {
        & $koboldModule -WorkspaceRoot $WorkspaceRoot -ModuleRoot (Split-Path -Parent $koboldModule) -CoordinatorMode
    } catch {
        Write-Host ('KoboldCpp launch step failed: {0}' -f $_.Exception.Message) -ForegroundColor Red
        Write-ChatLog ('KoboldCpp module invocation failed: {0}' -f $_.Exception.Message)
        return $false
    }

    $stateExists = Test-KoboldStateProcess
    $ownerPid = Get-PortOwnerProcessId -Port $koboldPort
    $ownerIsKobold = ($ownerPid -gt 0 -and (Test-ProcessPathEquals -ProcessId $ownerPid -ExpectedPath $koboldExe))
    if (-not $stateExists -and -not $ownerIsKobold) {
        Write-Host 'No launcher-managed KoboldCpp process was started on the configured port. Open WebUI will not be started.' -ForegroundColor Yellow
        Write-Host 'The model selection may have been cancelled, or the selected profile may use a different port.' -ForegroundColor DarkGray
        Write-ChatLog 'KoboldCpp start was cancelled or did not create the configured service.'
        return $false
    }

    if (Wait-ForHttpEndpoint -Uri $koboldApiUri -TimeoutSeconds $koboldTimeout -ServiceName 'KoboldCpp API') {
        Write-Host 'KoboldCpp API is ready.' -ForegroundColor Green
        return $true
    }
    Write-Host 'KoboldCpp did not become ready before the configured timeout. Open WebUI was not started.' -ForegroundColor Red
    Write-Host 'Check the KoboldCpp runtime console and Logs\ChatEnvironment\chat-environment.log.' -ForegroundColor DarkGray
    return $false
}

function Get-OpenWebUIState {
    if (-not (Test-Path -LiteralPath $webStateFile -PathType Leaf)) { return $null }
    try { return (Get-Content -LiteralPath $webStateFile -Raw -Encoding UTF8 | ConvertFrom-Json) } catch { return $null }
}

function Start-OpenWebUIService {
    if (Test-HttpEndpoint -Uri $webReadyUri) {
        Write-Host ('Open WebUI is already responding at {0}.' -f $webBaseUri) -ForegroundColor Green
        Write-ChatLog 'Open WebUI already ready; reusing existing server.'
        Start-Process $webBaseUri | Out-Null
        return $true
    }

    $ownerPid = Get-PortOwnerProcessId -Port $webPort
    if ($ownerPid -gt 0) {
        $details = Get-ProcessDetails -ProcessId $ownerPid
        $otherPath = if ($details) { [string]$details.ExecutablePath } else { 'unavailable' }
        Write-Host ('Port {0} is occupied by PID {1}, but the Open WebUI readiness endpoint did not respond.' -f $webPort, $ownerPid) -ForegroundColor Red
        Write-Host ('Executable: {0}' -f $otherPath) -ForegroundColor DarkGray
        Write-Host 'No process was stopped or replaced.' -ForegroundColor Yellow
        Write-ChatLog ('Refused to start Open WebUI because port {0} is occupied by PID {1}.' -f $webPort, $ownerPid)
        return $false
    }

    if (-not (Test-Path -LiteralPath $pythonPath -PathType Leaf)) {
        Write-Host ('Open WebUI managed Python executable not found: {0}' -f $pythonPath) -ForegroundColor Red
        Write-Host 'Check OpenWebUIPythonExecutable in Config\Launcher.json.' -ForegroundColor DarkGray
        return $false
    }
    if (-not (Test-Path -LiteralPath $webWorkingDirectory -PathType Container)) {
        Write-Host ('Open WebUI working directory not found: {0}' -f $webWorkingDirectory) -ForegroundColor Red
        return $false
    }
    if (-not (Test-Path -LiteralPath $embeddingPath -PathType Container)) {
        Write-Host ('Configured local embedding model folder not found: {0}' -f $embeddingPath) -ForegroundColor Red
        Write-Host 'Open WebUI was not started. This prevents an accidental attempt to download a replacement model.' -ForegroundColor Yellow
        return $false
    }

    $stdoutLog = Join-Path $webLogRoot 'open-webui-server.stdout.log'
    $stderrLog = Join-Path $webLogRoot 'open-webui-server.stderr.log'
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    foreach ($oldLog in @($stdoutLog, $stderrLog)) {
        if (Test-Path -LiteralPath $oldLog -PathType Leaf) {
            $extension = [System.IO.Path]::GetExtension($oldLog)
            $base = [System.IO.Path]::GetFileNameWithoutExtension($oldLog)
            $archive = Join-Path $webLogRoot ('{0}-{1}{2}' -f $base, $stamp, $extension)
            Move-Item -LiteralPath $oldLog -Destination $archive -Force
        }
    }

    $arguments = '-m uv run open-webui serve --host {0} --port {1}' -f $webHost, $webPort
    $previousEmbedding = [Environment]::GetEnvironmentVariable('RAG_EMBEDDING_MODEL', 'Process')
    $previousAutoUpdate = [Environment]::GetEnvironmentVariable('RAG_EMBEDDING_MODEL_AUTO_UPDATE', 'Process')
    $autoUpdateText = if ($autoUpdateValue) { 'True' } else { 'False' }
    try {
        [Environment]::SetEnvironmentVariable('RAG_EMBEDDING_MODEL', $embeddingPath, 'Process')
        [Environment]::SetEnvironmentVariable('RAG_EMBEDDING_MODEL_AUTO_UPDATE', $autoUpdateText, 'Process')
        $process = Start-Process -FilePath $pythonPath -ArgumentList $arguments -WorkingDirectory $webWorkingDirectory -WindowStyle Hidden -PassThru -RedirectStandardOutput $stdoutLog -RedirectStandardError $stderrLog
    } catch {
        Write-Host ('Open WebUI process could not be started: {0}' -f $_.Exception.Message) -ForegroundColor Red
        Write-ChatLog ('Open WebUI process launch failed: {0}' -f $_.Exception.Message)
        return $false
    } finally {
        [Environment]::SetEnvironmentVariable('RAG_EMBEDDING_MODEL', $previousEmbedding, 'Process')
        [Environment]::SetEnvironmentVariable('RAG_EMBEDDING_MODEL_AUTO_UPDATE', $previousAutoUpdate, 'Process')
    }

    $initialState = [ordered]@{
        ManagedByLauncher = $true
        StartedAt = (Get-Date).ToString('o')
        StartupProcessId = [int]$process.Id
        ServerProcessId = 0
        ServerExecutablePath = ''
        ServerCommandLine = ''
        PythonExecutable = $pythonPath
        PythonDirectory = (Split-Path -Parent $pythonPath)
        Host = $webHost
        Port = $webPort
        Ready = $false
        SafeToStop = $false
        StandardOutputLog = $stdoutLog
        StandardErrorLog = $stderrLog
    }
    $initialState | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $webStateFile -Encoding UTF8
    Write-ChatLog ('Started Open WebUI runtime process PID {0}, port {1}; stdout={2}; stderr={3}' -f $process.Id, $webPort, $stdoutLog, $stderrLog)

    Write-Host ('Started Open WebUI. Waiting for its local server at {0}.' -f $webBaseUri) -ForegroundColor Cyan
    Write-Host 'Startup can take several minutes on the first run. Output is being written to Logs\OpenWebUI.' -ForegroundColor DarkGray
    if (-not (Wait-ForHttpEndpoint -Uri $webReadyUri -TimeoutSeconds $webTimeout -ServiceName 'Open WebUI')) {
        Write-Host 'Open WebUI did not report ready before the configured timeout.' -ForegroundColor Red
        Write-Host ('Inspect: {0}' -f $stderrLog) -ForegroundColor Yellow
        Write-ChatLog 'Open WebUI readiness timeout. Process has been left running for inspection.'
        return $false
    }

    $serverPid = Get-PortOwnerProcessId -Port $webPort
    $serverDetails = Get-ProcessDetails -ProcessId $serverPid
    $safeToStop = $false
    if ($serverDetails) {
        $serverExe = [string]$serverDetails.ExecutablePath
        $serverCmd = [string]$serverDetails.CommandLine
        $pythonDirectory = (Split-Path -Parent $pythonPath).TrimEnd('\') + '\'
        $exeInPythonDirectory = $false
        if ($serverExe) {
            try {
                $serverExeFull = [System.IO.Path]::GetFullPath($serverExe)
                $exeInPythonDirectory = $serverExeFull.StartsWith($pythonDirectory, [System.StringComparison]::OrdinalIgnoreCase)
            } catch { }
        }
        $commandMatches = ($serverCmd -match '(?i)open-webui' -and $serverCmd -match '(?i)\bserve\b')
        $safeToStop = ($exeInPythonDirectory -and $commandMatches)
    }

    $serverExecutablePath = ''
    $serverCommandLine = ''
    if ($serverDetails) {
        $serverExecutablePath = [string]$serverDetails.ExecutablePath
        $serverCommandLine = [string]$serverDetails.CommandLine
    }
    $finalState = [ordered]@{
        ManagedByLauncher = $true
        StartedAt = $initialState.StartedAt
        StartupProcessId = [int]$process.Id
        ServerProcessId = [int]$serverPid
        ServerExecutablePath = $serverExecutablePath
        ServerCommandLine = $serverCommandLine
        PythonExecutable = $pythonPath
        PythonDirectory = (Split-Path -Parent $pythonPath)
        Host = $webHost
        Port = $webPort
        Ready = $true
        SafeToStop = [bool]$safeToStop
        StandardOutputLog = $stdoutLog
        StandardErrorLog = $stderrLog
    }
    $finalState | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $webStateFile -Encoding UTF8

    if (-not $safeToStop) {
        Write-Host 'Open WebUI is ready, but its listening process could not be verified for safe automatic shutdown.' -ForegroundColor Yellow
        Write-Host 'The launcher will leave it untouched rather than risk stopping an unrelated process.' -ForegroundColor DarkGray
    } else {
        Write-Host ('Open WebUI is ready (PID {0}).' -f $serverPid) -ForegroundColor Green
    }
    Write-ChatLog ('Open WebUI ready on port {0}, server PID={1}, SafeToStop={2}' -f $webPort, $serverPid, $safeToStop)
    Start-Process $webBaseUri | Out-Null
    return $true
}

function Show-ServiceStatus {
    Write-Host ''
    Write-Host 'Local service status' -ForegroundColor Cyan
    if (Test-HttpEndpoint -Uri $koboldApiUri) {
        Write-Host ('  KoboldCpp API: READY  http://{0}:{1}' -f $koboldHost, $koboldPort) -ForegroundColor Green
    } else {
        $pidNumber = Get-PortOwnerProcessId -Port $koboldPort
        if ($pidNumber -gt 0) {
            Write-Host ('  KoboldCpp API: not ready; port {0} is held by PID {1}' -f $koboldPort, $pidNumber) -ForegroundColor Yellow
        } else {
            Write-Host '  KoboldCpp API: not running' -ForegroundColor DarkGray
        }
    }

    if (Test-HttpEndpoint -Uri $webReadyUri) {
        $state = Get-OpenWebUIState
        if ($state -and $state.ManagedByLauncher) {
            Write-Host ('  Open WebUI:   READY  {0} (started by LocalAI launcher)' -f $webBaseUri) -ForegroundColor Green
        } else {
            Write-Host ('  Open WebUI:   READY  {0} (existing process; not owned by this launcher)' -f $webBaseUri) -ForegroundColor Green
        }
    } else {
        $pidNumber = Get-PortOwnerProcessId -Port $webPort
        if ($pidNumber -gt 0) {
            Write-Host ('  Open WebUI:   not ready; port {0} is held by PID {1}' -f $webPort, $pidNumber) -ForegroundColor Yellow
        } else {
            Write-Host '  Open WebUI:   not running' -ForegroundColor DarkGray
        }
    }
    Write-Host ''
    Write-Host ('Logs: {0}' -f $logRoot) -ForegroundColor DarkGray
    Write-Host ('Open WebUI logs: {0}' -f $webLogRoot) -ForegroundColor DarkGray
    [void](Read-Host 'Press Enter to return')
}

function Stop-ManagedOpenWebUI {
    $state = Get-OpenWebUIState
    if (-not $state -or -not $state.ManagedByLauncher) {
        Write-Host 'No Open WebUI server started by this launcher is recorded.' -ForegroundColor Yellow
        Write-Host 'A manually started or Desktop-managed server will not be stopped here.' -ForegroundColor DarkGray
        [void](Read-Host 'Press Enter to return')
        return
    }
    if (-not $state.SafeToStop -or [int]$state.ServerProcessId -le 0) {
        Write-Host 'The launcher could not verify the Open WebUI server process well enough to stop it safely.' -ForegroundColor Yellow
        Write-Host 'Close the server from the PowerShell window that started it, or inspect the recorded process details.' -ForegroundColor DarkGray
        [void](Read-Host 'Press Enter to return')
        return
    }

    $pidNumber = [int]$state.ServerProcessId
    $details = Get-ProcessDetails -ProcessId $pidNumber
    if (-not $details) {
        Remove-Item -LiteralPath $webStateFile -Force
        Write-Host 'The recorded server process has already exited. Removed stale launcher state.' -ForegroundColor DarkGray
        [void](Read-Host 'Press Enter to return')
        return
    }

    $sameExecutable = [string]::Equals([string]$details.ExecutablePath, [string]$state.ServerExecutablePath, [System.StringComparison]::OrdinalIgnoreCase)
    $sameCommand = ([string]$details.CommandLine -match '(?i)open-webui' -and [string]$details.CommandLine -match '(?i)\bserve\b')
    $currentOwner = Get-PortOwnerProcessId -Port ([int]$state.Port)
    if (-not $sameExecutable -or -not $sameCommand -or $currentOwner -ne $pidNumber) {
        Write-Host 'The current process no longer matches the launcher-recorded Open WebUI server. Nothing was stopped.' -ForegroundColor Red
        Write-ChatLog ('Refused Open WebUI stop: recorded PID {0}, current port owner {1}, executable/command validation failed.' -f $pidNumber, $currentOwner)
        [void](Read-Host 'Press Enter to return')
        return
    }

    $answer = Read-Host ('Stop launcher-managed Open WebUI server PID {0}? (Y/N)' -f $pidNumber)
    if ($answer -notmatch '^(?i)y$') { return }
    try {
        Stop-Process -Id $pidNumber -ErrorAction Stop
        $deadline = (Get-Date).AddSeconds(10)
        while ((Get-Process -Id $pidNumber -ErrorAction SilentlyContinue) -and (Get-Date) -lt $deadline) {
            Start-Sleep -Milliseconds 250
        }
        if (Get-Process -Id $pidNumber -ErrorAction SilentlyContinue) {
            Write-Host 'Stop signal was sent, but the process has not exited yet. No force termination was attempted.' -ForegroundColor Yellow
            Write-ChatLog ('Open WebUI stop signal sent to PID {0}; process still exists.' -f $pidNumber)
        } else {
            Remove-Item -LiteralPath $webStateFile -Force -ErrorAction SilentlyContinue
            Write-Host 'Open WebUI server stopped.' -ForegroundColor Green
            Write-ChatLog ('Stopped launcher-managed Open WebUI server PID {0}.' -f $pidNumber)
        }
    } catch {
        Write-Host ('Could not stop Open WebUI: {0}' -f $_.Exception.Message) -ForegroundColor Red
    }
    [void](Read-Host 'Press Enter to return')
}

function Open-WebInterface {
    if (Test-HttpEndpoint -Uri $webReadyUri) {
        Start-Process $webBaseUri | Out-Null
    } else {
        Write-Host 'Open WebUI is not responding. Start the full chat environment first.' -ForegroundColor Yellow
        [void](Read-Host 'Press Enter to return')
    }
}

function Start-FullChatEnvironment {
    if (-not (Start-KoboldCppIfNeeded)) {
        [void](Read-Host 'Press Enter to return')
        return
    }
    [void](Start-OpenWebUIService)
    [void](Read-Host 'Press Enter to return')
}

Write-ChatLog ('Chat Environment module opened. Workspace={0}' -f $WorkspaceRoot)
while ($true) {
    Clear-Host
    Write-Host '============================================================' -ForegroundColor DarkCyan
    Write-Host '              LOCAL CHAT ENVIRONMENT' -ForegroundColor Cyan
    Write-Host '============================================================' -ForegroundColor DarkCyan
    Write-Host ('KoboldCpp API: http://{0}:{1}/v1' -f $koboldHost, $koboldPort) -ForegroundColor DarkGray
    Write-Host ('Open WebUI:    {0}' -f $webBaseUri) -ForegroundColor DarkGray
    Write-Host ''
    Write-Host '  1. Start KoboldCpp and Open WebUI'
    Write-Host '  2. Start Open WebUI only'
    Write-Host '  3. Open Open WebUI in browser'
    Write-Host '  4. Check service status'
    Write-Host '  5. Stop launcher-managed Open WebUI server'
    Write-Host '  0. Return to main launcher'
    Write-Host ''
    $choice = Read-Host 'Select an option'
    try {
        switch ($choice) {
            '1' { Start-FullChatEnvironment }
            '2' { [void](Start-OpenWebUIService); [void](Read-Host 'Press Enter to return') }
            '3' { Open-WebInterface }
            '4' { Show-ServiceStatus }
            '5' { Stop-ManagedOpenWebUI }
            '0' { Write-ChatLog 'Chat Environment module closed.'; return }
            default { Write-Host 'Invalid selection.' -ForegroundColor Yellow; Start-Sleep -Milliseconds 700 }
        }
    } catch {
        Write-ChatLog ('Chat Environment module error: {0}' -f $_.Exception.Message)
        Write-Host ('Error: {0}' -f $_.Exception.Message) -ForegroundColor Red
        [void](Read-Host 'Press Enter to return to the module menu')
    }
}
