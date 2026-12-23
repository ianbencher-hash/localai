[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$WorkspaceRoot)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$WorkspaceRoot=[System.IO.Path]::GetFullPath($WorkspaceRoot)
$validatorPath=Join-Path $WorkspaceRoot 'Launcher\Engine\PipelineOutputValidator.ps1'
$enginePath=Join-Path $WorkspaceRoot 'Launcher\Engine\PipelineEngine.ps1'
$runnerPath=Join-Path $WorkspaceRoot 'Launcher\Modules\PipelineRunner\run.ps1'
$pipelinePath=Join-Path $WorkspaceRoot 'Config\Pipelines\Kestrel_Shelf_Benchmark_Council_Gemma_Validated.json'
$specialistPath=Join-Path $WorkspaceRoot 'Config\Pipelines\Kestrel_Shelf_Benchmark_Gemma_Phi_Specialists_v0150.json'
$nemTimelinePath=Join-Path $WorkspaceRoot 'Config\Pipelines\Kestrel_Shelf_Benchmark_Gemma_NemotronTimeline_PhiNPC_v0151.json'
$nemDualPath=Join-Path $WorkspaceRoot 'Config\Pipelines\Kestrel_Shelf_Benchmark_Gemma_NemotronDualSpecialists_v0151.json'
$reportRoot=Join-Path $WorkspaceRoot 'Logs\Diagnostics\PipelineOutputContracts_v0.15.1'
if(-not(Test-Path -LiteralPath $reportRoot -PathType Container)){New-Item -ItemType Directory -Path $reportRoot -Force|Out-Null}
$reportPath=Join-Path $reportRoot ((Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_OutputContract_Diagnostics.txt')
$script:checks=@()
function Add-Check {
    param([string]$Name,[bool]$Passed,[string]$Detail='')
    $script:checks+= [pscustomobject]@{Name=$Name;Passed=$Passed;Detail=$Detail}
}
function Invoke-DiagnosticCheck {
    param([string]$Name,[scriptblock]$Test)
    try {
        $result=& $Test
        if ($null -eq $result -or -not [bool]$result.Passed) { Add-Check $Name $false ([string]$result.Detail) }
        else { Add-Check $Name $true ([string]$result.Detail) }
    } catch { Add-Check $Name $false $_.Exception.Message }
}
try {
    foreach($path in @($validatorPath,$enginePath,$runnerPath,$pipelinePath,$specialistPath,$nemTimelinePath,$nemDualPath)){if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw ('Required component missing: '+$path)}}
    if (-not (Get-Command Get-LocalAIPropertyValue -ErrorAction SilentlyContinue)) {
        function Get-LocalAIPropertyValue {
            param([Parameter(Mandatory=$true)]$Object,[Parameter(Mandatory=$true)][string]$Name,$Default=$null)
            if ($null -ne $Object -and $Object.PSObject.Properties.Name -contains $Name) { return $Object.$Name }
            return $Default
        }
    }
    . $validatorPath
    $validator=Get-Content -LiteralPath $validatorPath -Raw -Encoding UTF8
    $engine=Get-Content -LiteralPath $enginePath -Raw -Encoding UTF8
    $runner=Get-Content -LiteralPath $runnerPath -Raw -Encoding UTF8
    $pipeline=Get-Content -LiteralPath $pipelinePath -Raw -Encoding UTF8 | ConvertFrom-Json
    $specialist=Get-Content -LiteralPath $specialistPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $nemTimeline=Get-Content -LiteralPath $nemTimelinePath -Raw -Encoding UTF8 | ConvertFrom-Json
    $nemDual=Get-Content -LiteralPath $nemDualPath -Raw -Encoding UTF8 | ConvertFrom-Json
    Invoke-DiagnosticCheck 'Unicode-aware word counter' { $ok=$validator.Contains('\p{L}') -and $validator.Contains('Get-LocalAIOutputWordCount'); [pscustomobject]@{Passed=$ok;Detail='Counts Unicode letters and numbers, including apostrophe-connected terms.'} }
    $sample=('Leena and Tomas spoke with Miro at 07:40. ' * 60)
    $validSettings=[pscustomobject]@{Enabled=$true;MinWords=450;MaxWords=700;RequiredTerms=@('Leena','Tomas','Miro');StartRegex='(?is)^\s*(?:07:40\s*)?Leena\b';OnFailure='Warn'}
    Invoke-DiagnosticCheck 'Valid word-count contract passes' { $r=Invoke-LocalAIOutputContractValidation -Text $sample -Settings $validSettings -StageId 'test'; [pscustomobject]@{Passed=($r.Status -eq 'PASS' -and $r.WordCount -ge 450 -and $r.WordCount -le 700);Detail=('Status={0}; words={1}.' -f $r.Status,$r.WordCount)} }
    Invoke-DiagnosticCheck 'Short output fails minimum' { $r=Invoke-LocalAIOutputContractValidation -Text 'Leena Tomas Miro.' -Settings $validSettings -StageId 'test-short'; $f=@($r.FailedChecks | Where-Object {$_.Name -eq 'Minimum word count'}); [pscustomobject]@{Passed=($r.Status -eq 'FAIL' -and $f.Count -eq 1);Detail=('Status={0}; words={1}.' -f $r.Status,$r.WordCount)} }
    $longSettings=[pscustomobject]@{Enabled=$true;MinWords=1;MaxWords=20;RequiredTerms=@();StartRegex='';OnFailure='Warn'}
    Invoke-DiagnosticCheck 'Overlong output fails maximum' { $r=Invoke-LocalAIOutputContractValidation -Text $sample -Settings $longSettings -StageId 'test-long'; $f=@($r.FailedChecks | Where-Object {$_.Name -eq 'Maximum word count'}); [pscustomobject]@{Passed=($r.Status -eq 'FAIL' -and $f.Count -eq 1);Detail=('Status={0}; words={1}.' -f $r.Status,$r.WordCount)} }
    $missingSettings=[pscustomobject]@{Enabled=$true;MinWords=1;MaxWords=100;RequiredTerms=@('Leena','Tomas','Miro');StartRegex='';OnFailure='Warn'}
    Invoke-DiagnosticCheck 'Required terms checked' { $r=Invoke-LocalAIOutputContractValidation -Text 'Leena and Tomas.' -Settings $missingSettings -StageId 'test-missing'; $f=@($r.FailedChecks | Where-Object {$_.Name -eq 'Required term: Miro'}); [pscustomobject]@{Passed=($r.Status -eq 'FAIL' -and $f.Count -eq 1);Detail='Missing required NPC name is a deterministic failure.'} }
    Invoke-DiagnosticCheck 'Opening pattern checked' { $r=Invoke-LocalAIOutputContractValidation -Text ('At 07:40 Leena and Tomas spoke with Miro. ' * 60) -Settings $validSettings -StageId 'test-opening'; $f=@($r.FailedChecks | Where-Object {$_.Name -eq 'Opening pattern'}); [pscustomobject]@{Passed=($r.Status -eq 'FAIL' -and $f.Count -eq 1);Detail='Expected Leena-first opening is checked deterministically.'} }
    Invoke-DiagnosticCheck 'Invalid contract rejected' { $bad=$false; try { [void](Assert-LocalAIOutputValidationSettings -Settings ([pscustomobject]@{Enabled=$true;MinWords=2;MaxWords=1;OnFailure='Warn'}) -StageId 'bad') } catch { $bad=$true }; [pscustomobject]@{Passed=$bad;Detail='Min/max inversion is rejected during preflight.'} }
    Invoke-DiagnosticCheck 'Validator returns ordinary arrays' { $r=Invoke-LocalAIOutputContractValidation -Text 'Leena.' -Settings $missingSettings -StageId 'array-test'; [pscustomobject]@{Passed=($r.Checks -is [array] -and $r.FailedChecks -is [array]);Detail=('Checks={0}; FailedChecks={1}.' -f $r.Checks.GetType().FullName,$r.FailedChecks.GetType().FullName)} }
    Invoke-DiagnosticCheck 'Auditor PASS overruled after hard failure' { $short=Invoke-LocalAIOutputContractValidation -Text 'Leena Tomas Miro.' -Settings $validSettings -StageId 'draft'; $gate=Invoke-LocalAIPassGate -OutputText 'PASS' -Settings ([pscustomobject]@{Enabled=$true;UpstreamValidationStages=@('draft');PassRegex='(?im)^\s*PASS\b'}) -ValidationResults @{draft=$short} -StageId 'gate'; [pscustomobject]@{Passed=($gate.OverrideApplied -and $gate.Status -eq 'OVERRIDDEN' -and $gate.EffectiveOutput.Contains('REQUIRED CORRECTIONS'));Detail='Downstream handoff becomes an explicit mechanical correction packet.'} }
    Invoke-DiagnosticCheck 'Template supports validation report bindings' { $ok=$engine.Contains('StageValidationReports') -and $engine.Contains('stage_validation:'); [pscustomobject]@{Passed=$ok;Detail='Validation reports can be injected into later stages.'} }
    Invoke-DiagnosticCheck 'Runner records raw and effective handoffs' { $ok=$runner.Contains('EffectiveHandoffOutput=$effectiveHandoffText') -and $runner.Contains('Invoke-LocalAIPassGate'); [pscustomobject]@{Passed=$ok;Detail='Raw model output remains in Output; an overridden handoff is separately recorded.'} }
    Invoke-DiagnosticCheck 'Runner can stop on final contract failure' { $ok=$runner.Contains('Output contract failed for stage') -and $runner.Contains("'Stop'"); [pscustomobject]@{Passed=$ok;Detail='Final non-compliant output is archived as failed, not presented as completed.'} }
    Invoke-DiagnosticCheck 'Validated Kestrel variant has draft and final gates' { $ok=($pipeline.Stages[2].OutputValidation.Enabled -and $pipeline.Stages[3].PassGate.Enabled -and $pipeline.Stages[4].OutputValidation.Enabled); [pscustomobject]@{Passed=$ok;Detail='Original Gemma control pipeline is left untouched.'} }
    Invoke-DiagnosticCheck 'Gemma handoff expanded' { $n=[int]$pipeline.Stages[4].HandoffTokenLimits.'stage:gemma_kestrel_audit'; [pscustomobject]@{Passed=($n -ge 750);Detail=('Configured allowance={0}.' -f $n)} }
    Invoke-DiagnosticCheck 'Project-wide benchmark mirror' { $ok=$runner.Contains('LocalAI_System_Engineering') -and $runner.Contains('EngineeringJsonPath'); [pscustomobject]@{Passed=$ok;Detail='Opted-in runs retain their dataset copy and are mirrored into the shared engineering benchmark.'} }
    Invoke-DiagnosticCheck 'Phi specialist decomposition pipeline structure' { $ids=@($specialist.Stages | ForEach-Object {$_.Id}); $ok=($specialist.Id -eq 'Kestrel_Shelf_Benchmark_Gemma_Phi_Specialists_v0150' -and $ids -contains 'phi_timeline_specialist' -and $ids -contains 'phi_npc_knowledge_specialist' -and $ids -contains 'gemma_specialist_adjudication' -and $ids.Count -eq 6); [pscustomobject]@{Passed=$ok;Detail=('Stages={0}; Phi timeline and NPC knowledge specialists, Gemma adjudication, writer, auditor and final integrator.' -f $ids.Count)} }
    Invoke-DiagnosticCheck 'Specialist pipeline uses runner-supported schema' { $ok=([int]$specialist.SchemaVersion -eq 1 -and $runner.Contains('SchemaVersion -ne 1')); [pscustomobject]@{Passed=$ok;Detail=('Pipeline SchemaVersion={0}; runner explicitly requires version 1.' -f $specialist.SchemaVersion)} }
    Invoke-DiagnosticCheck 'Runner discovers active pipelines non-recursively' { $ok=$runner.Contains('Get-ChildItem -LiteralPath $pipelineRoot -Filter ''*.json'' -File') -and -not $runner.Contains('Get-ChildItem -LiteralPath $pipelineRoot -Recurse'); [pscustomobject]@{Passed=$ok;Detail='Only top-level pipeline JSON files appear in the selectable menu; archived nested definitions stay hidden.'} }
    Invoke-DiagnosticCheck 'Superseded original Kestrel definitions removed from active menu' { $legacy=@('Kestrel_Shelf_Benchmark_Council.json','Kestrel_Shelf_Benchmark_Council_Gemma.json'); $missing=@($legacy | Where-Object {-not (Test-Path -LiteralPath (Join-Path $WorkspaceRoot ('Config\Pipelines\'+$_)) -PathType Leaf)}); [pscustomobject]@{Passed=($missing.Count -eq 2);Detail=('Superseded active definitions absent: {0}/2.' -f $missing.Count)} }
    Invoke-DiagnosticCheck 'Superseded Kestrel definitions preserved in archive' { $archive=Join-Path $WorkspaceRoot 'Config\Pipelines\Archive\Superseded_Kestrel_Baselines'; $legacy=@('Kestrel_Shelf_Benchmark_Council.json','Kestrel_Shelf_Benchmark_Council_Gemma.json'); $present=@($legacy | Where-Object {Test-Path -LiteralPath (Join-Path $archive $_) -PathType Leaf}); [pscustomobject]@{Passed=($present.Count -eq 2);Detail=('Archived definitions present: {0}/2; benchmark run records are not modified.' -f $present.Count)} }
    Invoke-DiagnosticCheck 'Benchmark pipeline disposition policy installed' { $p=Join-Path $WorkspaceRoot 'Documentation\BENCHMARK_PIPELINE_DISPOSITION_v0.13.2.txt'; $ok=(Test-Path -LiteralPath $p -PathType Leaf); [pscustomobject]@{Passed=$ok;Detail='Pipeline retention decisions and future review criteria are documented.'} }
    Invoke-DiagnosticCheck 'Nemotron timeline variant uses narrow specialist role' { $ok=($nemTimeline.Id -eq 'Kestrel_Shelf_Benchmark_Gemma_NemotronTimeline_PhiNPC_v0151' -and $nemTimeline.Stages.Count -eq 6 -and $nemTimeline.Stages[0].ModelProfileId -eq 'Nemotron-3-Nano-4B' -and $nemTimeline.Stages[1].ModelProfileId -eq 'Phi-4-mini-instruct'); [pscustomobject]@{Passed=$ok;Detail='Nemotron replaces only the chronology specialist; Phi NPC extraction and downstream stages are retained.'} }
    Invoke-DiagnosticCheck 'Nemotron dual-specialist variant uses same task contracts' { $ok=($nemDual.Stages.Count -eq 6 -and $nemDual.Stages[0].ModelProfileId -eq 'Nemotron-3-Nano-4B' -and $nemDual.Stages[1].ModelProfileId -eq 'Nemotron-3-Nano-4B' -and $nemDual.Stages[0].OutputValidation.MinWords -eq $nemTimeline.Stages[0].OutputValidation.MinWords); [pscustomobject]@{Passed=$ok;Detail='Nemotron handles both separate narrow extraction tasks; same adjudication and literary chain follows.'} }
    Invoke-DiagnosticCheck 'Nemotron variants share the exact benchmark workload' { $ok=($nemTimeline.DefaultInputFile -eq $specialist.DefaultInputFile -and $nemDual.DefaultInputFile -eq $specialist.DefaultInputFile -and $nemTimeline.CalculationPlanPath -eq $specialist.CalculationPlanPath -and $nemDual.CalculationPlanPath -eq $specialist.CalculationPlanPath -and $nemTimeline.BenchmarkLogging.DatasetName -eq $specialist.BenchmarkLogging.DatasetName -and $nemDual.BenchmarkLogging.DatasetName -eq $specialist.BenchmarkLogging.DatasetName); [pscustomobject]@{Passed=$ok;Detail='Input, calculation plan and Kestrel_Model_Comparison dataset are held constant.'} }
    Invoke-DiagnosticCheck 'Recovery Council avoids same-model DeepSeek self-diagnosis' { $rp=Join-Path $WorkspaceRoot 'Config\Pipelines\Pipeline_Error_Review_Council.json'; $rc=Get-Content -LiteralPath $rp -Raw -Encoding UTF8 | ConvertFrom-Json; $st=@($rc.Stages); $ok=($st.Count -eq 1 -and $st[0].Id -eq 'phi_failure_diagnosis' -and $st[0].ModelProfileId -eq 'Phi-4-mini-instruct' -and -not (Get-LocalAIPropertyValue -Object $st[0] -Name 'ReasoningHandoffOnly' -Default $false) -and $st[0].MaxTokens -le 600); [pscustomobject]@{Passed=$ok;Detail='Recovery uses one bounded Phi diagnostic, not the DeepSeek model that may have caused the failure.'} }
    Invoke-DiagnosticCheck 'Failed DeepSeek specialist baseline archived' { $p=Join-Path $WorkspaceRoot 'Config\Pipelines\Archive\Failed_Specialist_Experiments\Kestrel_Shelf_Benchmark_Gemma_Specialist_Decomposition_v0131.json'; $ok=Test-Path -LiteralPath $p -PathType Leaf; [pscustomobject]@{Passed=$ok;Detail='Failed baseline definition preserved outside the active menu; historical run JSON remains untouched.'} }
    Invoke-DiagnosticCheck 'Specialist pipeline retains output gates' { $ok=($specialist.Stages[3].OutputValidation.Enabled -and $specialist.Stages[4].PassGate.Enabled -and $specialist.Stages[5].OutputValidation.Enabled); [pscustomobject]@{Passed=$ok;Detail='Draft validation, mechanical auditor gate and final validation are enabled.'} }
} catch { Add-Check 'Diagnostic setup' $false $_.Exception.Message }
$passCount=@($script:checks | Where-Object {$_.Passed}).Count
$failCount=$script:checks.Count-$passCount
$lines=@()
$lines+='LocalAI Pipeline Output Contracts v0.15.1 diagnostics'
$lines+=('Timestamp: '+(Get-Date).ToString('o'))
$lines+=('PASS: {0} | FAIL: {1}' -f $passCount,$failCount)
$lines+=''
foreach($check in $script:checks){$state=if($check.Passed){'PASS'}else{'FAIL'};$lines+=('{0}: {1} - {2}' -f $state,$check.Name,$check.Detail)}
$lines+='' 
$lines+='These checks exercise deterministic validation functions and static integration contracts. They do not generate text, load a model, verify Windows PowerShell parser/runtime compatibility, or prove that a model will follow its prompt.'
[System.IO.File]::WriteAllLines($reportPath,$lines,[System.Text.Encoding]::UTF8)
Write-Host ('Pipeline output-contract diagnostics: PASS {0} | FAIL {1}' -f $passCount,$failCount)
Write-Host ('Report: '+$reportPath)
if($failCount -gt 0){return 1}
return 0
