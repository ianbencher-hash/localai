[CmdletBinding()]
param(
    [string]$WorkspaceRoot='C:\LocalAI',
    [string]$PackageRoot='',
    [switch]$TestMode,
    [ValidateSet('DuringPreparationBeforePrepared','AfterPrepared','AfterFirstReplacementBeforeProgress')]
    [string]$TestFailpoint='',
    [string]$TestFailpointMarkerPath=''
)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'

# Bootstrap is deliberately self-contained: the shared guard is not loaded until its
# own complete ancestor chain and final file have been checked for reparse points.
function Assert-BaselineDemoBootstrapPath {
    param([string]$Path)
    $full=[System.IO.Path]::GetFullPath($Path)
    $volumeRoot=[System.IO.Path]::GetPathRoot($full)
    if([string]::IsNullOrWhiteSpace($volumeRoot)){throw 'Bootstrap path has no filesystem root.'}
    $current=$volumeRoot
    if(([System.IO.File]::GetAttributes($current) -band [System.IO.FileAttributes]::ReparsePoint) -ne 0){throw 'Bootstrap filesystem root is a reparse point.'}
    $tail=$full.Substring($volumeRoot.Length)
    $parts=@($tail.Split([char[]]@([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar),[System.StringSplitOptions]::RemoveEmptyEntries))
    foreach($part in $parts){
        $current=Join-Path $current $part
        $attributes=[System.IO.File]::GetAttributes($current)
        if(($attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0){throw ('Bootstrap rejected a reparse-point component: '+$current)}
    }
}
$scriptDirectory=[System.IO.Path]::GetFullPath($PSScriptRoot)
[void](Assert-BaselineDemoBootstrapPath -Path $scriptDirectory)
if(-not $PSBoundParameters.ContainsKey('PackageRoot')){
    $PackageRoot=$scriptDirectory
}
$filesystemGuardPath=Join-Path $scriptDirectory 'BaselineDemoFilesystem.ps1'
[void](Assert-BaselineDemoBootstrapPath -Path $filesystemGuardPath)
. $filesystemGuardPath
[void](Assert-BaselineDemoNoReparsePoints -Path $filesystemGuardPath)

function Invoke-BaselineDemoTestFailpoint {
    param([string]$Name)
    if($TestFailpoint -cne $Name){return}
    if(-not $TestMode -or $env:LOCALAI_RPG_RESPONSE_BUDGET_V016_TEST_MODE -cne 'ENABLED' -or [string]::IsNullOrWhiteSpace($TestFailpointMarkerPath)){
        throw 'Test failpoints require explicit TestMode, the isolated test environment flag, and a marker path.'
    }
    $marker=[System.IO.Path]::GetFullPath($TestFailpointMarkerPath)
    $markerParent=Split-Path -Parent $marker
    [void](Ensure-BaselineDemoDirectory -Path $markerParent)
    [void](Assert-BaselineDemoNoReparsePoints -Path $marker -AllowMissingTail)
    [System.IO.File]::WriteAllText($marker,('FAILPOINT:'+ $Name),(New-Object System.Text.UTF8Encoding($false)))
    Write-Host ('RPG_RESPONSE_BUDGET_TEST_FAILPOINT_REACHED: '+$Name) -ForegroundColor Yellow
    while($true){Start-Sleep -Milliseconds 250}
}
if(($TestMode -or -not [string]::IsNullOrWhiteSpace($TestFailpoint) -or -not [string]::IsNullOrWhiteSpace($TestFailpointMarkerPath)) -and
   ($env:LOCALAI_RPG_RESPONSE_BUDGET_V016_TEST_MODE -cne 'ENABLED' -or -not $TestMode -or [string]::IsNullOrWhiteSpace($TestFailpoint))){
    throw 'Test-only parameters are inert unless invoked by the isolated adversarial test harness.'
}

$workspace=[System.IO.Path]::GetFullPath($WorkspaceRoot)
$package=[System.IO.Path]::GetFullPath($PackageRoot)
if($package.TrimEnd('\') -ine $scriptDirectory.TrimEnd('\')){throw 'PackageRoot must be the directory containing this installer and its shared filesystem guard.'}
[void](Assert-BaselineDemoNoReparsePoints -Path $workspace)
if(-not [System.IO.Directory]::Exists($workspace)){throw ('Workspace root does not exist: '+$workspace)}
[void](Assert-BaselineDemoNoReparsePoints -Path $package)
if(-not [System.IO.Directory]::Exists($package)){throw ('Package root does not exist: '+$package)}

$manifestPath=Get-BaselineDemoContainedPath -Root $package -RelativePath 'manifest.json' -Label 'Package manifest'
if(-not [System.IO.File]::Exists($manifestPath)){throw 'Package manifest.json is missing.'}
$manifest=Read-BaselineDemoJsonSafe -Path $manifestPath
if([int]$manifest.SchemaVersion -ne 1 -or
   [string]$manifest.PackageId -cne $script:RpgResponseBudgetV016PackageId -or
   [string]$manifest.PackageVersion -cne $script:RpgResponseBudgetV016PackageVersion -or
   [string]$manifest.SourceBranch -cne 'rpg-demo-v0.1.5-interaction-fidelity-2026-12-30' -or
   [string]$manifest.SourceCommit -notmatch '^[0-9a-fA-F]{40}$' -or
   [string]$manifest.AcceptedQwenSourceCommit -cne 'cd80101bcf431b4874c4c7ab9a7408eb96cd5fc1'){
    throw 'Baseline demo package identity, version, source or schema mismatch.'
}
$manifestHash=Get-BaselineDemoHash -Path $manifestPath
$helperRecord=@($manifest.SupportFiles|Where-Object{[string]$_.Path -ceq 'BaselineDemoFilesystem.ps1'})
if($helperRecord.Count -ne 1){throw 'Manifest must identify exactly one shared filesystem-guard support file.'}
$helperInfo=Get-Item -LiteralPath $filesystemGuardPath -Force
if([Int64]$helperInfo.Length -ne [Int64]$helperRecord[0].Bytes -or
   (Get-BaselineDemoHash -Path $filesystemGuardPath) -cne ([string]$helperRecord[0].Sha256).ToLowerInvariant()){
    throw 'Loaded filesystem guard does not match the package support-file hash.'
}
$expectedSupportPaths=@('BaselineDemoFilesystem.ps1','evidence/KestrelClosedWorldFixture.v1.json','evidence/KestrelEvaluationProtocol.v1.md','evidence/KestrelEvaluationReportTemplate.v1.md','evidence/V016EngineeringReviewContract.md','evidence/KestrelOwnerPastedResponseTranscription.v1.txt')
$supportPaths=@($manifest.SupportFiles|ForEach-Object{[string]$_.Path})
if($supportPaths.Count -ne 6 -or @($supportPaths|Select-Object -Unique).Count -ne 6){throw 'v0.1.6 package must contain exactly six unique support/evidence files.'}
foreach($expectedSupport in $expectedSupportPaths){if($supportPaths -cnotcontains $expectedSupport){throw ('Required v0.1.6 support file is missing: '+$expectedSupport)}}
foreach($supportEntry in @($manifest.SupportFiles)){
    $relative=[string]$supportEntry.Path
    if($relative -cne 'BaselineDemoFilesystem.ps1'){
        $supportPath=Get-BaselineDemoContainedPath -Root $package -RelativePath $relative -Label 'Package evidence support'
        if(-not [System.IO.File]::Exists($supportPath)){throw ('Package evidence support is missing: '+$relative)}
        $supportInfo=Get-Item -LiteralPath $supportPath -Force
        if([Int64]$supportInfo.Length -ne [Int64]$supportEntry.Bytes -or (Get-BaselineDemoHash -Path $supportPath) -cne ([string]$supportEntry.Sha256).ToLowerInvariant()){throw ('Package evidence support hash/byte mismatch: '+$relative)}
    }
}

$expectedPaths=@($script:BaselineDemoPayloadPaths)
$entries=@($manifest.PayloadFiles)
$manifestPaths=@($entries|ForEach-Object{[string]$_.Path})
if($entries.Count -ne 8 -or @($manifestPaths|Select-Object -Unique).Count -ne 8){throw 'Baseline demo package must contain exactly eight unique allowlisted module files.'}
foreach($expected in $expectedPaths){if($manifestPaths -cnotcontains $expected){throw ('Baseline package omitted an allowlisted file: '+$expected)}}
$entryByPath=@{}
foreach($entry in $entries){
    $relative=[string]$entry.Path
    if($relative -cnotin $expectedPaths){throw ('Package contains an unapproved payload path: '+$relative)}
    if([string]$entry.Sha256 -notmatch '^[0-9a-fA-F]{64}$' -or [Int64]$entry.Bytes -lt 0){throw ('Payload metadata is malformed: '+$relative)}
    $entryByPath[$relative]=$entry
    $payloadPath=Get-BaselineDemoContainedPath -Root (Join-Path $package 'payload') -RelativePath $relative -Label 'Package payload'
    if(-not [System.IO.File]::Exists($payloadPath)){throw ('Package payload is missing: '+$relative)}
    $payloadInfo=Get-Item -LiteralPath $payloadPath -Force
    if(($payloadInfo.Attributes -band [System.IO.FileAttributes]::Directory) -ne 0 -or
       [Int64]$payloadInfo.Length -ne [Int64]$entry.Bytes -or
       (Get-BaselineDemoHash -Path $payloadPath) -cne ([string]$entry.Sha256).ToLowerInvariant()){
        throw ('Package payload integrity mismatch: '+$relative)
    }
}
$modulePayload=Get-BaselineDemoContainedPath -Root (Join-Path $package 'payload') -RelativePath 'Launcher/Modules/Qwen35Inference/module.json' -Label 'Module manifest'
$module=Read-BaselineDemoJsonSafe -Path $modulePayload
foreach($required in @($module.RequiredPaths)){
    $relative=[string]$required -replace '\\','/'
    Assert-BaselineDemoRelativePath -RelativePath $relative -Label 'Module prerequisite'
    $targetRequired=Get-BaselineDemoContainedPath -Root $workspace -RelativePath $relative -Label 'Module prerequisite' -AllowMissingTail
    $packagedRequired=Get-BaselineDemoContainedPath -Root (Join-Path $package 'payload') -RelativePath $relative -Label 'Packaged module prerequisite' -AllowMissingTail
    if(-not [System.IO.File]::Exists($targetRequired) -and -not [System.IO.File]::Exists($packagedRequired)){
        throw ('Qwen module prerequisite is missing from both target and package: '+$required)
    }
}

$installId=[Guid]::NewGuid().ToString('N')
$backupRoot=Join-Path $workspace 'Tools\RpgResponseBudgetV016\Backups'
$transactionDirectory=Join-Path $backupRoot $installId
$backupFiles=Join-Path $transactionDirectory 'original'
$stagingBase=Join-Path $workspace 'Tools\RpgResponseBudgetV016\Staging'
$stageRoot=Join-Path $stagingBase $installId
$preparationPath=Join-Path $backupRoot ('.preparing-'+$installId+'.json')
$preparation=[pscustomobject]@{
    SchemaVersion=1
    PackageId=$script:RpgResponseBudgetV016PackageId
    PackageVersion=$script:RpgResponseBudgetV016PackageVersion
    InstallId=$installId
    WorkspaceRoot=$workspace
    SourceCommit=[string]$manifest.SourceCommit
    PackageManifestSha256=$manifestHash
    FilesystemHelperSha256=([string]$helperRecord[0].Sha256).ToLowerInvariant()
    Status='Preparing'
    CreatedAtUtc=[DateTime]::UtcNow.ToString('o')
    PreparationIdentitySha256=''
}
$preparationIdentityLines=@(
    'SchemaVersion='+[string]$preparation.SchemaVersion
    'PackageId='+[string]$preparation.PackageId
    'PackageVersion='+[string]$preparation.PackageVersion
    'InstallId='+[string]$preparation.InstallId
    'WorkspaceRoot='+[string]$preparation.WorkspaceRoot
    'SourceCommit='+[string]$preparation.SourceCommit
    'PackageManifestSha256='+[string]$preparation.PackageManifestSha256
    'FilesystemHelperSha256='+[string]$preparation.FilesystemHelperSha256
    'Status='+[string]$preparation.Status
    'CreatedAtUtc='+[string]$preparation.CreatedAtUtc
)
$preparation.PreparationIdentitySha256=Get-BaselineDemoSha256Text -Text ($preparationIdentityLines -join [Environment]::NewLine)

$fileRecords=New-Object System.Collections.ArrayList
$transactionPath=Join-Path $transactionDirectory 'transaction.json'
$transaction=$null
try{
    # This single atomic marker is durable before either per-install persistent
    # directory is created. A crash after this point is discoverable by rollback.
    [void](Assert-BaselineDemoNoReparsePoints -Path $backupRoot -AllowMissingTail)
    Write-BaselineDemoJsonAtomic -Path $preparationPath -Value $preparation
    [void](Assert-BaselineDemoNoReparsePoints -Path $stagingBase -AllowMissingTail)
    [void](Ensure-BaselineDemoDirectory -Path $backupFiles)
    [void](Ensure-BaselineDemoDirectory -Path $stageRoot)
    foreach($relative in $expectedPaths){
        $entry=$entryByPath[$relative]
        $target=Get-BaselineDemoContainedPath -Root $workspace -RelativePath $relative -Label 'Install target' -AllowMissingTail
        $payloadPath=Get-BaselineDemoContainedPath -Root (Join-Path $package 'payload') -RelativePath $relative -Label 'Install payload'
        $targetParent=Split-Path -Parent $target
        [void](Ensure-BaselineDemoDirectory -Path $targetParent)
        [void](Assert-BaselineDemoNoReparsePoints -Path $target -AllowMissingTail)
        $targetExists=[System.IO.File]::Exists($target)
        $originalHash=''
        $originalBytes=[Int64]-1
        if($targetExists){
            $targetInfo=Get-Item -LiteralPath $target -Force
            if(($targetInfo.Attributes -band [System.IO.FileAttributes]::Directory) -ne 0){throw ('Install target is not a file: '+$relative)}
            $originalHash=Get-BaselineDemoHash -Path $target
            $originalBytes=[Int64]$targetInfo.Length
            $backupPath=Get-BaselineDemoContainedPath -Root $backupFiles -RelativePath $relative -Label 'Original backup target' -AllowMissingTail
            [void](Ensure-BaselineDemoDirectory -Path (Split-Path -Parent $backupPath))
            Copy-BaselineDemoFileSafe -Source $target -Destination $backupPath
            if((Get-BaselineDemoHash -Path $backupPath) -cne $originalHash){throw ('Original backup verification failed: '+$relative)}
        }
        $stagePath=Get-BaselineDemoContainedPath -Root $stageRoot -RelativePath $relative -Label 'Staging target' -AllowMissingTail
        [void](Ensure-BaselineDemoDirectory -Path (Split-Path -Parent $stagePath))
        Copy-BaselineDemoFileSafe -Source $payloadPath -Destination $stagePath
        if((Get-BaselineDemoHash -Path $stagePath) -cne ([string]$entry.Sha256).ToLowerInvariant()){throw ('Staged payload verification failed: '+$relative)}
        [void]$fileRecords.Add([pscustomobject]@{
            RelativePath=$relative
            BackupRelativePath=$relative
            ExistedBefore=[bool]$targetExists
            OriginalSha256=$originalHash
            OriginalBytes=$originalBytes
            InstalledSha256=([string]$entry.Sha256).ToLowerInvariant()
            InstalledBytes=[Int64]$entry.Bytes
            InstallProgress='Pending'
            RollbackProgress='Pending'
        })
    }
    # Hard interruption here leaves only a validated Preparing marker and
    # isolated backup/staging data; no target replacement has begun.
    Invoke-BaselineDemoTestFailpoint -Name 'DuringPreparationBeforePrepared'
    $transaction=[pscustomobject]@{
        SchemaVersion=$script:BaselineDemoTransactionSchemaVersion
        PackageId=$script:RpgResponseBudgetV016PackageId
        PackageVersion=$script:RpgResponseBudgetV016PackageVersion
        InstallId=$installId
        WorkspaceRoot=$workspace
        SourceCommit=[string]$manifest.SourceCommit
        PackageManifestSha256=$manifestHash
        FilesystemHelperSha256=([string]$helperRecord[0].Sha256).ToLowerInvariant()
        Status='Prepared'
        PreparedAtUtc=[DateTime]::UtcNow.ToString('o')
        InstalledAtUtc=''
        RollingBackAtUtc=''
        RolledBackAtUtc=''
        TransactionIdentitySha256=''
        Files=@($fileRecords.ToArray())
    }
    $transaction.TransactionIdentitySha256=Get-BaselineDemoTransactionIdentitySha256 -Transaction $transaction
    Write-BaselineDemoJsonAtomic -Path $transactionPath -Value $transaction
    # The durable Prepared record now supersedes the preparation marker.
    Remove-BaselineDemoFileSafe -Path $preparationPath
    Invoke-BaselineDemoTestFailpoint -Name 'AfterPrepared'
    $transaction.Status='Installing'
    Write-BaselineDemoJsonAtomic -Path $transactionPath -Value $transaction

    for($index=0;$index -lt $transaction.Files.Count;$index++){
        $record=$transaction.Files[$index]
        $relative=[string]$record.RelativePath
        $target=Get-BaselineDemoContainedPath -Root $workspace -RelativePath $relative -Label 'Install target' -AllowMissingTail
        $stagePath=Get-BaselineDemoContainedPath -Root $stageRoot -RelativePath $relative -Label 'Staged source'
        $currentExists=[System.IO.File]::Exists($target)
        if([bool]$record.ExistedBefore){
            if(-not $currentExists -or (Get-BaselineDemoHash -Path $target) -cne [string]$record.OriginalSha256){throw ('Install target changed after backup; refusing replacement: '+$relative)}
        }elseif($currentExists){throw ('A file appeared at a previously absent install target: '+$relative)}
        $temp=$target+'.install-'+$installId
        [void](Assert-BaselineDemoNoReparsePoints -Path $stagePath)
        [void](Assert-BaselineDemoNoReparsePoints -Path (Split-Path -Parent $target))
        [void](Assert-BaselineDemoNoReparsePoints -Path $temp -AllowMissingTail)
        Copy-BaselineDemoFileSafe -Source $stagePath -Destination $temp
        if((Get-BaselineDemoHash -Path $temp) -cne [string]$record.InstalledSha256){throw ('Install staging hash mismatch: '+$relative)}
        if($currentExists){
            $replaceBackup=$target+'.install-replacement-backup-'+$installId
            [void](Assert-BaselineDemoNoReparsePoints -Path $target)
            [void](Assert-BaselineDemoNoReparsePoints -Path $replaceBackup -AllowMissingTail)
            [System.IO.File]::Replace($temp,$target,$replaceBackup,$true)
            if((Get-BaselineDemoHash -Path $replaceBackup) -cne [string]$record.OriginalSha256){throw ('Replacement backup hash mismatch: '+$relative)}
            Remove-BaselineDemoFileSafe -Path $replaceBackup
        }else{
            [void](Assert-BaselineDemoNoReparsePoints -Path $target -AllowMissingTail)
            [System.IO.File]::Move($temp,$target)
        }
        if((Get-BaselineDemoHash -Path $target) -cne [string]$record.InstalledSha256){throw ('Installed file hash mismatch: '+$relative)}
        if($index -eq 0){Invoke-BaselineDemoTestFailpoint -Name 'AfterFirstReplacementBeforeProgress'}
        $record.InstallProgress='Installed'
        Write-BaselineDemoJsonAtomic -Path $transactionPath -Value $transaction
    }
    foreach($required in @($module.RequiredPaths)){
        $relative=[string]$required -replace '\\','/'
        $requiredPath=Get-BaselineDemoContainedPath -Root $workspace -RelativePath $relative -Label 'Post-install module prerequisite'
        if(-not [System.IO.File]::Exists($requiredPath)){throw ('Post-install Qwen module prerequisite missing: '+$required)}
    }
    $transaction.Status='Installed'
    $transaction.InstalledAtUtc=[DateTime]::UtcNow.ToString('o')
    Write-BaselineDemoJsonAtomic -Path $transactionPath -Value $transaction
    Remove-BaselineDemoDirectoryTreeSafe -Path $stageRoot
    Write-Host ('Qwen3.6 RPG response budget installed. Package v0.1.6. InstallId: '+$installId) -ForegroundColor Green
    Write-Host ('Transaction: '+$transactionDirectory) -ForegroundColor DarkGray
    Write-Output $installId
}catch{
    if([System.IO.File]::Exists($transactionPath) -or [System.IO.File]::Exists($preparationPath)){
        try{
            $rollbackScript=Join-Path $scriptDirectory 'Rollback-BaselineDemo.ps1'
            [void](Assert-BaselineDemoNoReparsePoints -Path $rollbackScript)
            & $rollbackScript -WorkspaceRoot $workspace -InstallId $installId | Out-Null
        }catch{Write-Warning ('Automatic recovery did not complete; transaction and backups are retained: '+$_.Exception.Message)}
    }
    throw
}finally{
    if($null -ne $transaction -and $transaction.Status -in @('Installed','RolledBack') -and [System.IO.Directory]::Exists($stageRoot)){
        try{Remove-BaselineDemoDirectoryTreeSafe -Path $stageRoot}catch{Write-Warning ('Staging cleanup was deferred: '+$_.Exception.Message)}
    }
}
