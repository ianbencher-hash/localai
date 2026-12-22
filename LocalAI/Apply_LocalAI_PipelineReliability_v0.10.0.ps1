[CmdletBinding()]
param()
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$workspaceRoot=[System.IO.Path]::GetFullPath($PSScriptRoot)
$payloadRoot=Join-Path $workspaceRoot 'UpdatePayload'
$backupStamp=Get-Date -Format 'yyyyMMdd_HHmmss_fff'
$backupRoot=Join-Path $workspaceRoot ('Backups\PipelineReliability_v0.10.0\'+$backupStamp)
$required=@(
 'Launcher\Engine\PipelineEngine.ps1',
 'Launcher\Modules\PipelineRunner\run.ps1',
 'Launcher\Engine\Diagnostics\Test-PipelineReliability.ps1',
 'Config\Pipelines\Reasoning_To_Literary_Output_And_Integrity_Check.json',
 'Config\Pipelines\Mean_Publisher_Editorial_Diagnosis.json',
 'Config\Pipelines\Question_Assumption_And_Decision_Stress_Test.json',
 'Config\Pipelines\Pipeline_Error_Review_Council.json'
)
Write-Host 'LocalAI Pipeline Reliability v0.10.0' -ForegroundColor Cyan
Write-Host 'Workspace: '+$workspaceRoot
foreach ($relative in $required) {
    $source=Join-Path $payloadRoot $relative
    if (-not (Test-Path -LiteralPath $source -PathType Leaf)) { throw ('Required update file is missing: '+$relative) }
}
$enginePath=Join-Path $payloadRoot 'Launcher\Engine\PipelineEngine.ps1'
$runnerPath=Join-Path $payloadRoot 'Launcher\Modules\PipelineRunner\run.ps1'
$engineText=Get-Content -LiteralPath $enginePath -Raw -Encoding UTF8
$runnerText=Get-Content -LiteralPath $runnerPath -Raw -Encoding UTF8
foreach ($marker in @('function Get-LocalAIOutputBudgetPlan','function New-LocalAIPipelineStageSystemPrompt','function Save-LocalAIRecoveryCase','ConvertTo-LocalAIUtf8JsonBytes')) {
    if (-not $engineText.Contains($marker)) { throw ('Engine validation failed; required marker missing: '+$marker) }
}
foreach ($marker in @('function Invoke-LastRecoveryReview','function Invoke-PipelineReliabilityDiagnostics','Save-LocalAIRecoveryCase','Pipeline_Error_Review_Council')) {
    if (-not $runnerText.Contains($marker)) { throw ('Runner validation failed; required marker missing: '+$marker) }
}
$pipelineIds=New-Object System.Collections.ArrayList
foreach ($relative in @(
 'Config\Pipelines\Reasoning_To_Literary_Output_And_Integrity_Check.json',
 'Config\Pipelines\Mean_Publisher_Editorial_Diagnosis.json',
 'Config\Pipelines\Question_Assumption_And_Decision_Stress_Test.json',
 'Config\Pipelines\Pipeline_Error_Review_Council.json'
)) {
    $data=Get-Content -LiteralPath (Join-Path $payloadRoot $relative) -Raw -Encoding UTF8 | ConvertFrom-Json
    if ([int]$data.SchemaVersion -ne 1 -or [string]::IsNullOrWhiteSpace([string]$data.PipelinePurpose) -or @($data.Stages).Count -eq 0) { throw ('Pipeline definition validation failed: '+$relative) }
    if ($pipelineIds.Contains([string]$data.Id)) { throw ('Duplicate pipeline Id: '+$data.Id) }
    [void]$pipelineIds.Add([string]$data.Id)
    foreach ($stage in $data.Stages) {
        if ([string]::IsNullOrWhiteSpace([string]$stage.StageRole) -or [string]::IsNullOrWhiteSpace([string]$stage.OutputContract) -or [int]$stage.MaxTokens -lt 1) { throw ('Stage metadata validation failed: '+$data.Id+'/'+$stage.Id) }
    }
}

foreach ($relative in $required) {
    $source=Join-Path $payloadRoot $relative
    $destination=Join-Path $workspaceRoot $relative
    $destinationDirectory=Split-Path -Parent $destination
    if (-not (Test-Path -LiteralPath $destinationDirectory -PathType Container)) { New-Item -ItemType Directory -Path $destinationDirectory -Force | Out-Null }
    if (Test-Path -LiteralPath $destination -PathType Leaf) {
        $backup=Join-Path $backupRoot $relative
        $backupDirectory=Split-Path -Parent $backup
        if (-not (Test-Path -LiteralPath $backupDirectory -PathType Container)) { New-Item -ItemType Directory -Path $backupDirectory -Force | Out-Null }
        Copy-Item -LiteralPath $destination -Destination $backup -Force
    }
    Copy-Item -LiteralPath $source -Destination $destination -Force
    Write-Host ('Installed: '+$relative) -ForegroundColor Green
}
Write-Host ''
Write-Host 'Installation completed.' -ForegroundColor Green
Write-Host ('Backups: '+$backupRoot)
Write-Host 'Existing GGUF files, generation profiles, launch profiles, RAG indexes, library sources, compute policy and calculation verifier were not modified.'
Write-Host 'Run Pipeline Runner option 10 for the local diagnostic suite. The live KoboldCpp tokenizer check remains option 8.'
