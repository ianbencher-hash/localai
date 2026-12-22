#requires -Version 5.1
[CmdletBinding()]
param([switch]$PreflightOnly)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$workspaceRoot=[System.IO.Path]::GetFullPath($PSScriptRoot)
$payloadRoot=Join-Path $workspaceRoot 'UpdatePayload'
$manifestPath=Join-Path $payloadRoot 'UpdateManifest.json'
$required=@(
 'Launcher\Engine\PipelineEngine.ps1',
 'Launcher\Engine\PipelineOutputValidator.ps1',
 'Launcher\Engine\Diagnostics\Test-PipelineOutputContracts.ps1',
 'Launcher\Modules\PipelineRunner\run.ps1',
 'Config\Pipelines\Kestrel_Shelf_Benchmark_Council_Gemma_Validated.json',
 'Documentation\PIPELINE_OUTPUT_CONTRACTS_v0.13.0.txt'
)
$dependencyPaths=@(
 'Launcher\Engine\Diagnostics\Test-PipelineReliability.ps1',
 'Launcher\Engine\Diagnostics\Test-PipelineResearchFoundation.ps1',
 'Launcher\Engine\Diagnostics\Test-CalculationClaimExtraction.ps1',
 'Launcher\Engine\CalculationVerifier.py',
 'Launcher\Modules\RuntimeManager\run.ps1',
 'Config\GenerationProfiles\KoboldCpp\Gemma-4-26B-A4B.json',
 'Config\Calculations\Examples\KestrelShelf_Benchmark_CalculationPlan_v1.json',
 'Documentation\Benchmarks\Kestrel_Shelf_Authoritative_Facts_v0.10.2.4.txt'
)
foreach($relative in $dependencyPaths){$path=Join-Path $workspaceRoot $relative;if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw ('Required installed dependency is missing: '+$path)}}
if(-not(Test-Path -LiteralPath $manifestPath -PathType Leaf)){throw 'UpdatePayload\UpdateManifest.json is missing.'}
$manifest=Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8|ConvertFrom-Json
if([int]$manifest.SchemaVersion -ne 1 -or [string]$manifest.Version -ne '0.13.0'){throw 'Unsupported package manifest or version.'}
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
 if($relative -like '*.ps1'){
  $bytes=[System.IO.File]::ReadAllBytes($source)
  foreach($byteValue in $bytes){if($byteValue -gt 127){throw ('PowerShell payload must be ASCII-only for Windows PowerShell 5.1 no-BOM safety: '+$relative)}}
 }
}
foreach($relative in $required){if(-not $manifestPaths.ContainsKey($relative.ToLowerInvariant())){throw ('Manifest omits required path: '+$relative)}}
# Only the known v0.11 engine and v0.12.1 runner can be replaced; new files must be absent or identical.
$expectedBaseline=@{
 'Launcher\Engine\PipelineEngine.ps1'=@('8b4e33f12b4eac02d60096fe51cdac71bd8537c27a5f7aed093e0935f36374d0')
 'Launcher\Modules\PipelineRunner\run.ps1'=@('c54fb0e8eaeef1c9aaaf08e1410f8ac1add99012c09a8afa6190695f806eaf56','467bea7c731727a33c7a8f138a1974fc0ecf495d7f1b2d041eba8db6c4313147')
}
foreach($relative in $required){
 $destination=Join-Path $workspaceRoot $relative
 $newHash=([string](@($items|Where-Object{([string]$_.Path).Replace('/','\') -ieq $relative})[0].Sha256)).ToLowerInvariant()
 if(Test-Path -LiteralPath $destination -PathType Leaf){
  $installedHash=(Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash.ToLowerInvariant()
  if($installedHash -eq $newHash){continue}
  if($expectedBaseline.ContainsKey($relative) -and @($expectedBaseline[$relative]) -contains $installedHash){continue}
  throw ('Refusing to overwrite unexpected local file: '+$relative+' (SHA-256 '+$installedHash+'). It is neither the approved baseline nor this package version.')
 }
 elseif($expectedBaseline.ContainsKey($relative)){throw ('Required baseline file is missing: '+$relative)}
}
# Structural JSON checks before staging.
$pipelineSource=Join-Path $payloadRoot 'Config\Pipelines\Kestrel_Shelf_Benchmark_Council_Gemma_Validated.json'
$pipeline=Get-Content -LiteralPath $pipelineSource -Raw -Encoding UTF8|ConvertFrom-Json
if([string]$pipeline.Id -ne 'Kestrel_Shelf_Benchmark_Council_Gemma_Validated' -or @($pipeline.Stages).Count -ne 5){throw 'Validated Kestrel pipeline identity/stage count check failed.'}
if(-not $pipeline.Stages[2].OutputValidation.Enabled -or -not $pipeline.Stages[3].PassGate.Enabled -or -not $pipeline.Stages[4].OutputValidation.Enabled){throw 'Validated Kestrel pipeline is missing one or more deterministic output gates.'}
Write-Host 'Preflight passed: exact allowlist, payload hashes, dependencies, expected base files and Kestrel output-gate structure.' -ForegroundColor Green
if($PreflightOnly){Write-Host 'Preflight-only mode: no files were changed.' -ForegroundColor Yellow;exit 0}
$stamp=Get-Date -Format 'yyyyMMdd_HHmmss_fff'
$stagingRoot=Join-Path $workspaceRoot ('Temp\InstallerStaging\PipelineOutputContracts_v0.13.0_'+$stamp)
$backupRoot=Join-Path $workspaceRoot ('Backups\PipelineOutputContracts_v0.13.0\'+$stamp)
New-Item -ItemType Directory -Path $stagingRoot -Force|Out-Null
$existing=@{};$touched=New-Object System.Collections.Generic.List[string]
try{
 foreach($item in $items){$relative=([string]$item.Path).Replace('/','\');$source=Join-Path $payloadRoot $relative;$staged=Join-Path $stagingRoot $relative;$dir=Split-Path -Parent $staged;if(-not(Test-Path -LiteralPath $dir -PathType Container)){New-Item -ItemType Directory -Path $dir -Force|Out-Null};Copy-Item -LiteralPath $source -Destination $staged -Force;if((Get-FileHash -LiteralPath $staged -Algorithm SHA256).Hash.ToLowerInvariant() -ne ([string]$item.Sha256).ToLowerInvariant()){throw ('Staged hash mismatch: '+$relative)}}
 foreach($relative in $required){$dest=Join-Path $workspaceRoot $relative;$existing[$relative]=Test-Path -LiteralPath $dest -PathType Leaf;if($existing[$relative]){$backup=Join-Path $backupRoot $relative;$dir=Split-Path -Parent $backup;if(-not(Test-Path -LiteralPath $dir -PathType Container)){New-Item -ItemType Directory -Path $dir -Force|Out-Null};Copy-Item -LiteralPath $dest -Destination $backup -Force;if((Get-FileHash -LiteralPath $dest -Algorithm SHA256).Hash -ne (Get-FileHash -LiteralPath $backup -Algorithm SHA256).Hash){throw ('Backup hash mismatch: '+$relative)}}}
 foreach($relative in $required){$staged=Join-Path $stagingRoot $relative;$dest=Join-Path $workspaceRoot $relative;$dir=Split-Path -Parent $dest;if(-not(Test-Path -LiteralPath $dir -PathType Container)){New-Item -ItemType Directory -Path $dir -Force|Out-Null};$tmp=Join-Path $dir ([System.IO.Path]::GetRandomFileName()+'.localai_install.tmp');$touched.Add($relative);try{Copy-Item -LiteralPath $staged -Destination $tmp -Force;$expected=(Get-FileHash -LiteralPath $staged -Algorithm SHA256).Hash;if((Get-FileHash -LiteralPath $tmp -Algorithm SHA256).Hash -ne $expected){throw ('Install staging hash mismatch: '+$relative)};Move-Item -LiteralPath $tmp -Destination $dest -Force;if((Get-FileHash -LiteralPath $dest -Algorithm SHA256).Hash -ne $expected){throw ('Installed hash mismatch: '+$relative)}}finally{if(Test-Path -LiteralPath $tmp -PathType Leaf){Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue}};Write-Host ('Installed and verified: '+$relative) -ForegroundColor Green}
 Write-Host 'LocalAI Pipeline Output Contracts v0.13.0 installed.' -ForegroundColor Green
 Write-Host ('Backups retained at: '+$backupRoot)
 Write-Host 'Restart LocalAI and run Pipeline Runner option 10.' -ForegroundColor Cyan
}catch{
 $failure=$_.Exception.Message;$rollbackErrors=New-Object System.Collections.Generic.List[string]
 for($i=$touched.Count-1;$i -ge 0;$i--){$relative=$touched[$i];$dest=Join-Path $workspaceRoot $relative;try{if($existing[$relative]){$backup=Join-Path $backupRoot $relative;$dir=Split-Path -Parent $dest;$tmp=Join-Path $dir ([System.IO.Path]::GetRandomFileName()+'.localai_restore.tmp');try{Copy-Item -LiteralPath $backup -Destination $tmp -Force;if((Get-FileHash -LiteralPath $backup -Algorithm SHA256).Hash -ne (Get-FileHash -LiteralPath $tmp -Algorithm SHA256).Hash){throw 'Rollback staging hash mismatch.'};Move-Item -LiteralPath $tmp -Destination $dest -Force;if((Get-FileHash -LiteralPath $dest -Algorithm SHA256).Hash -ne (Get-FileHash -LiteralPath $backup -Algorithm SHA256).Hash){throw 'Rollback destination hash mismatch.'}}finally{if(Test-Path -LiteralPath $tmp -PathType Leaf){Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue}}}elseif(Test-Path -LiteralPath $dest -PathType Leaf){Remove-Item -LiteralPath $dest -Force}}catch{$rollbackErrors.Add(($relative+': '+$_.Exception.Message))}}
 if($rollbackErrors.Count -gt 0){throw ('Installation failed: '+$failure+'. Rollback incomplete: '+($rollbackErrors -join '; ')+'. Backups: '+$backupRoot)}
 throw ('Installation failed; touched destinations were restored or removed: '+$failure+'. Backups retained: '+$backupRoot)
}finally{if(Test-Path -LiteralPath $stagingRoot -PathType Container){Remove-Item -LiteralPath $stagingRoot -Recurse -Force -ErrorAction SilentlyContinue}}
