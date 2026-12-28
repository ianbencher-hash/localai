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

foreach ($file in @($hgcPath,$gatewayPath)) {
    Assert-True (Test-Path -LiteralPath $file -PathType Leaf) ('Required source file missing: ' + $file)
    $tokens=$null;$parseErrors=$null
    [void][System.Management.Automation.Language.Parser]::ParseFile($file,[ref]$tokens,[ref]$parseErrors)
    Assert-True ($parseErrors.Count -eq 0) ('Parser errors in ' + [System.IO.Path]::GetFileName($file) + ': ' + (($parseErrors | ForEach-Object Message) -join '; '))
}

. $hgcPath
. $gatewayPath

$canonicalA = ConvertTo-LocalAIHgcCanonicalJson -Value ([pscustomobject]@{b=2;a=1})
$canonicalB = ConvertTo-LocalAIHgcCanonicalJson -Value ([pscustomobject]@{a=1;b=2})
Assert-True ($canonicalA -eq $canonicalB) 'Canonical JSON must be independent of input property order.'
Assert-True ($canonicalA -eq '{"a":1,"b":2}') 'Canonical JSON must use deterministic ordinal key order.'
Assert-True ((Get-LocalAIHgcSha256Text -Text '') -eq 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855') 'SHA-256 helper must match the standard empty-string digest.'

$validWorkflowOrigin = [pscustomobject]@{
    OriginKind='WorkflowStage'
    RequestId='request-1'
    WorkspaceId='workspace-1'
    WorkflowRunId='run-1'
    StageId='stage-1'
}
$originResult = Test-LocalAIHgcOrigin -Origin $validWorkflowOrigin -PayloadSha256 ('a'*64)
Assert-True $originResult.Valid 'Valid workflow-stage origin with immutable payload hash must pass.'
$invalidWorkflowOrigin = [pscustomobject]@{
    OriginKind='WorkflowStage'
    RequestId='request-2'
    WorkspaceId='workspace-1'
    WorkflowRunId='run-1'
}
$invalidResult = Test-LocalAIHgcOrigin -Origin $invalidWorkflowOrigin -PayloadSha256 'not-a-hash'
Assert-True (-not $invalidResult.Valid) 'Missing stage identity and invalid payload hash must fail closed.'
Assert-True (@($invalidResult.Errors | Where-Object { $_ -eq 'OriginFieldMissing:StageId' }).Count -eq 1) 'Missing workflow stage must be identified precisely.'

$r = Get-LocalAIHgcAdmissionResolution -CoordinatorState 'Unverified' -OriginKind 'InteractiveRequest'
Assert-True ($r.Status -eq 'CoordinatorUnavailable' -and -not $r.MayDispatch) 'Unsigned/unprovisioned coordinator must not dispatch.'
$r = Get-LocalAIHgcAdmissionResolution -CoordinatorState 'Verified' -OriginKind 'InteractiveRequest' -MutexAcquired:$false
Assert-True ($r.Status -eq 'Busy' -and -not $r.MayDispatch) 'Occupied host mutex must return Busy before dispatch.'
$r = Get-LocalAIHgcAdmissionResolution -CoordinatorState 'Verified' -OriginKind 'InteractiveRequest' -JournalReadable:$false
Assert-True ($r.Status -eq 'Blocked' -and -not $r.MayDispatch) 'Unreadable journal must block admission.'
$r = Get-LocalAIHgcAdmissionResolution -CoordinatorState 'Verified' -OriginKind 'InteractiveRequest' -ActiveJournalState 'OutcomeUnknown'
Assert-True ($r.Status -eq 'BlockedUnresolved' -and -not $r.MayDispatch) 'OutcomeUnknown journal must block host reuse.'
$r = Get-LocalAIHgcAdmissionResolution -CoordinatorState 'Verified' -OriginKind 'DeterministicNoInference'
Assert-True ($r.Status -eq 'NoInference' -and -not $r.MayDispatch) 'Deterministic no-inference work must not dispatch a model.'
$r = Get-LocalAIHgcAdmissionResolution -CoordinatorState 'Verified' -OriginKind 'BenchmarkCampaign' -PolicyVerified:$false
Assert-True ($r.Status -eq 'Blocked' -and -not $r.MayDispatch) 'Benchmark origin without verified P6-A policy must remain blocked.'
$r = Get-LocalAIHgcAdmissionResolution -CoordinatorState 'Verified' -OriginKind 'BenchmarkCampaign' -PolicyVerified:$true
Assert-True ($r.Status -eq 'Admitted' -and $r.MayDispatch) 'Benchmark origin may pass the pure policy resolver only when policy is verified.'
$r = Get-LocalAIHgcAdmissionResolution -CoordinatorState 'Verified' -OriginKind 'WorkflowStage'
Assert-True ($r.Status -eq 'Admitted' -and $r.MayDispatch) 'Eligible workflow stage may pass the pure policy resolver.'

Assert-True (Test-LocalAIGatewayRoutePolicy -RuntimeId 'KoboldCpp' -Route '/v1/chat/completions') 'KoboldCpp chat route must be allowlisted.'
Assert-True (Test-LocalAIGatewayRoutePolicy -RuntimeId 'KoboldCpp' -Route '/api/v1/generate') 'KoboldCpp native generation route must be allowlisted.'
Assert-True (Test-LocalAIGatewayRoutePolicy -RuntimeId 'RustingStrata-1.8.9-Vulkan' -Route '/v1/chat/completions') 'RustingStrata chat route must be allowlisted.'
Assert-True (-not (Test-LocalAIGatewayRoutePolicy -RuntimeId 'RustingStrata-1.8.9-Vulkan' -Route '/api/v1/generate')) 'KoboldCpp-only generation route must not be accepted for RustingStrata.'
Assert-True (-not (Test-LocalAIGatewayRoutePolicy -RuntimeId 'UnknownRuntime' -Route '/v1/chat/completions')) 'Unknown runtime must be rejected.'
Assert-True (-not (Test-LocalAIGatewayRoutePolicy -RuntimeId 'KoboldCpp' -Route 'http://example.invalid/v1/chat/completions')) 'Absolute/external routes must be rejected.'

$hgcText = Get-Content -LiteralPath $hgcPath -Raw
$gatewayText = Get-Content -LiteralPath $gatewayPath -Raw
Assert-True ($hgcText.Contains("Global\LocalAI.HostGenerationCoordinator.v1")) 'HGC must use the host-global named mutex identity.'
Assert-True ($hgcText.Contains("[System.Threading.Mutex]::OpenExisting")) 'Runtime must open only the pre-provisioned HGC mutex.'
Assert-True (-not $hgcText.Contains("[System.Threading.Mutex]::new")) 'Runtime must not self-create or self-own the provisioning-controlled mutex.'
Assert-True ($hgcText.Contains('LeaseAcquisitionPreparing')) 'Lease acquisition must persist a blocking prepare state before append event.'
Assert-True ($hgcText.Contains('DispatchPreparing')) 'Dispatch intent must be write-ahead persisted before append event.'
Assert-True ($hgcText.Contains('BytesCommitPreparing')) 'Request-body commit intent must be write-ahead persisted.'
Assert-True ($hgcText.Contains("Outcome='OutcomeUnknown'")) 'Ambiguous terminal outcome must remain unresolved.'
Assert-True ($hgcText.Contains('same attempt DispatchId')) 'HGC completion must bind to the same dispatch identity.'
Assert-True (-not $hgcText.Contains('Start-Process')) 'HGC must not create runtime or worker processes.'
Assert-True (-not $hgcText.Contains('Stop-Process')) 'HGC must not kill runtime or worker processes.'
Assert-True (-not $hgcText.Contains('Set-Acl')) 'HGC runtime path must not provision/repair ACLs.'
Assert-True ($gatewayText.Contains('Test-LocalAIGatewayNoBypassGate')) 'Gateway must require target-verified no-bypass evidence.'
Assert-True ($gatewayText.Contains("State -ne 'TargetVerified'")) 'Gateway must reject unverified target enforcement.'
Assert-True ($gatewayText.Contains('$webRequest.AllowAutoRedirect = $false')) 'Gateway must prohibit HTTP redirects.'
Assert-True ($gatewayText.Contains('$webRequest.Proxy = $null')) 'Gateway must not use an HTTP proxy.'
Assert-True ($gatewayText.Contains("'127.0.0.1'")) 'Gateway must bind transport to loopback only.'
Assert-True ($gatewayText.Contains('Runtime listener OwnerSid')) 'Gateway must verify runtime OwnerSid.'
Assert-True ($gatewayText.Contains('ListenerSessionId')) 'Gateway must record the listener session identity.'
Assert-True (-not $gatewayText.Contains('Invoke-RestMethod')) 'Gateway transport must not use implicit PowerShell HTTP retries/redirect behavior.'
Assert-True (-not $gatewayText.Contains('Start-Process')) 'Gateway must not launch a runtime or worker.'
Assert-True (-not $gatewayText.Contains('Stop-Process')) 'Gateway must not terminate processes.'
Assert-True (-not $gatewayText.Contains('Retry')) 'Gateway must not automatically retry ambiguous dispatches.'

Write-Host 'FIRST-RC HGC / GATEWAY TESTS PASS' -ForegroundColor Green
Write-Host ('HGC_GATEWAY_ASSERTION_COUNT: ' + $script:AssertionCount)
Write-Host 'Validated parser, canonical identity, origin schema, admission decisions, route policy, write-ahead journal states, provisioned mutex-only contract, process/ACL prohibitions and target no-bypass gate.'
