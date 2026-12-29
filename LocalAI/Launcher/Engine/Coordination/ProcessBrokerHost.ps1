[CmdletBinding()]
param([switch]$TestHarness,[string]$TestRoot='',[ValidateRange(0,16)][int]$FaultPoint=0,[ValidateRange(0,16)][int]$HgcLossPoint=0)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$sourceRoot=Split-Path -Parent $PSCommandPath
. (Join-Path $sourceRoot 'ProcessBrokerProtocol.ps1')
. (Join-Path $sourceRoot 'ProcessFactory.ps1')
if($TestHarness -and $env:GITHUB_ACTIONS -ne 'true'){throw 'TestHarness is CI-only.'}
if((-not $TestHarness) -and ($FaultPoint -ne 0 -or $HgcLossPoint -ne 0 -or $TestRoot)){throw 'Test controls are unavailable in production host mode.'}
if($TestHarness){if(-not $TestRoot){throw 'TestRoot required.'};$script:Root=[IO.Path]::GetFullPath($TestRoot);New-Item -ItemType Directory -Path $script:Root -Force|Out-Null}
else{$script:Root=Join-Path $env:ProgramData 'LocalAI\ProcessBroker\v1';if(-not(Test-Path -LiteralPath $script:Root -PathType Container)){throw 'Protected Broker journal root is not provisioned.'};$rootItem=Get-Item -LiteralPath $script:Root -Force;if($rootItem.Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Broker journal root reparse point rejected.'};if(-not(Get-Acl -LiteralPath $script:Root).AreAccessRulesProtected){throw 'Broker journal root DACL must be protected.'}}
$script:Instance=[Guid]::NewGuid().ToString('N');$script:Nonce=[Guid]::NewGuid().ToString('N')
$script:Identity=[LocalAI.ProcessBroker.ProcessBrokerNative]::GetCurrentProcessIdentity()
$script:Exe=[IO.Path]::GetFullPath((Join-Path $PSHOME 'powershell.exe'))
if(-not[string]::Equals($script:Identity.ExecutablePath,$script:Exe,[StringComparison]::OrdinalIgnoreCase)){throw 'Broker executable identity is not canonical Windows PowerShell 5.1.'}
$script:HostPath=[IO.Path]::GetFullPath($PSCommandPath);$script:HostHash=(Get-FileHash -LiteralPath $script:HostPath -Algorithm SHA256).Hash.ToLowerInvariant()
$script:OwnerSid=[string]$script:Identity.OwnerSid;$script:SessionId=[int]$script:Identity.SessionId
$script:Workloads=@{};$script:Seen=@{};$script:FaultPoint=$FaultPoint;$script:HgcLossPoint=$HgcLossPoint
$script:ProcessStartCount=0;$script:ProcessCreatedCount=0;$script:ResumeEntryCount=0;$script:ResumeReturnCount=0;$script:ProcessResumedCount=0
function Get-BrokerHash {param([string]$Text)return Get-LocalAIProcessBrokerSha256 -Text $Text}
function Add-BrokerEvent {
 param([string]$Type,[string]$Execution='',[string]$Workload='',[string]$Attempt='',[string]$Dispatch='',[string]$Message='',$Data=@{})
 $e=[ordered]@{SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=(Get-Date).ToUniversalTime().ToString('o');EventType=$Type;BrokerInstanceId=$script:Instance;BrokerPid=$PID;BrokerCreationFileTimeUtc=$script:Identity.ProcessCreationFileTimeUtc;ProcessExecutionId=$Execution;WorkloadId=$Workload;AttemptId=$Attempt;DispatchId=$Dispatch;MessageId=$Message;Data=$Data}
 $path=Join-Path $script:Root 'broker-events.jsonl';$json=ConvertTo-LocalAIProcessBrokerCanonicalJson -Value $e;$bytes=(New-Object Text.UTF8Encoding($false)).GetBytes($json+[Environment]::NewLine)
 $fs=New-Object IO.FileStream($path,[IO.FileMode]::Append,[IO.FileAccess]::Write,[IO.FileShare]::Read);try{$fs.Write($bytes,0,$bytes.Length);$fs.Flush($true)}finally{$fs.Dispose()}
 return [pscustomobject]@{EventId=$e.EventId;Sha256=(Get-BrokerHash $json)}
}
function Write-BrokerJson {
 param([string]$Path,$Value)
 $json=ConvertTo-LocalAIProcessBrokerCanonicalJson -Value $Value;$bytes=(New-Object Text.UTF8Encoding($false)).GetBytes($json);$temp=$Path+'.'+[Guid]::NewGuid().ToString('N')+'.tmp'
 $fs=New-Object IO.FileStream($temp,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None);try{$fs.Write($bytes,0,$bytes.Length);$fs.Flush($true)}finally{$fs.Dispose()}
 if(Test-Path -LiteralPath $Path -PathType Leaf){[IO.File]::Replace($temp,$Path,$null)}else{[IO.File]::Move($temp,$Path)}
 $read=Get-Content -LiteralPath $Path -Raw -Encoding UTF8;if((Get-BrokerHash $read)-ne(Get-BrokerHash $json)){throw 'Broker journal readback mismatch.'};return (Get-BrokerHash $json)
}
function Test-Fault {param([int]$Point,[string]$Boundary);if($TestHarness -and $script:FaultPoint -eq $Point){[Console]::Error.WriteLine("P6B_T36_BROKER_FAULT $Point $Boundary");[Console]::Error.Flush();[Environment]::Exit(80+$Point)}}
function Assert-Peer {
 param($Advertised,$Actual)
 foreach($f in @('ProcessId','ProcessCreationFileTimeUtc','OwnerSid','SessionId','ExecutablePath','ExecutableSha256')){if([string]$Advertised.$f -ne [string]$Actual.$f){throw ('HGC peer identity mismatch: '+$f)}}
 if($Actual.OwnerSid -ne $script:OwnerSid -or [int]$Actual.SessionId -ne $script:SessionId){throw 'HGC must have the same OwnerSid and session as Broker.'}
 if(-not[string]::Equals($Actual.ExecutablePath,$script:Exe,[StringComparison]::OrdinalIgnoreCase) -or $Actual.ExecutableSha256 -ne $script:Identity.ExecutableSha256){throw 'HGC executable path/hash is not authenticated.'}
}
function Connect-AuthenticatedHgc {
 $h=[LocalAI.ProcessBroker.ProcessBrokerNative]::CreateAndConnectServerPipe($script:OwnerSid);$pipe=$null
 try{
  $pipe=[IO.Pipes.NamedPipeServerStream]::new([IO.Pipes.PipeDirection]::InOut,$false,$true,$h)
  $clientPid=[LocalAI.ProcessBroker.ProcessBrokerNative]::GetClientProcessId($h);$actual=[LocalAI.ProcessBroker.ProcessBrokerNative]::GetProcessIdentity($clientPid)
  $hgcPath=[IO.Path]::GetFullPath((Join-Path $sourceRoot 'HostGenerationCoordinator.ps1'))
  $challenge=[pscustomobject]@{BrokerInstanceId=$script:Instance;BrokerInstanceNonce=$script:Nonce;BrokerIdentity=$script:Identity;BrokerScriptPath=$script:HostPath;BrokerScriptSha256=$script:HostHash;ProtocolVersion=1}
  Write-LocalAIProcessBrokerFrame -Stream $pipe -Message (New-LocalAIProcessBrokerMessage -MessageType BrokerChallenge -MessageId ([Guid]::NewGuid().ToString('N')) -Payload $challenge)
  $auth=Read-LocalAIProcessBrokerFrame -Stream $pipe;if($auth.MessageType -ne 'AuthenticateClient'){throw 'HGC authentication is the first required message.'}
  Assert-Peer $auth.Payload.PeerIdentity $actual
  if(-not[string]::Equals([IO.Path]::GetFullPath($auth.Payload.HgcScriptPath),$hgcPath,[StringComparison]::OrdinalIgnoreCase)){throw 'HGC script path is not the pinned package path.'}
  $hgcHash=(Get-FileHash -LiteralPath $hgcPath -Algorithm SHA256).Hash.ToLowerInvariant()
  if($auth.Payload.HgcScriptSha256 -ne $hgcHash -or $auth.Payload.BrokerInstanceId -ne $script:Instance -or $auth.Payload.BrokerInstanceNonce -ne $script:Nonce){throw 'HGC script hash or Broker challenge binding mismatch.'}
  Write-LocalAIProcessBrokerFrame -Stream $pipe -Message (New-LocalAIProcessBrokerMessage -MessageType Authenticated -MessageId ([Guid]::NewGuid().ToString('N')) -Payload ([pscustomobject]@{BrokerInstanceId=$script:Instance;BrokerInstanceNonce=$script:Nonce;AuthenticatedClientPid=$clientPid;AuthenticatedClientCreationFileTimeUtc=$actual.ProcessCreationFileTimeUtc}))
  return [pscustomobject]@{Pipe=$pipe;ClientPid=$clientPid;Identity=$actual}
 }catch{if($pipe){$pipe.Dispose()}else{$h.Dispose()};throw}
}
function New-FixtureArguments {
 param([string]$FixtureId)
 if($FixtureId -eq 'stdout-stderr-exit7'){$code="[Console]::Out.WriteLine('P6B_FIXTURE_STDOUT');[Console]::Error.WriteLine('P6B_FIXTURE_STDERR');Start-Sleep -Milliseconds 2500;exit 7"}
 elseif($FixtureId -eq 'descendant-custody'){
  $child="[Console]::Out.WriteLine('P6B_DESCENDANT_STDOUT');[Console]::Error.WriteLine('P6B_DESCENDANT_STDERR');Start-Sleep -Milliseconds 250"
  $encodedChild=[Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($child))
  $code='$pinfo=New-Object System.Diagnostics.ProcessStartInfo;$pinfo.FileName=''{0}'';$pinfo.Arguments=''-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand {1}'';$pinfo.UseShellExecute=$false;$pinfo.CreateNoWindow=$true;$p=[Diagnostics.Process]::Start($pinfo);[Console]::Out.WriteLine((''P6B_PARENT_DESCENDANT_PID:''+$p.Id))' -f ($PSHOME+'\powershell.exe'),$encodedChild
 }else{throw 'Broker workload is not an allowlisted deterministic no-inference fixture.'}
 return ('-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand '+[Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($code)))
}
function Get-Workload {param([string]$Id);if(-not$script:Workloads.ContainsKey($Id)){throw 'ProcessExecutionId is not retained by this live Broker.'};return $script:Workloads[$Id]}
function Update-Terminal {
 param($w)
 if($w.TerminalDurable -or -not[LocalAI.ProcessBroker.ProcessBrokerNative]::IsProcessExited($w.Started.ProcessHandle)){return}
 if(-not[LocalAI.ProcessBroker.ProcessBrokerNative]::WaitForJobEmpty($w.Started.JobHandle,10000)){return}
 Test-Fault 9 'ChildExitBeforeTerminalEvidence'
 $out=$w.Started.StdoutCapture.GetAwaiter().GetResult();$err=$w.Started.StderrCapture.GetAwaiter().GetResult();$exit=[LocalAI.ProcessBroker.ProcessBrokerNative]::GetExactProcessExitCode($w.Started.ProcessHandle)
 $terminal=[pscustomobject]@{SchemaVersion=1;EventType='ProcessTerminalEvidence';BrokerInstanceId=$script:Instance;ProcessExecutionId=$w.ProcessExecutionId;WorkloadId=$w.WorkloadId;AttemptId=$w.AttemptId;ProcessId=$w.Started.ProcessId;ProcessCreationFileTimeUtc=$w.Started.ProcessCreationFileTimeUtc;JobActiveProcessCount=0;ProcessExited=$true;ExitCode=$exit;Stdout=$out;Stderr=$err;TerminalFlushed=$true}
 $hash=Write-BrokerJson $w.TerminalPath $terminal
 [void](Add-BrokerEvent 'ProcessTerminalEvidenceCommitted' $w.ProcessExecutionId $w.WorkloadId $w.AttemptId $w.DispatchId $w.PrepareMessageId @{TerminalSha256=$hash;ExitCode=$exit;StdoutSha256=$out.Sha256;StderrSha256=$err.Sha256})
 $w.Terminal=$terminal;$w.TerminalSha256=$hash;$w.TerminalDurable=$true
}
function Send-Rejected {param($Pipe,[string]$Reason,[string]$MessageId);Write-LocalAIProcessBrokerFrame -Stream $Pipe -Message (New-LocalAIProcessBrokerMessage -MessageType BrokerRejected -MessageId $MessageId -Payload ([pscustomobject]@{Reason=$Reason;FailClosed=$true;BrokerInstanceId=$script:Instance}))}
function Invoke-Prepare {
 param($Pipe,[int]$ClientPid,$Message)
 $p=$Message.Payload;$id=[string]$p.ProcessExecutionId;$mid=[string]$Message.MessageId
 if($p.OriginKind -ne 'DeterministicNoInference' -or $p.WorkloadKind -ne 'DeterministicNoInference'){throw 'Phase B test Broker accepts deterministic no-inference fixtures only; production process routes are disabled.'}
 if($p.FixtureId -notin @('stdout-stderr-exit7','descendant-custody')){throw 'FixtureId is not allowlisted.'}
 foreach($f in @('RequestId','AdmissionAttemptId','WorkloadId','AttemptId','ProcessExecutionId','IntentSha256','PayloadSha256')){if([string]::IsNullOrWhiteSpace([string]$p.$f)){throw ('Missing prepare field: '+$f)}}
 foreach($f in @('RequestId','AdmissionAttemptId','WorkloadId','AttemptId','ProcessExecutionId')){$g=[Guid]::Empty;if(-not[Guid]::TryParseExact([string]$p.$f,'N',[ref]$g)){throw ('Invalid canonical GUID: '+$f)}}
 if($p.IntentSha256 -notmatch '^[0-9a-f]{64}$' -or $p.PayloadSha256 -notmatch '^[0-9a-f]{64}$'){throw 'Intent/Payload hash invalid.'}
 if($script:Workloads.ContainsKey($id)){throw 'ProcessExecutionId already exists.'}
 Test-Fault 1 'DurableHgcIntentBeforeCreateProcessWEntry'
 $app=$script:Exe;$args=New-FixtureArguments $p.FixtureId
 $argHash=Get-BrokerHash $args;$working=$script:Root;$workingHash=Get-BrokerHash $working
  $script:CurrentCreateProcessStartCount=0;$script:CurrentCreateProcessCreatedCount=0
 $spool=Join-Path (Join-Path $script:Root 'spool') $id;New-Item -ItemType Directory -Path $spool -Force|Out-Null
 $outPath=Join-Path $spool 'stdout.bin';$errPath=Join-Path $spool 'stderr.bin';$jobId=[Guid]::NewGuid().ToString('N')
 $recPath=Join-Path $script:Root ($id+'.process-started.json');$terminalPath=Join-Path $script:Root ($id+'.terminal.json')
 [void](Add-BrokerEvent 'ProcessLaunchIntentAccepted' $id $p.WorkloadId $p.AttemptId '' $mid @{IntentSha256=$p.IntentSha256;FixtureId=$p.FixtureId})
 $callback=[Action[string]]{
  param($boundary)
  if($boundary -eq 'CreateProcessWEntry'){$script:ProcessStartCount++;$script:CurrentCreateProcessStartCount++;[void](Add-BrokerEvent 'ProcessCreateCallEntered' $id $p.WorkloadId $p.AttemptId '' $mid @{ProcessStartCount=$script:CurrentCreateProcessStartCount;BrokerGlobalProcessStartCount=$script:ProcessStartCount});Test-Fault 2 'CreateProcessWEntryBeforeResult'}
  elseif($boundary -eq 'AfterCreateProcessWReturnBeforeVerification'){$script:ProcessCreatedCount++;$script:CurrentCreateProcessCreatedCount++;[void](Add-BrokerEvent 'ProcessCreateCallReturned' $id $p.WorkloadId $p.AttemptId '' $mid @{ProcessCreatedCount=$script:CurrentCreateProcessCreatedCount;BrokerGlobalProcessCreatedCount=$script:ProcessCreatedCount});Test-Fault 3 'CreateProcessWReturnBeforeJobAndRecordVerification'}
 }
 $started=[LocalAI.ProcessBroker.ProcessBrokerNative]::CreateSuspendedContainedProcess($app,('"'+$app+'" '+$args),$working,$jobId,$callback)
 try{
  $started.StdoutCapture=[LocalAI.ProcessBroker.ProcessBrokerNative]::StartCapture($started.StdoutReadHandle,$outPath)
  $started.StderrCapture=[LocalAI.ProcessBroker.ProcessBrokerNative]::StartCapture($started.StderrReadHandle,$errPath)
  $child=[LocalAI.ProcessBroker.ProcessBrokerNative]::GetProcessIdentityFromHandle($started.ProcessHandle)
  if($child.OwnerSid -ne $script:OwnerSid -or [int]$child.SessionId -ne $script:SessionId){throw 'Created child OwnerSid/SessionId mismatch.'}
  $record=[pscustomobject]@{
   SchemaVersion=1;EventType='ProcessStartedInJob';BrokerInstanceId=$script:Instance;BrokerIdentity=$script:Identity
   ProcessExecutionId=$id;WorkloadId=$p.WorkloadId;AttemptId=$p.AttemptId;PrepareMessageId=$mid;RequestId=$p.RequestId;AdmissionAttemptId=$p.AdmissionAttemptId
   IntentSha256=$p.IntentSha256;PayloadSha256=$p.PayloadSha256;ProcessId=$started.ProcessId;ProcessCreationFileTimeUtc=$started.ProcessCreationFileTimeUtc
   ParentBrokerPid=$PID;ParentBrokerCreationFileTimeUtc=$script:Identity.ProcessCreationFileTimeUtc
   OwnerSid=$child.OwnerSid;SessionId=$child.SessionId;ExecutablePath=$child.ExecutablePath;ExecutableSha256=$child.ExecutableSha256
   JobIdentity=$jobId;JobMembershipVerified=$started.IsInJob;JobLimitFlags=$started.JobLimitFlags;KillOnJobClose=[bool](($started.JobLimitFlags-band 0x2000)-ne 0)
   BreakawayEnabled=[bool](($started.JobLimitFlags-band 0x1800)-ne 0);ArgumentVectorSha256=$argHash;WorkingDirectory=$working;WorkingDirectorySha256=$workingHash
   ProcessStartCount=$script:CurrentCreateProcessStartCount;ProcessCreatedCount=$script:CurrentCreateProcessCreatedCount;EnvironmentIdentitySha256=$started.EnvironmentIdentitySha256;FixtureId=$p.FixtureId;StdoutSpoolPath=$outPath;StderrSpoolPath=$errPath;CreatedSuspended=$true;ResumeAuthorizationCommitCount=0
  }
  if(-not$record.JobMembershipVerified -or -not$record.KillOnJobClose -or $record.BreakawayEnabled){throw 'Creation-time Job membership/limit failed.'}
  $rh=Write-BrokerJson $recPath $record
  if((Get-BrokerHash (Get-Content -LiteralPath $recPath -Raw -Encoding UTF8))-ne$rh){throw 'ProcessStartedInJob readback mismatch.'}
  [void](Add-BrokerEvent 'ProcessStartedInJobCommitted' $id $p.WorkloadId $p.AttemptId '' $mid @{RecordSha256=$rh;ProcessId=$started.ProcessId;ProcessCreationFileTimeUtc=$started.ProcessCreationFileTimeUtc})
  $w=[pscustomobject]@{ProcessExecutionId=$id;WorkloadId=$p.WorkloadId;AttemptId=$p.AttemptId;PrepareMessageId=$mid;DispatchId='';Started=$started;Record=$record;RecordSha256=$rh;TerminalPath=$terminalPath;Terminal=$null;TerminalSha256='';TerminalDurable=$false;ResumeAuthorizationValidated=$false;ResumeCalled=$false;ResumeApiEntered=$false;ResumeApiReturned=$false;ResumeApiEntryCount=0;ResumeApiReturnCount=0;ProcessResumedCount=0}
  $script:Workloads[$id]=$w
  Test-Fault 4 'ProcessStartedInJobBeforePreparedHandoff'
  $observer=[LocalAI.ProcessBroker.ProcessBrokerNative]::DuplicateRestrictedObserverToProcess($ClientPid,$started.ProcessHandle)
  $reply=New-LocalAIProcessBrokerMessage -MessageType PreparedContainedWorkload -MessageId ([Guid]::NewGuid().ToString('N')) -Payload ([pscustomobject]@{Status='PreparedContainedWorkload';BrokerInstanceId=$script:Instance;BrokerPid=$PID;BrokerCreationFileTimeUtc=$script:Identity.ProcessCreationFileTimeUtc;ProcessRecord=$record;ProcessRecordSha256=$rh;ObserverHandleValue=$observer;ObserverAccessMask=0x00101000;ProcessStartCount=$record.ProcessStartCount;ProcessCreatedCount=$record.ProcessCreatedCount;BrokerGlobalProcessStartCount=$script:ProcessStartCount;BrokerGlobalProcessCreatedCount=$script:ProcessCreatedCount})
  try{Write-LocalAIProcessBrokerFrame -Stream $Pipe -Message $reply}catch{[LocalAI.ProcessBroker.ProcessBrokerNative]::CloseRemoteHandle($ClientPid,$observer);throw}
  Test-Fault 5 'PreparedWorkloadAndObserverTransferredBeforeAuthorization'
 }catch{
  if($started){try{[void][LocalAI.ProcessBroker.ProcessBrokerNative]::TerminateExactJobAndWait($started.JobHandle,10000)}catch{};try{$started.Dispose()}catch{}}
  throw
 }
}
function Invoke-ResumeAck {
 param($Pipe,[int]$ClientPid,$Message)
 Test-Fault 6 'HgcAuthorizationCommittedBeforeBrokerAckValidation'
 $p=$Message.Payload;$id=[string]$p.ProcessExecutionId;$w=Get-Workload $id
 if($w.ResumeAuthorizationValidated -or $w.ResumeCalled){throw 'Second ResumeThread authorization/call rejected.'}
 if($p.PrepareMessageId -ne $w.PrepareMessageId){throw 'ResumeBoundaryRecorded prepare MessageId mismatch.'}
 $g=[Guid]::Empty;if(-not[Guid]::TryParseExact([string]$p.DispatchId,'N',[ref]$g)){throw 'Invalid HGC DispatchId.'}
 if([int]$p.ResumeAuthorizationCommitCount -ne 1 -or -not[bool]$p.Durable -or $p.ProcessRecordSha256 -ne $w.RecordSha256 -or $p.AcknowledgementSha256 -notmatch '^[0-9a-f]{64}$'){throw 'ResumeBoundaryRecorded durable evidence mismatch.'}
 $w.ResumeAuthorizationValidated=$true;$w.DispatchId=$p.DispatchId
 [void](Add-BrokerEvent 'ResumeBoundaryRecordedValidated' $id $w.WorkloadId $w.AttemptId $w.DispatchId $w.PrepareMessageId @{AckMessageId=$Message.MessageId;AcknowledgementSha256=$p.AcknowledgementSha256})
 if($TestHarness -and $script:HgcLossPoint -eq 13){[LocalAI.ProcessBroker.ProcessBrokerNative]::TerminatePeerProcessForTest($ClientPid)}
 $cb=[Action[string]]{
  param($boundary)
  if($boundary -eq 'ResumeThreadApiEntered'){$w.ResumeApiEntered=$true;$w.ResumeApiEntryCount++;$script:ResumeEntryCount++;[void](Add-BrokerEvent 'ResumeThreadApiEntered' $id $w.WorkloadId $w.AttemptId $w.DispatchId $w.PrepareMessageId @{BrokerResumeThreadApiEntryCount=$w.ResumeApiEntryCount;BrokerGlobalResumeThreadApiEntryCount=$script:ResumeEntryCount});if($TestHarness -and $script:HgcLossPoint -eq 14){[LocalAI.ProcessBroker.ProcessBrokerNative]::TerminatePeerProcessForTest($ClientPid)};Test-Fault 7 'ResumeThreadApiEnteredBeforeReturn'}
  elseif($boundary -like 'ResumeThreadApiReturned:*'){$previous=[UInt32]($boundary.Split(':')[1]);$w.ResumeApiReturned=$true;$w.ResumeApiReturnCount++;$script:ResumeReturnCount++;if($previous -eq 1){$w.ProcessResumedCount++;$script:ProcessResumedCount++};Test-Fault 8 'ResumeThreadApiReturnedBeforeDurableReturnEvidence';[void](Add-BrokerEvent 'ResumeThreadApiReturned' $id $w.WorkloadId $w.AttemptId $w.DispatchId $w.PrepareMessageId @{PreviousSuspendCount=$previous;BrokerResumeThreadApiReturnCount=$w.ResumeApiReturnCount;ProcessResumedCount=$w.ProcessResumedCount;PreviousSuspendCount=$w.PreviousSuspendCount;BrokerGlobalResumeThreadApiReturnCount=$script:ResumeReturnCount;BrokerGlobalProcessResumedCount=$script:ProcessResumedCount})}
 }
 $w.ResumeCalled=$true;$previous=[LocalAI.ProcessBroker.ProcessBrokerNative]::ResumePrimaryThreadOnce($w.Started.PrimaryThreadHandle,$cb)
 Write-LocalAIProcessBrokerFrame -Stream $Pipe -Message (New-LocalAIProcessBrokerMessage -MessageType ResumeResult -MessageId ([Guid]::NewGuid().ToString('N')) -Payload ([pscustomobject]@{Status=$(if($previous -eq 1){'ProcessResumed'}else{'OutcomeUnknown'});ProcessExecutionId=$id;PrepareMessageId=$w.PrepareMessageId;DispatchId=$w.DispatchId;PreviousSuspendCount=$previous;BrokerResumeThreadApiEntryCount=$w.ResumeApiEntryCount;BrokerResumeThreadApiReturnCount=$w.ResumeApiReturnCount;ProcessResumedCount=$w.ProcessResumedCount;BrokerGlobalResumeThreadApiEntryCount=$script:ResumeEntryCount;BrokerGlobalResumeThreadApiReturnCount=$script:ResumeReturnCount;BrokerGlobalProcessResumedCount=$script:ProcessResumedCount}))
}
function Invoke-Query {
 param($Pipe,[int]$ClientPid,$Message)
 $p=$Message.Payload
 $execution=[string]$p.ProcessExecutionId
 $prepareId=[string]$p.PrepareMessageId
 if(-not $script:Workloads.ContainsKey($execution)){
  # A negative acknowledgement is valid only when this still-live Broker
  # has never observed the exact Prepare MessageId. Seen-but-unretained is
  # ambiguous and must not be misreported as NotAccepted.
  if($script:Seen.ContainsKey($prepareId)){throw 'Broker observed Prepare MessageId but has no retained workload; acceptance is OutcomeUnknown.'}
  $reply=New-LocalAIProcessBrokerMessage -MessageType WorkloadEvidence -MessageId ([Guid]::NewGuid().ToString('N')) -Payload ([pscustomobject]@{
   Status='PrepareNotAccepted';BrokerInstanceId=$script:Instance
   ProcessExecutionId=$execution;PrepareMessageId=$prepareId
   ProcessStartCount=0;ProcessCreatedCount=0
   BrokerGlobalProcessStartCount=$script:ProcessStartCount;BrokerGlobalProcessCreatedCount=$script:ProcessCreatedCount
   ResumeAuthorizationValidated=$false;ResumeCalled=$false
   ResumeThreadApiEntryCount=0;ResumeThreadApiReturnCount=0;ProcessResumedCount=0
   NoCreateCallObserved=$true;NoObserverTransferred=$true
  })
  Write-LocalAIProcessBrokerFrame -Stream $Pipe -Message $reply
  return
 }
 $w=Get-Workload $execution
 if($prepareId -ne $w.PrepareMessageId){throw 'Query requires original prepare MessageId.'}
 Update-Terminal $w
 $observer=[LocalAI.ProcessBroker.ProcessBrokerNative]::DuplicateRestrictedObserverToProcess($ClientPid,$w.Started.ProcessHandle)
 $reply=New-LocalAIProcessBrokerMessage -MessageType WorkloadEvidence -MessageId ([Guid]::NewGuid().ToString('N')) -Payload ([pscustomobject]@{BrokerInstanceId=$script:Instance;ProcessExecutionId=$w.ProcessExecutionId;PrepareMessageId=$w.PrepareMessageId;ProcessRecord=$w.Record;EnvironmentIdentitySha256=$w.Record.EnvironmentIdentitySha256;ProcessRecordSha256=$w.RecordSha256;ObserverHandleValue=$observer;ObserverAccessMask=0x00101000;ResumeAuthorizationValidated=$w.ResumeAuthorizationValidated;ResumeCalled=$w.ResumeCalled;ResumeApiEntered=$w.ResumeApiEntered;ResumeApiReturned=$w.ResumeApiReturned;ResumeThreadApiEntryCount=$w.ResumeApiEntryCount;ResumeThreadApiReturnCount=$w.ResumeApiReturnCount;ProcessResumedCount=$w.ProcessResumedCount;ProcessStartCount=$w.Record.ProcessStartCount;ProcessCreatedCount=$w.Record.ProcessCreatedCount;BrokerGlobalResumeThreadApiEntryCount=$script:ResumeEntryCount;BrokerGlobalResumeThreadApiReturnCount=$script:ResumeReturnCount;BrokerGlobalProcessResumedCount=$script:ProcessResumedCount;BrokerGlobalProcessStartCount=$script:ProcessStartCount;BrokerGlobalProcessCreatedCount=$script:ProcessCreatedCount;TerminalDurable=$w.TerminalDurable;Terminal=$w.Terminal;TerminalSha256=$w.TerminalSha256})
 try{Write-LocalAIProcessBrokerFrame -Stream $Pipe -Message $reply}catch{[LocalAI.ProcessBroker.ProcessBrokerNative]::CloseRemoteHandle($ClientPid,$observer);throw}
}
function Invoke-BrokerConnection {
 $c=Connect-AuthenticatedHgc;$pipe=$c.Pipe;$clientProcessId=[int]$c.ClientPid;$pending=''
 try{
  while($pipe.IsConnected){
   try{$m=Read-LocalAIProcessBrokerFrame -Stream $pipe}catch{break}
   $mid=[string]$m.MessageId;$ph=Get-BrokerHash (ConvertTo-LocalAIProcessBrokerCanonicalJson -Value $m.Payload)
   if($script:Seen.ContainsKey($mid)){
    $old=$script:Seen[$mid]
    if($old.PayloadSha256 -ne $ph -or $old.Type -ne $m.MessageType){Send-Rejected $pipe 'MessageIdReplayPayloadConflict' $mid;break}
    if($m.MessageType -eq 'QueryWorkload'){Invoke-Query $pipe $clientProcessId $m}
    elseif($m.MessageType -eq 'PrepareContainedWorkload'){
     $pending=[string]$m.Payload.ProcessExecutionId
     $existing=Get-Workload ([string]$m.Payload.ProcessExecutionId)
     if($existing.PrepareMessageId -ne $mid){Send-Rejected $pipe 'PrepareMessageIdConflict' $mid}
     else{
      $observer=[LocalAI.ProcessBroker.ProcessBrokerNative]::DuplicateRestrictedObserverToProcess($clientProcessId,$existing.Started.ProcessHandle)
      $replay=New-LocalAIProcessBrokerMessage -MessageType PreparedContainedWorkload -MessageId ([Guid]::NewGuid().ToString('N')) -Payload ([pscustomobject]@{Status='PreparedContainedWorkload';BrokerInstanceId=$script:Instance;BrokerPid=$PID;BrokerCreationFileTimeUtc=$script:Identity.ProcessCreationFileTimeUtc;ProcessRecord=$existing.Record;ProcessRecordSha256=$existing.RecordSha256;ObserverHandleValue=$observer;ObserverAccessMask=0x00101000;IdempotentReplay=$true;ProcessStartCount=$script:ProcessStartCount;ProcessCreatedCount=$script:ProcessCreatedCount})
      try{Write-LocalAIProcessBrokerFrame -Stream $pipe -Message $replay}catch{[LocalAI.ProcessBroker.ProcessBrokerNative]::CloseRemoteHandle($clientProcessId,$observer);throw}
     }
    }
    elseif($m.MessageType -eq 'ResumeBoundaryRecorded'){Invoke-Query -Pipe $pipe -ClientPid $clientProcessId -Message $m}
    else{Send-Rejected $pipe 'DuplicateMessageAlreadyReconciled' $mid}
    continue
   }
   $script:Seen[$mid]=[pscustomobject]@{PayloadSha256=$ph;Type=$m.MessageType}
   switch([string]$m.MessageType){
    'PrepareContainedWorkload' {$pending=[string]$m.Payload.ProcessExecutionId;try{Invoke-Prepare $pipe $clientProcessId $m}catch{Send-Rejected $pipe $_.Exception.Message $mid}}
    'ResumeBoundaryRecorded' {$pending=[string]$m.Payload.ProcessExecutionId;try{Invoke-ResumeAck $pipe $clientProcessId $m}catch{Send-Rejected $pipe $_.Exception.Message $mid}}
    'QueryWorkload' {try{Invoke-Query $pipe $clientProcessId $m}catch{Send-Rejected $pipe $_.Exception.Message $mid}}
    'Ping' {Write-LocalAIProcessBrokerFrame -Stream $pipe -Message (New-LocalAIProcessBrokerMessage -MessageType Pong -MessageId ([Guid]::NewGuid().ToString('N')) -Payload ([pscustomobject]@{BrokerInstanceId=$script:Instance;BrokerPid=$PID}))}
    default {Send-Rejected $pipe 'MessageTypeNotAccepted' $mid}
   }
  }
 }finally{
  if($pending -and $script:Workloads.ContainsKey($pending)){
   $w=$script:Workloads[$pending]
   if(-not$w.ResumeAuthorizationValidated -and -not$w.ResumeCalled){
    try{$ok=[LocalAI.ProcessBroker.ProcessBrokerNative]::TerminateExactJobAndWait($w.Started.JobHandle,10000);if($ok){[void](Add-BrokerEvent 'SuspendedChildCleanupConfirmed' $w.ProcessExecutionId $w.WorkloadId $w.AttemptId '' $w.PrepareMessageId @{JobActiveProcessCount=0});$w.ChildState='ExitedConfirmed';Update-Terminal $w}else{$w.ChildState='ChildStateUnknown';[void](Add-BrokerEvent 'ChildStateUnknown' $w.ProcessExecutionId $w.WorkloadId $w.AttemptId '' $w.PrepareMessageId @{Reason='Exact suspended-child cleanup unconfirmed'})}}catch{$w.ChildState='ChildStateUnknown'}
   }
  }
  $pipe.Dispose()
 }
}
[void](Add-BrokerEvent 'BrokerInstanceStarted' '' '' '' '' '' @{BrokerInstanceId=$script:Instance;SessionId=$script:SessionId;OwnerSid=$script:OwnerSid;ExecutablePath=$script:Identity.ExecutablePath;ExecutableSha256=$script:Identity.ExecutableSha256;TestHarness=[bool]$TestHarness})
Write-Host ('PROCESSBROKER_READY instance={0} pid={1} session={2}' -f $script:Instance,$PID,$script:SessionId)
while($true){try{Invoke-BrokerConnection}catch{[Console]::Error.WriteLine(('PROCESSBROKER_CONNECTION_REJECTED: '+$_.Exception.Message));Start-Sleep -Milliseconds 50}}
