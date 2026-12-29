[CmdletBinding()]
param()
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$repoRoot=Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$coordination=Join-Path $repoRoot 'LocalAI\Launcher\Engine\Coordination'
$script:AssertionCount=0
function Assert-True {param([bool]$Condition,[string]$Message);$script:AssertionCount++;if(-not$Condition){throw('ASSERTION FAILED: '+$Message)}}
function Assert-Equal {param($Expected,$Actual,[string]$Message);$script:AssertionCount++;if([string]$Expected -cne [string]$Actual){throw("ASSERTION FAILED: $Message expected=[$Expected] actual=[$Actual]")}}
function Assert-Throws {param([scriptblock]$Action,[string]$Message);$threw=$false;try{&$Action}catch{$threw=$true};Assert-True $threw $Message}
function New-TestRawBrokerFrame {
    param([string]$Json)
    $bytes=(New-Object System.Text.UTF8Encoding($false)).GetBytes($Json)
    $prefix=[BitConverter]::GetBytes([int]$bytes.Length)
    $stream=New-Object System.IO.MemoryStream
    $stream.Write($prefix,0,$prefix.Length)
    $stream.Write($bytes,0,$bytes.Length)
    $stream.Position=0
    return $stream
}

foreach($name in @('ProcessBrokerProtocol.ps1','ProcessFactory.ps1','ProcessBrokerHost.ps1','ProcessBrokerClient.ps1')){
    $path=Join-Path $coordination $name
    Assert-True (Test-Path -LiteralPath $path -PathType Leaf) ('Broker source file exists: '+$name)
    $tokens=$null;$errors=$null
    [void][System.Management.Automation.Language.Parser]::ParseFile($path,[ref]$tokens,[ref]$errors)
    Assert-Equal 0 $errors.Count ('Windows PowerShell 5.1 parser accepts '+$name)
}
$integrationPath=Join-Path $repoRoot 'Tests\FirstRC\Test-ProcessBrokerIntegration.ps1'
if(Test-Path -LiteralPath $integrationPath -PathType Leaf){
    $integrationText=Get-Content -LiteralPath $integrationPath -Raw
    $workerMatch=[regex]::Match($integrationText,"(?s)\`$workerContent\s*=\s*@'\r?\n(.*?)\r?\n'@")
    Assert-True $workerMatch.Success 'T36 integration worker is embedded as a literal PowerShell here-string.'
    if($workerMatch.Success){
        $workerTokens=$null;$workerErrors=$null
        [void][System.Management.Automation.Language.Parser]::ParseInput($workerMatch.Groups[1].Value,[ref]$workerTokens,[ref]$workerErrors)
        Assert-Equal 0 $workerErrors.Count 'generated T36 HGC worker parses independently under Windows PowerShell 5.1.'
    }
    Assert-True ($integrationText.Contains('for($point=1;$point -le 9;$point++)')) 'T36 integration harness executes Broker fault points 1 through 9.'
    foreach($point in 10..16){
        Assert-True ($integrationText.Contains(('-Point '+$point)) -or $integrationText.Contains(('-Point '+$point+' '))) ('T36 integration harness contains HGC-loss point '+$point+'.')
    }
}
else{
    Write-Host 'PROCESSBROKER_T36_SOURCE_CHECK: NOT RUN - Test-ProcessBrokerIntegration.ps1 is absent; the separate integration workflow step remains responsible for reporting this missing harness.'
}

$protocolPath=Join-Path $coordination 'ProcessBrokerProtocol.ps1'
$factoryPath=Join-Path $coordination 'ProcessFactory.ps1'
$hostPath=Join-Path $coordination 'ProcessBrokerHost.ps1'
$clientPath=Join-Path $coordination 'ProcessBrokerClient.ps1'
$protocolText=Get-Content -LiteralPath $protocolPath -Raw
$factoryText=Get-Content -LiteralPath $factoryPath -Raw
$hostText=Get-Content -LiteralPath $hostPath -Raw
$clientText=Get-Content -LiteralPath $clientPath -Raw
. $protocolPath
Assert-Equal 'LocalAI.ProcessBroker.v1' $script:LocalAIProcessBrokerPipeName 'protocol endpoint is fixed and versioned'
Assert-Equal 1 $script:LocalAIProcessBrokerProtocolVersion 'protocol version is fixed to v1'
Assert-Equal 65536 $script:LocalAIProcessBrokerMaximumMessageBytes 'protocol frame limit is fixed at 64 KiB'
$payload=[pscustomobject]@{Zeta='last';Alpha='first';Sequence=7;Flags=@($true,$false)}
$messageId=[Guid]::NewGuid().ToString('N')
$message=New-LocalAIProcessBrokerMessage -MessageType Ping -MessageId $messageId -Payload $payload
$stream=New-Object System.IO.MemoryStream
Write-LocalAIProcessBrokerFrame -Stream $stream -Message $message
$bytes=$stream.ToArray()
$stream.Dispose()
$readStream=New-Object System.IO.MemoryStream(,$bytes)
$roundtrip=Read-LocalAIProcessBrokerFrame -Stream $readStream
Assert-Equal 'Ping' $roundtrip.MessageType 'typed protocol round-trip preserves message type'
Assert-Equal $messageId $roundtrip.MessageId 'typed protocol round-trip preserves MessageId'
Assert-Equal $message.PayloadSha256 $roundtrip.PayloadSha256 'typed protocol round-trip preserves canonical payload hash'
Assert-Equal 'first' $roundtrip.Payload.Alpha 'canonical payload retains Alpha value'
Assert-Equal 'last' $roundtrip.Payload.Zeta 'canonical payload retains Zeta value'
$readStream.Dispose()

$tampered=New-LocalAIProcessBrokerMessage -MessageType Ping -MessageId ([Guid]::NewGuid().ToString('N')) -Payload ([pscustomobject]@{Value='before'})
$tampered.Payload.Value='after'
$badJson=ConvertTo-LocalAIProcessBrokerCanonicalJson -Value $tampered
$badRead=New-TestRawBrokerFrame -Json $badJson
Assert-Throws { Read-LocalAIProcessBrokerFrame -Stream $badRead } 'tampered payload bytes fail canonical SHA-256 validation'
$badRead.Dispose()

$unsupported=New-LocalAIProcessBrokerMessage -MessageType ArbitraryProcessLaunch -MessageId ([Guid]::NewGuid().ToString('N')) -Payload ([pscustomobject]@{})
$unsupportedJson=ConvertTo-LocalAIProcessBrokerCanonicalJson -Value $unsupported
$unsupportedRead=New-TestRawBrokerFrame -Json $unsupportedJson
Assert-Throws { Read-LocalAIProcessBrokerFrame -Stream $unsupportedRead } 'unsupported message type is rejected before dispatch'
$unsupportedRead.Dispose()

$badId=[pscustomobject]@{ProtocolVersion=1;MessageType='Ping';MessageId='not-a-guid';Payload=[pscustomobject]@{};PayloadSha256=(Get-LocalAIProcessBrokerSha256 -Text '{}')}
$badIdJson=ConvertTo-LocalAIProcessBrokerCanonicalJson -Value $badId
$badIdRead=New-TestRawBrokerFrame -Json $badIdJson
Assert-Throws { Read-LocalAIProcessBrokerFrame -Stream $badIdRead } 'noncanonical MessageId is rejected'
$badIdRead.Dispose()

$largePrefix=[BitConverter]::GetBytes([int]65537)
$largeRead=New-Object System.IO.MemoryStream(,$largePrefix)
Assert-Throws { Read-LocalAIProcessBrokerFrame -Stream $largeRead } 'oversized protocol frame is rejected before allocation'
$largeRead.Dispose()

$nonCanonicalId=[Guid]::NewGuid().ToString('N')
$nonCanonicalPayload=[pscustomobject]@{Alpha='a';Zulu='z'}
$nonCanonicalHash=Get-LocalAIProcessBrokerSha256 -Text (ConvertTo-LocalAIProcessBrokerCanonicalJson -Value $nonCanonicalPayload)
$unordered=[ordered]@{MessageId=$nonCanonicalId;MessageType='Ping';ProtocolVersion=1;Payload=$nonCanonicalPayload;PayloadSha256=$nonCanonicalHash}
$unorderedJson=ConvertTo-Json -InputObject $unordered -Depth 16 -Compress
$unorderedBytes=(New-Object System.Text.UTF8Encoding($false)).GetBytes($unorderedJson)
$unorderedStream=New-Object System.IO.MemoryStream
$unorderedPrefix=[BitConverter]::GetBytes([int]$unorderedBytes.Length)
$unorderedStream.Write($unorderedPrefix,0,$unorderedPrefix.Length)
$unorderedStream.Write($unorderedBytes,0,$unorderedBytes.Length)
$unorderedStream.Position=0
Assert-Throws { Read-LocalAIProcessBrokerFrame -Stream $unorderedStream } 'noncanonical frame property order is rejected'
$unorderedStream.Dispose()

$identity=[LocalAI.ProcessBroker.ProcessBrokerProtocolNative]::GetCurrentIdentity()
Assert-True ($identity.ProcessId -eq $PID) 'native peer identity reports current process PID'
Assert-True ($identity.ProcessCreationFileTimeUtc -gt 0) 'native peer identity reports process creation FILETIME'
Assert-True (-not [string]::IsNullOrWhiteSpace([string]$identity.OwnerSid)) 'native peer identity reports token OwnerSid'
Assert-True ($identity.SessionId -ge 0) 'native peer identity reports Windows session'
Assert-True (Test-Path -LiteralPath $identity.ExecutablePath -PathType Leaf) 'native peer identity reports an existing executable path'
Assert-Equal ((Get-FileHash -LiteralPath $identity.ExecutablePath -Algorithm SHA256).Hash.ToLowerInvariant()) $identity.ExecutableSha256 'native peer executable SHA-256 is independently reproducible'
Write-Host 'PROCESSBROKER_PROTOCOL_IDENTITY: PASS'

Assert-True ($protocolText.Contains('CharSet=CharSet.Unicode')) 'Protocol QueryFullProcessImageNameW uses Unicode character-set marshaling'
Assert-True ($factoryText.Contains('CharSet=CharSet.Unicode')) 'ProcessFactory QueryFullProcessImageNameW uses Unicode character-set marshaling'

. $factoryPath
$factoryIdentity=Get-LocalAIProcessBrokerNativeIdentity
Assert-Equal $PID $factoryIdentity.ProcessId 'ProcessFactory current-process identity reports current process PID'
Assert-True (Test-Path -LiteralPath $factoryIdentity.ExecutablePath -PathType Leaf) 'ProcessFactory current-process identity reports an existing executable path'
Assert-Equal ((Get-FileHash -LiteralPath $factoryIdentity.ExecutablePath -Algorithm SHA256).Hash.ToLowerInvariant()) $factoryIdentity.ExecutableSha256 'ProcessFactory executable SHA-256 is independently reproducible'
Write-Host 'PROCESSBROKER_FACTORY_IDENTITY: PASS'

Assert-True ($factoryText.Contains('CreateProcessW')) 'private ProcessFactory owns native CreateProcessW'
Assert-True ($factoryText.Contains('CREATE_SUSPENDED')) 'private ProcessFactory requires CREATE_SUSPENDED'
Assert-True ($factoryText.Contains('EXTENDED_STARTUPINFO_PRESENT')) 'private ProcessFactory requires STARTUPINFOEX'
Assert-True ($factoryText.Contains('JOB_LIST')) 'private ProcessFactory uses creation-time PROC_THREAD_ATTRIBUTE_JOB_LIST'
Assert-True ($factoryText.Contains('HANDLE_LIST')) 'private ProcessFactory uses explicit PROC_THREAD_ATTRIBUTE_HANDLE_LIST'
Assert-True ($factoryText.Contains('JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE')) 'private ProcessFactory sets Job kill-on-close'
Assert-True ($factoryText.Contains('DuplicateHandle')) 'private ProcessFactory transfers restricted observer handles'
$observerQueryMaskDeclared = [regex]::IsMatch($factoryText,'(?m)\bprivate\s+const\s+uint\s+PROCESS_QUERY_LIMITED_INFORMATION\s*=\s*0x0*1000\b')
Assert-True $observerQueryMaskDeclared 'ProcessFactory declares PROCESS_QUERY_LIMITED_INFORMATION as 0x1000.'
$observerSynchronizeMaskDeclared = [regex]::IsMatch($factoryText,'(?m)\bprivate\s+const\s+uint\s+SYNCHRONIZE\s*=\s*0x0*100000\b')
Assert-True $observerSynchronizeMaskDeclared 'ProcessFactory declares SYNCHRONIZE as 0x00100000.'
$observerRightsPassedToDuplicate = [regex]::IsMatch($factoryText,'(?s)\buint\s+rights\s*=\s*(?:SYNCHRONIZE\s*\|\s*PROCESS_QUERY_LIMITED_INFORMATION|PROCESS_QUERY_LIMITED_INFORMATION\s*\|\s*SYNCHRONIZE)\s*;\s*if\s*\(\s*!\s*DuplicateHandle\s*\(\s*GetCurrentProcess\s*\(\s*\)\s*,\s*sourceProcessHandle\s*,\s*target\.DangerousGetHandle\s*\(\s*\)\s*,\s*out\s+remote\s*,\s*rights\s*,')
Assert-True $observerRightsPassedToDuplicate 'DuplicateHandle desired access is the bitwise OR of the two named observer-rights constants.'
Assert-True ($factoryText.Contains('ResumeThread')) 'private ProcessFactory contains the sole native ResumeThread implementation'
Assert-True (-not $factoryText.Contains('AssignProcessToJobObject')) 'private ProcessFactory has no post-creation Job assignment fallback'
Assert-True (-not $factoryText.Contains('Start-Process')) 'private ProcessFactory does not use the PowerShell process launcher'
Assert-True (-not $factoryText.Contains('ProcessStartInfo')) 'private ProcessFactory has no configurable ProcessStartInfo path'
Assert-True (-not $clientText.Contains('ProcessFactory.ps1')) 'HGC-side ProcessBroker client never imports private ProcessFactory'
Assert-True (-not $clientText.Contains('CreateProcessW')) 'HGC-side ProcessBroker client cannot invoke process creation'
Assert-True (-not $protocolText.Contains('CreateProcessW')) 'typed protocol has no native process-creation surface'
Assert-True ($hostText.Contains('DeterministicNoInference')) 'Broker Phase B CI host accepts only bounded deterministic no-inference fixtures'
Assert-True ($hostText.Contains('stdout-stderr-exit7')) 'Broker fixture allowlist includes stdout/stderr/exit-code fixture'
Assert-True ($hostText.Contains('descendant-custody')) 'Broker fixture allowlist includes descendant custody fixture'
Assert-True (-not $hostText.Contains('Qwen')) 'Broker host is not wired to Qwen runtime routing'
Assert-True (-not $hostText.Contains('KoboldCpp')) 'Broker host is not wired to KoboldCpp runtime routing'
Assert-True (-not $hostText.Contains('GenerationPermitIssued=$true')) 'Broker host cannot issue a generation permit'
Assert-True ($hostText.Contains('ResumeAuthorizationValidated')) 'Broker requires one validated durable ResumeBoundaryRecorded acknowledgement'
Assert-True ($hostText.Contains('ResumeThreadApiEntered')) 'Broker records ResumeThread API entry separately'
Assert-True ($hostText.Contains('ResumeThreadApiReturned')) 'Broker records ResumeThread API return separately'
Assert-True ($hostText.Contains('ProcessResumedCount')) 'Broker maintains a separate actual-resumption counter'
Assert-True ($hostText.Contains('CloseRemoteHandle')) 'Broker can close the remote duplicate if observer handoff fails'
Assert-True ($protocolText.Contains('PayloadSha256')) 'protocol binds canonical payload hash'
Assert-True ($protocolText.Contains('canonical form')) 'protocol rejects noncanonical frame encodings'
Assert-True ($clientText.Contains('ExpectedBrokerInstanceId')) 'HGC can reattach only to an expected live Broker instance'
Write-Host 'FIRST-RC PROCESSBROKER UNIT / STATIC CONTRACT TESTS PASS'
Write-Host ('PROCESSBROKER_UNIT_ASSERTION_COUNT: ' + $script:AssertionCount)
