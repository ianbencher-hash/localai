[CmdletBinding()]
param([string]$WorkspaceRoot = '')
$ErrorActionPreference='Stop'
if([string]::IsNullOrWhiteSpace($WorkspaceRoot)){
    $WorkspaceRoot=Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $PSScriptRoot))
}
$WorkspaceRoot=[System.IO.Path]::GetFullPath($WorkspaceRoot)
$launcher=Join-Path $WorkspaceRoot 'Launcher\Core\Launcher.ps1'
$pipelineRunner=Join-Path $WorkspaceRoot 'Launcher\Modules\PipelineRunner\run.ps1'
$pipelineModule=Join-Path $WorkspaceRoot 'Launcher\Modules\PipelineRunner\module.json'
$campaignRunner=Join-Path $WorkspaceRoot 'Launcher\Modules\BenchmarkCampaigns\run.ps1'
$campaignModule=Join-Path $WorkspaceRoot 'Launcher\Modules\BenchmarkCampaigns\module.json'
$legacyDefinitions=@(
    'Config\Pipelines\Kestrel_Shelf_Benchmark_Council_Gemma_Validated.json',
    'Config\Pipelines\Kestrel_Shelf_Benchmark_Gemma_NemotronDualSpecialists_v0151.json',
    'Config\Pipelines\Kestrel_Shelf_Benchmark_Gemma_NemotronTimeline_PhiNPC_v0151.json',
    'Config\Pipelines\Kestrel_Shelf_Benchmark_Gemma_Phi_Specialists_v0150.json'
)
$required=@($launcher,$pipelineRunner,$pipelineModule,$campaignRunner,$campaignModule)
foreach($relative in $legacyDefinitions){$required+=Join-Path $WorkspaceRoot $relative}
foreach($path in $required){if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw ('Menu overhaul diagnostic required file missing: '+$path)}}
$checks=New-Object System.Collections.ArrayList
function Add-Check([string]$Name,[bool]$Passed,[string]$Detail){
    [void]$script:checks.Add([pscustomobject]@{Name=$Name;Passed=$Passed;Detail=$Detail})
    if($Passed){Write-Host ('[PASS] '+$Name) -ForegroundColor Green}
    else{Write-Host ('[FAIL] '+$Name+' - '+$Detail) -ForegroundColor Red}
}
$launcherText=Get-Content -LiteralPath $launcher -Raw -Encoding UTF8
$pipelineText=Get-Content -LiteralPath $pipelineRunner -Raw -Encoding UTF8
$campaignText=Get-Content -LiteralPath $campaignRunner -Raw -Encoding UTF8
foreach($path in @($launcher,$pipelineRunner,$campaignRunner)){
    $tokens=$null;$parseErrors=$null
    [void][System.Management.Automation.Language.Parser]::ParseFile($path,[ref]$tokens,[ref]$parseErrors)
    Add-Check ('PowerShell 5.1 syntax: '+(Split-Path -Leaf $path)) (@($parseErrors).Count -eq 0) (@($parseErrors|ForEach-Object{$_.Message}) -join '; ')
}
$pipelineManifest=Get-Content -LiteralPath $pipelineModule -Raw -Encoding UTF8 | ConvertFrom-Json
$campaignManifest=Get-Content -LiteralPath $campaignModule -Raw -Encoding UTF8 | ConvertFrom-Json
Add-Check 'Legacy standalone benchmark module is hidden, not deleted' ($launcherText.Contains("standalone-model-benchmarks") -and $launcherText.Contains('Hidden legacy standalone benchmark workbench') -and (Test-Path -LiteralPath (Join-Path $WorkspaceRoot 'Launcher\Modules\StandaloneBenchmarks\run.ps1') -PathType Leaf)) 'The v0.17.0 runner stays installed while the main launcher omits its old menu entry.'
Add-Check 'Benchmark Campaign Center is a registered top-level module' ([string]$campaignManifest.Id -eq 'benchmark-campaign-center' -and [string]$campaignManifest.Name -eq 'Benchmark Campaign Center' -and [int]$campaignManifest.Order -eq 17) 'The current pilot must be obvious in the main launcher, before the ordinary Pipeline Workbench.'
Add-Check 'Pipeline Runner is labelled for ordinary work' ([string]$pipelineManifest.Name -eq 'Pipeline Workbench and Model Presets' -and [string]$pipelineManifest.Description -match 'ordinary serial and multi-model pipelines') 'Ordinary pipelines and campaign execution must have separate entry points.'
Add-Check 'Thermal counter is assigned before any strict-mode read' ($pipelineText.Contains('$script:ThermalConsecutiveHeavyRuns = 0') -and $pipelineText.IndexOf('$script:ThermalConsecutiveHeavyRuns = 0',[System.StringComparison]::Ordinal) -lt $pipelineText.IndexOf('([int]$script:ThermalConsecutiveHeavyRuns)',[System.StringComparison]::Ordinal) -and -not $pipelineText.Contains('if ($null -eq $script:ThermalConsecutiveHeavyRuns)')) 'Undefined script-scoped state must never be read under Set-StrictMode.'
Add-Check 'Campaign Center has a direct campaign-only route' ($campaignText.Contains('-OpenBenchmarkCampaign') -and $pipelineText.Contains('[switch]$OpenBenchmarkCampaign') -and $pipelineText.Contains('if ($OpenBenchmarkCampaign)')) 'The campaign opens without navigating the generic pipeline menu.'
$menuStart=$pipelineText.LastIndexOf('while ($true) {')
$visibleMenu=''
if($menuStart -ge 0){$visibleMenu=$pipelineText.Substring($menuStart)}
$menuClear=($visibleMenu.Contains('1. Run a normal multi-model pipeline') -and $visibleMenu.Contains('2. Send one request using the active model preset') -and $visibleMenu.Contains('4. Model and pipeline files') -and $visibleMenu.Contains('5. Diagnostics, recovery and review') -and -not $visibleMenu.Contains('12. Run/resume matched multi-scenario support-model pilot'))
Add-Check 'Pipeline Workbench menu is shortened and campaign-free' $menuClear 'The everyday menu contains five actions and delegates file/diagnostic tasks to submenus.'
$definitionsOkay=$true
foreach($relative in $legacyDefinitions){
    $definition=Get-Content -LiteralPath (Join-Path $WorkspaceRoot $relative) -Raw -Encoding UTF8 | ConvertFrom-Json
    if($definition.BenchmarkOnly -ne $true){$definitionsOkay=$false}
}
Add-Check 'Retired Kestrel experiments are hidden from ordinary selection' $definitionsOkay 'All four old Kestrel benchmark definitions must carry BenchmarkOnly=true; source files remain in place.'
$passed=@($checks|Where-Object{$_.Passed}).Count
$failed=$checks.Count-$passed
Write-Host ("Launcher menu overhaul diagnostics: PASS={0}; FAIL={1}" -f $passed,$failed)
if($failed -gt 0){exit 1}
exit 0
