[CmdletBinding()]
param()
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$workspaceRoot = [System.IO.Path]::GetFullPath($PSScriptRoot)
$payloadRoot = Join-Path $workspaceRoot 'UpdatePayload'
$launcherConfigPath = Join-Path $workspaceRoot 'Config\Launcher.json'
$ragConfigPath = Join-Path $workspaceRoot 'Config\RAG\RAGConfig.json'
if (-not (Test-Path -LiteralPath $launcherConfigPath -PathType Leaf)) { throw 'LocalAI Launcher configuration was not found. Extract this update into the existing C:\LocalAI workspace root.' }
if (-not (Test-Path -LiteralPath $ragConfigPath -PathType Leaf)) { throw 'RAG Library Preparation v0.6.0 or later must be installed before this update.' }
$launcher = Get-Content -LiteralPath $launcherConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
$rag = Get-Content -LiteralPath $ragConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
$ragRoot = [System.IO.Path]::GetFullPath([string]$launcher.RagRoot)
if (-not (Test-Path -LiteralPath $ragRoot -PathType Container)) { throw ('Configured RagRoot does not exist: {0}' -f $ragRoot) }
$required = @(
    'Launcher\Engine\RAG\EmbeddingIndex.py',
    'Launcher\Modules\RAGEmbedding\run.ps1',
    'Launcher\Modules\RAGEmbedding\module.json',
    'Documentation\RAG_EMBEDDING_INDEX_v0.7.0.txt'
)
foreach ($relative in $required) {
    if (-not (Test-Path -LiteralPath (Join-Path $payloadRoot $relative) -PathType Leaf)) { throw ('Update payload is incomplete: {0}' -f $relative) }
}
$engineText = Get-Content -LiteralPath (Join-Path $payloadRoot $required[0]) -Raw -Encoding UTF8
$moduleText = Get-Content -LiteralPath (Join-Path $payloadRoot $required[1]) -Raw -Encoding UTF8
$manifest = Get-Content -LiteralPath (Join-Path $payloadRoot $required[2]) -Raw -Encoding UTF8 | ConvertFrom-Json
if ($engineText -notmatch 'def index_library' -or $engineText -notmatch 'normalize_embeddings=True' -or
    $engineText -notmatch 'model_fingerprint' -or $moduleText -notmatch 'Generate or update dense vector index' -or
    $manifest.Id -ne 'rag-embedding-index' -or $manifest.RequiredPaths.Count -lt 3) {
    throw 'Update validation failed: expected embedding index engine, local model fingerprint checks, and module manifest were not found.'
}
$configRelative = 'Config\RAG\EmbeddingIndex.json'
$configDestination = Join-Path $workspaceRoot $configRelative
if (-not (Test-Path -LiteralPath (Join-Path $payloadRoot $configRelative) -PathType Leaf)) { throw 'Default EmbeddingIndex.json is missing from the update payload.' }
if (-not (Test-Path -LiteralPath $configDestination -PathType Leaf)) {
    $cfg = Get-Content -LiteralPath (Join-Path $payloadRoot $configRelative) -Raw -Encoding UTF8 | ConvertFrom-Json
    if (-not [System.IO.Path]::IsPathRooted([string]$cfg.ModelPath)) { throw 'Default model path must be absolute.' }
}
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
$backupRoot = Join-Path $workspaceRoot ('Backups\RAGEmbeddingIndex_v0.7.0\{0}' -f $stamp)
$installFiles = @($required) + @('Config\RAG\EmbeddingIndex.json')
foreach ($relative in $installFiles) {
    $destination = Join-Path $workspaceRoot $relative
    $source = Join-Path $payloadRoot $relative
    if (-not (Test-Path -LiteralPath $source -PathType Leaf)) { throw ('Missing source file: {0}' -f $relative) }
    if ($relative -eq $configRelative -and (Test-Path -LiteralPath $destination -PathType Leaf)) {
        Write-Host 'Preserving existing Config\RAG\EmbeddingIndex.json.' -ForegroundColor Yellow
        continue
    }
    if (Test-Path -LiteralPath $destination -PathType Leaf) {
        $backup = Join-Path $backupRoot $relative
        $backupParent = Split-Path -Parent $backup
        if (-not (Test-Path -LiteralPath $backupParent -PathType Container)) { New-Item -ItemType Directory -Path $backupParent -Force | Out-Null }
        Copy-Item -LiteralPath $destination -Destination $backup -Force
    }
    $destinationParent = Split-Path -Parent $destination
    if (-not (Test-Path -LiteralPath $destinationParent -PathType Container)) { New-Item -ItemType Directory -Path $destinationParent -Force | Out-Null }
    Copy-Item -LiteralPath $source -Destination $destination -Force
}
$installedModule = Get-Content -LiteralPath (Join-Path $workspaceRoot 'Launcher\Modules\RAGEmbedding\module.json') -Raw -Encoding UTF8 | ConvertFrom-Json
if ($installedModule.Id -ne 'rag-embedding-index') { throw 'Post-install module manifest verification failed.' }
Write-Host ''
Write-Host 'LocalAI RAG Embedding and Indexing v0.7.0 installed.' -ForegroundColor Green
Write-Host ('RAG root: {0}' -f $ragRoot)
Write-Host 'The existing embedding configuration, if present, was preserved.'
if (Test-Path -LiteralPath $backupRoot -PathType Container) { Write-Host ('Backup: {0}' -f $backupRoot) }
Write-Host 'No source files were modified and no Python packages were installed.' -ForegroundColor Cyan
Write-Host 'Restart Start_LocalAI.bat and select RAG Embedding and Indexing.' -ForegroundColor Cyan
