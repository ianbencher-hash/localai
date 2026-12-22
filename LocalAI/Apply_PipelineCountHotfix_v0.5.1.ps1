[CmdletBinding()]
param()
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$workspaceRoot = [System.IO.Path]::GetFullPath($PSScriptRoot)
$payloadRoot = Join-Path $workspaceRoot 'UpdatePayload'
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$backupRoot = Join-Path $workspaceRoot ('Backups\PipelineCountHotfix_v0.5.1\{0}' -f $stamp)
Write-Host 'LocalAI Pipeline Count Hotfix v0.5.1' -ForegroundColor Cyan
Write-Host ('Workspace: {0}' -f $workspaceRoot)
$required = @(
    'Launcher\Engine\PipelineEngine.ps1',
    'Launcher\Modules\PipelineRunner\run.ps1',
    'Launcher\Modules\RuntimeManager\run.ps1'
)
foreach ($relative in $required) {
    if (-not (Test-Path -LiteralPath (Join-Path $workspaceRoot $relative) -PathType Leaf)) {
        throw ('Required v0.5.0 file not found: {0}. Apply the Multi-Model Pipelines v0.5.0 update first.' -f $relative)
    }
}
foreach ($relative in $required) {
    $source = Join-Path $payloadRoot $relative
    if (-not (Test-Path -LiteralPath $source -PathType Leaf)) { throw ('Hotfix payload is missing: {0}' -f $relative) }
}
New-Item -ItemType Directory -Path $backupRoot -Force | Out-Null
foreach ($relative in $required) {
    $destination = Join-Path $workspaceRoot $relative
    $source = Join-Path $payloadRoot $relative
    $backup = Join-Path $backupRoot $relative
    $backupDir = Split-Path -Parent $backup
    New-Item -ItemType Directory -Path $backupDir -Force | Out-Null
    Copy-Item -LiteralPath $destination -Destination $backup -Force
    Copy-Item -LiteralPath $source -Destination $destination -Force
    Write-Host ('Updated: {0}' -f $relative) -ForegroundColor Green
}
$engine = Get-Content -LiteralPath (Join-Path $workspaceRoot 'Launcher\Engine\PipelineEngine.ps1') -Raw -Encoding UTF8
$runner = Get-Content -LiteralPath (Join-Path $workspaceRoot 'Launcher\Modules\PipelineRunner\run.ps1') -Raw -Encoding UTF8
if ($engine -notmatch 'v0.5.1' -or $runner -notmatch 'pipeline_runner_errors.log') { throw 'Post-install verification failed.' }
Write-Host ''
Write-Host 'Hotfix v0.5.1 installed successfully.' -ForegroundColor Green
Write-Host ('Backup: {0}' -f $backupRoot) -ForegroundColor DarkGray
Write-Host 'Restart Start_LocalAI.bat before testing.' -ForegroundColor Cyan
