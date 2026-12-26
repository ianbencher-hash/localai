[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$BaselineWorkspaceRoot,
    [Parameter(Mandatory=$true)][string]$HistoricalWorkspaceRoot,
    [Parameter(Mandatory=$true)][string]$PackageZip
)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
if($PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSVersion.Minor -ne 1){
    throw ('This lifecycle suite must run under Windows PowerShell 5.1. Current version: '+$PSVersionTable.PSVersion)
}
$BaselineWorkspaceRoot=[System.IO.Path]::GetFullPath($BaselineWorkspaceRoot)
$HistoricalWorkspaceRoot=[System.IO.Path]::GetFullPath($HistoricalWorkspaceRoot)
$PackageZip=[System.IO.Path]::GetFullPath($PackageZip)
if(-not(Test-Path -LiteralPath $BaselineWorkspaceRoot -PathType Container)){throw ('Canonical main workspace is missing: '+$BaselineWorkspaceRoot)}
if(-not(Test-Path -LiteralPath $HistoricalWorkspaceRoot -PathType Container)){throw ('Historical ee71e65 workspace is missing: '+$HistoricalWorkspaceRoot)}
if(-not(Test-Path -LiteralPath $PackageZip -PathType Leaf)){throw ('Package ZIP is missing: '+$PackageZip)}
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
function Get-WorkspaceFileState([string]$Root){
    $state=@{}
    $fullRoot=[System.IO.Path]::GetFullPath($Root).TrimEnd('\')+'\'
    foreach($file in Get-ChildItem -LiteralPath $Root -File -Recurse -Force){
        $relative=$file.FullName.Substring($fullRoot.Length).Replace('\','/').ToLowerInvariant()
        $state[$relative]=Get-Sha256 $file.FullName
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
    Assert-Lifecycle ($manifestFiles.Count -eq 43) 'The package contains the fixed 43-file installer payload.'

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
    Write-Host 'Exact v0.17.0 hash policy and file-filtering logic were unit-tested. Full preserve-only install remains pending the exact user-local runner/module bytes; the repository mirror is not substituted.' -ForegroundColor Yellow
}finally{
    if(Test-Path -LiteralPath $testRoot){Remove-Item -LiteralPath $testRoot -Recurse -Force}
}
