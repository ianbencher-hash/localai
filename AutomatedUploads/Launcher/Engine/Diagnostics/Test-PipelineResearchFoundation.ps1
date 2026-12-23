[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$WorkspaceRoot)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$reportRoot=Join-Path $WorkspaceRoot 'Logs\Diagnostics\PipelineResearchFoundation_v0.11.0'
if (-not (Test-Path -LiteralPath $reportRoot -PathType Container)) { New-Item -ItemType Directory -Path $reportRoot -Force | Out-Null }
$stamp=Get-Date -Format 'yyyyMMdd_HHmmss_fff'
$reportPath=Join-Path $reportRoot ($stamp+'_ResearchFoundation_Diagnostics.txt')
$checks=New-Object System.Collections.Generic.List[object]
function Add-Check { param([string]$Name,[bool]$Passed,[string]$Detail=''); $checks.Add([pscustomobject]@{Name=$Name;Passed=$Passed;Detail=$Detail}) }
try {
    $engine=Join-Path $WorkspaceRoot 'Launcher\Engine\PipelineEngine.ps1'
    $runner=Join-Path $WorkspaceRoot 'Launcher\Modules\PipelineRunner\run.ps1'
    if (-not (Test-Path -LiteralPath $engine -PathType Leaf) -or -not (Test-Path -LiteralPath $runner -PathType Leaf)) { throw 'Pipeline Engine or Runner is missing.' }
    $engineText=Get-Content -LiteralPath $engine -Raw -Encoding UTF8
    $runnerText=Get-Content -LiteralPath $runner -Raw -Encoding UTF8
    Add-Check 'Retrieved evidence prompt token' ($engineText.Contains("`$sources['retrieved_evidence']=`$RetrievedEvidence")) 'Prompt expansion can insert {{retrieved_evidence}}.'
    Add-Check 'Hybrid retrieval adapter' ($runnerText.Contains('function Invoke-LocalAIRetrieval') -and $runnerText.Contains('hybrid-search')) 'Runner calls the existing BGE-M3/FTS5 hybrid retrieval CLI.'
    Add-Check 'Retrieval index preflight before unload' ($runnerText.Contains('last_run_status:') -and $runnerText.Contains('lexical_index_status:') -and $runnerText.Contains('No model was unloaded')) 'Dense/FTS5 status and BGE files are validated before releasing a managed chat model.'
    Add-Check 'No silent query truncation' ($runnerText.Contains('MaxQueryCharacters') -and $runnerText.Contains('No text was shortened')) 'Long original prompts are rejected for query decomposition instead of silently clipped.'
    Add-Check 'Evidence consumer required' ($runnerText.Contains('retrievalConsumerCount') -and $runnerText.Contains('no stage UserPromptTemplate contains')) 'Retrieval runs only when at least one stage consumes the evidence token.'
    Add-Check 'RAG root containment' ($runnerText.Contains('Get-LocalAIContainedPath') -and $runnerText.Contains('RAG WorkingFolderName') -and $runnerText.Contains('RAG IndexDirectory')) 'RAG working/index paths are constrained below their configured roots.'
    Add-Check 'Managed-runtime safety' ($runnerText.Contains('Get-CurrentRuntime') -and $runnerText.Contains('SafeToManage') -and $runnerText.Contains('Stop-CurrentManagedRuntime -Quiet')) 'Only a verified LocalAI-managed KoboldCpp process can be unloaded for embedding RAM headroom.'
    Add-Check 'Benchmark opt-in' ($runnerText.Contains('Add this run to the comparison benchmark? (Y/N)') -and $runnerText.Contains('function Save-LocalAIBenchmarkCopy')) 'Benchmark archive is an explicit per-run opt-in.'
    Add-Check 'Normal archive independent' ($runnerText.Contains('Benchmark copy failed; ordinary run archive remains saved')) 'Benchmark copy failure does not replace or delete the normal pipeline archive.'
    Add-Check 'Calculation path preserved' ($runnerText.Contains('Invoke-LocalAICalculationPlan') -and $runnerText.Contains('CalculationPlanPath')) 'Existing deterministic calculation preflight remains in the pipeline path.'
    Add-Check 'Reasoning-only handoff preserved' ($engineText.Contains('ReasoningHandoffOnly') -and $runnerText.Contains('ReasoningTraceMissing')) 'Existing reasoning-only handoff guard remains present.'
    Add-Check 'Both diagnostic suites wired to option 10' ($runnerText.Contains('Test-PipelineReliability.ps1') -and $runnerText.Contains('Test-PipelineResearchFoundation.ps1')) 'Option 10 runs both the existing reliability diagnostics and this foundation suite.'
} catch { Add-Check 'Diagnostic execution' $false $_.Exception.Message }
$passed=@($checks | Where-Object {$_.Passed}).Count
$failed=$checks.Count-$passed
$lines=New-Object System.Collections.Generic.List[string]
$lines.Add('LocalAI Pipeline Research Foundation v0.11.0 diagnostics')
$lines.Add(('Generated: {0}' -f (Get-Date).ToString('o')))
$lines.Add(('PASS: {0} | FAIL: {1}' -f $passed,$failed)); $lines.Add('')
foreach ($item in $checks) { $lines.Add(('[{0}] {1}: {2}' -f $(if($item.Passed){'PASS'}else{'FAIL'}),$item.Name,$item.Detail)) }
$lines | Set-Content -LiteralPath $reportPath -Encoding UTF8
Write-Host ('PASS: {0} | FAIL: {1}' -f $passed,$failed) -ForegroundColor $(if($failed -eq 0){'Green'}else{'Red'})
Write-Host ('Report: {0}' -f $reportPath)
$exitCode=if ($failed -gt 0) { 1 } else { 0 }
return $exitCode
