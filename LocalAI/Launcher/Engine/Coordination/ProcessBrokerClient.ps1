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


if(-not ('LocalAI.ProcessBroker.ProcessBrokerObserverNative' -as [type])){
$observerSource=@'
using System;
using System.IO;
using System.Text;
using System.Security.Principal;
using System.Security.Cryptography;
using System.ComponentModel;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;
namespace LocalAI.ProcessBroker {
 public sealed class ProcessBrokerObserverIdentity {
  public int ProcessId {get;set;}
  public long ProcessCreationFileTimeUtc {get;set;}
  public string OwnerSid {get;set;}
  public int SessionId {get;set;}
  public string ExecutablePath {get;set;}
  public string ExecutableSha256 {get;set;}
 }
 public static class ProcessBrokerObserverNative {
  private const uint WAIT_OBJECT_0=0, WAIT_TIMEOUT=258;
  [StructLayout(LayoutKind.Sequential)] private struct FT {public uint Low,High;public long Value{get{return ((long)High<<32)|Low;}}}
  [StructLayout(LayoutKind.Sequential)] private struct TU {public IntPtr Sid;public uint Attributes;}
  [DllImport("kernel32.dll",SetLastError=true)] private static extern uint WaitForSingleObject(SafeFileHandle h,uint ms);
  [DllImport("kernel32.dll",SetLastError=true)] private static extern bool GetExitCodeProcess(SafeFileHandle h,out uint code);
  [DllImport("kernel32.dll",SetLastError=true)] private static extern uint GetProcessId(SafeFileHandle h);
  [DllImport("kernel32.dll",SetLastError=true)] private static extern bool GetProcessTimes(SafeFileHandle p,out FT c,out FT e,out FT k,out FT u);
  [DllImport("kernel32.dll",SetLastError=true)] private static extern bool QueryFullProcessImageNameW(SafeFileHandle p,uint flags,StringBuilder path,ref uint size);
  [DllImport("kernel32.dll",SetLastError=true)] private static extern bool ProcessIdToSessionId(uint pid,out uint session);
  [DllImport("kernel32.dll",SetLastError=true)] private static extern bool OpenProcessToken(SafeFileHandle process,uint access,out SafeFileHandle token);
  [DllImport("advapi32.dll",SetLastError=true)] private static extern bool GetTokenInformation(SafeFileHandle token,int infoClass,IntPtr buffer,int length,out int needed);
  private static Exception Err(string message){return new Win32Exception(Marshal.GetLastWin32Error(),message);}
  private static string GetSid(SafeFileHandle process){
   SafeFileHandle token;if(!OpenProcessToken(process,8,out token))throw Err("OpenProcessToken on restricted observer failed.");
   try{int n=0;GetTokenInformation(token,1,IntPtr.Zero,0,out n);if(n<=0)throw Err("GetTokenInformation TokenUser size failed.");IntPtr b=Marshal.AllocHGlobal(n);
    try{if(!GetTokenInformation(token,1,b,n,out n))throw Err("GetTokenInformation TokenUser failed.");TU u=(TU)Marshal.PtrToStructure(b,typeof(TU));return new SecurityIdentifier(u.Sid).Value;}finally{Marshal.FreeHGlobal(b);}
   }finally{token.Dispose();}
  }
  public static int WaitState(SafeFileHandle process){uint result=WaitForSingleObject(process,0);if(result==WAIT_OBJECT_0)return 1;if(result==WAIT_TIMEOUT)return 0;throw Err("WaitForSingleObject on restricted observer failed.");}
  public static uint GetExitCode(SafeFileHandle process){uint code;if(!GetExitCodeProcess(process,out code))throw Err("GetExitCodeProcess on restricted observer failed.");return code;}
  public static ProcessBrokerObserverIdentity GetIdentity(SafeFileHandle process){
   int pid=checked((int)GetProcessId(process));FT c,e,k,u;if(!GetProcessTimes(process,out c,out e,out k,out u))throw Err("GetProcessTimes on restricted observer failed.");
   StringBuilder path=new StringBuilder(32768);uint n=(uint)path.Capacity;if(!QueryFullProcessImageNameW(process,0,path,ref n))throw Err("QueryFullProcessImageNameW on restricted observer failed.");
   uint session;if(!ProcessIdToSessionId((uint)pid,out session))throw Err("ProcessIdToSessionId on restricted observer failed.");
   string full=Path.GetFullPath(path.ToString());using(FileStream fs=new FileStream(full,FileMode.Open,FileAccess.Read,FileShare.ReadWrite|FileShare.Delete))using(SHA256 sha=SHA256.Create()){
    byte[] bytes=sha.ComputeHash(fs);StringBuilder hash=new StringBuilder();foreach(byte value in bytes)hash.Append(value.ToString("x2"));
    return new ProcessBrokerObserverIdentity{ProcessId=pid,ProcessCreationFileTimeUtc=c.Value,OwnerSid=GetSid(process),SessionId=checked((int)session),ExecutablePath=full,ExecutableSha256=hash.ToString()};
   }
  }
 }
}
'@
Add-Type -TypeDefinition $observerSource -Language CSharp -ErrorAction Stop
}
function Get-LocalAIProcessBrokerObserverIdentity {
    param([Parameter(Mandatory=$true)][Microsoft.Win32.SafeHandles.SafeFileHandle]$ObserverHandle)
    return [LocalAI.ProcessBroker.ProcessBrokerObserverNative]::GetIdentity($ObserverHandle)
}
function Test-LocalAIProcessBrokerObserverExited {
    param([Parameter(Mandatory=$true)][Microsoft.Win32.SafeHandles.SafeFileHandle]$ObserverHandle)
    return ([LocalAI.ProcessBroker.ProcessBrokerObserverNative]::WaitState($ObserverHandle) -eq 1)
}
function Get-LocalAIProcessBrokerObserverExitCode {
    param([Parameter(Mandatory=$true)][Microsoft.Win32.SafeHandles.SafeFileHandle]$ObserverHandle)
    if(-not (Test-LocalAIProcessBrokerObserverExited -ObserverHandle $ObserverHandle)){throw 'Exact observer handle does not yet signal process exit.'}
    return [UInt32][LocalAI.ProcessBroker.ProcessBrokerObserverNative]::GetExitCode($ObserverHandle)
}
