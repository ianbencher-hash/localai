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

function Assert-Throws {
    param([scriptblock]$Action,[string]$Message)
    $didThrow=$false
    try { & $Action } catch { $didThrow=$true }
    Assert-True $didThrow $Message
}

$root = Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path))
$hgcPath = Join-Path $root 'LocalAI\Launcher\Engine\Coordination\HostGenerationCoordinator.ps1'
$gatewayPath = Join-Path $root 'LocalAI\Launcher\Engine\Coordination\GenerationGateway.ps1'
$coordinationRoot = Join-Path $root 'LocalAI\Launcher\Engine\Coordination'
$phaseBTestRoot = Join-Path $root 'Tests\FirstRC'

$parserFiles = @(
    $hgcPath,
    $gatewayPath,
    (Join-Path $coordinationRoot 'HostProcessorPolicyTransaction.ps1'),
    (Join-Path $coordinationRoot 'ProcessBrokerClient.ps1'),
    (Join-Path $coordinationRoot 'ProcessBrokerHost.ps1'),
    (Join-Path $coordinationRoot 'ProcessBrokerProtocol.ps1'),
    (Join-Path $coordinationRoot 'ProcessFactory.ps1'),
    $MyInvocation.MyCommand.Path,
    (Join-Path $phaseBTestRoot 'Test-HostProcessorPolicyTransaction.ps1'),
    (Join-Path $phaseBTestRoot 'Test-PipelineIntegrationContract.ps1'),
    (Join-Path $phaseBTestRoot 'Test-ProcessBroker.ps1')
)

foreach ($file in $parserFiles) {
    Assert-True (Test-Path -LiteralPath $file -PathType Leaf) ('Required Phase B parser input is missing: ' + $file)
    $tokens=$null;$parseErrors=$null
    [void][System.Management.Automation.Language.Parser]::ParseFile($file,[ref]$tokens,[ref]$parseErrors)
    Assert-True (@($parseErrors).Count -eq 0) ('Parser errors in ' + [System.IO.Path]::GetFileName($file) + ': ' + (($parseErrors | ForEach-Object Message) -join '; '))
}
Write-Host ('P6B_PRESENT_FILE_PARSER_COUNT: ' + $parserFiles.Count)
Write-Host 'P6B_T36_INTEGRATION_HARNESS_PRESENT: False (deferred; absent from the verified remote branch)'

. $hgcPath
. $gatewayPath

$canonicalA = ConvertTo-LocalAIHgcCanonicalJson -Value ([pscustomobject]@{b=2;a=1})
$canonicalB = ConvertTo-LocalAIHgcCanonicalJson -Value ([pscustomobject]@{a=1;b=2})
Assert-True ($canonicalA -eq $canonicalB) 'Canonical JSON must be independent of input property order.'
Assert-True ($canonicalA -eq '{"a":1,"b":2}') 'Canonical JSON must use deterministic ordinal key order.'
Assert-True ((Get-LocalAIHgcSha256Text -Text '') -eq 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855') 'SHA-256 helper must match the standard empty-string digest.'

$validSha256 = '0123456789abcdef' * 4
Assert-True (Test-LocalAIHgcSha256Digest -Digest $validSha256) 'Exactly 64 lowercase hexadecimal characters must be accepted as a canonical SHA-256 digest.'
Assert-True (-not (Test-LocalAIHgcSha256Digest -Digest ('a' * 63))) 'A 63-character digest must be rejected.'
Assert-True (-not (Test-LocalAIHgcSha256Digest -Digest ('a' * 65))) 'A 65-character digest must be rejected.'
Assert-True (-not (Test-LocalAIHgcSha256Digest -Digest ('g' + ('0' * 63)))) 'A 64-character digest containing a non-hex character must be rejected.'
Assert-True (-not (Test-LocalAIHgcSha256Digest -Digest ($validSha256 + "`n"))) 'A digest with a trailing newline must be rejected.'
Assert-True (-not (Test-LocalAIHgcSha256Digest -Digest ($validSha256 + ' '))) 'A digest with trailing whitespace must be rejected.'
Assert-True (-not (Test-LocalAIHgcSha256Digest -Digest $null)) 'A null digest must be rejected.'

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


# Residual R1: exercise the production owner-enrollment/trust validator using
# disposable signed enrollment data. Authenticode and protected ProgramData ACL
# readback are explicit test seams; the production parser, signer-binding,
# certificate, identity, owner, policy-revision and RSA verification logic runs.
function Test-ProductionEnrollmentTrustFixtures {
    $fixtureRoot = Join-Path $env:TEMP ('LocalAI-P6A-TrustFixture-' + [Guid]::NewGuid().ToString('N'))
    $workspace = Join-Path $fixtureRoot 'workspace'
    $trustDirectory = Join-Path $workspace 'Config\Trust'
    $programDataRoot = Join-Path $fixtureRoot 'ProgramData'
    $localAI = Join-Path $programDataRoot 'LocalAI'
    $coordinationEnrollment = Join-Path $localAI 'CoordinationEnrollment'
    $enrollmentDirectory = Join-Path $coordinationEnrollment 'v1'
    $trustPath = Join-Path $trustDirectory 'CoordinationReleaseTrust.psd1'
    $enrollmentPath = Join-Path $enrollmentDirectory 'owner-enrollment.json'
    $originalProgramData = $env:ProgramData
    $cert = $null
    $otherCert = $null
    $privateRsa = $null
    try {
        foreach ($directory in @($trustDirectory,$enrollmentDirectory)) { New-Item -ItemType Directory -Path $directory -Force | Out-Null }
        $env:ProgramData = $programDataRoot
        $current = Get-LocalAIHgcCurrentIdentity
        $provisioningSid = 'S-1-5-32-544'
        if ($current.OwnerSid -eq $provisioningSid) { throw 'The disposable provisioner SID must differ from the current runner SID.' }

        $cert = New-SelfSignedCertificate -Subject 'CN=LocalAI P6A disposable enrollment fixture' -CertStoreLocation 'Cert:\CurrentUser\My' -KeyAlgorithm RSA -KeyLength 3072 -KeySpec Signature -KeyExportPolicy Exportable -HashAlgorithm SHA256 -Provider 'Microsoft Enhanced RSA and AES Cryptographic Provider' -NotAfter (Get-Date).AddDays(2)
        $otherCert = New-SelfSignedCertificate -Subject 'CN=LocalAI P6A mismatched signer fixture' -CertStoreLocation 'Cert:\CurrentUser\My' -KeyAlgorithm RSA -KeyLength 3072 -KeySpec Signature -KeyExportPolicy Exportable -HashAlgorithm SHA256 -Provider 'Microsoft Enhanced RSA and AES Cryptographic Provider' -NotAfter (Get-Date).AddDays(2)
        $privateRsa = [System.Security.Cryptography.RSA]$cert.PrivateKey
        $publicCertificateBase64 = [Convert]::ToBase64String($cert.Export([System.Security.Cryptography.X509Certificates.X509ContentType]::Cert))
        $thumbprint = $cert.Thumbprint.ToUpperInvariant()
        $script:TrustFixturePath = $trustPath
        $script:TrustFixtureCertificate = $cert
        $script:TrustFixtureOtherCertificate = $otherCert
        $script:TrustFixtureSignerMismatch = $false
        $script:TrustFixtureAclFailurePath = ''
        $script:TrustFixtureAclCallCount = 0

        $parentRights = @{$current.OwnerSid=1179809;'S-1-5-18'=2032127;$provisioningSid=2032127}
        $enrollmentDirectoryRights = @{$current.OwnerSid=1179809;'S-1-5-18'=2032127;$provisioningSid=1966563}
        $enrollmentFileRights = @{$current.OwnerSid=1179777;'S-1-5-18'=2032127;$provisioningSid=2032007}
        $script:TrustFixtureAclPolicy = [pscustomobject]@{
            LocalAIParent=[pscustomobject]@{OwnerSid='S-1-5-18';Rights=$parentRights}
            EnrollmentParent=[pscustomobject]@{OwnerSid='S-1-5-18';Rights=$parentRights}
            EnrollmentDirectory=[pscustomobject]@{OwnerSid=$provisioningSid;Rights=$enrollmentDirectoryRights}
            EnrollmentFile=[pscustomobject]@{OwnerSid=$provisioningSid;Rights=$enrollmentFileRights}
        }
        $script:TrustFixtureAclFailureSuffix=''

        # Test seams: CI cannot establish the production Authenticode chain or
        # separately provisioned ProgramData security. The production function
        # and all of its non-OS validation logic remain the code under test.
        function Get-AuthenticodeSignature {
            param([string]$FilePath)
            $signer = $script:TrustFixtureCertificate
            $filePathLower=$FilePath.TrimEnd('\').ToLowerInvariant()
            if ($filePathLower.EndsWith('\config\trust\coordinationreleasetrust.psd1') -and $script:TrustFixtureSignerMismatch) { $signer = $script:TrustFixtureOtherCertificate }
            return [pscustomobject]@{Status='Valid';SignerCertificate=$signer}
        }
        function Test-LocalAIHgcExplicitAcl {
            param([string]$Path,[string]$ExpectedOwnerSid,[hashtable]$ExpectedRights)
            $script:TrustFixtureAclCallCount++
            $pathLower=$Path.TrimEnd('\').ToLowerInvariant()
            if (-not [string]::IsNullOrWhiteSpace([string]$script:TrustFixtureAclFailureSuffix) -and $pathLower.EndsWith([string]$script:TrustFixtureAclFailureSuffix)) { throw ('Injected disposable ACL/policy mismatch: '+$Path) }
            $expected=$null
            if ($pathLower.EndsWith('\programdata\localai\coordinationenrollment\v1\owner-enrollment.json')) { $expected=$script:TrustFixtureAclPolicy.EnrollmentFile }
            elseif ($pathLower.EndsWith('\programdata\localai\coordinationenrollment\v1')) { $expected=$script:TrustFixtureAclPolicy.EnrollmentDirectory }
            elseif ($pathLower.EndsWith('\programdata\localai\coordinationenrollment')) { $expected=$script:TrustFixtureAclPolicy.EnrollmentParent }
            elseif ($pathLower.EndsWith('\programdata\localai')) { $expected=$script:TrustFixtureAclPolicy.LocalAIParent }
            if ($null -eq $expected) { throw ('Unexpected protected ACL path in fixture: '+$Path) }
            if ($ExpectedOwnerSid -ne [string]$expected.OwnerSid -or $ExpectedRights.Count -ne $expected.Rights.Count) { throw ('Protected ACL owner/ACE-count policy mismatch: '+$Path) }
            foreach ($sid in $expected.Rights.Keys) {
                if (-not $ExpectedRights.ContainsKey([string]$sid) -or [Int64]$ExpectedRights[[string]$sid] -ne [Int64]$expected.Rights[[string]$sid]) { throw ('Protected ACL rights policy mismatch for '+$sid+' at '+$Path) }
            }
            return $true
        }

        $trustText = @"
@{
    SchemaVersion = 1
    TrustId = 'LOCALAI_COORDINATION_RELEASE_TRUST'
    PackageSignerThumbprint = '$thumbprint'
    ProvisioningPrincipalSid = '$provisioningSid'
    EnrollmentKeyId = 'P6A-DISPOSABLE-KEY'
    PrincipalPolicyRevision = 7
    EnrollmentPublicCertificateBase64 = '$publicCertificateBase64'
    EnrollmentPublicCertificateThumbprint = '$thumbprint'
}
"@
        [System.IO.File]::WriteAllText($trustPath,$trustText,[System.Text.UTF8Encoding]::new($false))

        function Write-TrustFixtureEnrollment {
            param([hashtable]$Unsigned,[switch]$TamperAfterSigning)
            $canonical=ConvertTo-LocalAIHgcCanonicalJson -Value $Unsigned
            $sha=[System.Security.Cryptography.SHA256]::Create()
            try { $signature=$privateRsa.SignData([System.Text.Encoding]::UTF8.GetBytes($canonical),$sha) } finally { $sha.Dispose() }
            $record=[ordered]@{}
            foreach ($key in $Unsigned.Keys) { $record[$key]=$Unsigned[$key] }
            $record.SignatureBase64=[Convert]::ToBase64String($signature)
            if ($TamperAfterSigning) { $record.TamperMarker='changed-after-signing' }
            [System.IO.File]::WriteAllText($enrollmentPath,(ConvertTo-Json -InputObject ([pscustomobject]$record) -Depth 8),[System.Text.UTF8Encoding]::new($false))
        }
        function New-TrustFixtureUnsignedEnrollment {
            param([string]$OwnerSid)
            return @{
                SchemaVersion=1;CoordinatorName='LocalAI.HostGenerationCoordinator.v1'
                HostId=[string]$current.HostId;OwnerSid=$OwnerSid;ProvisioningPrincipalSid=$provisioningSid
                EnrollmentKeyId='P6A-DISPOSABLE-KEY';PrincipalPolicyRevision=7
                FixtureNonce=[Guid]::NewGuid().ToString('N')
            }
        }

        $unsigned=New-TrustFixtureUnsignedEnrollment -OwnerSid $current.OwnerSid
        Write-TrustFixtureEnrollment -Unsigned $unsigned
        $script:TrustFixtureAclCallCount=0
        $valid=Get-LocalAIHgcEnrollmentTrust -WorkspaceRoot $workspace
        Assert-True ($valid.OwnerSid -eq $current.OwnerSid) 'Production enrollment validator returns the actual current OwnerSid.'
        Assert-True ($valid.ProvisioningPrincipalSid -eq $provisioningSid) 'Production enrollment validator binds the separately provisioned principal SID.'
        Assert-True ($valid.Trust.EnrollmentKeyId -eq 'P6A-DISPOSABLE-KEY') 'Production enrollment validator parses the package-pinned key identity.'
        Assert-True ($script:TrustFixtureAclCallCount -eq 4) 'Production enrollment validator checks all four protected ProgramData path policies.'
        Write-Host 'P6A_TRUST_FIXTURE_VALIDATION: production trust/enrollment parser, signer binding, certificate, host/OwnerSid, policy revision, canonical RSA-SHA256 signature and four ACL-policy calls exercised; Authenticode/ACL OS enforcement are test seams.'

        Remove-Item -LiteralPath $trustPath -Force
        Assert-Throws { Get-LocalAIHgcEnrollmentTrust -WorkspaceRoot $workspace } 'missing package-pinned trust metadata fails closed'
        [System.IO.File]::WriteAllText($trustPath,$trustText,[System.Text.UTF8Encoding]::new($false))

        $tamperedTrust=$trustText.Replace($thumbprint,('A'*40))
        [System.IO.File]::WriteAllText($trustPath,$tamperedTrust,[System.Text.UTF8Encoding]::new($false))
        Assert-Throws { Get-LocalAIHgcEnrollmentTrust -WorkspaceRoot $workspace } 'tampered package signer pin fails closed'
        [System.IO.File]::WriteAllText($trustPath,$trustText,[System.Text.UTF8Encoding]::new($false))
        $script:TrustFixtureSignerMismatch=$true
        Assert-Throws { Get-LocalAIHgcEnrollmentTrust -WorkspaceRoot $workspace } 'coordinator and trust-metadata signer mismatch fails closed'
        $script:TrustFixtureSignerMismatch=$false

        [System.IO.File]::WriteAllText($enrollmentPath,'{ malformed enrollment',[System.Text.UTF8Encoding]::new($false))
        Assert-Throws { Get-LocalAIHgcEnrollmentTrust -WorkspaceRoot $workspace } 'malformed enrollment JSON fails closed'
        $wrongOwner=New-TrustFixtureUnsignedEnrollment -OwnerSid 'S-1-5-18'
        Write-TrustFixtureEnrollment -Unsigned $wrongOwner
        Assert-Throws { Get-LocalAIHgcEnrollmentTrust -WorkspaceRoot $workspace } 'wrong-owner enrollment fails closed'
        $unsigned=New-TrustFixtureUnsignedEnrollment -OwnerSid $current.OwnerSid
        Write-TrustFixtureEnrollment -Unsigned $unsigned -TamperAfterSigning
        Assert-Throws { Get-LocalAIHgcEnrollmentTrust -WorkspaceRoot $workspace } 'post-signature enrollment tampering fails RSA verification'

        Write-TrustFixtureEnrollment -Unsigned $unsigned
        $script:TrustFixtureAclFailureSuffix='\programdata\localai\coordinationenrollment\v1'
        Assert-Throws { Get-LocalAIHgcEnrollmentTrust -WorkspaceRoot $workspace } 'enrollment-directory ACL/policy mismatch fails closed'
    }
    finally {
        $env:ProgramData=$originalProgramData
        if ($null -ne $privateRsa) { $privateRsa.Dispose() }
        foreach ($certificate in @($cert,$otherCert)) {
            if ($null -ne $certificate) {
                try { Remove-Item -LiteralPath ('Cert:\CurrentUser\My\' + $certificate.Thumbprint) -Force -ErrorAction SilentlyContinue } catch { }
                try { $certificate.Dispose() } catch { }
            }
        }
        if (Test-Path -LiteralPath $fixtureRoot) { Remove-Item -LiteralPath $fixtureRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

# Exercise the actual OS ACL reader on a disposable user-owned directory. This
# proves the helper's real Windows owner/DACL readback, not target provisioning.
$aclProbe=Join-Path $env:TEMP ('LocalAI-P6A-AclProbe-'+[Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $aclProbe -Force | Out-Null
try {
    $currentSid=[System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $probeSecurity=New-Object System.Security.AccessControl.DirectorySecurity
    $probeSecurity.SetAccessRuleProtection($true,$false)
    $probeSecurity.SetOwner([System.Security.Principal.SecurityIdentifier]$currentSid)
    $probeSecurity.AddAccessRule([System.Security.AccessControl.FileSystemAccessRule]::new([System.Security.Principal.SecurityIdentifier]$currentSid,[System.Security.AccessControl.FileSystemRights]::FullControl,[System.Security.AccessControl.AccessControlType]::Allow))
    Set-Acl -LiteralPath $aclProbe -AclObject $probeSecurity
    Assert-True (Test-LocalAIHgcExplicitAcl -Path $aclProbe -ExpectedOwnerSid $currentSid -ExpectedRights @{$currentSid=2032127}) 'real disposable Windows owner and protected DACL readback passes'
    $badSecurity=Get-Acl -LiteralPath $aclProbe
    $badSecurity.AddAccessRule([System.Security.AccessControl.FileSystemAccessRule]::new([System.Security.Principal.SecurityIdentifier]'S-1-1-0',[System.Security.AccessControl.FileSystemRights]::ReadAndExecute,[System.Security.AccessControl.AccessControlType]::Allow))
    Set-Acl -LiteralPath $aclProbe -AclObject $badSecurity
    Assert-Throws { Test-LocalAIHgcExplicitAcl -Path $aclProbe -ExpectedOwnerSid $currentSid -ExpectedRights @{$currentSid=2032127} } 'real disposable ACL reader rejects an unapproved extra principal'
}
finally {
    if (Test-Path -LiteralPath $aclProbe) { Remove-Item -LiteralPath $aclProbe -Recurse -Force -ErrorAction SilentlyContinue }
}

Test-ProductionEnrollmentTrustFixtures

# Residual R4: keep the human-readable manifest note tied to the four names
# actually included in the offline preflight payload list.
$workflowPath=Join-Path $root '.github\workflows\test-first-rc-preflight.yml'
$workflowText=Get-Content -LiteralPath $workflowPath -Raw
$namesBlock=[regex]::Match($workflowText,'(?s)\$names\s*=\s*@\((.*?)\)')
$payloadNameCount=0
if ($namesBlock.Success) { $payloadNameCount=[regex]::Matches($namesBlock.Groups[1].Value,"'[^']+'").Count }
$manifestNoteAssignment=[regex]::Match($workflowText,'(?m)^\s*\$manifestNote\s*=\s*''([^'']+)''')
$manifestNoteProperty=[regex]::Match($workflowText,'(?m)^\s*ManifestNote\s*=\s*\$manifestNote\b')
Assert-True ($payloadNameCount -eq 4) 'offline kit workflow declares exactly four payload files'
Assert-True ($manifestNoteAssignment.Success -and $manifestNoteAssignment.Groups[1].Value.Contains('four listed payload files') -and $manifestNoteProperty.Success) 'offline kit manifest note accurately describes four listed payload files and is bound into the manifest'

Write-Host 'FIRST-RC HGC / GATEWAY TESTS PASS' -ForegroundColor Green
Write-Host ('HGC_GATEWAY_ASSERTION_COUNT: ' + $script:AssertionCount)
Write-Host 'Validated parser, canonical identity, origin schema, admission decisions, route policy, write-ahead journal states, provisioned mutex-only contract, process/ACL prohibitions and target no-bypass gate.'
