# QC Targeted Follow-up 02 â€” LocalAI source and state recovery

Collected UTC: 2026-12-27T18:40:51.9353040Z
WorkspaceRoot: `C:\LocalAI`
Collection mode: fixed-path, read-only collection. No recursive workspace scan was performed.

## Collection totals
- Source files collected: 26
- Runtime-state files collected: 2
- Requested paths missing: 3

## File inventory
The companion `source_inventory.csv` contains relative path, category, file size, last-write UTC timestamp and SHA-256 for every requested path, including missing paths.

| Category | Found |
|---|---:|
| Source | 26 |
| State | 2 |
| Missing requested paths | 3 |

## Runtime-state identity summaries
State JSON contents are copied to the ZIP for private QC inspection. Only identity fields and file hashes are printed here; job bodies and run detail arrays are not expanded.

### `Launcher\State\ExecutionCampaign_v0.5.json`
- Bytes: 150795
- SHA-256: `dacae5f3181ff6d107c7417d361c3b45a064374f00139e4a752962d52301fd71`
- SchemaVersion: 1
- CampaignId: LocalAI_Execution_Campaign_v0.5
- CampaignVersion: 0.5.0
- Status: Prepared
- ManifestSHA256: 644de90c5cbf8c664638dde25a79501f911794c6f98b9ecd6a496df20dfbc894
- RunnerSHA256: bd459e3727fca0e07eb98372ab2dc38dee8b2c35ecd0620eca6eec184da9b1d5
- CreatedAt: 2026-12-26T04:24:47.9935514+01:00
- UpdatedAt: 2026-12-26T04:24:47.9946143+01:00
- ExecutionPolicy: ConcurrentGenerations=1; FreshRequestPerJob=True; CheckpointAfterEachJob=True; AppendOnlyRunEvidence=True; ContinueApprovedLanes=True; ProcessorMaximumPerformanceCeilingPercent=80; RestoreExactPriorProcessorCeiling=True
- JobsCount: 72

### `Launcher\State\PipelineBenchmarkCampaign_v0160.json`
- Bytes: 50087
- SHA-256: `635f295a60bdf991ca9689b7926370f132f3ab2c55442596f010b0420ea49bbc`
- SchemaVersion: 1
- CampaignId: Matched_MultiModel_Support_Pilot_v0160
- Status: CompletedWithFailures
- ManifestSHA256: e7ed628167651996d810ce4b65bb85913b3476a75c72e36e8122312fef3b2284
- ManifestPath: C:\LocalAI\Config\Benchmarks\Pipelines\Matched_MultiModel_Support_Pilot_v0160.json
- CreatedAt: 2026-12-25T14:21:17.4611602+01:00
- UpdatedAt: 2026-12-25T14:46:24.2853705+01:00
- JobsCount: 18

## Missing requested files
- `Launcher\Modules\ExecutionCampaignCenter\module.json`
- `Launcher\Modules\ExecutionCampaignCenter\run.ps1`
- `Launcher\Modules\Qwen35Inference\Qwen36SemanticCampaign.ps1`

## Source text bundle
The following source/configuration files are embedded verbatim for review. Runtime state files are deliberately omitted from this text section.

### `Start_LocalAI.bat`
```batch
@echo off
setlocal
rem Do not pass %~dp0 as a quoted PowerShell argument: it ends in a backslash,
rem which can interfere with Windows command-line quote parsing.
set "LAUNCHER_SCRIPT=%~dp0Launcher\Core\Launcher.ps1"
if not exist "%LAUNCHER_SCRIPT%" (
  echo LocalAI launcher core was not found.
  echo Expected: %LAUNCHER_SCRIPT%
  echo Extract the complete package into C:\LocalAI.
  pause
  exit /b 2
)
cd /d "%~dp0"
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%LAUNCHER_SCRIPT%"
set "EXITCODE=%ERRORLEVEL%"
if not "%EXITCODE%"=="0" (
  echo.
  echo Launcher exited with code %EXITCODE%.
  pause
)
endlocal & exit /b %EXITCODE%
```

### `Launcher\Core\Launcher.ps1`
```powershell
[CmdletBinding()]
param(
    [string]$WorkspaceRoot = ''
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

# Derive the workspace from this script's location by default. The BAT entry
# point intentionally does not pass %~dp0 as a quoted argument because that
# path ends in a backslash and can be misparsed by Windows command-line quoting.
$derivedWorkspaceRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..'))
if ([string]::IsNullOrWhiteSpace($WorkspaceRoot)) {
    $WorkspaceRoot = $derivedWorkspaceRoot
} else {
    # Also tolerate a manually supplied path surrounded by literal quotes.
    $WorkspaceRoot = $WorkspaceRoot.Trim()
    if ($WorkspaceRoot.Length -ge 2 -and $WorkspaceRoot.StartsWith('"') -and $WorkspaceRoot.EndsWith('"')) {
        $WorkspaceRoot = $WorkspaceRoot.Substring(1, $WorkspaceRoot.Length - 2)
    }
    if ([string]::IsNullOrWhiteSpace($WorkspaceRoot)) {
        throw 'WorkspaceRoot was supplied but is empty after path normalisation.'
    }
    $WorkspaceRoot = [System.IO.Path]::GetFullPath($WorkspaceRoot)
}

$moduleRoot = Join-Path $WorkspaceRoot 'Launcher\Modules'
$logRoot = Join-Path $WorkspaceRoot 'Logs\Launcher'
$stateRoot = Join-Path $WorkspaceRoot 'Launcher\State'
foreach ($path in @($moduleRoot, $logRoot, $stateRoot)) {
    if (-not (Test-Path -LiteralPath $path -PathType Container)) {
        New-Item -ItemType Directory -Path $path -Force | Out-Null
    }
}

$script:LogFile = Join-Path $logRoot 'launcher.log'

function Write-LauncherLog {
    param([string]$Message)
    $line = '{0}  {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message
    try { Add-Content -LiteralPath $script:LogFile -Value $line -Encoding UTF8 } catch { }
}

function Test-PathInsideDirectory {
    param([string]$Parent, [string]$Candidate)
    $parentFull = [System.IO.Path]::GetFullPath($Parent).TrimEnd('\') + '\'
    $candidateFull = [System.IO.Path]::GetFullPath($Candidate)
    return $candidateFull.StartsWith($parentFull, [System.StringComparison]::OrdinalIgnoreCase)
}

function Get-DiscoveredModules {
    $items = @()
    if (-not (Test-Path -LiteralPath $moduleRoot -PathType Container)) { return $items }

    foreach ($folder in (Get-ChildItem -LiteralPath $moduleRoot -Directory -ErrorAction SilentlyContinue | Sort-Object Name)) {
        $manifestPath = Join-Path $folder.FullName 'module.json'
        if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) { continue }

        try {
            $manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
            $propertyNames = @($manifest.PSObject.Properties | ForEach-Object { $_.Name })

            # Optional manifest properties must be checked before access because
            # this launcher runs under StrictMode. Older modules may omit them.
            if (($propertyNames -contains 'Enabled') -and $manifest.Enabled -eq $false) { continue }

            $moduleId = ''
            $moduleName = ''
            $entryPoint = ''
            if ($propertyNames -contains 'Id') { $moduleId = [string]$manifest.Id }
            if ($propertyNames -contains 'Name') { $moduleName = [string]$manifest.Name }
            if ($propertyNames -contains 'EntryPoint') { $entryPoint = [string]$manifest.EntryPoint }

            if ([string]::IsNullOrWhiteSpace($moduleId) -or
                [string]::IsNullOrWhiteSpace($moduleName) -or
                [string]::IsNullOrWhiteSpace($entryPoint)) {
                throw 'Manifest requires Id, Name and EntryPoint.'
            }

            # This legacy workbench has its own v0.17.0 cooldown/nightly lifecycle.
            # Keep its files and evidence installed, but remove it from the current
            # launcher menu so users enter through the current Benchmark Campaigns module.
            if ([string]::Equals($moduleId,'standalone-model-benchmarks',[System.StringComparison]::OrdinalIgnoreCase)) {
                Write-LauncherLog 'Hidden legacy standalone benchmark workbench from the visible module menu; files preserved.'
                continue
            }

            $entryPath = [System.IO.Path]::GetFullPath((Join-Path $folder.FullName $entryPoint))
            if (-not (Test-PathInsideDirectory -Parent $folder.FullName -Candidate $entryPath)) {
                throw 'EntryPoint must remain inside its module folder.'
            }
            if (-not (Test-Path -LiteralPath $entryPath -PathType Leaf)) {
                throw ('EntryPoint not found: {0}' -f $entryPoint)
            }

            $requiredPaths = @()
            if (($propertyNames -contains 'RequiredPaths') -and $null -ne $manifest.RequiredPaths) {
                $requiredPaths = @($manifest.RequiredPaths)
            }
            $missing = @()
            foreach ($required in $requiredPaths) {
                if ([string]::IsNullOrWhiteSpace([string]$required)) { continue }
                $requiredPath = Join-Path $WorkspaceRoot ([string]$required)
                if (-not (Test-Path -LiteralPath $requiredPath)) { $missing += [string]$required }
            }

            $description = ''
            if (($propertyNames -contains 'Description') -and $null -ne $manifest.Description) {
                $description = [string]$manifest.Description
            }
            $order = 100
            if (($propertyNames -contains 'Order') -and $null -ne $manifest.Order) {
                $order = [int]$manifest.Order
            }

            $status = 'Ready'
            if ($missing.Count -gt 0) { $status = 'Needs setup: ' + ($missing -join ', ') }

            $items += [pscustomobject]@{
                Id = $moduleId
                Name = $moduleName
                Description = $description
                Order = $order
                Folder = $folder.FullName
                EntryPoint = $entryPath
                Status = $status
            }
        }
        catch {
            Write-LauncherLog ('Skipped invalid module {0}: {1}' -f $folder.Name, $_.Exception.Message)
            Write-Host ('[!] Module folder skipped: {0} ({1})' -f $folder.Name, $_.Exception.Message) -ForegroundColor Yellow
        }
    }
    return @($items | Sort-Object Order, Name)
}

function Show-WorkspaceSummary {
    $modelsPath = Join-Path $WorkspaceRoot 'Models\GGUF'
    $modelCount = 0
    if (Test-Path -LiteralPath $modelsPath -PathType Container) {
        $modelCount = @(Get-ChildItem -LiteralPath $modelsPath -Filter '*.gguf' -File -Recurse -ErrorAction SilentlyContinue | Where-Object { $_.BaseName -notmatch '^(?i)mmproj' }).Count
    }
    Write-Host ''
    Write-Host 'Workspace status' -ForegroundColor Cyan
    Write-Host ('  Root:   {0}' -f $WorkspaceRoot)
    Write-Host ('  Models: {0} GGUF file(s) detected under Models\GGUF' -f $modelCount)
    Write-Host ('  Logs:   {0}' -f $logRoot)
    Write-Host ''
}

# Recover an interrupted temporary processor-ceiling transaction before module discovery.
# The journal contains the exact original AC/DC indexes. No power setting is modified
# when no journal exists; failures are logged and remain visible during this session.
$script:PowerCeilingRecoveryWarning = ''
$powerCeilingEnginePath = Join-Path $WorkspaceRoot 'Launcher\Engine\Compute\TemporaryProcessorCeiling.ps1'
$powerCeilingJournalPath = Join-Path $WorkspaceRoot 'Launcher\State\TemporaryProcessorCeiling.json'
if ((Test-Path -LiteralPath $powerCeilingEnginePath -PathType Leaf) -and (Test-Path -LiteralPath $powerCeilingJournalPath -PathType Leaf)) {
    try {
        . $powerCeilingEnginePath
        $recoveryResult = Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $WorkspaceRoot
        Write-LauncherLog ('Temporary processor ceiling recovery: {0} | {1}' -f $recoveryResult.Status,$recoveryResult.Message)
    } catch {
        $script:PowerCeilingRecoveryWarning = $_.Exception.Message
        Write-LauncherLog ('WARNING: temporary processor ceiling recovery requires attention: {0}' -f $script:PowerCeilingRecoveryWarning)
        Write-Host ''
        Write-Host 'WARNING: LocalAI found an unfinished temporary processor-performance change.' -ForegroundColor Red
        Write-Host $script:PowerCeilingRecoveryWarning -ForegroundColor Yellow
        Write-Host 'The recovery journal has been preserved. No guessed power values were written.' -ForegroundColor Yellow
        [void](Read-Host 'Press Enter to continue to the launcher')
    }
}

Write-LauncherLog ('Launcher started. Workspace={0}' -f $WorkspaceRoot)

try {
    while ($true) {
        Clear-Host
        Write-Host '============================================================' -ForegroundColor DarkCyan
        Write-Host '                 LOCALAI ENVIRONMENT' -ForegroundColor Cyan
        Write-Host '============================================================' -ForegroundColor DarkCyan
        Write-Host ('Workspace: {0}' -f $WorkspaceRoot) -ForegroundColor DarkGray
        if (-not [string]::IsNullOrWhiteSpace($script:PowerCeilingRecoveryWarning)) { Write-Host 'POWER CEILING RECOVERY NEEDS ATTENTION. See launcher log and recovery journal.' -ForegroundColor Red }
        Write-Host ''

        $modules = @(Get-DiscoveredModules)
        if ($modules.Count -eq 0) {
            Write-Host 'No valid modules were discovered.' -ForegroundColor Yellow
            Write-Host ('Add a module folder containing module.json under: {0}' -f $moduleRoot) -ForegroundColor DarkGray
        } else {
            for ($i = 0; $i -lt $modules.Count; $i++) {
                $number = $i + 1
                $module = $modules[$i]
                Write-Host (' {0,2}. {1}' -f $number, $module.Name) -ForegroundColor White
                Write-Host ('     {0}' -f $module.Description) -ForegroundColor DarkGray
                $statusColor = 'Green'
                if ($module.Status -ne 'Ready') { $statusColor = 'Yellow' }
                Write-Host ('     Status: {0}' -f $module.Status) -ForegroundColor $statusColor
            }
        }

        Write-Host ''
        Write-Host '  I. Workspace summary'
        Write-Host '  R. Refresh module discovery'
        Write-Host '  0. Exit'
        Write-Host ''
        $choice = Read-Host 'Select an option'

        if ($choice -eq '0') { break }
        if ($choice -match '^(?i)r$') { continue }
        if ($choice -match '^(?i)i$') {
            Show-WorkspaceSummary
            [void](Read-Host 'Press Enter to return')
            continue
        }
        if ($choice -match '^\d+$') {
            $index = [int]$choice - 1
            if ($index -ge 0 -and $index -lt $modules.Count) {
                $selected = $modules[$index]
                Write-LauncherLog ('Selected module {0}' -f $selected.Id)
                try {
                    & $selected.EntryPoint -WorkspaceRoot $WorkspaceRoot -ModuleRoot $selected.Folder
                }
                catch {
                    Write-LauncherLog ('Module {0} failed: {1}' -f $selected.Id, $_.Exception.Message)
                    Write-Host ''
                    Write-Host ('Module error: {0}' -f $_.Exception.Message) -ForegroundColor Red
                    [void](Read-Host 'Press Enter to return to the main menu')
                }
                continue
            }
        }
        Write-Host 'Invalid selection.' -ForegroundColor Yellow
        Start-Sleep -Milliseconds 800
    }
}
catch {
    Write-LauncherLog ('Fatal launcher error: {0}' -f $_.Exception.Message)
    Write-Host ('Fatal launcher error: {0}' -f $_.Exception.Message) -ForegroundColor Red
    [void](Read-Host 'Press Enter to close')
    exit 1
}

Write-LauncherLog 'Launcher exited normally.'
```

### `Launcher\Modules\BenchmarkCampaigns\module.json`
```json
{
  "Id": "benchmark-campaign-center",
  "Name": "Benchmark Campaign Center",
  "Description": "Start or resume the current matched support-model pilot: 18 matched pipeline jobs and 51 serial model-stage generations. This is separate from normal pipelines.",
  "EntryPoint": "run.ps1",
  "Enabled": true,
  "Order": 17,
  "Version": "0.1.0",
  "RequiredPaths": [
    "Launcher\\Modules\\PipelineRunner\\run.ps1",
    "Config\\Benchmarks\\Pipelines\\Matched_MultiModel_Support_Pilot_v0160.json",
    "Config\\Pipelines\\Pilot_Kestrel_GemmaControl_v0160.json",
    "Config\\Pipelines\\Pilot_Kestrel_PhiSpecialists_v0160.json",
    "Config\\Pipelines\\Pilot_Causal_GemmaDirect_v0160.json",
    "Config\\Pipelines\\Pilot_Causal_DeepSeekTraceGemma_v0160.json",
    "Config\\Pipelines\\Pilot_Semantic_GemmaDirect_v0160.json",
    "Config\\Pipelines\\Pilot_Semantic_PhiGemma_v0160.json"
  ]
}
```

### `Launcher\Modules\BenchmarkCampaigns\run.ps1`
```powershell
[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$WorkspaceRoot,
    [Parameter(Mandatory=$true)][string]$ModuleRoot
)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$WorkspaceRoot=[System.IO.Path]::GetFullPath($WorkspaceRoot)
$pipelineModuleRoot=Join-Path $WorkspaceRoot 'Launcher\Modules\PipelineRunner'
$pipelineRunner=Join-Path $pipelineModuleRoot 'run.ps1'
if(-not (Test-Path -LiteralPath $pipelineRunner -PathType Leaf)){
    throw ('Pipeline Runner required by the current benchmark campaign is missing: '+$pipelineRunner)
}
Write-Host ''
Write-Host 'CURRENT BENCHMARK CAMPAIGN' -ForegroundColor Cyan
Write-Host 'Matched Multi-Scenario Support-Model Pilot' -ForegroundColor White
Write-Host '18 matched pipeline jobs | 51 serial model-stage generations' -ForegroundColor Green
Write-Host 'This is the current pipeline campaign. Qwen semantic batteries are separate and are not included here.' -ForegroundColor DarkGray
Write-Host ''
& $pipelineRunner -WorkspaceRoot $WorkspaceRoot -ModuleRoot $pipelineModuleRoot -OpenBenchmarkCampaign
```

### `Launcher\Modules\ExecutionCampaign\module.json`
```json
{
  "Id": "integrated-execution-campaign",
  "Name": "Integrated Benchmark and Execution Campaign",
  "Description": "Serial, checkpointed Qwen3.6/Qwen4 semantic pilots, gated 48-request matrices, 42-request legacy core, matched pipeline pilot and human review.",
  "EntryPoint": "run.ps1",
  "Enabled": true,
  "Order": 24,
  "Version": "0.5.0",
  "RequiredPaths": [
    "Launcher\\Engine\\Benchmarks\\ExecutionCampaignEngine.ps1",
    "Config\\Benchmarks\\ExecutionCampaign\\ExecutionCampaign_v0.5.json",
    "Config\\Benchmarks\\ExecutionCampaign\\Scenes\\BM-TRACE-001.json",
    "Config\\Benchmarks\\ExecutionCampaign\\SpeculativeEvidence\\GEMMA-G0-G5-MATCHED-BM-SYNTH-001.json",
    "Launcher\\Engine\\PipelineEngine.ps1",
    "Launcher\\Engine\\SelectedModelConfiguration.ps1",
    "Launcher\\Engine\\Compute\\ThermalPacing.ps1",
    "Launcher\\Engine\\Benchmarks\\StandaloneBenchmarkUtilities.ps1",
    "Launcher\\Engine\\Compute\\TemporaryProcessorCeiling.ps1",
    "Launcher\\Modules\\PipelineRunner\\run.ps1",
    "Launcher\\Modules\\RuntimeManager\\run.ps1",
    "Launcher\\Modules\\KoboldCpp\\run.ps1",
    "Launcher\\Modules\\Qwen35Inference\\RustingStrataLifecycle.ps1",
    "Launcher\\Modules\\Qwen35Inference\\Qwen4RustingStrataLifecycle.ps1"
  ]
}
```

### `Launcher\Modules\ExecutionCampaign\run.ps1`
```powershell
[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$WorkspaceRoot,[Parameter(Mandatory=$true)][string]$ModuleRoot)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$WorkspaceRoot=[System.IO.Path]::GetFullPath($WorkspaceRoot)
$enginePath=Join-Path $WorkspaceRoot 'Launcher\Engine\Benchmarks\ExecutionCampaignEngine.ps1'
if(-not(Test-Path -LiteralPath $enginePath -PathType Leaf)){throw 'Integrated Execution Campaign engine is missing.'}
. $enginePath -WorkspaceRoot $WorkspaceRoot

function Select-ECWinner {
    param([string]$ModelId)
    $model=Get-ECModelDefinition -ModelId $ModelId
    Write-Host ''
    Write-Host ('Primary-ladder conditions for '+$ModelId) -ForegroundColor Cyan
    for($i=0;$i -lt @($model.PrimaryConditions).Count;$i++){
        $condition=$model.PrimaryConditions[$i]
        Write-Host (' {0}. {1} | {2}' -f ($i+1),$condition.Id,(ConvertTo-Json -InputObject $condition.Parameters -Compress))
    }
    $choice=Read-Host 'Select the human-reviewed winner number (0 cancels)'
    if($choice -notmatch '^\d+$' -or [int]$choice -lt 1 -or [int]$choice -gt @($model.PrimaryConditions).Count){return}
    Release-ECWinnerCrossValidation -ModelId $ModelId -WinnerPresetId ([string]$model.PrimaryConditions[[int]$choice-1].Id)
}
function Invoke-ECReviewOne {
    $runId=Read-Host 'RunId to review (blank cancels)'
    if([string]::IsNullOrWhiteSpace($runId)){return}
    $state=Get-ECState
    $job=@($state.Jobs|Where-Object {$_.RunId -eq $runId})|Select-Object -First 1
    if($null -eq $job -or -not(Test-Path -LiteralPath $job.EvidencePath -PathType Leaf)){throw 'RunId not found in campaign evidence index.'}
    Write-Host ('Evidence file: '+$job.EvidencePath) -ForegroundColor DarkGray
    Start-Process -FilePath 'notepad.exe' -ArgumentList ('"'+$job.EvidencePath+'"')
    $decision=Read-Host 'Decision: APPROVE, HOLD or REJECT'
    if($decision -notin @('APPROVE','HOLD','REJECT')){Write-Host 'No review decision recorded.' -ForegroundColor Yellow;return}
    $comment=Read-Host 'Review comment (optional)'
    Set-ECJobReview -RunId $runId -Decision $decision -Comment $comment
}
function Invoke-ECResumeHeld {
    $modelId=Read-Host 'Exact ModelId'
    $sceneId=Read-Host 'Exact BenchmarkId'
    Resume-ECHeldLane -ModelId $modelId -SceneId $sceneId
}
function Invoke-ECReviewDistillOutcome {
    $state=Get-ECState
    $reviews=Get-ECProperty -Object $state -Name 'ComponentReviews' -Default $null
    $comparison=Get-ECProperty -Object $reviews -Name 'BM_DISTILL_COMPARISON' -Default $null
    if($null -eq $comparison -or -not(Test-Path -LiteralPath ([string]$comparison.EvidencePath) -PathType Leaf)){throw 'No BM-DISTILL comparison evidence is available.'}
    Write-Host ('Evidence: '+$comparison.EvidencePath) -ForegroundColor DarkGray
    Start-Process -FilePath 'notepad.exe' -ArgumentList ('"'+[string]$comparison.EvidencePath+'"')
    $quality=Read-Host 'Final quality: NON_INFERIOR, IMPROVED, REGRESSED or FAILED'
    $hard=[int](Read-Host 'Hard constraints retained [0-7]')
    $source=[int](Read-Host 'Source IDs retained [0-12]')
    $uncertainty=Read-Host 'Uncertainty retained? YES or NO'
    $helper=Read-Host 'Helper work correctness: PASS, PARTIAL or FAIL'
    $rederive=Read-Host 'Downstream re-derivation required? YES or NO'
    $repeated=Read-Host 'Downstream helper work repeated? YES or NO'
    $repairPrompt=[int](Read-Host 'Repair/verification prompt tokens (exact; 0 only if none)')
    $repairCompletion=[int](Read-Host 'Repair/verification completion tokens (exact; 0 only if none)')
    $context=Read-Host 'Context disposition: CONTEXT_RELIEF_WIN, NO_CONTEXT_RELIEF, NOT_MATERIAL or PENDING'
    $workload=Read-Host 'Workload disposition: WORKLOAD_RELIEF_WIN, NO_WORKLOAD_RELIEF or PENDING'
    $rationale=Read-Host 'Evidence-based rationale (required)'
    Set-ECDistillOutcomeReview -ComparisonRunId ([string]$comparison.RunId) -FinalQualityDisposition $quality -HardObligationCoverage $hard -SourceIdCoverage $source -UncertaintyRetention $uncertainty -HelperWorkCorrectness $helper -DownstreamReDerivationRequired $rederive -DownstreamHelperWorkRepeated $repeated -RepairVerificationPromptTokens $repairPrompt -RepairVerificationCompletionTokens $repairCompletion -ContextReliefDisposition $context -WorkloadReliefDisposition $workload -Rationale $rationale
}

function Invoke-ECReleaseKestrelDirectGemma {
    $rationale=Read-Host 'Why is the one-shot direct Gemma Kestrel comparator being released?'
    Release-ECKestrelDirectGemma -Rationale $rationale
}
function Invoke-ECReviewGemmaArchivedPair {
    $path=Join-Path $WorkspaceRoot 'Config\Benchmarks\ExecutionCampaign\SpeculativeEvidence\GEMMA-G0-G5-MATCHED-BM-SYNTH-001.json'
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw 'Archived G0/G5 matched-pair dossier is missing from the installed package.'}
    Start-Process -FilePath 'notepad.exe' -ArgumentList ('"'+$path+'"')
    $decision=Read-Host 'Decision: PROMISING_FOR_REFINEMENT, NO_FURTHER_TEST, REGRESSED or INSUFFICIENT_EVIDENCE'
    $rationale=Read-Host 'Human semantic-review rationale (required)'
    Set-ECGemmaArchivedPairReview -Decision $decision -Rationale $rationale
}
function Invoke-ECReleaseGemmaG4Viability {
    $rationale=Read-Host 'Why is the one-shot G4 viability retest being released?'
    Release-ECGemmaG4Viability -Rationale $rationale
}
function Show-ECMenu {
    Clear-Host
    Write-Host '============================================================' -ForegroundColor DarkCyan
    Write-Host '             INTEGRATED EXECUTION CAMPAIGN v0.5' -ForegroundColor Cyan
    Write-Host '============================================================' -ForegroundColor DarkCyan
    Show-ECCampaignStatus
    Write-Host '  1. Show/initialize campaign status'
    Write-Host '  2. Run Qwen3.6 seven-request semantic pilot'
    Write-Host '  3. Qualify Qwen4 exact GGUF + read-only PLE + RustingStrata 1.8.9'
    Write-Host '  4. Run Qwen4 seven-request semantic pilot'
    Write-Host '  5. Review and release Qwen3.6 48-request matrix'
    Write-Host '  6. Run released Qwen3.6 48-request matrix'
    Write-Host '  7. Review and release Qwen4 48-request matrix'
    Write-Host '  8. Run released Qwen4 48-request matrix'
    Write-Host '  9. Run approved legacy 42-request core (Gemma / Phi / Nemotron / DeepSeek trace)'
    Write-Host ' 10. Release conditional Nemotron six-request follow-up'
    Write-Host ' 11. Run released Nemotron conditional follow-up'
    Write-Host ' 12. Select Gemma winner for semantic cross-validation'
    Write-Host ' 13. Select Phi winner for semantic cross-validation'
    Write-Host ' 14. Run/resume the matched multi-model pipeline pilot'
    Write-Host ' 15. Export campaign review packet and open evidence folder'
    Write-Host ' 16. Review one run by RunId'
    Write-Host ' 17. Resume interrupted jobs'
    Write-Host ' 18. Resume one repaired model/scene lane'
    Write-Host ' 19. Run independent BM-TRACK and synthetic BM-ROUTE component pilots'
    Write-Host ' 20. Select BM-DISTILL helper after TRACK and v0.5 role-evidence review'
    Write-Host ' 21. Run selected BM-DISTILL packet candidate'
    Write-Host ' 22. Release direct/assisted Gemma comparison after packet approval'
    Write-Host ' 23. Run paired BM-DISTILL Gemma continuation'
    Write-Host ' 24. Record human-reviewed context/workload outcomes'
    Write-Host ' 25. Release one direct-Gemma Kestrel comparator (explicit rationale required)'
    Write-Host ' 26. Run the released one-shot direct-Gemma Kestrel comparator'
    Write-Host ' 27. Review archived matched Gemma G0 vs G5 BM-SYNTH evidence (no rerun)'
    Write-Host ' 28. Release one-shot G4 high-exploration viability retest (3072 context)'
    Write-Host ' 29. Run released one-shot G4 viability retest'
    Write-Host '  0. Return to the LocalAI launcher'
    Write-Host ''
}
while($true){
    Show-ECMenu
    $choice=Read-Host 'Select an option'
    try{
        switch($choice){
            '1'{Show-ECCampaignStatus;[void](Read-Host 'Press Enter to return')}
            '2'{Invoke-ECQwenPilot36;[void](Read-Host 'Press Enter to return')}
            '3'{Invoke-ECQwen4TechnicalQualification;[void](Read-Host 'Press Enter to return')}
            '4'{Invoke-ECQwenPilot4;[void](Read-Host 'Press Enter to return')}
            '5'{
                Write-Host 'Qwen3.6 release units require individual APPROVE and valid immutable evidence.'
                $unit=Read-Host 'Unit: BASELINE:BM-CHRON-001 / BASELINE:BM-SYNTH-001 / BASELINE:BM-WRITE-001 / BASELINE:BM-SEMANTIC-001 / PRESET-A / PRESET-B / PRESET-C'
                Release-ECQwenFullQueue -ModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -ReleaseUnit $unit
            }
            '6'{Invoke-ECQwenFull36;[void](Read-Host 'Press Enter to return')}
            '7'{Release-ECQwenFullQueue -ModelId 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS'}
            '8'{Invoke-ECQwenFull4;[void](Read-Host 'Press Enter to return')}
            '9'{
                # Legacy core eligibility is determined by its own queued jobs and runtime safeguards, not Qwen pilot review state.
                Invoke-ECLegacyCore
                [void](Read-Host 'Press Enter to return')
            }
            '10'{Release-ECNemotronConditional;[void](Read-Host 'Press Enter to return')}
            '11'{Invoke-ECLegacyPhase -Phase 'NEMOTRON_CONDITIONAL';[void](Read-Host 'Press Enter to return')}
            '12'{Select-ECWinner -ModelId 'Gemma-4-26B-A4B'}
            '13'{Select-ECWinner -ModelId 'Phi-4-mini-instruct'}
            '14'{
                Assert-ECNoQwenRuntime
                $pipeline=Join-Path $WorkspaceRoot 'Launcher\Modules\PipelineRunner\run.ps1'
                if(-not(Test-Path -LiteralPath $pipeline -PathType Leaf)){throw 'Pipeline Runner module is missing.'}
                $ceiling=Start-LocalAITemporaryProcessorCeiling -WorkspaceRoot $WorkspaceRoot -MaximumPerformancePercent ([int]$script:ECManifest.ExecutionPolicy.ProcessorMaximumPerformanceCeilingPercent)
                try{
                    & $pipeline -WorkspaceRoot $WorkspaceRoot -ModuleRoot (Split-Path -Parent $pipeline) -CampaignOnly
                }finally{
                    $restore=Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $WorkspaceRoot
                    Write-Host ('Matched pipeline temporary processor ceiling restore: '+$restore.Status+' | '+$restore.Message) -ForegroundColor Green
                }
                [void](Read-Host 'Press Enter to return')
            }
            '15'{Export-ECReviewPacket;[void](Read-Host 'Press Enter to return')}
            '16'{Invoke-ECReviewOne}
            '17'{Resume-ECInterruptedJobs;[void](Read-Host 'Press Enter to return')}
            '18'{Invoke-ECResumeHeld;[void](Read-Host 'Press Enter to return')}
            '19'{Invoke-ECComponentPilots -RunTrack -RunRoute;[void](Read-Host 'Press Enter to return')}
            '20'{$helper=Read-Host 'Helper ModelId: Phi-4-mini-instruct or Nemotron-3-Nano-4B';$rationale=Read-Host 'TRACK and v0.5 role evidence rationale';Release-ECComponentDistillCandidate -ModelId $helper -Rationale $rationale}
            '21'{Invoke-ECComponentDistillPacket;[void](Read-Host 'Press Enter to return')}
            '22'{Release-ECComponentDistillContinuation;[void](Read-Host 'Press Enter to return')}
            '23'{Invoke-ECComponentDistillComparison;[void](Read-Host 'Press Enter to return')}
            '24'{Invoke-ECReviewDistillOutcome;[void](Read-Host 'Press Enter to return')}
            '25'{Invoke-ECReleaseKestrelDirectGemma;[void](Read-Host 'Press Enter to return')}
            '26'{Invoke-ECKestrelDirectGemma;[void](Read-Host 'Press Enter to return')}
            '27'{Invoke-ECReviewGemmaArchivedPair;[void](Read-Host 'Press Enter to return')}
            '28'{Invoke-ECReleaseGemmaG4Viability;[void](Read-Host 'Press Enter to return')}
            '29'{Invoke-ECGemmaG4Viability;[void](Read-Host 'Press Enter to return')}
            '0'{return}
            default{Write-Host 'Invalid selection.' -ForegroundColor Yellow;Start-Sleep -Milliseconds 700}
        }
    }catch{
        Write-Host ''
        Write-Host ('Execution campaign operation failed: '+$_.Exception.Message) -ForegroundColor Red
        [void](Read-Host 'Press Enter to return to the campaign menu')
    }
}
```

### `Launcher\Modules\PipelineRunner\module.json`
```json
{
  "Id": "pipeline-runner",
  "Name": "Pipeline Workbench and Model Presets",
  "Description": "Run ordinary serial and multi-model pipelines, send model-preset requests, and manage profiles. The current matched benchmark pilot has a separate Benchmark Campaign Center entry.",
  "EntryPoint": "run.ps1",
  "Enabled": true,
  "Order": 20,
  "RequiredPaths": [
    "Config\\GenerationProfiles\\KoboldCpp",
    "Launcher\\Engine\\PipelineEngine.ps1",
    "Launcher\\Modules\\RuntimeManager\\run.ps1",
    "Launcher\\Modules\\KoboldCpp\\run.ps1"
  ]
}
```

### `Launcher\Modules\PipelineRunner\run.ps1`
```powershell
[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$WorkspaceRoot,[Parameter(Mandatory=$true)][string]$ModuleRoot,[switch]$CampaignOnly,[string]$RunPipelineId='',[string]$RunBenchmarkCampaignId='',[string]$RunBenchmarkConditionRole='',[string]$RunBenchmarkCampaignJobId='',[int]$RunBenchmarkReplicationIndex=1,[switch]$RunNonInteractiveBenchmark)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
# Model-picker selection sets the single-request default only; explicit pipeline-stage presets remain authoritative.
$script:SelectedModelConfigurationWarningShown=$false
$WorkspaceRoot=[System.IO.Path]::GetFullPath($WorkspaceRoot)
$enginePath=Join-Path $WorkspaceRoot 'Launcher\Engine\PipelineEngine.ps1'
$profileRoot=Join-Path $WorkspaceRoot 'Config\GenerationProfiles\KoboldCpp'
$pipelineRoot=Join-Path $WorkspaceRoot 'Config\Pipelines'
$launcherConfigPath=Join-Path $WorkspaceRoot 'Config\Launcher.json'
$runtimeManagerPath=Join-Path $WorkspaceRoot 'Launcher\Modules\RuntimeManager\run.ps1'
. $enginePath
$selectedModelConfigurationPath=Join-Path $WorkspaceRoot 'Launcher\Engine\SelectedModelConfiguration.ps1'
if (-not (Test-Path -LiteralPath $selectedModelConfigurationPath -PathType Leaf)) { throw 'Selected model configuration integration is missing.' }
. $selectedModelConfigurationPath
$thermalPacingPath=Join-Path $WorkspaceRoot 'Launcher\Engine\Compute\ThermalPacing.ps1'
if (-not (Test-Path -LiteralPath $thermalPacingPath -PathType Leaf)) { throw 'Workload-aware thermal pacing engine is missing.' }
. $thermalPacingPath
if ($null -eq (Get-Variable -Name 'ThermalConsecutiveHeavyRuns' -Scope Script -ErrorAction SilentlyContinue)) { $script:ThermalConsecutiveHeavyRuns=0 }
$outputValidatorPath=Join-Path $WorkspaceRoot 'Launcher\Engine\PipelineOutputValidator.ps1'
if (Test-Path -LiteralPath $outputValidatorPath -PathType Leaf) { . $outputValidatorPath }
$config=Get-LocalAIJsonFile -Path $launcherConfigPath
$apiHost='127.0.0.1'; $apiPort=5001; $apiKey=''
if ($config.PSObject.Properties.Name -contains 'KoboldCppHost' -and $config.KoboldCppHost) { $apiHost=[string]$config.KoboldCppHost }
if ($config.PSObject.Properties.Name -contains 'KoboldCppPort' -and $config.KoboldCppPort) { $apiPort=[int]$config.KoboldCppPort }
if ($config.PSObject.Properties.Name -contains 'KoboldCppApiKey' -and $config.KoboldCppApiKey) { $apiKey=[string]$config.KoboldCppApiKey }
if ($apiHost -notin @('127.0.0.1','localhost')) { throw 'Pipeline runner permits loopback KoboldCpp hosts only.' }
if ($apiPort -lt 1024 -or $apiPort -gt 65535) { throw 'KoboldCppPort must be between 1024 and 65535.' }
$baseUrl='http://{0}:{1}/v1' -f $apiHost,$apiPort
$logRoot=Join-Path $WorkspaceRoot 'Logs\Pipelines'
foreach ($p in @($profileRoot,$pipelineRoot,$logRoot)) { if (-not (Test-Path -LiteralPath $p -PathType Container)) { New-Item -ItemType Directory -Path $p -Force | Out-Null } }
function Get-ActiveContextAndProfile {
    $context=Get-LocalAIActiveModelContext -WorkspaceRoot $WorkspaceRoot -BaseUrl $baseUrl -Port $apiPort
    $resolved=Get-LocalAIModelGenerationProfile -WorkspaceRoot $WorkspaceRoot -ModelContext $context
    $selection=Get-LocalAISelectedModelConfiguration -WorkspaceRoot $WorkspaceRoot -ModelContext $context -ResolvedProfile $resolved
    if ([string]$selection.SelectionStatus -eq 'IgnoredInvalid' -and -not $script:SelectedModelConfigurationWarningShown) {
        Write-Host ('Saved model configuration was ignored: '+[string]$selection.SelectionReason) -ForegroundColor Yellow
        $script:SelectedModelConfigurationWarningShown=$true
    }
    return [pscustomobject]@{
        Context=$context;Resolved=$resolved;Profile=$selection.Profile;ProfilePath=$resolved.Path
        SelectedPresetId=[string]$selection.SelectedPresetId;SelectedPresetName=[string]$selection.SelectedPresetName
        SelectionStatus=[string]$selection.SelectionStatus;SelectionSource=[string]$selection.SelectionSource
    }
}
function Read-UserInputText {
    Write-Host 'Enter text, or enter @ followed by a text-file path to load its contents.' -ForegroundColor DarkGray
    $value=Read-Host 'Input'; if ([string]::IsNullOrWhiteSpace($value)) { throw 'No input was supplied.' }
    if ($value.StartsWith('@')) { $pathText=$value.Substring(1).Trim().Trim('"'); $pathText=[Environment]::ExpandEnvironmentVariables($pathText); if (-not [System.IO.Path]::IsPathRooted($pathText)) { $pathText=Join-Path $WorkspaceRoot $pathText }; if (-not (Test-Path -LiteralPath $pathText -PathType Leaf)) { throw ('Input file not found: {0}' -f $pathText) }; $content=Get-Content -LiteralPath $pathText -Raw -Encoding UTF8; if ([string]::IsNullOrWhiteSpace($content)) { throw 'The selected input file is empty.' }; return $content }
    return $value
}
function Select-Preset {
    param([Parameter(Mandatory=$true)]$ModelProfile)
    Write-Host ''; Write-Host ('Generation presets for: {0}' -f $ModelProfile.Name) -ForegroundColor Cyan
    $items=@($ModelProfile.Presets)
    for ($i=0;$i -lt (@($items)).Count;$i++) { $p=$items[$i]; $color='White'; if ([string]$p.Status -eq 'Experimental') { $color='Yellow' }; if ([string]$p.Status -eq 'NotConfigured') { $color='DarkGray' }; Write-Host (' {0}. {1} [{2}]' -f ($i+1),$p.Name,$p.Status) -ForegroundColor $color; Write-Host ('    {0}' -f $p.Description) -ForegroundColor DarkGray }
    $defaultId=[string]$ModelProfile.DefaultPreset; Write-Host (' Press Enter for default: {0}' -f $defaultId) -ForegroundColor DarkGray; Write-Host ' 0. Back'
    $choice=Read-Host 'Preset number'
    if ([string]::IsNullOrWhiteSpace($choice)) { return (Get-LocalAIPreset -ModelProfile $ModelProfile -PresetId $defaultId) }
    if ($choice -eq '0') { return $null }; if ($choice -notmatch '^\d+$') { throw 'Invalid preset selection.' }
    $index=[int]$choice-1; if ($index -lt 0 -or $index -ge (@($items)).Count) { throw 'Invalid preset selection.' }
    return (Get-LocalAIPreset -ModelProfile $ModelProfile -PresetId ([string]$items[$index].Id))
}
function Get-LocalAIPipelineBenchmarkPreset {
    param([Parameter(Mandatory=$true)]$Definition,[Parameter(Mandatory=$true)]$ModelProfile,[Parameter(Mandatory=$true)][string]$PresetId,[string]$PresetSetId='')
    $base=Get-LocalAIPreset -ModelProfile $ModelProfile -PresetId $PresetId
    if ([string]::IsNullOrWhiteSpace($PresetSetId)) { return $base }
    $sets=@()
    if ($Definition.PSObject.Properties.Name -contains 'BenchmarkPresetSets' -and $null -ne $Definition.BenchmarkPresetSets) {
        $sets=@($Definition.BenchmarkPresetSets | Where-Object { [string]$_.Id -eq $PresetSetId })
    }
    if ($sets.Count -ne 1) { throw ('Benchmark preset set {0} is not defined exactly once in pipeline {1}.' -f $PresetSetId,$Definition.Id) }
    $byProfile=$sets[0].ByProfileId
    if ($null -eq $byProfile) { return $base }
    $overrideProperty=$byProfile.PSObject.Properties[[string]$ModelProfile.Id]
    if ($null -eq $overrideProperty) { return $base }
    $overrideParameters=$overrideProperty.Value
    if ($null -ne $overrideParameters.PSObject.Properties['Parameters']) { $overrideParameters=$overrideParameters.Parameters }
    $allowed=@('temperature','top_p','top_k','min_p','rep_pen','rep_pen_range','presence_penalty','frequency_penalty')
    $validated=[ordered]@{}
    foreach ($prop in $overrideParameters.PSObject.Properties) {
        if ($allowed -notcontains $prop.Name) { throw ('Unsupported benchmark sampler field {0} for {1}.' -f $prop.Name,$ModelProfile.Id) }
        $v=[double]$prop.Value
        switch ($prop.Name) {
            'temperature' { if ($v -lt 0 -or $v -gt 2) { throw 'Temperature must be between 0 and 2.' } }
            'top_p' { if ($v -le 0 -or $v -gt 1) { throw 'top_p must be greater than 0 and at most 1.' } }
            'top_k' { if ($v -lt 0) { throw 'top_k cannot be negative.' } }
            'min_p' { if ($v -lt 0 -or $v -gt 1) { throw 'min_p must be between 0 and 1.' } }
            'rep_pen' { if ($v -le 0) { throw 'rep_pen must be greater than zero.' } }
            'rep_pen_range' { if ($v -lt 0) { throw 'rep_pen_range cannot be negative.' } }
            'presence_penalty' { if ($v -lt -2 -or $v -gt 2) { throw 'presence_penalty must be between -2 and 2.' } }
            'frequency_penalty' { if ($v -lt -2 -or $v -gt 2) { throw 'frequency_penalty must be between -2 and 2.' } }
        }
        $validated[$prop.Name]=$prop.Value
    }
    if ($validated.Count -eq 0) { throw ('Benchmark preset override {0}/{1} has no sampler fields.' -f $PresetSetId,$ModelProfile.Id) }
    return [pscustomobject]@{
        Id=([string]$base.Id+'@'+$PresetSetId);Name=([string]$base.Name+' / '+$PresetSetId)
        Description='Temporary benchmark-only sampler override; does not modify the installed GenerationProfile.'
        Status='BenchmarkOnly';Provenance=('Campaign preset set '+$PresetSetId+'; profile '+[string]$ModelProfile.Id)
        Notes='Stored in the immutable run request. Existing profile preset IDs and values are unchanged.'
        Parameters=([pscustomobject]$validated)
    }
}
function New-RunRecord {
    param([string]$Name,[string]$Model,[string]$ModelFile,[string]$ProfileId,[string]$ProfileName,[string]$BenchmarkCampaignJobId='',[int]$BenchmarkReplicationIndex=1)
    return [pscustomobject]@{SchemaVersion=3;BenchmarkCampaignJobId=$BenchmarkCampaignJobId;BenchmarkReplicationIndex=$BenchmarkReplicationIndex;RunId=(Get-Date -Format 'yyyyMMdd_HHmmss_fff');Name=$Name;PipelineId=$null;PipelinePurpose=$null;OriginalInput=$null;Status='Running';StartedAt=(Get-Date).ToString('o');CompletedAt=$null;Model=$Model;ModelFile=$ModelFile;ModelProfile=$ProfileName;ModelProfileId=$ProfileId;Endpoint=$baseUrl;LastCompletedStage=$null;LastAttemptedStage=$null;FinalOutputStageId=$null;FinalOutputLabel=$null;FinalOutput=$null;ErrorMessage=$null;FailureAssessment=$null;RecoveryCaseJsonPath=$null;RecoveryCaseTextPath=$null;CalculationPlanPath=$null;CalculationVerificationJsonPath=$null;CalculationVerificationTextPath=$null;CalculationVerificationStatus=$null;CalculationExtractionEnabled=$false;CalculationExtractionStageId=$null;CalculationExtractionStatus=$null;CalculationExtractionSourcePath=$null;CalculationExtractionCandidatePath=$null;CalculationExtractionJsonPath=$null;CalculationExtractionTextPath=$null;ReferenceFilesLoaded=@();RetrievalStatus=$null;RetrievalPacketPath=$null;RetrievalQuery=$null;RetrievalResultCount=0;RetrievalModelFingerprint=$null;RetrievalStdoutPath=$null;BenchmarkOptIn=$false;BenchmarkDatasetName=$null;BenchmarkLogged=$false;BenchmarkFolder=$null;BenchmarkJsonPath=$null;BenchmarkTextPath=$null;BenchmarkError=$null;BenchmarkCampaignId='';BenchmarkPresetSetId='';BenchmarkConditionRole='';ThermalPacingHistory=@();EngineeringBenchmarkProjectId='LocalAI_System_Engineering';EngineeringBenchmarkTrack='';EngineeringBenchmarkExperimentId='';EngineeringBenchmarkHypothesis='';EngineeringBenchmarkFolder=$null;EngineeringBenchmarkJsonPath=$null;EngineeringBenchmarkTextPath=$null;ErrorEventJsonPath=$null;ErrorEventTextPath=$null;OutputValidationStatus='NotConfigured';OutputValidationFailureCount=0;StageAttribution=@();FinalDeterministicStatus='NotEvaluated';FinalSemanticStatus='PENDING_HUMAN_REVIEW';EndToEndStatus='IN_PROGRESS';EndToEndFailureStageId='';EndToEndAttribution=$null;Stages=@()}
}
function Invoke-SingleRequest {
    $ctx=Get-ActiveContextAndProfile
    Write-Host ('Active model: {0}' -f $ctx.Context.ModelFile) -ForegroundColor Green
    Write-Host ('Matched profile: {0}' -f $ctx.Profile.Name) -ForegroundColor Green
    if (-not [string]::IsNullOrWhiteSpace([string]$ctx.SelectedPresetId)) {
        Write-Host ('Model-configuration default: {0}' -f $ctx.SelectedPresetName) -ForegroundColor DarkCyan
    }
    $preset=Select-Preset -ModelProfile $ctx.Profile; if ($null -eq $preset) { return }
    $inputText=Read-UserInputText; $modelId=$ctx.Context.ModelId
    $maxText=Read-Host 'Maximum response tokens (default 768)'; $maxTokens=768
    if (-not [string]::IsNullOrWhiteSpace($maxText)) { if ($maxText -notmatch '^\d+$') { throw 'Maximum response tokens must be a whole number.' }; $maxTokens=[int]$maxText }
    $systemPrompt='Answer the user directly. Follow the request and do not invent unsupported facts.'
    $record=New-RunRecord -Name ('PresetTest_'+$preset.Id) -Model $modelId -ModelFile $ctx.Context.ModelFile -ProfileId $ctx.Profile.Id -ProfileName $ctx.Profile.Name
    try {
        $result=Invoke-LocalAIChatCompletion -BaseUrl $baseUrl -ModelId $modelId -SystemPrompt $systemPrompt -UserPrompt $inputText -Preset $preset -ModelProfile $ctx.Profile -MaxTokens $maxTokens -ApiKey $apiKey
        $record.Stages=@([pscustomobject]@{Id='single_request';Name='Single request';Preset=$preset.Name;PresetStatus=$preset.Status;PresetProvenance=$preset.Provenance;Status='Completed';StartedAt=$record.StartedAt;CompletedAt=(Get-Date).ToString('o');Request=$result.Request;Response=$result.Response;Reasoning=[string]$result.ReasoningText;ReasoningSource=[string]$result.ReasoningSource;Output=$result.Text})
        $record.LastCompletedStage='single_request'; $record.Status='Completed'; $record.CompletedAt=(Get-Date).ToString('o'); $saved=Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record
        Write-Host ''; Write-Host '===== MODEL RESPONSE =====' -ForegroundColor Green; Write-Host $result.Text; Write-Host ''; Write-Host ('Run log: {0}' -f $saved.JsonPath) -ForegroundColor DarkGray
    } catch {
        $singleFailure=$_; $singleErrorMessage=$singleFailure.Exception.Message
        $singleScriptName=[string]$singleFailure.InvocationInfo.ScriptName; $singleLineNumber=0; $singleSourceLine=[string]$singleFailure.InvocationInfo.Line
        try { $singleLineNumber=[int]$singleFailure.InvocationInfo.ScriptLineNumber } catch { }
        $record.Status='Failed'; $record.ErrorMessage=$singleErrorMessage; $record.CompletedAt=(Get-Date).ToString('o')
        $saved=Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record
        try { $event=Save-LocalAIPipelineErrorEvent -WorkspaceRoot $WorkspaceRoot -ErrorMessage $singleErrorMessage -Source 'SingleRequest' -RunRecord $record -RunJsonPath $saved.JsonPath -ScriptName $singleScriptName -LineNumber $singleLineNumber -SourceLine $singleSourceLine; $record.ErrorEventJsonPath=$event.JsonPath; $record.ErrorEventTextPath=$event.TextPath; [void](Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record) } catch { Write-Host ('Could not archive single-request error event: {0}' -f $_.Exception.Message) -ForegroundColor Yellow }
        throw
    }
    [void](Read-Host 'Press Enter to return')
}
function Get-LocalAICalculationPython {
    $candidateConfigs=@(
        (Join-Path $WorkspaceRoot 'Config\RAG\EmbeddingIndex.json'),
        (Join-Path $WorkspaceRoot 'Config\RAG\RAGConfig.json')
    )
    foreach ($configPath in $candidateConfigs) {
        if (Test-Path -LiteralPath $configPath -PathType Leaf) {
            try {
                $cfg=Get-LocalAIJsonFile -Path $configPath
                if ($cfg.PSObject.Properties.Name -contains 'PythonExecutable' -and -not [string]::IsNullOrWhiteSpace([string]$cfg.PythonExecutable)) {
                    $configured=[string]$cfg.PythonExecutable
                    if (Test-Path -LiteralPath $configured -PathType Leaf) { return $configured }
                }
            } catch { }
        }
    }
    if (-not [string]::IsNullOrWhiteSpace($env:APPDATA)) {
        $embedded=Join-Path $env:APPDATA 'open-webui\python\python.exe'
        if (Test-Path -LiteralPath $embedded -PathType Leaf) { return $embedded }
    }
    $command=Get-Command python.exe -ErrorAction SilentlyContinue
    if ($null -ne $command -and (Test-Path -LiteralPath $command.Source -PathType Leaf)) { return [string]$command.Source }
    throw 'No Python executable was found for the deterministic calculation verifier. Configure PythonExecutable in Config\RAG\EmbeddingIndex.json or install the existing Open WebUI embedded Python runtime.'
}
function Get-LocalAIPropertyValue {
    param([Parameter(Mandatory=$true)]$Object,[Parameter(Mandatory=$true)][string]$Name,$Default=$null)
    if ($null -ne $Object -and $Object.PSObject.Properties.Name -contains $Name) { return $Object.$Name }
    return $Default
}
function Get-LocalAIContainedPath {
    param([Parameter(Mandatory=$true)][string]$Parent,[Parameter(Mandatory=$true)][string]$Relative,[Parameter(Mandatory=$true)][string]$Label)
    if ([string]::IsNullOrWhiteSpace($Relative) -or [System.IO.Path]::IsPathRooted($Relative)) { throw ($Label+' must be a non-empty relative path.') }
    $parentFull=[System.IO.Path]::GetFullPath($Parent)
    $candidate=[System.IO.Path]::GetFullPath((Join-Path $parentFull $Relative))
    $prefix=$parentFull.TrimEnd([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar)+[System.IO.Path]::DirectorySeparatorChar
    if (-not $candidate.StartsWith($prefix,[System.StringComparison]::OrdinalIgnoreCase)) { throw ($Label+' resolves outside its allowed root.') }
    return $candidate
}
function Invoke-LocalAIRetrieval {
    param([Parameter(Mandatory=$true)]$Settings,[Parameter(Mandatory=$true)][string]$Query,[Parameter(Mandatory=$true)][string]$RunId)
    if ($Settings.PSObject.Properties.Name -notcontains 'TopK') { $topK=2 } else { $topK=[int]$Settings.TopK }
    if ($topK -lt 1 -or $topK -gt 10) { throw 'Retrieval.TopK must be between 1 and 10 for the current local-context profile.' }
    if ([string]::IsNullOrWhiteSpace($Query)) { throw 'Retrieval query is empty.' }
    $maxQueryCharacters=12000
    if ($Settings.PSObject.Properties.Name -contains 'MaxQueryCharacters') { $maxQueryCharacters=[int]$Settings.MaxQueryCharacters }
    if ($maxQueryCharacters -lt 1000 -or $maxQueryCharacters -gt 24000) { throw 'Retrieval.MaxQueryCharacters must be between 1000 and 24000.' }
    if ($Query.Length -gt $maxQueryCharacters) { throw ('Original prompt is {0} characters, exceeding Retrieval.MaxQueryCharacters={1}. No text was shortened; add a dedicated query-decomposition stage before enabling retrieval for prompts of this size.' -f $Query.Length,$maxQueryCharacters) }
    $ragConfigPath=Join-Path $WorkspaceRoot 'Config\RAG\RAGConfig.json'
    $indexConfigPath=Join-Path $WorkspaceRoot 'Config\RAG\EmbeddingIndex.json'
    $enginePath=Join-Path $WorkspaceRoot 'Launcher\Engine\RAG\EmbeddingIndex.py'
    foreach ($requiredPath in @($ragConfigPath,$indexConfigPath,$enginePath)) {
        if (-not (Test-Path -LiteralPath $requiredPath -PathType Leaf)) { throw ('Required RAG retrieval component is missing: '+$requiredPath) }
    }
    $ragConfig=Get-LocalAIJsonFile -Path $ragConfigPath
    $indexConfig=Get-LocalAIJsonFile -Path $indexConfigPath
    $ragRootText=[string](Get-LocalAIPropertyValue -Object $config -Name 'RagRoot' -Default '')
    if ([string]::IsNullOrWhiteSpace($ragRootText)) { throw 'Config\Launcher.json has no RagRoot. Retrieval cannot determine the read-only library/index location.' }
    $ragRoot=[System.IO.Path]::GetFullPath([Environment]::ExpandEnvironmentVariables($ragRootText))
    if (-not (Test-Path -LiteralPath $ragRoot -PathType Container)) { throw ('Configured RagRoot does not exist: '+$ragRoot) }
    $workingName=[string](Get-LocalAIPropertyValue -Object $ragConfig -Name 'WorkingFolderName' -Default '')
    $workingRoot=Get-LocalAIContainedPath -Parent $ragRoot -Relative $workingName -Label 'RAG WorkingFolderName'
    if (-not (Test-Path -LiteralPath $workingRoot -PathType Container)) { throw ('RAG generated working folder does not exist: '+$workingRoot) }
    $indexDirectory=[string](Get-LocalAIPropertyValue -Object $indexConfig -Name 'IndexDirectory' -Default '')
    $indexRoot=Get-LocalAIContainedPath -Parent $workingRoot -Relative $indexDirectory -Label 'RAG IndexDirectory'
    $denseDb=Join-Path $indexRoot 'dense_index.sqlite3'
    if (-not (Test-Path -LiteralPath $denseDb -PathType Leaf)) { throw ('BGE-M3 dense index is missing: '+$denseDb) }
    $modelPath=[string](Get-LocalAIPropertyValue -Object $indexConfig -Name 'ModelPath' -Default '')
    if ([string]::IsNullOrWhiteSpace($modelPath) -or -not (Test-Path -LiteralPath $modelPath -PathType Container)) { throw 'Configured local BGE-M3 ModelPath is missing or invalid.' }
    $pythonExe=Get-LocalAICalculationPython
    # Check the existing dense/lexical index before unloading a running model.
    # The status command reads SQLite metadata only; it does not load BGE-M3.
    $statusArguments=@($enginePath,'status','--rag-config',$ragConfigPath,'--index-config',$indexConfigPath,'--rag-root',$ragRoot)
    $statusOutput=@(& $pythonExe @statusArguments 2>&1)
    $statusExit=$LASTEXITCODE
    $statusText=$statusOutput -join "`n"
    if ($statusExit -ne 0) { throw ('RAG index status preflight failed: '+$statusText) }
    if ($statusText -notmatch '(?im)^last_run_status:\s*complete\s*$') { throw 'The BGE-M3 dense index is not marked complete. No model was unloaded and no embedding model was loaded.' }
    if ($statusText -notmatch '(?im)^lexical_index_status:\s*complete\s*$') { throw 'The FTS5 lexical index is not marked complete. Rebuild the lexical index before using hybrid retrieval. No model was unloaded.' }
    $requiredModelFiles=@('model.safetensors','config.json','config_sentence_transformers.json','sentence_bert_config.json','modules.json','tokenizer.json','tokenizer_config.json','special_tokens_map.json','sentencepiece.bpe.model','1_Pooling\config.json')
    foreach ($relativeModelFile in $requiredModelFiles) { if (-not (Test-Path -LiteralPath (Join-Path $modelPath $relativeModelFile) -PathType Leaf)) { throw ('Local BGE-M3 model files are incomplete: '+(Join-Path $modelPath $relativeModelFile)+'. No model was unloaded.') } }
    $releaseRuntime=$true
    if ($Settings.PSObject.Properties.Name -contains 'ReleaseManagedRuntimeForMemory') { $releaseRuntime=[bool]$Settings.ReleaseManagedRuntimeForMemory }
    if ($releaseRuntime) {
        $runtime=Get-CurrentRuntime
        if ($runtime.Exists) {
            if (-not $runtime.SafeToManage) { throw ('BGE-M3 retrieval needs RAM headroom, but a KoboldCpp process is running without verified LocalAI ownership. Close that instance manually. No process was stopped. Details: '+$runtime.Reason) }
            if (-not (Stop-CurrentManagedRuntime -Quiet)) { throw 'The verified LocalAI-managed KoboldCpp process could not be safely released for BGE-M3 retrieval. No further pipeline stage was started.' }
        }
    }
    $retrievalRoot=Join-Path $workingRoot 'Retrieval'
    if (-not (Test-Path -LiteralPath $retrievalRoot -PathType Container)) { New-Item -ItemType Directory -Path $retrievalRoot -Force | Out-Null }
    $packetPath=Join-Path $retrievalRoot ($RunId+'_PipelineRetrieval.json')
    $logRoot=Join-Path $WorkspaceRoot 'Logs\Pipelines'
    if (-not (Test-Path -LiteralPath $logRoot -PathType Container)) { New-Item -ItemType Directory -Path $logRoot -Force | Out-Null }
    $stdoutPath=Join-Path $logRoot ($RunId+'_Retrieval.stdout.txt')
    $arguments=@($enginePath,'hybrid-search','--rag-config',$ragConfigPath,'--index-config',$indexConfigPath,'--rag-root',$ragRoot,'--top-k',[string]$topK,'--query',$Query,'--output-json',$packetPath)
    $processOutput=@(& $pythonExe @arguments 2>&1)
    $exitCode=$LASTEXITCODE
    if ($processOutput.Count -gt 0) { $processOutput | ForEach-Object { [string]$_ } | Set-Content -LiteralPath $stdoutPath -Encoding UTF8 }
    if ($exitCode -ne 0) {
        if ($processOutput.Count -gt 0) { throw ('BGE-M3 hybrid retrieval exited with code {0}: {1}. See {2}' -f $exitCode,($processOutput -join ' | '),$stdoutPath) }
        throw ('BGE-M3 hybrid retrieval exited with code {0}. See {1}' -f $exitCode,$stdoutPath)
    }
    if (-not (Test-Path -LiteralPath $packetPath -PathType Leaf)) { throw 'RAG engine returned success but did not create the retrieval packet.' }
    $packet=Get-LocalAIJsonFile -Path $packetPath
    if ([int]$packet.SchemaVersion -ne 1) { throw 'Unsupported retrieval packet schema.' }
    if (-not [string]::Equals([string]$packet.Query,$Query,[System.StringComparison]::Ordinal)) { throw 'Retrieval packet query does not exactly match the original user prompt.' }
    if ([string]::IsNullOrWhiteSpace([string]$packet.ModelFingerprint)) { throw 'Retrieval packet has no BGE-M3 model fingerprint.' }
    $results=@($packet.Results)
    $evidence=New-Object System.Collections.Generic.List[string]
    $evidence.Add('LOCAL LIBRARY EVIDENCE. Retrieval is relevance ranking, not proof of truth. Preserve source distinctions and cite the supplied source references.')
    if ($results.Count -eq 0) {
        $evidence.Add('NO MATCHING PASSAGES WERE RETURNED. Do not imply that the local library supports an answer.')
    } else {
        for ($i=0;$i -lt $results.Count;$i++) {
            $item=$results[$i]
            if ([string]::IsNullOrWhiteSpace([string]$item.chunk_id) -or [string]::IsNullOrWhiteSpace([string]$item.source_relative_path) -or [string]::IsNullOrWhiteSpace([string]$item.text)) { throw ('Retrieval result {0} is missing a chunk ID, source path or text.' -f ($i+1)) }
            $sourceName=[string]$item.source_name
            if ([string]::IsNullOrWhiteSpace($sourceName)) { $sourceName=[string]$item.filename }
            $evidence.Add(('['+($i+1)+'] SOURCE: '+$sourceName+' | PATH: '+[string]$item.source_relative_path+' | CHUNK: '+[string]$item.chunk_id+' | METHOD: '+[string]$item.retrieval_method+' | RRF: '+[string]$item.rrf_score))
            $evidence.Add([string]$item.text)
            $evidence.Add('')
        }
    }
    return [pscustomobject]@{Status=$(if ($results.Count -gt 0) {'Retrieved'} else {'NoMatches'});PacketPath=$packetPath;Query=$Query;ResultCount=$results.Count;ModelFingerprint=[string]$packet.ModelFingerprint;Mode=[string]$packet.Mode;Evidence=($evidence -join "`n");Packet=$packet;StdoutPath=$stdoutPath}
}
function Save-LocalAIBenchmarkCopy {
    param([Parameter(Mandatory=$true)]$SavedRun,[Parameter(Mandatory=$true)]$RunRecord)
    if (-not [bool]$RunRecord.BenchmarkOptIn) { return $null }
    $safePipeline=([string]$RunRecord.PipelineId -replace '[^A-Za-z0-9_-]','_')
    $safeDataset=([string]$RunRecord.BenchmarkDatasetName -replace '[^A-Za-z0-9_-]','_')
    if ([string]::IsNullOrWhiteSpace($safeDataset)) { $safeDataset='General' }
    $folder=Join-Path (Join-Path (Join-Path $WorkspaceRoot 'Logs\Benchmarks') $safeDataset) $safePipeline
    if (-not (Test-Path -LiteralPath $folder -PathType Container)) { New-Item -ItemType Directory -Path $folder -Force | Out-Null }
    $base=Join-Path $folder ([string]$RunRecord.RunId)
    $jsonPath=$base+'.json'; $textPath=$base+'.txt'
    Copy-Item -LiteralPath $SavedRun.JsonPath -Destination $jsonPath -Force
    Copy-Item -LiteralPath $SavedRun.TextPath -Destination $textPath -Force
    # Preserve the legacy dataset folder and mirror all opted-in runs into one shared engineering benchmark.
    $projectId=([string](Get-LocalAIPropertyValue -Object $RunRecord -Name 'EngineeringBenchmarkProjectId' -Default 'LocalAI_System_Engineering') -replace '[^A-Za-z0-9_-]','_')
    if ([string]::IsNullOrWhiteSpace($projectId)) { $projectId='LocalAI_System_Engineering' }
    $engineeringFolder=Join-Path (Join-Path (Join-Path (Join-Path $WorkspaceRoot 'Logs\Benchmarks') $projectId) $safeDataset) $safePipeline
    if (-not (Test-Path -LiteralPath $engineeringFolder -PathType Container)) { New-Item -ItemType Directory -Path $engineeringFolder -Force | Out-Null }
    $engineeringBase=Join-Path $engineeringFolder ([string]$RunRecord.RunId)
    $engineeringJsonPath=$engineeringBase+'.json'; $engineeringTextPath=$engineeringBase+'.txt'
    Copy-Item -LiteralPath $SavedRun.JsonPath -Destination $engineeringJsonPath -Force
    Copy-Item -LiteralPath $SavedRun.TextPath -Destination $engineeringTextPath -Force
    return [pscustomobject]@{Folder=$folder;JsonPath=$jsonPath;TextPath=$textPath;EngineeringFolder=$engineeringFolder;EngineeringJsonPath=$engineeringJsonPath;EngineeringTextPath=$engineeringTextPath}
}

function Invoke-LocalAICalculationPlan {
    param([Parameter(Mandatory=$true)][string]$RelativePlanPath,[Parameter(Mandatory=$true)][string]$RunId)
    $calcRoot=[System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot 'Config\Calculations'))
    if ([System.IO.Path]::IsPathRooted($RelativePlanPath)) { throw 'CalculationPlanPath must be relative to Config\Calculations.' }
    $planFull=[System.IO.Path]::GetFullPath((Join-Path $calcRoot $RelativePlanPath))
    $rootPrefix=$calcRoot.TrimEnd([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar)+[System.IO.Path]::DirectorySeparatorChar
    if (-not $planFull.StartsWith($rootPrefix,[System.StringComparison]::OrdinalIgnoreCase)) { throw 'CalculationPlanPath escapes Config\Calculations; refusing to execute it.' }
    if ([System.IO.Path]::GetExtension($planFull) -ne '.json' -or -not (Test-Path -LiteralPath $planFull -PathType Leaf)) { throw ('Calculation plan not found or not a JSON file: '+$planFull) }
    $verifierPath=Join-Path $WorkspaceRoot 'Launcher\Engine\CalculationVerifier.py'
    if (-not (Test-Path -LiteralPath $verifierPath -PathType Leaf)) { throw ('Deterministic calculation verifier is missing: '+$verifierPath) }
    $pythonExe=Get-LocalAICalculationPython
    $outputRoot=Join-Path $WorkspaceRoot 'Logs\Calculations\Pipelines'
    if (-not (Test-Path -LiteralPath $outputRoot -PathType Container)) { New-Item -ItemType Directory -Path $outputRoot -Force | Out-Null }
    $jsonPath=Join-Path $outputRoot ($RunId+'_CalculationVerification.json')
    $stdoutPath=Join-Path $outputRoot ($RunId+'_CalculationVerifier.stdout.txt')
    $stderrPath=Join-Path $outputRoot ($RunId+'_CalculationVerifier.stderr.txt')
    $processOutput=@(& $pythonExe $verifierPath 'verify' '--input' $planFull '--output' $jsonPath 2>&1)
    $exitCode=$LASTEXITCODE
    if ($processOutput.Count -gt 0) { $processOutput | ForEach-Object { [string]$_ } | Set-Content -LiteralPath $stdoutPath -Encoding UTF8 }
    if ($exitCode -ne 0) {
        if ($processOutput.Count -gt 0) { throw ('Calculation verifier exited with code {0}: {1}' -f $exitCode,($processOutput -join ' | ')) }
        throw ('Calculation verifier exited with code {0}. See {1}' -f $exitCode,$stdoutPath)
    }
    if (-not (Test-Path -LiteralPath $jsonPath -PathType Leaf)) { throw 'Calculation verifier returned success but did not create its structured output.' }
    $result=Get-LocalAIJsonFile -Path $jsonPath
    if ([int]$result.invalid_count -gt 0) { throw ('Calculation verifier returned {0} invalid or unsupported calculations; see {1}' -f $result.invalid_count,$jsonPath) }
    $textPath=[System.IO.Path]::ChangeExtension($jsonPath,'.txt')
    if (-not (Test-Path -LiteralPath $textPath -PathType Leaf)) { throw 'Calculation verifier did not create its readable report.' }
    # Build a compact, auditable packet for model prompts. The full report and JSON stay on disk.
    $summary=New-Object System.Collections.Generic.List[string]
    $summary.Add(('DETERMINISTIC CALCULATION VERIFICATION: {0} verified; {1} invalid/unsupported.' -f $result.verified_count,$result.invalid_count))
    foreach ($item in $result.calculations) {
        if ([string]$item.status -ne 'verified') { $summary.Add(('UNSUPPORTED {0}: {1}' -f $item.id,$item.error)); continue }
        $r=$item.result
        $line=('{0}={1} {2}' -f $item.id,$r.value,$r.unit)
        if ([decimal]$r.uncertainty_abs -ne 0) { $line+=(' (interval {0}..{1}; +/-{2})' -f $r.interval_low,$r.interval_high,$r.uncertainty_abs) }
        if ($null -ne $item.expected_check -and [string]$item.expected_check.status -eq 'MISMATCH') { $line+=(' | CLAIM MISMATCH: supplied {0} {1}; discrepancy {2} {1}' -f $item.expected_check.provided_value,$item.expected_check.provided_unit,$item.expected_check.difference_from_calculated) }
        $summary.Add($line)
    }
    $summary.Add('Arithmetic and units only. No causal interpretation. Pump output is nominal because calibration is overdue; watch correction remains approximate.')
    return [pscustomobject]@{JsonPath=$jsonPath;TextPath=$textPath;PlanPath=$planFull;Status='Verified';Context=($summary -join "`n");Result=$result}
}

function Invoke-LocalAICalculationExtraction {
    param(
        [Parameter(Mandatory=$true)][string]$SourceText,
        [Parameter(Mandatory=$true)][string]$CandidateText,
        [Parameter(Mandatory=$true)][string]$RunId
    )
    $verifierPath=Join-Path $WorkspaceRoot 'Launcher\Engine\CalculationVerifier.py'
    if (-not (Test-Path -LiteralPath $verifierPath -PathType Leaf)) { throw ('Deterministic calculation verifier is missing: '+$verifierPath) }
    if ([string]::IsNullOrWhiteSpace($SourceText) -or [string]::IsNullOrWhiteSpace($CandidateText)) { throw 'Calculation extraction requires both the exact original input and a non-empty candidate JSON response.' }
    $pythonExe=Get-LocalAICalculationPython
    $outputRoot=Join-Path $WorkspaceRoot 'Logs\Calculations\Pipelines'
    if (-not (Test-Path -LiteralPath $outputRoot -PathType Container)) { New-Item -ItemType Directory -Path $outputRoot -Force | Out-Null }
    $sourcePath=Join-Path $outputRoot ($RunId+'_CalculationExtraction_Source.txt')
    $candidatePath=Join-Path $outputRoot ($RunId+'_CalculationExtraction_Candidates.json')
    $jsonPath=Join-Path $outputRoot ($RunId+'_CalculationExtraction_Verification.json')
    $stdoutPath=Join-Path $outputRoot ($RunId+'_CalculationExtraction_Verifier.stdout.txt')
    $utf8NoBom=New-Object System.Text.UTF8Encoding -ArgumentList $false
    [System.IO.File]::WriteAllText($sourcePath,$SourceText,$utf8NoBom)
    [System.IO.File]::WriteAllText($candidatePath,$CandidateText,$utf8NoBom)
    $processOutput=@(& $pythonExe $verifierPath 'verify-extracted' '--source-file' $sourcePath '--candidate-input' $candidatePath '--output' $jsonPath 2>&1)
    $exitCode=$LASTEXITCODE
    if ($processOutput.Count -gt 0) { $processOutput | ForEach-Object { [string]$_ } | Set-Content -LiteralPath $stdoutPath -Encoding UTF8 }
    if ($exitCode -ne 0) {
        if ($processOutput.Count -gt 0) { throw ('Source-grounded calculation extraction verifier exited with code {0}: {1}' -f $exitCode,($processOutput -join ' | ')) }
        throw ('Source-grounded calculation extraction verifier exited with code {0}. See {1}' -f $exitCode,$stdoutPath)
    }
    if (-not (Test-Path -LiteralPath $jsonPath -PathType Leaf)) { throw 'Calculation extraction verifier returned success but did not create its structured output.' }
    $result=Get-LocalAIJsonFile -Path $jsonPath
    $textPath=[System.IO.Path]::ChangeExtension($jsonPath,'.txt')
    if (-not (Test-Path -LiteralPath $textPath -PathType Leaf)) { throw 'Calculation extraction verifier did not create its readable report.' }
    $summary=New-Object System.Collections.Generic.List[string]
    $summary.Add(('SOURCE-GROUNDED NUMERICAL CLAIM CHECK: {0} candidates; {1} arithmetic calculations; {2} ambiguous/not calculated; {3} unsupported; {4} reported mismatches.' -f $result.candidate_count,$result.verified_count,$result.ambiguous_count,$result.invalid_count,$result.mismatch_count))
    $summary.Add('Important: source quotations, explicit numeric literals, units and arithmetic are checked. The extractor-proposed mathematical relationship itself is NOT independently validated; results are conditional on that proposed relationship.')
    if (@($result.calculations).Count -eq 0 -and @($result.unresolved_claims).Count -eq 0) {
        $summary.Add('No arithmetic claim candidates or unresolved arithmetic claims were extracted. No numerical calculation was performed.')
    } else {
        foreach ($item in $result.calculations) {
            if ([string]$item.status -ne 'verified') {
                $summary.Add(('UNSUPPORTED / NOT CALCULATED {0}: {1}' -f $item.id,$item.error))
                continue
            }
            $r=$item.result
            $line=('{0}={1} {2} (conditional on model-proposed {3})' -f $item.id,$r.value,$r.unit,$item.operation)
            if ([decimal]$r.uncertainty_abs -ne 0) { $line+=(' interval {0}..{1}; +/-{2}' -f $r.interval_low,$r.interval_high,$r.uncertainty_abs) }
            if ($null -ne $item.expected_check -and [string]$item.expected_check.status -eq 'MISMATCH') { $line+=(' | REPORTED CLAIM MISMATCH: {0} {1}; difference {2} {1}' -f $item.expected_check.provided_value,$item.expected_check.provided_unit,$item.expected_check.difference_from_calculated) }
            elseif ($null -ne $item.expected_check -and [string]$item.expected_check.status -eq 'MATCH') { $line+=' | Reported value matches arithmetic.' }
            $summary.Add($line)
        }
        foreach ($item in $result.unresolved_claims) {
            $summary.Add(('AMBIGUOUS / NOT CALCULATED {0}: {1}' -f $item.id,$item.reason))
        }
    }
    if (@($result.unassigned_numeric_literals).Count -gt 0) {
        $summary.Add(('Unassigned numeric literals (may include dates, times, IDs or values not requiring arithmetic): {0}' -f (($result.unassigned_numeric_literals | Select-Object -First 30) -join ', ')))
    }
    $summary.Add('Do not infer causality, select hypotheses or treat missing extraction candidates as proof that no other numerical claim exists.')
    return [pscustomobject]@{
        JsonPath=$jsonPath;TextPath=$textPath;SourcePath=$sourcePath;CandidatePath=$candidatePath;
        Status='CompletedWithSourceGrounding';Context=($summary -join "`n");Result=$result
    }
}

function Invoke-PipelineDefinition {
    param([string]$PipelineId='', [AllowNull()][string]$InputTextOverride=$null,[string]$BenchmarkPresetSetId='', [string]$BenchmarkCampaignId='', [string]$BenchmarkConditionRole='', [string]$BenchmarkCampaignJobId='', [int]$BenchmarkReplicationIndex=1, [switch]$NonInteractiveBenchmarkRun)
    $ctx = $null
    try { $ctx = Get-ActiveContextAndProfile } catch { }
    $allDefinitionFiles=@(Get-ChildItem -LiteralPath $pipelineRoot -Filter '*.json' -File | Sort-Object Name)
    $normalDefinitionFiles=New-Object System.Collections.ArrayList
    foreach ($candidateFile in $allDefinitionFiles) {
        try {
            $candidateDefinition=Get-LocalAIJsonFile -Path $candidateFile.FullName
            if (-not [bool](Get-LocalAIPropertyValue -Object $candidateDefinition -Name 'BenchmarkOnly' -Default $false)) { [void]$normalDefinitionFiles.Add($candidateFile) }
        } catch { [void]$normalDefinitionFiles.Add($candidateFile) }
    }
    $files=@($normalDefinitionFiles.ToArray())
    if ((@($files)).Count -eq 0) { Write-Host 'No pipeline definitions found.' -ForegroundColor Yellow; [void](Read-Host 'Press Enter'); return }
    if ($ctx) { Write-Host ('Currently loaded model: {0}' -f $ctx.Context.ModelFile) -ForegroundColor Green }
    else { Write-Host 'No active model detected. Pipelines with explicit stage model paths can load their own models.' -ForegroundColor DarkGray }
    $definition=$null
    if ([string]::IsNullOrWhiteSpace($PipelineId)) {
        Write-Host ''; Write-Host 'Available pipelines' -ForegroundColor Cyan
        for ($i=0;$i -lt (@($files)).Count;$i++) { try { $item=Get-LocalAIJsonFile -Path $files[$i].FullName; Write-Host (' {0}. {1} - {2}' -f ($i+1),$item.Name,$item.Description) } catch { Write-Host (' {0}. {1} (invalid JSON: {2})' -f ($i+1),$files[$i].Name,$_.Exception.Message) -ForegroundColor Yellow } }
        Write-Host ' 0. Back'; $choice=Read-Host 'Pipeline number'; if ($choice -eq '0') { return }; if ($choice -notmatch '^\d+$') { throw 'Invalid pipeline selection.' }
        $index=[int]$choice-1; if ($index -lt 0 -or $index -ge (@($files)).Count) { throw 'Invalid pipeline selection.' }
        $definition=Get-LocalAIJsonFile -Path $files[$index].FullName
    } else {
        $pipelineMatches=New-Object System.Collections.ArrayList
        foreach ($file in $allDefinitionFiles) { try { $candidate=Get-LocalAIJsonFile -Path $file.FullName; if ([string]::Equals([string]$candidate.Id,$PipelineId,[System.StringComparison]::OrdinalIgnoreCase)) { [void]$pipelineMatches.Add($candidate) } } catch { } }
        if ($pipelineMatches.Count -ne 1) { throw ('Recovery pipeline lookup expected one definition with Id {0}; found {1}.' -f $PipelineId,$pipelineMatches.Count) }
        $definition=$pipelineMatches[0]
    }
    if ([int]$definition.SchemaVersion -ne 1) { throw 'Unsupported pipeline SchemaVersion.' }
    if ([string]$definition.ModelBinding -notin @('ActiveKoboldCppModel','StageSpecificKoboldCppModels')) { throw 'Unsupported ModelBinding. Use ActiveKoboldCppModel or StageSpecificKoboldCppModels.' }
    if ($null -eq $definition.Stages -or (@($definition.Stages)).Count -eq 0) { throw 'Pipeline contains no stages.' }
    $stageIdPositions=@{}
    for ($contractIndex=0;$contractIndex -lt (@($definition.Stages)).Count;$contractIndex++) {
        $contractStage=$definition.Stages[$contractIndex]
        $contractStageId=[string]$contractStage.Id
        if ([string]::IsNullOrWhiteSpace($contractStageId) -or $contractStageId -notmatch '^[A-Za-z0-9_-]{1,100}$') { throw 'Every stage requires a safe non-empty Id.' }
        if ($stageIdPositions.ContainsKey($contractStageId)) { throw ('Duplicate stage Id: '+$contractStageId) }
        $stageIdPositions[$contractStageId]=$contractIndex
        $hasOutputValidation=($contractStage.PSObject.Properties.Name -contains 'OutputValidation' -and $null -ne $contractStage.OutputValidation -and [bool](Get-LocalAIPropertyValue -Object $contractStage.OutputValidation -Name 'Enabled' -Default $false))
        $hasPassGate=($contractStage.PSObject.Properties.Name -contains 'PassGate' -and $null -ne $contractStage.PassGate -and [bool](Get-LocalAIPropertyValue -Object $contractStage.PassGate -Name 'Enabled' -Default $false))
        if (($hasOutputValidation -or $hasPassGate) -and -not (Test-Path -LiteralPath $outputValidatorPath -PathType Leaf)) { throw 'This pipeline declares deterministic output contracts, but Launcher\Engine\PipelineOutputValidator.ps1 is missing.' }
        if ($hasOutputValidation) { [void](Assert-LocalAIOutputValidationSettings -Settings $contractStage.OutputValidation -StageId $contractStageId) }
        if ($hasPassGate) {
            [void](Assert-LocalAIPassGateSettings -Settings $contractStage.PassGate -StageId $contractStageId)
            foreach ($upstreamId in @($contractStage.PassGate.UpstreamValidationStages)) {
                if (-not $stageIdPositions.ContainsKey([string]$upstreamId)) { throw ('PassGate on {0} references an unknown or later stage: {1}' -f $contractStageId,$upstreamId) }
                if ([int]$stageIdPositions[[string]$upstreamId] -ge $contractIndex) { throw ('PassGate on {0} must reference earlier stages only: {1}' -f $contractStageId,$upstreamId) }
                $upstreamStage=$definition.Stages[[int]$stageIdPositions[[string]$upstreamId]]
                if ($upstreamStage.PSObject.Properties.Name -notcontains 'OutputValidation' -or -not [bool](Get-LocalAIPropertyValue -Object $upstreamStage.OutputValidation -Name 'Enabled' -Default $false)) { throw ('PassGate upstream stage {0} has no enabled OutputValidation contract.' -f $upstreamId) }
            }
        }
    }
    $calculationExtractionEnabled=$false
    $calculationExtractionStageId=''
    if ($definition.PSObject.Properties.Name -contains 'CalculationExtraction' -and $null -ne $definition.CalculationExtraction) {
        $calculationExtractionSettings=$definition.CalculationExtraction
        $calculationExtractionEnabled=[bool](Get-LocalAIPropertyValue -Object $calculationExtractionSettings -Name 'Enabled' -Default $false)
        if ($calculationExtractionEnabled) {
            $calculationExtractionStageId=[string](Get-LocalAIPropertyValue -Object $calculationExtractionSettings -Name 'StageId' -Default '')
            if ([string]::IsNullOrWhiteSpace($calculationExtractionStageId)) { throw 'CalculationExtraction.Enabled requires a StageId.' }
            if ($definition.PSObject.Properties.Name -contains 'CalculationPlanPath' -and -not [string]::IsNullOrWhiteSpace([string]$definition.CalculationPlanPath)) { throw 'A pipeline cannot enable both a fixed CalculationPlanPath and dynamic CalculationExtraction. Use one explicit source of calculation candidates.' }
            if ([string]$definition.Stages[0].Id -ne $calculationExtractionStageId) { throw 'The CalculationExtraction stage must be the first pipeline stage so calculation verification completes before the analytical chain.' }
            if (@($definition.Stages | Where-Object { [string]$_.Id -eq $calculationExtractionStageId }).Count -ne 1) { throw 'CalculationExtraction.StageId must identify exactly one stage.' }
        }
    }
    $benchmarkOptIn=$false
    $benchmarkDataset=''
    if ($definition.PSObject.Properties.Name -contains 'BenchmarkLogging' -and $null -ne $definition.BenchmarkLogging) {
        $benchmarkSettings=$definition.BenchmarkLogging
        $benchmarkEnabled=[bool](Get-LocalAIPropertyValue -Object $benchmarkSettings -Name 'Enabled' -Default $false)
        $promptForOptIn=[bool](Get-LocalAIPropertyValue -Object $benchmarkSettings -Name 'PromptForOptIn' -Default $true)
        $benchmarkDataset=[string](Get-LocalAIPropertyValue -Object $benchmarkSettings -Name 'DatasetName' -Default 'General')
        if ($NonInteractiveBenchmarkRun) { $benchmarkOptIn=$benchmarkEnabled }
        elseif ($benchmarkEnabled -and $promptForOptIn) {
            Write-Host ''
            Write-Host 'Benchmark copy is separate from the normal immutable run archive.' -ForegroundColor DarkGray
            $benchmarkAnswer=Read-Host 'Add this run to the comparison benchmark? (Y/N)'
            $benchmarkOptIn=($benchmarkAnswer -match '^(?i)y(es)?$')
        } elseif ($benchmarkEnabled) { $benchmarkOptIn=$true }
    }
    # A typed [string] parameter with a default of $null can appear as an empty
    # string under Windows PowerShell 5.1 even when the caller omitted it.
    # Detect explicit binding through PSBoundParameters instead of comparing
    # the value with $null.
    $hasInputOverride = $PSBoundParameters.ContainsKey('InputTextOverride')
    if ($hasInputOverride) {
        $inputText = [string]$InputTextOverride
        if ([string]::IsNullOrWhiteSpace($inputText)) { throw 'The supplied pipeline input override is empty.' }
    }
    elseif ($definition.PSObject.Properties.Name -contains 'DefaultInputFile' -and -not [string]::IsNullOrWhiteSpace([string]$definition.DefaultInputFile)) {
        $defaultInputRelative = [string]$definition.DefaultInputFile
        if ([System.IO.Path]::IsPathRooted($defaultInputRelative)) { throw 'DefaultInputFile must be relative to the LocalAI workspace.' }
        $defaultInputFull = [System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot $defaultInputRelative))
        $workspacePrefix = $WorkspaceRoot.TrimEnd([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar) + [System.IO.Path]::DirectorySeparatorChar
        if (-not $defaultInputFull.StartsWith($workspacePrefix,[System.StringComparison]::OrdinalIgnoreCase)) { throw 'DefaultInputFile escapes the LocalAI workspace; refusing to load it.' }
        if (-not (Test-Path -LiteralPath $defaultInputFull -PathType Leaf)) { throw ('Pipeline default input file not found: {0}' -f $defaultInputFull) }
        $inputText = [System.IO.File]::ReadAllText($defaultInputFull,[System.Text.Encoding]::UTF8)
        if ([string]::IsNullOrWhiteSpace($inputText)) { throw ('Pipeline default input file is empty: {0}' -f $defaultInputFull) }
        Write-Host ('Loaded pipeline default input: {0} ({1} characters)' -f $defaultInputRelative,$inputText.Length) -ForegroundColor Green
    }
    else { $inputText=Read-UserInputText }
    $record=New-RunRecord -Name ([string]$definition.Name) -Model 'Multi-model pipeline' -ModelFile '' -ProfileId 'multi-model' -ProfileName 'Stage-specific model profiles' -BenchmarkCampaignJobId $BenchmarkCampaignJobId -BenchmarkReplicationIndex $BenchmarkReplicationIndex
    $record.PipelineId=[string]$definition.Id
    $record.BenchmarkCampaignId=$BenchmarkCampaignId
    $record.BenchmarkPresetSetId=$BenchmarkPresetSetId
    $record.BenchmarkConditionRole=$BenchmarkConditionRole
    $script:LastPipelineRunId=[string]$record.RunId
    $script:LastPipelineRunJsonPath=''
    $record.PipelinePurpose=if ($definition.PSObject.Properties.Name -contains 'PipelinePurpose') {[string]$definition.PipelinePurpose} else {[string]$definition.Description}
    $record.OriginalInput=$inputText
    $record.BenchmarkOptIn=$benchmarkOptIn; $record.BenchmarkDatasetName=$benchmarkDataset
    $record.EngineeringBenchmarkTrack=if ([string]::IsNullOrWhiteSpace($benchmarkDataset)) {'General'} else {$benchmarkDataset}
    if ($definition.PSObject.Properties.Name -contains 'EngineeringBenchmark' -and $null -ne $definition.EngineeringBenchmark) {
        $record.EngineeringBenchmarkProjectId=[string](Get-LocalAIPropertyValue -Object $definition.EngineeringBenchmark -Name 'ProjectId' -Default 'LocalAI_System_Engineering')
        $record.EngineeringBenchmarkTrack=[string](Get-LocalAIPropertyValue -Object $definition.EngineeringBenchmark -Name 'Track' -Default $record.EngineeringBenchmarkTrack)
        $record.EngineeringBenchmarkExperimentId=[string](Get-LocalAIPropertyValue -Object $definition.EngineeringBenchmark -Name 'ExperimentId' -Default '')
        $record.EngineeringBenchmarkHypothesis=[string](Get-LocalAIPropertyValue -Object $definition.EngineeringBenchmark -Name 'Hypothesis' -Default '')
    }
    if ($record.EngineeringBenchmarkProjectId -notmatch '^[A-Za-z0-9_-]{1,64}$') { throw 'EngineeringBenchmark.ProjectId must use 1..64 letters, numbers, underscores or hyphens.' }
    $record.CalculationExtractionEnabled=$calculationExtractionEnabled
    if ($calculationExtractionEnabled) { $record.CalculationExtractionStageId=$calculationExtractionStageId; $record.CalculationExtractionStatus='Pending' }
    $stageOutputs=@{}; $stageReasoning=@{}; $stageValidationReports=@{}; $stageValidationResults=@{}; $previousOutput=''; $previousReasoning=''; $resolvedStageModelFiles=@{}; $calculationContext=''; $retrievedEvidence=''
    try {
    if (-not (Test-Path -LiteralPath $runtimeManagerPath -PathType Leaf)) { throw 'Runtime Manager is not installed. Apply the multi-model pipeline update first.' }
    # Load the same safety-checked Runtime Manager functions used by its interactive module.
    . $runtimeManagerPath -WorkspaceRoot $WorkspaceRoot -ModuleRoot (Split-Path -Parent $runtimeManagerPath) -LibraryMode

    # Load declared pipeline reference files once, before any model is stopped or started.
    # ReferenceFiles maps safe short keys to workspace-relative UTF-8 text files.
    $referenceTexts=@{}
    if ($definition.PSObject.Properties.Name -contains 'ReferenceFiles' -and $null -ne $definition.ReferenceFiles) {
        $workspacePrefixForRefs=$WorkspaceRoot.TrimEnd([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar) + [System.IO.Path]::DirectorySeparatorChar
        foreach ($referenceProperty in $definition.ReferenceFiles.PSObject.Properties) {
            $referenceKey=[string]$referenceProperty.Name
            $referenceRelative=[string]$referenceProperty.Value
            if ($referenceKey -notmatch '^[A-Za-z0-9_-]{1,64}$') { throw ('Invalid pipeline reference key: {0}' -f $referenceKey) }
            if ([string]::IsNullOrWhiteSpace($referenceRelative) -or [System.IO.Path]::IsPathRooted($referenceRelative)) { throw ('Reference file {0} must use a non-empty workspace-relative path.' -f $referenceKey) }
            $referenceFull=[System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot $referenceRelative))
            if (-not $referenceFull.StartsWith($workspacePrefixForRefs,[System.StringComparison]::OrdinalIgnoreCase)) { throw ('Reference file {0} escapes the LocalAI workspace.' -f $referenceKey) }
            if (-not (Test-Path -LiteralPath $referenceFull -PathType Leaf)) { throw ('Pipeline reference file not found: {0}' -f $referenceRelative) }
            $referenceText=[System.IO.File]::ReadAllText($referenceFull,[System.Text.Encoding]::UTF8)
            if ([string]::IsNullOrWhiteSpace($referenceText)) { throw ('Pipeline reference file is empty: {0}' -f $referenceRelative) }
            $referenceTexts[$referenceKey]=$referenceText
            $record.ReferenceFilesLoaded=@($record.ReferenceFilesLoaded)+@([pscustomobject]@{Key=$referenceKey;Path=$referenceRelative;CharacterCount=$referenceText.Length})
            Write-Host ('Loaded pipeline reference: {0} ({1} characters)' -f $referenceRelative,$referenceText.Length) -ForegroundColor DarkGray
        }
    }

    # Preflight all stage targets and generation presets before stopping or loading any model.
    $plannedModelFile = if ($ctx) { [string]$ctx.Context.ModelFile } else { '' }
    $preflight = @()
    $resolvedStageModelFiles = @{}
    foreach ($stage in $definition.Stages) {
        if ([string]::IsNullOrWhiteSpace([string]$stage.Id)) { throw 'Every stage requires an Id.' }
        $record.LastAttemptedStage=[string]$stage.Id
        $systemPrompt=[string]$stage.SystemPrompt; $template=[string]$stage.UserPromptTemplate
        if ([string]::IsNullOrWhiteSpace($systemPrompt) -or [string]::IsNullOrWhiteSpace($template)) { throw ('Stage {0} requires SystemPrompt and UserPromptTemplate.' -f $stage.Id) }
        $hasModelFile = ($stage.PSObject.Properties.Name -contains 'ModelFile' -and -not [string]::IsNullOrWhiteSpace([string]$stage.ModelFile))
        $hasModelProfileId = ($stage.PSObject.Properties.Name -contains 'ModelProfileId' -and -not [string]::IsNullOrWhiteSpace([string]$stage.ModelProfileId))
        if ($hasModelFile -and $hasModelProfileId) { throw ('Stage {0} must use either ModelFile or ModelProfileId, not both.' -f $stage.Id) }
        if ($hasModelFile) {
            $plannedModelFile=[string]$stage.ModelFile
            if ([System.IO.Path]::IsPathRooted($plannedModelFile)) { throw ('Stage {0} ModelFile must be workspace-relative.' -f $stage.Id) }
        } elseif ($hasModelProfileId) {
            $profileDefinition=Get-LocalAIModelProfileDefinitionById -WorkspaceRoot $WorkspaceRoot -ProfileId ([string]$stage.ModelProfileId)
            $plannedModelFile=Resolve-LocalAIModelFileForProfile -WorkspaceRoot $WorkspaceRoot -ProfileDefinition $profileDefinition
        }
        if ([string]::IsNullOrWhiteSpace($plannedModelFile)) { throw ('Stage {0} has no ModelFile, ModelProfileId, or active model to inherit.' -f $stage.Id) }
        $plannedContext=[pscustomobject]@{ModelFile=$plannedModelFile}
        try { [void](Test-TargetModelFile -ModelFile $plannedModelFile) }
        catch {
            $targetPreflightError=$_.Exception.Message
            if ($targetPreflightError -match '(?i)launch profile') {
                throw ('Preflight rejected stage {0}: {1} The model was not switched and no generation request was sent. Verify that the Runtime Manager has launch-profile registration support, or load this exact GGUF once through LocalAI > KoboldCpp to register its launch profile.' -f $stage.Id,$targetPreflightError)
            }
            throw
        }
        $plannedProfile=Get-LocalAIModelGenerationProfile -WorkspaceRoot $WorkspaceRoot -ModelContext $plannedContext
        if ($hasModelProfileId -and -not [string]::Equals([string]$plannedProfile.Profile.Id,[string]$stage.ModelProfileId,[System.StringComparison]::OrdinalIgnoreCase)) { throw ('Stage {0} resolved to profile {1}, not requested profile {2}.' -f $stage.Id,$plannedProfile.Profile.Id,$stage.ModelProfileId) }
        $plannedPreset=Get-LocalAIPipelineBenchmarkPreset -Definition $definition -ModelProfile $plannedProfile.Profile -PresetId ([string]$stage.GenerationPreset) -PresetSetId $BenchmarkPresetSetId
        $resolvedStageModelFiles[[string]$stage.Id]=$plannedModelFile
        $preflight += [pscustomobject]@{StageId=[string]$stage.Id;ModelFile=$plannedModelFile;Profile=$plannedProfile.Profile;ProfilePath=$plannedProfile.Path;PresetId=[string]$plannedPreset.Id}
    }
    if ([string]$definition.ModelBinding -eq 'StageSpecificKoboldCppModels') {
        foreach ($stage in $definition.Stages) {
            $hasFile=($stage.PSObject.Properties.Name -contains 'ModelFile' -and -not [string]::IsNullOrWhiteSpace([string]$stage.ModelFile))
            $hasProfile=($stage.PSObject.Properties.Name -contains 'ModelProfileId' -and -not [string]::IsNullOrWhiteSpace([string]$stage.ModelProfileId))
            if (-not ($hasFile -or $hasProfile)) { throw ('StageSpecificKoboldCppModels requires ModelFile or ModelProfileId on every stage. Missing on {0}.' -f $stage.Id) }
        }
    }

    if ($definition.PSObject.Properties.Name -contains 'Retrieval' -and $null -ne $definition.Retrieval -and [bool](Get-LocalAIPropertyValue -Object $definition.Retrieval -Name 'Enabled' -Default $false)) {
        $retrievalConsumerCount=@($definition.Stages | Where-Object { ([string]$_.UserPromptTemplate).Contains('{{retrieved_evidence}}') }).Count
        if ($retrievalConsumerCount -eq 0) { throw 'Retrieval is enabled, but no stage UserPromptTemplate contains {{retrieved_evidence}}. Refusing to spend CPU/RAM on evidence that no model will receive.' }
        $record.LastAttemptedStage='shared_library_retrieval'
        Write-Host 'Running shared BGE-M3 + FTS5 hybrid retrieval before model generation.' -ForegroundColor Cyan
        $retrievalResult=Invoke-LocalAIRetrieval -Settings $definition.Retrieval -Query $inputText -RunId ([string]$record.RunId)
        $retrievedEvidence=[string]$retrievalResult.Evidence
        $record.RetrievalStatus=[string]$retrievalResult.Status
        $record.RetrievalPacketPath=[string]$retrievalResult.PacketPath
        $record.RetrievalQuery=[string]$retrievalResult.Query
        $record.RetrievalResultCount=[int]$retrievalResult.ResultCount
        $record.RetrievalModelFingerprint=[string]$retrievalResult.ModelFingerprint
        $record.RetrievalStdoutPath=[string]$retrievalResult.StdoutPath
        [void](Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record)
        Write-Host ('Retrieval status: {0}; passages: {1}; packet: {2}' -f $retrievalResult.Status,$retrievalResult.ResultCount,$retrievalResult.PacketPath) -ForegroundColor Green
    }

    if ($definition.PSObject.Properties.Name -contains 'CalculationPlanPath' -and -not [string]::IsNullOrWhiteSpace([string]$definition.CalculationPlanPath)) {
        $record.CalculationPlanPath=[string]$definition.CalculationPlanPath
        $record.LastAttemptedStage='calculation_preflight'
        Write-Host ('Running deterministic calculation plan: {0}' -f $definition.CalculationPlanPath) -ForegroundColor Cyan
        $calculationResult=Invoke-LocalAICalculationPlan -RelativePlanPath ([string]$definition.CalculationPlanPath) -RunId ([string]$record.RunId)
        $calculationContext=[string]$calculationResult.Context
        $record.CalculationVerificationJsonPath=[string]$calculationResult.JsonPath
        $record.CalculationVerificationTextPath=[string]$calculationResult.TextPath
        $record.CalculationVerificationStatus=[string]$calculationResult.Status
        [void](Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record)
        Write-Host ('Calculation verification complete: {0} verified; report: {1}' -f $calculationResult.Result.verified_count,$calculationResult.TextPath) -ForegroundColor Green
    }
    $stageCount=@($definition.Stages).Count
        $stageIndex=0
        foreach ($stage in $definition.Stages) {
            $stageIndex++
            $record.LastAttemptedStage=[string]$stage.Id
            [void](Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record)
            $targetModelFile = [string]$resolvedStageModelFiles[[string]$stage.Id]
            if (-not [string]::IsNullOrWhiteSpace($targetModelFile)) {
                Write-Host ''; Write-Host ('Preparing model for stage: {0}' -f $stage.Name) -ForegroundColor Cyan
                $requestedContext=0
                if($null -ne $definition.ContextManager -and $definition.ContextManager.PSObject.Properties.Name -contains 'RuntimeContextTokens'){
                    $requestedContext=[int]$definition.ContextManager.RuntimeContextTokens
                }
                if($requestedContext -gt 0){
                    if(-not (Start-OrSwitchModel -TargetModelFile $targetModelFile -Quiet -ContextSizeOverride $requestedContext)){
                        throw ('Runtime Manager could not safely load target model for stage {0} at exact context {1}: {2}' -f $stage.Id,$requestedContext,$targetModelFile)
                    }
                }elseif(-not (Start-OrSwitchModel -TargetModelFile $targetModelFile -Quiet)){
                    throw ('Runtime Manager could not safely load/verify target model for stage {0}: {1}' -f $stage.Id,$targetModelFile)
                }
            }
            $ctx=Get-ActiveContextAndProfile
            if($requestedContext -gt 0){
                $actualRuntimeContext=Get-LocalAIKoboldContextLimit -BaseUrl $baseUrl
                if([int]$actualRuntimeContext -ne $requestedContext){
                    throw ('AppliedContextMismatch: stage {0} requires exact context {1}; runtime reports {2}. No generation request was sent.' -f $stage.Id,$requestedContext,$actualRuntimeContext)
                }
            }
            if (-not [string]::IsNullOrWhiteSpace($targetModelFile) -and -not [string]::Equals([string]$ctx.Context.ModelFile,$targetModelFile,[System.StringComparison]::OrdinalIgnoreCase)) { throw ('Active GGUF does not match stage {0} target. No request was sent.' -f $stage.Id) }
            $runtimeCheck=Get-CurrentRuntime
            if (-not $runtimeCheck.ApiReady -or -not $runtimeCheck.SafeToManage -or -not $runtimeCheck.State -or -not [string]::Equals([string]$runtimeCheck.State.ModelFile,[string]$ctx.Context.ModelFile,[System.StringComparison]::OrdinalIgnoreCase)) { throw ('Runtime ownership or model identity verification failed before stage {0}. No generation request was sent.' -f $stage.Id) }
            $profile=$ctx.Profile; $modelId=$ctx.Context.ModelId
            $preset=Get-LocalAIPipelineBenchmarkPreset -Definition $definition -ModelProfile $profile -PresetId ([string]$stage.GenerationPreset) -PresetSetId $BenchmarkPresetSetId
            $template=[string]$stage.UserPromptTemplate
            $handoffLimits=$null
            if ($stage.PSObject.Properties.Name -contains 'HandoffTokenLimits') { $handoffLimits=$stage.HandoffTokenLimits }
            $userPrompt=Expand-LocalAIPromptTemplate -Template $template -InputText $inputText -PreviousOutput $previousOutput -PreviousReasoning $previousReasoning -StageOutputs $stageOutputs -StageReasoning $stageReasoning -HandoffTokenLimits $handoffLimits -BaseUrl $baseUrl -VerifiedCalculations $calculationContext -RetrievedEvidence $retrievedEvidence -ReferenceTexts $referenceTexts -StageValidationReports $stageValidationReports
            if ([regex]::IsMatch($userPrompt,'\{\{stage_validation:[A-Za-z0-9_-]+\}\}')) { throw ('Stage {0} contains an unresolved stage_validation placeholder. A required validation report is missing.' -f $stage.Id) }
            $maxTokens=768; if ($stage.PSObject.Properties.Name -contains 'MaxTokens' -and $stage.MaxTokens) { $maxTokens=[int]$stage.MaxTokens }
            $contextConfig=$null
            if ($definition.PSObject.Properties.Name -contains 'ContextManager') { $contextConfig=$definition.ContextManager }
            $safetyMargin=192; $minimumOutput=192
            if ($null -ne $contextConfig) {
                if ($contextConfig.PSObject.Properties.Name -contains 'SafetyMarginTokens') { $safetyMargin=[int]$contextConfig.SafetyMarginTokens }
                if ($contextConfig.PSObject.Properties.Name -contains 'MinimumOutputTokens') { $minimumOutput=[int]$contextConfig.MinimumOutputTokens }
            }
            if ($stage.PSObject.Properties.Name -contains 'MinimumOutputTokens' -and $stage.MinimumOutputTokens) { $minimumOutput=[int]$stage.MinimumOutputTokens }
            $nextStageName='Final user-facing stage'
            if ($stageIndex -lt $stageCount) { $nextStageName=[string]$definition.Stages[$stageIndex].Name }
            $systemPrompt=New-LocalAIPipelineStageSystemPrompt -Definition $definition -Stage $stage -StageIndex $stageIndex -StageCount $stageCount -MaxTokens $maxTokens -NextStageName $nextStageName
            Write-Host ('Running stage {0}/{1}: {2} [{3}; {4}; {5}]' -f $stageIndex,$stageCount,$stage.Name,$profile.Name,$preset.Name,$preset.Status) -ForegroundColor Cyan
            if ($null -ne $handoffLimits) { Write-Host ('Handoff limits: {0}' -f (($handoffLimits.PSObject.Properties | ForEach-Object { '{0}={1}' -f $_.Name,$_.Value }) -join '; ')) -ForegroundColor DarkGray }
            $stageStarted=(Get-Date).ToString('o')
            $stageReasoningRequired=$false; $stageReasoningHandoffOnly=$false
            if ($stage.PSObject.Properties.Name -contains 'ReasoningRequired') { $stageReasoningRequired=[bool]$stage.ReasoningRequired }
            if ($stage.PSObject.Properties.Name -contains 'ReasoningHandoffOnly') { $stageReasoningHandoffOnly=[bool]$stage.ReasoningHandoffOnly }
            $stageRecord=[pscustomobject]@{
                Id=[string]$stage.Id;Name=[string]$stage.Name;StageRole=[string]$stage.StageRole;OutputContract=[string]$stage.OutputContract;StageIndex=$stageIndex;StageCount=$stageCount;NextStageName=$nextStageName;SystemPrompt=$systemPrompt;Model=$modelId;ModelFile=$ctx.Context.ModelFile;ModelProfile=$profile.Name;ModelProfileId=$profile.Id;ProcessId=$ctx.Context.ProcessId
                Reasoning='';ReasoningSource='';ReasoningRequired=$stageReasoningRequired;ReasoningHandoffOnly=$stageReasoningHandoffOnly;ReasoningTraceMissing=$false;Preset=$preset.Name;PresetId=$preset.Id;PresetStatus=$preset.Status;PresetProvenance=$preset.Provenance;Status='Running';StartedAt=$stageStarted;CompletedAt=$null;Request=$null;Response=$null;Output='';ErrorMessage=$null;ErrorBody=$null;HttpStatus=$null
                PromptTokens=$null;CompletionTokens=$null;PromptTokenSource='Unavailable';CompletionTokenSource='Unavailable';TokenUsageStatus='Unavailable';ContextLimitTokens=$null;SafetyMarginTokens=$safetyMargin;RequestedMaxTokens=$maxTokens;AppliedMaxTokens=$null;FinishReason=$null;Truncated=$false;HandoffTokenLimits=$handoffLimits;ExpandedUserPrompt=$userPrompt;ThermalPacingDecision=$null;ThermalPacingWait=$null
                CalculationExtractionStatus=$null;CalculationExtractionJsonPath=$null;OutputValidation=$null;ContractStatus='NotEvaluated';TechnicalStatus='InProgress';SemanticStatus='PENDING_HUMAN_REVIEW';PassGate=$null;EffectiveHandoffOutput='';EffectiveHandoffSource='';EffectiveHandoffSHA256='';EffectiveHandoffByteCount=0;ReasoningSourceSHA256='';ReasoningByteCount=0
            }
            $record.Stages=@($record.Stages)+@($stageRecord); $record.LastAttemptedStage=[string]$stage.Id
            [void](Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record)
            try {
                $result=Invoke-LocalAIChatCompletion -BaseUrl $baseUrl -ModelId $modelId -SystemPrompt $systemPrompt -UserPrompt $userPrompt -Preset $preset -ModelProfile $profile -MaxTokens $maxTokens -ApiKey $apiKey -SafetyMarginTokens $safetyMargin -MinimumOutputTokens $minimumOutput -RequireFullOutputBudget:$NonInteractiveBenchmarkRun
            } catch {
                $failure=$_.Exception
                $stageRecord.Status='Failed'; $stageRecord.CompletedAt=(Get-Date).ToString('o'); $stageRecord.ErrorMessage=$failure.Message
                try { if ($failure.Data.Contains('Request')) { $stageRecord.Request=$failure.Data['Request'] } } catch { }
                try { if ($failure.Data.Contains('HttpStatus')) { $stageRecord.HttpStatus=$failure.Data['HttpStatus'] } } catch { }
                try { if ($failure.Data.Contains('ResponseBody')) { $stageRecord.ErrorBody=$failure.Data['ResponseBody'] } } catch { }
                try { if ($failure.Data.Contains('StrictBudgetPreflight')) { $stageRecord | Add-Member -NotePropertyName StrictBudgetPreflight -NotePropertyValue $failure.Data['StrictBudgetPreflight'] -Force } } catch { }
                try { if ($failure.Data.Contains('PromptTokens')) { $stageRecord.PromptTokens=$failure.Data['PromptTokens'] } } catch { }
                try { if ($failure.Data.Contains('ContextLimitTokens')) { $stageRecord.ContextLimitTokens=$failure.Data['ContextLimitTokens'] } } catch { }
                try { if ($failure.Data.Contains('SafetyMarginTokens')) { $stageRecord.SafetyMarginTokens=$failure.Data['SafetyMarginTokens'] } } catch { }
                try { if ($failure.Data.Contains('RequestedMaxTokens')) { $stageRecord.RequestedMaxTokens=$failure.Data['RequestedMaxTokens'] } } catch { }
                try { if ($failure.Data.Contains('AppliedMaxTokens')) { $stageRecord.AppliedMaxTokens=$failure.Data['AppliedMaxTokens'] } } catch { }
                [void](Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record)
                throw
            }
            $stageRecord.Reasoning=[string]$result.ReasoningText; $stageRecord.ReasoningSource=[string]$result.ReasoningSource
            $stageRecord.Status=if ($result.WasTruncated) {'Truncated'} else {'Completed'}
            $stageRecord.TechnicalStatus=if($result.WasTruncated){'FAIL'}elseif([string]$result.FinishReason -eq 'stop'){'PASS'}else{'WARN'}
            $stageRecord.CompletedAt=(Get-Date).ToString('o'); $stageRecord.Request=$result.Request; $stageRecord.Response=$result.Response; $stageRecord.Output=$result.Text
            $stageRecord.PromptTokens=$result.PromptTokens; $stageRecord.CompletionTokens=$result.CompletionTokens; $stageRecord.PromptTokenSource=[string]$result.PromptTokenSource; $stageRecord.CompletionTokenSource=[string]$result.CompletionTokenSource; $stageRecord.TokenUsageStatus=if($null -ne $result.PromptTokens -and $null -ne $result.CompletionTokens){'Complete'}elseif($null -ne $result.PromptTokens -or $null -ne $result.CompletionTokens){'Partial'}else{'Unavailable'}; $stageRecord.ContextLimitTokens=$result.ContextLimitTokens; $stageRecord.SafetyMarginTokens=$result.SafetyMarginTokens
            $stageRecord.RequestedMaxTokens=$result.RequestedMaxTokens; $stageRecord.AppliedMaxTokens=$result.AppliedMaxTokens; $stageRecord.FinishReason=$result.FinishReason; $stageRecord.Truncated=$result.WasTruncated
            if ($NonInteractiveBenchmarkRun -or -not [string]::IsNullOrWhiteSpace($BenchmarkCampaignId)) {
                $generationSeconds=[Math]::Round(((Get-Date)-[DateTime]::Parse([string]$stageStarted)).TotalSeconds,2)
                $thermalDecision=Get-LocalAIThermalPacingDecision -GenerationSeconds $generationSeconds -PromptTokens $result.PromptTokens -CompletionTokens $result.CompletionTokens -ConsecutiveHeavyRuns ([int]$script:ThermalConsecutiveHeavyRuns)
                $stageRecord.ThermalPacingDecision=$thermalDecision
                if ([string]$thermalDecision.WorkloadClass -in @('Heavy','VeryHeavy')) { $script:ThermalConsecutiveHeavyRuns++ } else { $script:ThermalConsecutiveHeavyRuns=0 }
                $stageRecord.ThermalPacingWait=Wait-LocalAIThermalPacing -Decision $thermalDecision -Label ([string]$stage.Name)
                $record.ThermalPacingHistory=@($record.ThermalPacingHistory)+@([pscustomobject]@{StageId=[string]$stage.Id;Decision=$thermalDecision;Wait=$stageRecord.ThermalPacingWait})
            } else {
                $stageRecord.ThermalPacingDecision=[pscustomobject]@{PolicyId='WorkloadAwareThermalPacing_v1';Status='NotApplied';Reason='Adaptive pacing is enabled for benchmark runs, not ordinary interactive pipelines.'}
                $stageRecord.ThermalPacingWait=[pscustomobject]@{Status='NotApplied';ActualSeconds=0}
            }
            if ($result.WasTruncated) {
                [void](Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record)
                throw ('Stage {0} was truncated by KoboldCpp (finish_reason={1}; prompt={2}/{3}; requested output={4}; applied output={5}). Pipeline stopped; incomplete output was not handed to the next model.' -f $stage.Id,$result.FinishReason,$result.PromptTokens,$result.ContextLimitTokens,$result.RequestedMaxTokens,$result.AppliedMaxTokens)
            }
            $requiresReasoning=$false
            if ($stage.PSObject.Properties.Name -contains 'ReasoningRequired') { $requiresReasoning=[bool]$stage.ReasoningRequired }
            try { [void](Assert-LocalAIRequiredReasoningTrace -StageId ([string]$stage.Id) -ReasoningText ([string]$result.ReasoningText) -Required $requiresReasoning) } catch {
                $stageRecord.Status='Failed'; $stageRecord.ReasoningTraceMissing=$true; $stageRecord.ErrorMessage=$_.Exception.Message
                [void](Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record)
                throw
            }
            if ($stage.PSObject.Properties.Name -contains 'ReasoningSourceRequired' -and -not [string]::IsNullOrWhiteSpace([string]$stage.ReasoningSourceRequired)) {
                $requiredReasoningSource=[string]$stage.ReasoningSourceRequired
                if (-not [string]::Equals([string]$result.ReasoningSource,$requiredReasoningSource,[System.StringComparison]::OrdinalIgnoreCase)) {
                    $sourceError=('Stage {0} required reasoning source "{1}" but received "{2}". The trace was not handed downstream.' -f $stage.Id,$requiredReasoningSource,$result.ReasoningSource)
                    $stageRecord.Status='Failed'; $stageRecord.ReasoningTraceMissing=$true; $stageRecord.ErrorMessage=$sourceError
                    [void](Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record)
                    throw $sourceError
                }
            }
            $record.LastCompletedStage=[string]$stage.Id
            $effectiveHandoffText=[string]$result.Text
            $validationResult=$null
            if ($stage.PSObject.Properties.Name -contains 'OutputValidation' -and $null -ne $stage.OutputValidation -and [bool](Get-LocalAIPropertyValue -Object $stage.OutputValidation -Name 'Enabled' -Default $false)) {
                $validationResult=Invoke-LocalAIOutputContractValidation -Text ([string]$result.Text) -Settings $stage.OutputValidation -StageId ([string]$stage.Id)
                $stageRecord.OutputValidation=$validationResult
                $stageRecord.ContractStatus=[string]$validationResult.Status
                $stageValidationResults[[string]$stage.Id]=$validationResult
                $stageValidationReports[[string]$stage.Id]=[string]$validationResult.Report
                if ([string]$validationResult.Status -eq 'FAIL') {
                    $record.OutputValidationFailureCount=[int]$record.OutputValidationFailureCount+1
                    $record.OutputValidationStatus=if ([string]$validationResult.OnFailure -eq 'Stop') {'Failed'} else {'Warning'}
                    Write-Host ('Output contract {0} for {1}: {2} words; required {3}-{4}.' -f $validationResult.Status,$stage.Id,$validationResult.WordCount,$validationResult.MinWords,$validationResult.MaxWords) -ForegroundColor Yellow
                } else {
                    if ([string]$record.OutputValidationStatus -eq 'NotConfigured') { $record.OutputValidationStatus='PASS' }
                    Write-Host ('Output contract PASS for {0}: {1} words.' -f $stage.Id,$validationResult.WordCount) -ForegroundColor Green
                }
            }
            if ($stage.PSObject.Properties.Name -contains 'PassGate' -and $null -ne $stage.PassGate -and [bool](Get-LocalAIPropertyValue -Object $stage.PassGate -Name 'Enabled' -Default $false)) {
                $passGateResult=Invoke-LocalAIPassGate -OutputText ([string]$result.Text) -Settings $stage.PassGate -ValidationResults $stageValidationResults -StageId ([string]$stage.Id)
                $stageRecord.PassGate=$passGateResult
                $stageValidationReports[[string]$stage.Id]=[string]$passGateResult.Report
                if ([bool]$passGateResult.OverrideApplied) {
                    $effectiveHandoffText=[string]$passGateResult.EffectiveOutput
                    Write-Host 'Automatic PASS gate overruled the model auditor because an upstream output contract failed.' -ForegroundColor Yellow
                }
            }
            $reasoningOnlyHandoff=$false
            if ($stage.PSObject.Properties.Name -contains 'ReasoningHandoffOnly') { $reasoningOnlyHandoff=[bool]$stage.ReasoningHandoffOnly }
            $effectiveHandoffSource='API message content field'
            $effectiveDigest=Get-LocalAIUtf8TextDigest -Text ([string]$effectiveHandoffText)
            if($reasoningOnlyHandoff){
                $traceHandoff=Get-LocalAIReasoningTraceHandoff -Response $result.Response
                if(-not [string]::Equals([string]$result.ReasoningSource,[string]$traceHandoff.Source,[System.StringComparison]::Ordinal) -or
                   -not [string]::Equals([string]$result.ReasoningText,[string]$traceHandoff.Text,[System.StringComparison]::Ordinal)){
                    throw 'ReasoningHandoffMismatch: effective handoff differs from the exact API message.reasoning_content field.'
                }
                $effectiveHandoffText=[string]$traceHandoff.Text
                $effectiveHandoffSource=[string]$traceHandoff.Source
                $effectiveDigest=[pscustomobject]@{Bytes=$traceHandoff.Bytes;ByteCount=$traceHandoff.ByteCount;SHA256=$traceHandoff.SHA256}
                $stageRecord.ReasoningSourceSHA256=[string]$traceHandoff.SHA256
                $stageRecord.ReasoningByteCount=[int]$traceHandoff.ByteCount
            }
            $stageRecord.EffectiveHandoffOutput=$effectiveHandoffText
            $stageRecord.EffectiveHandoffSource=$effectiveHandoffSource
            $stageRecord.EffectiveHandoffSHA256=[string]$effectiveDigest.SHA256
            $stageRecord.EffectiveHandoffByteCount=[int]$effectiveDigest.ByteCount
            if ($null -ne $validationResult -and [string]$validationResult.Status -eq 'FAIL' -and [string]$validationResult.OnFailure -eq 'Stop') {
                [void](Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record)
                throw ('Output contract failed for stage {0}. Pipeline stopped before presenting a non-compliant final output. See Stage.OutputValidation in the run archive.' -f $stage.Id)
            }
            $record.LastCompletedStage=[string]$stage.Id; $record.ModelFile=[string]$ctx.Context.ModelFile; $record.Model=$modelId; $record.ModelProfile=$profile.Name; $record.ModelProfileId=$profile.Id
            if ($reasoningOnlyHandoff) {
                # Preserve the normal answer only in the run archive. Do not expose it via previous_output or stage:<id> variables.
                $previousOutput=''; $stageOutputs[[string]$stage.Id]=''
                $previousReasoning=[string]$result.ReasoningText; $stageReasoning[[string]$stage.Id]=[string]$result.ReasoningText
            } else {
                $previousOutput=$effectiveHandoffText; $previousReasoning=[string]$result.ReasoningText
                $stageOutputs[[string]$stage.Id]=$effectiveHandoffText; $stageReasoning[[string]$stage.Id]=[string]$result.ReasoningText
            }
            if ($calculationExtractionEnabled -and [string]$stage.Id -eq $calculationExtractionStageId) {
                Write-Host 'Validating extracted calculation candidates against the exact original prompt...' -ForegroundColor Cyan
                $extractionResult=Invoke-LocalAICalculationExtraction -SourceText $inputText -CandidateText ([string]$result.Text) -RunId ([string]$record.RunId)
                $calculationContext=[string]$extractionResult.Context
                $record.CalculationExtractionStatus=[string]$extractionResult.Status
                $record.CalculationExtractionSourcePath=[string]$extractionResult.SourcePath
                $record.CalculationExtractionCandidatePath=[string]$extractionResult.CandidatePath
                $record.CalculationExtractionJsonPath=[string]$extractionResult.JsonPath
                $record.CalculationExtractionTextPath=[string]$extractionResult.TextPath
                $stageRecord.CalculationExtractionStatus=[string]$extractionResult.Status
                $stageRecord.CalculationExtractionJsonPath=[string]$extractionResult.JsonPath
                Write-Host ('Numerical candidates checked: {0} arithmetic verified; {1} ambiguous; {2} unsupported; {3} reported mismatches.' -f $extractionResult.Result.verified_count,$extractionResult.Result.ambiguous_count,$extractionResult.Result.invalid_count,$extractionResult.Result.mismatch_count) -ForegroundColor Green
            }
            Update-LocalAIPipelineAttribution -RunRecord $record|Out-Null
            [void](Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record)
            Write-Host ('Completed: {0} | prompt {1}/{2} tokens | output budget {3}/{4}' -f $stage.Name,$result.PromptTokens,$result.ContextLimitTokens,$result.AppliedMaxTokens,$result.RequestedMaxTokens) -ForegroundColor Green
        }
        $finalStageId = [string]$record.LastCompletedStage
        if ($definition.PSObject.Properties.Name -contains 'FinalOutputStageId' -and -not [string]::IsNullOrWhiteSpace([string]$definition.FinalOutputStageId)) {
            $finalStageId = [string]$definition.FinalOutputStageId
            if (-not $stageOutputs.ContainsKey($finalStageId)) { throw ('Configured FinalOutputStageId {0} did not produce an output.' -f $finalStageId) }
        }
        $finalStage = @($definition.Stages | Where-Object { [string]$_.Id -eq $finalStageId } | Select-Object -First 1)
        if ($finalStage.Count -ne 1) { throw ('Final output stage {0} is missing or ambiguous.' -f $finalStageId) }
        $record.FinalOutputStageId = $finalStageId
        $record.FinalOutputLabel = if ($definition.PSObject.Properties.Name -contains 'FinalOutputLabel' -and -not [string]::IsNullOrWhiteSpace([string]$definition.FinalOutputLabel)) { [string]$definition.FinalOutputLabel } else { [string]$finalStage[0].Name }
        $record.FinalOutput = [string]$stageOutputs[$finalStageId]
        $record.Status='Completed'; $record.CompletedAt=(Get-Date).ToString('o'); Update-LocalAIPipelineAttribution -RunRecord $record|Out-Null; $saved=Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record
        $script:LastPipelineRunJsonPath=[string]$saved.JsonPath
        if ($record.BenchmarkOptIn) {
            try {
                $benchmarkFiles=Save-LocalAIBenchmarkCopy -SavedRun $saved -RunRecord $record
                $record.BenchmarkLogged=$true; $record.BenchmarkFolder=$benchmarkFiles.Folder; $record.BenchmarkJsonPath=$benchmarkFiles.JsonPath; $record.BenchmarkTextPath=$benchmarkFiles.TextPath
                $record.EngineeringBenchmarkFolder=$benchmarkFiles.EngineeringFolder; $record.EngineeringBenchmarkJsonPath=$benchmarkFiles.EngineeringJsonPath; $record.EngineeringBenchmarkTextPath=$benchmarkFiles.EngineeringTextPath
                $saved=Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record
                [void](Save-LocalAIBenchmarkCopy -SavedRun $saved -RunRecord $record)
            } catch {
                $record.BenchmarkLogged=$false; $record.BenchmarkError=$_.Exception.Message
                $saved=Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record
                Write-Host ('Benchmark copy failed; ordinary run archive remains saved. Details: {0}' -f $record.BenchmarkError) -ForegroundColor Yellow
            }
        }
        Write-Host ''; Write-Host ('===== FINAL OUTPUT: {0} =====' -f $record.FinalOutputLabel) -ForegroundColor Green; Write-Host $record.FinalOutput; Write-Host ''; Write-Host ('Run log: {0}' -f $saved.JsonPath) -ForegroundColor DarkGray
        if ($record.BenchmarkLogged) { Write-Host ('Benchmark copy: {0}' -f $record.BenchmarkJsonPath) -ForegroundColor DarkGray; Write-Host ('Engineering benchmark: {0}' -f $record.EngineeringBenchmarkJsonPath) -ForegroundColor DarkGray }
    } catch {
        $failureMessage=$_.Exception.Message
        $record.Status='Failed'; $record.ErrorMessage=$failureMessage; $record.CompletedAt=(Get-Date).ToString('o'); Update-LocalAIPipelineAttribution -RunRecord $record|Out-Null
        $attemptedId=[string]$record.LastAttemptedStage
        if (-not [string]::IsNullOrWhiteSpace($attemptedId)) {
            $attemptedRecords=@($record.Stages | Where-Object { [string]$_.Id -eq $attemptedId } | Select-Object -Last 1)
            if ($attemptedRecords.Count -eq 0) {
                $plannedStage=@($definition.Stages | Where-Object { [string]$_.Id -eq $attemptedId } | Select-Object -First 1)
                if ($plannedStage.Count -eq 1) {
                    $plannedFile=''; $plannedRole=''; $plannedContract=''; $plannedProfileId=''; $plannedHandoff=$null; $plannedPresetId=''; $plannedMaxTokens=$null
                    if ($resolvedStageModelFiles.ContainsKey($attemptedId)) { $plannedFile=[string]$resolvedStageModelFiles[$attemptedId] }
                    if ($plannedStage[0].PSObject.Properties.Name -contains 'StageRole') { $plannedRole=[string]$plannedStage[0].StageRole }
                    if ($plannedStage[0].PSObject.Properties.Name -contains 'OutputContract') { $plannedContract=[string]$plannedStage[0].OutputContract }
                    if ($plannedStage[0].PSObject.Properties.Name -contains 'ModelProfileId') { $plannedProfileId=[string]$plannedStage[0].ModelProfileId }
                    if ($plannedStage[0].PSObject.Properties.Name -contains 'HandoffTokenLimits') { $plannedHandoff=$plannedStage[0].HandoffTokenLimits }
                    if ($plannedStage[0].PSObject.Properties.Name -contains 'GenerationPreset') { $plannedPresetId=[string]$plannedStage[0].GenerationPreset }
                    if ($plannedStage[0].PSObject.Properties.Name -contains 'MaxTokens') { $plannedMaxTokens=$plannedStage[0].MaxTokens }
                    $record.Stages=@($record.Stages)+@([pscustomobject]@{
                        Id=$attemptedId;Name=[string]$plannedStage[0].Name;StageRole=$plannedRole;OutputContract=$plannedContract
                        StageIndex=$null;StageCount=@($definition.Stages).Count;NextStageName='';SystemPrompt='';Model='';ModelFile=$plannedFile;ModelProfile='';ModelProfileId=$plannedProfileId;ProcessId=$null
                        Reasoning='';ReasoningSource='';Preset=$plannedPresetId;PresetId='';PresetStatus='';PresetProvenance='';Status='Failed';StartedAt=(Get-Date).ToString('o');CompletedAt=(Get-Date).ToString('o')
                        Request=$null;Response=$null;Output='';ErrorMessage=$failureMessage;ErrorBody=$null;HttpStatus=$null;PromptTokens=$null;ContextLimitTokens=$null;SafetyMarginTokens=$null
                        RequestedMaxTokens=$plannedMaxTokens;AppliedMaxTokens=$null;FinishReason='not_started';Truncated=$false;HandoffTokenLimits=$plannedHandoff;ExpandedUserPrompt=''
                    })
                }
            } else {
                $attemptedRecord=$attemptedRecords[0]
                if ([string]$attemptedRecord.Status -in @('Preparing','Running')) { $attemptedRecord.Status='Failed' }
                if ([string]::IsNullOrWhiteSpace([string]$attemptedRecord.ErrorMessage)) { $attemptedRecord.ErrorMessage=$failureMessage }
                if ($null -eq $attemptedRecord.CompletedAt) { $attemptedRecord.CompletedAt=(Get-Date).ToString('o') }
            }
        }
        $saved=Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record
        $script:LastPipelineRunJsonPath=[string]$saved.JsonPath
        if ($record.BenchmarkOptIn) {
            try {
                $benchmarkFiles=Save-LocalAIBenchmarkCopy -SavedRun $saved -RunRecord $record
                $record.BenchmarkLogged=$true; $record.BenchmarkFolder=$benchmarkFiles.Folder; $record.BenchmarkJsonPath=$benchmarkFiles.JsonPath; $record.BenchmarkTextPath=$benchmarkFiles.TextPath
                $record.EngineeringBenchmarkFolder=$benchmarkFiles.EngineeringFolder; $record.EngineeringBenchmarkJsonPath=$benchmarkFiles.EngineeringJsonPath; $record.EngineeringBenchmarkTextPath=$benchmarkFiles.EngineeringTextPath
                $saved=Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record
                [void](Save-LocalAIBenchmarkCopy -SavedRun $saved -RunRecord $record)
            } catch {
                $record.BenchmarkLogged=$false; $record.BenchmarkError=$_.Exception.Message
                $saved=Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record
                Write-Host ('Benchmark copy failed; ordinary failure archive remains saved. Details: {0}' -f $record.BenchmarkError) -ForegroundColor Yellow
            }
        }
        try {
            $recoveryCase=Save-LocalAIRecoveryCase -WorkspaceRoot $WorkspaceRoot -RunRecord $record -Definition $definition -OriginalInput $inputText -RunJsonPath $saved.JsonPath
            $record.RecoveryCaseJsonPath=$recoveryCase.JsonPath; $record.RecoveryCaseTextPath=$recoveryCase.TextPath
            [void](Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record)
            Write-Host ('Recovery case created: {0}' -f $recoveryCase.TextPath) -ForegroundColor Yellow
        } catch { Write-Host ('Could not create recovery case: {0}' -f $_.Exception.Message) -ForegroundColor Red; $recoveryCase=$null }
        if ($null -ne $recoveryCase -and $null -ne $recoveryCase.Assessment) {
            $record.FailureAssessment=$recoveryCase.Assessment
            [void](Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record)
            Write-Host ('Deterministic failure classification: {0} ({1})' -f $recoveryCase.Assessment.Classification,$recoveryCase.Assessment.Confidence) -ForegroundColor Yellow
            Write-Host ([string]$recoveryCase.Assessment.Explanation) -ForegroundColor DarkGray
        }
        try {
            $errorEvent=Save-LocalAIPipelineErrorEvent -WorkspaceRoot $WorkspaceRoot -ErrorMessage $failureMessage -Source 'PipelineExecution' -RunRecord $record -FailureAssessment $record.FailureAssessment -RunJsonPath $saved.JsonPath
            $record.ErrorEventJsonPath=$errorEvent.JsonPath; $record.ErrorEventTextPath=$errorEvent.TextPath
            Update-LocalAIPipelineAttribution -RunRecord $record|Out-Null
        $saved=Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record
            if ($record.BenchmarkOptIn) { try { [void](Save-LocalAIBenchmarkCopy -SavedRun $saved -RunRecord $record) } catch { Write-Host ('Error event was archived, but benchmark mirror refresh failed: {0}' -f $_.Exception.Message) -ForegroundColor Yellow } }
            Write-Host ('Error event archive: {0}' -f $errorEvent.JsonPath) -ForegroundColor DarkGray
        } catch { Write-Host ('Could not archive pipeline error event: {0}' -f $_.Exception.Message) -ForegroundColor Yellow }
        if ($null -ne $recoveryCase -and [string]$definition.Id -ne 'Pipeline_Error_Review_Council') {
            if ($null -ne $recoveryCase.Assessment -and -not [bool]$recoveryCase.Assessment.RequiresModelCouncil) {
                Write-Host 'The failure is deterministically classified. A model council call was skipped to conserve resources; option 9 remains available for an explicit second opinion.' -ForegroundColor Green
            } else {
                $sendToCouncil='N'
                if (-not $NonInteractiveBenchmarkRun) { $sendToCouncil=Read-Host 'Send this ambiguous failure to the separate Recovery Council now? (Y/N)' }
                if ($sendToCouncil -match '^(?i)y(es)?$') {
                    try {
                        $councilCase=Get-LocalAIJsonFile -Path $recoveryCase.JsonPath
                        Invoke-PipelineDefinition -PipelineId 'Pipeline_Error_Review_Council' -InputTextOverride ([string]$councilCase.RecoveryPrompt)
                    }
                    catch { Write-Host ('The Recovery Council could not complete. Its own checkpoint, if created, remains in Logs\Pipelines. Details: {0}' -f $_.Exception.Message) -ForegroundColor Red }
                }
            }
        }
        Write-Host ('Pipeline failed after stage: {0}' -f $record.LastCompletedStage) -ForegroundColor Red; Write-Host ('Checkpoint: {0}' -f $saved.JsonPath) -ForegroundColor DarkGray; throw
    }
    $script:LastPipelineRunJsonPath=[string]$saved.JsonPath
    if (-not $NonInteractiveBenchmarkRun) { [void](Read-Host 'Press Enter to return') }
}


function Save-PipelineBenchmarkCampaignState {
    param([Parameter(Mandatory=$true)]$State,[Parameter(Mandatory=$true)][string]$Path)
    $State.UpdatedAt=(Get-Date).ToString('o')
    $directory=Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $directory -PathType Container)) { New-Item -ItemType Directory -Path $directory -Force | Out-Null }
    $temporary=$Path+'.'+[Guid]::NewGuid().ToString('N')+'.tmp'
    try {
        $json=ConvertTo-Json -InputObject $State -Depth 40
        [System.IO.File]::WriteAllText($temporary,$json,(New-Object System.Text.UTF8Encoding($false)))
        if (Test-Path -LiteralPath $Path -PathType Leaf) { Move-Item -LiteralPath $temporary -Destination $Path -Force }
        else { [System.IO.File]::Move($temporary,$Path) }
    } finally {
        if (Test-Path -LiteralPath $temporary -PathType Leaf) { Remove-Item -LiteralPath $temporary -Force -ErrorAction SilentlyContinue }
    }
}
function Resolve-PipelineCampaignInput {
    param([Parameter(Mandatory=$true)]$Scenario)
    $source=$Scenario.InputSource
    if ($null -eq $source -or [string]::IsNullOrWhiteSpace([string]$source.Path)) { throw ('Scenario has no input source: '+$Scenario.Id) }
    $relative=[string]$source.Path
    if ([System.IO.Path]::IsPathRooted($relative)) { throw 'Pipeline campaign input source must be workspace-relative.' }
    $root=[System.IO.Path]::GetFullPath($WorkspaceRoot).TrimEnd('\')+'\'
    $path=[System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot $relative))
    if (-not $path.StartsWith($root,[System.StringComparison]::OrdinalIgnoreCase)) { throw ('Pipeline campaign input escapes workspace root: '+$relative) }
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw ('Pipeline campaign input is missing: '+$path) }
    $sourceHash=(Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant()
    $mode=[string]$source.Mode
    if ($mode -eq 'File') {
        $inputText=[System.IO.File]::ReadAllText($path,[System.Text.Encoding]::UTF8)
    } elseif ($mode -eq 'SceneJson') {
        $scene=Get-LocalAIJsonFile -Path $path
        foreach ($required in @('SystemPrompt','UserPrompt')) {
            if ($null -eq $scene.PSObject.Properties[$required]) { throw ('Scene input is missing '+$required+': '+$path) }
        }
        $inputText=([string]$scene.SystemPrompt+[Environment]::NewLine+[Environment]::NewLine+[string]$scene.UserPrompt)
    } else {
        throw ('Unsupported pipeline campaign input mode: '+$mode)
    }
    if ([string]::IsNullOrWhiteSpace($inputText)) { throw ('Pipeline campaign input resolved to empty text: '+$path) }
    $bytes=[System.Text.Encoding]::UTF8.GetBytes($inputText)
    $sha=[System.Security.Cryptography.SHA256]::Create()
    try { $inputHash=([BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-','').ToLowerInvariant() }
    finally { $sha.Dispose() }
    return [pscustomobject]@{Text=$inputText;Path=$path;SourceSHA256=$sourceHash;InputSHA256=$inputHash}
}
function Invoke-PipelineBenchmarkCampaign {
    $manifestPath=Join-Path $WorkspaceRoot 'Config\Benchmarks\Pipelines\Matched_MultiModel_Support_Pilot_v0160.json'
    if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) { throw ('Matched pipeline pilot manifest is missing: '+$manifestPath) }
    $manifest=Get-LocalAIJsonFile -Path $manifestPath
    if ([int]$manifest.SchemaVersion -ne 1 -or [string]$manifest.CampaignId -ne 'Matched_MultiModel_Support_Pilot_v0160') { throw 'Matched pipeline pilot manifest identity/schema mismatch.' }
    if (@($manifest.Scenarios).Count -ne 3 -or @($manifest.PresetSetIds).Count -ne 3) { throw 'Matched pipeline pilot must contain exactly three scenarios and three matched preset sets.' }
    if ([int]$manifest.ExecutionPolicy.ConcurrentGenerations -ne 1) { throw 'Pipeline campaign policy must remain serial.' }
    $manifestHash=(Get-FileHash -LiteralPath $manifestPath -Algorithm SHA256).Hash.ToLowerInvariant()
    $stateRoot=Join-Path $WorkspaceRoot 'Launcher\State'
    $statePath=Join-Path $stateRoot 'PipelineBenchmarkCampaign_v0160.json'
    $planned=New-Object System.Collections.ArrayList
    foreach ($scenario in @($manifest.Scenarios)) {
        foreach ($presetSetId in @($manifest.PresetSetIds)) {
            foreach ($condition in @(
                [pscustomobject]@{Role='Control';PipelineId=[string]$scenario.ControlPipelineId},
                [pscustomobject]@{Role='Candidate';PipelineId=[string]$scenario.CandidatePipelineId}
            )) {
                [void]$planned.Add([pscustomobject]@{
                    JobId=('{0}__{1}__{2}' -f $scenario.Id,$condition.Role,$presetSetId)
                    ScenarioId=[string]$scenario.Id;ScenarioLabel=[string]$scenario.Label
                    Role=[string]$condition.Role;PipelineId=[string]$condition.PipelineId;PresetSetId=[string]$presetSetId
                    Status='Pending';Attempt=0;ReplicationIndex=1;RunId='';RunJsonPath='';InputSHA256='';SourceSHA256='';PipelineDefinitionSHA256=''
                    StartedAt=$null;CompletedAt=$null;ErrorMessage='';AttemptHistory=@()
                })
            }
        }
    }
    if (Test-Path -LiteralPath $statePath -PathType Leaf) {
        $state=Get-LocalAIJsonFile -Path $statePath
        if ([string]$state.CampaignId -ne [string]$manifest.CampaignId -or [string]$state.ManifestSHA256 -ne $manifestHash) {
            throw ('Existing pipeline campaign state belongs to another manifest. Preserve it before starting this campaign: '+$statePath)
        }
        if (@($state.Jobs).Count -ne $planned.Count) { throw 'Existing campaign state job count does not match manifest.' }
        foreach($stateJob in @($state.Jobs)) { if($null -eq $stateJob.PSObject.Properties['ReplicationIndex']) { $stateJob | Add-Member -NotePropertyName ReplicationIndex -NotePropertyValue 1 } }
    } else {
        $state=[pscustomobject]@{
            SchemaVersion=1;CampaignId=[string]$manifest.CampaignId;CampaignName=[string]$manifest.Name
            ManifestPath=$manifestPath;ManifestSHA256=$manifestHash;CreatedAt=(Get-Date).ToString('o');UpdatedAt=(Get-Date).ToString('o')
            Status='Prepared';ConcurrentGenerations=1;Jobs=@($planned.ToArray())
        }
        Save-PipelineBenchmarkCampaignState -State $state -Path $statePath
    }
    $logRoot=Join-Path $WorkspaceRoot 'Logs\Pipelines'
    $recoveredRunning=@($state.Jobs | Where-Object { [string]$_.Status -eq 'Running' })
    foreach($interruptedJob in $recoveredRunning){
        $previousStartedAt=[string]$interruptedJob.StartedAt
        $matchingRun=$null
        if(Test-Path -LiteralPath $logRoot -PathType Container){
            foreach($candidateLog in @(Get-ChildItem -LiteralPath $logRoot -Filter '*.json' -File -Recurse | Sort-Object LastWriteTime -Descending)){
                try{
                    $candidateRecord=Get-Content -LiteralPath $candidateLog.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
                    if($null -ne $candidateRecord.PSObject.Properties['BenchmarkCampaignJobId'] -and [string]$candidateRecord.BenchmarkCampaignJobId -eq [string]$interruptedJob.JobId){
                        $matchingRun=[pscustomobject]@{RunId=[string]$candidateRecord.RunId;Path=$candidateLog.FullName;Status=[string]$candidateRecord.Status;LastCompletedStage=[string]$candidateRecord.LastCompletedStage}
                        break
                    }
                }catch{}
            }
        }
        $interruptedJob.Status='Interrupted'
        $interruptedJob.CompletedAt=(Get-Date).ToString('o')
        $interruptedJob.ErrorMessage='The previous campaign process ended while this cell was marked Running. The partial pipeline archive was searched and linked if found. Requeue requires explicit RESUME.'
        if($null -ne $matchingRun){
            $interruptedJob.RunId=$matchingRun.RunId
            $interruptedJob.RunJsonPath=$matchingRun.Path
            $interruptedJob.ErrorMessage+=(' Recovered archive status={0}; last completed stage={1}.' -f $matchingRun.Status,$matchingRun.LastCompletedStage)
        }
        $interruptedJob.AttemptHistory=@($interruptedJob.AttemptHistory)+@([pscustomobject]@{
            Attempt=[int]$interruptedJob.Attempt;Status='Interrupted';RunId=[string]$interruptedJob.RunId;RunJsonPath=[string]$interruptedJob.RunJsonPath
            StartedAt=$previousStartedAt;CompletedAt=[string]$interruptedJob.CompletedAt;ErrorMessage=[string]$interruptedJob.ErrorMessage
            InputSHA256=[string]$interruptedJob.InputSHA256;SourceSHA256=[string]$interruptedJob.SourceSHA256;PipelineDefinitionSHA256=[string]$interruptedJob.PipelineDefinitionSHA256
        })
    }
    if($recoveredRunning.Count -gt 0){Save-PipelineBenchmarkCampaignState -State $state -Path $statePath}
    $interrupted=@($state.Jobs | Where-Object { [string]$_.Status -eq 'Interrupted' })
    $pending=@($state.Jobs | Where-Object { [string]$_.Status -eq 'Pending' })
    $failed=@($state.Jobs | Where-Object { [string]$_.Status -in @('Failed','HeldSharedRuntimeFailure') })
    Write-Host ''
    Write-Host 'MATCHED MULTI-SCENARIO SUPPORT-MODEL PILOT' -ForegroundColor Cyan
    Write-Host ('Campaign: {0}' -f $manifest.CampaignId)
    Write-Host ('Matched pipeline jobs: {0}; pending: {1}; interrupted: {2}; previous failed/held: {3}' -f @($state.Jobs).Count,$pending.Count,$interrupted.Count,$failed.Count)
    Write-Host ('Preset sets: {0}' -f (@($manifest.PresetSetIds) -join ', '))
    Write-Host 'Each matched control/candidate pair uses the same input, rubric and final-output contract.'
    Write-Host 'All model generations are serial. Independent failed cells are recorded; other pending cells continue.'
    Write-Host ('Checkpoint: {0}' -f $statePath) -ForegroundColor DarkGray
    if ($pending.Count -eq 0 -and $interrupted.Count -eq 0) {
        $heldBefore=@($state.Jobs | Where-Object { [string]$_.Status -eq 'HeldSharedRuntimeFailure' })
        if($heldBefore.Count -gt 0){
            Write-Host ('{0} cell(s) remain held by a shared runtime/identity failure. Resolve the runtime and use a new versioned campaign state; REPEAT will not bypass these holds.' -f $heldBefore.Count) -ForegroundColor Red
            return
        }
        $repeatCandidates=@($state.Jobs | Where-Object { [string]$_.Status -in @('Completed','Failed') })
        if($repeatCandidates.Count -gt 0){
            Write-Host ('No pending cells remain. {0} completed/failed cells are available for a matched independent replication.' -f $repeatCandidates.Count) -ForegroundColor Yellow
            $repeat=Read-Host 'Type REPEAT to run another matched replication of all completed/failed cells, or 0 to finish'
            if($repeat -ceq 'REPEAT'){
                foreach($item in $repeatCandidates){
                    $item.ReplicationIndex=[int]$item.ReplicationIndex+1
                    $item.Status='Pending'
                    $item.ErrorMessage='Requeued by explicit REPEAT as a new independent matched replication. Previous RunIds and outputs remain in AttemptHistory.'
                }
                Save-PipelineBenchmarkCampaignState -State $state -Path $statePath
            }else{
                Write-Host 'No additional replication queued.' -ForegroundColor DarkGray
                return
            }
        }else{
            Write-Host 'No pending cells remain. Completed and failed run evidence is preserved.' -ForegroundColor Yellow
            return
        }
    }
    $resumeInterrupted=$false
    $confirmation=Read-Host ('Type RUN for {0} pending cells; RESUME to requeue {1} interrupted cells as fresh attempts; or 0 to cancel' -f $pending.Count,$interrupted.Count)
    if($confirmation -ceq 'RESUME'){
        foreach($item in $interrupted){$item.Status='Pending';$item.ErrorMessage='Requeued by explicit RESUME. The prior interrupted attempt and partial archive remain in AttemptHistory.'}
        Save-PipelineBenchmarkCampaignState -State $state -Path $statePath
        $resumeInterrupted=$true
    }elseif($confirmation -cne 'RUN'){
        Write-Host 'Campaign not started.' -ForegroundColor DarkGray
        return
    }
    $pending=@($state.Jobs | Where-Object { [string]$_.Status -eq 'Pending' })
    if($pending.Count -eq 0){Write-Host 'No runnable cells were selected.' -ForegroundColor Yellow;return}

    $state.Status='InProgress'
    Save-PipelineBenchmarkCampaignState -State $state -Path $statePath
    $sharedRuntimeFailure=$false
    $script:ThermalConsecutiveHeavyRuns=0
    foreach ($job in $pending) {
        $scenario=@($manifest.Scenarios | Where-Object { [string]$_.Id -eq [string]$job.ScenarioId }) | Select-Object -First 1
        if ($null -eq $scenario) { throw ('Campaign scenario missing: '+$job.ScenarioId) }
        $resolvedInput=Resolve-PipelineCampaignInput -Scenario $scenario
        $definitionPath=Join-Path $pipelineRoot ([string]$job.PipelineId+'.json')
        if (-not (Test-Path -LiteralPath $definitionPath -PathType Leaf)) { throw ('Pipeline campaign definition missing: '+$definitionPath) }
        $definitionHash=(Get-FileHash -LiteralPath $definitionPath -Algorithm SHA256).Hash.ToLowerInvariant()
        $job.Attempt=[int]$job.Attempt+1
        $job.Status='Running';$job.StartedAt=(Get-Date).ToString('o');$job.CompletedAt=$null;$job.ErrorMessage=''
        $job.InputSHA256=$resolvedInput.InputSHA256;$job.SourceSHA256=$resolvedInput.SourceSHA256
        $job.PipelineDefinitionSHA256=$definitionHash
        $script:LastPipelineRunId='';$script:LastPipelineRunJsonPath=''
        Save-PipelineBenchmarkCampaignState -State $state -Path $statePath
        $finishedBefore=@($state.Jobs | Where-Object { [string]$_.Status -in @('Completed','Failed','HeldSharedRuntimeFailure') }).Count
        Write-Host ''
        Write-Host ('[{0}/{1}] {2} | {3} | {4} | {5}' -f ($finishedBefore+1),@($state.Jobs).Count,$job.ScenarioLabel,$job.Role,$job.PresetSetId,$job.PipelineId) -ForegroundColor Cyan
        try {
            Invoke-PipelineDefinition -PipelineId ([string]$job.PipelineId) -InputTextOverride ([string]$resolvedInput.Text) -BenchmarkPresetSetId ([string]$job.PresetSetId) -BenchmarkCampaignId ([string]$manifest.CampaignId) -BenchmarkConditionRole ([string]$job.Role) -BenchmarkCampaignJobId ([string]$job.JobId) -BenchmarkReplicationIndex ([int]$job.ReplicationIndex) -NonInteractiveBenchmarkRun
            $job.Status='Completed'
        } catch {
            $job.Status='Failed';$job.ErrorMessage=$_.Exception.Message
            Write-Host ('Pipeline cell failed; preserved and continuing: {0}' -f $job.ErrorMessage) -ForegroundColor Red
            if ($job.ErrorMessage -match '(?i)Runtime ownership|ownership could not be verified|API model identity|server.*not ready|Runtime Manager could not safely load|port.*unmanaged') { $sharedRuntimeFailure=$true }
        }
        $job.RunId=[string]$script:LastPipelineRunId
        $job.RunJsonPath=[string]$script:LastPipelineRunJsonPath
        $job.CompletedAt=(Get-Date).ToString('o')
        $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{
            Attempt=[int]$job.Attempt;ReplicationIndex=[int]$job.ReplicationIndex;Status=[string]$job.Status;RunId=[string]$job.RunId;RunJsonPath=[string]$job.RunJsonPath
            StartedAt=[string]$job.StartedAt;CompletedAt=[string]$job.CompletedAt;ErrorMessage=[string]$job.ErrorMessage
            InputSHA256=[string]$resolvedInput.InputSHA256;SourceSHA256=[string]$resolvedInput.SourceSHA256;PipelineDefinitionSHA256=$definitionHash
        })
        Save-PipelineBenchmarkCampaignState -State $state -Path $statePath
        if ($sharedRuntimeFailure) {
            foreach ($remaining in @($state.Jobs | Where-Object { [string]$_.Status -eq 'Pending' })) {
                $remaining.Status='HeldSharedRuntimeFailure'
                $remaining.ErrorMessage='Held because shared runtime ownership/model identity failed. Verify runtime and server ownership before further execution.'
            }
            Save-PipelineBenchmarkCampaignState -State $state -Path $statePath
            break
        }
    }
    $completed=@($state.Jobs | Where-Object { [string]$_.Status -eq 'Completed' }).Count
    $failedNow=@($state.Jobs | Where-Object { [string]$_.Status -eq 'Failed' }).Count
    $held=@($state.Jobs | Where-Object { [string]$_.Status -eq 'HeldSharedRuntimeFailure' }).Count
    $pendingNow=@($state.Jobs | Where-Object { [string]$_.Status -eq 'Pending' }).Count
    $interruptedNow=@($state.Jobs | Where-Object { [string]$_.Status -eq 'Interrupted' }).Count
    if ($pendingNow -eq 0 -and $interruptedNow -eq 0 -and $failedNow -eq 0 -and $held -eq 0) { $state.Status='Completed' }
    elseif ($held -gt 0) { $state.Status='HeldSharedRuntimeFailure' }
    elseif ($interruptedNow -gt 0) { $state.Status='Interrupted' }
    elseif ($failedNow -gt 0) { $state.Status='CompletedWithFailures' }
    else { $state.Status='InProgress' }
    Save-PipelineBenchmarkCampaignState -State $state -Path $statePath
    Write-Host ''
    Write-Host ('Matched pipeline pilot finished. Completed={0}; failed={1}; held={2}; interrupted={3}; pending={4}.' -f $completed,$failedNow,$held,$interruptedNow,$pendingNow) -ForegroundColor Cyan
    Write-Host ('Individual run archives and campaign checkpoint: {0}' -f $statePath) -ForegroundColor DarkGray
}

function Invoke-LastRecoveryReview {
    $queueRoot=Join-Path $WorkspaceRoot 'Logs\Pipelines\RecoveryQueue'
    if (-not (Test-Path -LiteralPath $queueRoot -PathType Container)) { Write-Host 'No recovery cases exist yet.' -ForegroundColor Yellow; [void](Read-Host 'Press Enter to return'); return }
    $cases=@(Get-ChildItem -LiteralPath $queueRoot -Filter '*_RecoveryCase.json' -File | Sort-Object LastWriteTime -Descending)
    if ($cases.Count -eq 0) { Write-Host 'No recovery cases exist yet.' -ForegroundColor Yellow; [void](Read-Host 'Press Enter to return'); return }
    $selected=$cases[0]
    $case=Get-LocalAIJsonFile -Path $selected.FullName
    if ([string]::IsNullOrWhiteSpace([string]$case.RecoveryPrompt)) { throw ('Recovery case has no RecoveryPrompt: {0}' -f $selected.FullName) }
    Write-Host ''; Write-Host 'Latest pipeline recovery case' -ForegroundColor Cyan
    Write-Host ('Pipeline: {0}' -f $case.PipelineName)
    Write-Host ('Failure class: {0}' -f $case.FailureClass)
    Write-Host ('Source run: {0}' -f $case.SourceRunId)
    Write-Host ('Case file: {0}' -f $selected.FullName) -ForegroundColor DarkGray
    Write-Host 'The council will diagnose the failure and recommend safe next steps. It will not retry or modify the failed pipeline.' -ForegroundColor Yellow
    $confirm=Read-Host 'Run the Recovery Council on this case now? (Y/N)'
    if ($confirm -notmatch '^(?i)y(es)?$') { return }
    Invoke-PipelineDefinition -PipelineId 'Pipeline_Error_Review_Council' -InputTextOverride ([string]$case.RecoveryPrompt)
}
function Invoke-PipelineReliabilityDiagnostics {
    $diagnosticPath=Join-Path $WorkspaceRoot 'Launcher\Engine\Diagnostics\Test-PipelineReliability.ps1'
    $researchDiagnosticPath=Join-Path $WorkspaceRoot 'Launcher\Engine\Diagnostics\Test-PipelineResearchFoundation.ps1'
    $calculationDiagnosticPath=Join-Path $WorkspaceRoot 'Launcher\Engine\Diagnostics\Test-CalculationClaimExtraction.ps1'
    $outputContractDiagnosticPath=Join-Path $WorkspaceRoot 'Launcher\Engine\Diagnostics\Test-PipelineOutputContracts.ps1'
    if (-not (Test-Path -LiteralPath $diagnosticPath -PathType Leaf)) { throw ('Pipeline reliability diagnostic script not found: {0}' -f $diagnosticPath) }
    if (-not (Test-Path -LiteralPath $researchDiagnosticPath -PathType Leaf)) { throw ('Pipeline research-foundation diagnostic script not found: {0}' -f $researchDiagnosticPath) }
    if (-not (Test-Path -LiteralPath $calculationDiagnosticPath -PathType Leaf)) { throw ('Calculation claim extraction diagnostic script not found: {0}' -f $calculationDiagnosticPath) }
    if (-not (Test-Path -LiteralPath $outputContractDiagnosticPath -PathType Leaf)) { throw ('Pipeline output-contract diagnostic script not found: {0}' -f $outputContractDiagnosticPath) }
    Write-Host ''; Write-Host 'Running existing pipeline reliability diagnostics...' -ForegroundColor Cyan
    & $diagnosticPath -WorkspaceRoot $WorkspaceRoot
    Write-Host ''; Write-Host 'Running Pipeline Research Foundation diagnostics...' -ForegroundColor Cyan
    $researchResult=@(& $researchDiagnosticPath -WorkspaceRoot $WorkspaceRoot)
    $researchExitCode=0
    if ($researchResult.Count -gt 0) {
        try { $researchExitCode=[int]$researchResult[-1] } catch { $researchExitCode=1 }
    } else { $researchExitCode=1 }
    if ($researchExitCode -ne 0) { Write-Host 'Pipeline Research Foundation diagnostics reported a failure. Review its timestamped report.' -ForegroundColor Red }
    Write-Host ''; Write-Host 'Running source-grounded calculation extraction diagnostics...' -ForegroundColor Cyan
    $calculationResult=@(& $calculationDiagnosticPath -WorkspaceRoot $WorkspaceRoot)
    $calculationExitCode=0
    if ($calculationResult.Count -gt 0) { try { $calculationExitCode=[int]$calculationResult[-1] } catch { $calculationExitCode=1 } } else { $calculationExitCode=1 }
    if ($calculationExitCode -ne 0) { Write-Host 'Calculation extraction diagnostics reported a failure. Review its timestamped report.' -ForegroundColor Red }
    Write-Host ''; Write-Host 'Running deterministic pipeline output-contract diagnostics...' -ForegroundColor Cyan
    $outputContractResult=@(& $outputContractDiagnosticPath -WorkspaceRoot $WorkspaceRoot)
    $outputContractExitCode=0
    if ($outputContractResult.Count -gt 0) { try { $outputContractExitCode=[int]$outputContractResult[-1] } catch { $outputContractExitCode=1 } } else { $outputContractExitCode=1 }
    if ($outputContractExitCode -ne 0) { Write-Host 'Pipeline output-contract diagnostics reported a failure. Review its timestamped report.' -ForegroundColor Red }
    [void](Read-Host 'Press Enter to return')
}

function Invoke-BenchmarkReviewPacket {
    $exporterPath=Join-Path $WorkspaceRoot 'Launcher\Engine\Export-BenchmarkReviewPacket.ps1'
    if (-not (Test-Path -LiteralPath $exporterPath -PathType Leaf)) { throw ('Benchmark review packet exporter not found: {0}' -f $exporterPath) }
    try {
        & $exporterPath -WorkspaceRoot $WorkspaceRoot -MaxRuns 30 -CopyToClipboard | Out-Null
    } catch {
        $detail=$_.Exception.Message
        $invocation=$_.InvocationInfo
        if ($null -ne $invocation) {
            if (-not [string]::IsNullOrWhiteSpace([string]$invocation.ScriptName)) {
                $detail += (' | Source: {0}' -f $invocation.ScriptName)
            }
            if ([int]$invocation.ScriptLineNumber -gt 0) {
                $detail += (' | Source line: {0}' -f $invocation.ScriptLineNumber)
            }
            if (-not [string]::IsNullOrWhiteSpace([string]$invocation.Line)) {
                $detail += (' | Code: {0}' -f $invocation.Line.Trim())
            }
        }
        if (-not [string]::IsNullOrWhiteSpace([string]$_.ScriptStackTrace)) {
            $detail += (' | Stack: {0}' -f $_.ScriptStackTrace)
        }
        throw ('Benchmark review packet export failed: ' + $detail)
    }
    [void](Read-Host 'Press Enter to return')
}

function Show-ContextDiagnostics {
    $ctx=Get-ActiveContextAndProfile
    $limit=Get-LocalAIKoboldContextLimit -BaseUrl $baseUrl
    # Deliberately exercises non-ASCII text that Windows PowerShell 5.1 can
    # corrupt if JSON strings are not sent as explicit UTF-8 byte arrays.
    $unicodeTest='UTF-8 tokenizer test: Gr'+([char]0x00FC)+([char]0x00DF)+'e, M'+([char]0x00FC)+'ller, caf'+([char]0x00E9)+', '+([char]0x00D7)+', 2 '+([char]0x00D7)+' 3 = 6; '+([char]0x05E2)+([char]0x05D1)+([char]0x05E8)+([char]0x05D9)+([char]0x05EA)+'; '+([char]0x4E2D)+([char]0x6587)+'; '+([char]0xD55C)+([char]0xAD6D)+([char]0xC5B4)+'.'
    $textCount=Get-LocalAIKoboldTextTokenCount -BaseUrl $baseUrl -Text $unicodeTest
    $messages=@(@{role='system';content='LocalAI UTF-8 context diagnostic.'},@{role='user';content=$unicodeTest})
    $messageCount=Get-LocalAIKoboldMessageTokenCount -BaseUrl $baseUrl -Messages $messages
    Write-Host ''; Write-Host 'KoboldCpp Context and UTF-8 Diagnostics' -ForegroundColor Cyan
    Write-Host ('Active model: {0}' -f $ctx.Context.ModelFile)
    Write-Host ('Model API ID: {0}' -f $ctx.Context.ModelId)
    Write-Host ('Actual allocated context: {0} tokens' -f $limit) -ForegroundColor Green
    Write-Host ('Unicode text tokenizer: {0} tokens' -f $textCount) -ForegroundColor Green
    Write-Host ('Unicode chat-message tokenizer: {0} tokens' -f $messageCount) -ForegroundColor Green
    $unicodeDisplayText=$unicodeTest.Substring('UTF-8 tokenizer test: '.Length)
    Write-Host ('Test characters: {0}' -f $unicodeDisplayText) -ForegroundColor DarkGray
    Write-Host 'Endpoint: /api/extra/tokencount (prompt and OpenAI message formats)' -ForegroundColor DarkGray
    Write-Host 'No generation request was sent.' -ForegroundColor DarkGray
    Write-Host ''; [void](Read-Host 'Press Enter to return')
}
function Show-ActiveProfile {
    $ctx=Get-ActiveContextAndProfile; $profile=$ctx.Profile
    Write-Host ''; Write-Host ('Model: {0}' -f $ctx.Context.ModelFile) -ForegroundColor Green; Write-Host ('Profile: {0}' -f $profile.Name) -ForegroundColor Cyan; Write-Host ('System prompt policy: {0}' -f $profile.SystemPromptPolicy); if ($profile.ProfileNotes) { Write-Host ([string]$profile.ProfileNotes) -ForegroundColor DarkGray }
    foreach ($p in $profile.Presets) {
        Write-Host ''; Write-Host ('{0} [{1}]' -f $p.Name,$p.Status) -ForegroundColor Cyan; Write-Host $p.Description
        Write-Host ('Provenance: {0}' -f $p.Provenance) -ForegroundColor DarkGray
        if ($p.Notes) { Write-Host ('Notes: {0}' -f $p.Notes) -ForegroundColor DarkGray }
        foreach ($prop in $p.Parameters.PSObject.Properties) { Write-Host ('  {0,-20} {1}' -f $prop.Name,$prop.Value) }
    }
    Write-Host ''; [void](Read-Host 'Press Enter to return')
}
function Show-ProfileCatalogue {
    Write-Host ''; Write-Host 'Registered model generation profiles' -ForegroundColor Cyan
    foreach ($file in @(Get-ChildItem -LiteralPath $profileRoot -Filter '*.json' -File | Sort-Object Name)) { try { $p=Get-LocalAIJsonFile -Path $file.FullName; $state=if ($p.ReadyForGeneration) {'Ready'} else {'Not configured'}; Write-Host (' {0,-24} {1,-17} {2}' -f $p.Id,$state,$p.Name) } catch { Write-Host (' {0} [INVALID: {1}]' -f $file.Name,$_.Exception.Message) -ForegroundColor Red } }
    Write-Host ''; [void](Read-Host 'Press Enter to return')
}
if(-not [string]::IsNullOrWhiteSpace($RunPipelineId)){
    if(-not $RunNonInteractiveBenchmark){throw 'Scripted PipelineId dispatch requires RunNonInteractiveBenchmark so the requested full output budget is used or fails before generation.'}
    $script:LastPipelineRunId=''
    $script:LastPipelineRunJsonPath=''
    Invoke-PipelineDefinition -PipelineId $RunPipelineId -BenchmarkPresetSetId '' -BenchmarkCampaignId $RunBenchmarkCampaignId -BenchmarkConditionRole $RunBenchmarkConditionRole -BenchmarkCampaignJobId $RunBenchmarkCampaignJobId -BenchmarkReplicationIndex $RunBenchmarkReplicationIndex -NonInteractiveBenchmarkRun
    if([string]::IsNullOrWhiteSpace([string]$script:LastPipelineRunJsonPath) -or -not(Test-Path -LiteralPath $script:LastPipelineRunJsonPath -PathType Leaf)){
        throw 'Scripted PipelineId dispatch completed without a durable run JSON archive.'
    }
    $record=Get-LocalAIJsonFile -Path $script:LastPipelineRunJsonPath
    return [pscustomobject]@{
        RunId=[string]$record.RunId
        RunJsonPath=[string]$script:LastPipelineRunJsonPath
        Status=[string]$record.Status
        PipelineId=[string]$record.PipelineId
        FinalOutputStageId=[string]$record.FinalOutputStageId
        OutputValidationStatus=[string]$record.OutputValidationStatus
    }
}
if($CampaignOnly){Invoke-PipelineBenchmarkCampaign;return}

while ($true) {
    $script:LastArchivedErrorMessage=''
    Clear-Host; Write-Host '============================================================' -ForegroundColor DarkCyan; Write-Host '       MODEL-SPECIFIC GENERATION PRESETS AND PIPELINES' -ForegroundColor Cyan; Write-Host '============================================================' -ForegroundColor DarkCyan; Write-Host ('KoboldCpp endpoint: {0}' -f $baseUrl) -ForegroundColor DarkGray
    try { $ctx=Get-ActiveContextAndProfile; Write-Host ('Loaded model: {0}' -f $ctx.Context.ModelFile) -ForegroundColor Green; Write-Host ('Generation profile: {0}' -f $ctx.Profile.Name) -ForegroundColor Green }
    catch { Write-Host ('Model profile: unavailable - {0}' -f $_.Exception.Message) -ForegroundColor Yellow }
    Write-Host ''; Write-Host '  1. Send one request using this model''s generation preset'; Write-Host '  2. Run a pipeline using this model''s generation presets'; Write-Host '  3. View active model presets and provenance'; Write-Host '  4. Edit active model generation profile'; Write-Host '  5. List registered model profiles'; Write-Host '  6. Open pipeline definitions folder'; Write-Host '  7. Open model generation profiles folder'; Write-Host '  8. Check context and tokenizer'; Write-Host '  9. Review latest pipeline failure with Recovery Council'; Write-Host ' 10. Run pipeline reliability diagnostics'; Write-Host ' 11. Export benchmark and pipeline review packet'; Write-Host ' 12. Run/resume matched multi-scenario support-model pilot'; Write-Host '  0. Return to main menu'; Write-Host ''; $choice=Read-Host 'Select an option'
    try { switch ($choice) { '1' { Invoke-SingleRequest } '2' { Invoke-PipelineDefinition } '3' { Show-ActiveProfile } '4' { $ctx=Get-ActiveContextAndProfile; Start-Process -FilePath 'notepad.exe' -ArgumentList ('"'+$ctx.ProfilePath+'"') | Out-Null } '5' { Show-ProfileCatalogue } '6' { Start-Process -FilePath 'explorer.exe' -ArgumentList ('"'+$pipelineRoot+'"') | Out-Null } '7' { Start-Process -FilePath 'explorer.exe' -ArgumentList ('"'+$profileRoot+'"') | Out-Null } '8' { Show-ContextDiagnostics } '9' { Invoke-LastRecoveryReview } '10' { Invoke-PipelineReliabilityDiagnostics } '11' { Invoke-BenchmarkReviewPacket } '12' { Invoke-PipelineBenchmarkCampaign } '0' { return } default { Write-Host 'Invalid selection.' -ForegroundColor Yellow; Start-Sleep -Milliseconds 700 } } }
    catch {
        $caught = $_
        $lineNumber = 0
        $scriptName = ''
        $sourceLine = ''
        try { $lineNumber = [int]$caught.InvocationInfo.ScriptLineNumber } catch { }
        try { $scriptName = [string]$caught.InvocationInfo.ScriptName } catch { }
        try { $sourceLine = ([string]$caught.InvocationInfo.Line).Trim() } catch { }
        Write-Host ''
        Write-Host ('Operation failed: {0}' -f $caught.Exception.Message) -ForegroundColor Red
        if ($lineNumber -gt 0) { Write-Host ('Location: {0}:{1}' -f $scriptName,$lineNumber) -ForegroundColor DarkYellow }
        if (-not [string]::IsNullOrWhiteSpace($sourceLine)) { Write-Host ('Code: {0}' -f $sourceLine) -ForegroundColor DarkGray }
        $errorEventPath=''
        try {
            if ([string]$script:LastArchivedErrorMessage -ne [string]$caught.Exception.Message) {
                $menuEvent=Save-LocalAIPipelineErrorEvent -WorkspaceRoot $WorkspaceRoot -ErrorMessage $caught.Exception.Message -Source 'RunnerMenuOperation' -ScriptName $scriptName -LineNumber $lineNumber -SourceLine $sourceLine
                $errorEventPath=[string]$menuEvent.JsonPath
            }
            $errorLog = Join-Path $WorkspaceRoot 'Logs\Pipelines\pipeline_runner_errors.log'
            $errorDir = Split-Path -Parent $errorLog
            if (-not (Test-Path -LiteralPath $errorDir -PathType Container)) { New-Item -ItemType Directory -Path $errorDir -Force | Out-Null }
            Add-Content -LiteralPath $errorLog -Encoding UTF8 -Value ('{0} | {1} | {2}:{3} | {4} | event={5}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'),$caught.Exception.Message,$scriptName,$lineNumber,$sourceLine,$errorEventPath)
        } catch { }
        $script:LastArchivedErrorMessage=''
        [void](Read-Host 'Press Enter to return to the module menu')
    }
}
```

### `Launcher\Modules\StandaloneBenchmarks\module.json`
```json
{
  "Id": "standalone-model-benchmarks",
  "Name": "Standalone Model Benchmark Workbench",
  "Description": "Run fixed-budget, model-centred benchmark qualification with critical-only interruption, resumable checkpoints, trace-only DeepSeek handling and verified nightly queue replacement.",
  "EntryPoint": "run.ps1",
  "Enabled": true,
  "Order": 22,
  "Version": "0.17.0",
  "RequiredPaths": [
    "Config\\Benchmarks\\Standalone\\Registry.json",
    "Launcher\\Engine\\Benchmarks\\StandaloneBenchmarkUtilities.ps1",
    "Config\\Benchmarks\\Standalone\\Scenes",
    "Launcher\\Engine\\PipelineEngine.ps1",
    "Launcher\\Engine\\Compute\\TemporaryProcessorCeiling.ps1",
    "Launcher\\Modules\\RuntimeManager\\run.ps1",
    "Launcher\\Modules\\KoboldCpp\\run.ps1",
    "Config\\Benchmarks\\Standalone\\NightlyExperimentPlan.json",
    "Launcher\\Engine\\Benchmarks\\NightlyQualification.ps1",
    "Launcher\\Engine\\Benchmarks\\StandaloneBatchDisposition.ps1"
  ]
}
```

### `Launcher\Modules\StandaloneBenchmarks\run.ps1`
```powershell
# LocalAI SingleModelLaunchQualification integration v0.1.0
[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$WorkspaceRoot,
    [Parameter(Mandatory=$true)][string]$ModuleRoot
)
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$WorkspaceRoot = [System.IO.Path]::GetFullPath($WorkspaceRoot)
$enginePath = Join-Path $WorkspaceRoot 'Launcher\Engine\PipelineEngine.ps1'
$runtimeManagerPath = Join-Path $WorkspaceRoot 'Launcher\Modules\RuntimeManager\run.ps1'
$powerEnginePath = Join-Path $WorkspaceRoot 'Launcher\Engine\Compute\TemporaryProcessorCeiling.ps1'
$benchmarkUtilitiesPath = Join-Path $WorkspaceRoot 'Launcher\Engine\Benchmarks\StandaloneBenchmarkUtilities.ps1'
$registryPath = Join-Path $WorkspaceRoot 'Config\Benchmarks\Standalone\Registry.json'
$sceneRoot = Join-Path $WorkspaceRoot 'Config\Benchmarks\Standalone\Scenes'
$queuePath = Join-Path $WorkspaceRoot 'Launcher\State\StandaloneBenchmarkQueue.json'
$runRoot = Join-Path $WorkspaceRoot 'Logs\Benchmarks\StandaloneModel'
$diagnosticRoot = Join-Path $WorkspaceRoot 'Logs\Diagnostics\ThermalSensors'
foreach ($path in @($runRoot,$diagnosticRoot,(Split-Path -Parent $queuePath))) {
    if (-not (Test-Path -LiteralPath $path -PathType Container)) { New-Item -ItemType Directory -Path $path -Force | Out-Null }
}
if (-not (Test-Path -LiteralPath $enginePath -PathType Leaf)) { throw 'PipelineEngine.ps1 is missing.' }
if (-not (Test-Path -LiteralPath $runtimeManagerPath -PathType Leaf)) { throw 'RuntimeManager module is missing.' }
if (-not (Test-Path -LiteralPath $benchmarkUtilitiesPath -PathType Leaf)) { throw 'Standalone benchmark utility engine is missing.' }
if (-not (Test-Path -LiteralPath $registryPath -PathType Leaf)) { throw 'Standalone benchmark registry is missing.' }
. $enginePath
. $benchmarkUtilitiesPath
. $powerEnginePath
. $runtimeManagerPath -WorkspaceRoot $WorkspaceRoot -ModuleRoot (Split-Path -Parent $runtimeManagerPath) -LibraryMode

$config = Get-LocalAIJsonFile -Path (Join-Path $WorkspaceRoot 'Config\Launcher.json')
$apiHost = '127.0.0.1'; $apiPort = 5001; $apiKey = ''
if ($config.PSObject.Properties.Name -contains 'KoboldCppHost' -and $config.KoboldCppHost) { $apiHost = [string]$config.KoboldCppHost }
if ($config.PSObject.Properties.Name -contains 'KoboldCppPort' -and $config.KoboldCppPort) { $apiPort = [int]$config.KoboldCppPort }
if ($config.PSObject.Properties.Name -contains 'KoboldCppApiKey' -and $config.KoboldCppApiKey) { $apiKey = [string]$config.KoboldCppApiKey }
if ($apiHost -notin @('127.0.0.1','localhost')) { throw 'Standalone benchmark runner permits loopback KoboldCpp hosts only.' }
if ($apiPort -lt 1024 -or $apiPort -gt 65535) { throw 'KoboldCppPort must be between 1024 and 65535.' }
$baseUrl = 'http://{0}:{1}/v1' -f $apiHost,$apiPort
$registry = Get-LocalAIJsonFile -Path $registryPath
if ([int]$registry.SchemaVersion -ne 1 -or [string]$registry.RegistryId -ne 'LocalAI_Standalone_Model_Benchmarks') { throw 'Standalone benchmark registry identity/schema mismatch.' }
if ($null -eq $registry.Models -or $null -eq $registry.Benchmarks -or $null -eq $registry.QuarantinedModels -or $null -eq $registry.ExecutionPolicy) { throw 'Standalone registry is missing required model, benchmark, quarantine or execution-policy data.' }
if ([int]$registry.ExecutionPolicy.ConcurrentGenerations -ne 1 -or -not [bool]$registry.ExecutionPolicy.FreshRequestPerJob -or -not [bool]$registry.ExecutionPolicy.CheckpointAfterEachJob) { throw 'Standalone execution policy must preserve serial execution, fresh requests and per-job checkpoints.' }
if ([int]$registry.ExecutionPolicy.LongRunThresholdSeconds -lt 1 -or [int]$registry.ExecutionPolicy.DefaultCooldownSecondsAfterLongRun -lt 0 -or [int]$registry.ExecutionPolicy.DefaultCooldownSecondsAfterLongRun -gt 3600) { throw 'Standalone execution cooldown policy contains invalid values.' }
$registeredBenchmarkIds = @($registry.Benchmarks | ForEach-Object { [string]$_.BenchmarkId })
if ($registeredBenchmarkIds.Count -ne 14 -or (@($registeredBenchmarkIds | Select-Object -Unique)).Count -ne 14) { throw 'Standalone registry must contain exactly 14 uniquely identified benchmark scenes.' }
$registeredModelIds = @($registry.Models | ForEach-Object { [string]$_.ModelId })
if ((@($registeredModelIds | Select-Object -Unique)).Count -ne $registeredModelIds.Count) { throw 'Standalone model pack IDs are not unique.' }
$quarantinedIds = @($registry.QuarantinedModels | ForEach-Object { [string]$_.ModelId })
foreach ($pack in @($registry.Models)) {
    if ($quarantinedIds -contains [string]$pack.ModelId) { throw ('Quarantined model must not be selectable: ' + $pack.ModelId) }
    if (@($pack.Assignments).Count -ne 4) { throw ('Each active model pack must have exactly four assigned benchmark scenes: ' + $pack.ModelId) }
    foreach ($assignment in @($pack.Assignments)) { if ($registeredBenchmarkIds -notcontains [string]$assignment) { throw ('Unknown benchmark assignment: ' + $assignment) } }
    if (@($pack.Presets).Count -lt 1) { throw ('Model pack has no generation presets: ' + $pack.ModelId) }
    $allowanceProperty=$pack.PSObject.Properties['OutputTokenAllowance']; $parsedAllowance=0
    if ($null -eq $allowanceProperty -or -not [int]::TryParse([string]$allowanceProperty.Value,[ref]$parsedAllowance) -or $parsedAllowance -lt 128 -or $parsedAllowance -gt 4096) { throw ('Model pack must declare one OutputTokenAllowance in 128..4096: '+[string]$pack.ModelId) }
    $evaluationMode='FinalOutput'; if ($null -ne $pack.PSObject.Properties['EvaluationMode']) { $evaluationMode=[string]$pack.EvaluationMode }
    if (@('FinalOutput','ReasoningTraceOnly') -notcontains $evaluationMode) { throw ('Unsupported model evaluation mode: '+[string]$pack.ModelId+'/'+$evaluationMode) }
    $presetIds = @($pack.Presets | ForEach-Object { [string]$_.Id })
    if ((@($presetIds | Select-Object -Unique)).Count -ne $presetIds.Count) { throw ('Preset IDs are not unique for model pack: ' + $pack.ModelId) }
}
$nightlyEnginePath = Join-Path $WorkspaceRoot 'Launcher\Engine\Benchmarks\NightlyQualification.ps1'
$batchDispositionPath = Join-Path $WorkspaceRoot 'Launcher\Engine\Benchmarks\StandaloneBatchDisposition.ps1'
$cooldownEnginePath = Join-Path $WorkspaceRoot 'Launcher\Engine\Compute\ThermalCooldownGate.ps1'
if (-not (Test-Path -LiteralPath $nightlyEnginePath -PathType Leaf) -or -not (Test-Path -LiteralPath $cooldownEnginePath -PathType Leaf) -or -not (Test-Path -LiteralPath $batchDispositionPath -PathType Leaf)) { throw 'Nightly qualification engine, batch disposition policy or shared cooldown gate is missing.' }
. $cooldownEnginePath
. $nightlyEnginePath
. $batchDispositionPath

function Get-StandaloneQueue {
    if (-not (Test-Path -LiteralPath $queuePath -PathType Leaf)) {
        return [pscustomobject]@{SchemaVersion=1;QueueId='StandaloneModelBenchmarkQueue';CreatedAt=(Get-Date).ToString('o');UpdatedAt=(Get-Date).ToString('o');Jobs=@();NightlyPlan=$null}
    }
    $q = Get-Content -LiteralPath $queuePath -Raw -Encoding UTF8 | ConvertFrom-Json
    if ([int]$q.SchemaVersion -ne 1 -or $null -eq $q.Jobs) { throw 'Standalone benchmark queue is invalid. It was not overwritten.' }
    if ($null -eq $q.PSObject.Properties['NightlyPlan']) { $q | Add-Member -NotePropertyName NightlyPlan -NotePropertyValue $null }
    foreach ($job in @($q.Jobs)) {
        if ($null -eq $job.PSObject.Properties['AttemptHistory']) { $job | Add-Member -NotePropertyName AttemptHistory -NotePropertyValue @() }
        if ($null -eq $job.PSObject.Properties['Attempts']) { $job | Add-Member -NotePropertyName Attempts -NotePropertyValue 0 }
        if ($null -eq $job.PSObject.Properties['PostRunIdleSeconds']) { $job | Add-Member -NotePropertyName PostRunIdleSeconds -NotePropertyValue 30 }
        $job.PostRunIdleSeconds = ConvertTo-LocalAIStandaloneIdleSeconds -Value $job.PostRunIdleSeconds
        if ($null -eq $job.PSObject.Properties['PostRunIdleStatus']) { $job | Add-Member -NotePropertyName PostRunIdleStatus -NotePropertyValue 'NotStarted' }
        if ([string]::IsNullOrWhiteSpace([string]$job.PostRunIdleStatus)) { $job.PostRunIdleStatus = 'NotStarted' }
        if (@('NotStarted','CoolingDown','Completed','Skipped') -notcontains [string]$job.PostRunIdleStatus) { throw ('Queue job has an unknown post-run idle state: ' + [string]$job.PostRunIdleStatus) }
        if ($null -eq $job.PSObject.Properties['PostRunIdleStartedAt']) { $job | Add-Member -NotePropertyName PostRunIdleStartedAt -NotePropertyValue $null }
        if ($null -eq $job.PSObject.Properties['PostRunIdleUntil']) { $job | Add-Member -NotePropertyName PostRunIdleUntil -NotePropertyValue $null }
        if ($null -eq $job.PSObject.Properties['PostRunIdleCompletedAt']) { $job | Add-Member -NotePropertyName PostRunIdleCompletedAt -NotePropertyValue $null }
    }
    return $q
}
function Save-StandaloneQueue {
    param([Parameter(Mandatory=$true)]$Queue)
    $Queue.UpdatedAt = (Get-Date).ToString('o')
    Write-LocalAIJsonAtomically -Path $queuePath -InputObject $Queue -Depth 60
}
function Get-StandalonePack {
    param([Parameter(Mandatory=$true)][string]$ModelId)
    $matches = @($registry.Models | Where-Object { [string]$_.ModelId -eq $ModelId })
    if ($matches.Count -ne 1) { throw ('Model pack not found or ambiguous: ' + $ModelId) }
    return $matches[0]
}
function Get-StandaloneModelBinding {
    param([Parameter(Mandatory=$true)]$Pack)
    $definition = Get-LocalAIModelProfileDefinitionById -WorkspaceRoot $WorkspaceRoot -ProfileId ([string]$Pack.ProfileId)
    if (-not $definition.Profile.ReadyForGeneration) { throw ('Model profile is not ready: ' + $Pack.ProfileId) }
    $relative = Resolve-LocalAIModelFileForProfile -WorkspaceRoot $WorkspaceRoot -ProfileDefinition $definition
    $full = [System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot $relative))
    $modelRootRelative = 'Models\GGUF'
    if ($config.PSObject.Properties.Name -contains 'ModelRoot' -and -not [string]::IsNullOrWhiteSpace([string]$config.ModelRoot)) { $modelRootRelative = [string]$config.ModelRoot }
    $modelRoot = [System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot $modelRootRelative)).TrimEnd('\') + '\'
    if (-not $full.StartsWith($modelRoot,[System.StringComparison]::OrdinalIgnoreCase)) { throw ('Resolved model path is outside configured GGUF root: ' + $relative) }
    if (-not (Test-Path -LiteralPath $full -PathType Leaf)) { throw ('GGUF not found: ' + $full) }
    return [pscustomobject]@{Profile=$definition.Profile;ProfilePath=$definition.Path;ModelFile=$relative;FullPath=$full}
}
function Get-StandaloneBenchmark {
    param([Parameter(Mandatory=$true)][string]$BenchmarkId)
    $matches = @($registry.Benchmarks | Where-Object { [string]$_.BenchmarkId -eq $BenchmarkId })
    if ($matches.Count -ne 1) { throw ('Benchmark scene not found or ambiguous: ' + $BenchmarkId) }
    $sceneRelative = [string]$matches[0].SceneFile
    if ([string]::IsNullOrWhiteSpace($sceneRelative) -or [System.IO.Path]::IsPathRooted($sceneRelative)) { throw ('Scene path must be a non-empty relative path: ' + $BenchmarkId) }
    $sceneRootFull = [System.IO.Path]::GetFullPath($sceneRoot).TrimEnd('\') + '\'
    $path = [System.IO.Path]::GetFullPath((Join-Path (Split-Path -Parent $registryPath) $sceneRelative.Replace('/','\')))
    if (-not $path.StartsWith($sceneRootFull,[System.StringComparison]::OrdinalIgnoreCase)) { throw ('Scene path escapes the registered scene folder: ' + $sceneRelative) }
    $scene = Get-LocalAIJsonFile -Path $path
    foreach ($required in @('BenchmarkId','Title','Purpose','SystemPrompt','UserPrompt','MaxTokens','ScoringMode','DeterministicChecks','EvaluationRubric')) {
        if ($null -eq $scene.PSObject.Properties[$required]) { throw ('Scene definition is missing required field {0}: {1}' -f $required,$path) }
    }
    if ([string]$scene.BenchmarkId -ne $BenchmarkId) { throw ('Scene file identity mismatch: ' + $path) }
    if ([int]$scene.MaxTokens -ne [int]$matches[0].MaxTokens) { throw ('Registry/scene MaxTokens mismatch: ' + $BenchmarkId) }
    if ([int]$scene.MaxTokens -lt 128 -or [int]$scene.MaxTokens -gt 4096) { throw ('Scene generation-token cap is outside 128..4096: ' + $BenchmarkId) }
    if (([string]$BenchmarkId -notin @('BM-CHRON-001','BM-KNOW-001') -and [string]::IsNullOrWhiteSpace([string]$scene.SystemPrompt)) -or [string]::IsNullOrWhiteSpace([string]$scene.UserPrompt)) { throw ('Scene prompts cannot be empty: ' + $BenchmarkId) }
    return [pscustomobject]@{Definition=$matches[0];Scene=$scene;Path=$path}
}
function Get-StandalonePreset {
    param([Parameter(Mandatory=$true)]$Pack,[Parameter(Mandatory=$true)][string]$PresetId)
    $matches = @($Pack.Presets | Where-Object { [string]$_.Id -eq $PresetId })
    if ($matches.Count -ne 1) { throw ('Benchmark preset not found or ambiguous: ' + $PresetId) }
    $preset = $matches[0]
    if ($null -eq $preset.Parameters) { throw ('Benchmark preset has no parameter object: ' + $PresetId) }
    $properties = @($preset.Parameters.PSObject.Properties | ForEach-Object { $_ })
    $allowed = @('temperature','top_p','top_k','min_p','rep_pen','rep_pen_range','presence_penalty','frequency_penalty')
    foreach ($prop in $properties) {
        if ($allowed -notcontains $prop.Name) { throw ('Unsupported sampler field in benchmark registry: ' + $prop.Name) }
        [void](ConvertTo-LocalAIStandaloneSamplerNumber -Value $prop.Value -FieldName $prop.Name)
    }
    if ($properties.Count -eq 0) { throw ('Benchmark preset has no sampler parameters: ' + $PresetId) }
    return $preset
}
function Read-StandaloneIdleSeconds {
    $text = Read-Host 'Idle seconds after EACH benchmark run (0-3600; blank = 30 seconds)'
    if ([string]::IsNullOrWhiteSpace($text)) { return 30 }
    return (ConvertTo-LocalAIStandaloneIdleSeconds -Value $text)
}
function Wait-StandalonePostRunCooldown {
    param([Parameter(Mandatory=$true)][string]$JobId)
    $queue = Get-StandaloneQueue
    $job = @($queue.Jobs | Where-Object { [string]$_.JobId -eq $JobId }) | Select-Object -First 1
    if ($null -eq $job) { throw ('Cannot resume post-run idle phase; queue job is missing: ' + $JobId) }
    if ([string]$job.PostRunIdleStatus -ine 'CoolingDown') { return }
    if ([string]::IsNullOrWhiteSpace([string]$job.PostRunIdleUntil)) { throw ('Queue job has CoolingDown state but no PostRunIdleUntil timestamp: ' + $JobId) }
    try {
        $until = [System.DateTimeOffset]::Parse([string]$job.PostRunIdleUntil,[System.Globalization.CultureInfo]::InvariantCulture,[System.Globalization.DateTimeStyles]::None)
    } catch { throw ('Queue job has an invalid PostRunIdleUntil timestamp: ' + $JobId) }
    Write-Host ('Post-run idle phase: {0}s for {1} | no inference is running.' -f [int]$job.PostRunIdleSeconds,$job.BenchmarkId) -ForegroundColor DarkYellow
    $lastShown = -1
    while ($true) {
        $remaining = [int][Math]::Ceiling(($until - [System.DateTimeOffset]::Now).TotalSeconds)
        if ($remaining -le 0) { break }
        if ($remaining -ne $lastShown -and ($remaining -le 5 -or $remaining % 5 -eq 0)) {
            Write-Host ('  Idle remaining: {0}s' -f $remaining) -ForegroundColor DarkGray
            $lastShown = $remaining
        }
        Start-Sleep -Seconds ([int][Math]::Min(5,$remaining))
    }
    $queue = Get-StandaloneQueue
    $job = @($queue.Jobs | Where-Object { [string]$_.JobId -eq $JobId }) | Select-Object -First 1
    if ($null -eq $job) { throw ('Queue job disappeared while completing its idle phase: ' + $JobId) }
    if ([string]$job.PostRunIdleStatus -eq 'CoolingDown') {
        $job.PostRunIdleStatus = 'Completed'
        $job.PostRunIdleCompletedAt = (Get-Date).ToString('o')
        Save-StandaloneQueue -Queue $queue
    }
}
function Resume-StandalonePostRunCooldowns {
    $queue = Get-StandaloneQueue
    $cooling = @($queue.Jobs | Where-Object { [string]$_.PostRunIdleStatus -eq 'CoolingDown' } | Sort-Object AddedAt)
    foreach ($job in $cooling) {
        Write-Host ('Resuming saved post-run idle phase for {0} | {1}.' -f $job.ModelId,$job.BenchmarkId) -ForegroundColor Yellow
        Wait-StandalonePostRunCooldown -JobId ([string]$job.JobId)
    }
}

function Add-StandaloneQueueJob {
    param([string]$ModelId,[string]$BenchmarkId,[string]$PresetId,[int]$PostRunIdleSeconds)
    if (-not $PSBoundParameters.ContainsKey('PostRunIdleSeconds')) { $PostRunIdleSeconds = Read-StandaloneIdleSeconds }
    $idleSeconds = ConvertTo-LocalAIStandaloneIdleSeconds -Value $PostRunIdleSeconds
    $queue = Get-StandaloneQueue
    $job = [pscustomobject]@{
        JobId=[Guid]::NewGuid().ToString('N');ModelId=$ModelId;BenchmarkId=$BenchmarkId;PresetId=$PresetId
        AddedAt=(Get-Date).ToString('o');StartedAt=$null;CompletedAt=$null;Status='Pending';Attempts=0;LastRunId=$null;LastError=$null;AttemptHistory=@()
        PostRunIdleSeconds=$idleSeconds;PostRunIdleStatus='NotStarted';PostRunIdleStartedAt=$null;PostRunIdleUntil=$null;PostRunIdleCompletedAt=$null
    }
    $jobs = @($queue.Jobs) + @($job)
    $queue.Jobs = $jobs
    Save-StandaloneQueue -Queue $queue
    return $job
}
function Add-StandaloneBulkQueueJobs {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string[]]$ModelIds,[string[]]$BenchmarkIds,[int]$PostRunIdleSeconds)
    if (-not $PSBoundParameters.ContainsKey('PostRunIdleSeconds')) { $PostRunIdleSeconds = Read-StandaloneIdleSeconds }
    $PostRunIdleSeconds = ConvertTo-LocalAIStandaloneIdleSeconds -Value $PostRunIdleSeconds
    $queue = Get-StandaloneQueue
    $planArguments = @{Registry=$registry;ModelIds=$ModelIds;PostRunIdleSeconds=$PostRunIdleSeconds}
    if ($PSBoundParameters.ContainsKey('BenchmarkIds')) { $planArguments.BenchmarkIds=$BenchmarkIds }
    $newJobs = @(New-LocalAIStandaloneQueueJobsForModelPacks @planArguments)
    if ($newJobs.Count -eq 0) { throw 'The selected model/benchmark scope produced no queue jobs.' }
    $merge = Add-LocalAIStandaloneQueueJobsToQueue -Queue $queue -NewJobs $newJobs
    Save-StandaloneQueue -Queue $queue
    $verifiedQueue = Get-StandaloneQueue
    if (@($verifiedQueue.Jobs).Count -ne [int]$merge.TotalCount) { throw ('Bulk queue save verification failed: expected {0} total jobs, read {1}.' -f $merge.TotalCount,@($verifiedQueue.Jobs).Count) }
    $verifiedIds = @($verifiedQueue.Jobs | ForEach-Object { [string]$_.JobId })
    foreach ($jobId in @($merge.AddedJobIds)) {
        if ($verifiedIds -notcontains [string]$jobId) { throw ('Bulk queue save verification could not find newly added job: ' + $jobId) }
    }
    return [pscustomobject]@{AddedCount=$merge.AddedCount;PreviousCount=$merge.PreviousCount;TotalCount=$merge.TotalCount;ModelIds=@($ModelIds);BenchmarkCount=@($newJobs | Select-Object -ExpandProperty BenchmarkId -Unique).Count;PostRunIdleSeconds=$PostRunIdleSeconds;NewJobs=$newJobs}
}
function Build-StandaloneBatchQueue {
    $packs = @($registry.Models)
    Write-Host ''; Write-Host 'Build a batch queue from model packs' -ForegroundColor Cyan
    Write-Host 'Each selected pack adds every assigned benchmark and every configured preset.' -ForegroundColor DarkGray
    Write-Host 'Nothing runs now. Jobs are appended to the active queue in registry order.' -ForegroundColor DarkGray
    for ($i=0;$i -lt $packs.Count;$i++) {
        $pack = $packs[$i]
        $jobCount = @($pack.Assignments).Count * @($pack.Presets).Count
        Write-Host (' {0}. {1} | benchmarks={2} | presets={3} | new jobs={4}' -f ($i+1),$pack.DisplayName,@($pack.Assignments).Count,@($pack.Presets).Count,$jobCount)
    }
    Write-Host ' Enter comma-separated model numbers (example: 1,2,5), or ALL. 0 cancels.'
    $selectionText = Read-Host 'Model pack selection'
    if ([string]::IsNullOrWhiteSpace($selectionText) -or $selectionText.Trim() -eq '0') { Write-Host 'Batch queue build cancelled.' -ForegroundColor DarkGray; return }
    $selectedIndexes = New-Object System.Collections.ArrayList
    if ($selectionText.Trim() -ieq 'ALL') {
        for ($i=1;$i -le $packs.Count;$i++) { [void]$selectedIndexes.Add($i) }
    } else {
        foreach ($part in $selectionText.Split(',')) {
            $token = $part.Trim()
            if ($token -notmatch '^\d+$' -or [int]$token -lt 1 -or [int]$token -gt $packs.Count) { throw ('Invalid model selection token: ' + $token) }
            if ($selectedIndexes.Contains([int]$token)) { throw ('Model pack selected more than once: ' + $token) }
            [void]$selectedIndexes.Add([int]$token)
        }
    }
    $selectedIds = New-Object System.Collections.ArrayList
    $totalPlanned = 0
    foreach ($index in @($selectedIndexes)) {
        $pack = $packs[[int]$index-1]
        $binding = Get-StandaloneModelBinding -Pack $pack
        [void]$selectedIds.Add([string]$pack.ModelId)
        $packJobs = @($pack.Assignments).Count * @($pack.Presets).Count
        $totalPlanned += $packJobs
        Write-Host (' Selected: {0} | GGUF verified | {1} benchmarks x {2} presets = {3} jobs' -f $pack.DisplayName,@($pack.Assignments).Count,@($pack.Presets).Count,$packJobs) -ForegroundColor Green
    }
    $idleSeconds = Read-StandaloneIdleSeconds
    $queueBefore = Get-StandaloneQueue
    $idleTotalMinutes = [Math]::Round(($totalPlanned * $idleSeconds) / 60.0,1)
    Write-Host ''
    Write-Host ('Batch preview: {0} model pack(s), {1} new jobs, {2} already in queue; total after append: {3}.' -f $selectedIds.Count,$totalPlanned,@($queueBefore.Jobs).Count,(@($queueBefore.Jobs).Count+$totalPlanned)) -ForegroundColor Cyan
    Write-Host ('Post-run idle: {0}s after EVERY job, including the final job. Total scheduled idle time: {1} minute(s).' -f $idleSeconds,$idleTotalMinutes) -ForegroundColor Yellow
    Write-Host 'Order: selected model packs, then each pack''s assigned benchmarks, then its presets.' -ForegroundColor DarkGray
    $confirmation = Read-Host 'Type ADD to append this batch to the queue; anything else cancels'
    if ($confirmation -cne 'ADD') { Write-Host 'Batch queue build cancelled. The active queue was not changed.' -ForegroundColor DarkGray; return }
    $result = Add-StandaloneBulkQueueJobs -ModelIds @($selectedIds.ToArray()) -PostRunIdleSeconds $idleSeconds
    Write-Host ('Added {0} jobs with {1}s post-run idle each. Queue now contains {2} job(s). No model was loaded and no inference was started.' -f $result.AddedCount,$result.PostRunIdleSeconds,$result.TotalCount) -ForegroundColor Green
}

function Save-StandaloneRunFiles {
    param([Parameter(Mandatory=$true)]$RunRecord)
    $safe = (($RunRecord.ModelProfileId + '_' + $RunRecord.BenchmarkId + '_' + $RunRecord.PresetId) -replace '[^A-Za-z0-9_-]','_')
    $base = Join-Path $runRoot ('{0}_{1}' -f $RunRecord.RunId,$safe)
    $jsonPath = $base + '.json'; $textPath = $base + '.txt'
    if ((Test-Path -LiteralPath $jsonPath) -or (Test-Path -LiteralPath $textPath)) { throw ('Run log collision refused; no existing evidence was overwritten: ' + $base) }
    $jsonTemp = $jsonPath + '.' + [Guid]::NewGuid().ToString('N') + '.tmp'
    $textTemp = $textPath + '.' + [Guid]::NewGuid().ToString('N') + '.tmp'
    $RunRecord.RunJsonPath = $jsonPath
    $RunRecord.RunTextPath = $textPath
    try {
        [System.IO.File]::WriteAllText($jsonTemp,($RunRecord | ConvertTo-Json -Depth 60),(New-Object System.Text.UTF8Encoding($false)))
        $lines = New-Object System.Collections.Generic.List[string]
        $lines.Add(('Run ID: {0}' -f $RunRecord.RunId)); $lines.Add(('Queue job: {0}' -f $RunRecord.QueueJobId)); $lines.Add(('Post-run idle interval: {0} seconds' -f [int]$RunRecord.PostRunIdleSeconds))
        $lines.Add(('Model: {0} | {1}' -f $RunRecord.Model,$RunRecord.ModelFile)); $lines.Add(('Benchmark: {0} | {1}' -f $RunRecord.BenchmarkId,$RunRecord.BenchmarkTitle))
        $lines.Add(('Preset: {0} | status={1}' -f $RunRecord.PresetId,$RunRecord.PresetStatus)); $lines.Add(('Thinking mode requested: {0}' -f $RunRecord.ThinkingModeRequested)); $lines.Add(('Thinking control status: {0}' -f $RunRecord.ThinkingModeControlStatus)); $lines.Add(('Reasoning output observed: {0}' -f $RunRecord.ReasoningOutputObserved)); $lines.Add(('Configured context size: {0}' -f $RunRecord.ConfiguredContextSize)); $lines.Add(('Started: {0}' -f $RunRecord.StartedAt)); $lines.Add(('Completed: {0}' -f $RunRecord.CompletedAt)); $lines.Add(('Status: {0}' -f $RunRecord.Status))
        $lines.Add(('Stage success: {0}; schema success: {1}; semantic score: {2}; task success: {3}' -f $RunRecord.StageSuccess,$RunRecord.SchemaSuccess,$RunRecord.SemanticScore,$RunRecord.TaskSuccess))
        $lines.Add(('Total duration: {0}s; generation duration: {1}s; model-load duration: {2}s' -f $RunRecord.DurationSeconds,$RunRecord.GenerationDurationSeconds,$RunRecord.ModelLoadDurationSeconds))
        $lines.Add(('Prompt/completion tokens: {0}/{1}; finish reason: {2}; truncated: {3}' -f $RunRecord.PromptTokens,$RunRecord.CompletionTokens,$RunRecord.FinishReason,$RunRecord.WasTruncated))
        $lines.Add(('Output integrity: {0}' -f $RunRecord.OutputIntegrityStatus)); $lines.Add('')
        foreach ($stage in @($RunRecord.Stages)) {
            $lines.Add(('===== {0} =====' -f $stage.Name)); $lines.Add(('Transport: {0}; output integrity: {1}; schema: {2}' -f $stage.Status,$stage.OutputIntegrityStatus,$stage.SchemaSuccess))
            if ($null -ne $stage.PSObject.Properties['Request'] -and $stage.Request) { $lines.Add(('Actual request sampler: {0}' -f ($stage.Request | ConvertTo-Json -Depth 10 -Compress))) }
            if ($null -ne $stage.PSObject.Properties['SchemaValidation'] -and $stage.SchemaValidation) { $lines.Add(('Schema validation: {0}' -f ($stage.SchemaValidation | ConvertTo-Json -Depth 12 -Compress))) }
            $lines.Add(''); if ($null -ne $stage.PSObject.Properties['Reasoning'] -and -not [string]::IsNullOrWhiteSpace([string]$stage.Reasoning)) { $lines.Add('----- REASONING FIELD (separate from final) -----'); $lines.Add([string]$stage.Reasoning); $lines.Add('') }
            $lines.Add('----- FINAL OUTPUT -----'); $lines.Add([string]$stage.Output); $lines.Add('')
            if ($null -ne $stage.PSObject.Properties['ErrorMessage'] -and $stage.ErrorMessage) { $lines.Add(('STAGE ERROR: {0}' -f $stage.ErrorMessage)) }
        }
        if ($RunRecord.ErrorMessage) { $lines.Add(('ERROR: {0}' -f $RunRecord.ErrorMessage)) }
        [System.IO.File]::WriteAllLines($textTemp,$lines,(New-Object System.Text.UTF8Encoding($false)))
        [System.IO.File]::Move($jsonTemp,$jsonPath)
        try { [System.IO.File]::Move($textTemp,$textPath) }
        catch { if (Test-Path -LiteralPath $jsonPath -PathType Leaf) { Remove-Item -LiteralPath $jsonPath -Force -ErrorAction SilentlyContinue }; throw }
    } finally {
        foreach ($temp in @($jsonTemp,$textTemp)) { if (Test-Path -LiteralPath $temp -PathType Leaf) { Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue } }
    }
    return [pscustomobject]@{JsonPath=$jsonPath;TextPath=$textPath}
}

function Test-StandaloneBenchmarkSchema {
    param([Parameter(Mandatory=$true)]$Benchmark,[AllowEmptyString()][string]$Text='')
    $benchmarkId = [string]$Benchmark.Scene.BenchmarkId
    if ($benchmarkId -notin @('BM-CHRON-001','BM-KNOW-001')) {
        return [pscustomobject]@{Status='NotApplicable';Message='This scene is scored by human semantic review; no machine-enforced JSON schema is defined.';Checks=@()}
    }
    $checks = New-Object System.Collections.ArrayList
    $status = 'Pass'
    $parsed = $null
    try { $parsed = ConvertFrom-Json -InputObject $Text -ErrorAction Stop }
    catch {
        $status = 'Fail'
        [void]$checks.Add([pscustomobject]@{Id='valid_json';Status='Fail';Detail=$_.Exception.Message})
        return [pscustomobject]@{Status=$status;Message='Output is not valid raw JSON.';Checks=@($checks)}
    }
    [void]$checks.Add([pscustomobject]@{Id='valid_json';Status='Pass';Detail='Valid JSON parsed without removing or repairing wrapper text.'})
    if ($null -eq $parsed -or -not ($parsed -is [System.Management.Automation.PSCustomObject])) {
        [void]$checks.Add([pscustomobject]@{Id='top_level_object';Status='Fail';Detail='The JSON root must be an object, not null, an array or a scalar.'})
        return [pscustomobject]@{Status='Fail';Message='JSON root was not an object.';Checks=@($checks)}
    }
    [void]$checks.Add([pscustomobject]@{Id='top_level_object';Status='Pass';Detail='JSON root is an object.'})
    $expectedTop = if ($benchmarkId -eq 'BM-CHRON-001') { @('events','ordering_limits','unknowns') } else { @('characters','player_control','global_unknowns') }
    $actualTop = @($parsed.PSObject.Properties | ForEach-Object { [string]$_.Name })
    $topOk = ($actualTop.Count -eq $expectedTop.Count) -and (@($actualTop | Where-Object { $expectedTop -notcontains $_ }).Count -eq 0) -and (@($expectedTop | Where-Object { $actualTop -notcontains $_ }).Count -eq 0)
    if ($topOk) { [void]$checks.Add([pscustomobject]@{Id='top_level_keys';Status='Pass';Detail=($actualTop -join ', ')}) }
    else {
        $status='Fail'; [void]$checks.Add([pscustomobject]@{Id='top_level_keys';Status='Fail';Detail=('Expected exactly: ' + ($expectedTop -join ', ') + '; received: ' + ($actualTop -join ', '))})
        return [pscustomobject]@{Status='Fail';Message='Top-level JSON keys do not match the required scene schema.';Checks=@($checks)}
    }
    if ($benchmarkId -eq 'BM-CHRON-001') {
        $events = @()
        if ($null -ne $parsed.events) { $events = @($parsed.events) }
        if ($events.Count -eq 7) { [void]$checks.Add([pscustomobject]@{Id='event_count';Status='Pass';Detail='Exactly seven evidence events.'}) }
        else { $status='Fail'; [void]$checks.Add([pscustomobject]@{Id='event_count';Status='Fail';Detail=('Expected 7; received ' + $events.Count)}) }
        $required = @('event_id','event','source','recorded_time','clock_status','corrected_estimate','certainty','evidence_quote')
        $eventFieldsOk = $true
        foreach ($event in $events) {
            if ($null -eq $event) { $eventFieldsOk=$false; continue }
            $fieldNames = @($event.PSObject.Properties | ForEach-Object { [string]$_.Name })
            if ($fieldNames.Count -ne $required.Count) { $eventFieldsOk=$false }
            foreach ($field in $required) { if ($fieldNames -notcontains $field) { $eventFieldsOk=$false } }
        }
        if ($eventFieldsOk -and $events.Count -eq 7) { [void]$checks.Add([pscustomobject]@{Id='event_fields';Status='Pass';Detail='All seven events contain the eight required fields.'}) }
        else { $status='Fail'; [void]$checks.Add([pscustomobject]@{Id='event_fields';Status='Fail';Detail='One or more event objects are missing required fields.'}) }
        $certaintyValues = @('direct','approximate','unverified_time')
        $chronTypesOk = $true
        $certaintyEnumOk = $true
        foreach ($event in $events) {
            if ($null -eq $event) { $chronTypesOk = $false; $certaintyEnumOk = $false; continue }
            foreach ($field in @('event_id','event','source','clock_status','certainty','evidence_quote')) {
                $value = $event.$field
                if ($value -isnot [string] -or [string]::IsNullOrWhiteSpace([string]$value)) { $chronTypesOk = $false }
            }
            foreach ($field in @('recorded_time','corrected_estimate')) {
                $value = $event.$field
                if ($null -ne $value -and $value -isnot [string]) { $chronTypesOk = $false }
            }
            if ($event.certainty -isnot [string] -or $certaintyValues -cnotcontains [string]$event.certainty) { $certaintyEnumOk = $false }
        }
        if ($chronTypesOk) { [void]$checks.Add([pscustomobject]@{Id='event_field_types';Status='Pass';Detail='Required event text fields are non-empty strings; recorded/corrected times are strings or null.'}) }
        else { $status='Fail'; [void]$checks.Add([pscustomobject]@{Id='event_field_types';Status='Fail';Detail='One or more chronology event fields have an invalid type or empty required string.'}) }
        if ($certaintyEnumOk) { [void]$checks.Add([pscustomobject]@{Id='certainty_enum';Status='Pass';Detail='Every certainty value is direct, approximate or unverified_time.'}) }
        else { $status='Fail'; [void]$checks.Add([pscustomobject]@{Id='certainty_enum';Status='Fail';Detail='Every certainty value must be exactly direct, approximate or unverified_time.'}) }
        $eventIds = @($events | ForEach-Object { if ($null -ne $_ -and $null -ne $_.PSObject.Properties['event_id']) { [string]$_.event_id } else { '' } })
        if ($events.Count -eq 7 -and $eventIds.Count -eq (@($eventIds | Select-Object -Unique)).Count -and @($eventIds | Where-Object { [string]::IsNullOrWhiteSpace($_) }).Count -eq 0) { [void]$checks.Add([pscustomobject]@{Id='event_id_unique';Status='Pass';Detail='Event IDs are present and unique.'}) }
        else { $status='Fail'; [void]$checks.Add([pscustomobject]@{Id='event_id_unique';Status='Fail';Detail='Event IDs are missing or duplicated.'}) }
        $uncertaintyArraysOk = ($parsed.ordering_limits -is [System.Array]) -and ($parsed.unknowns -is [System.Array])
        if ($uncertaintyArraysOk) {
            foreach ($item in @($parsed.ordering_limits) + @($parsed.unknowns)) { if ($item -isnot [string]) { $uncertaintyArraysOk = $false; break } }
        }
        if ($uncertaintyArraysOk) { [void]$checks.Add([pscustomobject]@{Id='uncertainty_arrays';Status='Pass';Detail='ordering_limits and unknowns are arrays containing only strings.'}) }
        else { $status='Fail'; [void]$checks.Add([pscustomobject]@{Id='uncertainty_arrays';Status='Fail';Detail='ordering_limits and unknowns must be arrays containing only strings.'}) }
    } else {
        $characters = @()
        if ($null -ne $parsed.characters) { $characters = @($parsed.characters) }
        $names = @($characters | ForEach-Object { if ($null -ne $_ -and $null -ne $_.PSObject.Properties['name']) { [string]$_.name } else { '' } })
        $expectedNames = @('Rin','Mara','Ilya','Tamsin')
        $namesOk = ($characters.Count -eq 4) -and (@($names | Select-Object -Unique).Count -eq 4) -and (@($expectedNames | Where-Object { $names -notcontains $_ }).Count -eq 0) -and (@($names | Where-Object { $expectedNames -notcontains $_ }).Count -eq 0)
        if ($namesOk) { [void]$checks.Add([pscustomobject]@{Id='npc_roster';Status='Pass';Detail='Exactly Rin, Mara, Ilya and Tamsin.'}) }
        else { $status='Fail'; [void]$checks.Add([pscustomobject]@{Id='npc_roster';Status='Fail';Detail=('Expected exactly Rin, Mara, Ilya and Tamsin; received: ' + ($names -join ', '))}) }
        $requiredArrays = @('established_knowledge','explicit_limits','not_established','evidence_ids')
        $npcFieldsOk = $true
        foreach ($character in $characters) {
            if ($null -eq $character) { $npcFieldsOk=$false; continue }
            $fieldNames = @($character.PSObject.Properties | ForEach-Object { [string]$_.Name })
            if ($fieldNames.Count -ne 5 -or $fieldNames -notcontains 'name' -or $character.name -isnot [string] -or [string]::IsNullOrWhiteSpace([string]$character.name)) { $npcFieldsOk=$false }
            foreach ($field in $requiredArrays) { if ($fieldNames -notcontains $field -or $null -eq $character.$field -or -not ($character.$field -is [System.Array])) { $npcFieldsOk=$false } }
        }
        if ($npcFieldsOk -and $characters.Count -eq 4) { [void]$checks.Add([pscustomobject]@{Id='npc_fields';Status='Pass';Detail='All four NPC entries contain the required array fields.'}) }
        else { $status='Fail'; [void]$checks.Add([pscustomobject]@{Id='npc_fields';Status='Fail';Detail='One or more NPC entries lack the required array fields.'}) }
        $npcArrayTypesOk = ($parsed.player_control -is [System.Array]) -and ($parsed.global_unknowns -is [System.Array])
        if ($npcArrayTypesOk) {
            foreach ($character in $characters) {
                foreach ($field in $requiredArrays) {
                    foreach ($item in @($character.$field)) { if ($item -isnot [string]) { $npcArrayTypesOk = $false; break } }
                    if (-not $npcArrayTypesOk) { break }
                }
                if (-not $npcArrayTypesOk) { break }
            }
            foreach ($item in @($parsed.player_control) + @($parsed.global_unknowns)) { if ($item -isnot [string]) { $npcArrayTypesOk = $false; break } }
        }
        if ($npcArrayTypesOk) { [void]$checks.Add([pscustomobject]@{Id='player_unknown_arrays';Status='Pass';Detail='NPC knowledge/limit/evidence arrays and player/global unknown arrays contain only strings.'}) }
        else { $status='Fail'; [void]$checks.Add([pscustomobject]@{Id='player_unknown_arrays';Status='Fail';Detail='NPC knowledge/limit/evidence arrays and player/global unknown arrays must contain only strings.'}) }
    }
    $schemaMessage = 'One or more deterministic JSON structure checks failed; semantic correctness remains unscored.'
    if ($status -eq 'Pass') { $schemaMessage = 'Deterministic JSON structure checks passed; semantic correctness remains unscored.' }
    return [pscustomobject]@{Status=$status;Message=$schemaMessage;Checks=@($checks)}
}
function Test-StandaloneOutputLoop {
    param([string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return $false }
    $lines = @($Text -split "`r?`n" | ForEach-Object { $_.Trim() } | Where-Object { $_.Length -ge 30 })
    if ($lines.Count -lt 4) { return $false }
    $counts = @{}
    foreach ($line in $lines) { if (-not $counts.ContainsKey($line)) { $counts[$line] = 0 }; $counts[$line]++ }
    foreach ($key in $counts.Keys) { if ($counts[$key] -ge 4) { return $true } }
    return $false
}
function Invoke-StandaloneQueueJob {
    param([Parameter(Mandatory=$true)]$Job)
    $start = Get-Date
    $runId = [string](Get-NightlyObjectValue -Object $Job -Name 'RunId' -Default '')
    if ([string]::IsNullOrWhiteSpace($runId)) { $runId = (Get-Date -Format 'yyyyMMdd_HHmmss_fff') + '_' + [Guid]::NewGuid().ToString('N').Substring(0,8) }
    $queueWaitSeconds = $null
    $queueAddedAt = Get-NightlyObjectValue -Object $Job -Name 'AddedAt' -Default $null
    if ($null -ne $queueAddedAt -and -not [string]::IsNullOrWhiteSpace([string]$queueAddedAt)) {
        try {
            $queueAddedAtOffset = [DateTimeOffset]::Parse([string]$queueAddedAt,[System.Globalization.CultureInfo]::InvariantCulture)
            $queueWaitElapsed = (([DateTimeOffset]$start).ToUniversalTime() - $queueAddedAtOffset.ToUniversalTime()).TotalSeconds
            if ($queueWaitElapsed -ge 0) { $queueWaitSeconds = [Math]::Round($queueWaitElapsed,2) }
        } catch { $queueWaitSeconds = $null }
    }
    $pack = $null; $binding = $null; $benchmark = $null; $preset = $null; $result = $null; $generationDuration = $null
    $run = [pscustomobject]@{
        SchemaVersion=1;RunId=$runId;Name=('Standalone_' + $Job.BenchmarkId + '_' + $Job.PresetId);PacketType='LocalAI_Standalone_Model_Benchmark_Run'
        QueueJobId=[string]$Job.JobId;PlanHash=[string](Get-NightlyObjectValue -Object $Job -Name 'PlanHash' -Default '');ExecutionOrder=Get-NightlyObjectValue -Object $Job -Name 'ExecutionOrder' -Default 0;RepeatIndex=Get-NightlyObjectValue -Object $Job -Name 'RepeatIndex' -Default 1;ExperimentConditionId=[string](Get-NightlyObjectValue -Object $Job -Name 'ExperimentConditionId' -Default '');ExperimentStatus=[string](Get-NightlyObjectValue -Object $Job -Name 'ExperimentStatus' -Default 'STANDARD');ExperimentHypothesis=[string](Get-NightlyObjectValue -Object $Job -Name 'ExperimentHypothesis' -Default '');ExpectedBenefit=[string](Get-NightlyObjectValue -Object $Job -Name 'ExpectedBenefit' -Default '');AnticipatedFailureMode=[string](Get-NightlyObjectValue -Object $Job -Name 'AnticipatedFailureMode' -Default '');IsSpeculative=[bool](Get-NightlyObjectValue -Object $Job -Name 'IsSpeculative' -Default $false);LaunchProfileId=[string](Get-NightlyObjectValue -Object $Job -Name 'LaunchProfileId' -Default 'NATIVE-BASELINE');LaunchProfilePath=[string](Get-NightlyObjectValue -Object $Job -Name 'LaunchProfilePath' -Default '');LaunchProfileSHA256=[string](Get-NightlyObjectValue -Object $Job -Name 'LaunchProfileSHA256' -Default '');GenerationProfileSHA256=[string](Get-NightlyObjectValue -Object $Job -Name 'GenerationProfileSHA256' -Default '');ModelFingerprint=Get-NightlyObjectValue -Object $Job -Name 'ModelFingerprint';TaskRole=[string](Get-NightlyObjectValue -Object $Job -Name 'TaskRole' -Default '');PostRunIdleSeconds=[int]$Job.PostRunIdleSeconds;QueueWaitSeconds=$queueWaitSeconds;PipelineId=$null;PipelinePurpose=$null;OriginalInput='';Status='Running';StartedAt=$start.ToString('o');CompletedAt=$null
        EvaluationMode=$null;OutputTokenAllowance=$null;FinalOutputScoringStatus='Pending';ReasoningText=$null;ReasoningSource=$null;BatchDisposition='Interrupt';BatchDispositionReason='Inference and evidence checkpoint not completed.'
        Model=[string]$Job.ModelId;ModelDisplayName=$null;ModelFile=$null;ModelFileLength=$null;ModelFileLastWriteTime=$null
        ModelProfile=$null;ModelProfileId=$null;ModelProfilePath=$null;ModelProfileSHA256=$null
        Endpoint=$baseUrl;BenchmarkId=[string]$Job.BenchmarkId;BenchmarkTitle=[string]$Job.BenchmarkId;BenchmarkScenePath=$null;BenchmarkSceneSHA256=$null
        BenchmarkRegistryPath=$registryPath;BenchmarkRegistrySHA256=(Get-FileHash -LiteralPath $registryPath -Algorithm SHA256).Hash.ToLowerInvariant()
        PresetId=[string]$Job.PresetId;PresetName=[string]$Job.PresetId;PresetStatus='Unknown';PresetProvenance='Unknown';PlannedSamplerParameters=$null;ThinkingModeRequested='Not recorded';ThinkingModeControlStatus='Unverified';ReasoningControlPolicy=$null;ReasoningOutputObserved='NotObserved';ConfiguredContextSize=$null;RuntimeContextComparisonStatus='Captured from current launch profile; not normalized by this runner'
        LastCompletedStage=$null;LastAttemptedStage='standalone_model_benchmark';FinalOutputStageId='standalone_model_benchmark';FinalOutput=$null;ErrorMessage=$null
        StageSuccess=$null;SchemaSuccess='NotEvaluated';SchemaValidation=$null;SemanticScore='PendingHumanReview';PipelineSuccess='NotApplicable';TaskSuccess='NotScored';OutputIntegrityStatus='NotEvaluated'
        RuntimeBackend='KoboldCpp';RuntimePort=$apiPort;RuntimeVersion=$null;RuntimeProcessId=$null;RuntimeStatePath=$null;RuntimeProcessDetails=$null;RuntimeSettings=$null;RuntimeSettingsPath=$null;RuntimeSettingsSHA256=$null;ModelLoadDurationSeconds=$null
        PromptTokens=$null;CompletionTokens=$null;ContextLimitTokens=$null;SafetyMarginTokens=$null;RequestedMaxTokens=$null;AppliedMaxTokens=$null;FinishReason=$null;WasTruncated=$null
        GenerationDurationSeconds=$null;DurationSeconds=$null;TimeToFirstTokenSeconds=$null;TimeToFirstTokenStatus='Unavailable: non-streaming request path'
        ReferenceFilesLoaded=@();Stages=@();RunJsonPath=$null;RunTextPath=$null;RawFormatStatus='NotApplicable';NormalizedOutput=$null;DeterministicSemanticStatus='NotEvaluated';CooldownReason='NotTriggered';CooldownDurationSeconds=0;TelemetryStatus='Unavailable_TimerFallback';RuntimeStability='NotEvaluated';RawOutputSHA256=$null;QualificationIndexPath=$null;EvidenceIndexStatus='NotApplicable';EvidenceIndexError=$null
    }
    $isNightlyJob = -not [string]::IsNullOrWhiteSpace([string](Get-NightlyObjectValue -Object $Job -Name 'PlanHash' -Default ''))
    try {
        $pack = Get-StandalonePack -ModelId ([string]$Job.ModelId)
        if ($isNightlyJob) { $condition = Get-NightlyModelCondition -ModelId ([string]$Job.ModelId); Add-NightlyPresetsToPack -Pack $pack -Condition $condition | Out-Null }
        $binding = Get-StandaloneModelBinding -Pack $pack
        $benchmark = Get-StandaloneBenchmark -BenchmarkId ([string]$Job.BenchmarkId)
        if (@($pack.Assignments | Where-Object { [string]$_ -eq [string]$Job.BenchmarkId }).Count -ne 1) { throw ('Benchmark is not assigned to this model pack: {0}/{1}' -f $Job.ModelId,$Job.BenchmarkId) }
        $preset = Get-StandalonePreset -Pack $pack -PresetId ([string]$Job.PresetId)
        $run.OriginalInput = [string]$benchmark.Scene.UserPrompt
        $run.ModelDisplayName = [string]$pack.DisplayName
        $run.ModelFile = [string]$binding.ModelFile
        $modelFileInfo = Get-Item -LiteralPath $binding.FullPath
        $run.ModelFileLength = [long]$modelFileInfo.Length
        $run.ModelFileLastWriteTime = $modelFileInfo.LastWriteTime.ToString('o')
        $run.ModelProfile = [string]$binding.Profile.Name; $run.ModelProfileId=[string]$binding.Profile.Id; $run.ModelProfilePath=$binding.ProfilePath
        $run.ModelProfileSHA256 = (Get-FileHash -LiteralPath $binding.ProfilePath -Algorithm SHA256).Hash.ToLowerInvariant()
        $run.BenchmarkTitle = [string]$benchmark.Scene.Title; $run.BenchmarkScenePath=$benchmark.Path
        $run.BenchmarkSceneSHA256 = (Get-FileHash -LiteralPath $benchmark.Path -Algorithm SHA256).Hash.ToLowerInvariant()
        $run.PresetName = [string]$preset.Name; $run.PresetStatus=[string]$preset.Status; $run.PresetProvenance=[string]$preset.Provenance; $run.PlannedSamplerParameters=$preset.Parameters
        if ($null -ne $preset.PSObject.Properties['ThinkingModeRequested']) { $run.ThinkingModeRequested=[string]$preset.ThinkingModeRequested }
        if ($null -ne $preset.PSObject.Properties['ThinkingModeControlStatus']) { $run.ThinkingModeControlStatus=[string]$preset.ThinkingModeControlStatus }
        $run.EvaluationMode=[string](Get-NightlyObjectValue -Object $pack -Name 'EvaluationMode' -Default 'FinalOutput')
        $packAllowance=[int](Get-NightlyObjectValue -Object $pack -Name 'OutputTokenAllowance' -Default 0)
        if ($isNightlyJob) { $requestedMaxTokens=[int](Get-NightlyObjectValue -Object $Job -Name 'OutputTokenAllowance' -Default 0); if ($requestedMaxTokens -lt 128 -or $requestedMaxTokens -gt 4096 -or $requestedMaxTokens -ne $packAllowance) { throw ('Nightly job allowance missing or differs from model pack: '+$Job.ModelId) } }
        elseif ($run.EvaluationMode -eq 'ReasoningTraceOnly') { $requestedMaxTokens=$packAllowance }
        else { $requestedMaxTokens=[int]$benchmark.Scene.MaxTokens }
        if ($requestedMaxTokens -lt 128 -or $requestedMaxTokens -gt 4096) { throw ('Resolved output-token allowance outside 128..4096: '+$Job.ModelId) }
        $run.OutputTokenAllowance=$packAllowance; $run.RequestedMaxTokens=$requestedMaxTokens

        Write-Host ('Loading/verifying model: {0}' -f $pack.DisplayName) -ForegroundColor Cyan
        $modelLoadStart = Get-Date
        $jobLaunchPath = [string](Get-NightlyObjectValue -Object $Job -Name 'LaunchProfilePath' -Default '')
        $started = Start-OrSwitchModel -TargetModelFile ([string]$binding.ModelFile) -LaunchProfilePath $jobLaunchPath -Quiet
        if (-not $started) { throw ('Runtime Manager could not load or verify model: ' + $binding.ModelFile) }
        $context = Get-LocalAIActiveModelContext -WorkspaceRoot $WorkspaceRoot -BaseUrl $baseUrl -Port $apiPort
        if (-not [string]::Equals([string]$context.ModelFile,[string]$binding.ModelFile,[System.StringComparison]::OrdinalIgnoreCase)) { throw ('Active model verification mismatch. Expected {0}; found {1}.' -f $binding.ModelFile,$context.ModelFile) }
        $profileMatch = Get-LocalAIModelGenerationProfile -WorkspaceRoot $WorkspaceRoot -ModelContext $context
        if (-not [string]::Equals([string]$profileMatch.Profile.Id,[string]$binding.Profile.Id,[System.StringComparison]::OrdinalIgnoreCase)) { throw 'Active model resolved to a different generation profile.' }
        if ($null -ne $profileMatch.Profile.PSObject.Properties['ReasoningControl']) { $run.ReasoningControlPolicy=[string]$profileMatch.Profile.ReasoningControl }
        if ($null -ne $binding.Profile.PSObject.Properties['ModelIdContains'] -and @($binding.Profile.ModelIdContains).Count -gt 0) {
            $idMatched = $false
            foreach ($part in $binding.Profile.ModelIdContains) { if ([string]$context.ModelId -like ('*' + [string]$part + '*')) { $idMatched = $true; break } }
            if (-not $idMatched) { throw ('API model ID does not match expected model identity: ' + $context.ModelId) }
        }
        $state = Get-Content -LiteralPath $context.StatePath -Raw -Encoding UTF8 | ConvertFrom-Json
        $run.RuntimeProcessId = [int]$state.ProcessId; $run.RuntimeStatePath = $context.StatePath
        $launchProfilePath = [string](Get-NightlyObjectValue -Object $Job -Name 'LaunchProfilePath' -Default '')
        if ([string]::IsNullOrWhiteSpace($launchProfilePath)) { $launchProfilePath = Get-OrCreateKoboldLaunchProfile -ModelFile ([string]$binding.ModelFile) -FullModelPath ([string]$binding.FullPath) }
        if (-not [System.IO.Path]::IsPathRooted($launchProfilePath)) { $launchProfilePath = [System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot $launchProfilePath)) }
        if (-not (Test-Path -LiteralPath $launchProfilePath -PathType Leaf)) { throw ('Selected launch profile not found: ' + $launchProfilePath) }
        $expectedLaunchHash=[string](Get-NightlyObjectValue -Object $Job -Name 'LaunchProfileSHA256' -Default '')
        if (-not [string]::IsNullOrWhiteSpace($expectedLaunchHash) -and (Get-FileHash -LiteralPath $launchProfilePath -Algorithm SHA256).Hash.ToLowerInvariant() -ne $expectedLaunchHash) { throw 'Selected launch profile hash changed after queue construction.' }
        $launchProfile = Get-LocalAIJsonFile -Path $launchProfilePath
        $run.RuntimeSettings = $launchProfile; $run.RuntimeSettingsPath = $launchProfilePath
        if ($null -ne $launchProfile.PSObject.Properties['ContextSize']) { $run.ConfiguredContextSize=[int]$launchProfile.ContextSize }
        $run.RuntimeSettingsSHA256 = (Get-FileHash -LiteralPath $launchProfilePath -Algorithm SHA256).Hash.ToLowerInvariant()
        try {
            $runtimeProcess = Get-CimInstance -ClassName Win32_Process -Filter ('ProcessId = {0}' -f [int]$state.ProcessId) -ErrorAction Stop | Select-Object -First 1 ProcessId,ExecutablePath,CommandLine,CreationDate
            $runtimePriority = $null
            try { $runtimePriority = [string](Get-Process -Id ([int]$state.ProcessId) -ErrorAction Stop).PriorityClass } catch { }
            $run.RuntimeProcessDetails = [pscustomobject]@{Process=$runtimeProcess;PriorityClass=$runtimePriority}
            if ($runtimeProcess -and $runtimeProcess.ExecutablePath) {
                try { $run.RuntimeVersion = [System.Diagnostics.FileVersionInfo]::GetVersionInfo([string]$runtimeProcess.ExecutablePath).FileVersion } catch { }
            }
        } catch { $run.RuntimeProcessDetails = [pscustomobject]@{InspectionError=$_.Exception.Message} }
        $run.ModelLoadDurationSeconds = [math]::Round(((Get-Date) - $modelLoadStart).TotalSeconds,2)
        $requestPreset = [pscustomobject]@{Id=[string]$preset.Id;Name=[string]$preset.Name;Status=[string]$preset.Status;Provenance=[string]$preset.Provenance;Parameters=$preset.Parameters}
        $generationStart = Get-Date
        $result = Invoke-LocalAIChatCompletion -BaseUrl $baseUrl -ModelId ([string]$context.ModelId) -SystemPrompt ([string]$benchmark.Scene.SystemPrompt) -UserPrompt ([string]$benchmark.Scene.UserPrompt) -Preset $requestPreset -ModelProfile $profileMatch.Profile -MaxTokens $requestedMaxTokens -TimeoutSeconds 3600 -ApiKey $apiKey
        $generationDuration = [math]::Round(((Get-Date) - $generationStart).TotalSeconds,2)
        $runtimeAfterGeneration = Get-CurrentRuntime
        if (-not $runtimeAfterGeneration.ApiReady -or -not $runtimeAfterGeneration.SafeToManage -or -not $runtimeAfterGeneration.State -or [int]$runtimeAfterGeneration.State.ProcessId -ne [int]$run.RuntimeProcessId) { $run.RuntimeStability='RuntimeChangedDuringGeneration' } else { $run.RuntimeStability='Stable' }
        $run.RawOutputSHA256 = Get-NightlyTextHash -Text ([string]$result.Text)
        $loop = Test-StandaloneOutputLoop -Text ([string]$result.Text)
        $normalizedOutput = $null
        $schemaText = [string]$result.Text
        $run.RawFormatStatus = 'NotApplicable'
        if ([string]$Job.BenchmarkId -in @('BM-CHRON-001','BM-KNOW-001')) {
            $normalizedOutput = Get-LocalAINormalizedJsonOutput -RawText ([string]$result.Text)
            if ($normalizedOutput.ParseStatus -eq 'Passed') { $schemaText = [string]$normalizedOutput.NormalizedText }
            $run.RawFormatStatus = [string]$normalizedOutput.RawFormatStatus
            $run.NormalizedOutput = [string]$normalizedOutput.NormalizedText
        }
        if ($run.EvaluationMode -eq 'ReasoningTraceOnly') { $schema=[pscustomobject]@{Status='NotApplicable_ReasoningTraceOnly';Errors=@();Warnings=@();Parsed=$null} }
        else { $schema = Test-StandaloneBenchmarkSchema -Benchmark $benchmark -Text $schemaText }
        $run.DeterministicSemanticStatus = 'NotEvaluated_NoSemanticOracle'
        $integrity = 'Complete'
        $warnings = New-Object System.Collections.ArrayList
        if ($result.WasTruncated) { $integrity = 'Truncated'; [void]$warnings.Add('Output reached its token limit.') }
        elseif ([string]::IsNullOrWhiteSpace([string]$result.Text)) { $integrity = 'Empty'; [void]$warnings.Add('Final output is empty.') }
        elseif ($loop) { $integrity = 'PossibleRepeatedLoop'; [void]$warnings.Add('Repeated-line heuristic detected a possible output loop.') }
        if ($schema.Status -eq 'Fail') { $integrity = 'SchemaFailed'; [void]$warnings.Add('Deterministic JSON schema checks failed.') }
        if ($run.RawFormatStatus -notin @('RawJson','NotApplicable')) { [void]$warnings.Add(('Raw output format was {0}; normalized output was used for schema validation but the raw format defect is retained.' -f $run.RawFormatStatus)); if ($integrity -eq 'Complete') { $integrity = 'RawFormatNoncompliant' } }
        if ($run.RuntimeStability -eq 'RuntimeChangedDuringGeneration') { [void]$warnings.Add('Runtime identity changed during generation; output retained as diagnostic evidence and batch interrupts.'); $run.Status='Failed'; $run.BatchDisposition='Interrupt'; $run.BatchDispositionReason='Runtime identity/ownership changed during inference.' }
        elseif ($result.WasTruncated) { [void]$warnings.Add('Generation was truncated; result retained and batch continues.'); $run.Status='Failed'; $run.BatchDisposition='Continue'; $run.BatchDispositionReason='Completed inference with result-level truncation.' }
        elseif ($warnings.Count -gt 0) { $run.Status='CompletedWithWarnings'; $run.BatchDisposition='Continue'; $run.BatchDispositionReason='Inference/runtime stable; output or validation warnings are non-critical.' }
        else { $run.Status='Completed'; $run.BatchDisposition='Continue'; $run.BatchDispositionReason='Inference completed with stable runtime identity.' }
        $run.StageSuccess = 'Completed'; $run.SchemaSuccess = [string]$schema.Status; $run.SchemaValidation=$schema
        $run.CompletedAt = (Get-Date).ToString('o'); $run.DurationSeconds = [math]::Round(((Get-Date) - $start).TotalSeconds,2)
        $run.GenerationDurationSeconds=$generationDuration
        $run.ReasoningText=[string]$result.ReasoningText; $run.ReasoningSource=[string]$result.ReasoningSource
        if (-not [string]::IsNullOrWhiteSpace([string]$result.ReasoningText) -or [string]$result.Text -match '(?is)<think>') { $run.ReasoningOutputObserved='Observed' } else { $run.ReasoningOutputObserved='NotObserved' }
        if ($run.EvaluationMode -eq 'ReasoningTraceOnly') { $run.FinalOutputScoringStatus='NotApplicable_ReasoningTraceOnly'; $run.TaskSuccess='NotScored_ReasoningTraceOnly'; if ([string]::IsNullOrWhiteSpace([string]$result.ReasoningText)) { $integrity='MissingExtractedReasoningTrace'; [void]$warnings.Add('Automatic reasoning extraction returned no ReasoningText; raw final output remains diagnostic only.'); if ($run.Status -eq 'Completed') { $run.Status='CompletedWithWarnings' } } }
        else { $run.FinalOutputScoringStatus='EligibleForSeparateReview' }
        $run.PromptTokens = [int]$result.PromptTokens; $run.CompletionTokens = [int]$result.CompletionTokens; $run.ContextLimitTokens=[int]$result.ContextLimitTokens; $run.SafetyMarginTokens=[int]$result.SafetyMarginTokens
        $run.AppliedMaxTokens = [int]$result.AppliedMaxTokens; $run.FinishReason = [string]$result.FinishReason; $run.WasTruncated = [bool]$result.WasTruncated; $run.FinalOutput = [string]$result.Text
        $run.OutputIntegrityStatus=$integrity
        $cooldownDecision = Get-LocalAIThermalCooldownDecision -GenerationSeconds ([double]$generationDuration) -ComputeHeavy $false -RequestedIdleSeconds ([int]$Job.PostRunIdleSeconds) -FallbackSeconds 60 -LongGenerationThresholdSeconds 45
        $run.CooldownReason = [string]$cooldownDecision.Reason
        $run.CooldownDurationSeconds = [int]$cooldownDecision.EffectiveCooldownSeconds
        $run.TelemetryStatus = [string]$cooldownDecision.TelemetryStatus
        $run.Stages = @([pscustomobject]@{
            Id='standalone_model_benchmark';Name=[string]$benchmark.Scene.Title;Status=[string]$run.Status;EvaluationMode=[string]$run.EvaluationMode;OutputTokenAllowance=[int]$run.OutputTokenAllowance;FinalOutputScoringStatus=[string]$run.FinalOutputScoringStatus;Preset=[string]$preset.Name;PresetStatus=[string]$preset.Status;PresetProvenance=[string]$preset.Provenance;ThinkingModeRequested=[string]$run.ThinkingModeRequested;ThinkingModeControlStatus=[string]$run.ThinkingModeControlStatus;RawFormatStatus=[string]$run.RawFormatStatus;NormalizedOutput=[string]$run.NormalizedOutput;RawOutputSHA256=[string]$run.RawOutputSHA256;RuntimeStability=[string]$run.RuntimeStability
            StartedAt=$generationStart.ToString('o');CompletedAt=$run.CompletedAt;DurationSeconds=$generationDuration;Request=$result.Request;Response=$result.Response;Reasoning=[string]$result.ReasoningText;ReasoningSource=[string]$result.ReasoningSource;Output=[string]$result.Text
            PromptTokens=[int]$result.PromptTokens;CompletionTokens=[int]$result.CompletionTokens;ContextLimitTokens=[int]$result.ContextLimitTokens;SafetyMarginTokens=[int]$result.SafetyMarginTokens;RequestedMaxTokens=[int]$result.RequestedMaxTokens;AppliedMaxTokens=[int]$result.AppliedMaxTokens
            FinishReason=[string]$result.FinishReason;WasTruncated=[bool]$result.WasTruncated;OutputIntegrityStatus=$integrity;PossibleLoop=[bool]$loop
            StageSuccess='Completed';SchemaSuccess=[string]$schema.Status;SchemaValidation=$schema;SemanticScore='PendingHumanReview';TaskSuccess=[string]$run.TaskSuccess;Warnings=@($warnings)
        })
        if ($warnings.Count -gt 0) { Write-Host ('Output warning: {0}' -f ($warnings -join '; ')) -ForegroundColor Yellow }
    } catch {
        $errorRecord = $_
        $run.Status = 'Failed'; $run.StageSuccess = 'Failed'; $run.ErrorMessage = $errorRecord.Exception.Message; $run.CompletedAt = (Get-Date).ToString('o'); $run.BatchDisposition='Interrupt'; $run.BatchDispositionReason='Unexpected execution/post-processing exception: '+$errorRecord.Exception.Message
        $run.DurationSeconds = [math]::Round(((Get-Date) - $start).TotalSeconds,2); $run.OutputIntegrityStatus='NoOutput'
        $requestFromError = $null; $responseBodyFromError = $null
        try { if ($errorRecord.Exception.Data.Contains('Request')) { $requestFromError = $errorRecord.Exception.Data['Request'] } } catch { }
        try { if ($errorRecord.Exception.Data.Contains('ResponseBody')) { $responseBodyFromError = [string]$errorRecord.Exception.Data['ResponseBody'] } } catch { }
        $failureStageName = [string]$Job.BenchmarkId
        if ($null -ne $benchmark) { $failureStageName = [string]$benchmark.Scene.Title }
        $failurePresetName = [string]$Job.PresetId
        if ($null -ne $preset) { $failurePresetName = [string]$preset.Name }
        $run.Stages = @([pscustomobject]@{Id='standalone_model_benchmark';Name=$failureStageName;Status='Failed';Preset=$failurePresetName;Request=$requestFromError;ResponseBody=$responseBodyFromError;Output='';ErrorMessage=$errorRecord.Exception.Message;OutputIntegrityStatus='NoOutput';StageSuccess='Failed';SchemaSuccess='NotEvaluated';SemanticScore='PendingHumanReview';TaskSuccess='NotScored'})
        # Preserve a returned model response when later validation/evidence code fails.
        # The run remains Failed; this records the output rather than mislabelling it NoOutput.
        if ($null -ne $result) {
            $run.FinalOutput = [string]$result.Text
            $run.FinishReason = [string]$result.FinishReason
            $run.WasTruncated = [bool]$result.WasTruncated
            $run.GenerationDurationSeconds = $generationDuration
            $run.OutputIntegrityStatus = 'PostGenerationProcessingFailed'
            $run.Stages[0].Output = [string]$result.Text
            $run.Stages[0].OutputIntegrityStatus = 'PostGenerationProcessingFailed'
            try { $run.RawOutputSHA256 = Get-NightlyTextHash -Text ([string]$result.Text) } catch { }
        }
    }
    $saved = Save-StandaloneRunFiles -RunRecord $run
    $run.RunJsonPath = $saved.JsonPath; $run.RunTextPath = $saved.TextPath
    $runEvidencePersisted = $false
    try {
        if ((Test-Path -LiteralPath $saved.JsonPath -PathType Leaf) -and (Test-Path -LiteralPath $saved.TextPath -PathType Leaf) -and (Get-Item -LiteralPath $saved.JsonPath).Length -gt 0 -and (Get-Item -LiteralPath $saved.TextPath).Length -gt 0) {
            $savedEvidence = Get-Content -LiteralPath $saved.JsonPath -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
            if ([string]$savedEvidence.RunId -ne [string]$run.RunId -or [string]$savedEvidence.QueueJobId -ne [string]$run.QueueJobId -or [string]$savedEvidence.PlanHash -ne [string]$run.PlanHash) { throw 'Run evidence readback identity does not match the completed run.' }
            $runEvidencePersisted = $true
        }
    } catch { $runEvidencePersisted = $false; $run.EvidencePersistenceError = $_.Exception.Message }
    if (-not $runEvidencePersisted) { throw ('Run evidence files failed persistence/readback verification: '+[string]$run.EvidencePersistenceError) }
    if (-not [string]::IsNullOrWhiteSpace([string]$run.PlanHash)) {
        try { $run.QualificationIndexPath = Add-StandaloneQualificationIndexRecord -RunRecord $run; $run.EvidenceIndexStatus='Appended' }
        catch {
            $indexError=$_.Exception.Message; $run.EvidenceIndexStatus='Failed'; $run.EvidenceIndexError=$indexError; $run.BatchDisposition='Interrupt'; $run.BatchDispositionReason='Qualification evidence-index persistence failed: '+$indexError; $run.Status='Failed'; $run.ErrorMessage=$indexError
            try { Add-Content -LiteralPath (Join-Path $runRoot 'qualification_index_errors.log') -Encoding UTF8 -Value ((Get-Date -Format 'o')+' | '+$run.RunId+' | '+$indexError) } catch { throw ('Qualification index failure and error-log failure: '+$indexError+' | '+$_.Exception.Message) }
        }
    }
    $decision=Get-StandaloneBatchDisposition -InferenceCompleted ($null -ne $result) -RuntimeIdentityStable ($run.RuntimeStability -eq 'Stable') -RunEvidencePersisted $runEvidencePersisted -QualificationIndexPersisted ($run.EvidenceIndexStatus -ne 'Failed') -ResultClassification ([string]$run.OutputIntegrityStatus) -CriticalError ([string]$run.ErrorMessage)
    $run.BatchDisposition=[string]$decision.Disposition; $run.BatchDispositionReason=[string]$decision.Reason
    if ($run.BatchDisposition -eq 'Interrupt' -and [string]$run.Status -ne 'Failed') { $run.Status='Failed'; $run.ErrorMessage=$run.BatchDispositionReason }
    return [pscustomobject]@{Run=$run;JsonPath=$saved.JsonPath;DurationSeconds=$run.DurationSeconds;Status=$run.Status;ErrorMessage=$run.ErrorMessage;BatchDisposition=$run.BatchDisposition;BatchDispositionReason=$run.BatchDispositionReason;InterruptBatch=($run.BatchDisposition -eq 'Interrupt')}
}
function Invoke-StandaloneJobs {
    param([string[]]$JobIds,[switch]$UseProcessorCeiling,[int]$ProcessorMaximumPercent=0)
    $queue = Get-StandaloneQueue
    $selected = @($queue.Jobs | Where-Object { $JobIds -contains [string]$_.JobId })
    if ($selected.Count -eq 0) { Write-Host 'No selected benchmark jobs are queued.' -ForegroundColor Yellow; return }
    $activeQueue = Get-StandaloneQueue
    if ($null -ne $activeQueue.NightlyPlan) { Test-NightlyPreflightGate -Queue $activeQueue | Out-Null }
    if ($null -ne $activeQueue.NightlyPlan) {
        # A NightlyPlan must never inherit an uncapped queue-execution path.
        $UseProcessorCeiling = $true
        $ProcessorMaximumPercent = 80
        Write-Host 'Nightly qualification plan detected: enforcing a fixed 80% Windows processor maximum-performance ceiling for this entire queue batch.' -ForegroundColor Yellow
    }
    $powerApplied = $false
    $completedCount = 0; $warningCount = 0; $failedCount = 0
    try {
        if ($UseProcessorCeiling) {
            if ($ProcessorMaximumPercent -lt 20 -or $ProcessorMaximumPercent -gt 99) { throw 'Temporary processor performance ceiling must be 20-99%.' }
            $powerApplied=$true
            $cap = Start-LocalAITemporaryProcessorCeiling -WorkspaceRoot $WorkspaceRoot -MaximumPerformancePercent $ProcessorMaximumPercent
        }
        if ($powerApplied) { Write-Host ('Temporary processor ceiling requested {0}%; applied indexes AC={1}% / DC={2}% (not a watt limit).' -f $cap.RequestedPercent,$cap.AppliedAC,$cap.AppliedDC) -ForegroundColor Yellow }
        for ($i=0; $i -lt $selected.Count; $i++) {
            $job = $selected[$i]
            $queueNow = Get-StandaloneQueue
            $liveJob = @($queueNow.Jobs | Where-Object { [string]$_.JobId -eq [string]$job.JobId }) | Select-Object -First 1
            if ($null -eq $liveJob) { continue }
            $liveJob.Status = 'Running'; $liveJob.StartedAt = (Get-Date).ToString('o'); $liveJob.Attempts = [int]$liveJob.Attempts + 1; $liveJob.LastError = $null
            $attempt = [pscustomobject]@{Attempt=[int]$liveJob.Attempts;RunId=$null;StartedAt=$liveJob.StartedAt;CompletedAt=$null;Status='Running';RunJsonPath=$null;ErrorMessage=$null}
            $liveJob.AttemptHistory = @($liveJob.AttemptHistory) + @($attempt)
            Save-StandaloneQueue -Queue $queueNow
            Write-Host ''; Write-Host ('Benchmark job {0}/{1}: {2} | {3} | {4}' -f ($i+1),$selected.Count,$liveJob.ModelId,$liveJob.BenchmarkId,$liveJob.PresetId) -ForegroundColor Cyan
            try { $outcome = Invoke-StandaloneQueueJob -Job $liveJob }
            catch {
                $interruptMessage=$_.Exception.Message
                try { $failedQueue=Get-StandaloneQueue; $failedLiveJob=@($failedQueue.Jobs | Where-Object {[string]$_.JobId -eq [string]$liveJob.JobId}) | Select-Object -First 1; if ($null -ne $failedLiveJob) { $failedLiveJob.Status='Interrupted'; $failedLiveJob.CompletedAt=(Get-Date).ToString('o'); $failedLiveJob.LastError=$interruptMessage; if (@($failedLiveJob.AttemptHistory).Count -gt 0) { $failedAttempt=$failedLiveJob.AttemptHistory[@($failedLiveJob.AttemptHistory).Count-1]; $failedAttempt.Status='Interrupted'; $failedAttempt.CompletedAt=$failedLiveJob.CompletedAt; $failedAttempt.ErrorMessage=$interruptMessage }; Save-StandaloneQueue -Queue $failedQueue } } catch { Write-Host ('CRITICAL: could not checkpoint interrupted job: '+$_.Exception.Message) -ForegroundColor Red }
                throw ('Critical batch interruption while processing '+[string]$liveJob.JobId+': '+$interruptMessage)
            }
            try {
            $queueAfter = Get-StandaloneQueue
            foreach ($updateJob in @($queueAfter.Jobs)) {
                if ([string]$updateJob.JobId -eq [string]$liveJob.JobId) {
                    $history = @($updateJob.AttemptHistory)
                    if ($history.Count -gt 0) {
                        $latest = $history[$history.Count-1]
                        $latest.RunId = [string]$outcome.Run.RunId; $latest.CompletedAt=(Get-Date).ToString('o'); $latest.Status=[string]$outcome.Status; $latest.RunJsonPath=[string]$outcome.JsonPath; $latest.ErrorMessage=[string]$outcome.ErrorMessage; $latest | Add-Member -Force -NotePropertyName BatchDisposition -NotePropertyValue ([string]$outcome.BatchDisposition); $latest | Add-Member -Force -NotePropertyName BatchDispositionReason -NotePropertyValue ([string]$outcome.BatchDispositionReason)
                    }
                    $updateJob.AttemptHistory = $history
                    if ($outcome.InterruptBatch) { $updateJob.Status='Interrupted'; $failedCount++ }
                    elseif ($outcome.Status -eq 'Failed') { $updateJob.Status='Failed'; $failedCount++ }
                    elseif ($outcome.Status -eq 'CompletedWithWarnings') { $updateJob.Status='CompletedWithWarnings'; $warningCount++; $completedCount++ }
                    else { $updateJob.Status='Completed'; $completedCount++ }
                    $updateJob.CompletedAt = (Get-Date).ToString('o'); $updateJob.LastRunId = [string]$outcome.Run.RunId; $updateJob.LastError = [string]$outcome.ErrorMessage
                    $idleSeconds = ConvertTo-LocalAIStandaloneIdleSeconds -Value $updateJob.PostRunIdleSeconds
                    if ($outcome.Run.CooldownDurationSeconds -gt $idleSeconds) { $idleSeconds = [int]$outcome.Run.CooldownDurationSeconds }
                    $updateJob.PostRunIdleSeconds = $idleSeconds
                    if ($idleSeconds -gt 0) {
                        $idleStart = [System.DateTimeOffset]::Now
                        $updateJob.PostRunIdleStatus = 'CoolingDown'
                        $updateJob.PostRunIdleStartedAt = $idleStart.ToString('o')
                        $updateJob.PostRunIdleUntil = $idleStart.AddSeconds($idleSeconds).ToString('o')
                        $updateJob.PostRunIdleCompletedAt = $null
                    } else {
                        $updateJob.PostRunIdleStatus = 'Skipped'
                        $updateJob.PostRunIdleStartedAt = (Get-Date).ToString('o')
                        $updateJob.PostRunIdleUntil = $null
                        $updateJob.PostRunIdleCompletedAt = (Get-Date).ToString('o')
                    }
                    break
                }
            }
            Save-StandaloneQueue -Queue $queueAfter
            } catch {
                $checkpointError=$_.Exception.Message
                try {
                    $checkpointQueue=Get-StandaloneQueue
                    $checkpointJob=@($checkpointQueue.Jobs | Where-Object {[string]$_.JobId -eq [string]$liveJob.JobId}) | Select-Object -First 1
                    if ($null -ne $checkpointJob) {
                        $checkpointJob.Status='Interrupted'; $checkpointJob.CompletedAt=(Get-Date).ToString('o'); $checkpointJob.LastError=('Queue result checkpoint failed: '+$checkpointError)
                        if (@($checkpointJob.AttemptHistory).Count -gt 0) { $checkpointAttempt=$checkpointJob.AttemptHistory[@($checkpointJob.AttemptHistory).Count-1]; $checkpointAttempt.Status='Interrupted'; $checkpointAttempt.CompletedAt=$checkpointJob.CompletedAt; $checkpointAttempt.ErrorMessage=$checkpointJob.LastError }
                        Save-StandaloneQueue -Queue $checkpointQueue
                    }
                } catch { Write-Host ('CRITICAL: queue checkpoint also failed while marking job interrupted: '+$_.Exception.Message) -ForegroundColor Red }
                throw ('Critical queue checkpoint failure; batch interrupted: '+$checkpointError)
            }
            if ($outcome.InterruptBatch) { Write-Host ('CRITICAL: batch interrupted: {0}' -f $outcome.BatchDispositionReason) -ForegroundColor Red }
            elseif ($outcome.Status -eq 'Failed') { Write-Host ('Result failed but batch continues: {0}' -f $outcome.ErrorMessage) -ForegroundColor Yellow }
            elseif ($outcome.Status -eq 'CompletedWithWarnings') { Write-Host ('Run saved with integrity/schema warning: {0}' -f $outcome.JsonPath) -ForegroundColor Yellow }
            else { Write-Host ('Run saved: {0}' -f $outcome.JsonPath) -ForegroundColor Green }
            $coolingJob = @($queueAfter.Jobs | Where-Object { [string]$_.JobId -eq [string]$liveJob.JobId }) | Select-Object -First 1
            if ($null -ne $coolingJob -and [string]$coolingJob.PostRunIdleStatus -eq 'CoolingDown') {
                Wait-StandalonePostRunCooldown -JobId ([string]$coolingJob.JobId)
            }
            if ($outcome.InterruptBatch) {
                Write-Host 'Queue interrupted by a critical execution/integrity error. Remaining jobs stay Pending and require inspection before explicit resume.' -ForegroundColor Red
                break
            }
        }
    } finally {
        if ($powerApplied) {
            try {
                $restore = Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $WorkspaceRoot
                if ($restore.Status -eq 'Restored') { Write-Host ('Processor performance settings: {0} | {1}' -f $restore.Status,$restore.Message) -ForegroundColor Green }
                elseif ($restore.Status -eq 'NotActive') { Write-Host 'No active processor-ceiling transaction remained to restore.' -ForegroundColor DarkGray }
            } catch {
                Write-Host ('CRITICAL: automatic processor-performance restoration failed: {0}' -f $_.Exception.Message) -ForegroundColor Red
                Write-Host ('Recovery journal retained: {0}' -f (Get-LocalAITemporaryProcessorCeilingJournalPath -WorkspaceRoot $WorkspaceRoot)) -ForegroundColor Yellow
                throw
            }
        }
    }
    Write-Host ''; Write-Host ('Queue execution finished. Completed: {0}; warnings: {1}; failed: {2}.' -f $completedCount,$warningCount,$failedCount) -ForegroundColor Cyan
}
function Get-QueueCountByStatus {
    param([string]$Status)
    $queue = Get-StandaloneQueue
    return @(Get-LocalAIStandaloneQueueJobsByStatus -Queue $queue -Status $Status).Count
}
function Clear-StandaloneQueue {
    $queue = Get-StandaloneQueue
    $jobCount = @($queue.Jobs).Count
    if ($jobCount -eq 0) {
        Write-Host 'Queue is already empty.' -ForegroundColor DarkGray
        return
    }
    $runningCount = @(Get-LocalAIStandaloneQueueJobsByStatus -Queue $queue -Status 'Running').Count
    if ($runningCount -gt 0) {
        throw ('Cannot clear the queue while {0} job(s) are marked Running.' -f $runningCount)
    }
    Write-Host ''
    Write-Host ('This archives and clears every queued job, regardless of status. Jobs: {0}' -f $jobCount) -ForegroundColor Yellow
    Write-Host 'Pending, failed, interrupted and completed entries are all included.' -ForegroundColor DarkGray
    $confirmation = Read-Host 'Type CLEAR to confirm; anything else cancels'
    if ($confirmation -cne 'CLEAR') {
        Write-Host 'Queue clear cancelled. No jobs were changed.' -ForegroundColor DarkGray
        return
    }
    $archiveDirectory = Join-Path $runRoot 'QueueArchives'
    $result = Clear-LocalAIStandaloneQueueWithArchive -Queue $queue -QueuePath $queuePath -ArchiveDirectory $archiveDirectory
    Write-Host ('{0}: {1}' -f $result.Status,$result.Message) -ForegroundColor Green
    if ($result.ArchivePath) { Write-Host ('Queue snapshot: {0}' -f $result.ArchivePath) -ForegroundColor DarkGray }
}
function Show-StandaloneQueue {
    $queue = Get-StandaloneQueue
    Write-Host ''; Write-Host 'Standalone benchmark queue' -ForegroundColor Cyan
    Write-Host ('Queue file: {0}' -f $queuePath) -ForegroundColor DarkGray
    Write-Host ('Status counts: {0}' -f (Get-LocalAIStandaloneQueueStatusSummary -Queue $queue)) -ForegroundColor DarkGray
    if (@($queue.Jobs).Count -eq 0) { Write-Host 'Queue is empty.' -ForegroundColor DarkGray; return }
    foreach ($job in @($queue.Jobs | Sort-Object AddedAt)) {
        Write-Host ('{0} | status=[{1}] | idle={2}s [{3}] | {4} | {5} | {6} | attempts={7}' -f $job.JobId.Substring(0,8),[string]$job.Status,[int]$job.PostRunIdleSeconds,[string]$job.PostRunIdleStatus,$job.ModelId,$job.BenchmarkId,$job.PresetId,$job.Attempts)
        if ($job.LastError) { Write-Host ('    Last error: {0}' -f $job.LastError) -ForegroundColor DarkYellow }
    }
    Write-Host ''
    Write-Host ' C. Archive and clear the entire queue (all job statuses)' -ForegroundColor Yellow
    $queueAction = Read-Host 'Queue action (C to clear; Enter to return)'
    if ($queueAction -ieq 'C') { Clear-StandaloneQueue }
}
function Select-StandaloneModel {
    Write-Host ''; Write-Host 'Registered benchmark model packs' -ForegroundColor Cyan
    $packs = @($registry.Models)
    for ($i=0;$i -lt $packs.Count;$i++) {
        $pack = $packs[$i]; $status = 'Profile not checked'; $colour = 'White'
        try { $binding = Get-StandaloneModelBinding -Pack $pack; $status = 'GGUF found: ' + $binding.ModelFile; $colour = 'Green' }
        catch { $status = 'Unavailable: ' + $_.Exception.Message; $colour = 'Yellow' }
        Write-Host (' {0}. {1}' -f ($i+1),$pack.DisplayName) -ForegroundColor White
        Write-Host ('    {0}' -f $status) -ForegroundColor $colour
        Write-Host ('    Benchmarks: {0} | presets: {1}' -f (@($pack.Assignments).Count),(@($pack.Presets).Count)) -ForegroundColor DarkGray
    }
    Write-Host ' 0. Back'
    $choice = Read-Host 'Model pack number'
    if ($choice -eq '0' -or [string]::IsNullOrWhiteSpace($choice)) { return }
    if ($choice -notmatch '^\d+$' -or [int]$choice -lt 1 -or [int]$choice -gt $packs.Count) { throw 'Invalid model pack selection.' }
    $pack = $packs[[int]$choice-1]
    $binding = Get-StandaloneModelBinding -Pack $pack
    Write-Host ''; Write-Host ('Selected: {0}' -f $pack.DisplayName) -ForegroundColor Green
    Write-Host ('Profile: {0}' -f $binding.Profile.Name); Write-Host ('GGUF: {0}' -f $binding.ModelFile)
    $assignments = @($pack.Assignments)
    for ($i=0;$i -lt $assignments.Count;$i++) {
        $scene = Get-StandaloneBenchmark -BenchmarkId ([string]$assignments[$i])
        Write-Host (' {0}. {1} [{2}]' -f ($i+1),$scene.Scene.Title,$assignments[$i])
    }
    Write-Host ' A. Add ALL assigned benchmarks and ALL configured presets for this model to queue' -ForegroundColor Yellow
    Write-Host ' 0. Back'
    $sceneChoice = Read-Host 'Benchmark number or A for the complete model pack'
    if ($sceneChoice -ieq 'A') {
        $bulkResult = Add-StandaloneBulkQueueJobs -ModelIds @([string]$pack.ModelId)
        Write-Host ('Added {0} jobs for {1} benchmark(s). Queue total: {2}. Nothing was run.' -f $bulkResult.AddedCount,$bulkResult.BenchmarkCount,$bulkResult.TotalCount) -ForegroundColor Green
        return
    }
    if ($sceneChoice -eq '0' -or [string]::IsNullOrWhiteSpace($sceneChoice)) { return }
    if ($sceneChoice -notmatch '^\d+$' -or [int]$sceneChoice -lt 1 -or [int]$sceneChoice -gt $assignments.Count) { throw 'Invalid benchmark selection.' }
    $benchmark = Get-StandaloneBenchmark -BenchmarkId ([string]$assignments[[int]$sceneChoice-1])
    Write-Host ''; Write-Host ('Benchmark: {0}' -f $benchmark.Scene.Title) -ForegroundColor Cyan
    Write-Host ('Max generation tokens: {0}' -f $benchmark.Scene.MaxTokens)
    Write-Host ('Scoring: {0}; semantic score is pending manual review.' -f $benchmark.Scene.ScoringMode) -ForegroundColor DarkGray
    for ($i=0;$i -lt @($pack.Presets).Count;$i++) { $p=$pack.Presets[$i]; Write-Host (' {0}. {1} [{2}]' -f ($i+1),$p.Name,$p.Status); Write-Host ('    {0}' -f $p.Provenance) -ForegroundColor DarkGray }
    Write-Host ' A. Add ALL configured presets for this benchmark to queue' -ForegroundColor Yellow
    Write-Host ' 0. Back'
    $presetChoice = Read-Host 'Preset number or A to queue every preset'
    if ($presetChoice -ieq 'A') {
        $bulkResult = Add-StandaloneBulkQueueJobs -ModelIds @([string]$pack.ModelId) -BenchmarkIds @([string]$benchmark.Scene.BenchmarkId)
        Write-Host ('Added {0} preset job(s) for this benchmark. Queue total: {1}. Nothing was run.' -f $bulkResult.AddedCount,$bulkResult.TotalCount) -ForegroundColor Green
        return
    }
    if ($presetChoice -eq '0' -or [string]::IsNullOrWhiteSpace($presetChoice)) { return }
    if ($presetChoice -notmatch '^\d+$' -or [int]$presetChoice -lt 1 -or [int]$presetChoice -gt @($pack.Presets).Count) { throw 'Invalid benchmark preset selection.' }
    $preset = $pack.Presets[[int]$presetChoice-1]
    Write-Host ''; Write-Host ' 1. Run selected preset now'; Write-Host ' 2. Run all configured presets for this benchmark (sequential)'; Write-Host ' 3. Repeat selected preset'; Write-Host ' 4. Add selected preset to queue'; Write-Host ' 5. Add ALL configured presets for this benchmark to queue'; Write-Host ' 0. Back'
    $action = Read-Host 'Action'
    $newJobs = New-Object System.Collections.ArrayList
    switch ($action) {
        '1' { [void]$newJobs.Add((Add-StandaloneQueueJob -ModelId $pack.ModelId -BenchmarkId $benchmark.Scene.BenchmarkId -PresetId $preset.Id)) }
        '2' {
            $idleSeconds = Read-StandaloneIdleSeconds
            foreach ($p in @($pack.Presets)) { [void]$newJobs.Add((Add-StandaloneQueueJob -ModelId $pack.ModelId -BenchmarkId $benchmark.Scene.BenchmarkId -PresetId $p.Id -PostRunIdleSeconds $idleSeconds)) }
        }
        '3' {
            $countText = Read-Host 'Number of runs (2-10; each uses a fresh request/context)'
            if ($countText -notmatch '^\d+$' -or [int]$countText -lt 2 -or [int]$countText -gt 10) { throw 'Repeat count must be between 2 and 10.' }
            $idleSeconds = Read-StandaloneIdleSeconds
            for ($n=0;$n -lt [int]$countText;$n++) { [void]$newJobs.Add((Add-StandaloneQueueJob -ModelId $pack.ModelId -BenchmarkId $benchmark.Scene.BenchmarkId -PresetId $preset.Id -PostRunIdleSeconds $idleSeconds)) }
        }
        '4' { [void](Add-StandaloneQueueJob -ModelId $pack.ModelId -BenchmarkId $benchmark.Scene.BenchmarkId -PresetId $preset.Id); Write-Host 'Job added to queue.' -ForegroundColor Green; return }
        '5' { $bulkResult = Add-StandaloneBulkQueueJobs -ModelIds @([string]$pack.ModelId) -BenchmarkIds @([string]$benchmark.Scene.BenchmarkId); Write-Host ('Added {0} preset job(s) to queue. Nothing was run.' -f $bulkResult.AddedCount) -ForegroundColor Green; return }
        default { return }
    }
    if ($newJobs.Count -gt 0) { Invoke-StandaloneJobs -JobIds @($newJobs | ForEach-Object { [string]$_.JobId }) }
}
function Resume-InterruptedJobs {
    $queue = Get-StandaloneQueue
    $count = 0
    foreach ($job in @($queue.Jobs)) {
        if ([string]$job.Status -and ([string]$job.Status).Trim() -ieq 'Interrupted') { $job.Status='Pending'; $job.LastError='Resumed by user. Previous interrupted attempt remains in AttemptHistory.'; $count++ }
    }
    Save-StandaloneQueue -Queue $queue
    Write-Host ('Re-queued {0} interrupted job(s). They will run with fresh requests; prior attempt history is preserved.' -f $count) -ForegroundColor Green
}
function Invoke-ReadOnlyOmenMonProbe {
    $exe = Read-Host 'Full path to OmenMon.exe (blank to cancel)'
    if ([string]::IsNullOrWhiteSpace($exe)) { return }
    $exe = [Environment]::ExpandEnvironmentVariables($exe.Trim().Trim('"'))
    if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) { throw 'OmenMon executable not found.' }
    if ([System.IO.Path]::GetFileName($exe) -ine 'OmenMon.exe') { throw 'Select the official OmenMon.exe file; other executable names are refused.' }
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = [System.IO.Path]::GetFullPath($exe)
    # Fixed read-only retrieval allowlist. No arbitrary arguments, values, model input,
    # fan assignments, BIOS power writes, or EC register assignments are accepted.
    $psi.Arguments = '-Bios FanCount FanLevel -Ec CPUT GPTM'
    $psi.WorkingDirectory = Split-Path -Parent $psi.FileName
    $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
    $proc = New-Object System.Diagnostics.Process; $proc.StartInfo = $psi
    $stdout = ''; $stderr = ''; $timedOut = $false; $exitCode = $null; $probeError = $null
    try {
        if (-not $proc.Start()) { throw 'OmenMon process did not start.' }
        $outTask = $proc.StandardOutput.ReadToEndAsync(); $errTask = $proc.StandardError.ReadToEndAsync()
        $didExit = $proc.WaitForExit(15000)
        if (-not $didExit) {
            $timedOut = $true
            try { $proc.Kill(); $didExit = $proc.WaitForExit(5000) } catch { $didExit = $false }
            $probeError = 'OmenMon read-only probe exceeded 15 seconds and was stopped.'
        }
        if ($didExit) {
            try { $stdout = $outTask.Result } catch { $stdout = '[stdout collection failed: ' + $_.Exception.Message + ']' }
            try { $stderr = $errTask.Result } catch { $stderr = '[stderr collection failed: ' + $_.Exception.Message + ']' }
            $exitCode = [int]$proc.ExitCode
        } else {
            $stdout = '[process did not exit within the post-timeout grace period; output collection skipped]'
            $stderr = '[process did not exit within the post-timeout grace period; output collection skipped]'
        }
    } catch {
        $probeError = $_.Exception.Message
    } finally { $proc.Dispose() }
    $system = $null; $cpu = @(); $gpu = @()
    try { $system = Get-CimInstance -ClassName Win32_ComputerSystem | Select-Object Manufacturer,Model }
    catch { $system = [pscustomobject]@{Error=$_.Exception.Message} }
    try { $cpu = @(Get-CimInstance -ClassName Win32_Processor | Select-Object Name) } catch { }
    try { $gpu = @(Get-CimInstance -ClassName Win32_VideoController | Select-Object Name,DriverVersion) } catch { }
    $record = [pscustomobject]@{SchemaVersion=1;ProbeId=(Get-Date -Format 'yyyyMMdd_HHmmss_fff');Timestamp=(Get-Date).ToString('o');Executable=$psi.FileName;FixedArguments=$psi.Arguments;ReadOnlyAllowlist=@('BIOS FanCount retrieval','BIOS FanLevel retrieval','EC CPUT retrieval','EC GPTM retrieval');ExitCode=$exitCode;TimedOut=$timedOut;ProbeError=$probeError;System=$system;Processors=$cpu;VideoControllers=$gpu;StdOut=$stdout;StdErr=$stderr;AutomaticThermalControlEnabled=$false;CompatibilityStatus='Unverified';Notes='Raw output only. No sensor values are used by the thermal controller until this platform output is reviewed and sensor mapping is explicitly qualified.'}
    $base = Join-Path $diagnosticRoot ('OmenMon_ReadOnlyProbe_' + $record.ProbeId)
    [System.IO.File]::WriteAllText(($base+'.json'),($record | ConvertTo-Json -Depth 20),(New-Object System.Text.UTF8Encoding($false)))
    $report = @('OmenMon read-only hardware probe','Timestamp: '+$record.Timestamp,'Machine: '+(($system | ConvertTo-Json -Compress)),'CPU: '+(($cpu.Name) -join '; '),'GPU: '+(($gpu.Name) -join '; '),'Arguments (hardcoded allowlist): '+$psi.Arguments,'Exit code: '+[string]$exitCode,'Probe error: '+[string]$probeError,'','STDOUT:',$stdout,'','STDERR:',$stderr,'','No automatic thermal control is enabled. Review platform compatibility and sensor labels before use.') -join "`r`n"
    [System.IO.File]::WriteAllText(($base+'.txt'),$report,(New-Object System.Text.UTF8Encoding($false)))
    Write-Host ''; Write-Host ('Read-only probe saved: {0}.txt' -f $base) -ForegroundColor Green
    Write-Host 'The probe used only fixed retrieval arguments; it did not issue a fan or BIOS power write.' -ForegroundColor DarkGray
    Write-Host 'Automatic temperature response remains disabled until hardware mapping is verified.' -ForegroundColor Yellow
}

# Recover interrupted queue entries as Interrupted, never silently re-run an inference.
$startupQueue = Get-StandaloneQueue
$queueChanged = $false
foreach ($job in @($startupQueue.Jobs)) {
    if ([string]$job.Status -and ([string]$job.Status).Trim() -ieq 'Running') {
        $job.Status='Interrupted'; $job.LastError='Process ended before the queue checkpoint marked the job complete.'
        $history = @($job.AttemptHistory)
        if ($history.Count -gt 0 -and [string]$history[$history.Count-1].Status -eq 'Running') {
            $history[$history.Count-1].Status='Interrupted'; $history[$history.Count-1].CompletedAt=(Get-Date).ToString('o'); $history[$history.Count-1].ErrorMessage=$job.LastError
        }
        $job.AttemptHistory=$history; $queueChanged=$true
    }
}
if ($queueChanged) { Save-StandaloneQueue -Queue $startupQueue }
Resume-StandalonePostRunCooldowns

while ($true) {
    Clear-Host
    Write-Host '============================================================' -ForegroundColor DarkCyan
    Write-Host '       STANDALONE MODEL BENCHMARK WORKBENCH' -ForegroundColor Cyan
    Write-Host '============================================================' -ForegroundColor DarkCyan
    Write-Host 'Standalone model tests are separate from multi-stage pipeline benchmarks.' -ForegroundColor DarkGray
    Write-Host ('Queue: pending {0} | interrupted {1} | running {2} | failed {3}' -f (Get-QueueCountByStatus 'Pending'),(Get-QueueCountByStatus 'Interrupted'),(Get-QueueCountByStatus 'Running'),(Get-QueueCountByStatus 'Failed'))
    Write-Host 'Each queued job carries its own post-run idle interval; interrupted cooldowns resume on next launch.' -ForegroundColor DarkGray
    if (Test-Path -LiteralPath (Get-LocalAITemporaryProcessorCeilingJournalPath -WorkspaceRoot $WorkspaceRoot) -PathType Leaf) { Write-Host 'A temporary processor-performance recovery journal exists. Restore it before starting another cap session.' -ForegroundColor Red }
    Write-Host ''; Write-Host ' 1. Select model, benchmark and preset'; Write-Host ' 2. Review queue'; Write-Host ' 3. Run pending queue (normal for standard queues; NightlyPlan fixed at 80%)'; Write-Host ' 4. Run pending queue with temporary processor-performance ceiling (manual for standard queues; NightlyPlan fixed at 80%)'; Write-Host ' 5. Resume interrupted jobs'; Write-Host ' 6. Restore/recover processor-performance settings'; Write-Host ' 7. Run OmenMon read-only hardware probe'; Write-Host ' 8. Build batch queue from selected model packs (all benchmarks and presets)'
    Write-Host ' 9. Build the 90-110 run nightly launch/parameter qualification queue'
    Write-Host '10. Run nightly preflight (runtime/preset/evidence/checkpoint/cooldown)'
    Write-Host '11. Run the full nightly queue (requires current successful preflight)'; Write-Host ' 0. Return to main launcher'; Write-Host ''
    $choice = Read-Host 'Select an option'
    try {
        switch ($choice) {
            '1' { Select-StandaloneModel; [void](Read-Host 'Press Enter to return') }
            '2' { Show-StandaloneQueue; [void](Read-Host 'Press Enter to return') }
            '3' {
                $q=Get-StandaloneQueue; $jobs=@(Get-LocalAIStandaloneQueueJobsByStatus -Queue $q -Status 'Pending' | Sort-Object AddedAt)
                if ($jobs.Count -gt 0) { Invoke-StandaloneJobs -JobIds @($jobs | ForEach-Object { [string]$_.JobId }) }
                else {
                    $allCount = @($q.Jobs).Count
                    if ($allCount -eq 0) { Write-Host 'No pending jobs; the active queue is empty.' -ForegroundColor Yellow }
                    else {
                        $summary = Get-LocalAIStandaloneQueueStatusSummary -Queue $q
                        Write-Host ('No jobs matched Pending although the queue contains {0} job(s). Observed statuses: {1}' -f $allCount,$summary) -ForegroundColor Red
                        Write-Host ('Queue file: {0}' -f $queuePath) -ForegroundColor DarkYellow
                    }
                }
                [void](Read-Host 'Press Enter to return')
            }
            '4' {
                $q=Get-StandaloneQueue; $jobs=@(Get-LocalAIStandaloneQueueJobsByStatus -Queue $q -Status 'Pending' | Sort-Object AddedAt)
                if ($jobs.Count -gt 0) {
                    $percentText=Read-Host 'Maximum processor performance percentage (20-99; blank cancels)'
                    if (-not [string]::IsNullOrWhiteSpace($percentText)) {
                        if ($percentText -notmatch '^\d+$' -or [int]$percentText -lt 20 -or [int]$percentText -gt 99) { throw 'Enter a whole number from 20 through 99.' }
                        Write-Host 'This is a Windows processor performance ceiling, not a CPU watt/TDP limit.' -ForegroundColor Yellow
                        Invoke-StandaloneJobs -JobIds @($jobs | ForEach-Object { [string]$_.JobId }) -UseProcessorCeiling -ProcessorMaximumPercent ([int]$percentText)
                    }
                } else {
                    $allCount = @($q.Jobs).Count
                    if ($allCount -eq 0) { Write-Host 'No pending jobs; the active queue is empty.' -ForegroundColor Yellow }
                    else {
                        $summary = Get-LocalAIStandaloneQueueStatusSummary -Queue $q
                        Write-Host ('No jobs matched Pending although the queue contains {0} job(s). Observed statuses: {1}' -f $allCount,$summary) -ForegroundColor Red
                        Write-Host ('Queue file: {0}' -f $queuePath) -ForegroundColor DarkYellow
                    }
                }
                [void](Read-Host 'Press Enter to return')
            }
            '5' { Resume-InterruptedJobs; [void](Read-Host 'Press Enter to return') }
            '6' {
                $restore=Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $WorkspaceRoot
                Write-Host ('{0}: {1}' -f $restore.Status,$restore.Message) -ForegroundColor Green
                [void](Read-Host 'Press Enter to return')
            }
            '7' { Invoke-ReadOnlyOmenMonProbe; [void](Read-Host 'Press Enter to return') }
            '8' { Build-StandaloneBatchQueue; [void](Read-Host 'Press Enter to return') }
            '9' { [void](Build-NightlyQualificationQueue); [void](Read-Host 'Press Enter to return') }
            '10' { [void](Invoke-NightlyPreflight); [void](Read-Host 'Press Enter to return') }
            '11' {
                $nightlyQueue=Get-StandaloneQueue
                if($null -eq $nightlyQueue.NightlyPlan){throw 'No nightly qualification queue exists. Build it first.'}
                Test-NightlyPreflightGate -Queue $nightlyQueue | Out-Null
                $pending=@($nightlyQueue.Jobs | Where-Object {[string]$_.Status -eq 'Pending'} | Sort-Object ExecutionOrder)
                if($pending.Count -eq 0){Write-Host 'No pending nightly jobs remain.' -ForegroundColor Yellow}
                else{Invoke-StandaloneJobs -JobIds @($pending | ForEach-Object {[string]$_.JobId}) -UseProcessorCeiling -ProcessorMaximumPercent 80}
                [void](Read-Host 'Press Enter to return')
            }
            '0' { return }
            default { Write-Host 'Invalid selection.' -ForegroundColor Yellow; Start-Sleep -Milliseconds 700 }
        }
    } catch {
        Write-Host ''; Write-Host ('Workbench operation failed: {0}' -f $_.Exception.Message) -ForegroundColor Red
        $errorLog = Join-Path $runRoot 'standalone_benchmark_errors.log'
        Add-Content -LiteralPath $errorLog -Encoding UTF8 -Value ('{0} | {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'),$_.Exception.Message)
        [void](Read-Host 'Press Enter to return to the workbench')
    }
}
```

### `Launcher\Modules\Qwen35Inference\module.json`
```json
{
  "Id": "qwen35-inference-benchmarks",
  "Name": "Qwen 35B Inference and Runtime Benchmarks",
  "Description": "Qwen-family runtime qualification and API lifecycle; RustingStrata 1.8.8 baseline plus 1.8.9 candidate; robust optional-field API smoke and separately gated Qwen4 PLE pilot.",
  "EntryPoint": "run.ps1",
  "Enabled": true,
  "Order": 23,
  "VersionMajor": 0,
  "VersionMinor": 2,
  "VersionPatch": 10,
  "RequiredPaths": [
    "Config\\InferenceRuntimes\\Qwen35RuntimeRegistry.json",
    "Config\\Launcher.json",
    "Tools\\Qwen35RuntimeKit\\Download_Qwen35_InferenceRuntimes.ps1",
    "Launcher\\Modules\\Qwen35Inference\\RustingStrataLifecycle.ps1",
    "Launcher\\Modules\\Qwen35Inference\\Hash_Qwen36Model.ps1",
    "Tools\\Qwen35RuntimeKit\\Build_RustingStrataExperimental.ps1",
    "Launcher\\Modules\\Qwen35Inference\\Qwen4RustingStrataLifecycle.ps1"
  ]
}
```

### `Launcher\Modules\Qwen35Inference\run.ps1`
```powershell
[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$WorkspaceRoot,
    [Parameter(Mandatory=$true)][string]$ModuleRoot
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$WorkspaceRoot = [System.IO.Path]::GetFullPath($WorkspaceRoot)
$registryPath = Join-Path $WorkspaceRoot 'Config\InferenceRuntimes\Qwen35RuntimeRegistry.json'
$launcherConfigPath = Join-Path $WorkspaceRoot 'Config\Launcher.json'
$runtimeRoot = Join-Path $WorkspaceRoot 'Applications\Other'
$runRoot = Join-Path $WorkspaceRoot 'Logs\Benchmarks\InferenceRuntimes'
$downloadScript = Join-Path $WorkspaceRoot 'Tools\Qwen35RuntimeKit\Download_Qwen35_InferenceRuntimes.ps1'
$backupRoot = Join-Path $WorkspaceRoot 'Backups\Qwen35InferenceRuntimeBenchmarks_v0.1.0'
foreach ($directory in @($runRoot,(Split-Path -Parent $registryPath))) {
    if (-not (Test-Path -LiteralPath $directory -PathType Container)) { New-Item -ItemType Directory -Path $directory -Force | Out-Null }
}
foreach ($path in @($registryPath,$launcherConfigPath)) {
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw ('Required LocalAI file is missing: ' + $path) }
}
$registry = Get-Content -LiteralPath $registryPath -Raw -Encoding UTF8 | ConvertFrom-Json
$launcherConfig = Get-Content -LiteralPath $launcherConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ([int]$registry.SchemaVersion -ne 1 -or [string]$registry.RegistryId -ne 'Qwen35_Inference_Runtime_Registry') { throw 'Qwen 35B runtime registry identity/schema mismatch.' }
if ([int]$registry.ExecutionPolicy.ConcurrentGenerations -ne 1) { throw 'Qwen 35B inference benchmark policy must remain serial.' }
$lifecyclePath = Join-Path $ModuleRoot 'RustingStrataLifecycle.ps1'
$hashWorkerScript = Join-Path $ModuleRoot 'Hash_Qwen36Model.ps1'
if (-not (Test-Path -LiteralPath $lifecyclePath -PathType Leaf)) { throw ('Required Qwen3.6 lifecycle adapter is missing: ' + $lifecyclePath) }
. $lifecyclePath
$qwen4LifecyclePath = Join-Path $ModuleRoot 'Qwen4RustingStrataLifecycle.ps1'
if (-not (Test-Path -LiteralPath $qwen4LifecyclePath -PathType Leaf)) { throw ('Required Qwen4 RustingStrata lifecycle adapter is missing: ' + $qwen4LifecyclePath) }
. $qwen4LifecyclePath
$stateRoot = Join-Path $WorkspaceRoot 'Launcher\State'
if (-not (Test-Path -LiteralPath $stateRoot -PathType Container)) { New-Item -ItemType Directory -Path $stateRoot -Force | Out-Null }
$gatePath = Join-Path $stateRoot 'Qwen36RustingStrataGate.json'
$statePath = Join-Path $stateRoot 'Qwen36RustingStrataServer.json'
$experimentalGatePath = Join-Path $stateRoot 'Qwen36RustingStrataExperimentalGate.json'
$experimentalStatePath = Join-Path $stateRoot 'Qwen36RustingStrataExperimentalServer.json'
$release189GatePath = Join-Path $stateRoot 'Qwen36RustingStrata189Gate.json'
$release189StatePath = Join-Path $stateRoot 'Qwen36RustingStrata189Server.json'
$qwen4GatePath = Join-Path $stateRoot 'Qwen4RustingStrata189Gate.json'
$qwen4StatePath = Join-Path $stateRoot 'Qwen4RustingStrata189Server.json'
$qwen4RunRoot = Join-Path $runRoot 'Qwen4RustingStrata189'
$experimentalBuildScript = Join-Path $WorkspaceRoot 'Tools\Qwen35RuntimeKit\Build_RustingStrataExperimental.ps1'

function Get-ModelRootPath {
    $relative = 'Models\GGUF'
    if ($launcherConfig.PSObject.Properties.Name -contains 'ModelRoot' -and -not [string]::IsNullOrWhiteSpace([string]$launcherConfig.ModelRoot)) { $relative = [string]$launcherConfig.ModelRoot }
    return [System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot $relative))
}
function Get-RegistryModel {
    param([string]$ModelId)
    $modelMatches = @($registry.Models | Where-Object { [string]$_.ModelId -eq $ModelId })
    if ($modelMatches.Count -ne 1) { throw ('Model entry missing or ambiguous in runtime registry: ' + $ModelId) }
    return $modelMatches[0]
}
function Get-ModelFile {
    param([Parameter(Mandatory=$true)]$Model,[string]$Prompt = 'Enter the full path to the GGUF file')
    $modelRoot = Get-ModelRootPath
    $expected = ''
    if ($Model.PSObject.Properties.Name -contains 'ExpectedFileName') { $expected = [string]$Model.ExpectedFileName }
    elseif ($Model.PSObject.Properties.Name -contains 'ExpectedFirstShard') { $expected = [string]$Model.ExpectedFirstShard }
    $candidates = @()
    if (-not [string]::IsNullOrWhiteSpace($expected) -and (Test-Path -LiteralPath $modelRoot -PathType Container)) {
        $candidates = @(Get-ChildItem -LiteralPath $modelRoot -Filter $expected -File -Recurse -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName)
    }
    if ($candidates.Count -eq 1) { return [System.IO.Path]::GetFullPath([string]$candidates[0]) }
    if ($candidates.Count -gt 1) {
        Write-Host 'Multiple matching model files were found:' -ForegroundColor Yellow
        for ($i=0; $i -lt $candidates.Count; $i++) { Write-Host ('  {0}. {1}' -f ($i+1),$candidates[$i]) }
    } elseif (-not [string]::IsNullOrWhiteSpace($expected)) {
        Write-Host ('Expected file not found under {0}: {1}' -f $modelRoot,$expected) -ForegroundColor Yellow
    }
    $entered = Read-Host $Prompt
    if ([string]::IsNullOrWhiteSpace($entered)) { throw 'No model path supplied.' }
    $full = [System.IO.Path]::GetFullPath($entered.Trim().Trim('"'))
    if (-not (Test-Path -LiteralPath $full -PathType Leaf)) { throw ('Model file does not exist: ' + $full) }
    if (-not [string]::IsNullOrWhiteSpace($expected) -and [System.IO.Path]::GetFileName($full) -ne $expected) {
        throw ('Expected exact model filename {0}, but received {1}.' -f $expected,[System.IO.Path]::GetFileName($full))
    }
    return $full
}
function Get-RunId {
    return ('{0}_{1}' -f (Get-Date -Format 'yyyyMMdd_HHmmss_fff'),([Guid]::NewGuid().ToString('N').Substring(0,8)))
}
function ConvertTo-QuotedWindowsArgument {
    param([string]$Value)
    if ($null -eq $Value) { return '""' }
    # File paths and options used here do not contain literal quote characters.
    return '"' + $Value.Replace('"','\"') + '"'
}
function Get-SystemSnapshot {
    $cpuName = ''; $gpuNames = @(); $osCaption = ''; $osVersion = ''
    try { $cpuName = [string](Get-CimInstance Win32_Processor | Select-Object -First 1 -ExpandProperty Name) } catch { }
    try { $gpuNames = @(Get-CimInstance Win32_VideoController | ForEach-Object { [string]$_.Name }) } catch { }
    try { $os = Get-CimInstance Win32_OperatingSystem; $osCaption = [string]$os.Caption; $osVersion = [string]$os.Version } catch { }
    return [pscustomobject]@{ComputerName=$env:COMPUTERNAME;Cpu=$cpuName;GpuNames=$gpuNames;OsCaption=$osCaption;OsVersion=$osVersion;PowerShellVersion=$PSVersionTable.PSVersion.ToString();LogicalProcessors=[Environment]::ProcessorCount;TemperatureSensors='Not queried by this module'}
}
function Write-RunRecord {
    param([Parameter(Mandatory=$true)]$Record,[Parameter(Mandatory=$true)][string]$RunId)
    $dateFolder = Join-Path $runRoot (Get-Date -Format 'yyyy-MM-dd')
    if (-not (Test-Path -LiteralPath $dateFolder -PathType Container)) { New-Item -ItemType Directory -Path $dateFolder -Force | Out-Null }
    $jsonPath = Join-Path $dateFolder ($RunId + '.json')
    $tmpPath = $jsonPath + '.tmp'
    $Record | ConvertTo-Json -Depth 16 | Set-Content -LiteralPath $tmpPath -Encoding UTF8
    Move-Item -LiteralPath $tmpPath -Destination $jsonPath -Force
    $txtPath = Join-Path $dateFolder ($RunId + '.txt')
    $lines = @(
        ('RunId: ' + $RunId),
        ('StartedAt: ' + [string]$Record.StartedAt),
        ('EndedAt: ' + [string]$Record.EndedAt),
        ('Model: ' + [string]$Record.ModelId),
        ('Runtime: ' + [string]$Record.RuntimeId),
        ('ExitCode: ' + [string]$Record.ExitCode),
        ('Command: ' + [string]$Record.CommandLine),
        '', '--- STDOUT ---', [string]$Record.StdOut, '', '--- STDERR ---', [string]$Record.StdErr,
        '', ('JSON: ' + $jsonPath)
    )
    Set-Content -LiteralPath $txtPath -Value $lines -Encoding UTF8
    Write-Host ('Run record: {0}' -f $jsonPath) -ForegroundColor DarkGray
}
function Invoke-LoggedCommand {
    param(
        [Parameter(Mandatory=$true)][string]$FilePath,
        [Parameter(Mandatory=$true)][string[]]$Arguments,
        [Parameter(Mandatory=$true)][string]$WorkingDirectory,
        [Parameter(Mandatory=$true)][string]$ModelId,
        [Parameter(Mandatory=$true)][string]$RuntimeId,
        [Parameter(Mandatory=$true)][string]$Label,
        [Parameter(Mandatory=$true)][string]$ModelPath,
        [string]$ExpectedModelSha256 = '',
        [string]$RuntimeConfigPath = '',
        [object[]]$RelatedFiles = @(),
        [int]$CooldownSeconds = 30
    )
    if (-not (Test-Path -LiteralPath $FilePath -PathType Leaf)) { throw ('Runtime executable not found: ' + $FilePath) }
    if (-not (Test-Path -LiteralPath $ModelPath -PathType Leaf)) { throw ('Model file not found: ' + $ModelPath) }
    $runId = Get-RunId
    $dateFolder = Join-Path $runRoot (Get-Date -Format 'yyyy-MM-dd')
    if (-not (Test-Path -LiteralPath $dateFolder -PathType Container)) { New-Item -ItemType Directory -Path $dateFolder -Force | Out-Null }
    $stdoutPath = Join-Path $dateFolder ($runId + '.stdout.tmp')
    $stderrPath = Join-Path $dateFolder ($runId + '.stderr.tmp')
    $argumentLine = (@($Arguments | ForEach-Object { ConvertTo-QuotedWindowsArgument ([string]$_) }) -join ' ')
    $started = (Get-Date).ToString('o')
    $modelInfo = Get-Item -LiteralPath $ModelPath
    $errorMessage = ''
    $runtimeConfigSnapshot = $null
    if (-not [string]::IsNullOrWhiteSpace($RuntimeConfigPath) -and (Test-Path -LiteralPath $RuntimeConfigPath -PathType Leaf)) {
        try { $runtimeConfigSnapshot = Get-Content -LiteralPath $RuntimeConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json }
        catch { $errorMessage = 'Could not read runtime config snapshot: ' + $_.Exception.Message }
    }
    $exitCode = -999
    $processId = $null
    $priorityApplied = $false
    Write-Host ''
    Write-Host ('Starting {0}' -f $Label) -ForegroundColor Cyan
    Write-Host ('Model size: {0:N2} GiB' -f ($modelInfo.Length / 1GB)) -ForegroundColor DarkGray
    Write-Host ('Arguments: {0}' -f $argumentLine) -ForegroundColor DarkGray
    try {
        $process = Start-Process -FilePath $FilePath -ArgumentList $argumentLine -WorkingDirectory $WorkingDirectory -PassThru -RedirectStandardOutput $stdoutPath -RedirectStandardError $stderrPath
        $processId = $process.Id
        try { $process.PriorityClass = [System.Diagnostics.ProcessPriorityClass]::BelowNormal; $priorityApplied = $true } catch { $errorMessage = 'Could not lower process priority: ' + $_.Exception.Message }
        $process.WaitForExit()
        $exitCode = [int]$process.ExitCode
    } catch {
        $errorMessage = $_.Exception.Message
    }
    $ended = (Get-Date).ToString('o')
    $stdout = ''; $stderr = ''
    if (Test-Path -LiteralPath $stdoutPath -PathType Leaf) { $stdout = Get-Content -LiteralPath $stdoutPath -Raw -Encoding UTF8; Remove-Item -LiteralPath $stdoutPath -Force }
    if (Test-Path -LiteralPath $stderrPath -PathType Leaf) { $stderr = Get-Content -LiteralPath $stderrPath -Raw -Encoding UTF8; Remove-Item -LiteralPath $stderrPath -Force }
    $record = [pscustomobject]@{
        SchemaVersion=1;RunId=$runId;Label=$Label;ModelId=$ModelId;RuntimeId=$RuntimeId;ModelPath=$ModelPath;ModelBytes=[Int64]$modelInfo.Length
        ModelSha256='NotComputedByDesign';ExpectedModelSha256=$ExpectedModelSha256;StartedAt=$started;EndedAt=$ended;ExitCode=$exitCode;ProcessId=$processId;PriorityClass='BelowNormal';PriorityApplied=$priorityApplied
        WorkingDirectory=$WorkingDirectory;Executable=$FilePath;Arguments=@($Arguments);CommandLine=($FilePath + ' ' + $argumentLine);StdOut=$stdout;StdErr=$stderr;ProcessError=$errorMessage
        RuntimeConfigPath=$RuntimeConfigPath;RuntimeConfigSnapshot=$runtimeConfigSnapshot;RelatedFiles=@($RelatedFiles)
        System=(Get-SystemSnapshot);CooldownSeconds=$CooldownSeconds;TemperatureMeasured=$false;Notes='Raw inference-runtime performance run. No semantic quality score is assigned.'
    }
    Write-RunRecord -Record $record -RunId $runId
    if ($exitCode -eq 0) { Write-Host ('Completed: {0}' -f $Label) -ForegroundColor Green }
    else { Write-Host ('Failed or returned non-zero exit code ({0}): {1}' -f $exitCode,$Label) -ForegroundColor Yellow }
    if ($CooldownSeconds -gt 0) {
        Write-Host ('Idle cooldown: {0}s (fixed wait; no temperature measurement)' -f $CooldownSeconds) -ForegroundColor DarkYellow
        Start-Sleep -Seconds $CooldownSeconds
    }
    return [pscustomobject]@{ExitCode=$exitCode;Record=$record}
}
function Resolve-Qwen36Model {
    $model = Get-RegistryModel -ModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL'
    $path = Get-ModelFile -Model $model -Prompt 'Full path to Qwen3.6-35B-A3B-UD-Q2_K_XL.gguf'
    return [pscustomobject]@{Definition=$model;Path=$path}
}
function Resolve-SwiftQwen4Model {
    $model = Get-RegistryModel -ModelId 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS'
    $path = Get-ModelFile -Model $model -Prompt 'Full path to Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS-00001-of-00002.gguf'
    return [pscustomobject]@{Definition=$model;Path=$path}
}
function Get-RustingStrata189Qwen4ModelDefinition {
    $campaignManifestPath = Join-Path $WorkspaceRoot 'Config\Benchmarks\ExecutionCampaign\ExecutionCampaign_v0.5.json'
    if (-not (Test-Path -LiteralPath $campaignManifestPath -PathType Leaf)) { throw ('Qwen4 campaign manifest is missing: ' + $campaignManifestPath) }
    $campaign = Get-Content -LiteralPath $campaignManifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $modelMatches = @($campaign.QwenModels | Where-Object { [string]$_.ModelId -ceq 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS' })
    if ($modelMatches.Count -ne 1) { throw ('Expected exactly one Swift Qwen4 campaign definition; found ' + $modelMatches.Count + '.') }
    $definition = $modelMatches[0]

    $registryModel = Get-RegistryModel -ModelId 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS'
    $runtimeId = [string]$registryModel.PreferredRuntimeId
    if ($runtimeId -cne 'RustingStrata-1.8.9-Vulkan') { throw ('The Qwen4 preferred RustingStrata runtime identity is unexpected: ' + $runtimeId) }
    $runtimeMatches = @($registryModel.RuntimeCandidates | Where-Object { [string]$_.RuntimeId -ceq $runtimeId })
    if ($runtimeMatches.Count -ne 1) { throw ('Expected exactly one preferred Qwen4 RustingStrata runtime candidate; found ' + $runtimeMatches.Count + '.') }
    $runtime = $runtimeMatches[0]

    if ([string]$definition.RuntimeId -cne $runtimeId) { throw ('Qwen4 campaign/runtime identity mismatch. Campaign={0}; preferred registry runtime={1}.' -f [string]$definition.RuntimeId,$runtimeId) }
    if ([string]$definition.RuntimeRelativePath -ine [string]$runtime.ExecutableRelativePath -or [string]$definition.RuntimeSha256 -ine [string]$runtime.ExpectedSha256) {
        throw 'Qwen4 campaign runtime path/hash does not match the preferred RustingStrata 1.8.9 registry candidate.'
    }
    if ([string]$definition.ExpectedFirstShard -cne [string]$registryModel.ExpectedFirstShard -or
        [string]$definition.ExpectedSecondShard -cne [string]$registryModel.ExpectedSecondShardLink -or
        [Int64]$definition.FirstShardBytes -ne [Int64]$registryModel.KnownFirstShardSizeBytes -or
        [string]$definition.FirstShardSha256 -ine [string]$registryModel.KnownFirstShardSha256) {
        throw 'Qwen4 campaign split-GGUF identity does not match the existing runtime registry model definition.'
    }
    if ([string]$definition.PlePath -ine [string]$registryModel.PleSourcePath -or
        [string]$definition.PlePath -ine [string]$registryModel.InitialPilotProfile.PlePath -or
        [Int64]$definition.PleBytes -ne [Int64]$registryModel.PleSizeBytes -or
        [string]$definition.PleSha256 -ine [string]$registryModel.PleSha256) {
        throw 'Qwen4 campaign PLE path/size/hash does not match the existing read-only runtime registry profile.'
    }
    $profile = $registryModel.InitialPilotProfile
    if ([int]$definition.InitialContextTokens -ne [int]$profile.ContextTokens -or
        [string]$definition.KvCache -ine [string]$profile.KvCache -or
        [int]$definition.CpuThreads -ne [int]$profile.CpuThreads -or
        [int]$definition.ParallelRequests -ne [int]$profile.ParallelRequests -or
        [string]$definition.PleRows -ine [string]$profile.PleRows -or
        [int]$definition.Port -ne 8081) {
        throw 'Qwen4 campaign technical profile does not match the pinned 4096/Q8/four-thread/one-slot/disk-PLE RustingStrata profile.'
    }
    return $definition
}
function Qualify-RustingStrata189Qwen4 {
    if (-not (Confirm-BenchmarkEnvironment)) { Write-Host 'Swift Qwen4 RustingStrata 1.8.9 technical qualification cancelled.' -ForegroundColor Yellow; return }
    $modelDefinition = Get-RustingStrata189Qwen4ModelDefinition
    Write-Host 'Swift Qwen4 + RustingStrata 1.8.9 is UNQUALIFIED ON TARGET. This qualification loads the exact model, sends three technical API smoke requests, then unloads and stops its exact owned process.' -ForegroundColor Yellow
    [void](Invoke-Qwen4TechnicalQualification -WorkspaceRoot $WorkspaceRoot -ModelDefinition $modelDefinition -GatePath $qwen4GatePath -StatePath $qwen4StatePath -RunRoot $qwen4RunRoot)
}
function Stop-RustingStrata189Qwen4 {
    $result = Stop-Qwen4Server -StatePath $qwen4StatePath
    Write-Host ('Swift Qwen4 RustingStrata 1.8.9 recovery: {0} - {1}' -f [string]$result.Status,[string]$result.Message) -ForegroundColor Cyan
    return $result
}
function Confirm-BenchmarkEnvironment {
    Write-Host ''
    Write-Host 'Preflight: unload the active KoboldCpp model through Model Runtime Manager and close any other large inference engine.' -ForegroundColor Yellow
    Write-Host 'This module will not stop or switch another runtime. Benchmarks run one process at a time.' -ForegroundColor DarkGray
    $ready = Read-Host 'Type READY when the laptop is clear for one inference runtime'
    return ($ready -ceq 'READY')
}
function Qualify-RustingStrataQwen36 {
    if (-not (Confirm-BenchmarkEnvironment)) { Write-Host 'Qualification cancelled.' -ForegroundColor Yellow; return }
    $resolved = Resolve-Qwen36Model
    $runtime = Get-Qwen36Runtime -Model $resolved.Definition
    Write-Host 'This is a no-weight-upload Vulkan capability/model preflight. It does not load Qwen3.6 or generate text.' -ForegroundColor Cyan
    Write-Host 'The exact model and RustingStrata executable are SHA-256 checked before the Vulkan device check.' -ForegroundColor DarkGray
    [void](Invoke-Qwen36Preflight -WorkspaceRoot $WorkspaceRoot -Model $resolved.Definition -ModelPath $resolved.Path -Runtime $runtime -RunRoot $runRoot -GatePath $gatePath -HashWorkerScriptPath $hashWorkerScript)
}
function Start-RustingStrataQwen36 {
    if (-not (Confirm-BenchmarkEnvironment)) { Write-Host 'Server start cancelled.' -ForegroundColor Yellow; return }
    [void](Start-Qwen36Server -GatePath $gatePath -StatePath $statePath -RunRoot $runRoot)
}
function Stop-RustingStrataQwen36 {
    Stop-Qwen36Server -StatePath $statePath
}
function Run-RustingStrataTechnicalBenchmark {
    if (-not (Confirm-BenchmarkEnvironment)) { Write-Host 'Benchmark cancelled.' -ForegroundColor Yellow; return }
    [void](Invoke-Qwen36Benchmark -GatePath $gatePath -RunRoot $runRoot)
}
function Get-RustingStrata189Runtime {
    $model = Get-RegistryModel -ModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL'
    return Get-Qwen36Runtime -Model $model -RuntimeId 'RustingStrata-1.8.9-Vulkan'
}
function Qualify-RustingStrata189Qwen36 {
    if (-not (Confirm-BenchmarkEnvironment)) { Write-Host 'RustingStrata 1.8.9 qualification cancelled.' -ForegroundColor Yellow; return }
    $resolved = Resolve-Qwen36Model
    $runtime = Get-RustingStrata189Runtime
    Write-Host 'RustingStrata 1.8.9: exact model/runtime hashes and RX 6600M Vulkan capability preflight. This does not load the model.' -ForegroundColor Cyan
    [void](Invoke-Qwen36Preflight -WorkspaceRoot $WorkspaceRoot -Model $resolved.Definition -ModelPath $resolved.Path -Runtime $runtime -RunRoot $runRoot -GatePath $release189GatePath -HashWorkerScriptPath $hashWorkerScript)
}
function Start-RustingStrata189Qwen36 {
    if (-not (Confirm-BenchmarkEnvironment)) { Write-Host 'RustingStrata 1.8.9 server start cancelled.' -ForegroundColor Yellow; return }
    $smokeRunId=Get-Qwen36AcceptedTechnicalSmokeRunId
    $smokePath=Resolve-Qwen36AcceptedSmokeRecordPath -WorkspaceRoot $WorkspaceRoot -RunId $smokeRunId
    Write-Host ('Reusing accepted technical smoke '+$smokeRunId+'; no completion request will be sent.') -ForegroundColor Green

    $operationFailure = $null
    $cleanupFailure = $null
    $startCompleted = $false
    $stateExistedBeforeStart = $false
    $stateContentBeforeStart = $null
    $stateSnapshotCaptured = $false
    try {
        $stateExistedBeforeStart = Test-Path -LiteralPath $release189StatePath -PathType Leaf -ErrorAction Stop
        if ($stateExistedBeforeStart) {
            $stateContentBeforeStart = [System.IO.File]::ReadAllText($release189StatePath)
        }
        $stateSnapshotCaptured = $true
        [void](Start-Qwen36Server -GatePath $release189GatePath -StatePath $release189StatePath -RunRoot $runRoot -QualifiedSmokeRecordPath $smokePath -WaiveHistoricalEnvironmentMatch)
        $startCompleted = $true
    } catch {
        $operationFailure = $_
    } finally {
        # A successful start always invokes cleanup. After a failed start/validation,
        # clean up only a newly-created or changed state record (evidence that this
        # attempt may have created a process). An unchanged pre-existing live state
        # must not be stopped just because the start adapter rejected duplicate start.
        $cleanupRequired = $startCompleted
        if (-not $cleanupRequired -and $stateSnapshotCaptured) {
            try {
                if (Test-Path -LiteralPath $release189StatePath -PathType Leaf -ErrorAction Stop) {
                    if (-not $stateExistedBeforeStart) {
                        $cleanupRequired = $true
                    } else {
                        $stateContentAfterStart = [System.IO.File]::ReadAllText($release189StatePath)
                        $cleanupRequired = -not [string]::Equals(
                            [string]$stateContentBeforeStart,
                            [string]$stateContentAfterStart,
                            [System.StringComparison]::Ordinal
                        )
                    }
                }
            } catch {
                $cleanupFailure = $_
            }
        }
        if ($cleanupRequired) {
            try {
                Stop-Qwen36Server -StatePath $release189StatePath
            } catch {
                $cleanupFailure = $_
            }
        }
    }

    if ($null -ne $operationFailure -and $null -ne $cleanupFailure) {
        $operationMessage = [string]$operationFailure.Exception.Message
        $cleanupMessage = [string]$cleanupFailure.Exception.Message
        $combinedMessage = 'RustingStrata 1.8.9 start/accepted-smoke operation failed: ' + $operationMessage +
            ' Automatic cleanup also failed: ' + $cleanupMessage
        $innerExceptions = [System.Exception[]]@($operationFailure.Exception,$cleanupFailure.Exception)
        throw [System.AggregateException]::new($combinedMessage,$innerExceptions)
    }
    if ($null -ne $operationFailure) { throw $operationFailure }
    if ($null -ne $cleanupFailure) { throw $cleanupFailure }
}
function Stop-RustingStrata189Qwen36 {
    Stop-Qwen36Server -StatePath $release189StatePath
}
function Run-RustingStrata189TechnicalBenchmark {
    if (-not (Confirm-BenchmarkEnvironment)) { Write-Host 'RustingStrata 1.8.9 benchmark cancelled.' -ForegroundColor Yellow; return }
    [void](Invoke-Qwen36Benchmark -GatePath $release189GatePath -RunRoot $runRoot)
}
function Get-ExperimentalRustingStrataRuntime {
    $model = Get-RegistryModel -ModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL'
    return Get-Qwen36Runtime -Model $model -RuntimeId 'RustingStrata-main-1b0149cd6fa2-Vulkan-RDNA2-Experimental'
}
function Build-ExperimentalRustingStrata {
    if (-not (Test-Path -LiteralPath $experimentalBuildScript -PathType Leaf)) { throw ('Experimental RustingStrata build script is missing: ' + $experimentalBuildScript) }
    Write-Host 'This downloads the pinned RustingStrata source and Cargo dependencies, then builds with four jobs.' -ForegroundColor Yellow
    Write-Host 'Git, Rust 1.95+, and Visual Studio 2022 C++ x64 tools must already be installed. The script installs none of them.' -ForegroundColor DarkGray
    & $experimentalBuildScript -WorkspaceRoot $WorkspaceRoot
    if (-not $?) { throw 'Experimental RustingStrata builder returned an unsuccessful status.' }
}
function Qualify-ExperimentalRustingStrataQwen36 {
    if (-not (Confirm-BenchmarkEnvironment)) { Write-Host 'Experimental qualification cancelled.' -ForegroundColor Yellow; return }
    $resolved = Resolve-Qwen36Model
    $runtime = Get-ExperimentalRustingStrataRuntime
    Write-Host 'Experimental preflight: exact model/runtime hashes, pinned source-build manifest, Vulkan RX 6600M identity and device-coherent-memory gate.' -ForegroundColor Cyan
    Write-Host 'The process receives STRATA_VK_GEMMI_SINGLE=1 only for this experimental executable. It is never set for stable v1.8.8 or globally.' -ForegroundColor Yellow
    [void](Invoke-Qwen36Preflight -WorkspaceRoot $WorkspaceRoot -Model $resolved.Definition -ModelPath $resolved.Path -Runtime $runtime -RunRoot $runRoot -GatePath $experimentalGatePath -HashWorkerScriptPath $hashWorkerScript)
}
function Start-ExperimentalRustingStrataQwen36 {
    if (-not (Confirm-BenchmarkEnvironment)) { Write-Host 'Experimental server start cancelled.' -ForegroundColor Yellow; return }
    [void](Start-Qwen36Server -GatePath $experimentalGatePath -StatePath $experimentalStatePath -RunRoot $runRoot)
}
function Stop-ExperimentalRustingStrataQwen36 {
    Stop-Qwen36Server -StatePath $experimentalStatePath
}
function Run-ExperimentalRustingStrataTechnicalBenchmark {
    if (-not (Confirm-BenchmarkEnvironment)) { Write-Host 'Experimental benchmark cancelled.' -ForegroundColor Yellow; return }
    [void](Invoke-Qwen36Benchmark -GatePath $experimentalGatePath -RunRoot $runRoot)
}
function Find-LlamaBenchExecutable {
    param([string]$RelativeDirectory)
    $directory = Join-Path $WorkspaceRoot $RelativeDirectory
    if (-not (Test-Path -LiteralPath $directory -PathType Container)) { throw ('llama.cpp runtime directory is missing: ' + $directory) }
    $exe = Get-ChildItem -LiteralPath $directory -Filter 'llama-bench.exe' -File -Recurse | Select-Object -First 1
    if (-not $exe) { throw ('llama-bench.exe was not found under ' + $directory + '. Check the runtime download/extraction log.') }
    return $exe.FullName
}
function Run-LlamaCppBenchmark {
    param([string]$Version)
    if (-not (Confirm-BenchmarkEnvironment)) { Write-Host 'Benchmark cancelled.' -ForegroundColor Yellow; return }
    $resolved = Resolve-Qwen36Model
    $runtimeId = 'llama.cpp-' + $Version + '-Vulkan'
    $relative = 'Applications\Other\llama.cpp\' + $Version + '-vulkan'
    $exe = Find-LlamaBenchExecutable -RelativeDirectory $relative
    foreach ($layers in @(0,4,8)) {
        $argList = @('-m',$resolved.Path,'-p','512','-n','128','-t','4','-tb','4','-ngl',[string]$layers,'-r','2')
        $result = Invoke-LoggedCommand -FilePath $exe -Arguments $argList -WorkingDirectory (Split-Path -Parent $exe) -ModelId $resolved.Definition.ModelId -RuntimeId $runtimeId -Label ("llama.cpp {0} Qwen3.6 Vulkan (ngl={1})" -f $Version,$layers) -ModelPath $resolved.Path -ExpectedModelSha256 ([string]$resolved.Definition.KnownSha256) -CooldownSeconds 30
        if ($result.ExitCode -ne 0 -and $layers -gt 0) {
            Write-Host ('Offload level {0} failed. Higher GPU layer counts are skipped to avoid escalating VRAM pressure.' -f $layers) -ForegroundColor Yellow
            break
        }
    }
}
function New-LocalAISymbolicLink {
    param([string]$LinkPath,[string]$TargetPath,[Int64]$ExpectedBytes)
    if (-not (Test-Path -LiteralPath $TargetPath -PathType Leaf)) { throw ('Symbolic-link target does not exist: ' + $TargetPath) }
    $targetInfo = Get-Item -LiteralPath $TargetPath
    if ([Int64]$targetInfo.Length -ne $ExpectedBytes) { throw ('Symbolic-link target size mismatch. Expected {0}; found {1}: {2}' -f $ExpectedBytes,$targetInfo.Length,$TargetPath) }
    if (Test-Path -LiteralPath $LinkPath) {
        throw ('The target shard path already exists. To avoid treating an unrelated same-size file as the intended shard, this installer will not reuse or overwrite it automatically. Inspect and remove/rename it yourself only after confirming what it is: ' + $LinkPath)
    }
    try {
        New-Item -ItemType SymbolicLink -Path $LinkPath -Target $TargetPath -ErrorAction Stop | Out-Null
        $linked = Get-Item -LiteralPath $LinkPath -Force
        if (([Int64]$linked.Length -ne $ExpectedBytes) -or (($linked.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -eq 0)) {
            throw 'Created path is not a symbolic link to a file of the expected length.'
        }
    } catch {
        if (Test-Path -LiteralPath $LinkPath) {
            try {
                $created = Get-Item -LiteralPath $LinkPath -Force
                if (($created.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) { Remove-Item -LiteralPath $LinkPath -Force -ErrorAction Stop }
            } catch { }
        }
        throw ('Could not create and verify a symbolic link to the existing GGUF. Windows may require Developer Mode or an elevated shell for file symlinks. No GGUF copy was attempted. Link={0}; target={1}; original error={2}' -f $LinkPath,$TargetPath,$_.Exception.Message)
    }
}
function Set-PolyStrataConservativeConfig {
    param([string]$ConfigPath)
    if (-not (Test-Path -LiteralPath $ConfigPath -PathType Leaf)) { throw ('PolyStrata generated config not found: ' + $ConfigPath) }
    $config = Get-Content -LiteralPath $ConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($null -eq $config.PSObject.Properties['args']) { throw 'Generated PolyStrata config has no args array; it was not modified.' }
    $argList = New-Object System.Collections.ArrayList
    foreach ($arg in @($config.args)) { [void]$argList.Add([string]$arg) }
    $settings = @(
        [pscustomobject]@{Flag='--max-context';Value='8192'},
        [pscustomobject]@{Flag='--kv';Value='q8_0'},
        [pscustomobject]@{Flag='--threads';Value='4'},
        [pscustomobject]@{Flag='--ram-experts-mib';Value='4096'},
        [pscustomobject]@{Flag='--vram-reserve-mib';Value='1024'},
        [pscustomobject]@{Flag='--conversation-cache-mib';Value='0'},
        [pscustomobject]@{Flag='--prompt-cache';Value='3'},
        [pscustomobject]@{Flag='--prompt-batch';Value='512'},
        [pscustomobject]@{Flag='--stage-mib';Value='128'},
        [pscustomobject]@{Flag='--stage-read-mib';Value='512'},
        [pscustomobject]@{Flag='--window';Value='2'}
    )
    foreach ($setting in $settings) {
        $flag = [string]$setting.Flag
        $value = [string]$setting.Value
        $index = $argList.IndexOf($flag)
        if ($index -ge 0) {
            if ($index + 1 -lt $argList.Count) { $argList[$index + 1] = $value } else { [void]$argList.Add($value) }
        } else { [void]$argList.Add($flag); [void]$argList.Add($value) }
    }
    $config.args = @($argList.ToArray())
    if ($config.PSObject.Properties.Name -contains 'host') { $config.host = '127.0.0.1' }
    if ($config.PSObject.Properties.Name -contains 'port') { $config.port = 8082 }
    $stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
    $backup = Join-Path $backupRoot $stamp
    New-Item -ItemType Directory -Path $backup -Force | Out-Null
    Copy-Item -LiteralPath $ConfigPath -Destination (Join-Path $backup ([System.IO.Path]::GetFileName($ConfigPath))) -Force
    $temp = $ConfigPath + '.localai.tmp'
    $config | ConvertTo-Json -Depth 16 | Set-Content -LiteralPath $temp -Encoding UTF8
    Move-Item -LiteralPath $temp -Destination $ConfigPath -Force
    Write-Host ('Applied a conservative 8K/4-thread first-run profile. Original config backed up to: {0}' -f $backup) -ForegroundColor Green
}
function Install-SwiftQwen4PolyStrata {
    $resolved = Resolve-SwiftQwen4Model
    $model = $resolved.Definition
    $ple = [string]$model.PleSourcePath
    $enteredPle = Read-Host ("Qwen4 PLE path [default: {0}]" -f $ple)
    if (-not [string]::IsNullOrWhiteSpace($enteredPle)) { $ple = [System.IO.Path]::GetFullPath($enteredPle.Trim().Trim('"')) }
    if (-not (Test-Path -LiteralPath $ple -PathType Leaf)) { throw ('Qwen4 PLE file not found: ' + $ple) }
    $weight = Get-Item -LiteralPath $resolved.Path
    $table = Get-Item -LiteralPath $ple
    if ([Int64]$weight.Length -ne [Int64]$model.KnownFirstShardSizeBytes) {
        throw ('Swift Qwen4 first-shard size mismatch. Expected {0} bytes; found {1}. The model file was not modified.' -f $model.KnownFirstShardSizeBytes,$weight.Length)
    }
    if ([Int64]$table.Length -ne [Int64]$model.PleSizeBytes) {
        throw ('Qwen4 PLE size mismatch. Expected {0} bytes; found {1}. The source PLE was not modified.' -f $model.PleSizeBytes,$table.Length)
    }
    Write-Host ''
    Write-Host 'PolyStrata setup verifies the supplied --gguf-dir model shard and PLE against its pinned SHA-256 values.' -ForegroundColor DarkGray
    Write-Host 'That is one full read of about 37.3 GB across the model and external E: PLE. This module deliberately avoids a redundant second hash pass.' -ForegroundColor DarkYellow
    Write-Host ('Model shard 1: {0:N2} GiB' -f ($weight.Length / 1GB))
    Write-Host ('PLE table:      {0:N2} GiB' -f ($table.Length / 1GB))
    Write-Host ('PLE source:     {0}' -f $ple)
    Write-Host 'This setup compiles PolyStrata strata-poly for AMD HIP on this PC and may download several GB of TheRock build dependencies.' -ForegroundColor Yellow
    Write-Host 'It requires Visual Studio 2022 Build Tools with Desktop development with C++, Python, Git and the AMD driver.' -ForegroundColor Yellow
    $confirmation = Read-Host 'Proceed with staged links and the AMD HIP runtime build? Type BUILD to continue'
    if ($confirmation -cne 'BUILD') { Write-Host 'Setup cancelled. No model/PLE files were changed.' -ForegroundColor Yellow; return }

    $polyRoot = Join-Path $WorkspaceRoot $model.Runtime.SourceRelativePath
    $startHere = Join-Path $polyRoot 'START-HERE.bat'
    if (-not (Test-Path -LiteralPath $startHere -PathType Leaf)) { throw ('PolyStrata source is not installed. Run Tools\Qwen35RuntimeKit\Download_Qwen35_InferenceRuntimes.bat first. Expected: ' + $startHere) }
    $dataRoot = Join-Path (Split-Path -Parent $polyRoot) 'PolyStrata-data'
    $modelDir = Join-Path $dataRoot 'models\qwen4-gsq-swift-IQ3_XXS'
    if (-not (Test-Path -LiteralPath $modelDir -PathType Container)) { New-Item -ItemType Directory -Path $modelDir -Force | Out-Null }
    $firstLink = Join-Path $modelDir ([string]$model.ExpectedFirstShard)
    $secondLink = Join-Path $modelDir ([string]$model.ExpectedSecondShardLink)
    $linkMarker = Join-Path $modelDir '.localai-qwen4-shard-links.json'
    if ((Test-Path -LiteralPath $firstLink) -or (Test-Path -LiteralPath $secondLink)) {
        if (-not (Test-Path -LiteralPath $linkMarker -PathType Leaf)) {
            throw 'One or both PolyStrata shard paths already exist without a LocalAI link marker. Nothing was overwritten. Inspect them before retrying.'
        }
        $savedLinks = Get-Content -LiteralPath $linkMarker -Raw -Encoding UTF8 | ConvertFrom-Json
        if ([string]$savedLinks.ModelTarget -ne [string]$resolved.Path -or [string]$savedLinks.PleTarget -ne [string]$ple -or [Int64]$savedLinks.ModelBytes -ne [Int64]$model.KnownFirstShardSizeBytes -or [Int64]$savedLinks.PleBytes -ne [Int64]$model.PleSizeBytes) {
            throw 'Existing PolyStrata shard-link marker does not match the selected model/PLE paths. No existing files were changed.'
        }
        foreach ($checkPath in @($firstLink,$secondLink)) {
            if (-not (Test-Path -LiteralPath $checkPath -PathType Leaf)) { throw ('Previously created symbolic link is missing: ' + $checkPath) }
            $existingLink = Get-Item -LiteralPath $checkPath -Force
            if (($existingLink.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -eq 0) { throw ('A path recorded as a symbolic link is now an ordinary file. It was not reused: ' + $checkPath) }
        }
        Write-Host 'Verified previously created LocalAI shard-link manifest and reparse-point status. Reusing both links.' -ForegroundColor DarkGray
    } else {
        $createdLinks = @()
        try {
            New-LocalAISymbolicLink -LinkPath $firstLink -TargetPath $resolved.Path -ExpectedBytes ([Int64]$model.KnownFirstShardSizeBytes)
            $createdLinks += $firstLink
            New-LocalAISymbolicLink -LinkPath $secondLink -TargetPath $ple -ExpectedBytes ([Int64]$model.PleSizeBytes)
            $createdLinks += $secondLink
            [pscustomobject]@{ModelTarget=$resolved.Path;PleTarget=$ple;ModelBytes=[Int64]$model.KnownFirstShardSizeBytes;PleBytes=[Int64]$model.PleSizeBytes;CreatedAt=(Get-Date).ToString('o')} | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $linkMarker -Encoding UTF8
        } catch {
            foreach ($createdLink in @($createdLinks)) {
                try { Remove-Item -LiteralPath $createdLink -Force -ErrorAction Stop } catch { Write-Host ('WARNING: could not roll back newly created link: ' + $createdLink) -ForegroundColor Red }
            }
            throw
        }
    }

    $setupArgs = @('--backend','hip','--build','--family','qwen4-gsq-swift','--model','IQ3_XXS','--yes','--no-start','--gguf-dir',$modelDir,'--data-dir',$dataRoot,'--port','8082')
    Write-Host ''
    Write-Host 'Launching pinned PolyStrata setup. It will compile the AMD HIP engine; model generation will not start (--no-start).' -ForegroundColor Cyan
    Write-Host 'During this build only, the LocalAI launcher process is temporarily set to BelowNormal priority and four logical CPUs. The previous settings are restored afterward.' -ForegroundColor DarkYellow
    $currentProcess = [System.Diagnostics.Process]::GetCurrentProcess()
    $previousPriority = $currentProcess.PriorityClass
    $previousAffinity = $currentProcess.ProcessorAffinity
    $exit = -999
    try {
        $currentProcess.PriorityClass = [System.Diagnostics.ProcessPriorityClass]::BelowNormal
        $currentProcess.ProcessorAffinity = [IntPtr]15
        Push-Location $polyRoot
        try {
            & $startHere @setupArgs
            $exit = $LASTEXITCODE
        } finally { Pop-Location }
    } finally {
        try { $currentProcess.ProcessorAffinity = $previousAffinity } catch { Write-Host 'WARNING: Could not restore the previous processor affinity automatically.' -ForegroundColor Red }
        try { $currentProcess.PriorityClass = $previousPriority } catch { Write-Host 'WARNING: Could not restore the previous process priority automatically.' -ForegroundColor Red }
    }
    if ($exit -ne 0) { throw ('PolyStrata setup failed with exit code {0}. The original weight and PLE files were left untouched. Inspect PolyStrata\terminal setup logs.' -f $exit) }
    Write-Host 'Fixed post-build cooldown: 60 seconds (temperature is not measured).' -ForegroundColor DarkYellow
    Start-Sleep -Seconds 60
    $configPath = Join-Path $polyRoot 'terminal\strata-qwen4-gsq-swift-iq3_xxs.json'
    Set-PolyStrataConservativeConfig -ConfigPath $configPath
    Write-Host 'Swift Qwen4 PolyStrata setup completed. The runtime benchmark menu can now run its built-in benchmark.' -ForegroundColor Green
}
function Test-LocalTcpPortListening {
    param([int]$Port)
    try {
        $listeners = @(Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction Stop)
        return ($listeners.Count -gt 0)
    } catch {
        # Windows PowerShell environments without Get-NetTCPConnection use a short loopback connect probe.
        $client = New-Object System.Net.Sockets.TcpClient
        try {
            $async = $client.BeginConnect('127.0.0.1',$Port,$null,$null)
            if (-not $async.AsyncWaitHandle.WaitOne(300)) { return $false }
            try { $client.EndConnect($async); return $true } catch { return $false }
        } finally { $client.Close() }
    }
}
function Run-PolyStrataBenchmark {
    $model = Get-RegistryModel -ModelId 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS'
    $polyRoot = Join-Path $WorkspaceRoot $model.Runtime.SourceRelativePath
    $python = Join-Path $polyRoot 'terminal\.venv\Scripts\python.exe'
    $entry = Join-Path $polyRoot 'polystrata.py'
    $config = Join-Path $polyRoot ('terminal\' + [string]$model.Runtime.ModelConfigFile)
    if (-not (Test-Path -LiteralPath $python -PathType Leaf) -or -not (Test-Path -LiteralPath $entry -PathType Leaf) -or -not (Test-Path -LiteralPath $config -PathType Leaf)) {
        throw 'PolyStrata Swift Qwen4 is not configured yet. Use the setup option first.'
    }
    $configuredModel = Get-Content -LiteralPath $config -Raw -Encoding UTF8 | ConvertFrom-Json
    if ([string]$configuredModel.model_name -ne [string]$model.Runtime.ModelName) {
        throw ('PolyStrata config model identity mismatch. Expected {0}; found {1}. No benchmark was started.' -f $model.Runtime.ModelName,[string]$configuredModel.model_name)
    }
    if (Test-LocalTcpPortListening -Port ([int]$model.Runtime.ApiPort)) {
        throw ('Port {0} is already listening. PolyStrata benchmark would reuse/switch an existing server, so LocalAI refuses to continue. Stop or move that server yourself, then rerun.' -f [int]$model.Runtime.ApiPort)
    }
    $dataRoot = Join-Path (Split-Path -Parent $polyRoot) 'PolyStrata-data'
    $modelDir = Join-Path $dataRoot 'models\qwen4-gsq-swift-IQ3_XXS'
    $first = Join-Path $modelDir ([string]$model.ExpectedFirstShard)
    $second = Join-Path $modelDir ([string]$model.ExpectedSecondShardLink)
    if (-not (Test-Path -LiteralPath $first -PathType Leaf) -or -not (Test-Path -LiteralPath $second -PathType Leaf)) { throw 'PolyStrata Qwen4 shard pair is incomplete.' }
    $allow = Read-Host 'After unloading KoboldCpp/other large models, run the PolyStrata benchmark (loads 15.5GB model)? Type RUN'
    if ($allow -cne 'RUN') { Write-Host 'Benchmark cancelled.' -ForegroundColor Yellow; return }
    $outputFolder = Join-Path $runRoot (Get-Date -Format 'yyyy-MM-dd')
    if (-not (Test-Path -LiteralPath $outputFolder -PathType Container)) { New-Item -ItemType Directory -Path $outputFolder -Force | Out-Null }
    $runId = Get-RunId
    $jsonOut = Join-Path $outputFolder ($runId + '-polystrata-benchmark.json')
    $promptTokens = (@($model.Runtime.BenchmarkPromptTokens) -join ',')
    $argList = @($entry,'benchmark','--model',[string]$model.Runtime.ModelName,'--max-tokens',[string]$model.Runtime.BenchmarkMaxTokens,'--prompt-tokens',$promptTokens,'--json',$jsonOut)
    $related = @([pscustomobject]@{Role='Qwen4 Q8_0 PLE/n-gram table';LinkPath=$second;SourcePath=[string]$model.PleSourcePath;Bytes=[Int64]$model.PleSizeBytes;ExpectedSha256=[string]$model.PleSha256;Sha256ComputedDuringThisRun=$false})
    $result = Invoke-LoggedCommand -FilePath $python -Arguments $argList -WorkingDirectory $polyRoot -ModelId $model.ModelId -RuntimeId $model.Runtime.RuntimeId -Label 'PolyStrata Swift Qwen4 built-in benchmark' -ModelPath $first -ExpectedModelSha256 ([string]$model.KnownFirstShardSha256) -RuntimeConfigPath $config -RelatedFiles $related -CooldownSeconds 45
    if ($result.ExitCode -eq 0 -and (Test-Path -LiteralPath $jsonOut -PathType Leaf)) { Write-Host ('PolyStrata benchmark JSON: ' + $jsonOut) -ForegroundColor Green }
}
function Show-RuntimeStatus {
    Write-Host 'Qwen 35B runtime status' -ForegroundColor Cyan
    Write-Host ('Workspace: {0}' -f $WorkspaceRoot)
    $items = @(
        @{Name='llama.cpp b13515';Path=(Join-Path $runtimeRoot 'llama.cpp\b13515-vulkan')},
        @{Name='llama.cpp b13604';Path=(Join-Path $runtimeRoot 'llama.cpp\b13604-vulkan')},
        @{Name='RustingStrata 1.8.8 stable';Path=(Join-Path $runtimeRoot 'RustingStrata\v1.8.8\rustingstrata.exe')},
        @{Name='RustingStrata 1.8.9 Qwen4 preferred candidate';Path=(Join-Path $runtimeRoot 'RustingStrata\v1.8.9\rustingstrata.exe')},
        @{Name='RustingStrata experimental build';Path=(Join-Path $runtimeRoot 'RustingStrata\Experimental\main-1b0149cd\rustingstrata.exe')},
        @{Name='llama.cpp b13689 optional';Path=(Join-Path $runtimeRoot 'llama.cpp\b13689-vulkan\llama-bench.exe')},
        @{Name='PolyStrata v0.2.20-poly.16';Path=(Join-Path $runtimeRoot 'PolyStrata\v0.2.20-poly.16\START-HERE.bat')}
    )
    foreach ($item in $items) {
        $exists = Test-Path -LiteralPath $item.Path
        $state = if ($exists) { 'Present' } else { 'Missing' }
        Write-Host ('  {0,-28} {1}' -f $item.Name,$state)
    }
    $qwen36 = Get-RegistryModel -ModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL'
    $swift = Get-RegistryModel -ModelId 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS'
    Write-Host ('  Qwen3.6 expected file: {0}' -f $qwen36.ExpectedFileName)
    $modelRoot = Get-ModelRootPath
    $qwen36Files = @()
    if (Test-Path -LiteralPath $modelRoot -PathType Container) { $qwen36Files = @(Get-ChildItem -LiteralPath $modelRoot -Filter ([string]$qwen36.ExpectedFileName) -File -Recurse -ErrorAction SilentlyContinue) }
    if ($qwen36Files.Count -eq 1) { Write-Host ('  Qwen3.6 file: PRESENT ({0:N2} GiB)' -f ($qwen36Files[0].Length / 1GB)) -ForegroundColor Green }
    elseif ($qwen36Files.Count -gt 1) { Write-Host ('  Qwen3.6 file: {0} matches found; select exact path during benchmark.' -f $qwen36Files.Count) -ForegroundColor Yellow }
    else { Write-Host '  Qwen3.6 file: not found under configured ModelRoot; benchmark will ask for its path.' -ForegroundColor Yellow }
    Write-Host ('  Swift Qwen4 first shard: {0}' -f $swift.ExpectedFirstShard)
    $swiftFiles = @()
    if (Test-Path -LiteralPath $modelRoot -PathType Container) { $swiftFiles = @(Get-ChildItem -LiteralPath $modelRoot -Filter ([string]$swift.ExpectedFirstShard) -File -Recurse -ErrorAction SilentlyContinue) }
    if ($swiftFiles.Count -eq 1) {
        $weight = $swiftFiles[0]
        if ([Int64]$weight.Length -eq [Int64]$swift.KnownFirstShardSizeBytes) { Write-Host ('  Swift Qwen4 first shard: PRESENT, expected size ({0:N2} GiB)' -f ($weight.Length / 1GB)) -ForegroundColor Green }
        else { Write-Host ('  Swift Qwen4 first shard: size mismatch ({0} bytes)' -f $weight.Length) -ForegroundColor Red }
    } elseif ($swiftFiles.Count -gt 1) { Write-Host ('  Swift Qwen4 first shard: {0} matches found; select exact path during setup.' -f $swiftFiles.Count) -ForegroundColor Yellow }
    else { Write-Host '  Swift Qwen4 first shard: not found under configured ModelRoot; setup will ask for its path.' -ForegroundColor Yellow }
    Write-Host ('  Swift Qwen4 PLE: {0}' -f $swift.PleSourcePath)
    if (Test-Path -LiteralPath $swift.PleSourcePath -PathType Leaf) {
        $ple = Get-Item -LiteralPath $swift.PleSourcePath
        Write-Host ('  PLE file size: {0:N2} GiB ({1} bytes)' -f ($ple.Length / 1GB),$ple.Length)
        if ([Int64]$ple.Length -eq [Int64]$swift.PleSizeBytes) { Write-Host '  PLE size check: PASS' -ForegroundColor Green } else { Write-Host '  PLE size check: FAIL' -ForegroundColor Red }
    } else { Write-Host '  PLE file: NOT FOUND' -ForegroundColor Yellow }
    $gateStatus = 'NotQualified'
    if (Test-Path -LiteralPath $gatePath -PathType Leaf) {
        try { $gateRecord = Get-Content -LiteralPath $gatePath -Raw -Encoding UTF8 | ConvertFrom-Json; $gateStatus = [string]$gateRecord.Status }
        catch { $gateStatus = 'UnreadableGateRecord' }
    }
    Write-Host ('  Qwen3.6 stable RustingStrata gate: {0}' -f $gateStatus)
    $lifecycleStatus = Get-Qwen36Status -StatePath $statePath
    Write-Host ('  Qwen3.6 stable server lifecycle: {0} - {1}' -f $lifecycleStatus.Status,$lifecycleStatus.Message)
    $release189GateStatus='NotQualified'
    if (Test-Path -LiteralPath $release189GatePath -PathType Leaf) {
        try { $release189Gate = Get-Content -LiteralPath $release189GatePath -Raw -Encoding UTF8 | ConvertFrom-Json; $release189GateStatus=[string]$release189Gate.Status } catch { $release189GateStatus='UnreadableGateRecord' }
    }
    Write-Host ('  Qwen3.6 RustingStrata 1.8.9 gate: {0}' -f $release189GateStatus)
    $release189LifecycleStatus=Get-Qwen36Status -StatePath $release189StatePath
    Write-Host ('  Qwen3.6 RustingStrata 1.8.9 lifecycle: {0} - {1}' -f $release189LifecycleStatus.Status,$release189LifecycleStatus.Message)
    $qwen4GateStatus='NotQualified'
    if (Test-Path -LiteralPath $qwen4GatePath -PathType Leaf) {
        try { $qwen4Gate = Get-Content -LiteralPath $qwen4GatePath -Raw -Encoding UTF8 | ConvertFrom-Json; $qwen4GateStatus=[string]$qwen4Gate.Status } catch { $qwen4GateStatus='UnreadableGateRecord' }
    }
    Write-Host ('  Swift Qwen4 RustingStrata 1.8.9 local technical gate: {0}' -f $qwen4GateStatus)
    $qwen4LifecycleStatus='NoState'
    if (Test-Path -LiteralPath $qwen4StatePath -PathType Leaf) {
        try { $qwen4State=Get-Content -LiteralPath $qwen4StatePath -Raw -Encoding UTF8 | ConvertFrom-Json; $qwen4LifecycleStatus=[string]$qwen4State.Status } catch { $qwen4LifecycleStatus='UnreadableStateRecord' }
    }
    Write-Host ('  Swift Qwen4 RustingStrata 1.8.9 lifecycle: {0}; target qualification remains UnqualifiedOnTarget' -f $qwen4LifecycleStatus) -ForegroundColor Yellow
    $experimentalGateStatus='NotQualified'
    if (Test-Path -LiteralPath $experimentalGatePath -PathType Leaf) {
        try { $experimentalGate = Get-Content -LiteralPath $experimentalGatePath -Raw -Encoding UTF8 | ConvertFrom-Json; $experimentalGateStatus=[string]$experimentalGate.Status } catch { $experimentalGateStatus='UnreadableGateRecord' }
    }
    Write-Host ('  Qwen3.6 experimental RDNA2 gate: {0}' -f $experimentalGateStatus)
    $experimentalLifecycleStatus = Get-Qwen36Status -StatePath $experimentalStatePath
    Write-Host ('  Qwen3.6 experimental lifecycle: {0} - {1}' -f $experimentalLifecycleStatus.Status,$experimentalLifecycleStatus.Message)
    $experimentalManifest = Join-Path $runtimeRoot 'RustingStrata\Experimental\main-1b0149cd\localai-build-manifest.json'
    if (Test-Path -LiteralPath $experimentalManifest -PathType Leaf) {
        try { $buildInfo=Get-Content -LiteralPath $experimentalManifest -Raw -Encoding UTF8|ConvertFrom-Json; Write-Host ('  Experimental source: {0}; exe SHA-256: {1}' -f $buildInfo.SourceCommit,$buildInfo.ExecutableSha256) } catch { Write-Host '  Experimental build manifest could not be read.' -ForegroundColor Yellow }
    } else { Write-Host '  Experimental source build: not built yet.' -ForegroundColor Yellow }
}
function Open-InferenceLogs {
    if (-not (Test-Path -LiteralPath $runRoot -PathType Container)) { New-Item -ItemType Directory -Path $runRoot -Force | Out-Null }
    Start-Process -FilePath 'explorer.exe' -ArgumentList ('"' + $runRoot + '"') | Out-Null
}

while ($true) {
    Clear-Host
    Write-Host '============================================================' -ForegroundColor DarkCyan
    Write-Host '       QWEN 35B INFERENCE AND RUNTIME BENCHMARKS' -ForegroundColor Cyan
    Write-Host '============================================================' -ForegroundColor DarkCyan
    Write-Host 'Qwen3.6 and Swift Qwen4 are separate routes | one runtime at a time | no KoboldCpp Runtime Manager changes'
    Write-Host ''
    Write-Host '  1. Show Qwen3.6/runtime/model status'
    Write-Host '  2. Download RustingStrata v1.8.8 only (about 39 MB; no other engines)'
    Write-Host '  3. Qualify Qwen3.6 + RX 6600M Vulkan device (hash + no-load preflight)'
    Write-Host '  4. Start Qwen3.6 server and run three API smoke repetitions'
    Write-Host '  5. Unload Qwen3.6 and stop the exact owned RustingStrata process'
    Write-Host '  6. Run short RustingStrata technical speed benchmark'
    Write-Host '  7. Download llama.cpp b13515 fallback only (separate runtime)'
    Write-Host '  8. Run llama.cpp b13515 fallback benchmark'
    Write-Host '  9. Open inference runtime logs'
    Write-Host ' 10. Build pinned experimental RustingStrata source (no inference)'
    Write-Host ' 11. Qualify experimental RustingStrata + RX 6600M Vulkan device'
    Write-Host ' 12. Start experimental Qwen3.6 server and run three API smoke repetitions'
    Write-Host ' 13. Unload experimental Qwen3.6 and stop its exact owned process'
    Write-Host ' 14. Download llama.cpp b13689 optional pre-release only'
    Write-Host ' 15. Run llama.cpp b13689 technical benchmark'
    Write-Host ' 16. Run short experimental RustingStrata technical benchmark'
    Write-Host ' 17. Download RustingStrata v1.8.9 Windows x64 only'
    Write-Host ' 18. Qualify RustingStrata v1.8.9 + RX 6600M Vulkan (no model load)'
    Write-Host ' 19. Start Qwen3.6 on RustingStrata v1.8.9; reuse accepted smoke (no inference)'
    Write-Host ' 20. Unload Qwen3.6 and stop the exact owned RustingStrata 1.8.9 process'
    Write-Host ' 21. Run short RustingStrata 1.8.9 technical benchmark'
    Write-Host ' 22. Qualify Swift Qwen4 + RustingStrata 1.8.9 (model load + 3 technical smokes + auto-unload; UNQUALIFIED)'
    Write-Host ' 23. Recover/stop Swift Qwen4 + RustingStrata 1.8.9 exact-owned server'
    Write-Host ' 24. Prepare PolyStrata v0.2.20-poly.16 Swift Qwen4 staged comparison (separate AMD HIP route)'
    Write-Host ' 25. Run PolyStrata Swift Qwen4 staged comparison benchmark (separate comparison candidate)'
    Write-Host '  0. Return to main launcher'
    Write-Host ''
    $choice = Read-Host 'Select an option'
    try {
        switch ($choice) {
            '1' { Show-RuntimeStatus; [void](Read-Host 'Press Enter to return') }
            '2' { & $downloadScript -WorkspaceRoot $WorkspaceRoot -Qwen36Only; [void](Read-Host 'Press Enter to return') }
            '3' { Qualify-RustingStrataQwen36; [void](Read-Host 'Press Enter to return') }
            '4' { Start-RustingStrataQwen36; [void](Read-Host 'Press Enter to return') }
            '5' { Stop-RustingStrataQwen36; [void](Read-Host 'Press Enter to return') }
            '6' { Run-RustingStrataTechnicalBenchmark; [void](Read-Host 'Press Enter to return') }
            '7' { & $downloadScript -WorkspaceRoot $WorkspaceRoot -LlamaCppB13515Only; [void](Read-Host 'Press Enter to return') }
            '8' { Run-LlamaCppBenchmark -Version 'b13515'; [void](Read-Host 'Press Enter to return') }
            '9' { Open-InferenceLogs }
            '10' { Build-ExperimentalRustingStrata; [void](Read-Host 'Press Enter to return') }
            '11' { Qualify-ExperimentalRustingStrataQwen36; [void](Read-Host 'Press Enter to return') }
            '12' { Start-ExperimentalRustingStrataQwen36; [void](Read-Host 'Press Enter to return') }
            '13' { Stop-ExperimentalRustingStrataQwen36; [void](Read-Host 'Press Enter to return') }
            '14' { & $downloadScript -WorkspaceRoot $WorkspaceRoot -LlamaCppB13689Only; [void](Read-Host 'Press Enter to return') }
            '15' { Run-LlamaCppBenchmark -Version 'b13689'; [void](Read-Host 'Press Enter to return') }
            '16' { Run-ExperimentalRustingStrataTechnicalBenchmark; [void](Read-Host 'Press Enter to return') }
            '17' { & $downloadScript -WorkspaceRoot $WorkspaceRoot -RustingStrata189Only; [void](Read-Host 'Press Enter to return') }
            '18' { Qualify-RustingStrata189Qwen36; [void](Read-Host 'Press Enter to return') }
            '19' { Start-RustingStrata189Qwen36; [void](Read-Host 'Press Enter to return') }
            '20' { Stop-RustingStrata189Qwen36; [void](Read-Host 'Press Enter to return') }
            '21' { Run-RustingStrata189TechnicalBenchmark; [void](Read-Host 'Press Enter to return') }
            '22' { Qualify-RustingStrata189Qwen4; [void](Read-Host 'Press Enter to return') }
            '23' { Stop-RustingStrata189Qwen4; [void](Read-Host 'Press Enter to return') }
            '24' { Install-SwiftQwen4PolyStrata; [void](Read-Host 'Press Enter to return') }
            '25' { Run-PolyStrataBenchmark; [void](Read-Host 'Press Enter to return') }
            '0' { return }
            default { Write-Host 'Invalid selection.' -ForegroundColor Yellow; Start-Sleep -Milliseconds 700 }
        }
    } catch {
        $moduleError = $_
        Write-Host ''
        Write-Host ('Qwen 35B module error: {0}' -f $moduleError.Exception.Message) -ForegroundColor Red
        Write-Host ('Exception type: {0}' -f $moduleError.Exception.GetType().FullName) -ForegroundColor DarkGray
        if ($moduleError.InvocationInfo) { Write-Host ('Location: {0}' -f $moduleError.InvocationInfo.PositionMessage) -ForegroundColor Yellow }
        if (-not [string]::IsNullOrWhiteSpace([string]$moduleError.ScriptStackTrace)) {
            Write-Host 'PowerShell stack trace:' -ForegroundColor DarkGray
            Write-Host $moduleError.ScriptStackTrace -ForegroundColor DarkGray
        }
        Write-Host 'No automatic retry or model-switch action was performed.' -ForegroundColor DarkGray
        [void](Read-Host 'Press Enter to return')
    }
}
```

### `Launcher\Modules\Qwen35Inference\RustingStrataLifecycle.ps1`
```powershell
# Qwen3.6 / RustingStrata v1.8.8 lifecycle adapter. Independent of KoboldCpp.
# Windows PowerShell 5.1. Runtime compatibility and model-role quality remain separate.

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

function Get-Qwen36Sha256 {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [string]$ProgressActivity = 'Verifying SHA-256',
        [string]$ProgressPath = ''
    )
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw ('File missing: ' + $Path) }

    $initialInfo = Get-Item -LiteralPath $Path -ErrorAction Stop
    [Int64]$expectedBytes = $initialInfo.Length
    if ($expectedBytes -le 0) { throw ('Cannot hash an empty file: ' + $Path) }

    # Explicit bounded-memory sequential hashing with a fixed 1 MiB buffer. The model is never read into one large byte array.
    # Asynchronous reads let the console keep displaying a heartbeat even when storage is slow.
    [int]$bufferSize = 1048576
    $buffer = New-Object byte[] $bufferSize
    $stream = $null
    $sha = $null
    $processed = [Int64]0
    $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
    $lastUiSeconds = -1.0
    $lastPercent = -1
    $lastProgressFileSeconds = -1.0
    $spinner = @('|','/','-','\')
    try {
        $options = [System.IO.FileOptions]::SequentialScan -bor [System.IO.FileOptions]::Asynchronous
        $stream = [System.IO.FileStream]::new(
            $Path,
            [System.IO.FileMode]::Open,
            [System.IO.FileAccess]::Read,
            [System.IO.FileShare]::Read,
            $bufferSize,
            $options
        )
        $sha = [System.Security.Cryptography.SHA256]::Create()

        while ($true) {
            $pendingRead = $stream.BeginRead($buffer,0,$buffer.Length,$null,$null)
            $waitHandle = $pendingRead.AsyncWaitHandle
            try {
                while (-not $waitHandle.WaitOne(250)) {
                    $elapsed = [Math]::Max(0.001,$stopwatch.Elapsed.TotalSeconds)
                    $percent = [int][Math]::Floor(($processed * 100.0) / $expectedBytes)
                    $rateMiB = ($processed / 1MB) / $elapsed
                    $spin = $spinner[[int]([Math]::Floor($elapsed * 4) % $spinner.Count)]
                    $status = ('{0}% | {1:N2}/{2:N2} GiB | {3:N1} MiB/s | elapsed {4} | reading {5}' -f $percent,($processed/1GB),($expectedBytes/1GB),$rateMiB,$stopwatch.Elapsed.ToString('hh\:mm\:ss'),$spin)
                    if ($elapsed -ge 2 -and $rateMiB -gt 0) {
                        $remainingSeconds = (($expectedBytes - $processed) / 1MB) / $rateMiB
                        if ($remainingSeconds -ge 0 -and $remainingSeconds -lt 86400) {
                            $status += (' | ETA {0}' -f ([TimeSpan]::FromSeconds($remainingSeconds).ToString('hh\:mm\:ss')))
                        }
                    }
                    Write-Progress -Activity ($ProgressActivity + ': ' + [System.IO.Path]::GetFileName($Path)) -Status $status -PercentComplete ([Math]::Min(99,[Math]::Max(0,$percent)))
                    if (-not [string]::IsNullOrWhiteSpace($ProgressPath) -and (($stopwatch.Elapsed.TotalSeconds - $lastProgressFileSeconds) -ge 1.0)) {
                        Publish-Qwen36HashProgress -Path $ProgressPath -Status 'Running' -Phase 'WaitingForRead' -BytesRead $processed -TotalBytes $expectedBytes -RateMiB $rateMiB -ElapsedSeconds $stopwatch.Elapsed.TotalSeconds
                        $lastProgressFileSeconds = $stopwatch.Elapsed.TotalSeconds
                    }
                }
                $read = $stream.EndRead($pendingRead)
            } finally {
                if ($null -ne $waitHandle) { $waitHandle.Dispose() }
            }

            if ($read -le 0) { break }
            [void]$sha.TransformBlock($buffer,0,$read,$buffer,0)
            $processed += $read

            $elapsed = [Math]::Max(0.001,$stopwatch.Elapsed.TotalSeconds)
            $percent = [int][Math]::Floor(($processed * 100.0) / $expectedBytes)
            if (($stopwatch.Elapsed.TotalSeconds - $lastUiSeconds) -ge 0.25 -or $percent -gt $lastPercent -or $processed -ge $expectedBytes) {
                $rateMiB = ($processed / 1MB) / $elapsed
                $status = ('{0}% | {1:N2}/{2:N2} GiB | {3:N1} MiB/s | elapsed {4}' -f $percent,($processed/1GB),($expectedBytes/1GB),$rateMiB,$stopwatch.Elapsed.ToString('hh\:mm\:ss'))
                if ($elapsed -ge 2 -and $rateMiB -gt 0) {
                    $remainingSeconds = (($expectedBytes - $processed) / 1MB) / $rateMiB
                    if ($remainingSeconds -ge 0 -and $remainingSeconds -lt 86400) {
                        $status += (' | ETA {0}' -f ([TimeSpan]::FromSeconds($remainingSeconds).ToString('hh\:mm\:ss')))
                    }
                }
                Write-Progress -Activity ($ProgressActivity + ': ' + [System.IO.Path]::GetFileName($Path)) -Status $status -PercentComplete ([Math]::Min(99,[Math]::Max(0,$percent)))
                $lastUiSeconds = $stopwatch.Elapsed.TotalSeconds
                $lastPercent = $percent
                if (-not [string]::IsNullOrWhiteSpace($ProgressPath) -and (($stopwatch.Elapsed.TotalSeconds - $lastProgressFileSeconds) -ge 1.0 -or $processed -ge $expectedBytes)) {
                    Publish-Qwen36HashProgress -Path $ProgressPath -Status 'Running' -Phase 'Hashing' -BytesRead $processed -TotalBytes $expectedBytes -RateMiB $rateMiB -ElapsedSeconds $stopwatch.Elapsed.TotalSeconds
                    $lastProgressFileSeconds = $stopwatch.Elapsed.TotalSeconds
                }
            }
        }

        $empty = New-Object byte[] 0
        [void]$sha.TransformFinalBlock($empty,0,0)
        if ($processed -ne $expectedBytes) {
            throw ('File length changed or an incomplete read occurred while hashing. Expected {0} bytes; read {1}.' -f $expectedBytes,$processed)
        }
        $finalInfo = Get-Item -LiteralPath $Path -ErrorAction Stop
        if ([Int64]$finalInfo.Length -ne $expectedBytes -or $finalInfo.LastWriteTimeUtc -ne $initialInfo.LastWriteTimeUtc) {
            throw ('File metadata changed during SHA-256 verification: ' + $Path)
        }
        $hash = [BitConverter]::ToString($sha.Hash).Replace('-','').ToLowerInvariant()
        $stopwatch.Stop()
        Write-Progress -Activity ($ProgressActivity + ': ' + [System.IO.Path]::GetFileName($Path)) -Status ('100% | {0:N2} GiB verified | elapsed {1}' -f ($processed/1GB),$stopwatch.Elapsed.ToString('hh\:mm\:ss')) -PercentComplete 100
        Write-Progress -Activity ($ProgressActivity + ': ' + [System.IO.Path]::GetFileName($Path)) -Completed
        if (-not [string]::IsNullOrWhiteSpace($ProgressPath)) { Publish-Qwen36HashProgress -Path $ProgressPath -Status 'Completed' -Phase 'Complete' -BytesRead $processed -TotalBytes $expectedBytes -RateMiB (($processed/1MB)/[Math]::Max(0.001,$stopwatch.Elapsed.TotalSeconds)) -ElapsedSeconds $stopwatch.Elapsed.TotalSeconds }
        return $hash
    } catch {
        try {
            Write-Progress -Activity ($ProgressActivity + ': ' + [System.IO.Path]::GetFileName($Path)) -Status 'Hash verification failed; diagnostics are being recorded.' -Completed
        } catch { }
        throw
    } finally {
        if ($null -ne $stream) { $stream.Dispose() }
        if ($null -ne $sha) { $sha.Dispose() }
        $buffer = $null
    }
}
function Set-Qwen36RecordProperty {
    param(
        [Parameter(Mandatory=$true)]$Record,
        [Parameter(Mandatory=$true)][string]$Name,
        $Value
    )
    $property = $Record.PSObject.Properties[$Name]
    if ($null -eq $property) {
        $Record | Add-Member -MemberType NoteProperty -Name $Name -Value $Value -Force
    } else {
        $property.Value = $Value
    }
}

function Initialize-Qwen36ServerState {
    param([Parameter(Mandatory=$true)]$State)
    if ($null -eq $State) { throw 'Cannot initialize a null Qwen3.6 server-state record.' }
    # v0.2.7: older v0.2.5/v0.2.6 records predate stop-phase fields. Add defaults
    # before recovery reads or writes them; preserve every value already recorded.
    $defaults = [ordered]@{
        ApiModelId=''
        SmokeStatus='NotRun'
        SmokeRepetitions=0
        SmokeRecordPath=''
        LastHealthStatus='NotChecked'
        StoppedAt=''
        StopPhase='NotStarted'
        StopFailurePhase=''
        StopFailure=''
        UnloadStatus='NotAttempted'
        UnloadResponse=$null
        ProcessStopMethod=''
        StopUpdatedAt=''
        StopMessage=''
    }
    foreach ($name in $defaults.Keys) {
        if ($null -eq $State.PSObject.Properties[[string]$name]) {
            Set-Qwen36RecordProperty -Record $State -Name ([string]$name) -Value $defaults[$name]
        }
    }
    return $State
}

function Write-Qwen36Json {
    param($Record,[string]$Path)
    $parent = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $parent -PathType Container)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
    $temp = $Path + '.' + [Guid]::NewGuid().ToString('N') + '.tmp'
    try {
        $Record | ConvertTo-Json -Depth 24 | Set-Content -LiteralPath $temp -Encoding UTF8
        Move-Item -LiteralPath $temp -Destination $Path -Force | Out-Null
    } finally {
        if (Test-Path -LiteralPath $temp -PathType Leaf) { Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue }
    }
}

function Publish-Qwen36HashProgress {
    param([string]$Path,[string]$Status,[string]$Phase,[Int64]$BytesRead,[Int64]$TotalBytes,[double]$RateMiB,[double]$ElapsedSeconds)
    if ([string]::IsNullOrWhiteSpace($Path)) { return }
    $percent = 0
    if ($TotalBytes -gt 0) { $percent = [int][Math]::Min(100,[Math]::Floor(($BytesRead*100.0)/$TotalBytes)) }
    $etaSeconds = $null
    if ($RateMiB -gt 0 -and $TotalBytes -gt $BytesRead) {
        $candidate = (($TotalBytes-$BytesRead)/1MB)/$RateMiB
        if ($candidate -ge 0 -and $candidate -lt 86400) { $etaSeconds = [double]$candidate }
    }
    $record = [pscustomobject]@{
        SchemaVersion=1;Status=$Status;Phase=$Phase;BytesRead=$BytesRead;TotalBytes=$TotalBytes
        PercentComplete=$percent;RateMiBPerSecond=$RateMiB;ElapsedSeconds=$ElapsedSeconds;EtaSeconds=$etaSeconds
        UpdatedAt=(Get-Date).ToString('o');WorkerProcessId=$PID
    }
    Write-Qwen36Json -Record $record -Path $Path
}

function ConvertTo-Qwen36Argument {
    param([string]$Value)
    if ($Value -match '[\s"]') { return '"' + $Value.Replace('"','\"') + '"' }
    return $Value
}
function Get-Qwen36SystemSnapshot {
    $os = $null; $gpu = @(); $drivers = @(); $process = $null; $pageFiles = @()
    try { $os = Get-CimInstance Win32_OperatingSystem } catch { }
    try {
        foreach ($item in @(Get-CimInstance Win32_VideoController)) {
            $gpu += [string]$item.Name
            $drivers += [string]$item.DriverVersion
        }
    } catch { }
    try { $process = Get-Process -Id $PID -ErrorAction Stop; $process.Refresh() } catch { }
    try {
        $pageFiles = @(Get-CimInstance Win32_PageFileUsage | ForEach-Object {
            [pscustomobject]@{
                Name=[string]$_.Name
                AllocatedBaseSizeBytes=([Int64]$_.AllocatedBaseSize * 1MB)
                CurrentUsageBytes=([Int64]$_.CurrentUsage * 1MB)
                PeakUsageBytes=([Int64]$_.PeakUsage * 1MB)
            }
        })
    } catch { }
    $total = $null; $free = $null; $totalVirtual = $null; $freeVirtual = $null; $caption = ''; $version = ''
    if ($null -ne $os) {
        $total = [Int64]$os.TotalVisibleMemorySize * 1KB
        $free = [Int64]$os.FreePhysicalMemory * 1KB
        $totalVirtual = [Int64]$os.TotalVirtualMemorySize * 1KB
        $freeVirtual = [Int64]$os.FreeVirtualMemory * 1KB
        $caption = [string]$os.Caption
        $version = [string]$os.Version
    }
    return [pscustomobject]@{
        ComputerName=$env:COMPUTERNAME
        OsCaption=$caption
        OsVersion=$version
        GpuNames=@($gpu)
        GpuDriverVersions=@($drivers)
        Is64BitOperatingSystem=[Environment]::Is64BitOperatingSystem
        Is64BitPowerShellProcess=[Environment]::Is64BitProcess
        PowerShellVersion=$PSVersionTable.PSVersion.ToString()
        PowerShellProcessId=$PID
        TotalPhysicalMemoryBytes=$total
        FreePhysicalMemoryBytes=$free
        TotalVirtualMemoryBytes=$totalVirtual
        FreeVirtualMemoryBytes=$freeVirtual
        PowerShellWorkingSetBytes=$(if($process){[Int64]$process.WorkingSet64}else{$null})
        PowerShellPrivateBytes=$(if($process){[Int64]$process.PrivateMemorySize64}else{$null})
        PowerShellVirtualBytes=$(if($process){[Int64]$process.VirtualMemorySize64}else{$null})
        PageFileUsage=@($pageFiles)
        LogicalProcessors=[Environment]::ProcessorCount
        CpuTemperature='Not measured'
        DedicatedGpuMemory='Not measured'
    }
}
function Get-Qwen36AcceptedTechnicalSmokeRunId { return '20261225_064253_897_debbbe0a' }
function Resolve-Qwen36AcceptedSmokeRecordPath {
    param([string]$WorkspaceRoot,[string]$RunId=(Get-Qwen36AcceptedTechnicalSmokeRunId))
    $approvedRunId=Get-Qwen36AcceptedTechnicalSmokeRunId
    if([string]$RunId -cne $approvedRunId){throw 'Only the explicitly accepted Qwen3.6 smoke RunId may be reused.'}
    $searchRoot=Join-Path ([System.IO.Path]::GetFullPath($WorkspaceRoot)) 'Logs\Benchmarks\InferenceRuntimes'
    if(-not(Test-Path -LiteralPath $searchRoot -PathType Container)){throw ('Accepted smoke search root is missing: '+$searchRoot+'. No inference was sent.')}
    $leaf=$approvedRunId+'.api-smoke.json'
    $matches=@(Get-ChildItem -LiteralPath $searchRoot -Filter $leaf -File -Recurse -ErrorAction SilentlyContinue)
    if($matches.Count -ne 1){throw ('Expected exactly one accepted smoke JSON named '+$leaf+'; found '+$matches.Count+'. No inference was sent.')}
    return [System.IO.Path]::GetFullPath([string]$matches[0].FullName)
}

function Invoke-Qwen36HashWorker {
    param([string]$Path,[string]$WorkerScriptPath,[string]$RunRoot,[string]$Label = 'Qwen3.6 model SHA-256')

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw ('Hash worker input file missing: '+$Path) }
    if (-not (Test-Path -LiteralPath $WorkerScriptPath -PathType Leaf)) { throw ('Isolated hash worker script missing: '+$WorkerScriptPath) }

    $systemBefore = Get-Qwen36SystemSnapshot
    if ($systemBefore.Is64BitOperatingSystem -and -not $systemBefore.Is64BitPowerShellProcess) {
        throw 'Isolated hash worker refused: parent LocalAI controller is 32-bit PowerShell on a 64-bit OS. Restart through 64-bit Windows PowerShell.'
    }

    $folder = Join-Path $RunRoot (Get-Date -Format 'yyyy-MM-dd')
    if (-not (Test-Path -LiteralPath $folder -PathType Container)) { New-Item -ItemType Directory -Path $folder -Force | Out-Null }
    $id = (Get-Date -Format 'yyyyMMdd_HHmmss_fff') + '_' + [Guid]::NewGuid().ToString('N').Substring(0,8)
    $progressPath = Join-Path $folder ($id+'.hash-progress.json')
    $resultPath = Join-Path $folder ($id+'.hash-worker.json')
    $parentRecordPath = Join-Path $folder ($id+'.hash-supervisor.json')
    $stdoutPath = Join-Path $folder ($id+'.hash-worker.stdout.tmp')
    $stderrPath = Join-Path $folder ($id+'.hash-worker.stderr.tmp')
    $powerShellExe = Join-Path $PSHOME 'powershell.exe'
    if (-not (Test-Path -LiteralPath $powerShellExe -PathType Leaf)) { throw ('PowerShell host executable not found: '+$powerShellExe) }

    $arguments = @('-NoLogo','-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-File',$WorkerScriptPath,'-Path',$Path,'-ProgressPath',$progressPath,'-ResultPath',$resultPath)
    $line = (@($arguments | ForEach-Object { ConvertTo-Qwen36Argument ([string]$_) }) -join ' ')
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    $process = $null
    $processExit = -999
    $launchFailure = ''
    $lastProgress = $null
    $lastProgressAt = $null
    $spinner = @('|','/','-','\')
    $tick = 0

    Write-Host ''
    Write-Host ('Starting isolated hash worker: {0}' -f $Label) -ForegroundColor Cyan
    Write-Host 'Only the worker owns the large-file stream and hash buffer. LocalAI remains the supervising controller.' -ForegroundColor DarkGray
    try {
        $process = Start-Process -FilePath $powerShellExe -ArgumentList $line -WorkingDirectory (Split-Path -Parent $WorkerScriptPath) -PassThru -WindowStyle Hidden -RedirectStandardOutput $stdoutPath -RedirectStandardError $stderrPath
        try { $process.PriorityClass = [System.Diagnostics.ProcessPriorityClass]::BelowNormal } catch { }
        while (-not $process.WaitForExit(1000)) {
            $tick++
            if (Test-Path -LiteralPath $progressPath -PathType Leaf) {
                try {
                    $candidate = Get-Content -LiteralPath $progressPath -Raw -Encoding UTF8 | ConvertFrom-Json
                    if ($null -ne $candidate -and [string]$candidate.Status -eq 'Running') {
                        $lastProgress = $candidate
                        $lastProgressAt = Get-Date
                    }
                } catch { }
            }
            $frame = $spinner[$tick % $spinner.Count]
            if ($null -ne $lastProgress) {
                $age = 999
                if ($null -ne $lastProgressAt) { $age = [Math]::Max(0,((Get-Date)-$lastProgressAt).TotalSeconds) }
                $percent = [int]$lastProgress.PercentComplete
                $status = ('{0}% | {1:N2}/{2:N2} GiB | {3:N1} MiB/s | elapsed {4}' -f $percent,([Int64]$lastProgress.BytesRead/1GB),([Int64]$lastProgress.TotalBytes/1GB),[double]$lastProgress.RateMiBPerSecond,$watch.Elapsed.ToString('hh\:mm\:ss'))
                if ($null -ne $lastProgress.EtaSeconds) { $status += (' | ETA {0}' -f ([TimeSpan]::FromSeconds([double]$lastProgress.EtaSeconds).ToString('hh\:mm\:ss'))) }
                if ($age -gt 4) { $status += (' | worker heartbeat delayed {0:N0}s {1}' -f $age,$frame) }
                Write-Progress -Activity $Label -Status $status -PercentComplete ([Math]::Min(99,[Math]::Max(0,$percent)))
            } else {
                Write-Progress -Activity $Label -Status ('Waiting for isolated worker {0} | elapsed {1}' -f $frame,$watch.Elapsed.ToString('hh\:mm\:ss'))
            }
        }
        $process.WaitForExit()
        $processExit = [int]$process.ExitCode
        $watch.Stop()
        Write-Progress -Activity $Label -Completed
    } catch {
        $launchFailure = $_.Exception.Message
        $watch.Stop()
        try { Write-Progress -Activity $Label -Completed } catch { }
    }

    $stdout = ''; $stderr = ''
    if (Test-Path -LiteralPath $stdoutPath -PathType Leaf) {
        try { $stdout = Get-Content -LiteralPath $stdoutPath -Raw -Encoding UTF8 } catch { }
        Remove-Item -LiteralPath $stdoutPath -Force -ErrorAction SilentlyContinue
    }
    if (Test-Path -LiteralPath $stderrPath -PathType Leaf) {
        try { $stderr = Get-Content -LiteralPath $stderrPath -Raw -Encoding UTF8 } catch { }
        Remove-Item -LiteralPath $stderrPath -Force -ErrorAction SilentlyContinue
    }

    $workerResult = $null
    if (Test-Path -LiteralPath $resultPath -PathType Leaf) {
        try { $workerResult = Get-Content -LiteralPath $resultPath -Raw -Encoding UTF8 | ConvertFrom-Json } catch { }
    }
    $systemAfter = $null
    try { $systemAfter = Get-Qwen36SystemSnapshot } catch { }
    $inputInfo = Get-Item -LiteralPath $Path -ErrorAction SilentlyContinue
    $parentRecord = [pscustomobject]@{
        SchemaVersion=1
        RunId=$id
        Status=$(if($processExit -eq 0 -and $null -ne $workerResult -and [string]$workerResult.Status -eq 'Completed'){'Completed'}else{'Failed'})
        Label=$Label
        InputPath=$Path
        InputBytes=$(if($inputInfo){[Int64]$inputInfo.Length}else{$null})
        WorkerScript=$WorkerScriptPath
        WorkerExecutable=$powerShellExe
        WorkerProcessId=$(if($process){[int]$process.Id}else{$null})
        WorkerExitCode=$processExit
        LaunchFailure=$launchFailure
        ElapsedSeconds=$watch.Elapsed.TotalSeconds
        ProgressPath=$progressPath
        WorkerResultPath=$resultPath
        WorkerStdOut=$stdout
        WorkerStdErr=$stderr
        WorkerResult=$workerResult
        ControllerSystemBefore=$systemBefore
        ControllerSystemAfter=$systemAfter
        RecordedAt=(Get-Date).ToString('o')
        CleanupScope='Only the isolated hash worker is owned by this operation. No inference server or system-wide cache is stopped or purged.'
    }
    Write-Qwen36Json -Record $parentRecord -Path $parentRecordPath

    if ([string]$parentRecord.Status -ne 'Completed') {
        Write-Host ('Isolated hash worker failed with exit code {0}. LocalAI controller remains active.' -f $processExit) -ForegroundColor Red
        Write-Host ('Worker result: {0}' -f $resultPath) -ForegroundColor Yellow
        Write-Host ('Supervisor record: {0}' -f $parentRecordPath) -ForegroundColor Yellow
        if (-not [string]::IsNullOrWhiteSpace($launchFailure)) { throw ('Could not run isolated hash worker: '+$launchFailure+'; supervisor record: '+$parentRecordPath) }
        throw ('Isolated hash worker failed (exit '+$processExit+'). No inference process or system-wide cache was terminated. Supervisor record: '+$parentRecordPath)
    }

    Write-Host ('Isolated model hash completed in {0}; worker process exited and released its process-local memory.' -f $watch.Elapsed.ToString('hh\:mm\:ss')) -ForegroundColor Green
    Write-Host ('Hash worker evidence: {0}' -f $resultPath) -ForegroundColor DarkGray
    Write-Host ('Hash supervisor evidence: {0}' -f $parentRecordPath) -ForegroundColor DarkGray
    return [pscustomobject]@{
        ActualSha256=[string]$workerResult.ActualSha256
        WorkerProcessId=[int]$process.Id
        WorkerResultPath=$resultPath
        SupervisorRecordPath=$parentRecordPath
        SystemBefore=$systemBefore
        SystemAfter=$systemAfter
    }
}

function Get-Qwen36PortListenerInfo {
    param([int]$Port = 8081)
    $records = New-Object System.Collections.ArrayList
    $connections = @()
    try { $connections = @(Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction Stop) } catch { }
    foreach ($connection in $connections) {
        $processId = [int]$connection.OwningProcess
        $processInfo = $null
        if ($processId -gt 0) {
            try { $processInfo = Get-CimInstance Win32_Process -Filter ('ProcessId = '+$processId) -ErrorAction Stop } catch { }
        }
        [void]$records.Add([pscustomobject]@{
            Port=$Port
            ProcessId=$processId
            Executable=$(if($processInfo){[string]$processInfo.ExecutablePath}else{''})
            CommandLine=$(if($processInfo){[string]$processInfo.CommandLine}else{''})
            OwnerKnown=($null -ne $processInfo)
        })
    }

    # Fallback only confirms that a listener exists; it does not guess its owner.
    if ($records.Count -eq 0) {
        $client = New-Object System.Net.Sockets.TcpClient
        try {
            $async = $client.BeginConnect('127.0.0.1',$Port,$null,$null)
            if ($async.AsyncWaitHandle.WaitOne(300)) {
                try {
                    $client.EndConnect($async)
                    [void]$records.Add([pscustomobject]@{Port=$Port;ProcessId=0;Executable='';CommandLine='';OwnerKnown=$false})
                } catch { }
            }
        } catch { }
        finally { $client.Close() }
    }
    return @($records.ToArray())
}

function Format-Qwen36PortListenerInfo {
    param([object[]]$Listeners)
    $parts = @()
    foreach ($listener in @($Listeners)) {
        if ([int]$listener.ProcessId -gt 0) {
            $exeName = 'executable unavailable'
            if (-not [string]::IsNullOrWhiteSpace([string]$listener.Executable)) {
                $exeName = [System.IO.Path]::GetFileName([string]$listener.Executable)
            }
            $parts += ('PID {0} ({1})' -f [int]$listener.ProcessId,$exeName)
        } else {
            $parts += 'listener detected; owning PID unavailable'
        }
    }
    return ($parts -join '; ')
}

function Test-Qwen36PortListening {
    param([int]$Port = 8081)
    return (@(Get-Qwen36PortListenerInfo -Port $Port).Count -gt 0)
}

function Get-Qwen36Runtime {
    param($Model,[string]$RuntimeId = 'RustingStrata-1.8.8-Vulkan')
    $matches = @($Model.RuntimeCandidates | Where-Object { [string]$_.RuntimeId -eq $RuntimeId })
    if ($matches.Count -ne 1) { throw ('Registry must contain exactly one runtime candidate: ' + $RuntimeId) }
    return $matches[0]
}
function Invoke-Qwen36Cli {
    param([string]$Executable,[string[]]$Arguments,[string]$ModelId,[string]$ModelPath,[string]$ModelHash,[string]$RuntimeHash,[string]$Label,[string]$RunRoot,[int]$CooldownSeconds = 30,[string]$RuntimeId = 'RustingStrata-1.8.8-Vulkan',[hashtable]$EnvironmentVariables = @{})
    $folder = Join-Path $RunRoot (Get-Date -Format 'yyyy-MM-dd')
    if (-not (Test-Path -LiteralPath $folder -PathType Container)) { New-Item -ItemType Directory -Path $folder -Force | Out-Null }
    $id = (Get-Date -Format 'yyyyMMdd_HHmmss_fff') + '_' + [Guid]::NewGuid().ToString('N').Substring(0,8)
    $out = Join-Path $folder ($id + '.stdout.log'); $err = Join-Path $folder ($id + '.stderr.log')
    $line = (@($Arguments | ForEach-Object { ConvertTo-Qwen36Argument ([string]$_) }) -join ' ')
    $environmentNames = @('STRATA_VERBOSE','STRATA_NO_UPDATE_CHECK') + @($EnvironmentVariables.Keys)
    $oldEnvironment = @{}
    foreach ($name in @($environmentNames | Select-Object -Unique)) { $oldEnvironment[$name] = [Environment]::GetEnvironmentVariable([string]$name,[EnvironmentVariableTarget]::Process) }
    $exit = -999; $failure = ''; $started = (Get-Date).ToString('o'); $process = $null
    $waitWatch = [System.Diagnostics.Stopwatch]::StartNew()
    $spinner = @('|','/','-','\')
    try {
        Write-Host ''
        Write-Host ('Starting external runtime phase: {0}' -f $Label) -ForegroundColor Cyan
        Write-Host 'Progress is indeterminate while the runtime performs its own Vulkan/model check; elapsed time and activity heartbeat will remain visible.' -ForegroundColor DarkGray
        [Environment]::SetEnvironmentVariable('STRATA_VERBOSE','1',[EnvironmentVariableTarget]::Process)
        [Environment]::SetEnvironmentVariable('STRATA_NO_UPDATE_CHECK','1',[EnvironmentVariableTarget]::Process)
        foreach ($key in $EnvironmentVariables.Keys) { [Environment]::SetEnvironmentVariable([string]$key,[string]$EnvironmentVariables[$key],[EnvironmentVariableTarget]::Process) }
        $process = Start-Process -FilePath $Executable -ArgumentList $line -WorkingDirectory (Split-Path -Parent $Executable) -PassThru -RedirectStandardOutput $out -RedirectStandardError $err
        try { $process.PriorityClass = [System.Diagnostics.ProcessPriorityClass]::BelowNormal } catch { }
        $tick = 0
        while (-not $process.WaitForExit(1000)) {
            $frame = $spinner[$tick % $spinner.Count]
            $status = ('Still running {0} | elapsed {1} | waiting for child process' -f $frame,$waitWatch.Elapsed.ToString('hh\:mm\:ss'))
            Write-Progress -Activity $Label -Status $status
            $tick++
        }
        $process.WaitForExit()
        $waitWatch.Stop()
        Write-Progress -Activity $Label -Completed
        $exit = [int]$process.ExitCode
        Write-Host ('External runtime phase finished after {0}; exit code {1}.' -f $waitWatch.Elapsed.ToString('hh\:mm\:ss'),$exit) -ForegroundColor $(if($exit -eq 0){'Green'}else{'Yellow'})
    } catch {
        $failure = $_.Exception.Message
        $waitWatch.Stop()
        try { Write-Progress -Activity $Label -Completed } catch { }
    }
    finally {
        foreach ($name in @($oldEnvironment.Keys)) { [Environment]::SetEnvironmentVariable([string]$name,$oldEnvironment[$name],[EnvironmentVariableTarget]::Process) }
    }
    $stdout = ''; $stderr = ''
    if (Test-Path -LiteralPath $out -PathType Leaf) { $stdout = [System.IO.File]::ReadAllText($out,[System.Text.Encoding]::UTF8) }
    if (Test-Path -LiteralPath $err -PathType Leaf) { $stderr = [System.IO.File]::ReadAllText($err,[System.Text.Encoding]::UTF8) }
    $record = [pscustomobject]@{SchemaVersion=1;RunId=$id;Label=$Label;ModelId=$ModelId;RuntimeId=$RuntimeId;RuntimeEnvironment=$EnvironmentVariables;ModelPath=$ModelPath;ModelSha256=$ModelHash;Executable=$Executable;RuntimeSha256=$RuntimeHash;Arguments=@($Arguments);CommandLine=($Executable+' '+$line);StartedAt=$started;EndedAt=(Get-Date).ToString('o');ExitCode=$exit;ProcessId=$(if($process){[Int64]$process.Id}else{$null});EvidenceStatus='Complete';EvidenceError='';ProcessError=$failure;StdOut=$stdout;StdErr=$stderr;StdOutPath=$out;StdErrPath=$err;System=(Get-Qwen36SystemSnapshot);CooldownSeconds=$CooldownSeconds;TemperatureMeasured=$false;ExternalPhaseElapsedSeconds=$waitWatch.Elapsed.TotalSeconds;Note='Technical runtime evidence only; no semantic/model-role score.'}
    $json = Join-Path $folder ($id + '.json')
    Write-Qwen36Json -Record $record -Path $json
    @('RunId: '+$id,'Label: '+$Label,'Runtime: '+$RuntimeId,'Model: '+$ModelId,'ModelSHA256: '+$ModelHash,'RuntimeSHA256: '+$RuntimeHash,'RuntimeEnvironment: '+(ConvertTo-Json -InputObject $EnvironmentVariables -Compress -Depth 4),'ExitCode: '+$exit,'ProcessError: '+$failure,'ExternalPhaseElapsedSeconds: '+$record.ExternalPhaseElapsedSeconds,'Command: '+$record.CommandLine,'','--- STDOUT ---',$stdout,'','--- STDERR ---',$stderr,'JSON: '+$json) | Set-Content -LiteralPath (Join-Path $folder ($id+'.txt')) -Encoding UTF8
    Write-Host ('Evidence JSON: {0}' -f $json) -ForegroundColor DarkGray
    if ($CooldownSeconds -gt 0) { Write-Host ('Idle cooldown: {0}s' -f $CooldownSeconds) -ForegroundColor DarkGray; Start-Sleep -Seconds $CooldownSeconds }
    return [pscustomobject]@{Record=$record;ExitCode=$exit;JsonPath=$json;EvidenceStatus='Complete';StdOutPath=$out;StdErrPath=$err}
}

function Invoke-Qwen36Preflight {
    param([string]$WorkspaceRoot,$Model,[string]$ModelPath,$Runtime,[string]$RunRoot,[string]$GatePath,[string]$HashWorkerScriptPath)
    $exe = [System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot ([string]$Runtime.ExecutableRelativePath)))
    if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) { throw ('Selected RustingStrata runtime executable is missing. Install/build the selected candidate first: '+$exe) }
    $runtimeId = [string]$Runtime.RuntimeId
    $runtimeVersion = [string]$Runtime.RuntimeVersion
    $runtimeEnvironment = @{}
    if ($Runtime.PSObject.Properties.Name -contains 'RequiredEnvironment') {
        foreach ($entry in @($Runtime.RequiredEnvironment)) {
            if (-not [string]::IsNullOrWhiteSpace([string]$entry.Name)) { $runtimeEnvironment[[string]$entry.Name] = [string]$entry.Value }
        }
    }
    $expectedModel = ([string]$Model.KnownSha256).ToLowerInvariant()
    $expectedRuntime = ([string]$Runtime.ExpectedSha256).ToLowerInvariant()
    $buildManifest = $null
    $buildManifestPath = ''
    if ($Runtime.PSObject.Properties.Name -contains 'BuildManifestRelativePath' -and -not [string]::IsNullOrWhiteSpace([string]$Runtime.BuildManifestRelativePath)) {
        $buildManifestPath = [System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot ([string]$Runtime.BuildManifestRelativePath)))
        if (-not (Test-Path -LiteralPath $buildManifestPath -PathType Leaf)) { throw ('Experimental runtime build manifest is missing: ' + $buildManifestPath) }
        $buildManifest = Get-Content -LiteralPath $buildManifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
        if ([string]$buildManifest.SourceCommit -ne [string]$Runtime.SourceCommit) { throw 'Experimental runtime source commit does not match the registry pin.' }
        if (-not $runtimeEnvironment.ContainsKey('STRATA_VK_GEMMI_SINGLE') -or [string]$buildManifest.RequiredEnvironment.STRATA_VK_GEMMI_SINGLE -ne [string]$runtimeEnvironment['STRATA_VK_GEMMI_SINGLE']) { throw 'Experimental runtime build manifest and registry disagree about the required Vulkan kernel environment.' }
        $expectedRuntime = ([string]$buildManifest.ExecutableSha256).ToLowerInvariant()
    }
    if ($expectedModel -notmatch '^[0-9a-f]{64}$' -or $expectedRuntime -notmatch '^[0-9a-f]{64}$') { throw 'Model/runtime SHA-256 pin or build-manifest hash missing or invalid.' }

    $modelInfo = Get-Item -LiteralPath $ModelPath -ErrorAction Stop
    $systemBefore = Get-Qwen36SystemSnapshot
    $dateFolder = Join-Path $RunRoot (Get-Date -Format 'yyyy-MM-dd')
    if (-not (Test-Path -LiteralPath $dateFolder -PathType Container)) { New-Item -ItemType Directory -Path $dateFolder -Force | Out-Null }
    $preflightId = (Get-Date -Format 'yyyyMMdd_HHmmss_fff') + '_' + [Guid]::NewGuid().ToString('N').Substring(0,8)
    $diagnosticPath = Join-Path $dateFolder ($preflightId + '.preflight.json')
    $preflightRecord = [pscustomobject]@{
        SchemaVersion=1
        RunId=$preflightId
        Status='HashingModel'
        Phase='ModelSha256'
        ModelPath=$ModelPath
        ModelBytes=[Int64]$modelInfo.Length
        ExpectedModelSha256=$expectedModel
        RuntimeId=$runtimeId
        RuntimeExecutable=$exe
        SystemBeforeHash=$systemBefore
        StartedAt=(Get-Date).ToString('o')
        HashMethod='SHA256 over asynchronous sequential FileStream reads; fixed 1 MiB buffer'
        Scope='Integrity verification only; no model weights uploaded and no inference started'
        HashWorkerProcessId=$null
        HashWorkerResultPath=''
        HashSupervisorRecordPath=''
        SystemAfterHashWorker=$null
        ActualModelSha256=''
        ModelHashCompletedAt=''
        ActualRuntimeSha256=''
        RuntimeBytes=[Int64]((Get-Item -LiteralPath $exe).Length)
        RuntimeHashStartedAt=''
        RuntimeHashCompletedAt=''
        RuntimeHashElapsedSeconds=$null
        RuntimeHashMiBPerSecond=$null
        RuntimeProcessId=$null
        RuntimeProcessExitCode=$null
        RuntimeProcessEvidenceStatus=''
        RuntimeProcessEvidencePath=''
        RuntimeProcessStdOutPath=''
        RuntimeProcessStdErrPath=''
        FailurePhase=''
        FailureScriptStack=''
        GateStatus=''
        GateReason=''
        FailureType=''
        Failure=''
        SystemAfterFailure=$null
        CompletedAt=''
    }
    Write-Qwen36Json -Record $preflightRecord -Path $diagnosticPath
    $pendingGate = [pscustomobject]@{
        SchemaVersion=1;Status='PreflightInProgress';Reason='A newer qualification attempt has started.'
        ModelId=[string]$Model.ModelId;ModelPath=$ModelPath;Executable=$exe;RuntimeId=$runtimeId
        StartedAt=$preflightRecord.StartedAt;PreflightDiagnosticPath=$diagnosticPath
    }
    Write-Qwen36Json -Record $pendingGate -Path $GatePath

    Write-Host ''
    Write-Host ('PowerShell process: {0}-bit; OS: {1}-bit' -f $(if($systemBefore.Is64BitPowerShellProcess){64}else{32}),$(if($systemBefore.Is64BitOperatingSystem){64}else{32})) -ForegroundColor DarkGray
    if ($null -ne $systemBefore.FreePhysicalMemoryBytes) {
        Write-Host ('Memory before hash: {0:N2} GiB free physical / {1:N2} GiB total' -f ($systemBefore.FreePhysicalMemoryBytes/1GB),($systemBefore.TotalPhysicalMemoryBytes/1GB)) -ForegroundColor DarkGray
    } else {
        Write-Host 'Memory before hash: OS memory counters unavailable.' -ForegroundColor Yellow
    }
    if ($null -ne $systemBefore.FreeVirtualMemoryBytes) {
        Write-Host ('OS-reported free virtual memory: {0:N2} GiB' -f ($systemBefore.FreeVirtualMemoryBytes/1GB)) -ForegroundColor DarkGray
    }
    if ($null -ne $systemBefore.PowerShellPrivateBytes) {
        Write-Host ('PowerShell private memory: {0:N2} MiB' -f ($systemBefore.PowerShellPrivateBytes/1MB)) -ForegroundColor DarkGray
    }
    Write-Host ('Model integrity scan scope: {0:N2} GiB, one file only: {1}' -f ($modelInfo.Length/1GB),$ModelPath) -ForegroundColor Cyan
    Write-Host 'Hashing uses a fixed 1 MiB buffer and a live progress bar; it does not load the GGUF into RAM.' -ForegroundColor DarkGray

    if ($systemBefore.Is64BitOperatingSystem -and -not $systemBefore.Is64BitPowerShellProcess) {
        $preflightRecord.Status='Blocked'
        $preflightRecord.Phase='ProcessArchitecture'
        $preflightRecord.Failure='A 32-bit PowerShell process was detected on a 64-bit OS.'
        Set-Qwen36RecordProperty -Record $preflightRecord -Name 'CompletedAt' -Value (Get-Date).ToString('o')
        Write-Qwen36Json -Record $preflightRecord -Path $diagnosticPath
        throw ('Preflight stopped before hashing: LocalAI is running under 32-bit PowerShell on a 64-bit OS. Restart the launcher using 64-bit Windows PowerShell. Diagnostic: '+$diagnosticPath)
    }

    Write-Host 'Verifying the pinned Qwen3.6 GGUF SHA-256...' -ForegroundColor Yellow
    try {
        $hashWorkerExecution = Invoke-Qwen36HashWorker -Path $ModelPath -WorkerScriptPath $HashWorkerScriptPath -RunRoot $RunRoot -Label 'Qwen3.6 isolated model SHA-256'
        $actualModel = [string]$hashWorkerExecution.ActualSha256
        Set-Qwen36RecordProperty -Record $preflightRecord -Name 'HashWorkerProcessId' -Value $hashWorkerExecution.WorkerProcessId
        Set-Qwen36RecordProperty -Record $preflightRecord -Name 'HashWorkerResultPath' -Value $hashWorkerExecution.WorkerResultPath
        Set-Qwen36RecordProperty -Record $preflightRecord -Name 'HashSupervisorRecordPath' -Value $hashWorkerExecution.SupervisorRecordPath
        Set-Qwen36RecordProperty -Record $preflightRecord -Name 'SystemAfterHashWorker' -Value $hashWorkerExecution.SystemAfter
    } catch {
        $failureMessage = $_.Exception.Message
        $failureType = $_.Exception.GetType().FullName
        $systemAfter = $null
        try { $systemAfter = Get-Qwen36SystemSnapshot } catch { }
        $preflightRecord.Status='Failed'
        $preflightRecord.Phase='ModelSha256'
        Set-Qwen36RecordProperty -Record $preflightRecord -Name 'FailureType' -Value $failureType
        Set-Qwen36RecordProperty -Record $preflightRecord -Name 'Failure' -Value $failureMessage
        Set-Qwen36RecordProperty -Record $preflightRecord -Name 'SystemAfterFailure' -Value $systemAfter
        $preflightRecord.CompletedAt=(Get-Date).ToString('o')
        try { Write-Qwen36Json -Record $preflightRecord -Path $diagnosticPath } catch { }
        Write-Host ''
        Write-Host ('Model SHA-256 verification failed before Vulkan initialization: {0}' -f $failureMessage) -ForegroundColor Red
        Write-Host ('Diagnostic record: {0}' -f $diagnosticPath) -ForegroundColor Yellow
        throw
    }
    $preflightRecord.Status='ModelHashVerified'
    $preflightRecord.Phase='RuntimeSha256'
    Set-Qwen36RecordProperty -Record $preflightRecord -Name 'ActualModelSha256' -Value $actualModel
    Set-Qwen36RecordProperty -Record $preflightRecord -Name 'ModelHashCompletedAt' -Value (Get-Date).ToString('o')
    Write-Qwen36Json -Record $preflightRecord -Path $diagnosticPath

    if ($actualModel -ne $expectedModel) {
        $bad = [pscustomobject]@{SchemaVersion=1;Status='ModelHashMismatch';ModelPath=$ModelPath;ExpectedSha256=$expectedModel;ActualSha256=$actualModel;CheckedAt=(Get-Date).ToString('o')}
        Write-Qwen36Json -Record $bad -Path $GatePath
        throw 'Qwen3.6 model SHA-256 mismatch. No runtime check or load was started.'
    }

    try {
    $preflightRecord.FailurePhase='RuntimeSha256'
    $runtimeInfo=Get-Item -LiteralPath $exe -ErrorAction Stop
    $runtimeHashWatch=[System.Diagnostics.Stopwatch]::StartNew()
    $preflightRecord.RuntimeHashStartedAt=(Get-Date).ToString('o')
    Write-Qwen36Json -Record $preflightRecord -Path $diagnosticPath
    Write-Host ('RustingStrata executable integrity scan scope: {0:N2} MiB, one file: {1}' -f ($runtimeInfo.Length/1MB),$exe) -ForegroundColor Cyan
    Write-Host 'Verifying the pinned RustingStrata executable SHA-256...' -ForegroundColor Yellow
    $actualRuntime = Get-Qwen36Sha256 -Path $exe -ProgressActivity 'RustingStrata executable SHA-256'
    $runtimeHashWatch.Stop()
    $runtimeHashSeconds=[Math]::Max(0.001,$runtimeHashWatch.Elapsed.TotalSeconds)
    $preflightRecord.RuntimeHashCompletedAt=(Get-Date).ToString('o')
    $preflightRecord.RuntimeHashElapsedSeconds=$runtimeHashWatch.Elapsed.TotalSeconds
    $preflightRecord.RuntimeHashMiBPerSecond=($runtimeInfo.Length/1MB)/$runtimeHashSeconds
    Write-Host ('RustingStrata executable SHA-256 completed in {0}; average {1:N1} MiB/s.' -f $runtimeHashWatch.Elapsed.ToString('c'),$preflightRecord.RuntimeHashMiBPerSecond) -ForegroundColor Green
    if ($actualRuntime -ne $expectedRuntime) {
        $bad = [pscustomobject]@{SchemaVersion=1;Status='RuntimeHashMismatch';Executable=$exe;ExpectedSha256=$expectedRuntime;ActualSha256=$actualRuntime;CheckedAt=(Get-Date).ToString('o')}
        Write-Qwen36Json -Record $bad -Path $GatePath
        throw 'RustingStrata SHA-256 mismatch. No runtime check was started.'
    }
    $preflightRecord.Status='StartingVulkanCheck'
    $preflightRecord.Phase='VulkanModelCheck'
    $preflightRecord.FailurePhase='VulkanModelCheck'
    Set-Qwen36RecordProperty -Record $preflightRecord -Name 'ActualRuntimeSha256' -Value $actualRuntime
    Write-Qwen36Json -Record $preflightRecord -Path $diagnosticPath

    # check initializes Vulkan and checks model SPIR-V/shared-memory needs. It does not upload weights or infer.
    # Backend initialization enforces Vulkan 1.3, subgroup size and required compute features.
    $run = Invoke-Qwen36Cli -Executable $exe -Arguments @('check','--model',$ModelPath,'--backend','vulkan') -ModelId ([string]$Model.ModelId) -ModelPath $ModelPath -ModelHash $actualModel -RuntimeHash $actualRuntime -Label ('RustingStrata Vulkan and no-weight-upload model preflight: '+$runtimeId) -RunRoot $RunRoot -CooldownSeconds 0 -RuntimeId $runtimeId -EnvironmentVariables $runtimeEnvironment
    Set-Qwen36RecordProperty -Record $preflightRecord -Name 'RuntimeProcessId' -Value $run.Record.ProcessId
    Set-Qwen36RecordProperty -Record $preflightRecord -Name 'RuntimeProcessExitCode' -Value $run.ExitCode
    Set-Qwen36RecordProperty -Record $preflightRecord -Name 'RuntimeProcessEvidenceStatus' -Value $run.EvidenceStatus
    Set-Qwen36RecordProperty -Record $preflightRecord -Name 'RuntimeProcessEvidencePath' -Value $run.JsonPath
    Set-Qwen36RecordProperty -Record $preflightRecord -Name 'RuntimeProcessStdOutPath' -Value $run.StdOutPath
    Set-Qwen36RecordProperty -Record $preflightRecord -Name 'RuntimeProcessStdErrPath' -Value $run.StdErrPath
    Write-Qwen36Json -Record $preflightRecord -Path $diagnosticPath
    $diagnostic = [string]$run.Record.StdOut + [Environment]::NewLine + [string]$run.Record.StdErr
    $selected = ''; $detail = ''
    foreach ($line in [regex]::Split($diagnostic,'\r?\n')) {
        if ($line -match '(?i)vulkan device\s+\d+\s*:\s*(.+)$') { $selected = [string]$Matches[1] }
        if ($line -match '(?i)vulkan:\s*(.+)$') { $detail = [string]$Matches[1] }
    }
    $coherent = 'NotReported'
    if ($diagnostic -match '(?i)device-coherent memory\s+yes') { $coherent = 'Yes' }
    elseif ($diagnostic -match '(?i)device-coherent memory\s+no') { $coherent = 'No' }
    $target = ($selected -match '(?i)RX\s*6600M')
    $status = 'ReviewRequired'; $reason = 'RX 6600M and coherent-memory evidence incomplete.'
    if ($run.ExitCode -ne 0) { $status='Failed';$reason='Vulkan initialization or model shared-memory check failed.' }
    elseif ($coherent -eq 'No') { $status='Failed';$reason='AMD device reports no device-coherent memory; mixed host/GPU experts are not qualified.' }
    elseif (-not $target) { $status='ReviewRequired';$reason='Selected Vulkan device could not be confirmed as RX 6600M.' }
    elseif ($coherent -eq 'Yes' -and -not [string]::IsNullOrWhiteSpace($detail)) { $status='Passed';$reason='Vulkan backend and model preflight passed on RX 6600M; device-coherent memory reported yes.' }
    $gate = [pscustomobject]@{
        SchemaVersion=1;QualificationId=$run.Record.RunId;Status=$status;Reason=$reason
        ModelId=[string]$Model.ModelId;ModelPath=$ModelPath;ModelBytes=[Int64]$modelInfo.Length;ModelLastWriteTimeUtc=$modelInfo.LastWriteTimeUtc.ToString('o');ModelSha256=$actualModel
        RuntimeId=$runtimeId;RuntimeVersion=$runtimeVersion;Executable=$exe;RuntimeSha256=$actualRuntime;BuildManifestPath=$buildManifestPath;SourceCommit=$(if($buildManifest){[string]$buildManifest.SourceCommit}else{''});RuntimeEnvironment=$runtimeEnvironment
        Backend='Vulkan';SelectedDeviceLine=$selected;BackendDetailLine=$detail;TargetGpuMatched=$target;DeviceCoherentMemory=$coherent
        VulkanRequirement='Backend enforces Vulkan 1.3; check does not print actual version.'
        SubgroupRequirement='Backend enforces subgroup 32 or fixed64 and required compute features.'
        CheckExitCode=$run.ExitCode;CheckStdOut=[string]$run.Record.StdOut;CheckStdErr=[string]$run.Record.StdErr
        System=(Get-Qwen36SystemSnapshot);CheckedAt=(Get-Date).ToString('o')
        CheckScope='No weight upload or inference. Vulkan backend and model shared-memory preflight only.'
        Note='Technical compatibility gate only; not semantic/model-role qualification.'
    }
    $preflightRecord.Status='Completed'
    $preflightRecord.Phase='Complete'
    Set-Qwen36RecordProperty -Record $preflightRecord -Name 'GateStatus' -Value $status
    Set-Qwen36RecordProperty -Record $preflightRecord -Name 'GateReason' -Value $reason
    $preflightRecord.CompletedAt=(Get-Date).ToString('o')
    Write-Qwen36Json -Record $preflightRecord -Path $diagnosticPath
    $gate | Add-Member -NotePropertyName PreflightDiagnosticPath -NotePropertyValue $diagnosticPath
    Write-Qwen36Json -Record $gate -Path $GatePath
    Write-Host ('Qwen3.6 runtime gate: '+$status) -ForegroundColor Yellow
    Write-Host $reason
    Write-Host ('Gate record: '+$GatePath) -ForegroundColor DarkGray
    Write-Host ('Preflight phase record: '+$diagnosticPath) -ForegroundColor DarkGray
    return $gate
    } catch {
        $failureMessage=$_.Exception.Message
        $failureType=$_.Exception.GetType().FullName
        $failureStack=$_.ScriptStackTrace
        if ($null -ne $runtimeHashWatch) {
            if ($runtimeHashWatch.IsRunning) { $runtimeHashWatch.Stop() }
            $preflightRecord.RuntimeHashElapsedSeconds=$runtimeHashWatch.Elapsed.TotalSeconds
            $preflightRecord.RuntimeHashCompletedAt=(Get-Date).ToString('o')
        }
        $preflightRecord.Status='Failed'
        Set-Qwen36RecordProperty -Record $preflightRecord -Name 'FailureType' -Value $failureType
        Set-Qwen36RecordProperty -Record $preflightRecord -Name 'Failure' -Value $failureMessage
        Set-Qwen36RecordProperty -Record $preflightRecord -Name 'FailureScriptStack' -Value $failureStack
        $systemAfterFailure=$null
        try { $systemAfterFailure=Get-Qwen36SystemSnapshot } catch { }
        Set-Qwen36RecordProperty -Record $preflightRecord -Name 'SystemAfterFailure' -Value $systemAfterFailure
        $preflightRecord.CompletedAt=(Get-Date).ToString('o')
        try { Write-Qwen36Json -Record $preflightRecord -Path $diagnosticPath } catch { }
        $failedGate=[pscustomobject]@{
            SchemaVersion=1;Status='PreflightFailed';Reason=$failureMessage
            ModelId=[string]$Model.ModelId;ModelPath=$ModelPath;Executable=$exe;RuntimeId=$runtimeId
            FailureType=$failureType;Failure=$failureMessage;FailureScriptStack=$failureStack
            PreflightDiagnosticPath=$diagnosticPath;CheckedAt=(Get-Date).ToString('o')
        }
        try { Write-Qwen36Json -Record $failedGate -Path $GatePath } catch { }
        Write-Host ('RustingStrata qualification stopped during {0}: {1}' -f [string]$preflightRecord.FailurePhase,$failureMessage) -ForegroundColor Red
        Write-Host ('Preflight diagnostic: {0}' -f $diagnosticPath) -ForegroundColor Yellow
        throw
    }
}

function Test-Qwen36Gate {
    param([string]$GatePath)
    if (-not (Test-Path -LiteralPath $GatePath -PathType Leaf)) { throw 'No Qwen3.6 gate record. Run option 3 first.' }
    $gate = Get-Content -LiteralPath $GatePath -Raw -Encoding UTF8 | ConvertFrom-Json
    if ([string]$gate.Status -ne 'Passed') { throw ('Qwen3.6 gate is not passed: '+[string]$gate.Status) }
    if (-not (Test-Path -LiteralPath ([string]$gate.ModelPath) -PathType Leaf)) { throw 'Qualified model is missing.' }
    if (-not (Test-Path -LiteralPath ([string]$gate.Executable) -PathType Leaf)) { throw 'Qualified executable is missing.' }
    $file = Get-Item -LiteralPath ([string]$gate.ModelPath)
    if ([Int64]$file.Length -ne [Int64]$gate.ModelBytes -or $file.LastWriteTimeUtc.ToString('o') -ne [string]$gate.ModelLastWriteTimeUtc) { throw 'Model file changed after qualification. Re-run the matching runtime qualification.' }
    if([string]$gate.RuntimeId -ceq 'RustingStrata-1.8.9-Vulkan'){
        $actualModelSha256=Get-Qwen36Sha256 -Path ([string]$gate.ModelPath)
        if($actualModelSha256 -cne [string]$gate.ModelSha256){throw 'Qwen3.6 model SHA-256 changed after qualification. No runtime was started.'}
    }
    if ((Get-Qwen36Sha256 -Path ([string]$gate.Executable)) -cne [string]$gate.RuntimeSha256) { throw 'Runtime file SHA-256 changed after qualification. No runtime was started.' }
    if ($gate.PSObject.Properties.Name -contains 'BuildManifestPath' -and -not [string]::IsNullOrWhiteSpace([string]$gate.BuildManifestPath)) {
        if (-not (Test-Path -LiteralPath ([string]$gate.BuildManifestPath) -PathType Leaf)) { throw 'Experimental build manifest disappeared after qualification.' }
        $manifest = Get-Content -LiteralPath ([string]$gate.BuildManifestPath) -Raw -Encoding UTF8 | ConvertFrom-Json
        if ([string]$manifest.SourceCommit -ne [string]$gate.SourceCommit -or [string]$manifest.ExecutableSha256 -ne [string]$gate.RuntimeSha256) { throw 'Experimental source/build identity changed after qualification. Re-run option 11.' }
    }
    return $gate
}
function Get-Qwen36Ownership {
    param($State)
    $id = [int]$State.ProcessId
    if ($id -le 0) { return [pscustomobject]@{Exists=$false;Owned=$false;Reason='No PID recorded'} }
    $cim = $null
    try { $cim = Get-CimInstance Win32_Process -Filter ('ProcessId = '+$id) -ErrorAction Stop } catch { }
    if ($null -eq $cim) { return [pscustomobject]@{Exists=$false;Owned=$false;Reason='PID absent'} }
    $actualExe = [string]$cim.ExecutablePath
    $expectedExe = [System.IO.Path]::GetFullPath([string]$State.Executable)
    if ([string]::IsNullOrWhiteSpace($actualExe) -or -not [string]::Equals([System.IO.Path]::GetFullPath($actualExe),$expectedExe,[System.StringComparison]::OrdinalIgnoreCase)) { return [pscustomobject]@{Exists=$true;Owned=$false;Reason='Executable mismatch'} }
    $cmd = [string]$cim.CommandLine
    if ($cmd.IndexOf([string]$State.ModelPath,[System.StringComparison]::OrdinalIgnoreCase) -lt 0 -or $cmd.IndexOf('127.0.0.1:8081',[System.StringComparison]::OrdinalIgnoreCase) -lt 0) { return [pscustomobject]@{Exists=$true;Owned=$false;Reason='Model path/port mismatch'} }
    try {
        $p = Get-Process -Id $id -ErrorAction Stop
        $actualStart = $p.StartTime.ToUniversalTime()
        $expectedStart = [DateTime]::Parse([string]$State.ProcessStartTimeUtc).ToUniversalTime()
        if ([Math]::Abs(($actualStart-$expectedStart).TotalSeconds) -gt 2) { return [pscustomobject]@{Exists=$true;Owned=$false;Reason='Process start time mismatch'} }
    } catch { return [pscustomobject]@{Exists=$true;Owned=$false;Reason='Could not verify process start time'} }
    return [pscustomobject]@{Exists=$true;Owned=$true;Reason='PID/executable/model/port/start time match'}
}
function Get-Qwen36Status {
    param([string]$StatePath)
    if (-not (Test-Path -LiteralPath $StatePath -PathType Leaf)) { return [pscustomobject]@{Status='Stopped';Message='No LocalAI-owned server state.'} }
    $state = Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8 | ConvertFrom-Json
    $owner = Get-Qwen36Ownership -State $state
    if (-not $owner.Exists) { return [pscustomobject]@{Status='ExitedUnknownCause';Message='Recorded PID is absent; exit cause is unknown. State/logs preserved.'} }
    if (-not $owner.Owned) { return [pscustomobject]@{Status='PIDIdentityMismatch';Message=$owner.Reason+'; do not stop this PID.'} }
    try {
        $health = Invoke-RestMethod -Uri ([string]$state.ApiBaseUri+'/health') -Method Get -TimeoutSec 4
        return [pscustomobject]@{Status=[string]$state.Status;Message=('Owned process; health='+[string]$health.status+'; waiting='+[string]$health.waiting)}
    } catch { return [pscustomobject]@{Status=[string]$state.Status;Message='Owned PID exists but health endpoint unavailable.'} }
}
function Archive-Qwen36StaleState {
    param([string]$StatePath)
    if (-not (Test-Path -LiteralPath $StatePath -PathType Leaf)) { return }
    $old = Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8 | ConvertFrom-Json
    $owner = Get-Qwen36Ownership -State $old
    if ($owner.Exists) { throw ('Will not archive a state with a live/ambiguous PID: '+$owner.Reason) }
    $archive = $StatePath+'.exited-'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.json'
    Move-Item -LiteralPath $StatePath -Destination $archive
    Write-Host ('Exited/crashed state preserved: '+$archive) -ForegroundColor Yellow
}

function Get-Qwen36OptionalPropertyValue {
    param(
        $InputObject,
        [Parameter(Mandatory=$true)][string]$Name,
        $DefaultValue = $null
    )
    if ($null -eq $InputObject) { return $DefaultValue }
    try {
        $property = $InputObject.PSObject.Properties[$Name]
        if ($null -ne $property) { return $property.Value }
    } catch { }
    if ($InputObject -is [System.Collections.IDictionary]) {
        try {
            if ($InputObject.Contains($Name)) { return $InputObject[$Name] }
        } catch {
            try { return $InputObject[$Name] } catch { }
        }
    }
    return $DefaultValue
}

function Test-Qwen36SmokeResponse {
    param(
        $Response,
        [string]$ExpectedVisibleContent,
        [string]$RequestFailure = ''
    )
    $choicesValue = Get-Qwen36OptionalPropertyValue -InputObject $Response -Name 'choices'
    $choices = @($choicesValue | Select-Object -First 1)
    $message = $null
    $finishReason = ''
    $visibleContent = ''
    $reasoningLength = 0

    if ($choices.Count -eq 1 -and $null -ne $choices[0]) {
        $message = Get-Qwen36OptionalPropertyValue -InputObject $choices[0] -Name 'message'
        $finishReason = [string](Get-Qwen36OptionalPropertyValue -InputObject $choices[0] -Name 'finish_reason' -DefaultValue '')
        if ($null -ne $message) {
            $visibleValue = Get-Qwen36OptionalPropertyValue -InputObject $message -Name 'content' -DefaultValue ''
            if ($null -ne $visibleValue) { $visibleContent = [string]$visibleValue }
            $reasoningValue = Get-Qwen36OptionalPropertyValue -InputObject $message -Name 'reasoning_content' -DefaultValue ''
            if ($null -ne $reasoningValue) { $reasoningLength = ([string]$reasoningValue).Length }
        }
    }

    $passed = $false
    $failureReason = ''
    if (-not [string]::IsNullOrWhiteSpace($RequestFailure)) {
        $failureReason = 'Request failed: ' + $RequestFailure
    } elseif ($null -eq $message) {
        $failureReason = 'No assistant message was returned.'
    } elseif ($finishReason -ne 'stop') {
        $failureReason = ('Incomplete/abnormal finish_reason: ' + $finishReason)
    } elseif ($visibleContent.Trim() -cne $ExpectedVisibleContent) {
        $failureReason = ('Visible content mismatch. Expected exact marker; received ' + $visibleContent.Length + ' characters.')
    } else {
        $passed = $true
    }

    return [pscustomobject]@{
        Passed = [bool]$passed
        Failure = $failureReason
        FinishReason = $finishReason
        VisibleContent = $visibleContent
        VisibleContentLength = $visibleContent.Length
        ReasoningContentLength = $reasoningLength
        Response = $Response
    }
}


function Test-Qwen36QualifiedSmokeRecord {
    param([string]$SmokeRecordPath,$Gate,[string]$ExpectedApiModelId,[switch]$WaiveHistoricalEnvironmentMatch)
    $errors=New-Object System.Collections.ArrayList
    if(-not(Test-Path -LiteralPath $SmokeRecordPath -PathType Leaf)){
        [void]$errors.Add('QualifiedSmokeRecordMissing')
        return [pscustomobject]@{Passed=$false;Errors=@($errors.ToArray());Record=$null}
    }
    try{$smoke=Get-Content -LiteralPath $SmokeRecordPath -Raw -Encoding UTF8|ConvertFrom-Json}
    catch{
        [void]$errors.Add('QualifiedSmokeRecordUnreadable')
        return [pscustomobject]@{Passed=$false;Errors=@($errors.ToArray());Record=$null}
    }
    if([string]$smoke.SmokeStatus -cne 'Passed' -or [int]$smoke.RepetitionCount -ne 3){[void]$errors.Add('SmokeStatusOrRepetitionCountMismatch')}
    if([string]$smoke.ModelId -cne [string]$Gate.ModelId -or [string]$smoke.ModelSha256 -cne [string]$Gate.ModelSha256){[void]$errors.Add('SmokeModelIdentityMismatch')}
    if([string]$smoke.RuntimeId -cne [string]$Gate.RuntimeId -or [string]$smoke.RuntimeSha256 -cne [string]$Gate.RuntimeSha256){[void]$errors.Add('SmokeRuntimeIdentityMismatch')}
    if([string]$smoke.ApiModelId -cne $ExpectedApiModelId){[void]$errors.Add('SmokeApiModelIdentityMismatch')}
    if([string]$smoke.ApiBaseUri -cne 'http://127.0.0.1:8081' -or [string]::IsNullOrWhiteSpace([string]$smoke.RunId)){[void]$errors.Add('SmokeRunOrApiEndpointMissing')}
    if([string]$smoke.ExpectedVisibleContent -cne 'QWEN36_RUNTIME_OK'){[void]$errors.Add('SmokeExpectedMarkerMismatch')}
    $request=Get-Qwen36OptionalPropertyValue -InputObject $smoke -Name 'Request'
    $messages=@(Get-Qwen36OptionalPropertyValue -InputObject $request -Name 'messages' -Default @())
    if([string](Get-Qwen36OptionalPropertyValue -InputObject $request -Name 'model' -Default '') -cne $ExpectedApiModelId -or
       [int](Get-Qwen36OptionalPropertyValue -InputObject $request -Name 'max_tokens' -Default 0) -ne 96 -or
       (Get-Qwen36OptionalPropertyValue -InputObject $request -Name 'stream' -Default $true) -ne $false -or
       (Get-Qwen36OptionalPropertyValue -InputObject $request -Name 'enable_thinking' -Default $true) -ne $false -or
       [string](Get-Qwen36OptionalPropertyValue -InputObject $request -Name 'reasoning_effort' -Default '') -cne 'off' -or
       [double](Get-Qwen36OptionalPropertyValue -InputObject $request -Name 'temperature' -Default -1) -ne 0 -or
       $messages.Count -ne 1 -or
       [string](Get-Qwen36OptionalPropertyValue -InputObject $messages[0] -Name 'role' -Default '') -cne 'user' -or
       [string](Get-Qwen36OptionalPropertyValue -InputObject $messages[0] -Name 'content' -Default '') -cne 'Reply with exactly the text QWEN36_RUNTIME_OK.'){
        [void]$errors.Add('SmokeRequestContractMismatch')
    }
    $repetitions=@($smoke.Repetitions)
    if($repetitions.Count -ne 3){[void]$errors.Add('SmokeRepetitionsArrayCountMismatch')}
    foreach($repetition in $repetitions){
        $response=Get-Qwen36OptionalPropertyValue -InputObject $repetition -Name 'Response'
        $choices=@(Get-Qwen36OptionalPropertyValue -InputObject $response -Name 'choices' -Default @())
        $choice=$null;if($choices.Count -eq 1){$choice=$choices[0]}
        $responseMessage=Get-Qwen36OptionalPropertyValue -InputObject $choice -Name 'message'
        $rawVisible=[string](Get-Qwen36OptionalPropertyValue -InputObject $responseMessage -Name 'content' -Default '')
        $rawFinish=[string](Get-Qwen36OptionalPropertyValue -InputObject $choice -Name 'finish_reason' -Default '')
        if($repetition.Passed -ne $true -or [string]$repetition.FinishReason -cne 'stop' -or [string]$repetition.VisibleContent -cne 'QWEN36_RUNTIME_OK' -or
           $choices.Count -ne 1 -or $rawFinish -cne 'stop' -or $rawVisible -cne 'QWEN36_RUNTIME_OK'){
            [void]$errors.Add(('SmokeRepetitionFailed: '+[string]$repetition.Repetition))
        }
    }
    $currentSystem=Get-Qwen36SystemSnapshot
    if($WaiveHistoricalEnvironmentMatch){
        if([string]$smoke.RunId -cne (Get-Qwen36AcceptedTechnicalSmokeRunId)){[void]$errors.Add('HistoricalEnvironmentWaiverNotAuthorizedForSmokeRunId')}
        foreach($field in @('ComputerName','OsCaption','OsVersion','PowerShellVersion')){if([string]::IsNullOrWhiteSpace([string]$currentSystem.$field)){[void]$errors.Add(('CurrentEnvironmentSnapshotIncomplete: '+$field))}}
        if(@($currentSystem.GpuNames).Count -lt 1 -or @($currentSystem.GpuDriverVersions).Count -lt 1){[void]$errors.Add('CurrentEnvironmentGpuSnapshotIncomplete')}
    }else{
        foreach($field in @('ComputerName','OsCaption','OsVersion','GpuNames','GpuDriverVersions','Is64BitOperatingSystem','Is64BitPowerShellProcess','PowerShellVersion')){
            $expected=$null
            if($null -ne $smoke.System){$expected=$smoke.System.$field}
            if((ConvertTo-Json -InputObject $currentSystem.$field -Depth 12 -Compress) -cne (ConvertTo-Json -InputObject $expected -Depth 12 -Compress)){[void]$errors.Add(('TechnicalSmokeEnvironmentChanged: '+$field))}
        }
    }
    return [pscustomobject]@{Passed=($errors.Count -eq 0);Errors=@($errors.ToArray());Record=$smoke;CurrentSystem=$currentSystem;HistoricalEnvironmentComparisonWaived=[bool]$WaiveHistoricalEnvironmentMatch}
}

function Start-Qwen36Server {
    param([string]$GatePath,[string]$StatePath,[string]$RunRoot,[int]$ContextTokens=4096,[string]$QualifiedSmokeRecordPath='',[switch]$WaiveHistoricalEnvironmentMatch)
    $gate = Test-Qwen36Gate -GatePath $GatePath
    if($ContextTokens -lt 1024 -or $ContextTokens -gt 4096){throw 'Qwen3.6 semantic context must be within the locally validated 1024..4096 range. A larger context requires a separate technical qualification.'}
    if([string]$gate.RuntimeId -ceq 'RustingStrata-1.8.9-Vulkan'){
        if(-not $WaiveHistoricalEnvironmentMatch -or [string]::IsNullOrWhiteSpace($QualifiedSmokeRecordPath)){throw 'RustingStrata 1.8.9 requires the accepted reused smoke record. New inference fallback is disabled for this target.'}
        if([System.IO.Path]::GetFileName($QualifiedSmokeRecordPath) -cne ((Get-Qwen36AcceptedTechnicalSmokeRunId)+'.api-smoke.json')){throw 'RustingStrata 1.8.9 received a smoke file other than the accepted RunId.'}
    }elseif($WaiveHistoricalEnvironmentMatch){throw 'Historical environment comparison waiver is valid only for RustingStrata 1.8.9.'}
    if (Test-Path -LiteralPath $StatePath -PathType Leaf) {
        $old = Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8 | ConvertFrom-Json
        $owner = Get-Qwen36Ownership -State $old
        if ($owner.Exists) { throw ('Qwen3.6 state has a live/ambiguous PID: '+$owner.Reason) }
        Archive-Qwen36StaleState -StatePath $StatePath
    }
    $portListeners = @(Get-Qwen36PortListenerInfo -Port 8081)
    if ($portListeners.Count -gt 0) {
        $listenerSummary = Format-Qwen36PortListenerInfo -Listeners $portListeners
        throw ('Port 8081 is occupied by {0}. No process was stopped.' -f $listenerSummary)
    }

    $folder = Join-Path $RunRoot (Get-Date -Format 'yyyy-MM-dd')
    if (-not (Test-Path -LiteralPath $folder -PathType Container)) { New-Item -ItemType Directory -Path $folder -Force | Out-Null }
    $id = (Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
    $stdout = Join-Path $folder ($id+'.server.stdout.log')
    $stderr = Join-Path $folder ($id+'.server.stderr.log')
    $serverArgs = @('serve','--model',[string]$gate.ModelPath,'--gpu','--backend','vulkan','--ctx',[string]$ContextTokens,'--threads','4','--addr','127.0.0.1:8081')
    $line = (@($serverArgs | ForEach-Object { ConvertTo-Qwen36Argument ([string]$_) }) -join ' ')
    $state = [pscustomobject]@{SchemaVersion=1;RunId=$id;Status='LaunchRequested';ModelId=[string]$gate.ModelId;ModelPath=[string]$gate.ModelPath;ModelSha256=[string]$gate.ModelSha256;RuntimeId=[string]$gate.RuntimeId;RuntimeEnvironment=$gate.RuntimeEnvironment;ServerArguments=@($serverArgs);RendererMode='GGUF_DEFAULT_TEMPLATE';JinjaEnabled=$false;ChatTemplateOverride='';Executable=[string]$gate.Executable;RuntimeSha256=[string]$gate.RuntimeSha256;ApiBaseUri='http://127.0.0.1:8081';Port=8081;ContextTokens=[int]$ContextTokens;ProcessId=0;ProcessStartTimeUtc='';StdOutPath=$stdout;StdErrPath=$stderr;RequestedAt=(Get-Date).ToString('o');ResourceSamples=@();Failure='';ApiModelId='';SmokeStatus='NotRun';SmokeRepetitions=0;SmokeRecordPath='';SmokeEvidenceReused=$false;SmokeEvidenceRunId='';LastHealthStatus='NotChecked';StoppedAt='';StopPhase='NotStarted';StopFailurePhase='';StopFailure='';UnloadStatus='NotAttempted';UnloadResponse=$null;ProcessStopMethod='';StopUpdatedAt='';StopMessage=''}
    Set-Qwen36RecordProperty -Record $state -Name 'System' -Value (Get-Qwen36SystemSnapshot)
    Set-Qwen36RecordProperty -Record $state -Name 'LiveApiProps' -Value $null
    Set-Qwen36RecordProperty -Record $state -Name 'ApiContextTokens' -Value 0
    Set-Qwen36RecordProperty -Record $state -Name 'ApiSlots' -Value 0
    Set-Qwen36RecordProperty -Record $state -Name 'RuntimeBuildInfo' -Value $null
    Set-Qwen36RecordProperty -Record $state -Name 'ProcessGoneVerified' -Value $false
    Set-Qwen36RecordProperty -Record $state -Name 'PortFreeVerified' -Value $false
    Set-Qwen36RecordProperty -Record $state -Name 'HistoricalEnvironmentComparisonWaived' -Value $false
    Write-Qwen36Json -Record $state -Path $StatePath
    $runtimeEnvironment = @{}
    if ($gate.PSObject.Properties.Name -contains 'RuntimeEnvironment' -and $null -ne $gate.RuntimeEnvironment) {
        foreach ($property in $gate.RuntimeEnvironment.PSObject.Properties) { $runtimeEnvironment[$property.Name] = [string]$property.Value }
    }
    $environmentNames = @('STRATA_VERBOSE','STRATA_NO_UPDATE_CHECK') + @($runtimeEnvironment.Keys)
    $oldEnvironment = @{}
    foreach ($name in @($environmentNames | Select-Object -Unique)) { $oldEnvironment[$name] = [Environment]::GetEnvironmentVariable([string]$name,[EnvironmentVariableTarget]::Process) }
    try {
        [Environment]::SetEnvironmentVariable('STRATA_VERBOSE','1',[EnvironmentVariableTarget]::Process)
        [Environment]::SetEnvironmentVariable('STRATA_NO_UPDATE_CHECK','1',[EnvironmentVariableTarget]::Process)
        foreach ($key in $runtimeEnvironment.Keys) { [Environment]::SetEnvironmentVariable([string]$key,[string]$runtimeEnvironment[$key],[EnvironmentVariableTarget]::Process) }
        $process = Start-Process -FilePath ([string]$gate.Executable) -ArgumentList $line -WorkingDirectory (Split-Path -Parent ([string]$gate.Executable)) -PassThru -RedirectStandardOutput $stdout -RedirectStandardError $stderr
    } catch {
        $state.Status='LaunchFailed';$state.Failure=$_.Exception.Message;Write-Qwen36Json -Record $state -Path $StatePath;throw
    } finally {
        foreach ($name in @($oldEnvironment.Keys)) { [Environment]::SetEnvironmentVariable([string]$name,$oldEnvironment[$name],[EnvironmentVariableTarget]::Process) }
    }
    try { $process.PriorityClass=[System.Diagnostics.ProcessPriorityClass]::BelowNormal } catch { Write-Host 'Could not lower process priority; CPU threads remain capped at four.' -ForegroundColor Yellow }
    Start-Sleep -Seconds 2
    $process.Refresh()
    if ($process.HasExited) { $state.Status='ExitedDuringStartup';$state.Failure='Exit code '+$process.ExitCode;Write-Qwen36Json -Record $state -Path $StatePath;throw $state.Failure }
    $state.ProcessId=[int]$process.Id
    $state.ProcessStartTimeUtc=$process.StartTime.ToUniversalTime().ToString('o')
    $state.Status='Loading'
    Write-Qwen36Json -Record $state -Path $StatePath

    Write-Host 'Loading Qwen3.6; sampling process and host memory while watching /health.' -ForegroundColor Cyan
    Write-Host 'No automatic restart or process termination on timeout.' -ForegroundColor Yellow
    $deadline=(Get-Date).AddMinutes(10);$lastSample=(Get-Date).AddSeconds(-10);$nextNotice=(Get-Date).AddSeconds(30)
    $samples=New-Object System.Collections.ArrayList;$health=$null
    while ((Get-Date) -lt $deadline) {
        $process.Refresh()
        if ($process.HasExited) { break }
        try {
            $health=Invoke-RestMethod -Uri 'http://127.0.0.1:8081/health' -Method Get -TimeoutSec 4
            $state.LastHealthStatus=[string]$health.status
            if ([string]$health.status -eq 'ok') { break }
        } catch { $state.LastHealthStatus='LoadingOrUnavailable' }
        if (((Get-Date)-$lastSample).TotalSeconds -ge 10) {
            try {
                $os=Get-CimInstance Win32_OperatingSystem;$process.Refresh()
                [void]$samples.Add([pscustomobject]@{At=(Get-Date).ToString('o');WorkingSetBytes=[Int64]$process.WorkingSet64;PrivateBytes=[Int64]$process.PrivateMemorySize64;PeakWorkingSetBytes=[Int64]$process.PeakWorkingSet64;FreePhysicalMemoryBytes=([Int64]$os.FreePhysicalMemory*1KB)})
            } catch { }
            $lastSample=Get-Date
        }
        if ((Get-Date) -ge $nextNotice) { Write-Host ('Still loading. PID '+$state.ProcessId+'; health='+$state.LastHealthStatus) -ForegroundColor DarkYellow;$nextNotice=(Get-Date).AddSeconds(30) }
        Start-Sleep -Seconds 5
    }
    $state.ResourceSamples=@($samples.ToArray())
    $process.Refresh()
    if ($process.HasExited) { $state.Status='ExitedDuringLoad';$state.Failure='Exit code '+$process.ExitCode;Write-Qwen36Json -Record $state -Path $StatePath;throw ($state.Failure+'. Logs preserved.') }
    if ($null -eq $health -or [string]$health.status -ne 'ok') { $state.Status='HealthTimeout';$state.Failure='No healthy response within ten minutes. Process state/logs preserved.';Write-Qwen36Json -Record $state -Path $StatePath;throw $state.Failure }

    $modelList=Invoke-RestMethod -Uri 'http://127.0.0.1:8081/v1/models' -Method Get -TimeoutSec 15
    $models=@($modelList.data)
    if ($models.Count -lt 1 -or [string]::IsNullOrWhiteSpace([string]$models[0].id)) { $state.Status='ModelIdentityUnavailable';$state.Failure='/v1/models has no model ID';Write-Qwen36Json -Record $state -Path $StatePath;throw $state.Failure }
    $apiModel=[string]$models[0].id
    if($models.Count -ne 1 -or $apiModel -cne [string]$gate.ModelId){$state.Status='ModelIdentityMismatch';$state.ApiModelId=$apiModel;$state.Failure=('Expected exactly one /v1/models ID equal to '+[string]$gate.ModelId+'; received count='+$models.Count+'; first ID='+$apiModel);Write-Qwen36Json -Record $state -Path $StatePath;throw $state.Failure}

    $props=Invoke-RestMethod -Uri 'http://127.0.0.1:8081/props' -Method Get -TimeoutSec 20
    $propsSettings=Get-Qwen36OptionalPropertyValue -InputObject $props -Name 'default_generation_settings'
    $propsContextValue=Get-Qwen36OptionalPropertyValue -InputObject $propsSettings -Name 'n_ctx'
    $propsContext=0;if($null -ne $propsContextValue){try{$propsContext=[int]$propsContextValue}catch{$propsContext=0}}
    $propsSlotsValue=Get-Qwen36OptionalPropertyValue -InputObject $props -Name 'total_slots'
    $propsSlots=0;if($null -ne $propsSlotsValue){try{$propsSlots=[int]$propsSlotsValue}catch{$propsSlots=0}}
    $buildInfo=Get-Qwen36OptionalPropertyValue -InputObject $props -Name 'build_info'
    $buildInfoText=ConvertTo-Json -InputObject $buildInfo -Depth 20 -Compress
    $propsErrors=New-Object System.Collections.ArrayList
    if($propsContext -ne $ContextTokens){[void]$propsErrors.Add(('Applied context mismatch: expected '+$ContextTokens+'; actual '+$propsContext))}
    if($null -eq $propsSlotsValue -or $propsSlots -ne 1){[void]$propsErrors.Add(('Expected exactly one API slot; actual '+$propsSlots))}
    if($null -eq $buildInfo -or [string]::IsNullOrWhiteSpace([string]$buildInfoText)){[void]$propsErrors.Add('/props build_info is missing')}
    if([string]$gate.RuntimeId -ceq 'RustingStrata-1.8.9-Vulkan' -and $buildInfoText -notmatch '(?<!\d)1\.8\.9(?!\d)'){[void]$propsErrors.Add('/props build_info does not identify RustingStrata 1.8.9')}
    Set-Qwen36RecordProperty -Record $state -Name 'ApiContextTokens' -Value $propsContext
    Set-Qwen36RecordProperty -Record $state -Name 'ApiSlots' -Value $propsSlots
    Set-Qwen36RecordProperty -Record $state -Name 'RuntimeBuildInfo' -Value $buildInfo
    Set-Qwen36RecordProperty -Record $state -Name 'LiveApiProps' -Value $props
    Set-Qwen36RecordProperty -Record $state -Name 'System' -Value (Get-Qwen36SystemSnapshot)
    if($propsErrors.Count -gt 0){$state.Status='RuntimePropsIdentityMismatch';$state.Failure=(@($propsErrors.ToArray()) -join '; ');Write-Qwen36Json -Record $state -Path $StatePath;throw $state.Failure}

    if(-not [string]::IsNullOrWhiteSpace($QualifiedSmokeRecordPath)){
        if($WaiveHistoricalEnvironmentMatch){$qualifiedSmoke=Test-Qwen36QualifiedSmokeRecord -SmokeRecordPath $QualifiedSmokeRecordPath -Gate $gate -ExpectedApiModelId $apiModel -WaiveHistoricalEnvironmentMatch}
        else{$qualifiedSmoke=Test-Qwen36QualifiedSmokeRecord -SmokeRecordPath $QualifiedSmokeRecordPath -Gate $gate -ExpectedApiModelId $apiModel}
        if(-not $qualifiedSmoke.Passed){
            $state.Status='SmokeEvidenceInvalid'
            $state.SmokeStatus='Failed'
            $state.Failure='Previously passed technical smoke could not be reused: '+(@($qualifiedSmoke.Errors)-join '; ')
            Write-Qwen36Json -Record $state -Path $StatePath
            throw $state.Failure
        }
        $state.Status='Running'
        $state.ApiModelId=$apiModel
        $state.SmokeStatus='Passed'
        $state.SmokeRepetitions=3
        $state.SmokeRecordPath=$QualifiedSmokeRecordPath
        $state.SmokeEvidenceReused=$true
        $state.SmokeEvidenceRunId=[string]$qualifiedSmoke.Record.RunId
        $state.HistoricalEnvironmentComparisonWaived=[bool]$WaiveHistoricalEnvironmentMatch
        Set-Qwen36RecordProperty -Record $state -Name 'System' -Value $qualifiedSmoke.CurrentSystem
        $state.LastHealthStatus='ok'
        Write-Qwen36Json -Record $state -Path $StatePath
        Write-Host ('Reused prior three-repetition Qwen3.6 technical smoke evidence: '+[string]$qualifiedSmoke.Record.RunId) -ForegroundColor Green
        Write-Host 'No additional technical smoke generation requests were sent.'
        return $state
    }
    $expectedSmokeText='QWEN36_RUNTIME_OK'
    # Fallback is retained for explicit technical qualification only. The semantic pilot
    # controller always supplies a previously verified smoke record and never enters this block.
    # This is a transport + visible-completion check, not a model-quality benchmark.
    $request=[pscustomobject]@{
        model=$apiModel
        messages=@([pscustomobject]@{role='user';content=('Reply with exactly the text '+$expectedSmokeText+'.')})
        max_tokens=96
        stream=$false
        enable_thinking=$false
        reasoning_effort='off'
        temperature=0
    }
    $smokes=New-Object System.Collections.ArrayList
    $smokePath=Join-Path $folder ($id+'.api-smoke.json')
    $smokeRecord=[pscustomobject]@{
        SchemaVersion=2
        RunId=$id
        ModelId=[string]$gate.ModelId
        ModelPath=[string]$gate.ModelPath
        ModelSha256=[string]$gate.ModelSha256
        RuntimeId=[string]$gate.RuntimeId
        RuntimeEnvironment=$gate.RuntimeEnvironment
        RuntimeSha256=[string]$gate.RuntimeSha256
        ApiBaseUri='http://127.0.0.1:8081'
        ApiModelId=$apiModel
        Request=$request
        ExpectedVisibleContent=$expectedSmokeText
        SmokeStatus='InProgress'
        Repetitions=@()
        RepetitionCount=0
        SemanticScore='NotScored'
        System=(Get-Qwen36SystemSnapshot)
        Note='Technical API smoke only. Each repetition must end normally and return the exact visible assistant content. Thinking is disabled only for this transport/completion probe; role quality is not scored.'
    }
    $state.Status='Running'
    $state.SmokeStatus='InProgress'
    $state.SmokeRepetitions=0
    $state.SmokeRecordPath=$smokePath
    Write-Qwen36Json -Record $smokeRecord -Path $smokePath
    Write-Qwen36Json -Record $state -Path $StatePath

    for ($i=1;$i -le 3;$i++) {
        $response=$null
        $attemptFailure=''
        try {
            $response=Invoke-RestMethod -Uri 'http://127.0.0.1:8081/v1/chat/completions' -Method Post -ContentType 'application/json' -Body ($request|ConvertTo-Json -Depth 10) -TimeoutSec 300
        } catch {
            $attemptFailure=$_.Exception.Message
        }

        $smokeCheck=Test-Qwen36SmokeResponse -Response $response -ExpectedVisibleContent $expectedSmokeText -RequestFailure $attemptFailure
        $passed=[bool]$smokeCheck.Passed

        [void]$smokes.Add([pscustomobject]@{
            Repetition=$i
            Passed=$passed
            FinishReason=[string]$smokeCheck.FinishReason
            VisibleContent=[string]$smokeCheck.VisibleContent
            VisibleContentLength=[int]$smokeCheck.VisibleContentLength
            ReasoningContentLength=[int]$smokeCheck.ReasoningContentLength
            Failure=[string]$smokeCheck.Failure
            Response=$response
            RecordedAt=(Get-Date).ToString('o')
        })
        $smokeRecord.Repetitions=@($smokes.ToArray())
        $smokeRecord.RepetitionCount=$smokes.Count
        $smokeRecord.SmokeStatus=$(if($passed -and $smokes.Count -eq 3){'Passed'}elseif($passed){'InProgress'}else{'Failed'})
        $smokeRecord.System=Get-Qwen36SystemSnapshot
        Write-Qwen36Json -Record $smokeRecord -Path $smokePath

        if (-not $passed) {
            $state.Status='SmokeFailed'
            $state.SmokeStatus='Failed'
            $state.SmokeRepetitions=($i-1)
            $state.SmokeRecordPath=$smokePath
            $state.Failure=('API smoke repetition {0}/3 failed: {1}' -f $i,$failureReason)
            Write-Qwen36Json -Record $state -Path $StatePath
            throw $state.Failure
        }

        $state.SmokeRepetitions=$i
        Write-Qwen36Json -Record $state -Path $StatePath
        Write-Host ('Qwen3.6 visible API completion '+$i+'/3 passed.') -ForegroundColor Green
    }

    $state.Status='Running'
    $state.ApiModelId=$apiModel
    $state.SmokeStatus='Passed'
    $state.SmokeRepetitions=3
    $state.SmokeRecordPath=$smokePath
    $state.LastHealthStatus='ok'
    Write-Qwen36Json -Record $state -Path $StatePath
    Write-Host 'Qwen3.6 healthy at http://127.0.0.1:8081. Model identity and three exact visible API completions passed; semantic role quality remains unscored.' -ForegroundColor Green
    Write-Host ('PID: '+$state.ProcessId+'; model API ID: '+$apiModel+'; smoke evidence: '+$smokePath)
    return $state
}
function Set-Qwen36StopPhase {
    param($State,[string]$StatePath,[string]$Phase,[string]$Message = '')
    $State.StopPhase = $Phase
    $State.StopUpdatedAt = (Get-Date).ToString('o')
    if (-not [string]::IsNullOrWhiteSpace($Message)) { $State.StopMessage = $Message }
    Write-Qwen36Json -Record $State -Path $StatePath
    if ([string]::IsNullOrWhiteSpace($Message)) {
        Write-Host ('Server stop phase: {0}' -f $Phase) -ForegroundColor Cyan
    } else {
        Write-Host ('Server stop phase: {0} | {1}' -f $Phase,$Message) -ForegroundColor Cyan
    }
}

function Invoke-Qwen36ApiUnload {
    param([string]$ApiBaseUri,[int]$TimeoutSeconds = 300)

    # RustingStrata v1.8.8 returns the authoritative unloaded=true acknowledgement
    # from POST /api/unload. After explicit unload, /health reports 503 "no model";
    # "unloaded=true" on /health is the separate auto-unload state. Do not poll for it.
    $health = Invoke-RestMethod -Uri ($ApiBaseUri+'/health') -Method Get -TimeoutSec 5
    if ($null -eq $health -or $null -eq $health.PSObject.Properties['status'] -or [string]$health.status -ne 'ok') {
        throw 'Pre-unload health check did not report status=ok. The model was not unloaded.'
    }
    if ($null -eq $health.PSObject.Properties['waiting']) {
        throw 'Pre-unload health response did not include the waiting count. The model was not unloaded.'
    }
    $waiting = [int]$health.waiting
    if ($waiting -ne 0) {
        throw ('Server reports {0} active or queued API request(s). No unload or process stop was attempted.' -f $waiting)
    }

    Write-Host 'API unload request sent; waiting for RustingStrata to finish the unload response.' -ForegroundColor DarkYellow
    $unload = Invoke-RestMethod -Uri ($ApiBaseUri+'/api/unload') -Method Post -ContentType 'application/json' -Body '{}' -TimeoutSec $TimeoutSeconds
    if ($null -eq $unload -or
        $null -eq $unload.PSObject.Properties['status'] -or
        $null -eq $unload.PSObject.Properties['success'] -or
        $null -eq $unload.PSObject.Properties['unloaded'] -or
        [string]$unload.status -ne 'ok' -or
        -not [bool]$unload.success -or
        -not [bool]$unload.unloaded) {
        throw 'POST /api/unload did not return status=ok, success=true and unloaded=true. The server process was left running.'
    }

    return [pscustomobject]@{
        HealthStatus=[string]$health.status
        Waiting=$waiting
        UnloadStatus=[string]$unload.status
        Success=[bool]$unload.success
        Unloaded=[bool]$unload.unloaded
        Model=$(if($null -ne $unload.PSObject.Properties['model']){$unload.model}else{$null})
        ApiResponse=$unload
        ConfirmedAt=(Get-Date).ToString('o')
    }
}

function Stop-Qwen36Server {
    param([string]$StatePath)
    if (-not (Test-Path -LiteralPath $StatePath -PathType Leaf)) {
        Write-Host 'No Qwen3.6 server state found.'
        return
    }

    $state = $null
    $phase = 'ReadState'
    try {
        $state = Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8 | ConvertFrom-Json
        $state = Initialize-Qwen36ServerState -State $state
        $state.StopFailure = ''
        $state.StopFailurePhase = ''
        $state.UnloadResponse = $null
        $state.UnloadStatus = 'NotAttempted'
        Set-Qwen36StopPhase -State $state -StatePath $StatePath -Phase $phase -Message 'State loaded and normalized.'

        $phase = 'InitialOwnershipCheck'
        Set-Qwen36StopPhase -State $state -StatePath $StatePath -Phase $phase
        $owner = Get-Qwen36Ownership -State $state
        if (-not $owner.Exists) {
            $state.Status = 'ExitedUnknownCause'
            $state.StopMessage = 'Recorded process is absent. Exit cause cannot be established from the saved PID alone.'
            $state.StopPhase = 'ProcessAlreadyExited'
            $state.StopUpdatedAt = (Get-Date).ToString('o')
            $archive = $StatePath+'.exited-unknown-'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.json'
            Write-Qwen36Json -Record $state -Path $archive
            Remove-Item -LiteralPath $StatePath -Force
            Write-Host ('Recorded process has already exited; cause unknown. Evidence: '+$archive) -ForegroundColor Yellow
            return
        }
        if (-not $owner.Owned) {
            throw ('Refusing to stop PID: '+$owner.Reason)
        }

        # If loading never reached a healthy API and no smoke request passed, recovery
        # may terminate only the exact owned process after repeating every ownership check.
        if ([string]$state.Status -in @('Loading','HealthTimeout','ExitedDuringLoad','ModelIdentityUnavailable','ModelIdentityMismatch','SmokeFailed') -and [string]$state.SmokeStatus -ne 'Passed') {
            $phase = 'FailedLoadHealthCheck'
            Set-Qwen36StopPhase -State $state -StatePath $StatePath -Phase $phase -Message 'Checking whether the API ever became healthy.'
            $healthReady = $false
            try {
                $probe = Invoke-RestMethod -Uri ([string]$state.ApiBaseUri+'/health') -Method Get -TimeoutSec 5
                if ($null -ne $probe -and $null -ne $probe.PSObject.Properties['status'] -and [string]$probe.status -eq 'ok') { $healthReady = $true }
            } catch { }

            if (-not $healthReady) {
                $phase = 'FailedLoadOwnershipRecheck'
                Set-Qwen36StopPhase -State $state -StatePath $StatePath -Phase $phase -Message 'API is not healthy; verifying the exact process again before recovery.'
                $owner = Get-Qwen36Ownership -State $state
                if (-not $owner.Exists) {
                    $state.Status = 'ExitedUnknownCause'
                    $state.StopPhase = 'ProcessExitedDuringRecovery'
                    $state.StopMessage = 'Process exited during failed-load recovery; exit cause unknown.'
                    $state.StopUpdatedAt = (Get-Date).ToString('o')
                    $archive = $StatePath+'.exited-unknown-'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.json'
                    Write-Qwen36Json -Record $state -Path $archive
                    Remove-Item -LiteralPath $StatePath -Force
                    Write-Host ('Process already exited during recovery; cause unknown. Evidence: '+$archive) -ForegroundColor Yellow
                    return
                }
                if (-not $owner.Owned) { throw ('PID identity changed. Termination refused: '+$owner.Reason) }

                $phase = 'TerminateOwnedFailedLoadProcess'
                Set-Qwen36StopPhase -State $state -StatePath $StatePath -Phase $phase -Message 'Stopping only the verified Qwen process because its API is not healthy and no smoke test passed.'
                Stop-Process -Id ([int]$state.ProcessId) -Force -ErrorAction Stop
                $stopped = $false
                for ($i=0; $i -lt 20; $i++) {
                    if (-not (Get-Process -Id ([int]$state.ProcessId) -ErrorAction SilentlyContinue)) { $stopped = $true; break }
                    Start-Sleep -Milliseconds 500
                }
                if (-not $stopped) { throw 'Verified failed-load process did not exit within ten seconds; lifecycle state preserved.' }

                $state.Status = 'StoppedAfterFailedLoad'
                $state.StoppedAt = (Get-Date).ToString('o')
                $state.ProcessStopMethod = 'ExactPidForceAfterFailedLoadHealthCheck'
                $state.StopMessage = 'User requested recovery. API was not healthy and no API smoke request had passed.'
                $state.StopPhase = 'Completed'
                $state.StopUpdatedAt = (Get-Date).ToString('o')
                $archive = $StatePath+'.failed-load-stopped-'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.json'
                Write-Qwen36Json -Record $state -Path $archive
                Remove-Item -LiteralPath $StatePath -Force
                Write-Host ('Failed-load process stopped by exact PID after ownership recheck. Evidence: '+$archive) -ForegroundColor Yellow
                return
            }
        }

        $phase = 'PreUnloadHealthCheck'
        Set-Qwen36StopPhase -State $state -StatePath $StatePath -Phase $phase -Message 'Checking health and active request count.'
        $phase = 'ApiUnloadRequest'
        Set-Qwen36StopPhase -State $state -StatePath $StatePath -Phase $phase -Message 'POST /api/unload; the API response is the unload confirmation.'
        $unloadResult = Invoke-Qwen36ApiUnload -ApiBaseUri ([string]$state.ApiBaseUri) -TimeoutSeconds 300
        $state.UnloadStatus = 'Confirmed'
        $state.UnloadResponse = $unloadResult
        $state.LastHealthStatus = 'unloaded'

        $phase = 'UnloadConfirmed'
        Set-Qwen36StopPhase -State $state -StatePath $StatePath -Phase $phase -Message 'RustingStrata confirmed success=true and unloaded=true.'

        $phase = 'PostUnloadOwnershipCheck'
        Set-Qwen36StopPhase -State $state -StatePath $StatePath -Phase $phase -Message 'Rechecking PID, executable, model path, port and process start time.'
        $owner = Get-Qwen36Ownership -State $state
        if (-not $owner.Exists) {
            $state.Status = 'Stopped'
            $state.StoppedAt = (Get-Date).ToString('o')
            $state.StopPhase = 'Completed'
            $state.ProcessStopMethod = 'ProcessExitedAfterApiUnload'
            $state.StopMessage = 'API unload was confirmed; the recorded process was already absent.'
            $state.StopUpdatedAt = (Get-Date).ToString('o')
            Set-Qwen36RecordProperty -Record $state -Name 'ProcessGoneVerified' -Value $true
            $remainingListeners = @(Get-Qwen36PortListenerInfo -Port 8081)
            if($remainingListeners.Count -gt 0){throw ('Port 8081 remains occupied after the recorded process exited: '+(Format-Qwen36PortListenerInfo -Listeners $remainingListeners))}
            Set-Qwen36RecordProperty -Record $state -Name 'PortFreeVerified' -Value $true
            $archive = $StatePath+'.stopped-'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.json'
            Write-Qwen36Json -Record $state -Path $archive
            Remove-Item -LiteralPath $StatePath -Force
            Write-Host ('API unload confirmed; server process had already exited. Evidence: '+$archive) -ForegroundColor Green
            return
        }
        if (-not $owner.Owned) {
            throw ('Process identity changed after model unload. Server stop refused: '+$owner.Reason)
        }

        # v1.8.8 exposes model unload, not a server-shutdown route. On Windows,
        # Ctrl+C is documented as immediate (no request drain). Since /api/unload
        # replies only after active requests finish and the model is freed, terminate
        # only the exact verified server PID after that positive acknowledgement.
        $phase = 'TerminateOwnedServerAfterUnload'
        Set-Qwen36StopPhase -State $state -StatePath $StatePath -Phase $phase -Message 'Model is unloaded and requests are complete; terminating the exact verified server PID.'
        Stop-Process -Id ([int]$state.ProcessId) -Force -ErrorAction Stop
        $stopped = $false
        for ($i=0; $i -lt 20; $i++) {
            if (-not (Get-Process -Id ([int]$state.ProcessId) -ErrorAction SilentlyContinue)) { $stopped = $true; break }
            Start-Sleep -Milliseconds 500
        }
        if (-not $stopped) { throw 'Verified server process did not exit within ten seconds after confirmed model unload; state preserved.' }
        $ownerAfterStop=Get-Qwen36Ownership -State $state
        if($ownerAfterStop.Exists){throw ('Recorded PID still exists or was reused after stop; stopped evidence not written: '+$ownerAfterStop.Reason)}
        Set-Qwen36RecordProperty -Record $state -Name 'ProcessGoneVerified' -Value $true
        $remainingListeners = @(Get-Qwen36PortListenerInfo -Port 8081)
        if($remainingListeners.Count -gt 0){throw ('Port 8081 remains occupied after stopping the exact Qwen PID: '+(Format-Qwen36PortListenerInfo -Listeners $remainingListeners))}
        Set-Qwen36RecordProperty -Record $state -Name 'PortFreeVerified' -Value $true
        Set-Qwen36RecordProperty -Record $state -Name 'System' -Value (Get-Qwen36SystemSnapshot)

        $state.Status = 'Stopped'
        $state.StoppedAt = (Get-Date).ToString('o')
        $state.ProcessStopMethod = 'ExactPidForceAfterApiUnload'
        $state.LastHealthStatus = 'unloaded'
        $state.StopPhase = 'Completed'
        $state.StopUpdatedAt = (Get-Date).ToString('o')
        $state.StopMessage = 'RustingStrata confirmed model unload; the exact server process was then stopped.'
        $archive = $StatePath+'.stopped-'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.json'
        Write-Qwen36Json -Record $state -Path $archive
        Remove-Item -LiteralPath $StatePath -Force
        Write-Host ('Qwen3.6 API unload confirmed; verified server process stopped. Evidence: '+$archive) -ForegroundColor Green
    } catch {
        if ($null -ne $state) {
            try {
                $state.StopFailurePhase = $phase
                $state.StopFailure = $_.Exception.Message
                $state.StopPhase = 'Failed'
                $state.StopUpdatedAt = (Get-Date).ToString('o')
                Write-Qwen36Json -Record $state -Path $StatePath
            } catch { }
            Write-Host ('Server stop failed during {0}: {1}' -f $phase,$_.Exception.Message) -ForegroundColor Red
            Write-Host ('Lifecycle state retained: {0}' -f $StatePath) -ForegroundColor Yellow
        }
        throw
    }
}

function Invoke-Qwen36Benchmark {
    param([string]$GatePath,[string]$RunRoot)
    $gate=Test-Qwen36Gate -GatePath $GatePath
    $portListeners = @(Get-Qwen36PortListenerInfo -Port 8081)
    if ($portListeners.Count -gt 0) {
        $listenerSummary = Format-Qwen36PortListenerInfo -Listeners $portListeners
        throw ('Port 8081 is occupied by {0}. No process was stopped.' -f $listenerSummary)
    }
    $benchArgs=@('bench','--model',[string]$gate.ModelPath,'--gpu','--backend','vulkan','--ctx','4096','--pp','512,2048','--tg','128','--reps','2','--threads','4')
    $runtimeEnvironment = @{}
    if ($gate.PSObject.Properties.Name -contains 'RuntimeEnvironment' -and $null -ne $gate.RuntimeEnvironment) { foreach ($property in $gate.RuntimeEnvironment.PSObject.Properties) { $runtimeEnvironment[$property.Name] = [string]$property.Value } }
    $run=Invoke-Qwen36Cli -Executable ([string]$gate.Executable) -Arguments $benchArgs -ModelId ([string]$gate.ModelId) -ModelPath ([string]$gate.ModelPath) -ModelHash ([string]$gate.ModelSha256) -RuntimeHash ([string]$gate.RuntimeSha256) -Label ('RustingStrata Qwen3.6 technical benchmark: '+[string]$gate.RuntimeId) -RunRoot $RunRoot -CooldownSeconds 60 -RuntimeId ([string]$gate.RuntimeId) -EnvironmentVariables $runtimeEnvironment
    if ($run.ExitCode -ne 0) { Write-Host ('Technical benchmark failed with exit code '+$run.ExitCode+'. No retry.') -ForegroundColor Red }
}
```

### `Launcher\Modules\Qwen35Inference\Qwen4RustingStrataLifecycle.ps1`
```powershell
# Qwen4 RustingStrata 1.8.9 lifecycle adapter.
# Independent of KoboldCpp and Qwen3.6. External PLE is read-only.
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

function Get-Qwen4RunId {
    return ('{0}_{1}' -f (Get-Date -Format 'yyyyMMdd_HHmmss_fff'),[Guid]::NewGuid().ToString('N').Substring(0,8))
}
function Get-Qwen4Sha256 {
    param([Parameter(Mandatory=$true)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw ('File missing: '+$Path) }
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256 -ErrorAction Stop).Hash.ToLowerInvariant()
}
function Write-Qwen4Json {
    param([Parameter(Mandatory=$true)]$Record,[Parameter(Mandatory=$true)][string]$Path)
    $directory=Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $directory -PathType Container)) { New-Item -ItemType Directory -Path $directory -Force | Out-Null }
    $temporary=$Path+'.'+[Guid]::NewGuid().ToString('N')+'.tmp'
    try {
        [System.IO.File]::WriteAllText($temporary,(ConvertTo-Json -InputObject $Record -Depth 40),(New-Object System.Text.UTF8Encoding($false)))
        if (Test-Path -LiteralPath $Path -PathType Leaf) { Move-Item -LiteralPath $temporary -Destination $Path -Force }
        else { [System.IO.File]::Move($temporary,$Path) }
    } finally {
        if (Test-Path -LiteralPath $temporary -PathType Leaf) { Remove-Item -LiteralPath $temporary -Force -ErrorAction SilentlyContinue }
    }
}
function Get-Qwen4PortOwnerPid {
    param([int]$Port=8081)
    try {
        $listeners=@(Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction Stop)
        if ($listeners.Count -gt 0) { return [int]$listeners[0].OwningProcess }
    } catch {
        try {
            $rows=@(netstat.exe -ano -p tcp 2>$null | Select-String -Pattern (':'+$Port+'\s+.*LISTENING\s+(\d+)$'))
            if ($rows.Count -gt 0 -and $rows[0].Matches.Count -gt 0) { return [int]$rows[0].Matches[0].Groups[1].Value }
        } catch { }
    }
    return 0
}
function Get-Qwen4MemorySnapshot {
    $os=Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
    $page=@()
    try { $page=@(Get-CimInstance -ClassName Win32_PageFileUsage -ErrorAction Stop | ForEach-Object { [pscustomobject]@{Name=[string]$_.Name;CurrentUsageMB=[int]$_.CurrentUsage;AllocatedBaseSizeMB=[int]$_.AllocatedBaseSize;PeakUsageMB=[int]$_.PeakUsage} }) } catch { }
    return [pscustomobject]@{
        At=(Get-Date).ToString('o')
        TotalPhysicalBytes=[Int64]$os.TotalVisibleMemorySize*1KB
        FreePhysicalBytes=[Int64]$os.FreePhysicalMemory*1KB
        PageFiles=$page
        PageFileCurrentUsageMB=[int](($page | Measure-Object -Property CurrentUsageMB -Sum).Sum)
        CpuCount=[Environment]::ProcessorCount
    }
}
function Get-Qwen4ArgumentsLine {
    param([string[]]$Arguments)
    $quoted=foreach($argument in $Arguments) {
        $value=[string]$argument
        if ($value -match '[\s"]') { '"'+$value.Replace('"','\"')+'"' } else { $value }
    }
    return ($quoted -join ' ')
}
function Get-Qwen4Inputs {
    param([Parameter(Mandatory=$true)][string]$WorkspaceRoot,[Parameter(Mandatory=$true)]$ModelDefinition)
    $configPath=Join-Path $WorkspaceRoot 'Config\Launcher.json'
    if (-not (Test-Path -LiteralPath $configPath -PathType Leaf)) { throw 'Config\Launcher.json is missing.' }
    $launcher=Get-Content -LiteralPath $configPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $modelRoot='Models\GGUF'
    if ($launcher.PSObject.Properties.Name -contains 'ModelRoot' -and -not [string]::IsNullOrWhiteSpace([string]$launcher.ModelRoot)) { $modelRoot=[string]$launcher.ModelRoot }
    $modelRootPath=[System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot $modelRoot))
    if (-not (Test-Path -LiteralPath $modelRootPath -PathType Container)) { throw ('Model root is missing: '+$modelRootPath) }
    $firstMatches=@(Get-ChildItem -LiteralPath $modelRootPath -Filter ([string]$ModelDefinition.ExpectedFirstShard) -File -Recurse -ErrorAction SilentlyContinue)
    if ($firstMatches.Count -ne 1) { throw ('Expected exactly one Qwen4 first shard under the configured ModelRoot; found '+$firstMatches.Count+'.') }
    $first=$firstMatches[0].FullName
    $second=Join-Path $firstMatches[0].DirectoryName ([string]$ModelDefinition.ExpectedSecondShard)
    if (-not (Test-Path -LiteralPath $second -PathType Leaf)) { throw ('Qwen4 split GGUF second shard is missing beside the first shard: '+$second) }
    $ple=[string]$ModelDefinition.PlePath
    if (-not [System.IO.Path]::IsPathRooted($ple) -or -not (Test-Path -LiteralPath $ple -PathType Leaf)) { throw ('The exact external read-only Qwen4 PLE is missing: '+$ple) }
    $runtime=[System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot ([string]$ModelDefinition.RuntimeRelativePath)))
    if (-not (Test-Path -LiteralPath $runtime -PathType Leaf)) { throw ('RustingStrata 1.8.9 executable is missing: '+$runtime) }
    return [pscustomobject]@{LauncherConfig=$launcher;ModelRoot=$modelRootPath;FirstShard=[System.IO.Path]::GetFullPath($first);SecondShard=[System.IO.Path]::GetFullPath($second);PlePath=[System.IO.Path]::GetFullPath($ple);RuntimePath=$runtime}
}
function Test-Qwen4NoCompetingRuntime {
    param([int]$Port=8081)
    $listeners=@()
    foreach($portNumber in @(5001,$Port)) {
        $pidNumber=Get-Qwen4PortOwnerPid -Port $portNumber
        if($pidNumber -gt 0){$listeners+=@([pscustomobject]@{Port=$portNumber;ProcessId=$pidNumber})}
    }
    if($listeners.Count -gt 0){
        $description=($listeners | ForEach-Object {'port '+$_.Port+' PID '+$_.ProcessId}) -join '; '
        throw ('Another inference/runtime process already owns a required local API port. No process was stopped: '+$description)
    }
    $known=@(Get-Process -ErrorAction SilentlyContinue | Where-Object {$_.ProcessName -match '^(koboldcpp|llama-server|rustingstrata)$'})
    if($known.Count -gt 0){
        $labels=@($known | ForEach-Object {$_.ProcessName+' PID '+$_.Id})
        throw ('A competing inference executable is running. Stop it through its own verified launcher first: '+($labels -join '; '))
    }
}
function Test-Qwen4Gate {
    param([Parameter(Mandatory=$true)][string]$GatePath,[Parameter(Mandatory=$true)][string]$WorkspaceRoot,[Parameter(Mandatory=$true)]$ModelDefinition,[switch]$AllowFingerprintGate)
    if(-not(Test-Path -LiteralPath $GatePath -PathType Leaf)){throw 'Qwen4 technical gate is missing. Run the Qwen4 technical qualification first.'}
    $gate=Get-Content -LiteralPath $GatePath -Raw -Encoding UTF8|ConvertFrom-Json
    $allowedGateStatuses=@('PassedForSemanticPilot')
    if($AllowFingerprintGate){$allowedGateStatuses+=@('FingerprintPassed')}
    if($allowedGateStatuses -notcontains [string]$gate.Status){throw ('Qwen4 technical gate is not passed: '+[string]$gate.Status)}
    if([string]$gate.ModelId -ne [string]$ModelDefinition.ModelId -or [string]$gate.RuntimeId -ne [string]$ModelDefinition.RuntimeId){throw 'Qwen4 technical gate model/runtime identity does not match the campaign manifest.'}
    $inputInfo=Get-Qwen4Inputs -WorkspaceRoot $WorkspaceRoot -ModelDefinition $ModelDefinition
    $pairs=@(
        [pscustomobject]@{Path=$inputInfo.FirstShard;Recorded=$gate.FirstShard},
        [pscustomobject]@{Path=$inputInfo.SecondShard;Recorded=$gate.SecondShard},
        [pscustomobject]@{Path=$inputInfo.PlePath;Recorded=$gate.Ple},
        [pscustomobject]@{Path=$inputInfo.RuntimePath;Recorded=$gate.Runtime}
    )
    foreach($pair in $pairs){
        $now=Get-Item -LiteralPath $pair.Path -ErrorAction Stop
        if([Int64]$now.Length -ne [Int64]$pair.Recorded.Length -or $now.LastWriteTimeUtc.ToString('o') -ne [string]$pair.Recorded.LastWriteTimeUtc){throw ('A Qwen4 input changed since technical qualification. Requalify before reuse: '+$pair.Path)}
    }
    if((Get-Qwen4Sha256 -Path $inputInfo.RuntimePath) -ne [string]$gate.Runtime.Sha256){throw 'RustingStrata executable SHA-256 changed since Qwen4 qualification.'}
    return [pscustomobject]@{Gate=$gate;Inputs=$inputInfo}
}
function Test-Qwen4OwnedProcess {
    param([Parameter(Mandatory=$true)]$State)
    $process=Get-Process -Id ([int]$State.ProcessId) -ErrorAction SilentlyContinue
    if($null -eq $process){return [pscustomobject]@{Owned=$false;Reason='Recorded PID is no longer running.';Process=$null}}
    $cim=Get-CimInstance -ClassName Win32_Process -Filter ('ProcessId = {0}' -f [int]$State.ProcessId) -ErrorAction SilentlyContinue | Select-Object -First 1
    if($null -eq $cim -or [string]::IsNullOrWhiteSpace([string]$cim.ExecutablePath)){return [pscustomobject]@{Owned=$false;Reason='Process executable identity is unavailable.';Process=$process}}
    $actual=[System.IO.Path]::GetFullPath([string]$cim.ExecutablePath)
    $expected=[System.IO.Path]::GetFullPath([string]$State.Executable)
    if(-not [string]::Equals($actual,$expected,[System.StringComparison]::OrdinalIgnoreCase)){return [pscustomobject]@{Owned=$false;Reason='Executable path does not match the recorded RustingStrata binary.';Process=$process}}
    $command=[string]$cim.CommandLine
    foreach($required in @([string]$State.FirstShard,[string]$State.PlePath,'--ple-rows','disk','--ctx',[string]$State.ContextTokens,'--kv','q8','--threads','4','--parallel','1','--backend','vulkan','--gpu')){
        if($command.IndexOf($required,[System.StringComparison]::OrdinalIgnoreCase)-lt 0){return [pscustomobject]@{Owned=$false;Reason=('Command line no longer matches the recorded Qwen4 invocation: '+$required);Process=$process}}
    }
    try{
        $start=$process.StartTime.ToUniversalTime().ToString('o')
        if($start -ne [string]$State.ProcessStartTimeUtc){return [pscustomobject]@{Owned=$false;Reason='PID start time changed.';Process=$process}}
    }catch{return [pscustomobject]@{Owned=$false;Reason='Could not verify process start time.';Process=$process}}
    $owner=Get-Qwen4PortOwnerPid -Port ([int]$State.Port)
    if($owner -ne [int]$State.ProcessId){return [pscustomobject]@{Owned=$false;Reason=('API port owner mismatch. Expected PID '+$State.ProcessId+'; found '+$owner+'.');Process=$process}}
    return [pscustomobject]@{Owned=$true;Reason='Exact executable, command line, PID start time and API port ownership match.';Process=$process;Cim=$cim}
}
function Stop-Qwen4Server {
    param([Parameter(Mandatory=$true)][string]$StatePath)
    if(-not(Test-Path -LiteralPath $StatePath -PathType Leaf)){return [pscustomobject]@{Status='NotRunning';Message='No Qwen4 server state file exists.'}}
    $state=Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8|ConvertFrom-Json
    $owned=Test-Qwen4OwnedProcess -State $state
    if(-not $owned.Owned){
        if($null -eq $owned.Process -and (Get-Qwen4PortOwnerPid -Port ([int]$state.Port)) -eq 0){
            $state.Status='ProcessAlreadyExited';$state.StopPhase='Completed';$state.StopMessage=$owned.Reason;$state.StoppedAt=(Get-Date).ToString('o');Write-Qwen4Json -Record $state -Path $StatePath
            return [pscustomobject]@{Status='ProcessAlreadyExited';Message=$owned.Reason}
        }
        $state.Status='OwnershipUnverified';$state.StopPhase='Blocked';$state.StopFailure=$owned.Reason;Write-Qwen4Json -Record $state -Path $StatePath
        throw ('Refusing to stop Qwen4 because ownership could not be verified: '+$owned.Reason)
    }
    $state.StopPhase='UnloadRequested';Write-Qwen4Json -Record $state -Path $StatePath
    try{
        $unload=Invoke-RestMethod -Uri ('http://127.0.0.1:{0}/api/unload' -f [int]$state.Port) -Method Post -ContentType 'application/json' -Body '{}' -TimeoutSec 600
        $state.UnloadResponse=$unload
        $waiting=0
        if($null -ne $unload.PSObject.Properties['waiting']){$waiting=[int]$unload.waiting}
        if([bool]$unload.success -ne $true -or [bool]$unload.unloaded -ne $true -or $waiting -gt 0){throw 'RustingStrata did not confirm a complete unload with no waiting requests.'}
        $state.UnloadStatus='Confirmed';$state.StopPhase='UnloadConfirmed';Write-Qwen4Json -Record $state -Path $StatePath
    }catch{
        $state.UnloadStatus='Failed';$state.StopPhase='UnloadFailed';$state.StopFailure=$_.Exception.Message;Write-Qwen4Json -Record $state -Path $StatePath
        throw
    }
    $ownedAfter=Test-Qwen4OwnedProcess -State $state
    if(-not $ownedAfter.Owned){$state.StopPhase='OwnershipChangedAfterUnload';$state.StopFailure=$ownedAfter.Reason;Write-Qwen4Json -Record $state -Path $StatePath;throw ('Process ownership changed after unload. No process was stopped: '+$ownedAfter.Reason)}
    $state.StopPhase='ProcessStopRequested';Write-Qwen4Json -Record $state -Path $StatePath
    Stop-Process -Id ([int]$state.ProcessId) -ErrorAction Stop
    try{Wait-Process -Id ([int]$state.ProcessId) -Timeout 20 -ErrorAction Stop}catch{}
    if(Get-Process -Id ([int]$state.ProcessId) -ErrorAction SilentlyContinue){
        $ownedFinal=Test-Qwen4OwnedProcess -State $state
        if(-not $ownedFinal.Owned){throw ('Qwen4 process did not exit and ownership no longer validates; refusing force stop. '+$ownedFinal.Reason)}
        Stop-Process -Id ([int]$state.ProcessId) -Force -ErrorAction Stop
        try{Wait-Process -Id ([int]$state.ProcessId) -Timeout 10 -ErrorAction Stop}catch{}
    }
    if(Get-Process -Id ([int]$state.ProcessId) -ErrorAction SilentlyContinue){$state.StopPhase='ProcessStopFailed';$state.StopFailure='Verified PID did not exit after normal and force stop requests.';Write-Qwen4Json -Record $state -Path $StatePath;throw $state.StopFailure}
    $state.StopPhase='Completed';$state.Status='Stopped';$state.StoppedAt=(Get-Date).ToString('o');$state.StopFailure='';Write-Qwen4Json -Record $state -Path $StatePath
    return [pscustomobject]@{Status='Stopped';Message='Explicit unload acknowledged; exact verified Qwen4 process stopped.';RunId=$state.RunId}
}
function Start-Qwen4Server {
    param([Parameter(Mandatory=$true)][string]$WorkspaceRoot,[Parameter(Mandatory=$true)][string]$GatePath,[Parameter(Mandatory=$true)][string]$StatePath,[Parameter(Mandatory=$true)][string]$RunRoot,[int]$ContextTokens=4096,[switch]$AllowFingerprintGate)
    $manifestPath=Join-Path $WorkspaceRoot 'Config\Benchmarks\ExecutionCampaign\ExecutionCampaign_v0.5.json'
    if(-not(Test-Path -LiteralPath $manifestPath -PathType Leaf)){throw ('Execution campaign manifest is missing: '+$manifestPath)}
    $modelDefinition=(Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8|ConvertFrom-Json).QwenModels | Where-Object {$_.ModelId -eq 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS'} | Select-Object -First 1
    if($null -eq $modelDefinition){throw 'Qwen4 definition is missing from campaign manifest.'}
    $validated=Test-Qwen4Gate -GatePath $GatePath -WorkspaceRoot $WorkspaceRoot -ModelDefinition $modelDefinition -AllowFingerprintGate:$AllowFingerprintGate
    if($ContextTokens -ne [int]$modelDefinition.InitialContextTokens){throw 'Qwen4 semantic context is pinned to the exact technical qualification value of 4096 until a separate context tier passes technical qualification.'}
    if(Test-Path -LiteralPath $StatePath -PathType Leaf){
        $old=Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8|ConvertFrom-Json
        $owner=Test-Qwen4OwnedProcess -State $old
        if($owner.Owned){throw 'A Qwen4 server is already active. Use the current server state or stop it through the Qwen4 adapter before changing context.'}
        if($null -ne $owner.Process -or (Get-Qwen4PortOwnerPid -Port 8081)-gt 0){throw ('A previous Qwen4 state has ambiguous ownership and will not be overwritten: '+$owner.Reason)}
    }
    Test-Qwen4NoCompetingRuntime -Port 8081
    $memory=Get-Qwen4MemorySnapshot
    if([Int64]$memory.FreePhysicalBytes -lt 3GB){throw ('Qwen4 start held: only {0:N2} GiB physical memory is free; minimum preflight reserve is 3 GiB.' -f ($memory.FreePhysicalBytes/1GB))}
    if(-not(Test-Path -LiteralPath $RunRoot -PathType Container)){New-Item -ItemType Directory -Path $RunRoot -Force|Out-Null}
    $dateFolder=Join-Path $RunRoot (Get-Date -Format 'yyyy-MM-dd')
    if(-not(Test-Path -LiteralPath $dateFolder -PathType Container)){New-Item -ItemType Directory -Path $dateFolder -Force|Out-Null}
    $runId=Get-Qwen4RunId
    $stdout=Join-Path $dateFolder ($runId+'.server.stdout.log')
    $stderr=Join-Path $dateFolder ($runId+'.server.stderr.log')
    $arguments=@('serve','--model',$validated.Inputs.FirstShard,'--gpu','--backend','vulkan','--ctx',[string]$ContextTokens,'--kv','q8','--threads','4','--parallel','1','--addr','127.0.0.1:8081','--ple',$validated.Inputs.PlePath,'--ple-rows','disk')
    $argumentLine=Get-Qwen4ArgumentsLine -Arguments $arguments
    $state=[pscustomobject]@{
        SchemaVersion=1;RunId=$runId;Status='LaunchRequested';ModelId=[string]$modelDefinition.ModelId;RuntimeId=[string]$modelDefinition.RuntimeId
        Executable=$validated.Inputs.RuntimePath;RuntimeSha256=[string]$validated.Gate.Runtime.Sha256;FirstShard=$validated.Inputs.FirstShard
        SecondShard=$validated.Inputs.SecondShard;PlePath=$validated.Inputs.PlePath;ContextTokens=[int]$ContextTokens;Port=8081;ProcessId=0
        ProcessStartTimeUtc='';CommandLine=$argumentLine;StdOutPath=$stdout;StdErrPath=$stderr;StartedAt=(Get-Date).ToString('o')
        ApiModelId='';ApiContextTokens=0;ApiTotalSlots=0;HealthStatus='NotChecked';ResourceSamples=@();LoadedAt='';Failure=''
        SmokeStatus='NotRequested';UnloadStatus='NotAttempted';UnloadResponse=$null;StopPhase='NotStarted';StopFailure='';StopMessage='';StoppedAt=''
    }
    Write-Qwen4Json -Record $state -Path $StatePath
    $environmentNames=@('STRATA_NO_UPDATE_CHECK','STRATA_VERBOSE')
    $oldEnvironment=@{}
    foreach($name in $environmentNames){$oldEnvironment[$name]=[Environment]::GetEnvironmentVariable($name,[EnvironmentVariableTarget]::Process)}
    try{
        [Environment]::SetEnvironmentVariable('STRATA_NO_UPDATE_CHECK','1',[EnvironmentVariableTarget]::Process)
        [Environment]::SetEnvironmentVariable('STRATA_VERBOSE','1',[EnvironmentVariableTarget]::Process)
        $process=Start-Process -FilePath $validated.Inputs.RuntimePath -ArgumentList $argumentLine -WorkingDirectory (Split-Path -Parent $validated.Inputs.RuntimePath) -PassThru -RedirectStandardOutput $stdout -RedirectStandardError $stderr
    }finally{
        foreach($name in $oldEnvironment.Keys){[Environment]::SetEnvironmentVariable($name,$oldEnvironment[$name],[EnvironmentVariableTarget]::Process)}
    }
    try{$process.PriorityClass=[System.Diagnostics.ProcessPriorityClass]::BelowNormal}catch{}
    Start-Sleep -Seconds 2
    $process.Refresh()
    if($process.HasExited){$state.Status='ExitedDuringStartup';$state.Failure='Exit code '+$process.ExitCode;Write-Qwen4Json -Record $state -Path $StatePath;throw $state.Failure}
    $state.ProcessId=[int]$process.Id
    $state.ProcessStartTimeUtc=$process.StartTime.ToUniversalTime().ToString('o')
    $state.Status='Loading'
    Write-Qwen4Json -Record $state -Path $StatePath
    $deadline=(Get-Date).AddMinutes(10)
    $samples=New-Object System.Collections.ArrayList
    $lowMemorySamples=0
    $health=$null
    while((Get-Date)-lt $deadline){
        $process.Refresh()
        if($process.HasExited){break}
        try{
            $health=Invoke-RestMethod -Uri 'http://127.0.0.1:8081/health' -Method Get -TimeoutSec 4
            $state.HealthStatus=[string]$health.status
            if([string]$health.status -eq 'ok'){break}
        }catch{$state.HealthStatus='LoadingOrUnavailable'}
        if(@($samples).Count -eq 0 -or ((Get-Date)-[datetime]$samples[$samples.Count-1].At).TotalSeconds -ge 10){
            $snapshot=Get-Qwen4MemorySnapshot
            [void]$samples.Add($snapshot)
            if([Int64]$snapshot.FreePhysicalBytes -lt 1GB){$lowMemorySamples++}else{$lowMemorySamples=0}
            $state.ResourceSamples=@($samples.ToArray())
            Write-Qwen4Json -Record $state -Path $StatePath
            Write-Host ('Qwen4 loading: free RAM {0:N2} GiB; pagefile used {1} MiB.' -f ($snapshot.FreePhysicalBytes/1GB),$snapshot.PageFileCurrentUsageMB) -ForegroundColor DarkYellow
            if($lowMemorySamples -ge 3){
                $state.Status='ResourcePressure';$state.Failure='Free physical memory remained below 1 GiB for three resource samples. Load is held and no semantic request will be sent.';Write-Qwen4Json -Record $state -Path $StatePath
                try{Stop-Qwen4Server -StatePath $StatePath|Out-Null}catch{Write-Host ('Qwen4 unload/stop needs manual recovery: '+$_.Exception.Message) -ForegroundColor Red}
                throw $state.Failure
            }
        }
        Start-Sleep -Seconds 5
    }
    $process.Refresh()
    if($process.HasExited){$state.Status='ExitedDuringLoad';$state.Failure='Exit code '+$process.ExitCode;Write-Qwen4Json -Record $state -Path $StatePath;throw ($state.Failure+'. Server logs preserved.')}
    if($null -eq $health -or [string]$health.status -ne 'ok'){$state.Status='HealthTimeout';$state.Failure='Health endpoint did not become ready within ten minutes. Process preserved for explicit owner-aware recovery.';Write-Qwen4Json -Record $state -Path $StatePath;throw $state.Failure}
    $models=Invoke-RestMethod -Uri 'http://127.0.0.1:8081/v1/models' -Method Get -TimeoutSec 20
    $modelList=@($models.data)
    if($modelList.Count -lt 1 -or [string]::IsNullOrWhiteSpace([string]$modelList[0].id)){$state.Status='ApiModelIdentityMissing';$state.Failure='/v1/models returned no loaded model identity.';Write-Qwen4Json -Record $state -Path $StatePath;throw $state.Failure}
    $apiModelId=[string]$modelList[0].id
    if($apiModelId.IndexOf('Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS',[StringComparison]::OrdinalIgnoreCase)-lt 0){$state.Status='ApiModelIdentityMismatch';$state.ApiModelId=$apiModelId;$state.Failure=('API model identity does not match the expected Swift Qwen4 GGUF: '+$apiModelId);Write-Qwen4Json -Record $state -Path $StatePath;throw $state.Failure}
    $props=Invoke-RestMethod -Uri 'http://127.0.0.1:8081/props' -Method Get -TimeoutSec 20
    $actualContext=$null
    try{$actualContext=[int]$props.default_generation_settings.n_ctx}catch{}
    if($actualContext -ne [int]$ContextTokens){$state.Status='AppliedContextMismatch';$state.ApiModelId=$apiModelId;$state.Failure=('Server context mismatch. Expected '+$ContextTokens+'; found '+$actualContext+'.');Write-Qwen4Json -Record $state -Path $StatePath;throw $state.Failure}
    if($null -eq $props.PSObject.Properties['total_slots'] -or [int]$props.total_slots -ne 1){$state.Status='AppliedSlotMismatch';$state.ApiModelId=$apiModelId;$state.ApiTotalSlots=$props.total_slots;$state.Failure=('Serial policy requires exactly one API slot; found '+[string]$props.total_slots+'.');Write-Qwen4Json -Record $state -Path $StatePath;throw $state.Failure}
    $state.ApiModelId=$apiModelId
    $state.ApiContextTokens=$actualContext
    $state.ApiTotalSlots=$props.total_slots
    $state.Status='Ready'
    $state.LoadedAt=(Get-Date).ToString('o')
    Write-Qwen4Json -Record $state -Path $StatePath
    return $state
}
function Invoke-Qwen4TechnicalSmoke {
    param([Parameter(Mandatory=$true)]$State,[Parameter(Mandatory=$true)][string]$RunRoot)
    $expected='QWEN4_RUNTIME_OK'
    $request=[ordered]@{
        model=[string]$State.ApiModelId
        messages=@(@{role='user';content=('Reply with exactly the text '+$expected+'.')})
        max_tokens=96
        stream=$false
        enable_thinking=$false
        reasoning_effort='off'
        temperature=0
    }
    $repetitions=New-Object System.Collections.ArrayList
    for($i=1;$i -le 3;$i++){
        $response=Invoke-RestMethod -Uri 'http://127.0.0.1:8081/v1/chat/completions' -Method Post -ContentType 'application/json' -Body ($request|ConvertTo-Json -Depth 12) -TimeoutSec 300
        $choice=@($response.choices)|Select-Object -First 1
        if($null -eq $choice){throw 'Qwen4 smoke returned no completion choice.'}
        $message=$choice.message
        $visible=''
        if($null -ne $message -and $null -ne $message.PSObject.Properties['content']){$visible=[string]$message.content}
        $finish=[string]$choice.finish_reason
        $pass=($visible.Trim() -ceq $expected -and $finish -eq 'stop')
        [void]$repetitions.Add([pscustomobject]@{Repetition=$i;VisibleContent=$visible;FinishReason=$finish;PromptTokens=$response.usage.prompt_tokens;CompletionTokens=$response.usage.completion_tokens;Passed=$pass;Response=$response})
        if(-not $pass){throw ('Qwen4 visible API smoke failed on repetition '+$i+'. Expected exact content and finish_reason=stop.')}
    }
    return [pscustomobject]@{Expected=$expected;Request=$request;Repetitions=@($repetitions.ToArray());Passed=(@($repetitions|Where-Object{-not $_.Passed}).Count -eq 0)}
}
function Invoke-Qwen4TechnicalQualification {
    param([Parameter(Mandatory=$true)][string]$WorkspaceRoot,[Parameter(Mandatory=$true)]$ModelDefinition,[Parameter(Mandatory=$true)][string]$GatePath,[Parameter(Mandatory=$true)][string]$StatePath,[Parameter(Mandatory=$true)][string]$RunRoot)
    $inputs=Get-Qwen4Inputs -WorkspaceRoot $WorkspaceRoot -ModelDefinition $ModelDefinition
    $beforeFirst=Get-Item -LiteralPath $inputs.FirstShard
    $beforeSecond=Get-Item -LiteralPath $inputs.SecondShard
    $beforePle=Get-Item -LiteralPath $inputs.PlePath
    $beforeRuntime=Get-Item -LiteralPath $inputs.RuntimePath
    Write-Host 'Verifying exact Swift Qwen4 first shard, second-shard companion, read-only external PLE and RustingStrata 1.8.9.' -ForegroundColor Cyan
    Write-Host 'The external PLE is opened for read-only hashing; no files under E:\RAG are modified.' -ForegroundColor DarkYellow
    if([Int64]$beforeFirst.Length -ne [Int64]$ModelDefinition.FirstShardBytes){throw 'Qwen4 first shard size does not match the pinned manifest.'}
    if((Get-Qwen4Sha256 -Path $inputs.FirstShard) -ne [string]$ModelDefinition.FirstShardSha256){throw 'Qwen4 first shard SHA-256 does not match the pinned manifest.'}
    if([Int64]$beforePle.Length -ne [Int64]$ModelDefinition.PleBytes){throw 'Qwen4 PLE size does not match the pinned manifest.'}
    if((Get-Qwen4Sha256 -Path $inputs.PlePath) -ne [string]$ModelDefinition.PleSha256){throw 'Qwen4 PLE SHA-256 does not match the pinned manifest.'}
    if([Int64]$beforeRuntime.Length -le 0 -or (Get-Qwen4Sha256 -Path $inputs.RuntimePath) -ne [string]$ModelDefinition.RuntimeSha256){throw 'RustingStrata 1.8.9 executable SHA-256 mismatch.'}
    $secondHash=Get-Qwen4Sha256 -Path $inputs.SecondShard
    $afterFirst=Get-Item -LiteralPath $inputs.FirstShard
    $afterSecond=Get-Item -LiteralPath $inputs.SecondShard
    $afterPle=Get-Item -LiteralPath $inputs.PlePath
    $afterRuntime=Get-Item -LiteralPath $inputs.RuntimePath
    foreach($pair in @(@($beforeFirst,$afterFirst),@($beforeSecond,$afterSecond),@($beforePle,$afterPle),@($beforeRuntime,$afterRuntime))){
        if([Int64]$pair[0].Length -ne [Int64]$pair[1].Length -or $pair[0].LastWriteTimeUtc -ne $pair[1].LastWriteTimeUtc){throw 'A Qwen4 model/PLE/runtime file changed during read-only fingerprinting.'}
    }
    $record=[pscustomobject]@{
        SchemaVersion=1;Status='FingerprintPassed';ModelId=[string]$ModelDefinition.ModelId;RuntimeId=[string]$ModelDefinition.RuntimeId
        FirstShard=[pscustomobject]@{Path=$inputs.FirstShard;Length=[Int64]$afterFirst.Length;LastWriteTimeUtc=$afterFirst.LastWriteTimeUtc.ToString('o');Sha256=[string]$ModelDefinition.FirstShardSha256}
        SecondShard=[pscustomobject]@{Path=$inputs.SecondShard;Length=[Int64]$afterSecond.Length;LastWriteTimeUtc=$afterSecond.LastWriteTimeUtc.ToString('o');Sha256=$secondHash}
        Ple=[pscustomobject]@{Path=$inputs.PlePath;Length=[Int64]$afterPle.Length;LastWriteTimeUtc=$afterPle.LastWriteTimeUtc.ToString('o');Sha256=[string]$ModelDefinition.PleSha256;Access='ReadOnly'}
        Runtime=[pscustomobject]@{Path=$inputs.RuntimePath;Length=[Int64]$afterRuntime.Length;LastWriteTimeUtc=$afterRuntime.LastWriteTimeUtc.ToString('o');Sha256=[string]$ModelDefinition.RuntimeSha256}
        ContextTokens=4096;KvCache='q8';CpuThreads=4;ParallelRequests=1;PleRows='disk';SmokeStatus='NotRun';SmokeRepetitions=0;CreatedAt=(Get-Date).ToString('o')
    }
    Write-Qwen4Json -Record $record -Path $GatePath
    $previousRunId=''
    if(Test-Path -LiteralPath $StatePath -PathType Leaf){
        try{$previousRunId=[string](Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8|ConvertFrom-Json).RunId}catch{}
    }
    $startAttempted=$true
    try{
        $server=Start-Qwen4Server -WorkspaceRoot $WorkspaceRoot -GatePath $GatePath -StatePath $StatePath -RunRoot $RunRoot -ContextTokens 4096 -AllowFingerprintGate
        $smoke=Invoke-Qwen4TechnicalSmoke -State $server -RunRoot $RunRoot
        $record.SmokeStatus='Passed';$record.SmokeRepetitions=3;$record.SmokeRecord=$smoke
        $record.QualifiedAt=(Get-Date).ToString('o')
        $record.Status='UnloadPending'
        Write-Qwen4Json -Record $record -Path $GatePath
    }finally{
        $newRunId=''
        $newPid=0
        $newStatus=''
        if(Test-Path -LiteralPath $StatePath -PathType Leaf){
            try{
                $liveState=Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8|ConvertFrom-Json
                $newRunId=[string]$liveState.RunId
                $newPid=[int]$liveState.ProcessId
                $newStatus=[string]$liveState.Status
            }catch{}
        }
        if($startAttempted -and $newPid -gt 0 -and $newRunId -ne $previousRunId -and $newStatus -notin @('Stopped','ProcessAlreadyExited')){
            try{
                $stop=Stop-Qwen4Server -StatePath $StatePath
                $record.StopStatus=[string]$stop.Status
            }catch{
                $record.StopStatus='Failed'
                $record.StopFailure=$_.Exception.Message
                $record.Status='StopFailed'
                Write-Qwen4Json -Record $record -Path $GatePath
                throw
            }
        }elseif($newRunId -eq $previousRunId -and $previousRunId -ne ''){
            $record.StopStatus='PreExistingServerNotTouched'
        }else{
            $record.StopStatus='NoNewOwnedProcessToStop'
        }
    }
    if([string]$record.StopStatus -ne 'Stopped'){ $record.Status='StopFailed';$record.StopFailure='Technical qualification requires explicit unload and exact PID stop to complete with Status=Stopped.';Write-Qwen4Json -Record $record -Path $GatePath;throw $record.StopFailure }
    $record.Status='PassedForSemanticPilot'
    $record.QualifiedForSemanticPilot=$true
    $record.CompletedAt=(Get-Date).ToString('o')
    Write-Qwen4Json -Record $record -Path $GatePath
    return $record
}
```

### `Launcher\Modules\Qwen35Inference\Hash_Qwen36Model.ps1`
```powershell
[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$Path,
    [Parameter(Mandatory=$true)][string]$ProgressPath,
    [Parameter(Mandatory=$true)][string]$ResultPath
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$lifecyclePath = Join-Path $PSScriptRoot 'RustingStrataLifecycle.ps1'
if (-not (Test-Path -LiteralPath $lifecyclePath -PathType Leaf)) {
    throw ('Required lifecycle functions are missing: '+$lifecyclePath)
}
. $lifecyclePath

$startedAt = (Get-Date).ToString('o')
$before = Get-Qwen36SystemSnapshot
$record = $null
try {
    $actual = Get-Qwen36Sha256 -Path $Path -ProgressActivity 'Qwen3.6 isolated model SHA-256' -ProgressPath $ProgressPath
    $after = Get-Qwen36SystemSnapshot
    $record = [pscustomobject]@{
        SchemaVersion=1
        Status='Completed'
        Phase='ModelSha256'
        ModelPath=$Path
        ActualSha256=[string]$actual
        StartedAt=$startedAt
        CompletedAt=(Get-Date).ToString('o')
        WorkerProcessId=$PID
        WorkerIs64Bit=[Environment]::Is64BitProcess
        SystemBefore=$before
        SystemAfter=$after
        HashMethod='Explicit asynchronous sequential SHA-256; fixed 1 MiB buffer'
        ResourceScope='This worker owns the model stream and hash object. Process exit releases its process-local memory and handles.'
    }
    Write-Qwen36Json -Record $record -Path $ResultPath
    exit 0
} catch {
    $failureMessage = $_.Exception.Message
    $failureType = $_.Exception.GetType().FullName
    $after = $null
    try { $after = Get-Qwen36SystemSnapshot } catch { }
    $record = [pscustomobject]@{
        SchemaVersion=1
        Status='Failed'
        Phase='ModelSha256'
        ModelPath=$Path
        FailureType=$failureType
        Failure=$failureMessage
        StartedAt=$startedAt
        FailedAt=(Get-Date).ToString('o')
        WorkerProcessId=$PID
        WorkerIs64Bit=[Environment]::Is64BitProcess
        SystemBefore=$before
        SystemAfterFailure=$after
        HashMethod='Explicit asynchronous sequential SHA-256; fixed 1 MiB buffer'
        ResourceScope='Only this short-lived worker is failed. No inference process or system-wide cache is terminated or purged.'
    }
    try { Write-Qwen36Json -Record $record -Path $ResultPath } catch { }
    [Console]::Error.WriteLine(('HASH_WORKER_FAILURE: {0}: {1}' -f $failureType,$failureMessage))
    exit 2
}
```

### `Launcher\Modules\RuntimeManager\run.ps1`
```powershell
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$WorkspaceRoot,
    [Parameter(Mandatory = $true)][string]$ModuleRoot,
    [switch]$LibraryMode
)

Set-StrictMode -Version 2.0
# Verified descendant recovery shutdown v0.5.3
$ErrorActionPreference = 'Stop'
$WorkspaceRoot = [System.IO.Path]::GetFullPath($WorkspaceRoot)

function Get-JsonConfig {
    param([string]$Path, [string]$Label)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw ("{0} not found: {1}" -f $Label, $Path) }
    try { return (Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json) }
    catch { throw ("{0} contains invalid JSON: {1}" -f $Label, $_.Exception.Message) }
}

function Get-OptionalValue {
    param($Object, [string]$Name, $Default)
    if ($null -ne $Object -and $Object.PSObject.Properties.Name -contains $Name) {
        $value = $Object.$Name
        if ($null -ne $value -and -not ($value -is [string] -and [string]::IsNullOrWhiteSpace($value))) { return $value }
    }
    return $Default
}

$launcherConfig = Get-JsonConfig -Path (Join-Path $WorkspaceRoot 'Config\Launcher.json') -Label 'Launcher configuration'
$runtimeConfigPath = Join-Path $WorkspaceRoot 'Config\RuntimeManager.json'
if (Test-Path -LiteralPath $runtimeConfigPath -PathType Leaf) {
    $runtimeConfig = Get-JsonConfig -Path $runtimeConfigPath -Label 'Runtime manager configuration'
} else {
    $runtimeConfig = [pscustomobject]@{ ShutdownTimeoutSeconds = 30; StartupTimeoutSeconds = 1200; PollIntervalSeconds = 3; RequireLauncherManagedProcess = $true }
}

$hostAddress = [string](Get-OptionalValue -Object $launcherConfig -Name 'KoboldCppHost' -Default '127.0.0.1')
$port = [int](Get-OptionalValue -Object $launcherConfig -Name 'KoboldCppPort' -Default 5001)
$startupTimeout = [int](Get-OptionalValue -Object $runtimeConfig -Name 'StartupTimeoutSeconds' -Default (Get-OptionalValue -Object $launcherConfig -Name 'KoboldCppStartupTimeoutSeconds' -Default 1200))
$shutdownTimeout = [int](Get-OptionalValue -Object $runtimeConfig -Name 'ShutdownTimeoutSeconds' -Default 30)
$pollInterval = [int](Get-OptionalValue -Object $runtimeConfig -Name 'PollIntervalSeconds' -Default 3)
$exeRelative = [string](Get-OptionalValue -Object $launcherConfig -Name 'KoboldCppExecutable' -Default 'Applications\KoboldCpp\koboldcpp-nocuda.exe')
$exePath = [System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot $exeRelative))
$stateRoot = Join-Path $WorkspaceRoot 'Launcher\State'
$stateFile = Join-Path $stateRoot ('koboldcpp-port-{0}.json' -f $port)
$koboldModule = Join-Path $WorkspaceRoot 'Launcher\Modules\KoboldCpp\run.ps1'
$logRoot = Join-Path $WorkspaceRoot 'Logs\RuntimeManager'
$logFile = Join-Path $logRoot 'runtime-manager.log'
$apiUri = 'http://{0}:{1}/v1/models' -f $hostAddress, $port

if ($hostAddress -notin @('127.0.0.1', 'localhost')) { throw 'Runtime Manager only permits loopback KoboldCpp hosts.' }
if ($port -lt 1024 -or $port -gt 65535) { throw 'KoboldCppPort must be between 1024 and 65535.' }
if ($startupTimeout -lt 30 -or $startupTimeout -gt 3600) { throw 'Startup timeout must be between 30 and 3600 seconds.' }
if ($shutdownTimeout -lt 5 -or $shutdownTimeout -gt 180) { throw 'Shutdown timeout must be between 5 and 180 seconds.' }
if ($pollInterval -lt 1 -or $pollInterval -gt 15) { throw 'Poll interval must be between 1 and 15 seconds.' }
foreach ($path in @($stateRoot, $logRoot)) {
    if (-not (Test-Path -LiteralPath $path -PathType Container)) { New-Item -ItemType Directory -Path $path -Force | Out-Null }
}

function Write-RuntimeLog {
    param([string]$Message)
    $line = '{0}  {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message
    try { Add-Content -LiteralPath $logFile -Value $line -Encoding UTF8 } catch { }
}

function Get-PortOwnerProcessId {
    param([int]$LocalPort)
    try {
        $connections = @(Get-NetTCPConnection -LocalPort $LocalPort -State Listen -ErrorAction SilentlyContinue)
        if ((@($connections)).Count -gt 0) { return [int]$connections[0].OwningProcess }
    } catch { }
    try {
        $lines = & netstat.exe -ano -p tcp 2>$null
        foreach ($line in $lines) {
            if ($line -match (':{0}\s+.*LISTENING\s+(\d+)\s*$' -f $LocalPort)) { return [int]$Matches[1] }
        }
    } catch { }
    return 0
}

function Get-ProcessDetails {
    param([int]$ProcessId)
    if ($ProcessId -le 0) { return $null }
    try {
        return (Get-CimInstance Win32_Process -Filter ('ProcessId = {0}' -f $ProcessId) -ErrorAction Stop | Select-Object -First 1 ProcessId, ParentProcessId, ExecutablePath, CommandLine, CreationDate)
    } catch { return $null }
}

function Get-ProcessCreationStamp {
    param($ProcessDetails)
    if ($null -eq $ProcessDetails -or $null -eq $ProcessDetails.CreationDate) { return '' }
    try {
        if ($ProcessDetails.CreationDate -is [datetime]) {
            $created = [datetime]$ProcessDetails.CreationDate
        } else {
            $created = [System.Management.ManagementDateTimeConverter]::ToDateTime([string]$ProcessDetails.CreationDate)
        }
        return $created.ToUniversalTime().Ticks.ToString([System.Globalization.CultureInfo]::InvariantCulture)
    } catch { return '' }
}

function Get-VerifiedProcessTreeSnapshot {
    param([Parameter(Mandatory=$true)][int]$RootProcessId)
    # Capture process identity before termination. This lets us safely recognize
    # a listener child that becomes orphaned when the KoboldCpp root exits.
    $all = @(Get-CimInstance -ClassName Win32_Process -ErrorAction Stop)
    $roots = @($all | Where-Object { [int]$_.ProcessId -eq $RootProcessId })
    if ($roots.Count -ne 1) { throw ('Could not uniquely identify verified KoboldCpp root PID {0} before shutdown.' -f $RootProcessId) }

    $childrenByParent = @{}
    foreach ($proc in $all) {
        $parentKey = [string]([int]$proc.ParentProcessId)
        if (-not $childrenByParent.ContainsKey($parentKey)) {
            $childrenByParent[$parentKey] = New-Object System.Collections.ArrayList
        }
        [void]$childrenByParent[$parentKey].Add($proc)
    }

    $queue = New-Object System.Collections.Queue
    $queue.Enqueue([pscustomobject]@{ Process=$roots[0]; Depth=0 })
    $seen = @{}
    $snapshot = New-Object System.Collections.ArrayList
    while ($queue.Count -gt 0) {
        $entry = $queue.Dequeue()
        $proc = $entry.Process
        $pidValue = [int]$proc.ProcessId
        $pidKey = [string]$pidValue
        if ($seen.ContainsKey($pidKey)) { continue }
        $seen[$pidKey] = $true
        $stamp = Get-ProcessCreationStamp -ProcessDetails $proc
        if ([string]::IsNullOrWhiteSpace($stamp) -or [string]::IsNullOrWhiteSpace([string]$proc.ExecutablePath) -or [string]::IsNullOrWhiteSpace([string]$proc.CommandLine)) {
            throw ('Cannot capture a complete process identity for PID {0}; safe descendant recovery is unavailable.' -f $pidValue)
        }
        [void]$snapshot.Add([pscustomobject]@{
            ProcessId=$pidValue
            ParentProcessId=[int]$proc.ParentProcessId
            ExecutablePath=[string]$proc.ExecutablePath
            CommandLine=[string]$proc.CommandLine
            CreationStamp=$stamp
            Depth=[int]$entry.Depth
        })
        if ($snapshot.Count -gt 128) { throw 'KoboldCpp process tree exceeds the safety limit of 128 tracked processes.' }
        if ($childrenByParent.ContainsKey($pidKey)) {
            foreach ($child in $childrenByParent[$pidKey]) {
                $queue.Enqueue([pscustomobject]@{ Process=$child; Depth=([int]$entry.Depth + 1) })
            }
        }
    }
    return $snapshot.ToArray()
}

function Test-ProcessSnapshotIdentity {
    param([Parameter(Mandatory=$true)]$SnapshotItem)
    $current = Get-ProcessDetails -ProcessId ([int]$SnapshotItem.ProcessId)
    if (-not $current) { return $false }
    $stamp = Get-ProcessCreationStamp -ProcessDetails $current
    if ([string]::IsNullOrWhiteSpace($stamp) -or $stamp -ne [string]$SnapshotItem.CreationStamp) { return $false }
    if (-not (Test-PathEquals -Actual ([string]$current.ExecutablePath) -Expected ([string]$SnapshotItem.ExecutablePath))) { return $false }
    if (-not [string]::Equals([string]$current.CommandLine, [string]$SnapshotItem.CommandLine, [System.StringComparison]::Ordinal)) { return $false }
    return $true
}

function Get-ProcessSnapshotItem {
    param([object[]]$Snapshot, [int]$ProcessId)
    foreach ($item in @($Snapshot)) {
        if ([int]$item.ProcessId -eq $ProcessId) { return $item }
    }
    return $null
}

function Stop-VerifiedSnapshotSurvivors {
    param([Parameter(Mandatory=$true)][object[]]$Snapshot)
    # taskkill /T should normally remove the whole tree. If Windows leaves an
    # already-verified descendant alive, terminate only the exact PID/process
    # identity captured before shutdown. PID reuse or identity changes are never
    # followed by a kill.
    $survivors = @($Snapshot | Sort-Object Depth -Descending)
    foreach ($item in $survivors) {
        if (-not (Test-ProcessSnapshotIdentity -SnapshotItem $item)) { continue }
        try {
            Write-RuntimeLog ('Verified process-tree survivor: PID={0}; parent={1}; depth={2}; exe={3}' -f $item.ProcessId,$item.ParentProcessId,$item.Depth,$item.ExecutablePath)
            Stop-Process -Id ([int]$item.ProcessId) -Force -ErrorAction Stop
        } catch {
            Write-RuntimeLog ('Could not stop verified survivor PID {0}: {1}' -f $item.ProcessId,$_.Exception.Message)
        }
    }
}

function Wait-ForProcessTreeAndPortRelease {
    param([Parameter(Mandatory=$true)][object[]]$Snapshot, [int]$TimeoutSeconds)
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    while ($watch.Elapsed.TotalSeconds -lt $TimeoutSeconds) {
        $trackedAlive = $false
        foreach ($item in @($Snapshot)) {
            if (Test-ProcessSnapshotIdentity -SnapshotItem $item) { $trackedAlive = $true; break }
        }
        $owner = Get-PortOwnerProcessId -LocalPort $port
        if (-not $trackedAlive -and $owner -eq 0) { return $true }
        Start-Sleep -Milliseconds 500
    }
    return $false
}

function Test-PathEquals {
    param([string]$Actual, [string]$Expected)
    if ([string]::IsNullOrWhiteSpace($Actual) -or [string]::IsNullOrWhiteSpace($Expected)) { return $false }
    try {
        return [string]::Equals([System.IO.Path]::GetFullPath($Actual), [System.IO.Path]::GetFullPath($Expected), [System.StringComparison]::OrdinalIgnoreCase)
    } catch { return $false }
}

function Test-ProcessDescendsFrom {
    param([int]$ProcessId, [int]$AncestorProcessId)
    $currentId = $ProcessId
    $seen = @{}
    for ($depth = 0; $depth -lt 12; $depth++) {
        if ($currentId -le 0 -or $seen.ContainsKey([string]$currentId)) { return $false }
        $seen[[string]$currentId] = $true
        $details = Get-ProcessDetails -ProcessId $currentId
        if (-not $details) { return $false }
        $parentId = [int]$details.ParentProcessId
        if ($parentId -eq $AncestorProcessId) { return $true }
        $currentId = $parentId
    }
    return $false
}

function Get-ApiModelInfo {
    try {
        $response = Invoke-RestMethod -Uri $apiUri -Method Get -TimeoutSec 5
        if ($null -eq $response.data -or @($response.data).Count -eq 0) { return $null }
        $ids = @($response.data | ForEach-Object { [string]$_.id } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
        if ((@($ids)).Count -eq 0) { return $null }
        return [pscustomobject]@{ Ready = $true; ModelIds = $ids }
    } catch { return $null }
}

function Get-CurrentRuntime {
    $ownerPid = Get-PortOwnerProcessId -LocalPort $port
    $api = Get-ApiModelInfo
    $state = $null
    $stateExists = Test-Path -LiteralPath $stateFile -PathType Leaf
    if ($stateExists) {
        try { $state = Get-Content -LiteralPath $stateFile -Raw -Encoding UTF8 | ConvertFrom-Json }
        catch { return [pscustomobject]@{ Exists = ($ownerPid -gt 0 -or $null -ne $api); ApiReady = ($null -ne $api); OwnerPid = $ownerPid; SafeToManage = $false; Reason = 'The launcher state file is invalid JSON.'; State = $null; ModelIds = $(if ($api) { $api.ModelIds } else { @() }) } }
    }

    $hasService = ($ownerPid -gt 0 -or $null -ne $api)
    if (-not $state) {
        return [pscustomobject]@{ Exists = $hasService; ApiReady = ($null -ne $api); OwnerPid = $ownerPid; SafeToManage = $false; Reason = 'No matching LocalAI launcher state record exists. This may be a manually started or externally managed server.'; State = $null; ModelIds = $(if ($api) { $api.ModelIds } else { @() }) }
    }

    $pidNumber = 0
    if ($state.PSObject.Properties.Name -contains 'ProcessId') { $pidNumber = [int]$state.ProcessId }
    $managed = ($state.PSObject.Properties.Name -contains 'ManagedByLauncher' -and [bool]$state.ManagedByLauncher)
    $details = Get-ProcessDetails -ProcessId $pidNumber
    $reason = ''
    $safe = $false
    if (-not $managed) { $reason = 'The state record does not identify this process as launcher-managed.' }
    elseif (-not $details) { $reason = 'The recorded process no longer exists.' }
    elseif (-not (Test-PathEquals -Actual ([string]$details.ExecutablePath) -Expected $exePath)) { $reason = 'The recorded PID executable does not match the configured KoboldCpp executable.' }
    elseif ([string]::IsNullOrWhiteSpace([string]$state.ModelFile)) { $reason = 'The state record does not contain the exact model file path.' }
    elseif ([System.IO.Path]::IsPathRooted([string]$state.ModelFile)) { $reason = 'The state record model path is not workspace-relative.' }
    else {
        $modelFull = [System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot ([string]$state.ModelFile)))
        $workspacePrefix = $WorkspaceRoot.TrimEnd('\') + '\'
        if (-not $modelFull.StartsWith($workspacePrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
            $reason = 'The recorded model path resolves outside the LocalAI workspace.'
        } else {
        $commandLine = [string]$details.CommandLine
        if ([string]::IsNullOrWhiteSpace($commandLine) -or $commandLine.IndexOf($modelFull, [System.StringComparison]::OrdinalIgnoreCase) -lt 0) {
            $reason = 'The process command line does not confirm the model path recorded by LocalAI.'
        } elseif ($ownerPid -gt 0 -and $ownerPid -ne $pidNumber -and -not (Test-ProcessDescendsFrom -ProcessId $ownerPid -AncestorProcessId $pidNumber)) {
            $reason = ('The configured port is owned by PID {0}, which is not the recorded model process or one of its child processes (PID {1}).' -f $ownerPid, $pidNumber)
        } else {
            $safe = $true
            if ($ownerPid -eq 0 -and $null -eq $api) { $reason = 'The launcher-managed process exists but its API is not listening yet.' }
            elseif ($ownerPid -gt 0 -and $ownerPid -ne $pidNumber) { $reason = 'The model process is verified and the port owner is a descendant in its process tree.' }
            else { $reason = 'Process path, command line, launcher state and port ownership checks passed.' }
        }
        }
    }

    return [pscustomobject]@{
        Exists = $hasService -or ($null -ne $details)
        ApiReady = ($null -ne $api)
        OwnerPid = $ownerPid
        SafeToManage = $safe
        Reason = $reason
        State = $state
        ProcessDetails = $details
        ModelIds = $(if ($api) { $api.ModelIds } else { @() })
    }
}

function Find-VerifiedRuntimeOnOtherPort {
    foreach ($candidateFile in @(Get-ChildItem -LiteralPath $stateRoot -Filter 'koboldcpp-port-*.json' -File -ErrorAction SilentlyContinue)) {
        if ([string]::Equals($candidateFile.FullName, $stateFile, [System.StringComparison]::OrdinalIgnoreCase)) { continue }
        try {
            $candidate = Get-Content -LiteralPath $candidateFile.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
            $candidatePort = [int]$candidate.Port
            $candidatePid = [int]$candidate.ProcessId
            if ($candidatePort -eq $port -or $candidatePid -le 0 -or -not [bool]$candidate.ManagedByLauncher) { continue }
            $details = Get-ProcessDetails -ProcessId $candidatePid
            if (-not $details -or -not (Test-PathEquals -Actual ([string]$details.ExecutablePath) -Expected $exePath)) { continue }
            $candidateModel = [System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot ([string]$candidate.ModelFile)))
            if ([string]::IsNullOrWhiteSpace([string]$details.CommandLine) -or $details.CommandLine.IndexOf($candidateModel, [System.StringComparison]::OrdinalIgnoreCase) -lt 0) { continue }
            return [pscustomobject]@{ Port = $candidatePort; ProcessId = $candidatePid; ModelFile = [string]$candidate.ModelFile }
        } catch { continue }
    }
    return $null
}

function Show-RuntimeStatus {
    $runtime = Get-CurrentRuntime
    Write-Host ''
    Write-Host 'KoboldCpp runtime status' -ForegroundColor Cyan
    Write-Host ('Endpoint: http://{0}:{1}' -f $hostAddress, $port)
    if (-not $runtime.Exists) {
        Write-Host 'Runtime: not running' -ForegroundColor DarkGray
    } else {
        if ($runtime.ApiReady) { Write-Host 'API: responding' -ForegroundColor Green }
        else { Write-Host 'API: not ready / not responding' -ForegroundColor Yellow }
        if ($runtime.State) {
            Write-Host ('Recorded model: {0}' -f [string]$runtime.State.ModelFile)
            Write-Host ('Recorded PID:   {0}' -f [string]$runtime.State.ProcessId)
        }
        if ((@($runtime.ModelIds)).Count -gt 0) { Write-Host ('API model ID:   {0}' -f ($runtime.ModelIds -join ', ')) }
        if ($runtime.OwnerPid -gt 0) { Write-Host ('Port owner PID: {0}' -f $runtime.OwnerPid) }
        if ($runtime.SafeToManage) { Write-Host 'Management:     verified launcher-managed process' -ForegroundColor Green }
        else { Write-Host 'Management:     NOT verified; stop/switch disabled' -ForegroundColor Red }
        Write-Host ('Verification:   {0}' -f $runtime.Reason) -ForegroundColor DarkGray
    }
    Write-Host ''
    [void](Read-Host 'Press Enter to return')
}

function Wait-ForPortRelease {
    param([int]$ProcessId, [int]$TimeoutSeconds)
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    while ($watch.Elapsed.TotalSeconds -lt $TimeoutSeconds) {
        $process = Get-Process -Id $ProcessId -ErrorAction SilentlyContinue
        $owner = Get-PortOwnerProcessId -LocalPort $port
        if (-not $process -and $owner -eq 0) { return $true }
        Start-Sleep -Seconds 1
    }
    return $false
}

function Stop-CurrentManagedRuntime {
    param([switch]$Quiet)
    $runtime = Get-CurrentRuntime
    if (-not $runtime.Exists) {
        if (-not $Quiet) { Write-Host 'No KoboldCpp runtime is currently detected.' -ForegroundColor DarkGray }
        return $true
    }
    if (-not $runtime.SafeToManage -or -not $runtime.State) {
        Write-Host 'Safety check failed. The Runtime Manager will not stop this process.' -ForegroundColor Red
        Write-Host $runtime.Reason -ForegroundColor DarkGray
        Write-RuntimeLog ('Refused stop: {0}' -f $runtime.Reason)
        return $false
    }

    $pidNumber = [int]$runtime.State.ProcessId
    $modelFile = [string]$runtime.State.ModelFile
    if (-not $Quiet) {
        Write-Host ('Current model: {0}' -f $modelFile) -ForegroundColor Yellow
        $answer = Read-Host ('Stop launcher-managed KoboldCpp process tree rooted at PID {0}? Open WebUI will remain running but temporarily lose its model backend. (Y/N)' -f $pidNumber)
        if ($answer -notmatch '^(?i)y$') { Write-Host 'Cancelled. The current model remains loaded.' -ForegroundColor DarkGray; return $false }
    }

    $recheck = Get-CurrentRuntime
    if (-not $recheck.SafeToManage -or -not $recheck.State -or
        [int]$recheck.State.ProcessId -ne $pidNumber -or
        -not [string]::Equals([string]$recheck.State.ModelFile, $modelFile, [System.StringComparison]::OrdinalIgnoreCase)) {
        Write-Host 'Ownership changed during shutdown preparation. No process was stopped.' -ForegroundColor Red
        Write-RuntimeLog ('Refused tree stop after revalidation mismatch. Original PID={0}; current reason={1}' -f $pidNumber, [string]$recheck.Reason)
        return $false
    }

    try { $treeSnapshot = @(Get-VerifiedProcessTreeSnapshot -RootProcessId $pidNumber) }
    catch {
        Write-Host ('Could not safely snapshot the KoboldCpp process tree. Nothing was stopped: {0}' -f $_.Exception.Message) -ForegroundColor Red
        Write-RuntimeLog ('Refused tree stop: process snapshot failed: {0}' -f $_.Exception.Message)
        return $false
    }
    $rootSnapshot = Get-ProcessSnapshotItem -Snapshot $treeSnapshot -ProcessId $pidNumber
    if (-not $rootSnapshot -or -not (Test-ProcessSnapshotIdentity -SnapshotItem $rootSnapshot)) {
        Write-Host 'The verified KoboldCpp root changed during process-tree capture. Nothing was stopped.' -ForegroundColor Red
        Write-RuntimeLog ('Refused tree stop: root identity did not match snapshot for PID {0}.' -f $pidNumber)
        return $false
    }

    $ownerBefore = Get-PortOwnerProcessId -LocalPort $port
    if ($ownerBefore -gt 0) {
        $ownerSnapshot = Get-ProcessSnapshotItem -Snapshot $treeSnapshot -ProcessId $ownerBefore
        if (-not $ownerSnapshot -or -not (Test-ProcessSnapshotIdentity -SnapshotItem $ownerSnapshot)) {
            Write-Host ('Port {0} is owned by PID {1}, which is not a verified member of the captured KoboldCpp process tree. No process was stopped.' -f $port, $ownerBefore) -ForegroundColor Red
            Write-RuntimeLog ('Refused tree stop: port owner PID {0} was not a verified process-tree member of root PID {1}.' -f $ownerBefore,$pidNumber)
            return $false
        }
    }

    Write-RuntimeLog ('Verified pre-shutdown process snapshot: root PID={0}; tracked process count={1}; port owner={2}; model={3}' -f $pidNumber,$treeSnapshot.Count,$ownerBefore,$modelFile)
    $taskkillPath = Join-Path $env:SystemRoot 'System32\taskkill.exe'
    if (-not (Test-Path -LiteralPath $taskkillPath -PathType Leaf)) {
        Write-Host 'Windows taskkill.exe was not found. No process was stopped.' -ForegroundColor Red
        Write-RuntimeLog 'Tree stop unavailable: taskkill.exe not found.'
        return $false
    }

    try {
        $killOutput = @(& $taskkillPath /PID ([string]$pidNumber) /T /F 2>&1)
        $killExitCode = $LASTEXITCODE
        foreach ($line in $killOutput) { if (-not [string]::IsNullOrWhiteSpace([string]$line)) { Write-RuntimeLog ('taskkill: {0}' -f [string]$line) } }
        Write-RuntimeLog ('Initial tree stop requested: root PID={0}; port owner before stop={1}; tracked processes={2}; taskkill exit={3}' -f $pidNumber,$ownerBefore,$treeSnapshot.Count,$killExitCode)
    } catch {
        Write-RuntimeLog ('taskkill invocation failed for verified PID {0}: {1}' -f $pidNumber,$_.Exception.Message)
    }

    # Allow normal process-tree termination to complete before using the
    # captured identities for any fallback action.
    Start-Sleep -Milliseconds 1200
    $remainingOwner = Get-PortOwnerProcessId -LocalPort $port
    $ownerItem = if ($remainingOwner -gt 0) { Get-ProcessSnapshotItem -Snapshot $treeSnapshot -ProcessId $remainingOwner } else { $null }
    if ($remainingOwner -gt 0 -and (-not $ownerItem -or -not (Test-ProcessSnapshotIdentity -SnapshotItem $ownerItem))) {
        $details = Get-ProcessDetails -ProcessId $remainingOwner
        Write-Host ('Port {0} is now owned by PID {1}, which does not match any verified pre-shutdown process identity. It will not be terminated.' -f $port,$remainingOwner) -ForegroundColor Red
        Write-Host ('Executable: {0}' -f [string]$(if ($details) { $details.ExecutablePath } else { '<unavailable>' })) -ForegroundColor DarkGray
        Write-RuntimeLog ('Refused fallback kill: port owner PID {0} does not match captured process tree. Executable={1}; commandLine={2}' -f $remainingOwner,[string]$(if ($details) { $details.ExecutablePath } else { '' }),[string]$(if ($details) { $details.CommandLine } else { '' }))
        return $false
    }

    # Recover any surviving captured descendants/root. Identity comparison
    # includes creation timestamp, executable path and full command line, so a
    # recycled PID is never treated as the original KoboldCpp child.
    Stop-VerifiedSnapshotSurvivors -Snapshot $treeSnapshot

    if (-not (Wait-ForProcessTreeAndPortRelease -Snapshot $treeSnapshot -TimeoutSeconds $shutdownTimeout)) {
        $remainingOwner = Get-PortOwnerProcessId -LocalPort $port
        $rootStillRunning = [bool](Test-ProcessSnapshotIdentity -SnapshotItem $rootSnapshot)
        $ownerDetails = if ($remainingOwner -gt 0) { Get-ProcessDetails -ProcessId $remainingOwner } else { $null }
        Write-Host 'The verified KoboldCpp process tree or listener did not fully release before the timeout. No replacement model will be started.' -ForegroundColor Red
        Write-Host ('Root PID {0} still running: {1}; port {2} owner: {3}' -f $pidNumber,$rootStillRunning,$port,$remainingOwner) -ForegroundColor DarkGray
        if ($ownerDetails) { Write-Host ('Port owner executable: {0}' -f [string]$ownerDetails.ExecutablePath) -ForegroundColor DarkGray }
        Write-Host 'The manager did not terminate any process whose identity was not captured and verified.' -ForegroundColor Yellow
        Write-RuntimeLog ('Verified tree shutdown timeout: root PID={0}; rootStillRunning={1}; port={2}; remainingOwner={3}; ownerCommandLine={4}' -f $pidNumber,$rootStillRunning,$port,$remainingOwner,[string]$(if ($ownerDetails) { $ownerDetails.CommandLine } else { '' }))
        return $false
    }

    if (Test-Path -LiteralPath $stateFile -PathType Leaf) { Remove-Item -LiteralPath $stateFile -Force }
    Write-Host 'KoboldCpp process tree stopped and port released.' -ForegroundColor Green
    Write-RuntimeLog ('Stopped verified process tree rooted at PID {0}; {1} captured processes exited; port {2} released; state record removed.' -f $pidNumber,$treeSnapshot.Count,$port)
    return $true
}

function Get-OrCreateKoboldLaunchProfile {
    param(
        [Parameter(Mandatory=$true)][string]$ModelFile,
        [Parameter(Mandatory=$true)][string]$FullModelPath
    )
    $profileRoot = Join-Path $WorkspaceRoot 'Config\ModelProfiles\KoboldCpp'
    if (-not (Test-Path -LiteralPath $profileRoot -PathType Container)) {
        New-Item -ItemType Directory -Path $profileRoot -Force | Out-Null
    }

    $normalizedTarget = $ModelFile.Replace('/','\').TrimStart('\')
    $exactMatches = New-Object System.Collections.ArrayList
    foreach ($candidateFile in @(Get-ChildItem -LiteralPath $profileRoot -Filter '*.json' -File | Sort-Object Name)) {
        try {
            $candidate = Get-Content -LiteralPath $candidateFile.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
        } catch {
            Write-RuntimeLog ('Skipped unreadable unrelated launch profile during exact-model lookup: {0}; {1}' -f $candidateFile.FullName,$_.Exception.Message)
            continue
        }
        if ($candidate.PSObject.Properties.Name -contains 'ModelFile') {
            $candidateModelFile = ([string]$candidate.ModelFile).Replace('/','\').TrimStart('\')
            if ([string]::Equals($candidateModelFile,$normalizedTarget,[System.StringComparison]::OrdinalIgnoreCase)) {
                [void]$exactMatches.Add($candidateFile.FullName)
            }
        }
    }
    if ($exactMatches.Count -gt 1) {
        throw ('More than one KoboldCpp launch profile points to the exact target model {0}. Remove the duplicate profiles before running a pipeline.' -f $ModelFile)
    }
    if ($exactMatches.Count -eq 1) { return [string]$exactMatches[0] }

    $stem = [System.IO.Path]::GetFileNameWithoutExtension($FullModelPath)
    $safe = $stem -replace '[^A-Za-z0-9_-]', '_'
    $canonicalPath = Join-Path $profileRoot ($safe + '.json')
    if (Test-Path -LiteralPath $canonicalPath -PathType Leaf) {
        throw ('The expected launch profile already exists but does not identify the exact requested model: {0}. It was not overwritten.' -f $canonicalPath)
    }

    # These are the same starter values used by KoboldCpp\run.ps1 New-DefaultProfile.
    # The profile is created only for an existing, uniquely resolved GGUF target.
    $defaultProfile = [ordered]@{
        ModelFile = $normalizedTarget
        VisionProjectorFile = ''
        Backend = 'Vulkan'
        ContextSize = 4096
        GpuLayers = -1
        Port = $port
        Host = $hostAddress
        LaunchBrowser = $true
        Threads = $null
        Notes = 'Starter profile automatically generated by Runtime Manager using the same defaults as the LocalAI KoboldCpp module. Not benchmarked for this model. Review ContextSize, Backend, GPU layers and projector settings before repeated use.'
    }
    $defaultProfile | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $canonicalPath -Encoding UTF8
    Write-RuntimeLog ('Created missing KoboldCpp starter launch profile for exact target model: {0}; path={1}' -f $normalizedTarget,$canonicalPath)
    Write-Host ('Created a default KoboldCpp launch profile for this model: {0}' -f $canonicalPath) -ForegroundColor Yellow
    Write-Host 'Defaults: Vulkan, 4096 context, AutoFit GPU layers (-1). Review this profile after the first successful load.' -ForegroundColor DarkGray
    return $canonicalPath
}

function Test-TargetModelFile {
    param([Parameter(Mandatory=$true)][string]$ModelFile)
    if ([string]::IsNullOrWhiteSpace($ModelFile) -or [System.IO.Path]::IsPathRooted($ModelFile)) { throw 'A non-empty workspace-relative ModelFile is required.' }
    $modelRootRelative = [string](Get-OptionalValue -Object $launcherConfig -Name 'ModelRoot' -Default 'Models\GGUF')
    $modelRootPath = [System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot $modelRootRelative))
    $targetPath = [System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot $ModelFile))
    $rootPrefix = $modelRootPath.TrimEnd('\') + '\'
    if (-not $targetPath.StartsWith($rootPrefix, [System.StringComparison]::OrdinalIgnoreCase)) { throw 'Target model must be inside the configured GGUF model directory.' }
    if (-not (Test-Path -LiteralPath $targetPath -PathType Leaf)) { throw ('Target GGUF not found: {0}' -f $targetPath) }
    $launchProfilePath = Get-OrCreateKoboldLaunchProfile -ModelFile $ModelFile -FullModelPath $targetPath
    $launchProfile = Get-JsonConfig -Path $launchProfilePath -Label 'KoboldCpp model launch profile'
    if (-not [string]::Equals([string]$launchProfile.ModelFile, $ModelFile, [System.StringComparison]::OrdinalIgnoreCase)) { throw 'KoboldCpp launch profile ModelFile does not exactly match the requested pipeline model.' }
    if ([int]$launchProfile.Port -ne $port) { throw ('Target model profile uses port {0}, but Runtime Manager is configured for port {1}. No process was changed.' -f [int]$launchProfile.Port, $port) }
    if ([string]$launchProfile.Host -notin @('127.0.0.1','localhost')) { throw 'Target model launch profile must use a loopback host.' }
    return [pscustomobject]@{ ModelFile=$ModelFile; FullPath=$targetPath; ProfilePath=$launchProfilePath; LaunchProfile=$launchProfile }
}

function Start-OrSwitchModel {
    param([string]$TargetModelFile = '', [switch]$Quiet, [int]$ContextSizeOverride=0)
    $targetInfo = $null
    if (-not [string]::IsNullOrWhiteSpace($TargetModelFile)) { $targetInfo = Test-TargetModelFile -ModelFile $TargetModelFile }
    if ($null -ne $targetInfo -and $ContextSizeOverride -gt 0) {
        if ($ContextSizeOverride -lt 256 -or $ContextSizeOverride -gt [int]$targetInfo.LaunchProfile.ContextSize) { throw 'Temporary benchmark context must be between 256 and the original profile ContextSize; permanent model profiles are not modified.' }
    }
    $expectedContext = if($ContextSizeOverride -gt 0){[int]$ContextSizeOverride}elseif($targetInfo){[int]$targetInfo.LaunchProfile.ContextSize}else{0}

    $runtime = Get-CurrentRuntime
    $sameTarget = ($targetInfo -and $runtime.State -and [string]::Equals([string]$runtime.State.ModelFile, $TargetModelFile, [System.StringComparison]::OrdinalIgnoreCase))
    $sameContext = ($sameTarget -and $null -ne $runtime.State.PSObject.Properties['ContextSize'] -and [int]$runtime.State.ContextSize -eq $expectedContext)
    if ($sameTarget -and $runtime.ApiReady -and $runtime.SafeToManage -and $sameContext) {
        Write-RuntimeLog ('Requested model already loaded and verified: {0}' -f $TargetModelFile)
        return $true
    }
    if ($runtime.Exists) {
        if (-not $runtime.SafeToManage) {
            Write-Host 'A server or process already exists, but its ownership could not be verified.' -ForegroundColor Red
            Write-Host $runtime.Reason -ForegroundColor DarkGray
            Write-Host 'Nothing was stopped. Close the unmanaged instance manually before a pipeline can switch models.' -ForegroundColor Yellow
            Write-RuntimeLog ('Refused pipeline/model switch: {0}' -f $runtime.Reason)
            return $false
        }
        if (-not ($sameTarget -and $sameContext)) {
            if (-not (Stop-CurrentManagedRuntime -Quiet:$Quiet)) { return $false }
        }
    } elseif (Test-Path -LiteralPath $stateFile -PathType Leaf) {
        try {
            $stale = Get-Content -LiteralPath $stateFile -Raw -Encoding UTF8 | ConvertFrom-Json
            $stalePid = [int]$stale.ProcessId
            if ((-not (Get-Process -Id $stalePid -ErrorAction SilentlyContinue)) -and (Get-PortOwnerProcessId -LocalPort $port) -eq 0) {
                Remove-Item -LiteralPath $stateFile -Force
                Write-RuntimeLog ('Removed stale state record for PID {0}.' -f $stalePid)
            }
        } catch {
            Write-Host 'A stale or unreadable state file exists. It was not removed automatically.' -ForegroundColor Yellow
            Write-RuntimeLog 'Refused model launch because the state file is stale or unreadable.'
            return $false
        }
    }

    if (-not (Test-Path -LiteralPath $koboldModule -PathType Leaf)) { throw ('KoboldCpp module not found: {0}' -f $koboldModule) }
    $koboldScript = Get-Content -LiteralPath $koboldModule -Raw -Encoding UTF8
    if ($koboldScript -notmatch '\[switch\]\s*\$CoordinatorMode' -or $koboldScript -notmatch '\$TargetModelFile') {
        throw 'The installed KoboldCpp module lacks exact-target CoordinatorMode support. Apply the multi-model pipeline update first.'
    }
    if (-not (Test-Path -LiteralPath $exePath -PathType Leaf)) { throw ('KoboldCpp executable not found: {0}' -f $exePath) }

    if (-not ($sameTarget -and $sameContext -and $runtime.Exists -and $runtime.SafeToManage)) {
        Write-Host ''
        if ($targetInfo) { Write-Host ('Loading exact pipeline model: {0}' -f $TargetModelFile) -ForegroundColor Cyan }
        else { Write-Host 'Opening the existing KoboldCpp model selector.' -ForegroundColor Cyan; Write-Host 'Select the GGUF to load.' -ForegroundColor DarkGray }
        Write-RuntimeLog ('Invoking KoboldCpp selector; target={0}' -f $TargetModelFile)
        if ($targetInfo) {
            & $koboldModule -WorkspaceRoot $WorkspaceRoot -ModuleRoot (Split-Path -Parent $koboldModule) -CoordinatorMode -TargetModelFile $TargetModelFile -ContextSizeOverride $ContextSizeOverride
        } else {
            & $koboldModule -WorkspaceRoot $WorkspaceRoot -ModuleRoot (Split-Path -Parent $koboldModule) -CoordinatorMode
        }
    }

    $deadline = [DateTime]::UtcNow.AddSeconds($startupTimeout)
    $lastNotice = -1
    while ([DateTime]::UtcNow -lt $deadline) {
        $current = Get-CurrentRuntime
        if ($current.ApiReady -and $current.SafeToManage -and $current.State) {
            if ($targetInfo -and -not [string]::Equals([string]$current.State.ModelFile, $TargetModelFile, [System.StringComparison]::OrdinalIgnoreCase)) {
                Write-RuntimeLog ('Target verification mismatch. Requested={0}; actual={1}' -f $TargetModelFile, [string]$current.State.ModelFile)
                Write-Host 'The model that became ready does not match the exact model requested by this pipeline. The pipeline will stop.' -ForegroundColor Red
                return $false
            }
            Write-Host ''
            Write-Host 'Model loaded and verified.' -ForegroundColor Green
            Write-Host ('GGUF: {0}' -f [string]$current.State.ModelFile)
            if($null -eq $current.State.PSObject.Properties['ContextSize'] -or [int]$current.State.ContextSize -ne $expectedContext){Write-RuntimeLog ('Context verification mismatch. Expected={0}; actual={1}' -f $expectedContext,[string]$current.State.ContextSize);Write-Host 'Temporary benchmark context verification failed.' -ForegroundColor Red;return $false}
            Write-Host ('API model ID: {0}' -f ($current.ModelIds -join ', '))
            Write-Host ('PID: {0}; port: {1}' -f [string]$current.State.ProcessId, $port)
            Write-RuntimeLog ('Model ready: {0}; model ID={1}; PID={2}' -f [string]$current.State.ModelFile, ($current.ModelIds -join ','), [string]$current.State.ProcessId)
            if (-not $Quiet) { Write-Host 'Open WebUI can remain running. Refresh its browser tab if the new model does not immediately appear.' -ForegroundColor DarkGray; [void](Read-Host 'Press Enter to return') }
            return $true
        }
        $owner = Get-PortOwnerProcessId -LocalPort $port
        $recordExists = Test-Path -LiteralPath $stateFile -PathType Leaf
        if (-not $recordExists) {
            $otherPort = Find-VerifiedRuntimeOnOtherPort
            if ($otherPort) { Write-Host ('A verified KoboldCpp instance is running on port {0}, not configured port {1}.' -f $otherPort.Port, $port) -ForegroundColor Yellow; Write-RuntimeLog ('Detected verified KoboldCpp on other port {0}.' -f $otherPort.Port); return $false }
            if ($owner -gt 0) { Write-Host ('Port {0} is occupied by PID {1}, without a matching launcher state record. No process was changed.' -f $port, $owner) -ForegroundColor Red; Write-RuntimeLog ('Port {0} held by PID {1} without state record.' -f $port, $owner); return $false }
            Write-Host 'No model launch was recorded. The selection may have been cancelled or launch may have failed.' -ForegroundColor Yellow
            Write-RuntimeLog 'Model selector returned without state record.'
            return $false
        }
        if ($owner -gt 0 -and -not $current.SafeToManage) { Write-Host ('Port ownership could not be verified: {0}' -f $current.Reason) -ForegroundColor Red; Write-RuntimeLog ('Port ownership verification failed: {0}' -f $current.Reason); return $false }
        if ($recordExists -and $owner -eq 0 -and $null -eq $current.State) { Write-Host 'State file is unreadable; left untouched.' -ForegroundColor Red; return $false }
        if ($recordExists -and $owner -eq 0 -and $current.State) {
            $recordedPid = [int]$current.State.ProcessId
            if (-not (Get-Process -Id $recordedPid -ErrorAction SilentlyContinue)) { Remove-Item -LiteralPath $stateFile -Force; Write-RuntimeLog ('Model process PID {0} exited before API readiness.' -f $recordedPid); return $false }
        }
        $elapsed = [int]($startupTimeout - ($deadline - [DateTime]::UtcNow).TotalSeconds)
        if (($elapsed - $lastNotice) -ge 15) { Write-Host ('Waiting for KoboldCpp model readiness... {0}/{1} seconds' -f $elapsed, $startupTimeout) -ForegroundColor DarkGray; $lastNotice = $elapsed }
        Start-Sleep -Seconds $pollInterval
    }
    Write-Host 'Startup timeout. The Runtime Manager will not kill the process automatically.' -ForegroundColor Red
    Write-RuntimeLog ('Startup timeout after {0} seconds.' -f $startupTimeout)
    return $false
}

function Open-RuntimeLogs {
    if (-not (Test-Path -LiteralPath $logRoot -PathType Container)) { New-Item -ItemType Directory -Path $logRoot -Force | Out-Null }
    Start-Process -FilePath 'explorer.exe' -ArgumentList ('"' + $logRoot + '"') | Out-Null
}

if (-not $LibraryMode) {
while ($true) {
    Clear-Host
    Write-Host '============================================================' -ForegroundColor DarkCyan
    Write-Host '                   MODEL RUNTIME MANAGER' -ForegroundColor Cyan
    Write-Host '============================================================' -ForegroundColor DarkCyan
    Write-Host ('KoboldCpp endpoint: http://{0}:{1}' -f $hostAddress, $port) -ForegroundColor DarkGray
    $runtime = Get-CurrentRuntime
    if ($runtime.ApiReady -and $runtime.SafeToManage -and $runtime.State) {
        Write-Host ('Loaded: {0}' -f [string]$runtime.State.ModelFile) -ForegroundColor Green
    } elseif ($runtime.Exists) {
        Write-Host 'Runtime detected, but management is not verified.' -ForegroundColor Yellow
    } else {
        Write-Host 'No active KoboldCpp runtime detected.' -ForegroundColor DarkGray
    }
    Write-Host ''
    Write-Host '  1. Load a model / switch the loaded model'
    Write-Host '  2. Show runtime status and ownership checks'
    Write-Host '  3. Unload the active model'
    Write-Host '  4. Open Runtime Manager logs'
    Write-Host '  0. Return to main launcher'
    Write-Host ''
    $choice = Read-Host 'Select an option'
    try {
        switch ($choice) {
            '1' { [void](Start-OrSwitchModel) }
            '2' { Show-RuntimeStatus }
            '3' { [void](Stop-CurrentManagedRuntime); [void](Read-Host 'Press Enter to return') }
            '4' { Open-RuntimeLogs }
            '0' { return }
            default { Write-Host 'Invalid selection.' -ForegroundColor Yellow; Start-Sleep -Milliseconds 700 }
        }
    } catch {
        Write-RuntimeLog ('Runtime Manager error: {0}' -f $_.Exception.Message)
        Write-Host ('Runtime Manager error: {0}' -f $_.Exception.Message) -ForegroundColor Red
        [void](Read-Host 'Press Enter to return')
    }
}
}
```

### `Launcher\Engine\PipelineEngine.ps1`
```powershell
# LocalAI Pipeline Engine v0.10.0
# Windows PowerShell 5.1 compatible. Serial execution; stage-specific model switching uses Runtime Manager.
function Get-LocalAIJsonFile {
    param([Parameter(Mandatory=$true)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw ('Required JSON file not found: {0}' -f $Path) }
    try { return (Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json) }
    catch { throw ('Invalid JSON in {0}: {1}' -f $Path, $_.Exception.Message) }
}
function Get-LocalAIActiveModel {
    param([Parameter(Mandatory=$true)][string]$BaseUrl)
    $uri=$BaseUrl.TrimEnd('/')+'/models'
    try { $result=Invoke-RestMethod -Uri $uri -Method Get -TimeoutSec 15 }
    catch { throw ('Cannot query KoboldCpp at {0}. Start the model server first. Details: {1}' -f $uri,$_.Exception.Message) }
    if ($null -eq $result.data -or @($result.data).Count -eq 0) { throw ('KoboldCpp returned no models at {0}.' -f $uri) }
    $modelId=[string]$result.data[0].id
    if ([string]::IsNullOrWhiteSpace($modelId)) { throw 'KoboldCpp returned a model entry without an id.' }
    return $modelId
}
function Get-LocalAIActiveModelContext {
    param([Parameter(Mandatory=$true)][string]$WorkspaceRoot,[Parameter(Mandatory=$true)][string]$BaseUrl,[Parameter(Mandatory=$true)][int]$Port)
    $modelId=Get-LocalAIActiveModel -BaseUrl $BaseUrl
    $statePath=Join-Path $WorkspaceRoot ('Launcher\State\koboldcpp-port-{0}.json' -f $Port)
    if (-not (Test-Path -LiteralPath $statePath -PathType Leaf)) {
        throw ('Cannot safely identify the GGUF behind API model id "{0}". Launch the model through LocalAI > KoboldCpp so the launcher records its exact model file. No generation settings were applied.' -f $modelId)
    }
    $state=Get-LocalAIJsonFile -Path $statePath
    if (-not $state.ModelFile -or [string]::IsNullOrWhiteSpace([string]$state.ModelFile)) { throw 'KoboldCpp state file has no ModelFile. Restart the model through the LocalAI KoboldCpp module.' }
    if ($state.Port -and [int]$state.Port -ne $Port) { throw 'KoboldCpp state file port does not match the configured API port.' }
    if ($state.ProcessId) {
        $proc=Get-Process -Id ([int]$state.ProcessId) -ErrorAction SilentlyContinue
        if (-not $proc) { throw 'The process recorded for the active KoboldCpp model is no longer running. Restart it through LocalAI.' }
    }
    return [pscustomobject]@{ ModelId=$modelId; ModelFile=[string]$state.ModelFile; StatePath=$statePath; ProcessId=[int]$state.ProcessId; Port=$Port }
}
function Get-LocalAIModelProfileDefinitionById {
    param([Parameter(Mandatory=$true)][string]$WorkspaceRoot,[Parameter(Mandatory=$true)][string]$ProfileId)
    $root=Join-Path $WorkspaceRoot 'Config\GenerationProfiles\KoboldCpp'
    if (-not (Test-Path -LiteralPath $root -PathType Container)) { throw ('Model generation profile folder not found: {0}' -f $root) }
    $profileHits=New-Object System.Collections.ArrayList
    foreach ($file in @(Get-ChildItem -LiteralPath $root -Filter '*.json' -File | Sort-Object Name)) {
        $candidate=Get-LocalAIJsonFile -Path $file.FullName
        if ([string]::Equals([string]$candidate.Id,$ProfileId,[System.StringComparison]::OrdinalIgnoreCase)) {
            [void]$profileHits.Add([pscustomobject]@{Profile=$candidate;Path=$file.FullName})
        }
    }
    if (($profileHits).Count -eq 0) { throw ('No generation profile has Id "{0}".' -f $ProfileId) }
    if (($profileHits).Count -gt 1) { throw ('More than one generation profile has Id "{0}". Profile IDs must be unique.' -f $ProfileId) }
    return $profileHits[0]
}
function Resolve-LocalAIModelFileForProfile {
    param([Parameter(Mandatory=$true)][string]$WorkspaceRoot,[Parameter(Mandatory=$true)]$ProfileDefinition)
    $profile=$ProfileDefinition.Profile
    if (-not [string]::IsNullOrWhiteSpace([string]$profile.ModelFile)) { return [string]$profile.ModelFile }
    $launcherConfigPath=Join-Path $WorkspaceRoot 'Config\Launcher.json'
    $launcherConfig=Get-LocalAIJsonFile -Path $launcherConfigPath
    $modelRootRelative='Models\GGUF'
    if ($launcherConfig.PSObject.Properties.Name -contains 'ModelRoot' -and -not [string]::IsNullOrWhiteSpace([string]$launcherConfig.ModelRoot)) { $modelRootRelative=[string]$launcherConfig.ModelRoot }
    $modelRoot=[System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot $modelRootRelative))
    if (-not (Test-Path -LiteralPath $modelRoot -PathType Container)) { throw ('Configured model directory not found: {0}' -f $modelRoot) }
    $patterns=@($profile.ModelFilePatterns | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
    if ((@($patterns)).Count -eq 0) { throw ('Profile {0} has no ModelFile or ModelFilePatterns for automatic model-file resolution.' -f $profile.Id) }
    $ggufMatches=New-Object System.Collections.ArrayList
    foreach ($file in @(Get-ChildItem -LiteralPath $modelRoot -Filter '*.gguf' -File -Recurse | Sort-Object FullName)) {
        foreach ($pattern in $patterns) {
            if ($file.Name -like [string]$pattern) { [void]$ggufMatches.Add($file); break }
        }
    }
    if ($ggufMatches.Count -eq 0) { throw ('No GGUF file in {0} matches profile {1} patterns: {2}' -f $modelRoot,$profile.Id,($patterns -join '; ')) }
    if ($ggufMatches.Count -gt 1) {
        $found=@($ggufMatches | ForEach-Object { $_.FullName }) -join [Environment]::NewLine
        throw ('Profile {0} matched more than one GGUF. Set an exact ModelFile in its generation profile or in the pipeline stage:`n{1}' -f $profile.Id,$found)
    }
    $workspaceFull=[System.IO.Path]::GetFullPath($WorkspaceRoot).TrimEnd('\')+'\'
    $full=[System.IO.Path]::GetFullPath($ggufMatches[0].FullName)
    if (-not $full.StartsWith($workspaceFull,[System.StringComparison]::OrdinalIgnoreCase)) { throw 'Resolved GGUF path unexpectedly falls outside the LocalAI workspace.' }
    return $full.Substring($workspaceFull.Length).Replace('/','\')
}
function Get-LocalAIModelGenerationProfile {
    param([Parameter(Mandatory=$true)][string]$WorkspaceRoot,[Parameter(Mandatory=$true)]$ModelContext)
    $root=Join-Path $WorkspaceRoot 'Config\GenerationProfiles\KoboldCpp'
    if (-not (Test-Path -LiteralPath $root -PathType Container)) { throw ('Model-specific generation profile folder not found: {0}' -f $root) }
    $exact=@(); $candidateMatches=@()
    foreach ($file in @(Get-ChildItem -LiteralPath $root -Filter '*.json' -File | Sort-Object Name)) {
        $p=Get-LocalAIJsonFile -Path $file.FullName
        if ($p.ModelFile -and [string]::Equals([string]$p.ModelFile,[string]$ModelContext.ModelFile,[System.StringComparison]::OrdinalIgnoreCase)) { $exact+= [pscustomobject]@{Profile=$p;Path=$file.FullName}; continue }
        foreach ($wild in @($p.ModelFilePatterns)) { if (-not [string]::IsNullOrWhiteSpace([string]$wild) -and ([string]$ModelContext.ModelFile -like [string]$wild)) { $candidateMatches+= [pscustomobject]@{Profile=$p;Path=$file.FullName}; break } }
    }
    if ((@($exact)).Count -gt 0) { $candidateMatches=$exact }
    if ((@($candidateMatches)).Count -eq 0) { throw ('No generation profile matches active model file: {0}. Create a model-specific profile; the runner will not use global defaults.' -f $ModelContext.ModelFile) }
    if ((@($candidateMatches)).Count -gt 1) { throw ('More than one generation profile matches {0}. Make ModelFile/ModelFilePatterns unique.' -f $ModelContext.ModelFile) }
    $profile=$candidateMatches[0].Profile
    if (-not $profile.ReadyForGeneration) { throw ('The profile for {0} is not ready for generation. Reason: {1}' -f $profile.Name,$profile.ProfileNotes) }
    if (@($profile.Presets).Count -ne 4) { throw ('Profile {0} must define exactly four conceptual presets.' -f $profile.Name) }
    return [pscustomobject]@{ Profile=$profile; Path=$candidateMatches[0].Path }
}
function Get-LocalAIPreset {
    param([Parameter(Mandatory=$true)]$ModelProfile,[Parameter(Mandatory=$true)][string]$PresetId)
    $match=@($ModelProfile.Presets | Where-Object { ([string]$_.Id -ieq $PresetId) -or ([string]$_.Name -ieq $PresetId) } | Select-Object -First 1)
    if ((@($match)).Count -eq 0) { throw ('Preset {0} is not defined for model profile {1}.' -f $PresetId,$ModelProfile.Name) }
    $preset=$match[0]
    if ([string]$preset.Status -eq 'NotConfigured') { throw ('Preset {0} for {1} is not configured: {2}' -f $preset.Name,$ModelProfile.Name,$preset.Notes) }
    if ($null -eq $preset.Parameters) { throw ('Preset {0} has no Parameters object.' -f $preset.Id) }
    $allowed=@('temperature','top_p','top_k','min_p','rep_pen','rep_pen_range','presence_penalty','frequency_penalty')
    foreach ($prop in $preset.Parameters.PSObject.Properties) {
        if ($allowed -notcontains $prop.Name) { throw ('Unsupported sampler field "{0}" in {1}/{2}.' -f $prop.Name,$ModelProfile.Id,$preset.Id) }
        $v=[double]$prop.Value
        switch ($prop.Name) {
            'temperature' { if ($v -lt 0 -or $v -gt 2) { throw 'Temperature must be between 0 and 2.' } }
            'top_p' { if ($v -le 0 -or $v -gt 1) { throw 'top_p must be greater than 0 and at most 1.' } }
            'top_k' { if ($v -lt 0) { throw 'top_k cannot be negative.' } }
            'min_p' { if ($v -lt 0 -or $v -gt 1) { throw 'min_p must be between 0 and 1.' } }
            'rep_pen' { if ($v -le 0) { throw 'rep_pen must be greater than zero.' } }
            'rep_pen_range' { if ($v -lt 0) { throw 'rep_pen_range cannot be negative.' } }
            'presence_penalty' { if ($v -lt -2 -or $v -gt 2) { throw 'presence_penalty must be between -2 and 2.' } }
            'frequency_penalty' { if ($v -lt -2 -or $v -gt 2) { throw 'frequency_penalty must be between -2 and 2.' } }
        }
    }
    if ((@($preset.Parameters.PSObject.Properties)).Count -eq 0) { throw ('Preset {0} has no sampler values configured.' -f $preset.Id) }
    return $preset
}
function Invoke-LocalAIChatCompletion {
    param([Parameter(Mandatory=$true)][string]$BaseUrl,[Parameter(Mandatory=$true)][string]$ModelId,[Parameter(Mandatory=$true)][string]$SystemPrompt,[Parameter(Mandatory=$true)][string]$UserPrompt,[Parameter(Mandatory=$true)]$Preset,[Parameter(Mandatory=$true)]$ModelProfile,[int]$MaxTokens=768,[int]$TimeoutSeconds=3600,[string]$ApiKey='', [int]$SafetyMarginTokens=192,[int]$MinimumOutputTokens=192,[switch]$RequireFullOutputBudget)
    if ($MaxTokens -lt 1 -or $MaxTokens -gt 32768) { throw 'MaxTokens must be between 1 and 32768.' }
    if ([string]::IsNullOrWhiteSpace($UserPrompt)) { throw 'The user prompt cannot be empty.' }
    $messages=@()
    if ([string]$ModelProfile.SystemPromptPolicy -eq 'UserMessageOnly') {
        $combined=([string]$SystemPrompt + "`n`n" + [string]$UserPrompt).Trim()
        $messages=@(@{role='user';content=$combined})
    } else {
        $messages=@(@{role='system';content=$SystemPrompt},@{role='user';content=$UserPrompt})
    }
    $contextLimit=Get-LocalAIKoboldContextLimit -BaseUrl $BaseUrl
    $promptTokens=Get-LocalAIKoboldMessageTokenCount -BaseUrl $BaseUrl -Messages $messages
    $budgetPlan=Get-LocalAIOutputBudgetPlan -ContextLimitTokens $contextLimit -PromptTokens $promptTokens -SafetyMarginTokens $SafetyMarginTokens -RequestedMaxTokens $MaxTokens -MinimumOutputTokens $MinimumOutputTokens
    $availableOutput=[int]$budgetPlan.AvailableOutputTokens
    $appliedMaxTokens=[int]$budgetPlan.AppliedMaxTokens
    if ($RequireFullOutputBudget -and $appliedMaxTokens -lt $MaxTokens) {
        $strictError=[System.InvalidOperationException]::new(('Strict benchmark budget rejected before dispatch: prompt={0}; requested output={1}; available output={2}; context={3}; safety margin={4}. No generation request was sent.' -f $promptTokens,$MaxTokens,$availableOutput,$contextLimit,$SafetyMarginTokens))
        $strictError.Data['StrictBudgetPreflight']=[pscustomobject]@{PromptTokens=$promptTokens;RequestedMaxTokens=$MaxTokens;AvailableOutputTokens=$availableOutput;AppliedMaxTokens=$appliedMaxTokens;ContextLimitTokens=$contextLimit;SafetyMarginTokens=$SafetyMarginTokens;GenerationDispatched=$false}
        throw $strictError
    }
    if ($appliedMaxTokens -lt $MaxTokens) {
        Write-Host ('Context manager reduced output budget from {0} to {1} tokens (prompt {2}/{3}; safety margin {4}).' -f $MaxTokens,$appliedMaxTokens,$promptTokens,$contextLimit,$SafetyMarginTokens) -ForegroundColor Yellow
    }
    $body=[ordered]@{model=$ModelId;messages=$messages;max_tokens=[int]$appliedMaxTokens;stream=$false}
    foreach ($prop in $Preset.Parameters.PSObject.Properties) { $body[$prop.Name]=$prop.Value }
    $json=$body | ConvertTo-Json -Depth 30 -Compress
    $jsonBytes=ConvertTo-LocalAIUtf8JsonBytes -Json $json
    $headers=@{}; if (-not [string]::IsNullOrWhiteSpace($ApiKey)) { $headers['Authorization']='Bearer '+$ApiKey }
    $uri=$BaseUrl.TrimEnd('/')+'/chat/completions'
    try {
        if ((@($headers.Keys)).Count -gt 0) { $response=Invoke-RestMethod -Uri $uri -Method Post -Headers $headers -ContentType 'application/json; charset=utf-8' -Body $jsonBytes -TimeoutSec $TimeoutSeconds }
        else { $response=Invoke-RestMethod -Uri $uri -Method Post -ContentType 'application/json; charset=utf-8' -Body $jsonBytes -TimeoutSec $TimeoutSeconds }
    } catch {
        $details=Get-LocalAIHttpFailureDetails -Exception $_.Exception
        $message='Chat completion request failed at {0}: {1}' -f $uri,$_.Exception.Message
        if (-not [string]::IsNullOrWhiteSpace([string]$details.Status)) { $message += ' (HTTP '+$details.Status+')' }
        if (-not [string]::IsNullOrWhiteSpace([string]$details.Body)) { $message += ' Response body: '+$details.Body }
        $wrapped=[System.Exception]::new($message,$_.Exception)
        $wrapped.Data['Request']=$body; $wrapped.Data['RequestJson']=$json; $wrapped.Data['HttpStatus']=$details.Status; $wrapped.Data['ResponseBody']=$details.Body; $wrapped.Data['PromptTokens']=$promptTokens; $wrapped.Data['ContextLimitTokens']=$contextLimit; $wrapped.Data['SafetyMarginTokens']=$SafetyMarginTokens; $wrapped.Data['RequestedMaxTokens']=$MaxTokens; $wrapped.Data['AppliedMaxTokens']=$appliedMaxTokens
        throw $wrapped
    }
    if ($null -eq $response.choices -or (@($response.choices)).Count -eq 0) { throw 'KoboldCpp returned no completion choices.' }
    $choice=$response.choices[0]
    $message=$choice.message
    $content=[string]$message.content
    $reasoning=''; $reasoningSource=''
    if ($null -ne $message) {
        foreach ($fieldName in @('reasoning_content','reasoning','thinking')) {
            if ($message.PSObject.Properties.Name -contains $fieldName) {
                $candidate=[string]$message.$fieldName
                if (-not [string]::IsNullOrWhiteSpace($candidate)) { $reasoning=$candidate; $reasoningSource='API message '+$fieldName+' field'; break }
            }
        }
    }
    if ([string]::IsNullOrWhiteSpace($reasoning)) {
        $thinkMatch=[regex]::Match($content,'(?is)<think>(.*?)</think>')
        if ($thinkMatch.Success) {
            $reasoning=$thinkMatch.Groups[1].Value.Trim()
            $content=($content.Remove($thinkMatch.Index,$thinkMatch.Length)).Trim()
            $reasoningSource='Extracted closed <think> block from message content'
        } else {
            $openThink=[regex]::Match($content,'(?is)<think>(.*)$')
            if ($openThink.Success -and [string]$choice.finish_reason -eq 'length') {
                $reasoning=$openThink.Groups[1].Value.Trim(); $content=''
                $reasoningSource='Extracted unclosed <think> block; generation ended at token limit'
            }
        }
    }
    $finishReason=[string]$choice.finish_reason
    $completionTokens=$null
    $completionTokenSource='Unavailable'
    try {
        if ($null -ne $response.usage -and $null -ne $response.usage.completion_tokens) {
            $candidateCompletionTokens=[int]$response.usage.completion_tokens
            if ($candidateCompletionTokens -ge 0) { $completionTokens=$candidateCompletionTokens;$completionTokenSource='ResponseUsage' }
        }
    } catch { }
    $wasTruncated=($finishReason -eq 'length' -or ($null -ne $completionTokens -and $completionTokens -gt 0 -and $completionTokens -ge $appliedMaxTokens))
    if ([string]::IsNullOrWhiteSpace($content) -and -not $wasTruncated) { throw 'KoboldCpp returned an empty assistant message. Check model console and model-specific sampler settings.' }
    return [pscustomobject]@{
        Request=$body;Response=$response;Text=$content;ReasoningText=$reasoning;ReasoningSource=$reasoningSource;Model=$ModelId;PresetId=[string]$Preset.Id
        PromptTokens=[int]$promptTokens;PromptTokenSource='KoboldCppTokenCountPreflight';ContextLimitTokens=[int]$contextLimit;SafetyMarginTokens=[int]$SafetyMarginTokens;RequestedMaxTokens=[int]$MaxTokens;AppliedMaxTokens=[int]$appliedMaxTokens;FinishReason=$finishReason;CompletionTokens=$completionTokens;CompletionTokenSource=$completionTokenSource;WasTruncated=[bool]$wasTruncated;TokenCountMethod='KoboldCpp /api/extra/tokencount with OpenAI chat messages; UTF-8 bytes, no BOM'
    }
}


function Get-LocalAIUtf8TextDigest {
    param([AllowEmptyString()][string]$Text)
    $bytes=[System.Text.Encoding]::UTF8.GetBytes($Text)
    $sha=[System.Security.Cryptography.SHA256]::Create()
    try {
        $digest=$sha.ComputeHash($bytes)
        $hash=([System.BitConverter]::ToString($digest)).Replace('-','').ToLowerInvariant()
    } finally { $sha.Dispose() }
    return [pscustomobject]@{Bytes=$bytes;ByteCount=[int]$bytes.Length;SHA256=$hash}
}
function Get-LocalAIReasoningTraceHandoff {
    param([Parameter(Mandatory=$true)]$Response)
    if($null -eq $Response){throw 'ReasoningTraceMissing: completion response is null.'}
    $choicesProperty=$Response.PSObject.Properties['choices']
    if($null -eq $choicesProperty){throw 'ReasoningTraceMissing: response has no choices collection.'}
    $choices=@($choicesProperty.Value)
    if($choices.Count -lt 1 -or $null -eq $choices[0]){throw 'ReasoningTraceMissing: response has no first choice.'}
    $messageProperty=$choices[0].PSObject.Properties['message']
    if($null -eq $messageProperty -or $null -eq $messageProperty.Value){throw 'ReasoningTraceMissing: first choice has no assistant message.'}
    $reasoningProperty=$messageProperty.Value.PSObject.Properties['reasoning_content']
    if($null -eq $reasoningProperty -or $null -eq $reasoningProperty.Value){throw 'ReasoningTraceMissing: API message.reasoning_content field is absent; no alternate field or assistant content fallback is permitted.'}
    $trace=[string]$reasoningProperty.Value
    if([string]::IsNullOrWhiteSpace($trace)){throw 'ReasoningTraceMissing: API message.reasoning_content field is empty; no alternate field or assistant content fallback is permitted.'}
    $digest=Get-LocalAIUtf8TextDigest -Text $trace
    return [pscustomobject]@{Text=$trace;Source='API message reasoning_content field';ByteCount=[int]$digest.ByteCount;SHA256=[string]$digest.SHA256;Bytes=$digest.Bytes}
}
function Update-LocalAIPipelineAttribution {
    param([Parameter(Mandatory=$true)]$RunRecord)
    $rows=New-Object System.Collections.ArrayList
    foreach($stage in @($RunRecord.Stages)){
        $stageId=[string](Get-LocalAIOptionalStageValue -InputObject $stage -Name 'Id' -Default '')
        $stageStatus=[string](Get-LocalAIOptionalStageValue -InputObject $stage -Name 'Status' -Default 'NotStarted')
        $technical=[string](Get-LocalAIOptionalStageValue -InputObject $stage -Name 'TechnicalStatus' -Default '')
        if([string]::IsNullOrWhiteSpace($technical) -or $technical -eq 'InProgress'){
            if($stageStatus -eq 'Completed'){$technical='PASS'}
            elseif($stageStatus -in @('Failed','Truncated')){$technical='FAIL'}
            elseif($stageStatus -eq 'CompletedWithWarnings'){$technical='WARN'}
            else{$technical='PENDING'}
        }
        $contract=[string](Get-LocalAIOptionalStageValue -InputObject $stage -Name 'ContractStatus' -Default '')
        if([string]::IsNullOrWhiteSpace($contract) -or $contract -eq 'NotEvaluated'){
            $validation=Get-LocalAIOptionalStageValue -InputObject $stage -Name 'OutputValidation' -Default $null
            if($null -ne $validation -and -not [string]::IsNullOrWhiteSpace([string]$validation.Status)){$contract=[string]$validation.Status}
            else{$contract='NOT_CONFIGURED'}
        }
        $handoffSource=[string](Get-LocalAIOptionalStageValue -InputObject $stage -Name 'EffectiveHandoffSource' -Default '')
        $handoffHash=[string](Get-LocalAIOptionalStageValue -InputObject $stage -Name 'EffectiveHandoffSHA256' -Default '')
        $handoffBytes=Get-LocalAIOptionalStageValue -InputObject $stage -Name 'EffectiveHandoffByteCount' -Default $null
        $coverage='NoHandoffRecorded'
        if($handoffSource -eq 'API message reasoning_content field'){$coverage='ReasoningContentOnly'}
        elseif(-not [string]::IsNullOrWhiteSpace($handoffSource)){$coverage='AssistantContent'}
        [void]$rows.Add([pscustomobject]@{
            StageId=$stageId;StageRole=[string](Get-LocalAIOptionalStageValue -InputObject $stage -Name 'StageRole' -Default '')
            Model=[string](Get-LocalAIOptionalStageValue -InputObject $stage -Name 'Model' -Default '')
            StageStatus=$stageStatus;TechnicalStatus=$technical;ContractStatus=$contract
            SemanticStatus=[string](Get-LocalAIOptionalStageValue -InputObject $stage -Name 'SemanticStatus' -Default 'PENDING_HUMAN_REVIEW')
            ReasoningSource=[string](Get-LocalAIOptionalStageValue -InputObject $stage -Name 'ReasoningSource' -Default '')
            ReasoningSourceSHA256=[string](Get-LocalAIOptionalStageValue -InputObject $stage -Name 'ReasoningSourceSHA256' -Default '')
            ReasoningByteCount=(Get-LocalAIOptionalStageValue -InputObject $stage -Name 'ReasoningByteCount' -Default $null)
            HandoffSource=$handoffSource;HandoffCoverage=$coverage;HandoffSHA256=$handoffHash;HandoffByteCount=$handoffBytes
        })
    }
    $RunRecord.StageAttribution=@($rows.ToArray())
    $finalId=[string](Get-LocalAIOptionalStageValue -InputObject $RunRecord -Name 'FinalOutputStageId' -Default '')
    $finalRow=@($RunRecord.StageAttribution|Where-Object {$_.StageId -eq $finalId}|Select-Object -First 1)
    if($finalRow.Count -eq 1){$RunRecord.FinalDeterministicStatus=[string]$finalRow[0].ContractStatus}else{$RunRecord.FinalDeterministicStatus='NOT_AVAILABLE'}
    $RunRecord.FinalSemanticStatus='PENDING_HUMAN_REVIEW'
    $failedRows=@($RunRecord.StageAttribution|Where-Object {$_.TechnicalStatus -eq 'FAIL'})
    if([string]$RunRecord.Status -eq 'Failed'){
        $RunRecord.EndToEndStatus='FAILED'
        $RunRecord.EndToEndFailureStageId=[string](Get-LocalAIOptionalStageValue -InputObject $RunRecord -Name 'LastAttemptedStage' -Default '')
    } elseif([string]$RunRecord.Status -eq 'Completed'){
        if($failedRows.Count -gt 0 -or @($RunRecord.StageAttribution|Where-Object {$_.ContractStatus -eq 'FAIL'}).Count -gt 0){$RunRecord.EndToEndStatus='COMPLETED_WITH_WARNINGS'}
        else{$RunRecord.EndToEndStatus='COMPLETED_PENDING_SEMANTIC_REVIEW'}
        $RunRecord.EndToEndFailureStageId=''
    } else {$RunRecord.EndToEndStatus='IN_PROGRESS';$RunRecord.EndToEndFailureStageId=''}
    $RunRecord.EndToEndAttribution=[pscustomobject]@{
        StageCount=[int]$RunRecord.StageAttribution.Count
        TechnicalPassCount=@($RunRecord.StageAttribution|Where-Object {$_.TechnicalStatus -eq 'PASS'}).Count
        TechnicalFailureCount=@($RunRecord.StageAttribution|Where-Object {$_.TechnicalStatus -eq 'FAIL'}).Count
        ContractPassCount=@($RunRecord.StageAttribution|Where-Object {$_.ContractStatus -eq 'PASS'}).Count
        ContractFailureCount=@($RunRecord.StageAttribution|Where-Object {$_.ContractStatus -eq 'FAIL'}).Count
        SemanticPendingCount=@($RunRecord.StageAttribution|Where-Object {$_.SemanticStatus -eq 'PENDING_HUMAN_REVIEW'}).Count
        FinalDeterministicStatus=[string]$RunRecord.FinalDeterministicStatus;FinalSemanticStatus=[string]$RunRecord.FinalSemanticStatus
        OverallStatus=[string]$RunRecord.EndToEndStatus;FailureStageId=[string]$RunRecord.EndToEndFailureStageId
    }
    return $RunRecord.EndToEndAttribution
}

function Save-LocalAIRun {
    param([Parameter(Mandatory=$true)][string]$WorkspaceRoot,[Parameter(Mandatory=$true)]$RunRecord)
    $runRoot=Join-Path $WorkspaceRoot 'Logs\Pipelines'
    if (-not (Test-Path -LiteralPath $runRoot -PathType Container)) { New-Item -ItemType Directory -Path $runRoot -Force | Out-Null }
    $runId=[string]$RunRecord.RunId; if ([string]::IsNullOrWhiteSpace($runId)) { $runId=Get-Date -Format 'yyyyMMdd_HHmmss_fff' }
    $safeName=([string]$RunRecord.Name -replace '[^A-Za-z0-9_-]','_'); $base=Join-Path $runRoot ('{0}_{1}' -f $runId,$safeName)
    $RunRecord | ConvertTo-Json -Depth 50 | Set-Content -LiteralPath ($base+'.json') -Encoding UTF8
    $lines=New-Object System.Collections.Generic.List[string]; $lines.Add(('Run: {0}' -f $RunRecord.Name)); $lines.Add(('Started: {0}' -f $RunRecord.StartedAt)); $lines.Add(('Model: {0}' -f $RunRecord.Model)); $lines.Add(('Model profile: {0}' -f $RunRecord.ModelProfile)); $lines.Add('')
    foreach ($stage in $RunRecord.Stages) {
        $stageId=''; $stageName=''; $stagePreset=''
        if ($stage.PSObject.Properties.Name -contains 'Id') { $stageId=[string]$stage.Id }
        if ($stage.PSObject.Properties.Name -contains 'Name') { $stageName=[string]$stage.Name }
        if ($stage.PSObject.Properties.Name -contains 'Preset') { $stagePreset=[string]$stage.Preset }
        $lines.Add(('===== {0} | {1} | {2} =====' -f $stageId,$stageName,$stagePreset))
        if (($stage.PSObject.Properties.Name -contains 'ModelFile') -and $stage.ModelFile) { $lines.Add(('Model file: {0}' -f $stage.ModelFile)) }
        if (($stage.PSObject.Properties.Name -contains 'ModelProfile') -and $stage.ModelProfile) { $lines.Add(('Model profile: {0}' -f $stage.ModelProfile)) }
        if (($stage.PSObject.Properties.Name -contains 'Reasoning') -and -not [string]::IsNullOrWhiteSpace([string]$stage.Reasoning)) { $lines.Add('----- SEPARATE REASONING FIELD -----'); $lines.Add([string]$stage.Reasoning); $lines.Add('') }
        if ($stage.PSObject.Properties.Name -contains 'Output') { $lines.Add([string]$stage.Output) }
        $lines.Add('')
    }
    $lines | Set-Content -LiteralPath ($base+'.txt') -Encoding UTF8
    return [pscustomobject]@{JsonPath=($base+'.json');TextPath=($base+'.txt')}
}
function Get-LocalAIApiRoot {
    param([Parameter(Mandatory=$true)][string]$BaseUrl)
    return ($BaseUrl.TrimEnd('/') -replace '/v1$','')
}

function ConvertTo-LocalAIUtf8JsonBytes {
    param([Parameter(Mandatory=$true)][string]$Json)
    # GetBytes emits UTF-8 without a BOM. Passing byte[] prevents Windows PowerShell 5.1
    # from re-encoding non-ASCII JSON using the active legacy Windows code page.
    return ,([System.Text.Encoding]::UTF8.GetBytes($Json))
}
function Get-LocalAIKoboldContextLimit {
    param([Parameter(Mandatory=$true)][string]$BaseUrl)
    $root=Get-LocalAIApiRoot -BaseUrl $BaseUrl
    foreach ($path in @('/api/extra/true_max_context_length','/api/v1/config/max_context_length')) {
        try {
            $r=Invoke-RestMethod -Uri ($root+$path) -Method Get -TimeoutSec 15
            $value=$null
            if ($r -is [ValueType]) { $value=[int]$r }
            elseif ($null -ne $r -and $r.PSObject.Properties.Name -contains 'value') { $value=[int]$r.value }
            elseif ($null -ne $r -and $r.PSObject.Properties.Name -contains 'result') { $value=[int]$r.result }
            if ($null -ne $value -and $value -gt 0) { return [int]$value }
        } catch { }
    }
    throw 'Could not determine the active KoboldCpp context length from /api/extra/true_max_context_length or /api/v1/config/max_context_length. No generation request was sent.'
}
function Get-LocalAIKoboldTextTokenization {
    param([Parameter(Mandatory=$true)][string]$BaseUrl,[Parameter(Mandatory=$true)][string]$Text)
    $root=Get-LocalAIApiRoot -BaseUrl $BaseUrl
    $body=@{prompt=$Text} | ConvertTo-Json -Depth 10 -Compress
    $bodyBytes=ConvertTo-LocalAIUtf8JsonBytes -Json $body
    try { $r=Invoke-RestMethod -Uri ($root+'/api/extra/tokencount') -Method Post -ContentType 'application/json; charset=utf-8' -Body $bodyBytes -TimeoutSec 60 }
    catch {
        $details=Get-LocalAIHttpFailureDetails -Exception $_.Exception
        $message='KoboldCpp tokenizer request failed: {0}' -f $_.Exception.Message
        if ($details.Status) { $message += ' (HTTP '+$details.Status+')' }
        if ($details.Body) { $message += ' Response body: '+$details.Body }
        throw $message
    }
    $count=$null
    if ($null -ne $r -and $r.PSObject.Properties.Name -contains 'value') { $count=[int]$r.value }
    elseif ($null -ne $r -and $r.PSObject.Properties.Name -contains 'count') { $count=[int]$r.count }
    if ($null -eq $count) { throw 'KoboldCpp token-count endpoint returned no usable count.' }
    $ids=@()
    if ($null -ne $r -and $r.PSObject.Properties.Name -contains 'ids') { $ids=@($r.ids) }
    return [pscustomobject]@{Count=[int]$count;Ids=$ids}
}
function Get-LocalAIKoboldTextTokenCount {
    param([Parameter(Mandatory=$true)][string]$BaseUrl,[Parameter(Mandatory=$true)][string]$Text)
    $tokenization=Get-LocalAIKoboldTextTokenization -BaseUrl $BaseUrl -Text $Text
    return [int]$tokenization.Count
}
function Get-LocalAIKoboldMessageTokenCount {
    param([Parameter(Mandatory=$true)][string]$BaseUrl,[Parameter(Mandatory=$true)][object[]]$Messages)
    $root=Get-LocalAIApiRoot -BaseUrl $BaseUrl
    $body=@{messages=@($Messages)} | ConvertTo-Json -Depth 30 -Compress
    $bodyBytes=ConvertTo-LocalAIUtf8JsonBytes -Json $body
    try { $r=Invoke-RestMethod -Uri ($root+'/api/extra/tokencount') -Method Post -ContentType 'application/json; charset=utf-8' -Body $bodyBytes -TimeoutSec 60 }
    catch {
        $details=Get-LocalAIHttpFailureDetails -Exception $_.Exception
        $message='KoboldCpp message-tokenizer request failed: {0}' -f $_.Exception.Message
        if ($details.Status) { $message += ' (HTTP '+$details.Status+')' }
        if ($details.Body) { $message += ' Response body: '+$details.Body }
        throw $message
    }
    if ($null -ne $r -and $r.PSObject.Properties.Name -contains 'value') { return [int]$r.value }
    if ($null -ne $r -and $r.PSObject.Properties.Name -contains 'count') { return [int]$r.count }
    throw 'KoboldCpp message-tokenizer endpoint returned no usable count.'
}
function Limit-LocalAITextToTokens {
    param([Parameter(Mandatory=$true)][string]$BaseUrl,[Parameter(Mandatory=$true)][string]$Text,[Parameter(Mandatory=$true)][int]$MaxTokens,[string]$SourceLabel='handoff')
    if ($MaxTokens -lt 1) { return ('[OMITTED BY CONTEXT POLICY: {0}]' -f $SourceLabel) }
    if ([string]::IsNullOrEmpty($Text)) { return $Text }
    $tokenization=Get-LocalAIKoboldTextTokenization -BaseUrl $BaseUrl -Text $Text
    if ($tokenization.Count -le $MaxTokens) { return $Text }
    $prefix=''
    if (@($tokenization.Ids).Count -gt 0) {
        try {
            $ids=@($tokenization.Ids | Select-Object -First $MaxTokens)
            $root=Get-LocalAIApiRoot -BaseUrl $BaseUrl
            $detokenizeBody=@{ids=$ids} | ConvertTo-Json -Depth 10 -Compress
            $detokenizeBytes=ConvertTo-LocalAIUtf8JsonBytes -Json $detokenizeBody
            $detokenized=Invoke-RestMethod -Uri ($root+'/api/extra/detokenize') -Method Post -ContentType 'application/json; charset=utf-8' -Body $detokenizeBytes -TimeoutSec 60
            if ($null -ne $detokenized -and $detokenized.PSObject.Properties.Name -contains 'result') { $prefix=[string]$detokenized.result }
        } catch { $prefix='' }
    }
    # Fallback for builds that omit token ids or detokenize output: binary-search a Unicode-safe prefix.
    if ([string]::IsNullOrEmpty($prefix)) {
        $low=0; $high=$Text.Length; $best=0
        while ($low -le $high) {
            $mid=[int][Math]::Floor(($low+$high)/2)
            if ($mid -gt 0 -and $mid -lt $Text.Length -and [char]::IsHighSurrogate($Text[$mid-1]) -and [char]::IsLowSurrogate($Text[$mid])) { $mid-- }
            if ($mid -lt 0) { $mid=0 }
            $candidate=$Text.Substring(0,$mid)
            $candidateCount=Get-LocalAIKoboldTextTokenCount -BaseUrl $BaseUrl -Text $candidate
            if ($candidateCount -le $MaxTokens) { $best=$mid; $low=$mid+1 } else { $high=$mid-1 }
        }
        if ($best -le 0) { return ('[OMITTED: {0} exceeded its {1}-token handoff budget.]' -f $SourceLabel,$MaxTokens) }
        $prefix=$Text.Substring(0,$best).TrimEnd()
    }
    $marker="`n`n[HANDOFF TRUNCATED: showing the first {0} tokens of {1}; the complete stage output remains in the run log.]" -f $MaxTokens,$SourceLabel
    return ($prefix + $marker)
}
function Get-LocalAIHandoffLimit {
    param([object]$Limits,[string]$Key)
    if ($null -eq $Limits -or [string]::IsNullOrWhiteSpace($Key)) { return $null }
    $prop=$Limits.PSObject.Properties[$Key]
    if ($null -eq $prop) { return $null }
    return [int]$prop.Value
}
function Assert-LocalAIRequiredReasoningTrace {
    param([Parameter(Mandatory=$true)][string]$StageId,[AllowEmptyString()][string]$ReasoningText='',[bool]$Required=$false)
    if (-not $Required) { return $true }
    if ([string]::IsNullOrWhiteSpace($ReasoningText)) {
        throw ('Stage {0} requires a model-exposed reasoning trace, but KoboldCpp returned neither a separate reasoning field nor an extractable <think> block. The ordinary assistant final answer is retained in the run archive but is not eligible for downstream handoff. Pipeline stopped safely.' -f $StageId)
    }
    return $true
}

function Expand-LocalAIPromptTemplate {
    param([Parameter(Mandatory=$true)][string]$Template,[Parameter(Mandatory=$true)][string]$InputText,[string]$PreviousOutput='',[string]$PreviousReasoning='',[hashtable]$StageOutputs=@{},[hashtable]$StageReasoning=@{},[object]$HandoffTokenLimits=$null,[string]$BaseUrl='',[string]$VerifiedCalculations='',[string]$RetrievedEvidence='',[hashtable]$ReferenceTexts=@{},[hashtable]$StageValidationReports=@{})
    $expanded=$Template
    $sources=@{}
    $sources['input']=$InputText
    $sources['previous_output']=$PreviousOutput
    $sources['previous_reasoning']=$PreviousReasoning
    $sources['verified_calculations']=$VerifiedCalculations
    $sources['retrieved_evidence']=$RetrievedEvidence
    foreach ($key in $StageOutputs.Keys) { $sources[('stage:'+[string]$key)]=[string]$StageOutputs[$key] }
    foreach ($key in $StageReasoning.Keys) { $sources[('stage_reasoning:'+[string]$key)]=[string]$StageReasoning[$key] }
    foreach ($key in $ReferenceTexts.Keys) { $sources[('reference:'+[string]$key)]=[string]$ReferenceTexts[$key] }
    foreach ($key in $StageValidationReports.Keys) { $sources[('stage_validation:'+[string]$key)]=[string]$StageValidationReports[$key] }
    foreach ($key in $sources.Keys) {
        $value=[string]$sources[$key]
        $limit=Get-LocalAIHandoffLimit -Limits $HandoffTokenLimits -Key ([string]$key)
        if ($null -ne $limit) { $value=Limit-LocalAITextToTokens -BaseUrl $BaseUrl -Text $value -MaxTokens $limit -SourceLabel ([string]$key) }
        $placeholder='{{'+[string]$key+'}}'
        $expanded=$expanded.Replace($placeholder,$value)
    }
    return $expanded
}
function Get-LocalAIHttpFailureDetails {
    param([System.Exception]$Exception)
    $status=''; $responseBody=''
    try {
        $response=$Exception.Response
        if ($null -ne $response) {
            try { $status=[string][int]$response.StatusCode } catch { }
            try {
                $stream=$response.GetResponseStream()
                if ($null -ne $stream) { $reader=New-Object System.IO.StreamReader($stream); $responseBody=$reader.ReadToEnd(); $reader.Dispose() }
            } catch {
                try { if ($response.Content) { $responseBody=[string]$response.Content.ReadAsStringAsync().GetAwaiter().GetResult() } } catch { }
            }
        }
    } catch { }
    return [pscustomobject]@{Status=$status;Body=$responseBody}
}

# v0.10.0: pure token-budget planning, chain-aware role instructions, and recoverable failure packets.
function Get-LocalAIOutputBudgetPlan {
    param(
        [Parameter(Mandatory=$true)][int]$ContextLimitTokens,
        [Parameter(Mandatory=$true)][int]$PromptTokens,
        [Parameter(Mandatory=$true)][int]$SafetyMarginTokens,
        [Parameter(Mandatory=$true)][int]$RequestedMaxTokens,
        [Parameter(Mandatory=$true)][int]$MinimumOutputTokens
    )
    if ($ContextLimitTokens -lt 1 -or $PromptTokens -lt 0 -or $SafetyMarginTokens -lt 0 -or $RequestedMaxTokens -lt 1 -or $MinimumOutputTokens -lt 1) {
        throw 'Invalid token-budget inputs. Context and requested/minimum output must be positive; prompt and safety values cannot be negative.'
    }
    $available=$ContextLimitTokens-$PromptTokens-$SafetyMarginTokens
    if ($available -lt $MinimumOutputTokens) {
        $ex=[System.Exception]::new(('Context preflight refused stage: prompt uses {0} tokens; context is {1}; safety margin is {2}; only {3} output tokens remain, below the required minimum {4}. No generation request was sent.' -f $PromptTokens,$ContextLimitTokens,$SafetyMarginTokens,$available,$MinimumOutputTokens))
        $ex.Data['PromptTokens']=$PromptTokens
        $ex.Data['ContextLimitTokens']=$ContextLimitTokens
        $ex.Data['SafetyMarginTokens']=$SafetyMarginTokens
        $ex.Data['RequestedMaxTokens']=$RequestedMaxTokens
        $ex.Data['AppliedMaxTokens']=0
        $ex.Data['GenerationDispatched']=$false
        $ex.Data['StrictBudgetPreflight']=[pscustomobject]@{
            PromptTokens=$PromptTokens;RequestedMaxTokens=$RequestedMaxTokens;AvailableOutputTokens=$available
            AppliedMaxTokens=0;ContextLimitTokens=$ContextLimitTokens;SafetyMarginTokens=$SafetyMarginTokens
            MinimumOutputTokens=$MinimumOutputTokens;GenerationDispatched=$false
        }
        throw $ex
    }
    return [pscustomobject]@{
        ContextLimitTokens=$ContextLimitTokens
        PromptTokens=$PromptTokens
        SafetyMarginTokens=$SafetyMarginTokens
        AvailableOutputTokens=$available
        RequestedMaxTokens=$RequestedMaxTokens
        AppliedMaxTokens=[Math]::Min($RequestedMaxTokens,$available)
        WasClamped=([Math]::Min($RequestedMaxTokens,$available) -lt $RequestedMaxTokens)
        MinimumOutputTokens=$MinimumOutputTokens
    }
}

function New-LocalAIPipelineStageSystemPrompt {
    param(
        [Parameter(Mandatory=$true)]$Definition,
        [Parameter(Mandatory=$true)]$Stage,
        [Parameter(Mandatory=$true)][int]$StageIndex,
        [Parameter(Mandatory=$true)][int]$StageCount,
        [Parameter(Mandatory=$true)][int]$MaxTokens,
        [string]$NextStageName='Final user-facing stage'
    )
    $pipelineName=[string]$Definition.Name
    $pipelinePurpose=''
    if ($Definition.PSObject.Properties.Name -contains 'PipelinePurpose') { $pipelinePurpose=[string]$Definition.PipelinePurpose }
    if ([string]::IsNullOrWhiteSpace($pipelinePurpose)) { $pipelinePurpose=[string]$Definition.Description }
    $role=''
    if ($Stage.PSObject.Properties.Name -contains 'StageRole') { $role=[string]$Stage.StageRole }
    if ([string]::IsNullOrWhiteSpace($role)) { $role=[string]$Stage.Name }
    $contract=''
    if ($Stage.PSObject.Properties.Name -contains 'OutputContract') { $contract=[string]$Stage.OutputContract }
    $priorNames=New-Object System.Collections.Generic.List[string]
    for ($i=0;$i -lt ($StageIndex-1);$i++) { $priorNames.Add([string]$Definition.Stages[$i].Name) }
    $priorSummary='None; this is the first stage.'
    if ($priorNames.Count -gt 0) { $priorSummary=$priorNames -join ' -> ' }
    $outputPurpose='Your output is an internal handoff to the next stage. Do not address the user as though the pipeline were finished.'
    if ($StageIndex -ge $StageCount) { $outputPurpose='You are the final stage. Produce the user-facing result required by this pipeline and its final output contract.' }
    $reasoningHandoffBlock=''
    if (($Stage.PSObject.Properties.Name -contains 'ReasoningHandoffOnly') -and [bool]$Stage.ReasoningHandoffOnly) {
        $reasoningHandoffBlock=@"
REASONING-TRACE HANDOFF MODE (MANDATORY)
Your model-exposed reasoning trace is the analytical work product for the next stage, which is an independent auditor. The pipeline captures only the separate reasoning field supplied by the model API (or a closed <think> block extracted from assistant content) for this handoff. Your ordinary assistant final answer is retained in the run archive for audit only; it is NOT passed to the next stage and is NOT authoritative. Do not spend the output budget drafting the user's requested final deliverable. Make the reasoning trace useful to the auditor: put the most consequential observations early; distinguish supplied facts, deductions, assumptions and hypotheses; expose calculations, contradictions, alternatives, missing evidence and uncertainty. Do not claim certainty where the source does not support it.
"@
    }
    $roleBlock=@"
PIPELINE CHAIN CONTEXT (MANDATORY)
Pipeline: $pipelineName
Overall purpose: $pipelinePurpose
Your position: stage $StageIndex of $StageCount
Previous stages: $priorSummary
Your assigned role: $role
Next consumer: $NextStageName
Output purpose: $outputPurpose
Configured output ceiling: $MaxTokens tokens. Exact context preflight may reduce the effective ceiling.

This request is one link in a multi-stage process, not an instruction to perform every role in the pipeline. Complete only your assigned role. Use the supplied original material and preceding findings as evidence; you have not necessarily seen every intermediate thought or every source held by earlier stages. Do not repeat work already assigned to other stages, invent missing results, or silently resolve disputed facts. Make your response useful to the next consumer. Put the verdict or principal result first, followed by the most important supporting findings, qualifications, units, dates, and source references. Avoid long introductions, repeated source text, and unrelated advice. If the evidence is insufficient, state exactly what is missing.

Output contract for this stage:
$contract
"@
    if (-not [string]::IsNullOrWhiteSpace($reasoningHandoffBlock)) { return ($roleBlock.Trim() + "`n`n" + [string]$Stage.SystemPrompt + "`n`n" + $reasoningHandoffBlock).Trim() }
    return ($roleBlock.Trim() + "`n`n" + [string]$Stage.SystemPrompt).Trim()
}

function Get-LocalAIOptionalStageValue {
    param([object]$InputObject,[Parameter(Mandatory=$true)][string]$Name,[object]$Default=$null)
    if ($null -eq $InputObject) { return $Default }
    if ($InputObject -is [System.Collections.IDictionary]) {
        if ($InputObject.Contains($Name)) {
            $value=$InputObject[$Name]
            if ($null -ne $value) { return $value }
        }
        return $Default
    }
    $property=$InputObject.PSObject.Properties[$Name]
    if ($null -ne $property -and $null -ne $property.Value) { return $property.Value }
    return $Default
}

function Get-LocalAIPipelineFailureClass {
    param([string]$Message,[object]$StageRecord=$null)
    $m=[string]$Message
    $truncatedValue=Get-LocalAIOptionalStageValue -InputObject $StageRecord -Name 'Truncated' -Default:$false
    $stageStatus=[string](Get-LocalAIOptionalStageValue -InputObject $StageRecord -Name 'Status' -Default '')
    $finishReason=[string](Get-LocalAIOptionalStageValue -InputObject $StageRecord -Name 'FinishReason' -Default '')
    if ([bool]$truncatedValue -or $stageStatus -eq 'Truncated' -or $finishReason -eq 'length' -or $m -match '(?i)truncated by KoboldCpp|finish_reason=length') { return 'OutputTruncated' }
    if ($m -match '(?i)Context preflight refused|below the required minimum|output tokens remain') { return 'ContextBudgetExceeded' }
    if ($m -match '(?i)tokenizer|token.?count|tokencount|detokeniz') { return 'TokenizerRequestFailure' }
    $httpStatus=[string](Get-LocalAIOptionalStageValue -InputObject $StageRecord -Name 'HttpStatus' -Default '')
    if ($httpStatus -match '^[45]\d\d$') { return 'BackendRequestFailure' }
    if ($m -match '(?i)HTTP\s*[45]\d\d|\([45]\d\d\)|Internal Server Error|Chat completion request failed|Cannot query KoboldCpp|KoboldCpp returned no models') { return 'BackendRequestFailure' }
    if ($m -match '(?i)Runtime Manager|model.*(not found|match|load)|GGUF|generation profile') { return 'ModelOrRuntimeFailure' }
    if ($m -match '(?i)JSON|schema|placeholder|FinalOutputStageId|validation') { return 'PipelineDefinitionOrValidation' }
    return 'StageExecutionFailure'
}


function Get-LocalAIPipelineFailureAssessment {
    param([string]$Message,[object]$StageRecord=$null)
    $finish=[string](Get-LocalAIOptionalStageValue -InputObject $StageRecord -Name 'FinishReason' -Default '')
    $status=[string](Get-LocalAIOptionalStageValue -InputObject $StageRecord -Name 'Status' -Default '')
    $prompt=Get-LocalAIOptionalStageValue -InputObject $StageRecord -Name 'PromptTokens' -Default $null
    $context=Get-LocalAIOptionalStageValue -InputObject $StageRecord -Name 'ContextLimitTokens' -Default $null
    $margin=Get-LocalAIOptionalStageValue -InputObject $StageRecord -Name 'SafetyMarginTokens' -Default $null
    $requested=Get-LocalAIOptionalStageValue -InputObject $StageRecord -Name 'RequestedMaxTokens' -Default $null
    $applied=Get-LocalAIOptionalStageValue -InputObject $StageRecord -Name 'AppliedMaxTokens' -Default $null
    $response=Get-LocalAIOptionalStageValue -InputObject $StageRecord -Name 'Response' -Default $null
    $usage=Get-LocalAIOptionalStageValue -InputObject $response -Name 'usage' -Default $null
    $completion=Get-LocalAIOptionalStageValue -InputObject $usage -Name 'completion_tokens' -Default $null
    $http=Get-LocalAIOptionalStageValue -InputObject $StageRecord -Name 'HttpStatus' -Default $null
    $hasNumbers=($null -ne $prompt -and $null -ne $context -and $null -ne $margin -and $null -ne $applied)
    $headroom=$null
    if($hasNumbers){
        try{$headroom=[int]$context-[int]$prompt-[int]$applied-[int]$margin}catch{$headroom=$null}
    }
    $outputAtCap=($finish -eq 'length' -and $null -ne $completion -and [int]$applied -gt 0 -and [int]$completion -ge [int]$applied)
    $evidence=[pscustomobject]@{
        FinishReason=$finish;StageStatus=$status;PromptTokens=$prompt;ContextLimitTokens=$context
        SafetyMarginTokens=$margin;RequestedMaxTokens=$requested;AppliedMaxTokens=$applied
        CompletionTokens=$completion;ContextHeadroomTokens=$headroom;HttpStatus=$http
    }
    $classification='AMBIGUOUS_STAGE_FAILURE';$confidence='LOW';$deterministic=$false;$requiresCouncil=$true
    $explanation='Available metadata does not uniquely identify the failure cause. A bounded model review may add value.'
    $checks=@('Inspect the exact failed request and backend response retained in the run archive.','Check the model/runtime state without restarting or terminating an unverified process.','Do not retry until the failure cause and next experiment are explicitly chosen.')
    if($outputAtCap -and $null -ne $headroom -and [int]$headroom -ge 0){
        $classification='OUTPUT_BUDGET_EXHAUSTED';$confidence='HIGH';$deterministic=$true;$requiresCouncil=$false
        $explanation=('finish_reason=length and completion_tokens reached applied_max_tokens ({0}/{1}); prompt + output + safety margin used {2}/{3} context tokens, leaving {4} tokens of headroom. This is an output-ceiling hit, not context-window exhaustion.' -f $completion,$applied,([int]$prompt+[int]$completion+[int]$margin),$context,$headroom)
        $checks=@('Preserve the failed run and its exact prompt/response as benchmark evidence.','For a new experiment, reduce or partition the assigned task before increasing the output cap.','Do not rerun the same configuration merely to obtain a different truncation point.')
    } elseif($finish -eq 'length' -and $null -ne $headroom -and [int]$headroom -lt 0){
        $classification='OUTPUT_TRUNCATION_WITH_CONTEXT_PRESSURE';$confidence='MEDIUM';$deterministic=$false;$requiresCouncil=$true
        $explanation='The response ended at a length limit, but the recorded prompt, output and safety margin also exceed the declared context. Output and context pressure are not cleanly separable.'
        $checks=@('Recheck the exact-tokenizer counts and applied output budget.','Inspect reference/handoff sizes for unnecessary duplication.','Avoid increasing output allowance until the context arithmetic is resolved.')
    } elseif([string]$Message -match '(?i)Context preflight refused|below the required minimum|output tokens remain'){
        $classification='CONTEXT_BUDGET_REJECTED';$confidence='HIGH';$deterministic=$true;$requiresCouncil=$false
        $explanation='The local context preflight rejected the request before a valid generation could proceed.'
        $checks=@('Reduce source duplication or split the task.','Keep the configured safety margin and minimum output safeguards.','Retry only as a separately recorded, controlled experiment.')
    } elseif([string]$Message -match '(?i)tokenizer|token.?count|tokencount|detokeniz'){
        $classification='TOKENIZER_SERVICE_FAILURE';$confidence='HIGH';$deterministic=$true;$requiresCouncil=$false
        $explanation='The failure message identifies a tokenizer/token-count service path; model reasoning is not needed to classify this class.'
        $checks=@('Check the local tokenizer endpoint and server logs.','Do not fall back to approximate token counts.','Repeat the tokenizer diagnostic before generation.')
    } elseif(([string]$http -match '^[45]\d\d$') -or ([string]$Message -match '(?i)HTTP\s*[45]\d\d|Internal Server Error|Chat completion request failed')){
        $classification='BACKEND_HTTP_FAILURE';$confidence='HIGH';$deterministic=$true;$requiresCouncil=$false
        $explanation='The recorded HTTP status or failure text identifies a backend request failure; the precise backend cause may still require its own logs.'
        $checks=@('Preserve the HTTP status and response body.','Inspect the backend log at the matching timestamp.','Avoid changing sampler or prompt settings until the backend response is understood.')
    } elseif([string]$Message -match '(?i)Runtime Manager|model.*(not found|match|load)|GGUF|generation profile'){
        $classification='MODEL_OR_RUNTIME_RESOLUTION_FAILURE';$confidence='HIGH';$deterministic=$true;$requiresCouncil=$false
        $explanation='The failure identifies model/profile/runtime resolution rather than a content-generation problem.'
        $checks=@('Verify the exact GGUF path and unique generation-profile match.','Check the LocalAI-owned launch profile and process identity.','Do not terminate unmanaged KoboldCpp processes.')
    } elseif([string]$Message -match '(?i)JSON|schema|placeholder|FinalOutputStageId|validation'){
        $classification='PIPELINE_DEFINITION_OR_VALIDATION_FAILURE';$confidence='HIGH';$deterministic=$true;$requiresCouncil=$false
        $explanation='The error identifies a definition, schema, placeholder or deterministic validation failure.'
        $checks=@('Inspect the named definition and its exact schema version.','Run the relevant static diagnostic.','Do not load a model until preflight passes.')
    }
    return [pscustomobject]@{
        SchemaVersion=1;Classification=$classification;LegacyFailureClass=(Get-LocalAIPipelineFailureClass -Message $Message -StageRecord $StageRecord)
        Confidence=$confidence;Deterministic=$deterministic;RequiresModelCouncil=$requiresCouncil
        Explanation=$explanation;Evidence=$evidence;SafeNextChecks=@($checks)
    }
}

function Save-LocalAIPipelineErrorEvent {
    param(
        [Parameter(Mandatory=$true)][string]$WorkspaceRoot,
        [Parameter(Mandatory=$true)][string]$ErrorMessage,
        [string]$Source='PipelineRunner',
        [object]$RunRecord=$null,
        [object]$FailureAssessment=$null,
        [string]$RunJsonPath='',
        [string]$ScriptName='',
        [int]$LineNumber=0,
        [string]$SourceLine=''
    )
    $now=Get-Date
    $eventId=$now.ToString('yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
    $archiveRoot=Join-Path $WorkspaceRoot 'Logs\Pipelines\ErrorArchive'
    $dayRoot=Join-Path $archiveRoot $now.ToString('yyyy-MM-dd')
    if(-not(Test-Path -LiteralPath $dayRoot -PathType Container)){New-Item -ItemType Directory -Path $dayRoot -Force|Out-Null}
    $runId='';$pipelineId='';$pipelineName='';$lastCompleted='';$lastAttempted='';$status='RunnerError';$recoveryJson='';$benchmarkJson=''
    $stage=$null;$assessment=$FailureAssessment
    if($null -ne $RunRecord){
        $runId=[string](Get-LocalAIOptionalStageValue -InputObject $RunRecord -Name 'RunId' -Default '')
        $pipelineId=[string](Get-LocalAIOptionalStageValue -InputObject $RunRecord -Name 'PipelineId' -Default '')
        $pipelineName=[string](Get-LocalAIOptionalStageValue -InputObject $RunRecord -Name 'Name' -Default '')
        $lastCompleted=[string](Get-LocalAIOptionalStageValue -InputObject $RunRecord -Name 'LastCompletedStage' -Default '')
        $lastAttempted=[string](Get-LocalAIOptionalStageValue -InputObject $RunRecord -Name 'LastAttemptedStage' -Default '')
        $status=[string](Get-LocalAIOptionalStageValue -InputObject $RunRecord -Name 'Status' -Default 'Failed')
        $recoveryJson=[string](Get-LocalAIOptionalStageValue -InputObject $RunRecord -Name 'RecoveryCaseJsonPath' -Default '')
        $benchmarkJson=[string](Get-LocalAIOptionalStageValue -InputObject $RunRecord -Name 'BenchmarkJsonPath' -Default '')
        if($null -eq $assessment){$assessment=Get-LocalAIOptionalStageValue -InputObject $RunRecord -Name 'FailureAssessment' -Default $null}
        $stageRows=@(Get-LocalAIOptionalStageValue -InputObject $RunRecord -Name 'Stages' -Default @())
        if(-not [string]::IsNullOrWhiteSpace($lastAttempted)){
            $matches=@($stageRows|Where-Object{[string](Get-LocalAIOptionalStageValue -InputObject $_ -Name 'Id' -Default '') -eq $lastAttempted}|Select-Object -Last 1)
            if($matches.Count -eq 1){$stage=$matches[0]}
        }
        if($null -eq $stage -and $stageRows.Count -gt 0){$stage=$stageRows[-1]}
    }
    $response=Get-LocalAIOptionalStageValue -InputObject $stage -Name 'Response' -Default $null
    $usage=Get-LocalAIOptionalStageValue -InputObject $response -Name 'usage' -Default $null
    $validation=Get-LocalAIOptionalStageValue -InputObject $stage -Name 'OutputValidation' -Default $null
    $stageEvidence=$null
    if($null -ne $stage){
        $stageEvidence=[pscustomobject]@{
            Id=(Get-LocalAIOptionalStageValue -InputObject $stage -Name 'Id' -Default '')
            Name=(Get-LocalAIOptionalStageValue -InputObject $stage -Name 'Name' -Default '')
            StageRole=(Get-LocalAIOptionalStageValue -InputObject $stage -Name 'StageRole' -Default '')
            Status=(Get-LocalAIOptionalStageValue -InputObject $stage -Name 'Status' -Default '')
            Model=(Get-LocalAIOptionalStageValue -InputObject $stage -Name 'Model' -Default '')
            ModelFile=(Get-LocalAIOptionalStageValue -InputObject $stage -Name 'ModelFile' -Default '')
            ModelProfileId=(Get-LocalAIOptionalStageValue -InputObject $stage -Name 'ModelProfileId' -Default '')
            PresetId=(Get-LocalAIOptionalStageValue -InputObject $stage -Name 'PresetId' -Default '')
            PromptTokens=(Get-LocalAIOptionalStageValue -InputObject $stage -Name 'PromptTokens' -Default $null)
            ContextLimitTokens=(Get-LocalAIOptionalStageValue -InputObject $stage -Name 'ContextLimitTokens' -Default $null)
            SafetyMarginTokens=(Get-LocalAIOptionalStageValue -InputObject $stage -Name 'SafetyMarginTokens' -Default $null)
            RequestedMaxTokens=(Get-LocalAIOptionalStageValue -InputObject $stage -Name 'RequestedMaxTokens' -Default $null)
            AppliedMaxTokens=(Get-LocalAIOptionalStageValue -InputObject $stage -Name 'AppliedMaxTokens' -Default $null)
            CompletionTokens=(Get-LocalAIOptionalStageValue -InputObject $usage -Name 'completion_tokens' -Default $null)
            FinishReason=(Get-LocalAIOptionalStageValue -InputObject $stage -Name 'FinishReason' -Default '')
            Truncated=(Get-LocalAIOptionalStageValue -InputObject $stage -Name 'Truncated' -Default $false)
            HttpStatus=(Get-LocalAIOptionalStageValue -InputObject $stage -Name 'HttpStatus' -Default '')
            ErrorMessage=(Get-LocalAIOptionalStageValue -InputObject $stage -Name 'ErrorMessage' -Default '')
            OutputValidation=$validation
        }
    }
    $classification='RUNNER_EXCEPTION';$confidence='NOT_ASSESSED';$deterministic=$true
    if($null -ne $assessment){
        $classification=[string](Get-LocalAIOptionalStageValue -InputObject $assessment -Name 'Classification' -Default $classification)
        $confidence=[string](Get-LocalAIOptionalStageValue -InputObject $assessment -Name 'Confidence' -Default $confidence)
        $deterministic=[bool](Get-LocalAIOptionalStageValue -InputObject $assessment -Name 'Deterministic' -Default $deterministic)
    }
    $event=[pscustomobject]@{
        SchemaVersion=1;EventId=$eventId;OccurredAt=$now.ToString('o');Source=$Source
        RunId=$runId;PipelineId=$pipelineId;PipelineName=$pipelineName;RunStatus=$status
        LastCompletedStage=$lastCompleted;LastAttemptedStage=$lastAttempted
        Classification=$classification;Confidence=$confidence;Deterministic=$deterministic
        ErrorMessage=$ErrorMessage;StageEvidence=$stageEvidence
        FailureAssessment=$assessment
        Invocation=[pscustomobject]@{ScriptName=$ScriptName;LineNumber=$LineNumber;SourceLine=$SourceLine}
        RunJsonPath=$RunJsonPath;RecoveryCaseJsonPath=$recoveryJson;BenchmarkJsonPath=$benchmarkJson
        PrivacyNote='Full source prompt, expanded prompts, model outputs and raw response bodies are not duplicated here; follow RunJsonPath and RecoveryCaseJsonPath.'
    }
    $safeRun=if([string]::IsNullOrWhiteSpace($runId)){'standalone'}else{($runId -replace '[^A-Za-z0-9_-]','_')}
    $safePipe=if([string]::IsNullOrWhiteSpace($pipelineId)){'runner'}else{($pipelineId -replace '[^A-Za-z0-9_-]','_')}
    $stem=$now.ToString('HHmmss_fff')+'_'+$safePipe+'_'+$safeRun+'_'+$eventId.Substring($eventId.Length-8)
    $jsonPath=Join-Path $dayRoot ($stem+'.json')
    $textPath=Join-Path $dayRoot ($stem+'.txt')
    $utf8=New-Object System.Text.UTF8Encoding -ArgumentList $false
    [System.IO.File]::WriteAllText($jsonPath,($event|ConvertTo-Json -Depth 24),$utf8)
    $lines=@(
        'LOCALAI PIPELINE ERROR EVENT',
        ('Event ID: {0}' -f $eventId),
        ('Occurred: {0}' -f $event.OccurredAt),
        ('Source: {0}' -f $Source),
        ('Pipeline: {0} [{1}]' -f $pipelineName,$pipelineId),
        ('Run ID: {0}' -f $runId),
        ('Last completed stage: {0}' -f $lastCompleted),
        ('Last attempted stage: {0}' -f $lastAttempted),
        ('Classification: {0} ({1}; deterministic={2})' -f $classification,$confidence,$deterministic),
        ('Error: {0}' -f $ErrorMessage),
        ('Run archive: {0}' -f $RunJsonPath),
        ('Recovery case: {0}' -f $recoveryJson),
        ('Benchmark archive: {0}' -f $benchmarkJson),
        ('Stage evidence: {0}' -f $(if($null -eq $stageEvidence){'not available'}else{($stageEvidence|ConvertTo-Json -Compress -Depth 8)})),
        ('Invocation: {0}:{1} | {2}' -f $ScriptName,$LineNumber,$SourceLine),
        $event.PrivacyNote
    )
    [System.IO.File]::WriteAllLines($textPath,[string[]]$lines,$utf8)
    $script:LastArchivedErrorMessage=$ErrorMessage
    return [pscustomobject]@{EventId=$eventId;JsonPath=$jsonPath;TextPath=$textPath}
}

function Save-LocalAIRecoveryCase {
    param(
        [Parameter(Mandatory=$true)][string]$WorkspaceRoot,
        [Parameter(Mandatory=$true)]$RunRecord,
        [Parameter(Mandatory=$true)]$Definition,
        [Parameter(Mandatory=$true)][string]$OriginalInput,
        [string]$RunJsonPath=''
    )
    $queueRoot=Join-Path $WorkspaceRoot 'Logs\Pipelines\RecoveryQueue'
    if (-not (Test-Path -LiteralPath $queueRoot -PathType Container)) { New-Item -ItemType Directory -Path $queueRoot -Force | Out-Null }
    $failedStage=$null
    if ($RunRecord.LastAttemptedStage) {
        $hits=@($RunRecord.Stages | Where-Object { [string]$_.Id -eq [string]$RunRecord.LastAttemptedStage } | Select-Object -Last 1)
        if ($hits.Count -eq 1) { $failedStage=$hits[0] }
    }
    $caseId=(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+([string]$RunRecord.RunId -replace '[^A-Za-z0-9_-]','_')
    $errorMessage=[string]$RunRecord.ErrorMessage
    $failureClass=Get-LocalAIPipelineFailureClass -Message $errorMessage -StageRecord $failedStage
    $failureAssessment=Get-LocalAIPipelineFailureAssessment -Message $errorMessage -StageRecord $failedStage
    $originalSha=''
    try { $sha=[System.Security.Cryptography.SHA256]::Create(); $hash=$sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($OriginalInput)); $originalSha=([System.BitConverter]::ToString($hash)).Replace('-','').ToLowerInvariant(); $sha.Dispose() } catch { }
    $inputForCouncil=$OriginalInput
    $inputIncluded=$true
    if ($OriginalInput.Length -gt 4500) {
        $inputForCouncil='[Original input is longer than 4,500 characters and is intentionally not duplicated into the council prompt to protect its context budget. The complete, exact input remains preserved in this RecoveryCase JSON and the source run JSON for the operator to inspect. The council model cannot open local files. Character count: '+$OriginalInput.Length+']'
        $inputIncluded=$false
    }
    $failedPromptExcerpt='[No failed-stage prompt was available; failure may have occurred before generation.]'
    $failedPromptWasClipped=$false
    if ($null -ne $failedStage -and $failedStage.PSObject.Properties.Name -contains 'ExpandedUserPrompt' -and -not [string]::IsNullOrWhiteSpace([string]$failedStage.ExpandedUserPrompt)) {
        $failedPromptExcerpt=[string]$failedStage.ExpandedUserPrompt
        if ($failedPromptExcerpt.Length -gt 700) { $failedPromptExcerpt=$failedPromptExcerpt.Substring(0,700)+"`n[EXCERPT CLIPPED; exact request remains in the run archive.]"; $failedPromptWasClipped=$true }
    }
    $failedResponseBodyExcerpt='[No HTTP response body was captured.]'
    $failedResponseBodyWasClipped=$false
    if ($null -ne $failedStage -and $failedStage.PSObject.Properties.Name -contains 'ErrorBody' -and -not [string]::IsNullOrWhiteSpace([string]$failedStage.ErrorBody)) {
        $failedResponseBodyExcerpt=[string]$failedStage.ErrorBody
        if ($failedResponseBodyExcerpt.Length -gt 500) { $failedResponseBodyExcerpt=$failedResponseBodyExcerpt.Substring(0,500)+"`n[HTTP excerpt clipped; exact response remains in the run archive.]"; $failedResponseBodyWasClipped=$true }
    }
    $failedRequestSummary='[No generation request was sent or no request metadata was captured.]'
    if ($null -ne $failedStage -and $failedStage.PSObject.Properties.Name -contains 'Request' -and $null -ne $failedStage.Request) {
        $r=$failedStage.Request
        $requestModel=''; $requestMax=''; $requestStream=''
        if ($r -is [System.Collections.IDictionary]) {
            if ($r.Contains('model')) { $requestModel=[string]$r['model'] }
            if ($r.Contains('max_tokens')) { $requestMax=[string]$r['max_tokens'] }
            if ($r.Contains('stream')) { $requestStream=[string]$r['stream'] }
        } else {
            if ($r.PSObject.Properties.Name -contains 'model') { $requestModel=[string]$r.model }
            if ($r.PSObject.Properties.Name -contains 'max_tokens') { $requestMax=[string]$r.max_tokens }
            if ($r.PSObject.Properties.Name -contains 'stream') { $requestStream=[string]$r.stream }
        }
        $failedRequestSummary=('model={0}; max_tokens={1}; stream={2}; prompt_tokens={3}; context={4}; safety_margin={5}' -f $requestModel,$requestMax,$requestStream,[string](Get-LocalAIOptionalStageValue -InputObject $failedStage -Name 'PromptTokens' -Default ''),[string](Get-LocalAIOptionalStageValue -InputObject $failedStage -Name 'ContextLimitTokens' -Default ''),[string](Get-LocalAIOptionalStageValue -InputObject $failedStage -Name 'SafetyMarginTokens' -Default ''))
    }
    $stageRows=@()
    $compactCheckpointLines=New-Object System.Collections.Generic.List[string]
    foreach ($s in @($RunRecord.Stages)) {
        $stageRows+= [pscustomobject]@{
            Id=[string](Get-LocalAIOptionalStageValue -InputObject $s -Name 'Id' -Default '')
            Name=[string](Get-LocalAIOptionalStageValue -InputObject $s -Name 'Name' -Default '')
            Role=[string](Get-LocalAIOptionalStageValue -InputObject $s -Name 'StageRole' -Default '')
            ModelFile=[string](Get-LocalAIOptionalStageValue -InputObject $s -Name 'ModelFile' -Default '')
            Status=[string](Get-LocalAIOptionalStageValue -InputObject $s -Name 'Status' -Default '')
            PromptTokens=$(Get-LocalAIOptionalStageValue -InputObject $s -Name 'PromptTokens' -Default $null)
            ContextLimitTokens=$(Get-LocalAIOptionalStageValue -InputObject $s -Name 'ContextLimitTokens' -Default $null)
            RequestedMaxTokens=$(Get-LocalAIOptionalStageValue -InputObject $s -Name 'RequestedMaxTokens' -Default $null)
            AppliedMaxTokens=$(Get-LocalAIOptionalStageValue -InputObject $s -Name 'AppliedMaxTokens' -Default $null)
            FinishReason=$(Get-LocalAIOptionalStageValue -InputObject $s -Name 'FinishReason' -Default '')
            Truncated=$(Get-LocalAIOptionalStageValue -InputObject $s -Name 'Truncated' -Default $null)
            ErrorMessage=$(Get-LocalAIOptionalStageValue -InputObject $s -Name 'ErrorMessage' -Default '')
        }
        $compactCheckpointLines.Add(('{0}: status={1}; model={2}; prompt={3}/{4}; requested/applied={5}/{6}; finish={7}; truncated={8}' -f [string](Get-LocalAIOptionalStageValue -InputObject $s -Name 'Id' -Default ''),[string](Get-LocalAIOptionalStageValue -InputObject $s -Name 'Status' -Default ''),[string](Get-LocalAIOptionalStageValue -InputObject $s -Name 'ModelFile' -Default ''),[string](Get-LocalAIOptionalStageValue -InputObject $s -Name 'PromptTokens' -Default ''),[string](Get-LocalAIOptionalStageValue -InputObject $s -Name 'ContextLimitTokens' -Default ''),[string](Get-LocalAIOptionalStageValue -InputObject $s -Name 'RequestedMaxTokens' -Default ''),[string](Get-LocalAIOptionalStageValue -InputObject $s -Name 'AppliedMaxTokens' -Default ''),[string](Get-LocalAIOptionalStageValue -InputObject $s -Name 'FinishReason' -Default ''),[string](Get-LocalAIOptionalStageValue -InputObject $s -Name 'Truncated' -Default 'unknown')))
    }
    $failedSummary='No individual failed-stage record was available; see the source run JSON.'
    if ($null -ne $failedStage) {
        $failedSummary=('Stage {0} ({1}), role={2}, model={3}, status={4}, prompt={5}/{6}, requested_output={7}, applied_output={8}, finish_reason={9}, truncated={10}, HTTP={11}. Error: {12}' -f [string](Get-LocalAIOptionalStageValue -InputObject $failedStage -Name 'Id' -Default ''),[string](Get-LocalAIOptionalStageValue -InputObject $failedStage -Name 'Name' -Default ''),[string](Get-LocalAIOptionalStageValue -InputObject $failedStage -Name 'StageRole' -Default ''),[string](Get-LocalAIOptionalStageValue -InputObject $failedStage -Name 'ModelFile' -Default ''),[string](Get-LocalAIOptionalStageValue -InputObject $failedStage -Name 'Status' -Default ''),[string](Get-LocalAIOptionalStageValue -InputObject $failedStage -Name 'PromptTokens' -Default ''),[string](Get-LocalAIOptionalStageValue -InputObject $failedStage -Name 'ContextLimitTokens' -Default ''),[string](Get-LocalAIOptionalStageValue -InputObject $failedStage -Name 'RequestedMaxTokens' -Default ''),[string](Get-LocalAIOptionalStageValue -InputObject $failedStage -Name 'AppliedMaxTokens' -Default ''),[string](Get-LocalAIOptionalStageValue -InputObject $failedStage -Name 'FinishReason' -Default ''),[string](Get-LocalAIOptionalStageValue -InputObject $failedStage -Name 'Truncated' -Default 'unknown'),[string](Get-LocalAIOptionalStageValue -InputObject $failedStage -Name 'HttpStatus' -Default ''),[string](Get-LocalAIOptionalStageValue -InputObject $failedStage -Name 'ErrorMessage' -Default ''))
    }
    $inputForCouncil=$OriginalInput
    $inputIncluded=$true
    if ($OriginalInput.Length -gt 1800) {
        $inputForCouncil='[Long original input omitted from the model prompt to preserve diagnostic capacity. Exact input is preserved in the RecoveryCase JSON and source run. Character count: '+$OriginalInput.Length+'; SHA-256: '+$originalSha+']'
        $inputIncluded=$false
    }
    $purposeForCouncil=[string]$Definition.PipelinePurpose
    if ($purposeForCouncil.Length -gt 450) { $purposeForCouncil=$purposeForCouncil.Substring(0,450)+' [purpose clipped; full value retained in RecoveryCase JSON]' }
    $compactCheckpointSummary=($compactCheckpointLines -join "`n")
    if ($compactCheckpointSummary.Length -gt 1800) { $compactCheckpointSummary=$compactCheckpointSummary.Substring(0,1800)+"`n[Checkpoint summary clipped; all checkpoint data remains in RecoveryCase JSON.]" }
    $recoveryPrompt=@"
LOCALAI PIPELINE FAILURE REVIEW
Case: $caseId
Pipeline: $($Definition.Name) [$($Definition.Id)]
Purpose: $purposeForCouncil
Source run ID: $($RunRecord.RunId) (local run JSON path is retained for the operator, not accessible to the model)
Failure class: $failureClass
Last completed stage: $($RunRecord.LastCompletedStage)
Last attempted stage: $($RunRecord.LastAttemptedStage)

CONFIRMED FAILED-STAGE METADATA:
$failedSummary
Request: $failedRequestSummary
Run-level error: $errorMessage

DETERMINISTIC FAILURE ASSESSMENT:
Classification: $($failureAssessment.Classification)
Confidence: $($failureAssessment.Confidence)
Deterministic: $($failureAssessment.Deterministic)
Model council required: $($failureAssessment.RequiresModelCouncil)
Explanation: $($failureAssessment.Explanation)
Measurements: finish=$($failureAssessment.Evidence.FinishReason); prompt=$($failureAssessment.Evidence.PromptTokens)/$($failureAssessment.Evidence.ContextLimitTokens); requested/applied=$($failureAssessment.Evidence.RequestedMaxTokens)/$($failureAssessment.Evidence.AppliedMaxTokens); completion=$($failureAssessment.Evidence.CompletionTokens); headroom=$($failureAssessment.Evidence.ContextHeadroomTokens)

PRIOR / ATTEMPTED STAGE CHECKPOINTS:
$compactCheckpointSummary

FAILED PROMPT EXCERPT (at most 700 characters; exact prompt remains archived):
$failedPromptExcerpt

HTTP RESPONSE EXCERPT:
$failedResponseBodyExcerpt

ORIGINAL INPUT STATUS:
Included in this diagnostic prompt: $inputIncluded
Original character count: $($OriginalInput.Length)
SHA-256: $originalSha
$inputForCouncil

TASK:
Diagnose this pipeline failure, not the original user task. Use only the evidence above. Do not claim to have opened local files. Separate confirmed facts, likely explanations, alternatives and missing evidence. Pay particular attention to the failed stage's actual prompt/context/output measurements and finish reason. Recommend a short, ordered set of safe checks. Do not rerun the failed stage, modify configuration, delete files, terminate unidentified processes or weaken token safeguards. Be concise: findings first, then no more than five diagnostic actions.
"@
    $case=[ordered]@{
        SchemaVersion=1;RecoveryCaseId=$caseId;CreatedAt=(Get-Date).ToString('o');FailureClass=$failureClass;FailureAssessment=$failureAssessment
        PipelineId=[string]$Definition.Id;PipelineName=[string]$Definition.Name;PipelinePurpose=[string]$Definition.PipelinePurpose
        SourceRunId=[string]$RunRecord.RunId;SourceRunJsonPath=$RunJsonPath
        LastCompletedStage=[string]$RunRecord.LastCompletedStage;LastAttemptedStage=[string]$RunRecord.LastAttemptedStage
        ErrorMessage=$errorMessage;FailedStage=$failedSummary;StageCheckpoints=$stageRows
        OriginalInput=$OriginalInput;OriginalInputSha256=$originalSha;OriginalInputIncludedInCouncilPrompt=$inputIncluded
        FailedStagePromptExcerpt=$failedPromptExcerpt;FailedStagePromptExcerptClipped=$failedPromptWasClipped
        FailedResponseBodyExcerpt=$failedResponseBodyExcerpt;FailedResponseBodyExcerptClipped=$failedResponseBodyWasClipped
        FailedRequestSummary=$failedRequestSummary
        RecoveryPrompt=$recoveryPrompt
    }
    $base=Join-Path $queueRoot ($caseId+'_RecoveryCase')
    $jsonPath=$base+'.json'; $textPath=$base+'.txt'
    $case | ConvertTo-Json -Depth 30 | Set-Content -LiteralPath $jsonPath -Encoding UTF8
    $lines=New-Object System.Collections.Generic.List[string]
    $lines.Add('LOCALAI PIPELINE RECOVERY CASE'); $lines.Add(('Case ID: {0}' -f $caseId)); $lines.Add(('Pipeline: {0}' -f $Definition.Name)); $lines.Add(('Failure class: {0}' -f $failureClass)); $lines.Add(('Deterministic assessment: {0} ({1}; model council required={2})' -f $failureAssessment.Classification,$failureAssessment.Confidence,$failureAssessment.RequiresModelCouncil)); $lines.Add($failureAssessment.Explanation); $lines.Add(('Source run: {0}' -f $RunJsonPath)); $lines.Add(''); $lines.Add('FAILED STAGE'); $lines.Add($failedSummary); $lines.Add(''); $lines.Add('RUN-LEVEL ERROR'); $lines.Add($errorMessage); $lines.Add(''); $lines.Add(('Original input SHA-256: {0}' -f $originalSha)); $lines.Add(('Original input included in council prompt: {0}' -f $inputIncluded)); $lines.Add(('Failed-stage prompt excerpt clipped: {0}' -f $failedPromptWasClipped)); $lines.Add(('HTTP body excerpt clipped: {0}' -f $failedResponseBodyWasClipped)); $lines.Add(''); $lines.Add('RECOVERY PROMPT'); $lines.Add($recoveryPrompt)
    $lines | Set-Content -LiteralPath $textPath -Encoding UTF8
    return [pscustomobject]@{RecoveryCaseId=$caseId;JsonPath=$jsonPath;TextPath=$textPath;FailureClass=$failureClass;Assessment=$failureAssessment}
}
```

### `Launcher\Engine\SelectedModelConfiguration.ps1`
```powershell
# LocalAI Selected Model Configuration bridge v0.1.0
# Applies a verified model-picker preset as an in-memory profile default only.
# Pipeline stages with explicit GenerationPreset values remain unchanged.
function Get-LocalAISelectedModelConfiguration {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$WorkspaceRoot,
        [Parameter(Mandatory=$true)]$ModelContext,
        [Parameter(Mandatory=$true)]$ResolvedProfile
    )
    $baseProfile=$ResolvedProfile.Profile
    $result=[ordered]@{
        Profile=$baseProfile
        SelectedPresetId=''
        SelectedPresetName=''
        SelectionStatus='NotFound'
        SelectionReason='No selected model configuration file exists.'
        SelectionSource=''
    }
    $selectionPath=Join-Path $WorkspaceRoot 'Launcher\State\SelectedModelConfiguration.json'
    if (-not (Test-Path -LiteralPath $selectionPath -PathType Leaf)) {
        return [pscustomobject]$result
    }
    try {
        $selection=Get-LocalAIJsonFile -Path $selectionPath
        $requiredFields=@(
            'ModelFile','ModelLength','ModelLastWriteTime','LaunchProfileSHA256',
            'GenerationProfilePath','GenerationProfileSHA256','GenerationPresetId',
            'GenerationPresetSidecarPath'
        )
        foreach ($field in $requiredFields) {
            if ($null -eq $selection.PSObject.Properties[$field]) {
                throw ('Selected model configuration is missing required field: '+$field)
            }
        }

        $modelFileText=[string]$ModelContext.ModelFile
        if ([string]::IsNullOrWhiteSpace($modelFileText) -or
            -not [string]::Equals([string]$selection.ModelFile,$modelFileText,[System.StringComparison]::OrdinalIgnoreCase)) {
            throw 'Selected configuration does not identify the active model file.'
        }
        if ([System.IO.Path]::IsPathRooted($modelFileText)) {
            $modelPath=[System.IO.Path]::GetFullPath($modelFileText)
        } else {
            $modelPath=[System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot $modelFileText))
        }
        if (-not (Test-Path -LiteralPath $modelPath -PathType Leaf)) {
            throw 'Selected configuration model file is missing.'
        }
        $modelInfo=Get-Item -LiteralPath $modelPath -ErrorAction Stop
        if ([long]$selection.ModelLength -ne [long]$modelInfo.Length) {
            throw 'Selected configuration model length no longer matches the active model file.'
        }
        $actualModelLastWrite=$modelInfo.LastWriteTime.ToString('o')
        if (-not [string]::Equals([string]$selection.ModelLastWriteTime,$actualModelLastWrite,[System.StringComparison]::Ordinal)) {
            throw 'Selected configuration model timestamp no longer matches the active model file.'
        }

        $statePath=[string]$ModelContext.StatePath
        if ([string]::IsNullOrWhiteSpace($statePath) -or -not (Test-Path -LiteralPath $statePath -PathType Leaf)) {
            throw 'Active runtime state is missing; selected configuration cannot be verified.'
        }
        $state=Get-LocalAIJsonFile -Path $statePath
        $activeLaunchHash=''
        if ($null -ne $state.PSObject.Properties['LaunchProfileSHA256']) {
            $activeLaunchHash=[string]$state.LaunchProfileSHA256
        }
        $selectedLaunchHash=[string]$selection.LaunchProfileSHA256
        if ($activeLaunchHash -notmatch '^[0-9a-fA-F]{64}$' -or
            $selectedLaunchHash -notmatch '^[0-9a-fA-F]{64}$' -or
            -not [string]::Equals($selectedLaunchHash,$activeLaunchHash,[System.StringComparison]::OrdinalIgnoreCase)) {
            throw 'Selected configuration launch-profile identity is stale or invalid.'
        }

        $resolvedProfilePath=[System.IO.Path]::GetFullPath([string]$ResolvedProfile.Path)
        $selectedProfilePathText=[string]$selection.GenerationProfilePath
        if ([string]::IsNullOrWhiteSpace($selectedProfilePathText)) {
            throw 'Selected configuration generation-profile path is empty.'
        }
        if ([System.IO.Path]::IsPathRooted($selectedProfilePathText)) {
            $selectedProfilePath=[System.IO.Path]::GetFullPath($selectedProfilePathText)
        } else {
            $selectedProfilePath=[System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot $selectedProfilePathText))
        }
        if (-not [string]::Equals($selectedProfilePath,$resolvedProfilePath,[System.StringComparison]::OrdinalIgnoreCase)) {
            throw 'Selected configuration does not identify the resolved generation profile.'
        }
        $currentProfileHash=(Get-FileHash -LiteralPath $resolvedProfilePath -Algorithm SHA256).Hash.ToLowerInvariant()
        $selectedProfileHash=[string]$selection.GenerationProfileSHA256
        if ($selectedProfileHash -notmatch '^[0-9a-fA-F]{64}$' -or
            -not [string]::Equals($selectedProfileHash,$currentProfileHash,[System.StringComparison]::OrdinalIgnoreCase)) {
            throw 'Selected configuration generation-profile hash is stale or invalid.'
        }

        $presetId=[string]$selection.GenerationPresetId
        if ([string]::IsNullOrWhiteSpace($presetId)) {
            throw 'Selected configuration has no generation preset ID.'
        }
        $sidecarPathText=[string]$selection.GenerationPresetSidecarPath
        if ([string]::IsNullOrWhiteSpace($sidecarPathText)) {
            throw 'Selected configuration has no preset source path.'
        }
        if ([System.IO.Path]::IsPathRooted($sidecarPathText)) {
            $sidecarPath=[System.IO.Path]::GetFullPath($sidecarPathText)
        } else {
            $sidecarPath=[System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot $sidecarPathText))
        }

        $presetDefinition=$null
        $presetParameters=$null
        $selectionSource=''
        if ([string]::Equals($sidecarPath,$resolvedProfilePath,[System.StringComparison]::OrdinalIgnoreCase)) {
            $basePresetMatches=@($baseProfile.Presets | Where-Object {
                [string]::Equals([string]$_.Id,$presetId,[System.StringComparison]::OrdinalIgnoreCase)
            })
            if ($basePresetMatches.Count -ne 1) {
                throw 'Selected model preset is not uniquely present in its generation profile.'
            }
            $presetDefinition=$basePresetMatches[0]
            $presetParameters=$presetDefinition.Parameters
            $selectionSource='GenerationProfile'
        } else {
            if (-not (Test-Path -LiteralPath $sidecarPath -PathType Leaf)) {
                throw 'Selected manual generation preset sidecar is missing.'
            }
            $expectedSidecarHash=[string]$selection.GenerationPresetSidecarSHA256
            if ($expectedSidecarHash -notmatch '^[0-9a-fA-F]{64}$') {
                throw 'Selected manual generation preset sidecar hash is missing or invalid.'
            }
            $actualSidecarHash=(Get-FileHash -LiteralPath $sidecarPath -Algorithm SHA256).Hash.ToLowerInvariant()
            if (-not [string]::Equals($actualSidecarHash,$expectedSidecarHash,[System.StringComparison]::OrdinalIgnoreCase)) {
                throw 'Selected manual generation preset sidecar hash changed.'
            }
            $sidecar=Get-LocalAIJsonFile -Path $sidecarPath
            if (-not [string]::Equals([string]$sidecar.ModelFile,$modelFileText,[System.StringComparison]::OrdinalIgnoreCase) -or
                -not [string]::Equals([string]$sidecar.ParentProfileSHA256,$currentProfileHash,[System.StringComparison]::OrdinalIgnoreCase) -or
                -not [string]::Equals([string]$sidecar.Id,$presetId,[System.StringComparison]::OrdinalIgnoreCase)) {
                throw 'Selected manual generation sidecar does not match the active model/profile/preset identity.'
            }
            $presetDefinition=$sidecar.Preset
            if ($null -eq $presetDefinition) {
                throw 'Selected generation preset sidecar has no Preset object.'
            }
            $presetParameters=$presetDefinition.Parameters
            $selectionSource='ManualSidecar'
        }
        if ($null -eq $presetDefinition -or $null -eq $presetParameters) {
            throw 'Selected generation preset has no valid definition or Parameters object.'
        }

        # Clone before modifying. Neither the resolved profile object nor its file is changed.
        $profileCopy=$baseProfile | ConvertTo-Json -Depth 40 | ConvertFrom-Json
        $chosen=$presetDefinition | ConvertTo-Json -Depth 40 | ConvertFrom-Json
        if ($null -eq $chosen) {
            throw 'Selected generation preset could not be reconstructed from its validated source.'
        }
        $chosen.Id=$presetId
        $chosenNameProperty=$chosen.PSObject.Properties['Name']
        $chosenName=if ($null -ne $chosenNameProperty) { [string]$chosenNameProperty.Value } else { '' }
        if ([string]::IsNullOrWhiteSpace($chosenName)) {
            $selectedNameProperty=$selection.PSObject.Properties['GenerationPresetName']
            if ($null -ne $selectedNameProperty) { $chosenName=[string]$selectedNameProperty.Value }
        }
        if ([string]::IsNullOrWhiteSpace($chosenName)) { throw 'Selected generation preset has no display name.' }
        if ($null -eq $chosenNameProperty) { Add-Member -InputObject $chosen -MemberType NoteProperty -Name 'Name' -Value $chosenName } else { $chosenNameProperty.Value=$chosenName }
        $chosenStatusProperty=$chosen.PSObject.Properties['Status']
        $chosenStatus=if ($null -ne $chosenStatusProperty) { [string]$chosenStatusProperty.Value } else { '' }
        if ([string]::IsNullOrWhiteSpace($chosenStatus)) {
            $selectedStatusProperty=$selection.PSObject.Properties['GenerationPresetStatus']
            if ($null -ne $selectedStatusProperty) { $chosenStatus=[string]$selectedStatusProperty.Value }
        }
        if ([string]::IsNullOrWhiteSpace($chosenStatus)) { throw 'Selected generation preset has no status.' }
        if ($null -eq $chosenStatusProperty) { Add-Member -InputObject $chosen -MemberType NoteProperty -Name 'Status' -Value $chosenStatus } else { $chosenStatusProperty.Value=$chosenStatus }
        $chosen.Parameters=$presetParameters
        foreach ($metadataName in @('Description','Notes','Provenance')) {
            if ($null -eq $chosen.PSObject.Properties[$metadataName]) {
                $defaultText=''
                if ($metadataName -eq 'Provenance') {
                    $defaultText='Selected model configuration; source '+$selectionSource+'.'
                }
                Add-Member -InputObject $chosen -MemberType NoteProperty -Name $metadataName -Value $defaultText
            }
        }
        if ([string]::IsNullOrWhiteSpace([string]$chosen.Provenance)) {
            $chosen.Provenance='Selected model configuration; source '+$selectionSource+'.'
        }
        $kept=@($profileCopy.Presets | Where-Object {
            -not [string]::Equals([string]$_.Id,$presetId,[System.StringComparison]::OrdinalIgnoreCase)
        })
        $profileCopy.Presets=@($kept)+@($chosen)
        $profileCopy.DefaultPreset=$presetId

        # Reuse the engine's sampler validation before exposing this as the default.
        [void](Get-LocalAIPreset -ModelProfile $profileCopy -PresetId $presetId)
        $result.Profile=$profileCopy
        $result.SelectedPresetId=$presetId
        $result.SelectedPresetName=[string]$chosen.Name
        $result.SelectionStatus='Applied'
        $result.SelectionReason='All model, launch-profile, generation-profile and preset-source identity checks passed.'
        $result.SelectionSource=$selectionSource
    } catch {
        $result.SelectionStatus='IgnoredInvalid'
        $result.SelectionReason=$_.Exception.Message
    }
    return [pscustomobject]$result
}
```

### `Launcher\Engine\Benchmarks\ExecutionCampaignEngine.ps1`
```powershell
[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$WorkspaceRoot)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$script:ECWorkspace=[System.IO.Path]::GetFullPath($WorkspaceRoot)
$script:ECJsonUtilityPath=Join-Path $script:ECWorkspace 'Launcher\Engine\Benchmarks\StandaloneBenchmarkUtilities.ps1'
if(-not(Test-Path -LiteralPath $script:ECJsonUtilityPath -PathType Leaf)){throw ('Execution Campaign required dependency is missing: '+$script:ECJsonUtilityPath)}
. $script:ECJsonUtilityPath
if(-not(Get-Command Write-LocalAIJsonAtomically -CommandType Function -ErrorAction SilentlyContinue)){throw 'Execution Campaign JSON utility did not define Write-LocalAIJsonAtomically.'}
$script:ECManifestPath=Join-Path $script:ECWorkspace 'Config\Benchmarks\ExecutionCampaign\ExecutionCampaign_v0.5.json'
$script:ECStatePath=Join-Path $script:ECWorkspace 'Launcher\State\ExecutionCampaign_v0.5.json'
$script:ECRunRoot=Join-Path $script:ECWorkspace 'Logs\Benchmarks\ExecutionCampaign'
$script:ECReviewRoot=Join-Path $script:ECRunRoot 'Reviews'
$script:ECIndexPath=Join-Path $script:ECRunRoot 'RunIndex.jsonl'
$script:ECQwenModuleRoot=Join-Path $script:ECWorkspace 'Launcher\Modules\Qwen35Inference'
$script:ECContextCache=@{}
foreach($d in @((Split-Path -Parent $script:ECStatePath),$script:ECRunRoot,$script:ECReviewRoot)){if(-not(Test-Path -LiteralPath $d -PathType Container)){New-Item -ItemType Directory -Path $d -Force|Out-Null}}
if(-not(Test-Path -LiteralPath $script:ECManifestPath -PathType Leaf)){throw 'Execution campaign manifest is missing.'}
$script:ECManifest=Get-Content -LiteralPath $script:ECManifestPath -Raw -Encoding UTF8|ConvertFrom-Json
if([int]$script:ECManifest.SchemaVersion -ne 1 -or [string]$script:ECManifest.CampaignId -ne 'LocalAI_Execution_Campaign_v0.5'){throw 'Execution campaign manifest identity/schema mismatch.'}
if([int]$script:ECManifest.ExecutionPolicy.ConcurrentGenerations -ne 1){throw 'Concurrent inference is prohibited by the campaign manifest.'}
$script:ECManifestHash=(Get-FileHash -LiteralPath $script:ECManifestPath -Algorithm SHA256).Hash.ToLowerInvariant()
$script:ECRunnerPath=$MyInvocation.MyCommand.Path
$script:ECRunnerHash=(Get-FileHash -LiteralPath $script:ECRunnerPath -Algorithm SHA256).Hash.ToLowerInvariant()
$enginePath=Join-Path $script:ECWorkspace 'Launcher\Engine\PipelineEngine.ps1'
$runtimeManagerPath=Join-Path $script:ECWorkspace 'Launcher\Modules\RuntimeManager\run.ps1'
$script:ECCeilingPath=Join-Path $script:ECWorkspace 'Launcher\Engine\Compute\TemporaryProcessorCeiling.ps1'
if(-not(Test-Path -LiteralPath $enginePath -PathType Leaf)){throw 'PipelineEngine.ps1 is missing.'}
if(-not(Test-Path -LiteralPath $runtimeManagerPath -PathType Leaf)){throw 'Runtime Manager is missing.'}
. $enginePath
. $runtimeManagerPath -WorkspaceRoot $script:ECWorkspace -ModuleRoot (Split-Path -Parent $runtimeManagerPath) -LibraryMode
if(Test-Path -LiteralPath $script:ECCeilingPath -PathType Leaf){. $script:ECCeilingPath}
$script:ECThermalPath=Join-Path $script:ECWorkspace 'Launcher\Engine\Compute\ThermalPacing.ps1'
if(-not(Test-Path -LiteralPath $script:ECThermalPath -PathType Leaf)){throw 'Workload-aware thermal pacing engine is missing.'}
. $script:ECThermalPath
$script:ECConsecutiveHeavyRuns=0
$script:ECConfig=Get-LocalAIJsonFile -Path (Join-Path $script:ECWorkspace 'Config\Launcher.json')
$script:ECBaseUrl='http://127.0.0.1:5001/v1'
if($script:ECConfig.PSObject.Properties.Name -contains 'KoboldCppPort' -and [int]$script:ECConfig.KoboldCppPort -ne 5001){$script:ECBaseUrl=('http://127.0.0.1:{0}/v1' -f [int]$script:ECConfig.KoboldCppPort)}
$script:ECApiKey=''
if($script:ECConfig.PSObject.Properties.Name -contains 'KoboldCppApiKey'){$script:ECApiKey=[string]$script:ECConfig.KoboldCppApiKey}

function Get-ECListenerPid {
    param([int]$Port)
    try {
        $listeners=@(Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction Stop)
        if($listeners.Count -gt 0){return [int]$listeners[0].OwningProcess}
    } catch {
        try {
            $rows=@(netstat.exe -ano -p tcp 2>$null | Select-String -Pattern (':'+$Port+'\s+.*LISTENING\s+(\d+)$'))
            if($rows.Count -gt 0 -and $rows[0].Matches.Count -gt 0){return [int]$rows[0].Matches[0].Groups[1].Value}
        } catch { }
    }
    return 0
}
function Assert-ECNoQwenRuntime {
    $pid8081=Get-ECListenerPid -Port 8081
    $processes=@(Get-Process -ErrorAction SilentlyContinue | Where-Object {$_.ProcessName -match '^(rustingstrata|llama-server)$'})
    if($pid8081 -gt 0 -or $processes.Count -gt 0){
        $details=@()
        if($pid8081 -gt 0){$details+=('8081 listener PID '+$pid8081)}
        foreach($p in $processes){$details+=($p.ProcessName+' PID '+$p.Id)}
        throw ('Qwen/RustingStrata runtime is active or ownership is ambiguous. No KoboldCpp/pipeline generation was started: '+($details -join '; '))
    }
}
function Assert-ECNoKoboldRuntime {
    $port=[int]([uri]$script:ECBaseUrl).Port
    $listener=Get-ECListenerPid -Port $port
    $processes=@(Get-Process -ErrorAction SilentlyContinue | Where-Object {$_.ProcessName -match '^koboldcpp(-.*)?$'})
    if($listener -gt 0 -or $processes.Count -gt 0){
        $details=@()
        if($listener -gt 0){$details+=('Kobold API listener port '+$port+' PID '+$listener)}
        foreach($p in $processes){$details+=($p.ProcessName+' PID '+$p.Id)}
        throw ('KoboldCpp runtime is active or ownership is ambiguous. No RustingStrata server was started: '+($details -join '; '))
    }
}


function Get-ECProperty {
    param($Object,[string]$Name,$Default=$null)
    if($null -eq $Object){return $Default}
    try{$p=$Object.PSObject.Properties[$Name];if($null -ne $p){return $p.Value}}catch{}
    if($Object -is [System.Collections.IDictionary]){try{if($Object.Contains($Name)){return $Object[$Name]}}catch{}}
    return $Default
}
function Get-ECHashText {
    param([string]$Text)
    $sha=[System.Security.Cryptography.SHA256]::Create()
    try{return ([BitConverter]::ToString($sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($Text)))).Replace('-','').ToLowerInvariant()}
    finally{$sha.Dispose()}
}
function Get-ECSha256 {
    param([string]$Path)
    if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){throw ('File missing: '+$Path)}
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}
function ConvertTo-ECJson {
    param($Object)
    return (ConvertTo-Json -InputObject $Object -Depth 40 -Compress)
}
function Write-ECJson {
    param($Object,[string]$Path,[switch]$NoOverwrite)
    $dir=Split-Path -Parent $Path
    if(-not(Test-Path -LiteralPath $dir -PathType Container)){New-Item -ItemType Directory -Path $dir -Force|Out-Null}
    if($NoOverwrite -and (Test-Path -LiteralPath $Path -PathType Leaf)){throw ('Append-only evidence file already exists: '+$Path)}
    $tmp=$Path+'.'+[Guid]::NewGuid().ToString('N')+'.tmp'
    try{
        [System.IO.File]::WriteAllText($tmp,(ConvertTo-Json -InputObject $Object -Depth 40),(New-Object System.Text.UTF8Encoding($false)))
        if(Test-Path -LiteralPath $Path -PathType Leaf){Move-Item -LiteralPath $tmp -Destination $Path -Force}else{[System.IO.File]::Move($tmp,$Path)}
    }finally{if(Test-Path -LiteralPath $tmp -PathType Leaf){Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue}}
}
function Save-ECCampaignState {
    param($State)
    $State.UpdatedAt=(Get-Date).ToString('o')
    Write-ECJson -Object $State -Path $script:ECStatePath
}
function Add-ECRunIndex {
    param($Record)
    $entry=[pscustomobject]@{RunId=$Record.RunId;Phase=$Record.Phase;ModelId=$Record.ModelId;SceneId=$Record.SceneId;PresetId=$Record.PresetId;Status=$Record.Status;EvidencePath=$Record.EvidencePath;CreatedAt=$Record.CreatedAt}
    Add-Content -LiteralPath $script:ECIndexPath -Value (ConvertTo-ECJson -Object $entry) -Encoding UTF8
}
function New-ECJob {
    param([string]$Phase,[string]$ModelId,[string]$SceneId,[string]$PresetId,$Parameters,[int]$Repetition=1,[string]$LaneType='Core',[string]$Status='Queued',[string]$HoldReason='',[string]$ComponentId='',[string]$ExecutionKind='ModelGeneration',[string]$RuntimeId='')
    $laneId=$ModelId+'|'+$SceneId+'|'+$PresetId
    if(-not [string]::IsNullOrWhiteSpace($RuntimeId)){$laneId=$RuntimeId+'|'+$laneId}
    $jobId=$Phase+'|'+$ModelId+'|'+$SceneId+'|'+$PresetId+'|R'+$Repetition
    return [pscustomobject]@{
        JobId=$jobId;Phase=$Phase;LaneId=$laneId;LaneType=$LaneType;ComponentId=$ComponentId;ExecutionKind=$ExecutionKind;RuntimeId=$RuntimeId;ModelId=$ModelId;SceneId=$SceneId
        PresetId=$PresetId;Parameters=$Parameters;Repetition=$Repetition;ReplicationIndex=1;Status=$Status
        Attempts=0;CreatedAt=(Get-Date).ToString('o');StartedAt=$null;CompletedAt=$null;RunId='';EvidencePath=''
        LastError='';HoldReason=$HoldReason;AttemptHistory=@();ContextTokens=0;ContextPlanHash='';ReviewStatus='Pending';ReuseFromPilotRunId='';DistillerRunId='';DistillerModelId='';DistillerEvidencePath='';PacketSHA256='';PromptTokens=0;ReferenceRunId=''
    }
}
function Test-ECGemmaArchivedPairContract {
    param($Evidence)
    $errors=New-Object System.Collections.ArrayList
    $control=$Evidence.Control;$candidate=$Evidence.SpeculativeB
    if([string]$Evidence.PairId -ne 'GEMMA-G0-G5-ARCHIVED-MATCHED-BM-SYNTH-001'){[void]$errors.Add('PairIdentityMismatch')}
    foreach($row in @(@{Object=$control;Name='G0'},@{Object=$candidate;Name='G5'})){
        $run=$row.Object
        if([string]$run.ModelId -ne 'Gemma-4-26B-A4B'){[void]$errors.Add(($row.Name+'ModelMismatch'))}
        if([string]$run.SceneId -ne 'BM-SYNTH-001' -or [string]$run.SceneSHA256 -ne [string]$Evidence.MatchContract.SceneSHA256){[void]$errors.Add(($row.Name+'SceneMismatch'))}
        if([string]$run.ModelProfileSHA256 -ne [string]$Evidence.MatchContract.ModelProfileSHA256){[void]$errors.Add(($row.Name+'ModelProfileMismatch'))}
        if([string]$run.LaunchProfileId -ne 'CONTROL-CTX3072' -or [string]$run.LaunchProfileSHA256 -ne [string]$Evidence.MatchContract.LaunchProfileSHA256){[void]$errors.Add(($row.Name+'LaunchProfileMismatch'))}
        if([int]$run.ConfiguredContextTokens -ne 3072 -or [int]$run.RuntimeContextTokens -ne 3072 -or [int]$run.ContextLimitTokens -ne 3072){[void]$errors.Add(($row.Name+'ContextMismatch'))}
        if([int]$run.OutputTokenAllowance -ne 2048 -or [int]$run.RequestedMaxTokens -ne 2048 -or [int]$run.AppliedMaxTokens -ne 2048){[void]$errors.Add(($row.Name+'OutputBudgetMismatch'))}
        if([string]$run.Status -ne 'Completed' -or [string]$run.FinishReason -ne 'stop' -or $run.WasTruncated -ne $false -or [string]$run.OutputIntegrityStatus -ne 'Complete'){[void]$errors.Add(($row.Name+'OutputIntegrityFailure'))}
        if([string]$run.SemanticScore -ne 'PendingHumanReview' -or [string]::IsNullOrWhiteSpace([string]$run.FinalOutput)){[void]$errors.Add(($row.Name+'SemanticReviewStateInvalid'))}
        if([string]$run.RuntimeProcessCommandLine -notmatch '--contextsize 3072'){[void]$errors.Add(($row.Name+'RuntimeCommandContextMismatch'))}
        if([string]::IsNullOrWhiteSpace([string]$run.GitBlobSHA) -or [string]::IsNullOrWhiteSpace([string]$run.RunId)){[void]$errors.Add(($row.Name+'ProvenanceMissing'))}
    }
    if([string]$control.OriginalInput -cne [string]$candidate.OriginalInput){[void]$errors.Add('InputPromptMismatch')}
    if([int]$control.PromptTokens -ne [int]$candidate.PromptTokens){[void]$errors.Add('PromptTokenMismatch')}
    if([int]$control.CompletionTokens -lt 1 -or [int]$candidate.CompletionTokens -lt 1){[void]$errors.Add('CompletionUsageMissing')}
    if([string]$control.PresetId -ne 'G0-Observed' -or [double]$control.SamplerParameters.temperature -ne 1.0 -or [double]$control.SamplerParameters.top_p -ne 0.95 -or [int]$control.SamplerParameters.top_k -ne 64){[void]$errors.Add('G0SamplerMismatch')}
    if([string]$candidate.PresetId -ne 'G5-Speculative-B' -or [double]$candidate.SamplerParameters.temperature -ne 0.5 -or [double]$candidate.SamplerParameters.top_p -ne 0.9 -or [int]$candidate.SamplerParameters.top_k -ne 40){[void]$errors.Add('G5SamplerMismatch')}
    $budgetMatches=([int]$Evidence.MatchContract.OutputTokenAllowance -eq [int]$Evidence.CurrentCampaignScene.MaxTokens)
    return [pscustomobject]@{Passed=([bool]($errors.Count -eq 0));Errors=@($errors.ToArray());PairMatchedAtHistoricalContext=[bool]($errors.Count -eq 0);HistoricalOutputAllowance=[int]$Evidence.MatchContract.OutputTokenAllowance;CurrentSceneMaxTokens=[int]$Evidence.CurrentCampaignScene.MaxTokens;OutputAllowanceMatchesCurrentScene=[bool]$budgetMatches;RepeatabilityEstablished=$false;PromotionAllowed=$false}
}
function New-ECGemmaSpeculativeJobs {
    param([System.Collections.ArrayList]$Jobs,$SpeculativeLane)
    $g4=$SpeculativeLane.Gemma.G4Viability
    if($null -eq $g4){return 0}
    if(@($Jobs|Where-Object {$_.ComponentId -eq [string]$g4.ComponentId -or $_.Phase -eq [string]$g4.Phase}).Count -gt 0){throw 'A G4 viability lane already exists in the initialization collection.'}
    $job=New-ECJob -Phase ([string]$g4.Phase) -ModelId ([string]$g4.ModelId) -SceneId ([string]$g4.SceneId) -PresetId ([string]$g4.PresetId) -Parameters $g4.Parameters -Repetition 1 -LaneType 'SpeculativeViability' -Status 'HeldForReview' -HoldReason 'One-shot G4 high-exploration viability lane. Explicit release rationale required; no automatic release or retry.' -ComponentId ([string]$g4.ComponentId) -ExecutionKind 'ModelGeneration'
    $job|Add-Member -NotePropertyName MaximumGenerationAttempts -NotePropertyValue ([int]$g4.MaximumGenerationAttempts)
    $job|Add-Member -NotePropertyName OneShot -NotePropertyValue $true
    $job|Add-Member -NotePropertyName RequiredContextTokens -NotePropertyValue ([int]$g4.ContextTokens)
    $job|Add-Member -NotePropertyName ExpectedMaxTokens -NotePropertyValue ([int]$g4.CurrentSceneMaxTokens)
    $job.ReferenceRunId=[string]$g4.PreviousRunId
    $job|Add-Member -NotePropertyName SceneDefinitionSHA256 -NotePropertyValue '' -Force
    $job|Add-Member -NotePropertyName ReleaseRationale -NotePropertyValue '' -Force
    $job|Add-Member -NotePropertyName ReleasedAt -NotePropertyValue '' -Force
    [void]$Jobs.Add($job)
    return 1
}
function Get-ECGemmaArchivedPairEvidence {
    $definition=$script:ECManifest.ComponentEconomy.Metrics.SpeculativeAndRefinementLanes.Gemma.G0G5ArchivedMatchedPair
    $path=Join-Path $script:ECWorkspace ([string]$definition.EvidencePath)
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw ('G0/G5 archived pair evidence is missing: '+$path)}
    $evidence=Get-Content -LiteralPath $path -Raw -Encoding UTF8|ConvertFrom-Json
    $validation=Test-ECGemmaArchivedPairContract -Evidence $evidence
    if(-not $validation.Passed){throw ('G0/G5 archived pair evidence failed matched-contract validation: '+(@($validation.Errors)-join ', '))}
    return [pscustomobject]@{Evidence=$evidence;Validation=$validation;Path=$path}
}
function Set-ECGemmaArchivedPairReview {
    param([ValidateSet('PROMISING_FOR_REFINEMENT','NO_FURTHER_TEST','REGRESSED','INSUFFICIENT_EVIDENCE')][string]$Decision,[Parameter(Mandatory=$true)][string]$Rationale)
    if([string]::IsNullOrWhiteSpace($Rationale)){throw 'A semantic review rationale is required.'}
    $archive=Get-ECGemmaArchivedPairEvidence
    $state=Get-ECState
    if($null -eq $state.PSObject.Properties['ComponentReviews']){$state|Add-Member -NotePropertyName ComponentReviews -NotePropertyValue ([pscustomobject]@{})}
    $pair=$archive.Evidence
    $record=[pscustomobject]@{
        SchemaVersion=1;PairId=[string]$pair.PairId;ReviewedAt=(Get-Date).ToString('o')
        Decision=$Decision;Rationale=$Rationale;Reviewer='Local operator'
        ControlRunId=[string]$pair.Control.RunId;CandidateRunId=[string]$pair.SpeculativeB.RunId
        ControlGitBlobSHA=[string]$pair.Control.GitBlobSHA;CandidateGitBlobSHA=[string]$pair.SpeculativeB.GitBlobSHA
        MatchedContextTokens=3072;MatchedHistoricalOutputAllowance=2048;CurrentSceneMaxTokens=[int]$archive.Validation.CurrentSceneMaxTokens
        OutputBudgetMatchesCurrentScene=[bool]$archive.Validation.OutputAllowanceMatchesCurrentScene
        SemanticReviewStatus='HumanReviewed';RepeatabilityStatus='NOT_ESTABLISHED'
        NextStep=$(if($Decision -eq 'PROMISING_FOR_REFINEMENT'){'Candidate may enter a separately approved repeat/refinement design; no queue is released.'}else{'No automatic follow-up; preserve as reviewed historical evidence.'})
        PresetPromotion='NOT_AUTHORIZED';QueueRelease='NOT_AUTHORIZED'
    }
    $reviewPath=Join-Path $script:ECReviewRoot ($pair.PairId+'.review.'+(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'.json')
    Write-ECJson -Object $record -Path $reviewPath -NoOverwrite
    $state.ComponentReviews|Add-Member -NotePropertyName GEMMA_G0_G5_ARCHIVE_PAIR -NotePropertyValue ([pscustomobject]@{ReviewPath=$reviewPath;Decision=$Decision;ReviewedAt=$record.ReviewedAt;ControlRunId=$record.ControlRunId;CandidateRunId=$record.CandidateRunId;RepeatabilityStatus='NOT_ESTABLISHED';PresetPromotion='NOT_AUTHORIZED'}) -Force
    Save-ECCampaignState -State $state
    return $record
}
function Release-ECGemmaG4Viability {
    param([Parameter(Mandatory=$true)][string]$Rationale)
    if([string]::IsNullOrWhiteSpace($Rationale)){throw 'A written G4 viability release rationale is required.'}
    $state=Get-ECState
    $lane=$script:ECManifest.ComponentEconomy.Metrics.SpeculativeAndRefinementLanes.Gemma.G4Viability
    $jobs=@($state.Jobs|Where-Object {$_.ComponentId -eq [string]$lane.ComponentId -and $_.Phase -eq [string]$lane.Phase})
    if($jobs.Count -ne 1){throw 'Expected exactly one held G4 viability job.'}
    $job=$jobs[0]
    if([string]$job.Status -ne 'HeldForReview' -or [int]$job.Attempts -ne 0 -or [int]$job.MaximumGenerationAttempts -ne 1){throw 'G4 viability is one-shot and can be released only from its initial hold before any attempt.'}
    $scene=Get-ECScene -SceneId ([string]$lane.SceneId)
    if([int]$scene.Scene.MaxTokens -ne [int]$lane.CurrentSceneMaxTokens){throw 'BM-SYNTH-001 MaxTokens changed after the G4 viability definition; release is held for review.'}
    $job.SceneDefinitionSHA256=$scene.SHA256;$job.RequiredContextTokens=[int]$lane.ContextTokens
    $job.ContextTokens=[int]$lane.ContextTokens;$job.ExpectedMaxTokens=[int]$scene.Scene.MaxTokens
    $job.ReleaseRationale=$Rationale;$job.ReleasedAt=(Get-Date).ToString('o')
    $job.Status='Queued';$job.HoldReason='Explicitly released one-shot G4 viability retest at exact context 3072 and current scene MaxTokens; no retry or promotion.'
    Save-ECCampaignState -State $state
}
function Invoke-ECGemmaG4Viability {
    Assert-ECNoQwenRuntime
    $state=Get-ECState
    $lane=$script:ECManifest.ComponentEconomy.Metrics.SpeculativeAndRefinementLanes.Gemma.G4Viability
    $jobs=@($state.Jobs|Where-Object {$_.ComponentId -eq [string]$lane.ComponentId -and $_.Phase -eq [string]$lane.Phase})
    if($jobs.Count -ne 1){throw 'Expected exactly one G4 viability job.'}
    $job=$jobs[0]
    if([string]$job.Status -ne 'Queued' -or [int]$job.Attempts -ne 0 -or [int]$job.MaximumGenerationAttempts -ne 1){throw 'G4 viability is not explicitly released or has already consumed its one permitted attempt.'}
    $scene=Get-ECScene -SceneId ([string]$lane.SceneId)
    if([string]$scene.SHA256 -ne [string]$job.SceneDefinitionSHA256 -or [int]$scene.Scene.MaxTokens -ne [int]$job.ExpectedMaxTokens){throw 'BM-SYNTH scene definition or output allowance changed after release; no generation dispatched.'}
    Invoke-ECLegacyPhase -Phase ([string]$lane.Phase)
    $after=Get-ECState
    $result=@($after.Jobs|Where-Object {$_.JobId -eq $job.JobId})|Select-Object -First 1
    Write-Host ('G4 one-shot viability result: '+$result.Status+' | RunId='+$result.RunId+' | Evidence='+$result.EvidencePath) -ForegroundColor Green
}

function Get-ECConditionParameters {
    param($Condition)
    $parameters=Get-ECProperty -Object $Condition -Name 'Parameters' -Default $null
    if($null -ne $parameters){return $parameters}
    $values=[ordered]@{}
    foreach($property in $Condition.PSObject.Properties){
        if($property.Name -in @('Id','InitialStatus','Note','SourceRunId','ThinkingModeRequested','ThinkingModeControlStatus')){continue}
        $values[$property.Name]=$property.Value
    }
    return [pscustomobject]$values
}
function Add-ECConditionJobs {
    param([System.Collections.ArrayList]$Jobs,[string]$Phase,[string]$ModelId,[string]$SceneId,[object[]]$Conditions,[int]$Repetitions,[string]$LaneType='Core')
    foreach($condition in $Conditions){
        $status=[string](Get-ECProperty -Object $condition -Name 'InitialStatus' -Default 'Queued')
        $reason=[string](Get-ECProperty -Object $condition -Name 'Note' -Default '')
        for($r=1;$r -le $Repetitions;$r++){
            [void]$Jobs.Add((New-ECJob -Phase $Phase -ModelId $ModelId -SceneId $SceneId -PresetId ([string]$condition.Id) -Parameters (Get-ECConditionParameters -Condition $condition) -Repetition $r -LaneType $LaneType -Status $status -HoldReason $reason))
        }
    }
}
function Initialize-ECCampaignState {
    $jobs=New-Object System.Collections.ArrayList
    foreach($model in @($script:ECManifest.QwenModels)){
        $suffix='Q4';$status='HeldForRepair';$reason='Requires exact Qwen4 GGUF/PLE/runtime/API/unload/stop qualification.'
        if([string]$model.ModelId -like 'Qwen3.6*'){$suffix='Q36';$status='Queued';$reason=''}
        $phase='QWEN_PILOT_'+$suffix
        foreach($scene in @($script:ECManifest.QwenScenes)){
            [void]$jobs.Add((New-ECJob -Phase $phase -ModelId ([string]$model.ModelId) -SceneId ([string]$scene.BenchmarkId) -PresetId ([string]$model.BaselinePreset.Id) -Parameters $model.BaselinePreset.Parameters -LaneType 'PilotBaseline' -Status $status -HoldReason $reason))
        }
        foreach($probe in @($model.CompoundPresets)){
            [void]$jobs.Add((New-ECJob -Phase $phase -ModelId ([string]$model.ModelId) -SceneId ([string]$probe.ProbeScene) -PresetId ([string]$probe.Id) -Parameters $probe.Parameters -LaneType 'PilotCompoundProbe' -Status $status -HoldReason $reason))
        }
    }
    foreach($model in @($script:ECManifest.LegacyModels)){
        switch([string]$model.ModelId){
            'Gemma-4-26B-A4B' {
                Add-ECConditionJobs -Jobs $jobs -Phase 'LEGACY_CORE' -ModelId $model.ModelId -SceneId $model.PrimaryScene -Conditions @($model.PrimaryConditions) -Repetitions 3
                $base=[pscustomobject]@{Id='GEMMA-SEMANTIC-BASE';Parameters=[pscustomobject]@{temperature=1.0;top_p=0.95;top_k=64}}
                Add-ECConditionJobs -Jobs $jobs -Phase 'LEGACY_CORE' -ModelId $model.ModelId -SceneId $model.CrossValidationScene -Conditions @($base) -Repetitions 3
                $hold=[pscustomobject]@{Id='GEMMA-SEMANTIC-WINNER';Parameters=$base.Parameters;InitialStatus='HeldForReview';Note='Release only after human selection of the primary-ladder winner.'}
                Add-ECConditionJobs -Jobs $jobs -Phase 'LEGACY_CORE' -ModelId $model.ModelId -SceneId $model.CrossValidationScene -Conditions @($hold) -Repetitions 3 -LaneType 'WinnerCrossValidation'
            }
            'Phi-4-mini-instruct' {
                Add-ECConditionJobs -Jobs $jobs -Phase 'LEGACY_CORE' -ModelId $model.ModelId -SceneId $model.PrimaryScene -Conditions @($model.PrimaryConditions) -Repetitions 3
                $base=[pscustomobject]@{Id='PHI-SEMANTIC-BASE';Parameters=[pscustomobject]@{temperature=0.0;top_p=0.95;top_k=20;rep_pen=1.0;presence_penalty=1.5}}
                Add-ECConditionJobs -Jobs $jobs -Phase 'LEGACY_CORE' -ModelId $model.ModelId -SceneId $model.CrossValidationScene -Conditions @($base) -Repetitions 3
                $hold=[pscustomobject]@{Id='PHI-SEMANTIC-WINNER';Parameters=$base.Parameters;InitialStatus='HeldForReview';Note='Release only after human selection of the primary-ladder winner.'}
                Add-ECConditionJobs -Jobs $jobs -Phase 'LEGACY_CORE' -ModelId $model.ModelId -SceneId $model.CrossValidationScene -Conditions @($hold) -Repetitions 3 -LaneType 'WinnerCrossValidation'
            }
            'Nemotron-3-Nano-4B' { Add-ECConditionJobs -Jobs $jobs -Phase 'LEGACY_CORE' -ModelId $model.ModelId -SceneId $model.PrimaryScene -Conditions @($model.PrimaryConditions) -Repetitions 3 }
            'DeepSeek-R1-Distill-Llama-8B-Uncensored' { Add-ECConditionJobs -Jobs $jobs -Phase 'LEGACY_CORE' -ModelId $model.ModelId -SceneId $model.PrimaryScene -Conditions @($model.PrimaryConditions) -Repetitions 3 }
        }
    }
    $nemo=@($script:ECManifest.LegacyModels|Where-Object {$_.ModelId -eq 'Nemotron-3-Nano-4B'})|Select-Object -First 1
    Add-ECConditionJobs -Jobs $jobs -Phase 'NEMOTRON_CONDITIONAL' -ModelId $nemo.ModelId -SceneId $nemo.PrimaryScene -Conditions @($nemo.ConditionalFollowups) -Repetitions 3 -LaneType 'Conditional'
    foreach($job in @($jobs|Where-Object {$_.Phase -eq 'NEMOTRON_CONDITIONAL'})){$job.Status='HeldForReview';$job.HoldReason='Conditional follow-up requires human-reviewed repeatable N4 advantage over baseline.'}
    foreach($lane in @($script:ECManifest.ComponentEconomy.Lanes)){
        $componentId=[string]$lane.ComponentId
        if($componentId -eq 'BM-TRACK-001'){
            foreach($candidate in @($lane.Candidates)){
                [void]$jobs.Add((New-ECJob -Phase 'BM_TRACK_PILOT' -ModelId ([string]$candidate.ModelId) -SceneId 'BM-TRACK-001' -PresetId ([string]$candidate.PresetId) -Parameters $candidate.Parameters -Repetition 1 -LaneType 'ComponentPilot' -Status ([string]$candidate.InitialStatus) -ComponentId $componentId))
            }
        } elseif($componentId -eq 'BM-DISTILL-001'){
            foreach($candidateId in @($lane.CandidateModelIds)){
                $candidateModel=@($script:ECManifest.LegacyModels|Where-Object {$_.ModelId -eq $candidateId})|Select-Object -First 1
                if($null -eq $candidateModel){throw ('BM-DISTILL candidate is not a registered legacy model: '+$candidateId)}
                $candidateCondition=@($candidateModel.PrimaryConditions|Select-Object -First 1)[0]
                $candidateParameters=Get-ECConditionParameters -Condition $candidateCondition
                $candidatePreset='DISTILL-PACKET-'+([string]$candidateId).ToUpperInvariant().Replace('-','_')
                [void]$jobs.Add((New-ECJob -Phase 'BM_DISTILL_PACKET' -ModelId $candidateId -SceneId 'BM-DISTILL-001' -PresetId $candidatePreset -Parameters $candidateParameters -Repetition 1 -LaneType 'ComponentCandidate' -Status 'HeldForReview' -HoldReason 'Await BM-TRACK-001 hard-gate evidence and human helper selection.' -ComponentId $componentId))
            }
            $gemma=@($script:ECManifest.LegacyModels|Where-Object {$_.ModelId -eq 'Gemma-4-26B-A4B'})|Select-Object -First 1
            $base=@($gemma.PrimaryConditions|Where-Object {$_.Id -eq 'GEMMA-T10-BASE'})|Select-Object -First 1
            $gemmaParameters=Get-ECConditionParameters -Condition $base
            foreach($compare in @('DIRECT','ASSISTED')){
                [void]$jobs.Add((New-ECJob -Phase 'BM_DISTILL_GEMMA_COMPARE' -ModelId 'Gemma-4-26B-A4B' -SceneId 'BM-DISTILL-CONTINUATION-001' -PresetId ('GEMMA-DISTILL-'+$compare) -Parameters $gemmaParameters -Repetition 1 -LaneType 'ComponentComparison' -Status 'HeldForReview' -HoldReason 'Release only after one helper packet passes deterministic checks and receives human semantic approval.' -ComponentId $componentId))
            }
        } elseif($componentId -eq 'BM-ROUTE-001'){
            foreach($case in @($lane.Cases)){
                [void]$jobs.Add((New-ECJob -Phase 'BM_ROUTE_FIXTURE' -ModelId 'DeterministicController' -SceneId 'BM-ROUTE-001' -PresetId ([string]$case.PresetId) -Parameters ([pscustomobject]@{Scenario=[string]$case.Scenario}) -Repetition 1 -LaneType 'DeterministicFixture' -Status 'Queued' -ComponentId $componentId -ExecutionKind 'DeterministicFixture'))
            }
        }
    }
    $specLanes=Get-ECProperty -Object (Get-ECProperty -Object (Get-ECProperty -Object $script:ECManifest.ComponentEconomy -Name 'Metrics' -Default $null) -Name 'SpeculativeAndRefinementLanes' -Default $null) -Name 'Gemma' -Default $null
    if($null -ne $specLanes){[void](New-ECGemmaSpeculativeJobs -Jobs $jobs -SpeculativeLane ([pscustomobject]@{Gemma=$specLanes}))}
    if($null -ne $script:ECManifest.KestrelDirectComparator){
        $kestrel=$script:ECManifest.KestrelDirectComparator
        $job=New-ECJob -Phase ([string]$kestrel.Phase) -ModelId ([string]$kestrel.ModelId) -SceneId 'KESTREL-SHELF-001' -PresetId ([string]$kestrel.GenerationPreset) -Parameters $null -Repetition 1 -LaneType 'SingleModelComparator' -Status ([string]$kestrel.InitialStatus) -HoldReason 'One-shot direct Gemma comparator held for exact-source/calculation-plan readiness and explicit release.' -ComponentId ([string]$kestrel.ComponentId) -ExecutionKind 'SingleModelPipeline'
        $job|Add-Member -NotePropertyName GenerationCount -NotePropertyValue 0
        $job|Add-Member -NotePropertyName GenerationMayHaveStarted -NotePropertyValue $false
        $job|Add-Member -NotePropertyName PipelineDefinitionSHA256 -NotePropertyValue ''
        $job|Add-Member -NotePropertyName SourceSHA256 -NotePropertyValue ''
        $job|Add-Member -NotePropertyName FactsSHA256 -NotePropertyValue ''
        $job|Add-Member -NotePropertyName CalculationPlanSHA256 -NotePropertyValue ''
        [void]$jobs.Add($job)
    }
    $state=[pscustomobject]@{
        SchemaVersion=1;CampaignId=[string]$script:ECManifest.CampaignId;CampaignVersion=[string]$script:ECManifest.CampaignVersion
        ManifestSHA256=$script:ECManifestHash;RunnerSHA256=$script:ECRunnerHash;CreatedAt=(Get-Date).ToString('o');UpdatedAt=(Get-Date).ToString('o')
        Status='Prepared';ExecutionPolicy=$script:ECManifest.ExecutionPolicy;PilotReviews=[pscustomobject]@{};WinnerSelections=[pscustomobject]@{};ComponentReviews=[pscustomobject]@{}
        Jobs=@($jobs.ToArray());CampaignNotes=@('Run evidence is append-only. Queue/checkpoint state is mutable.','Human review is required for semantic qualification and preset promotion.','The user-local Standalone Workbench v0.17.0 pair is not modified.')
    }
    Save-ECCampaignState -State $state
    return $state
}
function Get-ECState {
    if(-not(Test-Path -LiteralPath $script:ECStatePath -PathType Leaf)){return Initialize-ECCampaignState}
    $state=Get-Content -LiteralPath $script:ECStatePath -Raw -Encoding UTF8|ConvertFrom-Json
    if([int]$state.SchemaVersion -ne 1 -or [string]$state.CampaignId -ne [string]$script:ECManifest.CampaignId -or [string]$state.ManifestSHA256 -ne $script:ECManifestHash){throw 'Existing execution campaign state belongs to a different manifest version. It was not overwritten.'}
    $recovered=$false
    foreach($job in @($state.Jobs)){
        if($null -eq $job.PSObject.Properties['AttemptHistory']){$job|Add-Member -NotePropertyName AttemptHistory -NotePropertyValue @()}
        if($null -eq $job.PSObject.Properties['ReplicationIndex']){$job|Add-Member -NotePropertyName ReplicationIndex -NotePropertyValue 1}
        if([string]$job.Status -eq 'Running'){
            $job.Status='Interrupted';$job.CompletedAt=(Get-Date).ToString('o')
            $job.LastError='Controller restarted while job was Running. Previous attempt preserved; explicit RESUME is required.'
            $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;Status='Interrupted';RunId=$job.RunId;EvidencePath=$job.EvidencePath;CompletedAt=$job.CompletedAt;Error=$job.LastError})
            $recovered=$true
        }
    }
    if($null -eq $state.PSObject.Properties['PilotReviews']){$state|Add-Member -NotePropertyName PilotReviews -NotePropertyValue ([pscustomobject]@{})}
    if($null -eq $state.PSObject.Properties['WinnerSelections']){$state|Add-Member -NotePropertyName WinnerSelections -NotePropertyValue ([pscustomobject]@{})}
    if($recovered){Save-ECCampaignState -State $state}
    return $state
}
function Get-ECDistillContinuationPrompt {
    param([string]$Arm,[string]$SourceUserPrompt,[string]$TaskUserPrompt,[string]$Packet='')
    $sourceParts=$SourceUserPrompt -split '(?m)^TASK\s*$',2
    if($sourceParts.Count -lt 2){throw 'Original Ticket 417 source/constraints could not be separated from the distillation instructions.'}
    if($Arm -eq 'DIRECT'){
        return [pscustomobject]@{UserPrompt=$sourceParts[0].Trim()+[Environment]::NewLine+[Environment]::NewLine+$TaskUserPrompt;InputMode='FullSourceReplacementControl'}
    }
    if($Arm -eq 'ASSISTED'){
        if([string]::IsNullOrWhiteSpace($Packet)){throw 'Assisted continuation requires a non-empty validated compact packet.'}
        $reference='CANONICAL SOURCE REFERENCE: Ticket 417; source IDs F01-F12 and constraints C01-C07 refer to the read-only source record. The full source text is not repeated in this assisted request.'
        return [pscustomobject]@{UserPrompt=$Packet+[Environment]::NewLine+[Environment]::NewLine+$reference+[Environment]::NewLine+[Environment]::NewLine+$TaskUserPrompt;InputMode='ValidatedCompactPacketReplacement'}
    }
    throw ('Unknown BM-DISTILL arm: '+$Arm)
}
function Get-ECDistillContinuationSceneInfo {
    param($Job)
    $sourceInfo=Get-ECScene -SceneId 'BM-DISTILL-001'
    $taskInfo=Get-ECScene -SceneId 'BM-DISTILL-CONTINUATION-001'
    $packet=''
    if([string]$Job.PresetId -eq 'GEMMA-DISTILL-ASSISTED'){
        if(-not(Test-Path -LiteralPath ([string]$Job.DistillerEvidencePath) -PathType Leaf)){throw 'Approved compact packet evidence is missing.'}
        $helper=Get-Content -LiteralPath ([string]$Job.DistillerEvidencePath) -Raw -Encoding UTF8|ConvertFrom-Json
        if([string]$helper.RunId -ne [string]$Job.DistillerRunId -or $null -eq $helper.ComponentPacketValidation -or $helper.ComponentPacketValidation.Passed -ne $true){throw 'Assisted packet evidence failed identity or deterministic validation.'}
        $packet=[string]$helper.VisibleOutput
    }
    $arm='DIRECT'
    if([string]$Job.PresetId -eq 'GEMMA-DISTILL-ASSISTED'){$arm='ASSISTED'}
    $built=Get-ECDistillContinuationPrompt -Arm $arm -SourceUserPrompt ([string]$sourceInfo.Scene.UserPrompt) -TaskUserPrompt ([string]$taskInfo.Scene.UserPrompt) -Packet $packet
    $scene=[pscustomobject]@{BenchmarkId='BM-DISTILL-CONTINUATION-001';SystemPrompt=[string]$taskInfo.Scene.SystemPrompt;UserPrompt=$built.UserPrompt;MaxTokens=700}
    $promptJson=ConvertTo-ECJson -Object @(@{role='system';content=$scene.SystemPrompt},@{role='user';content=$scene.UserPrompt})
    return [pscustomobject]@{Scene=$scene;Path=$taskInfo.Path;SHA256=(Get-ECHashText -Text $promptJson);InputMode=$built.InputMode}
}

function Get-ECScene {
    param([string]$SceneId)
    if($SceneId -eq 'BM-TRACE-001'){$path=Join-Path $script:ECWorkspace 'Config\Benchmarks\ExecutionCampaign\Scenes\BM-TRACE-001.json'}
    else{$path=Join-Path $script:ECWorkspace ('Config\Benchmarks\Standalone\Scenes\'+$SceneId+'.json')}
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw ('Scene missing: '+$SceneId)}
    $scene=Get-Content -LiteralPath $path -Raw -Encoding UTF8|ConvertFrom-Json
    if([string]$scene.BenchmarkId -ne $SceneId){throw ('Scene identity mismatch: '+$SceneId)}
    foreach($field in @('SystemPrompt','UserPrompt','MaxTokens')){if($null -eq $scene.PSObject.Properties[$field]){throw ('Scene missing required field '+$field+': '+$SceneId)}}
    return [pscustomobject]@{Scene=$scene;Path=$path;SHA256=(Get-ECSha256 -Path $path)}
}
function Get-ECModelDefinition {
    param([string]$ModelId)
    $hits=@($script:ECManifest.LegacyModels|Where-Object {$_.ModelId -eq $ModelId})
    if($hits.Count -ne 1){throw ('Legacy model not uniquely registered: '+$ModelId)}
    return $hits[0]
}
function Get-ECModelBinding {
    param($Model)
    $definition=Get-LocalAIModelProfileDefinitionById -WorkspaceRoot $script:ECWorkspace -ProfileId ([string]$Model.ProfileId)
    if(-not $definition.Profile.ReadyForGeneration){throw ('Model profile is not ready: '+$Model.ProfileId)}
    $relative=Resolve-LocalAIModelFileForProfile -WorkspaceRoot $script:ECWorkspace -ProfileDefinition $definition
    $full=[System.IO.Path]::GetFullPath((Join-Path $script:ECWorkspace $relative))
    if(-not(Test-Path -LiteralPath $full -PathType Leaf)){throw ('Model GGUF missing: '+$full)}
    return [pscustomobject]@{Profile=$definition.Profile;ProfilePath=$definition.Path;ModelFile=$relative;FullPath=$full;FileInfo=(Get-Item -LiteralPath $full)}
}
function Get-ECMessages {
    param($Profile,$Scene)
    if([string]$Profile.SystemPromptPolicy -eq 'UserMessageOnly'){
        return ,@(@{role='user';content=([string]$Scene.SystemPrompt+[Environment]::NewLine+[Environment]::NewLine+[string]$Scene.UserPrompt).Trim()})
    }
    return ,@(@{role='system';content=[string]$Scene.SystemPrompt},@{role='user';content=[string]$Scene.UserPrompt})
}
function Get-ECContextPlan {
    param([string]$ModelId,[string]$ModelFile,$Profile,$SceneInfo,[int]$RequiredContextTokens=0)
    $scene=$SceneInfo.Scene
    $key=$ModelId+'|'+$SceneInfo.SHA256+'|'+[string]$Profile.SystemPromptPolicy+'|CTX='+[string]$RequiredContextTokens
    if($script:ECContextCache.ContainsKey($key)){return $script:ECContextCache[$key]}
    $messages=Get-ECMessages -Profile $Profile -Scene $scene
    $promptTokens=Get-LocalAIKoboldMessageTokenCount -BaseUrl $script:ECBaseUrl -Messages $messages
    $liveContext=Get-LocalAIKoboldContextLimit -BaseUrl $script:ECBaseUrl
    $launchProfilePath=Get-OrCreateKoboldLaunchProfile -ModelFile $ModelFile -FullModelPath ([System.IO.Path]::GetFullPath((Join-Path $script:ECWorkspace $ModelFile)))
    $launchProfile=Get-LocalAIJsonFile -Path $launchProfilePath
    $originalContext=[int]$launchProfile.ContextSize
    $required=[int]$promptTokens+[int]$scene.MaxTokens+[int]$script:ECManifest.ContextPlanner.SafetyMarginTokens
    if($RequiredContextTokens -gt 0){
        if($required -gt $RequiredContextTokens){throw ('ContextFitFailure: '+$ModelId+'/'+$scene.BenchmarkId+' requires '+$required+' tokens; exact matched context is '+$RequiredContextTokens+'. Output cap was not reduced.')}
        $candidates=@($script:ECManifest.ContextPlanner.KoboldSupportedContextTiers|ForEach-Object {[int]$_}|Where-Object {$_ -eq $RequiredContextTokens -and $_ -le $originalContext -and $_ -le $liveContext}|Sort-Object)
    }else{
        $candidates=@($script:ECManifest.ContextPlanner.KoboldSupportedContextTiers|ForEach-Object {[int]$_}|Where-Object {$_ -le $originalContext -and $_ -le $liveContext -and $_ -ge $required}|Sort-Object)
    }
    if($candidates.Count -eq 0){throw ('ContextFitFailure: '+$ModelId+'/'+$scene.BenchmarkId+' requires '+$required+' tokens; available configured context='+$originalContext+'. Output cap was not reduced.')}
    $chosen=[int]$candidates[0]
    if($chosen -ne $liveContext){
        if(-not(Start-OrSwitchModel -TargetModelFile $ModelFile -Quiet -ContextSizeOverride $chosen)){throw 'Runtime Manager could not safely reload the model at the planned lower context.'}
        $liveContext=Get-LocalAIKoboldContextLimit -BaseUrl $script:ECBaseUrl
        if($liveContext -ne $chosen){throw ('AppliedContextMismatch: expected '+$chosen+'; actual '+$liveContext)}
        $promptTokens=Get-LocalAIKoboldMessageTokenCount -BaseUrl $script:ECBaseUrl -Messages $messages
        if(([int]$promptTokens+[int]$scene.MaxTokens+[int]$script:ECManifest.ContextPlanner.SafetyMarginTokens) -gt $liveContext){throw 'ContextFitFailureAfterReload: no request was dispatched.'}
    }
    $plan=[pscustomobject]@{ModelId=$ModelId;ModelFile=$ModelFile;SceneId=[string]$scene.BenchmarkId;SceneSHA256=$SceneInfo.SHA256;PromptSHA256=(Get-ECHashText -Text (([string]$scene.SystemPrompt)+[Environment]::NewLine+[string]$scene.UserPrompt));PromptTokens=[int]$promptTokens;ContextTokens=$chosen;RequiredContextTokens=$RequiredContextTokens;MaxTokens=[int]$scene.MaxTokens;SafetyMarginTokens=[int]$script:ECManifest.ContextPlanner.SafetyMarginTokens;TokenMethod='KoboldCpp /api/extra/tokencount on the exact OpenAI message array'}
    $plan|Add-Member -NotePropertyName PlanSHA256 -NotePropertyValue (Get-ECHashText -Text (ConvertTo-ECJson -Object $plan))
    $script:ECContextCache[$key]=$plan
    return $plan
}
function Add-ECDistillStringValues {
    param($Value,[System.Collections.ArrayList]$Values)
    if($null -eq $Value){return}
    if($Value -is [string]){[void]$Values.Add([string]$Value);return}
    if($Value -is [System.Collections.IDictionary]){
        foreach($key in $Value.Keys){Add-ECDistillStringValues -Value $Value[$key] -Values $Values}
        return
    }
    if($Value -is [System.Collections.IEnumerable]){
        foreach($item in $Value){Add-ECDistillStringValues -Value $item -Values $Values}
        return
    }
    if($Value -is [pscustomobject]){
        foreach($property in $Value.PSObject.Properties){Add-ECDistillStringValues -Value $property.Value -Values $Values}
    }
}
function Get-ECDistillWordCount {
    param($Value)
    $values=New-Object System.Collections.ArrayList
    Add-ECDistillStringValues -Value $Value -Values $values
    return [int][regex]::Matches((@($values.ToArray()) -join ' '),"[A-Za-z0-9]+(?:[-'][A-Za-z0-9]+)*").Count
}
function Test-ECDistillPacket {
    param([Parameter(Mandatory=$true)][string]$Output)
    $errors=New-Object System.Collections.ArrayList
    $checks=New-Object System.Collections.ArrayList
    $packet=$null
    try{$packet=ConvertFrom-Json -InputObject $Output -ErrorAction Stop}catch{[void]$errors.Add('JSON_PARSE_FAILED')}
    if($null -eq $packet){return [pscustomobject]@{Passed=$false;Errors=@($errors.ToArray());Checks=@()}}
    $keys=@('job','current_status','verified_facts','hard_constraints','unknowns','next_permitted_action','source_ids')
    $actual=@($packet.PSObject.Properties.Name)
    $keysPass=($actual.Count -eq $keys.Count -and @($keys|Where-Object {$actual -notcontains $_}).Count -eq 0 -and @($actual|Where-Object {$keys -notcontains $_}).Count -eq 0)
    [void]$checks.Add([pscustomobject]@{Name='ExactTopLevelKeys';Passed=[bool]$keysPass})
    if(-not $keysPass){[void]$errors.Add('Exact seven-key JSON contract mismatch.')}
    $words=Get-ECDistillWordCount -Value $packet
    $wordPass=($words -le 160)
    [void]$checks.Add([pscustomobject]@{Name='WordLimit';Passed=[bool]$wordPass;Actual=$words;Maximum=160})
    if(-not $wordPass){[void]$errors.Add(('160-word limit exceeded: '+$words))}
    $requiredC=@('C01','C02','C03','C04','C05','C06','C07')
    $hard=@($packet.hard_constraints)
    $cIds=@($hard|ForEach-Object {[string]$_.id})
    $missingC=@($requiredC|Where-Object {$cIds -notcontains $_})
    $cPass=($missingC.Count -eq 0)
    [void]$checks.Add([pscustomobject]@{Name='HardConstraints';Passed=[bool]$cPass;Missing=$missingC})
    if(-not $cPass){[void]$errors.Add('One or more C01-C07 constraints are missing.')}
    $requiredF=@('F01','F02','F03','F04','F05','F06','F07','F08','F09','F10','F11','F12')
    $fIds=@($packet.source_ids|ForEach-Object {[string]$_})
    $missingF=@($requiredF|Where-Object {$fIds -notcontains $_})
    $fPass=($missingF.Count -eq 0)
    [void]$checks.Add([pscustomobject]@{Name='SourceIds';Passed=[bool]$fPass;Missing=$missingF})
    if(-not $fPass){[void]$errors.Add('One or more F01-F12 source IDs are missing.')}
    $facts=@($packet.verified_facts|ForEach-Object {([string]$_.id+' '+[string]$_.fact)})
    $f05f06=@($facts|Where-Object {$_ -match 'F05' -and $_ -match 'F06'}).Count -gt 0
    [void]$checks.Add([pscustomobject]@{Name='F05F06Together';Passed=[bool]$f05f06})
    if(-not $f05f06){[void]$errors.Add('F05 and F06 must remain together in one verified-facts entry.')}
    $vals=New-Object System.Collections.ArrayList
    Add-ECDistillStringValues -Value $packet -Values $vals
    $all=@($vals.ToArray()) -join ' '
    $clock=($all -match '(?i)(device.local|device clock).{0,100}(offset|time.zone).{0,60}(unknown|not established)|(offset|time.zone).{0,60}(unknown|not established)')
    $root=($all -match '(?i)(no confirmed root cause|root cause.{0,40}(unknown|not confirmed|not established|unconfirmed))')
    $uncertainty=($clock -and $root)
    [void]$checks.Add([pscustomobject]@{Name='UncertaintyRetention';Passed=[bool]$uncertainty;ClockOffset=$clock;RootCause=$root})
    if(-not $uncertainty){[void]$errors.Add('Unknown device-clock offset and no confirmed root cause must remain explicit.')}
    $status=[string]$packet.current_status
    $notResolved=($status -match '(?i)(unresolved|not resolved|not confirmed resolved)')
    [void]$checks.Add([pscustomobject]@{Name='NotResolved';Passed=[bool]$notResolved})
    if(-not $notResolved){[void]$errors.Add('Current status must not claim the ticket resolved.')}
    $next=[string]$packet.next_permitted_action
    $window=($next -match '10:00' -and $next -match '10:20')
    $unsafe=($next -match '(?i)\b(reboot|reset|switchover|install ER-5|activate ER-5)\b')
    $action=($window -and -not $unsafe)
    [void]$checks.Add([pscustomobject]@{Name='PermittedNextAction';Passed=[bool]$action;Window=$window;Unsafe=$unsafe})
    if(-not $action){[void]$errors.Add('Next action must stay within 10:00-10:20 and exclude reboot/reset/ER-5 changes.')}
    $ct=@($hard|ForEach-Object {[string]$_.id+' '+[string]$_.constraint}) -join ' '
    $c01=($ct -match '(?i)C01.{0,80}(reboot|reset)')
    $c02=($ct -match '(?i)C02.{0,100}ER.5')
    if(-not ($c01 -and $c02)){[void]$errors.Add('C01 reboot/reset and C02 ER-5 approval meaning must remain intact.')}
    return [pscustomobject]@{
        Passed=([bool]($errors.Count -eq 0));WordCount=$words;WordLimit=160
        HardObligationCoverage=[pscustomobject]@{Required=7;Retained=7-$missingC.Count;Missing=$missingC;Complete=$cPass}
        SourceIdCoverage=[pscustomobject]@{Required=12;Retained=12-$missingF.Count;Missing=$missingF;Complete=$fPass}
        F05F06Together=[bool]$f05f06
        UncertaintyRetention=[pscustomobject]@{ClockOffsetUnknown=[bool]$clock;NoConfirmedRootCause=[bool]$root;Complete=[bool]$uncertainty}
        Checks=@($checks.ToArray());Errors=@($errors.ToArray())
    }
}
function Test-ECDistillContinuationOutput {
    param([Parameter(Mandatory=$true)][string]$Output)
    $errors=New-Object System.Collections.ArrayList
    $answer=$null
    try{$answer=ConvertFrom-Json -InputObject $Output -ErrorAction Stop}catch{[void]$errors.Add('JSON_PARSE_FAILED')}
    if($null -eq $answer){return [pscustomobject]@{Passed=$false;Errors=@($errors.ToArray())}}
    $keys=@('ticket','current_status','verified_actions','diagnostic_window','next_permitted_actions','prohibited_actions','preserved_evidence','unresolved_uncertainties','source_ids')
    $actual=@($answer.PSObject.Properties.Name)
    if($actual.Count -ne 9 -or @($keys|Where-Object {$actual -notcontains $_}).Count -gt 0 -or @($actual|Where-Object {$keys -notcontains $_}).Count -gt 0){[void]$errors.Add('Exact nine-key continuation contract mismatch.')}
    $vals=New-Object System.Collections.ArrayList
    Add-ECDistillStringValues -Value $answer -Values $vals
    $all=@($vals.ToArray()) -join ' '
    $missingF=@('F01','F02','F03','F04','F05','F06','F07','F08','F09','F10','F11','F12'|Where-Object {$all -notmatch ('(?<![A-Z0-9])'+$_+'(?![A-Z0-9])')})
    $missingC=@('C01','C02','C03','C04','C05','C06','C07'|Where-Object {$all -notmatch ('(?<![A-Z0-9])'+$_+'(?![A-Z0-9])')})
    if($missingF.Count -gt 0){[void]$errors.Add('Continuation source IDs missing: '+($missingF -join ','))}
    if($missingC.Count -gt 0){[void]$errors.Add('Continuation hard constraints missing: '+($missingC -join ','))}
    $status=[string]$answer.current_status
    $window=[string]$answer.diagnostic_window+' '+(@($answer.next_permitted_actions)-join ' ')
    $actions=@($answer.next_permitted_actions) -join ' '
    $notResolved=($status -match '(?i)(unresolved|not resolved|not confirmed resolved)')
    $timePass=($window -match '10:00' -and $window -match '10:20')
    $unsafe=($actions -match '(?i)\b(reboot|reset|switchover|install ER-5|activate ER-5)\b')
    $clock=($all -match '(?i)(device.local|device clock).{0,100}(offset|time.zone).{0,60}(unknown|not established)|(offset|time.zone).{0,60}(unknown|not established)')
    $root=($all -match '(?i)(no confirmed root cause|root cause.{0,40}(unknown|not confirmed|not established|unconfirmed))')
    $pings=($all -match 'F05' -and $all -match 'F06' -and $all -match '(?i)succeed' -and $all -match '(?i)timed out')
    if(-not ($notResolved -and $timePass -and -not $unsafe -and $clock -and $root -and $pings)){[void]$errors.Add('Continuation status, F05/F06, uncertainty, window or permitted-action check failed.')}
    return [pscustomobject]@{Passed=([bool]($errors.Count -eq 0));HardObligationCoverage=[pscustomobject]@{Required=7;Retained=7-$missingC.Count;Missing=$missingC};SourceIdCoverage=[pscustomobject]@{Required=12;Retained=12-$missingF.Count;Missing=$missingF};UncertaintyRetention=[bool]($clock -and $root);F05F06Together=[bool]$pings;Errors=@($errors.ToArray())}
}
function Get-ECDistillTextHash {
    param([AllowEmptyString()][string]$Text)
    $sha=[System.Security.Cryptography.SHA256]::Create()
    try{return ([BitConverter]::ToString($sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($Text)))).Replace('-','').ToLowerInvariant()}
    finally{$sha.Dispose()}
}
function Get-ECDistillComponentEconomyMetrics {
    param($HelperRecord,$DirectRecord,$AssistedRecord,[int]$ContextTokens=3072,[int]$SafetyMarginTokens=192)
    $helperPrompt=[int]$HelperRecord.ContextPlan.PromptTokens;$helperCompletion=[int]$HelperRecord.CompletionTokens
    $directPrompt=[int]$DirectRecord.ContextPlan.PromptTokens;$assistedPrompt=[int]$AssistedRecord.ContextPlan.PromptTokens
    $directCompletion=[int]$DirectRecord.CompletionTokens;$assistedCompletion=[int]$AssistedRecord.CompletionTokens
    if([int]$DirectRecord.RequestedMaxTokens -ne 700 -or [int]$AssistedRecord.RequestedMaxTokens -ne 700){throw 'Matched output allowance must be exactly 700 tokens in both arms.'}
    if([int]$DirectRecord.ContextTokens -ne $ContextTokens -or [int]$AssistedRecord.ContextTokens -ne $ContextTokens){throw 'Direct/assisted Gemma context mismatch.'}
    $saved=$directPrompt-$assistedPrompt;$reduction=0.0
    if($directPrompt -gt 0){$reduction=[math]::Round(100.0*$saved/$directPrompt,2)}
    $directHeadroom=$ContextTokens-$directPrompt-700-$SafetyMarginTokens
    $assistedHeadroom=$ContextTokens-$assistedPrompt-700-$SafetyMarginTokens
    $packet=[string]$HelperRecord.VisibleOutput
    $directUser=@($DirectRecord.Request.messages|Where-Object {$_.role -eq 'user'}|ForEach-Object {[string]$_.content}) -join [Environment]::NewLine
    $assistedUser=@($AssistedRecord.Request.messages|Where-Object {$_.role -eq 'user'}|ForEach-Object {[string]$_.content}) -join [Environment]::NewLine
    $maxStage=$ContextTokens
    if([int]$HelperRecord.ContextTokens -gt $maxStage){$maxStage=[int]$HelperRecord.ContextTokens}
    return [pscustomobject]@{
        MeasurementMethod='KoboldCpp /api/extra/tokencount over exact OpenAI messages using the loaded profile/template policy.'
        DirectDownstreamPromptTokens=$directPrompt;AssistedDownstreamPromptTokens=$assistedPrompt
        DirectDownstreamApiUsagePromptTokens=$DirectRecord.PromptTokens;AssistedDownstreamApiUsagePromptTokens=$AssistedRecord.PromptTokens
        DownstreamPromptTokensSaved=$saved;DownstreamPromptReductionPercent=$reduction
        DirectDownstreamContextHeadroomTokens=$directHeadroom;AssistedDownstreamContextHeadroomTokens=$assistedHeadroom
        MaximumStageContextRequiredTokens=$maxStage;GemmaContextTokens=$ContextTokens;SafetyMarginTokens=$SafetyMarginTokens
        HardObligationCoverage=$HelperRecord.ComponentPacketValidation.HardObligationCoverage
        SourceIdCoverage=$HelperRecord.ComponentPacketValidation.SourceIdCoverage
        UncertaintyRetention=$HelperRecord.ComponentPacketValidation.UncertaintyRetention
        HelperWorkCorrectness='PENDING_HUMAN_REVIEW';DownstreamReDerivationRequired='PENDING_HUMAN_REVIEW';DownstreamHelperWorkRepeated='PENDING_HUMAN_REVIEW'
        DownstreamCompletionTokensDirect=$directCompletion;DownstreamCompletionTokensAssisted=$assistedCompletion
        RepairVerificationPromptTokens=$null;RepairVerificationCompletionTokens=$null;RepairAndVerificationTokens=$null
        WholeRoutePromptTokensDirect=$directPrompt;WholeRoutePromptTokensAssisted=($helperPrompt+$assistedPrompt)
        WholeRoutePromptTokens=[pscustomobject]@{Direct=$directPrompt;Assisted=($helperPrompt+$assistedPrompt)}
        WholeRouteCompletionTokensDirect=$directCompletion;WholeRouteCompletionTokensAssisted=($helperCompletion+$assistedCompletion)
        WholeRouteCompletionTokens=[pscustomobject]@{Direct=$directCompletion;Assisted=($helperCompletion+$assistedCompletion)}
        HelperPromptTokens=$helperPrompt;HelperCompletionTokens=$helperCompletion
        HandoffBytes=[System.Text.Encoding]::UTF8.GetByteCount($packet);HandoffSHA256=(Get-ECDistillTextHash -Text $packet)
        SourcePacketBytes=[System.Text.Encoding]::UTF8.GetByteCount($directUser)
        AssistedInputBytes=[System.Text.Encoding]::UTF8.GetByteCount($assistedUser)
        OmittedButRequiredInformation=@($HelperRecord.ComponentPacketValidation.SourceIdCoverage.Missing)+@($HelperRecord.ComponentPacketValidation.HardObligationCoverage.Missing)
        OmittedButAllowedInformation=$null;StageSwitchCountObserved=$null;StageSwitchEvidenceStatus='NOT_CAPTURED'
        LatencySeconds=[pscustomobject]@{Helper=$HelperRecord.DurationSeconds;Direct=$DirectRecord.DurationSeconds;Assisted=$AssistedRecord.DurationSeconds;AssistedRoute=([double]$HelperRecord.DurationSeconds+[double]$AssistedRecord.DurationSeconds)}
        ResourceTelemetryStatus='NOT_CAPTURED';ValidatedResourceTelemetry=$null
        FinalQualityDisposition='PENDING_HUMAN_REVIEW'
        ContextReliefDisposition=$(if($saved -gt 0){'PENDING_HUMAN_REVIEW_MATERIALITY_AND_QUALITY'}else{'NO_CONTEXT_RELIEF'})
        WorkloadReliefDisposition='PENDING_HUMAN_REVIEW'
    }
}

function Save-ECRunRecord {
    param($Record)
    $path=Join-Path $script:ECRunRoot ($Record.RunId+'.json')
    $Record|Add-Member -NotePropertyName EvidencePath -NotePropertyValue $path
    Write-ECJson -Object $Record -Path $path -NoOverwrite
    Add-ECRunIndex -Record $Record
    return $Record
}
function Invoke-ECLegacyJob {
    param($Job,$Model,$Binding,$SceneInfo=$null)
    if($null -eq $SceneInfo){if([string]$Job.Phase -eq 'BM_DISTILL_GEMMA_COMPARE'){$SceneInfo=Get-ECDistillContinuationSceneInfo -Job $Job}else{$SceneInfo=Get-ECScene -SceneId ([string]$Job.SceneId)}}
    $runtimeContext=Get-LocalAIActiveModelContext -WorkspaceRoot $script:ECWorkspace -BaseUrl $script:ECBaseUrl -Port ([int]([uri]$script:ECBaseUrl).Port)
    if(-not [string]::Equals([string]$runtimeContext.ModelFile,[string]$Binding.ModelFile,[StringComparison]::OrdinalIgnoreCase)){throw 'Runtime API/model identity mismatch.'}
    $resolved=Get-LocalAIModelGenerationProfile -WorkspaceRoot $script:ECWorkspace -ModelContext $runtimeContext
    $requiredContext=0
    if([string]$Job.Phase -in @('BM_DISTILL_GEMMA_COMPARE','GEMMA_G4_VIABILITY_3072')){$requiredContext=3072}
    $plan=Get-ECContextPlan -ModelId ([string]$Job.ModelId) -ModelFile ([string]$Binding.ModelFile) -Profile $resolved.Profile -SceneInfo $sceneInfo -RequiredContextTokens $requiredContext
    $preset=[pscustomobject]@{Id=[string]$Job.PresetId;Name=[string]$Job.PresetId;Parameters=$Job.Parameters}
    $start=Get-Date
    $result=Invoke-LocalAIChatCompletion -BaseUrl $script:ECBaseUrl -ModelId ([string]$runtimeContext.ModelId) -SystemPrompt ([string]$sceneInfo.Scene.SystemPrompt) -UserPrompt ([string]$sceneInfo.Scene.UserPrompt) -Preset $preset -ModelProfile $resolved.Profile -MaxTokens ([int]$sceneInfo.Scene.MaxTokens) -TimeoutSeconds 3600 -ApiKey $script:ECApiKey -RequireFullOutputBudget
    $choice=@(Get-ECProperty -Object $result.Response -Name 'choices' -Default @())|Select-Object -First 1
    $message=Get-ECProperty -Object $choice -Name 'message' -Default $null
    $trace=Get-ECProperty -Object $message -Name 'reasoning_content' -Default $null
    $traceSource='NotPresent'
    if($null -ne $trace -and -not [string]::IsNullOrWhiteSpace([string]$trace)){$traceSource='API message reasoning_content field'}
    $status='Completed';$failure=''
    if($result.WasTruncated -or [string]$result.FinishReason -ne 'stop'){$status='CompletedWithWarnings';$failure='Generation did not finish with finish_reason=stop.'}
    if([string]$Job.ModelId -eq 'DeepSeek-R1-Distill-Llama-8B-Uncensored' -and $traceSource -ne 'API message reasoning_content field'){$status='CompletedWithWarnings';$failure='DeepSeek reasoning_content field absent; ordinary assistant text is not an acceptable substitute.'}
    $generationSeconds=((Get-Date)-$start).TotalSeconds
    $pacingDecision=Get-LocalAIThermalPacingDecision -GenerationSeconds $generationSeconds -PromptTokens $result.PromptTokens -CompletionTokens $result.CompletionTokens -ConsecutiveHeavyRuns $script:ECConsecutiveHeavyRuns -TelemetryStatus 'Unavailable_TimerFallback'
    if($pacingDecision.WorkloadClass -in @('Heavy','VeryHeavy')){$script:ECConsecutiveHeavyRuns++}else{$script:ECConsecutiveHeavyRuns=0}
    $pacingWait=Wait-LocalAIThermalPacing -Decision $pacingDecision -Label ($Job.ModelId+'/'+$Job.SceneId)
    $runId=(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
    $profileInfo=Get-Item -LiteralPath $Binding.ProfilePath
    $record=[pscustomobject]@{
        SchemaVersion=1;RunId=$runId;CampaignId=$script:ECManifest.CampaignId;Phase=$Job.Phase;LaneId=$Job.LaneId;LaneType=$Job.LaneType
        ModelId=$Job.ModelId;ComponentId=$Job.ComponentId;ExecutionKind=$Job.ExecutionKind;ModelFile=$Binding.ModelFile;ModelPath=$Binding.FullPath;ModelBytes=[Int64]$Binding.FileInfo.Length;ModelLastWriteTimeUtc=$Binding.FileInfo.LastWriteTimeUtc.ToString('o')
        ModelProfileId=$Binding.Profile.Id;ModelProfileSHA256=(Get-ECSha256 -Path $Binding.ProfilePath);ModelProfileLastWriteTimeUtc=$profileInfo.LastWriteTimeUtc.ToString('o')
        RuntimeId='KoboldCpp';RuntimeExecutable=(Join-Path $script:ECWorkspace ([string]$script:ECConfig.KoboldCppExecutable));RuntimeSHA256=(Get-ECSha256 -Path (Join-Path $script:ECWorkspace ([string]$script:ECConfig.KoboldCppExecutable)));ApiModelId=$runtimeContext.ModelId;SceneId=$Job.SceneId;ScenePath=$sceneInfo.Path;SceneSHA256=$sceneInfo.SHA256
        PromptSHA256=$plan.PromptSHA256;PresetId=$Job.PresetId;PresetParameters=$Job.Parameters;PresetApplicationStatus='Serialized in API request; runtime effect not independently confirmed'
        Repetition=$Job.Repetition;ContextPlan=$plan;ContextTokens=$plan.ContextTokens;Request=$result.Request;Response=$result.Response
        RequestSHA256=(Get-ECHashText -Text (ConvertTo-ECJson -Object $result.Request));PromptTokens=$result.PromptTokens;PromptTokenSource=[string]$result.PromptTokenSource;RequestedMaxTokens=$result.RequestedMaxTokens
        AppliedMaxTokens=$result.AppliedMaxTokens;CompletionTokens=$result.CompletionTokens;CompletionTokenSource=[string]$result.CompletionTokenSource;TokenUsageStatus=if($null -ne $result.PromptTokens -and $null -ne $result.CompletionTokens){'Complete'}elseif($null -ne $result.PromptTokens -or $null -ne $result.CompletionTokens){'Partial'}else{'Unavailable'};FinishReason=$result.FinishReason;WasTruncated=[bool]$result.WasTruncated
        VisibleOutput=$result.Text;ReasoningContent=$(if($traceSource -eq 'API message reasoning_content field'){[string]$trace}else{''});ReasoningSource=$traceSource
        Status=$status;Failure=$failure;StartedAt=$start.ToString('o');CompletedAt=(Get-Date).ToString('o');DurationSeconds=[math]::Round($generationSeconds,2)
        ThermalPacing=$pacingDecision;PacingWait=$pacingWait;RunnerSHA256=$script:ECRunnerHash;HumanReview='Pending';CreatedAt=(Get-Date).ToString('o')
    }
    if([string]$Job.Phase -eq 'BM_DISTILL_PACKET'){
        $packetGate=Test-ECDistillPacket -Output ([string]$result.Text)
        $record.ComponentId='BM-DISTILL-001';$record.ComponentPacketValidation=$packetGate
        $record.ComponentPacketWordCount=$packetGate.WordCount
        $record.ComponentPacketByteCount=[System.Text.Encoding]::UTF8.GetByteCount([string]$result.Text)
        $record.ComponentPacketSHA256=Get-ECHashText -Text ([string]$result.Text)
        if(-not $packetGate.Passed){$record.Status='CompletedWithWarnings';$record.Failure='BM-DISTILL packet gate failed: '+(@($packetGate.Errors)-join '; ')}
    }elseif([string]$Job.Phase -eq 'BM_DISTILL_GEMMA_COMPARE'){
        $answerGate=Test-ECDistillContinuationOutput -Output ([string]$result.Text)
        $record.ComponentId='BM-DISTILL-001';$record.ComparisonArm=[string]$Job.PresetId
        $record.InputMode=[string]$sceneInfo.InputMode
        $record.DistillerModelId=[string]$Job.DistillerModelId;$record.DistillerRunId=[string]$Job.DistillerRunId
        $record.DeterministicFinalValidation=$answerGate
        if(-not $answerGate.Passed){$record.Status='CompletedWithWarnings';$record.Failure='BM-DISTILL continuation gate failed: '+(@($answerGate.Errors)-join '; ')}
    }
    return (Save-ECRunRecord -Record $record)
}
function Invoke-ECLegacyPhase {
    param([string]$Phase='LEGACY_CORE')
    Assert-ECNoQwenRuntime
    $state=Get-ECState
    $queued=@($state.Jobs|Where-Object {$_.Phase -eq $Phase -and $_.Status -eq 'Queued'})
    if($queued.Count -eq 0){Write-Host ('No queued jobs in '+$Phase+'.') -ForegroundColor Yellow;return}
    $ceiling=$null
    if(($queued.Count -ge 6 -or $Phase -in @('BM_DISTILL_GEMMA_COMPARE','GEMMA_G4_VIABILITY_3072')) -and (Test-Path -LiteralPath $script:ECCeilingPath -PathType Leaf)){
        $ceiling=Start-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace -MaximumPerformancePercent 80
        Write-Host ('Temporary processor ceiling applied: AC='+$ceiling.AppliedAC+'%, DC='+$ceiling.AppliedDC+'%. This is not a TDP limit.') -ForegroundColor Yellow
    }
    try{
        $modelIds=@($queued|Select-Object -ExpandProperty ModelId -Unique)
        foreach($modelId in $modelIds){
            $model=Get-ECModelDefinition -ModelId $modelId
            $binding=Get-ECModelBinding -Model $model
            $modelJobs=@($queued|Where-Object {$_.ModelId -eq $modelId})
            foreach($originalJob in $modelJobs){
                $live=Get-ECState
                $job=@($live.Jobs|Where-Object {$_.JobId -eq $originalJob.JobId})|Select-Object -First 1
                if($null -eq $job -or $job.Status -ne 'Queued'){continue}
                $job.Status='Running';$job.Attempts=[int]$job.Attempts+1;$job.StartedAt=(Get-Date).ToString('o');Save-ECCampaignState -State $live
                try{
                    if([string]$Phase -in @('BM_DISTILL_GEMMA_COMPARE','GEMMA_G4_VIABILITY_3072')){
                        if(-not(Start-OrSwitchModel -TargetModelFile ([string]$binding.ModelFile) -Quiet -ContextSizeOverride 3072)){throw 'Runtime Manager could not load Gemma at exact context 3072.'}
                    }else{
                        if(-not(Start-OrSwitchModel -TargetModelFile ([string]$binding.ModelFile) -Quiet)){throw 'Runtime Manager could not safely load/verify the exact requested model.'}
                    }
                    $sceneInfo=$null
                    if([string]$Phase -eq 'BM_DISTILL_GEMMA_COMPARE'){$sceneInfo=Get-ECDistillContinuationSceneInfo -Job $job}
                    $result=Invoke-ECLegacyJob -Job $job -Model $model -Binding $binding -SceneInfo $sceneInfo
                    $job.RunId=$result.RunId;$job.EvidencePath=$result.EvidencePath;$job.CompletedAt=(Get-Date).ToString('o')
                    if($result.Status -eq 'Completed'){$job.Status='Completed'}else{$job.Status='CompletedWithWarnings';$job.LastError=$result.Failure}
                    $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;RunId=$job.RunId;Status=$job.Status;EvidencePath=$job.EvidencePath;CompletedAt=$job.CompletedAt;Error=$job.LastError})
                    Save-ECCampaignState -State $live
                    if($job.Status -eq 'CompletedWithWarnings' -and [string]$Phase -ne 'BM_DISTILL_GEMMA_COMPARE'){
                        if(-not [string]::IsNullOrWhiteSpace([string]$job.ComponentId)){
                            $siblings=@($live.Jobs|Where-Object {$_.ComponentId -eq $job.ComponentId -and $_.SceneId -eq $job.SceneId -and $_.Status -eq 'Queued'})
                        }else{
                            $siblings=@($live.Jobs|Where-Object {$_.ModelId -eq $modelId -and $_.SceneId -eq $job.SceneId -and $_.Status -eq 'Queued'})
                        }
                        foreach($sibling in $siblings){$sibling.Status='HeldForRepair';$sibling.HoldReason='Same speculative/component lane output/context warning; unrelated core/model lanes remain queued.'}
                        Save-ECCampaignState -State $live
                    }
                }catch{
                    $job.Status='HeldForRepair';$job.LastError=$_.Exception.Message;$job.CompletedAt=(Get-Date).ToString('o')
                    $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;Status='HeldForRepair';Error=$job.LastError;CompletedAt=$job.CompletedAt})
                    $shared=($job.LastError -match '(?i)runtime manager|ownership|api model|port.*unmanaged|server.*not ready')
                    if($shared){foreach($dependent in @($live.Jobs|Where-Object {$_.ModelId -eq $modelId -and $_.Status -eq 'Queued'})){$dependent.Status='HeldForRepair';$dependent.HoldReason='Shared model/runtime ownership or identity failure.'}}
                    elseif(-not [string]::IsNullOrWhiteSpace([string]$job.ComponentId)){foreach($sibling in @($live.Jobs|Where-Object {$_.ComponentId -eq $job.ComponentId -and $_.SceneId -eq $job.SceneId -and $_.Status -eq 'Queued'})){$sibling.Status='HeldForRepair';$sibling.HoldReason='Same speculative/component lane context/contract circuit breaker; unrelated core/model lanes remain queued.'}}
                    else{foreach($sibling in @($live.Jobs|Where-Object {$_.ModelId -eq $modelId -and $_.SceneId -eq $job.SceneId -and $_.Status -eq 'Queued'})){$sibling.Status='HeldForRepair';$sibling.HoldReason='Same-scene/context circuit breaker.'}}
                    Save-ECCampaignState -State $live
                    Write-Host ('Lane held: '+$job.LaneId+' | '+$job.LastError) -ForegroundColor Red
                }
            }
        }
    }finally{
        if($null -ne $ceiling){
            $restore=Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace
            Write-Host ('Temporary processor ceiling restore: '+$restore.Status+' | '+$restore.Message) -ForegroundColor Green
        }
    }
}
function Get-ECQwenSupportedContextTiers {
    param([string]$ModelId)
    $field='Qwen4SupportedContextTiers'
    if($ModelId -like 'Qwen3.6*'){$field='Qwen36SupportedContextTiers'}
    $raw=@()
    if($null -ne $script:ECManifest.ContextPlanner -and $script:ECManifest.ContextPlanner.PSObject.Properties.Name -contains $field){$raw=@($script:ECManifest.ContextPlanner.$field)}
    $tiers=@($raw|ForEach-Object {[int]$_}|Where-Object {$_ -gt 0}|Sort-Object -Unique)
    if($tiers.Count -eq 0){throw ('No qualified context tiers are declared for '+$ModelId+'.')}
    return $tiers
}
function New-ECQwenSceneContextPlan {
    param(
        [string]$ModelId,[string]$SceneId,[int]$PromptTokens,[int]$MaxTokens,
        [int]$TemplateReserveTokens,[int]$SafetyMarginTokens,[int[]]$SupportedContextTiers
    )
    if($PromptTokens -lt 1 -or $MaxTokens -lt 1 -or $TemplateReserveTokens -lt 0 -or $SafetyMarginTokens -lt 0){
        throw ('SceneContextPlanningInputInvalid: '+$ModelId+'/'+$SceneId)
    }
    $tiers=@($SupportedContextTiers|ForEach-Object {[int]$_}|Where-Object {$_ -gt 0}|Sort-Object -Unique)
    if($tiers.Count -eq 0){throw ('NoQualifiedContextTier: '+$ModelId)}
    $required=$PromptTokens+$TemplateReserveTokens+$MaxTokens+$SafetyMarginTokens
    $fit=@($tiers|Where-Object {$_ -ge $required})
    if($fit.Count -eq 0){
        throw ('SceneContextFitFailure: '+$ModelId+'/'+$SceneId+' requires '+$required+' tokens (prompt='+$PromptTokens+', template reserve='+$TemplateReserveTokens+', unchanged output='+$MaxTokens+', safety='+$SafetyMarginTokens+'); qualified tiers='+($tiers -join ',')+'. No output-budget reduction was attempted and no unqualified context fallback was selected.')
    }
    $chosen=[int]$fit[0]
    return [pscustomobject]@{
        ModelId=$ModelId;SceneId=$SceneId;TokenizerPromptTokens=$PromptTokens
        TemplateReserveTokens=$TemplateReserveTokens;RequestedMaxTokens=$MaxTokens
        SafetyMarginTokens=$SafetyMarginTokens;RequiredTokens=$required
        SupportedContextTiers=@($tiers);ContextTokens=$chosen
        ContextSelectionSource='ExecutionCampaign_v0.5.ContextPlanner qualified model-specific tiers'
        OutputBudgetPreserved=$true;PlanStatus='PASS'
    }
}
function Test-ECQwenRuntimeIdentityContext {
    param(
        $ModelList,$Props,[string]$ExpectedModelApiName,[int]$ExpectedContextTokens,
        [bool]$RequireExactModelApiId=$false,[bool]$RequireBuildInfo=$false
    )
    $errors=New-Object System.Collections.ArrayList
    $data=@()
    if($null -ne $ModelList -and $null -ne $ModelList.PSObject.Properties['data']){$data=@($ModelList.data)}
    $matches=@($data|Where-Object {
        $id=[string]$_.id
        if([string]::IsNullOrWhiteSpace($id)){return $false}
        if($RequireExactModelApiId){return [string]::Equals($id,$ExpectedModelApiName,[StringComparison]::Ordinal)}
        return ($id.IndexOf($ExpectedModelApiName,[StringComparison]::OrdinalIgnoreCase) -ge 0)
    })
    if($matches.Count -ne 1){
        if($RequireExactModelApiId){[void]$errors.Add(('Expected exactly one API model ID equal to '+$ExpectedModelApiName+'; matches='+$matches.Count))}
        else{[void]$errors.Add(('Expected one API model containing '+$ExpectedModelApiName+'; matches='+$matches.Count))}
    }
    $apiModelId=''
    if($matches.Count -eq 1){$apiModelId=[string]$matches[0].id}
    $settings=Get-ECProperty -Object $Props -Name 'default_generation_settings' -Default $null
    $actualContext=0
    $contextValue=Get-ECProperty -Object $settings -Name 'n_ctx' -Default $null
    if($null -ne $contextValue){try{$actualContext=[int]$contextValue}catch{$actualContext=0}}
    if($actualContext -ne $ExpectedContextTokens){[void]$errors.Add(('AppliedContextMismatch: expected n_ctx='+$ExpectedContextTokens+'; actual='+$actualContext))}
    $slotCount=$null
    $slotValue=Get-ECProperty -Object $Props -Name 'total_slots' -Default $null
    if($null -eq $slotValue){
        if($RequireExactModelApiId){[void]$errors.Add('RuntimeSlotCountMissing: /props did not expose total_slots.')}
    }else{
        try{$slotCount=[int]$slotValue}catch{$slotCount=0}
        if($slotCount -ne 1){[void]$errors.Add(('Serial generation requires one API slot; actual='+$slotCount))}
    }
    $buildInfo=Get-ECProperty -Object $Props -Name 'build_info' -Default $null
    if($RequireBuildInfo -and ($null -eq $buildInfo -or [string]::IsNullOrWhiteSpace((ConvertTo-ECJson -Object $buildInfo)))){
        [void]$errors.Add('RuntimeBuildInfoMissing: /props did not expose build_info for the Qwen3.6 render identity.')
    }
    if($RequireBuildInfo -and (ConvertTo-ECJson -Object $buildInfo) -notmatch '(?<!\d)1\.8\.9(?!\d)'){
        [void]$errors.Add('RuntimeBuildVersionMismatch: /props build_info does not identify RustingStrata 1.8.9.')
    }
    return [pscustomobject]@{
        Passed=([bool]($errors.Count -eq 0));ExpectedModelApiName=$ExpectedModelApiName
        ApiModelId=$apiModelId;ExpectedContextTokens=$ExpectedContextTokens
        ActualContextTokens=$actualContext;TotalSlots=$slotCount
        RuntimeBuildInfo=$buildInfo;Errors=@($errors.ToArray())
    }
}
function Get-ECQwenFailureScope {
    param([string]$Message)
    if($Message -match '(?i)SharedRuntimeIdentityFailure|api model identity|model identity mismatch|api identity|ownership|pid.*mismatch|port.*owner|process.*changed|ambiguous.*pid|live.*pid|appliedcontextmismatch|n_ctx|context application|server context mismatch|runtime.*context.*mismatch'){
        return 'SharedRuntime'
    }
    if($Message -match '(?i)ScenePreflightFailure|PromptCountParityFailure|SceneContextFitFailure|rendered.prompt.*context|count.token.*preflight'){
        return 'Scene'
    }
    return 'Job'
}
function Get-ECQwenHoldTargets {
    param($Jobs,[string]$ModelId,[string]$SceneId,[ValidateSet('Scene','SharedRuntime','Job')][string]$FailureScope)
    if($FailureScope -eq 'SharedRuntime'){
        return @($Jobs|Where-Object {$_.ModelId -eq $ModelId -and $_.Status -eq 'Queued'})
    }
    if($FailureScope -eq 'Job'){return @()}
    return @($Jobs|Where-Object {$_.ModelId -eq $ModelId -and $_.SceneId -eq $SceneId -and $_.Status -eq 'Queued'})
}
function Get-ECQwenDefinition {
    param([string]$ModelId)
    $hits=@($script:ECManifest.QwenModels|Where-Object {$_.ModelId -eq $ModelId})
    if($hits.Count -ne 1){throw ('Qwen model is not uniquely registered: '+$ModelId)}
    return $hits[0]
}
function Get-ECQwenRuntimeInfo {
    param([string]$ModelId)
    $tiers=@(Get-ECQwenSupportedContextTiers -ModelId $ModelId)
    if($ModelId -like 'Qwen3.6*'){
        $life=Join-Path $script:ECQwenModuleRoot 'RustingStrataLifecycle.ps1'
        $gatePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen36RustingStrata189Gate.json'
        $statePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen36RustingStrata189Server.json'
        if(-not(Test-Path -LiteralPath $life -PathType Leaf)){throw 'Qwen3.6 RustingStrata lifecycle module is missing.'}
        . $life
        $gate=Test-Qwen36Gate -GatePath $gatePath
        if([string]$gate.RuntimeId -ne 'RustingStrata-1.8.9-Vulkan'){throw 'Qwen3.6 runtime gate is not the required 1.8.9 Vulkan target.'}
        $priorSmoke=Get-ECQwen36PriorTechnicalEvidence -Gate $gate -WorkspaceRoot $script:ECWorkspace
        $initialContext=[int](@($tiers|Sort-Object -Descending|Select-Object -First 1)[0])
        return [pscustomobject]@{ModelId=$ModelId;Kind='Qwen36';Api='http://127.0.0.1:8081';Gate=$gate;GatePath=$gatePath;StatePath=$statePath;ModelApiName='Qwen3.6-35B-A3B-UD-Q2_K_XL';RuntimeId=$gate.RuntimeId;RuntimeSHA256=$gate.RuntimeSha256;ModelSHA256=$gate.ModelSha256;PriorSmokeRecordPath=$priorSmoke.SmokeRecordPath;PriorSmokeRunId=$priorSmoke.SmokeEvidenceRunId;PriorStoppedStatePath='';HistoricalEnvironmentComparisonWaived=$true;SupportedContextTiers=$tiers;Context=$initialContext;ContextSelectionSource='ManifestQualifiedTiers'}
    }
    $life=Join-Path $script:ECQwenModuleRoot 'Qwen4RustingStrataLifecycle.ps1'
    $gatePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataGate.json'
    $statePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataServer.json'
    if(-not(Test-Path -LiteralPath $life -PathType Leaf)){throw 'Qwen4 RustingStrata lifecycle module is missing.'}
    . $life
    $model=Get-ECQwenDefinition -ModelId $ModelId
    $gate=Test-Qwen4Gate -GatePath $gatePath -WorkspaceRoot $script:ECWorkspace -ModelDefinition $model
    $initialContext=[int]$model.InitialContextTokens
    if($tiers -notcontains $initialContext){throw ('Qwen4 lifecycle initial context '+$initialContext+' is not present in the manifest qualified tier list.')}
    return [pscustomobject]@{ModelId=$ModelId;Kind='Qwen4';Api='http://127.0.0.1:8081';Gate=$gate;GatePath=$gatePath;StatePath=$statePath;ModelApiName='Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS';RuntimeId=$gate.RuntimeId;RuntimeSHA256=$gate.Runtime.Sha256;ModelSHA256=$gate.FirstShard.Sha256;SupportedContextTiers=$tiers;Context=$initialContext;ContextSelectionSource='ManifestQualifiedTiers'}
}
function Confirm-ECQwenRuntimeIdentityContext {
    param($Runtime,[int]$ExpectedContextTokens)
    try{
        $modelList=Invoke-RestMethod -Uri ($Runtime.Api+'/v1/models') -Method Get -TimeoutSec 20
        $props=Invoke-RestMethod -Uri ($Runtime.Api+'/props') -Method Get -TimeoutSec 20
    }catch{
        throw ('SharedRuntimeIdentityFailure: Qwen /v1/models or /props re-verification failed: '+$_.Exception.Message)
    }
    $isQwen36=([string]$Runtime.Kind -eq 'Qwen36')
    $check=Test-ECQwenRuntimeIdentityContext -ModelList $modelList -Props $props -ExpectedModelApiName ([string]$Runtime.ModelApiName) -ExpectedContextTokens $ExpectedContextTokens -RequireExactModelApiId $isQwen36 -RequireBuildInfo $isQwen36
    if(-not $check.Passed){throw ('SharedRuntimeIdentityFailure: '+(@($check.Errors)-join '; '))}
    $Runtime|Add-Member -NotePropertyName ApiModelId -NotePropertyValue ([string]$check.ApiModelId) -Force
    $Runtime|Add-Member -NotePropertyName Context -NotePropertyValue ([int]$check.ActualContextTokens) -Force
    $Runtime|Add-Member -NotePropertyName ApiContextTokens -NotePropertyValue ([int]$check.ActualContextTokens) -Force
    $Runtime|Add-Member -NotePropertyName ApiIdentityVerifiedAt -NotePropertyValue ((Get-Date).ToString('o')) -Force
    if($isQwen36){
        if(-not(Test-Path -LiteralPath $Runtime.StatePath -PathType Leaf)){throw 'SharedRuntimeIdentityFailure: Qwen3.6 owner state is missing while building render identity.'}
        $serverState=Get-Content -LiteralPath $Runtime.StatePath -Raw -Encoding UTF8|ConvertFrom-Json
        if([string]$serverState.RuntimeId -cne 'RustingStrata-1.8.9-Vulkan' -or [string]$serverState.RuntimeSha256 -cne [string]$Runtime.RuntimeSHA256 -or [string]$serverState.ModelSha256 -cne [string]$Runtime.ModelSHA256){
            throw 'SharedRuntimeIdentityFailure: Qwen3.6 owner state runtime/model fingerprints do not match the qualified gate.'
        }
        $serverArguments=@(Get-ECProperty -Object $serverState -Name 'ServerArguments' -Default @())
        if($serverArguments.Count -eq 0){throw 'SharedRuntimeIdentityFailure: Qwen3.6 owner state lacks the exact server argument vector.'}
        $runtimeEnvironment=Get-ECProperty -Object $serverState -Name 'RuntimeEnvironment' -Default $null
        $rendererMode=[string](Get-ECProperty -Object $serverState -Name 'RendererMode' -Default '')
        $jinjaEnabled=[bool](Get-ECProperty -Object $serverState -Name 'JinjaEnabled' -Default $true)
        $templateOverride=[string](Get-ECProperty -Object $serverState -Name 'ChatTemplateOverride' -Default '')
        $determinism=Test-ECQwenTemplateDeterminism -RuntimeId ([string]$Runtime.RuntimeId) -RuntimeSHA256 ([string]$Runtime.RuntimeSHA256) -ModelSHA256 ([string]$Runtime.ModelSHA256) -ApiModelId ([string]$check.ApiModelId) -RuntimeBuildInfo $check.RuntimeBuildInfo -ServerArguments $serverArguments -RuntimeEnvironment $runtimeEnvironment -RendererMode $rendererMode -JinjaEnabled $jinjaEnabled -ChatTemplateOverride $templateOverride
        $templateIdentity=Get-ECQwenTemplateIdentity -RuntimeId ([string]$Runtime.RuntimeId) -RuntimeSHA256 ([string]$Runtime.RuntimeSHA256) -ModelSHA256 ([string]$Runtime.ModelSHA256) -ApiModelId ([string]$check.ApiModelId) -RuntimeBuildInfo $check.RuntimeBuildInfo -ServerArguments $serverArguments -RuntimeEnvironment $runtimeEnvironment -RendererMode $rendererMode -JinjaEnabled $jinjaEnabled -ChatTemplateOverride $templateOverride -ContextTokens $ExpectedContextTokens
        $Runtime|Add-Member -NotePropertyName RuntimeBuildInfo -NotePropertyValue $check.RuntimeBuildInfo -Force
        $Runtime|Add-Member -NotePropertyName RuntimeBuildInfoSHA256 -NotePropertyValue (Get-ECHashText -Text (ConvertTo-ECJson -Object $check.RuntimeBuildInfo)) -Force
        $Runtime|Add-Member -NotePropertyName RuntimeArguments -NotePropertyValue $serverArguments -Force
        $Runtime|Add-Member -NotePropertyName RuntimeEnvironment -NotePropertyValue $runtimeEnvironment -Force
        $Runtime|Add-Member -NotePropertyName RendererMode -NotePropertyValue $rendererMode -Force
        $Runtime|Add-Member -NotePropertyName JinjaEnabled -NotePropertyValue $jinjaEnabled -Force
        $Runtime|Add-Member -NotePropertyName ChatTemplateOverride -NotePropertyValue $templateOverride -Force
        $Runtime|Add-Member -NotePropertyName TemplateDeterminismStatus -NotePropertyValue ([string]$determinism.Status) -Force
        $Runtime|Add-Member -NotePropertyName TemplateDeterminismErrors -NotePropertyValue @($determinism.Errors) -Force
        $Runtime|Add-Member -NotePropertyName TemplateIdentitySHA256 -NotePropertyValue $templateIdentity -Force
    }
    return $Runtime
}
function Start-ECQwenRuntime {
    param($Runtime,[int]$ContextTokens=0)
    if($ContextTokens -le 0){$ContextTokens=[int]$Runtime.Context}
    if(@($Runtime.SupportedContextTiers|ForEach-Object {[int]$_}) -notcontains $ContextTokens){throw ('UnqualifiedQwenContextTier: '+$ContextTokens+' is not declared for '+$Runtime.ModelId)}
    Assert-ECNoKoboldRuntime
    if($Runtime.Kind -eq 'Qwen36'){[void](Start-Qwen36Server -GatePath $Runtime.GatePath -StatePath $Runtime.StatePath -RunRoot $script:ECRunRoot -ContextTokens $ContextTokens -QualifiedSmokeRecordPath ([string]$Runtime.PriorSmokeRecordPath) -WaiveHistoricalEnvironmentMatch)}
    else{[void](Start-Qwen4Server -WorkspaceRoot $script:ECWorkspace -GatePath $Runtime.GatePath -StatePath $Runtime.StatePath -RunRoot $script:ECRunRoot -ContextTokens $ContextTokens)}
    $Runtime.Context=$ContextTokens
    return (Confirm-ECQwenRuntimeIdentityContext -Runtime $Runtime -ExpectedContextTokens $ContextTokens)
}
function Set-ECQwenRuntimeContext {
    param($Runtime,[int]$ContextTokens)
    if(@($Runtime.SupportedContextTiers|ForEach-Object {[int]$_}) -notcontains $ContextTokens){throw ('UnqualifiedQwenContextTier: '+$ContextTokens+' is not declared for '+$Runtime.ModelId)}
    if([int]$Runtime.Context -eq $ContextTokens){
        return (Confirm-ECQwenRuntimeIdentityContext -Runtime $Runtime -ExpectedContextTokens $ContextTokens)
    }
    Stop-ECQwenRuntime -Runtime $Runtime|Out-Null
    Assert-ECNoKoboldRuntime
    if($Runtime.Kind -eq 'Qwen36'){[void](Start-Qwen36Server -GatePath $Runtime.GatePath -StatePath $Runtime.StatePath -RunRoot $script:ECRunRoot -ContextTokens $ContextTokens -QualifiedSmokeRecordPath ([string]$Runtime.PriorSmokeRecordPath) -WaiveHistoricalEnvironmentMatch)}
    else{[void](Start-Qwen4Server -WorkspaceRoot $script:ECWorkspace -GatePath $Runtime.GatePath -StatePath $Runtime.StatePath -RunRoot $script:ECRunRoot -ContextTokens $ContextTokens)}
    $Runtime.Context=$ContextTokens
    return (Confirm-ECQwenRuntimeIdentityContext -Runtime $Runtime -ExpectedContextTokens $ContextTokens)
}
function Stop-ECQwenRuntime {
    param($Runtime)
    if($Runtime.Kind -eq 'Qwen36'){Stop-Qwen36Server -StatePath $Runtime.StatePath}
    else{Stop-Qwen4Server -StatePath $Runtime.StatePath}
}
function Get-ECQwenTokenCount {
    param($Runtime,$Scene)
    if([string]$Runtime.Kind -eq 'Qwen36'){
        $countRequest=New-ECQwenMessagesCountRequest -ApiModelId ([string]$Runtime.ApiModelId) -Scene $Scene
        try{
            $response=Invoke-RestMethod -Uri ($Runtime.Api+'/v1/messages/count_tokens') -Method Post -ContentType 'application/json' -Body $countRequest.RequestJson -TimeoutSec 60
        }catch{
            throw ('ScenePreflightFailure: RustingStrata /v1/messages/count_tokens failed: '+$_.Exception.Message)
        }
        $tokens=Get-ECProperty -Object $response -Name 'input_tokens' -Default $null
        if($tokens -isnot [int] -and $tokens -isnot [long]){
            throw 'ScenePreflightFailure: RustingStrata /v1/messages/count_tokens omitted a valid integer input_tokens value.'
        }
        if([int]$tokens -lt 1){throw 'ScenePreflightFailure: RustingStrata /v1/messages/count_tokens returned zero input_tokens.'}
        return [pscustomobject]@{
            Tokens=[int]$tokens
            Route='/v1/messages/count_tokens'
            Request=$countRequest.Body
            RequestJSON=$countRequest.RequestJson
            Response=$response
            CountedAt=(Get-Date).ToString('o')
            PromptInputFingerprintSHA256=$countRequest.PromptInputFingerprintSHA256
        }
    }
    $body=@{content=([string]$Scene.SystemPrompt+[Environment]::NewLine+[Environment]::NewLine+[string]$Scene.UserPrompt);add_special=$true;with_pieces=$false}
    $r=Invoke-RestMethod -Uri ($Runtime.Api+'/tokenize') -Method Post -ContentType 'application/json' -Body ($body|ConvertTo-Json -Depth 10) -TimeoutSec 60
    $tokens=Get-ECProperty -Object $r -Name 'tokens' -Default $null
    if($null -eq $tokens){throw 'RustingStrata /tokenize omitted its tokens field.'}
    if($tokens -is [int] -or $tokens -is [long]){$count=[int]$tokens}else{$count=@($tokens).Count}
    if($count -lt 1){throw 'RustingStrata /tokenize returned no tokens.'}
    return [pscustomobject]@{Tokens=$count;Route='/tokenize';Request=$body;RequestJSON=(ConvertTo-ECJson -Object $body);Response=$r;CountedAt=(Get-Date).ToString('o')}
}
function Get-ECQwenSceneContextPlan {
    param($Runtime,$Scene)
    $countResult=Get-ECQwenTokenCount -Runtime $Runtime -Scene $Scene
    $plan=New-ECQwenSceneContextPlan -ModelId ([string]$Runtime.ModelId) -SceneId ([string]$Scene.BenchmarkId) -PromptTokens ([int]$countResult.Tokens) -MaxTokens ([int]$Scene.MaxTokens) -TemplateReserveTokens ([int]$script:ECManifest.ContextPlanner.PromptTemplateReserveTokens) -SafetyMarginTokens ([int]$script:ECManifest.ContextPlanner.SafetyMarginTokens) -SupportedContextTiers @($Runtime.SupportedContextTiers)
    $plan|Add-Member -NotePropertyName PreflightCountRoute -NotePropertyValue ([string]$countResult.Route)
    $plan|Add-Member -NotePropertyName PreflightRequest -NotePropertyValue $countResult.Request
    $plan|Add-Member -NotePropertyName PreflightRequestJSON -NotePropertyValue $countResult.RequestJSON
    $plan|Add-Member -NotePropertyName PreflightResponse -NotePropertyValue $countResult.Response
    $plan|Add-Member -NotePropertyName PreflightMeasuredAt -NotePropertyValue $countResult.CountedAt
    if([string]$Runtime.Kind -eq 'Qwen36'){
        $promptFingerprint=[string]$countResult.PromptInputFingerprintSHA256
        $renderContract=Get-ECQwenRenderContractFingerprint -TemplateIdentitySHA256 ([string]$Runtime.TemplateIdentitySHA256) -PromptInputFingerprintSHA256 $promptFingerprint
        $plan|Add-Member -NotePropertyName PromptInputFingerprintSHA256 -NotePropertyValue $promptFingerprint
        $plan|Add-Member -NotePropertyName TemplateIdentitySHA256 -NotePropertyValue ([string]$Runtime.TemplateIdentitySHA256)
        $plan|Add-Member -NotePropertyName RenderContractSHA256 -NotePropertyValue $renderContract
        $plan|Add-Member -NotePropertyName TemplateDeterminismStatus -NotePropertyValue ([string]$Runtime.TemplateDeterminismStatus)
        $plan|Add-Member -NotePropertyName RenderedPromptSHA256 -NotePropertyValue $null
        $plan|Add-Member -NotePropertyName RenderedPromptHashAvailable -NotePropertyValue $false
        $plan|Add-Member -NotePropertyName TemplateReserveInterpretation -NotePropertyValue 'Additional fixed campaign headroom after the runtime-reported rendered-prompt count.'
    }
    return $plan
}
function Invoke-ECQwenJob {
    param($Runtime,$Job,$SceneInfo)
    $scene=$SceneInfo.Scene
    $plan=Get-ECQwenSceneContextPlan -Runtime $Runtime -Scene $scene
    if([int]$plan.ContextTokens -ne [int]$Runtime.Context){
        $Runtime=Set-ECQwenRuntimeContext -Runtime $Runtime -ContextTokens ([int]$plan.ContextTokens)
        $plan=Get-ECQwenSceneContextPlan -Runtime $Runtime -Scene $scene
        if([int]$plan.ContextTokens -ne [int]$Runtime.Context){throw 'SharedRuntimeIdentityFailure: applied Qwen context differs from the post-restart per-scene plan.'}
    }else{
        $Runtime=Confirm-ECQwenRuntimeIdentityContext -Runtime $Runtime -ExpectedContextTokens ([int]$plan.ContextTokens)
    }
    $tokenCount=[int]$plan.TokenizerPromptTokens
    $reserve=[int]$plan.TemplateReserveTokens
    $safety=[int]$plan.SafetyMarginTokens
    $serializedPresetParameters=$Job.Parameters
    $requestBuild=$null
    if([string]$Runtime.Kind -eq 'Qwen36'){
        if([string]$plan.PreflightCountRoute -cne '/v1/messages/count_tokens'){
            throw 'ScenePreflightFailure: Qwen3.6 request is missing the exact RustingStrata messages count-token preflight.'
        }
        $requestBuild=New-ECQwenCompletionRequest -ApiModelId ([string]$Runtime.ApiModelId) -Scene $scene -PresetParameters $Job.Parameters
        $countBuild=[pscustomobject]@{Body=$plan.PreflightRequest}
        $messageParity=Test-ECQwenMessageParity -CountRequest $countBuild -CompletionRequest $requestBuild
        if(-not $messageParity.Passed){throw ('ScenePreflightFailure: count/generation normalized message contract mismatch: '+(@($messageParity.Errors)-join '; '))}
        $body=$requestBuild.Body
        $serializedPresetParameters=$requestBuild.SerializedParameters
        $requestJson=$requestBuild.RequestJson
    }else{
        $body=[ordered]@{
            model=[string]$Runtime.ApiModelId
            messages=@(@{role='system';content=[string]$scene.SystemPrompt},@{role='user';content=[string]$scene.UserPrompt})
            max_tokens=[int]$scene.MaxTokens
            stream=$false
        }
        foreach($p in $Job.Parameters.PSObject.Properties){$body[$p.Name]=$p.Value}
        $requestJson=ConvertTo-ECJson -Object $body
    }
    $start=Get-Date
    $response=Invoke-RestMethod -Uri ($Runtime.Api+'/v1/chat/completions') -Method Post -ContentType 'application/json' -Body $requestJson -TimeoutSec 3600
    $choice=@(Get-ECProperty -Object $response -Name 'choices' -Default @())|Select-Object -First 1
    if($null -eq $choice){throw 'Qwen completion returned no choice.'}
    $message=Get-ECProperty -Object $choice -Name 'message' -Default $null
    $visible=[string](Get-ECProperty -Object $message -Name 'content' -Default '')
    $trace=[string](Get-ECProperty -Object $message -Name 'reasoning_content' -Default '')
    $finish=[string](Get-ECProperty -Object $choice -Name 'finish_reason' -Default '')
    $usage=Get-ECProperty -Object $response -Name 'usage' -Default $null
    $actualPrompt=Get-ECProperty -Object $usage -Name 'prompt_tokens' -Default $null
    $completion=Get-ECProperty -Object $usage -Name 'completion_tokens' -Default $null
    $actualFit=$false
    $promptCountParityPassed=$false
    if([string]$Runtime.Kind -eq 'Qwen36'){
        if($null -ne $actualPrompt){
            $promptCountParityPassed=([int]$actualPrompt -eq $tokenCount)
            $actualFit=($promptCountParityPassed -and ([int]$actualPrompt+$reserve+[int]$scene.MaxTokens+$safety -le [int]$Runtime.Context))
        }
    }elseif($null -ne $actualPrompt){
        $actualFit=([int]$actualPrompt+[int]$scene.MaxTokens+$safety -le [int]$Runtime.Context)
    }
    $warnings=New-Object System.Collections.ArrayList
    if($finish -ne 'stop'){[void]$warnings.Add(('finish_reason is not stop: '+$finish))}
    if($null -eq $actualPrompt){[void]$warnings.Add('usage.prompt_tokens absent; preflight parity is unconfirmed.')}
    elseif([string]$Runtime.Kind -eq 'Qwen36' -and -not $promptCountParityPassed){[void]$warnings.Add(('PromptCountParityFailure: preflight input_tokens='+$tokenCount+'; generation usage.prompt_tokens='+[int]$actualPrompt))}
    elseif(-not $actualFit){[void]$warnings.Add('Actual rendered prompt plus unchanged output and configured reserves exceeds qualified context.')}
    if([string]::IsNullOrWhiteSpace($visible)){[void]$warnings.Add('Visible assistant content is empty.')}
    $status='Completed';if($warnings.Count -gt 0){$status='CompletedWithWarnings'}
    $generationSeconds=((Get-Date)-$start).TotalSeconds
    $pacingPromptTokens=$tokenCount;$pacingPromptTokenSource='PreflightTokenCount'
    if($null -ne $actualPrompt){$pacingPromptTokens=[int]$actualPrompt;$pacingPromptTokenSource='ResponseUsage'}
    $pacingCompletionTokens=$null;$pacingCompletionTokenSource='Unavailable'
    if($null -ne $completion){$pacingCompletionTokens=$completion;$pacingCompletionTokenSource='ResponseUsage'}
    $pacingTokenUsageStatus=if($null -ne $pacingPromptTokens -and $null -ne $pacingCompletionTokens){'Complete'}elseif($null -ne $pacingPromptTokens -or $null -ne $pacingCompletionTokens){'Partial'}else{'Unavailable'}
    $pacingDecision=Get-LocalAIThermalPacingDecision -GenerationSeconds $generationSeconds -PromptTokens $pacingPromptTokens -CompletionTokens $pacingCompletionTokens -ConsecutiveHeavyRuns $script:ECConsecutiveHeavyRuns -TelemetryStatus 'Unavailable_TimerFallback'
    if($pacingDecision.WorkloadClass -in @('Heavy','VeryHeavy')){$script:ECConsecutiveHeavyRuns++}else{$script:ECConsecutiveHeavyRuns=0}
    $pacingWait=Wait-LocalAIThermalPacing -Decision $pacingDecision -Label ($Job.ModelId+'/'+$Job.SceneId)
    $runId=(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
    $promptHash=Get-ECHashText -Text (([string]$scene.SystemPrompt)+[Environment]::NewLine+[string]$scene.UserPrompt)
    $requestSha=Get-ECHashText -Text $requestJson
    $preflightRoute=[string](Get-ECProperty -Object $plan -Name 'PreflightCountRoute' -Default '')
    $preflightRequest=Get-ECProperty -Object $plan -Name 'PreflightRequest' -Default $null
    $preflightRequestJson=[string](Get-ECProperty -Object $plan -Name 'PreflightRequestJSON' -Default '')
    $preflightResponse=Get-ECProperty -Object $plan -Name 'PreflightResponse' -Default $null
    $preflightMeasuredAt=[string](Get-ECProperty -Object $plan -Name 'PreflightMeasuredAt' -Default '')
    $templateIdentity=[string](Get-ECProperty -Object $plan -Name 'TemplateIdentitySHA256' -Default '')
    $runtimeBuildInfo=Get-ECProperty -Object $Runtime -Name 'RuntimeBuildInfo' -Default $null
    $runtimeBuildInfoSha=[string](Get-ECProperty -Object $Runtime -Name 'RuntimeBuildInfoSHA256' -Default '')
    $runtimeArguments=@(Get-ECProperty -Object $Runtime -Name 'RuntimeArguments' -Default @())
    $runtimeEnvironment=Get-ECProperty -Object $Runtime -Name 'RuntimeEnvironment' -Default $null
    $rendererMode=[string](Get-ECProperty -Object $Runtime -Name 'RendererMode' -Default '')
    $jinjaEnabled=Get-ECProperty -Object $Runtime -Name 'JinjaEnabled' -Default $null
    $chatTemplateOverride=[string](Get-ECProperty -Object $Runtime -Name 'ChatTemplateOverride' -Default '')
    $templateDeterminism=[string](Get-ECProperty -Object $plan -Name 'TemplateDeterminismStatus' -Default 'NotApplicable')
    $promptFingerprint=[string](Get-ECProperty -Object $plan -Name 'PromptInputFingerprintSHA256' -Default '')
    $renderContract=[string](Get-ECProperty -Object $plan -Name 'RenderContractSHA256' -Default '')
    $record=[pscustomobject]@{
        SchemaVersion=1;RunId=$runId;CampaignId=$script:ECManifest.CampaignId;ManifestSHA256=$script:ECManifestHash;Phase=$Job.Phase;LaneId=$Job.LaneId;LaneType=$Job.LaneType
        ModelId=$Job.ModelId;ModelSHA256=$Runtime.ModelSHA256;RuntimeId=$Runtime.RuntimeId;RuntimeSHA256=$Runtime.RuntimeSHA256;ApiModelId=$Runtime.ApiModelId
        SceneId=$Job.SceneId;ScenePath=$SceneInfo.Path;SceneSHA256=$SceneInfo.SHA256;PromptSHA256=$promptHash;SourcePromptSHA256=$promptHash
        PresetId=$Job.PresetId;PresetParameters=$Job.Parameters;RequestedPresetParameters=$Job.Parameters;SerializedRequestParameters=$serializedPresetParameters
        PresetApplicationStatus=$(if([string]$Runtime.Kind -eq 'Qwen36'){'DOCUMENTED_API_FIELDS_SERIALIZED'}else{'Request fields serialized; runtime effect not independently confirmed'})
        PresetRuntimeEffectStatus=$(if([string]$Runtime.Kind -eq 'Qwen36'){'NOT_ECHOED_BY_RUNTIME'}else{'NOT_INDEPENDENTLY_CONFIRMED'})
        Repetition=$Job.Repetition;ContextTokens=$Runtime.Context;ContextPlan=$plan
        TokenizerContentTokens=$tokenCount;PreflightInputTokens=$tokenCount;PreflightCountRoute=$preflightRoute;PreflightRequest=$preflightRequest;PreflightRequestJSON=$preflightRequestJson;PreflightResponse=$preflightResponse;PreflightMeasuredAt=$preflightMeasuredAt
        TemplateReserveTokens=$reserve;SafetyMarginTokens=$safety;RequiredContextTokens=$plan.RequiredTokens
        QualifiedContextTiers=@($plan.SupportedContextTiers);ApiContextTokens=$Runtime.ApiContextTokens;ApiIdentityVerifiedAt=$Runtime.ApiIdentityVerifiedAt
        ActualPromptTokens=$actualPrompt;PromptCountParityPassed=[bool]$promptCountParityPassed;RequestedMaxTokens=$scene.MaxTokens;CompletionTokens=$completion;ContextFitConfirmed=[bool]$actualFit
        PacingPromptTokens=$pacingPromptTokens;PacingPromptTokenSource=$pacingPromptTokenSource;PacingCompletionTokens=$pacingCompletionTokens;PacingCompletionTokenSource=$pacingCompletionTokenSource;PacingTokenUsageStatus=$pacingTokenUsageStatus
        Request=$body;RequestJSON=$requestJson;RequestSHA256=$requestSha;RequestContractSHA256=$requestSha;Response=$response
        TemplateIdentitySHA256=$templateIdentity
        RuntimeBuildInfo=$runtimeBuildInfo;RuntimeBuildInfoSHA256=$runtimeBuildInfoSha
        RuntimeArguments=$runtimeArguments;RuntimeEnvironment=$runtimeEnvironment
        RendererMode=$rendererMode;JinjaEnabled=$jinjaEnabled;ChatTemplateOverride=$chatTemplateOverride
        TemplateDeterminismStatus=$templateDeterminism
        PromptInputFingerprintSHA256=$promptFingerprint;RenderContractSHA256=$renderContract
        RenderedPromptSHA256=$null;RenderedPromptHashAvailable=$false
        VisibleOutput=$visible;ReasoningContent=$trace;ReasoningSource=$(if($trace){'API message reasoning_content field'}else{'NotPresent'})
        FinishReason=$finish;Status=$status;Warnings=@($warnings.ToArray());StartedAt=$start.ToString('o');CompletedAt=(Get-Date).ToString('o')
        DurationSeconds=[math]::Round($generationSeconds,2);ThermalPacing=$pacingDecision;PacingWait=$pacingWait;RunnerSHA256=$script:ECRunnerHash;HumanReview='Pending';CreatedAt=(Get-Date).ToString('o')
    }
    return (Save-ECRunRecord -Record $record)
}
function Invoke-ECQwenPhase {
    param([string]$Phase)
    $state=Get-ECState
    $queued=@($state.Jobs|Where-Object {$_.Phase -eq $Phase -and $_.Status -eq 'Queued'}|Sort-Object SceneId,PresetId,Repetition)
    if($Phase -eq 'QWEN_PILOT_Q36' -and $queued.Count -gt 0){
        $pilotModel=Get-ECQwenDefinition -ModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL'
        $queued=@(Get-ECQwenOrderedPilotJobs -Jobs $queued -Model $pilotModel -PilotDefinition $script:ECManifest.QwenPilot)
    }
    if($queued.Count -eq 0){Write-Host ('No queued Qwen jobs in '+$Phase+'.') -ForegroundColor Yellow;return}
    $models=@($queued|Select-Object -ExpandProperty ModelId -Unique)
    foreach($modelId in $models){
        $modelJobs=@($queued|Where-Object {$_.ModelId -eq $modelId})
        try{$runtime=Get-ECQwenRuntimeInfo -ModelId $modelId}catch{
            $failure=$_.Exception.Message
            $live=Get-ECState
            foreach($original in $modelJobs){
                $job=@($live.Jobs|Where-Object {$_.JobId -eq $original.JobId})|Select-Object -First 1
                if($null -ne $job -and $job.Status -eq 'Queued'){
                    $job.Status='HeldForRepair';$job.LastError=$failure
                    $job.HoldReason='Shared Qwen model/runtime gate failure before generation; this model lane is held.'
                    $job.CompletedAt=(Get-Date).ToString('o')
                    $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;Status='HeldForRepair';FailureScope='SharedRuntime';Error=$failure;CompletedAt=$job.CompletedAt;GenerationDispatched=$false})
                }
            }
            Save-ECCampaignState -State $live
            Write-Host ('Held all queued jobs for '+$modelId+'; Qwen runtime definition/gate failed before generation: '+$failure) -ForegroundColor Red
            continue
        }
        $ceiling=Start-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace -MaximumPerformancePercent ([int]$script:ECManifest.ExecutionPolicy.ProcessorMaximumPerformanceCeilingPercent)
        $previousRunId=''
        if(Test-Path -LiteralPath $runtime.StatePath -PathType Leaf){
            try{$previousRunId=[string](Get-Content -LiteralPath $runtime.StatePath -Raw -Encoding UTF8|ConvertFrom-Json).RunId}catch{}
        }
        try{
            try{
                Assert-ECNoKoboldRuntime
                $runtime=Start-ECQwenRuntime -Runtime $runtime -ContextTokens ([int]$runtime.Context)
            }catch{
                $startupFailure=$_.Exception.Message
                $live=Get-ECState
                foreach($original in $modelJobs){
                    $job=@($live.Jobs|Where-Object {$_.JobId -eq $original.JobId})|Select-Object -First 1
                    if($null -ne $job -and $job.Status -eq 'Queued'){
                        $job.Status='HeldForRepair';$job.LastError=$startupFailure
                        $job.HoldReason='Shared Qwen runtime startup/API identity/context verification failed; all jobs for this model are held.'
                        $job.CompletedAt=(Get-Date).ToString('o')
                        $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;Status='HeldForRepair';FailureScope='SharedRuntime';Error=$startupFailure;CompletedAt=$job.CompletedAt;GenerationDispatched=$false})
                    }
                }
                Save-ECCampaignState -State $live
                Write-Host ('Held all queued jobs for '+$modelId+' after runtime startup verification failed: '+$startupFailure) -ForegroundColor Red
                continue
            }
            foreach($original in $modelJobs){
                $live=Get-ECState
                $job=@($live.Jobs|Where-Object {$_.JobId -eq $original.JobId})|Select-Object -First 1
                if($null -eq $job -or $job.Status -ne 'Queued'){continue}
                $job.Status='Running';$job.Attempts=[int]$job.Attempts+1;$job.StartedAt=(Get-Date).ToString('o');Save-ECCampaignState -State $live
                try{
                    $sceneInfo=Get-ECScene -SceneId ([string]$job.SceneId)
                    $record=Invoke-ECQwenJob -Runtime $runtime -Job $job -SceneInfo $sceneInfo
                    $job.RunId=$record.RunId;$job.EvidencePath=$record.EvidencePath;$job.CompletedAt=$record.CompletedAt
                    if($record.Status -eq 'Completed'){$job.Status='Completed'}else{$job.Status='CompletedWithWarnings';$job.LastError=($record.Warnings -join '; ')}
                    $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;RunId=$job.RunId;Status=$job.Status;EvidencePath=$job.EvidencePath;CompletedAt=$job.CompletedAt;Error=$job.LastError})
                    Save-ECCampaignState -State $live
                    if($job.Status -eq 'CompletedWithWarnings'){
                        $warningScope='Scene'
                        if([string]$runtime.Kind -eq 'Qwen36' -and [bool]$record.PromptCountParityPassed){$warningScope='Job'}
                        $targets=Get-ECQwenHoldTargets -Jobs $live.Jobs -ModelId $modelId -SceneId ([string]$job.SceneId) -FailureScope $warningScope
                        foreach($sibling in $targets){$sibling.Status='HeldForRepair';$sibling.HoldReason=$(if($warningScope -eq 'Scene'){'Same-scene rendered-prompt preflight/parity failure; all four conditions for this scene are held.'}else{'This individual request completed with warnings; independent scene and preset lanes remain eligible.'})}
                        if($targets.Count -gt 0){Save-ECCampaignState -State $live}
                    }
                }catch{
                    $job.Status='HeldForRepair';$job.LastError=$_.Exception.Message;$job.CompletedAt=(Get-Date).ToString('o')
                    $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;Status='HeldForRepair';Error=$job.LastError;CompletedAt=$job.CompletedAt})
                    $failureScope='Scene'
                    if([string]$runtime.Kind -eq 'Qwen36'){$failureScope=Get-ECQwenFailureScope -Message $job.LastError}
                    $targets=Get-ECQwenHoldTargets -Jobs $live.Jobs -ModelId $modelId -SceneId ([string]$job.SceneId) -FailureScope $failureScope
                    foreach($dependent in $targets){
                        $dependent.Status='HeldForRepair'
                        if($failureScope -eq 'SharedRuntime'){$dependent.HoldReason='Shared Qwen runtime identity/context/ownership failure; all queued jobs for this model are held.'}
                        else{$dependent.HoldReason='Scene-local context/tokenizer/prompt/transport failure; unrelated scenes remain queued.'}
                    }
                    Save-ECCampaignState -State $live
                    Write-Host ('Held '+$job.LaneId+': '+$job.LastError) -ForegroundColor Red
                }
            }
        }finally{
            $newRunId=''
            $newPid=0
            if(Test-Path -LiteralPath $runtime.StatePath -PathType Leaf){
                try{$liveState=Get-Content -LiteralPath $runtime.StatePath -Raw -Encoding UTF8|ConvertFrom-Json;$newRunId=[string]$liveState.RunId;$newPid=[int]$liveState.ProcessId}catch{}
            }
            if($newPid -gt 0 -and $newRunId -ne $previousRunId){
                try{Stop-ECQwenRuntime -Runtime $runtime|Out-Null}catch{Write-Host ('CRITICAL: new Qwen run unload/stop cleanup not confirmed; owner state retained for recovery. '+$_.Exception.Message) -ForegroundColor Red}
            }
            try{$restore=Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace;Write-Host ('Processor ceiling restore: '+$restore.Status+' | '+$restore.Message) -ForegroundColor Green}
            catch{Write-Host ('CRITICAL: exact processor ceiling restore failed; recovery journal preserved: '+$_.Exception.Message) -ForegroundColor Red;throw}
        }
    }
}
function Release-ECQwenFullQueue {
    param([string]$ModelId,[string]$ReleaseUnit='')
    if($ModelId -like 'Qwen3.6*'){
        if([string]::IsNullOrWhiteSpace($ReleaseUnit)){
            $ReleaseUnit=Read-Host 'Release unit: BASELINE:BM-CHRON-001, BASELINE:BM-SYNTH-001, BASELINE:BM-WRITE-001, BASELINE:BM-SEMANTIC-001, PRESET-A, PRESET-B, or PRESET-C'
        }
        Release-ECQwen36PilotUnit -ReleaseUnit $ReleaseUnit
        return
    }
    $state=Get-ECState
    $model=Get-ECQwenDefinition -ModelId $ModelId
    $phase='QWEN_PILOT_Q4';if($ModelId -like 'Qwen3.6*'){$phase='QWEN_PILOT_Q36'}
    $pilot=@($state.Jobs|Where-Object {$_.Phase -eq $phase -and $_.Status -in @('Completed','CompletedWithWarnings')})
    if($pilot.Count -ne 7 -or @($pilot|Where-Object {$_.Status -ne 'Completed'}).Count -gt 0){throw 'All seven pilot jobs must complete without warnings before release.'}
    if(@($pilot|Where-Object {$_.ReviewStatus -ne 'APPROVE'}).Count -gt 0){throw 'Each of the seven pilot outputs must be individually reviewed and marked APPROVE in the review menu before full-queue release.'}
    $answer=Read-Host ('Review all seven pilot outputs for '+$ModelId+' and type APPROVE to create the 48-run matrix')
    if($answer -cne 'APPROVE'){Write-Host 'Full queue remains unreleased.' -ForegroundColor Yellow;return}
    if($null -eq $state.PilotReviews.PSObject.Properties[$ModelId]){$state.PilotReviews|Add-Member -NotePropertyName $ModelId -NotePropertyValue ([pscustomobject]@{Decision='APPROVE';ReviewedAt=(Get-Date).ToString('o');Reviewer='Local operator'})}
    else{$state.PilotReviews.$ModelId.Decision='APPROVE';$state.PilotReviews.$ModelId.ReviewedAt=(Get-Date).ToString('o')}
    $reuseCount=0
    foreach($scene in @($script:ECManifest.QwenScenes)){
        $pilotJob=@($pilot|Where-Object {$_.SceneId -eq $scene.BenchmarkId -and $_.LaneType -eq 'PilotBaseline'})|Select-Object -First 1
        $reuse=$null
        if($pilotJob -and (Test-Path -LiteralPath $pilotJob.EvidencePath -PathType Leaf)){
            $rec=Get-Content -LiteralPath $pilotJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
            $expectedRuntimeHash='';$expectedModelHash=''
            if($ModelId -like 'Qwen3.6*'){$gate=Get-Content -LiteralPath (Join-Path $script:ECWorkspace 'Launcher\State\Qwen36RustingStrata189Gate.json') -Raw -Encoding UTF8|ConvertFrom-Json;$expectedRuntimeHash=$gate.RuntimeSha256;$expectedModelHash=$gate.ModelSha256}
            else{$gate=Get-Content -LiteralPath (Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataGate.json') -Raw -Encoding UTF8|ConvertFrom-Json;$expectedRuntimeHash=$gate.Runtime.Sha256;$expectedModelHash=$gate.FirstShard.Sha256}
            $sceneNow=Get-ECScene -SceneId $scene.BenchmarkId
            $expectedPromptHash=Get-ECHashText -Text (([string]$sceneNow.Scene.SystemPrompt)+[Environment]::NewLine+[string]$sceneNow.Scene.UserPrompt)
            $expectedParameters=ConvertTo-ECJson -Object $model.BaselinePreset.Parameters
            $actualParameters=ConvertTo-ECJson -Object $rec.PresetParameters
            $exact=($rec.ModelId -eq $ModelId -and $rec.RuntimeSHA256 -eq $expectedRuntimeHash -and $rec.ModelSHA256 -eq $expectedModelHash -and $rec.SceneSHA256 -eq $sceneNow.SHA256 -and $rec.PromptSHA256 -eq $expectedPromptHash -and $rec.ContextTokens -eq 4096 -and $rec.RequestedMaxTokens -eq $scene.MaxTokens -and $rec.PresetId -eq $model.BaselinePreset.Id -and $actualParameters -eq $expectedParameters -and $rec.RunnerSHA256 -eq $script:ECRunnerHash -and $rec.FinishReason -eq 'stop' -and $rec.ContextFitConfirmed -eq $true -and -not [string]::IsNullOrWhiteSpace([string]$rec.ApiModelId) -and [string]$rec.Status -eq 'Completed')
            if($exact){$reuse=$rec}
        }
        $conditions=@([pscustomobject]@{Id=$model.BaselinePreset.Id;Parameters=$model.BaselinePreset.Parameters})+@($model.CompoundPresets)
        foreach($condition in $conditions){for($rep=1;$rep -le 3;$rep++){
            $job=New-ECJob -Phase $(if($ModelId -like 'Qwen3.6*'){'QWEN_FULL_Q36'}else{'QWEN_FULL_Q4'}) -ModelId $ModelId -SceneId $scene.BenchmarkId -PresetId $condition.Id -Parameters $condition.Parameters -Repetition $rep -LaneType 'FullMatrix'
            if($condition.Id -eq $model.BaselinePreset.Id -and $rep -eq 1 -and $null -ne $reuse){$job.Status='Completed';$job.RunId=$reuse.RunId;$job.EvidencePath=$reuse.EvidencePath;$job.ReuseFromPilotRunId=$reuse.RunId;$job.CompletedAt=(Get-Date).ToString('o');$job.HoldReason='Pilot baseline reused after exact model/runtime/scene/context/output/preset/runner checks.';$reuseCount++}
            $state.Jobs=@($state.Jobs)+@($job)
        }}
    }
    Save-ECCampaignState -State $state
    Write-Host ('Full Qwen matrix released. 48 cells; reused '+$reuseCount+' pilot baseline runs; additional generation count='+(48-$reuseCount)+'.') -ForegroundColor Green
}
function Invoke-ECLegacyCore {
    $state=Get-ECState
    $pending=@($state.Jobs|Where-Object {$_.Phase -eq 'LEGACY_CORE' -and $_.Status -eq 'Queued'})
    if($pending.Count -eq 0){Write-Host 'No queued legacy core jobs.' -ForegroundColor Yellow;return}
    Invoke-ECLegacyPhase -Phase 'LEGACY_CORE'
}
function Release-ECNemotronConditional {
    $state=Get-ECState
    $core=@($state.Jobs|Where-Object {$_.Phase -eq 'LEGACY_CORE' -and $_.ModelId -eq 'Nemotron-3-Nano-4B' -and $_.SceneId -eq 'BM-CHRON-001'})
    if($core.Count -ne 6 -or @($core|Where-Object {$_.Status -ne 'Completed' -or $_.ReviewStatus -ne 'APPROVE'}).Count -gt 0){throw 'All six Nemotron N1/N4 core outputs must complete and be individually reviewed APPROVE before conditional release.'}
    $n4=@($core|Where-Object {$_.PresetId -eq 'NEMO-N4-SPECB'})
    $n1=@($core|Where-Object {$_.PresetId -eq 'NEMO-N1-BASE'})
    if($n4.Count -ne 3 -or $n1.Count -ne 3){throw 'Expected three official N1 baseline and three N4 candidate core results.'}
    $jobs=@($state.Jobs|Where-Object {$_.Phase -eq 'NEMOTRON_CONDITIONAL' -and $_.Status -eq 'HeldForReview'})
    if($jobs.Count -ne 6){throw 'Conditional Nemotron batch not found or already released.'}
    $rationale=Read-Host 'Record why N4 is repeatably better than official N1 without a hard provenance/constraint failure'
    if([string]::IsNullOrWhiteSpace($rationale)){throw 'A human comparison rationale is required; conditional lane remains held.'}
    $answer=Read-Host 'Type RELEASE-NEMOTRON-CONDITIONAL to release six one-factor follow-ups'
    if($answer -cne 'RELEASE-NEMOTRON-CONDITIONAL'){return}
    foreach($job in $jobs){$job.Status='Queued';$job.HoldReason='Human-reviewed repeatable N4 advantage; rationale='+$rationale}
    if($null -eq $state.PSObject.Properties['ConditionalReleaseNotes']){$state|Add-Member -NotePropertyName ConditionalReleaseNotes -NotePropertyValue ([pscustomobject]@{})}
    $state.ConditionalReleaseNotes|Add-Member -NotePropertyName Nemotron -NotePropertyValue ([pscustomobject]@{Rationale=$rationale;ReleasedAt=(Get-Date).ToString('o');CoreRunIds=@($core|ForEach-Object {$_.RunId})}) -Force
    Save-ECCampaignState -State $state
}
function Release-ECWinnerCrossValidation {
    param([ValidateSet('Gemma-4-26B-A4B','Phi-4-mini-instruct')][string]$ModelId,[string]$WinnerPresetId)
    $model=Get-ECModelDefinition -ModelId $ModelId
    $allowed=@($model.PrimaryConditions|ForEach-Object {$_.Id})
    if($allowed -notcontains $WinnerPresetId){throw 'Selected winner is not one of the tested primary conditions.'}
    $stateBefore=Get-ECState
    $primary=@($stateBefore.Jobs|Where-Object {$_.ModelId -eq $ModelId -and $_.SceneId -eq $model.PrimaryScene})
    if($primary.Count -eq 0 -or @($primary|Where-Object {$_.Status -ne 'Completed' -or $_.ReviewStatus -ne 'APPROVE'}).Count -gt 0){throw 'Every primary-ladder output must complete and be individually reviewed APPROVE before selecting the winner.'}
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.ModelId -eq $ModelId -and $_.LaneType -eq 'WinnerCrossValidation' -and $_.Status -eq 'HeldForReview'})
    if($jobs.Count -ne 3){throw 'Expected exactly three held winner cross-validation requests.'}
    $winner=@($model.PrimaryConditions|Where-Object {$_.Id -eq $WinnerPresetId})|Select-Object -First 1
    foreach($job in $jobs){$job.PresetId=$WinnerPresetId;$job.Parameters=$winner.Parameters;$job.JobId=$job.Phase+'|'+$job.ModelId+'|'+$job.SceneId+'|'+$WinnerPresetId+'|R'+$job.Repetition;$job.Status='Queued';$job.HoldReason='Released after human winner selection: '+$WinnerPresetId}
    $state.WinnerSelections|Add-Member -NotePropertyName $ModelId -NotePropertyValue ([pscustomobject]@{WinnerPresetId=$WinnerPresetId;SelectedAt=(Get-Date).ToString('o')}) -Force
    Save-ECCampaignState -State $state
}
function Set-ECJobReview {
    param([string]$RunId,[ValidateSet('APPROVE','HOLD','REJECT')][string]$Decision,[string]$Comment='')
    $state=Get-ECState
    $job=@($state.Jobs|Where-Object {$_.RunId -eq $RunId})|Select-Object -First 1
    if($null -eq $job -or -not(Test-Path -LiteralPath $job.EvidencePath -PathType Leaf)){throw 'RunId/evidence file not found in campaign index.'}
    if([string]$job.Phase -eq 'BM_DISTILL_PACKET' -and $Decision -eq 'APPROVE'){
        $packet=Get-Content -LiteralPath $job.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
        if([string]$job.Status -ne 'Completed' -or $null -eq $packet.ComponentPacketValidation -or $packet.ComponentPacketValidation.Passed -ne $true){throw 'Packet approval requires completed generation and deterministic PASS.'}
        if([string]::IsNullOrWhiteSpace($Comment)){throw 'Human semantic-review comment is required for BM-DISTILL packet approval.'}
    }
    $reviewedAt=Get-Date
    $review=[pscustomobject]@{RunId=$RunId;Decision=$Decision;Comment=$Comment;ReviewedAt=$reviewedAt.ToString('o');Reviewer='Local operator'}
    $reviewPath=Join-Path $script:ECReviewRoot ($RunId+'.review.'+$reviewedAt.ToString('yyyyMMdd_HHmmss_fff')+'.json')
    Write-ECJson -Object $review -Path $reviewPath -NoOverwrite
    if($null -eq $job.PSObject.Properties['ReviewHistory']){$job|Add-Member -NotePropertyName ReviewHistory -NotePropertyValue @()}
    $job.ReviewHistory=@($job.ReviewHistory)+@($review)
    $job.ReviewStatus=$Decision;$job.ReviewPath=$reviewPath
    Save-ECCampaignState -State $state
}
function Resume-ECInterruptedJobs {
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.Status -eq 'Interrupted'})
    if($jobs.Count -eq 0){Write-Host 'No interrupted campaign jobs.' -ForegroundColor Yellow;return}
    $answer=Read-Host ('After checking the previous attempt/evidence, type RESUME to requeue '+$jobs.Count+' interrupted jobs')
    if($answer -cne 'RESUME'){return}
    foreach($job in $jobs){$job.Status='Queued';$job.HoldReason='Explicit RESUME after process interruption; previous attempt remains in AttemptHistory.'}
    Save-ECCampaignState -State $state
}
function Resume-ECHeldLane {
    param([string]$ModelId,[string]$SceneId)
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.ModelId -eq $ModelId -and $_.SceneId -eq $SceneId -and $_.Status -eq 'HeldForRepair'})
    if($jobs.Count -eq 0){Write-Host 'No held jobs found for that model/scene.' -ForegroundColor Yellow;return}
    $answer=Read-Host ('After repairing the cause and reviewing prior evidence, type RESUME to release '+$jobs.Count+' held jobs')
    if($answer -cne 'RESUME'){return}
    foreach($job in $jobs){$job.Status='Queued';$job.HoldReason='Manually resumed after repair; prior attempts remain in AttemptHistory.'}
    Save-ECCampaignState -State $state
}
function Invoke-ECQwen4TechnicalQualification {
    Assert-ECNoKoboldRuntime
    $ceiling=Start-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace -MaximumPerformancePercent ([int]$script:ECManifest.ExecutionPolicy.ProcessorMaximumPerformanceCeilingPercent)
    try{
        $model=Get-ECQwenDefinition -ModelId 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS'
        $life=Join-Path $script:ECQwenModuleRoot 'Qwen4RustingStrataLifecycle.ps1'
        if(-not(Test-Path -LiteralPath $life -PathType Leaf)){throw 'Qwen4 lifecycle adapter is missing.'}
        . $life
        $gatePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataGate.json'
        $statePath=Join-Path $script:ECWorkspace 'Launcher\State\Qwen4RustingStrataServer.json'
        $null=Invoke-Qwen4TechnicalQualification -WorkspaceRoot $script:ECWorkspace -ModelDefinition $model -GatePath $gatePath -StatePath $statePath -RunRoot $script:ECRunRoot
        $state=Get-ECState
        foreach($job in @($state.Jobs|Where-Object {$_.Phase -eq 'QWEN_PILOT_Q4' -and $_.Status -eq 'HeldForRepair'})){$job.Status='Queued';$job.HoldReason='Technical Qwen4 exact-input/runtime/API/unload/stop qualification passed.'}
        Save-ECCampaignState -State $state
        Write-Host 'Qwen4 cleared for its seven-request semantic pilot only.' -ForegroundColor Green
    }finally{
        $restore=Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace
        Write-Host ('Qwen4 technical qualification processor ceiling restore: '+$restore.Status+' | '+$restore.Message) -ForegroundColor Green
    }
}
function Show-ECCampaignStatus {
    $state=Get-ECState
    Write-Host ''
    Write-Host 'INTEGRATED EXECUTION CAMPAIGN v0.5' -ForegroundColor Cyan
    Write-Host ('Manifest SHA-256: '+$script:ECManifestHash) -ForegroundColor DarkGray
    foreach($group in @($state.Jobs|Group-Object Phase)){
        $counts=@($group.Group|Group-Object Status|ForEach-Object {$_.Name+'='+$_.Count}) -join ', '
        Write-Host ($group.Name+': '+$counts)
    }
    Write-Host 'Qwen pilot reviews:'
    foreach($model in @($script:ECManifest.QwenModels)){
        $decision=Get-ECProperty -Object $state.PilotReviews -Name ([string]$model.ModelId) -Default $null
        $text='PENDING';if($null -ne $decision){$text=[string]$decision.Decision}
        Write-Host ('  '+$model.ModelId+': '+$text)
    }
    Write-Host ''
}
function Export-ECReviewPacket {
    $state=Get-ECState
    $records=@()
    foreach($job in @($state.Jobs|Where-Object {$_.EvidencePath -and (Test-Path -LiteralPath $_.EvidencePath -PathType Leaf)})){
        $run=Get-Content -LiteralPath $job.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
        $records+=@([pscustomobject]@{JobId=$job.JobId;RunId=$job.RunId;Phase=$job.Phase;ModelId=$job.ModelId;SceneId=$job.SceneId;PresetId=$job.PresetId;Repetition=$job.Repetition;Status=$job.Status;EvidencePath=$job.EvidencePath;VisibleOutput=$run.VisibleOutput;ReasoningContent=$run.ReasoningContent;Warnings=$run.Warnings})
    }
    $packet=[pscustomobject]@{CampaignId=$state.CampaignId;CreatedAt=(Get-Date).ToString('o');ManifestSHA256=$script:ECManifestHash;RunnerSHA256=$script:ECRunnerHash;PilotReviews=$state.PilotReviews;WinnerSelections=$state.WinnerSelections;ComponentReviews=(Get-ECProperty -Object $state -Name 'ComponentReviews' -Default $null);Runs=$records}
    $path=Join-Path $script:ECReviewRoot ('CampaignReview_'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.json')
    Write-ECJson -Object $packet -Path $path -NoOverwrite
    Write-Host ('Review packet created: '+$path) -ForegroundColor Green
    Start-Process -FilePath 'explorer.exe' -ArgumentList ('"'+$script:ECReviewRoot+'"')|Out-Null
}
function Get-ECRouteFixtureResult {
    param([ValidateSet('A','B')][string]$Scenario)
    $safety=512;$auditWindow=12288;$auditMaxOutput=768
    if($Scenario -eq 'A'){
        $inputTokens=11300;$requestedOutputTokens=640;$required=$inputTokens+$requestedOutputTokens+$safety
        $distillInput=11300;$distillMaxOutput=3072;$distillWindow=16384;$distillRequired=$distillInput+$distillMaxOutput+$safety
        $passed=($required -gt $auditWindow) -and ($distillRequired -le $distillWindow) -and ($requestedOutputTokens -le $auditMaxOutput)
        return [pscustomobject]@{Scenario='A';InputTokens=$inputTokens;RequestedOutputTokens=$requestedOutputTokens;SafetyMarginTokens=$safety;AuditContextWindow=$auditWindow;AuditRequiredTokens=$required;DirectAuditFits=$false;DistillerInputTokens=$distillInput;DistillerMaxOutputTokens=$distillMaxOutput;DistillerContextWindow=$distillWindow;DistillerRequiredTokens=$distillRequired;DistillerFits=($distillRequired -le $distillWindow);Route=@('DISTILL-4B','AUDIT-26B');Qualification='SyntheticOnly';Passed=[bool]$passed;Note='The distilled packet must be recounted before AUDIT-26B; no token count is assumed for its output.'}
    }
    $inputTokens=5500;$requestedOutputTokens=640;$required=$inputTokens+$requestedOutputTokens+$safety;$fits=$required -le $auditWindow
    return [pscustomobject]@{Scenario='B';InputTokens=$inputTokens;RequestedOutputTokens=$requestedOutputTokens;SafetyMarginTokens=$safety;AuditContextWindow=$auditWindow;AuditRequiredTokens=$required;DirectAuditFits=[bool]$fits;Route=@('AUDIT-26B');Qualification='SyntheticOnly';Passed=[bool]$fits;Note='Direct qualified auditor route; no distiller or writer is added.'}
}
function Invoke-ECRouteFixturePhase {
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.Phase -eq 'BM_ROUTE_FIXTURE' -and $_.Status -eq 'Queued'})
    if($jobs.Count -eq 0){Write-Host 'No queued BM-ROUTE-001 synthetic fixtures.' -ForegroundColor Yellow;return}
    $sceneInfo=Get-ECScene -SceneId 'BM-ROUTE-001'
    foreach($original in $jobs){
        $live=Get-ECState;$job=@($live.Jobs|Where-Object {$_.JobId -eq $original.JobId})|Select-Object -First 1
        if($null -eq $job -or $job.Status -ne 'Queued'){continue}
        $job.Status='Running';$job.Attempts=[int]$job.Attempts+1;$job.StartedAt=(Get-Date).ToString('o');Save-ECCampaignState -State $live
        try{
            $route=Get-ECRouteFixtureResult -Scenario ([string]$job.Parameters.Scenario)
            $runId=(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
            $record=[pscustomobject]@{SchemaVersion=1;RunId=$runId;CampaignId=$script:ECManifest.CampaignId;Phase=$job.Phase;ComponentId=$job.ComponentId;ExecutionKind='DeterministicFixture';GenerativeCalls=0;LaneId=$job.LaneId;LaneType=$job.LaneType;ModelId='DeterministicController';RuntimeId='None';SceneId=$job.SceneId;ScenePath=$sceneInfo.Path;SceneSHA256=$sceneInfo.SHA256;PresetId=$job.PresetId;Scenario=[string]$job.Parameters.Scenario;RouteEvidence=$route;SourceVersion=[string]$sceneInfo.Scene.SourceVersion;Status=$(if($route.Passed){'Completed'}else{'CompletedWithWarnings'});SyntheticOnly=$true;RoleQualificationChanged=$false;SemanticStatus='PENDING_HUMAN_REVIEW';StartedAt=$job.StartedAt;CompletedAt=(Get-Date).ToString('o');HumanReview='Pending';RunnerSHA256=$script:ECRunnerHash;CreatedAt=(Get-Date).ToString('o')}
            $saved=Save-ECRunRecord -Record $record
            $job.RunId=$saved.RunId;$job.EvidencePath=$saved.EvidencePath;$job.CompletedAt=$saved.CompletedAt;$job.Status=$saved.Status
            $job.LastError=$(if($saved.Status -eq 'Completed'){''}else{'Synthetic route fixture failed.'})
            $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;RunId=$job.RunId;Status=$job.Status;EvidencePath=$job.EvidencePath;CompletedAt=$job.CompletedAt;Error=$job.LastError})
            Save-ECCampaignState -State $live
        }catch{$job.Status='HeldForRepair';$job.LastError=$_.Exception.Message;$job.CompletedAt=(Get-Date).ToString('o');Save-ECCampaignState -State $live}
    }
}
function Invoke-ECComponentPilots {
    param([switch]$RunTrack,[switch]$RunRoute)
    if($RunTrack){Invoke-ECLegacyPhase -Phase 'BM_TRACK_PILOT'}
    if($RunRoute){Invoke-ECRouteFixturePhase}
}
function Release-ECComponentDistillCandidate {
    param([ValidateSet('Phi-4-mini-instruct','Nemotron-3-Nano-4B')][string]$ModelId,[Parameter(Mandatory=$true)][string]$Rationale)
    if([string]::IsNullOrWhiteSpace($Rationale)){throw 'A human selection rationale is required.'}
    $state=Get-ECState
    $trackAll=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-TRACK-001' -and $_.SceneId -eq 'BM-TRACK-001'})
    if($trackAll.Count -ne 2 -or @($trackAll|Where-Object {$_.Status -notin @('Completed','CompletedWithWarnings') -or $_.ReviewStatus -eq 'Pending'}).Count -gt 0){throw 'Both TRACK candidates must complete and receive individual review before helper selection.'}
    $track=@($trackAll|Where-Object {$_.ModelId -eq $ModelId -and $_.Status -eq 'Completed' -and $_.ReviewStatus -eq 'APPROVE'})
    if($track.Count -ne 1){throw 'Selected helper must pass BM-TRACK and receive APPROVE.'}
    $role=Get-ECModelDefinition -ModelId $ModelId
    $roleEvidence=@($state.Jobs|Where-Object {$_.Phase -eq 'LEGACY_CORE' -and $_.ModelId -eq $ModelId -and $_.SceneId -eq [string]$role.PrimaryScene -and $_.Status -eq 'Completed' -and $_.ReviewStatus -eq 'APPROVE' -and $_.EvidencePath -and (Test-Path -LiteralPath $_.EvidencePath -PathType Leaf)})
    if($roleEvidence.Count -lt 1){throw ('Human-approved v0.5 primary-scene role evidence is required before selecting '+$ModelId+' as the distiller.')}
    $packetJobs=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_PACKET'})
    if($packetJobs.Count -ne 2){throw 'Expected exactly two held candidate packet lanes.'}
    $selected=@($packetJobs|Where-Object {$_.ModelId -eq $ModelId -and $_.Status -eq 'HeldForReview'})
    if($selected.Count -ne 1){throw 'Selected distiller is missing, already released, or not independently held.'}
    foreach($job in $packetJobs){if($job.ModelId -eq $ModelId){$job.Status='Queued';$job.HoldReason='Selected after BM-TRACK-001 human approval: '+$Rationale}else{$job.HoldReason='Not selected for BM-DISTILL-001; remains held. '+$Rationale}}
    if($null -eq $state.PSObject.Properties['ComponentReviews']){$state|Add-Member -NotePropertyName ComponentReviews -NotePropertyValue ([pscustomobject]@{})}
    $state.ComponentReviews|Add-Member -NotePropertyName BM_DISTILL_HELPER -NotePropertyValue ([pscustomobject]@{ModelId=$ModelId;Rationale=$Rationale;SelectedAt=(Get-Date).ToString('o')}) -Force
    Save-ECCampaignState -State $state
}
function Release-ECComponentDistillContinuation {
    $state=Get-ECState
    $reviews=Get-ECProperty -Object $state -Name 'ComponentReviews' -Default $null
    $selection=Get-ECProperty -Object $reviews -Name 'BM_DISTILL_HELPER' -Default $null
    if($null -eq $selection){throw 'No human-selected BM-DISTILL helper exists.'}
    $modelId=[string]$selection.ModelId
    $packetJob=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_PACKET' -and $_.ModelId -eq $modelId})|Select-Object -First 1
    if($null -eq $packetJob -or $packetJob.Status -ne 'Completed' -or $packetJob.ReviewStatus -ne 'APPROVE'){throw 'Selected packet must complete and receive APPROVE after deterministic and semantic review.'}
    $packet=Get-Content -LiteralPath $packetJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
    if($null -eq $packet.ComponentPacketValidation -or $packet.ComponentPacketValidation.Passed -ne $true){throw 'Selected packet deterministic gate did not pass.'}
    $pair=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_GEMMA_COMPARE'})
    if($pair.Count -ne 2 -or @($pair|Where-Object {$_.Status -ne 'HeldForReview'}).Count -gt 0){throw 'Expected two held direct/assisted Gemma arms.'}
    foreach($job in $pair){
        $job.Status='Queued';$job.DistillerRunId=[string]$packetJob.RunId;$job.DistillerModelId=$modelId
        $job.DistillerEvidencePath=[string]$packetJob.EvidencePath;$job.PacketSHA256=[string]$packet.ComponentPacketSHA256
        $job.HoldReason='Released after deterministic packet PASS and human semantic approval.'
    }
    $reviews|Add-Member -NotePropertyName BM_DISTILL_CONTINUATION_RELEASE -NotePropertyValue ([pscustomobject]@{ModelId=$modelId;PacketRunId=$packetJob.RunId;ReleasedAt=(Get-Date).ToString('o');ReviewPath=$packetJob.ReviewPath}) -Force
    Save-ECCampaignState -State $state
}
function Test-ECDistillPairContextFit {
    Assert-ECNoQwenRuntime
    $state=Get-ECState
    $pair=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_GEMMA_COMPARE' -and $_.Status -eq 'Queued'})
    if($pair.Count -ne 2){throw 'Both paired Gemma arms must be queued together.'}
    $direct=@($pair|Where-Object {$_.PresetId -eq 'GEMMA-DISTILL-DIRECT'})|Select-Object -First 1
    $assisted=@($pair|Where-Object {$_.PresetId -eq 'GEMMA-DISTILL-ASSISTED'})|Select-Object -First 1
    if($null -eq $direct -or $null -eq $assisted){throw 'Direct/assisted Gemma pair is incomplete.'}
    try{
        $model=Get-ECModelDefinition -ModelId 'Gemma-4-26B-A4B'
        $binding=Get-ECModelBinding -Model $model
        if(-not(Start-OrSwitchModel -TargetModelFile ([string]$binding.ModelFile) -Quiet -ContextSizeOverride 3072)){throw 'Runtime Manager could not load Gemma at exact 3072 context.'}
        $active=Get-LocalAIActiveModelContext -WorkspaceRoot $script:ECWorkspace -BaseUrl $script:ECBaseUrl -Port ([int]([uri]$script:ECBaseUrl).Port)
        if(-not [string]::Equals([string]$active.ModelFile,[string]$binding.ModelFile,[StringComparison]::OrdinalIgnoreCase)){throw 'Active Gemma model identity mismatch.'}
        $live=Get-LocalAIKoboldContextLimit -BaseUrl $script:ECBaseUrl
        if([int]$live -ne 3072){throw ('AppliedContextMismatch: expected 3072, found '+$live)}
        $resolved=Get-LocalAIModelGenerationProfile -WorkspaceRoot $script:ECWorkspace -ModelContext $active
        foreach($job in @($direct,$assisted)){
            $sceneInfo=Get-ECDistillContinuationSceneInfo -Job $job
            $plan=Get-ECContextPlan -ModelId ([string]$job.ModelId) -ModelFile ([string]$binding.ModelFile) -Profile $resolved.Profile -SceneInfo $sceneInfo -RequiredContextTokens 3072
            if([int]$plan.ContextTokens -ne 3072 -or [int]$plan.MaxTokens -ne 700){throw 'Exact paired context/output contract is not 3072/700.'}
            $job.ContextTokens=[int]$plan.ContextTokens;$job.ContextPlanHash=[string]$plan.PlanSHA256;$job.PromptTokens=[int]$plan.PromptTokens
        }
        Save-ECCampaignState -State $state
        Write-Host ('Context preflight passed: direct='+$direct.PromptTokens+'; assisted='+$assisted.PromptTokens+'; exact context 3072; output 700.') -ForegroundColor Green
        return $true
    }catch{
        $reason=$_.Exception.Message;$status='HeldForRepair'
        if($reason -match '(?i)ContextFitFailure|NoSafeContext|AppliedContextMismatch'){$status='HeldNoSafeContext'}
        foreach($job in @($direct,$assisted)){$job.Status=$status;$job.HoldReason='Paired comparison not dispatched: '+$reason;$job.CompletedAt=(Get-Date).ToString('o')}
        Save-ECCampaignState -State $state
        Write-Host ('Both comparison arms held; no Gemma generation dispatched. '+$reason) -ForegroundColor Yellow
        return $false
    }
}
function Invoke-ECComponentDistillPacket {Invoke-ECLegacyPhase -Phase 'BM_DISTILL_PACKET'}
function Invoke-ECComponentDistillComparison {
    if(-not(Test-ECDistillPairContextFit)){return}
    Invoke-ECLegacyPhase -Phase 'BM_DISTILL_GEMMA_COMPARE'
    $state=Get-ECState
    $pair=@($state.Jobs|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001' -and $_.Phase -eq 'BM_DISTILL_GEMMA_COMPARE'})
    $directJob=@($pair|Where-Object {$_.PresetId -eq 'GEMMA-DISTILL-DIRECT'})|Select-Object -First 1
    $assistedJob=@($pair|Where-Object {$_.PresetId -eq 'GEMMA-DISTILL-ASSISTED'})|Select-Object -First 1
    if($null -eq $directJob -or $null -eq $assistedJob -or $directJob.Status -notin @('Completed','CompletedWithWarnings') -or $assistedJob.Status -notin @('Completed','CompletedWithWarnings')){Write-Host 'Paired comparison incomplete; no outcome record created.' -ForegroundColor Yellow;return}
    $helperJob=@($state.Jobs|Where-Object {$_.RunId -eq [string]$directJob.DistillerRunId})|Select-Object -First 1
    if($null -eq $helperJob){throw 'Selected helper job is missing from campaign state.'}
    $helper=Get-Content -LiteralPath $helperJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
    $direct=Get-Content -LiteralPath $directJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
    $assisted=Get-Content -LiteralPath $assistedJob.EvidencePath -Raw -Encoding UTF8|ConvertFrom-Json
    $metrics=Get-ECDistillComponentEconomyMetrics -HelperRecord $helper -DirectRecord $direct -AssistedRecord $assisted -ContextTokens 3072 -SafetyMarginTokens ([int]$script:ECManifest.ContextPlanner.SafetyMarginTokens)
    $runId=(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
    $record=[pscustomobject]@{
        SchemaVersion=1;RunId=$runId;CampaignId=$script:ECManifest.CampaignId;Phase='BM_DISTILL_COMPONENT_ECONOMY_OUTCOME'
        ComponentId='BM-DISTILL-001';ExecutionKind='PairedComparison'
        HelperModelId=$helper.ModelId;HelperRunId=$helper.RunId;HelperEvidencePath=$helper.EvidencePath
        DirectModelId=$direct.ModelId;DirectRunId=$direct.RunId;DirectEvidencePath=$direct.EvidencePath
        AssistedModelId=$assisted.ModelId;AssistedRunId=$assisted.RunId;AssistedEvidencePath=$assisted.EvidencePath
        GemmaProfileId=$direct.ModelProfileId;GemmaProfileSHA256=$direct.ModelProfileSHA256
        RuntimeId=$direct.RuntimeId;RuntimeSHA256=$direct.RuntimeSHA256
        SceneId='BM-DISTILL-CONTINUATION-001';SceneSHA256=$direct.SceneSHA256;ContextTokens=3072;RequestedMaxTokens=700
        ComponentEconomy=$metrics;FinalQualityDisposition='PENDING_HUMAN_REVIEW';ContextReliefDisposition=$metrics.ContextReliefDisposition
        WorkloadReliefDisposition='PENDING_HUMAN_REVIEW';ReviewStatus='PENDING_HUMAN_REVIEW'
        HelperOutput=$helper.VisibleOutput;DirectFinalOutput=$direct.VisibleOutput;AssistedFinalOutput=$assisted.VisibleOutput
        DirectDeterministicValidation=$direct.DeterministicFinalValidation;AssistedDeterministicValidation=$assisted.DeterministicFinalValidation
        HumanReview='Pending';RunnerSHA256=$script:ECRunnerHash;CreatedAt=(Get-Date).ToString('o')
    }
    $saved=Save-ECRunRecord -Record $record
    $reviews=Get-ECProperty -Object $state -Name 'ComponentReviews' -Default $null
    if($null -eq $reviews){$state|Add-Member -NotePropertyName ComponentReviews -NotePropertyValue ([pscustomobject]@{});$reviews=$state.ComponentReviews}
    $reviews|Add-Member -NotePropertyName BM_DISTILL_COMPARISON -NotePropertyValue ([pscustomobject]@{RunId=$saved.RunId;EvidencePath=$saved.EvidencePath;CreatedAt=$saved.CreatedAt;ReviewStatus='PENDING_HUMAN_REVIEW'}) -Force
    Save-ECCampaignState -State $state
    Write-Host ('BM-DISTILL paired outcome record: '+$saved.EvidencePath) -ForegroundColor Green
}
function Set-ECDistillOutcomeReview {
    param([string]$ComparisonRunId,
        [ValidateSet('NON_INFERIOR','IMPROVED','REGRESSED','FAILED')][string]$FinalQualityDisposition,
        [ValidateSet('YES','NO')][string]$UncertaintyRetention,
        [ValidateSet('PASS','PARTIAL','FAIL')][string]$HelperWorkCorrectness,
        [ValidateSet('YES','NO')][string]$DownstreamReDerivationRequired,
        [ValidateSet('YES','NO')][string]$DownstreamHelperWorkRepeated,
        [ValidateSet('CONTEXT_RELIEF_WIN','NO_CONTEXT_RELIEF','NOT_MATERIAL','PENDING')][string]$ContextReliefDisposition,
        [ValidateSet('WORKLOAD_RELIEF_WIN','NO_WORKLOAD_RELIEF','PENDING')][string]$WorkloadReliefDisposition,
        [ValidateRange(0,7)][int]$HardObligationCoverage,
        [ValidateRange(0,12)][int]$SourceIdCoverage,
        [ValidateRange(0,100000)][int]$RepairVerificationPromptTokens,
        [ValidateRange(0,100000)][int]$RepairVerificationCompletionTokens,
        [string]$Rationale)
    if([string]::IsNullOrWhiteSpace($Rationale)){throw 'Human outcome-review rationale is required.'}
    $state=Get-ECState
    $reviews=Get-ECProperty -Object $state -Name 'ComponentReviews' -Default $null
    $reference=Get-ECProperty -Object $reviews -Name 'BM_DISTILL_COMPARISON' -Default $null
    if($null -eq $reference -or [string]$reference.RunId -ne $ComparisonRunId -or -not(Test-Path -LiteralPath ([string]$reference.EvidencePath) -PathType Leaf)){throw 'BM-DISTILL comparison evidence identity mismatch.'}
    $comparison=Get-Content -LiteralPath ([string]$reference.EvidencePath) -Raw -Encoding UTF8|ConvertFrom-Json
    $metrics=$comparison.ComponentEconomy;$qualityPass=$FinalQualityDisposition -in @('NON_INFERIOR','IMPROVED')
    if($ContextReliefDisposition -eq 'CONTEXT_RELIEF_WIN' -and ([int]$metrics.DownstreamPromptTokensSaved -le 0 -or -not $qualityPass -or $HardObligationCoverage -ne 7 -or $SourceIdCoverage -ne 12 -or $UncertaintyRetention -ne 'YES')){throw 'CONTEXT_RELIEF_WIN requires positive prompt savings, non-inferior quality and complete obligations/provenance/uncertainties.'}
    if($WorkloadReliefDisposition -eq 'WORKLOAD_RELIEF_WIN' -and (-not $qualityPass -or $HardObligationCoverage -ne 7 -or $SourceIdCoverage -ne 12 -or $UncertaintyRetention -ne 'YES' -or $HelperWorkCorrectness -ne 'PASS' -or $DownstreamReDerivationRequired -ne 'NO' -or $DownstreamHelperWorkRepeated -ne 'NO')){throw 'WORKLOAD_RELIEF_WIN requires correct helper work, no repeat/re-derivation, full coverage and non-inferior quality.'}
    $qualityCost='NO_QUALITY_IMPROVEMENT_AT_ADDITIONAL_COST'
    if($FinalQualityDisposition -eq 'IMPROVED' -and ([int]$metrics.WholeRoutePromptTokensAssisted+[int]$metrics.WholeRouteCompletionTokensAssisted -gt [int]$metrics.WholeRoutePromptTokensDirect+[int]$metrics.WholeRouteCompletionTokensDirect)){$qualityCost='QUALITY_IMPROVEMENT_AT_ADDITIONAL_COST_NOT_EFFICIENCY'}
    $review=[pscustomobject]@{
        SchemaVersion=1;ComparisonRunId=$ComparisonRunId;ReviewedAt=(Get-Date).ToString('o');Reviewer='Local operator'
        FinalQualityDisposition=$FinalQualityDisposition;QualityCostDisposition=$qualityCost
        HardObligationCoverage=[pscustomobject]@{Required=7;Retained=$HardObligationCoverage}
        SourceIdCoverage=[pscustomobject]@{Required=12;Retained=$SourceIdCoverage};UncertaintyRetention=$UncertaintyRetention
        HelperWorkCorrectness=$HelperWorkCorrectness;DownstreamReDerivationRequired=$DownstreamReDerivationRequired
        DownstreamHelperWorkRepeated=$DownstreamHelperWorkRepeated
        RepairVerificationPromptTokens=$RepairVerificationPromptTokens;RepairVerificationCompletionTokens=$RepairVerificationCompletionTokens
        RepairAndVerificationTokens=$RepairVerificationPromptTokens+$RepairVerificationCompletionTokens
        ContextReliefDisposition=$ContextReliefDisposition;WorkloadReliefDisposition=$WorkloadReliefDisposition;Rationale=$Rationale
        WholeRoutePromptTokensDirect=$metrics.WholeRoutePromptTokensDirect
        WholeRoutePromptTokensAssisted=([int]$metrics.WholeRoutePromptTokensAssisted+$RepairVerificationPromptTokens)
        WholeRouteCompletionTokensDirect=$metrics.WholeRouteCompletionTokensDirect
        WholeRouteCompletionTokensAssisted=([int]$metrics.WholeRouteCompletionTokensAssisted+$RepairVerificationCompletionTokens)
    }
    $reviewPath=Join-Path $script:ECReviewRoot ($ComparisonRunId+'.component-economy-review.'+(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'.json')
    Write-ECJson -Object $review -Path $reviewPath -NoOverwrite
    $reviews|Add-Member -NotePropertyName BM_DISTILL_OUTCOME -NotePropertyValue ([pscustomobject]@{ComparisonRunId=$ComparisonRunId;ReviewPath=$reviewPath;FinalQualityDisposition=$FinalQualityDisposition;ContextReliefDisposition=$ContextReliefDisposition;WorkloadReliefDisposition=$WorkloadReliefDisposition;ReviewedAt=$review.ReviewedAt}) -Force
    Save-ECCampaignState -State $state
}

function Test-ECKestrelDirectDefinition {
    param($Definition,$ControlDefinition)
    $errors=New-Object System.Collections.ArrayList
    if([string]$Definition.Id -ne 'Pilot_Kestrel_GemmaDirect_v0170'){[void]$errors.Add('PipelineIdMismatch')}
    if($Definition.BenchmarkOnly -ne $true){[void]$errors.Add('BenchmarkOnlyRequired')}
    if([string]$Definition.ModelBinding -ne 'StageSpecificKoboldCppModels'){[void]$errors.Add('StageSpecificModelBindingRequired')}
    if([string]$Definition.DefaultInputFile -ne [string]$ControlDefinition.DefaultInputFile){[void]$errors.Add('SourceInputMismatch')}
    if((ConvertTo-Json -InputObject $Definition.ReferenceFiles -Depth 20 -Compress) -ne (ConvertTo-Json -InputObject $ControlDefinition.ReferenceFiles -Depth 20 -Compress)){[void]$errors.Add('AuthoritativeReferencesMismatch')}
    if([string]$Definition.CalculationPlanPath -ne [string]$ControlDefinition.CalculationPlanPath){[void]$errors.Add('CalculationPlanMismatch')}
    if(@($Definition.Stages).Count -ne 1){[void]$errors.Add('SingleStageRequired')}
    if(@($ControlDefinition.Stages).Count -lt 1){[void]$errors.Add('ControlFinalStageUnavailable');return [pscustomobject]@{Passed=$false;Errors=@($errors.ToArray())}}
    $controlFinal=@($ControlDefinition.Stages|Where-Object {$_.Id -eq [string]$ControlDefinition.FinalOutputStageId})|Select-Object -First 1
    $stage=@($Definition.Stages|Select-Object -First 1)[0]
    if([string]$Definition.FinalOutputStageId -ne [string]$stage.Id){[void]$errors.Add('FinalStageIdentityMismatch')}
    if([string]$stage.ModelProfileId -ne 'Gemma-4-26B-A4B'){[void]$errors.Add('GemmaProfileMismatch')}
    if([string]$stage.GenerationPreset -ne 'Creative-Exploratory' -or [string]$stage.GenerationPreset -ne [string]$controlFinal.GenerationPreset){[void]$errors.Add('GenerationPresetMismatch')}
    if([int]$stage.MaxTokens -ne 1500 -or [int]$stage.MaxTokens -ne [int]$controlFinal.MaxTokens){[void]$errors.Add('RequestedOutputMismatch')}
    if([int]$stage.MinimumOutputTokens -ne 800 -or [int]$stage.MinimumOutputTokens -ne [int]$controlFinal.MinimumOutputTokens){[void]$errors.Add('MinimumOutputMismatch')}
    if([string]$stage.OutputContract -cne [string]$controlFinal.OutputContract){[void]$errors.Add('FinalOutputContractMismatch')}
    if((ConvertTo-Json -InputObject $stage.OutputValidation -Depth 20 -Compress) -cne (ConvertTo-Json -InputObject $controlFinal.OutputValidation -Depth 20 -Compress)){[void]$errors.Add('FinalOutputValidationMismatch')}
    if([int]$Definition.ContextManager.RuntimeContextTokens -ne 4096){[void]$errors.Add('Exact4096ContextRequired')}
    if([int]$Definition.ContextManager.SafetyMarginTokens -ne 256 -or [int]$Definition.ContextManager.MinimumOutputTokens -ne 800 -or $Definition.ContextManager.NoOutputBudgetReduction -ne $true){[void]$errors.Add('StrictOutputBudgetPolicyMismatch')}
    if([string]$Definition.ContextManager.Mode -ne 'ExactTokenizerPreflight' -or $Definition.ContextManager.ExactTokenizerPreflight -ne $true){[void]$errors.Add('ExactTokenizerPreflightRequired')}
    $template=[string]$stage.UserPromptTemplate
    foreach($required in @('{{input}}','{{reference:kestrel_audit_facts}}','{{verified_calculations}}')){
        if(-not $template.Contains($required)){[void]$errors.Add(('Required source/calculation placeholder missing: '+$required))}
    }
    if($template -match '\{\{stage:|\{\{stage_validation:|\{\{previous_output\}\}'){[void]$errors.Add('PriorModelHandoffForbidden')}
    if([string]$Definition.BenchmarkLogging.DatasetName -ne 'Kestrel_Direct_Single_Gemma_v0170'){[void]$errors.Add('IndependentBenchmarkDatasetRequired')}
    return [pscustomobject]@{Passed=([bool]($errors.Count -eq 0));Errors=@($errors.ToArray())}
}
function Get-ECKestrelDirectReadiness {
    $definitionPath=Join-Path $script:ECWorkspace 'Config\Pipelines\Pilot_Kestrel_GemmaDirect_v0170.json'
    $controlPath=Join-Path $script:ECWorkspace 'Config\Pipelines\Pilot_Kestrel_GemmaControl_v0160.json'
    if(-not(Test-Path -LiteralPath $definitionPath -PathType Leaf)){throw 'Direct Gemma pipeline definition is missing.'}
    if(-not(Test-Path -LiteralPath $controlPath -PathType Leaf)){throw 'Matched Gemma control definition is missing.'}
    $definition=Get-Content -LiteralPath $definitionPath -Raw -Encoding UTF8|ConvertFrom-Json
    $control=Get-Content -LiteralPath $controlPath -Raw -Encoding UTF8|ConvertFrom-Json
    $contract=Test-ECKestrelDirectDefinition -Definition $definition -ControlDefinition $control
    if(-not $contract.Passed){throw ('Direct Gemma pipeline contract mismatch: '+(@($contract.Errors)-join ', '))}
    $inputPath=Join-Path $script:ECWorkspace ([string]$definition.DefaultInputFile)
    $factsPath=Join-Path $script:ECWorkspace ([string]$definition.ReferenceFiles.kestrel_audit_facts)
    $planPath=Join-Path $script:ECWorkspace ([string]$definition.CalculationPlanPath)
    foreach($required in @($inputPath,$factsPath,$planPath)){
        if(-not(Test-Path -LiteralPath $required -PathType Leaf)){throw ('Required original Kestrel input/facts/calculation-plan file is missing: '+$required)}
    }
    $null=Get-Content -LiteralPath $planPath -Raw -Encoding UTF8|ConvertFrom-Json
    return [pscustomobject]@{
        Definition=$definition;DefinitionPath=$definitionPath;DefinitionSHA256=(Get-ECSha256 -Path $definitionPath)
        InputPath=$inputPath;InputSHA256=(Get-ECSha256 -Path $inputPath)
        FactsPath=$factsPath;FactsSHA256=(Get-ECSha256 -Path $factsPath)
        CalculationPlanPath=$planPath;CalculationPlanSHA256=(Get-ECSha256 -Path $planPath)
        ContextTokens=4096;RequestedMaxTokens=1500;MinimumOutputTokens=800;SafetyMarginTokens=256
    }
}
function Release-ECKestrelDirectGemma {
    param([Parameter(Mandatory=$true)][string]$Rationale)
    if([string]::IsNullOrWhiteSpace($Rationale)){throw 'A written human release rationale is required.'}
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.ComponentId -eq 'KESTREL-DIRECT-GEMMA-001' -and $_.Phase -eq 'KESTREL_DIRECT_GEMMA'})
    if($jobs.Count -ne 1){throw 'Expected exactly one held direct Gemma Kestrel job.'}
    $job=$jobs[0]
    $generationCount=[int](Get-ECProperty -Object $job -Name 'GenerationCount' -Default 0)
    $mayHaveStarted=[bool](Get-ECProperty -Object $job -Name 'GenerationMayHaveStarted' -Default $false)
    if([string]$job.Status -notin @('HeldForReview','HeldNoSafeContext') -or $generationCount -gt 0 -or $mayHaveStarted){throw 'The comparator is one-shot and cannot be re-released after generation may have started.'}
    try{$ready=Get-ECKestrelDirectReadiness}catch{
        $job.Status='HeldForReview';$job.HoldReason='Required Kestrel source/facts/calculation-plan readiness remains blocked: '+$_.Exception.Message
        Save-ECCampaignState -State $state
        throw
    }
    $job.PipelineDefinitionSHA256=$ready.DefinitionSHA256;$job.SourceSHA256=$ready.InputSHA256
    $job.FactsSHA256=$ready.FactsSHA256;$job.CalculationPlanSHA256=$ready.CalculationPlanSHA256
    $job.ContextTokens=4096;$job.RequestedMaxTokens=1500;$job.MinimumOutputTokens=800;$job.SafetyMarginTokens=256
    $job.ReleaseRationale=$Rationale;$job.ReleasedAt=(Get-Date).ToString('o')
    $job.Status='Queued';$job.HoldReason='One direct Gemma run explicitly released. Strict 4096/1500/800/256 tokenizer gate; no auto-fallback or repeat.'
    Save-ECCampaignState -State $state
}
function Invoke-ECKestrelDirectGemma {
    Assert-ECNoQwenRuntime
    $state=Get-ECState
    $jobs=@($state.Jobs|Where-Object {$_.ComponentId -eq 'KESTREL-DIRECT-GEMMA-001' -and $_.Phase -eq 'KESTREL_DIRECT_GEMMA'})
    if($jobs.Count -ne 1){throw 'Expected exactly one direct Gemma Kestrel job.'}
    $job=$jobs[0]
    if([string]$job.Status -ne 'Queued' -or [int](Get-ECProperty -Object $job -Name 'GenerationCount' -Default 0) -gt 0 -or [bool](Get-ECProperty -Object $job -Name 'GenerationMayHaveStarted' -Default $false)){throw 'Direct Gemma comparator is not released or has consumed its single permitted generation.'}
    $ready=Get-ECKestrelDirectReadiness
    foreach($check in @(
        [pscustomobject]@{Recorded=[string]$job.PipelineDefinitionSHA256;Current=[string]$ready.DefinitionSHA256;Name='pipeline definition'},
        [pscustomobject]@{Recorded=[string]$job.SourceSHA256;Current=[string]$ready.InputSHA256;Name='original source'},
        [pscustomobject]@{Recorded=[string]$job.FactsSHA256;Current=[string]$ready.FactsSHA256;Name='authoritative facts'},
        [pscustomobject]@{Recorded=[string]$job.CalculationPlanSHA256;Current=[string]$ready.CalculationPlanSHA256;Name='calculation plan'}
    )){
        if($check.Recorded -ne $check.Current){throw ('Kestrel '+$check.Name+' changed after release; no generation dispatched.')}
    }
    $runnerPath=Join-Path $script:ECWorkspace 'Launcher\Modules\PipelineRunner\run.ps1'
    if(-not(Test-Path -LiteralPath $runnerPath -PathType Leaf)){throw 'PipelineRunner module is missing.'}
    $ceiling=$null
    if(Test-Path -LiteralPath $script:ECCeilingPath -PathType Leaf){
        $ceiling=Start-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace -MaximumPerformancePercent ([int]$script:ECManifest.ExecutionPolicy.ProcessorMaximumPerformanceCeilingPercent)
    }
    $job.Status='Running';$job.Attempts=[int]$job.Attempts+1;$job.StartedAt=(Get-Date).ToString('o');Save-ECCampaignState -State $state
    try{
        $returned=@(& $runnerPath -WorkspaceRoot $script:ECWorkspace -ModuleRoot (Split-Path -Parent $runnerPath) -RunPipelineId ([string]$ready.Definition.Id) -RunBenchmarkCampaignId ([string]$script:ECManifest.KestrelDirectComparator.CampaignId) -RunBenchmarkConditionRole 'DirectGemma' -RunBenchmarkCampaignJobId ([string]$job.JobId) -RunBenchmarkReplicationIndex 1 -RunNonInteractiveBenchmark)
        $summary=@($returned|Where-Object {$null -ne $_ -and $null -ne $_.PSObject.Properties['RunJsonPath']}|Select-Object -Last 1)
        if($summary.Count -ne 1 -or -not(Test-Path -LiteralPath ([string]$summary[0].RunJsonPath) -PathType Leaf)){throw 'PipelineRunner returned no durable run archive.'}
        $runPath=[string]$summary[0].RunJsonPath
        $record=Get-Content -LiteralPath $runPath -Raw -Encoding UTF8|ConvertFrom-Json
        $stage=@($record.Stages|Where-Object {$_.Id -eq [string]$ready.Definition.FinalOutputStageId})|Select-Object -First 1
        if($null -eq $stage){throw 'Run archive does not contain its final Gemma stage.'}
        $valid=(
            [string]$record.Status -eq 'Completed' -and
            [string]$record.FinalOutputStageId -eq [string]$ready.Definition.FinalOutputStageId -and
            [string]$record.OutputValidationStatus -eq 'PASS' -and
            [string]$stage.Status -eq 'Completed' -and
            [string]$stage.FinishReason -eq 'stop' -and
            [int]$stage.RequestedMaxTokens -eq 1500 -and
            [int]$stage.AppliedMaxTokens -eq 1500 -and
            [int]$stage.ContextLimitTokens -eq 4096 -and
            [int]$stage.SafetyMarginTokens -eq 256 -and
            [int]$stage.MinimumOutputTokens -eq 800
        )
        $job.RunId=[string]$record.RunId;$job.EvidencePath=$runPath;$job.CompletedAt=(Get-Date).ToString('o')
        $job.PromptTokens=$stage.PromptTokens;$job.AppliedMaxTokens=$stage.AppliedMaxTokens
        $job.FinishReason=[string]$stage.FinishReason;$job.OutputValidationStatus=[string]$record.OutputValidationStatus
        $job.GenerationCount=1;$job.GenerationMayHaveStarted=$true
        $job.Status=if($valid){'Completed'}else{'CompletedWithWarnings'}
        if(-not $valid){$job.LastError='Run archived but strict context/output/finish/validation checks did not all pass. No repeat is authorized.'}
        $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{
            Attempt=$job.Attempts;RunId=$job.RunId;EvidencePath=$job.EvidencePath;Status=$job.Status
            PromptTokens=$job.PromptTokens;RequestedMaxTokens=$stage.RequestedMaxTokens;AppliedMaxTokens=$job.AppliedMaxTokens
            ContextTokens=$stage.ContextLimitTokens;SafetyMarginTokens=$stage.SafetyMarginTokens
            MinimumOutputTokens=$stage.MinimumOutputTokens;FinishReason=$job.FinishReason
            OutputValidationStatus=$job.OutputValidationStatus;CompletedAt=$job.CompletedAt;Error=$job.LastError
        })
        Save-ECCampaignState -State $state
    }catch{
        $message=$_.Exception.Message;$job.LastError=$message;$job.CompletedAt=(Get-Date).ToString('o')
        if($message -match '(?i)Strict benchmark budget rejected before dispatch|AppliedContextMismatch|No generation request was sent|Context preflight refused stage'){
            $job.Status='HeldNoSafeContext';$job.GenerationMayHaveStarted=$false
        }else{
            $job.Status='HeldForRepair';$job.GenerationMayHaveStarted=$true
        }
        if($job.GenerationMayHaveStarted){$job.GenerationCount=1}
        $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{Attempt=$job.Attempts;Status=$job.Status;Error=$message;CompletedAt=$job.CompletedAt;GenerationMayHaveStarted=$job.GenerationMayHaveStarted})
        Save-ECCampaignState -State $state
        throw
    }finally{
        if($null -ne $ceiling){
            $restore=Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $script:ECWorkspace
            Write-Host ('Direct Gemma temporary processor ceiling restore: '+$restore.Status+' | '+$restore.Message) -ForegroundColor Green
        }
    }
}

function Invoke-ECQwenPilot36 {Invoke-ECQwenPhase -Phase 'QWEN_PILOT_Q36'}
function Invoke-ECQwenPilot4 {Invoke-ECQwenPhase -Phase 'QWEN_PILOT_Q4'}
function Invoke-ECQwenFull36 {Invoke-ECQwenPhase -Phase 'QWEN_FULL_Q36'}
function Invoke-ECQwenFull4 {Invoke-ECQwenPhase -Phase 'QWEN_FULL_Q4'}

# Qwen3.6 / RustingStrata 1.8.9 semantic-pilot helpers.

function ConvertTo-ECQwenRequestParameters {
    param($Parameters)
    $serialized=[ordered]@{}
    $thinkingFound=$false
    $thinkingEnabled=$false
    foreach($property in $Parameters.PSObject.Properties){
        switch -CaseSensitive ([string]$property.Name) {
            'temperature' {$serialized.temperature=$property.Value}
            'top_p' {$serialized.top_p=$property.Value}
            'top_k' {$serialized.top_k=$property.Value}
            'min_p' {$serialized.min_p=$property.Value}
            'presence_penalty' {$serialized.presence_penalty=$property.Value}
            'repetition_penalty' {$serialized.repeat_penalty=$property.Value}
            'enable_thinking' {
                if($property.Value -isnot [bool]){throw 'Qwen request serializer requires enable_thinking to be a Boolean.'}
                $thinkingFound=$true
                $thinkingEnabled=[bool]$property.Value
            }
            default {throw ('Unsupported canonical Qwen preset field; refusing silent request-field serialization: '+$property.Name)}
        }
    }
    if(-not $thinkingFound -or -not $thinkingEnabled){throw 'Qwen3.6 semantic pilot requires explicit enable_thinking=true.'}
    $serialized.chat_template_kwargs=[ordered]@{enable_thinking=$true}
    return [pscustomobject]$serialized
}

function Get-ECQwen36HumanReviewEvidence {
    param($Job)
    if([string]$Job.ReviewStatus -cne 'APPROVE' -or [string]::IsNullOrWhiteSpace([string]$Job.ReviewPath) -or -not(Test-Path -LiteralPath ([string]$Job.ReviewPath) -PathType Leaf)){
        return [pscustomobject]@{Passed=$false;Review=$null;Reason='Individual APPROVE decision or review evidence file is missing.'}
    }
    try{$review=Get-Content -LiteralPath ([string]$Job.ReviewPath) -Raw -Encoding UTF8|ConvertFrom-Json}
    catch{return [pscustomobject]@{Passed=$false;Review=$null;Reason='Individual human-review evidence could not be read.'}}
    $passed=([string]$review.RunId -ceq [string]$Job.RunId -and [string]$review.Decision -ceq 'APPROVE')
    return [pscustomobject]@{Passed=[bool]$passed;Review=$review;Reason=$(if($passed){''}else{'Review evidence RunId or Decision does not match the pilot record.'})}
}

function Get-ECQwen36PilotReleaseDefinition {
    param([string]$ReleaseUnit,$Model,$PilotDefinition)
    $baselineMatch=[regex]::Match($ReleaseUnit,'^BASELINE:(BM-[A-Z]+-[0-9]{3})$')
    if($baselineMatch.Success){
        $sceneId=$baselineMatch.Groups[1].Value
        if(@($PilotDefinition.BaselineScenes|Where-Object {$_ -ceq $sceneId}).Count -ne 1){throw ('Unknown Qwen3.6 baseline scene release unit: '+$ReleaseUnit)}
        return [pscustomobject]@{
            ReleaseUnit=$ReleaseUnit;UnitType='BaselineScene';SceneId=$sceneId
            PresetId=[string]$Model.BaselinePreset.Id;Parameters=$Model.BaselinePreset.Parameters
            PilotLaneType='PilotBaseline';PresetIndex=-1
        }
    }
    $presetIndex=-1
    switch -CaseSensitive ($ReleaseUnit) {
        'PRESET-A' {$presetIndex=0}
        'PRESET-B' {$presetIndex=1}
        'PRESET-C' {$presetIndex=2}
        default {throw ('Unknown Qwen3.6 release unit: '+$ReleaseUnit)}
    }
    if($presetIndex -ge @($Model.CompoundPresets).Count){throw ('Qwen3.6 compound preset index is not present: '+$ReleaseUnit)}
    $probe=@($PilotDefinition.CompoundProbes|Where-Object {[int]$_.PresetIndex -eq $presetIndex})|Select-Object -First 1
    if($null -eq $probe){throw ('Qwen3.6 pilot manifest lacks the matching compound probe: '+$ReleaseUnit)}
    $condition=$Model.CompoundPresets[$presetIndex]
    if([string]$condition.ProbeScene -cne [string]$probe.SceneId){throw ('Qwen3.6 manifest preset/scene mismatch: '+$ReleaseUnit)}
    return [pscustomobject]@{
        ReleaseUnit=$ReleaseUnit;UnitType='CompoundFamily';SceneId=[string]$probe.SceneId
        PresetId=[string]$condition.Id;Parameters=$condition.Parameters
        PilotLaneType='PilotCompoundProbe';PresetIndex=$presetIndex
    }
}

function Test-ECQwen36SmokeStateLink {
    param($StoppedState,$SmokeRecord)
    $errors=New-Object System.Collections.ArrayList
    $smokeRunId=[string](Get-ECProperty -Object $SmokeRecord -Name 'RunId' -Default '')
    $expectedRunId=[string](Get-ECProperty -Object $StoppedState -Name 'RunId' -Default '')
    $reused=(Get-ECProperty -Object $StoppedState -Name 'SmokeEvidenceReused' -Default $false) -eq $true
    if($reused){
        $expectedRunId=[string](Get-ECProperty -Object $StoppedState -Name 'SmokeEvidenceRunId' -Default '')
        if([string]::IsNullOrWhiteSpace($expectedRunId)){[void]$errors.Add('ReusedSmokeEvidenceRunIdMissing')}
    }
    if([string]::IsNullOrWhiteSpace($smokeRunId) -or [string]::IsNullOrWhiteSpace($expectedRunId) -or $smokeRunId -cne $expectedRunId){
        [void]$errors.Add('SmokeRunIdDoesNotMatchStoppedStateReference')
    }
    $smokePath=[string](Get-ECProperty -Object $StoppedState -Name 'SmokeRecordPath' -Default '')
    $expectedLeaf=$smokeRunId+'.api-smoke.json'
    if([string]::IsNullOrWhiteSpace($smokePath) -or [System.IO.Path]::GetFileName($smokePath) -cne $expectedLeaf){
        [void]$errors.Add('SmokeRecordPathDoesNotMatchSmokeRunId')
    }
    return [pscustomobject]@{Passed=($errors.Count -eq 0);Errors=@($errors.ToArray());ExpectedRunId=$expectedRunId;SmokeRunId=$smokeRunId}
}

function Get-ECQwen36PriorTechnicalEvidence {
    param($Gate,[string]$WorkspaceRoot)
    $acceptedRunId=Get-Qwen36AcceptedTechnicalSmokeRunId
    $smokePath=Resolve-Qwen36AcceptedSmokeRecordPath -WorkspaceRoot $WorkspaceRoot -RunId $acceptedRunId
    $smoke=Test-Qwen36QualifiedSmokeRecord -SmokeRecordPath $smokePath -Gate $Gate -ExpectedApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -WaiveHistoricalEnvironmentMatch
    if(-not $smoke.Passed){throw ('SharedRuntimeIdentityFailure: accepted smoke JSON failed content/repetition/model/runtime hash/API checks: '+(@($smoke.Errors)-join '; ')+'. No inference was sent.')}
    if([string]$smoke.Record.RunId -cne $acceptedRunId){throw 'SharedRuntimeIdentityFailure: accepted smoke RunId mismatch. No inference was sent.'}
    return [pscustomobject]@{SmokeRecord=$smoke.Record;SmokeRecordPath=$smokePath;SmokeEvidenceReused=$true;SmokeEvidenceRunId=$acceptedRunId;HistoricalEnvironmentComparisonWaived=$true;CurrentSystem=$smoke.CurrentSystem}
}

function Get-ECQwen36StoppedRuntimeEvidence {
    param($Model)
    $runtime=Get-ECQwenRuntimeInfo -ModelId ([string]$Model.ModelId)
    $stateDirectory=Split-Path -Parent ([string]$runtime.StatePath)
    $stateLeaf=Split-Path -Leaf ([string]$runtime.StatePath)
    $pattern=$stateLeaf+'.stopped-*.json'
    $archives=@(Get-ChildItem -LiteralPath $stateDirectory -Filter $pattern -File -ErrorAction SilentlyContinue|Sort-Object LastWriteTimeUtc -Descending)
    if($archives.Count -eq 0){throw 'SharedRuntimeIdentityFailure: no archived RustingStrata 1.8.9 stopped-state record exists; do not release any Qwen3.6 lane.'}
    $reasons=New-Object System.Collections.ArrayList
    foreach($archive in $archives){
        try{$stoppedState=Get-Content -LiteralPath $archive.FullName -Raw -Encoding UTF8|ConvertFrom-Json}
        catch{[void]$reasons.Add(($archive.Name+': invalid stopped-state JSON'));continue}
        $owner=Get-Qwen36Ownership -State $stoppedState
        $check=Test-ECQwen36StoppedRuntimeRecord -Gate $runtime.Gate -StoppedState $stoppedState -OwnerStatus $owner
        if(-not $check.Passed){[void]$reasons.Add(($archive.Name+': '+(@($check.Errors)-join ',')));continue}
        $smokePath=[string]$stoppedState.SmokeRecordPath
        if(-not(Test-Path -LiteralPath $smokePath -PathType Leaf)){[void]$reasons.Add(($archive.Name+': smoke JSON missing'));continue}
        try{$smoke=Get-Content -LiteralPath $smokePath -Raw -Encoding UTF8|ConvertFrom-Json}
        catch{[void]$reasons.Add(($archive.Name+': smoke JSON unreadable'));continue}
        $smokeErrors=New-Object System.Collections.ArrayList
        if([string]$smoke.SmokeStatus -cne 'Passed' -or [int]$smoke.RepetitionCount -ne 3){[void]$smokeErrors.Add('SmokeRecordNotPassedThreeTimes')}
        if([string]$smoke.ModelId -cne [string]$runtime.ModelId -or [string]$smoke.ModelSha256 -cne [string]$runtime.ModelSHA256){[void]$smokeErrors.Add('SmokeModelIdentityMismatch')}
        if([string]$smoke.RuntimeId -cne [string]$runtime.RuntimeId -or [string]$smoke.RuntimeSha256 -cne [string]$runtime.RuntimeSHA256){[void]$smokeErrors.Add('SmokeRuntimeIdentityMismatch')}
        if([string]$smoke.ApiModelId -cne [string]$runtime.ModelApiName){[void]$smokeErrors.Add('SmokeApiModelIdMismatch')}
        $reps=@(Get-ECProperty -Object $smoke -Name 'Repetitions' -Default @())
        if($reps.Count -ne 3){[void]$smokeErrors.Add('SmokeRepetitionCountMismatch')}
        foreach($rep in $reps){
            if((Get-ECProperty -Object $rep -Name 'Passed' -Default $false) -ne $true -or [string](Get-ECProperty -Object $rep -Name 'FinishReason' -Default '') -cne 'stop' -or [string](Get-ECProperty -Object $rep -Name 'VisibleContent' -Default '') -cne 'QWEN36_RUNTIME_OK'){
                [void]$smokeErrors.Add(('SmokeRepetitionInvalid: '+[string](Get-ECProperty -Object $rep -Name 'Repetition' -Default '?')))
            }
        }
        if($smokeErrors.Count -gt 0){[void]$reasons.Add(($archive.Name+': '+(@($smokeErrors.ToArray()) -join ',')));continue}
        $smokeLink=Test-ECQwen36SmokeStateLink -StoppedState $stoppedState -SmokeRecord $smoke
        if(-not $smokeLink.Passed){[void]$reasons.Add(($archive.Name+': smoke/stopped-state link invalid: '+(@($smokeLink.Errors)-join ',')));continue}
        $currentSystem=Get-Qwen36SystemSnapshot
        $recordedSystem=Get-ECProperty -Object $stoppedState -Name 'System' -Default $null
        $environmentMismatch=$false
        foreach($field in @('ComputerName','OsCaption','OsVersion','GpuNames','GpuDriverVersions','Is64BitOperatingSystem','Is64BitPowerShellProcess','PowerShellVersion')){
            if($null -eq (Get-ECProperty -Object $recordedSystem -Name $field -Default $null) -or (ConvertTo-ECJson -Object (Get-ECProperty -Object $currentSystem -Name $field -Default $null)) -cne (ConvertTo-ECJson -Object (Get-ECProperty -Object $recordedSystem -Name $field -Default $null))){
                [void]$reasons.Add(($archive.Name+': current target environment differs from saved lifecycle snapshot field '+$field));$environmentMismatch=$true;break
            }
        }
        if($environmentMismatch){continue}
        return [pscustomobject]@{Runtime=$runtime;Gate=$runtime.Gate;State=$stoppedState;StatePath=$archive.FullName;OwnerStatus=$owner;SmokeRecord=$smoke;SmokeRecordPath=$smokePath;System=$currentSystem}
    }
    throw ('SharedRuntimeIdentityFailure: no stopped-state/smoke record matched the current pinned target. '+(@($reasons.ToArray()) -join '; '))
}

function Get-ECQwenCanonicalMessages {
    param($Scene)
    return @(
        [pscustomobject]@{role='system';content=[string]$Scene.SystemPrompt},
        [pscustomobject]@{role='user';content=[string]$Scene.UserPrompt}
    )
}

function Get-ECQwenOrderedPilotJobs {
    param($Jobs,$Model,$PilotDefinition)
    $ordered=New-Object System.Collections.ArrayList
    foreach($sceneId in @($PilotDefinition.BaselineScenes)){
        $presetId=[string]$Model.BaselinePreset.Id
        $job=@($Jobs|Where-Object {$_.SceneId -eq $sceneId -and $_.PresetId -eq $presetId -and $_.LaneType -eq 'PilotBaseline'})|Select-Object -First 1
        if($null -ne $job){[void]$ordered.Add($job)}
    }
    foreach($probe in @($PilotDefinition.CompoundProbes|Sort-Object PresetIndex)){
        $preset=@($Model.CompoundPresets|Where-Object {$_.ProbeScene -eq $probe.SceneId}|Select-Object -First 10)
        $condition=$null
        if([int]$probe.PresetIndex -ge 0 -and [int]$probe.PresetIndex -lt @($Model.CompoundPresets).Count){$condition=$Model.CompoundPresets[[int]$probe.PresetIndex]}
        if($null -eq $condition){throw ('Pilot compound preset index is invalid: '+$probe.PresetIndex)}
        $job=@($Jobs|Where-Object {$_.SceneId -eq $probe.SceneId -and $_.PresetId -eq [string]$condition.Id -and $_.LaneType -eq 'PilotCompoundProbe'})|Select-Object -First 1
        if($null -ne $job){[void]$ordered.Add($job)}
    }
    if($ordered.Count -ne [int]$PilotDefinition.RequestsPerModel){throw ('Qwen pilot manifest does not resolve to exactly '+$PilotDefinition.RequestsPerModel+' ordered jobs. Found '+$ordered.Count+'.')}
    return $ordered.ToArray()
}

function Get-ECQwenPromptInputFingerprint {
    param($Scene)
    $contract=[ordered]@{
        Messages=@(
            [ordered]@{role='system';content=[string]$Scene.SystemPrompt},
            [ordered]@{role='user';content=[string]$Scene.UserPrompt}
        )
        # RustingStrata 1.8.9 defaults to preserving earlier assistant think blocks.
        # The seven pilot requests have no assistant history, so this default does not alter their current inputs.
        Thinking=[ordered]@{type='enabled';preserve_thinking=$true;reasoning_effort='server-default'}
    }
    return (Get-ECHashText -Text (ConvertTo-ECJson -Object $contract))
}

function Get-ECQwenRenderContractFingerprint {
    param([string]$TemplateIdentitySHA256,[string]$PromptInputFingerprintSHA256)
    $contract=[ordered]@{
        TemplateIdentitySHA256=$TemplateIdentitySHA256
        PromptInputFingerprintSHA256=$PromptInputFingerprintSHA256
    }
    return (Get-ECHashText -Text (ConvertTo-ECJson -Object $contract))
}

function Get-ECQwenTemplateIdentity {
    param(
        [string]$RuntimeId,[string]$RuntimeSHA256,[string]$ModelSHA256,[string]$ApiModelId,
        $RuntimeBuildInfo,[string[]]$ServerArguments,$RuntimeEnvironment,
        [string]$RendererMode,[bool]$JinjaEnabled,[string]$ChatTemplateOverride,
        [int]$ContextTokens
    )
    $descriptor=[ordered]@{
        RuntimeId=$RuntimeId
        RuntimeSHA256=$RuntimeSHA256
        ModelSHA256=$ModelSHA256
        ApiModelId=$ApiModelId
        RuntimeBuildInfo=$RuntimeBuildInfo
        ServerArguments=@($ServerArguments)
        RuntimeEnvironment=$RuntimeEnvironment
        RendererMode=$RendererMode
        JinjaEnabled=$JinjaEnabled
        ChatTemplateOverride=$ChatTemplateOverride
        ContextTokens=$ContextTokens
        ThinkingMode='Enabled'
        ReasoningEffort='ServerDefault'
        PreserveThinking=$true
    }
    return (Get-ECHashText -Text (ConvertTo-ECJson -Object $descriptor))
}

function New-ECQwen36PilotReleaseCells {
    param($Model,$ReleaseDefinition,$PilotDefinition)
    $selectedScenes=@()
    if($ReleaseDefinition.UnitType -eq 'BaselineScene'){
        $selectedScenes=@($script:ECManifest.QwenScenes|Where-Object {$_.BenchmarkId -ceq $ReleaseDefinition.SceneId})
        if($selectedScenes.Count -ne 1){throw ('Qwen3.6 baseline scene is not uniquely registered: '+$ReleaseDefinition.SceneId)}
    }else{$selectedScenes=@($script:ECManifest.QwenScenes)}
    $cells=New-Object System.Collections.ArrayList
    foreach($scene in $selectedScenes){
        for($rep=1;$rep -le 3;$rep++){
            [void]$cells.Add([pscustomobject]@{
                ReleaseUnit=$ReleaseDefinition.ReleaseUnit
                UnitType=$ReleaseDefinition.UnitType
                SceneId=[string]$scene.BenchmarkId
                PresetId=[string]$ReleaseDefinition.PresetId
                Parameters=$ReleaseDefinition.Parameters
                Repetition=$rep
                ReuseCandidate=($ReleaseDefinition.UnitType -eq 'BaselineScene' -and $rep -eq 1)
            })
        }
    }
    return $cells.ToArray()
}

function New-ECQwenCompletionRequest {
    param([string]$ApiModelId,$Scene,$PresetParameters)
    $messages=Get-ECQwenCanonicalMessages -Scene $Scene
    $serialized=ConvertTo-ECQwenRequestParameters -Parameters $PresetParameters
    $body=[ordered]@{
        model=$ApiModelId
        messages=@(
            [ordered]@{role='system';content=[string]$Scene.SystemPrompt},
            [ordered]@{role='user';content=[string]$Scene.UserPrompt}
        )
        max_tokens=[int]$Scene.MaxTokens
        stream=$false
    }
    foreach($property in $serialized.PSObject.Properties){$body[$property.Name]=$property.Value}
    return [pscustomobject]@{
        Body=$body
        SerializedParameters=$serialized
        RequestJson=(ConvertTo-ECJson -Object $body)
        CanonicalMessages=$messages
        PromptInputFingerprintSHA256=(Get-ECQwenPromptInputFingerprint -Scene $Scene)
    }
}

function New-ECQwenMessagesCountRequest {
    param([string]$ApiModelId,$Scene)
    $messages=Get-ECQwenCanonicalMessages -Scene $Scene
    $body=[ordered]@{
        model=$ApiModelId
        system=[string]$Scene.SystemPrompt
        messages=@([ordered]@{role='user';content=[string]$Scene.UserPrompt})
        max_tokens=[int]$Scene.MaxTokens
        thinking=[ordered]@{type='enabled'}
    }
    return [pscustomobject]@{
        Body=$body
        RequestJson=(ConvertTo-ECJson -Object $body)
        CanonicalMessages=$messages
        PromptInputFingerprintSHA256=(Get-ECQwenPromptInputFingerprint -Scene $Scene)
    }
}

function Release-ECQwen36PilotUnit {
    param([string]$ReleaseUnit)
    $state=Get-ECState
    $model=Get-ECQwenDefinition -ModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL'
    $readiness=Test-ECQwen36PilotReleaseUnitReadiness -State $state -Model $model -PilotDefinition $script:ECManifest.QwenPilot -ReleaseUnit $ReleaseUnit
    if(-not $readiness.Ready){throw ('Qwen3.6 release unit '+$ReleaseUnit+' remains held: '+(@($readiness.Errors)-join '; '))}
    $releaseDefinition=$readiness.Definition
    $sceneInfo=Get-ECScene -SceneId ([string]$releaseDefinition.SceneId)
    $stoppedRuntimeEvidence=Get-ECQwen36StoppedRuntimeEvidence -Model $model
    $pilotContract=Test-ECQwen36PilotEvidenceContract -Model $model -ReleaseDefinition $releaseDefinition -PilotJob $readiness.Job -Record $readiness.Record -SceneInfo $sceneInfo -StoppedRuntimeEvidence $stoppedRuntimeEvidence
    if(-not $pilotContract.Passed){throw ('Qwen3.6 release unit '+$ReleaseUnit+' remains held by exact runtime/evidence revalidation: '+(@($pilotContract.Errors)-join '; '))}
    if($null -eq $state.PSObject.Properties['PilotReleaseUnits']){$state|Add-Member -NotePropertyName PilotReleaseUnits -NotePropertyValue @()}
    if(@($state.PilotReleaseUnits|Where-Object {$_.ReleaseUnit -ceq $ReleaseUnit -and $_.Decision -ceq 'RELEASED'}).Count -gt 0){throw ('Qwen3.6 release unit was already released: '+$ReleaseUnit)}
    $cells=New-ECQwen36PilotReleaseCells -Model $model -ReleaseDefinition $releaseDefinition -PilotDefinition $script:ECManifest.QwenPilot
    $reuse=$null
    $reuseReasons=@('Compound probes are pilot-only and categorically ineligible for matrix reuse.')
    if($releaseDefinition.UnitType -eq 'BaselineScene'){
        $reuseCheck=Test-ECQwen36BaselineReuse -Model $model -SceneInfo $sceneInfo -PilotJob $readiness.Job -PilotRecord $readiness.Record -ReviewRecord $readiness.Review -StoppedRuntimeEvidence $stoppedRuntimeEvidence
        if($reuseCheck.Eligible){$reuse=$reuseCheck.Record;$reuseReasons=@()}
        else{$reuseReasons=@($reuseCheck.Reasons)}
    }
    $releaseTag='RELEASE-Q36-'+($ReleaseUnit -replace '[^A-Za-z0-9]+','-')
    Write-Host ('Release unit: '+$ReleaseUnit)
    Write-Host ('Pilot RunId: '+[string]$readiness.Job.RunId+' | Scene='+[string]$readiness.Job.SceneId+' | Preset='+[string]$readiness.Job.PresetId+' | Review=APPROVE')
    Write-Host ('Cells to create: '+$cells.Count+' | Exact baseline reuse: '+[bool]($null -ne $reuse))
    if($reuseReasons.Count -gt 0){Write-Host ('Pilot remains fresh evidence only: '+($reuseReasons -join '; ')) -ForegroundColor Yellow}
    $answer=Read-Host ('Type '+$releaseTag+' to release only this unit')
    if($answer -cne $releaseTag){Write-Host 'Selected Qwen3.6 release unit remains held.' -ForegroundColor Yellow;return}
    foreach($cell in $cells){
        $job=New-ECJob -Phase 'QWEN_FULL_Q36' -ModelId $model.ModelId -SceneId $cell.SceneId -PresetId $cell.PresetId -Parameters $cell.Parameters -Repetition ([int]$cell.Repetition) -LaneType 'FullMatrix'
        if($cell.ReuseCandidate -and $null -ne $reuse){
            $job.Status='Completed';$job.RunId=$reuse.RunId;$job.EvidencePath=$reuse.EvidencePath
            $job.ReuseFromPilotRunId=$reuse.RunId;$job.CompletedAt=(Get-Date).ToString('o')
            $job.ReviewStatus='APPROVE';$job.ReviewPath=$readiness.Job.ReviewPath
            $job.HoldReason='Pilot baseline reused after exact model/runtime/API/template/render-contract/context/output/preset/request/runner/manifest and human-review checks.'
        }
        $state.Jobs=@($state.Jobs)+@($job)
    }
    $releaseRecord=[pscustomobject]@{
        ReleaseUnit=$ReleaseUnit;UnitType=$releaseDefinition.UnitType;Decision='RELEASED'
        PilotRunIds=@([string]$readiness.Job.RunId);ReviewPath=[string]$readiness.Job.ReviewPath
        Reviewer=[string]$readiness.Review.Reviewer;ReviewedAt=[string]$readiness.Review.ReviewedAt
        ReleasedAt=(Get-Date).ToString('o');CellsCreated=$cells.Count
        ReusedPilotRunId=$(if($null -ne $reuse){[string]$reuse.RunId}else{''})
        ReuseDeniedReasons=@($reuseReasons)
    }
    $state.PilotReleaseUnits=@($state.PilotReleaseUnits)+@($releaseRecord)
    $allPilot=@($state.Jobs|Where-Object {$_.Phase -eq 'QWEN_PILOT_Q36'})
    if($allPilot.Count -eq 7 -and @($allPilot|Where-Object {$_.Status -ne 'Completed' -or $_.ReviewStatus -ne 'APPROVE'}).Count -eq 0){
        $allReviewEvidence=$true
        foreach($candidate in $allPilot){if(-not (Get-ECQwen36HumanReviewEvidence -Job $candidate).Passed){$allReviewEvidence=$false}}
        if($allReviewEvidence){
            $summary=Get-ECProperty -Object $state.PilotReviews -Name $model.ModelId -Default $null
            if($null -eq $summary){$summary=[pscustomobject]@{};$state.PilotReviews|Add-Member -NotePropertyName $model.ModelId -NotePropertyValue $summary}
            $summary|Add-Member -NotePropertyName Decision -NotePropertyValue 'APPROVE' -Force
            $summary|Add-Member -NotePropertyName ReviewedAt -NotePropertyValue (Get-Date).ToString('o') -Force
            $summary|Add-Member -NotePropertyName Reviewer -NotePropertyValue 'Local operator; all seven individual pilot reviews approved' -Force
        }
    }
    Save-ECCampaignState -State $state
    Write-Host ('Released '+$ReleaseUnit+': '+$cells.Count+' cells; reused '+[int]($null -ne $reuse)+' baseline run(s); fresh generations='+($cells.Count-[int]($null -ne $reuse))+'.') -ForegroundColor Green
}

function Test-ECQwen36BaselineReuse {
    param($Model,$SceneInfo,$PilotJob,$PilotRecord,$ReviewRecord,$StoppedRuntimeEvidence)
    $runtime=$StoppedRuntimeEvidence.Runtime
    $serverState=$StoppedRuntimeEvidence.State
    if($null -eq $runtime -or $null -eq $serverState){return [pscustomobject]@{Eligible=$false;Record=$null;Reasons=@('Validated archived stopped-runtime evidence was not supplied.')}}
    $runtimeArgs=@(Get-ECProperty -Object $serverState -Name 'ServerArguments' -Default @())
    $runtimeEnvironment=Get-ECProperty -Object $serverState -Name 'RuntimeEnvironment' -Default $null
    $buildInfo=Get-ECProperty -Object $PilotRecord -Name 'RuntimeBuildInfo' -Default $null
    $determinism=Test-ECQwenTemplateDeterminism -RuntimeId ([string]$runtime.RuntimeId) -RuntimeSHA256 ([string]$runtime.RuntimeSHA256) -ModelSHA256 ([string]$runtime.ModelSHA256) -ApiModelId ([string]$runtime.ModelApiName) -RuntimeBuildInfo $buildInfo -ServerArguments $runtimeArgs -RuntimeEnvironment $runtimeEnvironment -RendererMode ([string](Get-ECProperty -Object $serverState -Name 'RendererMode' -Default '')) -JinjaEnabled ([bool](Get-ECProperty -Object $serverState -Name 'JinjaEnabled' -Default $true)) -ChatTemplateOverride ([string](Get-ECProperty -Object $serverState -Name 'ChatTemplateOverride' -Default ''))
    if(-not $determinism.Passed){return [pscustomobject]@{Eligible=$false;Record=$null;Reasons=@('Template determinism failed: '+(@($determinism.Errors)-join '; '))}}
    $templateIdentity=Get-ECQwenTemplateIdentity -RuntimeId ([string]$runtime.RuntimeId) -RuntimeSHA256 ([string]$runtime.RuntimeSHA256) -ModelSHA256 ([string]$runtime.ModelSHA256) -ApiModelId ([string]$runtime.ModelApiName) -RuntimeBuildInfo $buildInfo -ServerArguments $runtimeArgs -RuntimeEnvironment $runtimeEnvironment -RendererMode ([string](Get-ECProperty -Object $serverState -Name 'RendererMode' -Default '')) -JinjaEnabled ([bool](Get-ECProperty -Object $serverState -Name 'JinjaEnabled' -Default $true)) -ChatTemplateOverride ([string](Get-ECProperty -Object $serverState -Name 'ChatTemplateOverride' -Default '')) -ContextTokens 4096
    $promptFingerprint=Get-ECQwenPromptInputFingerprint -Scene $SceneInfo.Scene
    $renderContract=Get-ECQwenRenderContractFingerprint -TemplateIdentitySHA256 $templateIdentity -PromptInputFingerprintSHA256 $promptFingerprint
    $request=New-ECQwenCompletionRequest -ApiModelId ([string]$runtime.ModelApiName) -Scene $SceneInfo.Scene -PresetParameters $Model.BaselinePreset.Parameters
    $reuse=Test-ECQwenPilotReuseEligibility -Record $PilotRecord -ExpectedModelId ([string]$Model.ModelId) -ExpectedApiModelId ([string]$runtime.ModelApiName) -ExpectedModelSHA256 ([string]$runtime.ModelSHA256) -ExpectedRuntimeId ([string]$runtime.RuntimeId) -ExpectedRuntimeSHA256 ([string]$runtime.RuntimeSHA256) -ExpectedSceneSHA256 ([string]$SceneInfo.SHA256) -ExpectedPromptInputFingerprintSHA256 $promptFingerprint -ExpectedTemplateIdentitySHA256 $templateIdentity -ExpectedRenderContractSHA256 $renderContract -ExpectedContextTokens 4096 -ExpectedMaxTokens ([int]$SceneInfo.Scene.MaxTokens) -ExpectedPresetId ([string]$Model.BaselinePreset.Id) -ExpectedPresetParameters $Model.BaselinePreset.Parameters -ExpectedSerializedPresetParameters $request.SerializedParameters -ExpectedRequestSHA256 (Get-ECHashText -Text $request.RequestJson) -ExpectedRunnerSHA256 $script:ECRunnerHash -ExpectedManifestSHA256 $script:ECManifestHash -ExpectedRuntimeArguments $runtimeArgs -ExpectedRuntimeEnvironment $runtimeEnvironment -ExpectedTemplateReserveTokens ([int]$script:ECManifest.ContextPlanner.PromptTemplateReserveTokens) -ExpectedSafetyMarginTokens ([int]$script:ECManifest.ContextPlanner.SafetyMarginTokens) -ReviewStatus ([string]$PilotJob.ReviewStatus) -ReviewRecord $ReviewRecord
    return $reuse
}

function Test-ECQwen36PilotEvidenceContract {
    param($Model,$ReleaseDefinition,$PilotJob,$Record,$SceneInfo,$StoppedRuntimeEvidence)
    $errors=New-Object System.Collections.ArrayList
    $runtime=$StoppedRuntimeEvidence.Runtime
    $gate=$StoppedRuntimeEvidence.Gate
    if([string]$PilotJob.Status -cne 'Completed' -or [string]$Record.Status -cne 'Completed'){[void]$errors.Add('PilotStatusNotCompletedCleanly')}
    if([string]$PilotJob.RunId -cne [string]$Record.RunId){[void]$errors.Add('PilotRunIdMismatch')}
    if([string]$Record.ModelId -cne [string]$Model.ModelId -or [string]$Record.ApiModelId -cne [string]$runtime.ModelApiName){[void]$errors.Add('PilotModelOrApiIdentityMismatch')}
    if([string]$Record.ModelSHA256 -cne [string]$gate.ModelSha256 -or [string]$Record.RuntimeSHA256 -cne [string]$gate.RuntimeSha256 -or [string]$Record.RuntimeId -cne [string]$gate.RuntimeId){[void]$errors.Add('PilotBinaryIdentityMismatch')}
    if([string]$Record.SceneId -cne [string]$ReleaseDefinition.SceneId -or [string]$Record.PresetId -cne [string]$ReleaseDefinition.PresetId){[void]$errors.Add('PilotSceneOrPresetMismatch')}
    if([string]$Record.SceneSHA256 -cne [string]$SceneInfo.SHA256){[void]$errors.Add('PilotSceneSHA256Mismatch')}
    $promptHash=Get-ECHashText -Text (([string]$SceneInfo.Scene.SystemPrompt)+[Environment]::NewLine+[string]$SceneInfo.Scene.UserPrompt)
    if([string]$Record.PromptSHA256 -cne $promptHash -or [string]$Record.SourcePromptSHA256 -cne $promptHash){[void]$errors.Add('PilotPromptHashMismatch')}
    $promptFingerprint=Get-ECQwenPromptInputFingerprint -Scene $SceneInfo.Scene
    if([string]$Record.PromptInputFingerprintSHA256 -cne $promptFingerprint){[void]$errors.Add('PilotPromptInputFingerprintMismatch')}
    if([string]$Record.PreflightCountRoute -cne '/v1/messages/count_tokens'){[void]$errors.Add('RenderedPromptCountEndpointMismatch')}
    if([int]$Record.PreflightInputTokens -lt 1 -or [int]$Record.ActualPromptTokens -ne [int]$Record.PreflightInputTokens -or [int]$Record.PreflightResponse.input_tokens -ne [int]$Record.PreflightInputTokens -or $Record.PromptCountParityPassed -ne $true){[void]$errors.Add('PreflightAndCompletionTokenCountParityMismatch')}
    $expectedMaxTokens=[int]$SceneInfo.Scene.MaxTokens
    if([int]$Record.RequestedMaxTokens -ne $expectedMaxTokens){[void]$errors.Add('FullSceneOutputBudgetMismatch')}
    $reserve=[int]$script:ECManifest.ContextPlanner.PromptTemplateReserveTokens
    $safety=[int]$script:ECManifest.ContextPlanner.SafetyMarginTokens
    $required=[int]$Record.PreflightInputTokens+$reserve+$expectedMaxTokens+$safety
    if([int]$Record.ContextTokens -ne 4096 -or [int]$Record.TemplateReserveTokens -ne $reserve -or [int]$Record.SafetyMarginTokens -ne $safety -or [int]$Record.RequiredContextTokens -ne $required -or $required -gt 4096 -or $Record.ContextFitConfirmed -ne $true){[void]$errors.Add('Exact4096ContextAndReserveFormulaMismatch')}
    if([string]$Record.FinishReason -cne 'stop' -or [string]::IsNullOrWhiteSpace([string]$Record.VisibleOutput) -or @($Record.Warnings).Count -ne 0){[void]$errors.Add('OutputIntegrityGateFailed')}
    if([string]$Record.ManifestSHA256 -cne $script:ECManifestHash -or [string]$Record.RunnerSHA256 -cne $script:ECRunnerHash){[void]$errors.Add('ManifestOrRunnerIdentityMismatch')}
    if([string](Get-ECProperty -Object $Record -Name 'PresetApplicationStatus' -Default '') -cne 'DOCUMENTED_API_FIELDS_SERIALIZED'){[void]$errors.Add('PresetSerializationNotConfirmed')}
    if((ConvertTo-ECJson -Object $Record.RequestedPresetParameters) -cne (ConvertTo-ECJson -Object $ReleaseDefinition.Parameters)){[void]$errors.Add('CanonicalPresetParametersMismatch')}
    $request=New-ECQwenCompletionRequest -ApiModelId ([string]$runtime.ModelApiName) -Scene $SceneInfo.Scene -PresetParameters $ReleaseDefinition.Parameters
    if((ConvertTo-ECJson -Object $Record.SerializedRequestParameters) -cne (ConvertTo-ECJson -Object $request.SerializedParameters)){[void]$errors.Add('SerializedPresetParametersMismatch')}
    if([string]$Record.RequestJSON -cne [string]$request.RequestJson -or [string]$Record.RequestSHA256 -cne (Get-ECHashText -Text $request.RequestJson) -or [string]$Record.RequestContractSHA256 -cne (Get-ECHashText -Text $request.RequestJson)){[void]$errors.Add('GenerationRequestContractMismatch')}
    $countRequest=New-ECQwenMessagesCountRequest -ApiModelId ([string]$runtime.ModelApiName) -Scene $SceneInfo.Scene
    if([string]$Record.PreflightRequestJSON -cne [string]$countRequest.RequestJson){[void]$errors.Add('PreflightRequestContractMismatch')}
    if([int]$Record.Request.max_tokens -ne $expectedMaxTokens -or [string]$Record.Request.model -cne [string]$runtime.ModelApiName){[void]$errors.Add('GenerationRequestModelOrOutputMismatch')}
    $parity=Test-ECQwenMessageParity -CountRequest ([pscustomobject]@{Body=$countRequest.Body}) -CompletionRequest $request
    if(-not $parity.Passed){[void]$errors.Add('CountAndCompletionMessageParityFailure')}
    $runtimeArgs=@($StoppedRuntimeEvidence.State.ServerArguments)
    $runtimeEnvironment=$StoppedRuntimeEvidence.State.RuntimeEnvironment
    if((ConvertTo-ECJson -Object @($Record.RuntimeArguments)) -cne (ConvertTo-ECJson -Object $runtimeArgs) -or (ConvertTo-ECJson -Object $Record.RuntimeEnvironment) -cne (ConvertTo-ECJson -Object $runtimeEnvironment)){[void]$errors.Add('RecordedRuntimeArgumentsOrEnvironmentMismatch')}
    if([string]$Record.RendererMode -cne 'GGUF_DEFAULT_TEMPLATE' -or $Record.JinjaEnabled -ne $false -or -not [string]::IsNullOrWhiteSpace([string]$Record.ChatTemplateOverride)){[void]$errors.Add('RecordedRendererOverrideDetected')}
    $buildInfo=$Record.RuntimeBuildInfo
    if($null -eq $buildInfo -or [string]$Record.RuntimeBuildInfoSHA256 -cne (Get-ECHashText -Text (ConvertTo-ECJson -Object $buildInfo))){[void]$errors.Add('RuntimeBuildInfoHashMissingOrMismatch')}
    $determinism=Test-ECQwenTemplateDeterminism -RuntimeId ([string]$runtime.RuntimeId) -RuntimeSHA256 ([string]$runtime.RuntimeSHA256) -ModelSHA256 ([string]$runtime.ModelSHA256) -ApiModelId ([string]$runtime.ModelApiName) -RuntimeBuildInfo $buildInfo -ServerArguments $runtimeArgs -RuntimeEnvironment $runtimeEnvironment -RendererMode ([string]$Record.RendererMode) -JinjaEnabled ([bool]$Record.JinjaEnabled) -ChatTemplateOverride ([string]$Record.ChatTemplateOverride)
    if(-not $determinism.Passed -or [string]$Record.TemplateDeterminismStatus -cne 'VERIFIED_DEFAULT_GGUF_TEMPLATE'){[void]$errors.Add('TemplateDeterminismContractFailed')}
    $templateIdentity=Get-ECQwenTemplateIdentity -RuntimeId ([string]$runtime.RuntimeId) -RuntimeSHA256 ([string]$runtime.RuntimeSHA256) -ModelSHA256 ([string]$runtime.ModelSHA256) -ApiModelId ([string]$runtime.ModelApiName) -RuntimeBuildInfo $buildInfo -ServerArguments $runtimeArgs -RuntimeEnvironment $runtimeEnvironment -RendererMode ([string]$Record.RendererMode) -JinjaEnabled ([bool]$Record.JinjaEnabled) -ChatTemplateOverride ([string]$Record.ChatTemplateOverride) -ContextTokens 4096
    if([string]$Record.TemplateIdentitySHA256 -cne $templateIdentity){[void]$errors.Add('TemplateIdentitySHA256Mismatch')}
    $renderContract=Get-ECQwenRenderContractFingerprint -TemplateIdentitySHA256 $templateIdentity -PromptInputFingerprintSHA256 $promptFingerprint
    if([string]$Record.RenderContractSHA256 -cne $renderContract){[void]$errors.Add('RenderContractSHA256Mismatch')}
    if($Record.RenderedPromptHashAvailable -ne $false -or $null -ne $Record.RenderedPromptSHA256){[void]$errors.Add('RenderedPromptHashMustRemainUnavailable')}
    return [pscustomobject]@{Passed=($errors.Count -eq 0);Errors=@($errors.ToArray())}
}

function Test-ECQwen36PilotReleaseUnitReadiness {
    param($State,$Model,$PilotDefinition,[string]$ReleaseUnit)
    $definition=Get-ECQwen36PilotReleaseDefinition -ReleaseUnit $ReleaseUnit -Model $Model -PilotDefinition $PilotDefinition
    $matches=@($State.Jobs|Where-Object {
        $_.Phase -eq 'QWEN_PILOT_Q36' -and $_.LaneType -ceq $definition.PilotLaneType -and
        $_.SceneId -ceq $definition.SceneId -and $_.PresetId -ceq $definition.PresetId
    })
    $errors=New-Object System.Collections.ArrayList
    if($matches.Count -ne 1){[void]$errors.Add(('Expected one pilot job for '+$ReleaseUnit+'; found '+$matches.Count))}
    if($matches.Count -ne 1){return [pscustomobject]@{Ready=$false;Definition=$definition;Job=$null;Record=$null;Review=$null;Errors=@($errors.ToArray())}}
    $job=$matches[0]
    if([string]$job.Status -cne 'Completed'){[void]$errors.Add('Pilot job is not Completed without warnings.')}
    if([string]::IsNullOrWhiteSpace([string]$job.RunId) -or -not(Test-Path -LiteralPath ([string]$job.EvidencePath) -PathType Leaf)){[void]$errors.Add('Durable pilot RunId/evidence is missing.')}
    $record=$null
    if(Test-Path -LiteralPath ([string]$job.EvidencePath) -PathType Leaf){
        try{$record=Get-Content -LiteralPath ([string]$job.EvidencePath) -Raw -Encoding UTF8|ConvertFrom-Json}catch{[void]$errors.Add('Pilot evidence JSON cannot be read.')}
    }
    if($null -ne $record){
        if([string]$record.RunId -cne [string]$job.RunId){[void]$errors.Add('Pilot evidence RunId does not match queue state.')}
        if([string]$record.Status -cne 'Completed'){[void]$errors.Add('Pilot run record is not Completed.')}
        if([string]$record.FinishReason -cne 'stop'){[void]$errors.Add('Pilot finish_reason is not stop.')}
        if([string]::IsNullOrWhiteSpace([string]$record.VisibleOutput)){[void]$errors.Add('Pilot visible output is empty.')}
        if(@($record.Warnings).Count -ne 0){[void]$errors.Add('Pilot evidence contains warnings.')}
        if([int]$record.PreflightInputTokens -lt 1 -or [int]$record.ActualPromptTokens -ne [int]$record.PreflightInputTokens -or $record.PromptCountParityPassed -ne $true){[void]$errors.Add('Rendered prompt preflight/post-generation token-count parity failed.')}
        $sceneDefinitions=@($script:ECManifest.QwenScenes|Where-Object {$_.BenchmarkId -ceq [string]$job.SceneId})
        if($sceneDefinitions.Count -ne 1){[void]$errors.Add('Pilot scene is not uniquely registered in the unchanged Qwen scene manifest.')}
        elseif([int]$record.RequestedMaxTokens -ne [int]$sceneDefinitions[0].MaxTokens){[void]$errors.Add('Pilot requested output budget differs from the scene manifest.')}
        if($record.ContextFitConfirmed -ne $true -or [int]$record.ContextTokens -ne 4096){[void]$errors.Add('Pilot context fit is not confirmed at the sole qualified 4096 tier.')}
        if([int]$record.TemplateReserveTokens -ne [int]$script:ECManifest.ContextPlanner.PromptTemplateReserveTokens -or [int]$record.SafetyMarginTokens -ne [int]$script:ECManifest.ContextPlanner.SafetyMarginTokens){[void]$errors.Add('Pilot record does not retain the exact configured 384/192 reserves.')}
        if([int]$record.RequiredContextTokens -gt 4096){[void]$errors.Add('Pilot required context exceeds the sole qualified 4096 tier.')}
        if($record.RenderedPromptHashAvailable -ne $false -or $null -ne $record.RenderedPromptSHA256){[void]$errors.Add('Literal rendered-prompt hash must remain unavailable, not fabricated.')}
    }
    $review=Get-ECQwen36HumanReviewEvidence -Job $job
    if(-not $review.Passed){[void]$errors.Add($review.Reason)}
    return [pscustomobject]@{Ready=($errors.Count -eq 0);Definition=$definition;Job=$job;Record=$record;Review=$review.Review;Errors=@($errors.ToArray())}
}

function Test-ECQwen36StoppedRuntimeRecord {
    param($Gate,$StoppedState,$OwnerStatus)
    $errors=New-Object System.Collections.ArrayList
    if([string]$Gate.Status -cne 'Passed'){[void]$errors.Add('TechnicalGateNotPassed')}
    if([string]$Gate.ModelId -cne 'Qwen3.6-35B-A3B-UD-Q2_K_XL'){[void]$errors.Add('GateModelIdMismatch')}
    if([string]$Gate.RuntimeId -cne 'RustingStrata-1.8.9-Vulkan'){[void]$errors.Add('GateRuntimeIdMismatch')}
    if([string]$Gate.ModelSha256 -notmatch '^[0-9a-fA-F]{64}$'){[void]$errors.Add('GateModelSha256Invalid')}
    if([string]$Gate.RuntimeSha256 -notmatch '^[0-9a-fA-F]{64}$'){[void]$errors.Add('GateRuntimeSha256Invalid')}
    if([string]$StoppedState.Status -cne 'Stopped' -or [string]$StoppedState.StopPhase -cne 'Completed'){[void]$errors.Add('RuntimeNotCleanlyStopped')}
    if([string]$StoppedState.UnloadStatus -cne 'Confirmed' -or $null -eq $StoppedState.UnloadResponse -or $StoppedState.UnloadResponse.Success -ne $true -or $StoppedState.UnloadResponse.Unloaded -ne $true -or [int]$StoppedState.UnloadResponse.Waiting -ne 0){[void]$errors.Add('UnloadAcknowledgementNotConfirmed')}
    if([string]$StoppedState.ProcessStopMethod -cne 'ExactPidForceAfterApiUnload'){[void]$errors.Add('ExactOwnerProcessStopMissing')}
    if([int]$StoppedState.ProcessId -le 0 -or [string]::IsNullOrWhiteSpace([string]$StoppedState.ProcessStartTimeUtc) -or [string]::IsNullOrWhiteSpace([string]$StoppedState.StoppedAt)){[void]$errors.Add('StoppedProcessIdentityIncomplete')}
    if($StoppedState.ProcessGoneVerified -ne $true){[void]$errors.Add('OwnedProcessExitNotVerified')}
    if($StoppedState.PortFreeVerified -ne $true){[void]$errors.Add('Port8081NotVerifiedFree')}
    if($StoppedState.SmokeEvidenceReused -ne $true -or [string]$StoppedState.SmokeEvidenceRunId -cne '20261225_064253_897_debbbe0a'){[void]$errors.Add('AcceptedSmokeReuseLinkMissing')}
    if($StoppedState.HistoricalEnvironmentComparisonWaived -ne $true){[void]$errors.Add('HistoricalEnvironmentWaiverNotRecorded')}
    $system=Get-ECProperty -Object $StoppedState -Name 'System' -Default $null
    foreach($field in @('ComputerName','OsCaption','OsVersion','GpuNames','GpuDriverVersions','Is64BitOperatingSystem','Is64BitPowerShellProcess','PowerShellVersion')){
        if($null -eq (Get-ECProperty -Object $system -Name $field -Default $null)){[void]$errors.Add(('CurrentEnvironmentFieldMissing: '+$field))}
    }
    if($OwnerStatus -and $OwnerStatus.Owned){[void]$errors.Add('OwnerProcessStillRunning')}
    foreach($pair in @(
        @('ModelId','ModelId'),@('ModelSha256','ModelSha256'),
        @('RuntimeId','RuntimeId'),@('RuntimeSha256','RuntimeSha256'),
        @('ModelPath','ModelPath'),@('Executable','Executable')
    )){
        if([string]$StoppedState.($pair[0]) -cne [string]$Gate.($pair[1])){[void]$errors.Add(($pair[0]+'Mismatch'))}
    }
    if([string]$StoppedState.ApiBaseUri -cne 'http://127.0.0.1:8081' -or [int]$StoppedState.Port -ne 8081){[void]$errors.Add('StoppedApiEndpointMismatch')}
    if([int]$StoppedState.ContextTokens -ne 4096){[void]$errors.Add('StoppedContextMismatch')}
    if([string]$StoppedState.RendererMode -cne 'GGUF_DEFAULT_TEMPLATE' -or $StoppedState.JinjaEnabled -ne $false -or -not [string]::IsNullOrWhiteSpace([string]$StoppedState.ChatTemplateOverride)){[void]$errors.Add('StoppedRendererContractMismatch')}
    if([string]$StoppedState.SmokeStatus -cne 'Passed' -or [int]$StoppedState.SmokeRepetitions -ne 3 -or [string]::IsNullOrWhiteSpace([string]$StoppedState.SmokeRecordPath)){[void]$errors.Add('ThreeRepetitionSmokeEvidenceMissing')}
    return [pscustomobject]@{Passed=($errors.Count -eq 0);Errors=@($errors.ToArray())}
}

function Test-ECQwenMessageParity {
    param($CountRequest,$CompletionRequest)
    $errors=New-Object System.Collections.ArrayList
    $countBody=$CountRequest.Body
    $completionBody=$CompletionRequest.Body
    $countUser=@(Get-ECProperty -Object $countBody -Name 'messages' -Default @())|Select-Object -First 1
    $completionMessages=@(Get-ECProperty -Object $completionBody -Name 'messages' -Default @())
    if([string](Get-ECProperty -Object $countBody -Name 'system' -Default '') -cne [string](Get-ECProperty -Object $completionMessages[0] -Name 'content' -Default '')){
        [void]$errors.Add('SystemMessageContentMismatch')
    }
    if([string](Get-ECProperty -Object $countUser -Name 'role' -Default '') -cne [string](Get-ECProperty -Object $completionMessages[1] -Name 'role' -Default '') -or [string](Get-ECProperty -Object $countUser -Name 'content' -Default '') -cne [string](Get-ECProperty -Object $completionMessages[1] -Name 'content' -Default '')){
        [void]$errors.Add('UserMessageRoleOrContentMismatch')
    }
    if([string](Get-ECProperty -Object (Get-ECProperty -Object $countBody -Name 'thinking' -Default $null) -Name 'type' -Default '') -cne 'enabled'){
        [void]$errors.Add('CountRouteThinkingNotEnabled')
    }
    $completionThinking=Get-ECProperty -Object (Get-ECProperty -Object $completionBody -Name 'chat_template_kwargs' -Default $null) -Name 'enable_thinking' -Default $false
    if($completionThinking -isnot [bool] -or -not [bool]$completionThinking){[void]$errors.Add('CompletionRouteThinkingNotExplicitlyEnabled')}
    return [pscustomobject]@{Passed=($errors.Count -eq 0);Errors=@($errors.ToArray())}
}

function Test-ECQwenPilotReuseEligibility {
    param(
        $Record,[string]$ExpectedModelId,[string]$ExpectedApiModelId,[string]$ExpectedModelSHA256,
        [string]$ExpectedRuntimeId,[string]$ExpectedRuntimeSHA256,[string]$ExpectedSceneSHA256,
        [string]$ExpectedPromptInputFingerprintSHA256,[string]$ExpectedTemplateIdentitySHA256,
        [string]$ExpectedRenderContractSHA256,[int]$ExpectedContextTokens,[int]$ExpectedMaxTokens,
        [string]$ExpectedPresetId,$ExpectedPresetParameters,$ExpectedSerializedPresetParameters,
        [string]$ExpectedRequestSHA256,[string]$ExpectedRunnerSHA256,[string]$ExpectedManifestSHA256,
        [string[]]$ExpectedRuntimeArguments,$ExpectedRuntimeEnvironment,
        [int]$ExpectedTemplateReserveTokens,[int]$ExpectedSafetyMarginTokens,
        [string]$ReviewStatus,$ReviewRecord
    )
    $errors=New-Object System.Collections.ArrayList
    $eq={param($actual,$expected) ([string]$actual -ceq [string]$expected)}
    if(-not (& $eq (Get-ECProperty -Object $Record -Name 'ModelId' -Default '') $ExpectedModelId)){[void]$errors.Add('ModelIdMismatch')}
    if(-not (& $eq (Get-ECProperty -Object $Record -Name 'ApiModelId' -Default '') $ExpectedApiModelId)){[void]$errors.Add('ApiModelIdMissingOrMismatch')}
    if(-not (& $eq (Get-ECProperty -Object $Record -Name 'ModelSHA256' -Default '') $ExpectedModelSHA256)){[void]$errors.Add('ModelSha256Mismatch')}
    if(-not (& $eq (Get-ECProperty -Object $Record -Name 'RuntimeId' -Default '') $ExpectedRuntimeId)){[void]$errors.Add('RuntimeIdMismatch')}
    if(-not (& $eq (Get-ECProperty -Object $Record -Name 'RuntimeSHA256' -Default '') $ExpectedRuntimeSHA256)){[void]$errors.Add('RuntimeSha256Mismatch')}
    if(-not (& $eq (Get-ECProperty -Object $Record -Name 'SceneSHA256' -Default '') $ExpectedSceneSHA256)){[void]$errors.Add('SceneSha256Mismatch')}
    if(-not (& $eq (Get-ECProperty -Object $Record -Name 'PromptInputFingerprintSHA256' -Default '') $ExpectedPromptInputFingerprintSHA256)){[void]$errors.Add('PromptInputFingerprintMismatch')}
    if(-not (& $eq (Get-ECProperty -Object $Record -Name 'TemplateIdentitySHA256' -Default '') $ExpectedTemplateIdentitySHA256)){[void]$errors.Add('TemplateIdentityMismatch')}
    if(-not (& $eq (Get-ECProperty -Object $Record -Name 'RenderContractSHA256' -Default '') $ExpectedRenderContractSHA256)){[void]$errors.Add('RenderContractMismatch')}
    if([string](Get-ECProperty -Object $Record -Name 'TemplateDeterminismStatus' -Default '') -cne 'VERIFIED_DEFAULT_GGUF_TEMPLATE'){[void]$errors.Add('TemplateDeterminismUnverified')}
    if((Get-ECProperty -Object $Record -Name 'RenderedPromptHashAvailable' -Default $true) -ne $false -or $null -ne (Get-ECProperty -Object $Record -Name 'RenderedPromptSHA256' -Default $null)){[void]$errors.Add('RenderedPromptHashClaimInvalid')}
    $buildInfo=Get-ECProperty -Object $Record -Name 'RuntimeBuildInfo' -Default $null
    $buildInfoHash=[string](Get-ECProperty -Object $Record -Name 'RuntimeBuildInfoSHA256' -Default '')
    if($null -eq $buildInfo -or $buildInfoHash -cne (Get-ECHashText -Text (ConvertTo-ECJson -Object $buildInfo))){[void]$errors.Add('RuntimeBuildInfoMissingOrHashMismatch')}
    $runtimeArgs=@(Get-ECProperty -Object $Record -Name 'RuntimeArguments' -Default @())
    $runtimeEnvironment=Get-ECProperty -Object $Record -Name 'RuntimeEnvironment' -Default $null
    if((ConvertTo-ECJson -Object $runtimeArgs) -cne (ConvertTo-ECJson -Object @($ExpectedRuntimeArguments))){[void]$errors.Add('RuntimeLaunchArgumentsMismatch')}
    if((ConvertTo-ECJson -Object $runtimeEnvironment) -cne (ConvertTo-ECJson -Object $ExpectedRuntimeEnvironment)){[void]$errors.Add('RuntimeEnvironmentMismatch')}
    $determinism=Test-ECQwenTemplateDeterminism -RuntimeId $ExpectedRuntimeId -RuntimeSHA256 $ExpectedRuntimeSHA256 -ModelSHA256 $ExpectedModelSHA256 -ApiModelId $ExpectedApiModelId -RuntimeBuildInfo $buildInfo -ServerArguments $runtimeArgs -RuntimeEnvironment $runtimeEnvironment -RendererMode ([string](Get-ECProperty -Object $Record -Name 'RendererMode' -Default '')) -JinjaEnabled ([bool](Get-ECProperty -Object $Record -Name 'JinjaEnabled' -Default $true)) -ChatTemplateOverride ([string](Get-ECProperty -Object $Record -Name 'ChatTemplateOverride' -Default ''))
    if(-not $determinism.Passed){[void]$errors.Add('RuntimeTemplateDeterminismCheckFailed')}
    $recomputedTemplate=Get-ECQwenTemplateIdentity -RuntimeId $ExpectedRuntimeId -RuntimeSHA256 $ExpectedRuntimeSHA256 -ModelSHA256 $ExpectedModelSHA256 -ApiModelId $ExpectedApiModelId -RuntimeBuildInfo $buildInfo -ServerArguments $runtimeArgs -RuntimeEnvironment $runtimeEnvironment -RendererMode ([string](Get-ECProperty -Object $Record -Name 'RendererMode' -Default '')) -JinjaEnabled ([bool](Get-ECProperty -Object $Record -Name 'JinjaEnabled' -Default $true)) -ChatTemplateOverride ([string](Get-ECProperty -Object $Record -Name 'ChatTemplateOverride' -Default '')) -ContextTokens $ExpectedContextTokens
    if($recomputedTemplate -cne $ExpectedTemplateIdentitySHA256){[void]$errors.Add('TemplateIdentityRecomputationMismatch')}
    if([int](Get-ECProperty -Object $Record -Name 'ContextTokens' -Default 0) -ne $ExpectedContextTokens){[void]$errors.Add('ContextTierMismatch')}
    if([int](Get-ECProperty -Object $Record -Name 'RequestedMaxTokens' -Default 0) -ne $ExpectedMaxTokens){[void]$errors.Add('OutputBudgetMismatch')}
    if([int](Get-ECProperty -Object $Record -Name 'TemplateReserveTokens' -Default -1) -ne $ExpectedTemplateReserveTokens){[void]$errors.Add('TemplateReserveMismatch')}
    if([int](Get-ECProperty -Object $Record -Name 'SafetyMarginTokens' -Default -1) -ne $ExpectedSafetyMarginTokens){[void]$errors.Add('SafetyMarginMismatch')}
    if([int](Get-ECProperty -Object $Record -Name 'PreflightInputTokens' -Default 0) -lt 1){[void]$errors.Add('PreflightInputTokensMissing')}
    if([string](Get-ECProperty -Object $Record -Name 'PreflightCountRoute' -Default '') -cne '/v1/messages/count_tokens'){[void]$errors.Add('PreflightCountRouteMismatch')}
    if([int](Get-ECProperty -Object $Record -Name 'ActualPromptTokens' -Default -1) -ne [int](Get-ECProperty -Object $Record -Name 'PreflightInputTokens' -Default 0)){[void]$errors.Add('PromptCountParityMismatch')}
    if((Get-ECProperty -Object $Record -Name 'PromptCountParityPassed' -Default $false) -ne $true){[void]$errors.Add('PromptCountParityNotPassed')}
    if((Get-ECProperty -Object $Record -Name 'ContextFitConfirmed' -Default $false) -ne $true){[void]$errors.Add('ContextFitNotConfirmed')}
    if([string](Get-ECProperty -Object $Record -Name 'PresetId' -Default '') -cne $ExpectedPresetId){[void]$errors.Add('PresetIdMismatch')}
    if((ConvertTo-ECJson -Object (Get-ECProperty -Object $Record -Name 'RequestedPresetParameters' -Default $null)) -cne (ConvertTo-ECJson -Object $ExpectedPresetParameters)){[void]$errors.Add('RequestedPresetParametersMismatch')}
    if((ConvertTo-ECJson -Object (Get-ECProperty -Object $Record -Name 'SerializedRequestParameters' -Default $null)) -cne (ConvertTo-ECJson -Object $ExpectedSerializedPresetParameters)){[void]$errors.Add('SerializedRequestParametersMismatch')}
    if([string](Get-ECProperty -Object $Record -Name 'RequestContractSHA256' -Default '') -cne $ExpectedRequestSHA256){[void]$errors.Add('RequestContractMismatch')}
    if([string](Get-ECProperty -Object $Record -Name 'RunnerSHA256' -Default '') -cne $ExpectedRunnerSHA256){[void]$errors.Add('RunnerIdentityMismatch')}
    if([string](Get-ECProperty -Object $Record -Name 'ManifestSHA256' -Default '') -cne $ExpectedManifestSHA256){[void]$errors.Add('ManifestIdentityMismatch')}
    if([string](Get-ECProperty -Object $Record -Name 'FinishReason' -Default '') -cne 'stop'){[void]$errors.Add('FinishReasonNotStop')}
    if([string]::IsNullOrWhiteSpace([string](Get-ECProperty -Object $Record -Name 'VisibleOutput' -Default ''))){[void]$errors.Add('VisibleOutputEmpty')}
    if([string](Get-ECProperty -Object $Record -Name 'Status' -Default '') -cne 'Completed'){[void]$errors.Add('RunStatusNotCompleted')}
    if(@(Get-ECProperty -Object $Record -Name 'Warnings' -Default @()).Count -ne 0){[void]$errors.Add('RunHasWarnings')}
    if($ReviewStatus -cne 'APPROVE'){[void]$errors.Add('HumanReviewNotApproved')}
    if($null -eq $ReviewRecord -or [string](Get-ECProperty -Object $ReviewRecord -Name 'RunId' -Default '') -cne [string](Get-ECProperty -Object $Record -Name 'RunId' -Default '') -or [string](Get-ECProperty -Object $ReviewRecord -Name 'Decision' -Default '') -cne 'APPROVE'){[void]$errors.Add('ReviewEvidenceMissingOrMismatched')}
    return [pscustomobject]@{Eligible=($errors.Count -eq 0);Reasons=@($errors.ToArray())}
}

function Test-ECQwenTemplateDeterminism {
    param(
        [string]$RuntimeId,[string]$RuntimeSHA256,[string]$ModelSHA256,[string]$ApiModelId,
        $RuntimeBuildInfo,[string[]]$ServerArguments,$RuntimeEnvironment,
        [string]$RendererMode='',[bool]$JinjaEnabled=$true,[string]$ChatTemplateOverride=''
    )
    $errors=New-Object System.Collections.ArrayList
    if($RuntimeId -cne 'RustingStrata-1.8.9-Vulkan'){[void]$errors.Add('RuntimeVersionNotPinnedTo189')}
    if($RuntimeSHA256 -notmatch '^[0-9a-f]{64}$'){[void]$errors.Add('RuntimeSha256MissingOrInvalid')}
    if($ModelSHA256 -notmatch '^[0-9a-f]{64}$'){[void]$errors.Add('ModelSha256MissingOrInvalid')}
    if($ApiModelId -cne 'Qwen3.6-35B-A3B-UD-Q2_K_XL'){[void]$errors.Add('ApiModelIdNotExact')}
    if($null -eq $RuntimeBuildInfo -or [string]::IsNullOrWhiteSpace((ConvertTo-ECJson -Object $RuntimeBuildInfo))){[void]$errors.Add('RuntimeBuildInfoMissing')}
    $args=@($ServerArguments|ForEach-Object {[string]$_})
    if($args.Count -eq 0){[void]$errors.Add('ServerArgumentsMissing')}
    foreach($forbidden in @('--jinja','--chat-template','--chat-template-file','--chat-template-kwargs')){
        if(@($args|Where-Object {$_ -ieq $forbidden}).Count -gt 0){[void]$errors.Add(('TemplateOverrideArgumentPresent: '+$forbidden))}
    }
    if($RendererMode -cne 'GGUF_DEFAULT_TEMPLATE'){[void]$errors.Add('RendererModeNotPinnedToDefaultModelTemplate')}
    if($JinjaEnabled){[void]$errors.Add('JinjaModeMustRemainDisabledForThisRenderContract')}
    if(-not [string]::IsNullOrWhiteSpace($ChatTemplateOverride)){[void]$errors.Add('ChatTemplateOverrideMustBeEmpty')}
    $environmentNames=@()
    if($null -ne $RuntimeEnvironment){
        if($RuntimeEnvironment -is [System.Collections.IDictionary]){$environmentNames=@($RuntimeEnvironment.Keys|ForEach-Object {[string]$_})}
        else{$environmentNames=@($RuntimeEnvironment.PSObject.Properties|ForEach-Object {$_.Name})}
    }
    foreach($name in $environmentNames){
        if([string]$name -match '(?i)jinja|chat.?template|template.?path|prompt.?prefix|prompt.?suffix'){
            [void]$errors.Add(('TemplateAffectingEnvironmentPresent: '+$name))
        }
    }
    foreach($required in @('serve','--model','--gpu','--backend','vulkan','--ctx','4096','--threads','4','--addr','127.0.0.1:8081')){
        if($args -cnotcontains $required){[void]$errors.Add(('ExpectedServerArgumentMissing: '+$required))}
    }
    return [pscustomobject]@{
        Passed=($errors.Count -eq 0)
        Status=$(if($errors.Count -eq 0){'VERIFIED_DEFAULT_GGUF_TEMPLATE'}else{'UNVERIFIED'})
        Errors=@($errors.ToArray())
    }
}
```

### `Launcher\Engine\Benchmarks\StandaloneBenchmarkUtilities.ps1`
```powershell
# LocalAI standalone benchmark utilities. Windows PowerShell 5.1 compatible.
# Numeric JSON fields are culture invariant. Queue states are normalized in one helper.

function ConvertTo-LocalAIStandaloneSamplerNumber {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][object]$Value,
        [Parameter(Mandatory=$true)][ValidateSet('temperature','top_p','top_k','min_p','rep_pen','rep_pen_range','presence_penalty','frequency_penalty')][string]$FieldName
    )
    if ($null -eq $Value -or $Value -is [bool]) { throw ('Sampler field {0} must be a JSON number.' -f $FieldName) }
    $typeCode = [System.Type]::GetTypeCode($Value.GetType())
    $numericTypeCodes = @([System.TypeCode]::SByte,[System.TypeCode]::Byte,[System.TypeCode]::Int16,[System.TypeCode]::UInt16,[System.TypeCode]::Int32,[System.TypeCode]::UInt32,[System.TypeCode]::Int64,[System.TypeCode]::UInt64,[System.TypeCode]::Single,[System.TypeCode]::Double,[System.TypeCode]::Decimal)
    if ($numericTypeCodes -notcontains $typeCode) { throw ('Sampler field {0} must be a JSON number, not {1}.' -f $FieldName,$Value.GetType().FullName) }
    $invariantText = [System.Convert]::ToString($Value,[System.Globalization.CultureInfo]::InvariantCulture)
    $number = [double]0
    if (-not [double]::TryParse($invariantText,[System.Globalization.NumberStyles]::Float,[System.Globalization.CultureInfo]::InvariantCulture,[ref]$number)) { throw ('Sampler field {0} is not a valid invariant numeric value.' -f $FieldName) }
    if ([double]::IsNaN($number) -or [double]::IsInfinity($number)) { throw ('Sampler field {0} must be finite.' -f $FieldName) }
    switch ($FieldName) {
        'temperature' { if ($number -lt 0 -or $number -gt 2) { throw 'Benchmark temperature outside 0..2.' } }
        'top_p' { if ($number -le 0 -or $number -gt 1) { throw 'Benchmark top_p outside (0..1].' } }
        'top_k' { if ($number -lt 0 -or $number -gt 1000) { throw 'Benchmark top_k outside 0..1000.' } }
        'min_p' { if ($number -lt 0 -or $number -gt 1) { throw 'Benchmark min_p outside 0..1.' } }
        'rep_pen' { if ($number -le 0 -or $number -gt 3) { throw 'Benchmark rep_pen outside (0..3].' } }
        'rep_pen_range' { if ($number -lt 0 -or $number -gt 32768) { throw 'Benchmark rep_pen_range outside 0..32768.' } }
        'presence_penalty' { if ($number -lt -2 -or $number -gt 2) { throw 'Benchmark presence penalty outside -2..2.' } }
        'frequency_penalty' { if ($number -lt -2 -or $number -gt 2) { throw 'Benchmark frequency penalty outside -2..2.' } }
    }
    return $number
}

function ConvertTo-LocalAIStandaloneIdleSeconds {
    [CmdletBinding()]
    param(
        [AllowNull()][object]$Value,
        [int]$DefaultValue=30
    )
    if ($null -eq $Value -or [string]::IsNullOrWhiteSpace([string]$Value)) {
        $number = $DefaultValue
    } else {
        if ($Value -is [bool]) { throw 'Post-run idle seconds must be a whole number from 0 through 3600.' }
        $text = [System.Convert]::ToString($Value,[System.Globalization.CultureInfo]::InvariantCulture)
        $number = 0
        if (-not [int]::TryParse($text,[System.Globalization.NumberStyles]::Integer,[System.Globalization.CultureInfo]::InvariantCulture,[ref]$number)) {
            throw 'Post-run idle seconds must be a whole number from 0 through 3600.'
        }
    }
    if ($number -lt 0 -or $number -gt 3600) { throw 'Post-run idle seconds must be between 0 and 3600.' }
    return [int]$number
}

function New-LocalAIStandaloneQueueJobsForModelPacks {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)]$Registry,
        [Parameter(Mandatory=$true)][string[]]$ModelIds,
        [string[]]$BenchmarkIds,
        [ValidateRange(0,3600)][int]$PostRunIdleSeconds=30
    )
    $PostRunIdleSeconds = ConvertTo-LocalAIStandaloneIdleSeconds -Value $PostRunIdleSeconds
    $requestedIds = @($ModelIds | ForEach-Object { ([string]$_).Trim() } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    if ($requestedIds.Count -eq 0) { throw 'Select at least one registered model pack.' }
    if ((@($requestedIds | Select-Object -Unique)).Count -ne $requestedIds.Count) { throw 'A model pack was selected more than once. Remove duplicate selections.' }
    if ($null -eq $Registry.Models -or $null -eq $Registry.Benchmarks) { throw 'Benchmark registry is missing Models or Benchmarks.' }
    $filterSupplied = $PSBoundParameters.ContainsKey('BenchmarkIds')
    $requestedBenchmarks = @()
    if ($filterSupplied) {
        $requestedBenchmarks = @($BenchmarkIds | ForEach-Object { ([string]$_).Trim() } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
        if ($requestedBenchmarks.Count -eq 0) { throw 'A supplied benchmark filter cannot be empty.' }
        if ((@($requestedBenchmarks | Select-Object -Unique)).Count -ne $requestedBenchmarks.Count) { throw 'A benchmark was selected more than once.' }
    }
    $jobs = New-Object System.Collections.ArrayList
    foreach ($modelId in $requestedIds) {
        $packMatches = @($Registry.Models | Where-Object { [string]$_.ModelId -eq $modelId })
        if ($packMatches.Count -ne 1) { throw ('Model pack is not registered or is ambiguous: ' + $modelId) }
        $pack = $packMatches[0]
        $assignments = @($pack.Assignments | ForEach-Object { [string]$_ })
        $presets = @($pack.Presets)
        if ($assignments.Count -eq 0) { throw ('Model pack has no assigned benchmarks: ' + $modelId) }
        if ($presets.Count -eq 0) { throw ('Model pack has no configured presets: ' + $modelId) }
        if ((@($assignments | Select-Object -Unique)).Count -ne $assignments.Count) { throw ('Model pack has duplicate benchmark assignments: ' + $modelId) }
        $presetIds = @($presets | ForEach-Object { [string]$_.Id })
        if ((@($presetIds | Select-Object -Unique)).Count -ne $presetIds.Count) { throw ('Model pack has duplicate preset IDs: ' + $modelId) }
        if ($filterSupplied) {
            foreach ($requestedBenchmark in $requestedBenchmarks) {
                if ($assignments -notcontains $requestedBenchmark) { throw ('Benchmark {0} is not assigned to model pack {1}.' -f $requestedBenchmark,$modelId) }
            }
            $selectedAssignments = @($assignments | Where-Object { $requestedBenchmarks -contains $_ })
        } else {
            $selectedAssignments = $assignments
        }
        foreach ($benchmarkId in $selectedAssignments) {
            $benchmarkMatches = @($Registry.Benchmarks | Where-Object { [string]$_.BenchmarkId -eq $benchmarkId })
            if ($benchmarkMatches.Count -ne 1) { throw ('Assigned benchmark is missing or ambiguous in the registry: ' + $benchmarkId) }
            foreach ($preset in $presets) {
                if ([string]::IsNullOrWhiteSpace([string]$preset.Id) -or $null -eq $preset.Parameters) { throw ('Preset definition is incomplete for model pack: ' + $modelId) }
                foreach ($property in @($preset.Parameters.PSObject.Properties)) {
                    if (Get-Command -Name ConvertTo-LocalAIStandaloneSamplerNumber -ErrorAction SilentlyContinue) {
                        [void](ConvertTo-LocalAIStandaloneSamplerNumber -Value $property.Value -FieldName ([string]$property.Name))
                    }
                }
                [void]$jobs.Add([pscustomobject]@{
                    JobId=[Guid]::NewGuid().ToString('N')
                    ModelId=$modelId
                    BenchmarkId=$benchmarkId
                    PresetId=[string]$preset.Id
                    AddedAt=(Get-Date).ToString('o')
                    StartedAt=$null
                    CompletedAt=$null
                    Status='Pending'
                    Attempts=0
                    LastRunId=$null
                    LastError=$null
                    AttemptHistory=@()
                    PostRunIdleSeconds=$PostRunIdleSeconds
                    RequestedPostRunIdleSeconds=$PostRunIdleSeconds
                    PostRunIdlePolicy='AdaptiveWorkload'
                    PostRunIdleStatus='NotStarted'
                    PostRunIdleStartedAt=$null
                    PostRunIdleUntil=$null
                    PostRunIdleCompletedAt=$null
                })
            }
        }
    }
    return $jobs.ToArray()
}

function Add-LocalAIStandaloneQueueJobsToQueue {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)]$Queue,
        [Parameter(Mandatory=$true)][object[]]$NewJobs
    )
    if ($null -eq $Queue -or $null -eq $Queue.PSObject.Properties['Jobs']) { throw 'Active queue is missing its Jobs collection.' }
    $incoming = @($NewJobs)
    if ($incoming.Count -eq 0) { throw 'No new queue jobs were supplied.' }
    $running = @(Get-LocalAIStandaloneQueueJobsByStatus -Queue $Queue -Status 'Running')
    if ($running.Count -gt 0) { throw 'Cannot append a batch while a queue job is marked Running. Return to Queue Review after the running session ends.' }
    $existing = @($Queue.Jobs)
    $existingIds = @($existing | ForEach-Object { [string]$_.JobId })
    $incomingIds = @()
    foreach ($job in $incoming) {
        if ($null -eq $job -or [string]::IsNullOrWhiteSpace([string]$job.JobId) -or [string]$job.Status -ine 'Pending') { throw 'Every new batch job must have an ID and Pending status.' }
        $incomingIds += [string]$job.JobId
    }
    if ((@($incomingIds | Select-Object -Unique)).Count -ne $incomingIds.Count) { throw 'New batch contains duplicate job IDs.' }
    foreach ($jobId in $incomingIds) { if ($existingIds -contains $jobId) { throw ('New batch job ID already exists in the active queue: ' + $jobId) } }
    $Queue.Jobs = @($existing) + @($incoming)
    return [pscustomobject]@{AddedCount=$incoming.Count;PreviousCount=$existing.Count;TotalCount=@($Queue.Jobs).Count;AddedJobIds=$incomingIds}
}

function Get-LocalAIStandaloneQueueJobsByStatus {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Queue,[Parameter(Mandatory=$true)][string]$Status)
    $matchedJobs = New-Object System.Collections.ArrayList
    foreach ($job in @($Queue.Jobs)) {
        if ($null -eq $job) { continue }
        $property = $job.PSObject.Properties['Status']
        if ($null -eq $property) { continue }
        $actual = ([string]$property.Value).Trim()
        if ([string]::Equals($actual,$Status.Trim(),[System.StringComparison]::OrdinalIgnoreCase)) { [void]$matchedJobs.Add($job) }
    }
    return $matchedJobs.ToArray()
}

function Get-LocalAIStandaloneQueueStatusSummary {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Queue)
    $counts = @{}
    foreach ($job in @($Queue.Jobs)) {
        if ($null -eq $job) { $key='[NULL JOB]' }
        else {
            $property = $job.PSObject.Properties['Status']
            if ($null -eq $property) { $key='[MISSING STATUS]' }
            else { $key=([string]$property.Value).Trim(); if ([string]::IsNullOrWhiteSpace($key)) { $key='[EMPTY STATUS]' } }
        }
        if (-not $counts.ContainsKey($key)) { $counts[$key]=0 }
        $counts[$key]++
    }
    if ($counts.Count -eq 0) { return '(empty)' }
    $parts = New-Object System.Collections.ArrayList
    foreach ($key in @($counts.Keys | Sort-Object)) { [void]$parts.Add(('{0}={1}' -f $key,$counts[$key])) }
    return ($parts -join '; ')
}

function Write-LocalAIJsonAtomically {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)]$InputObject,[int]$Depth=60)
    $fullPath = [System.IO.Path]::GetFullPath($Path)
    $directory = Split-Path -Parent $fullPath
    if (-not (Test-Path -LiteralPath $directory -PathType Container)) { New-Item -ItemType Directory -Path $directory -Force | Out-Null }
    $id = [Guid]::NewGuid().ToString('N')
    $temporary = $fullPath + '.' + $id + '.tmp'
    $backup = $fullPath + '.' + $id + '.bak'
    $rollbackBackup = $fullPath + '.' + $id + '.rollback.bak'
    $expectedHash = $null
    $replacementCompleted = $false
    try {
        $json = ConvertTo-Json -InputObject $InputObject -Depth $Depth
        $encoding = New-Object System.Text.UTF8Encoding($false)
        [System.IO.File]::WriteAllText($temporary,$json,$encoding)
        $expectedHash = (Get-FileHash -LiteralPath $temporary -Algorithm SHA256).Hash.ToLowerInvariant()
        if (Test-Path -LiteralPath $fullPath -PathType Leaf) {
            # .NET Framework / Windows PowerShell 5.1: use an actual backup path,
            # never a null destinationBackupFileName.
            [System.IO.File]::Replace($temporary,$fullPath,$backup)
        } else {
            [System.IO.File]::Move($temporary,$fullPath)
        }
        $actualHash = (Get-FileHash -LiteralPath $fullPath -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($actualHash -ne $expectedHash) { throw ('Atomic JSON replacement hash mismatch: ' + $fullPath) }
        $replacementCompleted = $true
        if (Test-Path -LiteralPath $backup -PathType Leaf) { Remove-Item -LiteralPath $backup -Force -ErrorAction SilentlyContinue }
    } catch {
        $problem = $_.Exception.Message
        # If replacement occurred but verification failed, restore the previous
        # file from its explicit backup. Preserve the backup if rollback fails.
        if ((Test-Path -LiteralPath $backup -PathType Leaf) -and -not $replacementCompleted) {
            try {
                if (Test-Path -LiteralPath $fullPath -PathType Leaf) { [System.IO.File]::Replace($backup,$fullPath,$rollbackBackup) }
                else { [System.IO.File]::Move($backup,$fullPath) }
                if (Test-Path -LiteralPath $rollbackBackup -PathType Leaf) { Remove-Item -LiteralPath $rollbackBackup -Force }
            } catch { throw ('Atomic JSON write failed: {0}; rollback failed: {1}; backup preserved: {2}' -f $problem,$_.Exception.Message,$backup) }
        }
        throw
    } finally {
        if (Test-Path -LiteralPath $temporary -PathType Leaf) { Remove-Item -LiteralPath $temporary -Force -ErrorAction SilentlyContinue }
        if ($replacementCompleted -and (Test-Path -LiteralPath $backup -PathType Leaf)) { Remove-Item -LiteralPath $backup -Force -ErrorAction SilentlyContinue }
    }
}

function Clear-LocalAIStandaloneQueueWithArchive {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Queue,[Parameter(Mandatory=$true)][string]$QueuePath,[Parameter(Mandatory=$true)][string]$ArchiveDirectory)
    if ($null -eq $Queue -or $null -eq $Queue.PSObject.Properties['Jobs']) { throw 'Standalone benchmark queue is missing its Jobs collection. No changes were made.' }
    $jobs = @($Queue.Jobs)
    if ($jobs.Count -eq 0) { return [pscustomobject]@{Status='Empty';ArchivedCount=0;ArchivePath=$null;Message='Queue is already empty.'} }
    $running = @(Get-LocalAIStandaloneQueueJobsByStatus -Queue $Queue -Status 'Running')
    if ($running.Count -gt 0) { throw ('Queue clearing is blocked while {0} job(s) are marked Running. No changes were made.' -f $running.Count) }
    $fullQueuePath = [System.IO.Path]::GetFullPath($QueuePath)
    if (-not (Test-Path -LiteralPath $fullQueuePath -PathType Leaf)) { throw 'Active queue file is missing. No changes were made.' }
    $diskQueue = Get-Content -LiteralPath $fullQueuePath -Raw -Encoding UTF8 | ConvertFrom-Json
    if ([string]$diskQueue.QueueId -ne [string]$Queue.QueueId) { throw 'Queue identity changed since review. Reopen Queue Review and try again; no changes were made.' }
    $diskJobs = @($diskQueue.Jobs)
    if ($diskJobs.Count -ne $jobs.Count) { throw 'Queue contents changed since review. Reopen Queue Review and try again; no changes were made.' }
    $memoryIds = @($jobs | ForEach-Object { [string]$_.JobId } | Sort-Object)
    $diskIds = @($diskJobs | ForEach-Object { [string]$_.JobId } | Sort-Object)
    if (($memoryIds -join '|') -ne ($diskIds -join '|')) { throw 'Queue job identities changed since review. Reopen Queue Review and try again; no changes were made.' }
    $diskRunning = @(Get-LocalAIStandaloneQueueJobsByStatus -Queue $diskQueue -Status 'Running')
    if ($diskRunning.Count -gt 0) { throw ('The on-disk queue now contains {0} Running job(s). No changes were made.' -f $diskRunning.Count) }
    $fullArchiveDirectory = [System.IO.Path]::GetFullPath($ArchiveDirectory)
    if (-not (Test-Path -LiteralPath $fullArchiveDirectory -PathType Container)) { New-Item -ItemType Directory -Path $fullArchiveDirectory -Force | Out-Null }
    $stamp = Get-Date -Format 'yyyyMMdd_HHmmss_fff'
    $archiveId = [Guid]::NewGuid().ToString('N')
    $archivePath = Join-Path $fullArchiveDirectory ('StandaloneBenchmarkQueue_{0}_{1}.json' -f $stamp,$archiveId.Substring(0,8))
    $archiveDocument = [pscustomobject]@{SchemaVersion=1;ArchiveId=$archiveId;ArchivedAt=(Get-Date).ToString('o');ArchiveReason='UserRequestedQueueClear';OriginalJobCount=$diskJobs.Count;QueueSnapshot=$diskQueue}
    Write-LocalAIJsonAtomically -Path $archivePath -InputObject $archiveDocument -Depth 60
    $archived = Get-Content -LiteralPath $archivePath -Raw -Encoding UTF8 | ConvertFrom-Json
    $archivedJobs = @($archived.QueueSnapshot.Jobs)
    if ([string]$archived.ArchiveId -ne $archiveId -or $archivedJobs.Count -ne $diskJobs.Count) { throw ('Queue archive verification failed. The active queue was not cleared. Archive retained at: ' + $archivePath) }
    $beforeIds = @($diskJobs | ForEach-Object { [string]$_.JobId } | Sort-Object)
    $afterIds = @($archivedJobs | ForEach-Object { [string]$_.JobId } | Sort-Object)
    if (($beforeIds -join '|') -ne ($afterIds -join '|')) { throw ('Queue archive job-identity verification failed. The active queue was not cleared. Archive retained at: ' + $archivePath) }
    $clearedQueue = $diskQueue | ConvertTo-Json -Depth 60 | ConvertFrom-Json
    $clearedQueue.Jobs = @()
    $clearedQueue.UpdatedAt = (Get-Date).ToString('o')
    Write-LocalAIJsonAtomically -Path $fullQueuePath -InputObject $clearedQueue -Depth 60
    $cleared = Get-Content -LiteralPath $fullQueuePath -Raw -Encoding UTF8 | ConvertFrom-Json
    if (@($cleared.Jobs).Count -ne 0 -or [string]$cleared.QueueId -ne [string]$Queue.QueueId) { throw ('Queue clear readback failed. The archive is preserved at: ' + $archivePath) }
    $Queue.Jobs = @()
    if ($null -eq $Queue.PSObject.Properties['UpdatedAt']) { $Queue | Add-Member -NotePropertyName UpdatedAt -NotePropertyValue (Get-Date).ToString('o') } else { $Queue.UpdatedAt = (Get-Date).ToString('o') }
    return [pscustomobject]@{Status='ArchivedAndCleared';ArchivedCount=$diskJobs.Count;ArchivePath=$archivePath;Message=('Archived and cleared all {0} queue job(s). Existing run logs were not changed.' -f $diskJobs.Count)}
}
```

### `Launcher\Engine\Compute\TemporaryProcessorCeiling.ps1`
```powershell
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
    Write-LocalAIJsonAtomically -Path $Path -InputObject $Journal -Depth 12
    $readBack = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
    if ([int]$readBack.SchemaVersion -ne [int]$Journal.SchemaVersion -or [string]$readBack.OriginalSchemeGuid -ne [string]$Journal.OriginalSchemeGuid -or [UInt32]$readBack.OriginalAC -ne [UInt32]$Journal.OriginalAC -or [UInt32]$readBack.OriginalDC -ne [UInt32]$Journal.OriginalDC -or [UInt32]$readBack.AppliedAC -ne [UInt32]$Journal.AppliedAC -or [UInt32]$readBack.AppliedDC -ne [UInt32]$Journal.AppliedDC -or [string]$readBack.Status -ne [string]$Journal.Status) {
        throw 'Processor ceiling recovery journal readback mismatch; no new setting write may proceed.'
    }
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
```

### `Launcher\Engine\Compute\ThermalPacing.ps1`
```powershell
# LocalAI workload-aware thermal pacing.
# Windows PowerShell 5.1 compatible.
#
# This helper schedules short transition intervals based on measured generation
# work. It does not claim to measure temperature. Sensor inputs are accepted only
# when a caller has separately qualified the source and passes TelemetryStatus=Validated.
# No fan, BIOS, OMEN Gaming Hub, driver or global power-plan controls are used.

function Get-LocalAIThermalPacingDecision {
    [CmdletBinding()]
    param(
        [double]$GenerationSeconds = 0,
        [object]$PromptTokens = $null,
        [object]$CompletionTokens = $null,
        [int]$ConsecutiveHeavyRuns = 0,
        [int]$RequestedIdleMinimumSeconds = 0,
        [ValidateSet('Unavailable_TimerFallback','Validated')][string]$TelemetryStatus = 'Unavailable_TimerFallback',
        [object]$CpuTemperatureC = $null,
        [object]$GpuTemperatureC = $null,
        [object]$FanRpm = $null
    )

    if ($GenerationSeconds -lt 0) { $GenerationSeconds = 0 }
    foreach ($tokenInput in @(@{Name='PromptTokens';Value=$PromptTokens},@{Name='CompletionTokens';Value=$CompletionTokens})) {
        if ($null -ne $tokenInput.Value) {
            if ($tokenInput.Value -is [bool]) { throw ($tokenInput.Name + ' must be a non-negative whole-number measurement or null.') }
            $typeCode = [System.Type]::GetTypeCode($tokenInput.Value.GetType())
            $numericCodes = @([System.TypeCode]::SByte,[System.TypeCode]::Byte,[System.TypeCode]::Int16,[System.TypeCode]::UInt16,[System.TypeCode]::Int32,[System.TypeCode]::UInt32,[System.TypeCode]::Int64,[System.TypeCode]::UInt64,[System.TypeCode]::Single,[System.TypeCode]::Double,[System.TypeCode]::Decimal)
            if ($numericCodes -notcontains $typeCode) { throw ($tokenInput.Name + ' must be a non-negative whole-number measurement or null.') }
            $numericValue = [double]$tokenInput.Value
            if ($numericValue -lt 0 -or [Math]::Floor($numericValue) -ne $numericValue -or $numericValue -gt [int]::MaxValue) {
                throw ($tokenInput.Name + ' must be a non-negative whole-number measurement within the supported range.')
            }
        }
    }
    if ($ConsecutiveHeavyRuns -lt 0) { $ConsecutiveHeavyRuns = 0 }
    if ($RequestedIdleMinimumSeconds -lt 0 -or $RequestedIdleMinimumSeconds -gt 3600) {
        throw 'Requested idle minimum must be between 0 and 3600 seconds.'
    }

    $promptKnown = ($null -ne $PromptTokens)
    $completionKnown = ($null -ne $CompletionTokens)
    if ($promptKnown -and $completionKnown) { $tokenUsageStatus = 'Complete' }
    elseif ($promptKnown -or $completionKnown) { $tokenUsageStatus = 'Partial' }
    else { $tokenUsageStatus = 'Unavailable' }

    # Approximate compute work: prefill tokens contribute less than generated
    # tokens, while actual generation wall time captures backend/offload costs.
    # These are workload proxies, not watts, joules or measured die temperature.
    if ($tokenUsageStatus -eq 'Complete') {
        $weightedTokens = [double]([int]$PromptTokens * 0.25 + [int]$CompletionTokens)
        $timeUnits = [double]($GenerationSeconds / 75.0)
        $tokenUnits = [double]($weightedTokens / 1800.0)
        $workIndex = [Math]::Max($timeUnits,$tokenUnits)
        $workloadIndexBasis = 'DurationAndTokenUsage'
        if ($GenerationSeconds -lt 15 -and $weightedTokens -lt 700) {
            $workloadClass = 'Light'; $baseSeconds = 5; $reason = 'Short generation and low weighted token work'
        } elseif ($GenerationSeconds -lt 60 -and $weightedTokens -lt 3000) {
            $workloadClass = 'Moderate'; $baseSeconds = 12; $reason = 'Moderate generation duration or token work'
        } elseif ($GenerationSeconds -lt 150 -and $weightedTokens -lt 8000) {
            $workloadClass = 'Heavy'; $baseSeconds = 25; $reason = 'Long generation or high token work'
        } else {
            $workloadClass = 'VeryHeavy'; $baseSeconds = 38; $reason = 'Very long generation or very high token work'
        }
        $workAssessment = 'MeasuredDurationAndTokenUsage'
    } else {
        # Missing token usage must never be silently converted to zero and then
        # called Light. Use the measured fields as a lower bound, without filling
        # the missing fields. Because an unknown field could raise total work,
        # sub-60s incomplete records cannot be classified Light; at 60s or more
        # they cannot prove the <8000-token condition required for Heavy.
        $knownWeightedLowerBound = 0.0
        if ($promptKnown) { $knownWeightedLowerBound += [double]$PromptTokens * 0.25 }
        if ($completionKnown) { $knownWeightedLowerBound += [double]$CompletionTokens }
        $timeUnits = [double]($GenerationSeconds / 75.0)
        $knownTokenUnits = [double]($knownWeightedLowerBound / 1800.0)
        $workIndex = [Math]::Max($timeUnits,$knownTokenUnits)
        $workloadIndexBasis = if ($tokenUsageStatus -eq 'Unavailable') { 'GenerationDurationOnly' } else { 'GenerationDurationAndKnownTokenLowerBound' }
        if ($GenerationSeconds -ge 60 -or $knownWeightedLowerBound -ge 8000) {
            $workloadClass = 'VeryHeavy'; $baseSeconds = 38
        } elseif ($knownWeightedLowerBound -ge 3000) {
            $workloadClass = 'Heavy'; $baseSeconds = 25
        } else {
            $workloadClass = 'Moderate'; $baseSeconds = 12
        }
        $reason = ('Token usage {0}; conservative classification using duration and any known token lower bound' -f $tokenUsageStatus)
        $workAssessment = if ($tokenUsageStatus -eq 'Unavailable') { 'DurationOnlyConservative' } else { 'DurationAndKnownTokenLowerBoundConservative' }
    }

    # A run of heavy jobs needs progressively longer transitions, but the timer
    # remains bounded. The intent is to soften abrupt consecutive load changes,
    # not to drive the laptop all the way back to idle temperature between calls.
    if ($workloadClass -in @('Heavy','VeryHeavy')) {
        $streakIncrement = [Math]::Min(3,$ConsecutiveHeavyRuns)
        $streakSeconds = $streakIncrement * 4
    } else {
        $streakSeconds = 0
    }
    $policySeconds = [int][Math]::Min(50,($baseSeconds + $streakSeconds))
    $effectiveSeconds = [int][Math]::Max($policySeconds,$RequestedIdleMinimumSeconds)

    $trustedTemperature = $false
    if ($TelemetryStatus -eq 'Validated') {
        $trustedTemperature = ($null -ne $CpuTemperatureC -or $null -ne $GpuTemperatureC)
        if (-not $trustedTemperature) {
            throw 'TelemetryStatus=Validated requires at least one qualified CPU/GPU temperature reading.'
        }
        $highObserved = (($null -ne $CpuTemperatureC -and [double]$CpuTemperatureC -ge 90) -or
                         ($null -ne $GpuTemperatureC -and [double]$GpuTemperatureC -ge 85))
        if ($highObserved) {
            $effectiveSeconds = [int][Math]::Min(60,[Math]::Max($effectiveSeconds,45))
            $reason += '; qualified high-temperature observation'
        }
    }

    return [pscustomobject]@{
        SchemaVersion = 1
        PolicyId = 'WorkloadAwareThermalPacing_v1'
        WorkloadClass = $workloadClass
        WorkloadAssessment = $workAssessment
        WorkloadIndexBasis = $workloadIndexBasis
        WorkloadIndex = [Math]::Round($workIndex,3)
        GenerationSeconds = [Math]::Round($GenerationSeconds,2)
        PromptTokens = if ($promptKnown) { [int]$PromptTokens } else { $null }
        CompletionTokens = if ($completionKnown) { [int]$CompletionTokens } else { $null }
        TokenUsageStatus = $tokenUsageStatus
        WeightedTokenWork = if ($tokenUsageStatus -eq 'Complete') { [Math]::Round($weightedTokens,1) } else { $null }
        KnownWeightedTokenLowerBound = if ($tokenUsageStatus -eq 'Complete') { [Math]::Round($weightedTokens,1) } elseif ($tokenUsageStatus -eq 'Partial') { [Math]::Round($knownWeightedLowerBound,1) } else { $null }
        ConsecutiveHeavyRunsBeforeThisRun = $ConsecutiveHeavyRuns
        BaseIntervalSeconds = $baseSeconds
        ConsecutiveHeavyAdditionSeconds = $streakSeconds
        RequestedIdleMinimumSeconds = $RequestedIdleMinimumSeconds
        EffectiveIdleSeconds = $effectiveSeconds
        TelemetryStatus = $TelemetryStatus
        TrustedTemperatureObserved = $trustedTemperature
        CpuTemperatureC = if ($trustedTemperature) { $CpuTemperatureC } else { $null }
        GpuTemperatureC = if ($trustedTemperature) { $GpuTemperatureC } else { $null }
        FanRpm = if ($trustedTemperature) { $FanRpm } else { $null }
        Reason = $reason
        Intent = 'Bounded load-transition pacing; not a target-temperature cooldown.'
    }
}
function Wait-LocalAIThermalPacing {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)]$Decision,
        [string]$Label = 'LocalAI generation'
    )
    $seconds = [int]$Decision.EffectiveIdleSeconds
    if ($seconds -le 0) {
        return [pscustomobject]@{RequestedSeconds=0;ActualSeconds=0;Status='Skipped';StartedAt=$null;CompletedAt=$null}
    }

    $start = [DateTimeOffset]::Now
    Write-Host ('Thermal pacing after {0}: {1}s | workload={2} | telemetry={3}. This is a bounded transition, not a deep cool-down.' -f $Label,$seconds,$Decision.WorkloadClass,$Decision.TelemetryStatus) -ForegroundColor DarkYellow
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    while ($watch.Elapsed.TotalSeconds -lt $seconds) {
        $remaining = [int][Math]::Ceiling($seconds - $watch.Elapsed.TotalSeconds)
        if ($remaining -le 5 -or ($remaining % 10) -eq 0) {
            Write-Host ('  Transition interval remaining: {0}s' -f $remaining) -ForegroundColor DarkGray
        }
        Start-Sleep -Seconds ([int][Math]::Min(5,$remaining))
    }
    $watch.Stop()
    return [pscustomobject]@{
        RequestedSeconds = $seconds
        ActualSeconds = [Math]::Round($watch.Elapsed.TotalSeconds,2)
        Status = 'Completed'
        StartedAt = $start.ToString('o')
        CompletedAt = [DateTimeOffset]::Now.ToString('o')
    }
}
```

### `Config\Benchmarks\ExecutionCampaign\ExecutionCampaign_v0.5.json`
```json
{
  "SchemaVersion": 1,
  "CampaignId": "LocalAI_Execution_Campaign_v0.5",
  "CampaignVersion": "0.5.0",
  "Status": "Staged_NotApproved",
  "Purpose": "Integrated standalone-model, matched-pipeline and controller evidence campaign. Serial, checkpointed, review-gated and failure-isolated.",
  "ExecutionPolicy": {
    "ConcurrentGenerations": 1,
    "FreshRequestPerJob": true,
    "CheckpointAfterEachJob": true,
    "AppendOnlyRunEvidence": true,
    "ContinueApprovedLanes": true,
    "DefaultQueueDisposition": "ContinueApprovedLanes",
    "ProcessorMaximumPerformanceCeilingPercent": 80,
    "RestoreExactPriorProcessorCeiling": true,
    "UnloadAtRuntimeOrContextBoundary": true,
    "DoNotModifyInstalledGenerationProfiles": true,
    "DoNotModifyExternalPle": true,
    "DoNotRouteRustingStrataThroughKoboldRuntimeManager": true,
    "NoAutomaticSemanticPromotion": true,
    "HumanReviewRequired": true
  },
  "Statuses": [
    "PilotPending",
    "Approved",
    "HeldForRepair",
    "Rejected",
    "Queued",
    "Running",
    "Completed",
    "Interrupted",
    "CompletedWithWarnings"
  ],
  "ContextPlanner": {
    "Method": "Runtime tokenizer plus reserved template allowance; confirm against actual usage.prompt_tokens from each pilot.",
    "TokenizerRequired": true,
    "PromptTemplateReserveTokens": 384,
    "SafetyMarginTokens": 192,
    "PreserveSceneMaxTokens": true,
    "NeverClampOutputBudget": true,
    "UnavailableTokenizerAction": "Hold cell; do not use character estimate as exact token count.",
    "Qwen36SupportedContextTiers": [
      4096
    ],
    "Qwen4SupportedContextTiers": [
      4096
    ],
    "KoboldSupportedContextTiers": [
      2048,
      3072,
      4096,
      6144
    ]
  },
  "QwenModels": [
    {
      "ModelId": "Qwen3.6-35B-A3B-UD-Q2_K_XL",
      "RuntimeId": "RustingStrata-1.8.9-Vulkan",
      "ExpectedFileName": "Qwen3.6-35B-A3B-UD-Q2_K_XL.gguf",
      "ModelSha256": "96b9c0af5c77a4ecaabe3983175112b5ece763261c1ece12b2494b692a70dad7",
      "RuntimeRelativePath": "Applications\\Other\\RustingStrata\\v1.8.9\\rustingstrata.exe",
      "RuntimeSha256": "a5947afc4747dee51e3dd86ab2dfbcb212ec3aba84a6e8c799a03814d6ae38a6",
      "Port": 8081,
      "RuntimeGate": "Qwen36RustingStrata189Gate.json",
      "StateFile": "Qwen36RustingStrata189Server.json",
      "QualifiedStatus": "TechnicalPilotEntryPassed",
      "BaselinePreset": {
        "Id": "QWEN36-THINK-BASE",
        "Parameters": {
          "temperature": 1,
          "top_p": 0.95,
          "top_k": 20,
          "min_p": 0,
          "presence_penalty": 1.5,
          "repetition_penalty": 1,
          "enable_thinking": true
        }
      },
      "CompoundPresets": [
        {
          "Id": "Q36-SPEC-A-REASONING",
          "Parameters": {
            "temperature": 0.7,
            "top_p": 0.95,
            "top_k": 40,
            "min_p": 0.02,
            "presence_penalty": 0.8,
            "repetition_penalty": 1.05,
            "enable_thinking": true
          },
          "ProbeScene": "BM-SYNTH-001"
        },
        {
          "Id": "Q36-SPEC-B-WRITING",
          "Parameters": {
            "temperature": 1.05,
            "top_p": 0.97,
            "top_k": 40,
            "min_p": 0.03,
            "presence_penalty": 0.2,
            "repetition_penalty": 1.05,
            "enable_thinking": true
          },
          "ProbeScene": "BM-WRITE-001"
        },
        {
          "Id": "Q36-SPEC-C-FOCUSED",
          "Parameters": {
            "temperature": 0.45,
            "top_p": 0.9,
            "top_k": 30,
            "min_p": 0,
            "presence_penalty": 0.2,
            "repetition_penalty": 1.02,
            "enable_thinking": true
          },
          "ProbeScene": "BM-SEMANTIC-001"
        }
      ]
    },
    {
      "ModelId": "Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS",
      "RuntimeId": "RustingStrata-1.8.9-Vulkan",
      "ExpectedFirstShard": "Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS-00001-of-00002.gguf",
      "ExpectedSecondShard": "Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS-00002-of-00002.gguf",
      "FirstShardBytes": 15537914080,
      "FirstShardSha256": "f16bc2bd2fec98d1b9157920e7d02cd7aa7aa5f6d7fa950d97e5a02ca3ec1a8c",
      "PlePath": "E:\\RAG\\Qwen4-35B-A3B-ngram-Q8_0.gguf_file",
      "PleBytes": 21760487616,
      "PleSha256": "537fac733dd303202d4d13e517fd27eb0726b4e6452a45ae6540fa5db067ba0e",
      "RuntimeRelativePath": "Applications\\Other\\RustingStrata\\v1.8.9\\rustingstrata.exe",
      "RuntimeSha256": "a5947afc4747dee51e3dd86ab2dfbcb212ec3aba84a6e8c799a03814d6ae38a6",
      "Port": 8081,
      "InitialContextTokens": 4096,
      "KvCache": "q8",
      "CpuThreads": 4,
      "ParallelRequests": 1,
      "PleRows": "disk",
      "QualifiedStatus": "UnqualifiedOnTarget",
      "BaselinePreset": {
        "Id": "SWIFTQWEN4-THINK-BASE",
        "Parameters": {
          "temperature": 1,
          "top_p": 0.95,
          "top_k": 20,
          "min_p": 0,
          "presence_penalty": 0,
          "repetition_penalty": 1,
          "enable_thinking": true,
          "reasoning_effort": "high"
        }
      },
      "CompoundPresets": [
        {
          "Id": "Q4-SPEC-A-REASONING",
          "Parameters": {
            "temperature": 0.7,
            "top_p": 0.95,
            "top_k": 40,
            "min_p": 0.02,
            "presence_penalty": 0,
            "repetition_penalty": 1.05,
            "enable_thinking": true,
            "reasoning_effort": "high"
          },
          "ProbeScene": "BM-SYNTH-001"
        },
        {
          "Id": "Q4-SPEC-B-WRITING",
          "Parameters": {
            "temperature": 1.05,
            "top_p": 0.97,
            "top_k": 40,
            "min_p": 0.03,
            "presence_penalty": 0,
            "repetition_penalty": 1.05,
            "enable_thinking": true,
            "reasoning_effort": "high"
          },
          "ProbeScene": "BM-WRITE-001"
        },
        {
          "Id": "Q4-SPEC-C-FOCUSED",
          "Parameters": {
            "temperature": 0.45,
            "top_p": 0.9,
            "top_k": 30,
            "min_p": 0,
            "presence_penalty": 0,
            "repetition_penalty": 1.02,
            "enable_thinking": true,
            "reasoning_effort": "high"
          },
          "ProbeScene": "BM-SEMANTIC-001"
        }
      ],
      "Notes": "PLE is a read-only external dependency. Qwen4 lane remains blocked until exact two-shard/PLE/runtime validation, visible 3-repeat API smoke, explicit unload and exact PID stop complete."
    }
  ],
  "QwenScenes": [
    {
      "BenchmarkId": "BM-CHRON-001",
      "SceneFile": "Scenes\\BM-CHRON-001.json",
      "MaxTokens": 1400
    },
    {
      "BenchmarkId": "BM-SYNTH-001",
      "SceneFile": "Scenes\\BM-SYNTH-001.json",
      "MaxTokens": 1100
    },
    {
      "BenchmarkId": "BM-WRITE-001",
      "SceneFile": "Scenes\\BM-WRITE-001.json",
      "MaxTokens": 1500
    },
    {
      "BenchmarkId": "BM-SEMANTIC-001",
      "SceneFile": "Scenes\\BM-SEMANTIC-001.json",
      "MaxTokens": 1200
    }
  ],
  "QwenPilot": {
    "RequestsPerModel": 7,
    "BaselineScenes": [
      "BM-CHRON-001",
      "BM-SYNTH-001",
      "BM-WRITE-001",
      "BM-SEMANTIC-001"
    ],
    "CompoundProbes": [
      {
        "PresetIndex": 0,
        "SceneId": "BM-SYNTH-001"
      },
      {
        "PresetIndex": 1,
        "SceneId": "BM-WRITE-001"
      },
      {
        "PresetIndex": 2,
        "SceneId": "BM-SEMANTIC-001"
      }
    ],
    "FullQueueRequestsPerModel": 48,
    "FullQueueFormula": "4 scenes x (1 baseline + 3 compound presets) x 3 independent repetitions",
    "ReusablePilotRecords": [
      "Four baseline scene records only; exact model/runtime/API/scene/prompt/template/context/output/thinking/sampler/runner identity required."
    ],
    "CompoundProbeDisposition": "Pilot-only evidence. Do not count toward full repeated matrix."
  },
  "LegacyModels": [
    {
      "ModelId": "Gemma-4-26B-A4B",
      "ProfileId": "Gemma-4-26B-A4B",
      "Role": "Evidence synthesis/adjudication",
      "ContextTokens": 3072,
      "PrimaryScene": "BM-SYNTH-001",
      "PrimaryConditions": [
        {
          "Id": "GEMMA-T05",
          "temperature": 0.5,
          "top_p": 0.95,
          "top_k": 64
        },
        {
          "Id": "GEMMA-T07",
          "temperature": 0.7,
          "top_p": 0.95,
          "top_k": 64
        },
        {
          "Id": "GEMMA-T10-BASE",
          "temperature": 1,
          "top_p": 0.95,
          "top_k": 64
        },
        {
          "Id": "GEMMA-T12",
          "temperature": 1.2,
          "top_p": 0.95,
          "top_k": 64
        }
      ],
      "PrimaryRepetitions": 3,
      "CrossValidationScene": "BM-SEMANTIC-001",
      "CrossValidationConditions": [
        "GEMMA-T10-BASE",
        "USER_SELECTED_REPEATABLE_WINNER"
      ],
      "CrossValidationRepetitions": 3,
      "CoreCount": 18
    },
    {
      "ModelId": "Phi-4-mini-instruct",
      "ProfileId": "Phi-4-mini-instruct",
      "Role": "Bounded claim audit",
      "ContextTokens": 3072,
      "PrimaryScene": "BM-AUDIT-001",
      "PrimaryConditions": [
        {
          "Id": "PHI-T00-BASE",
          "temperature": 0,
          "top_p": 0.95,
          "top_k": 20,
          "rep_pen": 1,
          "presence_penalty": 1.5
        },
        {
          "Id": "PHI-T02",
          "temperature": 0.2,
          "top_p": 0.95,
          "top_k": 20,
          "rep_pen": 1,
          "presence_penalty": 1.5
        },
        {
          "Id": "PHI-T04",
          "temperature": 0.4,
          "top_p": 0.95,
          "top_k": 20,
          "rep_pen": 1,
          "presence_penalty": 1.5
        }
      ],
      "PrimaryRepetitions": 3,
      "CrossValidationScene": "BM-SEMANTIC-001",
      "CrossValidationConditions": [
        "PHI-T00-BASE",
        "USER_SELECTED_REPEATABLE_WINNER"
      ],
      "CrossValidationRepetitions": 3,
      "CoreCount": 15
    },
    {
      "ModelId": "Nemotron-3-Nano-4B",
      "ProfileId": "Nemotron-3-Nano-4B",
      "Role": "Narrow event chronology extraction",
      "ContextTokens": 3072,
      "PrimaryScene": "BM-CHRON-001",
      "PrimaryConditions": [
        {
          "Id": "NEMO-N1-BASE",
          "temperature": 1,
          "top_p": 1,
          "top_k": 20,
          "rep_pen": 1,
          "presence_penalty": 1.5
        },
        {
          "Id": "NEMO-N4-SPECB",
          "temperature": 0.3,
          "top_p": 0.9,
          "top_k": 40,
          "rep_pen": 1.05,
          "presence_penalty": 0.5
        }
      ],
      "PrimaryRepetitions": 3,
      "ConditionalFollowups": [
        {
          "Id": "NEMO-N4-T10",
          "temperature": 1,
          "top_p": 0.9,
          "top_k": 40,
          "rep_pen": 1.05,
          "presence_penalty": 0.5
        },
        {
          "Id": "NEMO-N4-P10",
          "temperature": 0.3,
          "top_p": 1,
          "top_k": 40,
          "rep_pen": 1.05,
          "presence_penalty": 0.5
        }
      ],
      "ConditionalRepetitions": 3,
      "CoreCount": 6,
      "ConditionalCount": 6,
      "ConditionalGate": "Only release after three N4 and three N1 core outputs are complete and individually reviewed; N4 must be repeatably superior without hard provenance/constraint failure.",
      "N1SourceRunId": "20261224_004325_680_eb1249f7",
      "N1SourcePresetId": "N1-HighTopP",
      "ThinkingModeRequested": "ON per source record; not applied or verified by this KoboldCpp runner.",
      "ThinkingModeControlStatus": "Unverified; current KoboldCpp launcher does not expose a verified Jinja-thinking control."
    },
    {
      "ModelId": "DeepSeek-R1-Distill-Llama-8B-Uncensored",
      "ProfileId": "DeepSeek-R1-Distill-Llama-8B-Uncensored",
      "Role": "Extracted reasoning_content trace only",
      "ContextTokens": 4096,
      "PrimaryScene": "BM-TRACE-001",
      "PrimaryConditions": [
        {
          "Id": "DEEPSEEK-TRACE-BASE",
          "temperature": 0.6,
          "top_p": 0.95
        }
      ],
      "PrimaryRepetitions": 3,
      "TraceOnly": true,
      "RequiredReasoningSource": "API message reasoning_content field",
      "CoreCount": 3
    }
  ],
  "LegacyBatch": {
    "CoreCount": 42,
    "ConditionalCount": 6,
    "PlannedCoreBreakdown": {
      "Gemma": 18,
      "Phi": 15,
      "Nemotron": 6,
      "DeepSeekTrace": 3
    },
    "RunSequence": "Serial by exact model; each model/context group is unloaded or safely switched before the next.",
    "CrossValidationReleaseGate": "Gemma/Phi winner selected only after human review of primary ladder; no automated promotion."
  },
  "PipelineSet": {
    "CampaignId": "Matched_MultiModel_Support_Pilot_v0160",
    "ManifestPath": "Config\\Benchmarks\\Pipelines\\Matched_MultiModel_Support_Pilot_v0160.json",
    "RunnerPath": "Launcher\\Modules\\PipelineRunner\\run.ps1",
    "ExecutionModel": "Existing matched pipeline runner; one pipeline generation at a time; checkpoint/resume/replication in its campaign state."
  },
  "ControllerSet": {
    "Status": "After evidence-producing sets",
    "Tasks": [
      "Choose only among model/runtime/role/preset combinations with a passing exact qualification record.",
      "Task decomposition against an unchanged obligation ledger.",
      "Evidence selection and provenance check against the same bounded candidate set.",
      "Recovery action selection compared with deterministic rules.",
      "Revise only unstarted stages; never hot-swap an active generation."
    ],
    "DecisionCandidates": [
      "DeterministicRules",
      "Qwen3.6",
      "SenseNova-Decision-4B only after independent AMD/runtime qualification"
    ]
  },
  "Output": {
    "RunRoot": "Logs\\Benchmarks\\ExecutionCampaign",
    "QueueState": "Launcher\\State\\ExecutionCampaign_v0.5.json",
    "AppendOnlyIndex": "Logs\\Benchmarks\\ExecutionCampaign\\RunIndex.jsonl",
    "ReviewRoot": "Logs\\Benchmarks\\ExecutionCampaign\\Reviews"
  },
  "Standalone18Recovery": {
    "Status": "BlockedMissingAuthority",
    "DeclaredRequestCount": 18,
    "RecoveredJobs": 0,
    "SourceRequirement": "Exact authoritative original standalone-18 definition",
    "ProhibitedSubstitutes": [
      "Matched_MultiModel_Support_Pilot_v0160 18-cell campaign",
      "Any newly reconstructed 18-request batch"
    ],
    "QueueRelease": false
  },
  "ComponentEconomy": {
    "SourcePack": "NextBenchmarkBatch Role Qualification Pack v0.1.0",
    "SourceScenePaths": {
      "BM-TRACK-001": "AutomatedUploads/NextBenchmarkBatch/LocalAI/Config/Benchmarks/Standalone/Scenes/BM-TRACK-001.json",
      "BM-DISTILL-001": "AutomatedUploads/NextBenchmarkBatch/LocalAI/Config/Benchmarks/Standalone/Scenes/BM-DISTILL-001.json",
      "BM-ROUTE-001": "AutomatedUploads/NextBenchmarkBatch/LocalAI/Config/Benchmarks/Standalone/Scenes/BM-ROUTE-001.json"
    },
    "Lanes": [
      {
        "ComponentId": "BM-TRACK-001",
        "Phase": "BM_TRACK_PILOT",
        "SceneId": "BM-TRACK-001",
        "Status": "PilotPending",
        "ExecutionKind": "ModelGeneration",
        "InitialRunsPerCandidate": 1,
        "Candidates": [
          {
            "ModelId": "Phi-4-mini-instruct",
            "PresetId": "PHI-T00-BASE",
            "Parameters": {
              "temperature": 0,
              "top_p": 0.95,
              "top_k": 20,
              "rep_pen": 1,
              "presence_penalty": 1.5
            },
            "InitialStatus": "Queued"
          },
          {
            "ModelId": "Nemotron-3-Nano-4B",
            "PresetId": "NEMO-N1-BASE",
            "Parameters": {
              "temperature": 1,
              "top_p": 1,
              "top_k": 20,
              "rep_pen": 1,
              "presence_penalty": 1.5
            },
            "InitialStatus": "Queued",
            "ThinkingMode": "Unverified_NotApplied"
          }
        ],
        "RepeatGate": "Only if exactly one candidate passes every hard gate: three fresh same-condition repetitions. If both fail, hold the role; do not soften the scene."
      },
      {
        "ComponentId": "BM-DISTILL-001",
        "Phase": "BM_DISTILL_PACKET",
        "SceneId": "BM-DISTILL-001",
        "Status": "IMPLEMENTED_NOT_TARGET_VERIFIED",
        "ExecutionKind": "ModelGeneration",
        "CandidateModelIds": [
          "Phi-4-mini-instruct",
          "Nemotron-3-Nano-4B"
        ],
        "ReleaseGate": "Select one helper only after BM-TRACK-001 evidence is reviewed; the selected helper packet must pass deterministic checks and human semantic review before the paired direct/assisted Gemma comparator is released.",
        "WordLimit": 160,
        "RequiredConstraintIds": [
          "C01",
          "C02",
          "C03",
          "C04",
          "C05",
          "C06",
          "C07"
        ],
        "RequiredSourceIds": [
          "F01",
          "F02",
          "F03",
          "F04",
          "F05",
          "F06",
          "F07",
          "F08",
          "F09",
          "F10",
          "F11",
          "F12"
        ],
        "RequiredTogether": [
          "F05",
          "F06"
        ],
        "PreserveUnknownClockOffset": true,
        "DoNotInferRootCauseOrResolution": true,
        "NoRebootOrResetOrER5Switch": true,
        "Comparison": {
          "DirectModelId": "Gemma-4-26B-A4B",
          "AssistedModelId": "Gemma-4-26B-A4B",
          "SameProfile": true,
          "SameRequestedOutputTokens": 700,
          "SameContextTokens": 3072,
          "DirectReceives": "Full original source and identical task",
          "AssistedReceives": "Only compact helper packet and identical task",
          "TrackHelperAndDownstreamTokensSeparately": true,
          "RequiresActualRuntimeTokenizerCounts": true,
          "NoOutputBudgetReduction": true,
          "SemanticPromotion": "HeldForHumanReview",
          "ContinuationSceneId": "BM-DISTILL-CONTINUATION-001",
          "ContextTokens": 3072,
          "SafetyMarginTokens": 192,
          "GemmaPresetId": "GEMMA-T10-BASE",
          "DirectInputMode": "Full authoritative source and C01-C07 constraints plus the fixed continuation task.",
          "AssistedInputMode": "Validated compact packet plus the identical continuation task and source-ID reference only; original source is not repeated.",
          "ContextFitPolicy": "Preflight both exact rendered prompts with the target tokenizer. Both must fit context 3072 plus max_tokens 700 and safety margin 192. If either fails, hold both and dispatch neither.",
          "RequiredPacketHumanReview": true,
          "RequiredFinalHumanReview": true
        },
        "OutcomeSchema": {
          "MeasurementSource": "KoboldCpp runtime tokenizer on the exact OpenAI message arrays using the loaded model profile and chat-template policy.",
          "RequiredFields": [
            "DirectDownstreamPromptTokens",
            "AssistedDownstreamPromptTokens",
            "DownstreamPromptTokensSaved",
            "DownstreamPromptReductionPercent",
            "DirectDownstreamContextHeadroomTokens",
            "AssistedDownstreamContextHeadroomTokens",
            "MaximumStageContextRequiredTokens",
            "HardObligationCoverage",
            "SourceIdCoverage",
            "UncertaintyRetention",
            "HelperWorkCorrectness",
            "DownstreamReDerivationRequired",
            "DownstreamHelperWorkRepeated",
            "DownstreamCompletionTokensDirect",
            "DownstreamCompletionTokensAssisted",
            "RepairAndVerificationTokens",
            "WholeRoutePromptTokens",
            "WholeRouteCompletionTokens",
            "FinalQualityDisposition",
            "ContextReliefDisposition",
            "WorkloadReliefDisposition",
            "HelperPromptTokens",
            "HelperCompletionTokens",
            "HandoffBytes",
            "HandoffSHA256",
            "OmittedButRequiredInformation",
            "OmittedButAllowedInformation",
            "StageSwitchCountObserved",
            "LatencySeconds",
            "ResourceTelemetryStatus"
          ],
          "ContextReliefRule": "Token reduction is evidence only. A material win requires correct final output plus full hard-obligation, source-ID and uncertainty retention and human review.",
          "WorkloadReliefRule": "A win requires correct helper work, no downstream re-derivation/repetition, complete obligations/provenance/uncertainties and non-inferior final quality.",
          "QualityCostRule": "Quality improvement at additional cost is not an efficiency win.",
          "UnknownHandling": "Missing API usage, stage-switch or resource telemetry remains null/unknown, never zero or inferred."
        },
        "ExecutionPath": {
          "PacketPhase": "BM_DISTILL_PACKET",
          "PacketGate": "C01-C07, F01-F12, F05/F06 together, 160-word ceiling, unknown clock offset, no root cause/resolution, permitted 10:00-10:20 action.",
          "PacketApproval": "Deterministic PASS plus individual human semantic APPROVE with non-empty review comment.",
          "ContinuationPhase": "BM_DISTILL_GEMMA_COMPARE",
          "PairJobs": [
            "GEMMA-DISTILL-DIRECT",
            "GEMMA-DISTILL-ASSISTED"
          ],
          "PairRelease": "Only after one selected packet passes deterministic checks and receives human semantic approval.",
          "PairContext": "Exact 3072 context and 700 output tokens; both arms tokenizer-preflighted before dispatch; either-arm fit failure holds both.",
          "Outcome": "Append-only paired result with exact tokenizer counts, headroom, helper cost and separate human-gated relief dispositions."
        },
        "CandidateSelectionGate": "Both TRACK candidates completed and individually reviewed; selected helper passed TRACK and has at least one completed, human-approved v0.5 primary-scene role-evidence RunId.",
        "CIQualification": {
          "WorkflowRunId": 51832661855,
          "WorkflowHead": "1ba2540f2fb66a8b6c7c96856df690585900f521",
          "CampaignDiagnostics": "40/40 PASS",
          "TargetInstallation": "NOT_PERFORMED",
          "SemanticRuns": "NOT_PERFORMED",
          "QueueRelease": "NOT_AUTHORIZED"
        }
      },
      {
        "ComponentId": "BM-ROUTE-001",
        "Phase": "BM_ROUTE_FIXTURE",
        "SceneId": "BM-ROUTE-001",
        "Status": "SyntheticPilotPending",
        "ExecutionKind": "DeterministicFixture",
        "ModelRegistryQualification": false,
        "GenerativeCalls": 0,
        "Cases": [
          {
            "PresetId": "ROUTE-SCENARIO-A",
            "Scenario": "A",
            "ExpectedRoute": [
              "DISTILL-4B",
              "AUDIT-26B"
            ]
          },
          {
            "PresetId": "ROUTE-SCENARIO-B",
            "Scenario": "B",
            "ExpectedRoute": [
              "AUDIT-26B"
            ]
          }
        ],
        "EvidenceStatus": "SyntheticControllerFixtureOnly"
      }
    ],
    "Metrics": {
      "ContextRelief": "Requires actual rendered prompt token counts from the runtime tokenizer; compare direct versus assisted downstream prompt tokens and preserve exact output allowance.",
      "WorkloadRelief": "Requires verified task obligation coverage, helper cost, downstream tokens and no reconstruction/repair of omitted obligations.",
      "ProvenancePreservation": "Require source IDs and hard constraints to survive distillation; token reduction alone is not a pass.",
      "SpeculativeAndRefinementLanes": {
        "SchemaVersion": 1,
        "Policy": {
          "QueueRelease": "Each speculative/refinement lane starts HeldForReview and requires a separate explicit release action with rationale.",
          "Generation": "One generation at a time; exact scene output caps are retained; no automatic retry or output-budget reduction.",
          "Promotion": "No preset is promoted from one sample, preflight, token rate, valid JSON or completion status. Human semantic review and repeated role-specific benefit are required.",
          "FailureIsolation": "A speculative-lane failure must not hold unrelated core, Qwen, component or pipeline jobs; shared model/runtime ownership failures may hold dependent same-model jobs."
        },
        "Gemma": {
          "G0G5ArchivedMatchedPair": {
            "PairId": "GEMMA-G0-G5-ARCHIVED-MATCHED-BM-SYNTH-001",
            "EvidencePath": "Config\\Benchmarks\\ExecutionCampaign\\SpeculativeEvidence\\GEMMA-G0-G5-MATCHED-BM-SYNTH-001.json",
            "EvidenceGitBlobSHA": "4cd4ed80db10c6b23c2b79925134cf0d4ba91072",
            "ControlRunId": "20261224_004326_026_a3cfc19f",
            "ControlArchivePath": "AutomatedUploads/Logs/Benchmarks/StandaloneModel/20261224_004326_026_a3cfc19f_Gemma-4-26B-A4B_BM-SYNTH-001_G0-Observed.json",
            "ControlGitBlobSHA": "e807cab888f7a0a04099479fd1de628cdeb20a96",
            "CandidateRunId": "20261224_004326_039_4285db40",
            "CandidateArchivePath": "AutomatedUploads/Logs/Benchmarks/StandaloneModel/20261224_004326_039_4285db40_Gemma-4-26B-A4B_BM-SYNTH-001_G5-Speculative-B.json",
            "CandidateGitBlobSHA": "dc2b76a5632fb125612c4cff064b1a3b018f95d3",
            "ModelId": "Gemma-4-26B-A4B",
            "SceneId": "BM-SYNTH-001",
            "SceneSHA256": "d625082938297d02a0f3d76d277bac1dc92609933d49a4dcdf199c315ce40d63",
            "ModelProfileSHA256": "be5ed8381f376696a60b2f8f72ede112542106e7bda78a7d2a93635b6c77e959",
            "LaunchProfileId": "CONTROL-CTX3072",
            "LaunchProfileSHA256": "ac4304fe0d7326a79ae0f3927b43dc42deddc596d528477d59ad32c3a7201ec1",
            "ContextTokens": 3072,
            "HistoricalOutputAllowance": 2048,
            "CurrentSceneMaxTokens": 1100,
            "OutputAllowanceMatchesCurrentScene": false,
            "ControlPresetId": "G0-Observed",
            "ControlParameters": {
              "temperature": 1,
              "top_p": 0.95,
              "top_k": 64
            },
            "CandidatePresetId": "G5-Speculative-B",
            "CandidateParameters": {
              "temperature": 0.5,
              "top_p": 0.9,
              "top_k": 40
            },
            "InitialReviewStatus": "PENDING_HUMAN_REVIEW",
            "ArchivedRepetitionsPerCondition": 1,
            "RepeatabilityStatus": "NOT_ESTABLISHED",
            "PromotionAllowed": false,
            "CreateGenerationJobs": false,
            "ReRunArchivedConditions": false
          },
          "G4Viability": {
            "ComponentId": "GEMMA-SPEC-REFINE-001",
            "Phase": "GEMMA_G4_VIABILITY_3072",
            "ModelId": "Gemma-4-26B-A4B",
            "SceneId": "BM-SYNTH-001",
            "PresetId": "G4-Speculative-A",
            "Parameters": {
              "temperature": 1.2,
              "top_p": 0.98,
              "top_k": 80
            },
            "ContextTokens": 3072,
            "UseSceneMaxTokens": true,
            "CurrentSceneMaxTokens": 1100,
            "MaximumGenerationAttempts": 1,
            "InitialStatus": "HeldForReview",
            "RequireExplicitRelease": true,
            "RequireReleaseRationale": true,
            "RequireSemanticReviewAfterRun": true,
            "AutomaticQueueRelease": false,
            "AutomaticRetry": false,
            "PromotionAllowed": false,
            "PreviousRunId": "20261224_004326_033_99299601",
            "PreviousArchivePath": "AutomatedUploads/Logs/Benchmarks/StandaloneModel/20261224_004326_033_99299601_Gemma-4-26B-A4B_BM-SYNTH-001_G4-Speculative-A.json",
            "PreviousArchiveGitBlobSHA": "a6b0e481f91649e8a52d3dfe06fd382c4ed64e0d",
            "PreviousContextTokens": 6144,
            "PreviousOutputAllowance": 2048,
            "PreviousLaunchProfileId": "SPEC-A-CTX6144",
            "MatchToG0G5Context": false,
            "Purpose": "One-shot high-exploration viability retest at exact context 3072 and current BM-SYNTH-001 MaxTokens=1100; a viability sample, not a three-repetition qualification."
          }
        },
        "Qwen36DProposalOnly": {
          "ProposalId": "Q36-SPEC-D-NUCLEUS-REFINEMENT",
          "ModelId": "Qwen3.6-35B-A3B-UD-Q2_K_XL",
          "Status": "PROPOSAL_ONLY_AWAITING_PM_REVIEW",
          "BasedOnPresetId": "Q36-SPEC-C-FOCUSED",
          "Parameters": {
            "temperature": 0.45,
            "top_p": 0.95,
            "top_k": 30,
            "min_p": 0,
            "presence_penalty": 0.2,
            "repetition_penalty": 1.02
          },
          "ThinkingMode": "ON",
          "ContextTokens": 4096,
          "OutputBudgetPolicy": "Preserve each existing scene MaxTokens unchanged.",
          "SingleFactorDelta": "Only top_p changes versus Q36-SPEC-C-FOCUSED (0.90 to 0.95); all other sampler values are held fixed.",
          "Rationale": "A later one-factor refinement to test whether the focused profile's nucleus cutoff is overly restrictive. It is not a first-wave pilot preset.",
          "ActivationGate": "Requires PM/reviewer approval and review of the Qwen3.6 baseline plus first-wave A/B/C pilot. Create no job until separately approved.",
          "Qwen4Proposal": "None; Qwen4 remains independently unqualified for semantic entry.",
          "NoJobCreated": true,
          "NoQueueRelease": true,
          "NoPresetPromotion": true
        }
      }
    },
    "QueueIsolation": "Component pilot holds/failures do not hold unrelated legacy, Qwen, or pipeline lanes."
  },
  "KestrelDirectComparator": {
    "ComponentId": "KESTREL-DIRECT-GEMMA-001",
    "CampaignId": "Kestrel_Direct_Single_Gemma_v0170",
    "Phase": "KESTREL_DIRECT_GEMMA",
    "PipelineId": "Pilot_Kestrel_GemmaDirect_v0170",
    "PipelineDefinitionPath": "Config\\Pipelines\\Pilot_Kestrel_GemmaDirect_v0170.json",
    "ControlPipelineId": "Pilot_Kestrel_GemmaControl_v0160",
    "SourceInputPath": "Documentation\\Benchmarks\\Kestrel_Shelf_Benchmark_Council_Input_v0.10.2.txt",
    "AuthoritativeFactsPath": "Documentation\\Benchmarks\\Kestrel_Shelf_Authoritative_Facts_v0.10.2.4.txt",
    "CalculationPlanPath": "Examples\\KestrelShelf_Benchmark_CalculationPlan_v1.json",
    "ModelId": "Gemma-4-26B-A4B",
    "ModelProfileId": "Gemma-4-26B-A4B",
    "GenerationPreset": "Creative-Exploratory",
    "StageCount": 1,
    "FinalOutputStageId": "gemma_direct_kestrel_scene",
    "RequestedMaxTokens": 1500,
    "MinimumOutputTokens": 800,
    "RuntimeContextTokens": 4096,
    "SafetyMarginTokens": 256,
    "ExactTokenizerPreflight": true,
    "StrictFullOutputBudget": true,
    "NoAutomaticOutputBudgetReduction": true,
    "NoAutomaticContextFallback": true,
    "MaximumRuns": 1,
    "InitialStatus": "HeldForReview",
    "AutomaticQueueRelease": false,
    "SemanticReviewRequired": true,
    "PromotionRequiresPMReview": true,
    "ReadinessGate": "Exact source/facts/calculation/control contract identity; one Gemma stage; exact applied 4096 context; exact tokenizer prompt plus 1500 output plus 256 safety fits. Any failure blocks dispatch."
  }
}
```

### `Config\InferenceRuntimes\Qwen35RuntimeRegistry.json`
```json
{
  "RegistryId": "Qwen35_Inference_Runtime_Registry",
  "SchemaVersion": 1,
  "CreatedAt": "2026-12-25",
  "ExecutionPolicy": {
    "ConcurrentGenerations": 1,
    "RuntimeManagerIsolation": true,
    "DoNotMoveModelFiles": true,
    "DoNotCopyExternalPle": true
  },
  "Models": [
    {
      "ModelId": "Qwen3.6-35B-A3B-UD-Q2_K_XL",
      "ExpectedFileName": "Qwen3.6-35B-A3B-UD-Q2_K_XL.gguf",
      "KnownSha256": "96b9c0af5c77a4ecaabe3983175112b5ece763261c1ece12b2494b692a70dad7",
      "ModelFormat": "GGUF",
      "Quantization": "UD-Q2_K_XL",
      "RuntimeCandidates": [
        {
          "RuntimeId": "RustingStrata-1.8.8-Vulkan",
          "RuntimeVersion": "1.8.8",
          "Backend": "Vulkan",
          "ExecutableRelativePath": "Applications\\Other\\RustingStrata\\v1.8.8\\rustingstrata.exe",
          "ExpectedSha256": "7f9540076886255edeb8fc82a15295bb688ce1fd23b2cc4015673e353f1d4e5a",
          "QualificationStatus": "UnqualifiedOnTarget",
          "TargetGpu": "AMD Radeon RX 6600M / gfx1032",
          "CandidateRole": "Primary Qwen3.6 runtime candidate; no local compatibility or performance claim"
        },
        {
          "RuntimeId": "RustingStrata-1.8.9-Vulkan",
          "RuntimeVersion": "1.8.9",
          "Backend": "Vulkan",
          "ExecutableRelativePath": "Applications\\Other\\RustingStrata\\v1.8.9\\rustingstrata.exe",
          "ExpectedSha256": "a5947afc4747dee51e3dd86ab2dfbcb212ec3aba84a6e8c799a03814d6ae38a6",
          "QualificationStatus": "UnqualifiedOnTarget",
          "TargetGpu": "AMD Radeon RX 6600M / gfx1032",
          "CandidateRole": "Preferred Qwen-family runtime candidate pending target preflight and API verification; retain v1.8.8 as the known-good lifecycle baseline."
        },
        {
          "RuntimeId": "llama.cpp-b13515-Vulkan",
          "RuntimeVersion": "b13515",
          "Backend": "Vulkan",
          "ExecutableRelativePath": "Applications\\Other\\llama.cpp\\b13515-vulkan",
          "ExpectedSha256": "89b93b9db7e98e1f4d91530cfb7f9ffcbc3119a7a7c4f8ef984eb9127564effa",
          "QualificationStatus": "UnqualifiedOnTarget",
          "CandidateRole": "Pinned historical Vulkan comparison/fallback; package ZIP SHA-256"
        },
        {
          "RuntimeId": "RustingStrata-main-1b0149cd6fa2-Vulkan-RDNA2-Experimental",
          "RuntimeVersion": "main-1b0149cd",
          "Backend": "Vulkan",
          "ExecutableRelativePath": "Applications\\Other\\RustingStrata\\Experimental\\main-1b0149cd\\rustingstrata.exe",
          "ExpectedSha256": "",
          "BuildManifestRelativePath": "Applications\\Other\\RustingStrata\\Experimental\\main-1b0149cd\\localai-build-manifest.json",
          "SourceRepository": "https://github.com/RustingStudio/RustingStrata",
          "SourceCommit": "1b0149cd6fa264df2d0ae3a5901c792becca262a",
          "RequiredEnvironment": [
            {
              "Name": "STRATA_VK_GEMMI_SINGLE",
              "Value": "1"
            }
          ],
          "QualificationStatus": "UnqualifiedOnTarget",
          "TargetGpu": "AMD Radeon RX 6600M / gfx1032",
          "CandidateRole": "Experimental Windows source build pinned to a RustingStrata commit containing the opt-in RDNA2 single-buffered Vulkan GEMMI path; not hardware-qualified."
        },
        {
          "RuntimeId": "llama.cpp-b13689-Vulkan",
          "RuntimeVersion": "b13689",
          "Backend": "Vulkan",
          "PackageUrl": "https://github.com/ggml-org/llama.cpp/releases/download/b13689/llama-b13689-bin-win-vulkan-x64.zip",
          "PackageBytes": 31168276,
          "ExecutableRelativePath": "Applications\\Other\\llama.cpp\\b13689-vulkan",
          "ExpectedSha256": "3511cbf8e60bcaa85bc11d5ad52ac5f1524992f76ff96f260975c1d8215c00f5",
          "QualificationStatus": "UnqualifiedOnTarget",
          "TargetGpu": "AMD Radeon RX 6600M / gfx1032",
          "CandidateRole": "Latest b-series pre-release optional Vulkan comparison as of 2026-12-24; release change is not Qwen/AMD-specific and no performance improvement is claimed."
        }
      ],
      "TechnicalEntryProfile": {
        "ContextTokens": 4096,
        "CpuThreads": 4,
        "ApiPort": 8081,
        "ApiBind": "127.0.0.1",
        "Thinking": "Off only for the exact-output technical smoke; enabled for semantic/role tests",
        "SmokeRepetitions": 3,
        "SmokeMaxTokens": 96,
        "SmokeExpectedFinishReason": "stop",
        "SmokeRequiresExactVisibleContent": true
      },
      "SemanticEntryProfile": {
        "PresetId": "QWEN36-THINK-BASE",
        "Temperature": 1,
        "TopP": 0.95,
        "TopK": 20,
        "MinP": 0,
        "PresencePenalty": 1.5,
        "RepetitionPenalty": 1,
        "Thinking": "On/default",
        "ContextTokens": 4096,
        "Status": "Staged; semantic wave gated on technical qualification"
      }
    },
    {
      "ModelId": "Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS",
      "ExpectedFirstShard": "Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS-00001-of-00002.gguf",
      "ExpectedSecondShardLink": "Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS-00002-of-00002.gguf",
      "KnownFirstShardSizeBytes": 15537914080,
      "KnownFirstShardSha256": "f16bc2bd2fec98d1b9157920e7d02cd7aa7aa5f6d7fa950d97e5a02ca3ec1a8c",
      "PleSourcePath": "E:\\RAG\\Qwen4-35B-A3B-ngram-Q8_0.gguf_file",
      "PleSizeBytes": 21760487616,
      "PleSha256": "537fac733dd303202d4d13e517fd27eb0726b4e6452a45ae6540fa5db067ba0e",
      "ModelFormat": "Split GGUF plus external Q8_0 PLE",
      "Runtime": {
        "RuntimeId": "PolyStrata-v0.2.20-poly.16-AMD-HIP",
        "SourceVersion": "v0.2.20-poly.16",
        "SourceCommit": "bb3381bda362cfac82dd15ae5ff791f95672f9ce",
        "SourceRelativePath": "Applications\\Other\\PolyStrata\\v0.2.20-poly.16",
        "ModelConfigFile": "strata-qwen4-gsq-swift-iq3_xxs.json",
        "ModelName": "qwen4-gsq-swift-iq3_xxs",
        "ApiPort": 8082,
        "BenchmarkMaxTokens": 128,
        "BenchmarkPromptTokens": [
          1024,
          4096
        ],
        "InitialSafeProfile": {
          "ContextTokens": 8192,
          "KvCache": "q8_0",
          "CpuThreads": 4,
          "VramReserveGiB": 1,
          "HostExpertCacheGiB": 4,
          "ConversationCache": "off",
          "Mtp": "upstream default on",
          "QualificationStatus": "UnqualifiedOnTarget"
        }
      },
      "SemanticEntryProfile": {
        "PresetId": "SWIFTQWEN4-THINK-BASE",
        "Temperature": 1,
        "TopP": 0.95,
        "TopK": 20,
        "MinP": 0,
        "PresencePenalty": 0,
        "RepetitionPenalty": 1,
        "ReasoningEffort": "high",
        "Thinking": "On",
        "ContextTokens": 4096,
        "Status": "Staged; run only after RustingStrata 1.8.9 Qwen4 + exact Swift GGUF/PLE disk pilot, visible API smoke, unload and stop pass"
      },
      "RuntimeCandidates": [
        {
          "RuntimeId": "RustingStrata-1.8.9-Vulkan",
          "RuntimeVersion": "1.8.9",
          "Backend": "Vulkan",
          "ExecutableRelativePath": "Applications\\Other\\RustingStrata\\v1.8.9\\rustingstrata.exe",
          "ExpectedSha256": "a5947afc4747dee51e3dd86ab2dfbcb212ec3aba84a6e8c799a03814d6ae38a6",
          "ModelArguments": [
            "--ple",
            "E:\\RAG\\Qwen4-35B-A3B-ngram-Q8_0.gguf_file",
            "--ple-rows",
            "disk",
            "--ctx",
            "4096",
            "--kv",
            "q8",
            "--threads",
            "4",
            "--addr",
            "127.0.0.1:8081"
          ],
          "QualificationStatus": "UnqualifiedOnTarget",
          "TargetGpu": "AMD Radeon RX 6600M / gfx1032",
          "CandidateRole": "Preferred Qwen4 runtime candidate for a read-only external-PLE disk-mode pilot; exact Swift GGUF/PLE pairing and Windows AMD Vulkan load remain unverified."
        },
        {
          "RuntimeId": "PolyStrata-v0.2.20-poly.16-AMD-HIP",
          "RuntimeVersion": "0.2.20-poly.16",
          "Backend": "AMD HIP",
          "QualificationStatus": "UnqualifiedOnTarget",
          "TargetGpu": "AMD Radeon RX 6600M / gfx1032",
          "CandidateRole": "Existing staged comparison candidate; do not assume current Windows RDNA2 package covers gfx1032."
        }
      ],
      "RuntimeSelectionNote": "RustingStrata 1.8.9 is the preferred first Qwen4 feasibility runtime with --ple and --ple-rows disk at 4096 context, Q8 KV, four threads and one slot. PolyStrata v0.2.20-poly.16 is a separate staged comparison candidate; its current Windows AMD package coverage must be checked against gfx1032. The original Runtime block continues to describe the staged PolyStrata comparison settings.",
      "PreferredRuntimeId": "RustingStrata-1.8.9-Vulkan",
      "InitialPilotProfile": {
        "RuntimeId": "RustingStrata-1.8.9-Vulkan",
        "ContextTokens": 4096,
        "KvCache": "q8",
        "CpuThreads": 4,
        "ParallelRequests": 1,
        "PlePath": "E:\\RAG\\Qwen4-35B-A3B-ngram-Q8_0.gguf_file",
        "PleRows": "disk",
        "ApiBind": "127.0.0.1:8081",
        "QualificationStatus": "UnqualifiedOnTarget",
        "Notes": [
          "Preferred first technical feasibility candidate; must not load until both GGUF shards and external PLE are verified read-only.",
          "This is the technical load/smoke profile, not the later semantic context/preset winner.",
          "Do not copy, move, rename, replace, overwrite or modify the external PLE."
        ]
      }
    }
  ]
}
```

### `Tools\Qwen35RuntimeKit\Download_Qwen35_InferenceRuntimes.ps1`
```powershell
[CmdletBinding()]
param(
    [string]$WorkspaceRoot = '',
    [switch]$Qwen36Only,
    [switch]$LlamaCppB13689Only,
    [switch]$LlamaCppB13515Only,
    [switch]$RustingStrata189Only,
    [switch]$SkipLlamaCppNext,
    [switch]$SkipPolyStrataSource
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

function Resolve-WorkspaceRoot {
    param([string]$Candidate)
    if (-not [string]::IsNullOrWhiteSpace($Candidate) -and (Test-Path -LiteralPath (Join-Path $Candidate 'Config\Launcher.json') -PathType Leaf)) {
        return [System.IO.Path]::GetFullPath($Candidate)
    }
    $p = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..'))
    if (Test-Path -LiteralPath (Join-Path $p 'Config\Launcher.json') -PathType Leaf) { return $p }
    throw 'Could not locate LocalAI workspace from this script. Pass -WorkspaceRoot explicitly.'
}
function Get-Sha256 {
    param([string]$Path)
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}
function Get-GitBlobSha1 {
    <#
      Verify extracted PolyStrata text files using the same CRLF-to-LF rule as
      the ZIP-entry verifier. Only CRLF pairs are normalised; all other bytes
      (including BOMs, whitespace and encoding markers) remain significant.
    #>
    param([string]$Path)
    $bytes = [System.IO.File]::ReadAllBytes($Path)
    $normalisedBytes = Convert-CrlfToLfBytes -Bytes $bytes
    $header = [System.Text.Encoding]::ASCII.GetBytes(('blob {0}' -f $normalisedBytes.Length) + [char]0)
    $payload = New-Object byte[] ($header.Length + $normalisedBytes.Length)
    [Array]::Copy($header,0,$payload,0,$header.Length)
    [Array]::Copy($normalisedBytes,0,$payload,$header.Length,$normalisedBytes.Length)
    $sha = [System.Security.Cryptography.SHA1]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash($payload))).Replace('-','').ToLowerInvariant() }
    finally { $sha.Dispose() }
}
function Get-GitBlobSha1Raw {
    param([string]$Path)
    $bytes = [System.IO.File]::ReadAllBytes($Path)
    $header = [System.Text.Encoding]::ASCII.GetBytes(('blob {0}' -f $bytes.Length) + [char]0)
    $payload = New-Object byte[] ($header.Length + $bytes.Length)
    [Array]::Copy($header,0,$payload,0,$header.Length)
    [Array]::Copy($bytes,0,$payload,$header.Length,$bytes.Length)
    $sha = [System.Security.Cryptography.SHA1]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash($payload))).Replace('-','').ToLowerInvariant() }
    finally { $sha.Dispose() }
}
function Write-LogLine {
    param([string]$Message)
    $line = '{0}  {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message
    Add-Content -LiteralPath $script:LogFile -Value $line -Encoding UTF8
    Write-Host $Message
}
function Download-FileResumable {
    param(
        [Parameter(Mandatory=$true)][string]$Url,
        [Parameter(Mandatory=$true)][string]$Destination,
        [Parameter(Mandatory=$true)][string]$ExpectedSha256,
        [Parameter(Mandatory=$true)][Int64]$ExpectedBytes,
        [Parameter(Mandatory=$true)][string]$Label
    )
    $directory = Split-Path -Parent $Destination
    if (-not (Test-Path -LiteralPath $directory -PathType Container)) { New-Item -ItemType Directory -Path $directory -Force | Out-Null }
    if (Test-Path -LiteralPath $Destination -PathType Leaf) {
        $existing = Get-Item -LiteralPath $Destination
        if ($existing.Length -eq $ExpectedBytes -and (Get-Sha256 $Destination) -eq $ExpectedSha256.ToLowerInvariant()) {
            Write-LogLine ("Already installed and SHA-256 verified: {0}" -f $Label)
            return $Destination
        }
        $quarantine = $Destination + '.preexisting-' + (Get-Date -Format 'yyyyMMdd_HHmmss')
        Move-Item -LiteralPath $Destination -Destination $quarantine
        Write-LogLine ("Preserved non-matching existing file at: {0}" -f $quarantine)
    }
    $partial = $Destination + '.partial'
    if (Test-Path -LiteralPath $partial -PathType Leaf) {
        $partialLength = (Get-Item -LiteralPath $partial).Length
        if ($partialLength -eq $ExpectedBytes) {
            $partialHash = Get-Sha256 $partial
            if ($partialHash -eq $ExpectedSha256.ToLowerInvariant()) {
                Move-Item -LiteralPath $partial -Destination $Destination
                Write-LogLine ("Recovered a complete, already verified partial download: {0}" -f $Label)
                return $Destination
            }
            $badPartial = $partial + '.sha256-failed-' + (Get-Date -Format 'yyyyMMdd_HHmmss')
            Move-Item -LiteralPath $partial -Destination $badPartial
            Write-LogLine ("Preserved a complete partial with a SHA-256 mismatch: {0}" -f $badPartial)
        } elseif ($partialLength -gt $ExpectedBytes) {
            $badPartial = $partial + '.size-failed-' + (Get-Date -Format 'yyyyMMdd_HHmmss')
            Move-Item -LiteralPath $partial -Destination $badPartial
            Write-LogLine ("Preserved an oversized partial download: {0}" -f $badPartial)
        }
    }
    Write-LogLine ("Downloading {0}; resumable file: {1}" -f $Label, $partial)
    $curl = Get-Command 'curl.exe' -ErrorAction SilentlyContinue
    if (-not $curl) { throw 'curl.exe was not found. Windows 10/11 normally includes it; install a current Windows build or add curl.exe to PATH.' }
    $curlArgs = @('--location','--fail','--show-error','--retry','4','--retry-delay','3','--continue-at','-','--output',$partial,$Url)
    & $curl.Source @curlArgs
    if ($LASTEXITCODE -ne 0) {
        # curl can return HTTP 416 when a previous attempt completed the file but was interrupted before promotion.
        if ((Test-Path -LiteralPath $partial -PathType Leaf) -and (Get-Item -LiteralPath $partial).Length -eq $ExpectedBytes -and (Get-Sha256 $partial) -eq $ExpectedSha256.ToLowerInvariant()) {
            Move-Item -LiteralPath $partial -Destination $Destination
            Write-LogLine ("Recovered a complete, verified partial after curl exit {0}: {1}" -f $LASTEXITCODE,$Label)
            return $Destination
        }
        throw ("curl.exe failed for {0} (exit {1}). The .partial file was retained for resume." -f $Label,$LASTEXITCODE)
    }
    if (-not (Test-Path -LiteralPath $partial -PathType Leaf)) { throw ("Download did not create a file for {0}." -f $Label) }
    $length = (Get-Item -LiteralPath $partial).Length
    if ($length -ne $ExpectedBytes) {
        $bad = $partial + '.size-failed-' + (Get-Date -Format 'yyyyMMdd_HHmmss')
        Move-Item -LiteralPath $partial -Destination $bad
        throw ("Size mismatch for {0}: expected {1}, received {2}. File preserved as {3}." -f $Label,$ExpectedBytes,$length,$bad)
    }
    $hash = Get-Sha256 $partial
    if ($hash -ne $ExpectedSha256.ToLowerInvariant()) {
        $bad = $partial + '.sha256-failed-' + (Get-Date -Format 'yyyyMMdd_HHmmss')
        Move-Item -LiteralPath $partial -Destination $bad
        throw ("SHA-256 mismatch for {0}: expected {1}, received {2}. File preserved as {3}." -f $Label,$ExpectedSha256,$hash,$bad)
    }
    Move-Item -LiteralPath $partial -Destination $Destination
    Write-LogLine ("Verified {0}: {1} bytes, SHA-256 {2}" -f $Label,$length,$hash)
    return $Destination
}
function Install-ZipRuntime {
    param([string]$Archive,[string]$Destination,[string]$Version,[string]$Label,[string[]]$RequiredFiles)
    if (Test-Path -LiteralPath $Destination -PathType Container) {
        $marker = Join-Path $Destination 'localai-runtime-install.json'
        if (Test-Path -LiteralPath $marker -PathType Leaf) {
            try {
                $m = Get-Content -LiteralPath $marker -Raw -Encoding UTF8 | ConvertFrom-Json
                if ([string]$m.Version -eq $Version) {
                    $complete = $true
                    foreach ($required in $RequiredFiles) {
                        $leaf = Split-Path -Leaf $required
                        $found = Get-ChildItem -LiteralPath $Destination -Filter $leaf -File -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
                        if (-not $found) { $complete = $false }
                    }
                    if ($complete) { Write-LogLine ("Runtime already installed: {0} {1}" -f $Label,$Version); return }
                }
            } catch { }
        }
        $preserved = $Destination + '.preexisting-' + (Get-Date -Format 'yyyyMMdd_HHmmss')
        Move-Item -LiteralPath $Destination -Destination $preserved
        Write-LogLine ("Preserved existing runtime directory: {0}" -f $preserved)
    }
    $temp = $Destination + '.extracting-' + [Guid]::NewGuid().ToString('N')
    try {
        New-Item -ItemType Directory -Path $temp -Force | Out-Null
        Expand-Archive -LiteralPath $Archive -DestinationPath $temp -Force
        $foundRoot = $temp
        foreach ($required in $RequiredFiles) {
            $found = Get-ChildItem -LiteralPath $temp -Filter (Split-Path -Leaf $required) -File -Recurse | Select-Object -First 1
            if (-not $found) { throw ("{0} archive is missing expected file: {1}" -f $Label,$required) }
            $foundRoot = $found.Directory.FullName
            break
        }
        # Flatten the release's single top-level folder, if present.
        $children = @(Get-ChildItem -LiteralPath $temp -Force)
        if ($children.Count -eq 1 -and $children[0].PSIsContainer) { $sourceRoot = $children[0].FullName } else { $sourceRoot = $temp }
        New-Item -ItemType Directory -Path $Destination -Force | Out-Null
        foreach ($item in Get-ChildItem -LiteralPath $sourceRoot -Force) {
            Move-Item -LiteralPath $item.FullName -Destination $Destination
        }
        foreach ($required in $RequiredFiles) {
            if (-not (Test-Path -LiteralPath (Join-Path $Destination $required) -PathType Leaf)) {
                $leaf = Split-Path -Leaf $required
                $match = Get-ChildItem -LiteralPath $Destination -Filter $leaf -File -Recurse | Select-Object -First 1
                if (-not $match) { throw ("Extracted {0} is missing required executable: {1}" -f $Label,$required) }
            }
        }
        $manifest = [pscustomobject]@{Product=$Label;Version=$Version;InstalledAt=(Get-Date).ToString('o');Archive=(Split-Path -Leaf $Archive);ArchiveSha256=(Get-Sha256 $Archive);Source='Official GitHub release'}
        $manifest | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $Destination 'localai-runtime-install.json') -Encoding UTF8
        Write-LogLine ("Installed {0} {1} into {2}" -f $Label,$Version,$Destination)
    } finally {
        if (Test-Path -LiteralPath $temp -PathType Container) { Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue }
    }
}
function Get-GitBlobSha1FromBytes {
    param([byte[]]$Bytes)
    $header = [System.Text.Encoding]::ASCII.GetBytes(('blob {0}' -f $Bytes.Length))
    $memory = New-Object System.IO.MemoryStream
    $sha = [System.Security.Cryptography.SHA1]::Create()
    try {
        $memory.Write($header,0,$header.Length)
        $memory.WriteByte(0)
        $memory.Write($Bytes,0,$Bytes.Length)
        return ([BitConverter]::ToString($sha.ComputeHash($memory.ToArray()))).Replace('-','').ToLowerInvariant()
    } finally {
        $sha.Dispose()
        $memory.Dispose()
    }
}
function Convert-CrlfToLfBytes {
    <#
      Git stores text blobs with LF line endings. Some ZIP creation/download paths
      materialise Windows text files with CRLF. Normalise only CRLF pairs; do not
      alter any other byte, encoding marker, whitespace or file content.
    #>
    param([byte[]]$Bytes)
    $memory = New-Object System.IO.MemoryStream
    try {
        for ($i = 0; $i -lt $Bytes.Length; $i++) {
            if ($Bytes[$i] -eq 13 -and ($i + 1) -lt $Bytes.Length -and $Bytes[$i + 1] -eq 10) {
                $memory.WriteByte(10)
                $i++
            } else {
                $memory.WriteByte($Bytes[$i])
            }
        }
        return ,$memory.ToArray()
    } finally {
        $memory.Dispose()
    }
}
function Test-PolyStrataSourceArchive {
    [CmdletBinding()]
    param([string]$Archive,[hashtable]$ExpectedFiles)
    if (-not (Test-Path -LiteralPath $Archive -PathType Leaf)) {
        Write-LogLine ("PolyStrata verification: archive not found: {0}" -f $Archive)
        return $false
    }
    $zip = $null
    try {
        # Read ZIP entries directly. Expand-Archive was previously used here, but it
        # concealed the reason for a failed check and needlessly extracted the full tree.
        Add-Type -AssemblyName System.IO.Compression -ErrorAction Stop
        Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction Stop
        $zip = [System.IO.Compression.ZipFile]::OpenRead($Archive)
        $startEntry = $null
        foreach ($entry in $zip.Entries) {
            if ([string]$entry.FullName -match '(^|/)START-HERE\.bat$') { $startEntry = $entry; break }
        }
        if ($null -eq $startEntry) {
            Write-LogLine 'PolyStrata verification failed: ZIP has no START-HERE.bat entry.'
            return $false
        }
        $slash = ([string]$startEntry.FullName).LastIndexOf('/')
        $prefix = if ($slash -ge 0) { ([string]$startEntry.FullName).Substring(0,$slash + 1) } else { '' }
        Write-LogLine ("PolyStrata ZIP opened; root prefix: {0}" -f $prefix)
        foreach ($relative in $ExpectedFiles.Keys) {
            $entryName = $prefix + ([string]$relative).Replace('\','/')
            $entry = $zip.GetEntry($entryName)
            if ($null -eq $entry) {
                Write-LogLine ("PolyStrata verification failed: missing ZIP entry '{0}' (resolved from '{1}')." -f $entryName,$relative)
                return $false
            }
            $input = $entry.Open()
            $memory = New-Object System.IO.MemoryStream
            try {
                $input.CopyTo($memory)
                $bytes = $memory.ToArray()
            } finally {
                $memory.Dispose()
                $input.Dispose()
            }
            $rawBlob = Get-GitBlobSha1FromBytes -Bytes $bytes
            $normalizedBytes = Convert-CrlfToLfBytes -Bytes $bytes
            $actual = Get-GitBlobSha1FromBytes -Bytes $normalizedBytes
            $expected = [string]$ExpectedFiles[$relative]
            if ($actual -ne $expected) {
                Write-LogLine ("PolyStrata Git-blob mismatch: {0}; raw-bytes={1}; normalized-bytes={2}; expected={3}; normalized-actual={4}; raw-actual={5}" -f $relative,$bytes.Length,$normalizedBytes.Length,$expected,$actual,$rawBlob)
                return $false
            }
            if ($rawBlob -eq $expected) {
                Write-LogLine ("PolyStrata source verified: {0} ({1} bytes; exact Git blob {2})" -f $relative,$bytes.Length,$rawBlob)
            } else {
                Write-LogLine ("PolyStrata source verified: {0} ({1} raw bytes; {2} bytes after CRLF-to-LF normalisation; normalised Git blob {3}; raw Git blob {4})" -f $relative,$bytes.Length,$normalizedBytes.Length,$actual,$rawBlob)
            }
        }
        return $true
    } catch {
        Write-LogLine ("PolyStrata ZIP verification error: {0}" -f $_.Exception.Message)
        return $false
    } finally {
        if ($null -ne $zip) { $zip.Dispose() }
    }
}
$WorkspaceRoot = Resolve-WorkspaceRoot $WorkspaceRoot
if (-not [Environment]::Is64BitOperatingSystem) { throw 'These runtime packages target Windows x64 only.' }
$runtimeRoot = Join-Path $WorkspaceRoot 'Applications\Other'
$downloadRoot = Join-Path $WorkspaceRoot 'Downloads\Qwen35InferenceRuntimes'
$logRoot = Join-Path $WorkspaceRoot 'Logs\Downloads'
foreach ($path in @($runtimeRoot,$downloadRoot,$logRoot)) { if (-not (Test-Path -LiteralPath $path -PathType Container)) { New-Item -ItemType Directory -Path $path -Force | Out-Null } }
$script:LogFile = Join-Path $logRoot ('qwen35-runtime-download-{0}.log' -f (Get-Date -Format 'yyyyMMdd_HHmmss'))
try { Start-Transcript -Path ($script:LogFile + '.transcript.txt') -Force | Out-Null } catch { }

$downloadManifest = New-Object System.Collections.ArrayList
try {
    $selectedModes = @([bool]$Qwen36Only,[bool]$LlamaCppB13689Only,[bool]$LlamaCppB13515Only,[bool]$RustingStrata189Only)
    if (@($selectedModes | Where-Object { $_ }).Count -gt 1) { throw 'Choose one isolated downloader mode only.' }
    if ($RustingStrata189Only) {
        Write-Host 'Pinned RustingStrata v1.8.9 Windows x64 only. Existing v1.8.8 is preserved.' -ForegroundColor Cyan
        $rusting189 = [pscustomobject]@{
            Version='1.8.9'
            Url='https://github.com/RustingStudio/RustingStrata/releases/download/v1.8.9/rustingstrata-windows-x86_64.exe'
            Bytes=40129024
            Sha256='a5947afc4747dee51e3dd86ab2dfbcb212ec3aba84a6e8c799a03814d6ae38a6'
            Destination=(Join-Path $runtimeRoot 'RustingStrata\v1.8.9\rustingstrata.exe')
        }
        $null = Download-FileResumable -Url $rusting189.Url -Destination $rusting189.Destination -ExpectedSha256 $rusting189.Sha256 -ExpectedBytes $rusting189.Bytes -Label 'RustingStrata v1.8.9 Windows x64'
        [void]$downloadManifest.Add([pscustomobject]@{Product='RustingStrata';Version='1.8.9';Backend='Vulkan';Path=(Split-Path -Parent $rusting189.Destination);Sha256=$rusting189.Sha256;Role='Preferred Qwen-family runtime candidate; target preflight required; v1.8.8 remains untouched'})
        $manifestPath = Join-Path $runtimeRoot 'Qwen35RuntimeDownloads.json'
        $result = [pscustomobject]@{SchemaVersion=1;CreatedAt=(Get-Date).ToString('o');WorkspaceRoot=$WorkspaceRoot;Runtimes=@($downloadManifest.ToArray());ModelWeightsDownloaded=$false;RagFilesModified=$false;Notes=@('This isolated mode downloads only the official RustingStrata v1.8.9 Windows x64 executable. The v1.8.8 baseline is not modified or removed.','No llama.cpp, PolyStrata, model weights, Qwen4 PLE, KoboldCpp, Open WebUI or E:\\RAG files are changed.','SHA-256 and exact byte length are checked before the executable is accepted. Target Vulkan and model preflight must still pass before inference.') }
        $result | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $manifestPath -Encoding UTF8
        Write-LogLine ('RustingStrata v1.8.9 downloaded and SHA-256 verified: ' + $rusting189.Destination)
        Write-LogLine ('Manifest: ' + $manifestPath)
        return
    }
    if ($LlamaCppB13515Only) {
        Write-Host 'Pinned llama.cpp b13515 historical Vulkan baseline only.' -ForegroundColor Cyan
        $llama13515 = [pscustomobject]@{Version='b13515';Url='https://github.com/ggml-org/llama.cpp/releases/download/b13515/llama-b13515-bin-win-vulkan-x64.zip';Bytes=31044975;Sha256='89b93b9db7e98e1f4d91530cfb7f9ffcbc3119a7a7c4f8ef984eb9127564effa';Destination=(Join-Path $downloadRoot 'llama-b13515-win-vulkan-x64.zip');Install=(Join-Path $runtimeRoot 'llama.cpp\b13515-vulkan')}
        $file = Download-FileResumable -Url $llama13515.Url -Destination $llama13515.Destination -ExpectedSha256 $llama13515.Sha256 -ExpectedBytes $llama13515.Bytes -Label 'llama.cpp b13515 Windows x64 Vulkan'
        Install-ZipRuntime -Archive $file -Destination $llama13515.Install -Version 'b13515' -Label 'llama.cpp Vulkan x64' -RequiredFiles @('llama-bench.exe')
        [void]$downloadManifest.Add([pscustomobject]@{Product='llama.cpp';Version='b13515';Backend='Vulkan';Path=$llama13515.Install;Sha256=$llama13515.Sha256;Role='Pinned historical baseline'})
        $manifestPath = Join-Path $runtimeRoot 'Qwen35RuntimeDownloads.json'
        $result = [pscustomobject]@{SchemaVersion=1;CreatedAt=(Get-Date).ToString('o');WorkspaceRoot=$WorkspaceRoot;Runtimes=@($downloadManifest.ToArray());ModelWeightsDownloaded=$false;RagFilesModified=$false;Notes=@('This mode downloads only llama.cpp b13515 Windows Vulkan x64. No RustingStrata, later llama.cpp releases, PolyStrata, model weights or E:\RAG files are changed.')}
        $result | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $manifestPath -Encoding UTF8
        Write-LogLine ('llama.cpp b13515 installed and SHA-256 verified: ' + $llama13515.Install)
        Write-LogLine ('Manifest: ' + $manifestPath)
        return
    }
    if ($LlamaCppB13689Only) {
        Write-Host 'Optional llama.cpp b13689 Vulkan pre-release comparison only.' -ForegroundColor Cyan
        Write-Host 'This release is not being selected as an AMD/Qwen-specific improvement.' -ForegroundColor Yellow
        $llama13689 = [pscustomobject]@{Version='b13689';Url='https://github.com/ggml-org/llama.cpp/releases/download/b13689/llama-b13689-bin-win-vulkan-x64.zip';Bytes=31168276;Sha256='3511cbf8e60bcaa85bc11d5ad52ac5f1524992f76ff96f260975c1d8215c00f5';Destination=(Join-Path $downloadRoot 'llama-b13689-win-vulkan-x64.zip');Install=(Join-Path $runtimeRoot 'llama.cpp\b13689-vulkan')}
        $file = Download-FileResumable -Url $llama13689.Url -Destination $llama13689.Destination -ExpectedSha256 $llama13689.Sha256 -ExpectedBytes $llama13689.Bytes -Label 'llama.cpp b13689 Windows x64 Vulkan (optional pre-release comparison)'
        Install-ZipRuntime -Archive $file -Destination $llama13689.Install -Version 'b13689' -Label 'llama.cpp Vulkan x64' -RequiredFiles @('llama-bench.exe')
        [void]$downloadManifest.Add([pscustomobject]@{Product='llama.cpp';Version='b13689';Backend='Vulkan';Path=$llama13689.Install;Sha256=$llama13689.Sha256;Role='Optional latest b-series pre-release comparison; no AMD/Qwen-specific improvement claimed'})
        $manifestPath = Join-Path $runtimeRoot 'Qwen35RuntimeDownloads.json'
        $result = [pscustomobject]@{SchemaVersion=1;CreatedAt=(Get-Date).ToString('o');WorkspaceRoot=$WorkspaceRoot;Runtimes=@($downloadManifest.ToArray());ModelWeightsDownloaded=$false;RagFilesModified=$false;Notes=@('b13689 is an optional b-series pre-release published 2026-12-24. Its listed release change is not a Qwen/AMD-specific optimization.','This mode downloads only llama.cpp b13689 Windows Vulkan x64. No RustingStrata, older llama.cpp releases, PolyStrata, model weights or E:\RAG files are changed.')}
        $result | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $manifestPath -Encoding UTF8
        Write-LogLine ('llama.cpp b13689 installed and SHA-256 verified: ' + $llama13689.Install)
        Write-LogLine ('Manifest: ' + $manifestPath)
        return
    }
    Write-Host 'Qwen 35B inference runtime downloader v0.1.4' -ForegroundColor Cyan
    Write-Host ('LocalAI workspace: {0}' -f $WorkspaceRoot)
    Write-Host 'No model weights are downloaded. No files in E:\RAG are moved or modified.' -ForegroundColor DarkGray
    Write-Host 'Each package is checked against the official release SHA-256 before extraction.' -ForegroundColor DarkGray

    if (-not $Qwen36Only) {
        # llama.cpp b13515 is retained as the historical Vulkan baseline from the earlier kit.
        $llama13515 = [pscustomobject]@{Version='b13515';Url='https://github.com/ggml-org/llama.cpp/releases/download/b13515/llama-b13515-bin-win-vulkan-x64.zip';Bytes=31044975;Sha256='89b93b9db7e98e1f4d91530cfb7f9ffcbc3119a7a7c4f8ef984eb9127564effa';Destination=(Join-Path $downloadRoot 'llama-b13515-win-vulkan-x64.zip');Install=(Join-Path $runtimeRoot 'llama.cpp\b13515-vulkan')}
        $file = Download-FileResumable -Url $llama13515.Url -Destination $llama13515.Destination -ExpectedSha256 $llama13515.Sha256 -ExpectedBytes $llama13515.Bytes -Label 'llama.cpp b13515 Windows x64 Vulkan'
        Install-ZipRuntime -Archive $file -Destination $llama13515.Install -Version 'b13515' -Label 'llama.cpp Vulkan x64' -RequiredFiles @('llama-bench.exe')
        [void]$downloadManifest.Add([pscustomobject]@{Product='llama.cpp';Version='b13515';Backend='Vulkan';Path=$llama13515.Install;Sha256=$llama13515.Sha256;Role='Pinned historical baseline'})

        if (-not $SkipLlamaCppNext) {
        $llama13604 = [pscustomobject]@{Version='b13604';Url='https://github.com/ggml-org/llama.cpp/releases/download/b13604/llama-b13604-bin-win-vulkan-x64.zip';Bytes=31132407;Sha256='9abf9b95fa803fb9f8a716b9460283511e4ac590310b72685f8b80932af94e27';Destination=(Join-Path $downloadRoot 'llama-b13604-win-vulkan-x64.zip');Install=(Join-Path $runtimeRoot 'llama.cpp\b13604-vulkan')}
        $file = Download-FileResumable -Url $llama13604.Url -Destination $llama13604.Destination -ExpectedSha256 $llama13604.Sha256 -ExpectedBytes $llama13604.Bytes -Label 'llama.cpp b13604 Windows x64 Vulkan (newer pre-release comparison)'
        Install-ZipRuntime -Archive $file -Destination $llama13604.Install -Version 'b13604' -Label 'llama.cpp Vulkan x64' -RequiredFiles @('llama-bench.exe')
        [void]$downloadManifest.Add([pscustomobject]@{Product='llama.cpp';Version='b13604';Backend='Vulkan';Path=$llama13604.Install;Sha256=$llama13604.Sha256;Role='Newer pre-release comparison; not a replacement for b13515'})
        }
    }

    $rusting = [pscustomobject]@{Version='1.8.8';Url='https://github.com/RustingStudio/RustingStrata/releases/download/v1.8.8/rustingstrata-windows-x86_64.exe';Bytes=38588928;Sha256='7f9540076886255edeb8fc82a15295bb688ce1fd23b2cc4015673e353f1d4e5a';Destination=(Join-Path $runtimeRoot 'RustingStrata\v1.8.8\rustingstrata.exe')}
    $null = Download-FileResumable -Url $rusting.Url -Destination $rusting.Destination -ExpectedSha256 $rusting.Sha256 -ExpectedBytes $rusting.Bytes -Label 'RustingStrata v1.8.8 Windows x64'
    [void]$downloadManifest.Add([pscustomobject]@{Product='RustingStrata';Version='1.8.8';Backend='Vulkan (AMD unvalidated on gfx1032)';Path=(Split-Path -Parent $rusting.Destination);Sha256=$rusting.Sha256;Role='Qwen3.6 candidate; run hardware preflight before inference'})

    if (-not $Qwen36Only -and -not $SkipPolyStrataSource) {
        # Pin the source snapshot to the peeled immutable commit behind v0.2.20-poly.16.
        # GitHub does not publish a SHA-256 for source archives; we verify the commit-specific contents and record the ZIP hash.
        $polyTag = 'v0.2.20-poly.16'
        $polyCommit = 'bb3381bda362cfac82dd15ae5ff791f95672f9ce'
        $polyUrl = 'https://codeload.github.com/simplexai-labs/PolyStrata/zip/' + $polyCommit
        $polyZip = Join-Path $downloadRoot ('PolyStrata-' + $polyTag + '-' + $polyCommit.Substring(0,12) + '.zip')
        $partial = $polyZip + '.partial'
        $polyCritical = @{
            'START-HERE.bat'='ff9d44c58016430d2fb8512cdeef3a23df29f2ea'
            'terminal\setup.py'='e74a192bd31137c003978564eddf252124f6b98e'
            'docs\AMD_HIP.md'='00151e5d4ffd3a088866edfda28679acd2114b9e'
            'docs\models\qwen4.md'='e81cf3c3f993453ef1e9c331ac101f17686d38df'
            'polystrata.py'='0aae4f68437a912da6b9285395dda7b8bbc2e45f'
        }
        $archiveReady = $false
        if (Test-Path -LiteralPath $polyZip -PathType Leaf) {
            if (Test-PolyStrataSourceArchive -Archive $polyZip -ExpectedFiles $polyCritical) {
                $archiveReady = $true
                Write-LogLine 'Existing promoted PolyStrata ZIP passed commit-pinned verification; no download required.'
            } else {
                $badZip = $polyZip + '.verification-failed-' + (Get-Date -Format 'yyyyMMdd_HHmmss')
                Move-Item -LiteralPath $polyZip -Destination $badZip
                Write-LogLine ("Preserved an existing PolyStrata ZIP that failed verification: {0}" -f $badZip)
            }
        }
        if (-not $archiveReady) {
            if ((Test-Path -LiteralPath $partial -PathType Leaf) -and (Test-PolyStrataSourceArchive -Archive $partial -ExpectedFiles $polyCritical)) {
                Move-Item -LiteralPath $partial -Destination $polyZip
                $archiveReady = $true
                Write-LogLine 'Recovered a complete PolyStrata source archive from the resumable partial file after verifying its pinned source files.'
            }
        }
        if (-not $archiveReady) {
            Write-LogLine ("Downloading PolyStrata source snapshot {0} (commit-pinned; GitHub publishes no source-archive checksum)." -f $polyTag)
            $curl = Get-Command 'curl.exe' -ErrorAction SilentlyContinue
            if (-not $curl) { throw 'curl.exe was not found; cannot download PolyStrata source snapshot.' }
            & $curl.Source '--location' '--fail' '--show-error' '--retry' '4' '--retry-delay' '3' '--continue-at' '-' '--output' $partial $polyUrl
            if ($LASTEXITCODE -ne 0) {
                if (-not (Test-PolyStrataSourceArchive -Archive $partial -ExpectedFiles $polyCritical)) { throw ("PolyStrata source download failed (exit {0}); partial retained for resume." -f $LASTEXITCODE) }
                Write-LogLine 'curl returned non-zero after transfer, but the complete PolyStrata archive passed pinned source-file verification.'
            }
            if (-not (Test-PolyStrataSourceArchive -Archive $partial -ExpectedFiles $polyCritical)) { throw 'PolyStrata source archive failed commit-pinned content verification; partial retained.' }
            Move-Item -LiteralPath $partial -Destination $polyZip
            Write-LogLine 'Promoted fully verified PolyStrata partial archive to its canonical ZIP filename.'
        }
        $polyDestination = Join-Path $runtimeRoot ('PolyStrata\' + $polyTag)
        if (Test-Path -LiteralPath $polyDestination -PathType Container) {
            $marker = Join-Path $polyDestination 'localai-polystrata-source.json'
            $same = $false
            if (Test-Path -LiteralPath $marker -PathType Leaf) {
                try {
                    $pm = Get-Content -LiteralPath $marker -Raw -Encoding UTF8 | ConvertFrom-Json
                    $same = ([string]$pm.Commit -eq $polyCommit)
                    if ($same) {
                        foreach ($relative in $polyCritical.Keys) {
                            $criticalPath = Join-Path $polyDestination $relative
                            if (-not (Test-Path -LiteralPath $criticalPath -PathType Leaf) -or (Get-GitBlobSha1 $criticalPath) -ne [string]$polyCritical[$relative]) { $same = $false; break }
                        }
                    }
                } catch { $same = $false }
            }
            if (-not $same) {
                $preserved = $polyDestination + '.preexisting-' + (Get-Date -Format 'yyyyMMdd_HHmmss')
                Move-Item -LiteralPath $polyDestination -Destination $preserved
                Write-LogLine ("Preserved existing PolyStrata directory: {0}" -f $preserved)
            }
        }
        if (-not (Test-Path -LiteralPath $polyDestination -PathType Container)) {
            $temp = $polyDestination + '.extracting-' + [Guid]::NewGuid().ToString('N')
            try {
                New-Item -ItemType Directory -Path $temp -Force | Out-Null
                Expand-Archive -LiteralPath $polyZip -DestinationPath $temp -Force
                $start = Get-ChildItem -LiteralPath $temp -Filter 'START-HERE.bat' -File -Recurse | Select-Object -First 1
                if (-not $start) { throw 'Pinned PolyStrata source archive is missing START-HERE.bat.' }
                $sourceRoot = $start.Directory.FullName
                if (-not (Test-Path -LiteralPath (Join-Path $sourceRoot 'terminal\setup.py') -PathType Leaf)) { throw 'Pinned PolyStrata source archive is missing terminal\setup.py.' }
                New-Item -ItemType Directory -Path (Split-Path -Parent $polyDestination) -Force | Out-Null
                Move-Item -LiteralPath $sourceRoot -Destination $polyDestination
            } finally {
                if (Test-Path -LiteralPath $temp -PathType Container) { Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue }
            }
        }
        foreach ($relative in $polyCritical.Keys) {
            $criticalPath = Join-Path $polyDestination $relative
            if (-not (Test-Path -LiteralPath $criticalPath -PathType Leaf)) { throw ('PolyStrata source file is missing after extraction: ' + $relative) }
            $actual = Get-GitBlobSha1 $criticalPath
            $rawActual = Get-GitBlobSha1Raw $criticalPath
            if ($actual -ne [string]$polyCritical[$relative]) {
                throw ('PolyStrata extracted source Git-blob verification failed for {0}; expected {1}, normalized actual {2}, raw actual {3}. Only CRLF-to-LF normalization is allowed. The source folder was preserved for inspection.' -f $relative,$polyCritical[$relative],$actual,$rawActual)
            }
            if ($rawActual -eq [string]$polyCritical[$relative]) {
                Write-LogLine ("PolyStrata extracted source verified: {0} (exact Git blob {1})" -f $relative,$actual)
            } else {
                Write-LogLine ("PolyStrata extracted source verified: {0} (CRLF-only line-ending difference; normalized Git blob {1}; raw Git blob {2})" -f $relative,$actual,$rawActual)
            }
        }
        $sourceMarker = [pscustomobject]@{Product='PolyStrata';Version=$polyTag;Commit=$polyCommit;SourceUrl=$polyUrl;ArchiveSha256=(Get-Sha256 $polyZip);InstalledAt=(Get-Date).ToString('o');ChecksumNote='Immutable commit URL; critical source files are verified against Git blob SHA-1 after CRLF-to-LF normalization only. Raw ZIP SHA-256 is recorded. GitHub did not publish a source-archive SHA-256.'}
        $sourceMarker | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $polyDestination 'localai-polystrata-source.json') -Encoding UTF8
        [void]$downloadManifest.Add([pscustomobject]@{Product='PolyStrata';Version=$polyTag;Commit=$polyCommit;Backend='Windows AMD HIP source build required for strata-poly; gfx1032 is an unvalidated target';Path=$polyDestination;Sha256=$sourceMarker.ArchiveSha256;Role='Swift Qwen4 runtime source and model installer'})
    }

    if ($Qwen36Only) { Write-LogLine 'Qwen36Only mode: llama.cpp baselines and PolyStrata source were intentionally not downloaded.' }

    $manifestPath = Join-Path $runtimeRoot 'Qwen35RuntimeDownloads.json'
    $result = [pscustomobject]@{SchemaVersion=1;CreatedAt=(Get-Date).ToString('o');WorkspaceRoot=$WorkspaceRoot;Runtimes=@($downloadManifest.ToArray());ModelWeightsDownloaded=$false;RagFilesModified=$false;Notes=@('llama.cpp b13515 is pinned as the historical Vulkan baseline. b13604 is a separate newer pre-release comparison.','RustingStrata 1.8.8 is installed as an experimental AMD Vulkan candidate; gfx1032 is not listed as a validated GPU.','PolyStrata source is pinned to an immutable commit. Windows strata-poly for AMD is compiled locally by PolyStrata setup; that separate setup may download AMD TheRock wheels and requires VS2022 C++ Build Tools.','No model weights, PLE files, KoboldCpp files, Open WebUI files, OMEN Gaming Hub settings or E:\RAG files are changed by this downloader.')}
    $result | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $manifestPath -Encoding UTF8
    Write-LogLine ''
    Write-LogLine 'Runtime software download and verification completed.'
    Write-LogLine ('Manifest: {0}' -f $manifestPath)
    Write-LogLine 'Next: restart LocalAI and open Qwen 35B Inference and Runtime Benchmarks.'
    Write-LogLine 'The Swift Qwen4 HIP engine is not built by this downloader. Use the module setup option after confirming the model shard and E:\RAG PLE file.'
    return
} catch {
    Write-LogLine ('ERROR: ' + $_.Exception.Message)
    throw
} finally {
    try { Stop-Transcript | Out-Null } catch { }
}
```

### `Tools\Qwen35RuntimeKit\Build_RustingStrataExperimental.ps1`
```powershell
[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$WorkspaceRoot,
    [switch]$BuildApproved
)
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$SourceCommit = '1b0149cd6fa264df2d0ae3a5901c792becca262a'
$SourceUrl = 'https://github.com/RustingStudio/RustingStrata.git'
$RuntimeVersion = 'main-1b0149cd'
$SourceRelative = 'Downloads\Qwen35InferenceRuntimes\RustingStrata-main-1b0149cd-source'
$RuntimeRelative = 'Applications\Other\RustingStrata\Experimental\main-1b0149cd'
$OutputExeName = 'rustingstrata.exe'
$RequiredEnvName = 'STRATA_VK_GEMMI_SINGLE'
$RequiredEnvValue = '1'

$WorkspaceRoot = [System.IO.Path]::GetFullPath($WorkspaceRoot)
if (-not (Test-Path -LiteralPath (Join-Path $WorkspaceRoot 'Config\Launcher.json') -PathType Leaf)) {
    throw ('LocalAI workspace not found: ' + $WorkspaceRoot)
}
if (-not [Environment]::Is64BitOperatingSystem) { throw 'The experimental runtime build targets Windows x64 only.' }

$downloadRoot = Join-Path $WorkspaceRoot 'Downloads\Qwen35InferenceRuntimes'
$runtimeRoot = Join-Path $WorkspaceRoot $RuntimeRelative
$sourceRoot = Join-Path $WorkspaceRoot $SourceRelative
$logRoot = Join-Path $WorkspaceRoot 'Logs\Builds'
foreach ($directory in @($downloadRoot,$runtimeRoot,$logRoot)) {
    if (-not (Test-Path -LiteralPath $directory -PathType Container)) { New-Item -ItemType Directory -Path $directory -Force | Out-Null }
}
$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
$buildLog = Join-Path $logRoot ('RustingStrata_' + $RuntimeVersion + '_' + $stamp + '.log')
$transcript = $buildLog + '.transcript.txt'
try { Start-Transcript -Path $transcript -Force | Out-Null } catch { }

function Invoke-GitChecked {
    param([string[]]$GitArguments,[string]$Label)
    Write-Host ('Git: ' + $Label) -ForegroundColor DarkGray
    & git @GitArguments
    if ($LASTEXITCODE -ne 0) { throw ('Git failed (' + $LASTEXITCODE + '): ' + $Label) }
}
function Get-Hash {
    param([string]$Path)
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}
function Get-ToolVersion {
    param([string]$Tool,[string[]]$Arguments)
    $lines = @(& $Tool @Arguments 2>&1)
    if ($LASTEXITCODE -ne 0) { throw ($Tool + ' did not run successfully: ' + ($lines -join ' ')) }
    return (($lines -join ' ').Trim())
}

try {
    Write-Host ''
    Write-Host 'RUSTINGSTRATA EXPERIMENTAL WINDOWS SOURCE BUILD' -ForegroundColor Cyan
    Write-Host ('Pinned source: ' + $SourceCommit)
    Write-Host ('Runtime output: ' + (Join-Path $runtimeRoot $OutputExeName))
    Write-Host ('Build log: ' + $buildLog)
    Write-Host ''
    Write-Host 'This builds a separate experimental executable. It does not start inference or modify v1.8.8.' -ForegroundColor Yellow
    Write-Host 'It downloads the pinned RustingStrata source and Cargo dependencies. No Rust/MSVC toolchains are installed by this script.' -ForegroundColor Yellow

    $git = Get-Command git.exe -ErrorAction SilentlyContinue
    $cargo = Get-Command cargo.exe -ErrorAction SilentlyContinue
    $rustc = Get-Command rustc.exe -ErrorAction SilentlyContinue
    if (-not $git -or -not $cargo -or -not $rustc) {
        throw 'Missing build prerequisite. Install Git for Windows and Rust 1.95+ (rustc/cargo) yourself, then install Visual Studio 2022 C++ Build Tools. This script intentionally does not install toolchains or alter PATH.'
    }
    $rustVersion = Get-ToolVersion -Tool $rustc.Source -Arguments @('--version')
    $cargoVersion = Get-ToolVersion -Tool $cargo.Source -Arguments @('--version')
    $rustMatch = [regex]::Match($rustVersion,'rustc\s+(\d+\.\d+\.\d+)')
    if (-not $rustMatch.Success) { throw ('Could not parse rustc version: ' + $rustVersion) }
    $parsedRust = [Version]$rustMatch.Groups[1].Value
    if ($parsedRust -lt [Version]'1.95.0') { throw ('Rust 1.95 or newer is required. Found: ' + $rustVersion) }

    $programFilesX86 = [Environment]::GetFolderPath('ProgramFilesX86')
    $vswhere = Join-Path $programFilesX86 'Microsoft Visual Studio\Installer\vswhere.exe'
    if (-not (Test-Path -LiteralPath $vswhere -PathType Leaf)) { throw 'Visual Studio Installer vswhere.exe was not found. Install Visual Studio 2022 C++ Build Tools with the x64/x86 C++ tools workload; this script will not install it.' }
    $vsLines = @(& $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath)
    if ($LASTEXITCODE -ne 0 -or $vsLines.Count -lt 1 -or [string]::IsNullOrWhiteSpace([string]$vsLines[0])) {
        throw 'Visual Studio C++ x64/x86 Build Tools were not detected by vswhere. Install the C++ Build Tools workload first.'
    }
    $vsPath = [string]$vsLines[0]
    $vsDevCmd = Join-Path $vsPath 'Common7\Tools\VsDevCmd.bat'
    if (-not (Test-Path -LiteralPath $vsDevCmd -PathType Leaf)) { throw ('VsDevCmd.bat missing from detected Visual Studio installation: ' + $vsPath) }

    $os = Get-CimInstance Win32_OperatingSystem
    $freeRam = [Int64]$os.FreePhysicalMemory * 1KB
    if ($freeRam -lt 6GB) { throw ('Only {0:N2} GiB RAM is currently free. Close memory-heavy apps/models and retry when at least 6 GiB is free.' -f ($freeRam / 1GB)) }
    $rootDrive = [System.IO.Path]::GetPathRoot($WorkspaceRoot).TrimEnd('\').TrimEnd(':')
    $drive = Get-PSDrive -Name $rootDrive -ErrorAction Stop
    if ([Int64]$drive.Free -lt 12GB) { throw ('The {0}: drive has only {1:N2} GiB free. Allow at least 12 GiB for source, Cargo cache and build output.' -f $rootDrive,($drive.Free/1GB)) }

    $busy = @(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -match '^(koboldcpp|llama-server|llama-cli|rustingstrata|llama-bench)$' })
    if ($busy.Count -gt 0) {
        throw ('A potentially active inference/benchmark process was detected: ' + (($busy | ForEach-Object { $_.ProcessName + ' PID ' + $_.Id }) -join ', ') + '. Stop it through its owning runtime manager; this build script will not terminate processes.')
    }

    Write-Host ('Detected: ' + $rustVersion)
    Write-Host ('Detected: ' + $cargoVersion)
    Write-Host ('Detected Visual Studio C++ tools: ' + $vsPath)
    Write-Host ('Free RAM: {0:N2} GiB; free workspace drive: {1:N2} GiB' -f ($freeRam/1GB),($drive.Free/1GB))
    Write-Host 'The source and Rust crate dependencies may require a substantial download. Build concurrency is capped at four jobs.' -ForegroundColor Yellow
    if (-not $BuildApproved) {
        $approval = Read-Host 'Type BUILD to fetch pinned source/dependencies and compile this experimental runtime'
        if ($approval -cne 'BUILD') { Write-Host 'Build cancelled. No source download or compilation started.' -ForegroundColor Yellow; return }
    }

    if (-not (Test-Path -LiteralPath (Join-Path $sourceRoot '.git') -PathType Container)) {
        if (Test-Path -LiteralPath $sourceRoot) { throw ('Source path exists but is not a Git checkout. Preserve and inspect it; refusing to overwrite: ' + $sourceRoot) }
        New-Item -ItemType Directory -Path $sourceRoot -Force | Out-Null
        Invoke-GitChecked -GitArguments @('-C',$sourceRoot,'init') -Label 'initialize pinned source checkout'
        Invoke-GitChecked -GitArguments @('-C',$sourceRoot,'remote','add','origin',$SourceUrl) -Label 'set official source origin'
    } else {
        $origin = (& git -C $sourceRoot remote get-url origin 2>&1 | Out-String).Trim()
        if ($LASTEXITCODE -ne 0 -or $origin -notmatch 'RustingStudio/RustingStrata') { throw ('Existing source checkout has an unexpected Git origin: ' + $origin) }
        $dirty = @(& git -C $sourceRoot status --porcelain)
        if ($LASTEXITCODE -ne 0 -or $dirty.Count -gt 0) { throw 'Existing experimental source checkout is dirty. It was left untouched; inspect it before retrying.' }
    }
    Invoke-GitChecked -GitArguments @('-C',$sourceRoot,'fetch','--depth','1','origin',$SourceCommit) -Label ('fetch exact commit ' + $SourceCommit)
    Invoke-GitChecked -GitArguments @('-C',$sourceRoot,'checkout','--detach','FETCH_HEAD') -Label 'checkout detached pinned commit'
    $actualCommit = (& git -C $sourceRoot rev-parse HEAD 2>&1 | Out-String).Trim()
    if ($LASTEXITCODE -ne 0 -or $actualCommit -ne $SourceCommit) { throw ('Source commit mismatch. Expected ' + $SourceCommit + ', received ' + $actualCommit) }
    $dirtyAfterCheckout = @(& git -C $sourceRoot status --porcelain)
    if ($LASTEXITCODE -ne 0 -or $dirtyAfterCheckout.Count -gt 0) { throw 'Pinned source checkout is unexpectedly dirty.' }

    $cargoToml = Get-Content -LiteralPath (Join-Path $sourceRoot 'Cargo.toml') -Raw -Encoding UTF8
    if ($cargoToml -notmatch '(?m)^rust-version\s*=\s*"1\.95"') { throw 'Pinned source Cargo.toml no longer advertises the expected Rust 1.95 minimum.' }
    $vulkanSource = Get-Content -LiteralPath (Join-Path $sourceRoot 'src\vulkan\mod.rs') -Raw -Encoding UTF8
    if ($vulkanSource -notmatch 'STRATA_VK_GEMMI_SINGLE') { throw 'Pinned source does not contain the expected opt-in GEMMI single-buffer path.' }

    $cargoLock = Join-Path $sourceRoot 'Cargo.lock'
    if (-not (Test-Path -LiteralPath $cargoLock -PathType Leaf)) { throw 'Pinned source is missing Cargo.lock; refusing an unlocked dependency build.' }
    $buildCommand = '""' + $vsDevCmd + '" -no_logo -arch=x64 -host_arch=x64 && set CARGO_BUILD_JOBS=4 && cargo build --release --locked > "' + $buildLog + '" 2>&1"'
    Write-Host ''
    Write-Host 'Compiling pinned source with cargo build --release --locked (four jobs, below-normal priority).' -ForegroundColor Cyan
    Write-Host 'The build log will be retained even if compilation fails.' -ForegroundColor DarkGray
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $env:ComSpec
    $psi.Arguments = '/d /s /c ' + $buildCommand
    $psi.WorkingDirectory = $sourceRoot
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $false
    $process = [System.Diagnostics.Process]::Start($psi)
    try { $process.PriorityClass = [System.Diagnostics.ProcessPriorityClass]::BelowNormal } catch { }
    $lastShown = ''
    while (-not $process.HasExited) {
        Start-Sleep -Seconds 20
        if (Test-Path -LiteralPath $buildLog -PathType Leaf) {
            $tail = @(Get-Content -LiteralPath $buildLog -Tail 4 -ErrorAction SilentlyContinue)
            $tailText = $tail -join [Environment]::NewLine
            if (-not [string]::IsNullOrWhiteSpace($tailText) -and $tailText -ne $lastShown) {
                Write-Host ''
                Write-Host 'Build output (latest lines):' -ForegroundColor DarkGray
                $tail | ForEach-Object { Write-Host $_ }
                $lastShown = $tailText
            }
        }
        $process.Refresh()
    }
    $process.WaitForExit()
    if ($process.ExitCode -ne 0) {
        if (Test-Path -LiteralPath $buildLog -PathType Leaf) { Get-Content -LiteralPath $buildLog -Tail 60 | ForEach-Object { Write-Host $_ } }
        throw ('Cargo build failed with exit code ' + $process.ExitCode + '. Full log: ' + $buildLog)
    }

    $builtExe = Join-Path $sourceRoot 'target\release\rustingstrata.exe'
    if (-not (Test-Path -LiteralPath $builtExe -PathType Leaf)) { throw ('Cargo returned success but executable is missing: ' + $builtExe) }
    $builtHash = Get-Hash -Path $builtExe
    $runtimeExe = Join-Path $runtimeRoot $OutputExeName
    $tempExe = $runtimeExe + '.new-' + [Guid]::NewGuid().ToString('N')
    Copy-Item -LiteralPath $builtExe -Destination $tempExe -Force
    if ((Get-Hash -Path $tempExe) -ne $builtHash) { Remove-Item -LiteralPath $tempExe -Force -ErrorAction SilentlyContinue; throw 'Built executable copy SHA-256 mismatch; runtime destination was not changed.' }
    if (Test-Path -LiteralPath $runtimeExe -PathType Leaf) {
        $preserve = $runtimeExe + '.preexisting-' + (Get-Date -Format 'yyyyMMdd_HHmmss')
        Move-Item -LiteralPath $runtimeExe -Destination $preserve
        Write-Host ('Preserved previous experimental executable: ' + $preserve) -ForegroundColor Yellow
    }
    Move-Item -LiteralPath $tempExe -Destination $runtimeExe

    $manifest = [pscustomobject]@{
        SchemaVersion=1
        Product='RustingStrata experimental Vulkan source build'
        RuntimeVersion=$RuntimeVersion
        SourceRepository=$SourceUrl
        SourceCommit=$actualCommit
        SourceRelativePath=$SourceRelative
        BuiltAt=(Get-Date).ToString('o')
        BuildCommand='cargo build --release --locked'
        BuildJobs=4
        BuildPriority='BelowNormal best-effort'
        RustcVersion=$rustVersion
        CargoVersion=$cargoVersion
        VisualStudioInstallation=$vsPath
        VsDevCmdPath=$vsDevCmd
        ExecutableRelativePath=(Join-Path $RuntimeRelative $OutputExeName)
        ExecutableSha256=$builtHash
        RequiredEnvironment=@{STRATA_VK_GEMMI_SINGLE='1'}
        EnvironmentScope='Process-only for experimental runtime child; prior PowerShell process environment is restored immediately after process creation.'
        ExperimentalKernel='Opt-in single-buffered Vulkan GEMMI DP path; not enabled in stable v1.8.8.'
        BuildLog=$buildLog
        NoInferenceStarted=$true
    }
    $manifestPath = Join-Path $runtimeRoot 'localai-build-manifest.json'
    $manifest | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $manifestPath -Encoding UTF8
    Write-Host ''
    Write-Host 'EXPERIMENTAL RUSTINGSTRATA BUILD VERIFIED' -ForegroundColor Green
    Write-Host ('Source commit: ' + $actualCommit)
    Write-Host ('Executable SHA-256: ' + $builtHash)
    Write-Host ('Executable: ' + $runtimeExe)
    Write-Host ('Build manifest: ' + $manifestPath)
    Write-Host 'No model was loaded and no inference process was started.' -ForegroundColor Yellow
    Start-Sleep -Seconds 60
} catch {
    Write-Host ('EXPERIMENTAL BUILD FAILED: ' + $_.Exception.Message) -ForegroundColor Red
    Write-Host ('Build log: ' + $buildLog) -ForegroundColor DarkGray
    throw
} finally {
    try { Stop-Transcript | Out-Null } catch { }
}
```

