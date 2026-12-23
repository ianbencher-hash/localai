[CmdletBinding()]
param()
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$workspaceRoot=[System.IO.Path]::GetFullPath($PSScriptRoot)
$payloadRoot=Join-Path $workspaceRoot 'UpdatePayload'
$backupStamp=Get-Date -Format 'yyyyMMdd_HHmmss_fff'
$backupRoot=Join-Path $workspaceRoot ('Backups\DeepSeekReasoningHandoff_v0.10.1\'+$backupStamp)
$required=@(
 'Launcher\Engine\PipelineEngine.ps1',
 'Launcher\Modules\PipelineRunner\run.ps1',
 'Launcher\Engine\Diagnostics\Test-PipelineReliability.ps1',
 'Config\Pipelines\Reasoning_To_Literary_Output_And_Integrity_Check.json',
 'Config\Pipelines\Mean_Publisher_Editorial_Diagnosis.json',
 'Config\Pipelines\Question_Assumption_And_Decision_Stress_Test.json',
 'Config\Pipelines\Pipeline_Error_Review_Council.json'
)
Write-Host 'LocalAI DeepSeek Reasoning-Only Handoff v0.10.1' -ForegroundColor Cyan
Write-Host ('Workspace: '+$workspaceRoot)
foreach ($relative in $required) {
    $source=Join-Path $payloadRoot $relative
    if (-not (Test-Path -LiteralPath $source -PathType Leaf)) { throw ('Required update file is missing: '+$relative) }
}
$engineText=Get-Content -LiteralPath (Join-Path $payloadRoot 'Launcher\Engine\PipelineEngine.ps1') -Raw -Encoding UTF8
$runnerText=Get-Content -LiteralPath (Join-Path $payloadRoot 'Launcher\Modules\PipelineRunner\run.ps1') -Raw -Encoding UTF8
foreach ($marker in @('REASONING-TRACE HANDOFF MODE','function Assert-LocalAIRequiredReasoningTrace','Your ordinary assistant final answer is retained in the run archive for audit only')) {
    if (-not $engineText.Contains($marker)) { throw ('Engine validation failed; required marker missing: '+$marker) }
}
foreach ($marker in @('Assert-LocalAIRequiredReasoningTrace','ReasoningTraceMissing')) {
    if (-not $runnerText.Contains($marker)) { throw ('Runner validation failed; required marker missing: '+$marker) }
}
foreach ($relative in @(
 'Config\Pipelines\Reasoning_To_Literary_Output_And_Integrity_Check.json',
 'Config\Pipelines\Mean_Publisher_Editorial_Diagnosis.json',
 'Config\Pipelines\Question_Assumption_And_Decision_Stress_Test.json',
 'Config\Pipelines\Pipeline_Error_Review_Council.json'
)) {
    $data=Get-Content -LiteralPath (Join-Path $payloadRoot $relative) -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($stage in $data.Stages) {
        if ([string]::IsNullOrWhiteSpace([string]$stage.StageRole) -or [string]::IsNullOrWhiteSpace([string]$stage.OutputContract)) { throw ('Pipeline stage metadata missing: '+$data.Id+'/'+$stage.Id) }
        if ([bool]$stage.ReasoningRequired -and -not [bool]$stage.ReasoningHandoffOnly) { throw ('ReasoningRequired stage must declare ReasoningHandoffOnly: '+$data.Id+'/'+$stage.Id) }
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
Write-Host 'Only the pipeline engine, runner, four pipeline definitions and diagnostic script were changed.'
Write-Host 'GGUF files, model profiles, launch profiles, RAG indexes, source libraries, compute policy and calculator were not modified.'
Write-Host 'Run Pipeline Runner option 10. The new report is 10_DeepSeek_Reasoning_Only_Handoff.txt.'
