[CmdletBinding()]
param()
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$workspaceRoot = [System.IO.Path]::GetFullPath($PSScriptRoot)
$payloadRoot = Join-Path $workspaceRoot 'UpdatePayload'
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$backupRoot = Join-Path $workspaceRoot ('Backups\MultiModelPipeline_v0.5.0\{0}' -f $stamp)

Write-Host 'LocalAI Multi-Model Pipeline v0.5.0' -ForegroundColor Cyan
Write-Host ('Workspace: {0}' -f $workspaceRoot)

$requiredExisting = @(
    'Start_LocalAI.bat',
    'Config\Launcher.json',
    'Launcher\Core\Launcher.ps1',
    'Launcher\Modules\KoboldCpp\run.ps1',
    'Launcher\Modules\RuntimeManager\run.ps1',
    'Launcher\Modules\PipelineRunner\run.ps1',
    'Launcher\Engine\PipelineEngine.ps1'
)
foreach ($relative in $requiredExisting) {
    if (-not (Test-Path -LiteralPath (Join-Path $workspaceRoot $relative) -PathType Leaf)) {
        throw ('Required existing workspace file not found: {0}. This update expects the working LocalAI v0.4.0 Runtime Manager and v0.3.1 model profiles.' -f $relative)
    }
}
if (-not (Test-Path -LiteralPath $payloadRoot -PathType Container)) { throw 'UpdatePayload is missing. Extract the complete ZIP before running this installer.' }

$oldKobold = Get-Content -LiteralPath (Join-Path $workspaceRoot 'Launcher\Modules\KoboldCpp\run.ps1') -Raw -Encoding UTF8
if ($oldKobold -notmatch '\[switch\]\s*\$CoordinatorMode') { throw 'Installed KoboldCpp module lacks CoordinatorMode. Apply the Chat Environment update first.' }
$oldRuntime = Get-Content -LiteralPath (Join-Path $workspaceRoot 'Launcher\Modules\RuntimeManager\run.ps1') -Raw -Encoding UTF8
if ($oldRuntime -notmatch 'function Start-OrSwitchModel') { throw 'Installed Runtime Manager does not match the expected v0.4.0 base.' }

$manifestChecks = @(
    @{ Path='Launcher\Modules\RuntimeManager\module.json'; Id='runtime-manager'; Entry='run.ps1' },
    @{ Path='Launcher\Modules\PipelineRunner\module.json'; Id='pipeline-runner'; Entry='run.ps1' }
)
foreach ($check in $manifestChecks) {
    $manifest = Get-Content -LiteralPath (Join-Path $payloadRoot $check.Path) -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($field in @('Id','Name','Description','EntryPoint','Enabled','Order','RequiredPaths')) {
        if (-not ($manifest.PSObject.Properties.Name -contains $field)) { throw ('Manifest {0} is missing required field {1}.' -f $check.Path, $field) }
    }
    if ([string]$manifest.Id -ne $check.Id -or [string]$manifest.EntryPoint -ne $check.Entry) { throw ('Manifest identity mismatch: {0}' -f $check.Path) }
}

$samplePipelinePath = Join-Path $payloadRoot 'Config\Pipelines\TwoModel_DraftAndReview.json'
$samplePipeline = Get-Content -LiteralPath $samplePipelinePath -Raw -Encoding UTF8 | ConvertFrom-Json
if ([string]$samplePipeline.ModelBinding -ne 'StageSpecificKoboldCppModels' -or @($samplePipeline.Stages).Count -lt 2) { throw 'Sample multi-model pipeline validation failed.' }
foreach ($stage in $samplePipeline.Stages) {
    if ([string]::IsNullOrWhiteSpace([string]$stage.ModelFile) -or [System.IO.Path]::IsPathRooted([string]$stage.ModelFile)) { throw ('Sample pipeline stage {0} has an invalid model path.' -f $stage.Id) }
}

$files = @(Get-ChildItem -LiteralPath $payloadRoot -File -Recurse)
if ($files.Count -lt 6) { throw 'UpdatePayload contains too few files.' }
New-Item -ItemType Directory -Path $backupRoot -Force | Out-Null
foreach ($file in $files) {
    $relative = $file.FullName.Substring($payloadRoot.Length).TrimStart('\')
    $destination = [System.IO.Path]::GetFullPath((Join-Path $workspaceRoot $relative))
    $prefix = $workspaceRoot.TrimEnd('\') + '\'
    if (-not $destination.StartsWith($prefix, [System.StringComparison]::OrdinalIgnoreCase)) { throw ('Unsafe update path rejected: {0}' -f $relative) }
    $directory = Split-Path -Parent $destination
    if (-not (Test-Path -LiteralPath $directory -PathType Container)) { New-Item -ItemType Directory -Path $directory -Force | Out-Null }
    if (Test-Path -LiteralPath $destination -PathType Leaf) {
        $backup = Join-Path $backupRoot $relative
        $backupDirectory = Split-Path -Parent $backup
        if (-not (Test-Path -LiteralPath $backupDirectory -PathType Container)) { New-Item -ItemType Directory -Path $backupDirectory -Force | Out-Null }
        Copy-Item -LiteralPath $destination -Destination $backup -Force
        Write-Host ('Backed up: {0}' -f $relative) -ForegroundColor DarkGray
    }
    Copy-Item -LiteralPath $file.FullName -Destination $destination -Force
    Write-Host ('Installed: {0}' -f $relative) -ForegroundColor Green
}

$installedKobold = Get-Content -LiteralPath (Join-Path $workspaceRoot 'Launcher\Modules\KoboldCpp\run.ps1') -Raw -Encoding UTF8
$installedRuntime = Get-Content -LiteralPath (Join-Path $workspaceRoot 'Launcher\Modules\RuntimeManager\run.ps1') -Raw -Encoding UTF8
$installedPipeline = Get-Content -LiteralPath (Join-Path $workspaceRoot 'Launcher\Modules\PipelineRunner\run.ps1') -Raw -Encoding UTF8
if ($installedKobold -notmatch '\$TargetModelFile') { throw 'Post-install verification failed: KoboldCpp exact-target parameter missing.' }
if ($installedRuntime -notmatch '\$LibraryMode' -or $installedRuntime -notmatch 'function Test-TargetModelFile') { throw 'Post-install verification failed: Runtime Manager automation interface missing.' }
if ($installedPipeline -notmatch 'StageSpecificKoboldCppModels' -or $installedPipeline -notmatch 'Start-OrSwitchModel') { throw 'Post-install verification failed: multi-model pipeline integration missing.' }
$installedPipelineManifest = Get-Content -LiteralPath (Join-Path $workspaceRoot 'Launcher\Modules\PipelineRunner\module.json') -Raw -Encoding UTF8 | ConvertFrom-Json
foreach ($relative in @($installedPipelineManifest.RequiredPaths)) {
    if (-not (Test-Path -LiteralPath (Join-Path $workspaceRoot ([string]$relative)))) { throw ('Pipeline Runner dependency missing after installation: {0}' -f $relative) }
}
Write-Host ''
Write-Host 'LocalAI Multi-Model Pipeline v0.5.0 installed.' -ForegroundColor Green
Write-Host ('Backup folder: {0}' -f $backupRoot) -ForegroundColor DarkGray
Write-Host 'Restart Start_LocalAI.bat. Existing model profiles and pipeline JSON files were preserved.' -ForegroundColor Cyan
