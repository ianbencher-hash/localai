[CmdletBinding()]
param()

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$workspaceRoot = [System.IO.Path]::GetFullPath($PSScriptRoot)
$payloadRoot = Join-Path $PSScriptRoot 'UpdatePayload'
$backupStamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$backupRoot = Join-Path $workspaceRoot ('Backups\ChatEnvironment_v0.2.1_Hotfix\{0}' -f $backupStamp)
$relativeFiles = @(
    'Launcher\Core\Launcher.ps1',
    'Launcher\Modules\ChatEnvironment\module.json'
)

try {
    if (-not (Test-Path -LiteralPath (Join-Path $workspaceRoot 'Start_LocalAI.bat') -PathType Leaf) -or
        -not (Test-Path -LiteralPath (Join-Path $workspaceRoot 'Launcher\Core\Launcher.ps1') -PathType Leaf)) {
        throw 'This does not look like the LocalAI workspace root. Extract the hotfix directly into C:\LocalAI and run it there.'
    }
    foreach ($relative in $relativeFiles) {
        $source = Join-Path $payloadRoot $relative
        if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
            throw ('Hotfix payload file is missing: {0}' -f $relative)
        }
    }
    $manifestPath = Join-Path $payloadRoot 'Launcher\Modules\ChatEnvironment\module.json'
    $manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
    if (-not ($manifest.PSObject.Properties.Name -contains 'RequiredPaths')) {
        throw 'Hotfix manifest validation failed: RequiredPaths is missing.'
    }
    if ($manifest.Id -ne 'chat-environment' -or $manifest.EntryPoint -ne 'run.ps1') {
        throw 'Hotfix manifest validation failed: unexpected module identity or entry point.'
    }

    New-Item -ItemType Directory -Path $backupRoot -Force | Out-Null
    foreach ($relative in $relativeFiles) {
        $source = Join-Path $payloadRoot $relative
        $destination = Join-Path $workspaceRoot $relative
        $destinationDirectory = Split-Path -Parent $destination
        if (-not (Test-Path -LiteralPath $destinationDirectory -PathType Container)) {
            New-Item -ItemType Directory -Path $destinationDirectory -Force | Out-Null
        }
        if (Test-Path -LiteralPath $destination -PathType Leaf) {
            $backup = Join-Path $backupRoot $relative
            New-Item -ItemType Directory -Path (Split-Path -Parent $backup) -Force | Out-Null
            Copy-Item -LiteralPath $destination -Destination $backup -Force
        }
        Copy-Item -LiteralPath $source -Destination $destination -Force
        Write-Host ('Updated: {0}' -f $relative) -ForegroundColor Green
    }

    # Verify the installed module manifest is valid JSON and advertises all
    # fields used by the current launcher discovery logic.
    $installedManifestPath = Join-Path $workspaceRoot 'Launcher\Modules\ChatEnvironment\module.json'
    $installedManifest = Get-Content -LiteralPath $installedManifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($requiredField in @('Id','Name','Description','EntryPoint','Enabled','Order','RequiredPaths')) {
        if (-not ($installedManifest.PSObject.Properties.Name -contains $requiredField)) {
            throw ('Installed ChatEnvironment manifest is missing field: {0}' -f $requiredField)
        }
    }

    Write-Host ''
    Write-Host 'LocalAI Chat Environment hotfix v0.2.1 applied successfully.' -ForegroundColor Green
    Write-Host ('Backup: {0}' -f $backupRoot) -ForegroundColor DarkGray
    Write-Host 'Close and restart Start_LocalAI.bat. The Local Chat Environment module should now appear.' -ForegroundColor Cyan
    exit 0
} catch {
    Write-Host ('Hotfix failed: {0}' -f $_.Exception.Message) -ForegroundColor Red
    Write-Host 'Review the backup folder before retrying.' -ForegroundColor Yellow
    exit 1
}
