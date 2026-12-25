[CmdletBinding()]
param(
    [string]$WorkspaceRoot = ''
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

# Derive the workspace from this script's location by default. The BAT entry
# point intentionally does not pass %~dp0 as a quoted argument because that
# path ends in a backslash and can be misparsed by Windows command-line quoting.
$derivedWorkspaceRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..'))
if ([string]::IsNullOrWhiteSpace($WorkspaceRoot)) {
    $WorkspaceRoot = $derivedWorkspaceRoot
} else {
    # Also tolerate a manually supplied path surrounded by literal quotes.
    $WorkspaceRoot = $WorkspaceRoot.Trim()
    if ($WorkspaceRoot.Length -ge 2 -and $WorkspaceRoot.StartsWith('"') -and $WorkspaceRoot.EndsWith('"')) {
        $WorkspaceRoot = $WorkspaceRoot.Substring(1, $WorkspaceRoot.Length - 2)
    }
    if ([string]::IsNullOrWhiteSpace($WorkspaceRoot)) {
        throw 'WorkspaceRoot was supplied but is empty after path normalisation.'
    }
    $WorkspaceRoot = [System.IO.Path]::GetFullPath($WorkspaceRoot)
}

$moduleRoot = Join-Path $WorkspaceRoot 'Launcher\Modules'
$logRoot = Join-Path $WorkspaceRoot 'Logs\Launcher'
$stateRoot = Join-Path $WorkspaceRoot 'Launcher\State'
foreach ($path in @($moduleRoot, $logRoot, $stateRoot)) {
    if (-not (Test-Path -LiteralPath $path -PathType Container)) {
        New-Item -ItemType Directory -Path $path -Force | Out-Null
    }
}

$script:LogFile = Join-Path $logRoot 'launcher.log'

function Write-LauncherLog {
    param([string]$Message)
    $line = '{0}  {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message
    try { Add-Content -LiteralPath $script:LogFile -Value $line -Encoding UTF8 } catch { }
}

function Test-PathInsideDirectory {
    param([string]$Parent, [string]$Candidate)
    $parentFull = [System.IO.Path]::GetFullPath($Parent).TrimEnd('\') + '\'
    $candidateFull = [System.IO.Path]::GetFullPath($Candidate)
    return $candidateFull.StartsWith($parentFull, [System.StringComparison]::OrdinalIgnoreCase)
}

function Get-DiscoveredModules {
    $items = @()
    if (-not (Test-Path -LiteralPath $moduleRoot -PathType Container)) { return $items }

    foreach ($folder in (Get-ChildItem -LiteralPath $moduleRoot -Directory -ErrorAction SilentlyContinue | Sort-Object Name)) {
        $manifestPath = Join-Path $folder.FullName 'module.json'
        if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) { continue }

        try {
            $manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
            $propertyNames = @($manifest.PSObject.Properties | ForEach-Object { $_.Name })

            # Optional manifest properties must be checked before access because
            # this launcher runs under StrictMode. Older modules may omit them.
            if (($propertyNames -contains 'Enabled') -and $manifest.Enabled -eq $false) { continue }

            $moduleId = ''
            $moduleName = ''
            $entryPoint = ''
            if ($propertyNames -contains 'Id') { $moduleId = [string]$manifest.Id }
            if ($propertyNames -contains 'Name') { $moduleName = [string]$manifest.Name }
            if ($propertyNames -contains 'EntryPoint') { $entryPoint = [string]$manifest.EntryPoint }

            if ([string]::IsNullOrWhiteSpace($moduleId) -or
                [string]::IsNullOrWhiteSpace($moduleName) -or
                [string]::IsNullOrWhiteSpace($entryPoint)) {
                throw 'Manifest requires Id, Name and EntryPoint.'
            }

            # This legacy workbench has its own v0.17.0 cooldown/nightly lifecycle.
            # Keep its files and evidence installed, but remove it from the current
            # launcher menu so users enter through the current Benchmark Campaigns module.
            if ([string]::Equals($moduleId,'standalone-model-benchmarks',[System.StringComparison]::OrdinalIgnoreCase)) {
                Write-LauncherLog 'Hidden legacy standalone benchmark workbench from the visible module menu; files preserved.'
                continue
            }

            $entryPath = [System.IO.Path]::GetFullPath((Join-Path $folder.FullName $entryPoint))
            if (-not (Test-PathInsideDirectory -Parent $folder.FullName -Candidate $entryPath)) {
                throw 'EntryPoint must remain inside its module folder.'
            }
            if (-not (Test-Path -LiteralPath $entryPath -PathType Leaf)) {
                throw ('EntryPoint not found: {0}' -f $entryPoint)
            }

            $requiredPaths = @()
            if (($propertyNames -contains 'RequiredPaths') -and $null -ne $manifest.RequiredPaths) {
                $requiredPaths = @($manifest.RequiredPaths)
            }
            $missing = @()
            foreach ($required in $requiredPaths) {
                if ([string]::IsNullOrWhiteSpace([string]$required)) { continue }
                $requiredPath = Join-Path $WorkspaceRoot ([string]$required)
                if (-not (Test-Path -LiteralPath $requiredPath)) { $missing += [string]$required }
            }

            $description = ''
            if (($propertyNames -contains 'Description') -and $null -ne $manifest.Description) {
                $description = [string]$manifest.Description
            }
            $order = 100
            if (($propertyNames -contains 'Order') -and $null -ne $manifest.Order) {
                $order = [int]$manifest.Order
            }

            $status = 'Ready'
            if ($missing.Count -gt 0) { $status = 'Needs setup: ' + ($missing -join ', ') }

            $items += [pscustomobject]@{
                Id = $moduleId
                Name = $moduleName
                Description = $description
                Order = $order
                Folder = $folder.FullName
                EntryPoint = $entryPath
                Status = $status
            }
        }
        catch {
            Write-LauncherLog ('Skipped invalid module {0}: {1}' -f $folder.Name, $_.Exception.Message)
            Write-Host ('[!] Module folder skipped: {0} ({1})' -f $folder.Name, $_.Exception.Message) -ForegroundColor Yellow
        }
    }
    return @($items | Sort-Object Order, Name)
}

function Show-WorkspaceSummary {
    $modelsPath = Join-Path $WorkspaceRoot 'Models\GGUF'
    $modelCount = 0
    if (Test-Path -LiteralPath $modelsPath -PathType Container) {
        $modelCount = @(Get-ChildItem -LiteralPath $modelsPath -Filter '*.gguf' -File -Recurse -ErrorAction SilentlyContinue | Where-Object { $_.BaseName -notmatch '^(?i)mmproj' }).Count
    }
    Write-Host ''
    Write-Host 'Workspace status' -ForegroundColor Cyan
    Write-Host ('  Root:   {0}' -f $WorkspaceRoot)
    Write-Host ('  Models: {0} GGUF file(s) detected under Models\GGUF' -f $modelCount)
    Write-Host ('  Logs:   {0}' -f $logRoot)
    Write-Host ''
}

# Recover an interrupted temporary processor-ceiling transaction before module discovery.
# The journal contains the exact original AC/DC indexes. No power setting is modified
# when no journal exists; failures are logged and remain visible during this session.
$script:PowerCeilingRecoveryWarning = ''
$powerCeilingEnginePath = Join-Path $WorkspaceRoot 'Launcher\Engine\Compute\TemporaryProcessorCeiling.ps1'
$powerCeilingJournalPath = Join-Path $WorkspaceRoot 'Launcher\State\TemporaryProcessorCeiling.json'
if ((Test-Path -LiteralPath $powerCeilingEnginePath -PathType Leaf) -and (Test-Path -LiteralPath $powerCeilingJournalPath -PathType Leaf)) {
    try {
        . $powerCeilingEnginePath
        $recoveryResult = Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $WorkspaceRoot
        Write-LauncherLog ('Temporary processor ceiling recovery: {0} | {1}' -f $recoveryResult.Status,$recoveryResult.Message)
    } catch {
        $script:PowerCeilingRecoveryWarning = $_.Exception.Message
        Write-LauncherLog ('WARNING: temporary processor ceiling recovery requires attention: {0}' -f $script:PowerCeilingRecoveryWarning)
        Write-Host ''
        Write-Host 'WARNING: LocalAI found an unfinished temporary processor-performance change.' -ForegroundColor Red
        Write-Host $script:PowerCeilingRecoveryWarning -ForegroundColor Yellow
        Write-Host 'The recovery journal has been preserved. No guessed power values were written.' -ForegroundColor Yellow
        [void](Read-Host 'Press Enter to continue to the launcher')
    }
}

Write-LauncherLog ('Launcher started. Workspace={0}' -f $WorkspaceRoot)

try {
    while ($true) {
        Clear-Host
        Write-Host '============================================================' -ForegroundColor DarkCyan
        Write-Host '                 LOCALAI ENVIRONMENT' -ForegroundColor Cyan
        Write-Host '============================================================' -ForegroundColor DarkCyan
        Write-Host ('Workspace: {0}' -f $WorkspaceRoot) -ForegroundColor DarkGray
        if (-not [string]::IsNullOrWhiteSpace($script:PowerCeilingRecoveryWarning)) { Write-Host 'POWER CEILING RECOVERY NEEDS ATTENTION. See launcher log and recovery journal.' -ForegroundColor Red }
        Write-Host ''

        $modules = @(Get-DiscoveredModules)
        if ($modules.Count -eq 0) {
            Write-Host 'No valid modules were discovered.' -ForegroundColor Yellow
            Write-Host ('Add a module folder containing module.json under: {0}' -f $moduleRoot) -ForegroundColor DarkGray
        } else {
            for ($i = 0; $i -lt $modules.Count; $i++) {
                $number = $i + 1
                $module = $modules[$i]
                Write-Host (' {0,2}. {1}' -f $number, $module.Name) -ForegroundColor White
                Write-Host ('     {0}' -f $module.Description) -ForegroundColor DarkGray
                $statusColor = 'Green'
                if ($module.Status -ne 'Ready') { $statusColor = 'Yellow' }
                Write-Host ('     Status: {0}' -f $module.Status) -ForegroundColor $statusColor
            }
        }

        Write-Host ''
        Write-Host '  I. Workspace summary'
        Write-Host '  R. Refresh module discovery'
        Write-Host '  0. Exit'
        Write-Host ''
        $choice = Read-Host 'Select an option'

        if ($choice -eq '0') { break }
        if ($choice -match '^(?i)r$') { continue }
        if ($choice -match '^(?i)i$') {
            Show-WorkspaceSummary
            [void](Read-Host 'Press Enter to return')
            continue
        }
        if ($choice -match '^\d+$') {
            $index = [int]$choice - 1
            if ($index -ge 0 -and $index -lt $modules.Count) {
                $selected = $modules[$index]
                Write-LauncherLog ('Selected module {0}' -f $selected.Id)
                try {
                    & $selected.EntryPoint -WorkspaceRoot $WorkspaceRoot -ModuleRoot $selected.Folder
                }
                catch {
                    Write-LauncherLog ('Module {0} failed: {1}' -f $selected.Id, $_.Exception.Message)
                    Write-Host ''
                    Write-Host ('Module error: {0}' -f $_.Exception.Message) -ForegroundColor Red
                    [void](Read-Host 'Press Enter to return to the main menu')
                }
                continue
            }
        }
        Write-Host 'Invalid selection.' -ForegroundColor Yellow
        Start-Sleep -Milliseconds 800
    }
}
catch {
    Write-LauncherLog ('Fatal launcher error: {0}' -f $_.Exception.Message)
    Write-Host ('Fatal launcher error: {0}' -f $_.Exception.Message) -ForegroundColor Red
    [void](Read-Host 'Press Enter to close')
    exit 1
}

Write-LauncherLog 'Launcher exited normally.'
