[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$WorkspaceRoot,
    [Parameter(Mandatory = $true)][string]$ModuleRoot,
    [switch]$CoordinatorMode,
    [string]$TargetModelFile = '',
    [string]$LaunchProfilePathOverride = ''
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$WorkspaceRoot = [System.IO.Path]::GetFullPath($WorkspaceRoot)

$launcherConfigPath = Join-Path $WorkspaceRoot 'Config\Launcher.json'
$launcherConfig = $null
if (Test-Path -LiteralPath $launcherConfigPath -PathType Leaf) {
    try { $launcherConfig = Get-Content -LiteralPath $launcherConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json } catch { throw ('Config\Launcher.json is invalid: {0}' -f $_.Exception.Message) }
}
$exeRelative = 'Applications\KoboldCpp\koboldcpp-nocuda.exe'
$modelRelative = 'Models\GGUF'
$projectorRelative = 'Models\VisionProjectors'
if ($launcherConfig) {
    if (-not [string]::IsNullOrWhiteSpace([string]$launcherConfig.KoboldCppExecutable)) { $exeRelative = [string]$launcherConfig.KoboldCppExecutable }
    if (-not [string]::IsNullOrWhiteSpace([string]$launcherConfig.ModelRoot)) { $modelRelative = [string]$launcherConfig.ModelRoot }
    if (-not [string]::IsNullOrWhiteSpace([string]$launcherConfig.VisionProjectorRoot)) { $projectorRelative = [string]$launcherConfig.VisionProjectorRoot }
}
$exePath = Join-Path $WorkspaceRoot $exeRelative
$modelRoot = Join-Path $WorkspaceRoot $modelRelative
$projectorRoot = Join-Path $WorkspaceRoot $projectorRelative
$profileRoot = Join-Path $WorkspaceRoot 'Config\ModelProfiles\KoboldCpp'
$stateRoot = Join-Path $WorkspaceRoot 'Launcher\State'
$inventoryRoot = Join-Path $WorkspaceRoot 'Inventory'
$logRoot = Join-Path $WorkspaceRoot 'Logs\KoboldCpp'
$computePolicyPath = Join-Path $WorkspaceRoot 'Config\Compute\ResourcePolicy.json'
$computePolicy = $null
if (Test-Path -LiteralPath $computePolicyPath -PathType Leaf) {
    try { $computePolicy = Get-Content -LiteralPath $computePolicyPath -Raw -Encoding UTF8 | ConvertFrom-Json }
    catch { throw ('Compute policy JSON is invalid: {0}' -f $_.Exception.Message) }
}
function Get-OptionalPolicyValue {
    param($Object,[string]$Name,$Default)
    if ($null -ne $Object -and $Object.PSObject.Properties.Name -contains $Name) {
        $value = $Object.$Name
        if ($null -ne $value -and -not ($value -is [string] -and [string]::IsNullOrWhiteSpace($value))) { return $value }
    }
    return $Default
}
$koboldComputePolicy = $null
if ($computePolicy -and $computePolicy.PSObject.Properties.Name -contains 'Tasks' -and $computePolicy.Tasks) {
    $koboldComputePolicy = Get-OptionalPolicyValue -Object $computePolicy.Tasks -Name 'KoboldCpp' -Default $null
}
$policyDefaultThreads = [int](Get-OptionalPolicyValue -Object $koboldComputePolicy -Name 'DefaultThreads' -Default 3)
$policyMaxThreads = [int](Get-OptionalPolicyValue -Object $koboldComputePolicy -Name 'MaximumThreads' -Default 3)
$policyPriority = [string](Get-OptionalPolicyValue -Object $koboldComputePolicy -Name 'ProcessPriority' -Default 'BelowNormal')
if ($policyDefaultThreads -lt 1 -or $policyDefaultThreads -gt 16) { throw 'ResourcePolicy KoboldCpp.DefaultThreads must be 1..16.' }
if ($policyMaxThreads -lt 1 -or $policyMaxThreads -gt 16) { throw 'ResourcePolicy KoboldCpp.MaximumThreads must be 1..16.' }
if ($policyPriority -notin @('Idle','BelowNormal','Normal')) { throw 'ResourcePolicy KoboldCpp.ProcessPriority must be Idle, BelowNormal or Normal.' }

foreach ($path in @($profileRoot, $stateRoot, $inventoryRoot, $logRoot)) {
    if (-not (Test-Path -LiteralPath $path -PathType Container)) {
        New-Item -ItemType Directory -Path $path -Force | Out-Null
    }
}

function Write-KoboldLog {
    param([string]$Message)
    $line = '{0}  {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message
    try { Add-Content -LiteralPath (Join-Path $logRoot 'koboldcpp-module.log') -Value $line -Encoding UTF8 } catch { }
}

function Get-RelativeWorkspacePath {
    param([string]$FullPath)
    $full = [System.IO.Path]::GetFullPath($FullPath)
    $rootPrefix = $WorkspaceRoot.TrimEnd('\') + '\'
    if (-not $full.StartsWith($rootPrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw 'A model or projector path is outside the LocalAI workspace.'
    }
    return $full.Substring($rootPrefix.Length)
}

function Resolve-WorkspacePath {
    param([string]$RelativePath)
    if ([string]::IsNullOrWhiteSpace($RelativePath)) { return $null }
    if ([System.IO.Path]::IsPathRooted($RelativePath)) { throw 'Model profiles must use workspace-relative paths.' }
    $full = [System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot $RelativePath))
    $prefix = $WorkspaceRoot.TrimEnd('\') + '\'
    if (-not $full.StartsWith($prefix, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw 'A profile path resolves outside the LocalAI workspace.'
    }
    return $full
}

function Get-ProfileFileName {
    param([System.IO.FileInfo]$ModelFile)
    $stem = [System.IO.Path]::GetFileNameWithoutExtension($ModelFile.Name)
    $safe = $stem -replace '[^A-Za-z0-9_-]', '_'
    return ($safe + '.json')
}

function Find-MatchingProjector {
    param([System.IO.FileInfo]$ModelFile)
    if (-not (Test-Path -LiteralPath $projectorRoot -PathType Container)) { return '' }
    $all = @(Get-ChildItem -LiteralPath $projectorRoot -Filter '*.gguf' -File -Recurse -ErrorAction SilentlyContinue | Where-Object { $_.BaseName -match '(?i)^mmproj' })
    if ($all.Count -eq 0) { return '' }
    $modelKey = ($ModelFile.BaseName -replace '[^A-Za-z0-9]', '').ToLowerInvariant()
    foreach ($projector in $all) {
        $projectorKey = ($projector.BaseName -replace '(?i)^mmproj', '' -replace '[^A-Za-z0-9]', '').ToLowerInvariant()
        if ($projectorKey.Length -ge 6 -and $modelKey.Contains($projectorKey.Substring(0, [Math]::Min(12, $projectorKey.Length)))) {
            return (Get-RelativeWorkspacePath -FullPath $projector.FullName)
        }
        if ($modelKey.Contains('qwen3vl4b') -and $projectorKey.Contains('qwen3vl4b')) {
            return (Get-RelativeWorkspacePath -FullPath $projector.FullName)
        }
    }
    return ''
}

function Get-ModelFiles {
    if (-not (Test-Path -LiteralPath $modelRoot -PathType Container)) { return @() }
    $files = @(Get-ChildItem -LiteralPath $modelRoot -Filter '*.gguf' -File -Recurse -ErrorAction SilentlyContinue | Sort-Object FullName)
    $results = @()
    foreach ($file in $files) {
        if ($file.BaseName -match '(?i)^mmproj' -or $file.Name -match '(?i)mmproj') { continue }
        $role = 'Chat / instruction model'
        $launchable = $true
        if ($file.Name -match '(?i)reranker') {
            $role = 'Specialist: reranker (not offered as a chat model)'
            $launchable = $false
        } elseif ($file.Name -match '(?i)embedding|bge-m3') {
            $role = 'Specialist: embedding model (not offered as a chat model)'
            $launchable = $false
        } elseif ($file.Name -match '(?i)whisper|tts|audio') {
            $role = 'Specialist: audio model (requires a dedicated profile)'
            $launchable = $false
        }
        $results += [pscustomobject]@{
            File = $file
            RelativePath = Get-RelativeWorkspacePath -FullPath $file.FullName
            Role = $role
            Launchable = $launchable
            ProfilePath = Join-Path $profileRoot (Get-ProfileFileName -ModelFile $file)
        }
    }
    return $results
}

function New-DefaultProfile {
    param($ModelEntry)
    $projector = Find-MatchingProjector -ModelFile $ModelEntry.File
    $profile = [ordered]@{
        ModelFile = $ModelEntry.RelativePath
        VisionProjectorFile = $projector
        Backend = 'Vulkan'
        ContextSize = 4096
        GpuLayers = -1
        Port = 5001
        Host = '127.0.0.1'
        LaunchBrowser = $true
        Threads = $null
        Notes = 'Starter profile generated by the launcher. Not benchmarked on this machine. ContextSize 4096 is a cautious initial test value; adjust after testing.'
    }
    $profile | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $ModelEntry.ProfilePath -Encoding UTF8
    return [pscustomobject]$profile
}

function Get-Profile {
    param($ModelEntry,[string]$LaunchProfilePathOverride='')
    $selectedPath=[string]$ModelEntry.ProfilePath
    if (-not [string]::IsNullOrWhiteSpace($LaunchProfilePathOverride)) {
        if ([System.IO.Path]::IsPathRooted($LaunchProfilePathOverride) -or $LaunchProfilePathOverride -match '(^|[\\/])\.\.([\\/]|$)') { throw 'LaunchProfilePathOverride must be a safe workspace-relative path.' }
        $profileRootFull=[System.IO.Path]::GetFullPath($profileRoot) + [System.IO.Path]::DirectorySeparatorChar
        $selectedPath=[System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot $LaunchProfilePathOverride))
        if (-not $selectedPath.StartsWith($profileRootFull,[System.StringComparison]::OrdinalIgnoreCase)) { throw 'Launch profile override must remain inside Config\ModelProfiles\KoboldCpp.' }
        if (-not (Test-Path -LiteralPath $selectedPath -PathType Leaf)) { throw ('Selected launch profile not found: '+$selectedPath) }
    }
    if (-not (Test-Path -LiteralPath $selectedPath -PathType Leaf)) {
        if (-not [string]::IsNullOrWhiteSpace($LaunchProfilePathOverride)) { throw ('Selected launch profile not found: '+$selectedPath) }
        return New-DefaultProfile -ModelEntry $ModelEntry
    }
    try {
        $loaded=Get-Content -LiteralPath $selectedPath -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
        if (-not [string]::Equals([string]$loaded.ModelFile,[string]$ModelEntry.RelativePath,[System.StringComparison]::OrdinalIgnoreCase)) { throw 'Selected launch profile ModelFile does not match the exact GGUF.' }
        return $loaded
    } catch {
        throw ('Profile JSON is invalid or does not match the exact model: {0}. {1}' -f $selectedPath,$_.Exception.Message)
    }
}

function Test-TcpPort {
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

function Get-ProcessExecutablePath {
    param([int]$ProcessId)
    try {
        $proc = Get-CimInstance Win32_Process -Filter ('ProcessId = {0}' -f $ProcessId) -ErrorAction Stop
        if ($proc -and $proc.ExecutablePath) { return [string]$proc.ExecutablePath }
    } catch { }
    return ''
}

function Get-ExistingKoboldProcesses {
    $found = @()
    try {
        $items = @(Get-CimInstance Win32_Process -ErrorAction Stop | Where-Object {
            $_.ExecutablePath -and [string]::Equals([System.IO.Path]::GetFullPath([string]$_.ExecutablePath), [System.IO.Path]::GetFullPath($exePath), [System.StringComparison]::OrdinalIgnoreCase)
        })
        foreach ($item in $items) {
            $ports = @()
            try { $ports = @(Get-NetTCPConnection -OwningProcess ([int]$item.ProcessId) -State Listen -ErrorAction SilentlyContinue | Select-Object -ExpandProperty LocalPort -Unique) } catch { }
            $found += [pscustomobject]@{ ProcessId = [int]$item.ProcessId; Ports = $ports }
        }
    } catch { }
    return $found
}

function ConvertTo-WindowsArgument {
    param([string]$Value)
    if ($null -eq $Value) { return '""' }
    if ($Value -notmatch '[\s"]') { return $Value }
    $builder = New-Object System.Text.StringBuilder
    [void]$builder.Append('"')
    $slashes = 0
    foreach ($character in $Value.ToCharArray()) {
        if ($character -eq '\') { $slashes++; continue }
        if ($character -eq '"') {
            if ($slashes -gt 0) { [void]$builder.Append(('\' * (2 * $slashes))) }
            [void]$builder.Append('\"')
            $slashes = 0
            continue
        }
        if ($slashes -gt 0) { [void]$builder.Append(('\' * $slashes)); $slashes = 0 }
        [void]$builder.Append($character)
    }
    if ($slashes -gt 0) { [void]$builder.Append(('\' * (2 * $slashes))) }
    [void]$builder.Append('"')
    return $builder.ToString()
}

function Show-ModelCatalogue {
    $models = @(Get-ModelFiles)
    Write-Host ''
    Write-Host 'Discovered GGUF files' -ForegroundColor Cyan
    if ($models.Count -eq 0) {
        Write-Host 'No GGUF models found under Models\GGUF.' -ForegroundColor Yellow
    } else {
        foreach ($entry in $models) {
            $gb = [Math]::Round(($entry.File.Length / 1GB), 2)
            $color = 'White'
            if (-not $entry.Launchable) { $color = 'DarkYellow' }
            Write-Host ('  {0}  ({1} GB)  [{2}]' -f $entry.File.Name, $gb, $entry.Role) -ForegroundColor $color
        }
    }
    Write-Host ''
    Write-Host 'Profiles are stored under Config\ModelProfiles\KoboldCpp.' -ForegroundColor DarkGray
    Write-Host 'New GGUF files are detected automatically; a starter profile is created when you first select one.' -ForegroundColor DarkGray
    [void](Read-Host 'Press Enter to return')
}

function Open-ProfileDirectory {
    if (-not (Test-Path -LiteralPath $profileRoot -PathType Container)) { New-Item -ItemType Directory -Path $profileRoot -Force | Out-Null }
    Start-Process -FilePath explorer.exe -ArgumentList (ConvertTo-WindowsArgument $profileRoot) | Out-Null
}

function Invoke-KoboldDiagnostics {
    if (-not (Test-Path -LiteralPath $exePath -PathType Leaf)) {
        Write-Host ('Executable not found: {0}' -f $exePath) -ForegroundColor Red
        [void](Read-Host 'Press Enter')
        return
    }
    $versionFile = Join-Path $inventoryRoot 'KoboldCpp_Version.txt'
    $helpFile = Join-Path $inventoryRoot 'KoboldCpp_Help.txt'
    Write-Host 'Collecting KoboldCpp version...' -ForegroundColor Cyan
    try {
        $versionOutput = & $exePath --version 2>&1 | Out-String
        $versionOutput | Set-Content -LiteralPath $versionFile -Encoding UTF8
        Write-Host ('Version output saved: {0}' -f $versionFile) -ForegroundColor Green
    } catch {
        Write-Host ('Version check failed: {0}' -f $_.Exception.Message) -ForegroundColor Yellow
    }
    Write-Host 'Collecting local --help output. This does not load a model.' -ForegroundColor Cyan
    try {
        $helpOutput = & $exePath --help 2>&1 | Out-String
        $helpOutput | Set-Content -LiteralPath $helpFile -Encoding UTF8
        Write-Host ('Help output saved: {0}' -f $helpFile) -ForegroundColor Green
    } catch {
        Write-Host ('Help collection failed: {0}' -f $_.Exception.Message) -ForegroundColor Yellow
    }
    Write-Host 'Share KoboldCpp_Version.txt and KoboldCpp_Help.txt if runtime-specific tuning is needed.' -ForegroundColor DarkGray
    [void](Read-Host 'Press Enter to return')
}

function Stop-ManagedKobold {
    $stateFiles = @(Get-ChildItem -LiteralPath $stateRoot -Filter 'koboldcpp-port-*.json' -File -ErrorAction SilentlyContinue)
    if ($stateFiles.Count -eq 0) {
        Write-Host 'No launcher-managed KoboldCpp instance was recorded. Manually started instances are left untouched.' -ForegroundColor Yellow
        [void](Read-Host 'Press Enter to return')
        return
    }
    foreach ($stateFile in $stateFiles) {
        try {
            $state = Get-Content -LiteralPath $stateFile.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
            $pidNumber = [int]$state.ProcessId
            $proc = Get-Process -Id $pidNumber -ErrorAction SilentlyContinue
            if (-not $proc) {
                Remove-Item -LiteralPath $stateFile.FullName -Force
                Write-Host ('Removed stale state for PID {0}.' -f $pidNumber) -ForegroundColor DarkGray
                continue
            }
            $actualPath = Get-ProcessExecutablePath -ProcessId $pidNumber
            if (-not $actualPath -or -not [string]::Equals([System.IO.Path]::GetFullPath($actualPath), [System.IO.Path]::GetFullPath($exePath), [System.StringComparison]::OrdinalIgnoreCase)) {
                Write-Host ('Refusing to stop PID {0}: executable path does not match the registered KoboldCpp executable.' -f $pidNumber) -ForegroundColor Red
                continue
            }
            $answer = Read-Host ('Stop launcher-managed KoboldCpp PID {0} on port {1}? (Y/N)' -f $pidNumber, $state.Port)
            if ($answer -match '^(?i)y$') {
                Stop-Process -Id $pidNumber -ErrorAction Stop
                Remove-Item -LiteralPath $stateFile.FullName -Force
                Write-Host 'Stop signal sent.' -ForegroundColor Green
                Write-KoboldLog ('Stopped managed process PID {0}' -f $pidNumber)
            }
        } catch {
            Write-Host ('Could not process {0}: {1}' -f $stateFile.Name, $_.Exception.Message) -ForegroundColor Red
        }
    }
    [void](Read-Host 'Press Enter to return')
}

function Show-KoboldStatus {
    $items = @(Get-ExistingKoboldProcesses)
    if ($items.Count -eq 0) {
        Write-Host 'No running process matching the configured KoboldCpp executable was detected.' -ForegroundColor Yellow
    } else {
        foreach ($item in $items) {
            $portText = 'Listening port not identified'
            if ($item.Ports.Count -gt 0) { $portText = 'Listening on port(s): ' + ($item.Ports -join ', ') }
            Write-Host ('KoboldCpp PID {0}: {1}' -f $item.ProcessId, $portText) -ForegroundColor Green
        }
    }
    [void](Read-Host 'Press Enter to return')
}

function Start-SelectedModel {
    param([string]$RequestedModelFile = '')
    if (-not (Test-Path -LiteralPath $exePath -PathType Leaf)) {
        Write-Host ('KoboldCpp executable not found: {0}' -f $exePath) -ForegroundColor Red
        Write-Host 'Check Config\Launcher.json and the Applications\KoboldCpp folder.' -ForegroundColor DarkGray
        [void](Read-Host 'Press Enter to return')
        return
    }
    $models = @(Get-ModelFiles | Where-Object { $_.Launchable })
    if ($models.Count -eq 0) {
        Write-Host 'No launchable chat GGUF files were found under Models\GGUF.' -ForegroundColor Yellow
        [void](Read-Host 'Press Enter to return')
        return
    }

    if (-not [string]::IsNullOrWhiteSpace($RequestedModelFile)) {
        if ([System.IO.Path]::IsPathRooted($RequestedModelFile)) { throw 'TargetModelFile must be a workspace-relative path.' }
        $targetMatches = @($models | Where-Object { [string]::Equals([string]$_.RelativePath, $RequestedModelFile, [System.StringComparison]::OrdinalIgnoreCase) })
        if ($targetMatches.Count -ne 1) { throw ('Target model path was not found uniquely in the launchable model catalogue: {0}' -f $RequestedModelFile) }
        $modelEntry = $targetMatches[0]
        Write-Host ('Coordinator selected exact model: {0}' -f $modelEntry.RelativePath) -ForegroundColor Cyan
    } else {
        Write-Host ''
        Write-Host 'Select a model' -ForegroundColor Cyan
        for ($i = 0; $i -lt $models.Count; $i++) {
            $gb = [Math]::Round(($models[$i].File.Length / 1GB), 2)
            Write-Host (' {0}. {1} ({2} GB)' -f ($i + 1), $models[$i].File.Name, $gb)
        }
        Write-Host ' 0. Back'
        $choice = Read-Host 'Model number'
        if ($choice -eq '0') { return }
        if ($choice -notmatch '^\d+$') { Write-Host 'Invalid selection.' -ForegroundColor Yellow; Start-Sleep -Milliseconds 700; return }
        $index = [int]$choice - 1
        if ($index -lt 0 -or $index -ge $models.Count) { Write-Host 'Invalid selection.' -ForegroundColor Yellow; Start-Sleep -Milliseconds 700; return }
        $modelEntry = $models[$index]
    }
    if (-not $CoordinatorMode) {
        $runtimeManagerPath = Join-Path $WorkspaceRoot 'Launcher\Modules\RuntimeManager\run.ps1'
        $selectionEnginePath = Join-Path $WorkspaceRoot 'Launcher\Engine\Profiles\SingleModelSelection.ps1'
        if (-not (Test-Path -LiteralPath $runtimeManagerPath -PathType Leaf) -or -not (Test-Path -LiteralPath $selectionEnginePath -PathType Leaf)) { throw 'Single-model profile selection engine or Runtime Manager is missing.' }
        . $runtimeManagerPath -WorkspaceRoot $WorkspaceRoot -ModuleRoot (Split-Path -Parent $runtimeManagerPath) -LibraryMode
        . $selectionEnginePath
        $selection = Select-LQLaunchAndGenerationConfiguration -ModelEntry $modelEntry -WorkspaceRoot $WorkspaceRoot -ExecutablePath $exePath
        if ($null -eq $selection) { Write-Host 'Model launch cancelled; no process was changed.' -ForegroundColor DarkGray; return }
        $started = Start-OrSwitchModel -TargetModelFile ([string]$modelEntry.RelativePath) -LaunchProfilePathOverride ([string]$selection.Launch.RelativePath) -Quiet
        if (-not $started) { Write-Host 'Runtime Manager did not verify the selected launch profile. No new selection was recorded.' -ForegroundColor Red; return }
        $selectionPath = Save-LQActiveGenerationSelection -ModelEntry $modelEntry -LaunchSelection $selection.Launch -GenerationSelection ([pscustomobject]@{Preset=$selection.Generation.Preset;ProfilePath=$selection.Generation.ProfilePath;ProfileSha256=$selection.Generation.ProfileSha256}) -WorkspaceRoot $WorkspaceRoot -Supported $selection.Supported
        Write-Host ('Selected generation preset recorded: {0}' -f $selection.Generation.Preset.Name) -ForegroundColor Green
        Write-Host ('LocalAI selection record: {0}' -f $selectionPath) -ForegroundColor DarkGray
        Write-Host 'Open WebUI may retain its own per-chat generation controls; this selection is the LocalAI default for consumers that read this state record.' -ForegroundColor Yellow
        return
    }
    $effectiveProfilePath = [string]$modelEntry.ProfilePath
    if (-not [string]::IsNullOrWhiteSpace($LaunchProfilePathOverride)) { $effectiveProfilePath = [System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot $LaunchProfilePathOverride)) }
    $profile = Get-Profile -ModelEntry $modelEntry -LaunchProfilePathOverride $LaunchProfilePathOverride
    $modelFullPath = Resolve-WorkspacePath -RelativePath ([string]$profile.ModelFile)
    if (-not (Test-Path -LiteralPath $modelFullPath -PathType Leaf)) { throw ('Model file in profile not found: {0}' -f $profile.ModelFile) }
    $projectorFullPath = $null
    if (-not [string]::IsNullOrWhiteSpace([string]$profile.VisionProjectorFile)) {
        $projectorFullPath = Resolve-WorkspacePath -RelativePath ([string]$profile.VisionProjectorFile)
        if (-not (Test-Path -LiteralPath $projectorFullPath -PathType Leaf)) { throw ('Vision projector file in profile not found: {0}' -f $profile.VisionProjectorFile) }
    }

    $backend = [string]$profile.Backend
    if ($backend -notin @('Vulkan', 'CPU')) { throw 'Profile Backend must be Vulkan or CPU.' }
    $contextSize = [int]$profile.ContextSize
    if ($contextSize -lt 256 -or $contextSize -gt 524288) { throw 'ContextSize must be between 256 and 524288.' }
    $port = [int]$profile.Port
    if ($port -lt 1024 -or $port -gt 65535) { throw 'Port must be between 1024 and 65535.' }
    $hostAddress = [string]$profile.Host
    if ($hostAddress -notin @('127.0.0.1', 'localhost')) { throw 'This starter launcher only permits loopback hosts (127.0.0.1 or localhost).' }
    $gpuLayers = [int]$profile.GpuLayers
    $profileThreads = 0
    if ($null -ne $profile.Threads -and [int]$profile.Threads -gt 0) { $profileThreads = [int]$profile.Threads }
    if ($profileThreads -le 0) { $effectiveThreads = $policyDefaultThreads }
    else { $effectiveThreads = [Math]::Min($profileThreads,$policyMaxThreads) }

    $existing = @(Get-ExistingKoboldProcesses)
    if ($existing.Count -gt 0) {
        Write-Host 'A KoboldCpp process using this executable is already running. A second instance will not be started.' -ForegroundColor Yellow
        foreach ($item in $existing) {
            Write-Host (' PID {0}; ports: {1}' -f $item.ProcessId, $(if ($item.Ports.Count -gt 0) { $item.Ports -join ', ' } else { 'unknown' }))
        }
        if ($CoordinatorMode) {
            Write-Host 'Coordinator mode: existing KoboldCpp process will be checked by the Local Chat Environment module.' -ForegroundColor DarkGray
            return
        }
        $existingPort = 5001
        if ($existing[0].Ports.Count -gt 0) { $existingPort = [int]$existing[0].Ports[0] }
        $openUrl = 'http://127.0.0.1:{0}' -f $existingPort
        $openAnswer = Read-Host ('Open the existing local interface at {0}? (Y/N)' -f $openUrl)
        if ($openAnswer -match '^(?i)y$') { Start-Process $openUrl | Out-Null }
        return
    }

    $portOwner = Test-TcpPort -Port $port
    if ($portOwner -gt 0) {
        $ownerPath = Get-ProcessExecutablePath -ProcessId $portOwner
        Write-Host ('Port {0} is already occupied by PID {1}.' -f $port, $portOwner) -ForegroundColor Red
        if ($ownerPath) { Write-Host ('Executable: {0}' -f $ownerPath) }
        Write-Host 'Choose another port in this model profile or close the other application.' -ForegroundColor Yellow
        [void](Read-Host 'Press Enter to return')
        return
    }

    Write-Host ''
    Write-Host 'Launch preview' -ForegroundColor Cyan
    Write-Host (' Model:       {0}' -f $modelEntry.File.Name)
    Write-Host (' Backend:     {0}' -f $backend)
    Write-Host (' Context:     {0}' -f $contextSize)
    Write-Host (' GPU layers:  {0}' -f $(if ($backend -eq 'Vulkan') { $gpuLayers } else { 'CPU only' }))
    Write-Host (' Port:        {0}' -f $port)
    Write-Host (' Host:        {0}' -f $hostAddress)
    Write-Host (' CPU threads: {0} (central cap {1})' -f $effectiveThreads,$policyMaxThreads)
    Write-Host (' Priority:    {0}' -f $policyPriority)
    if ($projectorFullPath) { Write-Host (' Vision:      {0}' -f [System.IO.Path]::GetFileName($projectorFullPath)) }
    Write-Host ''
    Write-Host 'Starter settings have not been benchmarked on this laptop. Watch the KoboldCpp console for Vulkan detection and memory-fit results.' -ForegroundColor Yellow
    Write-Host 'The service is bound to this computer only (127.0.0.1).' -ForegroundColor DarkGray
    if ($CoordinatorMode -and -not [string]::IsNullOrWhiteSpace($RequestedModelFile)) { $answer = 'Y' }
    else { $answer = Read-Host 'Start this model? (Y/N)' }
    if ($answer -notmatch '^(?i)y$') { return }

    $arguments = New-Object System.Collections.Generic.List[string]
    $arguments.Add('--model')
    $arguments.Add($modelFullPath)
    $arguments.Add('--host')
    $arguments.Add($hostAddress)
    $arguments.Add('--port')
    $arguments.Add([string]$port)
    $arguments.Add('--contextsize')
    $arguments.Add([string]$contextSize)
    if ($backend -eq 'Vulkan') {
        $arguments.Add('--usevulkan')
        $arguments.Add('--gpulayers')
        $arguments.Add([string]$gpuLayers)
    } else {
        $arguments.Add('--usecpu')
    }
    if ($projectorFullPath) {
        $arguments.Add('--mmproj')
        $arguments.Add($projectorFullPath)
    }
    $arguments.Add('--threads')
    $arguments.Add([string]$effectiveThreads)
    if ($profile.LaunchBrowser -eq $true -and -not $CoordinatorMode) { $arguments.Add('--launch') }
    $argumentLine = (($arguments | ForEach-Object { ConvertTo-WindowsArgument -Value ([string]$_) }) -join ' ')
    try {
        $process = Start-Process -FilePath $exePath -ArgumentList $argumentLine -WorkingDirectory (Split-Path -Parent $exePath) -PassThru
        $priorityApplied = $false
        try {
            $runtimeProcess = Get-Process -Id $process.Id -ErrorAction Stop
            $runtimeProcess.PriorityClass = [System.Enum]::Parse([System.Diagnostics.ProcessPriorityClass],$policyPriority,$true)
            $priorityApplied = $true
        } catch {
            Write-KoboldLog ('Could not set process priority {0} for PID {1}: {2}' -f $policyPriority,$process.Id,$_.Exception.Message)
        }
        $stateFile = Join-Path $stateRoot ('koboldcpp-port-{0}.json' -f $port)
        $state = [ordered]@{
            ProcessId = [int]$process.Id
            Executable = Get-RelativeWorkspacePath -FullPath $exePath
            ModelFile = [string]$profile.ModelFile
            LaunchProfilePath = Get-RelativeWorkspacePath -FullPath $effectiveProfilePath
            LaunchProfileSha256 = (Get-FileHash -LiteralPath $effectiveProfilePath -Algorithm SHA256).Hash.ToLowerInvariant()
            Port = $port
            StartedAt = (Get-Date).ToString('o')
            ManagedByLauncher = $true
        }
        $state | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $stateFile -Encoding UTF8
        Write-KoboldLog ('Started PID {0}, model={1}, port={2}, backend={3}, context={4}, cpuThreads={5}, priority={6}, priorityApplied={7}' -f $process.Id, $modelEntry.File.Name, $port, $backend, $contextSize,$effectiveThreads,$policyPriority,$priorityApplied)
        Write-Host ''
        Write-Host ('KoboldCpp process started (PID {0}). Its own console window contains the runtime log.' -f $process.Id) -ForegroundColor Green
        Write-Host ('Local interface: http://127.0.0.1:{0}' -f $port) -ForegroundColor Cyan
        Write-Host 'Model loading can take time. Do not start another instance while this one is loading.' -ForegroundColor DarkGray
        if (-not $CoordinatorMode) {
            [void](Read-Host 'Press Enter to return to the module menu')
        } else {
            Write-Host 'Returning to the Local Chat Environment module for API readiness checks.' -ForegroundColor Cyan
        }
    }
    catch {
        Write-KoboldLog ('Launch failed: {0}' -f $_.Exception.Message)
        Write-Host ('Launch failed: {0}' -f $_.Exception.Message) -ForegroundColor Red
        if (-not ($CoordinatorMode -and -not [string]::IsNullOrWhiteSpace($RequestedModelFile))) { [void](Read-Host 'Press Enter to return') }
    }
}

if (-not (Test-Path -LiteralPath $modelRoot -PathType Container)) {
    New-Item -ItemType Directory -Path $modelRoot -Force | Out-Null
}

if ($CoordinatorMode) {
    Write-Host ''
    Write-Host 'KoboldCpp model selection for the Local Chat Environment' -ForegroundColor Cyan
    Start-SelectedModel -RequestedModelFile $TargetModelFile
    return
}

while ($true) {
    Clear-Host
    Write-Host '============================================================' -ForegroundColor DarkCyan
    Write-Host '                     KOBOLDCPP' -ForegroundColor Cyan
    Write-Host '============================================================' -ForegroundColor DarkCyan
    Write-Host ('Executable: {0}' -f $exePath) -ForegroundColor DarkGray
    if (Test-Path -LiteralPath $exePath -PathType Leaf) {
        Write-Host 'Executable status: found' -ForegroundColor Green
    } else {
        Write-Host 'Executable status: missing' -ForegroundColor Red
    }
    Write-Host ''
    Write-Host '  1. Launch a discovered GGUF chat model'
    Write-Host '  2. Show discovered model catalogue'
    Write-Host '  3. Show running KoboldCpp status'
    Write-Host '  4. Stop a launcher-managed KoboldCpp instance'
    Write-Host '  5. Open model profile folder'
    Write-Host '  6. Collect local KoboldCpp version and --help output'
    Write-Host '  0. Return to main launcher'
    Write-Host ''
    $choice = Read-Host 'Select an option'
    try {
        switch ($choice) {
            '1' { Start-SelectedModel }
            '2' { Show-ModelCatalogue }
            '3' { Show-KoboldStatus }
            '4' {
                $runtimeManagerPath = Join-Path $WorkspaceRoot 'Launcher\Modules\RuntimeManager\run.ps1'
                . $runtimeManagerPath -WorkspaceRoot $WorkspaceRoot -ModuleRoot (Split-Path -Parent $runtimeManagerPath) -LibraryMode
                [void](Stop-CurrentManagedRuntime)
                [void](Read-Host 'Press Enter to return')
            }
            '5' { Open-ProfileDirectory }
            '6' { Invoke-KoboldDiagnostics }
            '0' { return }
            default { Write-Host 'Invalid selection.' -ForegroundColor Yellow; Start-Sleep -Milliseconds 700 }
        }
    }
    catch {
        Write-KoboldLog ('Module error: {0}' -f $_.Exception.Message)
        Write-Host ('Error: {0}' -f $_.Exception.Message) -ForegroundColor Red
        [void](Read-Host 'Press Enter to return to the module menu')
    }
}
