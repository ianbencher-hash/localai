[CmdletBinding()]
param()
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$workspaceRoot = [System.IO.Path]::GetFullPath($PSScriptRoot)
$payloadRoot = Join-Path $workspaceRoot 'UpdatePayload'
$runtimePath = Join-Path $workspaceRoot 'Launcher\Modules\RuntimeManager\run.ps1'
$runnerPath = Join-Path $workspaceRoot 'Launcher\Modules\PipelineRunner\run.ps1'
$profileRoot = Join-Path $workspaceRoot 'Config\GenerationProfiles\KoboldCpp'
$pipelineRoot = Join-Path $workspaceRoot 'Config\Pipelines'
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$backupRoot = Join-Path $workspaceRoot ('Backups\ExternalPipelines_v0.8.1\{0}' -f $stamp)
Write-Host 'LocalAI External Pipeline Corrections v0.8.1' -ForegroundColor Cyan
foreach ($required in @('Start_LocalAI.bat',$runtimePath,$runnerPath,$profileRoot,$pipelineRoot)) {
    if (-not (Test-Path -LiteralPath $required)) { throw ('Required installed component not found: {0}' -f $required) }
}
if (-not (Test-Path -LiteralPath $payloadRoot -PathType Container)) { throw 'UpdatePayload is missing. Extract the complete ZIP directly into C:\LocalAI.' }
$installedRuntime = Get-Content -LiteralPath $runtimePath -Raw -Encoding UTF8
$installedRunner = Get-Content -LiteralPath $runnerPath -Raw -Encoding UTF8
if ($installedRuntime -notmatch 'Verified descendant recovery shutdown v0\.5\.3') { throw 'Runtime Manager v0.5.3 was not detected. Apply the v0.5.3 descendant recovery hotfix first.' }
if ($installedRunner -notmatch 'pipeline_runner_errors\.log') { throw 'PipelineRunner diagnostics were not detected. Install the v0.8.0 external pipeline update first.' }
$payloadFiles = @(Get-ChildItem -LiteralPath $payloadRoot -File -Recurse)
if ($payloadFiles.Count -ne 5) { throw ('Expected exactly 5 update files, found {0}.' -f $payloadFiles.Count) }
New-Item -ItemType Directory -Path $backupRoot -Force | Out-Null
foreach ($file in $payloadFiles) {
    $relative = $file.FullName.Substring($payloadRoot.Length).TrimStart('\')
    $destination = [System.IO.Path]::GetFullPath((Join-Path $workspaceRoot $relative))
    $prefix = $workspaceRoot.TrimEnd('\') + '\'
    if (-not $destination.StartsWith($prefix,[System.StringComparison]::OrdinalIgnoreCase)) { throw ('Unsafe update path rejected: {0}' -f $relative) }
    $destinationDir = Split-Path -Parent $destination
    if (-not (Test-Path -LiteralPath $destinationDir -PathType Container)) { New-Item -ItemType Directory -Path $destinationDir -Force | Out-Null }
    if (Test-Path -LiteralPath $destination -PathType Leaf) {
        $backup = Join-Path $backupRoot $relative
        $backupDir = Split-Path -Parent $backup
        if (-not (Test-Path -LiteralPath $backupDir -PathType Container)) { New-Item -ItemType Directory -Path $backupDir -Force | Out-Null }
        Copy-Item -LiteralPath $destination -Destination $backup -Force
    }
    Copy-Item -LiteralPath $file.FullName -Destination $destination -Force
    Write-Host ('Installed: {0}' -f $relative) -ForegroundColor Green
}
# Validate required generation-profile identity, including Gemma 26B A4B.
$profilesById = @{}
foreach ($file in @(Get-ChildItem -LiteralPath $profileRoot -Filter '*.json' -File)) {
    $p = Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($p.PSObject.Properties.Name -contains 'Id') { $profilesById[[string]$p.Id] = $p }
}
foreach ($id in @('Phi-4-mini-instruct','Gemma-4-26B-A4B')) {
    if (-not $profilesById.ContainsKey($id)) { throw ('Required generation profile missing: {0}' -f $id) }
    if (-not [bool]$profilesById[$id].ReadyForGeneration) { throw ('Generation profile is not ready: {0}' -f $id) }
}
$expected = @{
 'Reasoning_To_Literary_Output_And_Integrity_Check.json' = 'phi_integrity_audit'
 'Mean_Publisher_Editorial_Diagnosis.json' = 'phi_editorial_synthesis'
 'Question_Assumption_And_Decision_Stress_Test.json' = 'gemma_decision_synthesis'
}
foreach ($entry in $expected.GetEnumerator()) {
    $path = Join-Path $pipelineRoot $entry.Key
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw ('Required pipeline is missing: {0}' -f $path) }
    $p = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
    if ([string]$p.FinalOutputStageId -ne [string]$entry.Value) { throw ('Final output stage mismatch in {0}.' -f $entry.Key) }
    if ([string]::IsNullOrWhiteSpace([string]$p.FinalOutputLabel)) { throw ('Final output label is empty in {0}.' -f $entry.Key) }
    if (-not (@($p.Stages | Where-Object { [string]$_.Id -eq [string]$entry.Value })).Count) { throw ('Final output stage does not exist in {0}.' -f $entry.Key) }
}
$q = Get-Content -LiteralPath (Join-Path $pipelineRoot 'Question_Assumption_And_Decision_Stress_Test.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$gemmaStage = @($q.Stages | Where-Object { $_.Id -eq 'gemma_decision_synthesis' })[0]
if ([string]$gemmaStage.ModelProfileId -ne 'Gemma-4-26B-A4B') { throw 'Decision pipeline does not target Gemma-4-26B-A4B.' }
Write-Host ''
Write-Host 'External pipeline corrections v0.8.1 installed and validated.' -ForegroundColor Green
Write-Host ('Backups: {0}' -f $backupRoot) -ForegroundColor DarkGray
Write-Host 'The Phi launch profile will be generated automatically on first pipeline preflight if none matches the exact GGUF.' -ForegroundColor Cyan
