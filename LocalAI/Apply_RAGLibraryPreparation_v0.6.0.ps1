[CmdletBinding()]
param()
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$workspaceRoot=[System.IO.Path]::GetFullPath($PSScriptRoot)
$payloadRoot=Join-Path $workspaceRoot 'UpdatePayload'
if (-not (Test-Path -LiteralPath (Join-Path $workspaceRoot 'Config\Launcher.json') -PathType Leaf)) { throw 'LocalAI Launcher configuration was not found. Extract this update into the existing C:\LocalAI workspace root.' }
$launcherConfig=Get-Content -LiteralPath (Join-Path $workspaceRoot 'Config\Launcher.json') -Raw -Encoding UTF8 | ConvertFrom-Json
if ([string]::IsNullOrWhiteSpace([string]$launcherConfig.RagRoot)) { throw 'Config\Launcher.json does not contain a valid RagRoot setting.' }
$manifestPath=Join-Path $payloadRoot 'Launcher\Modules\RAGLibrary\module.json'
$manifest=Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ($manifest.Id -ne 'rag-library-preparation' -or $manifest.EntryPoint -ne 'run.ps1') { throw 'RAG module manifest validation failed.' }
$required=@('Config\RAG\RAGConfig.json','Config\RAG\SourceRegistry.json','Launcher\Engine\RAG\LibraryPrep.ps1','Launcher\Modules\RAGLibrary\run.ps1')
foreach ($relative in $required) { if (-not (Test-Path -LiteralPath (Join-Path $payloadRoot $relative) -PathType Leaf)) { throw ('Update payload is incomplete: {0}' -f $relative) } }
# Validate the JSON payload before copying.
foreach ($jsonFile in @(Get-ChildItem -LiteralPath (Join-Path $payloadRoot 'Config\RAG') -Filter '*.json' -File)) { Get-Content -LiteralPath $jsonFile.FullName -Raw -Encoding UTF8 | ConvertFrom-Json | Out-Null }
$stamp=Get-Date -Format 'yyyyMMdd-HHmmss'
$backupRoot=Join-Path $workspaceRoot ('Backups\RAGLibraryPreparation_v0.6.0\{0}' -f $stamp)
$files=@(Get-ChildItem -LiteralPath $payloadRoot -File -Recurse)
foreach ($file in $files) {
    $relative=$file.FullName.Substring($payloadRoot.TrimEnd('\').Length).TrimStart('\')
    $destination=Join-Path $workspaceRoot $relative
    $parent=Split-Path -Parent $destination
    if (-not (Test-Path -LiteralPath $parent -PathType Container)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
    if (Test-Path -LiteralPath $destination -PathType Leaf) {
        $backup=Join-Path $backupRoot $relative
        $backupParent=Split-Path -Parent $backup
        if (-not (Test-Path -LiteralPath $backupParent -PathType Container)) { New-Item -ItemType Directory -Path $backupParent -Force | Out-Null }
        Copy-Item -LiteralPath $destination -Destination $backup -Force
    }
    Copy-Item -LiteralPath $file.FullName -Destination $destination -Force
}
# Verify installed module dependencies and ensure the read-only source folder is not created or changed by installation.
foreach ($relative in @('Config\RAG\RAGConfig.json','Config\RAG\SourceRegistry.json','Launcher\Engine\RAG\LibraryPrep.ps1','Launcher\Modules\RAGLibrary\module.json','Launcher\Modules\RAGLibrary\run.ps1')) {
    if (-not (Test-Path -LiteralPath (Join-Path $workspaceRoot $relative) -PathType Leaf)) { throw ('Post-install verification failed: {0}' -f $relative) }
}
Write-Host 'LocalAI RAG Library Preparation v0.6.0 installed.' -ForegroundColor Green
Write-Host ('RagRoot from Launcher.json: {0}' -f $launcherConfig.RagRoot)
Write-Host 'Source root: library - read only (no source files are modified).'
Write-Host 'Generated working data will be created only when the module is first used:' -ForegroundColor Cyan
Write-Host (Join-Path ([string]$launcherConfig.RagRoot) '_LocalAI\LibraryPrep')
Write-Host ('Backup: {0}' -f $backupRoot)
Write-Host 'Restart Start_LocalAI.bat and select RAG Library Preparation.' -ForegroundColor Cyan
