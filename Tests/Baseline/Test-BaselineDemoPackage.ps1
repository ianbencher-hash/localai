[CmdletBinding()]
param()

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$script:assertions = 0
$script:pathAssertions = 0
$script:transactionAssertions = 0
$script:crashAssertions = 0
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
    $installerPath = Join-Path $Package 'Install-BaselineDemo.ps1'
    $result = @(& $installerPath -WorkspaceRoot $Workspace)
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


function Assert-PathThrows {
    param([scriptblock]$Action,[string]$Message)
    $threw=$false
    try{& $Action}catch{$threw=$true}
    if(-not $threw){throw ('ASSERTION FAILED: '+$Message)}
    $script:pathAssertions++
    $script:assertions++
}
function Assert-TransactionThrows {
    param([scriptblock]$Action,[string]$Message)
    $threw=$false
    try{& $Action}catch{$threw=$true}
    if(-not $threw){throw ('ASSERTION FAILED: '+$Message)}
    $script:transactionAssertions++
    $script:assertions++
}
function Assert-CrashTrue {
    param([bool]$Condition,[string]$Message)
    if(-not $Condition){throw ('ASSERTION FAILED: '+$Message)}
    $script:crashAssertions++
    $script:assertions++
}
function Assert-PathTrue {
    param([bool]$Condition,[string]$Message)
    if(-not $Condition){throw ('ASSERTION FAILED: '+$Message)}
    $script:pathAssertions++
    $script:assertions++
}
function Assert-TransactionTrue {
    param([bool]$Condition,[string]$Message)
    if(-not $Condition){throw ('ASSERTION FAILED: '+$Message)}
    $script:transactionAssertions++
    $script:assertions++
}
function Invoke-TestRollbackDefault {
    param([string]$Workspace)
    & $script:rollback -WorkspaceRoot $Workspace | Out-Null
}
function New-TestJunction {
    param([string]$LinkPath,[string]$TargetPath)
    if(-not [System.IO.Directory]::Exists($TargetPath)){New-Item -ItemType Directory -Path $TargetPath -Force|Out-Null}
    if(Test-Path -LiteralPath $LinkPath){throw ('Junction path already exists: '+$LinkPath)}
    $command='mklink /J "'+$LinkPath+'" "'+$TargetPath+'"'
    $output=& $env:ComSpec /c $command 2>&1
    if($LASTEXITCODE -ne 0 -or -not [System.IO.Directory]::Exists($LinkPath)){throw ('Could not create required Windows junction: '+($output -join ' '))}
    $attributes=[System.IO.File]::GetAttributes($LinkPath)
    if(($attributes -band [System.IO.FileAttributes]::ReparsePoint) -eq 0){throw ('Created junction is not marked as a reparse point: '+$LinkPath)}
}
function Remove-TestJunction {
    param([string]$LinkPath)
    if([System.IO.Directory]::Exists($LinkPath)){
        $attributes=[System.IO.File]::GetAttributes($LinkPath)
        if(($attributes -band [System.IO.FileAttributes]::ReparsePoint) -eq 0){throw ('Refusing to remove a non-junction path as a test link: '+$LinkPath)}
        [System.IO.Directory]::Delete($LinkPath,$false)
    }
}
function Get-WorkspacePayloadHashes {
    param([string]$Workspace,[object[]]$Entries)
    $result=@{}
    foreach($entry in $Entries){
        $path=Get-TestPayloadPath -Root $Workspace -RelativePath ([string]$entry.Path)
        if(Test-Path -LiteralPath $path -PathType Leaf){$result[[string]$entry.Path]=Get-TestSha256 -Path $path}else{$result[[string]$entry.Path]='<MISSING>'}
    }
    return $result
}
function Assert-WorkspacePayloadHashes {
    param([string]$Workspace,[object[]]$Entries,[hashtable]$Expected,[string]$Context)
    foreach($entry in $Entries){
        $path=Get-TestPayloadPath -Root $Workspace -RelativePath ([string]$entry.Path)
        $actual='<MISSING>'
        if(Test-Path -LiteralPath $path -PathType Leaf){$actual=Get-TestSha256 -Path $path}
        Assert-TransactionTrue ($actual -ceq [string]$Expected[[string]$entry.Path]) ($Context+': '+$entry.Path)
    }
}
function Get-OutsideTreeHashes {
    param([string]$Root)
    $result=@{}
    if(Test-Path -LiteralPath $Root -PathType Container){
        foreach($file in @(Get-ChildItem -LiteralPath $Root -Recurse -File -Force)){
            $relative=$file.FullName.Substring($Root.TrimEnd('\').Length).TrimStart('\')
            $result[$relative]=Get-TestSha256 -Path $file.FullName
        }
    }
    return $result
}
function Assert-OutsideTreeHashes {
    param([string]$Root,[hashtable]$Expected,[string]$Context)
    $actual=Get-OutsideTreeHashes -Root $Root
    Assert-PathTrue ($actual.Count -eq $Expected.Count) ($Context+': outside file count unchanged')
    foreach($key in $Expected.Keys){Assert-PathTrue ($actual.ContainsKey($key) -and $actual[$key] -ceq $Expected[$key]) ($Context+': outside file unchanged '+$key)}
}
function Start-TestInstallerFailpoint {
    param([string]$Workspace,[string]$Package,[string]$Failpoint,[string]$MarkerPath)
    $installerPath=Join-Path $Package 'Install-BaselineDemo.ps1'
    $arguments='-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "'+$installerPath+'" -WorkspaceRoot "'+$Workspace+'" -TestMode -TestFailpoint '+$Failpoint+' -TestFailpointMarkerPath "'+$MarkerPath+'"'
    $prior=$env:LOCALAI_BASELINE_DEMO_TEST_MODE
    $env:LOCALAI_BASELINE_DEMO_TEST_MODE='ENABLED'
    $process=$null
    try{
        $process=Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -ArgumentList $arguments -PassThru -WindowStyle Hidden
        $seen=$false
        for($i=0;$i -lt 300;$i++){
            if([System.IO.File]::Exists($MarkerPath)){$seen=$true;break}
            if($process.HasExited){throw ('Installer child exited before failpoint '+$Failpoint+' with code '+$process.ExitCode)}
            Start-Sleep -Milliseconds 50
        }
        Assert-CrashTrue $seen ('Installer child reached hard-interruption failpoint '+$Failpoint)
        if(-not $process.HasExited){$process.Kill();$process.WaitForExit()}
        Assert-CrashTrue $process.HasExited ('Installer child was terminated at '+$Failpoint)
    }finally{
        if($null -ne $process -and -not $process.HasExited){$process.Kill();$process.WaitForExit()}
        if($null -eq $prior){Remove-Item Env:LOCALAI_BASELINE_DEMO_TEST_MODE -ErrorAction SilentlyContinue}else{$env:LOCALAI_BASELINE_DEMO_TEST_MODE=$prior}
    }
}
function Get-TestTransactionDirectory {
    param([string]$Workspace,[string]$InstallId)
    Join-Path (Join-Path (Join-Path $Workspace 'Tools\BaselineDemo') 'Backups') $InstallId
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
    $script:installer = Join-Path $packageDirectory 'Install-BaselineDemo.ps1'
    $script:rollback = Join-Path $packageDirectory 'Rollback-BaselineDemo.ps1'
    $guardPath = Join-Path $packageDirectory 'BaselineDemoFilesystem.ps1'
    Assert-True (Test-Path -LiteralPath $guardPath -PathType Leaf) 'Package includes the shared filesystem guard.'


    $manifestPath = Join-Path $packageDirectory 'manifest.json'
    $manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
    Assert-True ([string]$manifest.PackageId -ceq 'LOCALAI_BASELINE_QWEN_RPG_DEMO') 'Manifest package identity is exact.'
    Assert-True ([string]$manifest.PackageVersion -ceq '0.1.1') 'Manifest records the explicit demo package version.'
    $supportFiles = @($manifest.SupportFiles)
    Assert-True ($supportFiles.Count -eq 1 -and [string]$supportFiles[0].Path -ceq 'BaselineDemoFilesystem.ps1') 'Manifest identifies exactly one shared filesystem support file.'
    Assert-True ([Int64](Get-Item -LiteralPath $guardPath).Length -eq [Int64]$supportFiles[0].Bytes) 'Shared filesystem guard byte count matches its manifest.'
    Assert-True ((Get-TestSha256 -Path $guardPath) -ceq ([string]$supportFiles[0].Sha256).ToLowerInvariant()) 'Shared filesystem guard SHA-256 matches its manifest.'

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
    Assert-True ($receipt.Contains('SupportFile: BaselineDemoFilesystem.ps1')) 'External receipt identifies and hashes the shared filesystem guard.'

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
