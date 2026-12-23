[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$WorkspaceRoot)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$WorkspaceRoot=[System.IO.Path]::GetFullPath($WorkspaceRoot)
$runnerPath=Join-Path $WorkspaceRoot 'Launcher\Modules\PipelineRunner\run.ps1'
$calculatorPath=Join-Path $WorkspaceRoot 'Launcher\Engine\CalculationVerifier.py'
$reportRoot=Join-Path $WorkspaceRoot 'Logs\Diagnostics\CalculationClaimExtraction_v1.1.0'
if(-not(Test-Path -LiteralPath $reportRoot -PathType Container)){New-Item -ItemType Directory -Path $reportRoot -Force|Out-Null}
$stamp=Get-Date -Format 'yyyyMMdd_HHmmss_fff'
$reportPath=Join-Path $reportRoot ($stamp+'_CalculationExtraction_Diagnostics.txt')
$checks=New-Object System.Collections.Generic.List[object]
function Add-Check { param([string]$Name,[bool]$Passed,[string]$Detail=''); $script:checks.Add([pscustomobject]@{Name=$Name;Passed=$Passed;Detail=$Detail}) }
try {
    if(-not(Test-Path -LiteralPath $runnerPath -PathType Leaf)){throw 'Pipeline Runner is missing.'}
    if(-not(Test-Path -LiteralPath $calculatorPath -PathType Leaf)){throw 'CalculationVerifier.py is missing.'}
    $runner=Get-Content -LiteralPath $runnerPath -Raw -Encoding UTF8
    $calculator=Get-Content -LiteralPath $calculatorPath -Raw -Encoding UTF8
    Add-Check 'Calculator version 1.1.0' ($calculator.Contains('VERSION = "1.1.0"')) 'Version marker.'
    Add-Check 'verify-extracted command' ($calculator.Contains('"verify-extracted"')) 'Dedicated extraction verification command.'
    Add-Check 'Exact source quotation requirement' ($calculator.Contains('source_quote is not an exact contiguous quotation')) 'Non-source quotations are rejected.'
    Add-Check 'Operand numeric literal grounding' ($calculator.Contains('_source_has_number(operation_quote, operand.get("value"))')) 'Operand values must appear in the exact operation quotation.'
    Add-Check 'Explicit operation-quote unit grounding' ($calculator.Contains('_source_has_unit(operation_quote, str(operand.get("unit", "")))')) 'Operand units must appear in the exact operation quotation.'
    Add-Check 'Operation semantics not overstated' ($calculator.Contains('MODEL_PROPOSED_NOT_INDEPENDENTLY_VERIFIED')) 'Arithmetic is conditional on the extracted relationship.'
    Add-Check 'Tolerance grounding' ($calculator.Contains('tolerance_abs {tolerance_abs!r} is not present') -and $calculator.Contains('tolerance_abs cannot be negative.')) 'A model cannot invent a tolerance to conceal a mismatch or use a negative tolerance.'
    Add-Check 'Claim count hard limit' ($calculator.Contains('more than 32 claims')) 'No silent candidate clipping.'
    Add-Check 'Pipeline CalculationExtraction contract' ($runner.Contains("'CalculationExtraction'")) 'Pipeline can declare an extraction stage.'
    Add-Check 'Extractor must be first stage' ($runner.Contains('must be the first pipeline stage')) 'Arithmetic verification precedes the analysis chain.'
    Add-Check 'Verifier runs after extractor stage' ($runner.Contains('Invoke-LocalAICalculationExtraction -SourceText $inputText')) 'Original input is supplied for provenance validation.'
    Add-Check 'Verified calculations enter downstream prompts' ($runner.Contains('$calculationContext=[string]$extractionResult.Context')) 'Verified/unsupported packet is injected through existing template expansion.'
    Add-Check 'Stage extraction metadata fields' ($runner.Contains('CalculationExtractionStatus=$null;CalculationExtractionJsonPath=$null')) 'Stage checkpoint declares both fields before the extraction stage updates them.'
    Add-Check 'Option 10 invokes calculation diagnostics' ($runner.Contains('Test-CalculationClaimExtraction.ps1')) 'New diagnostic is reachable from the launcher.'

    $pythonExe=$null
    foreach($candidate in @(
        (Join-Path $env:APPDATA 'open-webui\python\python.exe'),
        (Join-Path $env:LOCALAPPDATA 'Programs\Python\Python311\python.exe')
    )){if(Test-Path -LiteralPath $candidate -PathType Leaf){$pythonExe=$candidate;break}}
    if(-not $pythonExe){$command=Get-Command python.exe -ErrorAction SilentlyContinue;if($command){$pythonExe=[string]$command.Source}}
    if($pythonExe){
        $pythonOutput=@(& $pythonExe $calculatorPath 'self-test' 2>&1)
        $pythonExit=$LASTEXITCODE
        Add-Check 'Python deterministic extraction self-test' ($pythonExit -eq 0) (($pythonOutput -join ' ') -replace '\s+',' ')
    }else{
        Add-Check 'Python deterministic extraction self-test' $false 'No Python executable found; configure the existing RAG/embedding Python runtime.'
    }
}catch{Add-Check 'Diagnostic execution' $false $_.Exception.Message}
$pass=@($checks|Where-Object{$_.Passed}).Count
$fail=$checks.Count-$pass
$lines=New-Object System.Collections.Generic.List[string]
$lines.Add('LocalAI Calculation Claim Extraction v1.1.0 diagnostics')
$lines.Add(('Timestamp: '+(Get-Date).ToString('o')))
$lines.Add(('PASS: {0} | FAIL: {1}' -f $pass,$fail))
$lines.Add('')
foreach($check in $checks){$state=if($check.Passed){'PASS'}else{'FAIL'};$lines.Add(('{0}: {1} - {2}' -f $state,$check.Name,$check.Detail))}
$lines.Add('')
$lines.Add('This diagnostic checks source contracts and a local deterministic Python self-test. It does not load a chat model or prove semantic correctness of an LLM-proposed operation.')
[System.IO.File]::WriteAllLines($reportPath,$lines,[System.Text.Encoding]::UTF8)
Write-Host ('Calculation claim extraction diagnostics: PASS {0} | FAIL {1}' -f $pass,$fail)
Write-Host ('Report: '+$reportPath)
if($fail -gt 0){return 1}
return 0
