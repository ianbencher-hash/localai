[CmdletBinding()]
param()
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$script:ProcessBrokerClientRoot=Split-Path -Parent $PSCommandPath
. (Join-Path $script:ProcessBrokerClientRoot 'ProcessBrokerProtocol.ps1')

function Connect-LocalAIProcessBroker {
    [CmdletBinding()]
    param([string]$ExpectedBrokerInstanceId='')
    $pipe=$null
    try {
        $pipe=[System.IO.Pipes.NamedPipeClientStream]::new('.', $script:LocalAIProcessBrokerPipeName, [System.IO.Pipes.PipeDirection]::InOut, [System.IO.Pipes.PipeOptions]::None, [System.Security.Principal.TokenImpersonationLevel]::Impersonation)
        $pipe.Connect(3000)
        $serverPid=[LocalAI.ProcessBroker.ProcessBrokerProtocolNative]::GetServerPid($pipe.SafePipeHandle)
        $actualServer=[LocalAI.ProcessBroker.ProcessBrokerProtocolNative]::GetIdentity($serverPid)
        $expectedExe=[System.IO.Path]::GetFullPath((Join-Path $PSHOME 'powershell.exe'))
        $current=[LocalAI.ProcessBroker.ProcessBrokerProtocolNative]::GetCurrentIdentity()
        if(-not [string]::Equals([string]$actualServer.ExecutablePath,$expectedExe,[StringComparison]::OrdinalIgnoreCase) -or [string]$actualServer.ExecutableSha256 -ne [string]$current.ExecutableSha256) {
            throw 'Named-pipe server executable path/hash authentication failed.'
        }
        if([string]$actualServer.OwnerSid -ne [string]$current.OwnerSid -or [int]$actualServer.SessionId -ne [int]$current.SessionId) {
            throw 'Named-pipe Broker is not in the same OwnerSid and Windows session.'
        }
        $challenge=Read-LocalAIProcessBrokerFrame -Stream $pipe
        if([string]$challenge.MessageType -ne 'BrokerChallenge') { throw 'Fixed Broker endpoint did not return BrokerChallenge.' }
        $cp=$challenge.Payload
        if([int]$cp.BrokerIdentity.ProcessId -ne $serverPid -or [Int64]$cp.BrokerIdentity.ProcessCreationFileTimeUtc -ne [Int64]$actualServer.ProcessCreationFileTimeUtc -or [string]$cp.BrokerIdentity.OwnerSid -ne [string]$actualServer.OwnerSid -or [int]$cp.BrokerIdentity.SessionId -ne [int]$actualServer.SessionId -or [string]$cp.BrokerIdentity.ExecutablePath -ne [string]$actualServer.ExecutablePath -or [string]$cp.BrokerIdentity.ExecutableSha256 -ne [string]$actualServer.ExecutableSha256) {
            throw 'BrokerChallenge identity does not match the actual named-pipe server process.'
        }
        $expectedBrokerScript=[System.IO.Path]::GetFullPath((Join-Path $script:ProcessBrokerClientRoot 'ProcessBrokerHost.ps1'))
        if(-not [string]::Equals([string]$cp.BrokerScriptPath,$expectedBrokerScript,[StringComparison]::OrdinalIgnoreCase)) { throw 'Broker script path differs from the package-pinned host.' }
        $brokerHash=(Get-FileHash -LiteralPath $expectedBrokerScript -Algorithm SHA256).Hash.ToLowerInvariant()
        if([string]$cp.BrokerScriptSha256 -ne $brokerHash) { throw 'Broker host script hash differs from the package file.' }
        if(-not [string]::IsNullOrWhiteSpace($ExpectedBrokerInstanceId) -and [string]$cp.BrokerInstanceId -ne $ExpectedBrokerInstanceId) {
            throw 'Reattachment attempted to a different Broker instance.'
        }
        $hgcScript=[System.IO.Path]::GetFullPath((Join-Path $script:ProcessBrokerClientRoot 'HostGenerationCoordinator.ps1'))
        $hgcHash=(Get-FileHash -LiteralPath $hgcScript -Algorithm SHA256).Hash.ToLowerInvariant()
        $authPayload=[pscustomobject]@{
            BrokerInstanceId=[string]$cp.BrokerInstanceId
            BrokerInstanceNonce=[string]$cp.BrokerInstanceNonce
            HgcScriptPath=$hgcScript
            HgcScriptSha256=$hgcHash
            PeerIdentity=$current
        }
        Write-LocalAIProcessBrokerFrame -Stream $pipe -Message (New-LocalAIProcessBrokerMessage -MessageType AuthenticateClient -MessageId ([Guid]::NewGuid().ToString('N')) -Payload $authPayload)
        $authenticated=Read-LocalAIProcessBrokerFrame -Stream $pipe
        if([string]$authenticated.MessageType -ne 'Authenticated' -or [string]$authenticated.Payload.BrokerInstanceId -ne [string]$cp.BrokerInstanceId -or [string]$authenticated.Payload.BrokerInstanceNonce -ne [string]$cp.BrokerInstanceNonce -or [int]$authenticated.Payload.AuthenticatedClientPid -ne $PID -or [Int64]$authenticated.Payload.AuthenticatedClientCreationFileTimeUtc -ne [Int64]$current.ProcessCreationFileTimeUtc) {
            throw 'Broker did not authenticate the exact live HGC client process.'
        }
        return [pscustomobject]@{Pipe=$pipe;BrokerInstanceId=[string]$cp.BrokerInstanceId;BrokerPid=$serverPid;BrokerIdentity=$actualServer;ClientIdentity=$current;HgcScriptPath=$hgcScript;Closed=$false}
    } catch {
        if($null -ne $pipe){$pipe.Dispose()}
        throw
    }
}
function Send-LocalAIProcessBrokerMessage {
    param([Parameter(Mandatory=$true)]$Connection,[Parameter(Mandatory=$true)][string]$MessageType,[Parameter(Mandatory=$true)][string]$MessageId,[Parameter(Mandatory=$true)]$Payload)
    if($null -eq $Connection -or [bool]$Connection.Closed -or -not $Connection.Pipe.IsConnected){throw 'ProcessBroker connection is not live.'}
    $message=New-LocalAIProcessBrokerMessage -MessageType $MessageType -MessageId $MessageId -Payload $Payload
    Write-LocalAIProcessBrokerFrame -Stream $Connection.Pipe -Message $message
}
function Receive-LocalAIProcessBrokerMessage {
    param([Parameter(Mandatory=$true)]$Connection,[string[]]$AllowedType=@())
    if($null -eq $Connection -or [bool]$Connection.Closed){throw 'ProcessBroker connection is closed.'}
    $message=Read-LocalAIProcessBrokerFrame -Stream $Connection.Pipe
    if($message.MessageType -eq 'BrokerRejected'){throw ('Broker rejected request: '+[string]$message.Payload.Reason)}
    if($AllowedType.Count -gt 0 -and [string]$message.MessageType -notin $AllowedType){throw ('Unexpected Broker response type: '+[string]$message.MessageType)}
    return $message
}
function ConvertFrom-LocalAIProcessBrokerObserverHandle {
    param([Parameter(Mandatory=$true)][Int64]$HandleValue,[Parameter(Mandatory=$true)][int]$AccessMask)
    if($AccessMask -ne 0x00101000 -or $HandleValue -le 0){throw 'Broker observer handle does not carry the exact restricted access mask.'}
    return [Microsoft.Win32.SafeHandles.SafeFileHandle]::new([IntPtr]::new($HandleValue),$true)
}
function Close-LocalAIProcessBrokerConnection {
    param($Connection)
    if($null -ne $Connection -and -not [bool]$Connection.Closed){
        $Connection.Closed=$true
        if($null -ne $Connection.Pipe){$Connection.Pipe.Dispose()}
    }
}
