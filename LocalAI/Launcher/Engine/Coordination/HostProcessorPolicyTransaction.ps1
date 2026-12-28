# LocalAI P6-A host processor-policy transaction provider.
# Windows PowerShell 5.1 / .NET Framework 4.8.
# This provider owns no process creation and grants no generation permit.

function Initialize-LocalAIHgcPowerTransactionNative {
    if ('LocalAI.HgcPowerTransactionNative' -as [type]) { return }
    $definition = @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
namespace LocalAI {
    public static class HgcPowerTransactionNative {
        private static readonly Guid ProcessorSubgroup = new Guid("54533251-82be-4824-96c1-47b60b740d00");
        private static readonly Guid ProcessorMaximum = new Guid("bc5038f7-23e0-4960-96da-33abaf5935ec");
        [DllImport("powrprof.dll", SetLastError=false)]
        private static extern UInt32 PowerGetActiveScheme(IntPtr userRootPowerKey, out IntPtr activePolicyGuid);
        [DllImport("powrprof.dll", SetLastError=false)]
        private static extern UInt32 PowerReadACValueIndex(IntPtr rootPowerKey, ref Guid schemeGuid, ref Guid subgroupGuid, ref Guid settingGuid, out UInt32 valueIndex);
        [DllImport("powrprof.dll", SetLastError=false)]
        private static extern UInt32 PowerReadDCValueIndex(IntPtr rootPowerKey, ref Guid schemeGuid, ref Guid subgroupGuid, ref Guid settingGuid, out UInt32 valueIndex);
        [DllImport("powrprof.dll", SetLastError=false)]
        private static extern UInt32 PowerWriteACValueIndex(IntPtr rootPowerKey, ref Guid schemeGuid, ref Guid subgroupGuid, ref Guid settingGuid, UInt32 valueIndex);
        [DllImport("powrprof.dll", SetLastError=false)]
        private static extern UInt32 PowerWriteDCValueIndex(IntPtr rootPowerKey, ref Guid schemeGuid, ref Guid subgroupGuid, ref Guid settingGuid, UInt32 valueIndex);
        [DllImport("kernel32.dll", SetLastError=false)]
        private static extern IntPtr LocalFree(IntPtr memory);
        private static void Check(UInt32 code, string operation) {
            if (code != 0) throw new Win32Exception((int)code, operation + " failed (Win32 " + code + ").");
        }
        public static Guid GetActiveScheme() {
            IntPtr pointer = IntPtr.Zero;
            Check(PowerGetActiveScheme(IntPtr.Zero, out pointer), "PowerGetActiveScheme");
            if (pointer == IntPtr.Zero) throw new InvalidOperationException("Windows returned an empty active power-scheme pointer.");
            try { return (Guid)Marshal.PtrToStructure(pointer, typeof(Guid)); }
            finally { LocalFree(pointer); }
        }
        public static UInt32 Read(Guid scheme, bool ac) {
            UInt32 value; Guid subgroup = ProcessorSubgroup; Guid setting = ProcessorMaximum;
            if (ac) Check(PowerReadACValueIndex(IntPtr.Zero, ref scheme, ref subgroup, ref setting, out value), "PowerReadACValueIndex");
            else Check(PowerReadDCValueIndex(IntPtr.Zero, ref scheme, ref subgroup, ref setting, out value), "PowerReadDCValueIndex");
            return value;
        }
        public static void Write(Guid scheme, bool ac, UInt32 value) {
            Guid subgroup = ProcessorSubgroup; Guid setting = ProcessorMaximum;
            if (ac) Check(PowerWriteACValueIndex(IntPtr.Zero, ref scheme, ref subgroup, ref setting, value), "PowerWriteACValueIndex");
            else Check(PowerWriteDCValueIndex(IntPtr.Zero, ref scheme, ref subgroup, ref setting, value), "PowerWriteDCValueIndex");
        }
    }
}
'@
    Add-Type -TypeDefinition $definition -Language CSharp -ErrorAction Stop | Out-Null
}

function Get-LocalAIHgcPowerActiveScheme {
    Initialize-LocalAIHgcPowerTransactionNative
    return [LocalAI.HgcPowerTransactionNative]::GetActiveScheme()
}

function Get-LocalAIHgcPowerIndex {
    param([Parameter(Mandatory=$true)][Guid]$Scheme,[Parameter(Mandatory=$true)][ValidateSet('AC','DC')][string]$Side)
    Initialize-LocalAIHgcPowerTransactionNative
    return [LocalAI.HgcPowerTransactionNative]::Read($Scheme,($Side -eq 'AC'))
}

function Set-LocalAIHgcPowerIndex {
    param([Parameter(Mandatory=$true)][Guid]$Scheme,[Parameter(Mandatory=$true)][ValidateSet('AC','DC')][string]$Side,[Parameter(Mandatory=$true)][ValidateRange(0,100)][UInt32]$Value)
    Initialize-LocalAIHgcPowerTransactionNative
    [LocalAI.HgcPowerTransactionNative]::Write($Scheme,($Side -eq 'AC'),$Value)
}

function Get-LocalAIHgcOptionalOriginValue {
    param([Parameter(Mandatory=$true)]$Origin,[Parameter(Mandatory=$true)][string]$Name,[string]$Default='')
    $property=$Origin.PSObject.Properties[$Name]
    if ($null -eq $property -or $null -eq $property.Value) { return $Default }
    return [string]$property.Value
}

function Get-LocalAIHgcActiveJournalState {
    param([Parameter(Mandatory=$true)][string]$ActivePath)
    if (-not (Test-Path -LiteralPath $ActivePath -PathType Leaf)) { throw 'The protected HGC active journal file is missing.' }
    return (Get-Content -LiteralPath $ActivePath -Raw -Encoding UTF8 | ConvertFrom-Json)
}

function Save-LocalAIHgcActiveJournalState {
    param([Parameter(Mandatory=$true)][string]$ActivePath,[Parameter(Mandatory=$true)]$Active)
    $expectedJson=ConvertTo-LocalAIHgcCanonicalJson -Value $Active
    Write-LocalAIHgcAtomicJson -Path $ActivePath -Value $Active
    $readBack=Get-LocalAIHgcActiveJournalState -ActivePath $ActivePath
    $readBackJson=ConvertTo-LocalAIHgcCanonicalJson -Value $readBack
    if ((Get-LocalAIHgcSha256Text -Text $expectedJson) -ne (Get-LocalAIHgcSha256Text -Text $readBackJson)) {
        throw 'P6-A active-journal canonical readback mismatch. No subsequent power write is permitted.'
    }
}

function Add-LocalAIHgcTransactionEvent {
    param([Parameter(Mandatory=$true)][string]$JournalRoot,[Parameter(Mandatory=$true)]$Event)
    Add-LocalAIHgcJournalEvent -JournalRoot $JournalRoot -Event $Event
}

function Set-LocalAIHgcTransactionEventField {
    param([Parameter(Mandatory=$true)]$Event,[Parameter(Mandatory=$true)][string]$Name,$Value)
    $property=$Event.PSObject.Properties[$Name]
    if($null -eq $property){
        $Event | Add-Member -MemberType NoteProperty -Name $Name -Value $Value
    }else{
        $property.Value=$Value
    }
}

function Add-LocalAIHgcTransactionIdentityFields {
    param([Parameter(Mandatory=$true)]$Active,[Parameter(Mandatory=$true)]$Event)
    Set-LocalAIHgcTransactionEventField -Event $Event -Name 'TransactionId' -Value ([string]$Active.TransactionId)
    Set-LocalAIHgcTransactionEventField -Event $Event -Name 'LeaseId' -Value ([string]$Active.LeaseId)
    Set-LocalAIHgcTransactionEventField -Event $Event -Name 'RequestId' -Value ([string]$Active.RequestId)
    Set-LocalAIHgcTransactionEventField -Event $Event -Name 'OwnerSid' -Value ([string]$Active.OwnerSid)
    Set-LocalAIHgcTransactionEventField -Event $Event -Name 'OwnerPid' -Value ([int]$Active.OwnerPid)
    Set-LocalAIHgcTransactionEventField -Event $Event -Name 'ProcessCreationFileTimeUtc' -Value ([Int64]$Active.ProcessCreationFileTimeUtc)
    Set-LocalAIHgcTransactionEventField -Event $Event -Name 'SessionId' -Value ([int]$Active.SessionId)
}

function New-LocalAIHgcProcessorPolicyRecord {
    param([Parameter(Mandatory=$true)][Guid]$Scheme,[Parameter(Mandatory=$true)][ValidateRange(0,100)][UInt32]$OriginalAC,[Parameter(Mandatory=$true)][ValidateRange(0,100)][UInt32]$OriginalDC,[Parameter(Mandatory=$true)][ValidateRange(20,99)][int]$MaximumPerformancePercent)
    $appliedAC=[UInt32][Math]::Min([double]$OriginalAC,[double]$MaximumPerformancePercent)
    $appliedDC=[UInt32][Math]::Min([double]$OriginalDC,[double]$MaximumPerformancePercent)
    return [pscustomobject]@{
        SchemaVersion=1;Status='BaselineCaptured';RequestedMaximumPerformancePercent=$MaximumPerformancePercent
        OriginalSchemeGuid=$Scheme.ToString();SchemeReadAt=(Get-Date).ToUniversalTime().ToString('o')
        PowerApiScope='CurrentUser';OriginalAC=$OriginalAC;OriginalDC=$OriginalDC;AppliedAC=$appliedAC;AppliedDC=$appliedDC
        RestoreIntentAt='';RestoredVerifiedAt='';AppliedVerifiedAt='';RestoreSuppressedReason='';SchemeChangeBeforeApply='';SchemeIntegrityIssue='';ActiveSchemeReadError=''
        ActiveSchemeRechecks=@();ActiveSchemeAtRestore='';ActiveSchemeAtRestoreFinal='';ActiveSchemeChangedAtRestore=$false
        AC=[pscustomobject]@{
            OriginalValue=$OriginalAC;AppliedValue=$appliedAC;Status='NotApplied'
            ApplyIntentAt='';PreWriteObservedValue=$null;ApplyWriteAttempted=$false;AppliedReadbackValue=$null;AppliedVerifiedAt=''
            RestoreObservedValue=$null;RestoreComparison='';RestoreIntentAt='';RestoredReadbackValue=$null;RestoreVerifiedAt='';WriteApiError='';ConflictReason=''
        }
        DC=[pscustomobject]@{
            OriginalValue=$OriginalDC;AppliedValue=$appliedDC;Status='NotApplied'
            ApplyIntentAt='';PreWriteObservedValue=$null;ApplyWriteAttempted=$false;AppliedReadbackValue=$null;AppliedVerifiedAt=''
            RestoreObservedValue=$null;RestoreComparison='';RestoreIntentAt='';RestoredReadbackValue=$null;RestoreVerifiedAt='';WriteApiError='';ConflictReason=''
        }
    }
}

function New-LocalAIHgcBenchmarkActiveRecord {
    param(
        [Parameter(Mandatory=$true)]$Context,[Parameter(Mandatory=$true)][string]$WorkspaceRoot,
        [Parameter(Mandatory=$true)]$Origin,[Parameter(Mandatory=$true)][string]$JournalRoot,
        [Parameter(Mandatory=$true)][string]$ActivePath,[Parameter(Mandatory=$true)][string]$FrozenPolicyHash,
        [Parameter(Mandatory=$true)][string]$FrozenPlanHash,[Parameter(Mandatory=$true)][int]$MaximumPerformancePercent,
        [Parameter(Mandatory=$true)]$Policy
    )
    $identity=$Context.Identity
    $now=(Get-Date).ToUniversalTime().ToString('o')
    $leaseId=[Guid]::NewGuid().ToString('N')
    $requestId=Get-LocalAIHgcOptionalOriginValue -Origin $Origin -Name 'RequestId'
    return [pscustomobject]@{
        SchemaVersion=1;CoordinatorRevision='P6-A.1';State='BenchmarkPreparing';HostId=[string]$identity.HostId
        MachineNameForDisplay=[string]$env:COMPUTERNAME;OwnerSid=[string]$Context.OwnerSid
        TransactionId=[Guid]::NewGuid().ToString('N');LeaseId=$leaseId;LeaseMode='BenchmarkSession'
        OwnerPid=[int]$identity.ProcessId;ProcessCreationFileTimeUtc=[Int64]$identity.ProcessCreationFileTimeUtc
        SessionId=[int]$identity.SessionId;ManagedThreadId=[int]$identity.ManagedThreadId;LeaseAcquiredAt=$now
        WorkspaceRoot=[System.IO.Path]::GetFullPath($WorkspaceRoot);WorkspaceRootIdentity=(Get-LocalAIHgcSha256Text -Text ([System.IO.Path]::GetFullPath($WorkspaceRoot).ToLowerInvariant()))
        Origin=$Origin;OriginKind=[string]$Origin.OriginKind;OriginRunId=$(if($Origin.PSObject.Properties['QualificationRunId']){[string]$Origin.QualificationRunId}elseif($Origin.PSObject.Properties['CampaignId']){[string]$Origin.CampaignId}else{$requestId})
        CampaignId=(Get-LocalAIHgcOptionalOriginValue -Origin $Origin -Name 'CampaignId')
        QualificationRunId=(Get-LocalAIHgcOptionalOriginValue -Origin $Origin -Name 'QualificationRunId')
        RequestId=$requestId;JobId=(Get-LocalAIHgcOptionalOriginValue -Origin $Origin -Name 'JobId')
        AttemptId=(Get-LocalAIHgcOptionalOriginValue -Origin $Origin -Name 'AttemptId')
        StageId=(Get-LocalAIHgcOptionalOriginValue -Origin $Origin -Name 'StageId')
        FrozenPolicySha256=$FrozenPolicyHash.ToLowerInvariant();FrozenPlanSha256=$FrozenPlanHash.ToLowerInvariant()
        RequestedCeilingPercent=$MaximumPerformancePercent;ConfiguredDefaultPercent=80;PolicyRevision='P6-A.1'
        JournalRoot=$JournalRoot;ActivePath=$ActivePath
        AdmissionAttemptId=[Guid]::NewGuid().ToString('N');DispatchId='';DispatchState='NotEntered'
        HttpGenerationDispatchCount=0;HttpRequestBytesCommittedCount=0;HttpRequestBytesCommitted=0
        ProcessStartCount=0;ProcessCreatedCount=0;ResumeAuthorizationCommitCount=0
        BrokerResumeThreadApiEntryCount=0;BrokerResumeThreadApiReturnCount=0;ProcessResumedCount=0;GenerationCount=0
        GenerationPermitIssued=$false;GenerationPermitted=$false;P6BRequired=$true
        Outcome='InProgress';CreatedAt=$now;UpdatedAt=$now;LastEventId='';CompletedAt=''
        StopAdmittingGenerationAt='';FinalizeReason='';SessionErrorSummary=''
        RecoveryState='Clean';RecoveryAttempts=@();UnresolvedBlocker='';FailureReason=''
        ProcessorPolicy=$Policy
    }
}

function Get-LocalAIHgcOwnerProcessIdentity {
    param([Parameter(Mandatory=$true)][int]$ProcessId)
    $process=$null
    try { $process=Get-Process -Id $ProcessId -ErrorAction Stop }
    catch {
        if ($_.Exception.Message -match 'Cannot find a process|No process|not found') {
            return [pscustomobject]@{QuerySucceeded=$true;Exists=$false;ProcessId=$ProcessId}
        }
        return [pscustomobject]@{QuerySucceeded=$false;Exists=$null;ProcessId=$ProcessId;Reason=$_.Exception.Message}
    }
    try {
        $creation=[Int64]$process.StartTime.ToUniversalTime().ToFileTimeUtc()
        $cim=Get-CimInstance -ClassName Win32_Process -Filter ('ProcessId = {0}' -f $ProcessId) -ErrorAction Stop
        if ($null -eq $cim) { throw 'Win32_Process identity query returned no process.' }
        $owner=Invoke-CimMethod -InputObject $cim -MethodName GetOwnerSid -ErrorAction Stop
        if ([int]$owner.ReturnValue -ne 0 -or [string]::IsNullOrWhiteSpace([string]$owner.Sid)) { throw 'Win32_Process.GetOwnerSid did not return a verified SID.' }
        return [pscustomobject]@{QuerySucceeded=$true;Exists=$true;ProcessId=$ProcessId;ProcessCreationFileTimeUtc=$creation;OwnerSid=[string]$owner.Sid}
    } catch {
        return [pscustomobject]@{QuerySucceeded=$false;Exists=$true;ProcessId=$ProcessId;Reason=$_.Exception.Message}
    } finally {
        if ($null -ne $process) { $process.Dispose() }
    }
}

function Get-LocalAIHgcProcessorSideRestoreAction {
    param([Parameter(Mandatory=$true)]$Entry,[Parameter(Mandatory=$true)][UInt32]$CurrentValue)
    $original=[UInt32]$Entry.OriginalValue
    $applied=[UInt32]$Entry.AppliedValue
    if ([bool]$Entry.ApplyWriteAttempted) {
        if ($CurrentValue -eq $original) { return 'AlreadyOriginal' }
        if ($CurrentValue -eq $applied) { return 'Restore' }
        return 'ExternalConflict'
    }
    if ($CurrentValue -eq $original) { return 'NotNeeded' }
    return 'ExternalConflict'
}

function Restore-LocalAIHgcProcessorPolicyTransaction {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Active,[Parameter(Mandatory=$true)][string]$ActivePath,[Parameter(Mandatory=$true)][string]$JournalRoot)

    $policy=$Active.ProcessorPolicy
    if ($null -eq $policy) { return [pscustomobject]@{Restored=$false;Durable=$false;Reason='Processor-policy recovery data is missing.'} }
    $scheme=[Guid]::Empty
    if (-not [Guid]::TryParse([string]$policy.OriginalSchemeGuid,[ref]$scheme)) { return [pscustomobject]@{Restored=$false;Durable=$false;Reason='Recorded power-scheme GUID is invalid.'} }

    $Active.State='BenchmarkRestoreInProgress'
    $Active.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
    $policy.Status='RestoreInProgress'
    $policy.RestoreIntentAt=$Active.UpdatedAt
    try {
        Save-LocalAIHgcActiveJournalState -ActivePath $ActivePath -Active $Active
        $event=[pscustomobject]@{SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=$Active.UpdatedAt;EventType='ProcessorPolicyRestoreIntent'}
        Add-LocalAIHgcTransactionIdentityFields -Active $Active -Event $event
        Add-LocalAIHgcTransactionEvent -JournalRoot $JournalRoot -Event $event
    } catch {
        return [pscustomobject]@{Restored=$false;Durable=$false;Reason=('Restore intent was not durably recorded: '+$_.Exception.Message)}
    }

    $schemeBefore=$null
    $schemeReadError=''
    try { $schemeBefore=Get-LocalAIHgcPowerActiveScheme }
    catch { $schemeReadError=$_.Exception.Message }
    $policy.ActiveSchemeAtRestore=$(if($null -ne $schemeBefore){$schemeBefore.ToString()}else{''})
    $policy.ActiveSchemeChangedAtRestore=($null -ne $schemeBefore -and $schemeBefore -ne $scheme)
    if ($schemeReadError) { $policy.ActiveSchemeReadError=$schemeReadError }

    $allSidesSafe=$true
    foreach ($side in @('AC','DC')) {
        $entry=$policy.$side
        $writeError=''
        try {
            $current=Get-LocalAIHgcPowerIndex -Scheme $scheme -Side $side
            $entry.RestoreObservedValue=[UInt32]$current
            $action=Get-LocalAIHgcProcessorSideRestoreAction -Entry $entry -CurrentValue ([UInt32]$current)
            $entry.RestoreComparison=$action
            if ($action -eq 'NotNeeded' -or $action -eq 'AlreadyOriginal') {
                $entry.RestoredReadbackValue=[UInt32]$current
                $entry.RestoreVerifiedAt=(Get-Date).ToUniversalTime().ToString('o')
                $entry.Status=if($action -eq 'NotNeeded'){'NotNeeded'}else{'RestoreVerified'}
            } elseif ($action -eq 'ExternalConflict') {
                $entry.Status='ExternalConflict'
                $entry.ConflictReason='Current field value is not an exact LocalAI-applied value or recorded original; the external value was preserved.'
                $allSidesSafe=$false
            } else {
                $preRestore=Get-LocalAIHgcPowerIndex -Scheme $scheme -Side $side
                if ($preRestore -ne [UInt32]$entry.AppliedValue) {
                    $entry.Status='ExternalConflict'
                    $entry.ConflictReason='Field changed immediately before restoration; no overwrite was performed.'
                    $entry.RestoreObservedValue=[UInt32]$preRestore
                    $allSidesSafe=$false
                } else {
                    $entry.Status='RestoreIntent'
                    $entry.RestoreIntentAt=(Get-Date).ToUniversalTime().ToString('o')
                    $Active.UpdatedAt=$entry.RestoreIntentAt
                    Save-LocalAIHgcActiveJournalState -ActivePath $ActivePath -Active $Active
                    $restoreEvent=[pscustomobject]@{SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=$entry.RestoreIntentAt;EventType='ProcessorPolicyFieldRestoreIntent';Side=$side;OriginalValue=[UInt32]$entry.OriginalValue;ExpectedAppliedValue=[UInt32]$entry.AppliedValue}
                    Add-LocalAIHgcTransactionIdentityFields -Active $Active -Event $restoreEvent
                    Add-LocalAIHgcTransactionEvent -JournalRoot $JournalRoot -Event $restoreEvent
                    try { Set-LocalAIHgcPowerIndex -Scheme $scheme -Side $side -Value ([UInt32]$entry.OriginalValue) }
                    catch { $writeError=$_.Exception.Message }
                    $afterWrite=Get-LocalAIHgcPowerIndex -Scheme $scheme -Side $side
                    if ($afterWrite -eq [UInt32]$entry.OriginalValue) {
                        $entry.Status='RestoreVerified'
                        $entry.RestoredReadbackValue=[UInt32]$afterWrite
                        $entry.RestoreVerifiedAt=(Get-Date).ToUniversalTime().ToString('o')
                        if ($writeError) { $entry.WriteApiError=$writeError }
                    } else {
                        $entry.Status='RestoreFailed'
                        $entry.ConflictReason=if($writeError){$writeError}else{'Restoration readback mismatch.'}
                        $entry.RestoredReadbackValue=[UInt32]$afterWrite
                        $allSidesSafe=$false
                    }
                }
            }
        } catch {
            $entry.Status='RestoreFailed'
            $entry.ConflictReason=$_.Exception.Message
            $allSidesSafe=$false
        }
        $Active.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
        try {
            Save-LocalAIHgcActiveJournalState -ActivePath $ActivePath -Active $Active
            $sideEvent=[pscustomobject]@{SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=$Active.UpdatedAt;EventType='ProcessorPolicyFieldRestoreObserved';Side=$side;SideStatus=[string]$entry.Status;OriginalValue=[UInt32]$entry.OriginalValue;AppliedValue=[UInt32]$entry.AppliedValue;ObservedValue=$entry.RestoreObservedValue;RestoredReadbackValue=$entry.RestoredReadbackValue;ConflictReason=[string]$entry.ConflictReason}
            Add-LocalAIHgcTransactionIdentityFields -Active $Active -Event $sideEvent
            Add-LocalAIHgcTransactionEvent -JournalRoot $JournalRoot -Event $sideEvent
        } catch {
            return [pscustomobject]@{Restored=$false;Durable=$false;Reason=('Could not durably record independent {0} restoration result: {1}' -f $side,$_.Exception.Message)}
        }
    }

    $finalScheme=$null
    $finalSchemeError=''
    try { $finalScheme=Get-LocalAIHgcPowerActiveScheme }
    catch { $finalSchemeError=$_.Exception.Message }
    $policy.ActiveSchemeAtRestoreFinal=$(if($null -ne $finalScheme){$finalScheme.ToString()}else{''})
    if ($null -eq $finalScheme) {
        $allSidesSafe=$false
        $policy.SchemeIntegrityIssue='The active scheme could not be read during final restoration verification: '+$finalSchemeError
    } elseif ($null -ne $schemeBefore -and $finalScheme -ne $schemeBefore) {
        $allSidesSafe=$false
        $policy.SchemeIntegrityIssue='The active scheme changed again during restoration; the recorded scheme was never reactivated.'
    }

    foreach ($side in @('AC','DC')) {
        try {
            $value=Get-LocalAIHgcPowerIndex -Scheme $scheme -Side $side
            if ($value -ne [UInt32]$policy.$side.OriginalValue) {
                $allSidesSafe=$false
                if ([string]$policy.$side.Status -notin @('ExternalConflict','RestoreFailed')) {
                    $policy.$side.Status='RestoreFailed'
                    $policy.$side.ConflictReason='Final recorded-scheme verification differs from original baseline.'
                }
            } elseif ([string]$policy.$side.Status -in @('RestoreVerified','NotNeeded')) {
                $policy.$side.RestoredReadbackValue=[UInt32]$value
            }
        } catch {
            $allSidesSafe=$false
            $policy.$side.Status='RestoreFailed'
            $policy.$side.ConflictReason=$_.Exception.Message
        }
    }

    $policy.Status=if($allSidesSafe){'RestoredVerified'}else{'RestoreBlocked'}
    $policy.RestoredVerifiedAt=if($allSidesSafe){(Get-Date).ToUniversalTime().ToString('o')}else{''}
    $Active.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
    try { Save-LocalAIHgcActiveJournalState -ActivePath $ActivePath -Active $Active }
    catch { return [pscustomobject]@{Restored=$false;Durable=$false;Reason=('Final processor-policy readback state was not durable: '+$_.Exception.Message)} }
    return [pscustomobject]@{
        Restored=$allSidesSafe;Durable=$true
        Reason=$(if($allSidesSafe){'Both recorded AC/DC values are verified restored or unchanged; no active scheme switch was performed.'}else{'One or more recorded AC/DC values, scheme checks or recovery writes remain unresolved.'})
    }
}

function Test-LocalAIHgcBenchmarkRecoveryEligibility {
    param([Parameter(Mandatory=$true)]$Active,[Parameter(Mandatory=$true)][string]$CurrentOwnerSid)
    if ([string]$Active.LeaseMode -ne 'BenchmarkSession') { return [pscustomobject]@{Eligible=$false;Reason='Active host journal is not a P6-A BenchmarkSession transaction.'} }
    if ([string]$Active.OwnerSid -ne $CurrentOwnerSid) { return [pscustomobject]@{Eligible=$false;Reason='The active transaction belongs to a different OwnerSid. Cross-SID recovery is prohibited.'} }
    if ([string]::IsNullOrWhiteSpace([string]$Active.TransactionId) -or [string]::IsNullOrWhiteSpace([string]$Active.LeaseId)) { return [pscustomobject]@{Eligible=$false;Reason='The active P6-A transaction or lease identity is missing.'} }
    if ([string]::IsNullOrWhiteSpace([string]$Active.ProcessCreationFileTimeUtc) -or [Int64]$Active.ProcessCreationFileTimeUtc -le 0 -or [int]$Active.OwnerPid -le 0) {
        return [pscustomobject]@{Eligible=$false;Reason='The prior owner process identity is incomplete; PID alone is not sufficient.'}
    }
    foreach ($counter in @('HttpGenerationDispatchCount','HttpRequestBytesCommittedCount','ProcessStartCount','ProcessCreatedCount','ResumeAuthorizationCommitCount','BrokerResumeThreadApiEntryCount','BrokerResumeThreadApiReturnCount','ProcessResumedCount','GenerationCount')) {
        if ($null -ne $Active.PSObject.Properties[$counter] -and [Int64]$Active.$counter -ne 0) {
            return [pscustomobject]@{Eligible=$false;Reason=('The prior transaction has nonzero {0}; child/dispatch state is outside P6-A recovery.' -f $counter)}
        }
    }
    if (-not [string]::IsNullOrWhiteSpace([string]$Active.DispatchId)) { return [pscustomobject]@{Eligible=$false;Reason='A DispatchId exists. P6-A cannot reconcile or restore across a possibly-entered generation dispatch.'} }
    return [pscustomobject]@{Eligible=$true;Reason='Same-SID policy-only recovery is eligible for exact process identity inspection.'}
}

function Recover-LocalAIHgcAbandonedBenchmarkTransaction {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Active,[Parameter(Mandatory=$true)][string]$ActivePath,[Parameter(Mandatory=$true)][string]$JournalRoot,[Parameter(Mandatory=$true)][string]$CurrentOwnerSid,[bool]$AbandonedMutexObserved=$false)
    $eligibility=Test-LocalAIHgcBenchmarkRecoveryEligibility -Active $Active -CurrentOwnerSid $CurrentOwnerSid
    if (-not $eligibility.Eligible) { return [pscustomobject]@{Recovered=$false;Durable=$true;Reason=$eligibility.Reason} }
    $priorProcess=Get-LocalAIHgcOwnerProcessIdentity -ProcessId ([int]$Active.OwnerPid)
    if (-not [bool]$priorProcess.QuerySucceeded) { return [pscustomobject]@{Recovered=$false;Durable=$true;Reason=('Prior owner process identity could not be read: '+[string]$priorProcess.Reason)} }
    if ([bool]$priorProcess.Exists) {
        if ([Int64]$priorProcess.ProcessCreationFileTimeUtc -eq [Int64]$Active.ProcessCreationFileTimeUtc) {
            if ([string]$priorProcess.OwnerSid -ne $CurrentOwnerSid) { return [pscustomobject]@{Recovered=$false;Durable=$true;Reason='The exact prior PID/creation identity is still live under a mismatched SID; recovery is prohibited.'} }
            return [pscustomobject]@{Recovered=$false;Durable=$true;Reason='The exact prior owner process is still live. An abandoned mutex does not prove the process or its policy transaction is safe to adopt.'}
        }
        $pidDisposition='PidReused'
    } else { $pidDisposition='PriorOwnerExited' }

    $now=(Get-Date).ToUniversalTime().ToString('o')
    $Active.RecoveryState='SameOwnerRecoveryInProgress'
    $attempts=@($Active.RecoveryAttempts)
    $attempts+=@([pscustomobject]@{
        RecoveryOwnerSid=$CurrentOwnerSid;RecoveryOwnerPid=$PID
        RecoveryOwnerProcessCreationFileTimeUtc=[Int64](Get-Process -Id $PID).StartTime.ToUniversalTime().ToFileTimeUtc()
        PriorOwnerPid=[int]$Active.OwnerPid;PriorOwnerProcessCreationFileTimeUtc=[Int64]$Active.ProcessCreationFileTimeUtc
        PriorOwnerProcessDisposition=$pidDisposition;AbandonedMutexObserved=[bool]$AbandonedMutexObserved
        StartedAt=$now;CompletedAt='';Status='InProgress'
    })
    $Active.RecoveryAttempts=$attempts
    $Active.UnresolvedBlocker='Same-OwnerSid policy-only recovery is in progress; the original transaction identity is retained.'
    try { Save-LocalAIHgcActiveJournalState -ActivePath $ActivePath -Active $Active }
    catch { return [pscustomobject]@{Recovered=$false;Durable=$false;Reason=('Recovery intent was not durable: '+$_.Exception.Message)} }

    $restoration=Restore-LocalAIHgcProcessorPolicyTransaction -Active $Active -ActivePath $ActivePath -JournalRoot $JournalRoot
    if (-not [bool]$restoration.Durable) { return [pscustomobject]@{Recovered=$false;Durable=$false;Reason=[string]$restoration.Reason} }
    $attempts=@($Active.RecoveryAttempts)
    $attempts[$attempts.Count-1].Status=if($restoration.Restored){'RestoredVerified'}else{'BlockedUnresolved'}
    $attempts[$attempts.Count-1].CompletedAt=(Get-Date).ToUniversalTime().ToString('o')
    $Active.RecoveryAttempts=$attempts
    $Active.RecoveryState=if($restoration.Restored){'RecoveredSameOwner'}else{'RecoveryBlocked'}
    $terminalState=if($restoration.Restored){'RestoredVerified'}else{'BlockedUnresolved'}
    $terminalOutcome=if($restoration.Restored){'RecoveredAfterOwnerExit'}else{'OutcomeUnknown'}
    $Active.State='BenchmarkRecoveryFinalizationPreparing'
    $Active.Outcome=$terminalOutcome
    $Active.UnresolvedBlocker=if($restoration.Restored){''}else{[string]$restoration.Reason}
    $Active.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
    try {
        # Keep a non-free state until the recovery event is durable.
        Save-LocalAIHgcActiveJournalState -ActivePath $ActivePath -Active $Active
        $event=[pscustomobject]@{SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=$Active.UpdatedAt;EventType='BenchmarkPolicyTransactionRecovered';PriorOwnerProcessDisposition=$pidDisposition;AbandonedMutexObserved=[bool]$AbandonedMutexObserved;RecoveryState=[string]$Active.RecoveryState;ProcessorPolicyStatus=[string]$Active.ProcessorPolicy.Status}
        Add-LocalAIHgcTransactionIdentityFields -Active $Active -Event $event
        Add-LocalAIHgcTransactionEvent -JournalRoot $JournalRoot -Event $event
    } catch {
        $eventFailure=$_.Exception.Message
        $Active.State='BlockedUnresolved';$Active.Outcome='OutcomeUnknown'
        $Active.UnresolvedBlocker='Recovery event/finalization failed; transaction remains blocked: '+$eventFailure
        $Active.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
        try {
            Save-LocalAIHgcActiveJournalState -ActivePath $ActivePath -Active $Active
            return [pscustomobject]@{Recovered=$false;Durable=$true;Reason=[string]$Active.UnresolvedBlocker}
        } catch {
            return [pscustomobject]@{Recovered=$false;Durable=$false;Reason=('Recovery event and durable blocker both failed: '+$eventFailure+'; '+$_.Exception.Message)}
        }
    }
    $Active.State=$terminalState
    $Active.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
    try {
        Save-LocalAIHgcActiveJournalState -ActivePath $ActivePath -Active $Active
    } catch {
        return [pscustomobject]@{Recovered=$false;Durable=$false;Reason=('Recovery event was written but terminal active-state readback failed: '+$_.Exception.Message)}
    }
    return [pscustomobject]@{Recovered=[bool]$restoration.Restored;Durable=$true;Reason=[string]$restoration.Reason}
}

function Start-LocalAIHostProcessorPolicyTransaction {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)]$Context,[Parameter(Mandatory=$true)][string]$WorkspaceRoot,
        [Parameter(Mandatory=$true)]$Origin,[Parameter(Mandatory=$true)][string]$JournalRoot,
        [Parameter(Mandatory=$true)][string]$ActivePath,[Parameter(Mandatory=$true)][string]$FrozenPolicyHash,
        [Parameter(Mandatory=$true)][string]$FrozenPlanHash,[Parameter(Mandatory=$true)][ValidateRange(20,99)][int]$MaximumPerformancePercent,
        [Parameter(Mandatory=$true)]$Mutex,[bool]$AbandonedMutexObserved=$false
    )
    $active=$null;$powerWriteAttempted=$false
    try {
        $scheme=Get-LocalAIHgcPowerActiveScheme
        $originalAC=Get-LocalAIHgcPowerIndex -Scheme $scheme -Side AC
        $originalDC=Get-LocalAIHgcPowerIndex -Scheme $scheme -Side DC
        if ($originalAC -gt 100 -or $originalDC -gt 100) { throw 'Windows returned an out-of-range processor maximum-performance index.' }
        $policy=New-LocalAIHgcProcessorPolicyRecord -Scheme $scheme -OriginalAC $originalAC -OriginalDC $originalDC -MaximumPerformancePercent $MaximumPerformancePercent
        $active=New-LocalAIHgcBenchmarkActiveRecord -Context $Context -WorkspaceRoot $WorkspaceRoot -Origin $Origin -JournalRoot $JournalRoot -ActivePath $ActivePath -FrozenPolicyHash $FrozenPolicyHash -FrozenPlanHash $FrozenPlanHash -MaximumPerformancePercent $MaximumPerformancePercent -Policy $policy
        $active.RecoveryState=if($AbandonedMutexObserved){'PriorAbandonedMutexInspected'}else{'Clean'}
        Save-LocalAIHgcActiveJournalState -ActivePath $ActivePath -Active $active
        $preparedEvent=[pscustomobject]@{
            SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=$active.CreatedAt
            EventType='BenchmarkPolicyTransactionPrepared';OriginalSchemeGuid=$scheme.ToString()
            OriginalAC=[UInt32]$originalAC;OriginalDC=[UInt32]$originalDC
            AppliedAC=[UInt32]$policy.AppliedAC;AppliedDC=[UInt32]$policy.AppliedDC
            RequestedCeilingPercent=$MaximumPerformancePercent;FrozenPolicySha256=$FrozenPolicyHash.ToLowerInvariant()
            FrozenPlanSha256=$FrozenPlanHash.ToLowerInvariant()
        }
        Add-LocalAIHgcTransactionIdentityFields -Active $active -Event $preparedEvent
        Add-LocalAIHgcTransactionEvent -JournalRoot $JournalRoot -Event $preparedEvent

        foreach ($side in @('AC','DC')) {
            $entry=$policy.$side
            if ([UInt32]$entry.AppliedValue -eq [UInt32]$entry.OriginalValue) {
                $entry.Status='NotNeeded';$entry.AppliedReadbackValue=[UInt32]$entry.OriginalValue
                $entry.AppliedVerifiedAt=(Get-Date).ToUniversalTime().ToString('o')
                $active.UpdatedAt=$entry.AppliedVerifiedAt
                Save-LocalAIHgcActiveJournalState -ActivePath $ActivePath -Active $active
                continue
            }
            $activeNow=Get-LocalAIHgcPowerActiveScheme
            if ($activeNow -ne $scheme) { $policy.SchemeChangeBeforeApply=$activeNow.ToString();throw ('The active Windows power scheme changed before the {0} write. No scheme switch or alternate-scheme write was attempted.' -f $side) }
            $observed=Get-LocalAIHgcPowerIndex -Scheme $scheme -Side $side
            $entry.PreWriteObservedValue=[UInt32]$observed
            if ($observed -ne [UInt32]$entry.OriginalValue) {
                $entry.Status='ExternalConflict';$entry.ConflictReason='External value changed after baseline capture and before the write. LocalAI did not overwrite it.'
                $active.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o');Save-LocalAIHgcActiveJournalState -ActivePath $ActivePath -Active $active
                throw ('The {0} field no longer equals its captured baseline; no power write was performed.' -f $side)
            }
            $entry.Status='ApplyIntent';$entry.ApplyIntentAt=(Get-Date).ToUniversalTime().ToString('o')
            $active.UpdatedAt=$entry.ApplyIntentAt;Save-LocalAIHgcActiveJournalState -ActivePath $ActivePath -Active $active
            $applyEvent=[pscustomobject]@{SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=$entry.ApplyIntentAt;EventType='ProcessorPolicyFieldApplyIntent';Side=$side;OriginalValue=[UInt32]$entry.OriginalValue;AppliedValue=[UInt32]$entry.AppliedValue;PreWriteObservedValue=[UInt32]$observed}
            Add-LocalAIHgcTransactionIdentityFields -Active $active -Event $applyEvent
            Add-LocalAIHgcTransactionEvent -JournalRoot $JournalRoot -Event $applyEvent
            $entry.ApplyWriteAttempted=$true;$powerWriteAttempted=$true
            try { Set-LocalAIHgcPowerIndex -Scheme $scheme -Side $side -Value ([UInt32]$entry.AppliedValue) }
            catch {
                $entry.Status='WriteOutcomeUnknown';$entry.ConflictReason=$_.Exception.Message
                $active.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o');Save-LocalAIHgcActiveJournalState -ActivePath $ActivePath -Active $active
                throw ('The {0} power API write outcome is unknown: {1}' -f $side,$_.Exception.Message)
            }
            $readback=Get-LocalAIHgcPowerIndex -Scheme $scheme -Side $side
            if ($readback -ne [UInt32]$entry.AppliedValue) {
                $entry.Status='ApplyReadbackMismatch';$entry.AppliedReadbackValue=[UInt32]$readback
                $entry.ConflictReason='Power API completed but the applied readback differs from the requested value.'
                $active.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o');Save-LocalAIHgcActiveJournalState -ActivePath $ActivePath -Active $active
                throw ('The {0} applied value did not read back exactly.' -f $side)
            }
            $entry.Status='AppliedVerified';$entry.AppliedReadbackValue=[UInt32]$readback
            $entry.AppliedVerifiedAt=(Get-Date).ToUniversalTime().ToString('o')
            $active.UpdatedAt=$entry.AppliedVerifiedAt;Save-LocalAIHgcActiveJournalState -ActivePath $ActivePath -Active $active
            $appliedEvent=[pscustomobject]@{SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=$entry.AppliedVerifiedAt;EventType='ProcessorPolicyFieldAppliedVerified';Side=$side;AppliedReadbackValue=[UInt32]$readback}
            Add-LocalAIHgcTransactionIdentityFields -Active $active -Event $appliedEvent
            Add-LocalAIHgcTransactionEvent -JournalRoot $JournalRoot -Event $appliedEvent
        }

        $finalScheme=Get-LocalAIHgcPowerActiveScheme
        if ($finalScheme -ne $scheme) { throw 'The active power scheme changed during P6-A application; no generation permit is issued.' }
        foreach ($side in @('AC','DC')) {
            $value=Get-LocalAIHgcPowerIndex -Scheme $scheme -Side $side
            if ($value -ne [UInt32]$policy.$side.AppliedValue) { throw ('Final {0} applied policy readback does not match the complete policy set.' -f $side) }
        }
        $policy.Status='AppliedVerified';$policy.AppliedVerifiedAt=(Get-Date).ToUniversalTime().ToString('o')
        $active.State='BenchmarkPolicyHeld';$active.Outcome='InProgress'
        $active.GenerationPermitIssued=$false;$active.GenerationPermitted=$false;$active.P6BRequired=$true
        $active.UpdatedAt=$policy.AppliedVerifiedAt;Save-LocalAIHgcActiveJournalState -ActivePath $ActivePath -Active $active
        $heldEvent=[pscustomobject]@{SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=$active.UpdatedAt;EventType='BenchmarkPolicyAppliedVerified';GenerationPermitIssued=$false;P6BRequired=$true}
        Add-LocalAIHgcTransactionIdentityFields -Active $active -Event $heldEvent
        Add-LocalAIHgcTransactionEvent -JournalRoot $JournalRoot -Event $heldEvent

        $lease=[pscustomobject]@{
            LeaseId=$active.LeaseId;TransactionId=$active.TransactionId;RequestId=$active.RequestId
            AdmissionAttemptId=$active.AdmissionAttemptId;Origin=$Origin;WorkspaceRoot=$active.WorkspaceRoot
            FrozenPolicySha256=$active.FrozenPolicySha256;FrozenPlanSha256=$active.FrozenPlanSha256
            ActivePath=$ActivePath;JournalRoot=$JournalRoot;Mutex=$Mutex
            OwnerThreadId=[int]$active.ManagedThreadId;OwnerPid=[int]$active.OwnerPid;OwnerSid=[string]$active.OwnerSid
            GenerationPermitted=$false;P6BRequired=$true;Released=$false;Blocked=$false;PolicyStatus='AppliedVerified';LeaseMode='BenchmarkSession'
        }
        return [pscustomobject]@{Status='Admitted';Lease=$lease;Durable=$true;RetainMutex=$false;Reason='P6-A processor policy is applied and both AC/DC values are read-back verified. P6-B is absent; this lease has no generation permit.'}
    } catch {
        $failure=$_.Exception.Message
        if ($null -eq $active) { return [pscustomobject]@{Status='Blocked';Lease=$null;Durable=$true;RetainMutex=$false;Reason=$failure} }
        if ($null -eq $active.PSObject.Properties['FailureReason']) {
            $active | Add-Member -MemberType NoteProperty -Name FailureReason -Value $failure
        } else {
            $active.FailureReason=$failure
        }
        try {
            $restore=Restore-LocalAIHgcProcessorPolicyTransaction -Active $active -ActivePath $ActivePath -JournalRoot $JournalRoot
        } catch {
            $restore=[pscustomobject]@{Restored=$false;Durable=$false;Reason=('Rollback threw after apply failure ['+$failure+']: '+$_.Exception.Message)}
        }
        if (-not [bool]$restore.Durable) {
            $active.State='BlockedUnresolved';$active.Outcome='OutcomeUnknown'
            $active.UnresolvedBlocker='Power transaction failed and safe rollback is not durably recorded: '+$restore.Reason
            return [pscustomobject]@{Status='BlockedUnresolved';Lease=$null;Durable=$false;RetainMutex=$powerWriteAttempted;Reason=$active.UnresolvedBlocker}
        }
        $terminalState=if($restore.Restored){'RestoredVerified'}else{'BlockedUnresolved'}
        $active.State='BenchmarkApplyFailureFinalizationPreparing'
        $active.Outcome=if($restore.Restored){'RejectedBeforeDispatch'}else{'OutcomeUnknown'}
        $active.UnresolvedBlocker=if($restore.Restored){''}else{'P6-A policy apply/rollback remains unresolved: '+$restore.Reason}
        $active.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
        try {
            Save-LocalAIHgcActiveJournalState -ActivePath $ActivePath -Active $active
            $failureEvent=[pscustomobject]@{SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=$active.UpdatedAt;EventType='BenchmarkPolicyApplyFailed';FailureReason=$failure;RollbackStatus=[string]$active.ProcessorPolicy.Status;Restored=[bool]$restore.Restored}
            Add-LocalAIHgcTransactionIdentityFields -Active $active -Event $failureEvent
            Add-LocalAIHgcTransactionEvent -JournalRoot $JournalRoot -Event $failureEvent
            $active.State=$terminalState
            $active.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
            Save-LocalAIHgcActiveJournalState -ActivePath $ActivePath -Active $active
        } catch {
            $eventOrTerminalFailure=$_.Exception.Message
            $active.State='BlockedUnresolved';$active.Outcome='OutcomeUnknown'
            $active.UnresolvedBlocker='Apply failure finalization/event failed; the transaction remains blocked: '+$eventOrTerminalFailure
            $active.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
            try {
                Save-LocalAIHgcActiveJournalState -ActivePath $ActivePath -Active $active
                return [pscustomobject]@{Status='BlockedUnresolved';Lease=$null;Durable=$true;RetainMutex=$false;Reason=[string]$active.UnresolvedBlocker}
            } catch {
                return [pscustomobject]@{Status='BlockedUnresolved';Lease=$null;Durable=$false;RetainMutex=$powerWriteAttempted;Reason=('Apply failure event/terminal state and durable blocker failed: '+$eventOrTerminalFailure+'; '+$_.Exception.Message)}
            }
        }
        return [pscustomobject]@{Status=$(if($restore.Restored){'Blocked'}else{'BlockedUnresolved'});Lease=$null;Durable=$true;RetainMutex=$false;Reason=('Benchmark admission failed before any generation dispatch. '+$failure+'; rollback: '+$restore.Reason)}
    }
}

function Assert-LocalAIHgcBenchmarkSessionOwnerThread {
    param([Parameter(Mandatory=$true)]$Lease)
    if ($null -eq $Lease -or [string]::IsNullOrWhiteSpace([string]$Lease.LeaseId)) { throw 'HGC BenchmarkSession lease token is invalid.' }
    if (-not $script:LocalAIHgcActiveLeases.ContainsKey([string]$Lease.LeaseId)) { throw 'HGC BenchmarkSession lease is not registered in this coordinator process.' }
    if (-not [object]::ReferenceEquals($script:LocalAIHgcActiveLeases[[string]$Lease.LeaseId],$Lease)) { throw 'HGC BenchmarkSession token does not match the in-memory owner record.' }
    if ([int]$Lease.OwnerThreadId -ne [System.Threading.Thread]::CurrentThread.ManagedThreadId -or [int]$Lease.OwnerPid -ne $PID) {
        throw 'HGC BenchmarkSession ownership crossed its process/thread boundary.'
    }
    if ([bool]$Lease.Released) { throw 'HGC BenchmarkSession lease was already released.' }
    if ([bool]$Lease.Blocked) { throw 'HGC BenchmarkSession is blocked by unresolved policy state.' }
    throw 'P6-A BenchmarkSession is policy ownership only. P6-B ProcessBroker dispatch authorization is absent; benchmark generation is denied.'
}

function Assert-LocalAIHgcBenchmarkSessionLeaseOwner {
    param([Parameter(Mandatory=$true)]$Lease)
    if ($null -eq $Lease -or [string]::IsNullOrWhiteSpace([string]$Lease.LeaseId)) { throw 'HGC BenchmarkSession lease token is invalid.' }
    if (-not $script:LocalAIHgcActiveLeases.ContainsKey([string]$Lease.LeaseId) -or -not [object]::ReferenceEquals($script:LocalAIHgcActiveLeases[[string]$Lease.LeaseId],$Lease)) {
        throw 'HGC BenchmarkSession lease is not the active in-process owner record.'
    }
    if ([int]$Lease.OwnerThreadId -ne [System.Threading.Thread]::CurrentThread.ManagedThreadId -or [int]$Lease.OwnerPid -ne $PID -or [bool]$Lease.Released) {
        throw 'HGC BenchmarkSession lease ownership or release state is invalid.'
    }
}

function Complete-LocalAIHostProcessorPolicyTransaction {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Lease,[Parameter(Mandatory=$true)][ValidateSet('NoInferenceCompleted','FailedBeforeDispatch','OutcomeUnknown')][string]$Outcome,[string]$ErrorSummary='')
    Assert-LocalAIHgcBenchmarkSessionLeaseOwner -Lease $Lease
    $active=Get-LocalAIHgcActiveJournalState -ActivePath $Lease.ActivePath
    if ([string]$active.LeaseId -ne [string]$Lease.LeaseId -or [string]$active.TransactionId -ne [string]$Lease.TransactionId) { throw 'P6-A lease no longer matches the active journal transaction.' }
    foreach ($counter in @('GenerationPermitIssued','GenerationPermitted','GenerationCount','HttpGenerationDispatchCount','ProcessStartCount','ProcessCreatedCount','ResumeAuthorizationCommitCount','BrokerResumeThreadApiEntryCount','BrokerResumeThreadApiReturnCount','ProcessResumedCount')) {
        if ($null -ne $active.PSObject.Properties[$counter] -and [bool]$active.$counter) {
            if ($counter -in @('GenerationPermitIssued','GenerationPermitted')) { throw 'P6-A transaction must not issue a generation permit.' }
            if ([Int64]$active.$counter -ne 0) { throw 'P6-A cannot restore while generation or process dispatch evidence exists. P6-B reconciliation is required.' }
        }
    }
    if (-not [string]::IsNullOrWhiteSpace([string]$active.DispatchId)) { throw 'P6-A cannot restore while a DispatchId is present.' }

    if ($Outcome -eq 'OutcomeUnknown') {
        $active.State='BlockedUnresolved';$active.Outcome='OutcomeUnknown'
        $active.ProcessorPolicy.Status='HeldForReconciliation'
        $active.ProcessorPolicy.RestoreSuppressedReason='OutcomeUnknown prohibits processor-policy restoration until authorized same-identity reconciliation.'
        $active.UnresolvedBlocker='OutcomeUnknown supplied to P6-A completion. Processor policy remains held; no generation reuse is permitted.'
        $active.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
        try { Save-LocalAIHgcActiveJournalState -ActivePath $Lease.ActivePath -Active $active }
        catch { return [pscustomobject]@{Status='BlockedUnresolved';Durable=$false;Restored=$false;Reason=('OutcomeUnknown blocker could not be written/read back: '+$_.Exception.Message);Outcome=$Outcome} }
        try {
            $event=[pscustomobject]@{SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=$active.UpdatedAt;EventType='BenchmarkPolicyOutcomeUnknown';ErrorSummary=$ErrorSummary}
            Add-LocalAIHgcTransactionIdentityFields -Active $active -Event $event
            Add-LocalAIHgcTransactionEvent -JournalRoot $Lease.JournalRoot -Event $event
        } catch {
            return [pscustomobject]@{Status='BlockedUnresolved';Durable=$true;Restored=$false;Reason=('Blocker is durable but outcome event append failed: '+$_.Exception.Message);Outcome=$Outcome}
        }
        return [pscustomobject]@{Status='BlockedUnresolved';Durable=$true;Restored=$false;Reason=$active.UnresolvedBlocker;Outcome=$Outcome}
    }

    $active.StopAdmittingGenerationAt=(Get-Date).ToUniversalTime().ToString('o')
    $active.FinalizeReason=$ErrorSummary
    try { Save-LocalAIHgcActiveJournalState -ActivePath $Lease.ActivePath -Active $active }
    catch { return [pscustomobject]@{Status='BlockedUnresolved';Durable=$false;Restored=$false;Reason=('Session stop intent could not be durably recorded: '+$_.Exception.Message);Outcome=$Outcome} }
    $restore=Restore-LocalAIHgcProcessorPolicyTransaction -Active $active -ActivePath $Lease.ActivePath -JournalRoot $Lease.JournalRoot
    if (-not [bool]$restore.Durable) { return [pscustomobject]@{Status='BlockedUnresolved';Durable=$false;Restored=$false;Reason=([string]$restore.Reason);Outcome=$Outcome} }
    $terminalState=if($restore.Restored){'RestoredVerified'}else{'BlockedUnresolved'}
    $terminalOutcome=if($restore.Restored){$Outcome}else{'RestoreFailed'}
    $active.State='BenchmarkFinalizationPreparing'
    $active.Outcome=$terminalOutcome
    $active.UnresolvedBlocker=if($restore.Restored){''}else{[string]$restore.Reason}
    $active.CompletedAt=(Get-Date).ToUniversalTime().ToString('o')
    $active.UpdatedAt=$active.CompletedAt
    $active.SessionErrorSummary=$ErrorSummary
    try {
        # The final event is appended while the active record is still non-free.
        Save-LocalAIHgcActiveJournalState -ActivePath $Lease.ActivePath -Active $active
        $event=[pscustomobject]@{
            SchemaVersion=1;EventId=[Guid]::NewGuid().ToString('N');OccurredAt=$active.UpdatedAt
            EventType='BenchmarkSessionFinalized';Outcome=$terminalOutcome
            ProcessorPolicyStatus=[string]$active.ProcessorPolicy.Status;ProcessorPolicyRestored=[bool]$restore.Restored
            GenerationPermitIssued=$false;GenerationCount=0;ErrorSummary=$ErrorSummary
        }
        Add-LocalAIHgcTransactionIdentityFields -Active $active -Event $event
        Add-LocalAIHgcTransactionEvent -JournalRoot $Lease.JournalRoot -Event $event
        $active.State=$terminalState
        $active.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
        Save-LocalAIHgcActiveJournalState -ActivePath $Lease.ActivePath -Active $active
        return [pscustomobject]@{Status=[string]$active.State;Durable=$true;Restored=[bool]$restore.Restored;Outcome=[string]$active.Outcome;ProcessorPolicyStatus=[string]$active.ProcessorPolicy.Status;Reason=[string]$active.UnresolvedBlocker;GenerationPermitIssued=$false}
    } catch {
        $finalizeFailure=$_.Exception.Message
        $active.State='BlockedUnresolved';$active.Outcome='OutcomeUnknown'
        $active.UnresolvedBlocker='Terminal event/state finalization failed; the policy transaction remains blocked: '+$finalizeFailure
        $active.UpdatedAt=(Get-Date).ToUniversalTime().ToString('o')
        try {
            Save-LocalAIHgcActiveJournalState -ActivePath $Lease.ActivePath -Active $active
            return [pscustomobject]@{Status='BlockedUnresolved';Durable=$true;Restored=$false;Reason=[string]$active.UnresolvedBlocker;Outcome='OutcomeUnknown'}
        } catch {
            return [pscustomobject]@{Status='BlockedUnresolved';Durable=$false;Restored=$false;Reason=('Terminal finalization and durable blocker both failed: '+$finalizeFailure+'; '+$_.Exception.Message);Outcome='OutcomeUnknown'}
        }
    }
}
