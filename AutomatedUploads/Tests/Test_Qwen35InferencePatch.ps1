[CmdletBinding()]
param()
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$workspaceRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$modulePath = Join-Path $workspaceRoot 'Launcher\Modules\Qwen35Inference\run.ps1'
$manifestPath = Join-Path $workspaceRoot 'Launcher\Modules\Qwen35Inference\module.json'
$registryPath = Join-Path $workspaceRoot 'Config\InferenceRuntimes\Qwen35RuntimeRegistry.json'
$downloaderPath = Join-Path $workspaceRoot 'Tools\Qwen35RuntimeKit\Download_Qwen35_InferenceRuntimes.ps1'
$lifecyclePath = Join-Path $workspaceRoot 'Launcher\Modules\Qwen35Inference\RustingStrataLifecycle.ps1'
foreach ($path in @($modulePath,$manifestPath,$registryPath,$downloaderPath,$lifecyclePath)) {
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw ('FAIL: required file missing: ' + $path) }
}
$moduleText = Get-Content -LiteralPath $modulePath -Raw -Encoding UTF8

$manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
$registry = Get-Content -LiteralPath $registryPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ([string]$manifest.Id -ne 'qwen35-inference-benchmarks') { throw 'FAIL: module ID mismatch.' }
if ([string]$registry.RegistryId -ne 'Qwen35_Inference_Runtime_Registry' -or [int]$registry.SchemaVersion -ne 1) { throw 'FAIL: registry identity/schema mismatch.' }
if ([int]$manifest.VersionMinor -lt 2) { throw 'FAIL: Qwen module version was not advanced for the lifecycle implementation.' }
$qwen36Pinned = $registry.Models | Where-Object { $_.ModelId -eq 'Qwen3.6-35B-A3B-UD-Q2_K_XL' } | Select-Object -First 1
if ([string]$qwen36Pinned.KnownSha256 -ne '96b9c0af5c77a4ecaabe3983175112b5ece763261c1ece12b2494b692a70dad7') { throw 'FAIL: Qwen3.6 model SHA-256 pin mismatch.' }
$qwen36Runtime = $qwen36Pinned.RuntimeCandidates | Where-Object { $_.RuntimeId -eq 'RustingStrata-1.8.8-Vulkan' } | Select-Object -First 1
if ([string]$qwen36Runtime.ExpectedSha256 -ne '7f9540076886255edeb8fc82a15295bb688ce1fd23b2cc4015673e353f1d4e5a') { throw 'FAIL: RustingStrata v1.8.8 executable SHA-256 pin mismatch.' }
if ([string]$qwen36Runtime.ExecutableRelativePath -ne 'Applications\Other\RustingStrata\v1.8.8\rustingstrata.exe') { throw 'FAIL: RustingStrata install path changed unexpectedly.' }
if ($moduleText -notmatch 'RustingStrataLifecycle.ps1' -or $moduleText -notmatch 'Start-Qwen36Server' -or $moduleText -notmatch 'Stop-Qwen36Server') { throw 'FAIL: Qwen3.6 lifecycle adapter is not integrated into the module.' }
if (@($manifest.RequiredPaths) -notcontains 'Launcher\Modules\Qwen35Inference\RustingStrataLifecycle.ps1') { throw 'FAIL: module manifest does not require the lifecycle adapter.' }
if ($moduleText -notmatch 'Qwen3.6 first' -or $moduleText -match 'Configure/build Swift Qwen4 PolyStrata HIP runtime') { throw 'FAIL: Qwen3.6-first gated menu policy is missing or Swift Qwen4 was exposed prematurely.' }
$lifecycleText = Get-Content -LiteralPath $lifecyclePath -Raw -Encoding UTF8
foreach ($required in @('QWEN36_RUNTIME_OK','/health','/v1/models','/v1/chat/completions','/api/unload','Get-Qwen36Ownership','device-coherent memory','RX\s*6600M','SmokeRepetitions=3','StoppedAfterFailedLoad','ExitedOrCrashed')) {
    if ($lifecycleText -notmatch $required) { throw ('FAIL: lifecycle requirement missing: ' + $required) }
}
foreach ($functionName in @('Get-Qwen36Runtime','Invoke-Qwen36Preflight','Get-Qwen36Status','Start-Qwen36Server','Stop-Qwen36Server','Invoke-Qwen36Benchmark')) {
    $functionPattern = '(?im)^\s*function\s+' + [regex]::Escape($functionName) + '\s*\{'
    if ([regex]::Matches($lifecycleText,$functionPattern).Count -ne 1) { throw ('FAIL: lifecycle function must be defined exactly once: ' + $functionName) }
}
$downloaderText = Get-Content -LiteralPath $downloaderPath -Raw -Encoding UTF8
if ($downloaderText -notmatch '\[switch\]\$Qwen36Only' -or $downloaderText -notmatch 'Qwen36Only mode') { throw 'FAIL: RustingStrata-only download mode is missing.' }
if ([int]$registry.ExecutionPolicy.ConcurrentGenerations -ne 1) { throw 'FAIL: concurrency must be exactly one.' }
if (@($registry.Models).Count -ne 2) { throw 'FAIL: expected exactly two model entries.' }
$qwen36 = @($registry.Models | Where-Object { $_.ModelId -eq 'Qwen3.6-35B-A3B-UD-Q2_K_XL' })
$swift = @($registry.Models | Where-Object { $_.ModelId -eq 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS' })
if ($qwen36.Count -ne 1 -or $swift.Count -ne 1) { throw 'FAIL: model identities are not unique.' }
if ([string]$swift[0].PleSourcePath -ne 'E:\RAG\Qwen4-35B-A3B-ngram-Q8_0.gguf_file') { throw 'FAIL: Qwen4 PLE path changed unexpectedly.' }
if ([Int64]$swift[0].PleSizeBytes -ne 21760487616) { throw 'FAIL: Qwen4 PLE size pin mismatch.' }
if ([string]$swift[0].PleSha256 -ne '537fac733dd303202d4d13e517fd27eb0726b4e6452a45ae6540fa5db067ba0e') { throw 'FAIL: Qwen4 PLE SHA-256 pin mismatch.' }
if ([string]$swift[0].Runtime.SourceCommit -ne 'bb3381bda362cfac82dd15ae5ff791f95672f9ce') { throw 'FAIL: PolyStrata source commit pin mismatch.' }
if ([string]$swift[0].Runtime.InitialSafeProfile.Mtp -notmatch 'upstream default on') { throw 'FAIL: initial Qwen4 MTP baseline policy changed unexpectedly.' }
if ([int]$swift[0].Runtime.ApiPort -ne 8082) { throw 'FAIL: PolyStrata port must remain isolated on 8082.' }
if ([int]$swift[0].Runtime.BenchmarkMaxTokens -ne 128 -or (@($swift[0].Runtime.BenchmarkPromptTokens) -join ',') -ne '1024,4096') { throw 'FAIL: Swift Qwen4 first benchmark workload changed unexpectedly.' }
if ($moduleText -notmatch 'RuntimeConfigSnapshot=\$runtimeConfigSnapshot' -or $moduleText -notmatch 'Test-LocalTcpPortListening') { throw 'FAIL: PolyStrata benchmark provenance or existing-server guard is missing.' }

# Parse all shipped PowerShell source using the target machine's built-in PowerShell parser.
$parseFiles = @(
    (Join-Path $workspaceRoot 'Launcher\Modules\Qwen35Inference\run.ps1'),
    (Join-Path $workspaceRoot 'Launcher\Modules\Qwen35Inference\RustingStrataLifecycle.ps1'),
    (Join-Path $workspaceRoot 'Tools\Qwen35RuntimeKit\Download_Qwen35_InferenceRuntimes.ps1'),
    (Join-Path $workspaceRoot 'Tools\Qwen35RuntimeKit\Install_Qwen35Inference_v0.2.0.ps1'),
    $PSCommandPath
)
foreach ($file in $parseFiles) {
    $tokens = $null; $errors = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile($file,[ref]$tokens,[ref]$errors)
    if (@($errors).Count -gt 0) { throw ('FAIL: PowerShell parse errors in {0}: {1}' -f $file,(@($errors | ForEach-Object { $_.Message }) -join '; ')) }
}
Write-Host 'PASS: Qwen3.6 model/runtime hash pins, serial registry, Qwen3.6 lifecycle integration, RX 6600M/coherent-memory gate, three smoke repetitions, safe unload ownership checks, RustingStrata-only download mode, Qwen4 PLE pins, staged PolyStrata configuration and shipped PowerShell syntax.' -ForegroundColor Green
Write-Host 'NOTE: This is static validation only. It does not run the downloader, compile PolyStrata, load a model or benchmark the target GPU.' -ForegroundColor Yellow
