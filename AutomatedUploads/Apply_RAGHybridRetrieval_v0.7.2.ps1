[CmdletBinding()]
param()
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$workspaceRoot=[System.IO.Path]::GetFullPath($PSScriptRoot)
$payloadRoot=Join-Path $workspaceRoot 'UpdatePayload'
$launcherConfigPath=Join-Path $workspaceRoot 'Config\Launcher.json'
$indexConfigPath=Join-Path $workspaceRoot 'Config\RAG\EmbeddingIndex.json'
if (-not (Test-Path -LiteralPath $launcherConfigPath -PathType Leaf)) { throw 'LocalAI Launcher configuration not found. Extract into C:\LocalAI.' }
if (-not (Test-Path -LiteralPath (Join-Path $workspaceRoot 'Config\RAG\RAGConfig.json') -PathType Leaf)) { throw 'RAG Library Preparation v0.6.1 or later is required.' }
$required=@(
 'Config\RAG\EmbeddingIndex.json',
 'Launcher\Engine\RAG\EmbeddingIndex.py',
 'Launcher\Modules\RAGEmbedding\run.ps1',
 'Launcher\Modules\RAGEmbedding\module.json',
 'Documentation\RAG_HYBRID_RETRIEVAL_v0.7.2.txt'
)
foreach ($relative in $required) { $p=Join-Path $payloadRoot $relative; if (-not (Test-Path -LiteralPath $p -PathType Leaf)) { throw ('Missing required update file: {0}' -f $relative) } }
$engineText=Get-Content -LiteralPath (Join-Path $payloadRoot 'Launcher\Engine\RAG\EmbeddingIndex.py') -Raw -Encoding UTF8
$moduleText=Get-Content -LiteralPath (Join-Path $payloadRoot 'Launcher\Modules\RAGEmbedding\run.ps1') -Raw -Encoding UTF8
$manifest=Get-Content -LiteralPath (Join-Path $payloadRoot 'Launcher\Modules\RAGEmbedding\module.json') -Raw -Encoding UTF8 | ConvertFrom-Json
if ($engineText -notmatch 'def hybrid_search' -or $engineText -notmatch 'def rebuild_lexical_index' -or $engineText -notmatch 'chunks_fts' -or $engineText -notmatch 'InterBatchDelayMs' -or $moduleText -notmatch 'Hybrid search' -or $manifest.Id -ne 'rag-embedding-index') { throw 'Update validation failed: hybrid retrieval, FTS5 or CPU controls are missing.' }
$stamp=Get-Date -Format 'yyyyMMdd-HHmmss-fff'
$backupRoot=Join-Path $workspaceRoot ('Backups\RAGHybridRetrieval_v0.7.2\{0}' -f $stamp)
$install=@(
 'Launcher\Engine\RAG\EmbeddingIndex.py',
 'Launcher\Modules\RAGEmbedding\run.ps1',
 'Launcher\Modules\RAGEmbedding\module.json',
 'Documentation\RAG_HYBRID_RETRIEVAL_v0.7.2.txt'
)
foreach ($relative in $install) {
 $source=Join-Path $payloadRoot $relative; $dest=Join-Path $workspaceRoot $relative
 if (Test-Path -LiteralPath $dest -PathType Leaf) { $backup=Join-Path $backupRoot $relative; $bp=Split-Path -Parent $backup; if (-not (Test-Path -LiteralPath $bp -PathType Container)) { New-Item -ItemType Directory -Path $bp -Force | Out-Null }; Copy-Item -LiteralPath $dest -Destination $backup -Force }
 $dp=Split-Path -Parent $dest; if (-not (Test-Path -LiteralPath $dp -PathType Container)) { New-Item -ItemType Directory -Path $dp -Force | Out-Null }; Copy-Item -LiteralPath $source -Destination $dest -Force
}
$defaults=Get-Content -LiteralPath (Join-Path $payloadRoot 'Config\RAG\EmbeddingIndex.json') -Raw -Encoding UTF8 | ConvertFrom-Json
if (Test-Path -LiteralPath $indexConfigPath -PathType Leaf) {
 $existing=Get-Content -LiteralPath $indexConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
 $names=@($existing.PSObject.Properties | ForEach-Object {$_.Name})
 foreach ($prop in $defaults.PSObject.Properties) { if ($names -notcontains $prop.Name) { $existing | Add-Member -MemberType NoteProperty -Name $prop.Name -Value $prop.Value } }
 # If the value is still the v0.7.1 default, reduce it from four to two CPU threads.
 # Preserve deliberate user overrides (especially 1 thread).
 $torchThreadsProperty=$existing.PSObject.Properties['TorchThreads']
 if ($null -eq $torchThreadsProperty) { $existing | Add-Member -MemberType NoteProperty -Name 'TorchThreads' -Value 2 } elseif ([int]$torchThreadsProperty.Value -eq 4) { $existing.TorchThreads=2 }
 if ($existing.PSObject.Properties['SchemaVersion']) { $existing.SchemaVersion=3 }
 $cfgBackup=Join-Path $backupRoot 'Config\RAG\EmbeddingIndex.json'; $cfgParent=Split-Path -Parent $cfgBackup; if (-not (Test-Path -LiteralPath $cfgParent -PathType Container)) { New-Item -ItemType Directory -Path $cfgParent -Force | Out-Null }; Copy-Item -LiteralPath $indexConfigPath -Destination $cfgBackup -Force
 $json=ConvertTo-Json -InputObject $existing -Depth 30; $utf8=New-Object System.Text.UTF8Encoding($false); [System.IO.File]::WriteAllText($indexConfigPath,$json+[Environment]::NewLine,$utf8)
} else { $p=Split-Path -Parent $indexConfigPath; if (-not (Test-Path -LiteralPath $p -PathType Container)) { New-Item -ItemType Directory -Path $p -Force | Out-Null }; Copy-Item -LiteralPath (Join-Path $payloadRoot 'Config\RAG\EmbeddingIndex.json') -Destination $indexConfigPath -Force }
Write-Host ''
Write-Host 'LocalAI RAG Hybrid Retrieval v0.7.2 installed.' -ForegroundColor Green
Write-Host 'Existing dense vectors, model path, Python path and RagRoot were preserved.' -ForegroundColor Cyan
Write-Host 'CPU thread default reduced from 4 to 2 only when the old default was unchanged; inter-batch yield defaults to 150 ms.' -ForegroundColor Cyan
Write-Host 'Next: RAG Embedding and Indexing > option 8 (build lexical FTS5 index), then option 3 (hybrid search).' -ForegroundColor Cyan
if (Test-Path -LiteralPath $backupRoot -PathType Container) { Write-Host ('Backup: {0}' -f $backupRoot) }
