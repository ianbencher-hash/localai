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
$script:LocalAIHgcSettingGuid = 'bc5038f7-23e0-4960-96da-33abaf5935ec'
$script:LocalAIHgcSubgroupGuid = '54533251-82be-4824-96c1-47b60b740d00'
$script:LocalAIHgcSchemaVersion = 1
$script:LocalAIHgcSourceRoot = Split-Path -Parent $PSCommandPath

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
            Outcome='InProgress';TerminalEvidenceRef='';ResponseSha256='';ErrorSummary='';LeaseReleasedAt=''
            UnresolvedBlocker='';LastEventId='';UpdatedAt=$now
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


function Begin-LocalAIBenchmarkSession {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$WorkspaceRoot,
        [Parameter(Mandatory=$true)]$Origin,
        [Parameter(Mandatory=$true)][ValidateRange(20,99)][int]$MaximumPerformancePercent,
        [Parameter(Mandatory=$true)][ValidatePattern('^[0-9a-fA-F]{64}$')][string]$FrozenPolicyHash,
        [Parameter(Mandatory=$true)][ValidatePattern('^[0-9a-fA-F]{64}$')][string]$FrozenPlanHash
    )
    $providerPath=Join-Path $script:LocalAIHgcSourceRoot 'HostProcessorPolicyTransaction.ps1'
    if (-not (Test-Path -LiteralPath $providerPath -PathType Leaf)) {
        return [pscustomobject]@{Status='CoordinatorUnavailable';Lease=$null;Reason='The P6-A host processor-policy transaction provider is missing.'}
    }
    if (-not (Get-Command -Name Start-LocalAIHostProcessorPolicyTransaction -ErrorAction SilentlyContinue)) {
        . $providerPath
    }
    $originCheck=Test-LocalAIHgcOrigin -Origin $Origin -PayloadSha256 $FrozenPlanHash
    if (-not $originCheck.Valid -or $originCheck.OriginKind -notin @('BenchmarkCampaign','FormalQualification')) {
        return [pscustomobject]@{Status='Blocked';Lease=$null;Reason=('Invalid benchmark-session origin: '+(@($originCheck.Errors)-join ','))}
    }
    $mutex=$null;$ownsMutex=$false;$retainMutex=$false
    try {
        $context=Get-LocalAIHgcEnrollmentTrust -WorkspaceRoot $WorkspaceRoot
        $identity=$context.Identity
        if ([int]$identity.ProcessId -ne $PID -or [int]$identity.ManagedThreadId -ne [System.Threading.Thread]::CurrentThread.ManagedThreadId) {
            throw 'The verified HGC owner identity does not match the current synchronous PowerShell process/thread.'
        }
        $script:LocalAIHgcCurrentHostId=[string]$identity.HostId
        $script:LocalAIHgcCurrentOwnerSid=[string]$context.OwnerSid
        $script:LocalAIHgcProvisioningPrincipalSid=[string]$context.ProvisioningPrincipalSid
        if ([string]$identity.OwnerSid -ne [string]$context.OwnerSid) { throw 'The current identity differs from the enrolled OwnerSid.' }
        $journalRoot=Get-LocalAIHgcJournalRoot -ProvisioningPrincipalSid $context.ProvisioningPrincipalSid
        $mutex=Open-LocalAIHgcVerifiedMutex -EnrollmentContext $context
        $abandoned=$false
        try { $ownsMutex=$mutex.WaitOne(0) }
        catch [System.Threading.AbandonedMutexException] { $ownsMutex=$true;$abandoned=$true }
        if (-not $ownsMutex) {
            $mutex.Dispose()
            return [pscustomobject]@{Status='Busy';Lease=$null;Reason='The host-wide HGC generation lane is occupied. No baseline or processor setting was read.'}
        }
        $journal=Read-LocalAIHgcJournal -JournalRoot $journalRoot
        $active=$journal.Active
        if ([string]$active.State -notin @('Free','RestoredVerified')) {
            $recovery=Recover-LocalAIHgcAbandonedBenchmarkTransaction -Active $active -ActivePath $journal.ActivePath -JournalRoot $journalRoot -CurrentOwnerSid ([string]$context.OwnerSid) -AbandonedMutexObserved:$abandoned
            if (-not [bool]$recovery.Durable) {
                $retainMutex=$true
                if (-not (Get-Variable -Name LocalAIHgcRetainedMutexes -Scope Script -ErrorAction SilentlyContinue)) { $script:LocalAIHgcRetainedMutexes=New-Object System.Collections.ArrayList }
                [void]$script:LocalAIHgcRetainedMutexes.Add($mutex)
                return [pscustomobject]@{Status='BlockedUnresolved';Lease=$null;Reason=[string]$recovery.Reason}
            }
            if (-not [bool]$recovery.Recovered) {
                $blocker=Read-LocalAIHgcJournal -JournalRoot $journalRoot
                if ([string]$blocker.Active.State -ne 'BlockedUnresolved') {
                    $blocker.Active.State='BlockedUnresolved'
                    $blocker.Active.UnresolvedBlocker=[string]$recovery.Reason
                    $blocker.Active.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
                    Write-LocalAIHgcAtomicJson -Path $blocker.ActivePath -Value $blocker.Active
                }
                return [pscustomobject]@{Status='BlockedUnresolved';Lease=$null;Reason=[string]$recovery.Reason}
            }
            $journal=Read-LocalAIHgcJournal -JournalRoot $journalRoot
            if ([string]$journal.Active.State -ne 'RestoredVerified') {
                $retainMutex=$true
                return [pscustomobject]@{Status='BlockedUnresolved';Lease=$null;Reason='Same-owner recovery did not end in RestoredVerified.'}
            }
        }
        $begin=Start-LocalAIHostProcessorPolicyTransaction -Context $context -WorkspaceRoot $WorkspaceRoot -Origin $Origin -JournalRoot $journalRoot -ActivePath $journal.ActivePath -FrozenPolicyHash $FrozenPolicyHash -FrozenPlanHash $FrozenPlanHash -MaximumPerformancePercent $MaximumPerformancePercent -Mutex $mutex -AbandonedMutexObserved:$abandoned
        if ([string]$begin.Status -eq 'Admitted' -and $null -ne $begin.Lease) {
            $script:LocalAIHgcActiveLeases[[string]$begin.Lease.LeaseId]=$begin.Lease
            # The synchronous owner thread retains the Global mutex for the full
            # P6-A session. Only Complete-LocalAIBenchmarkSession may release it.
            $retainMutex=$true
            return $begin
        }
        if (-not [bool]$begin.Durable -and [bool]$begin.RetainMutex) {
            $retainMutex=$true
            if (-not (Get-Variable -Name LocalAIHgcRetainedMutexes -Scope Script -ErrorAction SilentlyContinue)) { $script:LocalAIHgcRetainedMutexes=New-Object System.Collections.ArrayList }
            [void]$script:LocalAIHgcRetainedMutexes.Add($mutex)
            return $begin
        }
        return $begin
    } catch {
        $message=$_.Exception.Message
        $status='CoordinatorUnavailable'
        if ($message.StartsWith('BlockedUnresolved:')) { $status='BlockedUnresolved' }
        return [pscustomobject]@{Status=$status;Lease=$null;Reason=$message}
    } finally {
        if ($ownsMutex -and $null -ne $mutex -and -not $retainMutex) {
            try { $mutex.ReleaseMutex() } catch { }
            try { $mutex.Dispose() } catch { }
        } elseif (-not $ownsMutex -and $null -ne $mutex) {
            try { $mutex.Dispose() } catch { }
        }
    }
}

function Complete-LocalAIBenchmarkSession {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)]$Lease,
        [ValidateSet('NoInferenceCompleted','FailedBeforeDispatch','OutcomeUnknown')][string]$Outcome='NoInferenceCompleted',
        [string]$ErrorSummary=''
    )
    Assert-LocalAIHgcBenchmarkSessionLeaseOwner -Lease $Lease
    $result=Complete-LocalAIHostProcessorPolicyTransaction -Lease $Lease -Outcome $Outcome -ErrorSummary $ErrorSummary
    if (-not [bool]$result.Durable) {
        $Lease.Blocked=$true
        if (-not (Get-Variable -Name LocalAIHgcRetainedMutexes -Scope Script -ErrorAction SilentlyContinue)) { $script:LocalAIHgcRetainedMutexes=New-Object System.Collections.ArrayList }
        [void]$script:LocalAIHgcRetainedMutexes.Add($Lease.Mutex)
        return $result
    }
    $Lease.Released=$true
    if ([string]$result.Status -eq 'BlockedUnresolved') { $Lease.Blocked=$true }
    $script:LocalAIHgcActiveLeases.Remove([string]$Lease.LeaseId)
    $Lease.Mutex.ReleaseMutex()
    $Lease.Mutex.Dispose()
    $Lease.Mutex=$null
    return $result
}

function Assert-LocalAIHgcBenchmarkLeaseOwnerThread {
    param([Parameter(Mandatory=$true)]$Lease)
    Assert-LocalAIHgcBenchmarkSessionOwnerThread -Lease $Lease
}




function Invoke-LocalAIHgcBrokerTestLossBarrierInternal {
    param([Parameter(Mandatory=$true)][ValidateRange(1,16)][int]$Stage)
    $configured=[int]0
    if([int]::TryParse([string]$env:LOCALAI_P6B_TEST_HGC_LOSS_STAGE,[ref]$configured) -and $configured -eq $Stage){
        if($env:GITHUB_ACTIONS -ne 'true' -or $env:LOCALAI_P6B_TEST_HARNESS -ne '1'){
            throw 'P6B HGC loss barriers are available only in the disposable Windows CI test build.'
        }
        [Console]::Error.WriteLine(('P6B_T36_HGC_LOSS_BARRIER stage={0}' -f $Stage))
        [Console]::Error.Flush()
        [System.Environment]::Exit(160+$Stage)
    }
}

# Phase B internal fixture handoff. This entry is not called by product routes.
# It accepts two immutable DeterministicNoInference fixture IDs only.
function Invoke-LocalAIHgcNoInferenceBrokerFixtureInternal {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)]$Lease,
        [Parameter(Mandatory=$true)][ValidateSet('stdout-stderr-exit7','descendant-custody')][string]$FixtureId,
        [string]$ExpectedBrokerInstanceId=''
    )
    Assert-LocalAIHgcLeaseOwnerThread -Lease $Lease
    if ([string]$Lease.Origin.OriginKind -notin @('InteractiveRequest','WorkflowStage')) {
        throw 'The bounded Phase B fixture requires an already-admitted HGC interactive/workflow host lease.'
    }
    $active=Get-Content -LiteralPath $Lease.ActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
    if ([string]$active.LeaseId -ne [string]$Lease.LeaseId -or [string]$active.State -ne 'InteractiveHeld' -or [string]$active.DispatchState -ne 'NotEntered') {
        throw 'HGC active journal does not prove a clean host lane for the internal no-inference fixture.'
    }
    if ([int]$active.HttpGenerationDispatchCount -ne 0 -or [int]$active.HttpRequestBytesCommittedCount -ne 0 -or -not [string]::IsNullOrWhiteSpace([string]$active.DispatchId)) {
        throw 'The no-inference process fixture cannot be entered after any HTTP generation dispatch.'
    }
    if (-not (Get-Command -Name Connect-LocalAIProcessBroker -ErrorAction SilentlyContinue)) {
        $clientPath=Join-Path $script:LocalAIHgcSourceRoot 'ProcessBrokerClient.ps1'
        if (-not (Test-Path -LiteralPath $clientPath -PathType Leaf)) { throw 'The fixed ProcessBroker client is unavailable.' }
        . $clientPath
    }

    $executionId=[Guid]::NewGuid().ToString('N')
    $workloadId=[Guid]::NewGuid().ToString('N')
    $attemptId=[Guid]::NewGuid().ToString('N')
    $prepareMessageId=[Guid]::NewGuid().ToString('N')
    $now=(Get-Date).ToUniversalTime().ToString('o')
    $intent=[ordered]@{
        SchemaVersion=1;EventType='ProcessLaunchIntent';ProcessExecutionId=$executionId
        WorkloadId=$workloadId;AttemptId=$attemptId;PrepareMessageId=$prepareMessageId
        RequestId=[string]$Lease.RequestId;AdmissionAttemptId=[string]$Lease.AdmissionAttemptId
        PayloadSha256=[string]$Lease.PayloadSha256;FixtureId=$FixtureId
        WorkloadKind='DeterministicNoInference';OriginKind='DeterministicNoInference'
        OwnerSid=[string]$Lease.OwnerSid;OwnerPid=[int]$Lease.OwnerPid
        OwnerThreadId=[int]$Lease.OwnerThreadId;SessionId=[int]([System.Diagnostics.Process]::GetCurrentProcess().SessionId)
        CreatedAt=$now;GenerationPermitted=$false;GenerationPermitIssued=$false;P6BRequired=$true
    }
    $intentJson=ConvertTo-LocalAIHgcCanonicalJson -Value $intent
    $intentHash=Get-LocalAIHgcSha256Text -Text $intentJson

    # Authenticate the live fixed Broker before committing an intent that it
    # could act on. A later send failure remains unresolved, never "not sent".
    $connection=Connect-LocalAIProcessBroker -ExpectedBrokerInstanceId $ExpectedBrokerInstanceId
    $observer=$null
    try {
        $active.State='ProcessWorkloadInProgress'
        $active.ProcessLaunchIntentState='IntentPreparing'
        $active.ProcessExecutionId=$executionId
        $active.WorkloadId=$workloadId
        $active.ProcessAttemptId=$attemptId
        $active.ProcessPrepareMessageId=$prepareMessageId
        $active.ProcessLaunchIntent=$intent
        $active.ProcessLaunchIntentSha256=$intentHash
        $active.ProcessStartCount=0
        $active.ProcessCreatedCount=0
        $active.ResumeAuthorizationCommitCount=0
        $active.BrokerResumeThreadApiEntryCount=0
        $active.BrokerResumeThreadApiReturnCount=0
        $active.ProcessResumedCount=0
        $active.ProcessDispatchId=''
        $active.GenerationPermitted=$false
        $active.GenerationPermitIssued=$false
        $active.P6BRequired=$true
        $active.BrokerInstanceId=[string]$connection.BrokerInstanceId
        $active.BrokerPid=[int]$connection.BrokerPid
        $active.BrokerCreationFileTimeUtc=[Int64]$connection.BrokerIdentity.ProcessCreationFileTimeUtc
        $active.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
        Write-LocalAIHgcAtomicJson -Path $Lease.ActivePath -Value $active
        $intentEvent=[pscustomobject]@{
            SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=(Get-Date).ToUniversalTime().ToString('o')
            EventType='ProcessLaunchIntentCommitted';LeaseId=$Lease.LeaseId;RequestId=$Lease.RequestId
            AdmissionAttemptId=$Lease.AdmissionAttemptId;ProcessExecutionId=$executionId;WorkloadId=$workloadId
            AttemptId=$attemptId;MessageId=$prepareMessageId;PayloadSha256=$Lease.PayloadSha256
            IntentSha256=$intentHash;BrokerInstanceId=$connection.BrokerInstanceId
            GenerationPermitted=$false;GenerationPermitIssued=$false;P6BRequired=$true
        }
        Add-LocalAIHgcJournalEvent -JournalRoot $Lease.JournalRoot -Event $intentEvent
        $active.ProcessLaunchIntentState='IntentCommitted'
        $active.ProcessLaunchIntentEventId=$intentEvent.EventId
        $active.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
        Write-LocalAIHgcAtomicJson -Path $Lease.ActivePath -Value $active

        Invoke-LocalAIHgcBrokerTestLossBarrierInternal -Stage 1
        $preparePayload=[pscustomobject]@{
            WorkloadKind='DeterministicNoInference';OriginKind='DeterministicNoInference'
            FixtureId=$FixtureId;RequestId=[string]$Lease.RequestId
            AdmissionAttemptId=[string]$Lease.AdmissionAttemptId;ProcessExecutionId=$executionId
            WorkloadId=$workloadId;AttemptId=$attemptId;IntentSha256=$intentHash
            PayloadSha256=[string]$Lease.PayloadSha256
        }
        Send-LocalAIProcessBrokerMessage -Connection $connection -MessageType PrepareContainedWorkload -MessageId $prepareMessageId -Payload $preparePayload
        $prepared=Receive-LocalAIProcessBrokerMessage -Connection $connection -AllowedType @('PreparedContainedWorkload')
        $record=$prepared.Payload.ProcessRecord
        if ([string]$prepared.Payload.Status -ne 'PreparedContainedWorkload' -or [string]$prepared.Payload.BrokerInstanceId -ne [string]$connection.BrokerInstanceId) {
            throw 'Broker did not return the authenticated prepared-workload identity.'
        }
        foreach($pair in @(
            @('ProcessExecutionId',$executionId),@('WorkloadId',$workloadId),@('AttemptId',$attemptId),
            @('PrepareMessageId',$prepareMessageId),@('RequestId',[string]$Lease.RequestId),
            @('AdmissionAttemptId',[string]$Lease.AdmissionAttemptId),@('PayloadSha256',[string]$Lease.PayloadSha256),
            @('IntentSha256',$intentHash),@('BrokerInstanceId',[string]$connection.BrokerInstanceId)
        )) {
            if ([string]$record.($pair[0]) -ne [string]$pair[1]) { throw ('Broker ProcessStartedInJob lineage mismatch: '+$pair[0]) }
        }
        if ([string]$prepared.Payload.ProcessRecordSha256 -notmatch '^[0-9a-f]{64}
        if (-not [bool]$record.CreatedSuspended -or -not [bool]$record.JobMembershipVerified -or -not [bool]$record.KillOnJobClose -or [bool]$record.BreakawayEnabled) {
            throw 'Broker prepared process failed suspended creation-time Job containment requirements.'
        }
        if ([string]$record.OwnerSid -ne [string]$Lease.OwnerSid -or [int]$record.SessionId -ne [int]$connection.ClientIdentity.SessionId) {
            throw 'Broker child OwnerSid or SessionId differs from the authenticated HGC session.'
        }
        $expectedChildExe=[System.IO.Path]::GetFullPath((Join-Path $PSHOME 'powershell.exe'))
        $expectedChildHash=(Get-FileHash -LiteralPath $expectedChildExe -Algorithm SHA256).Hash.ToLowerInvariant()
        if(-not [string]::Equals([string]$record.ExecutablePath,$expectedChildExe,[StringComparison]::OrdinalIgnoreCase) -or [string]$record.ExecutableSha256 -ne $expectedChildHash){
            throw 'Broker child executable path/hash differs from the fixed no-inference fixture executable.'
        }
        if([int]$record.ParentBrokerPid -ne [int]$connection.BrokerPid -or [Int64]$record.ParentBrokerCreationFileTimeUtc -ne [Int64]$connection.BrokerIdentity.ProcessCreationFileTimeUtc){
            throw 'ProcessStartedInJob parent Broker identity differs from the authenticated live pipe server.'
        }
        if([string]$record.BrokerExecutablePath -ne [string]$connection.BrokerIdentity.ExecutablePath -or [string]$record.BrokerExecutableSha256 -ne [string]$connection.BrokerIdentity.ExecutableSha256){
            throw 'ProcessStartedInJob Broker executable identity differs from the authenticated live pipe server.'
        }
        if([UInt32]$record.JobLimitFlags -ne [UInt32]0x2000){throw 'Broker Job limit flags are not exactly KILL_ON_JOB_CLOSE with breakaway disabled.'}
        $computedRecordHash=Get-LocalAIProcessBrokerSha256 -Text (ConvertTo-LocalAIProcessBrokerCanonicalJson -Value $record)
        if($computedRecordHash -ne [string]$prepared.Payload.ProcessRecordSha256){throw 'Broker ProcessStartedInJob canonical record hash mismatch.'}
        if ([int]$prepared.Payload.ObserverAccessMask -ne 0x00101000) { throw 'Broker observer handle rights are not exactly SYNCHRONIZE | PROCESS_QUERY_LIMITED_INFORMATION.' }
        $observer=ConvertFrom-LocalAIProcessBrokerObserverHandle -HandleValue ([Int64]$prepared.Payload.ObserverHandleValue) -AccessMask ([int]$prepared.Payload.ObserverAccessMask)
        $observerIdentity=Get-LocalAIProcessBrokerObserverIdentity -ObserverHandle $observer
        foreach($field in @('ProcessId','ProcessCreationFileTimeUtc','OwnerSid','SessionId','ExecutablePath','ExecutableSha256')) {
            if ([string]$observerIdentity.$field -ne [string]$record.$field) { throw ('Exact transferred observer handle differs from ProcessStartedInJob: '+$field) }
        }

        # The record and exact observer handle are matched before HGC commits
        # the one-use authorization. No PID is reopened or searched.
        $processStartedEvent=[pscustomobject]@{
            SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=(Get-Date).ToUniversalTime().ToString('o')
            EventType='ProcessStartedInJobMatched';LeaseId=$Lease.LeaseId;RequestId=$Lease.RequestId
            AdmissionAttemptId=$Lease.AdmissionAttemptId;ProcessExecutionId=$executionId;WorkloadId=$workloadId
            AttemptId=$attemptId;MessageId=$prepareMessageId;BrokerInstanceId=$connection.BrokerInstanceId
            ProcessRecordSha256=[string]$prepared.Payload.ProcessRecordSha256;ProcessId=[int]$record.ProcessId
            ProcessCreationFileTimeUtc=[Int64]$record.ProcessCreationFileTimeUtc
            ObserverAccessMask=0x00101000;ObserverTransferred=$true
        }
        Add-LocalAIHgcJournalEvent -JournalRoot $Lease.JournalRoot -Event $processStartedEvent
        $active=Get-Content -LiteralPath $Lease.ActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
        $active.State='ProcessWorkloadInProgress'
        $active.ProcessLaunchIntentState='PreparedContainedWorkload'
        $active.ProcessStartedInJob=$record
        $active.ProcessRecordSha256=[string]$prepared.Payload.ProcessRecordSha256
        $active.ProcessStartCount=[int]$record.ProcessStartCount
        $active.ProcessCreatedCount=[int]$record.ProcessCreatedCount
        $active.BrokerGlobalProcessStartCount=[int]$prepared.Payload.BrokerGlobalProcessStartCount
        $active.BrokerGlobalProcessCreatedCount=[int]$prepared.Payload.BrokerGlobalProcessCreatedCount
        $active.ObserverTransferred=$true
        $active.ObserverAccessMask=0x00101000
        $active.ProcessStartedInJobEventId=$processStartedEvent.EventId
        $active.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
        Write-LocalAIHgcAtomicJson -Path $Lease.ActivePath -Value $active

        Invoke-LocalAIHgcBrokerTestLossBarrierInternal -Stage 2
        # Confirm the same Broker is still live after observer transfer and
        # before creating a one-use authorization. No PID reopen is involved.
        $pingId=[Guid]::NewGuid().ToString('N')
        Send-LocalAIProcessBrokerMessage -Connection $connection -MessageType Ping -MessageId $pingId -Payload ([pscustomobject]@{BrokerInstanceId=$connection.BrokerInstanceId;ProcessExecutionId=$executionId})
        $pong=Receive-LocalAIProcessBrokerMessage -Connection $connection -AllowedType @('Pong')
        if([string]$pong.Payload.BrokerInstanceId -ne [string]$connection.BrokerInstanceId){throw 'Broker liveness Pong belongs to another Broker instance.'}
        $dispatchId=[Guid]::NewGuid().ToString('N')
        $authEvent=[pscustomobject]@{
            SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=(Get-Date).ToUniversalTime().ToString('o')
            EventType='ResumeAuthorizationCommitted';LeaseId=$Lease.LeaseId;RequestId=$Lease.RequestId
            AdmissionAttemptId=$Lease.AdmissionAttemptId;PayloadSha256=$Lease.PayloadSha256
            DispatchId=$dispatchId;ProcessExecutionId=$executionId;WorkloadId=$workloadId;AttemptId=$attemptId
            MessageId=$prepareMessageId;ProcessStartedInJobSha256=[string]$prepared.Payload.ProcessRecordSha256
            ResumeAuthorizationCommitCount=1
        }
        Add-LocalAIHgcJournalEvent -JournalRoot $Lease.JournalRoot -Event $authEvent
        $active=Get-Content -LiteralPath $Lease.ActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
        $active.ResumeAuthorizationCommitted=$true
        $active.ResumeAuthorizationCommitCount=1
        $active.ProcessDispatchId=$dispatchId
        $active.ProcessLaunchIntentState='ResumeAuthorizationCommitted'
        $active.ResumeAuthorizationEventId=$authEvent.EventId
        $active.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
        Write-LocalAIHgcAtomicJson -Path $Lease.ActivePath -Value $active
        $verify=Get-Content -LiteralPath $Lease.ActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
        if ([int]$verify.ResumeAuthorizationCommitCount -ne 1 -or [string]$verify.ProcessDispatchId -ne $dispatchId -or [string]$verify.ResumeAuthorizationEventId -ne $authEvent.EventId) {
            throw 'HGC ResumeAuthorizationCommitted readback failed.'
        }
        Invoke-LocalAIHgcBrokerTestLossBarrierInternal -Stage 3
        $ackEvent=[pscustomobject]@{
            SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=(Get-Date).ToUniversalTime().ToString('o')
            EventType='ResumeBoundaryRecorded';LeaseId=$Lease.LeaseId;RequestId=$Lease.RequestId
            AdmissionAttemptId=$Lease.AdmissionAttemptId;DispatchId=$dispatchId
            ProcessExecutionId=$executionId;WorkloadId=$workloadId;AttemptId=$attemptId
            PrepareMessageId=$prepareMessageId;ResumeAuthorizationEventId=$authEvent.EventId
            ProcessRecordSha256=[string]$prepared.Payload.ProcessRecordSha256;ResumeAuthorizationCommitCount=1;Durable=$true
        }
        Add-LocalAIHgcJournalEvent -JournalRoot $Lease.JournalRoot -Event $ackEvent
        $ackJson=ConvertTo-LocalAIHgcCanonicalJson -Value $ackEvent
        $ackHash=Get-LocalAIHgcSha256Text -Text $ackJson
        $active=Get-Content -LiteralPath $Lease.ActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
        $active.ResumeBoundaryRecorded=$true
        $active.ResumeBoundaryRecordedEventId=$ackEvent.EventId
        $active.ResumeBoundaryRecordedSha256=$ackHash
        $active.ProcessLaunchIntentState='ResumeBoundaryRecorded'
        $active.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
        Write-LocalAIHgcAtomicJson -Path $Lease.ActivePath -Value $active
        Send-LocalAIProcessBrokerMessage -Connection $connection -MessageType ResumeBoundaryRecorded -MessageId ([Guid]::NewGuid().ToString('N')) -Payload ([pscustomobject]@{
            ProcessExecutionId=$executionId;WorkloadId=$workloadId;AttemptId=$attemptId
            PrepareMessageId=$prepareMessageId;DispatchId=$dispatchId
            ResumeAuthorizationCommitCount=1;Durable=$true
            ProcessRecordSha256=[string]$prepared.Payload.ProcessRecordSha256
            AcknowledgementSha256=$ackHash;ResumeBoundaryEventId=$ackEvent.EventId
        })
        $resume=Receive-LocalAIProcessBrokerMessage -Connection $connection -AllowedType @('ResumeResult')
        $resumePayload=$resume.Payload
        if ([string]$resumePayload.ProcessExecutionId -ne $executionId -or [string]$resumePayload.PrepareMessageId -ne $prepareMessageId -or [string]$resumePayload.DispatchId -ne $dispatchId) {
            throw 'Broker ResumeResult lineage does not match the one-use HGC authorization.'
        }
        $active=Get-Content -LiteralPath $Lease.ActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
        $active.BrokerResumeThreadApiEntryCount=[int]$resumePayload.BrokerResumeThreadApiEntryCount
        $active.BrokerResumeThreadApiReturnCount=[int]$resumePayload.BrokerResumeThreadApiReturnCount
        $active.ProcessResumedCount=[int]$resumePayload.ProcessResumedCount
        $active.PreviousSuspendCount=[int]$resumePayload.PreviousSuspendCount
        $active.BrokerResumeResultSha256=Get-LocalAIHgcSha256Text -Text (ConvertTo-LocalAIHgcCanonicalJson -Value $resumePayload)
        $active.ProcessLaunchIntentState=[string]$resumePayload.Status
        $active.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
        $resumeEvent=[pscustomobject]@{
            SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=(Get-Date).ToUniversalTime().ToString('o')
            EventType='BrokerResumeResultReconciled';LeaseId=$Lease.LeaseId;RequestId=$Lease.RequestId
            AdmissionAttemptId=$Lease.AdmissionAttemptId;DispatchId=$dispatchId;ProcessExecutionId=$executionId
            WorkloadId=$workloadId;AttemptId=$attemptId;PrepareMessageId=$prepareMessageId
            BrokerResumeThreadApiEntryCount=$active.BrokerResumeThreadApiEntryCount
            BrokerResumeThreadApiReturnCount=$active.BrokerResumeThreadApiReturnCount
            PreviousSuspendCount=$active.PreviousSuspendCount;ProcessResumedCount=$active.ProcessResumedCount
            BrokerResumeResultSha256=$active.BrokerResumeResultSha256
        }
        Add-LocalAIHgcJournalEvent -JournalRoot $Lease.JournalRoot -Event $resumeEvent
        Write-LocalAIHgcAtomicJson -Path $Lease.ActivePath -Value $active
        Invoke-LocalAIHgcBrokerTestLossBarrierInternal -Stage 6
        if ([int]$active.BrokerResumeThreadApiEntryCount -ne 1 -or [int]$active.BrokerResumeThreadApiReturnCount -ne 1 -or [int]$active.PreviousSuspendCount -ne 1 -or [int]$active.ProcessResumedCount -ne 1) {
            throw 'Broker did not prove exactly one native ResumeThread entry, return and actual unsuspension.'
        }
        return [pscustomobject]@{
            Status='ResumedContainedWorkload';Connection=$connection;ObserverHandle=$observer
            ProcessExecutionId=$executionId;WorkloadId=$workloadId;AttemptId=$attemptId
            PrepareMessageId=$prepareMessageId;DispatchId=$dispatchId
            ProcessRecord=$record;ProcessRecordSha256=[string]$prepared.Payload.ProcessRecordSha256
            ResumeResult=$resumePayload;FixtureId=$FixtureId
        }
    } catch {
        # Preserve an exact observer handle while this HGC process is alive.
        # It is never reconstructed by reopening the ProcessId.
        if($null -ne $observer){
            if(-not (Get-Variable -Name LocalAIHgcRetainedObserverHandles -Scope Script -ErrorAction SilentlyContinue)){$script:LocalAIHgcRetainedObserverHandles=@{}}
            $script:LocalAIHgcRetainedObserverHandles[$executionId]=$observer
            $observer=$null
        }
        try{
            if(Test-Path -LiteralPath $Lease.ActivePath -PathType Leaf){
                $unresolved=Get-Content -LiteralPath $Lease.ActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
                if([string]$unresolved.LeaseId -eq [string]$Lease.LeaseId -and [string]$unresolved.ProcessExecutionId -eq $executionId){
                    $unresolved.ProcessLaunchIntentState='OutcomeUnknown'
                    $unresolved.Outcome='OutcomeUnknown'
                    $unresolved.UnresolvedBlocker='ProcessBroker IPC was interrupted. Preserve the exact ProcessExecutionId and DispatchId; do not retry or release the HGC lane.'
                    $unresolved.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
                    $unknownEvent=[pscustomobject]@{
                        SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=(Get-Date).ToUniversalTime().ToString('o')
                        EventType='ProcessBrokerInteractionOutcomeUnknown';LeaseId=$Lease.LeaseId
                        ProcessExecutionId=$executionId;WorkloadId=$workloadId;AttemptId=$attemptId
                        PrepareMessageId=$prepareMessageId;ProcessDispatchId=$unresolved.ProcessDispatchId
                        ResumeAuthorizationCommitCount=$unresolved.ResumeAuthorizationCommitCount
                        ResumeBoundaryRecorded=[bool]$unresolved.ResumeBoundaryRecorded
                    }
                    Add-LocalAIHgcJournalEvent -JournalRoot $Lease.JournalRoot -Event $unknownEvent
                    $unresolved.LastProcessBrokerFailureEventId=$unknownEvent.EventId
                    Write-LocalAIHgcAtomicJson -Path $Lease.ActivePath -Value $unresolved
                }
            }
        }catch{}
        Close-LocalAIProcessBrokerConnection -Connection $connection
        # A failed IPC operation is never rewritten as NotSent or retried here.
        throw
    }
}
function Get-LocalAIHgcNoInferenceBrokerFixtureEvidenceInternal {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Lease,[Parameter(Mandatory=$true)]$Fixture)
    Assert-LocalAIHgcLeaseOwnerThread -Lease $Lease
    if($null -eq $Fixture.Connection -or [bool]$Fixture.Connection.Closed){throw 'Terminal reconciliation requires the same live authenticated Broker connection.'}
    $queryId=[Guid]::NewGuid().ToString('N')
    Send-LocalAIProcessBrokerMessage -Connection $Fixture.Connection -MessageType QueryWorkload -MessageId $queryId -Payload ([pscustomobject]@{
        ProcessExecutionId=$Fixture.ProcessExecutionId;PrepareMessageId=$Fixture.PrepareMessageId
    })
    $reply=Receive-LocalAIProcessBrokerMessage -Connection $Fixture.Connection -AllowedType @('WorkloadEvidence')
    $p=$reply.Payload
    foreach($pair in @(
        @('BrokerInstanceId',[string]$Fixture.BrokerInstanceId),
        @('ProcessExecutionId',[string]$Fixture.ProcessExecutionId),
        @('PrepareMessageId',[string]$Fixture.PrepareMessageId),
        @('ProcessRecordSha256',[string]$Fixture.ProcessRecordSha256)
    )){
        if([string]$p.($pair[0]) -ne [string]$pair[1]){throw ('Broker evidence lineage mismatch: '+$pair[0])}
    }
    $recordHash=Get-LocalAIProcessBrokerSha256 -Text (ConvertTo-LocalAIProcessBrokerCanonicalJson -Value $p.ProcessRecord)
    if($recordHash -ne [string]$Fixture.ProcessRecordSha256){throw 'Broker ProcessStartedInJob canonical record hash mismatch during terminal reconciliation.'}
    $observer=ConvertFrom-LocalAIProcessBrokerObserverHandle -HandleValue ([Int64]$p.ObserverHandleValue) -AccessMask ([int]$p.ObserverAccessMask)
    $identity=Get-LocalAIProcessBrokerObserverIdentity -ObserverHandle $observer
    foreach($field in @('ProcessId','ProcessCreationFileTimeUtc','OwnerSid','SessionId','ExecutablePath','ExecutableSha256')){
        if([string]$identity.$field -ne [string]$Fixture.ProcessRecord.$field){$observer.Dispose();throw ('Exact observer identity mismatch during terminal reconciliation: '+$field)}
    }
    if(-not [bool]$p.TerminalDurable -or $null -eq $p.Terminal -or [string]$p.TerminalSha256 -notmatch '^[0-9a-f]{64}$'){
        $observer.Dispose()
        return [pscustomobject]@{Status='BlockedUnresolved';TerminalDurable=$false;Reason='Broker has not durably reconciled child exit, Job emptiness and both output streams.'}
    }
    $terminalJson=ConvertTo-LocalAIHgcCanonicalJson -Value $p.Terminal
    if((Get-LocalAIHgcSha256Text -Text $terminalJson) -ne [string]$p.TerminalSha256){$observer.Dispose();throw 'Broker terminal evidence SHA-256 mismatch.'}
    foreach($streamName in @('Stdout','Stderr')){
        $streamEvidence=$p.Terminal.$streamName
        if(-not [bool]$streamEvidence.Durable -or [string]$streamEvidence.Sha256 -notmatch '^[0-9a-f]{64}$' -or -not(Test-Path -LiteralPath ([string]$streamEvidence.Path) -PathType Leaf)){
            $observer.Dispose();throw ('Broker '+$streamName+' output spool is absent or not durable.')
        }
        $actualHash=(Get-FileHash -LiteralPath ([string]$streamEvidence.Path) -Algorithm SHA256).Hash.ToLowerInvariant()
        if($actualHash -ne [string]$streamEvidence.Sha256){$observer.Dispose();throw ('Broker '+$streamName+' spool SHA-256 mismatch.')}
    }
    if(-not (Test-LocalAIProcessBrokerObserverExited -ObserverHandle $observer)){
        $observer.Dispose()
        return [pscustomobject]@{Status='BlockedUnresolved';TerminalDurable=$true;Reason='Broker terminal evidence conflicts with the exact restricted observer handle.'}
    }
    $exitCode=Get-LocalAIProcessBrokerObserverExitCode -ObserverHandle $observer
    if([UInt32]$exitCode -ne [UInt32]$p.Terminal.ExitCode -or [int]$p.Terminal.JobActiveProcessCount -ne 0 -or -not [bool]$p.Terminal.ProcessExited){
        $observer.Dispose();throw 'Exact observer wait/exit code conflicts with Broker terminal evidence or Job emptiness.'
    }
    $active=Get-Content -LiteralPath $Lease.ActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
    if([string]$active.State -ne 'ProcessWorkloadInProgress' -or [string]$active.ProcessExecutionId -ne [string]$Fixture.ProcessExecutionId -or [string]$active.ProcessRecordSha256 -ne [string]$Fixture.ProcessRecordSha256){
        $observer.Dispose();throw 'HGC active journal does not match the terminal ProcessExecutionId and ProcessStartedInJob record.'
    }
    $event=[pscustomobject]@{
        SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=(Get-Date).ToUniversalTime().ToString('o')
        EventType='ProcessFixtureTerminalEvidenceReconciled';LeaseId=$Lease.LeaseId;RequestId=$Lease.RequestId
        AdmissionAttemptId=$Lease.AdmissionAttemptId;ProcessExecutionId=$Fixture.ProcessExecutionId
        WorkloadId=$Fixture.WorkloadId;AttemptId=$Fixture.AttemptId;PrepareMessageId=$Fixture.PrepareMessageId
        ProcessDispatchId=$Fixture.DispatchId;BrokerInstanceId=$Fixture.BrokerInstanceId
        BrokerTerminalSha256=$p.TerminalSha256;ProcessExitCode=[UInt32]$exitCode
        JobActiveProcessCount=0;StdoutSha256=$p.Terminal.Stdout.Sha256;StderrSha256=$p.Terminal.Stderr.Sha256
        BrokerResumeThreadApiEntryCount=[int]$p.ResumeThreadApiEntryCount
        BrokerResumeThreadApiReturnCount=[int]$p.ResumeThreadApiReturnCount
        ProcessResumedCount=[int]$p.ProcessResumedCount
        HttpGenerationDispatchCount=0;HttpRequestBytesCommittedCount=0
        GenerationPermitted=$false;GenerationPermitIssued=$false;P6BRequired=$true
    }
    Add-LocalAIHgcJournalEvent -JournalRoot $Lease.JournalRoot -Event $event
    $active.ProcessTerminalEvidence=$p.Terminal
    $active.ProcessTerminalEvidenceSha256=[string]$p.TerminalSha256
    $active.ProcessTerminalEvidenceEventId=$event.EventId
    $active.ProcessChildExited=$true
    $active.ProcessExitCode=[UInt32]$exitCode
    $active.ProcessSpoolEvidence=@{Stdout=$p.Terminal.Stdout;Stderr=$p.Terminal.Stderr}
    $active.BrokerResumeThreadApiEntryCount=[int]$p.ResumeThreadApiEntryCount
    $active.BrokerResumeThreadApiReturnCount=[int]$p.ResumeThreadApiReturnCount
    $active.ProcessResumedCount=[int]$p.ProcessResumedCount
    $active.ProcessLaunchIntentState='TerminalEvidenceReconciled'
    $active.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
    Write-LocalAIHgcAtomicJson -Path $Lease.ActivePath -Value $active
    return [pscustomobject]@{
        Status='TerminalEvidenceReconciled';Terminal=$p.Terminal;TerminalSha256=$p.TerminalSha256
        ExitCode=[UInt32]$exitCode;ObserverHandle=$observer;BrokerEvidence=$p
    }
}

function Connect-LocalAIHgcProcessBrokerRecoveryInternal {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$WorkspaceRoot,
        [Parameter(Mandatory=$true)][string]$ExpectedBrokerInstanceId,
        [Parameter(Mandatory=$true)][string]$ProcessExecutionId,
        [Parameter(Mandatory=$true)][string]$PrepareMessageId,
        [Parameter(Mandatory=$true)][string]$ProcessRecordSha256
    )
    $mutex=$null;$ownsMutex=$false;$connection=$null;$observer=$null
    $journal=$null;$journalRoot=''
    try{
        if(-not(Get-Command -Name Connect-LocalAIProcessBroker -ErrorAction SilentlyContinue)){
            $clientPath=Join-Path $script:LocalAIHgcSourceRoot 'ProcessBrokerClient.ps1'
            if(-not(Test-Path -LiteralPath $clientPath -PathType Leaf)){throw 'Fixed ProcessBroker client is unavailable.'}
            . $clientPath
        }
        $context=Get-LocalAIHgcEnrollmentTrust -WorkspaceRoot $WorkspaceRoot
        $current=$context.Identity
        if([string]$context.OwnerSid -ne [string]$current.OwnerSid){throw 'Restarted HGC token OwnerSid does not match enrollment OwnerSid.'}
        $journalRoot=Get-LocalAIHgcJournalRoot -ProvisioningPrincipalSid $context.ProvisioningPrincipalSid
        $mutex=Open-LocalAIHgcVerifiedMutex -EnrollmentContext $context
        try{$ownsMutex=$mutex.WaitOne(0)}catch [System.Threading.AbandonedMutexException]{$ownsMutex=$true}
        if(-not$ownsMutex){throw 'Restarted HGC cannot reacquire the host-wide mutex; reconciliation remains blocked.'}
        $journal=Read-LocalAIHgcJournal -JournalRoot $journalRoot
        $active=$journal.Active
        if([string]$active.State -ne 'ProcessWorkloadInProgress' -or [string]$active.ProcessExecutionId -ne $ProcessExecutionId -or [string]$active.ProcessPrepareMessageId -ne $PrepareMessageId -or [string]$active.ProcessRecordSha256 -ne $ProcessRecordSha256){
            throw 'Restart reconciliation does not match durable ProcessExecutionId, PrepareMessageId and ProcessStartedInJob hash.'
        }
        if([string]$active.BrokerInstanceId -ne $ExpectedBrokerInstanceId -or [int]$active.ResumeAuthorizationCommitCount -notin @(0,1)){
            throw 'Restart reconciliation is not bound to the same live Broker instance or valid authorization count.'
        }
        if([string]$active.HostId -ne [string]$current.HostId -or [string]$active.OwnerSid -ne [string]$current.OwnerSid -or [int]$active.SessionId -ne [int]$current.SessionId){
            throw 'Restarted HGC host, OwnerSid or SessionId differs from the durable process workload.'
        }
        if([int]$active.HttpGenerationDispatchCount -ne 0 -or [int]$active.HttpRequestBytesCommittedCount -ne 0 -or -not [string]::IsNullOrWhiteSpace([string]$active.DispatchId)){
            throw 'ProcessBroker recovery found an HTTP generation dispatch. Fail closed.'
        }
        $connection=Connect-LocalAIProcessBroker -ExpectedBrokerInstanceId $ExpectedBrokerInstanceId
        if([int]$active.BrokerPid -ne [int]$connection.BrokerPid -or [Int64]$active.BrokerCreationFileTimeUtc -ne [Int64]$connection.BrokerIdentity.ProcessCreationFileTimeUtc){
            throw 'Authenticated Broker PID/creation FILETIME differs from durable same-instance Broker identity.'
        }
        $queryId=[Guid]::NewGuid().ToString('N')
        Send-LocalAIProcessBrokerMessage -Connection $connection -MessageType QueryWorkload -MessageId $queryId -Payload ([pscustomobject]@{
            ProcessExecutionId=$ProcessExecutionId;PrepareMessageId=$PrepareMessageId
        })
        $reply=Receive-LocalAIProcessBrokerMessage -Connection $connection -AllowedType @('WorkloadEvidence')
        $p=$reply.Payload
        if([string]$p.BrokerInstanceId -ne $ExpectedBrokerInstanceId -or [string]$p.ProcessExecutionId -ne $ProcessExecutionId -or [string]$p.PrepareMessageId -ne $PrepareMessageId -or [string]$p.ProcessRecordSha256 -ne $ProcessRecordSha256){
            throw 'Reattached Broker evidence differs from exact pre-loss HGC lineage.'
        }
        $recordHash=Get-LocalAIProcessBrokerSha256 -Text (ConvertTo-LocalAIProcessBrokerCanonicalJson -Value $p.ProcessRecord)
        if($recordHash -ne $ProcessRecordSha256){throw 'Reattached Broker ProcessStartedInJob canonical SHA-256 mismatch.'}
        foreach($pair in @(
            @('ParentBrokerPid',[int]$connection.BrokerPid),
            @('ParentBrokerCreationFileTimeUtc',[Int64]$connection.BrokerIdentity.ProcessCreationFileTimeUtc),
            @('BrokerExecutablePath',[string]$connection.BrokerIdentity.ExecutablePath),
            @('BrokerExecutableSha256',[string]$connection.BrokerIdentity.ExecutableSha256),
            @('OwnerSid',[string]$current.OwnerSid),
            @('SessionId',[int]$current.SessionId)
        )){
            if([string]$p.ProcessRecord.($pair[0]) -ne [string]$pair[1]){throw ('Reattached ProcessStartedInJob identity mismatch: '+$pair[0])}
        }
        if([int]$active.ResumeAuthorizationCommitCount -eq 0 -and ([bool]$p.ResumeAuthorizationValidated -or [bool]$p.ResumeCalled -or [int]$p.ResumeThreadApiEntryCount -ne 0)){
            throw 'Broker reports resume activity without the HGC durable authorization commit.'
        }
        if([int]$p.ResumeThreadApiEntryCount -gt 1 -or [int]$p.ResumeThreadApiReturnCount -gt 1 -or [int]$p.ProcessResumedCount -gt 1){
            throw 'Broker reported more than one native ResumeThread attempt or actual resumption.'
        }
        $observer=ConvertFrom-LocalAIProcessBrokerObserverHandle -HandleValue ([Int64]$p.ObserverHandleValue) -AccessMask ([int]$p.ObserverAccessMask)
        $identity=Get-LocalAIProcessBrokerObserverIdentity -ObserverHandle $observer
        foreach($field in @('ProcessId','ProcessCreationFileTimeUtc','OwnerSid','SessionId','ExecutablePath','ExecutableSha256')){
            if([string]$identity.$field -ne [string]$p.ProcessRecord.$field){throw ('Fresh restricted observer identity mismatch after HGC restart: '+$field)}
        }
        $recoveryEvent=[pscustomobject]@{
            SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=(Get-Date).ToUniversalTime().ToString('o')
            EventType='ProcessBrokerHgcRecoveryReattached';LeaseId=$active.LeaseId;RequestId=$active.RequestId
            AdmissionAttemptId=$active.AdmissionAttemptId;ProcessExecutionId=$ProcessExecutionId;WorkloadId=$active.WorkloadId
            AttemptId=$active.ProcessAttemptId;PrepareMessageId=$PrepareMessageId;BrokerInstanceId=$ExpectedBrokerInstanceId
            BrokerPid=$connection.BrokerPid;BrokerCreationFileTimeUtc=$connection.BrokerIdentity.ProcessCreationFileTimeUtc
            ReattachedHgcPid=$current.ProcessId;ReattachedHgcCreationFileTimeUtc=$current.ProcessCreationFileTimeUtc
            ResumeAuthorizationValidated=[bool]$p.ResumeAuthorizationValidated;ResumeCalled=[bool]$p.ResumeCalled
            BrokerResumeThreadApiEntryCount=[int]$p.ResumeThreadApiEntryCount
            BrokerResumeThreadApiReturnCount=[int]$p.ResumeThreadApiReturnCount;ProcessResumedCount=[int]$p.ProcessResumedCount
            ObserverAccessMask=0x00101000;FreshObserverTransferred=$true
        }
        Add-LocalAIHgcJournalEvent -JournalRoot $journalRoot -Event $recoveryEvent
        $active.OwnerPid=[int]$current.ProcessId;$active.ProcessCreationFileTimeUtc=[Int64]$current.ProcessCreationFileTimeUtc
        $active.SessionId=[int]$current.SessionId;$active.ManagedThreadId=[int]$current.ManagedThreadId
        $active.RecoveryState='SameLiveBrokerReattached';$active.LastHgcRecoveryEventId=$recoveryEvent.EventId
        $active.BrokerResumeThreadApiEntryCount=[int]$p.ResumeThreadApiEntryCount
        $active.BrokerResumeThreadApiReturnCount=[int]$p.ResumeThreadApiReturnCount
        $active.ProcessResumedCount=[int]$p.ProcessResumedCount
        $active.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
        Write-LocalAIHgcAtomicJson -Path $journal.ActivePath -Value $active
        $lease=[pscustomobject]@{
            LeaseId=[string]$active.LeaseId;RequestId=[string]$active.RequestId;AdmissionAttemptId=[string]$active.AdmissionAttemptId
            PayloadSha256=[string]$active.PayloadSha256;Origin=$active.Origin;WorkspaceRoot=[string]$active.WorkspaceRoot
            JournalRoot=$journalRoot;ActivePath=$journal.ActivePath;Mutex=$mutex
            OwnerThreadId=[int]$current.ManagedThreadId;OwnerPid=[int]$current.ProcessId;OwnerSid=[string]$current.OwnerSid
            DispatchId='';Released=$false;RecoveryAttached=$true;Blocked=$false
        }
        $script:LocalAIHgcActiveLeases[[string]$lease.LeaseId]=$lease
        Invoke-LocalAIHgcBrokerTestLossBarrierInternal -Stage 7
        $mutex=$null;$ownsMutex=$false
        $fixture=[pscustomobject]@{
            Connection=$connection;ObserverHandle=$observer;BrokerInstanceId=$ExpectedBrokerInstanceId
            ProcessExecutionId=$ProcessExecutionId;WorkloadId=[string]$active.WorkloadId
            AttemptId=[string]$active.ProcessAttemptId;PrepareMessageId=$PrepareMessageId
            DispatchId=[string]$active.ProcessDispatchId;ProcessRecord=$p.ProcessRecord
            ProcessRecordSha256=$ProcessRecordSha256
        }
        return [pscustomobject]@{Status='ReattachedToSameLiveBroker';Lease=$lease;Fixture=$fixture;WorkloadEvidence=$p;NoPidReopen=$true;NoProcessScan=$true}
    }catch{
        if($null -ne $observer){try{$observer.Dispose()}catch{}}
        if($null -ne $connection){Close-LocalAIProcessBrokerConnection -Connection $connection}
        if($ownsMutex -and $null -ne $mutex){
            $blockerDurable=$false
            try{
                if($null -ne $journal -and $null -ne $journal.Active -and [string]$journal.Active.State -eq 'ProcessWorkloadInProgress'){
                    $blocked=$journal.Active
                    $blocked.State='BlockedUnresolved';$blocked.Outcome='OutcomeUnknown'
                    $blocked.UnresolvedBlocker='HGC restart could not authenticate and reattach to the exact same live Broker instance. PID reopen and process scan are forbidden.'
                    $blocked.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
                    $event=[pscustomobject]@{
                        SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=(Get-Date).ToUniversalTime().ToString('o')
                        EventType='ProcessBrokerHgcRecoveryBlocked';ProcessExecutionId=$ProcessExecutionId
                        PrepareMessageId=$PrepareMessageId;ExpectedBrokerInstanceId=$ExpectedBrokerInstanceId
                        Reason=$blocked.UnresolvedBlocker
                    }
                    Add-LocalAIHgcJournalEvent -JournalRoot $journalRoot -Event $event
                    Write-LocalAIHgcAtomicJson -Path $journal.ActivePath -Value $blocked
                    $blockerDurable=$true
                }
            }catch{}
            if($blockerDurable){try{$mutex.ReleaseMutex();$ownsMutex=$false}catch{}}
            else{
                if(-not(Get-Variable -Name LocalAIHgcRetainedMutexes -Scope Script -ErrorAction SilentlyContinue)){$script:LocalAIHgcRetainedMutexes=New-Object System.Collections.ArrayList}
                [void]$script:LocalAIHgcRetainedMutexes.Add($mutex)
                $mutex=$null;$ownsMutex=$false
            }
        }
        if($null -ne $mutex){try{$mutex.Dispose()}catch{}}
        throw
    }
}

function Close-LocalAIHgcNoInferenceBrokerFixtureInternal {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Fixture,[Parameter(Mandatory=$true)]$TerminalEvidence)
    if([string]$TerminalEvidence.Status -ne 'TerminalEvidenceReconciled'){throw 'Cannot close the fixture while terminal evidence remains unresolved.'}
    if($null -ne $Fixture.ObserverHandle){$Fixture.ObserverHandle.Dispose()}
    if($null -ne $TerminalEvidence.ObserverHandle){$TerminalEvidence.ObserverHandle.Dispose()}
    Close-LocalAIProcessBrokerConnection -Connection $Fixture.Connection
    return [pscustomobject]@{Status='TerminalEvidenceReconciled';ProcessExecutionId=$Fixture.ProcessExecutionId;ProcessDispatchId=$Fixture.DispatchId;NoGenerationPermit=$true;P6BRequired=$true}
}

function Complete-LocalAIHgcNoInferenceBrokerFixtureLeaseInternal {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Lease,[Parameter(Mandatory=$true)]$Fixture,[Parameter(Mandatory=$true)]$TerminalEvidence)
    Assert-LocalAIHgcLeaseOwnerThread -Lease $Lease
    if([string]$TerminalEvidence.Status -ne 'TerminalEvidenceReconciled'){throw 'Cannot release HGC while child, Job or output evidence remains unresolved.'}
    $active=Get-Content -LiteralPath $Lease.ActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
    if([string]$active.LeaseId -ne [string]$Lease.LeaseId -or [string]$active.State -ne 'ProcessWorkloadInProgress'){throw 'HGC active journal does not match this process workload.'}
    if([int]$active.HttpGenerationDispatchCount -ne 0 -or [int]$active.HttpRequestBytesCommittedCount -ne 0 -or -not [string]::IsNullOrWhiteSpace([string]$active.DispatchId)){throw 'Process fixture completion cannot follow or conflate HTTP generation dispatch.'}
    $auth=[int]$active.ResumeAuthorizationCommitCount
    $entries=[int]$active.BrokerResumeThreadApiEntryCount
    $returns=[int]$active.BrokerResumeThreadApiReturnCount
    $resumed=[int]$active.ProcessResumedCount
    $previous=[int]$active.PreviousSuspendCount
    $brokerResumeValidated=[bool]$TerminalEvidence.BrokerEvidence.ResumeAuthorizationValidated
    $brokerResumeCalled=[bool]$TerminalEvidence.BrokerEvidence.ResumeCalled
    if($auth -eq 0){
        if($brokerResumeValidated -or $brokerResumeCalled -or $entries -ne 0 -or $returns -ne 0 -or $resumed -ne 0 -or $previous -ne 0){throw 'Broker reports resume activity without a committed HGC one-use authorization.'}
    }elseif($auth -eq 1){
        if($brokerResumeValidated){
            if(-not $brokerResumeCalled -or $entries -ne 1 -or $returns -ne 1 -or $resumed -ne 1 -or $previous -ne 1){throw 'Validated HGC authorization must produce exactly one native ResumeThread call and actual resumption.'}
        }else{
            if($brokerResumeCalled -or $entries -ne 0 -or $returns -ne 0 -or $resumed -ne 0 -or $previous -ne 0){throw 'An unvalidated HGC authorization must not have any native resume activity.'}
        }
    }else{throw 'HGC resume authorization commit count is outside the zero-or-one contract.'}
    if([string]$active.ProcessTerminalEvidenceSha256 -ne [string]$TerminalEvidence.TerminalSha256 -or -not [bool]$active.ProcessChildExited -or [int]$TerminalEvidence.Terminal.JobActiveProcessCount -ne 0){
        throw 'Terminal evidence is not durably matched to exact process exit and Job emptiness.'
    }
    $released=$false
    try{
        $event=[pscustomobject]@{
            SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=(Get-Date).ToUniversalTime().ToString('o')
            EventType='DeterministicNoInferenceProcessFixtureCompleted';LeaseId=$Lease.LeaseId
            RequestId=$Lease.RequestId;AdmissionAttemptId=$Lease.AdmissionAttemptId;ProcessExecutionId=$Fixture.ProcessExecutionId
            WorkloadId=$Fixture.WorkloadId;AttemptId=$Fixture.AttemptId;PrepareMessageId=$Fixture.PrepareMessageId
            ProcessDispatchId=$Fixture.DispatchId;ResumeAuthorizationCommitCount=$auth
            BrokerResumeThreadApiEntryCount=$entries;BrokerResumeThreadApiReturnCount=$returns
            ProcessResumedCount=$resumed;TerminalEvidenceSha256=$TerminalEvidence.TerminalSha256
            ExitCode=[UInt32]$TerminalEvidence.ExitCode;StdoutSha256=$TerminalEvidence.Terminal.Stdout.Sha256
            StderrSha256=$TerminalEvidence.Terminal.Stderr.Sha256;HttpGenerationDispatchCount=0;HttpRequestBytesCommittedCount=0
            GenerationPermitted=$false;GenerationPermitIssued=$false;P6BRequired=$true
        }
        Add-LocalAIHgcJournalEvent -JournalRoot $Lease.JournalRoot -Event $event
        $active=Get-Content -LiteralPath $Lease.ActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
        $active.State='Free';$active.Outcome='DeterministicNoInferenceCompleted'
        $active.ProcessFixtureCompletionEventId=$event.EventId
        $active.LeaseReleasedAt=(Get-Date).ToUniversalTime().ToString('o')
        $active.UnresolvedBlocker='';$active.GenerationPermitted=$false;$active.GenerationPermitIssued=$false;$active.P6BRequired=$true
        $active.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
        Write-LocalAIHgcAtomicJson -Path $Lease.ActivePath -Value $active
        $readBack=Get-Content -LiteralPath $Lease.ActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
        if([string]$readBack.State -ne 'Free' -or [string]$readBack.ProcessFixtureCompletionEventId -ne [string]$event.EventId){throw 'HGC terminal journal readback failed.'}
        $Lease.Released=$true;$script:LocalAIHgcActiveLeases.Remove([string]$Lease.LeaseId)
        $Lease.Mutex.ReleaseMutex();$Lease.Mutex.Dispose();$Lease.Mutex=$null;$released=$true
        if($null -ne $Fixture.ObserverHandle){$Fixture.ObserverHandle.Dispose()}
        if($null -ne $TerminalEvidence.ObserverHandle){$TerminalEvidence.ObserverHandle.Dispose()}
        Close-LocalAIProcessBrokerConnection -Connection $Fixture.Connection
        return [pscustomobject]@{Status='DeterministicNoInferenceCompleted';LeaseReleased=$true;ProcessExecutionId=$Fixture.ProcessExecutionId;ProcessDispatchId=$Fixture.DispatchId;ResumeAuthorizationCommitCount=$auth;GenerationPermitted=$false;GenerationPermitIssued=$false;P6BRequired=$true}
    }catch{
        if(-not $released){
            $durable=$false
            try{
                $blocked=Get-Content -LiteralPath $Lease.ActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
                if([string]$blocked.LeaseId -eq [string]$Lease.LeaseId){
                    $blocked.State='BlockedUnresolved';$blocked.Outcome='OutcomeUnknown'
                    $blocked.UnresolvedBlocker='HGC process-fixture terminal journal commit failed; do not reuse this host lane.'
                    $blocked.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
                    Write-LocalAIHgcAtomicJson -Path $Lease.ActivePath -Value $blocked;$durable=$true
                }
            }catch{}
            if($durable){
                $Lease.Blocked=$true;$Lease.Released=$true;$script:LocalAIHgcActiveLeases.Remove([string]$Lease.LeaseId)
                try{$Lease.Mutex.ReleaseMutex()}catch{};try{$Lease.Mutex.Dispose()}catch{};$Lease.Mutex=$null
            }else{
                $Lease.Blocked=$true
                if(-not(Get-Variable -Name LocalAIHgcRetainedMutexes -Scope Script -ErrorAction SilentlyContinue)){$script:LocalAIHgcRetainedMutexes=New-Object System.Collections.ArrayList}
                [void]$script:LocalAIHgcRetainedMutexes.Add($Lease.Mutex)
            }
        }
        throw
    }
}
) { throw 'Broker ProcessStartedInJob record hash is invalid.' }
        if([int]$record.ProcessStartCount -ne 1 -or [int]$record.ProcessCreatedCount -ne 1 -or [int]$prepared.Payload.ProcessStartCount -ne 1 -or [int]$prepared.Payload.ProcessCreatedCount -ne 1){
            throw 'Broker did not prove exactly one ProcessFactory/CreateProcessW entry and one successful native return for this ProcessExecutionId.'
        }
        if([string]$record.EnvironmentIdentitySha256 -notmatch '^[0-9a-f]{64}
        if (-not [bool]$record.CreatedSuspended -or -not [bool]$record.JobMembershipVerified -or -not [bool]$record.KillOnJobClose -or [bool]$record.BreakawayEnabled) {
            throw 'Broker prepared process failed suspended creation-time Job containment requirements.'
        }
        if ([string]$record.OwnerSid -ne [string]$Lease.OwnerSid -or [int]$record.SessionId -ne [int]$connection.ClientIdentity.SessionId) {
            throw 'Broker child OwnerSid or SessionId differs from the authenticated HGC session.'
        }
        $expectedChildExe=[System.IO.Path]::GetFullPath((Join-Path $PSHOME 'powershell.exe'))
        $expectedChildHash=(Get-FileHash -LiteralPath $expectedChildExe -Algorithm SHA256).Hash.ToLowerInvariant()
        if(-not [string]::Equals([string]$record.ExecutablePath,$expectedChildExe,[StringComparison]::OrdinalIgnoreCase) -or [string]$record.ExecutableSha256 -ne $expectedChildHash){
            throw 'Broker child executable path/hash differs from the fixed no-inference fixture executable.'
        }
        if([int]$record.ParentBrokerPid -ne [int]$connection.BrokerPid -or [Int64]$record.ParentBrokerCreationFileTimeUtc -ne [Int64]$connection.BrokerIdentity.ProcessCreationFileTimeUtc){
            throw 'ProcessStartedInJob parent Broker identity differs from the authenticated live pipe server.'
        }
        if([string]$record.BrokerExecutablePath -ne [string]$connection.BrokerIdentity.ExecutablePath -or [string]$record.BrokerExecutableSha256 -ne [string]$connection.BrokerIdentity.ExecutableSha256){
            throw 'ProcessStartedInJob Broker executable identity differs from the authenticated live pipe server.'
        }
        if([UInt32]$record.JobLimitFlags -ne [UInt32]0x2000){throw 'Broker Job limit flags are not exactly KILL_ON_JOB_CLOSE with breakaway disabled.'}
        $computedRecordHash=Get-LocalAIProcessBrokerSha256 -Text (ConvertTo-LocalAIProcessBrokerCanonicalJson -Value $record)
        if($computedRecordHash -ne [string]$prepared.Payload.ProcessRecordSha256){throw 'Broker ProcessStartedInJob canonical record hash mismatch.'}
        if ([int]$prepared.Payload.ObserverAccessMask -ne 0x00101000) { throw 'Broker observer handle rights are not exactly SYNCHRONIZE | PROCESS_QUERY_LIMITED_INFORMATION.' }
        $observer=ConvertFrom-LocalAIProcessBrokerObserverHandle -HandleValue ([Int64]$prepared.Payload.ObserverHandleValue) -AccessMask ([int]$prepared.Payload.ObserverAccessMask)
        $observerIdentity=Get-LocalAIProcessBrokerObserverIdentity -ObserverHandle $observer
        foreach($field in @('ProcessId','ProcessCreationFileTimeUtc','OwnerSid','SessionId','ExecutablePath','ExecutableSha256')) {
            if ([string]$observerIdentity.$field -ne [string]$record.$field) { throw ('Exact transferred observer handle differs from ProcessStartedInJob: '+$field) }
        }

        # The record and exact observer handle are matched before HGC commits
        # the one-use authorization. No PID is reopened or searched.
        $processStartedEvent=[pscustomobject]@{
            SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=(Get-Date).ToUniversalTime().ToString('o')
            EventType='ProcessStartedInJobMatched';LeaseId=$Lease.LeaseId;RequestId=$Lease.RequestId
            AdmissionAttemptId=$Lease.AdmissionAttemptId;ProcessExecutionId=$executionId;WorkloadId=$workloadId
            AttemptId=$attemptId;MessageId=$prepareMessageId;BrokerInstanceId=$connection.BrokerInstanceId
            ProcessRecordSha256=[string]$prepared.Payload.ProcessRecordSha256;ProcessId=[int]$record.ProcessId
            ProcessCreationFileTimeUtc=[Int64]$record.ProcessCreationFileTimeUtc
            ObserverAccessMask=0x00101000;ObserverTransferred=$true
        }
        Add-LocalAIHgcJournalEvent -JournalRoot $Lease.JournalRoot -Event $processStartedEvent
        $active=Get-Content -LiteralPath $Lease.ActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
        $active.State='ProcessWorkloadInProgress'
        $active.ProcessLaunchIntentState='PreparedContainedWorkload'
        $active.ProcessStartedInJob=$record
        $active.ProcessRecordSha256=[string]$prepared.Payload.ProcessRecordSha256
        $active.ObserverTransferred=$true
        $active.ObserverAccessMask=0x00101000
        $active.ProcessStartedInJobEventId=$processStartedEvent.EventId
        $active.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
        Write-LocalAIHgcAtomicJson -Path $Lease.ActivePath -Value $active

        Invoke-LocalAIHgcBrokerTestLossBarrierInternal -Stage 2
        # Confirm the same Broker is still live after observer transfer and
        # before creating a one-use authorization. No PID reopen is involved.
        $pingId=[Guid]::NewGuid().ToString('N')
        Send-LocalAIProcessBrokerMessage -Connection $connection -MessageType Ping -MessageId $pingId -Payload ([pscustomobject]@{BrokerInstanceId=$connection.BrokerInstanceId;ProcessExecutionId=$executionId})
        $pong=Receive-LocalAIProcessBrokerMessage -Connection $connection -AllowedType @('Pong')
        if([string]$pong.Payload.BrokerInstanceId -ne [string]$connection.BrokerInstanceId){throw 'Broker liveness Pong belongs to another Broker instance.'}
        $dispatchId=[Guid]::NewGuid().ToString('N')
        $authEvent=[pscustomobject]@{
            SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=(Get-Date).ToUniversalTime().ToString('o')
            EventType='ResumeAuthorizationCommitted';LeaseId=$Lease.LeaseId;RequestId=$Lease.RequestId
            AdmissionAttemptId=$Lease.AdmissionAttemptId;PayloadSha256=$Lease.PayloadSha256
            DispatchId=$dispatchId;ProcessExecutionId=$executionId;WorkloadId=$workloadId;AttemptId=$attemptId
            MessageId=$prepareMessageId;ProcessStartedInJobSha256=[string]$prepared.Payload.ProcessRecordSha256
            ResumeAuthorizationCommitCount=1
        }
        Add-LocalAIHgcJournalEvent -JournalRoot $Lease.JournalRoot -Event $authEvent
        $active=Get-Content -LiteralPath $Lease.ActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
        $active.ResumeAuthorizationCommitted=$true
        $active.ResumeAuthorizationCommitCount=1
        $active.ProcessDispatchId=$dispatchId
        $active.ProcessLaunchIntentState='ResumeAuthorizationCommitted'
        $active.ResumeAuthorizationEventId=$authEvent.EventId
        $active.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
        Write-LocalAIHgcAtomicJson -Path $Lease.ActivePath -Value $active
        $verify=Get-Content -LiteralPath $Lease.ActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
        if ([int]$verify.ResumeAuthorizationCommitCount -ne 1 -or [string]$verify.ProcessDispatchId -ne $dispatchId -or [string]$verify.ResumeAuthorizationEventId -ne $authEvent.EventId) {
            throw 'HGC ResumeAuthorizationCommitted readback failed.'
        }
        Invoke-LocalAIHgcBrokerTestLossBarrierInternal -Stage 3
        $ackEvent=[pscustomobject]@{
            SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=(Get-Date).ToUniversalTime().ToString('o')
            EventType='ResumeBoundaryRecorded';LeaseId=$Lease.LeaseId;RequestId=$Lease.RequestId
            AdmissionAttemptId=$Lease.AdmissionAttemptId;DispatchId=$dispatchId
            ProcessExecutionId=$executionId;WorkloadId=$workloadId;AttemptId=$attemptId
            PrepareMessageId=$prepareMessageId;ResumeAuthorizationEventId=$authEvent.EventId
            ProcessRecordSha256=[string]$prepared.Payload.ProcessRecordSha256;ResumeAuthorizationCommitCount=1;Durable=$true
        }
        Add-LocalAIHgcJournalEvent -JournalRoot $Lease.JournalRoot -Event $ackEvent
        $ackJson=ConvertTo-LocalAIHgcCanonicalJson -Value $ackEvent
        $ackHash=Get-LocalAIHgcSha256Text -Text $ackJson
        $active=Get-Content -LiteralPath $Lease.ActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
        $active.ResumeBoundaryRecorded=$true
        $active.ResumeBoundaryRecordedEventId=$ackEvent.EventId
        $active.ResumeBoundaryRecordedSha256=$ackHash
        $active.ProcessLaunchIntentState='ResumeBoundaryRecorded'
        $active.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
        Write-LocalAIHgcAtomicJson -Path $Lease.ActivePath -Value $active
        Send-LocalAIProcessBrokerMessage -Connection $connection -MessageType ResumeBoundaryRecorded -MessageId ([Guid]::NewGuid().ToString('N')) -Payload ([pscustomobject]@{
            ProcessExecutionId=$executionId;WorkloadId=$workloadId;AttemptId=$attemptId
            PrepareMessageId=$prepareMessageId;DispatchId=$dispatchId
            ResumeAuthorizationCommitCount=1;Durable=$true
            ProcessRecordSha256=[string]$prepared.Payload.ProcessRecordSha256
            AcknowledgementSha256=$ackHash;ResumeBoundaryEventId=$ackEvent.EventId
        })
        $resume=Receive-LocalAIProcessBrokerMessage -Connection $connection -AllowedType @('ResumeResult')
        $resumePayload=$resume.Payload
        if ([string]$resumePayload.ProcessExecutionId -ne $executionId -or [string]$resumePayload.PrepareMessageId -ne $prepareMessageId -or [string]$resumePayload.DispatchId -ne $dispatchId) {
            throw 'Broker ResumeResult lineage does not match the one-use HGC authorization.'
        }
        $active=Get-Content -LiteralPath $Lease.ActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
        $active.BrokerResumeThreadApiEntryCount=[int]$resumePayload.BrokerResumeThreadApiEntryCount
        $active.BrokerResumeThreadApiReturnCount=[int]$resumePayload.BrokerResumeThreadApiReturnCount
        $active.ProcessResumedCount=[int]$resumePayload.ProcessResumedCount
        $active.PreviousSuspendCount=[int]$resumePayload.PreviousSuspendCount
        $active.BrokerResumeResultSha256=Get-LocalAIHgcSha256Text -Text (ConvertTo-LocalAIHgcCanonicalJson -Value $resumePayload)
        $active.ProcessLaunchIntentState=[string]$resumePayload.Status
        $active.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
        $resumeEvent=[pscustomobject]@{
            SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=(Get-Date).ToUniversalTime().ToString('o')
            EventType='BrokerResumeResultReconciled';LeaseId=$Lease.LeaseId;RequestId=$Lease.RequestId
            AdmissionAttemptId=$Lease.AdmissionAttemptId;DispatchId=$dispatchId;ProcessExecutionId=$executionId
            WorkloadId=$workloadId;AttemptId=$attemptId;PrepareMessageId=$prepareMessageId
            BrokerResumeThreadApiEntryCount=$active.BrokerResumeThreadApiEntryCount
            BrokerResumeThreadApiReturnCount=$active.BrokerResumeThreadApiReturnCount
            PreviousSuspendCount=$active.PreviousSuspendCount;ProcessResumedCount=$active.ProcessResumedCount
            BrokerResumeResultSha256=$active.BrokerResumeResultSha256
        }
        Add-LocalAIHgcJournalEvent -JournalRoot $Lease.JournalRoot -Event $resumeEvent
        Write-LocalAIHgcAtomicJson -Path $Lease.ActivePath -Value $active
        Invoke-LocalAIHgcBrokerTestLossBarrierInternal -Stage 6
        if ([int]$active.BrokerResumeThreadApiEntryCount -ne 1 -or [int]$active.BrokerResumeThreadApiReturnCount -ne 1 -or [int]$active.PreviousSuspendCount -ne 1 -or [int]$active.ProcessResumedCount -ne 1) {
            throw 'Broker did not prove exactly one native ResumeThread entry, return and actual unsuspension.'
        }
        return [pscustomobject]@{
            Status='ResumedContainedWorkload';Connection=$connection;ObserverHandle=$observer
            ProcessExecutionId=$executionId;WorkloadId=$workloadId;AttemptId=$attemptId
            PrepareMessageId=$prepareMessageId;DispatchId=$dispatchId
            ProcessRecord=$record;ProcessRecordSha256=[string]$prepared.Payload.ProcessRecordSha256
            ResumeResult=$resumePayload;FixtureId=$FixtureId
        }
    } catch {
        # Preserve an exact observer handle while this HGC process is alive.
        # It is never reconstructed by reopening the ProcessId.
        if($null -ne $observer){
            if(-not (Get-Variable -Name LocalAIHgcRetainedObserverHandles -Scope Script -ErrorAction SilentlyContinue)){$script:LocalAIHgcRetainedObserverHandles=@{}}
            $script:LocalAIHgcRetainedObserverHandles[$executionId]=$observer
            $observer=$null
        }
        try{
            if(Test-Path -LiteralPath $Lease.ActivePath -PathType Leaf){
                $unresolved=Get-Content -LiteralPath $Lease.ActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
                if([string]$unresolved.LeaseId -eq [string]$Lease.LeaseId -and [string]$unresolved.ProcessExecutionId -eq $executionId){
                    $unresolved.ProcessLaunchIntentState='OutcomeUnknown'
                    $unresolved.Outcome='OutcomeUnknown'
                    $unresolved.UnresolvedBlocker='ProcessBroker IPC was interrupted. Preserve the exact ProcessExecutionId and DispatchId; do not retry or release the HGC lane.'
                    $unresolved.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
                    $unknownEvent=[pscustomobject]@{
                        SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=(Get-Date).ToUniversalTime().ToString('o')
                        EventType='ProcessBrokerInteractionOutcomeUnknown';LeaseId=$Lease.LeaseId
                        ProcessExecutionId=$executionId;WorkloadId=$workloadId;AttemptId=$attemptId
                        PrepareMessageId=$prepareMessageId;ProcessDispatchId=$unresolved.ProcessDispatchId
                        ResumeAuthorizationCommitCount=$unresolved.ResumeAuthorizationCommitCount
                        ResumeBoundaryRecorded=[bool]$unresolved.ResumeBoundaryRecorded
                    }
                    Add-LocalAIHgcJournalEvent -JournalRoot $Lease.JournalRoot -Event $unknownEvent
                    $unresolved.LastProcessBrokerFailureEventId=$unknownEvent.EventId
                    Write-LocalAIHgcAtomicJson -Path $Lease.ActivePath -Value $unresolved
                }
            }
        }catch{}
        Close-LocalAIProcessBrokerConnection -Connection $connection
        # A failed IPC operation is never rewritten as NotSent or retried here.
        throw
    }
}
function Get-LocalAIHgcNoInferenceBrokerFixtureEvidenceInternal {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Lease,[Parameter(Mandatory=$true)]$Fixture)
    Assert-LocalAIHgcLeaseOwnerThread -Lease $Lease
    if($null -eq $Fixture.Connection -or [bool]$Fixture.Connection.Closed){throw 'Terminal reconciliation requires the same live authenticated Broker connection.'}
    $queryId=[Guid]::NewGuid().ToString('N')
    Send-LocalAIProcessBrokerMessage -Connection $Fixture.Connection -MessageType QueryWorkload -MessageId $queryId -Payload ([pscustomobject]@{
        ProcessExecutionId=$Fixture.ProcessExecutionId;PrepareMessageId=$Fixture.PrepareMessageId
    })
    $reply=Receive-LocalAIProcessBrokerMessage -Connection $Fixture.Connection -AllowedType @('WorkloadEvidence')
    $p=$reply.Payload
    foreach($pair in @(
        @('BrokerInstanceId',[string]$Fixture.BrokerInstanceId),
        @('ProcessExecutionId',[string]$Fixture.ProcessExecutionId),
        @('PrepareMessageId',[string]$Fixture.PrepareMessageId),
        @('ProcessRecordSha256',[string]$Fixture.ProcessRecordSha256)
    )){
        if([string]$p.($pair[0]) -ne [string]$pair[1]){throw ('Broker evidence lineage mismatch: '+$pair[0])}
    }
    $recordHash=Get-LocalAIProcessBrokerSha256 -Text (ConvertTo-LocalAIProcessBrokerCanonicalJson -Value $p.ProcessRecord)
    if($recordHash -ne [string]$Fixture.ProcessRecordSha256){throw 'Broker ProcessStartedInJob canonical record hash mismatch during terminal reconciliation.'}
    $observer=ConvertFrom-LocalAIProcessBrokerObserverHandle -HandleValue ([Int64]$p.ObserverHandleValue) -AccessMask ([int]$p.ObserverAccessMask)
    $identity=Get-LocalAIProcessBrokerObserverIdentity -ObserverHandle $observer
    foreach($field in @('ProcessId','ProcessCreationFileTimeUtc','OwnerSid','SessionId','ExecutablePath','ExecutableSha256')){
        if([string]$identity.$field -ne [string]$Fixture.ProcessRecord.$field){$observer.Dispose();throw ('Exact observer identity mismatch during terminal reconciliation: '+$field)}
    }
    if(-not [bool]$p.TerminalDurable -or $null -eq $p.Terminal -or [string]$p.TerminalSha256 -notmatch '^[0-9a-f]{64}$'){
        $observer.Dispose()
        return [pscustomobject]@{Status='BlockedUnresolved';TerminalDurable=$false;Reason='Broker has not durably reconciled child exit, Job emptiness and both output streams.'}
    }
    $terminalJson=ConvertTo-LocalAIHgcCanonicalJson -Value $p.Terminal
    if((Get-LocalAIHgcSha256Text -Text $terminalJson) -ne [string]$p.TerminalSha256){$observer.Dispose();throw 'Broker terminal evidence SHA-256 mismatch.'}
    foreach($streamName in @('Stdout','Stderr')){
        $streamEvidence=$p.Terminal.$streamName
        if(-not [bool]$streamEvidence.Durable -or [string]$streamEvidence.Sha256 -notmatch '^[0-9a-f]{64}$' -or -not(Test-Path -LiteralPath ([string]$streamEvidence.Path) -PathType Leaf)){
            $observer.Dispose();throw ('Broker '+$streamName+' output spool is absent or not durable.')
        }
        $actualHash=(Get-FileHash -LiteralPath ([string]$streamEvidence.Path) -Algorithm SHA256).Hash.ToLowerInvariant()
        if($actualHash -ne [string]$streamEvidence.Sha256){$observer.Dispose();throw ('Broker '+$streamName+' spool SHA-256 mismatch.')}
    }
    if(-not (Test-LocalAIProcessBrokerObserverExited -ObserverHandle $observer)){
        $observer.Dispose()
        return [pscustomobject]@{Status='BlockedUnresolved';TerminalDurable=$true;Reason='Broker terminal evidence conflicts with the exact restricted observer handle.'}
    }
    $exitCode=Get-LocalAIProcessBrokerObserverExitCode -ObserverHandle $observer
    if([UInt32]$exitCode -ne [UInt32]$p.Terminal.ExitCode -or [int]$p.Terminal.JobActiveProcessCount -ne 0 -or -not [bool]$p.Terminal.ProcessExited){
        $observer.Dispose();throw 'Exact observer wait/exit code conflicts with Broker terminal evidence or Job emptiness.'
    }
    $active=Get-Content -LiteralPath $Lease.ActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
    if([string]$active.State -ne 'ProcessWorkloadInProgress' -or [string]$active.ProcessExecutionId -ne [string]$Fixture.ProcessExecutionId -or [string]$active.ProcessRecordSha256 -ne [string]$Fixture.ProcessRecordSha256){
        $observer.Dispose();throw 'HGC active journal does not match the terminal ProcessExecutionId and ProcessStartedInJob record.'
    }
    $event=[pscustomobject]@{
        SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=(Get-Date).ToUniversalTime().ToString('o')
        EventType='ProcessFixtureTerminalEvidenceReconciled';LeaseId=$Lease.LeaseId;RequestId=$Lease.RequestId
        AdmissionAttemptId=$Lease.AdmissionAttemptId;ProcessExecutionId=$Fixture.ProcessExecutionId
        WorkloadId=$Fixture.WorkloadId;AttemptId=$Fixture.AttemptId;PrepareMessageId=$Fixture.PrepareMessageId
        ProcessDispatchId=$Fixture.DispatchId;BrokerInstanceId=$Fixture.BrokerInstanceId
        BrokerTerminalSha256=$p.TerminalSha256;ProcessExitCode=[UInt32]$exitCode
        JobActiveProcessCount=0;StdoutSha256=$p.Terminal.Stdout.Sha256;StderrSha256=$p.Terminal.Stderr.Sha256
        BrokerResumeThreadApiEntryCount=[int]$p.ResumeThreadApiEntryCount
        BrokerResumeThreadApiReturnCount=[int]$p.ResumeThreadApiReturnCount
        ProcessResumedCount=[int]$p.ProcessResumedCount
        HttpGenerationDispatchCount=0;HttpRequestBytesCommittedCount=0
        GenerationPermitted=$false;GenerationPermitIssued=$false;P6BRequired=$true
    }
    Add-LocalAIHgcJournalEvent -JournalRoot $Lease.JournalRoot -Event $event
    $active.ProcessTerminalEvidence=$p.Terminal
    $active.ProcessTerminalEvidenceSha256=[string]$p.TerminalSha256
    $active.ProcessTerminalEvidenceEventId=$event.EventId
    $active.ProcessChildExited=$true
    $active.ProcessExitCode=[UInt32]$exitCode
    $active.ProcessSpoolEvidence=@{Stdout=$p.Terminal.Stdout;Stderr=$p.Terminal.Stderr}
    $active.BrokerResumeThreadApiEntryCount=[int]$p.ResumeThreadApiEntryCount
    $active.BrokerResumeThreadApiReturnCount=[int]$p.ResumeThreadApiReturnCount
    $active.ProcessResumedCount=[int]$p.ProcessResumedCount
    $active.ProcessLaunchIntentState='TerminalEvidenceReconciled'
    $active.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
    Write-LocalAIHgcAtomicJson -Path $Lease.ActivePath -Value $active
    return [pscustomobject]@{
        Status='TerminalEvidenceReconciled';Terminal=$p.Terminal;TerminalSha256=$p.TerminalSha256
        ExitCode=[UInt32]$exitCode;ObserverHandle=$observer;BrokerEvidence=$p
    }
}

function Connect-LocalAIHgcProcessBrokerRecoveryInternal {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$WorkspaceRoot,
        [Parameter(Mandatory=$true)][string]$ExpectedBrokerInstanceId,
        [Parameter(Mandatory=$true)][string]$ProcessExecutionId,
        [Parameter(Mandatory=$true)][string]$PrepareMessageId,
        [Parameter(Mandatory=$true)][string]$ProcessRecordSha256
    )
    $mutex=$null;$ownsMutex=$false;$connection=$null;$observer=$null
    $journal=$null;$journalRoot=''
    try{
        if(-not(Get-Command -Name Connect-LocalAIProcessBroker -ErrorAction SilentlyContinue)){
            $clientPath=Join-Path $script:LocalAIHgcSourceRoot 'ProcessBrokerClient.ps1'
            if(-not(Test-Path -LiteralPath $clientPath -PathType Leaf)){throw 'Fixed ProcessBroker client is unavailable.'}
            . $clientPath
        }
        $context=Get-LocalAIHgcEnrollmentTrust -WorkspaceRoot $WorkspaceRoot
        $current=$context.Identity
        if([string]$context.OwnerSid -ne [string]$current.OwnerSid){throw 'Restarted HGC token OwnerSid does not match enrollment OwnerSid.'}
        $journalRoot=Get-LocalAIHgcJournalRoot -ProvisioningPrincipalSid $context.ProvisioningPrincipalSid
        $mutex=Open-LocalAIHgcVerifiedMutex -EnrollmentContext $context
        try{$ownsMutex=$mutex.WaitOne(0)}catch [System.Threading.AbandonedMutexException]{$ownsMutex=$true}
        if(-not$ownsMutex){throw 'Restarted HGC cannot reacquire the host-wide mutex; reconciliation remains blocked.'}
        $journal=Read-LocalAIHgcJournal -JournalRoot $journalRoot
        $active=$journal.Active
        if([string]$active.State -ne 'ProcessWorkloadInProgress' -or [string]$active.ProcessExecutionId -ne $ProcessExecutionId -or [string]$active.ProcessPrepareMessageId -ne $PrepareMessageId -or [string]$active.ProcessRecordSha256 -ne $ProcessRecordSha256){
            throw 'Restart reconciliation does not match durable ProcessExecutionId, PrepareMessageId and ProcessStartedInJob hash.'
        }
        if([string]$active.BrokerInstanceId -ne $ExpectedBrokerInstanceId -or [int]$active.ResumeAuthorizationCommitCount -notin @(0,1)){
            throw 'Restart reconciliation is not bound to the same live Broker instance or valid authorization count.'
        }
        if([string]$active.HostId -ne [string]$current.HostId -or [string]$active.OwnerSid -ne [string]$current.OwnerSid -or [int]$active.SessionId -ne [int]$current.SessionId){
            throw 'Restarted HGC host, OwnerSid or SessionId differs from the durable process workload.'
        }
        if([int]$active.HttpGenerationDispatchCount -ne 0 -or [int]$active.HttpRequestBytesCommittedCount -ne 0 -or -not [string]::IsNullOrWhiteSpace([string]$active.DispatchId)){
            throw 'ProcessBroker recovery found an HTTP generation dispatch. Fail closed.'
        }
        $connection=Connect-LocalAIProcessBroker -ExpectedBrokerInstanceId $ExpectedBrokerInstanceId
        if([int]$active.BrokerPid -ne [int]$connection.BrokerPid -or [Int64]$active.BrokerCreationFileTimeUtc -ne [Int64]$connection.BrokerIdentity.ProcessCreationFileTimeUtc){
            throw 'Authenticated Broker PID/creation FILETIME differs from durable same-instance Broker identity.'
        }
        $queryId=[Guid]::NewGuid().ToString('N')
        Send-LocalAIProcessBrokerMessage -Connection $connection -MessageType QueryWorkload -MessageId $queryId -Payload ([pscustomobject]@{
            ProcessExecutionId=$ProcessExecutionId;PrepareMessageId=$PrepareMessageId
        })
        $reply=Receive-LocalAIProcessBrokerMessage -Connection $connection -AllowedType @('WorkloadEvidence')
        $p=$reply.Payload
        if([string]$p.BrokerInstanceId -ne $ExpectedBrokerInstanceId -or [string]$p.ProcessExecutionId -ne $ProcessExecutionId -or [string]$p.PrepareMessageId -ne $PrepareMessageId -or [string]$p.ProcessRecordSha256 -ne $ProcessRecordSha256){
            throw 'Reattached Broker evidence differs from exact pre-loss HGC lineage.'
        }
        $recordHash=Get-LocalAIProcessBrokerSha256 -Text (ConvertTo-LocalAIProcessBrokerCanonicalJson -Value $p.ProcessRecord)
        if($recordHash -ne $ProcessRecordSha256){throw 'Reattached Broker ProcessStartedInJob canonical SHA-256 mismatch.'}
        foreach($pair in @(
            @('ParentBrokerPid',[int]$connection.BrokerPid),
            @('ParentBrokerCreationFileTimeUtc',[Int64]$connection.BrokerIdentity.ProcessCreationFileTimeUtc),
            @('BrokerExecutablePath',[string]$connection.BrokerIdentity.ExecutablePath),
            @('BrokerExecutableSha256',[string]$connection.BrokerIdentity.ExecutableSha256),
            @('OwnerSid',[string]$current.OwnerSid),
            @('SessionId',[int]$current.SessionId)
        )){
            if([string]$p.ProcessRecord.($pair[0]) -ne [string]$pair[1]){throw ('Reattached ProcessStartedInJob identity mismatch: '+$pair[0])}
        }
        if([int]$active.ResumeAuthorizationCommitCount -eq 0 -and ([bool]$p.ResumeAuthorizationValidated -or [bool]$p.ResumeCalled -or [int]$p.ResumeThreadApiEntryCount -ne 0)){
            throw 'Broker reports resume activity without the HGC durable authorization commit.'
        }
        if([int]$p.ResumeThreadApiEntryCount -gt 1 -or [int]$p.ResumeThreadApiReturnCount -gt 1 -or [int]$p.ProcessResumedCount -gt 1){
            throw 'Broker reported more than one native ResumeThread attempt or actual resumption.'
        }
        $observer=ConvertFrom-LocalAIProcessBrokerObserverHandle -HandleValue ([Int64]$p.ObserverHandleValue) -AccessMask ([int]$p.ObserverAccessMask)
        $identity=Get-LocalAIProcessBrokerObserverIdentity -ObserverHandle $observer
        foreach($field in @('ProcessId','ProcessCreationFileTimeUtc','OwnerSid','SessionId','ExecutablePath','ExecutableSha256')){
            if([string]$identity.$field -ne [string]$p.ProcessRecord.$field){throw ('Fresh restricted observer identity mismatch after HGC restart: '+$field)}
        }
        $recoveryEvent=[pscustomobject]@{
            SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=(Get-Date).ToUniversalTime().ToString('o')
            EventType='ProcessBrokerHgcRecoveryReattached';LeaseId=$active.LeaseId;RequestId=$active.RequestId
            AdmissionAttemptId=$active.AdmissionAttemptId;ProcessExecutionId=$ProcessExecutionId;WorkloadId=$active.WorkloadId
            AttemptId=$active.ProcessAttemptId;PrepareMessageId=$PrepareMessageId;BrokerInstanceId=$ExpectedBrokerInstanceId
            BrokerPid=$connection.BrokerPid;BrokerCreationFileTimeUtc=$connection.BrokerIdentity.ProcessCreationFileTimeUtc
            ReattachedHgcPid=$current.ProcessId;ReattachedHgcCreationFileTimeUtc=$current.ProcessCreationFileTimeUtc
            ResumeAuthorizationValidated=[bool]$p.ResumeAuthorizationValidated;ResumeCalled=[bool]$p.ResumeCalled
            BrokerResumeThreadApiEntryCount=[int]$p.ResumeThreadApiEntryCount
            BrokerResumeThreadApiReturnCount=[int]$p.ResumeThreadApiReturnCount;ProcessResumedCount=[int]$p.ProcessResumedCount
            ObserverAccessMask=0x00101000;FreshObserverTransferred=$true
        }
        Add-LocalAIHgcJournalEvent -JournalRoot $journalRoot -Event $recoveryEvent
        $active.OwnerPid=[int]$current.ProcessId;$active.ProcessCreationFileTimeUtc=[Int64]$current.ProcessCreationFileTimeUtc
        $active.SessionId=[int]$current.SessionId;$active.ManagedThreadId=[int]$current.ManagedThreadId
        $active.RecoveryState='SameLiveBrokerReattached';$active.LastHgcRecoveryEventId=$recoveryEvent.EventId
        $active.BrokerResumeThreadApiEntryCount=[int]$p.ResumeThreadApiEntryCount
        $active.BrokerResumeThreadApiReturnCount=[int]$p.ResumeThreadApiReturnCount
        $active.ProcessResumedCount=[int]$p.ProcessResumedCount
        $active.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
        Write-LocalAIHgcAtomicJson -Path $journal.ActivePath -Value $active
        $lease=[pscustomobject]@{
            LeaseId=[string]$active.LeaseId;RequestId=[string]$active.RequestId;AdmissionAttemptId=[string]$active.AdmissionAttemptId
            PayloadSha256=[string]$active.PayloadSha256;Origin=$active.Origin;WorkspaceRoot=[string]$active.WorkspaceRoot
            JournalRoot=$journalRoot;ActivePath=$journal.ActivePath;Mutex=$mutex
            OwnerThreadId=[int]$current.ManagedThreadId;OwnerPid=[int]$current.ProcessId;OwnerSid=[string]$current.OwnerSid
            DispatchId='';Released=$false;RecoveryAttached=$true;Blocked=$false
        }
        $script:LocalAIHgcActiveLeases[[string]$lease.LeaseId]=$lease
        $mutex=$null;$ownsMutex=$false
        $fixture=[pscustomobject]@{
            Connection=$connection;ObserverHandle=$observer;BrokerInstanceId=$ExpectedBrokerInstanceId
            ProcessExecutionId=$ProcessExecutionId;WorkloadId=[string]$active.WorkloadId
            AttemptId=[string]$active.ProcessAttemptId;PrepareMessageId=$PrepareMessageId
            DispatchId=[string]$active.ProcessDispatchId;ProcessRecord=$p.ProcessRecord
            ProcessRecordSha256=$ProcessRecordSha256
        }
        return [pscustomobject]@{Status='ReattachedToSameLiveBroker';Lease=$lease;Fixture=$fixture;WorkloadEvidence=$p;NoPidReopen=$true;NoProcessScan=$true}
    }catch{
        if($null -ne $observer){try{$observer.Dispose()}catch{}}
        if($null -ne $connection){Close-LocalAIProcessBrokerConnection -Connection $connection}
        if($ownsMutex -and $null -ne $mutex){
            $blockerDurable=$false
            try{
                if($null -ne $journal -and $null -ne $journal.Active -and [string]$journal.Active.State -eq 'ProcessWorkloadInProgress'){
                    $blocked=$journal.Active
                    $blocked.State='BlockedUnresolved';$blocked.Outcome='OutcomeUnknown'
                    $blocked.UnresolvedBlocker='HGC restart could not authenticate and reattach to the exact same live Broker instance. PID reopen and process scan are forbidden.'
                    $blocked.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
                    $event=[pscustomobject]@{
                        SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=(Get-Date).ToUniversalTime().ToString('o')
                        EventType='ProcessBrokerHgcRecoveryBlocked';ProcessExecutionId=$ProcessExecutionId
                        PrepareMessageId=$PrepareMessageId;ExpectedBrokerInstanceId=$ExpectedBrokerInstanceId
                        Reason=$blocked.UnresolvedBlocker
                    }
                    Add-LocalAIHgcJournalEvent -JournalRoot $journalRoot -Event $event
                    Write-LocalAIHgcAtomicJson -Path $journal.ActivePath -Value $blocked
                    $blockerDurable=$true
                }
            }catch{}
            if($blockerDurable){try{$mutex.ReleaseMutex();$ownsMutex=$false}catch{}}
            else{
                if(-not(Get-Variable -Name LocalAIHgcRetainedMutexes -Scope Script -ErrorAction SilentlyContinue)){$script:LocalAIHgcRetainedMutexes=New-Object System.Collections.ArrayList}
                [void]$script:LocalAIHgcRetainedMutexes.Add($mutex)
                $mutex=$null;$ownsMutex=$false
            }
        }
        if($null -ne $mutex){try{$mutex.Dispose()}catch{}}
        throw
    }
}

function Close-LocalAIHgcNoInferenceBrokerFixtureInternal {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Fixture,[Parameter(Mandatory=$true)]$TerminalEvidence)
    if([string]$TerminalEvidence.Status -ne 'TerminalEvidenceReconciled'){throw 'Cannot close the fixture while terminal evidence remains unresolved.'}
    if($null -ne $Fixture.ObserverHandle){$Fixture.ObserverHandle.Dispose()}
    if($null -ne $TerminalEvidence.ObserverHandle){$TerminalEvidence.ObserverHandle.Dispose()}
    Close-LocalAIProcessBrokerConnection -Connection $Fixture.Connection
    return [pscustomobject]@{Status='TerminalEvidenceReconciled';ProcessExecutionId=$Fixture.ProcessExecutionId;ProcessDispatchId=$Fixture.DispatchId;NoGenerationPermit=$true;P6BRequired=$true}
}

function Complete-LocalAIHgcNoInferenceBrokerFixtureLeaseInternal {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Lease,[Parameter(Mandatory=$true)]$Fixture,[Parameter(Mandatory=$true)]$TerminalEvidence)
    Assert-LocalAIHgcLeaseOwnerThread -Lease $Lease
    if([string]$TerminalEvidence.Status -ne 'TerminalEvidenceReconciled'){throw 'Cannot release HGC while child, Job or output evidence remains unresolved.'}
    $active=Get-Content -LiteralPath $Lease.ActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
    if([string]$active.LeaseId -ne [string]$Lease.LeaseId -or [string]$active.State -ne 'ProcessWorkloadInProgress'){throw 'HGC active journal does not match this process workload.'}
    if([int]$active.HttpGenerationDispatchCount -ne 0 -or [int]$active.HttpRequestBytesCommittedCount -ne 0 -or -not [string]::IsNullOrWhiteSpace([string]$active.DispatchId)){throw 'Process fixture completion cannot follow or conflate HTTP generation dispatch.'}
    $auth=[int]$active.ResumeAuthorizationCommitCount
    $entries=[int]$active.BrokerResumeThreadApiEntryCount
    $returns=[int]$active.BrokerResumeThreadApiReturnCount
    $resumed=[int]$active.ProcessResumedCount
    $previous=[int]$active.PreviousSuspendCount
    if($auth -eq 0){
        if($entries -ne 0 -or $returns -ne 0 -or $resumed -ne 0 -or $previous -ne 0){throw 'HGC has resume activity without a committed one-use authorization.'}
    }elseif($auth -eq 1){
        if($entries -ne 1 -or $returns -ne 1 -or $resumed -ne 1 -or $previous -ne 1){throw 'HGC cannot release without exactly one returned native ResumeThread and actual resumption.'}
    }else{throw 'HGC resume authorization commit count is outside the zero-or-one contract.'}
    if([string]$active.ProcessTerminalEvidenceSha256 -ne [string]$TerminalEvidence.TerminalSha256 -or -not [bool]$active.ProcessChildExited -or [int]$TerminalEvidence.Terminal.JobActiveProcessCount -ne 0){
        throw 'Terminal evidence is not durably matched to exact process exit and Job emptiness.'
    }
    $released=$false
    try{
        $event=[pscustomobject]@{
            SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=(Get-Date).ToUniversalTime().ToString('o')
            EventType='DeterministicNoInferenceProcessFixtureCompleted';LeaseId=$Lease.LeaseId
            RequestId=$Lease.RequestId;AdmissionAttemptId=$Lease.AdmissionAttemptId;ProcessExecutionId=$Fixture.ProcessExecutionId
            WorkloadId=$Fixture.WorkloadId;AttemptId=$Fixture.AttemptId;PrepareMessageId=$Fixture.PrepareMessageId
            ProcessDispatchId=$Fixture.DispatchId;ResumeAuthorizationCommitCount=$auth
            BrokerResumeThreadApiEntryCount=$entries;BrokerResumeThreadApiReturnCount=$returns
            ProcessResumedCount=$resumed;TerminalEvidenceSha256=$TerminalEvidence.TerminalSha256
            ExitCode=[UInt32]$TerminalEvidence.ExitCode;StdoutSha256=$TerminalEvidence.Terminal.Stdout.Sha256
            StderrSha256=$TerminalEvidence.Terminal.Stderr.Sha256;HttpGenerationDispatchCount=0;HttpRequestBytesCommittedCount=0
            GenerationPermitted=$false;GenerationPermitIssued=$false;P6BRequired=$true
        }
        Add-LocalAIHgcJournalEvent -JournalRoot $Lease.JournalRoot -Event $event
        $active=Get-Content -LiteralPath $Lease.ActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
        $active.State='Free';$active.Outcome='DeterministicNoInferenceCompleted'
        $active.ProcessFixtureCompletionEventId=$event.EventId
        $active.LeaseReleasedAt=(Get-Date).ToUniversalTime().ToString('o')
        $active.UnresolvedBlocker='';$active.GenerationPermitted=$false;$active.GenerationPermitIssued=$false;$active.P6BRequired=$true
        $active.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
        Write-LocalAIHgcAtomicJson -Path $Lease.ActivePath -Value $active
        $readBack=Get-Content -LiteralPath $Lease.ActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
        if([string]$readBack.State -ne 'Free' -or [string]$readBack.ProcessFixtureCompletionEventId -ne [string]$event.EventId){throw 'HGC terminal journal readback failed.'}
        $Lease.Released=$true;$script:LocalAIHgcActiveLeases.Remove([string]$Lease.LeaseId)
        $Lease.Mutex.ReleaseMutex();$Lease.Mutex.Dispose();$Lease.Mutex=$null;$released=$true
        if($null -ne $Fixture.ObserverHandle){$Fixture.ObserverHandle.Dispose()}
        if($null -ne $TerminalEvidence.ObserverHandle){$TerminalEvidence.ObserverHandle.Dispose()}
        Close-LocalAIProcessBrokerConnection -Connection $Fixture.Connection
        return [pscustomobject]@{Status='DeterministicNoInferenceCompleted';LeaseReleased=$true;ProcessExecutionId=$Fixture.ProcessExecutionId;ProcessDispatchId=$Fixture.DispatchId;ResumeAuthorizationCommitCount=$auth;GenerationPermitted=$false;GenerationPermitIssued=$false;P6BRequired=$true}
    }catch{
        if(-not $released){
            $durable=$false
            try{
                $blocked=Get-Content -LiteralPath $Lease.ActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
                if([string]$blocked.LeaseId -eq [string]$Lease.LeaseId){
                    $blocked.State='BlockedUnresolved';$blocked.Outcome='OutcomeUnknown'
                    $blocked.UnresolvedBlocker='HGC process-fixture terminal journal commit failed; do not reuse this host lane.'
                    $blocked.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
                    Write-LocalAIHgcAtomicJson -Path $Lease.ActivePath -Value $blocked;$durable=$true
                }
            }catch{}
            if($durable){
                $Lease.Blocked=$true;$Lease.Released=$true;$script:LocalAIHgcActiveLeases.Remove([string]$Lease.LeaseId)
                try{$Lease.Mutex.ReleaseMutex()}catch{};try{$Lease.Mutex.Dispose()}catch{};$Lease.Mutex=$null
            }else{
                $Lease.Blocked=$true
                if(-not(Get-Variable -Name LocalAIHgcRetainedMutexes -Scope Script -ErrorAction SilentlyContinue)){$script:LocalAIHgcRetainedMutexes=New-Object System.Collections.ArrayList}
                [void]$script:LocalAIHgcRetainedMutexes.Add($Lease.Mutex)
            }
        }
        throw
    }
}
){throw 'Broker sanitized child environment identity hash is missing or invalid.'}
        if (-not [bool]$record.CreatedSuspended -or -not [bool]$record.JobMembershipVerified -or -not [bool]$record.KillOnJobClose -or [bool]$record.BreakawayEnabled) {
            throw 'Broker prepared process failed suspended creation-time Job containment requirements.'
        }
        if ([string]$record.OwnerSid -ne [string]$Lease.OwnerSid -or [int]$record.SessionId -ne [int]$connection.ClientIdentity.SessionId) {
            throw 'Broker child OwnerSid or SessionId differs from the authenticated HGC session.'
        }
        $expectedChildExe=[System.IO.Path]::GetFullPath((Join-Path $PSHOME 'powershell.exe'))
        $expectedChildHash=(Get-FileHash -LiteralPath $expectedChildExe -Algorithm SHA256).Hash.ToLowerInvariant()
        if(-not [string]::Equals([string]$record.ExecutablePath,$expectedChildExe,[StringComparison]::OrdinalIgnoreCase) -or [string]$record.ExecutableSha256 -ne $expectedChildHash){
            throw 'Broker child executable path/hash differs from the fixed no-inference fixture executable.'
        }
        if([int]$record.ParentBrokerPid -ne [int]$connection.BrokerPid -or [Int64]$record.ParentBrokerCreationFileTimeUtc -ne [Int64]$connection.BrokerIdentity.ProcessCreationFileTimeUtc){
            throw 'ProcessStartedInJob parent Broker identity differs from the authenticated live pipe server.'
        }
        if([string]$record.BrokerExecutablePath -ne [string]$connection.BrokerIdentity.ExecutablePath -or [string]$record.BrokerExecutableSha256 -ne [string]$connection.BrokerIdentity.ExecutableSha256){
            throw 'ProcessStartedInJob Broker executable identity differs from the authenticated live pipe server.'
        }
        if([UInt32]$record.JobLimitFlags -ne [UInt32]0x2000){throw 'Broker Job limit flags are not exactly KILL_ON_JOB_CLOSE with breakaway disabled.'}
        $computedRecordHash=Get-LocalAIProcessBrokerSha256 -Text (ConvertTo-LocalAIProcessBrokerCanonicalJson -Value $record)
        if($computedRecordHash -ne [string]$prepared.Payload.ProcessRecordSha256){throw 'Broker ProcessStartedInJob canonical record hash mismatch.'}
        if ([int]$prepared.Payload.ObserverAccessMask -ne 0x00101000) { throw 'Broker observer handle rights are not exactly SYNCHRONIZE | PROCESS_QUERY_LIMITED_INFORMATION.' }
        $observer=ConvertFrom-LocalAIProcessBrokerObserverHandle -HandleValue ([Int64]$prepared.Payload.ObserverHandleValue) -AccessMask ([int]$prepared.Payload.ObserverAccessMask)
        $observerIdentity=Get-LocalAIProcessBrokerObserverIdentity -ObserverHandle $observer
        foreach($field in @('ProcessId','ProcessCreationFileTimeUtc','OwnerSid','SessionId','ExecutablePath','ExecutableSha256')) {
            if ([string]$observerIdentity.$field -ne [string]$record.$field) { throw ('Exact transferred observer handle differs from ProcessStartedInJob: '+$field) }
        }

        # The record and exact observer handle are matched before HGC commits
        # the one-use authorization. No PID is reopened or searched.
        $processStartedEvent=[pscustomobject]@{
            SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=(Get-Date).ToUniversalTime().ToString('o')
            EventType='ProcessStartedInJobMatched';LeaseId=$Lease.LeaseId;RequestId=$Lease.RequestId
            AdmissionAttemptId=$Lease.AdmissionAttemptId;ProcessExecutionId=$executionId;WorkloadId=$workloadId
            AttemptId=$attemptId;MessageId=$prepareMessageId;BrokerInstanceId=$connection.BrokerInstanceId
            ProcessRecordSha256=[string]$prepared.Payload.ProcessRecordSha256;ProcessId=[int]$record.ProcessId
            ProcessCreationFileTimeUtc=[Int64]$record.ProcessCreationFileTimeUtc
            ObserverAccessMask=0x00101000;ObserverTransferred=$true
        }
        Add-LocalAIHgcJournalEvent -JournalRoot $Lease.JournalRoot -Event $processStartedEvent
        $active=Get-Content -LiteralPath $Lease.ActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
        $active.State='ProcessWorkloadInProgress'
        $active.ProcessLaunchIntentState='PreparedContainedWorkload'
        $active.ProcessStartedInJob=$record
        $active.ProcessRecordSha256=[string]$prepared.Payload.ProcessRecordSha256
        $active.ObserverTransferred=$true
        $active.ObserverAccessMask=0x00101000
        $active.ProcessStartedInJobEventId=$processStartedEvent.EventId
        $active.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
        Write-LocalAIHgcAtomicJson -Path $Lease.ActivePath -Value $active

        Invoke-LocalAIHgcBrokerTestLossBarrierInternal -Stage 2
        # Confirm the same Broker is still live after observer transfer and
        # before creating a one-use authorization. No PID reopen is involved.
        $pingId=[Guid]::NewGuid().ToString('N')
        Send-LocalAIProcessBrokerMessage -Connection $connection -MessageType Ping -MessageId $pingId -Payload ([pscustomobject]@{BrokerInstanceId=$connection.BrokerInstanceId;ProcessExecutionId=$executionId})
        $pong=Receive-LocalAIProcessBrokerMessage -Connection $connection -AllowedType @('Pong')
        if([string]$pong.Payload.BrokerInstanceId -ne [string]$connection.BrokerInstanceId){throw 'Broker liveness Pong belongs to another Broker instance.'}
        $dispatchId=[Guid]::NewGuid().ToString('N')
        $authEvent=[pscustomobject]@{
            SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=(Get-Date).ToUniversalTime().ToString('o')
            EventType='ResumeAuthorizationCommitted';LeaseId=$Lease.LeaseId;RequestId=$Lease.RequestId
            AdmissionAttemptId=$Lease.AdmissionAttemptId;PayloadSha256=$Lease.PayloadSha256
            DispatchId=$dispatchId;ProcessExecutionId=$executionId;WorkloadId=$workloadId;AttemptId=$attemptId
            MessageId=$prepareMessageId;ProcessStartedInJobSha256=[string]$prepared.Payload.ProcessRecordSha256
            ResumeAuthorizationCommitCount=1
        }
        Add-LocalAIHgcJournalEvent -JournalRoot $Lease.JournalRoot -Event $authEvent
        $active=Get-Content -LiteralPath $Lease.ActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
        $active.ResumeAuthorizationCommitted=$true
        $active.ResumeAuthorizationCommitCount=1
        $active.ProcessDispatchId=$dispatchId
        $active.ProcessLaunchIntentState='ResumeAuthorizationCommitted'
        $active.ResumeAuthorizationEventId=$authEvent.EventId
        $active.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
        Write-LocalAIHgcAtomicJson -Path $Lease.ActivePath -Value $active
        $verify=Get-Content -LiteralPath $Lease.ActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
        if ([int]$verify.ResumeAuthorizationCommitCount -ne 1 -or [string]$verify.ProcessDispatchId -ne $dispatchId -or [string]$verify.ResumeAuthorizationEventId -ne $authEvent.EventId) {
            throw 'HGC ResumeAuthorizationCommitted readback failed.'
        }
        Invoke-LocalAIHgcBrokerTestLossBarrierInternal -Stage 3
        $ackEvent=[pscustomobject]@{
            SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=(Get-Date).ToUniversalTime().ToString('o')
            EventType='ResumeBoundaryRecorded';LeaseId=$Lease.LeaseId;RequestId=$Lease.RequestId
            AdmissionAttemptId=$Lease.AdmissionAttemptId;DispatchId=$dispatchId
            ProcessExecutionId=$executionId;WorkloadId=$workloadId;AttemptId=$attemptId
            PrepareMessageId=$prepareMessageId;ResumeAuthorizationEventId=$authEvent.EventId
            ProcessRecordSha256=[string]$prepared.Payload.ProcessRecordSha256;ResumeAuthorizationCommitCount=1;Durable=$true
        }
        Add-LocalAIHgcJournalEvent -JournalRoot $Lease.JournalRoot -Event $ackEvent
        $ackJson=ConvertTo-LocalAIHgcCanonicalJson -Value $ackEvent
        $ackHash=Get-LocalAIHgcSha256Text -Text $ackJson
        $active=Get-Content -LiteralPath $Lease.ActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
        $active.ResumeBoundaryRecorded=$true
        $active.ResumeBoundaryRecordedEventId=$ackEvent.EventId
        $active.ResumeBoundaryRecordedSha256=$ackHash
        $active.ProcessLaunchIntentState='ResumeBoundaryRecorded'
        $active.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
        Write-LocalAIHgcAtomicJson -Path $Lease.ActivePath -Value $active
        Send-LocalAIProcessBrokerMessage -Connection $connection -MessageType ResumeBoundaryRecorded -MessageId ([Guid]::NewGuid().ToString('N')) -Payload ([pscustomobject]@{
            ProcessExecutionId=$executionId;WorkloadId=$workloadId;AttemptId=$attemptId
            PrepareMessageId=$prepareMessageId;DispatchId=$dispatchId
            ResumeAuthorizationCommitCount=1;Durable=$true
            ProcessRecordSha256=[string]$prepared.Payload.ProcessRecordSha256
            AcknowledgementSha256=$ackHash;ResumeBoundaryEventId=$ackEvent.EventId
        })
        $resume=Receive-LocalAIProcessBrokerMessage -Connection $connection -AllowedType @('ResumeResult')
        $resumePayload=$resume.Payload
        if ([string]$resumePayload.ProcessExecutionId -ne $executionId -or [string]$resumePayload.PrepareMessageId -ne $prepareMessageId -or [string]$resumePayload.DispatchId -ne $dispatchId) {
            throw 'Broker ResumeResult lineage does not match the one-use HGC authorization.'
        }
        $active=Get-Content -LiteralPath $Lease.ActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
        $active.BrokerResumeThreadApiEntryCount=[int]$resumePayload.BrokerResumeThreadApiEntryCount
        $active.BrokerResumeThreadApiReturnCount=[int]$resumePayload.BrokerResumeThreadApiReturnCount
        $active.ProcessResumedCount=[int]$resumePayload.ProcessResumedCount
        $active.PreviousSuspendCount=[int]$resumePayload.PreviousSuspendCount
        $active.BrokerResumeResultSha256=Get-LocalAIHgcSha256Text -Text (ConvertTo-LocalAIHgcCanonicalJson -Value $resumePayload)
        $active.ProcessLaunchIntentState=[string]$resumePayload.Status
        $active.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
        $resumeEvent=[pscustomobject]@{
            SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=(Get-Date).ToUniversalTime().ToString('o')
            EventType='BrokerResumeResultReconciled';LeaseId=$Lease.LeaseId;RequestId=$Lease.RequestId
            AdmissionAttemptId=$Lease.AdmissionAttemptId;DispatchId=$dispatchId;ProcessExecutionId=$executionId
            WorkloadId=$workloadId;AttemptId=$attemptId;PrepareMessageId=$prepareMessageId
            BrokerResumeThreadApiEntryCount=$active.BrokerResumeThreadApiEntryCount
            BrokerResumeThreadApiReturnCount=$active.BrokerResumeThreadApiReturnCount
            PreviousSuspendCount=$active.PreviousSuspendCount;ProcessResumedCount=$active.ProcessResumedCount
            BrokerResumeResultSha256=$active.BrokerResumeResultSha256
        }
        Add-LocalAIHgcJournalEvent -JournalRoot $Lease.JournalRoot -Event $resumeEvent
        Write-LocalAIHgcAtomicJson -Path $Lease.ActivePath -Value $active
        Invoke-LocalAIHgcBrokerTestLossBarrierInternal -Stage 6
        if ([int]$active.BrokerResumeThreadApiEntryCount -ne 1 -or [int]$active.BrokerResumeThreadApiReturnCount -ne 1 -or [int]$active.PreviousSuspendCount -ne 1 -or [int]$active.ProcessResumedCount -ne 1) {
            throw 'Broker did not prove exactly one native ResumeThread entry, return and actual unsuspension.'
        }
        return [pscustomobject]@{
            Status='ResumedContainedWorkload';Connection=$connection;ObserverHandle=$observer
            ProcessExecutionId=$executionId;WorkloadId=$workloadId;AttemptId=$attemptId
            PrepareMessageId=$prepareMessageId;DispatchId=$dispatchId
            ProcessRecord=$record;ProcessRecordSha256=[string]$prepared.Payload.ProcessRecordSha256
            ResumeResult=$resumePayload;FixtureId=$FixtureId
        }
    } catch {
        # Preserve an exact observer handle while this HGC process is alive.
        # It is never reconstructed by reopening the ProcessId.
        if($null -ne $observer){
            if(-not (Get-Variable -Name LocalAIHgcRetainedObserverHandles -Scope Script -ErrorAction SilentlyContinue)){$script:LocalAIHgcRetainedObserverHandles=@{}}
            $script:LocalAIHgcRetainedObserverHandles[$executionId]=$observer
            $observer=$null
        }
        try{
            if(Test-Path -LiteralPath $Lease.ActivePath -PathType Leaf){
                $unresolved=Get-Content -LiteralPath $Lease.ActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
                if([string]$unresolved.LeaseId -eq [string]$Lease.LeaseId -and [string]$unresolved.ProcessExecutionId -eq $executionId){
                    $unresolved.ProcessLaunchIntentState='OutcomeUnknown'
                    $unresolved.Outcome='OutcomeUnknown'
                    $unresolved.UnresolvedBlocker='ProcessBroker IPC was interrupted. Preserve the exact ProcessExecutionId and DispatchId; do not retry or release the HGC lane.'
                    $unresolved.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
                    $unknownEvent=[pscustomobject]@{
                        SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=(Get-Date).ToUniversalTime().ToString('o')
                        EventType='ProcessBrokerInteractionOutcomeUnknown';LeaseId=$Lease.LeaseId
                        ProcessExecutionId=$executionId;WorkloadId=$workloadId;AttemptId=$attemptId
                        PrepareMessageId=$prepareMessageId;ProcessDispatchId=$unresolved.ProcessDispatchId
                        ResumeAuthorizationCommitCount=$unresolved.ResumeAuthorizationCommitCount
                        ResumeBoundaryRecorded=[bool]$unresolved.ResumeBoundaryRecorded
                    }
                    Add-LocalAIHgcJournalEvent -JournalRoot $Lease.JournalRoot -Event $unknownEvent
                    $unresolved.LastProcessBrokerFailureEventId=$unknownEvent.EventId
                    Write-LocalAIHgcAtomicJson -Path $Lease.ActivePath -Value $unresolved
                }
            }
        }catch{}
        Close-LocalAIProcessBrokerConnection -Connection $connection
        # A failed IPC operation is never rewritten as NotSent or retried here.
        throw
    }
}
function Get-LocalAIHgcNoInferenceBrokerFixtureEvidenceInternal {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Lease,[Parameter(Mandatory=$true)]$Fixture)
    Assert-LocalAIHgcLeaseOwnerThread -Lease $Lease
    if($null -eq $Fixture.Connection -or [bool]$Fixture.Connection.Closed){throw 'Terminal reconciliation requires the same live authenticated Broker connection.'}
    $queryId=[Guid]::NewGuid().ToString('N')
    Send-LocalAIProcessBrokerMessage -Connection $Fixture.Connection -MessageType QueryWorkload -MessageId $queryId -Payload ([pscustomobject]@{
        ProcessExecutionId=$Fixture.ProcessExecutionId;PrepareMessageId=$Fixture.PrepareMessageId
    })
    $reply=Receive-LocalAIProcessBrokerMessage -Connection $Fixture.Connection -AllowedType @('WorkloadEvidence')
    $p=$reply.Payload
    foreach($pair in @(
        @('BrokerInstanceId',[string]$Fixture.BrokerInstanceId),
        @('ProcessExecutionId',[string]$Fixture.ProcessExecutionId),
        @('PrepareMessageId',[string]$Fixture.PrepareMessageId),
        @('ProcessRecordSha256',[string]$Fixture.ProcessRecordSha256)
    )){
        if([string]$p.($pair[0]) -ne [string]$pair[1]){throw ('Broker evidence lineage mismatch: '+$pair[0])}
    }
    $recordHash=Get-LocalAIProcessBrokerSha256 -Text (ConvertTo-LocalAIProcessBrokerCanonicalJson -Value $p.ProcessRecord)
    if($recordHash -ne [string]$Fixture.ProcessRecordSha256){throw 'Broker ProcessStartedInJob canonical record hash mismatch during terminal reconciliation.'}
    $observer=ConvertFrom-LocalAIProcessBrokerObserverHandle -HandleValue ([Int64]$p.ObserverHandleValue) -AccessMask ([int]$p.ObserverAccessMask)
    $identity=Get-LocalAIProcessBrokerObserverIdentity -ObserverHandle $observer
    foreach($field in @('ProcessId','ProcessCreationFileTimeUtc','OwnerSid','SessionId','ExecutablePath','ExecutableSha256')){
        if([string]$identity.$field -ne [string]$Fixture.ProcessRecord.$field){$observer.Dispose();throw ('Exact observer identity mismatch during terminal reconciliation: '+$field)}
    }
    if(-not [bool]$p.TerminalDurable -or $null -eq $p.Terminal -or [string]$p.TerminalSha256 -notmatch '^[0-9a-f]{64}$'){
        $observer.Dispose()
        return [pscustomobject]@{Status='BlockedUnresolved';TerminalDurable=$false;Reason='Broker has not durably reconciled child exit, Job emptiness and both output streams.'}
    }
    $terminalJson=ConvertTo-LocalAIHgcCanonicalJson -Value $p.Terminal
    if((Get-LocalAIHgcSha256Text -Text $terminalJson) -ne [string]$p.TerminalSha256){$observer.Dispose();throw 'Broker terminal evidence SHA-256 mismatch.'}
    foreach($streamName in @('Stdout','Stderr')){
        $streamEvidence=$p.Terminal.$streamName
        if(-not [bool]$streamEvidence.Durable -or [string]$streamEvidence.Sha256 -notmatch '^[0-9a-f]{64}$' -or -not(Test-Path -LiteralPath ([string]$streamEvidence.Path) -PathType Leaf)){
            $observer.Dispose();throw ('Broker '+$streamName+' output spool is absent or not durable.')
        }
        $actualHash=(Get-FileHash -LiteralPath ([string]$streamEvidence.Path) -Algorithm SHA256).Hash.ToLowerInvariant()
        if($actualHash -ne [string]$streamEvidence.Sha256){$observer.Dispose();throw ('Broker '+$streamName+' spool SHA-256 mismatch.')}
    }
    if(-not (Test-LocalAIProcessBrokerObserverExited -ObserverHandle $observer)){
        $observer.Dispose()
        return [pscustomobject]@{Status='BlockedUnresolved';TerminalDurable=$true;Reason='Broker terminal evidence conflicts with the exact restricted observer handle.'}
    }
    $exitCode=Get-LocalAIProcessBrokerObserverExitCode -ObserverHandle $observer
    if([UInt32]$exitCode -ne [UInt32]$p.Terminal.ExitCode -or [int]$p.Terminal.JobActiveProcessCount -ne 0 -or -not [bool]$p.Terminal.ProcessExited){
        $observer.Dispose();throw 'Exact observer wait/exit code conflicts with Broker terminal evidence or Job emptiness.'
    }
    $active=Get-Content -LiteralPath $Lease.ActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
    if([string]$active.State -ne 'ProcessWorkloadInProgress' -or [string]$active.ProcessExecutionId -ne [string]$Fixture.ProcessExecutionId -or [string]$active.ProcessRecordSha256 -ne [string]$Fixture.ProcessRecordSha256){
        $observer.Dispose();throw 'HGC active journal does not match the terminal ProcessExecutionId and ProcessStartedInJob record.'
    }
    $event=[pscustomobject]@{
        SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=(Get-Date).ToUniversalTime().ToString('o')
        EventType='ProcessFixtureTerminalEvidenceReconciled';LeaseId=$Lease.LeaseId;RequestId=$Lease.RequestId
        AdmissionAttemptId=$Lease.AdmissionAttemptId;ProcessExecutionId=$Fixture.ProcessExecutionId
        WorkloadId=$Fixture.WorkloadId;AttemptId=$Fixture.AttemptId;PrepareMessageId=$Fixture.PrepareMessageId
        ProcessDispatchId=$Fixture.DispatchId;BrokerInstanceId=$Fixture.BrokerInstanceId
        BrokerTerminalSha256=$p.TerminalSha256;ProcessExitCode=[UInt32]$exitCode
        JobActiveProcessCount=0;StdoutSha256=$p.Terminal.Stdout.Sha256;StderrSha256=$p.Terminal.Stderr.Sha256
        BrokerResumeThreadApiEntryCount=[int]$p.ResumeThreadApiEntryCount
        BrokerResumeThreadApiReturnCount=[int]$p.ResumeThreadApiReturnCount
        ProcessResumedCount=[int]$p.ProcessResumedCount
        HttpGenerationDispatchCount=0;HttpRequestBytesCommittedCount=0
        GenerationPermitted=$false;GenerationPermitIssued=$false;P6BRequired=$true
    }
    Add-LocalAIHgcJournalEvent -JournalRoot $Lease.JournalRoot -Event $event
    $active.ProcessTerminalEvidence=$p.Terminal
    $active.ProcessTerminalEvidenceSha256=[string]$p.TerminalSha256
    $active.ProcessTerminalEvidenceEventId=$event.EventId
    $active.ProcessChildExited=$true
    $active.ProcessExitCode=[UInt32]$exitCode
    $active.ProcessSpoolEvidence=@{Stdout=$p.Terminal.Stdout;Stderr=$p.Terminal.Stderr}
    $active.BrokerResumeThreadApiEntryCount=[int]$p.ResumeThreadApiEntryCount
    $active.BrokerResumeThreadApiReturnCount=[int]$p.ResumeThreadApiReturnCount
    $active.ProcessResumedCount=[int]$p.ProcessResumedCount
    $active.ProcessLaunchIntentState='TerminalEvidenceReconciled'
    $active.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
    Write-LocalAIHgcAtomicJson -Path $Lease.ActivePath -Value $active
    return [pscustomobject]@{
        Status='TerminalEvidenceReconciled';Terminal=$p.Terminal;TerminalSha256=$p.TerminalSha256
        ExitCode=[UInt32]$exitCode;ObserverHandle=$observer;BrokerEvidence=$p
    }
}

function Connect-LocalAIHgcProcessBrokerRecoveryInternal {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$WorkspaceRoot,
        [Parameter(Mandatory=$true)][string]$ExpectedBrokerInstanceId,
        [Parameter(Mandatory=$true)][string]$ProcessExecutionId,
        [Parameter(Mandatory=$true)][string]$PrepareMessageId,
        [Parameter(Mandatory=$true)][string]$ProcessRecordSha256
    )
    $mutex=$null;$ownsMutex=$false;$connection=$null;$observer=$null
    $journal=$null;$journalRoot=''
    try{
        if(-not(Get-Command -Name Connect-LocalAIProcessBroker -ErrorAction SilentlyContinue)){
            $clientPath=Join-Path $script:LocalAIHgcSourceRoot 'ProcessBrokerClient.ps1'
            if(-not(Test-Path -LiteralPath $clientPath -PathType Leaf)){throw 'Fixed ProcessBroker client is unavailable.'}
            . $clientPath
        }
        $context=Get-LocalAIHgcEnrollmentTrust -WorkspaceRoot $WorkspaceRoot
        $current=$context.Identity
        if([string]$context.OwnerSid -ne [string]$current.OwnerSid){throw 'Restarted HGC token OwnerSid does not match enrollment OwnerSid.'}
        $journalRoot=Get-LocalAIHgcJournalRoot -ProvisioningPrincipalSid $context.ProvisioningPrincipalSid
        $mutex=Open-LocalAIHgcVerifiedMutex -EnrollmentContext $context
        try{$ownsMutex=$mutex.WaitOne(0)}catch [System.Threading.AbandonedMutexException]{$ownsMutex=$true}
        if(-not$ownsMutex){throw 'Restarted HGC cannot reacquire the host-wide mutex; reconciliation remains blocked.'}
        $journal=Read-LocalAIHgcJournal -JournalRoot $journalRoot
        $active=$journal.Active
        if([string]$active.State -ne 'ProcessWorkloadInProgress' -or [string]$active.ProcessExecutionId -ne $ProcessExecutionId -or [string]$active.ProcessPrepareMessageId -ne $PrepareMessageId -or [string]$active.ProcessRecordSha256 -ne $ProcessRecordSha256){
            throw 'Restart reconciliation does not match durable ProcessExecutionId, PrepareMessageId and ProcessStartedInJob hash.'
        }
        if([string]$active.BrokerInstanceId -ne $ExpectedBrokerInstanceId -or [int]$active.ResumeAuthorizationCommitCount -notin @(0,1)){
            throw 'Restart reconciliation is not bound to the same live Broker instance or valid authorization count.'
        }
        if([string]$active.HostId -ne [string]$current.HostId -or [string]$active.OwnerSid -ne [string]$current.OwnerSid -or [int]$active.SessionId -ne [int]$current.SessionId){
            throw 'Restarted HGC host, OwnerSid or SessionId differs from the durable process workload.'
        }
        if([int]$active.HttpGenerationDispatchCount -ne 0 -or [int]$active.HttpRequestBytesCommittedCount -ne 0 -or -not [string]::IsNullOrWhiteSpace([string]$active.DispatchId)){
            throw 'ProcessBroker recovery found an HTTP generation dispatch. Fail closed.'
        }
        $connection=Connect-LocalAIProcessBroker -ExpectedBrokerInstanceId $ExpectedBrokerInstanceId
        if([int]$active.BrokerPid -ne [int]$connection.BrokerPid -or [Int64]$active.BrokerCreationFileTimeUtc -ne [Int64]$connection.BrokerIdentity.ProcessCreationFileTimeUtc){
            throw 'Authenticated Broker PID/creation FILETIME differs from durable same-instance Broker identity.'
        }
        $queryId=[Guid]::NewGuid().ToString('N')
        Send-LocalAIProcessBrokerMessage -Connection $connection -MessageType QueryWorkload -MessageId $queryId -Payload ([pscustomobject]@{
            ProcessExecutionId=$ProcessExecutionId;PrepareMessageId=$PrepareMessageId
        })
        $reply=Receive-LocalAIProcessBrokerMessage -Connection $connection -AllowedType @('WorkloadEvidence')
        $p=$reply.Payload
        if([string]$p.BrokerInstanceId -ne $ExpectedBrokerInstanceId -or [string]$p.ProcessExecutionId -ne $ProcessExecutionId -or [string]$p.PrepareMessageId -ne $PrepareMessageId -or [string]$p.ProcessRecordSha256 -ne $ProcessRecordSha256){
            throw 'Reattached Broker evidence differs from exact pre-loss HGC lineage.'
        }
        $recordHash=Get-LocalAIProcessBrokerSha256 -Text (ConvertTo-LocalAIProcessBrokerCanonicalJson -Value $p.ProcessRecord)
        if($recordHash -ne $ProcessRecordSha256){throw 'Reattached Broker ProcessStartedInJob canonical SHA-256 mismatch.'}
        foreach($pair in @(
            @('ParentBrokerPid',[int]$connection.BrokerPid),
            @('ParentBrokerCreationFileTimeUtc',[Int64]$connection.BrokerIdentity.ProcessCreationFileTimeUtc),
            @('BrokerExecutablePath',[string]$connection.BrokerIdentity.ExecutablePath),
            @('BrokerExecutableSha256',[string]$connection.BrokerIdentity.ExecutableSha256),
            @('OwnerSid',[string]$current.OwnerSid),
            @('SessionId',[int]$current.SessionId)
        )){
            if([string]$p.ProcessRecord.($pair[0]) -ne [string]$pair[1]){throw ('Reattached ProcessStartedInJob identity mismatch: '+$pair[0])}
        }
        if([int]$active.ResumeAuthorizationCommitCount -eq 0 -and ([bool]$p.ResumeAuthorizationValidated -or [bool]$p.ResumeCalled -or [int]$p.ResumeThreadApiEntryCount -ne 0)){
            throw 'Broker reports resume activity without the HGC durable authorization commit.'
        }
        if([int]$p.ResumeThreadApiEntryCount -gt 1 -or [int]$p.ResumeThreadApiReturnCount -gt 1 -or [int]$p.ProcessResumedCount -gt 1){
            throw 'Broker reported more than one native ResumeThread attempt or actual resumption.'
        }
        $observer=ConvertFrom-LocalAIProcessBrokerObserverHandle -HandleValue ([Int64]$p.ObserverHandleValue) -AccessMask ([int]$p.ObserverAccessMask)
        $identity=Get-LocalAIProcessBrokerObserverIdentity -ObserverHandle $observer
        foreach($field in @('ProcessId','ProcessCreationFileTimeUtc','OwnerSid','SessionId','ExecutablePath','ExecutableSha256')){
            if([string]$identity.$field -ne [string]$p.ProcessRecord.$field){throw ('Fresh restricted observer identity mismatch after HGC restart: '+$field)}
        }
        $recoveryEvent=[pscustomobject]@{
            SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=(Get-Date).ToUniversalTime().ToString('o')
            EventType='ProcessBrokerHgcRecoveryReattached';LeaseId=$active.LeaseId;RequestId=$active.RequestId
            AdmissionAttemptId=$active.AdmissionAttemptId;ProcessExecutionId=$ProcessExecutionId;WorkloadId=$active.WorkloadId
            AttemptId=$active.ProcessAttemptId;PrepareMessageId=$PrepareMessageId;BrokerInstanceId=$ExpectedBrokerInstanceId
            BrokerPid=$connection.BrokerPid;BrokerCreationFileTimeUtc=$connection.BrokerIdentity.ProcessCreationFileTimeUtc
            ReattachedHgcPid=$current.ProcessId;ReattachedHgcCreationFileTimeUtc=$current.ProcessCreationFileTimeUtc
            ResumeAuthorizationValidated=[bool]$p.ResumeAuthorizationValidated;ResumeCalled=[bool]$p.ResumeCalled
            BrokerResumeThreadApiEntryCount=[int]$p.ResumeThreadApiEntryCount
            BrokerResumeThreadApiReturnCount=[int]$p.ResumeThreadApiReturnCount;ProcessResumedCount=[int]$p.ProcessResumedCount
            ObserverAccessMask=0x00101000;FreshObserverTransferred=$true
        }
        Add-LocalAIHgcJournalEvent -JournalRoot $journalRoot -Event $recoveryEvent
        $active.OwnerPid=[int]$current.ProcessId;$active.ProcessCreationFileTimeUtc=[Int64]$current.ProcessCreationFileTimeUtc
        $active.SessionId=[int]$current.SessionId;$active.ManagedThreadId=[int]$current.ManagedThreadId
        $active.RecoveryState='SameLiveBrokerReattached';$active.LastHgcRecoveryEventId=$recoveryEvent.EventId
        $active.BrokerResumeThreadApiEntryCount=[int]$p.ResumeThreadApiEntryCount
        $active.BrokerResumeThreadApiReturnCount=[int]$p.ResumeThreadApiReturnCount
        $active.ProcessResumedCount=[int]$p.ProcessResumedCount
        $active.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
        Write-LocalAIHgcAtomicJson -Path $journal.ActivePath -Value $active
        $lease=[pscustomobject]@{
            LeaseId=[string]$active.LeaseId;RequestId=[string]$active.RequestId;AdmissionAttemptId=[string]$active.AdmissionAttemptId
            PayloadSha256=[string]$active.PayloadSha256;Origin=$active.Origin;WorkspaceRoot=[string]$active.WorkspaceRoot
            JournalRoot=$journalRoot;ActivePath=$journal.ActivePath;Mutex=$mutex
            OwnerThreadId=[int]$current.ManagedThreadId;OwnerPid=[int]$current.ProcessId;OwnerSid=[string]$current.OwnerSid
            DispatchId='';Released=$false;RecoveryAttached=$true;Blocked=$false
        }
        $script:LocalAIHgcActiveLeases[[string]$lease.LeaseId]=$lease
        $mutex=$null;$ownsMutex=$false
        $fixture=[pscustomobject]@{
            Connection=$connection;ObserverHandle=$observer;BrokerInstanceId=$ExpectedBrokerInstanceId
            ProcessExecutionId=$ProcessExecutionId;WorkloadId=[string]$active.WorkloadId
            AttemptId=[string]$active.ProcessAttemptId;PrepareMessageId=$PrepareMessageId
            DispatchId=[string]$active.ProcessDispatchId;ProcessRecord=$p.ProcessRecord
            ProcessRecordSha256=$ProcessRecordSha256
        }
        return [pscustomobject]@{Status='ReattachedToSameLiveBroker';Lease=$lease;Fixture=$fixture;WorkloadEvidence=$p;NoPidReopen=$true;NoProcessScan=$true}
    }catch{
        if($null -ne $observer){try{$observer.Dispose()}catch{}}
        if($null -ne $connection){Close-LocalAIProcessBrokerConnection -Connection $connection}
        if($ownsMutex -and $null -ne $mutex){
            $blockerDurable=$false
            try{
                if($null -ne $journal -and $null -ne $journal.Active -and [string]$journal.Active.State -eq 'ProcessWorkloadInProgress'){
                    $blocked=$journal.Active
                    $blocked.State='BlockedUnresolved';$blocked.Outcome='OutcomeUnknown'
                    $blocked.UnresolvedBlocker='HGC restart could not authenticate and reattach to the exact same live Broker instance. PID reopen and process scan are forbidden.'
                    $blocked.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
                    $event=[pscustomobject]@{
                        SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=(Get-Date).ToUniversalTime().ToString('o')
                        EventType='ProcessBrokerHgcRecoveryBlocked';ProcessExecutionId=$ProcessExecutionId
                        PrepareMessageId=$PrepareMessageId;ExpectedBrokerInstanceId=$ExpectedBrokerInstanceId
                        Reason=$blocked.UnresolvedBlocker
                    }
                    Add-LocalAIHgcJournalEvent -JournalRoot $journalRoot -Event $event
                    Write-LocalAIHgcAtomicJson -Path $journal.ActivePath -Value $blocked
                    $blockerDurable=$true
                }
            }catch{}
            if($blockerDurable){try{$mutex.ReleaseMutex();$ownsMutex=$false}catch{}}
            else{
                if(-not(Get-Variable -Name LocalAIHgcRetainedMutexes -Scope Script -ErrorAction SilentlyContinue)){$script:LocalAIHgcRetainedMutexes=New-Object System.Collections.ArrayList}
                [void]$script:LocalAIHgcRetainedMutexes.Add($mutex)
                $mutex=$null;$ownsMutex=$false
            }
        }
        if($null -ne $mutex){try{$mutex.Dispose()}catch{}}
        throw
    }
}

function Close-LocalAIHgcNoInferenceBrokerFixtureInternal {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Fixture,[Parameter(Mandatory=$true)]$TerminalEvidence)
    if([string]$TerminalEvidence.Status -ne 'TerminalEvidenceReconciled'){throw 'Cannot close the fixture while terminal evidence remains unresolved.'}
    if($null -ne $Fixture.ObserverHandle){$Fixture.ObserverHandle.Dispose()}
    if($null -ne $TerminalEvidence.ObserverHandle){$TerminalEvidence.ObserverHandle.Dispose()}
    Close-LocalAIProcessBrokerConnection -Connection $Fixture.Connection
    return [pscustomobject]@{Status='TerminalEvidenceReconciled';ProcessExecutionId=$Fixture.ProcessExecutionId;ProcessDispatchId=$Fixture.DispatchId;NoGenerationPermit=$true;P6BRequired=$true}
}

function Complete-LocalAIHgcNoInferenceBrokerFixtureLeaseInternal {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Lease,[Parameter(Mandatory=$true)]$Fixture,[Parameter(Mandatory=$true)]$TerminalEvidence)
    Assert-LocalAIHgcLeaseOwnerThread -Lease $Lease
    if([string]$TerminalEvidence.Status -ne 'TerminalEvidenceReconciled'){throw 'Cannot release HGC while child, Job or output evidence remains unresolved.'}
    $active=Get-Content -LiteralPath $Lease.ActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
    if([string]$active.LeaseId -ne [string]$Lease.LeaseId -or [string]$active.State -ne 'ProcessWorkloadInProgress'){throw 'HGC active journal does not match this process workload.'}
    if([int]$active.HttpGenerationDispatchCount -ne 0 -or [int]$active.HttpRequestBytesCommittedCount -ne 0 -or -not [string]::IsNullOrWhiteSpace([string]$active.DispatchId)){throw 'Process fixture completion cannot follow or conflate HTTP generation dispatch.'}
    $auth=[int]$active.ResumeAuthorizationCommitCount
    $entries=[int]$active.BrokerResumeThreadApiEntryCount
    $returns=[int]$active.BrokerResumeThreadApiReturnCount
    $resumed=[int]$active.ProcessResumedCount
    $previous=[int]$active.PreviousSuspendCount
    if($auth -eq 0){
        if($entries -ne 0 -or $returns -ne 0 -or $resumed -ne 0 -or $previous -ne 0){throw 'HGC has resume activity without a committed one-use authorization.'}
    }elseif($auth -eq 1){
        if($entries -ne 1 -or $returns -ne 1 -or $resumed -ne 1 -or $previous -ne 1){throw 'HGC cannot release without exactly one returned native ResumeThread and actual resumption.'}
    }else{throw 'HGC resume authorization commit count is outside the zero-or-one contract.'}
    if([string]$active.ProcessTerminalEvidenceSha256 -ne [string]$TerminalEvidence.TerminalSha256 -or -not [bool]$active.ProcessChildExited -or [int]$TerminalEvidence.Terminal.JobActiveProcessCount -ne 0){
        throw 'Terminal evidence is not durably matched to exact process exit and Job emptiness.'
    }
    $released=$false
    try{
        $event=[pscustomobject]@{
            SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=(Get-Date).ToUniversalTime().ToString('o')
            EventType='DeterministicNoInferenceProcessFixtureCompleted';LeaseId=$Lease.LeaseId
            RequestId=$Lease.RequestId;AdmissionAttemptId=$Lease.AdmissionAttemptId;ProcessExecutionId=$Fixture.ProcessExecutionId
            WorkloadId=$Fixture.WorkloadId;AttemptId=$Fixture.AttemptId;PrepareMessageId=$Fixture.PrepareMessageId
            ProcessDispatchId=$Fixture.DispatchId;ResumeAuthorizationCommitCount=$auth
            BrokerResumeThreadApiEntryCount=$entries;BrokerResumeThreadApiReturnCount=$returns
            ProcessResumedCount=$resumed;TerminalEvidenceSha256=$TerminalEvidence.TerminalSha256
            ExitCode=[UInt32]$TerminalEvidence.ExitCode;StdoutSha256=$TerminalEvidence.Terminal.Stdout.Sha256
            StderrSha256=$TerminalEvidence.Terminal.Stderr.Sha256;HttpGenerationDispatchCount=0;HttpRequestBytesCommittedCount=0
            GenerationPermitted=$false;GenerationPermitIssued=$false;P6BRequired=$true
        }
        Add-LocalAIHgcJournalEvent -JournalRoot $Lease.JournalRoot -Event $event
        $active=Get-Content -LiteralPath $Lease.ActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
        $active.State='Free';$active.Outcome='DeterministicNoInferenceCompleted'
        $active.ProcessFixtureCompletionEventId=$event.EventId
        $active.LeaseReleasedAt=(Get-Date).ToUniversalTime().ToString('o')
        $active.UnresolvedBlocker='';$active.GenerationPermitted=$false;$active.GenerationPermitIssued=$false;$active.P6BRequired=$true
        $active.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
        Write-LocalAIHgcAtomicJson -Path $Lease.ActivePath -Value $active
        $readBack=Get-Content -LiteralPath $Lease.ActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
        if([string]$readBack.State -ne 'Free' -or [string]$readBack.ProcessFixtureCompletionEventId -ne [string]$event.EventId){throw 'HGC terminal journal readback failed.'}
        $Lease.Released=$true;$script:LocalAIHgcActiveLeases.Remove([string]$Lease.LeaseId)
        $Lease.Mutex.ReleaseMutex();$Lease.Mutex.Dispose();$Lease.Mutex=$null;$released=$true
        if($null -ne $Fixture.ObserverHandle){$Fixture.ObserverHandle.Dispose()}
        if($null -ne $TerminalEvidence.ObserverHandle){$TerminalEvidence.ObserverHandle.Dispose()}
        Close-LocalAIProcessBrokerConnection -Connection $Fixture.Connection
        return [pscustomobject]@{Status='DeterministicNoInferenceCompleted';LeaseReleased=$true;ProcessExecutionId=$Fixture.ProcessExecutionId;ProcessDispatchId=$Fixture.DispatchId;ResumeAuthorizationCommitCount=$auth;GenerationPermitted=$false;GenerationPermitIssued=$false;P6BRequired=$true}
    }catch{
        if(-not $released){
            $durable=$false
            try{
                $blocked=Get-Content -LiteralPath $Lease.ActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
                if([string]$blocked.LeaseId -eq [string]$Lease.LeaseId){
                    $blocked.State='BlockedUnresolved';$blocked.Outcome='OutcomeUnknown'
                    $blocked.UnresolvedBlocker='HGC process-fixture terminal journal commit failed; do not reuse this host lane.'
                    $blocked.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
                    Write-LocalAIHgcAtomicJson -Path $Lease.ActivePath -Value $blocked;$durable=$true
                }
            }catch{}
            if($durable){
                $Lease.Blocked=$true;$Lease.Released=$true;$script:LocalAIHgcActiveLeases.Remove([string]$Lease.LeaseId)
                try{$Lease.Mutex.ReleaseMutex()}catch{};try{$Lease.Mutex.Dispose()}catch{};$Lease.Mutex=$null
            }else{
                $Lease.Blocked=$true
                if(-not(Get-Variable -Name LocalAIHgcRetainedMutexes -Scope Script -ErrorAction SilentlyContinue)){$script:LocalAIHgcRetainedMutexes=New-Object System.Collections.ArrayList}
                [void]$script:LocalAIHgcRetainedMutexes.Add($Lease.Mutex)
            }
        }
        throw
    }
}
