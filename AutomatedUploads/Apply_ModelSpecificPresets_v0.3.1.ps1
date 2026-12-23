[CmdletBinding()]
param()
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$workspaceRoot=[System.IO.Path]::GetFullPath($PSScriptRoot)
$payloadRoot=Join-Path $workspaceRoot 'UpdatePayload'
$launcherBat=Join-Path $workspaceRoot 'Start_LocalAI.bat'
$configPath=Join-Path $workspaceRoot 'Config\Launcher.json'
$backupRoot=Join-Path $workspaceRoot 'Backups\ModelSpecificPresets_v0.3.1'
Write-Host 'LocalAI Model-Specific Generation Profiles v0.3.1' -ForegroundColor Cyan
Write-Host ('Workspace: {0}' -f $workspaceRoot)
if (-not (Test-Path -LiteralPath $launcherBat -PathType Leaf)) { throw 'Start_LocalAI.bat was not found. Extract this update directly into C:\LocalAI.' }
if (-not (Test-Path -LiteralPath $configPath -PathType Leaf)) { throw 'Config\Launcher.json was not found. This update requires the existing LocalAI workspace.' }
if (-not (Test-Path -LiteralPath $payloadRoot -PathType Container)) { throw 'UpdatePayload folder was not found. Extract the complete ZIP first.' }
$files=@(Get-ChildItem -LiteralPath $payloadRoot -File -Recurse)
if ($files.Count -eq 0) { throw 'UpdatePayload contains no files.' }
foreach ($file in $files) {
    $relative=$file.FullName.Substring($payloadRoot.Length).TrimStart('\')
    $target=[System.IO.Path]::GetFullPath((Join-Path $workspaceRoot $relative))
    $prefix=$workspaceRoot.TrimEnd('\')+'\'
    if (-not $target.StartsWith($prefix,[System.StringComparison]::OrdinalIgnoreCase)) { throw ('Unsafe update path rejected: {0}' -f $relative) }
    $dir=Split-Path -Parent $target; if (-not (Test-Path -LiteralPath $dir -PathType Container)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    if (Test-Path -LiteralPath $target -PathType Leaf) {
        $backup=Join-Path $backupRoot $relative; $backupDir=Split-Path -Parent $backup
        if (-not (Test-Path -LiteralPath $backupDir -PathType Container)) { New-Item -ItemType Directory -Path $backupDir -Force | Out-Null }
        Copy-Item -LiteralPath $target -Destination $backup -Force; Write-Host ('Backed up: {0}' -f $relative) -ForegroundColor DarkGray
    }
    Copy-Item -LiteralPath $file.FullName -Destination $target -Force; Write-Host ('Installed: {0}' -f $relative) -ForegroundColor Green
}
$manifestPath=Join-Path $workspaceRoot 'Launcher\Modules\PipelineRunner\module.json'
$enginePath=Join-Path $workspaceRoot 'Launcher\Engine\PipelineEngine.ps1'
$runnerPath=Join-Path $workspaceRoot 'Launcher\Modules\PipelineRunner\run.ps1'
foreach ($p in @($manifestPath,$enginePath,$runnerPath)) { if (-not (Test-Path -LiteralPath $p -PathType Leaf)) { throw ('Post-install verification failed: missing {0}' -f $p) } }
$manifest=Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ([string]$manifest.Id -ne 'pipeline-runner') { throw 'Unexpected PipelineRunner module Id.' }
foreach ($r in @($manifest.RequiredPaths)) { if (-not (Test-Path -LiteralPath (Join-Path $workspaceRoot ([string]$r))) ) { throw ('Required path missing after installation: {0}' -f $r) } }
$profileRoot=Join-Path $workspaceRoot 'Config\GenerationProfiles\KoboldCpp'
$profileFiles=@(Get-ChildItem -LiteralPath $profileRoot -Filter '*.json' -File)
if ($profileFiles.Count -lt 4) { throw 'Expected at least four model generation profiles.' }
foreach ($f in $profileFiles) { $p=Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8 | ConvertFrom-Json; if ([int]$p.SchemaVersion -ne 1) { throw ('Unsupported profile schema: {0}' -f $f.Name) }; if (@($p.Presets).Count -ne 4) { throw ('Profile must contain exactly four presets: {0}' -f $f.Name) }; if ($p.ReadyForGeneration) { foreach ($mode in @('Balanced','Analytical-Conservative','Creative-Exploratory','Roleplay-Expressive')) { if (@($p.Presets | Where-Object { [string]$_.Id -eq $mode }).Count -ne 1) { throw ('Profile {0} is missing mode {1}.' -f $f.Name,$mode) } } } }
Write-Host ''; Write-Host 'Model-specific profile update installed. JSON/profile structure checks passed.' -ForegroundColor Green
Write-Host ('Backup folder: {0}' -f $backupRoot) -ForegroundColor DarkGray
Write-Host 'The legacy Config\GenerationPresets.json is retained as a backup/reference but is no longer used by the runner.' -ForegroundColor DarkGray
Write-Host 'No model-loading profiles, GGUF files, Chat Environment files, Open WebUI settings or RAG files were changed.' -ForegroundColor DarkGray
