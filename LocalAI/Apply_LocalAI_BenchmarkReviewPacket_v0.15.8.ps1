[CmdletBinding()]
param([switch]$PreflightOnly)
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$root = [System.IO.Path]::GetFullPath($PSScriptRoot)
$payload = Join-Path $root 'UpdatePayload\Packages\LocalAI_BenchmarkReviewPacket_v0.15.8'
$manifestPath = Join-Path $payload 'UpdateManifest.json'
if (-not (Test-Path -LiteralPath $payload -PathType Container)) { throw ('Package-specific payload directory is missing: ' + $payload) }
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
    [string](Get-RequiredManifestValue $m 'PackageId' 'manifest') -ne 'LocalAI_BenchmarkReviewPacket_v0.15.8') {
    throw 'Update manifest identity/schema mismatch.'
}

$requiredInstall = @(
    'Launcher/Engine/PipelineEngine.ps1',
    'Launcher/Modules/PipelineRunner/run.ps1',
    'Launcher/Engine/Diagnostics/Test-PipelineReliability.ps1',
    'Launcher/Engine/Export-BenchmarkReviewPacket.ps1',
    'Documentation/PIPELINE_ERROR_EVENT_ARCHIVE_v0.15.2.txt',
    'Documentation/BENCHMARK_REVIEW_PACKET_EXPORTER_v0.15.5.txt',
    'Documentation/Standalone_Specialist_Benchmark_Kit_v0.2.txt',
    'Documentation/LOCALAI_BENCHMARK_REVIEW_2026-12-20.txt'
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
$expectedPayloadKeys=@($installEntries + $referenceEntries | ForEach-Object { ([string](Get-RequiredManifestValue $_ 'Path' 'payload entry')).ToLowerInvariant() } | Sort-Object -Unique)
# Enumerate only this package's isolated payload directory. Older updates may leave
# stale files in the shared UpdatePayload parent; they are outside this package and
# must never be counted here. Ignore only common Windows Explorer metadata files.
$actualPayloadKeys=@(Get-ChildItem -LiteralPath $payload -File -Recurse -Force | Where-Object {
    $_.Name -ne 'UpdateManifest.json' -and $_.Name -notin @('desktop.ini','Thumbs.db','ehthumbs.db')
} | ForEach-Object { $_.FullName.Substring($payload.Length).TrimStart('\','/').Replace('\','/').ToLowerInvariant() } | Sort-Object -Unique)
$expectedPayloadSet=@{}
foreach ($k in $expectedPayloadKeys) { $expectedPayloadSet[$k]=$true }
$actualPayloadSet=@{}
foreach ($k in $actualPayloadKeys) { $actualPayloadSet[$k]=$true }
$missingPayloadKeys=@($expectedPayloadKeys | Where-Object { -not $actualPayloadSet.ContainsKey($_) })
$unexpectedPayloadKeys=@($actualPayloadKeys | Where-Object { -not $expectedPayloadSet.ContainsKey($_) })
if ($missingPayloadKeys.Count -gt 0 -or $unexpectedPayloadKeys.Count -gt 0) {
    $detail = 'Payload inventory mismatch.'
    if ($missingPayloadKeys.Count -gt 0) { $detail += ' Missing: ' + ($missingPayloadKeys -join ', ') + '.' }
    if ($unexpectedPayloadKeys.Count -gt 0) { $detail += ' Unmanifested: ' + ($unexpectedPayloadKeys -join ', ') + '.' }
    throw $detail
}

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

$runnerPayloadPath=Join-Path $payload 'Launcher\Modules\PipelineRunner\run.ps1'
$diagnosticPayloadPath=Join-Path $payload 'Launcher\Engine\Diagnostics\Test-PipelineReliability.ps1'
$exporterPayloadPath=Join-Path $payload 'Launcher\Engine\Export-BenchmarkReviewPacket.ps1'
$runnerPayloadText=Get-Content -LiteralPath $runnerPayloadPath -Raw -Encoding UTF8
$diagnosticPayloadText=Get-Content -LiteralPath $diagnosticPayloadPath -Raw -Encoding UTF8
$exporterPayloadText=Get-Content -LiteralPath $exporterPayloadPath -Raw -Encoding UTF8
$installerSource=Get-Content -LiteralPath $PSCommandPath -Raw -Encoding UTF8
# Build search tokens from fragments so the validation expressions themselves do
# not become the first occurrence found in the installer source.
$touchNeedle='[void]$touched.Add(' + '$r)'
$replaceNeedle='Move-Item -LiteralPath $temporary -Destination $destination -' + 'Force'
$rollbackNeedle='for ($rollbackIndex = $touched.Count -' + ' 1'
$backupHashNeedle='$expectedBackupHash=' + '[string]$backupMap[$r]'
$touchBeforeReplace=$installerSource.IndexOf($touchNeedle)
$replaceDestination=$installerSource.IndexOf($replaceNeedle)
$rollbackTouchedOnly=$installerSource.IndexOf($rollbackNeedle)
$rollbackOriginalHash=$installerSource.IndexOf($backupHashNeedle)
if ($touchBeforeReplace -lt 0 -or $replaceDestination -lt 0 -or $touchBeforeReplace -ge $replaceDestination -or $rollbackTouchedOnly -lt $replaceDestination -or $rollbackOriginalHash -lt $rollbackTouchedOnly) { throw 'Installer transaction guard is missing: destination changes must be tracked before replacement and rollback must validate the original hash.' }
if ($runnerPayloadText -notmatch 'function Invoke-BenchmarkReviewPacket' -or $runnerPayloadText -notmatch "'11' \{ Invoke-BenchmarkReviewPacket \}") { throw 'Pipeline Runner is missing the benchmark review packet menu integration.' }
if ($runnerPayloadText -notmatch 'Benchmark review packet export failed' -or $runnerPayloadText -notmatch 'ScriptLineNumber' -or $runnerPayloadText -notmatch 'ScriptStackTrace') { throw 'Pipeline Runner option 11 is missing exporter source-location error reporting.' }
if ($diagnosticPayloadText -notmatch 'Source line:' -or $diagnosticPayloadText -notmatch 'ScriptStackTrace') { throw 'Exporter diagnostic Test 25 is missing source-location error reporting.' }
if ($diagnosticPayloadText -match 'Test-Path -LiteralPath \$event1\.JsonPath -PathType Leaf -and Test-Path') { throw 'Test 23 still contains the repeated LiteralPath binding expression.' }
if ($diagnosticPayloadText -notmatch '\$event1JsonExists=Test-Path' -or $diagnosticPayloadText -notmatch '\$event2TextExists=Test-Path' -or $diagnosticPayloadText -notmatch '(?s)finally \{\s*if \(Test-Path -LiteralPath \$scratch') { throw 'Test 23 does not contain the separated assertions and finally cleanup.' }
if ($diagnosticPayloadText -notmatch '25_Benchmark_Review_Packet_Exporter' -or $diagnosticPayloadText -notmatch 'ScratchReviewPacketFixture') { throw 'Reliability diagnostics are missing the exporter fixture test.' }
# Validate the actual privacy and clipboard implementation, not a prose sentence
# whose wording may legitimately change between documentation revisions.
$safeFunctionStart=$exporterPayloadText.IndexOf('function Get-ReviewSafeText')
$outputFunctionStart=$exporterPayloadText.IndexOf('function Get-ReviewOutputExcerpt')
if ($safeFunctionStart -lt 0 -or $outputFunctionStart -le $safeFunctionStart) { throw 'Benchmark review exporter is missing its privacy sanitization helpers.' }
$safeFunctionText=$exporterPayloadText.Substring($safeFunctionStart,$outputFunctionStart-$safeFunctionStart)
$outputFunctionEnd=$exporterPayloadText.IndexOf('function Get-ReviewDurationSeconds',$outputFunctionStart)
if ($outputFunctionEnd -le $outputFunctionStart) { throw 'Benchmark review exporter output-excerpt helper is incomplete.' }
$outputFunctionText=$exporterPayloadText.Substring($outputFunctionStart,$outputFunctionEnd-$outputFunctionStart)
$redactionIndex=$safeFunctionText.IndexOf('$safe=[regex]::Replace')
$truncateIndex=$safeFunctionText.IndexOf('if ($safe.Length -gt $MaxLength)')
if ($redactionIndex -lt 0 -or $truncateIndex -le $redactionIndex -or
    $safeFunctionText -notmatch '\[REDACTED\]' -or
    $safeFunctionText -notmatch 'api\[_-\]\?key' -or
    $safeFunctionText -notmatch 'access\[_-\]\?token' -or
    $safeFunctionText -notmatch 'refresh\[_-\]\?token' -or
    $safeFunctionText -notmatch 'password' -or
    $safeFunctionText -notmatch 'authorization' -or
    $safeFunctionText -notmatch 'Bearer') {
    throw 'Benchmark review exporter credential sanitization is missing a required key pattern or redacts after excerpt truncation.'
}
if ($outputFunctionText -notmatch 'think\|analysis\|reasoning\|scratchpad' -or
    $outputFunctionText -notmatch 'Get-ReviewSafeText') {
    throw 'Benchmark review exporter is missing tagged-reasoning removal or safe excerpt sanitization.'
}
if ($exporterPayloadText -notmatch 'Set-Clipboard -Value \$markdownText' -or
    $exporterPayloadText -notmatch 'Get-Command Set-Clipboard' -or
    $exporterPayloadText -notmatch 'Clipboard copy unavailable in this session') {
    throw 'Benchmark review exporter is missing clipboard copy and fallback handling.'
}
if ($exporterPayloadText -notmatch 'Get-ReviewHardwareSnapshot' -or $exporterPayloadText -notmatch 'MetadataCoverage' -or $exporterPayloadText -notmatch 'BenchmarkAssets') { throw 'Benchmark review exporter is missing hardware sanitization, capture-coverage flags or benchmark fingerprints.' }
if ($exporterPayloadText -notmatch 'api\[_-\]\?key' -or $diagnosticPayloadText -notmatch 'json-key-secret' -or $diagnosticPayloadText -notmatch 'json-secret') { throw 'Exporter is missing the JSON-quoted credential redaction implementation or regression fixture.' }
if ($exporterPayloadText -notmatch 'Redact before truncation' -or $diagnosticPayloadText -notmatch 'LONGJSONSECRETSTART' -or $diagnosticPayloadText -notmatch 'LONGJSONSECRETEND') { throw 'Exporter is missing the redact-before-truncate regression guard.' }
$propertyCountStart=$exporterPayloadText.IndexOf('function Get-ReviewPropertyCount')
$generationFunctionStart=$exporterPayloadText.IndexOf('function Get-ReviewGenerationParameters')
if ($propertyCountStart -lt 0 -or $generationFunctionStart -le $propertyCountStart) { throw 'Exporter is missing the explicit generation-property counter.' }
$propertyCounterText=$exporterPayloadText.Substring($propertyCountStart,$generationFunctionStart-$propertyCountStart)
if ($propertyCounterText -notmatch 'foreach\s*\(\s*\$property\s+in\s+\$Object\.PSObject\.Properties\s*\)' -or $propertyCounterText -notmatch '\$count\+\+' -or $propertyCounterText -notmatch 'return \[int\]\$count' -or $exporterPayloadText -match 'PSObject\.Properties\.Count') { throw 'Exporter generation-property counting is not using the explicit cardinality-safe enumerator.' }
if ($diagnosticPayloadText -notmatch 'GenerationParameterCount -eq 3' -or $diagnosticPayloadText -notmatch 'GenerationParameterCount -eq 0' -or $diagnosticPayloadText -notmatch 'GenerationParameterCount -eq 1') { throw 'Exporter diagnostic fixture does not cover zero, one and multiple generation-parameter cases.' }

# Shared files must match a known previous project baseline or the new payload.
$known = @{
    'Launcher/Engine/PipelineEngine.ps1' = @('354096ae9fb34f07a99cff274cd0c17d6204ced2d6b2e27de8ea8a9aa6544e44','73f0e7e391db59a005a2fa5a9c6f91fa7a4f6dc099dc67cc1ff609ce9b593d44')
    'Launcher/Modules/PipelineRunner/run.ps1' = @('fa341aa6b845523396a093925c04c826e9505a7fa4620b79af6c9465a335481c','d9d683077b9bc56b262e1071366ff09b644bf1cc508eed211eeadafacf8f12cd','f4af4a2e388cb912f11b70de73501c7f03695b45654645f7d4b2095cc4741e92')
    'Launcher/Engine/Diagnostics/Test-PipelineReliability.ps1' = @('8bb7d0f8bbe8afd48aca60acf5b2e0d85e5c7b4281ede71c489f0112b476e563','4268bc82b77841a8e756161fac196adeaa21000be093fef1e004406c4576ec49','f5bbcde644aa0e8805e1bad735319682ec268294e05db403463882d7b94a022a3','5ef970d18d66b1551d85480c9735ef87ccc88fd97804c0d1fcedd0758d4ffbeb')
    'Launcher/Engine/Export-BenchmarkReviewPacket.ps1' = @('a4d5e108824c161e4218da36f616f206d44edafa0af56b2b9af3241a405a9e42')
    'Documentation/PIPELINE_ERROR_EVENT_ARCHIVE_v0.15.2.txt' = @('9e3807cccfe33c6f724ad22d5d354a80f36a4e8bfb83c5f2036019f7b3d502d3')
    'Documentation/BENCHMARK_REVIEW_PACKET_EXPORTER_v0.15.5.txt' = @('5fc20b6630530b2b7014137562c3ee478b3aa927d2ad9c00c9519613e6227d6c','12a5b36dd474330273e4f4205245c3db5a2b74b636db8ebf7370f5b92bd2ecd4','0c533012116ed51a23c1f13c5b3404add69cdbb3500af08dc6d2c722583151db')
    'Documentation/Standalone_Specialist_Benchmark_Kit_v0.2.txt' = @()
    'Documentation/LOCALAI_BENCHMARK_REVIEW_2026-12-20.txt' = @()
}
foreach ($entry in $installEntries) {
    $r = [string](Get-RequiredManifestValue $entry 'Path' 'install entry')
    $destination = Join-Path $root $r.Replace('/', '\')
    $currentHash = Get-Hash $destination
    $targetHash = $manifestHashByPath[$r.ToLowerInvariant()]
    $allowedPriorHashes = @()
    if ($known.ContainsKey($r)) { $allowedPriorHashes = @($known[$r]) }
    if ($currentHash -and $currentHash -ne $targetHash -and $currentHash -notin $allowedPriorHashes) {
        throw ('Refusing to overwrite unrecognised existing file: ' + $r)
    }
}
Write-Host 'Preflight passed: install payload, separate reference manifest, reference parity, control parity and safe replacement checks.' -ForegroundColor Green
if ($PreflightOnly) { Write-Host 'Preflight-only: no workspace changes made.' -ForegroundColor Yellow; exit 0 }

$stamp = Get-Date -Format 'yyyyMMdd_HHmmss_fff'
$stageRoot = Join-Path $root ('Temp\InstallerStaging\BenchmarkReviewPacket_v0.15.8_' + $stamp)
$backupRoot = Join-Path $root ('Backups\BenchmarkReviewPacket_v0.15.8\' + $stamp)
$backupMap = @{}
$touched = New-Object System.Collections.ArrayList
$temporaryFiles = New-Object System.Collections.ArrayList
try {
    New-Item -ItemType Directory -Path $stageRoot -Force | Out-Null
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
        # Preserve the original expected hash, not just a Boolean indicating that
        # a backup should exist. Rollback must reject a corrupted backup copy.
        $backupMap[$r] = $currentHash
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
        $temporary = $destination + '.v0158.' + $stamp + '.tmp'
        [void]$temporaryFiles.Add($temporary)
        Copy-Item -LiteralPath $source -Destination $temporary -Force
        if ((Get-Hash $temporary) -ne $expected) { throw ('Destination staging mismatch: ' + $r) }
        # Mark the destination before replacement so even a post-Move hash failure
        # restores the verified backup. No destination is marked during staging.
        [void]$touched.Add($r)
        Move-Item -LiteralPath $temporary -Destination $destination -Force
        if ((Get-Hash $destination) -ne $expected) { throw ('Installed hash mismatch: ' + $r) }
    }
    Write-Host ('LocalAI v0.15.7 installed. Verified backups: ' + $backupRoot) -ForegroundColor Green
if (Test-Path -LiteralPath $stageRoot -PathType Container) { Remove-Item -LiteralPath $stageRoot -Recurse -Force -ErrorAction SilentlyContinue }
} catch {
    $problem = $_.Exception.Message
    $changeCountBeforeRollback = $touched.Count
    $rollbackProblems = New-Object System.Collections.ArrayList
    # Only destinations marked immediately before replacement are rolled back.
    # A failure while staging or backing up must never copy an unverified partial
    # backup over an untouched live file.
    for ($rollbackIndex = $touched.Count - 1; $rollbackIndex -ge 0; $rollbackIndex--) {
        $r = [string]$touched[$rollbackIndex]
        $destination = Join-Path $root $r.Replace('/', '\')
        try {
            if ($backupMap.ContainsKey($r) -and -not [string]::IsNullOrEmpty([string]$backupMap[$r])) {
                $backup = Join-Path $backupRoot $r.Replace('/', '\')
                if (-not (Test-Path -LiteralPath $backup -PathType Leaf)) { throw ('Verified backup is missing during rollback: ' + $r) }
                $expectedBackupHash=[string]$backupMap[$r]
                if ((Get-Hash $backup) -ne $expectedBackupHash) { throw ('Backup hash no longer matches the pre-install destination: ' + $r) }
                $temporary = $destination + '.rollback.' + $stamp + '.tmp'
                [void]$temporaryFiles.Add($temporary)
                Copy-Item -LiteralPath $backup -Destination $temporary -Force
                if ((Get-Hash $temporary) -ne $expectedBackupHash) { throw ('Rollback temporary hash mismatch: ' + $r) }
                Move-Item -LiteralPath $temporary -Destination $destination -Force
                if ((Get-Hash $destination) -ne $expectedBackupHash) { throw ('Rollback verification failed: ' + $r) }
            } elseif ($backupMap.ContainsKey($r) -and [string]::IsNullOrEmpty([string]$backupMap[$r]) -and (Test-Path -LiteralPath $destination -PathType Leaf)) {
                Remove-Item -LiteralPath $destination -Force
            }
        } catch {
            [void]$rollbackProblems.Add(($_.Exception.Message))
        }
    }
    foreach ($temporaryPath in $temporaryFiles) {
        if (Test-Path -LiteralPath $temporaryPath -PathType Leaf) { Remove-Item -LiteralPath $temporaryPath -Force -ErrorAction SilentlyContinue }
    }
    if (Test-Path -LiteralPath $stageRoot -PathType Container) { Remove-Item -LiteralPath $stageRoot -Recurse -Force -ErrorAction SilentlyContinue }
    if ($rollbackProblems.Count -gt 0) {
        throw ('Installation failed: ' + $problem + ' | Rollback issue(s): ' + ($rollbackProblems -join '; '))
    }
    if ($changeCountBeforeRollback -eq 0) { throw ('Installation failed before destination replacement; existing workspace files were not modified: ' + $problem) }
    throw ('Installation failed; rollback of {0} destination(s) was verified: {1}' -f $changeCountBeforeRollback,$problem)
}

