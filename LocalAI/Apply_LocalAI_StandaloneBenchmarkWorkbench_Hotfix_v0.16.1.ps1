[CmdletBinding()]
param([switch]$PreflightOnly)
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$root = [System.IO.Path]::GetFullPath($PSScriptRoot)
$packageId = 'LocalAI_StandaloneBenchmarkWorkbench_v0.16.1'
$payload = Join-Path $root 'UpdatePayload\Packages\LocalAI_StandaloneBenchmarkWorkbench_v0.16.1'
$manifestPath = Join-Path $payload 'UpdateManifest.json'
$baselineHashes = @{
    'launcher/core/launcher.ps1' = '1e6267700a63aa42b1fba69b25730296fc03b1ecaed568dc68f4190028218530'
    'launcher/engine/compute/temporaryprocessorceiling.ps1' = 'd6b6cd49e72d1fdd24a9c4b7ae92d317bc87a8a657714c966fc1bef078832889'
    'launcher/modules/standalonebenchmarks/run.ps1' = '29e49f24c0847c291b6bfc5f7386197a140ca77972326338e1fff04732ef84d6'
    'launcher/modules/standalonebenchmarks/module.json' = 'c4cf2faad4948e3ae9b086245fb8999097849d22d4153a7c1761dd7a7f45d9ef'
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
    'Launcher/Engine/Compute/TemporaryProcessorCeiling.ps1',
    'Launcher/Modules/StandaloneBenchmarks/run.ps1',
    'Launcher/Modules/StandaloneBenchmarks/module.json',
    'Documentation/LOCALAI_STANDALONE_BENCHMARK_WORKBENCH_v0.16.1.txt',
    'Documentation/LOCALAI_STANDALONE_BENCHMARK_HOTFIX_VALIDATION_v0.16.1.txt'
)
if ($requiredInstall.Count -ne 6) { throw 'Internal installer inventory error.' }
$entries = @($manifest.Files)
if ($entries.Count -ne $requiredInstall.Count) { throw ('Manifest install count mismatch. Expected 6, got ' + $entries.Count) }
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

# Verify the exact v0.16.0 baseline and required workspace dependencies.
foreach ($relative in @('Launcher\Core\Launcher.ps1','Launcher\Engine\Compute\TemporaryProcessorCeiling.ps1','Launcher\Modules\StandaloneBenchmarks\run.ps1','Launcher\Modules\StandaloneBenchmarks\module.json')) {
    $key = $relative.Replace('\','/').ToLowerInvariant()
    $destination = Join-Path $root $relative
    $current = Get-FileSha256 $destination
    $accepted = @($baselineHashes[$key])
    $installKey = $relative.Replace('\','/').ToLowerInvariant()
    if ($hashes.ContainsKey($installKey)) { $accepted += $hashes[$installKey] }
    if ($accepted -notcontains $current) { throw ('Refusing to patch a workspace that is not the exact v0.16.0 baseline or v0.16.1 state: ' + $relative + ' | current hash=' + $current) }
}
foreach ($dependency in @('Launcher\Engine\PipelineEngine.ps1','Launcher\Modules\RuntimeManager\run.ps1','Config\Launcher.json','Config\Benchmarks\Standalone\Registry.json','Config\Benchmarks\Standalone\Scenes')) {
    if (-not (Test-Path -LiteralPath (Join-Path $root $dependency))) { throw ('Required v0.16.0 workspace dependency missing: ' + $dependency) }
}
$currentRegistry = Get-JsonFile -Path (Join-Path $root 'Config\Benchmarks\Standalone\Registry.json')
if ([int]$currentRegistry.SchemaVersion -ne 1 -or [string]$currentRegistry.RegistryId -ne 'LocalAI_Standalone_Model_Benchmarks' -or @($currentRegistry.Models).Count -ne 5) { throw 'Current v0.16.0 benchmark registry identity/count mismatch.' }

$utilityPath = Join-Path $payload 'Launcher\Engine\Benchmarks\StandaloneBenchmarkUtilities.ps1'
$utilityText = Get-Content -LiteralPath $utilityPath -Raw -Encoding UTF8
foreach ($needle in @('InvariantCulture','NumberStyles]::Float','IsNaN','IsInfinity','Clear-LocalAIStandaloneQueueWithArchive','QueueSnapshot=$Queue',('ArchiveReason=' + [char]39 + 'UserRequestedQueueClear' + [char]39))) {
    if ($utilityText.IndexOf($needle,[System.StringComparison]::OrdinalIgnoreCase) -lt 0) { throw ('Standalone benchmark utility safety/validation feature missing: ' + $needle) }
}
$runnerPath = Join-Path $payload 'Launcher\Modules\StandaloneBenchmarks\run.ps1'
$runnerText = Get-Content -LiteralPath $runnerPath -Raw -Encoding UTF8
if ($runnerText -match 'double\]::TryParse\(\[string\]\$prop\.Value,\[ref\]\$value\)') { throw 'Culture-sensitive sampler parsing remains in the runner.' }
foreach ($needle in @('ConvertTo-LocalAIStandaloneSamplerNumber','Clear-LocalAIStandaloneQueueWithArchive','Type CLEAR to confirm','QueueArchives','Queue action (C to clear')) {
    if ($runnerText.IndexOf($needle,[System.StringComparison]::OrdinalIgnoreCase) -lt 0) { throw ('Runner hotfix path missing: ' + $needle) }
}
$powerPath = Join-Path $payload 'Launcher\Engine\Compute\TemporaryProcessorCeiling.ps1'
$powerText = Get-Content -LiteralPath $powerPath -Raw -Encoding UTF8
if ($powerText -notmatch 'AppliedAt=\$null') { throw 'Processor journal does not predeclare AppliedAt.' }
$module = Get-JsonFile -Path (Join-Path $payload 'Launcher\Modules\StandaloneBenchmarks\module.json')
if ([string]$module.Version -ne '0.16.1' -or @($module.RequiredPaths | Where-Object { [string]$_ -eq 'Launcher\Engine\Benchmarks\StandaloneBenchmarkUtilities.ps1' }).Count -ne 1) { throw 'Standalone module manifest does not require the v0.16.1 utility engine.' }

# Execute the new utility engine during preflight using both regional cultures.
. $utilityPath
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

# StrictMode journal property regression test.
$journalFixture = [pscustomobject]@{SchemaVersion=1;Status='Prepared';AppliedAt=$null}
$journalFixture.AppliedAt = (Get-Date).ToString('o')
if ([string]::IsNullOrWhiteSpace([string]$journalFixture.AppliedAt)) { throw 'AppliedAt StrictMode regression test failed.' }

# Exercise the queue archive/clear helper against mixed statuses and a Running guard.
$testRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('LocalAI_v0161_preflight_' + [Guid]::NewGuid().ToString('N'))
try {
    New-Item -ItemType Directory -Path $testRoot -Force | Out-Null
    $testQueuePath = Join-Path $testRoot 'StandaloneBenchmarkQueue.json'
    $testArchiveDir = Join-Path $testRoot 'QueueArchives'
    $testQueue = [pscustomobject]@{
        SchemaVersion=1;QueueId='preflight-test';CreatedAt=(Get-Date).ToString('o');UpdatedAt=(Get-Date).ToString('o')
        Jobs=@(
            [pscustomobject]@{JobId='pending';Status='Pending';Attempts=0;AttemptHistory=@()},
            [pscustomobject]@{JobId='failed';Status='Failed';Attempts=1;AttemptHistory=@([pscustomobject]@{Status='Failed';ErrorMessage='prior failure'})},
            [pscustomobject]@{JobId='interrupted';Status='Interrupted';Attempts=1;AttemptHistory=@([pscustomobject]@{Status='Interrupted'})},
            [pscustomobject]@{JobId='completed';Status='Completed';Attempts=1;AttemptHistory=@([pscustomobject]@{Status='Completed'})}
        )
    }
    $result = Clear-LocalAIStandaloneQueueWithArchive -Queue $testQueue -QueuePath $testQueuePath -ArchiveDirectory $testArchiveDir
    if ($result.Status -ne 'ArchivedAndCleared' -or [int]$result.ArchivedCount -ne 4) { throw 'Mixed-status queue archive/clear regression test failed.' }
    $clearedQueue = Get-JsonFile -Path $testQueuePath
    if (@($clearedQueue.Jobs).Count -ne 0) { throw 'Queue archive/clear left jobs in the active queue.' }
    $archiveRead = Get-JsonFile -Path $result.ArchivePath
    if (@($archiveRead.QueueSnapshot.Jobs).Count -ne 4) { throw 'Queue archive did not preserve all job records.' }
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

# Only exact v0.16.0 or already-patched destination hashes are accepted.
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
Write-Host 'Preflight passed: exact v0.16.0 baseline, invariant en-US/de-DE sampler tests, AppliedAt StrictMode test, mixed-status queue archive/clear and Running-job refusal, exact inventory/hashes and rollback guards.' -ForegroundColor Green
if ($PreflightOnly) { Write-Host 'Preflight-only: no workspace files changed.' -ForegroundColor Yellow; exit 0 }

$stamp = Get-Date -Format 'yyyyMMdd_HHmmss_fff'
$stageRoot = Join-Path $root ('Temp\InstallerStaging\StandaloneBenchmarkHotfix_v0.16.1_' + $stamp)
$backupRoot = Join-Path $root ('Backups\StandaloneBenchmarkHotfix_v0.16.1\' + $stamp)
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
        $temporary = $destination + '.v0161.' + $stamp + '.tmp'
        [void]$temporaryFiles.Add($temporary)
        Copy-Item -LiteralPath $stagedPath -Destination $temporary -Force
        if ((Get-FileSha256 $temporary) -ne $expected) { throw ('Destination staging copy mismatch: ' + $relative) }
        [void]$touched.Add($relative)
        Move-Item -LiteralPath $temporary -Destination $destination -Force
        if ((Get-FileSha256 $destination) -ne $expected) { throw ('Installed hash mismatch: ' + $relative) }
    }
    Write-Host ('LocalAI Standalone Benchmark Workbench v0.16.1 hotfix installed. Verified backups: ' + $backupRoot) -ForegroundColor Green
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
