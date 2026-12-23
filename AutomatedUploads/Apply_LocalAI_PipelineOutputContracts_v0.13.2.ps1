#requires -Version 5.1
[CmdletBinding()]
param([switch]$PreflightOnly)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$workspaceRoot=[System.IO.Path]::GetFullPath($PSScriptRoot)
$payloadRoot=Join-Path $workspaceRoot 'UpdatePayload'
$manifestPath=Join-Path $payloadRoot 'UpdateManifest.json'
$required=@(
 'Launcher\Engine\Diagnostics\Test-PipelineOutputContracts.ps1',
 'Config\Pipelines\Kestrel_Shelf_Benchmark_Gemma_Specialist_Decomposition_v0131.json',
 'Config\Pipelines\Archive\Superseded_Kestrel_Baselines\Kestrel_Shelf_Benchmark_Council.json',
 'Config\Pipelines\Archive\Superseded_Kestrel_Baselines\Kestrel_Shelf_Benchmark_Council_Gemma.json',
 'Documentation\BENCHMARK_PIPELINE_DISPOSITION_v0.13.2.txt'
)
$dependencyPaths=@(
 'Launcher\Engine\PipelineOutputValidator.ps1',
 'Launcher\Engine\PipelineEngine.ps1',
 'Launcher\Modules\PipelineRunner\run.ps1',
 'Config\Pipelines\Kestrel_Shelf_Benchmark_Council_Gemma_Validated.json',
 'Config\Calculations\Examples\KestrelShelf_Benchmark_CalculationPlan_v1.json',
 'Documentation\Benchmarks\Kestrel_Shelf_Authoritative_Facts_v0.10.2.4.txt',
 'Config\GenerationProfiles\KoboldCpp\Gemma-4-26B-A4B.json'
)
foreach($relative in $dependencyPaths){$path=Join-Path $workspaceRoot $relative;if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw ('Required installed dependency is missing: '+$path)}}
if(-not(Test-Path -LiteralPath $manifestPath -PathType Leaf)){throw 'UpdatePayload\UpdateManifest.json is missing.'}
$manifest=Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8|ConvertFrom-Json
if([int]$manifest.SchemaVersion -ne 1 -or [string]$manifest.Version -ne '0.13.2'){throw 'Unsupported package manifest or version.'}
if(@($required|Select-Object -Unique).Count -ne $required.Count){throw 'Installer allowlist contains duplicate paths.'}
$items=@($manifest.Files)
if($items.Count -ne $required.Count){throw ('Manifest count mismatch: expected {0}; found {1}.' -f $required.Count,$items.Count)}
$allow=@{};foreach($relative in $required){$allow[$relative.ToLowerInvariant()]=$true}
$manifestPaths=@{}
foreach($item in $items){
 $relative=([string]$item.Path).Replace('/','\')
 if(-not $allow.ContainsKey($relative.ToLowerInvariant())){throw ('Unapproved manifest path: '+$relative)}
 $manifestPaths[$relative.ToLowerInvariant()]=$true
 $source=[System.IO.Path]::GetFullPath((Join-Path $payloadRoot $relative))
 $prefix=[System.IO.Path]::GetFullPath($payloadRoot).TrimEnd('\','/')+[System.IO.Path]::DirectorySeparatorChar
 if(-not $source.StartsWith($prefix,[System.StringComparison]::OrdinalIgnoreCase)){throw ('Payload path escapes UpdatePayload: '+$relative)}
 if(-not(Test-Path -LiteralPath $source -PathType Leaf)){throw ('Payload file missing: '+$relative)}
 $file=Get-Item -LiteralPath $source
 if([long]$file.Length -ne [long]$item.Length){throw ('Payload length mismatch: '+$relative)}
 $hash=(Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash.ToLowerInvariant()
 if($hash -ne ([string]$item.Sha256).ToLowerInvariant()){throw ('Payload SHA-256 mismatch: '+$relative)}
 if($relative -like '*.ps1'){$bytes=[System.IO.File]::ReadAllBytes($source);foreach($b in $bytes){if($b -gt 127){throw ('PowerShell payload must be ASCII-only: '+$relative)}}}
}
foreach($relative in $required){if(-not $manifestPaths.ContainsKey($relative.ToLowerInvariant())){throw ('Manifest omits required path: '+$relative)}}
$expectedBaseline=@{
 'Launcher\Engine\Diagnostics\Test-PipelineOutputContracts.ps1'=@('6f0ab01cd856e55ae73f2b7cf8675d8fb4c776318799eee8245e9ffe639f319c','2682d81ecaed7457daf481fbc68e2ba1ddc1209143912029ed4aa657869214b0')
 'Config\Pipelines\Kestrel_Shelf_Benchmark_Gemma_Specialist_Decomposition_v0131.json'=@('23bc0e5f1cb080e3702870c3b3665ede4ad55ba351e38d926774604a205d992f')
}
foreach($relative in $required){
 $destination=Join-Path $workspaceRoot $relative
 $item=@($items|Where-Object{([string]$_.Path).Replace('/','\') -ieq $relative})[0]
 $newHash=([string]$item.Sha256).ToLowerInvariant()
 if(Test-Path -LiteralPath $destination -PathType Leaf){
  $installedHash=(Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash.ToLowerInvariant()
  if($installedHash -eq $newHash){continue}
  if($expectedBaseline.ContainsKey($relative) -and @($expectedBaseline[$relative]) -contains $installedHash){continue}
  throw ('Refusing to overwrite unexpected local file: '+$relative+' (SHA-256 '+$installedHash+').')
 }
 if($expectedBaseline.ContainsKey($relative)){throw ('Required v0.13.1 baseline file is missing: '+$relative)}
}
# Verify the two old active definitions before retiring them. Unexpected local edits are preserved and cause preflight to stop.
$legacy=@(
 [pscustomobject]@{Name='Kestrel_Shelf_Benchmark_Council.json';Id='Kestrel_Shelf_Benchmark_Council';Hash='e1f8849d98839b392aec59b16ecf5990a810e519583752d4bbac53a04488c221'},
 [pscustomobject]@{Name='Kestrel_Shelf_Benchmark_Council_Gemma.json';Id='Kestrel_Shelf_Benchmark_Council_Gemma';Hash='cf83f12547d28f01d689bc2ab99fcb825d1b172b0c6d991a310d978e04741c81'}
)
foreach($legacyItem in $legacy){
 $active=Join-Path $workspaceRoot ('Config\Pipelines\'+$legacyItem.Name)
 if(Test-Path -LiteralPath $active -PathType Leaf){
  $h=(Get-FileHash -LiteralPath $active -Algorithm SHA256).Hash.ToLowerInvariant()
  if($h -ne $legacyItem.Hash){throw ('Refusing to archive a locally modified legacy pipeline: '+$legacyItem.Name+' (SHA-256 '+$h+').')}
  $j=Get-Content -LiteralPath $active -Raw -Encoding UTF8|ConvertFrom-Json
  if([string]$j.Id -ne $legacyItem.Id){throw ('Legacy pipeline identity mismatch: '+$legacyItem.Name)}
 }
}
$specialistSource=Join-Path $payloadRoot 'Config\Pipelines\Kestrel_Shelf_Benchmark_Gemma_Specialist_Decomposition_v0131.json'
$p=Get-Content -LiteralPath $specialistSource -Raw -Encoding UTF8|ConvertFrom-Json
if([int]$p.SchemaVersion -ne 1){throw ('Specialist pipeline must use SchemaVersion 1; found '+$p.SchemaVersion)}
if([string]$p.Id -ne 'Kestrel_Shelf_Benchmark_Gemma_Specialist_Decomposition_v0131' -or @($p.Stages).Count -ne 6){throw 'Specialist pipeline identity/stage count check failed.'}
if(-not $p.Stages[3].OutputValidation.Enabled -or -not $p.Stages[4].PassGate.Enabled -or -not $p.Stages[5].OutputValidation.Enabled){throw 'Specialist pipeline output gates are missing.'}
Write-Host 'Preflight passed: runner schema compatibility, exact payload hashes, v0.13.1 baselines, dependencies and legacy pipeline disposition.' -ForegroundColor Green
if($PreflightOnly){Write-Host 'Preflight-only mode: no files were changed.' -ForegroundColor Yellow;exit 0}
$stamp=Get-Date -Format 'yyyyMMdd_HHmmss_fff'
$stagingRoot=Join-Path $workspaceRoot ('Temp\InstallerStaging\PipelineOutputContracts_v0.13.2_'+$stamp)
$backupRoot=Join-Path $workspaceRoot ('Backups\PipelineOutputContracts_v0.13.2\'+$stamp)
New-Item -ItemType Directory -Path $stagingRoot -Force|Out-Null
$existing=@{};$touched=@();$archivedActive=@()
try{
 foreach($item in $items){$relative=([string]$item.Path).Replace('/','\');$source=Join-Path $payloadRoot $relative;$staged=Join-Path $stagingRoot $relative;$dir=Split-Path -Parent $staged;if(-not(Test-Path -LiteralPath $dir -PathType Container)){New-Item -ItemType Directory -Path $dir -Force|Out-Null};Copy-Item -LiteralPath $source -Destination $staged -Force;if((Get-FileHash -LiteralPath $staged -Algorithm SHA256).Hash.ToLowerInvariant() -ne ([string]$item.Sha256).ToLowerInvariant()){throw ('Staged hash mismatch: '+$relative)}}
 foreach($relative in $required){$dest=Join-Path $workspaceRoot $relative;$existing[$relative]=Test-Path -LiteralPath $dest -PathType Leaf;if($existing[$relative]){$backup=Join-Path $backupRoot $relative;$dir=Split-Path -Parent $backup;if(-not(Test-Path -LiteralPath $dir -PathType Container)){New-Item -ItemType Directory -Path $dir -Force|Out-Null};Copy-Item -LiteralPath $dest -Destination $backup -Force;if((Get-FileHash -LiteralPath $dest -Algorithm SHA256).Hash -ne (Get-FileHash -LiteralPath $backup -Algorithm SHA256).Hash){throw ('Backup hash mismatch: '+$relative)}}}
 foreach($relative in $required){$staged=Join-Path $stagingRoot $relative;$dest=Join-Path $workspaceRoot $relative;$dir=Split-Path -Parent $dest;if(-not(Test-Path -LiteralPath $dir -PathType Container)){New-Item -ItemType Directory -Path $dir -Force|Out-Null};$tmp=Join-Path $dir ([System.IO.Path]::GetRandomFileName()+'.localai_install.tmp');try{Copy-Item -LiteralPath $staged -Destination $tmp -Force;$expected=(Get-FileHash -LiteralPath $staged -Algorithm SHA256).Hash;if((Get-FileHash -LiteralPath $tmp -Algorithm SHA256).Hash -ne $expected){throw ('Install staging hash mismatch: '+$relative)};Move-Item -LiteralPath $tmp -Destination $dest -Force;$touched+=,$relative;if((Get-FileHash -LiteralPath $dest -Algorithm SHA256).Hash -ne $expected){throw ('Installed hash mismatch: '+$relative)}}finally{if(Test-Path -LiteralPath $tmp -PathType Leaf){Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue}};Write-Host ('Installed and verified: '+$relative) -ForegroundColor Green}
 # Remove only the two exact, hash-verified superseded top-level menu definitions. Their byte-identical archive copies are already installed and verified.
 foreach($legacyItem in $legacy){
  $active=Join-Path $workspaceRoot ('Config\Pipelines\'+$legacyItem.Name)
  if(Test-Path -LiteralPath $active -PathType Leaf){
   $archive=Join-Path $workspaceRoot ('Config\Pipelines\Archive\Superseded_Kestrel_Baselines\'+$legacyItem.Name)
   $expected=$legacyItem.Hash
   if((Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash.ToLowerInvariant() -ne $expected){throw ('Archive verification failed: '+$legacyItem.Name)}
   Remove-Item -LiteralPath $active -Force
   $archivedActive+=,[pscustomobject]@{Active=$active;Archive=$archive;Hash=$expected}
   if(Test-Path -LiteralPath $active -PathType Leaf){throw ('Legacy pipeline remained in active menu: '+$legacyItem.Name)}
  }
 }
 Write-Host 'Archived the superseded original Kestrel definitions. Benchmark logs and historical run records were not touched.' -ForegroundColor Green
 Write-Host 'LocalAI Pipeline Output Contracts v0.13.2 installed.' -ForegroundColor Green
 Write-Host ('Backups retained at: '+$backupRoot)
 Write-Host 'Restart LocalAI and run Pipeline Runner option 10.' -ForegroundColor Cyan
}catch{
 $failure=$_.Exception.Message;$rollbackErrors=@()
 # Restore any active definition already removed if a later step failed.
 foreach($a in $archivedActive){try{if(-not(Test-Path -LiteralPath $a.Active -PathType Leaf)){Copy-Item -LiteralPath $a.Archive -Destination $a.Active -Force;if((Get-FileHash -LiteralPath $a.Active -Algorithm SHA256).Hash.ToLowerInvariant() -ne $a.Hash){throw 'Legacy restore hash mismatch.'}}}catch{$rollbackErrors+=('Legacy '+$a.Active+': '+$_.Exception.Message)}}
 for($i=$touched.Count-1;$i -ge 0;$i--){$relative=$touched[$i];$dest=Join-Path $workspaceRoot $relative;try{if($existing[$relative]){$backup=Join-Path $backupRoot $relative;$dir=Split-Path -Parent $dest;$tmp=Join-Path $dir ([System.IO.Path]::GetRandomFileName()+'.localai_restore.tmp');try{Copy-Item -LiteralPath $backup -Destination $tmp -Force;if((Get-FileHash -LiteralPath $backup -Algorithm SHA256).Hash -ne (Get-FileHash -LiteralPath $tmp -Algorithm SHA256).Hash){throw 'Rollback staging hash mismatch.'};Move-Item -LiteralPath $tmp -Destination $dest -Force;if((Get-FileHash -LiteralPath $dest -Algorithm SHA256).Hash -ne (Get-FileHash -LiteralPath $backup -Algorithm SHA256).Hash){throw 'Rollback destination hash mismatch.'}}finally{if(Test-Path -LiteralPath $tmp -PathType Leaf){Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue}}}elseif(Test-Path -LiteralPath $dest -PathType Leaf){Remove-Item -LiteralPath $dest -Force}}catch{$rollbackErrors+=($relative+': '+$_.Exception.Message)}}
 if($rollbackErrors.Count -gt 0){throw ('Installation failed: '+$failure+'. Rollback incomplete: '+($rollbackErrors -join '; ')+'. Backups: '+$backupRoot)}
 throw ('Installation failed; touched destinations restored; archived source definitions restored if necessary: '+$failure+'. Backups retained: '+$backupRoot)
}finally{if(Test-Path -LiteralPath $stagingRoot -PathType Container){Remove-Item -LiteralPath $stagingRoot -Recurse -Force -ErrorAction SilentlyContinue}}
