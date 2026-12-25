[CmdletBinding()]
param(
    [string]$WorkspaceRoot = '',
    [switch]$PreflightOnly
)
$ErrorActionPreference='Stop'
if([string]::IsNullOrWhiteSpace($WorkspaceRoot)){
    $defaultRoot='C:\LocalAI'
    $answer=Read-Host ("LocalAI workspace path [{0}]" -f $defaultRoot)
    if([string]::IsNullOrWhiteSpace($answer)){$WorkspaceRoot=$defaultRoot}else{$WorkspaceRoot=$answer.Trim().Trim('"')}
}
$rootPath=[System.IO.Path]::GetFullPath($WorkspaceRoot)
$payload=Join-Path $PSScriptRoot 'Payload'
$manifestPath=Join-Path $payload 'UpdateManifest.json'
$packageId='LocalAI_BenchmarkMenu_v0.7'
$requiredFiles=@(
    'Launcher/Core/Launcher.ps1',
    'Launcher/Modules/PipelineRunner/run.ps1',
    'Launcher/Modules/PipelineRunner/module.json',
    'Launcher/Modules/BenchmarkCampaigns/run.ps1',
    'Launcher/Modules/BenchmarkCampaigns/module.json',
    'Launcher/Engine/Diagnostics/Test-BenchmarkCampaignV0160.ps1',
    'Launcher/Engine/Diagnostics/Test-LauncherMenuOverhaul.ps1',
    'Config/Pipelines/Kestrel_Shelf_Benchmark_Council_Gemma_Validated.json',
    'Config/Pipelines/Kestrel_Shelf_Benchmark_Gemma_NemotronDualSpecialists_v0151.json',
    'Config/Pipelines/Kestrel_Shelf_Benchmark_Gemma_NemotronTimeline_PhiNPC_v0151.json',
    'Config/Pipelines/Kestrel_Shelf_Benchmark_Gemma_Phi_Specialists_v0150.json'
)
# Only exact known pre-overhaul files are accepted as upgrade sources.
# The v0.17.0 standalone runner/module are deliberately outside this package.
$baselineHashes=@{
    'launcher/core/launcher.ps1'=@('1e6267700a63aa42b1fba69b25730296fc03b1ecaed568dc68f4190028218530')
    'launcher/modules/pipelinerunner/run.ps1'=@(
        '795e28c375aa8f74e54727a12f0c1b4fdb1e54af471979294b4aefa7cfb5fb2c',
        '765a3995551a3c916bab647f9b934b63f04e9f4c9ad9eb51586228ff1d2b1a4e'
    )
    'launcher/modules/pipelinerunner/module.json'=@('28b2f196238660df3a482e685b11a8e8c07a01513d09073ba1b5911c19ef461d')
    'launcher/engine/diagnostics/test-benchmarkcampaignv0160.ps1'=@(
        '23782b57e25632a2129eaabe9313514ce01fb4065a85d63e0f3ead712b32a0ce',
        '8f43340ef394c0758f9178deb9b3ca8ab9a70f799ac82be5dbd6e898c94d8987'
    )
    'config/pipelines/kestrel_shelf_benchmark_council_gemma_validated.json'=@('2bb63272fe2dccb77b98cd5e09af2861ea05624fa2268a64c6274455fab7d1d1')
    'config/pipelines/kestrel_shelf_benchmark_gemma_nemotrondualspecialists_v0151.json'=@('85d9d57e8848dd81fd5cca4a567d94e1679b2d5a34acdc67581d709e460fdee0')
    'config/pipelines/kestrel_shelf_benchmark_gemma_nemotrontimeline_phinpc_v0151.json'=@('fb4fd3b2c898e9505d4fc348565798074da6ffaa01effbf2d4a36519cfe93040')
    'config/pipelines/kestrel_shelf_benchmark_gemma_phi_specialists_v0150.json'=@('4518f150a0342bcd6555a6ca7367e9bc05c2c5e421575be3d178b0b6d907885f')
}
$optionalMissing=@(
    'launcher/engine/diagnostics/test-benchmarkcampaignv0160.ps1',
    'launcher/modules/benchmarkcampaigns/run.ps1',
    'launcher/modules/benchmarkcampaigns/module.json',
    'launcher/engine/diagnostics/test-launchermenuoverhaul.ps1'
)
function Get-FileSha256([string]$Path){
    if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){return ''}
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}
function Get-NormalizedTextSha256([string]$Path){
    if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){return ''}
    $value=[System.IO.File]::ReadAllText($Path,[System.Text.Encoding]::UTF8)
    if($value.Length -gt 0 -and [int]$value[0] -eq 65279){$value=$value.Substring(1)}
    $value=$value.Replace("`r`n","`n").Replace("`r","`n")
    $bytes=[System.Text.Encoding]::UTF8.GetBytes($value)
    $sha=[System.Security.Cryptography.SHA256]::Create()
    try{return ([BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-','').ToLowerInvariant()}
    finally{$sha.Dispose()}
}
function Get-SafeRelativePath([string]$Value){
    $relative=$Value.Replace('/','\')
    if([string]::IsNullOrWhiteSpace($relative) -or [System.IO.Path]::IsPathRooted($relative) -or $relative -match '(^|\\)\.\.(\\|$)' -or $relative -match ':' -or $relative.StartsWith('\')){
        throw ('Unsafe package path: '+$Value)
    }
    return $relative
}
function Invoke-InstallerRegression([string]$ScriptPath){
    $powershellExe=Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
    if(-not(Test-Path -LiteralPath $powershellExe -PathType Leaf)){throw 'Windows PowerShell 5.1 executable was not found.'}
    $arguments=@('-NoProfile','-ExecutionPolicy','Bypass','-File',('"{0}"' -f $ScriptPath),'-WorkspaceRoot',('"{0}"' -f $rootPath))
    $process=Start-Process -FilePath $powershellExe -ArgumentList ($arguments -join ' ') -WorkingDirectory $rootPath -Wait -PassThru -NoNewWindow
    if([int]$process.ExitCode -ne 0){throw ('Regression test failed with exit code {0}: {1}' -f $process.ExitCode,$ScriptPath)}
}
if(-not(Test-Path -LiteralPath $rootPath -PathType Container)){throw ('Workspace folder not found: '+$rootPath)}
if(-not(Test-Path -LiteralPath $manifestPath -PathType Leaf)){throw ('Package manifest missing: '+$manifestPath)}
foreach($dependency in @(
    'Start_LocalAI.bat',
    'Config\Launcher.json',
    'Launcher\Core\Launcher.ps1',
    'Launcher\Modules\PipelineRunner\run.ps1',
    'Launcher\Modules\PipelineRunner\module.json',
    'Launcher\Engine\PipelineEngine.ps1'
)){
    if(-not(Test-Path -LiteralPath (Join-Path $rootPath $dependency))){throw ('Required LocalAI dependency is missing: '+$dependency+'. No files have been modified.')}
}
$manifest=Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
if([int]$manifest.SchemaVersion -ne 1 -or [string]$manifest.PackageId -ne $packageId){throw 'Package manifest identity/schema mismatch.'}
$entries=@($manifest.Files)
if($entries.Count -ne $requiredFiles.Count){throw ('Manifest file count mismatch. Expected {0}, found {1}.' -f $requiredFiles.Count,$entries.Count)}
$manifestHashes=@{}
foreach($entry in $entries){
    $relative=Get-SafeRelativePath ([string]$entry.Path)
    $key=$relative.Replace('\','/').ToLowerInvariant()
    if($manifestHashes.ContainsKey($key)){throw ('Duplicate package path: '+$relative)}
    if($requiredFiles -notcontains $relative.Replace('\','/')){throw ('Unapproved package path: '+$relative)}
    $source=Join-Path $payload $relative
    if(-not(Test-Path -LiteralPath $source -PathType Leaf)){throw ('Payload file missing: '+$relative)}
    $length=[long](Get-Item -LiteralPath $source).Length
    $sha=[string]$entry.Sha256
    if($length -ne [long]$entry.Length -or $sha -notmatch '^[0-9a-fA-F]{64}$' -or (Get-FileSha256 $source) -ne $sha.ToLowerInvariant()){
        throw ('Payload length or SHA-256 mismatch: '+$relative)
    }
    if($relative -like '*.ps1'){
        foreach($byte in [System.IO.File]::ReadAllBytes($source)){if($byte -gt 127){throw ('PowerShell payload must be ASCII-only: '+$relative)}}
        $tokens=$null;$parseErrors=$null
        [void][System.Management.Automation.Language.Parser]::ParseFile($source,[ref]$tokens,[ref]$parseErrors)
        if(@($parseErrors).Count -gt 0){throw ('PowerShell syntax error in {0}: {1}' -f $relative,(@($parseErrors|ForEach-Object{$_.Message}) -join '; '))}
    }
    if($relative -like '*.json'){[void](Get-Content -LiteralPath $source -Raw -Encoding UTF8 | ConvertFrom-Json)}
    $manifestHashes[$key]=$sha.ToLowerInvariant()
}
foreach($required in $requiredFiles){
    if(-not $manifestHashes.ContainsKey($required.ToLowerInvariant())){throw ('Required file omitted from manifest: '+$required)}
}
$actualPayload=@(Get-ChildItem -LiteralPath $payload -File -Recurse -Force | Where-Object {$_.Name -ne 'UpdateManifest.json'} | ForEach-Object {$_.FullName.Substring($payload.Length).TrimStart('\','/').Replace('\','/')})
$expectedSet=@{};foreach($item in $requiredFiles){$expectedSet[$item.ToLowerInvariant()]=$true}
$actualSet=@{};foreach($item in $actualPayload){$actualSet[$item.ToLowerInvariant()]=$true}
$missing=@($requiredFiles | Where-Object {-not $actualSet.ContainsKey($_.ToLowerInvariant())})
$unexpected=@($actualPayload | Where-Object {-not $expectedSet.ContainsKey($_.ToLowerInvariant())})
if($missing.Count -gt 0 -or $unexpected.Count -gt 0){throw ('Payload inventory mismatch. Missing={0}; unexpected={1}' -f ($missing -join ','),($unexpected -join ','))}

$baselineMismatches=New-Object System.Collections.ArrayList
foreach($key in $baselineHashes.Keys){
    $destination=Join-Path $rootPath ($key.Replace('/','\'))
    $current=Get-FileSha256 $destination
    $payloadHash=$manifestHashes[$key]
    if($current -eq $payloadHash){continue}
    if([string]::IsNullOrWhiteSpace($current)){
        if($optionalMissing -contains $key){continue}
        [void]$baselineMismatches.Add(('{0} | required current file is missing' -f $key))
    }else{
        $normalizedCurrent=Get-NormalizedTextSha256 $destination
        if($baselineHashes[$key] -notcontains $normalizedCurrent){
            [void]$baselineMismatches.Add(('{0} | current normalized text SHA-256={1} | accepted={2}' -f $key,$normalizedCurrent,($baselineHashes[$key] -join ', ')))
        }
    }
}
foreach($entry in $entries){
    $key=([string]$entry.Path).Replace('\','/').ToLowerInvariant()
    $destination=Join-Path $rootPath ([string]$entry.Path).Replace('/','\')
    $current=Get-FileSha256 $destination
    $newHash=[string]$entry.Sha256
    if($current -eq $newHash.ToLowerInvariant()){continue}
    if($current -eq ''){continue}
    if($baselineHashes.ContainsKey($key)){
        $normalizedCurrent=Get-NormalizedTextSha256 $destination
        if($baselineHashes[$key] -contains $normalizedCurrent){continue}
    }
    [void]$baselineMismatches.Add(('{0} | unrecognized existing file SHA-256={1}' -f $key,$current))
}
if($baselineMismatches.Count -gt 0){
    throw ('Unsupported workspace file version(s). No files have been modified:'+ [Environment]::NewLine + ' - ' + ($baselineMismatches -join ([Environment]::NewLine + ' - ')))
}
$runnerText=Get-Content -LiteralPath (Join-Path $payload 'Launcher\Modules\PipelineRunner\run.ps1') -Raw -Encoding UTF8
$campaignText=Get-Content -LiteralPath (Join-Path $payload 'Launcher\Modules\BenchmarkCampaigns\run.ps1') -Raw -Encoding UTF8
if($runnerText -notmatch '\[switch\]\$OpenBenchmarkCampaign' -or $runnerText -notmatch 'ThermalConsecutiveHeavyRuns = 0' -or $campaignText -notmatch '-OpenBenchmarkCampaign'){
    throw 'Menu payload is missing the direct campaign route or thermal-state initialization.'
}
if($PreflightOnly){
    Write-Host 'PRE-FLIGHT PASSED. No workspace files were modified.' -ForegroundColor Green
    Write-Host ('Validated {0} payload files, exact hashes and supported upgrade sources.' -f $entries.Count)
    exit 0
}
$stamp=Get-Date -Format 'yyyyMMdd-HHmmss'
$backupRoot=Join-Path $rootPath ('Backups\LocalAI_BenchmarkMenu_v0.7\'+$stamp)
New-Item -ItemType Directory -Path $backupRoot -Force | Out-Null
$touched=New-Object System.Collections.ArrayList
try{
    foreach($entry in $entries){
        $relative=([string]$entry.Path).Replace('/','\')
        $source=Join-Path $payload $relative
        $destination=[System.IO.Path]::GetFullPath((Join-Path $rootPath $relative))
        $rootPrefix=$rootPath.TrimEnd('\')+'\'
        if(-not $destination.StartsWith($rootPrefix,[System.StringComparison]::OrdinalIgnoreCase)){throw ('Install path escapes LocalAI workspace: '+$relative)}
        $directory=Split-Path -Parent $destination
        if(-not(Test-Path -LiteralPath $directory -PathType Container)){New-Item -ItemType Directory -Path $directory -Force | Out-Null}
        $expectedHash=([string]$entry.Sha256).ToLowerInvariant()
        $backup=''
        if(Test-Path -LiteralPath $destination -PathType Leaf){
            $backup=Join-Path $backupRoot $relative
            $backupDirectory=Split-Path -Parent $backup
            if(-not(Test-Path -LiteralPath $backupDirectory -PathType Container)){New-Item -ItemType Directory -Path $backupDirectory -Force | Out-Null}
            Copy-Item -LiteralPath $destination -Destination $backup -Force
        }
        [void]$touched.Add([pscustomobject]@{Destination=$destination;Backup=$backup;HadOriginal=($backup -ne '');ExpectedInstalledHash=$expectedHash})
        $temporary=$destination+'.'+[Guid]::NewGuid().ToString('N')+'.install.tmp'
        Copy-Item -LiteralPath $source -Destination $temporary -Force
        Move-Item -LiteralPath $temporary -Destination $destination -Force
        if((Get-FileSha256 $destination) -ne $expectedHash){throw ('Post-copy hash mismatch: '+$relative)}
        Write-Host ('Installed: '+$relative) -ForegroundColor Green
    }
    Invoke-InstallerRegression -ScriptPath (Join-Path $rootPath 'Launcher\Engine\Diagnostics\Test-BenchmarkCampaignV0160.ps1')
    Invoke-InstallerRegression -ScriptPath (Join-Path $rootPath 'Launcher\Engine\Diagnostics\Test-LauncherMenuOverhaul.ps1')
    Write-Host ''
    Write-Host 'LocalAI Benchmark Menu v0.7 installed and regression-checked.' -ForegroundColor Green
    Write-Host 'The v0.17.0 standalone benchmark runner/module and all existing queue/archive files were left untouched.' -ForegroundColor Cyan
    Write-Host ('Backup folder: {0}' -f $backupRoot) -ForegroundColor DarkGray
    Write-Host 'Restart Start_LocalAI.bat. Select Benchmark Campaign Center from the main menu.' -ForegroundColor Cyan
}catch{
    $installError=$_.Exception.Message
    Write-Host ('INSTALL FAILED: '+$installError) -ForegroundColor Red
    Write-Host 'Attempting rollback of only files changed by this installer.' -ForegroundColor Yellow
    for($index=$touched.Count-1;$index -ge 0;$index--){
        $item=$touched[$index]
        try{
            $currentHash=Get-FileSha256 $item.Destination
            if($currentHash -ne $item.ExpectedInstalledHash){Write-Warning ('Rollback skipped because destination changed after installation: '+$item.Destination);continue}
            if($item.HadOriginal -and (Test-Path -LiteralPath $item.Backup -PathType Leaf)){
                $restoreTemp=$item.Destination+'.'+[Guid]::NewGuid().ToString('N')+'.rollback.tmp'
                Copy-Item -LiteralPath $item.Backup -Destination $restoreTemp -Force
                Move-Item -LiteralPath $restoreTemp -Destination $item.Destination -Force
            }else{
                Remove-Item -LiteralPath $item.Destination -Force
            }
        }catch{Write-Warning ('Rollback failed for '+$item.Destination+': '+$_.Exception.Message)}
    }
    throw $installError
}
