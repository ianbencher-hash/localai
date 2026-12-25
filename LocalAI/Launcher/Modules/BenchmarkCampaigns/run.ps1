[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$WorkspaceRoot,
    [Parameter(Mandatory=$true)][string]$ModuleRoot
)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$WorkspaceRoot=[System.IO.Path]::GetFullPath($WorkspaceRoot)
$pipelineModuleRoot=Join-Path $WorkspaceRoot 'Launcher\Modules\PipelineRunner'
$pipelineRunner=Join-Path $pipelineModuleRoot 'run.ps1'
if(-not (Test-Path -LiteralPath $pipelineRunner -PathType Leaf)){
    throw ('Pipeline Runner required by the current benchmark campaign is missing: '+$pipelineRunner)
}
Write-Host ''
Write-Host 'CURRENT BENCHMARK CAMPAIGN' -ForegroundColor Cyan
Write-Host 'Matched Multi-Scenario Support-Model Pilot' -ForegroundColor White
Write-Host '18 matched pipeline jobs | 51 serial model-stage generations' -ForegroundColor Green
Write-Host 'This is the current pipeline campaign. Qwen semantic batteries are separate and are not included here.' -ForegroundColor DarkGray
Write-Host ''
& $pipelineRunner -WorkspaceRoot $WorkspaceRoot -ModuleRoot $pipelineModuleRoot -OpenBenchmarkCampaign
if($LASTEXITCODE -and $LASTEXITCODE -ne 0){throw ('Pipeline campaign runner returned exit code '+$LASTEXITCODE)}
