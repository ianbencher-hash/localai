[CmdletBinding()]
param()
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$WorkspaceRoot = [System.IO.Path]::GetFullPath($PSScriptRoot)
$PayloadRoot = Join-Path $PSScriptRoot 'UpdatePayload'
$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
$backupRoot = Join-Path $WorkspaceRoot ('Backups\ComputeAndCalculation_v1.0.0\' + $stamp)

$requiredFiles = @(
    'Config\Compute\ResourcePolicy.json',
    'Config\Calculations\Examples\KestrelShelf_CalculationPlan.json',
    'Launcher\Engine\Compute\ResourcePolicy.py',
    'Launcher\Engine\Compute\ResourcePolicy.ps1',
    'Launcher\Engine\CalculationVerifier.py',
    'Launcher\Engine\RAG\EmbeddingIndex.py',
    'Launcher\Modules\RAGEmbedding\module.json',
    'Launcher\Modules\RAGEmbedding\run.ps1',
    'Launcher\Modules\CalculationVerifier\module.json',
    'Launcher\Modules\CalculationVerifier\run.ps1',
    'Launcher\Modules\KoboldCpp\run.ps1',
    'Documentation\LOCALAI_COMPUTE_AND_CALCULATIONS_v1.0.0.txt'
)

foreach ($relative in $requiredFiles) {
    $source = Join-Path $PayloadRoot $relative
    if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
        throw ('Required update file is missing: {0}' -f $relative)
    }
}

# Validate JSON payloads before touching the installation.
foreach ($relative in @(
    'Config\Compute\ResourcePolicy.json',
    'Config\Calculations\Examples\KestrelShelf_CalculationPlan.json',
    'Launcher\Modules\CalculationVerifier\module.json'
)) {
    $source = Join-Path $PayloadRoot $relative
    try { [void](Get-Content -LiteralPath $source -Raw -Encoding UTF8 | ConvertFrom-Json) }
    catch { throw ('Invalid JSON in update payload {0}: {1}' -f $relative,$_.Exception.Message) }
}

# The manifest uses exact file paths, not a recursive payload file count.
# This deliberately ignores documentation extras and stale files from earlier extractions.
$preserveIfExists = @(
    'Config\Compute\ResourcePolicy.json',
    'Config\Calculations\Examples\KestrelShelf_CalculationPlan.json'
)
$copied = 0
$preserved = 0
$backedUp = 0
foreach ($relative in $requiredFiles) {
    $source = Join-Path $PayloadRoot $relative
    $target = Join-Path $WorkspaceRoot $relative
    $targetDirectory = Split-Path -Parent $target
    if (-not (Test-Path -LiteralPath $targetDirectory -PathType Container)) {
        New-Item -ItemType Directory -Path $targetDirectory -Force | Out-Null
    }
    if ((Test-Path -LiteralPath $target -PathType Leaf) -and ($preserveIfExists -contains $relative)) {
        Write-Host ('Preserving existing user configuration: {0}' -f $relative) -ForegroundColor Yellow
        $preserved++
        continue
    }
    if (Test-Path -LiteralPath $target -PathType Leaf) {
        $backup = Join-Path $backupRoot $relative
        $backupDirectory = Split-Path -Parent $backup
        if (-not (Test-Path -LiteralPath $backupDirectory -PathType Container)) {
            New-Item -ItemType Directory -Path $backupDirectory -Force | Out-Null
        }
        Copy-Item -LiteralPath $target -Destination $backup -Force
        $backedUp++
    }
    Copy-Item -LiteralPath $source -Destination $target -Force
    $copied++
}

foreach ($relative in @('Config\Calculations\Inbox','Logs\Calculations','Logs\Compute')) {
    $path = Join-Path $WorkspaceRoot $relative
    if (-not (Test-Path -LiteralPath $path -PathType Container)) { New-Item -ItemType Directory -Path $path -Force | Out-Null }
}

Write-Host ''
Write-Host 'LocalAI Compute Policy and Calculation Verifier v1.0.0 installed.' -ForegroundColor Green
Write-Host ('Files copied: {0}; existing user configuration preserved: {1}; backups created: {2}' -f $copied,$preserved,$backedUp)
if ($backedUp -gt 0) { Write-Host ('Backups: {0}' -f $backupRoot) -ForegroundColor DarkGray }
Write-Host ''
Write-Host 'Restart Start_LocalAI.bat. New module: Deterministic Calculation Verifier.' -ForegroundColor Cyan
Write-Host 'CPU policy applies to BGE-M3 indexing and future registered compute tasks; KoboldCpp launches are capped by the central thread policy.' -ForegroundColor DarkGray
