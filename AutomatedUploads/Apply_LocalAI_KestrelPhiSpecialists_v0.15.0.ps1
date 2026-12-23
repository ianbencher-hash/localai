#requires -Version 5.1
[CmdletBinding()]
param([switch]$PreflightOnly)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$root=[System.IO.Path]::GetFullPath($PSScriptRoot)
$payload=Join-Path $root 'UpdatePayload'
$manifestPath=Join-Path $payload 'UpdateManifest.json'
$required=@(
 'Launcher\Engine\Diagnostics\Test-PipelineReliability.ps1',
 'Launcher\Engine\Diagnostics\Test-PipelineOutputContracts.ps1',
 'Config\Pipelines\Kestrel_Shelf_Benchmark_Gemma_Phi_Specialists_v0150.json',
 'Config\Pipelines\Pipeline_Error_Review_Council.json',
 'Config\Pipelines\Archive\Failed_Specialist_Experiments\Kestrel_Shelf_Benchmark_Gemma_Specialist_Decomposition_v0131.json',
 'Config\Pipelines\Archive\Superseded_Recovery_Councils\Pipeline_Error_Review_Council_DeepSeek_Ornith_Phi.json',
 'Documentation\PIPELINE_BENCHMARK_REVIEW_v0.15.0.txt',
 'Documentation\KESTREL_PHI_SPECIALIST_OPTIMIZATION_v0.15.0.txt',
 'Documentation\RECOVERY_COUNCIL_PHI_SINGLE_STAGE_v0.15.0.txt',
 'Documentation\Benchmarks\Kestrel_Shelf_Authoritative_Facts_Phi_Specialists_v0.15.0.txt'
)
$dependencies=@(
 'Launcher\Engine\PipelineEngine.ps1',
 'Launcher\Engine\PipelineOutputValidator.ps1',
 'Launcher\Engine\CalculationVerifier.py',
 'Launcher\Modules\PipelineRunner\run.ps1',
 'Launcher\Engine\TaskGraphValidator.ps1',
 'Config\Pipelines\Kestrel_Shelf_Benchmark_Council_Gemma_Validated.json',
 'Config\Calculations\Examples\KestrelShelf_Benchmark_CalculationPlan_v1.json',
 'Documentation\Benchmarks\Kestrel_Shelf_Benchmark_Council_Input_v0.10.2.txt',
 'Documentation\Benchmarks\Kestrel_Shelf_Authoritative_Facts_v0.10.2.4.txt'
)
foreach($r in $dependencies){if(-not(Test-Path -LiteralPath (Join-Path $root $r) -PathType Leaf)){throw ('Required installed dependency is missing: '+$r)}}
if(-not(Test-Path -LiteralPath $manifestPath -PathType Leaf)){throw 'UpdateManifest.json is missing.'}
$m=Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8|ConvertFrom-Json
if([int]$m.SchemaVersion -ne 1 -or [string]$m.Version -ne '0.15.0'){throw 'Unsupported package manifest/version.'}
if(@($required|Select-Object -Unique).Count -ne $required.Count){throw 'Duplicate installer allowlist path.'}
if(@($m.Files).Count -ne $required.Count){throw 'Manifest file count does not match installer allowlist.'}
$allow=@{};foreach($r in $required){$allow[$r.ToLowerInvariant()]=$true}
$seen=@{}
foreach($f in $m.Files){
 $r=([string]$f.Path).Replace('/','\')
 if(-not $allow.ContainsKey($r.ToLowerInvariant())){throw ('Unapproved payload path: '+$r)}
 if($seen.ContainsKey($r.ToLowerInvariant())){throw ('Duplicate payload path: '+$r)}
 $seen[$r.ToLowerInvariant()]=$true
 $src=[System.IO.Path]::GetFullPath((Join-Path $payload $r))
 $prefix=[System.IO.Path]::GetFullPath($payload).TrimEnd('\','/')+[System.IO.Path]::DirectorySeparatorChar
 if(-not $src.StartsWith($prefix,[System.StringComparison]::OrdinalIgnoreCase)){throw ('Payload escapes UpdatePayload: '+$r)}
 if(-not(Test-Path -LiteralPath $src -PathType Leaf)){throw ('Payload file missing: '+$r)}
 $it=Get-Item -LiteralPath $src
 if([long]$it.Length -ne [long]$f.Length){throw ('Payload length mismatch: '+$r)}
 if((Get-FileHash -LiteralPath $src -Algorithm SHA256).Hash.ToLowerInvariant() -ne ([string]$f.Sha256).ToLowerInvariant()){throw ('Payload hash mismatch: '+$r)}
 if($r -like '*.ps1' -or $r -like '*.bat'){foreach($b in [System.IO.File]::ReadAllBytes($src)){if($b -gt 127){throw ('Installer script is not ASCII-only: '+$r)}}}
}
foreach($r in $required){if(-not $seen.ContainsKey($r.ToLowerInvariant())){throw ('Manifest omitted: '+$r)}}
function Get-Hash([string]$p){if(-not(Test-Path -LiteralPath $p -PathType Leaf)){return ''};return (Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash.ToLowerInvariant()}
$oldSpec=Join-Path $root 'Config\Pipelines\Kestrel_Shelf_Benchmark_Gemma_Specialist_Decomposition_v0131.json'
$oldSpecArchive=Join-Path $root 'Config\Pipelines\Archive\Failed_Specialist_Experiments\Kestrel_Shelf_Benchmark_Gemma_Specialist_Decomposition_v0131.json'
$oldCouncil=Join-Path $root 'Config\Pipelines\Pipeline_Error_Review_Council.json'
$oldCouncilArchive=Join-Path $root 'Config\Pipelines\Archive\Superseded_Recovery_Councils\Pipeline_Error_Review_Council_DeepSeek_Ornith_Phi.json'
$knownSpec='fb334c85dfd67f3ce39ddf947a3921b923b31c16e3d72fc168444b2bc7ccb7f1'
$knownCouncil='6307920bb538cea58b65fd9ef0191674c5a9d6343664eeaf1ed113debab9a60b'
if((Get-Hash $oldSpec) -and (Get-Hash $oldSpec) -ne $knownSpec){throw 'Refusing to archive an unrecognised local specialist pipeline modification.'}
if((Get-Hash $oldSpecArchive) -and (Get-Hash $oldSpecArchive) -ne $knownSpec){throw 'Archive destination for failed specialist definition exists with different content.'}
if((Get-Hash $oldCouncil) -and (Get-Hash $oldCouncil) -ne $knownCouncil -and (Get-Hash $oldCouncil) -ne 'a7f9cd894056829652b7383cc86eedc996be7aaf2859d97131a66960e2fc89ec'){throw 'Refusing to overwrite an unrecognised Recovery Council definition.'}
if((Get-Hash $oldCouncilArchive) -and (Get-Hash $oldCouncilArchive) -ne $knownCouncil){throw 'Archive destination for old Recovery Council contains different content.'}
# New documentation and authoritative-reference destinations may be absent or already exact; never overwrite unrelated local files.
$newFileGuards=@{
 'Documentation\PIPELINE_BENCHMARK_REVIEW_v0.15.0.txt'='542b87f5b2f209d6d5632bd3fc81c3c0b61d3ea50306ec93c678f6ca76aabd31'
 'Documentation\KESTREL_PHI_SPECIALIST_OPTIMIZATION_v0.15.0.txt'='18f1afc722f58bb74a03a68b5c1ae40d7cc50f4ec913253ffc7186a2281b46a7'
 'Documentation\RECOVERY_COUNCIL_PHI_SINGLE_STAGE_v0.15.0.txt'='bdbe25c87e6a396da9dc6913d0526e89fad1441779918960384520ed21c6e9ee'
 'Documentation\Benchmarks\Kestrel_Shelf_Authoritative_Facts_Phi_Specialists_v0.15.0.txt'='d4fa656aaf69b14f75dea14d83f113d6ebb0220bec267a9b6dbaa15fc372f220'
}
foreach($r in $newFileGuards.Keys){$p=Join-Path $root $r;$h=Get-Hash $p;if($h -and $h -ne $newFileGuards[$r]){throw ('Refusing to overwrite unexpected existing project/reference file: '+$r)}}
# Existing diagnostics must be exact v0.14.1 or already patched v0.15.0.
$diagKnown=@{
 'Launcher\Engine\Diagnostics\Test-PipelineReliability.ps1'=@('739e6368e6d46d78aff46e3ad0686c6f13877a93dec7192d9cd79e2b563d1c49','020356f4b2aebc334ad550730e1f747fe016ac63b9bae74a24308374e452d495')
 'Launcher\Engine\Diagnostics\Test-PipelineOutputContracts.ps1'=@('93a64a09646dcad2b84f307876b7e3b2e87fe938a5f15bb19e1b52908aa2efa6','0d47b7bb55b4460f7c713480a52c4c6ddb2360997e51ee684f4f2bb78adc1629')
}
foreach($r in $diagKnown.Keys){$p=Join-Path $root $r;$h=Get-Hash $p;if($h -and $diagKnown[$r] -notcontains $h){throw ('Refusing to overwrite unexpected diagnostic script: '+$r)}}
# Validate candidate definitions and their shared benchmark inputs before installation.
$control=Get-Content -LiteralPath (Join-Path $root 'Config\Pipelines\Kestrel_Shelf_Benchmark_Council_Gemma_Validated.json') -Raw -Encoding UTF8|ConvertFrom-Json
$candidate=Get-Content -LiteralPath (Join-Path $payload 'Config\Pipelines\Kestrel_Shelf_Benchmark_Gemma_Phi_Specialists_v0150.json') -Raw -Encoding UTF8|ConvertFrom-Json
$rc=Get-Content -LiteralPath (Join-Path $payload 'Config\Pipelines\Pipeline_Error_Review_Council.json') -Raw -Encoding UTF8|ConvertFrom-Json
if([int]$candidate.SchemaVersion -ne 1 -or @($candidate.Stages).Count -ne 6){throw 'New Kestrel candidate schema/stage count invalid.'}
if([string]$candidate.DefaultInputFile -ne [string]$control.DefaultInputFile -or [string]$candidate.CalculationPlanPath -ne [string]$control.CalculationPlanPath){throw 'Control and candidate do not share the same benchmark input/calculation plan.'}
if([string]$candidate.BenchmarkLogging.DatasetName -ne [string]$control.BenchmarkLogging.DatasetName){throw 'Control and candidate benchmark datasets differ.'}
if([string]$candidate.Stages[0].ModelProfileId -ne 'Phi-4-mini-instruct' -or [string]$candidate.Stages[1].ModelProfileId -ne 'Phi-4-mini-instruct'){throw 'Both bounded specialists must use Phi-4-mini-instruct.'}
if($candidate.Stages[0].PSObject.Properties['ReasoningHandoffOnly']){throw 'Timeline specialist must not use reasoning-only handoff.'}
if(-not ([string]$candidate.Stages[2].UserPromptTemplate).Contains('{{stage:phi_timeline_specialist}}') -or ([string]$candidate.Stages[2].UserPromptTemplate).Contains('stage_reasoning:')){throw 'Gemma timeline handoff is not normal Phi content.'}
if([string]$rc.FinalOutputStageId -ne 'phi_failure_diagnosis' -or @($rc.Stages).Count -ne 1 -or [string]$rc.Stages[0].ModelProfileId -ne 'Phi-4-mini-instruct'){throw 'Recovery Council is not the expected single-stage Phi diagnostic.'}
$newCandidatePath=Join-Path $root 'Config\Pipelines\Kestrel_Shelf_Benchmark_Gemma_Phi_Specialists_v0150.json'
$newCouncilHash='a7f9cd894056829652b7383cc86eedc996be7aaf2859d97131a66960e2fc89ec'
$newCandidateHash='4518f150a0342bcd6555a6ca7367e9bc05c2c5e421575be3d178b0b6d907885f'
if((Get-Hash $newCandidatePath) -and (Get-Hash $newCandidatePath) -ne $newCandidateHash){throw 'New candidate path already exists with unrecognised content.'}
Write-Host 'Preflight passed: manifest, exact payload hashes, known prior definitions, archive targets, active control and new Phi candidate.' -ForegroundColor Green
if($PreflightOnly){Write-Host 'Preflight-only: no changes made.' -ForegroundColor Yellow;exit 0}
$stamp=Get-Date -Format 'yyyyMMdd_HHmmss_fff'
$stageRoot=Join-Path $root ('Temp\InstallerStaging\PipelineSpecialists_v0.15.0_'+$stamp)
$backupRoot=Join-Path $root ('Backups\PipelineSpecialists_v0.15.0\'+$stamp)
New-Item -ItemType Directory -Path $stageRoot -Force|Out-Null
$created=New-Object System.Collections.ArrayList
$backupMap=@{}
try{
 foreach($f in $m.Files){
  $r=([string]$f.Path).Replace('/','\');$src=Join-Path $payload $r;$dst=Join-Path $stageRoot $r;$dir=Split-Path -Parent $dst
  if(-not(Test-Path -LiteralPath $dir -PathType Container)){New-Item -ItemType Directory -Path $dir -Force|Out-Null}
  Copy-Item -LiteralPath $src -Destination $dst -Force
  if((Get-Hash $dst) -ne ([string]$f.Sha256).ToLowerInvariant()){throw ('Staging hash mismatch: '+$r)}
 }
 # Back up every current destination that can be modified or retired before first write.
 $backupTargets=@(
  'Config\Pipelines\Kestrel_Shelf_Benchmark_Gemma_Specialist_Decomposition_v0131.json',
  'Launcher\Engine\Diagnostics\Test-PipelineReliability.ps1',
  'Launcher\Engine\Diagnostics\Test-PipelineOutputContracts.ps1',
   'Config\Pipelines\Pipeline_Error_Review_Council.json',
  'Config\Pipelines\Kestrel_Shelf_Benchmark_Gemma_Phi_Specialists_v0150.json'
 )
 foreach($r in $backupTargets){$src=Join-Path $root $r;if(Test-Path -LiteralPath $src -PathType Leaf){$b=Join-Path $backupRoot $r;$dir=Split-Path -Parent $b;if(-not(Test-Path -LiteralPath $dir -PathType Container)){New-Item -ItemType Directory -Path $dir -Force|Out-Null};Copy-Item -LiteralPath $src -Destination $b -Force;if((Get-Hash $src) -ne (Get-Hash $b)){throw ('Backup verification failed: '+$r)};$backupMap[$r]=$true}else{$backupMap[$r]=$false}}
 # Preserve prior definitions at archive destinations before replacing the active definitions.
 if(Test-Path -LiteralPath $oldSpecArchive -PathType Leaf){if((Get-Hash $oldSpecArchive) -ne $knownSpec){throw 'Failed specialist archive hash mismatch.'}}
 elseif(Test-Path -LiteralPath $oldSpec -PathType Leaf){$dir=Split-Path -Parent $oldSpecArchive;if(-not(Test-Path -LiteralPath $dir -PathType Container)){New-Item -ItemType Directory -Path $dir -Force|Out-Null};Copy-Item -LiteralPath $oldSpec -Destination $oldSpecArchive -Force;if((Get-Hash $oldSpecArchive) -ne $knownSpec){throw 'Failed specialist archive copy verification failed.'};[void]$created.Add($oldSpecArchive)}
 else{throw 'Neither active nor archived failed specialist definition exists.'}
 if(Test-Path -LiteralPath $oldCouncilArchive -PathType Leaf){if((Get-Hash $oldCouncilArchive) -ne $knownCouncil){throw 'Old Recovery Council archive hash mismatch.'}}
 elseif(Test-Path -LiteralPath $oldCouncil -PathType Leaf){$dir=Split-Path -Parent $oldCouncilArchive;if(-not(Test-Path -LiteralPath $dir -PathType Container)){New-Item -ItemType Directory -Path $dir -Force|Out-Null};Copy-Item -LiteralPath $oldCouncil -Destination $oldCouncilArchive -Force;if((Get-Hash $oldCouncilArchive) -ne $knownCouncil){throw 'Old Recovery Council archive copy verification failed.'};[void]$created.Add($oldCouncilArchive)}
 else{throw 'Neither active nor archived old Recovery Council definition exists.'}
 # Install all payload files through verified staging paths.
 foreach($f in $m.Files){
  $r=([string]$f.Path).Replace('/','\');$src=Join-Path $stageRoot $r;$dst=Join-Path $root $r;$dir=Split-Path -Parent $dst
  if(-not(Test-Path -LiteralPath $dir -PathType Container)){New-Item -ItemType Directory -Path $dir -Force|Out-Null}
  if((Get-Hash $dst) -eq ([string]$f.Sha256).ToLowerInvariant()){continue}
  $temp=$dst+'.v0150.tmp';if(Test-Path -LiteralPath $temp){Remove-Item -LiteralPath $temp -Force}
  Copy-Item -LiteralPath $src -Destination $temp -Force
  if((Get-Hash $temp) -ne ([string]$f.Sha256).ToLowerInvariant()){throw ('Destination staging hash mismatch: '+$r)}
  Move-Item -LiteralPath $temp -Destination $dst -Force
  if((Get-Hash $dst) -ne ([string]$f.Sha256).ToLowerInvariant()){throw ('Installed file hash mismatch: '+$r)}
  [void]$created.Add($dst)
 }
 # Remove superseded active specialist definition only after verified archive and new candidate.
 if(Test-Path -LiteralPath $oldSpec -PathType Leaf){if((Get-Hash $oldSpec) -ne $knownSpec){throw 'Active old specialist changed during installation.'};Remove-Item -LiteralPath $oldSpec -Force}
 Write-Host 'LocalAI v0.15.0 installed. Backups: '+$backupRoot -ForegroundColor Green
}catch{
 $installError=$_.Exception.Message
 foreach($r in $backupTargets){
  $dst=Join-Path $root $r
  if($backupMap.ContainsKey($r) -and $backupMap[$r]){$b=Join-Path $backupRoot $r;if(Test-Path -LiteralPath $b -PathType Leaf){$temp=$dst+'.rollback.tmp';Copy-Item -LiteralPath $b -Destination $temp -Force;Move-Item -LiteralPath $temp -Destination $dst -Force}}
  elseif($backupMap.ContainsKey($r) -and -not $backupMap[$r] -and (Test-Path -LiteralPath $dst -PathType Leaf)){Remove-Item -LiteralPath $dst -Force}
 }
 # Restore the active old specialist if it was removed after its archive was created.
 if(-not(Test-Path -LiteralPath $oldSpec -PathType Leaf)){$b=Join-Path $backupRoot 'Config\Pipelines\Kestrel_Shelf_Benchmark_Gemma_Specialist_Decomposition_v0131.json';if(Test-Path -LiteralPath $b -PathType Leaf){Copy-Item -LiteralPath $b -Destination $oldSpec -Force}}
 throw ('Installation failed and rollback was attempted: '+$installError)
}
