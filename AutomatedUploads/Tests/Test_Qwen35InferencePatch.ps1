[CmdletBinding()]
param()
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$workspaceRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$modulePath = Join-Path $workspaceRoot 'Launcher\Modules\Qwen35Inference\run.ps1'
$manifestPath = Join-Path $workspaceRoot 'Launcher\Modules\Qwen35Inference\module.json'
$registryPath = Join-Path $workspaceRoot 'Config\InferenceRuntimes\Qwen35RuntimeRegistry.json'
$downloaderPath = Join-Path $workspaceRoot 'Tools\Qwen35RuntimeKit\Download_Qwen35_InferenceRuntimes.ps1'
$builderPath = Join-Path $workspaceRoot 'Tools\Qwen35RuntimeKit\Build_RustingStrataExperimental.ps1'
$lifecyclePath = Join-Path $workspaceRoot 'Launcher\Modules\Qwen35Inference\RustingStrataLifecycle.ps1'
$hashWorkerPath = Join-Path $workspaceRoot 'Launcher\Modules\Qwen35Inference\Hash_Qwen36Model.ps1'
$installerPath = Join-Path $workspaceRoot 'Tools\Qwen35RuntimeKit\Install_Qwen35Inference_v0.2.7.ps1'
foreach ($path in @($modulePath,$manifestPath,$registryPath,$downloaderPath,$builderPath,$lifecyclePath,$hashWorkerPath,$installerPath)) {
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw ('FAIL: required file missing: ' + $path) }
}
$moduleText = Get-Content -LiteralPath $modulePath -Raw -Encoding UTF8
$lifecycleText = Get-Content -LiteralPath $lifecyclePath -Raw -Encoding UTF8
$hashWorkerText = Get-Content -LiteralPath $hashWorkerPath -Raw -Encoding UTF8
$downloaderText = Get-Content -LiteralPath $downloaderPath -Raw -Encoding UTF8
$builderText = Get-Content -LiteralPath $builderPath -Raw -Encoding UTF8
$manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
$registry = Get-Content -LiteralPath $registryPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ([string]$manifest.Id -ne 'qwen35-inference-benchmarks') { throw 'FAIL: module ID mismatch.' }
if ([string]$registry.RegistryId -ne 'Qwen35_Inference_Runtime_Registry' -or [int]$registry.SchemaVersion -ne 1) { throw 'FAIL: registry identity/schema mismatch.' }
if ([int]$manifest.VersionMajor -ne 0 -or [int]$manifest.VersionMinor -ne 2 -or [int]$manifest.VersionPatch -ne 7) { throw 'FAIL: module manifest must be version 0.2.7.' }
if (@($manifest.RequiredPaths) -notcontains 'Tools\Qwen35RuntimeKit\Build_RustingStrataExperimental.ps1') { throw 'FAIL: module manifest does not require the experimental build script.' }

$qwen36 = @($registry.Models | Where-Object { $_.ModelId -eq 'Qwen3.6-35B-A3B-UD-Q2_K_XL' })
$swift = @($registry.Models | Where-Object { $_.ModelId -eq 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS' })
if (@($registry.Models).Count -ne 2 -or $qwen36.Count -ne 1 -or $swift.Count -ne 1) { throw 'FAIL: registry must retain exactly the Qwen3.6 and staged Swift Qwen4 model entries.' }
if ([string]$qwen36[0].KnownSha256 -ne '96b9c0af5c77a4ecaabe3983175112b5ece763261c1ece12b2494b692a70dad7') { throw 'FAIL: Qwen3.6 model SHA-256 pin mismatch.' }
if ([int]$registry.ExecutionPolicy.ConcurrentGenerations -ne 1 -or -not [bool]$registry.ExecutionPolicy.RuntimeManagerIsolation) { throw 'FAIL: serial execution/runtime-manager isolation policy was weakened.' }

$stable = @($qwen36[0].RuntimeCandidates | Where-Object { $_.RuntimeId -eq 'RustingStrata-1.8.8-Vulkan' })
if ($stable.Count -ne 1 -or [string]$stable[0].ExpectedSha256 -ne '7f9540076886255edeb8fc82a15295bb688ce1fd23b2cc4015673e353f1d4e5a') { throw 'FAIL: stable RustingStrata v1.8.8 hash pin changed.' }
if ([string]$stable[0].ExecutableRelativePath -ne 'Applications\Other\RustingStrata\v1.8.8\rustingstrata.exe') { throw 'FAIL: stable RustingStrata installation path changed.' }

$experimental = @($qwen36[0].RuntimeCandidates | Where-Object { $_.RuntimeId -eq 'RustingStrata-main-1b0149cd6fa2-Vulkan-RDNA2-Experimental' })
if ($experimental.Count -ne 1) { throw 'FAIL: experimental RustingStrata runtime candidate missing or ambiguous.' }
if ([string]$experimental[0].SourceCommit -ne '1b0149cd6fa264df2d0ae3a5901c792becca262a') { throw 'FAIL: experimental RustingStrata source commit pin mismatch.' }
if ([string]$experimental[0].BuildManifestRelativePath -ne 'Applications\Other\RustingStrata\Experimental\main-1b0149cd\localai-build-manifest.json') { throw 'FAIL: experimental build manifest path changed.' }
if ([string]$experimental[0].ExecutableRelativePath -ne 'Applications\Other\RustingStrata\Experimental\main-1b0149cd\rustingstrata.exe') { throw 'FAIL: experimental executable path changed.' }
if ([string]$experimental[0].RequiredEnvironment[0].Name -ne 'STRATA_VK_GEMMI_SINGLE' -or [string]$experimental[0].RequiredEnvironment[0].Value -ne '1') { throw 'FAIL: experimental Vulkan GEMMI opt-in must be explicit and value 1.' }
if ([string]$experimental[0].QualificationStatus -ne 'UnqualifiedOnTarget') { throw 'FAIL: experimental runtime must remain unqualified until target gates pass.' }

$llamaLatest = @($qwen36[0].RuntimeCandidates | Where-Object { $_.RuntimeId -eq 'llama.cpp-b13689-Vulkan' })
if ($llamaLatest.Count -ne 1 -or [Int64]$llamaLatest[0].PackageBytes -ne 31168276) { throw 'FAIL: llama.cpp b13689 package size/entry mismatch.' }
if ([string]$llamaLatest[0].ExpectedSha256 -ne '3511cbf8e60bcaa85bc11d5ad52ac5f1524992f76ff96f260975c1d8215c00f5') { throw 'FAIL: llama.cpp b13689 package SHA-256 pin mismatch.' }
if ([string]$llamaLatest[0].QualificationStatus -ne 'UnqualifiedOnTarget') { throw 'FAIL: llama.cpp b13689 must remain unqualified on target.' }

if ($moduleText -notmatch 'RustingStrataLifecycle.ps1' -or $moduleText -notmatch 'Start-Qwen36Server' -or $moduleText -notmatch 'Stop-Qwen36Server') { throw 'FAIL: Qwen3.6 lifecycle adapter is not integrated.' }
if ($moduleText -notmatch 'Qwen36RustingStrataExperimentalGate.json' -or $moduleText -notmatch 'Qwen36RustingStrataExperimentalServer.json') { throw 'FAIL: experimental gate and server evidence must use separate state files.' }
foreach ($menuChoice in @('10','11','12','13','14','15','16')) {
    if ($moduleText -notmatch ("(?m)^\s*'"+$menuChoice+"'\s*\{")) { throw ('FAIL: menu action missing: ' + $menuChoice) }
}
foreach ($functionName in @('Build-ExperimentalRustingStrata','Qualify-ExperimentalRustingStrataQwen36','Start-ExperimentalRustingStrataQwen36','Stop-ExperimentalRustingStrataQwen36','Run-ExperimentalRustingStrataTechnicalBenchmark')) {
    if ([regex]::Matches($moduleText,'(?im)^\s*function\s+'+[regex]::Escape($functionName)+'\s*\{').Count -ne 1) { throw ('FAIL: experimental lifecycle function must exist exactly once: '+$functionName) }
}

foreach ($required in @(
    'QWEN36_RUNTIME_OK','/health','/v1/models','/v1/chat/completions','/api/unload','Get-Qwen36Ownership',
    'device-coherent memory','RX\s*6600M','SmokeRepetitions=3','StoppedAfterFailedLoad','ExitedUnknownCause','Invoke-Qwen36ApiUnload','StopFailurePhase','UnloadStatus','ProcessStopMethod','Get-Qwen36PortListenerInfo','Format-Qwen36PortListenerInfo','OwningProcess',
    'STRATA_VK_GEMMI_SINGLE','EnvironmentVariableTarget]::Process','BuildManifestPath','SourceCommit'
)) {
    if ($lifecycleText -notmatch $required) { throw ('FAIL: lifecycle requirement missing: ' + $required) }
}
# Server state schema regression: all lifecycle-mutated fields must exist at launch.
$serverStateInitializer = [regex]::Match($lifecycleText,'(?m)^\s*\$state\s*=\s*\[pscustomobject\]@\{([^\r\n]+)\}')
if (-not $serverStateInitializer.Success) { throw 'FAIL: Qwen server-state initializer could not be located.' }
foreach ($fieldPattern in @(
    "ApiModelId=''",
    "SmokeStatus='NotRun'",
    'SmokeRepetitions=0',
    "SmokeRecordPath=''",
    "LastHealthStatus='NotChecked'",
    "StoppedAt=''",
    "StopPhase='NotStarted'",
    "StopFailurePhase=''",
    "StopFailure=''",
    "UnloadStatus='NotAttempted'",
    "ProcessStopMethod=''",
    "StopUpdatedAt=''",
    "StopMessage=''"
)) {
    if ($serverStateInitializer.Groups[1].Value -notmatch [regex]::Escape($fieldPattern)) {
        throw ('FAIL: server state does not predeclare mutable lifecycle field: '+$fieldPattern)
    }
}
$stopStart = $lifecycleText.IndexOf('function Stop-Qwen36Server {')
$benchmarkStart = $lifecycleText.IndexOf('function Invoke-Qwen36Benchmark {',$stopStart)
if ($stopStart -lt 0 -or $benchmarkStart -le $stopStart) { throw 'FAIL: stop/recovery function boundaries are missing.' }
$stopFunctionText = $lifecycleText.Substring($stopStart,$benchmarkStart-$stopStart)
if ($stopFunctionText -notmatch '\$state\s*=\s*Initialize-Qwen36ServerState\s+-State\s+\$state') {
    throw 'FAIL: stop/recovery must normalize older state records before reading optional fields.'
}
if ($stopFunctionText -notmatch 'Invoke-Qwen36ApiUnload' -or $stopFunctionText -notmatch 'UnloadStatus\s*=\s*''Confirmed''') {
    throw 'FAIL: stop must use and record the positive API unload acknowledgement.'
}
if ($stopFunctionText -notmatch 'StopFailurePhase' -or $stopFunctionText -notmatch 'StopPhase\s*=\s*''Failed''') {
    throw 'FAIL: a failed stop must persist its exact phase and error without deleting the active state.'
}
if ($stopFunctionText -match 'health\.unloaded|unloaded=true was not observed') {
    throw 'FAIL: stop must not wait for the auto-unload health state after explicit POST /api/unload.'
}
$unloadStart = $lifecycleText.IndexOf('function Invoke-Qwen36ApiUnload {')
$unloadEnd = $lifecycleText.IndexOf('function Stop-Qwen36Server {',$unloadStart)
if ($unloadStart -lt 0 -or $unloadEnd -le $unloadStart) { throw 'FAIL: API unload helper boundaries are missing.' }
$unloadFunctionText = $lifecycleText.Substring($unloadStart,$unloadEnd-$unloadStart)
foreach ($required in @('/api/unload','status=ok','success=true','unloaded=true','waiting','TimeoutSeconds = 300')) {
    if ($unloadFunctionText -notmatch [regex]::Escape($required)) { throw ('FAIL: API unload helper is missing required check: '+$required) }
}
if ($unloadFunctionText -match 'for\s*\(\$i\s*=\s*0;\$i\s*-lt\s*30') {
    throw 'FAIL: API unload helper must not poll /health for explicit-unload acknowledgement.'
}
if ([regex]::Matches($lifecycleText,'(?im)^\s*function\s+Initialize-Qwen36ServerState\s*\{').Count -ne 1) {
    throw 'FAIL: server-state compatibility initializer must exist exactly once.'
}

foreach ($functionName in @('Get-Qwen36Runtime','Invoke-Qwen36Preflight','Get-Qwen36Status','Start-Qwen36Server','Stop-Qwen36Server','Invoke-Qwen36Benchmark')) {
    $functionPattern = '(?im)^\s*function\s+' + [regex]::Escape($functionName) + '\s*\{'
    if ([regex]::Matches($lifecycleText,$functionPattern).Count -ne 1) { throw ('FAIL: lifecycle function must be defined exactly once: ' + $functionName) }
}
if ($lifecycleText -notmatch 'oldEnvironment' -or $lifecycleText -notmatch 'RequiredEnvironment' -or $lifecycleText -notmatch 'RuntimeEnvironment=\$gate.RuntimeEnvironment') { throw 'FAIL: process-local experimental environment snapshot/restore and provenance are missing.' }
if ($lifecycleText -notmatch 'BuildManifestRelativePath' -or $lifecycleText -notmatch 'ExecutableSha256') { throw 'FAIL: experimental executable hash is not anchored to the build manifest.' }
if (-not $lifecycleText.Contains('device-coherent memory\s+yes') -or -not $lifecycleText.Contains('RX\s*6600M')) { throw 'FAIL: exact RX 6600M and device-coherent-memory requirements are missing.' }

if ($downloaderText -notmatch '\[switch\]\$Qwen36Only' -or $downloaderText -notmatch '\[switch\]\$LlamaCppB13689Only' -or $downloaderText -notmatch '\[switch\]\$LlamaCppB13515Only') { throw 'FAIL: explicit Qwen36-only, llama.cpp b13515-only and b13689-only downloader modes are required.' }
if ($downloaderText -notmatch 'b13689-bin-win-vulkan-x64\.zip' -or $downloaderText -notmatch '3511cbf8e60bcaa85bc11d5ad52ac5f1524992f76ff96f260975c1d8215c00f5' -or $downloaderText -notmatch '31168276') { throw 'FAIL: b13689 release asset/hash/size pin missing.' }
if (-not $downloaderText.Contains('if ($LlamaCppB13689Only)') -or -not $downloaderText.Contains('if ($LlamaCppB13515Only)') -or $downloaderText -notmatch 'return') { throw 'FAIL: isolated b13515/b13689 downloader modes missing.' }

foreach ($required in @(
    '1b0149cd6fa264df2d0ae3a5901c792becca262a','RustingStudio/RustingStrata.git',
    'rust-version','1\.95\.0','cargo build --release --locked','CARGO_BUILD_JOBS=4',
    'VsDevCmd.bat','vswhere.exe','STRATA_VK_GEMMI_SINGLE','ExecutableSha256',
    'BelowNormal','FreePhysicalMemory','NoInferenceStarted'
)) {
    if ($builderText -notmatch $required) { throw ('FAIL: experimental builder requirement missing: '+$required) }
}
if ($builderText -match '(?i)(winget|choco)\s+install|rustup\s+toolchain\s+install') { throw 'FAIL: builder must not silently install Rust/MSVC toolchains.' }
if ($builderText -notmatch 'git -C|Invoke-GitChecked' -or $builderText -notmatch 'checkout.*FETCH_HEAD') { throw 'FAIL: builder must fetch and checkout a detached pinned source commit.' }

if ([string]$swift[0].PleSourcePath -ne 'E:\RAG\Qwen4-35B-A3B-ngram-Q8_0.gguf_file') { throw 'FAIL: Qwen4 PLE path changed.' }
if ([Int64]$swift[0].PleSizeBytes -ne 21760487616) { throw 'FAIL: Qwen4 PLE size pin mismatch.' }
if ([string]$swift[0].PleSha256 -ne '537fac733dd303202d4d13e517fd27eb0726b4e6452a45ae6540fa5db067ba0e') { throw 'FAIL: Qwen4 PLE SHA-256 pin mismatch.' }
if ([string]$swift[0].Runtime.SourceCommit -ne 'bb3381bda362cfac82dd15ae5ff791f95672f9ce') { throw 'FAIL: PolyStrata source commit pin mismatch.' }
if ([string]$swift[0].Runtime.InitialSafeProfile.Mtp -notmatch 'upstream default on') { throw 'FAIL: initial Qwen4 MTP baseline policy changed unexpectedly.' }
if ([int]$swift[0].Runtime.ApiPort -ne 8082) { throw 'FAIL: PolyStrata port must remain isolated on 8082.' }
if ([int]$swift[0].Runtime.BenchmarkMaxTokens -ne 128 -or (@($swift[0].Runtime.BenchmarkPromptTokens) -join ',') -ne '1024,4096') { throw 'FAIL: Swift Qwen4 first benchmark workload changed unexpectedly.' }
if ($moduleText -notmatch 'RuntimeConfigSnapshot=\$runtimeConfigSnapshot' -or $moduleText -notmatch 'Test-LocalTcpPortListening') { throw 'FAIL: PolyStrata benchmark provenance or existing-server guard is missing.' }


$hashFunctionStart = $lifecycleText.IndexOf('function Get-Qwen36Sha256 {')
$hashFunctionEnd = $lifecycleText.IndexOf('function Write-Qwen36Json {',$hashFunctionStart)
if ($hashFunctionStart -lt 0 -or $hashFunctionEnd -le $hashFunctionStart) { throw 'FAIL: bounded streaming hash function boundaries missing.' }
$hashFunctionText = $lifecycleText.Substring($hashFunctionStart,$hashFunctionEnd-$hashFunctionStart)
if ($hashFunctionText -match 'Get-FileHash') { throw 'FAIL: model hash function must use explicit bounded streaming, not an opaque full-operation cmdlet.' }
foreach ($required in @(
    'FileOptions]::SequentialScan','FileOptions]::Asynchronous','BeginRead','EndRead','WaitOne(250)',
    'TransformBlock','Write-Progress','1 MiB buffer','ETA','File length changed'
)) {
    if ($hashFunctionText -notmatch [regex]::Escape($required)) { throw ('FAIL: streaming hash/progress requirement missing: '+$required) }
}
foreach ($required in @(
    'Is64BitPowerShellProcess','Is64BitOperatingSystem','FreePhysicalMemoryBytes',
    'FreeVirtualMemoryBytes','PowerShellPrivateBytes','Win32_PageFileUsage',
    '.preflight.json','SystemAfterFailure','ModelSha256'
)) {
    if ($lifecycleText -notmatch [regex]::Escape($required)) { throw ('FAIL: preflight memory/architecture diagnostics missing: '+$required) }
}
$preflightRecordMatch = [regex]::Match($lifecycleText,'(?s)\$preflightRecord\s*=\s*\[pscustomobject\]@\{(.*?)\r?\n\s{4}\}')
if (-not $preflightRecordMatch.Success) { throw 'FAIL: preflight diagnostic record schema could not be located.' }
foreach ($field in @(
    'HashWorkerProcessId','HashWorkerResultPath','HashSupervisorRecordPath','SystemAfterHashWorker',
    'ActualModelSha256','ModelHashCompletedAt','ActualRuntimeSha256','GateStatus','GateReason',
    'FailureType','Failure','SystemAfterFailure','CompletedAt'
)) {
    if ($preflightRecordMatch.Groups[1].Value -notmatch ('(?m)^\s*'+[regex]::Escape($field)+'\s*=')) {
        throw ('FAIL: preflight diagnostic record does not predeclare mutable property: '+$field)
    }
}
if ($lifecycleText -notmatch 'function Set-Qwen36RecordProperty') {
    throw 'FAIL: preflight diagnostic updates need a safe add-or-update property helper.'
}
if ($lifecycleText -notmatch 'WaitForExit\(1000\)' -or $lifecycleText -notmatch 'waiting for child process' -or $lifecycleText -notmatch 'ExternalPhaseElapsedSeconds') {
    throw 'FAIL: external runtime waits must display an indeterminate heartbeat and record elapsed time.'
}
if ($lifecycleText -notmatch 'RuntimeHashElapsedSeconds' -or $lifecycleText -notmatch 'RuntimeHashMiBPerSecond' -or $lifecycleText -notmatch 'RuntimeBytes') {
    throw 'FAIL: runtime executable hash must record size, elapsed time and throughput.'
}
if ($lifecycleText -notmatch 'stdout\.log' -or $lifecycleText -notmatch 'stderr\.log' -or $lifecycleText -notmatch 'EvidenceStatus' -or $lifecycleText -notmatch 'ProcessId') {
    throw 'FAIL: raw child output, process identity and successful evidence status must be retained.'
}
if ($lifecycleText -notmatch 'PreflightInProgress' -or $lifecycleText -notmatch 'PreflightFailed') {
    throw 'FAIL: each new qualification must invalidate a stale gate and persist failure state.'
}
if ($moduleText -notmatch 'Hash_Qwen36Model.ps1' -or $moduleText -notmatch 'HashWorkerScriptPath') {
    throw 'FAIL: Qwen preflight must receive the separately packaged hash worker path.'
}
foreach ($required in @(
    'function Invoke-Qwen36HashWorker','Start-Process','WaitForExit\(1000\)',
    'hash-progress\.json','hash-worker\.json','hash-supervisor\.json',
    'ControllerSystemBefore','ControllerSystemAfter','WorkerResultPath',
    'No inference process or system-wide cache was terminated'
)) {
    if ($lifecycleText -notmatch $required) { throw ('FAIL: isolated hash-worker supervision requirement missing: '+$required) }
}
foreach ($required in @(
    'Get-Qwen36Sha256','ProgressPath','SystemBefore','SystemAfter','WorkerProcessId',
    'SystemAfterFailure','exit 2'
)) {
    if ($hashWorkerText -notmatch [regex]::Escape($required)) { throw ('FAIL: hash-worker result/diagnostic contract missing: '+$required) }
}
if ($hashWorkerText -match 'Stop-Process|Clear-StandbyList|EmptyStandbyList') {
    throw 'FAIL: hash worker must not stop inference processes or purge system-wide caches.'
}

if ($lifecycleText -notmatch '32-bit PowerShell process was detected' -or $lifecycleText -notmatch 'running under 32-bit PowerShell') {
    throw 'FAIL: 32-bit PowerShell must be rejected on a 64-bit OS before large-file hashing.'
}

# Parse all shipped PowerShell source using the target Windows PowerShell parser.
$parseFiles = @(
    (Join-Path $workspaceRoot 'Launcher\Modules\Qwen35Inference\run.ps1'),
    (Join-Path $workspaceRoot 'Launcher\Modules\Qwen35Inference\RustingStrataLifecycle.ps1'),
    (Join-Path $workspaceRoot 'Launcher\Modules\Qwen35Inference\Hash_Qwen36Model.ps1'),
    (Join-Path $workspaceRoot 'Tools\Qwen35RuntimeKit\Download_Qwen35_InferenceRuntimes.ps1'),
    (Join-Path $workspaceRoot 'Tools\Qwen35RuntimeKit\Build_RustingStrataExperimental.ps1'),
    (Join-Path $workspaceRoot 'Tools\Qwen35RuntimeKit\Install_Qwen35Inference_v0.2.7.ps1'),
    $PSCommandPath
)
foreach ($file in $parseFiles) {
    $tokens = $null; $errors = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile($file,[ref]$tokens,[ref]$errors)
    if (@($errors).Count -gt 0) { throw ('FAIL: PowerShell parse errors in {0}: {1}' -f $file,(@($errors | ForEach-Object { $_.Message }) -join '; ')) }
}

# Functional Windows PowerShell test of the isolated worker and its supervisor.
$workerTestRoot = Join-Path $env:TEMP ('LocalAI_QwenHashWorkerTest_' + [Guid]::NewGuid().ToString('N'))
$workerTestLogs = Join-Path $workerTestRoot 'Logs'
try {
    New-Item -ItemType Directory -Path $workerTestRoot -Force | Out-Null
    $samplePath = Join-Path $workerTestRoot 'known-sample.bin'
    $sampleBytes = New-Object byte[] (4MB)
    for ($i=0; $i -lt $sampleBytes.Length; $i++) { $sampleBytes[$i] = [byte](($i*31)%251) }
    [System.IO.File]::WriteAllBytes($samplePath,$sampleBytes)
    $expectedSampleHash = (Get-FileHash -LiteralPath $samplePath -Algorithm SHA256).Hash.ToLowerInvariant()

    . $lifecyclePath
    $recordProbe = [pscustomobject]@{SchemaVersion=1}
    Set-Qwen36RecordProperty -Record $recordProbe -Name 'FailureType' -Value 'SyntheticFailure'
    Set-Qwen36RecordProperty -Record $recordProbe -Name 'SchemaVersion' -Value 2
    if ([string]$recordProbe.FailureType -ne 'SyntheticFailure' -or [int]$recordProbe.SchemaVersion -ne 2) {
        throw 'FAIL: safe diagnostic record property add/update helper did not preserve values.'
    }
    # A v0.2.5 saved state lacks newer optional members; recovery must normalize it safely.
    $legacyServerState = [pscustomobject]@{SchemaVersion=1;RunId='legacy-test';Status='Loading';ProcessId=123}
    $legacyServerState = Initialize-Qwen36ServerState -State $legacyServerState
    $legacyDefaults = @(
        @{Name='LastHealthStatus';Value='NotChecked'},
        @{Name='ApiModelId';Value=''},
        @{Name='SmokeStatus';Value='NotRun'},
        @{Name='SmokeRepetitions';Value=0},
        @{Name='SmokeRecordPath';Value=''},
        @{Name='StoppedAt';Value=''},
        @{Name='StopPhase';Value='NotStarted'},
        @{Name='StopFailurePhase';Value=''},
        @{Name='StopFailure';Value=''},
        @{Name='UnloadStatus';Value='NotAttempted'},
        @{Name='ProcessStopMethod';Value=''},
        @{Name='StopUpdatedAt';Value=''},
        @{Name='StopMessage';Value=''}
    )
    foreach ($field in $legacyDefaults) {
        $property = $legacyServerState.PSObject.Properties[[string]$field.Name]
        if ($null -eq $property -or [string]$property.Value -ne [string]$field.Value) {
            throw ('FAIL: legacy server state normalization failed for '+$field.Name)
        }
    }
    # Exercise the exact member writes that previously failed under StrictMode.
    $legacyServerState.LastHealthStatus='LoadingOrUnavailable'
    $legacyServerState.ApiModelId='SyntheticModel'
    $legacyServerState.SmokeStatus='Passed'
    $legacyServerState.SmokeRepetitions=3
    $legacyServerState.SmokeRecordPath='synthetic-smoke.json'
    $legacyServerState.StoppedAt=(Get-Date).ToString('o')

    # Functional API unload contract test. The mock proves the controller consumes
    # POST /api/unload's positive response and does not poll /health for unloaded=true.
    $script:Qwen36ApiMockCalls = New-Object System.Collections.ArrayList
    $script:Qwen36ApiMockWaiting = 0
    $script:Qwen36ApiMockUnloadResponse = [pscustomobject]@{status='ok';success=$true;unloaded=$true;model='synthetic-qwen'}
    function Invoke-RestMethod {
        param([string]$Uri,[string]$Method,[string]$ContentType,[string]$Body,[int]$TimeoutSec)
        [void]$script:Qwen36ApiMockCalls.Add([pscustomobject]@{Uri=$Uri;Method=$Method;TimeoutSec=$TimeoutSec})
        if ($Uri -match '/health -Path $samplePath -WorkerScriptPath $hashWorkerPath -RunRoot $workerTestLogs -Label 'CI isolated hash worker self-test'
    if ([string]$workerTest.ActualSha256 -ne $expectedSampleHash) { throw 'FAIL: isolated worker SHA-256 differs from the known sample hash.' }
    if (-not (Test-Path -LiteralPath $workerTest.WorkerResultPath -PathType Leaf)) { throw 'FAIL: isolated worker result JSON was not created.' }
    if (-not (Test-Path -LiteralPath $workerTest.SupervisorRecordPath -PathType Leaf)) { throw 'FAIL: controller supervisor record was not created.' }

    $workerResult = Get-Content -LiteralPath $workerTest.WorkerResultPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $supervisorRecord = Get-Content -LiteralPath $workerTest.SupervisorRecordPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $progressRecord = Get-Content -LiteralPath ([string]$supervisorRecord.ProgressPath) -Raw -Encoding UTF8 | ConvertFrom-Json
    if ([string]$workerResult.Status -ne 'Completed' -or [string]$supervisorRecord.Status -ne 'Completed') { throw 'FAIL: worker/supervisor completion state was not recorded as Completed.' }
    if ([string]$progressRecord.Status -ne 'Completed' -or [int]$progressRecord.PercentComplete -ne 100) { throw 'FAIL: final hash progress record is missing or incomplete.' }
    if ([int]$workerResult.WorkerProcessId -eq [int]$PID) { throw 'FAIL: hash worker was not isolated from the controller process.' }
    if (Get-Process -Id ([int]$workerResult.WorkerProcessId) -ErrorAction SilentlyContinue) { throw 'FAIL: hash worker process remained alive after successful completion.' }

    # Exercise external-process launch, stdout capture and evidence writing without GPU/model load.
    $cmdPath = Join-Path $env:WINDIR 'System32\cmd.exe'
    if (-not (Test-Path -LiteralPath $cmdPath -PathType Leaf)) { throw 'FAIL: cmd.exe unavailable for synthetic CLI evidence test.' }
    $cliTest = Invoke-Qwen36Cli -Executable $cmdPath -Arguments @('/c','echo','QWEN_CLI_RECORD_TEST') -ModelId 'SyntheticTestModel' -ModelPath $samplePath -ModelHash 'synthetic-model-hash' -RuntimeHash 'synthetic-runtime-hash' -Label 'CI synthetic external-process record test' -RunRoot $workerTestLogs -CooldownSeconds 0 -RuntimeId 'SyntheticTestRuntime' -EnvironmentVariables @{}
    if ([int]$cliTest.ExitCode -ne 0) { throw ('FAIL: synthetic CLI child exit code was ' + $cliTest.ExitCode) }
    if ([string]$cliTest.EvidenceStatus -ne 'Complete') { throw ('FAIL: synthetic CLI evidence finalization failed: ' + [string]$cliTest.EvidenceError) }
    if (-not (Test-Path -LiteralPath ([string]$cliTest.JsonPath) -PathType Leaf)) { throw 'FAIL: synthetic CLI JSON evidence missing.' }
    if (-not (Test-Path -LiteralPath ([string]$cliTest.StdOutPath) -PathType Leaf)) { throw 'FAIL: synthetic CLI raw stdout log missing.' }
    $cliRecord = Get-Content -LiteralPath ([string]$cliTest.JsonPath) -Raw -Encoding UTF8 | ConvertFrom-Json
    if ([int]$cliRecord.ExitCode -ne 0 -or [string]$cliRecord.EvidenceStatus -ne 'Complete') { throw 'FAIL: synthetic CLI JSON record has invalid exit/evidence status.' }
    if ([string]$cliRecord.StdOut -notmatch 'QWEN_CLI_RECORD_TEST') { throw 'FAIL: synthetic CLI stdout marker was not captured.' }
} finally {
    if (Test-Path -LiteralPath $workerTestRoot -PathType Container) {
        Remove-Item -LiteralPath $workerTestRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}

Write-Host 'PASS: functional isolated worker hash test, synthetic API unload acknowledgement/waiting-gate tests, owner-aware port diagnostics, synthetic external-process CLI evidence test, Qwen3.6 lifecycle state-schema and legacy-recovery checks, stable runtime pins, isolated 64-bit hash worker with bounded-memory streaming SHA-256, progress supervision and before/after memory diagnostics, worker-scoped failure recovery, no system-wide cache purge, experimental source/build pins, optional llama.cpp b13689 pins, serial execution, RX 6600M/coherent-memory gate, safe unload ownership, Qwen4 PLE pins and shipped PowerShell syntax.' -ForegroundColor Green
Write-Host 'NOTE: Static validation only. It does not fetch/build RustingStrata, download a llama runtime, load a model or qualify the target GPU.' -ForegroundColor Yellow
) {
            return [pscustomobject]@{status='ok';waiting=[int]$script:Qwen36ApiMockWaiting}
        }
        if ($Uri -match '/api/unload -Path $samplePath -WorkerScriptPath $hashWorkerPath -RunRoot $workerTestLogs -Label 'CI isolated hash worker self-test'
    if ([string]$workerTest.ActualSha256 -ne $expectedSampleHash) { throw 'FAIL: isolated worker SHA-256 differs from the known sample hash.' }
    if (-not (Test-Path -LiteralPath $workerTest.WorkerResultPath -PathType Leaf)) { throw 'FAIL: isolated worker result JSON was not created.' }
    if (-not (Test-Path -LiteralPath $workerTest.SupervisorRecordPath -PathType Leaf)) { throw 'FAIL: controller supervisor record was not created.' }

    $workerResult = Get-Content -LiteralPath $workerTest.WorkerResultPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $supervisorRecord = Get-Content -LiteralPath $workerTest.SupervisorRecordPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $progressRecord = Get-Content -LiteralPath ([string]$supervisorRecord.ProgressPath) -Raw -Encoding UTF8 | ConvertFrom-Json
    if ([string]$workerResult.Status -ne 'Completed' -or [string]$supervisorRecord.Status -ne 'Completed') { throw 'FAIL: worker/supervisor completion state was not recorded as Completed.' }
    if ([string]$progressRecord.Status -ne 'Completed' -or [int]$progressRecord.PercentComplete -ne 100) { throw 'FAIL: final hash progress record is missing or incomplete.' }
    if ([int]$workerResult.WorkerProcessId -eq [int]$PID) { throw 'FAIL: hash worker was not isolated from the controller process.' }
    if (Get-Process -Id ([int]$workerResult.WorkerProcessId) -ErrorAction SilentlyContinue) { throw 'FAIL: hash worker process remained alive after successful completion.' }

    # Exercise external-process launch, stdout capture and evidence writing without GPU/model load.
    $cmdPath = Join-Path $env:WINDIR 'System32\cmd.exe'
    if (-not (Test-Path -LiteralPath $cmdPath -PathType Leaf)) { throw 'FAIL: cmd.exe unavailable for synthetic CLI evidence test.' }
    $cliTest = Invoke-Qwen36Cli -Executable $cmdPath -Arguments @('/c','echo','QWEN_CLI_RECORD_TEST') -ModelId 'SyntheticTestModel' -ModelPath $samplePath -ModelHash 'synthetic-model-hash' -RuntimeHash 'synthetic-runtime-hash' -Label 'CI synthetic external-process record test' -RunRoot $workerTestLogs -CooldownSeconds 0 -RuntimeId 'SyntheticTestRuntime' -EnvironmentVariables @{}
    if ([int]$cliTest.ExitCode -ne 0) { throw ('FAIL: synthetic CLI child exit code was ' + $cliTest.ExitCode) }
    if ([string]$cliTest.EvidenceStatus -ne 'Complete') { throw ('FAIL: synthetic CLI evidence finalization failed: ' + [string]$cliTest.EvidenceError) }
    if (-not (Test-Path -LiteralPath ([string]$cliTest.JsonPath) -PathType Leaf)) { throw 'FAIL: synthetic CLI JSON evidence missing.' }
    if (-not (Test-Path -LiteralPath ([string]$cliTest.StdOutPath) -PathType Leaf)) { throw 'FAIL: synthetic CLI raw stdout log missing.' }
    $cliRecord = Get-Content -LiteralPath ([string]$cliTest.JsonPath) -Raw -Encoding UTF8 | ConvertFrom-Json
    if ([int]$cliRecord.ExitCode -ne 0 -or [string]$cliRecord.EvidenceStatus -ne 'Complete') { throw 'FAIL: synthetic CLI JSON record has invalid exit/evidence status.' }
    if ([string]$cliRecord.StdOut -notmatch 'QWEN_CLI_RECORD_TEST') { throw 'FAIL: synthetic CLI stdout marker was not captured.' }
} finally {
    if (Test-Path -LiteralPath $workerTestRoot -PathType Container) {
        Remove-Item -LiteralPath $workerTestRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}

Write-Host 'PASS: functional isolated worker hash test, synthetic external CLI process/evidence test,  Qwen3.6 lifecycle state-schema and legacy-recovery checks, stable runtime pins, isolated 64-bit hash worker with bounded-memory streaming SHA-256, progress supervision and before/after memory diagnostics, worker-scoped failure recovery, no system-wide cache purge, experimental source/build pins, optional llama.cpp b13689 pins, serial execution, RX 6600M/coherent-memory gate, safe unload ownership, Qwen4 PLE pins and shipped PowerShell syntax.' -ForegroundColor Green
Write-Host 'NOTE: Static validation only. It does not fetch/build RustingStrata, download a llama runtime, load a model or qualify the target GPU.' -ForegroundColor Yellow
) { return $script:Qwen36ApiMockUnloadResponse }
        throw ('Unexpected synthetic API request: '+$Uri)
    }
    try {
        $apiUnload = Invoke-Qwen36ApiUnload -ApiBaseUri 'http://127.0.0.1:8081'
        if (-not $apiUnload.Success -or -not $apiUnload.Unloaded) { throw 'FAIL: positive API unload acknowledgement was not accepted.' }
        if ($script:Qwen36ApiMockCalls.Count -ne 2 -or [string]$script:Qwen36ApiMockCalls[1].Uri -notmatch '/api/unload -Path $samplePath -WorkerScriptPath $hashWorkerPath -RunRoot $workerTestLogs -Label 'CI isolated hash worker self-test'
    if ([string]$workerTest.ActualSha256 -ne $expectedSampleHash) { throw 'FAIL: isolated worker SHA-256 differs from the known sample hash.' }
    if (-not (Test-Path -LiteralPath $workerTest.WorkerResultPath -PathType Leaf)) { throw 'FAIL: isolated worker result JSON was not created.' }
    if (-not (Test-Path -LiteralPath $workerTest.SupervisorRecordPath -PathType Leaf)) { throw 'FAIL: controller supervisor record was not created.' }

    $workerResult = Get-Content -LiteralPath $workerTest.WorkerResultPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $supervisorRecord = Get-Content -LiteralPath $workerTest.SupervisorRecordPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $progressRecord = Get-Content -LiteralPath ([string]$supervisorRecord.ProgressPath) -Raw -Encoding UTF8 | ConvertFrom-Json
    if ([string]$workerResult.Status -ne 'Completed' -or [string]$supervisorRecord.Status -ne 'Completed') { throw 'FAIL: worker/supervisor completion state was not recorded as Completed.' }
    if ([string]$progressRecord.Status -ne 'Completed' -or [int]$progressRecord.PercentComplete -ne 100) { throw 'FAIL: final hash progress record is missing or incomplete.' }
    if ([int]$workerResult.WorkerProcessId -eq [int]$PID) { throw 'FAIL: hash worker was not isolated from the controller process.' }
    if (Get-Process -Id ([int]$workerResult.WorkerProcessId) -ErrorAction SilentlyContinue) { throw 'FAIL: hash worker process remained alive after successful completion.' }

    # Exercise external-process launch, stdout capture and evidence writing without GPU/model load.
    $cmdPath = Join-Path $env:WINDIR 'System32\cmd.exe'
    if (-not (Test-Path -LiteralPath $cmdPath -PathType Leaf)) { throw 'FAIL: cmd.exe unavailable for synthetic CLI evidence test.' }
    $cliTest = Invoke-Qwen36Cli -Executable $cmdPath -Arguments @('/c','echo','QWEN_CLI_RECORD_TEST') -ModelId 'SyntheticTestModel' -ModelPath $samplePath -ModelHash 'synthetic-model-hash' -RuntimeHash 'synthetic-runtime-hash' -Label 'CI synthetic external-process record test' -RunRoot $workerTestLogs -CooldownSeconds 0 -RuntimeId 'SyntheticTestRuntime' -EnvironmentVariables @{}
    if ([int]$cliTest.ExitCode -ne 0) { throw ('FAIL: synthetic CLI child exit code was ' + $cliTest.ExitCode) }
    if ([string]$cliTest.EvidenceStatus -ne 'Complete') { throw ('FAIL: synthetic CLI evidence finalization failed: ' + [string]$cliTest.EvidenceError) }
    if (-not (Test-Path -LiteralPath ([string]$cliTest.JsonPath) -PathType Leaf)) { throw 'FAIL: synthetic CLI JSON evidence missing.' }
    if (-not (Test-Path -LiteralPath ([string]$cliTest.StdOutPath) -PathType Leaf)) { throw 'FAIL: synthetic CLI raw stdout log missing.' }
    $cliRecord = Get-Content -LiteralPath ([string]$cliTest.JsonPath) -Raw -Encoding UTF8 | ConvertFrom-Json
    if ([int]$cliRecord.ExitCode -ne 0 -or [string]$cliRecord.EvidenceStatus -ne 'Complete') { throw 'FAIL: synthetic CLI JSON record has invalid exit/evidence status.' }
    if ([string]$cliRecord.StdOut -notmatch 'QWEN_CLI_RECORD_TEST') { throw 'FAIL: synthetic CLI stdout marker was not captured.' }
} finally {
    if (Test-Path -LiteralPath $workerTestRoot -PathType Container) {
        Remove-Item -LiteralPath $workerTestRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}

Write-Host 'PASS: functional isolated worker hash test, synthetic external CLI process/evidence test,  Qwen3.6 lifecycle state-schema and legacy-recovery checks, stable runtime pins, isolated 64-bit hash worker with bounded-memory streaming SHA-256, progress supervision and before/after memory diagnostics, worker-scoped failure recovery, no system-wide cache purge, experimental source/build pins, optional llama.cpp b13689 pins, serial execution, RX 6600M/coherent-memory gate, safe unload ownership, Qwen4 PLE pins and shipped PowerShell syntax.' -ForegroundColor Green
Write-Host 'NOTE: Static validation only. It does not fetch/build RustingStrata, download a llama runtime, load a model or qualify the target GPU.' -ForegroundColor Yellow
) {
            throw 'FAIL: successful API unload must use one preflight health request and one POST /api/unload, with no post-unload health poll.'
        }

        $script:Qwen36ApiMockCalls.Clear()
        $script:Qwen36ApiMockWaiting = 1
        $waitingRejected = $false
        try { [void](Invoke-Qwen36ApiUnload -ApiBaseUri 'http://127.0.0.1:8081') } catch { $waitingRejected = $true }
        if (-not $waitingRejected -or $script:Qwen36ApiMockCalls.Count -ne 1) {
            throw 'FAIL: API unload must refuse an active/queued request before POST.'
        }

        $script:Qwen36ApiMockCalls.Clear()
        $script:Qwen36ApiMockWaiting = 0
        $script:Qwen36ApiMockUnloadResponse = [pscustomobject]@{status='ok';success=$true;unloaded=$false;model='synthetic-qwen'}
        $badUnloadRejected = $false
        try { [void](Invoke-Qwen36ApiUnload -ApiBaseUri 'http://127.0.0.1:8081') } catch { $badUnloadRejected = $true }
        if (-not $badUnloadRejected -or $script:Qwen36ApiMockCalls.Count -ne 2) {
            throw 'FAIL: API unload must reject a response without unloaded=true.'
        }

        $portSummary = Format-Qwen36PortListenerInfo -Listeners @([pscustomobject]@{ProcessId=4321;Executable='C:\RustingStrata\rustingstrata.exe';CommandLine='rustingstrata serve';OwnerKnown=$true})
        if ($portSummary -notmatch 'PID 4321' -or $portSummary -notmatch 'rustingstrata.exe') {
            throw 'FAIL: occupied-port diagnostics did not identify the listener process.'
        }
    } finally {
        Remove-Item Function:\Invoke-RestMethod -ErrorAction SilentlyContinue
    }

    $workerTest = Invoke-Qwen36HashWorker -Path $samplePath -WorkerScriptPath $hashWorkerPath -RunRoot $workerTestLogs -Label 'CI isolated hash worker self-test'
    if ([string]$workerTest.ActualSha256 -ne $expectedSampleHash) { throw 'FAIL: isolated worker SHA-256 differs from the known sample hash.' }
    if (-not (Test-Path -LiteralPath $workerTest.WorkerResultPath -PathType Leaf)) { throw 'FAIL: isolated worker result JSON was not created.' }
    if (-not (Test-Path -LiteralPath $workerTest.SupervisorRecordPath -PathType Leaf)) { throw 'FAIL: controller supervisor record was not created.' }

    $workerResult = Get-Content -LiteralPath $workerTest.WorkerResultPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $supervisorRecord = Get-Content -LiteralPath $workerTest.SupervisorRecordPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $progressRecord = Get-Content -LiteralPath ([string]$supervisorRecord.ProgressPath) -Raw -Encoding UTF8 | ConvertFrom-Json
    if ([string]$workerResult.Status -ne 'Completed' -or [string]$supervisorRecord.Status -ne 'Completed') { throw 'FAIL: worker/supervisor completion state was not recorded as Completed.' }
    if ([string]$progressRecord.Status -ne 'Completed' -or [int]$progressRecord.PercentComplete -ne 100) { throw 'FAIL: final hash progress record is missing or incomplete.' }
    if ([int]$workerResult.WorkerProcessId -eq [int]$PID) { throw 'FAIL: hash worker was not isolated from the controller process.' }
    if (Get-Process -Id ([int]$workerResult.WorkerProcessId) -ErrorAction SilentlyContinue) { throw 'FAIL: hash worker process remained alive after successful completion.' }

    # Exercise external-process launch, stdout capture and evidence writing without GPU/model load.
    $cmdPath = Join-Path $env:WINDIR 'System32\cmd.exe'
    if (-not (Test-Path -LiteralPath $cmdPath -PathType Leaf)) { throw 'FAIL: cmd.exe unavailable for synthetic CLI evidence test.' }
    $cliTest = Invoke-Qwen36Cli -Executable $cmdPath -Arguments @('/c','echo','QWEN_CLI_RECORD_TEST') -ModelId 'SyntheticTestModel' -ModelPath $samplePath -ModelHash 'synthetic-model-hash' -RuntimeHash 'synthetic-runtime-hash' -Label 'CI synthetic external-process record test' -RunRoot $workerTestLogs -CooldownSeconds 0 -RuntimeId 'SyntheticTestRuntime' -EnvironmentVariables @{}
    if ([int]$cliTest.ExitCode -ne 0) { throw ('FAIL: synthetic CLI child exit code was ' + $cliTest.ExitCode) }
    if ([string]$cliTest.EvidenceStatus -ne 'Complete') { throw ('FAIL: synthetic CLI evidence finalization failed: ' + [string]$cliTest.EvidenceError) }
    if (-not (Test-Path -LiteralPath ([string]$cliTest.JsonPath) -PathType Leaf)) { throw 'FAIL: synthetic CLI JSON evidence missing.' }
    if (-not (Test-Path -LiteralPath ([string]$cliTest.StdOutPath) -PathType Leaf)) { throw 'FAIL: synthetic CLI raw stdout log missing.' }
    $cliRecord = Get-Content -LiteralPath ([string]$cliTest.JsonPath) -Raw -Encoding UTF8 | ConvertFrom-Json
    if ([int]$cliRecord.ExitCode -ne 0 -or [string]$cliRecord.EvidenceStatus -ne 'Complete') { throw 'FAIL: synthetic CLI JSON record has invalid exit/evidence status.' }
    if ([string]$cliRecord.StdOut -notmatch 'QWEN_CLI_RECORD_TEST') { throw 'FAIL: synthetic CLI stdout marker was not captured.' }
} finally {
    if (Test-Path -LiteralPath $workerTestRoot -PathType Container) {
        Remove-Item -LiteralPath $workerTestRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}

Write-Host 'PASS: functional isolated worker hash test, synthetic external CLI process/evidence test,  Qwen3.6 lifecycle state-schema and legacy-recovery checks, stable runtime pins, isolated 64-bit hash worker with bounded-memory streaming SHA-256, progress supervision and before/after memory diagnostics, worker-scoped failure recovery, no system-wide cache purge, experimental source/build pins, optional llama.cpp b13689 pins, serial execution, RX 6600M/coherent-memory gate, safe unload ownership, Qwen4 PLE pins and shipped PowerShell syntax.' -ForegroundColor Green
Write-Host 'NOTE: Static validation only. It does not fetch/build RustingStrata, download a llama runtime, load a model or qualify the target GPU.' -ForegroundColor Yellow
