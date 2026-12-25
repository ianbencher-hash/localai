[CmdletBinding()]
param(
    [string]$WorkspaceRoot='',
    [switch]$PreflightOnly
)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
if([string]::IsNullOrWhiteSpace($WorkspaceRoot)){
    $defaultRoot='C:\LocalAI'
    $answer=Read-Host ("LocalAI workspace path [{0}]" -f $defaultRoot)
    if([string]::IsNullOrWhiteSpace($answer)){$WorkspaceRoot=$defaultRoot}else{$WorkspaceRoot=$answer.Trim().Trim('"')}
}
$rootPath=[System.IO.Path]::GetFullPath($WorkspaceRoot)
$payload=Join-Path $PSScriptRoot 'Payload'
$manifestPath=Join-Path $payload 'UpdateManifest.json'
$packageId='LocalAI_BenchmarkCampaign_v0.6'
$requiredFiles=@(
    'Launcher/Engine/Benchmarks/StandaloneBenchmarkUtilities.ps1',
    'Launcher/Engine/PipelineEngine.ps1',
    'Launcher/Engine/Compute/ThermalPacing.ps1',
    'Launcher/Modules/StandaloneBenchmarks/run.ps1',
    'Launcher/Modules/StandaloneBenchmarks/module.json',
    'Launcher/Modules/PipelineRunner/run.ps1',
    'Launcher/Engine/Diagnostics/Test-ThermalPacing.ps1',
    'Launcher/Engine/Diagnostics/Test-MatchedPipelinePilot.ps1',
    'Launcher/Engine/Diagnostics/Test-BenchmarkCampaignV0160.ps1',
    'Config/Pipelines/Pilot_Kestrel_GemmaControl_v0160.json',
    'Config/Pipelines/Pilot_Kestrel_PhiSpecialists_v0160.json',
    'Config/Pipelines/Pilot_Causal_GemmaDirect_v0160.json',
    'Config/Pipelines/Pilot_Causal_DeepSeekTraceGemma_v0160.json',
    'Config/Pipelines/Pilot_Semantic_GemmaDirect_v0160.json',
    'Config/Pipelines/Pilot_Semantic_PhiGemma_v0160.json',
    'Config/Benchmarks/Pipelines/Matched_MultiModel_Support_Pilot_v0160.json'
)
$baselineHashes=@{
    'launcher/engine/benchmarks/standalonebenchmarkutilities.ps1'='25825e3ed48fe17cd891a2a6a1f762db9dc6c8c4b01f7fc83ce4e82e13d1d335'
    'launcher/engine/pipelineengine.ps1'='08b8c922af5af79ea42392de2ce3bff56c2eefa6'
    'launcher/modules/standalonebenchmarks/run.ps1'='75dd3925f7ea7629eaa212b105acfe05d9a08862e2de0877f7231458a77fd2a'
    'launcher/modules/standalonebenchmarks/module.json'='34afe275648a7867a8d621187dd220963e2f6d7fe086fea8f947905110f84eb01'
    'launcher/modules/pipelinerunner/run.ps1'='795e28c375aa8f74e54727a12f0c1b4fdb1e54af471979294b4aefa7cfb5fb2c'
}
function Get-FileSha256([string]$Path){
    if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){return ''}
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}
function Get-Json([string]$Path){
    try{return (Get-Content -LiteralPath $Path -Raw -Encoding UTF8|ConvertFrom-Json -ErrorAction Stop)}
    catch{throw ("Invalid JSON: {0} | {1}" -f $Path,$_.Exception.Message)}
}
function Get-SafeRelativePath([string]$Value){
    $relative=$Value.Replace('/','\')
    if([string]::IsNullOrWhiteSpace($relative) -or [System.IO.Path]::IsPathRooted($relative) -or $relative -match '(^|\\)\.\.(\\|$)' -or $relative -match ':' -or $relative.StartsWith('\')){throw ("Unsafe payload path: "+$Value)}
    return $relative
}
function Invoke-InstallerRegression([string]$ScriptPath){
    $powershellExe=Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
    if(-not(Test-Path -LiteralPath $powershellExe -PathType Leaf)){throw 'Windows PowerShell 5.1 executable was not found.'}
    $arguments=@('-NoProfile','-ExecutionPolicy','Bypass','-File',('"{0}"' -f $ScriptPath),'-WorkspaceRoot',('"{0}"' -f $rootPath))
    $process=Start-Process -FilePath $powershellExe -ArgumentList ($arguments -join ' ') -WorkingDirectory $rootPath -Wait -PassThru -NoNewWindow
    if([int]$process.ExitCode -ne 0){throw ("Regression test failed with exit code {0}: {1}" -f $process.ExitCode,$ScriptPath)}
}
if(-not(Test-Path -LiteralPath $rootPath -PathType Container)){throw ("Workspace folder not found: "+$rootPath)}
if(-not(Test-Path -LiteralPath $manifestPath -PathType Leaf)){throw ("Package manifest is missing: "+$manifestPath)}
foreach($dependency in @(
    'Start_LocalAI.bat',
    'Config\Launcher.json',
    'Config\GenerationProfiles\KoboldCpp',
    'Launcher\Engine\PipelineEngine.ps1',
    'Launcher\Modules\PipelineRunner\module.json',
    'Launcher\Modules\RuntimeManager\run.ps1',
    'Launcher\Modules\KoboldCpp\run.ps1'
)){
    if(-not(Test-Path -LiteralPath (Join-Path $rootPath $dependency))){throw ("Required LocalAI dependency missing: "+$dependency)}
}
$manifest=Get-Json $manifestPath
if([int]$manifest.SchemaVersion -ne 1 -or [string]$manifest.PackageId -ne $packageId){throw 'Package manifest identity/schema mismatch.'}
$entries=@($manifest.Files)
if($entries.Count -ne $requiredFiles.Count){throw ("Manifest file count mismatch. Expected {0}, found {1}." -f $requiredFiles.Count,$entries.Count)}
$manifestHashes=@{}
foreach($entry in $entries){
    $relative=Get-SafeRelativePath ([string]$entry.Path)
    $key=$relative.Replace('\','/').ToLowerInvariant()
    if($manifestHashes.ContainsKey($key)){throw ("Duplicate payload path: "+$relative)}
    if($requiredFiles -notcontains $relative.Replace('\','/')){throw ("Unapproved payload path: "+$relative)}
    $source=Join-Path $payload $relative
    if(-not(Test-Path -LiteralPath $source -PathType Leaf)){throw ("Payload file missing: "+$relative)}
    $length=[long](Get-Item -LiteralPath $source).Length
    $sha=[string]$entry.Sha256
    if($length -ne [long]$entry.Length){throw ("Payload length mismatch: "+$relative)}
    if($sha -notmatch '^[0-9a-fA-F]{64}$' -or (Get-FileSha256 $source) -ne $sha.ToLowerInvariant()){throw ("Payload SHA-256 mismatch: "+$relative)}
    if($relative -like '*.ps1'){
        foreach($byte in [System.IO.File]::ReadAllBytes($source)){if($byte -gt 127){throw ("PowerShell file must be ASCII-only: "+$relative)}}
        $tokens=$null;$parseErrors=$null
        [void][System.Management.Automation.Language.Parser]::ParseFile($source,[ref]$tokens,[ref]$parseErrors)
        if(@($parseErrors).Count -gt 0){throw ("PowerShell syntax error in payload {0}: {1}" -f $relative,(@($parseErrors|ForEach-Object{$_.Message}) -join '; '))}
    }
    if($relative -like '*.json'){[void](Get-Json $source)}
    $manifestHashes[$key]=$sha.ToLowerInvariant()
}
foreach($required in $requiredFiles){
    if(-not $manifestHashes.ContainsKey($required.ToLowerInvariant())){throw ("Required payload omitted from manifest: "+$required)}
}
$actualPayload=@(Get-ChildItem -LiteralPath $payload -File -Recurse -Force|Where-Object{$_.Name -ne 'UpdateManifest.json'}|ForEach-Object{$_.FullName.Substring($payload.Length).TrimStart('\','/').Replace('\','/')})
$expectedSet=@{};foreach($r in $requiredFiles){$expectedSet[$r.ToLowerInvariant()]=$true}
$actualSet=@{};foreach($r in $actualPayload){$actualSet[$r.ToLowerInvariant()]=$true}
$missing=@($requiredFiles|Where-Object{-not $actualSet.ContainsKey($_.ToLowerInvariant())})
$unexpected=@($actualPayload|Where-Object{-not $expectedSet.ContainsKey($_.ToLowerInvariant())})
if($missing.Count -gt 0 -or $unexpected.Count -gt 0){throw ("Payload inventory mismatch. Missing={0}; unmanifested={1}" -f ($missing -join ','),($unexpected -join ','))}

foreach($key in $baselineHashes.Keys){
    $destination=Join-Path $rootPath ($key.Replace('/','\'))
    $current=Get-FileSha256 $destination
    $approved=@($baselineHashes[$key],$manifestHashes[$key])
    if($approved -notcontains $current){throw ("Refusing unsupported workspace version for {0}. Current SHA-256: {1}" -f $key,$current)}
}
foreach($entry in $entries){
    $relative=([string]$entry.Path).Replace('/','\')
    $destination=Join-Path $rootPath $relative
    $current=Get-FileSha256 $destination
    $newHash=[string]$entry.Sha256
    if($current -ne '' -and $current -ne $newHash.ToLowerInvariant() -and -not $baselineHashes.ContainsKey(([string]$entry.Path).ToLowerInvariant())){
        throw ("Refusing to overwrite an unrecognized existing file: "+$relative)
    }
}
$runnerText=Get-Content -LiteralPath (Join-Path $payload 'Launcher\Modules\PipelineRunner\run.ps1') -Raw -Encoding UTF8
$standaloneText=Get-Content -LiteralPath (Join-Path $payload 'Launcher\Modules\StandaloneBenchmarks\run.ps1') -Raw -Encoding UTF8
if($runnerText -notmatch 'Invoke-PipelineBenchmarkCampaign' -or $runnerText -notmatch 'ReasoningSourceRequired' -or $runnerText -notmatch 'BenchmarkOnly'){throw 'Pipeline pilot runner is missing its campaign, benchmark-menu or trace-source safeguards.'}
if($standaloneText -notmatch 'Get-LocalAIThermalPacingDecision' -or $standaloneText -notmatch 'RequestedPostRunIdleSeconds' -or $standaloneText -notmatch 'PostRunIdlePolicy'){throw 'Standalone runner is missing adaptive thermal pacing integration.'}
if($PreflightOnly){
    Write-Host 'PRE-FLIGHT PASSED. No workspace files were modified.' -ForegroundColor Green
    Write-Host ('Validated {0} payload files and all supported baseline hashes.' -f $entries.Count)
    exit 0
}

$stamp=Get-Date -Format 'yyyyMMdd-HHmmss'
$backupRoot=Join-Path $rootPath ('Backups\LocalAI_BenchmarkCampaign_v0.6\'+$stamp)
New-Item -ItemType Directory -Path $backupRoot -Force|Out-Null
$touched=New-Object System.Collections.ArrayList
try{
    foreach($entry in $entries){
        $relative=([string]$entry.Path).Replace('/','\')
        $source=Join-Path $payload $relative
        $destination=[System.IO.Path]::GetFullPath((Join-Path $rootPath $relative))
        $rootPrefix=$rootPath.TrimEnd('\')+'\'
        if(-not $destination.StartsWith($rootPrefix,[System.StringComparison]::OrdinalIgnoreCase)){throw ("Install path escapes LocalAI workspace: "+$relative)}
        $directory=Split-Path -Parent $destination
        if(-not(Test-Path -LiteralPath $directory -PathType Container)){New-Item -ItemType Directory -Path $directory -Force|Out-Null}
        $expectedHash=([string]$entry.Sha256).ToLowerInvariant()
        $backup=''
        if(Test-Path -LiteralPath $destination -PathType Leaf){
            $backup=Join-Path $backupRoot $relative
            $backupDirectory=Split-Path -Parent $backup
            if(-not(Test-Path -LiteralPath $backupDirectory -PathType Container)){New-Item -ItemType Directory -Path $backupDirectory -Force|Out-Null}
            Copy-Item -LiteralPath $destination -Destination $backup -Force
        }
        [void]$touched.Add([pscustomobject]@{Destination=$destination;Backup=$backup;HadOriginal=($backup -ne '');ExpectedInstalledHash=$expectedHash})
        $temporary=$destination+'.'+[Guid]::NewGuid().ToString('N')+'.install.tmp'
        Copy-Item -LiteralPath $source -Destination $temporary -Force
        Move-Item -LiteralPath $temporary -Destination $destination -Force
        if((Get-FileSha256 $destination) -ne ([string]$entry.Sha256).ToLowerInvariant()){throw ("Post-copy hash mismatch: "+$relative)}
        Write-Host ("Installed: "+$relative) -ForegroundColor Green
    }
    Invoke-InstallerRegression -ScriptPath (Join-Path $rootPath 'Launcher\Engine\Diagnostics\Test-BenchmarkCampaignV0160.ps1')
    Invoke-InstallerRegression -ScriptPath (Join-Path $rootPath 'Launcher\Engine\Diagnostics\Test-MatchedPipelinePilot.ps1')
    Invoke-InstallerRegression -ScriptPath (Join-Path $rootPath 'Launcher\Engine\Diagnostics\Test-ThermalPacing.ps1')
    Write-Host ''
    Write-Host 'LocalAI Benchmark Campaign v0.6 installed and regression-checked.' -ForegroundColor Green
    Write-Host ('Backup folder: {0}' -f $backupRoot) -ForegroundColor DarkGray
    Write-Host 'Restart Start_LocalAI.bat before opening the benchmark modules.' -ForegroundColor Cyan
}catch{
    $installError=$_.Exception.Message
    Write-Host ("INSTALL FAILED: "+$installError) -ForegroundColor Red
    Write-Host 'Attempting rollback of only files changed by this installer.' -ForegroundColor Yellow
    for($index=$touched.Count-1;$index -ge 0;$index--){
        $item=$touched[$index]
        try{
            $currentHash=Get-FileSha256 $item.Destination
            if($currentHash -ne $item.ExpectedInstalledHash){Write-Warning ("Rollback skipped because destination changed after install: "+$item.Destination);continue}
            if($item.HadOriginal -and (Test-Path -LiteralPath $item.Backup -PathType Leaf)){
                $restoreTemp=$item.Destination+'.'+[Guid]::NewGuid().ToString('N')+'.rollback.tmp'
                Copy-Item -LiteralPath $item.Backup -Destination $restoreTemp -Force
                Move-Item -LiteralPath $restoreTemp -Destination $item.Destination -Force
            }elseif(-not $item.HadOriginal){
                Remove-Item -LiteralPath $item.Destination -Force
            }
        }catch{Write-Warning ("Rollback error for {0}: {1}" -f $item.Destination,$_.Exception.Message)}
    }
    throw $installError
}
