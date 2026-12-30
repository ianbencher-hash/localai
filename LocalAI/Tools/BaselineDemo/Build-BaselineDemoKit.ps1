[CmdletBinding()]
param(
    [string]$WorkspaceRoot=$PWD.Path,
    [string]$OutputDirectory=(Join-Path $env:RUNNER_TEMP 'Baseline_Qwen_RPG_Demo_Kit_v0.1.0')
)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$workspace=[System.IO.Path]::GetFullPath($WorkspaceRoot)
$output=[System.IO.Path]::GetFullPath($OutputDirectory)
if(Test-Path -LiteralPath $output){Remove-Item -LiteralPath $output -Recurse -Force}
$payloadRoot=Join-Path $output 'payload'
New-Item -ItemType Directory -Path $payloadRoot -Force|Out-Null
$sourceCommit=(git -C $workspace rev-parse HEAD).Trim().ToLowerInvariant()
if($LASTEXITCODE -ne 0 -or $sourceCommit -notmatch '^[0-9a-f]{40}$'){throw 'Could not resolve exact repository source commit.'}
$expectedCommit=[string]$env:GITHUB_SHA
if(-not [string]::IsNullOrWhiteSpace($expectedCommit) -and $expectedCommit -match '^[0-9a-fA-F]{40}$' -and $sourceCommit -cne $expectedCommit.ToLowerInvariant()){throw 'Checked-out source commit does not match the workflow head.'}
$relativePaths=@(
    'Launcher/Modules/Qwen35Inference/RustingStrataLifecycle.ps1',
    'Launcher/Modules/Qwen35Inference/Qwen36BaselineConversationStore.ps1',
    'Launcher/Modules/Qwen35Inference/Qwen36BaselineChat.ps1',
    'Launcher/Modules/Qwen35Inference/Qwen36BaselineCampaignStore.ps1',
    'Launcher/Modules/Qwen35Inference/Qwen36BaselineRpg.ps1',
    'Launcher/Modules/Qwen35Inference/run.ps1',
    'Launcher/Modules/Qwen35Inference/module.json'
)
$payloadEntries=New-Object System.Collections.ArrayList
foreach($relative in $relativePaths){
    $source=Join-Path (Join-Path $workspace 'LocalAI') $relative
    if(-not(Test-Path -LiteralPath $source -PathType Leaf)){throw ('Required package source is missing: '+$source)}
    $destination=Join-Path $payloadRoot $relative
    $parent=Split-Path -Parent $destination
    if(-not(Test-Path -LiteralPath $parent -PathType Container)){New-Item -ItemType Directory -Path $parent -Force|Out-Null}
    Copy-Item -LiteralPath $source -Destination $destination
    $info=Get-Item -LiteralPath $destination
    $hash=(Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash.ToLowerInvariant()
    [void]$payloadEntries.Add([pscustomobject]@{Path=$relative.Replace('\','/');Bytes=[Int64]$info.Length;Sha256=$hash})
}
$packageVersion='0.1.0'
$manifest=[pscustomobject]@{
    PackageId='LOCALAI_BASELINE_QWEN_RPG_DEMO'
    PackageVersion=$packageVersion
    SchemaVersion=1
    SourceBranch='baseline-qwen-chat-rpg-2026-12-29'
    SourceCommit=$sourceCommit
    AcceptedQwenSourceCommit='0e7a6c3e71adb3b00257f99ff5cf581f9f872cde'
    ContextProfiles=@(4096,8192,16384,32768,65536)
    PayloadFiles=@($payloadEntries.ToArray())
    Note='Payload hashes prove package byte integrity, not publisher authenticity. Keep the external CI artifact digest with the package.'
}
$manifestPath=Join-Path $output 'manifest.json'
$manifest|ConvertTo-Json -Depth 12|Set-Content -LiteralPath $manifestPath -Encoding UTF8
Copy-Item -LiteralPath (Join-Path $workspace 'LocalAI/Tools/BaselineDemo/Install-BaselineDemo.ps1') -Destination (Join-Path $output 'Install-BaselineDemo.ps1')
Copy-Item -LiteralPath (Join-Path $workspace 'LocalAI/Tools/BaselineDemo/Rollback-BaselineDemo.ps1') -Destination (Join-Path $output 'Rollback-BaselineDemo.ps1')
Copy-Item -LiteralPath (Join-Path $workspace 'LocalAI/Tools/BaselineDemo/Install-BaselineDemo.bat') -Destination (Join-Path $output 'Install-BaselineDemo.bat')
Copy-Item -LiteralPath (Join-Path $workspace 'LocalAI/Tools/BaselineDemo/Rollback-BaselineDemo.bat') -Destination (Join-Path $output 'Rollback-BaselineDemo.bat')
Copy-Item -LiteralPath (Join-Path $workspace 'LocalAI/Tools/BaselineDemo/README_BaselineDemo.txt') -Destination (Join-Path $output 'README_BaselineDemo.txt')
$zipPath=$output+'.zip'
if(Test-Path -LiteralPath $zipPath){Remove-Item -LiteralPath $zipPath -Force}
Compress-Archive -Path (Join-Path $output '*') -DestinationPath $zipPath -CompressionLevel Optimal
$zipInfo=Get-Item -LiteralPath $zipPath
$zipHash=(Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash.ToLowerInvariant()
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
$receipt|Set-Content -LiteralPath ($zipPath+'.sha256.txt') -Encoding UTF8
Write-Host ('BASELINE_DEMO_PACKAGE_BYTES: '+$zipInfo.Length)
Write-Host ('BASELINE_DEMO_PACKAGE_SHA256: '+$zipHash)
Write-Host ('BASELINE_DEMO_PACKAGE_FILES: '+$payloadEntries.Count)
Write-Output $zipPath
