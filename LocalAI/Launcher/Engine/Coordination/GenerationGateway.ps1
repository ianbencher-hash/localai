# LocalAI First-RC Generation Gateway.
# Windows PowerShell 5.1 / .NET Framework 4.8.
# This is the only supported LocalAI-owned HTTP generation transport.
# It does not perform retries, redirects, runtime health probes or cancellation.

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

function Test-LocalAIGatewayRoutePolicy {
    param([Parameter(Mandatory=$true)][string]$RuntimeId,[Parameter(Mandatory=$true)][string]$Route)
    $allowed = switch ($RuntimeId) {
        'KoboldCpp' { @('/v1/chat/completions','/api/v1/generate') }
        'RustingStrata-1.8.9-Vulkan' { @('/v1/chat/completions') }
        default { @() }
    }
    return ($allowed -contains $Route)
}

function Test-LocalAIGatewayNoBypassGate {
    param([Parameter(Mandatory=$true)][string]$WorkspaceRoot)

    if (-not (Get-Command Get-LocalAIHgcEnrollmentTrust -ErrorAction SilentlyContinue)) {
        throw 'HGC trust verification is unavailable; no-bypass gate cannot be trusted.'
    }
    $enrollmentContext = Get-LocalAIHgcEnrollmentTrust -WorkspaceRoot $WorkspaceRoot
    $trustSigner = ([string]$enrollmentContext.Trust.PackageSignerThumbprint -replace '\\s','').ToUpperInvariant()
    $gatewaySignature = Get-AuthenticodeSignature -FilePath $PSCommandPath
    if ($gatewaySignature.Status -ne 'Valid' -or $trustSigner -ne ([string]$gatewaySignature.SignerCertificate.Thumbprint).ToUpperInvariant()) {
        throw 'Generation Gateway signature does not match the signed package trust anchor.'
    }

    $gatePath = Join-Path $WorkspaceRoot 'Config\\Trust\\RuntimeEndpointEnforcement.json'
    if (-not (Test-Path -LiteralPath $gatePath -PathType Leaf)) {
        throw 'Target-verified RuntimeEndpointEnforcement.psd1 is absent. Direct runtime endpoints remain unsupported; generation is blocked.'
    }
    $gateSignature = Get-AuthenticodeSignature -FilePath $gatePath
    if ($gateSignature.Status -ne 'Valid' -or $trustSigner -ne ([string]$gateSignature.SignerCertificate.Thumbprint).ToUpperInvariant()) {
        throw 'Runtime endpoint enforcement evidence is unsigned or signed by a different package identity.'
    }
    $gate = Import-PowerShellDataFile -Path $gatePath
    foreach ($field in @('PolicyRevision','VerifiedWindowsBuild','PositiveTestRunId','NegativeTestRunId','EvidenceSha256','VerifiedAt')) {
        if ($null -eq $gate.PSObject.Properties[$field] -or [string]::IsNullOrWhiteSpace([string]$gate.$field)) {
            throw ('Runtime endpoint enforcement evidence is incomplete: ' + $field)
        }
    }
    if ([int]$gate.SchemaVersion -ne 1 -or [string]$gate.EnforcementId -ne 'LOCALAI_RUNTIME_ENDPOINT_ENFORCEMENT' -or [string]$gate.State -ne 'TargetVerified') {
        throw 'Runtime endpoint enforcement is not in the target-verified state.'
    }
    if ([string]$gate.EvidenceSha256 -notmatch '^[0-9a-fA-F]{64}$') {
        throw 'Runtime endpoint enforcement evidence hash is invalid.'
    }
    $os = Get-CimInstance -ClassName Win32_OperatingSystem -Property BuildNumber -ErrorAction Stop
    if ([string]$gate.VerifiedWindowsBuild -ne [string]$os.BuildNumber) {
        throw 'Runtime endpoint enforcement evidence was verified on a different Windows build.'
    }
    return [pscustomobject]@{
        State='TargetVerified'
        PolicyRevision=[string]$gate.PolicyRevision
        VerifiedWindowsBuild=[string]$gate.VerifiedWindowsBuild
        PositiveTestRunId=[string]$gate.PositiveTestRunId
        NegativeTestRunId=[string]$gate.NegativeTestRunId
        EvidenceSha256=[string]$gate.EvidenceSha256
        VerifiedAt=[string]$gate.VerifiedAt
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

    switch ($RuntimeId) {
        'KoboldCpp' {
            $configPath = Join-Path $root 'Config\Launcher.json'
            if (-not (Test-Path -LiteralPath $configPath -PathType Leaf)) {
                throw 'Launcher.json is missing; the KoboldCpp listener endpoint cannot be resolved.'
            }
            $config = Get-Content -LiteralPath $configPath -Raw -Encoding UTF8 | ConvertFrom-Json
            $port = 5001
            if ($null -ne $config.PSObject.Properties['KoboldCppPort']) { $port = [int]$config.KoboldCppPort }
            $exeRelative = [string]$config.KoboldCppExecutable
            if ([string]::IsNullOrWhiteSpace($exeRelative)) { $exeRelative = 'Applications\KoboldCpp\koboldcpp-nocuda.exe' }
            if ($port -lt 1024 -or $port -gt 65535) { throw 'Launcher.json contains an invalid KoboldCpp port.' }
        }
        'RustingStrata-1.8.9-Vulkan' {
            $port = 8081
            $exeRelative = 'Applications\Other\RustingStrata\v1.8.9\rustingstrata.exe'
            $expectedSha256 = 'a5947afc4747dee51e3dd86ab2dfbcb212ec3aba84a6e8c799a03814d6ae38a6'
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
        [string]$ApiKey=''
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

    $admission = Acquire-LocalAIInteractiveGenerationLease -WorkspaceRoot ([System.IO.Path]::GetFullPath($WorkspaceRoot)) -Origin ([pscustomobject]$boundOrigin) -PayloadSha256 $payloadHash
    if ($admission.Status -ne 'Admitted' -or $null -eq $admission.Lease) {
        $failure = [System.InvalidOperationException]::new(('Gateway admission {0}: {1}' -f $admission.Status,$admission.Reason))
        $failure.Data['HgcAdmission'] = $admission
        throw $failure
    }

    $lease = $admission.Lease
    $dispatch = $null
    $requestStream = $null
    $response = $null
    $finalized = $false
    try {
        # HGC allocates DispatchId at actual HTTP generation transport entry.
        $dispatch = Start-LocalAIHgcHttpDispatch -Lease $lease -Route $Route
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

        [void](Record-LocalAIHgcHttpRequestBytesCommitted -Lease $lease -ByteCount $requestBytes.Length)

        try { $response = [System.Net.HttpWebResponse]$webRequest.GetResponse() }
        catch [System.Net.WebException] {
            $failedResponse = Get-LocalAIGatewayWebExceptionResponse -Exception $_.Exception
            if ($null -eq $failedResponse) { throw }
            $terminal = 'HTTP-response:' + [string]$failedResponse.StatusCode + ':' + [string]$failedResponse.Sha256
            [void](Complete-LocalAIInteractiveGenerationLease -Lease $lease -Outcome TerminalFailure -ResponseSha256 $failedResponse.Sha256 -TerminalEvidenceRef $terminal -ErrorSummary ('HTTP ' + $failedResponse.StatusCode + ' ' + $failedResponse.StatusDescription))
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
            [void](Complete-LocalAIInteractiveGenerationLease -Lease $lease -Outcome TerminalFailure -ResponseSha256 $data.Sha256 -TerminalEvidenceRef $terminal -ErrorSummary 'Runtime returned a terminal response with invalid JSON.')
            $finalized = $true
            throw 'Runtime returned a terminal HTTP response with invalid JSON. No automatic retry was made.'
        }

        $terminalEvidence = 'HTTP-response:' + [string]$data.StatusCode + ':' + [string]$data.Sha256
        [void](Complete-LocalAIInteractiveGenerationLease -Lease $lease -Outcome Completed -ResponseSha256 $data.Sha256 -TerminalEvidenceRef $terminalEvidence)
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
        if (-not $finalized -and $null -ne $lease -and -not [bool]$lease.Released) {
            try {
                if ([string]::IsNullOrWhiteSpace([string]$lease.DispatchId)) {
                    try {
                        $active = Get-Content -LiteralPath $lease.ActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
                        if ([string]$active.LeaseId -eq [string]$lease.LeaseId -and -not [string]::IsNullOrWhiteSpace([string]$active.DispatchId)) {
                            $lease.DispatchId = [string]$active.DispatchId
                        }
                    } catch { }
                }
                if ([string]::IsNullOrWhiteSpace([string]$lease.DispatchId)) {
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
