[CmdletBinding()]
param()
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$workspaceRoot = [System.IO.Path]::GetFullPath($PSScriptRoot)
$payloadRoot = Join-Path $workspaceRoot 'UpdatePayload'
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$backupRoot = Join-Path $workspaceRoot ('Backups\ExternalPipelines_v0.8.2\{0}' -f $stamp)
Write-Host 'LocalAI External Pipeline Corrections v0.8.2' -ForegroundColor Cyan

$requiredFiles = @(
 'Launcher\Modules\RuntimeManager\run.ps1',
 'Launcher\Modules\PipelineRunner\run.ps1',
 'Config\Pipelines\Reasoning_To_Literary_Output_And_Integrity_Check.json',
 'Config\Pipelines\Mean_Publisher_Editorial_Diagnosis.json',
 'Config\Pipelines\Question_Assumption_And_Decision_Stress_Test.json',
 'Config\GenerationProfiles\KoboldCpp\Phi-4-mini-instruct_PENDING.json'
)

foreach ($required in @('Start_LocalAI.bat', (Join-Path $workspaceRoot 'Launcher\Modules\RuntimeManager\run.ps1'), (Join-Path $workspaceRoot 'Launcher\Modules\PipelineRunner\run.ps1'), (Join-Path $workspaceRoot 'Config\GenerationProfiles\KoboldCpp'), (Join-Path $workspaceRoot 'Config\ModelProfiles\KoboldCpp'), (Join-Path $workspaceRoot 'Config\Pipelines'))) {
    if (-not (Test-Path -LiteralPath $required)) { throw ('Required installed component not found: {0}' -f $required) }
}
if (-not (Test-Path -LiteralPath $payloadRoot -PathType Container)) { throw 'UpdatePayload is missing. Extract the complete ZIP directly into C:\LocalAI.' }

# Validate exact required relative paths. Extra files left by previous ZIP extractions are ignored.
foreach ($relative in $requiredFiles) {
    $sourcePath = Join-Path $payloadRoot $relative
    if (-not (Test-Path -LiteralPath $sourcePath -PathType Leaf)) { throw ('Required update payload file is missing: {0}' -f $relative) }
}
$extraFiles = @(Get-ChildItem -LiteralPath $payloadRoot -File -Recurse | Where-Object {
    $rel = $_.FullName.Substring($payloadRoot.Length).TrimStart('\')
    $requiredFiles -notcontains $rel
})
if ($extraFiles.Count -gt 0) {
    Write-Host ('Ignoring {0} unrelated/stale file(s) already present under UpdatePayload. They will not be installed or deleted.' -f $extraFiles.Count) -ForegroundColor Yellow
}

$runtimeSource = Get-Content -LiteralPath (Join-Path $payloadRoot 'Launcher\Modules\RuntimeManager\run.ps1') -Raw -Encoding UTF8
$runnerSource = Get-Content -LiteralPath (Join-Path $payloadRoot 'Launcher\Modules\PipelineRunner\run.ps1') -Raw -Encoding UTF8
if ($runtimeSource -notmatch 'function Get-OrCreateKoboldLaunchProfile' -or $runtimeSource -notmatch 'function Test-TargetModelFile') { throw 'Runtime Manager payload does not contain exact-model launch-profile creation.' }
if ($runnerSource -notmatch 'Get-LocalAIModelProfileDefinitionById' -or $runnerSource -notmatch 'FinalOutputStageId') { throw 'PipelineRunner payload lacks model-profile binding or explicit final-output handling.' }

# Validate JSON payloads before touching installed files.
foreach ($relative in @(
 'Config\Pipelines\Reasoning_To_Literary_Output_And_Integrity_Check.json',
 'Config\Pipelines\Mean_Publisher_Editorial_Diagnosis.json',
 'Config\Pipelines\Question_Assumption_And_Decision_Stress_Test.json',
 'Config\GenerationProfiles\KoboldCpp\Phi-4-mini-instruct_PENDING.json'
)) {
    $null = Get-Content -LiteralPath (Join-Path $payloadRoot $relative) -Raw -Encoding UTF8 | ConvertFrom-Json
}
$phiPayload = Get-Content -LiteralPath (Join-Path $payloadRoot 'Config\GenerationProfiles\KoboldCpp\Phi-4-mini-instruct_PENDING.json') -Raw -Encoding UTF8 | ConvertFrom-Json
if ([string]$phiPayload.Id -ne 'Phi-4-mini-instruct' -or -not [bool]$phiPayload.ReadyForGeneration -or @($phiPayload.Presets).Count -ne 4) { throw 'Phi generation-profile payload is not a ready four-preset profile.' }
foreach ($preset in @($phiPayload.Presets)) {
    if ([string]$preset.Status -eq 'NotConfigured' -or $null -eq $preset.Parameters -or @($preset.Parameters.PSObject.Properties).Count -eq 0) { throw ('Phi preset is not configured: {0}' -f $preset.Id) }
}
$gemmaPath = Join-Path $workspaceRoot 'Config\GenerationProfiles\KoboldCpp\Gemma-4-26B-A4B.json'
if (-not (Test-Path -LiteralPath $gemmaPath -PathType Leaf)) { throw ('Gemma 4 26B generation profile missing: {0}. Apply model-specific generation profiles first.' -f $gemmaPath) }
$gemma = Get-Content -LiteralPath $gemmaPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ([string]$gemma.Id -ne 'Gemma-4-26B-A4B' -or -not [bool]$gemma.ReadyForGeneration -or @($gemma.Presets).Count -ne 4) { throw 'Gemma 4 26B generation profile is not ready with four presets.' }

# Validate pipeline target/final stage relationships prior to writing.
$checks = @(
 @{ File='Reasoning_To_Literary_Output_And_Integrity_Check.json'; Final='phi_integrity_audit'; Profile='Phi-4-mini-instruct' },
 @{ File='Mean_Publisher_Editorial_Diagnosis.json'; Final='phi_editorial_synthesis'; Profile='Phi-4-mini-instruct' },
 @{ File='Question_Assumption_And_Decision_Stress_Test.json'; Final='gemma_decision_synthesis'; Profile='Gemma-4-26B-A4B' }
)
foreach ($check in $checks) {
    $path = Join-Path $payloadRoot ('Config\Pipelines\' + $check.File)
    $definition = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
    if ([string]$definition.FinalOutputStageId -ne $check.Final) { throw ('FinalOutputStageId mismatch in {0}.' -f $check.File) }
    $finalStages = @($definition.Stages | Where-Object { [string]$_.Id -eq $check.Final })
    if ($finalStages.Count -ne 1 -or [string]$finalStages[0].ModelProfileId -ne $check.Profile) { throw ('Final output stage/model profile mismatch in {0}.' -f $check.File) }
    foreach ($stage in @($definition.Stages)) {
        if ([string]::IsNullOrWhiteSpace([string]$stage.GenerationPreset)) { throw ('Stage {0} in {1} has no GenerationPreset.' -f $stage.Id,$check.File) }
        if (-not $stage.MaxTokens -or [int]$stage.MaxTokens -lt 1 -or [int]$stage.MaxTokens -gt 32768) { throw ('Stage {0} in {1} has invalid MaxTokens.' -f $stage.Id,$check.File) }
    }
}
$decision = Get-Content -LiteralPath (Join-Path $payloadRoot 'Config\Pipelines\Question_Assumption_And_Decision_Stress_Test.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$gemmaStage = @($decision.Stages | Where-Object { [string]$_.Id -eq 'gemma_decision_synthesis' })[0]
if ([string]$gemmaStage.ModelProfileId -ne 'Gemma-4-26B-A4B' -or -not ([string]$gemmaStage.SystemPrompt).StartsWith('<|think|>')) { throw 'Gemma decision stage must target Gemma 4 26B A4B and explicitly enable thinking.' }

New-Item -ItemType Directory -Path $backupRoot -Force | Out-Null
$prefix = $workspaceRoot.TrimEnd('\') + '\'
foreach ($relative in $requiredFiles) {
    $sourcePath = Join-Path $payloadRoot $relative
    $destination = [System.IO.Path]::GetFullPath((Join-Path $workspaceRoot $relative))
    if (-not $destination.StartsWith($prefix,[System.StringComparison]::OrdinalIgnoreCase)) { throw ('Unsafe update destination rejected: {0}' -f $relative) }
    $destinationDir = Split-Path -Parent $destination
    if (-not (Test-Path -LiteralPath $destinationDir -PathType Container)) { New-Item -ItemType Directory -Path $destinationDir -Force | Out-Null }
    if (Test-Path -LiteralPath $destination -PathType Leaf) {
        $backup = Join-Path $backupRoot $relative
        $backupDir = Split-Path -Parent $backup
        if (-not (Test-Path -LiteralPath $backupDir -PathType Container)) { New-Item -ItemType Directory -Path $backupDir -Force | Out-Null }
        Copy-Item -LiteralPath $destination -Destination $backup -Force
    }
    Copy-Item -LiteralPath $sourcePath -Destination $destination -Force
    Write-Host ('Installed: {0}' -f $relative) -ForegroundColor Green
}

# Post-install checks: four usable Phi presets and the pre-existing Gemma 26B preset set.
$phiInstalled = Get-Content -LiteralPath (Join-Path $workspaceRoot 'Config\GenerationProfiles\KoboldCpp\Phi-4-mini-instruct_PENDING.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$gemmaInstalled = Get-Content -LiteralPath $gemmaPath -Raw -Encoding UTF8 | ConvertFrom-Json
foreach ($p in @($phiInstalled,$gemmaInstalled)) {
    $ids = @($p.Presets | ForEach-Object { [string]$_.Id })
    foreach ($expected in @('Balanced','Analytical-Conservative','Creative-Exploratory','Roleplay-Expressive')) {
        if ($ids -notcontains $expected) { throw ('Model profile {0} is missing preset {1}.' -f $p.Id,$expected) }
    }
}
Write-Host ''
Write-Host 'External pipeline corrections v0.8.2 installed.' -ForegroundColor Green
Write-Host ('Backups: {0}' -f $backupRoot) -ForegroundColor DarkGray
Write-Host 'Only the six exact allowlisted payload files were installed. Other old files under UpdatePayload were ignored and left untouched.' -ForegroundColor Cyan
Write-Host 'Phi has four available model-specific presets. Their sampler settings intentionally share the official deterministic example until local testing supports deviations.' -ForegroundColor Cyan
Write-Host 'Gemma 4 26B A4B retains its four Google-documented sampler presets and its decision stage explicitly enables thinking.' -ForegroundColor Cyan
