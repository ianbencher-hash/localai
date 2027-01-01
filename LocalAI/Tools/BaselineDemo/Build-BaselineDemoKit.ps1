[CmdletBinding()]
param(
    [string]$WorkspaceRoot=$PWD.Path,
    [string]$OutputDirectory=(Join-Path $env:RUNNER_TEMP 'Baseline_Qwen_RPG_Demo_Kit_v0.1.4')
)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'

function Assert-BaselineDemoBootstrapPath {
    param([string]$Path)
    $full=[System.IO.Path]::GetFullPath($Path)
    $volumeRoot=[System.IO.Path]::GetPathRoot($full)
    if([string]::IsNullOrWhiteSpace($volumeRoot)){throw 'Builder bootstrap path has no filesystem root.'}
    $current=$volumeRoot
    if(([System.IO.File]::GetAttributes($current) -band [System.IO.FileAttributes]::ReparsePoint) -ne 0){throw 'Builder bootstrap root is a reparse point.'}
    foreach($part in @($full.Substring($volumeRoot.Length).Split([char[]]@([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar),[System.StringSplitOptions]::RemoveEmptyEntries))){
        $current=Join-Path $current $part
        $attributes=[System.IO.File]::GetAttributes($current)
        if(($attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0){throw ('Builder rejected reparse-point component: '+$current)}
    }
}
$scriptDirectory=[System.IO.Path]::GetFullPath($PSScriptRoot)
[void](Assert-BaselineDemoBootstrapPath -Path $scriptDirectory)
$guardPath=Join-Path $scriptDirectory 'BaselineDemoFilesystem.ps1'
[void](Assert-BaselineDemoBootstrapPath -Path $guardPath)
. $guardPath
[void](Assert-BaselineDemoNoReparsePoints -Path $guardPath)

$workspace=[System.IO.Path]::GetFullPath($WorkspaceRoot)
$output=[System.IO.Path]::GetFullPath($OutputDirectory)
[void](Assert-BaselineDemoNoReparsePoints -Path $workspace)
if(-not [System.IO.Directory]::Exists($workspace)){throw 'Workspace root does not exist.'}
[void](Assert-BaselineDemoNoReparsePoints -Path $output -AllowMissingTail)
if([System.IO.Directory]::Exists($output)){Remove-BaselineDemoDirectoryTreeSafe -Path $output}
[void](Ensure-BaselineDemoDirectory -Path $output)

$sourceCommit=(git -C $workspace rev-parse HEAD).Trim().ToLowerInvariant()
if($LASTEXITCODE -ne 0 -or $sourceCommit -notmatch '^[0-9a-f]{40}$'){throw 'Could not resolve exact repository source commit.'}
$expectedCommit=[string]$env:SOURCE_COMMIT_SHA
if([string]::IsNullOrWhiteSpace($expectedCommit)){$expectedCommit=[string]$env:GITHUB_SHA}
if(-not [string]::IsNullOrWhiteSpace($expectedCommit) -and $expectedCommit -match '^[0-9a-fA-F]{40}$' -and $sourceCommit -cne $expectedCommit.ToLowerInvariant()){
    throw 'Checked-out source commit does not match the workflow head.'
}
$expectedPaths=@($script:BaselineDemoPayloadPaths)
$payloadEntries=New-Object System.Collections.ArrayList
$payloadRoot=Join-Path $output 'payload'
[void](Ensure-BaselineDemoDirectory -Path $payloadRoot)
foreach($relative in $expectedPaths){
    $source=Get-BaselineDemoContainedPath -Root (Join-Path $workspace 'LocalAI') -RelativePath $relative -Label 'Builder source'
    if(-not [System.IO.File]::Exists($source)){throw ('Required package source is missing: '+$source)}
    $gitPath='LocalAI/'+$relative
    $sourceCommitBlob=(git -C $workspace rev-parse ($sourceCommit+':'+$gitPath)).Trim().ToLowerInvariant()
    if($LASTEXITCODE -ne 0 -or $sourceCommitBlob -notmatch '^[0-9a-f]{40}$'){throw ('Could not resolve source-commit Git blob: '+$gitPath)}
    $worktreeBlob=Get-BaselineDemoGitBlobSha1 -Path $source
    if($worktreeBlob -cne $sourceCommitBlob){throw ('Worktree component differs from the exact source-commit Git blob: '+$gitPath)}
    $destination=Get-BaselineDemoContainedPath -Root $payloadRoot -RelativePath $relative -Label 'Builder output payload' -AllowMissingTail
    [void](Ensure-BaselineDemoDirectory -Path (Split-Path -Parent $destination))
    Copy-BaselineDemoFileSafe -Source $source -Destination $destination
    $info=Get-Item -LiteralPath $destination -Force
    $hash=Get-BaselineDemoHash -Path $destination
    [void]$payloadEntries.Add([pscustomobject]@{Path=$relative;Bytes=[Int64]$info.Length;Sha256=$hash;GitBlobSha=$worktreeBlob})
}
$helperSource=Get-BaselineDemoContainedPath -Root (Join-Path $workspace 'LocalAI') -RelativePath 'Tools/BaselineDemo/BaselineDemoFilesystem.ps1' -Label 'Shared guard source'
$helperDestination=Get-BaselineDemoContainedPath -Root $output -RelativePath 'BaselineDemoFilesystem.ps1' -Label 'Package shared guard' -AllowMissingTail
Copy-BaselineDemoFileSafe -Source $helperSource -Destination $helperDestination
$helperInfo=Get-Item -LiteralPath $helperDestination -Force
$helperHash=Get-BaselineDemoHash -Path $helperDestination

$packageVersion='0.1.4'
$manifest=[pscustomobject]@{
    PackageId='LOCALAI_BASELINE_QWEN_RPG_DEMO'
    PackageVersion=$packageVersion
    SchemaVersion=2
    SourceBranch='qwen-module-integrated-compat-2027-01-01'
    SourceCommit=$sourceCommit
    AcceptedQwenSourceCommit='0e7a6c3e71adb3b00257f99ff5cf581f9f872cde'
    ContextProfiles=@(4096,8192,16384,32768,65536)
    PayloadFiles=@($payloadEntries.ToArray())
    SupportFiles=@([pscustomobject]@{Path='BaselineDemoFilesystem.ps1';Bytes=[Int64]$helperInfo.Length;Sha256=$helperHash})
    Note='SHA-256 values prove byte consistency, not publisher authenticity. Transaction metadata is constrained to the exact thirteen-file allowlist. A same-user actor able to rewrite both transaction metadata and backups can recompute unkeyed hashes.'
}
$manifestPath=Get-BaselineDemoContainedPath -Root $output -RelativePath 'manifest.json' -Label 'Builder manifest' -AllowMissingTail
Write-BaselineDemoJsonAtomic -Path $manifestPath -Value $manifest

foreach($name in @('Install-BaselineDemo.ps1','Rollback-BaselineDemo.ps1','Install-BaselineDemo.bat','Rollback-BaselineDemo.bat','README_BaselineDemo.txt')){
    $source=Get-BaselineDemoContainedPath -Root (Join-Path $workspace 'LocalAI') -RelativePath ('Tools/BaselineDemo/'+$name) -Label 'Package tool source'
    $destination=Get-BaselineDemoContainedPath -Root $output -RelativePath $name -Label 'Package tool destination' -AllowMissingTail
    Copy-BaselineDemoFileSafe -Source $source -Destination $destination
}
$zipPath=$output+'.zip'
[void](Assert-BaselineDemoNoReparsePoints -Path $zipPath -AllowMissingTail)
if([System.IO.File]::Exists($zipPath)){Remove-BaselineDemoFileSafe -Path $zipPath}
Compress-Archive -Path (Join-Path $output '*') -DestinationPath $zipPath -CompressionLevel Optimal
[void](Assert-BaselineDemoNoReparsePoints -Path $zipPath)
$zipInfo=Get-Item -LiteralPath $zipPath
$zipHash=Get-BaselineDemoHash -Path $zipPath
$receipt=@(
    'PackageId: LOCALAI_BASELINE_QWEN_RPG_DEMO',
    ('PackageVersion: '+$packageVersion),
    ('SourceCommit: '+$sourceCommit),
    ('ZIPFile: '+$zipInfo.Name),
    ('ZIPBytes: '+$zipInfo.Length),
    ('ZIPSHA256: '+$zipHash),
    'PayloadFiles:'
)
foreach($entry in $payloadEntries){$receipt+=('- '+$entry.Path+' | Bytes='+$entry.Bytes+' | SHA256='+$entry.Sha256)}
$receipt+=('SupportFile: BaselineDemoFilesystem.ps1 | Bytes='+$helperInfo.Length+' | SHA256='+$helperHash)
$receiptPath=$zipPath+'.sha256.txt'
[System.IO.File]::WriteAllLines($receiptPath,$receipt,(New-Object System.Text.UTF8Encoding($false)))
[void](Assert-BaselineDemoNoReparsePoints -Path $receiptPath)
Write-Host ('BASELINE_DEMO_PACKAGE_BYTES: '+$zipInfo.Length)
Write-Host ('BASELINE_DEMO_PACKAGE_SHA256: '+$zipHash)
Write-Host ('BASELINE_DEMO_PACKAGE_FILES: '+$payloadEntries.Count)
Write-Host ('BASELINE_DEMO_SUPPORT_FILES: 1')
Write-Output $zipPath
