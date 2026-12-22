[CmdletBinding()]
param()
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$workspaceRoot = [System.IO.Path]::GetFullPath($PSScriptRoot)
$payloadRoot = Join-Path $workspaceRoot 'UpdatePayload'
$launcherConfig = Join-Path $workspaceRoot 'Config\Launcher.json'
$runnerPath = Join-Path $workspaceRoot 'Launcher\Modules\PipelineRunner\run.ps1'
$enginePath = Join-Path $workspaceRoot 'Launcher\Engine\PipelineEngine.ps1'
$runtimePath = Join-Path $workspaceRoot 'Launcher\Modules\RuntimeManager\run.ps1'
$profileRoot = Join-Path $workspaceRoot 'Config\GenerationProfiles\KoboldCpp'
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$backupRoot = Join-Path $workspaceRoot ('Backups\ExternalPipelines_v0.8.0\{0}' -f $stamp)

Write-Host 'LocalAI External Task Pipelines v0.8.0' -ForegroundColor Cyan
Write-Host ('Workspace: {0}' -f $workspaceRoot)
foreach ($required in @('Start_LocalAI.bat',$launcherConfig,$runnerPath,$enginePath,$runtimePath,$profileRoot)) {
    if (-not (Test-Path -LiteralPath $required)) { throw ('Required installed component not found: {0}' -f $required) }
}
if (-not (Test-Path -LiteralPath $payloadRoot -PathType Container)) { throw 'UpdatePayload is missing. Extract the complete ZIP directly into C:\LocalAI.' }

$installedRunner = Get-Content -LiteralPath $runnerPath -Raw -Encoding UTF8
$installedEngine = Get-Content -LiteralPath $enginePath -Raw -Encoding UTF8
$installedRuntime = Get-Content -LiteralPath $runtimePath -Raw -Encoding UTF8
if ($installedRunner -notmatch 'pipeline_runner_errors\.log') { throw 'PipelineRunner v0.5.1 diagnostics are missing. Apply the earlier pipeline Count hotfix first.' }
if ($installedEngine -notmatch 'LocalAI Pipeline Engine v0\.5\.1') { throw 'PipelineEngine v0.5.1 was not found. This update expects the v0.5.1 Count hotfix.' }
if ($installedRuntime -notmatch 'Verified descendant recovery shutdown v0\.5\.3') { throw 'Runtime Manager v0.5.3 was not found. Apply the Runtime Descendant Recovery hotfix before this update.' }

$payloadFiles = @(Get-ChildItem -LiteralPath $payloadRoot -File -Recurse)
if ((@($payloadFiles)).Count -lt 7) { throw 'UpdatePayload contains fewer files than expected.' }
New-Item -ItemType Directory -Path $backupRoot -Force | Out-Null
foreach ($file in $payloadFiles) {
    $relative = $file.FullName.Substring($payloadRoot.Length).TrimStart('\')
    $destination = [System.IO.Path]::GetFullPath((Join-Path $workspaceRoot $relative))
    $workspacePrefix = $workspaceRoot.TrimEnd('\') + '\'
    if (-not $destination.StartsWith($workspacePrefix,[System.StringComparison]::OrdinalIgnoreCase)) { throw ('Unsafe update path rejected: {0}' -f $relative) }
    $destinationDir = Split-Path -Parent $destination
    if (-not (Test-Path -LiteralPath $destinationDir -PathType Container)) { New-Item -ItemType Directory -Path $destinationDir -Force | Out-Null }
    if (Test-Path -LiteralPath $destination -PathType Leaf) {
        $backup = Join-Path $backupRoot $relative
        $backupDir = Split-Path -Parent $backup
        if (-not (Test-Path -LiteralPath $backupDir -PathType Container)) { New-Item -ItemType Directory -Path $backupDir -Force | Out-Null }
        Copy-Item -LiteralPath $destination -Destination $backup -Force
        Write-Host ('Backed up: {0}' -f $relative) -ForegroundColor DarkGray
    }
    Copy-Item -LiteralPath $file.FullName -Destination $destination -Force
    Write-Host ('Installed: {0}' -f $relative) -ForegroundColor Green
}

# Validate installed profile catalogue and the new pipeline definitions.
$profileFiles = @(Get-ChildItem -LiteralPath $profileRoot -Filter '*.json' -File)
$profilesById = @{}
foreach ($file in $profileFiles) {
    $profile = Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
    if (-not [string]::IsNullOrWhiteSpace([string]$profile.Id)) { $profilesById[[string]$profile.Id] = $profile }
}
if (-not $profilesById.ContainsKey('Phi-4-mini-instruct')) { throw 'Phi-4-mini-instruct generation profile was not installed.' }
$phiProfile = $profilesById['Phi-4-mini-instruct']
if (-not [bool]$phiProfile.ReadyForGeneration) { throw 'Phi-4-mini-instruct generation profile is not marked ReadyForGeneration.' }
if ((@($phiProfile.Presets)).Count -ne 4) { throw 'Phi-4-mini-instruct profile must contain exactly four conceptual presets.' }

$newPipelineRoot = Join-Path $workspaceRoot 'Config\Pipelines'
if (-not (Test-Path -LiteralPath $newPipelineRoot -PathType Container)) { New-Item -ItemType Directory -Path $newPipelineRoot -Force | Out-Null }
$requiredPipelineNames = @('Reasoning_To_Literary_Output_And_Integrity_Check.json','Mean_Publisher_Editorial_Diagnosis.json','Question_Assumption_And_Decision_Stress_Test.json')
foreach ($requiredName in $requiredPipelineNames) {
    if (-not (Test-Path -LiteralPath (Join-Path $newPipelineRoot $requiredName) -PathType Leaf)) { throw ('Required pipeline definition is missing after installation: {0}' -f $requiredName) }
}
foreach ($pipelineFile in @($requiredPipelineNames | ForEach-Object { Get-Item -LiteralPath (Join-Path $newPipelineRoot $_) })) {
    $pipeline = Get-Content -LiteralPath $pipelineFile.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
    if ([int]$pipeline.SchemaVersion -ne 1 -or [string]$pipeline.ModelBinding -ne 'StageSpecificKoboldCppModels') { throw ('Invalid pipeline schema or model binding: {0}' -f $pipelineFile.Name) }
    if ((@($pipeline.Stages)).Count -lt 3) { throw ('Pipeline has too few stages: {0}' -f $pipelineFile.Name) }
    foreach ($stage in $pipeline.Stages) {
        if ([string]::IsNullOrWhiteSpace([string]$stage.Id) -or [string]::IsNullOrWhiteSpace([string]$stage.GenerationPreset)) { throw ('Stage identity or preset missing in {0}.' -f $pipelineFile.Name) }
        if ([int]$stage.MaxTokens -lt 1 -or [int]$stage.MaxTokens -gt 32768) { throw ('Invalid MaxTokens on {0}/{1}.' -f $pipelineFile.Name,$stage.Id) }
        $profile = $null
        $hasProfileId = ($stage.PSObject.Properties.Name -contains 'ModelProfileId' -and -not [string]::IsNullOrWhiteSpace([string]$stage.ModelProfileId))
        $hasModelFile = ($stage.PSObject.Properties.Name -contains 'ModelFile' -and -not [string]::IsNullOrWhiteSpace([string]$stage.ModelFile))
        if ($hasProfileId -and $hasModelFile) { throw ('Stage {0}/{1} has both ModelFile and ModelProfileId.' -f $pipelineFile.Name,$stage.Id) }
        if ($hasProfileId) {
            if (-not $profilesById.ContainsKey([string]$stage.ModelProfileId)) { throw ('Unknown ModelProfileId {0} in {1}.' -f $stage.ModelProfileId,$pipelineFile.Name) }
            $profile = $profilesById[[string]$stage.ModelProfileId]
        } elseif ($hasModelFile) {
            if ([System.IO.Path]::IsPathRooted([string]$stage.ModelFile)) { throw ('Absolute ModelFile rejected in {0}/{1}.' -f $pipelineFile.Name,$stage.Id) }
            $found = $false
            foreach ($candidate in $profilesById.Values) {
                $candidateModelFile = ''
                if ($candidate.PSObject.Properties.Name -contains 'ModelFile') { $candidateModelFile = [string]$candidate.ModelFile }
                if (-not [string]::IsNullOrWhiteSpace($candidateModelFile) -and [string]::Equals($candidateModelFile,[string]$stage.ModelFile,[System.StringComparison]::OrdinalIgnoreCase)) { $profile=$candidate; $found=$true; break }
                $candidatePatterns = @()
                if ($candidate.PSObject.Properties.Name -contains 'ModelFilePatterns') { $candidatePatterns = @($candidate.ModelFilePatterns) }
                foreach ($pattern in $candidatePatterns) { if (-not [string]::IsNullOrWhiteSpace([string]$pattern) -and ([string]$stage.ModelFile -like [string]$pattern)) { $profile=$candidate; $found=$true; break } }
                if ($found) { break }
            }
            if (-not $found) { throw ('No generation profile matches ModelFile in {0}/{1}.' -f $pipelineFile.Name,$stage.Id) }
        } else { throw ('Every stage in {0} must specify ModelFile or ModelProfileId.' -f $pipelineFile.Name) }
        if (-not $profile.ReadyForGeneration) { throw ('Model profile {0} is not ready for {1}/{2}.' -f $profile.Id,$pipelineFile.Name,$stage.Id) }
        $presetMatches = @($profile.Presets | Where-Object { [string]$_.Id -ieq [string]$stage.GenerationPreset -or [string]$_.Name -ieq [string]$stage.GenerationPreset })
        if ((@($presetMatches)).Count -ne 1) { throw ('Preset {0} is missing or ambiguous for profile {1} in {2}/{3}.' -f $stage.GenerationPreset,$profile.Id,$pipelineFile.Name,$stage.Id) }
        if ([string]$presetMatches[0].Status -eq 'NotConfigured') { throw ('Preset {0} is not configured for profile {1} in {2}/{3}.' -f $stage.GenerationPreset,$profile.Id,$pipelineFile.Name,$stage.Id) }
    }
    Write-Host ('Validated pipeline: {0}' -f $pipeline.Name) -ForegroundColor Green
}

$finalEngine = Get-Content -LiteralPath $enginePath -Raw -Encoding UTF8
$finalRunner = Get-Content -LiteralPath $runnerPath -Raw -Encoding UTF8
if ($finalEngine -notmatch 'reasoning_content' -or $finalEngine -notmatch 'stage_reasoning:' -or $finalEngine -notmatch 'Resolve-LocalAIModelFileForProfile') { throw 'Post-install verification failed: reasoning handoff or profile-ID model resolution is missing.' }
if ($finalRunner -notmatch 'resolvedStageModelFiles' -or $finalRunner -notmatch 'ModelProfileId') { throw 'Post-install verification failed: stage model profile resolution is missing.' }
Write-Host ''
Write-Host 'LocalAI External Task Pipelines v0.8.0 installed and validated.' -ForegroundColor Green
Write-Host ('Backup folder: {0}' -f $backupRoot) -ForegroundColor DarkGray
Write-Host 'Existing pipelines, launcher modules, RAG data, model files and runtime settings were not removed.' -ForegroundColor Cyan
Write-Host 'Restart Start_LocalAI.bat before running the new pipelines.' -ForegroundColor Cyan
