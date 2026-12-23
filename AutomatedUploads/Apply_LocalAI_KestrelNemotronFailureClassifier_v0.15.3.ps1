[CmdletBinding()]
param([switch]$PreflightOnly)
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$root = [System.IO.Path]::GetFullPath($PSScriptRoot)
$payload = Join-Path $root 'UpdatePayload'
$manifestPath = Join-Path $payload 'UpdateManifest.json'
if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) { throw 'UpdateManifest.json is missing.' }
$m = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json

function Get-RequiredManifestValue {
    param([object]$Entry, [string]$Name, [string]$Label)
    if ($null -eq $Entry) { throw ('Manifest entry is null: ' + $Label) }
    $property = $Entry.PSObject.Properties[$Name]
    if ($null -eq $property) { throw ('Manifest entry is missing required property ' + $Name + ': ' + $Label) }
    return $property.Value
}
function Normalize-ManifestPath {
    param([string]$Path, [string]$Label)
    $p = $Path.Replace('\','/')
    if ([string]::IsNullOrWhiteSpace($p) -or [System.IO.Path]::IsPathRooted($p) -or $p -match '(^|/)\.\.(/|$)' -or $p -match ':') {
        throw ('Unsafe manifest path: ' + $Label)
    }
    return $p
}
function Get-Hash {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return '' }
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

if ([int](Get-RequiredManifestValue $m 'SchemaVersion' 'manifest') -ne 1 -or
    [string](Get-RequiredManifestValue $m 'PackageId' 'manifest') -ne 'LocalAI_KestrelNemotronFailureClassifier_v0.15.3') {
    throw 'Update manifest identity/schema mismatch.'
}

$requiredInstall = @(
    'Launcher/Engine/PipelineEngine.ps1',
    'Launcher/Modules/PipelineRunner/run.ps1',
    'Launcher/Engine/Diagnostics/Test-PipelineReliability.ps1',
    'Documentation/PIPELINE_ERROR_EVENT_ARCHIVE_v0.15.2.txt'
)
$requiredReferences = @(
    'Config/Pipelines/Kestrel_Shelf_Benchmark_Gemma_NemotronTimeline_PhiNPC_v0151.json',
    'Config/Pipelines/Kestrel_Shelf_Benchmark_Gemma_NemotronDualSpecialists_v0151.json'
)

$manifestHashByPath = @{}
$installEntries = @($m.Files)
$referenceEntries = @($m.ReferenceFiles)
if ($installEntries.Count -ne $requiredInstall.Count) { throw 'Install manifest has an unexpected entry count.' }
if ($referenceEntries.Count -ne $requiredReferences.Count) { throw 'Reference manifest has an unexpected entry count.' }

function Test-ManifestEntries {
    param([object[]]$Entries, [string]$Section, [hashtable]$HashMap, [string]$PayloadRoot)
    foreach ($entry in $Entries) {
        $rawPath = [string](Get-RequiredManifestValue $entry 'Path' ($Section + ' entry'))
        $relative = Normalize-ManifestPath $rawPath ($Section + ' entry')
        $key = $relative.ToLowerInvariant()
        if ($HashMap.ContainsKey($key)) { throw ('Duplicate manifest path: ' + $relative) }
        $lengthValue = Get-RequiredManifestValue $entry 'Length' $relative
        $shaValue = [string](Get-RequiredManifestValue $entry 'Sha256' $relative)
        if ([long]$lengthValue -lt 0) { throw ('Invalid manifest length: ' + $relative) }
        if ($shaValue -notmatch '^[0-9a-fA-F]{64}$') { throw ('Invalid SHA-256 value: ' + $relative) }
        $source = Join-Path $PayloadRoot $relative.Replace('/', '\')
        if (-not (Test-Path -LiteralPath $source -PathType Leaf)) { throw ('Payload/reference file missing: ' + $relative) }
        $item = Get-Item -LiteralPath $source
        if ([long]$item.Length -ne [long]$lengthValue) { throw ('Payload/reference length mismatch: ' + $relative) }
        if ((Get-Hash $source) -ne $shaValue.ToLowerInvariant()) { throw ('Payload/reference SHA-256 mismatch: ' + $relative) }
        if ($relative -like '*.ps1') {
            foreach ($byte in [System.IO.File]::ReadAllBytes($source)) {
                if ($byte -gt 127) { throw ('PowerShell script must be ASCII-only: ' + $relative) }
            }
        }
        $HashMap[$key] = $shaValue.ToLowerInvariant()
    }
}
Test-ManifestEntries -Entries $installEntries -Section 'install' -HashMap $manifestHashByPath -PayloadRoot $payload
Test-ManifestEntries -Entries $referenceEntries -Section 'reference' -HashMap $manifestHashByPath -PayloadRoot $payload
foreach ($r in $requiredInstall) { if (-not $manifestHashByPath.ContainsKey($r.ToLowerInvariant())) { throw ('Manifest omitted required install file: ' + $r) } }
foreach ($r in $requiredReferences) { if (-not $manifestHashByPath.ContainsKey($r.ToLowerInvariant())) { throw ('Manifest omitted required reference file: ' + $r) } }

# Confirm the active Phi control is present and both Nemotron candidate source files
# match the exact reference copies embedded in this package. ReferenceFiles are
# validated, but are deliberately NOT installed or overwritten.
$phiPath = Join-Path $root 'Config\Pipelines\Kestrel_Shelf_Benchmark_Gemma_Phi_Specialists_v0150.json'
if (-not (Test-Path -LiteralPath $phiPath -PathType Leaf)) { throw 'Phi specialist control pipeline is missing.' }
$phi = Get-Content -LiteralPath $phiPath -Raw -Encoding UTF8 | ConvertFrom-Json
foreach ($r in $requiredReferences) {
    $dest = Join-Path $root $r.Replace('/', '\')
    $expected = $manifestHashByPath[$r.ToLowerInvariant()]
    $actual = Get-Hash $dest
    if ($actual -eq '') { throw ('Installed Nemotron candidate pipeline is missing: ' + $r) }
    if ($actual -ne $expected) { throw ('Installed Nemotron candidate differs from the benchmark reference in this package: ' + $r) }
    $candidate = Get-Content -LiteralPath $dest -Raw -Encoding UTF8 | ConvertFrom-Json
    if ([int]$candidate.SchemaVersion -ne 1 -or @($candidate.Stages).Count -ne 6) { throw ('Invalid Nemotron candidate schema/stage count: ' + $r) }
    if ([string]$candidate.DefaultInputFile -ne [string]$phi.DefaultInputFile -or
        [string]$candidate.CalculationPlanPath -ne [string]$phi.CalculationPlanPath -or
        [string]$candidate.BenchmarkLogging.DatasetName -ne [string]$phi.BenchmarkLogging.DatasetName) {
        throw ('Nemotron candidate does not share benchmark input/plan/dataset with Phi control: ' + $r)
    }
    if ([string]$candidate.Stages[0].ModelProfileId -ne 'Nemotron-3-Nano-4B') { throw ('Nemotron profile ID incorrect: ' + $r) }
}

# Only the three shared runtime/runner/diagnostic files have known v0.15.1
# baselines. A file must match either that baseline or this package's payload.
$known = @{
    'Launcher/Engine/PipelineEngine.ps1' = '354096ae9fb34f07a99cff274cd0c17d6204ced2d6b2e27de8ea8a9aa6544e44'
    'Launcher/Modules/PipelineRunner/run.ps1' = 'fa341aa6b845523396a093925c04c826e9505a7fa4620b79af6c9465a335481c'
    'Launcher/Engine/Diagnostics/Test-PipelineReliability.ps1' = '8bb7d0f8bbe8afd48aca60acf5b2e0d85e5c7b4281ede71c489f0112b476e563'
}
foreach ($r in $known.Keys) {
    $destination = Join-Path $root $r.Replace('/', '\')
    $currentHash = Get-Hash $destination
    $targetHash = $manifestHashByPath[$r.ToLowerInvariant()]
    if ($currentHash -and $currentHash -ne $known[$r] -and $currentHash -ne $targetHash) {
        throw ('Refusing to overwrite unrecognised existing file: ' + $r)
    }
}
Write-Host 'Preflight passed: install payload, separate reference manifest, reference parity, control parity and safe replacement checks.' -ForegroundColor Green
if ($PreflightOnly) { Write-Host 'Preflight-only: no workspace changes made.' -ForegroundColor Yellow; exit 0 }

$stamp = Get-Date -Format 'yyyyMMdd_HHmmss_fff'
$stageRoot = Join-Path $root ('Temp\InstallerStaging\KestrelNemotron_v0.15.3_' + $stamp)
$backupRoot = Join-Path $root ('Backups\KestrelNemotron_v0.15.3\' + $stamp)
New-Item -ItemType Directory -Path $stageRoot -Force | Out-Null
$backupMap = @{}
$touched = New-Object System.Collections.ArrayList
try {
    foreach ($entry in $installEntries) {
        $r = [string](Get-RequiredManifestValue $entry 'Path' 'install entry')
        $expected = $manifestHashByPath[$r.ToLowerInvariant()]
        $source = Join-Path $payload $r.Replace('/', '\')
        $staged = Join-Path $stageRoot $r.Replace('/', '\')
        $directory = Split-Path -Parent $staged
        if (-not (Test-Path -LiteralPath $directory -PathType Container)) { New-Item -ItemType Directory -Path $directory -Force | Out-Null }
        Copy-Item -LiteralPath $source -Destination $staged -Force
        if ((Get-Hash $staged) -ne $expected) { throw ('Staging verification failed: ' + $r) }
    }
    foreach ($entry in $installEntries) {
        $r = [string](Get-RequiredManifestValue $entry 'Path' 'install entry')
        $destination = Join-Path $root $r.Replace('/', '\')
        $currentHash = Get-Hash $destination
        $backupMap[$r] = ($currentHash -ne '')
        if ($currentHash -ne '') {
            $backup = Join-Path $backupRoot $r.Replace('/', '\')
            $directory = Split-Path -Parent $backup
            if (-not (Test-Path -LiteralPath $directory -PathType Container)) { New-Item -ItemType Directory -Path $directory -Force | Out-Null }
            Copy-Item -LiteralPath $destination -Destination $backup -Force
            if ((Get-Hash $backup) -ne $currentHash) { throw ('Backup verification failed: ' + $r) }
        }
    }
    foreach ($entry in $installEntries) {
        $r = [string](Get-RequiredManifestValue $entry 'Path' 'install entry')
        $expected = $manifestHashByPath[$r.ToLowerInvariant()]
        $source = Join-Path $stageRoot $r.Replace('/', '\')
        $destination = Join-Path $root $r.Replace('/', '\')
        $directory = Split-Path -Parent $destination
        if (-not (Test-Path -LiteralPath $directory -PathType Container)) { New-Item -ItemType Directory -Path $directory -Force | Out-Null }
        if ((Get-Hash $destination) -eq $expected) { continue }
        $temporary = $destination + '.v0153.tmp'
        if (Test-Path -LiteralPath $temporary) { Remove-Item -LiteralPath $temporary -Force }
        Copy-Item -LiteralPath $source -Destination $temporary -Force
        if ((Get-Hash $temporary) -ne $expected) { throw ('Destination staging mismatch: ' + $r) }
        Move-Item -LiteralPath $temporary -Destination $destination -Force
        if ((Get-Hash $destination) -ne $expected) { throw ('Installed hash mismatch: ' + $r) }
        [void]$touched.Add($r)
    }
    Write-Host ('LocalAI v0.15.3 installed. Verified backups: ' + $backupRoot) -ForegroundColor Green
} catch {
    $problem = $_.Exception.Message
    foreach ($entry in $installEntries) {
        $r = [string](Get-RequiredManifestValue $entry 'Path' 'install entry')
        $destination = Join-Path $root $r.Replace('/', '\')
        if ($backupMap.ContainsKey($r) -and $backupMap[$r]) {
            $backup = Join-Path $backupRoot $r.Replace('/', '\')
            if (Test-Path -LiteralPath $backup -PathType Leaf) {
                $temporary = $destination + '.rollback.tmp'
                Copy-Item -LiteralPath $backup -Destination $temporary -Force
                Move-Item -LiteralPath $temporary -Destination $destination -Force
            }
        } elseif ($backupMap.ContainsKey($r) -and -not $backupMap[$r] -and (Test-Path -LiteralPath $destination -PathType Leaf)) {
            Remove-Item -LiteralPath $destination -Force
        }
    }
    throw ('Installation failed; rollback attempted: ' + $problem)
}
