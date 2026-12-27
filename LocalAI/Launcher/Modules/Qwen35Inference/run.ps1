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
