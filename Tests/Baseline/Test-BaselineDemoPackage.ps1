[CmdletBinding()]
param()

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$script:assertions = 0
$failed = $false

function Assert-True {
    param([bool]$Condition,[string]$Message)
    if (-not $Condition) { throw ('ASSERTION FAILED: ' + $Message) }
    $script:assertions++
}
function Assert-Throws {
    param([scriptblock]$Action,[string]$Message)
    $threw = $false
    try { & $Action } catch { $threw = $true }
    Assert-True $threw $Message
}
function Get-TestSha256 {
    param([string]$Path)
    (Get-FileHash -LiteralPath $Path -Algorithm SHA256 -ErrorAction Stop).Hash.ToLowerInvariant()
}
function Get-TestPayloadPath {
    param([string]$Root,[string]$RelativePath)
    Join-Path $Root ($RelativePath -replace '/', [System.IO.Path]::DirectorySeparatorChar)
}
function New-TestWorkspace {
    param(
        [string]$Root,
        [object[]]$RequiredPaths,
        [object[]]$PayloadEntries,
        [bool]$CreateOriginalPayloadFiles
    )
    New-Item -ItemType Directory -Path $Root -Force | Out-Null
    $payloadPaths = @($PayloadEntries | ForEach-Object { [string]$_.Path })
    foreach ($required in $RequiredPaths) {
        $relative = [string]$required -replace '\\','/'
        if (($payloadPaths -contains $relative) -and (-not $CreateOriginalPayloadFiles)) { continue }
        $path = Get-TestPayloadPath -Root $Root -RelativePath $relative
        $parent = Split-Path -Parent $path
        if (-not (Test-Path -LiteralPath $parent -PathType Container)) {
            New-Item -ItemType Directory -Path $parent -Force | Out-Null
        }
        if ($payloadPaths -contains $relative) {
            [System.IO.File]::WriteAllText($path,('ORIGINAL_PAYLOAD_FILE:' + $relative),(New-Object System.Text.UTF8Encoding($false)))
        } else {
            [System.IO.File]::WriteAllText($path,('SYNTHETIC_PREREQUISITE:' + $relative),(New-Object System.Text.UTF8Encoding($false)))
        }
    }
    if ($CreateOriginalPayloadFiles) {
        foreach ($entry in $PayloadEntries) {
            $relative = [string]$entry.Path
            $path = Get-TestPayloadPath -Root $Root -RelativePath $relative
            if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
                $parent = Split-Path -Parent $path
                if (-not (Test-Path -LiteralPath $parent -PathType Container)) {
                    New-Item -ItemType Directory -Path $parent -Force | Out-Null
                }
                [System.IO.File]::WriteAllText($path,('ORIGINAL_PAYLOAD_FILE:' + $relative),(New-Object System.Text.UTF8Encoding($false)))
            }
        }
    }
}
function Invoke-TestInstall {
    param([string]$Workspace,[string]$Package)
    $result = @(& $script:installer -WorkspaceRoot $Workspace -PackageRoot $Package)
    $id = [string]($result | Where-Object { [string]$_ -match '^[0-9a-fA-F]{32}$' } | Select-Object -Last 1)
    if ($id -notmatch '^[0-9a-fA-F]{32}$') { throw 'Installer did not return a valid 32-character InstallId.' }
    return $id
}
function Invoke-TestRollback {
    param([string]$Workspace,[string]$InstallId)
    & $script:rollback -WorkspaceRoot $Workspace -InstallId $InstallId | Out-Null
}
function Assert-InstalledPayload {
    param([string]$Workspace,[object[]]$Entries)
    foreach ($entry in $Entries) {
        $path = Get-TestPayloadPath -Root $Workspace -RelativePath ([string]$entry.Path)
        Assert-True (Test-Path -LiteralPath $path -PathType Leaf) ('Installed payload exists: ' + $entry.Path)
        Assert-True ((Get-TestSha256 -Path $path) -ceq ([string]$entry.Sha256).ToLowerInvariant()) ('Installed payload SHA-256 matches manifest: ' + $entry.Path)
    }
}

$repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..'))
$tempRoot = Join-Path $env:TEMP ('LocalAI-Baseline-Demo-Package-' + [Guid]::NewGuid().ToString('N'))
$packageDirectory = Join-Path $tempRoot 'BuiltPackage'
$corruptPackage = Join-Path $tempRoot 'CorruptPackage'
$workspaceRestore = Join-Path $tempRoot 'WorkspaceRestore'
$workspaceNew = Join-Path $tempRoot 'WorkspaceNew'
$workspaceTamper = Join-Path $tempRoot 'WorkspaceTamper'
$workspaceCorrupt = Join-Path $tempRoot 'WorkspaceCorrupt'
$script:installer = Join-Path $repoRoot 'LocalAI\Tools\BaselineDemo\Install-BaselineDemo.ps1'
$script:rollback = Join-Path $repoRoot 'LocalAI\Tools\BaselineDemo\Rollback-BaselineDemo.ps1'
$builder = Join-Path $repoRoot 'LocalAI\Tools\BaselineDemo\Build-BaselineDemoKit.ps1'

try {
    New-Item -ItemType Directory -Path $tempRoot -Force | Out-Null
    foreach ($path in @($script:installer,$script:rollback,$builder)) {
        Assert-True (Test-Path -LiteralPath $path -PathType Leaf) ('Required package script exists: ' + $path)
    }

    # Build the exact seven-file package from the checked-out source commit.
    $zipPath = [string](& $builder -WorkspaceRoot $repoRoot -OutputDirectory $packageDirectory)
    Assert-True (Test-Path -LiteralPath $packageDirectory -PathType Container) 'Package builder produced its package directory.'
    Assert-True (Test-Path -LiteralPath $zipPath -PathType Leaf) 'Package builder produced a ZIP archive.'
    $receiptPath = $zipPath + '.sha256.txt'
    Assert-True (Test-Path -LiteralPath $receiptPath -PathType Leaf) 'Package builder produced the external SHA-256 receipt.'

    $manifestPath = Join-Path $packageDirectory 'manifest.json'
    $manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
    Assert-True ([string]$manifest.PackageId -ceq 'LOCALAI_BASELINE_QWEN_RPG_DEMO') 'Manifest package identity is exact.'
    Assert-True ([string]$manifest.PackageVersion -ceq '0.1.0') 'Manifest records the explicit demo package version.'
    Assert-True ([int]$manifest.SchemaVersion -eq 1) 'Manifest schema version is supported.'
    Assert-True ([string]$manifest.SourceCommit -match '^[0-9a-f]{40}$') 'Manifest records a full source commit.'
    Assert-True ([string]$manifest.SourceBranch -ceq 'baseline-qwen-chat-rpg-2026-12-29') 'Manifest records the controlled baseline branch.'
    $entries = @($manifest.PayloadFiles)
    $expectedPaths = @(
        'Launcher/Modules/Qwen35Inference/RustingStrataLifecycle.ps1',
        'Launcher/Modules/Qwen35Inference/Qwen36BaselineConversationStore.ps1',
        'Launcher/Modules/Qwen35Inference/Qwen36BaselineChat.ps1',
        'Launcher/Modules/Qwen35Inference/Qwen36BaselineCampaignStore.ps1',
        'Launcher/Modules/Qwen35Inference/Qwen36BaselineRpg.ps1',
        'Launcher/Modules/Qwen35Inference/run.ps1',
        'Launcher/Modules/Qwen35Inference/module.json'
    )
    Assert-True ($entries.Count -eq 7) 'Package manifest contains exactly seven payload entries.'
    $manifestPaths = @($entries | ForEach-Object { [string]$_.Path })
    Assert-True (@($manifestPaths | Select-Object -Unique).Count -eq 7) 'Package manifest paths are unique.'
    foreach ($expected in $expectedPaths) {
        Assert-True ($manifestPaths -ccontains $expected) ('Package manifest includes allowlisted path: ' + $expected)
    }
    foreach ($entry in $entries) {
        $payload = Get-TestPayloadPath -Root (Join-Path $packageDirectory 'payload') -RelativePath ([string]$entry.Path)
        Assert-True (Test-Path -LiteralPath $payload -PathType Leaf) ('Package payload exists: ' + $entry.Path)
        $info = Get-Item -LiteralPath $payload
        Assert-True ([Int64]$info.Length -eq [Int64]$entry.Bytes) ('Package payload byte count matches: ' + $entry.Path)
        Assert-True ((Get-TestSha256 -Path $payload) -ceq ([string]$entry.Sha256).ToLowerInvariant()) ('Package payload SHA-256 matches: ' + $entry.Path)
    }
    $zipHash = Get-TestSha256 -Path $zipPath
    $receipt = Get-Content -LiteralPath $receiptPath -Raw -Encoding UTF8
    Assert-True ($receipt.Contains('ZIPSHA256: ' + $zipHash)) 'External receipt contains the exact ZIP SHA-256.'
    Assert-True ($receipt.Contains('PackageVersion: ' + [string]$manifest.PackageVersion)) 'External receipt binds the ZIP to the explicit package version.'
    Assert-True ($receipt.Contains('SourceCommit: ' + [string]$manifest.SourceCommit)) 'External receipt binds the ZIP to the manifest source commit.'

    $module = Get-Content -LiteralPath (Get-TestPayloadPath -Root (Join-Path $packageDirectory 'payload') -RelativePath 'Launcher/Modules/Qwen35Inference/module.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    $requiredPaths = @($module.RequiredPaths)
    Assert-True ($requiredPaths.Count -gt 0) 'Qwen module declares prerequisite paths for installation preflight.'

    # Existing files are backed up and restored byte-for-byte.
    New-TestWorkspace -Root $workspaceRestore -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $originalHashes = @{}
    foreach ($entry in $entries) {
        $target = Get-TestPayloadPath -Root $workspaceRestore -RelativePath ([string]$entry.Path)
        $originalHashes[[string]$entry.Path] = Get-TestSha256 -Path $target
    }
    $restoreId = Invoke-TestInstall -Workspace $workspaceRestore -Package $packageDirectory
    Assert-True ($restoreId -match '^[0-9a-fA-F]{32}$') 'Transactional installer returns an installation identity.'
    Assert-InstalledPayload -Workspace $workspaceRestore -Entries $entries
    $restoreTxDirectory = Join-Path (Join-Path $workspaceRestore 'Tools\BaselineDemo\Backups') $restoreId
    $restoreTxPath = Join-Path $restoreTxDirectory 'transaction.json'
    Assert-True (Test-Path -LiteralPath $restoreTxPath -PathType Leaf) 'Install transaction is durably recorded.'
    $restoreTx = Get-Content -LiteralPath $restoreTxPath -Raw -Encoding UTF8 | ConvertFrom-Json
    Assert-True ([string]$restoreTx.Status -ceq 'Installed') 'Install transaction records Installed status.'
    Assert-True (@($restoreTx.Files).Count -eq 7) 'Install transaction records all seven payload files.'
    foreach ($record in @($restoreTx.Files)) {
        $backup = Get-TestPayloadPath -Root (Join-Path $restoreTxDirectory 'original') -RelativePath ([string]$record.BackupRelativePath)
        Assert-True (Test-Path -LiteralPath $backup -PathType Leaf) ('Original backup exists: ' + $record.RelativePath)
        Assert-True ((Get-TestSha256 -Path $backup) -ceq [string]$record.OriginalSha256) ('Original backup hash matches transaction: ' + $record.RelativePath)
    }
    Invoke-TestRollback -Workspace $workspaceRestore -InstallId $restoreId
    foreach ($entry in $entries) {
        $target = Get-TestPayloadPath -Root $workspaceRestore -RelativePath ([string]$entry.Path)
        Assert-True ((Get-TestSha256 -Path $target) -ceq $originalHashes[[string]$entry.Path]) ('Rollback restores original bytes: ' + $entry.Path)
    }
    $restoreTxAfter = Get-Content -LiteralPath $restoreTxPath -Raw -Encoding UTF8 | ConvertFrom-Json
    Assert-True ([string]$restoreTxAfter.Status -ceq 'RolledBack') 'Rollback durably records RolledBack status.'

    # Files introduced by the package are removed on rollback.
    New-TestWorkspace -Root $workspaceNew -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $false
    $newId = Invoke-TestInstall -Workspace $workspaceNew -Package $packageDirectory
    Assert-InstalledPayload -Workspace $workspaceNew -Entries $entries
    Invoke-TestRollback -Workspace $workspaceNew -InstallId $newId
    foreach ($entry in $entries) {
        $target = Get-TestPayloadPath -Root $workspaceNew -RelativePath ([string]$entry.Path)
        Assert-True (-not (Test-Path -LiteralPath $target)) ('Rollback removes package-introduced file: ' + $entry.Path)
    }

    # Rollback validates every target before changing any target and refuses post-install edits.
    New-TestWorkspace -Root $workspaceTamper -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $tamperId = Invoke-TestInstall -Workspace $workspaceTamper -Package $packageDirectory
    $tamperedEntry = $entries[0]
    $tamperedTarget = Get-TestPayloadPath -Root $workspaceTamper -RelativePath ([string]$tamperedEntry.Path)
    [System.IO.File]::AppendAllText($tamperedTarget,([Environment]::NewLine + 'POST_INSTALL_USER_CHANGE'),(New-Object System.Text.UTF8Encoding($false)))
    Assert-Throws { Invoke-TestRollback -Workspace $workspaceTamper -InstallId $tamperId } 'Rollback refuses a payload file changed after installation.'
    foreach ($entry in @($entries | Select-Object -Skip 1)) {
        $target = Get-TestPayloadPath -Root $workspaceTamper -RelativePath ([string]$entry.Path)
        Assert-True ((Get-TestSha256 -Path $target) -ceq ([string]$entry.Sha256).ToLowerInvariant()) ('Failed rollback leaves other installed files untouched: ' + $entry.Path)
    }
    $tamperTxPath = Join-Path (Join-Path (Join-Path $workspaceTamper 'Tools\BaselineDemo\Backups') $tamperId) 'transaction.json'
    $tamperTx = Get-Content -LiteralPath $tamperTxPath -Raw -Encoding UTF8 | ConvertFrom-Json
    Assert-True ([string]$tamperTx.Status -ceq 'Installed') 'Refused rollback leaves transaction status Installed.'

    # Corrupt payloads are rejected before backup directories or target files are written.
    Copy-Item -LiteralPath $packageDirectory -Destination $corruptPackage -Recurse
    $corruptTarget = Get-TestPayloadPath -Root (Join-Path $corruptPackage 'payload') -RelativePath ([string]$entries[0].Path)
    [System.IO.File]::AppendAllText($corruptTarget,([Environment]::NewLine + 'CORRUPTED_PACKAGE_BYTES'),(New-Object System.Text.UTF8Encoding($false)))
    New-TestWorkspace -Root $workspaceCorrupt -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $corruptOriginalHashes = @{}
    foreach ($entry in $entries) {
        $target = Get-TestPayloadPath -Root $workspaceCorrupt -RelativePath ([string]$entry.Path)
        $corruptOriginalHashes[[string]$entry.Path] = Get-TestSha256 -Path $target
    }
    Assert-Throws { Invoke-TestInstall -Workspace $workspaceCorrupt -Package $corruptPackage } 'Installer rejects a corrupted payload before installation.'
    foreach ($entry in $entries) {
        $target = Get-TestPayloadPath -Root $workspaceCorrupt -RelativePath ([string]$entry.Path)
        Assert-True ((Get-TestSha256 -Path $target) -ceq $corruptOriginalHashes[[string]$entry.Path]) ('Corrupt package preflight leaves target byte-identical: ' + $entry.Path)
    }
    Assert-True (-not (Test-Path -LiteralPath (Join-Path $workspaceCorrupt 'Tools\BaselineDemo\Backups'))) 'Corrupt package preflight does not create a backup transaction.'

    Write-Host 'BASELINE DEMO PACKAGE TESTS PASS' -ForegroundColor Green
    Write-Host ('BASELINE_DEMO_PACKAGE_ASSERTION_COUNT: ' + $script:assertions)
}
catch {
    $failed = $true
    Write-Host ('BASELINE DEMO PACKAGE TEST FAILURE: ' + $_.Exception.Message) -ForegroundColor Red
    Write-Host $_.ScriptStackTrace -ForegroundColor DarkGray
}
finally {
    if (Test-Path -LiteralPath $tempRoot -PathType Container) {
        Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}

if ($failed) { exit 1 }
exit 0
