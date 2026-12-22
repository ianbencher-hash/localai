[CmdletBinding()]
param([switch]$PreflightOnly)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$root=[System.IO.Path]::GetFullPath($PSScriptRoot)
$payload=Join-Path $root 'UpdatePayload'
$manifestPath=Join-Path $payload 'UpdateManifest.json'
if(-not(Test-Path -LiteralPath $manifestPath -PathType Leaf)){throw 'UpdateManifest.json is missing.'}
$m=Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8|ConvertFrom-Json
$required=@(
 'Launcher/Engine/PipelineEngine.ps1',
 'Launcher/Modules/PipelineRunner/run.ps1',
 'Launcher/Engine/Diagnostics/Test-PipelineReliability.ps1',
 'Launcher/Engine/Diagnostics/Test-PipelineOutputContracts.ps1',
 'Config/Pipelines/Kestrel_Shelf_Benchmark_Gemma_NemotronTimeline_PhiNPC_v0151.json',
 'Config/Pipelines/Kestrel_Shelf_Benchmark_Gemma_NemotronDualSpecialists_v0151.json',
 'Documentation/DETERMINISTIC_PIPELINE_FAILURE_CLASSIFIER_v0.15.1.txt',
 'Documentation/KESTREL_NEMOTRON_SPECIALIST_EXPERIMENTS_v0.15.1.txt'
)
if([int]$m.SchemaVersion -ne 1 -or [string]$m.PackageId -ne 'LocalAI_KestrelNemotronFailureClassifier_v0.15.1'){throw 'Update manifest identity/schema mismatch.'}
$seen=@{}
foreach($f in $m.Files){
 $r=([string]$f.Path).Replace('\','/'); if($seen.ContainsKey($r.ToLowerInvariant())){throw ('Duplicate payload: '+$r)}; $seen[$r.ToLowerInvariant()]=$true
 $src=Join-Path $payload $r.Replace('/', '\'); if(-not(Test-Path -LiteralPath $src -PathType Leaf)){throw ('Payload missing: '+$r)}
 $item=Get-Item -LiteralPath $src; if([long]$item.Length -ne [long]$f.Length){throw ('Payload length mismatch: '+$r)}
 if((Get-FileHash -LiteralPath $src -Algorithm SHA256).Hash.ToLowerInvariant() -ne ([string]$f.Sha256).ToLowerInvariant()){throw ('Payload SHA-256 mismatch: '+$r)}
 if($r -like '*.ps1'){foreach($b in [System.IO.File]::ReadAllBytes($src)){if($b -gt 127){throw ('PowerShell script must be ASCII-only: '+$r)}}}
}
foreach($r in $required){if(-not $seen.ContainsKey($r.ToLowerInvariant())){throw ('Manifest omitted required payload: '+$r)}}
function Get-Hash([string]$p){if(-not(Test-Path -LiteralPath $p -PathType Leaf)){return ''};return (Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash.ToLowerInvariant()}
$known=@{
 'Launcher/Engine/PipelineEngine.ps1'='d223669e739099c7f374a69fe01a4cfd1884a0b9934fb1be619af477a2ac9a2b'
 'Launcher/Modules/PipelineRunner/run.ps1'='5995e90311e907fcf86aa7b6f9613d4ea477d78332ba0b92b8b52de171fe9d3c'
 'Launcher/Engine/Diagnostics/Test-PipelineReliability.ps1'='020356f4b2aebc334ad550730e1f747fe016ac63b9bae74a24308374e452d495'
 'Launcher/Engine/Diagnostics/Test-PipelineOutputContracts.ps1'='0d47b7bb55b4460f7c713480a52c4c6ddb2360997e51ee684f4f2bb78adc1629'
}
foreach($r in $known.Keys){$dest=Join-Path $root $r.Replace('/','\');$h=Get-Hash $dest;$target=($m.Files|Where-Object{$_.Path -eq $r}|Select-Object -First 1).Sha256;if($h -and $h -ne $known[$r] -and $h -ne $target){throw ('Refusing to overwrite unrecognised existing file: '+$r)}}
# Validate current control pipeline and Nemotron candidates without loading any model.
$phiPath=Join-Path $root 'Config\Pipelines\Kestrel_Shelf_Benchmark_Gemma_Phi_Specialists_v0150.json'
if(-not(Test-Path -LiteralPath $phiPath -PathType Leaf)){throw 'Phi specialist control pipeline is missing.'}
$phi=Get-Content -LiteralPath $phiPath -Raw -Encoding UTF8|ConvertFrom-Json
foreach($r in @('Config/Pipelines/Kestrel_Shelf_Benchmark_Gemma_NemotronTimeline_PhiNPC_v0151.json','Config/Pipelines/Kestrel_Shelf_Benchmark_Gemma_NemotronDualSpecialists_v0151.json')){
 $p=Get-Content -LiteralPath (Join-Path $payload $r.Replace('/','\')) -Raw -Encoding UTF8|ConvertFrom-Json
 if([int]$p.SchemaVersion -ne 1 -or @($p.Stages).Count -ne 6){throw ('Invalid Nemotron pipeline schema/stage count: '+$r)}
 if([string]$p.DefaultInputFile -ne [string]$phi.DefaultInputFile -or [string]$p.CalculationPlanPath -ne [string]$phi.CalculationPlanPath -or [string]$p.BenchmarkLogging.DatasetName -ne [string]$phi.BenchmarkLogging.DatasetName){throw ('Nemotron candidate does not share benchmark input/plan/dataset: '+$r)}
 if([string]$p.Stages[0].ModelProfileId -ne 'Nemotron-3-Nano-4B'){throw ('Nemotron timeline profile id incorrect: '+$r)}
}
$existingNemProfile=Get-ChildItem -LiteralPath (Join-Path $root 'Config\GenerationProfiles\KoboldCpp') -Filter '*.json' -File -ErrorAction SilentlyContinue | ForEach-Object { try {Get-Content -LiteralPath $_.FullName -Raw -Encoding UTF8|ConvertFrom-Json}catch{$null} } | Where-Object {[string]$_.Id -eq 'Nemotron-3-Nano-4B'}
if(@($existingNemProfile).Count -ne 1){Write-Warning 'Nemotron-3-Nano-4B generation profile is not uniquely present. The new pipelines will remain selectable, but their stage preflight will stop before model switching until a ready unique profile with that Id is installed.'}
foreach($r in @('Config/Pipelines/Kestrel_Shelf_Benchmark_Gemma_NemotronTimeline_PhiNPC_v0151.json','Config/Pipelines/Kestrel_Shelf_Benchmark_Gemma_NemotronDualSpecialists_v0151.json')){
 $dest=Join-Path $root $r.Replace('/','\');$payloadHash=($m.Files|Where-Object{$_.Path -eq $r}|Select-Object -First 1).Sha256;$h=Get-Hash $dest
 if($h -and $h -ne $payloadHash){throw ('Refusing to overwrite an existing unrecognised pipeline: '+$r)}
}
Write-Host 'Preflight passed: manifest, hashes, known source versions, control parity and Nemotron definitions.' -ForegroundColor Green
if($PreflightOnly){Write-Host 'Preflight-only: no workspace changes made.' -ForegroundColor Yellow;exit 0}
$stamp=Get-Date -Format 'yyyyMMdd_HHmmss_fff'
$stageRoot=Join-Path $root ('Temp\InstallerStaging\KestrelNemotron_v0.15.1_'+$stamp)
$backupRoot=Join-Path $root ('Backups\KestrelNemotron_v0.15.1\'+$stamp)
New-Item -ItemType Directory -Path $stageRoot -Force|Out-Null
$backupMap=@{};$touched=New-Object System.Collections.ArrayList
try{
 foreach($f in $m.Files){$r=([string]$f.Path).Replace('/','\');$src=Join-Path $payload $r;$dst=Join-Path $stageRoot $r;$dir=Split-Path -Parent $dst;if(-not(Test-Path -LiteralPath $dir -PathType Container)){New-Item -ItemType Directory -Path $dir -Force|Out-Null};Copy-Item -LiteralPath $src -Destination $dst -Force;if((Get-Hash $dst) -ne ([string]$f.Sha256).ToLowerInvariant()){throw ('Staging verification failed: '+$r)}}
 foreach($f in $m.Files){$r=([string]$f.Path).Replace('/','\');$dst=Join-Path $root $r;$h=Get-Hash $dst;$backupMap[$r]=($h -ne '');if($h -ne ''){$b=Join-Path $backupRoot $r;$dir=Split-Path -Parent $b;if(-not(Test-Path -LiteralPath $dir -PathType Container)){New-Item -ItemType Directory -Path $dir -Force|Out-Null};Copy-Item -LiteralPath $dst -Destination $b -Force;if((Get-Hash $b) -ne $h){throw ('Backup verification failed: '+$r)}}}
 foreach($f in $m.Files){$r=([string]$f.Path).Replace('/','\');$src=Join-Path $stageRoot $r;$dst=Join-Path $root $r;$dir=Split-Path -Parent $dst;if(-not(Test-Path -LiteralPath $dir -PathType Container)){New-Item -ItemType Directory -Path $dir -Force|Out-Null};$expected=([string]$f.Sha256).ToLowerInvariant();if((Get-Hash $dst) -eq $expected){continue};$tmp=$dst+'.v0151.tmp';if(Test-Path -LiteralPath $tmp){Remove-Item -LiteralPath $tmp -Force};Copy-Item -LiteralPath $src -Destination $tmp -Force;if((Get-Hash $tmp) -ne $expected){throw ('Destination staging mismatch: '+$r)};Move-Item -LiteralPath $tmp -Destination $dst -Force;if((Get-Hash $dst) -ne $expected){throw ('Installed hash mismatch: '+$r)};[void]$touched.Add($r)}
 Write-Host ('LocalAI v0.15.1 installed. Verified backups: '+$backupRoot) -ForegroundColor Green
}catch{
 $problem=$_.Exception.Message
 foreach($f in $m.Files){$r=([string]$f.Path).Replace('/','\');$dst=Join-Path $root $r;if($backupMap.ContainsKey($r) -and $backupMap[$r]){$b=Join-Path $backupRoot $r;if(Test-Path -LiteralPath $b -PathType Leaf){$tmp=$dst+'.rollback.tmp';Copy-Item -LiteralPath $b -Destination $tmp -Force;Move-Item -LiteralPath $tmp -Destination $dst -Force}}elseif($backupMap.ContainsKey($r) -and -not $backupMap[$r] -and (Test-Path -LiteralPath $dst -PathType Leaf)){Remove-Item -LiteralPath $dst -Force}}
 throw ('Installation failed; rollback attempted: '+$problem)
}
