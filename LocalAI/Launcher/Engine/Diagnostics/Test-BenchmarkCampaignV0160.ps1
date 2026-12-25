[CmdletBinding()]
param([string]$WorkspaceRoot = '')
$ErrorActionPreference='Stop'
if ([string]::IsNullOrWhiteSpace($WorkspaceRoot)) {
    $WorkspaceRoot=Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $PSScriptRoot))
}
$WorkspaceRoot=[System.IO.Path]::GetFullPath($WorkspaceRoot)
$pipelineRunner=Join-Path $WorkspaceRoot 'Launcher\Modules\PipelineRunner\run.ps1'
$campaignCenterRunner=Join-Path $WorkspaceRoot 'Launcher\Modules\BenchmarkCampaigns\run.ps1'
$campaignCenterModule=Join-Path $WorkspaceRoot 'Launcher\Modules\BenchmarkCampaigns\module.json'
$standaloneRunner=Join-Path $WorkspaceRoot 'Launcher\Modules\StandaloneBenchmarks\run.ps1'
$standaloneModulePath=Join-Path $WorkspaceRoot 'Launcher\Modules\StandaloneBenchmarks\module.json'
$thermalEngine=Join-Path $WorkspaceRoot 'Launcher\Engine\Compute\ThermalPacing.ps1'
$pipelineEngine=Join-Path $WorkspaceRoot 'Launcher\Engine\PipelineEngine.ps1'
$thermalTest=Join-Path $WorkspaceRoot 'Launcher\Engine\Diagnostics\Test-ThermalPacing.ps1'
$manifestTest=Join-Path $WorkspaceRoot 'Launcher\Engine\Diagnostics\Test-MatchedPipelinePilot.ps1'
$files=@($pipelineRunner,$standaloneRunner,$standaloneModulePath,$thermalEngine,$pipelineEngine,$thermalTest,$manifestTest)
foreach($path in $files){if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw "Required benchmark campaign file missing: $path"}}
$checks=New-Object System.Collections.ArrayList
function Add-Check([string]$Name,[bool]$Passed,[string]$Detail) {
    [void]$script:checks.Add([pscustomobject]@{Name=$Name;Passed=$Passed;Detail=$Detail})
    if(-not $Passed){Write-Host "[FAIL] $Name - $Detail" -ForegroundColor Red}
    else{Write-Host "[PASS] $Name" -ForegroundColor Green}
}
foreach($path in @($pipelineRunner,$standaloneRunner,$thermalEngine,$thermalTest,$manifestTest)){
    $tokens=$null;$parseErrors=$null
    [void][System.Management.Automation.Language.Parser]::ParseFile($path,[ref]$tokens,[ref]$parseErrors)
    Add-Check ("PowerShell 5.1 syntax: "+(Split-Path -Leaf $path)) (@($parseErrors).Count -eq 0) (@($parseErrors|ForEach-Object{$_.Message}) -join '; ')
}
$pipelineText=Get-Content -LiteralPath $pipelineRunner -Raw -Encoding UTF8
$standaloneText=Get-Content -LiteralPath $standaloneRunner -Raw -Encoding UTF8
$thermalText=Get-Content -LiteralPath $thermalEngine -Raw -Encoding UTF8
$pipelineEngineText=Get-Content -LiteralPath $pipelineEngine -Raw -Encoding UTF8
Add-Check 'Pipeline runner uses benchmark-only preset overlays' ($pipelineText.Contains('Get-LocalAIPipelineBenchmarkPreset') -and $pipelineText.Contains('BenchmarkPresetSetId')) 'Temporary sampler values must be applied at request time without modifying profile files.'
Add-Check 'Benchmark-only pipelines hidden from normal menu' ($pipelineText.Contains('BenchmarkOnly') -and $pipelineText.Contains('$normalDefinitionFiles')) 'Pilot definitions should only be accessible through explicit campaign ID.'
Add-Check 'Pipeline campaign is checkpointed and resumable' ($pipelineText.Contains('Invoke-PipelineBenchmarkCampaign') -and $pipelineText.Contains('Save-PipelineBenchmarkCampaignState')) 'Campaign runner and state writer must exist.'
Add-Check 'Matched campaign supports explicit independent replication' ($pipelineText.Contains("Type REPEAT") -and $pipelineText.Contains('BenchmarkReplicationIndex') -and $pipelineText.Contains('ReplicationIndex')) 'A completed first-pass matrix can be repeated without overwriting prior RunIds.'
$hasCampaignCenter=((Test-Path -LiteralPath $campaignCenterRunner -PathType Leaf) -and (Test-Path -LiteralPath $campaignCenterModule -PathType Leaf))
if($hasCampaignCenter){
    $campaignCenterText=Get-Content -LiteralPath $campaignCenterRunner -Raw -Encoding UTF8
    Add-Check 'Pipeline campaign has a dedicated top-level entry' ($campaignCenterText.Contains('-OpenBenchmarkCampaign') -and $pipelineText.Contains('[switch]$OpenBenchmarkCampaign') -and $pipelineText.Contains('if ($OpenBenchmarkCampaign)') -and -not $pipelineText.Contains('12. Run/resume matched multi-scenario support-model pilot')) 'The Benchmark Campaign Center opens the campaign directly; normal pipeline menus remain focused on ordinary work.'
    $counterInitIndex=$pipelineText.IndexOf('$script:ThermalConsecutiveHeavyRuns = 0',[System.StringComparison]::Ordinal)
    $counterReadIndex=$pipelineText.IndexOf('([int]$script:ThermalConsecutiveHeavyRuns)',[System.StringComparison]::Ordinal)
    Add-Check 'Thermal heavy-run state is initialized before strict-mode reads' ($counterInitIndex -ge 0 -and $counterReadIndex -gt $counterInitIndex -and -not $pipelineText.Contains('if ($null -eq $script:ThermalConsecutiveHeavyRuns)')) 'The module assigns the state directly before any benchmark stage can read it.'
}elseif($standaloneText.Contains('Get-LocalAIThermalCooldownDecision')){
    Add-Check 'Preserved standalone runner fixture does not require a campaign menu module' (-not $hasCampaignCenter) 'The v0.17.0 preservation-only fixture checks the standalone pair and must not require the separate campaign-center module.'
}elseif($pipelineText.Contains('[switch]$OpenBenchmarkCampaign')){
    Add-Check 'Campaign runner direct entry remains available during the v0.6 package bridge' ($pipelineText.Contains('if ($OpenBenchmarkCampaign)') -and $pipelineText.Contains('Invoke-PipelineBenchmarkCampaign')) 'The campaign execution entry point is present; the v0.7 overlay separately installs and tests the visible Campaign Center module.'
}else{
    Add-Check 'Legacy v0.6 campaign menu remains reachable before the v0.7 overlay' ($pipelineText.Contains("12. Run/resume matched multi-scenario support-model pilot") -and $pipelineText.Contains("'12' { Invoke-PipelineBenchmarkCampaign }")) 'A pre-overhaul v0.6 installation still exposes its original campaign entry until the v0.7 menu overlay is installed.'
}
Add-Check 'DeepSeek trace must be API reasoning_content' ($pipelineText.Contains('ReasoningSourceRequired') -and $pipelineText.Contains('required reasoning source')) 'The exact source field must be verified before handoff.'
$standaloneModule=Get-Content -LiteralPath $standaloneModulePath -Raw -Encoding UTF8 | ConvertFrom-Json
$actualStandaloneRunnerHash=(Get-FileHash -LiteralPath $standaloneRunner -Algorithm SHA256).Hash.ToLowerInvariant()
$actualStandaloneModuleHash=(Get-FileHash -LiteralPath $standaloneModulePath -Algorithm SHA256).Hash.ToLowerInvariant()
$expectedV017RunnerHash='2c0cefec6126ba63c25939134086d4eac37ae3deb550091c46e7a60e2d5cf21d'
$expectedV017ModuleHash='c94af540ebabbabe2ca5a42e98a65ae137642d95f810cca2d29929c55726bfad'
$isPreservedV017Pair=($actualStandaloneRunnerHash -eq $expectedV017RunnerHash -and $actualStandaloneModuleHash -eq $expectedV017ModuleHash)
$isPartialV017Pair=(($actualStandaloneRunnerHash -eq $expectedV017RunnerHash) -xor ($actualStandaloneModuleHash -eq $expectedV017ModuleHash))
if($isPreservedV017Pair){
    $v017MetadataOkay=([string]$standaloneModule.Id -eq 'standalone-model-benchmarks' -and [string]$standaloneModule.Version -eq '0.17.0' -and @($standaloneModule.RequiredPaths).Count -ge 10)
    Add-Check 'Standalone Workbench v0.17.0 exact runner/module pair is preserved' $v017MetadataOkay 'The recognized pair must retain its v0.17.0 module contract and required-path inventory.'
    $v017Markers=@('Get-LocalAIThermalCooldownDecision','ThermalCooldownGate.ps1','NightlyQualification.ps1','Get-StandaloneBatchDisposition','ReasoningTraceOnly')
    $missingV017Markers=@($v017Markers|Where-Object{-not $standaloneText.Contains($_)})
    Add-Check 'Standalone Workbench v0.17.0 cooldown/nightly contract remains present' ($missingV017Markers.Count -eq 0) ('Missing v0.17.0 contract markers: '+($missingV017Markers -join ', '))
    $noV06PacingEngine=(-not $standaloneText.Contains('Get-LocalAIThermalPacingDecision'))
    $usesV017Decision=$standaloneText.Contains('Get-LocalAIThermalCooldownDecision')
    $usesV017Duration=$standaloneText.Contains('$run.CooldownDurationSeconds = [int]$cooldownDecision.EffectiveCooldownSeconds')
    $preservesRequestedMinimum=$standaloneText.Contains('if ($outcome.Run.CooldownDurationSeconds -gt $idleSeconds)')
    $usesPersistedV017Wait=($standaloneText.Contains('Wait-StandalonePostRunCooldown -JobId') -and $standaloneText.Contains('PostRunIdleUntil') -and $standaloneText.Contains('PostRunIdleStatus'))
    $nativeV017CooldownPath=($noV06PacingEngine -and $usesV017Decision -and $usesV017Duration -and $preservesRequestedMinimum -and $usesPersistedV017Wait)
    Add-Check 'v0.6 adaptive pacing is not layered over the v0.17.0 cooldown gate' $nativeV017CooldownPath 'The preserved runner must use ThermalCooldownGate decisions, retain the requested idle as a minimum, and resume its persisted queue wait without invoking the v0.6 adaptive-pacing engine.'
    Add-Check 'Standalone v0.17.0 output-budget behaviour remains byte-for-byte unchanged' ($actualStandaloneRunnerHash -eq $expectedV017RunnerHash) 'The installer must retain the exact runner rather than grafting the v0.6 strict-budget caller onto it.'
}elseif($isPartialV017Pair){
    Add-Check 'Standalone Workbench v0.17.0 pair is not partially mixed' $false 'Only one member of the exact v0.17.0 runner/module pair is present.'
}else{
    Add-Check 'Standalone benchmark runner invokes adaptive pacing' ($standaloneText.Contains('Get-LocalAIThermalPacingDecision') -and $standaloneText.Contains('Wait-StandalonePostRunCooldown') -and $standaloneText.Contains("PostRunIdlePolicy='AdaptiveWorkload'")) 'Adaptive pacing decision and serialized queue wait must be connected.'
    Add-Check 'Legacy queue idle values are preserved as minimums' ($standaloneText.Contains("'LegacyFixedMinimum'") -and $standaloneText.Contains('RequestedPostRunIdleSeconds')) 'Existing jobs are migrated without removing their configured idle interval.'
    $legacyMinimumMatches=[regex]::Matches($standaloneText,'LegacyFixedMinimum''\)\s*\{\s*\$requestedMinimum\s*=\s*\[int\]\$Job\.RequestedPostRunIdleSeconds\s*\}')
    Add-Check 'Legacy minimum is not compounded from prior adaptive intervals' ($legacyMinimumMatches.Count -eq 2) ('Expected two branches using the original RequestedPostRunIdleSeconds value; found '+$legacyMinimumMatches.Count+'.')
}
Add-Check 'Thermal policy does not claim temperature telemetry by default' ($thermalText.Contains("Unavailable_TimerFallback") -and $thermalText.Contains('TelemetryStatus = $TelemetryStatus')) 'Unknown sensor data remains explicitly unavailable.'
Add-Check 'Shared completion engine has opt-in strict output-budget gate' ($pipelineEngineText.Contains('[switch]$RequireFullOutputBudget') -and $pipelineEngineText.Contains('Strict benchmark budget rejected before dispatch') -and $pipelineEngineText.Contains("['GenerationDispatched']") -and $pipelineEngineText.Contains('$false')) 'Benchmark callers must refuse dispatch rather than silently shrink max_tokens.'
Add-Check 'Pipeline campaign opts into strict output-budget gate' ($pipelineText.Contains('-RequireFullOutputBudget:$NonInteractiveBenchmarkRun')) 'Only non-interactive campaign runs enable strict full-output fit.'
if(-not $isPreservedV017Pair -and -not $isPartialV017Pair){
    Add-Check 'Standalone benchmark path opts into strict output-budget gate' ($standaloneText.Contains('-RequireFullOutputBudget')) 'The v0.6 standalone benchmark path must preserve its requested output budget.'
}
$passed=@($checks|Where-Object{$_.Passed}).Count
$failed=$checks.Count-$passed
Write-Host ("Campaign integration diagnostics: PASS={0}; FAIL={1}" -f $passed,$failed)
if($failed -gt 0){exit 1}
exit 0
