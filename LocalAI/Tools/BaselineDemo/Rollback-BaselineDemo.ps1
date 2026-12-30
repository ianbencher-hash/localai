[CmdletBinding()]
param(
    [string]$WorkspaceRoot='C:\LocalAI',
    [string]$InstallId=''
)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
function Get-BaselineDemoHash {
    param([string]$Path)
    (Get-FileHash -LiteralPath $Path -Algorithm SHA256 -ErrorAction Stop).Hash.ToLowerInvariant()
}
function Get-BaselineDemoContainedPath {
    param([string]$Root,[string]$RelativePath)
    if([string]::IsNullOrWhiteSpace($RelativePath) -or [System.IO.Path]::IsPathRooted($RelativePath) -or $RelativePath.Contains(':') -or $RelativePath -match '(^|[\\/])\.\.?([\\/]|$)'){throw 'Rollback manifest contains a non-canonical path.'}
    $full=[System.IO.Path]::GetFullPath((Join-Path $Root ($RelativePath -replace '/', [System.IO.Path]::DirectorySeparatorChar)))
    if(-not $full.StartsWith($Root.TrimEnd('\')+'\',[System.StringComparison]::OrdinalIgnoreCase)){throw 'Rollback path escaped its allowed root.'}
    return $full
}
function Write-BaselineDemoJsonAtomic {
    param([string]$Path,$Value)
    $temp=$Path+'.tmp-'+[Guid]::NewGuid().ToString('N')
    [System.IO.File]::WriteAllText($temp,(ConvertTo-Json -InputObject $Value -Depth 30),(New-Object System.Text.UTF8Encoding($false)))
    $replaceBackup=$Path+'.baseline-demo-replace-backup-'+[Guid]::NewGuid().ToString('N')
    [System.IO.File]::Replace($temp,$Path,$replaceBackup,$true)
    if(Test-Path -LiteralPath $replaceBackup -PathType Leaf){Remove-Item -LiteralPath $replaceBackup -Force}
}
$workspace=[System.IO.Path]::GetFullPath($WorkspaceRoot)
if(-not(Test-Path -LiteralPath $workspace -PathType Container)){throw 'Workspace root does not exist.'}
$backupRoot=Join-Path $workspace 'Tools\BaselineDemo\Backups'
if(-not(Test-Path -LiteralPath $backupRoot -PathType Container)){throw 'No Baseline RPG demo backup folder exists.'}
if([string]::IsNullOrWhiteSpace($InstallId)){
    $transactions=@(Get-ChildItem -LiteralPath $backupRoot -Directory|ForEach-Object{
        $p=Join-Path $_.FullName 'transaction.json'
        if(Test-Path -LiteralPath $p -PathType Leaf){[pscustomobject]@{Directory=$_.FullName;Path=$p;Info=(Get-Content -LiteralPath $p -Raw -Encoding UTF8|ConvertFrom-Json)}}
    }|Where-Object{$_.Info.Status -eq 'Installed'}|Sort-Object{$_.Info.InstalledAtUtc} -Descending)
    if($transactions.Count -lt 1){throw 'No installed Baseline RPG transaction is available to roll back.'}
    $selected=$transactions[0]
}else{
    if($InstallId -notmatch '^[0-9a-fA-F]{32}$'){throw 'InstallId format is invalid.'}
    $dir=Join-Path $backupRoot $InstallId
    $p=Join-Path $dir 'transaction.json'
    if(-not(Test-Path -LiteralPath $p -PathType Leaf)){throw 'The requested install transaction is missing.'}
    $selected=[pscustomobject]@{Directory=$dir;Path=$p;Info=(Get-Content -LiteralPath $p -Raw -Encoding UTF8|ConvertFrom-Json)}
}
$tx=$selected.Info
if([string]$tx.PackageId -cne 'LOCALAI_BASELINE_QWEN_RPG_DEMO' -or [string]$tx.WorkspaceRoot -ine $workspace){throw 'Rollback transaction does not belong to this Baseline demo workspace.'}
if([string]$tx.Status -eq 'RolledBack'){throw 'This install transaction has already been rolled back.'}
# Validate every current file before restoring any file. This makes rollback all-or-nothing with respect to user edits.
$actions=New-Object System.Collections.ArrayList
foreach($item in @($tx.Files)){
    $target=Get-BaselineDemoContainedPath -Root $workspace -RelativePath ([string]$item.RelativePath)
    $exists=Test-Path -LiteralPath $target -PathType Leaf
    if([bool]$item.ExistedBefore){
        $backup=Get-BaselineDemoContainedPath -Root $selected.Directory -RelativePath ('original/'+[string]$item.BackupRelativePath)
        if(-not(Test-Path -LiteralPath $backup -PathType Leaf) -or (Get-BaselineDemoHash -Path $backup) -cne [string]$item.OriginalSha256){throw ('Original backup is missing or corrupt: '+$item.RelativePath)}
        if(-not $exists){throw ('Rollback refused because an originally present file is missing: '+$item.RelativePath)}
        $current=Get-BaselineDemoHash -Path $target
        if($current -ceq [string]$item.OriginalSha256){[void]$actions.Add([pscustomobject]@{Action='AlreadyOriginal';Item=$item;Target=$target;Backup=$backup})}
        elseif($current -ceq [string]$item.InstalledSha256){[void]$actions.Add([pscustomobject]@{Action='Restore';Item=$item;Target=$target;Backup=$backup})}
        else{throw ('Rollback refused because a file changed after installation: '+$item.RelativePath)}
    }else{
        if(-not $exists){[void]$actions.Add([pscustomobject]@{Action='AlreadyMissing';Item=$item;Target=$target;Backup=$null})}
        else{
            $current=Get-BaselineDemoHash -Path $target
            if($current -cne [string]$item.InstalledSha256){throw ('Rollback refused because a new file changed after installation: '+$item.RelativePath)}
            [void]$actions.Add([pscustomobject]@{Action='Remove';Item=$item;Target=$target;Backup=$null})
        }
    }
}
foreach($action in $actions){
    switch($action.Action){
        'AlreadyOriginal' {continue}
        'AlreadyMissing' {continue}
        'Restore' {
            $temp=$action.Target+'.baseline-demo-restore-'+[Guid]::NewGuid().ToString('N')
            Copy-Item -LiteralPath $action.Backup -Destination $temp
            if((Get-BaselineDemoHash -Path $temp) -cne [string]$action.Item.OriginalSha256){throw ('Restore staging hash mismatch: '+$action.Item.RelativePath)}
            $replaceBackup=$action.Target+'.baseline-demo-replace-backup-'+[Guid]::NewGuid().ToString('N')
            [System.IO.File]::Replace($temp,$action.Target,$replaceBackup,$true)
            if((Get-BaselineDemoHash -Path $action.Target) -cne [string]$action.Item.OriginalSha256){throw ('Restored file hash mismatch: '+$action.Item.RelativePath)}
            if(Test-Path -LiteralPath $replaceBackup -PathType Leaf){Remove-Item -LiteralPath $replaceBackup -Force}
        }
        'Remove' {Remove-Item -LiteralPath $action.Target -Force;if(Test-Path -LiteralPath $action.Target){throw ('New file could not be removed: '+$action.Item.RelativePath)}}
    }
}
$tx.Status='RolledBack'
$tx.RolledBackAtUtc=[DateTime]::UtcNow.ToString('o')
Write-BaselineDemoJsonAtomic -Path $selected.Path -Value $tx
Write-Host ('Baseline Qwen RPG demo rolled back. InstallId: '+[string]$tx.InstallId) -ForegroundColor Green
