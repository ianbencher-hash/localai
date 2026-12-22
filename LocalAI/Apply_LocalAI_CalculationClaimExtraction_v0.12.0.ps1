[CmdletBinding()]
param([switch]$PreflightOnly)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$workspaceRoot=[System.IO.Path]::GetFullPath($PSScriptRoot)
$payloadRoot=Join-Path $workspaceRoot 'UpdatePayload'
$manifestPath=Join-Path $payloadRoot 'UpdateManifest.json'
$required=@(
 'Launcher\Modules\PipelineRunner\run.ps1',
 'Launcher\Engine\CalculationVerifier.py',
 'Launcher\Engine\Diagnostics\Test-CalculationClaimExtraction.ps1',
 'Config\Pipelines\Kestrel_Shelf_Benchmark_Council.json',
 'Config\Pipelines\Kestrel_Shelf_Benchmark_Council_Gemma.json',
 'Documentation\CALCULATION_CLAIM_EXTRACTION_v1.1.0.txt'
)
$dependencyPaths=@(
 'Launcher\Engine\PipelineEngine.ps1',
 'Launcher\Engine\Diagnostics\Test-PipelineReliability.ps1',
 'Launcher\Engine\Diagnostics\Test-PipelineResearchFoundation.ps1',
 'Launcher\Engine\Compute\ResourcePolicy.py',
 'Launcher\Modules\RuntimeManager\run.ps1',
 'Config\GenerationProfiles\KoboldCpp\Gemma-4-26B-A4B.json',
 'Config\Calculations\Examples\KestrelShelf_Benchmark_CalculationPlan_v1.json',
 'Documentation\Benchmarks\Kestrel_Shelf_Benchmark_Council_Input_v0.10.2.txt',
 'Documentation\Benchmarks\Kestrel_Shelf_Authoritative_Facts_v0.10.2.4.txt'
)
foreach($relative in $dependencyPaths){$path=Join-Path $workspaceRoot $relative;if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw ('Required installed dependency is missing: '+$path)}}
if(-not(Test-Path -LiteralPath $manifestPath -PathType Leaf)){throw 'UpdatePayload\UpdateManifest.json is missing.'}
$manifest=Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8|ConvertFrom-Json
if([int]$manifest.SchemaVersion -ne 1){throw 'Unsupported manifest schema.'}
if(@($required|Select-Object -Unique).Count -ne $required.Count){throw 'Installer allowlist contains duplicate paths.'}
$items=@($manifest.Files)
if($items.Count -ne $required.Count){throw ('Manifest count mismatch: expected {0}; found {1}.' -f $required.Count,$items.Count)}
$allow=@{};foreach($relative in $required){$allow[$relative.ToLowerInvariant()]=$true}
foreach($item in $items){
 $relative=([string]$item.Path).Replace('/','\')
 if(-not $allow.ContainsKey($relative.ToLowerInvariant())){throw ('Unapproved manifest path: '+$relative)}
 $source=[System.IO.Path]::GetFullPath((Join-Path $payloadRoot $relative))
 $prefix=[System.IO.Path]::GetFullPath($payloadRoot).TrimEnd('\','/')+[System.IO.Path]::DirectorySeparatorChar
 if(-not $source.StartsWith($prefix,[System.StringComparison]::OrdinalIgnoreCase)){throw ('Payload path escapes UpdatePayload: '+$relative)}
 if(-not(Test-Path -LiteralPath $source -PathType Leaf)){throw ('Payload file missing: '+$relative)}
 $file=Get-Item -LiteralPath $source
 if([long]$file.Length -ne [long]$item.Length){throw ('Payload length mismatch: '+$relative)}
 $hash=(Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash.ToLowerInvariant()
 if($hash -ne ([string]$item.Sha256).ToLowerInvariant()){throw ('Payload SHA-256 mismatch: '+$relative)}
}
foreach($relative in $required){if(@($items|Where-Object{([string]$_.Path).Replace('/','\') -ieq $relative}).Count -ne 1){throw ('Manifest path missing or duplicated: '+$relative)}}

$runnerText=Get-Content -LiteralPath (Join-Path $payloadRoot 'Launcher\Modules\PipelineRunner\run.ps1') -Raw -Encoding UTF8
$calculatorText=Get-Content -LiteralPath (Join-Path $payloadRoot 'Launcher\Engine\CalculationVerifier.py') -Raw -Encoding UTF8
$diagText=Get-Content -LiteralPath (Join-Path $payloadRoot 'Launcher\Engine\Diagnostics\Test-CalculationClaimExtraction.ps1') -Raw -Encoding UTF8
foreach($marker in @('function Invoke-LocalAICalculationExtraction','CalculationExtraction.Enabled','must be the first pipeline stage','CalculationExtractionStatus=$null','CalculationExtractionJsonPath=$null','verify-extracted','Test-CalculationClaimExtraction.ps1')){if(-not $runnerText.Contains($marker)){throw ('Pipeline Runner marker missing: '+$marker)}}
foreach($marker in @('VERSION = "1.1.0"','def verify_extracted_claims','source_quote is not an exact contiguous quotation','_source_has_number(operation_quote, operand.get("value"))','MODEL_PROPOSED_NOT_INDEPENDENTLY_VERIFIED','tolerance_abs cannot be negative.','ambiguous_not_calculated')){if(-not $calculatorText.Contains($marker)){throw ('Calculation verifier marker missing: '+$marker)}}
foreach($marker in @('Python deterministic extraction self-test','Option 10 invokes calculation diagnostics','Exact source quotation requirement')){if(-not $diagText.Contains($marker)){throw ('Calculation diagnostic marker missing: '+$marker)}}

$gemmaProfilePath=Join-Path $workspaceRoot 'Config\GenerationProfiles\KoboldCpp\Gemma-4-26B-A4B.json'
$gemmaProfile=Get-Content -LiteralPath $gemmaProfilePath -Raw -Encoding UTF8|ConvertFrom-Json
if(-not [bool]$gemmaProfile.ReadyForGeneration -or [string]$gemmaProfile.Id -ne 'Gemma-4-26B-A4B'){throw 'Gemma-4-26B-A4B generation profile is missing, not ready or has an unexpected ID.'}
$runtimeText=Get-Content -LiteralPath (Join-Path $workspaceRoot 'Launcher\Modules\RuntimeManager\run.ps1') -Raw -Encoding UTF8
if(-not $runtimeText.Contains('Get-OrCreateKoboldLaunchProfile')){throw 'Installed Runtime Manager does not include safe launch-profile creation. Apply the v0.8.2 Runtime Manager correction first.'}

$gemmaPipelinePath=Join-Path $payloadRoot 'Config\Pipelines\Kestrel_Shelf_Benchmark_Council_Gemma.json'
$originalPipelinePath=Join-Path $payloadRoot 'Config\Pipelines\Kestrel_Shelf_Benchmark_Council.json'
$gemmaPipeline=Get-Content -LiteralPath $gemmaPipelinePath -Raw -Encoding UTF8|ConvertFrom-Json
$originalPipeline=Get-Content -LiteralPath $originalPipelinePath -Raw -Encoding UTF8|ConvertFrom-Json
if([string]$gemmaPipeline.Id -ne 'Kestrel_Shelf_Benchmark_Council_Gemma'){throw 'Gemma Kestrel variant has an unexpected ID.'}
if([string]$gemmaPipeline.Stages[1].ModelProfileId -ne 'Gemma-4-26B-A4B'){throw 'Gemma Kestrel stage 2 must resolve the Gemma-4-26B-A4B profile.'}
if([string]$gemmaPipeline.Stages[1].SystemPrompt -like '<|think|>*'){throw 'Gemma Kestrel comparison variant must not force explicit thinking; keep it aligned with the successful standalone baseline.'}
if([string]$gemmaPipeline.CalculationPlanPath -ne [string]$originalPipeline.CalculationPlanPath){throw 'Gemma Kestrel variant must use the same deterministic calculation plan as the Ornith version.'}
if([string]$gemmaPipeline.DefaultInputFile -ne [string]$originalPipeline.DefaultInputFile){throw 'Gemma Kestrel variant must use the same benchmark input as the Ornith version.'}
foreach($pipeline in @($originalPipeline,$gemmaPipeline)){
 if(-not [bool]$pipeline.BenchmarkLogging.Enabled -or -not [bool]$pipeline.BenchmarkLogging.PromptForOptIn -or [string]$pipeline.BenchmarkLogging.DatasetName -ne 'Kestrel_Model_Comparison'){throw ('Kestrel pipeline '+$pipeline.Id+' is missing the opt-in shared comparison benchmark configuration.')}
 $stageIds=@($pipeline.Stages|ForEach-Object{[string]$_.Id})
 foreach($stage in $pipeline.Stages){
  foreach($property in $stage.HandoffTokenLimits.PSObject.Properties){
   if($property.Name -like 'stage:*'){$ref=$property.Name.Substring(6);if($stageIds -notcontains $ref){throw ('Invalid handoff stage reference in '+$pipeline.Id+': '+$property.Name)}}
   if($property.Name -like 'stage_reasoning:*'){$ref=$property.Name.Substring(16);if($stageIds -notcontains $ref){throw ('Invalid reasoning handoff reference in '+$pipeline.Id+': '+$property.Name)}}
  }
 }
}
$existingKestrel=Get-Content -LiteralPath (Join-Path $workspaceRoot 'Config\Pipelines\Kestrel_Shelf_Benchmark_Council.json') -Raw -Encoding UTF8|ConvertFrom-Json
if([string]$existingKestrel.Id -ne 'Kestrel_Shelf_Benchmark_Council'){throw 'Existing Ornith Kestrel benchmark pipeline identity is not the expected control pipeline.'}
if(-not [string]::Equals([string]$gemmaPipeline.FinalOutputStageId,'stheno_kestrel_final_integration',[System.StringComparison]::Ordinal)){throw 'Gemma Kestrel variant final output must remain the integrated Stheno scene.'}
Write-Host ('Preflight passed: {0} payload files; exact manifest hashes; extraction contracts; Gemma profile; shared Kestrel benchmark inputs, calculations and opt-in logging.' -f $required.Count) -ForegroundColor Green
if($PreflightOnly){Write-Host 'Preflight-only mode: no files were copied or replaced.' -ForegroundColor Yellow;exit 0}

$stamp=Get-Date -Format 'yyyyMMdd_HHmmss_fff'
$stagingRoot=Join-Path $workspaceRoot ('Temp\InstallerStaging\CalculationClaimExtraction_v0.12.0_'+$stamp)
$backupRoot=Join-Path $workspaceRoot ('Backups\CalculationClaimExtraction_v0.12.0\'+$stamp)
New-Item -ItemType Directory -Path $stagingRoot -Force|Out-Null
$existing=@{};$touched=New-Object System.Collections.Generic.List[string]
try{
 foreach($item in $items){$relative=([string]$item.Path).Replace('/','\');$source=Join-Path $payloadRoot $relative;$staged=Join-Path $stagingRoot $relative;$dir=Split-Path -Parent $staged;if(-not(Test-Path -LiteralPath $dir -PathType Container)){New-Item -ItemType Directory -Path $dir -Force|Out-Null};Copy-Item -LiteralPath $source -Destination $staged -Force;if((Get-FileHash -LiteralPath $staged -Algorithm SHA256).Hash.ToLowerInvariant() -ne ([string]$item.Sha256).ToLowerInvariant()){throw ('Staged hash mismatch: '+$relative)}}
 foreach($relative in $required){$dest=Join-Path $workspaceRoot $relative;$existing[$relative]=Test-Path -LiteralPath $dest -PathType Leaf;if($existing[$relative]){$backup=Join-Path $backupRoot $relative;$dir=Split-Path -Parent $backup;if(-not(Test-Path -LiteralPath $dir -PathType Container)){New-Item -ItemType Directory -Path $dir -Force|Out-Null};Copy-Item -LiteralPath $dest -Destination $backup -Force;if((Get-FileHash -LiteralPath $dest -Algorithm SHA256).Hash -ne (Get-FileHash -LiteralPath $backup -Algorithm SHA256).Hash){throw ('Backup hash mismatch: '+$relative)}}}
 foreach($relative in $required){$staged=Join-Path $stagingRoot $relative;$dest=Join-Path $workspaceRoot $relative;$dir=Split-Path -Parent $dest;if(-not(Test-Path -LiteralPath $dir -PathType Container)){New-Item -ItemType Directory -Path $dir -Force|Out-Null};$tmp=Join-Path $dir ([System.IO.Path]::GetRandomFileName()+'.localai_install.tmp');$touched.Add($relative);try{Copy-Item -LiteralPath $staged -Destination $tmp -Force;$expected=(Get-FileHash -LiteralPath $staged -Algorithm SHA256).Hash;if((Get-FileHash -LiteralPath $tmp -Algorithm SHA256).Hash -ne $expected){throw ('Install staging hash mismatch: '+$relative)};Move-Item -LiteralPath $tmp -Destination $dest -Force;if((Get-FileHash -LiteralPath $dest -Algorithm SHA256).Hash -ne $expected){throw ('Installed hash mismatch: '+$relative)}}finally{if(Test-Path -LiteralPath $tmp -PathType Leaf){Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue}};Write-Host ('Installed and verified: '+$relative) -ForegroundColor Green}
 Write-Host 'Calculation Claim Extraction and Gemma Kestrel v0.12.0 installation completed.' -ForegroundColor Green
 Write-Host ('Backup: '+$backupRoot)
 Write-Host 'Restart LocalAI and run Pipeline Runner option 10.'
}catch{
 $failure=$_.Exception.Message;$rollbackErrors=New-Object System.Collections.Generic.List[string]
 for($i=$touched.Count-1;$i -ge 0;$i--){$relative=$touched[$i];$dest=Join-Path $workspaceRoot $relative;try{if($existing[$relative]){$backup=Join-Path $backupRoot $relative;$dir=Split-Path -Parent $dest;$tmp=Join-Path $dir ([System.IO.Path]::GetRandomFileName()+'.localai_restore.tmp');try{Copy-Item -LiteralPath $backup -Destination $tmp -Force;if((Get-FileHash -LiteralPath $backup -Algorithm SHA256).Hash -ne (Get-FileHash -LiteralPath $tmp -Algorithm SHA256).Hash){throw 'Rollback staging hash mismatch.'};Move-Item -LiteralPath $tmp -Destination $dest -Force;if((Get-FileHash -LiteralPath $dest -Algorithm SHA256).Hash -ne (Get-FileHash -LiteralPath $backup -Algorithm SHA256).Hash){throw 'Rollback destination hash mismatch.'}}finally{if(Test-Path -LiteralPath $tmp -PathType Leaf){Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue}}}elseif(Test-Path -LiteralPath $dest -PathType Leaf){Remove-Item -LiteralPath $dest -Force}}catch{$rollbackErrors.Add(($relative+': '+$_.Exception.Message))}}
 if($rollbackErrors.Count -gt 0){throw ('Installation failed: '+$failure+'. Rollback incomplete: '+($rollbackErrors -join '; ')+'. Backups: '+$backupRoot)}
 throw ('Installation failed; touched destinations were restored or removed: '+$failure+'. Backups retained: '+$backupRoot)
}finally{if(Test-Path -LiteralPath $stagingRoot -PathType Container){Remove-Item -LiteralPath $stagingRoot -Recurse -Force -ErrorAction SilentlyContinue}}
