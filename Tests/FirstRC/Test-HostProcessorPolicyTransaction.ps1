[CmdletBinding()]
param()
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$script:AssertionCount=0
$script:FixtureBootstrapMutex=$null
$script:LocalAIHgcRetainedMutexes=New-Object System.Collections.ArrayList
function Assert-True { param([bool]$Condition,[string]$Message) $script:AssertionCount++; if(-not $Condition){throw ('ASSERTION FAILED: '+$Message)} }
function Assert-Equal { param($Expected,$Actual,[string]$Message) $script:AssertionCount++; if($Expected -ne $Actual){throw ('ASSERTION FAILED: {0}; expected=[{1}] actual=[{2}]' -f $Message,$Expected,$Actual)} }
function Assert-Throws { param([scriptblock]$Action,[string]$Message) $script:AssertionCount++; $didThrow=$false; try{& $Action}catch{$didThrow=$true}; if(-not $didThrow){throw ('ASSERTION FAILED: expected throw: '+$Message)} }

$repoRoot=Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path))
$script:HgcPath=Join-Path $repoRoot 'LocalAI\Launcher\Engine\Coordination\HostGenerationCoordinator.ps1'
$script:ProviderPath=Join-Path $repoRoot 'LocalAI\Launcher\Engine\Coordination\HostProcessorPolicyTransaction.ps1'
foreach($path in @($script:HgcPath,$script:ProviderPath)){
    Assert-True (Test-Path -LiteralPath $path -PathType Leaf) ('Required source missing: '+$path)
    $tokens=$null;$parseErrors=$null
    [void][System.Management.Automation.Language.Parser]::ParseFile($path,[ref]$tokens,[ref]$parseErrors)
    Assert-Equal 0 $parseErrors.Count ('Windows PowerShell 5.1 parser: '+$path)
}
. $script:HgcPath
. $script:ProviderPath
$script:OwnerProcessIdentityCore=(Get-Command Get-LocalAIHgcOwnerProcessIdentity -CommandType Function).ScriptBlock

$script:RestoreCore = (Get-Command Restore-LocalAIHgcProcessorPolicyTransaction -CommandType Function).ScriptBlock
function Restore-LocalAIHgcProcessorPolicyTransaction {
    param([Parameter(Mandatory=$true)]$Active,[Parameter(Mandatory=$true)][string]$ActivePath,[Parameter(Mandatory=$true)][string]$JournalRoot)
    $raw=@(& $script:RestoreCore -Active $Active -ActivePath $ActivePath -JournalRoot $JournalRoot)
    Write-Host ('P6A_RESTORE_CORE_OUTPUT_COUNT: '+$raw.Count)
    for($i=0;$i -lt $raw.Count;$i++){
        $item=$raw[$i]
        $properties=@($item.PSObject.Properties | ForEach-Object Name)
        Write-Host ('P6A_RESTORE_CORE_OUTPUT[{0}]: TYPE={1}; PROPERTIES={2}' -f $i,$item.GetType().FullName,($properties -join ','))
        if($item -is [scriptblock]){Write-Host ('P6A_RESTORE_CORE_SCRIPT: '+$item.ToString())}
    }
    if($raw.Count -ne 1){throw ('Restore core emitted '+$raw.Count+' pipeline objects; expected exactly one durable result.')}
    return $raw[0]
}


function Get-LocalAIHgcEnrollmentTrust { param([string]$WorkspaceRoot) return $script:FixtureContext }
function Get-LocalAIHgcJournalRoot { param([string]$ProvisioningPrincipalSid) return $script:FixtureRoot }
function Open-LocalAIHgcVerifiedMutex { param($EnrollmentContext) return [System.Threading.Mutex]::OpenExisting($script:FixtureMutexName) }
function Read-LocalAIHgcJournal {
    param([string]$JournalRoot)
    if($script:CorruptJournal){throw 'Injected corrupt/unreadable journal.'}
    $active=Get-Content -LiteralPath $script:FixtureActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
    return [pscustomobject]@{RootManifest=$null;Active=$active;ActivePath=$script:FixtureActivePath}
}
function Write-LocalAIHgcAtomicJson {
    param([string]$Path,$Value)
    [void]($script:JournalWriteCount++)
    [void]$script:Trace.Add(('JournalWrite:{0}:{1}' -f $script:JournalWriteCount,[string]$Value.State))
    if($script:FailJournalWriteAt -eq $script:JournalWriteCount){throw 'Injected journal write failure.'}
    if(-not [string]::IsNullOrWhiteSpace([string]$script:FailJournalState) -and [string]$Value.State -eq $script:FailJournalState){throw ('Injected journal-state durability failure: '+$script:FailJournalState)}
    $copy=$Value
    if($script:CorruptJournalWriteAt -eq $script:JournalWriteCount){$copy=$Value.PSObject.Copy();$copy.State='InjectedReadbackCorruption'}
    $json=ConvertTo-LocalAIHgcCanonicalJson -Value $copy
    [System.IO.File]::WriteAllText($Path,[string]$json,[System.Text.UTF8Encoding]::new($false))
}
function Get-LocalAIHgcActiveJournalState {
    param([string]$ActivePath)
    if(-not (Test-Path -LiteralPath $ActivePath -PathType Leaf)){throw 'Injected fixture active journal is missing.'}
    return (Get-Content -LiteralPath $ActivePath -Raw -Encoding UTF8 | ConvertFrom-Json)
}
function Add-LocalAIHgcJournalEvent {
    param([string]$JournalRoot,$Event)
    if($script:FailEventType -and [string]$Event.EventType -eq $script:FailEventType -and -not $script:FailedEventInjected){$script:FailedEventInjected=$true;throw ('Injected event append failure: '+[string]$Event.EventType)}
    $json=ConvertTo-LocalAIHgcCanonicalJson -Value $Event
    $bytes=([System.Text.UTF8Encoding]::new($false)).GetBytes($json+[Environment]::NewLine)
    $stream=$null
    try{$stream=[System.IO.File]::Open($script:FixtureEventPath,[System.IO.FileMode]::Append,[System.IO.FileAccess]::Write,[System.IO.FileShare]::Read);$stream.Write($bytes,0,$bytes.Length);$stream.Flush($true)}
    finally{if($null -ne $stream){$stream.Dispose()}}
}
function Get-TestFilePowerState { return (Get-Content -LiteralPath $script:PowerStateFile -Raw -Encoding UTF8 | ConvertFrom-Json) }
function Save-TestFilePowerState { param($State) [System.IO.File]::WriteAllText($script:PowerStateFile,(ConvertTo-Json -InputObject $State -Depth 5 -Compress),[System.Text.UTF8Encoding]::new($false)) }
function Get-LocalAIHgcPowerActiveScheme {
    [void]$script:Trace.Add('PowerRead:ActiveScheme')
    if(-not [string]::IsNullOrWhiteSpace([string]$script:PowerStateFile)){return [Guid](Get-TestFilePowerState).Scheme}
    return [Guid]$script:FakePower.ActiveScheme
}
function Get-LocalAIHgcPowerIndex {
    param([Guid]$Scheme,[ValidateSet('AC','DC')][string]$Side)
    [void]$script:Trace.Add(('PowerRead:{0}' -f $Side))
    if(-not [string]::IsNullOrWhiteSpace([string]$script:PowerStateFile)){
        $state=Get-TestFilePowerState
        $active=Get-TestActive
        if($script:RestoreReadbackMismatchSide -eq $Side -and [string]$active.State -eq 'BenchmarkRestoreInProgress' -and [string]$active.ProcessorPolicy.$Side.Status -eq 'RestoreIntent'){return [UInt32]$script:RestoreReadbackMismatchValue}
        return [UInt32]$state.$Side
    }
    $key=$Scheme.ToString()
    if(-not $script:FakePower.Values.ContainsKey($key)){throw 'Unknown fake power scheme.'}
    return [UInt32]$script:FakePower.Values[$key][$Side]
}
function Set-LocalAIHgcPowerIndex {
    param([Guid]$Scheme,[ValidateSet('AC','DC')][string]$Side,[ValidateRange(0,100)][UInt32]$Value)
    [void]$script:Trace.Add(('PowerWrite:{0}:{1}' -f $Side,$Value));[void]($script:PowerWriteCount++)
    if($script:FailPowerWriteSide -eq $Side){throw ('Injected '+$Side+' write failure.')}
    $activeBeforeWrite=Get-TestActive
    $isRestoreWrite=([string]$activeBeforeWrite.State -eq 'BenchmarkRestoreInProgress' -and [string]$activeBeforeWrite.ProcessorPolicy.$Side.Status -eq 'RestoreIntent')
    if($isRestoreWrite -and $script:FailRestoreWriteSide -eq $Side){throw ('Injected '+$Side+' restore-write failure.')}
    if(-not [string]::IsNullOrWhiteSpace([string]$script:PowerStateFile)){
        $state=Get-TestFilePowerState
        $actual=$Value
        if($script:ReadbackMismatchSide -eq $Side){$actual=[UInt32]$script:ReadbackMismatchValue}
        $state.$Side=[UInt32]$actual
        $state.WriteCount=[int]$state.WriteCount+1
        Save-TestFilePowerState $state
        return
    }
    $actual=$Value
    if($script:ReadbackMismatchSide -eq $Side){$actual=[UInt32]$script:ReadbackMismatchValue}
    $script:FakePower.Values[$Scheme.ToString()][$Side]=$actual
    if($script:SwitchSchemeAfterWriteSide -eq $Side){$script:FakePower.ActiveScheme=$script:OtherScheme}
}
function Get-LocalAIHgcOwnerProcessIdentity { param([int]$ProcessId) if($script:UseRealOwnerProcessIdentity){return (& $script:OwnerProcessIdentityCore -ProcessId $ProcessId)};return $script:PriorOwnerProcessIdentity }

function New-TestOrigin { param([string]$WorkspaceId='workspace-fixture') return [pscustomobject]@{OriginKind='BenchmarkCampaign';RequestId=([Guid]::NewGuid().ToString('N'));WorkspaceId=$WorkspaceId;CampaignId='campaign-fixture';JobId='job-fixture';AttemptId='attempt-fixture';StageId='stage-fixture'} }
function New-TestFreeActive {
    return [pscustomobject]@{
        SchemaVersion=1;State='Free';HostId=[string]$script:FixtureContext.Identity.HostId
        OwnerSid=[string]$script:FixtureContext.OwnerSid;LeaseMode='None';Origin=$null
        TransactionId='';LeaseId='';OwnerPid=[int]$script:FixtureContext.Identity.ProcessId
        ProcessCreationFileTimeUtc=[Int64]$script:FixtureContext.Identity.ProcessCreationFileTimeUtc
        SessionId=[int]$script:FixtureContext.Identity.SessionId;ManagedThreadId=[int]$script:FixtureContext.Identity.ManagedThreadId
        RequestId='';DispatchId='';DispatchState='NotEntered';HttpGenerationDispatchCount=0
        HttpRequestBytesCommittedCount=0;ProcessStartCount=0;ProcessCreatedCount=0
        ResumeAuthorizationCommitCount=0;BrokerResumeThreadApiEntryCount=0;BrokerResumeThreadApiReturnCount=0
        ProcessResumedCount=0;GenerationCount=0;GenerationPermitIssued=$false;GenerationPermitted=$false
        RecoveryState='Clean';RecoveryAttempts=@();ProcessorPolicy=$null
        UnresolvedBlocker='';FailureReason='';LastEventId='';UpdatedAt='';Outcome='InProgress'
    }
}
function Reset-TestScenario {
    param([UInt32]$OriginalAC=100,[UInt32]$OriginalDC=100)
    if($null -ne $script:FixtureBootstrapMutex){try{$script:FixtureBootstrapMutex.Dispose()}catch{}}
    if($null -ne $script:LocalAIHgcRetainedMutexes){
        foreach($held in @($script:LocalAIHgcRetainedMutexes)){try{$held.ReleaseMutex()}catch{};try{$held.Dispose()}catch{}}
        $script:LocalAIHgcRetainedMutexes=New-Object System.Collections.ArrayList
    }
    $script:LocalAIHgcActiveLeases=@{}
    $script:FixtureRoot=Join-Path $env:TEMP ('LocalAI-P6A-Fixture-'+[Guid]::NewGuid().ToString('N'))
    [void](New-Item -ItemType Directory -Path $script:FixtureRoot -Force)
    $script:FixtureActivePath=Join-Path $script:FixtureRoot 'active.json'
    $script:FixtureEventPath=Join-Path $script:FixtureRoot 'events.jsonl'
    $script:FixtureMutexName='Global\LocalAI.P6A.Test.'+[Guid]::NewGuid().ToString('N')
    $script:FixtureBootstrapMutex=[System.Threading.Mutex]::new($false,$script:FixtureMutexName)
    $script:CurrentSid=[System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $p=Get-Process -Id $PID
    try{$creation=[Int64]$p.StartTime.ToUniversalTime().ToFileTimeUtc()}finally{$p.Dispose()}
    $script:FixtureContext=[pscustomobject]@{OwnerSid=$script:CurrentSid;ProvisioningPrincipalSid='S-1-5-18';Identity=[pscustomobject]@{HostId=[Guid]::NewGuid().ToString('N');OwnerSid=$script:CurrentSid;ProcessId=$PID;ProcessCreationFileTimeUtc=$creation;SessionId=[System.Diagnostics.Process]::GetCurrentProcess().SessionId;ManagedThreadId=[System.Threading.Thread]::CurrentThread.ManagedThreadId}}
    $script:OriginalScheme=[Guid]::NewGuid();$script:OtherScheme=[Guid]::NewGuid()
    $script:FakePower=[pscustomobject]@{ActiveScheme=$script:OriginalScheme;Values=@{}}
    $script:FakePower.Values[$script:OriginalScheme.ToString()]=@{AC=$OriginalAC;DC=$OriginalDC}
    $script:FakePower.Values[$script:OtherScheme.ToString()]=@{AC=[UInt32]60;DC=[UInt32]70}
    $script:Trace=New-Object System.Collections.ArrayList
    $script:JournalWriteCount=0;$script:PowerWriteCount=0
    $script:FailJournalWriteAt=0;$script:CorruptJournalWriteAt=0;$script:FailEventType='';$script:FailedEventInjected=$false
    $script:CorruptJournal=$false;$script:FailPowerWriteSide='';$script:FailRestoreWriteSide='';$script:ReadbackMismatchSide='';$script:ReadbackMismatchValue=75;$script:RestoreReadbackMismatchSide='';$script:RestoreReadbackMismatchValue=74;$script:FailJournalState='';$script:PowerStateFile='';$script:UseRealOwnerProcessIdentity=$false;$script:SwitchSchemeAfterWriteSide=''
    $script:PriorOwnerProcessIdentity=[pscustomobject]@{QuerySucceeded=$true;Exists=$true;ProcessId=$PID;ProcessCreationFileTimeUtc=$creation;OwnerSid=$script:CurrentSid}
    $seed=New-TestFreeActive
    [System.IO.File]::WriteAllText($script:FixtureActivePath,(ConvertTo-LocalAIHgcCanonicalJson -Value $seed),[System.Text.UTF8Encoding]::new($false))
}
function Invoke-TestBenchmarkBegin { param([string]$WorkspaceRoot='C:\LocalAI-Test-A'); return Begin-LocalAIBenchmarkSession -WorkspaceRoot $WorkspaceRoot -Origin (New-TestOrigin -WorkspaceId $WorkspaceRoot) -MaximumPerformancePercent 80 -FrozenPolicyHash ('b'*64) -FrozenPlanHash ('a'*64) }
function Get-TestActive { return (Get-Content -LiteralPath $script:FixtureActivePath -Raw -Encoding UTF8 | ConvertFrom-Json) }
function Get-TestPowerValue { param([string]$Side,[Guid]$Scheme=$script:OriginalScheme); if(-not [string]::IsNullOrWhiteSpace([string]$script:PowerStateFile)){return [UInt32](Get-TestFilePowerState).$Side};return [UInt32]$script:FakePower.Values[$Scheme.ToString()][$Side] }

function Test-MutexSecurityReadback {
    $mutexName='Global\LocalAI.P6A.SecurityFixture.'+[Guid]::NewGuid().ToString('N')
    $ownerSid='S-1-5-19'
    $provisioningSid=$script:CurrentSid
    $security=[System.Security.AccessControl.MutexSecurity]::new()
    $security.SetAccessRuleProtection($true,$false)
    $security.SetOwner([System.Security.Principal.SecurityIdentifier]$provisioningSid)
    $security.AddAccessRule([System.Security.AccessControl.MutexAccessRule]::new(
        [System.Security.Principal.SecurityIdentifier]$ownerSid,
        [System.Security.AccessControl.MutexRights]1179649,
        [System.Security.AccessControl.AccessControlType]::Allow))
    $security.AddAccessRule([System.Security.AccessControl.MutexAccessRule]::new(
        [System.Security.Principal.SecurityIdentifier]'S-1-5-18',
        [System.Security.AccessControl.MutexRights]2031617,
        [System.Security.AccessControl.AccessControlType]::Allow))
    $security.AddAccessRule([System.Security.AccessControl.MutexAccessRule]::new(
        [System.Security.Principal.SecurityIdentifier]$provisioningSid,
        [System.Security.AccessControl.MutexRights]1966081,
        [System.Security.AccessControl.AccessControlType]::Allow))
    $created=$false
    $mutex=$null
    try {
        $mutex=[System.Threading.Mutex]::new($false,$mutexName,[ref]$created,$security)
        Assert-True $created 'disposable protected global mutex is newly created'
        Assert-Equal $true (Test-LocalAIHgcMutexSecurity -Mutex $mutex -OwnerSid $ownerSid -ProvisioningPrincipalSid $provisioningSid) 'real Mutex.GetAccessControl owner and exact DACL readback passes'
        $bad=$mutex.GetAccessControl()
        $bad.AddAccessRule([System.Security.AccessControl.MutexAccessRule]::new(
            [System.Security.Principal.SecurityIdentifier]'S-1-1-0',
            [System.Security.AccessControl.MutexRights]1,
            [System.Security.AccessControl.AccessControlType]::Allow))
        $mutex.SetAccessControl($bad)
        Assert-Throws { Test-LocalAIHgcMutexSecurity -Mutex $mutex -OwnerSid $ownerSid -ProvisioningPrincipalSid $provisioningSid } 'an extra unapproved ACE fails exact DACL verification'
    } finally {
        if($null -ne $mutex){$mutex.Dispose()}
    }
}

function Test-ChildMutexBusy {
    param([string]$WorkspaceRoot)
    $childPath=Join-Path $script:FixtureRoot 'child-contention.ps1'
    $child=@'
param([string]$HgcPath,[string]$JournalRoot,[string]$MutexName,[string]$WorkspaceRoot)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
. $HgcPath
$script:LocalAIHgcMutexName=$MutexName
function Get-LocalAIHgcEnrollmentTrust {
    param([string]$WorkspaceRoot)
    $sid=[System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $process=Get-Process -Id $PID
    try{$creation=[Int64]$process.StartTime.ToUniversalTime().ToFileTimeUtc()}finally{$process.Dispose()}
    return [pscustomobject]@{
        OwnerSid=$sid;ProvisioningPrincipalSid='S-1-5-18'
        Identity=[pscustomobject]@{
            HostId='fixture-host';OwnerSid=$sid;ProcessId=$PID;ProcessCreationFileTimeUtc=$creation
            SessionId=[System.Diagnostics.Process]::GetCurrentProcess().SessionId
            ManagedThreadId=[System.Threading.Thread]::CurrentThread.ManagedThreadId
        }
    }
}
function Get-LocalAIHgcJournalRoot { param([string]$ProvisioningPrincipalSid) return $JournalRoot }
function Open-LocalAIHgcVerifiedMutex { param($EnrollmentContext) return [System.Threading.Mutex]::OpenExisting($script:LocalAIHgcMutexName) }
$origin=[pscustomobject]@{
    OriginKind='BenchmarkCampaign';RequestId='child-request';WorkspaceId=$WorkspaceRoot
    CampaignId='child-campaign';JobId='child-job';AttemptId='child-attempt';StageId='child-stage'
}
$begin=Begin-LocalAIBenchmarkSession -WorkspaceRoot $WorkspaceRoot -Origin $origin -MaximumPerformancePercent 80 -FrozenPolicyHash ('b'*64) -FrozenPlanHash ('a'*64)
Write-Output ('STATUS:'+[string]$begin.Status)
if([string]$begin.Status -ne 'Busy'){exit 7}
'@
    Set-Content -LiteralPath $childPath -Value $child -Encoding UTF8
    $exe=Join-Path $PSHOME 'powershell.exe'
    $output=& $exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File $childPath -HgcPath $script:HgcPath -JournalRoot $script:FixtureRoot -MutexName $script:FixtureMutexName -WorkspaceRoot $WorkspaceRoot 2>&1
    Assert-Equal 0 $LASTEXITCODE 'separate-process HGC benchmark admission child exit'
    Assert-True ((@($output)-join [Environment]::NewLine).Contains('STATUS:Busy')) ('HGC fails fast across a different workspace and process on the same Global mutex: '+$WorkspaceRoot)
}


function Test-ActualOwnerProcessIdentity {
    $exe=Join-Path $PSHOME 'powershell.exe'
    $child=Start-Process -FilePath $exe -ArgumentList '-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command "Start-Sleep -Seconds 60"' -PassThru -WindowStyle Hidden
    try {
        $observed=Get-Process -Id $child.Id -ErrorAction Stop
        try { $expectedCreation=[Int64]$observed.StartTime.ToUniversalTime().ToFileTimeUtc() } finally { $observed.Dispose() }
        $identity=& $script:OwnerProcessIdentityCore -ProcessId ([int]$child.Id)
        Assert-True ([bool]$identity.QuerySucceeded) 'production owner-process identity query completes for a disposable live child'
        Assert-True ([bool]$identity.Exists) 'production owner-process identity reports the child exists'
        Assert-Equal ([int]$child.Id) ([int]$identity.ProcessId) 'production owner-process identity returns exact PID'
        Assert-Equal $expectedCreation ([Int64]$identity.ProcessCreationFileTimeUtc) 'production owner-process identity returns exact creation FILETIME'
        Assert-Equal $script:CurrentSid ([string]$identity.OwnerSid) 'production owner-process identity returns actual child OwnerSid'
        Write-Host ('P6A_REAL_OWNER_PROCESS_IDENTITY: PID='+$identity.ProcessId+' creationFileTimeUtc='+$identity.ProcessCreationFileTimeUtc+' OwnerSid='+$identity.OwnerSid)
    }
    finally {
        try { Stop-Process -Id $child.Id -Force -ErrorAction SilentlyContinue } catch { }
        try { $child.WaitForExit() } catch { }
        try { $child.Dispose() } catch { }
    }
}

function Invoke-TestProcessInterruption {
    param([ValidateSet('Apply','Restore')][string]$Mode)
    $childPath=Join-Path $script:FixtureRoot 'p6a-crash-child.ps1'
    $markerPath=Join-Path $script:FixtureRoot 'crash.marker'
    $childText=@'
param([string]$HgcPath,[string]$FixtureRoot,[string]$MutexName,[string]$PowerPath,[string]$MarkerPath,[string]$Mode)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
. $HgcPath
$providerPath=Join-Path (Split-Path -Parent $HgcPath) 'HostProcessorPolicyTransaction.ps1'
. $providerPath
$script:LocalAIHgcMutexName=$MutexName
$script:ChildActivePath=Join-Path $FixtureRoot 'active.json'
$script:ChildEventPath=Join-Path $FixtureRoot 'events.jsonl'
function Get-LocalAIHgcEnrollmentTrust {
    param([string]$WorkspaceRoot)
    $sid=[System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $process=Get-Process -Id $PID -ErrorAction Stop
    try { $creation=[Int64]$process.StartTime.ToUniversalTime().ToFileTimeUtc() } finally { $process.Dispose() }
    $active=Get-Content -LiteralPath $script:ChildActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
    return [pscustomobject]@{
        OwnerSid=$sid;ProvisioningPrincipalSid='S-1-5-18'
        Identity=[pscustomobject]@{
            HostId=[string]$active.HostId;OwnerSid=$sid;ProcessId=$PID;ProcessCreationFileTimeUtc=$creation
            SessionId=[System.Diagnostics.Process]::GetCurrentProcess().SessionId
            ManagedThreadId=[System.Threading.Thread]::CurrentThread.ManagedThreadId
        }
    }
}
function Get-LocalAIHgcJournalRoot { param([string]$ProvisioningPrincipalSid) return $FixtureRoot }
function Open-LocalAIHgcVerifiedMutex { param($EnrollmentContext) return [System.Threading.Mutex]::OpenExisting($script:LocalAIHgcMutexName) }
function Read-LocalAIHgcJournal {
    param([string]$JournalRoot)
    $active=Get-Content -LiteralPath $script:ChildActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
    return [pscustomobject]@{RootManifest=$null;Active=$active;ActivePath=$script:ChildActivePath}
}
function Write-LocalAIHgcAtomicJson {
    param([string]$Path,$Value)
    $json=ConvertTo-LocalAIHgcCanonicalJson -Value $Value
    [System.IO.File]::WriteAllText($Path,[string]$json,[System.Text.UTF8Encoding]::new($false))
}
function Add-LocalAIHgcJournalEvent {
    param([string]$JournalRoot,$Event)
    $json=ConvertTo-LocalAIHgcCanonicalJson -Value $Event
    $bytes=([System.Text.UTF8Encoding]::new($false)).GetBytes($json+[Environment]::NewLine)
    $stream=[System.IO.File]::Open($script:ChildEventPath,[System.IO.FileMode]::Append,[System.IO.FileAccess]::Write,[System.IO.FileShare]::Read)
    try { $stream.Write($bytes,0,$bytes.Length);$stream.Flush($true) } finally { $stream.Dispose() }
}
function Get-ChildPowerState { return (Get-Content -LiteralPath $PowerPath -Raw -Encoding UTF8 | ConvertFrom-Json) }
function Save-ChildPowerState { param($State) [System.IO.File]::WriteAllText($PowerPath,(ConvertTo-Json -InputObject $State -Depth 5 -Compress),[System.Text.UTF8Encoding]::new($false)) }
function Get-LocalAIHgcPowerActiveScheme { return [Guid](Get-ChildPowerState).Scheme }
function Get-LocalAIHgcPowerIndex { param([Guid]$Scheme,[ValidateSet('AC','DC')][string]$Side) $state=Get-ChildPowerState;return [UInt32]$state.$Side }
function Set-LocalAIHgcPowerIndex {
    param([Guid]$Scheme,[ValidateSet('AC','DC')][string]$Side,[ValidateRange(0,100)][UInt32]$Value)
    $state=Get-ChildPowerState
    $state.$Side=[UInt32]$Value
    $state.WriteCount=[int]$state.WriteCount+1
    Save-ChildPowerState $state
    $active=Get-Content -LiteralPath $script:ChildActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($Mode -eq 'Apply' -and $Side -eq 'AC' -and [string]$active.ProcessorPolicy.AC.Status -eq 'ApplyIntent') {
        [System.IO.File]::WriteAllText($MarkerPath,'Apply',[System.Text.Encoding]::UTF8)
        [System.Environment]::Exit(73)
    }
    if ($Mode -eq 'Restore' -and [string]$active.State -eq 'BenchmarkRestoreInProgress' -and [string]$active.ProcessorPolicy.$Side.Status -eq 'RestoreIntent') {
        [System.IO.File]::WriteAllText($MarkerPath,('Restore:'+ $Side),[System.Text.Encoding]::UTF8)
        [System.Environment]::Exit(74)
    }
}
$origin=[pscustomobject]@{
    OriginKind='BenchmarkCampaign';RequestId=([Guid]::NewGuid().ToString('N'))
    WorkspaceId='C:\P6A-Crash-Child';CampaignId='crash-fixture';JobId='crash-job'
    AttemptId='crash-attempt';StageId='crash-stage'
}
$begin=Begin-LocalAIBenchmarkSession -WorkspaceRoot 'C:\P6A-Crash-Child' -Origin $origin -MaximumPerformancePercent 80 -FrozenPolicyHash ('b'*64) -FrozenPlanHash ('a'*64)
if ([string]$begin.Status -ne 'Admitted') { [Console]::Error.WriteLine('Unexpected child admission: '+[string]$begin.Status+' '+[string]$begin.Reason);[System.Environment]::Exit(91) }
if ($Mode -eq 'Restore') { $null=Complete-LocalAIBenchmarkSession -Lease $begin.Lease -Outcome NoInferenceCompleted }
[System.Environment]::Exit(92)
'@
    [System.IO.File]::WriteAllText($childPath,$childText,[System.Text.UTF8Encoding]::new($false))
    $arguments='-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "'+$childPath+'" -HgcPath "'+$script:HgcPath+'" -FixtureRoot "'+$script:FixtureRoot+'" -MutexName "'+$script:FixtureMutexName+'" -PowerPath "'+$script:PowerStateFile+'" -MarkerPath "'+$markerPath+'" -Mode '+$Mode
    $exe=Join-Path $PSHOME 'powershell.exe'
    $process=Start-Process -FilePath $exe -ArgumentList $arguments -PassThru -WindowStyle Hidden
    try { $process.WaitForExit();$exitCode=[int]$process.ExitCode } finally { $process.Dispose() }
    Assert-True (Test-Path -LiteralPath $markerPath -PathType Leaf) ('file-backed fake power API reached the '+$Mode+' interruption boundary')
    Assert-Equal $(if($Mode -eq 'Apply'){73}else{74}) $exitCode ('owning PowerShell process terminated inside the fake '+$Mode+' API call')
    return (Get-Content -LiteralPath $markerPath -Raw)
}

# 1. Apply/readback ordering, min(original, ceiling), held mutex and P6-B generation gate.
Reset-TestScenario 55 100
$r=Invoke-TestBenchmarkBegin
Write-Host ('P6A_BEGIN_DIAGNOSTIC: status='+[string]$r.Status+' reason='+[string]$r.Reason)
Assert-Equal 'Admitted' $r.Status 'policy-only BenchmarkSession admission'
Assert-Equal $false $r.Lease.GenerationPermitted 'P6-A lease cannot permit generation'
Assert-Equal $true $r.Lease.P6BRequired 'P6-B remains mandatory'
$active=Get-TestActive
Assert-Equal $false $active.GenerationPermitIssued 'journal does not issue a generation permit'
Assert-Equal $false $active.GenerationPermitted 'journal explicitly denies generation'
Assert-Equal ([UInt32]55) (Get-TestPowerValue 'AC') 'stricter original AC is preserved'
Assert-Equal ([UInt32]80) (Get-TestPowerValue 'DC') 'DC applies the requested ceiling'
$firstWrite=-1;$firstJournal=-1
for($i=0;$i -lt $script:Trace.Count;$i++){
    if($firstWrite -lt 0 -and [string]$script:Trace[$i] -like 'PowerWrite:*'){$firstWrite=$i}
    if($firstJournal -lt 0 -and [string]$script:Trace[$i] -like 'JournalWrite:*'){$firstJournal=$i}
}
Assert-True ($firstJournal -ge 0 -and $firstWrite -gt $firstJournal) 'Prepared journal readback precedes first power write'
Assert-Throws { Assert-LocalAIHgcBenchmarkLeaseOwnerThread -Lease $r.Lease } 'benchmark generation is denied while P6-B is absent'
Test-MutexSecurityReadback
Test-ChildMutexBusy -WorkspaceRoot 'D:\SecondLocalAIRoot'
$complete=Complete-LocalAIBenchmarkSession -Lease $r.Lease -Outcome NoInferenceCompleted
Assert-Equal 'RestoredVerified' $complete.Status 'policy-only completion restores both sides'
Assert-Equal ([UInt32]55) (Get-TestPowerValue 'AC') 'AC remains at original stricter value'
Assert-Equal ([UInt32]100) (Get-TestPowerValue 'DC') 'DC is restored to original'
Assert-Equal 'RestoredVerified' (Get-TestActive).State 'terminal restored state follows terminal event'

# 2. Ordinary interactive admission does not read/write processor policy.
Reset-TestScenario 70 65
$interactiveOrigin=[pscustomobject]@{OriginKind='InteractiveRequest';RequestId='interactive-request';WorkspaceId='C:\LocalAI-Test';ConversationId='conversation';TurnId='turn'}
$interactive=Acquire-LocalAIInteractiveGenerationLease -WorkspaceRoot 'C:\LocalAI-Test' -Origin $interactiveOrigin -PayloadSha256 ('c'*64)
Assert-Equal 'Admitted' $interactive.Status 'interactive lease is admitted'
Assert-Equal 0 (@($script:Trace|Where-Object {$_ -match '^Power(Read|Write):'})).Count 'interactive lease does zero processor API reads/writes'
[void](Complete-LocalAIInteractiveGenerationLease -Lease $interactive.Lease -Outcome RejectedBeforeDispatch -ErrorSummary 'fixture pre-dispatch rejection')
Assert-Equal 'Free' (Get-TestActive).State 'interactive pre-dispatch rejection records Free'

# 3. DC write failure rolls back the already-verified AC write, with zero inference.
Reset-TestScenario 100 100
$script:FailPowerWriteSide='DC'
$r=Invoke-TestBenchmarkBegin
Assert-Equal 'Blocked' $r.Status 'DC write failure blocks admission after rollback'
Assert-Equal ([UInt32]100) (Get-TestPowerValue 'AC') 'AC is rolled back after DC failure'
Assert-Equal ([UInt32]100) (Get-TestPowerValue 'DC') 'failed DC write leaves original intact'
Assert-Equal 'RestoredVerified' (Get-TestActive).State 'failed apply has durable terminal rollback state'

# 4. AC conflict does not suppress DC restore; DC conflict does not suppress AC restore.
Reset-TestScenario 100 100
$r=Invoke-TestBenchmarkBegin
$script:FakePower.Values[$script:OriginalScheme.ToString()].AC=[UInt32]77
$complete=Complete-LocalAIBenchmarkSession -Lease $r.Lease -Outcome NoInferenceCompleted
Assert-Equal 'BlockedUnresolved' $complete.Status 'AC conflict leaves blocker'
Assert-Equal ([UInt32]77) (Get-TestPowerValue 'AC') 'external AC value is preserved'
Assert-Equal ([UInt32]100) (Get-TestPowerValue 'DC') 'DC restores despite AC conflict'

Reset-TestScenario 100 100
$r=Invoke-TestBenchmarkBegin
$script:FakePower.Values[$script:OriginalScheme.ToString()].DC=[UInt32]68
$complete=Complete-LocalAIBenchmarkSession -Lease $r.Lease -Outcome NoInferenceCompleted
Assert-Equal 'BlockedUnresolved' $complete.Status 'DC conflict leaves blocker'
Assert-Equal ([UInt32]100) (Get-TestPowerValue 'AC') 'AC restores despite DC conflict'
Assert-Equal ([UInt32]68) (Get-TestPowerValue 'DC') 'external DC value is preserved'

# 5. Applied readback mismatch blocks without overwrite/retry.
Reset-TestScenario 100 100
$script:ReadbackMismatchSide='AC';$script:ReadbackMismatchValue=[UInt32]74
$r=Invoke-TestBenchmarkBegin
Assert-Equal 'BlockedUnresolved' $r.Status 'AC readback mismatch blocks admission'
Assert-Equal ([UInt32]74) (Get-TestPowerValue 'AC') 'unowned AC readback is preserved'
Assert-Equal 0 (Get-TestActive).GenerationCount 'Phase A records no generations'

# 6. Active-scheme change is never undone.
Reset-TestScenario 100 100
$r=Invoke-TestBenchmarkBegin
$script:FakePower.ActiveScheme=$script:OtherScheme
$complete=Complete-LocalAIBenchmarkSession -Lease $r.Lease -Outcome NoInferenceCompleted
Assert-Equal 'RestoredVerified' $complete.Status 'recorded original scheme is restored directly'
Assert-Equal $script:OtherScheme $script:FakePower.ActiveScheme 'active scheme remains the selected user scheme'
Assert-Equal ([UInt32]100) (Get-TestPowerValue 'AC' $script:OriginalScheme) 'AC restores to recorded scheme GUID'
Assert-Equal ([UInt32]100) (Get-TestPowerValue 'DC' $script:OriginalScheme) 'DC restores to recorded scheme GUID'

# 7. Corrupt journal and journal write/readback failures block before setting writes.
Reset-TestScenario 100 100
$script:CorruptJournal=$true
$r=Invoke-TestBenchmarkBegin
Assert-Equal 'CoordinatorUnavailable' $r.Status 'corrupt journal blocks admission'
Assert-Equal 0 (@($script:Trace|Where-Object {$_ -match '^Power(Read|Write):'})).Count 'corrupt journal causes zero power API calls'

Reset-TestScenario 100 100
$script:FailJournalWriteAt=1
$r=Invoke-TestBenchmarkBegin
Assert-True ($r.Status -in @('Blocked','BlockedUnresolved')) 'journal write failure blocks admission'
Assert-Equal 0 $script:PowerWriteCount 'journal write failure permits zero processor writes'

Reset-TestScenario 100 100
$script:CorruptJournalWriteAt=1
$r=Invoke-TestBenchmarkBegin
Assert-True ($r.Status -in @('Blocked','BlockedUnresolved')) 'journal readback mismatch blocks admission'
Assert-Equal 0 $script:PowerWriteCount 'journal readback mismatch permits zero processor writes'

# 8. Terminal event append failure cannot expose a false RestoredVerified state.
Reset-TestScenario 100 100
$r=Invoke-TestBenchmarkBegin
$script:FailEventType='BenchmarkSessionFinalized'
$complete=Complete-LocalAIBenchmarkSession -Lease $r.Lease -Outcome NoInferenceCompleted
Assert-Equal 'BlockedUnresolved' $complete.Status 'terminal event failure creates durable blocker'
Assert-Equal 'BlockedUnresolved' (Get-TestActive).State 'terminal event failure cannot leave RestoredVerified'
Assert-Equal ([UInt32]100) (Get-TestPowerValue 'AC') 'AC restored before final event failure'
Assert-Equal ([UInt32]100) (Get-TestPowerValue 'DC') 'DC restored before final event failure'

# 9. Same-SID abandoned recovery requires prior PID/creation reconciliation.
Reset-TestScenario 100 100
$old=Get-TestActive
$old.State='BenchmarkPolicyHeld';$old.LeaseMode='BenchmarkSession';$old.TransactionId='original-transaction';$old.LeaseId='original-lease'
$old.OwnerPid=424242;$old.ProcessCreationFileTimeUtc=[Int64]1234567890;$old.RecoveryAttempts=@()
$old.HttpGenerationDispatchCount=0;$old.HttpRequestBytesCommittedCount=0;$old.ProcessStartCount=0;$old.ProcessCreatedCount=0
$old.ResumeAuthorizationCommitCount=0;$old.BrokerResumeThreadApiEntryCount=0;$old.BrokerResumeThreadApiReturnCount=0;$old.ProcessResumedCount=0;$old.GenerationCount=0;$old.DispatchId=''
$old.ProcessorPolicy=New-LocalAIHgcProcessorPolicyRecord -Scheme $script:OriginalScheme -OriginalAC 100 -OriginalDC 100 -MaximumPerformancePercent 80
foreach($side in @('AC','DC')){$old.ProcessorPolicy.$side.ApplyWriteAttempted=$true;$old.ProcessorPolicy.$side.Status='AppliedVerified'}
[System.IO.File]::WriteAllText($script:FixtureActivePath,(ConvertTo-LocalAIHgcCanonicalJson -Value $old),[System.Text.UTF8Encoding]::new($false))
$script:FakePower.Values[$script:OriginalScheme.ToString()].AC=[UInt32]80
$script:FakePower.Values[$script:OriginalScheme.ToString()].DC=[UInt32]80
$script:PriorOwnerProcessIdentity=[pscustomobject]@{QuerySucceeded=$true;Exists=$false;ProcessId=424242}
$recovery=Recover-LocalAIHgcAbandonedBenchmarkTransaction -Active $old -ActivePath $script:FixtureActivePath -JournalRoot $script:FixtureRoot -CurrentOwnerSid $script:CurrentSid -AbandonedMutexObserved $true
Assert-Equal $true $recovery.Recovered 'same-SID recovery after previous owner exits'
$recovered=Get-TestActive
Assert-Equal 'original-transaction' $recovered.TransactionId 'recovery preserves transaction identity'
Assert-Equal 'RestoredVerified' $recovered.State 'recovery terminal state follows event'
Assert-Equal ([UInt32]100) (Get-TestPowerValue 'AC') 'recovery restores AC'
Assert-Equal ([UInt32]100) (Get-TestPowerValue 'DC') 'recovery restores DC'
Assert-True ((Get-Content -LiteralPath $script:FixtureEventPath -Raw).Contains('BenchmarkPolicyTransactionRecovered')) 'recovery event is recorded'
$foreign=Test-LocalAIHgcBenchmarkRecoveryEligibility -Active $recovered -CurrentOwnerSid 'S-1-5-21-foreign'
Assert-Equal $false $foreign.Eligible 'foreign SID cannot recover owner transaction'

$live=$recovered.PSObject.Copy()
$live.State='BlockedUnresolved';$live.LeaseMode='BenchmarkSession';$live.OwnerSid=$script:CurrentSid
$live.TransactionId='live-prior-transaction';$live.LeaseId='live-prior-lease';$live.OwnerPid=424243
$live.ProcessCreationFileTimeUtc=[Int64]1234567891;$live.DispatchId='';$live.RecoveryAttempts=@()
$live.HttpGenerationDispatchCount=0;$live.HttpRequestBytesCommittedCount=0;$live.ProcessStartCount=0;$live.ProcessCreatedCount=0
$live.ResumeAuthorizationCommitCount=0;$live.BrokerResumeThreadApiEntryCount=0;$live.BrokerResumeThreadApiReturnCount=0;$live.ProcessResumedCount=0;$live.GenerationCount=0
$live.ProcessorPolicy=New-LocalAIHgcProcessorPolicyRecord -Scheme $script:OriginalScheme -OriginalAC 100 -OriginalDC 100 -MaximumPerformancePercent 80
foreach($side in @('AC','DC')){
    $live.ProcessorPolicy.$side.ApplyWriteAttempted=$true
    $live.ProcessorPolicy.$side.Status='AppliedVerified'
    $live.ProcessorPolicy.$side.AppliedReadbackValue=[UInt32]80
}
$script:PriorOwnerProcessIdentity=[pscustomobject]@{QuerySucceeded=$true;Exists=$true;ProcessId=424243;ProcessCreationFileTimeUtc=[Int64]1234567891;OwnerSid=$script:CurrentSid}
$traceBefore=$script:Trace.Count
$liveRecovery=Recover-LocalAIHgcAbandonedBenchmarkTransaction -Active $live -ActivePath $script:FixtureActivePath -JournalRoot $script:FixtureRoot -CurrentOwnerSid $script:CurrentSid
Assert-Equal $false $liveRecovery.Recovered 'live exact prior owner cannot be adopted'
Assert-Equal $traceBefore $script:Trace.Count 'live exact owner blocks before power API access'

$reused=$live.PSObject.Copy()
$reused.TransactionId='pid-reused-transaction';$reused.LeaseId='pid-reused-lease';$reused.RecoveryAttempts=@()
$script:PriorOwnerProcessIdentity=[pscustomobject]@{QuerySucceeded=$true;Exists=$true;ProcessId=424243;ProcessCreationFileTimeUtc=[Int64]1234569999;OwnerSid='S-1-5-18'}
$script:FakePower.Values[$script:OriginalScheme.ToString()].AC=[UInt32]80
$script:FakePower.Values[$script:OriginalScheme.ToString()].DC=[UInt32]80
$reuseRecovery=Recover-LocalAIHgcAbandonedBenchmarkTransaction -Active $reused -ActivePath $script:FixtureActivePath -JournalRoot $script:FixtureRoot -CurrentOwnerSid $script:CurrentSid
Assert-Equal $true $reuseRecovery.Recovered 'PID reuse is distinguished by process creation identity'


# R1: validate the production owner-process identity helper against a real child.
Test-ActualOwnerProcessIdentity

# R3: reproduce process death after the file-backed fake API changes AC but
# before the transaction provider receives a return from that API call.
Reset-TestScenario 100 100
$script:PowerStateFile=Join-Path $script:FixtureRoot 'file-power-state.json'
[System.IO.File]::WriteAllText($script:PowerStateFile,(ConvertTo-Json -InputObject ([pscustomobject]@{Scheme=$script:OriginalScheme.ToString();AC=[UInt32]100;DC=[UInt32]100;WriteCount=0}) -Compress),[System.Text.UTF8Encoding]::new($false))
$script:UseRealOwnerProcessIdentity=$true
$null=Invoke-TestProcessInterruption -Mode Apply
$crashedActive=Get-TestActive
Assert-Equal 'ApplyIntent' $crashedActive.ProcessorPolicy.AC.Status 'crash leaves durable AC ApplyIntent'
Assert-Equal $false $crashedActive.ProcessorPolicy.AC.ApplyWriteAttempted 'ApplyWriteAttempted is not falsely claimed durable before native return'
Assert-Equal ([UInt32]80) (Get-TestPowerValue 'AC') 'file-backed fake API applied AC before child process exit'
Assert-Equal ([UInt32]100) (Get-TestPowerValue 'DC') 'DC remains at baseline after AC-boundary process exit'
$powerWritesAtCrash=[int](Get-TestFilePowerState).WriteCount
Assert-Equal 1 $powerWritesAtCrash 'apply crash fixture records exactly one completed fake API write'
$blockedRootOne=Invoke-TestBenchmarkBegin -WorkspaceRoot 'D:\P6A-Crash-Recovery-Root-One'
Assert-Equal 'BlockedUnresolved' $blockedRootOne.Status 'ambiguous apply recovery fails closed at a different workspace root'
$blockedAfterApply=Get-TestActive
Assert-Equal 'BlockedUnresolved' $blockedAfterApply.State 'ambiguous apply recovery leaves a durable host-wide blocker'
Assert-Equal 'ExternalConflict' $blockedAfterApply.ProcessorPolicy.AC.Status 'unproven applied value is preserved as an external conflict'
Assert-Equal ([UInt32]80) (Get-TestPowerValue 'AC') 'ambiguous AC value is preserved without speculative restore'
Assert-Equal $powerWritesAtCrash ([int](Get-TestFilePowerState).WriteCount) 'ambiguous recovery makes no fake power writes'
$blockedRootTwo=Invoke-TestBenchmarkBegin -WorkspaceRoot 'E:\P6A-Crash-Recovery-Root-Two'
Assert-Equal 'BlockedUnresolved' $blockedRootTwo.Status 'same machine-wide blocker denies a second workspace root'
Assert-Equal $powerWritesAtCrash ([int](Get-TestFilePowerState).WriteCount) 'second-root denial performs no processor-setting write'

# An interrupted restore is reconciled only because ApplyWriteAttempted was
# durable and the observed AC value is exactly its recorded original value.
Reset-TestScenario 100 100
$script:PowerStateFile=Join-Path $script:FixtureRoot 'file-power-state.json'
[System.IO.File]::WriteAllText($script:PowerStateFile,(ConvertTo-Json -InputObject ([pscustomobject]@{Scheme=$script:OriginalScheme.ToString();AC=[UInt32]100;DC=[UInt32]100;WriteCount=0}) -Compress),[System.Text.UTF8Encoding]::new($false))
$script:UseRealOwnerProcessIdentity=$true
$null=Invoke-TestProcessInterruption -Mode Restore
$restoreCrashActive=Get-TestActive
Assert-Equal 'RestoreIntent' $restoreCrashActive.ProcessorPolicy.AC.Status 'restore crash leaves durable AC RestoreIntent'
Assert-Equal $true $restoreCrashActive.ProcessorPolicy.AC.ApplyWriteAttempted 'prior apply attempt is durably evidenced before restore interruption'
Assert-Equal ([UInt32]100) (Get-TestPowerValue 'AC') 'restore fake API changed AC to original before child exit'
Assert-Equal ([UInt32]80) (Get-TestPowerValue 'DC') 'DC remains applied at restore interruption boundary'
$afterRestoreCrash=Invoke-TestBenchmarkBegin -WorkspaceRoot 'D:\P6A-Restore-Recovery-Root'
Assert-Equal 'Admitted' $afterRestoreCrash.Status 'same-owner recovery completes interrupted restoration before a new policy lease'
Assert-True ((Get-Content -LiteralPath $script:FixtureEventPath -Raw).Contains('BenchmarkPolicyTransactionRecovered')) 'interrupted restore recovery appends its recovery event'
Assert-Equal ([UInt32]80) (Get-TestPowerValue 'AC') 'new policy applies only after interrupted restoration is reconciled'
$restoreCrashComplete=Complete-LocalAIBenchmarkSession -Lease $afterRestoreCrash.Lease -Outcome NoInferenceCompleted
Assert-Equal 'RestoredVerified' $restoreCrashComplete.Status 'post-recovery policy lease completes normally'

# OutcomeUnknown is a durable hold: no restore writes and no other workspace
# may take a new lease while the unresolved active record remains.
Reset-TestScenario 100 100
$r=Invoke-TestBenchmarkBegin
$writesBeforeUnknown=$script:PowerWriteCount
$unknown=Complete-LocalAIBenchmarkSession -Lease $r.Lease -Outcome OutcomeUnknown -ErrorSummary 'Injected ambiguous completion.'
Assert-Equal 'BlockedUnresolved' $unknown.Status 'OutcomeUnknown completion remains blocked'
$unknownActive=Get-TestActive
Assert-Equal 'OutcomeUnknown' $unknownActive.Outcome 'OutcomeUnknown is durable in the active journal'
Assert-Equal 'HeldForReconciliation' $unknownActive.ProcessorPolicy.Status 'OutcomeUnknown holds the processor policy'
Assert-True (-not [string]::IsNullOrWhiteSpace([string]$unknownActive.ProcessorPolicy.RestoreSuppressedReason)) 'OutcomeUnknown records why restore is suppressed'
Assert-Equal ([UInt32]80) (Get-TestPowerValue 'AC') 'OutcomeUnknown leaves applied AC untouched'
Assert-Equal ([UInt32]80) (Get-TestPowerValue 'DC') 'OutcomeUnknown leaves applied DC untouched'
Assert-Equal $writesBeforeUnknown $script:PowerWriteCount 'OutcomeUnknown adds no restore writes'
$unknownBlockedRoot=Invoke-TestBenchmarkBegin -WorkspaceRoot 'E:\P6A-OutcomeUnknown-Root'
Assert-Equal 'BlockedUnresolved' $unknownBlockedRoot.Status 'OutcomeUnknown blocks reuse from another workspace'
Assert-Equal $writesBeforeUnknown $script:PowerWriteCount 'blocked OutcomeUnknown reuse performs no policy writes'

# AC-side apply failure complements the existing DC-side failure coverage.
Reset-TestScenario 100 100
$script:FailPowerWriteSide='AC'
$acApplyFailure=Invoke-TestBenchmarkBegin
Assert-Equal 'Blocked' $acApplyFailure.Status 'AC write failure blocks benchmark admission'
Assert-Equal ([UInt32]100) (Get-TestPowerValue 'AC') 'AC failed apply leaves original unchanged'
Assert-Equal ([UInt32]100) (Get-TestPowerValue 'DC') 'DC is not attempted after AC apply failure'
Assert-Equal 'RestoredVerified' (Get-TestActive).State 'AC apply failure is durably finalized after safe rollback'

# A failed AC or DC restore does not suppress the other side's safe restore.
foreach($side in @('AC','DC')){
    Reset-TestScenario 100 100
    $r=Invoke-TestBenchmarkBegin
    $script:FailRestoreWriteSide=$side
    $restoreFailure=Complete-LocalAIBenchmarkSession -Lease $r.Lease -Outcome NoInferenceCompleted
    Assert-Equal 'BlockedUnresolved' $restoreFailure.Status ($side+' restore-write failure leaves a blocker')
    $active=Get-TestActive
    Assert-Equal 'RestoreFailed' $active.ProcessorPolicy.$side.Status ($side+' restore-write failure is recorded')
    $other=if($side -eq 'AC'){'DC'}else{'AC'}
    Assert-Equal 'RestoreVerified' $active.ProcessorPolicy.$other.Status ($other+' safe restore is independently attempted')
    Assert-Equal ([UInt32]100) (Get-TestPowerValue $other) ($other+' value is restored despite '+$side+' failure')
}

# Restore-readback mismatches are injected on both sides using a file-backed
# fake API read seam, without calling any Windows power API.
foreach($side in @('AC','DC')){
    Reset-TestScenario 100 100
    $r=Invoke-TestBenchmarkBegin
    $script:PowerStateFile=Join-Path $script:FixtureRoot 'file-power-state.json'
    $state=[pscustomobject]@{Scheme=$script:OriginalScheme.ToString();AC=[UInt32]80;DC=[UInt32]80;WriteCount=2}
    [System.IO.File]::WriteAllText($script:PowerStateFile,(ConvertTo-Json -InputObject $state -Compress),[System.Text.UTF8Encoding]::new($false))
    $script:RestoreReadbackMismatchSide=$side
    $restoreMismatch=Complete-LocalAIHgcBenchmarkSession -Lease $r.Lease -Outcome NoInferenceCompleted
    Assert-Equal 'BlockedUnresolved' $restoreMismatch.Status ($side+' restore readback mismatch remains blocked')
    Assert-Equal 'RestoreFailed' (Get-TestActive).ProcessorPolicy.$side.Status ($side+' restore readback mismatch is journaled')
}

# A restore-intent event failure is nondurable and retains the same-thread mutex.
Reset-TestScenario 100 100
$r=Invoke-TestBenchmarkBegin
$script:FailEventType='ProcessorPolicyRestoreIntent'
$restoreIntentFailure=Complete-LocalAIBenchmarkSession -Lease $r.Lease -Outcome NoInferenceCompleted
Assert-Equal 'BlockedUnresolved' $restoreIntentFailure.Status 'restore-intent event failure remains unresolved'
Assert-Equal 1 $script:LocalAIHgcRetainedMutexes.Count 'nondurable restore intent retains the owned mutex handle'
Assert-True ([bool]$r.Lease.Blocked -and $null -ne $r.Lease.Mutex) 'nondurable restore intent blocks and retains the lease mutex'
Test-ChildMutexBusy -WorkspaceRoot 'D:\P6A-Restore-Intent-Retained'

# If final terminal-event append and fallback blocker persistence both fail,
# the in-process owner retains the global mutex and another process remains Busy.
Reset-TestScenario 100 100
$r=Invoke-TestBenchmarkBegin
$script:FailEventType='BenchmarkSessionFinalized'
$script:FailJournalState='BlockedUnresolved'
$undurableBlocker=Complete-LocalAIBenchmarkSession -Lease $r.Lease -Outcome NoInferenceCompleted
Assert-Equal 'BlockedUnresolved' $undurableBlocker.Status 'failed terminal blocker persistence returns BlockedUnresolved'
Assert-Equal $false $undurableBlocker.Durable 'failed terminal blocker persistence is explicitly nondurable'
Assert-Equal 1 $script:LocalAIHgcRetainedMutexes.Count 'failed durable blocker retains the host mutex'
Test-ChildMutexBusy -WorkspaceRoot 'D:\P6A-Terminal-Failure-Retained'

# 10. Product source contracts: no self-provisioning, scheme switch, or child dispatch in P6-A.
$hgcText=Get-Content -LiteralPath $script:HgcPath -Raw
$providerText=Get-Content -LiteralPath $script:ProviderPath -Raw
Assert-True ($hgcText.Contains('[System.Threading.Mutex]::OpenExisting')) 'HGC opens the pre-provisioned Global mutex'
Assert-True ($hgcText.Contains('Test-LocalAIHgcMutexSecurity')) 'HGC verifies the actual mutex owner and DACL'
Assert-True (-not $hgcText.Contains('[System.Threading.Mutex]::new')) 'HGC does not provision its protected mutex'
Assert-True (-not $providerText.Contains('PowerSetActiveScheme')) 'P6-A never switches/reactivates active power scheme'
Assert-True (-not $providerText.Contains('Start-Process')) 'P6-A provider never launches model/benchmark process'
Assert-True ($providerText.Contains('GenerationPermitted=$false') -and $providerText.Contains('P6BRequired=$true')) 'P6-A remains generation-disabled pending P6-B'
Assert-True ($hgcText.Contains('$retainMutex=$true')) 'HGC retains mutex over the admitted policy lease'
Assert-True ($hgcText.Contains('LocalAIHgcSourceRoot')) 'HGC loads provider relative to its own source path'

Write-Host 'FIRST-RC P6-A HOST TRANSACTION FAILURE-INJECTION TESTS PASS' -ForegroundColor Green
Write-Host ('P6A_ASSERTION_COUNT: '+$script:AssertionCount)
Write-Host 'Real HGC/provider control flow used deterministic enrollment, mutex, process identity, journal and fake power API seams. No powrprof call, target ACL/enrollment operation, runtime, model, campaign or ProcessBroker operation was performed.'
