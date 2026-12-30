[CmdletBinding()]
param(
    [string]$WorkspaceRoot='C:\LocalAI',
    [string]$PackageRoot=$PSScriptRoot
)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'

function Get-BaselineDemoHash {
    param([Parameter(Mandatory=$true)][string]$Path)
    (Get-FileHash -LiteralPath $Path -Algorithm SHA256 -ErrorAction Stop).Hash.ToLowerInvariant()
}
function Write-BaselineDemoJsonAtomic {
    param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)]$Value)
    $parent=Split-Path -Parent $Path
    if(-not(Test-Path -LiteralPath $parent -PathType Container)){New-Item -ItemType Directory -Path $parent -Force|Out-Null}
    $temp=$Path+'.tmp-'+[Guid]::NewGuid().ToString('N')
    $json=ConvertTo-Json -InputObject $Value -Depth 30
    [System.IO.File]::WriteAllText($temp,$json,(New-Object System.Text.UTF8Encoding($false)))
    if(Test-Path -LiteralPath $Path -PathType Leaf){$replaceBackup=$Path+'.baseline-demo-replace-backup-'+[Guid]::NewGuid().ToString('N')
        [System.IO.File]::Replace($temp,$Path,$replaceBackup,$true)
        if(Test-Path -LiteralPath $replaceBackup -PathType Leaf){Remove-Item -LiteralPath $replaceBackup -Force}}
    else{[System.IO.File]::Move($temp,$Path)}
}
function Get-BaselineDemoContainedPath {
    param([string]$Root,[string]$RelativePath,[string]$Label)
    if([string]::IsNullOrWhiteSpace($RelativePath) -or [System.IO.Path]::IsPathRooted($RelativePath) -or $RelativePath.Contains(':') -or $RelativePath -match '(^|[\\/])\.\.?([\\/]|$)'){
        throw ($Label+' contains a rooted, traversing or non-canonical path.')
    }
    $full=[System.IO.Path]::GetFullPath((Join-Path $Root ($RelativePath -replace '/', [System.IO.Path]::DirectorySeparatorChar)))
    $prefix=$Root.TrimEnd('\')+'\'
    if(-not $full.StartsWith($prefix,[System.StringComparison]::OrdinalIgnoreCase)){throw ($Label+' escaped its allowed root.')}
    return $full
}
function Restore-BaselineDemoTransaction {
    param([string]$Root,[string]$TransactionDirectory,[string]$TransactionPath)
    $tx=Get-Content -LiteralPath $TransactionPath -Raw -Encoding UTF8|ConvertFrom-Json
    foreach($item in @($tx.Files)){
        $target=Get-BaselineDemoContainedPath -Root $Root -RelativePath ([string]$item.RelativePath) -Label 'Rollback target'
        $currentExists=Test-Path -LiteralPath $target -PathType Leaf
        if([bool]$item.ExistedBefore){
            $backup=Get-BaselineDemoContainedPath -Root $TransactionDirectory -RelativePath ('original/'+[string]$item.BackupRelativePath) -Label 'Rollback backup'
            if(-not(Test-Path -LiteralPath $backup -PathType Leaf)){throw ('Original backup is missing: '+$item.RelativePath)}
            if((Get-BaselineDemoHash -Path $backup) -cne [string]$item.OriginalSha256){throw ('Original backup hash mismatch: '+$item.RelativePath)}
            if($currentExists){
                $currentHash=Get-BaselineDemoHash -Path $target
                if($currentHash -ceq [string]$item.OriginalSha256){continue}
                if($currentHash -cne [string]$item.InstalledSha256){throw ('Rollback refused because the installed file changed after installation: '+$item.RelativePath)}
            }else{
                throw ('Rollback refused because an originally existing file is now missing: '+$item.RelativePath)
            }
            $restoreTemp=$target+'.restore-'+[Guid]::NewGuid().ToString('N')
            Copy-Item -LiteralPath $backup -Destination $restoreTemp
            if((Get-BaselineDemoHash -Path $restoreTemp) -cne [string]$item.OriginalSha256){throw ('Restored staging copy failed its hash: '+$item.RelativePath)}
            $replaceBackup=$target+'.baseline-demo-replace-backup-'+[Guid]::NewGuid().ToString('N')
            [System.IO.File]::Replace($restoreTemp,$target,$replaceBackup,$true)
            if((Get-BaselineDemoHash -Path $target) -cne [string]$item.OriginalSha256){throw ('Rollback verification failed: '+$item.RelativePath)}
            if(Test-Path -LiteralPath $replaceBackup -PathType Leaf){Remove-Item -LiteralPath $replaceBackup -Force}
        }else{
            if(-not $currentExists){continue}
            $currentHash=Get-BaselineDemoHash -Path $target
            if($currentHash -cne [string]$item.InstalledSha256){throw ('Rollback refused because a new file changed after installation: '+$item.RelativePath)}
            Remove-Item -LiteralPath $target -Force
            if(Test-Path -LiteralPath $target){throw ('Newly introduced file could not be removed: '+$item.RelativePath)}
        }
    }
    $tx.Status='RolledBack'
    $tx.RolledBackAtUtc=[DateTime]::UtcNow.ToString('o')
    Write-BaselineDemoJsonAtomic -Path $TransactionPath -Value $tx
}

$workspace=[System.IO.Path]::GetFullPath($WorkspaceRoot)
$package=[System.IO.Path]::GetFullPath($PackageRoot)
if(-not(Test-Path -LiteralPath $workspace -PathType Container)){throw ('Workspace root does not exist: '+$workspace)}
$workspaceItem=Get-Item -LiteralPath $workspace -Force
if(($workspaceItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0){throw 'Workspace root must not be a reparse point.'}
if(-not(Test-Path -LiteralPath $package -PathType Container)){throw ('Package root does not exist: '+$package)}
$manifestPath=Join-Path $package 'manifest.json'
if(-not(Test-Path -LiteralPath $manifestPath -PathType Leaf)){throw 'Package manifest.json is missing.'}
$manifest=Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8|ConvertFrom-Json
if([int]$manifest.SchemaVersion -ne 1 -or [string]$manifest.PackageId -cne 'LOCALAI_BASELINE_QWEN_RPG_DEMO' -or [string]$manifest.PackageVersion -cne '0.1.0'){throw 'Baseline demo package identity, version or schema mismatch.'}
$expectedPaths=@(
    'Launcher/Modules/Qwen35Inference/RustingStrataLifecycle.ps1',
    'Launcher/Modules/Qwen35Inference/Qwen36BaselineConversationStore.ps1',
    'Launcher/Modules/Qwen35Inference/Qwen36BaselineChat.ps1',
    'Launcher/Modules/Qwen35Inference/Qwen36BaselineCampaignStore.ps1',
    'Launcher/Modules/Qwen35Inference/Qwen36BaselineRpg.ps1',
    'Launcher/Modules/Qwen35Inference/run.ps1',
    'Launcher/Modules/Qwen35Inference/module.json'
)
$entries=@($manifest.PayloadFiles)
$manifestPaths=@($entries|ForEach-Object{[string]$_.Path})
if($entries.Count -ne $expectedPaths.Count -or @($manifestPaths|Select-Object -Unique).Count -ne $expectedPaths.Count){throw 'Baseline demo package must contain exactly seven unique allowlisted module files.'}
foreach($expected in $expectedPaths){if($manifestPaths -cnotcontains $expected){throw ('Baseline package omitted an allowlisted file: '+$expected)}}
foreach($entry in $entries){
    $relative=[string]$entry.Path
    if($relative -notin $expectedPaths){throw ('Package contains an unapproved payload path: '+$relative)}
    $payloadPath=Get-BaselineDemoContainedPath -Root (Join-Path $package 'payload') -RelativePath $relative -Label 'Package payload'
    if(-not(Test-Path -LiteralPath $payloadPath -PathType Leaf)){throw ('Package payload is missing: '+$relative)}
    $info=Get-Item -LiteralPath $payloadPath -Force
    if(($info.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0){throw ('Package payload cannot be a reparse point: '+$relative)}
    if([Int64]$info.Length -ne [Int64]$entry.Bytes -or (Get-BaselineDemoHash -Path $payloadPath) -cne ([string]$entry.Sha256).ToLowerInvariant()){throw ('Package payload integrity mismatch: '+$relative)}
}
# Verify all module-required dependencies after combining current files and the incoming payload.
$moduleEntry=$entries|Where-Object{$_.Path -eq 'Launcher/Modules/Qwen35Inference/module.json'}|Select-Object -First 1
$modulePayload=Get-BaselineDemoContainedPath -Root (Join-Path $package 'payload') -RelativePath ([string]$moduleEntry.Path) -Label 'Module manifest'
$module=Get-Content -LiteralPath $modulePayload -Raw -Encoding UTF8|ConvertFrom-Json
foreach($required in @($module.RequiredPaths)){
    $requiredPath=Get-BaselineDemoContainedPath -Root $workspace -RelativePath ([string]$required) -Label 'Module prerequisite'
    $relativeFromPackage=Join-Path (Join-Path $package 'payload') ([string]$required)
    if(-not(Test-Path -LiteralPath $requiredPath -PathType Leaf) -and -not(Test-Path -LiteralPath $relativeFromPackage -PathType Leaf)){
        throw ('Qwen module prerequisite is missing from both target and package: '+$required)
    }
}

$installId=[Guid]::NewGuid().ToString('N')
$transactionRoot=Join-Path $workspace 'Tools\BaselineDemo\Backups'
$transactionDirectory=Join-Path $transactionRoot $installId
$backupFiles=Join-Path $transactionDirectory 'original'
$stageRoot=Join-Path $workspace ('Tools\BaselineDemo\Staging\'+$installId)
New-Item -ItemType Directory -Path $backupFiles -Force|Out-Null
New-Item -ItemType Directory -Path $stageRoot -Force|Out-Null
$fileRecords=New-Object System.Collections.ArrayList
try{
    foreach($entry in $entries){
        $relative=[string]$entry.Path
        $target=Get-BaselineDemoContainedPath -Root $workspace -RelativePath $relative -Label 'Install target'
        $payloadPath=Get-BaselineDemoContainedPath -Root (Join-Path $package 'payload') -RelativePath $relative -Label 'Install payload'
        $parent=Split-Path -Parent $target
        if(-not(Test-Path -LiteralPath $parent -PathType Container)){New-Item -ItemType Directory -Path $parent -Force|Out-Null}
        $targetExists=Test-Path -LiteralPath $target -PathType Leaf
        $originalHash=''
        $backupRelative=$relative
        if($targetExists){
            $targetItem=Get-Item -LiteralPath $target -Force
            if(($targetItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0){throw ('Install target cannot be a reparse point: '+$relative)}
            $originalHash=Get-BaselineDemoHash -Path $target
            $backupPath=Get-BaselineDemoContainedPath -Root $backupFiles -RelativePath $backupRelative -Label 'Backup target'
            $backupParent=Split-Path -Parent $backupPath
            if(-not(Test-Path -LiteralPath $backupParent -PathType Container)){New-Item -ItemType Directory -Path $backupParent -Force|Out-Null}
            Copy-Item -LiteralPath $target -Destination $backupPath
            if((Get-BaselineDemoHash -Path $backupPath) -cne $originalHash){throw ('Backup verification failed: '+$relative)}
        }
        $stagePath=Get-BaselineDemoContainedPath -Root $stageRoot -RelativePath $relative -Label 'Staging target'
        $stageParent=Split-Path -Parent $stagePath
        if(-not(Test-Path -LiteralPath $stageParent -PathType Container)){New-Item -ItemType Directory -Path $stageParent -Force|Out-Null}
        Copy-Item -LiteralPath $payloadPath -Destination $stagePath
        if((Get-BaselineDemoHash -Path $stagePath) -cne ([string]$entry.Sha256).ToLowerInvariant()){throw ('Staged payload hash mismatch: '+$relative)}
        [void]$fileRecords.Add([pscustomobject]@{RelativePath=$relative;ExistedBefore=$targetExists;OriginalSha256=$originalHash;BackupRelativePath=$backupRelative;InstalledSha256=([string]$entry.Sha256).ToLowerInvariant();Bytes=[Int64]$entry.Bytes})
    }
    $transaction=[pscustomobject]@{
        SchemaVersion=1
        PackageId=[string]$manifest.PackageId
        InstallId=$installId
        SourceCommit=[string]$manifest.SourceCommit
        WorkspaceRoot=$workspace
        Status='Prepared'
        PreparedAtUtc=[DateTime]::UtcNow.ToString('o')
        InstalledAtUtc=''
        RolledBackAtUtc=''
        Files=@($fileRecords.ToArray())
    }
    $transactionPath=Join-Path $transactionDirectory 'transaction.json'
    Write-BaselineDemoJsonAtomic -Path $transactionPath -Value $transaction
    foreach($record in $transaction.Files){
        $relative=[string]$record.RelativePath
        $target=Get-BaselineDemoContainedPath -Root $workspace -RelativePath $relative -Label 'Install target'
        $stagePath=Get-BaselineDemoContainedPath -Root $stageRoot -RelativePath $relative -Label 'Staging target'
        if(Test-Path -LiteralPath $target -PathType Leaf){
            $temp=$target+'.baseline-demo-new-'+$installId
            Copy-Item -LiteralPath $stagePath -Destination $temp
            if((Get-BaselineDemoHash -Path $temp) -cne [string]$record.InstalledSha256){throw ('Final staging hash mismatch: '+$relative)}
            $replaceBackup=$target+'.baseline-demo-replace-backup-'+$installId
            [System.IO.File]::Replace($temp,$target,$replaceBackup,$true)
        }else{
            $temp=$target+'.baseline-demo-new-'+$installId
            Copy-Item -LiteralPath $stagePath -Destination $temp
            if((Get-BaselineDemoHash -Path $temp) -cne [string]$record.InstalledSha256){throw ('Final staging hash mismatch: '+$relative)}
            [System.IO.File]::Move($temp,$target)
        }
        if((Get-BaselineDemoHash -Path $target) -cne [string]$record.InstalledSha256){throw ('Installed file failed SHA-256 verification: '+$relative)}
        if(Test-Path -LiteralPath ($target+'.baseline-demo-replace-backup-'+$installId) -PathType Leaf){Remove-Item -LiteralPath ($target+'.baseline-demo-replace-backup-'+$installId) -Force}
    }
    foreach($required in @($module.RequiredPaths)){
        $requiredPath=Get-BaselineDemoContainedPath -Root $workspace -RelativePath ([string]$required) -Label 'Post-install module prerequisite'
        if(-not(Test-Path -LiteralPath $requiredPath -PathType Leaf)){throw ('Post-install Qwen module prerequisite missing: '+$required)}
    }
    $transaction.Status='Installed'
    $transaction.InstalledAtUtc=[DateTime]::UtcNow.ToString('o')
    Write-BaselineDemoJsonAtomic -Path $transactionPath -Value $transaction
    Write-Host ('Baseline Qwen RPG demo installed transactionally. InstallId: '+$installId) -ForegroundColor Green
    Write-Host ('Backup: '+$transactionDirectory) -ForegroundColor DarkGray
    Write-Output $installId
}catch{
    if(Test-Path -LiteralPath (Join-Path $transactionDirectory 'transaction.json') -PathType Leaf){
        try{Restore-BaselineDemoTransaction -Root $workspace -TransactionDirectory $transactionDirectory -TransactionPath (Join-Path $transactionDirectory 'transaction.json')}catch{Write-Warning ('Automatic rollback also failed: '+$_.Exception.Message)}
    }
    throw
}finally{
    if(Test-Path -LiteralPath $stageRoot -PathType Container){Remove-Item -LiteralPath $stageRoot -Recurse -Force -ErrorAction SilentlyContinue}
}
