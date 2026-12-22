[CmdletBinding()]
param([switch]$PreflightOnly)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$workspaceRoot=[System.IO.Path]::GetFullPath($PSScriptRoot)
$payloadRoot=Join-Path $workspaceRoot 'UpdatePayload'
$manifestPath=Join-Path $payloadRoot 'UpdateManifest.json'
$existingReliabilityDiagnostic=Join-Path $workspaceRoot 'Launcher\Engine\Diagnostics\Test-PipelineReliability.ps1'
if (-not (Test-Path -LiteralPath $existingReliabilityDiagnostic -PathType Leaf)) { throw ('Required existing Pipeline Reliability diagnostic is missing: {0}. Install the v0.10.2.5 Kestrel/Pipeline Reliability update first.' -f $existingReliabilityDiagnostic) }
$required=@(
 'Launcher\Engine\PipelineEngine.ps1',
 'Launcher\Modules\PipelineRunner\run.ps1',
 'Launcher\Engine\Diagnostics\Test-PipelineResearchFoundation.ps1',
 'Documentation\PIPELINE_RESEARCH_FOUNDATION_v0.11.0.txt'
)
if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) { throw 'UpdateManifest.json is missing.' }
$manifest=Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ([int]$manifest.SchemaVersion -ne 1) { throw 'Unsupported manifest schema.' }
if (@($required | Select-Object -Unique).Count -ne $required.Count) { throw 'Installer allowlist contains duplicates.' }
$items=@($manifest.Files)
if ($items.Count -ne $required.Count) { throw ('Manifest count mismatch: expected {0}; found {1}.' -f $required.Count,$items.Count) }
$allow=@{}; foreach($p in $required){$allow[$p.ToLowerInvariant()]=$true}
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
foreach($p in $required){if(@($items | Where-Object {([string]$_.Path).Replace('/','\') -ieq $p}).Count -ne 1){throw ('Manifest entry missing or duplicated: '+$p)}}
$engineText=Get-Content -LiteralPath (Join-Path $payloadRoot 'Launcher\Engine\PipelineEngine.ps1') -Raw -Encoding UTF8
$runnerText=Get-Content -LiteralPath (Join-Path $payloadRoot 'Launcher\Modules\PipelineRunner\run.ps1') -Raw -Encoding UTF8
foreach($marker in @("`$sources['retrieved_evidence']=`$RetrievedEvidence")){if(-not $engineText.Contains($marker)){throw ('Engine marker missing: '+$marker)}}
foreach($marker in @('function Invoke-LocalAIRetrieval','function Save-LocalAIBenchmarkCopy','Add this run to the comparison benchmark? (Y/N)','Get-LocalAIContainedPath','ReasoningTraceMissing','CalculationPlanPath','MaxQueryCharacters','retrievalConsumerCount','lexical_index_status:')){if(-not $runnerText.Contains($marker)){throw ('Runner marker missing: '+$marker)}}
# Ensure existing project engine contracts remain present.
if($runnerText.Contains('if ($null -ne $InputTextOverride)')){throw 'Defective InputTextOverride null comparison detected.'}
$diag=Join-Path $payloadRoot 'Launcher\Engine\Diagnostics\Test-PipelineResearchFoundation.ps1'
$diagText=Get-Content -LiteralPath $diag -Raw -Encoding UTF8
foreach($marker in @('Hybrid retrieval adapter','Retrieval index preflight before unload','No silent query truncation','Evidence consumer required','RAG root containment','Managed-runtime safety','Benchmark opt-in','Normal archive independent','Calculation path preserved','Both diagnostic suites wired to option 10')){if(-not $diagText.Contains($marker)){throw ('Diagnostic marker missing: '+$marker)}}
Write-Host ('Preflight passed: {0} payload files; manifest hashes; retrieval, benchmark and legacy pipeline contracts.' -f $required.Count) -ForegroundColor Green
if($PreflightOnly){Write-Host 'Preflight-only mode: no files were copied or replaced.' -ForegroundColor Yellow; exit 0}
$stamp=Get-Date -Format 'yyyyMMdd_HHmmss_fff'
$stagingRoot=Join-Path $workspaceRoot ('Temp\InstallerStaging\PipelineResearchFoundation_v0.11.0_'+$stamp)
$backupRoot=Join-Path $workspaceRoot ('Backups\PipelineResearchFoundation_v0.11.0\'+$stamp)
New-Item -ItemType Directory -Path $stagingRoot -Force | Out-Null
$existing=@{}; $touched=New-Object System.Collections.Generic.List[string]
try{
 foreach($item in $items){$relative=([string]$item.Path).Replace('/','\');$source=Join-Path $payloadRoot $relative;$staged=Join-Path $stagingRoot $relative;$dir=Split-Path -Parent $staged;if(-not(Test-Path -LiteralPath $dir -PathType Container)){New-Item -ItemType Directory -Path $dir -Force|Out-Null};Copy-Item -LiteralPath $source -Destination $staged -Force;if((Get-FileHash -LiteralPath $staged -Algorithm SHA256).Hash.ToLowerInvariant() -ne ([string]$item.Sha256).ToLowerInvariant()){throw ('Staged file hash mismatch: '+$relative)}}
 foreach($relative in $required){$dest=Join-Path $workspaceRoot $relative;$existing[$relative]=Test-Path -LiteralPath $dest -PathType Leaf;if($existing[$relative]){$backup=Join-Path $backupRoot $relative;$dir=Split-Path -Parent $backup;if(-not(Test-Path -LiteralPath $dir -PathType Container)){New-Item -ItemType Directory -Path $dir -Force|Out-Null};Copy-Item -LiteralPath $dest -Destination $backup -Force;if((Get-FileHash -LiteralPath $dest -Algorithm SHA256).Hash -ne (Get-FileHash -LiteralPath $backup -Algorithm SHA256).Hash){throw ('Backup hash mismatch: '+$relative)}}}
 foreach($relative in $required){$staged=Join-Path $stagingRoot $relative;$dest=Join-Path $workspaceRoot $relative;$dir=Split-Path -Parent $dest;if(-not(Test-Path -LiteralPath $dir -PathType Container)){New-Item -ItemType Directory -Path $dir -Force|Out-Null};$tmp=Join-Path $dir ([System.IO.Path]::GetRandomFileName()+'.localai_install.tmp');$touched.Add($relative);try{Copy-Item -LiteralPath $staged -Destination $tmp -Force;$h1=(Get-FileHash -LiteralPath $staged -Algorithm SHA256).Hash;$h2=(Get-FileHash -LiteralPath $tmp -Algorithm SHA256).Hash;if($h1 -ne $h2){throw ('Install staging hash mismatch: '+$relative)};Move-Item -LiteralPath $tmp -Destination $dest -Force;if((Get-FileHash -LiteralPath $dest -Algorithm SHA256).Hash -ne $h1){throw ('Installed hash mismatch: '+$relative)}}finally{if(Test-Path -LiteralPath $tmp -PathType Leaf){Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue}};Write-Host ('Installed and verified: '+$relative) -ForegroundColor Green}
 Write-Host 'Pipeline Research Foundation v0.11.0 installation completed.' -ForegroundColor Green
 Write-Host ('Backup: '+$backupRoot)
 Write-Host 'Restart LocalAI, then run Pipeline Runner option 10.'
}catch{
 $failure=$_.Exception.Message;$rollbackErrors=New-Object System.Collections.Generic.List[string]
 for($i=$touched.Count-1;$i -ge 0;$i--){$relative=$touched[$i];$dest=Join-Path $workspaceRoot $relative;try{if($existing[$relative]){$backup=Join-Path $backupRoot $relative;$dir=Split-Path -Parent $dest;$tmp=Join-Path $dir ([System.IO.Path]::GetRandomFileName()+'.localai_restore.tmp');try{Copy-Item -LiteralPath $backup -Destination $tmp -Force;if((Get-FileHash -LiteralPath $backup -Algorithm SHA256).Hash -ne (Get-FileHash -LiteralPath $tmp -Algorithm SHA256).Hash){throw 'Rollback staging hash mismatch.'};Move-Item -LiteralPath $tmp -Destination $dest -Force;if((Get-FileHash -LiteralPath $dest -Algorithm SHA256).Hash -ne (Get-FileHash -LiteralPath $backup -Algorithm SHA256).Hash){throw 'Rollback destination hash mismatch.'}}finally{if(Test-Path -LiteralPath $tmp -PathType Leaf){Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue}}}elseif(Test-Path -LiteralPath $dest -PathType Leaf){Remove-Item -LiteralPath $dest -Force}}catch{$rollbackErrors.Add(($relative+': '+$_.Exception.Message))}}
 if($rollbackErrors.Count -gt 0){throw ('Installation failed: '+$failure+'. Rollback incomplete: '+($rollbackErrors -join '; ')+'. Backups: '+$backupRoot)}
 throw ('Installation failed; all touched destinations were restored or removed: '+$failure+'. Backups retained: '+$backupRoot)
}finally{if(Test-Path -LiteralPath $stagingRoot -PathType Container){Remove-Item -LiteralPath $stagingRoot -Recurse -Force -ErrorAction SilentlyContinue}}
