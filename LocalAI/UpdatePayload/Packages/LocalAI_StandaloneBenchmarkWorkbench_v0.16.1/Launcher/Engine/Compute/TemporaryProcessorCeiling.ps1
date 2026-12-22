# LocalAI temporary processor-performance ceiling transaction.
# Windows PowerShell 5.1 compatible. Does not use OmenMon write operations.
# The setting is a maximum performance percentage, not a watt/TDP limit.

$script:LocalAIPowerCeilingLockStream = $null
$script:LocalAIPowerCeilingLockPath = $null

function Initialize-LocalAIPowerPlanApi {
    if ('LocalAI.PowerPlanNative' -as [type]) { return }
    $source = @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
namespace LocalAI {
    public static class PowerPlanNative {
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
        [DllImport("powrprof.dll", SetLastError=false)]
        private static extern UInt32 PowerSetActiveScheme(IntPtr userRootPowerKey, ref Guid schemeGuid);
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
        public static UInt32 ReadAC(Guid scheme) {
            UInt32 value; Guid sub = ProcessorSubgroup; Guid setting = ProcessorMaximum;
            Check(PowerReadACValueIndex(IntPtr.Zero, ref scheme, ref sub, ref setting, out value), "PowerReadACValueIndex");
            return value;
        }
        public static UInt32 ReadDC(Guid scheme) {
            UInt32 value; Guid sub = ProcessorSubgroup; Guid setting = ProcessorMaximum;
            Check(PowerReadDCValueIndex(IntPtr.Zero, ref scheme, ref sub, ref setting, out value), "PowerReadDCValueIndex");
            return value;
        }
        public static void WriteAC(Guid scheme, UInt32 value) {
            Guid sub = ProcessorSubgroup; Guid setting = ProcessorMaximum;
            Check(PowerWriteACValueIndex(IntPtr.Zero, ref scheme, ref sub, ref setting, value), "PowerWriteACValueIndex");
        }
        public static void WriteDC(Guid scheme, UInt32 value) {
            Guid sub = ProcessorSubgroup; Guid setting = ProcessorMaximum;
            Check(PowerWriteDCValueIndex(IntPtr.Zero, ref scheme, ref sub, ref setting, value), "PowerWriteDCValueIndex");
        }
        public static void Activate(Guid scheme) {
            Check(PowerSetActiveScheme(IntPtr.Zero, ref scheme), "PowerSetActiveScheme");
        }
    }
}
'@
    Add-Type -TypeDefinition $source -Language CSharp -ErrorAction Stop | Out-Null
}

function Get-LocalAITemporaryProcessorCeilingJournalPath {
    param([Parameter(Mandatory=$true)][string]$WorkspaceRoot)
    return (Join-Path ([System.IO.Path]::GetFullPath($WorkspaceRoot)) 'Launcher\State\TemporaryProcessorCeiling.json')
}

function Get-LocalAITemporaryProcessorCeilingLockPath {
    param([Parameter(Mandatory=$true)][string]$WorkspaceRoot)
    return (Join-Path ([System.IO.Path]::GetFullPath($WorkspaceRoot)) 'Launcher\State\TemporaryProcessorCeiling.lock')
}

function Enter-LocalAITemporaryProcessorCeilingLock {
    param([Parameter(Mandatory=$true)][string]$WorkspaceRoot)
    if ($null -ne $script:LocalAIPowerCeilingLockStream) {
        throw 'This LocalAI process already owns the temporary processor-ceiling lock. Restore the active transaction before starting another.'
    }
    $path = Get-LocalAITemporaryProcessorCeilingLockPath -WorkspaceRoot $WorkspaceRoot
    $directory = Split-Path -Parent $path
    if (-not (Test-Path -LiteralPath $directory -PathType Container)) { New-Item -ItemType Directory -Path $directory -Force | Out-Null }
    $stream = $null
    try {
        # FileShare.None is released by Windows if LocalAI exits or crashes.
        # The small lock file itself is intentionally retained and reused.
        $stream = [System.IO.File]::Open($path,[System.IO.FileMode]::OpenOrCreate,[System.IO.FileAccess]::ReadWrite,[System.IO.FileShare]::None)
        $metadata = 'PID={0}; User={1}; Timestamp={2}' -f $PID,[Environment]::UserName,(Get-Date).ToString('o')
        $bytes = (New-Object System.Text.UTF8Encoding($false)).GetBytes($metadata)
        $stream.SetLength(0)
        $stream.Write($bytes,0,$bytes.Length)
        $stream.Flush()
        $script:LocalAIPowerCeilingLockStream = $stream
        $script:LocalAIPowerCeilingLockPath = $path
    } catch {
        if ($null -ne $stream) { try { $stream.Dispose() } catch { } }
        throw ('Could not acquire the exclusive processor-ceiling lock. Another LocalAI instance may be managing power settings. Details: ' + $_.Exception.Message)
    }
}

function Exit-LocalAITemporaryProcessorCeilingLock {
    if ($null -ne $script:LocalAIPowerCeilingLockStream) {
        try { $script:LocalAIPowerCeilingLockStream.Flush() } catch { }
        try { $script:LocalAIPowerCeilingLockStream.Dispose() } catch { }
    }
    $script:LocalAIPowerCeilingLockStream = $null
    $script:LocalAIPowerCeilingLockPath = $null
}

function Write-LocalAITemporaryProcessorCeilingJournal {
    param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)]$Journal)
    $directory = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $directory -PathType Container)) { New-Item -ItemType Directory -Path $directory -Force | Out-Null }
    $temporary = $Path + '.' + [Guid]::NewGuid().ToString('N') + '.tmp'
    $json = $Journal | ConvertTo-Json -Depth 12
    [System.IO.File]::WriteAllText($temporary, $json, (New-Object System.Text.UTF8Encoding($false)))
    try {
        if (Test-Path -LiteralPath $Path -PathType Leaf) { [System.IO.File]::Replace($temporary,$Path,$null) }
        else { [System.IO.File]::Move($temporary,$Path) }
        $readBack = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
        if ([int]$readBack.SchemaVersion -ne [int]$Journal.SchemaVersion -or [string]$readBack.OriginalSchemeGuid -ne [string]$Journal.OriginalSchemeGuid -or [UInt32]$readBack.OriginalAC -ne [UInt32]$Journal.OriginalAC -or [UInt32]$readBack.OriginalDC -ne [UInt32]$Journal.OriginalDC -or [UInt32]$readBack.AppliedAC -ne [UInt32]$Journal.AppliedAC -or [UInt32]$readBack.AppliedDC -ne [UInt32]$Journal.AppliedDC -or [string]$readBack.Status -ne [string]$Journal.Status) {
            throw 'Processor ceiling recovery journal readback mismatch; no new setting write may proceed.'
        }
    } finally { if (Test-Path -LiteralPath $temporary -PathType Leaf) { Remove-Item -LiteralPath $temporary -Force -ErrorAction SilentlyContinue } }
}

function Restore-LocalAITemporaryProcessorCeiling {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$WorkspaceRoot)
    if ($null -eq $script:LocalAIPowerCeilingLockStream) {
        Enter-LocalAITemporaryProcessorCeilingLock -WorkspaceRoot $WorkspaceRoot
    }
    $journalPath = Get-LocalAITemporaryProcessorCeilingJournalPath -WorkspaceRoot $WorkspaceRoot
    try {
        if (-not (Test-Path -LiteralPath $journalPath -PathType Leaf)) {
            return [pscustomobject]@{Status='NotActive';Message='No temporary processor ceiling recovery journal exists.'}
        }
        Initialize-LocalAIPowerPlanApi
        $journal = Get-Content -LiteralPath $journalPath -Raw -Encoding UTF8 | ConvertFrom-Json
        if ([int]$journal.SchemaVersion -ne 1 -or [string]::IsNullOrWhiteSpace([string]$journal.OriginalSchemeGuid)) { throw 'Processor ceiling recovery journal is invalid. It was preserved and no power settings were changed.' }
        if ([string]$journal.Status -notin @('Prepared','Applied')) { throw 'Processor ceiling recovery journal has an unsupported transaction status. It was preserved and no power settings were changed.' }
        if ([string]::IsNullOrWhiteSpace([string]$journal.WorkspaceRoot) -or -not [string]::Equals([System.IO.Path]::GetFullPath([string]$journal.WorkspaceRoot).TrimEnd('\'),[System.IO.Path]::GetFullPath($WorkspaceRoot).TrimEnd('\'),[System.StringComparison]::OrdinalIgnoreCase)) { throw 'Processor ceiling journal belongs to a different workspace. It was preserved and no power settings were changed.' }
        if ([string]$journal.MachineName -ne [string]$env:COMPUTERNAME -or [string]$journal.UserName -ne [string][Environment]::UserName) { throw 'Processor ceiling journal belongs to a different machine or user. It was preserved and no power settings were changed.' }
        if ([string]$journal.SettingGuid -ne 'bc5038f7-23e0-4960-96da-33abaf5935ec' -or [string]$journal.SubgroupGuid -ne '54533251-82be-4824-96c1-47b60b740d00') { throw 'Processor ceiling journal targets an unexpected power setting. It was preserved and no power settings were changed.' }
        if ([int]$journal.RequestedMaximumPerformancePercent -lt 20 -or [int]$journal.RequestedMaximumPerformancePercent -gt 99) { throw 'Processor ceiling journal contains an invalid requested percentage. It was preserved.' }
        $scheme = [Guid]::Empty
        if (-not [Guid]::TryParse([string]$journal.OriginalSchemeGuid,[ref]$scheme)) { throw 'Processor ceiling recovery journal contains an invalid power-scheme GUID. It was preserved.' }
        foreach ($field in @('OriginalAC','OriginalDC','AppliedAC','AppliedDC')) {
            if ($null -eq $journal.PSObject.Properties[$field]) { throw ('Processor ceiling recovery journal is missing ' + $field + '. It was preserved.') }
        }
        $originalAC = [UInt32]$journal.OriginalAC; $originalDC = [UInt32]$journal.OriginalDC
        $appliedAC = [UInt32]$journal.AppliedAC; $appliedDC = [UInt32]$journal.AppliedDC
        foreach ($value in @($originalAC,$originalDC,$appliedAC,$appliedDC)) { if ($value -gt 100) { throw 'Processor ceiling recovery journal contains an out-of-range index. It was preserved.' } }
        $expectedAppliedAC = [UInt32][Math]::Min([double]$originalAC,[double][int]$journal.RequestedMaximumPerformancePercent)
        $expectedAppliedDC = [UInt32][Math]::Min([double]$originalDC,[double][int]$journal.RequestedMaximumPerformancePercent)
        if ($appliedAC -ne $expectedAppliedAC -or $appliedDC -ne $expectedAppliedDC) { throw 'Processor ceiling journal values do not match the recorded originals and requested ceiling. It was preserved.' }

        $currentAC = [LocalAI.PowerPlanNative]::ReadAC($scheme)
        $currentDC = [LocalAI.PowerPlanNative]::ReadDC($scheme)
        $writeAC = $false; $writeDC = $false
        if ($currentAC -eq $originalAC) { $writeAC = $false }
        elseif ($currentAC -eq $appliedAC) { $writeAC = $true }
        else { throw ('AC processor ceiling changed outside LocalAI (current={0}, expected temporary={1}, original={2}). No overwrite was performed; recovery journal retained.' -f $currentAC,$appliedAC,$originalAC) }
        if ($currentDC -eq $originalDC) { $writeDC = $false }
        elseif ($currentDC -eq $appliedDC) { $writeDC = $true }
        else { throw ('DC processor ceiling changed outside LocalAI (current={0}, expected temporary={1}, original={2}). No overwrite was performed; recovery journal retained.' -f $currentDC,$appliedDC,$originalDC) }

        if ($writeAC) {
            $preRestoreAC = [LocalAI.PowerPlanNative]::ReadAC($scheme)
            if ($preRestoreAC -ne $appliedAC) { throw ('AC processor ceiling changed during restoration (current={0}, expected temporary={1}). No overwrite was performed; recovery journal retained.' -f $preRestoreAC,$appliedAC) }
            [LocalAI.PowerPlanNative]::WriteAC($scheme,$originalAC)
        }
        if ($writeDC) {
            $preRestoreDC = [LocalAI.PowerPlanNative]::ReadDC($scheme)
            if ($preRestoreDC -ne $appliedDC) { throw ('DC processor ceiling changed during restoration (current={0}, expected temporary={1}). No overwrite was performed; recovery journal retained.' -f $preRestoreDC,$appliedDC) }
            [LocalAI.PowerPlanNative]::WriteDC($scheme,$originalDC)
        }
        $verifyAC = [LocalAI.PowerPlanNative]::ReadAC($scheme)
        $verifyDC = [LocalAI.PowerPlanNative]::ReadDC($scheme)
        if ($verifyAC -ne $originalAC -or $verifyDC -ne $originalDC) { throw ('Processor ceiling restoration readback failed (AC={0}; DC={1}). Journal retained.' -f $verifyAC,$verifyDC) }

        # Do not switch the user back to a power plan they deliberately changed.
        # Re-activate only when the recorded plan is still active and a value changed.
        if (($writeAC -or $writeDC) -and [LocalAI.PowerPlanNative]::GetActiveScheme() -eq $scheme) {
            if ([LocalAI.PowerPlanNative]::GetActiveScheme() -eq $scheme) { [LocalAI.PowerPlanNative]::Activate($scheme) }
        }
        Remove-Item -LiteralPath $journalPath -Force
        return [pscustomobject]@{Status='Restored';Message=('Restored and verified original processor maximum-performance indexes: AC={0}; DC={1}.' -f $originalAC,$originalDC);OriginalSchemeGuid=$scheme.ToString();AC=$verifyAC;DC=$verifyDC}
    } finally {
        # The process lock is released on success and failure. On failure the
        # recovery journal remains, and a later launcher start can retry safely.
        Exit-LocalAITemporaryProcessorCeilingLock
    }
}

function Start-LocalAITemporaryProcessorCeiling {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$WorkspaceRoot,[Parameter(Mandatory=$true)][ValidateRange(20,99)][int]$MaximumPerformancePercent)
    Enter-LocalAITemporaryProcessorCeilingLock -WorkspaceRoot $WorkspaceRoot
    $journalPath = Get-LocalAITemporaryProcessorCeilingJournalPath -WorkspaceRoot $WorkspaceRoot
    try {
        if (Test-Path -LiteralPath $journalPath -PathType Leaf) {
            $recovery = Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $WorkspaceRoot
            if ($recovery.Status -ne 'Restored') { throw 'A prior processor-ceiling transaction could not be recovered. A new temporary cap is blocked.' }
            Enter-LocalAITemporaryProcessorCeilingLock -WorkspaceRoot $WorkspaceRoot
        }
        Initialize-LocalAIPowerPlanApi
        $scheme = [LocalAI.PowerPlanNative]::GetActiveScheme()
        $originalAC = [LocalAI.PowerPlanNative]::ReadAC($scheme)
        $originalDC = [LocalAI.PowerPlanNative]::ReadDC($scheme)
        if ($originalAC -gt 100 -or $originalDC -gt 100) { throw 'Windows returned an out-of-range processor performance index. No changes were made.' }
        # Never relax a lower ceiling that was already in place.
        $appliedAC = [UInt32][Math]::Min([double]$originalAC,[double]$MaximumPerformancePercent)
        $appliedDC = [UInt32][Math]::Min([double]$originalDC,[double]$MaximumPerformancePercent)
        $journal = [pscustomobject]@{
            SchemaVersion=1;Status='Prepared';CreatedAt=(Get-Date).ToString('o');AppliedAt=$null;MachineName=$env:COMPUTERNAME;UserName=[Environment]::UserName;WorkspaceRoot=[System.IO.Path]::GetFullPath($WorkspaceRoot)
            OriginalSchemeGuid=$scheme.ToString();OriginalAC=[UInt32]$originalAC;OriginalDC=[UInt32]$originalDC
            AppliedAC=$appliedAC;AppliedDC=$appliedDC;RequestedMaximumPerformancePercent=[int]$MaximumPerformancePercent
            SettingGuid='bc5038f7-23e0-4960-96da-33abaf5935ec';SubgroupGuid='54533251-82be-4824-96c1-47b60b740d00'
            Meaning='Temporary maximum processor performance percentage; not a watt or package-power limit.'
        }
        # Persist exact originals before the first system setting write.
        Write-LocalAITemporaryProcessorCeilingJournal -Path $journalPath -Journal $journal
        try {
            if ($appliedAC -ne $originalAC) {
                $preApplyAC = [LocalAI.PowerPlanNative]::ReadAC($scheme)
                if ($preApplyAC -ne $originalAC) { throw ('AC processor ceiling changed after the journal was written (current={0}, original={1}). LocalAI will not overwrite it.' -f $preApplyAC,$originalAC) }
                [LocalAI.PowerPlanNative]::WriteAC($scheme,$appliedAC)
            }
            if ($appliedDC -ne $originalDC) {
                $preApplyDC = [LocalAI.PowerPlanNative]::ReadDC($scheme)
                if ($preApplyDC -ne $originalDC) { throw ('DC processor ceiling changed after the journal was written (current={0}, original={1}). LocalAI will not overwrite it.' -f $preApplyDC,$originalDC) }
                [LocalAI.PowerPlanNative]::WriteDC($scheme,$appliedDC)
            }
            $activeBeforeApply = [LocalAI.PowerPlanNative]::GetActiveScheme()
            if ($activeBeforeApply -ne $scheme) { throw 'The active Windows power plan changed while the temporary ceiling was being prepared. LocalAI will restore the recorded plan values and will not switch the active plan.' }
            if ($appliedAC -ne $originalAC -or $appliedDC -ne $originalDC) { [LocalAI.PowerPlanNative]::Activate($scheme) }
            $activeAfterApply = [LocalAI.PowerPlanNative]::GetActiveScheme()
            if ($activeAfterApply -ne $scheme) { throw 'The active Windows power plan changed during application. LocalAI will roll back the recorded plan values.' }
            $verifyAC = [LocalAI.PowerPlanNative]::ReadAC($scheme)
            $verifyDC = [LocalAI.PowerPlanNative]::ReadDC($scheme)
            if ($verifyAC -ne $appliedAC -or $verifyDC -ne $appliedDC) { throw ('Temporary processor ceiling readback mismatch (AC={0}; DC={1}).' -f $verifyAC,$verifyDC) }
            $journal.Status='Applied'; $journal.AppliedAt=(Get-Date).ToString('o')
            Write-LocalAITemporaryProcessorCeilingJournal -Path $journalPath -Journal $journal
            return [pscustomobject]@{Status='Applied';RequestedPercent=$MaximumPerformancePercent;AppliedAC=$appliedAC;AppliedDC=$appliedDC;OriginalAC=$originalAC;OriginalDC=$originalDC;SchemeGuid=$scheme.ToString();JournalPath=$journalPath}
        } catch {
            $applyError = $_.Exception.Message
            try {
                $restoreResult = Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $WorkspaceRoot
                if ($restoreResult.Status -ne 'Restored') { throw 'Rollback did not report Restored.' }
            } catch { throw ('Could not apply temporary processor ceiling: {0}. Automatic rollback also failed: {1}. The recovery journal remains at {2}.' -f $applyError,$_.Exception.Message,$journalPath) }
            throw ('Could not apply temporary processor ceiling; exact original indexes were restored: ' + $applyError)
        }
    } catch {
        # If no journal exists, nothing changed and releasing the lock is safe.
        if (Test-Path -LiteralPath $journalPath -PathType Leaf) {
            # A failed rollback leaves the journal and exits with the lock released
            # by Restore. If we still own the lock here, release it before returning.
            Exit-LocalAITemporaryProcessorCeilingLock
        } else {
            Exit-LocalAITemporaryProcessorCeilingLock
        }
        throw
    }
}
