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
