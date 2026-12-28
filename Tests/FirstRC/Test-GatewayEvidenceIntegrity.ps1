[CmdletBinding()]
param()

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$script:AssertionCount = 0
$root = Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path))
$gatewayPath = Join-Path $root 'LocalAI\Launcher\Engine\Coordination\GenerationGateway.ps1'
$tokens=$null;$parseErrors=$null
[void][System.Management.Automation.Language.Parser]::ParseFile($gatewayPath,[ref]$tokens,[ref]$parseErrors)
if ($parseErrors.Count -gt 0) { throw ('Gateway parser errors: ' + (($parseErrors | ForEach-Object Message) -join '; ')) }
. $gatewayPath

function Assert-True {
    param([bool]$Condition,[string]$Message)
    $script:AssertionCount++
    if (-not $Condition) { throw ('ASSERTION FAILED: ' + $Message) }
}

function Assert-Rejected {
    param([scriptblock]$Action,[string]$Message)
    $rejected = $false
    try { & $Action | Out-Null } catch { $rejected = $true }
    Assert-True $rejected $Message
}

function Write-NoBomJson {
    param([string]$Path,$Value)
    $encoding = [System.Text.UTF8Encoding]::new($false)
    $json = ConvertTo-Json -InputObject $Value -Depth 10 -Compress
    [System.IO.File]::WriteAllText($Path,$json,$encoding)
}

$workspace = Join-Path $env:TEMP ('LocalAI_GatewayEvidence_' + [Guid]::NewGuid().ToString('N'))
$evidenceRoot = Join-Path $workspace 'Evidence\NoBypass'
New-Item -ItemType Directory -Path $evidenceRoot -Force | Out-Null
$now = [DateTimeOffset]::UtcNow
$testedAt = $now.AddMinutes(-3).ToString("yyyy-MM-dd'T'HH:mm:ss'Z'",[System.Globalization.CultureInfo]::InvariantCulture)
$verifiedAt = $now.AddMinutes(-1)
$runtimeBuilds = @{
    KoboldCpp = '6943814a54ffdbf7b28d9097882cce866bbca237c35598ba91881932bf2234ac'
    'RustingStrata-1.8.9-Vulkan' = 'a5947afc4747dee51e3dd86ab2dfbcb212ec3aba84a6e8c799a03814d6ae38a6'
}
$gatewayCommit = 'a' * 40
$gatewayHash = (Get-FileHash -LiteralPath $gatewayPath -Algorithm SHA256).Hash.ToLowerInvariant()
$positive = [ordered]@{
    SchemaVersion=1; EvidenceId='evidence-positive-1'; RunId='run-positive-1'
    EvidenceType='GatewayPositiveRoutesAccepted'; Outcome='PASS'; PolicyRevision='wfp-r1'
    WindowsBuild='22631'; GatewayCommitSha=$gatewayCommit; GatewayScriptSha256=$gatewayHash
    RuntimeBuilds=$runtimeBuilds
    TestedRuntimeIds=@('KoboldCpp','RustingStrata-1.8.9-Vulkan')
    TestedRoutes=@('KoboldCpp|/v1/chat/completions','KoboldCpp|/api/v1/generate','RustingStrata-1.8.9-Vulkan|/v1/chat/completions')
    UnauthorizedClientBlocked=$true; TestedAtUtc=$testedAt
}
$negative = [ordered]@{
    SchemaVersion=1; EvidenceId='evidence-negative-1'; RunId='run-negative-1'
    EvidenceType='UnauthorizedDirectRuntimeDenied'; Outcome='PASS'; PolicyRevision='wfp-r1'
    WindowsBuild='22631'; GatewayCommitSha=$gatewayCommit; GatewayScriptSha256=$gatewayHash
    RuntimeBuilds=$runtimeBuilds
    TestedRuntimeIds=@('KoboldCpp','RustingStrata-1.8.9-Vulkan')
    DeniedRuntimeIds=@('KoboldCpp','RustingStrata-1.8.9-Vulkan')
    UnauthorizedClientBlocked=$true; TestedAtUtc=$testedAt
}
$positivePath = Join-Path $evidenceRoot 'positive.json'
$negativePath = Join-Path $evidenceRoot 'negative.json'
Write-NoBomJson -Path $positivePath -Value $positive
Write-NoBomJson -Path $negativePath -Value $negative
$positiveBytes = [System.IO.File]::ReadAllBytes($positivePath)
$negativeBytes = [System.IO.File]::ReadAllBytes($negativePath)

$policy = @{
    PolicyRevision='wfp-r1'; VerifiedWindowsBuild='22631'; GatewayCommitSha=$gatewayCommit
    GatewayScriptSha256=$gatewayHash; RuntimeBuilds=$runtimeBuilds
}
$positiveDescriptor = @{
    RelativePath='positive.json'; ByteLength=$positiveBytes.LongLength
    Sha256=(Get-LocalAIGatewaySha256FromBytes -Bytes $positiveBytes)
    RunId=$positive.RunId; EvidenceId=$positive.EvidenceId
}
$negativeDescriptor = @{
    RelativePath='negative.json'; ByteLength=$negativeBytes.LongLength
    Sha256=(Get-LocalAIGatewaySha256FromBytes -Bytes $negativeBytes)
    RunId=$negative.RunId; EvidenceId=$negative.EvidenceId
}

$artifact = Get-LocalAIGatewayVerifiedEvidenceArtifact -WorkspaceRoot $workspace -EvidenceRootRelativePath 'Evidence\NoBypass' -Descriptor $positiveDescriptor -ExpectedEvidenceType 'GatewayPositiveRoutesAccepted' -Policy $policy -VerifiedAtUtc $verifiedAt -NowUtc $now -MaximumAgeHours 24
Assert-True ($artifact.RunId -eq $positive.RunId) 'Valid positive evidence should return its exact RunId.'
$artifact = Get-LocalAIGatewayVerifiedEvidenceArtifact -WorkspaceRoot $workspace -EvidenceRootRelativePath 'Evidence\NoBypass' -Descriptor $negativeDescriptor -ExpectedEvidenceType 'UnauthorizedDirectRuntimeDenied' -Policy $policy -VerifiedAtUtc $verifiedAt -NowUtc $now -MaximumAgeHours 24
Assert-True ($artifact.RunId -eq $negative.RunId) 'Valid negative evidence should return its exact RunId.'

Assert-Rejected {
    Get-LocalAIGatewayVerifiedEvidenceArtifact -WorkspaceRoot $workspace -EvidenceRootRelativePath 'Evidence\NoBypass' -Descriptor (@{RelativePath='..\outside.json';ByteLength=1;Sha256=('0'*64);RunId='x';EvidenceId='x'}) -ExpectedEvidenceType 'GatewayPositiveRoutesAccepted' -Policy $policy -VerifiedAtUtc $verifiedAt -NowUtc $now -MaximumAgeHours 24
} 'Path traversal must be rejected.'
Assert-Rejected {
    Get-LocalAIGatewayVerifiedEvidenceArtifact -WorkspaceRoot $workspace -EvidenceRootRelativePath 'Evidence\NoBypass' -Descriptor (@{RelativePath='missing.json';ByteLength=1;Sha256=('0'*64);RunId='x';EvidenceId='x'}) -ExpectedEvidenceType 'GatewayPositiveRoutesAccepted' -Policy $policy -VerifiedAtUtc $verifiedAt -NowUtc $now -MaximumAgeHours 24
} 'Missing evidence must be rejected.'
Assert-Rejected {
    Get-LocalAIGatewayVerifiedEvidenceArtifact -WorkspaceRoot $workspace -EvidenceRootRelativePath 'Evidence\NoBypass' -Descriptor (@{RelativePath='positive.json';ByteLength=1;Sha256=('0'*64);RunId='x';EvidenceId='x'}) -ExpectedEvidenceType 'GatewayPositiveRoutesAccepted' -Policy $policy -VerifiedAtUtc $verifiedAt -NowUtc $now -MaximumAgeHours 24
} 'Mismatched byte length and digest must be rejected.'

[System.IO.File]::AppendAllText($positivePath,'tampered')
Assert-Rejected {
    Get-LocalAIGatewayVerifiedEvidenceArtifact -WorkspaceRoot $workspace -EvidenceRootRelativePath 'Evidence\NoBypass' -Descriptor $positiveDescriptor -ExpectedEvidenceType 'GatewayPositiveRoutesAccepted' -Policy $policy -VerifiedAtUtc $verifiedAt -NowUtc $now -MaximumAgeHours 24
} 'Changed evidence bytes must be rejected.'

Assert-Rejected {
    $bad = $positive.Clone()
    $bad.PolicyRevision = 'other-policy'
    Write-NoBomJson -Path $positivePath -Value $bad
    $bytes = [System.IO.File]::ReadAllBytes($positivePath)
    $descriptor = @{RelativePath='positive.json';ByteLength=$bytes.LongLength;Sha256=(Get-LocalAIGatewaySha256FromBytes -Bytes $bytes);RunId=$bad.RunId;EvidenceId=$bad.EvidenceId}
    Get-LocalAIGatewayVerifiedEvidenceArtifact -WorkspaceRoot $workspace -EvidenceRootRelativePath 'Evidence\NoBypass' -Descriptor $descriptor -ExpectedEvidenceType 'GatewayPositiveRoutesAccepted' -Policy $policy -VerifiedAtUtc $verifiedAt -NowUtc $now -MaximumAgeHours 24
} 'Mismatched policy revision must be rejected.'

Assert-Rejected {
    $bad = $positive.Clone()
    $bad.WindowsBuild = '19045'
    Write-NoBomJson -Path $positivePath -Value $bad
    $bytes = [System.IO.File]::ReadAllBytes($positivePath)
    $descriptor = @{RelativePath='positive.json';ByteLength=$bytes.LongLength;Sha256=(Get-LocalAIGatewaySha256FromBytes -Bytes $bytes);RunId=$bad.RunId;EvidenceId=$bad.EvidenceId}
    Get-LocalAIGatewayVerifiedEvidenceArtifact -WorkspaceRoot $workspace -EvidenceRootRelativePath 'Evidence\NoBypass' -Descriptor $descriptor -ExpectedEvidenceType 'GatewayPositiveRoutesAccepted' -Policy $policy -VerifiedAtUtc $verifiedAt -NowUtc $now -MaximumAgeHours 24
} 'Mismatched Windows build must be rejected.'

Assert-Rejected {
    $bad = $positive.Clone()
    $bad.TestedAtUtc = $now.AddHours(-200).ToString("yyyy-MM-dd'T'HH:mm:ss'Z'",[System.Globalization.CultureInfo]::InvariantCulture)
    Write-NoBomJson -Path $positivePath -Value $bad
    $bytes = [System.IO.File]::ReadAllBytes($positivePath)
    $descriptor = @{RelativePath='positive.json';ByteLength=$bytes.LongLength;Sha256=(Get-LocalAIGatewaySha256FromBytes -Bytes $bytes);RunId=$bad.RunId;EvidenceId=$bad.EvidenceId}
    Get-LocalAIGatewayVerifiedEvidenceArtifact -WorkspaceRoot $workspace -EvidenceRootRelativePath 'Evidence\NoBypass' -Descriptor $descriptor -ExpectedEvidenceType 'GatewayPositiveRoutesAccepted' -Policy $policy -VerifiedAtUtc $verifiedAt -NowUtc $now -MaximumAgeHours 24
} 'Stale evidence must be rejected.'

Assert-Rejected {
    $bad = $positive.Clone()
    $bad.TestedRoutes = @('KoboldCpp|/v1/chat/completions')
    Write-NoBomJson -Path $positivePath -Value $bad
    $bytes = [System.IO.File]::ReadAllBytes($positivePath)
    $descriptor = @{RelativePath='positive.json';ByteLength=$bytes.LongLength;Sha256=(Get-LocalAIGatewaySha256FromBytes -Bytes $bytes);RunId=$bad.RunId;EvidenceId=$bad.EvidenceId}
    Get-LocalAIGatewayVerifiedEvidenceArtifact -WorkspaceRoot $workspace -EvidenceRootRelativePath 'Evidence\NoBypass' -Descriptor $descriptor -ExpectedEvidenceType 'GatewayPositiveRoutesAccepted' -Policy $policy -VerifiedAtUtc $verifiedAt -NowUtc $now -MaximumAgeHours 24
} 'Incomplete positive route coverage must be rejected.'

Assert-Rejected {
    $bad = $negative.Clone()
    $bad.DeniedRuntimeIds = @('KoboldCpp')
    Write-NoBomJson -Path $negativePath -Value $bad
    $bytes = [System.IO.File]::ReadAllBytes($negativePath)
    $descriptor = @{RelativePath='negative.json';ByteLength=$bytes.LongLength;Sha256=(Get-LocalAIGatewaySha256FromBytes -Bytes $bytes);RunId=$bad.RunId;EvidenceId=$bad.EvidenceId}
    Get-LocalAIGatewayVerifiedEvidenceArtifact -WorkspaceRoot $workspace -EvidenceRootRelativePath 'Evidence\NoBypass' -Descriptor $descriptor -ExpectedEvidenceType 'UnauthorizedDirectRuntimeDenied' -Policy $policy -VerifiedAtUtc $verifiedAt -NowUtc $now -MaximumAgeHours 24
} 'Negative evidence missing a supported runtime must be rejected.'

Assert-Rejected {
    Test-LocalAIGatewayRuntimeBuildMap -RuntimeBuilds @{KoboldCpp=('0'*64);'RustingStrata-1.8.9-Vulkan'=$runtimeBuilds['RustingStrata-1.8.9-Vulkan']} -ExpectedRuntimeBuilds $runtimeBuilds -FieldName 'Test RuntimeBuilds'
} 'Runtime binary identity mismatch must be rejected.'

$trustedSigner = New-SelfSignedCertificate -Subject 'CN=LocalAI Gateway Evidence Trusted CI' -Type CodeSigningCert -CertStoreLocation 'Cert:\CurrentUser\My' -KeyExportPolicy Exportable -NotAfter (Get-Date).AddDays(20)
$rootStore = New-Object System.Security.Cryptography.X509Certificates.X509Store('Root','CurrentUser')
$rootStore.Open([System.Security.Cryptography.X509Certificates.OpenFlags]::ReadWrite)
$rootStore.Add($trustedSigner)
$rootStore.Close()
Assert-True (Test-LocalAIGatewaySignerCertificate -Certificate $trustedSigner -ExpectedThumbprint $trustedSigner.Thumbprint -Purpose 'CI signer') 'Trusted, current package signer chain should pass.'
Assert-Rejected { Test-LocalAIGatewaySignerCertificate -Certificate $trustedSigner -ExpectedThumbprint ('0' * 40) -Purpose 'CI signer' } 'Signer thumbprint mismatch must fail.'
$expiredSigner = [pscustomobject]@{
    Thumbprint = $trustedSigner.Thumbprint
    NotBefore = (Get-Date).AddDays(-3)
    NotAfter = (Get-Date).AddDays(-1)
}
Assert-Rejected { Test-LocalAIGatewaySignerCertificate -Certificate $expiredSigner -ExpectedThumbprint $trustedSigner.Thumbprint -Purpose 'CI signer' } 'Expired signer certificate must fail.'
$untrustedSigner = New-SelfSignedCertificate -Subject 'CN=LocalAI Gateway Evidence Untrusted CI' -Type CodeSigningCert -CertStoreLocation 'Cert:\CurrentUser\My' -KeyExportPolicy Exportable -NotAfter (Get-Date).AddDays(20)
Assert-Rejected { Test-LocalAIGatewaySignerCertificate -Certificate $untrustedSigner -ExpectedThumbprint $untrustedSigner.Thumbprint -Purpose 'CI signer' } 'Untrusted signer chain must fail.'
$rootStore.Open([System.Security.Cryptography.X509Certificates.OpenFlags]::ReadWrite)
$rootStore.Remove($trustedSigner)
$rootStore.Close()

$script:GatewayText = Get-Content -LiteralPath $gatewayPath -Raw
Assert-True ($script:GatewayText.Contains('X509RevocationMode]::Offline')) 'Signer verification must use cached revocation data for offline operation.'
Assert-True ($script:GatewayText.Contains('RevocationStatusUnknown')) 'Unknown certificate revocation status must be rejected.'
Assert-True ($script:GatewayText.Contains('OfflineRevocation')) 'Unavailable revocation status must be rejected.'
Assert-True ($script:GatewayText.Contains('RuntimeEndpointEnforcement.psd1')) 'The signed endpoint policy must use the PowerShell data-file format.'
Assert-True ($script:GatewayText.Contains('6943814a54ffdbf7b28d9097882cce866bbca237c35598ba91881932bf2234ac')) 'KoboldCpp v1.126.2 exact executable hash must be pinned.'

Write-Host 'FIRST-RC GATEWAY EVIDENCE INTEGRITY TESTS PASS' -ForegroundColor Green
Write-Host ('GATEWAY_EVIDENCE_ASSERTION_COUNT: ' + $script:AssertionCount)
Write-Host 'Validated parser, exact byte hashes and lengths, policy/build identity, positive/negative coverage, expiry windows, path containment and runtime pins.'

Remove-Item -LiteralPath $workspace -Recurse -Force -ErrorAction SilentlyContinue
