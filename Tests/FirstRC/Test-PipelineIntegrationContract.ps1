[CmdletBinding()]
param()

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$script:AssertionCount = 0

function Assert-True {
    param([bool]$Condition,[string]$Message)
    $script:AssertionCount++
    if (-not $Condition) { throw ('ASSERTION FAILED: ' + $Message) }
}

$root = Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path))
$hgcPath = Join-Path $root 'LocalAI\Launcher\Engine\Coordination\HostGenerationCoordinator.ps1'
$gatewayPath = Join-Path $root 'LocalAI\Launcher\Engine\Coordination\GenerationGateway.ps1'
$enginePath = Join-Path $root 'LocalAI\Launcher\Engine\PipelineEngine.ps1'
$runnerPath = Join-Path $root 'LocalAI\Launcher\Modules\PipelineRunner\run.ps1'
$campaignPath = Join-Path $root 'LocalAI\Launcher\Engine\Benchmarks\ExecutionCampaignEngine.ps1'
$qwenLifecyclePath = Join-Path $root 'LocalAI\Launcher\Modules\Qwen35Inference\RustingStrataLifecycle.ps1'
$standalonePath = Join-Path $root 'LocalAI\Launcher\Modules\StandaloneBenchmarks\run.ps1'
$brokerPath = Join-Path $root 'LocalAI\Launcher\Engine\Coordination\ProcessBroker.ps1'

$sourcePaths = @($hgcPath,$gatewayPath,$enginePath,$runnerPath,$campaignPath,$qwenLifecyclePath,$standalonePath)
foreach ($path in $sourcePaths) {
    Assert-True (Test-Path -LiteralPath $path -PathType Leaf) ('Required source missing: ' + $path)
    $tokens=$null;$parseErrors=$null
    [void][System.Management.Automation.Language.Parser]::ParseFile($path,[ref]$tokens,[ref]$parseErrors)
    Assert-True ($parseErrors.Count -eq 0) ('Windows PowerShell 5.1 parser errors in ' + $path + ': ' + (($parseErrors | ForEach-Object Message) -join '; '))
}

$hgcText = Get-Content -LiteralPath $hgcPath -Raw
$gatewayText = Get-Content -LiteralPath $gatewayPath -Raw
$engineText = Get-Content -LiteralPath $enginePath -Raw
$runnerText = Get-Content -LiteralPath $runnerPath -Raw
$campaignText = Get-Content -LiteralPath $campaignPath -Raw
$qwenText = Get-Content -LiteralPath $qwenLifecyclePath -Raw
$standaloneText = Get-Content -LiteralPath $standalonePath -Raw

. $hgcPath

$beginIndex = $hgcText.IndexOf('function Begin-LocalAIBenchmarkSession',[System.StringComparison]::Ordinal)
$enrollmentIndex = $hgcText.IndexOf('Get-LocalAIHgcEnrollmentTrust',$beginIndex,[System.StringComparison]::Ordinal)
$powerReadIndex = $hgcText.IndexOf('PowerGetActiveScheme',$beginIndex,[System.StringComparison]::Ordinal)
$brokerGuard = $hgcText.IndexOf('P6-A host-wide processor transaction provider is not yet implemented',$beginIndex,[System.StringComparison]::Ordinal)
Assert-True ($beginIndex -ge 0 -and $brokerGuard -gt $beginIndex) 'Benchmark session must fail closed while P6-A is not implemented.'
Assert-True ($enrollmentIndex -lt 0 -and $powerReadIndex -lt 0) 'The blocked benchmark stub must not access OwnerSid enrollment or power-policy APIs.'

$beginIndex = $hgcText.IndexOf('function Begin-LocalAIBenchmarkSession',[System.StringComparison]::Ordinal)
$brokerGuardIndex = $hgcText.IndexOf('$null -eq $script:LocalAIHgcBrokerClient',$beginIndex,[System.StringComparison]::Ordinal)
$enrollmentIndex = $hgcText.IndexOf('Get-LocalAIHgcEnrollmentTrust',$beginIndex,[System.StringComparison]::Ordinal)
$powerReadIndex = $hgcText.IndexOf('Get-LocalAIHgcPowerActiveScheme',$beginIndex,[System.StringComparison]::Ordinal)
Assert-True ($beginIndex -ge 0 -and $brokerGuardIndex -gt $beginIndex) 'Benchmark session must contain an explicit Broker-initialization guard.'
Assert-True ($enrollmentIndex -gt $brokerGuardIndex -and $powerReadIndex -gt $brokerGuardIndex) 'Missing Broker must block before enrollment/power-policy access.'
Assert-True (-not (Test-Path -LiteralPath $brokerPath -PathType Leaf)) 'This revision must report the current Broker implementation gap, not silently claim P6-B is present.'
Assert-True ($hgcText.Contains('ProcessBroker custody is not initialized')) 'HGC must expose the exact fail-closed P6-B blocker.'
Assert-True ($hgcText.Contains('RestoreSuppressedReason')) 'Unresolved generation/process custody must suppress processor-policy restoration.'

Assert-True ($engineText.Contains('. $hgcPath') -and $engineText.Contains('. $gatewayPath')) 'PipelineEngine must load the common HGC/Gateway boundary.'
Assert-True ($engineText.Contains('Invoke-LocalAIGenerationThroughGateway')) 'PipelineEngine chat completion must use the common Gateway.'
Assert-True ($engineText.Contains("'/v1/chat/completions'")) 'PipelineEngine must use the allowlisted chat-completions route.'
$directGenerationPost = '(?im)Invoke-RestMethod\s+-Uri[^\r\n]*(?:/v1/chat/completions|/chat/completions|/v1/messages[\x27\x22]|/api/v1/generate(?:[\x27\x22/]))'
Assert-True ($engineText -notmatch $directGenerationPost) 'PipelineEngine must not contain a direct generation HTTP POST.'
Assert-True ($campaignText -notmatch $directGenerationPost) 'ExecutionCampaignEngine must not contain a direct generation HTTP POST.'

Assert-True ($runnerText.Contains("OriginKind='InteractiveRequest'")) 'PipelineRunner single-request path must declare an interactive origin.'
Assert-True ($runnerText.Contains('OriginKind=$(if($NonInteractiveBenchmarkRun){''BenchmarkCampaign''}else{''WorkflowStage''})')) 'PipelineRunner stage calls must distinguish benchmark and workflow origins.'
Assert-True ($runnerText.Contains('ParentOperationId=[string]$record.RunId')) 'PipelineRunner must correlate each stage to its parent operation.'
Assert-True ($runnerText.Contains('StageId=[string]$stage.Id')) 'PipelineRunner must bind the actual stage identity.'
Assert-True ($runnerText.Contains('StageSequence=[int]$stageIndex')) 'PipelineRunner must preserve stage order.'
Assert-True ($runnerText.Contains('-WorkspaceRoot $WorkspaceRoot -Origin $requestOrigin')) 'Every PipelineRunner product generation call must pass explicit workspace and HGC origin.'
Assert-True ($runnerText.Contains('BenchmarkSessionLease=$null')) 'PipelineRunner must expose the bounded benchmark-session lease contract.'
Assert-True ($runnerText.Contains('requires a live HGC BenchmarkSession lease')) 'Benchmark stage entry without a lease must fail closed.'
Assert-True ($runnerText.Contains('Legacy standalone PipelineRunner benchmark campaigns are not a first-RC generation ingress')) 'Legacy Standalone Workbench campaign execution must remain unavailable in protected First-RC mode.'

Assert-True ($campaignText.Contains('function Begin-ECBenchmarkSession')) 'ExecutionCampaignEngine must use an explicit outer benchmark-session wrapper.'
Assert-True ($campaignText.Contains('ProcessBroker.ps1')) 'ExecutionCampaignEngine must check for the same-session ProcessBroker.'
Assert-True ($campaignText.Contains('P6-B same-session ProcessBroker implementation is not present')) 'ExecutionCampaignEngine must fail before runtime/policy/generation when Broker is missing.'
Assert-True ($campaignText.Contains("RuntimeId 'KoboldCpp'")) 'Legacy campaign HTTP generation must explicitly identify the KoboldCpp runtime.'
Assert-True ($campaignText.Contains("RuntimeId 'RustingStrata-1.8.9-Vulkan'")) 'Qwen campaign HTTP generation must explicitly identify the RustingStrata runtime.'
Assert-True ($campaignText.Contains('Complete-ECBenchmarkSession -Lease $benchmarkLease')) 'Each migrated benchmark phase must finalize through the outer HGC session.'

$smokeMarker = $qwenText.IndexOf("throw 'Fresh Qwen3.6 smoke generation is disabled")
$smokePost = $qwenText.IndexOf("Invoke-RestMethod -Uri 'http://127.0.0.1:8081/v1/chat/completions'")
Assert-True ($smokeMarker -ge 0 -and $smokePost -gt $smokeMarker) 'Fresh Qwen3.6 smoke inference must fail closed before its legacy direct HTTP call; only the accepted historical record can be reused.'
Assert-True ($standaloneText.Contains('Legacy StandaloneBenchmarks is unavailable in First-RC protected mode')) 'Legacy StandaloneBenchmarks must fail before accessing its registry, queue, runtime or direct generation path.'
$standaloneGuard=$standaloneText.IndexOf('Legacy StandaloneBenchmarks is unavailable in First-RC protected mode')
$standaloneGeneration=$standaloneText.IndexOf('Invoke-LocalAIChatCompletion')
Assert-True ($standaloneGuard -ge 0 -and $standaloneGeneration -gt $standaloneGuard) 'Standalone benchmark generation must be protected-off ahead of the legacy direct call.'


Write-Host 'FIRST-RC PIPELINERUNNER / GENERATION-ROUTE CONTRACT TESTS PASS' -ForegroundColor Green
Write-Host ('PIPELINE_INTEGRATION_ASSERTION_COUNT: ' + $script:AssertionCount)
Write-Host 'Validated PS5.1 parser, common Gateway routing, parent/stage identity, P6-A pure policy rules, benchmark Broker fail-closed ordering, and Qwen3.6 direct-smoke suppression. No target, runtime, process, campaign, power API or Open WebUI operation was performed.'
