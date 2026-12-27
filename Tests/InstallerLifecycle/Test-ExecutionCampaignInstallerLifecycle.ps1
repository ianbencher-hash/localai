[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$BaselineWorkspaceRoot,
    [Parameter(Mandatory=$true)][string]$HistoricalWorkspaceRoot,
    [Parameter(Mandatory=$true)][string]$PackageZip,
    [Parameter(Mandatory=$true)][string]$AuthenticWorkbenchFixtureRoot,
    [Parameter(Mandatory=$true)][string]$VerifiedWorkbenchSupportFixtureRoot,
    [Parameter(Mandatory=$true)][string]$TaskScaleV013FixtureRoot,
    [Parameter(Mandatory=$true)][string]$TaskScalePolicyV023FixturePath,
    [Parameter(Mandatory=$true)][string]$TaskScaleSceneFixtureRoot,
    [Parameter(Mandatory=$true)][string]$ThermalPacingFixtureRoot,
    [Parameter(Mandatory=$true)][string]$Qwen35InventoriedFixtureRoot,
    [Parameter(Mandatory=$true)][string]$SevenPredecessorFixtureRoot
)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
if($PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSVersion.Minor -ne 1){
    throw ('This lifecycle suite must run under Windows PowerShell 5.1. Current version: '+$PSVersionTable.PSVersion)
}
$BaselineWorkspaceRoot=[System.IO.Path]::GetFullPath($BaselineWorkspaceRoot)
$HistoricalWorkspaceRoot=[System.IO.Path]::GetFullPath($HistoricalWorkspaceRoot)
$PackageZip=[System.IO.Path]::GetFullPath($PackageZip)
$AuthenticWorkbenchFixtureRoot=[System.IO.Path]::GetFullPath($AuthenticWorkbenchFixtureRoot)
$VerifiedWorkbenchSupportFixtureRoot=[System.IO.Path]::GetFullPath($VerifiedWorkbenchSupportFixtureRoot)
$TaskScaleV013FixtureRoot=[System.IO.Path]::GetFullPath($TaskScaleV013FixtureRoot)
$TaskScalePolicyV023FixturePath=[System.IO.Path]::GetFullPath($TaskScalePolicyV023FixturePath)
$TaskScaleSceneFixtureRoot=[System.IO.Path]::GetFullPath($TaskScaleSceneFixtureRoot)
$ThermalPacingFixtureRoot=[System.IO.Path]::GetFullPath($ThermalPacingFixtureRoot)
$Qwen35InventoriedFixtureRoot=[System.IO.Path]::GetFullPath($Qwen35InventoriedFixtureRoot)
$SevenPredecessorFixtureRoot=[System.IO.Path]::GetFullPath($SevenPredecessorFixtureRoot)
if(-not(Test-Path -LiteralPath $BaselineWorkspaceRoot -PathType Container)){throw ('Canonical main workspace is missing: '+$BaselineWorkspaceRoot)}
if(-not(Test-Path -LiteralPath $HistoricalWorkspaceRoot -PathType Container)){throw ('Historical ee71e65 workspace is missing: '+$HistoricalWorkspaceRoot)}
if(-not(Test-Path -LiteralPath $PackageZip -PathType Leaf)){throw ('Package ZIP is missing: '+$PackageZip)}
if(-not(Test-Path -LiteralPath $AuthenticWorkbenchFixtureRoot -PathType Container)){throw ('Pinned authentic Workbench v0.17.0 fixture directory is missing: '+$AuthenticWorkbenchFixtureRoot)}
if(-not(Test-Path -LiteralPath $VerifiedWorkbenchSupportFixtureRoot -PathType Container)){throw ('Pinned Workbench support fixture directory is missing: '+$VerifiedWorkbenchSupportFixtureRoot)}
if(-not(Test-Path -LiteralPath $TaskScaleV013FixtureRoot -PathType Container)){throw ('Pinned TaskScale v0.1.3 upgrade fixture directory is missing: '+$TaskScaleV013FixtureRoot)}
if(-not(Test-Path -LiteralPath $TaskScalePolicyV023FixturePath -PathType Leaf)){throw ('Pinned accepted Phase 2.3 TaskScale ExecutionPolicy fixture is missing: '+$TaskScalePolicyV023FixturePath)}
if(-not(Test-Path -LiteralPath $TaskScaleSceneFixtureRoot -PathType Container)){throw ('Pinned accepted Phase 2.3 TaskScale scene fixture directory is missing: '+$TaskScaleSceneFixtureRoot)}
if(-not(Test-Path -LiteralPath $ThermalPacingFixtureRoot -PathType Container)){throw ('Pinned thermal-pacing predecessor fixture directory is missing: '+$ThermalPacingFixtureRoot)}
if(-not(Test-Path -LiteralPath $Qwen35InventoriedFixtureRoot -PathType Container)){throw ('Exact inventoried Qwen35Inference fixture directory is missing: '+$Qwen35InventoriedFixtureRoot)}
if(-not(Test-Path -LiteralPath $SevenPredecessorFixtureRoot -PathType Container)){throw ('Exact seven-predecessor fixture directory is missing: '+$SevenPredecessorFixtureRoot)}
$script:Pass=0
function Assert-Lifecycle([bool]$Condition,[string]$Message){
    if(-not $Condition){throw ('FAIL: '+$Message)}
    $script:Pass++
    Write-Host ('PASS: '+$Message) -ForegroundColor Green
}
function Get-Sha256([string]$Path){
    if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){return '<missing>'}
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}
function Write-TaskScalePolicyCrlfCopy([string]$SourcePath,[string]$DestinationPath){
    $sourceBytes=[System.IO.File]::ReadAllBytes($SourcePath)
    $sourceText=[System.Text.Encoding]::UTF8.GetString($sourceBytes)
    $normalizedText=$sourceText.Replace("`r`n","`n")
    $crlfText=$normalizedText.Replace("`n","`r`n")
    [System.IO.File]::WriteAllBytes($DestinationPath,[System.Text.Encoding]::UTF8.GetBytes($crlfText))
}
function Get-ManifestState([string]$Root,[object[]]$Files){
    $state=@{}
    foreach($entry in $Files){
        $relative=([string]$entry.Path).Replace('/','\')
        $state[$relative.ToLowerInvariant()]=Get-Sha256 (Join-Path $Root $relative)
    }
    return $state
}
function Copy-WorkspaceFixture([string]$Source,[string]$Destination){
    New-Item -ItemType Directory -Path $Destination -Force | Out-Null
    Get-ChildItem -LiteralPath $Source -Force | ForEach-Object {
        Copy-Item -LiteralPath $_.FullName -Destination $Destination -Recurse -Force
    }
}
function Copy-VerifiedWorkbenchSupportFixtures([string]$FixtureRoot,[string]$TargetRoot,[object[]]$FixtureFiles){
    foreach($fixture in $FixtureFiles){
        $relative=([string]$fixture.RelativePath).Replace('/','\')
        $source=Join-Path $FixtureRoot $relative
        $destination=Join-Path $TargetRoot $relative
        if(-not(Test-Path -LiteralPath $source -PathType Leaf)){throw ('Verified Workbench support fixture is missing: '+$relative)}
        New-Item -ItemType Directory -Path (Split-Path -Parent $destination) -Force | Out-Null
        Copy-Item -LiteralPath $source -Destination $destination -Force
        Assert-Lifecycle ((Get-Sha256 $destination) -eq [string]$fixture.Sha256) ('Disposable fixture stages exact support bytes: '+$relative)
        Assert-Lifecycle ([long](Get-Item -LiteralPath $destination).Length -eq [long]$fixture.Bytes) ('Disposable fixture preserves support byte length: '+$relative)
    }
}
function Copy-VerifiedTaskScaleV013Fixtures([string]$FixtureRoot,[string]$TargetRoot,[object[]]$FixtureFiles){
    foreach($fixture in $FixtureFiles){
        $relative=([string]$fixture.RelativePath).Replace('/','\')
        $source=Join-Path $FixtureRoot $relative
        if(-not(Test-Path -LiteralPath $source -PathType Leaf)){throw ('TaskScale v0.1.3 fixture is missing: '+$relative)}
        $actualBlob=(& git hash-object --no-filters $source).Trim()
        if($LASTEXITCODE -ne 0){throw ('Could not calculate TaskScale fixture Git blob: '+$relative)}
        Assert-Lifecycle ($actualBlob -ceq [string]$fixture.GitBlob) ('TaskScale v0.1.3 fixture matches exact Git blob: '+$relative)
        Assert-Lifecycle ((Get-Sha256 $source) -ceq [string]$fixture.Sha256) ('TaskScale v0.1.3 fixture matches inventoried SHA-256: '+$relative)
        $sourceInfo=Get-Item -LiteralPath $source
        Assert-Lifecycle ([long]$sourceInfo.Length -eq [long]$fixture.Bytes) ('TaskScale v0.1.3 fixture matches inventoried byte length: '+$relative)
        $destination=Join-Path $TargetRoot $relative
        $directory=Split-Path -Parent $destination
        if(-not(Test-Path -LiteralPath $directory -PathType Container)){New-Item -ItemType Directory -Path $directory -Force | Out-Null}
        Copy-Item -LiteralPath $source -Destination $destination -Force
        Assert-Lifecycle ((Get-Sha256 $destination) -ceq [string]$fixture.Sha256) ('Disposable workspace is seeded with exact prior TaskScale v0.1.3 bytes: '+$relative)
    }
}
function Copy-VerifiedHistoricalFixtureSet([string]$FixtureRoot,[string]$TargetRoot,[object[]]$FixtureFiles){
    foreach($fixture in $FixtureFiles){
        $relative=([string]$fixture.RelativePath).Replace('/','\')
        $source=Join-Path $FixtureRoot $relative
        if(-not(Test-Path -LiteralPath $source -PathType Leaf)){throw ('Immutable historical fixture is missing: '+$relative)}
        $destination=Join-Path $TargetRoot $relative
        $directory=Split-Path -Parent $destination
        if(-not(Test-Path -LiteralPath $directory -PathType Container)){New-Item -ItemType Directory -Path $directory -Force | Out-Null}
        Copy-Item -LiteralPath $source -Destination $destination -Force
        Assert-Lifecycle ((Get-Sha256 $destination) -ceq [string]$fixture.Sha256) ('Disposable target is seeded with exact historical predecessor bytes: '+$relative)
        Assert-Lifecycle ([long](Get-Item -LiteralPath $destination).Length -eq [long]$fixture.Bytes) ('Disposable target preserves historical predecessor byte length: '+$relative)
    }
}
function Copy-VerifiedSevenPredecessorFixtureSet([string]$FixtureRoot,[string]$TargetRoot,[object[]]$FixtureFiles){
    foreach($fixture in $FixtureFiles){
        $relative=([string]$fixture.RelativePath).Replace('/','\')
        $source=Join-Path $FixtureRoot $relative
        if(-not(Test-Path -LiteralPath $source -PathType Leaf)){throw ('Exact workstation predecessor fixture is missing: '+$relative)}
        $actualBlob=Get-GitBlobSha1 -Path $source
        Assert-Lifecycle ($actualBlob -ceq [string]$fixture.GitBlob) ('Immutable predecessor fixture matches exact CRLF-normalized Git blob: '+$relative)
        Assert-Lifecycle ((Get-Sha256 $source) -ceq [string]$fixture.Sha256) ('Immutable predecessor fixture matches exact workstation SHA-256: '+$relative)
        Assert-Lifecycle ([long](Get-Item -LiteralPath $source).Length -eq [long]$fixture.Bytes) ('Immutable predecessor fixture matches exact workstation byte length: '+$relative)
        $destination=[System.IO.Path]::GetFullPath((Join-Path $TargetRoot $relative))
        if($destination.Length -ge 240){throw ('Seven-predecessor fixture path reaches the 240-character safety ceiling (length '+$destination.Length+'): '+$relative)}
        $directory=Split-Path -Parent $destination
        if(-not(Test-Path -LiteralPath $directory -PathType Container)){New-Item -ItemType Directory -Path $directory -Force | Out-Null}
        Copy-Item -LiteralPath $source -Destination $destination -Force
        Assert-Lifecycle ((Get-Sha256 $destination) -ceq [string]$fixture.Sha256) ('Disposable workspace receives exact predecessor bytes: '+$relative)
        Assert-Lifecycle ([long](Get-Item -LiteralPath $destination).Length -eq [long]$fixture.Bytes) ('Disposable workspace preserves exact predecessor byte length: '+$relative)
        Assert-Lifecycle ((Get-GitBlobSha1 -Path $destination) -ceq [string]$fixture.GitBlob) ('Disposable workspace preserves accepted normalized source identity: '+$relative)
    }
}
function Test-WorkspaceFileStateEqual([hashtable]$Before,[hashtable]$After){
    if($Before.Count -ne $After.Count){return $false}
    foreach($key in $Before.Keys){
        if(-not $After.ContainsKey($key) -or [string]$Before[$key] -cne [string]$After[$key]){return $false}
    }
    return $true
}
function Test-ScopedWorkspaceFileStateEqual([hashtable]$Before,[hashtable]$After){
    if($Before.Count -ne $After.Count){return $false}
    foreach($key in $Before.Keys){
        if(-not $After.ContainsKey($key) -or
            [string]$Before[$key].Sha256 -cne [string]$After[$key].Sha256 -or
            [long]$Before[$key].Length -ne [long]$After[$key].Length){
            return $false
        }
    }
    return $true
}
function Get-WorkspaceFileState([string]$Root){
    $state=@{}
    $fullRoot=[System.IO.Path]::GetFullPath($Root).TrimEnd('\')+'\'
    foreach($file in Get-ChildItem -LiteralPath $Root -File -Recurse -Force){
        $relative=$file.FullName.Substring($fullRoot.Length).Replace('\','/').ToLowerInvariant()
        $state[$relative]=Get-Sha256 $file.FullName
    }
    return $state
}
function Get-ScopedWorkspaceFileState([string]$Root,[string[]]$RelativePaths,[string[]]$ExcludedRelativePaths=@()){
    $state=@{}
    $fullRoot=[System.IO.Path]::GetFullPath($Root).TrimEnd('\')+'\'
    $excluded=@($ExcludedRelativePaths | ForEach-Object {([string]$_).Replace('\','/').ToLowerInvariant()})
    foreach($relativePath in $RelativePaths){
        $candidate=Join-Path $Root $relativePath
        if(Test-Path -LiteralPath $candidate -PathType Leaf){
            $files=@(Get-Item -LiteralPath $candidate)
        }elseif(Test-Path -LiteralPath $candidate -PathType Container){
            $files=@(Get-ChildItem -LiteralPath $candidate -File -Recurse -Force)
        }else{
            throw ('Required Workbench preservation path is missing: '+$relativePath)
        }
        foreach($file in $files){
            $key=$file.FullName.Substring($fullRoot.Length).Replace('\','/').ToLowerInvariant()
            if($excluded -contains $key){continue}
            $state[$key]=[pscustomobject]@{
                Sha256=(Get-Sha256 $file.FullName)
                Length=[long]$file.Length
            }
        }
    }
    return $state
}
function Invoke-InstallerProcess([string]$InstallerPath,[string]$TargetRoot,[int]$InterruptAfter=0){
    $powershellExe=Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
    if(-not(Test-Path -LiteralPath $powershellExe -PathType Leaf)){throw 'Windows PowerShell 5.1 executable was not found.'}
    $argumentLine='-NoProfile -ExecutionPolicy Bypass -File "{0}" -WorkspaceRoot "{1}"' -f $InstallerPath,$TargetRoot
    if($InterruptAfter -gt 0){$argumentLine+=' -TestOnlyInterruptAfterInstallCount '+$InterruptAfter}
    $process=Start-Process -FilePath $powershellExe -ArgumentList $argumentLine -WorkingDirectory (Split-Path -Parent $InstallerPath) -Wait -PassThru -NoNewWindow
    return [int]$process.ExitCode
}
function Get-BackupFolderCount([string]$Root){
    $path=Join-Path $Root 'Backups\LocalAI_ExecutionCampaign_v0.5'
    if(-not(Test-Path -LiteralPath $path -PathType Container)){return 0}
    return @(Get-ChildItem -LiteralPath $path -Directory -Force).Count
}
$testRoot=Join-Path $env:TEMP ('LocalAI-ExecutionCampaign-InstallerLifecycle-'+[Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $testRoot -Force | Out-Null
try{
    $packageRoot=Join-Path $testRoot 'package'
    New-Item -ItemType Directory -Path $packageRoot -Force | Out-Null
    Expand-Archive -LiteralPath $PackageZip -DestinationPath $packageRoot -Force
    $installer=Join-Path $packageRoot 'Install_LocalAI_ExecutionCampaign_v0.5.ps1'
    $payload=Join-Path $packageRoot 'Payload'
    $manifestPath=Join-Path $payload 'UpdateManifest.json'
    foreach($required in @($installer,$manifestPath)){
        if(-not(Test-Path -LiteralPath $required -PathType Leaf)){throw ('Package member missing: '+$required)}
    }
    $tokens=$null;$parseErrors=$null
    $installerAst=[System.Management.Automation.Language.Parser]::ParseFile($installer,[ref]$tokens,[ref]$parseErrors)
    Assert-Lifecycle (@($parseErrors).Count -eq 0) 'Extracted installer parses under Windows PowerShell 5.1.'
    foreach($functionName in @('Test-ExactStandaloneWorkbenchV017Pair','Get-ECInstallerPayloadEntries','Get-GitBlobSha1')){
        $functionAst=$installerAst.Find({
            param($node)
            $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $functionName
        },$true)
        Assert-Lifecycle ($null -ne $functionAst) ('Installer exposes testable preservation function '+$functionName+'.')
        . ([scriptblock]::Create($functionAst.Extent.Text))
    }

    $expectedRunner='2c0cefec6126ba63c25939134086d4eac37ae3deb550091c46e7a60e2d5cf21d'
    $expectedModule='c94af540ebabbabe2ca5a42e98a65ae137642d95f810cca2d29929c55726bfad'
    Assert-Lifecycle (Test-ExactStandaloneWorkbenchV017Pair -RunnerHash $expectedRunner -ModuleHash $expectedModule -ExpectedRunnerHash $expectedRunner -ExpectedModuleHash $expectedModule) 'Exact v0.17.0 runner/module hash pair is recognized.'
    $partialRejected=$false
    try{[void](Test-ExactStandaloneWorkbenchV017Pair -RunnerHash $expectedRunner -ModuleHash ('0'*64) -ExpectedRunnerHash $expectedRunner -ExpectedModuleHash $expectedModule)}catch{$partialRejected=$true}
    Assert-Lifecycle $partialRejected 'A one-file/one-file-mismatch v0.17.0 pair fails closed.'
    $partialRejected=$false
    try{[void](Test-ExactStandaloneWorkbenchV017Pair -RunnerHash ('0'*64) -ModuleHash $expectedModule -ExpectedRunnerHash $expectedRunner -ExpectedModuleHash $expectedModule)}catch{$partialRejected=$true}
    Assert-Lifecycle $partialRejected 'The opposite partial v0.17.0 pair also fails closed.'
    Assert-Lifecycle (-not (Test-ExactStandaloneWorkbenchV017Pair -RunnerHash ('0'*64) -ModuleHash ('1'*64) -ExpectedRunnerHash $expectedRunner -ExpectedModuleHash $expectedModule)) 'Two unrecognized files do not activate preserve-only mode.'
    Assert-Lifecycle (-not (Test-ExactStandaloneWorkbenchV017Pair -RunnerHash '4d2fced8917e98d76544995fac8c15f88179e1e573b29fd6ff0e78a6c2314419' -ModuleHash '8928199a04ad5e682383e6d36b8cf9efac60a6a5c222850cd9b60b619cb2ecc7' -ExpectedRunnerHash $expectedRunner -ExpectedModuleHash $expectedModule)) 'The repository v0.17.0-labelled mirror is rejected as a non-identical pair.'

    $manifest=Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $manifestFiles=@($manifest.Files)
    Assert-Lifecycle ($manifestFiles.Count -eq 56) 'The package contains the fixed 56-file installer payload.'

    # The fixture is checked out from one immutable Git commit by the workflow.
    # It is deliberately outside the production payload and installed module tree.
    $expectedRunner='2c0cefec6126ba63c25939134086d4eac37ae3deb550091c46e7a60e2d5cf21d'
    $expectedModule='c94af540ebabbabe2ca5a42e98a65ae137642d95f810cca2d29929c55726bfad'
    $fixtureRunner=Join-Path $AuthenticWorkbenchFixtureRoot 'run.ps1'
    $fixtureModule=Join-Path $AuthenticWorkbenchFixtureRoot 'module.json'
    Assert-Lifecycle ((Get-Sha256 $fixtureRunner) -eq $expectedRunner) 'Pinned authentic Workbench run.ps1 fixture matches the user-local SHA-256.'
    Assert-Lifecycle ((Get-Sha256 $fixtureModule) -eq $expectedModule) 'Pinned authentic Workbench module.json fixture matches the user-local SHA-256.'
    $fixtureManifest=Get-Content -LiteralPath $fixtureModule -Raw -Encoding UTF8 | ConvertFrom-Json
    Assert-Lifecycle ([string]$fixtureManifest.Id -ceq 'standalone-model-benchmarks' -and [string]$fixtureManifest.Version -ceq '0.17.0' -and [string]$fixtureManifest.EntryPoint -ceq 'run.ps1') 'Authentic module fixture identifies Standalone Workbench v0.17.0.'
    $protectedRelativePaths=@(
        'Launcher/Modules/StandaloneBenchmarks/run.ps1',
        'Launcher/Modules/StandaloneBenchmarks/module.json'
    )
    $protectedManifestEntries=@($manifestFiles | Where-Object {
        $key=([string]$_.Path).Replace('\','/').ToLowerInvariant()
        $key -in $protectedRelativePaths
    })
    Assert-Lifecycle ($protectedManifestEntries.Count -eq 2) 'The 56-file manifest contains exactly the two protected Workbench payload entries.'
    $otherManifestEntries=@($manifestFiles | Where-Object {
        $key=([string]$_.Path).Replace('\','/').ToLowerInvariant()
        $key -notin $protectedRelativePaths
    })
    Assert-Lifecycle ($otherManifestEntries.Count -eq 54) 'The preserve-only transaction has exactly 54 remaining payload entries.'

    # Four additional Workbench v0.17.0 dependencies are pinned fixture-only inputs.
    # They are never added to the production package or canonical-main checkout.
    $supportFixtureFiles=@(
        [pscustomobject]@{RelativePath='Launcher/Engine/Compute/ThermalCooldownGate.ps1';GitBlob='5eae7cc9abaf16c81641aacefd96746194e85378';Sha256='07c24e2d8af53727e03e4b0f5623f4e036928b1f027ec3093182b7f780e5d513';Bytes=3992},
        [pscustomobject]@{RelativePath='Launcher/Engine/Benchmarks/NightlyQualification.ps1';GitBlob='40083634eaccad1143dd9eb3650dd2328dd91f69';Sha256='df827f70d4d13f131c435a416ce66d90a0de68ef7450e3d3a51bc84d026e7f95';Bytes=87354},
        [pscustomobject]@{RelativePath='Launcher/Engine/Benchmarks/StandaloneBatchDisposition.ps1';GitBlob='9491591d1813b31ea12ee0157febaec3ac7ff5cf';Sha256='078ce013db9cc528e406cd4c491ede3e9b5bbc1e5be20dd1adb942f654d23696';Bytes=2324},
        [pscustomobject]@{RelativePath='Config/Benchmarks/Standalone/NightlyExperimentPlan.json';GitBlob='630479163cbb3d5fc432bfb314a2b5522e82c6f9';Sha256='365394493514efae89ec3eeb5a947811b2a5f4c15c4108a937660bc7c69fc67b';Bytes=18524}
    )
    foreach($fixture in $supportFixtureFiles){
        $fixturePath=Join-Path $VerifiedWorkbenchSupportFixtureRoot (([string]$fixture.RelativePath).Replace('/','\'))
        Assert-Lifecycle (Test-Path -LiteralPath $fixturePath -PathType Leaf) ('Pinned Workbench support fixture exists: '+[string]$fixture.RelativePath)
        # The installer's Get-GitBlobSha1 helper normalizes CRLF for Windows checkout comparisons.
        # These fixtures are raw Git blobs, and NightlyExperimentPlan.json intentionally stores CRLF;
        # use git hash-object --no-filters so the identity check covers the exact extracted bytes.
        $actualFixtureBlob=(& git hash-object --no-filters $fixturePath).Trim()
        if($LASTEXITCODE -ne 0){throw ('Could not calculate raw Git blob identity for '+[string]$fixture.RelativePath)}
        Assert-Lifecycle ($actualFixtureBlob -ceq [string]$fixture.GitBlob) ('Pinned Workbench support fixture matches raw Git blob: '+[string]$fixture.RelativePath)
        Assert-Lifecycle ((Get-Sha256 $fixturePath) -ceq [string]$fixture.Sha256) ('Pinned Workbench support fixture matches raw-byte SHA-256: '+[string]$fixture.RelativePath)
        $fixtureInfo=Get-Item -LiteralPath $fixturePath
        Assert-Lifecycle ([long]$fixtureInfo.Length -eq [long]$fixture.Bytes) ('Pinned Workbench support fixture has exact byte length: '+[string]$fixture.RelativePath)
        Write-Host ('WORKBENCH_SUPPORT_FIXTURE_SHA256 '+[string]$fixture.RelativePath+' '+(Get-Sha256 $fixturePath)+' bytes='+[string]$fixtureInfo.Length+' git_blob='+[string]$fixture.GitBlob) -ForegroundColor Cyan
    }
    $supportRelativePaths=@($supportFixtureFiles | ForEach-Object {([string]$_.RelativePath).ToLowerInvariant()})
    $supportManifestEntries=@($manifestFiles | Where-Object {
        $key=([string]$_.Path).Replace('\','/').ToLowerInvariant()
        $key -in $supportRelativePaths
    })
    Assert-Lifecycle ($supportManifestEntries.Count -eq 0) 'All four support fixtures remain outside the 56-file installer payload manifest.'

$taskScaleFixtureFiles=@(
    [pscustomobject]@{RelativePath='Launcher/Modules/TaskScaleDrift/module.json';GitBlob='b2661937307ab1e624d80b4f45e90882630ab413';Sha256='18e269dfb672a2d6d3f896aab024514953e62ec06313ebd0975d3089bebd3f46';Bytes=991},
    [pscustomobject]@{RelativePath='Launcher/Modules/TaskScaleDrift/run.ps1';GitBlob='c154d4f489b7f5b395a432c26758a6b37ab8f7c2';Sha256='4d1e9f8c73a7490454fccf5baa5b13c7a4c90b7955d50ad75c0cc1477bb7df31';Bytes=35800},
    [pscustomobject]@{RelativePath='Launcher/Engine/Benchmarks/TaskScaleDriftUtilities.ps1';GitBlob='e15eb6a7a37d5dc5e6d4aa20aff4bdb950f7b1b8';Sha256='ad5b69bc0faabb935344fbdc5f6269ff0800e9d7189bbb83be55ddf2e4bdb4ca';Bytes=19947}
)
$taskScaleManifestEntries=@($manifestFiles | Where-Object {
    $key=([string]$_.Path).Replace('\','/').ToLowerInvariant()
    $key -in @('launcher/modules/taskscaledrift/module.json','launcher/modules/taskscaledrift/run.ps1','launcher/engine/benchmarks/taskscaledriftutilities.ps1')
})
Assert-Lifecycle ($taskScaleManifestEntries.Count -eq 3) 'All three previously installed TaskScale v0.1.3 files are present in the validation package manifest.'
foreach($fixture in $taskScaleFixtureFiles){
    $fixturePath=Join-Path $TaskScaleV013FixtureRoot (([string]$fixture.RelativePath).Replace('/','\'))
    Assert-Lifecycle (Test-Path -LiteralPath $fixturePath -PathType Leaf) ('Pinned TaskScale v0.1.3 source fixture exists: '+[string]$fixture.RelativePath)
    $fixtureBlob=(& git hash-object --no-filters $fixturePath).Trim()
    if($LASTEXITCODE -ne 0){throw ('Could not calculate exact TaskScale source blob: '+[string]$fixture.RelativePath)}
    Assert-Lifecycle ($fixtureBlob -ceq [string]$fixture.GitBlob) ('Pinned TaskScale source matches exact installed Git blob: '+[string]$fixture.RelativePath)
    Assert-Lifecycle ((Get-Sha256 $fixturePath) -ceq [string]$fixture.Sha256) ('Pinned TaskScale source matches exact inventory SHA-256: '+[string]$fixture.RelativePath)
    Assert-Lifecycle ([long](Get-Item -LiteralPath $fixturePath).Length -eq [long]$fixture.Bytes) ('Pinned TaskScale source matches exact inventory byte length: '+[string]$fixture.RelativePath)
}

$expectedTaskScalePolicyV023Blob='9ab3af8a47211069efcd517b789bd996c28814e0'
$expectedTaskScalePolicyV023Sha256='0d0360420840ed0e2d53b630104f5e867ee926bfe8a4ed69a405d007ffd14d86'
$expectedTaskScalePolicyV023Bytes=675
$expectedTaskScalePolicyV023CrlfSha256='d37232115372a037fb16c5b83053c36dcbd7f4bdbe7e85b3351d6789c45abd18'
$expectedTaskScalePolicyV023CrlfBytes=686
$taskScalePolicyV023RawBlob=(& git hash-object --no-filters $TaskScalePolicyV023FixturePath).Trim()
if($LASTEXITCODE -ne 0){throw 'Could not calculate raw Git blob for the accepted TaskScale ExecutionPolicy predecessor.'}
Assert-Lifecycle ($taskScalePolicyV023RawBlob -ceq $expectedTaskScalePolicyV023Blob) 'Accepted Phase 2.3 ExecutionPolicy fixture matches its exact raw Git blob.'
Assert-Lifecycle ((Get-Sha256 $TaskScalePolicyV023FixturePath) -ceq $expectedTaskScalePolicyV023Sha256) 'Accepted Phase 2.3 ExecutionPolicy fixture matches exact raw SHA-256.'
Assert-Lifecycle ([long](Get-Item -LiteralPath $TaskScalePolicyV023FixturePath).Length -eq $expectedTaskScalePolicyV023Bytes) 'Accepted Phase 2.3 ExecutionPolicy fixture matches exact raw byte length.'
$taskScalePolicyV023CompatibilityBlob=Get-GitBlobSha1 -Path $TaskScalePolicyV023FixturePath
Assert-Lifecycle ($taskScalePolicyV023CompatibilityBlob -ceq $expectedTaskScalePolicyV023Blob) 'Accepted Phase 2.3 ExecutionPolicy fixture matches the installer CRLF-normalized compatibility identity.'
Write-Host ('TASKSCALE_POLICY_V023_FIXTURE sha256='+$expectedTaskScalePolicyV023Sha256+' bytes='+$expectedTaskScalePolicyV023Bytes+' raw_blob='+$expectedTaskScalePolicyV023Blob+' compatibility_blob='+$taskScalePolicyV023CompatibilityBlob) -ForegroundColor Cyan

    $taskScaleSceneFixtureFiles=@(
    [pscustomobject]@{RelativePath='Config/Benchmarks/TaskScaleDrift/Scenes/TaskScaleLadder.json';GitBlob='b9f508479540024a6cbb786c3d68cc136ebbec70';Sha256='93b15c535c8fd9665a411a45da4f002bd0d420c097c2737b143b5559ea2afb22';Bytes=29325},
    [pscustomobject]@{RelativePath='Config/Benchmarks/TaskScaleDrift/Scenes/SequentialRpgDrift.json';GitBlob='d9b3e1c08f5a35654e9875c47cfb3f26f64f0430';Sha256='b0c8da82391a4b38c4a5ba591f869224f715f840c11170e147bf38a3fef67908';Bytes=8482},
    [pscustomobject]@{RelativePath='Config/Benchmarks/TaskScaleDrift/Scenes/RefusalCalibration.json';GitBlob='5eda7eda7eb3982dd0b650bbb5c02df127c49a10';Sha256='2f3b1a23cbb67985b8e0db4a75da1fcfb4fff50175880eaaf8982424690290ee';Bytes=11312}
)
foreach($fixture in $taskScaleSceneFixtureFiles){
    $fixturePath=Join-Path $TaskScaleSceneFixtureRoot (([string]$fixture.RelativePath).Replace('/','\'))
    Assert-Lifecycle (Test-Path -LiteralPath $fixturePath -PathType Leaf) ('Immutable Phase 2.3 TaskScale scene fixture exists: '+[string]$fixture.RelativePath)
    $rawBlob=(& git hash-object --no-filters $fixturePath).Trim()
    if($LASTEXITCODE -ne 0){throw ('Could not calculate raw Git blob for TaskScale scene fixture: '+[string]$fixture.RelativePath)}
    Assert-Lifecycle ($rawBlob -ceq [string]$fixture.GitBlob) ('TaskScale scene fixture matches exact raw Git blob: '+[string]$fixture.RelativePath)
    Assert-Lifecycle ((Get-Sha256 $fixturePath) -ceq [string]$fixture.Sha256) ('TaskScale scene fixture matches exact raw SHA-256: '+[string]$fixture.RelativePath)
    Assert-Lifecycle ([long](Get-Item -LiteralPath $fixturePath).Length -eq [long]$fixture.Bytes) ('TaskScale scene fixture matches exact raw byte length: '+[string]$fixture.RelativePath)
    $compatibilityBlob=Get-GitBlobSha1 -Path $fixturePath
    Assert-Lifecycle ($compatibilityBlob -ceq [string]$fixture.GitBlob) ('TaskScale scene fixture matches installer CRLF-normalized compatibility identity: '+[string]$fixture.RelativePath)
}
Write-Host 'TASKSCALE_SCENE_FIXTURES: three exact Phase 2.3 predecessors verified.' -ForegroundColor Cyan

$thermalPacingFixtureFiles=@(
    [pscustomobject]@{RelativePath='Launcher/Engine/Compute/ThermalPacing.ps1';GitBlob='b0460c5374838ee17717d4821c785788aad359f3';Sha256='380bba39a9f3d31bbf6b26a7b075ac537cc27691c6953774c4fbabc88cb0d2a7';Bytes=6723},
    [pscustomobject]@{RelativePath='Launcher/Engine/Diagnostics/Test-ThermalPacing.ps1';GitBlob='750573a0e693ab2ca6ad6b8dbf295ff8f9c335be';Sha256='edc562d7cec5d7bf7f5a0b0e6808400e4d36720c2c7c75060cce50343273bf52';Bytes=3446}
)
foreach($fixture in $thermalPacingFixtureFiles){
    $fixturePath=Join-Path $ThermalPacingFixtureRoot (([string]$fixture.RelativePath).Replace('/','\'))
    Assert-Lifecycle (Test-Path -LiteralPath $fixturePath -PathType Leaf) ('Immutable thermal-pacing predecessor fixture exists: '+[string]$fixture.RelativePath)
    $rawBlob=(& git hash-object --no-filters $fixturePath).Trim()
    if($LASTEXITCODE -ne 0){throw ('Could not calculate raw Git blob for thermal-pacing fixture: '+[string]$fixture.RelativePath)}
    Assert-Lifecycle ($rawBlob -ceq [string]$fixture.GitBlob) ('Thermal-pacing fixture matches exact raw Git blob: '+[string]$fixture.RelativePath)
    Assert-Lifecycle ((Get-Sha256 $fixturePath) -ceq [string]$fixture.Sha256) ('Thermal-pacing fixture matches exact raw SHA-256: '+[string]$fixture.RelativePath)
    Assert-Lifecycle ([long](Get-Item -LiteralPath $fixturePath).Length -eq [long]$fixture.Bytes) ('Thermal-pacing fixture matches exact raw byte length: '+[string]$fixture.RelativePath)
    # The immutable thermal source blobs contain CRLF. Get-GitBlobSha1 normalizes CRLF to LF,
    # so its result is intentionally not compared with the raw Git blob. These paths use the
    # installer's existing raw SHA-256 historical baselines, verified above.
}
Write-Host 'THERMAL_PACING_FIXTURES: two exact upload-commit predecessors verified.' -ForegroundColor Cyan

$qwen35InventoriedRunnerFixture=Join-Path $Qwen35InventoriedFixtureRoot 'run.ps1'
$expectedQwen35InventoriedBlob='b7a5b16d3eb20e2a233f761461332715329ffc95'
$expectedQwen35InventoriedSha256='bed63d37a91b642ee320bfb7d26b1d4aaaff2a332cfc644f7b29efa280dc82b2'
$expectedQwen35InventoriedBytes=48614
Assert-Lifecycle (Test-Path -LiteralPath $qwen35InventoriedRunnerFixture -PathType Leaf) 'Exact inventoried Qwen35Inference runner fixture exists.'
$qwen35InventoriedRawBlob=(& git hash-object --no-filters $qwen35InventoriedRunnerFixture).Trim()
if($LASTEXITCODE -ne 0){throw 'Could not calculate raw Git blob for inventoried Qwen35Inference runner.'}
Assert-Lifecycle ($qwen35InventoriedRawBlob -ceq $expectedQwen35InventoriedBlob) 'Inventoried Qwen35Inference runner matches exact immutable raw Git blob.'
$qwen35InventoriedNormalizedBlob=Get-GitBlobSha1 -Path $qwen35InventoriedRunnerFixture
$expectedQwen35InventoriedNormalizedBlob='0c222d3ae5af5adda98f5c108aeb03e0aac072c9'
Assert-Lifecycle ($qwen35InventoriedNormalizedBlob -ceq $expectedQwen35InventoriedNormalizedBlob) 'Inventoried Qwen35Inference runner matches exact CRLF-normalized installer compatibility hash.'
Assert-Lifecycle ((Get-Sha256 $qwen35InventoriedRunnerFixture) -ceq $expectedQwen35InventoriedSha256) 'Inventoried Qwen35Inference runner matches exact raw-byte SHA-256.'
Assert-Lifecycle ([long](Get-Item -LiteralPath $qwen35InventoriedRunnerFixture).Length -eq $expectedQwen35InventoriedBytes) 'Inventoried Qwen35Inference runner matches exact raw byte length.'
Write-Host ('QWEN35_INVENTORIED_FIXTURE sha256='+$expectedQwen35InventoriedSha256+' bytes='+$expectedQwen35InventoriedBytes+' raw_blob='+$qwen35InventoriedRawBlob+' normalized_blob='+$qwen35InventoriedNormalizedBlob) -ForegroundColor Cyan

$nightlyPlanPath=Join-Path $VerifiedWorkbenchSupportFixtureRoot 'Config\Benchmarks\Standalone\NightlyExperimentPlan.json'
    $nightlyPlan=Get-Content -LiteralPath $nightlyPlanPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $expectedNightlyModels=@('Phi-4-mini-instruct','Nemotron-3-Nano-4B','Gemma-4-26B-A4B','L3-8B-Stheno-v3.2')
    $actualRequiredModels=@($nightlyPlan.RequiredModelIds | ForEach-Object {[string]$_})
    $actualConditionModels=@($nightlyPlan.ModelConditions | ForEach-Object {[string]$_.ModelId})
    $nightlyPlanContractValid=(
        [int]$nightlyPlan.SchemaVersion -eq 1 -and
        [string]$nightlyPlan.PlanId -ceq 'Nightly_SingleModel_Launch_Qualification_v2_80_TraceSeparated' -and
        [int]$nightlyPlan.TargetRunCount -eq 80 -and
        ($actualRequiredModels -join '|') -ceq ($expectedNightlyModels -join '|') -and
        ($actualConditionModels -join '|') -ceq ($expectedNightlyModels -join '|') -and
        [bool]$nightlyPlan.DeepSeekPolicy.OrdinaryNightlyParticipation -eq $false -and
        [string]$nightlyPlan.DeepSeekPolicy.EvaluationMode -ceq 'ReasoningTraceOnly'
    )
    Assert-Lifecycle $nightlyPlanContractValid 'Nightly plan JSON identity, 80-run scope, four ordinary model conditions and separate DeepSeek trace-only policy are valid.'

    $canonicalBaselinePreservationPaths=@(
        'Config\Benchmarks\Standalone\Registry.json',
        'Config\Benchmarks\Standalone\Scenes',
        'Launcher\Engine\Compute\TemporaryProcessorCeiling.ps1',
        'Launcher\Engine\Benchmarks\StandaloneBenchmarkUtilities.ps1'
    )
    $canonicalBaselinePreservationBefore=Get-ScopedWorkspaceFileState -Root $BaselineWorkspaceRoot -RelativePaths $canonicalBaselinePreservationPaths
    $baselineUtilityPath=Join-Path $BaselineWorkspaceRoot 'Launcher\Engine\Benchmarks\StandaloneBenchmarkUtilities.ps1'
    Assert-Lifecycle ((Get-GitBlobSha1 -Path $baselineUtilityPath) -ceq '4e75a7de153a998c44c3967e577c90d4e0f2a7a5') 'Canonical-main StandaloneBenchmarkUtilities.ps1 remains the baseline source, not the archived upload variant.'
    foreach($fixture in $supportFixtureFiles){
        $baselineDestination=Join-Path $BaselineWorkspaceRoot (([string]$fixture.RelativePath).Replace('/','\'))
        Assert-Lifecycle (-not(Test-Path -LiteralPath $baselineDestination)) ('Canonical-main baseline does not contain the fixture-only destination: '+[string]$fixture.RelativePath)
    }


    # Positive actual-installer upgrade from the exact accepted Phase 2.3 TaskScale policy.
    $taskScalePolicyManifestEntries=@($manifestFiles | Where-Object {([string]$_.Path).Replace('\','/').ToLowerInvariant() -ceq 'config/benchmarks/taskscaledrift/executionpolicy.json'})
    Assert-Lifecycle ($taskScalePolicyManifestEntries.Count -eq 1) 'Validation package contains exactly one TaskScale ExecutionPolicy payload entry.'
    $taskScalePolicyPackageEntry=$taskScalePolicyManifestEntries[0]
    $taskScalePolicyPackageHash=([string]$taskScalePolicyPackageEntry.Sha256).ToLowerInvariant()
    $policyUpgradeTarget=Join-Path $testRoot 'taskscale-executionpolicy-predecessor-upgrade-target'
    Copy-WorkspaceFixture -Source $BaselineWorkspaceRoot -Destination $policyUpgradeTarget
    $policyUpgradePath=Join-Path $policyUpgradeTarget 'Config\Benchmarks\TaskScaleDrift\ExecutionPolicy.json'
    New-Item -ItemType Directory -Path (Split-Path -Parent $policyUpgradePath) -Force | Out-Null
    Copy-Item -LiteralPath $TaskScalePolicyV023FixturePath -Destination $policyUpgradePath -Force
    Write-TaskScalePolicyCrlfCopy -SourcePath $TaskScalePolicyV023FixturePath -DestinationPath $policyUpgradePath
    Assert-Lifecycle ((Get-Sha256 $policyUpgradePath) -ceq $expectedTaskScalePolicyV023CrlfSha256) 'Disposable target is seeded with the exact accepted Phase 2.3 ExecutionPolicy in Windows CRLF form.'
    Assert-Lifecycle ([long](Get-Item -LiteralPath $policyUpgradePath).Length -eq $expectedTaskScalePolicyV023CrlfBytes) 'Windows CRLF-formatted TaskScale ExecutionPolicy matches exact expected byte length.'
    Assert-Lifecycle ((Get-GitBlobSha1 -Path $policyUpgradePath) -ceq $expectedTaskScalePolicyV023Blob) 'Windows CRLF-formatted policy resolves to the exact accepted normalized installer baseline.'
    $policyUpgradeExit=Invoke-InstallerProcess -InstallerPath $installer -TargetRoot $policyUpgradeTarget
    Assert-Lifecycle ($policyUpgradeExit -eq 0) ('Actual installer upgrades the exact accepted Phase 2.3 ExecutionPolicy predecessor (exit '+$policyUpgradeExit+').')
    Assert-Lifecycle ((Get-Sha256 $policyUpgradePath) -ceq $taskScalePolicyPackageHash) 'TaskScale ExecutionPolicy upgrade installs the exact package SHA-256.'
    Assert-Lifecycle ([long](Get-Item -LiteralPath $policyUpgradePath).Length -eq [long]$taskScalePolicyPackageEntry.Length) 'TaskScale ExecutionPolicy upgrade installs the exact package byte length.'
    $installedTaskScalePolicy=Get-Content -LiteralPath $policyUpgradePath -Raw -Encoding UTF8 | ConvertFrom-Json
    Assert-Lifecycle ([string]$installedTaskScalePolicy.WorkloadPacingPolicyId -ceq 'WorkloadAwareThermalPacing_v1') 'Upgraded TaskScale ExecutionPolicy selects the accepted workload-aware pacing policy.'

    # One-byte-modified predecessor must be rejected before apply with the disposable workspace unchanged.
    $policyTamperTarget=Join-Path $testRoot 'taskscale-executionpolicy-predecessor-tamper-target'
    Copy-WorkspaceFixture -Source $BaselineWorkspaceRoot -Destination $policyTamperTarget
    $policyTamperPath=Join-Path $policyTamperTarget 'Config\Benchmarks\TaskScaleDrift\ExecutionPolicy.json'
    New-Item -ItemType Directory -Path (Split-Path -Parent $policyTamperPath) -Force | Out-Null
    Copy-Item -LiteralPath $TaskScalePolicyV023FixturePath -Destination $policyTamperPath -Force
    Write-TaskScalePolicyCrlfCopy -SourcePath $TaskScalePolicyV023FixturePath -DestinationPath $policyTamperPath
    Assert-Lifecycle ((Get-Sha256 $policyTamperPath) -ceq $expectedTaskScalePolicyV023CrlfSha256) 'Negative fixture begins as the exact Windows CRLF-formatted accepted TaskScale policy.'
    $policyTamperedBytes=[System.IO.File]::ReadAllBytes($policyTamperPath)
    $policyTamperedBytes[0]=[byte]($policyTamperedBytes[0] -bxor 1)
    [System.IO.File]::WriteAllBytes($policyTamperPath,$policyTamperedBytes)
    Assert-Lifecycle ((Get-Sha256 $policyTamperPath) -cne $expectedTaskScalePolicyV023CrlfSha256) 'Negative TaskScale policy fixture differs by one byte from the exact accepted Windows CRLF predecessor.'
    Assert-Lifecycle ((Get-GitBlobSha1 -Path $policyTamperPath) -cne $expectedTaskScalePolicyV023Blob) 'One-byte-modified TaskScale policy no longer matches the accepted installer compatibility baseline.'
    $policyTamperBefore=Get-WorkspaceFileState -Root $policyTamperTarget
    $policyTamperExit=Invoke-InstallerProcess -InstallerPath $installer -TargetRoot $policyTamperTarget
    Assert-Lifecycle ($policyTamperExit -ne 0) ('Actual installer rejects a one-byte-modified TaskScale ExecutionPolicy before apply (exit '+$policyTamperExit+').')
    $policyTamperAfter=Get-WorkspaceFileState -Root $policyTamperTarget
    $policyTamperUnchanged=($policyTamperBefore.Count -eq $policyTamperAfter.Count)
    if($policyTamperUnchanged){
        foreach($key in $policyTamperBefore.Keys){
            if(-not $policyTamperAfter.ContainsKey($key) -or $policyTamperBefore[$key] -cne $policyTamperAfter[$key]){
                $policyTamperUnchanged=$false
                break
            }
        }
    }
    Assert-Lifecycle $policyTamperUnchanged 'One-byte-modified TaskScale policy rejection leaves every disposable workspace file path and SHA-256 unchanged.'

    # Positive actual-installer upgrade seeded with all three TaskScale scenes and both thermal-pacing predecessors.
    $historicalPredecessorFixtures=@($taskScaleSceneFixtureFiles)+@($thermalPacingFixtureFiles)
    $historicalPredecessorTarget=Join-Path $testRoot 'taskscale-scenes-and-thermal-pacing-predecessor-upgrade-target'
    Copy-WorkspaceFixture -Source $BaselineWorkspaceRoot -Destination $historicalPredecessorTarget
    Copy-VerifiedHistoricalFixtureSet -FixtureRoot $TaskScaleSceneFixtureRoot -TargetRoot $historicalPredecessorTarget -FixtureFiles $taskScaleSceneFixtureFiles
    Copy-VerifiedHistoricalFixtureSet -FixtureRoot $ThermalPacingFixtureRoot -TargetRoot $historicalPredecessorTarget -FixtureFiles $thermalPacingFixtureFiles
    $historicalUpgradeExit=Invoke-InstallerProcess -InstallerPath $installer -TargetRoot $historicalPredecessorTarget
    Assert-Lifecycle ($historicalUpgradeExit -eq 0) ('Actual installer accepts all three exact TaskScale scene and both thermal-pacing predecessors together (exit '+$historicalUpgradeExit+').')
    foreach($fixture in $historicalPredecessorFixtures){
        $relativeKey=([string]$fixture.RelativePath).Replace('\\','/').ToLowerInvariant()
        $packageEntries=@($manifestFiles | Where-Object {([string]$_.Path).Replace('\\','/').ToLowerInvariant() -ceq $relativeKey})
        Assert-Lifecycle ($packageEntries.Count -eq 1) ('Package manifest contains exactly one historical-predecessor destination: '+$relativeKey)
        $installedPath=Join-Path $historicalPredecessorTarget (([string]$fixture.RelativePath).Replace('/','\'))
        Assert-Lifecycle ((Get-Sha256 $installedPath) -ceq ([string]$packageEntries[0].Sha256).ToLowerInvariant()) ('Actual installer replaces historical predecessor with exact package SHA-256: '+$relativeKey)
        Assert-Lifecycle ([long](Get-Item -LiteralPath $installedPath).Length -eq [long]$packageEntries[0].Length) ('Actual installer installs exact package byte length: '+$relativeKey)
    }

    # Each one-byte modification is tested independently while the other four predecessors remain exact.
    $tamperCaseNumber=0
    foreach($tamperedFixture in $historicalPredecessorFixtures){
        $tamperCaseNumber++
        $tamperCaseLabel=$tamperCaseNumber.ToString('00')
        $tamperTarget=Join-Path $testRoot ('historical-predecessor-tamper-'+$tamperCaseLabel)
        $relativeTamperedPath=([string]$tamperedFixture.RelativePath).Replace('/','\')
        $tamperedPath=[System.IO.Path]::GetFullPath((Join-Path $tamperTarget $relativeTamperedPath))
        if($tamperedPath.Length -ge 240){
            throw ('Tampered historical predecessor path reaches the 240-character safety ceiling (length '+$tamperedPath.Length+'): '+[string]$tamperedFixture.RelativePath)
        }
        Copy-WorkspaceFixture -Source $BaselineWorkspaceRoot -Destination $tamperTarget
        Copy-VerifiedHistoricalFixtureSet -FixtureRoot $TaskScaleSceneFixtureRoot -TargetRoot $tamperTarget -FixtureFiles $taskScaleSceneFixtureFiles
        Copy-VerifiedHistoricalFixtureSet -FixtureRoot $ThermalPacingFixtureRoot -TargetRoot $tamperTarget -FixtureFiles $thermalPacingFixtureFiles
        $tamperedBytes=[System.IO.File]::ReadAllBytes($tamperedPath)
        $tamperedBytes[$tamperedBytes.Length-1]=[byte]($tamperedBytes[$tamperedBytes.Length-1] -bxor 1)
        [System.IO.File]::WriteAllBytes($tamperedPath,$tamperedBytes)
        Assert-Lifecycle ((Get-Sha256 $tamperedPath) -cne [string]$tamperedFixture.Sha256) ('One-byte tamper differs from exact accepted predecessor: '+[string]$tamperedFixture.RelativePath)
        $tamperedRawBlobOutput=@(& git hash-object --no-filters $tamperedPath 2>&1)
        $tamperedRawBlobExitCode=$LASTEXITCODE
        if($tamperedRawBlobExitCode -ne 0){
            $gitFailureOutput=($tamperedRawBlobOutput | ForEach-Object {[string]$_}) -join ' '
            throw ('Could not calculate raw Git blob for tampered historical predecessor (git exit '+$tamperedRawBlobExitCode+'): '+[string]$tamperedFixture.RelativePath+'. Git output: '+$gitFailureOutput)
        }
        if($tamperedRawBlobOutput.Count -ne 1 -or [string]::IsNullOrWhiteSpace([string]$tamperedRawBlobOutput[0])){
            throw ('Raw Git blob command returned empty or ambiguous output for tampered historical predecessor: '+[string]$tamperedFixture.RelativePath)
        }
        $tamperedRawBlobText=[string]$tamperedRawBlobOutput[0]
        if($tamperedRawBlobText -notmatch '^[0-9a-fA-F]{40}$'){
            throw ('Raw Git blob command returned an invalid object ID for tampered historical predecessor: '+[string]$tamperedFixture.RelativePath+'. Git output: '+$tamperedRawBlobText)
        }
        $tamperedRawBlob=$tamperedRawBlobText.Trim().ToLowerInvariant()
        Assert-Lifecycle ($tamperedRawBlob -cne [string]$tamperedFixture.GitBlob) ('One-byte tamper changes the raw Git blob identity: '+[string]$tamperedFixture.RelativePath)
        Assert-Lifecycle ([long](Get-Item -LiteralPath $tamperedPath).Length -eq [long]$tamperedFixture.Bytes) ('One-byte tamper preserves exact historical predecessor byte length: '+[string]$tamperedFixture.RelativePath)
        $tamperBefore=Get-WorkspaceFileState -Root $tamperTarget
        $tamperExit=Invoke-InstallerProcess -InstallerPath $installer -TargetRoot $tamperTarget
        Assert-Lifecycle ($tamperExit -ne 0) ('Actual installer rejects one-byte-modified predecessor before apply: '+[string]$tamperedFixture.RelativePath+' (exit '+$tamperExit+').')
        $tamperAfter=Get-WorkspaceFileState -Root $tamperTarget
        Assert-Lifecycle (Test-WorkspaceFileStateEqual -Before $tamperBefore -After $tamperAfter) ('Rejected one-byte tamper leaves every disposable-workspace path and SHA-256 unchanged: '+[string]$tamperedFixture.RelativePath)
    }

    # Positive Qwen35Inference upgrade from the exact user-inventoried local runner.
    $qwen35UpgradeTarget=Join-Path $testRoot 'qwen35-inventoried-runner-upgrade-target'
    Copy-WorkspaceFixture -Source $BaselineWorkspaceRoot -Destination $qwen35UpgradeTarget
    $qwen35UpgradeRunner=Join-Path $qwen35UpgradeTarget 'Launcher\Modules\Qwen35Inference\run.ps1'
    New-Item -ItemType Directory -Path (Split-Path -Parent $qwen35UpgradeRunner) -Force | Out-Null
    Copy-Item -LiteralPath $qwen35InventoriedRunnerFixture -Destination $qwen35UpgradeRunner -Force
    Assert-Lifecycle ((Get-Sha256 $qwen35UpgradeRunner) -ceq $expectedQwen35InventoriedSha256) 'Disposable target is seeded with the exact inventoried Qwen35Inference runner bytes.'
    $qwen35UpgradeRawBlob=(& git hash-object --no-filters $qwen35UpgradeRunner).Trim()
    Assert-Lifecycle ($qwen35UpgradeRawBlob -ceq $expectedQwen35InventoriedBlob) 'Disposable target retains the exact inventoried raw Qwen35Inference Git blob.'
    $qwen35UpgradeNormalizedBlob=Get-GitBlobSha1 -Path $qwen35UpgradeRunner
    Assert-Lifecycle ($qwen35UpgradeNormalizedBlob -ceq $expectedQwen35InventoriedNormalizedBlob) 'Disposable target resolves to the exact normalized installer compatibility hash.'
    $qwen35UpgradeExit=Invoke-InstallerProcess -InstallerPath $installer -TargetRoot $qwen35UpgradeTarget
    Assert-Lifecycle ($qwen35UpgradeExit -eq 0) ('Actual installer upgrades the exact inventoried Qwen35Inference runner (exit '+$qwen35UpgradeExit+').')
    $qwen35PackageEntries=@($manifestFiles | Where-Object {([string]$_.Path).Replace('\','/').ToLowerInvariant() -ceq 'launcher/modules/qwen35inference/run.ps1'})
    Assert-Lifecycle ($qwen35PackageEntries.Count -eq 1) 'Validation package contains exactly one Qwen35Inference runner entry.'
    $qwen35ExpectedPackageHash=([string]$qwen35PackageEntries[0].Sha256).ToLowerInvariant()
    Assert-Lifecycle ((Get-Sha256 $qwen35UpgradeRunner) -ceq $qwen35ExpectedPackageHash) 'Qwen35Inference upgrade installs the exact package runner hash.'
    Assert-Lifecycle ([long](Get-Item -LiteralPath $qwen35UpgradeRunner).Length -eq [long]$qwen35PackageEntries[0].Length) 'Qwen35Inference upgrade installs the exact package runner byte length.'
    $qwen35InstalledText=Get-Content -LiteralPath $qwen35UpgradeRunner -Raw -Encoding UTF8
    Assert-Lifecycle ($qwen35InstalledText -match 'Qualify-RustingStrata189Qwen4' -and $qwen35InstalledText -match 'Stop-RustingStrata189Qwen4' -and $qwen35InstalledText -match 'Get-Qwen36AcceptedTechnicalSmokeRunId') 'Installed Qwen runner retains Qwen4 lifecycle routing and the accepted Qwen3.6 smoke-reuse path.'

    # One-byte tampering of that historical source must remain unknown and fail closed.
    $qwen35UnknownTarget=Join-Path $testRoot 'qwen35-inventoried-runner-tamper-target'
    Copy-WorkspaceFixture -Source $BaselineWorkspaceRoot -Destination $qwen35UnknownTarget
    $qwen35UnknownRunner=Join-Path $qwen35UnknownTarget 'Launcher\Modules\Qwen35Inference\run.ps1'
    New-Item -ItemType Directory -Path (Split-Path -Parent $qwen35UnknownRunner) -Force | Out-Null
    Copy-Item -LiteralPath $qwen35InventoriedRunnerFixture -Destination $qwen35UnknownRunner -Force
    $qwen35TamperedBytes=[System.IO.File]::ReadAllBytes($qwen35UnknownRunner)
    $qwen35TamperedBytes[$qwen35TamperedBytes.Length-1]=[byte]($qwen35TamperedBytes[$qwen35TamperedBytes.Length-1] -bxor 1)
    [System.IO.File]::WriteAllBytes($qwen35UnknownRunner,$qwen35TamperedBytes)
    Assert-Lifecycle ((Get-Sha256 $qwen35UnknownRunner) -cne $expectedQwen35InventoriedSha256) 'Negative Qwen35 fixture differs from the one exact approved historical runner.'
    $qwen35UnknownBefore=Get-WorkspaceFileState -Root $qwen35UnknownTarget
    $qwen35UnknownExit=Invoke-InstallerProcess -InstallerPath $installer -TargetRoot $qwen35UnknownTarget
    Assert-Lifecycle ($qwen35UnknownExit -ne 0) ('Installer rejects a one-byte-modified Qwen35Inference runner before apply (exit '+$qwen35UnknownExit+').')
    $qwen35UnknownAfter=Get-WorkspaceFileState -Root $qwen35UnknownTarget
    $qwen35UnknownUnchanged=($qwen35UnknownBefore.Count -eq $qwen35UnknownAfter.Count)
    if($qwen35UnknownUnchanged){
        foreach($key in $qwen35UnknownBefore.Keys){
            if(-not $qwen35UnknownAfter.ContainsKey($key) -or $qwen35UnknownBefore[$key] -cne $qwen35UnknownAfter[$key]){
                $qwen35UnknownUnchanged=$false
                break
            }
        }
    }
    Assert-Lifecycle $qwen35UnknownUnchanged 'One-byte-modified Qwen35Inference rejection leaves every disposable workspace path and SHA-256 unchanged.'

    # Positive end-to-end preserve-only transaction using the actual extracted installer in apply mode.
    $preserveTarget=Join-Path $testRoot 'preserve-only-authentic-v017-target'
    Copy-WorkspaceFixture -Source $BaselineWorkspaceRoot -Destination $preserveTarget
    Copy-VerifiedWorkbenchSupportFixtures -FixtureRoot $VerifiedWorkbenchSupportFixtureRoot -TargetRoot $preserveTarget -FixtureFiles $supportFixtureFiles
     Copy-VerifiedTaskScaleV013Fixtures -FixtureRoot $TaskScaleV013FixtureRoot -TargetRoot $preserveTarget -FixtureFiles $taskScaleFixtureFiles
    $baselineAfterPositiveStaging=Get-ScopedWorkspaceFileState -Root $BaselineWorkspaceRoot -RelativePaths $canonicalBaselinePreservationPaths
    Assert-Lifecycle (Test-ScopedWorkspaceFileStateEqual -Before $canonicalBaselinePreservationBefore -After $baselineAfterPositiveStaging) 'Positive fixture staging leaves canonical-main Registry, Scenes, TemporaryProcessorCeiling and StandaloneBenchmarkUtilities files unchanged.'
    $preserveRunner=Join-Path $preserveTarget 'Launcher\Modules\StandaloneBenchmarks\run.ps1'
    $preserveModule=Join-Path $preserveTarget 'Launcher\Modules\StandaloneBenchmarks\module.json'
    New-Item -ItemType Directory -Path (Split-Path -Parent $preserveRunner) -Force | Out-Null
    Copy-Item -LiteralPath $fixtureRunner -Destination $preserveRunner -Force
    Copy-Item -LiteralPath $fixtureModule -Destination $preserveModule -Force
    Assert-Lifecycle ((Get-Sha256 $preserveRunner) -eq $expectedRunner) 'Disposable positive target is seeded with the exact authentic runner bytes.'
    Assert-Lifecycle ((Get-Sha256 $preserveModule) -eq $expectedModule) 'Disposable positive target is seeded with the exact authentic module bytes.'
    $runnerBeforeInfo=Get-Item -LiteralPath $preserveRunner
    $moduleBeforeInfo=Get-Item -LiteralPath $preserveModule
    $runnerBefore=[pscustomobject]@{Sha256=(Get-Sha256 $preserveRunner);Length=[long]$runnerBeforeInfo.Length;LastWriteUtcTicks=[long]$runnerBeforeInfo.LastWriteTimeUtc.Ticks}
    $moduleBefore=[pscustomobject]@{Sha256=(Get-Sha256 $preserveModule);Length=[long]$moduleBeforeInfo.Length;LastWriteUtcTicks=[long]$moduleBeforeInfo.LastWriteTimeUtc.Ticks}

    $preserveScopePaths=@(
        'Launcher\Modules\StandaloneBenchmarks',
        'Config\Benchmarks\Standalone',
        'Launcher\Engine\Compute\TemporaryProcessorCeiling.ps1',
        'Launcher\Engine\Compute\ThermalCooldownGate.ps1',
        'Launcher\Engine\Benchmarks\NightlyQualification.ps1',
        'Launcher\Engine\Benchmarks\StandaloneBatchDisposition.ps1',
        'Launcher\Engine\Benchmarks\StandaloneBenchmarkUtilities.ps1'
    )
    $preserveScopeBefore=Get-ScopedWorkspaceFileState -Root $preserveTarget -RelativePaths $preserveScopePaths -ExcludedRelativePaths @($manifestFiles | ForEach-Object {[string]$_.Path})
    Assert-Lifecycle ($preserveScopeBefore.Count -ge 8) 'Positive target contains the Workbench module, registry/scenes and preserved cooldown/nightly dependencies before apply.'

    $preserveExit=Invoke-InstallerProcess -InstallerPath $installer -TargetRoot $preserveTarget
    Assert-Lifecycle ($preserveExit -eq 0) ('Actual installer apply accepts the exact v0.17.0 pair (exit '+$preserveExit+').')
    foreach($entry in $otherManifestEntries){
        $relative=([string]$entry.Path).Replace('/','\')
        Assert-Lifecycle ((Get-Sha256 (Join-Path $preserveTarget $relative)) -eq ([string]$entry.Sha256).ToLowerInvariant()) ('Preserve-only apply installs package hash: '+$relative)
    }
    foreach($fixture in $taskScaleFixtureFiles){
        $entry=@($otherManifestEntries | Where-Object {([string]$_.Path).Replace('\','/').ToLowerInvariant() -ceq ([string]$fixture.RelativePath).ToLowerInvariant()})
        Assert-Lifecycle ($entry.Count -eq 1) ('TaskScale upgrade manifest entry exists exactly once: '+[string]$fixture.RelativePath)
        $destination=Join-Path $preserveTarget (([string]$fixture.RelativePath).Replace('/','\'))
        Assert-Lifecycle ((Get-Sha256 $destination) -ceq ([string]$entry[0].Sha256).ToLowerInvariant()) ('Actual installer upgrades prior TaskScale v0.1.3 bytes: '+[string]$fixture.RelativePath)
        Assert-Lifecycle ([long](Get-Item -LiteralPath $destination).Length -eq [long]$entry[0].Length) ('TaskScale upgrade result has manifest byte length: '+[string]$fixture.RelativePath)
    }
    $runnerAfterInfo=Get-Item -LiteralPath $preserveRunner
    $moduleAfterInfo=Get-Item -LiteralPath $preserveModule
    Assert-Lifecycle ((Get-Sha256 $preserveRunner) -eq $runnerBefore.Sha256 -and (Get-Sha256 $preserveModule) -eq $moduleBefore.Sha256) 'Protected Workbench pair remains byte-identical after actual apply.'
    Assert-Lifecycle ([long]$runnerAfterInfo.Length -eq $runnerBefore.Length -and [long]$moduleAfterInfo.Length -eq $moduleBefore.Length) 'Protected Workbench pair byte lengths remain unchanged after actual apply.'
    Assert-Lifecycle ([long]$runnerAfterInfo.LastWriteTimeUtc.Ticks -eq $runnerBefore.LastWriteUtcTicks -and [long]$moduleAfterInfo.LastWriteTimeUtc.Ticks -eq $moduleBefore.LastWriteUtcTicks) 'Protected Workbench pair LastWriteTimeUtc timestamps remain unchanged after actual apply.'
    $installedModule=Get-Content -LiteralPath $preserveModule -Raw -Encoding UTF8 | ConvertFrom-Json
    Assert-Lifecycle ([string]$installedModule.Id -ceq 'standalone-model-benchmarks' -and [string]$installedModule.Version -ceq '0.17.0') 'Protected installed module retains its original v0.17.0 identity.'
    $preserveScopeAfter=Get-ScopedWorkspaceFileState -Root $preserveTarget -RelativePaths $preserveScopePaths -ExcludedRelativePaths @($manifestFiles | ForEach-Object {[string]$_.Path})
    $preserveScopeUnchanged=($preserveScopeBefore.Count -eq $preserveScopeAfter.Count)
    if($preserveScopeUnchanged){
        foreach($key in $preserveScopeBefore.Keys){
            if(-not $preserveScopeAfter.ContainsKey($key) -or
                [string]$preserveScopeBefore[$key].Sha256 -cne [string]$preserveScopeAfter[$key].Sha256 -or
                [long]$preserveScopeBefore[$key].Length -ne [long]$preserveScopeAfter[$key].Length){
                $preserveScopeUnchanged=$false
                break
            }
        }
    }
    Assert-Lifecycle $preserveScopeUnchanged 'Existing Workbench module contents, registry/scenes and cooldown/nightly dependencies remain present and unchanged.'
    $preserveBackupRoot=Join-Path $preserveTarget 'Backups\LocalAI_ExecutionCampaign_v0.5'
    Assert-Lifecycle (Test-Path -LiteralPath $preserveBackupRoot -PathType Container) 'Preserve-only apply created the ordinary installer backup set for its 54 handled entries.'
    $preserveBackupFiles=@(Get-ChildItem -LiteralPath $preserveBackupRoot -File -Recurse -Force)
    $protectedBackupFiles=@($preserveBackupFiles | Where-Object {
        $relative=$_.FullName.Substring($preserveBackupRoot.TrimEnd('\').Length).TrimStart('\').Replace('\','/').ToLowerInvariant()
        $relative -in $protectedRelativePaths
    })
    Assert-Lifecycle ($protectedBackupFiles.Count -eq 0) 'Neither protected Workbench file appears in the installer backup set.'

    # Negative end-to-end transaction: one byte changed in exactly one member of the authentic pair.
    $partialTarget=Join-Path $testRoot 'partial-pair-fail-closed-target'
    Copy-WorkspaceFixture -Source $BaselineWorkspaceRoot -Destination $partialTarget
    Copy-VerifiedWorkbenchSupportFixtures -FixtureRoot $VerifiedWorkbenchSupportFixtureRoot -TargetRoot $partialTarget -FixtureFiles $supportFixtureFiles
     Copy-VerifiedTaskScaleV013Fixtures -FixtureRoot $TaskScaleV013FixtureRoot -TargetRoot $partialTarget -FixtureFiles $taskScaleFixtureFiles
    $baselineAfterNegativeStaging=Get-ScopedWorkspaceFileState -Root $BaselineWorkspaceRoot -RelativePaths $canonicalBaselinePreservationPaths
    Assert-Lifecycle (Test-ScopedWorkspaceFileStateEqual -Before $canonicalBaselinePreservationBefore -After $baselineAfterNegativeStaging) 'Negative fixture staging leaves canonical-main Registry, Scenes, TemporaryProcessorCeiling and StandaloneBenchmarkUtilities files unchanged.'
    $partialRunner=Join-Path $partialTarget 'Launcher\Modules\StandaloneBenchmarks\run.ps1'
    $partialModule=Join-Path $partialTarget 'Launcher\Modules\StandaloneBenchmarks\module.json'
    New-Item -ItemType Directory -Path (Split-Path -Parent $partialRunner) -Force | Out-Null
    Copy-Item -LiteralPath $fixtureRunner -Destination $partialRunner -Force
    Copy-Item -LiteralPath $fixtureModule -Destination $partialModule -Force
    $partialBytes=[System.IO.File]::ReadAllBytes($partialRunner)
    $partialBytes[$partialBytes.Length-1]=[byte]($partialBytes[$partialBytes.Length-1] -bxor 1)
    [System.IO.File]::WriteAllBytes($partialRunner,$partialBytes)
    Assert-Lifecycle ((Get-Sha256 $partialRunner) -ne $expectedRunner -and (Get-Sha256 $partialModule) -eq $expectedModule) 'Negative target changes one byte in the runner only; module remains the authentic exact file.'
    $partialBefore=Get-WorkspaceFileState -Root $partialTarget
    $partialExit=Invoke-InstallerProcess -InstallerPath $installer -TargetRoot $partialTarget
    Assert-Lifecycle ($partialExit -ne 0) ('Actual installer rejects a partially modified exact pair before apply (exit '+$partialExit+').')
    $partialAfter=Get-WorkspaceFileState -Root $partialTarget
    $partialUnchanged=($partialBefore.Count -eq $partialAfter.Count)
    if($partialUnchanged){
        foreach($key in $partialBefore.Keys){
            if(-not $partialAfter.ContainsKey($key) -or $partialBefore[$key] -cne $partialAfter[$key]){
                $partialUnchanged=$false
                break
            }
        }
    }
    Assert-Lifecycle $partialUnchanged 'Partial-pair rejection leaves every disposable workspace file path and SHA-256 unchanged.'


    # Seven exact workstation predecessors: five immutable PR #7 source files and the exact ee71e65 campaign pair.
    $sevenWorkstationPredecessorFixtures=@(
        [pscustomobject]@{RelativePath='Launcher/Engine/PipelineEngine.ps1';GitBlob='c9c867c46ea2a3193b3fff9da9949447a8a34d85';Sha256='81231719f2fa602c019d082394946129309e2d29e86c37d9c4d02dff6b2a0541';Bytes=74745},
        [pscustomobject]@{RelativePath='Launcher/Modules/PipelineRunner/run.ps1';GitBlob='fd1263277428be3d3031586f3304b32995aff27f';Sha256='a7d76f1fb9b05146009f5aeac01fd317b0c533fa999c722231248ce398340429';Bytes=125807},
        [pscustomobject]@{RelativePath='Launcher/Engine/Benchmarks/ExecutionCampaignEngine.ps1';GitBlob='281487d1d0374e0b439e5598e30d6d43a5097a08';Sha256='bd459e3727fca0e07eb98372ab2dc38dee8b2c35ecd0620eca6eec184da9b1d5';Bytes=211053},
        [pscustomobject]@{RelativePath='Launcher/Modules/ExecutionCampaign/run.ps1';GitBlob='bcf1a9686f44297115ffc21aeb8acce434a19071';Sha256='a28abfd5a12c41a031f7011d3e7b2b8494bd5432a4266ea8def449e7dfcf1b34';Bytes=12741},
        [pscustomobject]@{RelativePath='Launcher/Modules/ExecutionCampaign/module.json';GitBlob='738847053200c15f6de6118e1850b69d8c74f441';Sha256='cafa18b91fa4e9e6172dfc1f6eb7cd8bd966951b2e55ce6c46b200526e0a94ea';Bytes=1217},
        [pscustomobject]@{RelativePath='Launcher/Modules/Qwen35Inference/Qwen4RustingStrataLifecycle.ps1';GitBlob='d3a92ebb667892de0437c2d51597a56192d48ea0';Sha256='9f1dcecc67eab0d21faa76a39b3938ce1c08a35ec3e12c92f03ba22a3b7e73a9';Bytes=30938},
        [pscustomobject]@{RelativePath='Config/Benchmarks/ExecutionCampaign/ExecutionCampaign_v0.5.json';GitBlob='feb1f668f3f07290a6dd48766245f1b488fd288f';Sha256='644de90c5cbf8c664638dde25a79501f911794c6f98b9ecd6a496df20dfbc894';Bytes=31921}
    )
    $sevenPredecessorTarget=Join-Path $testRoot 'seven-pred-pos'
    Copy-WorkspaceFixture -Source $BaselineWorkspaceRoot -Destination $sevenPredecessorTarget
    Copy-VerifiedSevenPredecessorFixtureSet -FixtureRoot $SevenPredecessorFixtureRoot -TargetRoot $sevenPredecessorTarget -FixtureFiles $sevenWorkstationPredecessorFixtures
    $sevenBackupBase=Join-Path $sevenPredecessorTarget 'Backups\LocalAI_ExecutionCampaign_v0.5'
    $sevenBackupDirectoriesBefore=@()
    if(Test-Path -LiteralPath $sevenBackupBase -PathType Container){
        $sevenBackupDirectoriesBefore=@(Get-ChildItem -LiteralPath $sevenBackupBase -Directory -Force | ForEach-Object {$_.FullName})
    }
    $sevenPredecessorUpgradeExit=Invoke-InstallerProcess -InstallerPath $installer -TargetRoot $sevenPredecessorTarget
    Assert-Lifecycle ($sevenPredecessorUpgradeExit -eq 0) ('Actual installer upgrades all seven exact workstation predecessors together (exit '+$sevenPredecessorUpgradeExit+').')
    $sevenBackupDirectoriesAfter=@()
    if(Test-Path -LiteralPath $sevenBackupBase -PathType Container){
        $sevenBackupDirectoriesAfter=@(Get-ChildItem -LiteralPath $sevenBackupBase -Directory -Force)
    }
    $sevenNewBackupDirectories=@($sevenBackupDirectoriesAfter | Where-Object {$sevenBackupDirectoriesBefore -notcontains $_.FullName})
    Assert-Lifecycle ($sevenNewBackupDirectories.Count -eq 1) 'Combined seven-predecessor upgrade creates exactly one new verified backup set.'
    if($sevenNewBackupDirectories.Count -ne 1){throw 'Combined seven-predecessor upgrade did not create exactly one new backup set.'}
    $sevenBackupRoot=$sevenNewBackupDirectories[0].FullName
    foreach($fixture in $sevenWorkstationPredecessorFixtures){
        $relativeKey=([string]$fixture.RelativePath).Replace('\','/').ToLowerInvariant()
        $packageEntries=@($manifestFiles | Where-Object {([string]$_.Path).Replace('\','/').ToLowerInvariant() -ceq $relativeKey})
        Assert-Lifecycle ($packageEntries.Count -eq 1) ('Package manifest contains exactly one destination for the historical predecessor: '+$relativeKey)
        $backupPath=Join-Path $sevenBackupRoot (([string]$fixture.RelativePath).Replace('/','\'))
        Assert-Lifecycle (Test-Path -LiteralPath $backupPath -PathType Leaf) ('Combined upgrade backs up the original predecessor: '+$relativeKey)
        Assert-Lifecycle ((Get-Sha256 $backupPath) -ceq [string]$fixture.Sha256) ('Backup retains the exact original predecessor SHA-256: '+$relativeKey)
        Assert-Lifecycle ([long](Get-Item -LiteralPath $backupPath).Length -eq [long]$fixture.Bytes) ('Backup retains the exact original predecessor byte length: '+$relativeKey)
        $installedPath=Join-Path $sevenPredecessorTarget (([string]$fixture.RelativePath).Replace('/','\'))
        Assert-Lifecycle ((Get-Sha256 $installedPath) -ceq ([string]$packageEntries[0].Sha256).ToLowerInvariant()) ('Combined upgrade installs exact validation.8 package SHA-256: '+$relativeKey)
        Assert-Lifecycle ([long](Get-Item -LiteralPath $installedPath).Length -eq [long]$packageEntries[0].Length) ('Combined upgrade installs exact validation.8 package byte length: '+$relativeKey)
    }
    Write-Host 'SEVEN_WORKSTATION_PREDECESSORS: combined actual-installer upgrade and all seven byte-exact backups verified.' -ForegroundColor Cyan

    # Seven independent negative transactions. Each starts with all seven exact predecessors and tampers one path only.
    $sevenTamperCaseNumber=0
    foreach($tamperedFixture in $sevenWorkstationPredecessorFixtures){
        $sevenTamperCaseNumber++
        $sevenTamperLabel=$sevenTamperCaseNumber.ToString('00')
        $sevenTamperTarget=Join-Path $testRoot ('seven-pred-neg-'+$sevenTamperLabel)
        $relativeTamperedPath=([string]$tamperedFixture.RelativePath).Replace('/','\')
        $tamperedPath=[System.IO.Path]::GetFullPath((Join-Path $sevenTamperTarget $relativeTamperedPath))
        if($tamperedPath.Length -ge 240){
            throw ('Tampered seven-predecessor path reaches the 240-character safety ceiling (length '+$tamperedPath.Length+'): '+[string]$tamperedFixture.RelativePath)
        }
        Copy-WorkspaceFixture -Source $BaselineWorkspaceRoot -Destination $sevenTamperTarget
        Copy-VerifiedSevenPredecessorFixtureSet -FixtureRoot $SevenPredecessorFixtureRoot -TargetRoot $sevenTamperTarget -FixtureFiles $sevenWorkstationPredecessorFixtures
        $originalFixturePath=Join-Path $SevenPredecessorFixtureRoot $relativeTamperedPath
        $originalBytes=[System.IO.File]::ReadAllBytes($originalFixturePath)
        $tamperedBytes=[System.IO.File]::ReadAllBytes($tamperedPath)
        $tamperedBytes[$tamperedBytes.Length-1]=[byte]($tamperedBytes[$tamperedBytes.Length-1] -bxor 1)
        [System.IO.File]::WriteAllBytes($tamperedPath,$tamperedBytes)
        $actualTamperedBytes=[System.IO.File]::ReadAllBytes($tamperedPath)
        $changedByteCount=0
        for($byteIndex=0;$byteIndex -lt $originalBytes.Length;$byteIndex++){
            if($originalBytes[$byteIndex] -ne $actualTamperedBytes[$byteIndex]){$changedByteCount++}
        }
        Assert-Lifecycle ($changedByteCount -eq 1) ('Negative transaction modifies exactly one byte: '+[string]$tamperedFixture.RelativePath)
        Assert-Lifecycle ((Get-Sha256 $tamperedPath) -cne [string]$tamperedFixture.Sha256) ('One-byte tamper changes raw SHA-256: '+[string]$tamperedFixture.RelativePath)
        Assert-Lifecycle ([long](Get-Item -LiteralPath $tamperedPath).Length -eq [long]$tamperedFixture.Bytes) ('One-byte tamper preserves original byte length: '+[string]$tamperedFixture.RelativePath)
        Assert-Lifecycle ((Get-GitBlobSha1 -Path $tamperedPath) -cne [string]$tamperedFixture.GitBlob) ('One-byte tamper no longer matches the CRLF-normalized accepted source identity: '+[string]$tamperedFixture.RelativePath)
        foreach($untamperedFixture in @($sevenWorkstationPredecessorFixtures | Where-Object {$_.RelativePath -cne $tamperedFixture.RelativePath})){
            $untamperedPath=Join-Path $sevenTamperTarget (([string]$untamperedFixture.RelativePath).Replace('/','\'))
            Assert-Lifecycle ((Get-Sha256 $untamperedPath) -ceq [string]$untamperedFixture.Sha256) ('Other six predecessor SHA-256 values remain exact in this independent negative transaction: '+[string]$untamperedFixture.RelativePath)
            Assert-Lifecycle ([long](Get-Item -LiteralPath $untamperedPath).Length -eq [long]$untamperedFixture.Bytes) ('Other six predecessor byte lengths remain exact in this independent negative transaction: '+[string]$untamperedFixture.RelativePath)
            Assert-Lifecycle ((Get-GitBlobSha1 -Path $untamperedPath) -ceq [string]$untamperedFixture.GitBlob) ('Other six predecessor source identities remain exact in this independent negative transaction: '+[string]$untamperedFixture.RelativePath)
        }
        $sevenTamperBefore=Get-WorkspaceFileState -Root $sevenTamperTarget
        $sevenTamperExit=Invoke-InstallerProcess -InstallerPath $installer -TargetRoot $sevenTamperTarget
        Assert-Lifecycle ($sevenTamperExit -ne 0) ('Actual installer rejects one-byte-tampered predecessor before apply: '+[string]$tamperedFixture.RelativePath+' (exit '+$sevenTamperExit+').')
        $sevenTamperAfter=Get-WorkspaceFileState -Root $sevenTamperTarget
        Assert-Lifecycle (Test-WorkspaceFileStateEqual -Before $sevenTamperBefore -After $sevenTamperAfter) ('Rejected independent tamper transaction leaves the complete workspace path/SHA-256 inventory unchanged: '+[string]$tamperedFixture.RelativePath)
    }
    Write-Host 'SEVEN_WORKSTATION_PREDECESSORS: all seven independent one-byte-tamper transactions rejected before apply without workspace changes.' -ForegroundColor Cyan

    # Reproduce the user's exact historical source pair from commit ee71e65.
    # Start from canonical main, then place only the two files from the historical checkout.
    $historicalTarget=Join-Path $testRoot 'historical-campaign-source-target'
    Copy-WorkspaceFixture -Source $BaselineWorkspaceRoot -Destination $historicalTarget
    $historicalEngineSource=Join-Path $HistoricalWorkspaceRoot 'Launcher\Engine\Benchmarks\ExecutionCampaignEngine.ps1'
    $historicalRunnerSource=Join-Path $HistoricalWorkspaceRoot 'Launcher\Modules\ExecutionCampaign\run.ps1'
    foreach($sourcePath in @($historicalEngineSource,$historicalRunnerSource)){
        if(-not(Test-Path -LiteralPath $sourcePath -PathType Leaf)){throw ('Required historical source file is missing: '+$sourcePath)}
    }
    $historicalEngine=Join-Path $historicalTarget 'Launcher\Engine\Benchmarks\ExecutionCampaignEngine.ps1'
    $historicalRunner=Join-Path $historicalTarget 'Launcher\Modules\ExecutionCampaign\run.ps1'
    foreach($destination in @($historicalEngine,$historicalRunner)){
        New-Item -ItemType Directory -Path (Split-Path -Parent $destination) -Force | Out-Null
    }
    Copy-Item -LiteralPath $historicalEngineSource -Destination $historicalEngine -Force
    Copy-Item -LiteralPath $historicalRunnerSource -Destination $historicalRunner -Force
    Assert-Lifecycle ((Get-GitBlobSha1 -Path $historicalEngine) -eq '281487d1d0374e0b439e5598e30d6d43a5097a08') 'Historical Execution Campaign engine fixture matches ee71e65 Git blob.'
    Assert-Lifecycle ((Get-GitBlobSha1 -Path $historicalRunner) -eq 'bcf1a9686f44297115ffc21aeb8acce434a19071') 'Historical Execution Campaign module fixture matches ee71e65 Git blob.'
    $historicalUpgradeExit=Invoke-InstallerProcess -InstallerPath $installer -TargetRoot $historicalTarget
    Assert-Lifecycle ($historicalUpgradeExit -eq 0) ('Upgrade accepts the exact ee71e65 historical pair (exit '+$historicalUpgradeExit+').')
    foreach($entry in $manifestFiles){
        $relative=([string]$entry.Path).Replace('/','\')
        Assert-Lifecycle ((Get-Sha256 (Join-Path $historicalTarget $relative)) -eq ([string]$entry.Sha256).ToLowerInvariant()) ('Historical upgrade installs package hash: '+$relative)
    }

    # A modified file must not inherit compatibility from the historical baseline.
    $unknownTarget=Join-Path $testRoot 'unknown-campaign-source-target'
    Copy-WorkspaceFixture -Source $BaselineWorkspaceRoot -Destination $unknownTarget
    $unknownEngine=Join-Path $unknownTarget 'Launcher\Engine\Benchmarks\ExecutionCampaignEngine.ps1'
    $unknownRunner=Join-Path $unknownTarget 'Launcher\Modules\ExecutionCampaign\run.ps1'
    foreach($destination in @($unknownEngine,$unknownRunner)){
        New-Item -ItemType Directory -Path (Split-Path -Parent $destination) -Force | Out-Null
    }
    Copy-Item -LiteralPath $historicalEngineSource -Destination $unknownEngine -Force
    Copy-Item -LiteralPath $historicalRunnerSource -Destination $unknownRunner -Force
    [System.IO.File]::AppendAllText($unknownEngine,"`r`n# Unknown modification for fail-closed installer regression.`r`n",[System.Text.Encoding]::ASCII)
    Assert-Lifecycle ((Get-GitBlobSha1 -Path $unknownEngine) -ne '281487d1d0374e0b439e5598e30d6d43a5097a08') 'Modified historical engine no longer matches the approved Git blob.'
    $unknownBefore=Get-WorkspaceFileState -Root $unknownTarget
    $unknownExit=Invoke-InstallerProcess -InstallerPath $installer -TargetRoot $unknownTarget
    Assert-Lifecycle ($unknownExit -ne 0) 'Installer rejects an unknown historical-source modification before APPLY.'
    $unknownAfter=Get-WorkspaceFileState -Root $unknownTarget
    $unknownUnchanged=($unknownBefore.Count -eq $unknownAfter.Count)
    if($unknownUnchanged){
        foreach($key in $unknownBefore.Keys){
            if(-not $unknownAfter.ContainsKey($key) -or $unknownBefore[$key] -cne $unknownAfter[$key]){
                $unknownUnchanged=$false
                break
            }
        }
    }
    Assert-Lifecycle $unknownUnchanged 'Rejected unknown variant leaves every workspace file path and SHA-256 unchanged.'
    $preserveExcludedPaths=@(
        'launcher/modules/standalonebenchmarks/run.ps1',
        'launcher/modules/standalonebenchmarks/module.json'
    )
    $preservedEntries=@(Get-ECInstallerPayloadEntries -Entries $manifestFiles -PreserveStandaloneV017 $true)
    Assert-Lifecycle ($preservedEntries.Count -eq ($manifestFiles.Count-2)) 'Preserve-only selection emits a flat collection with exactly two payload entries omitted.'
    $preservedInvalidEntries=@($preservedEntries | Where-Object {$_ -isnot [System.Management.Automation.PSCustomObject]})
    Assert-Lifecycle ($preservedInvalidEntries.Count -eq 0) 'Preserve-only collection contains flat PSCustomObject manifest entries, not a nested array.'
    $preservedPaths=@($preservedEntries | ForEach-Object {([string]$_.Path).Replace('\','/').ToLowerInvariant()})
    $expectedPreservedPaths=@($manifestFiles | Where-Object {
        $entryPath=([string]$_.Path).Replace('\','/').ToLowerInvariant()
        $entryPath -notin $preserveExcludedPaths
    } | ForEach-Object {([string]$_.Path).Replace('\','/').ToLowerInvariant()} | Sort-Object)
    $preservedPathsSorted=@($preservedPaths | Sort-Object)
    Assert-Lifecycle (($expectedPreservedPaths -join '|') -ceq ($preservedPathsSorted -join '|')) 'Preserve-only collection equals the exact manifest minus only the two named Standalone Workbench files.'
    $normalEntries=@(Get-ECInstallerPayloadEntries -Entries $manifestFiles -PreserveStandaloneV017 $false)
    Assert-Lifecycle ($normalEntries.Count -eq $manifestFiles.Count) 'Normal installation emits the complete flat payload collection.'
    $normalInvalidEntries=@($normalEntries | Where-Object {$_ -isnot [System.Management.Automation.PSCustomObject]})
    Assert-Lifecycle ($normalInvalidEntries.Count -eq 0) 'Normal collection contains flat PSCustomObject manifest entries, not a nested array.'

    $assertBaselineEntry=Join-Path $BaselineWorkspaceRoot 'Start_LocalAI.bat'
    Assert-Lifecycle (Test-Path -LiteralPath $assertBaselineEntry -PathType Leaf) 'Canonical main baseline contains the LocalAI workspace entry point.'
    $mainRuntimePath=Join-Path $BaselineWorkspaceRoot 'Launcher\Modules\RuntimeManager\run.ps1'
    $mainKoboldPath=Join-Path $BaselineWorkspaceRoot 'Launcher\Modules\KoboldCpp\run.ps1'
    Assert-Lifecycle ((Get-GitBlobSha1 -Path $mainRuntimePath) -eq 'f779e33e215e78d660cfef96b22e46131c4a8734') 'Windows checkout RuntimeManager source resolves to the exact canonical-main Git blob.'
    Assert-Lifecycle ((Get-GitBlobSha1 -Path $mainKoboldPath) -eq '9e50ed7c1dcb5d9a095fb543b5197ee8f5d41c43') 'Windows checkout KoboldCpp source resolves to the exact canonical-main Git blob.'
    $cleanTarget=Join-Path $testRoot 'clean-install-target'
    Copy-WorkspaceFixture -Source $BaselineWorkspaceRoot -Destination $cleanTarget
    $cleanExit=Invoke-InstallerProcess -InstallerPath $installer -TargetRoot $cleanTarget
    Assert-Lifecycle ($cleanExit -eq 0) ('Clean install against a disposable canonical-main workspace exits 0 (exit '+$cleanExit+').')
    foreach($entry in $manifestFiles){
        $relative=([string]$entry.Path).Replace('/','\')
        $actual=Get-Sha256 (Join-Path $cleanTarget $relative)
        Assert-Lifecycle ($actual -eq ([string]$entry.Sha256).ToLowerInvariant()) ('Clean install payload hash: '+$relative)
    }
    $firstInstallTimes=@{}
    foreach($entry in $manifestFiles){
        $relative=([string]$entry.Path).Replace('/','\')
        $firstInstallTimes[$relative.ToLowerInvariant()]=(Get-Item -LiteralPath (Join-Path $cleanTarget $relative)).LastWriteTimeUtc.Ticks
    }
    $backupCountBefore=Get-BackupFolderCount -Root $cleanTarget
    $secondExit=Invoke-InstallerProcess -InstallerPath $installer -TargetRoot $cleanTarget
    Assert-Lifecycle ($secondExit -eq 0) ('Second install exits 0 (exit '+$secondExit+').')
    Assert-Lifecycle ((Get-BackupFolderCount -Root $cleanTarget) -eq $backupCountBefore) 'Idempotent second install creates no additional backup directory.'
    foreach($entry in $manifestFiles){
        $relative=([string]$entry.Path).Replace('/','\')
        $path=Join-Path $cleanTarget $relative
        Assert-Lifecycle ((Get-Sha256 $path) -eq ([string]$entry.Sha256).ToLowerInvariant()) ('Second-install hash remains stable: '+$relative)
        Assert-Lifecycle ((Get-Item -LiteralPath $path).LastWriteTimeUtc.Ticks -eq $firstInstallTimes[$relative.ToLowerInvariant()]) ('Second install does not rewrite payload timestamps: '+$relative)
    }

    $rollbackTarget=Join-Path $testRoot 'rollback-target'
    Copy-WorkspaceFixture -Source $BaselineWorkspaceRoot -Destination $rollbackTarget
    $beforeRollback=Get-ManifestState -Root $rollbackTarget -Files $manifestFiles
    $priorTestMode=$env:LOCALAI_EXECUTION_CAMPAIGN_INSTALLER_TEST_MODE
    try{
        $env:LOCALAI_EXECUTION_CAMPAIGN_INSTALLER_TEST_MODE='1'
        $rollbackExit=Invoke-InstallerProcess -InstallerPath $installer -TargetRoot $rollbackTarget -InterruptAfter 5
    }finally{
        if($null -eq $priorTestMode){Remove-Item Env:\LOCALAI_EXECUTION_CAMPAIGN_INSTALLER_TEST_MODE -ErrorAction SilentlyContinue}
        else{$env:LOCALAI_EXECUTION_CAMPAIGN_INSTALLER_TEST_MODE=$priorTestMode}
    }
    Assert-Lifecycle ($rollbackExit -ne 0) 'Injected interruption is surfaced as a failed install.'
    $afterRollback=Get-ManifestState -Root $rollbackTarget -Files $manifestFiles
    foreach($key in $beforeRollback.Keys){
        Assert-Lifecycle ($afterRollback[$key] -eq $beforeRollback[$key]) ('Interrupted install restores original file state: '+$key)
    }
    $temporaryFiles=@(Get-ChildItem -LiteralPath $rollbackTarget -File -Recurse -Force | Where-Object {$_.Name -like '*.install.tmp' -or $_.Name -like '*.rollback.tmp'})
    Assert-Lifecycle ($temporaryFiles.Count -eq 0) 'Interrupted install leaves no temporary replacement or rollback files.'

    Write-Host ''
    Write-Host ('WINDOWS POWERSHELL 5.1 INSTALLER LIFECYCLE PASS COUNT: '+$script:Pass) -ForegroundColor Cyan
    Write-Host 'Exact-pair positive preserve-only apply and partial-pair negative fail-closed transactions completed against disposable workspaces.' -ForegroundColor Green
}finally{
    if(Test-Path -LiteralPath $testRoot){Remove-Item -LiteralPath $testRoot -Recurse -Force}
}
