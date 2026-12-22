#requires -Version 5.1
[CmdletBinding()]
param([switch]$PreflightOnly)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$workspaceRoot=[System.IO.Path]::GetFullPath($PSScriptRoot)
$payloadRoot=Join-Path $workspaceRoot 'UpdatePayload'
$manifestPath=Join-Path $payloadRoot 'UpdateManifest.json'
$required=@(
 'Launcher\Engine\PipelineOutputValidator.ps1',
 'Launcher\Engine\Diagnostics\Test-PipelineOutputContracts.ps1',
 'Config\Pipelines\Kestrel_Shelf_Benchmark_Gemma_Specialist_Decomposition_v0131.json',
 'Documentation\PROMPT_DECOMPOSITION_AND_SPECIALIST_TASK_GRAPH_v0.1.txt'
)
$dependencyPaths=@(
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
if([int]$manifest.SchemaVersion -ne 1 -or [string]$manifest.Version -ne '0.13.1'){throw 'Unsupported package manifest or version.'}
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
 'Launcher\Engine\PipelineOutputValidator.ps1'=@('7e2455eaa58d89068da2939d51153c6c61d52a1fd23168a0103c67cdb347067a')
 'Launcher\Engine\Diagnostics\Test-PipelineOutputContracts.ps1'=@('2682d81ecaed7457daf481fbc68e2ba1ddc1209143912029ed4aa657869214b0')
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
 } elseif($expectedBaseline.ContainsKey($relative)){throw ('Required v0.13.0 baseline file is missing: '+$relative)}
}
$pipelineSource=Join-Path $payloadRoot 'Config\Pipelines\Kestrel_Shelf_Benchmark_Gemma_Specialist_Decomposition_v0131.json'
$p=Get-Content -LiteralPath $pipelineSource -Raw -Encoding UTF8|ConvertFrom-Json
if([string]$p.Id -ne 'Kestrel_Shelf_Benchmark_Gemma_Specialist_Decomposition_v0131' -or @($p.Stages).Count -ne 6){throw 'Specialist pipeline identity/stage count check failed.'}
if(-not $p.Stages[3].OutputValidation.Enabled -or -not $p.Stages[4].PassGate.Enabled -or -not $p.Stages[5].OutputValidation.Enabled){throw 'Specialist pipeline output gates are missing.'}
Write-Host 'Preflight passed: exact payload hashes, v0.13.0 baseline, dependencies and six-stage specialist pipeline.' -ForegroundColor Green
if($PreflightOnly){Write-Host 'Preflight-only mode: no files were changed.' -ForegroundColor Yellow;exit 0}
$stamp=Get-Date -Format 'yyyyMMdd_HHmmss_fff'
$stagingRoot=Join-Path $workspaceRoot ('Temp\InstallerStaging\PipelineOutputContracts_v0.13.1_'+$stamp)
$backupRoot=Join-Path $workspaceRoot ('Backups\PipelineOutputContracts_v0.13.1\'+$stamp)
New-Item -ItemType Directory -Path $stagingRoot -Force|Out-Null
$existing=@{};$touched=New-Object System.Collections.Generic.List[string]
try{
 foreach($item in $items){$relative=([string]$item.Path).Replace('/','\');$source=Join-Path $payloadRoot $relative;$staged=Join-Path $stagingRoot $relative;$dir=Split-Path -Parent $staged;if(-not(Test-Path -LiteralPath $dir -PathType Container)){New-Item -ItemType Directory -Path $dir -Force|Out-Null};Copy-Item -LiteralPath $source -Destination $staged -Force;if((Get-FileHash -LiteralPath $staged -Algorithm SHA256).Hash.ToLowerInvariant() -ne ([string]$item.Sha256).ToLowerInvariant()){throw ('Staged hash mismatch: '+$relative)}}
 foreach($relative in $required){$dest=Join-Path $workspaceRoot $relative;$existing[$relative]=Test-Path -LiteralPath $dest -PathType Leaf;if($existing[$relative]){$backup=Join-Path $backupRoot $relative;$dir=Split-Path -Parent $backup;if(-not(Test-Path -LiteralPath $dir -PathType Container)){New-Item -ItemType Directory -Path $dir -Force|Out-Null};Copy-Item -LiteralPath $dest -Destination $backup -Force;if((Get-FileHash -LiteralPath $dest -Algorithm SHA256).Hash -ne (Get-FileHash -LiteralPath $backup -Algorithm SHA256).Hash){throw ('Backup hash mismatch: '+$relative)}}}
 foreach($relative in $required){$staged=Join-Path $stagingRoot $relative;$dest=Join-Path $workspaceRoot $relative;$dir=Split-Path -Parent $dest;if(-not(Test-Path -LiteralPath $dir -PathType Container)){New-Item -ItemType Directory -Path $dir -Force|Out-Null};$tmp=Join-Path $dir ([System.IO.Path]::GetRandomFileName()+'.localai_install.tmp');$touched.Add($relative);try{Copy-Item -LiteralPath $staged -Destination $tmp -Force;$expected=(Get-FileHash -LiteralPath $staged -Algorithm SHA256).Hash;if((Get-FileHash -LiteralPath $tmp -Algorithm SHA256).Hash -ne $expected){throw ('Install staging hash mismatch: '+$relative)};Move-Item -LiteralPath $tmp -Destination $dest -Force;if((Get-FileHash -LiteralPath $dest -Algorithm SHA256).Hash -ne $expected){throw ('Installed hash mismatch: '+$relative)}}finally{if(Test-Path -LiteralPath $tmp -PathType Leaf){Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue}};Write-Host ('Installed and verified: '+$relative) -ForegroundColor Green}
 Write-Host 'LocalAI Pipeline Output Contracts v0.13.1 installed.' -ForegroundColor Green
 Write-Host ('Backups retained at: '+$backupRoot)
 Write-Host 'Restart LocalAI and run Pipeline Runner option 10.' -ForegroundColor Cyan
}catch{
 $failure=$_.Exception.Message;$rollbackErrors=New-Object System.Collections.Generic.List[string]
 for($i=$touched.Count-1;$i -ge 0;$i--){$relative=$touched[$i];$dest=Join-Path $workspaceRoot $relative;try{if($existing[$relative]){$backup=Join-Path $backupRoot $relative;$dir=Split-Path -Parent $dest;$tmp=Join-Path $dir ([System.IO.Path]::GetRandomFileName()+'.localai_restore.tmp');try{Copy-Item -LiteralPath $backup -Destination $tmp -Force;if((Get-FileHash -LiteralPath $backup -Algorithm SHA256).Hash -ne (Get-FileHash -LiteralPath $tmp -Algorithm SHA256).Hash){throw 'Rollback staging hash mismatch.'};Move-Item -LiteralPath $tmp -Destination $dest -Force;if((Get-FileHash -LiteralPath $dest -Algorithm SHA256).Hash -ne (Get-FileHash -LiteralPath $backup -Algorithm SHA256).Hash){throw 'Rollback destination hash mismatch.'}}finally{if(Test-Path -LiteralPath $tmp -PathType Leaf){Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue}}}elseif(Test-Path -LiteralPath $dest -PathType Leaf){Remove-Item -LiteralPath $dest -Force}}catch{$rollbackErrors.Add(($relative+': '+$_.Exception.Message))}}
 if($rollbackErrors.Count -gt 0){throw ('Installation failed: '+$failure+'. Rollback incomplete: '+($rollbackErrors -join '; ')+'. Backups: '+$backupRoot)}
 throw ('Installation failed; touched destinations were restored or removed: '+$failure+'. Backups retained: '+$backupRoot)
}finally{if(Test-Path -LiteralPath $stagingRoot -PathType Container){Remove-Item -LiteralPath $stagingRoot -Recurse -Force -ErrorAction SilentlyContinue}}
