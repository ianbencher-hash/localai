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
$providerPath = Join-Path $root 'LocalAI\Launcher\Engine\Coordination\HostProcessorPolicyTransaction.ps1'
$gatewayPath = Join-Path $root 'LocalAI\Launcher\Engine\Coordination\GenerationGateway.ps1'
$enginePath = Join-Path $root 'LocalAI\Launcher\Engine\PipelineEngine.ps1'
$runnerPath = Join-Path $root 'LocalAI\Launcher\Modules\PipelineRunner\run.ps1'
$campaignPath = Join-Path $root 'LocalAI\Launcher\Engine\Benchmarks\ExecutionCampaignEngine.ps1'
$qwenLifecyclePath = Join-Path $root 'LocalAI\Launcher\Modules\Qwen35Inference\RustingStrataLifecycle.ps1'
$standalonePath = Join-Path $root 'LocalAI\Launcher\Modules\StandaloneBenchmarks\run.ps1'
$brokerPath = Join-Path $root 'LocalAI\Launcher\Engine\Coordination\ProcessBroker.ps1'

$sourcePaths = @($hgcPath,$providerPath,$gatewayPath,$enginePath,$runnerPath,$campaignPath,$qwenLifecyclePath,$standalonePath)
foreach ($path in $sourcePaths) {
    Assert-True (Test-Path -LiteralPath $path -PathType Leaf) ('Required source missing: ' + $path)
    $tokens=$null;$parseErrors=$null
    [void][System.Management.Automation.Language.Parser]::ParseFile($path,[ref]$tokens,[ref]$parseErrors)
    Assert-True ($parseErrors.Count -eq 0) ('Windows PowerShell 5.1 parser errors in ' + $path + ': ' + (($parseErrors | ForEach-Object Message) -join '; '))
}

$hgcText = Get-Content -LiteralPath $hgcPath -Raw
$providerText = Get-Content -LiteralPath $providerPath -Raw
$gatewayText = Get-Content -LiteralPath $gatewayPath -Raw
$engineText = Get-Content -LiteralPath $enginePath -Raw
$runnerText = Get-Content -LiteralPath $runnerPath -Raw
$campaignText = Get-Content -LiteralPath $campaignPath -Raw
$qwenText = Get-Content -LiteralPath $qwenLifecyclePath -Raw
$standaloneText = Get-Content -LiteralPath $standalonePath -Raw

. $hgcPath

$beginIndex = $hgcText.IndexOf('function Begin-LocalAIBenchmarkSession',[System.StringComparison]::Ordinal)
$enrollmentIndex = -1
$mutexOpenIndex = -1
$mutexWaitIndex = -1
$policyStartIndex = -1
if ($beginIndex -ge 0) {
    $enrollmentIndex = $hgcText.IndexOf('Get-LocalAIHgcEnrollmentTrust',$beginIndex,[System.StringComparison]::Ordinal)
    $mutexOpenIndex = $hgcText.IndexOf('Open-LocalAIHgcVerifiedMutex',$beginIndex,[System.StringComparison]::Ordinal)
    $mutexWaitIndex = $hgcText.IndexOf('$ownsMutex=$mutex.WaitOne(0)',$beginIndex,[System.StringComparison]::Ordinal)
    $policyStartIndex = $hgcText.IndexOf('$begin=Start-LocalAIHostProcessorPolicyTransaction',$beginIndex,[System.StringComparison]::Ordinal)
}
Assert-True (($beginIndex -ge 0) -and ($enrollmentIndex -gt $beginIndex) -and ($mutexOpenIndex -gt $enrollmentIndex) -and ($mutexWaitIndex -gt $mutexOpenIndex) -and ($policyStartIndex -gt $mutexWaitIndex)) 'Benchmark-session admission must verify enrolled OwnerSid and acquire the host-wide mutex before starting the P6-A policy transaction.'

$providerStartIndex = $providerText.IndexOf('function Start-LocalAIHostProcessorPolicyTransaction',[System.StringComparison]::Ordinal)
$providerBaselineReadIndex = -1
if ($providerStartIndex -ge 0) {
    $providerBaselineReadIndex = $providerText.IndexOf('$scheme=Get-LocalAIHgcPowerActiveScheme',$providerStartIndex,[System.StringComparison]::Ordinal)
}
Assert-True (($providerStartIndex -ge 0) -and ($providerBaselineReadIndex -gt $providerStartIndex) -and $providerText.Contains('PowerGetActiveScheme') -and $providerText.Contains('PowerReadACValueIndex') -and $providerText.Contains('PowerReadDCValueIndex')) 'The P6-A provider must perform its active-scheme and AC/DC baseline reads through the policy transaction after HGC ownership is acquired.'
Assert-True ($providerText.Contains('GenerationPermitIssued=$false;GenerationPermitted=$false;P6BRequired=$true')) 'The P6-A journal must record no generation permit and retain the P6-B requirement.'
Assert-True ($providerText.Contains('GenerationPermitted=$false;P6BRequired=$true;Released=$false')) 'A P6-A BenchmarkSession lease must remain policy-only and explicitly require P6-B.'
Assert-True ($providerText -notmatch '(?im)GenerationPermitted\s*=\s*\$true') 'The P6-A provider must not grant a generation permit.'
Assert-True ($providerText.Contains('P6-A BenchmarkSession is policy ownership only. P6-B ProcessBroker dispatch authorization is absent; benchmark generation is denied.')) 'The HGC benchmark lease owner guard must continue to deny generation until P6-B is accepted.'
$gatewayBenchmarkGuardIndex = $gatewayText.IndexOf('Assert-LocalAIHgcBenchmarkLeaseOwnerThread -Lease $BenchmarkSessionLease',[System.StringComparison]::Ordinal)
$gatewayBenchmarkDispatchIndex = $gatewayText.IndexOf('Start-LocalAIHgcBenchmarkHttpDispatch -SessionLease $lease',[System.StringComparison]::Ordinal)
Assert-True ($gatewayBenchmarkGuardIndex -ge 0 -and $gatewayBenchmarkDispatchIndex -gt $gatewayBenchmarkGuardIndex) 'Gateway must enforce the P6-B generation-denial guard before entering benchmark HTTP dispatch.'
Assert-True (-not $hgcText.Contains('P6-A host-wide processor transaction provider is not yet implemented')) 'The superseded P6-A-unimplemented stub must not remain in the HGC contract.'

Assert-True (-not (Test-Path -LiteralPath $brokerPath -PathType Leaf)) 'This revision must report the current Broker implementation gap, not silently claim P6-B is present.'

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


# Phase B boundary: ProcessBroker is an internal HGC primitive and is not
# connected to any runtime, PipelineRunner or generation route in this phase.
$phaseBRoot=Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$brokerProtocol=Get-Content -LiteralPath (Join-Path $phaseBRoot 'LocalAI\Launcher\Engine\Coordination\ProcessBrokerProtocol.ps1') -Raw
$brokerFactory=Get-Content -LiteralPath (Join-Path $phaseBRoot 'LocalAI\Launcher\Engine\Coordination\ProcessFactory.ps1') -Raw
$brokerHost=Get-Content -LiteralPath (Join-Path $phaseBRoot 'LocalAI\Launcher\Engine\Coordination\ProcessBrokerHost.ps1') -Raw
$brokerClient=Get-Content -LiteralPath (Join-Path $phaseBRoot 'LocalAI\Launcher\Engine\Coordination\ProcessBrokerClient.ps1') -Raw
$brokerHgc=Get-Content -LiteralPath (Join-Path $phaseBRoot 'LocalAI\Launcher\Engine\Coordination\HostGenerationCoordinator.ps1') -Raw
Assert-True ($brokerHost.Contains('DeterministicNoInference')) 'Phase B Broker host is constrained to deterministic no-inference workloads.'
Assert-True ($brokerHost.Contains('FixtureId')) 'Phase B Broker requires a fixed workload fixture identity.'
Assert-True (-not $brokerHost.Contains('GenerationPermitIssued=$true')) 'Phase B Broker cannot issue a generation permit.'
Assert-True ($brokerHost.Contains('ResumeAuthorizationValidated')) 'Phase B Broker requires durable HGC one-use resume authorization.'
Assert-True ($brokerHost.Contains('function Update-Terminal') -and $brokerHost.Contains('TerminalDurable=$true') -and $brokerHost.Contains('JobActiveProcessCount=0') -and $brokerHost.Contains('StdoutSha256') -and $brokerHost.Contains('StderrSha256')) 'Phase B Broker durably commits exact child exit, Job emptiness and both output spool hashes.'
Assert-True (-not $brokerClient.Contains('ProcessFactory.ps1')) 'HGC-side Broker client never imports the private native ProcessFactory.'
Assert-True (-not $brokerClient.Contains('CreateProcessW')) 'HGC-side Broker client has no native process-creation entry point.'
Assert-True (-not $brokerProtocol.Contains('CreateProcessW')) 'Typed Broker protocol exposes no process-creation method.'
Assert-True ($brokerFactory.Contains('CREATE_SUSPENDED')) 'Private ProcessFactory creates suspended processes.'
Assert-True ($brokerFactory.Contains('PROC_THREAD_ATTRIBUTE_JOB_LIST')) 'Private ProcessFactory attaches the Job at creation time.'
Assert-True ($brokerFactory.Contains('KILL_ON_JOB_CLOSE')) 'Private ProcessFactory verifies Job kill-on-close.'
$observerQueryMaskDeclared = [regex]::IsMatch($brokerFactory,'(?m)\bprivate\s+const\s+uint\s+PROCESS_QUERY_LIMITED_INFORMATION\s*=\s*0x0*1000\b')
Assert-True $observerQueryMaskDeclared 'ProcessFactory declares PROCESS_QUERY_LIMITED_INFORMATION as 0x1000.'
$observerSynchronizeMaskDeclared = [regex]::IsMatch($brokerFactory,'(?m)\bprivate\s+const\s+uint\s+SYNCHRONIZE\s*=\s*0x0*100000\b')
Assert-True $observerSynchronizeMaskDeclared 'ProcessFactory declares SYNCHRONIZE as 0x00100000.'
$observerRightsPassedToDuplicate = [regex]::IsMatch($brokerFactory,'(?s)\buint\s+rights\s*=\s*(?:SYNCHRONIZE\s*\|\s*PROCESS_QUERY_LIMITED_INFORMATION|PROCESS_QUERY_LIMITED_INFORMATION\s*\|\s*SYNCHRONIZE)\s*;\s*if\s*\(\s*!\s*DuplicateHandle\s*\(\s*GetCurrentProcess\s*\(\s*\)\s*,\s*sourceProcessHandle\s*,\s*target\.DangerousGetHandle\s*\(\s*\)\s*,\s*out\s+remote\s*,\s*rights\s*,')
Assert-True $observerRightsPassedToDuplicate 'DuplicateHandle desired access is the bitwise OR of the two named observer-rights constants.'
Assert-True ($brokerHgc.Contains('ProcessWorkloadInProgress')) 'HGC journals ProcessBroker work in a distinct host-lane state.'
Assert-True ($brokerHgc.Contains('GenerationPermitted=$false')) 'HGC Broker fixture path explicitly retains no generation permit.'
Assert-True ($brokerHgc.Contains('GenerationPermitIssued=$false')) 'HGC Broker fixture path explicitly records no permit issuance.'
$noBrokerRuntimePaths=@(
 'LocalAI\Launcher\Engine\PipelineEngine.ps1',
 'LocalAI\Launcher\Modules\PipelineRunner\run.ps1',
 'LocalAI\Launcher\Engine\Coordination\GenerationGateway.ps1',
 'LocalAI\Launcher\Modules\Qwen35Inference\RustingStrataLifecycle.ps1',
 'LocalAI\Launcher\Modules\StandaloneBenchmarks\run.ps1'
)
foreach($relativePath in $noBrokerRuntimePaths){
    $absolutePath=Join-Path $phaseBRoot $relativePath
    $runtimeSource=Get-Content -LiteralPath $absolutePath -Raw
    Assert-True (-not $runtimeSource.Contains('ProcessBrokerClient.ps1')) ('No production runtime route imports ProcessBrokerClient: '+$relativePath)
    Assert-True (-not $runtimeSource.Contains('ProcessBrokerHost.ps1')) ('No production runtime route launches ProcessBrokerHost: '+$relativePath)
    Assert-True (-not $runtimeSource.Contains('ProcessFactory.ps1')) ('No production runtime route imports ProcessFactory: '+$relativePath)
    Assert-True (-not $runtimeSource.Contains('Invoke-LocalAIHgcNoInferenceBrokerFixtureInternal')) ('No production runtime route calls the test-only Broker fixture: '+$relativePath)
}
$brokerIntegrationTest=Get-Content -LiteralPath (Join-Path $PSScriptRoot 'Test-ProcessBrokerIntegration.ps1') -Raw
Assert-True ($brokerIntegrationTest.Contains('Invoke-T36BrokerCrashPoint -Point $point')) 'T36 integration harness executes the Broker crash-point matrix.'
Assert-True ($brokerIntegrationTest.Contains('Invoke-T36HgcLossPoint -Point 10')) 'T36 integration harness covers pre-send HGC loss.'
Assert-True ($brokerIntegrationTest.Contains('Invoke-T36HgcLossPoint -Point 16 -SecondRestart')) 'T36 integration harness covers a second HGC restart.'

Write-Host 'FIRST-RC PIPELINERUNNER / GENERATION-ROUTE CONTRACT TESTS PASS' -ForegroundColor Green
Write-Host ('PIPELINE_INTEGRATION_ASSERTION_COUNT: ' + $script:AssertionCount)
Write-Host 'Validated PS5.1 parsing, P6-A enrolled-owner and mutex-before-policy ordering, policy-only/no-generation lease fields, common Gateway routing, parent/stage identity, benchmark Broker fail-closed ordering, and Qwen3.6 direct-smoke suppression. No target, runtime, process, campaign, power API or Open WebUI operation was performed.'
