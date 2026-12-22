[CmdletBinding()]
param()
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$workspaceRoot = [System.IO.Path]::GetFullPath($PSScriptRoot)
$payloadRoot = Join-Path $workspaceRoot 'UpdatePayload'
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$backupRoot = Join-Path $workspaceRoot ('Backups\RuntimeManager_v0.4.0\{0}' -f $stamp)
$requiredWorkspaceFiles = @(
    'Start_LocalAI.bat',
    'Config\Launcher.json',
    'Launcher\Core\Launcher.ps1',
    'Launcher\Modules\KoboldCpp\run.ps1'
)
Write-Host 'LocalAI Model Runtime Manager v0.4.0' -ForegroundColor Cyan
Write-Host ('Workspace: {0}' -f $workspaceRoot)
foreach ($relative in $requiredWorkspaceFiles) {
    if (-not (Test-Path -LiteralPath (Join-Path $workspaceRoot $relative) -PathType Leaf)) {
        throw ('Required existing workspace file not found: {0}. Extract this update into C:\LocalAI.' -f $relative)
    }
}
if (-not (Test-Path -LiteralPath $payloadRoot -PathType Container)) { throw 'UpdatePayload is missing. Extract the complete ZIP before running this installer.' }
$koboldModulePath = Join-Path $workspaceRoot 'Launcher\Modules\KoboldCpp\run.ps1'
$koboldModuleText = Get-Content -LiteralPath $koboldModulePath -Raw -Encoding UTF8
if ($koboldModuleText -notmatch '\[switch\]\s*\$CoordinatorMode') {
    throw 'The installed KoboldCpp module does not support CoordinatorMode. This update requires the working Chat Environment v0.2.0 module update and v0.2.1 discovery hotfix.'
}
$manifestPath = Join-Path $payloadRoot 'Launcher\Modules\RuntimeManager\module.json'
$manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
foreach ($field in @('Id','Name','Description','EntryPoint','Enabled','Order','RequiredPaths')) {
    if (-not ($manifest.PSObject.Properties.Name -contains $field)) { throw ('Runtime Manager manifest is missing field: {0}' -f $field) }
}
if ([string]$manifest.Id -ne 'runtime-manager' -or [string]$manifest.EntryPoint -ne 'run.ps1') { throw 'Runtime Manager module manifest identity is invalid.' }

New-Item -ItemType Directory -Path $backupRoot -Force | Out-Null
$files = @(Get-ChildItem -LiteralPath $payloadRoot -File -Recurse)
if ($files.Count -lt 3) { throw 'UpdatePayload contains too few files.' }
foreach ($file in $files) {
    $relative = $file.FullName.Substring($payloadRoot.Length).TrimStart('\')
    $destination = [System.IO.Path]::GetFullPath((Join-Path $workspaceRoot $relative))
    $prefix = $workspaceRoot.TrimEnd('\') + '\'
    if (-not $destination.StartsWith($prefix, [System.StringComparison]::OrdinalIgnoreCase)) { throw ('Unsafe update path rejected: {0}' -f $relative) }
    $directory = Split-Path -Parent $destination
    if (-not (Test-Path -LiteralPath $directory -PathType Container)) { New-Item -ItemType Directory -Path $directory -Force | Out-Null }
    if (Test-Path -LiteralPath $destination -PathType Leaf) {
        $backup = Join-Path $backupRoot $relative
        $backupDirectory = Split-Path -Parent $backup
        if (-not (Test-Path -LiteralPath $backupDirectory -PathType Container)) { New-Item -ItemType Directory -Path $backupDirectory -Force | Out-Null }
        Copy-Item -LiteralPath $destination -Destination $backup -Force
        Write-Host ('Backed up: {0}' -f $relative) -ForegroundColor DarkGray
    }
    Copy-Item -LiteralPath $file.FullName -Destination $destination -Force
    Write-Host ('Installed: {0}' -f $relative) -ForegroundColor Green
}

$installedManifest = Get-Content -LiteralPath (Join-Path $workspaceRoot 'Launcher\Modules\RuntimeManager\module.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$installedScript = Join-Path $workspaceRoot 'Launcher\Modules\RuntimeManager\run.ps1'
if ([string]$installedManifest.Id -ne 'runtime-manager' -or -not (Test-Path -LiteralPath $installedScript -PathType Leaf)) { throw 'Post-install verification failed: Runtime Manager module files are incomplete.' }
$runtimeConfig = Get-Content -LiteralPath (Join-Path $workspaceRoot 'Config\RuntimeManager.json') -Raw -Encoding UTF8 | ConvertFrom-Json
if ([int]$runtimeConfig.SchemaVersion -ne 1) { throw 'RuntimeManager.json schema validation failed.' }
foreach ($relative in @($installedManifest.RequiredPaths)) {
    if (-not (Test-Path -LiteralPath (Join-Path $workspaceRoot ([string]$relative)))) { throw ('Runtime Manager dependency missing after installation: {0}' -f $relative) }
}
Write-Host ''
Write-Host 'Runtime Manager v0.4.0 installed. Module manifest and configuration checks passed.' -ForegroundColor Green
Write-Host ('Backup folder: {0}' -f $backupRoot) -ForegroundColor DarkGray
Write-Host 'Restart Start_LocalAI.bat. The new module should appear as Model Runtime Manager.' -ForegroundColor Cyan
Write-Host 'No model files, model launch profiles, generation profiles, Open WebUI configuration, or RAG files were changed.' -ForegroundColor DarkGray
