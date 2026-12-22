[CmdletBinding()]
param([switch]$PreflightOnly)
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$root = [System.IO.Path]::GetFullPath($PSScriptRoot)
$packageId = 'LocalAI_StandaloneBenchmarkWorkbench_v0.16.0'
$payload = Join-Path $root 'UpdatePayload\Packages\LocalAI_StandaloneBenchmarkWorkbench_v0.16.0'
$manifestPath = Join-Path $payload 'UpdateManifest.json'
$baselineLauncherHash = '0ccafdff989071bf2e4dd11d47aa61f67033c46f397794571b24807c34a8f967'

function Get-RequiredValue {
    param([object]$Object,[string]$Name,[string]$Label)
    if ($null -eq $Object) { throw ('Null manifest object: ' + $Label) }
    $property = $Object.PSObject.Properties[$Name]
    if ($null -eq $property) { throw ('Missing required property ' + $Name + ': ' + $Label) }
    return $property.Value
}
function Normalize-PackagePath {
    param([string]$Path,[string]$Label)
    $value = $Path.Replace('\','/')
    if ([string]::IsNullOrWhiteSpace($value) -or [System.IO.Path]::IsPathRooted($value) -or $value -match '(^|/)\.\.(/|$)' -or $value -match ':' -or $value.StartsWith('/')) {
        throw ('Unsafe package path: ' + $Label)
    }
    return $value
}
function Get-FileSha256 {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return '' }
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}
function Get-JsonFile {
    param([string]$Path)
    try { return (Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop) }
    catch { throw ('Invalid JSON file: ' + $Path + ' | ' + $_.Exception.Message) }
}

if (-not (Test-Path -LiteralPath $payload -PathType Container)) { throw ('Package-specific payload directory missing: ' + $payload) }
if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) { throw 'UpdateManifest.json is missing.' }
$manifest = Get-JsonFile -Path $manifestPath
if ([int](Get-RequiredValue $manifest 'SchemaVersion' 'manifest') -ne 1 -or [string](Get-RequiredValue $manifest 'PackageId' 'manifest') -ne $packageId) {
    throw 'Update manifest identity/schema mismatch.'
}

$sceneIds = @('BM-CHRON-001','BM-KNOW-001','BM-AUDIT-001','BM-PLAN-001','BM-ADJ-001','BM-SYNTH-001','BM-SEMANTIC-001','BM-CAUSAL-001','BM-HYPOTHESIS-001','BM-CONSISTENCY-001','BM-WRITE-001','BM-INTEGRATE-001','BM-DIALOGUE-001','BM-REVISION-001')
$requiredInstall = @(
    'Launcher/Core/Launcher.ps1',
    'Launcher/Engine/Compute/TemporaryProcessorCeiling.ps1',
    'Launcher/Modules/StandaloneBenchmarks/run.ps1',
    'Launcher/Modules/StandaloneBenchmarks/module.json',
    'Config/Benchmarks/Standalone/Registry.json'
)
foreach ($sceneId in $sceneIds) { $requiredInstall += ('Config/Benchmarks/Standalone/Scenes/' + $sceneId + '.json') }
$requiredInstall += @(
    'Documentation/LOCALAI_STANDALONE_BENCHMARK_WORKBENCH_v0.16.0.txt',
    'Documentation/TEMPORARY_PROCESSOR_PERFORMANCE_CEILING_SAFETY_v0.16.0.txt',
    'Documentation/OMENMON_READONLY_PROBE_v0.16.0.txt'
)
if ($requiredInstall.Count -ne 22) { throw 'Internal installer inventory error.' }

$entries = @($manifest.Files)
if ($entries.Count -ne $requiredInstall.Count) { throw ('Manifest install count mismatch. Expected 22, got ' + $entries.Count) }
$hashes = @{}
foreach ($entry in $entries) {
    $relative = Normalize-PackagePath ([string](Get-RequiredValue $entry 'Path' 'manifest file')) 'manifest file'
    $key = $relative.ToLowerInvariant()
    if ($hashes.ContainsKey($key)) { throw ('Duplicate manifest path: ' + $relative) }
    $length = [long](Get-RequiredValue $entry 'Length' $relative)
    $sha = [string](Get-RequiredValue $entry 'Sha256' $relative)
    if ($length -lt 0 -or $sha -notmatch '^[0-9a-fA-F]{64}$') { throw ('Invalid manifest length/hash: ' + $relative) }
    if ($requiredInstall -notcontains $relative) { throw ('Unapproved install path: ' + $relative) }
    $sourcePath = Join-Path $payload $relative.Replace('/','\')
    if (-not (Test-Path -LiteralPath $sourcePath -PathType Leaf)) { throw ('Payload file missing: ' + $relative) }
    $item = Get-Item -LiteralPath $sourcePath
    if ([long]$item.Length -ne $length) { throw ('Payload length mismatch: ' + $relative) }
    if ((Get-FileSha256 $sourcePath) -ne $sha.ToLowerInvariant()) { throw ('Payload SHA-256 mismatch: ' + $relative) }
    if ($relative -like '*.ps1') {
        foreach ($byte in [System.IO.File]::ReadAllBytes($sourcePath)) { if ($byte -gt 127) { throw ('PowerShell file is not ASCII-only: ' + $relative) } }
    }
    $hashes[$key] = $sha.ToLowerInvariant()
}
foreach ($expected in $requiredInstall) { if (-not $hashes.ContainsKey($expected.ToLowerInvariant())) { throw ('Manifest omitted required file: ' + $expected) } }

# Exact payload inventory: no stale or unmanifested files are silently installed.
$expectedKeys = @($requiredInstall | ForEach-Object { $_.ToLowerInvariant() } | Sort-Object -Unique)
$actualKeys = @(Get-ChildItem -LiteralPath $payload -File -Recurse -Force | Where-Object { $_.Name -ne 'UpdateManifest.json' -and $_.Name -notin @('desktop.ini','Thumbs.db','ehthumbs.db') } | ForEach-Object { $_.FullName.Substring($payload.Length).TrimStart('\','/').Replace('\','/').ToLowerInvariant() } | Sort-Object -Unique)
$expectedSet = @{}; foreach ($key in $expectedKeys) { $expectedSet[$key] = $true }
$actualSet = @{}; foreach ($key in $actualKeys) { $actualSet[$key] = $true }
$missing = @($expectedKeys | Where-Object { -not $actualSet.ContainsKey($_) })
$unexpected = @($actualKeys | Where-Object { -not $expectedSet.ContainsKey($_) })
if ($missing.Count -gt 0 -or $unexpected.Count -gt 0) { throw ('Package inventory mismatch. Missing: ' + ($missing -join ', ') + '; unmanifested: ' + ($unexpected -join ', ')) }

$registryPath = Join-Path $payload 'Config\Benchmarks\Standalone\Registry.json'
$registry = Get-JsonFile -Path $registryPath
if ([int]$registry.SchemaVersion -ne 1 -or [string]$registry.RegistryId -ne 'LocalAI_Standalone_Model_Benchmarks') { throw 'Standalone benchmark registry identity mismatch.' }
if (@($registry.Benchmarks).Count -ne 14 -or @($registry.Models).Count -ne 5 -or @($registry.QuarantinedModels).Count -ne 2) { throw 'Standalone benchmark registry model/scene/quarantine counts are incorrect.' }
$registryIds = @($registry.Benchmarks | ForEach-Object { [string]$_.BenchmarkId })
if ((@($registryIds | Select-Object -Unique)).Count -ne 14) { throw 'Benchmark IDs are not unique.' }
foreach ($sceneId in $sceneIds) {
    $scenePath = Join-Path $payload ('Config\Benchmarks\Standalone\Scenes\' + $sceneId + '.json')
    $scene = Get-JsonFile -Path $scenePath
    $registered = @($registry.Benchmarks | Where-Object { [string]$_.BenchmarkId -eq $sceneId })
    if ($registered.Count -ne 1 -or [string]$scene.BenchmarkId -ne $sceneId -or [int]$scene.MaxTokens -ne [int]$registered[0].MaxTokens) { throw ('Scene/registry identity or token-cap mismatch: ' + $sceneId) }
    if ([string]$scene.ScoringMode -ne 'ManualSemanticReview') { throw ('Semantic score must remain manual: ' + $sceneId) }
}
$chron = Get-JsonFile -Path (Join-Path $payload 'Config\Benchmarks\Standalone\Scenes\BM-CHRON-001.json')
$know = Get-JsonFile -Path (Join-Path $payload 'Config\Benchmarks\Standalone\Scenes\BM-KNOW-001.json')
if ([string]$chron.SourceVersion -ne 'LocalAI standalone specialist benchmark kit v0.2' -or [string]$know.SourceVersion -ne 'LocalAI standalone specialist benchmark kit v0.2') { throw 'The two source-derived benchmark scenes must retain v0.2 provenance.' }
foreach ($pack in @($registry.Models)) {
    if (@($pack.Assignments).Count -ne 4 -or @($pack.Presets).Count -lt 1) { throw ('Model pack assignment/preset count invalid: ' + $pack.ModelId) }
    $presetIds = @($pack.Presets | ForEach-Object { [string]$_.Id })
    if ((@($presetIds | Select-Object -Unique)).Count -ne $presetIds.Count) { throw ('Duplicate preset IDs: ' + $pack.ModelId) }
    foreach ($assignment in @($pack.Assignments)) { if ($registryIds -notcontains [string]$assignment) { throw ('Unknown model assignment: ' + $assignment) } }
}
foreach ($q in @($registry.QuarantinedModels)) { if ([bool]$q.Enabled) { throw ('Quarantined model is marked enabled: ' + $q.ModelId) } }

$module = Get-JsonFile -Path (Join-Path $payload 'Launcher\Modules\StandaloneBenchmarks\module.json')
if ([string]$module.Id -ne 'standalone-model-benchmarks' -or [string]$module.EntryPoint -ne 'run.ps1' -or $module.Enabled -ne $true -or [int]$module.Order -ne 22) { throw 'Standalone module manifest identity, entry point, enabled flag or order is incorrect.' }
$runnerPath = Join-Path $payload 'Launcher\Modules\StandaloneBenchmarks\run.ps1'
$runnerText = Get-Content -LiteralPath $runnerPath -Raw -Encoding UTF8
$expectedOmenCall = '$psi.Arguments = ' + [char]39 + '-Bios FanCount FanLevel -Ec CPUT GPTM' + [char]39
if ($runnerText.IndexOf($expectedOmenCall) -lt 0) { throw 'OmenMon runner does not use the exact read-only command allowlist.' }
if ($runnerText -match '(?i)-Bios\s+Cpu:\s*PL[124]|-Ec\s+[A-Za-z0-9_]+\s*=|FanLevel\s*=') { throw 'OmenMon runner contains a forbidden fan/power/EC assignment pattern.' }
if ($runnerText -notmatch 'Start-LocalAITemporaryProcessorCeiling' -or $runnerText -notmatch 'finally\s*\{\s*if \(\$powerApplied\)' -or $runnerText -notmatch 'Restore-LocalAITemporaryProcessorCeiling') { throw 'Queue power-ceiling transaction is missing automatic restoration.' }
$powerPath = Join-Path $payload 'Launcher\Engine\Compute\TemporaryProcessorCeiling.ps1'
$powerText = Get-Content -LiteralPath $powerPath -Raw -Encoding UTF8
foreach ($needle in @('PowerReadACValueIndex','PowerReadDCValueIndex','PowerWriteACValueIndex','PowerWriteDCValueIndex','FileShare]::None','TemporaryProcessorCeiling.json','[Math]::Min','preApplyAC','preRestoreAC','Different machine or user','different workspace','WorkspaceRoot','GetFullPath','[System.IO.File]::Replace','readBack','RequestedMaximumPerformancePercent')) {
    if ($powerText -notmatch [regex]::Escape($needle)) { throw ('Power-ceiling safety mechanism missing: ' + $needle) }
}
if ($powerText -notmatch 'currentAC -eq \$originalAC' -or $powerText -notmatch 'currentAC -eq \$appliedAC') { throw 'Power-ceiling restore compare-before-write conflict policy is missing.' }
$corePayload = Join-Path $payload 'Launcher\Core\Launcher.ps1'
$coreText = Get-Content -LiteralPath $corePayload -Raw -Encoding UTF8
if ($coreText -notmatch 'Restore-LocalAITemporaryProcessorCeiling' -or $coreText -notmatch 'PowerCeilingRecoveryWarning') { throw 'Main launcher startup recovery hook is missing.' }

# Required current-workspace dependencies and exact target guards.
$dependencies = @('Launcher\Engine\PipelineEngine.ps1','Launcher\Modules\RuntimeManager\run.ps1','Config\Launcher.json','Config\GenerationProfiles\KoboldCpp')
foreach ($dependency in $dependencies) { if (-not (Test-Path -LiteralPath (Join-Path $root $dependency))) { throw ('Required v0.15.8 workspace dependency missing: ' + $dependency) } }
$requiredProfileIds = @('Phi-4-mini-instruct','Nemotron-3-Nano-4B','Gemma-4-26B-A4B','DeepSeek-R1-Distill-Llama-8B-Uncensored','L3-8B-Stheno-v3.2')
$profileIds = @()
foreach ($profileFile in @(Get-ChildItem -LiteralPath (Join-Path $root 'Config\GenerationProfiles\KoboldCpp') -Filter '*.json' -File)) {
    try { $profileIds += [string](Get-JsonFile -Path $profileFile.FullName).Id } catch { }
}
foreach ($id in $requiredProfileIds) { if ($profileIds -notcontains $id) { throw ('Required model generation profile is absent from the existing workspace: ' + $id) } }

$launcherDestination = Join-Path $root 'Launcher\Core\Launcher.ps1'
$currentLauncherHash = Get-FileSha256 $launcherDestination
$targetLauncherHash = $hashes['launcher/core/launcher.ps1']
if ($currentLauncherHash -ne $baselineLauncherHash -and $currentLauncherHash -ne $targetLauncherHash) {
    throw ('Refusing to replace Launcher\Core\Launcher.ps1 because it is not the exact v0.15.8 baseline or v0.16.0 patched version. Current hash: ' + $currentLauncherHash)
}
foreach ($entry in $entries) {
    $relative = [string]$entry.Path
    $destination = Join-Path $root $relative.Replace('/','\')
    if ((Test-Path -LiteralPath $destination) -and -not (Test-Path -LiteralPath $destination -PathType Leaf)) { throw ('A directory occupies an install file path: ' + $relative) }
    $currentHash = Get-FileSha256 $destination
    $targetHash = $hashes[$relative.ToLowerInvariant()]
    if ($relative -ne 'Launcher/Core/Launcher.ps1' -and $currentHash -and $currentHash -ne $targetHash) {
        throw ('Refusing to overwrite an unrelated existing file: ' + $relative)
    }
}
Write-Host 'Preflight passed: exact 22-file payload, hashes, JSON registry/scenes, source provenance, safety guards and v0.15.8 workspace compatibility.' -ForegroundColor Green
if ($PreflightOnly) { Write-Host 'Preflight-only: no workspace changes made.' -ForegroundColor Yellow; exit 0 }

$stamp = Get-Date -Format 'yyyyMMdd_HHmmss_fff'
$stageRoot = Join-Path $root ('Temp\InstallerStaging\StandaloneBenchmarkWorkbench_v0.16.0_' + $stamp)
$backupRoot = Join-Path $root ('Backups\StandaloneBenchmarkWorkbench_v0.16.0\' + $stamp)
$backupMap = @{}
$touched = New-Object System.Collections.ArrayList
$temporaryFiles = New-Object System.Collections.ArrayList
try {
    New-Item -ItemType Directory -Path $stageRoot -Force | Out-Null
    foreach ($entry in $entries) {
        $relative = [string]$entry.Path; $expected = $hashes[$relative.ToLowerInvariant()]
        $sourcePath = Join-Path $payload $relative.Replace('/','\')
        $stagedPath = Join-Path $stageRoot $relative.Replace('/','\')
        $directory = Split-Path -Parent $stagedPath
        if (-not (Test-Path -LiteralPath $directory -PathType Container)) { New-Item -ItemType Directory -Path $directory -Force | Out-Null }
        Copy-Item -LiteralPath $sourcePath -Destination $stagedPath -Force
        if ((Get-FileSha256 $stagedPath) -ne $expected) { throw ('Staging verification failed: ' + $relative) }
    }
    foreach ($entry in $entries) {
        $relative = [string]$entry.Path; $destination = Join-Path $root $relative.Replace('/','\')
        if ((Test-Path -LiteralPath $destination) -and -not (Test-Path -LiteralPath $destination -PathType Leaf)) { throw ('A directory occupies an install file path: ' + $relative) }
        $currentHash = Get-FileSha256 $destination
        $approvedHash = $hashes[$relative.ToLowerInvariant()]
        if ($relative -eq 'Launcher/Core/Launcher.ps1') {
            if ($currentHash -ne '' -and $currentHash -ne $baselineLauncherHash -and $currentHash -ne $approvedHash) { throw 'Launcher.ps1 changed after preflight; installation stopped before replacement.' }
        } elseif ($currentHash -ne '' -and $currentHash -ne $approvedHash) { throw ('Destination changed after preflight; installation stopped: ' + $relative) }
        $backupMap[$relative] = $currentHash
        if ($currentHash) {
            $backupPath = Join-Path $backupRoot $relative.Replace('/','\')
            $directory = Split-Path -Parent $backupPath
            if (-not (Test-Path -LiteralPath $directory -PathType Container)) { New-Item -ItemType Directory -Path $directory -Force | Out-Null }
            Copy-Item -LiteralPath $destination -Destination $backupPath -Force
            if ((Get-FileSha256 $backupPath) -ne $currentHash) { throw ('Backup verification failed: ' + $relative) }
        }
    }
    foreach ($entry in $entries) {
        $relative = [string]$entry.Path; $expected = $hashes[$relative.ToLowerInvariant()]
        $stagedPath = Join-Path $stageRoot $relative.Replace('/','\')
        $destination = Join-Path $root $relative.Replace('/','\')
        $directory = Split-Path -Parent $destination
        if (-not (Test-Path -LiteralPath $directory -PathType Container)) { New-Item -ItemType Directory -Path $directory -Force | Out-Null }
        $currentBeforeReplace = Get-FileSha256 $destination
        if ($currentBeforeReplace -eq $expected) { continue }
        if ($currentBeforeReplace -ne [string]$backupMap[$relative]) { throw ('Destination changed after backup; replacement refused: ' + $relative) }
        $temporary = $destination + '.v0160.' + $stamp + '.tmp'
        [void]$temporaryFiles.Add($temporary)
        Copy-Item -LiteralPath $stagedPath -Destination $temporary -Force
        if ((Get-FileSha256 $temporary) -ne $expected) { throw ('Destination staging copy mismatch: ' + $relative) }
        [void]$touched.Add($relative)
        Move-Item -LiteralPath $temporary -Destination $destination -Force
        if ((Get-FileSha256 $destination) -ne $expected) { throw ('Installed hash mismatch: ' + $relative) }
    }
    Write-Host ('LocalAI Standalone Benchmark Workbench v0.16.0 installed. Verified backups: ' + $backupRoot) -ForegroundColor Green
    if (Test-Path -LiteralPath $stageRoot -PathType Container) { Remove-Item -LiteralPath $stageRoot -Recurse -Force -ErrorAction SilentlyContinue }
} catch {
    $problem = $_.Exception.Message
    $changedCount = $touched.Count
    $rollbackProblems = New-Object System.Collections.ArrayList
    for ($i = $touched.Count - 1; $i -ge 0; $i--) {
        $relative = [string]$touched[$i]
        $destination = Join-Path $root $relative.Replace('/','\')
        try {
            $originalHash = [string]$backupMap[$relative]
            $currentDestinationHash = Get-FileSha256 $destination
            $expectedInstalledHash = $hashes[$relative.ToLowerInvariant()]
            if (-not [string]::IsNullOrEmpty($originalHash)) {
                if ($currentDestinationHash -eq $originalHash) { continue }
                if ($currentDestinationHash -ne $expectedInstalledHash) { throw ('Refusing to overwrite a destination changed after package installation: ' + $relative) }
                $backupPath = Join-Path $backupRoot $relative.Replace('/','\')
                if (-not (Test-Path -LiteralPath $backupPath -PathType Leaf) -or (Get-FileSha256 $backupPath) -ne $originalHash) { throw ('Verified backup missing or corrupt: ' + $relative) }
                $rollbackTemp = $destination + '.rollback.' + $stamp + '.tmp'
                [void]$temporaryFiles.Add($rollbackTemp)
                Copy-Item -LiteralPath $backupPath -Destination $rollbackTemp -Force
                if ((Get-FileSha256 $rollbackTemp) -ne $originalHash) { throw ('Rollback temporary hash mismatch: ' + $relative) }
                Move-Item -LiteralPath $rollbackTemp -Destination $destination -Force
                if ((Get-FileSha256 $destination) -ne $originalHash) { throw ('Rollback verification failed: ' + $relative) }
            } elseif (Test-Path -LiteralPath $destination -PathType Leaf) {
                $destinationHash = Get-FileSha256 $destination
                $expectedNewHash = $hashes[$relative.ToLowerInvariant()]
                if ($destinationHash -ne $expectedNewHash) { throw ('Refusing to delete a new destination whose hash no longer matches this package: ' + $relative) }
                Remove-Item -LiteralPath $destination -Force
                if (Test-Path -LiteralPath $destination -PathType Leaf) { throw ('New destination was not removed during rollback: ' + $relative) }
            }
        } catch { [void]$rollbackProblems.Add($_.Exception.Message) }
    }
    foreach ($temporary in @($temporaryFiles)) { if (Test-Path -LiteralPath $temporary -PathType Leaf) { Remove-Item -LiteralPath $temporary -Force -ErrorAction SilentlyContinue } }
    if (Test-Path -LiteralPath $stageRoot -PathType Container) { Remove-Item -LiteralPath $stageRoot -Recurse -Force -ErrorAction SilentlyContinue }
    if ($rollbackProblems.Count -gt 0) { throw ('Installation failed: ' + $problem + ' | Rollback issue(s): ' + ($rollbackProblems -join '; ')) }
    if ($changedCount -eq 0) { throw ('Installation failed before any destination replacement; existing workspace files were not modified: ' + $problem) }
    throw ('Installation failed; rollback of ' + $changedCount + ' touched destination(s) was verified: ' + $problem)
}
