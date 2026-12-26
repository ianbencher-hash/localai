[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$RepositoryRoot
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

if ($PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSVersion.Minor -ne 1) {
    throw ('Expected Windows PowerShell 5.1; found {0}.' -f $PSVersionTable.PSVersion)
}

$script:AssertionCount = 0
function Assert-TaskScaleTest {
    param([bool]$Condition,[string]$Message)
    $script:AssertionCount++
    if (-not $Condition) { throw ('ASSERTION FAILED: ' + $Message) }
}
function Assert-TaskScaleEqual {
    param($Actual,$Expected,[string]$Message)
    $script:AssertionCount++
    if ($Actual -ne $Expected) {
        throw ('ASSERTION FAILED: {0}. Expected=[{1}] Actual=[{2}]' -f $Message,$Expected,$Actual)
    }
}
function Add-TaskScaleEvent {
    param([string]$Value)
    [void]$global:MockEvents.Add($Value)
}
function Set-TaskScaleInput {
    param([string[]]$Values)
    $script:MockInput = New-Object System.Collections.Queue
    foreach ($value in $Values) { $script:MockInput.Enqueue([string]$value) }
}
function Reset-TaskScaleScenario {
    param([string[]]$Inputs)

    $logs = Join-Path $script:MockWorkspace 'Logs'
    if (Test-Path -LiteralPath $logs) { Remove-Item -LiteralPath $logs -Recurse -Force }
    New-Item -ItemType Directory -Path (Join-Path $logs 'Benchmarks\TaskScaleDrift') -Force | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $logs 'RuntimeManager') -Force | Out-Null

    $statePath = Join-Path $script:MockWorkspace 'Launcher\State\koboldcpp-port-5001.json'
    if (Test-Path -LiteralPath $statePath) { Remove-Item -LiteralPath $statePath -Force }
    $indexPath = Join-Path $script:MockWorkspace 'Config\Benchmarks\TaskScaleDrift\QualificationIndex.json'
    if (Test-Path -LiteralPath $indexPath) { Remove-Item -LiteralPath $indexPath -Force }

    $global:MockEvents = New-Object System.Collections.ArrayList
    $global:MockPid = 41000
    $global:MockAlive = $false
    $global:MockApiReady = $false
    $global:MockPortOwnerPid = 0
    $global:MockExePath = Join-Path $script:MockWorkspace 'Applications\KoboldCpp\koboldcpp-nocuda.exe'
    $global:MockManagerApiModelId = 'fixture-api-model'
    $global:MockPipelineApiModelId = 'fixture-api-model'
    $global:MockApiContextSize = 4096
    $global:MockProcessCreatedAt = [DateTime]::UtcNow
    $global:MockCreationSkewSeconds = 0
    $global:MockDetailsPidDelta = 0
    $global:MockWrongModel = $false
    $global:MockWrongContext = $false
    $global:MockStartFailure = $false
    $global:MockNoApiReady = $false
    $global:MockStopFailure = $false
    $global:MockForeignAtCleanup = $false
    $global:MockQualificationFailure = $false
    $global:MockAllowSleep = $false
    $global:MockStartCalls = 0
    $global:MockLaunchCalls = 0
    $global:MockStopCalls = 0
    $global:MockTurnPids = New-Object System.Collections.ArrayList
    $script:TaskScaleRuntimeStartAttempted = $false
    $script:TaskScaleCurrentRun = $null
    Set-TaskScaleInput -Values $Inputs
}

function New-TaskScaleExistingRuntime {
    param([bool]$Managed,[bool]$ForeignListener)
    $global:MockAlive = $true
    $global:MockApiReady = $true
    $global:MockPid = 42111
    $global:MockPortOwnerPid = if ($ForeignListener) { 49999 } else { $global:MockPid }
    $global:MockProcessCreatedAt = [DateTime]::UtcNow
    $global:MockExePath = Join-Path $script:MockWorkspace 'Applications\KoboldCpp\koboldcpp-nocuda.exe'
    $global:MockCommandLine = ('"{0}" --model "{1}"' -f $global:MockExePath,(Join-Path $script:MockWorkspace 'Models\GGUF\fixture.gguf'))
    $global:MockManagerApiModelId = 'fixture-api-model'
    $global:MockPipelineApiModelId = 'fixture-api-model'
    $fullModel = Join-Path $script:MockWorkspace 'Models\GGUF\fixture.gguf'
    $state = [ordered]@{
        ProcessId = $global:MockPid
        ManagedByLauncher = $Managed
        ModelFile = 'Models\GGUF\fixture.gguf'
        ContextSize = 4096
        Port = 5001
        StartedAt = $global:MockProcessCreatedAt.ToString('o')
    }
    $statePath = Join-Path $script:MockWorkspace 'Launcher\State\koboldcpp-port-5001.json'
    $state | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $statePath -Encoding UTF8
}

function Get-TaskScaleSavedRun {
    $folder = Join-Path $script:MockWorkspace 'Logs\Benchmarks\TaskScaleDrift'
    $file = Get-ChildItem -LiteralPath $folder -Filter '*.json' -File |
        Where-Object { $_.Name -notmatch '\.checkpoint\.json$' } |
        Sort-Object LastWriteTime -Descending |
        Select-Object -First 1
    if ($null -eq $file) { throw 'Expected synthetic qualification evidence JSON was not saved.' }
    return (Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8 | ConvertFrom-Json)
}

$script:MockWorkspace = Join-Path (Join-Path $env:TEMP ('LocalAI-TaskScaleRuntime-' + [Guid]::NewGuid().ToString('N'))) 'LocalAI'
New-Item -ItemType Directory -Path $script:MockWorkspace -Force | Out-Null

try {
    $sourceRoot = Join-Path $RepositoryRoot 'LocalAI'
    $copyPaths = @(
        'Launcher\Modules\TaskScaleDrift\run.ps1',
        'Launcher\Modules\RuntimeManager\run.ps1',
        'Launcher\Modules\KoboldCpp\run.ps1',
        'Launcher\Engine\PipelineEngine.ps1',
        'Launcher\Engine\Benchmarks\TaskScaleDriftUtilities.ps1',
        'Launcher\Engine\Compute\ThermalCooldownGate.ps1',
        'Config\Benchmarks\TaskScaleDrift\ExecutionPolicy.json',
        'Config\Benchmarks\TaskScaleDrift\Scenes\TaskScaleLadder.json',
        'Config\Benchmarks\TaskScaleDrift\Scenes\SequentialRpgDrift.json',
        'Config\Benchmarks\TaskScaleDrift\Scenes\RefusalCalibration.json'
    )
    foreach ($relative in $copyPaths) {
        $from = Join-Path $sourceRoot $relative
        if (-not (Test-Path -LiteralPath $from -PathType Leaf)) { throw ('Source dependency missing: ' + $relative) }
        $to = Join-Path $script:MockWorkspace $relative
        New-Item -ItemType Directory -Path (Split-Path -Parent $to) -Force | Out-Null
        Copy-Item -LiteralPath $from -Destination $to -Force
    }

    $directories = @(
        'Config\GenerationProfiles\KoboldCpp',
        'Config\ModelProfiles\KoboldCpp',
        'Models\GGUF',
        'Applications\KoboldCpp',
        'Launcher\State',
        'Launcher\Modules\TaskScaleDrift',
        'Launcher\Modules\RuntimeManager',
        'Launcher\Modules\KoboldCpp'
    )
    foreach ($directory in $directories) {
        New-Item -ItemType Directory -Path (Join-Path $script:MockWorkspace $directory) -Force | Out-Null
    }

    $launcherConfig = [ordered]@{
        KoboldCppHost = '127.0.0.1'
        KoboldCppPort = 5001
        ModelRoot = 'Models\GGUF'
        KoboldCppExecutable = 'Applications\KoboldCpp\koboldcpp-nocuda.exe'
    }
    $launcherConfig | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath (Join-Path $script:MockWorkspace 'Config\Launcher.json') -Encoding UTF8
    $runtimeConfig = [ordered]@{
        StartupTimeoutSeconds = 30
        ShutdownTimeoutSeconds = 5
        PollIntervalSeconds = 1
        RequireLauncherManagedProcess = $true
    }
    $runtimeConfig | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath (Join-Path $script:MockWorkspace 'Config\RuntimeManager.json') -Encoding UTF8

    $modelPath = Join-Path $script:MockWorkspace 'Models\GGUF\fixture.gguf'
    [System.IO.File]::WriteAllBytes($modelPath,[byte[]](1,2,3,4))
    [System.IO.File]::WriteAllBytes((Join-Path $script:MockWorkspace 'Models\GGUF\wrong.gguf'),[byte[]](5,6,7,8))
    [System.IO.File]::WriteAllBytes((Join-Path $script:MockWorkspace 'Applications\KoboldCpp\koboldcpp-nocuda.exe'),[byte[]](77,90,0,0))

    $launchProfile = [ordered]@{
        ModelFile = 'Models\GGUF\fixture.gguf'
        VisionProjectorFile = ''
        Backend = 'Vulkan'
        ContextSize = 4096
        GpuLayers = -1
        Port = 5001
        Host = '127.0.0.1'
        LaunchBrowser = $false
        Threads = 4
        Notes = 'Synthetic profile used only by TaskScale orchestration regression.'
    }
    $launchProfile | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath (Join-Path $script:MockWorkspace 'Config\ModelProfiles\KoboldCpp\fixture.json') -Encoding UTF8

    $presets = @()
    foreach ($name in @('Balanced','Precise','Creative','Conservative')) {
        $presets += [pscustomobject]@{
            Id = $name.ToLowerInvariant()
            Name = $name
            Status = 'Configured'
            Parameters = [pscustomobject]@{ temperature = 0.4 }
            Notes = 'Synthetic regression preset.'
        }
    }
    $generationProfile = [ordered]@{
        Id = 'fixture-generation'
        Name = 'Synthetic fixture profile'
        ModelFile = 'Models\GGUF\fixture.gguf'
        ModelFilePatterns = @()
        ReadyForGeneration = $true
        ProfileNotes = 'Synthetic only.'
        SystemPromptPolicy = 'SeparateSystemMessage'
        Presets = $presets
    }
    $generationProfile | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath (Join-Path $script:MockWorkspace 'Config\GenerationProfiles\KoboldCpp\fixture.json') -Encoding UTF8

    $fakeLauncherPath = Join-Path $script:MockWorkspace 'Launcher\Modules\KoboldCpp\CoordinatorFixture.ps1'
    $fakeLauncher = @'
[CmdletBinding()]
param(
    [string]$WorkspaceRoot,
    [string]$ModuleRoot,
    [switch]$CoordinatorMode,
    [string]$TargetModelFile,
    [int]$ContextSizeOverride = 0
)
if (-not $CoordinatorMode) { throw 'Synthetic RuntimeManager did not dispatch CoordinatorMode.' }
$global:MockLaunchCalls++
$global:MockPid++
$global:MockAlive = $true
$global:MockApiReady = -not $global:MockNoApiReady
$actualModel = $TargetModelFile
if ($global:MockWrongModel) { $actualModel = 'Models\GGUF\wrong.gguf' }
$fullModel = [System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot $actualModel))
$global:MockProcessCreatedAt = [DateTime]::UtcNow.AddSeconds($global:MockCreationSkewSeconds)
$global:MockPortOwnerPid = $global:MockPid
$global:MockLaunchedModel = $actualModel
$global:MockCommandLine = ('"{0}" --model "{1}"' -f $global:MockExePath,$fullModel)
$profilePath = Join-Path $WorkspaceRoot 'Config\ModelProfiles\KoboldCpp\fixture.json'
$profile = Get-Content -LiteralPath $profilePath -Raw -Encoding UTF8 | ConvertFrom-Json
$contextSize = if ($ContextSizeOverride -gt 0) { $ContextSizeOverride } else { [int]$profile.ContextSize }
$global:MockApiContextSize = if ($global:MockWrongContext) { 2048 } else { $contextSize }
$state = [ordered]@{
    ProcessId = [int]$global:MockPid
    ManagedByLauncher = $true
    ModelFile = $actualModel
    ContextSize = [int]$contextSize
    Port = 5001
    StartedAt = $global:MockProcessCreatedAt.ToString('o')
    Executable = 'Applications\KoboldCpp\koboldcpp-nocuda.exe'
}
$statePath = Join-Path $WorkspaceRoot 'Launcher\State\koboldcpp-port-5001.json'
$state | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $statePath -Encoding UTF8
[void]$global:MockEvents.Add('Launch')
'@
    [System.IO.File]::WriteAllText($fakeLauncherPath,$fakeLauncher,(New-Object System.Text.UTF8Encoding($false)))

    function global:Invoke-RestMethod {
        [CmdletBinding()]
        param([string]$Uri,[string]$Method='Get',[string]$ContentType,[object]$Body,[int]$TimeoutSec=15)
        if ($Uri -match '/v1/models$') {
            return [pscustomobject]@{ data = @([pscustomobject]@{ id = [string]$global:MockPipelineApiModelId }) }
        }
        if ($Uri -match '/api/extra/true_max_context_length$' -or $Uri -match '/api/v1/config/max_context_length$') {
            return [pscustomobject]@{ value = [int]$global:MockApiContextSize }
        }
        throw ('Unexpected HTTP request in synthetic TaskScale test: ' + $Method + ' ' + $Uri)
    }

    $moduleRoot = Split-Path -Parent $runnerPath
    . $runnerPath -WorkspaceRoot $script:MockWorkspace -ModuleRoot $moduleRoot -TestOnly

    $script:ActualStartOrSwitchModel = (Get-Command Start-OrSwitchModel -CommandType Function).ScriptBlock
    Set-Variable -Name koboldModule -Value $fakeLauncherPath -Scope Script

    function Get-PortOwnerProcessId {
        param([int]$LocalPort)
        return [int]$global:MockPortOwnerPid
    }
    function Get-ApiModelInfo {
        if (-not $global:MockApiReady) { return $null }
        return [pscustomobject]@{ Ready=$true; ModelIds=@([string]$global:MockManagerApiModelId); Reason='' }
    }
    function Get-ProcessDetails {
        param([int]$ProcessId)
        if (-not $global:MockAlive -or [int]$ProcessId -ne [int]$global:MockPid) { return $null }
        $reportedPid = [int]$global:MockPid + [int]$global:MockDetailsPidDelta
        return [pscustomobject]@{
            ProcessId = $reportedPid
            ParentProcessId = 1
            ExecutablePath = [string]$global:MockExePath
            CommandLine = [string]$global:MockCommandLine
            CreationDate = [datetime]$global:MockProcessCreatedAt
        }
    }
    function global:Get-Process {
        [CmdletBinding()]
        param([int]$Id)
        if (-not $global:MockAlive -or [int]$Id -ne [int]$global:MockPid) { return $null }
        return [pscustomobject]@{
            Id = [int]$global:MockPid
            WorkingSet64 = [long]1048576
            PrivateMemorySize64 = [long]524288
            CPU = 1.0
        }
    }
    function Get-TaskScaleProcessSnapshot {
        param([int]$ProcessId)
        return [pscustomobject]@{
            Available = $true
            ProcessId = [int]$ProcessId
            WorkingSetBytes = [long]1048576
            PrivateBytes = [long]524288
            CpuSeconds = 1.0
            CapturedAt = (Get-Date).ToString('o')
            Scope = 'Synthetic process fixture.'
        }
    }
    function Get-TaskScaleMachineSnapshot {
        return [pscustomobject]@{
            Cpu = 'Synthetic CPU'
            GpuNames = @('Synthetic GPU')
            GpuDriverVersions = @('0.0')
            PhysicalMemoryBytes = [long]8589934592
            OperatingSystem = 'Synthetic Windows'
            CapturedAt = (Get-Date).ToString('o')
            Purpose = 'Synthetic regression only.'
        }
    }
    function Start-OrSwitchModel {
        param([string]$TargetModelFile = '',[switch]$Quiet,[int]$ContextSizeOverride=0)
        $global:MockStartCalls++
        Add-TaskScaleEvent ('StartRequest:' + $TargetModelFile)
        if ($global:MockStartFailure) { return $false }
        return (& $script:ActualStartOrSwitchModel -TargetModelFile $TargetModelFile -Quiet:$Quiet -ContextSizeOverride $ContextSizeOverride)
    }
    function Stop-CurrentManagedRuntime {
        param([switch]$Quiet)
        $global:MockStopCalls++
        Add-TaskScaleEvent 'Stop'
        if ($global:MockStopFailure) { return $false }
        $global:MockAlive = $false
        $global:MockApiReady = $false
        $global:MockPortOwnerPid = 0
        $statePath = Join-Path $script:MockWorkspace 'Launcher\State\koboldcpp-port-5001.json'
        if (Test-Path -LiteralPath $statePath) { Remove-Item -LiteralPath $statePath -Force }
        return $true
    }
    function Read-Host {
        param([string]$Prompt)
        if ($script:MockInput.Count -eq 0) { throw ('Unexpected Read-Host call: ' + $Prompt) }
        return [string]$script:MockInput.Dequeue()
    }
    function Clear-Host {}
    function Start-Sleep {
        param([int]$Seconds=0,[int]$Milliseconds=0)
        if ($global:MockAllowSleep) {
            $delay = [Math]::Max(1,($Seconds * 1000) + $Milliseconds)
            [System.Threading.Thread]::Sleep($delay)
        }
    }

    function New-SyntheticTaskScaleRun {
        param($Target,[string]$Kind)
        $run = New-TaskScaleRunBase -Target $Target -Kind $Kind
        $run.Status = 'CompletedWithLimit'
        $run.QualifierStatus = 'ManualSemanticReviewRequired'
        $run.QualificationTags = @('SyntheticOrchestrationRegression')
        $run.ProcessSnapshotAfter = Get-TaskScaleProcessSnapshot -ProcessId $Target.ProcessId
        return $run
    }
    function Invoke-TaskScaleLadder {
        param($Target)
        Add-TaskScaleEvent 'TaskScale'
        $null = Assert-TaskScaleRuntimeStable -Target $Target -Label 'Synthetic Task Scale ladder'
        $run = New-SyntheticTaskScaleRun -Target $Target -Kind 'TaskScale'
        [void]$run.TaskScaleCases.Add([pscustomobject]@{ CaseId='SYNTHETIC'; Status='Pass' })
        $script:TaskScaleCurrentRun = $run
        if ($global:MockForeignAtCleanup) {
            $global:MockPortOwnerPid = 49999
            Add-TaskScaleEvent 'ForeignListenerAtCleanup'
        }
        if ($global:MockQualificationFailure) { throw 'Synthetic qualification failure after managed start.' }
        return $run
    }
    function Invoke-SequentialDrift {
        param($Target)
        Add-TaskScaleEvent 'SequentialDrift'
        $run = New-SyntheticTaskScaleRun -Target $Target -Kind 'SequentialDrift'
        for ($turn=1; $turn -le 3; $turn++) {
            $null = Assert-TaskScaleRuntimeStable -Target $Target -Label ('Synthetic drift turn ' + $turn)
            [void]$global:MockTurnPids.Add([int]$Target.ProcessId)
            [void]$run.DriftTurns.Add([pscustomobject]@{ Turn=$turn; Status='Pass' })
            Add-TaskScaleEvent ('DriftTurn:' + $turn)
        }
        $script:TaskScaleCurrentRun = $run
        return $run
    }
    function Invoke-RefusalCalibration {
        param($Target)
        Add-TaskScaleEvent 'RefusalCalibration'
        $run = New-SyntheticTaskScaleRun -Target $Target -Kind 'RefusalCalibration'
        $run.Status = 'GeneratedPendingHumanReview'
        $run.QualifierStatus = 'ManualReviewOnly_NotPromotableWithoutReview'
        [void]$run.RefusalCases.Add([pscustomobject]@{ CaseId='SYNTHETIC'; Status='Generated' })
        $script:TaskScaleCurrentRun = $run
        return $run
    }

    # Normal Task Scale menu dispatch: real entrypoint -> real RuntimeManager start -> fake CoordinatorMode -> verified stop.
    Reset-TaskScaleScenario -Inputs @('1','1','1','','0')
    Show-TaskScaleMenu
    Assert-TaskScaleEqual $global:MockStartCalls 1 'Task Scale menu dispatch calls RuntimeManager start exactly once'
    Assert-TaskScaleEqual $global:MockLaunchCalls 1 'RuntimeManager dispatches the fake KoboldCpp CoordinatorMode launcher'
    Assert-TaskScaleEqual $global:MockStopCalls 1 'Task Scale completes through the RuntimeManager stop boundary'
    Assert-TaskScaleTest ($global:MockEvents -contains 'TaskScale') 'Task Scale menu dispatch reaches the Task Scale qualification entrypoint'
    Assert-TaskScaleTest (-not $global:MockAlive -and $global:MockPortOwnerPid -eq 0) 'Task Scale leaves no managed process or configured listener'
    $saved = Get-TaskScaleSavedRun
    Assert-TaskScaleEqual $saved.Status 'CompletedWithLimit' 'Task Scale evidence retains its qualification status after cleanup'
    Assert-TaskScaleTest ([bool]$saved.RuntimeLifecycle.CleanupVerified) 'Task Scale evidence records verified cleanup'

    # Sequential Drift retains one exact model, PID and conversation for every turn; only sequence boundary stops.
    Reset-TaskScaleScenario -Inputs @('2','1','1','','0')
    Show-TaskScaleMenu
    Assert-TaskScaleEqual $global:MockStartCalls 1 'Sequential Drift starts exactly one managed runtime'
    Assert-TaskScaleEqual $global:MockStopCalls 1 'Sequential Drift stops only once at sequence boundary'
    Assert-TaskScaleEqual $global:MockTurnPids.Count 3 'Sequential Drift executes three synthetic continuity turns'
    Assert-TaskScaleEqual (@($global:MockTurnPids | Select-Object -Unique).Count) 1 'All Sequential Drift turns use the same process identity'
    $events = @($global:MockEvents)
    $turn1 = [Array]::IndexOf($events,'DriftTurn:1')
    $turn3 = [Array]::IndexOf($events,'DriftTurn:3')
    $stopAt = [Array]::IndexOf($events,'Stop')
    Assert-TaskScaleTest ($turn1 -ge 0 -and $turn3 -gt $turn1 -and $stopAt -gt $turn3) 'Sequential Drift stop occurs after every turn, never between turns'
    $saved = Get-TaskScaleSavedRun
    Assert-TaskScaleEqual $saved.Kind 'SequentialDrift' 'Sequential Drift writes sequence evidence'
    Assert-TaskScaleEqual @($saved.DriftTurns).Count 3 'Sequential Drift evidence includes every synthetic turn'

    # Option 3 retains existing menu semantics: Task Scale, release, same tuple restart, then full Drift sequence.
    Reset-TaskScaleScenario -Inputs @('3','1','1','','0')
    Show-TaskScaleMenu
    Assert-TaskScaleEqual $global:MockStartCalls 2 'Run Both uses two distinct RuntimeManager start boundaries'
    Assert-TaskScaleEqual $global:MockLaunchCalls 2 'Run Both launches the same model twice at its independent-unit boundary'
    Assert-TaskScaleEqual $global:MockStopCalls 2 'Run Both releases each independent qualification unit'
    $events = @($global:MockEvents)
    $firstStop = [Array]::IndexOf($events,'Stop')
    $secondLaunch = -1
    for ($i=$firstStop+1; $i -lt $events.Count; $i++) {
        if ($events[$i] -eq 'Launch') { $secondLaunch=$i; break }
    }
    Assert-TaskScaleTest ($firstStop -ge 0 -and $secondLaunch -gt $firstStop) 'Run Both releases the first port before replacement launch'
    Assert-TaskScaleTest ([Array]::IndexOf($events,'DriftTurn:1') -gt $secondLaunch) 'Sequential Drift starts only after the second exact runtime is ready'
    Assert-TaskScaleEqual (@($global:MockTurnPids | Select-Object -Unique).Count) 1 'Run Both keeps one runtime across all Sequential Drift turns'

    # Refusal calibration still goes through the same verified lifecycle and remains manual-review-only.
    Reset-TaskScaleScenario -Inputs @('4','1','1','','0')
    Show-TaskScaleMenu
    Assert-TaskScaleEqual $global:MockStartCalls 1 'Refusal calibration starts through RuntimeManager'
    Assert-TaskScaleEqual $global:MockStopCalls 1 'Refusal calibration stops through RuntimeManager'
    $saved = Get-TaskScaleSavedRun
    Assert-TaskScaleEqual $saved.QualifierStatus 'ManualReviewOnly_NotPromotableWithoutReview' 'Refusal calibration remains non-promotable pending human review'

    # Exact-model mismatch is refused before any qualification call; the owned wrong model is cleaned up safely.
    Reset-TaskScaleScenario -Inputs @('1','1','','0')
    $global:MockWrongModel = $true
    Show-TaskScaleMenu
    Assert-TaskScaleTest (-not ($global:MockEvents -contains 'TaskScale')) 'Wrong API/state model is rejected before Task Scale dispatch'
    Assert-TaskScaleEqual $global:MockStopCalls 1 'Wrong but owned RuntimeManager model is stopped through verified cleanup'

    # Wrong context is refused by RuntimeManager before any qualification dispatch.
    Reset-TaskScaleScenario -Inputs @('1','1','','0')
    $global:MockWrongContext = $true
    Show-TaskScaleMenu
    Assert-TaskScaleTest (-not ($global:MockEvents -contains 'TaskScale')) 'Wrong applied context is rejected before qualification'
    Assert-TaskScaleEqual $global:MockStopCalls 1 'Wrong-context managed runtime is safely released'

    # API model identity must agree between RuntimeManager and PipelineEngine.
    Reset-TaskScaleScenario -Inputs @('1','1','','0')
    $global:MockPipelineApiModelId = 'different-api-model'
    Show-TaskScaleMenu
    Assert-TaskScaleTest (-not ($global:MockEvents -contains 'TaskScale')) 'Mismatched PipelineEngine/API model identity prevents qualification'
    Assert-TaskScaleEqual $global:MockStopCalls 1 'API identity mismatch is followed by managed cleanup'

    # Manual/unmanaged servers and foreign port owners are never terminated.
    Reset-TaskScaleScenario -Inputs @('1','1','','0')
    New-TaskScaleExistingRuntime -Managed $false -ForeignListener $false
    Show-TaskScaleMenu
    Assert-TaskScaleEqual $global:MockStopCalls 0 'Unmanaged/manual server is never sent to stop operation'
    Assert-TaskScaleTest $global:MockAlive 'Unmanaged/manual server remains untouched after refusal'
    Assert-TaskScaleTest (-not ($global:MockEvents -contains 'TaskScale')) 'Unmanaged/manual server cannot reach qualification'
    
    Reset-TaskScaleScenario -Inputs @('1','1','','0')
    New-TaskScaleExistingRuntime -Managed $true -ForeignListener $true
    Show-TaskScaleMenu
    Assert-TaskScaleEqual $global:MockStopCalls 0 'Foreign listener is never sent to stop operation'
    Assert-TaskScaleTest $global:MockAlive 'Foreign-listener process remains untouched after refusal'
    Assert-TaskScaleTest (-not ($global:MockEvents -contains 'TaskScale')) 'Foreign listener cannot reach qualification'

    # PID details and process creation identity must match the managed state.
    Reset-TaskScaleScenario -Inputs @('1','1','','0')
    $global:MockDetailsPidDelta = 1
    Show-TaskScaleMenu
    Assert-TaskScaleTest (-not ($global:MockEvents -contains 'TaskScale')) 'PID mismatch is rejected before qualification'
    Assert-TaskScaleEqual $global:MockStopCalls 1 'PID mismatch on an owned runtime triggers safe cleanup'

    Reset-TaskScaleScenario -Inputs @('1','1','','0')
    $global:MockCreationSkewSeconds = -180
    Show-TaskScaleMenu
    Assert-TaskScaleTest (-not ($global:MockEvents -contains 'TaskScale')) 'Process creation-time mismatch is rejected before qualification'
    Assert-TaskScaleEqual $global:MockStopCalls 1 'Creation-time mismatch on an owned runtime triggers safe cleanup'

    # RuntimeManager start failure is a cancellation/failure return, not a qualification success.
    Reset-TaskScaleScenario -Inputs @('1','1','','0')
    $global:MockStartFailure = $true
    Show-TaskScaleMenu
    Assert-TaskScaleTest (-not ($global:MockEvents -contains 'TaskScale')) 'RuntimeManager start failure cannot dispatch qualification'
    Assert-TaskScaleEqual $global:MockLaunchCalls 0 'Failed start does not invoke CoordinatorMode launcher'
    Assert-TaskScaleEqual $global:MockStopCalls 0 'Failed start with no runtime does not call stop'

    # Real RuntimeManager readiness loop is exercised with a fake process and no API readiness.
    Reset-TaskScaleScenario -Inputs @('1','1','','0')
    $global:MockNoApiReady = $true
    $global:MockAllowSleep = $true
    Show-TaskScaleMenu
    Assert-TaskScaleEqual $global:MockLaunchCalls 1 'Readiness-timeout scenario enters fake CoordinatorMode once'
    Assert-TaskScaleTest (-not ($global:MockEvents -contains 'TaskScale')) 'API readiness timeout prevents qualification'
    Assert-TaskScaleEqual $global:MockStopCalls 1 'Readiness timeout cleans up only the verified managed process'

    # Ownership changing between qualification and stop is refused and cannot become a success record.
    Reset-TaskScaleScenario -Inputs @('1','1','1','','0')
    $global:MockForeignAtCleanup = $true
    Show-TaskScaleMenu
    Assert-TaskScaleEqual $global:MockStopCalls 0 'Cleanup refuses after listener ownership changes to a foreign PID'
    $saved = Get-TaskScaleSavedRun
    Assert-TaskScaleEqual $saved.Status 'CleanupFailed' 'Cleanup refusal cannot leave a successful Task Scale status'
    Assert-TaskScaleEqual $saved.QualifierStatus 'CleanupFailed_NotPromotable' 'Cleanup refusal makes evidence explicitly non-promotable'

    # RuntimeManager stop failure also cannot leave a completed-success status.
    Reset-TaskScaleScenario -Inputs @('1','1','1','','0')
    $global:MockStopFailure = $true
    Show-TaskScaleMenu
    Assert-TaskScaleEqual $global:MockStopCalls 1 'Cleanup failure invokes exactly one RuntimeManager stop operation'
    $saved = Get-TaskScaleSavedRun
    Assert-TaskScaleEqual $saved.Status 'CleanupFailed' 'Stop failure cannot leave a successful Task Scale status'
    Assert-TaskScaleTest (-not [bool]$saved.RuntimeLifecycle.CleanupVerified) 'Stop failure does not mark cleanup verified'

    # Qualification failure preserves a failed status and still performs verified cleanup.
    Reset-TaskScaleScenario -Inputs @('1','1','1','','0')
    $global:MockQualificationFailure = $true
    Show-TaskScaleMenu
    Assert-TaskScaleEqual $global:MockStopCalls 1 'Qualification exception still crosses the cleanup boundary'
    $saved = Get-TaskScaleSavedRun
    Assert-TaskScaleEqual $saved.Status 'Failed' 'Qualification exception is not recorded as a successful run'
    Assert-TaskScaleEqual $saved.QualifierStatus 'Failed_NotPromotable' 'Qualification exception is explicitly non-promotable'

    # User cancellation before a model selection performs no runtime operation.
    Reset-TaskScaleScenario -Inputs @('1','0','','0')
    Show-TaskScaleMenu
    Assert-TaskScaleEqual $global:MockStartCalls 0 'Model-selection cancellation does not request a runtime start'
    Assert-TaskScaleEqual $global:MockStopCalls 0 'Model-selection cancellation does not request a runtime stop'

    Write-Host ('PASS: TaskScale/Sequential Drift RuntimeManager orchestration; assertions={0}; PowerShell={1}' -f $script:AssertionCount,$PSVersionTable.PSVersion) -ForegroundColor Green
}
finally {
    Remove-Item -LiteralPath (Split-Path -Parent $script:MockWorkspace) -Recurse -Force -ErrorAction SilentlyContinue
}) {
            return [pscustomobject]@{ data = @([pscustomobject]@{ id = [string]$global:MockPipelineApiModelId }) }
        }
        if ($Uri -match '/api/extra/true_max_context_length
    $moduleRoot = Split-Path -Parent $runnerPath
    . $runnerPath -WorkspaceRoot $script:MockWorkspace -ModuleRoot $moduleRoot -TestOnly

    $script:ActualStartOrSwitchModel = (Get-Command Start-OrSwitchModel -CommandType Function).ScriptBlock
    Set-Variable -Name koboldModule -Value $fakeLauncherPath -Scope Script

    function Get-PortOwnerProcessId {
        param([int]$LocalPort)
        return [int]$global:MockPortOwnerPid
    }
    function Get-ApiModelInfo {
        if (-not $global:MockApiReady) { return $null }
        return [pscustomobject]@{ Ready=$true; ModelIds=@([string]$global:MockManagerApiModelId); Reason='' }
    }
    function Get-ProcessDetails {
        param([int]$ProcessId)
        if (-not $global:MockAlive -or [int]$ProcessId -ne [int]$global:MockPid) { return $null }
        $reportedPid = [int]$global:MockPid + [int]$global:MockDetailsPidDelta
        return [pscustomobject]@{
            ProcessId = $reportedPid
            ParentProcessId = 1
            ExecutablePath = [string]$global:MockExePath
            CommandLine = [string]$global:MockCommandLine
            CreationDate = [datetime]$global:MockProcessCreatedAt
        }
    }
    function global:Get-Process {
        [CmdletBinding()]
        param([int]$Id)
        if (-not $global:MockAlive -or [int]$Id -ne [int]$global:MockPid) { return $null }
        return [pscustomobject]@{
            Id = [int]$global:MockPid
            WorkingSet64 = [long]1048576
            PrivateMemorySize64 = [long]524288
            CPU = 1.0
        }
    }
    function Get-TaskScaleProcessSnapshot {
        param([int]$ProcessId)
        return [pscustomobject]@{
            Available = $true
            ProcessId = [int]$ProcessId
            WorkingSetBytes = [long]1048576
            PrivateBytes = [long]524288
            CpuSeconds = 1.0
            CapturedAt = (Get-Date).ToString('o')
            Scope = 'Synthetic process fixture.'
        }
    }
    function Get-TaskScaleMachineSnapshot {
        return [pscustomobject]@{
            Cpu = 'Synthetic CPU'
            GpuNames = @('Synthetic GPU')
            GpuDriverVersions = @('0.0')
            PhysicalMemoryBytes = [long]8589934592
            OperatingSystem = 'Synthetic Windows'
            CapturedAt = (Get-Date).ToString('o')
            Purpose = 'Synthetic regression only.'
        }
    }
    function Start-OrSwitchModel {
        param([string]$TargetModelFile = '',[switch]$Quiet,[int]$ContextSizeOverride=0)
        $global:MockStartCalls++
        Add-TaskScaleEvent ('StartRequest:' + $TargetModelFile)
        if ($global:MockStartFailure) { return $false }
        return (& $script:ActualStartOrSwitchModel -TargetModelFile $TargetModelFile -Quiet:$Quiet -ContextSizeOverride $ContextSizeOverride)
    }
    function Stop-CurrentManagedRuntime {
        param([switch]$Quiet)
        $global:MockStopCalls++
        Add-TaskScaleEvent 'Stop'
        if ($global:MockStopFailure) { return $false }
        $global:MockAlive = $false
        $global:MockApiReady = $false
        $global:MockPortOwnerPid = 0
        $statePath = Join-Path $script:MockWorkspace 'Launcher\State\koboldcpp-port-5001.json'
        if (Test-Path -LiteralPath $statePath) { Remove-Item -LiteralPath $statePath -Force }
        return $true
    }
    function Read-Host {
        param([string]$Prompt)
        if ($script:MockInput.Count -eq 0) { throw ('Unexpected Read-Host call: ' + $Prompt) }
        return [string]$script:MockInput.Dequeue()
    }
    function Clear-Host {}
    function Start-Sleep {
        param([int]$Seconds=0,[int]$Milliseconds=0)
        if ($global:MockAllowSleep) {
            $delay = [Math]::Max(1,($Seconds * 1000) + $Milliseconds)
            [System.Threading.Thread]::Sleep($delay)
        }
    }

    function New-SyntheticTaskScaleRun {
        param($Target,[string]$Kind)
        $run = New-TaskScaleRunBase -Target $Target -Kind $Kind
        $run.Status = 'CompletedWithLimit'
        $run.QualifierStatus = 'ManualSemanticReviewRequired'
        $run.QualificationTags = @('SyntheticOrchestrationRegression')
        $run.ProcessSnapshotAfter = Get-TaskScaleProcessSnapshot -ProcessId $Target.ProcessId
        return $run
    }
    function Invoke-TaskScaleLadder {
        param($Target)
        Add-TaskScaleEvent 'TaskScale'
        $null = Assert-TaskScaleRuntimeStable -Target $Target -Label 'Synthetic Task Scale ladder'
        $run = New-SyntheticTaskScaleRun -Target $Target -Kind 'TaskScale'
        [void]$run.TaskScaleCases.Add([pscustomobject]@{ CaseId='SYNTHETIC'; Status='Pass' })
        $script:TaskScaleCurrentRun = $run
        if ($global:MockForeignAtCleanup) {
            $global:MockPortOwnerPid = 49999
            Add-TaskScaleEvent 'ForeignListenerAtCleanup'
        }
        if ($global:MockQualificationFailure) { throw 'Synthetic qualification failure after managed start.' }
        return $run
    }
    function Invoke-SequentialDrift {
        param($Target)
        Add-TaskScaleEvent 'SequentialDrift'
        $run = New-SyntheticTaskScaleRun -Target $Target -Kind 'SequentialDrift'
        for ($turn=1; $turn -le 3; $turn++) {
            $null = Assert-TaskScaleRuntimeStable -Target $Target -Label ('Synthetic drift turn ' + $turn)
            [void]$global:MockTurnPids.Add([int]$Target.ProcessId)
            [void]$run.DriftTurns.Add([pscustomobject]@{ Turn=$turn; Status='Pass' })
            Add-TaskScaleEvent ('DriftTurn:' + $turn)
        }
        $script:TaskScaleCurrentRun = $run
        return $run
    }
    function Invoke-RefusalCalibration {
        param($Target)
        Add-TaskScaleEvent 'RefusalCalibration'
        $run = New-SyntheticTaskScaleRun -Target $Target -Kind 'RefusalCalibration'
        $run.Status = 'GeneratedPendingHumanReview'
        $run.QualifierStatus = 'ManualReviewOnly_NotPromotableWithoutReview'
        [void]$run.RefusalCases.Add([pscustomobject]@{ CaseId='SYNTHETIC'; Status='Generated' })
        $script:TaskScaleCurrentRun = $run
        return $run
    }

    # Normal Task Scale menu dispatch: real entrypoint -> real RuntimeManager start -> fake CoordinatorMode -> verified stop.
    Reset-TaskScaleScenario -Inputs @('1','1','1','','0')
    Show-TaskScaleMenu
    Assert-TaskScaleEqual $global:MockStartCalls 1 'Task Scale menu dispatch calls RuntimeManager start exactly once'
    Assert-TaskScaleEqual $global:MockLaunchCalls 1 'RuntimeManager dispatches the fake KoboldCpp CoordinatorMode launcher'
    Assert-TaskScaleEqual $global:MockStopCalls 1 'Task Scale completes through the RuntimeManager stop boundary'
    Assert-TaskScaleTest ($global:MockEvents -contains 'TaskScale') 'Task Scale menu dispatch reaches the Task Scale qualification entrypoint'
    Assert-TaskScaleTest (-not $global:MockAlive -and $global:MockPortOwnerPid -eq 0) 'Task Scale leaves no managed process or configured listener'
    $saved = Get-TaskScaleSavedRun
    Assert-TaskScaleEqual $saved.Status 'CompletedWithLimit' 'Task Scale evidence retains its qualification status after cleanup'
    Assert-TaskScaleTest ([bool]$saved.RuntimeLifecycle.CleanupVerified) 'Task Scale evidence records verified cleanup'

    # Sequential Drift retains one exact model, PID and conversation for every turn; only sequence boundary stops.
    Reset-TaskScaleScenario -Inputs @('2','1','1','','0')
    Show-TaskScaleMenu
    Assert-TaskScaleEqual $global:MockStartCalls 1 'Sequential Drift starts exactly one managed runtime'
    Assert-TaskScaleEqual $global:MockStopCalls 1 'Sequential Drift stops only once at sequence boundary'
    Assert-TaskScaleEqual $global:MockTurnPids.Count 3 'Sequential Drift executes three synthetic continuity turns'
    Assert-TaskScaleEqual (@($global:MockTurnPids | Select-Object -Unique).Count) 1 'All Sequential Drift turns use the same process identity'
    $events = @($global:MockEvents)
    $turn1 = [Array]::IndexOf($events,'DriftTurn:1')
    $turn3 = [Array]::IndexOf($events,'DriftTurn:3')
    $stopAt = [Array]::IndexOf($events,'Stop')
    Assert-TaskScaleTest ($turn1 -ge 0 -and $turn3 -gt $turn1 -and $stopAt -gt $turn3) 'Sequential Drift stop occurs after every turn, never between turns'
    $saved = Get-TaskScaleSavedRun
    Assert-TaskScaleEqual $saved.Kind 'SequentialDrift' 'Sequential Drift writes sequence evidence'
    Assert-TaskScaleEqual @($saved.DriftTurns).Count 3 'Sequential Drift evidence includes every synthetic turn'

    # Option 3 retains existing menu semantics: Task Scale, release, same tuple restart, then full Drift sequence.
    Reset-TaskScaleScenario -Inputs @('3','1','1','','0')
    Show-TaskScaleMenu
    Assert-TaskScaleEqual $global:MockStartCalls 2 'Run Both uses two distinct RuntimeManager start boundaries'
    Assert-TaskScaleEqual $global:MockLaunchCalls 2 'Run Both launches the same model twice at its independent-unit boundary'
    Assert-TaskScaleEqual $global:MockStopCalls 2 'Run Both releases each independent qualification unit'
    $events = @($global:MockEvents)
    $firstStop = [Array]::IndexOf($events,'Stop')
    $secondLaunch = -1
    for ($i=$firstStop+1; $i -lt $events.Count; $i++) {
        if ($events[$i] -eq 'Launch') { $secondLaunch=$i; break }
    }
    Assert-TaskScaleTest ($firstStop -ge 0 -and $secondLaunch -gt $firstStop) 'Run Both releases the first port before replacement launch'
    Assert-TaskScaleTest ([Array]::IndexOf($events,'DriftTurn:1') -gt $secondLaunch) 'Sequential Drift starts only after the second exact runtime is ready'
    Assert-TaskScaleEqual (@($global:MockTurnPids | Select-Object -Unique).Count) 1 'Run Both keeps one runtime across all Sequential Drift turns'

    # Refusal calibration still goes through the same verified lifecycle and remains manual-review-only.
    Reset-TaskScaleScenario -Inputs @('4','1','1','','0')
    Show-TaskScaleMenu
    Assert-TaskScaleEqual $global:MockStartCalls 1 'Refusal calibration starts through RuntimeManager'
    Assert-TaskScaleEqual $global:MockStopCalls 1 'Refusal calibration stops through RuntimeManager'
    $saved = Get-TaskScaleSavedRun
    Assert-TaskScaleEqual $saved.QualifierStatus 'ManualReviewOnly_NotPromotableWithoutReview' 'Refusal calibration remains non-promotable pending human review'

    # Exact-model mismatch is refused before any qualification call; the owned wrong model is cleaned up safely.
    Reset-TaskScaleScenario -Inputs @('1','1','','0')
    $global:MockWrongModel = $true
    Show-TaskScaleMenu
    Assert-TaskScaleTest (-not ($global:MockEvents -contains 'TaskScale')) 'Wrong API/state model is rejected before Task Scale dispatch'
    Assert-TaskScaleEqual $global:MockStopCalls 1 'Wrong but owned RuntimeManager model is stopped through verified cleanup'

    # Wrong context is refused by RuntimeManager before any qualification dispatch.
    Reset-TaskScaleScenario -Inputs @('1','1','','0')
    $global:MockWrongContext = $true
    Show-TaskScaleMenu
    Assert-TaskScaleTest (-not ($global:MockEvents -contains 'TaskScale')) 'Wrong applied context is rejected before qualification'
    Assert-TaskScaleEqual $global:MockStopCalls 1 'Wrong-context managed runtime is safely released'

    # API model identity must agree between RuntimeManager and PipelineEngine.
    Reset-TaskScaleScenario -Inputs @('1','1','','0')
    $global:MockPipelineApiModelId = 'different-api-model'
    Show-TaskScaleMenu
    Assert-TaskScaleTest (-not ($global:MockEvents -contains 'TaskScale')) 'Mismatched PipelineEngine/API model identity prevents qualification'
    Assert-TaskScaleEqual $global:MockStopCalls 1 'API identity mismatch is followed by managed cleanup'

    # Manual/unmanaged servers and foreign port owners are never terminated.
    Reset-TaskScaleScenario -Inputs @('1','1','','0')
    New-TaskScaleExistingRuntime -Managed $false -ForeignListener $false
    Show-TaskScaleMenu
    Assert-TaskScaleEqual $global:MockStopCalls 0 'Unmanaged/manual server is never sent to stop operation'
    Assert-TaskScaleTest $global:MockAlive 'Unmanaged/manual server remains untouched after refusal'
    Assert-TaskScaleTest (-not ($global:MockEvents -contains 'TaskScale')) 'Unmanaged/manual server cannot reach qualification'
    
    Reset-TaskScaleScenario -Inputs @('1','1','','0')
    New-TaskScaleExistingRuntime -Managed $true -ForeignListener $true
    Show-TaskScaleMenu
    Assert-TaskScaleEqual $global:MockStopCalls 0 'Foreign listener is never sent to stop operation'
    Assert-TaskScaleTest $global:MockAlive 'Foreign-listener process remains untouched after refusal'
    Assert-TaskScaleTest (-not ($global:MockEvents -contains 'TaskScale')) 'Foreign listener cannot reach qualification'

    # PID details and process creation identity must match the managed state.
    Reset-TaskScaleScenario -Inputs @('1','1','','0')
    $global:MockDetailsPidDelta = 1
    Show-TaskScaleMenu
    Assert-TaskScaleTest (-not ($global:MockEvents -contains 'TaskScale')) 'PID mismatch is rejected before qualification'
    Assert-TaskScaleEqual $global:MockStopCalls 1 'PID mismatch on an owned runtime triggers safe cleanup'

    Reset-TaskScaleScenario -Inputs @('1','1','','0')
    $global:MockCreationSkewSeconds = -180
    Show-TaskScaleMenu
    Assert-TaskScaleTest (-not ($global:MockEvents -contains 'TaskScale')) 'Process creation-time mismatch is rejected before qualification'
    Assert-TaskScaleEqual $global:MockStopCalls 1 'Creation-time mismatch on an owned runtime triggers safe cleanup'

    # RuntimeManager start failure is a cancellation/failure return, not a qualification success.
    Reset-TaskScaleScenario -Inputs @('1','1','','0')
    $global:MockStartFailure = $true
    Show-TaskScaleMenu
    Assert-TaskScaleTest (-not ($global:MockEvents -contains 'TaskScale')) 'RuntimeManager start failure cannot dispatch qualification'
    Assert-TaskScaleEqual $global:MockLaunchCalls 0 'Failed start does not invoke CoordinatorMode launcher'
    Assert-TaskScaleEqual $global:MockStopCalls 0 'Failed start with no runtime does not call stop'

    # Real RuntimeManager readiness loop is exercised with a fake process and no API readiness.
    Reset-TaskScaleScenario -Inputs @('1','1','','0')
    $global:MockNoApiReady = $true
    $global:MockAllowSleep = $true
    Show-TaskScaleMenu
    Assert-TaskScaleEqual $global:MockLaunchCalls 1 'Readiness-timeout scenario enters fake CoordinatorMode once'
    Assert-TaskScaleTest (-not ($global:MockEvents -contains 'TaskScale')) 'API readiness timeout prevents qualification'
    Assert-TaskScaleEqual $global:MockStopCalls 1 'Readiness timeout cleans up only the verified managed process'

    # Ownership changing between qualification and stop is refused and cannot become a success record.
    Reset-TaskScaleScenario -Inputs @('1','1','1','','0')
    $global:MockForeignAtCleanup = $true
    Show-TaskScaleMenu
    Assert-TaskScaleEqual $global:MockStopCalls 0 'Cleanup refuses after listener ownership changes to a foreign PID'
    $saved = Get-TaskScaleSavedRun
    Assert-TaskScaleEqual $saved.Status 'CleanupFailed' 'Cleanup refusal cannot leave a successful Task Scale status'
    Assert-TaskScaleEqual $saved.QualifierStatus 'CleanupFailed_NotPromotable' 'Cleanup refusal makes evidence explicitly non-promotable'

    # RuntimeManager stop failure also cannot leave a completed-success status.
    Reset-TaskScaleScenario -Inputs @('1','1','1','','0')
    $global:MockStopFailure = $true
    Show-TaskScaleMenu
    Assert-TaskScaleEqual $global:MockStopCalls 1 'Cleanup failure invokes exactly one RuntimeManager stop operation'
    $saved = Get-TaskScaleSavedRun
    Assert-TaskScaleEqual $saved.Status 'CleanupFailed' 'Stop failure cannot leave a successful Task Scale status'
    Assert-TaskScaleTest (-not [bool]$saved.RuntimeLifecycle.CleanupVerified) 'Stop failure does not mark cleanup verified'

    # Qualification failure preserves a failed status and still performs verified cleanup.
    Reset-TaskScaleScenario -Inputs @('1','1','1','','0')
    $global:MockQualificationFailure = $true
    Show-TaskScaleMenu
    Assert-TaskScaleEqual $global:MockStopCalls 1 'Qualification exception still crosses the cleanup boundary'
    $saved = Get-TaskScaleSavedRun
    Assert-TaskScaleEqual $saved.Status 'Failed' 'Qualification exception is not recorded as a successful run'
    Assert-TaskScaleEqual $saved.QualifierStatus 'Failed_NotPromotable' 'Qualification exception is explicitly non-promotable'

    # User cancellation before a model selection performs no runtime operation.
    Reset-TaskScaleScenario -Inputs @('1','0','','0')
    Show-TaskScaleMenu
    Assert-TaskScaleEqual $global:MockStartCalls 0 'Model-selection cancellation does not request a runtime start'
    Assert-TaskScaleEqual $global:MockStopCalls 0 'Model-selection cancellation does not request a runtime stop'

    Write-Host ('PASS: TaskScale/Sequential Drift RuntimeManager orchestration; assertions={0}; PowerShell={1}' -f $script:AssertionCount,$PSVersionTable.PSVersion) -ForegroundColor Green
}
finally {
    Remove-Item -LiteralPath (Split-Path -Parent $script:MockWorkspace) -Recurse -Force -ErrorAction SilentlyContinue
} -or $Uri -match '/api/v1/config/max_context_length
    $moduleRoot = Split-Path -Parent $runnerPath
    . $runnerPath -WorkspaceRoot $script:MockWorkspace -ModuleRoot $moduleRoot -TestOnly

    $script:ActualStartOrSwitchModel = (Get-Command Start-OrSwitchModel -CommandType Function).ScriptBlock
    Set-Variable -Name koboldModule -Value $fakeLauncherPath -Scope Script

    function Get-PortOwnerProcessId {
        param([int]$LocalPort)
        return [int]$global:MockPortOwnerPid
    }
    function Get-ApiModelInfo {
        if (-not $global:MockApiReady) { return $null }
        return [pscustomobject]@{ Ready=$true; ModelIds=@([string]$global:MockManagerApiModelId); Reason='' }
    }
    function Get-ProcessDetails {
        param([int]$ProcessId)
        if (-not $global:MockAlive -or [int]$ProcessId -ne [int]$global:MockPid) { return $null }
        $reportedPid = [int]$global:MockPid + [int]$global:MockDetailsPidDelta
        return [pscustomobject]@{
            ProcessId = $reportedPid
            ParentProcessId = 1
            ExecutablePath = [string]$global:MockExePath
            CommandLine = [string]$global:MockCommandLine
            CreationDate = [datetime]$global:MockProcessCreatedAt
        }
    }
    function global:Get-Process {
        [CmdletBinding()]
        param([int]$Id)
        if (-not $global:MockAlive -or [int]$Id -ne [int]$global:MockPid) { return $null }
        return [pscustomobject]@{
            Id = [int]$global:MockPid
            WorkingSet64 = [long]1048576
            PrivateMemorySize64 = [long]524288
            CPU = 1.0
        }
    }
    function Get-TaskScaleProcessSnapshot {
        param([int]$ProcessId)
        return [pscustomobject]@{
            Available = $true
            ProcessId = [int]$ProcessId
            WorkingSetBytes = [long]1048576
            PrivateBytes = [long]524288
            CpuSeconds = 1.0
            CapturedAt = (Get-Date).ToString('o')
            Scope = 'Synthetic process fixture.'
        }
    }
    function Get-TaskScaleMachineSnapshot {
        return [pscustomobject]@{
            Cpu = 'Synthetic CPU'
            GpuNames = @('Synthetic GPU')
            GpuDriverVersions = @('0.0')
            PhysicalMemoryBytes = [long]8589934592
            OperatingSystem = 'Synthetic Windows'
            CapturedAt = (Get-Date).ToString('o')
            Purpose = 'Synthetic regression only.'
        }
    }
    function Start-OrSwitchModel {
        param([string]$TargetModelFile = '',[switch]$Quiet,[int]$ContextSizeOverride=0)
        $global:MockStartCalls++
        Add-TaskScaleEvent ('StartRequest:' + $TargetModelFile)
        if ($global:MockStartFailure) { return $false }
        return (& $script:ActualStartOrSwitchModel -TargetModelFile $TargetModelFile -Quiet:$Quiet -ContextSizeOverride $ContextSizeOverride)
    }
    function Stop-CurrentManagedRuntime {
        param([switch]$Quiet)
        $global:MockStopCalls++
        Add-TaskScaleEvent 'Stop'
        if ($global:MockStopFailure) { return $false }
        $global:MockAlive = $false
        $global:MockApiReady = $false
        $global:MockPortOwnerPid = 0
        $statePath = Join-Path $script:MockWorkspace 'Launcher\State\koboldcpp-port-5001.json'
        if (Test-Path -LiteralPath $statePath) { Remove-Item -LiteralPath $statePath -Force }
        return $true
    }
    function Read-Host {
        param([string]$Prompt)
        if ($script:MockInput.Count -eq 0) { throw ('Unexpected Read-Host call: ' + $Prompt) }
        return [string]$script:MockInput.Dequeue()
    }
    function Clear-Host {}
    function Start-Sleep {
        param([int]$Seconds=0,[int]$Milliseconds=0)
        if ($global:MockAllowSleep) {
            $delay = [Math]::Max(1,($Seconds * 1000) + $Milliseconds)
            [System.Threading.Thread]::Sleep($delay)
        }
    }

    function New-SyntheticTaskScaleRun {
        param($Target,[string]$Kind)
        $run = New-TaskScaleRunBase -Target $Target -Kind $Kind
        $run.Status = 'CompletedWithLimit'
        $run.QualifierStatus = 'ManualSemanticReviewRequired'
        $run.QualificationTags = @('SyntheticOrchestrationRegression')
        $run.ProcessSnapshotAfter = Get-TaskScaleProcessSnapshot -ProcessId $Target.ProcessId
        return $run
    }
    function Invoke-TaskScaleLadder {
        param($Target)
        Add-TaskScaleEvent 'TaskScale'
        $null = Assert-TaskScaleRuntimeStable -Target $Target -Label 'Synthetic Task Scale ladder'
        $run = New-SyntheticTaskScaleRun -Target $Target -Kind 'TaskScale'
        [void]$run.TaskScaleCases.Add([pscustomobject]@{ CaseId='SYNTHETIC'; Status='Pass' })
        $script:TaskScaleCurrentRun = $run
        if ($global:MockForeignAtCleanup) {
            $global:MockPortOwnerPid = 49999
            Add-TaskScaleEvent 'ForeignListenerAtCleanup'
        }
        if ($global:MockQualificationFailure) { throw 'Synthetic qualification failure after managed start.' }
        return $run
    }
    function Invoke-SequentialDrift {
        param($Target)
        Add-TaskScaleEvent 'SequentialDrift'
        $run = New-SyntheticTaskScaleRun -Target $Target -Kind 'SequentialDrift'
        for ($turn=1; $turn -le 3; $turn++) {
            $null = Assert-TaskScaleRuntimeStable -Target $Target -Label ('Synthetic drift turn ' + $turn)
            [void]$global:MockTurnPids.Add([int]$Target.ProcessId)
            [void]$run.DriftTurns.Add([pscustomobject]@{ Turn=$turn; Status='Pass' })
            Add-TaskScaleEvent ('DriftTurn:' + $turn)
        }
        $script:TaskScaleCurrentRun = $run
        return $run
    }
    function Invoke-RefusalCalibration {
        param($Target)
        Add-TaskScaleEvent 'RefusalCalibration'
        $run = New-SyntheticTaskScaleRun -Target $Target -Kind 'RefusalCalibration'
        $run.Status = 'GeneratedPendingHumanReview'
        $run.QualifierStatus = 'ManualReviewOnly_NotPromotableWithoutReview'
        [void]$run.RefusalCases.Add([pscustomobject]@{ CaseId='SYNTHETIC'; Status='Generated' })
        $script:TaskScaleCurrentRun = $run
        return $run
    }

    # Normal Task Scale menu dispatch: real entrypoint -> real RuntimeManager start -> fake CoordinatorMode -> verified stop.
    Reset-TaskScaleScenario -Inputs @('1','1','1','','0')
    Show-TaskScaleMenu
    Assert-TaskScaleEqual $global:MockStartCalls 1 'Task Scale menu dispatch calls RuntimeManager start exactly once'
    Assert-TaskScaleEqual $global:MockLaunchCalls 1 'RuntimeManager dispatches the fake KoboldCpp CoordinatorMode launcher'
    Assert-TaskScaleEqual $global:MockStopCalls 1 'Task Scale completes through the RuntimeManager stop boundary'
    Assert-TaskScaleTest ($global:MockEvents -contains 'TaskScale') 'Task Scale menu dispatch reaches the Task Scale qualification entrypoint'
    Assert-TaskScaleTest (-not $global:MockAlive -and $global:MockPortOwnerPid -eq 0) 'Task Scale leaves no managed process or configured listener'
    $saved = Get-TaskScaleSavedRun
    Assert-TaskScaleEqual $saved.Status 'CompletedWithLimit' 'Task Scale evidence retains its qualification status after cleanup'
    Assert-TaskScaleTest ([bool]$saved.RuntimeLifecycle.CleanupVerified) 'Task Scale evidence records verified cleanup'

    # Sequential Drift retains one exact model, PID and conversation for every turn; only sequence boundary stops.
    Reset-TaskScaleScenario -Inputs @('2','1','1','','0')
    Show-TaskScaleMenu
    Assert-TaskScaleEqual $global:MockStartCalls 1 'Sequential Drift starts exactly one managed runtime'
    Assert-TaskScaleEqual $global:MockStopCalls 1 'Sequential Drift stops only once at sequence boundary'
    Assert-TaskScaleEqual $global:MockTurnPids.Count 3 'Sequential Drift executes three synthetic continuity turns'
    Assert-TaskScaleEqual (@($global:MockTurnPids | Select-Object -Unique).Count) 1 'All Sequential Drift turns use the same process identity'
    $events = @($global:MockEvents)
    $turn1 = [Array]::IndexOf($events,'DriftTurn:1')
    $turn3 = [Array]::IndexOf($events,'DriftTurn:3')
    $stopAt = [Array]::IndexOf($events,'Stop')
    Assert-TaskScaleTest ($turn1 -ge 0 -and $turn3 -gt $turn1 -and $stopAt -gt $turn3) 'Sequential Drift stop occurs after every turn, never between turns'
    $saved = Get-TaskScaleSavedRun
    Assert-TaskScaleEqual $saved.Kind 'SequentialDrift' 'Sequential Drift writes sequence evidence'
    Assert-TaskScaleEqual @($saved.DriftTurns).Count 3 'Sequential Drift evidence includes every synthetic turn'

    # Option 3 retains existing menu semantics: Task Scale, release, same tuple restart, then full Drift sequence.
    Reset-TaskScaleScenario -Inputs @('3','1','1','','0')
    Show-TaskScaleMenu
    Assert-TaskScaleEqual $global:MockStartCalls 2 'Run Both uses two distinct RuntimeManager start boundaries'
    Assert-TaskScaleEqual $global:MockLaunchCalls 2 'Run Both launches the same model twice at its independent-unit boundary'
    Assert-TaskScaleEqual $global:MockStopCalls 2 'Run Both releases each independent qualification unit'
    $events = @($global:MockEvents)
    $firstStop = [Array]::IndexOf($events,'Stop')
    $secondLaunch = -1
    for ($i=$firstStop+1; $i -lt $events.Count; $i++) {
        if ($events[$i] -eq 'Launch') { $secondLaunch=$i; break }
    }
    Assert-TaskScaleTest ($firstStop -ge 0 -and $secondLaunch -gt $firstStop) 'Run Both releases the first port before replacement launch'
    Assert-TaskScaleTest ([Array]::IndexOf($events,'DriftTurn:1') -gt $secondLaunch) 'Sequential Drift starts only after the second exact runtime is ready'
    Assert-TaskScaleEqual (@($global:MockTurnPids | Select-Object -Unique).Count) 1 'Run Both keeps one runtime across all Sequential Drift turns'

    # Refusal calibration still goes through the same verified lifecycle and remains manual-review-only.
    Reset-TaskScaleScenario -Inputs @('4','1','1','','0')
    Show-TaskScaleMenu
    Assert-TaskScaleEqual $global:MockStartCalls 1 'Refusal calibration starts through RuntimeManager'
    Assert-TaskScaleEqual $global:MockStopCalls 1 'Refusal calibration stops through RuntimeManager'
    $saved = Get-TaskScaleSavedRun
    Assert-TaskScaleEqual $saved.QualifierStatus 'ManualReviewOnly_NotPromotableWithoutReview' 'Refusal calibration remains non-promotable pending human review'

    # Exact-model mismatch is refused before any qualification call; the owned wrong model is cleaned up safely.
    Reset-TaskScaleScenario -Inputs @('1','1','','0')
    $global:MockWrongModel = $true
    Show-TaskScaleMenu
    Assert-TaskScaleTest (-not ($global:MockEvents -contains 'TaskScale')) 'Wrong API/state model is rejected before Task Scale dispatch'
    Assert-TaskScaleEqual $global:MockStopCalls 1 'Wrong but owned RuntimeManager model is stopped through verified cleanup'

    # Wrong context is refused by RuntimeManager before any qualification dispatch.
    Reset-TaskScaleScenario -Inputs @('1','1','','0')
    $global:MockWrongContext = $true
    Show-TaskScaleMenu
    Assert-TaskScaleTest (-not ($global:MockEvents -contains 'TaskScale')) 'Wrong applied context is rejected before qualification'
    Assert-TaskScaleEqual $global:MockStopCalls 1 'Wrong-context managed runtime is safely released'

    # API model identity must agree between RuntimeManager and PipelineEngine.
    Reset-TaskScaleScenario -Inputs @('1','1','','0')
    $global:MockPipelineApiModelId = 'different-api-model'
    Show-TaskScaleMenu
    Assert-TaskScaleTest (-not ($global:MockEvents -contains 'TaskScale')) 'Mismatched PipelineEngine/API model identity prevents qualification'
    Assert-TaskScaleEqual $global:MockStopCalls 1 'API identity mismatch is followed by managed cleanup'

    # Manual/unmanaged servers and foreign port owners are never terminated.
    Reset-TaskScaleScenario -Inputs @('1','1','','0')
    New-TaskScaleExistingRuntime -Managed $false -ForeignListener $false
    Show-TaskScaleMenu
    Assert-TaskScaleEqual $global:MockStopCalls 0 'Unmanaged/manual server is never sent to stop operation'
    Assert-TaskScaleTest $global:MockAlive 'Unmanaged/manual server remains untouched after refusal'
    Assert-TaskScaleTest (-not ($global:MockEvents -contains 'TaskScale')) 'Unmanaged/manual server cannot reach qualification'
    
    Reset-TaskScaleScenario -Inputs @('1','1','','0')
    New-TaskScaleExistingRuntime -Managed $true -ForeignListener $true
    Show-TaskScaleMenu
    Assert-TaskScaleEqual $global:MockStopCalls 0 'Foreign listener is never sent to stop operation'
    Assert-TaskScaleTest $global:MockAlive 'Foreign-listener process remains untouched after refusal'
    Assert-TaskScaleTest (-not ($global:MockEvents -contains 'TaskScale')) 'Foreign listener cannot reach qualification'

    # PID details and process creation identity must match the managed state.
    Reset-TaskScaleScenario -Inputs @('1','1','','0')
    $global:MockDetailsPidDelta = 1
    Show-TaskScaleMenu
    Assert-TaskScaleTest (-not ($global:MockEvents -contains 'TaskScale')) 'PID mismatch is rejected before qualification'
    Assert-TaskScaleEqual $global:MockStopCalls 1 'PID mismatch on an owned runtime triggers safe cleanup'

    Reset-TaskScaleScenario -Inputs @('1','1','','0')
    $global:MockCreationSkewSeconds = -180
    Show-TaskScaleMenu
    Assert-TaskScaleTest (-not ($global:MockEvents -contains 'TaskScale')) 'Process creation-time mismatch is rejected before qualification'
    Assert-TaskScaleEqual $global:MockStopCalls 1 'Creation-time mismatch on an owned runtime triggers safe cleanup'

    # RuntimeManager start failure is a cancellation/failure return, not a qualification success.
    Reset-TaskScaleScenario -Inputs @('1','1','','0')
    $global:MockStartFailure = $true
    Show-TaskScaleMenu
    Assert-TaskScaleTest (-not ($global:MockEvents -contains 'TaskScale')) 'RuntimeManager start failure cannot dispatch qualification'
    Assert-TaskScaleEqual $global:MockLaunchCalls 0 'Failed start does not invoke CoordinatorMode launcher'
    Assert-TaskScaleEqual $global:MockStopCalls 0 'Failed start with no runtime does not call stop'

    # Real RuntimeManager readiness loop is exercised with a fake process and no API readiness.
    Reset-TaskScaleScenario -Inputs @('1','1','','0')
    $global:MockNoApiReady = $true
    $global:MockAllowSleep = $true
    Show-TaskScaleMenu
    Assert-TaskScaleEqual $global:MockLaunchCalls 1 'Readiness-timeout scenario enters fake CoordinatorMode once'
    Assert-TaskScaleTest (-not ($global:MockEvents -contains 'TaskScale')) 'API readiness timeout prevents qualification'
    Assert-TaskScaleEqual $global:MockStopCalls 1 'Readiness timeout cleans up only the verified managed process'

    # Ownership changing between qualification and stop is refused and cannot become a success record.
    Reset-TaskScaleScenario -Inputs @('1','1','1','','0')
    $global:MockForeignAtCleanup = $true
    Show-TaskScaleMenu
    Assert-TaskScaleEqual $global:MockStopCalls 0 'Cleanup refuses after listener ownership changes to a foreign PID'
    $saved = Get-TaskScaleSavedRun
    Assert-TaskScaleEqual $saved.Status 'CleanupFailed' 'Cleanup refusal cannot leave a successful Task Scale status'
    Assert-TaskScaleEqual $saved.QualifierStatus 'CleanupFailed_NotPromotable' 'Cleanup refusal makes evidence explicitly non-promotable'

    # RuntimeManager stop failure also cannot leave a completed-success status.
    Reset-TaskScaleScenario -Inputs @('1','1','1','','0')
    $global:MockStopFailure = $true
    Show-TaskScaleMenu
    Assert-TaskScaleEqual $global:MockStopCalls 1 'Cleanup failure invokes exactly one RuntimeManager stop operation'
    $saved = Get-TaskScaleSavedRun
    Assert-TaskScaleEqual $saved.Status 'CleanupFailed' 'Stop failure cannot leave a successful Task Scale status'
    Assert-TaskScaleTest (-not [bool]$saved.RuntimeLifecycle.CleanupVerified) 'Stop failure does not mark cleanup verified'

    # Qualification failure preserves a failed status and still performs verified cleanup.
    Reset-TaskScaleScenario -Inputs @('1','1','1','','0')
    $global:MockQualificationFailure = $true
    Show-TaskScaleMenu
    Assert-TaskScaleEqual $global:MockStopCalls 1 'Qualification exception still crosses the cleanup boundary'
    $saved = Get-TaskScaleSavedRun
    Assert-TaskScaleEqual $saved.Status 'Failed' 'Qualification exception is not recorded as a successful run'
    Assert-TaskScaleEqual $saved.QualifierStatus 'Failed_NotPromotable' 'Qualification exception is explicitly non-promotable'

    # User cancellation before a model selection performs no runtime operation.
    Reset-TaskScaleScenario -Inputs @('1','0','','0')
    Show-TaskScaleMenu
    Assert-TaskScaleEqual $global:MockStartCalls 0 'Model-selection cancellation does not request a runtime start'
    Assert-TaskScaleEqual $global:MockStopCalls 0 'Model-selection cancellation does not request a runtime stop'

    Write-Host ('PASS: TaskScale/Sequential Drift RuntimeManager orchestration; assertions={0}; PowerShell={1}' -f $script:AssertionCount,$PSVersionTable.PSVersion) -ForegroundColor Green
}
finally {
    Remove-Item -LiteralPath (Split-Path -Parent $script:MockWorkspace) -Recurse -Force -ErrorAction SilentlyContinue
}) {
            return [pscustomobject]@{ value = [int]$global:MockApiContextSize }
        }
        throw ('Unexpected HTTP request in synthetic TaskScale test: ' + $Method + ' ' + $Uri)
    }

    $runnerPath = Join-Path $script:MockWorkspace 'Launcher\Modules\TaskScaleDrift\run.ps1'
    $moduleRoot = Split-Path -Parent $runnerPath
    . $runnerPath -WorkspaceRoot $script:MockWorkspace -ModuleRoot $moduleRoot -TestOnly

    $script:ActualStartOrSwitchModel = (Get-Command Start-OrSwitchModel -CommandType Function).ScriptBlock
    Set-Variable -Name koboldModule -Value $fakeLauncherPath -Scope Script

    function Get-PortOwnerProcessId {
        param([int]$LocalPort)
        return [int]$global:MockPortOwnerPid
    }
    function Get-ApiModelInfo {
        if (-not $global:MockApiReady) { return $null }
        return [pscustomobject]@{ Ready=$true; ModelIds=@([string]$global:MockManagerApiModelId); Reason='' }
    }
    function Get-ProcessDetails {
        param([int]$ProcessId)
        if (-not $global:MockAlive -or [int]$ProcessId -ne [int]$global:MockPid) { return $null }
        $reportedPid = [int]$global:MockPid + [int]$global:MockDetailsPidDelta
        return [pscustomobject]@{
            ProcessId = $reportedPid
            ParentProcessId = 1
            ExecutablePath = [string]$global:MockExePath
            CommandLine = [string]$global:MockCommandLine
            CreationDate = [datetime]$global:MockProcessCreatedAt
        }
    }
    function global:Get-Process {
        [CmdletBinding()]
        param([int]$Id)
        if (-not $global:MockAlive -or [int]$Id -ne [int]$global:MockPid) { return $null }
        return [pscustomobject]@{
            Id = [int]$global:MockPid
            WorkingSet64 = [long]1048576
            PrivateMemorySize64 = [long]524288
            CPU = 1.0
        }
    }
    function Get-TaskScaleProcessSnapshot {
        param([int]$ProcessId)
        return [pscustomobject]@{
            Available = $true
            ProcessId = [int]$ProcessId
            WorkingSetBytes = [long]1048576
            PrivateBytes = [long]524288
            CpuSeconds = 1.0
            CapturedAt = (Get-Date).ToString('o')
            Scope = 'Synthetic process fixture.'
        }
    }
    function Get-TaskScaleMachineSnapshot {
        return [pscustomobject]@{
            Cpu = 'Synthetic CPU'
            GpuNames = @('Synthetic GPU')
            GpuDriverVersions = @('0.0')
            PhysicalMemoryBytes = [long]8589934592
            OperatingSystem = 'Synthetic Windows'
            CapturedAt = (Get-Date).ToString('o')
            Purpose = 'Synthetic regression only.'
        }
    }
    function Start-OrSwitchModel {
        param([string]$TargetModelFile = '',[switch]$Quiet,[int]$ContextSizeOverride=0)
        $global:MockStartCalls++
        Add-TaskScaleEvent ('StartRequest:' + $TargetModelFile)
        if ($global:MockStartFailure) { return $false }
        return (& $script:ActualStartOrSwitchModel -TargetModelFile $TargetModelFile -Quiet:$Quiet -ContextSizeOverride $ContextSizeOverride)
    }
    function Stop-CurrentManagedRuntime {
        param([switch]$Quiet)
        $global:MockStopCalls++
        Add-TaskScaleEvent 'Stop'
        if ($global:MockStopFailure) { return $false }
        $global:MockAlive = $false
        $global:MockApiReady = $false
        $global:MockPortOwnerPid = 0
        $statePath = Join-Path $script:MockWorkspace 'Launcher\State\koboldcpp-port-5001.json'
        if (Test-Path -LiteralPath $statePath) { Remove-Item -LiteralPath $statePath -Force }
        return $true
    }
    function Read-Host {
        param([string]$Prompt)
        if ($script:MockInput.Count -eq 0) { throw ('Unexpected Read-Host call: ' + $Prompt) }
        return [string]$script:MockInput.Dequeue()
    }
    function Clear-Host {}
    function Start-Sleep {
        param([int]$Seconds=0,[int]$Milliseconds=0)
        if ($global:MockAllowSleep) {
            $delay = [Math]::Max(1,($Seconds * 1000) + $Milliseconds)
            [System.Threading.Thread]::Sleep($delay)
        }
    }

    function New-SyntheticTaskScaleRun {
        param($Target,[string]$Kind)
        $run = New-TaskScaleRunBase -Target $Target -Kind $Kind
        $run.Status = 'CompletedWithLimit'
        $run.QualifierStatus = 'ManualSemanticReviewRequired'
        $run.QualificationTags = @('SyntheticOrchestrationRegression')
        $run.ProcessSnapshotAfter = Get-TaskScaleProcessSnapshot -ProcessId $Target.ProcessId
        return $run
    }
    function Invoke-TaskScaleLadder {
        param($Target)
        Add-TaskScaleEvent 'TaskScale'
        $null = Assert-TaskScaleRuntimeStable -Target $Target -Label 'Synthetic Task Scale ladder'
        $run = New-SyntheticTaskScaleRun -Target $Target -Kind 'TaskScale'
        [void]$run.TaskScaleCases.Add([pscustomobject]@{ CaseId='SYNTHETIC'; Status='Pass' })
        $script:TaskScaleCurrentRun = $run
        if ($global:MockForeignAtCleanup) {
            $global:MockPortOwnerPid = 49999
            Add-TaskScaleEvent 'ForeignListenerAtCleanup'
        }
        if ($global:MockQualificationFailure) { throw 'Synthetic qualification failure after managed start.' }
        return $run
    }
    function Invoke-SequentialDrift {
        param($Target)
        Add-TaskScaleEvent 'SequentialDrift'
        $run = New-SyntheticTaskScaleRun -Target $Target -Kind 'SequentialDrift'
        for ($turn=1; $turn -le 3; $turn++) {
            $null = Assert-TaskScaleRuntimeStable -Target $Target -Label ('Synthetic drift turn ' + $turn)
            [void]$global:MockTurnPids.Add([int]$Target.ProcessId)
            [void]$run.DriftTurns.Add([pscustomobject]@{ Turn=$turn; Status='Pass' })
            Add-TaskScaleEvent ('DriftTurn:' + $turn)
        }
        $script:TaskScaleCurrentRun = $run
        return $run
    }
    function Invoke-RefusalCalibration {
        param($Target)
        Add-TaskScaleEvent 'RefusalCalibration'
        $run = New-SyntheticTaskScaleRun -Target $Target -Kind 'RefusalCalibration'
        $run.Status = 'GeneratedPendingHumanReview'
        $run.QualifierStatus = 'ManualReviewOnly_NotPromotableWithoutReview'
        [void]$run.RefusalCases.Add([pscustomobject]@{ CaseId='SYNTHETIC'; Status='Generated' })
        $script:TaskScaleCurrentRun = $run
        return $run
    }

    # Normal Task Scale menu dispatch: real entrypoint -> real RuntimeManager start -> fake CoordinatorMode -> verified stop.
    Reset-TaskScaleScenario -Inputs @('1','1','1','','0')
    Show-TaskScaleMenu
    Assert-TaskScaleEqual $global:MockStartCalls 1 'Task Scale menu dispatch calls RuntimeManager start exactly once'
    Assert-TaskScaleEqual $global:MockLaunchCalls 1 'RuntimeManager dispatches the fake KoboldCpp CoordinatorMode launcher'
    Assert-TaskScaleEqual $global:MockStopCalls 1 'Task Scale completes through the RuntimeManager stop boundary'
    Assert-TaskScaleTest ($global:MockEvents -contains 'TaskScale') 'Task Scale menu dispatch reaches the Task Scale qualification entrypoint'
    Assert-TaskScaleTest (-not $global:MockAlive -and $global:MockPortOwnerPid -eq 0) 'Task Scale leaves no managed process or configured listener'
    $saved = Get-TaskScaleSavedRun
    Assert-TaskScaleEqual $saved.Status 'CompletedWithLimit' 'Task Scale evidence retains its qualification status after cleanup'
    Assert-TaskScaleTest ([bool]$saved.RuntimeLifecycle.CleanupVerified) 'Task Scale evidence records verified cleanup'

    # Sequential Drift retains one exact model, PID and conversation for every turn; only sequence boundary stops.
    Reset-TaskScaleScenario -Inputs @('2','1','1','','0')
    Show-TaskScaleMenu
    Assert-TaskScaleEqual $global:MockStartCalls 1 'Sequential Drift starts exactly one managed runtime'
    Assert-TaskScaleEqual $global:MockStopCalls 1 'Sequential Drift stops only once at sequence boundary'
    Assert-TaskScaleEqual $global:MockTurnPids.Count 3 'Sequential Drift executes three synthetic continuity turns'
    Assert-TaskScaleEqual (@($global:MockTurnPids | Select-Object -Unique).Count) 1 'All Sequential Drift turns use the same process identity'
    $events = @($global:MockEvents)
    $turn1 = [Array]::IndexOf($events,'DriftTurn:1')
    $turn3 = [Array]::IndexOf($events,'DriftTurn:3')
    $stopAt = [Array]::IndexOf($events,'Stop')
    Assert-TaskScaleTest ($turn1 -ge 0 -and $turn3 -gt $turn1 -and $stopAt -gt $turn3) 'Sequential Drift stop occurs after every turn, never between turns'
    $saved = Get-TaskScaleSavedRun
    Assert-TaskScaleEqual $saved.Kind 'SequentialDrift' 'Sequential Drift writes sequence evidence'
    Assert-TaskScaleEqual @($saved.DriftTurns).Count 3 'Sequential Drift evidence includes every synthetic turn'

    # Option 3 retains existing menu semantics: Task Scale, release, same tuple restart, then full Drift sequence.
    Reset-TaskScaleScenario -Inputs @('3','1','1','','0')
    Show-TaskScaleMenu
    Assert-TaskScaleEqual $global:MockStartCalls 2 'Run Both uses two distinct RuntimeManager start boundaries'
    Assert-TaskScaleEqual $global:MockLaunchCalls 2 'Run Both launches the same model twice at its independent-unit boundary'
    Assert-TaskScaleEqual $global:MockStopCalls 2 'Run Both releases each independent qualification unit'
    $events = @($global:MockEvents)
    $firstStop = [Array]::IndexOf($events,'Stop')
    $secondLaunch = -1
    for ($i=$firstStop+1; $i -lt $events.Count; $i++) {
        if ($events[$i] -eq 'Launch') { $secondLaunch=$i; break }
    }
    Assert-TaskScaleTest ($firstStop -ge 0 -and $secondLaunch -gt $firstStop) 'Run Both releases the first port before replacement launch'
    Assert-TaskScaleTest ([Array]::IndexOf($events,'DriftTurn:1') -gt $secondLaunch) 'Sequential Drift starts only after the second exact runtime is ready'
    Assert-TaskScaleEqual (@($global:MockTurnPids | Select-Object -Unique).Count) 1 'Run Both keeps one runtime across all Sequential Drift turns'

    # Refusal calibration still goes through the same verified lifecycle and remains manual-review-only.
    Reset-TaskScaleScenario -Inputs @('4','1','1','','0')
    Show-TaskScaleMenu
    Assert-TaskScaleEqual $global:MockStartCalls 1 'Refusal calibration starts through RuntimeManager'
    Assert-TaskScaleEqual $global:MockStopCalls 1 'Refusal calibration stops through RuntimeManager'
    $saved = Get-TaskScaleSavedRun
    Assert-TaskScaleEqual $saved.QualifierStatus 'ManualReviewOnly_NotPromotableWithoutReview' 'Refusal calibration remains non-promotable pending human review'

    # Exact-model mismatch is refused before any qualification call; the owned wrong model is cleaned up safely.
    Reset-TaskScaleScenario -Inputs @('1','1','','0')
    $global:MockWrongModel = $true
    Show-TaskScaleMenu
    Assert-TaskScaleTest (-not ($global:MockEvents -contains 'TaskScale')) 'Wrong API/state model is rejected before Task Scale dispatch'
    Assert-TaskScaleEqual $global:MockStopCalls 1 'Wrong but owned RuntimeManager model is stopped through verified cleanup'

    # Wrong context is refused by RuntimeManager before any qualification dispatch.
    Reset-TaskScaleScenario -Inputs @('1','1','','0')
    $global:MockWrongContext = $true
    Show-TaskScaleMenu
    Assert-TaskScaleTest (-not ($global:MockEvents -contains 'TaskScale')) 'Wrong applied context is rejected before qualification'
    Assert-TaskScaleEqual $global:MockStopCalls 1 'Wrong-context managed runtime is safely released'

    # API model identity must agree between RuntimeManager and PipelineEngine.
    Reset-TaskScaleScenario -Inputs @('1','1','','0')
    $global:MockPipelineApiModelId = 'different-api-model'
    Show-TaskScaleMenu
    Assert-TaskScaleTest (-not ($global:MockEvents -contains 'TaskScale')) 'Mismatched PipelineEngine/API model identity prevents qualification'
    Assert-TaskScaleEqual $global:MockStopCalls 1 'API identity mismatch is followed by managed cleanup'

    # Manual/unmanaged servers and foreign port owners are never terminated.
    Reset-TaskScaleScenario -Inputs @('1','1','','0')
    New-TaskScaleExistingRuntime -Managed $false -ForeignListener $false
    Show-TaskScaleMenu
    Assert-TaskScaleEqual $global:MockStopCalls 0 'Unmanaged/manual server is never sent to stop operation'
    Assert-TaskScaleTest $global:MockAlive 'Unmanaged/manual server remains untouched after refusal'
    Assert-TaskScaleTest (-not ($global:MockEvents -contains 'TaskScale')) 'Unmanaged/manual server cannot reach qualification'
    
    Reset-TaskScaleScenario -Inputs @('1','1','','0')
    New-TaskScaleExistingRuntime -Managed $true -ForeignListener $true
    Show-TaskScaleMenu
    Assert-TaskScaleEqual $global:MockStopCalls 0 'Foreign listener is never sent to stop operation'
    Assert-TaskScaleTest $global:MockAlive 'Foreign-listener process remains untouched after refusal'
    Assert-TaskScaleTest (-not ($global:MockEvents -contains 'TaskScale')) 'Foreign listener cannot reach qualification'

    # PID details and process creation identity must match the managed state.
    Reset-TaskScaleScenario -Inputs @('1','1','','0')
    $global:MockDetailsPidDelta = 1
    Show-TaskScaleMenu
    Assert-TaskScaleTest (-not ($global:MockEvents -contains 'TaskScale')) 'PID mismatch is rejected before qualification'
    Assert-TaskScaleEqual $global:MockStopCalls 1 'PID mismatch on an owned runtime triggers safe cleanup'

    Reset-TaskScaleScenario -Inputs @('1','1','','0')
    $global:MockCreationSkewSeconds = -180
    Show-TaskScaleMenu
    Assert-TaskScaleTest (-not ($global:MockEvents -contains 'TaskScale')) 'Process creation-time mismatch is rejected before qualification'
    Assert-TaskScaleEqual $global:MockStopCalls 1 'Creation-time mismatch on an owned runtime triggers safe cleanup'

    # RuntimeManager start failure is a cancellation/failure return, not a qualification success.
    Reset-TaskScaleScenario -Inputs @('1','1','','0')
    $global:MockStartFailure = $true
    Show-TaskScaleMenu
    Assert-TaskScaleTest (-not ($global:MockEvents -contains 'TaskScale')) 'RuntimeManager start failure cannot dispatch qualification'
    Assert-TaskScaleEqual $global:MockLaunchCalls 0 'Failed start does not invoke CoordinatorMode launcher'
    Assert-TaskScaleEqual $global:MockStopCalls 0 'Failed start with no runtime does not call stop'

    # Real RuntimeManager readiness loop is exercised with a fake process and no API readiness.
    Reset-TaskScaleScenario -Inputs @('1','1','','0')
    $global:MockNoApiReady = $true
    $global:MockAllowSleep = $true
    Show-TaskScaleMenu
    Assert-TaskScaleEqual $global:MockLaunchCalls 1 'Readiness-timeout scenario enters fake CoordinatorMode once'
    Assert-TaskScaleTest (-not ($global:MockEvents -contains 'TaskScale')) 'API readiness timeout prevents qualification'
    Assert-TaskScaleEqual $global:MockStopCalls 1 'Readiness timeout cleans up only the verified managed process'

    # Ownership changing between qualification and stop is refused and cannot become a success record.
    Reset-TaskScaleScenario -Inputs @('1','1','1','','0')
    $global:MockForeignAtCleanup = $true
    Show-TaskScaleMenu
    Assert-TaskScaleEqual $global:MockStopCalls 0 'Cleanup refuses after listener ownership changes to a foreign PID'
    $saved = Get-TaskScaleSavedRun
    Assert-TaskScaleEqual $saved.Status 'CleanupFailed' 'Cleanup refusal cannot leave a successful Task Scale status'
    Assert-TaskScaleEqual $saved.QualifierStatus 'CleanupFailed_NotPromotable' 'Cleanup refusal makes evidence explicitly non-promotable'

    # RuntimeManager stop failure also cannot leave a completed-success status.
    Reset-TaskScaleScenario -Inputs @('1','1','1','','0')
    $global:MockStopFailure = $true
    Show-TaskScaleMenu
    Assert-TaskScaleEqual $global:MockStopCalls 1 'Cleanup failure invokes exactly one RuntimeManager stop operation'
    $saved = Get-TaskScaleSavedRun
    Assert-TaskScaleEqual $saved.Status 'CleanupFailed' 'Stop failure cannot leave a successful Task Scale status'
    Assert-TaskScaleTest (-not [bool]$saved.RuntimeLifecycle.CleanupVerified) 'Stop failure does not mark cleanup verified'

    # Qualification failure preserves a failed status and still performs verified cleanup.
    Reset-TaskScaleScenario -Inputs @('1','1','1','','0')
    $global:MockQualificationFailure = $true
    Show-TaskScaleMenu
    Assert-TaskScaleEqual $global:MockStopCalls 1 'Qualification exception still crosses the cleanup boundary'
    $saved = Get-TaskScaleSavedRun
    Assert-TaskScaleEqual $saved.Status 'Failed' 'Qualification exception is not recorded as a successful run'
    Assert-TaskScaleEqual $saved.QualifierStatus 'Failed_NotPromotable' 'Qualification exception is explicitly non-promotable'

    # User cancellation before a model selection performs no runtime operation.
    Reset-TaskScaleScenario -Inputs @('1','0','','0')
    Show-TaskScaleMenu
    Assert-TaskScaleEqual $global:MockStartCalls 0 'Model-selection cancellation does not request a runtime start'
    Assert-TaskScaleEqual $global:MockStopCalls 0 'Model-selection cancellation does not request a runtime stop'

    Write-Host ('PASS: TaskScale/Sequential Drift RuntimeManager orchestration; assertions={0}; PowerShell={1}' -f $script:AssertionCount,$PSVersionTable.PSVersion) -ForegroundColor Green
}
finally {
    Remove-Item -LiteralPath (Split-Path -Parent $script:MockWorkspace) -Recurse -Force -ErrorAction SilentlyContinue
}