[CmdletBinding()]
param(
    [string]$WorkspaceRoot='C:\LocalAI',
    [string]$InstallId=''
)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'

# Minimal bootstrap guard runs before the shared filesystem code is loaded.
function Assert-BaselineDemoBootstrapPath {
    param([string]$Path)
    $full=[System.IO.Path]::GetFullPath($Path)
    $volumeRoot=[System.IO.Path]::GetPathRoot($full)
    if([string]::IsNullOrWhiteSpace($volumeRoot)){throw 'Bootstrap path has no filesystem root.'}
    $current=$volumeRoot
    if(([System.IO.File]::GetAttributes($current) -band [System.IO.FileAttributes]::ReparsePoint) -ne 0){throw 'Bootstrap filesystem root is a reparse point.'}
    foreach($part in @($full.Substring($volumeRoot.Length).Split([char[]]@([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar),[System.StringSplitOptions]::RemoveEmptyEntries))){
        $current=Join-Path $current $part
        $attributes=[System.IO.File]::GetAttributes($current)
        if(($attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0){throw ('Bootstrap rejected a reparse-point component: '+$current)}
    }
}
$scriptDirectory=[System.IO.Path]::GetFullPath($PSScriptRoot)
[void](Assert-BaselineDemoBootstrapPath -Path $scriptDirectory)
$filesystemGuardPath=Join-Path $scriptDirectory 'BaselineDemoFilesystem.ps1'
[void](Assert-BaselineDemoBootstrapPath -Path $filesystemGuardPath)
. $filesystemGuardPath
[void](Assert-BaselineDemoNoReparsePoints -Path $filesystemGuardPath)
$filesystemHelperHash=Get-BaselineDemoHash -Path $filesystemGuardPath

function Get-BaselineDemoPreparationIdentitySha256 {
    param([Parameter(Mandatory=$true)]$Preparation)
    $lines=@(
        'SchemaVersion='+[string]$Preparation.SchemaVersion
        'PackageId='+[string]$Preparation.PackageId
        'PackageVersion='+[string]$Preparation.PackageVersion
        'InstallId='+[string]$Preparation.InstallId
        'WorkspaceRoot='+[string]$Preparation.WorkspaceRoot
        'SourceCommit='+[string]$Preparation.SourceCommit
        'PackageManifestSha256='+[string]$Preparation.PackageManifestSha256
        'FilesystemHelperSha256='+[string]$Preparation.FilesystemHelperSha256
        'Status='+[string]$Preparation.Status
        'CreatedAtUtc='+[string]$Preparation.CreatedAtUtc
    )
    return (Get-BaselineDemoSha256Text -Text ($lines -join [Environment]::NewLine))
}

function Assert-BaselineDemoPreparation {
    param(
        [Parameter(Mandatory=$true)]$Preparation,
        [Parameter(Mandatory=$true)][string]$PreparationPath,
        [Parameter(Mandatory=$true)][string]$Workspace
    )
    foreach($name in @('SchemaVersion','PackageId','PackageVersion','InstallId','WorkspaceRoot','SourceCommit','PackageManifestSha256','FilesystemHelperSha256','Status','CreatedAtUtc','PreparationIdentitySha256')){
        if(-not(Test-BaselineDemoHasProperty -Object $Preparation -Name $name)){throw ('Preparation record is missing required field: '+$name)}
    }
    if([int]$Preparation.SchemaVersion -ne 1 -or
       [string]$Preparation.PackageId -cne $script:RpgResponseBudgetV016PackageId -or
       [string]$Preparation.PackageVersion -cne $script:RpgResponseBudgetV016PackageVersion -or
       [string]$Preparation.Status -cne 'Preparing'){
        throw 'Preparation record schema, package identity or state is unsupported.'
    }
    if([string]$Preparation.InstallId -notmatch '^[0-9a-fA-F]{32}$'){throw 'Preparation InstallId is malformed.'}
    $expectedName='.preparing-'+[string]$Preparation.InstallId+'.json'
    if((Split-Path -Leaf $PreparationPath) -cne $expectedName){throw 'Preparation filename does not match its InstallId.'}
    if([System.IO.Path]::GetFullPath([string]$Preparation.WorkspaceRoot) -ine $Workspace){throw 'Preparation WorkspaceRoot does not match the selected workspace.'}
    if([string]$Preparation.SourceCommit -notmatch '^[0-9a-fA-F]{40}$' -or
       [string]$Preparation.PackageManifestSha256 -notmatch '^[0-9a-fA-F]{64}$' -or
       [string]$Preparation.FilesystemHelperSha256 -cne $filesystemHelperHash){
        throw 'Preparation source or filesystem-helper identity is malformed or mismatched.'
    }
    try{[void][DateTimeOffset]::Parse([string]$Preparation.CreatedAtUtc,[Globalization.CultureInfo]::InvariantCulture)}catch{throw 'Preparation CreatedAtUtc is malformed.'}
    if([string]$Preparation.PreparationIdentitySha256 -notmatch '^[0-9a-fA-F]{64}$' -or
       [string]$Preparation.PreparationIdentitySha256 -cne (Get-BaselineDemoPreparationIdentitySha256 -Preparation $Preparation)){
        throw 'Preparation immutable identity digest does not match its fields.'
    }
    [void](Assert-BaselineDemoNoReparsePoints -Path $PreparationPath)
}

function Test-BaselineDemoHasProperty {
    param($Object,[string]$Name)
    return ($null -ne $Object -and $null -ne $Object.PSObject.Properties[$Name])
}

function Assert-BaselineDemoTransaction {
    param(
        [Parameter(Mandatory=$true)]$Transaction,
        [Parameter(Mandatory=$true)][string]$TransactionDirectory,
        [Parameter(Mandatory=$true)][string]$Workspace,
        [string]$RequestedInstallId=''
    )
    $directoryName=Split-Path -Leaf $TransactionDirectory
    foreach($name in @('SchemaVersion','PackageId','PackageVersion','InstallId','WorkspaceRoot','SourceCommit','PackageManifestSha256','FilesystemHelperSha256','TransactionIdentitySha256','Status','PreparedAtUtc','InstalledAtUtc','RollingBackAtUtc','RolledBackAtUtc','Files')){
        if(-not(Test-BaselineDemoHasProperty -Object $Transaction -Name $name)){throw ('Transaction record is missing required field: '+$name)}
    }
    if([int]$Transaction.SchemaVersion -ne $script:BaselineDemoTransactionSchemaVersion){throw 'Transaction schema version is unsupported.'}
    if([string]$Transaction.PackageId -cne $script:RpgResponseBudgetV016PackageId -or [string]$Transaction.PackageVersion -cne $script:RpgResponseBudgetV016PackageVersion){throw 'Transaction package identity or version is unsupported.'}
    if([string]$Transaction.InstallId -notmatch '^[0-9a-fA-F]{32}$' -or [string]$Transaction.InstallId -cne $directoryName){throw 'Transaction InstallId does not match its containing directory.'}
    if(-not [string]::IsNullOrWhiteSpace($RequestedInstallId) -and [string]$Transaction.InstallId -cne $RequestedInstallId){throw 'Transaction InstallId does not match the explicitly requested ID.'}
    $recordedWorkspace=[System.IO.Path]::GetFullPath([string]$Transaction.WorkspaceRoot)
    if($recordedWorkspace -ine $Workspace){throw 'Transaction WorkspaceRoot does not match the selected workspace.'}
    if([string]$Transaction.SourceCommit -notmatch '^[0-9a-fA-F]{40}$'){throw 'Transaction SourceCommit is not a full commit SHA.'}
    if([string]$Transaction.PackageManifestSha256 -notmatch '^[0-9a-fA-F]{64}$'){throw 'Transaction package manifest hash is malformed.'}
    if([string]$Transaction.FilesystemHelperSha256 -notmatch '^[0-9a-fA-F]{64}$' -or [string]$Transaction.FilesystemHelperSha256 -cne $filesystemHelperHash){throw 'Transaction filesystem-helper hash does not match the loaded package guard.'}
    $allowedStatuses=@('Prepared','Installing','Installed','RollingBack','RolledBack')
    if([string]$Transaction.Status -cnotin $allowedStatuses){throw ('Transaction status is not a recognized state: '+[string]$Transaction.Status)}
    try{[void][DateTimeOffset]::Parse([string]$Transaction.PreparedAtUtc,[Globalization.CultureInfo]::InvariantCulture)}catch{throw 'Transaction PreparedAtUtc is malformed.'}
    foreach($optionalDate in @('InstalledAtUtc','RollingBackAtUtc','RolledBackAtUtc')){
        $v=[string]$Transaction.$optionalDate
        if(-not [string]::IsNullOrWhiteSpace($v)){try{[void][DateTimeOffset]::Parse($v,[Globalization.CultureInfo]::InvariantCulture)}catch{throw ('Transaction timestamp is malformed: '+$optionalDate)}}
    }
    if([string]$Transaction.Status -eq 'Installed' -and [string]::IsNullOrWhiteSpace([string]$Transaction.InstalledAtUtc)){throw 'Installed transaction has no InstalledAtUtc timestamp.'}
    if([string]$Transaction.Status -eq 'RolledBack' -and [string]::IsNullOrWhiteSpace([string]$Transaction.RolledBackAtUtc)){throw 'RolledBack transaction has no RolledBackAtUtc timestamp.'}
    if([string]$Transaction.Status -eq 'RollingBack' -and [string]::IsNullOrWhiteSpace([string]$Transaction.RollingBackAtUtc)){throw 'RollingBack transaction has no RollingBackAtUtc timestamp.'}

    $files=@($Transaction.Files)
    if($files.Count -ne 8){throw 'Transaction must contain exactly eight file records.'}
    $seen=@{}
    foreach($item in $files){
        foreach($name in @('RelativePath','BackupRelativePath','ExistedBefore','OriginalSha256','OriginalBytes','InstalledSha256','InstalledBytes','InstallProgress','RollbackProgress')){
            if(-not(Test-BaselineDemoHasProperty -Object $item -Name $name)){throw ('Transaction file record is missing required field: '+$name)}
        }
        $relative=[string]$item.RelativePath
        Assert-BaselineDemoRelativePath -RelativePath $relative -Label 'Transaction target path'
        if($relative -cnotin $script:BaselineDemoPayloadPaths){throw ('Transaction target path is outside the exact package allowlist: '+$relative)}
        if($seen.ContainsKey($relative)){throw ('Transaction contains a duplicate target path: '+$relative)}
        $seen[$relative]=$true
        if([string]$item.BackupRelativePath -cne $relative){throw ('Transaction backup path does not match its allowlisted target: '+$relative)}
        if($item.ExistedBefore -isnot [bool]){throw ('Transaction ExistedBefore must be Boolean: '+$relative)}
        if($item.OriginalBytes -isnot [int] -and $item.OriginalBytes -isnot [long]){throw ('Transaction OriginalBytes must be an integer: '+$relative)}
        if($item.InstalledBytes -isnot [int] -and $item.InstalledBytes -isnot [long]){throw ('Transaction InstalledBytes must be an integer: '+$relative)}
        if([Int64]$item.InstalledBytes -lt 0){throw ('Transaction InstalledBytes is negative: '+$relative)}
        if([string]$item.InstalledSha256 -notmatch '^[0-9a-fA-F]{64}$'){throw ('Transaction installed SHA-256 is malformed: '+$relative)}
        if([bool]$item.ExistedBefore){
            if([string]$item.OriginalSha256 -notmatch '^[0-9a-fA-F]{64}$' -or [Int64]$item.OriginalBytes -lt 0){throw ('Transaction original file metadata is malformed: '+$relative)}
        }else{
            if(-not [string]::IsNullOrEmpty([string]$item.OriginalSha256) -or [Int64]$item.OriginalBytes -ne -1){throw ('Transaction absent-file metadata is inconsistent: '+$relative)}
        }
        if([string]$item.InstallProgress -cnotin @('Pending','Installed')){throw ('Transaction install progress is invalid: '+$relative)}
        if([string]$item.RollbackProgress -cnotin @('Pending','Restored','Removed','Unchanged')){throw ('Transaction rollback progress is invalid: '+$relative)}
    }
    foreach($expected in $script:BaselineDemoPayloadPaths){if(-not $seen.ContainsKey($expected)){throw ('Transaction is missing allowlisted file record: '+$expected)}}
    if([string]$Transaction.TransactionIdentitySha256 -notmatch '^[0-9a-fA-F]{64}$' -or [string]$Transaction.TransactionIdentitySha256 -cne (Get-BaselineDemoTransactionIdentitySha256 -Transaction $Transaction)){
        throw 'Transaction immutable identity digest does not match its fields.'
    }

    # A transaction may only live at this one workspace-derived directory.
    $expectedBackupRoot=Join-Path (Join-Path $Workspace 'Tools\RpgResponseBudgetV016') 'Backups'
    $expectedDirectory=Join-Path $expectedBackupRoot ([string]$Transaction.InstallId)
    if([System.IO.Path]::GetFullPath($TransactionDirectory) -ine [System.IO.Path]::GetFullPath($expectedDirectory)){throw 'Transaction directory is not the exact workspace backup location.'}
    [void](Assert-BaselineDemoNoReparsePoints -Path $TransactionDirectory)
}

function Get-BaselineDemoValidatedActions {
    param([Parameter(Mandatory=$true)]$Transaction,[Parameter(Mandatory=$true)][string]$TransactionDirectory,[Parameter(Mandatory=$true)][string]$Workspace)
    $stagingBase=Join-Path (Join-Path $Workspace 'Tools\RpgResponseBudgetV016') 'Staging'
    [void](Assert-BaselineDemoNoReparsePoints -Path $stagingBase -AllowMissingTail)
    $stagingDirectory=Join-Path $stagingBase ([string]$Transaction.InstallId)
    [void](Assert-BaselineDemoNoReparsePoints -Path $stagingDirectory -AllowMissingTail)
    $actions=New-Object System.Collections.ArrayList
    foreach($item in @($Transaction.Files)){
        $relative=[string]$item.RelativePath
        $target=Get-BaselineDemoContainedPath -Root $Workspace -RelativePath $relative -Label 'Rollback target' -AllowMissingTail
        $restoreTemp=$target+'.restore-'+[string]$Transaction.InstallId
        $replaceBackup=$target+'.rollback-replacement-backup-'+[string]$Transaction.InstallId
        [void](Assert-BaselineDemoNoReparsePoints -Path $restoreTemp -AllowMissingTail)
        [void](Assert-BaselineDemoNoReparsePoints -Path $replaceBackup -AllowMissingTail)
        $backup=$null
        if([bool]$item.ExistedBefore){
            $backup=Get-BaselineDemoContainedPath -Root $TransactionDirectory -RelativePath ('original/'+$relative) -Label 'Rollback original backup'
            if(-not [System.IO.File]::Exists($backup)){throw ('Original backup is missing: '+$relative)}
            $backupInfo=Get-Item -LiteralPath $backup -Force
            if(($backupInfo.Attributes -band [System.IO.FileAttributes]::Directory) -ne 0 -or
               [Int64]$backupInfo.Length -ne [Int64]$item.OriginalBytes -or
               (Get-BaselineDemoHash -Path $backup) -cne ([string]$item.OriginalSha256).ToLowerInvariant()){
                throw ('Original backup bytes or hash do not match the transaction: '+$relative)
            }
        }else{
            $unexpectedBackup=Get-BaselineDemoContainedPath -Root $TransactionDirectory -RelativePath ('original/'+$relative) -Label 'Unexpected backup path' -AllowMissingTail
            if([System.IO.File]::Exists($unexpectedBackup)){throw ('Unexpected backup exists for a file absent before install: '+$relative)}
        }
        $exists=[System.IO.File]::Exists($target)
        $currentHash=''
        $currentBytes=[Int64]-1
        if($exists){
            $targetInfo=Get-Item -LiteralPath $target -Force
            if(($targetInfo.Attributes -band [System.IO.FileAttributes]::Directory) -ne 0){throw ('Rollback target is not a file: '+$relative)}
            $currentHash=Get-BaselineDemoHash -Path $target
            $currentBytes=[Int64]$targetInfo.Length
        }
        if([bool]$item.ExistedBefore){
            if($exists -and $currentHash -ceq ([string]$item.OriginalSha256).ToLowerInvariant() -and $currentBytes -eq [Int64]$item.OriginalBytes){
                $action='Unchanged'
            }elseif($exists -and $currentHash -ceq ([string]$item.InstalledSha256).ToLowerInvariant() -and $currentBytes -eq [Int64]$item.InstalledBytes){
                $action='Restore'
            }else{throw ('Rollback found an unrecognized target state before changing any target: '+$relative)}
        }else{
            if(-not $exists){$action='AlreadyMissing'}
            elseif($currentHash -ceq ([string]$item.InstalledSha256).ToLowerInvariant() -and $currentBytes -eq [Int64]$item.InstalledBytes){$action='Remove'}
            else{throw ('Rollback found an unrecognized newly introduced target state: '+$relative)}
        }
        if([System.IO.File]::Exists($restoreTemp)){
            if(-not [bool]$item.ExistedBefore -or (Get-BaselineDemoHash -Path $restoreTemp) -cne ([string]$item.OriginalSha256).ToLowerInvariant()){
                throw ('Recovery restore staging file is unexpected or corrupt: '+$relative)
            }
        }
        if([System.IO.File]::Exists($replaceBackup)){
            if(-not [bool]$item.ExistedBefore -or (Get-BaselineDemoHash -Path $replaceBackup) -cne ([string]$item.InstalledSha256).ToLowerInvariant()){
                throw ('Recovery replacement backup is unexpected or corrupt: '+$relative)
            }
        }
        [void]$actions.Add([pscustomobject]@{Action=$action;Item=$item;Target=$target;Backup=$backup;CurrentHash=$currentHash;RestoreTemp=$restoreTemp;ReplaceBackup=$replaceBackup})
    }
    if([string]$Transaction.Status -eq 'Prepared'){
        foreach($action in $actions){
            if(([bool]$action.Item.ExistedBefore -and $action.Action -ne 'Unchanged') -or (-not [bool]$action.Item.ExistedBefore -and $action.Action -ne 'AlreadyMissing')){
                throw 'Prepared transaction contains a target mutation; refusing an unexpected pre-install state.'
            }
        }
    }
    return @($actions.ToArray())
}

$workspace=[System.IO.Path]::GetFullPath($WorkspaceRoot)
[void](Assert-BaselineDemoNoReparsePoints -Path $workspace)
if(-not [System.IO.Directory]::Exists($workspace)){throw 'Workspace root does not exist.'}
if(-not [string]::IsNullOrWhiteSpace($InstallId) -and $InstallId -notmatch '^[0-9a-fA-F]{32}$'){throw 'InstallId format is invalid.'}
$backupRoot=Join-Path $workspace 'Tools\RpgResponseBudgetV016\Backups'
$stagingBase=Join-Path $workspace 'Tools\RpgResponseBudgetV016\Staging'
[void](Assert-BaselineDemoNoReparsePoints -Path $backupRoot -AllowMissingTail)
if(-not [System.IO.Directory]::Exists($backupRoot)){throw 'No Baseline demo backup folder exists.'}

# Reconcile Preparing records before transaction discovery. A Preparing marker
# is written atomically before either per-install directory exists. If the
# transaction.json file is absent, targets cannot have been replaced; remove
# only the exact workspace-derived backup/staging trees, then remove the marker.
$preparationRecoveryCount=0
$reconciledPreparationIds=New-Object System.Collections.ArrayList
$knownOrphanIds=New-Object System.Collections.ArrayList
[void](Assert-BaselineDemoNoReparsePoints -Path $backupRoot)
foreach($rootItem in @(Get-ChildItem -LiteralPath $backupRoot -Force)){
    if(($rootItem.Attributes -band [System.IO.FileAttributes]::Directory) -ne 0){continue}
    $rootItemPath=[System.IO.Path]::GetFullPath($rootItem.FullName)
    [void](Assert-BaselineDemoNoReparsePoints -Path $rootItemPath)
    if([string]$rootItem.Name -cmatch '^\.preparing-[0-9a-fA-F]{32}\.json\.tmp-[0-9a-fA-F]{32}$'){
        # Atomic-write temporary files are created before the marker is
        # published. No per-install directories exist yet, so they are inert.
        Remove-BaselineDemoFileSafe -Path $rootItemPath
        $preparationRecoveryCount++
        continue
    }
    if([string]$rootItem.Name -cmatch '^\.preparing-([0-9a-fA-F]{32})\.json$'){
        $markerInstallId=[string]$Matches[1]
        $preparationPath=$rootItemPath
        try{
            $preparation=Read-BaselineDemoJsonSafe -Path $preparationPath
            Assert-BaselineDemoPreparation -Preparation $preparation -PreparationPath $preparationPath -Workspace $workspace
        }catch{
            # A damaged marker is not authority to delete retained data. Keep
            # it visible for manual inspection, but do not let it block a
            # separately identified valid transaction.
            Write-Warning ('Unverified preparation marker retained and skipped: '+$rootItem.Name+' | '+$_.Exception.Message)
            [void]$knownOrphanIds.Add($markerInstallId)
            continue
        }
        $preparationId=[string]$preparation.InstallId
        $preparationDirectory=Join-Path $backupRoot $preparationId
        $preparationStage=Join-Path $stagingBase $preparationId
        $preparationHadDurableTransaction=$false
        [void](Assert-BaselineDemoNoReparsePoints -Path $preparationDirectory -AllowMissingTail)
        [void](Assert-BaselineDemoNoReparsePoints -Path $preparationStage -AllowMissingTail)
        if([System.IO.File]::Exists($preparationDirectory)){throw 'Preparation backup path is a file, not a directory.'}
        if([System.IO.Directory]::Exists($preparationDirectory)){
            $preparedTransactionPath=Get-BaselineDemoContainedPath -Root $preparationDirectory -RelativePath 'transaction.json' -Label 'Prepared transaction record' -AllowMissingTail
            if([System.IO.Directory]::Exists($preparedTransactionPath)){throw 'Preparation transaction.json path is a directory; refusing to reconcile it.'}
            if([System.IO.File]::Exists($preparedTransactionPath)){
                $preparedTransaction=Read-BaselineDemoJsonSafe -Path $preparedTransactionPath
                Assert-BaselineDemoTransaction -Transaction $preparedTransaction -TransactionDirectory $preparationDirectory -Workspace $workspace -RequestedInstallId $preparationId
                if([string]$preparedTransaction.SourceCommit -cne [string]$preparation.SourceCommit -or
                   [string]$preparedTransaction.PackageManifestSha256 -cne [string]$preparation.PackageManifestSha256 -or
                   [string]$preparedTransaction.FilesystemHelperSha256 -cne [string]$preparation.FilesystemHelperSha256){
                    throw 'Prepared transaction identity does not match its preceding Preparing marker.'
                }
                $preparationHadDurableTransaction=$true
            }else{
                Remove-BaselineDemoDirectoryTreeSafe -Path $preparationDirectory
                if([System.IO.Directory]::Exists($preparationStage)){Remove-BaselineDemoDirectoryTreeSafe -Path $preparationStage}
            }
        }elseif([System.IO.Directory]::Exists($preparationStage)){
            Remove-BaselineDemoDirectoryTreeSafe -Path $preparationStage
        }
        Remove-BaselineDemoFileSafe -Path $preparationPath
        $preparationRecoveryCount++
        if(-not $preparationHadDurableTransaction){
            [void]$reconciledPreparationIds.Add($preparationId)
        }
        Write-Host ('Reconciled interrupted V016 preparation. InstallId: '+$preparationId) -ForegroundColor Yellow
        continue
    }
    throw ('Unexpected non-directory entry in backup root: '+$rootItem.Name)
}

[void](Assert-BaselineDemoNoReparsePoints -Path $backupRoot -AllowMissingTail)
if(-not [System.IO.Directory]::Exists($backupRoot)){throw 'No Baseline demo backup folder exists.'}

# Discovery validates each durable transaction. An unmarked directory without
# transaction.json is retained as an orphan for manual inspection, but it does
# not prevent selection or rollback of a separate valid transaction.
$transactions=New-Object System.Collections.ArrayList
$orphanDirectories=New-Object System.Collections.ArrayList
[void](Assert-BaselineDemoNoReparsePoints -Path $backupRoot)
foreach($directoryItem in @(Get-ChildItem -LiteralPath $backupRoot -Force)){
    $directoryPath=[System.IO.Path]::GetFullPath($directoryItem.FullName)
    [void](Assert-BaselineDemoNoReparsePoints -Path $directoryPath)
    if(($directoryItem.Attributes -band [System.IO.FileAttributes]::Directory) -eq 0){
        if([string]$directoryItem.Name -cmatch '^\.preparing-[0-9a-fA-F]{32}\.json$' -or [string]$directoryItem.Name -cmatch '^\.preparing-[0-9a-fA-F]{32}\.json\.tmp-[0-9a-fA-F]{32}$'){continue}
        throw ('Unexpected non-directory entry in backup root: '+$directoryItem.Name)
    }
    if([string]$directoryItem.Name -notmatch '^[0-9a-fA-F]{32}$'){throw ('Unrecognized transaction directory name: '+$directoryItem.Name)}
    $transactionPath=Get-BaselineDemoContainedPath -Root $directoryPath -RelativePath 'transaction.json' -Label 'Transaction record' -AllowMissingTail
    if(-not [System.IO.File]::Exists($transactionPath)){
        [void]$orphanDirectories.Add([string]$directoryItem.Name)
        Write-Warning ('Unmarked backup orphan retained and skipped; it cannot block a separately identified transaction: '+$directoryItem.Name)
        continue
    }
    $tx=Read-BaselineDemoJsonSafe -Path $transactionPath
    Assert-BaselineDemoTransaction -Transaction $tx -TransactionDirectory $directoryPath -Workspace $workspace -RequestedInstallId ''
    [void]$transactions.Add([pscustomobject]@{Directory=$directoryPath;Path=$transactionPath;Info=$tx})
}
if(-not [string]::IsNullOrWhiteSpace($InstallId) -and $reconciledPreparationIds -contains $InstallId){
    Write-Host ('Requested interrupted preparation artifacts reconciled; no durable transaction remains for InstallId: '+$InstallId) -ForegroundColor Yellow
    return
}
if($transactions.Count -lt 1){
    if(-not [string]::IsNullOrWhiteSpace($InstallId)){
        if($orphanDirectories -contains $InstallId -or $knownOrphanIds -contains $InstallId){
            throw 'The requested InstallId has no verifiable durable transaction record; its orphaned data was retained.'
        }
        throw 'The explicitly requested transaction is missing or ambiguous.'
    }
    if($preparationRecoveryCount -gt 0){
        Write-Host 'Interrupted preparation artifacts reconciled; no durable install transaction remains.' -ForegroundColor Yellow
        return
    }
    if($orphanDirectories.Count -gt 0){throw 'No durable transaction is available; unmarked orphan directories were retained for manual inspection.'}
    throw 'No Baseline demo transaction is available.'
}

$selected=$null
if(-not [string]::IsNullOrWhiteSpace($InstallId)){
    $matches=@($transactions|Where-Object{[string]$_.Info.InstallId -ceq $InstallId})
    if($matches.Count -ne 1){
        if($orphanDirectories -contains $InstallId -or $knownOrphanIds -contains $InstallId){
            throw 'The requested InstallId has no verifiable durable transaction record; its orphaned data was retained.'
        }
        throw 'The explicitly requested transaction is missing or ambiguous.'
    }
    $selected=$matches[0]
}else{
    $unresolved=@($transactions|Where-Object{[string]$_.Info.Status -cin @('Prepared','Installing','RollingBack')})
    if($unresolved.Count -gt 1){throw 'More than one unresolved transaction exists; specify an explicit InstallId.'}
    if($unresolved.Count -eq 1){$selected=$unresolved[0]}
    else{
        $ordered=@($transactions|Sort-Object{[DateTimeOffset]::Parse([string]$_.Info.PreparedAtUtc,[Globalization.CultureInfo]::InvariantCulture)} -Descending)
        $selected=$ordered[0]
        if([string]$selected.Info.Status -eq 'RolledBack'){
            Write-Host ('Already rolled back; no files changed. InstallId: '+[string]$selected.Info.InstallId) -ForegroundColor Green
            return
        }
        if([string]$selected.Info.Status -ne 'Installed'){throw 'Latest transaction is not in a recoverable state; refusing to select an older transaction.'}
    }
}
$tx=$selected.Info
if([string]$tx.Status -eq 'RolledBack'){
    Write-Host ('Already rolled back; no files changed. InstallId: '+[string]$tx.InstallId) -ForegroundColor Green
    return
}

# Validate every selected backup and all eight target states before the first write.
$actions=@(Get-BaselineDemoValidatedActions -Transaction $tx -TransactionDirectory $selected.Directory -Workspace $workspace)
if([string]$tx.Status -eq 'Installed' -and @($tx.Files|Where-Object{[string]$_.InstallProgress -ne 'Installed'}).Count -ne 0){throw 'Installed transaction has incomplete per-file installation progress.'}
if([string]$tx.Status -eq 'Prepared' -and @($tx.Files|Where-Object{[string]$_.InstallProgress -ne 'Pending'}).Count -ne 0){throw 'Prepared transaction has non-pending per-file installation progress.'}

$tx.Status='RollingBack'
if([string]::IsNullOrWhiteSpace([string]$tx.RollingBackAtUtc)){$tx.RollingBackAtUtc=[DateTime]::UtcNow.ToString('o')}
$transactionPath=$selected.Path
Write-BaselineDemoJsonAtomic -Path $transactionPath -Value $tx

for($index=0;$index -lt $actions.Count;$index++){
    $action=$actions[$index]
    $item=$action.Item
    $relative=[string]$item.RelativePath
    $target=Get-BaselineDemoContainedPath -Root $workspace -RelativePath $relative -Label 'Rollback target' -AllowMissingTail
    $parent=Split-Path -Parent $target
    [void](Assert-BaselineDemoNoReparsePoints -Path $parent)
    switch($action.Action){
        'Unchanged' {
            if([System.IO.File]::Exists($action.ReplaceBackup)){
                if((Get-BaselineDemoHash -Path $action.ReplaceBackup) -cne ([string]$item.InstalledSha256).ToLowerInvariant()){throw ('Stale replacement backup has unexpected bytes: '+$relative)}
                Remove-BaselineDemoFileSafe -Path $action.ReplaceBackup
            }
            $item.RollbackProgress='Unchanged'
        }
        'AlreadyMissing' {$item.RollbackProgress='Removed'}
        'Restore' {
            $backup=Get-BaselineDemoContainedPath -Root $selected.Directory -RelativePath ('original/'+$relative) -Label 'Rollback backup'
            [void](Assert-BaselineDemoNoReparsePoints -Path $backup)
            if((Get-BaselineDemoHash -Path $target) -cne ([string]$item.InstalledSha256).ToLowerInvariant()){throw ('Rollback target changed after preflight: '+$relative)}
            if((Get-BaselineDemoHash -Path $backup) -cne ([string]$item.OriginalSha256).ToLowerInvariant()){throw ('Rollback backup changed after preflight: '+$relative)}
            $restoreTemp=$action.RestoreTemp
            if([System.IO.File]::Exists($restoreTemp)){
                if((Get-BaselineDemoHash -Path $restoreTemp) -cne ([string]$item.OriginalSha256).ToLowerInvariant()){throw ('Restore staging file changed after preflight: '+$relative)}
            }else{
                Copy-BaselineDemoFileSafe -Source $backup -Destination $restoreTemp
            }
            if((Get-BaselineDemoHash -Path $restoreTemp) -cne ([string]$item.OriginalSha256).ToLowerInvariant()){throw ('Restore staging hash mismatch: '+$relative)}
            if([System.IO.File]::Exists($action.ReplaceBackup)){
                if((Get-BaselineDemoHash -Path $action.ReplaceBackup) -cne ([string]$item.InstalledSha256).ToLowerInvariant()){throw ('Rollback replacement backup changed after preflight: '+$relative)}
                Remove-BaselineDemoFileSafe -Path $action.ReplaceBackup
            }
            [void](Assert-BaselineDemoNoReparsePoints -Path $target)
            [void](Assert-BaselineDemoNoReparsePoints -Path $restoreTemp)
            [void](Assert-BaselineDemoNoReparsePoints -Path $action.ReplaceBackup -AllowMissingTail)
            [System.IO.File]::Replace($restoreTemp,$target,$action.ReplaceBackup,$true)
            if((Get-BaselineDemoHash -Path $target) -cne ([string]$item.OriginalSha256).ToLowerInvariant()){throw ('Restored file hash mismatch: '+$relative)}
            if((Get-BaselineDemoHash -Path $action.ReplaceBackup) -cne ([string]$item.InstalledSha256).ToLowerInvariant()){throw ('Rollback replacement backup has an unexpected hash: '+$relative)}
            Remove-BaselineDemoFileSafe -Path $action.ReplaceBackup
            $item.RollbackProgress='Restored'
        }
        'Remove' {
            if((Get-BaselineDemoHash -Path $target) -cne ([string]$item.InstalledSha256).ToLowerInvariant()){throw ('New file changed after rollback preflight: '+$relative)}
            Remove-BaselineDemoFileSafe -Path $target
            $item.RollbackProgress='Removed'
        }
        default {throw ('Unexpected rollback action: '+[string]$action.Action)}
    }
    Write-BaselineDemoJsonAtomic -Path $transactionPath -Value $tx
}
$tx.Status='RolledBack'
$tx.RolledBackAtUtc=[DateTime]::UtcNow.ToString('o')
Write-BaselineDemoJsonAtomic -Path $transactionPath -Value $tx
$stagingPath=Join-Path (Join-Path $workspace 'Tools\RpgResponseBudgetV016\Staging') ([string]$tx.InstallId)
[void](Assert-BaselineDemoNoReparsePoints -Path $stagingPath -AllowMissingTail)
if([System.IO.Directory]::Exists($stagingPath)){Remove-BaselineDemoDirectoryTreeSafe -Path $stagingPath}
Write-Host ('Qwen3.6 RPG response budget recovery complete. InstallId: '+[string]$tx.InstallId) -ForegroundColor Green
Write-Host 'Original backups and transaction record retained for audit.' -ForegroundColor DarkGray
