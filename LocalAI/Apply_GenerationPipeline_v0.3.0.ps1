[CmdletBinding()]
param()

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$workspaceRoot = [System.IO.Path]::GetFullPath($PSScriptRoot)
$payloadRoot = Join-Path $workspaceRoot 'UpdatePayload'
$launcherBat = Join-Path $workspaceRoot 'Start_LocalAI.bat'
$configPath = Join-Path $workspaceRoot 'Config\Launcher.json'
$backupRoot = Join-Path $workspaceRoot 'Backups\GenerationPipeline_v0.3.0'

Write-Host 'LocalAI Generation Presets and Pipelines v0.3.0' -ForegroundColor Cyan
Write-Host ('Workspace: {0}' -f $workspaceRoot)

if (-not (Test-Path -LiteralPath $launcherBat -PathType Leaf)) {
    throw 'Start_LocalAI.bat was not found. Extract this update directly into the existing C:\LocalAI workspace root.'
}
if (-not (Test-Path -LiteralPath $configPath -PathType Leaf)) {
    throw 'Config\Launcher.json was not found. This update requires the existing LocalAI launcher.'
}
if (-not (Test-Path -LiteralPath $payloadRoot -PathType Container)) {
    throw 'UpdatePayload folder was not found. Extract the complete ZIP before running this installer.'
}

$files = @(Get-ChildItem -LiteralPath $payloadRoot -File -Recurse)
if ($files.Count -eq 0) { throw 'UpdatePayload contains no files.' }

foreach ($file in $files) {
    $relative = $file.FullName.Substring($payloadRoot.Length).TrimStart('\')
    $target = [System.IO.Path]::GetFullPath((Join-Path $workspaceRoot $relative))
    $rootPrefix = $workspaceRoot.TrimEnd('\') + '\'
    if (-not $target.StartsWith($rootPrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw ('Unsafe update path rejected: {0}' -f $relative)
    }
    $targetDirectory = Split-Path -Parent $target
    if (-not (Test-Path -LiteralPath $targetDirectory -PathType Container)) {
        New-Item -ItemType Directory -Path $targetDirectory -Force | Out-Null
    }
    if (Test-Path -LiteralPath $target -PathType Leaf) {
        $backupPath = Join-Path $backupRoot $relative
        $backupDirectory = Split-Path -Parent $backupPath
        if (-not (Test-Path -LiteralPath $backupDirectory -PathType Container)) {
            New-Item -ItemType Directory -Path $backupDirectory -Force | Out-Null
        }
        Copy-Item -LiteralPath $target -Destination $backupPath -Force
        Write-Host ('Backed up: {0}' -f $relative) -ForegroundColor DarkGray
    }
    Copy-Item -LiteralPath $file.FullName -Destination $target -Force
    Write-Host ('Installed: {0}' -f $relative) -ForegroundColor Green
}

# Verify the new module manifest and the central preset file before reporting success.
$manifestPath = Join-Path $workspaceRoot 'Launcher\Modules\PipelineRunner\module.json'
$presetFilePath = Join-Path $workspaceRoot 'Config\GenerationPresets.json'
$engineFilePath = Join-Path $workspaceRoot 'Launcher\Engine\PipelineEngine.ps1'
foreach ($required in @($manifestPath, $presetFilePath, $engineFilePath)) {
    if (-not (Test-Path -LiteralPath $required -PathType Leaf)) {
        throw ('Post-install verification failed. Missing: {0}' -f $required)
    }
}
$manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
$presetConfig = Get-Content -LiteralPath $presetFilePath -Raw -Encoding UTF8 | ConvertFrom-Json
if ([string]$manifest.Id -ne 'pipeline-runner') { throw 'Post-install verification failed: unexpected module Id.' }
if (@($presetConfig.Presets).Count -ne 4) { throw 'Post-install verification failed: expected four generation presets.' }
foreach ($requiredRelative in @($manifest.RequiredPaths)) {
    $requiredAbsolute = Join-Path $workspaceRoot ([string]$requiredRelative)
    if (-not (Test-Path -LiteralPath $requiredAbsolute)) {
        throw ('Post-install verification failed: module requirement is missing: {0}' -f $requiredRelative)
    }
}
$pipelineFilePath = Join-Path $workspaceRoot 'Config\Pipelines\TwoPassDraftReview.json'
$pipelineDefinition = Get-Content -LiteralPath $pipelineFilePath -Raw -Encoding UTF8 | ConvertFrom-Json
$presetIds = @($presetConfig.Presets | ForEach-Object { [string]$_.Id })
foreach ($stage in @($pipelineDefinition.Stages)) {
    if ($presetIds -notcontains [string]$stage.GenerationPreset) {
        throw ('Post-install verification failed: pipeline stage {0} references an unknown preset.' -f $stage.Id)
    }
}

Write-Host ''
Write-Host 'Update installed and basic file verification passed.' -ForegroundColor Green
Write-Host ('Backup folder: {0}' -f $backupRoot) -ForegroundColor DarkGray
Write-Host 'No existing launcher core, KoboldCpp module, Chat Environment module, model or RAG files were modified.' -ForegroundColor DarkGray
