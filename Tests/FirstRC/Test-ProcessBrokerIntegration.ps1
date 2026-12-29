[CmdletBinding()]
param()
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$script:AssertionCount=0
$script:PointResults=New-Object System.Collections.ArrayList
$script:Stopped=$false
$script:PowerShellExe=Join-Path $PSHOME 'powershell.exe'
$script:RepoRoot=[IO.Path]::GetFullPath($env:GITHUB_WORKSPACE)
$script:CoordinationRoot=Join-Path $script:RepoRoot 'LocalAI\Launcher\Engine\Coordination'
$script:BrokerHostPath=Join-Path $script:CoordinationRoot 'ProcessBrokerHost.ps1'
$script:FactoryPath=Join-Path $script:CoordinationRoot 'ProcessFactory.ps1'
$script:WorkerPath=Join-Path $env:RUNNER_TEMP 'P6B_T36_HgcWorker.ps1'
$script:ShimSourcePath=Join-Path $script:RepoRoot 'Tests\FirstRC\Native\ProcessBrokerBoundaryShim.c'
$script:SummaryPath=$env:GITHUB_STEP_SUMMARY
$script:Point1CheckpointOnly=(
 $env:GITHUB_ACTIONS -eq 'true' -and
 $env:GITHUB_EVENT_NAME -eq 'pull_request' -and
 $env:GITHUB_HEAD_REF -in @('first-rc-p6b-t36-staging-2026-12-29','first-rc-hgc-nullstring-fix-2026-12-29')
)
function Assert-T36 {param([bool]$Condition,[string]$Message);$script:AssertionCount++;if(-not $Condition){throw('T36_ASSERTION_FAILED: '+$Message)};Write-Host('T36_ASSERTION_PASS: '+$Message)}
$outerHarnessTokens=$null;$outerHarnessParseErrors=$null
[void][System.Management.Automation.Language.Parser]::ParseFile($PSCommandPath,[ref]$outerHarnessTokens,[ref]$outerHarnessParseErrors)
Assert-T36 ($outerHarnessParseErrors.Count -eq 0) 'T36 outer integration harness parses independently under Windows PowerShell 5.1'
function Get-FileSha256 {param([string]$Path);if([string]::IsNullOrWhiteSpace($Path)-or -not(Test-Path -LiteralPath $Path -PathType Leaf)){return ''};return(Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()}
function Read-JsonLines {param([string]$Path);if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){return ,@()};$items=New-Object System.Collections.ArrayList;foreach($line in @(Get-Content -LiteralPath $Path -Encoding UTF8)){if(-not [string]::IsNullOrWhiteSpace([string]$line)){[void]$items.Add(($line|ConvertFrom-Json -ErrorAction Stop))}};return ,$items.ToArray()}
function Read-JsonFile {param([string]$Path);if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){return $null};return(Get-Content -LiteralPath $Path -Raw -Encoding UTF8|ConvertFrom-Json -ErrorAction Stop)}
function Get-T36Property {param($Object,[string]$Name,$Default=$null);if($null -eq $Object){return $Default};$p=$Object.PSObject.Properties[$Name];if($null -eq $p){return $Default};return $p.Value}
function Quote-ProcessArgument {param([string]$Value);return('"'+$Value.Replace('"','\"')+'"')}
function Start-RunnerChild {param([string[]]$Arguments,[string]$StdoutPath,[string]$StderrPath);$line=(@($Arguments|ForEach-Object{Quote-ProcessArgument ([string]$_)}) -join ' ');return(Start-Process -FilePath $script:PowerShellExe -ArgumentList $line -PassThru -RedirectStandardOutput $StdoutPath -RedirectStandardError $StderrPath -WindowStyle Hidden)}
function Wait-RunnerChild {param([System.Diagnostics.Process]$Process,[int]$TimeoutSeconds=40,[string]$Role='child');if(-not $Process.WaitForExit($TimeoutSeconds*1000)){throw('T36_TIMEOUT: '+$Role+' did not exit within '+$TimeoutSeconds+' seconds.')};$Process.Refresh();return [int]$Process.ExitCode}
function Get-T36ProcessTerminationEvidence {
 param([Parameter(Mandatory=$true)][System.Diagnostics.Process]$Process,[Parameter(Mandatory=$true)][IntPtr]$CapturedHandle,[Parameter(Mandatory=$true)][int]$ExpectedProcessId,[Parameter(Mandatory=$true)][string]$HandleCapturePhase,[Parameter(Mandatory=$true)][bool]$HandleCaptureHasExited,[int]$TimeoutSeconds=20)
 if($null -eq $Process){throw 'T36 retained Broker Process object is null.'}
 $retainedPid=[int]$Process.Id
 if($retainedPid -ne $ExpectedProcessId){throw ('T36 retained Broker Process object PID changed: expected='+$ExpectedProcessId+' actual='+$retainedPid)}
 if($CapturedHandle -eq [IntPtr]::Zero){throw 'T36 cached Broker process handle is zero.'}
 if($HandleCaptureHasExited){throw 'T36 cached Broker process handle was not captured while HasExited=false.'}
 $waitMilliseconds=[int]($TimeoutSeconds*1000)
 $waitCompleted=$false
 try{$waitCompleted=[bool]$Process.WaitForExit($waitMilliseconds)}catch{throw ('T36 retained Broker Process.WaitForExit(timeout) failed: '+$_.Exception.Message)}
 if(-not $waitCompleted){throw ('T36 retained Broker Process did not exit within '+$TimeoutSeconds+' seconds; PID='+$retainedPid)}
 try{[void]$Process.WaitForExit();$Process.Refresh()}catch{throw ('T36 retained Broker Process.WaitForExit() finalization failed: '+$_.Exception.Message)}
 $hasExitedBeforeQuery=$false
 try{$hasExitedBeforeQuery=[bool]$Process.HasExited}catch{throw ('T36 retained Broker Process.HasExited read failed before retained-handle query: '+$_.Exception.Message)}
 if(-not $hasExitedBeforeQuery){throw ('T36 retained Broker Process still reports HasExited=false after WaitForExit; PID='+$retainedPid)}
 if($null -eq ('LocalAI.T36.ProcessHandleExitCodeNative' -as [type])){
  $nativeSource=@'
using System;
using System.Runtime.InteropServices;
namespace LocalAI.T36 {
 public static class ProcessHandleExitCodeNative {
  [DllImport("kernel32.dll", SetLastError = true)]
  public static extern UInt32 GetProcessId(IntPtr hProcess);
  [DllImport("kernel32.dll", SetLastError = true)]
  [return: MarshalAs(UnmanagedType.Bool)]
  public static extern bool GetExitCodeProcess(IntPtr hProcess, out UInt32 lpExitCode);
 }
}
'@
  try{[void](Add-Type -TypeDefinition $nativeSource -Language CSharp -ErrorAction Stop)}catch{throw ('T36 retained-handle Win32 declarations could not be loaded: '+$_.Exception.Message)}
 }
 $handleProcessId=[UInt32]0
 try{$handleProcessId=[LocalAI.T36.ProcessHandleExitCodeNative]::GetProcessId($CapturedHandle)}catch{throw ('T36 GetProcessId failed on the cached original Broker process handle: '+$_.Exception.Message)}
 if($handleProcessId -eq [UInt32]0){
  $win32Error=[System.Runtime.InteropServices.Marshal]::GetLastWin32Error()
  throw ('T36 GetProcessId returned zero for the cached original Broker process handle; Win32Error='+$win32Error)
 }
 if([UInt64]$handleProcessId -ne [UInt64]$ExpectedProcessId){throw ('T36 cached Broker process handle PID mismatch: expected='+$ExpectedProcessId+' actual='+$handleProcessId)}
 $exitCodeValue=[UInt32]0
 $exitCodeQuerySucceeded=$false
 try{$exitCodeQuerySucceeded=[bool][LocalAI.T36.ProcessHandleExitCodeNative]::GetExitCodeProcess($CapturedHandle,[ref]$exitCodeValue)}catch{throw ('T36 GetExitCodeProcess failed on the cached original Broker process handle: '+$_.Exception.Message)}
 if(-not $exitCodeQuerySucceeded){
  $win32Error=[System.Runtime.InteropServices.Marshal]::GetLastWin32Error()
  throw ('T36 GetExitCodeProcess returned FALSE for the cached original Broker process handle; Win32Error='+$win32Error)
 }
 try{$Process.Refresh()}catch{throw ('T36 retained Broker Process.Refresh() failed after GetExitCodeProcess: '+$_.Exception.Message)}
 $finalRetainedPid=[int]$Process.Id
 if($finalRetainedPid -ne $ExpectedProcessId){throw ('T36 retained Broker Process object PID changed after handle query: expected='+$ExpectedProcessId+' actual='+$finalRetainedPid)}
 $hasExitedAfterQuery=$false
 try{$hasExitedAfterQuery=[bool]$Process.HasExited}catch{throw ('T36 retained Broker Process.HasExited read failed after retained-handle query: '+$_.Exception.Message)}
 if(-not $hasExitedAfterQuery){throw ('T36 retained Broker Process reports HasExited=false after GetExitCodeProcess; PID='+$finalRetainedPid)}
 return [pscustomobject]@{ProcessId=$retainedPid;HandleProcessId=[UInt32]$handleProcessId;HasExited=$true;ExitCode=[UInt32]$exitCodeValue;ExitCodeType=$exitCodeValue.GetType().FullName;WaitForExitCompleted=$true;HandleCapturePhase=$HandleCapturePhase;HandleCaptureHasExited=$HandleCaptureHasExited;EvidenceSource='Original retained System.Diagnostics.Process object plus cached Handle captured while HasExited=false; GetProcessId(cached handle) matched original Broker PID; GetExitCodeProcess(cached handle); WaitForExit(timeout), WaitForExit(), HasExited before and after query'}
}
function Initialize-VsX64Compiler {
 $pf=[Environment]::GetFolderPath([Environment+SpecialFolder]::ProgramFilesX86)
 $vswhere=Join-Path $pf 'Microsoft Visual Studio\Installer\vswhere.exe'
 Assert-T36 (Test-Path -LiteralPath $vswhere -PathType Leaf) 'vswhere is present on the Windows runner'
 $installation=& $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
 if($LASTEXITCODE -ne 0-or[string]::IsNullOrWhiteSpace([string]$installation)){throw 'MSVC x64 C++ build-tools component not found through vswhere.'}
 $vsDevCmd=Join-Path ([string]$installation) 'Common7\Tools\VsDevCmd.bat'
 Assert-T36 (Test-Path -LiteralPath $vsDevCmd -PathType Leaf) 'Visual Studio VsDevCmd.bat exists'
 $cmd='call "'+$vsDevCmd+'" -no_logo -arch=x64 -host_arch=x64 >nul && set'
 $lines=& $env:ComSpec /d /s /c $cmd
 if($LASTEXITCODE -ne 0){throw 'VsDevCmd.bat failed to initialize x64 compiler environment.'}
 foreach($line in @($lines)){if([string]$line -match '^([A-Za-z_][A-Za-z0-9_]*)=(.*)$'){[Environment]::SetEnvironmentVariable($matches[1],$matches[2],'Process')}}
 $root=Join-Path ([string]$installation) 'VC\Tools\MSVC'
 $toolset=Get-ChildItem -LiteralPath $root -Directory|Sort-Object Name -Descending|Select-Object -First 1
 if($null -eq $toolset){throw 'No MSVC toolset found.'}
 $cl=Join-Path $toolset.FullName 'bin\Hostx64\x64\cl.exe'
 Assert-T36 (Test-Path -LiteralPath $cl -PathType Leaf) 'MSVC Hostx64 x64 cl.exe is present'
 return [pscustomobject]@{Vswhere=$vswhere;InstallationPath=[string]$installation;Toolset=[string]$toolset.Name;ClPath=$cl}
}
function Compile-T36Shim {
 param([string]$CaseRoot)
 $dll=Join-Path $CaseRoot 'ProcessBrokerBoundaryShim.dll'
 if(-not(Test-Path -LiteralPath $script:ShimSourcePath -PathType Leaf)){throw 'Authorized native shim source is missing.'}
 Push-Location $CaseRoot
 try{& $script:ClPath /nologo /W4 /LD /TC /DUNICODE /D_UNICODE $script:ShimSourcePath '/link' ('/OUT:'+$dll) *> (Join-Path $CaseRoot 'cl.log');$exit=[int]$LASTEXITCODE}finally{Pop-Location}
 if($exit -ne 0-or -not(Test-Path -LiteralPath $dll -PathType Leaf)){throw('MSVC native shim compilation failed: '+$exit+'. '+(Get-Content -LiteralPath (Join-Path $CaseRoot 'cl.log') -Raw -ErrorAction SilentlyContinue))}
 $bytes=[IO.File]::ReadAllBytes($dll);if($bytes.Length -lt 256){throw 'Compiled shim DLL is unexpectedly small.'}
 $offset=[BitConverter]::ToInt32($bytes,0x3c)
 if($offset -lt 0-or($offset+6) -ge $bytes.Length){throw 'Compiled shim PE header offset is invalid.'}
 Assert-T36 ([BitConverter]::ToUInt32($bytes,$offset) -eq 0x00004550-and[BitConverter]::ToUInt16($bytes,$offset+4) -eq 0x8664) 'Compiled shim is a valid x64 PE DLL'
 return [pscustomobject]@{Path=$dll;Sha256=(Get-FileSha256 $dll);CompileExitCode=$exit}
}
function New-T36CaseRoot {param([int]$Point,[string]$Phase);$p=Join-Path $env:RUNNER_TEMP ('P6B_T36_'+$Phase+'_'+$Point+'_'+[Guid]::NewGuid().ToString('N'));New-Item -ItemType Directory -Path $p -Force|Out-Null;return $p}
function Test-T36NullStringFileReplaceBinding {
 param([Parameter(Mandatory=$true)][string]$CaseRoot)
 $probeRoot=[System.IO.Path]::GetFullPath((Join-Path $CaseRoot 'NullStringFileReplaceBinding'))
 New-Item -ItemType Directory -Path $probeRoot -Force|Out-Null
 $bareNullSource=Join-Path $probeRoot 'bare-null-source.tmp'
 $bareNullDestination=Join-Path $probeRoot 'bare-null-destination.json'
 $bareNullBackup=Join-Path $probeRoot 'bare-null-backup.json'
 $bareNullSourceContent='bare-null-source-content'
 $bareNullDestinationContent='bare-null-destination-content'
 [System.IO.File]::WriteAllText($bareNullSource,$bareNullSourceContent)
 [System.IO.File]::WriteAllText($bareNullDestination,$bareNullDestinationContent)
 $bareNullException=$null
 try{[System.IO.File]::Replace($bareNullSource,$bareNullDestination,$null)}catch{$bareNullException=$_.Exception}
 Assert-T36 ($null -ne $bareNullException) 'Windows PowerShell 5.1: File.Replace rejects a bare $null backup argument'
 $bareNullCause=$bareNullException.GetBaseException()
 Assert-T36 ($bareNullCause -is [System.ArgumentException]) 'Bare $null File.Replace failure is an invalid-path argument rejection'
 Assert-T36 ([System.IO.File]::Exists($bareNullSource) -and [System.IO.File]::Exists($bareNullDestination)) 'Bare $null failure leaves disposable source and destination files in place'
 Assert-T36 ([System.IO.File]::ReadAllText($bareNullSource) -ceq $bareNullSourceContent -and [System.IO.File]::ReadAllText($bareNullDestination) -ceq $bareNullDestinationContent) 'Bare $null failure leaves both disposable file contents unchanged'
 Assert-T36 (-not [System.IO.File]::Exists($bareNullBackup)) 'Bare $null failure creates no backup file'
 $nullStringSource=Join-Path $probeRoot 'nullstring-source.tmp'
 $nullStringDestination=Join-Path $probeRoot 'nullstring-destination.json'
 $nullStringBackup=Join-Path $probeRoot 'nullstring-backup.json'
 $nullStringSourceContent='nullstring-source-content'
 [System.IO.File]::WriteAllText($nullStringSource,$nullStringSourceContent)
 [System.IO.File]::WriteAllText($nullStringDestination,'nullstring-destination-content')
 try{[System.IO.File]::Replace($nullStringSource,$nullStringDestination,[System.Management.Automation.Language.NullString]::Value)}
 catch{throw('T36 NullString.Value File.Replace control failed: '+$_.Exception.ToString())}
 Assert-T36 (-not [System.IO.File]::Exists($nullStringSource) -and [System.IO.File]::Exists($nullStringDestination)) 'NullString.Value replacement consumes source and preserves destination path'
 Assert-T36 ([System.IO.File]::ReadAllText($nullStringDestination) -ceq $nullStringSourceContent) 'NullString.Value replacement writes the source content to destination'
 Assert-T36 (-not [System.IO.File]::Exists($nullStringBackup)) 'NullString.Value replacement creates no backup file'
 Write-Host ('T36_NULLSTRING_BINDING_PROBE: bare-null inner exception='+$bareNullCause.GetType().FullName+'; message='+$bareNullCause.Message+'; NullString.Value replacement=success; backup=absent; probeRoot='+$probeRoot)
}
function Set-T36CaseEnvironment {
 param([string]$CaseRoot,[string]$ShimPath)
 $env:GITHUB_ACTIONS='true';$env:LOCALAI_P6B_TEST_HARNESS='1'
 Remove-Item Env:LOCALAI_P6B_TESTHARNESS_SWITCH -ErrorAction SilentlyContinue
 $env:LOCALAI_P6B_CASE_ROOT=$CaseRoot;$env:LOCALAI_P6B_NATIVE_BOUNDARY_SHIM_PATH=$ShimPath
 $env:LOCALAI_P6B_BOUNDARY_EVIDENCE_PATH=Join-Path $CaseRoot 'native-boundary-evidence.jsonl'
 $env:LOCALAI_P6B_BOUNDARY_OBSERVER_PID=[string]$PID;$env:LOCALAI_P6B_TEST_HGC_LOSS_STAGE='0'
}
function Clear-T36WorkerEnvironment {Remove-Item Env:LOCALAI_P6B_WORKER_CONFIG_PATH -ErrorAction SilentlyContinue;Remove-Item Env:LOCALAI_P6B_TEST_HGC_LOSS_STAGE -ErrorAction SilentlyContinue}
function Start-T36Broker {
 param([string]$CaseRoot,[string]$ShimPath,[int]$FaultPoint=0,[int]$HgcLossPoint=0)
 $root=Join-Path $CaseRoot 'broker';New-Item -ItemType Directory -Path $root -Force|Out-Null
 $stdout=Join-Path $CaseRoot 'broker.stdout.log';$stderr=Join-Path $CaseRoot 'broker.stderr.log'
 $cmdArgs=@('-NoLogo','-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-File',$script:BrokerHostPath,'-TestHarness','-TestRoot',$root,'-BoundaryShimPath',$ShimPath,'-FaultPoint',[string]$FaultPoint,'-HgcLossPoint',[string]$HgcLossPoint)
 $process=$null
 $processHandle=[IntPtr]::Zero
 $capturePhase='not captured'
 $captureHasExited=$true
 try{
  $process=Start-RunnerChild -Arguments $cmdArgs -StdoutPath $stdout -StderrPath $stderr
  $process.Refresh()
  if($process.HasExited){throw ('Broker exited before original process handle capture; PID='+$process.Id+'. '+(Get-Content -LiteralPath $stderr -Raw -ErrorAction SilentlyContinue))}
  $captureHasExited=[bool]$process.HasExited
  if($captureHasExited){throw ('Broker no longer alive at original process handle capture; PID='+$process.Id)}
  try{$processHandle=[IntPtr]$process.Handle}catch{throw ('Could not capture original Broker Process.Handle while process was alive; PID='+$process.Id+': '+$_.Exception.Message)}
  if($processHandle -eq [IntPtr]::Zero){throw ('Original Broker Process.Handle was zero while process was alive; PID='+$process.Id)}
  $capturePhase='immediately after Start-RunnerChild; original Process.Handle acquired while HasExited=false'
  $process.Refresh()
  if($process.HasExited){throw ('Broker exited during original handle capture; PID='+$process.Id)}
  Write-Host ('T36_BROKER_HANDLE_CAPTURE: phase='+$capturePhase+'; PID='+[string]$process.Id+'; HasExitedAtCapture='+[string]$captureHasExited+'; Handle=nonzero; ProcessObjectRetained=true')
  $instance=''
  for($i=0;$i -lt 180;$i++){
   $process.Refresh()
   if($process.HasExited){throw('Broker exited before ready, PID='+$process.Id+'. '+(Get-Content -LiteralPath $stderr -Raw -ErrorAction SilentlyContinue))}
   if(Test-Path -LiteralPath $stdout){$log=Get-Content -LiteralPath $stdout -Raw;if($log -match 'PROCESSBROKER_READY instance=([0-9a-f]{32})'){$instance=$matches[1];break}}
   Start-Sleep -Milliseconds 100
  }
  if([string]::IsNullOrWhiteSpace($instance)){throw 'Broker did not publish PROCESSBROKER_READY within 18 seconds.'}
  return [pscustomobject]@{Process=$process;ProcessHandle=$processHandle;HandleCapturePhase=$capturePhase;HandleCaptureHasExited=$captureHasExited;HandleCaptureProcessId=[int]$process.Id;InstanceId=$instance;Root=$root;Stdout=$stdout;Stderr=$stderr;Pid=[int]$process.Id}
 }catch{
  $startFailure=[string]$_.Exception.Message
  $cleanupFailure=''
  if($null -ne $process){
   try{
    $process.Refresh()
    if(-not $process.HasExited){
     $process.Kill()
     [void]$process.WaitForExit(10000)
     $process.Refresh()
     if(-not $process.HasExited){throw 'Exact failed-start Broker process did not exit after Kill/WaitForExit.'}
    }
   }catch{$cleanupFailure=[string]$_.Exception.Message}
  }
  if(-not [string]::IsNullOrWhiteSpace($cleanupFailure)){throw ('Start-T36Broker failed: '+$startFailure+'; exact-process cleanup also failed: '+$cleanupFailure)}
  throw ('Start-T36Broker failed and exact Broker process was cleaned up if still alive: '+$startFailure)
 }
}
function Stop-T36Broker {param($Broker);if($null -ne $Broker-and $null -ne $Broker.Process){try{if(-not $Broker.Process.HasExited){$Broker.Process.Kill();[void]$Broker.Process.WaitForExit(10000)}}catch{}}}
function Invoke-T36Worker {
 param([string]$CaseRoot,[string]$CaseId,[string]$WorkspaceRoot,[string]$Action,[string]$BrokerInstanceId,[string]$FixtureId='stdout-stderr-exit7',[string]$ProcessExecutionId='',[string]$PrepareMessageId='',[string]$ProcessRecordSha256='',[bool]$CompleteAfterRecovery=$false,[int]$HgcLossStage=0,[int]$TimeoutSeconds=45)
 $resultPath=Join-Path $CaseRoot ('worker-result-'+[Guid]::NewGuid().ToString('N')+'.json')
 $configPath=Join-Path $CaseRoot ('worker-config-'+[Guid]::NewGuid().ToString('N')+'.json')
 $config=[ordered]@{CaseId=$CaseId;CaseRoot=$CaseRoot;WorkspaceRoot=$WorkspaceRoot;ResultPath=$resultPath;Action=$Action;BrokerInstanceId=$BrokerInstanceId;FixtureId=$FixtureId;ProcessExecutionId=$ProcessExecutionId;PrepareMessageId=$PrepareMessageId;ProcessRecordSha256=$ProcessRecordSha256;CompleteAfterRecovery=$CompleteAfterRecovery}
 [IO.File]::WriteAllText($configPath,(ConvertTo-Json -InputObject $config -Depth 12),(New-Object Text.UTF8Encoding($false)))
 $env:LOCALAI_P6B_WORKER_CONFIG_PATH=$configPath
 if($HgcLossStage -gt 0){$env:LOCALAI_P6B_TEST_HGC_LOSS_STAGE=[string]$HgcLossStage}else{$env:LOCALAI_P6B_TEST_HGC_LOSS_STAGE='0'}
 $stdout=Join-Path $CaseRoot ('worker-'+[Guid]::NewGuid().ToString('N')+'.stdout.log');$stderr=Join-Path $CaseRoot ('worker-'+[Guid]::NewGuid().ToString('N')+'.stderr.log')
 try{
  $cmdArgs=@('-NoLogo','-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-File',$script:WorkerPath)
  $process=Start-RunnerChild -Arguments $cmdArgs -StdoutPath $stdout -StderrPath $stderr
  $exit=Wait-RunnerChild -Process $process -TimeoutSeconds $TimeoutSeconds -Role ('HGC '+$Action+' worker')
  $result=Read-JsonFile -Path $resultPath
  return [pscustomobject]@{Process=$process;ExitCode=$exit;Result=$result;ResultPath=$resultPath;Stdout=$stdout;Stderr=$stderr;Config=$config}
 }finally{Clear-T36WorkerEnvironment}
}
function Read-T36DiagnosticLog {
 param([string]$Path)
 if([string]::IsNullOrWhiteSpace($Path) -or -not(Test-Path -LiteralPath $Path -PathType Leaf)){return '<file absent>'}
 try{return [IO.File]::ReadAllText($Path)}catch{return ('<read failed: '+$_.Exception.Message+'>')}
}
function Write-T36Point1Diagnostics {
 param([string]$Label,$Broker,$Worker,$BrokerExitEvidence=$null,[string]$BrokerExitReadFailure='')
 $workerProcess=$Worker.Process
 $workerHasExited=$false;$workerProcessExit='<not exited>'
 if($null -ne $workerProcess){try{$workerProcess.Refresh();$workerHasExited=[bool]$workerProcess.HasExited;if($workerHasExited){$workerProcessExit=[string]$workerProcess.ExitCode;if([string]::IsNullOrWhiteSpace($workerProcessExit)){$workerProcessExit=[string]$Worker.ExitCode}}}catch{$workerProcessExit=('<process state read failed: '+$_.Exception.Message+')')}}
 $brokerProcess=$Broker.Process
 $brokerHasExited=$false;$brokerProcessExit='<not exited>';$brokerExitCodeType='<unavailable>';$brokerExitEvidenceSource='<not captured>';$brokerHandlePidReadback='<not captured>'
 $brokerHandleCapturePhase=[string](Get-T36Property $Broker 'HandleCapturePhase' '<missing>')
 $brokerHandleCapturePid=[string](Get-T36Property $Broker 'HandleCaptureProcessId' '<missing>')
 $brokerHandleCaptureHasExited=[string](Get-T36Property $Broker 'HandleCaptureHasExited' '<missing>')
 if($null -ne $BrokerExitEvidence){
  $brokerHasExited=[bool]$BrokerExitEvidence.HasExited
  $brokerProcessExit=[string]$BrokerExitEvidence.ExitCode
  $brokerExitCodeType=[string]$BrokerExitEvidence.ExitCodeType
  $brokerHandlePidReadback=[string]$BrokerExitEvidence.HandleProcessId
  $brokerExitEvidenceSource=[string]$BrokerExitEvidence.EvidenceSource
 }elseif(-not [string]::IsNullOrWhiteSpace($BrokerExitReadFailure)){
  try{$brokerProcess.Refresh();$brokerHasExited=[bool]$brokerProcess.HasExited}catch{}
  $brokerProcessExit='<exit code read failed: '+$BrokerExitReadFailure+'>'
 }elseif($null -ne $brokerProcess){
  try{$brokerProcess.Refresh();$brokerHasExited=[bool]$brokerProcess.HasExited;if($brokerHasExited){$brokerProcessExit='<not captured: retained-handle query pending>'}}catch{$brokerProcessExit='<process state read failed: '+$_.Exception.Message+'>'}
 }
 if([string]::IsNullOrWhiteSpace($brokerProcessExit)){$brokerProcessExit='<exit code read failed: empty value>'}
 $workerError=[string](Get-T36Property $Worker.Result 'Error' '<missing>')
 $workerErrorType=[string](Get-T36Property $Worker.Result 'ErrorType' '<missing>')
 $workerErrorStackRaw=Get-T36Property $Worker.Result 'ErrorStackTrace' $null
 $workerErrorStackTrace=if($null -eq $workerErrorStackRaw){'<null>'}else{[string]$workerErrorStackRaw}
 $workerErrorStackType=if($null -eq $workerErrorStackRaw){'<null>'}else{$workerErrorStackRaw.GetType().FullName}
 $workerErrorStackLength=if($null -eq $workerErrorStackRaw){0}else{([string]$workerErrorStackRaw).Length}
 $workerErrorStackCrlfCount=if($null -eq $workerErrorStackRaw){0}else{[regex]::Matches([string]$workerErrorStackRaw,'\r\n').Count}
 $workerErrorStackLfOnlyCount=if($null -eq $workerErrorStackRaw){0}else{[regex]::Matches([string]$workerErrorStackRaw,'(?<!\r)\n').Count}
 $workerErrorStackNormalizedLineCount=if($null -eq $workerErrorStackRaw){0}else{[regex]::Split([string]$workerErrorStackRaw,'\r\n|\n|\r').Count}
 $workerErrorPosition=[string](Get-T36Property $Worker.Result 'ErrorPosition' '<missing>')
 $workerErrorExceptionText=[string](Get-T36Property $Worker.Result 'ErrorExceptionText' '<missing>')
 $workerErrorInner=[string](Get-T36Property $Worker.Result 'ErrorInnerException' '<missing>')
 $atomicFailure=Get-T36Property $Worker.Result 'AtomicWriteFailure' $null
 $workerStatus=[string](Get-T36Property $Worker.Result 'Status' '<missing>')
 $workerStdout=Read-T36DiagnosticLog -Path $Worker.Stdout
 $workerStderr=Read-T36DiagnosticLog -Path $Worker.Stderr
 $brokerStdout=Read-T36DiagnosticLog -Path $Broker.Stdout
 $brokerStderr=Read-T36DiagnosticLog -Path $Broker.Stderr
 $body=@(
  ('P6B_T36_POINT1_DIAGNOSTICS_BEGIN label='+$Label)
  ('CaseRoot='+$Broker.Root)
  ('HGC.WorkerPid='+$(if($null -ne $workerProcess){$workerProcess.Id}else{'<missing>'}))
  ('HGC.WorkerExitCode='+[string]$Worker.ExitCode)
  ('HGC.WorkerProcessHasExited='+[string]$workerHasExited)
  ('HGC.WorkerProcessExitCode='+$workerProcessExit)
  ('HGC.WorkerResultStatus='+$workerStatus)
  'HGC.WorkerResultError.BEGIN'
  ('ExceptionType='+$workerErrorType)
  ('Position='+$workerErrorPosition)
  ('ScriptStackTracePropertyType='+$workerErrorStackType)
  ('ScriptStackTraceCharacterLength='+[string]$workerErrorStackLength)
  ('ScriptStackTraceCRLFCount='+[string]$workerErrorStackCrlfCount)
  ('ScriptStackTraceLFOnlyCount='+[string]$workerErrorStackLfOnlyCount)
  ('ScriptStackTraceNormalizedLineCount='+[string]$workerErrorStackNormalizedLineCount)
  ('ScriptStackTrace='+$workerErrorStackTrace)
  ('InnerException='+$workerErrorInner)
  ('AtomicWriteFailure='+$(if($null -ne $atomicFailure){ConvertTo-Json -InputObject $atomicFailure -Depth 8 -Compress}else{'<none>'}))
  ('AtomicReplaceCallCount='+[string](Get-T36Property $Worker.Result 'AtomicReplaceCallCount' 0))
  ('AtomicReplaceCalls='+$(ConvertTo-Json -InputObject (Get-T36Property $Worker.Result 'AtomicReplaceCalls' @()) -Depth 12 -Compress))
  ('ExceptionText='+$workerErrorExceptionText)
  $workerError
  'HGC.WorkerResultError.END'
  ('HGC.WorkerStdoutPath='+[string]$Worker.Stdout)
  'HGC.WorkerStdout.BEGIN'
  $workerStdout
  'HGC.WorkerStdout.END'
  ('HGC.WorkerStderrPath='+[string]$Worker.Stderr)
  'HGC.WorkerStderr.BEGIN'
  $workerStderr
  'HGC.WorkerStderr.END'
  ('Broker.Pid='+[string]$Broker.Pid)
  ('Broker.HandleCapturePhase='+$brokerHandleCapturePhase)
  ('Broker.HandleCaptureProcessId='+$brokerHandleCapturePid)
  ('Broker.HandleCaptureHasExited='+$brokerHandleCaptureHasExited)
  ('Broker.HandleCaptureNonZero='+[string]($Broker.ProcessHandle -ne [IntPtr]::Zero))
  ('Broker.HasExited='+[string]$brokerHasExited)
  ('Broker.HandleProcessIdReadback='+$brokerHandlePidReadback)
  ('Broker.ExitCode='+$brokerProcessExit)
  ('Broker.ExitCodeType='+$brokerExitCodeType)
  ('Broker.ExitCodeEvidenceSource='+$brokerExitEvidenceSource)
  ('Broker.StdoutPath='+[string]$Broker.Stdout)
  'Broker.Stdout.BEGIN'
  $brokerStdout
  'Broker.Stdout.END'
  ('Broker.StderrPath='+[string]$Broker.Stderr)
  'Broker.Stderr.BEGIN'
  $brokerStderr
  'Broker.Stderr.END'
  'P6B_T36_POINT1_DIAGNOSTICS_END'
 )
 $text=$body -join [Environment]::NewLine
 Write-Host $text
 if(-not [string]::IsNullOrWhiteSpace($script:SummaryPath)){try{[IO.File]::AppendAllText($script:SummaryPath,$text+[Environment]::NewLine,(New-Object Text.UTF8Encoding($false)))}catch{Write-Warning ('Could not append point-1 diagnostics to GITHUB_STEP_SUMMARY: '+$_.Exception.Message)}}
 return [pscustomobject]@{WorkerError=$workerError;WorkerStatus=$workerStatus;WorkerHasExited=$workerHasExited;WorkerProcessExitCode=$workerProcessExit;BrokerHasExited=$brokerHasExited;BrokerExitCode=$brokerProcessExit;BrokerExitCodeType=$brokerExitCodeType;BrokerExitEvidenceSource=$brokerExitEvidenceSource;BrokerStdout=$brokerStdout;BrokerStderr=$brokerStderr}
}
function Assert-T36Point1IpcDisconnectProvenance {
 param([Parameter(Mandatory=$true)]$WorkerResult,[Parameter(Mandatory=$true)][string]$ProtocolSourcePath)
 $expectedMessage='ProcessBroker IPC disconnected during a framed message.'
 if(-not (Test-Path -LiteralPath $ProtocolSourcePath -PathType Leaf)){throw ('T36 pinned ProcessBroker protocol source is missing: '+$ProtocolSourcePath)}
 $protocolLines=[IO.File]::ReadAllLines($ProtocolSourcePath)
 if($protocolLines.Count -lt 58){throw ('T36 pinned ProcessBroker protocol source has fewer than 58 lines: '+$protocolLines.Count)}
 $sourceLine=[string]$protocolLines[57]
 $expectedSourceLine='if($read -le 0){throw ''ProcessBroker IPC disconnected during a framed message.''}'
 Assert-T36 ($sourceLine.Trim() -ceq $expectedSourceLine) 'Broker point 1: pinned protocol source line 58 contains the exact framed-IPC disconnect throw'
 Assert-T36 ([string]$WorkerResult.Error -ceq $expectedMessage) 'Broker point 1: worker exception text exactly matches the framed-IPC disconnect'
 Assert-T36 ([string]$WorkerResult.ErrorType -ceq 'System.Management.Automation.RuntimeException') 'Broker point 1: exact protocol throw is surfaced as PowerShell RuntimeException'
 Assert-T36 ([string]$WorkerResult.ErrorPosition -match '(?i)ProcessBrokerProtocol\.ps1:58 char:25') 'Broker point 1: error position points to ProcessBrokerProtocol.ps1 line 58'
 $rawStack=Get-T36Property -Object $WorkerResult -Name 'ErrorStackTrace' -Default $null
 if($null -eq $rawStack){throw 'T36 worker ErrorStackTrace property is null; exact stack provenance is unavailable.'}
 $rawStackType=[string]$rawStack.GetType().FullName
 if($rawStack -isnot [string]){throw ('T36 worker ErrorStackTrace property is not a String: '+$rawStackType)}
 $stackText=[string]$rawStack
 $normalizedStackLines=@([regex]::Split($stackText,'\r\n|\n|\r')|ForEach-Object{([string]$_).Trim()})
 $crlfCount=[regex]::Matches($stackText,'\r\n').Count
 $lfOnlyCount=[regex]::Matches($stackText,'(?<!\r)\n').Count
 $crOnlyCount=[regex]::Matches($stackText,'(?<!\n)\r(?!\n)').Count
 Write-Host ('T36_STACK_DIAGNOSTICS: Property=WorkerResult.ErrorStackTrace; Type='+$rawStackType+'; CharacterLength='+$stackText.Length+'; CRLFCount='+$crlfCount+'; LFOnlyCount='+$lfOnlyCount+'; CROnlyCount='+$crOnlyCount+'; NormalizedLineCount='+$normalizedStackLines.Count)
 $frameSpecs=@(
  [pscustomobject]@{Name='Read-LocalAIProcessBrokerExact';Pattern='^at Read-LocalAIProcessBrokerExact, .+ProcessBrokerProtocol[.]ps1: line 58$';Description='protocol line 58'},
  [pscustomobject]@{Name='Read-LocalAIProcessBrokerFrame';Pattern='^at Read-LocalAIProcessBrokerFrame, .+ProcessBrokerProtocol[.]ps1: line 65$';Description='protocol line 65'},
  [pscustomobject]@{Name='Receive-LocalAIProcessBrokerMessage';Pattern='^at Receive-LocalAIProcessBrokerMessage, .+ProcessBrokerClient[.]ps1: line 67$';Description='ProcessBroker client receive boundary'},
  [pscustomobject]@{Name='Invoke-LocalAIHgcNoInferenceBrokerFixtureInternal';Pattern='^at Invoke-LocalAIHgcNoInferenceBrokerFixtureInternal, .+HostGenerationCoordinator[.]ps1: line 1063$';Description='HGC ProcessBroker fixture caller'}
 )
 foreach($frame in $frameSpecs){
  $frameMatches=@($normalizedStackLines|Where-Object{$_ -cmatch $frame.Pattern})
  Assert-T36 ($frameMatches.Count -eq 1) ('Broker point 1: exactly one normalized stack line identifies '+$frame.Name+' at '+$frame.Description)
 }
 Assert-T36 ([string]$WorkerResult.ErrorExceptionText -like ('*'+$expectedMessage+'*')) 'Broker point 1: exception serialization preserves the exact protocol message'
}
function Get-T36Active {param([string]$CaseRoot);return(Read-JsonFile -Path (Join-Path (Join-Path $CaseRoot 'hgc') 'Journal\active.json'))}
function Get-T36NativeEvents {param([string]$CaseRoot);return @(Read-JsonLines -Path (Join-Path $CaseRoot 'native-boundary-evidence.jsonl'))}
function Get-T36BrokerEvents {param([string]$CaseRoot);return @(Read-JsonLines -Path (Join-Path (Join-Path $CaseRoot 'broker') 'broker-events.jsonl'))}
function Get-T36HgcEvents {param([string]$CaseRoot);return @(Read-JsonLines -Path (Join-Path (Join-Path $CaseRoot 'hgc') 'Journal\events.jsonl'))}
function Get-T36NativeChild {
 param([string]$CaseRoot)
 $events=Get-T36NativeEvents -CaseRoot $CaseRoot
 $results=@($events|Where-Object{[string]$_.event -eq 'CreateProcessWNativeResultCaptured'})
 if($results.Count -ne 1){throw('Expected one native CreateProcessW result event; found '+$results.Count)}
 $record=$results[0]
 if([Int64]$record.controllerObserverHandle -le 0){throw 'Native shim failed to transfer exact restricted observer to test orchestrator.'}
 $handle=[Microsoft.Win32.SafeHandles.SafeFileHandle]::new([IntPtr]([Int64]$record.controllerObserverHandle),$true)
 $identity=[LocalAI.ProcessBroker.ProcessBrokerNative]::GetProcessIdentityFromHandle($handle)
 if([int]$identity.ProcessId -ne [int]$record.processId-or[Int64]$identity.ProcessCreationFileTimeUtc -ne [Int64]$record.processCreationFileTimeUtc){$handle.Dispose();throw 'Parent-retained observer identity differs from native PID/creation FILETIME.'}
 return [pscustomobject]@{Handle=$handle;Record=$record;Identity=$identity}
}
function Wait-T36ExactChildExit {param($Child,[int]$TimeoutSeconds=15);$deadline=(Get-Date).AddSeconds($TimeoutSeconds);while((Get-Date)-lt$deadline){if([LocalAI.ProcessBroker.ProcessBrokerNative]::IsProcessExited($Child.Handle)){return [pscustomobject]@{Exited=$true;ExitCode=[UInt32][LocalAI.ProcessBroker.ProcessBrokerNative]::GetExactProcessExitCode($Child.Handle)}};Start-Sleep -Milliseconds 100};return [pscustomobject]@{Exited=$false;ExitCode=$null}}
function Get-T36EvidenceHashes {
 param([string]$CaseRoot,[string]$BrokerRoot)
 $paths=@((Join-Path $CaseRoot 'native-boundary-evidence.jsonl'),(Join-Path $BrokerRoot 'broker-events.jsonl'),(Join-Path (Join-Path $CaseRoot 'hgc') 'Journal\active.json'),(Join-Path (Join-Path $CaseRoot 'hgc') 'Journal\events.jsonl'),(Join-Path $CaseRoot 'hgc-journal-trace.jsonl'))
 $items=@();foreach($path in $paths){$items+=[pscustomobject]@{Path=$path;Sha256=(Get-FileSha256 $path)}};return ,$items
}
function Assert-T36SafetyState {
 param($Active,[string]$Label)
 Assert-T36 ($null -ne $Active) ($Label+': durable HGC active journal exists')
 Assert-T36 (-not [bool](Get-T36Property $Active 'GenerationPermitted' $false)) ($Label+': GenerationPermitted remains false')
 Assert-T36 (-not [bool](Get-T36Property $Active 'GenerationPermitIssued' $false)) ($Label+': GenerationPermitIssued remains false')
 Assert-T36 ([bool](Get-T36Property $Active 'P6BRequired' $true)) ($Label+': P6BRequired remains true')
 Assert-T36 ([int](Get-T36Property $Active 'HttpGenerationDispatchCount' 0) -eq 0) ($Label+': HTTP generation dispatch count remains zero')
 Assert-T36 ([int](Get-T36Property $Active 'HttpRequestBytesCommittedCount' 0) -eq 0) ($Label+': HTTP request bytes committed count remains zero')
 Assert-T36 ([string](Get-T36Property $Active 'DispatchId' '') -eq '') ($Label+': HTTP DispatchId remains empty')
}
function Get-T36JournalValueDiagnostic {
 param([AllowNull()][object]$Value)
 if($null -eq $Value){return [pscustomobject]@{RuntimeType='<null>';StringLength='<not-a-string>';EscapedValue='<null>';CharacterCodes='<none>'}}
 $runtimeType=$Value.GetType().FullName
 if($Value -isnot [string]){
  try{$escapedValue=ConvertTo-Json -InputObject $Value -Depth 8 -Compress -ErrorAction Stop}catch{$escapedValue='<diagnostic JSON serialization failed: '+$_.Exception.Message+'>'}
  return [pscustomobject]@{RuntimeType=$runtimeType;StringLength='<not-a-string>';EscapedValue=$escapedValue;CharacterCodes='<not-applicable>'}
 }
 $text=$Value
 $escaped=New-Object System.Text.StringBuilder
 $characterCodes=New-Object System.Collections.ArrayList
 $invalidPathChars=[IO.Path]::GetInvalidPathChars()
 $invalidFileNameChars=[IO.Path]::GetInvalidFileNameChars()
 [void]$escaped.Append('"')
 for($i=0;$i -lt $text.Length;$i++){
  $character=$text[$i]
  $category=[Globalization.CharUnicodeInfo]::GetUnicodeCategory($text,$i)
  $isNonPrintable=([char]::IsControl($character) -or [char]::IsSurrogate($character) -or $category -in @([Globalization.UnicodeCategory]::Format,[Globalization.UnicodeCategory]::LineSeparator,[Globalization.UnicodeCategory]::ParagraphSeparator,[Globalization.UnicodeCategory]::OtherNotAssigned) -or ($category -eq [Globalization.UnicodeCategory]::SpaceSeparator -and [int]$character -ne 32))
  $isSeparatorOrDriveColon=([int]$character -in @(47,92) -or ([int]$character -eq 58 -and $i -eq 1))
  $isUnsupportedPathCharacter=(($invalidPathChars -contains $character) -or ($invalidFileNameChars -contains $character)) -and -not $isSeparatorOrDriveColon
  if($isNonPrintable -or $isUnsupportedPathCharacter){
   $reasons=New-Object System.Collections.ArrayList
   if($isNonPrintable){[void]$reasons.Add('NonPrintable')}
   if($isUnsupportedPathCharacter){[void]$reasons.Add('UnsupportedPathCharacter')}
   [void]$escaped.Append(('\u{0:X4}' -f [int]$character))
   [void]$characterCodes.Add(('Index={0};Code=U+{1:X4};Category={2};Reason={3}' -f $i,[int]$character,$category,($reasons -join ',')))
  }elseif([int]$character -eq 34){
   [void]$escaped.Append('\"')
  }elseif([int]$character -eq 92){
   [void]$escaped.Append('\\')
  }else{
   [void]$escaped.Append($character)
  }
 }
 [void]$escaped.Append('"')
 $codes=if($characterCodes.Count -eq 0){'<none>'}else{[string]::Join(' | ',[string[]]$characterCodes.ToArray())}
 return [pscustomobject]@{RuntimeType=$runtimeType;StringLength=$text.Length;EscapedValue=$escaped.ToString();CharacterCodes=$codes}
}
function Write-T36JournalPathDiagnostic {
 param([string]$CallSite,[AllowNull()][object]$Value,[int]$RecordIndex=-1)
 $diagnostic=Get-T36JournalValueDiagnostic -Value $Value
 $recordPart=if($RecordIndex -ge 0){'; RecordIndex='+$RecordIndex}else{''}
 Write-Host ('T36_JOURNAL_PATH_DIAGNOSTIC: CallSite='+$CallSite+$recordPart+'; RuntimeType='+$diagnostic.RuntimeType+'; StringLength='+$diagnostic.StringLength+'; EscapedValue='+$diagnostic.EscapedValue+'; CharacterCodes='+$diagnostic.CharacterCodes)
 return $diagnostic
}
function Format-T36JournalExceptionChain {
 param([System.Exception]$Exception)
 $details=New-Object System.Collections.ArrayList
 $current=$Exception
 $depth=0
 while($null -ne $current -and $depth -lt 8){
  $messageDiagnostic=Get-T36JournalValueDiagnostic -Value $current.Message
  [void]$details.Add(('Level={0};Type={1};Message={2}' -f $depth,$current.GetType().FullName,$messageDiagnostic.EscapedValue))
  $current=$current.InnerException
  $depth++
 }
 if($details.Count -eq 0){return '<no exception details>'}
 return [string]::Join(' | ',[string[]]$details.ToArray())
}
function Assert-T36JournalDurability {
 param($CaseRoot,[string]$Label)
 $caseRootDiagnostic=Write-T36JournalPathDiagnostic -CallSite 'Assert-T36JournalDurability.CaseRoot parameter' -Value $CaseRoot
 if($CaseRoot -isnot [string]){throw ('T36_JOURNAL_CASE_ROOT_INVALID: CaseRoot must be an actual System.String; observed type='+$caseRootDiagnostic.RuntimeType+'; value='+$caseRootDiagnostic.EscapedValue)}
 if([string]::IsNullOrEmpty($CaseRoot)){throw ('T36_JOURNAL_CASE_ROOT_INVALID: CaseRoot must be non-empty; '+$caseRootDiagnostic.EscapedValue)}
 $activePath=Join-Path (Join-Path $CaseRoot 'hgc') 'Journal\active.json';$eventsPath=Join-Path (Join-Path $CaseRoot 'hgc') 'Journal\events.jsonl';$tracePath=Join-Path $CaseRoot 'hgc-journal-trace.jsonl'
 $active=Read-JsonFile $activePath;$events=Get-T36HgcEvents $CaseRoot;$trace=@(Read-JsonLines $tracePath)
 Assert-T36 ($null -ne $active) ($Label+': HGC active JSON persisted and re-parses')
 Assert-T36 ($events.Count -gt 0) ($Label+': HGC event journal contains flushed records')
 Assert-T36 ($trace.Count -gt 0) ($Label+': trace proves real HGC atomic-write/append functions returned')
 for($recordIndex=0;$recordIndex -lt $trace.Count;$recordIndex++){
  $record=$trace[$recordIndex]
  if($null -eq $record){Write-Host ('T36_JOURNAL_PATH_DIAGNOSTIC: CallSite=TraceRecord.Path pre-coercion validation; RecordIndex='+$recordIndex+'; RecordRuntimeType=<null>; PathProperty=<missing>; StringLength=<missing>; EscapedValue=<missing Path property>');throw ('T36_JOURNAL_TRACE_PATH_INVALID: trace record '+$recordIndex+' is null and has no Path property.')}
  $recordType=$record.GetType().FullName
  $pathProperty=$record.PSObject.Properties['Path']
  if($null -eq $pathProperty){Write-Host ('T36_JOURNAL_PATH_DIAGNOSTIC: CallSite=TraceRecord.Path pre-coercion validation; RecordIndex='+$recordIndex+'; RecordRuntimeType='+$recordType+'; PathProperty=<missing>; StringLength=<missing>; EscapedValue=<missing Path property>');throw ('T36_JOURNAL_TRACE_PATH_INVALID: trace record '+$recordIndex+' ('+$recordType+') has no Path property.')}
  $storedPathValue=$pathProperty.Value
  $tracePathDiagnostic=Write-T36JournalPathDiagnostic -CallSite 'TraceRecord.Path candidate (writer-canonicalized value; no GetFullPath call)' -Value $storedPathValue -RecordIndex $recordIndex
  if($storedPathValue -isnot [string]){throw ('T36_JOURNAL_TRACE_PATH_INVALID: trace record '+$recordIndex+' Path must be an actual System.String; observed type='+$tracePathDiagnostic.RuntimeType+'; value='+$tracePathDiagnostic.EscapedValue)}
  if([string]::IsNullOrEmpty($storedPathValue)){throw ('T36_JOURNAL_TRACE_PATH_INVALID: trace record '+$recordIndex+' Path is an empty string; value='+$tracePathDiagnostic.EscapedValue)}
  if($tracePathDiagnostic.CharacterCodes -ne '<none>'){throw ('T36_JOURNAL_TRACE_PATH_INVALID: trace record '+$recordIndex+' Path contains non-printable or unsupported characters; value='+$tracePathDiagnostic.EscapedValue+'; characterCodes='+$tracePathDiagnostic.CharacterCodes)}
  $isRooted=$false
  try{$isRooted=[IO.Path]::IsPathRooted($storedPathValue)}
  catch{$exceptionDetails=Format-T36JournalExceptionChain -Exception $_.Exception;Write-Host ('T36_JOURNAL_TRACE_PATH_ROOTED_CHECK_FAILURE: RecordIndex='+$recordIndex+'; OriginalExceptionChain='+$exceptionDetails);throw}
  if(-not $isRooted){throw ('T36_JOURNAL_TRACE_PATH_INVALID: trace record '+$recordIndex+' Path is not rooted/absolute; value='+$tracePathDiagnostic.EscapedValue)}
 }
 $caseJournalRootInput=Join-Path -Path $CaseRoot -ChildPath 'hgc'
 $rootInputDiagnostic=Write-T36JournalPathDiagnostic -CallSite 'System.IO.Path.GetFullPath(case-local HGC journal root input)' -Value $caseJournalRootInput
 $canonicalCaseJournalRoot=$null
 try{$canonicalCaseJournalRoot=[IO.Path]::GetFullPath($caseJournalRootInput)}
 catch{
  $exceptionDetails=Format-T36JournalExceptionChain -Exception $_.Exception
  Write-Host ('T36_JOURNAL_ROOT_GETFULLPATH_FAILURE: CallSite=System.IO.Path.GetFullPath(case-local HGC journal root input); OriginalExceptionChain='+$exceptionDetails)
  throw
 }
 $separatorCharacters=[char[]]@([IO.Path]::DirectorySeparatorChar,[IO.Path]::AltDirectorySeparatorChar)
 $rootWithoutTrailingSeparator=$canonicalCaseJournalRoot.TrimEnd($separatorCharacters)
 $alternateCanonicalRoot=$canonicalCaseJournalRoot.Replace([IO.Path]::DirectorySeparatorChar,[IO.Path]::AltDirectorySeparatorChar)
 $alternateRootWithoutTrailingSeparator=$alternateCanonicalRoot.TrimEnd($separatorCharacters)
 $rootPrefix=$rootWithoutTrailingSeparator+[IO.Path]::DirectorySeparatorChar
 $alternateRootPrefix=$alternateRootWithoutTrailingSeparator+[IO.Path]::AltDirectorySeparatorChar
 foreach($group in @($trace|Group-Object -Property Path)){
  $item=$group.Group[-1]
  $storedPath=$item.Path
  $insideCaseJournalRoot=$storedPath.StartsWith($rootPrefix,[StringComparison]::OrdinalIgnoreCase) -or $storedPath.StartsWith($alternateRootPrefix,[StringComparison]::OrdinalIgnoreCase)
  if(-not $insideCaseJournalRoot){
   $storedPathDiagnostic=Get-T36JournalValueDiagnostic -Value $storedPath
   $canonicalRootDiagnostic=Get-T36JournalValueDiagnostic -Value $canonicalCaseJournalRoot
   Write-Host ('T36_JOURNAL_CONTAINMENT_FAILURE: RecordedPath='+$storedPathDiagnostic.EscapedValue+'; CanonicalCaseJournalRoot='+$canonicalRootDiagnostic.EscapedValue)
  }
  Assert-T36 $insideCaseJournalRoot ($Label+': HGC write remains strictly inside the case-local journal root')
  $actualSha256=Get-FileSha256 -Path $storedPath
  Assert-T36 ($actualSha256 -eq [string]$item.Sha256) ($Label+': last HGC flush/readback trace hash matches persisted bytes; expected='+[string]$item.Sha256+'; actual='+$actualSha256)
 }
 Assert-T36 ((Get-FileSha256 $activePath) -match '^[0-9a-f]{64}
function Assert-T36NoRetry {
 param([string]$CaseRoot,[string]$Label,$Active)
 $events=Get-T36HgcEvents $CaseRoot
 $intent=@($events|Where-Object{[string]$_.EventType -eq 'ProcessLaunchIntentCommitted'})
 Assert-T36 ($intent.Count -eq 1) ($Label+': exactly one durable ProcessLaunchIntentCommitted event')
 Assert-T36 ([string]$Active.ProcessExecutionId -match '^[0-9a-f]{32}$') ($Label+': original ProcessExecutionId is canonical')
 Assert-T36 ([string]$Active.ProcessPrepareMessageId -match '^[0-9a-f]{32}$') ($Label+': original PrepareMessageId is canonical')
 $auth=@($events|Where-Object{[string]$_.EventType -eq 'ResumeAuthorizationCommitted'})
 Assert-T36 ($auth.Count -le 1) ($Label+': no duplicate authorization/DispatchId')
 if($auth.Count -eq 1){Assert-T36 ([string]$auth[0].DispatchId -eq [string]$Active.ProcessDispatchId) ($Label+': original one-use DispatchId persists')}
 Assert-T36 ([int](Get-T36Property $Active 'ResumeAuthorizationCommitCount' 0) -in @(0,1)) ($Label+': authorization count remains zero or one')
}
# T36_RUNNER_IMPLEMENTATION

$workerContent = @'
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0
$configPath = $env:LOCALAI_P6B_WORKER_CONFIG_PATH
if ([string]::IsNullOrWhiteSpace($configPath) -or -not (Test-Path -LiteralPath $configPath -PathType Leaf)) { throw 'T36 worker configuration is missing.' }
$config = Get-Content -LiteralPath $configPath -Raw -Encoding UTF8 | ConvertFrom-Json
$script:T36CaseRoot = [IO.Path]::GetFullPath([string]$config.CaseRoot)
$workspaceRoot = [IO.Path]::GetFullPath([string]$config.WorkspaceRoot)
$hgcPath = Join-Path $env:GITHUB_WORKSPACE 'LocalAI\Launcher\Engine\Coordination\HostGenerationCoordinator.ps1'
if (-not (Test-Path -LiteralPath $hgcPath -PathType Leaf)) { throw 'Pinned HGC source is missing.' }
New-Item -ItemType Directory -Path $workspaceRoot -Force | Out-Null
. $hgcPath
# Retain the original HGC event writer before installing the instrumented wrapper.
$script:T36HgcOriginalJournalWriterCapturedBeforeWrapper=$false
$originalJournalEventCommand=Get-Command -Name Add-LocalAIHgcJournalEvent -CommandType Function -ErrorAction Stop
if($null -eq $originalJournalEventCommand -or $null -eq $originalJournalEventCommand.ScriptBlock){throw 'T36 original HGC journal event writer is missing or has no ScriptBlock after dot-sourcing.'}
$script:T36RealAddJournalEvent=$originalJournalEventCommand.ScriptBlock
if($null -eq $script:T36RealAddJournalEvent){throw 'T36 failed to retain the original HGC journal event writer ScriptBlock.'}
$script:T36HgcOriginalJournalWriterCapturedBeforeWrapper=$true
# Use a case-only provisioning SID distinct from the HGC's fixed SYSTEM ACL principal.
$script:T36ProvisioningSid = 'S-1-5-32-544'
$script:LocalAIHgcMutexName = 'Local\LocalAI.P6B.T36.' + [string]$config.CaseId
$script:T36AtomicWriteCount = 0
$script:T36EventWriteCount = 0
$script:T36JournalTracePath = Join-Path $script:T36CaseRoot 'hgc-journal-trace.jsonl'
function Write-T36JournalTrace {
 param([string]$Kind,[string]$Path)
 $record=[ordered]@{Kind=$Kind;Path=[IO.Path]::GetFullPath($Path);Sha256=(Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant();OccurredAt=(Get-Date).ToUniversalTime().ToString('o')}
 $json=ConvertTo-Json -InputObject $record -Compress
 $bytes=(New-Object Text.UTF8Encoding($false)).GetBytes($json+[Environment]::NewLine)
 $stream=New-Object IO.FileStream($script:T36JournalTracePath,[IO.FileMode]::Append,[IO.FileAccess]::Write,[IO.FileShare]::Read)
 try{$stream.Write($bytes,0,$bytes.Length);$stream.Flush($true)}finally{$stream.Dispose()}
}
function Get-LocalAIHgcEnrollmentTrust {
 param([Parameter(Mandatory=$true)][string]$WorkspaceRoot)
 $identity=Get-LocalAIHgcCurrentIdentity;$provisioningSid=$script:T36ProvisioningSid
 if([string]$identity.OwnerSid -eq $provisioningSid){$provisioningSid='S-1-5-32-544'}
 $script:T36ProvisioningSid=$provisioningSid
 $script:LocalAIHgcCurrentHostId=[string]$identity.HostId
 $script:LocalAIHgcCurrentOwnerSid=[string]$identity.OwnerSid
 $script:LocalAIHgcProvisioningPrincipalSid=$provisioningSid
 return [pscustomobject]@{Trust=[pscustomobject]@{SchemaVersion=1;TrustId='LOCALAI_COORDINATION_RELEASE_TRUST_CI'};Enrollment=[pscustomobject]@{SchemaVersion=1;CoordinatorName='LocalAI.HostGenerationCoordinator.v1'};EnrollmentPath='';OwnerSid=[string]$identity.OwnerSid;ProvisioningPrincipalSid=$provisioningSid;Identity=$identity}
}
function Get-LocalAIHgcJournalRoot {
 param([Parameter(Mandatory=$true)][string]$ProvisioningPrincipalSid)
 $base=Join-Path $script:T36CaseRoot 'hgc';$journalRoot=Join-Path $base 'Journal'
 New-Item -ItemType Directory -Path $journalRoot -Force|Out-Null
 $rootManifestPath=Join-Path $base 'coordinator-root.json';$activePath=Join-Path $journalRoot 'active.json'
 if(-not(Test-Path -LiteralPath $rootManifestPath -PathType Leaf)){
  $rootManifest=[pscustomobject]@{SchemaVersion=1;CoordinatorName='LocalAI.HostGenerationCoordinator.v1';HostId=[string]$script:LocalAIHgcCurrentHostId;OwnerSid=[string]$script:LocalAIHgcCurrentOwnerSid;ProvisioningPrincipalSid=[string]$ProvisioningPrincipalSid}
  [IO.File]::WriteAllText($rootManifestPath,(ConvertTo-Json -InputObject $rootManifest -Depth 8),(New-Object Text.UTF8Encoding($false)))
 }
 if(-not(Test-Path -LiteralPath $activePath -PathType Leaf)){
  $active=[pscustomobject]@{SchemaVersion=1;State='Free';HostId=[string]$script:LocalAIHgcCurrentHostId;OwnerSid=[string]$script:LocalAIHgcCurrentOwnerSid}
  [IO.File]::WriteAllText($activePath,(ConvertTo-Json -InputObject $active -Depth 16),(New-Object Text.UTF8Encoding($false)))
 }
 return $journalRoot
}
function Open-LocalAIHgcVerifiedMutex {
 param([Parameter(Mandatory=$true)]$EnrollmentContext)
 return [System.Threading.Mutex]::new($false,$script:LocalAIHgcMutexName)
}
function Test-LocalAIHgcExplicitAcl {
 param([string]$Path,[string]$ExpectedOwnerSid,[hashtable]$ExpectedRights)
 return $true
}
function Test-LocalAIHgcJournalFileAcl {
 param([string]$Path,[string]$OwnerSid,[string]$ProvisioningPrincipalSid)
 # Match the production verifier's output contract: validation stub emits no pipeline object.
}
function Get-T36Property {
 param($Object,[string]$Name,$Default=$null)
 if($null -eq $Object){return $Default}
 $property=$Object.PSObject.Properties[$Name]
 if($null -eq $property){return $Default}
 return $property.Value
}
$script:T36AtomicWriteFailure=$null
$script:T36AtomicReplaceCalls=New-Object System.Collections.ArrayList
$script:T36HgcSourcePath=[IO.Path]::GetFullPath($hgcPath)
$script:T36HgcSourceSha256=(Get-FileHash -LiteralPath $script:T36HgcSourcePath -Algorithm SHA256).Hash.ToLowerInvariant()
$script:T36HgcSourceRelativePath='LocalAI/Launcher/Engine/Coordination/HostGenerationCoordinator.ps1'
$hgcGitBlobShaOutput=& git -C $env:GITHUB_WORKSPACE hash-object -- $script:T36HgcSourceRelativePath
$hgcGitBlobShaExitCode=[int]$LASTEXITCODE
$script:T36HgcSourceGitBlobSha1=([string]$hgcGitBlobShaOutput).Trim().ToLowerInvariant()
if($hgcGitBlobShaExitCode -ne 0){throw('T36 git hash-object failed for pinned HGC source; exit='+$hgcGitBlobShaExitCode)}
if($script:T36HgcSourceGitBlobSha1 -notmatch '^[0-9a-f]{40}$'){throw('T36 git hash-object returned malformed HGC blob SHA-1: '+$script:T36HgcSourceGitBlobSha1)}
if($script:T36HgcSourceGitBlobSha1 -ne 'b51c2d41e1f39246e45fa6e210ba556e18d27d5c'){throw('T36 HGC Git blob SHA-1 differs from the pinned dependency: '+$script:T36HgcSourceGitBlobSha1)}
Write-Host ('T36_HGC_SOURCE_IDENTITY: gitBlobSha1='+$script:T36HgcSourceGitBlobSha1+'; sourceSha256='+$script:T36HgcSourceSha256)
$script:T36HgcReplaceLine=494
$script:T36HgcReplaceLineText=[IO.File]::ReadAllLines($script:T36HgcSourcePath)[$script:T36HgcReplaceLine-1]
if($script:T36HgcReplaceLineText -notmatch '^\s*\[System\.IO\.File\]::Replace\(\$temporaryPath,\$Path,\[System\.Management\.Automation\.Language\.NullString\]::Value\)\s*$'){throw 'T36 HGC File.Replace call-site does not match the pinned NullString.Value three-argument expression.'}
function Get-T36ReplacePathFacts {
 param([Parameter(Mandatory=$true)][string]$Value)
 $full=[System.IO.Path]::GetFullPath($Value)
 $root=[System.IO.Path]::GetPathRoot($full)
 $parent=[System.IO.Path]::GetDirectoryName($full)
 if([string]::IsNullOrWhiteSpace($parent)){throw('T36 could not resolve the parent directory for HGC File.Replace path: '+$full)}
 $exists=[bool][System.IO.File]::Exists($full)
 $parentExists=[bool][System.IO.Directory]::Exists($parent)
 if(-not $parentExists){throw('T36 HGC File.Replace parent directory does not exist: '+$parent)}
 return [pscustomobject]@{Value=[string]$Value;Length=[int]$Value.Length;RuntimeType=[string]$Value.GetType().FullName;FullPath=$full;PathRoot=$root;ParentPath=$parent;LeafExists=$exists;ParentDirectoryExists=$parentExists}
}
$captureAction={
 try{
  $frames=@(Get-PSCallStack)
  $functionFrameFound=[bool](@($frames|Where-Object{[string]$_.FunctionName -eq 'Write-LocalAIHgcAtomicJson'}).Count -gt 0)
  if(-not $functionFrameFound){throw 'Breakpoint call stack did not identify the live HGC writer function frame.'}
  $sourceValue=Get-Variable -Name 'temporaryPath' -ValueOnly -ErrorAction Stop
  $destinationValue=Get-Variable -Name 'Path' -ValueOnly -ErrorAction Stop
  if($null -eq $sourceValue -or $null -eq $destinationValue){throw 'HGC call-site local argument resolved to null.'}
  $source=Get-T36ReplacePathFacts -Value ([string]$sourceValue)
  $destination=Get-T36ReplacePathFacts -Value ([string]$destinationValue)
  $callStack=@($frames|ForEach-Object{[string]$_.FunctionName+'|'+[string]$_.ScriptName+'|'+[string]$_.ScriptLineNumber})
  $call=[pscustomobject]@{
   CaptureStatus='Captured';CaptureMechanism='WindowsPowerShell5.1 Set-PSBreakpoint line Action';LocalArgumentAccessConfirmed=$true
   FunctionName='Write-LocalAIHgcAtomicJson';FunctionFrameFound=$functionFrameFound
   CallSequence=[int]($script:T36AtomicReplaceCalls.Count+1);CapturedAtUtc=(Get-Date).ToUniversalTime().ToString('o');CallStack=$callStack
   HgcSourcePath=$script:T36HgcSourcePath;HgcSourceRelativePath=$script:T36HgcSourceRelativePath;HgcSourceGitBlobSha1=$script:T36HgcSourceGitBlobSha1;HgcSourceSha256=$script:T36HgcSourceSha256;HgcCallSiteLine=494;HgcCallSiteText=$script:T36HgcReplaceLineText
   TemporarySourcePath=$source.Value;TemporarySourcePathLength=$source.Length;TemporarySourcePathType=$source.RuntimeType
   TemporarySourceFullPath=$source.FullPath;TemporarySourcePathRoot=$source.PathRoot;TemporarySourceParentPath=$source.ParentPath
   TemporarySourceExists=$source.LeafExists;TemporarySourceParentExists=$source.ParentDirectoryExists
   DestinationPath=$destination.Value;DestinationPathLength=$destination.Length;DestinationPathType=$destination.RuntimeType
   DestinationFullPath=$destination.FullPath;DestinationPathRoot=$destination.PathRoot;DestinationParentPath=$destination.ParentPath
   DestinationFileExists=$destination.LeafExists;DestinationParentExists=$destination.ParentDirectoryExists
   BackupPathArgumentIndex=2;BackupPathExpression='[System.Management.Automation.Language.NullString]::Value';BackupPathExpressionRuntimeType='System.Management.Automation.Language.NullString';BackupPathBindingEvidence='Disposable Windows PowerShell 5.1 File.Replace control; pre-call breakpoint does not observe the evaluated argument'
  }
  $script:T36AtomicWriteCount++
 }catch{
  $call=[pscustomobject]@{
   CaptureStatus='LocalArgumentCaptureFailed';CaptureMechanism='WindowsPowerShell5.1 Set-PSBreakpoint line Action'
   LocalArgumentAccessConfirmed=$false;FunctionName='Write-LocalAIHgcAtomicJson'
   CallSequence=[int]($script:T36AtomicReplaceCalls.Count+1);CapturedAtUtc=(Get-Date).ToUniversalTime().ToString('o')
   HgcSourcePath=$script:T36HgcSourcePath;HgcSourceRelativePath=$script:T36HgcSourceRelativePath;HgcSourceGitBlobSha1=$script:T36HgcSourceGitBlobSha1;HgcSourceSha256=$script:T36HgcSourceSha256;HgcCallSiteLine=494;HgcCallSiteText=$script:T36HgcReplaceLineText
   CaptureErrorType=[string]$_.Exception.GetType().FullName;CaptureError=[string]$_.Exception.ToString()
  }
 }
 [void]$script:T36AtomicReplaceCalls.Add($call)
 $script:T36AtomicWriteFailure=$call
}
$script:T36AtomicReplaceBreakpoint=Set-PSBreakpoint -Script $script:T36HgcSourcePath -Line $script:T36HgcReplaceLine -Action $captureAction -ErrorAction Stop
if($null -eq $script:T36AtomicReplaceBreakpoint){throw 'T36 could not install the HGC File.Replace line breakpoint.'}
function Add-LocalAIHgcJournalEvent {
 param([Parameter(Mandatory=$true)][string]$JournalRoot,[Parameter(Mandatory=$true)]$Event)
 if(-not [bool]$script:T36HgcOriginalJournalWriterCapturedBeforeWrapper -or $null -eq $script:T36RealAddJournalEvent){throw 'T36 original HGC journal event writer was not captured before instrumented replacement.'}
 & $script:T36RealAddJournalEvent -JournalRoot $JournalRoot -Event $Event
 $script:T36EventWriteCount++
 Write-T36JournalTrace -Kind 'HgcEventAppendFlushed' -Path (Join-Path $JournalRoot 'events.jsonl')
}
function Get-T36ActiveJournal {$path=Join-Path (Join-Path $script:T36CaseRoot 'hgc') 'Journal\active.json';if(-not(Test-Path -LiteralPath $path -PathType Leaf)){return $null};return(Get-Content -LiteralPath $path -Raw -Encoding UTF8|ConvertFrom-Json)}

function Get-T36ProcessBrokerSchemaDefaults {
 return [ordered]@{
  ProcessLaunchIntentState='NotStarted';ProcessExecutionId='';WorkloadId='';ProcessAttemptId=''
  ProcessPrepareMessageId='';ProcessLaunchIntent=$null;ProcessLaunchIntentSha256='';ProcessLaunchIntentEventId=''
  ProcessStartCount=0;ProcessCreatedCount=0;ProcessStartedInJob=$null;ProcessRecordSha256=''
  BrokerGlobalProcessStartCount=0;BrokerGlobalProcessCreatedCount=0;ObserverTransferred=$false
  ObserverAccessMask=0;ProcessStartedInJobEventId=''
  ResumeAuthorizationCommitCount=0;PreviousSuspendCount=0;BrokerResumeThreadApiEntryCount=0
  BrokerResumeThreadApiReturnCount=0;ProcessResumedCount=0;ProcessDispatchId='';BrokerInstanceId=''
  BrokerPid=0;BrokerCreationFileTimeUtc=0;ResumeAuthorizationCommitted=$false;ResumeAuthorizationEventId=''
  ResumeBoundaryRecorded=$false;ResumeBoundaryRecordedEventId='';ResumeBoundaryRecordedSha256='';BrokerResumeResultSha256=''
  GenerationPermitted=$false;GenerationPermitIssued=$false;P6BRequired=$true
  ProcessTerminalEvidence=$null;ProcessTerminalEvidenceSha256='';ProcessTerminalEvidenceEventId=''
  ProcessChildExited=$false;ProcessExitCode=$null;ProcessSpoolEvidence=$null;ProcessLaunchNotAcceptedEventId=''
  BrokerNotAcceptedProofSha256='';LastHgcRecoveryEventId='';ProcessFixtureCompletionEventId=''
  LastProcessBrokerFailureEventId=''
 }
}
function Assert-T36InitialProcessBrokerSchema {
 param([Parameter(Mandatory=$true)]$Active)
 if($null -eq $Active){throw 'T36 initial active journal is missing immediately after lease admission.'}
 if([int]$Active.SchemaVersion -ne 1){throw ('T36 initial active SchemaVersion must remain 1; actual='+[string]$Active.SchemaVersion)}
 $defaults=Get-T36ProcessBrokerSchemaDefaults
 if($defaults.Count -ne 46){throw ('T36 harness schema inventory must contain exactly 46 fields; actual='+$defaults.Count)}
 foreach($name in @($defaults.Keys)){
  $property=$Active.PSObject.Properties[[string]$name]
  if($null -eq $property){throw ('T36 initial active journal is missing ProcessBroker schema property: '+[string]$name)}
  $expected=$defaults[$name];$actual=$property.Value
  if($null -eq $expected){
   if($null -ne $actual){throw ('T36 initial active property must be null: '+[string]$name)}
  }elseif($expected -is [string]){
   if($actual -isnot [string] -or [string]$actual -cne [string]$expected){throw ('T36 initial active string default mismatch: '+[string]$name)}
  }elseif($expected -is [bool]){
   if($actual -isnot [bool] -or [bool]$actual -ne [bool]$expected){throw ('T36 initial active Boolean default mismatch: '+[string]$name)}
  }else{
   if($null -eq $actual -or $actual -is [bool]){throw ('T36 initial active numeric default has the wrong type: '+[string]$name)}
   try{$actualNumber=[Int64]$actual}catch{throw ('T36 initial active numeric default is not numeric: '+[string]$name)}
   if($actualNumber -ne [Int64]$expected){throw ('T36 initial active numeric default mismatch: '+[string]$name)}
  }
 }
 $sourceText=Get-Content -LiteralPath $hgcPath -Raw -Encoding UTF8
 $constructorMatch=[regex]::Match($sourceText,'(?s)\$newState\s*=\s*\[pscustomobject\]@\{(.*?)\r?\n\s{8}\}')
 if(-not $constructorMatch.Success){throw 'T36 could not locate the initial HGC $newState constructor for source-level schema verification.'}
 $constructorNames=@([regex]::Matches($constructorMatch.Groups[1].Value,'(?:^|[;\r\n])\s*([A-Za-z_]\w*)\s*=')|ForEach-Object{$_.Groups[1].Value})
 foreach($name in @($defaults.Keys)){
  $declared=@($constructorNames|Where-Object{$_ -ceq [string]$name}).Count
  if($declared -ne 1){throw ('T36 HGC initial constructor must declare '+[string]$name+' exactly once; actual='+$declared)}
 }
 $assignmentMatches=[regex]::Matches($sourceText,'(?im)\$(?:active|unresolved)\.([A-Za-z_]\w*)\s*=')
 $lifecycleNames=@($assignmentMatches|ForEach-Object{$_.Groups[1].Value}|Where-Object{
  $_ -match '^(Process|Workload|Broker|Observer|Resume|Previous|LastProcess)' -or
  $_ -in @('GenerationPermitted','GenerationPermitIssued','P6BRequired','LastHgcRecoveryEventId')
 }|Where-Object{$_ -ne 'ProcessCreationFileTimeUtc'}|Sort-Object -Unique)
 $unexpected=@($lifecycleNames|Where-Object{$defaults.Keys -notcontains $_})
 $missing=@($defaults.Keys|Where-Object{$lifecycleNames -notcontains $_})
 if($unexpected.Count -gt 0){throw ('T36 HGC lifecycle writes fields outside the approved ProcessBroker schema: '+($unexpected -join ','))}
 if($missing.Count -gt 0){throw ('T36 HGC lifecycle writes are not fully represented in initial constructor: '+($missing -join ','))}
 return [pscustomobject]@{Verified=$true;Count=[int]$defaults.Count;Names=@($defaults.Keys)}
}
$script:T36InitialProcessBrokerSchemaEvidence=$null
function Write-T36WorkerResult {
 param([Parameter(Mandatory=$true)]$Value)
 $path=[IO.Path]::GetFullPath([string]$config.ResultPath);$json=ConvertTo-Json -InputObject $Value -Depth 40
 $bytes=(New-Object Text.UTF8Encoding($false)).GetBytes($json)
 $stream=New-Object IO.FileStream($path,[IO.FileMode]::Create,[IO.FileAccess]::Write,[IO.FileShare]::Read)
 try{$stream.Write($bytes,0,$bytes.Length);$stream.Flush($true)}finally{$stream.Dispose()}
}
try {
 $action=[string]$config.Action
 if($action -eq 'Fixture'){
  $origin=[pscustomobject]@{OriginKind='InteractiveRequest';RequestId=[Guid]::NewGuid().ToString('N');WorkspaceId=[string]$config.CaseId;ConversationId=[string]$config.CaseId;TurnId=[string]$config.CaseId}
  $admission=Acquire-LocalAIInteractiveGenerationLease -WorkspaceRoot $workspaceRoot -Origin $origin -PayloadSha256 ('0'*64)
  if([string]$admission.Status -ne 'Admitted'){throw('HGC fixture lease admission failed: '+[string]$admission.Reason)}
  $script:T36InitialProcessBrokerSchemaEvidence=Assert-T36InitialProcessBrokerSchema -Active (Get-T36ActiveJournal)
  $fixture=Invoke-LocalAIHgcNoInferenceBrokerFixtureInternal -Lease $admission.Lease -FixtureId ([string]$config.FixtureId) -ExpectedBrokerInstanceId ([string]$config.BrokerInstanceId)
  $active=Get-T36ActiveJournal
  Write-T36WorkerResult ([pscustomobject]@{
   Status='FixtureReturned';FixtureStatus=[string]$fixture.Status
   ProcessExecutionId=[string]$fixture.ProcessExecutionId;PrepareMessageId=[string]$fixture.PrepareMessageId
   DispatchId=[string]$fixture.DispatchId;BrokerInstanceId=[string]$fixture.BrokerInstanceId
   ResumePreviousSuspendCount=[int]$fixture.ResumeResult.PreviousSuspendCount
   ActiveState=[string]$active.State;ProcessLaunchIntentState=[string]$active.ProcessLaunchIntentState
   HgcAtomicWriteCount=[int]$script:T36AtomicWriteCount;HgcJournalEventWriteCount=[int]$script:T36EventWriteCount
   AtomicWriteFailure=$script:T36AtomicWriteFailure;AtomicReplaceCallCount=[int]$script:T36AtomicReplaceCalls.Count
   AtomicReplaceCalls=@($script:T36AtomicReplaceCalls.ToArray())
   GenerationPermitted=[bool]$active.GenerationPermitted;GenerationPermitIssued=[bool]$active.GenerationPermitIssued;P6BRequired=[bool]$active.P6BRequired
  })
  exit 0
 }
 elseif($action -eq 'Recovery'){
  $recovery=Connect-LocalAIHgcProcessBrokerRecoveryInternal -WorkspaceRoot $workspaceRoot -ExpectedBrokerInstanceId ([string]$config.BrokerInstanceId) -ProcessExecutionId ([string]$config.ProcessExecutionId) -PrepareMessageId ([string]$config.PrepareMessageId) -ProcessRecordSha256 ([string]$config.ProcessRecordSha256)
  $active=Get-T36ActiveJournal
  if([string]$recovery.Status -eq 'PrepareNotAcceptedReconciled'){
   Write-T36WorkerResult ([pscustomobject]@{
    Status=[string]$recovery.Status;ProcessExecutionId=[string]$recovery.ProcessExecutionId;LeaseReleased=[bool]$recovery.LeaseReleased
    ProcessStartCount=[int]$recovery.ProcessStartCount;ProcessCreatedCount=[int]$recovery.ProcessCreatedCount
    ActiveState=[string]$active.State;ProcessLaunchIntentState=[string]$active.ProcessLaunchIntentState
    GenerationPermitted=[bool]$active.GenerationPermitted;GenerationPermitIssued=[bool]$active.GenerationPermitIssued;P6BRequired=[bool]$active.P6BRequired
    HgcAtomicWriteCount=[int]$script:T36AtomicWriteCount;HgcJournalEventWriteCount=[int]$script:T36EventWriteCount
   AtomicWriteFailure=$script:T36AtomicWriteFailure;AtomicReplaceCallCount=[int]$script:T36AtomicReplaceCalls.Count
   AtomicReplaceCalls=@($script:T36AtomicReplaceCalls.ToArray())
   })
   exit 0
  }
  if([string]$recovery.Status -ne 'ReattachedToSameLiveBroker'){throw('Unexpected HGC recovery status: '+[string]$recovery.Status)}
  $evidence=$recovery.WorkloadEvidence
  $observerIdentity=Get-LocalAIProcessBrokerObserverIdentity -ObserverHandle $recovery.Fixture.ObserverHandle
  $snapshot=[pscustomobject]@{
   Status='ReattachedToSameLiveBroker'
   BrokerInstanceId=[string]$recovery.Fixture.BrokerInstanceId
   ProcessExecutionId=[string]$recovery.Fixture.ProcessExecutionId;PrepareMessageId=[string]$recovery.Fixture.PrepareMessageId
   DispatchId=[string]$recovery.Fixture.DispatchId;ProcessRecordSha256=[string]$recovery.Fixture.ProcessRecordSha256
   ObserverProcessId=[int]$observerIdentity.ProcessId;ObserverCreationFileTimeUtc=[Int64]$observerIdentity.ProcessCreationFileTimeUtc
   RecordProcessId=[int]$recovery.Fixture.ProcessRecord.ProcessId;RecordCreationFileTimeUtc=[Int64]$recovery.Fixture.ProcessRecord.ProcessCreationFileTimeUtc
   NoPidReopen=[bool]$recovery.NoPidReopen;NoProcessScan=[bool]$recovery.NoProcessScan
   ResumeAuthorizationValidated=[bool]$evidence.ResumeAuthorizationValidated;ResumeCalled=[bool]$evidence.ResumeCalled
   ResumeThreadApiEntryCount=[int]$evidence.ResumeThreadApiEntryCount;ResumeThreadApiReturnCount=[int]$evidence.ResumeThreadApiReturnCount
   PreviousSuspendCount=[int]$evidence.PreviousSuspendCount;ProcessResumedCount=[int]$evidence.ProcessResumedCount
   TerminalDurable=[bool]$evidence.TerminalDurable;ActiveState=[string]$active.State
   ProcessLaunchIntentState=[string]$active.ProcessLaunchIntentState;ResumeAuthorizationCommitCount=[int]$active.ResumeAuthorizationCommitCount
   ActiveDispatchId=[string]$active.ProcessDispatchId;GenerationPermitted=[bool]$active.GenerationPermitted
   GenerationPermitIssued=[bool]$active.GenerationPermitIssued;P6BRequired=[bool]$active.P6BRequired
   HgcAtomicWriteCount=[int]$script:T36AtomicWriteCount;HgcJournalEventWriteCount=[int]$script:T36EventWriteCount
   AtomicWriteFailure=$script:T36AtomicWriteFailure;AtomicReplaceCallCount=[int]$script:T36AtomicReplaceCalls.Count
   AtomicReplaceCalls=@($script:T36AtomicReplaceCalls.ToArray())
  }
  if([bool]$config.CompleteAfterRecovery){
   $terminal=$null
   for($attempt=0;$attempt -lt 32;$attempt++){
    $candidate=Get-LocalAIHgcNoInferenceBrokerFixtureEvidenceInternal -Lease $recovery.Lease -Fixture $recovery.Fixture
    if([string]$candidate.Status -eq 'TerminalEvidenceReconciled'){$terminal=$candidate;break}
    if([string]$candidate.Status -ne 'BlockedUnresolved' -or [bool]$candidate.TerminalDurable){throw('Terminal evidence returned a non-retriable state: '+[string]$candidate.Status)}
    Start-Sleep -Milliseconds 300
   }
   if($null -eq $terminal){throw 'Broker did not produce durable terminal/descendant/output evidence within the bounded observation window.'}
   $completed=Complete-LocalAIHgcNoInferenceBrokerFixtureLeaseInternal -Lease $recovery.Lease -Fixture $recovery.Fixture -TerminalEvidence $terminal
   $after=Get-T36ActiveJournal
   $snapshot|Add-Member -NotePropertyName CompletionStatus -NotePropertyValue ([string]$completed.Status)
   $snapshot|Add-Member -NotePropertyName LeaseReleased -NotePropertyValue ([bool]$completed.LeaseReleased)
   $snapshot|Add-Member -NotePropertyName ActiveStateAfterCompletion -NotePropertyValue ([string]$after.State)
   $snapshot|Add-Member -NotePropertyName TerminalExitCode -NotePropertyValue ([int]$terminal.ExitCode)
   $snapshot|Add-Member -NotePropertyName TerminalJobActiveProcessCount -NotePropertyValue ([int]$terminal.Terminal.JobActiveProcessCount)
   $snapshot|Add-Member -NotePropertyName TerminalStdoutSha256 -NotePropertyValue ([string]$terminal.Terminal.Stdout.Sha256)
   $snapshot|Add-Member -NotePropertyName TerminalStderrSha256 -NotePropertyValue ([string]$terminal.Terminal.Stderr.Sha256)
   $snapshot|Add-Member -NotePropertyName TerminalStdoutPath -NotePropertyValue ([string]$terminal.Terminal.Stdout.Path)
   $snapshot|Add-Member -NotePropertyName TerminalStderrPath -NotePropertyValue ([string]$terminal.Terminal.Stderr.Path)
  }
  Write-T36WorkerResult $snapshot
  exit 0
 }
 else {throw('Unknown T36 worker action: '+$action)}
}
catch {
 $active=Get-T36ActiveJournal;$status='WorkerFailed'
 if($null -ne $active -and [string]$active.State -eq 'BlockedUnresolved'){$status='BlockedUnresolved'}
 $record=[pscustomobject]@{
  Status=$status;Error=[string]$_.Exception.Message
  HgcOriginalJournalWriterCapturedBeforeWrapper=[bool]$script:T36HgcOriginalJournalWriterCapturedBeforeWrapper
  ErrorType=[string]$_.Exception.GetType().FullName
  ErrorStackTrace=[string]$_.ScriptStackTrace
  ErrorPosition=[string]$_.InvocationInfo.PositionMessage
  ErrorExceptionText=[string]$_.Exception.ToString()
  ErrorInnerException=[string](Get-T36Property -Object $_.Exception.InnerException -Name 'Message' -Default '')
  AtomicWriteFailure=$script:T36AtomicWriteFailure
  AtomicReplaceCallCount=[int]$script:T36AtomicReplaceCalls.Count
  AtomicReplaceCalls=@($script:T36AtomicReplaceCalls.ToArray())
  ActiveState=[string](Get-T36Property -Object $active -Name 'State' -Default '')
  ProcessLaunchIntentState=[string](Get-T36Property -Object $active -Name 'ProcessLaunchIntentState' -Default '')
  ProcessExecutionId=[string](Get-T36Property -Object $active -Name 'ProcessExecutionId' -Default '')
  PrepareMessageId=[string](Get-T36Property -Object $active -Name 'ProcessPrepareMessageId' -Default '')
  ProcessRecordSha256=[string](Get-T36Property -Object $active -Name 'ProcessRecordSha256' -Default '')
  LastProcessBrokerFailureEventId=[string](Get-T36Property -Object $active -Name 'LastProcessBrokerFailureEventId' -Default '')
  InitialProcessBrokerSchemaVerified=[bool]($null -ne $script:T36InitialProcessBrokerSchemaEvidence -and [bool]$script:T36InitialProcessBrokerSchemaEvidence.Verified)
  InitialProcessBrokerSchemaCount=[int](Get-T36Property -Object $script:T36InitialProcessBrokerSchemaEvidence -Name 'Count' -Default 0)
  InitialProcessBrokerSchemaNames=@(Get-T36Property -Object $script:T36InitialProcessBrokerSchemaEvidence -Name 'Names' -Default @())
  DispatchId=[string](Get-T36Property -Object $active -Name 'ProcessDispatchId' -Default '')
  ResumeAuthorizationCommitCount=[int](Get-T36Property -Object $active -Name 'ResumeAuthorizationCommitCount' -Default 0)
  GenerationPermitted=[bool](Get-T36Property -Object $active -Name 'GenerationPermitted' -Default $false)
  GenerationPermitIssued=[bool](Get-T36Property -Object $active -Name 'GenerationPermitIssued' -Default $false)
  P6BRequired=[bool](Get-T36Property -Object $active -Name 'P6BRequired' -Default $true)
  HgcAtomicWriteCount=[int]$script:T36AtomicWriteCount;HgcJournalEventWriteCount=[int]$script:T36EventWriteCount
 }
 Write-T36WorkerResult $record
 exit 0
}
'@
function Get-T36BrokerManagedBoundaries {param([string]$CaseRoot);return @((Get-T36NativeEvents $CaseRoot)|Where-Object{[string]$_.event -eq 'BrokerManagedBoundary'})}
function Get-T36BoundaryNames {param([string]$CaseRoot);return @((Get-T36BrokerManagedBoundaries $CaseRoot)|ForEach-Object{[string]$_.boundary})}
function Assert-T36BrokerFaultJournal {
 param([int]$Point,[string]$CaseRoot,$Active,$Broker)
 $types=@((Get-T36BrokerEvents $CaseRoot)|ForEach-Object{[string]$_.EventType})
 $native=Get-T36NativeEvents $CaseRoot
 $create=@($native|Where-Object{[string]$_.event -eq 'CreateProcessWNativeResultCaptured'})
 $resume=@($native|Where-Object{[string]$_.event -eq 'ResumeThreadShimNativeResultCaptured'})
 $createEntry=@($native|Where-Object{[string]$_.event -eq 'CreateProcessWShimEntered'})
 $resumeEntry=@($native|Where-Object{[string]$_.event -eq 'ResumeThreadShimEntered'})
 $boundaries=Get-T36BoundaryNames $CaseRoot
 Assert-T36 ($createEntry.Count -eq $(if($Point -eq 1){0}else{1})) ("Broker point "+$Point+": CreateProcessW shim entry count exact")
 Assert-T36 ($create.Count -eq $(if($Point -eq 1){0}else{1})) ("Broker point "+$Point+": native CreateProcessW result count exact")
 Assert-T36 ($resumeEntry.Count -eq $(if($Point -ge 7){1}else{0})) ("Broker point "+$Point+": ResumeThread shim entry count exact")
 Assert-T36 ($resume.Count -eq $(if($Point -ge 7){1}else{0})) ("Broker point "+$Point+": native ResumeThread result count exact")
 if($Point -ge 2){
  Assert-T36 ([int]$create[0].nativeSuccess -eq 1) ("Broker point "+$Point+": real CreateProcessW succeeded")
  Assert-T36 ([int]$create[0].processId -gt 0 -and [int]$create[0].threadId -gt 0 -and [Int64]$create[0].processCreationFileTimeUtc -gt 0) ("Broker point "+$Point+": exact native PID/TID/creation FILETIME captured")
  Assert-T36 ([Int64]$create[0].controllerObserverHandle -gt 0 -and [int]$create[0].controllerObserverDuplicateError -eq 0 -and [int]$create[0].identityEvidenceValid -eq 1) ("Broker point "+$Point+": exact restricted observer and identity evidence valid")
  Assert-T36 ($boundaries -contains 'CreateProcessWNativeResultCapturedAndReturnHeld') ("Broker point "+$Point+": native result held before ProcessFactory return")
 }
 if($Point -eq 1){Assert-T36 (-not ($types -contains 'ProcessCreateCallEntered')) 'Broker point 1: no CreateProcessW entry'}
 elseif($Point -eq 2){
  Assert-T36 ($types -contains 'ProcessCreateNativeResultHeldBeforeManagedReturn') 'Broker point 2: Broker recorded native result-held state'
  Assert-T36 (-not ($boundaries -contains 'CreateProcessWNativeResultReturnedToProcessFactoryBeforeVerification')) 'Broker point 2: result not returned to ProcessFactory'
  Assert-T36 (-not ($types -contains 'ProcessStartedInJobCommitted')) 'Broker point 2: ProcessStartedInJob not committed'
  Assert-T36 (-not (Test-Path -LiteralPath (Join-Path $Broker.Root ([string]$Active.ProcessExecutionId+'.process-started.json')) -PathType Leaf)) 'Broker point 2: ProcessStartedInJob file absent'
 }elseif($Point -eq 3){
  Assert-T36 ($boundaries -contains 'CreateProcessWNativeResultReturnedToProcessFactoryBeforeVerification') 'Broker point 3: native result returned to ProcessFactory'
  Assert-T36 ($types -contains 'ProcessCreateCallReturned') 'Broker point 3: Broker observed CreateProcessW return'
  Assert-T36 (-not ($types -contains 'ProcessStartedInJobCommitted')) 'Broker point 3: Job/record verification uncommitted'
 }elseif($Point -eq 4){
  Assert-T36 ($types -contains 'ProcessStartedInJobCommitted') 'Broker point 4: ProcessStartedInJob committed'
  Assert-T36 (-not [bool](Get-T36Property $Active 'ObserverTransferred' $false)) 'Broker point 4: observer handoff not accepted by HGC'
 }elseif($Point -eq 5){
  Assert-T36 ($types -contains 'ProcessStartedInJobCommitted') 'Broker point 5: ProcessStartedInJob committed'
  Assert-T36 ([bool]$Active.ObserverTransferred) 'Broker point 5: HGC durably accepted observer handoff'
  Assert-T36 ([int]$Active.ResumeAuthorizationCommitCount -eq 0) 'Broker point 5: no resume authorization'
 }elseif($Point -eq 6){
  Assert-T36 ([int]$Active.ResumeAuthorizationCommitCount -eq 1 -and [string]$Active.ProcessDispatchId -match '^[0-9a-f]{32}$') 'Broker point 6: exactly one durable HGC authorization/DispatchId'
  Assert-T36 (-not ($types -contains 'ResumeBoundaryRecordedValidated')) 'Broker point 6: Broker had not validated acknowledgement'
  Assert-T36 ($resume.Count -eq 0) 'Broker point 6: ResumeThread not called'
 }elseif($Point -eq 7){
  Assert-T36 ([int]$resume[0].nativeSuccess -eq 1 -and [UInt32]$resume[0].previousSuspendCount -eq 1) 'Broker point 7: real ResumeThread succeeded, previous suspend count one'
  Assert-T36 ([int]$resume[0].processId -gt 0 -and [int]$resume[0].threadId -gt 0 -and [int]$resume[0].identityEvidenceValid -eq 1) 'Broker point 7: exact PID/TID evidence valid'
  Assert-T36 ($boundaries -contains 'ResumeThreadNativeResultCapturedAndReturnHeld') 'Broker point 7: result held before ProcessFactory received it'
  Assert-T36 (-not ($boundaries -contains 'ResumeThreadNativeResultReturnedToProcessFactoryBeforeBrokerEvidence')) 'Broker point 7: result not yet returned to ProcessFactory'
  Assert-T36 (-not ($types -contains 'ResumeThreadApiReturned')) 'Broker point 7: durable Broker return evidence absent'
 }elseif($Point -eq 8){
  Assert-T36 ([int]$resume[0].nativeSuccess -eq 1 -and [UInt32]$resume[0].previousSuspendCount -eq 1) 'Broker point 8: real ResumeThread succeeded, previous suspend count one'
  Assert-T36 ($boundaries -contains 'ResumeThreadNativeResultReturnedToProcessFactoryBeforeBrokerEvidence') 'Broker point 8: result returned to ProcessFactory'
  Assert-T36 (-not ($types -contains 'ResumeThreadApiReturned')) 'Broker point 8: durable Broker return evidence absent'
 }elseif($Point -eq 9){
  Assert-T36 ([int]$resume[0].nativeSuccess -eq 1 -and [UInt32]$resume[0].previousSuspendCount -eq 1) 'Broker point 9: real ResumeThread succeeded, previous suspend count one'
  Assert-T36 ($types -contains 'ResumeThreadApiReturned') 'Broker point 9: Broker return evidence committed'
  Assert-T36 (-not ($types -contains 'ProcessTerminalEvidenceCommitted')) 'Broker point 9: terminal commit absent'
  Assert-T36 (-not (Test-Path -LiteralPath (Join-Path $Broker.Root ([string]$Active.ProcessExecutionId+'.terminal.json')) -PathType Leaf)) 'Broker point 9: terminal record absent'
 }
 if($Point -ge 7){
  Assert-T36 ([int]$Active.ResumeAuthorizationCommitCount -eq 1) ("Broker point "+$Point+": exactly one authorization durable")
  Assert-T36 ([string]$Active.ProcessDispatchId -match '^[0-9a-f]{32}$') ("Broker point "+$Point+": original DispatchId canonical")
 }
}
function Get-T36EvidenceHashes {
 param([string]$CaseRoot,[string]$BrokerRoot)
 $paths=@((Join-Path $CaseRoot 'native-boundary-evidence.jsonl'),(Join-Path $BrokerRoot 'broker-events.jsonl'),(Join-Path (Join-Path $CaseRoot 'hgc') 'Journal\active.json'),(Join-Path (Join-Path $CaseRoot 'hgc') 'Journal\events.jsonl'),(Join-Path $CaseRoot 'hgc-journal-trace.jsonl'))
 $active=Read-JsonFile (Join-Path (Join-Path $CaseRoot 'hgc') 'Journal\active.json')
 $execution=[string](Get-T36Property $active 'ProcessExecutionId' '')
 if($execution -match '^[0-9a-f]{32}'){
  $paths+=Join-Path $BrokerRoot ($execution+'.process-started.json');$paths+=Join-Path $BrokerRoot ($execution+'.terminal.json')
  $spool=Join-Path (Join-Path $BrokerRoot 'spool') $execution;$paths+=Join-Path $spool 'stdout.bin';$paths+=Join-Path $spool 'stderr.bin'
 }
 $items=@()
 foreach($path in $paths){$exists=Test-Path -LiteralPath $path -PathType Leaf;$items+=[pscustomobject]@{Path=$path;Exists=[bool]$exists;Sha256=$(if($exists){Get-FileSha256 $path}else{'ABSENT'})}}
 return ,$items
}
function Invoke-T36BrokerCrashPoint {
 param([Parameter(Mandatory=$true)][ValidateRange(1,9)][int]$Point)
 $start=$script:AssertionCount;$phase='Broker-loss';$case=New-T36CaseRoot -Point $Point -Phase $phase
 $shim=$null;$broker=$null;$child=$null
 try{
  $shim=Compile-T36Shim -CaseRoot $case;Set-T36CaseEnvironment -CaseRoot $case -ShimPath $shim.Path
  $broker=Start-T36Broker -CaseRoot $case -ShimPath $shim.Path -FaultPoint $Point -HgcLossPoint 0
  $caseId=[Guid]::NewGuid().ToString('N')
  $fixture=Invoke-T36Worker -CaseRoot $case -CaseId $caseId -WorkspaceRoot (Join-Path $case 'workspace') -Action 'Fixture' -BrokerInstanceId $broker.InstanceId -FixtureId 'stdout-stderr-exit7' -TimeoutSeconds 50

  if($Point -eq 1){
   [void](Write-T36Point1Diagnostics -Label 'immediately after HGC worker return' -Broker $broker -Worker $fixture)
   Assert-T36 ($fixture.ExitCode -eq 0 -and $null -ne $fixture.Result) 'Broker point 1: HGC worker wrote its failure result'
   $brokerExitEvidence=$null;$brokerExitReadFailure=''
   try{$brokerExitEvidence=Get-T36ProcessTerminationEvidence -Process $broker.Process -CapturedHandle $broker.ProcessHandle -ExpectedProcessId $broker.Pid -HandleCapturePhase $broker.HandleCapturePhase -HandleCaptureHasExited $broker.HandleCaptureHasExited -TimeoutSeconds 20}
   catch{$brokerExitReadFailure=[string]$_.Exception.Message}
   $point1Diagnostics=Write-T36Point1Diagnostics -Label 'final state before any Broker cleanup' -Broker $broker -Worker $fixture -BrokerExitEvidence $brokerExitEvidence -BrokerExitReadFailure $brokerExitReadFailure
   $active=Get-T36Active -CaseRoot $case
   Assert-T36SafetyState -Active $active -Label 'Broker point 1'
   Assert-T36NoRetry -CaseRoot $case -Label 'Broker point 1' -Active $active
   Assert-T36 ([bool]$fixture.Result.InitialProcessBrokerSchemaVerified -and [int]$fixture.Result.InitialProcessBrokerSchemaCount -eq 46) 'Broker point 1: all 46 ProcessBroker properties were verified in persisted initial active JSON before fixture dispatch'
   Assert-T36 (@($fixture.Result.InitialProcessBrokerSchemaNames).Count -eq 46 -and @($fixture.Result.InitialProcessBrokerSchemaNames|Select-Object -Unique).Count -eq 46) 'Broker point 1: initial schema evidence contains 46 unique property names'
   Assert-T36 ([string]$active.ProcessLaunchIntentState -eq 'OutcomeUnknown') 'Broker point 1: durable HGC intent is unresolved after interrupted Prepare IPC'
   Assert-T36 ([string]$active.State -notin @('Free','RestoredVerified')) 'Broker point 1: no premature HGC/P6-A release'
   $point1Events=Get-T36HgcEvents $case
   $intentEvents=@($point1Events|Where-Object{[string]$_.EventType -eq 'ProcessLaunchIntentCommitted'})
   $unknownEvents=@($point1Events|Where-Object{[string]$_.EventType -eq 'ProcessBrokerInteractionOutcomeUnknown'})
   Assert-T36 ($intentEvents.Count -eq 1) 'Broker point 1: exactly one durable ProcessLaunchIntentCommitted event is available for lineage comparison'
   Assert-T36 ($unknownEvents.Count -eq 1) 'Broker point 1: exactly one durable ProcessBrokerInteractionOutcomeUnknown event was committed'
   $intentEvent=$intentEvents[0];$unknownEvent=$unknownEvents[0]
   Assert-T36 ([string]$active.ProcessLaunchIntentEventId -ceq [string]$intentEvent.EventId) 'Broker point 1: persisted active state identifies the exact committed intent EventId'
   Assert-T36 ([string]$intentEvent.ProcessExecutionId -ceq [string]$active.ProcessExecutionId -and [string]$intentEvent.MessageId -ceq [string]$active.ProcessPrepareMessageId) 'Broker point 1: intent event matches the exact persisted execution and Prepare message IDs'
   Assert-T36 ([string]$unknownEvent.ProcessExecutionId -ceq [string]$active.ProcessExecutionId -and [string]$unknownEvent.WorkloadId -ceq [string]$active.WorkloadId -and [string]$unknownEvent.AttemptId -ceq [string]$active.ProcessAttemptId -and [string]$unknownEvent.PrepareMessageId -ceq [string]$active.ProcessPrepareMessageId) 'Broker point 1: outcome-unknown event correlates to the exact execution/workload/attempt/Prepare lineage'
   Assert-T36 ([string]$unknownEvent.ProcessDispatchId -ceq [string]$active.ProcessDispatchId) 'Broker point 1: outcome-unknown event preserves the exact active ProcessDispatchId lineage'
   Assert-T36 ([string]$active.ProcessDispatchId -ceq '') 'Broker point 1: no DispatchId was allocated before CreateProcessW entry'
   Assert-T36 ([string]$active.LastProcessBrokerFailureEventId -ceq [string]$unknownEvent.EventId) 'Broker point 1: reloaded persisted active JSON contains the exact ProcessBrokerInteractionOutcomeUnknown EventId'
   Assert-T36 ([string]$fixture.Result.LastProcessBrokerFailureEventId -ceq [string]$unknownEvent.EventId) 'Broker point 1: worker readback independently reports the same persisted failure EventId'
   Assert-T36 ([bool]$fixture.Result.HgcOriginalJournalWriterCapturedBeforeWrapper) 'Broker point 1: original HGC journal event writer ScriptBlock captured before instrumented replacement'
   Assert-T36 ($point1Diagnostics.WorkerStatus -eq 'WorkerFailed') 'Broker point 1: HGC worker reports WorkerFailed, not a fabricated success'
   Assert-T36 (-not [string]::IsNullOrWhiteSpace($point1Diagnostics.WorkerError) -and $point1Diagnostics.WorkerError -ne '<missing>') 'Broker point 1: HGC worker supplied a non-empty exception message'
   $protocolSourcePath=Join-Path $script:CoordinationRoot 'ProcessBrokerProtocol.ps1'
   Assert-T36Point1IpcDisconnectProvenance -WorkerResult $fixture.Result -ProtocolSourcePath $protocolSourcePath
   $faultMarker='P6B_T36_BROKER_FAULT 1 DurableHgcIntentBeforeCreateProcessWEntry'
   $markerMatches=[regex]::Matches($point1Diagnostics.BrokerStderr,[regex]::Escape($faultMarker))
   Assert-T36 ($markerMatches.Count -eq 1) 'Broker point 1: exact Test-Fault marker appears once in Broker stderr'
   Assert-T36 $point1Diagnostics.BrokerHasExited 'Broker point 1: retained Broker Process object reports HasExited=true before cleanup'
   Assert-T36 ($null -ne $brokerExitEvidence) 'Broker point 1: retained Broker Process termination evidence was captured'
   Assert-T36 ($brokerExitEvidence.ProcessId -eq $broker.Pid -and $brokerExitEvidence.WaitForExitCompleted) 'Broker point 1: termination wait belongs to the exact retained Broker Process object and PID'
   Assert-T36 ($broker.HandleCaptureProcessId -eq $broker.Pid -and $broker.HandleCaptureHasExited -eq $false -and $broker.HandleCapturePhase -match 'while HasExited=false') 'Broker point 1: original process handle was captured while the exact Broker PID was alive'
   Assert-T36 ($broker.ProcessHandle -is [IntPtr] -and $broker.ProcessHandle -ne [IntPtr]::Zero) 'Broker point 1: cached original Process.Handle is non-zero and retained with the Process object'
   Assert-T36 ([UInt32]$brokerExitEvidence.HandleProcessId -eq [UInt32]$broker.Pid) 'Broker point 1: GetProcessId confirms the cached original Broker process handle belongs to the original Broker PID'
   Assert-T36 ($brokerExitEvidence.ExitCode -is [UInt32] -and $brokerExitEvidence.ExitCodeType -eq 'System.UInt32' -and $brokerExitEvidence.HasExited) 'Broker point 1: retained-handle query returned a concrete UInt32 after confirmed termination'
   Assert-T36 ([UInt32]$brokerExitEvidence.ExitCode -eq [UInt32]81) 'Broker point 1: GetExitCodeProcess on the retained Broker handle reports exact injected exit code 81'
   Assert-T36 ([string]$point1Diagnostics.BrokerExitCode -ceq '81' -and [string]$point1Diagnostics.BrokerExitCodeType -ceq 'System.UInt32' -and $point1Diagnostics.BrokerHasExited) 'Broker point 1: diagnostics read back retained-handle exit code 81, UInt32 type and HasExited=true'
   $native=Get-T36NativeEvents $case
   $createEntry=@($native|Where-Object{[string]$_.event -eq 'CreateProcessWShimEntered'})
   $createResult=@($native|Where-Object{[string]$_.event -eq 'CreateProcessWNativeResultCaptured'})
   Assert-T36 ($createEntry.Count -eq 0) 'Broker point 1: zero CreateProcessW native shim entries'
   Assert-T36 ($createResult.Count -eq 0) 'Broker point 1: zero CreateProcessW native results'
   $resumeEntry=@($native|Where-Object{[string]$_.event -eq 'ResumeThreadShimEntered'})
   $resumeResult=@($native|Where-Object{[string]$_.event -eq 'ResumeThreadShimNativeResultCaptured'})
   Assert-T36 ($resumeEntry.Count -eq 0) 'Broker point 1: zero ResumeThread native shim entries'
   Assert-T36 ($resumeResult.Count -eq 0) 'Broker point 1: zero ResumeThread native results'
   $brokerEvents=Get-T36BrokerEvents $case
   $createEvents=@($brokerEvents|Where-Object{[string]$_.EventType -in @('ProcessCreateCallEntered','ProcessCreateCallReturned','ProcessCreateNativeResultHeldBeforeManagedReturn')})
   Assert-T36 ($createEvents.Count -eq 0) 'Broker point 1: zero Broker process-create entry/return/result-held events'
   $processStartedEvents=@($brokerEvents|Where-Object{[string]$_.EventType -eq 'ProcessStartedInJobCommitted'})
   Assert-T36 ($processStartedEvents.Count -eq 0) 'Broker point 1: zero Broker ProcessStartedInJob observer-creation commits'
   $hgcObserverEvents=@($point1Events|Where-Object{[string]$_.EventType -eq 'ProcessStartedInJobMatched'})
   Assert-T36 ($hgcObserverEvents.Count -eq 0) 'Broker point 1: zero HGC ProcessStartedInJob observer-match events'
   $resumeBrokerEvents=@($brokerEvents|Where-Object{[string]$_.EventType -in @('ResumeBoundaryRecordedValidated','ResumeThreadNativeResultHeldBeforeManagedReturn','ResumeThreadApiEntered','ResumeThreadApiReturned')})
   Assert-T36 ($resumeBrokerEvents.Count -eq 0) 'Broker point 1: zero Broker resume-boundary/native-entry/native-return events'
   $authorizationEvents=@($point1Events|Where-Object{[string]$_.EventType -eq 'ResumeAuthorizationCommitted'})
   Assert-T36 ($authorizationEvents.Count -eq 0) 'Broker point 1: zero durable HGC ResumeAuthorizationCommitted events'
   Assert-T36 (-not [bool]$active.ObserverTransferred -and $null -eq $active.ProcessStartedInJob -and [string]$active.ProcessStartedInJobEventId -eq '' -and [int]$active.ObserverAccessMask -eq 0) 'Broker point 1: persisted active state proves zero observer handoff'
   Assert-T36 (-not [bool]$active.ResumeAuthorizationCommitted -and [int]$active.ResumeAuthorizationCommitCount -eq 0 -and [string]$active.ResumeAuthorizationEventId -eq '') 'Broker point 1: persisted active state proves zero resume authorization'
   Assert-T36 (-not [bool]$active.ResumeBoundaryRecorded -and [string]$active.ResumeBoundaryRecordedEventId -eq '') 'Broker point 1: persisted active state proves zero resume-boundary acknowledgement'
   Assert-T36BrokerFaultJournal -Point 1 -CaseRoot $case -Active $active -Broker $broker
   Assert-T36JournalDurability -CaseRoot $case -Label 'Broker point 1'
   $hashes=Get-T36EvidenceHashes -CaseRoot $case -BrokerRoot $broker.Root
   Add-T36PointResult -Point 1 -Phase $phase -Status 'PASS' -Details 'durable HGC intent; worker reports interrupted IPC; exact Broker fault marker and exit 81; zero CreateProcessW entry/native calls' -AssertionStart $start -CaseRoot $case -Hashes $hashes
   return
  }

  if($Point -eq 9){
   Assert-T36 ($fixture.ExitCode -eq 0 -and $null -ne $fixture.Result -and [string]$fixture.Result.Status -eq 'FixtureReturned') 'Broker point 9: HGC fixture returned after child resume'
   $active=Get-T36Active -CaseRoot $case;$child=Get-T36NativeChild -CaseRoot $case
   $exit=Wait-T36ExactChildExit -Child $child -TimeoutSeconds 12
   Assert-T36 ($exit.Exited -and [UInt32]$exit.ExitCode -eq 7) 'Broker point 9: exact observer proves natural exit code 7'
   $recovery=Invoke-T36Worker -CaseRoot $case -CaseId $caseId -WorkspaceRoot (Join-Path $case 'workspace') -Action 'Recovery' -BrokerInstanceId $broker.InstanceId -ProcessExecutionId ([string]$active.ProcessExecutionId) -PrepareMessageId ([string]$active.ProcessPrepareMessageId) -ProcessRecordSha256 ([string]$active.ProcessRecordSha256) -CompleteAfterRecovery $false -TimeoutSeconds 30
   Assert-T36 ($recovery.ExitCode -eq 0 -and $null -ne $recovery.Result -and [string]$recovery.Result.Status -eq 'BlockedUnresolved') 'Broker point 9: HGC remained BlockedUnresolved without terminal commit'
  }else{Assert-T36 ($fixture.ExitCode -eq 0 -and $null -ne $fixture.Result -and [string]$fixture.Result.Status -eq 'WorkerFailed') ("Broker point "+$Point+": interrupted IPC remained unresolved")}
  $brokerExit=Wait-RunnerChild -Process $broker.Process -TimeoutSeconds 20 -Role ('Broker fault point '+$Point)
  Assert-T36 ($brokerExit -eq (80+$Point)) ("Broker point "+$Point+": Broker exited at exact injected boundary")
  $active=Get-T36Active -CaseRoot $case;Assert-T36SafetyState -Active $active -Label ("Broker point "+$Point)
  Assert-T36NoRetry -CaseRoot $case -Label ("Broker point "+$Point) -Active $active
  if($Point -ne 9){Assert-T36 ([string]$active.ProcessLaunchIntentState -eq 'OutcomeUnknown') ("Broker point "+$Point+": HGC preserved OutcomeUnknown")}else{Assert-T36 ([string]$active.State -eq 'BlockedUnresolved') 'Broker point 9: HGC remains BlockedUnresolved'}
  Assert-T36 ([string]$active.State -notin @('Free','RestoredVerified')) ("Broker point "+$Point+": no premature HGC/P6-A release")
  Assert-T36BrokerFaultJournal -Point $Point -CaseRoot $case -Active $active -Broker $broker
  if($Point -ge 2){
   if($null -eq $child){$child=Get-T36NativeChild -CaseRoot $case}
   Assert-T36 ([int]$child.Identity.ProcessId -gt 0) ("Broker point "+$Point+": exact retained observer identity available")
   $processExit=Wait-T36ExactChildExit -Child $child -TimeoutSeconds 15
   Assert-T36 $processExit.Exited ("Broker point "+$Point+": exact observer confirms child exit after Broker loss")
   if($Point -eq 9){Assert-T36 ([UInt32]$processExit.ExitCode -eq 7) 'Broker point 9: natural fixture exit code 7'}else{Assert-T36 ([UInt32]$processExit.ExitCode -ne 7) ("Broker point "+$Point+": Broker/Job loss ended child before normal fixture completion")}
  }
  Assert-T36JournalDurability -CaseRoot $case -Label ("Broker point "+$Point)
  $hashes=Get-T36EvidenceHashes -CaseRoot $case -BrokerRoot $broker.Root
  $detail=switch($Point){
   2 {'real CreateProcessW success captured; shim return held before ProcessFactory'}
   3 {'native result returned to ProcessFactory; Broker died before Job/record verification'}
   4 {'ProcessStartedInJob durable; Broker died before HGC observer handoff'}
   5 {'HGC received/journaled exact observer; Broker died on Ping before authorization'}
   6 {'HGC authorization committed; Broker died before ack validation'}
   7 {'real ResumeThread previous-count=1 captured; shim return held before ProcessFactory'}
   8 {'native ResumeThread result reached ProcessFactory; Broker died before durable return evidence'}
   9 {'exact child exit and Job empty; Broker died before terminal commit'}
  }
  Add-T36PointResult -Point $Point -Phase $phase -Status 'PASS' -Details $detail -AssertionStart $start -CaseRoot $case -Hashes $hashes
 }finally{if($null -ne $child -and $null -ne $child.Handle){try{$child.Handle.Dispose()}catch{}};Stop-T36Broker $broker}
}
function Get-T36EventIndex {
 param([object[]]$Events,[string]$Property,[string]$Value)
 for($i=0;$i -lt $Events.Count;$i++){if([string](Get-T36Property $Events[$i] $Property '') -eq $Value){return $i}}
 return -1
}
function Invoke-T36HgcLossPoint {
 param([Parameter(Mandatory=$true)][ValidateRange(10,16)][int]$Point,[switch]$SecondRestart)
 if(($Point -eq 16) -ne [bool]$SecondRestart){throw 'Only point 16 accepts -SecondRestart.'}
 $start=$script:AssertionCount;$phase='HGC-loss-restart';$case=New-T36CaseRoot -Point $Point -Phase $phase
 $shim=$null;$broker=$null;$child=$null
 try{
  $shim=Compile-T36Shim -CaseRoot $case;Set-T36CaseEnvironment -CaseRoot $case -ShimPath $shim.Path
  $loss=if($Point -in @(13,14)){$Point}else{0};$broker=Start-T36Broker -CaseRoot $case -ShimPath $shim.Path -FaultPoint 0 -HgcLossPoint $loss
  $fixtureId=if($Point -eq 16){'descendant-custody'}else{'stdout-stderr-exit7'}
  $stage=if($Point -eq 10){1}elseif($Point -eq 11){2}elseif($Point -eq 12){3}elseif($Point -eq 15){6}else{0}
  $caseId=[Guid]::NewGuid().ToString('N')
  $initial=Invoke-T36Worker -CaseRoot $case -CaseId $caseId -WorkspaceRoot (Join-Path $case 'workspace') -Action 'Fixture' -BrokerInstanceId $broker.InstanceId -FixtureId $fixtureId -HgcLossStage $stage -TimeoutSeconds 50
  if($Point -eq 16){Assert-T36 ($initial.ExitCode -eq 0 -and $null -ne $initial.Result -and [string]$initial.Result.Status -eq 'FixtureReturned') 'HGC point 16: descendant fixture resumed'}
  elseif($Point -in @(13,14)){Assert-T36 ($initial.ExitCode -eq 180) ("HGC point "+$Point+": Broker terminated HGC at loss boundary")}
  else{Assert-T36 ($initial.ExitCode -eq (160+$stage)) ("HGC point "+$Point+": HGC exited at frozen barrier stage "+$stage)}
  $active=Get-T36Active -CaseRoot $case
  Assert-T36 ($null -ne $active) ("HGC point "+$Point+": durable active journal survived HGC exit")
  Assert-T36 ([string]$active.BrokerInstanceId -eq [string]$broker.InstanceId) ("HGC point "+$Point+": same Broker instance persisted")
  Assert-T36SafetyState -Active $active -Label ("HGC point "+$Point)
  if($Point -eq 10){
   Assert-T36 ([string]$active.ProcessLaunchIntentState -eq 'IntentCommitted') 'HGC point 10: durable intent before Prepare'
   Assert-T36 ([string](Get-T36Property $active 'ProcessRecordSha256' '') -eq '') 'HGC point 10: no ProcessStartedInJob/observer'
   Assert-T36 (@((Get-T36NativeEvents $case)|Where-Object{[string]$_.event -eq 'CreateProcessWNativeResultCaptured'}).Count -eq 0) 'HGC point 10: no CreateProcessW entry'
  }elseif($Point -eq 11){
   Assert-T36 ([string]$active.ProcessLaunchIntentState -eq 'PreparedContainedWorkload') 'HGC point 11: prepared observer handoff durable'
   Assert-T36 ([bool]$active.ObserverTransferred) 'HGC point 11: observer handoff marker persisted'
   Assert-T36 ([int]$active.ResumeAuthorizationCommitCount -eq 0) 'HGC point 11: no authorization'
  }elseif($Point -eq 12){
   Assert-T36 ([string]$active.ProcessLaunchIntentState -eq 'ResumeAuthorizationCommitted') 'HGC point 12: authorization durable before ack'
   Assert-T36 ([int]$active.ResumeAuthorizationCommitCount -eq 1) 'HGC point 12: one authorization'
  }elseif($Point -in @(13,14)){
   Assert-T36 ([string]$active.ProcessLaunchIntentState -eq 'ResumeBoundaryRecorded') ("HGC point "+$Point+": one-use authorization/ack durable before loss")
   Assert-T36 ([int]$active.ResumeAuthorizationCommitCount -eq 1) ("HGC point "+$Point+": no second authorization")
  }elseif($Point -eq 15){
   Assert-T36 ([string]$active.ProcessLaunchIntentState -eq 'ProcessResumed') 'HGC point 15: resume result durable before HGC loss'
   Assert-T36 ([int]$active.BrokerResumeThreadApiReturnCount -eq 1 -and [int]$active.ProcessResumedCount -eq 1) 'HGC point 15: exactly one return and unsuspension'
  }elseif($Point -eq 16){
   Assert-T36 ([string]$active.ProcessLaunchIntentState -eq 'ProcessResumed') 'HGC point 16: workload resumed before restart'
   Assert-T36 ($fixtureId -eq 'descendant-custody') 'HGC point 16: descendant-custody fixture selected'
  }
  if($Point -gt 10){$child=Get-T36NativeChild -CaseRoot $case;Assert-T36 ([int]$child.Identity.ProcessId -gt 0) ("HGC point "+$Point+": exact retained observer identity valid")}
  $execution=[string](Get-T36Property $active 'ProcessExecutionId' '')
  $prepare=[string](Get-T36Property $active 'ProcessPrepareMessageId' '')
  $recordHash=[string](Get-T36Property $active 'ProcessRecordSha256' '')
  if($Point -eq 16){
   $first=Invoke-T36Worker -CaseRoot $case -CaseId $caseId -WorkspaceRoot (Join-Path $case 'workspace') -Action 'Recovery' -BrokerInstanceId $broker.InstanceId -ProcessExecutionId $execution -PrepareMessageId $prepare -ProcessRecordSha256 $recordHash -CompleteAfterRecovery $false -HgcLossStage 7 -TimeoutSeconds 40
   Assert-T36 ($first.ExitCode -eq 167) 'HGC point 16: first recovery HGC exited at second-restart barrier'
   $afterFirst=Get-T36Active -CaseRoot $case
   Assert-T36 ([string]$afterFirst.ProcessExecutionId -eq $execution -and [string]$afterFirst.ProcessPrepareMessageId -eq $prepare) 'HGC point 16: same execution/message IDs survived first restart'
   $recovery=Invoke-T36Worker -CaseRoot $case -CaseId $caseId -WorkspaceRoot (Join-Path $case 'workspace') -Action 'Recovery' -BrokerInstanceId $broker.InstanceId -ProcessExecutionId $execution -PrepareMessageId $prepare -ProcessRecordSha256 $recordHash -CompleteAfterRecovery $true -TimeoutSeconds 70
  }else{
   $recovery=Invoke-T36Worker -CaseRoot $case -CaseId $caseId -WorkspaceRoot (Join-Path $case 'workspace') -Action 'Recovery' -BrokerInstanceId $broker.InstanceId -ProcessExecutionId $execution -PrepareMessageId $prepare -ProcessRecordSha256 $recordHash -CompleteAfterRecovery $true -TimeoutSeconds 70
  }
  Assert-T36 ($recovery.ExitCode -eq 0 -and $null -ne $recovery.Result) ("HGC point "+$Point+": recovery worker wrote durable result")
  if($Point -eq 10){
   Assert-T36 ([string]$recovery.Result.Status -eq 'PrepareNotAcceptedReconciled') 'HGC point 10: Broker proved exact PrepareNotAccepted'
   Assert-T36 ([bool]$recovery.Result.LeaseReleased -and [string]$recovery.Result.ActiveState -eq 'Free') 'HGC point 10: release followed NotAccepted proof only'
   Assert-T36 ([int]$recovery.Result.ProcessStartCount -eq 0 -and [int]$recovery.Result.ProcessCreatedCount -eq 0) 'HGC point 10: Broker proved zero process creation'
  }else{
   Assert-T36 ([string]$recovery.Result.Status -eq 'ReattachedToSameLiveBroker') ("HGC point "+$Point+": same live Broker reattached")
   Assert-T36 ([string]$recovery.Result.BrokerInstanceId -eq [string]$broker.InstanceId) ("HGC point "+$Point+": same Broker instance")
   Assert-T36 ([string]$recovery.Result.ProcessExecutionId -eq $execution -and [string]$recovery.Result.PrepareMessageId -eq $prepare) ("HGC point "+$Point+": exact execution/message IDs preserved")
   Assert-T36 ([int]$recovery.Result.ObserverProcessId -eq [int]$recovery.Result.RecordProcessId) ("HGC point "+$Point+": fresh observer PID matches Broker record")
   Assert-T36 ([Int64]$recovery.Result.ObserverCreationFileTimeUtc -eq [Int64]$recovery.Result.RecordCreationFileTimeUtc) ("HGC point "+$Point+": observer creation time matches Broker record")
   Assert-T36 ([bool]$recovery.Result.NoPidReopen -and [bool]$recovery.Result.NoProcessScan) ("HGC point "+$Point+": no PID reopen/process scan")
   Assert-T36 ([string]$recovery.Result.CompletionStatus -eq 'DeterministicNoInferenceCompleted') ("HGC point "+$Point+": terminal evidence reconciled by original Broker")
   Assert-T36 ([bool]$recovery.Result.LeaseReleased -and [string]$recovery.Result.ActiveStateAfterCompletion -eq 'Free') ("HGC point "+$Point+": lease release followed terminal evidence")
   Assert-T36 ([int]$recovery.Result.TerminalJobActiveProcessCount -eq 0) ("HGC point "+$Point+": Job is empty")
   Assert-T36 ($recovery.Result.TerminalStdoutSha256 -match '^[0-9a-f]{64}$' -and $recovery.Result.TerminalStderrSha256 -match '^[0-9a-f]{64}$') ("HGC point "+$Point+": stream hashes are durable")
   if($Point -in @(11,12)){Assert-T36 ([int]$recovery.Result.ProcessResumedCount -eq 0) ("HGC point "+$Point+": child stayed suspended until safe cleanup")}
   if($Point -in @(13,14,15,16)){Assert-T36 ([int]$recovery.Result.ProcessResumedCount -eq 1) ("HGC point "+$Point+": Broker supervised one resumption")}
   if($Point -eq 16){
    $outPath=[string]$recovery.Result.TerminalStdoutPath;$errPath=[string]$recovery.Result.TerminalStderrPath
    Assert-T36 ((Get-FileSha256 $outPath) -eq [string]$recovery.Result.TerminalStdoutSha256) 'HGC point 16: stdout hash matches'
    Assert-T36 ((Get-FileSha256 $errPath) -eq [string]$recovery.Result.TerminalStderrSha256) 'HGC point 16: stderr hash matches'
    $outText=Get-Content -LiteralPath $outPath -Raw -Encoding UTF8;$errText=Get-Content -LiteralPath $errPath -Raw -Encoding UTF8
    Assert-T36 ($outText.Contains('P6B_PARENT_DESCENDANT_PID:') -and $outText.Contains('P6B_DESCENDANT_STDOUT')) 'HGC point 16: parent/descendant stdout captured'
    Assert-T36 ($errText.Contains('P6B_DESCENDANT_STDERR')) 'HGC point 16: descendant stderr captured'
    $reattach=@((Get-T36HgcEvents $case)|Where-Object{[string]$_.EventType -eq 'ProcessBrokerHgcRecoveryReattached'})
    Assert-T36 ($reattach.Count -eq 2) 'HGC point 16: two recovery events persisted'
    Assert-T36 (@($reattach|Select-Object -ExpandProperty ReattachedHgcPid -Unique).Count -eq 2) 'HGC point 16: restart identities are distinct'
   }
  }
  Assert-T36 (-not $broker.Process.HasExited) ("HGC point "+$Point+": Broker survived HGC restart")
  $after=Get-T36Active -CaseRoot $case
  Assert-T36SafetyState -Active $after -Label ("HGC point "+$Point+" after recovery")
  Assert-T36 ([string]$after.State -eq 'Free') ("HGC point "+$Point+": HGC released only after safe reconciliation")
  Assert-T36NoRetry -CaseRoot $case -Label ("HGC point "+$Point) -Active $after
  if($Point -eq 13){
   $events=Get-T36NativeEvents $case
   $lossIndex=Get-T36EventIndex -Events $events -Property 'boundary' -Value 'HgcPeerTerminationConfirmedBeforeResumeThreadShimEntry'
   $entryIndex=Get-T36EventIndex -Events $events -Property 'event' -Value 'ResumeThreadShimEntered'
   $resultIndex=Get-T36EventIndex -Events $events -Property 'event' -Value 'ResumeThreadShimNativeResultCaptured'
   Assert-T36 ($lossIndex -ge 0 -and $entryIndex -gt $lossIndex -and $resultIndex -gt $entryIndex) 'HGC point 13: HGC terminated before real ResumeThread entry/result'
  }elseif($Point -eq 14){
   $events=Get-T36NativeEvents $case
   $heldIndex=Get-T36EventIndex -Events $events -Property 'boundary' -Value 'ResumeThreadNativeResultCapturedAndReturnHeld'
   $lossIndex=Get-T36EventIndex -Events $events -Property 'boundary' -Value 'HgcPeerTerminationConfirmedWhileNativeResultHeld'
   $returnIndex=Get-T36EventIndex -Events $events -Property 'boundary' -Value 'ResumeThreadNativeResultReturnedToProcessFactoryBeforeBrokerEvidence'
   Assert-T36 ($heldIndex -ge 0 -and $lossIndex -gt $heldIndex -and $returnIndex -gt $lossIndex) 'HGC point 14: result-held, HGC exit, then managed return order proved'
  }
  Assert-T36JournalDurability -CaseRoot $case -Label ("HGC point "+$Point)
  $native=Get-T36NativeEvents $case
  if($Point -eq 10){Assert-T36 (@($native|Where-Object{[string]$_.event -eq 'CreateProcessWNativeResultCaptured'}).Count -eq 0) 'HGC point 10: no CreateProcessW result'}
  else{Assert-T36 (@($native|Where-Object{[string]$_.event -eq 'CreateProcessWNativeResultCaptured'}).Count -eq 1) ("HGC point "+$Point+": one CreateProcessW result")}
  if($Point -in @(13,14,15,16)){
   $resumeNative=@($native|Where-Object{[string]$_.event -eq 'ResumeThreadShimNativeResultCaptured'})
   Assert-T36 ($resumeNative.Count -eq 1) ("HGC point "+$Point+": exactly one native ResumeThread result")
   Assert-T36 ([int]$resumeNative[0].nativeSuccess -eq 1 -and [int]$resumeNative[0].processId -gt 0 -and [int]$resumeNative[0].threadId -gt 0 -and [int]$resumeNative[0].identityEvidenceValid -eq 1) ("HGC point "+$Point+": native result identity/success evidence valid")
   Assert-T36 (@((Get-T36BrokerEvents $case)|Where-Object{[string]$_.EventType -eq 'ResumeThreadApiReturned'}).Count -eq 1) ("HGC point "+$Point+": Broker return evidence committed once")
  }
  $hashes=Get-T36EvidenceHashes -CaseRoot $case -BrokerRoot $broker.Root
  $detail=if($Point -eq 14){'native result held; HGC terminated; result returned; Broker supervised'}elseif($Point -eq 13){'HGC terminated before ResumeThread entry; Broker resumed/supervised'}elseif($Point -eq 16){'same Broker across two HGC restarts; descendant custody verified'}elseif($Point -eq 10){'intent reconciled as PrepareNotAccepted with no child'}else{'same-Broker recovery, exact observer, journal durability and terminal custody verified'}
  Add-T36PointResult -Point $Point -Phase $phase -Status 'PASS' -Details $detail -AssertionStart $start -CaseRoot $case -Hashes $hashes
 }finally{if($null -ne $child -and $null -ne $child.Handle){try{$child.Handle.Dispose()}catch{}};Stop-T36Broker $broker}
}
function Add-T36PointResult {
 param([int]$Point,[string]$Phase,[string]$Status,[string]$Details,[int]$AssertionStart,[string]$CaseRoot='',[object[]]$Hashes=@())
 $record=[pscustomobject]@{Point=$Point;Phase=$Phase;Status=$Status;Details=$Details;Assertions=[int]($script:AssertionCount-$AssertionStart);CaseRoot=$CaseRoot;EvidenceHashes=@($Hashes)}
 [void]$script:PointResults.Add($record)
 Write-Host ('P6B_T36_POINT_RESULT: {0}={1}; assertions={2}; {3}' -f $Point,$Status,$record.Assertions,$Details)
 if(-not [string]::IsNullOrWhiteSpace($CaseRoot)){
  foreach($event in @(Get-T36NativeEvents $CaseRoot)){
   $name=[string](Get-T36Property $event 'event' '')
   $boundary=[string](Get-T36Property $event 'boundary' '')
   $success=[string](Get-T36Property $event 'nativeSuccess' '')
   $prev=[string](Get-T36Property $event 'previousSuspendCount' '')
   if((-not [string]::IsNullOrWhiteSpace($name)) -or (-not [string]::IsNullOrWhiteSpace($boundary))){
    Write-Host ('P6B_T36_BOUNDARY_EVIDENCE: point={0}; event={1}; boundary={2}; nativeSuccess={3}; previousSuspendCount={4}' -f $Point,$name,$boundary,$success,$prev)
   }
  }
  foreach($hash in @($Hashes)){Write-Host ('P6B_T36_EVIDENCE_FILE: point={0}; exists={1}; file={2}; sha256={3}' -f $Point,$hash.Exists,$hash.Path,$hash.Sha256)}
 }
}
function Invoke-T36PointGuard {
 param([int]$Point,[ValidateSet('Broker-loss','HGC-loss-restart')][string]$Phase,[scriptblock]$Action)
 $start=$script:AssertionCount
 try{& $Action}
 catch{
  $prior=@($script:PointResults|Where-Object{[int]$_.Point -eq $Point})
  if($prior.Count -eq 0){Add-T36PointResult -Point $Point -Phase $Phase -Status 'FAIL' -Details ([string]$_.Exception.Message) -AssertionStart $start}
  throw
 }
}
function Write-T36Summary {
 param([string]$Outcome,[string]$Failure)
 $lines=New-Object System.Collections.ArrayList
 [void]$lines.Add('P6B-T36 native-boundary integration matrix')
 [void]$lines.Add('Overall result: '+$Outcome)
 [void]$lines.Add('Assertion count: '+$script:AssertionCount)
 [void]$lines.Add('Broker unit and PipelineRunner contract execute as separate required workflow steps.')
 if(-not [string]::IsNullOrWhiteSpace($Failure)){[void]$lines.Add('Stop reason: '+$Failure)}
 foreach($item in $script:PointResults){
  [void]$lines.Add(('Point {0} | {1} | {2} | assertions={3} | {4}' -f $item.Point,$item.Phase,$item.Status,$item.Assertions,$item.Details))
  foreach($hash in @($item.EvidenceHashes)){[void]$lines.Add(('Point {0} evidence exists={1} SHA256={2} path={3}' -f $item.Point,$hash.Exists,$hash.Sha256,$hash.Path))}
 }
 $body=($lines -join [Environment]::NewLine)+[Environment]::NewLine
 if(-not [string]::IsNullOrWhiteSpace($script:SummaryPath)){[IO.File]::AppendAllText($script:SummaryPath,$body,(New-Object Text.UTF8Encoding($false)))}
 Write-Host $body
}
$failure=''
$outcome='FAIL'
try{
 Assert-T36 ($PSVersionTable.PSVersion.Major -eq 5 -and $PSVersionTable.PSVersion.Minor -eq 1 -and $PSVersionTable.PSEdition -eq 'Desktop') 'Windows PowerShell 5.1 Desktop is required'
 Assert-T36 ([Environment]::Is64BitProcess) '64-bit orchestrator process is required'
 Assert-T36 ($env:GITHUB_ACTIONS -eq 'true') 'GitHub Actions CI environment confirmed'
 Assert-T36 ($env:LOCALAI_P6B_TEST_HARNESS -eq '1') 'P6B test harness flag confirmed'
 Assert-T36 (-not [string]::IsNullOrWhiteSpace($env:RUNNER_TEMP)) 'RUNNER_TEMP is available'
  if($env:GITHUB_HEAD_REF -eq 'first-rc-hgc-nullstring-fix-2026-12-29'){Assert-T36 ($script:Point1CheckpointOnly) 'T36 correction PR is constrained to point-1 checkpoint mode'}
 $controllerRoot=Join-Path $env:RUNNER_TEMP ('P6B_T36_CONTROLLER_'+[Guid]::NewGuid().ToString('N'))
  New-Item -ItemType Directory -Path $controllerRoot -Force|Out-Null
  Test-T36NullStringFileReplaceBinding -CaseRoot $controllerRoot
  $script:Compiler=Initialize-VsX64Compiler
  $script:ClPath=$script:Compiler.ClPath
  $controllerShim=Compile-T36Shim -CaseRoot $controllerRoot
 Set-T36CaseEnvironment -CaseRoot $controllerRoot -ShimPath $controllerShim.Path
 Remove-Item Env:LOCALAI_P6B_TESTHARNESS_SWITCH -ErrorAction SilentlyContinue
 Assert-T36 (Test-Path -LiteralPath $script:BrokerHostPath -PathType Leaf) 'ProcessBrokerHost source exists'
 Assert-T36 (Test-Path -LiteralPath $script:FactoryPath -PathType Leaf) 'ProcessFactory source exists'
 Assert-T36 (Test-Path -LiteralPath $script:ShimSourcePath -PathType Leaf) 'native boundary shim source exists'
 . $script:FactoryPath
 $identity=Get-LocalAIProcessBrokerNativeIdentity
 Assert-T36 (-not [string]::IsNullOrWhiteSpace([string]$identity.OwnerSid) -and [int]$identity.SessionId -eq [int][Diagnostics.Process]::GetCurrentProcess().SessionId) 'controller OwnerSid/session derived from current process'
 Assert-T36 ([int]$identity.ProcessId -eq $PID) 'controller identity is exact orchestrator process'
 [IO.File]::WriteAllText($script:WorkerPath,$workerContent,(New-Object Text.UTF8Encoding($false)))
 Assert-T36 (Test-Path -LiteralPath $script:WorkerPath -PathType Leaf) 'literal HGC worker materialized under RUNNER_TEMP'
 $workerTokens=$null;$workerParseErrors=$null
 [void][System.Management.Automation.Language.Parser]::ParseFile($script:WorkerPath,[ref]$workerTokens,[ref]$workerParseErrors)
 Assert-T36 ($workerParseErrors.Count -eq 0) 'T36 generated HGC worker parses independently under Windows PowerShell 5.1'
 $pinned=@(
  @('LocalAI/Launcher/Engine/Coordination/ProcessBrokerClient.ps1','82ce18c4d30d1eb8cac8f5442efaeec78b62610f'),
  @('LocalAI/Launcher/Engine/Coordination/ProcessBrokerProtocol.ps1','948bc863eccca988c1ad17a47ee0d85348e5b4ae'),
  @('LocalAI/Launcher/Engine/Coordination/HostGenerationCoordinator.ps1','b51c2d41e1f39246e45fa6e210ba556e18d27d5c'),
  @('Tests/FirstRC/Test-ProcessBroker.ps1','8ede28dac4c88aa7a7fd13c1be34c1293f59fe9f'),
  @('Tests/FirstRC/Test-PipelineIntegrationContract.ps1','eec4158252b1379e45141bde6206b2444d5030e2')
 )
 foreach($pair in $pinned){
  $actual=(& git -C $script:RepoRoot hash-object -- ([string]$pair[0])).Trim()
  if($LASTEXITCODE -ne 0){throw('git hash-object failed: '+[string]$pair[0])}
  Assert-T36 ($actual -eq [string]$pair[1]) ('unchanged dependency pin matches: '+[string]$pair[0])
 }
 for($point=1;$point -le 9;$point++){
  Invoke-T36PointGuard -Point $point -Phase 'Broker-loss' -Action { Invoke-T36BrokerCrashPoint -Point $point }
  if($script:Point1CheckpointOnly){break}
 }
 if($script:Point1CheckpointOnly){
  $outcome='POINT1_CHECKPOINT_AWAITING_PM_REVIEW'
  $failure='P6B_T36_PM_REVIEW_HOLD: point 1 diagnostic only; points 2-16 deliberately not executed pending PM review.'
 }else{
  Invoke-T36PointGuard -Point 10 -Phase 'HGC-loss-restart' -Action { Invoke-T36HgcLossPoint -Point 10 }
 Invoke-T36PointGuard -Point 11 -Phase 'HGC-loss-restart' -Action { Invoke-T36HgcLossPoint -Point 11 }
 Invoke-T36PointGuard -Point 12 -Phase 'HGC-loss-restart' -Action { Invoke-T36HgcLossPoint -Point 12 }
 Invoke-T36PointGuard -Point 13 -Phase 'HGC-loss-restart' -Action { Invoke-T36HgcLossPoint -Point 13 }
 Invoke-T36PointGuard -Point 14 -Phase 'HGC-loss-restart' -Action { Invoke-T36HgcLossPoint -Point 14 }
 Invoke-T36PointGuard -Point 15 -Phase 'HGC-loss-restart' -Action { Invoke-T36HgcLossPoint -Point 15 }
 Invoke-T36PointGuard -Point 16 -Phase 'HGC-loss-restart' -Action { Invoke-T36HgcLossPoint -Point 16 -SecondRestart }
  $outcome='PASS'
 }
}
catch{
 $failure=[string]$_.Exception.Message
 Write-Error ('P6B_T36_MATRIX_STOP: '+$failure)
}
finally{
 for($point=1;$point -le 16;$point++){
  if(@($script:PointResults|Where-Object{[int]$_.Point -eq $point}).Count -eq 0){
   $phase=if($point -le 9){'Broker-loss'}else{'HGC-loss-restart'}
   $detail=if($script:Point1CheckpointOnly -and $failure -like 'P6B_T36_PM_REVIEW_HOLD:*'){'Intentionally held after point-1 diagnostic checkpoint; pending PM review.'}elseif([string]::IsNullOrWhiteSpace($failure)){'No result emitted before runner stopped'}else{'Stopped after earlier failure: '+$failure}
   Add-T36PointResult -Point $point -Phase $phase -Status 'NOT RUN' -Details $detail -AssertionStart $script:AssertionCount
  }
 }
 try{Write-T36Summary -Outcome $outcome -Failure $failure}catch{Write-Error ('P6B_T36_SUMMARY_FAILED: '+$_.Exception.Message)}
}
if(-not [string]::IsNullOrWhiteSpace($failure)){throw $failure}
Write-Host ('P6B_T36_MATRIX_RESULT: PASS; points=16; assertions='+$script:AssertionCount)
) ($Label+': HGC active record SHA-256 verified')
 Assert-T36 ((Get-FileSha256 $eventsPath) -match '^[0-9a-f]{64}
function Assert-T36NoRetry {
 param([string]$CaseRoot,[string]$Label,$Active)
 $events=Get-T36HgcEvents $CaseRoot
 $intent=@($events|Where-Object{[string]$_.EventType -eq 'ProcessLaunchIntentCommitted'})
 Assert-T36 ($intent.Count -eq 1) ($Label+': exactly one durable ProcessLaunchIntentCommitted event')
 Assert-T36 ([string]$Active.ProcessExecutionId -match '^[0-9a-f]{32}$') ($Label+': original ProcessExecutionId is canonical')
 Assert-T36 ([string]$Active.ProcessPrepareMessageId -match '^[0-9a-f]{32}$') ($Label+': original PrepareMessageId is canonical')
 $auth=@($events|Where-Object{[string]$_.EventType -eq 'ResumeAuthorizationCommitted'})
 Assert-T36 ($auth.Count -le 1) ($Label+': no duplicate authorization/DispatchId')
 if($auth.Count -eq 1){Assert-T36 ([string]$auth[0].DispatchId -eq [string]$Active.ProcessDispatchId) ($Label+': original one-use DispatchId persists')}
 Assert-T36 ([int](Get-T36Property $Active 'ResumeAuthorizationCommitCount' 0) -in @(0,1)) ($Label+': authorization count remains zero or one')
}
# T36_RUNNER_IMPLEMENTATION

$workerContent = @'
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0
$configPath = $env:LOCALAI_P6B_WORKER_CONFIG_PATH
if ([string]::IsNullOrWhiteSpace($configPath) -or -not (Test-Path -LiteralPath $configPath -PathType Leaf)) { throw 'T36 worker configuration is missing.' }
$config = Get-Content -LiteralPath $configPath -Raw -Encoding UTF8 | ConvertFrom-Json
$script:T36CaseRoot = [IO.Path]::GetFullPath([string]$config.CaseRoot)
$workspaceRoot = [IO.Path]::GetFullPath([string]$config.WorkspaceRoot)
$hgcPath = Join-Path $env:GITHUB_WORKSPACE 'LocalAI\Launcher\Engine\Coordination\HostGenerationCoordinator.ps1'
if (-not (Test-Path -LiteralPath $hgcPath -PathType Leaf)) { throw 'Pinned HGC source is missing.' }
New-Item -ItemType Directory -Path $workspaceRoot -Force | Out-Null
. $hgcPath
# Retain the original HGC event writer before installing the instrumented wrapper.
$script:T36HgcOriginalJournalWriterCapturedBeforeWrapper=$false
$originalJournalEventCommand=Get-Command -Name Add-LocalAIHgcJournalEvent -CommandType Function -ErrorAction Stop
if($null -eq $originalJournalEventCommand -or $null -eq $originalJournalEventCommand.ScriptBlock){throw 'T36 original HGC journal event writer is missing or has no ScriptBlock after dot-sourcing.'}
$script:T36RealAddJournalEvent=$originalJournalEventCommand.ScriptBlock
if($null -eq $script:T36RealAddJournalEvent){throw 'T36 failed to retain the original HGC journal event writer ScriptBlock.'}
$script:T36HgcOriginalJournalWriterCapturedBeforeWrapper=$true
# Use a case-only provisioning SID distinct from the HGC's fixed SYSTEM ACL principal.
$script:T36ProvisioningSid = 'S-1-5-32-544'
$script:LocalAIHgcMutexName = 'Local\LocalAI.P6B.T36.' + [string]$config.CaseId
$script:T36AtomicWriteCount = 0
$script:T36EventWriteCount = 0
$script:T36JournalTracePath = Join-Path $script:T36CaseRoot 'hgc-journal-trace.jsonl'
function Write-T36JournalTrace {
 param([string]$Kind,[string]$Path)
 $record=[ordered]@{Kind=$Kind;Path=[IO.Path]::GetFullPath($Path);Sha256=(Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant();OccurredAt=(Get-Date).ToUniversalTime().ToString('o')}
 $json=ConvertTo-Json -InputObject $record -Compress
 $bytes=(New-Object Text.UTF8Encoding($false)).GetBytes($json+[Environment]::NewLine)
 $stream=New-Object IO.FileStream($script:T36JournalTracePath,[IO.FileMode]::Append,[IO.FileAccess]::Write,[IO.FileShare]::Read)
 try{$stream.Write($bytes,0,$bytes.Length);$stream.Flush($true)}finally{$stream.Dispose()}
}
function Get-LocalAIHgcEnrollmentTrust {
 param([Parameter(Mandatory=$true)][string]$WorkspaceRoot)
 $identity=Get-LocalAIHgcCurrentIdentity;$provisioningSid=$script:T36ProvisioningSid
 if([string]$identity.OwnerSid -eq $provisioningSid){$provisioningSid='S-1-5-32-544'}
 $script:T36ProvisioningSid=$provisioningSid
 $script:LocalAIHgcCurrentHostId=[string]$identity.HostId
 $script:LocalAIHgcCurrentOwnerSid=[string]$identity.OwnerSid
 $script:LocalAIHgcProvisioningPrincipalSid=$provisioningSid
 return [pscustomobject]@{Trust=[pscustomobject]@{SchemaVersion=1;TrustId='LOCALAI_COORDINATION_RELEASE_TRUST_CI'};Enrollment=[pscustomobject]@{SchemaVersion=1;CoordinatorName='LocalAI.HostGenerationCoordinator.v1'};EnrollmentPath='';OwnerSid=[string]$identity.OwnerSid;ProvisioningPrincipalSid=$provisioningSid;Identity=$identity}
}
function Get-LocalAIHgcJournalRoot {
 param([Parameter(Mandatory=$true)][string]$ProvisioningPrincipalSid)
 $base=Join-Path $script:T36CaseRoot 'hgc';$journalRoot=Join-Path $base 'Journal'
 New-Item -ItemType Directory -Path $journalRoot -Force|Out-Null
 $rootManifestPath=Join-Path $base 'coordinator-root.json';$activePath=Join-Path $journalRoot 'active.json'
 if(-not(Test-Path -LiteralPath $rootManifestPath -PathType Leaf)){
  $rootManifest=[pscustomobject]@{SchemaVersion=1;CoordinatorName='LocalAI.HostGenerationCoordinator.v1';HostId=[string]$script:LocalAIHgcCurrentHostId;OwnerSid=[string]$script:LocalAIHgcCurrentOwnerSid;ProvisioningPrincipalSid=[string]$ProvisioningPrincipalSid}
  [IO.File]::WriteAllText($rootManifestPath,(ConvertTo-Json -InputObject $rootManifest -Depth 8),(New-Object Text.UTF8Encoding($false)))
 }
 if(-not(Test-Path -LiteralPath $activePath -PathType Leaf)){
  $active=[pscustomobject]@{SchemaVersion=1;State='Free';HostId=[string]$script:LocalAIHgcCurrentHostId;OwnerSid=[string]$script:LocalAIHgcCurrentOwnerSid}
  [IO.File]::WriteAllText($activePath,(ConvertTo-Json -InputObject $active -Depth 16),(New-Object Text.UTF8Encoding($false)))
 }
 return $journalRoot
}
function Open-LocalAIHgcVerifiedMutex {
 param([Parameter(Mandatory=$true)]$EnrollmentContext)
 return [System.Threading.Mutex]::new($false,$script:LocalAIHgcMutexName)
}
function Test-LocalAIHgcExplicitAcl {
 param([string]$Path,[string]$ExpectedOwnerSid,[hashtable]$ExpectedRights)
 return $true
}
function Test-LocalAIHgcJournalFileAcl {
 param([string]$Path,[string]$OwnerSid,[string]$ProvisioningPrincipalSid)
 # Match the production verifier's output contract: validation stub emits no pipeline object.
}
function Get-T36Property {
 param($Object,[string]$Name,$Default=$null)
 if($null -eq $Object){return $Default}
 $property=$Object.PSObject.Properties[$Name]
 if($null -eq $property){return $Default}
 return $property.Value
}
$script:T36AtomicWriteFailure=$null
$script:T36AtomicReplaceCalls=New-Object System.Collections.ArrayList
$script:T36HgcSourcePath=[IO.Path]::GetFullPath($hgcPath)
$script:T36HgcSourceSha256=(Get-FileHash -LiteralPath $script:T36HgcSourcePath -Algorithm SHA256).Hash.ToLowerInvariant()
$script:T36HgcSourceRelativePath='LocalAI/Launcher/Engine/Coordination/HostGenerationCoordinator.ps1'
$hgcGitBlobShaOutput=& git -C $env:GITHUB_WORKSPACE hash-object -- $script:T36HgcSourceRelativePath
$hgcGitBlobShaExitCode=[int]$LASTEXITCODE
$script:T36HgcSourceGitBlobSha1=([string]$hgcGitBlobShaOutput).Trim().ToLowerInvariant()
if($hgcGitBlobShaExitCode -ne 0){throw('T36 git hash-object failed for pinned HGC source; exit='+$hgcGitBlobShaExitCode)}
if($script:T36HgcSourceGitBlobSha1 -notmatch '^[0-9a-f]{40}$'){throw('T36 git hash-object returned malformed HGC blob SHA-1: '+$script:T36HgcSourceGitBlobSha1)}
if($script:T36HgcSourceGitBlobSha1 -ne 'b51c2d41e1f39246e45fa6e210ba556e18d27d5c'){throw('T36 HGC Git blob SHA-1 differs from the pinned dependency: '+$script:T36HgcSourceGitBlobSha1)}
Write-Host ('T36_HGC_SOURCE_IDENTITY: gitBlobSha1='+$script:T36HgcSourceGitBlobSha1+'; sourceSha256='+$script:T36HgcSourceSha256)
$script:T36HgcReplaceLine=494
$script:T36HgcReplaceLineText=[IO.File]::ReadAllLines($script:T36HgcSourcePath)[$script:T36HgcReplaceLine-1]
if($script:T36HgcReplaceLineText -notmatch '^\s*\[System\.IO\.File\]::Replace\(\$temporaryPath,\$Path,\[System\.Management\.Automation\.Language\.NullString\]::Value\)\s*$'){throw 'T36 HGC File.Replace call-site does not match the pinned NullString.Value three-argument expression.'}
function Get-T36ReplacePathFacts {
 param([Parameter(Mandatory=$true)][string]$Value)
 $full=[System.IO.Path]::GetFullPath($Value)
 $root=[System.IO.Path]::GetPathRoot($full)
 $parent=[System.IO.Path]::GetDirectoryName($full)
 if([string]::IsNullOrWhiteSpace($parent)){throw('T36 could not resolve the parent directory for HGC File.Replace path: '+$full)}
 $exists=[bool][System.IO.File]::Exists($full)
 $parentExists=[bool][System.IO.Directory]::Exists($parent)
 if(-not $parentExists){throw('T36 HGC File.Replace parent directory does not exist: '+$parent)}
 return [pscustomobject]@{Value=[string]$Value;Length=[int]$Value.Length;RuntimeType=[string]$Value.GetType().FullName;FullPath=$full;PathRoot=$root;ParentPath=$parent;LeafExists=$exists;ParentDirectoryExists=$parentExists}
}
$captureAction={
 try{
  $frames=@(Get-PSCallStack)
  $functionFrameFound=[bool](@($frames|Where-Object{[string]$_.FunctionName -eq 'Write-LocalAIHgcAtomicJson'}).Count -gt 0)
  if(-not $functionFrameFound){throw 'Breakpoint call stack did not identify the live HGC writer function frame.'}
  $sourceValue=Get-Variable -Name 'temporaryPath' -ValueOnly -ErrorAction Stop
  $destinationValue=Get-Variable -Name 'Path' -ValueOnly -ErrorAction Stop
  if($null -eq $sourceValue -or $null -eq $destinationValue){throw 'HGC call-site local argument resolved to null.'}
  $source=Get-T36ReplacePathFacts -Value ([string]$sourceValue)
  $destination=Get-T36ReplacePathFacts -Value ([string]$destinationValue)
  $callStack=@($frames|ForEach-Object{[string]$_.FunctionName+'|'+[string]$_.ScriptName+'|'+[string]$_.ScriptLineNumber})
  $call=[pscustomobject]@{
   CaptureStatus='Captured';CaptureMechanism='WindowsPowerShell5.1 Set-PSBreakpoint line Action';LocalArgumentAccessConfirmed=$true
   FunctionName='Write-LocalAIHgcAtomicJson';FunctionFrameFound=$functionFrameFound
   CallSequence=[int]($script:T36AtomicReplaceCalls.Count+1);CapturedAtUtc=(Get-Date).ToUniversalTime().ToString('o');CallStack=$callStack
   HgcSourcePath=$script:T36HgcSourcePath;HgcSourceRelativePath=$script:T36HgcSourceRelativePath;HgcSourceGitBlobSha1=$script:T36HgcSourceGitBlobSha1;HgcSourceSha256=$script:T36HgcSourceSha256;HgcCallSiteLine=494;HgcCallSiteText=$script:T36HgcReplaceLineText
   TemporarySourcePath=$source.Value;TemporarySourcePathLength=$source.Length;TemporarySourcePathType=$source.RuntimeType
   TemporarySourceFullPath=$source.FullPath;TemporarySourcePathRoot=$source.PathRoot;TemporarySourceParentPath=$source.ParentPath
   TemporarySourceExists=$source.LeafExists;TemporarySourceParentExists=$source.ParentDirectoryExists
   DestinationPath=$destination.Value;DestinationPathLength=$destination.Length;DestinationPathType=$destination.RuntimeType
   DestinationFullPath=$destination.FullPath;DestinationPathRoot=$destination.PathRoot;DestinationParentPath=$destination.ParentPath
   DestinationFileExists=$destination.LeafExists;DestinationParentExists=$destination.ParentDirectoryExists
   BackupPathArgumentIndex=2;BackupPathExpression='[System.Management.Automation.Language.NullString]::Value';BackupPathExpressionRuntimeType='System.Management.Automation.Language.NullString';BackupPathBindingEvidence='Disposable Windows PowerShell 5.1 File.Replace control; pre-call breakpoint does not observe the evaluated argument'
  }
  $script:T36AtomicWriteCount++
 }catch{
  $call=[pscustomobject]@{
   CaptureStatus='LocalArgumentCaptureFailed';CaptureMechanism='WindowsPowerShell5.1 Set-PSBreakpoint line Action'
   LocalArgumentAccessConfirmed=$false;FunctionName='Write-LocalAIHgcAtomicJson'
   CallSequence=[int]($script:T36AtomicReplaceCalls.Count+1);CapturedAtUtc=(Get-Date).ToUniversalTime().ToString('o')
   HgcSourcePath=$script:T36HgcSourcePath;HgcSourceRelativePath=$script:T36HgcSourceRelativePath;HgcSourceGitBlobSha1=$script:T36HgcSourceGitBlobSha1;HgcSourceSha256=$script:T36HgcSourceSha256;HgcCallSiteLine=494;HgcCallSiteText=$script:T36HgcReplaceLineText
   CaptureErrorType=[string]$_.Exception.GetType().FullName;CaptureError=[string]$_.Exception.ToString()
  }
 }
 [void]$script:T36AtomicReplaceCalls.Add($call)
 $script:T36AtomicWriteFailure=$call
}
$script:T36AtomicReplaceBreakpoint=Set-PSBreakpoint -Script $script:T36HgcSourcePath -Line $script:T36HgcReplaceLine -Action $captureAction -ErrorAction Stop
if($null -eq $script:T36AtomicReplaceBreakpoint){throw 'T36 could not install the HGC File.Replace line breakpoint.'}
function Add-LocalAIHgcJournalEvent {
 param([Parameter(Mandatory=$true)][string]$JournalRoot,[Parameter(Mandatory=$true)]$Event)
 if(-not [bool]$script:T36HgcOriginalJournalWriterCapturedBeforeWrapper -or $null -eq $script:T36RealAddJournalEvent){throw 'T36 original HGC journal event writer was not captured before instrumented replacement.'}
 & $script:T36RealAddJournalEvent -JournalRoot $JournalRoot -Event $Event
 $script:T36EventWriteCount++
 Write-T36JournalTrace -Kind 'HgcEventAppendFlushed' -Path (Join-Path $JournalRoot 'events.jsonl')
}
function Get-T36ActiveJournal {$path=Join-Path (Join-Path $script:T36CaseRoot 'hgc') 'Journal\active.json';if(-not(Test-Path -LiteralPath $path -PathType Leaf)){return $null};return(Get-Content -LiteralPath $path -Raw -Encoding UTF8|ConvertFrom-Json)}

function Get-T36ProcessBrokerSchemaDefaults {
 return [ordered]@{
  ProcessLaunchIntentState='NotStarted';ProcessExecutionId='';WorkloadId='';ProcessAttemptId=''
  ProcessPrepareMessageId='';ProcessLaunchIntent=$null;ProcessLaunchIntentSha256='';ProcessLaunchIntentEventId=''
  ProcessStartCount=0;ProcessCreatedCount=0;ProcessStartedInJob=$null;ProcessRecordSha256=''
  BrokerGlobalProcessStartCount=0;BrokerGlobalProcessCreatedCount=0;ObserverTransferred=$false
  ObserverAccessMask=0;ProcessStartedInJobEventId=''
  ResumeAuthorizationCommitCount=0;PreviousSuspendCount=0;BrokerResumeThreadApiEntryCount=0
  BrokerResumeThreadApiReturnCount=0;ProcessResumedCount=0;ProcessDispatchId='';BrokerInstanceId=''
  BrokerPid=0;BrokerCreationFileTimeUtc=0;ResumeAuthorizationCommitted=$false;ResumeAuthorizationEventId=''
  ResumeBoundaryRecorded=$false;ResumeBoundaryRecordedEventId='';ResumeBoundaryRecordedSha256='';BrokerResumeResultSha256=''
  GenerationPermitted=$false;GenerationPermitIssued=$false;P6BRequired=$true
  ProcessTerminalEvidence=$null;ProcessTerminalEvidenceSha256='';ProcessTerminalEvidenceEventId=''
  ProcessChildExited=$false;ProcessExitCode=$null;ProcessSpoolEvidence=$null;ProcessLaunchNotAcceptedEventId=''
  BrokerNotAcceptedProofSha256='';LastHgcRecoveryEventId='';ProcessFixtureCompletionEventId=''
  LastProcessBrokerFailureEventId=''
 }
}
function Assert-T36InitialProcessBrokerSchema {
 param([Parameter(Mandatory=$true)]$Active)
 if($null -eq $Active){throw 'T36 initial active journal is missing immediately after lease admission.'}
 if([int]$Active.SchemaVersion -ne 1){throw ('T36 initial active SchemaVersion must remain 1; actual='+[string]$Active.SchemaVersion)}
 $defaults=Get-T36ProcessBrokerSchemaDefaults
 if($defaults.Count -ne 46){throw ('T36 harness schema inventory must contain exactly 46 fields; actual='+$defaults.Count)}
 foreach($name in @($defaults.Keys)){
  $property=$Active.PSObject.Properties[[string]$name]
  if($null -eq $property){throw ('T36 initial active journal is missing ProcessBroker schema property: '+[string]$name)}
  $expected=$defaults[$name];$actual=$property.Value
  if($null -eq $expected){
   if($null -ne $actual){throw ('T36 initial active property must be null: '+[string]$name)}
  }elseif($expected -is [string]){
   if($actual -isnot [string] -or [string]$actual -cne [string]$expected){throw ('T36 initial active string default mismatch: '+[string]$name)}
  }elseif($expected -is [bool]){
   if($actual -isnot [bool] -or [bool]$actual -ne [bool]$expected){throw ('T36 initial active Boolean default mismatch: '+[string]$name)}
  }else{
   if($null -eq $actual -or $actual -is [bool]){throw ('T36 initial active numeric default has the wrong type: '+[string]$name)}
   try{$actualNumber=[Int64]$actual}catch{throw ('T36 initial active numeric default is not numeric: '+[string]$name)}
   if($actualNumber -ne [Int64]$expected){throw ('T36 initial active numeric default mismatch: '+[string]$name)}
  }
 }
 $sourceText=Get-Content -LiteralPath $hgcPath -Raw -Encoding UTF8
 $constructorMatch=[regex]::Match($sourceText,'(?s)\$newState\s*=\s*\[pscustomobject\]@\{(.*?)\r?\n\s{8}\}')
 if(-not $constructorMatch.Success){throw 'T36 could not locate the initial HGC $newState constructor for source-level schema verification.'}
 $constructorNames=@([regex]::Matches($constructorMatch.Groups[1].Value,'(?:^|[;\r\n])\s*([A-Za-z_]\w*)\s*=')|ForEach-Object{$_.Groups[1].Value})
 foreach($name in @($defaults.Keys)){
  $declared=@($constructorNames|Where-Object{$_ -ceq [string]$name}).Count
  if($declared -ne 1){throw ('T36 HGC initial constructor must declare '+[string]$name+' exactly once; actual='+$declared)}
 }
 $assignmentMatches=[regex]::Matches($sourceText,'(?im)\$(?:active|unresolved)\.([A-Za-z_]\w*)\s*=')
 $lifecycleNames=@($assignmentMatches|ForEach-Object{$_.Groups[1].Value}|Where-Object{
  $_ -match '^(Process|Workload|Broker|Observer|Resume|Previous|LastProcess)' -or
  $_ -in @('GenerationPermitted','GenerationPermitIssued','P6BRequired','LastHgcRecoveryEventId')
 }|Where-Object{$_ -ne 'ProcessCreationFileTimeUtc'}|Sort-Object -Unique)
 $unexpected=@($lifecycleNames|Where-Object{$defaults.Keys -notcontains $_})
 $missing=@($defaults.Keys|Where-Object{$lifecycleNames -notcontains $_})
 if($unexpected.Count -gt 0){throw ('T36 HGC lifecycle writes fields outside the approved ProcessBroker schema: '+($unexpected -join ','))}
 if($missing.Count -gt 0){throw ('T36 HGC lifecycle writes are not fully represented in initial constructor: '+($missing -join ','))}
 return [pscustomobject]@{Verified=$true;Count=[int]$defaults.Count;Names=@($defaults.Keys)}
}
$script:T36InitialProcessBrokerSchemaEvidence=$null
function Write-T36WorkerResult {
 param([Parameter(Mandatory=$true)]$Value)
 $path=[IO.Path]::GetFullPath([string]$config.ResultPath);$json=ConvertTo-Json -InputObject $Value -Depth 40
 $bytes=(New-Object Text.UTF8Encoding($false)).GetBytes($json)
 $stream=New-Object IO.FileStream($path,[IO.FileMode]::Create,[IO.FileAccess]::Write,[IO.FileShare]::Read)
 try{$stream.Write($bytes,0,$bytes.Length);$stream.Flush($true)}finally{$stream.Dispose()}
}
try {
 $action=[string]$config.Action
 if($action -eq 'Fixture'){
  $origin=[pscustomobject]@{OriginKind='InteractiveRequest';RequestId=[Guid]::NewGuid().ToString('N');WorkspaceId=[string]$config.CaseId;ConversationId=[string]$config.CaseId;TurnId=[string]$config.CaseId}
  $admission=Acquire-LocalAIInteractiveGenerationLease -WorkspaceRoot $workspaceRoot -Origin $origin -PayloadSha256 ('0'*64)
  if([string]$admission.Status -ne 'Admitted'){throw('HGC fixture lease admission failed: '+[string]$admission.Reason)}
  $script:T36InitialProcessBrokerSchemaEvidence=Assert-T36InitialProcessBrokerSchema -Active (Get-T36ActiveJournal)
  $fixture=Invoke-LocalAIHgcNoInferenceBrokerFixtureInternal -Lease $admission.Lease -FixtureId ([string]$config.FixtureId) -ExpectedBrokerInstanceId ([string]$config.BrokerInstanceId)
  $active=Get-T36ActiveJournal
  Write-T36WorkerResult ([pscustomobject]@{
   Status='FixtureReturned';FixtureStatus=[string]$fixture.Status
   ProcessExecutionId=[string]$fixture.ProcessExecutionId;PrepareMessageId=[string]$fixture.PrepareMessageId
   DispatchId=[string]$fixture.DispatchId;BrokerInstanceId=[string]$fixture.BrokerInstanceId
   ResumePreviousSuspendCount=[int]$fixture.ResumeResult.PreviousSuspendCount
   ActiveState=[string]$active.State;ProcessLaunchIntentState=[string]$active.ProcessLaunchIntentState
   HgcAtomicWriteCount=[int]$script:T36AtomicWriteCount;HgcJournalEventWriteCount=[int]$script:T36EventWriteCount
   AtomicWriteFailure=$script:T36AtomicWriteFailure;AtomicReplaceCallCount=[int]$script:T36AtomicReplaceCalls.Count
   AtomicReplaceCalls=@($script:T36AtomicReplaceCalls.ToArray())
   GenerationPermitted=[bool]$active.GenerationPermitted;GenerationPermitIssued=[bool]$active.GenerationPermitIssued;P6BRequired=[bool]$active.P6BRequired
  })
  exit 0
 }
 elseif($action -eq 'Recovery'){
  $recovery=Connect-LocalAIHgcProcessBrokerRecoveryInternal -WorkspaceRoot $workspaceRoot -ExpectedBrokerInstanceId ([string]$config.BrokerInstanceId) -ProcessExecutionId ([string]$config.ProcessExecutionId) -PrepareMessageId ([string]$config.PrepareMessageId) -ProcessRecordSha256 ([string]$config.ProcessRecordSha256)
  $active=Get-T36ActiveJournal
  if([string]$recovery.Status -eq 'PrepareNotAcceptedReconciled'){
   Write-T36WorkerResult ([pscustomobject]@{
    Status=[string]$recovery.Status;ProcessExecutionId=[string]$recovery.ProcessExecutionId;LeaseReleased=[bool]$recovery.LeaseReleased
    ProcessStartCount=[int]$recovery.ProcessStartCount;ProcessCreatedCount=[int]$recovery.ProcessCreatedCount
    ActiveState=[string]$active.State;ProcessLaunchIntentState=[string]$active.ProcessLaunchIntentState
    GenerationPermitted=[bool]$active.GenerationPermitted;GenerationPermitIssued=[bool]$active.GenerationPermitIssued;P6BRequired=[bool]$active.P6BRequired
    HgcAtomicWriteCount=[int]$script:T36AtomicWriteCount;HgcJournalEventWriteCount=[int]$script:T36EventWriteCount
   AtomicWriteFailure=$script:T36AtomicWriteFailure;AtomicReplaceCallCount=[int]$script:T36AtomicReplaceCalls.Count
   AtomicReplaceCalls=@($script:T36AtomicReplaceCalls.ToArray())
   })
   exit 0
  }
  if([string]$recovery.Status -ne 'ReattachedToSameLiveBroker'){throw('Unexpected HGC recovery status: '+[string]$recovery.Status)}
  $evidence=$recovery.WorkloadEvidence
  $observerIdentity=Get-LocalAIProcessBrokerObserverIdentity -ObserverHandle $recovery.Fixture.ObserverHandle
  $snapshot=[pscustomobject]@{
   Status='ReattachedToSameLiveBroker'
   BrokerInstanceId=[string]$recovery.Fixture.BrokerInstanceId
   ProcessExecutionId=[string]$recovery.Fixture.ProcessExecutionId;PrepareMessageId=[string]$recovery.Fixture.PrepareMessageId
   DispatchId=[string]$recovery.Fixture.DispatchId;ProcessRecordSha256=[string]$recovery.Fixture.ProcessRecordSha256
   ObserverProcessId=[int]$observerIdentity.ProcessId;ObserverCreationFileTimeUtc=[Int64]$observerIdentity.ProcessCreationFileTimeUtc
   RecordProcessId=[int]$recovery.Fixture.ProcessRecord.ProcessId;RecordCreationFileTimeUtc=[Int64]$recovery.Fixture.ProcessRecord.ProcessCreationFileTimeUtc
   NoPidReopen=[bool]$recovery.NoPidReopen;NoProcessScan=[bool]$recovery.NoProcessScan
   ResumeAuthorizationValidated=[bool]$evidence.ResumeAuthorizationValidated;ResumeCalled=[bool]$evidence.ResumeCalled
   ResumeThreadApiEntryCount=[int]$evidence.ResumeThreadApiEntryCount;ResumeThreadApiReturnCount=[int]$evidence.ResumeThreadApiReturnCount
   PreviousSuspendCount=[int]$evidence.PreviousSuspendCount;ProcessResumedCount=[int]$evidence.ProcessResumedCount
   TerminalDurable=[bool]$evidence.TerminalDurable;ActiveState=[string]$active.State
   ProcessLaunchIntentState=[string]$active.ProcessLaunchIntentState;ResumeAuthorizationCommitCount=[int]$active.ResumeAuthorizationCommitCount
   ActiveDispatchId=[string]$active.ProcessDispatchId;GenerationPermitted=[bool]$active.GenerationPermitted
   GenerationPermitIssued=[bool]$active.GenerationPermitIssued;P6BRequired=[bool]$active.P6BRequired
   HgcAtomicWriteCount=[int]$script:T36AtomicWriteCount;HgcJournalEventWriteCount=[int]$script:T36EventWriteCount
   AtomicWriteFailure=$script:T36AtomicWriteFailure;AtomicReplaceCallCount=[int]$script:T36AtomicReplaceCalls.Count
   AtomicReplaceCalls=@($script:T36AtomicReplaceCalls.ToArray())
  }
  if([bool]$config.CompleteAfterRecovery){
   $terminal=$null
   for($attempt=0;$attempt -lt 32;$attempt++){
    $candidate=Get-LocalAIHgcNoInferenceBrokerFixtureEvidenceInternal -Lease $recovery.Lease -Fixture $recovery.Fixture
    if([string]$candidate.Status -eq 'TerminalEvidenceReconciled'){$terminal=$candidate;break}
    if([string]$candidate.Status -ne 'BlockedUnresolved' -or [bool]$candidate.TerminalDurable){throw('Terminal evidence returned a non-retriable state: '+[string]$candidate.Status)}
    Start-Sleep -Milliseconds 300
   }
   if($null -eq $terminal){throw 'Broker did not produce durable terminal/descendant/output evidence within the bounded observation window.'}
   $completed=Complete-LocalAIHgcNoInferenceBrokerFixtureLeaseInternal -Lease $recovery.Lease -Fixture $recovery.Fixture -TerminalEvidence $terminal
   $after=Get-T36ActiveJournal
   $snapshot|Add-Member -NotePropertyName CompletionStatus -NotePropertyValue ([string]$completed.Status)
   $snapshot|Add-Member -NotePropertyName LeaseReleased -NotePropertyValue ([bool]$completed.LeaseReleased)
   $snapshot|Add-Member -NotePropertyName ActiveStateAfterCompletion -NotePropertyValue ([string]$after.State)
   $snapshot|Add-Member -NotePropertyName TerminalExitCode -NotePropertyValue ([int]$terminal.ExitCode)
   $snapshot|Add-Member -NotePropertyName TerminalJobActiveProcessCount -NotePropertyValue ([int]$terminal.Terminal.JobActiveProcessCount)
   $snapshot|Add-Member -NotePropertyName TerminalStdoutSha256 -NotePropertyValue ([string]$terminal.Terminal.Stdout.Sha256)
   $snapshot|Add-Member -NotePropertyName TerminalStderrSha256 -NotePropertyValue ([string]$terminal.Terminal.Stderr.Sha256)
   $snapshot|Add-Member -NotePropertyName TerminalStdoutPath -NotePropertyValue ([string]$terminal.Terminal.Stdout.Path)
   $snapshot|Add-Member -NotePropertyName TerminalStderrPath -NotePropertyValue ([string]$terminal.Terminal.Stderr.Path)
  }
  Write-T36WorkerResult $snapshot
  exit 0
 }
 else {throw('Unknown T36 worker action: '+$action)}
}
catch {
 $active=Get-T36ActiveJournal;$status='WorkerFailed'
 if($null -ne $active -and [string]$active.State -eq 'BlockedUnresolved'){$status='BlockedUnresolved'}
 $record=[pscustomobject]@{
  Status=$status;Error=[string]$_.Exception.Message
  HgcOriginalJournalWriterCapturedBeforeWrapper=[bool]$script:T36HgcOriginalJournalWriterCapturedBeforeWrapper
  ErrorType=[string]$_.Exception.GetType().FullName
  ErrorStackTrace=[string]$_.ScriptStackTrace
  ErrorPosition=[string]$_.InvocationInfo.PositionMessage
  ErrorExceptionText=[string]$_.Exception.ToString()
  ErrorInnerException=[string](Get-T36Property -Object $_.Exception.InnerException -Name 'Message' -Default '')
  AtomicWriteFailure=$script:T36AtomicWriteFailure
  AtomicReplaceCallCount=[int]$script:T36AtomicReplaceCalls.Count
  AtomicReplaceCalls=@($script:T36AtomicReplaceCalls.ToArray())
  ActiveState=[string](Get-T36Property -Object $active -Name 'State' -Default '')
  ProcessLaunchIntentState=[string](Get-T36Property -Object $active -Name 'ProcessLaunchIntentState' -Default '')
  ProcessExecutionId=[string](Get-T36Property -Object $active -Name 'ProcessExecutionId' -Default '')
  PrepareMessageId=[string](Get-T36Property -Object $active -Name 'ProcessPrepareMessageId' -Default '')
  ProcessRecordSha256=[string](Get-T36Property -Object $active -Name 'ProcessRecordSha256' -Default '')
  LastProcessBrokerFailureEventId=[string](Get-T36Property -Object $active -Name 'LastProcessBrokerFailureEventId' -Default '')
  InitialProcessBrokerSchemaVerified=[bool]($null -ne $script:T36InitialProcessBrokerSchemaEvidence -and [bool]$script:T36InitialProcessBrokerSchemaEvidence.Verified)
  InitialProcessBrokerSchemaCount=[int](Get-T36Property -Object $script:T36InitialProcessBrokerSchemaEvidence -Name 'Count' -Default 0)
  InitialProcessBrokerSchemaNames=@(Get-T36Property -Object $script:T36InitialProcessBrokerSchemaEvidence -Name 'Names' -Default @())
  DispatchId=[string](Get-T36Property -Object $active -Name 'ProcessDispatchId' -Default '')
  ResumeAuthorizationCommitCount=[int](Get-T36Property -Object $active -Name 'ResumeAuthorizationCommitCount' -Default 0)
  GenerationPermitted=[bool](Get-T36Property -Object $active -Name 'GenerationPermitted' -Default $false)
  GenerationPermitIssued=[bool](Get-T36Property -Object $active -Name 'GenerationPermitIssued' -Default $false)
  P6BRequired=[bool](Get-T36Property -Object $active -Name 'P6BRequired' -Default $true)
  HgcAtomicWriteCount=[int]$script:T36AtomicWriteCount;HgcJournalEventWriteCount=[int]$script:T36EventWriteCount
 }
 Write-T36WorkerResult $record
 exit 0
}
'@
function Get-T36BrokerManagedBoundaries {param([string]$CaseRoot);return @((Get-T36NativeEvents $CaseRoot)|Where-Object{[string]$_.event -eq 'BrokerManagedBoundary'})}
function Get-T36BoundaryNames {param([string]$CaseRoot);return @((Get-T36BrokerManagedBoundaries $CaseRoot)|ForEach-Object{[string]$_.boundary})}
function Assert-T36BrokerFaultJournal {
 param([int]$Point,[string]$CaseRoot,$Active,$Broker)
 $types=@((Get-T36BrokerEvents $CaseRoot)|ForEach-Object{[string]$_.EventType})
 $native=Get-T36NativeEvents $CaseRoot
 $create=@($native|Where-Object{[string]$_.event -eq 'CreateProcessWNativeResultCaptured'})
 $resume=@($native|Where-Object{[string]$_.event -eq 'ResumeThreadShimNativeResultCaptured'})
 $createEntry=@($native|Where-Object{[string]$_.event -eq 'CreateProcessWShimEntered'})
 $resumeEntry=@($native|Where-Object{[string]$_.event -eq 'ResumeThreadShimEntered'})
 $boundaries=Get-T36BoundaryNames $CaseRoot
 Assert-T36 ($createEntry.Count -eq $(if($Point -eq 1){0}else{1})) ("Broker point "+$Point+": CreateProcessW shim entry count exact")
 Assert-T36 ($create.Count -eq $(if($Point -eq 1){0}else{1})) ("Broker point "+$Point+": native CreateProcessW result count exact")
 Assert-T36 ($resumeEntry.Count -eq $(if($Point -ge 7){1}else{0})) ("Broker point "+$Point+": ResumeThread shim entry count exact")
 Assert-T36 ($resume.Count -eq $(if($Point -ge 7){1}else{0})) ("Broker point "+$Point+": native ResumeThread result count exact")
 if($Point -ge 2){
  Assert-T36 ([int]$create[0].nativeSuccess -eq 1) ("Broker point "+$Point+": real CreateProcessW succeeded")
  Assert-T36 ([int]$create[0].processId -gt 0 -and [int]$create[0].threadId -gt 0 -and [Int64]$create[0].processCreationFileTimeUtc -gt 0) ("Broker point "+$Point+": exact native PID/TID/creation FILETIME captured")
  Assert-T36 ([Int64]$create[0].controllerObserverHandle -gt 0 -and [int]$create[0].controllerObserverDuplicateError -eq 0 -and [int]$create[0].identityEvidenceValid -eq 1) ("Broker point "+$Point+": exact restricted observer and identity evidence valid")
  Assert-T36 ($boundaries -contains 'CreateProcessWNativeResultCapturedAndReturnHeld') ("Broker point "+$Point+": native result held before ProcessFactory return")
 }
 if($Point -eq 1){Assert-T36 (-not ($types -contains 'ProcessCreateCallEntered')) 'Broker point 1: no CreateProcessW entry'}
 elseif($Point -eq 2){
  Assert-T36 ($types -contains 'ProcessCreateNativeResultHeldBeforeManagedReturn') 'Broker point 2: Broker recorded native result-held state'
  Assert-T36 (-not ($boundaries -contains 'CreateProcessWNativeResultReturnedToProcessFactoryBeforeVerification')) 'Broker point 2: result not returned to ProcessFactory'
  Assert-T36 (-not ($types -contains 'ProcessStartedInJobCommitted')) 'Broker point 2: ProcessStartedInJob not committed'
  Assert-T36 (-not (Test-Path -LiteralPath (Join-Path $Broker.Root ([string]$Active.ProcessExecutionId+'.process-started.json')) -PathType Leaf)) 'Broker point 2: ProcessStartedInJob file absent'
 }elseif($Point -eq 3){
  Assert-T36 ($boundaries -contains 'CreateProcessWNativeResultReturnedToProcessFactoryBeforeVerification') 'Broker point 3: native result returned to ProcessFactory'
  Assert-T36 ($types -contains 'ProcessCreateCallReturned') 'Broker point 3: Broker observed CreateProcessW return'
  Assert-T36 (-not ($types -contains 'ProcessStartedInJobCommitted')) 'Broker point 3: Job/record verification uncommitted'
 }elseif($Point -eq 4){
  Assert-T36 ($types -contains 'ProcessStartedInJobCommitted') 'Broker point 4: ProcessStartedInJob committed'
  Assert-T36 (-not [bool](Get-T36Property $Active 'ObserverTransferred' $false)) 'Broker point 4: observer handoff not accepted by HGC'
 }elseif($Point -eq 5){
  Assert-T36 ($types -contains 'ProcessStartedInJobCommitted') 'Broker point 5: ProcessStartedInJob committed'
  Assert-T36 ([bool]$Active.ObserverTransferred) 'Broker point 5: HGC durably accepted observer handoff'
  Assert-T36 ([int]$Active.ResumeAuthorizationCommitCount -eq 0) 'Broker point 5: no resume authorization'
 }elseif($Point -eq 6){
  Assert-T36 ([int]$Active.ResumeAuthorizationCommitCount -eq 1 -and [string]$Active.ProcessDispatchId -match '^[0-9a-f]{32}$') 'Broker point 6: exactly one durable HGC authorization/DispatchId'
  Assert-T36 (-not ($types -contains 'ResumeBoundaryRecordedValidated')) 'Broker point 6: Broker had not validated acknowledgement'
  Assert-T36 ($resume.Count -eq 0) 'Broker point 6: ResumeThread not called'
 }elseif($Point -eq 7){
  Assert-T36 ([int]$resume[0].nativeSuccess -eq 1 -and [UInt32]$resume[0].previousSuspendCount -eq 1) 'Broker point 7: real ResumeThread succeeded, previous suspend count one'
  Assert-T36 ([int]$resume[0].processId -gt 0 -and [int]$resume[0].threadId -gt 0 -and [int]$resume[0].identityEvidenceValid -eq 1) 'Broker point 7: exact PID/TID evidence valid'
  Assert-T36 ($boundaries -contains 'ResumeThreadNativeResultCapturedAndReturnHeld') 'Broker point 7: result held before ProcessFactory received it'
  Assert-T36 (-not ($boundaries -contains 'ResumeThreadNativeResultReturnedToProcessFactoryBeforeBrokerEvidence')) 'Broker point 7: result not yet returned to ProcessFactory'
  Assert-T36 (-not ($types -contains 'ResumeThreadApiReturned')) 'Broker point 7: durable Broker return evidence absent'
 }elseif($Point -eq 8){
  Assert-T36 ([int]$resume[0].nativeSuccess -eq 1 -and [UInt32]$resume[0].previousSuspendCount -eq 1) 'Broker point 8: real ResumeThread succeeded, previous suspend count one'
  Assert-T36 ($boundaries -contains 'ResumeThreadNativeResultReturnedToProcessFactoryBeforeBrokerEvidence') 'Broker point 8: result returned to ProcessFactory'
  Assert-T36 (-not ($types -contains 'ResumeThreadApiReturned')) 'Broker point 8: durable Broker return evidence absent'
 }elseif($Point -eq 9){
  Assert-T36 ([int]$resume[0].nativeSuccess -eq 1 -and [UInt32]$resume[0].previousSuspendCount -eq 1) 'Broker point 9: real ResumeThread succeeded, previous suspend count one'
  Assert-T36 ($types -contains 'ResumeThreadApiReturned') 'Broker point 9: Broker return evidence committed'
  Assert-T36 (-not ($types -contains 'ProcessTerminalEvidenceCommitted')) 'Broker point 9: terminal commit absent'
  Assert-T36 (-not (Test-Path -LiteralPath (Join-Path $Broker.Root ([string]$Active.ProcessExecutionId+'.terminal.json')) -PathType Leaf)) 'Broker point 9: terminal record absent'
 }
 if($Point -ge 7){
  Assert-T36 ([int]$Active.ResumeAuthorizationCommitCount -eq 1) ("Broker point "+$Point+": exactly one authorization durable")
  Assert-T36 ([string]$Active.ProcessDispatchId -match '^[0-9a-f]{32}$') ("Broker point "+$Point+": original DispatchId canonical")
 }
}
function Get-T36EvidenceHashes {
 param([string]$CaseRoot,[string]$BrokerRoot)
 $paths=@((Join-Path $CaseRoot 'native-boundary-evidence.jsonl'),(Join-Path $BrokerRoot 'broker-events.jsonl'),(Join-Path (Join-Path $CaseRoot 'hgc') 'Journal\active.json'),(Join-Path (Join-Path $CaseRoot 'hgc') 'Journal\events.jsonl'),(Join-Path $CaseRoot 'hgc-journal-trace.jsonl'))
 $active=Read-JsonFile (Join-Path (Join-Path $CaseRoot 'hgc') 'Journal\active.json')
 $execution=[string](Get-T36Property $active 'ProcessExecutionId' '')
 if($execution -match '^[0-9a-f]{32}'){
  $paths+=Join-Path $BrokerRoot ($execution+'.process-started.json');$paths+=Join-Path $BrokerRoot ($execution+'.terminal.json')
  $spool=Join-Path (Join-Path $BrokerRoot 'spool') $execution;$paths+=Join-Path $spool 'stdout.bin';$paths+=Join-Path $spool 'stderr.bin'
 }
 $items=@()
 foreach($path in $paths){$exists=Test-Path -LiteralPath $path -PathType Leaf;$items+=[pscustomobject]@{Path=$path;Exists=[bool]$exists;Sha256=$(if($exists){Get-FileSha256 $path}else{'ABSENT'})}}
 return ,$items
}
function Invoke-T36BrokerCrashPoint {
 param([Parameter(Mandatory=$true)][ValidateRange(1,9)][int]$Point)
 $start=$script:AssertionCount;$phase='Broker-loss';$case=New-T36CaseRoot -Point $Point -Phase $phase
 $shim=$null;$broker=$null;$child=$null
 try{
  $shim=Compile-T36Shim -CaseRoot $case;Set-T36CaseEnvironment -CaseRoot $case -ShimPath $shim.Path
  $broker=Start-T36Broker -CaseRoot $case -ShimPath $shim.Path -FaultPoint $Point -HgcLossPoint 0
  $caseId=[Guid]::NewGuid().ToString('N')
  $fixture=Invoke-T36Worker -CaseRoot $case -CaseId $caseId -WorkspaceRoot (Join-Path $case 'workspace') -Action 'Fixture' -BrokerInstanceId $broker.InstanceId -FixtureId 'stdout-stderr-exit7' -TimeoutSeconds 50

  if($Point -eq 1){
   [void](Write-T36Point1Diagnostics -Label 'immediately after HGC worker return' -Broker $broker -Worker $fixture)
   Assert-T36 ($fixture.ExitCode -eq 0 -and $null -ne $fixture.Result) 'Broker point 1: HGC worker wrote its failure result'
   $brokerExitEvidence=$null;$brokerExitReadFailure=''
   try{$brokerExitEvidence=Get-T36ProcessTerminationEvidence -Process $broker.Process -CapturedHandle $broker.ProcessHandle -ExpectedProcessId $broker.Pid -HandleCapturePhase $broker.HandleCapturePhase -HandleCaptureHasExited $broker.HandleCaptureHasExited -TimeoutSeconds 20}
   catch{$brokerExitReadFailure=[string]$_.Exception.Message}
   $point1Diagnostics=Write-T36Point1Diagnostics -Label 'final state before any Broker cleanup' -Broker $broker -Worker $fixture -BrokerExitEvidence $brokerExitEvidence -BrokerExitReadFailure $brokerExitReadFailure
   $active=Get-T36Active -CaseRoot $case
   Assert-T36SafetyState -Active $active -Label 'Broker point 1'
   Assert-T36NoRetry -CaseRoot $case -Label 'Broker point 1' -Active $active
   Assert-T36 ([bool]$fixture.Result.InitialProcessBrokerSchemaVerified -and [int]$fixture.Result.InitialProcessBrokerSchemaCount -eq 46) 'Broker point 1: all 46 ProcessBroker properties were verified in persisted initial active JSON before fixture dispatch'
   Assert-T36 (@($fixture.Result.InitialProcessBrokerSchemaNames).Count -eq 46 -and @($fixture.Result.InitialProcessBrokerSchemaNames|Select-Object -Unique).Count -eq 46) 'Broker point 1: initial schema evidence contains 46 unique property names'
   Assert-T36 ([string]$active.ProcessLaunchIntentState -eq 'OutcomeUnknown') 'Broker point 1: durable HGC intent is unresolved after interrupted Prepare IPC'
   Assert-T36 ([string]$active.State -notin @('Free','RestoredVerified')) 'Broker point 1: no premature HGC/P6-A release'
   $point1Events=Get-T36HgcEvents $case
   $intentEvents=@($point1Events|Where-Object{[string]$_.EventType -eq 'ProcessLaunchIntentCommitted'})
   $unknownEvents=@($point1Events|Where-Object{[string]$_.EventType -eq 'ProcessBrokerInteractionOutcomeUnknown'})
   Assert-T36 ($intentEvents.Count -eq 1) 'Broker point 1: exactly one durable ProcessLaunchIntentCommitted event is available for lineage comparison'
   Assert-T36 ($unknownEvents.Count -eq 1) 'Broker point 1: exactly one durable ProcessBrokerInteractionOutcomeUnknown event was committed'
   $intentEvent=$intentEvents[0];$unknownEvent=$unknownEvents[0]
   Assert-T36 ([string]$active.ProcessLaunchIntentEventId -ceq [string]$intentEvent.EventId) 'Broker point 1: persisted active state identifies the exact committed intent EventId'
   Assert-T36 ([string]$intentEvent.ProcessExecutionId -ceq [string]$active.ProcessExecutionId -and [string]$intentEvent.MessageId -ceq [string]$active.ProcessPrepareMessageId) 'Broker point 1: intent event matches the exact persisted execution and Prepare message IDs'
   Assert-T36 ([string]$unknownEvent.ProcessExecutionId -ceq [string]$active.ProcessExecutionId -and [string]$unknownEvent.WorkloadId -ceq [string]$active.WorkloadId -and [string]$unknownEvent.AttemptId -ceq [string]$active.ProcessAttemptId -and [string]$unknownEvent.PrepareMessageId -ceq [string]$active.ProcessPrepareMessageId) 'Broker point 1: outcome-unknown event correlates to the exact execution/workload/attempt/Prepare lineage'
   Assert-T36 ([string]$unknownEvent.ProcessDispatchId -ceq [string]$active.ProcessDispatchId) 'Broker point 1: outcome-unknown event preserves the exact active ProcessDispatchId lineage'
   Assert-T36 ([string]$active.ProcessDispatchId -ceq '') 'Broker point 1: no DispatchId was allocated before CreateProcessW entry'
   Assert-T36 ([string]$active.LastProcessBrokerFailureEventId -ceq [string]$unknownEvent.EventId) 'Broker point 1: reloaded persisted active JSON contains the exact ProcessBrokerInteractionOutcomeUnknown EventId'
   Assert-T36 ([string]$fixture.Result.LastProcessBrokerFailureEventId -ceq [string]$unknownEvent.EventId) 'Broker point 1: worker readback independently reports the same persisted failure EventId'
   Assert-T36 ([bool]$fixture.Result.HgcOriginalJournalWriterCapturedBeforeWrapper) 'Broker point 1: original HGC journal event writer ScriptBlock captured before instrumented replacement'
   Assert-T36 ($point1Diagnostics.WorkerStatus -eq 'WorkerFailed') 'Broker point 1: HGC worker reports WorkerFailed, not a fabricated success'
   Assert-T36 (-not [string]::IsNullOrWhiteSpace($point1Diagnostics.WorkerError) -and $point1Diagnostics.WorkerError -ne '<missing>') 'Broker point 1: HGC worker supplied a non-empty exception message'
   $protocolSourcePath=Join-Path $script:CoordinationRoot 'ProcessBrokerProtocol.ps1'
   Assert-T36Point1IpcDisconnectProvenance -WorkerResult $fixture.Result -ProtocolSourcePath $protocolSourcePath
   $faultMarker='P6B_T36_BROKER_FAULT 1 DurableHgcIntentBeforeCreateProcessWEntry'
   $markerMatches=[regex]::Matches($point1Diagnostics.BrokerStderr,[regex]::Escape($faultMarker))
   Assert-T36 ($markerMatches.Count -eq 1) 'Broker point 1: exact Test-Fault marker appears once in Broker stderr'
   Assert-T36 $point1Diagnostics.BrokerHasExited 'Broker point 1: retained Broker Process object reports HasExited=true before cleanup'
   Assert-T36 ($null -ne $brokerExitEvidence) 'Broker point 1: retained Broker Process termination evidence was captured'
   Assert-T36 ($brokerExitEvidence.ProcessId -eq $broker.Pid -and $brokerExitEvidence.WaitForExitCompleted) 'Broker point 1: termination wait belongs to the exact retained Broker Process object and PID'
   Assert-T36 ($broker.HandleCaptureProcessId -eq $broker.Pid -and $broker.HandleCaptureHasExited -eq $false -and $broker.HandleCapturePhase -match 'while HasExited=false') 'Broker point 1: original process handle was captured while the exact Broker PID was alive'
   Assert-T36 ($broker.ProcessHandle -is [IntPtr] -and $broker.ProcessHandle -ne [IntPtr]::Zero) 'Broker point 1: cached original Process.Handle is non-zero and retained with the Process object'
   Assert-T36 ([UInt32]$brokerExitEvidence.HandleProcessId -eq [UInt32]$broker.Pid) 'Broker point 1: GetProcessId confirms the cached original Broker process handle belongs to the original Broker PID'
   Assert-T36 ($brokerExitEvidence.ExitCode -is [UInt32] -and $brokerExitEvidence.ExitCodeType -eq 'System.UInt32' -and $brokerExitEvidence.HasExited) 'Broker point 1: retained-handle query returned a concrete UInt32 after confirmed termination'
   Assert-T36 ([UInt32]$brokerExitEvidence.ExitCode -eq [UInt32]81) 'Broker point 1: GetExitCodeProcess on the retained Broker handle reports exact injected exit code 81'
   Assert-T36 ([string]$point1Diagnostics.BrokerExitCode -ceq '81' -and [string]$point1Diagnostics.BrokerExitCodeType -ceq 'System.UInt32' -and $point1Diagnostics.BrokerHasExited) 'Broker point 1: diagnostics read back retained-handle exit code 81, UInt32 type and HasExited=true'
   $native=Get-T36NativeEvents $case
   $createEntry=@($native|Where-Object{[string]$_.event -eq 'CreateProcessWShimEntered'})
   $createResult=@($native|Where-Object{[string]$_.event -eq 'CreateProcessWNativeResultCaptured'})
   Assert-T36 ($createEntry.Count -eq 0) 'Broker point 1: zero CreateProcessW native shim entries'
   Assert-T36 ($createResult.Count -eq 0) 'Broker point 1: zero CreateProcessW native results'
   $resumeEntry=@($native|Where-Object{[string]$_.event -eq 'ResumeThreadShimEntered'})
   $resumeResult=@($native|Where-Object{[string]$_.event -eq 'ResumeThreadShimNativeResultCaptured'})
   Assert-T36 ($resumeEntry.Count -eq 0) 'Broker point 1: zero ResumeThread native shim entries'
   Assert-T36 ($resumeResult.Count -eq 0) 'Broker point 1: zero ResumeThread native results'
   $brokerEvents=Get-T36BrokerEvents $case
   $createEvents=@($brokerEvents|Where-Object{[string]$_.EventType -in @('ProcessCreateCallEntered','ProcessCreateCallReturned','ProcessCreateNativeResultHeldBeforeManagedReturn')})
   Assert-T36 ($createEvents.Count -eq 0) 'Broker point 1: zero Broker process-create entry/return/result-held events'
   $processStartedEvents=@($brokerEvents|Where-Object{[string]$_.EventType -eq 'ProcessStartedInJobCommitted'})
   Assert-T36 ($processStartedEvents.Count -eq 0) 'Broker point 1: zero Broker ProcessStartedInJob observer-creation commits'
   $hgcObserverEvents=@($point1Events|Where-Object{[string]$_.EventType -eq 'ProcessStartedInJobMatched'})
   Assert-T36 ($hgcObserverEvents.Count -eq 0) 'Broker point 1: zero HGC ProcessStartedInJob observer-match events'
   $resumeBrokerEvents=@($brokerEvents|Where-Object{[string]$_.EventType -in @('ResumeBoundaryRecordedValidated','ResumeThreadNativeResultHeldBeforeManagedReturn','ResumeThreadApiEntered','ResumeThreadApiReturned')})
   Assert-T36 ($resumeBrokerEvents.Count -eq 0) 'Broker point 1: zero Broker resume-boundary/native-entry/native-return events'
   $authorizationEvents=@($point1Events|Where-Object{[string]$_.EventType -eq 'ResumeAuthorizationCommitted'})
   Assert-T36 ($authorizationEvents.Count -eq 0) 'Broker point 1: zero durable HGC ResumeAuthorizationCommitted events'
   Assert-T36 (-not [bool]$active.ObserverTransferred -and $null -eq $active.ProcessStartedInJob -and [string]$active.ProcessStartedInJobEventId -eq '' -and [int]$active.ObserverAccessMask -eq 0) 'Broker point 1: persisted active state proves zero observer handoff'
   Assert-T36 (-not [bool]$active.ResumeAuthorizationCommitted -and [int]$active.ResumeAuthorizationCommitCount -eq 0 -and [string]$active.ResumeAuthorizationEventId -eq '') 'Broker point 1: persisted active state proves zero resume authorization'
   Assert-T36 (-not [bool]$active.ResumeBoundaryRecorded -and [string]$active.ResumeBoundaryRecordedEventId -eq '') 'Broker point 1: persisted active state proves zero resume-boundary acknowledgement'
   Assert-T36BrokerFaultJournal -Point 1 -CaseRoot $case -Active $active -Broker $broker
   Assert-T36JournalDurability -CaseRoot $case -Label 'Broker point 1'
   $hashes=Get-T36EvidenceHashes -CaseRoot $case -BrokerRoot $broker.Root
   Add-T36PointResult -Point 1 -Phase $phase -Status 'PASS' -Details 'durable HGC intent; worker reports interrupted IPC; exact Broker fault marker and exit 81; zero CreateProcessW entry/native calls' -AssertionStart $start -CaseRoot $case -Hashes $hashes
   return
  }

  if($Point -eq 9){
   Assert-T36 ($fixture.ExitCode -eq 0 -and $null -ne $fixture.Result -and [string]$fixture.Result.Status -eq 'FixtureReturned') 'Broker point 9: HGC fixture returned after child resume'
   $active=Get-T36Active -CaseRoot $case;$child=Get-T36NativeChild -CaseRoot $case
   $exit=Wait-T36ExactChildExit -Child $child -TimeoutSeconds 12
   Assert-T36 ($exit.Exited -and [UInt32]$exit.ExitCode -eq 7) 'Broker point 9: exact observer proves natural exit code 7'
   $recovery=Invoke-T36Worker -CaseRoot $case -CaseId $caseId -WorkspaceRoot (Join-Path $case 'workspace') -Action 'Recovery' -BrokerInstanceId $broker.InstanceId -ProcessExecutionId ([string]$active.ProcessExecutionId) -PrepareMessageId ([string]$active.ProcessPrepareMessageId) -ProcessRecordSha256 ([string]$active.ProcessRecordSha256) -CompleteAfterRecovery $false -TimeoutSeconds 30
   Assert-T36 ($recovery.ExitCode -eq 0 -and $null -ne $recovery.Result -and [string]$recovery.Result.Status -eq 'BlockedUnresolved') 'Broker point 9: HGC remained BlockedUnresolved without terminal commit'
  }else{Assert-T36 ($fixture.ExitCode -eq 0 -and $null -ne $fixture.Result -and [string]$fixture.Result.Status -eq 'WorkerFailed') ("Broker point "+$Point+": interrupted IPC remained unresolved")}
  $brokerExit=Wait-RunnerChild -Process $broker.Process -TimeoutSeconds 20 -Role ('Broker fault point '+$Point)
  Assert-T36 ($brokerExit -eq (80+$Point)) ("Broker point "+$Point+": Broker exited at exact injected boundary")
  $active=Get-T36Active -CaseRoot $case;Assert-T36SafetyState -Active $active -Label ("Broker point "+$Point)
  Assert-T36NoRetry -CaseRoot $case -Label ("Broker point "+$Point) -Active $active
  if($Point -ne 9){Assert-T36 ([string]$active.ProcessLaunchIntentState -eq 'OutcomeUnknown') ("Broker point "+$Point+": HGC preserved OutcomeUnknown")}else{Assert-T36 ([string]$active.State -eq 'BlockedUnresolved') 'Broker point 9: HGC remains BlockedUnresolved'}
  Assert-T36 ([string]$active.State -notin @('Free','RestoredVerified')) ("Broker point "+$Point+": no premature HGC/P6-A release")
  Assert-T36BrokerFaultJournal -Point $Point -CaseRoot $case -Active $active -Broker $broker
  if($Point -ge 2){
   if($null -eq $child){$child=Get-T36NativeChild -CaseRoot $case}
   Assert-T36 ([int]$child.Identity.ProcessId -gt 0) ("Broker point "+$Point+": exact retained observer identity available")
   $processExit=Wait-T36ExactChildExit -Child $child -TimeoutSeconds 15
   Assert-T36 $processExit.Exited ("Broker point "+$Point+": exact observer confirms child exit after Broker loss")
   if($Point -eq 9){Assert-T36 ([UInt32]$processExit.ExitCode -eq 7) 'Broker point 9: natural fixture exit code 7'}else{Assert-T36 ([UInt32]$processExit.ExitCode -ne 7) ("Broker point "+$Point+": Broker/Job loss ended child before normal fixture completion")}
  }
  Assert-T36JournalDurability -CaseRoot $case -Label ("Broker point "+$Point)
  $hashes=Get-T36EvidenceHashes -CaseRoot $case -BrokerRoot $broker.Root
  $detail=switch($Point){
   2 {'real CreateProcessW success captured; shim return held before ProcessFactory'}
   3 {'native result returned to ProcessFactory; Broker died before Job/record verification'}
   4 {'ProcessStartedInJob durable; Broker died before HGC observer handoff'}
   5 {'HGC received/journaled exact observer; Broker died on Ping before authorization'}
   6 {'HGC authorization committed; Broker died before ack validation'}
   7 {'real ResumeThread previous-count=1 captured; shim return held before ProcessFactory'}
   8 {'native ResumeThread result reached ProcessFactory; Broker died before durable return evidence'}
   9 {'exact child exit and Job empty; Broker died before terminal commit'}
  }
  Add-T36PointResult -Point $Point -Phase $phase -Status 'PASS' -Details $detail -AssertionStart $start -CaseRoot $case -Hashes $hashes
 }finally{if($null -ne $child -and $null -ne $child.Handle){try{$child.Handle.Dispose()}catch{}};Stop-T36Broker $broker}
}
function Get-T36EventIndex {
 param([object[]]$Events,[string]$Property,[string]$Value)
 for($i=0;$i -lt $Events.Count;$i++){if([string](Get-T36Property $Events[$i] $Property '') -eq $Value){return $i}}
 return -1
}
function Invoke-T36HgcLossPoint {
 param([Parameter(Mandatory=$true)][ValidateRange(10,16)][int]$Point,[switch]$SecondRestart)
 if(($Point -eq 16) -ne [bool]$SecondRestart){throw 'Only point 16 accepts -SecondRestart.'}
 $start=$script:AssertionCount;$phase='HGC-loss-restart';$case=New-T36CaseRoot -Point $Point -Phase $phase
 $shim=$null;$broker=$null;$child=$null
 try{
  $shim=Compile-T36Shim -CaseRoot $case;Set-T36CaseEnvironment -CaseRoot $case -ShimPath $shim.Path
  $loss=if($Point -in @(13,14)){$Point}else{0};$broker=Start-T36Broker -CaseRoot $case -ShimPath $shim.Path -FaultPoint 0 -HgcLossPoint $loss
  $fixtureId=if($Point -eq 16){'descendant-custody'}else{'stdout-stderr-exit7'}
  $stage=if($Point -eq 10){1}elseif($Point -eq 11){2}elseif($Point -eq 12){3}elseif($Point -eq 15){6}else{0}
  $caseId=[Guid]::NewGuid().ToString('N')
  $initial=Invoke-T36Worker -CaseRoot $case -CaseId $caseId -WorkspaceRoot (Join-Path $case 'workspace') -Action 'Fixture' -BrokerInstanceId $broker.InstanceId -FixtureId $fixtureId -HgcLossStage $stage -TimeoutSeconds 50
  if($Point -eq 16){Assert-T36 ($initial.ExitCode -eq 0 -and $null -ne $initial.Result -and [string]$initial.Result.Status -eq 'FixtureReturned') 'HGC point 16: descendant fixture resumed'}
  elseif($Point -in @(13,14)){Assert-T36 ($initial.ExitCode -eq 180) ("HGC point "+$Point+": Broker terminated HGC at loss boundary")}
  else{Assert-T36 ($initial.ExitCode -eq (160+$stage)) ("HGC point "+$Point+": HGC exited at frozen barrier stage "+$stage)}
  $active=Get-T36Active -CaseRoot $case
  Assert-T36 ($null -ne $active) ("HGC point "+$Point+": durable active journal survived HGC exit")
  Assert-T36 ([string]$active.BrokerInstanceId -eq [string]$broker.InstanceId) ("HGC point "+$Point+": same Broker instance persisted")
  Assert-T36SafetyState -Active $active -Label ("HGC point "+$Point)
  if($Point -eq 10){
   Assert-T36 ([string]$active.ProcessLaunchIntentState -eq 'IntentCommitted') 'HGC point 10: durable intent before Prepare'
   Assert-T36 ([string](Get-T36Property $active 'ProcessRecordSha256' '') -eq '') 'HGC point 10: no ProcessStartedInJob/observer'
   Assert-T36 (@((Get-T36NativeEvents $case)|Where-Object{[string]$_.event -eq 'CreateProcessWNativeResultCaptured'}).Count -eq 0) 'HGC point 10: no CreateProcessW entry'
  }elseif($Point -eq 11){
   Assert-T36 ([string]$active.ProcessLaunchIntentState -eq 'PreparedContainedWorkload') 'HGC point 11: prepared observer handoff durable'
   Assert-T36 ([bool]$active.ObserverTransferred) 'HGC point 11: observer handoff marker persisted'
   Assert-T36 ([int]$active.ResumeAuthorizationCommitCount -eq 0) 'HGC point 11: no authorization'
  }elseif($Point -eq 12){
   Assert-T36 ([string]$active.ProcessLaunchIntentState -eq 'ResumeAuthorizationCommitted') 'HGC point 12: authorization durable before ack'
   Assert-T36 ([int]$active.ResumeAuthorizationCommitCount -eq 1) 'HGC point 12: one authorization'
  }elseif($Point -in @(13,14)){
   Assert-T36 ([string]$active.ProcessLaunchIntentState -eq 'ResumeBoundaryRecorded') ("HGC point "+$Point+": one-use authorization/ack durable before loss")
   Assert-T36 ([int]$active.ResumeAuthorizationCommitCount -eq 1) ("HGC point "+$Point+": no second authorization")
  }elseif($Point -eq 15){
   Assert-T36 ([string]$active.ProcessLaunchIntentState -eq 'ProcessResumed') 'HGC point 15: resume result durable before HGC loss'
   Assert-T36 ([int]$active.BrokerResumeThreadApiReturnCount -eq 1 -and [int]$active.ProcessResumedCount -eq 1) 'HGC point 15: exactly one return and unsuspension'
  }elseif($Point -eq 16){
   Assert-T36 ([string]$active.ProcessLaunchIntentState -eq 'ProcessResumed') 'HGC point 16: workload resumed before restart'
   Assert-T36 ($fixtureId -eq 'descendant-custody') 'HGC point 16: descendant-custody fixture selected'
  }
  if($Point -gt 10){$child=Get-T36NativeChild -CaseRoot $case;Assert-T36 ([int]$child.Identity.ProcessId -gt 0) ("HGC point "+$Point+": exact retained observer identity valid")}
  $execution=[string](Get-T36Property $active 'ProcessExecutionId' '')
  $prepare=[string](Get-T36Property $active 'ProcessPrepareMessageId' '')
  $recordHash=[string](Get-T36Property $active 'ProcessRecordSha256' '')
  if($Point -eq 16){
   $first=Invoke-T36Worker -CaseRoot $case -CaseId $caseId -WorkspaceRoot (Join-Path $case 'workspace') -Action 'Recovery' -BrokerInstanceId $broker.InstanceId -ProcessExecutionId $execution -PrepareMessageId $prepare -ProcessRecordSha256 $recordHash -CompleteAfterRecovery $false -HgcLossStage 7 -TimeoutSeconds 40
   Assert-T36 ($first.ExitCode -eq 167) 'HGC point 16: first recovery HGC exited at second-restart barrier'
   $afterFirst=Get-T36Active -CaseRoot $case
   Assert-T36 ([string]$afterFirst.ProcessExecutionId -eq $execution -and [string]$afterFirst.ProcessPrepareMessageId -eq $prepare) 'HGC point 16: same execution/message IDs survived first restart'
   $recovery=Invoke-T36Worker -CaseRoot $case -CaseId $caseId -WorkspaceRoot (Join-Path $case 'workspace') -Action 'Recovery' -BrokerInstanceId $broker.InstanceId -ProcessExecutionId $execution -PrepareMessageId $prepare -ProcessRecordSha256 $recordHash -CompleteAfterRecovery $true -TimeoutSeconds 70
  }else{
   $recovery=Invoke-T36Worker -CaseRoot $case -CaseId $caseId -WorkspaceRoot (Join-Path $case 'workspace') -Action 'Recovery' -BrokerInstanceId $broker.InstanceId -ProcessExecutionId $execution -PrepareMessageId $prepare -ProcessRecordSha256 $recordHash -CompleteAfterRecovery $true -TimeoutSeconds 70
  }
  Assert-T36 ($recovery.ExitCode -eq 0 -and $null -ne $recovery.Result) ("HGC point "+$Point+": recovery worker wrote durable result")
  if($Point -eq 10){
   Assert-T36 ([string]$recovery.Result.Status -eq 'PrepareNotAcceptedReconciled') 'HGC point 10: Broker proved exact PrepareNotAccepted'
   Assert-T36 ([bool]$recovery.Result.LeaseReleased -and [string]$recovery.Result.ActiveState -eq 'Free') 'HGC point 10: release followed NotAccepted proof only'
   Assert-T36 ([int]$recovery.Result.ProcessStartCount -eq 0 -and [int]$recovery.Result.ProcessCreatedCount -eq 0) 'HGC point 10: Broker proved zero process creation'
  }else{
   Assert-T36 ([string]$recovery.Result.Status -eq 'ReattachedToSameLiveBroker') ("HGC point "+$Point+": same live Broker reattached")
   Assert-T36 ([string]$recovery.Result.BrokerInstanceId -eq [string]$broker.InstanceId) ("HGC point "+$Point+": same Broker instance")
   Assert-T36 ([string]$recovery.Result.ProcessExecutionId -eq $execution -and [string]$recovery.Result.PrepareMessageId -eq $prepare) ("HGC point "+$Point+": exact execution/message IDs preserved")
   Assert-T36 ([int]$recovery.Result.ObserverProcessId -eq [int]$recovery.Result.RecordProcessId) ("HGC point "+$Point+": fresh observer PID matches Broker record")
   Assert-T36 ([Int64]$recovery.Result.ObserverCreationFileTimeUtc -eq [Int64]$recovery.Result.RecordCreationFileTimeUtc) ("HGC point "+$Point+": observer creation time matches Broker record")
   Assert-T36 ([bool]$recovery.Result.NoPidReopen -and [bool]$recovery.Result.NoProcessScan) ("HGC point "+$Point+": no PID reopen/process scan")
   Assert-T36 ([string]$recovery.Result.CompletionStatus -eq 'DeterministicNoInferenceCompleted') ("HGC point "+$Point+": terminal evidence reconciled by original Broker")
   Assert-T36 ([bool]$recovery.Result.LeaseReleased -and [string]$recovery.Result.ActiveStateAfterCompletion -eq 'Free') ("HGC point "+$Point+": lease release followed terminal evidence")
   Assert-T36 ([int]$recovery.Result.TerminalJobActiveProcessCount -eq 0) ("HGC point "+$Point+": Job is empty")
   Assert-T36 ($recovery.Result.TerminalStdoutSha256 -match '^[0-9a-f]{64}$' -and $recovery.Result.TerminalStderrSha256 -match '^[0-9a-f]{64}$') ("HGC point "+$Point+": stream hashes are durable")
   if($Point -in @(11,12)){Assert-T36 ([int]$recovery.Result.ProcessResumedCount -eq 0) ("HGC point "+$Point+": child stayed suspended until safe cleanup")}
   if($Point -in @(13,14,15,16)){Assert-T36 ([int]$recovery.Result.ProcessResumedCount -eq 1) ("HGC point "+$Point+": Broker supervised one resumption")}
   if($Point -eq 16){
    $outPath=[string]$recovery.Result.TerminalStdoutPath;$errPath=[string]$recovery.Result.TerminalStderrPath
    Assert-T36 ((Get-FileSha256 $outPath) -eq [string]$recovery.Result.TerminalStdoutSha256) 'HGC point 16: stdout hash matches'
    Assert-T36 ((Get-FileSha256 $errPath) -eq [string]$recovery.Result.TerminalStderrSha256) 'HGC point 16: stderr hash matches'
    $outText=Get-Content -LiteralPath $outPath -Raw -Encoding UTF8;$errText=Get-Content -LiteralPath $errPath -Raw -Encoding UTF8
    Assert-T36 ($outText.Contains('P6B_PARENT_DESCENDANT_PID:') -and $outText.Contains('P6B_DESCENDANT_STDOUT')) 'HGC point 16: parent/descendant stdout captured'
    Assert-T36 ($errText.Contains('P6B_DESCENDANT_STDERR')) 'HGC point 16: descendant stderr captured'
    $reattach=@((Get-T36HgcEvents $case)|Where-Object{[string]$_.EventType -eq 'ProcessBrokerHgcRecoveryReattached'})
    Assert-T36 ($reattach.Count -eq 2) 'HGC point 16: two recovery events persisted'
    Assert-T36 (@($reattach|Select-Object -ExpandProperty ReattachedHgcPid -Unique).Count -eq 2) 'HGC point 16: restart identities are distinct'
   }
  }
  Assert-T36 (-not $broker.Process.HasExited) ("HGC point "+$Point+": Broker survived HGC restart")
  $after=Get-T36Active -CaseRoot $case
  Assert-T36SafetyState -Active $after -Label ("HGC point "+$Point+" after recovery")
  Assert-T36 ([string]$after.State -eq 'Free') ("HGC point "+$Point+": HGC released only after safe reconciliation")
  Assert-T36NoRetry -CaseRoot $case -Label ("HGC point "+$Point) -Active $after
  if($Point -eq 13){
   $events=Get-T36NativeEvents $case
   $lossIndex=Get-T36EventIndex -Events $events -Property 'boundary' -Value 'HgcPeerTerminationConfirmedBeforeResumeThreadShimEntry'
   $entryIndex=Get-T36EventIndex -Events $events -Property 'event' -Value 'ResumeThreadShimEntered'
   $resultIndex=Get-T36EventIndex -Events $events -Property 'event' -Value 'ResumeThreadShimNativeResultCaptured'
   Assert-T36 ($lossIndex -ge 0 -and $entryIndex -gt $lossIndex -and $resultIndex -gt $entryIndex) 'HGC point 13: HGC terminated before real ResumeThread entry/result'
  }elseif($Point -eq 14){
   $events=Get-T36NativeEvents $case
   $heldIndex=Get-T36EventIndex -Events $events -Property 'boundary' -Value 'ResumeThreadNativeResultCapturedAndReturnHeld'
   $lossIndex=Get-T36EventIndex -Events $events -Property 'boundary' -Value 'HgcPeerTerminationConfirmedWhileNativeResultHeld'
   $returnIndex=Get-T36EventIndex -Events $events -Property 'boundary' -Value 'ResumeThreadNativeResultReturnedToProcessFactoryBeforeBrokerEvidence'
   Assert-T36 ($heldIndex -ge 0 -and $lossIndex -gt $heldIndex -and $returnIndex -gt $lossIndex) 'HGC point 14: result-held, HGC exit, then managed return order proved'
  }
  Assert-T36JournalDurability -CaseRoot $case -Label ("HGC point "+$Point)
  $native=Get-T36NativeEvents $case
  if($Point -eq 10){Assert-T36 (@($native|Where-Object{[string]$_.event -eq 'CreateProcessWNativeResultCaptured'}).Count -eq 0) 'HGC point 10: no CreateProcessW result'}
  else{Assert-T36 (@($native|Where-Object{[string]$_.event -eq 'CreateProcessWNativeResultCaptured'}).Count -eq 1) ("HGC point "+$Point+": one CreateProcessW result")}
  if($Point -in @(13,14,15,16)){
   $resumeNative=@($native|Where-Object{[string]$_.event -eq 'ResumeThreadShimNativeResultCaptured'})
   Assert-T36 ($resumeNative.Count -eq 1) ("HGC point "+$Point+": exactly one native ResumeThread result")
   Assert-T36 ([int]$resumeNative[0].nativeSuccess -eq 1 -and [int]$resumeNative[0].processId -gt 0 -and [int]$resumeNative[0].threadId -gt 0 -and [int]$resumeNative[0].identityEvidenceValid -eq 1) ("HGC point "+$Point+": native result identity/success evidence valid")
   Assert-T36 (@((Get-T36BrokerEvents $case)|Where-Object{[string]$_.EventType -eq 'ResumeThreadApiReturned'}).Count -eq 1) ("HGC point "+$Point+": Broker return evidence committed once")
  }
  $hashes=Get-T36EvidenceHashes -CaseRoot $case -BrokerRoot $broker.Root
  $detail=if($Point -eq 14){'native result held; HGC terminated; result returned; Broker supervised'}elseif($Point -eq 13){'HGC terminated before ResumeThread entry; Broker resumed/supervised'}elseif($Point -eq 16){'same Broker across two HGC restarts; descendant custody verified'}elseif($Point -eq 10){'intent reconciled as PrepareNotAccepted with no child'}else{'same-Broker recovery, exact observer, journal durability and terminal custody verified'}
  Add-T36PointResult -Point $Point -Phase $phase -Status 'PASS' -Details $detail -AssertionStart $start -CaseRoot $case -Hashes $hashes
 }finally{if($null -ne $child -and $null -ne $child.Handle){try{$child.Handle.Dispose()}catch{}};Stop-T36Broker $broker}
}
function Add-T36PointResult {
 param([int]$Point,[string]$Phase,[string]$Status,[string]$Details,[int]$AssertionStart,[string]$CaseRoot='',[object[]]$Hashes=@())
 $record=[pscustomobject]@{Point=$Point;Phase=$Phase;Status=$Status;Details=$Details;Assertions=[int]($script:AssertionCount-$AssertionStart);CaseRoot=$CaseRoot;EvidenceHashes=@($Hashes)}
 [void]$script:PointResults.Add($record)
 Write-Host ('P6B_T36_POINT_RESULT: {0}={1}; assertions={2}; {3}' -f $Point,$Status,$record.Assertions,$Details)
 if(-not [string]::IsNullOrWhiteSpace($CaseRoot)){
  foreach($event in @(Get-T36NativeEvents $CaseRoot)){
   $name=[string](Get-T36Property $event 'event' '')
   $boundary=[string](Get-T36Property $event 'boundary' '')
   $success=[string](Get-T36Property $event 'nativeSuccess' '')
   $prev=[string](Get-T36Property $event 'previousSuspendCount' '')
   if((-not [string]::IsNullOrWhiteSpace($name)) -or (-not [string]::IsNullOrWhiteSpace($boundary))){
    Write-Host ('P6B_T36_BOUNDARY_EVIDENCE: point={0}; event={1}; boundary={2}; nativeSuccess={3}; previousSuspendCount={4}' -f $Point,$name,$boundary,$success,$prev)
   }
  }
  foreach($hash in @($Hashes)){Write-Host ('P6B_T36_EVIDENCE_FILE: point={0}; exists={1}; file={2}; sha256={3}' -f $Point,$hash.Exists,$hash.Path,$hash.Sha256)}
 }
}
function Invoke-T36PointGuard {
 param([int]$Point,[ValidateSet('Broker-loss','HGC-loss-restart')][string]$Phase,[scriptblock]$Action)
 $start=$script:AssertionCount
 try{& $Action}
 catch{
  $prior=@($script:PointResults|Where-Object{[int]$_.Point -eq $Point})
  if($prior.Count -eq 0){Add-T36PointResult -Point $Point -Phase $Phase -Status 'FAIL' -Details ([string]$_.Exception.Message) -AssertionStart $start}
  throw
 }
}
function Write-T36Summary {
 param([string]$Outcome,[string]$Failure)
 $lines=New-Object System.Collections.ArrayList
 [void]$lines.Add('P6B-T36 native-boundary integration matrix')
 [void]$lines.Add('Overall result: '+$Outcome)
 [void]$lines.Add('Assertion count: '+$script:AssertionCount)
 [void]$lines.Add('Broker unit and PipelineRunner contract execute as separate required workflow steps.')
 if(-not [string]::IsNullOrWhiteSpace($Failure)){[void]$lines.Add('Stop reason: '+$Failure)}
 foreach($item in $script:PointResults){
  [void]$lines.Add(('Point {0} | {1} | {2} | assertions={3} | {4}' -f $item.Point,$item.Phase,$item.Status,$item.Assertions,$item.Details))
  foreach($hash in @($item.EvidenceHashes)){[void]$lines.Add(('Point {0} evidence exists={1} SHA256={2} path={3}' -f $item.Point,$hash.Exists,$hash.Sha256,$hash.Path))}
 }
 $body=($lines -join [Environment]::NewLine)+[Environment]::NewLine
 if(-not [string]::IsNullOrWhiteSpace($script:SummaryPath)){[IO.File]::AppendAllText($script:SummaryPath,$body,(New-Object Text.UTF8Encoding($false)))}
 Write-Host $body
}
$failure=''
$outcome='FAIL'
try{
 Assert-T36 ($PSVersionTable.PSVersion.Major -eq 5 -and $PSVersionTable.PSVersion.Minor -eq 1 -and $PSVersionTable.PSEdition -eq 'Desktop') 'Windows PowerShell 5.1 Desktop is required'
 Assert-T36 ([Environment]::Is64BitProcess) '64-bit orchestrator process is required'
 Assert-T36 ($env:GITHUB_ACTIONS -eq 'true') 'GitHub Actions CI environment confirmed'
 Assert-T36 ($env:LOCALAI_P6B_TEST_HARNESS -eq '1') 'P6B test harness flag confirmed'
 Assert-T36 (-not [string]::IsNullOrWhiteSpace($env:RUNNER_TEMP)) 'RUNNER_TEMP is available'
  if($env:GITHUB_HEAD_REF -eq 'first-rc-hgc-nullstring-fix-2026-12-29'){Assert-T36 ($script:Point1CheckpointOnly) 'T36 correction PR is constrained to point-1 checkpoint mode'}
 $controllerRoot=Join-Path $env:RUNNER_TEMP ('P6B_T36_CONTROLLER_'+[Guid]::NewGuid().ToString('N'))
  New-Item -ItemType Directory -Path $controllerRoot -Force|Out-Null
  Test-T36NullStringFileReplaceBinding -CaseRoot $controllerRoot
  $script:Compiler=Initialize-VsX64Compiler
  $script:ClPath=$script:Compiler.ClPath
  $controllerShim=Compile-T36Shim -CaseRoot $controllerRoot
 Set-T36CaseEnvironment -CaseRoot $controllerRoot -ShimPath $controllerShim.Path
 Remove-Item Env:LOCALAI_P6B_TESTHARNESS_SWITCH -ErrorAction SilentlyContinue
 Assert-T36 (Test-Path -LiteralPath $script:BrokerHostPath -PathType Leaf) 'ProcessBrokerHost source exists'
 Assert-T36 (Test-Path -LiteralPath $script:FactoryPath -PathType Leaf) 'ProcessFactory source exists'
 Assert-T36 (Test-Path -LiteralPath $script:ShimSourcePath -PathType Leaf) 'native boundary shim source exists'
 . $script:FactoryPath
 $identity=Get-LocalAIProcessBrokerNativeIdentity
 Assert-T36 (-not [string]::IsNullOrWhiteSpace([string]$identity.OwnerSid) -and [int]$identity.SessionId -eq [int][Diagnostics.Process]::GetCurrentProcess().SessionId) 'controller OwnerSid/session derived from current process'
 Assert-T36 ([int]$identity.ProcessId -eq $PID) 'controller identity is exact orchestrator process'
 [IO.File]::WriteAllText($script:WorkerPath,$workerContent,(New-Object Text.UTF8Encoding($false)))
 Assert-T36 (Test-Path -LiteralPath $script:WorkerPath -PathType Leaf) 'literal HGC worker materialized under RUNNER_TEMP'
 $workerTokens=$null;$workerParseErrors=$null
 [void][System.Management.Automation.Language.Parser]::ParseFile($script:WorkerPath,[ref]$workerTokens,[ref]$workerParseErrors)
 Assert-T36 ($workerParseErrors.Count -eq 0) 'T36 generated HGC worker parses independently under Windows PowerShell 5.1'
 $pinned=@(
  @('LocalAI/Launcher/Engine/Coordination/ProcessBrokerClient.ps1','82ce18c4d30d1eb8cac8f5442efaeec78b62610f'),
  @('LocalAI/Launcher/Engine/Coordination/ProcessBrokerProtocol.ps1','948bc863eccca988c1ad17a47ee0d85348e5b4ae'),
  @('LocalAI/Launcher/Engine/Coordination/HostGenerationCoordinator.ps1','b51c2d41e1f39246e45fa6e210ba556e18d27d5c'),
  @('Tests/FirstRC/Test-ProcessBroker.ps1','8ede28dac4c88aa7a7fd13c1be34c1293f59fe9f'),
  @('Tests/FirstRC/Test-PipelineIntegrationContract.ps1','eec4158252b1379e45141bde6206b2444d5030e2')
 )
 foreach($pair in $pinned){
  $actual=(& git -C $script:RepoRoot hash-object -- ([string]$pair[0])).Trim()
  if($LASTEXITCODE -ne 0){throw('git hash-object failed: '+[string]$pair[0])}
  Assert-T36 ($actual -eq [string]$pair[1]) ('unchanged dependency pin matches: '+[string]$pair[0])
 }
 for($point=1;$point -le 9;$point++){
  Invoke-T36PointGuard -Point $point -Phase 'Broker-loss' -Action { Invoke-T36BrokerCrashPoint -Point $point }
  if($script:Point1CheckpointOnly){break}
 }
 if($script:Point1CheckpointOnly){
  $outcome='POINT1_CHECKPOINT_AWAITING_PM_REVIEW'
  $failure='P6B_T36_PM_REVIEW_HOLD: point 1 diagnostic only; points 2-16 deliberately not executed pending PM review.'
 }else{
  Invoke-T36PointGuard -Point 10 -Phase 'HGC-loss-restart' -Action { Invoke-T36HgcLossPoint -Point 10 }
 Invoke-T36PointGuard -Point 11 -Phase 'HGC-loss-restart' -Action { Invoke-T36HgcLossPoint -Point 11 }
 Invoke-T36PointGuard -Point 12 -Phase 'HGC-loss-restart' -Action { Invoke-T36HgcLossPoint -Point 12 }
 Invoke-T36PointGuard -Point 13 -Phase 'HGC-loss-restart' -Action { Invoke-T36HgcLossPoint -Point 13 }
 Invoke-T36PointGuard -Point 14 -Phase 'HGC-loss-restart' -Action { Invoke-T36HgcLossPoint -Point 14 }
 Invoke-T36PointGuard -Point 15 -Phase 'HGC-loss-restart' -Action { Invoke-T36HgcLossPoint -Point 15 }
 Invoke-T36PointGuard -Point 16 -Phase 'HGC-loss-restart' -Action { Invoke-T36HgcLossPoint -Point 16 -SecondRestart }
  $outcome='PASS'
 }
}
catch{
 $failure=[string]$_.Exception.Message
 Write-Error ('P6B_T36_MATRIX_STOP: '+$failure)
}
finally{
 for($point=1;$point -le 16;$point++){
  if(@($script:PointResults|Where-Object{[int]$_.Point -eq $point}).Count -eq 0){
   $phase=if($point -le 9){'Broker-loss'}else{'HGC-loss-restart'}
   $detail=if($script:Point1CheckpointOnly -and $failure -like 'P6B_T36_PM_REVIEW_HOLD:*'){'Intentionally held after point-1 diagnostic checkpoint; pending PM review.'}elseif([string]::IsNullOrWhiteSpace($failure)){'No result emitted before runner stopped'}else{'Stopped after earlier failure: '+$failure}
   Add-T36PointResult -Point $point -Phase $phase -Status 'NOT RUN' -Details $detail -AssertionStart $script:AssertionCount
  }
 }
 try{Write-T36Summary -Outcome $outcome -Failure $failure}catch{Write-Error ('P6B_T36_SUMMARY_FAILED: '+$_.Exception.Message)}
}
if(-not [string]::IsNullOrWhiteSpace($failure)){throw $failure}
Write-Host ('P6B_T36_MATRIX_RESULT: PASS; points=16; assertions='+$script:AssertionCount)
) ($Label+': HGC events journal SHA-256 verified')
}
function Assert-T36NoRetry {
 param([string]$CaseRoot,[string]$Label,$Active)
 $events=Get-T36HgcEvents $CaseRoot
 $intent=@($events|Where-Object{[string]$_.EventType -eq 'ProcessLaunchIntentCommitted'})
 Assert-T36 ($intent.Count -eq 1) ($Label+': exactly one durable ProcessLaunchIntentCommitted event')
 Assert-T36 ([string]$Active.ProcessExecutionId -match '^[0-9a-f]{32}$') ($Label+': original ProcessExecutionId is canonical')
 Assert-T36 ([string]$Active.ProcessPrepareMessageId -match '^[0-9a-f]{32}$') ($Label+': original PrepareMessageId is canonical')
 $auth=@($events|Where-Object{[string]$_.EventType -eq 'ResumeAuthorizationCommitted'})
 Assert-T36 ($auth.Count -le 1) ($Label+': no duplicate authorization/DispatchId')
 if($auth.Count -eq 1){Assert-T36 ([string]$auth[0].DispatchId -eq [string]$Active.ProcessDispatchId) ($Label+': original one-use DispatchId persists')}
 Assert-T36 ([int](Get-T36Property $Active 'ResumeAuthorizationCommitCount' 0) -in @(0,1)) ($Label+': authorization count remains zero or one')
}
# T36_RUNNER_IMPLEMENTATION

$workerContent = @'
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0
$configPath = $env:LOCALAI_P6B_WORKER_CONFIG_PATH
if ([string]::IsNullOrWhiteSpace($configPath) -or -not (Test-Path -LiteralPath $configPath -PathType Leaf)) { throw 'T36 worker configuration is missing.' }
$config = Get-Content -LiteralPath $configPath -Raw -Encoding UTF8 | ConvertFrom-Json
$script:T36CaseRoot = [IO.Path]::GetFullPath([string]$config.CaseRoot)
$workspaceRoot = [IO.Path]::GetFullPath([string]$config.WorkspaceRoot)
$hgcPath = Join-Path $env:GITHUB_WORKSPACE 'LocalAI\Launcher\Engine\Coordination\HostGenerationCoordinator.ps1'
if (-not (Test-Path -LiteralPath $hgcPath -PathType Leaf)) { throw 'Pinned HGC source is missing.' }
New-Item -ItemType Directory -Path $workspaceRoot -Force | Out-Null
. $hgcPath
# Retain the original HGC event writer before installing the instrumented wrapper.
$script:T36HgcOriginalJournalWriterCapturedBeforeWrapper=$false
$originalJournalEventCommand=Get-Command -Name Add-LocalAIHgcJournalEvent -CommandType Function -ErrorAction Stop
if($null -eq $originalJournalEventCommand -or $null -eq $originalJournalEventCommand.ScriptBlock){throw 'T36 original HGC journal event writer is missing or has no ScriptBlock after dot-sourcing.'}
$script:T36RealAddJournalEvent=$originalJournalEventCommand.ScriptBlock
if($null -eq $script:T36RealAddJournalEvent){throw 'T36 failed to retain the original HGC journal event writer ScriptBlock.'}
$script:T36HgcOriginalJournalWriterCapturedBeforeWrapper=$true
# Use a case-only provisioning SID distinct from the HGC's fixed SYSTEM ACL principal.
$script:T36ProvisioningSid = 'S-1-5-32-544'
$script:LocalAIHgcMutexName = 'Local\LocalAI.P6B.T36.' + [string]$config.CaseId
$script:T36AtomicWriteCount = 0
$script:T36EventWriteCount = 0
$script:T36JournalTracePath = Join-Path $script:T36CaseRoot 'hgc-journal-trace.jsonl'
function Write-T36JournalTrace {
 param([string]$Kind,[string]$Path)
 $record=[ordered]@{Kind=$Kind;Path=[IO.Path]::GetFullPath($Path);Sha256=(Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant();OccurredAt=(Get-Date).ToUniversalTime().ToString('o')}
 $json=ConvertTo-Json -InputObject $record -Compress
 $bytes=(New-Object Text.UTF8Encoding($false)).GetBytes($json+[Environment]::NewLine)
 $stream=New-Object IO.FileStream($script:T36JournalTracePath,[IO.FileMode]::Append,[IO.FileAccess]::Write,[IO.FileShare]::Read)
 try{$stream.Write($bytes,0,$bytes.Length);$stream.Flush($true)}finally{$stream.Dispose()}
}
function Get-LocalAIHgcEnrollmentTrust {
 param([Parameter(Mandatory=$true)][string]$WorkspaceRoot)
 $identity=Get-LocalAIHgcCurrentIdentity;$provisioningSid=$script:T36ProvisioningSid
 if([string]$identity.OwnerSid -eq $provisioningSid){$provisioningSid='S-1-5-32-544'}
 $script:T36ProvisioningSid=$provisioningSid
 $script:LocalAIHgcCurrentHostId=[string]$identity.HostId
 $script:LocalAIHgcCurrentOwnerSid=[string]$identity.OwnerSid
 $script:LocalAIHgcProvisioningPrincipalSid=$provisioningSid
 return [pscustomobject]@{Trust=[pscustomobject]@{SchemaVersion=1;TrustId='LOCALAI_COORDINATION_RELEASE_TRUST_CI'};Enrollment=[pscustomobject]@{SchemaVersion=1;CoordinatorName='LocalAI.HostGenerationCoordinator.v1'};EnrollmentPath='';OwnerSid=[string]$identity.OwnerSid;ProvisioningPrincipalSid=$provisioningSid;Identity=$identity}
}
function Get-LocalAIHgcJournalRoot {
 param([Parameter(Mandatory=$true)][string]$ProvisioningPrincipalSid)
 $base=Join-Path $script:T36CaseRoot 'hgc';$journalRoot=Join-Path $base 'Journal'
 New-Item -ItemType Directory -Path $journalRoot -Force|Out-Null
 $rootManifestPath=Join-Path $base 'coordinator-root.json';$activePath=Join-Path $journalRoot 'active.json'
 if(-not(Test-Path -LiteralPath $rootManifestPath -PathType Leaf)){
  $rootManifest=[pscustomobject]@{SchemaVersion=1;CoordinatorName='LocalAI.HostGenerationCoordinator.v1';HostId=[string]$script:LocalAIHgcCurrentHostId;OwnerSid=[string]$script:LocalAIHgcCurrentOwnerSid;ProvisioningPrincipalSid=[string]$ProvisioningPrincipalSid}
  [IO.File]::WriteAllText($rootManifestPath,(ConvertTo-Json -InputObject $rootManifest -Depth 8),(New-Object Text.UTF8Encoding($false)))
 }
 if(-not(Test-Path -LiteralPath $activePath -PathType Leaf)){
  $active=[pscustomobject]@{SchemaVersion=1;State='Free';HostId=[string]$script:LocalAIHgcCurrentHostId;OwnerSid=[string]$script:LocalAIHgcCurrentOwnerSid}
  [IO.File]::WriteAllText($activePath,(ConvertTo-Json -InputObject $active -Depth 16),(New-Object Text.UTF8Encoding($false)))
 }
 return $journalRoot
}
function Open-LocalAIHgcVerifiedMutex {
 param([Parameter(Mandatory=$true)]$EnrollmentContext)
 return [System.Threading.Mutex]::new($false,$script:LocalAIHgcMutexName)
}
function Test-LocalAIHgcExplicitAcl {
 param([string]$Path,[string]$ExpectedOwnerSid,[hashtable]$ExpectedRights)
 return $true
}
function Test-LocalAIHgcJournalFileAcl {
 param([string]$Path,[string]$OwnerSid,[string]$ProvisioningPrincipalSid)
 # Match the production verifier's output contract: validation stub emits no pipeline object.
}
function Get-T36Property {
 param($Object,[string]$Name,$Default=$null)
 if($null -eq $Object){return $Default}
 $property=$Object.PSObject.Properties[$Name]
 if($null -eq $property){return $Default}
 return $property.Value
}
$script:T36AtomicWriteFailure=$null
$script:T36AtomicReplaceCalls=New-Object System.Collections.ArrayList
$script:T36HgcSourcePath=[IO.Path]::GetFullPath($hgcPath)
$script:T36HgcSourceSha256=(Get-FileHash -LiteralPath $script:T36HgcSourcePath -Algorithm SHA256).Hash.ToLowerInvariant()
$script:T36HgcSourceRelativePath='LocalAI/Launcher/Engine/Coordination/HostGenerationCoordinator.ps1'
$hgcGitBlobShaOutput=& git -C $env:GITHUB_WORKSPACE hash-object -- $script:T36HgcSourceRelativePath
$hgcGitBlobShaExitCode=[int]$LASTEXITCODE
$script:T36HgcSourceGitBlobSha1=([string]$hgcGitBlobShaOutput).Trim().ToLowerInvariant()
if($hgcGitBlobShaExitCode -ne 0){throw('T36 git hash-object failed for pinned HGC source; exit='+$hgcGitBlobShaExitCode)}
if($script:T36HgcSourceGitBlobSha1 -notmatch '^[0-9a-f]{40}$'){throw('T36 git hash-object returned malformed HGC blob SHA-1: '+$script:T36HgcSourceGitBlobSha1)}
if($script:T36HgcSourceGitBlobSha1 -ne 'b51c2d41e1f39246e45fa6e210ba556e18d27d5c'){throw('T36 HGC Git blob SHA-1 differs from the pinned dependency: '+$script:T36HgcSourceGitBlobSha1)}
Write-Host ('T36_HGC_SOURCE_IDENTITY: gitBlobSha1='+$script:T36HgcSourceGitBlobSha1+'; sourceSha256='+$script:T36HgcSourceSha256)
$script:T36HgcReplaceLine=494
$script:T36HgcReplaceLineText=[IO.File]::ReadAllLines($script:T36HgcSourcePath)[$script:T36HgcReplaceLine-1]
if($script:T36HgcReplaceLineText -notmatch '^\s*\[System\.IO\.File\]::Replace\(\$temporaryPath,\$Path,\[System\.Management\.Automation\.Language\.NullString\]::Value\)\s*$'){throw 'T36 HGC File.Replace call-site does not match the pinned NullString.Value three-argument expression.'}
function Get-T36ReplacePathFacts {
 param([Parameter(Mandatory=$true)][string]$Value)
 $full=[System.IO.Path]::GetFullPath($Value)
 $root=[System.IO.Path]::GetPathRoot($full)
 $parent=[System.IO.Path]::GetDirectoryName($full)
 if([string]::IsNullOrWhiteSpace($parent)){throw('T36 could not resolve the parent directory for HGC File.Replace path: '+$full)}
 $exists=[bool][System.IO.File]::Exists($full)
 $parentExists=[bool][System.IO.Directory]::Exists($parent)
 if(-not $parentExists){throw('T36 HGC File.Replace parent directory does not exist: '+$parent)}
 return [pscustomobject]@{Value=[string]$Value;Length=[int]$Value.Length;RuntimeType=[string]$Value.GetType().FullName;FullPath=$full;PathRoot=$root;ParentPath=$parent;LeafExists=$exists;ParentDirectoryExists=$parentExists}
}
$captureAction={
 try{
  $frames=@(Get-PSCallStack)
  $functionFrameFound=[bool](@($frames|Where-Object{[string]$_.FunctionName -eq 'Write-LocalAIHgcAtomicJson'}).Count -gt 0)
  if(-not $functionFrameFound){throw 'Breakpoint call stack did not identify the live HGC writer function frame.'}
  $sourceValue=Get-Variable -Name 'temporaryPath' -ValueOnly -ErrorAction Stop
  $destinationValue=Get-Variable -Name 'Path' -ValueOnly -ErrorAction Stop
  if($null -eq $sourceValue -or $null -eq $destinationValue){throw 'HGC call-site local argument resolved to null.'}
  $source=Get-T36ReplacePathFacts -Value ([string]$sourceValue)
  $destination=Get-T36ReplacePathFacts -Value ([string]$destinationValue)
  $callStack=@($frames|ForEach-Object{[string]$_.FunctionName+'|'+[string]$_.ScriptName+'|'+[string]$_.ScriptLineNumber})
  $call=[pscustomobject]@{
   CaptureStatus='Captured';CaptureMechanism='WindowsPowerShell5.1 Set-PSBreakpoint line Action';LocalArgumentAccessConfirmed=$true
   FunctionName='Write-LocalAIHgcAtomicJson';FunctionFrameFound=$functionFrameFound
   CallSequence=[int]($script:T36AtomicReplaceCalls.Count+1);CapturedAtUtc=(Get-Date).ToUniversalTime().ToString('o');CallStack=$callStack
   HgcSourcePath=$script:T36HgcSourcePath;HgcSourceRelativePath=$script:T36HgcSourceRelativePath;HgcSourceGitBlobSha1=$script:T36HgcSourceGitBlobSha1;HgcSourceSha256=$script:T36HgcSourceSha256;HgcCallSiteLine=494;HgcCallSiteText=$script:T36HgcReplaceLineText
   TemporarySourcePath=$source.Value;TemporarySourcePathLength=$source.Length;TemporarySourcePathType=$source.RuntimeType
   TemporarySourceFullPath=$source.FullPath;TemporarySourcePathRoot=$source.PathRoot;TemporarySourceParentPath=$source.ParentPath
   TemporarySourceExists=$source.LeafExists;TemporarySourceParentExists=$source.ParentDirectoryExists
   DestinationPath=$destination.Value;DestinationPathLength=$destination.Length;DestinationPathType=$destination.RuntimeType
   DestinationFullPath=$destination.FullPath;DestinationPathRoot=$destination.PathRoot;DestinationParentPath=$destination.ParentPath
   DestinationFileExists=$destination.LeafExists;DestinationParentExists=$destination.ParentDirectoryExists
   BackupPathArgumentIndex=2;BackupPathExpression='[System.Management.Automation.Language.NullString]::Value';BackupPathExpressionRuntimeType='System.Management.Automation.Language.NullString';BackupPathBindingEvidence='Disposable Windows PowerShell 5.1 File.Replace control; pre-call breakpoint does not observe the evaluated argument'
  }
  $script:T36AtomicWriteCount++
 }catch{
  $call=[pscustomobject]@{
   CaptureStatus='LocalArgumentCaptureFailed';CaptureMechanism='WindowsPowerShell5.1 Set-PSBreakpoint line Action'
   LocalArgumentAccessConfirmed=$false;FunctionName='Write-LocalAIHgcAtomicJson'
   CallSequence=[int]($script:T36AtomicReplaceCalls.Count+1);CapturedAtUtc=(Get-Date).ToUniversalTime().ToString('o')
   HgcSourcePath=$script:T36HgcSourcePath;HgcSourceRelativePath=$script:T36HgcSourceRelativePath;HgcSourceGitBlobSha1=$script:T36HgcSourceGitBlobSha1;HgcSourceSha256=$script:T36HgcSourceSha256;HgcCallSiteLine=494;HgcCallSiteText=$script:T36HgcReplaceLineText
   CaptureErrorType=[string]$_.Exception.GetType().FullName;CaptureError=[string]$_.Exception.ToString()
  }
 }
 [void]$script:T36AtomicReplaceCalls.Add($call)
 $script:T36AtomicWriteFailure=$call
}
$script:T36AtomicReplaceBreakpoint=Set-PSBreakpoint -Script $script:T36HgcSourcePath -Line $script:T36HgcReplaceLine -Action $captureAction -ErrorAction Stop
if($null -eq $script:T36AtomicReplaceBreakpoint){throw 'T36 could not install the HGC File.Replace line breakpoint.'}
function Add-LocalAIHgcJournalEvent {
 param([Parameter(Mandatory=$true)][string]$JournalRoot,[Parameter(Mandatory=$true)]$Event)
 if(-not [bool]$script:T36HgcOriginalJournalWriterCapturedBeforeWrapper -or $null -eq $script:T36RealAddJournalEvent){throw 'T36 original HGC journal event writer was not captured before instrumented replacement.'}
 & $script:T36RealAddJournalEvent -JournalRoot $JournalRoot -Event $Event
 $script:T36EventWriteCount++
 Write-T36JournalTrace -Kind 'HgcEventAppendFlushed' -Path (Join-Path $JournalRoot 'events.jsonl')
}
function Get-T36ActiveJournal {$path=Join-Path (Join-Path $script:T36CaseRoot 'hgc') 'Journal\active.json';if(-not(Test-Path -LiteralPath $path -PathType Leaf)){return $null};return(Get-Content -LiteralPath $path -Raw -Encoding UTF8|ConvertFrom-Json)}

function Get-T36ProcessBrokerSchemaDefaults {
 return [ordered]@{
  ProcessLaunchIntentState='NotStarted';ProcessExecutionId='';WorkloadId='';ProcessAttemptId=''
  ProcessPrepareMessageId='';ProcessLaunchIntent=$null;ProcessLaunchIntentSha256='';ProcessLaunchIntentEventId=''
  ProcessStartCount=0;ProcessCreatedCount=0;ProcessStartedInJob=$null;ProcessRecordSha256=''
  BrokerGlobalProcessStartCount=0;BrokerGlobalProcessCreatedCount=0;ObserverTransferred=$false
  ObserverAccessMask=0;ProcessStartedInJobEventId=''
  ResumeAuthorizationCommitCount=0;PreviousSuspendCount=0;BrokerResumeThreadApiEntryCount=0
  BrokerResumeThreadApiReturnCount=0;ProcessResumedCount=0;ProcessDispatchId='';BrokerInstanceId=''
  BrokerPid=0;BrokerCreationFileTimeUtc=0;ResumeAuthorizationCommitted=$false;ResumeAuthorizationEventId=''
  ResumeBoundaryRecorded=$false;ResumeBoundaryRecordedEventId='';ResumeBoundaryRecordedSha256='';BrokerResumeResultSha256=''
  GenerationPermitted=$false;GenerationPermitIssued=$false;P6BRequired=$true
  ProcessTerminalEvidence=$null;ProcessTerminalEvidenceSha256='';ProcessTerminalEvidenceEventId=''
  ProcessChildExited=$false;ProcessExitCode=$null;ProcessSpoolEvidence=$null;ProcessLaunchNotAcceptedEventId=''
  BrokerNotAcceptedProofSha256='';LastHgcRecoveryEventId='';ProcessFixtureCompletionEventId=''
  LastProcessBrokerFailureEventId=''
 }
}
function Assert-T36InitialProcessBrokerSchema {
 param([Parameter(Mandatory=$true)]$Active)
 if($null -eq $Active){throw 'T36 initial active journal is missing immediately after lease admission.'}
 if([int]$Active.SchemaVersion -ne 1){throw ('T36 initial active SchemaVersion must remain 1; actual='+[string]$Active.SchemaVersion)}
 $defaults=Get-T36ProcessBrokerSchemaDefaults
 if($defaults.Count -ne 46){throw ('T36 harness schema inventory must contain exactly 46 fields; actual='+$defaults.Count)}
 foreach($name in @($defaults.Keys)){
  $property=$Active.PSObject.Properties[[string]$name]
  if($null -eq $property){throw ('T36 initial active journal is missing ProcessBroker schema property: '+[string]$name)}
  $expected=$defaults[$name];$actual=$property.Value
  if($null -eq $expected){
   if($null -ne $actual){throw ('T36 initial active property must be null: '+[string]$name)}
  }elseif($expected -is [string]){
   if($actual -isnot [string] -or [string]$actual -cne [string]$expected){throw ('T36 initial active string default mismatch: '+[string]$name)}
  }elseif($expected -is [bool]){
   if($actual -isnot [bool] -or [bool]$actual -ne [bool]$expected){throw ('T36 initial active Boolean default mismatch: '+[string]$name)}
  }else{
   if($null -eq $actual -or $actual -is [bool]){throw ('T36 initial active numeric default has the wrong type: '+[string]$name)}
   try{$actualNumber=[Int64]$actual}catch{throw ('T36 initial active numeric default is not numeric: '+[string]$name)}
   if($actualNumber -ne [Int64]$expected){throw ('T36 initial active numeric default mismatch: '+[string]$name)}
  }
 }
 $sourceText=Get-Content -LiteralPath $hgcPath -Raw -Encoding UTF8
 $constructorMatch=[regex]::Match($sourceText,'(?s)\$newState\s*=\s*\[pscustomobject\]@\{(.*?)\r?\n\s{8}\}')
 if(-not $constructorMatch.Success){throw 'T36 could not locate the initial HGC $newState constructor for source-level schema verification.'}
 $constructorNames=@([regex]::Matches($constructorMatch.Groups[1].Value,'(?:^|[;\r\n])\s*([A-Za-z_]\w*)\s*=')|ForEach-Object{$_.Groups[1].Value})
 foreach($name in @($defaults.Keys)){
  $declared=@($constructorNames|Where-Object{$_ -ceq [string]$name}).Count
  if($declared -ne 1){throw ('T36 HGC initial constructor must declare '+[string]$name+' exactly once; actual='+$declared)}
 }
 $assignmentMatches=[regex]::Matches($sourceText,'(?im)\$(?:active|unresolved)\.([A-Za-z_]\w*)\s*=')
 $lifecycleNames=@($assignmentMatches|ForEach-Object{$_.Groups[1].Value}|Where-Object{
  $_ -match '^(Process|Workload|Broker|Observer|Resume|Previous|LastProcess)' -or
  $_ -in @('GenerationPermitted','GenerationPermitIssued','P6BRequired','LastHgcRecoveryEventId')
 }|Where-Object{$_ -ne 'ProcessCreationFileTimeUtc'}|Sort-Object -Unique)
 $unexpected=@($lifecycleNames|Where-Object{$defaults.Keys -notcontains $_})
 $missing=@($defaults.Keys|Where-Object{$lifecycleNames -notcontains $_})
 if($unexpected.Count -gt 0){throw ('T36 HGC lifecycle writes fields outside the approved ProcessBroker schema: '+($unexpected -join ','))}
 if($missing.Count -gt 0){throw ('T36 HGC lifecycle writes are not fully represented in initial constructor: '+($missing -join ','))}
 return [pscustomobject]@{Verified=$true;Count=[int]$defaults.Count;Names=@($defaults.Keys)}
}
$script:T36InitialProcessBrokerSchemaEvidence=$null
function Write-T36WorkerResult {
 param([Parameter(Mandatory=$true)]$Value)
 $path=[IO.Path]::GetFullPath([string]$config.ResultPath);$json=ConvertTo-Json -InputObject $Value -Depth 40
 $bytes=(New-Object Text.UTF8Encoding($false)).GetBytes($json)
 $stream=New-Object IO.FileStream($path,[IO.FileMode]::Create,[IO.FileAccess]::Write,[IO.FileShare]::Read)
 try{$stream.Write($bytes,0,$bytes.Length);$stream.Flush($true)}finally{$stream.Dispose()}
}
try {
 $action=[string]$config.Action
 if($action -eq 'Fixture'){
  $origin=[pscustomobject]@{OriginKind='InteractiveRequest';RequestId=[Guid]::NewGuid().ToString('N');WorkspaceId=[string]$config.CaseId;ConversationId=[string]$config.CaseId;TurnId=[string]$config.CaseId}
  $admission=Acquire-LocalAIInteractiveGenerationLease -WorkspaceRoot $workspaceRoot -Origin $origin -PayloadSha256 ('0'*64)
  if([string]$admission.Status -ne 'Admitted'){throw('HGC fixture lease admission failed: '+[string]$admission.Reason)}
  $script:T36InitialProcessBrokerSchemaEvidence=Assert-T36InitialProcessBrokerSchema -Active (Get-T36ActiveJournal)
  $fixture=Invoke-LocalAIHgcNoInferenceBrokerFixtureInternal -Lease $admission.Lease -FixtureId ([string]$config.FixtureId) -ExpectedBrokerInstanceId ([string]$config.BrokerInstanceId)
  $active=Get-T36ActiveJournal
  Write-T36WorkerResult ([pscustomobject]@{
   Status='FixtureReturned';FixtureStatus=[string]$fixture.Status
   ProcessExecutionId=[string]$fixture.ProcessExecutionId;PrepareMessageId=[string]$fixture.PrepareMessageId
   DispatchId=[string]$fixture.DispatchId;BrokerInstanceId=[string]$fixture.BrokerInstanceId
   ResumePreviousSuspendCount=[int]$fixture.ResumeResult.PreviousSuspendCount
   ActiveState=[string]$active.State;ProcessLaunchIntentState=[string]$active.ProcessLaunchIntentState
   HgcAtomicWriteCount=[int]$script:T36AtomicWriteCount;HgcJournalEventWriteCount=[int]$script:T36EventWriteCount
   AtomicWriteFailure=$script:T36AtomicWriteFailure;AtomicReplaceCallCount=[int]$script:T36AtomicReplaceCalls.Count
   AtomicReplaceCalls=@($script:T36AtomicReplaceCalls.ToArray())
   GenerationPermitted=[bool]$active.GenerationPermitted;GenerationPermitIssued=[bool]$active.GenerationPermitIssued;P6BRequired=[bool]$active.P6BRequired
  })
  exit 0
 }
 elseif($action -eq 'Recovery'){
  $recovery=Connect-LocalAIHgcProcessBrokerRecoveryInternal -WorkspaceRoot $workspaceRoot -ExpectedBrokerInstanceId ([string]$config.BrokerInstanceId) -ProcessExecutionId ([string]$config.ProcessExecutionId) -PrepareMessageId ([string]$config.PrepareMessageId) -ProcessRecordSha256 ([string]$config.ProcessRecordSha256)
  $active=Get-T36ActiveJournal
  if([string]$recovery.Status -eq 'PrepareNotAcceptedReconciled'){
   Write-T36WorkerResult ([pscustomobject]@{
    Status=[string]$recovery.Status;ProcessExecutionId=[string]$recovery.ProcessExecutionId;LeaseReleased=[bool]$recovery.LeaseReleased
    ProcessStartCount=[int]$recovery.ProcessStartCount;ProcessCreatedCount=[int]$recovery.ProcessCreatedCount
    ActiveState=[string]$active.State;ProcessLaunchIntentState=[string]$active.ProcessLaunchIntentState
    GenerationPermitted=[bool]$active.GenerationPermitted;GenerationPermitIssued=[bool]$active.GenerationPermitIssued;P6BRequired=[bool]$active.P6BRequired
    HgcAtomicWriteCount=[int]$script:T36AtomicWriteCount;HgcJournalEventWriteCount=[int]$script:T36EventWriteCount
   AtomicWriteFailure=$script:T36AtomicWriteFailure;AtomicReplaceCallCount=[int]$script:T36AtomicReplaceCalls.Count
   AtomicReplaceCalls=@($script:T36AtomicReplaceCalls.ToArray())
   })
   exit 0
  }
  if([string]$recovery.Status -ne 'ReattachedToSameLiveBroker'){throw('Unexpected HGC recovery status: '+[string]$recovery.Status)}
  $evidence=$recovery.WorkloadEvidence
  $observerIdentity=Get-LocalAIProcessBrokerObserverIdentity -ObserverHandle $recovery.Fixture.ObserverHandle
  $snapshot=[pscustomobject]@{
   Status='ReattachedToSameLiveBroker'
   BrokerInstanceId=[string]$recovery.Fixture.BrokerInstanceId
   ProcessExecutionId=[string]$recovery.Fixture.ProcessExecutionId;PrepareMessageId=[string]$recovery.Fixture.PrepareMessageId
   DispatchId=[string]$recovery.Fixture.DispatchId;ProcessRecordSha256=[string]$recovery.Fixture.ProcessRecordSha256
   ObserverProcessId=[int]$observerIdentity.ProcessId;ObserverCreationFileTimeUtc=[Int64]$observerIdentity.ProcessCreationFileTimeUtc
   RecordProcessId=[int]$recovery.Fixture.ProcessRecord.ProcessId;RecordCreationFileTimeUtc=[Int64]$recovery.Fixture.ProcessRecord.ProcessCreationFileTimeUtc
   NoPidReopen=[bool]$recovery.NoPidReopen;NoProcessScan=[bool]$recovery.NoProcessScan
   ResumeAuthorizationValidated=[bool]$evidence.ResumeAuthorizationValidated;ResumeCalled=[bool]$evidence.ResumeCalled
   ResumeThreadApiEntryCount=[int]$evidence.ResumeThreadApiEntryCount;ResumeThreadApiReturnCount=[int]$evidence.ResumeThreadApiReturnCount
   PreviousSuspendCount=[int]$evidence.PreviousSuspendCount;ProcessResumedCount=[int]$evidence.ProcessResumedCount
   TerminalDurable=[bool]$evidence.TerminalDurable;ActiveState=[string]$active.State
   ProcessLaunchIntentState=[string]$active.ProcessLaunchIntentState;ResumeAuthorizationCommitCount=[int]$active.ResumeAuthorizationCommitCount
   ActiveDispatchId=[string]$active.ProcessDispatchId;GenerationPermitted=[bool]$active.GenerationPermitted
   GenerationPermitIssued=[bool]$active.GenerationPermitIssued;P6BRequired=[bool]$active.P6BRequired
   HgcAtomicWriteCount=[int]$script:T36AtomicWriteCount;HgcJournalEventWriteCount=[int]$script:T36EventWriteCount
   AtomicWriteFailure=$script:T36AtomicWriteFailure;AtomicReplaceCallCount=[int]$script:T36AtomicReplaceCalls.Count
   AtomicReplaceCalls=@($script:T36AtomicReplaceCalls.ToArray())
  }
  if([bool]$config.CompleteAfterRecovery){
   $terminal=$null
   for($attempt=0;$attempt -lt 32;$attempt++){
    $candidate=Get-LocalAIHgcNoInferenceBrokerFixtureEvidenceInternal -Lease $recovery.Lease -Fixture $recovery.Fixture
    if([string]$candidate.Status -eq 'TerminalEvidenceReconciled'){$terminal=$candidate;break}
    if([string]$candidate.Status -ne 'BlockedUnresolved' -or [bool]$candidate.TerminalDurable){throw('Terminal evidence returned a non-retriable state: '+[string]$candidate.Status)}
    Start-Sleep -Milliseconds 300
   }
   if($null -eq $terminal){throw 'Broker did not produce durable terminal/descendant/output evidence within the bounded observation window.'}
   $completed=Complete-LocalAIHgcNoInferenceBrokerFixtureLeaseInternal -Lease $recovery.Lease -Fixture $recovery.Fixture -TerminalEvidence $terminal
   $after=Get-T36ActiveJournal
   $snapshot|Add-Member -NotePropertyName CompletionStatus -NotePropertyValue ([string]$completed.Status)
   $snapshot|Add-Member -NotePropertyName LeaseReleased -NotePropertyValue ([bool]$completed.LeaseReleased)
   $snapshot|Add-Member -NotePropertyName ActiveStateAfterCompletion -NotePropertyValue ([string]$after.State)
   $snapshot|Add-Member -NotePropertyName TerminalExitCode -NotePropertyValue ([int]$terminal.ExitCode)
   $snapshot|Add-Member -NotePropertyName TerminalJobActiveProcessCount -NotePropertyValue ([int]$terminal.Terminal.JobActiveProcessCount)
   $snapshot|Add-Member -NotePropertyName TerminalStdoutSha256 -NotePropertyValue ([string]$terminal.Terminal.Stdout.Sha256)
   $snapshot|Add-Member -NotePropertyName TerminalStderrSha256 -NotePropertyValue ([string]$terminal.Terminal.Stderr.Sha256)
   $snapshot|Add-Member -NotePropertyName TerminalStdoutPath -NotePropertyValue ([string]$terminal.Terminal.Stdout.Path)
   $snapshot|Add-Member -NotePropertyName TerminalStderrPath -NotePropertyValue ([string]$terminal.Terminal.Stderr.Path)
  }
  Write-T36WorkerResult $snapshot
  exit 0
 }
 else {throw('Unknown T36 worker action: '+$action)}
}
catch {
 $active=Get-T36ActiveJournal;$status='WorkerFailed'
 if($null -ne $active -and [string]$active.State -eq 'BlockedUnresolved'){$status='BlockedUnresolved'}
 $record=[pscustomobject]@{
  Status=$status;Error=[string]$_.Exception.Message
  HgcOriginalJournalWriterCapturedBeforeWrapper=[bool]$script:T36HgcOriginalJournalWriterCapturedBeforeWrapper
  ErrorType=[string]$_.Exception.GetType().FullName
  ErrorStackTrace=[string]$_.ScriptStackTrace
  ErrorPosition=[string]$_.InvocationInfo.PositionMessage
  ErrorExceptionText=[string]$_.Exception.ToString()
  ErrorInnerException=[string](Get-T36Property -Object $_.Exception.InnerException -Name 'Message' -Default '')
  AtomicWriteFailure=$script:T36AtomicWriteFailure
  AtomicReplaceCallCount=[int]$script:T36AtomicReplaceCalls.Count
  AtomicReplaceCalls=@($script:T36AtomicReplaceCalls.ToArray())
  ActiveState=[string](Get-T36Property -Object $active -Name 'State' -Default '')
  ProcessLaunchIntentState=[string](Get-T36Property -Object $active -Name 'ProcessLaunchIntentState' -Default '')
  ProcessExecutionId=[string](Get-T36Property -Object $active -Name 'ProcessExecutionId' -Default '')
  PrepareMessageId=[string](Get-T36Property -Object $active -Name 'ProcessPrepareMessageId' -Default '')
  ProcessRecordSha256=[string](Get-T36Property -Object $active -Name 'ProcessRecordSha256' -Default '')
  LastProcessBrokerFailureEventId=[string](Get-T36Property -Object $active -Name 'LastProcessBrokerFailureEventId' -Default '')
  InitialProcessBrokerSchemaVerified=[bool]($null -ne $script:T36InitialProcessBrokerSchemaEvidence -and [bool]$script:T36InitialProcessBrokerSchemaEvidence.Verified)
  InitialProcessBrokerSchemaCount=[int](Get-T36Property -Object $script:T36InitialProcessBrokerSchemaEvidence -Name 'Count' -Default 0)
  InitialProcessBrokerSchemaNames=@(Get-T36Property -Object $script:T36InitialProcessBrokerSchemaEvidence -Name 'Names' -Default @())
  DispatchId=[string](Get-T36Property -Object $active -Name 'ProcessDispatchId' -Default '')
  ResumeAuthorizationCommitCount=[int](Get-T36Property -Object $active -Name 'ResumeAuthorizationCommitCount' -Default 0)
  GenerationPermitted=[bool](Get-T36Property -Object $active -Name 'GenerationPermitted' -Default $false)
  GenerationPermitIssued=[bool](Get-T36Property -Object $active -Name 'GenerationPermitIssued' -Default $false)
  P6BRequired=[bool](Get-T36Property -Object $active -Name 'P6BRequired' -Default $true)
  HgcAtomicWriteCount=[int]$script:T36AtomicWriteCount;HgcJournalEventWriteCount=[int]$script:T36EventWriteCount
 }
 Write-T36WorkerResult $record
 exit 0
}
'@
function Get-T36BrokerManagedBoundaries {param([string]$CaseRoot);return @((Get-T36NativeEvents $CaseRoot)|Where-Object{[string]$_.event -eq 'BrokerManagedBoundary'})}
function Get-T36BoundaryNames {param([string]$CaseRoot);return @((Get-T36BrokerManagedBoundaries $CaseRoot)|ForEach-Object{[string]$_.boundary})}
function Assert-T36BrokerFaultJournal {
 param([int]$Point,[string]$CaseRoot,$Active,$Broker)
 $types=@((Get-T36BrokerEvents $CaseRoot)|ForEach-Object{[string]$_.EventType})
 $native=Get-T36NativeEvents $CaseRoot
 $create=@($native|Where-Object{[string]$_.event -eq 'CreateProcessWNativeResultCaptured'})
 $resume=@($native|Where-Object{[string]$_.event -eq 'ResumeThreadShimNativeResultCaptured'})
 $createEntry=@($native|Where-Object{[string]$_.event -eq 'CreateProcessWShimEntered'})
 $resumeEntry=@($native|Where-Object{[string]$_.event -eq 'ResumeThreadShimEntered'})
 $boundaries=Get-T36BoundaryNames $CaseRoot
 Assert-T36 ($createEntry.Count -eq $(if($Point -eq 1){0}else{1})) ("Broker point "+$Point+": CreateProcessW shim entry count exact")
 Assert-T36 ($create.Count -eq $(if($Point -eq 1){0}else{1})) ("Broker point "+$Point+": native CreateProcessW result count exact")
 Assert-T36 ($resumeEntry.Count -eq $(if($Point -ge 7){1}else{0})) ("Broker point "+$Point+": ResumeThread shim entry count exact")
 Assert-T36 ($resume.Count -eq $(if($Point -ge 7){1}else{0})) ("Broker point "+$Point+": native ResumeThread result count exact")
 if($Point -ge 2){
  Assert-T36 ([int]$create[0].nativeSuccess -eq 1) ("Broker point "+$Point+": real CreateProcessW succeeded")
  Assert-T36 ([int]$create[0].processId -gt 0 -and [int]$create[0].threadId -gt 0 -and [Int64]$create[0].processCreationFileTimeUtc -gt 0) ("Broker point "+$Point+": exact native PID/TID/creation FILETIME captured")
  Assert-T36 ([Int64]$create[0].controllerObserverHandle -gt 0 -and [int]$create[0].controllerObserverDuplicateError -eq 0 -and [int]$create[0].identityEvidenceValid -eq 1) ("Broker point "+$Point+": exact restricted observer and identity evidence valid")
  Assert-T36 ($boundaries -contains 'CreateProcessWNativeResultCapturedAndReturnHeld') ("Broker point "+$Point+": native result held before ProcessFactory return")
 }
 if($Point -eq 1){Assert-T36 (-not ($types -contains 'ProcessCreateCallEntered')) 'Broker point 1: no CreateProcessW entry'}
 elseif($Point -eq 2){
  Assert-T36 ($types -contains 'ProcessCreateNativeResultHeldBeforeManagedReturn') 'Broker point 2: Broker recorded native result-held state'
  Assert-T36 (-not ($boundaries -contains 'CreateProcessWNativeResultReturnedToProcessFactoryBeforeVerification')) 'Broker point 2: result not returned to ProcessFactory'
  Assert-T36 (-not ($types -contains 'ProcessStartedInJobCommitted')) 'Broker point 2: ProcessStartedInJob not committed'
  Assert-T36 (-not (Test-Path -LiteralPath (Join-Path $Broker.Root ([string]$Active.ProcessExecutionId+'.process-started.json')) -PathType Leaf)) 'Broker point 2: ProcessStartedInJob file absent'
 }elseif($Point -eq 3){
  Assert-T36 ($boundaries -contains 'CreateProcessWNativeResultReturnedToProcessFactoryBeforeVerification') 'Broker point 3: native result returned to ProcessFactory'
  Assert-T36 ($types -contains 'ProcessCreateCallReturned') 'Broker point 3: Broker observed CreateProcessW return'
  Assert-T36 (-not ($types -contains 'ProcessStartedInJobCommitted')) 'Broker point 3: Job/record verification uncommitted'
 }elseif($Point -eq 4){
  Assert-T36 ($types -contains 'ProcessStartedInJobCommitted') 'Broker point 4: ProcessStartedInJob committed'
  Assert-T36 (-not [bool](Get-T36Property $Active 'ObserverTransferred' $false)) 'Broker point 4: observer handoff not accepted by HGC'
 }elseif($Point -eq 5){
  Assert-T36 ($types -contains 'ProcessStartedInJobCommitted') 'Broker point 5: ProcessStartedInJob committed'
  Assert-T36 ([bool]$Active.ObserverTransferred) 'Broker point 5: HGC durably accepted observer handoff'
  Assert-T36 ([int]$Active.ResumeAuthorizationCommitCount -eq 0) 'Broker point 5: no resume authorization'
 }elseif($Point -eq 6){
  Assert-T36 ([int]$Active.ResumeAuthorizationCommitCount -eq 1 -and [string]$Active.ProcessDispatchId -match '^[0-9a-f]{32}$') 'Broker point 6: exactly one durable HGC authorization/DispatchId'
  Assert-T36 (-not ($types -contains 'ResumeBoundaryRecordedValidated')) 'Broker point 6: Broker had not validated acknowledgement'
  Assert-T36 ($resume.Count -eq 0) 'Broker point 6: ResumeThread not called'
 }elseif($Point -eq 7){
  Assert-T36 ([int]$resume[0].nativeSuccess -eq 1 -and [UInt32]$resume[0].previousSuspendCount -eq 1) 'Broker point 7: real ResumeThread succeeded, previous suspend count one'
  Assert-T36 ([int]$resume[0].processId -gt 0 -and [int]$resume[0].threadId -gt 0 -and [int]$resume[0].identityEvidenceValid -eq 1) 'Broker point 7: exact PID/TID evidence valid'
  Assert-T36 ($boundaries -contains 'ResumeThreadNativeResultCapturedAndReturnHeld') 'Broker point 7: result held before ProcessFactory received it'
  Assert-T36 (-not ($boundaries -contains 'ResumeThreadNativeResultReturnedToProcessFactoryBeforeBrokerEvidence')) 'Broker point 7: result not yet returned to ProcessFactory'
  Assert-T36 (-not ($types -contains 'ResumeThreadApiReturned')) 'Broker point 7: durable Broker return evidence absent'
 }elseif($Point -eq 8){
  Assert-T36 ([int]$resume[0].nativeSuccess -eq 1 -and [UInt32]$resume[0].previousSuspendCount -eq 1) 'Broker point 8: real ResumeThread succeeded, previous suspend count one'
  Assert-T36 ($boundaries -contains 'ResumeThreadNativeResultReturnedToProcessFactoryBeforeBrokerEvidence') 'Broker point 8: result returned to ProcessFactory'
  Assert-T36 (-not ($types -contains 'ResumeThreadApiReturned')) 'Broker point 8: durable Broker return evidence absent'
 }elseif($Point -eq 9){
  Assert-T36 ([int]$resume[0].nativeSuccess -eq 1 -and [UInt32]$resume[0].previousSuspendCount -eq 1) 'Broker point 9: real ResumeThread succeeded, previous suspend count one'
  Assert-T36 ($types -contains 'ResumeThreadApiReturned') 'Broker point 9: Broker return evidence committed'
  Assert-T36 (-not ($types -contains 'ProcessTerminalEvidenceCommitted')) 'Broker point 9: terminal commit absent'
  Assert-T36 (-not (Test-Path -LiteralPath (Join-Path $Broker.Root ([string]$Active.ProcessExecutionId+'.terminal.json')) -PathType Leaf)) 'Broker point 9: terminal record absent'
 }
 if($Point -ge 7){
  Assert-T36 ([int]$Active.ResumeAuthorizationCommitCount -eq 1) ("Broker point "+$Point+": exactly one authorization durable")
  Assert-T36 ([string]$Active.ProcessDispatchId -match '^[0-9a-f]{32}$') ("Broker point "+$Point+": original DispatchId canonical")
 }
}
function Get-T36EvidenceHashes {
 param([string]$CaseRoot,[string]$BrokerRoot)
 $paths=@((Join-Path $CaseRoot 'native-boundary-evidence.jsonl'),(Join-Path $BrokerRoot 'broker-events.jsonl'),(Join-Path (Join-Path $CaseRoot 'hgc') 'Journal\active.json'),(Join-Path (Join-Path $CaseRoot 'hgc') 'Journal\events.jsonl'),(Join-Path $CaseRoot 'hgc-journal-trace.jsonl'))
 $active=Read-JsonFile (Join-Path (Join-Path $CaseRoot 'hgc') 'Journal\active.json')
 $execution=[string](Get-T36Property $active 'ProcessExecutionId' '')
 if($execution -match '^[0-9a-f]{32}'){
  $paths+=Join-Path $BrokerRoot ($execution+'.process-started.json');$paths+=Join-Path $BrokerRoot ($execution+'.terminal.json')
  $spool=Join-Path (Join-Path $BrokerRoot 'spool') $execution;$paths+=Join-Path $spool 'stdout.bin';$paths+=Join-Path $spool 'stderr.bin'
 }
 $items=@()
 foreach($path in $paths){$exists=Test-Path -LiteralPath $path -PathType Leaf;$items+=[pscustomobject]@{Path=$path;Exists=[bool]$exists;Sha256=$(if($exists){Get-FileSha256 $path}else{'ABSENT'})}}
 return ,$items
}
function Invoke-T36BrokerCrashPoint {
 param([Parameter(Mandatory=$true)][ValidateRange(1,9)][int]$Point)
 $start=$script:AssertionCount;$phase='Broker-loss';$case=New-T36CaseRoot -Point $Point -Phase $phase
 $shim=$null;$broker=$null;$child=$null
 try{
  $shim=Compile-T36Shim -CaseRoot $case;Set-T36CaseEnvironment -CaseRoot $case -ShimPath $shim.Path
  $broker=Start-T36Broker -CaseRoot $case -ShimPath $shim.Path -FaultPoint $Point -HgcLossPoint 0
  $caseId=[Guid]::NewGuid().ToString('N')
  $fixture=Invoke-T36Worker -CaseRoot $case -CaseId $caseId -WorkspaceRoot (Join-Path $case 'workspace') -Action 'Fixture' -BrokerInstanceId $broker.InstanceId -FixtureId 'stdout-stderr-exit7' -TimeoutSeconds 50

  if($Point -eq 1){
   [void](Write-T36Point1Diagnostics -Label 'immediately after HGC worker return' -Broker $broker -Worker $fixture)
   Assert-T36 ($fixture.ExitCode -eq 0 -and $null -ne $fixture.Result) 'Broker point 1: HGC worker wrote its failure result'
   $brokerExitEvidence=$null;$brokerExitReadFailure=''
   try{$brokerExitEvidence=Get-T36ProcessTerminationEvidence -Process $broker.Process -CapturedHandle $broker.ProcessHandle -ExpectedProcessId $broker.Pid -HandleCapturePhase $broker.HandleCapturePhase -HandleCaptureHasExited $broker.HandleCaptureHasExited -TimeoutSeconds 20}
   catch{$brokerExitReadFailure=[string]$_.Exception.Message}
   $point1Diagnostics=Write-T36Point1Diagnostics -Label 'final state before any Broker cleanup' -Broker $broker -Worker $fixture -BrokerExitEvidence $brokerExitEvidence -BrokerExitReadFailure $brokerExitReadFailure
   $active=Get-T36Active -CaseRoot $case
   Assert-T36SafetyState -Active $active -Label 'Broker point 1'
   Assert-T36NoRetry -CaseRoot $case -Label 'Broker point 1' -Active $active
   Assert-T36 ([bool]$fixture.Result.InitialProcessBrokerSchemaVerified -and [int]$fixture.Result.InitialProcessBrokerSchemaCount -eq 46) 'Broker point 1: all 46 ProcessBroker properties were verified in persisted initial active JSON before fixture dispatch'
   Assert-T36 (@($fixture.Result.InitialProcessBrokerSchemaNames).Count -eq 46 -and @($fixture.Result.InitialProcessBrokerSchemaNames|Select-Object -Unique).Count -eq 46) 'Broker point 1: initial schema evidence contains 46 unique property names'
   Assert-T36 ([string]$active.ProcessLaunchIntentState -eq 'OutcomeUnknown') 'Broker point 1: durable HGC intent is unresolved after interrupted Prepare IPC'
   Assert-T36 ([string]$active.State -notin @('Free','RestoredVerified')) 'Broker point 1: no premature HGC/P6-A release'
   $point1Events=Get-T36HgcEvents $case
   $intentEvents=@($point1Events|Where-Object{[string]$_.EventType -eq 'ProcessLaunchIntentCommitted'})
   $unknownEvents=@($point1Events|Where-Object{[string]$_.EventType -eq 'ProcessBrokerInteractionOutcomeUnknown'})
   Assert-T36 ($intentEvents.Count -eq 1) 'Broker point 1: exactly one durable ProcessLaunchIntentCommitted event is available for lineage comparison'
   Assert-T36 ($unknownEvents.Count -eq 1) 'Broker point 1: exactly one durable ProcessBrokerInteractionOutcomeUnknown event was committed'
   $intentEvent=$intentEvents[0];$unknownEvent=$unknownEvents[0]
   Assert-T36 ([string]$active.ProcessLaunchIntentEventId -ceq [string]$intentEvent.EventId) 'Broker point 1: persisted active state identifies the exact committed intent EventId'
   Assert-T36 ([string]$intentEvent.ProcessExecutionId -ceq [string]$active.ProcessExecutionId -and [string]$intentEvent.MessageId -ceq [string]$active.ProcessPrepareMessageId) 'Broker point 1: intent event matches the exact persisted execution and Prepare message IDs'
   Assert-T36 ([string]$unknownEvent.ProcessExecutionId -ceq [string]$active.ProcessExecutionId -and [string]$unknownEvent.WorkloadId -ceq [string]$active.WorkloadId -and [string]$unknownEvent.AttemptId -ceq [string]$active.ProcessAttemptId -and [string]$unknownEvent.PrepareMessageId -ceq [string]$active.ProcessPrepareMessageId) 'Broker point 1: outcome-unknown event correlates to the exact execution/workload/attempt/Prepare lineage'
   Assert-T36 ([string]$unknownEvent.ProcessDispatchId -ceq [string]$active.ProcessDispatchId) 'Broker point 1: outcome-unknown event preserves the exact active ProcessDispatchId lineage'
   Assert-T36 ([string]$active.ProcessDispatchId -ceq '') 'Broker point 1: no DispatchId was allocated before CreateProcessW entry'
   Assert-T36 ([string]$active.LastProcessBrokerFailureEventId -ceq [string]$unknownEvent.EventId) 'Broker point 1: reloaded persisted active JSON contains the exact ProcessBrokerInteractionOutcomeUnknown EventId'
   Assert-T36 ([string]$fixture.Result.LastProcessBrokerFailureEventId -ceq [string]$unknownEvent.EventId) 'Broker point 1: worker readback independently reports the same persisted failure EventId'
   Assert-T36 ([bool]$fixture.Result.HgcOriginalJournalWriterCapturedBeforeWrapper) 'Broker point 1: original HGC journal event writer ScriptBlock captured before instrumented replacement'
   Assert-T36 ($point1Diagnostics.WorkerStatus -eq 'WorkerFailed') 'Broker point 1: HGC worker reports WorkerFailed, not a fabricated success'
   Assert-T36 (-not [string]::IsNullOrWhiteSpace($point1Diagnostics.WorkerError) -and $point1Diagnostics.WorkerError -ne '<missing>') 'Broker point 1: HGC worker supplied a non-empty exception message'
   $protocolSourcePath=Join-Path $script:CoordinationRoot 'ProcessBrokerProtocol.ps1'
   Assert-T36Point1IpcDisconnectProvenance -WorkerResult $fixture.Result -ProtocolSourcePath $protocolSourcePath
   $faultMarker='P6B_T36_BROKER_FAULT 1 DurableHgcIntentBeforeCreateProcessWEntry'
   $markerMatches=[regex]::Matches($point1Diagnostics.BrokerStderr,[regex]::Escape($faultMarker))
   Assert-T36 ($markerMatches.Count -eq 1) 'Broker point 1: exact Test-Fault marker appears once in Broker stderr'
   Assert-T36 $point1Diagnostics.BrokerHasExited 'Broker point 1: retained Broker Process object reports HasExited=true before cleanup'
   Assert-T36 ($null -ne $brokerExitEvidence) 'Broker point 1: retained Broker Process termination evidence was captured'
   Assert-T36 ($brokerExitEvidence.ProcessId -eq $broker.Pid -and $brokerExitEvidence.WaitForExitCompleted) 'Broker point 1: termination wait belongs to the exact retained Broker Process object and PID'
   Assert-T36 ($broker.HandleCaptureProcessId -eq $broker.Pid -and $broker.HandleCaptureHasExited -eq $false -and $broker.HandleCapturePhase -match 'while HasExited=false') 'Broker point 1: original process handle was captured while the exact Broker PID was alive'
   Assert-T36 ($broker.ProcessHandle -is [IntPtr] -and $broker.ProcessHandle -ne [IntPtr]::Zero) 'Broker point 1: cached original Process.Handle is non-zero and retained with the Process object'
   Assert-T36 ([UInt32]$brokerExitEvidence.HandleProcessId -eq [UInt32]$broker.Pid) 'Broker point 1: GetProcessId confirms the cached original Broker process handle belongs to the original Broker PID'
   Assert-T36 ($brokerExitEvidence.ExitCode -is [UInt32] -and $brokerExitEvidence.ExitCodeType -eq 'System.UInt32' -and $brokerExitEvidence.HasExited) 'Broker point 1: retained-handle query returned a concrete UInt32 after confirmed termination'
   Assert-T36 ([UInt32]$brokerExitEvidence.ExitCode -eq [UInt32]81) 'Broker point 1: GetExitCodeProcess on the retained Broker handle reports exact injected exit code 81'
   Assert-T36 ([string]$point1Diagnostics.BrokerExitCode -ceq '81' -and [string]$point1Diagnostics.BrokerExitCodeType -ceq 'System.UInt32' -and $point1Diagnostics.BrokerHasExited) 'Broker point 1: diagnostics read back retained-handle exit code 81, UInt32 type and HasExited=true'
   $native=Get-T36NativeEvents $case
   $createEntry=@($native|Where-Object{[string]$_.event -eq 'CreateProcessWShimEntered'})
   $createResult=@($native|Where-Object{[string]$_.event -eq 'CreateProcessWNativeResultCaptured'})
   Assert-T36 ($createEntry.Count -eq 0) 'Broker point 1: zero CreateProcessW native shim entries'
   Assert-T36 ($createResult.Count -eq 0) 'Broker point 1: zero CreateProcessW native results'
   $resumeEntry=@($native|Where-Object{[string]$_.event -eq 'ResumeThreadShimEntered'})
   $resumeResult=@($native|Where-Object{[string]$_.event -eq 'ResumeThreadShimNativeResultCaptured'})
   Assert-T36 ($resumeEntry.Count -eq 0) 'Broker point 1: zero ResumeThread native shim entries'
   Assert-T36 ($resumeResult.Count -eq 0) 'Broker point 1: zero ResumeThread native results'
   $brokerEvents=Get-T36BrokerEvents $case
   $createEvents=@($brokerEvents|Where-Object{[string]$_.EventType -in @('ProcessCreateCallEntered','ProcessCreateCallReturned','ProcessCreateNativeResultHeldBeforeManagedReturn')})
   Assert-T36 ($createEvents.Count -eq 0) 'Broker point 1: zero Broker process-create entry/return/result-held events'
   $processStartedEvents=@($brokerEvents|Where-Object{[string]$_.EventType -eq 'ProcessStartedInJobCommitted'})
   Assert-T36 ($processStartedEvents.Count -eq 0) 'Broker point 1: zero Broker ProcessStartedInJob observer-creation commits'
   $hgcObserverEvents=@($point1Events|Where-Object{[string]$_.EventType -eq 'ProcessStartedInJobMatched'})
   Assert-T36 ($hgcObserverEvents.Count -eq 0) 'Broker point 1: zero HGC ProcessStartedInJob observer-match events'
   $resumeBrokerEvents=@($brokerEvents|Where-Object{[string]$_.EventType -in @('ResumeBoundaryRecordedValidated','ResumeThreadNativeResultHeldBeforeManagedReturn','ResumeThreadApiEntered','ResumeThreadApiReturned')})
   Assert-T36 ($resumeBrokerEvents.Count -eq 0) 'Broker point 1: zero Broker resume-boundary/native-entry/native-return events'
   $authorizationEvents=@($point1Events|Where-Object{[string]$_.EventType -eq 'ResumeAuthorizationCommitted'})
   Assert-T36 ($authorizationEvents.Count -eq 0) 'Broker point 1: zero durable HGC ResumeAuthorizationCommitted events'
   Assert-T36 (-not [bool]$active.ObserverTransferred -and $null -eq $active.ProcessStartedInJob -and [string]$active.ProcessStartedInJobEventId -eq '' -and [int]$active.ObserverAccessMask -eq 0) 'Broker point 1: persisted active state proves zero observer handoff'
   Assert-T36 (-not [bool]$active.ResumeAuthorizationCommitted -and [int]$active.ResumeAuthorizationCommitCount -eq 0 -and [string]$active.ResumeAuthorizationEventId -eq '') 'Broker point 1: persisted active state proves zero resume authorization'
   Assert-T36 (-not [bool]$active.ResumeBoundaryRecorded -and [string]$active.ResumeBoundaryRecordedEventId -eq '') 'Broker point 1: persisted active state proves zero resume-boundary acknowledgement'
   Assert-T36BrokerFaultJournal -Point 1 -CaseRoot $case -Active $active -Broker $broker
   Assert-T36JournalDurability -CaseRoot $case -Label 'Broker point 1'
   $hashes=Get-T36EvidenceHashes -CaseRoot $case -BrokerRoot $broker.Root
   Add-T36PointResult -Point 1 -Phase $phase -Status 'PASS' -Details 'durable HGC intent; worker reports interrupted IPC; exact Broker fault marker and exit 81; zero CreateProcessW entry/native calls' -AssertionStart $start -CaseRoot $case -Hashes $hashes
   return
  }

  if($Point -eq 9){
   Assert-T36 ($fixture.ExitCode -eq 0 -and $null -ne $fixture.Result -and [string]$fixture.Result.Status -eq 'FixtureReturned') 'Broker point 9: HGC fixture returned after child resume'
   $active=Get-T36Active -CaseRoot $case;$child=Get-T36NativeChild -CaseRoot $case
   $exit=Wait-T36ExactChildExit -Child $child -TimeoutSeconds 12
   Assert-T36 ($exit.Exited -and [UInt32]$exit.ExitCode -eq 7) 'Broker point 9: exact observer proves natural exit code 7'
   $recovery=Invoke-T36Worker -CaseRoot $case -CaseId $caseId -WorkspaceRoot (Join-Path $case 'workspace') -Action 'Recovery' -BrokerInstanceId $broker.InstanceId -ProcessExecutionId ([string]$active.ProcessExecutionId) -PrepareMessageId ([string]$active.ProcessPrepareMessageId) -ProcessRecordSha256 ([string]$active.ProcessRecordSha256) -CompleteAfterRecovery $false -TimeoutSeconds 30
   Assert-T36 ($recovery.ExitCode -eq 0 -and $null -ne $recovery.Result -and [string]$recovery.Result.Status -eq 'BlockedUnresolved') 'Broker point 9: HGC remained BlockedUnresolved without terminal commit'
  }else{Assert-T36 ($fixture.ExitCode -eq 0 -and $null -ne $fixture.Result -and [string]$fixture.Result.Status -eq 'WorkerFailed') ("Broker point "+$Point+": interrupted IPC remained unresolved")}
  $brokerExit=Wait-RunnerChild -Process $broker.Process -TimeoutSeconds 20 -Role ('Broker fault point '+$Point)
  Assert-T36 ($brokerExit -eq (80+$Point)) ("Broker point "+$Point+": Broker exited at exact injected boundary")
  $active=Get-T36Active -CaseRoot $case;Assert-T36SafetyState -Active $active -Label ("Broker point "+$Point)
  Assert-T36NoRetry -CaseRoot $case -Label ("Broker point "+$Point) -Active $active
  if($Point -ne 9){Assert-T36 ([string]$active.ProcessLaunchIntentState -eq 'OutcomeUnknown') ("Broker point "+$Point+": HGC preserved OutcomeUnknown")}else{Assert-T36 ([string]$active.State -eq 'BlockedUnresolved') 'Broker point 9: HGC remains BlockedUnresolved'}
  Assert-T36 ([string]$active.State -notin @('Free','RestoredVerified')) ("Broker point "+$Point+": no premature HGC/P6-A release")
  Assert-T36BrokerFaultJournal -Point $Point -CaseRoot $case -Active $active -Broker $broker
  if($Point -ge 2){
   if($null -eq $child){$child=Get-T36NativeChild -CaseRoot $case}
   Assert-T36 ([int]$child.Identity.ProcessId -gt 0) ("Broker point "+$Point+": exact retained observer identity available")
   $processExit=Wait-T36ExactChildExit -Child $child -TimeoutSeconds 15
   Assert-T36 $processExit.Exited ("Broker point "+$Point+": exact observer confirms child exit after Broker loss")
   if($Point -eq 9){Assert-T36 ([UInt32]$processExit.ExitCode -eq 7) 'Broker point 9: natural fixture exit code 7'}else{Assert-T36 ([UInt32]$processExit.ExitCode -ne 7) ("Broker point "+$Point+": Broker/Job loss ended child before normal fixture completion")}
  }
  Assert-T36JournalDurability -CaseRoot $case -Label ("Broker point "+$Point)
  $hashes=Get-T36EvidenceHashes -CaseRoot $case -BrokerRoot $broker.Root
  $detail=switch($Point){
   2 {'real CreateProcessW success captured; shim return held before ProcessFactory'}
   3 {'native result returned to ProcessFactory; Broker died before Job/record verification'}
   4 {'ProcessStartedInJob durable; Broker died before HGC observer handoff'}
   5 {'HGC received/journaled exact observer; Broker died on Ping before authorization'}
   6 {'HGC authorization committed; Broker died before ack validation'}
   7 {'real ResumeThread previous-count=1 captured; shim return held before ProcessFactory'}
   8 {'native ResumeThread result reached ProcessFactory; Broker died before durable return evidence'}
   9 {'exact child exit and Job empty; Broker died before terminal commit'}
  }
  Add-T36PointResult -Point $Point -Phase $phase -Status 'PASS' -Details $detail -AssertionStart $start -CaseRoot $case -Hashes $hashes
 }finally{if($null -ne $child -and $null -ne $child.Handle){try{$child.Handle.Dispose()}catch{}};Stop-T36Broker $broker}
}
function Get-T36EventIndex {
 param([object[]]$Events,[string]$Property,[string]$Value)
 for($i=0;$i -lt $Events.Count;$i++){if([string](Get-T36Property $Events[$i] $Property '') -eq $Value){return $i}}
 return -1
}
function Invoke-T36HgcLossPoint {
 param([Parameter(Mandatory=$true)][ValidateRange(10,16)][int]$Point,[switch]$SecondRestart)
 if(($Point -eq 16) -ne [bool]$SecondRestart){throw 'Only point 16 accepts -SecondRestart.'}
 $start=$script:AssertionCount;$phase='HGC-loss-restart';$case=New-T36CaseRoot -Point $Point -Phase $phase
 $shim=$null;$broker=$null;$child=$null
 try{
  $shim=Compile-T36Shim -CaseRoot $case;Set-T36CaseEnvironment -CaseRoot $case -ShimPath $shim.Path
  $loss=if($Point -in @(13,14)){$Point}else{0};$broker=Start-T36Broker -CaseRoot $case -ShimPath $shim.Path -FaultPoint 0 -HgcLossPoint $loss
  $fixtureId=if($Point -eq 16){'descendant-custody'}else{'stdout-stderr-exit7'}
  $stage=if($Point -eq 10){1}elseif($Point -eq 11){2}elseif($Point -eq 12){3}elseif($Point -eq 15){6}else{0}
  $caseId=[Guid]::NewGuid().ToString('N')
  $initial=Invoke-T36Worker -CaseRoot $case -CaseId $caseId -WorkspaceRoot (Join-Path $case 'workspace') -Action 'Fixture' -BrokerInstanceId $broker.InstanceId -FixtureId $fixtureId -HgcLossStage $stage -TimeoutSeconds 50
  if($Point -eq 16){Assert-T36 ($initial.ExitCode -eq 0 -and $null -ne $initial.Result -and [string]$initial.Result.Status -eq 'FixtureReturned') 'HGC point 16: descendant fixture resumed'}
  elseif($Point -in @(13,14)){Assert-T36 ($initial.ExitCode -eq 180) ("HGC point "+$Point+": Broker terminated HGC at loss boundary")}
  else{Assert-T36 ($initial.ExitCode -eq (160+$stage)) ("HGC point "+$Point+": HGC exited at frozen barrier stage "+$stage)}
  $active=Get-T36Active -CaseRoot $case
  Assert-T36 ($null -ne $active) ("HGC point "+$Point+": durable active journal survived HGC exit")
  Assert-T36 ([string]$active.BrokerInstanceId -eq [string]$broker.InstanceId) ("HGC point "+$Point+": same Broker instance persisted")
  Assert-T36SafetyState -Active $active -Label ("HGC point "+$Point)
  if($Point -eq 10){
   Assert-T36 ([string]$active.ProcessLaunchIntentState -eq 'IntentCommitted') 'HGC point 10: durable intent before Prepare'
   Assert-T36 ([string](Get-T36Property $active 'ProcessRecordSha256' '') -eq '') 'HGC point 10: no ProcessStartedInJob/observer'
   Assert-T36 (@((Get-T36NativeEvents $case)|Where-Object{[string]$_.event -eq 'CreateProcessWNativeResultCaptured'}).Count -eq 0) 'HGC point 10: no CreateProcessW entry'
  }elseif($Point -eq 11){
   Assert-T36 ([string]$active.ProcessLaunchIntentState -eq 'PreparedContainedWorkload') 'HGC point 11: prepared observer handoff durable'
   Assert-T36 ([bool]$active.ObserverTransferred) 'HGC point 11: observer handoff marker persisted'
   Assert-T36 ([int]$active.ResumeAuthorizationCommitCount -eq 0) 'HGC point 11: no authorization'
  }elseif($Point -eq 12){
   Assert-T36 ([string]$active.ProcessLaunchIntentState -eq 'ResumeAuthorizationCommitted') 'HGC point 12: authorization durable before ack'
   Assert-T36 ([int]$active.ResumeAuthorizationCommitCount -eq 1) 'HGC point 12: one authorization'
  }elseif($Point -in @(13,14)){
   Assert-T36 ([string]$active.ProcessLaunchIntentState -eq 'ResumeBoundaryRecorded') ("HGC point "+$Point+": one-use authorization/ack durable before loss")
   Assert-T36 ([int]$active.ResumeAuthorizationCommitCount -eq 1) ("HGC point "+$Point+": no second authorization")
  }elseif($Point -eq 15){
   Assert-T36 ([string]$active.ProcessLaunchIntentState -eq 'ProcessResumed') 'HGC point 15: resume result durable before HGC loss'
   Assert-T36 ([int]$active.BrokerResumeThreadApiReturnCount -eq 1 -and [int]$active.ProcessResumedCount -eq 1) 'HGC point 15: exactly one return and unsuspension'
  }elseif($Point -eq 16){
   Assert-T36 ([string]$active.ProcessLaunchIntentState -eq 'ProcessResumed') 'HGC point 16: workload resumed before restart'
   Assert-T36 ($fixtureId -eq 'descendant-custody') 'HGC point 16: descendant-custody fixture selected'
  }
  if($Point -gt 10){$child=Get-T36NativeChild -CaseRoot $case;Assert-T36 ([int]$child.Identity.ProcessId -gt 0) ("HGC point "+$Point+": exact retained observer identity valid")}
  $execution=[string](Get-T36Property $active 'ProcessExecutionId' '')
  $prepare=[string](Get-T36Property $active 'ProcessPrepareMessageId' '')
  $recordHash=[string](Get-T36Property $active 'ProcessRecordSha256' '')
  if($Point -eq 16){
   $first=Invoke-T36Worker -CaseRoot $case -CaseId $caseId -WorkspaceRoot (Join-Path $case 'workspace') -Action 'Recovery' -BrokerInstanceId $broker.InstanceId -ProcessExecutionId $execution -PrepareMessageId $prepare -ProcessRecordSha256 $recordHash -CompleteAfterRecovery $false -HgcLossStage 7 -TimeoutSeconds 40
   Assert-T36 ($first.ExitCode -eq 167) 'HGC point 16: first recovery HGC exited at second-restart barrier'
   $afterFirst=Get-T36Active -CaseRoot $case
   Assert-T36 ([string]$afterFirst.ProcessExecutionId -eq $execution -and [string]$afterFirst.ProcessPrepareMessageId -eq $prepare) 'HGC point 16: same execution/message IDs survived first restart'
   $recovery=Invoke-T36Worker -CaseRoot $case -CaseId $caseId -WorkspaceRoot (Join-Path $case 'workspace') -Action 'Recovery' -BrokerInstanceId $broker.InstanceId -ProcessExecutionId $execution -PrepareMessageId $prepare -ProcessRecordSha256 $recordHash -CompleteAfterRecovery $true -TimeoutSeconds 70
  }else{
   $recovery=Invoke-T36Worker -CaseRoot $case -CaseId $caseId -WorkspaceRoot (Join-Path $case 'workspace') -Action 'Recovery' -BrokerInstanceId $broker.InstanceId -ProcessExecutionId $execution -PrepareMessageId $prepare -ProcessRecordSha256 $recordHash -CompleteAfterRecovery $true -TimeoutSeconds 70
  }
  Assert-T36 ($recovery.ExitCode -eq 0 -and $null -ne $recovery.Result) ("HGC point "+$Point+": recovery worker wrote durable result")
  if($Point -eq 10){
   Assert-T36 ([string]$recovery.Result.Status -eq 'PrepareNotAcceptedReconciled') 'HGC point 10: Broker proved exact PrepareNotAccepted'
   Assert-T36 ([bool]$recovery.Result.LeaseReleased -and [string]$recovery.Result.ActiveState -eq 'Free') 'HGC point 10: release followed NotAccepted proof only'
   Assert-T36 ([int]$recovery.Result.ProcessStartCount -eq 0 -and [int]$recovery.Result.ProcessCreatedCount -eq 0) 'HGC point 10: Broker proved zero process creation'
  }else{
   Assert-T36 ([string]$recovery.Result.Status -eq 'ReattachedToSameLiveBroker') ("HGC point "+$Point+": same live Broker reattached")
   Assert-T36 ([string]$recovery.Result.BrokerInstanceId -eq [string]$broker.InstanceId) ("HGC point "+$Point+": same Broker instance")
   Assert-T36 ([string]$recovery.Result.ProcessExecutionId -eq $execution -and [string]$recovery.Result.PrepareMessageId -eq $prepare) ("HGC point "+$Point+": exact execution/message IDs preserved")
   Assert-T36 ([int]$recovery.Result.ObserverProcessId -eq [int]$recovery.Result.RecordProcessId) ("HGC point "+$Point+": fresh observer PID matches Broker record")
   Assert-T36 ([Int64]$recovery.Result.ObserverCreationFileTimeUtc -eq [Int64]$recovery.Result.RecordCreationFileTimeUtc) ("HGC point "+$Point+": observer creation time matches Broker record")
   Assert-T36 ([bool]$recovery.Result.NoPidReopen -and [bool]$recovery.Result.NoProcessScan) ("HGC point "+$Point+": no PID reopen/process scan")
   Assert-T36 ([string]$recovery.Result.CompletionStatus -eq 'DeterministicNoInferenceCompleted') ("HGC point "+$Point+": terminal evidence reconciled by original Broker")
   Assert-T36 ([bool]$recovery.Result.LeaseReleased -and [string]$recovery.Result.ActiveStateAfterCompletion -eq 'Free') ("HGC point "+$Point+": lease release followed terminal evidence")
   Assert-T36 ([int]$recovery.Result.TerminalJobActiveProcessCount -eq 0) ("HGC point "+$Point+": Job is empty")
   Assert-T36 ($recovery.Result.TerminalStdoutSha256 -match '^[0-9a-f]{64}$' -and $recovery.Result.TerminalStderrSha256 -match '^[0-9a-f]{64}$') ("HGC point "+$Point+": stream hashes are durable")
   if($Point -in @(11,12)){Assert-T36 ([int]$recovery.Result.ProcessResumedCount -eq 0) ("HGC point "+$Point+": child stayed suspended until safe cleanup")}
   if($Point -in @(13,14,15,16)){Assert-T36 ([int]$recovery.Result.ProcessResumedCount -eq 1) ("HGC point "+$Point+": Broker supervised one resumption")}
   if($Point -eq 16){
    $outPath=[string]$recovery.Result.TerminalStdoutPath;$errPath=[string]$recovery.Result.TerminalStderrPath
    Assert-T36 ((Get-FileSha256 $outPath) -eq [string]$recovery.Result.TerminalStdoutSha256) 'HGC point 16: stdout hash matches'
    Assert-T36 ((Get-FileSha256 $errPath) -eq [string]$recovery.Result.TerminalStderrSha256) 'HGC point 16: stderr hash matches'
    $outText=Get-Content -LiteralPath $outPath -Raw -Encoding UTF8;$errText=Get-Content -LiteralPath $errPath -Raw -Encoding UTF8
    Assert-T36 ($outText.Contains('P6B_PARENT_DESCENDANT_PID:') -and $outText.Contains('P6B_DESCENDANT_STDOUT')) 'HGC point 16: parent/descendant stdout captured'
    Assert-T36 ($errText.Contains('P6B_DESCENDANT_STDERR')) 'HGC point 16: descendant stderr captured'
    $reattach=@((Get-T36HgcEvents $case)|Where-Object{[string]$_.EventType -eq 'ProcessBrokerHgcRecoveryReattached'})
    Assert-T36 ($reattach.Count -eq 2) 'HGC point 16: two recovery events persisted'
    Assert-T36 (@($reattach|Select-Object -ExpandProperty ReattachedHgcPid -Unique).Count -eq 2) 'HGC point 16: restart identities are distinct'
   }
  }
  Assert-T36 (-not $broker.Process.HasExited) ("HGC point "+$Point+": Broker survived HGC restart")
  $after=Get-T36Active -CaseRoot $case
  Assert-T36SafetyState -Active $after -Label ("HGC point "+$Point+" after recovery")
  Assert-T36 ([string]$after.State -eq 'Free') ("HGC point "+$Point+": HGC released only after safe reconciliation")
  Assert-T36NoRetry -CaseRoot $case -Label ("HGC point "+$Point) -Active $after
  if($Point -eq 13){
   $events=Get-T36NativeEvents $case
   $lossIndex=Get-T36EventIndex -Events $events -Property 'boundary' -Value 'HgcPeerTerminationConfirmedBeforeResumeThreadShimEntry'
   $entryIndex=Get-T36EventIndex -Events $events -Property 'event' -Value 'ResumeThreadShimEntered'
   $resultIndex=Get-T36EventIndex -Events $events -Property 'event' -Value 'ResumeThreadShimNativeResultCaptured'
   Assert-T36 ($lossIndex -ge 0 -and $entryIndex -gt $lossIndex -and $resultIndex -gt $entryIndex) 'HGC point 13: HGC terminated before real ResumeThread entry/result'
  }elseif($Point -eq 14){
   $events=Get-T36NativeEvents $case
   $heldIndex=Get-T36EventIndex -Events $events -Property 'boundary' -Value 'ResumeThreadNativeResultCapturedAndReturnHeld'
   $lossIndex=Get-T36EventIndex -Events $events -Property 'boundary' -Value 'HgcPeerTerminationConfirmedWhileNativeResultHeld'
   $returnIndex=Get-T36EventIndex -Events $events -Property 'boundary' -Value 'ResumeThreadNativeResultReturnedToProcessFactoryBeforeBrokerEvidence'
   Assert-T36 ($heldIndex -ge 0 -and $lossIndex -gt $heldIndex -and $returnIndex -gt $lossIndex) 'HGC point 14: result-held, HGC exit, then managed return order proved'
  }
  Assert-T36JournalDurability -CaseRoot $case -Label ("HGC point "+$Point)
  $native=Get-T36NativeEvents $case
  if($Point -eq 10){Assert-T36 (@($native|Where-Object{[string]$_.event -eq 'CreateProcessWNativeResultCaptured'}).Count -eq 0) 'HGC point 10: no CreateProcessW result'}
  else{Assert-T36 (@($native|Where-Object{[string]$_.event -eq 'CreateProcessWNativeResultCaptured'}).Count -eq 1) ("HGC point "+$Point+": one CreateProcessW result")}
  if($Point -in @(13,14,15,16)){
   $resumeNative=@($native|Where-Object{[string]$_.event -eq 'ResumeThreadShimNativeResultCaptured'})
   Assert-T36 ($resumeNative.Count -eq 1) ("HGC point "+$Point+": exactly one native ResumeThread result")
   Assert-T36 ([int]$resumeNative[0].nativeSuccess -eq 1 -and [int]$resumeNative[0].processId -gt 0 -and [int]$resumeNative[0].threadId -gt 0 -and [int]$resumeNative[0].identityEvidenceValid -eq 1) ("HGC point "+$Point+": native result identity/success evidence valid")
   Assert-T36 (@((Get-T36BrokerEvents $case)|Where-Object{[string]$_.EventType -eq 'ResumeThreadApiReturned'}).Count -eq 1) ("HGC point "+$Point+": Broker return evidence committed once")
  }
  $hashes=Get-T36EvidenceHashes -CaseRoot $case -BrokerRoot $broker.Root
  $detail=if($Point -eq 14){'native result held; HGC terminated; result returned; Broker supervised'}elseif($Point -eq 13){'HGC terminated before ResumeThread entry; Broker resumed/supervised'}elseif($Point -eq 16){'same Broker across two HGC restarts; descendant custody verified'}elseif($Point -eq 10){'intent reconciled as PrepareNotAccepted with no child'}else{'same-Broker recovery, exact observer, journal durability and terminal custody verified'}
  Add-T36PointResult -Point $Point -Phase $phase -Status 'PASS' -Details $detail -AssertionStart $start -CaseRoot $case -Hashes $hashes
 }finally{if($null -ne $child -and $null -ne $child.Handle){try{$child.Handle.Dispose()}catch{}};Stop-T36Broker $broker}
}
function Add-T36PointResult {
 param([int]$Point,[string]$Phase,[string]$Status,[string]$Details,[int]$AssertionStart,[string]$CaseRoot='',[object[]]$Hashes=@())
 $record=[pscustomobject]@{Point=$Point;Phase=$Phase;Status=$Status;Details=$Details;Assertions=[int]($script:AssertionCount-$AssertionStart);CaseRoot=$CaseRoot;EvidenceHashes=@($Hashes)}
 [void]$script:PointResults.Add($record)
 Write-Host ('P6B_T36_POINT_RESULT: {0}={1}; assertions={2}; {3}' -f $Point,$Status,$record.Assertions,$Details)
 if(-not [string]::IsNullOrWhiteSpace($CaseRoot)){
  foreach($event in @(Get-T36NativeEvents $CaseRoot)){
   $name=[string](Get-T36Property $event 'event' '')
   $boundary=[string](Get-T36Property $event 'boundary' '')
   $success=[string](Get-T36Property $event 'nativeSuccess' '')
   $prev=[string](Get-T36Property $event 'previousSuspendCount' '')
   if((-not [string]::IsNullOrWhiteSpace($name)) -or (-not [string]::IsNullOrWhiteSpace($boundary))){
    Write-Host ('P6B_T36_BOUNDARY_EVIDENCE: point={0}; event={1}; boundary={2}; nativeSuccess={3}; previousSuspendCount={4}' -f $Point,$name,$boundary,$success,$prev)
   }
  }
  foreach($hash in @($Hashes)){Write-Host ('P6B_T36_EVIDENCE_FILE: point={0}; exists={1}; file={2}; sha256={3}' -f $Point,$hash.Exists,$hash.Path,$hash.Sha256)}
 }
}
function Invoke-T36PointGuard {
 param([int]$Point,[ValidateSet('Broker-loss','HGC-loss-restart')][string]$Phase,[scriptblock]$Action)
 $start=$script:AssertionCount
 try{& $Action}
 catch{
  $prior=@($script:PointResults|Where-Object{[int]$_.Point -eq $Point})
  if($prior.Count -eq 0){Add-T36PointResult -Point $Point -Phase $Phase -Status 'FAIL' -Details ([string]$_.Exception.Message) -AssertionStart $start}
  throw
 }
}
function Write-T36Summary {
 param([string]$Outcome,[string]$Failure)
 $lines=New-Object System.Collections.ArrayList
 [void]$lines.Add('P6B-T36 native-boundary integration matrix')
 [void]$lines.Add('Overall result: '+$Outcome)
 [void]$lines.Add('Assertion count: '+$script:AssertionCount)
 [void]$lines.Add('Broker unit and PipelineRunner contract execute as separate required workflow steps.')
 if(-not [string]::IsNullOrWhiteSpace($Failure)){[void]$lines.Add('Stop reason: '+$Failure)}
 foreach($item in $script:PointResults){
  [void]$lines.Add(('Point {0} | {1} | {2} | assertions={3} | {4}' -f $item.Point,$item.Phase,$item.Status,$item.Assertions,$item.Details))
  foreach($hash in @($item.EvidenceHashes)){[void]$lines.Add(('Point {0} evidence exists={1} SHA256={2} path={3}' -f $item.Point,$hash.Exists,$hash.Sha256,$hash.Path))}
 }
 $body=($lines -join [Environment]::NewLine)+[Environment]::NewLine
 if(-not [string]::IsNullOrWhiteSpace($script:SummaryPath)){[IO.File]::AppendAllText($script:SummaryPath,$body,(New-Object Text.UTF8Encoding($false)))}
 Write-Host $body
}
$failure=''
$outcome='FAIL'
try{
 Assert-T36 ($PSVersionTable.PSVersion.Major -eq 5 -and $PSVersionTable.PSVersion.Minor -eq 1 -and $PSVersionTable.PSEdition -eq 'Desktop') 'Windows PowerShell 5.1 Desktop is required'
 Assert-T36 ([Environment]::Is64BitProcess) '64-bit orchestrator process is required'
 Assert-T36 ($env:GITHUB_ACTIONS -eq 'true') 'GitHub Actions CI environment confirmed'
 Assert-T36 ($env:LOCALAI_P6B_TEST_HARNESS -eq '1') 'P6B test harness flag confirmed'
 Assert-T36 (-not [string]::IsNullOrWhiteSpace($env:RUNNER_TEMP)) 'RUNNER_TEMP is available'
  if($env:GITHUB_HEAD_REF -eq 'first-rc-hgc-nullstring-fix-2026-12-29'){Assert-T36 ($script:Point1CheckpointOnly) 'T36 correction PR is constrained to point-1 checkpoint mode'}
 $controllerRoot=Join-Path $env:RUNNER_TEMP ('P6B_T36_CONTROLLER_'+[Guid]::NewGuid().ToString('N'))
  New-Item -ItemType Directory -Path $controllerRoot -Force|Out-Null
  Test-T36NullStringFileReplaceBinding -CaseRoot $controllerRoot
  $script:Compiler=Initialize-VsX64Compiler
  $script:ClPath=$script:Compiler.ClPath
  $controllerShim=Compile-T36Shim -CaseRoot $controllerRoot
 Set-T36CaseEnvironment -CaseRoot $controllerRoot -ShimPath $controllerShim.Path
 Remove-Item Env:LOCALAI_P6B_TESTHARNESS_SWITCH -ErrorAction SilentlyContinue
 Assert-T36 (Test-Path -LiteralPath $script:BrokerHostPath -PathType Leaf) 'ProcessBrokerHost source exists'
 Assert-T36 (Test-Path -LiteralPath $script:FactoryPath -PathType Leaf) 'ProcessFactory source exists'
 Assert-T36 (Test-Path -LiteralPath $script:ShimSourcePath -PathType Leaf) 'native boundary shim source exists'
 . $script:FactoryPath
 $identity=Get-LocalAIProcessBrokerNativeIdentity
 Assert-T36 (-not [string]::IsNullOrWhiteSpace([string]$identity.OwnerSid) -and [int]$identity.SessionId -eq [int][Diagnostics.Process]::GetCurrentProcess().SessionId) 'controller OwnerSid/session derived from current process'
 Assert-T36 ([int]$identity.ProcessId -eq $PID) 'controller identity is exact orchestrator process'
 [IO.File]::WriteAllText($script:WorkerPath,$workerContent,(New-Object Text.UTF8Encoding($false)))
 Assert-T36 (Test-Path -LiteralPath $script:WorkerPath -PathType Leaf) 'literal HGC worker materialized under RUNNER_TEMP'
 $workerTokens=$null;$workerParseErrors=$null
 [void][System.Management.Automation.Language.Parser]::ParseFile($script:WorkerPath,[ref]$workerTokens,[ref]$workerParseErrors)
 Assert-T36 ($workerParseErrors.Count -eq 0) 'T36 generated HGC worker parses independently under Windows PowerShell 5.1'
 $pinned=@(
  @('LocalAI/Launcher/Engine/Coordination/ProcessBrokerClient.ps1','82ce18c4d30d1eb8cac8f5442efaeec78b62610f'),
  @('LocalAI/Launcher/Engine/Coordination/ProcessBrokerProtocol.ps1','948bc863eccca988c1ad17a47ee0d85348e5b4ae'),
  @('LocalAI/Launcher/Engine/Coordination/HostGenerationCoordinator.ps1','b51c2d41e1f39246e45fa6e210ba556e18d27d5c'),
  @('Tests/FirstRC/Test-ProcessBroker.ps1','8ede28dac4c88aa7a7fd13c1be34c1293f59fe9f'),
  @('Tests/FirstRC/Test-PipelineIntegrationContract.ps1','eec4158252b1379e45141bde6206b2444d5030e2')
 )
 foreach($pair in $pinned){
  $actual=(& git -C $script:RepoRoot hash-object -- ([string]$pair[0])).Trim()
  if($LASTEXITCODE -ne 0){throw('git hash-object failed: '+[string]$pair[0])}
  Assert-T36 ($actual -eq [string]$pair[1]) ('unchanged dependency pin matches: '+[string]$pair[0])
 }
 for($point=1;$point -le 9;$point++){
  Invoke-T36PointGuard -Point $point -Phase 'Broker-loss' -Action { Invoke-T36BrokerCrashPoint -Point $point }
  if($script:Point1CheckpointOnly){break}
 }
 if($script:Point1CheckpointOnly){
  $outcome='POINT1_CHECKPOINT_AWAITING_PM_REVIEW'
  $failure='P6B_T36_PM_REVIEW_HOLD: point 1 diagnostic only; points 2-16 deliberately not executed pending PM review.'
 }else{
  Invoke-T36PointGuard -Point 10 -Phase 'HGC-loss-restart' -Action { Invoke-T36HgcLossPoint -Point 10 }
 Invoke-T36PointGuard -Point 11 -Phase 'HGC-loss-restart' -Action { Invoke-T36HgcLossPoint -Point 11 }
 Invoke-T36PointGuard -Point 12 -Phase 'HGC-loss-restart' -Action { Invoke-T36HgcLossPoint -Point 12 }
 Invoke-T36PointGuard -Point 13 -Phase 'HGC-loss-restart' -Action { Invoke-T36HgcLossPoint -Point 13 }
 Invoke-T36PointGuard -Point 14 -Phase 'HGC-loss-restart' -Action { Invoke-T36HgcLossPoint -Point 14 }
 Invoke-T36PointGuard -Point 15 -Phase 'HGC-loss-restart' -Action { Invoke-T36HgcLossPoint -Point 15 }
 Invoke-T36PointGuard -Point 16 -Phase 'HGC-loss-restart' -Action { Invoke-T36HgcLossPoint -Point 16 -SecondRestart }
  $outcome='PASS'
 }
}
catch{
 $failure=[string]$_.Exception.Message
 Write-Error ('P6B_T36_MATRIX_STOP: '+$failure)
}
finally{
 for($point=1;$point -le 16;$point++){
  if(@($script:PointResults|Where-Object{[int]$_.Point -eq $point}).Count -eq 0){
   $phase=if($point -le 9){'Broker-loss'}else{'HGC-loss-restart'}
   $detail=if($script:Point1CheckpointOnly -and $failure -like 'P6B_T36_PM_REVIEW_HOLD:*'){'Intentionally held after point-1 diagnostic checkpoint; pending PM review.'}elseif([string]::IsNullOrWhiteSpace($failure)){'No result emitted before runner stopped'}else{'Stopped after earlier failure: '+$failure}
   Add-T36PointResult -Point $point -Phase $phase -Status 'NOT RUN' -Details $detail -AssertionStart $script:AssertionCount
  }
 }
 try{Write-T36Summary -Outcome $outcome -Failure $failure}catch{Write-Error ('P6B_T36_SUMMARY_FAILED: '+$_.Exception.Message)}
}
if(-not [string]::IsNullOrWhiteSpace($failure)){throw $failure}
Write-Host ('P6B_T36_MATRIX_RESULT: PASS; points=16; assertions='+$script:AssertionCount)
