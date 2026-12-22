[CmdletBinding()]
param()
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$workspaceRoot = [System.IO.Path]::GetFullPath($PSScriptRoot)
$payloadRoot = Join-Path $workspaceRoot 'UpdatePayload'
$launcherConfigPath = Join-Path $workspaceRoot 'Config\Launcher.json'
if (-not (Test-Path -LiteralPath $launcherConfigPath -PathType Leaf)) {
    throw 'LocalAI Launcher configuration was not found. Extract this update into the existing C:\LocalAI workspace root.'
}
if (-not (Test-Path -LiteralPath (Join-Path $workspaceRoot 'Config\RAG\RAGConfig.json') -PathType Leaf)) {
    throw 'RAG configuration was not found. Install RAG Library Preparation v0.6.0 before applying this hotfix.'
}
$required = @(
    'Launcher\Engine\RAG\LibraryPrep.ps1',
    'Launcher\Modules\RAGLibrary\run.ps1'
)
foreach ($relative in $required) {
    if (-not (Test-Path -LiteralPath (Join-Path $payloadRoot $relative) -PathType Leaf)) {
        throw ('Update payload is incomplete: {0}' -f $relative)
    }
}
$engineText = Get-Content -LiteralPath (Join-Path $payloadRoot $required[0]) -Raw -Encoding UTF8
$moduleText = Get-Content -LiteralPath (Join-Path $payloadRoot $required[1]) -Raw -Encoding UTF8
if ($engineText -notmatch 'function Resolve-LAIRagSelectionPath' -or
    $engineText -notmatch 'function Reset-LAIRagWorkingDataAndRescan' -or
    $moduleText -notmatch '7\. Reset generated preparation data') {
    throw 'Hotfix validation failed: expected path handling and reset/rescan functions were not found.'
}
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
$backupRoot = Join-Path $workspaceRoot ('Backups\RAGLibraryPreparation_v0.6.1\{0}' -f $stamp)
foreach ($relative in $required) {
    $destination = Join-Path $workspaceRoot $relative
    if (-not (Test-Path -LiteralPath $destination -PathType Leaf)) {
        throw ('Expected installed file was not found: {0}' -f $destination)
    }
    $backup = Join-Path $backupRoot $relative
    $backupParent = Split-Path -Parent $backup
    if (-not (Test-Path -LiteralPath $backupParent -PathType Container)) {
        New-Item -ItemType Directory -Path $backupParent -Force | Out-Null
    }
    Copy-Item -LiteralPath $destination -Destination $backup -Force
}
foreach ($relative in $required) {
    $source = Join-Path $payloadRoot $relative
    $destination = Join-Path $workspaceRoot $relative
    Copy-Item -LiteralPath $source -Destination $destination -Force
}
foreach ($relative in $required) {
    if (-not (Test-Path -LiteralPath (Join-Path $workspaceRoot $relative) -PathType Leaf)) {
        throw ('Post-install verification failed: {0}' -f $relative)
    }
}
Write-Host 'LocalAI RAG Library Preparation v0.6.1 hotfix installed.' -ForegroundColor Green
Write-Host 'Updated: absolute/relative path handling, retry prompt, reset-and-rescan with backup.'
Write-Host ('Backup: {0}' -f $backupRoot)
Write-Host 'Your RAG configuration and source library were not replaced or modified.' -ForegroundColor Cyan
Write-Host 'Restart Start_LocalAI.bat and select RAG Library Preparation.' -ForegroundColor Cyan
