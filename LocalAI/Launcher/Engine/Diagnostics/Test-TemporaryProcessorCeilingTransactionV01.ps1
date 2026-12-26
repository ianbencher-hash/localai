[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$WorkspaceRoot)

Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$WorkspaceRoot=[System.IO.Path]::GetFullPath($WorkspaceRoot)
$script:Checks=New-Object System.Collections.ArrayList

# This fake type is loaded before the production transaction script. The
# production initializer detects the existing type and never P/Invokes Windows.
if (-not ('LocalAI.PowerPlanNative' -as [type])) {
    Add-Type -Language CSharp -TypeDefinition @'
using System;
namespace LocalAI {
    public static class PowerPlanNative {
        public static uint AC = 100;
        public static uint DC = 90;
        public static bool ThrowNextDCWrite = false;
        public static Guid Scheme = new Guid("11111111-2222-3333-4444-555555555555");
        public static Guid GetActiveScheme() { return Scheme; }
        public static uint ReadAC(Guid scheme) { if (scheme != Scheme) throw new InvalidOperationException("Unexpected scheme"); return AC; }
        public static uint ReadDC(Guid scheme) { if (scheme != Scheme) throw new InvalidOperationException("Unexpected scheme"); return DC; }
        public static void WriteAC(Guid scheme, uint value) { if (scheme != Scheme) throw new InvalidOperationException("Unexpected scheme"); AC=value; }
        public static void WriteDC(Guid scheme, uint value) {
            if (scheme != Scheme) throw new InvalidOperationException("Unexpected scheme");
            if (ThrowNextDCWrite) { ThrowNextDCWrite=false; throw new InvalidOperationException("Injected DC write failure"); }
            DC=value;
        }
        public static void Activate(Guid scheme) { if (scheme != Scheme) throw new InvalidOperationException("Unexpected scheme"); }
        public static void Reset(uint ac, uint dc) { AC=ac; DC=dc; ThrowNextDCWrite=false; }
    }
}
'@ -ErrorAction Stop | Out-Null
}

function Add-Check([string]$Name,[bool]$Passed,[string]$Detail='') {
    [void]$script:Checks.Add([pscustomobject]@{Name=$Name;Passed=$Passed;Detail=$Detail})
    if (-not $Passed) { Write-Host ('[FAIL] '+$Name+' - '+$Detail) -ForegroundColor Red }
    else { Write-Host ('[PASS] '+$Name) -ForegroundColor Green }
}
function Write-LocalAIJsonAtomically {
    param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)]$InputObject,[int]$Depth=12)
    $directory=Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $directory -PathType Container)) { New-Item -ItemType Directory -Path $directory -Force | Out-Null }
    $json=ConvertTo-Json -InputObject $InputObject -Depth $Depth
    [System.IO.File]::WriteAllText($Path,$json,(New-Object System.Text.UTF8Encoding($false)))
}
$engine=Join-Path $WorkspaceRoot 'Launcher\Engine\Compute\TemporaryProcessorCeiling.ps1'
if (-not (Test-Path -LiteralPath $engine -PathType Leaf)) { throw ('Processor ceiling engine missing: '+$engine) }
. $engine

$tempRoot=Join-Path ([System.IO.Path]::GetTempPath()) ('LocalAI_TemporaryProcessorCeiling_Test_'+[Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tempRoot -Force | Out-Null
try {
    # Positive apply/restore transaction: exact original AC and DC values return.
    [LocalAI.PowerPlanNative]::Reset(100,90)
    $applied=Start-LocalAITemporaryProcessorCeiling -WorkspaceRoot $tempRoot -MaximumPerformancePercent 80
    $journal=Get-LocalAITemporaryProcessorCeilingJournalPath -WorkspaceRoot $tempRoot
    Add-Check 'Temporary cap writes bounded AC/DC percentages and a journal' ($applied.Status -eq 'Applied' -and [LocalAI.PowerPlanNative]::AC -eq 80 -and [LocalAI.PowerPlanNative]::DC -eq 80 -and (Test-Path -LiteralPath $journal -PathType Leaf)) ($applied | ConvertTo-Json -Compress)
    $restored=Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $tempRoot
    Add-Check 'Normal restore returns exact original AC/DC values' ($restored.Status -eq 'Restored' -and [LocalAI.PowerPlanNative]::AC -eq 100 -and [LocalAI.PowerPlanNative]::DC -eq 90 -and -not (Test-Path -LiteralPath $journal -PathType Leaf)) ($restored | ConvertTo-Json -Compress)
    Add-Check 'Successful restore releases transaction lock' ($null -eq $script:LocalAIPowerCeilingLockStream) 'The transaction lock must not remain held after restore.'

    # A pre-existing lower ceiling must not be raised by the temporary cap.
    [LocalAI.PowerPlanNative]::Reset(65,55)
    $lower=Start-LocalAITemporaryProcessorCeiling -WorkspaceRoot $tempRoot -MaximumPerformancePercent 80
    Add-Check 'Existing lower AC/DC ceilings are retained, not relaxed' ([LocalAI.PowerPlanNative]::AC -eq 65 -and [LocalAI.PowerPlanNative]::DC -eq 55 -and $lower.AppliedAC -eq 65 -and $lower.AppliedDC -eq 55) ($lower | ConvertTo-Json -Compress)
    $lowerRestore=Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $tempRoot
    Add-Check 'Retained lower ceiling restore leaves exact values intact' ($lowerRestore.Status -eq 'Restored' -and [LocalAI.PowerPlanNative]::AC -eq 65 -and [LocalAI.PowerPlanNative]::DC -eq 55) ($lowerRestore | ConvertTo-Json -Compress)

    # Inject a DC write failure after the AC write, then verify automatic rollback.
    [LocalAI.PowerPlanNative]::Reset(100,90)
    [LocalAI.PowerPlanNative]::ThrowNextDCWrite=$true
    $applyFailed=$false
    try { $null=Start-LocalAITemporaryProcessorCeiling -WorkspaceRoot $tempRoot -MaximumPerformancePercent 80 } catch { $applyFailed=$_.Exception.Message -match 'exact original indexes were restored' }
    Add-Check 'Partial apply failure rolls back the first AC write' ($applyFailed -and [LocalAI.PowerPlanNative]::AC -eq 100 -and [LocalAI.PowerPlanNative]::DC -eq 90 -and -not (Test-Path -LiteralPath $journal -PathType Leaf)) ('ApplyFailed='+$applyFailed+'; AC='+[LocalAI.PowerPlanNative]::AC+'; DC='+[LocalAI.PowerPlanNative]::DC)
    Add-Check 'Failed apply rollback releases transaction lock' ($null -eq $script:LocalAIPowerCeilingLockStream) 'The lock must be released after automatic rollback.'

    # An external setting change is preserved and the recovery journal remains.
    [LocalAI.PowerPlanNative]::Reset(100,90)
    $null=Start-LocalAITemporaryProcessorCeiling -WorkspaceRoot $tempRoot -MaximumPerformancePercent 80
    [LocalAI.PowerPlanNative]::AC=72
    $externalRefused=$false
    try { $null=Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $tempRoot } catch { $externalRefused=$_.Exception.Message -match 'changed outside LocalAI' }
    Add-Check 'External AC change is never overwritten and journal is retained' ($externalRefused -and [LocalAI.PowerPlanNative]::AC -eq 72 -and [LocalAI.PowerPlanNative]::DC -eq 80 -and (Test-Path -LiteralPath $journal -PathType Leaf)) ('Refused='+$externalRefused+'; AC='+[LocalAI.PowerPlanNative]::AC+'; DC='+[LocalAI.PowerPlanNative]::DC)
    Add-Check 'External-change refusal releases transaction lock' ($null -eq $script:LocalAIPowerCeilingLockStream) 'Recovery journal remains available, but the exclusive lock is released.'
} finally {
    if ($null -ne $script:LocalAIPowerCeilingLockStream) { Exit-LocalAITemporaryProcessorCeilingLock }
    Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
}
$passed=@($script:Checks | Where-Object {$_.Passed}).Count
$failed=$script:Checks.Count-$passed
Write-Host ('Temporary processor ceiling synthetic transaction tests: PASS={0}; FAIL={1}' -f $passed,$failed)
if ($failed -gt 0) { exit 1 }
exit 0
