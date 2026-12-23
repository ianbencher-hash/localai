[CmdletBinding()]
param([switch]$PreflightOnly)
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$workspaceRoot = [System.IO.Path]::GetFullPath($PSScriptRoot)
$payloadRoot = Join-Path $workspaceRoot 'UpdatePayload'
$manifestPath = Join-Path $payloadRoot 'UpdateManifest.json'
$required = @(
    'Launcher\Engine\PipelineEngine.ps1',
    'Launcher\Modules\PipelineRunner\run.ps1',
    'Launcher\Engine\Diagnostics\Test-PipelineReliability.ps1',
    'Config\Pipelines\Reasoning_To_Literary_Output_And_Integrity_Check.json',
    'Config\Pipelines\Mean_Publisher_Editorial_Diagnosis.json',
    'Config\Pipelines\Question_Assumption_And_Decision_Stress_Test.json',
    'Config\Pipelines\Pipeline_Error_Review_Council.json',
    'Config\Pipelines\Kestrel_Shelf_Benchmark_Council.json',
    'Config\Calculations\Examples\KestrelShelf_Benchmark_CalculationPlan_v1.json',
    'Documentation\Benchmarks\Kestrel_Shelf_Benchmark_Council_Input_v0.10.2.txt',
    'Documentation\Benchmarks\Kestrel_Shelf_Benchmark_Original_Source_v0.10.2.txt',
    'Documentation\Benchmarks\Kestrel_Shelf_Authoritative_Facts_v0.10.2.4.txt',
    'Launcher\Engine\Diagnostics\InstallerValidation.ps1'
)
$helperRelative = 'Launcher\Engine\Diagnostics\InstallerValidation.ps1'
$helperPath = Join-Path $payloadRoot $helperRelative
if (-not (Test-Path -LiteralPath $helperPath -PathType Leaf)) { throw ('Required installer-validation helper is missing: '+$helperRelative) }
# Verify the helper against the manifest BEFORE executing it.
if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) { throw 'UpdateManifest.json is missing from UpdatePayload.' }
$earlyManifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ([int]$earlyManifest.SchemaVersion -ne 1) { throw 'Unsupported update manifest schema.' }
$helperEntries = @($earlyManifest.Files | Where-Object { ([string]$_.Path).Replace('/','\') -ieq $helperRelative })
if ($helperEntries.Count -ne 1) { throw 'InstallerValidation.ps1 must have exactly one manifest entry.' }
$helperItem = $helperEntries[0]
if ([long](Get-Item -LiteralPath $helperPath).Length -ne [long]$helperItem.Length) { throw 'InstallerValidation.ps1 length does not match its manifest entry.' }
if ((Get-FileHash -LiteralPath $helperPath -Algorithm SHA256).Hash.ToUpperInvariant() -ne ([string]$helperItem.Sha256).ToUpperInvariant()) { throw 'InstallerValidation.ps1 SHA-256 does not match its manifest entry.' }
. $helperPath

Write-Host 'LocalAI Kestrel Benchmark Council v0.10.2.5' -ForegroundColor Cyan
Write-Host ('Workspace: '+$workspaceRoot)
Write-Host 'Preflight: validating all payload files, hashes, JSON and optional stage properties.' -ForegroundColor Cyan

# 1. Validate the allowlist and source containment before any destination is touched.
if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) { throw 'UpdateManifest.json is missing from UpdatePayload.' }
$manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ([int]$manifest.SchemaVersion -ne 1) { throw 'Unsupported update manifest schema.' }
if (@($required | Select-Object -Unique).Count -ne $required.Count) { throw 'Installer allowlist contains duplicate paths.' }
$manifestItems = @($manifest.Files)
if ($manifestItems.Count -ne $required.Count) { throw ('Manifest file count mismatch. Expected {0}, found {1}.' -f $required.Count,$manifestItems.Count) }
$requiredSet = @{}
foreach ($relative in $required) { $requiredSet[$relative.Replace('/','\').ToLowerInvariant()] = $true }
foreach ($item in $manifestItems) {
    $relative = ([string]$item.Path).Replace('/','\')
    if (-not $requiredSet.ContainsKey($relative.ToLowerInvariant())) { throw ('Manifest contains an unapproved path: '+$relative) }
    $source = [System.IO.Path]::GetFullPath((Join-Path $payloadRoot $relative))
    $payloadPrefix = [System.IO.Path]::GetFullPath($payloadRoot).TrimEnd('\','/') + [System.IO.Path]::DirectorySeparatorChar
    if (-not $source.StartsWith($payloadPrefix,[System.StringComparison]::OrdinalIgnoreCase)) { throw ('Payload path escapes UpdatePayload: '+$relative) }
    if (-not (Test-Path -LiteralPath $source -PathType Leaf)) { throw ('Required update file is missing: '+$relative) }
    $file = Get-Item -LiteralPath $source
    if ([long]$file.Length -ne [long]$item.Length) { throw ('Payload length mismatch: '+$relative) }
    $hash = (Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash.ToUpperInvariant()
    if ($hash -ne ([string]$item.Sha256).ToUpperInvariant()) { throw ('Payload SHA-256 mismatch: '+$relative) }
}
foreach ($relative in $required) {
    if (-not (@($manifestItems | Where-Object { ([string]$_.Path).Replace('/','\') -ieq $relative }).Count -eq 1)) { throw ('Manifest entry missing or duplicated: '+$relative) }
}

# 2. Validate scripts, JSON structure and optional booleans before creating backups.
$enginePath = Join-Path $payloadRoot 'Launcher\Engine\PipelineEngine.ps1'
$runnerPath = Join-Path $payloadRoot 'Launcher\Modules\PipelineRunner\run.ps1'
$engineText = Get-Content -LiteralPath $enginePath -Raw -Encoding UTF8
$runnerText = Get-Content -LiteralPath $runnerPath -Raw -Encoding UTF8
foreach ($marker in @('REASONING-TRACE HANDOFF MODE','function Assert-LocalAIRequiredReasoningTrace','function Get-LocalAIOptionalStageValue')) {
    if (-not $engineText.Contains($marker)) { throw ('Engine validation failed; required marker missing: '+$marker) }
}
foreach ($marker in @('Assert-LocalAIRequiredReasoningTrace','ReasoningTraceMissing')) {
    if (-not $runnerText.Contains($marker)) { throw ('Runner validation failed; required marker missing: '+$marker) }
}
foreach ($marker in @('$PSBoundParameters.ContainsKey(''InputTextOverride'')','DefaultInputFile','ReadAllText')) {
    if (-not $runnerText.Contains($marker)) { throw ('Runner input-handling validation failed; required marker missing: '+$marker) }
}
if ($runnerText.Contains('if ($null -ne $InputTextOverride)')) { throw 'Runner still contains the defective InputTextOverride null comparison.' }
$pipelineFiles = @($required | Where-Object { $_ -like 'Config\Pipelines\*.json' })
foreach ($relative in $pipelineFiles) {
    $data = Get-Content -LiteralPath (Join-Path $payloadRoot $relative) -Raw -Encoding UTF8 | ConvertFrom-Json
    if ([int](Get-LocalAIOptionalStringProperty -InputObject $data -Name 'SchemaVersion' -Default '0') -ne 1) { throw ('Invalid pipeline schema: '+$relative) }
    $stages = @($data.Stages)
    if ($stages.Count -eq 0) { throw ('Pipeline has no stages: '+$relative) }
    $ids = New-Object System.Collections.Generic.List[string]
    foreach ($stage in $stages) {
        $stageId = Get-LocalAIOptionalStringProperty -InputObject $stage -Name 'Id'
        $stageRole = Get-LocalAIOptionalStringProperty -InputObject $stage -Name 'StageRole'
        $outputContract = Get-LocalAIOptionalStringProperty -InputObject $stage -Name 'OutputContract'
        if ([string]::IsNullOrWhiteSpace($stageId)) { throw ('Stage ID missing: '+$relative) }
        if ($ids.Contains($stageId)) { throw ('Duplicate stage ID '+$stageId+' in '+$relative) }
        $ids.Add($stageId)
        if ([string]::IsNullOrWhiteSpace($stageRole) -or [string]::IsNullOrWhiteSpace($outputContract)) { throw ('Stage role/output contract missing: '+$data.Id+'/'+$stageId) }
        $reasoningRequired = Get-LocalAIOptionalBooleanProperty -InputObject $stage -Name 'ReasoningRequired' -Default:$false
        $reasoningOnly = Get-LocalAIOptionalBooleanProperty -InputObject $stage -Name 'ReasoningHandoffOnly' -Default:$false
        if ($reasoningRequired -and -not $reasoningOnly) { throw ('ReasoningRequired stage must declare ReasoningHandoffOnly: '+$data.Id+'/'+$stageId) }
        $maxTokens = Get-LocalAIOptionalStringProperty -InputObject $stage -Name 'MaxTokens' -Default '0'
        if ([int]$maxTokens -le 0) { throw ('Stage MaxTokens must be positive: '+$data.Id+'/'+$stageId) }
    }
    $finalStageId = Get-LocalAIOptionalStringProperty -InputObject $data -Name 'FinalOutputStageId'
    if (-not [string]::IsNullOrWhiteSpace($finalStageId) -and -not $ids.Contains($finalStageId)) { throw ('FinalOutputStageId not found in '+$relative+': '+$finalStageId) }
}
$diagnosticPath = Join-Path $payloadRoot 'Launcher\Engine\Diagnostics\Test-PipelineReliability.ps1'
$diagnosticText = Get-Content -LiteralPath $diagnosticPath -Raw -Encoding UTF8
foreach ($marker in @('Missing Truncated property','Null Truncated property','False Truncated property','True Truncated property','IDictionary missing Truncated property','IDictionary true Truncated property')) {
    if (-not $diagnosticText.Contains($marker)) { throw ('Recovery optional-field regression test is missing: '+$marker) }
}
if ($engineText.Contains('$StageRecord.Truncated')) { throw 'Engine contains an unsafe direct read of optional StageRecord.Truncated.' }

$helperTest = Test-LocalAIInstallerValidationHelpers
if (-not $helperTest.Passed -or $helperTest.Cases -ne 7) { throw 'Installer optional-property regression tests did not pass.' }
$fileTransactionTest = Test-LocalAIFileTransaction
if (-not $fileTransactionTest.Passed -or $fileTransactionTest.Cases -ne 3) { throw 'Installer file-transaction regression tests did not pass.' }

# Validate the Kestrel-specific plan when present in this release.
$kestrelPath = Join-Path $payloadRoot 'Config\Pipelines\Kestrel_Shelf_Benchmark_Council.json'
if (Test-Path -LiteralPath $kestrelPath -PathType Leaf) {
    $kestrel = Get-Content -LiteralPath $kestrelPath -Raw -Encoding UTF8 | ConvertFrom-Json
    if ([string]$kestrel.FinalOutputStageId -ne 'stheno_kestrel_final_integration') { throw 'Kestrel final output must be Stheno final integration.' }
    $planPath = Join-Path $payloadRoot 'Config\Calculations\Examples\KestrelShelf_Benchmark_CalculationPlan_v1.json'
    $plan = Get-Content -LiteralPath $planPath -Raw -Encoding UTF8 | ConvertFrom-Json
    if (@($plan.calculations).Count -ne 7) { throw 'Kestrel calculation plan must contain seven calculations.' }
    $defaultInputRelative = [string]$kestrel.DefaultInputFile
    if ([string]::IsNullOrWhiteSpace($defaultInputRelative) -or [System.IO.Path]::IsPathRooted($defaultInputRelative)) { throw 'Kestrel DefaultInputFile must be a non-empty workspace-relative path.' }
    $defaultInputFull = [System.IO.Path]::GetFullPath((Join-Path $payloadRoot $defaultInputRelative))
    $payloadPrefix = [System.IO.Path]::GetFullPath($payloadRoot).TrimEnd([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar) + [System.IO.Path]::DirectorySeparatorChar
    if (-not $defaultInputFull.StartsWith($payloadPrefix,[System.StringComparison]::OrdinalIgnoreCase)) { throw 'Kestrel DefaultInputFile escapes UpdatePayload.' }
    if (-not (Test-Path -LiteralPath $defaultInputFull -PathType Leaf)) { throw ('Kestrel DefaultInputFile does not exist: '+$defaultInputRelative) }
    if ([string]::IsNullOrWhiteSpace([System.IO.File]::ReadAllText($defaultInputFull,[System.Text.Encoding]::UTF8))) { throw 'Kestrel DefaultInputFile is empty.' }
    if (-not ($kestrel.PSObject.Properties.Name -contains 'ReferenceFiles') -or -not ($kestrel.ReferenceFiles.PSObject.Properties.Name -contains 'kestrel_audit_facts')) { throw 'Kestrel authoritative audit reference is not declared.' }
    $factsRelative=[string]$kestrel.ReferenceFiles.kestrel_audit_facts
    if ([string]::IsNullOrWhiteSpace($factsRelative) -or [System.IO.Path]::IsPathRooted($factsRelative)) { throw 'Kestrel reference file must be workspace-relative.' }
    $factsFull=[System.IO.Path]::GetFullPath((Join-Path $payloadRoot $factsRelative))
    $payloadPrefix=[System.IO.Path]::GetFullPath($payloadRoot).TrimEnd([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar)+[System.IO.Path]::DirectorySeparatorChar
    if (-not $factsFull.StartsWith($payloadPrefix,[System.StringComparison]::OrdinalIgnoreCase)) { throw 'Kestrel reference file escapes UpdatePayload.' }
    if (-not (Test-Path -LiteralPath $factsFull -PathType Leaf)) { throw ('Kestrel audit facts payload file does not exist: '+$factsRelative) }
    $factsText=[System.IO.File]::ReadAllText($factsFull,[System.Text.Encoding]::UTF8)
    if ($factsText.Length -lt 1500 -or $factsText.Length -gt 5000) { throw ('Kestrel audit facts file has an unexpected length: '+$factsText.Length) }
    $ornithStage=@($kestrel.Stages | Where-Object { $_.Id -eq 'ornith_kestrel_audit' })[0]
    if (-not ([string]$ornithStage.UserPromptTemplate -match '\{\{reference:kestrel_audit_facts\}\}')) { throw 'Ornith stage does not consume kestrel_audit_facts.' }
    if ([string]$ornithStage.UserPromptTemplate -match '\{\{input\}\}') { throw 'Ornith stage still duplicates the complete scenario instead of using its compact facts reference.' }
    if ([int]$ornithStage.MaxTokens -lt 1400) { throw 'Ornith audit output ceiling must be at least 1400 tokens.' }
}

Write-Host ('Preflight passed: {0} files; {1} optional-property cases; {2} file-transaction cases; Kestrel compact-reference checks.' -f $required.Count,$helperTest.Cases,$fileTransactionTest.Cases) -ForegroundColor Green
if ($PreflightOnly) { Write-Host 'Preflight-only mode: no files were backed up or installed.' -ForegroundColor Yellow; exit 0 }

# 3. Stage every payload file and verify it again before touching live destinations.
$stamp = Get-Date -Format 'yyyyMMdd_HHmmss_fff'
$stagingRoot = Join-Path $workspaceRoot ('Temp\InstallerStaging\{0}_{1}' -f 'KestrelBenchmarkCouncil_v0.10.2.5',$stamp)
$backupRoot = Join-Path $workspaceRoot ('Backups\KestrelBenchmarkCouncil_v0.10.2.5\'+$stamp)
New-Item -ItemType Directory -Path $stagingRoot -Force | Out-Null
$existing = @{}
$touched = New-Object System.Collections.Generic.List[string]
try {
    foreach ($item in $manifestItems) {
        $relative = ([string]$item.Path).Replace('/','\')
        $source = Join-Path $payloadRoot $relative
        $staged = Join-Path $stagingRoot $relative
        $stageDirectory = Split-Path -Parent $staged
        if (-not (Test-Path -LiteralPath $stageDirectory -PathType Container)) { New-Item -ItemType Directory -Path $stageDirectory -Force | Out-Null }
        Copy-Item -LiteralPath $source -Destination $staged -Force
        $stagedHash = (Get-FileHash -LiteralPath $staged -Algorithm SHA256).Hash.ToUpperInvariant()
        if ($stagedHash -ne ([string]$item.Sha256).ToUpperInvariant()) { throw ('Staged file verification failed: '+$relative) }
    }

    # Back up ALL existing destinations before the first live replacement.
    foreach ($relative in $required) {
        $destination = Join-Path $workspaceRoot $relative
        $existing[$relative] = (Test-Path -LiteralPath $destination -PathType Leaf)
        if ($existing[$relative]) {
            $backup = Join-Path $backupRoot $relative
            $backupDirectory = Split-Path -Parent $backup
            if (-not (Test-Path -LiteralPath $backupDirectory -PathType Container)) { New-Item -ItemType Directory -Path $backupDirectory -Force | Out-Null }
            Copy-Item -LiteralPath $destination -Destination $backup -Force
            if (-not (Test-Path -LiteralPath $backup -PathType Leaf)) { throw ('Backup creation failed: '+$relative) }
            $destinationHash = (Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash.ToUpperInvariant()
            $backupHash = (Get-FileHash -LiteralPath $backup -Algorithm SHA256).Hash.ToUpperInvariant()
            if ($destinationHash -ne $backupHash) { throw ('Backup hash verification failed: '+$relative) }
        }
    }

    # Install through a verified temporary sibling using PowerShell Move-Item.
    # No .NET File.Replace call or nullable backup-path argument is used.
    foreach ($relative in $required) {
        $staged = Join-Path $stagingRoot $relative
        $destination = Join-Path $workspaceRoot $relative
        $destinationDirectory = Split-Path -Parent $destination
        if (-not (Test-Path -LiteralPath $destinationDirectory -PathType Container)) { New-Item -ItemType Directory -Path $destinationDirectory -Force | Out-Null }
        $temporaryDestination = Join-Path $destinationDirectory ([System.IO.Path]::GetRandomFileName()+'.localai_install.tmp')
        $touched.Add($relative)
        try {
            Copy-Item -LiteralPath $staged -Destination $temporaryDestination -Force
            $stagedHash = (Get-FileHash -LiteralPath $staged -Algorithm SHA256).Hash.ToUpperInvariant()
            $temporaryHash = (Get-FileHash -LiteralPath $temporaryDestination -Algorithm SHA256).Hash.ToUpperInvariant()
            if ($temporaryHash -ne $stagedHash) { throw ('Destination staging verification failed: '+$relative) }
            Move-Item -LiteralPath $temporaryDestination -Destination $destination -Force
            $installedHash = (Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash.ToUpperInvariant()
            if ($installedHash -ne $stagedHash) { throw ('Installed destination hash verification failed: '+$relative) }
        } finally {
            if (Test-Path -LiteralPath $temporaryDestination -PathType Leaf) { Remove-Item -LiteralPath $temporaryDestination -Force -ErrorAction SilentlyContinue }
        }
        Write-Host ('Installed and verified: '+$relative) -ForegroundColor Green
    }
    Write-Host ''
    Write-Host 'Installation completed successfully.' -ForegroundColor Green
    Write-Host ('Backups: '+$backupRoot)
    Write-Host 'The Kestrel Benchmark Council v0.10.2.5 with reliable Kestrel input binding and DeepSeek reasoning-only handoff are installed. Run Pipeline Runner option 10, then select Kestrel Shelf Benchmark.'
} catch {
    $installError = $_.Exception.Message
    $rollbackErrors = New-Object System.Collections.Generic.List[string]
    for ($i=$touched.Count-1; $i -ge 0; $i--) {
        $relative = $touched[$i]
        $destination = Join-Path $workspaceRoot $relative
        try {
            if ($existing[$relative]) {
                $backup = Join-Path $backupRoot $relative
                $destinationDirectory = Split-Path -Parent $destination
                $restoreTemp = Join-Path $destinationDirectory ([System.IO.Path]::GetRandomFileName()+'.localai_restore.tmp')
                try {
                    Copy-Item -LiteralPath $backup -Destination $restoreTemp -Force
                    $backupHash = (Get-FileHash -LiteralPath $backup -Algorithm SHA256).Hash.ToUpperInvariant()
                    $restoreHash = (Get-FileHash -LiteralPath $restoreTemp -Algorithm SHA256).Hash.ToUpperInvariant()
                    if ($backupHash -ne $restoreHash) { throw ('Rollback staging hash mismatch: '+$relative) }
                    Move-Item -LiteralPath $restoreTemp -Destination $destination -Force
                    $restoredHash = (Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash.ToUpperInvariant()
                    if ($restoredHash -ne $backupHash) { throw ('Rollback destination hash mismatch: '+$relative) }
                } finally {
                    if (Test-Path -LiteralPath $restoreTemp -PathType Leaf) { Remove-Item -LiteralPath $restoreTemp -Force -ErrorAction SilentlyContinue }
                }
            } else {
                if (Test-Path -LiteralPath $destination -PathType Leaf) { Remove-Item -LiteralPath $destination -Force }
            }
        } catch { $rollbackErrors.Add(($relative+': '+$_.Exception.Message)) }
    }
    if ($rollbackErrors.Count -gt 0) { throw ('Installation failed: {0}. ROLLBACK INCOMPLETE: {1}. Backups: {2}' -f $installError,($rollbackErrors -join ' | '),$backupRoot) }
    throw ('Installation failed and all touched destinations were restored or removed: '+$installError+' Backups retained at: '+$backupRoot)
} finally {
    if (Test-Path -LiteralPath $stagingRoot -PathType Container) { Remove-Item -LiteralPath $stagingRoot -Recurse -Force -ErrorAction SilentlyContinue }
}
