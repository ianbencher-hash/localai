[CmdletBinding()]
param()
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$workspaceRoot = [System.IO.Path]::GetFullPath($PSScriptRoot)
$payloadRoot = Join-Path $workspaceRoot 'UpdatePayload'
$launcherConfigPath = Join-Path $workspaceRoot 'Config\Launcher.json'
$ragConfigPath = Join-Path $workspaceRoot 'Config\RAG\RAGConfig.json'
$indexConfigPath = Join-Path $workspaceRoot 'Config\RAG\EmbeddingIndex.json'

if (-not (Test-Path -LiteralPath $launcherConfigPath -PathType Leaf)) { throw 'LocalAI Launcher configuration was not found. Extract this update into the existing C:\LocalAI workspace root.' }
if (-not (Test-Path -LiteralPath $ragConfigPath -PathType Leaf)) { throw 'RAG Library Preparation v0.6.1 or later must be installed first.' }
$launcher = Get-Content -LiteralPath $launcherConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
$rag = Get-Content -LiteralPath $ragConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
$ragRoot = [System.IO.Path]::GetFullPath([string]$launcher.RagRoot)
if (-not (Test-Path -LiteralPath $ragRoot -PathType Container)) { throw ('Configured RagRoot does not exist: {0}' -f $ragRoot) }

# Validate exact required relative paths. Documentation, old leftovers and unrelated
# files in UpdatePayload are intentionally ignored.
$required = @(
    'Config\RAG\EmbeddingIndex.json',
    'Launcher\Engine\RAG\EmbeddingIndex.py',
    'Launcher\Modules\RAGEmbedding\run.ps1',
    'Launcher\Modules\RAGEmbedding\module.json',
    'Documentation\RAG_EMBEDDING_INDEX_v0.7.1.txt'
)
foreach ($relative in $required) {
    $source = Join-Path $payloadRoot $relative
    if (-not (Test-Path -LiteralPath $source -PathType Leaf)) { throw ('Update payload is missing required file: {0}' -f $relative) }
}

$engineText = Get-Content -LiteralPath (Join-Path $payloadRoot 'Launcher\Engine\RAG\EmbeddingIndex.py') -Raw -Encoding UTF8
$moduleText = Get-Content -LiteralPath (Join-Path $payloadRoot 'Launcher\Modules\RAGEmbedding\run.ps1') -Raw -Encoding UTF8
$manifest = Get-Content -LiteralPath (Join-Path $payloadRoot 'Launcher\Modules\RAGEmbedding\module.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$manifestProperties = @($manifest.PSObject.Properties | ForEach-Object { $_.Name })
if ($engineText -notmatch 'def check_memory_headroom' -or $engineText -notmatch 'ExpectedModelWeightsSha256' -or
    $engineText -notmatch 'sentencepiece.bpe.model' -or $moduleText -notmatch 'Show diagnostics' -or
    $manifest.Id -ne 'rag-embedding-index' -or $manifestProperties -notcontains 'RequiredPaths') {
    throw 'Update validation failed: expected BGE-M3 file verification, memory preflight and RAG module integration were not found.'
}

$stamp = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
$backupRoot = Join-Path $workspaceRoot ('Backups\RAGEmbeddingIndex_v0.7.1\{0}' -f $stamp)
$installFiles = @(
    'Launcher\Engine\RAG\EmbeddingIndex.py',
    'Launcher\Modules\RAGEmbedding\run.ps1',
    'Launcher\Modules\RAGEmbedding\module.json',
    'Documentation\RAG_EMBEDDING_INDEX_v0.7.1.txt'
)
foreach ($relative in $installFiles) {
    $destination = Join-Path $workspaceRoot $relative
    $source = Join-Path $payloadRoot $relative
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

# Merge new safety defaults into the existing user config. Preserve ModelPath,
# IndexDirectory, PythonExecutable and all other explicit user settings.
$defaultConfigPath = Join-Path $payloadRoot 'Config\RAG\EmbeddingIndex.json'
$defaults = Get-Content -LiteralPath $defaultConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
if (Test-Path -LiteralPath $indexConfigPath -PathType Leaf) {
    $existing = Get-Content -LiteralPath $indexConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $existingNames = @($existing.PSObject.Properties | ForEach-Object { $_.Name })
    foreach ($property in $defaults.PSObject.Properties) {
        if ($existingNames -notcontains $property.Name) {
            $existing | Add-Member -MemberType NoteProperty -Name $property.Name -Value $property.Value
        }
    }
    # Migrate the schema marker, but do not overwrite existing values.
    if ($existing.PSObject.Properties['SchemaVersion']) { $existing.SchemaVersion = 2 }
    $configBackup = Join-Path $backupRoot 'Config\RAG\EmbeddingIndex.json'
    $configBackupParent = Split-Path -Parent $configBackup
    if (-not (Test-Path -LiteralPath $configBackupParent -PathType Container)) { New-Item -ItemType Directory -Path $configBackupParent -Force | Out-Null }
    Copy-Item -LiteralPath $indexConfigPath -Destination $configBackup -Force
    $json = ConvertTo-Json -InputObject $existing -Depth 20
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($indexConfigPath, $json + [Environment]::NewLine, $utf8NoBom)
} else {
    $configParent = Split-Path -Parent $indexConfigPath
    if (-not (Test-Path -LiteralPath $configParent -PathType Container)) { New-Item -ItemType Directory -Path $configParent -Force | Out-Null }
    Copy-Item -LiteralPath $defaultConfigPath -Destination $indexConfigPath -Force
}

$installedManifestPath = Join-Path $workspaceRoot 'Launcher\Modules\RAGEmbedding\module.json'
$installedManifest = Get-Content -LiteralPath $installedManifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ($installedManifest.Id -ne 'rag-embedding-index') { throw 'Post-install module manifest verification failed.' }
Write-Host ''
Write-Host 'LocalAI RAG Embedding and Indexing v0.7.1 installed.' -ForegroundColor Green
Write-Host ('RAG root: {0}' -f $ragRoot)
Write-Host 'Existing model path, index path and Python selection were preserved.' -ForegroundColor Cyan
Write-Host 'New safety defaults were added only where absent.' -ForegroundColor Cyan
if (Test-Path -LiteralPath $backupRoot -PathType Container) { Write-Host ('Backup: {0}' -f $backupRoot) }
Write-Host 'No source files were modified and no Python packages were installed.' -ForegroundColor Cyan
Write-Host 'Restart Start_LocalAI.bat and select RAG Embedding and Indexing.' -ForegroundColor Cyan
