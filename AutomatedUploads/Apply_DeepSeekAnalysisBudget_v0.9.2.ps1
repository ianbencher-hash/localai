Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$relative = 'Config\Pipelines\Reasoning_To_Literary_Output_And_Integrity_Check.json'
$source = Join-Path $root ('UpdatePayload\' + $relative)
$destination = Join-Path $root $relative

try {
    if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
        throw "Required update file not found: $source"
    }
    $incoming = Get-Content -LiteralPath $source -Raw -Encoding UTF8 | ConvertFrom-Json
    $stageMatches = @($incoming.Stages | Where-Object { $_.Id -eq 'deepseek_analysis' })
    if ($stageMatches.Count -ne 1) { throw "Expected exactly one deepseek_analysis stage in update file; found $($stageMatches.Count)." }
    if ([int]$stageMatches[0].MaxTokens -ne 2000 -or [int]$stageMatches[0].MinimumOutputTokens -ne 1700) {
        throw 'Update validation failed: DeepSeek token settings are not the expected 2000/1700.'
    }
    $destinationFolder = Split-Path -Parent $destination
    if (-not (Test-Path -LiteralPath $destinationFolder -PathType Container)) {
        New-Item -ItemType Directory -Path $destinationFolder -Force | Out-Null
    }
    if (Test-Path -LiteralPath $destination -PathType Leaf) {
        $stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
        $backupRoot = Join-Path $root ('Backups\DeepSeekAnalysisBudget_v0.9.2\' + $stamp)
        $backupPath = Join-Path $backupRoot $relative
        New-Item -ItemType Directory -Path (Split-Path -Parent $backupPath) -Force | Out-Null
        Copy-Item -LiteralPath $destination -Destination $backupPath -Force
        Write-Host "Backup: $backupPath"
    }
    Copy-Item -LiteralPath $source -Destination $destination -Force
    $installed = Get-Content -LiteralPath $destination -Raw -Encoding UTF8 | ConvertFrom-Json
    $installedMatches = @($installed.Stages | Where-Object { $_.Id -eq 'deepseek_analysis' })
    if ($installedMatches.Count -ne 1 -or [int]$installedMatches[0].MaxTokens -ne 2000 -or [int]$installedMatches[0].MinimumOutputTokens -ne 1700) {
        throw 'Post-install validation failed. Restore the backup if one was created.'
    }
    Write-Host ''
    Write-Host 'DeepSeek analysis budget updated successfully.' -ForegroundColor Green
    Write-Host 'Requested output ceiling: 2000 tokens; minimum allowed after context preflight: 1700.'
    Write-Host 'Other pipeline stages and configurations were not changed.'
    exit 0
}
catch {
    Write-Host ''
    Write-Host ('UPDATE FAILED: ' + $_.Exception.Message) -ForegroundColor Red
    exit 1
}
