# LocalAI First-RC Generation Gateway.
# Windows PowerShell 5.1 / .NET Framework 4.8.
# This is the only supported LocalAI-owned HTTP generation transport.
# It does not perform retries, redirects, runtime health probes or cancellation.

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$script:LocalAIGatewaySourcePath = $PSCommandPath

function Test-LocalAIGatewayRoutePolicy {
    param([Parameter(Mandatory=$true)][string]$RuntimeId,[Parameter(Mandatory=$true)][string]$Route)
    $allowed = switch ($RuntimeId) {
        'KoboldCpp' { @('/v1/chat/completions','/api/v1/generate') }
        'RustingStrata-1.8.9-Vulkan' { @('/v1/chat/completions') }
        default { @() }
    }
    return ($allowed -contains $Route)
}

function Get-LocalAIGatewaySha256FromBytes {
    param([Parameter(Mandatory=$true)][byte[]]$Bytes)
    $algorithm = [System.Security.Cryptography.SHA256]::Create()
    try {
        return ([BitConverter]::ToString($algorithm.ComputeHash($Bytes))).Replace('-','').ToLowerInvariant()
    }
    finally {
        $algorithm.Dispose()
    }
}

function ConvertTo-LocalAIGatewayUtcTimestamp {
    param([Parameter(Mandatory=$true)][string]$Value,[Parameter(Mandatory=$true)][string]$FieldName)
    if (-not $Value.EndsWith('Z',[System.StringComparison]::OrdinalIgnoreCase)) {
        throw ($FieldName + ' must be an explicit UTC timestamp ending in Z.')
    }
    $parsed = [DateTimeOffset]::MinValue
    $styles = [System.Globalization.DateTimeStyles]::AdjustToUniversal
    if (-not [DateTimeOffset]::TryParse($Value,[System.Globalization.CultureInfo]::InvariantCulture,$styles,[ref]$parsed)) {
        throw ($FieldName + ' is not a valid ISO-8601 UTC timestamp.')
    }
    return $parsed.ToUniversalTime()
}

function Test-LocalAIGatewayCertificateChain {
    param([Parameter(Mandatory=$true)]$Certificate)
    $chain = New-Object System.Security.Cryptography.X509Certificates.X509Chain
    try {
        $chain.ChainPolicy.RevocationMode = [System.Security.Cryptography.X509Certificates.X509RevocationMode]::Offline
        $chain.ChainPolicy.RevocationFlag = [System.Security.Cryptography.X509Certificates.X509RevocationFlag]::ExcludeRoot
        $chain.ChainPolicy.VerificationFlags = [System.Security.Cryptography.X509Certificates.X509VerificationFlags]::NoFlag
        $chain.ChainPolicy.VerificationTime = [DateTime]::UtcNow
        $chain.ChainPolicy.UrlRetrievalTimeout = [TimeSpan]::FromSeconds(5)
        if (-not $chain.Build($Certificate)) {
            $status = @($chain.ChainStatus | ForEach-Object { [string]$_.Status + ':' + [string]$_.StatusInformation.Trim() }) -join '; '
            throw ('Package signer certificate chain/revocation validation failed: ' + $status)
        }
        $unacceptable = @($chain.ChainStatus | Where-Object {
            $_.Status -in @(
                [System.Security.Cryptography.X509Certificates.X509ChainStatusFlags]::Revoked,
                [System.Security.Cryptography.X509Certificates.X509ChainStatusFlags]::RevocationStatusUnknown,
                [System.Security.Cryptography.X509Certificates.X509ChainStatusFlags]::OfflineRevocation,
                [System.Security.Cryptography.X509Certificates.X509ChainStatusFlags]::NotTimeValid,
                [System.Security.Cryptography.X509Certificates.X509ChainStatusFlags]::NotSignatureValid,
                [System.Security.Cryptography.X509Certificates.X509ChainStatusFlags]::UntrustedRoot,
                [System.Security.Cryptography.X509Certificates.X509ChainStatusFlags]::PartialChain
            )
        })
        if ($unacceptable.Count -gt 0) {
            $status = @($unacceptable | ForEach-Object { [string]$_.Status + ':' + [string]$_.StatusInformation.Trim() }) -join '; '
            throw ('Package signer certificate chain/revocation state is unacceptable: ' + $status)
        }
        return $true
    }
    finally {
        $chain.Dispose()
    }
}

function Test-LocalAIGatewaySignerCertificate {
    param(
        [Parameter(Mandatory=$true)]$Certificate,
        [Parameter(Mandatory=$true)][string]$ExpectedThumbprint,
        [Parameter(Mandatory=$true)][string]$Purpose
    )
    if ($null -eq $Certificate) { throw ($Purpose + ' signer certificate is missing.') }
    $actualThumbprint = ([string]$Certificate.Thumbprint -replace '\s','').ToUpperInvariant()
    $expected = ($ExpectedThumbprint -replace '\s','').ToUpperInvariant()
    if ([string]::IsNullOrWhiteSpace($expected) -or $actualThumbprint -ne $expected) {
        throw ($Purpose + ' signer does not match the existing package trust anchor.')
    }
    $now = [DateTime]::UtcNow
    if ($Certificate.NotBefore.ToUniversalTime() -gt $now -or $Certificate.NotAfter.ToUniversalTime() -le $now) {
        throw ($Purpose + ' signing certificate is not currently within its validity period.')
    }
    if (-not (Test-LocalAIGatewayCertificateChain -Certificate $Certificate)) {
        throw ($Purpose + ' signing certificate chain/revocation validation failed.')
    }
    return $true
}

function Get-LocalAIGatewayContainedEvidenceFile {
    param(
        [Parameter(Mandatory=$true)][string]$WorkspaceRoot,
        [Parameter(Mandatory=$true)][string]$EvidenceRootRelativePath,
        [Parameter(Mandatory=$true)][string]$EvidenceRelativePath
    )
    foreach ($value in @($EvidenceRootRelativePath,$EvidenceRelativePath)) {
        if ([string]::IsNullOrWhiteSpace($value) -or [System.IO.Path]::IsPathRooted($value) -or $value -match '(^|[\\/])\.\.([\\/]|$)' -or $value -match '(^|[\\/])\.([\\/]|$)' -or $value.Contains(':')) {
            throw 'Gateway evidence path is blank, rooted, traversing or otherwise non-canonical.'
        }
    }

    $workspaceFull = [System.IO.Path]::GetFullPath($WorkspaceRoot)
    $workspaceItem = Get-Item -LiteralPath $workspaceFull -Force -ErrorAction Stop
    if (($workspaceItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
        throw 'Gateway evidence workspace root must not be a reparse point.'
    }
    $workspacePrefix = $workspaceFull.TrimEnd('\') + '\'

    $evidenceRootFull = [System.IO.Path]::GetFullPath((Join-Path $workspaceFull $EvidenceRootRelativePath))
    if (-not $evidenceRootFull.StartsWith($workspacePrefix,[System.StringComparison]::OrdinalIgnoreCase)) {
        throw 'Gateway evidence root escaped the LocalAI workspace.'
    }

    $cursor = $workspaceFull
    foreach ($part in @($EvidenceRootRelativePath -split '[\\/]')) {
        if ([string]::IsNullOrWhiteSpace($part)) { throw 'Gateway evidence root contains an empty path component.' }
        $cursor = Join-Path $cursor $part
        $item = Get-Item -LiteralPath $cursor -Force -ErrorAction Stop
        if (($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
            throw 'Gateway evidence root contains a reparse point.'
        }
    }
    if (-not (Test-Path -LiteralPath $evidenceRootFull -PathType Container)) {
        throw 'Gateway evidence root directory is missing.'
    }

    $evidencePathFull = [System.IO.Path]::GetFullPath((Join-Path $evidenceRootFull $EvidenceRelativePath))
    $evidencePrefix = $evidenceRootFull.TrimEnd('\') + '\'
    if (-not $evidencePathFull.StartsWith($evidencePrefix,[System.StringComparison]::OrdinalIgnoreCase)) {
        throw 'Gateway evidence artifact escaped its immutable evidence root.'
    }

    $relativeParts = @($EvidenceRelativePath -split '[\\/]')
    $cursor = $evidenceRootFull
    for ($index=0; $index -lt $relativeParts.Count; $index++) {
        $part = $relativeParts[$index]
        if ([string]::IsNullOrWhiteSpace($part) -or $part -eq '.' -or $part -eq '..') {
            throw 'Gateway evidence artifact path contains an invalid component.'
        }
        $cursor = Join-Path $cursor $part
        $item = Get-Item -LiteralPath $cursor -Force -ErrorAction Stop
        if (($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
            throw 'Gateway evidence artifact path contains a reparse point.'
        }
        if ($index -lt ($relativeParts.Count - 1) -and -not $item.PSIsContainer) {
            throw 'Gateway evidence artifact parent path is not a directory.'
        }
    }
    if (-not (Test-Path -LiteralPath $evidencePathFull -PathType Leaf)) {
        throw 'Gateway evidence artifact is not a regular file.'
    }
    return $evidencePathFull
}

function Get-LocalAIGatewayEvidenceField {
    param([Parameter(Mandatory=$true)]$Object,[Parameter(Mandatory=$true)][string]$Name)
    if ($Object -is [System.Collections.IDictionary]) {
        if (-not $Object.Contains($Name)) { throw ('Gateway evidence field is missing: ' + $Name) }
        return $Object[$Name]
    }
    $property = $Object.PSObject.Properties[$Name]
    if ($null -eq $property) { throw ('Gateway evidence field is missing: ' + $Name) }
    return $property.Value
}

function Get-LocalAIGatewayRequiredRuntimeBuilds {
    return @{
        KoboldCpp = '6943814a54ffdbf7b28d9097882cce866bbca237c35598ba91881932bf2234ac'
        'RustingStrata-1.8.9-Vulkan' = 'a5947afc4747dee51e3dd86ab2dfbcb212ec3aba84a6e8c799a03814d6ae38a6'
    }
}

function Test-LocalAIGatewayRuntimeBuildMap {
    param(
        [Parameter(Mandatory=$true)]$RuntimeBuilds,
        [Parameter(Mandatory=$true)]$ExpectedRuntimeBuilds,
        [Parameter(Mandatory=$true)][string]$FieldName
    )
    $requiredIds = @('KoboldCpp','RustingStrata-1.8.9-Vulkan')
    foreach ($runtimeId in $requiredIds) {
        if ($RuntimeBuilds -is [System.Collections.IDictionary]) {
            if (-not $RuntimeBuilds.Contains($runtimeId)) { throw ($FieldName + ' is missing runtime identity: ' + $runtimeId) }
            $actualValue = $RuntimeBuilds[$runtimeId]
        }
        else {
            $runtimeProperty = $RuntimeBuilds.PSObject.Properties[$runtimeId]
            if ($null -eq $runtimeProperty) { throw ($FieldName + ' is missing runtime identity: ' + $runtimeId) }
            $actualValue = $runtimeProperty.Value
        }
        if ($ExpectedRuntimeBuilds -is [System.Collections.IDictionary]) {
            if (-not $ExpectedRuntimeBuilds.Contains($runtimeId)) { throw 'Signed policy is missing a required runtime identity.' }
            $expectedValue = $ExpectedRuntimeBuilds[$runtimeId]
        }
        else {
            $expectedProperty = $ExpectedRuntimeBuilds.PSObject.Properties[$runtimeId]
            if ($null -eq $expectedProperty) { throw 'Signed policy is missing a required runtime identity.' }
            $expectedValue = $expectedProperty.Value
        }
        $actual = ([string]$actualValue).ToLowerInvariant()
        $expected = ([string]$expectedValue).ToLowerInvariant()
        if ($actual -notmatch '^[0-9a-f]{64}$' -or $actual -ne $expected) {
            throw ($FieldName + ' runtime binary identity differs for ' + $runtimeId + '.')
        }
    }
    if ($RuntimeBuilds -is [System.Collections.IDictionary]) {
        if ($RuntimeBuilds.Count -ne $requiredIds.Count) { throw ($FieldName + ' contains an unexpected runtime identity.') }
    }
    else {
        if (@($RuntimeBuilds.PSObject.Properties).Count -ne $requiredIds.Count) { throw ($FieldName + ' contains an unexpected runtime identity.') }
    }
    return $true
}

function Get-LocalAIGatewayVerifiedEvidenceArtifact {
    param(
        [Parameter(Mandatory=$true)][string]$WorkspaceRoot,
        [Parameter(Mandatory=$true)][string]$EvidenceRootRelativePath,
        [Parameter(Mandatory=$true)]$Descriptor,
        [Parameter(Mandatory=$true)][string]$ExpectedEvidenceType,
        [Parameter(Mandatory=$true)]$Policy,
        [Parameter(Mandatory=$true)][DateTimeOffset]$VerifiedAtUtc,
        [Parameter(Mandatory=$true)][DateTimeOffset]$NowUtc,
        [Parameter(Mandatory=$true)][int]$MaximumAgeHours
    )
    $relativePath = [string](Get-LocalAIGatewayEvidenceField -Object $Descriptor -Name 'RelativePath')
    $expectedLength = [Int64](Get-LocalAIGatewayEvidenceField -Object $Descriptor -Name 'ByteLength')
    $expectedHash = ([string](Get-LocalAIGatewayEvidenceField -Object $Descriptor -Name 'Sha256')).ToLowerInvariant()
    $expectedRunId = [string](Get-LocalAIGatewayEvidenceField -Object $Descriptor -Name 'RunId')
    $expectedEvidenceId = [string](Get-LocalAIGatewayEvidenceField -Object $Descriptor -Name 'EvidenceId')
    if ($expectedLength -le 0 -or $expectedHash -notmatch '^[0-9a-f]{64}$' -or [string]::IsNullOrWhiteSpace($expectedRunId) -or [string]::IsNullOrWhiteSpace($expectedEvidenceId)) {
        throw 'Signed Gateway evidence descriptor is incomplete or invalid.'
    }

    $path = Get-LocalAIGatewayContainedEvidenceFile -WorkspaceRoot $WorkspaceRoot -EvidenceRootRelativePath $EvidenceRootRelativePath -EvidenceRelativePath $relativePath
    $bytes = [System.IO.File]::ReadAllBytes($path)
    if ([Int64]$bytes.LongLength -ne $expectedLength) {
        throw 'Gateway evidence artifact byte length differs from its signed descriptor.'
    }
    $actualHash = Get-LocalAIGatewaySha256FromBytes -Bytes $bytes
    if ($actualHash -ne $expectedHash) {
        throw 'Gateway evidence artifact bytes differ from their signed SHA-256 descriptor.'
    }

    $utf8 = New-Object System.Text.UTF8Encoding -ArgumentList @($false,$true)
    try { $json = $utf8.GetString($bytes) }
    catch { throw 'Gateway evidence artifact is not valid strict UTF-8.' }
    try { $evidence = ConvertFrom-Json -InputObject $json -ErrorAction Stop }
    catch { throw 'Gateway evidence artifact is not valid JSON.' }

    if ([int](Get-LocalAIGatewayEvidenceField -Object $evidence -Name 'SchemaVersion') -ne 1) {
        throw 'Gateway evidence artifact schema is unsupported.'
    }
    if ([string](Get-LocalAIGatewayEvidenceField -Object $evidence -Name 'EvidenceId') -ne $expectedEvidenceId -or [string](Get-LocalAIGatewayEvidenceField -Object $evidence -Name 'RunId') -ne $expectedRunId) {
        throw 'Gateway evidence artifact identity does not match its signed descriptor.'
    }
    if ([string](Get-LocalAIGatewayEvidenceField -Object $evidence -Name 'EvidenceType') -ne $ExpectedEvidenceType -or [string](Get-LocalAIGatewayEvidenceField -Object $evidence -Name 'Outcome') -ne 'PASS') {
        throw 'Gateway evidence artifact does not prove the required positive/negative PASS test.'
    }
    if ([string](Get-LocalAIGatewayEvidenceField -Object $evidence -Name 'PolicyRevision') -ne [string]$Policy.PolicyRevision) {
        throw 'Gateway evidence artifact policy revision differs from its signed policy.'
    }
    if ([string](Get-LocalAIGatewayEvidenceField -Object $evidence -Name 'WindowsBuild') -ne [string]$Policy.VerifiedWindowsBuild) {
        throw 'Gateway evidence artifact Windows build differs from its signed policy.'
    }
    if ([string](Get-LocalAIGatewayEvidenceField -Object $evidence -Name 'GatewayCommitSha') -ne [string]$Policy.GatewayCommitSha -or [string](Get-LocalAIGatewayEvidenceField -Object $evidence -Name 'GatewayScriptSha256') -ne [string]$Policy.GatewayScriptSha256) {
        throw 'Gateway evidence artifact Gateway build identity differs from its signed policy.'
    }

    $artifactRuntimeBuilds = Get-LocalAIGatewayEvidenceField -Object $evidence -Name 'RuntimeBuilds'
    Test-LocalAIGatewayRuntimeBuildMap -RuntimeBuilds $artifactRuntimeBuilds -ExpectedRuntimeBuilds $Policy.RuntimeBuilds -FieldName 'Evidence RuntimeBuilds' | Out-Null

    $testedRuntimeIds = @(Get-LocalAIGatewayEvidenceField -Object $evidence -Name 'TestedRuntimeIds')
    $requiredRuntimeIds = @('KoboldCpp','RustingStrata-1.8.9-Vulkan')
    foreach ($runtimeId in $requiredRuntimeIds) {
        if ($testedRuntimeIds -notcontains $runtimeId) { throw ('Gateway evidence did not test supported runtime: ' + $runtimeId) }
    }
    if ($testedRuntimeIds.Count -ne $requiredRuntimeIds.Count) {
        throw 'Gateway evidence contains an unexpected runtime identity.'
    }

    $testedAt = ConvertTo-LocalAIGatewayUtcTimestamp -Value ([string](Get-LocalAIGatewayEvidenceField -Object $evidence -Name 'TestedAtUtc')) -FieldName 'Evidence TestedAtUtc'
    if ($testedAt -gt $VerifiedAtUtc.AddMinutes(5) -or $testedAt -gt $NowUtc.AddMinutes(5) -or $testedAt -lt $NowUtc.AddHours(-$MaximumAgeHours)) {
        throw 'Gateway evidence artifact is future-dated or stale.'
    }

    if ($ExpectedEvidenceType -eq 'GatewayPositiveRoutesAccepted') {
        $testedRoutes = @(Get-LocalAIGatewayEvidenceField -Object $evidence -Name 'TestedRoutes')
        $requiredRoutes = @(
            'KoboldCpp|/v1/chat/completions',
            'KoboldCpp|/api/v1/generate',
            'RustingStrata-1.8.9-Vulkan|/v1/chat/completions'
        )
        foreach ($route in $requiredRoutes) {
            if ($testedRoutes -notcontains $route) { throw ('Positive Gateway evidence omitted supported route: ' + $route) }
        }
        if ($testedRoutes.Count -ne $requiredRoutes.Count) { throw 'Positive Gateway evidence contains an unexpected route.' }
    }
    else {
        $unauthorizedClientBlocked = Get-LocalAIGatewayEvidenceField -Object $evidence -Name 'UnauthorizedClientBlocked'
        if ($unauthorizedClientBlocked -isnot [bool] -or $unauthorizedClientBlocked -ne $true) {
            throw 'Negative Gateway evidence field UnauthorizedClientBlocked must be a JSON Boolean with value true.'
        }
        $deniedRuntimeIds = @(Get-LocalAIGatewayEvidenceField -Object $evidence -Name 'DeniedRuntimeIds')
        foreach ($runtimeId in $requiredRuntimeIds) {
            if ($deniedRuntimeIds -notcontains $runtimeId) { throw ('Negative Gateway evidence omitted direct-client denial for runtime: ' + $runtimeId) }
        }
        if ($deniedRuntimeIds.Count -ne $requiredRuntimeIds.Count) {
            throw 'Negative Gateway evidence contains an unexpected runtime identity.'
        }
    }
    return [pscustomobject]@{
        EvidenceId=$expectedEvidenceId
        RunId=$expectedRunId
        EvidenceType=$ExpectedEvidenceType
        RelativePath=$relativePath
        ByteLength=$expectedLength
        Sha256=$actualHash
        TestedAtUtc=$testedAt
    }
}

function Test-LocalAIGatewayEvidencePairDistinct {
    param(
        [Parameter(Mandatory=$true)]$Positive,
        [Parameter(Mandatory=$true)]$Negative
    )
    if ([string]$Positive.EvidenceId -eq [string]$Negative.EvidenceId -or
        [string]$Positive.RunId -eq [string]$Negative.RunId -or
        [string]::Equals([string]$Positive.RelativePath,[string]$Negative.RelativePath,[System.StringComparison]::OrdinalIgnoreCase)) {
        throw 'Positive and negative Gateway evidence must be distinct immutable artifacts from distinct runs.'
    }
    return $true
}

function Test-LocalAIGatewayPolicyWindow {
    param(
        [Parameter(Mandatory=$true)][string]$VerifiedAtUtc,
        [Parameter(Mandatory=$true)][string]$ExpiresAtUtc,
        [Parameter(Mandatory=$true)][int]$MaximumAgeHours,
        [Parameter(Mandatory=$true)][DateTimeOffset]$NowUtc
    )
    if ($MaximumAgeHours -lt 1 -or $MaximumAgeHours -gt 168) {
        throw 'Gateway evidence maximum age must be between 1 and 168 hours.'
    }
    $verifiedAt = ConvertTo-LocalAIGatewayUtcTimestamp -Value $VerifiedAtUtc -FieldName 'Policy VerifiedAtUtc'
    $expiresAt = ConvertTo-LocalAIGatewayUtcTimestamp -Value $ExpiresAtUtc -FieldName 'Policy ExpiresAtUtc'
    if ($verifiedAt -gt $NowUtc.AddMinutes(5) -or $verifiedAt -lt $NowUtc.AddHours(-$MaximumAgeHours)) {
        throw 'Gateway endpoint enforcement verification is stale or future-dated.'
    }
    if ($expiresAt -le $NowUtc -or $expiresAt -gt $verifiedAt.AddHours($MaximumAgeHours)) {
        throw 'Gateway endpoint enforcement policy is expired or has an invalid expiry interval.'
    }
    return [pscustomobject]@{VerifiedAtUtc=$verifiedAt;ExpiresAtUtc=$expiresAt}
}

function Import-LocalAIGatewayAuthenticatedPolicy {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [Parameter(Mandatory=$true)][string]$ExpectedThumbprint,
        [scriptblock]$PolicyImporterForTest
    )

    $policyStream = $null
    try {
        $beforeOpen = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
        if ($beforeOpen.PSIsContainer -or (($beforeOpen.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0)) {
            throw 'Runtime endpoint enforcement policy must be a regular, non-reparse file.'
        }

        # Keep a read-only handle that permits concurrent readers but denies every writer
        # and deleter for the entire Authenticode-verify / PSD1-parse interval.
        $policyStream = [System.IO.File]::Open(
            $Path,
            [System.IO.FileMode]::Open,
            [System.IO.FileAccess]::Read,
            [System.IO.FileShare]::Read
        )
        if ($policyStream.Length -le 0 -or $policyStream.Length -gt 1048576) {
            throw 'Runtime endpoint enforcement policy is empty or exceeds the 1 MiB signed-policy limit.'
        }

        $whileLocked = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
        if ($whileLocked.PSIsContainer -or (($whileLocked.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0)) {
            throw 'Runtime endpoint enforcement policy changed to a reparse point while it was opened.'
        }
        if ([Int64]$whileLocked.Length -ne [Int64]$policyStream.Length) {
            throw 'Runtime endpoint enforcement policy length changed while acquiring the verification lock.'
        }

        $policySignature = Get-AuthenticodeSignature -FilePath $Path
        if ($policySignature.Status -ne 'Valid') {
            throw 'Runtime endpoint enforcement policy Authenticode signature is invalid.'
        }
        Test-LocalAIGatewaySignerCertificate -Certificate $policySignature.SignerCertificate -ExpectedThumbprint $ExpectedThumbprint -Purpose 'Runtime endpoint enforcement policy' | Out-Null

        $signedLength = [int]$policyStream.Length
        $signedBytes = New-Object byte[] $signedLength
        $policyStream.Position = 0
        $offset = 0
        while ($offset -lt $signedLength) {
            $read = $policyStream.Read($signedBytes,$offset,$signedLength - $offset)
            if ($read -le 0) {
                throw 'Runtime endpoint enforcement policy was truncated while reading the authenticated bytes.'
            }
            $offset += $read
        }
        $signedHash = Get-LocalAIGatewaySha256FromBytes -Bytes $signedBytes

        # Production always invokes the module-qualified safe PSD1 importer. The optional
        # delegate exists only for the deterministic CI replacement-race injection test.
        if ($null -ne $PolicyImporterForTest) {
            $policy = & $PolicyImporterForTest $Path
        }
        else {
            $policy = Microsoft.PowerShell.Utility\Import-PowerShellDataFile -Path $Path
        }

        if ($null -eq $policy) {
            throw 'Runtime endpoint enforcement policy parser returned no data.'
        }
        if ([Int64]$policyStream.Length -ne [Int64]$signedLength) {
            throw 'Runtime endpoint enforcement policy length changed before PSD1 parsing completed.'
        }

        $afterBytes = New-Object byte[] $signedLength
        $policyStream.Position = 0
        $offset = 0
        while ($offset -lt $signedLength) {
            $read = $policyStream.Read($afterBytes,$offset,$signedLength - $offset)
            if ($read -le 0) {
                throw 'Runtime endpoint enforcement policy could not be re-read after PSD1 parsing.'
            }
            $offset += $read
        }
        for ($index = 0; $index -lt $signedLength; $index++) {
            if ($signedBytes[$index] -ne $afterBytes[$index]) {
                throw 'Runtime endpoint enforcement policy bytes changed between Authenticode verification and PSD1 parsing.'
            }
        }

        return [pscustomobject]@{
            Policy = $policy
            PolicyByteLength = [Int64]$signedLength
            PolicySha256 = $signedHash
        }
    }
    finally {
        if ($null -ne $policyStream) {
            $policyStream.Dispose()
        }
    }
}

function Test-LocalAIGatewayNoBypassGate {
    param([Parameter(Mandatory=$true)][string]$WorkspaceRoot)

    if (-not (Get-Command Get-LocalAIHgcEnrollmentTrust -ErrorAction SilentlyContinue)) {
        throw 'HGC trust verification is unavailable; no-bypass gate cannot be trusted.'
    }
    $enrollmentContext = Get-LocalAIHgcEnrollmentTrust -WorkspaceRoot $WorkspaceRoot
    $trustSigner = ([string]$enrollmentContext.Trust.PackageSignerThumbprint -replace '\s','').ToUpperInvariant()
    $gatewaySignature = Get-AuthenticodeSignature -FilePath $script:LocalAIGatewaySourcePath
    $trustPath = Join-Path $WorkspaceRoot 'Config\Trust\CoordinationReleaseTrust.psd1'
    if (-not (Test-Path -LiteralPath $trustPath -PathType Leaf)) {
        throw 'The existing package release trust file is absent; no-bypass verification is unavailable.'
    }
    $trustSignature = Get-AuthenticodeSignature -FilePath $trustPath
    if ($gatewaySignature.Status -ne 'Valid' -or $trustSignature.Status -ne 'Valid') {
        throw 'The running Gateway and existing release trust file must both have valid Authenticode signatures.'
    }
    Test-LocalAIGatewaySignerCertificate -Certificate $gatewaySignature.SignerCertificate -ExpectedThumbprint $trustSigner -Purpose 'Generation Gateway' | Out-Null
    Test-LocalAIGatewaySignerCertificate -Certificate $trustSignature.SignerCertificate -ExpectedThumbprint $trustSigner -Purpose 'Coordination release trust' | Out-Null

    $root = [System.IO.Path]::GetFullPath($WorkspaceRoot)
    $policyPath = Join-Path $root 'Config\Trust\RuntimeEndpointEnforcement.psd1'
    if (-not (Test-Path -LiteralPath $policyPath -PathType Leaf)) {
        throw 'Signed RuntimeEndpointEnforcement.psd1 is absent. Direct runtime endpoints remain unsupported; generation is blocked.'
    }
    $policyLoad = Import-LocalAIGatewayAuthenticatedPolicy -Path $policyPath -ExpectedThumbprint $trustSigner
    $policy = $policyLoad.Policy
    if ([int]$policy.SchemaVersion -ne 1 -or [string]$policy.EnforcementId -ne 'LOCALAI_RUNTIME_ENDPOINT_ENFORCEMENT' -or [string]$policy.State -ne 'TargetVerified') {
        throw 'Runtime endpoint enforcement policy identity, schema or state is invalid.'
    }
    foreach ($field in @('PolicyRevision','VerifiedWindowsBuild','GatewayCommitSha','GatewayScriptSha256','EvidenceRootRelativePath','VerifiedAtUtc','ExpiresAtUtc','EvidenceMaxAgeHours')) {
        if ($null -eq $policy[$field] -or [string]::IsNullOrWhiteSpace([string]$policy[$field])) {
            throw ('Runtime endpoint enforcement policy is incomplete: ' + $field)
        }
    }
    if ([string]$policy.PolicyRevision -notmatch '^[A-Za-z0-9._-]{1,64}$' -or [string]$policy.GatewayCommitSha -notmatch '^[0-9a-fA-F]{40}$' -or [string]$policy.GatewayScriptSha256 -notmatch '^[0-9a-fA-F]{64}$') {
        throw 'Runtime endpoint enforcement policy build identity is malformed.'
    }
    $gatewayBytes = [System.IO.File]::ReadAllBytes($script:LocalAIGatewaySourcePath)
    if ((Get-LocalAIGatewaySha256FromBytes -Bytes $gatewayBytes) -ne ([string]$policy.GatewayScriptSha256).ToLowerInvariant()) {
        throw 'Signed policy Gateway script hash does not match the executing Gateway bytes.'
    }
    $os = Get-CimInstance -ClassName Win32_OperatingSystem -Property BuildNumber -ErrorAction Stop
    if ([string]$policy.VerifiedWindowsBuild -ne [string]$os.BuildNumber) {
        throw 'Gateway no-bypass evidence was verified on a different Windows build.'
    }
    $requiredRuntimeBuilds = Get-LocalAIGatewayRequiredRuntimeBuilds
    Test-LocalAIGatewayRuntimeBuildMap -RuntimeBuilds $policy.RuntimeBuilds -ExpectedRuntimeBuilds $requiredRuntimeBuilds -FieldName 'Policy RuntimeBuilds' | Out-Null

    $maximumAgeHours = [int]$policy.EvidenceMaxAgeHours
    $now = [DateTimeOffset]::UtcNow
    $policyWindow = Test-LocalAIGatewayPolicyWindow -VerifiedAtUtc ([string]$policy.VerifiedAtUtc) -ExpiresAtUtc ([string]$policy.ExpiresAtUtc) -MaximumAgeHours $maximumAgeHours -NowUtc $now
    $verifiedAt = $policyWindow.VerifiedAtUtc
    $expiresAt = $policyWindow.ExpiresAtUtc
    if (-not ($policy.Evidence -is [System.Collections.IDictionary])) {
        throw 'Gateway endpoint enforcement policy has no signed evidence descriptor map.'
    }
    if (-not $policy.Evidence.Contains('Positive') -or -not $policy.Evidence.Contains('Negative')) {
        throw 'Gateway endpoint enforcement policy must contain both positive and negative evidence descriptors.'
    }

    $positive = Get-LocalAIGatewayVerifiedEvidenceArtifact -WorkspaceRoot $root -EvidenceRootRelativePath ([string]$policy.EvidenceRootRelativePath) -Descriptor $policy.Evidence.Positive -ExpectedEvidenceType 'GatewayPositiveRoutesAccepted' -Policy $policy -VerifiedAtUtc $verifiedAt -NowUtc $now -MaximumAgeHours $maximumAgeHours
    $negative = Get-LocalAIGatewayVerifiedEvidenceArtifact -WorkspaceRoot $root -EvidenceRootRelativePath ([string]$policy.EvidenceRootRelativePath) -Descriptor $policy.Evidence.Negative -ExpectedEvidenceType 'UnauthorizedDirectRuntimeDenied' -Policy $policy -VerifiedAtUtc $verifiedAt -NowUtc $now -MaximumAgeHours $maximumAgeHours
    Test-LocalAIGatewayEvidencePairDistinct -Positive $positive -Negative $negative | Out-Null

    return [pscustomobject]@{
        State='TargetVerified'
        PolicyRevision=[string]$policy.PolicyRevision
        VerifiedWindowsBuild=[string]$policy.VerifiedWindowsBuild
        GatewayCommitSha=[string]$policy.GatewayCommitSha
        GatewayScriptSha256=[string]$policy.GatewayScriptSha256
        PositiveTestRunId=$positive.RunId
        NegativeTestRunId=$negative.RunId
        PositiveEvidenceSha256=$positive.Sha256
        NegativeEvidenceSha256=$negative.Sha256
        VerifiedAtUtc=$verifiedAt.ToString('o')
        ExpiresAtUtc=$expiresAt.ToString('o')
    }
}

function Get-LocalAIGatewayRuntimeEndpoint {
    param(
        [Parameter(Mandatory=$true)][string]$WorkspaceRoot,
        [Parameter(Mandatory=$true)][ValidateSet('KoboldCpp','RustingStrata-1.8.9-Vulkan')][string]$RuntimeId,
        [Parameter(Mandatory=$true)][string]$Route
    )

    if (-not (Test-LocalAIGatewayRoutePolicy -RuntimeId $RuntimeId -Route $Route)) {
        throw ('Gateway route is not authorized for ' + $RuntimeId + ': ' + $Route)
    }

    $root = [System.IO.Path]::GetFullPath($WorkspaceRoot)
    $port = 0
    $exeRelative = ''
    $expectedSha256 = ''
    $runtimeBuildPins = Get-LocalAIGatewayRequiredRuntimeBuilds

    switch ($RuntimeId) {
        'KoboldCpp' {
            $configPath = Join-Path $root 'Config\Launcher.json'
            if (-not (Test-Path -LiteralPath $configPath -PathType Leaf)) {
                throw 'Launcher.json is missing; the KoboldCpp listener endpoint cannot be resolved.'
            }
            $config = Get-Content -LiteralPath $configPath -Raw -Encoding UTF8 | ConvertFrom-Json
            $port = 5001
            $expectedSha256 = [string]$runtimeBuildPins['KoboldCpp']
            if ($null -ne $config.PSObject.Properties['KoboldCppPort']) { $port = [int]$config.KoboldCppPort }
            $exeRelative = [string]$config.KoboldCppExecutable
            if ([string]::IsNullOrWhiteSpace($exeRelative)) { $exeRelative = 'Applications\KoboldCpp\koboldcpp-nocuda.exe' }
            if ($port -lt 1024 -or $port -gt 65535) { throw 'Launcher.json contains an invalid KoboldCpp port.' }
        }
        'RustingStrata-1.8.9-Vulkan' {
            $port = 8081
            $exeRelative = 'Applications\Other\RustingStrata\v1.8.9\rustingstrata.exe'
            $expectedSha256 = [string]$runtimeBuildPins['RustingStrata-1.8.9-Vulkan']
        }
    }

    if ([System.IO.Path]::IsPathRooted($exeRelative) -or $exeRelative -match '(^|[\\/])\.\.([\\/]|$)') {
        throw 'Runtime executable configuration contains a rooted or traversing path.'
    }
    $exePath = [System.IO.Path]::GetFullPath((Join-Path $root $exeRelative))
    $prefix = $root.TrimEnd('\') + '\'
    if (-not $exePath.StartsWith($prefix,[System.StringComparison]::OrdinalIgnoreCase)) {
        throw 'Runtime executable path escaped the LocalAI workspace.'
    }
    if (-not (Test-Path -LiteralPath $exePath -PathType Leaf)) {
        throw ('Exact configured runtime executable is missing: ' + $exeRelative)
    }

    if (-not (Get-Command Get-NetTCPConnection -ErrorAction SilentlyContinue)) {
        throw 'Get-NetTCPConnection is unavailable; listener identity cannot be proven.'
    }
    $listeners = @(Get-NetTCPConnection -State Listen -LocalPort $port -ErrorAction Stop)
    $nonLoopback = @($listeners | Where-Object { $_.LocalAddress -notin @('127.0.0.1','::1') })
    if ($nonLoopback.Count -gt 0) { throw ('Runtime listener on port ' + $port + ' is not loopback-only; generation is blocked.') }
    $listenerPids = @($listeners | Where-Object { $_.LocalAddress -in @('127.0.0.1','::1') } | Select-Object -ExpandProperty OwningProcess -Unique)
    if ($listenerPids.Count -ne 1) { throw ('Expected exactly one loopback listener owner on port ' + $port + '; observed ' + $listenerPids.Count + '.') }

    $process = Get-CimInstance -ClassName Win32_Process -Filter ('ProcessId = {0}' -f [int]$listenerPids[0]) -Property ProcessId,ParentProcessId,SessionId,ExecutablePath,CreationDate -ErrorAction Stop
    if ($null -eq $process -or [string]::IsNullOrWhiteSpace([string]$process.ExecutablePath)) {
        throw 'Loopback listener process executable identity is unavailable.'
    }
    $actualExePath = [System.IO.Path]::GetFullPath([string]$process.ExecutablePath)
    $currentIdentity = Get-LocalAIHgcCurrentIdentity
    $processOwner = $null
    try { $processOwner = Invoke-CimMethod -InputObject $process -MethodName GetOwnerSid -ErrorAction Stop } catch { throw 'Runtime listener OwnerSid could not be read; dispatch is blocked.' }
    if ($null -eq $processOwner -or [int]$processOwner.ReturnValue -ne 0 -or [string]$processOwner.Sid -ne [string]$currentIdentity.OwnerSid) {
        throw 'Runtime listener OwnerSid does not match the authenticated LocalAI owner SID.'
    }
    if ([int]$process.SessionId -ne [int]$currentIdentity.SessionId) {
        throw 'Runtime listener is not in the authenticated interactive OwnerSid session.'
    }
    if (-not [string]::Equals($actualExePath,$exePath,[System.StringComparison]::OrdinalIgnoreCase)) {
        throw ('Loopback listener does not belong to the exact configured runtime executable. Expected ' + $exeRelative + '.')
    }

    $runtimeSha256 = (Get-FileHash -LiteralPath $exePath -Algorithm SHA256 -ErrorAction Stop).Hash.ToLowerInvariant()
    if (-not [string]::IsNullOrWhiteSpace($expectedSha256) -and $runtimeSha256 -ne $expectedSha256) {
        throw 'RustingStrata v1.8.9 executable SHA-256 differs from the PM31 pin.'
    }
    $creationFileTime = [Int64]([datetime]$process.CreationDate).ToUniversalTime().ToFileTimeUtc()
    $uri = [System.UriBuilder]::new('http','127.0.0.1',$port,$Route)

    return [pscustomobject]@{
        RuntimeId=$RuntimeId
        Uri=$uri.Uri
        Route=$Route
        Port=$port
        ListenerProcessId=[int]$process.ProcessId
        ListenerParentProcessId=[int]$process.ParentProcessId
        ListenerSessionId=[int]$process.SessionId
        ListenerCreationFileTimeUtc=$creationFileTime
        ExecutableRelativePath=$exeRelative
        ExecutableSha256=$runtimeSha256
        ListenerAddress='127.0.0.1'
        ListenerIdentityStatus='VerifiedByLoopbackListenerAndExactExecutablePath'
    }
}

function Get-LocalAIGatewaySha256 {
    param([Parameter(Mandatory=$true)][byte[]]$Bytes)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash($Bytes))).Replace('-','').ToLowerInvariant() }
    finally { $sha.Dispose() }
}

function Read-LocalAIGatewayResponse {
    param([Parameter(Mandatory=$true)][System.Net.WebResponse]$Response)
    $source = $null
    $memory = $null
    try {
        $source = $Response.GetResponseStream()
        $memory = New-Object System.IO.MemoryStream
        if ($null -ne $source) { $source.CopyTo($memory) }
        $bytes = $memory.ToArray()
        $http = $Response -as [System.Net.HttpWebResponse]
        return [pscustomobject]@{
            Bytes=$bytes
            Text=[System.Text.Encoding]::UTF8.GetString($bytes)
            Sha256=(Get-LocalAIGatewaySha256 -Bytes $bytes)
            StatusCode=$(if ($null -ne $http) { [int]$http.StatusCode } else { 0 })
            StatusDescription=$(if ($null -ne $http) { [string]$http.StatusDescription } else { '' })
        }
    }
    finally {
        if ($null -ne $source) { $source.Dispose() }
        if ($null -ne $memory) { $memory.Dispose() }
    }
}

function Get-LocalAIGatewayWebExceptionResponse {
    param([Parameter(Mandatory=$true)][System.Exception]$Exception)
    $candidate = $Exception
    while ($null -ne $candidate -and $candidate -isnot [System.Net.WebException]) {
        $candidate = $candidate.InnerException
    }
    if ($null -eq $candidate -or $null -eq $candidate.Response) { return $null }
    try { return (Read-LocalAIGatewayResponse -Response $candidate.Response) }
    finally { $candidate.Response.Dispose() }
}

function Invoke-LocalAIGenerationThroughGateway {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$WorkspaceRoot,
        [Parameter(Mandatory=$true)][ValidateSet('KoboldCpp','RustingStrata-1.8.9-Vulkan')][string]$RuntimeId,
        [Parameter(Mandatory=$true)][string]$Route,
        [Parameter(Mandatory=$true)]$Request,
        [Parameter(Mandatory=$true)]$Origin,
        [ValidateRange(1,3600)][int]$TimeoutSeconds=3600,
        [string]$ApiKey='',
        [AllowNull()]$BenchmarkSessionLease=$null
    )

    if ($ApiKey.IndexOf([char]13) -ge 0 -or $ApiKey.IndexOf([char]10) -ge 0) {
        throw 'Runtime API key contains an invalid line break.'
    }

    # A signed, exact-Windows-build target-verification receipt is mandatory.
    # CI/source presence alone cannot claim no-bypass or direct-client denial.
    $noBypassEvidence = Test-LocalAIGatewayNoBypassGate -WorkspaceRoot $WorkspaceRoot
    # Endpoint/path/listener checks are pre-dispatch checks. They do not call
    # runtime APIs and cannot substitute for the signed no-bypass gate.
    $endpoint = Get-LocalAIGatewayRuntimeEndpoint -WorkspaceRoot $WorkspaceRoot -RuntimeId $RuntimeId -Route $Route
    $json = ConvertTo-Json -InputObject $Request -Depth 40 -Compress
    $requestBytes = (New-Object System.Text.UTF8Encoding($false)).GetBytes($json)
    if ($requestBytes.Length -lt 2 -or $requestBytes.Length -gt 104857600) {
        throw 'Generation request body is empty or exceeds the 100 MiB hard safety limit.'
    }
    $payloadHash = Get-LocalAIGatewaySha256 -Bytes $requestBytes

    $boundOrigin = [ordered]@{}
    foreach ($property in $Origin.PSObject.Properties) { $boundOrigin[[string]$property.Name] = $property.Value }
    $boundOrigin['RuntimeId'] = $RuntimeId
    $boundOrigin['RuntimeIdentity'] = [pscustomobject]@{
        ListenerProcessId=$endpoint.ListenerProcessId
        ListenerCreationFileTimeUtc=$endpoint.ListenerCreationFileTimeUtc
        ListenerSessionId=$endpoint.ListenerSessionId
        ListenerAddress=$endpoint.ListenerAddress
        ExecutableRelativePath=$endpoint.ExecutableRelativePath
        ExecutableSha256=$endpoint.ExecutableSha256
        Route=$Route
        Uri=$endpoint.Uri.AbsoluteUri
    }

    $isBenchmark = ([string]$boundOrigin.OriginKind -in @('BenchmarkCampaign','FormalQualification'))
    if ($isBenchmark -and $null -eq $BenchmarkSessionLease) {
        throw 'Benchmark generation requires the active HGC BenchmarkSession lease. Direct benchmark transport is unavailable.'
    }
    if (-not $isBenchmark -and $null -ne $BenchmarkSessionLease) {
        throw 'A benchmark-session lease cannot be used for an interactive/workflow origin.'
    }
    if ($isBenchmark) {
        Assert-LocalAIHgcBenchmarkLeaseOwnerThread -Lease $BenchmarkSessionLease
        $lease = $BenchmarkSessionLease
    } else {
        $admission = Acquire-LocalAIInteractiveGenerationLease -WorkspaceRoot ([System.IO.Path]::GetFullPath($WorkspaceRoot)) -Origin ([pscustomobject]$boundOrigin) -PayloadSha256 $payloadHash
        if ($admission.Status -ne 'Admitted' -or $null -eq $admission.Lease) {
            $failure = [System.InvalidOperationException]::new(('Gateway admission {0}: {1}' -f $admission.Status,$admission.Reason))
            $failure.Data['HgcAdmission'] = $admission
            throw $failure
        }
        $lease = $admission.Lease
    }
    $dispatch = $null
    $requestStream = $null
    $response = $null
    $finalized = $false
    try {
        # HGC allocates DispatchId at actual HTTP generation transport entry.
        if ($isBenchmark) {
            $dispatch = Start-LocalAIHgcBenchmarkHttpDispatch -SessionLease $lease -Origin ([pscustomobject]$boundOrigin) -Route $Route -PayloadSha256 $payloadHash
        } else {
            $dispatch = Start-LocalAIHgcHttpDispatch -Lease $lease -Route $Route
        }
        $webRequest = [System.Net.HttpWebRequest]::Create($endpoint.Uri)
        $webRequest.Method = 'POST'
        $webRequest.ContentType = 'application/json; charset=utf-8'
        $webRequest.Accept = 'application/json'
        $webRequest.UserAgent = 'LocalAI-FirstRC-GenerationGateway/1'
        $webRequest.Timeout = $TimeoutSeconds * 1000
        $webRequest.ReadWriteTimeout = $TimeoutSeconds * 1000
        $webRequest.AllowAutoRedirect = $false
        $webRequest.Proxy = $null
        $webRequest.ContentLength = [Int64]$requestBytes.Length
        if (-not [string]::IsNullOrWhiteSpace($ApiKey)) {
            $webRequest.Headers[[System.Net.HttpRequestHeader]::Authorization] = 'Bearer ' + $ApiKey
        }

        $requestStream = $webRequest.GetRequestStream()
        $requestStream.Write($requestBytes,0,$requestBytes.Length)
        $requestStream.Flush()
        $requestStream.Dispose()
        $requestStream = $null

        if ($isBenchmark) {
            [void](Record-LocalAIHgcBenchmarkRequestBytesCommitted -SessionLease $lease -ByteCount $requestBytes.Length)
        } else {
            [void](Record-LocalAIHgcHttpRequestBytesCommitted -Lease $lease -ByteCount $requestBytes.Length)
        }

        try { $response = [System.Net.HttpWebResponse]$webRequest.GetResponse() }
        catch [System.Net.WebException] {
            $failedResponse = Get-LocalAIGatewayWebExceptionResponse -Exception $_.Exception
            if ($null -eq $failedResponse) { throw }
            $terminal = 'HTTP-response:' + [string]$failedResponse.StatusCode + ':' + [string]$failedResponse.Sha256
            if ($isBenchmark) {
                [void](Complete-LocalAIHgcBenchmarkHttpDispatch -SessionLease $lease -Outcome TerminalFailure -ResponseSha256 $failedResponse.Sha256 -TerminalEvidenceRef $terminal -ErrorSummary ('HTTP ' + $failedResponse.StatusCode + ' ' + $failedResponse.StatusDescription))
            } else {
                [void](Complete-LocalAIInteractiveGenerationLease -Lease $lease -Outcome TerminalFailure -ResponseSha256 $failedResponse.Sha256 -TerminalEvidenceRef $terminal -ErrorSummary ('HTTP ' + $failedResponse.StatusCode + ' ' + $failedResponse.StatusDescription))
            }
            $finalized = $true
            $error = [System.InvalidOperationException]::new(('Runtime returned terminal HTTP status {0} {1}.' -f $failedResponse.StatusCode,$failedResponse.StatusDescription))
            $error.Data['HttpStatus'] = $failedResponse.StatusCode
            $error.Data['ResponseBody'] = $failedResponse.Text
            $error.Data['DispatchId'] = $dispatch.DispatchId
            throw $error
        }

        $data = Read-LocalAIGatewayResponse -Response $response
        $response.Dispose()
        $response = $null
        $parsed = $null
        try { $parsed = $data.Text | ConvertFrom-Json -ErrorAction Stop }
        catch {
            $terminal = 'HTTP-malformed-json:' + [string]$data.StatusCode + ':' + [string]$data.Sha256
            if ($isBenchmark) {
                [void](Complete-LocalAIHgcBenchmarkHttpDispatch -SessionLease $lease -Outcome TerminalFailure -ResponseSha256 $data.Sha256 -TerminalEvidenceRef $terminal -ErrorSummary 'Runtime returned a terminal response with invalid JSON.')
            } else {
                [void](Complete-LocalAIInteractiveGenerationLease -Lease $lease -Outcome TerminalFailure -ResponseSha256 $data.Sha256 -TerminalEvidenceRef $terminal -ErrorSummary 'Runtime returned a terminal response with invalid JSON.')
            }
            $finalized = $true
            throw 'Runtime returned a terminal HTTP response with invalid JSON. No automatic retry was made.'
        }

        $terminalEvidence = 'HTTP-response:' + [string]$data.StatusCode + ':' + [string]$data.Sha256
        if ($isBenchmark) {
            [void](Complete-LocalAIHgcBenchmarkHttpDispatch -SessionLease $lease -Outcome Completed -ResponseSha256 $data.Sha256 -TerminalEvidenceRef $terminalEvidence)
        } else {
            [void](Complete-LocalAIInteractiveGenerationLease -Lease $lease -Outcome Completed -ResponseSha256 $data.Sha256 -TerminalEvidenceRef $terminalEvidence)
        }
        $finalized = $true

        return [pscustomobject]@{
            Response=$parsed
            ResponseText=$data.Text
            ResponseSha256=$data.Sha256
            HttpStatus=$data.StatusCode
            DispatchId=$dispatch.DispatchId
            RequestId=$lease.RequestId
            AdmissionAttemptId=$lease.AdmissionAttemptId
            PayloadSha256=$payloadHash
            RequestBytesCommitted=$requestBytes.Length
            RuntimeIdentity=$endpoint
            NoBypassEvidence=$noBypassEvidence
            CancellationCapability='NotExposed; exact-version terminal cancellation proof is not established.'
        }
    }
    catch {
        $failure = $_
        if (-not $finalized -and $null -ne $lease -and ($isBenchmark -or -not [bool]$lease.Released)) {
            try {
                if ([string]::IsNullOrWhiteSpace([string]$lease.DispatchId)) {
                    try {
                        $active = Get-Content -LiteralPath $lease.ActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
                        if ([string]$active.LeaseId -eq [string]$lease.LeaseId -and -not [string]::IsNullOrWhiteSpace([string]$active.DispatchId)) {
                            $lease.DispatchId = [string]$active.DispatchId
                        }
                    } catch { }
                }
                if ($isBenchmark) {
                    if ([string]::IsNullOrWhiteSpace([string]$lease.DispatchId)) {
                        [void](Complete-LocalAIHgcBenchmarkHttpDispatch -SessionLease $lease -Outcome RejectedBeforeDispatch -ErrorSummary $failure.Exception.Message)
                    } else {
                        [void](Complete-LocalAIHgcBenchmarkHttpDispatch -SessionLease $lease -Outcome OutcomeUnknown -ErrorSummary $failure.Exception.Message)
                    }
                } elseif ([string]::IsNullOrWhiteSpace([string]$lease.DispatchId)) {
                    [void](Complete-LocalAIInteractiveGenerationLease -Lease $lease -Outcome RejectedBeforeDispatch -ErrorSummary $failure.Exception.Message)
                } else {
                    [void](Complete-LocalAIInteractiveGenerationLease -Lease $lease -Outcome OutcomeUnknown -ErrorSummary $failure.Exception.Message)
                }
                $finalized = $true
            }
            catch { $failure.Exception.Data['HgcFinalizationError'] = $_.Exception.Message }
        }
        throw $failure
    }
    finally {
        if ($null -ne $requestStream) { try { $requestStream.Dispose() } catch { } }
        if ($null -ne $response) { try { $response.Dispose() } catch { } }
    }
}
