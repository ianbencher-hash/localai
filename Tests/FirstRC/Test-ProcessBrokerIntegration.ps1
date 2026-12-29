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
function Assert-T36 {param([bool]$Condition,[string]$Message);$script:AssertionCount++;if(-not $Condition){throw('T36_ASSERTION_FAILED: '+$Message)};Write-Host('T36_ASSERTION_PASS: '+$Message)}
function Get-FileSha256 {param([string]$Path);if([string]::IsNullOrWhiteSpace($Path)-or-not(Test-Path -LiteralPath $Path -PathType Leaf)){return ''};return(Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()}
function Read-JsonLines {param([string]$Path);if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){return ,@()};$items=New-Object System.Collections.ArrayList;foreach($line in @(Get-Content -LiteralPath $Path -Encoding UTF8)){if(-not[string]::IsNullOrWhiteSpace([string]$line)){[void]$items.Add(($line|ConvertFrom-Json -ErrorAction Stop))}};return ,$items.ToArray()}
function Read-JsonFile {param([string]$Path);if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){return $null};return(Get-Content -LiteralPath $Path -Raw -Encoding UTF8|ConvertFrom-Json -ErrorAction Stop)}
function Get-T36Property {param($Object,[string]$Name,$Default=$null);if($null -eq $Object){return $Default};$p=$Object.PSObject.Properties[$Name];if($null -eq $p){return $Default};return $p.Value}
function Quote-ProcessArgument {param([string]$Value);return('"'+$Value.Replace('"','\"')+'"')}
function Start-RunnerChild {param([string[]]$Arguments,[string]$StdoutPath,[string]$StderrPath);$line=(@($Arguments|ForEach-Object{Quote-ProcessArgument ([string]$_)}) -join ' ');return(Start-Process -FilePath $script:PowerShellExe -ArgumentList $line -PassThru -RedirectStandardOutput $StdoutPath -RedirectStandardError $StderrPath -WindowStyle Hidden)}
function Wait-RunnerChild {param([System.Diagnostics.Process]$Process,[int]$TimeoutSeconds=40,[string]$Role='child');if(-not $Process.WaitForExit($TimeoutSeconds*1000)){throw('T36_TIMEOUT: '+$Role+' did not exit within '+$TimeoutSeconds+' seconds.')};$Process.Refresh();return [int]$Process.ExitCode}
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
 if($exit -ne 0-or-not(Test-Path -LiteralPath $dll -PathType Leaf)){throw('MSVC native shim compilation failed: '+$exit+'. '+(Get-Content -LiteralPath (Join-Path $CaseRoot 'cl.log') -Raw -ErrorAction SilentlyContinue))}
 $bytes=[IO.File]::ReadAllBytes($dll);if($bytes.Length -lt 256){throw 'Compiled shim DLL is unexpectedly small.'}
 $offset=[BitConverter]::ToInt32($bytes,0x3c)
 if($offset -lt 0-or($offset+6) -ge $bytes.Length){throw 'Compiled shim PE header offset is invalid.'}
 Assert-T36 ([BitConverter]::ToUInt32($bytes,$offset) -eq 0x00004550-and[BitConverter]::ToUInt16($bytes,$offset+4) -eq 0x8664) 'Compiled shim is a valid x64 PE DLL'
 return [pscustomobject]@{Path=$dll;Sha256=(Get-FileSha256 $dll);CompileExitCode=$exit}
}
function New-T36CaseRoot {param([int]$Point,[string]$Phase);$p=Join-Path $env:RUNNER_TEMP ('P6B_T36_'+$Phase+'_'+$Point+'_'+[Guid]::NewGuid().ToString('N'));New-Item -ItemType Directory -Path $p -Force|Out-Null;return $p}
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
 $process=Start-RunnerChild -Arguments $cmdArgs -StdoutPath $stdout -StderrPath $stderr
 $instance=''
 for($i=0;$i -lt 180;$i++){
  if($process.HasExited){$process.Refresh();throw('Broker exited before ready, exit='+$process.ExitCode+'. '+(Get-Content -LiteralPath $stderr -Raw -ErrorAction SilentlyContinue))}
  if(Test-Path -LiteralPath $stdout){$log=Get-Content -LiteralPath $stdout -Raw;if($log -match 'PROCESSBROKER_READY instance=([0-9a-f]{32})'){$instance=$matches[1];break}}
  Start-Sleep -Milliseconds 100
 }
 if([string]::IsNullOrWhiteSpace($instance)){throw 'Broker did not publish PROCESSBROKER_READY within 18 seconds.'}
 return [pscustomobject]@{Process=$process;InstanceId=$instance;Root=$root;Stdout=$stdout;Stderr=$stderr;Pid=[int]$process.Id}
}
function Stop-T36Broker {param($Broker);if($null -ne $Broker-and$null -ne $Broker.Process){try{if(-not $Broker.Process.HasExited){$Broker.Process.Kill();[void]$Broker.Process.WaitForExit(10000)}}catch{}}}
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
 $paths=@(
  (Join-Path $CaseRoot 'native-boundary-evidence.jsonl'),
  (Join-Path $BrokerRoot 'broker-events.jsonl'),
  (Join-Path (Join-Path $CaseRoot 'hgc') 'Journal\active.json'),
  (Join-Path (Join-Path $CaseRoot 'hgc') 'Journal\events.jsonl'),
  (Join-Path $CaseRoot 'hgc-journal-trace.jsonl')
 )
 $active=Read-JsonFile (Join-Path (Join-Path $CaseRoot 'hgc') 'Journal\active.json')
 $execution=[string](Get-T36Property $active 'ProcessExecutionId' '')
 if($execution -match '^[0-9a-f]{32}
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
function Assert-T36JournalDurability {
 param([string]$CaseRoot,[string]$Label)
 $activePath=Join-Path (Join-Path $CaseRoot 'hgc') 'Journal\active.json';$eventsPath=Join-Path (Join-Path $CaseRoot 'hgc') 'Journal\events.jsonl';$tracePath=Join-Path $CaseRoot 'hgc-journal-trace.jsonl'
 $active=Read-JsonFile $activePath;$events=Get-T36HgcEvents $CaseRoot;$trace=@(Read-JsonLines $tracePath)
 Assert-T36 ($null -ne $active) ($Label+': HGC active JSON persisted and re-parses')
 Assert-T36 ($events.Count -gt 0) ($Label+': HGC event journal contains flushed records')
 Assert-T36 ($trace.Count -gt 0) ($Label+': trace proves real HGC atomic-write/append functions returned')
 foreach($group in @($trace|Group-Object -Property Path)){
  $item=$group.Group[-1];$full=[IO.Path]::GetFullPath([string]$item.Path);$root=[IO.Path]::GetFullPath((Join-Path $CaseRoot 'hgc')).TrimEnd('\')+'\'
  Assert-T36 ($full.StartsWith($root,[StringComparison]::OrdinalIgnoreCase)) ($Label+': HGC write remains inside the case-local journal root')
  Assert-T36 ((Get-FileSha256 $full) -eq [string]$item.Sha256) ($Label+': last HGC flush/readback trace hash matches persisted bytes')
 }
 Assert-T36 ((Get-FileSha256 $activePath) -match '^[0-9a-f]{64}$') ($Label+': HGC active record SHA-256 verified')
 Assert-T36 ((Get-FileSha256 $eventsPath) -match '^[0-9a-f]{64}$') ($Label+': HGC events journal SHA-256 verified')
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
function Add-T36PointResult {
 param([int]$Point,[string]$Phase,[string]$Status,[string]$Details,[int]$AssertionStart,[string]$CaseRoot='',[object[]]$Hashes=@())
 $record=[pscustomobject]@{Point=$Point;Phase=$Phase;Status=$Status;Details=$Details;Assertions=[int]($script:AssertionCount-$AssertionStart);CaseRoot=$CaseRoot;EvidenceHashes=@($Hashes)}
 [void]$script:PointResults.Add($record)
 Write-Host ('P6B_T36_POINT_RESULT: {0}={1}; Assertions={2}; {3}' -f $Point,$Status,$record.Assertions,$Details)
}
function Get-T36BrokerManagedBoundaries {param([string]$CaseRoot);return @((Get-T36NativeEvents $CaseRoot)|Where-Object{[string]$_.event -eq 'BrokerManagedBoundary'})}
function Get-T36BoundaryNames {param([string]$CaseRoot);return @((Get-T36BrokerManagedBoundaries $CaseRoot)|ForEach-Object{[string]$_.boundary})}
function Get-T36BrokerEventTypes {param([string]$CaseRoot);return @((Get-T36BrokerEvents $CaseRoot)|ForEach-Object{[string]$_.EventType})}
function Assert-T36BrokerFaultJournal {
 param([int]$Point,[string]$CaseRoot,$Active,$Broker)
 $events=Get-T36BrokerEvents $CaseRoot;$types=@($events|ForEach-Object{[string]$_.EventType})
 $native=Get-T36NativeEvents $CaseRoot
 $create=@($native|Where-Object{[string]$_.event -eq 'CreateProcessWNativeResultCaptured'})
 $resume=@($native|Where-Object{[string]$_.event -eq 'ResumeThreadShimNativeResultCaptured'})
 $createEntry=@($native|Where-Object{[string]$_.event -eq 'CreateProcessWShimEntered'})
 $resumeEntry=@($native|Where-Object{[string]$_.event -eq 'ResumeThreadShimEntered'})
 Assert-T36 ($createEntry.Count -eq $(if($Point -eq 1){0}else{1})) ("Broker point "+$Point+": CreateProcessW invoked exactly once when reached")
 Assert-T36 ($create.Count -eq $(if($Point -eq 1){0}else{1})) ("Broker point "+$Point+": native CreateProcessW result evidence count is exact")
 Assert-T36 ($resumeEntry.Count -eq $(if($Point -ge 7){1}else{0})) ("Broker point "+$Point+": native ResumeThread shim entry count is exact")
 Assert-T36 ($resume.Count -eq $(if($Point -ge 7){1}else{0})) ("Broker point "+$Point+": native ResumeThread result capture count is exact")
 if($Point -ge 2){
  Assert-T36 ([int]$create[0].nativeSuccess -eq 1) ("Broker point "+$Point+": real CreateProcessW returned success")
  Assert-T36 ([int]$create[0].processId -gt 0 -and [int]$create[0].threadId -gt 0) ("Broker point "+$Point+": real PROCESS_INFORMATION PID/TID were captured")
  Assert-T36 ([Int64]$create[0].processCreationFileTimeUtc -gt 0) ("Broker point "+$Point+": exact process creation FILETIME was captured")
  Assert-T36 ([Int64]$create[0].controllerObserverHandle -gt 0) ("Broker point "+$Point+": restricted exact process observer was duplicated to the orchestrator")
  Assert-T36 ([int]$create[0].controllerObserverDuplicateError -eq 0 -and [int]$create[0].identityEvidenceValid -eq 1) ("Broker point "+$Point+": exact process identity and observer duplication evidence is valid")
  $boundaries=Get-T36BoundaryNames $CaseRoot
  Assert-T36 ($boundaries -contains 'CreateProcessWNativeResultCapturedAndReturnHeld') ("Broker point "+$Point+": result-held callback marker was flushed")
 }
 if($Point -eq 1){
  Assert-T36 (-not($types -contains 'ProcessCreateCallEntered')) 'Broker point 1: CreateProcessW was not entered after durable intent'
 }elseif($Point -eq 2){
  Assert-T36 ($types -contains 'ProcessCreateNativeResultHeldBeforeManagedReturn') 'Broker point 2: Broker recorded only the explicit native-result-held boundary'
  Assert-T36 ($boundaries -notcontains 'CreateProcessWNativeResultReturnedToProcessFactoryBeforeVerification') 'Broker point 2: shim did not return the native result to ProcessFactory'
  Assert-T36 (-not($types -contains 'ProcessStartedInJobCommitted')) 'Broker point 2: no ProcessStartedInJob success record was committed'
  Assert-T36 (-not(Test-Path -LiteralPath (Join-Path $Broker.Root ([string]$Active.ProcessExecutionId+'.process-started.json')) -PathType Leaf)) 'Broker point 2: ProcessStartedInJob record file is absent'
 }elseif($Point -eq 3){
  Assert-T36 ($boundaries -contains 'CreateProcessWNativeResultReturnedToProcessFactoryBeforeVerification') 'Broker point 3: actual native result returned to ProcessFactory before verification loss'
  Assert-T36 ($types -contains 'ProcessCreateCallReturned') 'Broker point 3: Broker recorded the call return before loss'
  Assert-T36 (-not($types -contains 'ProcessStartedInJobCommitted')) 'Broker point 3: Job and ProcessStartedInJob verification remained uncommitted'
 }elseif($Point -eq 4){
  Assert-T36 ($types -contains 'ProcessStartedInJobCommitted') 'Broker point 4: durable ProcessStartedInJob event exists'
  Assert-T36 (Test-Path -LiteralPath (Join-Path $Broker.Root ([string]$Active.ProcessExecutionId+'.process-started.json')) -PathType Leaf) 'Broker point 4: ProcessStartedInJob record file exists'
  Assert-T36 (-not [bool](Get-T36Property $Active 'ObserverTransferred' $false)) 'Broker point 4: HGC had not received observer handoff'
 }elseif($Point -eq 5){
  Assert-T36 ($types -contains 'ProcessStartedInJobCommitted') 'Broker point 5: ProcessStartedInJob evidence exists'
  Assert-T36 ([bool]$Active.ObserverTransferred) 'Broker point 5: HGC durably recorded exact observer handoff'
  Assert-T36 ([int]$Active.ResumeAuthorizationCommitCount -eq 0) 'Broker point 5: no resume authorization was committed'
 }elseif($Point -eq 6){
  Assert-T36 ([int]$Active.ResumeAuthorizationCommitCount -eq 1 -and -not [string]::IsNullOrWhiteSpace([string]$Active.ProcessDispatchId)) 'Broker point 6: one durable HGC authorization and DispatchId exist'
  Assert-T36 (-not($types -contains 'ResumeBoundaryRecordedValidated')) 'Broker point 6: Broker had not validated the one-use acknowledgement'
  Assert-T36 ($resume.Count -eq 0) 'Broker point 6: ResumeThread native API was not called'
 }elseif($Point -eq 7){
  Assert-T36 ($types -contains 'ResumeThreadNativeResultHeldBeforeManagedReturn') 'Broker point 7: Broker recorded native result held, not an API return'
  Assert-T36 ([int]$resume[0].nativeSuccess -eq 1 -and [UInt32]$resume[0].previousSuspendCount -eq 1) 'Broker point 7: real ResumeThread succeeded with previous suspend count one'
  Assert-T36 ($boundaries -contains 'ResumeThreadNativeResultCapturedAndReturnHeld') 'Broker point 7: native result was held before ProcessFactory received it'
  Assert-T36 ($boundaries -notcontains 'ResumeThreadNativeResultReturnedToProcessFactoryBeforeBrokerEvidence') 'Broker point 7: native result had not returned to ProcessFactory'
  Assert-T36 (-not($types -contains 'ResumeThreadApiReturned')) 'Broker point 7: durable Broker return evidence is absent'
 }elseif($Point -eq 8){
  Assert-T36 ($boundaries -contains 'ResumeThreadNativeResultReturnedToProcessFactoryBeforeBrokerEvidence') 'Broker point 8: return-held shim already returned to ProcessFactory'
  Assert-T36 ([int]$resume[0].nativeSuccess -eq 1 -and [UInt32]$resume[0].previousSuspendCount -eq 1) 'Broker point 8: real ResumeThread succeeded with previous suspend count one'
  Assert-T36 ($boundaries -contains 'ResumeThreadNativeResultReturnedToProcessFactoryBeforeBrokerEvidence') 'Broker point 8: actual result reached ProcessFactory before Broker evidence commit'
  Assert-T36 (-not($types -contains 'ResumeThreadApiReturned')) 'Broker point 8: Broker return evidence remained uncommitted'
 }elseif($Point -eq 9){
  Assert-T36 ([int]$resume[0].nativeSuccess -eq 1 -and [UInt32]$resume[0].previousSuspendCount -eq 1) 'Broker point 9: real ResumeThread succeeded with previous suspend count one'
  Assert-T36 ($types -contains 'ResumeThreadApiReturned') 'Broker point 9: Broker durably recorded native return before child exit'
  Assert-T36 (-not($types -contains 'ProcessTerminalEvidenceCommitted')) 'Broker point 9: terminal commit did not occur after exact child exit'
  Assert-T36 (-not(Test-Path -LiteralPath (Join-Path $Broker.Root ([string]$Active.ProcessExecutionId+'.terminal.json')) -PathType Leaf)) 'Broker point 9: terminal record file remains absent'
 }
 if($Point -ge 7){
  Assert-T36 ([int]$resume[0].nativeSuccess -eq 1 -and [int]$resume[0].processId -gt 0 -and [int]$resume[0].threadId -gt 0 -and [int]$resume[0].identityEvidenceValid -eq 1) ("Broker point "+$Point+": successful native ResumeThread result includes exact PID/TID and identity evidence")
  Assert-T36 ([int]$Active.ResumeAuthorizationCommitCount -eq 1) ("Broker point "+$Point+": exactly one HGC authorization is durable")
  Assert-T36 ([string]$Active.ProcessDispatchId -match '^[0-9a-f]{32}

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
$script:T36ProvisioningSid = 'S-1-5-18'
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
 return $true
}
function Get-T36Property {
 param($Object,[string]$Name,$Default=$null)
 if($null -eq $Object){return $Default}
 $property=$Object.PSObject.Properties[$Name]
 if($null -eq $property){return $Default}
 return $property.Value
}
$script:T36RealWriteAtomic=(Get-Item -LiteralPath Function:\Write-LocalAIHgcAtomicJson).ScriptBlock
function Write-LocalAIHgcAtomicJson {
 param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)]$Value)
 & $script:T36RealWriteAtomic -Path $Path -Value $Value
 $script:T36AtomicWriteCount++
 Write-T36JournalTrace -Kind 'HgcAtomicJsonFlushedAndReadBack' -Path $Path
}
$script:T36RealAddJournalEvent=(Get-Item -LiteralPath Function:\Add-LocalAIHgcJournalEvent).ScriptBlock
function Add-LocalAIHgcJournalEvent {
 param([Parameter(Mandatory=$true)][string]$JournalRoot,[Parameter(Mandatory=$true)]$Event)
 & $script:T36RealAddJournalEvent -JournalRoot $JournalRoot -Event $Event
 $script:T36EventWriteCount++
 Write-T36JournalTrace -Kind 'HgcEventAppendFlushed' -Path (Join-Path $JournalRoot 'events.jsonl')
}
function Get-T36ActiveJournal {$path=Join-Path (Join-Path $script:T36CaseRoot 'hgc') 'Journal\active.json';if(-not(Test-Path -LiteralPath $path -PathType Leaf)){return $null};return(Get-Content -LiteralPath $path -Raw -Encoding UTF8|ConvertFrom-Json)}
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
  $fixture=Invoke-LocalAIHgcNoInferenceBrokerFixtureInternal -Lease $admission.Lease -FixtureId ([string]$config.FixtureId) -ExpectedBrokerInstanceId ([string]$config.BrokerInstanceId)
  $active=Get-T36ActiveJournal
  Write-T36WorkerResult ([pscustomobject]@{
   Status='FixtureReturned';FixtureStatus=[string]$fixture.Status
   ProcessExecutionId=[string]$fixture.ProcessExecutionId;PrepareMessageId=[string]$fixture.PrepareMessageId
   DispatchId=[string]$fixture.DispatchId;BrokerInstanceId=[string]$fixture.BrokerInstanceId
   ResumePreviousSuspendCount=[int]$fixture.ResumeResult.PreviousSuspendCount
   ActiveState=[string]$active.State;ProcessLaunchIntentState=[string]$active.ProcessLaunchIntentState
   HgcAtomicWriteCount=[int]$script:T36AtomicWriteCount;HgcJournalEventWriteCount=[int]$script:T36EventWriteCount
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
  ActiveState=[string](Get-T36Property -Object $active -Name 'State' -Default '')
  ProcessLaunchIntentState=[string](Get-T36Property -Object $active -Name 'ProcessLaunchIntentState' -Default '')
  ProcessExecutionId=[string](Get-T36Property -Object $active -Name 'ProcessExecutionId' -Default '')
  PrepareMessageId=[string](Get-T36Property -Object $active -Name 'ProcessPrepareMessageId' -Default '')
  ProcessRecordSha256=[string](Get-T36Property -Object $active -Name 'ProcessRecordSha256' -Default '')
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
function Get-T36EventIndex {
 param([object[]]$Events,[string]$Property,[string]$Value)
 for($i=0;$i -lt $Events.Count;$i++){if([string](Get-T36Property $Events[$i] $Property '') -eq $Value){return $i}}
 return -1
}
function Invoke-T36HgcLossPoint {
 param([Parameter(Mandatory=$true)][ValidateRange(10,16)][int]$Point,[switch]$SecondRestart)
 if(($Point -eq 16) -ne [bool]$SecondRestart){throw 'T36 point 16 alone requires -SecondRestart; other HGC points reject it.'}
 $start=$script:AssertionCount;$phase='HGC-loss-restart';$case=New-T36CaseRoot -Point $Point -Phase $phase
 $shim=$null;$broker=$null;$child=$null
 try{
  $shim=Compile-T36Shim -CaseRoot $case
  Set-T36CaseEnvironment -CaseRoot $case -ShimPath $shim.Path
  $lossPoint=if($Point -in @(13,14)){$Point}else{0}
  $broker=Start-T36Broker -CaseRoot $case -ShimPath $shim.Path -FaultPoint 0 -HgcLossPoint $lossPoint
  $fixtureId=if($Point -eq 16){'descendant-custody'}else{'stdout-stderr-exit7'}
  $stage=if($Point -eq 10){1}elseif($Point -eq 11){2}elseif($Point -eq 12){3}elseif($Point -eq 15){6}else{0}
  $caseId=[Guid]::NewGuid().ToString('N')
  $initial=Invoke-T36Worker -CaseRoot $case -CaseId $caseId -WorkspaceRoot (Join-Path $case 'workspace') -Action 'Fixture' -BrokerInstanceId $broker.InstanceId -FixtureId $fixtureId -HgcLossStage $stage -TimeoutSeconds 50
  if($Point -eq 16){
   Assert-T36 ($initial.ExitCode -eq 0 -and $null -ne $initial.Result -and [string]$initial.Result.Status -eq 'FixtureReturned') 'HGC point 16: initial descendant-custody fixture returned after one resume'
  }elseif($Point -in @(13,14)){
   Assert-T36 ($initial.ExitCode -eq 180) ("HGC point "+$Point+": Broker terminated the HGC worker after confirming the requested loss boundary")
  }else{
   Assert-T36 ($initial.ExitCode -eq (160+$stage)) ("HGC point "+$Point+": HGC exited at frozen loss barrier stage "+$stage)
  }

  $active=Get-T36Active -CaseRoot $case
  Assert-T36 ($null -ne $active) ("HGC point "+$Point+": active HGC journal survived the worker termination/restart")
  Assert-T36 ([string]$active.BrokerInstanceId -eq [string]$broker.InstanceId) ("HGC point "+$Point+": durable active state remains bound to the original Broker instance")
  Assert-T36SafetyState -Active $active -Label ("HGC point "+$Point)

  if($Point -eq 10){
   Assert-T36 ([string]$active.ProcessLaunchIntentState -eq 'IntentCommitted') 'HGC point 10: durable ProcessLaunchIntent committed before Prepare send'
   Assert-T36 ([string](Get-T36Property $active 'ProcessRecordSha256' '') -eq '') 'HGC point 10: no ProcessStartedInJob record or observer handoff exists'
   Assert-T36 (@((Get-T36NativeEvents $case)|Where-Object{[string]$_.event -eq 'CreateProcessWNativeResultCaptured'}).Count -eq 0) 'HGC point 10: native CreateProcessW was never entered'
  }elseif($Point -eq 11){
   Assert-T36 ([string]$active.ProcessLaunchIntentState -eq 'PreparedContainedWorkload') 'HGC point 11: prepared record/observer handoff was journaled before HGC loss'
   Assert-T36 ([bool]$active.ObserverTransferred) 'HGC point 11: exact observer handoff marker persisted'
   Assert-T36 ([int]$active.ResumeAuthorizationCommitCount -eq 0) 'HGC point 11: no authorization was committed before loss'
  }elseif($Point -eq 12){
   Assert-T36 ([string]$active.ProcessLaunchIntentState -eq 'ResumeAuthorizationCommitted') 'HGC point 12: authorization was durable before acknowledgement send'
   Assert-T36 ([int]$active.ResumeAuthorizationCommitCount -eq 1) 'HGC point 12: exactly one authorization commit is durable'
  }elseif($Point -in @(13,14)){
   Assert-T36 ([string]$active.ProcessLaunchIntentState -eq 'ResumeBoundaryRecorded') ("HGC point "+$Point+": same one-use authorization and acknowledgement were durable before loss")
   Assert-T36 ([int]$active.ResumeAuthorizationCommitCount -eq 1) ("HGC point "+$Point+": one original authorization/DispatchId remains")
  }elseif($Point -eq 15){
   Assert-T36 ([string]$active.ProcessLaunchIntentState -eq 'ProcessResumed') 'HGC point 15: HGC recorded actual resume result before loss'
   Assert-T36 ([int]$active.BrokerResumeThreadApiReturnCount -eq 1 -and [int]$active.ProcessResumedCount -eq 1) 'HGC point 15: exactly one Broker return and unsuspension were durably journaled'
  }elseif($Point -eq 16){
   Assert-T36 ([string]$active.ProcessLaunchIntentState -eq 'ProcessResumed') 'HGC point 16: same workload resumed before repeated HGC reattachment'
   Assert-T36 ($fixtureId -eq 'descendant-custody') 'HGC point 16: allowlisted descendant-custody fixture was selected'
  }

  if($Point -gt 10){$child=Get-T36NativeChild -CaseRoot $case;Assert-T36 ([int]$child.Identity.ProcessId -gt 0) ("HGC point "+$Point+": exact parent-retained observer identity is available")}
  $recordHash=[string](Get-T36Property $active 'ProcessRecordSha256' '')
  $executionId=[string](Get-T36Property $active 'ProcessExecutionId' '')
  $prepareId=[string](Get-T36Property $active 'ProcessPrepareMessageId' '')

  if($Point -eq 16){
   $firstRecovery=Invoke-T36Worker -CaseRoot $case -CaseId $caseId -WorkspaceRoot (Join-Path $case 'workspace') -Action 'Recovery' -BrokerInstanceId $broker.InstanceId -ProcessExecutionId $executionId -PrepareMessageId $prepareId -ProcessRecordSha256 $recordHash -CompleteAfterRecovery $false -HgcLossStage 7 -TimeoutSeconds 40
   Assert-T36 ($firstRecovery.ExitCode -eq 167) 'HGC point 16: first reattached HGC instance exited at the second-restart barrier'
   $active=Get-T36Active -CaseRoot $case
   Assert-T36 ([string]$active.ProcessExecutionId -eq $executionId -and [string]$active.ProcessPrepareMessageId -eq $prepareId) 'HGC point 16: first restart preserved exact ProcessExecutionId/PrepareMessageId'
   $recovery=Invoke-T36Worker -CaseRoot $case -CaseId $caseId -WorkspaceRoot (Join-Path $case 'workspace') -Action 'Recovery' -BrokerInstanceId $broker.InstanceId -ProcessExecutionId $executionId -PrepareMessageId $prepareId -ProcessRecordSha256 $recordHash -CompleteAfterRecovery $true -TimeoutSeconds 70
  }else{
   $recovery=Invoke-T36Worker -CaseRoot $case -CaseId $caseId -WorkspaceRoot (Join-Path $case 'workspace') -Action 'Recovery' -BrokerInstanceId $broker.InstanceId -ProcessExecutionId $executionId -PrepareMessageId $prepareId -ProcessRecordSha256 $recordHash -CompleteAfterRecovery $true -TimeoutSeconds 70
  }

  Assert-T36 ($recovery.ExitCode -eq 0 -and $null -ne $recovery.Result) ("HGC point "+$Point+": recovery worker completed and wrote a durable result")
  if($Point -eq 10){
   Assert-T36 ([string]$recovery.Result.Status -eq 'PrepareNotAcceptedReconciled') 'HGC point 10: same live Broker definitively proved PrepareNotAccepted'
   Assert-T36 ([bool]$recovery.Result.LeaseReleased -and [string]$recovery.Result.ActiveState -eq 'Free') 'HGC point 10: lane release followed durable NotAccepted proof'
   Assert-T36 ([int]$recovery.Result.ProcessStartCount -eq 0 -and [int]$recovery.Result.ProcessCreatedCount -eq 0) 'HGC point 10: Broker proof contains zero native process creation calls'
  }else{
   Assert-T36 ([string]$recovery.Result.Status -eq 'ReattachedToSameLiveBroker') ("HGC point "+$Point+": reattached to the same live Broker instance")
   Assert-T36 ([string]$recovery.Result.BrokerInstanceId -eq [string]$broker.InstanceId) ("HGC point "+$Point+": Broker instance identity is unchanged")
   Assert-T36 ([string]$recovery.Result.ProcessExecutionId -eq $executionId) ("HGC point "+$Point+": same ProcessExecutionId was preserved")
   Assert-T36 ([string]$recovery.Result.PrepareMessageId -eq $prepareId) ("HGC point "+$Point+": same PrepareMessageId was preserved")
   Assert-T36 ([int]$recovery.Result.ObserverProcessId -eq [int]$recovery.Result.RecordProcessId) ("HGC point "+$Point+": fresh exact observer PID matches durable Broker record")
   Assert-T36 ([Int64]$recovery.Result.ObserverCreationFileTimeUtc -eq [Int64]$recovery.Result.RecordCreationFileTimeUtc) ("HGC point "+$Point+": fresh observer creation FILETIME matches durable Broker record")
   Assert-T36 ([bool]$recovery.Result.NoPidReopen -and [bool]$recovery.Result.NoProcessScan) ("HGC point "+$Point+": no PID reopening or process scanning occurred")
   Assert-T36 ([string]$recovery.Result.CompletionStatus -eq 'DeterministicNoInferenceCompleted') ("HGC point "+$Point+": terminal evidence was reconciled through the original Broker")
   Assert-T36 ([bool]$recovery.Result.LeaseReleased -and [string]$recovery.Result.ActiveStateAfterCompletion -eq 'Free') ("HGC point "+$Point+": lease release followed durable terminal evidence only")
   Assert-T36 ([int]$recovery.Result.TerminalJobActiveProcessCount -eq 0) ("HGC point "+$Point+": terminal record proves the Job is empty")
   if($Point -in @(13,14,15)){Assert-T36 ([int]$recovery.Result.TerminalExitCode -eq 7) ("HGC point "+$Point+": resumed stdout-stderr fixture completed naturally with exit code 7")}
   if($Point -eq 16){Assert-T36 ([int]$recovery.Result.TerminalExitCode -eq 0) 'HGC point 16: parent fixture process completed successfully while descendant stayed in custody'}
   Assert-T36 ($recovery.Result.TerminalStdoutSha256 -match '^[0-9a-f]{64}
) ("Broker point "+$Point+": original DispatchId remains canonical")
 }
}
function Invoke-T36BrokerCrashPoint {
 param([Parameter(Mandatory=$true)][ValidateRange(1,9)][int]$Point)
 $start=$script:AssertionCount;$phase='Broker-loss';$case=New-T36CaseRoot -Point $Point -Phase $phase
 $shim=$null;$broker=$null;$child=$null
 try{
  $shim=Compile-T36Shim -CaseRoot $case
  Set-T36CaseEnvironment -CaseRoot $case -ShimPath $shim.Path
  $broker=Start-T36Broker -CaseRoot $case -ShimPath $shim.Path -FaultPoint $Point -HgcLossPoint 0
  $caseId=[Guid]::NewGuid().ToString('N')
  $fixture=Invoke-T36Worker -CaseRoot $case -CaseId $caseId -WorkspaceRoot (Join-Path $case 'workspace') -Action 'Fixture' -BrokerInstanceId $broker.InstanceId -FixtureId 'stdout-stderr-exit7' -TimeoutSeconds 50
  if($Point -eq 9){
   Assert-T36 ($fixture.ExitCode -eq 0 -and $null -ne $fixture.Result -and [string]$fixture.Result.Status -eq 'FixtureReturned') 'Broker point 9: HGC fixture resumed the child before terminal crash injection'
   $active=Get-T36Active $case;$child=Get-T36NativeChild $case
   $exit=Wait-T36ExactChildExit -Child $child -TimeoutSeconds 12
   Assert-T36 ($exit.Exited -and [UInt32]$exit.ExitCode -eq 7) 'Broker point 9: exact observer proves fixture child exited with code 7'
   $recovery=Invoke-T36Worker -CaseRoot $case -CaseId $caseId -WorkspaceRoot (Join-Path $case 'workspace') -Action 'Recovery' -BrokerInstanceId $broker.InstanceId -ProcessExecutionId ([string]$active.ProcessExecutionId) -PrepareMessageId ([string]$active.ProcessPrepareMessageId) -ProcessRecordSha256 ([string]$active.ProcessRecordSha256) -CompleteAfterRecovery $false -TimeoutSeconds 30
   Assert-T36 ($recovery.ExitCode -eq 0 -and $null -ne $recovery.Result -and [string]$recovery.Result.Status -eq 'BlockedUnresolved') 'Broker point 9: failed terminal query persisted BlockedUnresolved HGC state'
  }else{
   Assert-T36 ($fixture.ExitCode -eq 0 -and $null -ne $fixture.Result -and [string]$fixture.Result.Status -eq 'WorkerFailed') ("Broker point "+$Point+": HGC worker recorded interrupted IPC as unresolved failure")
  }
  $brokerExit=Wait-RunnerChild -Process $broker.Process -TimeoutSeconds 20 -Role ('Broker fault point '+$Point)
  Assert-T36 ($brokerExit -eq (80+$Point)) ("Broker point "+$Point+": Broker terminated at the exact injected fault boundary")
  $active=Get-T36Active $case
  Assert-T36SafetyState -Active $active -Label ("Broker point "+$Point)
  Assert-T36NoRetry -CaseRoot $case -Label ("Broker point "+$Point) -Active $active
  if($Point -ne 9){Assert-T36 ([string]$active.ProcessLaunchIntentState -eq 'OutcomeUnknown') ("Broker point "+$Point+": HGC preserved OutcomeUnknown rather than releasing lane")}else{Assert-T36 ([string]$active.State -eq 'BlockedUnresolved') 'Broker point 9: HGC remains durably BlockedUnresolved'}
  Assert-T36 ([string]$active.State -notin @('Free','RestoredVerified')) ("Broker point "+$Point+": host lane was not prematurely released")
  Assert-T36BrokerFaultJournal -Point $Point -CaseRoot $case -Active $active -Broker $broker
  if($Point -ge 2){
   if($null -eq $child){$child=Get-T36NativeChild $case}
   Assert-T36 ([int]$child.Identity.ProcessId -gt 0) ("Broker point "+$Point+": exact identity is obtained from retained handle, not PID reopening")
   $processExit=Wait-T36ExactChildExit -Child $child -TimeoutSeconds 15
   Assert-T36 $processExit.Exited ("Broker point "+$Point+": exact process observer confirms child is no longer running")
   if($Point -eq 9){Assert-T36 ([UInt32]$processExit.ExitCode -eq 7) 'Broker point 9: naturally exited fixture has exit code 7'}else{Assert-T36 ([UInt32]$processExit.ExitCode -ne 7) ("Broker point "+$Point+": Broker/Job loss terminated the child, not fixture completion")}
  }
  Assert-T36JournalDurability -CaseRoot $case -Label ("Broker point "+$Point)
  $hashes=Get-T36EvidenceHashes -CaseRoot $case -BrokerRoot $broker.Root
  $detail=switch($Point){
   1 {'durable intent; no CreateProcessW entry; Broker died before native creation'}
   2 {'real CreateProcessW success/PID/TID/FILETIME captured; shim return held before ProcessFactory; no ProcessStartedInJob commit'}
   3 {'native CreateProcessW result returned to ProcessFactory; Broker died before Job/record verification'}
   4 {'durable ProcessStartedInJob record; Broker died before HGC observer handoff'}
   5 {'HGC received and journaled exact observer; Broker died on Ping before authorization'}
   6 {'HGC authorization committed; Broker died before ResumeBoundaryRecorded validation'}
   7 {'real ResumeThread previous-count=1 captured; shim return held before ProcessFactory; no Broker return evidence'}
   8 {'real ResumeThread result returned to ProcessFactory; Broker died before durable return evidence'}
   9 {'exact child exit and Job empty; Broker died before terminal record commit'}
  }
  Add-T36PointResult -Point $Point -Phase $phase -Status 'PASS' -Details $detail -AssertionStart $start -CaseRoot $case -Hashes $hashes
 }finally{if($null -ne $child-and$null -ne $child.Handle){try{$child.Handle.Dispose()}catch{}};Stop-T36Broker $broker}
}
function Add-T36PointResult {
 param([int]$Point,[string]$Phase,[string]$Status,[string]$Details,[int]$AssertionStart,[string]$CaseRoot='',[object[]]$Hashes=@())
 $record=[pscustomobject]@{Point=$Point;Phase=$Phase;Status=$Status;Details=$Details;Assertions=[int]($script:AssertionCount-$AssertionStart);CaseRoot=$CaseRoot;EvidenceHashes=@($Hashes)}
 [void]$script:PointResults.Add($record)
 Write-Host ('P6B_T36_POINT_RESULT: {0}={1}; Assertions={2}; {3}' -f $Point,$Status,$record.Assertions,$Details)
 if(-not [string]::IsNullOrWhiteSpace($CaseRoot)){
  foreach($event in @(Get-T36NativeEvents $CaseRoot)){
   $name=[string](Get-T36Property $event 'event' '')
   $boundary=[string](Get-T36Property $event 'boundary' '')
   $success=[string](Get-T36Property $event 'nativeSuccess' '')
   $prev=[string](Get-T36Property $event 'previousSuspendCount' '')
   if(-not[string]::IsNullOrWhiteSpace($name)-or-not[string]::IsNullOrWhiteSpace($boundary)){
    Write-Host ('P6B_T36_BOUNDARY_EVIDENCE: point={0}; event={1}; boundary={2}; nativeSuccess={3}; previousSuspendCount={4}' -f $Point,$name,$boundary,$success,$prev)
   }
  }
  foreach($hash in @($Hashes)){
   Write-Host ('P6B_T36_EVIDENCE_FILE: point={0}; exists={1}; file={2}; sha256={3}' -f $Point,$hash.Exists,$hash.Path,$hash.Sha256)
  }
 }
}
function Invoke-T36PointGuard {
 param([int]$Point,[ValidateSet('Broker-loss','HGC-loss-restart')][string]$Phase,[scriptblock]$Action)
 $start=$script:AssertionCount
 try{& $Action}
 catch{
  $existing=@($script:PointResults|Where-Object{[int]$_.Point -eq $Point})
  if($existing.Count -eq 0){Add-T36PointResult -Point $Point -Phase $Phase -Status 'FAIL' -Details ([string]$_.Exception.Message) -AssertionStart $start}
  throw
 }
}
function Write-T36Summary {
 param([string]$Outcome,[string]$Failure)
 $lines=New-Object System.Collections.ArrayList
 [void]$lines.Add('### P6B-T36 native-boundary integration matrix')
 [void]$lines.Add('')
 [void]$lines.Add(('- Overall result: **'+$Outcome+'**'))
 [void]$lines.Add(('- Assertion count: **'+$script:AssertionCount+'**'))
 [void]$lines.Add('- Broker unit suite: separate required broker_unit workflow job; see its own step result.')
 [void]$lines.Add('- PipelineRunner contract suite: separate required pipeline_contract workflow job; see its own step result.')
 [void]$lines.Add('- Scope: Windows PowerShell 5.1; CI-only shim; no inference/generation; all case roots beneath RUNNER_TEMP.')
 if(-not [string]::IsNullOrWhiteSpace($Failure)){[void]$lines.Add(('- Stop reason: '+$Failure))}
 [void]$lines.Add('')
 [void]$lines.Add('| T36 point | Family | Result | Assertions | Boundary / oracle |')
 [void]$lines.Add('|---:|---|---|---:|---|')
 foreach($item in $script:PointResults){
  $detail=([string]$item.Details).Replace('|','/')
  [void]$lines.Add(('| {0} | {1} | {2} | {3} | {4} |' -f $item.Point,$item.Phase,$item.Status,$item.Assertions,$detail))
  foreach($hash in @($item.EvidenceHashes)){
   [void]$lines.Add(('- Point '+$item.Point+' evidence exists='+[string]$hash.Exists+' SHA-256='+[string]$hash.Sha256+'  '+[string]$hash.Path))
  }
 }
 $body=($lines -join [Environment]::NewLine)+[Environment]::NewLine
 if(-not [string]::IsNullOrWhiteSpace($script:SummaryPath)){[IO.File]::AppendAllText($script:SummaryPath,$body,(New-Object Text.UTF8Encoding($false)))}
 Write-Host $body
}
function Invoke-T36SuiteScript {
 param([string]$Path,[string]$Label)
 if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){throw($Label+' test script is missing: '+$Path)}
 $stdout=Join-Path $env:RUNNER_TEMP ($Label.Replace(' ','_')+'.stdout.log')
 $stderr=Join-Path $env:RUNNER_TEMP ($Label.Replace(' ','_')+'.stderr.log')
 $child=Start-RunnerChild -Arguments @('-NoLogo','-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-File',$Path) -StdoutPath $stdout -StderrPath $stderr
 $exit=Wait-RunnerChild -Process $child -TimeoutSeconds 90 -Role $Label
 if($exit -ne 0){throw($Label+' failed with exit '+$exit+'. stdout='+$stdout+'; stderr='+$stderr)}
 Write-Host ('P6B_T36_SEPARATE_SUITE_RESULT: '+$Label+'=PASS')
}

$failure=''
$outcome='FAIL'
try{
 Assert-T36 ($PSVersionTable.PSVersion.Major -eq 5 -and $PSVersionTable.PSVersion.Minor -eq 1 -and $PSVersionTable.PSEdition -eq 'Desktop') 'integration harness is executing under Windows PowerShell 5.1 Desktop'
 Assert-T36 ([Environment]::Is64BitProcess) 'integration harness is a 64-bit process'
 Assert-T36 ($env:GITHUB_ACTIONS -eq 'true') 'GitHub Actions CI environment is explicitly confirmed'
 Assert-T36 ($env:LOCALAI_P6B_TEST_HARNESS -eq '1') 'P6B test-harness environment flag is explicitly confirmed'
 Assert-T36 (-not [string]::IsNullOrWhiteSpace($env:RUNNER_TEMP)) 'RUNNER_TEMP is available'
 Assert-T36 ([IO.Path]::GetFullPath($script:RepoRoot) -eq [IO.Path]::GetFullPath($env:GITHUB_WORKSPACE)) 'repository root is the Actions checkout workspace'

 $script:Compiler=Initialize-VsX64Compiler
 $script:ClPath=$script:Compiler.ClPath
 $controllerRoot=Join-Path $env:RUNNER_TEMP ('P6B_T36_CONTROLLER_'+[Guid]::NewGuid().ToString('N'))
 New-Item -ItemType Directory -Path $controllerRoot -Force|Out-Null
 $controllerShim=Compile-T36Shim -CaseRoot $controllerRoot
 Set-T36CaseEnvironment -CaseRoot $controllerRoot -ShimPath $controllerShim.Path
 Remove-Item Env:LOCALAI_P6B_TESTHARNESS_SWITCH -ErrorAction SilentlyContinue
 Assert-T36 (Test-Path -LiteralPath $script:BrokerHostPath -PathType Leaf) 'ProcessBrokerHost source is present'
 Assert-T36 (Test-Path -LiteralPath $script:FactoryPath -PathType Leaf) 'authorized ProcessFactory source is present'
 Assert-T36 (Test-Path -LiteralPath $script:ShimSourcePath -PathType Leaf) 'authorized native boundary shim source is present'

 # Parent runner loads native identity/observer helpers only. Its explicit
 # -TestHarness switch is absent, so it never invokes shim API functions.
 . $script:FactoryPath
 $identity=Get-LocalAIProcessBrokerNativeIdentity
 Assert-T36 (-not [string]::IsNullOrWhiteSpace([string]$identity.OwnerSid) -and [int]$identity.SessionId -eq [int][Diagnostics.Process]::GetCurrentProcess().SessionId) 'controller OwnerSid/session are from the actual Windows token'
 Assert-T36 ([int]$identity.ProcessId -eq $PID) 'controller identity belongs to the exact orchestrator process'
 [IO.File]::WriteAllText($script:WorkerPath,$workerContent,(New-Object Text.UTF8Encoding($false)))
 Assert-T36 (Test-Path -LiteralPath $script:WorkerPath -PathType Leaf) 'literal HGC worker here-string materialized beneath RUNNER_TEMP'

 # Verify every dependency outside Decision 62's four-path write scope.
 $pinned=@(
  @('LocalAI/Launcher/Engine/Coordination/ProcessBrokerClient.ps1','82ce18c4d30d1eb8cac8f5442efaeec78b62610f'),
  @('LocalAI/Launcher/Engine/Coordination/ProcessBrokerProtocol.ps1','948bc863eccca988c1ad17a47ee0d85348e5b4ae'),
  @('LocalAI/Launcher/Engine/Coordination/HostGenerationCoordinator.ps1','4cdd1efdd880d13b1d267ab1b634eb33bfe00d19'),
  @('Tests/FirstRC/Test-ProcessBroker.ps1','8ede28dac4c88aa7a7fd13c1be34c1293f59fe9f'),
  @('Tests/FirstRC/Test-PipelineIntegrationContract.ps1','eec4158252b1379e45141bde6206b2444d5030e2')
 )
 foreach($pair in $pinned){
  $actual=(& git -C $script:RepoRoot hash-object -- ([string]$pair[0])).Trim()
  if($LASTEXITCODE -ne 0){throw('git hash-object failed for '+[string]$pair[0])}
  Assert-T36 ($actual -eq [string]$pair[1]) ('unchanged dependency blob pin matches: '+[string]$pair[0])
 }

 # Execute the original normative 16-point T36 matrix.
 for($point=1;$point -le 9;$point++){
  Invoke-T36PointGuard -Point $point -Phase 'Broker-loss' -Action { Invoke-T36BrokerCrashPoint -Point $point }
 }
 Invoke-T36PointGuard -Point 10 -Phase 'HGC-loss-restart' -Action { Invoke-T36HgcLossPoint -Point 10 }
 Invoke-T36PointGuard -Point 11 -Phase 'HGC-loss-restart' -Action { Invoke-T36HgcLossPoint -Point 11 }
 Invoke-T36PointGuard -Point 12 -Phase 'HGC-loss-restart' -Action { Invoke-T36HgcLossPoint -Point 12 }
 Invoke-T36PointGuard -Point 13 -Phase 'HGC-loss-restart' -Action { Invoke-T36HgcLossPoint -Point 13 }
 Invoke-T36PointGuard -Point 14 -Phase 'HGC-loss-restart' -Action { Invoke-T36HgcLossPoint -Point 14 }
 Invoke-T36PointGuard -Point 15 -Phase 'HGC-loss-restart' -Action { Invoke-T36HgcLossPoint -Point 15 }
 Invoke-T36PointGuard -Point 16 -Phase 'HGC-loss-restart' -Action { Invoke-T36HgcLossPoint -Point 16 -SecondRestart }
 $outcome='PASS'
}
catch{
 $failure=[string]$_.Exception.Message
 Write-Error ('P6B_T36_MATRIX_STOP: '+$failure)
}
finally{
 for($point=1;$point -le 16;$point++){
  if(@($script:PointResults|Where-Object{[int]$_.Point -eq $point}).Count -eq 0){
   $phase=if($point -le 9){'Broker-loss'}else{'HGC-loss-restart'}
   $detail=if([string]::IsNullOrWhiteSpace($failure)){'No result emitted before runner termination'}else{'Stopped after earlier failure: '+$failure}
   Add-T36PointResult -Point $point -Phase $phase -Status 'NOT RUN' -Details $detail -AssertionStart $script:AssertionCount
  }
 }
 try{Write-T36Summary -Outcome $outcome -Failure $failure}catch{Write-Error ('P6B_T36_SUMMARY_FAILED: '+$_.Exception.Message)}
}
if(-not [string]::IsNullOrWhiteSpace($failure)){throw $failure}
Write-Host ('P6B_T36_MATRIX_RESULT: PASS; points=16; assertions='+$script:AssertionCount)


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
$script:T36ProvisioningSid = 'S-1-5-18'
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
 return $true
}
function Get-T36Property {
 param($Object,[string]$Name,$Default=$null)
 if($null -eq $Object){return $Default}
 $property=$Object.PSObject.Properties[$Name]
 if($null -eq $property){return $Default}
 return $property.Value
}
$script:T36RealWriteAtomic=(Get-Item -LiteralPath Function:\Write-LocalAIHgcAtomicJson).ScriptBlock
function Write-LocalAIHgcAtomicJson {
 param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)]$Value)
 & $script:T36RealWriteAtomic -Path $Path -Value $Value
 $script:T36AtomicWriteCount++
 Write-T36JournalTrace -Kind 'HgcAtomicJsonFlushedAndReadBack' -Path $Path
}
$script:T36RealAddJournalEvent=(Get-Item -LiteralPath Function:\Add-LocalAIHgcJournalEvent).ScriptBlock
function Add-LocalAIHgcJournalEvent {
 param([Parameter(Mandatory=$true)][string]$JournalRoot,[Parameter(Mandatory=$true)]$Event)
 & $script:T36RealAddJournalEvent -JournalRoot $JournalRoot -Event $Event
 $script:T36EventWriteCount++
 Write-T36JournalTrace -Kind 'HgcEventAppendFlushed' -Path (Join-Path $JournalRoot 'events.jsonl')
}
function Get-T36ActiveJournal {$path=Join-Path (Join-Path $script:T36CaseRoot 'hgc') 'Journal\active.json';if(-not(Test-Path -LiteralPath $path -PathType Leaf)){return $null};return(Get-Content -LiteralPath $path -Raw -Encoding UTF8|ConvertFrom-Json)}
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
  $fixture=Invoke-LocalAIHgcNoInferenceBrokerFixtureInternal -Lease $admission.Lease -FixtureId ([string]$config.FixtureId) -ExpectedBrokerInstanceId ([string]$config.BrokerInstanceId)
  $active=Get-T36ActiveJournal
  Write-T36WorkerResult ([pscustomobject]@{
   Status='FixtureReturned';FixtureStatus=[string]$fixture.Status
   ProcessExecutionId=[string]$fixture.ProcessExecutionId;PrepareMessageId=[string]$fixture.PrepareMessageId
   DispatchId=[string]$fixture.DispatchId;BrokerInstanceId=[string]$fixture.BrokerInstanceId
   ResumePreviousSuspendCount=[int]$fixture.ResumeResult.PreviousSuspendCount
   ActiveState=[string]$active.State;ProcessLaunchIntentState=[string]$active.ProcessLaunchIntentState
   HgcAtomicWriteCount=[int]$script:T36AtomicWriteCount;HgcJournalEventWriteCount=[int]$script:T36EventWriteCount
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
  ActiveState=[string](Get-T36Property -Object $active -Name 'State' -Default '')
  ProcessLaunchIntentState=[string](Get-T36Property -Object $active -Name 'ProcessLaunchIntentState' -Default '')
  ProcessExecutionId=[string](Get-T36Property -Object $active -Name 'ProcessExecutionId' -Default '')
  PrepareMessageId=[string](Get-T36Property -Object $active -Name 'ProcessPrepareMessageId' -Default '')
  ProcessRecordSha256=[string](Get-T36Property -Object $active -Name 'ProcessRecordSha256' -Default '')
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
# T36_RUNNER_IMPLEMENTATION
 -and $recovery.Result.TerminalStderrSha256 -match '^[0-9a-f]{64}
) ("Broker point "+$Point+": original DispatchId remains canonical")
 }
}
function Invoke-T36BrokerCrashPoint {
 param([Parameter(Mandatory=$true)][ValidateRange(1,9)][int]$Point)
 $start=$script:AssertionCount;$phase='Broker-loss';$case=New-T36CaseRoot -Point $Point -Phase $phase
 $shim=$null;$broker=$null;$child=$null
 try{
  $shim=Compile-T36Shim -CaseRoot $case
  Set-T36CaseEnvironment -CaseRoot $case -ShimPath $shim.Path
  $broker=Start-T36Broker -CaseRoot $case -ShimPath $shim.Path -FaultPoint $Point -HgcLossPoint 0
  $caseId=[Guid]::NewGuid().ToString('N')
  $fixture=Invoke-T36Worker -CaseRoot $case -CaseId $caseId -WorkspaceRoot (Join-Path $case 'workspace') -Action 'Fixture' -BrokerInstanceId $broker.InstanceId -FixtureId 'stdout-stderr-exit7' -TimeoutSeconds 50
  if($Point -eq 9){
   Assert-T36 ($fixture.ExitCode -eq 0 -and $null -ne $fixture.Result -and [string]$fixture.Result.Status -eq 'FixtureReturned') 'Broker point 9: HGC fixture resumed the child before terminal crash injection'
   $active=Get-T36Active $case;$child=Get-T36NativeChild $case
   $exit=Wait-T36ExactChildExit -Child $child -TimeoutSeconds 12
   Assert-T36 ($exit.Exited -and [UInt32]$exit.ExitCode -eq 7) 'Broker point 9: exact observer proves fixture child exited with code 7'
   $recovery=Invoke-T36Worker -CaseRoot $case -CaseId $caseId -WorkspaceRoot (Join-Path $case 'workspace') -Action 'Recovery' -BrokerInstanceId $broker.InstanceId -ProcessExecutionId ([string]$active.ProcessExecutionId) -PrepareMessageId ([string]$active.ProcessPrepareMessageId) -ProcessRecordSha256 ([string]$active.ProcessRecordSha256) -CompleteAfterRecovery $false -TimeoutSeconds 30
   Assert-T36 ($recovery.ExitCode -eq 0 -and $null -ne $recovery.Result -and [string]$recovery.Result.Status -eq 'BlockedUnresolved') 'Broker point 9: failed terminal query persisted BlockedUnresolved HGC state'
  }else{
   Assert-T36 ($fixture.ExitCode -eq 0 -and $null -ne $fixture.Result -and [string]$fixture.Result.Status -eq 'WorkerFailed') ("Broker point "+$Point+": HGC worker recorded interrupted IPC as unresolved failure")
  }
  $brokerExit=Wait-RunnerChild -Process $broker.Process -TimeoutSeconds 20 -Role ('Broker fault point '+$Point)
  Assert-T36 ($brokerExit -eq (80+$Point)) ("Broker point "+$Point+": Broker terminated at the exact injected fault boundary")
  $active=Get-T36Active $case
  Assert-T36SafetyState -Active $active -Label ("Broker point "+$Point)
  Assert-T36NoRetry -CaseRoot $case -Label ("Broker point "+$Point) -Active $active
  if($Point -ne 9){Assert-T36 ([string]$active.ProcessLaunchIntentState -eq 'OutcomeUnknown') ("Broker point "+$Point+": HGC preserved OutcomeUnknown rather than releasing lane")}else{Assert-T36 ([string]$active.State -eq 'BlockedUnresolved') 'Broker point 9: HGC remains durably BlockedUnresolved'}
  Assert-T36 ([string]$active.State -notin @('Free','RestoredVerified')) ("Broker point "+$Point+": host lane was not prematurely released")
  Assert-T36BrokerFaultJournal -Point $Point -CaseRoot $case -Active $active -Broker $broker
  if($Point -ge 2){
   if($null -eq $child){$child=Get-T36NativeChild $case}
   Assert-T36 ([int]$child.Identity.ProcessId -gt 0) ("Broker point "+$Point+": exact identity is obtained from retained handle, not PID reopening")
   $processExit=Wait-T36ExactChildExit -Child $child -TimeoutSeconds 15
   Assert-T36 $processExit.Exited ("Broker point "+$Point+": exact process observer confirms child is no longer running")
   if($Point -in @(7,8,9)){Assert-T36 ([UInt32]$processExit.ExitCode -eq 7) ("Broker point "+$Point+": resumed fixture exact exit code is 7")}
  }
  Assert-T36JournalDurability -CaseRoot $case -Label ("Broker point "+$Point)
  $hashes=Get-T36EvidenceHashes -CaseRoot $case -BrokerRoot $broker.Root
  Add-T36PointResult -Point $Point -Phase $phase -Status 'PASS' -Details 'native/Broker/HGC fault oracle and fail-closed custody verified' -AssertionStart $start -CaseRoot $case -Hashes $hashes
 }finally{if($null -ne $child-and$null -ne $child.Handle){try{$child.Handle.Dispose()}catch{}};Stop-T36Broker $broker}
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
$script:T36ProvisioningSid = 'S-1-5-18'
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
 return $true
}
function Get-T36Property {
 param($Object,[string]$Name,$Default=$null)
 if($null -eq $Object){return $Default}
 $property=$Object.PSObject.Properties[$Name]
 if($null -eq $property){return $Default}
 return $property.Value
}
$script:T36RealWriteAtomic=(Get-Item -LiteralPath Function:\Write-LocalAIHgcAtomicJson).ScriptBlock
function Write-LocalAIHgcAtomicJson {
 param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)]$Value)
 & $script:T36RealWriteAtomic -Path $Path -Value $Value
 $script:T36AtomicWriteCount++
 Write-T36JournalTrace -Kind 'HgcAtomicJsonFlushedAndReadBack' -Path $Path
}
$script:T36RealAddJournalEvent=(Get-Item -LiteralPath Function:\Add-LocalAIHgcJournalEvent).ScriptBlock
function Add-LocalAIHgcJournalEvent {
 param([Parameter(Mandatory=$true)][string]$JournalRoot,[Parameter(Mandatory=$true)]$Event)
 & $script:T36RealAddJournalEvent -JournalRoot $JournalRoot -Event $Event
 $script:T36EventWriteCount++
 Write-T36JournalTrace -Kind 'HgcEventAppendFlushed' -Path (Join-Path $JournalRoot 'events.jsonl')
}
function Get-T36ActiveJournal {$path=Join-Path (Join-Path $script:T36CaseRoot 'hgc') 'Journal\active.json';if(-not(Test-Path -LiteralPath $path -PathType Leaf)){return $null};return(Get-Content -LiteralPath $path -Raw -Encoding UTF8|ConvertFrom-Json)}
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
  $fixture=Invoke-LocalAIHgcNoInferenceBrokerFixtureInternal -Lease $admission.Lease -FixtureId ([string]$config.FixtureId) -ExpectedBrokerInstanceId ([string]$config.BrokerInstanceId)
  $active=Get-T36ActiveJournal
  Write-T36WorkerResult ([pscustomobject]@{
   Status='FixtureReturned';FixtureStatus=[string]$fixture.Status
   ProcessExecutionId=[string]$fixture.ProcessExecutionId;PrepareMessageId=[string]$fixture.PrepareMessageId
   DispatchId=[string]$fixture.DispatchId;BrokerInstanceId=[string]$fixture.BrokerInstanceId
   ResumePreviousSuspendCount=[int]$fixture.ResumeResult.PreviousSuspendCount
   ActiveState=[string]$active.State;ProcessLaunchIntentState=[string]$active.ProcessLaunchIntentState
   HgcAtomicWriteCount=[int]$script:T36AtomicWriteCount;HgcJournalEventWriteCount=[int]$script:T36EventWriteCount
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
  ActiveState=[string](Get-T36Property -Object $active -Name 'State' -Default '')
  ProcessLaunchIntentState=[string](Get-T36Property -Object $active -Name 'ProcessLaunchIntentState' -Default '')
  ProcessExecutionId=[string](Get-T36Property -Object $active -Name 'ProcessExecutionId' -Default '')
  PrepareMessageId=[string](Get-T36Property -Object $active -Name 'ProcessPrepareMessageId' -Default '')
  ProcessRecordSha256=[string](Get-T36Property -Object $active -Name 'ProcessRecordSha256' -Default '')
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
# T36_RUNNER_IMPLEMENTATION
) ("HGC point "+$Point+": stdout and stderr hashes are durable")
   if($Point -in @(11,12)){Assert-T36 ([int]$recovery.Result.ProcessResumedCount -eq 0) ("HGC point "+$Point+": child was not resumed without validated acknowledgement")}
   if($Point -in @(13,14,15,16)){Assert-T36 ([int]$recovery.Result.ProcessResumedCount -eq 1) ("HGC point "+$Point+": Broker supervised exactly one actual resumption")}
   if($Point -eq 16){
    $stdoutPath=[string]$recovery.Result.TerminalStdoutPath;$stderrPath=[string]$recovery.Result.TerminalStderrPath
    Assert-T36 ((Get-FileSha256 $stdoutPath) -eq [string]$recovery.Result.TerminalStdoutSha256) 'HGC point 16: parent/descendant stdout bytes match terminal hash'
    Assert-T36 ((Get-FileSha256 $stderrPath) -eq [string]$recovery.Result.TerminalStderrSha256) 'HGC point 16: descendant stderr bytes match terminal hash'
    $stdoutText=Get-Content -LiteralPath $stdoutPath -Raw -Encoding UTF8;$stderrText=Get-Content -LiteralPath $stderrPath -Raw -Encoding UTF8
    Assert-T36 ($stdoutText.Contains('P6B_PARENT_DESCENDANT_PID:') -and $stdoutText.Contains('P6B_DESCENDANT_STDOUT')) 'HGC point 16: parent and descendant stdout were captured'
    Assert-T36 ($stderrText.Contains('P6B_DESCENDANT_STDERR')) 'HGC point 16: descendant stderr was captured'
    $reattach=@((Get-T36HgcEvents $case)|Where-Object{[string]$_.EventType -eq 'ProcessBrokerHgcRecoveryReattached'})
    Assert-T36 ($reattach.Count -eq 2) 'HGC point 16: two same-Broker recovery events were durably recorded'
    $distinct=@($reattach|Select-Object -ExpandProperty ReattachedHgcPid -Unique)
    Assert-T36 ($distinct.Count -eq 2) 'HGC point 16: both recovery HGC processes had distinct identities'
   }
  }
  Assert-T36 (-not $broker.Process.HasExited) ("HGC point "+$Point+": original Broker remained alive through HGC restart")
  $after=Get-T36Active -CaseRoot $case
  Assert-T36SafetyState -Active $after -Label ("HGC point "+$Point+" after recovery")
  Assert-T36 ([string]$after.State -eq 'Free') ("HGC point "+$Point+": HGC lane became Free only after safe reconciliation")
  Assert-T36NoRetry -CaseRoot $case -Label ("HGC point "+$Point) -Active $after
  if($Point -eq 13){
   $events=Get-T36NativeEvents $case
   $lossIndex=Get-T36EventIndex -Events $events -Property 'boundary' -Value 'HgcPeerTerminationConfirmedBeforeResumeThreadShimEntry'
   $entryIndex=Get-T36EventIndex -Events $events -Property 'event' -Value 'ResumeThreadShimEntered'
   $resultIndex=Get-T36EventIndex -Events $events -Property 'event' -Value 'ResumeThreadShimNativeResultCaptured'
   Assert-T36 ($lossIndex -ge 0 -and $entryIndex -gt $lossIndex -and $resultIndex -gt $entryIndex) 'HGC point 13: HGC termination preceded real ResumeThread shim entry and native result capture'
  }elseif($Point -eq 14){
   $events=Get-T36NativeEvents $case
   $heldIndex=Get-T36EventIndex -Events $events -Property 'boundary' -Value 'ResumeThreadNativeResultCapturedAndReturnHeld'
   $lossIndex=Get-T36EventIndex -Events $events -Property 'boundary' -Value 'HgcPeerTerminationConfirmedWhileNativeResultHeld'
   $returnIndex=Get-T36EventIndex -Events $events -Property 'boundary' -Value 'ResumeThreadNativeResultReturnedToProcessFactoryBeforeBrokerEvidence'
   Assert-T36 ($heldIndex -ge 0 -and $lossIndex -gt $heldIndex -and $returnIndex -gt $lossIndex) 'HGC point 14: native result capture/hold, HGC exit and ProcessFactory return occurred in order'
  }
  Assert-T36JournalDurability -CaseRoot $case -Label ("HGC point "+$Point)
  $native=Get-T36NativeEvents $case
  if($Point -eq 10){
   Assert-T36 (@($native|Where-Object{[string]$_.event -eq 'CreateProcessWNativeResultCaptured'}).Count -eq 0) 'HGC point 10: no native CreateProcessW result occurred'
  }else{
   Assert-T36 (@($native|Where-Object{[string]$_.event -eq 'CreateProcessWNativeResultCaptured'}).Count -eq 1) ("HGC point "+$Point+": exactly one CreateProcessW native result exists")
  }
  if($Point -in @(13,14,15,16)){
   $resumeNative=@($native|Where-Object{[string]$_.event -eq 'ResumeThreadShimNativeResultCaptured'})
   Assert-T36 ($resumeNative.Count -eq 1) ("HGC point "+$Point+": exactly one real ResumeThread result was captured")
   Assert-T36 ([int]$resumeNative[0].nativeSuccess -eq 1 -and [int]$resumeNative[0].processId -gt 0 -and [int]$resumeNative[0].threadId -gt 0 -and [int]$resumeNative[0].identityEvidenceValid -eq 1) ("HGC point "+$Point+": native result proves successful exact thread resumption and identity")
   Assert-T36 (@((Get-T36BrokerEvents $case)|Where-Object{[string]$_.EventType -eq 'ResumeThreadApiReturned'}).Count -eq 1) ("HGC point "+$Point+": Broker durably committed its actual ResumeThread result")
  }
  $hashes=Get-T36EvidenceHashes -CaseRoot $case -BrokerRoot $broker.Root
  $detail=if($Point -eq 14){'native result held; HGC terminated; result returned; Broker supervised and reattached'}elseif($Point -eq 13){'HGC terminated before ResumeThread native entry; Broker resumed and supervised'}elseif($Point -eq 16){'same Broker attached across two HGC restarts; descendant custody and streams verified'}elseif($Point -eq 10){'durable intent reconciled as PrepareNotAccepted with no child creation'}else{'same-Broker HGC restart, exact observer, journal durability and terminal custody verified'}
  Add-T36PointResult -Point $Point -Phase $phase -Status 'PASS' -Details $detail -AssertionStart $start -CaseRoot $case -Hashes $hashes
 }finally{
  if($null -ne $child-and$null -ne $child.Handle){try{$child.Handle.Dispose()}catch{}}
  Stop-T36Broker $broker
 }
}

# T36_RUNNER_IMPLEMENTATION
) ("Broker point "+$Point+": original DispatchId remains canonical")
 }
}
function Invoke-T36BrokerCrashPoint {
 param([Parameter(Mandatory=$true)][ValidateRange(1,9)][int]$Point)
 $start=$script:AssertionCount;$phase='Broker-loss';$case=New-T36CaseRoot -Point $Point -Phase $phase
 $shim=$null;$broker=$null;$child=$null
 try{
  $shim=Compile-T36Shim -CaseRoot $case
  Set-T36CaseEnvironment -CaseRoot $case -ShimPath $shim.Path
  $broker=Start-T36Broker -CaseRoot $case -ShimPath $shim.Path -FaultPoint $Point -HgcLossPoint 0
  $caseId=[Guid]::NewGuid().ToString('N')
  $fixture=Invoke-T36Worker -CaseRoot $case -CaseId $caseId -WorkspaceRoot (Join-Path $case 'workspace') -Action 'Fixture' -BrokerInstanceId $broker.InstanceId -FixtureId 'stdout-stderr-exit7' -TimeoutSeconds 50
  if($Point -eq 9){
   Assert-T36 ($fixture.ExitCode -eq 0 -and $null -ne $fixture.Result -and [string]$fixture.Result.Status -eq 'FixtureReturned') 'Broker point 9: HGC fixture resumed the child before terminal crash injection'
   $active=Get-T36Active $case;$child=Get-T36NativeChild $case
   $exit=Wait-T36ExactChildExit -Child $child -TimeoutSeconds 12
   Assert-T36 ($exit.Exited -and [UInt32]$exit.ExitCode -eq 7) 'Broker point 9: exact observer proves fixture child exited with code 7'
   $recovery=Invoke-T36Worker -CaseRoot $case -CaseId $caseId -WorkspaceRoot (Join-Path $case 'workspace') -Action 'Recovery' -BrokerInstanceId $broker.InstanceId -ProcessExecutionId ([string]$active.ProcessExecutionId) -PrepareMessageId ([string]$active.ProcessPrepareMessageId) -ProcessRecordSha256 ([string]$active.ProcessRecordSha256) -CompleteAfterRecovery $false -TimeoutSeconds 30
   Assert-T36 ($recovery.ExitCode -eq 0 -and $null -ne $recovery.Result -and [string]$recovery.Result.Status -eq 'BlockedUnresolved') 'Broker point 9: failed terminal query persisted BlockedUnresolved HGC state'
  }else{
   Assert-T36 ($fixture.ExitCode -eq 0 -and $null -ne $fixture.Result -and [string]$fixture.Result.Status -eq 'WorkerFailed') ("Broker point "+$Point+": HGC worker recorded interrupted IPC as unresolved failure")
  }
  $brokerExit=Wait-RunnerChild -Process $broker.Process -TimeoutSeconds 20 -Role ('Broker fault point '+$Point)
  Assert-T36 ($brokerExit -eq (80+$Point)) ("Broker point "+$Point+": Broker terminated at the exact injected fault boundary")
  $active=Get-T36Active $case
  Assert-T36SafetyState -Active $active -Label ("Broker point "+$Point)
  Assert-T36NoRetry -CaseRoot $case -Label ("Broker point "+$Point) -Active $active
  if($Point -ne 9){Assert-T36 ([string]$active.ProcessLaunchIntentState -eq 'OutcomeUnknown') ("Broker point "+$Point+": HGC preserved OutcomeUnknown rather than releasing lane")}else{Assert-T36 ([string]$active.State -eq 'BlockedUnresolved') 'Broker point 9: HGC remains durably BlockedUnresolved'}
  Assert-T36 ([string]$active.State -notin @('Free','RestoredVerified')) ("Broker point "+$Point+": host lane was not prematurely released")
  Assert-T36BrokerFaultJournal -Point $Point -CaseRoot $case -Active $active -Broker $broker
  if($Point -ge 2){
   if($null -eq $child){$child=Get-T36NativeChild $case}
   Assert-T36 ([int]$child.Identity.ProcessId -gt 0) ("Broker point "+$Point+": exact identity is obtained from retained handle, not PID reopening")
   $processExit=Wait-T36ExactChildExit -Child $child -TimeoutSeconds 15
   Assert-T36 $processExit.Exited ("Broker point "+$Point+": exact process observer confirms child is no longer running")
   if($Point -in @(7,8,9)){Assert-T36 ([UInt32]$processExit.ExitCode -eq 7) ("Broker point "+$Point+": resumed fixture exact exit code is 7")}
  }
  Assert-T36JournalDurability -CaseRoot $case -Label ("Broker point "+$Point)
  $hashes=Get-T36EvidenceHashes -CaseRoot $case -BrokerRoot $broker.Root
  Add-T36PointResult -Point $Point -Phase $phase -Status 'PASS' -Details 'native/Broker/HGC fault oracle and fail-closed custody verified' -AssertionStart $start -CaseRoot $case -Hashes $hashes
 }finally{if($null -ne $child-and$null -ne $child.Handle){try{$child.Handle.Dispose()}catch{}};Stop-T36Broker $broker}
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
$script:T36ProvisioningSid = 'S-1-5-18'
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
 return $true
}
function Get-T36Property {
 param($Object,[string]$Name,$Default=$null)
 if($null -eq $Object){return $Default}
 $property=$Object.PSObject.Properties[$Name]
 if($null -eq $property){return $Default}
 return $property.Value
}
$script:T36RealWriteAtomic=(Get-Item -LiteralPath Function:\Write-LocalAIHgcAtomicJson).ScriptBlock
function Write-LocalAIHgcAtomicJson {
 param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)]$Value)
 & $script:T36RealWriteAtomic -Path $Path -Value $Value
 $script:T36AtomicWriteCount++
 Write-T36JournalTrace -Kind 'HgcAtomicJsonFlushedAndReadBack' -Path $Path
}
$script:T36RealAddJournalEvent=(Get-Item -LiteralPath Function:\Add-LocalAIHgcJournalEvent).ScriptBlock
function Add-LocalAIHgcJournalEvent {
 param([Parameter(Mandatory=$true)][string]$JournalRoot,[Parameter(Mandatory=$true)]$Event)
 & $script:T36RealAddJournalEvent -JournalRoot $JournalRoot -Event $Event
 $script:T36EventWriteCount++
 Write-T36JournalTrace -Kind 'HgcEventAppendFlushed' -Path (Join-Path $JournalRoot 'events.jsonl')
}
function Get-T36ActiveJournal {$path=Join-Path (Join-Path $script:T36CaseRoot 'hgc') 'Journal\active.json';if(-not(Test-Path -LiteralPath $path -PathType Leaf)){return $null};return(Get-Content -LiteralPath $path -Raw -Encoding UTF8|ConvertFrom-Json)}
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
  $fixture=Invoke-LocalAIHgcNoInferenceBrokerFixtureInternal -Lease $admission.Lease -FixtureId ([string]$config.FixtureId) -ExpectedBrokerInstanceId ([string]$config.BrokerInstanceId)
  $active=Get-T36ActiveJournal
  Write-T36WorkerResult ([pscustomobject]@{
   Status='FixtureReturned';FixtureStatus=[string]$fixture.Status
   ProcessExecutionId=[string]$fixture.ProcessExecutionId;PrepareMessageId=[string]$fixture.PrepareMessageId
   DispatchId=[string]$fixture.DispatchId;BrokerInstanceId=[string]$fixture.BrokerInstanceId
   ResumePreviousSuspendCount=[int]$fixture.ResumeResult.PreviousSuspendCount
   ActiveState=[string]$active.State;ProcessLaunchIntentState=[string]$active.ProcessLaunchIntentState
   HgcAtomicWriteCount=[int]$script:T36AtomicWriteCount;HgcJournalEventWriteCount=[int]$script:T36EventWriteCount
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
  ActiveState=[string](Get-T36Property -Object $active -Name 'State' -Default '')
  ProcessLaunchIntentState=[string](Get-T36Property -Object $active -Name 'ProcessLaunchIntentState' -Default '')
  ProcessExecutionId=[string](Get-T36Property -Object $active -Name 'ProcessExecutionId' -Default '')
  PrepareMessageId=[string](Get-T36Property -Object $active -Name 'ProcessPrepareMessageId' -Default '')
  ProcessRecordSha256=[string](Get-T36Property -Object $active -Name 'ProcessRecordSha256' -Default '')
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
# T36_RUNNER_IMPLEMENTATION
){
  $paths+=Join-Path $BrokerRoot ($execution+'.process-started.json')
  $paths+=Join-Path $BrokerRoot ($execution+'.terminal.json')
  $spool=Join-Path (Join-Path $BrokerRoot 'spool') $execution
  $paths+=Join-Path $spool 'stdout.bin'
  $paths+=Join-Path $spool 'stderr.bin'
 }
 $items=@()
 foreach($path in $paths){
  $exists=Test-Path -LiteralPath $path -PathType Leaf
  $items+=[pscustomobject]@{Path=$path;Exists=[bool]$exists;Sha256=$(if($exists){Get-FileSha256 $path}else{'ABSENT'})}
 }
 return ,$items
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
function Assert-T36JournalDurability {
 param([string]$CaseRoot,[string]$Label)
 $activePath=Join-Path (Join-Path $CaseRoot 'hgc') 'Journal\active.json';$eventsPath=Join-Path (Join-Path $CaseRoot 'hgc') 'Journal\events.jsonl';$tracePath=Join-Path $CaseRoot 'hgc-journal-trace.jsonl'
 $active=Read-JsonFile $activePath;$events=Get-T36HgcEvents $CaseRoot;$trace=@(Read-JsonLines $tracePath)
 Assert-T36 ($null -ne $active) ($Label+': HGC active JSON persisted and re-parses')
 Assert-T36 ($events.Count -gt 0) ($Label+': HGC event journal contains flushed records')
 Assert-T36 ($trace.Count -gt 0) ($Label+': trace proves real HGC atomic-write/append functions returned')
 foreach($group in @($trace|Group-Object -Property Path)){
  $item=$group.Group[-1];$full=[IO.Path]::GetFullPath([string]$item.Path);$root=[IO.Path]::GetFullPath((Join-Path $CaseRoot 'hgc')).TrimEnd('\')+'\'
  Assert-T36 ($full.StartsWith($root,[StringComparison]::OrdinalIgnoreCase)) ($Label+': HGC write remains inside the case-local journal root')
  Assert-T36 ((Get-FileSha256 $full) -eq [string]$item.Sha256) ($Label+': last HGC flush/readback trace hash matches persisted bytes')
 }
 Assert-T36 ((Get-FileSha256 $activePath) -match '^[0-9a-f]{64}$') ($Label+': HGC active record SHA-256 verified')
 Assert-T36 ((Get-FileSha256 $eventsPath) -match '^[0-9a-f]{64}$') ($Label+': HGC events journal SHA-256 verified')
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
function Add-T36PointResult {
 param([int]$Point,[string]$Phase,[string]$Status,[string]$Details,[int]$AssertionStart,[string]$CaseRoot='',[object[]]$Hashes=@())
 $record=[pscustomobject]@{Point=$Point;Phase=$Phase;Status=$Status;Details=$Details;Assertions=[int]($script:AssertionCount-$AssertionStart);CaseRoot=$CaseRoot;EvidenceHashes=@($Hashes)}
 [void]$script:PointResults.Add($record)
 Write-Host ('P6B_T36_POINT_RESULT: {0}={1}; Assertions={2}; {3}' -f $Point,$Status,$record.Assertions,$Details)
}
function Get-T36BrokerManagedBoundaries {param([string]$CaseRoot);return @((Get-T36NativeEvents $CaseRoot)|Where-Object{[string]$_.event -eq 'BrokerManagedBoundary'})}
function Get-T36BoundaryNames {param([string]$CaseRoot);return @((Get-T36BrokerManagedBoundaries $CaseRoot)|ForEach-Object{[string]$_.boundary})}
function Get-T36BrokerEventTypes {param([string]$CaseRoot);return @((Get-T36BrokerEvents $CaseRoot)|ForEach-Object{[string]$_.EventType})}
function Assert-T36BrokerFaultJournal {
 param([int]$Point,[string]$CaseRoot,$Active,$Broker)
 $events=Get-T36BrokerEvents $CaseRoot;$types=@($events|ForEach-Object{[string]$_.EventType})
 $native=Get-T36NativeEvents $CaseRoot
 $create=@($native|Where-Object{[string]$_.event -eq 'CreateProcessWNativeResultCaptured'})
 $resume=@($native|Where-Object{[string]$_.event -eq 'ResumeThreadShimNativeResultCaptured'})
 $createEntry=@($native|Where-Object{[string]$_.event -eq 'CreateProcessWShimEntered'})
 $resumeEntry=@($native|Where-Object{[string]$_.event -eq 'ResumeThreadShimEntered'})
 Assert-T36 ($createEntry.Count -eq $(if($Point -eq 1){0}else{1})) ("Broker point "+$Point+": CreateProcessW invoked exactly once when reached")
 Assert-T36 ($create.Count -eq $(if($Point -eq 1){0}else{1})) ("Broker point "+$Point+": native CreateProcessW result evidence count is exact")
 Assert-T36 ($resumeEntry.Count -eq $(if($Point -ge 7){1}else{0})) ("Broker point "+$Point+": native ResumeThread shim entry count is exact")
 Assert-T36 ($resume.Count -eq $(if($Point -ge 7){1}else{0})) ("Broker point "+$Point+": native ResumeThread result capture count is exact")
 if($Point -ge 2){
  Assert-T36 ([int]$create[0].nativeSuccess -eq 1) ("Broker point "+$Point+": real CreateProcessW returned success")
  Assert-T36 ([int]$create[0].processId -gt 0 -and [int]$create[0].threadId -gt 0) ("Broker point "+$Point+": real PROCESS_INFORMATION PID/TID were captured")
  Assert-T36 ([Int64]$create[0].processCreationFileTimeUtc -gt 0) ("Broker point "+$Point+": exact process creation FILETIME was captured")
  Assert-T36 ([Int64]$create[0].controllerObserverHandle -gt 0) ("Broker point "+$Point+": restricted exact process observer was duplicated to the orchestrator")
  Assert-T36 ([int]$create[0].controllerObserverDuplicateError -eq 0 -and [int]$create[0].identityEvidenceValid -eq 1) ("Broker point "+$Point+": exact process identity and observer duplication evidence is valid")
  $boundaries=Get-T36BoundaryNames $CaseRoot
  Assert-T36 ($boundaries -contains 'CreateProcessWNativeResultCapturedAndReturnHeld') ("Broker point "+$Point+": result-held callback marker was flushed")
 }
 if($Point -eq 1){
  Assert-T36 (-not($types -contains 'ProcessCreateCallEntered')) 'Broker point 1: CreateProcessW was not entered after durable intent'
 }elseif($Point -eq 2){
  Assert-T36 ($types -contains 'ProcessCreateNativeResultHeldBeforeManagedReturn') 'Broker point 2: Broker recorded only the explicit native-result-held boundary'
  Assert-T36 ($boundaries -notcontains 'CreateProcessWNativeResultReturnedToProcessFactoryBeforeVerification') 'Broker point 2: shim did not return the native result to ProcessFactory'
  Assert-T36 (-not($types -contains 'ProcessStartedInJobCommitted')) 'Broker point 2: no ProcessStartedInJob success record was committed'
  Assert-T36 (-not(Test-Path -LiteralPath (Join-Path $Broker.Root ([string]$Active.ProcessExecutionId+'.process-started.json')) -PathType Leaf)) 'Broker point 2: ProcessStartedInJob record file is absent'
 }elseif($Point -eq 3){
  Assert-T36 ($boundaries -contains 'CreateProcessWNativeResultReturnedToProcessFactoryBeforeVerification') 'Broker point 3: actual native result returned to ProcessFactory before verification loss'
  Assert-T36 ($types -contains 'ProcessCreateCallReturned') 'Broker point 3: Broker recorded the call return before loss'
  Assert-T36 (-not($types -contains 'ProcessStartedInJobCommitted')) 'Broker point 3: Job and ProcessStartedInJob verification remained uncommitted'
 }elseif($Point -eq 4){
  Assert-T36 ($types -contains 'ProcessStartedInJobCommitted') 'Broker point 4: durable ProcessStartedInJob event exists'
  Assert-T36 (Test-Path -LiteralPath (Join-Path $Broker.Root ([string]$Active.ProcessExecutionId+'.process-started.json')) -PathType Leaf) 'Broker point 4: ProcessStartedInJob record file exists'
  Assert-T36 (-not [bool](Get-T36Property $Active 'ObserverTransferred' $false)) 'Broker point 4: HGC had not received observer handoff'
 }elseif($Point -eq 5){
  Assert-T36 ($types -contains 'ProcessStartedInJobCommitted') 'Broker point 5: ProcessStartedInJob evidence exists'
  Assert-T36 ([bool]$Active.ObserverTransferred) 'Broker point 5: HGC durably recorded exact observer handoff'
  Assert-T36 ([int]$Active.ResumeAuthorizationCommitCount -eq 0) 'Broker point 5: no resume authorization was committed'
 }elseif($Point -eq 6){
  Assert-T36 ([int]$Active.ResumeAuthorizationCommitCount -eq 1 -and -not [string]::IsNullOrWhiteSpace([string]$Active.ProcessDispatchId)) 'Broker point 6: one durable HGC authorization and DispatchId exist'
  Assert-T36 (-not($types -contains 'ResumeBoundaryRecordedValidated')) 'Broker point 6: Broker had not validated the one-use acknowledgement'
  Assert-T36 ($resume.Count -eq 0) 'Broker point 6: ResumeThread native API was not called'
 }elseif($Point -eq 7){
  Assert-T36 ($types -contains 'ResumeThreadNativeResultHeldBeforeManagedReturn') 'Broker point 7: Broker recorded native result held, not an API return'
  Assert-T36 ([int]$resume[0].nativeSuccess -eq 1 -and [UInt32]$resume[0].previousSuspendCount -eq 1) 'Broker point 7: real ResumeThread succeeded with previous suspend count one'
  Assert-T36 ($boundaries -contains 'ResumeThreadNativeResultCapturedAndReturnHeld') 'Broker point 7: native result was held before ProcessFactory received it'
  Assert-T36 ($boundaries -notcontains 'ResumeThreadNativeResultReturnedToProcessFactoryBeforeBrokerEvidence') 'Broker point 7: native result had not returned to ProcessFactory'
  Assert-T36 (-not($types -contains 'ResumeThreadApiReturned')) 'Broker point 7: durable Broker return evidence is absent'
 }elseif($Point -eq 8){
  Assert-T36 ($boundaries -contains 'ResumeThreadNativeResultReturnedToProcessFactoryBeforeBrokerEvidence') 'Broker point 8: return-held shim already returned to ProcessFactory'
  Assert-T36 ([int]$resume[0].nativeSuccess -eq 1 -and [UInt32]$resume[0].previousSuspendCount -eq 1) 'Broker point 8: real ResumeThread succeeded with previous suspend count one'
  Assert-T36 ($boundaries -contains 'ResumeThreadNativeResultReturnedToProcessFactoryBeforeBrokerEvidence') 'Broker point 8: actual result reached ProcessFactory before Broker evidence commit'
  Assert-T36 (-not($types -contains 'ResumeThreadApiReturned')) 'Broker point 8: Broker return evidence remained uncommitted'
 }elseif($Point -eq 9){
  Assert-T36 ([int]$resume[0].nativeSuccess -eq 1 -and [UInt32]$resume[0].previousSuspendCount -eq 1) 'Broker point 9: real ResumeThread succeeded with previous suspend count one'
  Assert-T36 ($types -contains 'ResumeThreadApiReturned') 'Broker point 9: Broker durably recorded native return before child exit'
  Assert-T36 (-not($types -contains 'ProcessTerminalEvidenceCommitted')) 'Broker point 9: terminal commit did not occur after exact child exit'
  Assert-T36 (-not(Test-Path -LiteralPath (Join-Path $Broker.Root ([string]$Active.ProcessExecutionId+'.terminal.json')) -PathType Leaf)) 'Broker point 9: terminal record file remains absent'
 }
 if($Point -ge 7){
  Assert-T36 ([int]$resume[0].nativeSuccess -eq 1 -and [int]$resume[0].processId -gt 0 -and [int]$resume[0].threadId -gt 0 -and [int]$resume[0].identityEvidenceValid -eq 1) ("Broker point "+$Point+": successful native ResumeThread result includes exact PID/TID and identity evidence")
  Assert-T36 ([int]$Active.ResumeAuthorizationCommitCount -eq 1) ("Broker point "+$Point+": exactly one HGC authorization is durable")
  Assert-T36 ([string]$Active.ProcessDispatchId -match '^[0-9a-f]{32}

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
$script:T36ProvisioningSid = 'S-1-5-18'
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
 return $true
}
function Get-T36Property {
 param($Object,[string]$Name,$Default=$null)
 if($null -eq $Object){return $Default}
 $property=$Object.PSObject.Properties[$Name]
 if($null -eq $property){return $Default}
 return $property.Value
}
$script:T36RealWriteAtomic=(Get-Item -LiteralPath Function:\Write-LocalAIHgcAtomicJson).ScriptBlock
function Write-LocalAIHgcAtomicJson {
 param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)]$Value)
 & $script:T36RealWriteAtomic -Path $Path -Value $Value
 $script:T36AtomicWriteCount++
 Write-T36JournalTrace -Kind 'HgcAtomicJsonFlushedAndReadBack' -Path $Path
}
$script:T36RealAddJournalEvent=(Get-Item -LiteralPath Function:\Add-LocalAIHgcJournalEvent).ScriptBlock
function Add-LocalAIHgcJournalEvent {
 param([Parameter(Mandatory=$true)][string]$JournalRoot,[Parameter(Mandatory=$true)]$Event)
 & $script:T36RealAddJournalEvent -JournalRoot $JournalRoot -Event $Event
 $script:T36EventWriteCount++
 Write-T36JournalTrace -Kind 'HgcEventAppendFlushed' -Path (Join-Path $JournalRoot 'events.jsonl')
}
function Get-T36ActiveJournal {$path=Join-Path (Join-Path $script:T36CaseRoot 'hgc') 'Journal\active.json';if(-not(Test-Path -LiteralPath $path -PathType Leaf)){return $null};return(Get-Content -LiteralPath $path -Raw -Encoding UTF8|ConvertFrom-Json)}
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
  $fixture=Invoke-LocalAIHgcNoInferenceBrokerFixtureInternal -Lease $admission.Lease -FixtureId ([string]$config.FixtureId) -ExpectedBrokerInstanceId ([string]$config.BrokerInstanceId)
  $active=Get-T36ActiveJournal
  Write-T36WorkerResult ([pscustomobject]@{
   Status='FixtureReturned';FixtureStatus=[string]$fixture.Status
   ProcessExecutionId=[string]$fixture.ProcessExecutionId;PrepareMessageId=[string]$fixture.PrepareMessageId
   DispatchId=[string]$fixture.DispatchId;BrokerInstanceId=[string]$fixture.BrokerInstanceId
   ResumePreviousSuspendCount=[int]$fixture.ResumeResult.PreviousSuspendCount
   ActiveState=[string]$active.State;ProcessLaunchIntentState=[string]$active.ProcessLaunchIntentState
   HgcAtomicWriteCount=[int]$script:T36AtomicWriteCount;HgcJournalEventWriteCount=[int]$script:T36EventWriteCount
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
  ActiveState=[string](Get-T36Property -Object $active -Name 'State' -Default '')
  ProcessLaunchIntentState=[string](Get-T36Property -Object $active -Name 'ProcessLaunchIntentState' -Default '')
  ProcessExecutionId=[string](Get-T36Property -Object $active -Name 'ProcessExecutionId' -Default '')
  PrepareMessageId=[string](Get-T36Property -Object $active -Name 'ProcessPrepareMessageId' -Default '')
  ProcessRecordSha256=[string](Get-T36Property -Object $active -Name 'ProcessRecordSha256' -Default '')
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
function Get-T36EventIndex {
 param([object[]]$Events,[string]$Property,[string]$Value)
 for($i=0;$i -lt $Events.Count;$i++){if([string](Get-T36Property $Events[$i] $Property '') -eq $Value){return $i}}
 return -1
}
function Invoke-T36HgcLossPoint {
 param([Parameter(Mandatory=$true)][ValidateRange(10,16)][int]$Point,[switch]$SecondRestart)
 if(($Point -eq 16) -ne [bool]$SecondRestart){throw 'T36 point 16 alone requires -SecondRestart; other HGC points reject it.'}
 $start=$script:AssertionCount;$phase='HGC-loss-restart';$case=New-T36CaseRoot -Point $Point -Phase $phase
 $shim=$null;$broker=$null;$child=$null
 try{
  $shim=Compile-T36Shim -CaseRoot $case
  Set-T36CaseEnvironment -CaseRoot $case -ShimPath $shim.Path
  $lossPoint=if($Point -in @(13,14)){$Point}else{0}
  $broker=Start-T36Broker -CaseRoot $case -ShimPath $shim.Path -FaultPoint 0 -HgcLossPoint $lossPoint
  $fixtureId=if($Point -eq 16){'descendant-custody'}else{'stdout-stderr-exit7'}
  $stage=if($Point -eq 10){1}elseif($Point -eq 11){2}elseif($Point -eq 12){3}elseif($Point -eq 15){6}else{0}
  $caseId=[Guid]::NewGuid().ToString('N')
  $initial=Invoke-T36Worker -CaseRoot $case -CaseId $caseId -WorkspaceRoot (Join-Path $case 'workspace') -Action 'Fixture' -BrokerInstanceId $broker.InstanceId -FixtureId $fixtureId -HgcLossStage $stage -TimeoutSeconds 50
  if($Point -eq 16){
   Assert-T36 ($initial.ExitCode -eq 0 -and $null -ne $initial.Result -and [string]$initial.Result.Status -eq 'FixtureReturned') 'HGC point 16: initial descendant-custody fixture returned after one resume'
  }elseif($Point -in @(13,14)){
   Assert-T36 ($initial.ExitCode -eq 180) ("HGC point "+$Point+": Broker terminated the HGC worker after confirming the requested loss boundary")
  }else{
   Assert-T36 ($initial.ExitCode -eq (160+$stage)) ("HGC point "+$Point+": HGC exited at frozen loss barrier stage "+$stage)
  }

  $active=Get-T36Active -CaseRoot $case
  Assert-T36 ($null -ne $active) ("HGC point "+$Point+": active HGC journal survived the worker termination/restart")
  Assert-T36 ([string]$active.BrokerInstanceId -eq [string]$broker.InstanceId) ("HGC point "+$Point+": durable active state remains bound to the original Broker instance")
  Assert-T36SafetyState -Active $active -Label ("HGC point "+$Point)

  if($Point -eq 10){
   Assert-T36 ([string]$active.ProcessLaunchIntentState -eq 'IntentCommitted') 'HGC point 10: durable ProcessLaunchIntent committed before Prepare send'
   Assert-T36 ([string](Get-T36Property $active 'ProcessRecordSha256' '') -eq '') 'HGC point 10: no ProcessStartedInJob record or observer handoff exists'
   Assert-T36 (@((Get-T36NativeEvents $case)|Where-Object{[string]$_.event -eq 'CreateProcessWNativeResultCaptured'}).Count -eq 0) 'HGC point 10: native CreateProcessW was never entered'
  }elseif($Point -eq 11){
   Assert-T36 ([string]$active.ProcessLaunchIntentState -eq 'PreparedContainedWorkload') 'HGC point 11: prepared record/observer handoff was journaled before HGC loss'
   Assert-T36 ([bool]$active.ObserverTransferred) 'HGC point 11: exact observer handoff marker persisted'
   Assert-T36 ([int]$active.ResumeAuthorizationCommitCount -eq 0) 'HGC point 11: no authorization was committed before loss'
  }elseif($Point -eq 12){
   Assert-T36 ([string]$active.ProcessLaunchIntentState -eq 'ResumeAuthorizationCommitted') 'HGC point 12: authorization was durable before acknowledgement send'
   Assert-T36 ([int]$active.ResumeAuthorizationCommitCount -eq 1) 'HGC point 12: exactly one authorization commit is durable'
  }elseif($Point -in @(13,14)){
   Assert-T36 ([string]$active.ProcessLaunchIntentState -eq 'ResumeBoundaryRecorded') ("HGC point "+$Point+": same one-use authorization and acknowledgement were durable before loss")
   Assert-T36 ([int]$active.ResumeAuthorizationCommitCount -eq 1) ("HGC point "+$Point+": one original authorization/DispatchId remains")
  }elseif($Point -eq 15){
   Assert-T36 ([string]$active.ProcessLaunchIntentState -eq 'ProcessResumed') 'HGC point 15: HGC recorded actual resume result before loss'
   Assert-T36 ([int]$active.BrokerResumeThreadApiReturnCount -eq 1 -and [int]$active.ProcessResumedCount -eq 1) 'HGC point 15: exactly one Broker return and unsuspension were durably journaled'
  }elseif($Point -eq 16){
   Assert-T36 ([string]$active.ProcessLaunchIntentState -eq 'ProcessResumed') 'HGC point 16: same workload resumed before repeated HGC reattachment'
   Assert-T36 ($fixtureId -eq 'descendant-custody') 'HGC point 16: allowlisted descendant-custody fixture was selected'
  }

  if($Point -gt 10){$child=Get-T36NativeChild -CaseRoot $case;Assert-T36 ([int]$child.Identity.ProcessId -gt 0) ("HGC point "+$Point+": exact parent-retained observer identity is available")}
  $recordHash=[string](Get-T36Property $active 'ProcessRecordSha256' '')
  $executionId=[string](Get-T36Property $active 'ProcessExecutionId' '')
  $prepareId=[string](Get-T36Property $active 'ProcessPrepareMessageId' '')

  if($Point -eq 16){
   $firstRecovery=Invoke-T36Worker -CaseRoot $case -CaseId $caseId -WorkspaceRoot (Join-Path $case 'workspace') -Action 'Recovery' -BrokerInstanceId $broker.InstanceId -ProcessExecutionId $executionId -PrepareMessageId $prepareId -ProcessRecordSha256 $recordHash -CompleteAfterRecovery $false -HgcLossStage 7 -TimeoutSeconds 40
   Assert-T36 ($firstRecovery.ExitCode -eq 167) 'HGC point 16: first reattached HGC instance exited at the second-restart barrier'
   $active=Get-T36Active -CaseRoot $case
   Assert-T36 ([string]$active.ProcessExecutionId -eq $executionId -and [string]$active.ProcessPrepareMessageId -eq $prepareId) 'HGC point 16: first restart preserved exact ProcessExecutionId/PrepareMessageId'
   $recovery=Invoke-T36Worker -CaseRoot $case -CaseId $caseId -WorkspaceRoot (Join-Path $case 'workspace') -Action 'Recovery' -BrokerInstanceId $broker.InstanceId -ProcessExecutionId $executionId -PrepareMessageId $prepareId -ProcessRecordSha256 $recordHash -CompleteAfterRecovery $true -TimeoutSeconds 70
  }else{
   $recovery=Invoke-T36Worker -CaseRoot $case -CaseId $caseId -WorkspaceRoot (Join-Path $case 'workspace') -Action 'Recovery' -BrokerInstanceId $broker.InstanceId -ProcessExecutionId $executionId -PrepareMessageId $prepareId -ProcessRecordSha256 $recordHash -CompleteAfterRecovery $true -TimeoutSeconds 70
  }

  Assert-T36 ($recovery.ExitCode -eq 0 -and $null -ne $recovery.Result) ("HGC point "+$Point+": recovery worker completed and wrote a durable result")
  if($Point -eq 10){
   Assert-T36 ([string]$recovery.Result.Status -eq 'PrepareNotAcceptedReconciled') 'HGC point 10: same live Broker definitively proved PrepareNotAccepted'
   Assert-T36 ([bool]$recovery.Result.LeaseReleased -and [string]$recovery.Result.ActiveState -eq 'Free') 'HGC point 10: lane release followed durable NotAccepted proof'
   Assert-T36 ([int]$recovery.Result.ProcessStartCount -eq 0 -and [int]$recovery.Result.ProcessCreatedCount -eq 0) 'HGC point 10: Broker proof contains zero native process creation calls'
  }else{
   Assert-T36 ([string]$recovery.Result.Status -eq 'ReattachedToSameLiveBroker') ("HGC point "+$Point+": reattached to the same live Broker instance")
   Assert-T36 ([string]$recovery.Result.BrokerInstanceId -eq [string]$broker.InstanceId) ("HGC point "+$Point+": Broker instance identity is unchanged")
   Assert-T36 ([string]$recovery.Result.ProcessExecutionId -eq $executionId) ("HGC point "+$Point+": same ProcessExecutionId was preserved")
   Assert-T36 ([string]$recovery.Result.PrepareMessageId -eq $prepareId) ("HGC point "+$Point+": same PrepareMessageId was preserved")
   Assert-T36 ([int]$recovery.Result.ObserverProcessId -eq [int]$recovery.Result.RecordProcessId) ("HGC point "+$Point+": fresh exact observer PID matches durable Broker record")
   Assert-T36 ([Int64]$recovery.Result.ObserverCreationFileTimeUtc -eq [Int64]$recovery.Result.RecordCreationFileTimeUtc) ("HGC point "+$Point+": fresh observer creation FILETIME matches durable Broker record")
   Assert-T36 ([bool]$recovery.Result.NoPidReopen -and [bool]$recovery.Result.NoProcessScan) ("HGC point "+$Point+": no PID reopening or process scanning occurred")
   Assert-T36 ([string]$recovery.Result.CompletionStatus -eq 'DeterministicNoInferenceCompleted') ("HGC point "+$Point+": terminal evidence was reconciled through the original Broker")
   Assert-T36 ([bool]$recovery.Result.LeaseReleased -and [string]$recovery.Result.ActiveStateAfterCompletion -eq 'Free') ("HGC point "+$Point+": lease release followed durable terminal evidence only")
   Assert-T36 ([int]$recovery.Result.TerminalJobActiveProcessCount -eq 0) ("HGC point "+$Point+": terminal record proves the Job is empty")
   if($Point -in @(13,14,15)){Assert-T36 ([int]$recovery.Result.TerminalExitCode -eq 7) ("HGC point "+$Point+": resumed stdout-stderr fixture completed naturally with exit code 7")}
   if($Point -eq 16){Assert-T36 ([int]$recovery.Result.TerminalExitCode -eq 0) 'HGC point 16: parent fixture process completed successfully while descendant stayed in custody'}
   Assert-T36 ($recovery.Result.TerminalStdoutSha256 -match '^[0-9a-f]{64}
) ("Broker point "+$Point+": original DispatchId remains canonical")
 }
}
function Invoke-T36BrokerCrashPoint {
 param([Parameter(Mandatory=$true)][ValidateRange(1,9)][int]$Point)
 $start=$script:AssertionCount;$phase='Broker-loss';$case=New-T36CaseRoot -Point $Point -Phase $phase
 $shim=$null;$broker=$null;$child=$null
 try{
  $shim=Compile-T36Shim -CaseRoot $case
  Set-T36CaseEnvironment -CaseRoot $case -ShimPath $shim.Path
  $broker=Start-T36Broker -CaseRoot $case -ShimPath $shim.Path -FaultPoint $Point -HgcLossPoint 0
  $caseId=[Guid]::NewGuid().ToString('N')
  $fixture=Invoke-T36Worker -CaseRoot $case -CaseId $caseId -WorkspaceRoot (Join-Path $case 'workspace') -Action 'Fixture' -BrokerInstanceId $broker.InstanceId -FixtureId 'stdout-stderr-exit7' -TimeoutSeconds 50
  if($Point -eq 9){
   Assert-T36 ($fixture.ExitCode -eq 0 -and $null -ne $fixture.Result -and [string]$fixture.Result.Status -eq 'FixtureReturned') 'Broker point 9: HGC fixture resumed the child before terminal crash injection'
   $active=Get-T36Active $case;$child=Get-T36NativeChild $case
   $exit=Wait-T36ExactChildExit -Child $child -TimeoutSeconds 12
   Assert-T36 ($exit.Exited -and [UInt32]$exit.ExitCode -eq 7) 'Broker point 9: exact observer proves fixture child exited with code 7'
   $recovery=Invoke-T36Worker -CaseRoot $case -CaseId $caseId -WorkspaceRoot (Join-Path $case 'workspace') -Action 'Recovery' -BrokerInstanceId $broker.InstanceId -ProcessExecutionId ([string]$active.ProcessExecutionId) -PrepareMessageId ([string]$active.ProcessPrepareMessageId) -ProcessRecordSha256 ([string]$active.ProcessRecordSha256) -CompleteAfterRecovery $false -TimeoutSeconds 30
   Assert-T36 ($recovery.ExitCode -eq 0 -and $null -ne $recovery.Result -and [string]$recovery.Result.Status -eq 'BlockedUnresolved') 'Broker point 9: failed terminal query persisted BlockedUnresolved HGC state'
  }else{
   Assert-T36 ($fixture.ExitCode -eq 0 -and $null -ne $fixture.Result -and [string]$fixture.Result.Status -eq 'WorkerFailed') ("Broker point "+$Point+": HGC worker recorded interrupted IPC as unresolved failure")
  }
  $brokerExit=Wait-RunnerChild -Process $broker.Process -TimeoutSeconds 20 -Role ('Broker fault point '+$Point)
  Assert-T36 ($brokerExit -eq (80+$Point)) ("Broker point "+$Point+": Broker terminated at the exact injected fault boundary")
  $active=Get-T36Active $case
  Assert-T36SafetyState -Active $active -Label ("Broker point "+$Point)
  Assert-T36NoRetry -CaseRoot $case -Label ("Broker point "+$Point) -Active $active
  if($Point -ne 9){Assert-T36 ([string]$active.ProcessLaunchIntentState -eq 'OutcomeUnknown') ("Broker point "+$Point+": HGC preserved OutcomeUnknown rather than releasing lane")}else{Assert-T36 ([string]$active.State -eq 'BlockedUnresolved') 'Broker point 9: HGC remains durably BlockedUnresolved'}
  Assert-T36 ([string]$active.State -notin @('Free','RestoredVerified')) ("Broker point "+$Point+": host lane was not prematurely released")
  Assert-T36BrokerFaultJournal -Point $Point -CaseRoot $case -Active $active -Broker $broker
  if($Point -ge 2){
   if($null -eq $child){$child=Get-T36NativeChild $case}
   Assert-T36 ([int]$child.Identity.ProcessId -gt 0) ("Broker point "+$Point+": exact identity is obtained from retained handle, not PID reopening")
   $processExit=Wait-T36ExactChildExit -Child $child -TimeoutSeconds 15
   Assert-T36 $processExit.Exited ("Broker point "+$Point+": exact process observer confirms child is no longer running")
   if($Point -eq 9){Assert-T36 ([UInt32]$processExit.ExitCode -eq 7) 'Broker point 9: naturally exited fixture has exit code 7'}else{Assert-T36 ([UInt32]$processExit.ExitCode -ne 7) ("Broker point "+$Point+": Broker/Job loss terminated the child, not fixture completion")}
  }
  Assert-T36JournalDurability -CaseRoot $case -Label ("Broker point "+$Point)
  $hashes=Get-T36EvidenceHashes -CaseRoot $case -BrokerRoot $broker.Root
  $detail=switch($Point){
   1 {'durable intent; no CreateProcessW entry; Broker died before native creation'}
   2 {'real CreateProcessW success/PID/TID/FILETIME captured; shim return held before ProcessFactory; no ProcessStartedInJob commit'}
   3 {'native CreateProcessW result returned to ProcessFactory; Broker died before Job/record verification'}
   4 {'durable ProcessStartedInJob record; Broker died before HGC observer handoff'}
   5 {'HGC received and journaled exact observer; Broker died on Ping before authorization'}
   6 {'HGC authorization committed; Broker died before ResumeBoundaryRecorded validation'}
   7 {'real ResumeThread previous-count=1 captured; shim return held before ProcessFactory; no Broker return evidence'}
   8 {'real ResumeThread result returned to ProcessFactory; Broker died before durable return evidence'}
   9 {'exact child exit and Job empty; Broker died before terminal record commit'}
  }
  Add-T36PointResult -Point $Point -Phase $phase -Status 'PASS' -Details $detail -AssertionStart $start -CaseRoot $case -Hashes $hashes
 }finally{if($null -ne $child-and$null -ne $child.Handle){try{$child.Handle.Dispose()}catch{}};Stop-T36Broker $broker}
}
function Add-T36PointResult {
 param([int]$Point,[string]$Phase,[string]$Status,[string]$Details,[int]$AssertionStart,[string]$CaseRoot='',[object[]]$Hashes=@())
 $record=[pscustomobject]@{Point=$Point;Phase=$Phase;Status=$Status;Details=$Details;Assertions=[int]($script:AssertionCount-$AssertionStart);CaseRoot=$CaseRoot;EvidenceHashes=@($Hashes)}
 [void]$script:PointResults.Add($record)
 Write-Host ('P6B_T36_POINT_RESULT: {0}={1}; Assertions={2}; {3}' -f $Point,$Status,$record.Assertions,$Details)
 if(-not [string]::IsNullOrWhiteSpace($CaseRoot)){
  foreach($event in @(Get-T36NativeEvents $CaseRoot)){
   $name=[string](Get-T36Property $event 'event' '')
   $boundary=[string](Get-T36Property $event 'boundary' '')
   $success=[string](Get-T36Property $event 'nativeSuccess' '')
   $prev=[string](Get-T36Property $event 'previousSuspendCount' '')
   if(-not[string]::IsNullOrWhiteSpace($name)-or-not[string]::IsNullOrWhiteSpace($boundary)){
    Write-Host ('P6B_T36_BOUNDARY_EVIDENCE: point={0}; event={1}; boundary={2}; nativeSuccess={3}; previousSuspendCount={4}' -f $Point,$name,$boundary,$success,$prev)
   }
  }
  foreach($hash in @($Hashes)){
   Write-Host ('P6B_T36_EVIDENCE_SHA256: point={0}; file={1}; sha256={2}' -f $Point,$hash.Path,$hash.Sha256)
  }
 }
}
function Invoke-T36PointGuard {
 param([int]$Point,[ValidateSet('Broker-loss','HGC-loss-restart')][string]$Phase,[scriptblock]$Action)
 $start=$script:AssertionCount
 try{& $Action}
 catch{
  $existing=@($script:PointResults|Where-Object{[int]$_.Point -eq $Point})
  if($existing.Count -eq 0){Add-T36PointResult -Point $Point -Phase $Phase -Status 'FAIL' -Details ([string]$_.Exception.Message) -AssertionStart $start}
  throw
 }
}
function Write-T36Summary {
 param([string]$Outcome,[string]$Failure)
 $lines=New-Object System.Collections.ArrayList
 [void]$lines.Add('### P6B-T36 native-boundary integration matrix')
 [void]$lines.Add('')
 [void]$lines.Add(('- Overall result: **'+$Outcome+'**'))
 [void]$lines.Add(('- Assertion count: **'+$script:AssertionCount+'**'))
 [void]$lines.Add('- Broker unit suite: separate required broker_unit workflow job; see its own step result.')
 [void]$lines.Add('- PipelineRunner contract suite: separate required pipeline_contract workflow job; see its own step result.')
 [void]$lines.Add('- Scope: Windows PowerShell 5.1; CI-only shim; no inference/generation; all case roots beneath RUNNER_TEMP.')
 if(-not [string]::IsNullOrWhiteSpace($Failure)){[void]$lines.Add(('- Stop reason: '+$Failure))}
 [void]$lines.Add('')
 [void]$lines.Add('| T36 point | Family | Result | Assertions | Boundary / oracle |')
 [void]$lines.Add('|---:|---|---|---:|---|')
 foreach($item in $script:PointResults){
  $detail=([string]$item.Details).Replace('|','/')
  [void]$lines.Add(('| {0} | {1} | {2} | {3} | {4} |' -f $item.Point,$item.Phase,$item.Status,$item.Assertions,$detail))
  foreach($hash in @($item.EvidenceHashes)){
   [void]$lines.Add(('- Point '+$item.Point+' evidence: '+[string]$hash.Sha256+'  '+[string]$hash.Path))
  }
 }
 $body=($lines -join [Environment]::NewLine)+[Environment]::NewLine
 if(-not [string]::IsNullOrWhiteSpace($script:SummaryPath)){[IO.File]::AppendAllText($script:SummaryPath,$body,(New-Object Text.UTF8Encoding($false)))}
 Write-Host $body
}
function Invoke-T36SuiteScript {
 param([string]$Path,[string]$Label)
 if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){throw($Label+' test script is missing: '+$Path)}
 $stdout=Join-Path $env:RUNNER_TEMP ($Label.Replace(' ','_')+'.stdout.log')
 $stderr=Join-Path $env:RUNNER_TEMP ($Label.Replace(' ','_')+'.stderr.log')
 $child=Start-RunnerChild -Arguments @('-NoLogo','-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-File',$Path) -StdoutPath $stdout -StderrPath $stderr
 $exit=Wait-RunnerChild -Process $child -TimeoutSeconds 90 -Role $Label
 if($exit -ne 0){throw($Label+' failed with exit '+$exit+'. stdout='+$stdout+'; stderr='+$stderr)}
 Write-Host ('P6B_T36_SEPARATE_SUITE_RESULT: '+$Label+'=PASS')
}

$failure=''
$outcome='FAIL'
try{
 Assert-T36 ($PSVersionTable.PSVersion.Major -eq 5 -and $PSVersionTable.PSVersion.Minor -eq 1 -and $PSVersionTable.PSEdition -eq 'Desktop') 'integration harness is executing under Windows PowerShell 5.1 Desktop'
 Assert-T36 ([Environment]::Is64BitProcess) 'integration harness is a 64-bit process'
 Assert-T36 ($env:GITHUB_ACTIONS -eq 'true') 'GitHub Actions CI environment is explicitly confirmed'
 Assert-T36 ($env:LOCALAI_P6B_TEST_HARNESS -eq '1') 'P6B test-harness environment flag is explicitly confirmed'
 Assert-T36 (-not [string]::IsNullOrWhiteSpace($env:RUNNER_TEMP)) 'RUNNER_TEMP is available'
 Assert-T36 ([IO.Path]::GetFullPath($script:RepoRoot) -eq [IO.Path]::GetFullPath($env:GITHUB_WORKSPACE)) 'repository root is the Actions checkout workspace'

 $script:Compiler=Initialize-VsX64Compiler
 $script:ClPath=$script:Compiler.ClPath
 $controllerRoot=Join-Path $env:RUNNER_TEMP ('P6B_T36_CONTROLLER_'+[Guid]::NewGuid().ToString('N'))
 New-Item -ItemType Directory -Path $controllerRoot -Force|Out-Null
 $controllerShim=Compile-T36Shim -CaseRoot $controllerRoot
 Set-T36CaseEnvironment -CaseRoot $controllerRoot -ShimPath $controllerShim.Path
 Remove-Item Env:LOCALAI_P6B_TESTHARNESS_SWITCH -ErrorAction SilentlyContinue
 Assert-T36 (Test-Path -LiteralPath $script:BrokerHostPath -PathType Leaf) 'ProcessBrokerHost source is present'
 Assert-T36 (Test-Path -LiteralPath $script:FactoryPath -PathType Leaf) 'authorized ProcessFactory source is present'
 Assert-T36 (Test-Path -LiteralPath $script:ShimSourcePath -PathType Leaf) 'authorized native boundary shim source is present'

 # Parent runner loads native identity/observer helpers only. Its explicit
 # -TestHarness switch is absent, so it never invokes shim API functions.
 . $script:FactoryPath
 $identity=Get-LocalAIProcessBrokerNativeIdentity
 Assert-T36 (-not [string]::IsNullOrWhiteSpace([string]$identity.OwnerSid) -and [int]$identity.SessionId -eq [int][Diagnostics.Process]::GetCurrentProcess().SessionId) 'controller OwnerSid/session are from the actual Windows token'
 Assert-T36 ([int]$identity.ProcessId -eq $PID) 'controller identity belongs to the exact orchestrator process'
 [IO.File]::WriteAllText($script:WorkerPath,$workerContent,(New-Object Text.UTF8Encoding($false)))
 Assert-T36 (Test-Path -LiteralPath $script:WorkerPath -PathType Leaf) 'literal HGC worker here-string materialized beneath RUNNER_TEMP'

 # Verify every dependency outside Decision 62's four-path write scope.
 $pinned=@(
  @('LocalAI/Launcher/Engine/Coordination/ProcessBrokerClient.ps1','82ce18c4d30d1eb8cac8f5442efaeec78b62610f'),
  @('LocalAI/Launcher/Engine/Coordination/ProcessBrokerProtocol.ps1','948bc863eccca988c1ad17a47ee0d85348e5b4ae'),
  @('LocalAI/Launcher/Engine/Coordination/HostGenerationCoordinator.ps1','4cdd1efdd880d13b1d267ab1b634eb33bfe00d19'),
  @('Tests/FirstRC/Test-ProcessBroker.ps1','8ede28dac4c88aa7a7fd13c1be34c1293f59fe9f'),
  @('Tests/FirstRC/Test-PipelineIntegrationContract.ps1','eec4158252b1379e45141bde6206b2444d5030e2')
 )
 foreach($pair in $pinned){
  $actual=(& git -C $script:RepoRoot hash-object -- ([string]$pair[0])).Trim()
  if($LASTEXITCODE -ne 0){throw('git hash-object failed for '+[string]$pair[0])}
  Assert-T36 ($actual -eq [string]$pair[1]) ('unchanged dependency blob pin matches: '+[string]$pair[0])
 }

 # Execute the original normative 16-point T36 matrix.
 for($point=1;$point -le 9;$point++){
  Invoke-T36PointGuard -Point $point -Phase 'Broker-loss' -Action { Invoke-T36BrokerCrashPoint -Point $point }
 }
 Invoke-T36PointGuard -Point 10 -Phase 'HGC-loss-restart' -Action { Invoke-T36HgcLossPoint -Point 10 }
 Invoke-T36PointGuard -Point 11 -Phase 'HGC-loss-restart' -Action { Invoke-T36HgcLossPoint -Point 11 }
 Invoke-T36PointGuard -Point 12 -Phase 'HGC-loss-restart' -Action { Invoke-T36HgcLossPoint -Point 12 }
 Invoke-T36PointGuard -Point 13 -Phase 'HGC-loss-restart' -Action { Invoke-T36HgcLossPoint -Point 13 }
 Invoke-T36PointGuard -Point 14 -Phase 'HGC-loss-restart' -Action { Invoke-T36HgcLossPoint -Point 14 }
 Invoke-T36PointGuard -Point 15 -Phase 'HGC-loss-restart' -Action { Invoke-T36HgcLossPoint -Point 15 }
 Invoke-T36PointGuard -Point 16 -Phase 'HGC-loss-restart' -Action { Invoke-T36HgcLossPoint -Point 16 -SecondRestart }
 $outcome='PASS'
}
catch{
 $failure=[string]$_.Exception.Message
 Write-Error ('P6B_T36_MATRIX_STOP: '+$failure)
}
finally{
 for($point=1;$point -le 16;$point++){
  if(@($script:PointResults|Where-Object{[int]$_.Point -eq $point}).Count -eq 0){
   $phase=if($point -le 9){'Broker-loss'}else{'HGC-loss-restart'}
   $detail=if([string]::IsNullOrWhiteSpace($failure)){'No result emitted before runner termination'}else{'Stopped after earlier failure: '+$failure}
   Add-T36PointResult -Point $point -Phase $phase -Status 'NOT RUN' -Details $detail -AssertionStart $script:AssertionCount
  }
 }
 try{Write-T36Summary -Outcome $outcome -Failure $failure}catch{Write-Error ('P6B_T36_SUMMARY_FAILED: '+$_.Exception.Message)}
}
if(-not [string]::IsNullOrWhiteSpace($failure)){throw $failure}
Write-Host ('P6B_T36_MATRIX_RESULT: PASS; points=16; assertions='+$script:AssertionCount)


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
$script:T36ProvisioningSid = 'S-1-5-18'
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
 return $true
}
function Get-T36Property {
 param($Object,[string]$Name,$Default=$null)
 if($null -eq $Object){return $Default}
 $property=$Object.PSObject.Properties[$Name]
 if($null -eq $property){return $Default}
 return $property.Value
}
$script:T36RealWriteAtomic=(Get-Item -LiteralPath Function:\Write-LocalAIHgcAtomicJson).ScriptBlock
function Write-LocalAIHgcAtomicJson {
 param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)]$Value)
 & $script:T36RealWriteAtomic -Path $Path -Value $Value
 $script:T36AtomicWriteCount++
 Write-T36JournalTrace -Kind 'HgcAtomicJsonFlushedAndReadBack' -Path $Path
}
$script:T36RealAddJournalEvent=(Get-Item -LiteralPath Function:\Add-LocalAIHgcJournalEvent).ScriptBlock
function Add-LocalAIHgcJournalEvent {
 param([Parameter(Mandatory=$true)][string]$JournalRoot,[Parameter(Mandatory=$true)]$Event)
 & $script:T36RealAddJournalEvent -JournalRoot $JournalRoot -Event $Event
 $script:T36EventWriteCount++
 Write-T36JournalTrace -Kind 'HgcEventAppendFlushed' -Path (Join-Path $JournalRoot 'events.jsonl')
}
function Get-T36ActiveJournal {$path=Join-Path (Join-Path $script:T36CaseRoot 'hgc') 'Journal\active.json';if(-not(Test-Path -LiteralPath $path -PathType Leaf)){return $null};return(Get-Content -LiteralPath $path -Raw -Encoding UTF8|ConvertFrom-Json)}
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
  $fixture=Invoke-LocalAIHgcNoInferenceBrokerFixtureInternal -Lease $admission.Lease -FixtureId ([string]$config.FixtureId) -ExpectedBrokerInstanceId ([string]$config.BrokerInstanceId)
  $active=Get-T36ActiveJournal
  Write-T36WorkerResult ([pscustomobject]@{
   Status='FixtureReturned';FixtureStatus=[string]$fixture.Status
   ProcessExecutionId=[string]$fixture.ProcessExecutionId;PrepareMessageId=[string]$fixture.PrepareMessageId
   DispatchId=[string]$fixture.DispatchId;BrokerInstanceId=[string]$fixture.BrokerInstanceId
   ResumePreviousSuspendCount=[int]$fixture.ResumeResult.PreviousSuspendCount
   ActiveState=[string]$active.State;ProcessLaunchIntentState=[string]$active.ProcessLaunchIntentState
   HgcAtomicWriteCount=[int]$script:T36AtomicWriteCount;HgcJournalEventWriteCount=[int]$script:T36EventWriteCount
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
  ActiveState=[string](Get-T36Property -Object $active -Name 'State' -Default '')
  ProcessLaunchIntentState=[string](Get-T36Property -Object $active -Name 'ProcessLaunchIntentState' -Default '')
  ProcessExecutionId=[string](Get-T36Property -Object $active -Name 'ProcessExecutionId' -Default '')
  PrepareMessageId=[string](Get-T36Property -Object $active -Name 'ProcessPrepareMessageId' -Default '')
  ProcessRecordSha256=[string](Get-T36Property -Object $active -Name 'ProcessRecordSha256' -Default '')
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
# T36_RUNNER_IMPLEMENTATION
 -and $recovery.Result.TerminalStderrSha256 -match '^[0-9a-f]{64}
) ("Broker point "+$Point+": original DispatchId remains canonical")
 }
}
function Invoke-T36BrokerCrashPoint {
 param([Parameter(Mandatory=$true)][ValidateRange(1,9)][int]$Point)
 $start=$script:AssertionCount;$phase='Broker-loss';$case=New-T36CaseRoot -Point $Point -Phase $phase
 $shim=$null;$broker=$null;$child=$null
 try{
  $shim=Compile-T36Shim -CaseRoot $case
  Set-T36CaseEnvironment -CaseRoot $case -ShimPath $shim.Path
  $broker=Start-T36Broker -CaseRoot $case -ShimPath $shim.Path -FaultPoint $Point -HgcLossPoint 0
  $caseId=[Guid]::NewGuid().ToString('N')
  $fixture=Invoke-T36Worker -CaseRoot $case -CaseId $caseId -WorkspaceRoot (Join-Path $case 'workspace') -Action 'Fixture' -BrokerInstanceId $broker.InstanceId -FixtureId 'stdout-stderr-exit7' -TimeoutSeconds 50
  if($Point -eq 9){
   Assert-T36 ($fixture.ExitCode -eq 0 -and $null -ne $fixture.Result -and [string]$fixture.Result.Status -eq 'FixtureReturned') 'Broker point 9: HGC fixture resumed the child before terminal crash injection'
   $active=Get-T36Active $case;$child=Get-T36NativeChild $case
   $exit=Wait-T36ExactChildExit -Child $child -TimeoutSeconds 12
   Assert-T36 ($exit.Exited -and [UInt32]$exit.ExitCode -eq 7) 'Broker point 9: exact observer proves fixture child exited with code 7'
   $recovery=Invoke-T36Worker -CaseRoot $case -CaseId $caseId -WorkspaceRoot (Join-Path $case 'workspace') -Action 'Recovery' -BrokerInstanceId $broker.InstanceId -ProcessExecutionId ([string]$active.ProcessExecutionId) -PrepareMessageId ([string]$active.ProcessPrepareMessageId) -ProcessRecordSha256 ([string]$active.ProcessRecordSha256) -CompleteAfterRecovery $false -TimeoutSeconds 30
   Assert-T36 ($recovery.ExitCode -eq 0 -and $null -ne $recovery.Result -and [string]$recovery.Result.Status -eq 'BlockedUnresolved') 'Broker point 9: failed terminal query persisted BlockedUnresolved HGC state'
  }else{
   Assert-T36 ($fixture.ExitCode -eq 0 -and $null -ne $fixture.Result -and [string]$fixture.Result.Status -eq 'WorkerFailed') ("Broker point "+$Point+": HGC worker recorded interrupted IPC as unresolved failure")
  }
  $brokerExit=Wait-RunnerChild -Process $broker.Process -TimeoutSeconds 20 -Role ('Broker fault point '+$Point)
  Assert-T36 ($brokerExit -eq (80+$Point)) ("Broker point "+$Point+": Broker terminated at the exact injected fault boundary")
  $active=Get-T36Active $case
  Assert-T36SafetyState -Active $active -Label ("Broker point "+$Point)
  Assert-T36NoRetry -CaseRoot $case -Label ("Broker point "+$Point) -Active $active
  if($Point -ne 9){Assert-T36 ([string]$active.ProcessLaunchIntentState -eq 'OutcomeUnknown') ("Broker point "+$Point+": HGC preserved OutcomeUnknown rather than releasing lane")}else{Assert-T36 ([string]$active.State -eq 'BlockedUnresolved') 'Broker point 9: HGC remains durably BlockedUnresolved'}
  Assert-T36 ([string]$active.State -notin @('Free','RestoredVerified')) ("Broker point "+$Point+": host lane was not prematurely released")
  Assert-T36BrokerFaultJournal -Point $Point -CaseRoot $case -Active $active -Broker $broker
  if($Point -ge 2){
   if($null -eq $child){$child=Get-T36NativeChild $case}
   Assert-T36 ([int]$child.Identity.ProcessId -gt 0) ("Broker point "+$Point+": exact identity is obtained from retained handle, not PID reopening")
   $processExit=Wait-T36ExactChildExit -Child $child -TimeoutSeconds 15
   Assert-T36 $processExit.Exited ("Broker point "+$Point+": exact process observer confirms child is no longer running")
   if($Point -in @(7,8,9)){Assert-T36 ([UInt32]$processExit.ExitCode -eq 7) ("Broker point "+$Point+": resumed fixture exact exit code is 7")}
  }
  Assert-T36JournalDurability -CaseRoot $case -Label ("Broker point "+$Point)
  $hashes=Get-T36EvidenceHashes -CaseRoot $case -BrokerRoot $broker.Root
  Add-T36PointResult -Point $Point -Phase $phase -Status 'PASS' -Details 'native/Broker/HGC fault oracle and fail-closed custody verified' -AssertionStart $start -CaseRoot $case -Hashes $hashes
 }finally{if($null -ne $child-and$null -ne $child.Handle){try{$child.Handle.Dispose()}catch{}};Stop-T36Broker $broker}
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
$script:T36ProvisioningSid = 'S-1-5-18'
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
 return $true
}
function Get-T36Property {
 param($Object,[string]$Name,$Default=$null)
 if($null -eq $Object){return $Default}
 $property=$Object.PSObject.Properties[$Name]
 if($null -eq $property){return $Default}
 return $property.Value
}
$script:T36RealWriteAtomic=(Get-Item -LiteralPath Function:\Write-LocalAIHgcAtomicJson).ScriptBlock
function Write-LocalAIHgcAtomicJson {
 param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)]$Value)
 & $script:T36RealWriteAtomic -Path $Path -Value $Value
 $script:T36AtomicWriteCount++
 Write-T36JournalTrace -Kind 'HgcAtomicJsonFlushedAndReadBack' -Path $Path
}
$script:T36RealAddJournalEvent=(Get-Item -LiteralPath Function:\Add-LocalAIHgcJournalEvent).ScriptBlock
function Add-LocalAIHgcJournalEvent {
 param([Parameter(Mandatory=$true)][string]$JournalRoot,[Parameter(Mandatory=$true)]$Event)
 & $script:T36RealAddJournalEvent -JournalRoot $JournalRoot -Event $Event
 $script:T36EventWriteCount++
 Write-T36JournalTrace -Kind 'HgcEventAppendFlushed' -Path (Join-Path $JournalRoot 'events.jsonl')
}
function Get-T36ActiveJournal {$path=Join-Path (Join-Path $script:T36CaseRoot 'hgc') 'Journal\active.json';if(-not(Test-Path -LiteralPath $path -PathType Leaf)){return $null};return(Get-Content -LiteralPath $path -Raw -Encoding UTF8|ConvertFrom-Json)}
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
  $fixture=Invoke-LocalAIHgcNoInferenceBrokerFixtureInternal -Lease $admission.Lease -FixtureId ([string]$config.FixtureId) -ExpectedBrokerInstanceId ([string]$config.BrokerInstanceId)
  $active=Get-T36ActiveJournal
  Write-T36WorkerResult ([pscustomobject]@{
   Status='FixtureReturned';FixtureStatus=[string]$fixture.Status
   ProcessExecutionId=[string]$fixture.ProcessExecutionId;PrepareMessageId=[string]$fixture.PrepareMessageId
   DispatchId=[string]$fixture.DispatchId;BrokerInstanceId=[string]$fixture.BrokerInstanceId
   ResumePreviousSuspendCount=[int]$fixture.ResumeResult.PreviousSuspendCount
   ActiveState=[string]$active.State;ProcessLaunchIntentState=[string]$active.ProcessLaunchIntentState
   HgcAtomicWriteCount=[int]$script:T36AtomicWriteCount;HgcJournalEventWriteCount=[int]$script:T36EventWriteCount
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
  ActiveState=[string](Get-T36Property -Object $active -Name 'State' -Default '')
  ProcessLaunchIntentState=[string](Get-T36Property -Object $active -Name 'ProcessLaunchIntentState' -Default '')
  ProcessExecutionId=[string](Get-T36Property -Object $active -Name 'ProcessExecutionId' -Default '')
  PrepareMessageId=[string](Get-T36Property -Object $active -Name 'ProcessPrepareMessageId' -Default '')
  ProcessRecordSha256=[string](Get-T36Property -Object $active -Name 'ProcessRecordSha256' -Default '')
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
# T36_RUNNER_IMPLEMENTATION
) ("HGC point "+$Point+": stdout and stderr hashes are durable")
   if($Point -in @(11,12)){Assert-T36 ([int]$recovery.Result.ProcessResumedCount -eq 0) ("HGC point "+$Point+": child was not resumed without validated acknowledgement")}
   if($Point -in @(13,14,15,16)){Assert-T36 ([int]$recovery.Result.ProcessResumedCount -eq 1) ("HGC point "+$Point+": Broker supervised exactly one actual resumption")}
   if($Point -eq 16){
    $stdoutPath=[string]$recovery.Result.TerminalStdoutPath;$stderrPath=[string]$recovery.Result.TerminalStderrPath
    Assert-T36 ((Get-FileSha256 $stdoutPath) -eq [string]$recovery.Result.TerminalStdoutSha256) 'HGC point 16: parent/descendant stdout bytes match terminal hash'
    Assert-T36 ((Get-FileSha256 $stderrPath) -eq [string]$recovery.Result.TerminalStderrSha256) 'HGC point 16: descendant stderr bytes match terminal hash'
    $stdoutText=Get-Content -LiteralPath $stdoutPath -Raw -Encoding UTF8;$stderrText=Get-Content -LiteralPath $stderrPath -Raw -Encoding UTF8
    Assert-T36 ($stdoutText.Contains('P6B_PARENT_DESCENDANT_PID:') -and $stdoutText.Contains('P6B_DESCENDANT_STDOUT')) 'HGC point 16: parent and descendant stdout were captured'
    Assert-T36 ($stderrText.Contains('P6B_DESCENDANT_STDERR')) 'HGC point 16: descendant stderr was captured'
    $reattach=@((Get-T36HgcEvents $case)|Where-Object{[string]$_.EventType -eq 'ProcessBrokerHgcRecoveryReattached'})
    Assert-T36 ($reattach.Count -eq 2) 'HGC point 16: two same-Broker recovery events were durably recorded'
    $distinct=@($reattach|Select-Object -ExpandProperty ReattachedHgcPid -Unique)
    Assert-T36 ($distinct.Count -eq 2) 'HGC point 16: both recovery HGC processes had distinct identities'
   }
  }
  Assert-T36 (-not $broker.Process.HasExited) ("HGC point "+$Point+": original Broker remained alive through HGC restart")
  $after=Get-T36Active -CaseRoot $case
  Assert-T36SafetyState -Active $after -Label ("HGC point "+$Point+" after recovery")
  Assert-T36 ([string]$after.State -eq 'Free') ("HGC point "+$Point+": HGC lane became Free only after safe reconciliation")
  Assert-T36NoRetry -CaseRoot $case -Label ("HGC point "+$Point) -Active $after
  if($Point -eq 13){
   $events=Get-T36NativeEvents $case
   $lossIndex=Get-T36EventIndex -Events $events -Property 'boundary' -Value 'HgcPeerTerminationConfirmedBeforeResumeThreadShimEntry'
   $entryIndex=Get-T36EventIndex -Events $events -Property 'event' -Value 'ResumeThreadShimEntered'
   $resultIndex=Get-T36EventIndex -Events $events -Property 'event' -Value 'ResumeThreadShimNativeResultCaptured'
   Assert-T36 ($lossIndex -ge 0 -and $entryIndex -gt $lossIndex -and $resultIndex -gt $entryIndex) 'HGC point 13: HGC termination preceded real ResumeThread shim entry and native result capture'
  }elseif($Point -eq 14){
   $events=Get-T36NativeEvents $case
   $heldIndex=Get-T36EventIndex -Events $events -Property 'boundary' -Value 'ResumeThreadNativeResultCapturedAndReturnHeld'
   $lossIndex=Get-T36EventIndex -Events $events -Property 'boundary' -Value 'HgcPeerTerminationConfirmedWhileNativeResultHeld'
   $returnIndex=Get-T36EventIndex -Events $events -Property 'boundary' -Value 'ResumeThreadNativeResultReturnedToProcessFactoryBeforeBrokerEvidence'
   Assert-T36 ($heldIndex -ge 0 -and $lossIndex -gt $heldIndex -and $returnIndex -gt $lossIndex) 'HGC point 14: native result capture/hold, HGC exit and ProcessFactory return occurred in order'
  }
  Assert-T36JournalDurability -CaseRoot $case -Label ("HGC point "+$Point)
  $native=Get-T36NativeEvents $case
  if($Point -eq 10){
   Assert-T36 (@($native|Where-Object{[string]$_.event -eq 'CreateProcessWNativeResultCaptured'}).Count -eq 0) 'HGC point 10: no native CreateProcessW result occurred'
  }else{
   Assert-T36 (@($native|Where-Object{[string]$_.event -eq 'CreateProcessWNativeResultCaptured'}).Count -eq 1) ("HGC point "+$Point+": exactly one CreateProcessW native result exists")
  }
  if($Point -in @(13,14,15,16)){
   $resumeNative=@($native|Where-Object{[string]$_.event -eq 'ResumeThreadShimNativeResultCaptured'})
   Assert-T36 ($resumeNative.Count -eq 1) ("HGC point "+$Point+": exactly one real ResumeThread result was captured")
   Assert-T36 ([int]$resumeNative[0].nativeSuccess -eq 1 -and [int]$resumeNative[0].processId -gt 0 -and [int]$resumeNative[0].threadId -gt 0 -and [int]$resumeNative[0].identityEvidenceValid -eq 1) ("HGC point "+$Point+": native result proves successful exact thread resumption and identity")
   Assert-T36 (@((Get-T36BrokerEvents $case)|Where-Object{[string]$_.EventType -eq 'ResumeThreadApiReturned'}).Count -eq 1) ("HGC point "+$Point+": Broker durably committed its actual ResumeThread result")
  }
  $hashes=Get-T36EvidenceHashes -CaseRoot $case -BrokerRoot $broker.Root
  $detail=if($Point -eq 14){'native result held; HGC terminated; result returned; Broker supervised and reattached'}elseif($Point -eq 13){'HGC terminated before ResumeThread native entry; Broker resumed and supervised'}elseif($Point -eq 16){'same Broker attached across two HGC restarts; descendant custody and streams verified'}elseif($Point -eq 10){'durable intent reconciled as PrepareNotAccepted with no child creation'}else{'same-Broker HGC restart, exact observer, journal durability and terminal custody verified'}
  Add-T36PointResult -Point $Point -Phase $phase -Status 'PASS' -Details $detail -AssertionStart $start -CaseRoot $case -Hashes $hashes
 }finally{
  if($null -ne $child-and$null -ne $child.Handle){try{$child.Handle.Dispose()}catch{}}
  Stop-T36Broker $broker
 }
}

# T36_RUNNER_IMPLEMENTATION
) ("Broker point "+$Point+": original DispatchId remains canonical")
 }
}
function Invoke-T36BrokerCrashPoint {
 param([Parameter(Mandatory=$true)][ValidateRange(1,9)][int]$Point)
 $start=$script:AssertionCount;$phase='Broker-loss';$case=New-T36CaseRoot -Point $Point -Phase $phase
 $shim=$null;$broker=$null;$child=$null
 try{
  $shim=Compile-T36Shim -CaseRoot $case
  Set-T36CaseEnvironment -CaseRoot $case -ShimPath $shim.Path
  $broker=Start-T36Broker -CaseRoot $case -ShimPath $shim.Path -FaultPoint $Point -HgcLossPoint 0
  $caseId=[Guid]::NewGuid().ToString('N')
  $fixture=Invoke-T36Worker -CaseRoot $case -CaseId $caseId -WorkspaceRoot (Join-Path $case 'workspace') -Action 'Fixture' -BrokerInstanceId $broker.InstanceId -FixtureId 'stdout-stderr-exit7' -TimeoutSeconds 50
  if($Point -eq 9){
   Assert-T36 ($fixture.ExitCode -eq 0 -and $null -ne $fixture.Result -and [string]$fixture.Result.Status -eq 'FixtureReturned') 'Broker point 9: HGC fixture resumed the child before terminal crash injection'
   $active=Get-T36Active $case;$child=Get-T36NativeChild $case
   $exit=Wait-T36ExactChildExit -Child $child -TimeoutSeconds 12
   Assert-T36 ($exit.Exited -and [UInt32]$exit.ExitCode -eq 7) 'Broker point 9: exact observer proves fixture child exited with code 7'
   $recovery=Invoke-T36Worker -CaseRoot $case -CaseId $caseId -WorkspaceRoot (Join-Path $case 'workspace') -Action 'Recovery' -BrokerInstanceId $broker.InstanceId -ProcessExecutionId ([string]$active.ProcessExecutionId) -PrepareMessageId ([string]$active.ProcessPrepareMessageId) -ProcessRecordSha256 ([string]$active.ProcessRecordSha256) -CompleteAfterRecovery $false -TimeoutSeconds 30
   Assert-T36 ($recovery.ExitCode -eq 0 -and $null -ne $recovery.Result -and [string]$recovery.Result.Status -eq 'BlockedUnresolved') 'Broker point 9: failed terminal query persisted BlockedUnresolved HGC state'
  }else{
   Assert-T36 ($fixture.ExitCode -eq 0 -and $null -ne $fixture.Result -and [string]$fixture.Result.Status -eq 'WorkerFailed') ("Broker point "+$Point+": HGC worker recorded interrupted IPC as unresolved failure")
  }
  $brokerExit=Wait-RunnerChild -Process $broker.Process -TimeoutSeconds 20 -Role ('Broker fault point '+$Point)
  Assert-T36 ($brokerExit -eq (80+$Point)) ("Broker point "+$Point+": Broker terminated at the exact injected fault boundary")
  $active=Get-T36Active $case
  Assert-T36SafetyState -Active $active -Label ("Broker point "+$Point)
  Assert-T36NoRetry -CaseRoot $case -Label ("Broker point "+$Point) -Active $active
  if($Point -ne 9){Assert-T36 ([string]$active.ProcessLaunchIntentState -eq 'OutcomeUnknown') ("Broker point "+$Point+": HGC preserved OutcomeUnknown rather than releasing lane")}else{Assert-T36 ([string]$active.State -eq 'BlockedUnresolved') 'Broker point 9: HGC remains durably BlockedUnresolved'}
  Assert-T36 ([string]$active.State -notin @('Free','RestoredVerified')) ("Broker point "+$Point+": host lane was not prematurely released")
  Assert-T36BrokerFaultJournal -Point $Point -CaseRoot $case -Active $active -Broker $broker
  if($Point -ge 2){
   if($null -eq $child){$child=Get-T36NativeChild $case}
   Assert-T36 ([int]$child.Identity.ProcessId -gt 0) ("Broker point "+$Point+": exact identity is obtained from retained handle, not PID reopening")
   $processExit=Wait-T36ExactChildExit -Child $child -TimeoutSeconds 15
   Assert-T36 $processExit.Exited ("Broker point "+$Point+": exact process observer confirms child is no longer running")
   if($Point -in @(7,8,9)){Assert-T36 ([UInt32]$processExit.ExitCode -eq 7) ("Broker point "+$Point+": resumed fixture exact exit code is 7")}
  }
  Assert-T36JournalDurability -CaseRoot $case -Label ("Broker point "+$Point)
  $hashes=Get-T36EvidenceHashes -CaseRoot $case -BrokerRoot $broker.Root
  Add-T36PointResult -Point $Point -Phase $phase -Status 'PASS' -Details 'native/Broker/HGC fault oracle and fail-closed custody verified' -AssertionStart $start -CaseRoot $case -Hashes $hashes
 }finally{if($null -ne $child-and$null -ne $child.Handle){try{$child.Handle.Dispose()}catch{}};Stop-T36Broker $broker}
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
$script:T36ProvisioningSid = 'S-1-5-18'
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
 return $true
}
function Get-T36Property {
 param($Object,[string]$Name,$Default=$null)
 if($null -eq $Object){return $Default}
 $property=$Object.PSObject.Properties[$Name]
 if($null -eq $property){return $Default}
 return $property.Value
}
$script:T36RealWriteAtomic=(Get-Item -LiteralPath Function:\Write-LocalAIHgcAtomicJson).ScriptBlock
function Write-LocalAIHgcAtomicJson {
 param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)]$Value)
 & $script:T36RealWriteAtomic -Path $Path -Value $Value
 $script:T36AtomicWriteCount++
 Write-T36JournalTrace -Kind 'HgcAtomicJsonFlushedAndReadBack' -Path $Path
}
$script:T36RealAddJournalEvent=(Get-Item -LiteralPath Function:\Add-LocalAIHgcJournalEvent).ScriptBlock
function Add-LocalAIHgcJournalEvent {
 param([Parameter(Mandatory=$true)][string]$JournalRoot,[Parameter(Mandatory=$true)]$Event)
 & $script:T36RealAddJournalEvent -JournalRoot $JournalRoot -Event $Event
 $script:T36EventWriteCount++
 Write-T36JournalTrace -Kind 'HgcEventAppendFlushed' -Path (Join-Path $JournalRoot 'events.jsonl')
}
function Get-T36ActiveJournal {$path=Join-Path (Join-Path $script:T36CaseRoot 'hgc') 'Journal\active.json';if(-not(Test-Path -LiteralPath $path -PathType Leaf)){return $null};return(Get-Content -LiteralPath $path -Raw -Encoding UTF8|ConvertFrom-Json)}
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
  $fixture=Invoke-LocalAIHgcNoInferenceBrokerFixtureInternal -Lease $admission.Lease -FixtureId ([string]$config.FixtureId) -ExpectedBrokerInstanceId ([string]$config.BrokerInstanceId)
  $active=Get-T36ActiveJournal
  Write-T36WorkerResult ([pscustomobject]@{
   Status='FixtureReturned';FixtureStatus=[string]$fixture.Status
   ProcessExecutionId=[string]$fixture.ProcessExecutionId;PrepareMessageId=[string]$fixture.PrepareMessageId
   DispatchId=[string]$fixture.DispatchId;BrokerInstanceId=[string]$fixture.BrokerInstanceId
   ResumePreviousSuspendCount=[int]$fixture.ResumeResult.PreviousSuspendCount
   ActiveState=[string]$active.State;ProcessLaunchIntentState=[string]$active.ProcessLaunchIntentState
   HgcAtomicWriteCount=[int]$script:T36AtomicWriteCount;HgcJournalEventWriteCount=[int]$script:T36EventWriteCount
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
  ActiveState=[string](Get-T36Property -Object $active -Name 'State' -Default '')
  ProcessLaunchIntentState=[string](Get-T36Property -Object $active -Name 'ProcessLaunchIntentState' -Default '')
  ProcessExecutionId=[string](Get-T36Property -Object $active -Name 'ProcessExecutionId' -Default '')
  PrepareMessageId=[string](Get-T36Property -Object $active -Name 'ProcessPrepareMessageId' -Default '')
  ProcessRecordSha256=[string](Get-T36Property -Object $active -Name 'ProcessRecordSha256' -Default '')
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
# T36_RUNNER_IMPLEMENTATION
