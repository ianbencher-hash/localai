[CmdletBinding()]
param([switch]$PreflightOnly)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$root=[System.IO.Path]::GetFullPath($PSScriptRoot)
$packageId='LocalAI_TaskScaleDriftQualification_v0.1.2'
$payload=Join-Path $root 'UpdatePayload\Packages\LocalAI_TaskScaleDriftQualification_v0.1.2'
$manifestPath=Join-Path $payload 'UpdateManifest.json'
function Get-Hash([string]$p){if(-not(Test-Path -LiteralPath $p -PathType Leaf)){return ''};(Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash.ToLowerInvariant()}
function Read-Json([string]$p){try{Get-Content -LiteralPath $p -Raw -Encoding UTF8|ConvertFrom-Json -ErrorAction Stop}catch{throw ('Invalid JSON: '+$p+' | '+$_.Exception.Message)}}
function Safe-Relative([string]$p){$v=$p.Replace('\','/');if([string]::IsNullOrWhiteSpace($v) -or $v.StartsWith('/') -or [System.IO.Path]::IsPathRooted($v) -or $v -match '(^|/)\.\.(/|$)' -or $v.Contains(':')){throw ('Unsafe manifest path: '+$p)};$v}
if(-not(Test-Path -LiteralPath (Join-Path $root 'Config\Launcher.json') -PathType Leaf)){throw 'This does not look like the LocalAI workspace root. Extract the package contents into the LocalAI workspace root (for example C:\LocalAI), then run the installer there.'}
if(-not (Test-Path -LiteralPath $payload -PathType Container) -or -not (Test-Path -LiteralPath $manifestPath -PathType Leaf)){throw 'The versioned Task Scale/Drift package payload or manifest is missing.'}
$manifest=Read-Json $manifestPath
if([int]$manifest.SchemaVersion -ne 1 -or [string]$manifest.PackageId -ne $packageId){throw 'Package identity/schema mismatch.'}
$required=@('Launcher/Engine/Benchmarks/TaskScaleDriftUtilities.ps1','Launcher/Modules/TaskScaleDrift/module.json','Launcher/Modules/TaskScaleDrift/run.ps1','Config/Benchmarks/TaskScaleDrift/Scenes/TaskScaleLadder.json','Config/Benchmarks/TaskScaleDrift/Scenes/SequentialRpgDrift.json','Config/Benchmarks/TaskScaleDrift/Scenes/RefusalCalibration.json','Config/Benchmarks/TaskScaleDrift/ExecutionPolicy.json','Documentation/TASK_SCALE_DRIFT_QUALIFICATION_v0.1.2.txt')
$hashes=@{}
foreach($entry in @($manifest.Files)){$rel=Safe-Relative ([string]$entry.Path);$key=$rel.ToLowerInvariant();if($hashes.ContainsKey($key)){throw ('Duplicate manifest path: '+$rel)};$src=Join-Path $payload $rel.Replace('/','\');if(-not(Test-Path -LiteralPath $src -PathType Leaf)){throw ('Payload file missing: '+$rel)};$item=Get-Item -LiteralPath $src;if([long]$item.Length -ne [long]$entry.Length){throw ('Payload length mismatch: '+$rel)};$hash=Get-Hash $src;if($hash -ne ([string]$entry.Sha256).ToLowerInvariant()){throw ('Payload SHA-256 mismatch: '+$rel)};$hashes[$key]=$hash}
foreach($r in $required){if(-not $hashes.ContainsKey($r.ToLowerInvariant())){throw ('Required manifest file missing: '+$r)}}
$actual=@(Get-ChildItem -LiteralPath $payload -File -Recurse|Where-Object {$_.Name -ne 'UpdateManifest.json'}|ForEach-Object {$_.FullName.Substring($payload.Length).TrimStart('\','/').Replace('\','/').ToLowerInvariant()}|Sort-Object -Unique)
$expected=@($required|ForEach-Object {$_.ToLowerInvariant()}|Sort-Object -Unique)
$inventoryDifference = @(Compare-Object -ReferenceObject $expected -DifferenceObject $actual)
if($inventoryDifference.Count -gt 0){throw 'Package inventory does not match the approved file list.'}
$module=Read-Json (Join-Path $payload 'Launcher\Modules\TaskScaleDrift\module.json')
if([string]$module.Version -ne '0.1.2' -or [string]$module.Id -ne 'task-scale-drift-benchmarks'){throw 'Module manifest version or identity mismatch.'}
foreach($dependency in @('Launcher\Engine\PipelineEngine.ps1','Launcher\Modules\RuntimeManager\run.ps1','Launcher\Modules\KoboldCpp\run.ps1','Config\Launcher.json')){if(-not(Test-Path -LiteralPath (Join-Path $root $dependency))){throw ('Required existing LocalAI dependency missing: '+$dependency)}}
foreach($scene in @('TaskScaleLadder.json','SequentialRpgDrift.json','RefusalCalibration.json')){[void](Read-Json (Join-Path $payload ('Config\Benchmarks\TaskScaleDrift\Scenes\'+$scene)))}
$policy=Read-Json (Join-Path $payload 'Config\Benchmarks\TaskScaleDrift\ExecutionPolicy.json');if([int]$policy.SchemaVersion -ne 1 -or [string]$policy.ExecutionMode -ne 'Serial' -or [int]$policy.MaxConcurrentGenerations -ne 1){throw 'Execution policy must enforce serial-only inference.'}
$destinations=@();foreach($rel in $required){$dest=Join-Path $root $rel.Replace('/','\');if((Test-Path -LiteralPath $dest) -and (Get-Hash $dest) -ne $hashes[$rel.ToLowerInvariant()]){throw ('Conflicting destination already exists; refusing to overwrite: '+$rel)};$destinations+= [pscustomobject]@{Relative=$rel;Destination=$dest;Hash=$hashes[$rel.ToLowerInvariant()]}}
if($PreflightOnly){Write-Host 'Task Scale/Drift package preflight passed. No files were changed.' -ForegroundColor Green;exit 0}
$stage=Join-Path $root ('Staging\TaskScaleDrift_v0.1.2_'+[Guid]::NewGuid().ToString('N'));New-Item -ItemType Directory -Path $stage -Force|Out-Null
$created=New-Object System.Collections.ArrayList
try{
 foreach($entry in $destinations){if(Test-Path -LiteralPath $entry.Destination -PathType Leaf){continue};$stagePath=Join-Path $stage $entry.Relative.Replace('/','\');$stageDir=Split-Path -Parent $stagePath;if(-not(Test-Path -LiteralPath $stageDir -PathType Container)){New-Item -ItemType Directory -Path $stageDir -Force|Out-Null};$source=Join-Path $payload $entry.Relative.Replace('/','\');Copy-Item -LiteralPath $source -Destination $stagePath -Force;if((Get-Hash $stagePath) -ne $entry.Hash){throw ('Staging hash mismatch: '+$entry.Relative)}}
 foreach($entry in $destinations){if(Test-Path -LiteralPath $entry.Destination -PathType Leaf){continue};$parent=Split-Path -Parent $entry.Destination;if(-not(Test-Path -LiteralPath $parent -PathType Container)){New-Item -ItemType Directory -Path $parent -Force|Out-Null};$source=Join-Path $stage $entry.Relative.Replace('/','\');Copy-Item -LiteralPath $source -Destination $entry.Destination -Force;if((Get-Hash $entry.Destination) -ne $entry.Hash){throw ('Installed hash mismatch: '+$entry.Relative)};[void]$created.Add($entry.Destination)}
 Write-Host 'LocalAI Task Scale / Sequential Drift Qualification v0.1.2 installed.' -ForegroundColor Green
 Write-Host 'The main launcher will discover the new module automatically. Existing modules and configuration were not replaced.' -ForegroundColor Green
 Write-Host 'Restart the LocalAI launcher, then select Task Scale and Sequential Drift Qualification.' -ForegroundColor Cyan
}catch{
 $failure=$_.Exception.Message;$rollback=New-Object System.Collections.ArrayList
 for($i=$created.Count-1;$i -ge 0;$i--){$p=[string]$created[$i];try{if(Test-Path -LiteralPath $p -PathType Leaf){$rel=$p.Substring($root.Length).TrimStart('\');$expectedHash=$hashes[$rel.Replace('\','/').ToLowerInvariant()];if((Get-Hash $p) -eq $expectedHash){Remove-Item -LiteralPath $p -Force}else{[void]$rollback.Add($p+' (changed after copy; preserved)')}}}catch{[void]$rollback.Add($p+' ('+$_.Exception.Message+')')}}
 throw ('Installation failed and additive-file rollback was attempted. Cause: '+$failure+'. Rollback exceptions/preserved files: '+($rollback -join '; '))
}finally{if(Test-Path -LiteralPath $stage -PathType Container){Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue}}
