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

function Copy-OrderedEvidence {
    param([System.Collections.IDictionary]$Source)
    $copy = [ordered]@{}
    foreach ($key in $Source.Keys) { $copy[$key] = $Source[$key] }
    return ,$copy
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

function Assert-NegativeEvidenceFlagRejected {
    param($FlagValue,[bool]$IncludeField,[string]$Message)
    $bad = Copy-OrderedEvidence -Source $negative
    if ($IncludeField) {
        $bad['UnauthorizedClientBlocked'] = $FlagValue
    }
    else {
        [void]$bad.Remove('UnauthorizedClientBlocked')
    }
    Write-NoBomJson -Path $negativePath -Value $bad
    $bytes = [System.IO.File]::ReadAllBytes($negativePath)
    $descriptor = @{
        RelativePath='negative.json'
        ByteLength=$bytes.LongLength
        Sha256=(Get-LocalAIGatewaySha256FromBytes -Bytes $bytes)
        RunId=$bad.RunId
        EvidenceId=$bad.EvidenceId
    }
    $rejected = $false
    try {
        Get-LocalAIGatewayVerifiedEvidenceArtifact -WorkspaceRoot $workspace -EvidenceRootRelativePath 'Evidence\NoBypass' -Descriptor $descriptor -ExpectedEvidenceType 'UnauthorizedDirectRuntimeDenied' -Policy $policy -VerifiedAtUtc $verifiedAt -NowUtc $now -MaximumAgeHours 24 | Out-Null
    }
    catch {
        $rejected = $true
    }
    Assert-True $rejected $Message
}
Assert-NegativeEvidenceFlagRejected -FlagValue 'false' -IncludeField:$true -Message 'JSON string false must not satisfy the negative-evidence Boolean.'
Assert-NegativeEvidenceFlagRejected -FlagValue 'true' -IncludeField:$true -Message 'JSON string true must not satisfy the negative-evidence Boolean.'
Assert-NegativeEvidenceFlagRejected -FlagValue 1 -IncludeField:$true -Message 'Numeric one must not satisfy the negative-evidence Boolean.'
Assert-NegativeEvidenceFlagRejected -FlagValue $null -IncludeField:$true -Message 'JSON null must not satisfy the negative-evidence Boolean.'
Assert-NegativeEvidenceFlagRejected -IncludeField:$false -Message 'A missing negative-evidence Boolean must be rejected.'
Write-NoBomJson -Path $negativePath -Value $negative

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
    $bad = Copy-OrderedEvidence -Source $positive
    $bad.PolicyRevision = 'other-policy'
    Write-NoBomJson -Path $positivePath -Value $bad
    $bytes = [System.IO.File]::ReadAllBytes($positivePath)
    $descriptor = @{RelativePath='positive.json';ByteLength=$bytes.LongLength;Sha256=(Get-LocalAIGatewaySha256FromBytes -Bytes $bytes);RunId=$bad.RunId;EvidenceId=$bad.EvidenceId}
    Get-LocalAIGatewayVerifiedEvidenceArtifact -WorkspaceRoot $workspace -EvidenceRootRelativePath 'Evidence\NoBypass' -Descriptor $descriptor -ExpectedEvidenceType 'GatewayPositiveRoutesAccepted' -Policy $policy -VerifiedAtUtc $verifiedAt -NowUtc $now -MaximumAgeHours 24
} 'Mismatched policy revision must be rejected.'

Assert-Rejected {
    $bad = Copy-OrderedEvidence -Source $positive
    $bad.WindowsBuild = '19045'
    Write-NoBomJson -Path $positivePath -Value $bad
    $bytes = [System.IO.File]::ReadAllBytes($positivePath)
    $descriptor = @{RelativePath='positive.json';ByteLength=$bytes.LongLength;Sha256=(Get-LocalAIGatewaySha256FromBytes -Bytes $bytes);RunId=$bad.RunId;EvidenceId=$bad.EvidenceId}
    Get-LocalAIGatewayVerifiedEvidenceArtifact -WorkspaceRoot $workspace -EvidenceRootRelativePath 'Evidence\NoBypass' -Descriptor $descriptor -ExpectedEvidenceType 'GatewayPositiveRoutesAccepted' -Policy $policy -VerifiedAtUtc $verifiedAt -NowUtc $now -MaximumAgeHours 24
} 'Mismatched Windows build must be rejected.'

Assert-Rejected {
    $bad = Copy-OrderedEvidence -Source $positive
    $bad.TestedAtUtc = $now.AddHours(-200).ToString("yyyy-MM-dd'T'HH:mm:ss'Z'",[System.Globalization.CultureInfo]::InvariantCulture)
    Write-NoBomJson -Path $positivePath -Value $bad
    $bytes = [System.IO.File]::ReadAllBytes($positivePath)
    $descriptor = @{RelativePath='positive.json';ByteLength=$bytes.LongLength;Sha256=(Get-LocalAIGatewaySha256FromBytes -Bytes $bytes);RunId=$bad.RunId;EvidenceId=$bad.EvidenceId}
    Get-LocalAIGatewayVerifiedEvidenceArtifact -WorkspaceRoot $workspace -EvidenceRootRelativePath 'Evidence\NoBypass' -Descriptor $descriptor -ExpectedEvidenceType 'GatewayPositiveRoutesAccepted' -Policy $policy -VerifiedAtUtc $verifiedAt -NowUtc $now -MaximumAgeHours 24
} 'Stale evidence must be rejected.'

Assert-Rejected {
    $bad = Copy-OrderedEvidence -Source $positive
    $bad.TestedRoutes = @('KoboldCpp|/v1/chat/completions')
    Write-NoBomJson -Path $positivePath -Value $bad
    $bytes = [System.IO.File]::ReadAllBytes($positivePath)
    $descriptor = @{RelativePath='positive.json';ByteLength=$bytes.LongLength;Sha256=(Get-LocalAIGatewaySha256FromBytes -Bytes $bytes);RunId=$bad.RunId;EvidenceId=$bad.EvidenceId}
    Get-LocalAIGatewayVerifiedEvidenceArtifact -WorkspaceRoot $workspace -EvidenceRootRelativePath 'Evidence\NoBypass' -Descriptor $descriptor -ExpectedEvidenceType 'GatewayPositiveRoutesAccepted' -Policy $policy -VerifiedAtUtc $verifiedAt -NowUtc $now -MaximumAgeHours 24
} 'Incomplete positive route coverage must be rejected.'

Assert-Rejected {
    $bad = Copy-OrderedEvidence -Source $negative
    $bad.DeniedRuntimeIds = @('KoboldCpp')
    Write-NoBomJson -Path $negativePath -Value $bad
    $bytes = [System.IO.File]::ReadAllBytes($negativePath)
    $descriptor = @{RelativePath='negative.json';ByteLength=$bytes.LongLength;Sha256=(Get-LocalAIGatewaySha256FromBytes -Bytes $bytes);RunId=$bad.RunId;EvidenceId=$bad.EvidenceId}
    Get-LocalAIGatewayVerifiedEvidenceArtifact -WorkspaceRoot $workspace -EvidenceRootRelativePath 'Evidence\NoBypass' -Descriptor $descriptor -ExpectedEvidenceType 'UnauthorizedDirectRuntimeDenied' -Policy $policy -VerifiedAtUtc $verifiedAt -NowUtc $now -MaximumAgeHours 24
} 'Negative evidence missing a supported runtime must be rejected.'

Assert-Rejected {
    Test-LocalAIGatewayRuntimeBuildMap -RuntimeBuilds @{KoboldCpp=('0'*64);'RustingStrata-1.8.9-Vulkan'=$runtimeBuilds['RustingStrata-1.8.9-Vulkan']} -ExpectedRuntimeBuilds $runtimeBuilds -FieldName 'Test RuntimeBuilds'
} 'Runtime binary identity mismatch must be rejected.'

$fixtureSigner = [pscustomobject]@{
    Thumbprint = ('A' * 40)
    NotBefore = (Get-Date).AddDays(-2)
    NotAfter = (Get-Date).AddDays(20)
}
$script:FixtureChainValid = $true
function Test-LocalAIGatewayCertificateChain {
    param($Certificate)
    return [bool]$script:FixtureChainValid
}
Assert-True (Test-LocalAIGatewaySignerCertificate -Certificate $fixtureSigner -ExpectedThumbprint $fixtureSigner.Thumbprint -Purpose 'CI signer') 'Trusted, current package signer should pass.'
Assert-Rejected { Test-LocalAIGatewaySignerCertificate -Certificate $fixtureSigner -ExpectedThumbprint ('0' * 40) -Purpose 'CI signer' } 'Signer thumbprint mismatch must fail.'
$expiredSigner = [pscustomobject]@{
    Thumbprint = $fixtureSigner.Thumbprint
    NotBefore = (Get-Date).AddDays(-3)
    NotAfter = (Get-Date).AddDays(-1)
}
Assert-Rejected { Test-LocalAIGatewaySignerCertificate -Certificate $expiredSigner -ExpectedThumbprint $fixtureSigner.Thumbprint -Purpose 'CI signer' } 'Expired signer certificate must fail.'
$script:FixtureChainValid = $false
Assert-Rejected { Test-LocalAIGatewaySignerCertificate -Certificate $fixtureSigner -ExpectedThumbprint $fixtureSigner.Thumbprint -Purpose 'CI signer' } 'Untrusted or unavailable revocation chain must fail.'
$script:FixtureChainValid = $true

$future = [DateTimeOffset]::UtcNow.AddHours(2).ToString("yyyy-MM-dd'T'HH:mm:ss'Z'",[System.Globalization.CultureInfo]::InvariantCulture)
$futurePositive = Copy-OrderedEvidence -Source $positive
$futurePositive.TestedAtUtc = $future
Write-NoBomJson -Path $positivePath -Value $futurePositive
$bytes = [System.IO.File]::ReadAllBytes($positivePath)
$descriptor = @{RelativePath='positive.json';ByteLength=$bytes.LongLength;Sha256=(Get-LocalAIGatewaySha256FromBytes -Bytes $bytes);RunId=$futurePositive.RunId;EvidenceId=$futurePositive.EvidenceId}
Assert-Rejected {
    Get-LocalAIGatewayVerifiedEvidenceArtifact -WorkspaceRoot $workspace -EvidenceRootRelativePath 'Evidence\NoBypass' -Descriptor $descriptor -ExpectedEvidenceType 'GatewayPositiveRoutesAccepted' -Policy $policy -VerifiedAtUtc $verifiedAt -NowUtc $now -MaximumAgeHours 24
} 'Future-dated evidence must be rejected.'

$bytesMismatch = [System.IO.File]::ReadAllBytes($negativePath)
$descriptorMismatch = @{RelativePath='negative.json';ByteLength=$bytesMismatch.LongLength;Sha256=(Get-LocalAIGatewaySha256FromBytes -Bytes $bytesMismatch);RunId='different-run';EvidenceId=$negative.EvidenceId}
Assert-Rejected {
    Get-LocalAIGatewayVerifiedEvidenceArtifact -WorkspaceRoot $workspace -EvidenceRootRelativePath 'Evidence\NoBypass' -Descriptor $descriptorMismatch -ExpectedEvidenceType 'UnauthorizedDirectRuntimeDenied' -Policy $policy -VerifiedAtUtc $verifiedAt -NowUtc $now -MaximumAgeHours 24
} 'Evidence RunId must match the signed descriptor.'

$wrongType = Copy-OrderedEvidence -Source $positive
$wrongType.EvidenceType = 'UnauthorizedDirectRuntimeDenied'
Write-NoBomJson -Path $positivePath -Value $wrongType
$bytes = [System.IO.File]::ReadAllBytes($positivePath)
$descriptor = @{RelativePath='positive.json';ByteLength=$bytes.LongLength;Sha256=(Get-LocalAIGatewaySha256FromBytes -Bytes $bytes);RunId=$wrongType.RunId;EvidenceId=$wrongType.EvidenceId}
Assert-Rejected {
    Get-LocalAIGatewayVerifiedEvidenceArtifact -WorkspaceRoot $workspace -EvidenceRootRelativePath 'Evidence\NoBypass' -Descriptor $descriptor -ExpectedEvidenceType 'GatewayPositiveRoutesAccepted' -Policy $policy -VerifiedAtUtc $verifiedAt -NowUtc $now -MaximumAgeHours 24
} 'Evidence polarity/type mismatch must be rejected.'

$wrongGatewayCommit = Copy-OrderedEvidence -Source $positive
$wrongGatewayCommit.GatewayCommitSha = ('f' * 40)
Write-NoBomJson -Path $positivePath -Value $wrongGatewayCommit
$bytes = [System.IO.File]::ReadAllBytes($positivePath)
$descriptor = @{RelativePath='positive.json';ByteLength=$bytes.LongLength;Sha256=(Get-LocalAIGatewaySha256FromBytes -Bytes $bytes);RunId=$wrongGatewayCommit.RunId;EvidenceId=$wrongGatewayCommit.EvidenceId}
Assert-Rejected {
    Get-LocalAIGatewayVerifiedEvidenceArtifact -WorkspaceRoot $workspace -EvidenceRootRelativePath 'Evidence\NoBypass' -Descriptor $descriptor -ExpectedEvidenceType 'GatewayPositiveRoutesAccepted' -Policy $policy -VerifiedAtUtc $verifiedAt -NowUtc $now -MaximumAgeHours 24
} 'Gateway commit identity mismatch must be rejected.'

$wrongGatewayHash = Copy-OrderedEvidence -Source $positive
$wrongGatewayHash.GatewayScriptSha256 = ('f' * 64)
Write-NoBomJson -Path $positivePath -Value $wrongGatewayHash
$bytes = [System.IO.File]::ReadAllBytes($positivePath)
$descriptor = @{RelativePath='positive.json';ByteLength=$bytes.LongLength;Sha256=(Get-LocalAIGatewaySha256FromBytes -Bytes $bytes);RunId=$wrongGatewayHash.RunId;EvidenceId=$wrongGatewayHash.EvidenceId}
Assert-Rejected {
    Get-LocalAIGatewayVerifiedEvidenceArtifact -WorkspaceRoot $workspace -EvidenceRootRelativePath 'Evidence\NoBypass' -Descriptor $descriptor -ExpectedEvidenceType 'GatewayPositiveRoutesAccepted' -Policy $policy -VerifiedAtUtc $verifiedAt -NowUtc $now -MaximumAgeHours 24
} 'Gateway script byte identity mismatch must be rejected.'

$malformedBytes = [System.Text.Encoding]::UTF8.GetBytes('{ invalid JSON')
[System.IO.File]::WriteAllBytes($positivePath,$malformedBytes)
$descriptor = @{RelativePath='positive.json';ByteLength=$malformedBytes.LongLength;Sha256=(Get-LocalAIGatewaySha256FromBytes -Bytes $malformedBytes);RunId='malformed-run';EvidenceId='malformed-evidence'}
Assert-Rejected {
    Get-LocalAIGatewayVerifiedEvidenceArtifact -WorkspaceRoot $workspace -EvidenceRootRelativePath 'Evidence\NoBypass' -Descriptor $descriptor -ExpectedEvidenceType 'GatewayPositiveRoutesAccepted' -Policy $policy -VerifiedAtUtc $verifiedAt -NowUtc $now -MaximumAgeHours 24
} 'Malformed JSON evidence must be rejected.'

$invalidUtf8Bytes = [byte[]]@(0xff,0xfe,0xff)
[System.IO.File]::WriteAllBytes($positivePath,$invalidUtf8Bytes)
$descriptor = @{RelativePath='positive.json';ByteLength=$invalidUtf8Bytes.LongLength;Sha256=(Get-LocalAIGatewaySha256FromBytes -Bytes $invalidUtf8Bytes);RunId='invalid-utf8-run';EvidenceId='invalid-utf8-evidence'}
Assert-Rejected {
    Get-LocalAIGatewayVerifiedEvidenceArtifact -WorkspaceRoot $workspace -EvidenceRootRelativePath 'Evidence\NoBypass' -Descriptor $descriptor -ExpectedEvidenceType 'GatewayPositiveRoutesAccepted' -Policy $policy -VerifiedAtUtc $verifiedAt -NowUtc $now -MaximumAgeHours 24
} 'Invalid UTF-8 evidence must be rejected.'

Assert-Rejected {
    Test-LocalAIGatewayEvidencePairDistinct -Positive @{EvidenceId='same';RunId='positive';RelativePath='positive.json'} -Negative @{EvidenceId='same';RunId='negative';RelativePath='negative.json'}
} 'Duplicate positive/negative EvidenceId must be rejected.'
Assert-Rejected {
    Test-LocalAIGatewayEvidencePairDistinct -Positive @{EvidenceId='positive';RunId='same';RelativePath='positive.json'} -Negative @{EvidenceId='negative';RunId='same';RelativePath='negative.json'}
} 'Duplicate positive/negative RunId must be rejected.'
Assert-Rejected {
    Test-LocalAIGatewayEvidencePairDistinct -Positive @{EvidenceId='positive';RunId='positive';RelativePath='same.json'} -Negative @{EvidenceId='negative';RunId='negative';RelativePath='SAME.JSON'}
} 'Duplicate positive/negative evidence path must be rejected.'

$validWindow = Test-LocalAIGatewayPolicyWindow -VerifiedAtUtc $verifiedAt.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'") -ExpiresAtUtc $now.AddHours(12).ToString("yyyy-MM-dd'T'HH:mm:ss'Z'") -MaximumAgeHours 24 -NowUtc $now
Assert-True ($validWindow.ExpiresAtUtc -gt $now) 'A current, bounded policy window should pass.'
$expiredWindow = $now.AddHours(-1).ToString("yyyy-MM-dd'T'HH:mm:ss'Z'")
Assert-Rejected {
    Test-LocalAIGatewayPolicyWindow -VerifiedAtUtc $verifiedAt.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'") -ExpiresAtUtc $expiredWindow -MaximumAgeHours 24 -NowUtc $now
} 'Expired policy must be rejected.'
$futureVerified = $now.AddHours(1).ToString("yyyy-MM-dd'T'HH:mm:ss'Z'")
Assert-Rejected {
    Test-LocalAIGatewayPolicyWindow -VerifiedAtUtc $futureVerified -ExpiresAtUtc $now.AddHours(2).ToString("yyyy-MM-dd'T'HH:mm:ss'Z'") -MaximumAgeHours 24 -NowUtc $now
} 'Future-dated policy verification must be rejected.'
Assert-Rejected {
    Test-LocalAIGatewayPolicyWindow -VerifiedAtUtc $verifiedAt.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'") -ExpiresAtUtc $now.AddDays(10).ToString("yyyy-MM-dd'T'HH:mm:ss'Z'") -MaximumAgeHours 24 -NowUtc $now
} 'Policy expiry beyond its signed maximum age must be rejected.'
Assert-Rejected {
    Test-LocalAIGatewayPolicyWindow -VerifiedAtUtc $verifiedAt.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'") -ExpiresAtUtc $now.AddHours(1).ToString("yyyy-MM-dd'T'HH:mm:ss'Z'") -MaximumAgeHours 0 -NowUtc $now
} 'Unbounded or invalid evidence maximum age must be rejected.'

$externalEvidenceRoot = Join-Path $workspace 'ExternalEvidence'
New-Item -ItemType Directory -Path $externalEvidenceRoot -Force | Out-Null
[System.IO.File]::Copy($negativePath,(Join-Path $externalEvidenceRoot 'negative.json'),$true)
$junctionPath = Join-Path $evidenceRoot 'linked'
$mklinkCommand = 'mklink /J "' + $junctionPath + '" "' + $externalEvidenceRoot + '"'
& $env:ComSpec /c $mklinkCommand | Out-Null
if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $junctionPath)) {
    throw 'CI could not create the required directory junction fixture for reparse-point testing.'
}
Assert-Rejected {
    Get-LocalAIGatewayContainedEvidenceFile -WorkspaceRoot $workspace -EvidenceRootRelativePath 'Evidence\NoBypass' -EvidenceRelativePath 'linked\negative.json'
} 'Reparse-point evidence path must be rejected.'

$trustDirectory = Join-Path $workspace 'Config\Trust'
New-Item -ItemType Directory -Path $trustDirectory -Force | Out-Null
$releaseTrustPath = Join-Path $trustDirectory 'CoordinationReleaseTrust.psd1'
[System.IO.File]::WriteAllText($releaseTrustPath,"@{ SchemaVersion = 1; TrustId = 'LOCALAI_COORDINATION_RELEASE_TRUST' }",[System.Text.UTF8Encoding]::new($false))
$script:GatewayTestSigner = [pscustomobject]@{
    Thumbprint = ('A' * 40)
    NotBefore = (Get-Date).AddDays(-2)
    NotAfter = (Get-Date).AddDays(20)
}
$script:GatewayTestSignatureValid = $true
function Get-AuthenticodeSignature {
    param([Parameter(Mandatory=$true)][string]$FilePath)
    return [pscustomobject]@{
        Status = $(if ($script:GatewayTestSignatureValid) { 'Valid' } else { 'HashMismatch' })
        SignerCertificate = $script:GatewayTestSigner
    }
}
function Get-LocalAIHgcEnrollmentTrust {
    param([Parameter(Mandatory=$true)][string]$WorkspaceRoot)
    return [pscustomobject]@{
        Trust = [pscustomobject]@{ PackageSignerThumbprint = $script:GatewayTestSigner.Thumbprint }
    }
}
function Get-CimInstance {
    param([string]$ClassName,[string[]]$Property)
    return [pscustomobject]@{ BuildNumber = '22631' }
}
Write-NoBomJson -Path $positivePath -Value $positive
Write-NoBomJson -Path $negativePath -Value $negative
$positiveBytes = [System.IO.File]::ReadAllBytes($positivePath)
$negativeBytes = [System.IO.File]::ReadAllBytes($negativePath)
$policyVerifiedAt = $now.AddMinutes(-1).ToString("yyyy-MM-dd'T'HH:mm:ss'Z'",[System.Globalization.CultureInfo]::InvariantCulture)
$policyExpiresAt = $now.AddHours(23).ToString("yyyy-MM-dd'T'HH:mm:ss'Z'",[System.Globalization.CultureInfo]::InvariantCulture)
$policyText = @"
@{
    SchemaVersion = 1
    EnforcementId = 'LOCALAI_RUNTIME_ENDPOINT_ENFORCEMENT'
    State = 'TargetVerified'
    PolicyRevision = 'wfp-r1'
    VerifiedWindowsBuild = '22631'
    GatewayCommitSha = '$gatewayCommit'
    GatewayScriptSha256 = '$gatewayHash'
    EvidenceRootRelativePath = 'Evidence\NoBypass'
    VerifiedAtUtc = '$policyVerifiedAt'
    ExpiresAtUtc = '$policyExpiresAt'
    EvidenceMaxAgeHours = 24
    RuntimeBuilds = @{
        KoboldCpp = '$($runtimeBuilds.KoboldCpp)'
        'RustingStrata-1.8.9-Vulkan' = '$($runtimeBuilds['RustingStrata-1.8.9-Vulkan'])'
    }
    Evidence = @{
        Positive = @{
            RelativePath = 'positive.json'
            ByteLength = $($positiveBytes.LongLength)
            Sha256 = '$(Get-LocalAIGatewaySha256FromBytes -Bytes $positiveBytes)'
            RunId = '$($positive.RunId)'
            EvidenceId = '$($positive.EvidenceId)'
        }
        Negative = @{
            RelativePath = 'negative.json'
            ByteLength = $($negativeBytes.LongLength)
            Sha256 = '$(Get-LocalAIGatewaySha256FromBytes -Bytes $negativeBytes)'
            RunId = '$($negative.RunId)'
            EvidenceId = '$($negative.EvidenceId)'
        }
    }
}
"@
$policyPath = Join-Path $trustDirectory 'RuntimeEndpointEnforcement.psd1'
[System.IO.File]::WriteAllText($policyPath,$policyText,[System.Text.UTF8Encoding]::new($false))

$replacementPolicyPath = Join-Path $trustDirectory 'RuntimeEndpointEnforcement.replacement.psd1'
$replacementPolicyText = $policyText.Replace("PolicyRevision = 'wfp-r1'","PolicyRevision = 'attacker-replacement'")
[System.IO.File]::WriteAllText($replacementPolicyPath,$replacementPolicyText,[System.Text.UTF8Encoding]::new($false))
$script:PolicyReplacementAttempted = $false
$script:PolicyReplacementBlocked = $false
$script:PolicyReplacementError = ''
$policyLoad = Import-LocalAIGatewayAuthenticatedPolicy -Path $policyPath -ExpectedThumbprint $script:GatewayTestSigner.Thumbprint -PolicyImporterForTest {
    param($Path)
    $script:PolicyReplacementAttempted = $true
    try {
        [System.IO.File]::Replace($replacementPolicyPath,$Path,$null)
    }
    catch {
        $script:PolicyReplacementBlocked = $true
        $script:PolicyReplacementError = $_.Exception.Message
    }
    if (-not $script:PolicyReplacementBlocked) {
        throw 'Test replacement unexpectedly succeeded while the signed policy was locked.'
    }
    return Microsoft.PowerShell.Utility\Import-PowerShellDataFile -Path $Path
}
Assert-True $script:PolicyReplacementAttempted 'TOCTOU regression must attempt replacement after Authenticode verification and immediately before PSD1 parse.'
Assert-True $script:PolicyReplacementBlocked 'The open read-only policy handle must block replacement during verification and parse.'
Assert-True ($policyLoad.Policy.PolicyRevision -eq 'wfp-r1') 'The parsed policy must retain the authenticated pre-replacement content.'
Assert-True ($policyLoad.PolicyByteLength -eq (Get-Item -LiteralPath $policyPath).Length) 'Authenticated policy byte length must match the locked file.'
Assert-True ($policyLoad.PolicySha256 -eq (Get-FileHash -LiteralPath $policyPath -Algorithm SHA256).Hash.ToLowerInvariant()) 'Authenticated policy hash must match the file parsed under the lock.'

$gateResult = Test-LocalAIGatewayNoBypassGate -WorkspaceRoot $workspace
Assert-True ($gateResult.State -eq 'TargetVerified') 'The complete signed-policy/evidence admission path should accept valid positive and negative artifacts.'
Assert-True ($gateResult.PositiveTestRunId -eq $positive.RunId -and $gateResult.NegativeTestRunId -eq $negative.RunId) 'The complete admission path should return both exact evidence RunIds.'
$script:GatewayTestSignatureValid = $false
Assert-Rejected { Test-LocalAIGatewayNoBypassGate -WorkspaceRoot $workspace } 'Invalid Authenticode state must fail the complete admission path.'
$script:GatewayTestSignatureValid = $true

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
