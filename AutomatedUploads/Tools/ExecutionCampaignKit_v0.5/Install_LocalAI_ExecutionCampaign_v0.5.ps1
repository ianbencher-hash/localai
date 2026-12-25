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
$packageId='LocalAI_ExecutionCampaign_v0.5'
$requiredFiles=@(
    'Launcher/Engine/Benchmarks/StandaloneBenchmarkUtilities.ps1',
    'Launcher/Engine/PipelineEngine.ps1',
    'Launcher/Engine/SelectedModelConfiguration.ps1',
    'Launcher/Engine/Compute/ThermalPacing.ps1',
    'Launcher/Modules/StandaloneBenchmarks/run.ps1',
    'Launcher/Modules/StandaloneBenchmarks/module.json',
    'Launcher/Modules/PipelineRunner/run.ps1',
    'Launcher/Engine/Diagnostics/Test-ThermalPacing.ps1',
    'Launcher/Engine/Diagnostics/Test-MatchedPipelinePilot.ps1',
    'Launcher/Engine/Diagnostics/Test-SelectedModelPresetIntegration.ps1',
    'Launcher/Engine/Diagnostics/Test-BenchmarkCampaignV0160.ps1',
    'Config/Pipelines/Pilot_Kestrel_GemmaControl_v0160.json',
    'Config/Pipelines/Pilot_Kestrel_PhiSpecialists_v0160.json',
    'Config/Pipelines/Pilot_Causal_GemmaDirect_v0160.json',
    'Config/Pipelines/Pilot_Causal_DeepSeekTraceGemma_v0160.json',
    'Config/Pipelines/Pilot_Semantic_GemmaDirect_v0160.json',
    'Config/Pipelines/Pilot_Semantic_PhiGemma_v0160.json',
    'Config/Benchmarks/Pipelines/Matched_MultiModel_Support_Pilot_v0160.json',
    'Launcher/Engine/Benchmarks/ExecutionCampaignEngine.ps1',
    'Launcher/Engine/Diagnostics/Test-ExecutionCampaignV05.ps1',
    'Launcher/Modules/ExecutionCampaign/run.ps1',
    'Launcher/Modules/ExecutionCampaign/module.json',
    'Launcher/Modules/RuntimeManager/run.ps1',
    'Launcher/Modules/KoboldCpp/run.ps1',
    'Launcher/Modules/Qwen35Inference/module.json',
    'Launcher/Modules/Qwen35Inference/run.ps1',
    'Launcher/Modules/Qwen35Inference/RustingStrataLifecycle.ps1',
    'Launcher/Modules/Qwen35Inference/Hash_Qwen36Model.ps1',
    'Launcher/Modules/Qwen35Inference/Qwen4RustingStrataLifecycle.ps1',
    'Config/InferenceRuntimes/Qwen35RuntimeRegistry.json',
    'Config/Benchmarks/ExecutionCampaign/ExecutionCampaign_v0.5.json',
    'Config/Benchmarks/ExecutionCampaign/Scenes/BM-TRACE-001.json',
    'Tools/Qwen35RuntimeKit/Download_Qwen35_InferenceRuntimes.ps1',
    'Tools/Qwen35RuntimeKit/Download_Qwen35_InferenceRuntimes.bat',
    'Tools/Qwen35RuntimeKit/Build_RustingStrataExperimental.ps1',
    'Tools/Qwen35RuntimeKit/Build_RustingStrataExperimental.bat',
    'Tools/Qwen35RuntimeKit/README_Qwen35_RuntimeKit.txt'
)
# Keep compatibility keys slash-normalized to match manifest paths; normalize only when joining filesystem paths.
$baselineHashes=@{
    'launcher/engine/benchmarks/standalonebenchmarkutilities.ps1'=@(
        '25825e3ed48fe17cd891a2a6a1f762db9dc6c8c4b01f7fc83ce4e82e13d1d335',
        'c53ed0c32ec9ceba106ee39de6dd9ca3b9faaa1952c57510b6af0ee9f54dc49e',
        'bd365bc4a7ae9e7061f586d673fa0754ddc012fb997f7b1f317e3df7b85a682c',
        '1ba293c463091172c057d788e2c23569ff3d318392b5a51cf2a773282b07588d'
    )
    'launcher/engine/pipelineengine.ps1'=@(
        '73f0e7e391db59a005a2fa5a9c6f91fa7a4f6dc099dc67cc1ff609ce9b593d44',
        'ed21b630dbedf5ff597aabdd20eef1dca23d45bab6bacf0571a5a3f6423a28bc',
        '1fc48219bc9865229a744f4b3460f02372cea98770fa75359e1dee33f34c6293',
        'a34b9d03990655ad7672f4e8172036cd571204af2e09e93edcfde61c65323290'
    )
    'launcher/modules/standalonebenchmarks/run.ps1'=@(
        '75dd3925f7ea7629e9aa212b105acfe05d9a08862e2de0877f7231458a77fd2a',
        '24e5029fce1b0da2e4e8e18980f483e5008048c1d200b6e95da57aa62b9f38e7',
        'da35813009fa7bc5d476c7095cd16bfc4ef172705e06368903a9a2b44c33097d',
        '244524d2eb05807af8294bb10659236bef36ed648e88977757e4d992df3b3484',
        '2c0cefec6126ba63c25939134086d4eac37ae3deb550091c46e7a60e2d5cf21d'
    )
    'launcher/modules/standalonebenchmarks/module.json'=@(
        '34afe275648a786b3a621187dd220963e2f6d7fe086fea8f947905110f84eb01',
        '0f4396df9b78f74272c69fa6c1841820730f9bf9687407522160c958a506090c',
        '3bde04964d23a09e617a67e39499bc9b42adccd7ce15d3facf653080fb6ca1ba',
        '0434596ddb598dc577bc0c4c8b0234b16dbe8a039ada9a71ecb42ef35c8c5c23',
        'c94af540ebabbabe2ca5a42e98a65ae137642d95f810cca2d29929c55726bfad'
    )
    'launcher/modules/pipelinerunner/run.ps1'=@(
        '795e28c375aa8f74e54727a12f0c1b4fdb1e54af471979294b4aefa7cfb5fb2c',
        '4ef22f8c7a75329ef1f2d13b037804e52dc74eed454fd010804e4059f49f585a',
        'e6e9b1083648a9a56adec2bd47769f26ff47d83325f8f8ebbd15c0e05a6bf032',
        '1673a4047850285b840eb8ffb6c3def29410e008977d328e92bf9e4242e69ae2',
        # Exact prior SingleModelLaunchQualification variant reviewed from the user's workspace.
        # Accepted only because this package installs the newer runner with the verified bridge and v0.6 safeguards.
        'e6fadc70639ec515fd98edbada48e0bd16c2069610c77991dbf653dde3af2c25'
    )
    'launcher/modules/runtimemanager/run.ps1'=@(
        'f779e33e215e78d660cfef96b22e46131c4a8734'
    )
    'launcher/modules/koboldcpp/run.ps1'=@(
        '9e50ed7c1dcb5d9a095fb543b5197ee8f5d41c43'
    )
    'launcher/modules/qwen35inference/module.json'=@(
        'ece49e7f298f9d0d0c688458ee3c2268a2ea204b'
    )
    'launcher/modules/qwen35inference/run.ps1'=@(
        'd9866d7fb8f61660e65197666159cedce5922459'
    )
    'launcher/modules/qwen35inference/rustingstratalifecycle.ps1'=@(
        '729709c8811a64a80e404cda787a671bc0848329'
    )
    'launcher/modules/qwen35inference/hash_qwen36model.ps1'=@(
        '1064c87fe9ab915ffade985f5b26233a451f9316'
    )
    'config/inferenceruntimes/qwen35runtimeregistry.json'=@(
        '8636314ddd944577e89400312d3554d6e1b5805d'
    )
    'tools/qwen35runtimekit/download_qwen35_inferenceruntimes.ps1'=@(
        '2013896c12616b8177f99e3c1e37b702d2c7f0dc'
    )
    'tools/qwen35runtimekit/build_rustingstrataexperimental.ps1'=@(
        '4bc84e9dfe173a226a2943a07e6e4a786bf265ec'
    )
    'tools/qwen35runtimekit/download_qwen35_inferenceruntimes.bat'=@(
        'ac346b19e8a50b9058804fb5e3fc270fff76e8cb'
    )
    'tools/qwen35runtimekit/build_rustingstrataexperimental.bat'=@(
        'f7399c3aec476f3bf18518e8cf4cd4aee1566742'
    )
    'tools/qwen35runtimekit/readme_qwen35_runtimekit.txt'=@(
        '9274419aa7f3fefb4fd56e7adeb204e32fae5b48'
    )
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
$standaloneRunnerPath=Join-Path $rootPath 'Launcher\Modules\StandaloneBenchmarks\run.ps1'
$standaloneModulePath=Join-Path $rootPath 'Launcher\Modules\StandaloneBenchmarks\module.json'
$userV017RunnerHash='2c0cefec6126ba63c25939134086d4eac37ae3deb550091c46e7a60e2d5cf21d'
$userV017ModuleHash='c94af540ebabbabe2ca5a42e98a65ae137642d95f810cca2d29929c55726bfad'
$currentStandaloneRunnerHash=Get-FileSha256 $standaloneRunnerPath
$currentStandaloneModuleHash=Get-FileSha256 $standaloneModulePath
$runnerIsUserV017=($currentStandaloneRunnerHash -eq $userV017RunnerHash)
$moduleIsUserV017=($currentStandaloneModuleHash -eq $userV017ModuleHash)
if($runnerIsUserV017 -xor $moduleIsUserV017){
    throw 'Only one file from the user-local Standalone Workbench v0.17.0 pair was found. Restore the matching run.ps1 and module.json pair before upgrading. No files have been modified.'
}
$preserveStandaloneV017=($runnerIsUserV017 -and $moduleIsUserV017)
if($preserveStandaloneV017){
    foreach($dependency in @(
        'Config\Benchmarks\Standalone\Registry.json',
        'Config\Benchmarks\Standalone\Scenes',
        'Config\Benchmarks\Standalone\NightlyExperimentPlan.json',
        'Launcher\Engine\Compute\TemporaryProcessorCeiling.ps1',
        'Launcher\Engine\Compute\ThermalCooldownGate.ps1',
        'Launcher\Engine\Benchmarks\NightlyQualification.ps1',
        'Launcher\Engine\Benchmarks\StandaloneBatchDisposition.ps1',
        'Launcher\Engine\Benchmarks\StandaloneBenchmarkUtilities.ps1'
    )){
        if(-not(Test-Path -LiteralPath (Join-Path $rootPath $dependency))){
            throw ('The recognized Standalone Workbench v0.17.0 requires a dependency that is missing: '+$dependency+'. No files have been modified.')
        }
    }
    $localStandaloneText=Get-Content -LiteralPath $standaloneRunnerPath -Raw -Encoding UTF8
    $localStandaloneModule=Get-Json $standaloneModulePath
    if($localStandaloneText -notmatch 'Get-LocalAIThermalCooldownDecision' -or $localStandaloneText -notmatch 'NightlyQualification.ps1' -or $localStandaloneText -notmatch 'Get-StandaloneBatchDisposition' -or $localStandaloneText -notmatch 'ReasoningTraceOnly'){
        throw 'The recognized v0.17.0 files do not contain the expected cooldown/nightly/evidence safeguards. No files have been modified.'
    }
    if([string]$localStandaloneModule.Version -ne '0.17.0' -or @($localStandaloneModule.RequiredPaths).Count -lt 10){
        throw 'The recognized Standalone Workbench module manifest does not match the expected v0.17.0 contract. No files have been modified.'
    }
}
# Convert only exact normalized Git-blob baselines into the local file's SHA-256.
# This preserves narrow file identity while tolerating Windows CRLF/BOM representation.
foreach($key in @($baselineHashes.Keys)){
    $gitBaselines=@($baselineHashes[$key]|Where-Object {[string]$_ -match '^[0-9a-fA-F]{40}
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

$baselineMismatches=New-Object System.Collections.ArrayList
foreach($key in $baselineHashes.Keys){
    $destination=Join-Path $rootPath ($key.Replace('/','\'))
    $current=Get-FileSha256 $destination
    $approved=@($baselineHashes[$key])+@($manifestHashes[$key])
    if($approved -notcontains $current){
        $shownCurrent=if([string]::IsNullOrWhiteSpace($current)){'<missing>'}else{$current}
        $supported=(@($baselineHashes[$key])+@($manifestHashes[$key])) -join ', '
        [void]$baselineMismatches.Add(('{0} | current={1} | accepted={2}' -f $key,$shownCurrent,$supported))
    }
}
if($baselineMismatches.Count -gt 0){
    throw ('Unsupported workspace file version(s). No files have been modified:'+ [Environment]::NewLine + ' - ' + ($baselineMismatches -join ([Environment]::NewLine + ' - ')))
}
$installationEntries=@($entries)
if($preserveStandaloneV017){
    $installationEntries=@($entries | Where-Object {
        $entryKey=([string]$_.Path).Replace('\','/').ToLowerInvariant()
        $entryKey -notin @('launcher/modules/standalonebenchmarks/run.ps1','launcher/modules/standalonebenchmarks/module.json')
    })
    if($installationEntries.Count -ne ($entries.Count-2)){
        throw 'The preservation rule did not exclude exactly the two standalone module files. No files have been modified.'
    }
}
foreach($entry in $installationEntries){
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
$campaignEngineText=Get-Content -LiteralPath (Join-Path $payload 'Launcher\Engine\Benchmarks\ExecutionCampaignEngine.ps1') -Raw -Encoding UTF8
$qwen4LifecycleText=Get-Content -LiteralPath (Join-Path $payload 'Launcher\Modules\Qwen35Inference\Qwen4RustingStrataLifecycle.ps1') -Raw -Encoding UTF8
$campaignModule=Get-Json (Join-Path $payload 'Launcher\Modules\ExecutionCampaign\module.json')
$qwenModule=Get-Json (Join-Path $payload 'Launcher\Modules\Qwen35Inference\module.json')
if($campaignEngineText -notmatch 'Invoke-ECQwenPhase' -or $campaignEngineText -notmatch 'Invoke-ECLegacyPhase' -or $campaignEngineText -notmatch 'Set-ECJobReview' -or $campaignModule.Id -ne 'integrated-execution-campaign'){throw 'Integrated execution campaign engine/module contract is incomplete.'}
if($qwen4LifecycleText -notmatch '/api/unload' -or $qwen4LifecycleText -notmatch 'PassedForSemanticPilot' -or $qwen4LifecycleText -notmatch 'Test-Qwen4OwnedProcess' -or @($qwenModule.RequiredPaths) -notcontains 'Launcher\Modules\Qwen35Inference\Qwen4RustingStrataLifecycle.ps1'){throw 'Qwen4 runtime ownership or module dependency contract is incomplete.'}
$selectionEngineText=Get-Content -LiteralPath (Join-Path $payload 'Launcher\Engine\SelectedModelConfiguration.ps1') -Raw -Encoding UTF8
if($runnerText -notmatch 'Invoke-PipelineBenchmarkCampaign' -or $runnerText -notmatch 'ReasoningSourceRequired' -or $runnerText -notmatch 'BenchmarkOnly'){throw 'Pipeline pilot runner is missing its campaign, benchmark-menu or trace-source safeguards.'}
if($runnerText -notmatch 'Get-LocalAISelectedModelConfiguration' -or $selectionEngineText -notmatch 'GenerationPresetSidecarSHA256' -or $selectionEngineText -notmatch 'Get-LocalAIPreset'){throw 'Pipeline runner is missing the verified selected-model preset bridge.'}
if(-not $preserveStandaloneV017 -and ($standaloneText -notmatch 'Get-LocalAIThermalPacingDecision' -or $standaloneText -notmatch 'RequestedPostRunIdleSeconds' -or $standaloneText -notmatch 'PostRunIdlePolicy')){throw 'Standalone runner is missing adaptive thermal pacing integration.'}
if($preserveStandaloneV017){
    Write-Host 'Detected the exact user-local Standalone Workbench v0.17.0 pair; the existing cooldown/nightly runner and module manifest will be retained.' -ForegroundColor Cyan
}
if($PreflightOnly){
    Write-Host 'PRE-FLIGHT PASSED. No workspace files were modified.' -ForegroundColor Green
    Write-Host ('Validated {0} payload files and all supported baseline hashes.' -f $entries.Count)
    exit 0
}

$stamp=Get-Date -Format 'yyyyMMdd-HHmmss'
$backupRoot=Join-Path $rootPath ('Backups\LocalAI_ExecutionCampaign_v0.5\'+$stamp)
New-Item -ItemType Directory -Path $backupRoot -Force|Out-Null
$touched=New-Object System.Collections.ArrayList
try{
    foreach($entry in $installationEntries){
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
    Invoke-InstallerRegression -ScriptPath (Join-Path $rootPath 'Launcher\Engine\Diagnostics\Test-SelectedModelPresetIntegration.ps1')
    Invoke-InstallerRegression -ScriptPath (Join-Path $rootPath 'Launcher\Engine\Diagnostics\Test-ThermalPacing.ps1')
    Invoke-InstallerRegression -ScriptPath (Join-Path $rootPath 'Launcher\Engine\Diagnostics\Test-ExecutionCampaignV05.ps1')
    if($preserveStandaloneV017){
        if((Get-FileSha256 $standaloneRunnerPath) -ne $userV017RunnerHash -or (Get-FileSha256 $standaloneModulePath) -ne $userV017ModuleHash){
            throw 'The preserved Standalone Workbench v0.17.0 files changed during installation.'
        }
    }
    Write-Host ''
    Write-Host 'LocalAI Execution Campaign v0.5 installed and regression-checked.' -ForegroundColor Green
    if($preserveStandaloneV017){
        Write-Host 'Standalone Workbench v0.17.0 was preserved; its existing cooldown and nightly qualification path was not replaced.' -ForegroundColor Cyan
    }
    Write-Host 'Qwen4 remains held until the exact target GGUF/PLE/runtime/API/unload qualification passes.' -ForegroundColor Yellow
    Write-Host 'No model files or external PLE files are copied or modified by this installer.' -ForegroundColor DarkGray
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
})
    if($gitBaselines.Count -eq 0){continue}
    $destination=Join-Path $rootPath ([string]$key).Replace('/','\')
    if(-not(Test-Path -LiteralPath $destination -PathType Leaf)){continue}
    $gitBlob=Get-GitBlobSha1 $destination
    if($gitBaselines -contains $gitBlob){
        $sha256=Get-FileSha256 $destination
        $remaining=@($baselineHashes[$key]|Where-Object {[string]$_ -match '^[0-9a-fA-F]{64}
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

$baselineMismatches=New-Object System.Collections.ArrayList
foreach($key in $baselineHashes.Keys){
    $destination=Join-Path $rootPath ($key.Replace('/','\'))
    $current=Get-FileSha256 $destination
    $approved=@($baselineHashes[$key])+@($manifestHashes[$key])
    if($approved -notcontains $current){
        $shownCurrent=if([string]::IsNullOrWhiteSpace($current)){'<missing>'}else{$current}
        $supported=(@($baselineHashes[$key])+@($manifestHashes[$key])) -join ', '
        [void]$baselineMismatches.Add(('{0} | current={1} | accepted={2}' -f $key,$shownCurrent,$supported))
    }
}
if($baselineMismatches.Count -gt 0){
    throw ('Unsupported workspace file version(s). No files have been modified:'+ [Environment]::NewLine + ' - ' + ($baselineMismatches -join ([Environment]::NewLine + ' - ')))
}
$installationEntries=@($entries)
if($preserveStandaloneV017){
    $installationEntries=@($entries | Where-Object {
        $entryKey=([string]$_.Path).Replace('\','/').ToLowerInvariant()
        $entryKey -notin @('launcher/modules/standalonebenchmarks/run.ps1','launcher/modules/standalonebenchmarks/module.json')
    })
    if($installationEntries.Count -ne ($entries.Count-2)){
        throw 'The preservation rule did not exclude exactly the two standalone module files. No files have been modified.'
    }
}
foreach($entry in $installationEntries){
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
$campaignEngineText=Get-Content -LiteralPath (Join-Path $payload 'Launcher\Engine\Benchmarks\ExecutionCampaignEngine.ps1') -Raw -Encoding UTF8
$qwen4LifecycleText=Get-Content -LiteralPath (Join-Path $payload 'Launcher\Modules\Qwen35Inference\Qwen4RustingStrataLifecycle.ps1') -Raw -Encoding UTF8
$campaignModule=Get-Json (Join-Path $payload 'Launcher\Modules\ExecutionCampaign\module.json')
$qwenModule=Get-Json (Join-Path $payload 'Launcher\Modules\Qwen35Inference\module.json')
if($campaignEngineText -notmatch 'Invoke-ECQwenPhase' -or $campaignEngineText -notmatch 'Invoke-ECLegacyPhase' -or $campaignEngineText -notmatch 'Set-ECJobReview' -or $campaignModule.Id -ne 'integrated-execution-campaign'){throw 'Integrated execution campaign engine/module contract is incomplete.'}
if($qwen4LifecycleText -notmatch '/api/unload' -or $qwen4LifecycleText -notmatch 'PassedForSemanticPilot' -or $qwen4LifecycleText -notmatch 'Test-Qwen4OwnedProcess' -or @($qwenModule.RequiredPaths) -notcontains 'Launcher\Modules\Qwen35Inference\Qwen4RustingStrataLifecycle.ps1'){throw 'Qwen4 runtime ownership or module dependency contract is incomplete.'}
$selectionEngineText=Get-Content -LiteralPath (Join-Path $payload 'Launcher\Engine\SelectedModelConfiguration.ps1') -Raw -Encoding UTF8
if($runnerText -notmatch 'Invoke-PipelineBenchmarkCampaign' -or $runnerText -notmatch 'ReasoningSourceRequired' -or $runnerText -notmatch 'BenchmarkOnly'){throw 'Pipeline pilot runner is missing its campaign, benchmark-menu or trace-source safeguards.'}
if($runnerText -notmatch 'Get-LocalAISelectedModelConfiguration' -or $selectionEngineText -notmatch 'GenerationPresetSidecarSHA256' -or $selectionEngineText -notmatch 'Get-LocalAIPreset'){throw 'Pipeline runner is missing the verified selected-model preset bridge.'}
if(-not $preserveStandaloneV017 -and ($standaloneText -notmatch 'Get-LocalAIThermalPacingDecision' -or $standaloneText -notmatch 'RequestedPostRunIdleSeconds' -or $standaloneText -notmatch 'PostRunIdlePolicy')){throw 'Standalone runner is missing adaptive thermal pacing integration.'}
if($preserveStandaloneV017){
    Write-Host 'Detected the exact user-local Standalone Workbench v0.17.0 pair; the existing cooldown/nightly runner and module manifest will be retained.' -ForegroundColor Cyan
}
if($PreflightOnly){
    Write-Host 'PRE-FLIGHT PASSED. No workspace files were modified.' -ForegroundColor Green
    Write-Host ('Validated {0} payload files and all supported baseline hashes.' -f $entries.Count)
    exit 0
}

$stamp=Get-Date -Format 'yyyyMMdd-HHmmss'
$backupRoot=Join-Path $rootPath ('Backups\LocalAI_ExecutionCampaign_v0.5\'+$stamp)
New-Item -ItemType Directory -Path $backupRoot -Force|Out-Null
$touched=New-Object System.Collections.ArrayList
try{
    foreach($entry in $installationEntries){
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
    Invoke-InstallerRegression -ScriptPath (Join-Path $rootPath 'Launcher\Engine\Diagnostics\Test-SelectedModelPresetIntegration.ps1')
    Invoke-InstallerRegression -ScriptPath (Join-Path $rootPath 'Launcher\Engine\Diagnostics\Test-ThermalPacing.ps1')
    Invoke-InstallerRegression -ScriptPath (Join-Path $rootPath 'Launcher\Engine\Diagnostics\Test-ExecutionCampaignV05.ps1')
    if($preserveStandaloneV017){
        if((Get-FileSha256 $standaloneRunnerPath) -ne $userV017RunnerHash -or (Get-FileSha256 $standaloneModulePath) -ne $userV017ModuleHash){
            throw 'The preserved Standalone Workbench v0.17.0 files changed during installation.'
        }
    }
    Write-Host ''
    Write-Host 'LocalAI Execution Campaign v0.5 installed and regression-checked.' -ForegroundColor Green
    if($preserveStandaloneV017){
        Write-Host 'Standalone Workbench v0.17.0 was preserved; its existing cooldown and nightly qualification path was not replaced.' -ForegroundColor Cyan
    }
    Write-Host 'Qwen4 remains held until the exact target GGUF/PLE/runtime/API/unload qualification passes.' -ForegroundColor Yellow
    Write-Host 'No model files or external PLE files are copied or modified by this installer.' -ForegroundColor DarkGray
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
})
        $baselineHashes[$key]=@($remaining)+@($sha256)
    }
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

$baselineMismatches=New-Object System.Collections.ArrayList
foreach($key in $baselineHashes.Keys){
    $destination=Join-Path $rootPath ($key.Replace('/','\'))
    $current=Get-FileSha256 $destination
    $approved=@($baselineHashes[$key])+@($manifestHashes[$key])
    if($approved -notcontains $current){
        $shownCurrent=if([string]::IsNullOrWhiteSpace($current)){'<missing>'}else{$current}
        $supported=(@($baselineHashes[$key])+@($manifestHashes[$key])) -join ', '
        [void]$baselineMismatches.Add(('{0} | current={1} | accepted={2}' -f $key,$shownCurrent,$supported))
    }
}
if($baselineMismatches.Count -gt 0){
    throw ('Unsupported workspace file version(s). No files have been modified:'+ [Environment]::NewLine + ' - ' + ($baselineMismatches -join ([Environment]::NewLine + ' - ')))
}
$installationEntries=@($entries)
if($preserveStandaloneV017){
    $installationEntries=@($entries | Where-Object {
        $entryKey=([string]$_.Path).Replace('\','/').ToLowerInvariant()
        $entryKey -notin @('launcher/modules/standalonebenchmarks/run.ps1','launcher/modules/standalonebenchmarks/module.json')
    })
    if($installationEntries.Count -ne ($entries.Count-2)){
        throw 'The preservation rule did not exclude exactly the two standalone module files. No files have been modified.'
    }
}
foreach($entry in $installationEntries){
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
$campaignEngineText=Get-Content -LiteralPath (Join-Path $payload 'Launcher\Engine\Benchmarks\ExecutionCampaignEngine.ps1') -Raw -Encoding UTF8
$qwen4LifecycleText=Get-Content -LiteralPath (Join-Path $payload 'Launcher\Modules\Qwen35Inference\Qwen4RustingStrataLifecycle.ps1') -Raw -Encoding UTF8
$campaignModule=Get-Json (Join-Path $payload 'Launcher\Modules\ExecutionCampaign\module.json')
$qwenModule=Get-Json (Join-Path $payload 'Launcher\Modules\Qwen35Inference\module.json')
if($campaignEngineText -notmatch 'Invoke-ECQwenPhase' -or $campaignEngineText -notmatch 'Invoke-ECLegacyPhase' -or $campaignEngineText -notmatch 'Set-ECJobReview' -or $campaignModule.Id -ne 'integrated-execution-campaign'){throw 'Integrated execution campaign engine/module contract is incomplete.'}
if($qwen4LifecycleText -notmatch '/api/unload' -or $qwen4LifecycleText -notmatch 'PassedForSemanticPilot' -or $qwen4LifecycleText -notmatch 'Test-Qwen4OwnedProcess' -or @($qwenModule.RequiredPaths) -notcontains 'Launcher\Modules\Qwen35Inference\Qwen4RustingStrataLifecycle.ps1'){throw 'Qwen4 runtime ownership or module dependency contract is incomplete.'}
$selectionEngineText=Get-Content -LiteralPath (Join-Path $payload 'Launcher\Engine\SelectedModelConfiguration.ps1') -Raw -Encoding UTF8
if($runnerText -notmatch 'Invoke-PipelineBenchmarkCampaign' -or $runnerText -notmatch 'ReasoningSourceRequired' -or $runnerText -notmatch 'BenchmarkOnly'){throw 'Pipeline pilot runner is missing its campaign, benchmark-menu or trace-source safeguards.'}
if($runnerText -notmatch 'Get-LocalAISelectedModelConfiguration' -or $selectionEngineText -notmatch 'GenerationPresetSidecarSHA256' -or $selectionEngineText -notmatch 'Get-LocalAIPreset'){throw 'Pipeline runner is missing the verified selected-model preset bridge.'}
if(-not $preserveStandaloneV017 -and ($standaloneText -notmatch 'Get-LocalAIThermalPacingDecision' -or $standaloneText -notmatch 'RequestedPostRunIdleSeconds' -or $standaloneText -notmatch 'PostRunIdlePolicy')){throw 'Standalone runner is missing adaptive thermal pacing integration.'}
if($preserveStandaloneV017){
    Write-Host 'Detected the exact user-local Standalone Workbench v0.17.0 pair; the existing cooldown/nightly runner and module manifest will be retained.' -ForegroundColor Cyan
}
if($PreflightOnly){
    Write-Host 'PRE-FLIGHT PASSED. No workspace files were modified.' -ForegroundColor Green
    Write-Host ('Validated {0} payload files and all supported baseline hashes.' -f $entries.Count)
    exit 0
}

$stamp=Get-Date -Format 'yyyyMMdd-HHmmss'
$backupRoot=Join-Path $rootPath ('Backups\LocalAI_ExecutionCampaign_v0.5\'+$stamp)
New-Item -ItemType Directory -Path $backupRoot -Force|Out-Null
$touched=New-Object System.Collections.ArrayList
try{
    foreach($entry in $installationEntries){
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
    Invoke-InstallerRegression -ScriptPath (Join-Path $rootPath 'Launcher\Engine\Diagnostics\Test-SelectedModelPresetIntegration.ps1')
    Invoke-InstallerRegression -ScriptPath (Join-Path $rootPath 'Launcher\Engine\Diagnostics\Test-ThermalPacing.ps1')
    Invoke-InstallerRegression -ScriptPath (Join-Path $rootPath 'Launcher\Engine\Diagnostics\Test-ExecutionCampaignV05.ps1')
    if($preserveStandaloneV017){
        if((Get-FileSha256 $standaloneRunnerPath) -ne $userV017RunnerHash -or (Get-FileSha256 $standaloneModulePath) -ne $userV017ModuleHash){
            throw 'The preserved Standalone Workbench v0.17.0 files changed during installation.'
        }
    }
    Write-Host ''
    Write-Host 'LocalAI Execution Campaign v0.5 installed and regression-checked.' -ForegroundColor Green
    if($preserveStandaloneV017){
        Write-Host 'Standalone Workbench v0.17.0 was preserved; its existing cooldown and nightly qualification path was not replaced.' -ForegroundColor Cyan
    }
    Write-Host 'Qwen4 remains held until the exact target GGUF/PLE/runtime/API/unload qualification passes.' -ForegroundColor Yellow
    Write-Host 'No model files or external PLE files are copied or modified by this installer.' -ForegroundColor DarkGray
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
