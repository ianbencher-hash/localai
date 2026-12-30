[CmdletBinding()]
param()

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$script:assertions = 0
$script:pathAssertions = 0
$script:transactionAssertions = 0
$script:crashAssertions = 0
$script:testJunctions = New-Object System.Collections.ArrayList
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
function Invoke-TestInstallFileBoundary {
    param([string]$Workspace,[string]$Package,[string]$PackageRoot)
    $installerPath=Join-Path $Package 'Install-BaselineDemo.ps1'
    $powershellPath=Join-Path $PSHOME 'powershell.exe'
    if($PSBoundParameters.ContainsKey('PackageRoot')){
        $output=@(& $powershellPath -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $installerPath -WorkspaceRoot $Workspace -PackageRoot $PackageRoot 2>&1)
    }else{
        $output=@(& $powershellPath -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $installerPath -WorkspaceRoot $Workspace 2>&1)
    }
    $exitCode=$LASTEXITCODE
    if($exitCode -ne 0){throw ('Production powershell.exe -File installer exited with code '+$exitCode+'. Output: '+($output|Out-String))}
    $id=[string]($output|ForEach-Object{[string]$_}|Where-Object{$_ -match '^[0-9a-fA-F]{32}$'}|Select-Object -Last 1)
    if($id -notmatch '^[0-9a-fA-F]{32}$'){throw ('Production powershell.exe -File installer returned no valid InstallId. Output: '+($output|Out-String))}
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
    [void]$script:testJunctions.Add($LinkPath)
}
function Remove-TestJunction {
    param([string]$LinkPath)
    if([System.IO.File]::Exists($LinkPath)){
        $attributes=[System.IO.File]::GetAttributes($LinkPath)
        if(($attributes -band [System.IO.FileAttributes]::ReparsePoint) -eq 0){throw ('Refusing to remove a non-symbolic file path as a test link: '+$LinkPath)}
        [System.IO.File]::Delete($LinkPath)
    }elseif([System.IO.Directory]::Exists($LinkPath)){
        $attributes=[System.IO.File]::GetAttributes($LinkPath)
        if(($attributes -band [System.IO.FileAttributes]::ReparsePoint) -eq 0){throw ('Refusing to remove a non-junction path as a test link: '+$LinkPath)}
        [System.IO.Directory]::Delete($LinkPath,$false)
    }
    for($i=$script:testJunctions.Count-1;$i -ge 0;$i--){if([string]$script:testJunctions[$i] -ieq $LinkPath){$script:testJunctions.RemoveAt($i)}}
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
    $stdoutPath=$MarkerPath+'.stdout.log'
    $stderrPath=$MarkerPath+'.stderr.log'
    function ConvertTo-TestPowerShellLiteral {
        param([string]$Value)
        return ("'" + $Value.Replace("'","''") + "'")
    }
    $wrapperPath=$MarkerPath+'.child.ps1'
    $wrapperBody='$env:LOCALAI_BASELINE_DEMO_TEST_MODE=''ENABLED''; $ErrorActionPreference=''Stop''; try { Write-Output (''FAILPOINT_CHILD_ARGS workspace=''+ '+(ConvertTo-TestPowerShellLiteral -Value $Workspace)+
        '+ '' marker=''+ '+(ConvertTo-TestPowerShellLiteral -Value $MarkerPath)+
        '+ '' failpoint=''+ '+(ConvertTo-TestPowerShellLiteral -Value $Failpoint)+
        '); & '+(ConvertTo-TestPowerShellLiteral -Value $installerPath)+
        ' -WorkspaceRoot '+(ConvertTo-TestPowerShellLiteral -Value $Workspace)+
        ' -TestMode -TestFailpoint '+(ConvertTo-TestPowerShellLiteral -Value $Failpoint)+
        ' -TestFailpointMarkerPath '+(ConvertTo-TestPowerShellLiteral -Value $MarkerPath)+
        ' } catch { [Console]::Error.WriteLine(''FAILPOINT_CHILD_EXCEPTION: ''+$_.Exception.ToString()); [Console]::Error.WriteLine(''FAILPOINT_CHILD_STACK: ''+$_.ScriptStackTrace); exit 97 }'
    [System.IO.File]::WriteAllText($wrapperPath,$wrapperBody,(New-Object System.Text.UTF8Encoding($false)))
    $arguments=@('-NoLogo','-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-File','"'+$wrapperPath+'"')
    $prior=$env:LOCALAI_BASELINE_DEMO_TEST_MODE
    $env:LOCALAI_BASELINE_DEMO_TEST_MODE='ENABLED'
    $process=$null
    try{
        $process=Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -ArgumentList $arguments -WorkingDirectory $Package -PassThru -WindowStyle Hidden -RedirectStandardOutput $stdoutPath -RedirectStandardError $stderrPath
        $seen=$false
        for($i=0;$i -lt 300;$i++){
            if([System.IO.File]::Exists($MarkerPath)){$seen=$true;break}
            if($process.HasExited){
                $out='';$err=''
                if(Test-Path -LiteralPath $stdoutPath){$out=Get-Content -LiteralPath $stdoutPath -Raw}
                if(Test-Path -LiteralPath $stderrPath){$err=Get-Content -LiteralPath $stderrPath -Raw}
                throw ('Installer child exited before failpoint '+$Failpoint+' with code '+$process.ExitCode+'. stdout='+$out+' stderr='+$err)
            }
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
$workspaceFileDefault = Join-Path $tempRoot 'WorkspaceFileDefault'
$workspaceFileExplicit = Join-Path $tempRoot 'WorkspaceFileExplicit'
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
    Assert-True ([string]$manifest.PackageVersion -ceq '0.1.2') 'Manifest records the explicit demo package version.'
    $supportFiles = @($manifest.SupportFiles)
    Assert-True ($supportFiles.Count -eq 1 -and [string]$supportFiles[0].Path -ceq 'BaselineDemoFilesystem.ps1') 'Manifest identifies exactly one shared filesystem support file.'
    Assert-True ([Int64](Get-Item -LiteralPath $guardPath).Length -eq [Int64]$supportFiles[0].Bytes) 'Shared filesystem guard byte count matches its manifest.'
    Assert-True ((Get-TestSha256 -Path $guardPath) -ceq ([string]$supportFiles[0].Sha256).ToLowerInvariant()) 'Shared filesystem guard SHA-256 matches its manifest.'

    Assert-True ([int]$manifest.SchemaVersion -eq 1) 'Manifest schema version is supported.'
    Assert-True ([string]$manifest.SourceCommit -match '^[0-9a-f]{40}$') 'Manifest records a full source commit.'
    Assert-True ([string]$manifest.SourceBranch -ceq 'baseline-qwen-chat-rpg-2026-12-30-pkgroot-fix') 'Manifest records the controlled PackageRoot-correction branch.'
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

    # Exercise the production Windows PowerShell 5.1 -File boundary with PackageRoot omitted.
    # A full install and official rollback proves the default resolves to the package directory.
    New-TestWorkspace -Root $workspaceFileDefault -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $fileDefaultOriginalHashes=Get-WorkspacePayloadHashes -Workspace $workspaceFileDefault -Entries $entries
    $fileDefaultId=Invoke-TestInstallFileBoundary -Workspace $workspaceFileDefault -Package $packageDirectory
    Assert-InstalledPayload -Workspace $workspaceFileDefault -Entries $entries
    $fileDefaultTxPath=Join-Path (Get-TestTransactionDirectory -Workspace $workspaceFileDefault -InstallId $fileDefaultId) 'transaction.json'
    $fileDefaultTx=Get-Content -LiteralPath $fileDefaultTxPath -Raw -Encoding UTF8 | ConvertFrom-Json
    Assert-True ([string]$fileDefaultTx.Status -ceq 'Installed') 'Production -File launch without PackageRoot reaches Installed state.'
    Invoke-TestRollback -Workspace $workspaceFileDefault -InstallId $fileDefaultId
    Assert-WorkspacePayloadHashes -Workspace $workspaceFileDefault -Entries $entries -Expected $fileDefaultOriginalHashes -Context 'Production -File default-root install/rollback restores original bytes'
    $fileDefaultTxAfter=Get-Content -LiteralPath $fileDefaultTxPath -Raw -Encoding UTF8 | ConvertFrom-Json
    Assert-True ([string]$fileDefaultTxAfter.Status -ceq 'RolledBack') 'Production -File default-root cycle completes official rollback.'

    # Also exercise the explicit PackageRoot argument over the same external process boundary.
    New-TestWorkspace -Root $workspaceFileExplicit -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $fileExplicitOriginalHashes=Get-WorkspacePayloadHashes -Workspace $workspaceFileExplicit -Entries $entries
    $fileExplicitId=Invoke-TestInstallFileBoundary -Workspace $workspaceFileExplicit -Package $packageDirectory -PackageRoot $packageDirectory
    Assert-InstalledPayload -Workspace $workspaceFileExplicit -Entries $entries
    $fileExplicitTxPath=Join-Path (Get-TestTransactionDirectory -Workspace $workspaceFileExplicit -InstallId $fileExplicitId) 'transaction.json'
    $fileExplicitTx=Get-Content -LiteralPath $fileExplicitTxPath -Raw -Encoding UTF8 | ConvertFrom-Json
    Assert-True ([string]$fileExplicitTx.Status -ceq 'Installed') 'Production -File launch accepts an explicit PackageRoot.'
    Invoke-TestRollback -Workspace $workspaceFileExplicit -InstallId $fileExplicitId
    Assert-WorkspacePayloadHashes -Workspace $workspaceFileExplicit -Entries $entries -Expected $fileExplicitOriginalHashes -Context 'Production -File explicit-root install/rollback restores original bytes'
    $fileExplicitTxAfter=Get-Content -LiteralPath $fileExplicitTxPath -Raw -Encoding UTF8 | ConvertFrom-Json
    Assert-True ([string]$fileExplicitTxAfter.Status -ceq 'RolledBack') 'Production -File explicit-root cycle completes official rollback.'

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


    # Transaction metadata is untrusted input. Every malformed identity/path/list field
    # must be rejected before a target or transaction backup is changed.
    $workspaceTxTamper = Join-Path $tempRoot 'WorkspaceTransactionTamper'
    New-TestWorkspace -Root $workspaceTxTamper -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $txTamperId = Invoke-TestInstall -Workspace $workspaceTxTamper -Package $packageDirectory
    $txTamperDirectory = Get-TestTransactionDirectory -Workspace $workspaceTxTamper -InstallId $txTamperId
    $txTamperPath = Join-Path $txTamperDirectory 'transaction.json'
    $pristineTransactionText = [System.IO.File]::ReadAllText($txTamperPath,[Text.Encoding]::UTF8)
    $pristineTransactionHash = Get-TestSha256 -Path $txTamperPath
    $txTargetHashes = Get-WorkspacePayloadHashes -Workspace $workspaceTxTamper -Entries $entries
    $transactionCases = @(
        [pscustomobject]@{Name='InstallId';Mutator={param($t)$t.InstallId='11111111111111111111111111111111'}},
        [pscustomobject]@{Name='PackageId';Mutator={param($t)$t.PackageId='FOREIGN_PACKAGE'}},
        [pscustomobject]@{Name='PackageVersion';Mutator={param($t)$t.PackageVersion='9.9.9'}},
        [pscustomobject]@{Name='WorkspaceRoot';Mutator={param($t)$t.WorkspaceRoot=([string]$t.WorkspaceRoot+'\redirected')}},
        [pscustomobject]@{Name='SchemaVersion';Mutator={param($t)$t.SchemaVersion=99}},
        [pscustomobject]@{Name='Status';Mutator={param($t)$t.Status='UnknownRecoveryState'}},
        [pscustomobject]@{Name='SourceCommit';Mutator={param($t)$t.SourceCommit='NOT_A_COMMIT_SHA'}},
        [pscustomobject]@{Name='TransactionIdentityDigest';Mutator={param($t)$t.TransactionIdentitySha256=('0'*64)}},
        [pscustomobject]@{Name='TargetPath';Mutator={param($t)$t.Files[0].RelativePath='../../outside.txt'}},
        [pscustomobject]@{Name='BackupPath';Mutator={param($t)$t.Files[0].BackupRelativePath='../../foreign/backup.bin'}},
        [pscustomobject]@{Name='DuplicateFile';Mutator={param($t)$t.Files[1].RelativePath=$t.Files[0].RelativePath}},
        [pscustomobject]@{Name='MissingFile';Mutator={param($t)$t.Files=@($t.Files|Select-Object -Skip 1)}},
        [pscustomobject]@{Name='ExtraFile';Mutator={param($t)$t.Files=@($t.Files)+@($t.Files[0])}},
        [pscustomobject]@{Name='MalformedInstalledHash';Mutator={param($t)$t.Files[0].InstalledSha256='NOT_A_SHA256'}},
        [pscustomobject]@{Name='MalformedOriginalHash';Mutator={param($t)$t.Files[0].OriginalSha256='BAD'}}
    )
    foreach($case in $transactionCases){
        $badTransaction=ConvertFrom-Json -InputObject $pristineTransactionText
        & $case.Mutator $badTransaction
        $badText=ConvertTo-Json -InputObject $badTransaction -Depth 40
        [System.IO.File]::WriteAllText($txTamperPath,$badText,(New-Object System.Text.UTF8Encoding($false)))
        Assert-TransactionThrows { Invoke-TestRollback -Workspace $workspaceTxTamper -InstallId $txTamperId } ('Tampered transaction '+$case.Name+' is rejected.')
        Assert-WorkspacePayloadHashes -Workspace $workspaceTxTamper -Entries $entries -Expected $txTargetHashes -Context ('Transaction '+$case.Name+' rejection leaves every target unchanged')
        [System.IO.File]::WriteAllText($txTamperPath,$pristineTransactionText,(New-Object System.Text.UTF8Encoding($false)))
        Assert-TransactionTrue ((Get-TestSha256 -Path $txTamperPath) -ceq $pristineTransactionHash) ('Transaction '+$case.Name+' test restores exact metadata bytes.')
    }
    $txOriginalBackupPath=Get-TestPayloadPath -Root (Join-Path $txTamperDirectory 'original') -RelativePath ([string]$entries[0].Path)
    $txOriginalBackupBytes=[System.IO.File]::ReadAllBytes($txOriginalBackupPath)
    [System.IO.File]::AppendAllText($txOriginalBackupPath,([Environment]::NewLine+'TAMPERED_BACKUP_BYTES'),(New-Object System.Text.UTF8Encoding($false)))
    Assert-TransactionThrows { Invoke-TestRollback -Workspace $workspaceTxTamper -InstallId $txTamperId } 'Changed backup bytes are rejected before target mutation.'
    Assert-WorkspacePayloadHashes -Workspace $workspaceTxTamper -Entries $entries -Expected $txTargetHashes -Context 'Changed backup rejection leaves all targets unchanged'
    [System.IO.File]::WriteAllBytes($txOriginalBackupPath,$txOriginalBackupBytes)
    Assert-TransactionTrue ((Get-TestSha256 -Path $txOriginalBackupPath) -ceq [string]$((ConvertFrom-Json -InputObject $pristineTransactionText).Files[0].OriginalSha256)) 'Original backup bytes are restored after the tamper test.'
    Assert-TransactionTrue ((Get-TestSha256 -Path $txTamperPath) -ceq $pristineTransactionHash) 'Transaction record remains byte-identical after all tamper cases.'

    # Component-wise reparse-point adversaries. Junctions are mandatory on Windows;
    # no symbolic-link privilege/developer-mode assumption is made.
    . $guardPath
    $packageAlias=Join-Path $tempRoot 'PackageRootJunction'
    New-TestJunction -LinkPath $packageAlias -TargetPath $packageDirectory
    Assert-PathThrows { [void](Assert-BaselineDemoNoReparsePoints -Path $packageAlias) } 'Package-root junction is rejected by component-wise containment.'
    Assert-PathThrows { [void](Get-BaselineDemoContainedPath -Root $packageAlias -RelativePath 'manifest.json' -Label 'Package root adversary') } 'Package manifest reads cannot traverse a package-root junction.'
    Remove-TestJunction -LinkPath $packageAlias

    $packageReparse=Join-Path $tempRoot 'PackagePayloadReparse'
    New-Item -ItemType Directory -Path $packageReparse -Force|Out-Null
    Copy-Item -Path (Join-Path $packageDirectory '*') -Destination $packageReparse -Recurse -Force
    $outsidePayload=Join-Path $tempRoot 'OutsidePackagePayload'
    $payloadLauncher=Join-Path (Join-Path $packageReparse 'payload') 'Launcher'
    Copy-Item -LiteralPath $payloadLauncher -Destination $outsidePayload -Recurse -Force
    Remove-Item -LiteralPath $payloadLauncher -Recurse -Force
    New-TestJunction -LinkPath $payloadLauncher -TargetPath $outsidePayload
    $outsidePayloadHashes=Get-OutsideTreeHashes -Root $outsidePayload
    $workspacePayloadRedirect=Join-Path $tempRoot 'WorkspacePayloadRedirect'
    New-TestWorkspace -Root $workspacePayloadRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $workspacePayloadBefore=Get-WorkspacePayloadHashes -Workspace $workspacePayloadRedirect -Entries $entries
    Assert-PathThrows { Invoke-TestInstall -Workspace $workspacePayloadRedirect -Package $packageReparse } 'Payload ancestor junction is rejected before payload bytes are consumed.'
    Assert-OutsideTreeHashes -Root $outsidePayload -Expected $outsidePayloadHashes -Context 'Payload junction rejection leaves outside package files unchanged'
    Assert-WorkspacePayloadHashes -Workspace $workspacePayloadRedirect -Entries $entries -Expected $workspacePayloadBefore -Context 'Payload junction rejection leaves workspace targets unchanged'
    Assert-PathTrue (-not (Test-Path -LiteralPath (Join-Path $workspacePayloadRedirect 'Tools\BaselineDemo\Backups'))) 'Payload junction rejection creates no workspace backup transaction.'
    Remove-TestJunction -LinkPath $payloadLauncher

    $workspaceRootActual=Join-Path $tempRoot 'WorkspaceRootActual'
    New-TestWorkspace -Root $workspaceRootActual -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $workspaceRootAlias=Join-Path $tempRoot 'WorkspaceRootJunction'
    New-TestJunction -LinkPath $workspaceRootAlias -TargetPath $workspaceRootActual
    $workspaceRootBefore=Get-WorkspacePayloadHashes -Workspace $workspaceRootActual -Entries $entries
    Assert-PathThrows { Invoke-TestInstall -Workspace $workspaceRootAlias -Package $packageDirectory } 'Workspace-root junction is rejected before installation.'
    Assert-WorkspacePayloadHashes -Workspace $workspaceRootActual -Entries $entries -Expected $workspaceRootBefore -Context 'Workspace-root junction rejection leaves all targets unchanged'
    Remove-TestJunction -LinkPath $workspaceRootAlias

    $workspaceTargetRedirect=Join-Path $tempRoot 'WorkspaceTargetRedirect'
    New-TestWorkspace -Root $workspaceTargetRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $launcherTarget=Join-Path $workspaceTargetRedirect 'Launcher'
    $outsideWorkspaceTarget=Join-Path $tempRoot 'OutsideWorkspaceTarget'
    Move-Item -LiteralPath $launcherTarget -Destination $outsideWorkspaceTarget
    New-TestJunction -LinkPath $launcherTarget -TargetPath $outsideWorkspaceTarget
    $outsideTargetHashes=Get-OutsideTreeHashes -Root $outsideWorkspaceTarget
    Assert-PathThrows { Invoke-TestInstall -Workspace $workspaceTargetRedirect -Package $packageDirectory } 'Workspace target ancestor junction is rejected before any replacement.'
    Assert-OutsideTreeHashes -Root $outsideWorkspaceTarget -Expected $outsideTargetHashes -Context 'Workspace target junction rejection performs no outside write'
    Remove-TestJunction -LinkPath $launcherTarget
    Move-Item -LiteralPath $outsideWorkspaceTarget -Destination $launcherTarget

    $workspaceBackupRedirect=Join-Path $tempRoot 'WorkspaceBackupRedirect'
    New-TestWorkspace -Root $workspaceBackupRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $workspaceBackupBase=Join-Path $workspaceBackupRedirect 'Tools\BaselineDemo'
    New-Item -ItemType Directory -Path $workspaceBackupBase -Force|Out-Null
    $outsideBackups=Join-Path $tempRoot 'OutsideBackups'
    New-Item -ItemType Directory -Path $outsideBackups -Force|Out-Null
    $backupJunction=Join-Path $workspaceBackupBase 'Backups'
    New-TestJunction -LinkPath $backupJunction -TargetPath $outsideBackups
    $outsideBackupsBefore=Get-OutsideTreeHashes -Root $outsideBackups
    $workspaceBackupBefore=Get-WorkspacePayloadHashes -Workspace $workspaceBackupRedirect -Entries $entries
    Assert-PathThrows { Invoke-TestInstall -Workspace $workspaceBackupRedirect -Package $packageDirectory } 'Backups ancestor junction is rejected before a backup can be written.'
    Assert-OutsideTreeHashes -Root $outsideBackups -Expected $outsideBackupsBefore -Context 'Backups junction rejection performs no outside write'
    Assert-WorkspacePayloadHashes -Workspace $workspaceBackupRedirect -Entries $entries -Expected $workspaceBackupBefore -Context 'Backups junction rejection leaves targets unchanged'
    Remove-TestJunction -LinkPath $backupJunction

    $workspaceStageRedirect=Join-Path $tempRoot 'WorkspaceStageRedirect'
    New-TestWorkspace -Root $workspaceStageRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $workspaceStageBase=Join-Path $workspaceStageRedirect 'Tools\BaselineDemo'
    New-Item -ItemType Directory -Path $workspaceStageBase -Force|Out-Null
    $outsideStaging=Join-Path $tempRoot 'OutsideStaging'
    New-Item -ItemType Directory -Path $outsideStaging -Force|Out-Null
    $stagingJunction=Join-Path $workspaceStageBase 'Staging'
    New-TestJunction -LinkPath $stagingJunction -TargetPath $outsideStaging
    $outsideStagingBefore=Get-OutsideTreeHashes -Root $outsideStaging
    $workspaceStageBefore=Get-WorkspacePayloadHashes -Workspace $workspaceStageRedirect -Entries $entries
    Assert-PathThrows { Invoke-TestInstall -Workspace $workspaceStageRedirect -Package $packageDirectory } 'Staging ancestor junction is rejected before staging bytes are written.'
    Assert-OutsideTreeHashes -Root $outsideStaging -Expected $outsideStagingBefore -Context 'Staging junction rejection performs no outside write'
    Assert-WorkspacePayloadHashes -Workspace $workspaceStageRedirect -Entries $entries -Expected $workspaceStageBefore -Context 'Staging junction rejection leaves targets unchanged'
    Remove-TestJunction -LinkPath $stagingJunction

    # Rollback independently rejects backup and target ancestor junctions before
    # changing any installed payload bytes.
    $workspaceRollbackBackupRedirect=Join-Path $tempRoot 'WorkspaceRollbackBackupRedirect'
    New-TestWorkspace -Root $workspaceRollbackBackupRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $rollbackBackupId=Invoke-TestInstall -Workspace $workspaceRollbackBackupRedirect -Package $packageDirectory
    $rollbackBackupTx=Get-TestTransactionDirectory -Workspace $workspaceRollbackBackupRedirect -InstallId $rollbackBackupId
    $rollbackOriginal=Join-Path $rollbackBackupTx 'original'
    $outsideRollbackBackup=Join-Path $tempRoot 'OutsideRollbackBackup'
    Move-Item -LiteralPath $rollbackOriginal -Destination $outsideRollbackBackup
    New-TestJunction -LinkPath $rollbackOriginal -TargetPath $outsideRollbackBackup
    $outsideRollbackBackupHashes=Get-OutsideTreeHashes -Root $outsideRollbackBackup
    $rollbackBackupTargetHashes=Get-WorkspacePayloadHashes -Workspace $workspaceRollbackBackupRedirect -Entries $entries
    Assert-PathThrows { Invoke-TestRollback -Workspace $workspaceRollbackBackupRedirect -InstallId $rollbackBackupId } 'Rollback refuses a junction at the original-backup ancestor.'
    Assert-OutsideTreeHashes -Root $outsideRollbackBackup -Expected $outsideRollbackBackupHashes -Context 'Rollback backup junction rejection leaves external backups unchanged'
    Assert-WorkspacePayloadHashes -Workspace $workspaceRollbackBackupRedirect -Entries $entries -Expected $rollbackBackupTargetHashes -Context 'Rollback backup junction rejection leaves targets unchanged'
    Remove-TestJunction -LinkPath $rollbackOriginal
    Move-Item -LiteralPath $outsideRollbackBackup -Destination $rollbackOriginal
    Invoke-TestRollback -Workspace $workspaceRollbackBackupRedirect -InstallId $rollbackBackupId

    $workspaceRollbackTargetRedirect=Join-Path $tempRoot 'WorkspaceRollbackTargetRedirect'
    New-TestWorkspace -Root $workspaceRollbackTargetRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $rollbackTargetId=Invoke-TestInstall -Workspace $workspaceRollbackTargetRedirect -Package $packageDirectory
    $rollbackLauncher=Join-Path $workspaceRollbackTargetRedirect 'Launcher'
    $outsideRollbackTarget=Join-Path $tempRoot 'OutsideRollbackTarget'
    Move-Item -LiteralPath $rollbackLauncher -Destination $outsideRollbackTarget
    New-TestJunction -LinkPath $rollbackLauncher -TargetPath $outsideRollbackTarget
    $outsideRollbackTargetHashes=Get-OutsideTreeHashes -Root $outsideRollbackTarget
    Assert-PathThrows { Invoke-TestRollback -Workspace $workspaceRollbackTargetRedirect -InstallId $rollbackTargetId } 'Rollback refuses a target-ancestor junction before replacing or removing files.'
    Assert-OutsideTreeHashes -Root $outsideRollbackTarget -Expected $outsideRollbackTargetHashes -Context 'Rollback target junction rejection leaves outside files unchanged'
    Remove-TestJunction -LinkPath $rollbackLauncher
    Move-Item -LiteralPath $outsideRollbackTarget -Destination $rollbackLauncher
    Invoke-TestRollback -Workspace $workspaceRollbackTargetRedirect -InstallId $rollbackTargetId

    # Transaction-directory junctions are rejected during discovery before records
    # or targets are followed.
    $workspaceTransactionDirectoryRedirect=Join-Path $tempRoot 'WorkspaceTransactionDirectoryRedirect'
    New-TestWorkspace -Root $workspaceTransactionDirectoryRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $transactionDirectoryId=Invoke-TestInstall -Workspace $workspaceTransactionDirectoryRedirect -Package $packageDirectory
    $transactionDirectory=Get-TestTransactionDirectory -Workspace $workspaceTransactionDirectoryRedirect -InstallId $transactionDirectoryId
    $outsideTransactionDirectory=Join-Path $tempRoot 'OutsideTransactionDirectory'
    Move-Item -LiteralPath $transactionDirectory -Destination $outsideTransactionDirectory
    New-TestJunction -LinkPath $transactionDirectory -TargetPath $outsideTransactionDirectory
    $outsideTransactionHashes=Get-OutsideTreeHashes -Root $outsideTransactionDirectory
    $transactionDirectoryTargets=Get-WorkspacePayloadHashes -Workspace $workspaceTransactionDirectoryRedirect -Entries $entries
    Assert-PathThrows { Invoke-TestRollback -Workspace $workspaceTransactionDirectoryRedirect -InstallId $transactionDirectoryId } 'Transaction-directory junction is rejected before transaction.json is read.'
    Assert-OutsideTreeHashes -Root $outsideTransactionDirectory -Expected $outsideTransactionHashes -Context 'Transaction-directory junction rejection leaves external transaction bytes unchanged'
    Assert-WorkspacePayloadHashes -Workspace $workspaceTransactionDirectoryRedirect -Entries $entries -Expected $transactionDirectoryTargets -Context 'Transaction-directory junction rejection leaves targets unchanged'
    Remove-TestJunction -LinkPath $transactionDirectory
    Move-Item -LiteralPath $outsideTransactionDirectory -Destination $transactionDirectory
    Invoke-TestRollback -Workspace $workspaceTransactionDirectoryRedirect -InstallId $transactionDirectoryId

    # Rollback preflights both deterministic restore temp and replacement-backup
    # leaf paths before changing any of the seven targets.
    $workspaceRestoreTempRedirect=Join-Path $tempRoot 'WorkspaceRestoreTempRedirect'
    New-TestWorkspace -Root $workspaceRestoreTempRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $restoreTempId=Invoke-TestInstall -Workspace $workspaceRestoreTempRedirect -Package $packageDirectory
    $restoreTempTarget=Get-TestPayloadPath -Root $workspaceRestoreTempRedirect -RelativePath ([string]$entries[0].Path)
    $restoreTempPath=$restoreTempTarget+'.restore-'+$restoreTempId
    $outsideRestoreTemp=Join-Path $tempRoot 'OutsideRestoreTemp'
    New-Item -ItemType Directory -Path $outsideRestoreTemp -Force|Out-Null
    New-TestJunction -LinkPath $restoreTempPath -TargetPath $outsideRestoreTemp
    $outsideRestoreTempHashes=Get-OutsideTreeHashes -Root $outsideRestoreTemp
    $restoreTempTargets=Get-WorkspacePayloadHashes -Workspace $workspaceRestoreTempRedirect -Entries $entries
    Assert-PathThrows { Invoke-TestRollback -Workspace $workspaceRestoreTempRedirect -InstallId $restoreTempId } 'Rollback restore-temp junction is rejected during the all-target preflight.'
    Assert-OutsideTreeHashes -Root $outsideRestoreTemp -Expected $outsideRestoreTempHashes -Context 'Restore-temp junction rejection leaves outside directory unchanged'
    Assert-WorkspacePayloadHashes -Workspace $workspaceRestoreTempRedirect -Entries $entries -Expected $restoreTempTargets -Context 'Restore-temp junction rejection leaves every target unchanged'
    Remove-TestJunction -LinkPath $restoreTempPath
    Invoke-TestRollback -Workspace $workspaceRestoreTempRedirect -InstallId $restoreTempId

    $workspaceReplaceBackupRedirect=Join-Path $tempRoot 'WorkspaceReplaceBackupRedirect'
    New-TestWorkspace -Root $workspaceReplaceBackupRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $replaceBackupId=Invoke-TestInstall -Workspace $workspaceReplaceBackupRedirect -Package $packageDirectory
    $replaceBackupTarget=Get-TestPayloadPath -Root $workspaceReplaceBackupRedirect -RelativePath ([string]$entries[0].Path)
    $replaceBackupPath=$replaceBackupTarget+'.rollback-replacement-backup-'+$replaceBackupId
    $outsideReplaceBackup=Join-Path $tempRoot 'OutsideReplaceBackup'
    New-Item -ItemType Directory -Path $outsideReplaceBackup -Force|Out-Null
    New-TestJunction -LinkPath $replaceBackupPath -TargetPath $outsideReplaceBackup
    $outsideReplaceBackupHashes=Get-OutsideTreeHashes -Root $outsideReplaceBackup
    $replaceBackupTargets=Get-WorkspacePayloadHashes -Workspace $workspaceReplaceBackupRedirect -Entries $entries
    Assert-PathThrows { Invoke-TestRollback -Workspace $workspaceReplaceBackupRedirect -InstallId $replaceBackupId } 'Rollback replacement-backup junction is rejected during the all-target preflight.'
    Assert-OutsideTreeHashes -Root $outsideReplaceBackup -Expected $outsideReplaceBackupHashes -Context 'Replacement-backup junction rejection leaves outside directory unchanged'
    Assert-WorkspacePayloadHashes -Workspace $workspaceReplaceBackupRedirect -Entries $entries -Expected $replaceBackupTargets -Context 'Replacement-backup junction rejection leaves every target unchanged'
    Remove-TestJunction -LinkPath $replaceBackupPath
    Invoke-TestRollback -Workspace $workspaceReplaceBackupRedirect -InstallId $replaceBackupId

    # Directory symbolic links are tested when the runner permits their creation;
    # junction coverage above is mandatory and does not rely on that privilege.
    $symbolTarget=Join-Path $tempRoot 'SymbolicLinkTarget'
    $symbolLink=Join-Path $tempRoot 'SymbolicLinkProbe'
    New-Item -ItemType Directory -Path $symbolTarget -Force|Out-Null
    $symbolCreated=$false
    try{
        New-Item -ItemType SymbolicLink -Path $symbolLink -Target $symbolTarget -ErrorAction Stop|Out-Null
        $symbolCreated=$true
    }catch{
        Write-Host ('SYMBOLIC_LINK_TEST_SKIPPED: '+$_.Exception.Message) -ForegroundColor DarkYellow
    }
    if($symbolCreated){
        [void]$script:testJunctions.Add($symbolLink)
        Assert-PathThrows { [void](Assert-BaselineDemoNoReparsePoints -Path $symbolLink) } 'Available directory symbolic links are rejected.'
        Remove-TestJunction -LinkPath $symbolLink
    }
    $outsideSymbolicFile=Join-Path $tempRoot 'OutsideSymbolicFile.txt'
    [System.IO.File]::WriteAllText($outsideSymbolicFile,'outside-file-link-target',(New-Object System.Text.UTF8Encoding($false)))
    $symbolFile=Join-Path $tempRoot 'SymbolicFileProbe.txt'
    $symbolFileCreated=$false
    try{
        New-Item -ItemType SymbolicLink -Path $symbolFile -Target $outsideSymbolicFile -ErrorAction Stop|Out-Null
        $symbolFileCreated=$true
    }catch{
        Write-Host ('FILE_SYMBOLIC_LINK_TEST_SKIPPED: '+$_.Exception.Message) -ForegroundColor DarkYellow
    }
    if($symbolFileCreated){
        [void]$script:testJunctions.Add($symbolFile)
        Assert-PathThrows { [void](Assert-BaselineDemoNoReparsePoints -Path $symbolFile) } 'Available file symbolic links are rejected.'
        Remove-TestJunction -LinkPath $symbolFile
    }

    # When Windows permits file symbolic links, protect transaction.json itself as well.
    $workspaceTransactionFileLink=Join-Path $tempRoot 'WorkspaceTransactionFileLink'
    New-TestWorkspace -Root $workspaceTransactionFileLink -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $transactionFileLinkId=Invoke-TestInstall -Workspace $workspaceTransactionFileLink -Package $packageDirectory
    $transactionFileLinkDirectory=Get-TestTransactionDirectory -Workspace $workspaceTransactionFileLink -InstallId $transactionFileLinkId
    $transactionFileLinkPath=Join-Path $transactionFileLinkDirectory 'transaction.json'
    $outsideTransactionFile=Join-Path $tempRoot 'OutsideTransactionRecord.json'
    Move-Item -LiteralPath $transactionFileLinkPath -Destination $outsideTransactionFile
    $transactionFileLinkCreated=$false
    try{
        New-Item -ItemType SymbolicLink -Path $transactionFileLinkPath -Target $outsideTransactionFile -ErrorAction Stop|Out-Null
        $transactionFileLinkCreated=$true
    }catch{
        Write-Host ('TRANSACTION_FILE_SYMLINK_TEST_SKIPPED: '+$_.Exception.Message) -ForegroundColor DarkYellow
        Move-Item -LiteralPath $outsideTransactionFile -Destination $transactionFileLinkPath
    }
    if($transactionFileLinkCreated){
        [void]$script:testJunctions.Add($transactionFileLinkPath)
        $outsideTransactionFileHash=Get-TestSha256 -Path $outsideTransactionFile
        $transactionFileTargets=Get-WorkspacePayloadHashes -Workspace $workspaceTransactionFileLink -Entries $entries
        Assert-PathThrows { Invoke-TestRollback -Workspace $workspaceTransactionFileLink -InstallId $transactionFileLinkId } 'Transaction.json file symlink is rejected before transaction contents are read.'
        Assert-PathTrue ((Get-TestSha256 -Path $outsideTransactionFile) -ceq $outsideTransactionFileHash) 'Transaction.json symlink rejection leaves the external record unchanged.'
        Assert-WorkspacePayloadHashes -Workspace $workspaceTransactionFileLink -Entries $entries -Expected $transactionFileTargets -Context 'Transaction.json symlink rejection leaves targets unchanged'
        Remove-TestJunction -LinkPath $transactionFileLinkPath
        Move-Item -LiteralPath $outsideTransactionFile -Destination $transactionFileLinkPath
        Invoke-TestRollback -Workspace $workspaceTransactionFileLink -InstallId $transactionFileLinkId
    }

    # Hard-kill two independent Prepared transactions. Default recovery must stop
    # on ambiguity; explicit recovery of either transaction must be safe and repeatable.
    $workspaceCrashPrepared=Join-Path $tempRoot 'WorkspaceCrashPrepared'
    New-TestWorkspace -Root $workspaceCrashPrepared -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $preparedBefore=Get-WorkspacePayloadHashes -Workspace $workspaceCrashPrepared -Entries $entries
    $markerPreparedOne=Join-Path $tempRoot 'FailpointPreparedOne.marker'
    Start-TestInstallerFailpoint -Workspace $workspaceCrashPrepared -Package $packageDirectory -Failpoint 'AfterPrepared' -MarkerPath $markerPreparedOne
    $backupRootPrepared=Join-Path $workspaceCrashPrepared 'Tools\BaselineDemo\Backups'
    $preparedIdOne=[string](Get-ChildItem -LiteralPath $backupRootPrepared -Directory|Select-Object -First 1 -ExpandProperty Name)
    $preparedTxOne=Get-TestTransactionDirectory -Workspace $workspaceCrashPrepared -InstallId $preparedIdOne
    Assert-CrashTrue ([string]((Get-Content -LiteralPath (Join-Path $preparedTxOne 'transaction.json') -Raw|ConvertFrom-Json).Status) -ceq 'Prepared') 'Hard interruption after Prepared leaves durable Prepared state.'
    $markerPreparedTwo=Join-Path $tempRoot 'FailpointPreparedTwo.marker'
    Start-TestInstallerFailpoint -Workspace $workspaceCrashPrepared -Package $packageDirectory -Failpoint 'AfterPrepared' -MarkerPath $markerPreparedTwo
    $preparedIds=@(Get-ChildItem -LiteralPath $backupRootPrepared -Directory|Select-Object -ExpandProperty Name)
    Assert-CrashTrue ($preparedIds.Count -eq 2) 'Two independent unresolved transactions are recorded.'
    Assert-TransactionThrows { Invoke-TestRollbackDefault -Workspace $workspaceCrashPrepared } 'Default recovery refuses multiple unresolved transactions instead of guessing.'
    Assert-WorkspacePayloadHashes -Workspace $workspaceCrashPrepared -Entries $entries -Expected $preparedBefore -Context 'Ambiguous default recovery changes no target files'
    $preparedIdTwo=@($preparedIds|Where-Object{$_ -cne $preparedIdOne})[0]
    Invoke-TestRollback -Workspace $workspaceCrashPrepared -InstallId $preparedIdTwo
    Invoke-TestRollback -Workspace $workspaceCrashPrepared -InstallId $preparedIdOne
    Invoke-TestRollback -Workspace $workspaceCrashPrepared -InstallId $preparedIdTwo
    Assert-WorkspacePayloadHashes -Workspace $workspaceCrashPrepared -Entries $entries -Expected $preparedBefore -Context 'Explicit Prepared recovery restores every original byte'
    foreach($id in @($preparedIdOne,$preparedIdTwo)){
        $tx=Get-Content -LiteralPath (Join-Path (Get-TestTransactionDirectory -Workspace $workspaceCrashPrepared -InstallId $id) 'transaction.json') -Raw|ConvertFrom-Json
        Assert-CrashTrue ([string]$tx.Status -ceq 'RolledBack') ('Prepared recovery reaches terminal state '+$id)
        foreach($record in @($tx.Files|Where-Object{$_.ExistedBefore})){
            $backup=Get-TestPayloadPath -Root (Join-Path (Get-TestTransactionDirectory -Workspace $workspaceCrashPrepared -InstallId $id) 'original') -RelativePath ([string]$record.BackupRelativePath)
            Assert-CrashTrue ((Get-TestSha256 -Path $backup) -ceq [string]$record.OriginalSha256) ('Prepared recovery retains verified backup '+$record.RelativePath)
        }
    }

    # Kill after the first filesystem replacement but before its progress commit.
    # Default recovery must infer that post-replacement state from exact bytes/hash.
    $workspaceCrashReplacing=Join-Path $tempRoot 'WorkspaceCrashReplacing'
    New-TestWorkspace -Root $workspaceCrashReplacing -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $replacingBefore=Get-WorkspacePayloadHashes -Workspace $workspaceCrashReplacing -Entries $entries
    $markerReplacing=Join-Path $tempRoot 'FailpointReplacing.marker'
    Start-TestInstallerFailpoint -Workspace $workspaceCrashReplacing -Package $packageDirectory -Failpoint 'AfterFirstReplacementBeforeProgress' -MarkerPath $markerReplacing
    $replacingBackupRoot=Join-Path $workspaceCrashReplacing 'Tools\BaselineDemo\Backups'
    $replacingId=[string](Get-ChildItem -LiteralPath $replacingBackupRoot -Directory|Select-Object -First 1 -ExpandProperty Name)
    $replacingTxDirectory=Get-TestTransactionDirectory -Workspace $workspaceCrashReplacing -InstallId $replacingId
    $replacingTxPath=Join-Path $replacingTxDirectory 'transaction.json'
    $replacingTx=Get-Content -LiteralPath $replacingTxPath -Raw|ConvertFrom-Json
    Assert-CrashTrue ([string]$replacingTx.Status -ceq 'Installing') 'Replacement-loop interruption leaves durable Installing status.'
    Assert-CrashTrue ([string]$replacingTx.Files[0].InstallProgress -ceq 'Pending') 'Failpoint occurs before first per-file progress commit.'
    $firstTarget=Get-TestPayloadPath -Root $workspaceCrashReplacing -RelativePath ([string]$entries[0].Path)
    Assert-CrashTrue ((Get-TestSha256 -Path $firstTarget) -ceq ([string]$entries[0].Sha256).ToLowerInvariant()) 'At least one target replacement completed before hard termination.'
    Invoke-TestRollbackDefault -Workspace $workspaceCrashReplacing
    Assert-WorkspacePayloadHashes -Workspace $workspaceCrashReplacing -Entries $entries -Expected $replacingBefore -Context 'Default interrupted-install recovery restores all targets'
    $recoveredTx=Get-Content -LiteralPath $replacingTxPath -Raw|ConvertFrom-Json
    Assert-CrashTrue ([string]$recoveredTx.Status -ceq 'RolledBack') 'Interrupted replacement recovery reaches RolledBack.'
    foreach($record in @($recoveredTx.Files|Where-Object{$_.ExistedBefore})){
        $backup=Get-TestPayloadPath -Root (Join-Path $replacingTxDirectory 'original') -RelativePath ([string]$record.BackupRelativePath)
        Assert-CrashTrue ((Get-TestSha256 -Path $backup) -ceq [string]$record.OriginalSha256) ('Interrupted recovery retains backup '+$record.RelativePath)
    }
    Invoke-TestRollbackDefault -Workspace $workspaceCrashReplacing
    Assert-WorkspacePayloadHashes -Workspace $workspaceCrashReplacing -Entries $entries -Expected $replacingBefore -Context 'Repeated default recovery is a safe no-op'

    Write-Host 'BASELINE DEMO PACKAGE TESTS PASS' -ForegroundColor Green
    Write-Host ('BASELINE_DEMO_PACKAGE_ASSERTION_COUNT: ' + $script:assertions)
    Write-Host ('BASELINE_DEMO_PATH_ASSERTION_COUNT: ' + $script:pathAssertions)
    Write-Host ('BASELINE_DEMO_TRANSACTION_ASSERTION_COUNT: ' + $script:transactionAssertions)
    Write-Host ('BASELINE_DEMO_CRASH_ASSERTION_COUNT: ' + $script:crashAssertions)
}
catch {
    $failed = $true
    Write-Host ('BASELINE DEMO PACKAGE TEST FAILURE: ' + $_.Exception.Message) -ForegroundColor Red
    Write-Host $_.ScriptStackTrace -ForegroundColor DarkGray
}
finally {
    for($i=$script:testJunctions.Count-1;$i -ge 0;$i--){
        try{Remove-TestJunction -LinkPath ([string]$script:testJunctions[$i])}catch{Write-Warning ('Test junction cleanup failed: '+$_.Exception.Message)}
    }
    if (Test-Path -LiteralPath $tempRoot -PathType Container) {
        Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}

if ($failed) { exit 1 }
exit 0
 } | Select-Object -Last 1)
    if ($id -notmatch '^[0-9a-fA-F]{32}function Invoke-TestRollback {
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
    [void]$script:testJunctions.Add($LinkPath)
}
function Remove-TestJunction {
    param([string]$LinkPath)
    if([System.IO.File]::Exists($LinkPath)){
        $attributes=[System.IO.File]::GetAttributes($LinkPath)
        if(($attributes -band [System.IO.FileAttributes]::ReparsePoint) -eq 0){throw ('Refusing to remove a non-symbolic file path as a test link: '+$LinkPath)}
        [System.IO.File]::Delete($LinkPath)
    }elseif([System.IO.Directory]::Exists($LinkPath)){
        $attributes=[System.IO.File]::GetAttributes($LinkPath)
        if(($attributes -band [System.IO.FileAttributes]::ReparsePoint) -eq 0){throw ('Refusing to remove a non-junction path as a test link: '+$LinkPath)}
        [System.IO.Directory]::Delete($LinkPath,$false)
    }
    for($i=$script:testJunctions.Count-1;$i -ge 0;$i--){if([string]$script:testJunctions[$i] -ieq $LinkPath){$script:testJunctions.RemoveAt($i)}}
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
    $stdoutPath=$MarkerPath+'.stdout.log'
    $stderrPath=$MarkerPath+'.stderr.log'
    function ConvertTo-TestPowerShellLiteral {
        param([string]$Value)
        return ("'" + $Value.Replace("'","''") + "'")
    }
    $wrapperPath=$MarkerPath+'.child.ps1'
    $wrapperBody='$env:LOCALAI_BASELINE_DEMO_TEST_MODE=''ENABLED''; $ErrorActionPreference=''Stop''; try { Write-Output (''FAILPOINT_CHILD_ARGS workspace=''+ '+(ConvertTo-TestPowerShellLiteral -Value $Workspace)+
        '+ '' marker=''+ '+(ConvertTo-TestPowerShellLiteral -Value $MarkerPath)+
        '+ '' failpoint=''+ '+(ConvertTo-TestPowerShellLiteral -Value $Failpoint)+
        '); & '+(ConvertTo-TestPowerShellLiteral -Value $installerPath)+
        ' -WorkspaceRoot '+(ConvertTo-TestPowerShellLiteral -Value $Workspace)+
        ' -TestMode -TestFailpoint '+(ConvertTo-TestPowerShellLiteral -Value $Failpoint)+
        ' -TestFailpointMarkerPath '+(ConvertTo-TestPowerShellLiteral -Value $MarkerPath)+
        ' } catch { [Console]::Error.WriteLine(''FAILPOINT_CHILD_EXCEPTION: ''+$_.Exception.ToString()); [Console]::Error.WriteLine(''FAILPOINT_CHILD_STACK: ''+$_.ScriptStackTrace); exit 97 }'
    [System.IO.File]::WriteAllText($wrapperPath,$wrapperBody,(New-Object System.Text.UTF8Encoding($false)))
    $arguments=@('-NoLogo','-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-File','"'+$wrapperPath+'"')
    $prior=$env:LOCALAI_BASELINE_DEMO_TEST_MODE
    $env:LOCALAI_BASELINE_DEMO_TEST_MODE='ENABLED'
    $process=$null
    try{
        $process=Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -ArgumentList $arguments -WorkingDirectory $Package -PassThru -WindowStyle Hidden -RedirectStandardOutput $stdoutPath -RedirectStandardError $stderrPath
        $seen=$false
        for($i=0;$i -lt 300;$i++){
            if([System.IO.File]::Exists($MarkerPath)){$seen=$true;break}
            if($process.HasExited){
                $out='';$err=''
                if(Test-Path -LiteralPath $stdoutPath){$out=Get-Content -LiteralPath $stdoutPath -Raw}
                if(Test-Path -LiteralPath $stderrPath){$err=Get-Content -LiteralPath $stderrPath -Raw}
                throw ('Installer child exited before failpoint '+$Failpoint+' with code '+$process.ExitCode+'. stdout='+$out+' stderr='+$err)
            }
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


    # Transaction metadata is untrusted input. Every malformed identity/path/list field
    # must be rejected before a target or transaction backup is changed.
    $workspaceTxTamper = Join-Path $tempRoot 'WorkspaceTransactionTamper'
    New-TestWorkspace -Root $workspaceTxTamper -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $txTamperId = Invoke-TestInstall -Workspace $workspaceTxTamper -Package $packageDirectory
    $txTamperDirectory = Get-TestTransactionDirectory -Workspace $workspaceTxTamper -InstallId $txTamperId
    $txTamperPath = Join-Path $txTamperDirectory 'transaction.json'
    $pristineTransactionText = [System.IO.File]::ReadAllText($txTamperPath,[Text.Encoding]::UTF8)
    $pristineTransactionHash = Get-TestSha256 -Path $txTamperPath
    $txTargetHashes = Get-WorkspacePayloadHashes -Workspace $workspaceTxTamper -Entries $entries
    $transactionCases = @(
        [pscustomobject]@{Name='InstallId';Mutator={param($t)$t.InstallId='11111111111111111111111111111111'}},
        [pscustomobject]@{Name='PackageId';Mutator={param($t)$t.PackageId='FOREIGN_PACKAGE'}},
        [pscustomobject]@{Name='PackageVersion';Mutator={param($t)$t.PackageVersion='9.9.9'}},
        [pscustomobject]@{Name='WorkspaceRoot';Mutator={param($t)$t.WorkspaceRoot=([string]$t.WorkspaceRoot+'\redirected')}},
        [pscustomobject]@{Name='SchemaVersion';Mutator={param($t)$t.SchemaVersion=99}},
        [pscustomobject]@{Name='Status';Mutator={param($t)$t.Status='UnknownRecoveryState'}},
        [pscustomobject]@{Name='SourceCommit';Mutator={param($t)$t.SourceCommit='NOT_A_COMMIT_SHA'}},
        [pscustomobject]@{Name='TransactionIdentityDigest';Mutator={param($t)$t.TransactionIdentitySha256=('0'*64)}},
        [pscustomobject]@{Name='TargetPath';Mutator={param($t)$t.Files[0].RelativePath='../../outside.txt'}},
        [pscustomobject]@{Name='BackupPath';Mutator={param($t)$t.Files[0].BackupRelativePath='../../foreign/backup.bin'}},
        [pscustomobject]@{Name='DuplicateFile';Mutator={param($t)$t.Files[1].RelativePath=$t.Files[0].RelativePath}},
        [pscustomobject]@{Name='MissingFile';Mutator={param($t)$t.Files=@($t.Files|Select-Object -Skip 1)}},
        [pscustomobject]@{Name='ExtraFile';Mutator={param($t)$t.Files=@($t.Files)+@($t.Files[0])}},
        [pscustomobject]@{Name='MalformedInstalledHash';Mutator={param($t)$t.Files[0].InstalledSha256='NOT_A_SHA256'}},
        [pscustomobject]@{Name='MalformedOriginalHash';Mutator={param($t)$t.Files[0].OriginalSha256='BAD'}}
    )
    foreach($case in $transactionCases){
        $badTransaction=ConvertFrom-Json -InputObject $pristineTransactionText
        & $case.Mutator $badTransaction
        $badText=ConvertTo-Json -InputObject $badTransaction -Depth 40
        [System.IO.File]::WriteAllText($txTamperPath,$badText,(New-Object System.Text.UTF8Encoding($false)))
        Assert-TransactionThrows { Invoke-TestRollback -Workspace $workspaceTxTamper -InstallId $txTamperId } ('Tampered transaction '+$case.Name+' is rejected.')
        Assert-WorkspacePayloadHashes -Workspace $workspaceTxTamper -Entries $entries -Expected $txTargetHashes -Context ('Transaction '+$case.Name+' rejection leaves every target unchanged')
        [System.IO.File]::WriteAllText($txTamperPath,$pristineTransactionText,(New-Object System.Text.UTF8Encoding($false)))
        Assert-TransactionTrue ((Get-TestSha256 -Path $txTamperPath) -ceq $pristineTransactionHash) ('Transaction '+$case.Name+' test restores exact metadata bytes.')
    }
    $txOriginalBackupPath=Get-TestPayloadPath -Root (Join-Path $txTamperDirectory 'original') -RelativePath ([string]$entries[0].Path)
    $txOriginalBackupBytes=[System.IO.File]::ReadAllBytes($txOriginalBackupPath)
    [System.IO.File]::AppendAllText($txOriginalBackupPath,([Environment]::NewLine+'TAMPERED_BACKUP_BYTES'),(New-Object System.Text.UTF8Encoding($false)))
    Assert-TransactionThrows { Invoke-TestRollback -Workspace $workspaceTxTamper -InstallId $txTamperId } 'Changed backup bytes are rejected before target mutation.'
    Assert-WorkspacePayloadHashes -Workspace $workspaceTxTamper -Entries $entries -Expected $txTargetHashes -Context 'Changed backup rejection leaves all targets unchanged'
    [System.IO.File]::WriteAllBytes($txOriginalBackupPath,$txOriginalBackupBytes)
    Assert-TransactionTrue ((Get-TestSha256 -Path $txOriginalBackupPath) -ceq [string]$((ConvertFrom-Json -InputObject $pristineTransactionText).Files[0].OriginalSha256)) 'Original backup bytes are restored after the tamper test.'
    Assert-TransactionTrue ((Get-TestSha256 -Path $txTamperPath) -ceq $pristineTransactionHash) 'Transaction record remains byte-identical after all tamper cases.'

    # Component-wise reparse-point adversaries. Junctions are mandatory on Windows;
    # no symbolic-link privilege/developer-mode assumption is made.
    . $guardPath
    $packageAlias=Join-Path $tempRoot 'PackageRootJunction'
    New-TestJunction -LinkPath $packageAlias -TargetPath $packageDirectory
    Assert-PathThrows { [void](Assert-BaselineDemoNoReparsePoints -Path $packageAlias) } 'Package-root junction is rejected by component-wise containment.'
    Assert-PathThrows { [void](Get-BaselineDemoContainedPath -Root $packageAlias -RelativePath 'manifest.json' -Label 'Package root adversary') } 'Package manifest reads cannot traverse a package-root junction.'
    Remove-TestJunction -LinkPath $packageAlias

    $packageReparse=Join-Path $tempRoot 'PackagePayloadReparse'
    New-Item -ItemType Directory -Path $packageReparse -Force|Out-Null
    Copy-Item -Path (Join-Path $packageDirectory '*') -Destination $packageReparse -Recurse -Force
    $outsidePayload=Join-Path $tempRoot 'OutsidePackagePayload'
    $payloadLauncher=Join-Path (Join-Path $packageReparse 'payload') 'Launcher'
    Copy-Item -LiteralPath $payloadLauncher -Destination $outsidePayload -Recurse -Force
    Remove-Item -LiteralPath $payloadLauncher -Recurse -Force
    New-TestJunction -LinkPath $payloadLauncher -TargetPath $outsidePayload
    $outsidePayloadHashes=Get-OutsideTreeHashes -Root $outsidePayload
    $workspacePayloadRedirect=Join-Path $tempRoot 'WorkspacePayloadRedirect'
    New-TestWorkspace -Root $workspacePayloadRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $workspacePayloadBefore=Get-WorkspacePayloadHashes -Workspace $workspacePayloadRedirect -Entries $entries
    Assert-PathThrows { Invoke-TestInstall -Workspace $workspacePayloadRedirect -Package $packageReparse } 'Payload ancestor junction is rejected before payload bytes are consumed.'
    Assert-OutsideTreeHashes -Root $outsidePayload -Expected $outsidePayloadHashes -Context 'Payload junction rejection leaves outside package files unchanged'
    Assert-WorkspacePayloadHashes -Workspace $workspacePayloadRedirect -Entries $entries -Expected $workspacePayloadBefore -Context 'Payload junction rejection leaves workspace targets unchanged'
    Assert-PathTrue (-not (Test-Path -LiteralPath (Join-Path $workspacePayloadRedirect 'Tools\BaselineDemo\Backups'))) 'Payload junction rejection creates no workspace backup transaction.'
    Remove-TestJunction -LinkPath $payloadLauncher

    $workspaceRootActual=Join-Path $tempRoot 'WorkspaceRootActual'
    New-TestWorkspace -Root $workspaceRootActual -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $workspaceRootAlias=Join-Path $tempRoot 'WorkspaceRootJunction'
    New-TestJunction -LinkPath $workspaceRootAlias -TargetPath $workspaceRootActual
    $workspaceRootBefore=Get-WorkspacePayloadHashes -Workspace $workspaceRootActual -Entries $entries
    Assert-PathThrows { Invoke-TestInstall -Workspace $workspaceRootAlias -Package $packageDirectory } 'Workspace-root junction is rejected before installation.'
    Assert-WorkspacePayloadHashes -Workspace $workspaceRootActual -Entries $entries -Expected $workspaceRootBefore -Context 'Workspace-root junction rejection leaves all targets unchanged'
    Remove-TestJunction -LinkPath $workspaceRootAlias

    $workspaceTargetRedirect=Join-Path $tempRoot 'WorkspaceTargetRedirect'
    New-TestWorkspace -Root $workspaceTargetRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $launcherTarget=Join-Path $workspaceTargetRedirect 'Launcher'
    $outsideWorkspaceTarget=Join-Path $tempRoot 'OutsideWorkspaceTarget'
    Move-Item -LiteralPath $launcherTarget -Destination $outsideWorkspaceTarget
    New-TestJunction -LinkPath $launcherTarget -TargetPath $outsideWorkspaceTarget
    $outsideTargetHashes=Get-OutsideTreeHashes -Root $outsideWorkspaceTarget
    Assert-PathThrows { Invoke-TestInstall -Workspace $workspaceTargetRedirect -Package $packageDirectory } 'Workspace target ancestor junction is rejected before any replacement.'
    Assert-OutsideTreeHashes -Root $outsideWorkspaceTarget -Expected $outsideTargetHashes -Context 'Workspace target junction rejection performs no outside write'
    Remove-TestJunction -LinkPath $launcherTarget
    Move-Item -LiteralPath $outsideWorkspaceTarget -Destination $launcherTarget

    $workspaceBackupRedirect=Join-Path $tempRoot 'WorkspaceBackupRedirect'
    New-TestWorkspace -Root $workspaceBackupRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $workspaceBackupBase=Join-Path $workspaceBackupRedirect 'Tools\BaselineDemo'
    New-Item -ItemType Directory -Path $workspaceBackupBase -Force|Out-Null
    $outsideBackups=Join-Path $tempRoot 'OutsideBackups'
    New-Item -ItemType Directory -Path $outsideBackups -Force|Out-Null
    $backupJunction=Join-Path $workspaceBackupBase 'Backups'
    New-TestJunction -LinkPath $backupJunction -TargetPath $outsideBackups
    $outsideBackupsBefore=Get-OutsideTreeHashes -Root $outsideBackups
    $workspaceBackupBefore=Get-WorkspacePayloadHashes -Workspace $workspaceBackupRedirect -Entries $entries
    Assert-PathThrows { Invoke-TestInstall -Workspace $workspaceBackupRedirect -Package $packageDirectory } 'Backups ancestor junction is rejected before a backup can be written.'
    Assert-OutsideTreeHashes -Root $outsideBackups -Expected $outsideBackupsBefore -Context 'Backups junction rejection performs no outside write'
    Assert-WorkspacePayloadHashes -Workspace $workspaceBackupRedirect -Entries $entries -Expected $workspaceBackupBefore -Context 'Backups junction rejection leaves targets unchanged'
    Remove-TestJunction -LinkPath $backupJunction

    $workspaceStageRedirect=Join-Path $tempRoot 'WorkspaceStageRedirect'
    New-TestWorkspace -Root $workspaceStageRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $workspaceStageBase=Join-Path $workspaceStageRedirect 'Tools\BaselineDemo'
    New-Item -ItemType Directory -Path $workspaceStageBase -Force|Out-Null
    $outsideStaging=Join-Path $tempRoot 'OutsideStaging'
    New-Item -ItemType Directory -Path $outsideStaging -Force|Out-Null
    $stagingJunction=Join-Path $workspaceStageBase 'Staging'
    New-TestJunction -LinkPath $stagingJunction -TargetPath $outsideStaging
    $outsideStagingBefore=Get-OutsideTreeHashes -Root $outsideStaging
    $workspaceStageBefore=Get-WorkspacePayloadHashes -Workspace $workspaceStageRedirect -Entries $entries
    Assert-PathThrows { Invoke-TestInstall -Workspace $workspaceStageRedirect -Package $packageDirectory } 'Staging ancestor junction is rejected before staging bytes are written.'
    Assert-OutsideTreeHashes -Root $outsideStaging -Expected $outsideStagingBefore -Context 'Staging junction rejection performs no outside write'
    Assert-WorkspacePayloadHashes -Workspace $workspaceStageRedirect -Entries $entries -Expected $workspaceStageBefore -Context 'Staging junction rejection leaves targets unchanged'
    Remove-TestJunction -LinkPath $stagingJunction

    # Rollback independently rejects backup and target ancestor junctions before
    # changing any installed payload bytes.
    $workspaceRollbackBackupRedirect=Join-Path $tempRoot 'WorkspaceRollbackBackupRedirect'
    New-TestWorkspace -Root $workspaceRollbackBackupRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $rollbackBackupId=Invoke-TestInstall -Workspace $workspaceRollbackBackupRedirect -Package $packageDirectory
    $rollbackBackupTx=Get-TestTransactionDirectory -Workspace $workspaceRollbackBackupRedirect -InstallId $rollbackBackupId
    $rollbackOriginal=Join-Path $rollbackBackupTx 'original'
    $outsideRollbackBackup=Join-Path $tempRoot 'OutsideRollbackBackup'
    Move-Item -LiteralPath $rollbackOriginal -Destination $outsideRollbackBackup
    New-TestJunction -LinkPath $rollbackOriginal -TargetPath $outsideRollbackBackup
    $outsideRollbackBackupHashes=Get-OutsideTreeHashes -Root $outsideRollbackBackup
    $rollbackBackupTargetHashes=Get-WorkspacePayloadHashes -Workspace $workspaceRollbackBackupRedirect -Entries $entries
    Assert-PathThrows { Invoke-TestRollback -Workspace $workspaceRollbackBackupRedirect -InstallId $rollbackBackupId } 'Rollback refuses a junction at the original-backup ancestor.'
    Assert-OutsideTreeHashes -Root $outsideRollbackBackup -Expected $outsideRollbackBackupHashes -Context 'Rollback backup junction rejection leaves external backups unchanged'
    Assert-WorkspacePayloadHashes -Workspace $workspaceRollbackBackupRedirect -Entries $entries -Expected $rollbackBackupTargetHashes -Context 'Rollback backup junction rejection leaves targets unchanged'
    Remove-TestJunction -LinkPath $rollbackOriginal
    Move-Item -LiteralPath $outsideRollbackBackup -Destination $rollbackOriginal
    Invoke-TestRollback -Workspace $workspaceRollbackBackupRedirect -InstallId $rollbackBackupId

    $workspaceRollbackTargetRedirect=Join-Path $tempRoot 'WorkspaceRollbackTargetRedirect'
    New-TestWorkspace -Root $workspaceRollbackTargetRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $rollbackTargetId=Invoke-TestInstall -Workspace $workspaceRollbackTargetRedirect -Package $packageDirectory
    $rollbackLauncher=Join-Path $workspaceRollbackTargetRedirect 'Launcher'
    $outsideRollbackTarget=Join-Path $tempRoot 'OutsideRollbackTarget'
    Move-Item -LiteralPath $rollbackLauncher -Destination $outsideRollbackTarget
    New-TestJunction -LinkPath $rollbackLauncher -TargetPath $outsideRollbackTarget
    $outsideRollbackTargetHashes=Get-OutsideTreeHashes -Root $outsideRollbackTarget
    Assert-PathThrows { Invoke-TestRollback -Workspace $workspaceRollbackTargetRedirect -InstallId $rollbackTargetId } 'Rollback refuses a target-ancestor junction before replacing or removing files.'
    Assert-OutsideTreeHashes -Root $outsideRollbackTarget -Expected $outsideRollbackTargetHashes -Context 'Rollback target junction rejection leaves outside files unchanged'
    Remove-TestJunction -LinkPath $rollbackLauncher
    Move-Item -LiteralPath $outsideRollbackTarget -Destination $rollbackLauncher
    Invoke-TestRollback -Workspace $workspaceRollbackTargetRedirect -InstallId $rollbackTargetId

    # Transaction-directory junctions are rejected during discovery before records
    # or targets are followed.
    $workspaceTransactionDirectoryRedirect=Join-Path $tempRoot 'WorkspaceTransactionDirectoryRedirect'
    New-TestWorkspace -Root $workspaceTransactionDirectoryRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $transactionDirectoryId=Invoke-TestInstall -Workspace $workspaceTransactionDirectoryRedirect -Package $packageDirectory
    $transactionDirectory=Get-TestTransactionDirectory -Workspace $workspaceTransactionDirectoryRedirect -InstallId $transactionDirectoryId
    $outsideTransactionDirectory=Join-Path $tempRoot 'OutsideTransactionDirectory'
    Move-Item -LiteralPath $transactionDirectory -Destination $outsideTransactionDirectory
    New-TestJunction -LinkPath $transactionDirectory -TargetPath $outsideTransactionDirectory
    $outsideTransactionHashes=Get-OutsideTreeHashes -Root $outsideTransactionDirectory
    $transactionDirectoryTargets=Get-WorkspacePayloadHashes -Workspace $workspaceTransactionDirectoryRedirect -Entries $entries
    Assert-PathThrows { Invoke-TestRollback -Workspace $workspaceTransactionDirectoryRedirect -InstallId $transactionDirectoryId } 'Transaction-directory junction is rejected before transaction.json is read.'
    Assert-OutsideTreeHashes -Root $outsideTransactionDirectory -Expected $outsideTransactionHashes -Context 'Transaction-directory junction rejection leaves external transaction bytes unchanged'
    Assert-WorkspacePayloadHashes -Workspace $workspaceTransactionDirectoryRedirect -Entries $entries -Expected $transactionDirectoryTargets -Context 'Transaction-directory junction rejection leaves targets unchanged'
    Remove-TestJunction -LinkPath $transactionDirectory
    Move-Item -LiteralPath $outsideTransactionDirectory -Destination $transactionDirectory
    Invoke-TestRollback -Workspace $workspaceTransactionDirectoryRedirect -InstallId $transactionDirectoryId

    # Rollback preflights both deterministic restore temp and replacement-backup
    # leaf paths before changing any of the seven targets.
    $workspaceRestoreTempRedirect=Join-Path $tempRoot 'WorkspaceRestoreTempRedirect'
    New-TestWorkspace -Root $workspaceRestoreTempRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $restoreTempId=Invoke-TestInstall -Workspace $workspaceRestoreTempRedirect -Package $packageDirectory
    $restoreTempTarget=Get-TestPayloadPath -Root $workspaceRestoreTempRedirect -RelativePath ([string]$entries[0].Path)
    $restoreTempPath=$restoreTempTarget+'.restore-'+$restoreTempId
    $outsideRestoreTemp=Join-Path $tempRoot 'OutsideRestoreTemp'
    New-Item -ItemType Directory -Path $outsideRestoreTemp -Force|Out-Null
    New-TestJunction -LinkPath $restoreTempPath -TargetPath $outsideRestoreTemp
    $outsideRestoreTempHashes=Get-OutsideTreeHashes -Root $outsideRestoreTemp
    $restoreTempTargets=Get-WorkspacePayloadHashes -Workspace $workspaceRestoreTempRedirect -Entries $entries
    Assert-PathThrows { Invoke-TestRollback -Workspace $workspaceRestoreTempRedirect -InstallId $restoreTempId } 'Rollback restore-temp junction is rejected during the all-target preflight.'
    Assert-OutsideTreeHashes -Root $outsideRestoreTemp -Expected $outsideRestoreTempHashes -Context 'Restore-temp junction rejection leaves outside directory unchanged'
    Assert-WorkspacePayloadHashes -Workspace $workspaceRestoreTempRedirect -Entries $entries -Expected $restoreTempTargets -Context 'Restore-temp junction rejection leaves every target unchanged'
    Remove-TestJunction -LinkPath $restoreTempPath
    Invoke-TestRollback -Workspace $workspaceRestoreTempRedirect -InstallId $restoreTempId

    $workspaceReplaceBackupRedirect=Join-Path $tempRoot 'WorkspaceReplaceBackupRedirect'
    New-TestWorkspace -Root $workspaceReplaceBackupRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $replaceBackupId=Invoke-TestInstall -Workspace $workspaceReplaceBackupRedirect -Package $packageDirectory
    $replaceBackupTarget=Get-TestPayloadPath -Root $workspaceReplaceBackupRedirect -RelativePath ([string]$entries[0].Path)
    $replaceBackupPath=$replaceBackupTarget+'.rollback-replacement-backup-'+$replaceBackupId
    $outsideReplaceBackup=Join-Path $tempRoot 'OutsideReplaceBackup'
    New-Item -ItemType Directory -Path $outsideReplaceBackup -Force|Out-Null
    New-TestJunction -LinkPath $replaceBackupPath -TargetPath $outsideReplaceBackup
    $outsideReplaceBackupHashes=Get-OutsideTreeHashes -Root $outsideReplaceBackup
    $replaceBackupTargets=Get-WorkspacePayloadHashes -Workspace $workspaceReplaceBackupRedirect -Entries $entries
    Assert-PathThrows { Invoke-TestRollback -Workspace $workspaceReplaceBackupRedirect -InstallId $replaceBackupId } 'Rollback replacement-backup junction is rejected during the all-target preflight.'
    Assert-OutsideTreeHashes -Root $outsideReplaceBackup -Expected $outsideReplaceBackupHashes -Context 'Replacement-backup junction rejection leaves outside directory unchanged'
    Assert-WorkspacePayloadHashes -Workspace $workspaceReplaceBackupRedirect -Entries $entries -Expected $replaceBackupTargets -Context 'Replacement-backup junction rejection leaves every target unchanged'
    Remove-TestJunction -LinkPath $replaceBackupPath
    Invoke-TestRollback -Workspace $workspaceReplaceBackupRedirect -InstallId $replaceBackupId

    # Directory symbolic links are tested when the runner permits their creation;
    # junction coverage above is mandatory and does not rely on that privilege.
    $symbolTarget=Join-Path $tempRoot 'SymbolicLinkTarget'
    $symbolLink=Join-Path $tempRoot 'SymbolicLinkProbe'
    New-Item -ItemType Directory -Path $symbolTarget -Force|Out-Null
    $symbolCreated=$false
    try{
        New-Item -ItemType SymbolicLink -Path $symbolLink -Target $symbolTarget -ErrorAction Stop|Out-Null
        $symbolCreated=$true
    }catch{
        Write-Host ('SYMBOLIC_LINK_TEST_SKIPPED: '+$_.Exception.Message) -ForegroundColor DarkYellow
    }
    if($symbolCreated){
        [void]$script:testJunctions.Add($symbolLink)
        Assert-PathThrows { [void](Assert-BaselineDemoNoReparsePoints -Path $symbolLink) } 'Available directory symbolic links are rejected.'
        Remove-TestJunction -LinkPath $symbolLink
    }
    $outsideSymbolicFile=Join-Path $tempRoot 'OutsideSymbolicFile.txt'
    [System.IO.File]::WriteAllText($outsideSymbolicFile,'outside-file-link-target',(New-Object System.Text.UTF8Encoding($false)))
    $symbolFile=Join-Path $tempRoot 'SymbolicFileProbe.txt'
    $symbolFileCreated=$false
    try{
        New-Item -ItemType SymbolicLink -Path $symbolFile -Target $outsideSymbolicFile -ErrorAction Stop|Out-Null
        $symbolFileCreated=$true
    }catch{
        Write-Host ('FILE_SYMBOLIC_LINK_TEST_SKIPPED: '+$_.Exception.Message) -ForegroundColor DarkYellow
    }
    if($symbolFileCreated){
        [void]$script:testJunctions.Add($symbolFile)
        Assert-PathThrows { [void](Assert-BaselineDemoNoReparsePoints -Path $symbolFile) } 'Available file symbolic links are rejected.'
        Remove-TestJunction -LinkPath $symbolFile
    }

    # When Windows permits file symbolic links, protect transaction.json itself as well.
    $workspaceTransactionFileLink=Join-Path $tempRoot 'WorkspaceTransactionFileLink'
    New-TestWorkspace -Root $workspaceTransactionFileLink -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $transactionFileLinkId=Invoke-TestInstall -Workspace $workspaceTransactionFileLink -Package $packageDirectory
    $transactionFileLinkDirectory=Get-TestTransactionDirectory -Workspace $workspaceTransactionFileLink -InstallId $transactionFileLinkId
    $transactionFileLinkPath=Join-Path $transactionFileLinkDirectory 'transaction.json'
    $outsideTransactionFile=Join-Path $tempRoot 'OutsideTransactionRecord.json'
    Move-Item -LiteralPath $transactionFileLinkPath -Destination $outsideTransactionFile
    $transactionFileLinkCreated=$false
    try{
        New-Item -ItemType SymbolicLink -Path $transactionFileLinkPath -Target $outsideTransactionFile -ErrorAction Stop|Out-Null
        $transactionFileLinkCreated=$true
    }catch{
        Write-Host ('TRANSACTION_FILE_SYMLINK_TEST_SKIPPED: '+$_.Exception.Message) -ForegroundColor DarkYellow
        Move-Item -LiteralPath $outsideTransactionFile -Destination $transactionFileLinkPath
    }
    if($transactionFileLinkCreated){
        [void]$script:testJunctions.Add($transactionFileLinkPath)
        $outsideTransactionFileHash=Get-TestSha256 -Path $outsideTransactionFile
        $transactionFileTargets=Get-WorkspacePayloadHashes -Workspace $workspaceTransactionFileLink -Entries $entries
        Assert-PathThrows { Invoke-TestRollback -Workspace $workspaceTransactionFileLink -InstallId $transactionFileLinkId } 'Transaction.json file symlink is rejected before transaction contents are read.'
        Assert-PathTrue ((Get-TestSha256 -Path $outsideTransactionFile) -ceq $outsideTransactionFileHash) 'Transaction.json symlink rejection leaves the external record unchanged.'
        Assert-WorkspacePayloadHashes -Workspace $workspaceTransactionFileLink -Entries $entries -Expected $transactionFileTargets -Context 'Transaction.json symlink rejection leaves targets unchanged'
        Remove-TestJunction -LinkPath $transactionFileLinkPath
        Move-Item -LiteralPath $outsideTransactionFile -Destination $transactionFileLinkPath
        Invoke-TestRollback -Workspace $workspaceTransactionFileLink -InstallId $transactionFileLinkId
    }

    # Hard-kill two independent Prepared transactions. Default recovery must stop
    # on ambiguity; explicit recovery of either transaction must be safe and repeatable.
    $workspaceCrashPrepared=Join-Path $tempRoot 'WorkspaceCrashPrepared'
    New-TestWorkspace -Root $workspaceCrashPrepared -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $preparedBefore=Get-WorkspacePayloadHashes -Workspace $workspaceCrashPrepared -Entries $entries
    $markerPreparedOne=Join-Path $tempRoot 'FailpointPreparedOne.marker'
    Start-TestInstallerFailpoint -Workspace $workspaceCrashPrepared -Package $packageDirectory -Failpoint 'AfterPrepared' -MarkerPath $markerPreparedOne
    $backupRootPrepared=Join-Path $workspaceCrashPrepared 'Tools\BaselineDemo\Backups'
    $preparedIdOne=[string](Get-ChildItem -LiteralPath $backupRootPrepared -Directory|Select-Object -First 1 -ExpandProperty Name)
    $preparedTxOne=Get-TestTransactionDirectory -Workspace $workspaceCrashPrepared -InstallId $preparedIdOne
    Assert-CrashTrue ([string]((Get-Content -LiteralPath (Join-Path $preparedTxOne 'transaction.json') -Raw|ConvertFrom-Json).Status) -ceq 'Prepared') 'Hard interruption after Prepared leaves durable Prepared state.'
    $markerPreparedTwo=Join-Path $tempRoot 'FailpointPreparedTwo.marker'
    Start-TestInstallerFailpoint -Workspace $workspaceCrashPrepared -Package $packageDirectory -Failpoint 'AfterPrepared' -MarkerPath $markerPreparedTwo
    $preparedIds=@(Get-ChildItem -LiteralPath $backupRootPrepared -Directory|Select-Object -ExpandProperty Name)
    Assert-CrashTrue ($preparedIds.Count -eq 2) 'Two independent unresolved transactions are recorded.'
    Assert-TransactionThrows { Invoke-TestRollbackDefault -Workspace $workspaceCrashPrepared } 'Default recovery refuses multiple unresolved transactions instead of guessing.'
    Assert-WorkspacePayloadHashes -Workspace $workspaceCrashPrepared -Entries $entries -Expected $preparedBefore -Context 'Ambiguous default recovery changes no target files'
    $preparedIdTwo=@($preparedIds|Where-Object{$_ -cne $preparedIdOne})[0]
    Invoke-TestRollback -Workspace $workspaceCrashPrepared -InstallId $preparedIdTwo
    Invoke-TestRollback -Workspace $workspaceCrashPrepared -InstallId $preparedIdOne
    Invoke-TestRollback -Workspace $workspaceCrashPrepared -InstallId $preparedIdTwo
    Assert-WorkspacePayloadHashes -Workspace $workspaceCrashPrepared -Entries $entries -Expected $preparedBefore -Context 'Explicit Prepared recovery restores every original byte'
    foreach($id in @($preparedIdOne,$preparedIdTwo)){
        $tx=Get-Content -LiteralPath (Join-Path (Get-TestTransactionDirectory -Workspace $workspaceCrashPrepared -InstallId $id) 'transaction.json') -Raw|ConvertFrom-Json
        Assert-CrashTrue ([string]$tx.Status -ceq 'RolledBack') ('Prepared recovery reaches terminal state '+$id)
        foreach($record in @($tx.Files|Where-Object{$_.ExistedBefore})){
            $backup=Get-TestPayloadPath -Root (Join-Path (Get-TestTransactionDirectory -Workspace $workspaceCrashPrepared -InstallId $id) 'original') -RelativePath ([string]$record.BackupRelativePath)
            Assert-CrashTrue ((Get-TestSha256 -Path $backup) -ceq [string]$record.OriginalSha256) ('Prepared recovery retains verified backup '+$record.RelativePath)
        }
    }

    # Kill after the first filesystem replacement but before its progress commit.
    # Default recovery must infer that post-replacement state from exact bytes/hash.
    $workspaceCrashReplacing=Join-Path $tempRoot 'WorkspaceCrashReplacing'
    New-TestWorkspace -Root $workspaceCrashReplacing -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $replacingBefore=Get-WorkspacePayloadHashes -Workspace $workspaceCrashReplacing -Entries $entries
    $markerReplacing=Join-Path $tempRoot 'FailpointReplacing.marker'
    Start-TestInstallerFailpoint -Workspace $workspaceCrashReplacing -Package $packageDirectory -Failpoint 'AfterFirstReplacementBeforeProgress' -MarkerPath $markerReplacing
    $replacingBackupRoot=Join-Path $workspaceCrashReplacing 'Tools\BaselineDemo\Backups'
    $replacingId=[string](Get-ChildItem -LiteralPath $replacingBackupRoot -Directory|Select-Object -First 1 -ExpandProperty Name)
    $replacingTxDirectory=Get-TestTransactionDirectory -Workspace $workspaceCrashReplacing -InstallId $replacingId
    $replacingTxPath=Join-Path $replacingTxDirectory 'transaction.json'
    $replacingTx=Get-Content -LiteralPath $replacingTxPath -Raw|ConvertFrom-Json
    Assert-CrashTrue ([string]$replacingTx.Status -ceq 'Installing') 'Replacement-loop interruption leaves durable Installing status.'
    Assert-CrashTrue ([string]$replacingTx.Files[0].InstallProgress -ceq 'Pending') 'Failpoint occurs before first per-file progress commit.'
    $firstTarget=Get-TestPayloadPath -Root $workspaceCrashReplacing -RelativePath ([string]$entries[0].Path)
    Assert-CrashTrue ((Get-TestSha256 -Path $firstTarget) -ceq ([string]$entries[0].Sha256).ToLowerInvariant()) 'At least one target replacement completed before hard termination.'
    Invoke-TestRollbackDefault -Workspace $workspaceCrashReplacing
    Assert-WorkspacePayloadHashes -Workspace $workspaceCrashReplacing -Entries $entries -Expected $replacingBefore -Context 'Default interrupted-install recovery restores all targets'
    $recoveredTx=Get-Content -LiteralPath $replacingTxPath -Raw|ConvertFrom-Json
    Assert-CrashTrue ([string]$recoveredTx.Status -ceq 'RolledBack') 'Interrupted replacement recovery reaches RolledBack.'
    foreach($record in @($recoveredTx.Files|Where-Object{$_.ExistedBefore})){
        $backup=Get-TestPayloadPath -Root (Join-Path $replacingTxDirectory 'original') -RelativePath ([string]$record.BackupRelativePath)
        Assert-CrashTrue ((Get-TestSha256 -Path $backup) -ceq [string]$record.OriginalSha256) ('Interrupted recovery retains backup '+$record.RelativePath)
    }
    Invoke-TestRollbackDefault -Workspace $workspaceCrashReplacing
    Assert-WorkspacePayloadHashes -Workspace $workspaceCrashReplacing -Entries $entries -Expected $replacingBefore -Context 'Repeated default recovery is a safe no-op'

    Write-Host 'BASELINE DEMO PACKAGE TESTS PASS' -ForegroundColor Green
    Write-Host ('BASELINE_DEMO_PACKAGE_ASSERTION_COUNT: ' + $script:assertions)
    Write-Host ('BASELINE_DEMO_PATH_ASSERTION_COUNT: ' + $script:pathAssertions)
    Write-Host ('BASELINE_DEMO_TRANSACTION_ASSERTION_COUNT: ' + $script:transactionAssertions)
    Write-Host ('BASELINE_DEMO_CRASH_ASSERTION_COUNT: ' + $script:crashAssertions)
}
catch {
    $failed = $true
    Write-Host ('BASELINE DEMO PACKAGE TEST FAILURE: ' + $_.Exception.Message) -ForegroundColor Red
    Write-Host $_.ScriptStackTrace -ForegroundColor DarkGray
}
finally {
    for($i=$script:testJunctions.Count-1;$i -ge 0;$i--){
        try{Remove-TestJunction -LinkPath ([string]$script:testJunctions[$i])}catch{Write-Warning ('Test junction cleanup failed: '+$_.Exception.Message)}
    }
    if (Test-Path -LiteralPath $tempRoot -PathType Container) {
        Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}

if ($failed) { exit 1 }
exit 0
) { throw 'Installer did not return a valid 32-character InstallId.' }
    return $id
}
function Invoke-TestInstallFileBoundary {
    param([string]$Workspace,[string]$Package,[string]$PackageRoot)
    $installerPath=Join-Path $Package 'Install-BaselineDemo.ps1'
    $arguments=@('-NoLogo','-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-File',$installerPath,'-WorkspaceRoot',$Workspace)
    if($PSBoundParameters.ContainsKey('PackageRoot')){$arguments+=@('-PackageRoot',$PackageRoot)}
    $powershellPath=Join-Path $PSHOME 'powershell.exe'
    $output=@(& $powershellPath @arguments 2>&1)
    $exitCode=$LASTEXITCODE
    if($exitCode -ne 0){throw ('Production powershell.exe -File installer exited with code '+$exitCode+'. Output: '+($output|Out-String))}
    $id=[string]($output|ForEach-Object{[string]$_}|Where-Object{$_ -match '^[0-9a-fA-F]{32}function Invoke-TestRollback {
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
    [void]$script:testJunctions.Add($LinkPath)
}
function Remove-TestJunction {
    param([string]$LinkPath)
    if([System.IO.File]::Exists($LinkPath)){
        $attributes=[System.IO.File]::GetAttributes($LinkPath)
        if(($attributes -band [System.IO.FileAttributes]::ReparsePoint) -eq 0){throw ('Refusing to remove a non-symbolic file path as a test link: '+$LinkPath)}
        [System.IO.File]::Delete($LinkPath)
    }elseif([System.IO.Directory]::Exists($LinkPath)){
        $attributes=[System.IO.File]::GetAttributes($LinkPath)
        if(($attributes -band [System.IO.FileAttributes]::ReparsePoint) -eq 0){throw ('Refusing to remove a non-junction path as a test link: '+$LinkPath)}
        [System.IO.Directory]::Delete($LinkPath,$false)
    }
    for($i=$script:testJunctions.Count-1;$i -ge 0;$i--){if([string]$script:testJunctions[$i] -ieq $LinkPath){$script:testJunctions.RemoveAt($i)}}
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
    $stdoutPath=$MarkerPath+'.stdout.log'
    $stderrPath=$MarkerPath+'.stderr.log'
    function ConvertTo-TestPowerShellLiteral {
        param([string]$Value)
        return ("'" + $Value.Replace("'","''") + "'")
    }
    $wrapperPath=$MarkerPath+'.child.ps1'
    $wrapperBody='$env:LOCALAI_BASELINE_DEMO_TEST_MODE=''ENABLED''; $ErrorActionPreference=''Stop''; try { Write-Output (''FAILPOINT_CHILD_ARGS workspace=''+ '+(ConvertTo-TestPowerShellLiteral -Value $Workspace)+
        '+ '' marker=''+ '+(ConvertTo-TestPowerShellLiteral -Value $MarkerPath)+
        '+ '' failpoint=''+ '+(ConvertTo-TestPowerShellLiteral -Value $Failpoint)+
        '); & '+(ConvertTo-TestPowerShellLiteral -Value $installerPath)+
        ' -WorkspaceRoot '+(ConvertTo-TestPowerShellLiteral -Value $Workspace)+
        ' -TestMode -TestFailpoint '+(ConvertTo-TestPowerShellLiteral -Value $Failpoint)+
        ' -TestFailpointMarkerPath '+(ConvertTo-TestPowerShellLiteral -Value $MarkerPath)+
        ' } catch { [Console]::Error.WriteLine(''FAILPOINT_CHILD_EXCEPTION: ''+$_.Exception.ToString()); [Console]::Error.WriteLine(''FAILPOINT_CHILD_STACK: ''+$_.ScriptStackTrace); exit 97 }'
    [System.IO.File]::WriteAllText($wrapperPath,$wrapperBody,(New-Object System.Text.UTF8Encoding($false)))
    $arguments=@('-NoLogo','-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-File','"'+$wrapperPath+'"')
    $prior=$env:LOCALAI_BASELINE_DEMO_TEST_MODE
    $env:LOCALAI_BASELINE_DEMO_TEST_MODE='ENABLED'
    $process=$null
    try{
        $process=Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -ArgumentList $arguments -WorkingDirectory $Package -PassThru -WindowStyle Hidden -RedirectStandardOutput $stdoutPath -RedirectStandardError $stderrPath
        $seen=$false
        for($i=0;$i -lt 300;$i++){
            if([System.IO.File]::Exists($MarkerPath)){$seen=$true;break}
            if($process.HasExited){
                $out='';$err=''
                if(Test-Path -LiteralPath $stdoutPath){$out=Get-Content -LiteralPath $stdoutPath -Raw}
                if(Test-Path -LiteralPath $stderrPath){$err=Get-Content -LiteralPath $stderrPath -Raw}
                throw ('Installer child exited before failpoint '+$Failpoint+' with code '+$process.ExitCode+'. stdout='+$out+' stderr='+$err)
            }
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


    # Transaction metadata is untrusted input. Every malformed identity/path/list field
    # must be rejected before a target or transaction backup is changed.
    $workspaceTxTamper = Join-Path $tempRoot 'WorkspaceTransactionTamper'
    New-TestWorkspace -Root $workspaceTxTamper -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $txTamperId = Invoke-TestInstall -Workspace $workspaceTxTamper -Package $packageDirectory
    $txTamperDirectory = Get-TestTransactionDirectory -Workspace $workspaceTxTamper -InstallId $txTamperId
    $txTamperPath = Join-Path $txTamperDirectory 'transaction.json'
    $pristineTransactionText = [System.IO.File]::ReadAllText($txTamperPath,[Text.Encoding]::UTF8)
    $pristineTransactionHash = Get-TestSha256 -Path $txTamperPath
    $txTargetHashes = Get-WorkspacePayloadHashes -Workspace $workspaceTxTamper -Entries $entries
    $transactionCases = @(
        [pscustomobject]@{Name='InstallId';Mutator={param($t)$t.InstallId='11111111111111111111111111111111'}},
        [pscustomobject]@{Name='PackageId';Mutator={param($t)$t.PackageId='FOREIGN_PACKAGE'}},
        [pscustomobject]@{Name='PackageVersion';Mutator={param($t)$t.PackageVersion='9.9.9'}},
        [pscustomobject]@{Name='WorkspaceRoot';Mutator={param($t)$t.WorkspaceRoot=([string]$t.WorkspaceRoot+'\redirected')}},
        [pscustomobject]@{Name='SchemaVersion';Mutator={param($t)$t.SchemaVersion=99}},
        [pscustomobject]@{Name='Status';Mutator={param($t)$t.Status='UnknownRecoveryState'}},
        [pscustomobject]@{Name='SourceCommit';Mutator={param($t)$t.SourceCommit='NOT_A_COMMIT_SHA'}},
        [pscustomobject]@{Name='TransactionIdentityDigest';Mutator={param($t)$t.TransactionIdentitySha256=('0'*64)}},
        [pscustomobject]@{Name='TargetPath';Mutator={param($t)$t.Files[0].RelativePath='../../outside.txt'}},
        [pscustomobject]@{Name='BackupPath';Mutator={param($t)$t.Files[0].BackupRelativePath='../../foreign/backup.bin'}},
        [pscustomobject]@{Name='DuplicateFile';Mutator={param($t)$t.Files[1].RelativePath=$t.Files[0].RelativePath}},
        [pscustomobject]@{Name='MissingFile';Mutator={param($t)$t.Files=@($t.Files|Select-Object -Skip 1)}},
        [pscustomobject]@{Name='ExtraFile';Mutator={param($t)$t.Files=@($t.Files)+@($t.Files[0])}},
        [pscustomobject]@{Name='MalformedInstalledHash';Mutator={param($t)$t.Files[0].InstalledSha256='NOT_A_SHA256'}},
        [pscustomobject]@{Name='MalformedOriginalHash';Mutator={param($t)$t.Files[0].OriginalSha256='BAD'}}
    )
    foreach($case in $transactionCases){
        $badTransaction=ConvertFrom-Json -InputObject $pristineTransactionText
        & $case.Mutator $badTransaction
        $badText=ConvertTo-Json -InputObject $badTransaction -Depth 40
        [System.IO.File]::WriteAllText($txTamperPath,$badText,(New-Object System.Text.UTF8Encoding($false)))
        Assert-TransactionThrows { Invoke-TestRollback -Workspace $workspaceTxTamper -InstallId $txTamperId } ('Tampered transaction '+$case.Name+' is rejected.')
        Assert-WorkspacePayloadHashes -Workspace $workspaceTxTamper -Entries $entries -Expected $txTargetHashes -Context ('Transaction '+$case.Name+' rejection leaves every target unchanged')
        [System.IO.File]::WriteAllText($txTamperPath,$pristineTransactionText,(New-Object System.Text.UTF8Encoding($false)))
        Assert-TransactionTrue ((Get-TestSha256 -Path $txTamperPath) -ceq $pristineTransactionHash) ('Transaction '+$case.Name+' test restores exact metadata bytes.')
    }
    $txOriginalBackupPath=Get-TestPayloadPath -Root (Join-Path $txTamperDirectory 'original') -RelativePath ([string]$entries[0].Path)
    $txOriginalBackupBytes=[System.IO.File]::ReadAllBytes($txOriginalBackupPath)
    [System.IO.File]::AppendAllText($txOriginalBackupPath,([Environment]::NewLine+'TAMPERED_BACKUP_BYTES'),(New-Object System.Text.UTF8Encoding($false)))
    Assert-TransactionThrows { Invoke-TestRollback -Workspace $workspaceTxTamper -InstallId $txTamperId } 'Changed backup bytes are rejected before target mutation.'
    Assert-WorkspacePayloadHashes -Workspace $workspaceTxTamper -Entries $entries -Expected $txTargetHashes -Context 'Changed backup rejection leaves all targets unchanged'
    [System.IO.File]::WriteAllBytes($txOriginalBackupPath,$txOriginalBackupBytes)
    Assert-TransactionTrue ((Get-TestSha256 -Path $txOriginalBackupPath) -ceq [string]$((ConvertFrom-Json -InputObject $pristineTransactionText).Files[0].OriginalSha256)) 'Original backup bytes are restored after the tamper test.'
    Assert-TransactionTrue ((Get-TestSha256 -Path $txTamperPath) -ceq $pristineTransactionHash) 'Transaction record remains byte-identical after all tamper cases.'

    # Component-wise reparse-point adversaries. Junctions are mandatory on Windows;
    # no symbolic-link privilege/developer-mode assumption is made.
    . $guardPath
    $packageAlias=Join-Path $tempRoot 'PackageRootJunction'
    New-TestJunction -LinkPath $packageAlias -TargetPath $packageDirectory
    Assert-PathThrows { [void](Assert-BaselineDemoNoReparsePoints -Path $packageAlias) } 'Package-root junction is rejected by component-wise containment.'
    Assert-PathThrows { [void](Get-BaselineDemoContainedPath -Root $packageAlias -RelativePath 'manifest.json' -Label 'Package root adversary') } 'Package manifest reads cannot traverse a package-root junction.'
    Remove-TestJunction -LinkPath $packageAlias

    $packageReparse=Join-Path $tempRoot 'PackagePayloadReparse'
    New-Item -ItemType Directory -Path $packageReparse -Force|Out-Null
    Copy-Item -Path (Join-Path $packageDirectory '*') -Destination $packageReparse -Recurse -Force
    $outsidePayload=Join-Path $tempRoot 'OutsidePackagePayload'
    $payloadLauncher=Join-Path (Join-Path $packageReparse 'payload') 'Launcher'
    Copy-Item -LiteralPath $payloadLauncher -Destination $outsidePayload -Recurse -Force
    Remove-Item -LiteralPath $payloadLauncher -Recurse -Force
    New-TestJunction -LinkPath $payloadLauncher -TargetPath $outsidePayload
    $outsidePayloadHashes=Get-OutsideTreeHashes -Root $outsidePayload
    $workspacePayloadRedirect=Join-Path $tempRoot 'WorkspacePayloadRedirect'
    New-TestWorkspace -Root $workspacePayloadRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $workspacePayloadBefore=Get-WorkspacePayloadHashes -Workspace $workspacePayloadRedirect -Entries $entries
    Assert-PathThrows { Invoke-TestInstall -Workspace $workspacePayloadRedirect -Package $packageReparse } 'Payload ancestor junction is rejected before payload bytes are consumed.'
    Assert-OutsideTreeHashes -Root $outsidePayload -Expected $outsidePayloadHashes -Context 'Payload junction rejection leaves outside package files unchanged'
    Assert-WorkspacePayloadHashes -Workspace $workspacePayloadRedirect -Entries $entries -Expected $workspacePayloadBefore -Context 'Payload junction rejection leaves workspace targets unchanged'
    Assert-PathTrue (-not (Test-Path -LiteralPath (Join-Path $workspacePayloadRedirect 'Tools\BaselineDemo\Backups'))) 'Payload junction rejection creates no workspace backup transaction.'
    Remove-TestJunction -LinkPath $payloadLauncher

    $workspaceRootActual=Join-Path $tempRoot 'WorkspaceRootActual'
    New-TestWorkspace -Root $workspaceRootActual -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $workspaceRootAlias=Join-Path $tempRoot 'WorkspaceRootJunction'
    New-TestJunction -LinkPath $workspaceRootAlias -TargetPath $workspaceRootActual
    $workspaceRootBefore=Get-WorkspacePayloadHashes -Workspace $workspaceRootActual -Entries $entries
    Assert-PathThrows { Invoke-TestInstall -Workspace $workspaceRootAlias -Package $packageDirectory } 'Workspace-root junction is rejected before installation.'
    Assert-WorkspacePayloadHashes -Workspace $workspaceRootActual -Entries $entries -Expected $workspaceRootBefore -Context 'Workspace-root junction rejection leaves all targets unchanged'
    Remove-TestJunction -LinkPath $workspaceRootAlias

    $workspaceTargetRedirect=Join-Path $tempRoot 'WorkspaceTargetRedirect'
    New-TestWorkspace -Root $workspaceTargetRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $launcherTarget=Join-Path $workspaceTargetRedirect 'Launcher'
    $outsideWorkspaceTarget=Join-Path $tempRoot 'OutsideWorkspaceTarget'
    Move-Item -LiteralPath $launcherTarget -Destination $outsideWorkspaceTarget
    New-TestJunction -LinkPath $launcherTarget -TargetPath $outsideWorkspaceTarget
    $outsideTargetHashes=Get-OutsideTreeHashes -Root $outsideWorkspaceTarget
    Assert-PathThrows { Invoke-TestInstall -Workspace $workspaceTargetRedirect -Package $packageDirectory } 'Workspace target ancestor junction is rejected before any replacement.'
    Assert-OutsideTreeHashes -Root $outsideWorkspaceTarget -Expected $outsideTargetHashes -Context 'Workspace target junction rejection performs no outside write'
    Remove-TestJunction -LinkPath $launcherTarget
    Move-Item -LiteralPath $outsideWorkspaceTarget -Destination $launcherTarget

    $workspaceBackupRedirect=Join-Path $tempRoot 'WorkspaceBackupRedirect'
    New-TestWorkspace -Root $workspaceBackupRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $workspaceBackupBase=Join-Path $workspaceBackupRedirect 'Tools\BaselineDemo'
    New-Item -ItemType Directory -Path $workspaceBackupBase -Force|Out-Null
    $outsideBackups=Join-Path $tempRoot 'OutsideBackups'
    New-Item -ItemType Directory -Path $outsideBackups -Force|Out-Null
    $backupJunction=Join-Path $workspaceBackupBase 'Backups'
    New-TestJunction -LinkPath $backupJunction -TargetPath $outsideBackups
    $outsideBackupsBefore=Get-OutsideTreeHashes -Root $outsideBackups
    $workspaceBackupBefore=Get-WorkspacePayloadHashes -Workspace $workspaceBackupRedirect -Entries $entries
    Assert-PathThrows { Invoke-TestInstall -Workspace $workspaceBackupRedirect -Package $packageDirectory } 'Backups ancestor junction is rejected before a backup can be written.'
    Assert-OutsideTreeHashes -Root $outsideBackups -Expected $outsideBackupsBefore -Context 'Backups junction rejection performs no outside write'
    Assert-WorkspacePayloadHashes -Workspace $workspaceBackupRedirect -Entries $entries -Expected $workspaceBackupBefore -Context 'Backups junction rejection leaves targets unchanged'
    Remove-TestJunction -LinkPath $backupJunction

    $workspaceStageRedirect=Join-Path $tempRoot 'WorkspaceStageRedirect'
    New-TestWorkspace -Root $workspaceStageRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $workspaceStageBase=Join-Path $workspaceStageRedirect 'Tools\BaselineDemo'
    New-Item -ItemType Directory -Path $workspaceStageBase -Force|Out-Null
    $outsideStaging=Join-Path $tempRoot 'OutsideStaging'
    New-Item -ItemType Directory -Path $outsideStaging -Force|Out-Null
    $stagingJunction=Join-Path $workspaceStageBase 'Staging'
    New-TestJunction -LinkPath $stagingJunction -TargetPath $outsideStaging
    $outsideStagingBefore=Get-OutsideTreeHashes -Root $outsideStaging
    $workspaceStageBefore=Get-WorkspacePayloadHashes -Workspace $workspaceStageRedirect -Entries $entries
    Assert-PathThrows { Invoke-TestInstall -Workspace $workspaceStageRedirect -Package $packageDirectory } 'Staging ancestor junction is rejected before staging bytes are written.'
    Assert-OutsideTreeHashes -Root $outsideStaging -Expected $outsideStagingBefore -Context 'Staging junction rejection performs no outside write'
    Assert-WorkspacePayloadHashes -Workspace $workspaceStageRedirect -Entries $entries -Expected $workspaceStageBefore -Context 'Staging junction rejection leaves targets unchanged'
    Remove-TestJunction -LinkPath $stagingJunction

    # Rollback independently rejects backup and target ancestor junctions before
    # changing any installed payload bytes.
    $workspaceRollbackBackupRedirect=Join-Path $tempRoot 'WorkspaceRollbackBackupRedirect'
    New-TestWorkspace -Root $workspaceRollbackBackupRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $rollbackBackupId=Invoke-TestInstall -Workspace $workspaceRollbackBackupRedirect -Package $packageDirectory
    $rollbackBackupTx=Get-TestTransactionDirectory -Workspace $workspaceRollbackBackupRedirect -InstallId $rollbackBackupId
    $rollbackOriginal=Join-Path $rollbackBackupTx 'original'
    $outsideRollbackBackup=Join-Path $tempRoot 'OutsideRollbackBackup'
    Move-Item -LiteralPath $rollbackOriginal -Destination $outsideRollbackBackup
    New-TestJunction -LinkPath $rollbackOriginal -TargetPath $outsideRollbackBackup
    $outsideRollbackBackupHashes=Get-OutsideTreeHashes -Root $outsideRollbackBackup
    $rollbackBackupTargetHashes=Get-WorkspacePayloadHashes -Workspace $workspaceRollbackBackupRedirect -Entries $entries
    Assert-PathThrows { Invoke-TestRollback -Workspace $workspaceRollbackBackupRedirect -InstallId $rollbackBackupId } 'Rollback refuses a junction at the original-backup ancestor.'
    Assert-OutsideTreeHashes -Root $outsideRollbackBackup -Expected $outsideRollbackBackupHashes -Context 'Rollback backup junction rejection leaves external backups unchanged'
    Assert-WorkspacePayloadHashes -Workspace $workspaceRollbackBackupRedirect -Entries $entries -Expected $rollbackBackupTargetHashes -Context 'Rollback backup junction rejection leaves targets unchanged'
    Remove-TestJunction -LinkPath $rollbackOriginal
    Move-Item -LiteralPath $outsideRollbackBackup -Destination $rollbackOriginal
    Invoke-TestRollback -Workspace $workspaceRollbackBackupRedirect -InstallId $rollbackBackupId

    $workspaceRollbackTargetRedirect=Join-Path $tempRoot 'WorkspaceRollbackTargetRedirect'
    New-TestWorkspace -Root $workspaceRollbackTargetRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $rollbackTargetId=Invoke-TestInstall -Workspace $workspaceRollbackTargetRedirect -Package $packageDirectory
    $rollbackLauncher=Join-Path $workspaceRollbackTargetRedirect 'Launcher'
    $outsideRollbackTarget=Join-Path $tempRoot 'OutsideRollbackTarget'
    Move-Item -LiteralPath $rollbackLauncher -Destination $outsideRollbackTarget
    New-TestJunction -LinkPath $rollbackLauncher -TargetPath $outsideRollbackTarget
    $outsideRollbackTargetHashes=Get-OutsideTreeHashes -Root $outsideRollbackTarget
    Assert-PathThrows { Invoke-TestRollback -Workspace $workspaceRollbackTargetRedirect -InstallId $rollbackTargetId } 'Rollback refuses a target-ancestor junction before replacing or removing files.'
    Assert-OutsideTreeHashes -Root $outsideRollbackTarget -Expected $outsideRollbackTargetHashes -Context 'Rollback target junction rejection leaves outside files unchanged'
    Remove-TestJunction -LinkPath $rollbackLauncher
    Move-Item -LiteralPath $outsideRollbackTarget -Destination $rollbackLauncher
    Invoke-TestRollback -Workspace $workspaceRollbackTargetRedirect -InstallId $rollbackTargetId

    # Transaction-directory junctions are rejected during discovery before records
    # or targets are followed.
    $workspaceTransactionDirectoryRedirect=Join-Path $tempRoot 'WorkspaceTransactionDirectoryRedirect'
    New-TestWorkspace -Root $workspaceTransactionDirectoryRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $transactionDirectoryId=Invoke-TestInstall -Workspace $workspaceTransactionDirectoryRedirect -Package $packageDirectory
    $transactionDirectory=Get-TestTransactionDirectory -Workspace $workspaceTransactionDirectoryRedirect -InstallId $transactionDirectoryId
    $outsideTransactionDirectory=Join-Path $tempRoot 'OutsideTransactionDirectory'
    Move-Item -LiteralPath $transactionDirectory -Destination $outsideTransactionDirectory
    New-TestJunction -LinkPath $transactionDirectory -TargetPath $outsideTransactionDirectory
    $outsideTransactionHashes=Get-OutsideTreeHashes -Root $outsideTransactionDirectory
    $transactionDirectoryTargets=Get-WorkspacePayloadHashes -Workspace $workspaceTransactionDirectoryRedirect -Entries $entries
    Assert-PathThrows { Invoke-TestRollback -Workspace $workspaceTransactionDirectoryRedirect -InstallId $transactionDirectoryId } 'Transaction-directory junction is rejected before transaction.json is read.'
    Assert-OutsideTreeHashes -Root $outsideTransactionDirectory -Expected $outsideTransactionHashes -Context 'Transaction-directory junction rejection leaves external transaction bytes unchanged'
    Assert-WorkspacePayloadHashes -Workspace $workspaceTransactionDirectoryRedirect -Entries $entries -Expected $transactionDirectoryTargets -Context 'Transaction-directory junction rejection leaves targets unchanged'
    Remove-TestJunction -LinkPath $transactionDirectory
    Move-Item -LiteralPath $outsideTransactionDirectory -Destination $transactionDirectory
    Invoke-TestRollback -Workspace $workspaceTransactionDirectoryRedirect -InstallId $transactionDirectoryId

    # Rollback preflights both deterministic restore temp and replacement-backup
    # leaf paths before changing any of the seven targets.
    $workspaceRestoreTempRedirect=Join-Path $tempRoot 'WorkspaceRestoreTempRedirect'
    New-TestWorkspace -Root $workspaceRestoreTempRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $restoreTempId=Invoke-TestInstall -Workspace $workspaceRestoreTempRedirect -Package $packageDirectory
    $restoreTempTarget=Get-TestPayloadPath -Root $workspaceRestoreTempRedirect -RelativePath ([string]$entries[0].Path)
    $restoreTempPath=$restoreTempTarget+'.restore-'+$restoreTempId
    $outsideRestoreTemp=Join-Path $tempRoot 'OutsideRestoreTemp'
    New-Item -ItemType Directory -Path $outsideRestoreTemp -Force|Out-Null
    New-TestJunction -LinkPath $restoreTempPath -TargetPath $outsideRestoreTemp
    $outsideRestoreTempHashes=Get-OutsideTreeHashes -Root $outsideRestoreTemp
    $restoreTempTargets=Get-WorkspacePayloadHashes -Workspace $workspaceRestoreTempRedirect -Entries $entries
    Assert-PathThrows { Invoke-TestRollback -Workspace $workspaceRestoreTempRedirect -InstallId $restoreTempId } 'Rollback restore-temp junction is rejected during the all-target preflight.'
    Assert-OutsideTreeHashes -Root $outsideRestoreTemp -Expected $outsideRestoreTempHashes -Context 'Restore-temp junction rejection leaves outside directory unchanged'
    Assert-WorkspacePayloadHashes -Workspace $workspaceRestoreTempRedirect -Entries $entries -Expected $restoreTempTargets -Context 'Restore-temp junction rejection leaves every target unchanged'
    Remove-TestJunction -LinkPath $restoreTempPath
    Invoke-TestRollback -Workspace $workspaceRestoreTempRedirect -InstallId $restoreTempId

    $workspaceReplaceBackupRedirect=Join-Path $tempRoot 'WorkspaceReplaceBackupRedirect'
    New-TestWorkspace -Root $workspaceReplaceBackupRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $replaceBackupId=Invoke-TestInstall -Workspace $workspaceReplaceBackupRedirect -Package $packageDirectory
    $replaceBackupTarget=Get-TestPayloadPath -Root $workspaceReplaceBackupRedirect -RelativePath ([string]$entries[0].Path)
    $replaceBackupPath=$replaceBackupTarget+'.rollback-replacement-backup-'+$replaceBackupId
    $outsideReplaceBackup=Join-Path $tempRoot 'OutsideReplaceBackup'
    New-Item -ItemType Directory -Path $outsideReplaceBackup -Force|Out-Null
    New-TestJunction -LinkPath $replaceBackupPath -TargetPath $outsideReplaceBackup
    $outsideReplaceBackupHashes=Get-OutsideTreeHashes -Root $outsideReplaceBackup
    $replaceBackupTargets=Get-WorkspacePayloadHashes -Workspace $workspaceReplaceBackupRedirect -Entries $entries
    Assert-PathThrows { Invoke-TestRollback -Workspace $workspaceReplaceBackupRedirect -InstallId $replaceBackupId } 'Rollback replacement-backup junction is rejected during the all-target preflight.'
    Assert-OutsideTreeHashes -Root $outsideReplaceBackup -Expected $outsideReplaceBackupHashes -Context 'Replacement-backup junction rejection leaves outside directory unchanged'
    Assert-WorkspacePayloadHashes -Workspace $workspaceReplaceBackupRedirect -Entries $entries -Expected $replaceBackupTargets -Context 'Replacement-backup junction rejection leaves every target unchanged'
    Remove-TestJunction -LinkPath $replaceBackupPath
    Invoke-TestRollback -Workspace $workspaceReplaceBackupRedirect -InstallId $replaceBackupId

    # Directory symbolic links are tested when the runner permits their creation;
    # junction coverage above is mandatory and does not rely on that privilege.
    $symbolTarget=Join-Path $tempRoot 'SymbolicLinkTarget'
    $symbolLink=Join-Path $tempRoot 'SymbolicLinkProbe'
    New-Item -ItemType Directory -Path $symbolTarget -Force|Out-Null
    $symbolCreated=$false
    try{
        New-Item -ItemType SymbolicLink -Path $symbolLink -Target $symbolTarget -ErrorAction Stop|Out-Null
        $symbolCreated=$true
    }catch{
        Write-Host ('SYMBOLIC_LINK_TEST_SKIPPED: '+$_.Exception.Message) -ForegroundColor DarkYellow
    }
    if($symbolCreated){
        [void]$script:testJunctions.Add($symbolLink)
        Assert-PathThrows { [void](Assert-BaselineDemoNoReparsePoints -Path $symbolLink) } 'Available directory symbolic links are rejected.'
        Remove-TestJunction -LinkPath $symbolLink
    }
    $outsideSymbolicFile=Join-Path $tempRoot 'OutsideSymbolicFile.txt'
    [System.IO.File]::WriteAllText($outsideSymbolicFile,'outside-file-link-target',(New-Object System.Text.UTF8Encoding($false)))
    $symbolFile=Join-Path $tempRoot 'SymbolicFileProbe.txt'
    $symbolFileCreated=$false
    try{
        New-Item -ItemType SymbolicLink -Path $symbolFile -Target $outsideSymbolicFile -ErrorAction Stop|Out-Null
        $symbolFileCreated=$true
    }catch{
        Write-Host ('FILE_SYMBOLIC_LINK_TEST_SKIPPED: '+$_.Exception.Message) -ForegroundColor DarkYellow
    }
    if($symbolFileCreated){
        [void]$script:testJunctions.Add($symbolFile)
        Assert-PathThrows { [void](Assert-BaselineDemoNoReparsePoints -Path $symbolFile) } 'Available file symbolic links are rejected.'
        Remove-TestJunction -LinkPath $symbolFile
    }

    # When Windows permits file symbolic links, protect transaction.json itself as well.
    $workspaceTransactionFileLink=Join-Path $tempRoot 'WorkspaceTransactionFileLink'
    New-TestWorkspace -Root $workspaceTransactionFileLink -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $transactionFileLinkId=Invoke-TestInstall -Workspace $workspaceTransactionFileLink -Package $packageDirectory
    $transactionFileLinkDirectory=Get-TestTransactionDirectory -Workspace $workspaceTransactionFileLink -InstallId $transactionFileLinkId
    $transactionFileLinkPath=Join-Path $transactionFileLinkDirectory 'transaction.json'
    $outsideTransactionFile=Join-Path $tempRoot 'OutsideTransactionRecord.json'
    Move-Item -LiteralPath $transactionFileLinkPath -Destination $outsideTransactionFile
    $transactionFileLinkCreated=$false
    try{
        New-Item -ItemType SymbolicLink -Path $transactionFileLinkPath -Target $outsideTransactionFile -ErrorAction Stop|Out-Null
        $transactionFileLinkCreated=$true
    }catch{
        Write-Host ('TRANSACTION_FILE_SYMLINK_TEST_SKIPPED: '+$_.Exception.Message) -ForegroundColor DarkYellow
        Move-Item -LiteralPath $outsideTransactionFile -Destination $transactionFileLinkPath
    }
    if($transactionFileLinkCreated){
        [void]$script:testJunctions.Add($transactionFileLinkPath)
        $outsideTransactionFileHash=Get-TestSha256 -Path $outsideTransactionFile
        $transactionFileTargets=Get-WorkspacePayloadHashes -Workspace $workspaceTransactionFileLink -Entries $entries
        Assert-PathThrows { Invoke-TestRollback -Workspace $workspaceTransactionFileLink -InstallId $transactionFileLinkId } 'Transaction.json file symlink is rejected before transaction contents are read.'
        Assert-PathTrue ((Get-TestSha256 -Path $outsideTransactionFile) -ceq $outsideTransactionFileHash) 'Transaction.json symlink rejection leaves the external record unchanged.'
        Assert-WorkspacePayloadHashes -Workspace $workspaceTransactionFileLink -Entries $entries -Expected $transactionFileTargets -Context 'Transaction.json symlink rejection leaves targets unchanged'
        Remove-TestJunction -LinkPath $transactionFileLinkPath
        Move-Item -LiteralPath $outsideTransactionFile -Destination $transactionFileLinkPath
        Invoke-TestRollback -Workspace $workspaceTransactionFileLink -InstallId $transactionFileLinkId
    }

    # Hard-kill two independent Prepared transactions. Default recovery must stop
    # on ambiguity; explicit recovery of either transaction must be safe and repeatable.
    $workspaceCrashPrepared=Join-Path $tempRoot 'WorkspaceCrashPrepared'
    New-TestWorkspace -Root $workspaceCrashPrepared -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $preparedBefore=Get-WorkspacePayloadHashes -Workspace $workspaceCrashPrepared -Entries $entries
    $markerPreparedOne=Join-Path $tempRoot 'FailpointPreparedOne.marker'
    Start-TestInstallerFailpoint -Workspace $workspaceCrashPrepared -Package $packageDirectory -Failpoint 'AfterPrepared' -MarkerPath $markerPreparedOne
    $backupRootPrepared=Join-Path $workspaceCrashPrepared 'Tools\BaselineDemo\Backups'
    $preparedIdOne=[string](Get-ChildItem -LiteralPath $backupRootPrepared -Directory|Select-Object -First 1 -ExpandProperty Name)
    $preparedTxOne=Get-TestTransactionDirectory -Workspace $workspaceCrashPrepared -InstallId $preparedIdOne
    Assert-CrashTrue ([string]((Get-Content -LiteralPath (Join-Path $preparedTxOne 'transaction.json') -Raw|ConvertFrom-Json).Status) -ceq 'Prepared') 'Hard interruption after Prepared leaves durable Prepared state.'
    $markerPreparedTwo=Join-Path $tempRoot 'FailpointPreparedTwo.marker'
    Start-TestInstallerFailpoint -Workspace $workspaceCrashPrepared -Package $packageDirectory -Failpoint 'AfterPrepared' -MarkerPath $markerPreparedTwo
    $preparedIds=@(Get-ChildItem -LiteralPath $backupRootPrepared -Directory|Select-Object -ExpandProperty Name)
    Assert-CrashTrue ($preparedIds.Count -eq 2) 'Two independent unresolved transactions are recorded.'
    Assert-TransactionThrows { Invoke-TestRollbackDefault -Workspace $workspaceCrashPrepared } 'Default recovery refuses multiple unresolved transactions instead of guessing.'
    Assert-WorkspacePayloadHashes -Workspace $workspaceCrashPrepared -Entries $entries -Expected $preparedBefore -Context 'Ambiguous default recovery changes no target files'
    $preparedIdTwo=@($preparedIds|Where-Object{$_ -cne $preparedIdOne})[0]
    Invoke-TestRollback -Workspace $workspaceCrashPrepared -InstallId $preparedIdTwo
    Invoke-TestRollback -Workspace $workspaceCrashPrepared -InstallId $preparedIdOne
    Invoke-TestRollback -Workspace $workspaceCrashPrepared -InstallId $preparedIdTwo
    Assert-WorkspacePayloadHashes -Workspace $workspaceCrashPrepared -Entries $entries -Expected $preparedBefore -Context 'Explicit Prepared recovery restores every original byte'
    foreach($id in @($preparedIdOne,$preparedIdTwo)){
        $tx=Get-Content -LiteralPath (Join-Path (Get-TestTransactionDirectory -Workspace $workspaceCrashPrepared -InstallId $id) 'transaction.json') -Raw|ConvertFrom-Json
        Assert-CrashTrue ([string]$tx.Status -ceq 'RolledBack') ('Prepared recovery reaches terminal state '+$id)
        foreach($record in @($tx.Files|Where-Object{$_.ExistedBefore})){
            $backup=Get-TestPayloadPath -Root (Join-Path (Get-TestTransactionDirectory -Workspace $workspaceCrashPrepared -InstallId $id) 'original') -RelativePath ([string]$record.BackupRelativePath)
            Assert-CrashTrue ((Get-TestSha256 -Path $backup) -ceq [string]$record.OriginalSha256) ('Prepared recovery retains verified backup '+$record.RelativePath)
        }
    }

    # Kill after the first filesystem replacement but before its progress commit.
    # Default recovery must infer that post-replacement state from exact bytes/hash.
    $workspaceCrashReplacing=Join-Path $tempRoot 'WorkspaceCrashReplacing'
    New-TestWorkspace -Root $workspaceCrashReplacing -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $replacingBefore=Get-WorkspacePayloadHashes -Workspace $workspaceCrashReplacing -Entries $entries
    $markerReplacing=Join-Path $tempRoot 'FailpointReplacing.marker'
    Start-TestInstallerFailpoint -Workspace $workspaceCrashReplacing -Package $packageDirectory -Failpoint 'AfterFirstReplacementBeforeProgress' -MarkerPath $markerReplacing
    $replacingBackupRoot=Join-Path $workspaceCrashReplacing 'Tools\BaselineDemo\Backups'
    $replacingId=[string](Get-ChildItem -LiteralPath $replacingBackupRoot -Directory|Select-Object -First 1 -ExpandProperty Name)
    $replacingTxDirectory=Get-TestTransactionDirectory -Workspace $workspaceCrashReplacing -InstallId $replacingId
    $replacingTxPath=Join-Path $replacingTxDirectory 'transaction.json'
    $replacingTx=Get-Content -LiteralPath $replacingTxPath -Raw|ConvertFrom-Json
    Assert-CrashTrue ([string]$replacingTx.Status -ceq 'Installing') 'Replacement-loop interruption leaves durable Installing status.'
    Assert-CrashTrue ([string]$replacingTx.Files[0].InstallProgress -ceq 'Pending') 'Failpoint occurs before first per-file progress commit.'
    $firstTarget=Get-TestPayloadPath -Root $workspaceCrashReplacing -RelativePath ([string]$entries[0].Path)
    Assert-CrashTrue ((Get-TestSha256 -Path $firstTarget) -ceq ([string]$entries[0].Sha256).ToLowerInvariant()) 'At least one target replacement completed before hard termination.'
    Invoke-TestRollbackDefault -Workspace $workspaceCrashReplacing
    Assert-WorkspacePayloadHashes -Workspace $workspaceCrashReplacing -Entries $entries -Expected $replacingBefore -Context 'Default interrupted-install recovery restores all targets'
    $recoveredTx=Get-Content -LiteralPath $replacingTxPath -Raw|ConvertFrom-Json
    Assert-CrashTrue ([string]$recoveredTx.Status -ceq 'RolledBack') 'Interrupted replacement recovery reaches RolledBack.'
    foreach($record in @($recoveredTx.Files|Where-Object{$_.ExistedBefore})){
        $backup=Get-TestPayloadPath -Root (Join-Path $replacingTxDirectory 'original') -RelativePath ([string]$record.BackupRelativePath)
        Assert-CrashTrue ((Get-TestSha256 -Path $backup) -ceq [string]$record.OriginalSha256) ('Interrupted recovery retains backup '+$record.RelativePath)
    }
    Invoke-TestRollbackDefault -Workspace $workspaceCrashReplacing
    Assert-WorkspacePayloadHashes -Workspace $workspaceCrashReplacing -Entries $entries -Expected $replacingBefore -Context 'Repeated default recovery is a safe no-op'

    Write-Host 'BASELINE DEMO PACKAGE TESTS PASS' -ForegroundColor Green
    Write-Host ('BASELINE_DEMO_PACKAGE_ASSERTION_COUNT: ' + $script:assertions)
    Write-Host ('BASELINE_DEMO_PATH_ASSERTION_COUNT: ' + $script:pathAssertions)
    Write-Host ('BASELINE_DEMO_TRANSACTION_ASSERTION_COUNT: ' + $script:transactionAssertions)
    Write-Host ('BASELINE_DEMO_CRASH_ASSERTION_COUNT: ' + $script:crashAssertions)
}
catch {
    $failed = $true
    Write-Host ('BASELINE DEMO PACKAGE TEST FAILURE: ' + $_.Exception.Message) -ForegroundColor Red
    Write-Host $_.ScriptStackTrace -ForegroundColor DarkGray
}
finally {
    for($i=$script:testJunctions.Count-1;$i -ge 0;$i--){
        try{Remove-TestJunction -LinkPath ([string]$script:testJunctions[$i])}catch{Write-Warning ('Test junction cleanup failed: '+$_.Exception.Message)}
    }
    if (Test-Path -LiteralPath $tempRoot -PathType Container) {
        Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}

if ($failed) { exit 1 }
exit 0
}|Select-Object -Last 1)
    if($id -notmatch '^[0-9a-fA-F]{32}function Invoke-TestRollback {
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
    [void]$script:testJunctions.Add($LinkPath)
}
function Remove-TestJunction {
    param([string]$LinkPath)
    if([System.IO.File]::Exists($LinkPath)){
        $attributes=[System.IO.File]::GetAttributes($LinkPath)
        if(($attributes -band [System.IO.FileAttributes]::ReparsePoint) -eq 0){throw ('Refusing to remove a non-symbolic file path as a test link: '+$LinkPath)}
        [System.IO.File]::Delete($LinkPath)
    }elseif([System.IO.Directory]::Exists($LinkPath)){
        $attributes=[System.IO.File]::GetAttributes($LinkPath)
        if(($attributes -band [System.IO.FileAttributes]::ReparsePoint) -eq 0){throw ('Refusing to remove a non-junction path as a test link: '+$LinkPath)}
        [System.IO.Directory]::Delete($LinkPath,$false)
    }
    for($i=$script:testJunctions.Count-1;$i -ge 0;$i--){if([string]$script:testJunctions[$i] -ieq $LinkPath){$script:testJunctions.RemoveAt($i)}}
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
    $stdoutPath=$MarkerPath+'.stdout.log'
    $stderrPath=$MarkerPath+'.stderr.log'
    function ConvertTo-TestPowerShellLiteral {
        param([string]$Value)
        return ("'" + $Value.Replace("'","''") + "'")
    }
    $wrapperPath=$MarkerPath+'.child.ps1'
    $wrapperBody='$env:LOCALAI_BASELINE_DEMO_TEST_MODE=''ENABLED''; $ErrorActionPreference=''Stop''; try { Write-Output (''FAILPOINT_CHILD_ARGS workspace=''+ '+(ConvertTo-TestPowerShellLiteral -Value $Workspace)+
        '+ '' marker=''+ '+(ConvertTo-TestPowerShellLiteral -Value $MarkerPath)+
        '+ '' failpoint=''+ '+(ConvertTo-TestPowerShellLiteral -Value $Failpoint)+
        '); & '+(ConvertTo-TestPowerShellLiteral -Value $installerPath)+
        ' -WorkspaceRoot '+(ConvertTo-TestPowerShellLiteral -Value $Workspace)+
        ' -TestMode -TestFailpoint '+(ConvertTo-TestPowerShellLiteral -Value $Failpoint)+
        ' -TestFailpointMarkerPath '+(ConvertTo-TestPowerShellLiteral -Value $MarkerPath)+
        ' } catch { [Console]::Error.WriteLine(''FAILPOINT_CHILD_EXCEPTION: ''+$_.Exception.ToString()); [Console]::Error.WriteLine(''FAILPOINT_CHILD_STACK: ''+$_.ScriptStackTrace); exit 97 }'
    [System.IO.File]::WriteAllText($wrapperPath,$wrapperBody,(New-Object System.Text.UTF8Encoding($false)))
    $arguments=@('-NoLogo','-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-File','"'+$wrapperPath+'"')
    $prior=$env:LOCALAI_BASELINE_DEMO_TEST_MODE
    $env:LOCALAI_BASELINE_DEMO_TEST_MODE='ENABLED'
    $process=$null
    try{
        $process=Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -ArgumentList $arguments -WorkingDirectory $Package -PassThru -WindowStyle Hidden -RedirectStandardOutput $stdoutPath -RedirectStandardError $stderrPath
        $seen=$false
        for($i=0;$i -lt 300;$i++){
            if([System.IO.File]::Exists($MarkerPath)){$seen=$true;break}
            if($process.HasExited){
                $out='';$err=''
                if(Test-Path -LiteralPath $stdoutPath){$out=Get-Content -LiteralPath $stdoutPath -Raw}
                if(Test-Path -LiteralPath $stderrPath){$err=Get-Content -LiteralPath $stderrPath -Raw}
                throw ('Installer child exited before failpoint '+$Failpoint+' with code '+$process.ExitCode+'. stdout='+$out+' stderr='+$err)
            }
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


    # Transaction metadata is untrusted input. Every malformed identity/path/list field
    # must be rejected before a target or transaction backup is changed.
    $workspaceTxTamper = Join-Path $tempRoot 'WorkspaceTransactionTamper'
    New-TestWorkspace -Root $workspaceTxTamper -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $txTamperId = Invoke-TestInstall -Workspace $workspaceTxTamper -Package $packageDirectory
    $txTamperDirectory = Get-TestTransactionDirectory -Workspace $workspaceTxTamper -InstallId $txTamperId
    $txTamperPath = Join-Path $txTamperDirectory 'transaction.json'
    $pristineTransactionText = [System.IO.File]::ReadAllText($txTamperPath,[Text.Encoding]::UTF8)
    $pristineTransactionHash = Get-TestSha256 -Path $txTamperPath
    $txTargetHashes = Get-WorkspacePayloadHashes -Workspace $workspaceTxTamper -Entries $entries
    $transactionCases = @(
        [pscustomobject]@{Name='InstallId';Mutator={param($t)$t.InstallId='11111111111111111111111111111111'}},
        [pscustomobject]@{Name='PackageId';Mutator={param($t)$t.PackageId='FOREIGN_PACKAGE'}},
        [pscustomobject]@{Name='PackageVersion';Mutator={param($t)$t.PackageVersion='9.9.9'}},
        [pscustomobject]@{Name='WorkspaceRoot';Mutator={param($t)$t.WorkspaceRoot=([string]$t.WorkspaceRoot+'\redirected')}},
        [pscustomobject]@{Name='SchemaVersion';Mutator={param($t)$t.SchemaVersion=99}},
        [pscustomobject]@{Name='Status';Mutator={param($t)$t.Status='UnknownRecoveryState'}},
        [pscustomobject]@{Name='SourceCommit';Mutator={param($t)$t.SourceCommit='NOT_A_COMMIT_SHA'}},
        [pscustomobject]@{Name='TransactionIdentityDigest';Mutator={param($t)$t.TransactionIdentitySha256=('0'*64)}},
        [pscustomobject]@{Name='TargetPath';Mutator={param($t)$t.Files[0].RelativePath='../../outside.txt'}},
        [pscustomobject]@{Name='BackupPath';Mutator={param($t)$t.Files[0].BackupRelativePath='../../foreign/backup.bin'}},
        [pscustomobject]@{Name='DuplicateFile';Mutator={param($t)$t.Files[1].RelativePath=$t.Files[0].RelativePath}},
        [pscustomobject]@{Name='MissingFile';Mutator={param($t)$t.Files=@($t.Files|Select-Object -Skip 1)}},
        [pscustomobject]@{Name='ExtraFile';Mutator={param($t)$t.Files=@($t.Files)+@($t.Files[0])}},
        [pscustomobject]@{Name='MalformedInstalledHash';Mutator={param($t)$t.Files[0].InstalledSha256='NOT_A_SHA256'}},
        [pscustomobject]@{Name='MalformedOriginalHash';Mutator={param($t)$t.Files[0].OriginalSha256='BAD'}}
    )
    foreach($case in $transactionCases){
        $badTransaction=ConvertFrom-Json -InputObject $pristineTransactionText
        & $case.Mutator $badTransaction
        $badText=ConvertTo-Json -InputObject $badTransaction -Depth 40
        [System.IO.File]::WriteAllText($txTamperPath,$badText,(New-Object System.Text.UTF8Encoding($false)))
        Assert-TransactionThrows { Invoke-TestRollback -Workspace $workspaceTxTamper -InstallId $txTamperId } ('Tampered transaction '+$case.Name+' is rejected.')
        Assert-WorkspacePayloadHashes -Workspace $workspaceTxTamper -Entries $entries -Expected $txTargetHashes -Context ('Transaction '+$case.Name+' rejection leaves every target unchanged')
        [System.IO.File]::WriteAllText($txTamperPath,$pristineTransactionText,(New-Object System.Text.UTF8Encoding($false)))
        Assert-TransactionTrue ((Get-TestSha256 -Path $txTamperPath) -ceq $pristineTransactionHash) ('Transaction '+$case.Name+' test restores exact metadata bytes.')
    }
    $txOriginalBackupPath=Get-TestPayloadPath -Root (Join-Path $txTamperDirectory 'original') -RelativePath ([string]$entries[0].Path)
    $txOriginalBackupBytes=[System.IO.File]::ReadAllBytes($txOriginalBackupPath)
    [System.IO.File]::AppendAllText($txOriginalBackupPath,([Environment]::NewLine+'TAMPERED_BACKUP_BYTES'),(New-Object System.Text.UTF8Encoding($false)))
    Assert-TransactionThrows { Invoke-TestRollback -Workspace $workspaceTxTamper -InstallId $txTamperId } 'Changed backup bytes are rejected before target mutation.'
    Assert-WorkspacePayloadHashes -Workspace $workspaceTxTamper -Entries $entries -Expected $txTargetHashes -Context 'Changed backup rejection leaves all targets unchanged'
    [System.IO.File]::WriteAllBytes($txOriginalBackupPath,$txOriginalBackupBytes)
    Assert-TransactionTrue ((Get-TestSha256 -Path $txOriginalBackupPath) -ceq [string]$((ConvertFrom-Json -InputObject $pristineTransactionText).Files[0].OriginalSha256)) 'Original backup bytes are restored after the tamper test.'
    Assert-TransactionTrue ((Get-TestSha256 -Path $txTamperPath) -ceq $pristineTransactionHash) 'Transaction record remains byte-identical after all tamper cases.'

    # Component-wise reparse-point adversaries. Junctions are mandatory on Windows;
    # no symbolic-link privilege/developer-mode assumption is made.
    . $guardPath
    $packageAlias=Join-Path $tempRoot 'PackageRootJunction'
    New-TestJunction -LinkPath $packageAlias -TargetPath $packageDirectory
    Assert-PathThrows { [void](Assert-BaselineDemoNoReparsePoints -Path $packageAlias) } 'Package-root junction is rejected by component-wise containment.'
    Assert-PathThrows { [void](Get-BaselineDemoContainedPath -Root $packageAlias -RelativePath 'manifest.json' -Label 'Package root adversary') } 'Package manifest reads cannot traverse a package-root junction.'
    Remove-TestJunction -LinkPath $packageAlias

    $packageReparse=Join-Path $tempRoot 'PackagePayloadReparse'
    New-Item -ItemType Directory -Path $packageReparse -Force|Out-Null
    Copy-Item -Path (Join-Path $packageDirectory '*') -Destination $packageReparse -Recurse -Force
    $outsidePayload=Join-Path $tempRoot 'OutsidePackagePayload'
    $payloadLauncher=Join-Path (Join-Path $packageReparse 'payload') 'Launcher'
    Copy-Item -LiteralPath $payloadLauncher -Destination $outsidePayload -Recurse -Force
    Remove-Item -LiteralPath $payloadLauncher -Recurse -Force
    New-TestJunction -LinkPath $payloadLauncher -TargetPath $outsidePayload
    $outsidePayloadHashes=Get-OutsideTreeHashes -Root $outsidePayload
    $workspacePayloadRedirect=Join-Path $tempRoot 'WorkspacePayloadRedirect'
    New-TestWorkspace -Root $workspacePayloadRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $workspacePayloadBefore=Get-WorkspacePayloadHashes -Workspace $workspacePayloadRedirect -Entries $entries
    Assert-PathThrows { Invoke-TestInstall -Workspace $workspacePayloadRedirect -Package $packageReparse } 'Payload ancestor junction is rejected before payload bytes are consumed.'
    Assert-OutsideTreeHashes -Root $outsidePayload -Expected $outsidePayloadHashes -Context 'Payload junction rejection leaves outside package files unchanged'
    Assert-WorkspacePayloadHashes -Workspace $workspacePayloadRedirect -Entries $entries -Expected $workspacePayloadBefore -Context 'Payload junction rejection leaves workspace targets unchanged'
    Assert-PathTrue (-not (Test-Path -LiteralPath (Join-Path $workspacePayloadRedirect 'Tools\BaselineDemo\Backups'))) 'Payload junction rejection creates no workspace backup transaction.'
    Remove-TestJunction -LinkPath $payloadLauncher

    $workspaceRootActual=Join-Path $tempRoot 'WorkspaceRootActual'
    New-TestWorkspace -Root $workspaceRootActual -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $workspaceRootAlias=Join-Path $tempRoot 'WorkspaceRootJunction'
    New-TestJunction -LinkPath $workspaceRootAlias -TargetPath $workspaceRootActual
    $workspaceRootBefore=Get-WorkspacePayloadHashes -Workspace $workspaceRootActual -Entries $entries
    Assert-PathThrows { Invoke-TestInstall -Workspace $workspaceRootAlias -Package $packageDirectory } 'Workspace-root junction is rejected before installation.'
    Assert-WorkspacePayloadHashes -Workspace $workspaceRootActual -Entries $entries -Expected $workspaceRootBefore -Context 'Workspace-root junction rejection leaves all targets unchanged'
    Remove-TestJunction -LinkPath $workspaceRootAlias

    $workspaceTargetRedirect=Join-Path $tempRoot 'WorkspaceTargetRedirect'
    New-TestWorkspace -Root $workspaceTargetRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $launcherTarget=Join-Path $workspaceTargetRedirect 'Launcher'
    $outsideWorkspaceTarget=Join-Path $tempRoot 'OutsideWorkspaceTarget'
    Move-Item -LiteralPath $launcherTarget -Destination $outsideWorkspaceTarget
    New-TestJunction -LinkPath $launcherTarget -TargetPath $outsideWorkspaceTarget
    $outsideTargetHashes=Get-OutsideTreeHashes -Root $outsideWorkspaceTarget
    Assert-PathThrows { Invoke-TestInstall -Workspace $workspaceTargetRedirect -Package $packageDirectory } 'Workspace target ancestor junction is rejected before any replacement.'
    Assert-OutsideTreeHashes -Root $outsideWorkspaceTarget -Expected $outsideTargetHashes -Context 'Workspace target junction rejection performs no outside write'
    Remove-TestJunction -LinkPath $launcherTarget
    Move-Item -LiteralPath $outsideWorkspaceTarget -Destination $launcherTarget

    $workspaceBackupRedirect=Join-Path $tempRoot 'WorkspaceBackupRedirect'
    New-TestWorkspace -Root $workspaceBackupRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $workspaceBackupBase=Join-Path $workspaceBackupRedirect 'Tools\BaselineDemo'
    New-Item -ItemType Directory -Path $workspaceBackupBase -Force|Out-Null
    $outsideBackups=Join-Path $tempRoot 'OutsideBackups'
    New-Item -ItemType Directory -Path $outsideBackups -Force|Out-Null
    $backupJunction=Join-Path $workspaceBackupBase 'Backups'
    New-TestJunction -LinkPath $backupJunction -TargetPath $outsideBackups
    $outsideBackupsBefore=Get-OutsideTreeHashes -Root $outsideBackups
    $workspaceBackupBefore=Get-WorkspacePayloadHashes -Workspace $workspaceBackupRedirect -Entries $entries
    Assert-PathThrows { Invoke-TestInstall -Workspace $workspaceBackupRedirect -Package $packageDirectory } 'Backups ancestor junction is rejected before a backup can be written.'
    Assert-OutsideTreeHashes -Root $outsideBackups -Expected $outsideBackupsBefore -Context 'Backups junction rejection performs no outside write'
    Assert-WorkspacePayloadHashes -Workspace $workspaceBackupRedirect -Entries $entries -Expected $workspaceBackupBefore -Context 'Backups junction rejection leaves targets unchanged'
    Remove-TestJunction -LinkPath $backupJunction

    $workspaceStageRedirect=Join-Path $tempRoot 'WorkspaceStageRedirect'
    New-TestWorkspace -Root $workspaceStageRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $workspaceStageBase=Join-Path $workspaceStageRedirect 'Tools\BaselineDemo'
    New-Item -ItemType Directory -Path $workspaceStageBase -Force|Out-Null
    $outsideStaging=Join-Path $tempRoot 'OutsideStaging'
    New-Item -ItemType Directory -Path $outsideStaging -Force|Out-Null
    $stagingJunction=Join-Path $workspaceStageBase 'Staging'
    New-TestJunction -LinkPath $stagingJunction -TargetPath $outsideStaging
    $outsideStagingBefore=Get-OutsideTreeHashes -Root $outsideStaging
    $workspaceStageBefore=Get-WorkspacePayloadHashes -Workspace $workspaceStageRedirect -Entries $entries
    Assert-PathThrows { Invoke-TestInstall -Workspace $workspaceStageRedirect -Package $packageDirectory } 'Staging ancestor junction is rejected before staging bytes are written.'
    Assert-OutsideTreeHashes -Root $outsideStaging -Expected $outsideStagingBefore -Context 'Staging junction rejection performs no outside write'
    Assert-WorkspacePayloadHashes -Workspace $workspaceStageRedirect -Entries $entries -Expected $workspaceStageBefore -Context 'Staging junction rejection leaves targets unchanged'
    Remove-TestJunction -LinkPath $stagingJunction

    # Rollback independently rejects backup and target ancestor junctions before
    # changing any installed payload bytes.
    $workspaceRollbackBackupRedirect=Join-Path $tempRoot 'WorkspaceRollbackBackupRedirect'
    New-TestWorkspace -Root $workspaceRollbackBackupRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $rollbackBackupId=Invoke-TestInstall -Workspace $workspaceRollbackBackupRedirect -Package $packageDirectory
    $rollbackBackupTx=Get-TestTransactionDirectory -Workspace $workspaceRollbackBackupRedirect -InstallId $rollbackBackupId
    $rollbackOriginal=Join-Path $rollbackBackupTx 'original'
    $outsideRollbackBackup=Join-Path $tempRoot 'OutsideRollbackBackup'
    Move-Item -LiteralPath $rollbackOriginal -Destination $outsideRollbackBackup
    New-TestJunction -LinkPath $rollbackOriginal -TargetPath $outsideRollbackBackup
    $outsideRollbackBackupHashes=Get-OutsideTreeHashes -Root $outsideRollbackBackup
    $rollbackBackupTargetHashes=Get-WorkspacePayloadHashes -Workspace $workspaceRollbackBackupRedirect -Entries $entries
    Assert-PathThrows { Invoke-TestRollback -Workspace $workspaceRollbackBackupRedirect -InstallId $rollbackBackupId } 'Rollback refuses a junction at the original-backup ancestor.'
    Assert-OutsideTreeHashes -Root $outsideRollbackBackup -Expected $outsideRollbackBackupHashes -Context 'Rollback backup junction rejection leaves external backups unchanged'
    Assert-WorkspacePayloadHashes -Workspace $workspaceRollbackBackupRedirect -Entries $entries -Expected $rollbackBackupTargetHashes -Context 'Rollback backup junction rejection leaves targets unchanged'
    Remove-TestJunction -LinkPath $rollbackOriginal
    Move-Item -LiteralPath $outsideRollbackBackup -Destination $rollbackOriginal
    Invoke-TestRollback -Workspace $workspaceRollbackBackupRedirect -InstallId $rollbackBackupId

    $workspaceRollbackTargetRedirect=Join-Path $tempRoot 'WorkspaceRollbackTargetRedirect'
    New-TestWorkspace -Root $workspaceRollbackTargetRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $rollbackTargetId=Invoke-TestInstall -Workspace $workspaceRollbackTargetRedirect -Package $packageDirectory
    $rollbackLauncher=Join-Path $workspaceRollbackTargetRedirect 'Launcher'
    $outsideRollbackTarget=Join-Path $tempRoot 'OutsideRollbackTarget'
    Move-Item -LiteralPath $rollbackLauncher -Destination $outsideRollbackTarget
    New-TestJunction -LinkPath $rollbackLauncher -TargetPath $outsideRollbackTarget
    $outsideRollbackTargetHashes=Get-OutsideTreeHashes -Root $outsideRollbackTarget
    Assert-PathThrows { Invoke-TestRollback -Workspace $workspaceRollbackTargetRedirect -InstallId $rollbackTargetId } 'Rollback refuses a target-ancestor junction before replacing or removing files.'
    Assert-OutsideTreeHashes -Root $outsideRollbackTarget -Expected $outsideRollbackTargetHashes -Context 'Rollback target junction rejection leaves outside files unchanged'
    Remove-TestJunction -LinkPath $rollbackLauncher
    Move-Item -LiteralPath $outsideRollbackTarget -Destination $rollbackLauncher
    Invoke-TestRollback -Workspace $workspaceRollbackTargetRedirect -InstallId $rollbackTargetId

    # Transaction-directory junctions are rejected during discovery before records
    # or targets are followed.
    $workspaceTransactionDirectoryRedirect=Join-Path $tempRoot 'WorkspaceTransactionDirectoryRedirect'
    New-TestWorkspace -Root $workspaceTransactionDirectoryRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $transactionDirectoryId=Invoke-TestInstall -Workspace $workspaceTransactionDirectoryRedirect -Package $packageDirectory
    $transactionDirectory=Get-TestTransactionDirectory -Workspace $workspaceTransactionDirectoryRedirect -InstallId $transactionDirectoryId
    $outsideTransactionDirectory=Join-Path $tempRoot 'OutsideTransactionDirectory'
    Move-Item -LiteralPath $transactionDirectory -Destination $outsideTransactionDirectory
    New-TestJunction -LinkPath $transactionDirectory -TargetPath $outsideTransactionDirectory
    $outsideTransactionHashes=Get-OutsideTreeHashes -Root $outsideTransactionDirectory
    $transactionDirectoryTargets=Get-WorkspacePayloadHashes -Workspace $workspaceTransactionDirectoryRedirect -Entries $entries
    Assert-PathThrows { Invoke-TestRollback -Workspace $workspaceTransactionDirectoryRedirect -InstallId $transactionDirectoryId } 'Transaction-directory junction is rejected before transaction.json is read.'
    Assert-OutsideTreeHashes -Root $outsideTransactionDirectory -Expected $outsideTransactionHashes -Context 'Transaction-directory junction rejection leaves external transaction bytes unchanged'
    Assert-WorkspacePayloadHashes -Workspace $workspaceTransactionDirectoryRedirect -Entries $entries -Expected $transactionDirectoryTargets -Context 'Transaction-directory junction rejection leaves targets unchanged'
    Remove-TestJunction -LinkPath $transactionDirectory
    Move-Item -LiteralPath $outsideTransactionDirectory -Destination $transactionDirectory
    Invoke-TestRollback -Workspace $workspaceTransactionDirectoryRedirect -InstallId $transactionDirectoryId

    # Rollback preflights both deterministic restore temp and replacement-backup
    # leaf paths before changing any of the seven targets.
    $workspaceRestoreTempRedirect=Join-Path $tempRoot 'WorkspaceRestoreTempRedirect'
    New-TestWorkspace -Root $workspaceRestoreTempRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $restoreTempId=Invoke-TestInstall -Workspace $workspaceRestoreTempRedirect -Package $packageDirectory
    $restoreTempTarget=Get-TestPayloadPath -Root $workspaceRestoreTempRedirect -RelativePath ([string]$entries[0].Path)
    $restoreTempPath=$restoreTempTarget+'.restore-'+$restoreTempId
    $outsideRestoreTemp=Join-Path $tempRoot 'OutsideRestoreTemp'
    New-Item -ItemType Directory -Path $outsideRestoreTemp -Force|Out-Null
    New-TestJunction -LinkPath $restoreTempPath -TargetPath $outsideRestoreTemp
    $outsideRestoreTempHashes=Get-OutsideTreeHashes -Root $outsideRestoreTemp
    $restoreTempTargets=Get-WorkspacePayloadHashes -Workspace $workspaceRestoreTempRedirect -Entries $entries
    Assert-PathThrows { Invoke-TestRollback -Workspace $workspaceRestoreTempRedirect -InstallId $restoreTempId } 'Rollback restore-temp junction is rejected during the all-target preflight.'
    Assert-OutsideTreeHashes -Root $outsideRestoreTemp -Expected $outsideRestoreTempHashes -Context 'Restore-temp junction rejection leaves outside directory unchanged'
    Assert-WorkspacePayloadHashes -Workspace $workspaceRestoreTempRedirect -Entries $entries -Expected $restoreTempTargets -Context 'Restore-temp junction rejection leaves every target unchanged'
    Remove-TestJunction -LinkPath $restoreTempPath
    Invoke-TestRollback -Workspace $workspaceRestoreTempRedirect -InstallId $restoreTempId

    $workspaceReplaceBackupRedirect=Join-Path $tempRoot 'WorkspaceReplaceBackupRedirect'
    New-TestWorkspace -Root $workspaceReplaceBackupRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $replaceBackupId=Invoke-TestInstall -Workspace $workspaceReplaceBackupRedirect -Package $packageDirectory
    $replaceBackupTarget=Get-TestPayloadPath -Root $workspaceReplaceBackupRedirect -RelativePath ([string]$entries[0].Path)
    $replaceBackupPath=$replaceBackupTarget+'.rollback-replacement-backup-'+$replaceBackupId
    $outsideReplaceBackup=Join-Path $tempRoot 'OutsideReplaceBackup'
    New-Item -ItemType Directory -Path $outsideReplaceBackup -Force|Out-Null
    New-TestJunction -LinkPath $replaceBackupPath -TargetPath $outsideReplaceBackup
    $outsideReplaceBackupHashes=Get-OutsideTreeHashes -Root $outsideReplaceBackup
    $replaceBackupTargets=Get-WorkspacePayloadHashes -Workspace $workspaceReplaceBackupRedirect -Entries $entries
    Assert-PathThrows { Invoke-TestRollback -Workspace $workspaceReplaceBackupRedirect -InstallId $replaceBackupId } 'Rollback replacement-backup junction is rejected during the all-target preflight.'
    Assert-OutsideTreeHashes -Root $outsideReplaceBackup -Expected $outsideReplaceBackupHashes -Context 'Replacement-backup junction rejection leaves outside directory unchanged'
    Assert-WorkspacePayloadHashes -Workspace $workspaceReplaceBackupRedirect -Entries $entries -Expected $replaceBackupTargets -Context 'Replacement-backup junction rejection leaves every target unchanged'
    Remove-TestJunction -LinkPath $replaceBackupPath
    Invoke-TestRollback -Workspace $workspaceReplaceBackupRedirect -InstallId $replaceBackupId

    # Directory symbolic links are tested when the runner permits their creation;
    # junction coverage above is mandatory and does not rely on that privilege.
    $symbolTarget=Join-Path $tempRoot 'SymbolicLinkTarget'
    $symbolLink=Join-Path $tempRoot 'SymbolicLinkProbe'
    New-Item -ItemType Directory -Path $symbolTarget -Force|Out-Null
    $symbolCreated=$false
    try{
        New-Item -ItemType SymbolicLink -Path $symbolLink -Target $symbolTarget -ErrorAction Stop|Out-Null
        $symbolCreated=$true
    }catch{
        Write-Host ('SYMBOLIC_LINK_TEST_SKIPPED: '+$_.Exception.Message) -ForegroundColor DarkYellow
    }
    if($symbolCreated){
        [void]$script:testJunctions.Add($symbolLink)
        Assert-PathThrows { [void](Assert-BaselineDemoNoReparsePoints -Path $symbolLink) } 'Available directory symbolic links are rejected.'
        Remove-TestJunction -LinkPath $symbolLink
    }
    $outsideSymbolicFile=Join-Path $tempRoot 'OutsideSymbolicFile.txt'
    [System.IO.File]::WriteAllText($outsideSymbolicFile,'outside-file-link-target',(New-Object System.Text.UTF8Encoding($false)))
    $symbolFile=Join-Path $tempRoot 'SymbolicFileProbe.txt'
    $symbolFileCreated=$false
    try{
        New-Item -ItemType SymbolicLink -Path $symbolFile -Target $outsideSymbolicFile -ErrorAction Stop|Out-Null
        $symbolFileCreated=$true
    }catch{
        Write-Host ('FILE_SYMBOLIC_LINK_TEST_SKIPPED: '+$_.Exception.Message) -ForegroundColor DarkYellow
    }
    if($symbolFileCreated){
        [void]$script:testJunctions.Add($symbolFile)
        Assert-PathThrows { [void](Assert-BaselineDemoNoReparsePoints -Path $symbolFile) } 'Available file symbolic links are rejected.'
        Remove-TestJunction -LinkPath $symbolFile
    }

    # When Windows permits file symbolic links, protect transaction.json itself as well.
    $workspaceTransactionFileLink=Join-Path $tempRoot 'WorkspaceTransactionFileLink'
    New-TestWorkspace -Root $workspaceTransactionFileLink -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $transactionFileLinkId=Invoke-TestInstall -Workspace $workspaceTransactionFileLink -Package $packageDirectory
    $transactionFileLinkDirectory=Get-TestTransactionDirectory -Workspace $workspaceTransactionFileLink -InstallId $transactionFileLinkId
    $transactionFileLinkPath=Join-Path $transactionFileLinkDirectory 'transaction.json'
    $outsideTransactionFile=Join-Path $tempRoot 'OutsideTransactionRecord.json'
    Move-Item -LiteralPath $transactionFileLinkPath -Destination $outsideTransactionFile
    $transactionFileLinkCreated=$false
    try{
        New-Item -ItemType SymbolicLink -Path $transactionFileLinkPath -Target $outsideTransactionFile -ErrorAction Stop|Out-Null
        $transactionFileLinkCreated=$true
    }catch{
        Write-Host ('TRANSACTION_FILE_SYMLINK_TEST_SKIPPED: '+$_.Exception.Message) -ForegroundColor DarkYellow
        Move-Item -LiteralPath $outsideTransactionFile -Destination $transactionFileLinkPath
    }
    if($transactionFileLinkCreated){
        [void]$script:testJunctions.Add($transactionFileLinkPath)
        $outsideTransactionFileHash=Get-TestSha256 -Path $outsideTransactionFile
        $transactionFileTargets=Get-WorkspacePayloadHashes -Workspace $workspaceTransactionFileLink -Entries $entries
        Assert-PathThrows { Invoke-TestRollback -Workspace $workspaceTransactionFileLink -InstallId $transactionFileLinkId } 'Transaction.json file symlink is rejected before transaction contents are read.'
        Assert-PathTrue ((Get-TestSha256 -Path $outsideTransactionFile) -ceq $outsideTransactionFileHash) 'Transaction.json symlink rejection leaves the external record unchanged.'
        Assert-WorkspacePayloadHashes -Workspace $workspaceTransactionFileLink -Entries $entries -Expected $transactionFileTargets -Context 'Transaction.json symlink rejection leaves targets unchanged'
        Remove-TestJunction -LinkPath $transactionFileLinkPath
        Move-Item -LiteralPath $outsideTransactionFile -Destination $transactionFileLinkPath
        Invoke-TestRollback -Workspace $workspaceTransactionFileLink -InstallId $transactionFileLinkId
    }

    # Hard-kill two independent Prepared transactions. Default recovery must stop
    # on ambiguity; explicit recovery of either transaction must be safe and repeatable.
    $workspaceCrashPrepared=Join-Path $tempRoot 'WorkspaceCrashPrepared'
    New-TestWorkspace -Root $workspaceCrashPrepared -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $preparedBefore=Get-WorkspacePayloadHashes -Workspace $workspaceCrashPrepared -Entries $entries
    $markerPreparedOne=Join-Path $tempRoot 'FailpointPreparedOne.marker'
    Start-TestInstallerFailpoint -Workspace $workspaceCrashPrepared -Package $packageDirectory -Failpoint 'AfterPrepared' -MarkerPath $markerPreparedOne
    $backupRootPrepared=Join-Path $workspaceCrashPrepared 'Tools\BaselineDemo\Backups'
    $preparedIdOne=[string](Get-ChildItem -LiteralPath $backupRootPrepared -Directory|Select-Object -First 1 -ExpandProperty Name)
    $preparedTxOne=Get-TestTransactionDirectory -Workspace $workspaceCrashPrepared -InstallId $preparedIdOne
    Assert-CrashTrue ([string]((Get-Content -LiteralPath (Join-Path $preparedTxOne 'transaction.json') -Raw|ConvertFrom-Json).Status) -ceq 'Prepared') 'Hard interruption after Prepared leaves durable Prepared state.'
    $markerPreparedTwo=Join-Path $tempRoot 'FailpointPreparedTwo.marker'
    Start-TestInstallerFailpoint -Workspace $workspaceCrashPrepared -Package $packageDirectory -Failpoint 'AfterPrepared' -MarkerPath $markerPreparedTwo
    $preparedIds=@(Get-ChildItem -LiteralPath $backupRootPrepared -Directory|Select-Object -ExpandProperty Name)
    Assert-CrashTrue ($preparedIds.Count -eq 2) 'Two independent unresolved transactions are recorded.'
    Assert-TransactionThrows { Invoke-TestRollbackDefault -Workspace $workspaceCrashPrepared } 'Default recovery refuses multiple unresolved transactions instead of guessing.'
    Assert-WorkspacePayloadHashes -Workspace $workspaceCrashPrepared -Entries $entries -Expected $preparedBefore -Context 'Ambiguous default recovery changes no target files'
    $preparedIdTwo=@($preparedIds|Where-Object{$_ -cne $preparedIdOne})[0]
    Invoke-TestRollback -Workspace $workspaceCrashPrepared -InstallId $preparedIdTwo
    Invoke-TestRollback -Workspace $workspaceCrashPrepared -InstallId $preparedIdOne
    Invoke-TestRollback -Workspace $workspaceCrashPrepared -InstallId $preparedIdTwo
    Assert-WorkspacePayloadHashes -Workspace $workspaceCrashPrepared -Entries $entries -Expected $preparedBefore -Context 'Explicit Prepared recovery restores every original byte'
    foreach($id in @($preparedIdOne,$preparedIdTwo)){
        $tx=Get-Content -LiteralPath (Join-Path (Get-TestTransactionDirectory -Workspace $workspaceCrashPrepared -InstallId $id) 'transaction.json') -Raw|ConvertFrom-Json
        Assert-CrashTrue ([string]$tx.Status -ceq 'RolledBack') ('Prepared recovery reaches terminal state '+$id)
        foreach($record in @($tx.Files|Where-Object{$_.ExistedBefore})){
            $backup=Get-TestPayloadPath -Root (Join-Path (Get-TestTransactionDirectory -Workspace $workspaceCrashPrepared -InstallId $id) 'original') -RelativePath ([string]$record.BackupRelativePath)
            Assert-CrashTrue ((Get-TestSha256 -Path $backup) -ceq [string]$record.OriginalSha256) ('Prepared recovery retains verified backup '+$record.RelativePath)
        }
    }

    # Kill after the first filesystem replacement but before its progress commit.
    # Default recovery must infer that post-replacement state from exact bytes/hash.
    $workspaceCrashReplacing=Join-Path $tempRoot 'WorkspaceCrashReplacing'
    New-TestWorkspace -Root $workspaceCrashReplacing -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $replacingBefore=Get-WorkspacePayloadHashes -Workspace $workspaceCrashReplacing -Entries $entries
    $markerReplacing=Join-Path $tempRoot 'FailpointReplacing.marker'
    Start-TestInstallerFailpoint -Workspace $workspaceCrashReplacing -Package $packageDirectory -Failpoint 'AfterFirstReplacementBeforeProgress' -MarkerPath $markerReplacing
    $replacingBackupRoot=Join-Path $workspaceCrashReplacing 'Tools\BaselineDemo\Backups'
    $replacingId=[string](Get-ChildItem -LiteralPath $replacingBackupRoot -Directory|Select-Object -First 1 -ExpandProperty Name)
    $replacingTxDirectory=Get-TestTransactionDirectory -Workspace $workspaceCrashReplacing -InstallId $replacingId
    $replacingTxPath=Join-Path $replacingTxDirectory 'transaction.json'
    $replacingTx=Get-Content -LiteralPath $replacingTxPath -Raw|ConvertFrom-Json
    Assert-CrashTrue ([string]$replacingTx.Status -ceq 'Installing') 'Replacement-loop interruption leaves durable Installing status.'
    Assert-CrashTrue ([string]$replacingTx.Files[0].InstallProgress -ceq 'Pending') 'Failpoint occurs before first per-file progress commit.'
    $firstTarget=Get-TestPayloadPath -Root $workspaceCrashReplacing -RelativePath ([string]$entries[0].Path)
    Assert-CrashTrue ((Get-TestSha256 -Path $firstTarget) -ceq ([string]$entries[0].Sha256).ToLowerInvariant()) 'At least one target replacement completed before hard termination.'
    Invoke-TestRollbackDefault -Workspace $workspaceCrashReplacing
    Assert-WorkspacePayloadHashes -Workspace $workspaceCrashReplacing -Entries $entries -Expected $replacingBefore -Context 'Default interrupted-install recovery restores all targets'
    $recoveredTx=Get-Content -LiteralPath $replacingTxPath -Raw|ConvertFrom-Json
    Assert-CrashTrue ([string]$recoveredTx.Status -ceq 'RolledBack') 'Interrupted replacement recovery reaches RolledBack.'
    foreach($record in @($recoveredTx.Files|Where-Object{$_.ExistedBefore})){
        $backup=Get-TestPayloadPath -Root (Join-Path $replacingTxDirectory 'original') -RelativePath ([string]$record.BackupRelativePath)
        Assert-CrashTrue ((Get-TestSha256 -Path $backup) -ceq [string]$record.OriginalSha256) ('Interrupted recovery retains backup '+$record.RelativePath)
    }
    Invoke-TestRollbackDefault -Workspace $workspaceCrashReplacing
    Assert-WorkspacePayloadHashes -Workspace $workspaceCrashReplacing -Entries $entries -Expected $replacingBefore -Context 'Repeated default recovery is a safe no-op'

    Write-Host 'BASELINE DEMO PACKAGE TESTS PASS' -ForegroundColor Green
    Write-Host ('BASELINE_DEMO_PACKAGE_ASSERTION_COUNT: ' + $script:assertions)
    Write-Host ('BASELINE_DEMO_PATH_ASSERTION_COUNT: ' + $script:pathAssertions)
    Write-Host ('BASELINE_DEMO_TRANSACTION_ASSERTION_COUNT: ' + $script:transactionAssertions)
    Write-Host ('BASELINE_DEMO_CRASH_ASSERTION_COUNT: ' + $script:crashAssertions)
}
catch {
    $failed = $true
    Write-Host ('BASELINE DEMO PACKAGE TEST FAILURE: ' + $_.Exception.Message) -ForegroundColor Red
    Write-Host $_.ScriptStackTrace -ForegroundColor DarkGray
}
finally {
    for($i=$script:testJunctions.Count-1;$i -ge 0;$i--){
        try{Remove-TestJunction -LinkPath ([string]$script:testJunctions[$i])}catch{Write-Warning ('Test junction cleanup failed: '+$_.Exception.Message)}
    }
    if (Test-Path -LiteralPath $tempRoot -PathType Container) {
        Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}

if ($failed) { exit 1 }
exit 0
){throw ('Production powershell.exe -File installer returned no valid InstallId. Output: '+($output|Out-String))}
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
    [void]$script:testJunctions.Add($LinkPath)
}
function Remove-TestJunction {
    param([string]$LinkPath)
    if([System.IO.File]::Exists($LinkPath)){
        $attributes=[System.IO.File]::GetAttributes($LinkPath)
        if(($attributes -band [System.IO.FileAttributes]::ReparsePoint) -eq 0){throw ('Refusing to remove a non-symbolic file path as a test link: '+$LinkPath)}
        [System.IO.File]::Delete($LinkPath)
    }elseif([System.IO.Directory]::Exists($LinkPath)){
        $attributes=[System.IO.File]::GetAttributes($LinkPath)
        if(($attributes -band [System.IO.FileAttributes]::ReparsePoint) -eq 0){throw ('Refusing to remove a non-junction path as a test link: '+$LinkPath)}
        [System.IO.Directory]::Delete($LinkPath,$false)
    }
    for($i=$script:testJunctions.Count-1;$i -ge 0;$i--){if([string]$script:testJunctions[$i] -ieq $LinkPath){$script:testJunctions.RemoveAt($i)}}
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
    $stdoutPath=$MarkerPath+'.stdout.log'
    $stderrPath=$MarkerPath+'.stderr.log'
    function ConvertTo-TestPowerShellLiteral {
        param([string]$Value)
        return ("'" + $Value.Replace("'","''") + "'")
    }
    $wrapperPath=$MarkerPath+'.child.ps1'
    $wrapperBody='$env:LOCALAI_BASELINE_DEMO_TEST_MODE=''ENABLED''; $ErrorActionPreference=''Stop''; try { Write-Output (''FAILPOINT_CHILD_ARGS workspace=''+ '+(ConvertTo-TestPowerShellLiteral -Value $Workspace)+
        '+ '' marker=''+ '+(ConvertTo-TestPowerShellLiteral -Value $MarkerPath)+
        '+ '' failpoint=''+ '+(ConvertTo-TestPowerShellLiteral -Value $Failpoint)+
        '); & '+(ConvertTo-TestPowerShellLiteral -Value $installerPath)+
        ' -WorkspaceRoot '+(ConvertTo-TestPowerShellLiteral -Value $Workspace)+
        ' -TestMode -TestFailpoint '+(ConvertTo-TestPowerShellLiteral -Value $Failpoint)+
        ' -TestFailpointMarkerPath '+(ConvertTo-TestPowerShellLiteral -Value $MarkerPath)+
        ' } catch { [Console]::Error.WriteLine(''FAILPOINT_CHILD_EXCEPTION: ''+$_.Exception.ToString()); [Console]::Error.WriteLine(''FAILPOINT_CHILD_STACK: ''+$_.ScriptStackTrace); exit 97 }'
    [System.IO.File]::WriteAllText($wrapperPath,$wrapperBody,(New-Object System.Text.UTF8Encoding($false)))
    $arguments=@('-NoLogo','-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-File','"'+$wrapperPath+'"')
    $prior=$env:LOCALAI_BASELINE_DEMO_TEST_MODE
    $env:LOCALAI_BASELINE_DEMO_TEST_MODE='ENABLED'
    $process=$null
    try{
        $process=Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -ArgumentList $arguments -WorkingDirectory $Package -PassThru -WindowStyle Hidden -RedirectStandardOutput $stdoutPath -RedirectStandardError $stderrPath
        $seen=$false
        for($i=0;$i -lt 300;$i++){
            if([System.IO.File]::Exists($MarkerPath)){$seen=$true;break}
            if($process.HasExited){
                $out='';$err=''
                if(Test-Path -LiteralPath $stdoutPath){$out=Get-Content -LiteralPath $stdoutPath -Raw}
                if(Test-Path -LiteralPath $stderrPath){$err=Get-Content -LiteralPath $stderrPath -Raw}
                throw ('Installer child exited before failpoint '+$Failpoint+' with code '+$process.ExitCode+'. stdout='+$out+' stderr='+$err)
            }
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


    # Transaction metadata is untrusted input. Every malformed identity/path/list field
    # must be rejected before a target or transaction backup is changed.
    $workspaceTxTamper = Join-Path $tempRoot 'WorkspaceTransactionTamper'
    New-TestWorkspace -Root $workspaceTxTamper -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $txTamperId = Invoke-TestInstall -Workspace $workspaceTxTamper -Package $packageDirectory
    $txTamperDirectory = Get-TestTransactionDirectory -Workspace $workspaceTxTamper -InstallId $txTamperId
    $txTamperPath = Join-Path $txTamperDirectory 'transaction.json'
    $pristineTransactionText = [System.IO.File]::ReadAllText($txTamperPath,[Text.Encoding]::UTF8)
    $pristineTransactionHash = Get-TestSha256 -Path $txTamperPath
    $txTargetHashes = Get-WorkspacePayloadHashes -Workspace $workspaceTxTamper -Entries $entries
    $transactionCases = @(
        [pscustomobject]@{Name='InstallId';Mutator={param($t)$t.InstallId='11111111111111111111111111111111'}},
        [pscustomobject]@{Name='PackageId';Mutator={param($t)$t.PackageId='FOREIGN_PACKAGE'}},
        [pscustomobject]@{Name='PackageVersion';Mutator={param($t)$t.PackageVersion='9.9.9'}},
        [pscustomobject]@{Name='WorkspaceRoot';Mutator={param($t)$t.WorkspaceRoot=([string]$t.WorkspaceRoot+'\redirected')}},
        [pscustomobject]@{Name='SchemaVersion';Mutator={param($t)$t.SchemaVersion=99}},
        [pscustomobject]@{Name='Status';Mutator={param($t)$t.Status='UnknownRecoveryState'}},
        [pscustomobject]@{Name='SourceCommit';Mutator={param($t)$t.SourceCommit='NOT_A_COMMIT_SHA'}},
        [pscustomobject]@{Name='TransactionIdentityDigest';Mutator={param($t)$t.TransactionIdentitySha256=('0'*64)}},
        [pscustomobject]@{Name='TargetPath';Mutator={param($t)$t.Files[0].RelativePath='../../outside.txt'}},
        [pscustomobject]@{Name='BackupPath';Mutator={param($t)$t.Files[0].BackupRelativePath='../../foreign/backup.bin'}},
        [pscustomobject]@{Name='DuplicateFile';Mutator={param($t)$t.Files[1].RelativePath=$t.Files[0].RelativePath}},
        [pscustomobject]@{Name='MissingFile';Mutator={param($t)$t.Files=@($t.Files|Select-Object -Skip 1)}},
        [pscustomobject]@{Name='ExtraFile';Mutator={param($t)$t.Files=@($t.Files)+@($t.Files[0])}},
        [pscustomobject]@{Name='MalformedInstalledHash';Mutator={param($t)$t.Files[0].InstalledSha256='NOT_A_SHA256'}},
        [pscustomobject]@{Name='MalformedOriginalHash';Mutator={param($t)$t.Files[0].OriginalSha256='BAD'}}
    )
    foreach($case in $transactionCases){
        $badTransaction=ConvertFrom-Json -InputObject $pristineTransactionText
        & $case.Mutator $badTransaction
        $badText=ConvertTo-Json -InputObject $badTransaction -Depth 40
        [System.IO.File]::WriteAllText($txTamperPath,$badText,(New-Object System.Text.UTF8Encoding($false)))
        Assert-TransactionThrows { Invoke-TestRollback -Workspace $workspaceTxTamper -InstallId $txTamperId } ('Tampered transaction '+$case.Name+' is rejected.')
        Assert-WorkspacePayloadHashes -Workspace $workspaceTxTamper -Entries $entries -Expected $txTargetHashes -Context ('Transaction '+$case.Name+' rejection leaves every target unchanged')
        [System.IO.File]::WriteAllText($txTamperPath,$pristineTransactionText,(New-Object System.Text.UTF8Encoding($false)))
        Assert-TransactionTrue ((Get-TestSha256 -Path $txTamperPath) -ceq $pristineTransactionHash) ('Transaction '+$case.Name+' test restores exact metadata bytes.')
    }
    $txOriginalBackupPath=Get-TestPayloadPath -Root (Join-Path $txTamperDirectory 'original') -RelativePath ([string]$entries[0].Path)
    $txOriginalBackupBytes=[System.IO.File]::ReadAllBytes($txOriginalBackupPath)
    [System.IO.File]::AppendAllText($txOriginalBackupPath,([Environment]::NewLine+'TAMPERED_BACKUP_BYTES'),(New-Object System.Text.UTF8Encoding($false)))
    Assert-TransactionThrows { Invoke-TestRollback -Workspace $workspaceTxTamper -InstallId $txTamperId } 'Changed backup bytes are rejected before target mutation.'
    Assert-WorkspacePayloadHashes -Workspace $workspaceTxTamper -Entries $entries -Expected $txTargetHashes -Context 'Changed backup rejection leaves all targets unchanged'
    [System.IO.File]::WriteAllBytes($txOriginalBackupPath,$txOriginalBackupBytes)
    Assert-TransactionTrue ((Get-TestSha256 -Path $txOriginalBackupPath) -ceq [string]$((ConvertFrom-Json -InputObject $pristineTransactionText).Files[0].OriginalSha256)) 'Original backup bytes are restored after the tamper test.'
    Assert-TransactionTrue ((Get-TestSha256 -Path $txTamperPath) -ceq $pristineTransactionHash) 'Transaction record remains byte-identical after all tamper cases.'

    # Component-wise reparse-point adversaries. Junctions are mandatory on Windows;
    # no symbolic-link privilege/developer-mode assumption is made.
    . $guardPath
    $packageAlias=Join-Path $tempRoot 'PackageRootJunction'
    New-TestJunction -LinkPath $packageAlias -TargetPath $packageDirectory
    Assert-PathThrows { [void](Assert-BaselineDemoNoReparsePoints -Path $packageAlias) } 'Package-root junction is rejected by component-wise containment.'
    Assert-PathThrows { [void](Get-BaselineDemoContainedPath -Root $packageAlias -RelativePath 'manifest.json' -Label 'Package root adversary') } 'Package manifest reads cannot traverse a package-root junction.'
    Remove-TestJunction -LinkPath $packageAlias

    $packageReparse=Join-Path $tempRoot 'PackagePayloadReparse'
    New-Item -ItemType Directory -Path $packageReparse -Force|Out-Null
    Copy-Item -Path (Join-Path $packageDirectory '*') -Destination $packageReparse -Recurse -Force
    $outsidePayload=Join-Path $tempRoot 'OutsidePackagePayload'
    $payloadLauncher=Join-Path (Join-Path $packageReparse 'payload') 'Launcher'
    Copy-Item -LiteralPath $payloadLauncher -Destination $outsidePayload -Recurse -Force
    Remove-Item -LiteralPath $payloadLauncher -Recurse -Force
    New-TestJunction -LinkPath $payloadLauncher -TargetPath $outsidePayload
    $outsidePayloadHashes=Get-OutsideTreeHashes -Root $outsidePayload
    $workspacePayloadRedirect=Join-Path $tempRoot 'WorkspacePayloadRedirect'
    New-TestWorkspace -Root $workspacePayloadRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $workspacePayloadBefore=Get-WorkspacePayloadHashes -Workspace $workspacePayloadRedirect -Entries $entries
    Assert-PathThrows { Invoke-TestInstall -Workspace $workspacePayloadRedirect -Package $packageReparse } 'Payload ancestor junction is rejected before payload bytes are consumed.'
    Assert-OutsideTreeHashes -Root $outsidePayload -Expected $outsidePayloadHashes -Context 'Payload junction rejection leaves outside package files unchanged'
    Assert-WorkspacePayloadHashes -Workspace $workspacePayloadRedirect -Entries $entries -Expected $workspacePayloadBefore -Context 'Payload junction rejection leaves workspace targets unchanged'
    Assert-PathTrue (-not (Test-Path -LiteralPath (Join-Path $workspacePayloadRedirect 'Tools\BaselineDemo\Backups'))) 'Payload junction rejection creates no workspace backup transaction.'
    Remove-TestJunction -LinkPath $payloadLauncher

    $workspaceRootActual=Join-Path $tempRoot 'WorkspaceRootActual'
    New-TestWorkspace -Root $workspaceRootActual -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $workspaceRootAlias=Join-Path $tempRoot 'WorkspaceRootJunction'
    New-TestJunction -LinkPath $workspaceRootAlias -TargetPath $workspaceRootActual
    $workspaceRootBefore=Get-WorkspacePayloadHashes -Workspace $workspaceRootActual -Entries $entries
    Assert-PathThrows { Invoke-TestInstall -Workspace $workspaceRootAlias -Package $packageDirectory } 'Workspace-root junction is rejected before installation.'
    Assert-WorkspacePayloadHashes -Workspace $workspaceRootActual -Entries $entries -Expected $workspaceRootBefore -Context 'Workspace-root junction rejection leaves all targets unchanged'
    Remove-TestJunction -LinkPath $workspaceRootAlias

    $workspaceTargetRedirect=Join-Path $tempRoot 'WorkspaceTargetRedirect'
    New-TestWorkspace -Root $workspaceTargetRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $launcherTarget=Join-Path $workspaceTargetRedirect 'Launcher'
    $outsideWorkspaceTarget=Join-Path $tempRoot 'OutsideWorkspaceTarget'
    Move-Item -LiteralPath $launcherTarget -Destination $outsideWorkspaceTarget
    New-TestJunction -LinkPath $launcherTarget -TargetPath $outsideWorkspaceTarget
    $outsideTargetHashes=Get-OutsideTreeHashes -Root $outsideWorkspaceTarget
    Assert-PathThrows { Invoke-TestInstall -Workspace $workspaceTargetRedirect -Package $packageDirectory } 'Workspace target ancestor junction is rejected before any replacement.'
    Assert-OutsideTreeHashes -Root $outsideWorkspaceTarget -Expected $outsideTargetHashes -Context 'Workspace target junction rejection performs no outside write'
    Remove-TestJunction -LinkPath $launcherTarget
    Move-Item -LiteralPath $outsideWorkspaceTarget -Destination $launcherTarget

    $workspaceBackupRedirect=Join-Path $tempRoot 'WorkspaceBackupRedirect'
    New-TestWorkspace -Root $workspaceBackupRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $workspaceBackupBase=Join-Path $workspaceBackupRedirect 'Tools\BaselineDemo'
    New-Item -ItemType Directory -Path $workspaceBackupBase -Force|Out-Null
    $outsideBackups=Join-Path $tempRoot 'OutsideBackups'
    New-Item -ItemType Directory -Path $outsideBackups -Force|Out-Null
    $backupJunction=Join-Path $workspaceBackupBase 'Backups'
    New-TestJunction -LinkPath $backupJunction -TargetPath $outsideBackups
    $outsideBackupsBefore=Get-OutsideTreeHashes -Root $outsideBackups
    $workspaceBackupBefore=Get-WorkspacePayloadHashes -Workspace $workspaceBackupRedirect -Entries $entries
    Assert-PathThrows { Invoke-TestInstall -Workspace $workspaceBackupRedirect -Package $packageDirectory } 'Backups ancestor junction is rejected before a backup can be written.'
    Assert-OutsideTreeHashes -Root $outsideBackups -Expected $outsideBackupsBefore -Context 'Backups junction rejection performs no outside write'
    Assert-WorkspacePayloadHashes -Workspace $workspaceBackupRedirect -Entries $entries -Expected $workspaceBackupBefore -Context 'Backups junction rejection leaves targets unchanged'
    Remove-TestJunction -LinkPath $backupJunction

    $workspaceStageRedirect=Join-Path $tempRoot 'WorkspaceStageRedirect'
    New-TestWorkspace -Root $workspaceStageRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $workspaceStageBase=Join-Path $workspaceStageRedirect 'Tools\BaselineDemo'
    New-Item -ItemType Directory -Path $workspaceStageBase -Force|Out-Null
    $outsideStaging=Join-Path $tempRoot 'OutsideStaging'
    New-Item -ItemType Directory -Path $outsideStaging -Force|Out-Null
    $stagingJunction=Join-Path $workspaceStageBase 'Staging'
    New-TestJunction -LinkPath $stagingJunction -TargetPath $outsideStaging
    $outsideStagingBefore=Get-OutsideTreeHashes -Root $outsideStaging
    $workspaceStageBefore=Get-WorkspacePayloadHashes -Workspace $workspaceStageRedirect -Entries $entries
    Assert-PathThrows { Invoke-TestInstall -Workspace $workspaceStageRedirect -Package $packageDirectory } 'Staging ancestor junction is rejected before staging bytes are written.'
    Assert-OutsideTreeHashes -Root $outsideStaging -Expected $outsideStagingBefore -Context 'Staging junction rejection performs no outside write'
    Assert-WorkspacePayloadHashes -Workspace $workspaceStageRedirect -Entries $entries -Expected $workspaceStageBefore -Context 'Staging junction rejection leaves targets unchanged'
    Remove-TestJunction -LinkPath $stagingJunction

    # Rollback independently rejects backup and target ancestor junctions before
    # changing any installed payload bytes.
    $workspaceRollbackBackupRedirect=Join-Path $tempRoot 'WorkspaceRollbackBackupRedirect'
    New-TestWorkspace -Root $workspaceRollbackBackupRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $rollbackBackupId=Invoke-TestInstall -Workspace $workspaceRollbackBackupRedirect -Package $packageDirectory
    $rollbackBackupTx=Get-TestTransactionDirectory -Workspace $workspaceRollbackBackupRedirect -InstallId $rollbackBackupId
    $rollbackOriginal=Join-Path $rollbackBackupTx 'original'
    $outsideRollbackBackup=Join-Path $tempRoot 'OutsideRollbackBackup'
    Move-Item -LiteralPath $rollbackOriginal -Destination $outsideRollbackBackup
    New-TestJunction -LinkPath $rollbackOriginal -TargetPath $outsideRollbackBackup
    $outsideRollbackBackupHashes=Get-OutsideTreeHashes -Root $outsideRollbackBackup
    $rollbackBackupTargetHashes=Get-WorkspacePayloadHashes -Workspace $workspaceRollbackBackupRedirect -Entries $entries
    Assert-PathThrows { Invoke-TestRollback -Workspace $workspaceRollbackBackupRedirect -InstallId $rollbackBackupId } 'Rollback refuses a junction at the original-backup ancestor.'
    Assert-OutsideTreeHashes -Root $outsideRollbackBackup -Expected $outsideRollbackBackupHashes -Context 'Rollback backup junction rejection leaves external backups unchanged'
    Assert-WorkspacePayloadHashes -Workspace $workspaceRollbackBackupRedirect -Entries $entries -Expected $rollbackBackupTargetHashes -Context 'Rollback backup junction rejection leaves targets unchanged'
    Remove-TestJunction -LinkPath $rollbackOriginal
    Move-Item -LiteralPath $outsideRollbackBackup -Destination $rollbackOriginal
    Invoke-TestRollback -Workspace $workspaceRollbackBackupRedirect -InstallId $rollbackBackupId

    $workspaceRollbackTargetRedirect=Join-Path $tempRoot 'WorkspaceRollbackTargetRedirect'
    New-TestWorkspace -Root $workspaceRollbackTargetRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $rollbackTargetId=Invoke-TestInstall -Workspace $workspaceRollbackTargetRedirect -Package $packageDirectory
    $rollbackLauncher=Join-Path $workspaceRollbackTargetRedirect 'Launcher'
    $outsideRollbackTarget=Join-Path $tempRoot 'OutsideRollbackTarget'
    Move-Item -LiteralPath $rollbackLauncher -Destination $outsideRollbackTarget
    New-TestJunction -LinkPath $rollbackLauncher -TargetPath $outsideRollbackTarget
    $outsideRollbackTargetHashes=Get-OutsideTreeHashes -Root $outsideRollbackTarget
    Assert-PathThrows { Invoke-TestRollback -Workspace $workspaceRollbackTargetRedirect -InstallId $rollbackTargetId } 'Rollback refuses a target-ancestor junction before replacing or removing files.'
    Assert-OutsideTreeHashes -Root $outsideRollbackTarget -Expected $outsideRollbackTargetHashes -Context 'Rollback target junction rejection leaves outside files unchanged'
    Remove-TestJunction -LinkPath $rollbackLauncher
    Move-Item -LiteralPath $outsideRollbackTarget -Destination $rollbackLauncher
    Invoke-TestRollback -Workspace $workspaceRollbackTargetRedirect -InstallId $rollbackTargetId

    # Transaction-directory junctions are rejected during discovery before records
    # or targets are followed.
    $workspaceTransactionDirectoryRedirect=Join-Path $tempRoot 'WorkspaceTransactionDirectoryRedirect'
    New-TestWorkspace -Root $workspaceTransactionDirectoryRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $transactionDirectoryId=Invoke-TestInstall -Workspace $workspaceTransactionDirectoryRedirect -Package $packageDirectory
    $transactionDirectory=Get-TestTransactionDirectory -Workspace $workspaceTransactionDirectoryRedirect -InstallId $transactionDirectoryId
    $outsideTransactionDirectory=Join-Path $tempRoot 'OutsideTransactionDirectory'
    Move-Item -LiteralPath $transactionDirectory -Destination $outsideTransactionDirectory
    New-TestJunction -LinkPath $transactionDirectory -TargetPath $outsideTransactionDirectory
    $outsideTransactionHashes=Get-OutsideTreeHashes -Root $outsideTransactionDirectory
    $transactionDirectoryTargets=Get-WorkspacePayloadHashes -Workspace $workspaceTransactionDirectoryRedirect -Entries $entries
    Assert-PathThrows { Invoke-TestRollback -Workspace $workspaceTransactionDirectoryRedirect -InstallId $transactionDirectoryId } 'Transaction-directory junction is rejected before transaction.json is read.'
    Assert-OutsideTreeHashes -Root $outsideTransactionDirectory -Expected $outsideTransactionHashes -Context 'Transaction-directory junction rejection leaves external transaction bytes unchanged'
    Assert-WorkspacePayloadHashes -Workspace $workspaceTransactionDirectoryRedirect -Entries $entries -Expected $transactionDirectoryTargets -Context 'Transaction-directory junction rejection leaves targets unchanged'
    Remove-TestJunction -LinkPath $transactionDirectory
    Move-Item -LiteralPath $outsideTransactionDirectory -Destination $transactionDirectory
    Invoke-TestRollback -Workspace $workspaceTransactionDirectoryRedirect -InstallId $transactionDirectoryId

    # Rollback preflights both deterministic restore temp and replacement-backup
    # leaf paths before changing any of the seven targets.
    $workspaceRestoreTempRedirect=Join-Path $tempRoot 'WorkspaceRestoreTempRedirect'
    New-TestWorkspace -Root $workspaceRestoreTempRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $restoreTempId=Invoke-TestInstall -Workspace $workspaceRestoreTempRedirect -Package $packageDirectory
    $restoreTempTarget=Get-TestPayloadPath -Root $workspaceRestoreTempRedirect -RelativePath ([string]$entries[0].Path)
    $restoreTempPath=$restoreTempTarget+'.restore-'+$restoreTempId
    $outsideRestoreTemp=Join-Path $tempRoot 'OutsideRestoreTemp'
    New-Item -ItemType Directory -Path $outsideRestoreTemp -Force|Out-Null
    New-TestJunction -LinkPath $restoreTempPath -TargetPath $outsideRestoreTemp
    $outsideRestoreTempHashes=Get-OutsideTreeHashes -Root $outsideRestoreTemp
    $restoreTempTargets=Get-WorkspacePayloadHashes -Workspace $workspaceRestoreTempRedirect -Entries $entries
    Assert-PathThrows { Invoke-TestRollback -Workspace $workspaceRestoreTempRedirect -InstallId $restoreTempId } 'Rollback restore-temp junction is rejected during the all-target preflight.'
    Assert-OutsideTreeHashes -Root $outsideRestoreTemp -Expected $outsideRestoreTempHashes -Context 'Restore-temp junction rejection leaves outside directory unchanged'
    Assert-WorkspacePayloadHashes -Workspace $workspaceRestoreTempRedirect -Entries $entries -Expected $restoreTempTargets -Context 'Restore-temp junction rejection leaves every target unchanged'
    Remove-TestJunction -LinkPath $restoreTempPath
    Invoke-TestRollback -Workspace $workspaceRestoreTempRedirect -InstallId $restoreTempId

    $workspaceReplaceBackupRedirect=Join-Path $tempRoot 'WorkspaceReplaceBackupRedirect'
    New-TestWorkspace -Root $workspaceReplaceBackupRedirect -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $replaceBackupId=Invoke-TestInstall -Workspace $workspaceReplaceBackupRedirect -Package $packageDirectory
    $replaceBackupTarget=Get-TestPayloadPath -Root $workspaceReplaceBackupRedirect -RelativePath ([string]$entries[0].Path)
    $replaceBackupPath=$replaceBackupTarget+'.rollback-replacement-backup-'+$replaceBackupId
    $outsideReplaceBackup=Join-Path $tempRoot 'OutsideReplaceBackup'
    New-Item -ItemType Directory -Path $outsideReplaceBackup -Force|Out-Null
    New-TestJunction -LinkPath $replaceBackupPath -TargetPath $outsideReplaceBackup
    $outsideReplaceBackupHashes=Get-OutsideTreeHashes -Root $outsideReplaceBackup
    $replaceBackupTargets=Get-WorkspacePayloadHashes -Workspace $workspaceReplaceBackupRedirect -Entries $entries
    Assert-PathThrows { Invoke-TestRollback -Workspace $workspaceReplaceBackupRedirect -InstallId $replaceBackupId } 'Rollback replacement-backup junction is rejected during the all-target preflight.'
    Assert-OutsideTreeHashes -Root $outsideReplaceBackup -Expected $outsideReplaceBackupHashes -Context 'Replacement-backup junction rejection leaves outside directory unchanged'
    Assert-WorkspacePayloadHashes -Workspace $workspaceReplaceBackupRedirect -Entries $entries -Expected $replaceBackupTargets -Context 'Replacement-backup junction rejection leaves every target unchanged'
    Remove-TestJunction -LinkPath $replaceBackupPath
    Invoke-TestRollback -Workspace $workspaceReplaceBackupRedirect -InstallId $replaceBackupId

    # Directory symbolic links are tested when the runner permits their creation;
    # junction coverage above is mandatory and does not rely on that privilege.
    $symbolTarget=Join-Path $tempRoot 'SymbolicLinkTarget'
    $symbolLink=Join-Path $tempRoot 'SymbolicLinkProbe'
    New-Item -ItemType Directory -Path $symbolTarget -Force|Out-Null
    $symbolCreated=$false
    try{
        New-Item -ItemType SymbolicLink -Path $symbolLink -Target $symbolTarget -ErrorAction Stop|Out-Null
        $symbolCreated=$true
    }catch{
        Write-Host ('SYMBOLIC_LINK_TEST_SKIPPED: '+$_.Exception.Message) -ForegroundColor DarkYellow
    }
    if($symbolCreated){
        [void]$script:testJunctions.Add($symbolLink)
        Assert-PathThrows { [void](Assert-BaselineDemoNoReparsePoints -Path $symbolLink) } 'Available directory symbolic links are rejected.'
        Remove-TestJunction -LinkPath $symbolLink
    }
    $outsideSymbolicFile=Join-Path $tempRoot 'OutsideSymbolicFile.txt'
    [System.IO.File]::WriteAllText($outsideSymbolicFile,'outside-file-link-target',(New-Object System.Text.UTF8Encoding($false)))
    $symbolFile=Join-Path $tempRoot 'SymbolicFileProbe.txt'
    $symbolFileCreated=$false
    try{
        New-Item -ItemType SymbolicLink -Path $symbolFile -Target $outsideSymbolicFile -ErrorAction Stop|Out-Null
        $symbolFileCreated=$true
    }catch{
        Write-Host ('FILE_SYMBOLIC_LINK_TEST_SKIPPED: '+$_.Exception.Message) -ForegroundColor DarkYellow
    }
    if($symbolFileCreated){
        [void]$script:testJunctions.Add($symbolFile)
        Assert-PathThrows { [void](Assert-BaselineDemoNoReparsePoints -Path $symbolFile) } 'Available file symbolic links are rejected.'
        Remove-TestJunction -LinkPath $symbolFile
    }

    # When Windows permits file symbolic links, protect transaction.json itself as well.
    $workspaceTransactionFileLink=Join-Path $tempRoot 'WorkspaceTransactionFileLink'
    New-TestWorkspace -Root $workspaceTransactionFileLink -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $transactionFileLinkId=Invoke-TestInstall -Workspace $workspaceTransactionFileLink -Package $packageDirectory
    $transactionFileLinkDirectory=Get-TestTransactionDirectory -Workspace $workspaceTransactionFileLink -InstallId $transactionFileLinkId
    $transactionFileLinkPath=Join-Path $transactionFileLinkDirectory 'transaction.json'
    $outsideTransactionFile=Join-Path $tempRoot 'OutsideTransactionRecord.json'
    Move-Item -LiteralPath $transactionFileLinkPath -Destination $outsideTransactionFile
    $transactionFileLinkCreated=$false
    try{
        New-Item -ItemType SymbolicLink -Path $transactionFileLinkPath -Target $outsideTransactionFile -ErrorAction Stop|Out-Null
        $transactionFileLinkCreated=$true
    }catch{
        Write-Host ('TRANSACTION_FILE_SYMLINK_TEST_SKIPPED: '+$_.Exception.Message) -ForegroundColor DarkYellow
        Move-Item -LiteralPath $outsideTransactionFile -Destination $transactionFileLinkPath
    }
    if($transactionFileLinkCreated){
        [void]$script:testJunctions.Add($transactionFileLinkPath)
        $outsideTransactionFileHash=Get-TestSha256 -Path $outsideTransactionFile
        $transactionFileTargets=Get-WorkspacePayloadHashes -Workspace $workspaceTransactionFileLink -Entries $entries
        Assert-PathThrows { Invoke-TestRollback -Workspace $workspaceTransactionFileLink -InstallId $transactionFileLinkId } 'Transaction.json file symlink is rejected before transaction contents are read.'
        Assert-PathTrue ((Get-TestSha256 -Path $outsideTransactionFile) -ceq $outsideTransactionFileHash) 'Transaction.json symlink rejection leaves the external record unchanged.'
        Assert-WorkspacePayloadHashes -Workspace $workspaceTransactionFileLink -Entries $entries -Expected $transactionFileTargets -Context 'Transaction.json symlink rejection leaves targets unchanged'
        Remove-TestJunction -LinkPath $transactionFileLinkPath
        Move-Item -LiteralPath $outsideTransactionFile -Destination $transactionFileLinkPath
        Invoke-TestRollback -Workspace $workspaceTransactionFileLink -InstallId $transactionFileLinkId
    }

    # Hard-kill two independent Prepared transactions. Default recovery must stop
    # on ambiguity; explicit recovery of either transaction must be safe and repeatable.
    $workspaceCrashPrepared=Join-Path $tempRoot 'WorkspaceCrashPrepared'
    New-TestWorkspace -Root $workspaceCrashPrepared -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $preparedBefore=Get-WorkspacePayloadHashes -Workspace $workspaceCrashPrepared -Entries $entries
    $markerPreparedOne=Join-Path $tempRoot 'FailpointPreparedOne.marker'
    Start-TestInstallerFailpoint -Workspace $workspaceCrashPrepared -Package $packageDirectory -Failpoint 'AfterPrepared' -MarkerPath $markerPreparedOne
    $backupRootPrepared=Join-Path $workspaceCrashPrepared 'Tools\BaselineDemo\Backups'
    $preparedIdOne=[string](Get-ChildItem -LiteralPath $backupRootPrepared -Directory|Select-Object -First 1 -ExpandProperty Name)
    $preparedTxOne=Get-TestTransactionDirectory -Workspace $workspaceCrashPrepared -InstallId $preparedIdOne
    Assert-CrashTrue ([string]((Get-Content -LiteralPath (Join-Path $preparedTxOne 'transaction.json') -Raw|ConvertFrom-Json).Status) -ceq 'Prepared') 'Hard interruption after Prepared leaves durable Prepared state.'
    $markerPreparedTwo=Join-Path $tempRoot 'FailpointPreparedTwo.marker'
    Start-TestInstallerFailpoint -Workspace $workspaceCrashPrepared -Package $packageDirectory -Failpoint 'AfterPrepared' -MarkerPath $markerPreparedTwo
    $preparedIds=@(Get-ChildItem -LiteralPath $backupRootPrepared -Directory|Select-Object -ExpandProperty Name)
    Assert-CrashTrue ($preparedIds.Count -eq 2) 'Two independent unresolved transactions are recorded.'
    Assert-TransactionThrows { Invoke-TestRollbackDefault -Workspace $workspaceCrashPrepared } 'Default recovery refuses multiple unresolved transactions instead of guessing.'
    Assert-WorkspacePayloadHashes -Workspace $workspaceCrashPrepared -Entries $entries -Expected $preparedBefore -Context 'Ambiguous default recovery changes no target files'
    $preparedIdTwo=@($preparedIds|Where-Object{$_ -cne $preparedIdOne})[0]
    Invoke-TestRollback -Workspace $workspaceCrashPrepared -InstallId $preparedIdTwo
    Invoke-TestRollback -Workspace $workspaceCrashPrepared -InstallId $preparedIdOne
    Invoke-TestRollback -Workspace $workspaceCrashPrepared -InstallId $preparedIdTwo
    Assert-WorkspacePayloadHashes -Workspace $workspaceCrashPrepared -Entries $entries -Expected $preparedBefore -Context 'Explicit Prepared recovery restores every original byte'
    foreach($id in @($preparedIdOne,$preparedIdTwo)){
        $tx=Get-Content -LiteralPath (Join-Path (Get-TestTransactionDirectory -Workspace $workspaceCrashPrepared -InstallId $id) 'transaction.json') -Raw|ConvertFrom-Json
        Assert-CrashTrue ([string]$tx.Status -ceq 'RolledBack') ('Prepared recovery reaches terminal state '+$id)
        foreach($record in @($tx.Files|Where-Object{$_.ExistedBefore})){
            $backup=Get-TestPayloadPath -Root (Join-Path (Get-TestTransactionDirectory -Workspace $workspaceCrashPrepared -InstallId $id) 'original') -RelativePath ([string]$record.BackupRelativePath)
            Assert-CrashTrue ((Get-TestSha256 -Path $backup) -ceq [string]$record.OriginalSha256) ('Prepared recovery retains verified backup '+$record.RelativePath)
        }
    }

    # Kill after the first filesystem replacement but before its progress commit.
    # Default recovery must infer that post-replacement state from exact bytes/hash.
    $workspaceCrashReplacing=Join-Path $tempRoot 'WorkspaceCrashReplacing'
    New-TestWorkspace -Root $workspaceCrashReplacing -RequiredPaths $requiredPaths -PayloadEntries $entries -CreateOriginalPayloadFiles $true
    $replacingBefore=Get-WorkspacePayloadHashes -Workspace $workspaceCrashReplacing -Entries $entries
    $markerReplacing=Join-Path $tempRoot 'FailpointReplacing.marker'
    Start-TestInstallerFailpoint -Workspace $workspaceCrashReplacing -Package $packageDirectory -Failpoint 'AfterFirstReplacementBeforeProgress' -MarkerPath $markerReplacing
    $replacingBackupRoot=Join-Path $workspaceCrashReplacing 'Tools\BaselineDemo\Backups'
    $replacingId=[string](Get-ChildItem -LiteralPath $replacingBackupRoot -Directory|Select-Object -First 1 -ExpandProperty Name)
    $replacingTxDirectory=Get-TestTransactionDirectory -Workspace $workspaceCrashReplacing -InstallId $replacingId
    $replacingTxPath=Join-Path $replacingTxDirectory 'transaction.json'
    $replacingTx=Get-Content -LiteralPath $replacingTxPath -Raw|ConvertFrom-Json
    Assert-CrashTrue ([string]$replacingTx.Status -ceq 'Installing') 'Replacement-loop interruption leaves durable Installing status.'
    Assert-CrashTrue ([string]$replacingTx.Files[0].InstallProgress -ceq 'Pending') 'Failpoint occurs before first per-file progress commit.'
    $firstTarget=Get-TestPayloadPath -Root $workspaceCrashReplacing -RelativePath ([string]$entries[0].Path)
    Assert-CrashTrue ((Get-TestSha256 -Path $firstTarget) -ceq ([string]$entries[0].Sha256).ToLowerInvariant()) 'At least one target replacement completed before hard termination.'
    Invoke-TestRollbackDefault -Workspace $workspaceCrashReplacing
    Assert-WorkspacePayloadHashes -Workspace $workspaceCrashReplacing -Entries $entries -Expected $replacingBefore -Context 'Default interrupted-install recovery restores all targets'
    $recoveredTx=Get-Content -LiteralPath $replacingTxPath -Raw|ConvertFrom-Json
    Assert-CrashTrue ([string]$recoveredTx.Status -ceq 'RolledBack') 'Interrupted replacement recovery reaches RolledBack.'
    foreach($record in @($recoveredTx.Files|Where-Object{$_.ExistedBefore})){
        $backup=Get-TestPayloadPath -Root (Join-Path $replacingTxDirectory 'original') -RelativePath ([string]$record.BackupRelativePath)
        Assert-CrashTrue ((Get-TestSha256 -Path $backup) -ceq [string]$record.OriginalSha256) ('Interrupted recovery retains backup '+$record.RelativePath)
    }
    Invoke-TestRollbackDefault -Workspace $workspaceCrashReplacing
    Assert-WorkspacePayloadHashes -Workspace $workspaceCrashReplacing -Entries $entries -Expected $replacingBefore -Context 'Repeated default recovery is a safe no-op'

    Write-Host 'BASELINE DEMO PACKAGE TESTS PASS' -ForegroundColor Green
    Write-Host ('BASELINE_DEMO_PACKAGE_ASSERTION_COUNT: ' + $script:assertions)
    Write-Host ('BASELINE_DEMO_PATH_ASSERTION_COUNT: ' + $script:pathAssertions)
    Write-Host ('BASELINE_DEMO_TRANSACTION_ASSERTION_COUNT: ' + $script:transactionAssertions)
    Write-Host ('BASELINE_DEMO_CRASH_ASSERTION_COUNT: ' + $script:crashAssertions)
}
catch {
    $failed = $true
    Write-Host ('BASELINE DEMO PACKAGE TEST FAILURE: ' + $_.Exception.Message) -ForegroundColor Red
    Write-Host $_.ScriptStackTrace -ForegroundColor DarkGray
}
finally {
    for($i=$script:testJunctions.Count-1;$i -ge 0;$i--){
        try{Remove-TestJunction -LinkPath ([string]$script:testJunctions[$i])}catch{Write-Warning ('Test junction cleanup failed: '+$_.Exception.Message)}
    }
    if (Test-Path -LiteralPath $tempRoot -PathType Container) {
        Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}

if ($failed) { exit 1 }
exit 0
