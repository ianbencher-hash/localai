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
    Assert-LocalAIProcessBrokerMessage -Message $message -RawJson $json
    return $message
}
function Assert-LocalAIProcessBrokerMessage {
    param([Parameter(Mandatory=$true)]$Message,[string]$RawJson='')
    if([int]$Message.ProtocolVersion -ne $script:LocalAIProcessBrokerProtocolVersion){throw 'ProcessBroker protocol version mismatch.'}
    if([string]$Message.MessageType -notin @('BrokerChallenge','AuthenticateClient','Authenticated','PrepareContainedWorkload','PreparedContainedWorkload','ResumeBoundaryRecorded','ResumeResult','QueryWorkload','WorkloadEvidence','BrokerRejected','Ping','Pong','ShutdownForTest')){throw 'ProcessBroker message type is unsupported.'}
    $messageId=[string]$Message.MessageId
    $parsed=[Guid]::Empty
    if(-not [Guid]::TryParseExact($messageId,'N',[ref]$parsed)){throw 'ProcessBroker MessageId is missing or not a canonical GUID.'}
    if($null -eq $Message.PSObject.Properties['Payload'] -or $null -eq $Message.PSObject.Properties['PayloadSha256']){throw 'ProcessBroker frame requires a typed Payload and its canonical SHA-256.'}
    if([string]$Message.PayloadSha256 -notmatch '^[0-9a-f]{64}$'){throw 'ProcessBroker PayloadSha256 is invalid.'}
    $actualPayloadHash=Get-LocalAIProcessBrokerSha256 -Text (ConvertTo-LocalAIProcessBrokerCanonicalJson -Value $Message.Payload)
    if($actualPayloadHash -ne [string]$Message.PayloadSha256){throw 'ProcessBroker canonical payload SHA-256 mismatch.'}
    if(-not [string]::IsNullOrEmpty($RawJson)){
        $canonicalFrame=ConvertTo-LocalAIProcessBrokerCanonicalJson -Value ([ordered]@{
            ProtocolVersion=[int]$Message.ProtocolVersion;MessageType=[string]$Message.MessageType
            MessageId=$messageId;Payload=$Message.Payload;PayloadSha256=[string]$Message.PayloadSha256
        })
        if($canonicalFrame -cne $RawJson){throw 'ProcessBroker frame JSON is not in canonical form.'}
    }
}
function New-LocalAIProcessBrokerMessage {
    param([Parameter(Mandatory=$true)][string]$MessageType,[Parameter(Mandatory=$true)][string]$MessageId,[Parameter(Mandatory=$true)]$Payload)
    $message=[ordered]@{ProtocolVersion=$script:LocalAIProcessBrokerProtocolVersion;MessageType=$MessageType;MessageId=$MessageId;Payload=$Payload}
    $canonical=ConvertTo-LocalAIProcessBrokerCanonicalJson -Value $message
    return [pscustomobject]([ordered]@{ProtocolVersion=$script:LocalAIProcessBrokerProtocolVersion;MessageType=$MessageType;MessageId=$MessageId;Payload=$Payload;PayloadSha256=(Get-LocalAIProcessBrokerSha256 -Text (ConvertTo-LocalAIProcessBrokerCanonicalJson -Value $Payload))})
}


if(-not ('LocalAI.ProcessBroker.ProcessBrokerProtocolNative' -as [type])){
$nativeSource=@'
using System;
using System.IO;
using System.Text;
using System.Security.Principal;
using System.Security.Cryptography;
using System.ComponentModel;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;
namespace LocalAI.ProcessBroker {
 public sealed class ProcessBrokerProtocolPeerIdentity {
  public int ProcessId {get;set;}
  public long ProcessCreationFileTimeUtc {get;set;}
  public string OwnerSid {get;set;}
  public int SessionId {get;set;}
  public string ExecutablePath {get;set;}
  public string ExecutableSha256 {get;set;}
 }
 public static class ProcessBrokerProtocolNative {
  [StructLayout(LayoutKind.Sequential)] private struct FT { public uint Low,High; public long Value {get{return ((long)High<<32)|Low;}} }
  [StructLayout(LayoutKind.Sequential)] private struct TU { public IntPtr Sid; public uint Attributes; }
  [DllImport("kernel32.dll",SetLastError=true)] private static extern bool GetNamedPipeServerProcessId(SafePipeHandle h,out uint pid);
  [DllImport("kernel32.dll",SetLastError=true)] private static extern bool GetNamedPipeClientProcessId(SafePipeHandle h,out uint pid);
  [DllImport("kernel32.dll",SetLastError=true)] private static extern SafeFileHandle OpenProcess(uint a,bool i,uint p);
  [DllImport("kernel32.dll",SetLastError=true)] private static extern bool GetProcessTimes(SafeFileHandle p,out FT c,out FT e,out FT k,out FT u);
  [DllImport("kernel32.dll",SetLastError=true)] private static extern bool QueryFullProcessImageNameW(SafeFileHandle p,uint f,StringBuilder b,ref uint n);
  [DllImport("kernel32.dll",SetLastError=true)] private static extern bool ProcessIdToSessionId(uint p,out uint s);
  [DllImport("kernel32.dll",SetLastError=true)] private static extern bool OpenProcessToken(SafeFileHandle p,uint a,out SafeFileHandle t);
  [DllImport("advapi32.dll",SetLastError=true)] private static extern bool GetTokenInformation(SafeFileHandle t,int c,IntPtr b,int n,out int need);
  private static Exception Err(string m){return new Win32Exception(Marshal.GetLastWin32Error(),m);}
  public static int GetServerPid(SafePipeHandle h){uint p;if(!GetNamedPipeServerProcessId(h,out p))throw Err("GetNamedPipeServerProcessId failed.");return checked((int)p);}
  public static int GetClientPid(SafePipeHandle h){uint p;if(!GetNamedPipeClientProcessId(h,out p))throw Err("GetNamedPipeClientProcessId failed.");return checked((int)p);}
  private static string TokenSid(SafeFileHandle p){
   SafeFileHandle t;if(!OpenProcessToken(p,8,out t))throw Err("OpenProcessToken failed.");
   try {int n=0;GetTokenInformation(t,1,IntPtr.Zero,0,out n);if(n<=0)throw Err("GetTokenInformation size failed.");IntPtr b=Marshal.AllocHGlobal(n);
    try{if(!GetTokenInformation(t,1,b,n,out n))throw Err("GetTokenInformation failed.");TU u=(TU)Marshal.PtrToStructure(b,typeof(TU));return new SecurityIdentifier(u.Sid).Value;}finally{Marshal.FreeHGlobal(b);}
   } finally{t.Dispose();}
  }
  public static ProcessBrokerProtocolPeerIdentity GetIdentity(int pid){
   using(SafeFileHandle p=OpenProcess(0x1000,false,(uint)pid)){
    if(p==null||p.IsInvalid)throw Err("OpenProcess limited query failed.");
    FT c,e,k,u;if(!GetProcessTimes(p,out c,out e,out k,out u))throw Err("GetProcessTimes failed.");
    StringBuilder b=new StringBuilder(32768);uint n=(uint)b.Capacity;if(!QueryFullProcessImageNameW(p,0,b,ref n))throw Err("QueryFullProcessImageNameW failed.");
    uint session;if(!ProcessIdToSessionId((uint)pid,out session))throw Err("ProcessIdToSessionId failed.");
    string path=Path.GetFullPath(b.ToString());using(FileStream fs=new FileStream(path,FileMode.Open,FileAccess.Read,FileShare.ReadWrite|FileShare.Delete))using(SHA256 sha=SHA256.Create()){
     byte[] hash=sha.ComputeHash(fs);StringBuilder h=new StringBuilder();foreach(byte v in hash)h.Append(v.ToString("x2"));
     return new ProcessBrokerProtocolPeerIdentity{ProcessId=pid,ProcessCreationFileTimeUtc=c.Value,OwnerSid=TokenSid(p),SessionId=checked((int)session),ExecutablePath=path,ExecutableSha256=h.ToString()};
    }
   }
  }
  public static ProcessBrokerProtocolPeerIdentity GetCurrentIdentity(){return GetIdentity(System.Diagnostics.Process.GetCurrentProcess().Id);}
 }
}
'@
Add-Type -TypeDefinition $nativeSource -Language CSharp -ErrorAction Stop
}
){throw 'ProcessBroker PayloadSha256 is invalid.'}
    $actual=Get-LocalAIProcessBrokerSha256 -Text (ConvertTo-LocalAIProcessBrokerCanonicalJson -Value $Message.Payload)
    if($actual -ne [string]$Message.PayloadSha256){throw 'ProcessBroker canonical payload SHA-256 mismatch.'}
}
function New-LocalAIProcessBrokerMessage {
    param([Parameter(Mandatory=$true)][string]$MessageType,[Parameter(Mandatory=$true)][string]$MessageId,[Parameter(Mandatory=$true)]$Payload)
    $message=[ordered]@{ProtocolVersion=$script:LocalAIProcessBrokerProtocolVersion;MessageType=$MessageType;MessageId=$MessageId;Payload=$Payload}
    $canonical=ConvertTo-LocalAIProcessBrokerCanonicalJson -Value $message
    return [pscustomobject]([ordered]@{ProtocolVersion=$script:LocalAIProcessBrokerProtocolVersion;MessageType=$MessageType;MessageId=$MessageId;Payload=$Payload;PayloadSha256=(Get-LocalAIProcessBrokerSha256 -Text (ConvertTo-LocalAIProcessBrokerCanonicalJson -Value $Payload))})
}


if(-not ('LocalAI.ProcessBroker.ProcessBrokerProtocolNative' -as [type])){
$nativeSource=@'
using System;
using System.IO;
using System.Text;
using System.Security.Principal;
using System.Security.Cryptography;
using System.ComponentModel;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;
namespace LocalAI.ProcessBroker {
 public sealed class ProcessBrokerProtocolPeerIdentity {
  public int ProcessId {get;set;}
  public long ProcessCreationFileTimeUtc {get;set;}
  public string OwnerSid {get;set;}
  public int SessionId {get;set;}
  public string ExecutablePath {get;set;}
  public string ExecutableSha256 {get;set;}
 }
 public static class ProcessBrokerProtocolNative {
  [StructLayout(LayoutKind.Sequential)] private struct FT { public uint Low,High; public long Value {get{return ((long)High<<32)|Low;}} }
  [StructLayout(LayoutKind.Sequential)] private struct TU { public IntPtr Sid; public uint Attributes; }
  [DllImport("kernel32.dll",SetLastError=true)] private static extern bool GetNamedPipeServerProcessId(SafePipeHandle h,out uint pid);
  [DllImport("kernel32.dll",SetLastError=true)] private static extern bool GetNamedPipeClientProcessId(SafePipeHandle h,out uint pid);
  [DllImport("kernel32.dll",SetLastError=true)] private static extern SafeFileHandle OpenProcess(uint a,bool i,uint p);
  [DllImport("kernel32.dll",SetLastError=true)] private static extern bool GetProcessTimes(SafeFileHandle p,out FT c,out FT e,out FT k,out FT u);
  [DllImport("kernel32.dll",SetLastError=true)] private static extern bool QueryFullProcessImageNameW(SafeFileHandle p,uint f,StringBuilder b,ref uint n);
  [DllImport("kernel32.dll",SetLastError=true)] private static extern bool ProcessIdToSessionId(uint p,out uint s);
  [DllImport("kernel32.dll",SetLastError=true)] private static extern bool OpenProcessToken(SafeFileHandle p,uint a,out SafeFileHandle t);
  [DllImport("advapi32.dll",SetLastError=true)] private static extern bool GetTokenInformation(SafeFileHandle t,int c,IntPtr b,int n,out int need);
  private static Exception Err(string m){return new Win32Exception(Marshal.GetLastWin32Error(),m);}
  public static int GetServerPid(SafePipeHandle h){uint p;if(!GetNamedPipeServerProcessId(h,out p))throw Err("GetNamedPipeServerProcessId failed.");return checked((int)p);}
  public static int GetClientPid(SafePipeHandle h){uint p;if(!GetNamedPipeClientProcessId(h,out p))throw Err("GetNamedPipeClientProcessId failed.");return checked((int)p);}
  private static string TokenSid(SafeFileHandle p){
   SafeFileHandle t;if(!OpenProcessToken(p,8,out t))throw Err("OpenProcessToken failed.");
   try {int n=0;GetTokenInformation(t,1,IntPtr.Zero,0,out n);if(n<=0)throw Err("GetTokenInformation size failed.");IntPtr b=Marshal.AllocHGlobal(n);
    try{if(!GetTokenInformation(t,1,b,n,out n))throw Err("GetTokenInformation failed.");TU u=(TU)Marshal.PtrToStructure(b,typeof(TU));return new SecurityIdentifier(u.Sid).Value;}finally{Marshal.FreeHGlobal(b);}
   } finally{t.Dispose();}
  }
  public static ProcessBrokerProtocolPeerIdentity GetIdentity(int pid){
   using(SafeFileHandle p=OpenProcess(0x1000,false,(uint)pid)){
    if(p==null||p.IsInvalid)throw Err("OpenProcess limited query failed.");
    FT c,e,k,u;if(!GetProcessTimes(p,out c,out e,out k,out u))throw Err("GetProcessTimes failed.");
    StringBuilder b=new StringBuilder(32768);uint n=(uint)b.Capacity;if(!QueryFullProcessImageNameW(p,0,b,ref n))throw Err("QueryFullProcessImageNameW failed.");
    uint session;if(!ProcessIdToSessionId((uint)pid,out session))throw Err("ProcessIdToSessionId failed.");
    string path=Path.GetFullPath(b.ToString());using(FileStream fs=new FileStream(path,FileMode.Open,FileAccess.Read,FileShare.ReadWrite|FileShare.Delete))using(SHA256 sha=SHA256.Create()){
     byte[] hash=sha.ComputeHash(fs);StringBuilder h=new StringBuilder();foreach(byte v in hash)h.Append(v.ToString("x2"));
     return new ProcessBrokerProtocolPeerIdentity{ProcessId=pid,ProcessCreationFileTimeUtc=c.Value,OwnerSid=TokenSid(p),SessionId=checked((int)session),ExecutablePath=path,ExecutableSha256=h.ToString()};
    }
   }
  }
  public static ProcessBrokerProtocolPeerIdentity GetCurrentIdentity(){return GetIdentity(System.Diagnostics.Process.GetCurrentProcess().Id);}
 }
}
'@
Add-Type -TypeDefinition $nativeSource -Language CSharp -ErrorAction Stop
}
