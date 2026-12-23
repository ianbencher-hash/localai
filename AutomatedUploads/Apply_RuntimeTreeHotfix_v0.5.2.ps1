[CmdletBinding()]
param()
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$workspaceRoot = [System.IO.Path]::GetFullPath($PSScriptRoot)
$payloadRoot = Join-Path $workspaceRoot 'UpdatePayload'
$relative = 'Launcher\Modules\RuntimeManager\run.ps1'
$source = Join-Path $payloadRoot $relative
$destination = Join-Path $workspaceRoot $relative
if (-not (Test-Path -LiteralPath $destination -PathType Leaf)) { throw ('Installed Runtime Manager not found: {0}' -f $destination) }
if (-not (Test-Path -LiteralPath $source -PathType Leaf)) { throw ('Hotfix payload missing: {0}' -f $source) }
$existing = Get-Content -LiteralPath $destination -Raw -Encoding UTF8
if ($existing -notmatch 'Start-OrSwitchModel' -or $existing -notmatch 'Stop-CurrentManagedRuntime') { throw 'Installed Runtime Manager is not the multi-model-compatible version. Apply v0.5.0 and its v0.5.1 count hotfix first.' }
$replacement = Get-Content -LiteralPath $source -Raw -Encoding UTF8
foreach ($marker in @('Tree-aware shutdown v0.5.2','taskkill.exe','/T /F','Test-ProcessDescendsFrom')) {
    if ($replacement -notmatch [regex]::Escape($marker)) { throw ('Hotfix verification failed; required marker missing: {0}' -f $marker) }
}
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$backupRoot = Join-Path $workspaceRoot ('Backups\RuntimeTreeHotfix_v0.5.2\{0}' -f $stamp)
$backup = Join-Path $backupRoot $relative
New-Item -ItemType Directory -Path (Split-Path -Parent $backup) -Force | Out-Null
Copy-Item -LiteralPath $destination -Destination $backup -Force
Copy-Item -LiteralPath $source -Destination $destination -Force
$installed = Get-Content -LiteralPath $destination -Raw -Encoding UTF8
if ($installed -notmatch 'Tree-aware shutdown v0.5.2' -or $installed -notmatch 'taskkill.exe') { throw 'Post-install verification failed. Restore the backup if necessary.' }
Write-Host 'Runtime process-tree hotfix v0.5.2 installed successfully.' -ForegroundColor Green
Write-Host ('Updated: {0}' -f $relative)
Write-Host ('Backup:  {0}' -f $backupRoot)
Write-Host 'Restart Start_LocalAI.bat before the next pipeline run.' -ForegroundColor Cyan
