#requires -Version 5.1
[CmdletBinding()]
param([switch]$PreflightOnly)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$workspaceRoot=[System.IO.Path]::GetFullPath($PSScriptRoot)
$payloadRoot=Join-Path $workspaceRoot 'UpdatePayload'
$manifestPath=Join-Path $payloadRoot 'UpdateManifest.json'
$required=@(
 'Launcher\Engine\Diagnostics\Test-PipelineReliability.ps1',
 'Launcher\Engine\TaskGraphValidator.ps1',
 'Config\TaskGraphs\Examples\Prompt_Decomposition_Research_Writing_v1.json',
 'Config\Pipelines\Kestrel_Shelf_Benchmark_Gemma_Specialist_Decomposition_v0131.json',
 'Config\Pipelines\Archive\Superseded_Kestrel_Baselines\Kestrel_Shelf_Benchmark_Council.json',
 'Config\Pipelines\Archive\Superseded_Kestrel_Baselines\Kestrel_Shelf_Benchmark_Council_Gemma.json',
 'Documentation\BENCHMARK_PIPELINE_DISPOSITION_v0.14.0.txt',
 'Documentation\TASK_GRAPH_FOUNDATION_AND_ENGINEERING_BENCHMARK_v0.14.0.txt',
 'Documentation\KESTREL_GEMMA_SPECIALIST_AB_EXPERIMENT_v0.14.0.txt'
)
$dependencies=@(
 'Launcher\Engine\PipelineEngine.ps1',
 'Launcher\Engine\PipelineOutputValidator.ps1',
 'Launcher\Engine\CalculationVerifier.py',
 'Launcher\Modules\PipelineRunner\run.ps1',
 'Launcher\Modules\RuntimeManager\run.ps1',
 'Config\Pipelines\Kestrel_Shelf_Benchmark_Council_Gemma_Validated.json',
 'Config\Calculations\Examples\KestrelShelf_Benchmark_CalculationPlan_v1.json',
 'Documentation\Benchmarks\Kestrel_Shelf_Authoritative_Facts_v0.10.2.4.txt',
 'Documentation\Benchmarks\Kestrel_Shelf_Benchmark_Council_Input_v0.10.2.txt',
 'Config\GenerationProfiles\KoboldCpp\Gemma-4-26B-A4B.json'
)
foreach($relative in $dependencies){$path=Join-Path $workspaceRoot $relative;if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw ('Required installed dependency is missing: '+$path)}}
if(-not(Test-Path -LiteralPath $manifestPath -PathType Leaf)){throw 'UpdatePayload\UpdateManifest.json is missing.'}
$manifest=Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8|ConvertFrom-Json
if([int]$manifest.SchemaVersion -ne 1 -or [string]$manifest.Version -ne '0.14.0'){throw 'Unsupported package manifest or version.'}
if(@($required|Select-Object -Unique).Count -ne $required.Count){throw 'Installer allowlist contains duplicate paths.'}
$items=@($manifest.Files)
if($items.Count -ne $required.Count){throw ('Manifest count mismatch: expected {0}; found {1}.' -f $required.Count,$items.Count)}
$allow=@{};foreach($relative in $required){$allow[$relative.ToLowerInvariant()]=$true}
$manifestPaths=@{}
foreach($item in $items){
 $relative=([string]$item.Path).Replace('/','\')
 if(-not $allow.ContainsKey($relative.ToLowerInvariant())){throw ('Unapproved manifest path: '+$relative)}
 if($manifestPaths.ContainsKey($relative.ToLowerInvariant())){throw ('Duplicate manifest path: '+$relative)}
 $manifestPaths[$relative.ToLowerInvariant()]=$true
 $source=[System.IO.Path]::GetFullPath((Join-Path $payloadRoot $relative))
 $prefix=[System.IO.Path]::GetFullPath($payloadRoot).TrimEnd('\','/')+[System.IO.Path]::DirectorySeparatorChar
 if(-not $source.StartsWith($prefix,[System.StringComparison]::OrdinalIgnoreCase)){throw ('Payload path escapes UpdatePayload: '+$relative)}
 if(-not(Test-Path -LiteralPath $source -PathType Leaf)){throw ('Payload file missing: '+$relative)}
 $file=Get-Item -LiteralPath $source
 if([long]$file.Length -ne [long]$item.Length){throw ('Payload length mismatch: '+$relative)}
 $hash=(Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash.ToLowerInvariant()
 if($hash -ne ([string]$item.Sha256).ToLowerInvariant()){throw ('Payload SHA-256 mismatch: '+$relative)}
 if($relative -like '*.ps1' -or $relative -like '*.bat'){$bytes=[System.IO.File]::ReadAllBytes($source);foreach($b in $bytes){if($b -gt 127){throw ('PowerShell/BAT payload must be ASCII-only: '+$relative)}}}
}
foreach($relative in $required){if(-not $manifestPaths.ContainsKey($relative.ToLowerInvariant())){throw ('Manifest omits required path: '+$relative)}}

$specialistRelative='Config\Pipelines\Kestrel_Shelf_Benchmark_Gemma_Specialist_Decomposition_v0131.json'
$specialistNewHash='fb334c85dfd67f3ce39ddf947a3921b923b31c16e3d72fc168444b2bc7ccb7f1'
$specialistOldHash='23bc0e5f1cb080e3702870c3b3665ede4ad55ba351e38d926774604a205d992f'
$reliabilityRelative='Launcher\Engine\Diagnostics\Test-PipelineReliability.ps1'
$reliabilityNewHash=([string](@($items|Where-Object{([string]$_.Path).Replace('/','\') -ieq $reliabilityRelative})[0].Sha256)).ToLowerInvariant()
$reliabilityOldHash='7856d94dd541129d428994c8dc54701085dc24db360f98587d143decb4afb381'
$legacy=@(
 [pscustomobject]@{Name='Kestrel_Shelf_Benchmark_Council.json';Id='Kestrel_Shelf_Benchmark_Council';Hash='e1f8849d98839b392aec59b16ecf5990a810e519583752d4bbac53a04488c221'},
 [pscustomobject]@{Name='Kestrel_Shelf_Benchmark_Council_Gemma.json';Id='Kestrel_Shelf_Benchmark_Council_Gemma';Hash='cf83f12547d28f01d689bc2ab99fcb825d1b172b0c6d991a310d978e04741c81'}
)

# Known-baseline checks: no unexpected local edit is overwritten.
foreach($relative in $required){
 $destination=Join-Path $workspaceRoot $relative
 $newHash=([string](@($items|Where-Object{([string]$_.Path).Replace('/','\') -ieq $relative})[0].Sha256)).ToLowerInvariant()
 if(-not(Test-Path -LiteralPath $destination -PathType Leaf)){continue}
 $installedHash=(Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash.ToLowerInvariant()
 if($installedHash -eq $newHash){continue}
 if($relative -ieq $reliabilityRelative -and $installedHash -eq $reliabilityOldHash){continue}
 if($relative -ieq $specialistRelative -and $installedHash -eq $specialistOldHash){continue}
 throw ('Refusing to overwrite unexpected local file: '+$relative+' (SHA-256 '+$installedHash+').')
}
foreach($legacyItem in $legacy){
 $active=Join-Path $workspaceRoot ('Config\Pipelines\'+$legacyItem.Name)
 $archive=Join-Path $workspaceRoot ('Config\Pipelines\Archive\Superseded_Kestrel_Baselines\'+$legacyItem.Name)
 if(Test-Path -LiteralPath $active -PathType Leaf){
  $hash=(Get-FileHash -LiteralPath $active -Algorithm SHA256).Hash.ToLowerInvariant()
  if($hash -ne $legacyItem.Hash){throw ('Refusing to archive a locally modified original benchmark pipeline: '+$legacyItem.Name)}
  $identity=Get-Content -LiteralPath $active -Raw -Encoding UTF8|ConvertFrom-Json
  if([string]$identity.Id -ne $legacyItem.Id){throw ('Original benchmark pipeline identity mismatch: '+$legacyItem.Name)}
 }
 if(Test-Path -LiteralPath $archive -PathType Leaf){
  $hash=(Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash.ToLowerInvariant()
  if($hash -ne $legacyItem.Hash){throw ('Refusing to overwrite an unexpected archived pipeline: '+$legacyItem.Name)}
 }
}

# Validate installed control and the corrected candidate before staging.
$controlPath=Join-Path $workspaceRoot 'Config\Pipelines\Kestrel_Shelf_Benchmark_Council_Gemma_Validated.json'
$control=Get-Content -LiteralPath $controlPath -Raw -Encoding UTF8|ConvertFrom-Json
if([int]$control.SchemaVersion -ne 1 -or [string]$control.Id -ne 'Kestrel_Shelf_Benchmark_Council_Gemma_Validated'){throw 'Current Gemma control identity/schema check failed.'}
$specialistSource=Join-Path $payloadRoot $specialistRelative
$specialist=Get-Content -LiteralPath $specialistSource -Raw -Encoding UTF8|ConvertFrom-Json
if([int]$specialist.SchemaVersion -ne 1 -or [string]$specialist.Id -ne 'Kestrel_Shelf_Benchmark_Gemma_Specialist_Decomposition_v0131' -or @($specialist.Stages).Count -ne 6){throw 'Corrected specialist pipeline schema/identity/stage count check failed.'}
if(-not $specialist.Stages[3].OutputValidation.Enabled -or -not $specialist.Stages[4].PassGate.Enabled -or -not $specialist.Stages[5].OutputValidation.Enabled){throw 'Specialist pipeline output gates are missing.'}
$runner=Get-Content -LiteralPath (Join-Path $workspaceRoot 'Launcher\Modules\PipelineRunner\run.ps1') -Raw -Encoding UTF8
if($runner -notmatch '\[int\]\$definition\.SchemaVersion -ne 1'){throw 'Installed Pipeline Runner no longer matches the SchemaVersion 1 compatibility contract.'}

# Execute only the small deterministic task-graph validator on the actual local PowerShell runtime.
$validatorSource=Join-Path $payloadRoot 'Launcher\Engine\TaskGraphValidator.ps1'
$graphSource=Join-Path $payloadRoot 'Config\TaskGraphs\Examples\Prompt_Decomposition_Research_Writing_v1.json'
. $validatorSource
$graph=Get-Content -LiteralPath $graphSource -Raw -Encoding UTF8|ConvertFrom-Json
$graphResult=Test-LocalAITaskGraphDefinition -Definition $graph
if(-not $graphResult.Passed){throw ('Task-graph example failed PowerShell validation: '+($graphResult.Errors -join '; '))}
if([int]$graphResult.TaskCount -ne 5 -or [int]$graphResult.ObligationCount -ne 5){throw 'Task-graph example has unexpected task/obligation counts.'}
Write-Host 'Preflight passed: hashes, current runner schema, archived pipeline identities, active Gemma control, corrected six-stage candidate, dependencies and task-graph validator.' -ForegroundColor Green
if($PreflightOnly){Write-Host 'Preflight-only mode: no files were changed.' -ForegroundColor Yellow;exit 0}

$stamp=Get-Date -Format 'yyyyMMdd_HHmmss_fff'
$stagingRoot=Join-Path $workspaceRoot ('Temp\InstallerStaging\TaskGraphFoundation_v0.14.0_'+$stamp)
$backupRoot=Join-Path $workspaceRoot ('Backups\TaskGraphFoundation_v0.14.0\'+$stamp)
New-Item -ItemType Directory -Path $stagingRoot -Force|Out-Null
$existing=@{};$touched=@();$removedLegacy=@()
try{
 foreach($item in $items){
  $relative=([string]$item.Path).Replace('/','\')
  $source=Join-Path $payloadRoot $relative
  $staged=Join-Path $stagingRoot $relative
  $dir=Split-Path -Parent $staged
  if(-not(Test-Path -LiteralPath $dir -PathType Container)){New-Item -ItemType Directory -Path $dir -Force|Out-Null}
  Copy-Item -LiteralPath $source -Destination $staged -Force
  if((Get-FileHash -LiteralPath $staged -Algorithm SHA256).Hash.ToLowerInvariant() -ne ([string]$item.Sha256).ToLowerInvariant()){throw ('Staged hash mismatch: '+$relative)}
 }
 foreach($relative in $required){
  $destination=Join-Path $workspaceRoot $relative
  $existing[$relative]=Test-Path -LiteralPath $destination -PathType Leaf
  if($existing[$relative]){
   $backup=Join-Path $backupRoot $relative
   $dir=Split-Path -Parent $backup
   if(-not(Test-Path -LiteralPath $dir -PathType Container)){New-Item -ItemType Directory -Path $dir -Force|Out-Null}
   Copy-Item -LiteralPath $destination -Destination $backup -Force
   if((Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash -ne (Get-FileHash -LiteralPath $backup -Algorithm SHA256).Hash){throw ('Backup hash mismatch: '+$relative)}
  }
 }
 foreach($relative in $required){
  $staged=Join-Path $stagingRoot $relative
  $destination=Join-Path $workspaceRoot $relative
  $dir=Split-Path -Parent $destination
  if(-not(Test-Path -LiteralPath $dir -PathType Container)){New-Item -ItemType Directory -Path $dir -Force|Out-Null}
  $temp=Join-Path $dir ([System.IO.Path]::GetRandomFileName()+'.localai_install.tmp')
  try{
   Copy-Item -LiteralPath $staged -Destination $temp -Force
   $expected=(Get-FileHash -LiteralPath $staged -Algorithm SHA256).Hash
   if((Get-FileHash -LiteralPath $temp -Algorithm SHA256).Hash -ne $expected){throw ('Install staging hash mismatch: '+$relative)}
   Move-Item -LiteralPath $temp -Destination $destination -Force
   $touched+=,$relative
   if((Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash -ne $expected){throw ('Installed hash mismatch: '+$relative)}
  } finally {if(Test-Path -LiteralPath $temp -PathType Leaf){Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue}}
  Write-Host ('Installed and verified: '+$relative) -ForegroundColor Green
 }
 foreach($legacyItem in $legacy){
  $active=Join-Path $workspaceRoot ('Config\Pipelines\'+$legacyItem.Name)
  if(Test-Path -LiteralPath $active -PathType Leaf){
   $expected=$legacyItem.Hash
   if((Get-FileHash -LiteralPath $active -Algorithm SHA256).Hash.ToLowerInvariant() -ne $expected){throw ('Original pipeline changed during installation: '+$legacyItem.Name)}
   $archive=Join-Path $workspaceRoot ('Config\Pipelines\Archive\Superseded_Kestrel_Baselines\'+$legacyItem.Name)
   if((Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash.ToLowerInvariant() -ne $expected){throw ('Archive verification failed: '+$legacyItem.Name)}
   Remove-Item -LiteralPath $active -Force
   $removedLegacy+=,$legacyItem
  }
 }
 Write-Host 'Removed only the two hash-verified superseded Kestrel definitions from the top-level menu. Their archive copies and all historical benchmark evidence remain.' -ForegroundColor Green
 Write-Host 'LocalAI Task-Graph Foundation and Pipeline Diagnostics v0.14.0 installed.' -ForegroundColor Green
 Write-Host ('Backups retained at: '+$backupRoot)
 Write-Host 'Restart LocalAI and run Pipeline Runner option 10.' -ForegroundColor Cyan
} catch {
 $failure=$_.Exception.Message;$rollbackErrors=@()
 foreach($legacyItem in $removedLegacy){
  try{
   $archive=Join-Path $workspaceRoot ('Config\Pipelines\Archive\Superseded_Kestrel_Baselines\'+$legacyItem.Name)
   $active=Join-Path $workspaceRoot ('Config\Pipelines\'+$legacyItem.Name)
   Copy-Item -LiteralPath $archive -Destination $active -Force
   if((Get-FileHash -LiteralPath $active -Algorithm SHA256).Hash.ToLowerInvariant() -ne $legacyItem.Hash){throw 'Legacy active-menu restore hash mismatch.'}
  } catch {$rollbackErrors+=('Legacy '+$legacyItem.Name+': '+$_.Exception.Message)}
 }
 for($i=$touched.Count-1;$i -ge 0;$i--){
  $relative=$touched[$i];$destination=Join-Path $workspaceRoot $relative
  try{
   if($existing[$relative]){
    $backup=Join-Path $backupRoot $relative
    $dir=Split-Path -Parent $destination
    $temp=Join-Path $dir ([System.IO.Path]::GetRandomFileName()+'.localai_restore.tmp')
    try{
     Copy-Item -LiteralPath $backup -Destination $temp -Force
     if((Get-FileHash -LiteralPath $backup -Algorithm SHA256).Hash -ne (Get-FileHash -LiteralPath $temp -Algorithm SHA256).Hash){throw 'Rollback staging hash mismatch.'}
     Move-Item -LiteralPath $temp -Destination $destination -Force
     if((Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash -ne (Get-FileHash -LiteralPath $backup -Algorithm SHA256).Hash){throw 'Rollback destination hash mismatch.'}
    } finally {if(Test-Path -LiteralPath $temp -PathType Leaf){Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue}}
   } elseif(Test-Path -LiteralPath $destination -PathType Leaf){Remove-Item -LiteralPath $destination -Force}
  } catch {$rollbackErrors+=($relative+': '+$_.Exception.Message)}
 }
 if($rollbackErrors.Count -gt 0){throw ('Installation failed: '+$failure+'. Rollback incomplete: '+($rollbackErrors -join '; ')+'. Backups: '+$backupRoot)}
 throw ('Installation failed; changed files restored and removed menu entries re-added: '+$failure+'. Backups retained: '+$backupRoot)
} finally {if(Test-Path -LiteralPath $stagingRoot -PathType Container){Remove-Item -LiteralPath $stagingRoot -Recurse -Force -ErrorAction SilentlyContinue}}
