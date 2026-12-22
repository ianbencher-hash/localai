[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$WorkspaceRoot,
    [Parameter(Mandatory=$true)][string]$ModuleRoot
)
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

function Read-LAIRagEmbeddingJson {
    param([Parameter(Mandatory=$true)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw ('Required configuration not found: {0}' -f $Path) }
    try { return (Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json) }
    catch { throw ('Invalid JSON in {0}: {1}' -f $Path,$_.Exception.Message) }
}

$ragConfigPath = Join-Path $WorkspaceRoot 'Config\RAG\RAGConfig.json'
$indexConfigPath = Join-Path $WorkspaceRoot 'Config\RAG\EmbeddingIndex.json'
$launcherConfigPath = Join-Path $WorkspaceRoot 'Config\Launcher.json'
$enginePath = Join-Path $WorkspaceRoot 'Launcher\Engine\RAG\EmbeddingIndex.py'
$ragConfig = Read-LAIRagEmbeddingJson -Path $ragConfigPath
$indexConfig = Read-LAIRagEmbeddingJson -Path $indexConfigPath
$launcherConfig = Read-LAIRagEmbeddingJson -Path $launcherConfigPath
if (-not (Test-Path -LiteralPath $enginePath -PathType Leaf)) { throw ('Embedding engine not found: {0}' -f $enginePath) }
$ragRoot = [System.IO.Path]::GetFullPath([string]$launcherConfig.RagRoot)
$workingRoot = [System.IO.Path]::GetFullPath((Join-Path $ragRoot ([string]$ragConfig.WorkingFolderName)))
$indexDirectory = [System.IO.Path]::GetFullPath((Join-Path $workingRoot ([string]$indexConfig.IndexDirectory)))
$pythonPath = [string]$indexConfig.PythonExecutable
if ([string]::IsNullOrWhiteSpace($pythonPath)) {
    if ([string]::IsNullOrWhiteSpace($env:APPDATA)) { throw 'APPDATA is not available and PythonExecutable is not configured.' }
    $pythonPath = Join-Path $env:APPDATA 'open-webui\python\python.exe'
} else {
    $pythonPath = [Environment]::ExpandEnvironmentVariables($pythonPath)
}
$pythonPath = [System.IO.Path]::GetFullPath($pythonPath)
if (-not (Test-Path -LiteralPath $pythonPath -PathType Leaf)) {
    throw ('Python runtime not found: {0}. Edit Config\RAG\EmbeddingIndex.json and set PythonExecutable to the installed Open WebUI python.exe.' -f $pythonPath)
}

function Invoke-LAIRagEmbeddingCommand {
    param([Parameter(Mandatory=$true)][string]$Command,[string]$Query='',[int]$TopK=6,[string]$OutputJsonPath='')
    $arguments = @(
        $enginePath, $Command,
        '--rag-config', $ragConfigPath,
        '--index-config', $indexConfigPath,
        '--rag-root', $ragRoot
    )
    if ($Command -in @('search','hybrid-search')) {
        $arguments += @('--query', $Query, '--top-k', [string]$TopK)
        if (-not [string]::IsNullOrWhiteSpace($OutputJsonPath)) { $arguments += @('--output-json',$OutputJsonPath) }
    }
    Write-Host ''
    Write-Host ('Python: {0}' -f $pythonPath) -ForegroundColor DarkGray
    Write-Host ('Command: {0}' -f $Command) -ForegroundColor DarkGray
    & $pythonPath @arguments
    $exitCode = $LASTEXITCODE
    if ($exitCode -ne 0) { throw ('Embedding engine returned exit code {0}. See the error above and Logs\RAG.' -f $exitCode) }
}

while ($true) {
    Clear-Host
    Write-Host '============================================================' -ForegroundColor DarkCyan
    Write-Host '              RAG EMBEDDING AND INDEXING' -ForegroundColor Cyan
    Write-Host '============================================================' -ForegroundColor DarkCyan
    Write-Host ('Workspace:     {0}' -f $WorkspaceRoot) -ForegroundColor DarkGray
    Write-Host ('Prepared data: {0}' -f (Join-Path $workingRoot 'Documents\documents.json')) -ForegroundColor DarkGray
    Write-Host ('Embedding:     {0}' -f [string]$indexConfig.ModelId) -ForegroundColor DarkGray
    Write-Host ('Model path:    {0}' -f [string]$indexConfig.ModelPath) -ForegroundColor DarkGray
    Write-Host ('Index:         {0}' -f $indexDirectory) -ForegroundColor DarkGray
    Write-Host ''
    Write-Host '  1. Verify local BGE-M3 model and Python runtime'
    Write-Host '  2. Generate or update dense vector index'
    Write-Host '  3. Hybrid search (BGE-M3 dense + lexical FTS5)' 
    Write-Host '  4. Show embedding index status'
    Write-Host '  5. Open embedding index folder'
    Write-Host '  6. Edit embedding configuration'
    Write-Host '  7. Show diagnostics (RAM, Python packages and model files)'
    Write-Host '  8. Build / rebuild lexical FTS5 index (no embedding model load)'
    Write-Host '  9. Dense-only search (BGE-M3)'
    Write-Host '  0. Return to main menu'
    Write-Host ''
    $choice = Read-Host 'Select an option'
    try {
        switch ($choice) {
            '1' {
                Write-Host 'This loads BGE-M3 on CPU and creates six tiny multilingual smoke-test embeddings. No library documents are changed.' -ForegroundColor Yellow
                Invoke-LAIRagEmbeddingCommand -Command 'verify'
                [void](Read-Host 'Press Enter to return')
            }
            '2' {
                Write-Host ''
                Write-Host 'Initial indexing recommendation: close KoboldCpp and Open WebUI to reduce RAM pressure. The indexer checks available RAM and disk space before loading BGE-M3.' -ForegroundColor Yellow
                Write-Host 'The indexer reads prepared chunks, writes vectors to SQLite, and checkpoints in small groups.'
                Write-Host 'It does not modify the source library or prepared chunk files.'
                $confirm = Read-Host 'Start or resume dense embedding generation? (y/N)'
                if ($confirm -match '^(?i)y(es)?$') { Invoke-LAIRagEmbeddingCommand -Command 'index' }
                else { Write-Host 'Cancelled. No embedding run started.' -ForegroundColor Yellow }
                [void](Read-Host 'Press Enter to return')
            }
            '3' {
                $query = Read-Host 'Search query (any supported language)'
                if (-not [string]::IsNullOrWhiteSpace($query)) {
                    $topInput = Read-Host 'Number of results (1-50, default 6)'
                    $topK = 6
                    if ($topInput -match '^\d+$') { $topK = [Math]::Max(1,[Math]::Min(50,[int]$topInput)) }
                    $save = Read-Host 'Save results as a source-linked retrieval packet? (Y/n)'
                    $outputPath = ''
                    if ($save -notmatch '^(?i)n(o)?$') {
                        $retrievalDir = Join-Path $workingRoot 'Retrieval'
                        if (-not (Test-Path -LiteralPath $retrievalDir -PathType Container)) { New-Item -ItemType Directory -Path $retrievalDir -Force | Out-Null }
                        $safeStamp = Get-Date -Format 'yyyyMMdd_HHmmss'
                        $outputPath = Join-Path $retrievalDir ('retrieval_{0}.json' -f $safeStamp)
                    }
                    Invoke-LAIRagEmbeddingCommand -Command 'hybrid-search' -Query $query -TopK $topK -OutputJsonPath $outputPath
                }
                [void](Read-Host 'Press Enter to return')
            }
            '4' { Invoke-LAIRagEmbeddingCommand -Command 'status'; [void](Read-Host 'Press Enter to return') }
            '5' {
                if (-not (Test-Path -LiteralPath $indexDirectory -PathType Container)) { New-Item -ItemType Directory -Path $indexDirectory -Force | Out-Null }
                Start-Process -FilePath 'explorer.exe' -ArgumentList ('"'+$indexDirectory+'"') | Out-Null
            }
            '6' {
                Start-Process -FilePath 'notepad.exe' -ArgumentList ('"'+$indexConfigPath+'"') | Out-Null
                [void](Read-Host 'Press Enter after closing the editor')
                $indexConfig = Read-LAIRagEmbeddingJson -Path $indexConfigPath
            }
            '7' { Invoke-LAIRagEmbeddingCommand -Command 'diagnose'; [void](Read-Host 'Press Enter to return') }
            '8' {
                Write-Host 'This builds or refreshes SQLite FTS5 lexical search from the existing embedded chunk text.' -ForegroundColor Yellow
                Write-Host 'It does not load BGE-M3, regenerate embeddings, or modify the prepared source documents.'
                $confirm = Read-Host 'Build/rebuild lexical index now? (y/N)'
                if ($confirm -match '^(?i)y(es)?$') { Invoke-LAIRagEmbeddingCommand -Command 'rebuild-lexical' }
                else { Write-Host 'Cancelled.' -ForegroundColor Yellow }
                [void](Read-Host 'Press Enter to return')
            }
            '9' {
                $query = Read-Host 'Search query (any supported language)'
                if (-not [string]::IsNullOrWhiteSpace($query)) {
                    $topInput = Read-Host 'Number of results (1-50, default 6)'
                    $topK = 6
                    if ($topInput -match '^\d+$') { $topK = [Math]::Max(1,[Math]::Min(50,[int]$topInput)) }
                    Invoke-LAIRagEmbeddingCommand -Command 'search' -Query $query -TopK $topK
                }
                [void](Read-Host 'Press Enter to return')
            }
            '0' { return }
            default { Write-Host 'Invalid selection.' -ForegroundColor Yellow; Start-Sleep -Milliseconds 700 }
        }
    } catch {
        $caught = $_
        Write-Host ''
        Write-Host ('RAG embedding operation failed: {0}' -f $caught.Exception.Message) -ForegroundColor Red
        try {
            $logDir = Join-Path $WorkspaceRoot 'Logs\RAG'
            if (-not (Test-Path -LiteralPath $logDir -PathType Container)) { New-Item -ItemType Directory -Path $logDir -Force | Out-Null }
            Add-Content -LiteralPath (Join-Path $logDir 'embedding-module-errors.log') -Encoding UTF8 -Value ('{0} | {1} | {2}:{3}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'),$caught.Exception.Message,$caught.InvocationInfo.ScriptName,$caught.InvocationInfo.ScriptLineNumber)
        } catch { }
        [void](Read-Host 'Press Enter to return to the embedding menu')
    }
}
