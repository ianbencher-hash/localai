# LocalAI First-RC Host Generation Coordinator (HGC) / P6-A
# Windows PowerShell 5.1 / .NET Framework 4.8.
# Production admission is fail-closed until the separately provisioned, signed
# owner-enrollment record and package-pinned trust metadata are present.

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

if (-not (Get-Variable -Name LocalAIHgcActiveLeases -Scope Script -ErrorAction SilentlyContinue)) {
    $script:LocalAIHgcActiveLeases = @{}
}
$script:LocalAIHgcMutexName = 'Global\LocalAI.HostGenerationCoordinator.v1'
if (-not (Get-Variable -Name LocalAIHgcBrokerClient -Scope Script -ErrorAction SilentlyContinue)) { $script:LocalAIHgcBrokerClient = $null }
$script:LocalAIHgcSettingGuid = 'bc5038f7-23e0-4960-96da-33abaf5935ec'
$script:LocalAIHgcSubgroupGuid = '54533251-82be-4824-96c1-47b60b740d00'
$script:LocalAIHgcSchemaVersion = 1
if (-not (Get-Variable -Name LocalAIHgcPowerTestAdapter -Scope Script -ErrorAction SilentlyContinue)) { $script:LocalAIHgcPowerTestAdapter = $null }

function ConvertTo-LocalAIHgcCanonicalValue {
    param([AllowNull()]$Value)

    if ($null -eq $Value) { return $null }
    if ($Value -is [string] -or $Value -is [ValueType]) { return $Value }

    if ($Value -is [System.Collections.IDictionary]) {
        $ordered = [ordered]@{}
        foreach ($key in @($Value.Keys | ForEach-Object { [string]$_ } | Sort-Object -CaseSensitive)) {
            $ordered[$key] = ConvertTo-LocalAIHgcCanonicalValue -Value $Value[$key]
        }
        return $ordered
    }

    if ($Value -is [System.Collections.IEnumerable]) {
        $items = New-Object System.Collections.ArrayList
        foreach ($item in $Value) {
            [void]$items.Add((ConvertTo-LocalAIHgcCanonicalValue -Value $item))
        }
        return ,([object[]]$items.ToArray())
    }

    $properties = @($Value.PSObject.Properties | Where-Object { $_.MemberType -in @('NoteProperty','Property') })
    $orderedObject = [ordered]@{}
    foreach ($property in @($properties | Sort-Object Name -CaseSensitive)) {
        $orderedObject[[string]$property.Name] = ConvertTo-LocalAIHgcCanonicalValue -Value $property.Value
    }
    return $orderedObject
}

function ConvertTo-LocalAIHgcCanonicalJson {
    param([Parameter(Mandatory=$true)][AllowNull()]$Value)
    $canonical = ConvertTo-LocalAIHgcCanonicalValue -Value $Value
    return (ConvertTo-Json -InputObject $canonical -Depth 40 -Compress)
}

function Get-LocalAIHgcSha256Text {
    param([Parameter(Mandatory=$true)][AllowEmptyString()][string]$Text)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($Text)
        return ([BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-','').ToLowerInvariant()
    }
    finally { $sha.Dispose() }
}

function Get-LocalAIHgcCurrentIdentity {
    $windowsIdentity = [System.Security.Principal.WindowsIdentity]::GetCurrent()
    if ($null -eq $windowsIdentity -or $null -eq $windowsIdentity.User) {
        throw 'The current Windows token SID could not be resolved.'
    }
    $machineGuid = ''
    try {
        $machine = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Cryptography' -Name MachineGuid -ErrorAction Stop
        $machineGuid = [string]$machine.MachineGuid
    }
    catch {
        throw 'Stable local host identity could not be read from the Windows MachineGuid registry value.'
    }
    if ([string]::IsNullOrWhiteSpace($machineGuid)) { throw 'Windows MachineGuid is empty.' }

    $process = Get-Process -Id $PID -ErrorAction Stop
    $creation = $process.StartTime.ToUniversalTime().ToFileTimeUtc()
    $sessionId = [System.Diagnostics.Process]::GetCurrentProcess().SessionId

    return [pscustomobject]@{
        HostId = $machineGuid.ToLowerInvariant()
        OwnerSid = $windowsIdentity.User.Value
        ProcessId = [int]$PID
        ProcessCreationFileTimeUtc = [Int64]$creation
        SessionId = [int]$sessionId
        ManagedThreadId = [System.Threading.Thread]::CurrentThread.ManagedThreadId
    }
}

function Test-LocalAIHgcOrigin {
    param(
        [Parameter(Mandatory=$true)]$Origin,
        [Parameter(Mandatory=$true)][string]$PayloadSha256
    )

    $errors = New-Object System.Collections.Generic.List[string]
    if ($null -eq $Origin) { $errors.Add('OriginMissing') }
    else {
        $kind = [string]$Origin.OriginKind
        if ($kind -notin @('InteractiveRequest','WorkflowStage','BenchmarkCampaign','FormalQualification','DeterministicNoInference')) {
            $errors.Add('OriginKindUnsupported')
        }
        foreach ($field in @('RequestId','WorkspaceId')) {
            if ($null -eq $Origin.PSObject.Properties[$field] -or [string]::IsNullOrWhiteSpace([string]$Origin.$field)) {
                $errors.Add(('OriginFieldMissing:' + $field))
            }
        }
        switch ($kind) {
            'InteractiveRequest' {
                foreach ($field in @('ConversationId','TurnId')) {
                    if ($null -eq $Origin.PSObject.Properties[$field] -or [string]::IsNullOrWhiteSpace([string]$Origin.$field)) {
                        $errors.Add(('OriginFieldMissing:' + $field))
                    }
                }
            }
            'WorkflowStage' {
                foreach ($field in @('WorkflowRunId','StageId')) {
                    if ($null -eq $Origin.PSObject.Properties[$field] -or [string]::IsNullOrWhiteSpace([string]$Origin.$field)) {
                        $errors.Add(('OriginFieldMissing:' + $field))
                    }
                }
            }
            'BenchmarkCampaign' {
                foreach ($field in @('CampaignId','JobId','AttemptId','StageId')) {
                    if ($null -eq $Origin.PSObject.Properties[$field] -or [string]::IsNullOrWhiteSpace([string]$Origin.$field)) {
                        $errors.Add(('OriginFieldMissing:' + $field))
                    }
                }
            }
            'FormalQualification' {
                foreach ($field in @('QualificationRunId','QualificationUnitId','AttemptId','StageId')) {
                    if ($null -eq $Origin.PSObject.Properties[$field] -or [string]::IsNullOrWhiteSpace([string]$Origin.$field)) {
                        $errors.Add(('OriginFieldMissing:' + $field))
                    }
                }
            }
            'DeterministicNoInference' {
                foreach ($field in @('TestRunId','FixtureId')) {
                    if ($null -eq $Origin.PSObject.Properties[$field] -or [string]::IsNullOrWhiteSpace([string]$Origin.$field)) {
                        $errors.Add(('OriginFieldMissing:' + $field))
                    }
                }
            }
        }
    }

    if ($PayloadSha256 -notmatch '^[0-9a-fA-F]{64}$') { $errors.Add('PayloadSha256Invalid') }
    return [pscustomobject]@{
        Valid = ($errors.Count -eq 0)
        Errors = @($errors)
        OriginKind = $(if ($null -ne $Origin) { [string]$Origin.OriginKind } else { '' })
    }
}

function Get-LocalAIHgcAdmissionResolution {
    param(
        [Parameter(Mandatory=$true)][string]$CoordinatorState,
        [Parameter(Mandatory=$true)][string]$OriginKind,
        [bool]$MutexAcquired = $true,
        [bool]$JournalReadable = $true,
        [string]$ActiveJournalState = 'Free',
        [bool]$PolicyVerified = $false
    )

    if ($CoordinatorState -ne 'Verified') {
        return [pscustomobject]@{Status='CoordinatorUnavailable';MayDispatch=$false;Reason='The signed owner enrollment, package trust anchor or protected host objects are not verified.'}
    }
    if (-not $MutexAcquired) {
        return [pscustomobject]@{Status='Busy';MayDispatch=$false;Reason='Another LocalAI generation or benchmark session owns the host lane.'}
    }
    if (-not $JournalReadable) {
        return [pscustomobject]@{Status='Blocked';MayDispatch=$false;Reason='The host coordination journal is unreadable or invalid.'}
    }
    if ($ActiveJournalState -notin @('Free','RestoredVerified')) {
        return [pscustomobject]@{Status='BlockedUnresolved';MayDispatch=$false;Reason='A prior LocalAI operation or processor transaction remains unresolved.'}
    }
    if ($OriginKind -eq 'DeterministicNoInference') {
        return [pscustomobject]@{Status='NoInference';MayDispatch=$false;Reason='DeterministicNoInference may not enter a model-generation transport.'}
    }
    if ($OriginKind -in @('BenchmarkCampaign','FormalQualification') -and -not $PolicyVerified) {
        return [pscustomobject]@{Status='Blocked';MayDispatch=$false;Reason='Benchmark/qualification dispatch requires a verified BenchmarkSession lease and processor policy.'}
    }
    if ($OriginKind -notin @('InteractiveRequest','WorkflowStage','BenchmarkCampaign','FormalQualification')) {
        return [pscustomobject]@{Status='Blocked';MayDispatch=$false;Reason='Origin kind is not supported for generation.'}
    }
    return [pscustomobject]@{Status='Admitted';MayDispatch=$true;Reason='Coordinator and origin admission checks passed.'}
}

function Test-LocalAIHgcLocalCanonicalPath {
    param([Parameter(Mandatory=$true)][string]$Path)
    $full = [System.IO.Path]::GetFullPath($Path)
    if ([System.IO.Path]::IsPathRooted($full) -eq $false -or $full.StartsWith('\\')) {
        throw 'The coordination path must be a canonical local filesystem path.'
    }
    $root = [System.IO.Path]::GetPathRoot($full)
    if ([string]::IsNullOrWhiteSpace($root) -or $root -notmatch '^[A-Za-z]:\\$') {
        throw 'The coordination path must be on a local drive, not a UNC or device path.'
    }

    $current = $root
    $tail = $full.Substring($root.Length)
    foreach ($part in @($tail -split '[\\/]' | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })) {
        $current = Join-Path $current $part
        if (Test-Path -LiteralPath $current) {
            $item = Get-Item -LiteralPath $current -Force -ErrorAction Stop
            if (($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
                throw ('A coordination path component is a reparse point: ' + $current)
            }
        }
    }
    return $full
}

function Test-LocalAIHgcExplicitAcl {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [Parameter(Mandatory=$true)][string]$ExpectedOwnerSid,
        [Parameter(Mandatory=$true)][hashtable]$ExpectedRights
    )

    $acl = Get-Acl -LiteralPath $Path -ErrorAction Stop
    $owner = $acl.GetOwner([System.Security.Principal.SecurityIdentifier]).Value
    if ($owner -ne $ExpectedOwnerSid) { throw ('Protected-object owner mismatch: ' + $Path) }
    if (-not $acl.AreAccessRulesProtected) { throw ('Protected-object DACL inherits from an unverified parent: ' + $Path) }

    $rules = @($acl.GetAccessRules($true,$true,[System.Security.Principal.SecurityIdentifier]))
    if ($rules.Count -ne $ExpectedRights.Count) { throw ('Protected-object ACE count mismatch: ' + $Path) }
    $seen = @{}
    foreach ($rule in $rules) {
        if ($rule.AccessControlType -ne [System.Security.AccessControl.AccessControlType]::Allow -or $rule.IsInherited) {
            throw ('Unexpected deny/inherited ACE in protected object: ' + $Path)
        }
        $sid = $rule.IdentityReference.Value
        if (-not $ExpectedRights.ContainsKey($sid)) { throw ('Unapproved SID in protected object ACL: ' + $sid) }
        if ($seen.ContainsKey($sid)) { throw ('Duplicate ACE for principal in protected object ACL: ' + $sid) }
        $actualMask = [Int64]([int]$rule.FileSystemRights)
        $expectedMask = [Int64]$ExpectedRights[$sid]
        if ($actualMask -ne $expectedMask) { throw ('Unexpected rights for SID ' + $sid + ' in ' + $Path) }
        $seen[$sid] = $true
    }
    foreach ($sid in $ExpectedRights.Keys) {
        if (-not $seen.ContainsKey([string]$sid)) { throw ('Required SID ACE missing from protected object ACL: ' + $sid) }
    }
    return $true
}

function Get-LocalAIHgcEnrollmentTrust {
    param([Parameter(Mandatory=$true)][string]$WorkspaceRoot)

    $trustPath = Join-Path $WorkspaceRoot 'Config\Trust\CoordinationReleaseTrust.psd1'
    $enrollmentPath = Join-Path $env:ProgramData 'LocalAI\CoordinationEnrollment\v1\owner-enrollment.json'
    $enrollmentDirectory = Split-Path -Parent $enrollmentPath
    if (-not (Test-Path -LiteralPath $trustPath -PathType Leaf)) {
        throw 'Package-pinned CoordinationReleaseTrust.json is missing. Runtime enrollment verification is unavailable.'
    }
    if (-not (Test-Path -LiteralPath $enrollmentDirectory -PathType Container) -or -not (Test-Path -LiteralPath $enrollmentPath -PathType Leaf)) {
        throw 'Protected owner enrollment is not provisioned. First-process self-enrollment is prohibited.'
    }

    $trustFull = Test-LocalAIHgcLocalCanonicalPath -Path $trustPath
    $enrollmentFull = Test-LocalAIHgcLocalCanonicalPath -Path $enrollmentPath
    $scriptSignature = Get-AuthenticodeSignature -FilePath $PSCommandPath
    $trustSignature = Get-AuthenticodeSignature -FilePath $trustFull
    if ($scriptSignature.Status -ne 'Valid' -or $trustSignature.Status -ne 'Valid') {
        throw 'The running coordinator and its release trust metadata must both have a valid Authenticode signature.'
    }
    $trust = Import-PowerShellDataFile -Path $trustFull
    if ([int]$trust.SchemaVersion -ne 1 -or [string]$trust.TrustId -ne 'LOCALAI_COORDINATION_RELEASE_TRUST') {
        throw 'Coordination release trust metadata has an unsupported identity or schema.'
    }
    $packageThumbprint = ([string]$trust.PackageSignerThumbprint -replace '\s','').ToUpperInvariant()
    if ([string]::IsNullOrWhiteSpace($packageThumbprint) -or $packageThumbprint -ne ([string]$scriptSignature.SignerCertificate.Thumbprint).ToUpperInvariant() -or $packageThumbprint -ne ([string]$trustSignature.SignerCertificate.Thumbprint).ToUpperInvariant()) {
        throw 'Coordinator script and release trust metadata signer do not match the package-pinned signer.'
    }

    $current = Get-LocalAIHgcCurrentIdentity
    $provisioningSid = [string]$trust.ProvisioningPrincipalSid
    if ([string]::IsNullOrWhiteSpace($provisioningSid) -or $provisioningSid -eq $current.OwnerSid) {
        throw 'The separately provisioned LocalAIEnrollmentProvisioner SID is missing or invalid.'
    }
    $expectedParentRights = @{
        $current.OwnerSid = 1179809
        'S-1-5-18' = 2032127
        $provisioningSid = 2032127
    }
    $expectedEnrollmentDirectoryRights = @{
        $current.OwnerSid = 1179809
        'S-1-5-18' = 2032127
        $provisioningSid = 1966563
    }
    $expectedEnrollmentFileRights = @{
        $current.OwnerSid = 1179777
        'S-1-5-18' = 2032127
        $provisioningSid = 2032007
    }
    Test-LocalAIHgcExplicitAcl -Path (Join-Path $env:ProgramData 'LocalAI') -ExpectedOwnerSid 'S-1-5-18' -ExpectedRights $expectedParentRights | Out-Null
    Test-LocalAIHgcExplicitAcl -Path (Join-Path $env:ProgramData 'LocalAI\CoordinationEnrollment') -ExpectedOwnerSid 'S-1-5-18' -ExpectedRights $expectedParentRights | Out-Null
    Test-LocalAIHgcExplicitAcl -Path $enrollmentDirectory -ExpectedOwnerSid $provisioningSid -ExpectedRights $expectedEnrollmentDirectoryRights | Out-Null
    Test-LocalAIHgcExplicitAcl -Path $enrollmentFull -ExpectedOwnerSid $provisioningSid -ExpectedRights $expectedEnrollmentFileRights | Out-Null

    $certificateBytes = [Convert]::FromBase64String([string]$trust.EnrollmentPublicCertificateBase64)
    $certificate = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2 -ArgumentList @(,$certificateBytes)
    $expectedEnrollmentThumbprint = ([string]$trust.EnrollmentPublicCertificateThumbprint -replace '\s','').ToUpperInvariant()
    if ($certificate.Thumbprint.ToUpperInvariant() -ne $expectedEnrollmentThumbprint -or $certificate.PublicKey.Key.KeySize -ne 3072) {
        throw 'Enrollment public certificate thumbprint or RSA-3072 key size does not match signed release trust metadata.'
    }

    $enrollment = Get-Content -LiteralPath $enrollmentFull -Raw -Encoding UTF8 | ConvertFrom-Json
    if ([int]$enrollment.SchemaVersion -ne 1 -or [string]$enrollment.CoordinatorName -ne 'LocalAI.HostGenerationCoordinator.v1') {
        throw 'Owner enrollment record identity or schema is invalid.'
    }
    if ([string]$enrollment.HostId -ne $current.HostId -or [string]$enrollment.OwnerSid -ne $current.OwnerSid -or [string]$enrollment.ProvisioningPrincipalSid -ne $provisioningSid) {
        throw 'Owner enrollment host, owner SID or provisioning principal does not match the current machine/token.'
    }
    if ([string]$enrollment.EnrollmentKeyId -ne [string]$trust.EnrollmentKeyId -or [int]$enrollment.PrincipalPolicyRevision -ne [int]$trust.PrincipalPolicyRevision) {
        throw 'Owner enrollment key or principal-policy revision differs from signed release trust metadata.'
    }
    $unsigned = [ordered]@{}
    foreach ($property in @($enrollment.PSObject.Properties | Where-Object Name -ne 'SignatureBase64' | Sort-Object Name -CaseSensitive)) {
        $unsigned[[string]$property.Name] = $property.Value
    }
    $canonical = ConvertTo-LocalAIHgcCanonicalJson -Value $unsigned
    $signatureBytes = [Convert]::FromBase64String([string]$enrollment.SignatureBase64)
    $rsa = [System.Security.Cryptography.RSA]$certificate.PublicKey.Key
    if (-not $rsa.VerifyData([System.Text.Encoding]::UTF8.GetBytes($canonical),'SHA256',$signatureBytes)) {
        throw 'Owner enrollment RSA-SHA256 signature verification failed.'
    }

    return [pscustomobject]@{
        Trust = $trust
        Enrollment = $enrollment
        EnrollmentPath = $enrollmentFull
        OwnerSid = $current.OwnerSid
        ProvisioningPrincipalSid = $provisioningSid
        Identity = $current
    }
}

function Get-LocalAIHgcJournalRoot {
    param([Parameter(Mandatory=$true)][string]$ProvisioningPrincipalSid)
    $base = Join-Path $env:ProgramData 'LocalAI'
    $coordination = Join-Path $base 'Coordination'
    $versionRoot = Join-Path $coordination 'v1'
    $journalRoot = Join-Path $versionRoot 'Journal'
    foreach ($directory in @($base,$coordination,$versionRoot,$journalRoot)) {
        if (-not (Test-Path -LiteralPath $directory -PathType Container)) {
            throw ('The protected machine-wide coordination directory is not provisioned: ' + $directory)
        }
        [void](Test-LocalAIHgcLocalCanonicalPath -Path $directory)
    }
    $ownerSid = 'S-1-5-18'
    $parentRights = @{
        $script:LocalAIHgcCurrentOwnerSid = 1179809
        'S-1-5-18' = 2032127
        $ProvisioningPrincipalSid = 1179815
    }
    foreach ($directory in @($base,$coordination,$versionRoot)) {
        Test-LocalAIHgcExplicitAcl -Path $directory -ExpectedOwnerSid $ownerSid -ExpectedRights $parentRights | Out-Null
    }
    $journalDirectoryRights = @{
        $script:LocalAIHgcCurrentOwnerSid = 1179811
        'S-1-5-18' = 2032127
        $ProvisioningPrincipalSid = 1966563
    }
    Test-LocalAIHgcExplicitAcl -Path $journalRoot -ExpectedOwnerSid $ProvisioningPrincipalSid -ExpectedRights $journalDirectoryRights | Out-Null
    return $journalRoot
}

function Test-LocalAIHgcMutexSecurity {
    param(
        [Parameter(Mandatory=$true)]$Mutex,
        [Parameter(Mandatory=$true)][string]$OwnerSid,
        [Parameter(Mandatory=$true)][string]$ProvisioningPrincipalSid
    )
    $security = $Mutex.GetAccessControl()
    $actualOwner = $security.GetOwner([System.Security.Principal.SecurityIdentifier]).Value
    if ($actualOwner -ne $ProvisioningPrincipalSid) { throw 'Global HGC Mutex owner is not the enrolled provisioning principal.' }
    $rules = @($security.GetAccessRules($true,$true,[System.Security.Principal.SecurityIdentifier]))
    $expected = @{
        $OwnerSid = 1179649
        'S-1-5-18' = 2031617
        $ProvisioningPrincipalSid = 1966081
    }
    if ($rules.Count -ne $expected.Count) { throw 'Global HGC Mutex DACL ACE count is not the exact enrolled policy.' }
    $seen = @{}
    foreach ($rule in $rules) {
        if ($rule.AccessControlType -ne [System.Security.AccessControl.AccessControlType]::Allow -or $rule.IsInherited) {
            throw 'Global HGC Mutex contains a deny or inherited ACE.'
        }
        $sid = $rule.IdentityReference.Value
        if (-not $expected.ContainsKey($sid) -or $seen.ContainsKey($sid)) { throw 'Global HGC Mutex contains an unapproved or duplicate principal ACE.' }
        if ([Int64][int]$rule.MutexRights -ne [Int64]$expected[$sid]) { throw ('Global HGC Mutex rights mismatch for SID: ' + $sid) }
        $seen[$sid] = $true
    }
    foreach ($sid in $expected.Keys) { if (-not $seen.ContainsKey($sid)) { throw ('Global HGC Mutex required principal missing: ' + $sid) } }
    return $true
}

function Open-LocalAIHgcVerifiedMutex {
    param([Parameter(Mandatory=$true)]$EnrollmentContext)

    $name = $script:LocalAIHgcMutexName
    $ownerSid = [string]$EnrollmentContext.OwnerSid
    $provisioningSid = [string]$EnrollmentContext.ProvisioningPrincipalSid
    $rights = [System.Security.AccessControl.MutexRights]::Synchronize -bor [System.Security.AccessControl.MutexRights]::Modify -bor [System.Security.AccessControl.MutexRights]::ReadPermissions

    try {
        $existing = [System.Threading.Mutex]::OpenExisting($name,$rights)
    }
    catch [System.Threading.WaitHandleCannotBeOpenedException] {
        throw 'The protected, provisioning-owned global HGC Mutex is missing. Runtime self-creation is prohibited; explicit owner-authorized provisioning is required.'
    }
    catch [System.UnauthorizedAccessException] {
        throw 'The provisioned HGC Mutex exists but the runtime SID lacks minimum rights. No broader access retry or ACL repair is permitted.'
    }

    try {
        Test-LocalAIHgcMutexSecurity -Mutex $existing -OwnerSid $ownerSid -ProvisioningPrincipalSid $provisioningSid | Out-Null
        return $existing
    }
    catch {
        $existing.Dispose()
        throw
    }
}

function Test-LocalAIHgcJournalFileAcl {
    param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)][string]$OwnerSid,[Parameter(Mandatory=$true)][string]$ProvisioningPrincipalSid)
    $acl = Get-Acl -LiteralPath $Path -ErrorAction Stop
    if ($acl.AreAccessRulesProtected) { throw ('Journal file DACL must inherit only from the protected transaction-journal directory: ' + $Path) }
    if ($acl.GetOwner([System.Security.Principal.SecurityIdentifier]).Value -ne $OwnerSid) { throw ('Journal file owner SID mismatch: ' + $Path) }
    $expected = @{$OwnerSid=1245575;'S-1-3-4'=131072;'S-1-5-18'=2032127;$ProvisioningPrincipalSid=2032007}
    $rules = @($acl.GetAccessRules($true,$true,[System.Security.Principal.SecurityIdentifier]))
    if ($rules.Count -ne $expected.Count) { throw ('Journal file inherited ACE count mismatch: ' + $Path) }
    $seen = @{}
    foreach ($rule in $rules) {
        if (-not $rule.IsInherited -or $rule.AccessControlType -ne [System.Security.AccessControl.AccessControlType]::Allow) { throw ('Journal file has a non-inherited or deny ACE: ' + $Path) }
        $sid = $rule.IdentityReference.Value
        if (-not $expected.ContainsKey($sid) -or $seen.ContainsKey($sid)) { throw ('Journal file has an unexpected or duplicate SID ACE: ' + $sid) }
        if ([Int64][int]$rule.FileSystemRights -ne [Int64]$expected[$sid]) { throw ('Journal file rights mismatch for SID: ' + $sid) }
        $seen[$sid] = $true
    }
    foreach ($sid in $expected.Keys) { if (-not $seen.ContainsKey([string]$sid)) { throw ('Journal file is missing expected SID ACE: ' + $sid) } }
}

function Read-LocalAIHgcJournal {
    param([Parameter(Mandatory=$true)][string]$JournalRoot)
    $rootManifestPath = Join-Path (Split-Path -Parent $JournalRoot) 'coordinator-root.json'
    $activePath = Join-Path $JournalRoot 'active.json'
    if (-not (Test-Path -LiteralPath $rootManifestPath -PathType Leaf) -or -not (Test-Path -LiteralPath $activePath -PathType Leaf)) {
        throw 'The protected HGC root/active journal is missing. Re-enrollment/recovery is required; no workspace-local fallback is permitted.'
    }
    Test-LocalAIHgcExplicitAcl -Path $rootManifestPath -ExpectedOwnerSid $script:LocalAIHgcProvisioningPrincipalSid -ExpectedRights @{$script:LocalAIHgcCurrentOwnerSid=1179777;'S-1-5-18'=2032127;$script:LocalAIHgcProvisioningPrincipalSid=2032007} | Out-Null
    Test-LocalAIHgcJournalFileAcl -Path $activePath -OwnerSid $script:LocalAIHgcCurrentOwnerSid -ProvisioningPrincipalSid $script:LocalAIHgcProvisioningPrincipalSid
    $rootManifest = Get-Content -LiteralPath $rootManifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $active = Get-Content -LiteralPath $activePath -Raw -Encoding UTF8 | ConvertFrom-Json
    if ([int]$rootManifest.SchemaVersion -ne 1 -or [string]$rootManifest.CoordinatorName -ne 'LocalAI.HostGenerationCoordinator.v1' -or [string]$rootManifest.HostId -ne $script:LocalAIHgcCurrentHostId -or [string]$rootManifest.OwnerSid -ne $script:LocalAIHgcCurrentOwnerSid -or [string]$rootManifest.ProvisioningPrincipalSid -ne $script:LocalAIHgcProvisioningPrincipalSid) {
        throw 'The HGC root marker is invalid or has a host/owner/provisioning binding mismatch.'
    }
    if ([string]$active.HostId -ne [string]$script:LocalAIHgcCurrentHostId -or [string]$active.OwnerSid -ne [string]$script:LocalAIHgcCurrentOwnerSid) {
        throw 'HGC active journal host/owner binding differs from the current verified host.'
    }
    if ([int]$active.SchemaVersion -ne 1 -or [string]::IsNullOrWhiteSpace([string]$active.State)) {
        throw 'HGC active journal schema/state is invalid; preserved and blocked.'
    }
    return [pscustomobject]@{RootManifest=$rootManifest;Active=$active;ActivePath=$activePath}
}

function Write-LocalAIHgcAtomicJson {
    param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)]$Value)
    $directory = Split-Path -Parent $Path
    $temporaryPath = Join-Path $directory ('.' + [IO.Path]::GetFileName($Path) + '.' + [Guid]::NewGuid().ToString('N') + '.tmp')
    $json = ConvertTo-LocalAIHgcCanonicalJson -Value $Value
    $bytes = (New-Object System.Text.UTF8Encoding($false)).GetBytes($json)
    $stream = $null
    try {
        $stream = New-Object System.IO.FileStream($temporaryPath,[System.IO.FileMode]::CreateNew,[System.IO.FileAccess]::Write,[System.IO.FileShare]::None)
        $stream.Write($bytes,0,$bytes.Length)
        $stream.Flush($true)
        $stream.Dispose()
        $stream = $null
        if (Test-Path -LiteralPath $Path -PathType Leaf) {
            [System.IO.File]::Replace($temporaryPath,$Path,$null)
        } else {
            [System.IO.File]::Move($temporaryPath,$Path)
        }
        $readBack = Get-Content -LiteralPath $Path -Raw -Encoding UTF8
        Test-LocalAIHgcJournalFileAcl -Path $Path -OwnerSid $script:LocalAIHgcCurrentOwnerSid -ProvisioningPrincipalSid $script:LocalAIHgcProvisioningPrincipalSid
        if ((Get-LocalAIHgcSha256Text -Text $readBack) -ne (Get-LocalAIHgcSha256Text -Text $json)) {
            throw 'HGC atomic journal readback SHA-256 mismatch.'
        }
    }
    finally {
        if ($null -ne $stream) { $stream.Dispose() }
        if (Test-Path -LiteralPath $temporaryPath -PathType Leaf) {
            # Retain an unresolved temporary artifact for forensic inspection.
            # Do not delete a potentially partial transaction record here.
        }
    }
}

function Add-LocalAIHgcJournalEvent {
    param([Parameter(Mandatory=$true)][string]$JournalRoot,[Parameter(Mandatory=$true)]$Event)
    $path = Join-Path $JournalRoot 'events.jsonl'
    if (Test-Path -LiteralPath $path -PathType Leaf) {
        Test-LocalAIHgcJournalFileAcl -Path $path -OwnerSid $script:LocalAIHgcCurrentOwnerSid -ProvisioningPrincipalSid $script:LocalAIHgcProvisioningPrincipalSid
    }
    $json = ConvertTo-LocalAIHgcCanonicalJson -Value $Event
    $bytes = (New-Object System.Text.UTF8Encoding($false)).GetBytes($json + [Environment]::NewLine)
    $stream = $null
    try {
        $stream = New-Object System.IO.FileStream($path,[System.IO.FileMode]::Append,[System.IO.FileAccess]::Write,[System.IO.FileShare]::Read)
        $stream.Write($bytes,0,$bytes.Length)
        $stream.Flush($true)
    }
    finally { if ($null -ne $stream) { $stream.Dispose() } }
    Test-LocalAIHgcJournalFileAcl -Path $path -OwnerSid $script:LocalAIHgcCurrentOwnerSid -ProvisioningPrincipalSid $script:LocalAIHgcProvisioningPrincipalSid
}

function Get-LocalAIHgcPayloadHash {
    param([Parameter(Mandatory=$true)][string]$PayloadJson)
    return Get-LocalAIHgcSha256Text -Text $PayloadJson
}

function Acquire-LocalAIInteractiveGenerationLease {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$WorkspaceRoot,
        [Parameter(Mandatory=$true)]$Origin,
        [Parameter(Mandatory=$true)][string]$PayloadSha256
    )

    $originCheck = Test-LocalAIHgcOrigin -Origin $Origin -PayloadSha256 $PayloadSha256
    if (-not $originCheck.Valid -or $originCheck.OriginKind -notin @('InteractiveRequest','WorkflowStage')) {
        return [pscustomobject]@{Status='Blocked';Lease=$null;RequestId=[string]$Origin.RequestId;AdmissionAttemptId='';DispatchId='';Reason=('Invalid interactive origin: ' + ($originCheck.Errors -join ','))}
    }

    $mutex = $null
    $ownsMutex = $false
    try {
        $context = Get-LocalAIHgcEnrollmentTrust -WorkspaceRoot $WorkspaceRoot
        $script:LocalAIHgcCurrentHostId = [string]$context.Identity.HostId
        $script:LocalAIHgcCurrentOwnerSid = [string]$context.OwnerSid
        $script:LocalAIHgcProvisioningPrincipalSid = [string]$context.ProvisioningPrincipalSid
        $journalRoot = Get-LocalAIHgcJournalRoot -ProvisioningPrincipalSid $context.ProvisioningPrincipalSid
        $mutex = Open-LocalAIHgcVerifiedMutex -EnrollmentContext $context

        $abandoned = $false
        try { $ownsMutex = $mutex.WaitOne(0) }
        catch [System.Threading.AbandonedMutexException] { $ownsMutex = $true; $abandoned = $true }
        if (-not $ownsMutex) {
            $mutex.Dispose()
            return [pscustomobject]@{Status='Busy';Lease=$null;RequestId=[string]$Origin.RequestId;AdmissionAttemptId=[Guid]::NewGuid().ToString('N');DispatchId='';Reason='The LocalAI host generation lane is occupied. No model dispatch was made.'}
        }

        $journal = Read-LocalAIHgcJournal -JournalRoot $journalRoot
        $active = $journal.Active
        if ([string]$active.State -notin @('Free','RestoredVerified')) {
            throw ('BlockedUnresolved: active host state is ' + [string]$active.State + '. No generation dispatch is permitted.')
        }

        $identity = $context.Identity
        $leaseId = [Guid]::NewGuid().ToString('N')
        $admissionAttemptId = [Guid]::NewGuid().ToString('N')
        $now = (Get-Date).ToUniversalTime().ToString('o')
        $newState = [pscustomobject]@{
            SchemaVersion=1;State='LeaseAcquisitionPreparing';HostId=$identity.HostId;OwnerSid=$identity.OwnerSid
            TransactionId=[Guid]::NewGuid().ToString('N');LeaseId=$leaseId;LeaseMode='InteractiveRequest'
            OwnerPid=$identity.ProcessId;ProcessCreationFileTimeUtc=$identity.ProcessCreationFileTimeUtc
            SessionId=$identity.SessionId;ManagedThreadId=$identity.ManagedThreadId;LeaseAcquiredAt=$now
            WorkspaceRoot=[System.IO.Path]::GetFullPath($WorkspaceRoot);Origin=$Origin
            RequestId=[string]$Origin.RequestId;AdmissionAttemptId=$admissionAttemptId
            PayloadSha256=$PayloadSha256.ToLowerInvariant();DispatchId='';DispatchState='NotEntered'
            HttpGenerationDispatchCount=0;HttpRequestBytesCommittedCount=0;HttpRequestBytesCommitted=0
            Outcome='InProgress';LastEventId='';UpdatedAt=$now
            RecoveryState=$(if ($abandoned) {'AbandonedOwnerInspectionPassed'} else {'Clean'})
            ProcessorPolicyStatus='NotApplicable'
        }
        $event = [pscustomobject]@{
            SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=$now
            EventType='InteractiveLeaseAcquired';HostId=$identity.HostId;OwnerSid=$identity.OwnerSid
            LeaseId=$leaseId;RequestId=$newState.RequestId;AdmissionAttemptId=$admissionAttemptId
            PayloadSha256=$newState.PayloadSha256;OriginKind=[string]$Origin.OriginKind
            WorkspaceRoot=$newState.WorkspaceRoot;AbandonedMutexObserved=$abandoned
        }
        Write-LocalAIHgcAtomicJson -Path $journal.ActivePath -Value $newState
        Add-LocalAIHgcJournalEvent -JournalRoot $journalRoot -Event $event
        $newState.State='InteractiveHeld'
        $newState.LastEventId=$event.EventId
        Write-LocalAIHgcAtomicJson -Path $journal.ActivePath -Value $newState

        $lease = [pscustomobject]@{
            LeaseId=$leaseId;RequestId=$newState.RequestId;AdmissionAttemptId=$admissionAttemptId
            PayloadSha256=$newState.PayloadSha256;Origin=$Origin;WorkspaceRoot=$newState.WorkspaceRoot
            JournalRoot=$journalRoot;ActivePath=$journal.ActivePath;Mutex=$mutex
            OwnerThreadId=$identity.ManagedThreadId;OwnerPid=$identity.ProcessId
            OwnerSid=$identity.OwnerSid;DispatchId='';Released=$false
        }
        $script:LocalAIHgcActiveLeases[$leaseId] = $lease
        return [pscustomobject]@{Status='Admitted';Lease=$lease;RequestId=$newState.RequestId;AdmissionAttemptId=$admissionAttemptId;DispatchId='';Reason='Interactive host lease acquired.'}
    }
    catch {
        if ($ownsMutex -and $null -ne $mutex) {
            try { $mutex.ReleaseMutex() } catch { }
        }
        if ($null -ne $mutex) { $mutex.Dispose() }
        $message = [string]$_.Exception.Message
        $status = 'CoordinatorUnavailable'
        if ($message.StartsWith('BlockedUnresolved:')) { $status='BlockedUnresolved' }
        return [pscustomobject]@{Status=$status;Lease=$null;RequestId=[string]$Origin.RequestId;AdmissionAttemptId='';DispatchId='';Reason=$message}
    }
}

function Assert-LocalAIHgcLeaseOwnerThread {
    param([Parameter(Mandatory=$true)]$Lease)
    if ($null -eq $Lease -or [string]::IsNullOrWhiteSpace([string]$Lease.LeaseId)) { throw 'HGC lease token is invalid.' }
    if (-not $script:LocalAIHgcActiveLeases.ContainsKey([string]$Lease.LeaseId)) { throw 'HGC lease is not registered in this coordinator process.' }
    if (-not [object]::ReferenceEquals($script:LocalAIHgcActiveLeases[[string]$Lease.LeaseId],$Lease)) { throw 'HGC lease token does not match the in-memory owner record.' }
    if ([int]$Lease.OwnerThreadId -ne [System.Threading.Thread]::CurrentThread.ManagedThreadId) {
        throw 'HGC lease ownership crossed a thread boundary. Cross-thread mutex release or dispatch is prohibited.'
    }
    if ([int]$Lease.OwnerPid -ne $PID) { throw 'HGC lease owner process identity changed.' }
    if ([bool]$Lease.Released) { throw 'HGC lease was already released.' }
}

function Start-LocalAIHgcHttpDispatch {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Lease,[Parameter(Mandatory=$true)][string]$Route)
    Assert-LocalAIHgcLeaseOwnerThread -Lease $Lease
    if (-not [string]::IsNullOrWhiteSpace([string]$Lease.DispatchId)) { throw 'This HGC attempt already has a DispatchId. A second dispatch is prohibited.' }
    if ($Route -notin @('/v1/chat/completions','/chat/completions','/v1/messages','/api/v1/generate','/api/v1/generate/stream')) {
        throw ('Runtime generation route is not allowlisted: ' + $Route)
    }

    $active = Get-Content -LiteralPath $Lease.ActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
    if ([string]$active.LeaseId -ne [string]$Lease.LeaseId -or [string]$active.State -ne 'InteractiveHeld' -or [string]$active.DispatchState -ne 'NotEntered') {
        throw 'HGC active journal does not prove this lease may enter one HTTP generation dispatch.'
    }
    $dispatchId = [Guid]::NewGuid().ToString('N')
    $now = (Get-Date).ToUniversalTime().ToString('o')
    $event = [pscustomobject]@{
        SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=$now
        EventType='HttpGenerationDispatchCallEntered';LeaseId=$Lease.LeaseId;RequestId=$Lease.RequestId
        AdmissionAttemptId=$Lease.AdmissionAttemptId;DispatchId=$dispatchId;Route=$Route
        PayloadSha256=$Lease.PayloadSha256;OwnerSid=$Lease.OwnerSid;OwnerPid=$Lease.OwnerPid
    }
    $active.DispatchId=$dispatchId
    $active.DispatchState='DispatchPreparing'
    $active.HttpGenerationDispatchCount=[int]$active.HttpGenerationDispatchCount + 1
    $active.UpdatedAt=$now
    Write-LocalAIHgcAtomicJson -Path $Lease.ActivePath -Value $active
    Add-LocalAIHgcJournalEvent -JournalRoot $Lease.JournalRoot -Event $event
    $active.DispatchState='CallEntered'
    $active.UpdatedAt=$now
    $active.LastEventId=$event.EventId
    Write-LocalAIHgcAtomicJson -Path $Lease.ActivePath -Value $active
    $Lease.DispatchId=$dispatchId
    return [pscustomobject]@{DispatchId=$dispatchId;CallEnteredAt=$now;Route=$Route}
}

function Record-LocalAIHgcHttpRequestBytesCommitted {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Lease,[Parameter(Mandatory=$true)][ValidateRange(1,104857600)][int]$ByteCount)
    Assert-LocalAIHgcLeaseOwnerThread -Lease $Lease
    if ([string]::IsNullOrWhiteSpace([string]$Lease.DispatchId)) { throw 'Request bytes cannot be committed before one HGC DispatchId is recorded.' }
    $active = Get-Content -LiteralPath $Lease.ActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
    if ([string]$active.LeaseId -ne [string]$Lease.LeaseId -or [string]$active.DispatchId -ne [string]$Lease.DispatchId -or [string]$active.DispatchState -notin @('CallEntered','BytesCommitted')) {
        throw 'HGC active journal does not match the request-body commit event.'
    }
    $now = (Get-Date).ToUniversalTime().ToString('o')
    $event = [pscustomobject]@{
        SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=$now
        EventType='HttpRequestBytesCommitted';LeaseId=$Lease.LeaseId;RequestId=$Lease.RequestId
        AdmissionAttemptId=$Lease.AdmissionAttemptId;DispatchId=$Lease.DispatchId
        ByteCount=$ByteCount;OwnerSid=$Lease.OwnerSid;OwnerPid=$Lease.OwnerPid
    }
    $active.DispatchState='BytesCommitPreparing'
    $active.HttpRequestBytesCommittedCount=[int]$active.HttpRequestBytesCommittedCount + 1
    $active.HttpRequestBytesCommitted=[Int64]$active.HttpRequestBytesCommitted + [Int64]$ByteCount
    $active.UpdatedAt=$now
    Write-LocalAIHgcAtomicJson -Path $Lease.ActivePath -Value $active
    Add-LocalAIHgcJournalEvent -JournalRoot $Lease.JournalRoot -Event $event
    $active.DispatchState='BytesCommitted'
    $active.UpdatedAt=$now
    $active.LastEventId=$event.EventId
    Write-LocalAIHgcAtomicJson -Path $Lease.ActivePath -Value $active
    return [pscustomobject]@{DispatchId=$Lease.DispatchId;ByteCount=$ByteCount;CommittedAt=$now}
}

function Complete-LocalAIInteractiveGenerationLease {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)]$Lease,
        [Parameter(Mandatory=$true)][ValidateSet('Completed','RejectedBeforeDispatch','OutcomeUnknown','TerminalFailure')][string]$Outcome,
        [string]$ResponseSha256='',
        [string]$TerminalEvidenceRef='',
        [string]$ErrorSummary=''
    )
    Assert-LocalAIHgcLeaseOwnerThread -Lease $Lease
    $mutex = $Lease.Mutex
    $released = $false
    try {
        $active = Get-Content -LiteralPath $Lease.ActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
        if ([string]$active.LeaseId -ne [string]$Lease.LeaseId) { throw 'Active HGC journal lease identity differs from the in-memory owner record.' }
        if ($Outcome -eq 'RejectedBeforeDispatch' -and -not [string]::IsNullOrWhiteSpace([string]$Lease.DispatchId)) {
            throw 'RejectedBeforeDispatch is invalid after a DispatchId was committed.'
        }
        if ($Outcome -in @('Completed','TerminalFailure') -and [string]::IsNullOrWhiteSpace($TerminalEvidenceRef)) {
            throw 'A dispatched request requires explicit terminal response evidence before its host lane can be released as terminal.'
        }
        if ($Outcome -in @('Completed','TerminalFailure') -and $ResponseSha256 -notmatch '^[0-9a-fA-F]{64}$') {
            throw 'A terminal HTTP outcome requires the exact response SHA-256.'
        }
        if ($Outcome -in @('Completed','TerminalFailure') -and [string]::IsNullOrWhiteSpace([string]$Lease.DispatchId)) {
            throw 'A terminal generation outcome cannot be recorded without the same attempt DispatchId.'
        }

        $now = (Get-Date).ToUniversalTime().ToString('o')
        $blocked = ($Outcome -eq 'OutcomeUnknown')
        $nextState = if ($blocked) {'BlockedUnresolved'} else {'Free'}
        $event = [pscustomobject]@{
            SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=$now
            EventType='InteractiveGenerationCompleted';LeaseId=$Lease.LeaseId;RequestId=$Lease.RequestId
            AdmissionAttemptId=$Lease.AdmissionAttemptId;DispatchId=$Lease.DispatchId
            Outcome=$Outcome;ResponseSha256=$ResponseSha256.ToLowerInvariant()
            TerminalEvidenceRef=$TerminalEvidenceRef;ErrorSummary=$ErrorSummary
            HostId=$active.HostId;OwnerSid=$Lease.OwnerSid
        }
        Add-LocalAIHgcJournalEvent -JournalRoot $Lease.JournalRoot -Event $event
        $active.State=$nextState
        $active.Outcome=$Outcome
        $active.TerminalEvidenceRef=$TerminalEvidenceRef
        $active.ResponseSha256=$ResponseSha256.ToLowerInvariant()
        $active.ErrorSummary=$ErrorSummary
        $active.UpdatedAt=$now
        $active.LastEventId=$event.EventId
        $active.LeaseReleasedAt=$now
        if ($blocked) { $active.UnresolvedBlocker='HTTP dispatch outcome is unknown; reconcile the same DispatchId. Do not resubmit.' }
        else { $active.UnresolvedBlocker='' }
        Write-LocalAIHgcAtomicJson -Path $Lease.ActivePath -Value $active
        $Lease.Released=$true
        $script:LocalAIHgcActiveLeases.Remove([string]$Lease.LeaseId)
        $mutex.ReleaseMutex()
        $released = $true
        return [pscustomobject]@{Status=$nextState;Outcome=$Outcome;DispatchId=$Lease.DispatchId;Reason=$active.UnresolvedBlocker}
    }
    finally {
        if (-not $released) {
            # If durable outcome recording failed, attempt to retain a fail-closed
            # blocker before releasing live ownership. If that also fails, leave
            # the mutex handle undisposed so this process cannot falsely report Free.
            try {
                if (Test-Path -LiteralPath $Lease.ActivePath -PathType Leaf) {
                    $active = Get-Content -LiteralPath $Lease.ActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
                    if ([string]$active.LeaseId -eq [string]$Lease.LeaseId) {
                        $active.State='BlockedUnresolved'
                        $active.Outcome='OutcomeUnknown'
                        $active.UnresolvedBlocker='HGC terminal evidence/journal update failed. Same DispatchId reconciliation is required.'
                        $active.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
                        Write-LocalAIHgcAtomicJson -Path $Lease.ActivePath -Value $active
                        $mutex.ReleaseMutex()
                        $released=$true
                    }
                }
            } catch { }
            if ($released) {
                $Lease.Released=$true
                $script:LocalAIHgcActiveLeases.Remove([string]$Lease.LeaseId)
            }
        }
        if ($released) { $mutex.Dispose(); $Lease.Mutex=$null }
    }
}

function Get-LocalAIHostGenerationCoordinatorStatus {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$WorkspaceRoot)
    try {
        $context = Get-LocalAIHgcEnrollmentTrust -WorkspaceRoot $WorkspaceRoot
        $script:LocalAIHgcCurrentHostId = [string]$context.Identity.HostId
        $script:LocalAIHgcCurrentOwnerSid = [string]$context.OwnerSid
        $script:LocalAIHgcProvisioningPrincipalSid = [string]$context.ProvisioningPrincipalSid
        $root = Get-LocalAIHgcJournalRoot -ProvisioningPrincipalSid $context.ProvisioningPrincipalSid
        $journal = Read-LocalAIHgcJournal -JournalRoot $root
        return [pscustomobject]@{
            Status=$(if ([string]$journal.Active.State -in @('Free','RestoredVerified')) {'Available'} else {'Blocked'})
            State=[string]$journal.Active.State
            OriginKind=[string]$journal.Active.Origin.OriginKind
            LastUpdatedAt=[string]$journal.Active.UpdatedAt
            Reason=[string]$journal.Active.UnresolvedBlocker
        }
    }
    catch {
        return [pscustomobject]@{Status='CoordinatorUnavailable';State='Unknown';OriginKind='';LastUpdatedAt='';Reason=$_.Exception.Message}
    }
}


function Initialize-LocalAIHgcPowerNative {
    if ('LocalAI.HgcPowerNative' -as [type]) { return }
    $definition = @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
namespace LocalAI {
 public static class HgcPowerNative {
  static readonly Guid Subgroup = new Guid("54533251-82be-4824-96c1-47b60b740d00");
  static readonly Guid Setting = new Guid("bc5038f7-23e0-4960-96da-33abaf5935ec");
  [DllImport("powrprof.dll")] static extern UInt32 PowerGetActiveScheme(IntPtr root,out IntPtr guid);
  [DllImport("powrprof.dll")] static extern UInt32 PowerReadACValueIndex(IntPtr root,ref Guid scheme,ref Guid group,ref Guid setting,out UInt32 value);
  [DllImport("powrprof.dll")] static extern UInt32 PowerReadDCValueIndex(IntPtr root,ref Guid scheme,ref Guid group,ref Guid setting,out UInt32 value);
  [DllImport("powrprof.dll")] static extern UInt32 PowerWriteACValueIndex(IntPtr root,ref Guid scheme,ref Guid group,ref Guid setting,UInt32 value);
  [DllImport("powrprof.dll")] static extern UInt32 PowerWriteDCValueIndex(IntPtr root,ref Guid scheme,ref Guid group,ref Guid setting,UInt32 value);
  [DllImport("powrprof.dll")] static extern UInt32 PowerSetActiveScheme(IntPtr root,ref Guid scheme);
  [DllImport("kernel32.dll")] static extern IntPtr LocalFree(IntPtr memory);
  static void Check(UInt32 code,string op){if(code!=0)throw new Win32Exception((int)code,op+" failed (Win32 "+code+").");}
  public static Guid Active(){IntPtr p=IntPtr.Zero;Check(PowerGetActiveScheme(IntPtr.Zero,out p),"PowerGetActiveScheme");if(p==IntPtr.Zero)throw new InvalidOperationException("Active scheme pointer is empty.");try{return (Guid)Marshal.PtrToStructure(p,typeof(Guid));}finally{LocalFree(p);}}
  public static UInt32 Read(Guid s,bool ac){UInt32 v;Guid g=Subgroup;Guid k=Setting;Check(ac?PowerReadACValueIndex(IntPtr.Zero,ref s,ref g,ref k,out v):PowerReadDCValueIndex(IntPtr.Zero,ref s,ref g,ref k,out v),ac?"PowerReadACValueIndex":"PowerReadDCValueIndex");return v;}
  public static void Write(Guid s,bool ac,UInt32 v){Guid g=Subgroup;Guid k=Setting;Check(ac?PowerWriteACValueIndex(IntPtr.Zero,ref s,ref g,ref k,v):PowerWriteDCValueIndex(IntPtr.Zero,ref s,ref g,ref k,v),ac?"PowerWriteACValueIndex":"PowerWriteDCValueIndex");}
  public static void Activate(Guid s){Check(PowerSetActiveScheme(IntPtr.Zero,ref s),"PowerSetActiveScheme");}
 }
}
'@
    Add-Type -TypeDefinition $definition -Language CSharp -ErrorAction Stop | Out-Null
}

function Get-LocalAIHgcPowerActiveScheme {
    if ($null -ne $script:LocalAIHgcPowerTestAdapter) { return [Guid](& $script:LocalAIHgcPowerTestAdapter.GetActiveScheme) }
    Initialize-LocalAIHgcPowerNative
    return [LocalAI.HgcPowerNative]::Active()
}
function Get-LocalAIHgcPowerIndex {
    param([Guid]$Scheme,[ValidateSet('AC','DC')][string]$Side)
    if ($null -ne $script:LocalAIHgcPowerTestAdapter) {
        if ($Side -eq 'AC') { return [UInt32](& $script:LocalAIHgcPowerTestAdapter.ReadAC $Scheme) }
        return [UInt32](& $script:LocalAIHgcPowerTestAdapter.ReadDC $Scheme)
    }
    Initialize-LocalAIHgcPowerNative
    return [LocalAI.HgcPowerNative]::Read($Scheme,($Side -eq 'AC'))
}
function Set-LocalAIHgcPowerIndex {
    param([Guid]$Scheme,[ValidateSet('AC','DC')][string]$Side,[ValidateRange(0,100)][UInt32]$Value)
    if ($null -ne $script:LocalAIHgcPowerTestAdapter) {
        if ($Side -eq 'AC') { & $script:LocalAIHgcPowerTestAdapter.WriteAC $Scheme $Value }
        else { & $script:LocalAIHgcPowerTestAdapter.WriteDC $Scheme $Value }
        return
    }
    Initialize-LocalAIHgcPowerNative
    [LocalAI.HgcPowerNative]::Write($Scheme,($Side -eq 'AC'),$Value)
}
function Invoke-LocalAIHgcPowerActivate {
    param([Guid]$Scheme)
    if ($null -ne $script:LocalAIHgcPowerTestAdapter) { & $script:LocalAIHgcPowerTestAdapter.Activate $Scheme; return }
    Initialize-LocalAIHgcPowerNative
    [LocalAI.HgcPowerNative]::Activate($Scheme)
}
function New-LocalAIHgcProcessorPolicyPlan {
    param([ValidateRange(20,99)][int]$MaximumPerformancePercent,[ValidateRange(0,100)][UInt32]$OriginalAC,[ValidateRange(0,100)][UInt32]$OriginalDC)
    return [pscustomobject]@{
        OriginalAC=$OriginalAC;OriginalDC=$OriginalDC
        AppliedAC=[UInt32][Math]::Min([double]$OriginalAC,[double]$MaximumPerformancePercent)
        AppliedDC=[UInt32][Math]::Min([double]$OriginalDC,[double]$MaximumPerformancePercent)
        RequestedMaximumPerformancePercent=$MaximumPerformancePercent
    }
}
function Get-LocalAIHgcProcessorRestoreDecision {
    param([ValidateRange(0,100)][UInt32]$CurrentValue,[ValidateRange(0,100)][UInt32]$OriginalValue,[ValidateRange(0,100)][UInt32]$AppliedValue)
    if ($CurrentValue -eq $OriginalValue) { return 'NotNeeded' }
    if ($CurrentValue -eq $AppliedValue) { return 'Restore' }
    return 'ExternalConflict'
}
function Assert-LocalAIHgcBenchmarkLeaseOwnerThread {
    param([Parameter(Mandatory=$true)]$Lease)
    if ($null -eq $Lease -or [string]::IsNullOrWhiteSpace([string]$Lease.LeaseId)) { throw 'HGC benchmark lease token is invalid.' }
    if (-not $script:LocalAIHgcActiveLeases.ContainsKey([string]$Lease.LeaseId) -or -not [object]::ReferenceEquals($script:LocalAIHgcActiveLeases[[string]$Lease.LeaseId],$Lease)) { throw 'HGC benchmark lease is not the active in-process owner record.' }
    if ([int]$Lease.OwnerThreadId -ne [System.Threading.Thread]::CurrentThread.ManagedThreadId -or [int]$Lease.OwnerPid -ne $PID) { throw 'HGC benchmark lease crossed its process/thread ownership boundary.' }
    if ([bool]$Lease.Released) { throw 'HGC benchmark lease was already released.' }
}
function Save-LocalAIHgcBenchmarkState {
    param([Parameter(Mandatory=$true)]$Lease,[Parameter(Mandatory=$true)]$Active)
    $Active.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
    Write-LocalAIHgcAtomicJson -Path $Lease.ActivePath -Value $Active
}
function Restore-LocalAIHgcProcessorPolicy {
    param([Parameter(Mandatory=$true)]$Lease,[Parameter(Mandatory=$true)]$Active)
    $p=$Active.ProcessorPolicy
    $scheme=[Guid]::Empty
    if ($null -eq $p -or -not [Guid]::TryParse([string]$p.OriginalSchemeGuid,[ref]$scheme)) { throw 'Processor-policy recovery journal is missing or has an invalid scheme GUID.' }
    $p.Status='RestoreInProgress';Save-LocalAIHgcBenchmarkState -Lease $Lease -Active $Active
    $allSafe=$true;$anyWrite=$false
    foreach($side in @('AC','DC')){
        $entry=$p.$side
        try {
            $current=Get-LocalAIHgcPowerIndex -Scheme $scheme -Side $side
            $decision=Get-LocalAIHgcProcessorRestoreDecision -CurrentValue $current -OriginalValue ([UInt32]$entry.OriginalValue) -AppliedValue ([UInt32]$entry.AppliedValue)
            if($decision -eq 'ExternalConflict'){$entry.Status='ExternalConflict';$entry.ConflictReason='Value is neither the recorded original nor exact LocalAI-applied value; preserved.';$allSafe=$false;Save-LocalAIHgcBenchmarkState $Lease $Active;continue}
            if($decision -eq 'Restore'){
                if((Get-LocalAIHgcPowerIndex -Scheme $scheme -Side $side) -ne [UInt32]$entry.AppliedValue){$entry.Status='ExternalConflict';$entry.ConflictReason='Value changed immediately before restore; no overwrite.';$allSafe=$false;Save-LocalAIHgcBenchmarkState $Lease $Active;continue}
                $entry.Status='RestoreWriteUnknown';Save-LocalAIHgcBenchmarkState $Lease $Active
                Add-LocalAIHgcJournalEvent -JournalRoot $Lease.JournalRoot -Event ([pscustomobject]@{SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=(Get-Date).ToUniversalTime().ToString('o');EventType='ProcessorPolicyRestoreIntent';LeaseId=$Lease.LeaseId;Side=$side;OriginalValue=$entry.OriginalValue;AppliedValue=$entry.AppliedValue})
                Set-LocalAIHgcPowerIndex -Scheme $scheme -Side $side -Value ([UInt32]$entry.OriginalValue)
                $current=Get-LocalAIHgcPowerIndex -Scheme $scheme -Side $side
                if($current -ne [UInt32]$entry.OriginalValue){throw 'Restoration readback mismatch.'}
                $anyWrite=$true
            }
            $entry.RestoredReadbackValue=[UInt32]$current;$entry.Status='RestoreVerified';Save-LocalAIHgcBenchmarkState $Lease $Active
        } catch {$entry.Status='RestoreFailed';$entry.ConflictReason=$_.Exception.Message;$allSafe=$false;try{Save-LocalAIHgcBenchmarkState $Lease $Active}catch{}}
    }
    if($allSafe){
        if($anyWrite -and (Get-LocalAIHgcPowerActiveScheme) -eq $scheme){Invoke-LocalAIHgcPowerActivate -Scheme $scheme}
        foreach($side in @('AC','DC')){if((Get-LocalAIHgcPowerIndex -Scheme $scheme -Side $side) -ne [UInt32]$p.$side.OriginalValue){$allSafe=$false}}
    }
    if($allSafe){$p.Status='RestoredVerified';$p.RestoredVerifiedAt=(Get-Date).ToUniversalTime().ToString('o');Save-LocalAIHgcBenchmarkState $Lease $Active;return $true}
    $p.Status='RestoreBlocked';Save-LocalAIHgcBenchmarkState $Lease $Active;return $false
}

function Recover-LocalAIHgcAbandonedBenchmarkSession {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$JournalRoot,[Parameter(Mandatory=$true)]$Active,[Parameter(Mandatory=$true)][string]$CurrentOwnerSid)

    if ([string]$Active.LeaseMode -ne 'BenchmarkSession') {
        return [pscustomobject]@{Recovered=$false;Status='BlockedUnresolved';Reason='Abandoned HGC owner did not hold a benchmark-session lease.'}
    }
    if ([string]$Active.OwnerSid -ne $CurrentOwnerSid) {
        return [pscustomobject]@{Recovered=$false;Status='BlockedUnresolved';Reason='Abandoned benchmark session belongs to a different OwnerSid. Cross-SID recovery is prohibited.'}
    }
    if ([string]$Active.DispatchState -ne 'NotEntered' -or -not [string]::IsNullOrWhiteSpace([string]$Active.DispatchId)) {
        return [pscustomobject]@{Recovered=$false;Status='BlockedUnresolved';Reason='Abandoned benchmark session has a possibly-entered generation dispatch. Same DispatchId outcome reconciliation is required; no policy restore or retry is authorized.'}
    }
    foreach ($counter in @('HttpGenerationDispatchCount','HttpRequestBytesCommittedCount','ProcessStartCount','ProcessCreatedCount','ResumeAuthorizationCommitCount','BrokerResumeThreadApiEntryCount','BrokerResumeThreadApiReturnCount','ProcessResumedCount','GenerationCount')) {
        if ($null -ne $Active.PSObject.Properties[$counter] -and [Int64]$Active.$counter -ne 0) {
            return [pscustomobject]@{Recovered=$false;Status='BlockedUnresolved';Reason=('Abandoned benchmark session has nonzero {0}; no-handoff cannot be proven.' -f $counter)}
        }
    }
    if ($null -eq $Active.ProcessorPolicy -or [string]::IsNullOrWhiteSpace([string]$Active.ProcessorPolicy.OriginalSchemeGuid)) {
        return [pscustomobject]@{Recovered=$false;Status='BlockedUnresolved';Reason='Abandoned benchmark journal lacks the complete processor-policy baseline.'}
    }

    $lease=[pscustomobject]@{LeaseId=[string]$Active.LeaseId;ActivePath=(Join-Path $JournalRoot 'Active.json');JournalRoot=$JournalRoot}
    $restored=$false
    try { $restored=Restore-LocalAIHgcProcessorPolicy -Lease $lease -Active $Active }
    catch { return [pscustomobject]@{Recovered=$false;Status='BlockedUnresolved';Reason=('Abandoned processor-policy recovery failed: '+$_.Exception.Message)} }
    if (-not $restored) {
        $Active.State='BlockedUnresolved';$Active.Outcome='RestoreFailed'
        $Active.UnresolvedBlocker='Abandoned benchmark session processor-policy recovery did not verify both AC/DC original values.'
        try { Write-LocalAIHgcAtomicJson -Path $lease.ActivePath -Value $Active } catch { }
        return [pscustomobject]@{Recovered=$false;Status='BlockedUnresolved';Reason=[string]$Active.UnresolvedBlocker}
    }

    $now=(Get-Date).ToUniversalTime().ToString('o')
    Add-LocalAIHgcJournalEvent -JournalRoot $JournalRoot -Event ([pscustomobject]@{
        SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=$now
        EventType='AbandonedBenchmarkSessionRecovered';LeaseId=$Active.LeaseId;RequestId=$Active.RequestId
        OriginalOwnerPid=$Active.OwnerPid;OriginalOwnerSid=$Active.OwnerSid
        RecoveryOwnerPid=$PID;RecoveryOwnerSid=$CurrentOwnerSid;DispatchState='NotEntered'
        ProcessorPolicyStatus=[string]$Active.ProcessorPolicy.Status;ProcessorPolicyRestored=$true
    })
    $Active.State='RestoredVerified';$Active.Outcome='AbandonedOwnerRecovered';$Active.UnresolvedBlocker=''
    $Active.RecoveredAt=$now;$Active.RecoveryOwnerPid=$PID;$Active.RecoveryOwnerSid=$CurrentOwnerSid
    Write-LocalAIHgcAtomicJson -Path $lease.ActivePath -Value $Active
    return [pscustomobject]@{Recovered=$true;Status='RestoredVerified';Reason='Same-OwnerSid abandoned session recovered; no dispatch/process handoff was recorded and AC/DC originals were verified.'}
}

function Begin-LocalAIBenchmarkSession {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$WorkspaceRoot,
        [Parameter(Mandatory=$true)]$Origin,
        [Parameter(Mandatory=$true)][ValidateRange(20,99)][int]$MaximumPerformancePercent,
        [Parameter(Mandatory=$true)][string]$FrozenPolicyHash,
        [Parameter(Mandatory=$true)][string]$FrozenPlanHash
    )
    $originCheck=Test-LocalAIHgcOrigin -Origin $Origin -PayloadSha256 $FrozenPlanHash
    if(-not $originCheck.Valid -or $originCheck.OriginKind -notin @('BenchmarkCampaign','FormalQualification')){return [pscustomobject]@{Status='Blocked';Lease=$null;Reason=('Invalid benchmark origin: '+(@($originCheck.Errors)-join ','))}}
    if($FrozenPolicyHash -notmatch '^[0-9a-fA-F]{64}    $mutex=$null;$owns=$false;$release=$false;$active=$null;$journalRoot=''
    try{
        $context=Get-LocalAIHgcEnrollmentTrust -WorkspaceRoot $WorkspaceRoot
        $script:LocalAIHgcCurrentHostId=[string]$context.Identity.HostId;$script:LocalAIHgcCurrentOwnerSid=[string]$context.OwnerSid
        $script:LocalAIHgcProvisioningPrincipalSid=[string]$context.ProvisioningPrincipalSid
        $journalRoot=Get-LocalAIHgcJournalRoot -ProvisioningPrincipalSid $context.ProvisioningPrincipalSid
        $mutex=Open-LocalAIHgcVerifiedMutex -EnrollmentContext $context
        $abandoned=$false
        try{$owns=$mutex.WaitOne(0)}catch [System.Threading.AbandonedMutexException]{$owns=$true;$abandoned=$true}
        if(-not $owns){$mutex.Dispose();return [pscustomobject]@{Status='Busy';Lease=$null;Reason='Host generation lane is occupied; no benchmark policy or generation was started.'}}
        $journal=Read-LocalAIHgcJournal -JournalRoot $journalRoot
        if([string]$journal.Active.State -notin @('Free','RestoredVerified')){
            if($abandoned){
                $recovery=Recover-LocalAIHgcAbandonedBenchmarkSession -JournalRoot $journalRoot -Active $journal.Active -CurrentOwnerSid ([string]$context.OwnerSid)
                if(-not $recovery.Recovered){throw ('BlockedUnresolved: abandoned HGC session recovery refused: '+$recovery.Reason)}
                $journal=Read-LocalAIHgcJournal -JournalRoot $journalRoot
            }else{
                throw ('BlockedUnresolved: prior host state is '+[string]$journal.Active.State+'. No benchmark policy or generation is permitted.')
            }
        }
        $identity=$context.Identity;$scheme=Get-LocalAIHgcPowerActiveScheme
        $ac=Get-LocalAIHgcPowerIndex -Scheme $scheme -Side AC;$dc=Get-LocalAIHgcPowerIndex -Scheme $scheme -Side DC
        if($ac -gt 100 -or $dc -gt 100){throw 'Processor maximum-performance indexes are outside 0–100.'}
        $plan=New-LocalAIHgcProcessorPolicyPlan -MaximumPerformancePercent $MaximumPerformancePercent -OriginalAC $ac -OriginalDC $dc
        $leaseId=[Guid]::NewGuid().ToString('N');$now=(Get-Date).ToUniversalTime().ToString('o')
        $active=[pscustomobject]@{
            SchemaVersion=1;State='BenchmarkPreparing';HostId=$identity.HostId;OwnerSid=$identity.OwnerSid;TransactionId=[Guid]::NewGuid().ToString('N')
            LeaseId=$leaseId;LeaseMode='BenchmarkSession';OwnerPid=$identity.ProcessId;ProcessCreationFileTimeUtc=$identity.ProcessCreationFileTimeUtc
            SessionId=$identity.SessionId;ManagedThreadId=$identity.ManagedThreadId;LeaseAcquiredAt=$now;WorkspaceRoot=[System.IO.Path]::GetFullPath($WorkspaceRoot)
            Origin=$Origin;CampaignId=[string]$Origin.CampaignId;RequestId=[string]$Origin.RequestId;AdmissionAttemptId=[Guid]::NewGuid().ToString('N')
            DispatchId='';DispatchState='NotEntered';PayloadSha256=$FrozenPlanHash.ToLowerInvariant();FrozenPlanSha256=$FrozenPlanHash.ToLowerInvariant()
            FrozenPolicySha256=$FrozenPolicyHash.ToLowerInvariant();HttpGenerationDispatchCount=0;HttpRequestBytesCommittedCount=0;HttpRequestBytesCommitted=0
            ProcessStartCount=0;ProcessCreatedCount=0;ResumeAuthorizationCommitCount=0;BrokerResumeThreadApiEntryCount=0;BrokerResumeThreadApiReturnCount=0;ProcessResumedCount=0
            GenerationCount=0;Outcome='InProgress';UpdatedAt=$now;RecoveryState=$(if($abandoned){'AbandonedOwnerInspectionRequired'}else{'Clean'});UnresolvedBlocker=''
            ProcessorPolicy=[pscustomobject]@{
                SchemaVersion=1;Status='Prepared';OriginalSchemeGuid=$scheme.ToString();OriginalAC=[UInt32]$ac;OriginalDC=[UInt32]$dc
                AppliedAC=[UInt32]$plan.AppliedAC;AppliedDC=[UInt32]$plan.AppliedDC;RequestedMaximumPerformancePercent=$MaximumPerformancePercent
                AC=[pscustomobject]@{OriginalValue=[UInt32]$ac;AppliedValue=[UInt32]$plan.AppliedAC;Status='NotApplied';RestoreObservedValue=$null;RestoredReadbackValue=$null;ConflictReason=''}
                DC=[pscustomobject]@{OriginalValue=[UInt32]$dc;AppliedValue=[UInt32]$plan.AppliedDC;Status='NotApplied';RestoreObservedValue=$null;RestoredReadbackValue=$null;ConflictReason=''}
            }
        }
        Write-LocalAIHgcAtomicJson -Path $journal.ActivePath -Value $active
        Add-LocalAIHgcJournalEvent -JournalRoot $journalRoot -Event ([pscustomobject]@{SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=$now;EventType='BenchmarkSessionPrepared';LeaseId=$leaseId;RequestId=$active.RequestId;FrozenPlanSha256=$active.FrozenPlanSha256;FrozenPolicySha256=$active.FrozenPolicySha256;ProcessorPolicy=$active.ProcessorPolicy})
        $active.State='BenchmarkPolicyApplying';$active.ProcessorPolicy.Status='Applying';Write-LocalAIHgcAtomicJson -Path $journal.ActivePath -Value $active
        foreach($side in @('AC','DC')){
            $e=$active.ProcessorPolicy.$side
            if([UInt32]$e.AppliedValue -eq [UInt32]$e.OriginalValue){$e.Status='NotNeeded';continue}
            if((Get-LocalAIHgcPowerActiveScheme) -ne $scheme){throw 'Active power scheme changed before policy write; no switch or overwrite is allowed.'}
            if((Get-LocalAIHgcPowerIndex -Scheme $scheme -Side $side) -ne [UInt32]$e.OriginalValue){throw ('{0} power value changed after baseline capture; no overwrite.' -f $side)}
            $e.Status='ApplyWriteUnknown';Write-LocalAIHgcAtomicJson -Path $journal.ActivePath -Value $active
            Add-LocalAIHgcJournalEvent -JournalRoot $journalRoot -Event ([pscustomobject]@{SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=(Get-Date).ToUniversalTime().ToString('o');EventType='ProcessorPolicyApplyIntent';LeaseId=$leaseId;Side=$side;OriginalValue=$e.OriginalValue;AppliedValue=$e.AppliedValue})
            Set-LocalAIHgcPowerIndex -Scheme $scheme -Side $side -Value ([UInt32]$e.AppliedValue)
            if((Get-LocalAIHgcPowerIndex -Scheme $scheme -Side $side) -ne [UInt32]$e.AppliedValue){throw ('{0} policy apply readback mismatch.' -f $side)}
            $e.Status='AppliedVerified';Write-LocalAIHgcAtomicJson -Path $journal.ActivePath -Value $active
        }
        if((Get-LocalAIHgcPowerActiveScheme) -ne $scheme){throw 'Active Windows power scheme changed during policy application.'}
        $changed=@('AC','DC' | Where-Object {$active.ProcessorPolicy.$_.Status -eq 'AppliedVerified'}).Count -gt 0
        if($changed){Invoke-LocalAIHgcPowerActivate -Scheme $scheme}
        if((Get-LocalAIHgcPowerActiveScheme) -ne $scheme){throw 'Active scheme changed during policy activation.'}
        foreach($side in @('AC','DC')){if((Get-LocalAIHgcPowerIndex -Scheme $scheme -Side $side) -ne [UInt32]$active.ProcessorPolicy.$side.AppliedValue){throw ('{0} policy final readback mismatch.' -f $side)}}
        $active.State='BenchmarkHeld';$active.ProcessorPolicy.Status='AppliedVerified';$active.PolicyAppliedVerifiedAt=(Get-Date).ToUniversalTime().ToString('o')
        Write-LocalAIHgcAtomicJson -Path $journal.ActivePath -Value $active
        $lease=[pscustomobject]@{
            LeaseId=$leaseId;RequestId=$active.RequestId;AdmissionAttemptId=$active.AdmissionAttemptId;PayloadSha256=$active.PayloadSha256
            FrozenPlanSha256=$active.FrozenPlanSha256;FrozenPolicySha256=$active.FrozenPolicySha256;Origin=$Origin
            WorkspaceRoot=$active.WorkspaceRoot;JournalRoot=$journalRoot;ActivePath=$journal.ActivePath;Mutex=$mutex
            OwnerThreadId=$identity.ManagedThreadId;OwnerPid=$identity.ProcessId;OwnerSid=$identity.OwnerSid;DispatchId='';Released=$false;Blocked=$false;LeaseMode='BenchmarkSession'
        }
        $script:LocalAIHgcActiveLeases[$leaseId]=$lease
        return [pscustomobject]@{Status='Admitted';Lease=$lease;Reason='Host benchmark lease and AC/DC processor policy applied and read-back verified.'}
    }catch{
        $reason=$_.Exception.Message;$state='Free'
        if($null -ne $active){
            if($active.ProcessorPolicy -and @('AC','DC' | Where-Object {$active.ProcessorPolicy.$_.Status -in @('AppliedVerified','ApplyWriteUnknown')}).Count -gt 0){
                $rollbackLease=[pscustomobject]@{LeaseId=$active.LeaseId;ActivePath=$journal.ActivePath;JournalRoot=$journalRoot}
                try{if(-not (Restore-LocalAIHgcProcessorPolicy -Lease $rollbackLease -Active $active)){$state='BlockedUnresolved'}}catch{$state='BlockedUnresolved';$reason+='; rollback failed: '+$_.Exception.Message}
            }
            if($reason.StartsWith('BlockedUnresolved:')){$state='BlockedUnresolved'}
            $active.State=$state;$active.Outcome=if($state -eq 'Free'){'RejectedBeforeDispatch'}else{'OutcomeUnknown'}
            $active.UnresolvedBlocker=if($state -eq 'Free'){''}else{'Benchmark admission or power restoration remains unresolved: '+$reason}
            try{Write-LocalAIHgcAtomicJson -Path $journal.ActivePath -Value $active}catch{$state='BlockedUnresolved'}
        }elseif($reason.StartsWith('BlockedUnresolved:')){$state='BlockedUnresolved'}
        if($owns -and $null -ne $mutex){try{$mutex.ReleaseMutex();$release=$true}catch{}}
        if($release){$mutex.Dispose()}
        return [pscustomobject]@{Status=$(if($state -eq 'BlockedUnresolved'){'BlockedUnresolved'}else{'Blocked'});Lease=$null;Reason=$reason}
    }
}

function Start-LocalAIHgcBenchmarkHttpDispatch {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$SessionLease,[Parameter(Mandatory=$true)]$Origin,[Parameter(Mandatory=$true)][string]$Route,[Parameter(Mandatory=$true)][string]$PayloadSha256)
    Assert-LocalAIHgcBenchmarkLeaseOwnerThread -Lease $SessionLease
    if ([bool]$SessionLease.Blocked) { throw 'HGC benchmark session has an unresolved generation outcome. No new dispatch is permitted.' }
    $originCheck=Test-LocalAIHgcOrigin -Origin $Origin -PayloadSha256 $PayloadSha256
    if(-not $originCheck.Valid -or $originCheck.OriginKind -notin @('BenchmarkCampaign','FormalQualification')){throw ('Invalid benchmark dispatch origin: '+(@($originCheck.Errors)-join ','))}
    if($Route -notin @('/v1/chat/completions','/chat/completions','/v1/messages','/api/v1/generate','/api/v1/generate/stream')){throw ('Benchmark route is not allowlisted: '+$Route)}
    if($PayloadSha256 -notmatch '^[0-9a-fA-F]{64}$'){throw 'Benchmark dispatch payload hash is invalid.'}
    $active=Get-Content -LiteralPath $SessionLease.ActivePath -Raw -Encoding UTF8|ConvertFrom-Json
    if($active.LeaseId -ne $SessionLease.LeaseId -or $active.State -ne 'BenchmarkHeld' -or $active.DispatchState -ne 'NotEntered'){throw 'No unused benchmark dispatch opportunity is recorded.'}
    if($active.FrozenPlanSha256 -ne $SessionLease.FrozenPlanSha256 -or $active.FrozenPolicySha256 -ne $SessionLease.FrozenPolicySha256){throw 'Benchmark plan or policy identity changed.'}
    if([string]$Origin.OriginKind -eq 'BenchmarkCampaign'){
        if([string]$Origin.CampaignId -ne [string]$active.CampaignId){throw 'Benchmark campaign identity changed.'}
    }elseif([string]$Origin.OriginKind -eq 'FormalQualification'){
        if([string]$Origin.QualificationRunId -ne [string]$active.Origin.QualificationRunId -or [string]$Origin.QualificationUnitId -ne [string]$active.Origin.QualificationUnitId){throw 'Formal-qualification run/unit identity changed.'}
    }else{throw 'Only BenchmarkCampaign or FormalQualification origins may use a benchmark-session lease.'}
    $dispatch=[Guid]::NewGuid().ToString('N');$attempt=[Guid]::NewGuid().ToString('N');$now=(Get-Date).ToUniversalTime().ToString('o')
    $active.RequestId=[string]$Origin.RequestId;$active.AdmissionAttemptId=$attempt;$active.LastOrigin=$Origin;$active.PayloadSha256=$PayloadSha256.ToLowerInvariant()
    $active.DispatchId=$dispatch;$active.DispatchState='DispatchPreparing';$active.HttpGenerationDispatchCount=[int]$active.HttpGenerationDispatchCount+1
    Write-LocalAIHgcAtomicJson -Path $SessionLease.ActivePath -Value $active
    $event=[pscustomobject]@{SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=$now;EventType='BenchmarkHttpGenerationDispatchCallEntered';LeaseId=$SessionLease.LeaseId;RequestId=$active.RequestId;AdmissionAttemptId=$attempt;DispatchId=$dispatch;PayloadSha256=$active.PayloadSha256;Route=$Route;Origin=$Origin;FrozenPlanSha256=$active.FrozenPlanSha256;FrozenPolicySha256=$active.FrozenPolicySha256}
    Add-LocalAIHgcJournalEvent -JournalRoot $SessionLease.JournalRoot -Event $event
    $active.DispatchState='CallEntered';$active.LastEventId=$event.EventId;Write-LocalAIHgcAtomicJson -Path $SessionLease.ActivePath -Value $active
    $SessionLease.DispatchId=$dispatch;$SessionLease.RequestId=$active.RequestId;$SessionLease.AdmissionAttemptId=$attempt
    return [pscustomobject]@{DispatchId=$dispatch;AdmissionAttemptId=$attempt;RequestId=$active.RequestId;CallEnteredAt=$now}
}
function Record-LocalAIHgcBenchmarkRequestBytesCommitted {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$SessionLease,[Parameter(Mandatory=$true)][ValidateRange(1,104857600)][int]$ByteCount)
    Assert-LocalAIHgcBenchmarkLeaseOwnerThread -Lease $SessionLease
    if([string]::IsNullOrWhiteSpace([string]$SessionLease.DispatchId)){throw 'Benchmark request bytes cannot be committed without the same DispatchId.'}
    $a=Get-Content -LiteralPath $SessionLease.ActivePath -Raw -Encoding UTF8|ConvertFrom-Json
    if($a.LeaseId -ne $SessionLease.LeaseId -or $a.DispatchId -ne $SessionLease.DispatchId -or $a.DispatchState -notin @('CallEntered','BytesCommitted')){throw 'Benchmark journal does not match the request-byte commit.'}
    $e=[pscustomobject]@{SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=(Get-Date).ToUniversalTime().ToString('o');EventType='BenchmarkHttpRequestBytesCommitted';LeaseId=$SessionLease.LeaseId;RequestId=$SessionLease.RequestId;AdmissionAttemptId=$SessionLease.AdmissionAttemptId;DispatchId=$SessionLease.DispatchId;ByteCount=$ByteCount;PayloadSha256=$a.PayloadSha256}
    $a.DispatchState='BytesCommitPreparing';$a.HttpRequestBytesCommittedCount=[int]$a.HttpRequestBytesCommittedCount+1;$a.HttpRequestBytesCommitted=[Int64]$a.HttpRequestBytesCommitted+$ByteCount
    Write-LocalAIHgcAtomicJson -Path $SessionLease.ActivePath -Value $a;Add-LocalAIHgcJournalEvent -JournalRoot $SessionLease.JournalRoot -Event $e
    $a.DispatchState='BytesCommitted';$a.LastEventId=$e.EventId;Write-LocalAIHgcAtomicJson -Path $SessionLease.ActivePath -Value $a
}
function Complete-LocalAIHgcBenchmarkHttpDispatch {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$SessionLease,[Parameter(Mandatory=$true)][ValidateSet('Completed','TerminalFailure','OutcomeUnknown','RejectedBeforeDispatch')][string]$Outcome,[string]$ResponseSha256='',[string]$TerminalEvidenceRef='',[string]$ErrorSummary='')
    Assert-LocalAIHgcBenchmarkLeaseOwnerThread -Lease $SessionLease
    $a=Get-Content -LiteralPath $SessionLease.ActivePath -Raw -Encoding UTF8|ConvertFrom-Json
    if($a.LeaseId -ne $SessionLease.LeaseId){throw 'Benchmark lease/journal identity mismatch.'}
    $dispatch=[string]$SessionLease.DispatchId
    if($Outcome -eq 'RejectedBeforeDispatch' -and $dispatch){throw 'RejectedBeforeDispatch cannot follow a DispatchId.'}
    if($Outcome -in @('Completed','TerminalFailure') -and (-not $dispatch -or $ResponseSha256 -notmatch '^[0-9a-fA-F]{64}$' -or -not $TerminalEvidenceRef)){throw 'Terminal dispatch requires exact same DispatchId, response hash and evidence reference.'}
    if($Outcome -eq 'OutcomeUnknown' -and -not $dispatch){throw 'OutcomeUnknown requires the same possibly-started DispatchId.'}
    $e=[pscustomobject]@{SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=(Get-Date).ToUniversalTime().ToString('o');EventType='BenchmarkGenerationCompleted';LeaseId=$SessionLease.LeaseId;RequestId=$SessionLease.RequestId;AdmissionAttemptId=$SessionLease.AdmissionAttemptId;DispatchId=$dispatch;Outcome=$Outcome;ResponseSha256=$ResponseSha256.ToLowerInvariant();TerminalEvidenceRef=$TerminalEvidenceRef;ErrorSummary=$ErrorSummary;FrozenPlanSha256=$a.FrozenPlanSha256;FrozenPolicySha256=$a.FrozenPolicySha256}
    Add-LocalAIHgcJournalEvent -JournalRoot $SessionLease.JournalRoot -Event $e
    $a.LastDispatchId=$dispatch;$a.LastDispatchOutcome=$Outcome;$a.LastDispatchTerminalEvidenceRef=$TerminalEvidenceRef;$a.LastDispatchResponseSha256=$ResponseSha256.ToLowerInvariant();$a.LastDispatchAt=$e.OccurredAt
    if($Outcome -eq 'OutcomeUnknown'){$a.State='BlockedUnresolved';$a.DispatchState='OutcomeUnknown';$a.Outcome='OutcomeUnknown';$a.UnresolvedBlocker='Benchmark HTTP dispatch may have started. Reconcile the same DispatchId. No new dispatch or retry is permitted.';$SessionLease.Blocked=$true}
    else{if($Outcome -in @('Completed','TerminalFailure')){$a.GenerationCount=[int]$a.GenerationCount+1};$a.DispatchId='';$a.DispatchState='NotEntered';$a.State='BenchmarkHeld'}
    $a.LastEventId=$e.EventId;Write-LocalAIHgcAtomicJson -Path $SessionLease.ActivePath -Value $a;$SessionLease.DispatchId=''
    return [pscustomobject]@{Status=[string]$a.State;Outcome=$Outcome;DispatchId=$dispatch;AdmissionAttemptId=$SessionLease.AdmissionAttemptId}
}
function Complete-LocalAIBenchmarkSession {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Lease,[string]$Outcome='Completed',[string]$ErrorSummary='')
    Assert-LocalAIHgcBenchmarkLeaseOwnerThread -Lease $Lease
    $released=$false
    try{
        $active=Get-Content -LiteralPath $Lease.ActivePath -Raw -Encoding UTF8|ConvertFrom-Json
        if($active.LeaseId -ne $Lease.LeaseId){throw 'Benchmark lease/journal identity mismatch during finalization.'}
        if($active.DispatchId -and $active.DispatchState -ne 'OutcomeUnknown'){throw 'A benchmark dispatch is not terminal; session cannot be finalized.'}
        $wasBlocked=($active.State -eq 'BlockedUnresolved' -or $Lease.Blocked -or $Outcome -eq 'OutcomeUnknown')
        if($wasBlocked){
            $restored=$false
            $active.ProcessorPolicy.Status='HeldForReconciliation'
            $active.ProcessorPolicy.RestoreSuppressedReason='Generation outcome or process custody is unresolved; policy restoration is prohibited until same-identity reconciliation.'
            Write-LocalAIHgcAtomicJson -Path $Lease.ActivePath -Value $active
        }else{
            $restored=Restore-LocalAIHgcProcessorPolicy -Lease $Lease -Active $active
        }
        Add-LocalAIHgcJournalEvent -JournalRoot $Lease.JournalRoot -Event ([pscustomobject]@{SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=(Get-Date).ToUniversalTime().ToString('o');EventType='BenchmarkSessionFinalized';LeaseId=$Lease.LeaseId;Outcome=$Outcome;ProcessorPolicyRestored=$restored;PolicyRestoreSuppressed=[bool]$wasBlocked;GenerationCount=$active.GenerationCount;LastDispatchId=$active.LastDispatchId;LastDispatchOutcome=$active.LastDispatchOutcome;ErrorSummary=$ErrorSummary})
        if($restored -and -not $wasBlocked){$active.State='RestoredVerified';$active.Outcome=$Outcome;$active.UnresolvedBlocker=''}
        else{$active.State='BlockedUnresolved';$active.Outcome=if($wasBlocked){'OutcomeUnknown'}else{'RestoreFailed'};if(-not $active.UnresolvedBlocker){$active.UnresolvedBlocker='Processor-policy restoration or generation outcome remains unresolved.'}}
        $active.LeaseReleasedAt=(Get-Date).ToUniversalTime().ToString('o');Write-LocalAIHgcAtomicJson -Path $Lease.ActivePath -Value $active
        $Lease.Released=$true;$script:LocalAIHgcActiveLeases.Remove([string]$Lease.LeaseId)
        $Lease.Mutex.ReleaseMutex();$released=$true
        return [pscustomobject]@{Status=$active.State;Outcome=$active.Outcome;ProcessorPolicyStatus=$active.ProcessorPolicy.Status;GenerationCount=$active.GenerationCount;Reason=$active.UnresolvedBlocker}
    }finally{if($released){$Lease.Mutex.Dispose();$Lease.Mutex=$null}}
}
 -or $FrozenPlanHash -notmatch '^[0-9a-fA-F]{64}    $mutex=$null;$owns=$false;$release=$false;$active=$null;$journalRoot=''
    try{
        $context=Get-LocalAIHgcEnrollmentTrust -WorkspaceRoot $WorkspaceRoot
        $script:LocalAIHgcCurrentHostId=[string]$context.Identity.HostId;$script:LocalAIHgcCurrentOwnerSid=[string]$context.OwnerSid
        $script:LocalAIHgcProvisioningPrincipalSid=[string]$context.ProvisioningPrincipalSid
        $journalRoot=Get-LocalAIHgcJournalRoot -ProvisioningPrincipalSid $context.ProvisioningPrincipalSid
        $mutex=Open-LocalAIHgcVerifiedMutex -EnrollmentContext $context
        $abandoned=$false
        try{$owns=$mutex.WaitOne(0)}catch [System.Threading.AbandonedMutexException]{$owns=$true;$abandoned=$true}
        if(-not $owns){$mutex.Dispose();return [pscustomobject]@{Status='Busy';Lease=$null;Reason='Host generation lane is occupied; no benchmark policy or generation was started.'}}
        $journal=Read-LocalAIHgcJournal -JournalRoot $journalRoot
        if([string]$journal.Active.State -notin @('Free','RestoredVerified')){
            if($abandoned){
                $recovery=Recover-LocalAIHgcAbandonedBenchmarkSession -JournalRoot $journalRoot -Active $journal.Active -CurrentOwnerSid ([string]$context.OwnerSid)
                if(-not $recovery.Recovered){throw ('BlockedUnresolved: abandoned HGC session recovery refused: '+$recovery.Reason)}
                $journal=Read-LocalAIHgcJournal -JournalRoot $journalRoot
            }else{
                throw ('BlockedUnresolved: prior host state is '+[string]$journal.Active.State+'. No benchmark policy or generation is permitted.')
            }
        }
        $identity=$context.Identity;$scheme=Get-LocalAIHgcPowerActiveScheme
        $ac=Get-LocalAIHgcPowerIndex -Scheme $scheme -Side AC;$dc=Get-LocalAIHgcPowerIndex -Scheme $scheme -Side DC
        if($ac -gt 100 -or $dc -gt 100){throw 'Processor maximum-performance indexes are outside 0–100.'}
        $plan=New-LocalAIHgcProcessorPolicyPlan -MaximumPerformancePercent $MaximumPerformancePercent -OriginalAC $ac -OriginalDC $dc
        $leaseId=[Guid]::NewGuid().ToString('N');$now=(Get-Date).ToUniversalTime().ToString('o')
        $active=[pscustomobject]@{
            SchemaVersion=1;State='BenchmarkPreparing';HostId=$identity.HostId;OwnerSid=$identity.OwnerSid;TransactionId=[Guid]::NewGuid().ToString('N')
            LeaseId=$leaseId;LeaseMode='BenchmarkSession';OwnerPid=$identity.ProcessId;ProcessCreationFileTimeUtc=$identity.ProcessCreationFileTimeUtc
            SessionId=$identity.SessionId;ManagedThreadId=$identity.ManagedThreadId;LeaseAcquiredAt=$now;WorkspaceRoot=[System.IO.Path]::GetFullPath($WorkspaceRoot)
            Origin=$Origin;CampaignId=[string]$Origin.CampaignId;RequestId=[string]$Origin.RequestId;AdmissionAttemptId=[Guid]::NewGuid().ToString('N')
            DispatchId='';DispatchState='NotEntered';PayloadSha256=$FrozenPlanHash.ToLowerInvariant();FrozenPlanSha256=$FrozenPlanHash.ToLowerInvariant()
            FrozenPolicySha256=$FrozenPolicyHash.ToLowerInvariant();HttpGenerationDispatchCount=0;HttpRequestBytesCommittedCount=0;HttpRequestBytesCommitted=0
            ProcessStartCount=0;ProcessCreatedCount=0;ResumeAuthorizationCommitCount=0;BrokerResumeThreadApiEntryCount=0;BrokerResumeThreadApiReturnCount=0;ProcessResumedCount=0
            GenerationCount=0;Outcome='InProgress';UpdatedAt=$now;RecoveryState=$(if($abandoned){'AbandonedOwnerInspectionRequired'}else{'Clean'});UnresolvedBlocker=''
            ProcessorPolicy=[pscustomobject]@{
                SchemaVersion=1;Status='Prepared';OriginalSchemeGuid=$scheme.ToString();OriginalAC=[UInt32]$ac;OriginalDC=[UInt32]$dc
                AppliedAC=[UInt32]$plan.AppliedAC;AppliedDC=[UInt32]$plan.AppliedDC;RequestedMaximumPerformancePercent=$MaximumPerformancePercent
                AC=[pscustomobject]@{OriginalValue=[UInt32]$ac;AppliedValue=[UInt32]$plan.AppliedAC;Status='NotApplied';RestoreObservedValue=$null;RestoredReadbackValue=$null;ConflictReason=''}
                DC=[pscustomobject]@{OriginalValue=[UInt32]$dc;AppliedValue=[UInt32]$plan.AppliedDC;Status='NotApplied';RestoreObservedValue=$null;RestoredReadbackValue=$null;ConflictReason=''}
            }
        }
        Write-LocalAIHgcAtomicJson -Path $journal.ActivePath -Value $active
        Add-LocalAIHgcJournalEvent -JournalRoot $journalRoot -Event ([pscustomobject]@{SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=$now;EventType='BenchmarkSessionPrepared';LeaseId=$leaseId;RequestId=$active.RequestId;FrozenPlanSha256=$active.FrozenPlanSha256;FrozenPolicySha256=$active.FrozenPolicySha256;ProcessorPolicy=$active.ProcessorPolicy})
        $active.State='BenchmarkPolicyApplying';$active.ProcessorPolicy.Status='Applying';Write-LocalAIHgcAtomicJson -Path $journal.ActivePath -Value $active
        foreach($side in @('AC','DC')){
            $e=$active.ProcessorPolicy.$side
            if([UInt32]$e.AppliedValue -eq [UInt32]$e.OriginalValue){$e.Status='NotNeeded';continue}
            if((Get-LocalAIHgcPowerActiveScheme) -ne $scheme){throw 'Active power scheme changed before policy write; no switch or overwrite is allowed.'}
            if((Get-LocalAIHgcPowerIndex -Scheme $scheme -Side $side) -ne [UInt32]$e.OriginalValue){throw ('{0} power value changed after baseline capture; no overwrite.' -f $side)}
            $e.Status='ApplyWriteUnknown';Write-LocalAIHgcAtomicJson -Path $journal.ActivePath -Value $active
            Add-LocalAIHgcJournalEvent -JournalRoot $journalRoot -Event ([pscustomobject]@{SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=(Get-Date).ToUniversalTime().ToString('o');EventType='ProcessorPolicyApplyIntent';LeaseId=$leaseId;Side=$side;OriginalValue=$e.OriginalValue;AppliedValue=$e.AppliedValue})
            Set-LocalAIHgcPowerIndex -Scheme $scheme -Side $side -Value ([UInt32]$e.AppliedValue)
            if((Get-LocalAIHgcPowerIndex -Scheme $scheme -Side $side) -ne [UInt32]$e.AppliedValue){throw ('{0} policy apply readback mismatch.' -f $side)}
            $e.Status='AppliedVerified';Write-LocalAIHgcAtomicJson -Path $journal.ActivePath -Value $active
        }
        if((Get-LocalAIHgcPowerActiveScheme) -ne $scheme){throw 'Active Windows power scheme changed during policy application.'}
        $changed=@('AC','DC' | Where-Object {$active.ProcessorPolicy.$_.Status -eq 'AppliedVerified'}).Count -gt 0
        if($changed){Invoke-LocalAIHgcPowerActivate -Scheme $scheme}
        if((Get-LocalAIHgcPowerActiveScheme) -ne $scheme){throw 'Active scheme changed during policy activation.'}
        foreach($side in @('AC','DC')){if((Get-LocalAIHgcPowerIndex -Scheme $scheme -Side $side) -ne [UInt32]$active.ProcessorPolicy.$side.AppliedValue){throw ('{0} policy final readback mismatch.' -f $side)}}
        $active.State='BenchmarkHeld';$active.ProcessorPolicy.Status='AppliedVerified';$active.PolicyAppliedVerifiedAt=(Get-Date).ToUniversalTime().ToString('o')
        Write-LocalAIHgcAtomicJson -Path $journal.ActivePath -Value $active
        $lease=[pscustomobject]@{
            LeaseId=$leaseId;RequestId=$active.RequestId;AdmissionAttemptId=$active.AdmissionAttemptId;PayloadSha256=$active.PayloadSha256
            FrozenPlanSha256=$active.FrozenPlanSha256;FrozenPolicySha256=$active.FrozenPolicySha256;Origin=$Origin
            WorkspaceRoot=$active.WorkspaceRoot;JournalRoot=$journalRoot;ActivePath=$journal.ActivePath;Mutex=$mutex
            OwnerThreadId=$identity.ManagedThreadId;OwnerPid=$identity.ProcessId;OwnerSid=$identity.OwnerSid;DispatchId='';Released=$false;Blocked=$false;LeaseMode='BenchmarkSession'
        }
        $script:LocalAIHgcActiveLeases[$leaseId]=$lease
        return [pscustomobject]@{Status='Admitted';Lease=$lease;Reason='Host benchmark lease and AC/DC processor policy applied and read-back verified.'}
    }catch{
        $reason=$_.Exception.Message;$state='Free'
        if($null -ne $active){
            if($active.ProcessorPolicy -and @('AC','DC' | Where-Object {$active.ProcessorPolicy.$_.Status -in @('AppliedVerified','ApplyWriteUnknown')}).Count -gt 0){
                $rollbackLease=[pscustomobject]@{LeaseId=$active.LeaseId;ActivePath=$journal.ActivePath;JournalRoot=$journalRoot}
                try{if(-not (Restore-LocalAIHgcProcessorPolicy -Lease $rollbackLease -Active $active)){$state='BlockedUnresolved'}}catch{$state='BlockedUnresolved';$reason+='; rollback failed: '+$_.Exception.Message}
            }
            if($reason.StartsWith('BlockedUnresolved:')){$state='BlockedUnresolved'}
            $active.State=$state;$active.Outcome=if($state -eq 'Free'){'RejectedBeforeDispatch'}else{'OutcomeUnknown'}
            $active.UnresolvedBlocker=if($state -eq 'Free'){''}else{'Benchmark admission or power restoration remains unresolved: '+$reason}
            try{Write-LocalAIHgcAtomicJson -Path $journal.ActivePath -Value $active}catch{$state='BlockedUnresolved'}
        }elseif($reason.StartsWith('BlockedUnresolved:')){$state='BlockedUnresolved'}
        if($owns -and $null -ne $mutex){try{$mutex.ReleaseMutex();$release=$true}catch{}}
        if($release){$mutex.Dispose()}
        return [pscustomobject]@{Status=$(if($state -eq 'BlockedUnresolved'){'BlockedUnresolved'}else{'Blocked'});Lease=$null;Reason=$reason}
    }
}

function Start-LocalAIHgcBenchmarkHttpDispatch {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$SessionLease,[Parameter(Mandatory=$true)]$Origin,[Parameter(Mandatory=$true)][string]$Route,[Parameter(Mandatory=$true)][string]$PayloadSha256)
    Assert-LocalAIHgcBenchmarkLeaseOwnerThread -Lease $SessionLease
    if ([bool]$SessionLease.Blocked) { throw 'HGC benchmark session has an unresolved generation outcome. No new dispatch is permitted.' }
    $originCheck=Test-LocalAIHgcOrigin -Origin $Origin -PayloadSha256 $PayloadSha256
    if(-not $originCheck.Valid -or $originCheck.OriginKind -notin @('BenchmarkCampaign','FormalQualification')){throw ('Invalid benchmark dispatch origin: '+(@($originCheck.Errors)-join ','))}
    if($Route -notin @('/v1/chat/completions','/chat/completions','/v1/messages','/api/v1/generate','/api/v1/generate/stream')){throw ('Benchmark route is not allowlisted: '+$Route)}
    if($PayloadSha256 -notmatch '^[0-9a-fA-F]{64}$'){throw 'Benchmark dispatch payload hash is invalid.'}
    $active=Get-Content -LiteralPath $SessionLease.ActivePath -Raw -Encoding UTF8|ConvertFrom-Json
    if($active.LeaseId -ne $SessionLease.LeaseId -or $active.State -ne 'BenchmarkHeld' -or $active.DispatchState -ne 'NotEntered'){throw 'No unused benchmark dispatch opportunity is recorded.'}
    if($active.FrozenPlanSha256 -ne $SessionLease.FrozenPlanSha256 -or $active.FrozenPolicySha256 -ne $SessionLease.FrozenPolicySha256){throw 'Benchmark plan or policy identity changed.'}
    if([string]$Origin.OriginKind -eq 'BenchmarkCampaign'){
        if([string]$Origin.CampaignId -ne [string]$active.CampaignId){throw 'Benchmark campaign identity changed.'}
    }elseif([string]$Origin.OriginKind -eq 'FormalQualification'){
        if([string]$Origin.QualificationRunId -ne [string]$active.Origin.QualificationRunId -or [string]$Origin.QualificationUnitId -ne [string]$active.Origin.QualificationUnitId){throw 'Formal-qualification run/unit identity changed.'}
    }else{throw 'Only BenchmarkCampaign or FormalQualification origins may use a benchmark-session lease.'}
    $dispatch=[Guid]::NewGuid().ToString('N');$attempt=[Guid]::NewGuid().ToString('N');$now=(Get-Date).ToUniversalTime().ToString('o')
    $active.RequestId=[string]$Origin.RequestId;$active.AdmissionAttemptId=$attempt;$active.LastOrigin=$Origin;$active.PayloadSha256=$PayloadSha256.ToLowerInvariant()
    $active.DispatchId=$dispatch;$active.DispatchState='DispatchPreparing';$active.HttpGenerationDispatchCount=[int]$active.HttpGenerationDispatchCount+1
    Write-LocalAIHgcAtomicJson -Path $SessionLease.ActivePath -Value $active
    $event=[pscustomobject]@{SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=$now;EventType='BenchmarkHttpGenerationDispatchCallEntered';LeaseId=$SessionLease.LeaseId;RequestId=$active.RequestId;AdmissionAttemptId=$attempt;DispatchId=$dispatch;PayloadSha256=$active.PayloadSha256;Route=$Route;Origin=$Origin;FrozenPlanSha256=$active.FrozenPlanSha256;FrozenPolicySha256=$active.FrozenPolicySha256}
    Add-LocalAIHgcJournalEvent -JournalRoot $SessionLease.JournalRoot -Event $event
    $active.DispatchState='CallEntered';$active.LastEventId=$event.EventId;Write-LocalAIHgcAtomicJson -Path $SessionLease.ActivePath -Value $active
    $SessionLease.DispatchId=$dispatch;$SessionLease.RequestId=$active.RequestId;$SessionLease.AdmissionAttemptId=$attempt
    return [pscustomobject]@{DispatchId=$dispatch;AdmissionAttemptId=$attempt;RequestId=$active.RequestId;CallEnteredAt=$now}
}
function Record-LocalAIHgcBenchmarkRequestBytesCommitted {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$SessionLease,[Parameter(Mandatory=$true)][ValidateRange(1,104857600)][int]$ByteCount)
    Assert-LocalAIHgcBenchmarkLeaseOwnerThread -Lease $SessionLease
    if([string]::IsNullOrWhiteSpace([string]$SessionLease.DispatchId)){throw 'Benchmark request bytes cannot be committed without the same DispatchId.'}
    $a=Get-Content -LiteralPath $SessionLease.ActivePath -Raw -Encoding UTF8|ConvertFrom-Json
    if($a.LeaseId -ne $SessionLease.LeaseId -or $a.DispatchId -ne $SessionLease.DispatchId -or $a.DispatchState -notin @('CallEntered','BytesCommitted')){throw 'Benchmark journal does not match the request-byte commit.'}
    $e=[pscustomobject]@{SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=(Get-Date).ToUniversalTime().ToString('o');EventType='BenchmarkHttpRequestBytesCommitted';LeaseId=$SessionLease.LeaseId;RequestId=$SessionLease.RequestId;AdmissionAttemptId=$SessionLease.AdmissionAttemptId;DispatchId=$SessionLease.DispatchId;ByteCount=$ByteCount;PayloadSha256=$a.PayloadSha256}
    $a.DispatchState='BytesCommitPreparing';$a.HttpRequestBytesCommittedCount=[int]$a.HttpRequestBytesCommittedCount+1;$a.HttpRequestBytesCommitted=[Int64]$a.HttpRequestBytesCommitted+$ByteCount
    Write-LocalAIHgcAtomicJson -Path $SessionLease.ActivePath -Value $a;Add-LocalAIHgcJournalEvent -JournalRoot $SessionLease.JournalRoot -Event $e
    $a.DispatchState='BytesCommitted';$a.LastEventId=$e.EventId;Write-LocalAIHgcAtomicJson -Path $SessionLease.ActivePath -Value $a
}
function Complete-LocalAIHgcBenchmarkHttpDispatch {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$SessionLease,[Parameter(Mandatory=$true)][ValidateSet('Completed','TerminalFailure','OutcomeUnknown','RejectedBeforeDispatch')][string]$Outcome,[string]$ResponseSha256='',[string]$TerminalEvidenceRef='',[string]$ErrorSummary='')
    Assert-LocalAIHgcBenchmarkLeaseOwnerThread -Lease $SessionLease
    $a=Get-Content -LiteralPath $SessionLease.ActivePath -Raw -Encoding UTF8|ConvertFrom-Json
    if($a.LeaseId -ne $SessionLease.LeaseId){throw 'Benchmark lease/journal identity mismatch.'}
    $dispatch=[string]$SessionLease.DispatchId
    if($Outcome -eq 'RejectedBeforeDispatch' -and $dispatch){throw 'RejectedBeforeDispatch cannot follow a DispatchId.'}
    if($Outcome -in @('Completed','TerminalFailure') -and (-not $dispatch -or $ResponseSha256 -notmatch '^[0-9a-fA-F]{64}$' -or -not $TerminalEvidenceRef)){throw 'Terminal dispatch requires exact same DispatchId, response hash and evidence reference.'}
    if($Outcome -eq 'OutcomeUnknown' -and -not $dispatch){throw 'OutcomeUnknown requires the same possibly-started DispatchId.'}
    $e=[pscustomobject]@{SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=(Get-Date).ToUniversalTime().ToString('o');EventType='BenchmarkGenerationCompleted';LeaseId=$SessionLease.LeaseId;RequestId=$SessionLease.RequestId;AdmissionAttemptId=$SessionLease.AdmissionAttemptId;DispatchId=$dispatch;Outcome=$Outcome;ResponseSha256=$ResponseSha256.ToLowerInvariant();TerminalEvidenceRef=$TerminalEvidenceRef;ErrorSummary=$ErrorSummary;FrozenPlanSha256=$a.FrozenPlanSha256;FrozenPolicySha256=$a.FrozenPolicySha256}
    Add-LocalAIHgcJournalEvent -JournalRoot $SessionLease.JournalRoot -Event $e
    $a.LastDispatchId=$dispatch;$a.LastDispatchOutcome=$Outcome;$a.LastDispatchTerminalEvidenceRef=$TerminalEvidenceRef;$a.LastDispatchResponseSha256=$ResponseSha256.ToLowerInvariant();$a.LastDispatchAt=$e.OccurredAt
    if($Outcome -eq 'OutcomeUnknown'){$a.State='BlockedUnresolved';$a.DispatchState='OutcomeUnknown';$a.Outcome='OutcomeUnknown';$a.UnresolvedBlocker='Benchmark HTTP dispatch may have started. Reconcile the same DispatchId. No new dispatch or retry is permitted.';$SessionLease.Blocked=$true}
    else{if($Outcome -in @('Completed','TerminalFailure')){$a.GenerationCount=[int]$a.GenerationCount+1};$a.DispatchId='';$a.DispatchState='NotEntered';$a.State='BenchmarkHeld'}
    $a.LastEventId=$e.EventId;Write-LocalAIHgcAtomicJson -Path $SessionLease.ActivePath -Value $a;$SessionLease.DispatchId=''
    return [pscustomobject]@{Status=[string]$a.State;Outcome=$Outcome;DispatchId=$dispatch;AdmissionAttemptId=$SessionLease.AdmissionAttemptId}
}
function Complete-LocalAIBenchmarkSession {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Lease,[string]$Outcome='Completed',[string]$ErrorSummary='')
    Assert-LocalAIHgcBenchmarkLeaseOwnerThread -Lease $Lease
    $released=$false
    try{
        $active=Get-Content -LiteralPath $Lease.ActivePath -Raw -Encoding UTF8|ConvertFrom-Json
        if($active.LeaseId -ne $Lease.LeaseId){throw 'Benchmark lease/journal identity mismatch during finalization.'}
        if($active.DispatchId -and $active.DispatchState -ne 'OutcomeUnknown'){throw 'A benchmark dispatch is not terminal; session cannot be finalized.'}
        $wasBlocked=($active.State -eq 'BlockedUnresolved' -or $Lease.Blocked -or $Outcome -eq 'OutcomeUnknown')
        if($wasBlocked){
            $restored=$false
            $active.ProcessorPolicy.Status='HeldForReconciliation'
            $active.ProcessorPolicy.RestoreSuppressedReason='Generation outcome or process custody is unresolved; policy restoration is prohibited until same-identity reconciliation.'
            Write-LocalAIHgcAtomicJson -Path $Lease.ActivePath -Value $active
        }else{
            $restored=Restore-LocalAIHgcProcessorPolicy -Lease $Lease -Active $active
        }
        Add-LocalAIHgcJournalEvent -JournalRoot $Lease.JournalRoot -Event ([pscustomobject]@{SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=(Get-Date).ToUniversalTime().ToString('o');EventType='BenchmarkSessionFinalized';LeaseId=$Lease.LeaseId;Outcome=$Outcome;ProcessorPolicyRestored=$restored;PolicyRestoreSuppressed=[bool]$wasBlocked;GenerationCount=$active.GenerationCount;LastDispatchId=$active.LastDispatchId;LastDispatchOutcome=$active.LastDispatchOutcome;ErrorSummary=$ErrorSummary})
        if($restored -and -not $wasBlocked){$active.State='RestoredVerified';$active.Outcome=$Outcome;$active.UnresolvedBlocker=''}
        else{$active.State='BlockedUnresolved';$active.Outcome=if($wasBlocked){'OutcomeUnknown'}else{'RestoreFailed'};if(-not $active.UnresolvedBlocker){$active.UnresolvedBlocker='Processor-policy restoration or generation outcome remains unresolved.'}}
        $active.LeaseReleasedAt=(Get-Date).ToUniversalTime().ToString('o');Write-LocalAIHgcAtomicJson -Path $Lease.ActivePath -Value $active
        $Lease.Released=$true;$script:LocalAIHgcActiveLeases.Remove([string]$Lease.LeaseId)
        $Lease.Mutex.ReleaseMutex();$released=$true
        return [pscustomobject]@{Status=$active.State;Outcome=$active.Outcome;ProcessorPolicyStatus=$active.ProcessorPolicy.Status;GenerationCount=$active.GenerationCount;Reason=$active.UnresolvedBlocker}
    }finally{if($released){$Lease.Mutex.Dispose();$Lease.Mutex=$null}}
}
){return [pscustomobject]@{Status='Blocked';Lease=$null;Reason='Frozen plan and policy require exact SHA-256 identities.'}}
    if($null -eq $script:LocalAIHgcBrokerClient){return [pscustomobject]@{Status='Blocked';Lease=$null;Reason='P6-B ProcessBroker custody is not initialized. No processor-policy read/write, process start, HTTP generation or workload dispatch is permitted.'}}
    $mutex=$null;$owns=$false;$release=$false;$active=$null;$journalRoot=''
    try{
        $context=Get-LocalAIHgcEnrollmentTrust -WorkspaceRoot $WorkspaceRoot
        $script:LocalAIHgcCurrentHostId=[string]$context.Identity.HostId;$script:LocalAIHgcCurrentOwnerSid=[string]$context.OwnerSid
        $script:LocalAIHgcProvisioningPrincipalSid=[string]$context.ProvisioningPrincipalSid
        $journalRoot=Get-LocalAIHgcJournalRoot -ProvisioningPrincipalSid $context.ProvisioningPrincipalSid
        $mutex=Open-LocalAIHgcVerifiedMutex -EnrollmentContext $context
        $abandoned=$false
        try{$owns=$mutex.WaitOne(0)}catch [System.Threading.AbandonedMutexException]{$owns=$true;$abandoned=$true}
        if(-not $owns){$mutex.Dispose();return [pscustomobject]@{Status='Busy';Lease=$null;Reason='Host generation lane is occupied; no benchmark policy or generation was started.'}}
        $journal=Read-LocalAIHgcJournal -JournalRoot $journalRoot
        if([string]$journal.Active.State -notin @('Free','RestoredVerified')){
            if($abandoned){
                $recovery=Recover-LocalAIHgcAbandonedBenchmarkSession -JournalRoot $journalRoot -Active $journal.Active -CurrentOwnerSid ([string]$context.OwnerSid)
                if(-not $recovery.Recovered){throw ('BlockedUnresolved: abandoned HGC session recovery refused: '+$recovery.Reason)}
                $journal=Read-LocalAIHgcJournal -JournalRoot $journalRoot
            }else{
                throw ('BlockedUnresolved: prior host state is '+[string]$journal.Active.State+'. No benchmark policy or generation is permitted.')
            }
        }
        $identity=$context.Identity;$scheme=Get-LocalAIHgcPowerActiveScheme
        $ac=Get-LocalAIHgcPowerIndex -Scheme $scheme -Side AC;$dc=Get-LocalAIHgcPowerIndex -Scheme $scheme -Side DC
        if($ac -gt 100 -or $dc -gt 100){throw 'Processor maximum-performance indexes are outside 0–100.'}
        $plan=New-LocalAIHgcProcessorPolicyPlan -MaximumPerformancePercent $MaximumPerformancePercent -OriginalAC $ac -OriginalDC $dc
        $leaseId=[Guid]::NewGuid().ToString('N');$now=(Get-Date).ToUniversalTime().ToString('o')
        $active=[pscustomobject]@{
            SchemaVersion=1;State='BenchmarkPreparing';HostId=$identity.HostId;OwnerSid=$identity.OwnerSid;TransactionId=[Guid]::NewGuid().ToString('N')
            LeaseId=$leaseId;LeaseMode='BenchmarkSession';OwnerPid=$identity.ProcessId;ProcessCreationFileTimeUtc=$identity.ProcessCreationFileTimeUtc
            SessionId=$identity.SessionId;ManagedThreadId=$identity.ManagedThreadId;LeaseAcquiredAt=$now;WorkspaceRoot=[System.IO.Path]::GetFullPath($WorkspaceRoot)
            Origin=$Origin;CampaignId=[string]$Origin.CampaignId;RequestId=[string]$Origin.RequestId;AdmissionAttemptId=[Guid]::NewGuid().ToString('N')
            DispatchId='';DispatchState='NotEntered';PayloadSha256=$FrozenPlanHash.ToLowerInvariant();FrozenPlanSha256=$FrozenPlanHash.ToLowerInvariant()
            FrozenPolicySha256=$FrozenPolicyHash.ToLowerInvariant();HttpGenerationDispatchCount=0;HttpRequestBytesCommittedCount=0;HttpRequestBytesCommitted=0
            ProcessStartCount=0;ProcessCreatedCount=0;ResumeAuthorizationCommitCount=0;BrokerResumeThreadApiEntryCount=0;BrokerResumeThreadApiReturnCount=0;ProcessResumedCount=0
            GenerationCount=0;Outcome='InProgress';UpdatedAt=$now;RecoveryState=$(if($abandoned){'AbandonedOwnerInspectionRequired'}else{'Clean'});UnresolvedBlocker=''
            ProcessorPolicy=[pscustomobject]@{
                SchemaVersion=1;Status='Prepared';OriginalSchemeGuid=$scheme.ToString();OriginalAC=[UInt32]$ac;OriginalDC=[UInt32]$dc
                AppliedAC=[UInt32]$plan.AppliedAC;AppliedDC=[UInt32]$plan.AppliedDC;RequestedMaximumPerformancePercent=$MaximumPerformancePercent
                AC=[pscustomobject]@{OriginalValue=[UInt32]$ac;AppliedValue=[UInt32]$plan.AppliedAC;Status='NotApplied';RestoreObservedValue=$null;RestoredReadbackValue=$null;ConflictReason=''}
                DC=[pscustomobject]@{OriginalValue=[UInt32]$dc;AppliedValue=[UInt32]$plan.AppliedDC;Status='NotApplied';RestoreObservedValue=$null;RestoredReadbackValue=$null;ConflictReason=''}
            }
        }
        Write-LocalAIHgcAtomicJson -Path $journal.ActivePath -Value $active
        Add-LocalAIHgcJournalEvent -JournalRoot $journalRoot -Event ([pscustomobject]@{SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=$now;EventType='BenchmarkSessionPrepared';LeaseId=$leaseId;RequestId=$active.RequestId;FrozenPlanSha256=$active.FrozenPlanSha256;FrozenPolicySha256=$active.FrozenPolicySha256;ProcessorPolicy=$active.ProcessorPolicy})
        $active.State='BenchmarkPolicyApplying';$active.ProcessorPolicy.Status='Applying';Write-LocalAIHgcAtomicJson -Path $journal.ActivePath -Value $active
        foreach($side in @('AC','DC')){
            $e=$active.ProcessorPolicy.$side
            if([UInt32]$e.AppliedValue -eq [UInt32]$e.OriginalValue){$e.Status='NotNeeded';continue}
            if((Get-LocalAIHgcPowerActiveScheme) -ne $scheme){throw 'Active power scheme changed before policy write; no switch or overwrite is allowed.'}
            if((Get-LocalAIHgcPowerIndex -Scheme $scheme -Side $side) -ne [UInt32]$e.OriginalValue){throw ('{0} power value changed after baseline capture; no overwrite.' -f $side)}
            $e.Status='ApplyWriteUnknown';Write-LocalAIHgcAtomicJson -Path $journal.ActivePath -Value $active
            Add-LocalAIHgcJournalEvent -JournalRoot $journalRoot -Event ([pscustomobject]@{SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=(Get-Date).ToUniversalTime().ToString('o');EventType='ProcessorPolicyApplyIntent';LeaseId=$leaseId;Side=$side;OriginalValue=$e.OriginalValue;AppliedValue=$e.AppliedValue})
            Set-LocalAIHgcPowerIndex -Scheme $scheme -Side $side -Value ([UInt32]$e.AppliedValue)
            if((Get-LocalAIHgcPowerIndex -Scheme $scheme -Side $side) -ne [UInt32]$e.AppliedValue){throw ('{0} policy apply readback mismatch.' -f $side)}
            $e.Status='AppliedVerified';Write-LocalAIHgcAtomicJson -Path $journal.ActivePath -Value $active
        }
        if((Get-LocalAIHgcPowerActiveScheme) -ne $scheme){throw 'Active Windows power scheme changed during policy application.'}
        $changed=@('AC','DC' | Where-Object {$active.ProcessorPolicy.$_.Status -eq 'AppliedVerified'}).Count -gt 0
        if($changed){Invoke-LocalAIHgcPowerActivate -Scheme $scheme}
        if((Get-LocalAIHgcPowerActiveScheme) -ne $scheme){throw 'Active scheme changed during policy activation.'}
        foreach($side in @('AC','DC')){if((Get-LocalAIHgcPowerIndex -Scheme $scheme -Side $side) -ne [UInt32]$active.ProcessorPolicy.$side.AppliedValue){throw ('{0} policy final readback mismatch.' -f $side)}}
        $active.State='BenchmarkHeld';$active.ProcessorPolicy.Status='AppliedVerified';$active.PolicyAppliedVerifiedAt=(Get-Date).ToUniversalTime().ToString('o')
        Write-LocalAIHgcAtomicJson -Path $journal.ActivePath -Value $active
        $lease=[pscustomobject]@{
            LeaseId=$leaseId;RequestId=$active.RequestId;AdmissionAttemptId=$active.AdmissionAttemptId;PayloadSha256=$active.PayloadSha256
            FrozenPlanSha256=$active.FrozenPlanSha256;FrozenPolicySha256=$active.FrozenPolicySha256;Origin=$Origin
            WorkspaceRoot=$active.WorkspaceRoot;JournalRoot=$journalRoot;ActivePath=$journal.ActivePath;Mutex=$mutex
            OwnerThreadId=$identity.ManagedThreadId;OwnerPid=$identity.ProcessId;OwnerSid=$identity.OwnerSid;DispatchId='';Released=$false;Blocked=$false;LeaseMode='BenchmarkSession'
        }
        $script:LocalAIHgcActiveLeases[$leaseId]=$lease
        return [pscustomobject]@{Status='Admitted';Lease=$lease;Reason='Host benchmark lease and AC/DC processor policy applied and read-back verified.'}
    }catch{
        $reason=$_.Exception.Message;$state='Free'
        if($null -ne $active){
            if($active.ProcessorPolicy -and @('AC','DC' | Where-Object {$active.ProcessorPolicy.$_.Status -in @('AppliedVerified','ApplyWriteUnknown')}).Count -gt 0){
                $rollbackLease=[pscustomobject]@{LeaseId=$active.LeaseId;ActivePath=$journal.ActivePath;JournalRoot=$journalRoot}
                try{if(-not (Restore-LocalAIHgcProcessorPolicy -Lease $rollbackLease -Active $active)){$state='BlockedUnresolved'}}catch{$state='BlockedUnresolved';$reason+='; rollback failed: '+$_.Exception.Message}
            }
            if($reason.StartsWith('BlockedUnresolved:')){$state='BlockedUnresolved'}
            $active.State=$state;$active.Outcome=if($state -eq 'Free'){'RejectedBeforeDispatch'}else{'OutcomeUnknown'}
            $active.UnresolvedBlocker=if($state -eq 'Free'){''}else{'Benchmark admission or power restoration remains unresolved: '+$reason}
            try{Write-LocalAIHgcAtomicJson -Path $journal.ActivePath -Value $active}catch{$state='BlockedUnresolved'}
        }elseif($reason.StartsWith('BlockedUnresolved:')){$state='BlockedUnresolved'}
        if($owns -and $null -ne $mutex){try{$mutex.ReleaseMutex();$release=$true}catch{}}
        if($release){$mutex.Dispose()}
        return [pscustomobject]@{Status=$(if($state -eq 'BlockedUnresolved'){'BlockedUnresolved'}else{'Blocked'});Lease=$null;Reason=$reason}
    }
}

function Start-LocalAIHgcBenchmarkHttpDispatch {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$SessionLease,[Parameter(Mandatory=$true)]$Origin,[Parameter(Mandatory=$true)][string]$Route,[Parameter(Mandatory=$true)][string]$PayloadSha256)
    Assert-LocalAIHgcBenchmarkLeaseOwnerThread -Lease $SessionLease
    if ([bool]$SessionLease.Blocked) { throw 'HGC benchmark session has an unresolved generation outcome. No new dispatch is permitted.' }
    $originCheck=Test-LocalAIHgcOrigin -Origin $Origin -PayloadSha256 $PayloadSha256
    if(-not $originCheck.Valid -or $originCheck.OriginKind -notin @('BenchmarkCampaign','FormalQualification')){throw ('Invalid benchmark dispatch origin: '+(@($originCheck.Errors)-join ','))}
    if($Route -notin @('/v1/chat/completions','/chat/completions','/v1/messages','/api/v1/generate','/api/v1/generate/stream')){throw ('Benchmark route is not allowlisted: '+$Route)}
    if($PayloadSha256 -notmatch '^[0-9a-fA-F]{64}$'){throw 'Benchmark dispatch payload hash is invalid.'}
    $active=Get-Content -LiteralPath $SessionLease.ActivePath -Raw -Encoding UTF8|ConvertFrom-Json
    if($active.LeaseId -ne $SessionLease.LeaseId -or $active.State -ne 'BenchmarkHeld' -or $active.DispatchState -ne 'NotEntered'){throw 'No unused benchmark dispatch opportunity is recorded.'}
    if($active.FrozenPlanSha256 -ne $SessionLease.FrozenPlanSha256 -or $active.FrozenPolicySha256 -ne $SessionLease.FrozenPolicySha256){throw 'Benchmark plan or policy identity changed.'}
    if([string]$Origin.OriginKind -eq 'BenchmarkCampaign'){
        if([string]$Origin.CampaignId -ne [string]$active.CampaignId){throw 'Benchmark campaign identity changed.'}
    }elseif([string]$Origin.OriginKind -eq 'FormalQualification'){
        if([string]$Origin.QualificationRunId -ne [string]$active.Origin.QualificationRunId -or [string]$Origin.QualificationUnitId -ne [string]$active.Origin.QualificationUnitId){throw 'Formal-qualification run/unit identity changed.'}
    }else{throw 'Only BenchmarkCampaign or FormalQualification origins may use a benchmark-session lease.'}
    $dispatch=[Guid]::NewGuid().ToString('N');$attempt=[Guid]::NewGuid().ToString('N');$now=(Get-Date).ToUniversalTime().ToString('o')
    $active.RequestId=[string]$Origin.RequestId;$active.AdmissionAttemptId=$attempt;$active.LastOrigin=$Origin;$active.PayloadSha256=$PayloadSha256.ToLowerInvariant()
    $active.DispatchId=$dispatch;$active.DispatchState='DispatchPreparing';$active.HttpGenerationDispatchCount=[int]$active.HttpGenerationDispatchCount+1
    Write-LocalAIHgcAtomicJson -Path $SessionLease.ActivePath -Value $active
    $event=[pscustomobject]@{SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=$now;EventType='BenchmarkHttpGenerationDispatchCallEntered';LeaseId=$SessionLease.LeaseId;RequestId=$active.RequestId;AdmissionAttemptId=$attempt;DispatchId=$dispatch;PayloadSha256=$active.PayloadSha256;Route=$Route;Origin=$Origin;FrozenPlanSha256=$active.FrozenPlanSha256;FrozenPolicySha256=$active.FrozenPolicySha256}
    Add-LocalAIHgcJournalEvent -JournalRoot $SessionLease.JournalRoot -Event $event
    $active.DispatchState='CallEntered';$active.LastEventId=$event.EventId;Write-LocalAIHgcAtomicJson -Path $SessionLease.ActivePath -Value $active
    $SessionLease.DispatchId=$dispatch;$SessionLease.RequestId=$active.RequestId;$SessionLease.AdmissionAttemptId=$attempt
    return [pscustomobject]@{DispatchId=$dispatch;AdmissionAttemptId=$attempt;RequestId=$active.RequestId;CallEnteredAt=$now}
}
function Record-LocalAIHgcBenchmarkRequestBytesCommitted {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$SessionLease,[Parameter(Mandatory=$true)][ValidateRange(1,104857600)][int]$ByteCount)
    Assert-LocalAIHgcBenchmarkLeaseOwnerThread -Lease $SessionLease
    if([string]::IsNullOrWhiteSpace([string]$SessionLease.DispatchId)){throw 'Benchmark request bytes cannot be committed without the same DispatchId.'}
    $a=Get-Content -LiteralPath $SessionLease.ActivePath -Raw -Encoding UTF8|ConvertFrom-Json
    if($a.LeaseId -ne $SessionLease.LeaseId -or $a.DispatchId -ne $SessionLease.DispatchId -or $a.DispatchState -notin @('CallEntered','BytesCommitted')){throw 'Benchmark journal does not match the request-byte commit.'}
    $e=[pscustomobject]@{SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=(Get-Date).ToUniversalTime().ToString('o');EventType='BenchmarkHttpRequestBytesCommitted';LeaseId=$SessionLease.LeaseId;RequestId=$SessionLease.RequestId;AdmissionAttemptId=$SessionLease.AdmissionAttemptId;DispatchId=$SessionLease.DispatchId;ByteCount=$ByteCount;PayloadSha256=$a.PayloadSha256}
    $a.DispatchState='BytesCommitPreparing';$a.HttpRequestBytesCommittedCount=[int]$a.HttpRequestBytesCommittedCount+1;$a.HttpRequestBytesCommitted=[Int64]$a.HttpRequestBytesCommitted+$ByteCount
    Write-LocalAIHgcAtomicJson -Path $SessionLease.ActivePath -Value $a;Add-LocalAIHgcJournalEvent -JournalRoot $SessionLease.JournalRoot -Event $e
    $a.DispatchState='BytesCommitted';$a.LastEventId=$e.EventId;Write-LocalAIHgcAtomicJson -Path $SessionLease.ActivePath -Value $a
}
function Complete-LocalAIHgcBenchmarkHttpDispatch {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$SessionLease,[Parameter(Mandatory=$true)][ValidateSet('Completed','TerminalFailure','OutcomeUnknown','RejectedBeforeDispatch')][string]$Outcome,[string]$ResponseSha256='',[string]$TerminalEvidenceRef='',[string]$ErrorSummary='')
    Assert-LocalAIHgcBenchmarkLeaseOwnerThread -Lease $SessionLease
    $a=Get-Content -LiteralPath $SessionLease.ActivePath -Raw -Encoding UTF8|ConvertFrom-Json
    if($a.LeaseId -ne $SessionLease.LeaseId){throw 'Benchmark lease/journal identity mismatch.'}
    $dispatch=[string]$SessionLease.DispatchId
    if($Outcome -eq 'RejectedBeforeDispatch' -and $dispatch){throw 'RejectedBeforeDispatch cannot follow a DispatchId.'}
    if($Outcome -in @('Completed','TerminalFailure') -and (-not $dispatch -or $ResponseSha256 -notmatch '^[0-9a-fA-F]{64}$' -or -not $TerminalEvidenceRef)){throw 'Terminal dispatch requires exact same DispatchId, response hash and evidence reference.'}
    if($Outcome -eq 'OutcomeUnknown' -and -not $dispatch){throw 'OutcomeUnknown requires the same possibly-started DispatchId.'}
    $e=[pscustomobject]@{SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=(Get-Date).ToUniversalTime().ToString('o');EventType='BenchmarkGenerationCompleted';LeaseId=$SessionLease.LeaseId;RequestId=$SessionLease.RequestId;AdmissionAttemptId=$SessionLease.AdmissionAttemptId;DispatchId=$dispatch;Outcome=$Outcome;ResponseSha256=$ResponseSha256.ToLowerInvariant();TerminalEvidenceRef=$TerminalEvidenceRef;ErrorSummary=$ErrorSummary;FrozenPlanSha256=$a.FrozenPlanSha256;FrozenPolicySha256=$a.FrozenPolicySha256}
    Add-LocalAIHgcJournalEvent -JournalRoot $SessionLease.JournalRoot -Event $e
    $a.LastDispatchId=$dispatch;$a.LastDispatchOutcome=$Outcome;$a.LastDispatchTerminalEvidenceRef=$TerminalEvidenceRef;$a.LastDispatchResponseSha256=$ResponseSha256.ToLowerInvariant();$a.LastDispatchAt=$e.OccurredAt
    if($Outcome -eq 'OutcomeUnknown'){$a.State='BlockedUnresolved';$a.DispatchState='OutcomeUnknown';$a.Outcome='OutcomeUnknown';$a.UnresolvedBlocker='Benchmark HTTP dispatch may have started. Reconcile the same DispatchId. No new dispatch or retry is permitted.';$SessionLease.Blocked=$true}
    else{if($Outcome -in @('Completed','TerminalFailure')){$a.GenerationCount=[int]$a.GenerationCount+1};$a.DispatchId='';$a.DispatchState='NotEntered';$a.State='BenchmarkHeld'}
    $a.LastEventId=$e.EventId;Write-LocalAIHgcAtomicJson -Path $SessionLease.ActivePath -Value $a;$SessionLease.DispatchId=''
    return [pscustomobject]@{Status=[string]$a.State;Outcome=$Outcome;DispatchId=$dispatch;AdmissionAttemptId=$SessionLease.AdmissionAttemptId}
}
function Complete-LocalAIBenchmarkSession {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Lease,[string]$Outcome='Completed',[string]$ErrorSummary='')
    Assert-LocalAIHgcBenchmarkLeaseOwnerThread -Lease $Lease
    $released=$false
    try{
        $active=Get-Content -LiteralPath $Lease.ActivePath -Raw -Encoding UTF8|ConvertFrom-Json
        if($active.LeaseId -ne $Lease.LeaseId){throw 'Benchmark lease/journal identity mismatch during finalization.'}
        if($active.DispatchId -and $active.DispatchState -ne 'OutcomeUnknown'){throw 'A benchmark dispatch is not terminal; session cannot be finalized.'}
        $wasBlocked=($active.State -eq 'BlockedUnresolved' -or $Lease.Blocked -or $Outcome -eq 'OutcomeUnknown')
        if($wasBlocked){
            $restored=$false
            $active.ProcessorPolicy.Status='HeldForReconciliation'
            $active.ProcessorPolicy.RestoreSuppressedReason='Generation outcome or process custody is unresolved; policy restoration is prohibited until same-identity reconciliation.'
            Write-LocalAIHgcAtomicJson -Path $Lease.ActivePath -Value $active
        }else{
            $restored=Restore-LocalAIHgcProcessorPolicy -Lease $Lease -Active $active
        }
        Add-LocalAIHgcJournalEvent -JournalRoot $Lease.JournalRoot -Event ([pscustomobject]@{SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=(Get-Date).ToUniversalTime().ToString('o');EventType='BenchmarkSessionFinalized';LeaseId=$Lease.LeaseId;Outcome=$Outcome;ProcessorPolicyRestored=$restored;PolicyRestoreSuppressed=[bool]$wasBlocked;GenerationCount=$active.GenerationCount;LastDispatchId=$active.LastDispatchId;LastDispatchOutcome=$active.LastDispatchOutcome;ErrorSummary=$ErrorSummary})
        if($restored -and -not $wasBlocked){$active.State='RestoredVerified';$active.Outcome=$Outcome;$active.UnresolvedBlocker=''}
        else{$active.State='BlockedUnresolved';$active.Outcome=if($wasBlocked){'OutcomeUnknown'}else{'RestoreFailed'};if(-not $active.UnresolvedBlocker){$active.UnresolvedBlocker='Processor-policy restoration or generation outcome remains unresolved.'}}
        $active.LeaseReleasedAt=(Get-Date).ToUniversalTime().ToString('o');Write-LocalAIHgcAtomicJson -Path $Lease.ActivePath -Value $active
        $Lease.Released=$true;$script:LocalAIHgcActiveLeases.Remove([string]$Lease.LeaseId)
        $Lease.Mutex.ReleaseMutex();$released=$true
        return [pscustomobject]@{Status=$active.State;Outcome=$active.Outcome;ProcessorPolicyStatus=$active.ProcessorPolicy.Status;GenerationCount=$active.GenerationCount;Reason=$active.UnresolvedBlocker}
    }finally{if($released){$Lease.Mutex.Dispose();$Lease.Mutex=$null}}
}
