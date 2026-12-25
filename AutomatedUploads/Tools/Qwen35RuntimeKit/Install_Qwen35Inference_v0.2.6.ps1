[CmdletBinding()]
param(
    [string]$WorkspaceRoot = 'C:\LocalAI',
    [string]$PayloadRoot = ''
)
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$WorkspaceRoot = [System.IO.Path]::GetFullPath($WorkspaceRoot)
if ([string]::IsNullOrWhiteSpace($PayloadRoot)) {
    $candidate = Join-Path $PSScriptRoot 'Payload'
    if (Test-Path -LiteralPath $candidate -PathType Container) {
        $PayloadRoot = $candidate
    } else {
        # Source-tree layout: ...\AutomatedUploads\Tools\Qwen35RuntimeKit
        $toolsRoot = Split-Path -Parent $PSScriptRoot
        $PayloadRoot = Split-Path -Parent $toolsRoot
    }
}
$PayloadRoot = [System.IO.Path]::GetFullPath($PayloadRoot)

function Get-InstallerSha256 {
    param([string]$Path)
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

Write-Host ''
Write-Host 'LOCALAI QWEN 3.6 INFERENCE MODULE INSTALLER v0.2.6' -ForegroundColor Cyan
Write-Host ('Workspace: {0}' -f $WorkspaceRoot)
Write-Host ('Package payload: {0}' -f $PayloadRoot)
Write-Host ''
Write-Host 'This installs only the Qwen module, runtime registry, downloader and static tests.' -ForegroundColor DarkGray
Write-Host 'It does not download runtimes or model weights, alter Launcher.json, touch E:\RAG, or start an inference process.' -ForegroundColor DarkGray

$launcherConfig = Join-Path $WorkspaceRoot 'Config\Launcher.json'
if (-not (Test-Path -LiteralPath $launcherConfig -PathType Leaf)) {
    throw ('LocalAI workspace not found or Config\Launcher.json is missing: ' + $WorkspaceRoot)
}

$files = @(
    @{Source='Launcher\Modules\Qwen35Inference\module.json';Destination='Launcher\Modules\Qwen35Inference\module.json'},
    @{Source='Launcher\Modules\Qwen35Inference\run.ps1';Destination='Launcher\Modules\Qwen35Inference\run.ps1'},
    @{Source='Launcher\Modules\Qwen35Inference\RustingStrataLifecycle.ps1';Destination='Launcher\Modules\Qwen35Inference\RustingStrataLifecycle.ps1'},
    @{Source='Launcher\Modules\Qwen35Inference\Hash_Qwen36Model.ps1';Destination='Launcher\Modules\Qwen35Inference\Hash_Qwen36Model.ps1'},
    @{Source='Config\InferenceRuntimes\Qwen35RuntimeRegistry.json';Destination='Config\InferenceRuntimes\Qwen35RuntimeRegistry.json'},
    @{Source='Tools\Qwen35RuntimeKit\Download_Qwen35_InferenceRuntimes.ps1';Destination='Tools\Qwen35RuntimeKit\Download_Qwen35_InferenceRuntimes.ps1'},
    @{Source='Tools\Qwen35RuntimeKit\Download_Qwen35_InferenceRuntimes.bat';Destination='Tools\Qwen35RuntimeKit\Download_Qwen35_InferenceRuntimes.bat'},
    @{Source='Tools\Qwen35RuntimeKit\Build_RustingStrataExperimental.ps1';Destination='Tools\Qwen35RuntimeKit\Build_RustingStrataExperimental.ps1'},
    @{Source='Tools\Qwen35RuntimeKit\Build_RustingStrataExperimental.bat';Destination='Tools\Qwen35RuntimeKit\Build_RustingStrataExperimental.bat'},
    @{Source='Tools\Qwen35RuntimeKit\Install_Qwen35Inference_v0.2.6.ps1';Destination='Tools\Qwen35RuntimeKit\Install_Qwen35Inference_v0.2.6.ps1'},
    @{Source='Tools\Qwen35RuntimeKit\README_Qwen35_RuntimeKit.txt';Destination='Tools\Qwen35RuntimeKit\README_Qwen35_RuntimeKit.txt'},
    @{Source='Tests\Test_Qwen35InferencePatch.ps1';Destination='Tests\Test_Qwen35InferencePatch.ps1'}
)

$resolved = New-Object System.Collections.ArrayList
foreach ($item in $files) {
    $source = Join-Path $PayloadRoot $item.Source
    if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
        throw ('Package is incomplete; missing payload file: ' + $source)
    }
    $dest = Join-Path $WorkspaceRoot $item.Destination
    [void]$resolved.Add([pscustomobject]@{
        Source=$source
        Destination=$dest
        RelativePath=$item.Destination
        SourceSha256=(Get-InstallerSha256 -Path $source)
        Existed=(Test-Path -LiteralPath $dest -PathType Leaf)
    })
}

Write-Host 'Files to install:' -ForegroundColor Cyan
foreach ($item in $resolved) {
    Write-Host ('  {0}  [{1}]' -f $item.RelativePath,$(if($item.Existed){'replace with backup'}else{'new file'}))
}
Write-Host ''
$approval = Read-Host 'Type INSTALL to apply this Qwen module update; anything else cancels'
if ($approval -cne 'INSTALL') {
    Write-Host 'Installation cancelled. No target files were changed.' -ForegroundColor Yellow
    exit 0
}

$stamp = Get-Date -Format 'yyyyMMdd_HHmmss_fff'
$backupRoot = Join-Path $WorkspaceRoot ('Backups\Qwen35Inference_v0.2.6\' + $stamp)
$transaction = New-Object System.Collections.ArrayList
$completed = $false
try {
    New-Item -ItemType Directory -Path $backupRoot -Force | Out-Null

    foreach ($item in $resolved) {
        $destDir = Split-Path -Parent $item.Destination
        if (-not (Test-Path -LiteralPath $destDir -PathType Container)) {
            New-Item -ItemType Directory -Path $destDir -Force | Out-Null
        }
        $backupPath = $null
        if ($item.Existed) {
            $backupPath = Join-Path $backupRoot $item.RelativePath
            $backupDir = Split-Path -Parent $backupPath
            if (-not (Test-Path -LiteralPath $backupDir -PathType Container)) {
                New-Item -ItemType Directory -Path $backupDir -Force | Out-Null
            }
            Copy-Item -LiteralPath $item.Destination -Destination $backupPath -Force
            if ((Get-InstallerSha256 -Path $backupPath) -ne (Get-InstallerSha256 -Path $item.Destination)) {
                throw ('Backup verification failed before replacing: ' + $item.RelativePath)
            }
        }
        $record = [pscustomobject]@{
            Destination=$item.Destination
            RelativePath=$item.RelativePath
            BackupPath=$backupPath
            Existed=[bool]$item.Existed
            Applied=$false
        }
        [void]$transaction.Add($record)

        $temp = $item.Destination + '.install-' + [Guid]::NewGuid().ToString('N') + '.tmp'
        try {
            Copy-Item -LiteralPath $item.Source -Destination $temp -Force
            if ((Get-InstallerSha256 -Path $temp) -ne $item.SourceSha256) {
                throw ('Staged copy SHA-256 mismatch: ' + $item.RelativePath)
            }
            Move-Item -LiteralPath $temp -Destination $item.Destination -Force
        } finally {
            if (Test-Path -LiteralPath $temp -PathType Leaf) {
                Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue
            }
        }
        $record.Applied = $true
        if ((Get-InstallerSha256 -Path $item.Destination) -ne $item.SourceSha256) {
            throw ('Installed copy SHA-256 mismatch: ' + $item.RelativePath)
        }
        Write-Host ('Installed and hash-verified: {0}' -f $item.RelativePath) -ForegroundColor Green
    }

    $testPath = Join-Path $WorkspaceRoot 'Tests\Test_Qwen35InferencePatch.ps1'
    Write-Host ''
    Write-Host 'Running target Windows PowerShell parser and static package regression checks...' -ForegroundColor Cyan
    & $testPath
    if (-not $?) { throw 'The Qwen35Inference static regression script returned an unsuccessful status.' }

    $report = [pscustomobject]@{
        SchemaVersion=1
        InstallerVersion='0.2.6'
        Status='InstalledAndStaticTestsPassed'
        WorkspaceRoot=$WorkspaceRoot
        PayloadRoot=$PayloadRoot
        BackupRoot=$backupRoot
        InstalledAt=(Get-Date).ToString('o')
        Files=@($resolved | ForEach-Object { [pscustomobject]@{Path=$_.RelativePath;Sha256=$_.SourceSha256;WasPresentBefore=$_.Existed} })
        StaticTest='PASS'
        RuntimeDownloaded=$false
        ModelLoaded=$false
    }
    $reportDir = Join-Path $WorkspaceRoot 'Logs\Installers'
    if (-not (Test-Path -LiteralPath $reportDir -PathType Container)) {
        New-Item -ItemType Directory -Path $reportDir -Force | Out-Null
    }
    $reportPath = Join-Path $reportDir ('Qwen35Inference_v0.2.6_' + $stamp + '.json')
    $report | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $reportPath -Encoding UTF8
    $completed = $true

    Write-Host ''
    Write-Host 'SUCCESS: Qwen3.6 module v0.2.6 installed and static tests passed.' -ForegroundColor Green
    Write-Host ('Verified backups: {0}' -f $backupRoot) -ForegroundColor DarkGray
    Write-Host ('Install report: {0}' -f $reportPath) -ForegroundColor DarkGray
    Write-Host 'Next: restart the LocalAI launcher. No runtime download or inference has been started.' -ForegroundColor Yellow
} catch {
    Write-Host ''
    Write-Host ('INSTALL FAILED: {0}' -f $_.Exception.Message) -ForegroundColor Red
    Write-Host 'Rolling back only the files changed by this installer...' -ForegroundColor Yellow
    for ($i = $transaction.Count - 1; $i -ge 0; $i--) {
        $entry = $transaction[$i]
        if (-not $entry.Applied) { continue }
        try {
            if ($entry.Existed -and $entry.BackupPath -and (Test-Path -LiteralPath $entry.BackupPath -PathType Leaf)) {
                Copy-Item -LiteralPath $entry.BackupPath -Destination $entry.Destination -Force
                Write-Host ('Restored: {0}' -f $entry.RelativePath) -ForegroundColor Yellow
            } elseif (Test-Path -LiteralPath $entry.Destination -PathType Leaf) {
                Remove-Item -LiteralPath $entry.Destination -Force
                Write-Host ('Removed newly installed file: {0}' -f $entry.RelativePath) -ForegroundColor Yellow
            }
        } catch {
            Write-Host ('ROLLBACK WARNING for {0}: {1}' -f $entry.RelativePath,$_.Exception.Message) -ForegroundColor Red
        }
    }
    Write-Host ('Backup/rollback evidence directory: {0}' -f $backupRoot) -ForegroundColor DarkGray
    throw
}
if (-not $completed) { throw 'Installation did not reach its completed state.' }
