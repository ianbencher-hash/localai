[CmdletBinding()]
param()
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$workspaceRoot=[System.IO.Path]::GetFullPath($PSScriptRoot)
$payloadRoot=Join-Path $workspaceRoot 'UpdatePayload'
$stamp=Get-Date -Format 'yyyyMMdd-HHmmss'
$backupRoot=Join-Path $workspaceRoot ('Backups\ContextHandoffManager_v0.9.0\{0}' -f $stamp)
Write-Host 'LocalAI Context and Handoff Manager v0.9.0' -ForegroundColor Cyan
$requiredFiles=@(
 'Launcher\Engine\PipelineEngine.ps1',
 'Launcher\Modules\PipelineRunner\run.ps1',
 'Config\Pipelines\Reasoning_To_Literary_Output_And_Integrity_Check.json',
 'Config\Pipelines\Mean_Publisher_Editorial_Diagnosis.json',
 'Config\Pipelines\Question_Assumption_And_Decision_Stress_Test.json'
)
foreach ($required in @('Start_LocalAI.bat',(Join-Path $workspaceRoot 'Launcher\Modules\PipelineRunner\run.ps1'),(Join-Path $workspaceRoot 'Launcher\Modules\RuntimeManager\run.ps1'),(Join-Path $workspaceRoot 'Config\Pipelines'),(Join-Path $workspaceRoot 'Config\GenerationProfiles\KoboldCpp'))) {
 if (-not (Test-Path -LiteralPath $required)) { throw ('Required installed component not found: {0}' -f $required) }
}
if (-not (Test-Path -LiteralPath $payloadRoot -PathType Container)) { throw 'UpdatePayload is missing. Extract the complete ZIP directly into C:\LocalAI.' }
foreach ($relative in $requiredFiles) { $source=Join-Path $payloadRoot $relative; if (-not (Test-Path -LiteralPath $source -PathType Leaf)) { throw ('Required update file missing: {0}' -f $relative) } }
# Extra files from earlier extractions are ignored; only the exact allowlist is installed.
$engine=Get-Content -LiteralPath (Join-Path $payloadRoot 'Launcher\Engine\PipelineEngine.ps1') -Raw -Encoding UTF8
$runner=Get-Content -LiteralPath (Join-Path $payloadRoot 'Launcher\Modules\PipelineRunner\run.ps1') -Raw -Encoding UTF8
foreach ($marker in @('Get-LocalAIKoboldContextLimit','Get-LocalAIKoboldMessageTokenCount','Limit-LocalAITextToTokens','WasTruncated','Get-LocalAIHttpFailureDetails')) { if ($engine -notmatch [regex]::Escape($marker)) { throw ('Pipeline engine is missing required context-management function/marker: {0}' -f $marker) } }
foreach ($marker in @('LastAttemptedStage','HandoffTokenLimits','Show-ContextDiagnostics','ExpandedUserPrompt')) { if ($runner -notmatch [regex]::Escape($marker)) { throw ('Pipeline runner is missing required handoff/diagnostic marker: {0}' -f $marker) } }
foreach ($relative in @($requiredFiles | Where-Object { $_ -like '*.json' })) { $null=Get-Content -LiteralPath (Join-Path $payloadRoot $relative) -Raw -Encoding UTF8 | ConvertFrom-Json }
$main=Get-Content -LiteralPath (Join-Path $payloadRoot 'Config\Pipelines\Reasoning_To_Literary_Output_And_Integrity_Check.json') -Raw -Encoding UTF8 | ConvertFrom-Json
if ($main.ContextManager.Mode -ne 'ExactTokenizerPreflight' -or $main.Stages.Count -ne 4 -or $main.FinalOutputStageId -ne 'phi_integrity_audit') { throw 'Main pipeline context/final-output configuration did not validate.' }
foreach ($stage in @($main.Stages)) { if (-not $stage.HandoffTokenLimits -and $stage.Id -ne 'deepseek_analysis') { throw ('Main pipeline stage {0} is missing explicit handoff limits.' -f $stage.Id) } }
New-Item -ItemType Directory -Path $backupRoot -Force | Out-Null
$prefix=$workspaceRoot.TrimEnd('\')+'\'
foreach ($relative in $requiredFiles) {
 $source=Join-Path $payloadRoot $relative
 $destination=[System.IO.Path]::GetFullPath((Join-Path $workspaceRoot $relative))
 if (-not $destination.StartsWith($prefix,[System.StringComparison]::OrdinalIgnoreCase)) { throw ('Unsafe destination rejected: {0}' -f $relative) }
 $dir=Split-Path -Parent $destination; if (-not (Test-Path -LiteralPath $dir -PathType Container)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
 if (Test-Path -LiteralPath $destination -PathType Leaf) { $backup=Join-Path $backupRoot $relative; $bd=Split-Path -Parent $backup; if (-not (Test-Path -LiteralPath $bd -PathType Container)) { New-Item -ItemType Directory -Path $bd -Force | Out-Null }; Copy-Item -LiteralPath $destination -Destination $backup -Force }
 Copy-Item -LiteralPath $source -Destination $destination -Force
 Write-Host ('Installed: {0}' -f $relative) -ForegroundColor Green
}
Write-Host ''
Write-Host 'Context and Handoff Manager v0.9.0 installed.' -ForegroundColor Green
Write-Host ('Backups: {0}' -f $backupRoot) -ForegroundColor DarkGray
Write-Host 'Only five allowlisted files were installed. Existing models, runtime profiles, RAG data and source documents were not changed.' -ForegroundColor Cyan
