# Nightly batch revision regression checks (Windows PowerShell 5.1)
# Run:
# powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Test-NightlyBatchRevision.ps1 -WorkspaceRoot C:\LocalAI
[CmdletBinding()]
param([string]$WorkspaceRoot = 'C:\LocalAI')
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$script:Pass = 0
$script:Fail = 0

function Assert-True {
    param([bool]$Condition,[string]$Message)
    if ($Condition) {
        $script:Pass++
        Write-Host ('PASS  ' + $Message) -ForegroundColor Green
    } else {
        $script:Fail++
        Write-Host ('FAIL  ' + $Message) -ForegroundColor Red
    }
}
function Get-TestAssignments {
    param($Registry,[string]$ModelId)
    $matches = @($Registry.Models | Where-Object { [string]$_.ModelId -eq $ModelId })
    if ($matches.Count -ne 1) { throw ('Registry model missing or ambiguous: ' + $ModelId) }
    return @($matches[0].Assignments)
}

$runPath = Join-Path $WorkspaceRoot 'Launcher\Modules\StandaloneBenchmarks\run.ps1'
$nightPath = Join-Path $WorkspaceRoot 'Launcher\Engine\Benchmarks\NightlyQualification.ps1'
$policyPath = Join-Path $WorkspaceRoot 'Launcher\Engine\Benchmarks\StandaloneBatchDisposition.ps1'
$planPath = Join-Path $WorkspaceRoot 'Config\Benchmarks\Standalone\NightlyExperimentPlan.json'
$registryPath = Join-Path $WorkspaceRoot 'Config\Benchmarks\Standalone\Registry.json'
$modulePath = Join-Path $WorkspaceRoot 'Launcher\Modules\StandaloneBenchmarks\module.json'
$requiredPaths = @($runPath,$nightPath,$policyPath,$planPath,$registryPath,$modulePath)
foreach ($path in $requiredPaths) {
    Assert-True (Test-Path -LiteralPath $path -PathType Leaf) ('Required revision file exists: ' + $path)
}
if ($script:Fail -gt 0) { throw 'Required revision files are missing; remaining tests were not run.' }

# Parser validation is syntax-only. It does not execute the runtime or alter the queue.
foreach ($path in @($runPath,$nightPath,$policyPath)) {
    $tokens = $null
    $parseErrors = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile($path,[ref]$tokens,[ref]$parseErrors)
    Assert-True (@($parseErrors).Count -eq 0) ('Windows PowerShell parser accepts ' + (Split-Path -Leaf $path))
}

. $policyPath

# Non-critical outcome classifications must never interrupt independent jobs.
$continueKinds = @(
    'Truncated',
    'Empty',
    'MalformedOutput',
    'RawFormatNoncompliant',
    'SchemaFailed',
    'PossibleRepeatedLoop',
    'SemanticFailure',
    'TaskFailure',
    'ClassificationMismatch',
    'NotReached',
    'NotReached_ClassificationMismatch'
)
foreach ($kind in $continueKinds) {
    $decision = Get-StandaloneBatchDisposition -InferenceCompleted $true -RuntimeIdentityStable $true -RunEvidencePersisted $true -QualificationIndexPersisted $true -ResultClassification $kind
    Assert-True ($decision.Disposition -eq 'Continue') ('Non-critical result continues batch: ' + $kind)
}

# Infrastructure/evidence/identity failures must interrupt the batch.
$criticalCases = @(
    @{Name='model/API load failure';Inference=$false;Stable=$true;RunSaved=$true;IndexSaved=$true;Critical=''},
    @{Name='runtime identity change';Inference=$true;Stable=$false;RunSaved=$true;IndexSaved=$true;Critical=''},
    @{Name='run evidence write failure';Inference=$true;Stable=$true;RunSaved=$false;IndexSaved=$true;Critical=''},
    @{Name='qualification index failure';Inference=$true;Stable=$true;RunSaved=$true;IndexSaved=$false;Critical=''},
    @{Name='unclassified runtime exception';Inference=$false;Stable=$false;RunSaved=$false;IndexSaved=$false;Critical='unknown exception'},
    @{Name='unknown result classification';Inference=$true;Stable=$true;RunSaved=$true;IndexSaved=$true;Critical='';Classification='UnknownUnexpectedValue'}
)
foreach ($item in $criticalCases) {
    $classification = 'Unclassified'
    if ($item.ContainsKey('Classification') -and -not [string]::IsNullOrWhiteSpace([string]$item['Classification'])) { $classification=[string]$item['Classification'] }
    $decision = Get-StandaloneBatchDisposition -InferenceCompleted $item.Inference -RuntimeIdentityStable $item.Stable -RunEvidencePersisted $item.RunSaved -QualificationIndexPersisted $item.IndexSaved -CriticalError $item.Critical -ResultClassification $classification
    Assert-True ($decision.Disposition -eq 'Interrupt') ('Critical condition interrupts: ' + $item.Name)
}

$registry = Get-Content -LiteralPath $registryPath -Raw -Encoding UTF8 | ConvertFrom-Json
$expectedAllowances = @{
    'Phi-4-mini-instruct' = 2048
    'Nemotron-3-Nano-4B' = 2048
    'Gemma-4-26B-A4B' = 2048
    'DeepSeek-R1-Distill-Llama-8B-Uncensored' = 3072
    'L3-8B-Stheno-v3.2' = 2048
}
Assert-True (@($registry.Models).Count -eq 5) 'Five model packs remain in registry'
foreach ($model in $registry.Models) {
    $modelId = [string]$model.ModelId
    $hasExpected = $expectedAllowances.ContainsKey($modelId) -and [int]$model.OutputTokenAllowance -eq [int]$expectedAllowances[$modelId]
    Assert-True $hasExpected ('Exactly one expected model-level cap: ' + $modelId)
}
Assert-True (@($registry.Models | Where-Object { $_.ModelId -like 'DeepSeek-*' -and $_.EvaluationMode -eq 'ReasoningTraceOnly' }).Count -eq 1) 'DeepSeek is marked trace-only in registry'
Assert-True (@($registry.Models | Where-Object { $_.ModelId -like 'DeepSeek-*' -and $_.NightlyParticipation -eq 'DedicatedResultsBatchOnly' }).Count -eq 1) 'DeepSeek is excluded from ordinary nightly participation'

$module = Get-Content -LiteralPath $modulePath -Raw -Encoding UTF8 | ConvertFrom-Json
Assert-True ([string]$module.Version -eq '0.17.0') 'Workbench module version is bumped to 0.17.0'
Assert-True (@($module.RequiredPaths | Where-Object { $_ -match 'NightlyExperimentPlan.json|NightlyQualification.ps1|StandaloneBatchDisposition.ps1' }).Count -eq 3) 'Module manifest registers all new nightly dependencies'
$plan = Get-Content -LiteralPath $planPath -Raw -Encoding UTF8 | ConvertFrom-Json
Assert-True ([int]$plan.TargetRunCount -eq 80) 'Ordinary nightly target is exactly 80 jobs'
Assert-True (-not [string]::IsNullOrWhiteSpace([string]$plan.DisplayName)) 'Nightly plan declares its queue display name'
Assert-True (@($plan.ModelConditions).Count -eq 4) 'Ordinary nightly contains four model-condition definitions'
Assert-True (@($plan.RequiredModelIds).Count -eq 4) 'Four standard models are required'
Assert-True (@($plan.LaunchConditions).Count -eq 5) 'Five launch conditions are retained'
Assert-True (-not [bool]$plan.AllowFallbackPadding) 'Fallback filler repeats are disabled'
Assert-True ([string]$plan.SupersedesPlanHash -eq '50fc9a74c2bbff2d4c926950921a7ec9d3708b286f34286da6d7c2608b9066d7') 'Only the original 100-job PlanHash is approved for supersession'
Assert-True ([bool]$plan.ArchiveSupersededPlanAfterVerification) 'Superseded queue must be archived and verified before replacement'
Assert-True ([bool]$plan.ContinueAfterNotReachedClassification) 'Not Reached classifier outcomes are explicitly non-fatal'
Assert-True (@($plan.ModelConditions | Where-Object { $_.ModelId -like 'DeepSeek-*' }).Count -eq 0) 'DeepSeek has no ordinary nightly cells'
Assert-True ([string]$plan.DeepSeekPolicy.EvaluationMode -eq 'ReasoningTraceOnly') 'Dedicated DeepSeek evaluation is reasoning-trace-only'
Assert-True ([int]$plan.DeepSeekPolicy.RequestedOutputTokenAllowance -eq 3072) 'Dedicated DeepSeek allowance is 3072'
Assert-True ([string]$plan.DeepSeekPolicy.DedicatedResultsBatchRunId -eq 'BM-DEEPSEEK-TRACE-001') 'Dedicated DeepSeek task is reserved for the next results batch'

$totalJobs = 0
foreach ($definition in $plan.ModelConditions) {
    $assignments = @(Get-TestAssignments -Registry $registry -ModelId ([string]$definition.ModelId))
    Assert-True ($assignments.Count -eq 4) ('Four assigned scenes for ' + $definition.ModelId)
    foreach ($sceneId in $assignments) {
        $totalJobs += @($plan.LaunchConditions).Count
    }
}
# Windows PowerShell 5.1 reads no-BOM scripts through the active ANSI code page.
# The repaired .ps1 outputs must carry a UTF-8 BOM, and this test enforces it.
foreach ($scriptPath in @($nightPath,[string]$PSCommandPath)) {
    $scriptBytes = [System.IO.File]::ReadAllBytes($scriptPath)
    $hasUtf8Bom = $scriptBytes.Length -ge 3 -and $scriptBytes[0] -eq 0xEF -and $scriptBytes[1] -eq 0xBB -and $scriptBytes[2] -eq 0xBF
    Assert-True $hasUtf8Bom ('PowerShell 5.1 script is UTF-8 with BOM: ' + (Split-Path -Leaf $scriptPath))
}

# Validate both explicit sampler definitions for every ordinary nightly model.
foreach ($definition in $plan.ModelConditions) {
    foreach ($specKey in @('SpeculativeA','SpeculativeB')) {
        $spec = $definition.$specKey
        $parameterNames = @()
        if ($null -ne $spec -and $null -ne $spec.Parameters) {
            $parameterNames = @($spec.Parameters.PSObject.Properties | ForEach-Object { [string]$_.Name })
        }
        $allowedParameters = @('temperature','top_p','top_k','min_p','rep_pen','rep_pen_range','presence_penalty','frequency_penalty')
        $validParameters = ($parameterNames.Count -gt 0) -and (@($parameterNames | Where-Object { $allowedParameters -notcontains $_ }).Count -eq 0)
        Assert-True $validParameters ('Explicit supported sampler parameters exist: {0}/{1}' -f [string]$definition.ModelId,[string]$spec.PresetId)
        Assert-True (-not [string]::IsNullOrWhiteSpace([string]$spec.Name)) ('Speculative preset has a display name: ' + [string]$spec.PresetId)
        Assert-True (-not [string]::IsNullOrWhiteSpace([string]$spec.Provenance)) ('Speculative preset provenance is recorded: ' + [string]$spec.PresetId)
        foreach ($parameter in @($spec.Parameters.PSObject.Properties)) {
            $numeric = 0.0
            $isNumeric = $null -ne $parameter.Value -and [double]::TryParse([string]$parameter.Value,[ref]$numeric) -and -not [double]::IsNaN($numeric) -and -not [double]::IsInfinity($numeric)
            Assert-True $isNumeric ('Numeric sampler value: {0}/{1}/{2}' -f [string]$definition.ModelId,[string]$spec.PresetId,[string]$parameter.Name)
        }
    }
}
Assert-True ($totalJobs -eq 80) 'Four models × four scenes × five conditions equals 80 jobs'

$runnerText = Get-Content -LiteralPath $runPath -Raw -Encoding UTF8
$nightlyText = Get-Content -LiteralPath $nightPath -Raw -Encoding UTF8
Assert-True ($runnerText.Contains('QueueWaitSeconds=$queueWaitSeconds')) 'Run records declare and capture queue-wait seconds'
Assert-True ($nightlyText.Contains("QueueWaitSeconds=(Get-NightlyObjectValue -Object `$RunRecord -Name 'QueueWaitSeconds' -Default `$null)")) 'Qualification index tolerates legacy run records without queue-wait metadata'
Assert-True ($nightlyText.Contains("Id='qualification_index_contract'")) 'Nightly preflight checks the post-run qualification-index source contract'
Assert-True ($runnerText.Contains('-MaxTokens $requestedMaxTokens')) 'Inference uses the resolved model-level cap'
Assert-True ($runnerText.Contains('if ($outcome.InterruptBatch)')) 'Queue stops only for explicit critical disposition'
Assert-True ($runnerText.Contains('Result failed but batch continues')) 'Ordinary failed results are explicitly logged as continuing'
Assert-True ($runnerText.Contains('ReasoningText=[string]$result.ReasoningText') -or $runnerText.Contains('$run.ReasoningText=[string]$result.ReasoningText')) 'Automatically extracted reasoning text is retained'
Assert-True ($runnerText.Contains('NotApplicable_ReasoningTraceOnly')) 'DeepSeek final-answer scoring is disabled in trace-only mode'
Assert-True ($runnerText.Contains('$runEvidencePersisted')) 'Run evidence existence and non-empty readback are checked before disposition'
Assert-True ($runnerText.Contains('Queue result checkpoint failed')) 'Queue checkpoint errors trigger interruption'
Assert-True ($nightlyText.Contains('OutputTokenAllowance=$_.OutputTokenAllowance')) 'Model allowance is included in the PlanHash cell descriptor'
Assert-True ($nightlyText.Contains('-RequestedMaxTokens ([int]$pack.OutputTokenAllowance)')) 'Preflight checks the model-level allowance'
Assert-True ($nightlyText.Contains('if ($plan.RunCount -ne 80)')) 'Queue builder enforces exact 80-job target'
Assert-True ($nightlyText.Contains('missing its explicit Parameters object')) 'Missing speculative sampler data fails with model/preset identity'
Assert-True ($nightlyText.Contains('Per-model diagnostics:')) 'Queue builder reports every model exclusion reason'
Assert-True ($nightlyText.Contains('Superseded queue archive SHA-256 does not match')) 'Queue replacement verifies the archived source hash'
Assert-True ($nightlyText.Contains('$allowFallbackPadding -and')) 'Queue builder only pads when explicitly allowed'

Write-Host ''
Write-Host ('Revision checks: PASS {0}; FAIL {1}.' -f $script:Pass,$script:Fail) -ForegroundColor Cyan
if ($script:Fail -gt 0) { exit 1 }
exit 0
