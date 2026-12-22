#requires -Version 5.1
[CmdletBinding()]
param([switch]$PreflightOnly)
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$workspaceRoot = [System.IO.Path]::GetFullPath($PSScriptRoot)
$payloadRoot = Join-Path $workspaceRoot 'UpdatePayload'
$manifestPath = Join-Path $payloadRoot 'UpdateManifest.json'
$relativePath = 'Launcher\Modules\PipelineRunner\run.ps1'
$targetPath = Join-Path $workspaceRoot $relativePath
$sourcePath = Join-Path $payloadRoot $relativePath
$expectedOldHash = '467bea7c731727a33c7a8f138a1974fc0ecf495d7f1b2d041eba8db6c4313147'

if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) {
    throw 'UpdatePayload\UpdateManifest.json is missing. Extract the complete ZIP into C:\LocalAI.'
}
if (-not (Test-Path -LiteralPath $sourcePath -PathType Leaf)) {
    throw ('Hotfix payload is missing: ' + $sourcePath)
}
if (-not (Test-Path -LiteralPath $targetPath -PathType Leaf)) {
    throw ('Installed Pipeline Runner was not found: ' + $targetPath)
}

$manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ([int]$manifest.SchemaVersion -ne 1 -or [string]$manifest.Version -ne '0.12.1') {
    throw 'Unsupported hotfix manifest or package version.'
}
$items = @($manifest.Files)
if ($items.Count -ne 1 -or ([string]$items[0].Path).Replace('/', '\') -ine $relativePath) {
    throw 'Hotfix manifest must contain only Launcher\Modules\PipelineRunner\run.ps1.'
}

$payloadBytes = [System.IO.File]::ReadAllBytes($sourcePath)
if ([long]$payloadBytes.Length -ne [long]$items[0].Length) {
    throw 'Hotfix payload length does not match the manifest.'
}
$payloadHash = (Get-FileHash -LiteralPath $sourcePath -Algorithm SHA256).Hash.ToLowerInvariant()
if ($payloadHash -ne ([string]$items[0].Sha256).ToLowerInvariant()) {
    throw 'Hotfix payload SHA-256 does not match the manifest.'
}
foreach ($byteValue in $payloadBytes) {
    if ($byteValue -gt 127) {
        throw 'Hotfix runner is not ASCII-only. Refusing to install an encoding-dependent script.'
    }
}
$payloadText = [System.Text.Encoding]::ASCII.GetString($payloadBytes)
foreach ($marker in @('$unicodeTest=''UTF-8 tokenizer test: Gr''', '([char]0x05E2)', '([char]0x4E2D)', '([char]0xD55C)', '$unicodeDisplayText=$unicodeTest.Substring')) {
    if (-not $payloadText.Contains($marker)) {
        throw ('Hotfix runner is missing an expected Unicode diagnostic marker: ' + $marker)
    }
}

$installedHash = (Get-FileHash -LiteralPath $targetPath -Algorithm SHA256).Hash.ToLowerInvariant()
if ($installedHash -ne $expectedOldHash -and $installedHash -ne $payloadHash) {
    throw ('Installed Pipeline Runner has an unexpected SHA-256 (' + $installedHash + '). This hotfix only replaces the exact v0.12.0 runner or verifies the already-patched v0.12.1 runner. No files were changed.')
}

Write-Host 'Preflight passed: one approved file, manifest length/hash verified, ASCII-only runner, expected Unicode codepoint construction.' -ForegroundColor Green
if ($installedHash -eq $payloadHash) {
    Write-Host 'Hotfix v0.12.1 is already installed. No files were changed.' -ForegroundColor Yellow
    exit 0
}
if ($PreflightOnly) {
    Write-Host 'Preflight-only mode: no files were copied or replaced.' -ForegroundColor Yellow
    exit 0
}

$stamp = Get-Date -Format 'yyyyMMdd_HHmmss_fff'
$stagingRoot = Join-Path $workspaceRoot ('Temp\InstallerStaging\PipelineRunnerUtf8Hotfix_v0.12.1_' + $stamp)
$backupRoot = Join-Path $workspaceRoot ('Backups\PipelineRunnerUtf8Hotfix_v0.12.1\' + $stamp)
$stagedPath = Join-Path $stagingRoot $relativePath
$backupPath = Join-Path $backupRoot $relativePath
$destinationDirectory = Split-Path -Parent $targetPath
$tmpPath = Join-Path $destinationDirectory ([System.IO.Path]::GetRandomFileName() + '.localai_hotfix.tmp')
$replacementStarted = $false

try {
    New-Item -ItemType Directory -Path (Split-Path -Parent $stagedPath) -Force | Out-Null
    Copy-Item -LiteralPath $sourcePath -Destination $stagedPath -Force
    if ((Get-FileHash -LiteralPath $stagedPath -Algorithm SHA256).Hash.ToLowerInvariant() -ne $payloadHash) {
        throw 'Staged runner hash verification failed.'
    }

    New-Item -ItemType Directory -Path (Split-Path -Parent $backupPath) -Force | Out-Null
    Copy-Item -LiteralPath $targetPath -Destination $backupPath -Force
    if ((Get-FileHash -LiteralPath $backupPath -Algorithm SHA256).Hash.ToLowerInvariant() -ne $expectedOldHash) {
        throw 'Backup runner hash verification failed.'
    }

    Copy-Item -LiteralPath $stagedPath -Destination $tmpPath -Force
    if ((Get-FileHash -LiteralPath $tmpPath -Algorithm SHA256).Hash.ToLowerInvariant() -ne $payloadHash) {
        throw 'Temporary replacement hash verification failed.'
    }
    $replacementStarted = $true
    Move-Item -LiteralPath $tmpPath -Destination $targetPath -Force
    if ((Get-FileHash -LiteralPath $targetPath -Algorithm SHA256).Hash.ToLowerInvariant() -ne $payloadHash) {
        throw 'Installed runner hash verification failed.'
    }

    Write-Host 'Installed and verified: Launcher\Modules\PipelineRunner\run.ps1' -ForegroundColor Green
    Write-Host ('Backup retained at: ' + $backupPath)
    Write-Host 'Restart LocalAI. No pipeline configuration, model profile, or Kestrel file was changed.' -ForegroundColor Cyan
}
catch {
    $failure = $_.Exception.Message
    if ($replacementStarted -and (Test-Path -LiteralPath $backupPath -PathType Leaf)) {
        try {
            Copy-Item -LiteralPath $backupPath -Destination $tmpPath -Force
            if ((Get-FileHash -LiteralPath $tmpPath -Algorithm SHA256).Hash.ToLowerInvariant() -ne $expectedOldHash) {
                throw 'Rollback staging hash verification failed.'
            }
            Move-Item -LiteralPath $tmpPath -Destination $targetPath -Force
            if ((Get-FileHash -LiteralPath $targetPath -Algorithm SHA256).Hash.ToLowerInvariant() -ne $expectedOldHash) {
                throw 'Rollback destination hash verification failed.'
            }
        }
        catch {
            throw ('Hotfix failed: ' + $failure + '. Rollback also failed: ' + $_.Exception.Message + '. Original backup retained at: ' + $backupPath)
        }
        throw ('Hotfix failed; the original runner was restored: ' + $failure + '. Backup retained at: ' + $backupPath)
    }
    throw ('Hotfix failed before replacement; installed files were not changed: ' + $failure)
}
finally {
    if (Test-Path -LiteralPath $tmpPath -PathType Leaf) {
        Remove-Item -LiteralPath $tmpPath -Force -ErrorAction SilentlyContinue
    }
    if (Test-Path -LiteralPath $stagingRoot -PathType Container) {
        Remove-Item -LiteralPath $stagingRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}
