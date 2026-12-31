[CmdletBinding()]
param(
    [string]$WorkspaceRoot=$PWD.Path,
    [string]$OutputDirectory=(Join-Path $env:RUNNER_TEMP 'RPG_Response_Budget_Qwen36_Kit_v0.1.6')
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
    $destination=Get-BaselineDemoContainedPath -Root $payloadRoot -RelativePath $relative -Label 'Builder output payload' -AllowMissingTail
    [void](Ensure-BaselineDemoDirectory -Path (Split-Path -Parent $destination))
    Copy-BaselineDemoFileSafe -Source $source -Destination $destination
    $info=Get-Item -LiteralPath $destination -Force
    $hash=Get-BaselineDemoHash -Path $destination
    [void]$payloadEntries.Add([pscustomobject]@{Path=$relative;Bytes=[Int64]$info.Length;Sha256=$hash})
}
$helperSource=Get-BaselineDemoContainedPath -Root (Join-Path $workspace 'LocalAI') -RelativePath 'Tools/RpgResponseBudgetV016/BaselineDemoFilesystem.ps1' -Label 'Shared guard source'
$helperDestination=Get-BaselineDemoContainedPath -Root $output -RelativePath 'BaselineDemoFilesystem.ps1' -Label 'Package shared guard' -AllowMissingTail
Copy-BaselineDemoFileSafe -Source $helperSource -Destination $helperDestination
$helperInfo=Get-Item -LiteralPath $helperDestination -Force
$helperHash=Get-BaselineDemoHash -Path $helperDestination
$supportEntries=New-Object System.Collections.ArrayList
[void]$supportEntries.Add([pscustomobject]@{Path='BaselineDemoFilesystem.ps1';Bytes=[Int64]$helperInfo.Length;Sha256=$helperHash})
foreach($support in @(
    [pscustomobject]@{Source='Tools/RpgResponseBudgetV016/evidence/KestrelClosedWorldFixture.v1.json';Path='evidence/KestrelClosedWorldFixture.v1.json'},
    [pscustomobject]@{Source='Tools/RpgResponseBudgetV016/evidence/KestrelEvaluationProtocol.v1.md';Path='evidence/KestrelEvaluationProtocol.v1.md'},
    [pscustomobject]@{Source='Tools/RpgResponseBudgetV016/evidence/KestrelEvaluationReportTemplate.v1.md';Path='evidence/KestrelEvaluationReportTemplate.v1.md'},
    [pscustomobject]@{Source='Tools/RpgResponseBudgetV016/evidence/V016EngineeringReviewContract.md';Path='evidence/V016EngineeringReviewContract.md'},
    [pscustomobject]@{Source='Tools/RpgResponseBudgetV016/evidence/KestrelOwnerPastedResponseTranscription.v1.txt';Path='evidence/KestrelOwnerPastedResponseTranscription.v1.txt'}
)){
    $supportSource=Get-BaselineDemoContainedPath -Root (Join-Path $workspace 'LocalAI') -RelativePath ([string]$support.Source) -Label 'Evidence support source'
    if(-not [System.IO.File]::Exists($supportSource)){throw ('Required v0.1.6 evidence support file is missing: '+$support.Source)}
    $supportDestination=Get-BaselineDemoContainedPath -Root $output -RelativePath ([string]$support.Path) -Label 'Evidence package destination' -AllowMissingTail
    Copy-BaselineDemoFileSafe -Source $supportSource -Destination $supportDestination
    $supportInfo=Get-Item -LiteralPath $supportDestination -Force
    [void]$supportEntries.Add([pscustomobject]@{Path=[string]$support.Path;Bytes=[Int64]$supportInfo.Length;Sha256=(Get-BaselineDemoHash -Path $supportDestination)})
}

$packageVersion='0.1.6'
$manifest=[pscustomobject]@{
    PackageId='LOCALAI_RPG_RESPONSE_BUDGET_QWEN36_V016'
    PackageVersion=$packageVersion
    SchemaVersion=1
    SourceBranch='rpg-demo-v0.1.5-interaction-fidelity-2026-12-30'
    SourceCommit=$sourceCommit
    AcceptedQwenSourceCommit='cd80101bcf431b4874c4c7ab9a7408eb96cd5fc1'
    ContextProfiles=@(4096,8192,16384,32768,65536,131072)
    PayloadFiles=@($payloadEntries.ToArray())
    SupportFiles=@($supportEntries.ToArray())
    Note='SHA-256 values prove byte consistency, not publisher authenticity. Transaction metadata is constrained to the exact eight-file allowlist. A same-user actor able to rewrite both transaction metadata and backups can recompute unkeyed hashes.'
}
$manifestPath=Get-BaselineDemoContainedPath -Root $output -RelativePath 'manifest.json' -Label 'Builder manifest' -AllowMissingTail
Write-BaselineDemoJsonAtomic -Path $manifestPath -Value $manifest

foreach($name in @('Install-BaselineDemo.ps1','Rollback-BaselineDemo.ps1','Install-BaselineDemo.bat','Rollback-BaselineDemo.bat','README_BaselineDemo.txt')){
    $source=Get-BaselineDemoContainedPath -Root (Join-Path $workspace 'LocalAI') -RelativePath ('Tools/RpgResponseBudgetV016/'+$name) -Label 'Package tool source'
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
    'PackageId: LOCALAI_RPG_RESPONSE_BUDGET_QWEN36_V016',
    ('PackageVersion: '+$packageVersion),
    ('SourceCommit: '+$sourceCommit),
    ('ZIPFile: '+$zipInfo.Name),
    ('ZIPBytes: '+$zipInfo.Length),
    ('ZIPSHA256: '+$zipHash),
    'PayloadFiles:'
)
foreach($entry in $payloadEntries){$receipt+=('- '+$entry.Path+' | Bytes='+$entry.Bytes+' | SHA256='+$entry.Sha256)}
foreach($supportEntry in $supportEntries){$receipt+=('- SupportFile: '+$supportEntry.Path+' | Bytes='+$supportEntry.Bytes+' | SHA256='+$supportEntry.Sha256)}
$receiptPath=$zipPath+'.sha256.txt'
[System.IO.File]::WriteAllLines($receiptPath,$receipt,(New-Object System.Text.UTF8Encoding($false)))
[void](Assert-BaselineDemoNoReparsePoints -Path $receiptPath)
Write-Host ('RPG_RESPONSE_BUDGET_PACKAGE_BYTES: '+$zipInfo.Length)
Write-Host ('RPG_RESPONSE_BUDGET_PACKAGE_SHA256: '+$zipHash)
Write-Host ('RPG_RESPONSE_BUDGET_PACKAGE_FILES: '+$payloadEntries.Count)
Write-Host ('RPG_RESPONSE_BUDGET_SUPPORT_FILES: '+$supportEntries.Count)
Write-Output $zipPath
