[CmdletBinding()]
param([switch]$PreflightOnly)
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$root = [System.IO.Path]::GetFullPath($PSScriptRoot)
$packageId = 'LocalAI_StandaloneBenchmarkWorkbench_v0.16.4'
$payload = Join-Path $root 'UpdatePayload\Packages\LocalAI_StandaloneBenchmarkWorkbench_v0.16.4'
$manifestPath = Join-Path $payload 'UpdateManifest.json'
$baselineHashes = @{
    'launcher/engine/benchmarks/standalonebenchmarkutilities.ps1' = 'f83da2d0c166aaec12fff4449cc2f3505a96be2731f37d742d434bc562d9b93f'
    'launcher/modules/standalonebenchmarks/run.ps1' = 'a28118a6ecbeb84ec64ba1936e58b528b5c8b979b3bcc193f3797b52abc0082d'
    'launcher/modules/standalonebenchmarks/module.json' = 'e6f248a7a8d71b2621ce15f768a8038450fff58b754cd6f04cc2cf2a28bf6148'
}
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
    if ([string]::IsNullOrWhiteSpace($value) -or [System.IO.Path]::IsPathRooted($value) -or $value -match '(^|/)\.\.(/|$)' -or $value -match ':' -or $value.StartsWith('/')) { throw ('Unsafe package path: ' + $Label) }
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
if ([int](Get-RequiredValue $manifest 'SchemaVersion' 'manifest') -ne 1 -or [string](Get-RequiredValue $manifest 'PackageId' 'manifest') -ne $packageId) { throw 'Update manifest identity/schema mismatch.' }
$requiredInstall = @(
    'Launcher/Engine/Benchmarks/StandaloneBenchmarkUtilities.ps1',
    'Launcher/Modules/StandaloneBenchmarks/run.ps1',
    'Launcher/Modules/StandaloneBenchmarks/module.json',
    'Documentation/LOCALAI_STANDALONE_BENCHMARK_WORKBENCH_v0.16.4.txt',
    'Documentation/LOCALAI_STANDALONE_BENCHMARK_IDLE_VALIDATION_v0.16.4.txt'
)
if ($requiredInstall.Count -ne 5) { throw 'Internal installer inventory error.' }
$entries = @($manifest.Files)
if ($entries.Count -ne $requiredInstall.Count) { throw ('Manifest install count mismatch. Expected 5, got ' + $entries.Count) }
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
$expectedKeys = @($requiredInstall | ForEach-Object { $_.ToLowerInvariant() } | Sort-Object -Unique)
$actualKeys = @(Get-ChildItem -LiteralPath $payload -File -Recurse -Force | Where-Object { $_.Name -ne 'UpdateManifest.json' } | ForEach-Object { $_.FullName.Substring($payload.Length).TrimStart('\','/').Replace('\','/').ToLowerInvariant() } | Sort-Object -Unique)
$expectedSet = @{}; foreach ($key in $expectedKeys) { $expectedSet[$key] = $true }
$actualSet = @{}; foreach ($key in $actualKeys) { $actualSet[$key] = $true }
$missing = @($expectedKeys | Where-Object { -not $actualSet.ContainsKey($_) })
$unexpected = @($actualKeys | Where-Object { -not $expectedSet.ContainsKey($_) })
if ($missing.Count -gt 0 -or $unexpected.Count -gt 0) { throw ('Package inventory mismatch. Missing: ' + ($missing -join ', ') + '; unmanifested: ' + ($unexpected -join ', ')) }

# Verify the exact v0.16.3 installed baseline for every modified file.
foreach ($relative in @('Launcher\Engine\Benchmarks\StandaloneBenchmarkUtilities.ps1','Launcher\Modules\StandaloneBenchmarks\run.ps1','Launcher\Modules\StandaloneBenchmarks\module.json')) {
    $key = $relative.Replace('\','/').ToLowerInvariant()
    $destination = Join-Path $root $relative
    $current = Get-FileSha256 $destination
    $accepted = @($baselineHashes[$key])
    $installKey = $relative.Replace('\','/').ToLowerInvariant()
    if ($hashes.ContainsKey($installKey)) { $accepted += $hashes[$installKey] }
    if ($accepted -notcontains $current) { throw ('Refusing to patch a workspace that is not the exact v0.16.3 baseline or v0.16.4 state: ' + $relative + ' | current hash=' + $current) }
}
foreach ($dependency in @('Launcher\Engine\PipelineEngine.ps1','Launcher\Modules\RuntimeManager\run.ps1','Launcher\Engine\Compute\TemporaryProcessorCeiling.ps1','Config\Launcher.json','Config\Benchmarks\Standalone\Scenes')) {
    if (-not (Test-Path -LiteralPath (Join-Path $root $dependency))) { throw ('Required v0.16.3 workspace dependency missing: ' + $dependency) }
}
$currentRegistry = Get-JsonFile -Path (Join-Path $root 'Config\Benchmarks\Standalone\Registry.json')
if ([int]$currentRegistry.SchemaVersion -ne 1 -or [string]$currentRegistry.RegistryId -ne 'LocalAI_Standalone_Model_Benchmarks' -or @($currentRegistry.Models).Count -ne 5) { throw 'Current benchmark registry identity/count mismatch.' }
$registryPath = Join-Path $root 'Config\Benchmarks\Standalone\Registry.json'
if ((Get-FileSha256 $registryPath) -ne '8bd145165bdb58cf35ce84298437ab34bd9ddd897df0f62689d27883d334a8f1') { throw 'Installed standalone benchmark registry does not match the verified v0.16.3 baseline.' }

$utilityPath = Join-Path $payload 'Launcher\Engine\Benchmarks\StandaloneBenchmarkUtilities.ps1'
$utilityText = Get-Content -LiteralPath $utilityPath -Raw -Encoding UTF8
foreach ($needle in @('InvariantCulture','NumberStyles]::Float','IsNaN','IsInfinity','Get-LocalAIStandaloneQueueJobsByStatus','Get-LocalAIStandaloneQueueStatusSummary','Clear-LocalAIStandaloneQueueWithArchive','QueueSnapshot=$diskQueue','File]::Replace($temporary,$fullPath,$backup)','rollback.bak','ConvertTo-LocalAIStandaloneIdleSeconds','PostRunIdleSeconds','PostRunIdleStatus')) {
    if ($utilityText.IndexOf($needle,[System.StringComparison]::OrdinalIgnoreCase) -lt 0) { throw ('Standalone benchmark utility safety/validation feature missing: ' + $needle) }
}
if ($utilityText.Contains('File]::Replace($temporary,$fullPath,$null')) { throw 'Null-backup File.Replace remains in the shared atomic writer.' }
$runnerPath = Join-Path $payload 'Launcher\Modules\StandaloneBenchmarks\run.ps1'
$runnerText = Get-Content -LiteralPath $runnerPath -Raw -Encoding UTF8
if ($runnerText.Contains('LongRunThresholdSeconds) {')) { throw 'Legacy duration-only cooldown remains and would stack with per-job idle intervals.' }
if ($runnerText -match 'double\]::TryParse\(\[string\]\$prop\.Value,\[ref\]\$value\)') { throw 'Culture-sensitive sampler parsing remains in the runner.' }
foreach ($needle in @('ConvertTo-LocalAIStandaloneSamplerNumber','Get-LocalAIStandaloneQueueJobsByStatus','Get-LocalAIStandaloneQueueStatusSummary','Clear-LocalAIStandaloneQueueWithArchive','Type CLEAR to confirm','QueueArchives','No jobs matched Pending','Add-StandaloneBulkQueueJobs','Build-StandaloneBatchQueue','New-LocalAIStandaloneQueueJobsForModelPacks','Add-LocalAIStandaloneQueueJobsToQueue','Add ALL assigned benchmarks','Add ALL configured presets','Build batch queue from selected model packs','ConvertTo-LocalAIStandaloneIdleSeconds','Read-StandaloneIdleSeconds','Wait-StandalonePostRunCooldown','Resume-StandalonePostRunCooldowns','PostRunIdleSeconds','PostRunIdleStatus','PostRunIdleUntil','PostRunIdleSeconds=[int]$Job.PostRunIdleSeconds','Post-run idle interval: {0} seconds','DateTimeStyles]::None','Idle seconds after EACH benchmark run','PostRunIdleSeconds=$PostRunIdleSeconds','PostRunIdleSeconds $idleSeconds')) {
    if ($runnerText.IndexOf($needle,[System.StringComparison]::OrdinalIgnoreCase) -lt 0) { throw ('Runner hotfix path missing: ' + $needle) }
}
$powerPath = Join-Path $root 'Launcher\Engine\Compute\TemporaryProcessorCeiling.ps1'
if (-not (Test-Path -LiteralPath $powerPath -PathType Leaf)) { throw ('Required installed processor journal module is missing: ' + $powerPath) }
$expectedPowerHash = '34a7a7d2a2fb6b3d5a754191fc9719748a808cdc37f763441d3e63bc19cbf223'
if ((Get-FileSha256 $powerPath) -ne $expectedPowerHash) { throw 'Installed processor journal module does not match the verified v0.16.3 baseline.' }
$powerText = Get-Content -LiteralPath $powerPath -Raw -Encoding UTF8
if ($powerText -notmatch 'AppliedAt=\$null' -or $powerText.IndexOf('Write-LocalAIJsonAtomically',[System.StringComparison]::OrdinalIgnoreCase) -lt 0 -or $powerText.Contains('File]::Replace($temporary,$Path,$null')) { throw 'Processor journal must predeclare AppliedAt and use the shared atomic JSON writer.' }
$module = Get-JsonFile -Path (Join-Path $payload 'Launcher\Modules\StandaloneBenchmarks\module.json')
if ([string]$module.Version -ne '0.16.4' -or @($module.RequiredPaths | Where-Object { [string]$_ -eq 'Launcher\Engine\Benchmarks\StandaloneBenchmarkUtilities.ps1' }).Count -ne 1) { throw 'Standalone module manifest does not require the v0.16.4 utility engine.' }

# Execute the new utility engine during preflight using both regional cultures.

. $utilityPath
# Post-run idle interval parser and queue-plan regression tests.
foreach ($expectedIdle in @(0,30,3600)) {
    $actualIdle = ConvertTo-LocalAIStandaloneIdleSeconds -Value $expectedIdle
    if ([int]$actualIdle -ne [int]$expectedIdle) { throw ('Idle-seconds parser changed valid value: ' + $expectedIdle) }
}
foreach ($invalidIdle in @(-1,3601,30.5,$true,'thirty')) {
    $idleRejected = $false
    try { [void](ConvertTo-LocalAIStandaloneIdleSeconds -Value $invalidIdle) } catch { $idleRejected = $true }
    if (-not $idleRejected) { throw ('Idle-seconds parser accepted invalid value: ' + [string]$invalidIdle) }
}
$idlePlan30 = @(New-LocalAIStandaloneQueueJobsForModelPacks -Registry $currentRegistry -ModelIds @('Phi-4-mini-instruct') -BenchmarkIds @('BM-CHRON-001') -PostRunIdleSeconds 30)
$idlePlan0 = @(New-LocalAIStandaloneQueueJobsForModelPacks -Registry $currentRegistry -ModelIds @('Phi-4-mini-instruct') -BenchmarkIds @('BM-CHRON-001') -PostRunIdleSeconds 0)
$idlePlanCustom = @(New-LocalAIStandaloneQueueJobsForModelPacks -Registry $currentRegistry -ModelIds @('Phi-4-mini-instruct') -BenchmarkIds @('BM-CHRON-001') -PostRunIdleSeconds 125)
if ($idlePlan30.Count -ne 4 -or @($idlePlan30 | Where-Object { [int]$_.PostRunIdleSeconds -ne 30 -or [string]$_.PostRunIdleStatus -ne 'NotStarted' }).Count -ne 0) { throw '30-second cooldown metadata was not stamped onto every planned job.' }
if ($idlePlan0.Count -ne 4 -or @($idlePlan0 | Where-Object { [int]$_.PostRunIdleSeconds -ne 0 }).Count -ne 0) { throw 'Explicit zero-second cooldown metadata was not preserved.' }
if ($idlePlanCustom.Count -ne 4 -or @($idlePlanCustom | Where-Object { [int]$_.PostRunIdleSeconds -ne 125 }).Count -ne 0) { throw 'Custom cooldown metadata was not preserved.' }

$previousCulture = [System.Threading.Thread]::CurrentThread.CurrentCulture
$previousUICulture = [System.Threading.Thread]::CurrentThread.CurrentUICulture
try {
    foreach ($cultureName in @('en-US','de-DE')) {
        $culture = [System.Globalization.CultureInfo]::GetCultureInfo($cultureName)
        [System.Threading.Thread]::CurrentThread.CurrentCulture = $culture
        [System.Threading.Thread]::CurrentThread.CurrentUICulture = $culture
        foreach ($pack in @($currentRegistry.Models)) {
            foreach ($preset in @($pack.Presets)) {
                foreach ($property in @($preset.Parameters.PSObject.Properties)) {
                    [void](ConvertTo-LocalAIStandaloneSamplerNumber -Value $property.Value -FieldName ([string]$property.Name))
                }
            }
        }
        [void](ConvertTo-LocalAIStandaloneSamplerNumber -Value ([double]0.95) -FieldName 'top_p')
        [void](ConvertTo-LocalAIStandaloneSamplerNumber -Value ([double]0.2) -FieldName 'temperature')
        [void](ConvertTo-LocalAIStandaloneIdleSeconds -Value '125')
    }
} finally {
    [System.Threading.Thread]::CurrentThread.CurrentCulture = $previousCulture
    [System.Threading.Thread]::CurrentThread.CurrentUICulture = $previousUICulture
}
$invalidRejected = $false
try { [void](ConvertTo-LocalAIStandaloneSamplerNumber -Value '0.95' -FieldName 'top_p') } catch { $invalidRejected = $true }
if (-not $invalidRejected) { throw 'Sampler parser accepted a string where JSON numeric type is required.' }
$invalidRejected = $false
try { [void](ConvertTo-LocalAIStandaloneSamplerNumber -Value ([double]::NaN) -FieldName 'temperature') } catch { $invalidRejected = $true }
if (-not $invalidRejected) { throw 'Sampler parser accepted NaN.' }
$invalidRejected = $false
try { [void](ConvertTo-LocalAIStandaloneSamplerNumber -Value ([double]::PositiveInfinity) -FieldName 'temperature') } catch { $invalidRejected = $true }
if (-not $invalidRejected) { throw 'Sampler parser accepted positive infinity.' }
$invalidRejected = $false
try { [void](ConvertTo-LocalAIStandaloneSamplerNumber -Value ([bool]$true) -FieldName 'temperature') } catch { $invalidRejected = $true }
if (-not $invalidRejected) { throw 'Sampler parser accepted a Boolean.' }
$invalidRejected = $false
try { [void](ConvertTo-LocalAIStandaloneSamplerNumber -Value ([double]1.01) -FieldName 'top_p') } catch { $invalidRejected = $true }
if (-not $invalidRejected) { throw 'Sampler parser accepted top_p > 1.' }

# Atomic replacement regression: replace an existing JSON destination, verify new content and backup cleanup.
$atomicTestPath = Join-Path ([System.IO.Path]::GetTempPath()) ('LocalAI_atomic_existing_' + [Guid]::NewGuid().ToString('N') + '.json')
try {
    [System.IO.File]::WriteAllText($atomicTestPath,'{"Value":"old"}',(New-Object System.Text.UTF8Encoding($false)))
    Write-LocalAIJsonAtomically -Path $atomicTestPath -InputObject ([pscustomobject]@{Value='new';Count=2}) -Depth 10
    $atomicRead = Get-JsonFile -Path $atomicTestPath
    if ([string]$atomicRead.Value -ne 'new' -or [int]$atomicRead.Count -ne 2) { throw 'Existing JSON atomic replacement readback failed.' }
    if (@(Get-ChildItem -LiteralPath (Split-Path -Parent $atomicTestPath) -Filter ((Split-Path -Leaf $atomicTestPath)+'.*.bak') -ErrorAction SilentlyContinue).Count -ne 0) { throw 'Atomic replacement left an unnecessary backup after successful verification.' }
} finally { if (Test-Path -LiteralPath $atomicTestPath -PathType Leaf) { Remove-Item -LiteralPath $atomicTestPath -Force -ErrorAction SilentlyContinue } }

# Confirm the Boreal scene and registry both reserve enough output tokens for complete JSON.
$chronScenePath = Join-Path $root 'Config\Benchmarks\Standalone\Scenes\BM-CHRON-001.json'
$expectedChronSceneHash = '632a38fa83ff2927d34a27f4005162bdd2c00b26274b0a5c770eec1bafe35a4a'
if (-not (Test-Path -LiteralPath $chronScenePath -PathType Leaf) -or (Get-FileSha256 $chronScenePath) -ne $expectedChronSceneHash) { throw 'Installed Boreal chronology scene does not match the verified v0.16.3 baseline.' }
$chronScene = Get-JsonFile -Path $chronScenePath
$chronRegistry = $currentRegistry
$chronEntry = @($chronRegistry.Benchmarks | Where-Object { [string]$_.BenchmarkId -eq 'BM-CHRON-001' })
if ($chronEntry.Count -ne 1 -or [int]$chronScene.MaxTokens -ne 1400 -or [int]$chronEntry[0].MaxTokens -ne 1400) { throw 'Boreal chronology output-cap registry/scene check failed.' }

# StrictMode journal property regression test.
$journalFixture = [pscustomobject]@{SchemaVersion=1;Status='Prepared';AppliedAt=$null}
$journalFixture.AppliedAt = (Get-Date).ToString('o')
if ([string]::IsNullOrWhiteSpace([string]$journalFixture.AppliedAt)) { throw 'AppliedAt StrictMode regression test failed.' }

# Exercise the actual processor journal writer twice so the second write replaces an existing file.
. $powerPath
$journalTestPath = Join-Path ([System.IO.Path]::GetTempPath()) ('LocalAI_power_journal_' + [Guid]::NewGuid().ToString('N') + '.json')
try {
    $journalTest = [pscustomobject]@{
        SchemaVersion=1;Status='Prepared';AppliedAt=$null
        OriginalSchemeGuid='00000000-0000-0000-0000-000000000001'
        OriginalAC=[UInt32]100;OriginalDC=[UInt32]100;AppliedAC=[UInt32]80;AppliedDC=[UInt32]80
    }
    Write-LocalAITemporaryProcessorCeilingJournal -Path $journalTestPath -Journal $journalTest
    $journalTest.Status='Applied'
    $journalTest.AppliedAt=(Get-Date).ToString('o')
    Write-LocalAITemporaryProcessorCeilingJournal -Path $journalTestPath -Journal $journalTest
    $journalRead = Get-JsonFile -Path $journalTestPath
    if ([string]$journalRead.Status -ne 'Applied' -or [string]$journalRead.AppliedAt -ne [string]$journalTest.AppliedAt -or [UInt32]$journalRead.OriginalAC -ne 100 -or [UInt32]$journalRead.AppliedAC -ne 80) { throw 'Processor journal existing-file replacement/readback regression test failed.' }
} finally { if (Test-Path -LiteralPath $journalTestPath -PathType Leaf) { Remove-Item -LiteralPath $journalTestPath -Force -ErrorAction SilentlyContinue } }

# Exercise normalized queue status selection, archive/clear and Running guard.
$testRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('LocalAI_v0162_preflight_' + [Guid]::NewGuid().ToString('N'))
try {
    New-Item -ItemType Directory -Path $testRoot -Force | Out-Null
    $testQueuePath = Join-Path $testRoot 'StandaloneBenchmarkQueue.json'
    $testArchiveDir = Join-Path $testRoot 'QueueArchives'
    $testQueue = [pscustomobject]@{
        SchemaVersion=1;QueueId='preflight-test';CreatedAt=(Get-Date).ToString('o');UpdatedAt=(Get-Date).ToString('o')
        Jobs=@(
            [pscustomobject]@{JobId='pending-1';Status=' Pending ';Attempts=0;AttemptHistory=@()},
            [pscustomobject]@{JobId='pending-2';Status='Pending';Attempts=0;AttemptHistory=@()},
            [pscustomobject]@{JobId='failed';Status='Failed';Attempts=1;AttemptHistory=@([pscustomobject]@{Status='Failed';ErrorMessage='prior failure'})},
            [pscustomobject]@{JobId='interrupted';Status='Interrupted';Attempts=1;AttemptHistory=@([pscustomobject]@{Status='Interrupted'})},
            [pscustomobject]@{JobId='completed';Status='Completed';Attempts=1;AttemptHistory=@([pscustomobject]@{Status='Completed'})}
        )
    }
    $pendingFound = @(Get-LocalAIStandaloneQueueJobsByStatus -Queue $testQueue -Status 'Pending')
    if ($pendingFound.Count -ne 2) { throw 'Queue normalized Pending status filter failed to return multiple jobs.' }
    $singleFound = @(Get-LocalAIStandaloneQueueJobsByStatus -Queue $testQueue -Status 'Failed')
    if ($singleFound.Count -ne 1 -or [string]$singleFound[0].JobId -ne 'failed') { throw 'Queue normalized single-job status filter regression test failed.' }
    $zeroFound = @(Get-LocalAIStandaloneQueueJobsByStatus -Queue $testQueue -Status 'NotPresent')
    if ($zeroFound.Count -ne 0) { throw 'Queue normalized zero-result status filter regression test failed.' }
    $statusSummary = Get-LocalAIStandaloneQueueStatusSummary -Queue $testQueue
    if ($statusSummary -notmatch 'Pending=2' -or $statusSummary -notmatch 'Failed=1') { throw 'Queue status summary regression test failed.' }
    [System.IO.File]::WriteAllText($testQueuePath,($testQueue | ConvertTo-Json -Depth 30),(New-Object System.Text.UTF8Encoding($false)))
    $result = Clear-LocalAIStandaloneQueueWithArchive -Queue $testQueue -QueuePath $testQueuePath -ArchiveDirectory $testArchiveDir
    if ($result.Status -ne 'ArchivedAndCleared' -or [int]$result.ArchivedCount -ne 5) { throw 'Mixed-status queue archive/clear regression test failed.' }
    $clearedQueue = Get-JsonFile -Path $testQueuePath
    if (@($clearedQueue.Jobs).Count -ne 0) { throw 'Queue archive/clear left jobs in the active queue.' }
    $archiveRead = Get-JsonFile -Path $result.ArchivePath
    if (@($archiveRead.QueueSnapshot.Jobs).Count -ne 5) { throw 'Queue archive did not preserve all job records.' }
    $archivedFailed = @($archiveRead.QueueSnapshot.Jobs | Where-Object { [string]$_.JobId -eq 'failed' })
    if ($archivedFailed.Count -ne 1 -or @($archivedFailed[0].AttemptHistory).Count -ne 1) { throw 'Queue archive did not preserve attempt history.' }

    $runningQueuePath = Join-Path $testRoot 'RunningQueue.json'
    $runningQueue = [pscustomobject]@{SchemaVersion=1;QueueId='running-test';Jobs=@([pscustomobject]@{JobId='active';Status='Running';Attempts=1;AttemptHistory=@()})}
    [System.IO.File]::WriteAllText($runningQueuePath,(ConvertTo-Json -InputObject $runningQueue -Depth 20),(New-Object System.Text.UTF8Encoding($false)))
    $runningRejected = $false
    try { [void](Clear-LocalAIStandaloneQueueWithArchive -Queue $runningQueue -QueuePath $runningQueuePath -ArchiveDirectory (Join-Path $testRoot 'RunningArchives')) } catch { $runningRejected = $true }
    if (-not $runningRejected) { throw 'Queue clear did not refuse a Running job.' }
    $runningRead = Get-JsonFile -Path $runningQueuePath
    if (@($runningRead.Jobs).Count -ne 1 -or [string]$runningRead.Jobs[0].Status -ne 'Running') { throw 'Running queue was modified despite clear refusal.' }
} finally {
    if (Test-Path -LiteralPath $testRoot -PathType Container) { Remove-Item -LiteralPath $testRoot -Recurse -Force -ErrorAction SilentlyContinue }
}


# Batch queue construction regression tests using the current registry, without touching the workspace queue.
$bulkTestIds = @('Phi-4-mini-instruct','Nemotron-3-Nano-4B')
$bulkTestJobs = @(New-LocalAIStandaloneQueueJobsForModelPacks -Registry $currentRegistry -ModelIds $bulkTestIds)
$expectedBulkCount = 0
foreach ($testPack in @($currentRegistry.Models | Where-Object { $bulkTestIds -contains [string]$_.ModelId })) { $expectedBulkCount += (@($testPack.Assignments).Count * @($testPack.Presets).Count) }
if ($bulkTestJobs.Count -ne $expectedBulkCount -or $expectedBulkCount -ne 28) { throw ('Bulk queue plan count mismatch. Expected 28 jobs for Phi + Nemotron, found ' + $bulkTestJobs.Count) }
$bulkCombos = @($bulkTestJobs | ForEach-Object { '{0}|{1}|{2}' -f $_.ModelId,$_.BenchmarkId,$_.PresetId })
if ((@($bulkCombos | Select-Object -Unique)).Count -ne $bulkCombos.Count) { throw 'Bulk queue plan contains duplicate model/benchmark/preset combinations.' }
foreach ($bulkJob in $bulkTestJobs) {
    if ([string]$bulkJob.Status -ne 'Pending' -or [int]$bulkJob.Attempts -ne 0 -or @($bulkJob.AttemptHistory).Count -ne 0) { throw 'Bulk queue plan job defaults are invalid.' }
}
$phiChronJobs = @(New-LocalAIStandaloneQueueJobsForModelPacks -Registry $currentRegistry -ModelIds @('Phi-4-mini-instruct') -BenchmarkIds @('BM-CHRON-001'))
if ($phiChronJobs.Count -ne 4 -or @($phiChronJobs | Where-Object { [string]$_.BenchmarkId -ne 'BM-CHRON-001' }).Count -ne 0) { throw 'Single-benchmark all-presets queue plan failed.' }
$invalidBulkRejected = $false
try { [void]@(New-LocalAIStandaloneQueueJobsForModelPacks -Registry $currentRegistry -ModelIds @('Unknown-Model')) } catch { $invalidBulkRejected = $true }
if (-not $invalidBulkRejected) { throw 'Bulk queue planner accepted an unknown model pack.' }
$invalidBulkRejected = $false
try { [void]@(New-LocalAIStandaloneQueueJobsForModelPacks -Registry $currentRegistry -ModelIds @('Phi-4-mini-instruct','Phi-4-mini-instruct')) } catch { $invalidBulkRejected = $true }
if (-not $invalidBulkRejected) { throw 'Bulk queue planner accepted a duplicate model selection.' }
$invalidBulkRejected = $false
try { [void]@(New-LocalAIStandaloneQueueJobsForModelPacks -Registry $currentRegistry -ModelIds @('Phi-4-mini-instruct') -BenchmarkIds @('BM-WRITE-001')) } catch { $invalidBulkRejected = $true }
if (-not $invalidBulkRejected) { throw 'Bulk queue planner accepted a benchmark not assigned to the selected model.' }
$extendedLowModelJobs = @(New-LocalAIStandaloneQueueJobsForModelPacks -Registry $currentRegistry -ModelIds @('Phi-4-mini-instruct','Nemotron-3-Nano-4B','L3-8B-Stheno-v3.2'))
if ($extendedLowModelJobs.Count -ne 40) { throw ('Phi + Nemotron + Stheno batch plan expected 40 jobs, found ' + $extendedLowModelJobs.Count) }
$allActiveJobs = @(New-LocalAIStandaloneQueueJobsForModelPacks -Registry $currentRegistry -ModelIds @($currentRegistry.Models | ForEach-Object { [string]$_.ModelId }))
if ($allActiveJobs.Count -ne 60) { throw ('All active model packs expected 60 jobs, found ' + $allActiveJobs.Count) }
if (@($allActiveJobs | Where-Object { [int]$_.PostRunIdleSeconds -ne 30 }).Count -ne 0) { throw 'All-active-pack default queue plan does not assign 30 seconds to every job.' }
$allActiveIdleSeconds = [int](@($allActiveJobs | Measure-Object -Property PostRunIdleSeconds -Sum)[0].Sum)
if ($allActiveIdleSeconds -ne 1800) { throw ('All-active-pack plan should contain 1,800 idle seconds at the 30-second default; got ' + $allActiveIdleSeconds) }
$mergeFixture = [pscustomobject]@{QueueId='bulk-merge-test';Jobs=@([pscustomobject]@{JobId='existing';Status='Pending';Attempts=0;AttemptHistory=@()})}
$mergeResult = Add-LocalAIStandaloneQueueJobsToQueue -Queue $mergeFixture -NewJobs @($phiChronJobs)
if ([int]$mergeResult.AddedCount -ne 4 -or [int]$mergeResult.PreviousCount -ne 1 -or [int]$mergeResult.TotalCount -ne 5 -or @($mergeFixture.Jobs).Count -ne 5) { throw 'Bulk queue append did not preserve existing jobs or append the full batch.' }
if ([string]$mergeFixture.Jobs[0].JobId -ne 'existing') { throw 'Bulk queue append changed the pre-existing queue order.' }
$runningMergeRejected = $false
$runningMergeFixture = [pscustomobject]@{QueueId='bulk-running-test';Jobs=@([pscustomobject]@{JobId='running';Status='Running';Attempts=1;AttemptHistory=@()})}
try { [void](Add-LocalAIStandaloneQueueJobsToQueue -Queue $runningMergeFixture -NewJobs @($phiChronJobs)) } catch { $runningMergeRejected = $true }
if (-not $runningMergeRejected -or @($runningMergeFixture.Jobs).Count -ne 1) { throw 'Bulk queue append did not refuse a Running queue without mutation.' }

# Only exact v0.16.3 or already-patched destination hashes are accepted.
foreach ($entry in $entries) {
    $relative = [string]$entry.Path
    $destination = Join-Path $root $relative.Replace('/','\')
    if ((Test-Path -LiteralPath $destination) -and -not (Test-Path -LiteralPath $destination -PathType Leaf)) { throw ('A directory occupies an install file path: ' + $relative) }
    $currentHash = Get-FileSha256 $destination
    $targetHash = $hashes[$relative.ToLowerInvariant()]
    $baselineHash = ''
    if ($baselineHashes.ContainsKey($relative.ToLowerInvariant())) { $baselineHash = $baselineHashes[$relative.ToLowerInvariant()] }
    if ($currentHash -and $currentHash -ne $targetHash -and $currentHash -ne $baselineHash) { throw ('Refusing to overwrite an unrelated existing file: ' + $relative + ' | current hash=' + $currentHash) }
}
Write-Host 'Preflight passed: v0.16.3 baseline, invariant sampler tests, per-job idle parsing/planning, queue append/clear and bulk-plan checks, processor journal replacement, chronology output cap, inventory and rollback checks.' -ForegroundColor Green
if ($PreflightOnly) { Write-Host 'Preflight-only: no workspace files changed.' -ForegroundColor Yellow; exit 0 }

$stamp = Get-Date -Format 'yyyyMMdd_HHmmss_fff'
$stageRoot = Join-Path $root ('Temp\InstallerStaging\StandaloneBenchmarkHotfix_v0.16.4_' + $stamp)
$backupRoot = Join-Path $root ('Backups\StandaloneBenchmarkHotfix_v0.16.4\' + $stamp)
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
        $currentHash = Get-FileSha256 $destination
        $expected = $hashes[$relative.ToLowerInvariant()]
        $baselineHash = ''
        if ($baselineHashes.ContainsKey($relative.ToLowerInvariant())) { $baselineHash = $baselineHashes[$relative.ToLowerInvariant()] }
        if ($currentHash -and $currentHash -ne $baselineHash -and $currentHash -ne $expected) { throw ('Destination changed after preflight; replacement refused: ' + $relative) }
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
        $temporary = $destination + '.v0164.' + $stamp + '.tmp'
        [void]$temporaryFiles.Add($temporary)
        Copy-Item -LiteralPath $stagedPath -Destination $temporary -Force
        if ((Get-FileSha256 $temporary) -ne $expected) { throw ('Destination staging copy mismatch: ' + $relative) }
        [void]$touched.Add($relative)
        Move-Item -LiteralPath $temporary -Destination $destination -Force
        if ((Get-FileSha256 $destination) -ne $expected) { throw ('Installed hash mismatch: ' + $relative) }
    }
    Write-Host ('LocalAI Standalone Benchmark Workbench v0.16.4 hotfix installed. Verified backups: ' + $backupRoot) -ForegroundColor Green
    if (Test-Path -LiteralPath $stageRoot -PathType Container) { Remove-Item -LiteralPath $stageRoot -Recurse -Force -ErrorAction SilentlyContinue }
} catch {
    $problem = $_.Exception.Message
    $changedCount = $touched.Count
    $rollbackProblems = New-Object System.Collections.ArrayList
    for ($i=$touched.Count-1; $i -ge 0; $i--) {
        $relative = [string]$touched[$i]
        $destination = Join-Path $root $relative.Replace('/','\')
        try {
            $originalHash = [string]$backupMap[$relative]
            $currentHash = Get-FileSha256 $destination
            $expected = $hashes[$relative.ToLowerInvariant()]
            if (-not [string]::IsNullOrEmpty($originalHash)) {
                if ($currentHash -eq $originalHash) { continue }
                if ($currentHash -ne $expected) { throw ('Refusing rollback over an externally changed destination: ' + $relative) }
                $backupPath = Join-Path $backupRoot $relative.Replace('/','\')
                if (-not (Test-Path -LiteralPath $backupPath -PathType Leaf) -or (Get-FileSha256 $backupPath) -ne $originalHash) { throw ('Verified backup missing or corrupt: ' + $relative) }
                $rollbackTemp = $destination + '.rollback.' + $stamp + '.tmp'
                [void]$temporaryFiles.Add($rollbackTemp)
                Copy-Item -LiteralPath $backupPath -Destination $rollbackTemp -Force
                if ((Get-FileSha256 $rollbackTemp) -ne $originalHash) { throw ('Rollback temporary hash mismatch: ' + $relative) }
                Move-Item -LiteralPath $rollbackTemp -Destination $destination -Force
                if ((Get-FileSha256 $destination) -ne $originalHash) { throw ('Rollback verification failed: ' + $relative) }
            } elseif (Test-Path -LiteralPath $destination -PathType Leaf) {
                if ((Get-FileSha256 $destination) -ne $expected) { throw ('Refusing to delete a new destination changed after installation: ' + $relative) }
                Remove-Item -LiteralPath $destination -Force
            }
        } catch { [void]$rollbackProblems.Add($_.Exception.Message) }
    }
    foreach ($temporary in @($temporaryFiles)) { if (Test-Path -LiteralPath $temporary -PathType Leaf) { Remove-Item -LiteralPath $temporary -Force -ErrorAction SilentlyContinue } }
    if (Test-Path -LiteralPath $stageRoot -PathType Container) { Remove-Item -LiteralPath $stageRoot -Recurse -Force -ErrorAction SilentlyContinue }
    if ($rollbackProblems.Count -gt 0) { throw ('Installation failed: ' + $problem + ' | Rollback issue(s): ' + ($rollbackProblems -join '; ')) }
    if ($changedCount -eq 0) { throw ('Installation failed before any destination replacement; workspace files were not modified: ' + $problem) }
    throw ('Installation failed; rollback of ' + $changedCount + ' touched destination(s) was verified: ' + $problem)
}
