# LocalAI ProcessBroker fixed version-1 protocol.
# This file is loaded only by the HGC client or Broker host. It does not expose
# a configurable endpoint or arbitrary process-launch abstraction.
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$script:LocalAIProcessBrokerPipeName = 'LocalAI.ProcessBroker.v1'
$script:LocalAIProcessBrokerProtocolVersion = 1
$script:LocalAIProcessBrokerMaximumMessageBytes = 65536

function ConvertTo-LocalAIProcessBrokerCanonicalValue {
    param([AllowNull()]$Value)
    if ($null -eq $Value) { return $null }
    if ($Value -is [string] -or $Value -is [ValueType]) { return $Value }
    if ($Value -is [System.Collections.IDictionary]) {
        $ordered=[ordered]@{}
        foreach($key in @($Value.Keys | ForEach-Object {[string]$_} | Sort-Object -CaseSensitive)) {
            $ordered[$key]=ConvertTo-LocalAIProcessBrokerCanonicalValue -Value $Value[$key]
        }
        return $ordered
    }
    if ($Value -is [System.Collections.IEnumerable]) {
        $items=New-Object System.Collections.ArrayList
        foreach($item in $Value){[void]$items.Add((ConvertTo-LocalAIProcessBrokerCanonicalValue -Value $item))}
        return ,([object[]]$items.ToArray())
    }
    $orderedObject=[ordered]@{}
    foreach($property in @($Value.PSObject.Properties | Where-Object {$_.MemberType -in @('NoteProperty','Property')} | Sort-Object Name -CaseSensitive)){
        $orderedObject[[string]$property.Name]=ConvertTo-LocalAIProcessBrokerCanonicalValue -Value $property.Value
    }
    return $orderedObject
}
function ConvertTo-LocalAIProcessBrokerCanonicalJson {
    param([Parameter(Mandatory=$true)][AllowNull()]$Value)
    return (ConvertTo-Json -InputObject (ConvertTo-LocalAIProcessBrokerCanonicalValue -Value $Value) -Depth 32 -Compress)
}
function Get-LocalAIProcessBrokerSha256 {
    param([Parameter(Mandatory=$true)][AllowEmptyString()][string]$Text)
    $sha=[System.Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($Text)))).Replace('-','').ToLowerInvariant() }
    finally { $sha.Dispose() }
}
function Write-LocalAIProcessBrokerFrame {
    param([Parameter(Mandatory=$true)][System.IO.Stream]$Stream,[Parameter(Mandatory=$true)]$Message)
    $json=ConvertTo-LocalAIProcessBrokerCanonicalJson -Value $Message
    $bytes=(New-Object System.Text.UTF8Encoding($false)).GetBytes($json)
    if($bytes.Length -lt 2 -or $bytes.Length -gt $script:LocalAIProcessBrokerMaximumMessageBytes){throw 'ProcessBroker protocol frame length is outside the fixed limit.'}
    $prefix=[BitConverter]::GetBytes([int]$bytes.Length)
    $Stream.Write($prefix,0,4)
    $Stream.Write($bytes,0,$bytes.Length)
    $Stream.Flush()
}
function Read-LocalAIProcessBrokerExact {
    param([Parameter(Mandatory=$true)][System.IO.Stream]$Stream,[Parameter(Mandatory=$true)][int]$Count)
    $bytes=New-Object byte[] $Count
    $offset=0
    while($offset -lt $Count){
        $read=$Stream.Read($bytes,$offset,$Count-$offset)
        if($read -le 0){throw 'ProcessBroker IPC disconnected during a framed message.'}
        $offset+=$read
    }
    return ,$bytes
}
function Read-LocalAIProcessBrokerFrame {
    param([Parameter(Mandatory=$true)][System.IO.Stream]$Stream)
    $prefix=Read-LocalAIProcessBrokerExact -Stream $Stream -Count 4
    $length=[BitConverter]::ToInt32($prefix,0)
    if($length -lt 2 -or $length -gt $script:LocalAIProcessBrokerMaximumMessageBytes){throw 'ProcessBroker IPC frame length is invalid or exceeds 64 KiB.'}
    $bytes=Read-LocalAIProcessBrokerExact -Stream $Stream -Count $length
    $json=(New-Object System.Text.UTF8Encoding($false,$true)).GetString($bytes)
    $message=ConvertFrom-Json -InputObject $json -ErrorAction Stop
    Assert-LocalAIProcessBrokerMessage -Message $message
    return $message
}
function Assert-LocalAIProcessBrokerMessage {
    param([Parameter(Mandatory=$true)]$Message)
    if([int]$Message.ProtocolVersion -ne $script:LocalAIProcessBrokerProtocolVersion){throw 'ProcessBroker protocol version mismatch.'}
    if([string]$Message.MessageType -notin @('BrokerChallenge','AuthenticateClient','Authenticated','PrepareContainedWorkload','PreparedContainedWorkload','ResumeBoundaryRecorded','ResumeResult','QueryWorkload','WorkloadEvidence','BrokerRejected','Ping','Pong','ShutdownForTest')){throw 'ProcessBroker message type is unsupported.'}
    $messageId=[string]$Message.MessageId
    $parsed=[Guid]::Empty
    if(-not [Guid]::TryParseExact($messageId,'N',[ref]$parsed)){throw 'ProcessBroker MessageId is missing or not a canonical GUID.'}
}
function New-LocalAIProcessBrokerMessage {
    param([Parameter(Mandatory=$true)][string]$MessageType,[Parameter(Mandatory=$true)][string]$MessageId,[Parameter(Mandatory=$true)]$Payload)
    $message=[ordered]@{ProtocolVersion=$script:LocalAIProcessBrokerProtocolVersion;MessageType=$MessageType;MessageId=$MessageId;Payload=$Payload}
    $canonical=ConvertTo-LocalAIProcessBrokerCanonicalJson -Value $message
    return [pscustomobject]([ordered]@{ProtocolVersion=$script:LocalAIProcessBrokerProtocolVersion;MessageType=$MessageType;MessageId=$MessageId;Payload=$Payload;PayloadSha256=(Get-LocalAIProcessBrokerSha256 -Text (ConvertTo-LocalAIProcessBrokerCanonicalJson -Value $Payload))})
}
