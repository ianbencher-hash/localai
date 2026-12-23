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
 'Launcher\Engine\Diagnostics\Test-PipelineOutputContracts.ps1',
 'Launcher\Engine\PromptObligationValidator.ps1',
 'Config\TaskGraphs\Examples\Prompt_Obligation_Extraction_v1.json',
 'Documentation\PROMPT_OBLIGATION_EXTRACTION_CONTRACT_v0.15.0.txt',
 'Documentation\PROMPT_OBLIGATION_PLANNER_PHI_TEMPLATE_v1.txt',
 'Documentation\PIPELINE_BENCHMARK_REVIEW_v0.14.1.txt'
)
$dependencies=@(
 'Launcher\Engine\PipelineEngine.ps1',
 'Launcher\Engine\PipelineOutputValidator.ps1',
 'Launcher\Engine\TaskGraphValidator.ps1',
 'Launcher\Engine\CalculationVerifier.py',
 'Launcher\Modules\PipelineRunner\run.ps1',
 'Config\Pipelines\Kestrel_Shelf_Benchmark_Council_Gemma_Validated.json',
 'Config\Pipelines\Kestrel_Shelf_Benchmark_Gemma_Specialist_Decomposition_v0131.json',
 'Config\Calculations\Examples\KestrelShelf_Benchmark_CalculationPlan_v1.json',
 'Documentation\Benchmarks\Kestrel_Shelf_Benchmark_Council_Input_v0.10.2.txt',
 'Documentation\BENCHMARK_PIPELINE_DISPOSITION_v0.14.0.txt',
 'Config\TaskGraphs\Examples\Prompt_Decomposition_Research_Writing_v1.json'
)
foreach($relative in $dependencies){$path=Join-Path $workspaceRoot $relative;if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw ('Required installed dependency is missing: '+$path)}}
if(-not(Test-Path -LiteralPath $manifestPath -PathType Leaf)){throw 'UpdatePayload\UpdateManifest.json is missing.'}
$manifest=Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8|ConvertFrom-Json
if([int]$manifest.SchemaVersion -ne 1 -or [string]$manifest.Version -ne '0.14.1'){throw 'Unsupported package manifest or version.'}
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

# Accept only the exact v0.14.0/v0.13.2 diagnostic versions or this package's new versions.
$known=@{
 'Launcher\Engine\Diagnostics\Test-PipelineReliability.ps1'=@('6ee0c84ae8bc688dbe4d7adfaa2d483b78997a9e639d9abbe4f43aeaefee3c51');
 'Launcher\Engine\Diagnostics\Test-PipelineOutputContracts.ps1'=@('8c601fd4b707b886745b572331243a3ec9c7c6376fae40b142ede99ffbd008a4')
}
foreach($relative in $required){
 $destination=Join-Path $workspaceRoot $relative
 if(-not(Test-Path -LiteralPath $destination -PathType Leaf)){continue}
 $newHash=([string](@($items|Where-Object{([string]$_.Path).Replace('/','\') -ieq $relative})[0].Sha256)).ToLowerInvariant()
 $installedHash=(Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash.ToLowerInvariant()
 if($installedHash -eq $newHash){continue}
 if($known.ContainsKey($relative) -and $known[$relative] -contains $installedHash){continue}
 throw ('Refusing to overwrite unexpected local file: '+$relative+' (SHA-256 '+$installedHash+').')
}

# Confirm the active experiment pair and their shared source/calculation inputs.
$controlPath=Join-Path $workspaceRoot 'Config\Pipelines\Kestrel_Shelf_Benchmark_Council_Gemma_Validated.json'
$specialistPath=Join-Path $workspaceRoot 'Config\Pipelines\Kestrel_Shelf_Benchmark_Gemma_Specialist_Decomposition_v0131.json'
$control=Get-Content -LiteralPath $controlPath -Raw -Encoding UTF8|ConvertFrom-Json
$specialist=Get-Content -LiteralPath $specialistPath -Raw -Encoding UTF8|ConvertFrom-Json
foreach($definition in @($control,$specialist)){
 if([int]$definition.SchemaVersion -ne 1){throw ('Active Kestrel pipeline has unsupported SchemaVersion: '+$definition.Id)}
 $input=[string]$definition.DefaultInputFile
 $calc=[string]$definition.CalculationPlanPath
 if([string]::IsNullOrWhiteSpace($input) -or [string]::IsNullOrWhiteSpace($calc)){throw ('Active Kestrel pipeline is missing its default input or calculation plan: '+$definition.Id)}
 if([System.IO.Path]::IsPathRooted($input)){throw ('Default input path must be workspace-relative: '+$definition.Id)}
 if([System.IO.Path]::IsPathRooted($calc)){throw ('Calculation plan path must be relative to Config\Calculations: '+$definition.Id)}
 $workspacePrefix=$workspaceRoot.TrimEnd('\','/')+[System.IO.Path]::DirectorySeparatorChar
 $inputPath=[System.IO.Path]::GetFullPath((Join-Path $workspaceRoot $input))
 $calcRoot=[System.IO.Path]::GetFullPath((Join-Path $workspaceRoot 'Config\Calculations'))
 $calcPrefix=$calcRoot.TrimEnd('\','/')+[System.IO.Path]::DirectorySeparatorChar
 $calcPath=[System.IO.Path]::GetFullPath((Join-Path $calcRoot $calc))
 if(-not $inputPath.StartsWith($workspacePrefix,[System.StringComparison]::OrdinalIgnoreCase)){throw ('Default input path escapes workspace: '+$definition.Id)}
 if(-not $calcPath.StartsWith($calcPrefix,[System.StringComparison]::OrdinalIgnoreCase)){throw ('Calculation plan path escapes Config\Calculations: '+$definition.Id)}
 if(-not(Test-Path -LiteralPath $inputPath -PathType Leaf)){throw ('Default benchmark input missing: '+$inputPath)}
 if(-not(Test-Path -LiteralPath $calcPath -PathType Leaf)){throw ('Calculation plan missing: '+$calcPath)}
}
if(@($specialist.Stages).Count -ne 6){throw 'Active Gemma specialist pipeline no longer has six stages.'}
if([string]$specialist.ModelBinding -ne 'StageSpecificKoboldCppModels'){throw 'Specialist pipeline model binding changed unexpectedly.'}

# Execute the task graph and prompt-obligation validators using the actual local PowerShell runtime.
. (Join-Path $workspaceRoot 'Launcher\Engine\TaskGraphValidator.ps1')
$graph=Get-Content -LiteralPath (Join-Path $workspaceRoot 'Config\TaskGraphs\Examples\Prompt_Decomposition_Research_Writing_v1.json') -Raw -Encoding UTF8|ConvertFrom-Json
$graphResult=Test-LocalAITaskGraphDefinition -Definition $graph
if(-not $graphResult.Passed){throw ('Installed task-graph example failed: '+($graphResult.Errors -join '; '))}
. (Join-Path $payloadRoot 'Launcher\Engine\PromptObligationValidator.ps1')
$obligationFixture=Get-Content -LiteralPath (Join-Path $payloadRoot 'Config\TaskGraphs\Examples\Prompt_Obligation_Extraction_v1.json') -Raw -Encoding UTF8|ConvertFrom-Json
$obligationResult=Test-LocalAIPromptObligationPlan -OriginalPrompt ([string]$obligationFixture.OriginalPrompt) -Plan $obligationFixture.Plan
if(-not $obligationResult.Passed -or $obligationResult.CompletenessProven){throw ('Prompt-obligation contract fixture failed: '+($obligationResult.Errors -join '; '))}
Write-Host 'Preflight passed: payload hashes, known diagnostic versions, active Kestrel inputs/calculation plans, existing task graph and new prompt-obligation contract.' -ForegroundColor Green
if($PreflightOnly){Write-Host 'Preflight-only mode: no files were changed.' -ForegroundColor Yellow;exit 0}

$stamp=Get-Date -Format 'yyyyMMdd_HHmmss_fff'
$stagingRoot=Join-Path $workspaceRoot ('Temp\InstallerStaging\TaskGraphFoundation_v0.14.1_'+$stamp)
$backupRoot=Join-Path $workspaceRoot ('Backups\TaskGraphFoundation_v0.14.1\'+$stamp)
New-Item -ItemType Directory -Path $stagingRoot -Force|Out-Null
$existing=@{};$touched=@()
try{
 foreach($item in $items){
  $relative=([string]$item.Path).Replace('/','\')
  $source=Join-Path $payloadRoot $relative
  $staged=Join-Path $stagingRoot $relative
  $dir=Split-Path -Parent $staged
  if(-not(Test-Path -LiteralPath $dir -PathType Container)){New-Item -ItemType Directory -Path $dir -Force|Out-Null}
  Copy-Item -LiteralPath $source -Destination $staged -Force
  if((Get-FileHash -LiteralPath $staged -Algorithm SHA256).Hash.ToLowerInvariant() -ne ([string]$item.Sha256).ToLowerInvariant()){throw ('Staged file hash mismatch: '+$relative)}
 }
 foreach($relative in $required){
  $destination=Join-Path $workspaceRoot $relative
  if(Test-Path -LiteralPath $destination -PathType Leaf){
   $existing[$relative]=$true
   $backup=Join-Path $backupRoot $relative
   $dir=Split-Path -Parent $backup
   if(-not(Test-Path -LiteralPath $dir -PathType Container)){New-Item -ItemType Directory -Path $dir -Force|Out-Null}
   Copy-Item -LiteralPath $destination -Destination $backup -Force
   if((Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash -ne (Get-FileHash -LiteralPath $backup -Algorithm SHA256).Hash){throw ('Backup hash mismatch: '+$relative)}
  } else {$existing[$relative]=$false}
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
 Write-Host 'LocalAI Pipeline Diagnostics and Prompt Obligation Contract v0.14.1 installed.' -ForegroundColor Green
 Write-Host ('Backups retained at: '+$backupRoot)
 Write-Host 'Restart LocalAI and run Pipeline Runner option 10.' -ForegroundColor Cyan
} catch {
 $failure=$_.Exception.Message;$rollbackErrors=@()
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
 throw ('Installation failed; changed files restored: '+$failure+'. Backups retained: '+$backupRoot)
} finally {if(Test-Path -LiteralPath $stagingRoot -PathType Container){Remove-Item -LiteralPath $stagingRoot -Recurse -Force -ErrorAction SilentlyContinue}}
