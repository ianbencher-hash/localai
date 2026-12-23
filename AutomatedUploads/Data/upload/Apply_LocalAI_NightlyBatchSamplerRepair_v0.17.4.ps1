# LocalAI Nightly Batch Sampler Repair v0.17.4
# Target: Windows PowerShell 5.1. Repairs only the known v0.17.0 nightly-plan defect.
[CmdletBinding()]
param(
    [string]$WorkspaceRoot = 'C:\LocalAI',
    [switch]$PreflightOnly
)
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

function Get-FileSha256 {
    param([Parameter(Mandatory=$true)][string]$Path)
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256 -ErrorAction Stop).Hash.ToLowerInvariant()
}
function Get-GitBlobSha1 {
    param([Parameter(Mandatory=$true)][byte[]]$Bytes)
    $prefix = [System.Text.Encoding]::ASCII.GetBytes(('blob {0}' -f $Bytes.Length) + [char]0)
    $payload = New-Object byte[] ($prefix.Length + $Bytes.Length)
    [Array]::Copy($prefix,0,$payload,0,$prefix.Length)
    [Array]::Copy($Bytes,0,$payload,$prefix.Length,$Bytes.Length)
    $sha = [System.Security.Cryptography.SHA1]::Create()
    try { return ([System.BitConverter]::ToString($sha.ComputeHash($payload))).Replace('-','').ToLowerInvariant() }
    finally { $sha.Dispose() }
}
function ConvertTo-Lf {
    param([AllowEmptyString()][string]$Text)
    return [System.Text.RegularExpressions.Regex]::Replace($Text,"`r`n?","`n")
}
function Replace-ExactOnce {
    param([string]$Source,[string]$Old,[string]$New,[string]$Label)
    $count = [System.Text.RegularExpressions.Regex]::Matches($Source,[System.Text.RegularExpressions.Regex]::Escape($Old)).Count
    if ($count -ne 1) { throw ('Patch anchor count for {0} was {1}; expected exactly one. No files have been written.' -f $Label,$count) }
    return $Source.Replace($Old,$New)
}
function Test-PlanComplete {
    param($Plan)
    $expected = @('Phi-4-mini-instruct','Nemotron-3-Nano-4B','Gemma-4-26B-A4B','L3-8B-Stheno-v3.2')
    if (@($Plan.ModelConditions).Count -ne 4) { throw 'Nightly plan must contain exactly four standard model definitions.' }
    if (@($Plan.RequiredModelIds).Count -ne 4) { throw 'Nightly plan must require exactly four standard model IDs.' }
    foreach ($id in $expected) {
        if (@($Plan.RequiredModelIds | Where-Object { [string]$_ -eq $id }).Count -ne 1) { throw ('Required model missing or duplicated: '+$id) }
        $defs = @($Plan.ModelConditions | Where-Object { [string]$_.ModelId -eq $id })
        if ($defs.Count -ne 1) { throw ('Model condition missing or duplicated: '+$id) }
        foreach ($key in @('SpeculativeA','SpeculativeB')) {
            $spec = $defs[0].$key
            if ($null -eq $spec -or [string]::IsNullOrWhiteSpace([string]$spec.PresetId)) { throw ('Missing speculative preset: '+$id+'/'+$key) }
            if ([string]::IsNullOrWhiteSpace([string]$spec.Name)) { throw ('Missing speculative preset name: '+$id+'/'+[string]$spec.PresetId) }
            if ([string]::IsNullOrWhiteSpace([string]$spec.Provenance)) { throw ('Missing speculative preset provenance: '+$id+'/'+[string]$spec.PresetId) }
            if ($null -eq $spec.Parameters -or @($spec.Parameters.PSObject.Properties).Count -eq 0) { throw ('Missing explicit sampler Parameters: '+$id+'/'+[string]$spec.PresetId) }
            $allowed = @('temperature','top_p','top_k','min_p','rep_pen','rep_pen_range','presence_penalty','frequency_penalty')
            foreach ($property in @($spec.Parameters.PSObject.Properties)) {
                if ($allowed -notcontains [string]$property.Name) { throw ('Unsupported sampler field: '+[string]$property.Name) }
                $numeric = 0.0
                if ($null -eq $property.Value -or -not [double]::TryParse([string]$property.Value,[ref]$numeric) -or [double]::IsNaN($numeric) -or [double]::IsInfinity($numeric)) { throw ('Non-numeric sampler value: '+$id+'/'+[string]$spec.PresetId+'/'+[string]$property.Name) }
            }
        }
    }
    if ([int]$Plan.TargetRunCount -ne 80 -or @($Plan.LaunchConditions).Count -ne 5) { throw 'Nightly plan is not the expected 4-model x 4-scene x 5-condition 80-job design.' }
    return $true
}
function Get-UpdatedPlanText {
    param([string]$OriginalText)
    $plan = $OriginalText | ConvertFrom-Json -ErrorAction Stop
    $definitions = @{
        'Phi-4-mini-instruct' = @{
            SpeculativeA = @{Name='Phi exploratory: broader sampler';Parameters=[ordered]@{temperature=1.2;top_p=0.98;top_k=40;rep_pen=1.0;presence_penalty=1.0}}
            SpeculativeB = @{Name='Phi conservative: narrower sampler';Parameters=[ordered]@{temperature=0.2;top_p=0.9;top_k=20;rep_pen=1.0;presence_penalty=0.5}}
        }
        'Nemotron-3-Nano-4B' = @{
            SpeculativeA = @{Name='Nemotron exploratory: broader candidate set';Parameters=[ordered]@{temperature=1.15;top_p=1.0;top_k=40;rep_pen=1.0;presence_penalty=0.5}}
            SpeculativeB = @{Name='Nemotron conservative: compact candidate set';Parameters=[ordered]@{temperature=0.3;top_p=0.9;top_k=40;rep_pen=1.05;presence_penalty=0.5}}
        }
        'Gemma-4-26B-A4B' = @{
            SpeculativeA = @{Name='Gemma exploratory: wider sampler';Parameters=[ordered]@{temperature=1.2;top_p=0.98;top_k=80}}
            SpeculativeB = @{Name='Gemma conservative: narrower sampler';Parameters=[ordered]@{temperature=0.5;top_p=0.9;top_k=40}}
        }
        'L3-8B-Stheno-v3.2' = @{
            SpeculativeA = @{Name='Stheno exploratory: higher temperature and broader top-k';Parameters=[ordered]@{temperature=1.35;top_k=60;min_p=0.05;rep_pen=1.05}}
            SpeculativeB = @{Name='Stheno conservative: lower temperature and stronger repetition penalty';Parameters=[ordered]@{temperature=0.65;top_k=40;min_p=0.1;rep_pen=1.15}}
        }
    }
    $provenance = 'Captured from the actual KoboldCpp API Request payloads in successful LocalAI nightly preflight 2026-12-23 (PreflightId 20261223_165918_045_b7a6101f). These are the values actually applied in that preflight, not a claim of model-optimal settings.'
    foreach ($definition in @($plan.ModelConditions)) {
        $modelId = [string]$definition.ModelId
        if (-not $definitions.ContainsKey($modelId)) { throw ('Unexpected model in nightly plan: '+$modelId) }
        foreach ($key in @('SpeculativeA','SpeculativeB')) {
            $entry = $definitions[$modelId][$key]
            $spec = $definition.$key
            if ($null -eq $spec) { throw ('Missing plan slot: '+$modelId+'/'+$key) }
            $spec | Add-Member -Force -NotePropertyName Name -NotePropertyValue ([string]$entry.Name)
            $spec | Add-Member -Force -NotePropertyName Parameters -NotePropertyValue ([pscustomobject]$entry.Parameters)
            $spec | Add-Member -Force -NotePropertyName Provenance -NotePropertyValue $provenance
        }
    }
    Test-PlanComplete -Plan $plan | Out-Null
    $json = ConvertTo-Json -InputObject $plan -Depth 40
    return (ConvertTo-Lf -Text ($json + "`n"))
}
function Get-UpdatedNightlySource {
    param([string]$OriginalText)
    $text = ConvertTo-Lf -Text $OriginalText
    $oldAdd = @'
function Add-NightlyPresetsToPack {
    param([Parameter(Mandatory=$true)]$Pack,[Parameter(Mandatory=$true)]$Condition)
    foreach ($spec in @($Condition.SpeculativeA,$Condition.SpeculativeB)) {
        $existing = @($Pack.Presets | Where-Object { [string]$_.Id -eq [string]$spec.PresetId })
        if ($existing.Count -gt 1) { throw ('Duplicate speculative preset ID: ' + $spec.PresetId) }
        if ($existing.Count -eq 0) {
            $preset = [pscustomobject]@{Id=[string]$spec.PresetId;Name=[string]$spec.Name;Parameters=$spec.Parameters;Status='SPECULATIVE';Provenance=('Nightly experiment hypothesis: '+[string]$spec.Hypothesis);Hypothesis=[string]$spec.Hypothesis;ExpectedBenefit=[string]$spec.ExpectedBenefit;AnticipatedFailureMode=[string]$spec.FailureMode}
            $Pack.Presets = @($Pack.Presets) + @($preset)
        }
    }
    return $Pack
}
'@
    $newAdd = @'
function Add-NightlyPresetsToPack {
    param([Parameter(Mandatory=$true)]$Pack,[Parameter(Mandatory=$true)]$Condition)
    foreach ($spec in @($Condition.SpeculativeA,$Condition.SpeculativeB)) {
        if ($null -eq $spec -or [string]::IsNullOrWhiteSpace([string]$spec.PresetId)) {
            throw ('Nightly plan has a missing speculative preset definition for model: ' + [string]$Pack.ModelId)
        }
        if ([string]::IsNullOrWhiteSpace([string]$spec.Name)) {
            throw ('Nightly plan speculative preset has no Name: model {0}, preset {1}.' -f [string]$Pack.ModelId,[string]$spec.PresetId)
        }
        if ($null -eq $spec.Parameters -or @($spec.Parameters.PSObject.Properties).Count -eq 0) {
            throw ('Nightly plan speculative preset is missing its explicit Parameters object: model {0}, preset {1}.' -f [string]$Pack.ModelId,[string]$spec.PresetId)
        }
        $allowedParameters = @('temperature','top_p','top_k','min_p','rep_pen','rep_pen_range','presence_penalty','frequency_penalty')
        foreach ($parameter in @($spec.Parameters.PSObject.Properties)) {
            if ($allowedParameters -notcontains [string]$parameter.Name) {
                throw ('Unsupported speculative sampler field "{0}": model {1}, preset {2}.' -f [string]$parameter.Name,[string]$Pack.ModelId,[string]$spec.PresetId)
            }
            $numericValue = 0.0
            if ($null -eq $parameter.Value -or -not [double]::TryParse([string]$parameter.Value,[ref]$numericValue) -or [double]::IsNaN($numericValue) -or [double]::IsInfinity($numericValue)) {
                throw ('Non-numeric speculative sampler value "{0}": model {1}, preset {2}.' -f [string]$parameter.Name,[string]$Pack.ModelId,[string]$spec.PresetId)
            }
        }
        $existing = @($Pack.Presets | Where-Object { [string]$_.Id -eq [string]$spec.PresetId })
        if ($existing.Count -gt 1) { throw ('Duplicate speculative preset ID: ' + $spec.PresetId) }
        if ($existing.Count -eq 1) {
            $existingParameters = Get-NightlyObjectValue -Object $existing[0] -Name 'Parameters' -Default $null
            if ($null -eq $existingParameters -or (Get-NightlyJsonHash -Value $existingParameters) -ne (Get-NightlyJsonHash -Value $spec.Parameters)) {
                throw ('Existing model-pack preset parameters differ from the explicit nightly plan: model {0}, preset {1}.' -f [string]$Pack.ModelId,[string]$spec.PresetId)
            }
        } else {
            $preset = [pscustomobject]@{
                Id=[string]$spec.PresetId
                Name=[string]$spec.Name
                Parameters=$spec.Parameters
                Status='SPECULATIVE'
                Provenance=[string](Get-NightlyObjectValue -Object $spec -Name 'Provenance' -Default ('Nightly experiment hypothesis: '+[string]$spec.Hypothesis))
                Hypothesis=[string]$spec.Hypothesis
                ExpectedBenefit=[string]$spec.ExpectedBenefit
                AnticipatedFailureMode=[string]$spec.FailureMode
            }
            $Pack.Presets = @($Pack.Presets) + @($preset)
        }
    }
    return $Pack
}
'@
    $text = Replace-ExactOnce -Source $text -Old (ConvertTo-Lf $oldAdd) -New (ConvertTo-Lf $newAdd) -Label 'speculative preset validation'
    $oldGate = @'
    if ($included.Count -eq 0) { throw 'No registered model pack has a valid exact GGUF and four valid assigned scenes. The nightly queue was not built.' }
    $requiredModelIds=@($matrix.RequiredModelIds | ForEach-Object { [string]$_ })
    if ($requiredModelIds.Count -ne 4 -or (@($requiredModelIds | Select-Object -Unique)).Count -ne 4) { throw 'The revised nightly plan must declare exactly four unique RequiredModelIds.' }
    foreach ($requiredId in $requiredModelIds) { if ($includedIds -notcontains $requiredId) { throw ('Required model was not included; queue build is blocked: '+$requiredId) } }
'@
    $newGate = @'
    $requiredModelIds=@($matrix.RequiredModelIds | ForEach-Object { [string]$_ })
    if ($requiredModelIds.Count -ne 4 -or (@($requiredModelIds | Select-Object -Unique)).Count -ne 4) { throw 'The revised nightly plan must declare exactly four unique RequiredModelIds.' }
    $missingRequired = @($requiredModelIds | Where-Object { $includedIds -notcontains $_ })
    if ($included.Count -eq 0 -or $missingRequired.Count -gt 0) {
        $exclusionDetails = @($excluded | ForEach-Object { '{0}: {1}' -f [string]$_.ModelId,[string]$_.Reason })
        $detailText = if ($exclusionDetails.Count -gt 0) { $exclusionDetails -join ' | ' } else { 'No per-model exclusion reason was recorded.' }
        throw ("Nightly queue build blocked. No partial queue was saved. Required model(s) not eligible: {0}. Per-model diagnostics: {1}" -f ($missingRequired -join ', '),$detailText)
    }
'@
    $text = Replace-ExactOnce -Source $text -Old (ConvertTo-Lf $oldGate) -New (ConvertTo-Lf $newGate) -Label 'per-model eligibility diagnostics'
    return $text
}
function Get-UpdatedTestSource {
    param([string]$OriginalText)
    $text = ConvertTo-Lf -Text $OriginalText

    # Use short ASCII-only anchors. The target file is read as UTF-8, while
    # Windows PowerShell 5.1 may decode a no-BOM script using the ANSI code page.
    $jobAnchor = 'Assert-True ($totalJobs -eq 80)'
    $jobInsert = @'
# Windows PowerShell 5.1 reads no-BOM scripts through the active ANSI code page.
# The repaired .ps1 outputs must carry a UTF-8 BOM, and this test enforces it.
foreach ($scriptPath in @($nightPath,[string]$PSCommandPath)) {
    $scriptBytes = [System.IO.File]::ReadAllBytes($scriptPath)
    $hasUtf8Bom = $scriptBytes.Length -ge 3 -and $scriptBytes[0] -eq 0xEF -and $scriptBytes[1] -eq 0xBB -and $scriptBytes[2] -eq 0xBF
    Assert-True $hasUtf8Bom ('PowerShell 5.1 script is UTF-8 with BOM: ' + (Split-Path -Leaf $scriptPath))
}

# Validate both explicit sampler definitions for every ordinary nightly model.
foreach ($definition in $plan.ModelConditions) {
    foreach ($specKey in @('SpeculativeA','SpeculativeB')) {
        $spec = $definition.$specKey
        $parameterNames = @()
        if ($null -ne $spec -and $null -ne $spec.Parameters) {
            $parameterNames = @($spec.Parameters.PSObject.Properties | ForEach-Object { [string]$_.Name })
        }
        $allowedParameters = @('temperature','top_p','top_k','min_p','rep_pen','rep_pen_range','presence_penalty','frequency_penalty')
        $validParameters = ($parameterNames.Count -gt 0) -and (@($parameterNames | Where-Object { $allowedParameters -notcontains $_ }).Count -eq 0)
        Assert-True $validParameters ('Explicit supported sampler parameters exist: {0}/{1}' -f [string]$definition.ModelId,[string]$spec.PresetId)
        Assert-True (-not [string]::IsNullOrWhiteSpace([string]$spec.Name)) ('Speculative preset has a display name: ' + [string]$spec.PresetId)
        Assert-True (-not [string]::IsNullOrWhiteSpace([string]$spec.Provenance)) ('Speculative preset provenance is recorded: ' + [string]$spec.PresetId)
        foreach ($parameter in @($spec.Parameters.PSObject.Properties)) {
            $numeric = 0.0
            $isNumeric = $null -ne $parameter.Value -and [double]::TryParse([string]$parameter.Value,[ref]$numeric) -and -not [double]::IsNaN($numeric) -and -not [double]::IsInfinity($numeric)
            Assert-True $isNumeric ('Numeric sampler value: {0}/{1}/{2}' -f [string]$definition.ModelId,[string]$spec.PresetId,[string]$parameter.Name)
        }
    }
}
'@
    $jobInsert = (ConvertTo-Lf -Text $jobInsert).Trim() + [char]10
    $text = Replace-ExactOnce -Source $text -Old $jobAnchor -New ($jobInsert + $jobAnchor) -Label 'sampler regression coverage'

    $nightAnchor = 'Assert-True ($nightlyText.Contains(''Superseded queue archive SHA-256 does not match''))'
    $nightInsert = @'
Assert-True ($nightlyText.Contains('missing its explicit Parameters object')) 'Missing speculative sampler data fails with model/preset identity'
Assert-True ($nightlyText.Contains('Per-model diagnostics:')) 'Queue builder reports every model exclusion reason'
'@
    $nightInsert = (ConvertTo-Lf -Text $nightInsert).Trim() + [char]10
    $text = Replace-ExactOnce -Source $text -Old $nightAnchor -New ($nightInsert + $nightAnchor) -Label 'diagnostic regression assertions'
    return $text
}

try {
    $WorkspaceRoot = [System.IO.Path]::GetFullPath($WorkspaceRoot)
    if (-not (Test-Path -LiteralPath $WorkspaceRoot -PathType Container)) { throw ('LocalAI workspace not found: '+$WorkspaceRoot) }
    $planPath = Join-Path $WorkspaceRoot 'Config\Benchmarks\Standalone\NightlyExperimentPlan.json'
    $nightPath = Join-Path $WorkspaceRoot 'Launcher\Engine\Benchmarks\NightlyQualification.ps1'
    $testPath = Join-Path $WorkspaceRoot 'Tests\Benchmarks\Test-NightlyBatchRevision.ps1'
    $targets = @(
        [pscustomobject]@{Label='NightlyExperimentPlan.json';Path=$planPath;BaselineGit='9803c807a182d77cf1e24a2cdcc18f51ee77f19d';Kind='Plan'},
        [pscustomobject]@{Label='NightlyQualification.ps1';Path=$nightPath;BaselineGit='fa629f5b091eca6c8d49acb1f8affa8191d7e9e8';Kind='Nightly'},
        [pscustomobject]@{Label='Test-NightlyBatchRevision.ps1';Path=$testPath;BaselineGit='6653ee4644160261d025be3fbc1171b8bdf71464';Kind='Test'}
    )
    $prepared = New-Object System.Collections.ArrayList
    Write-Host '============================================================' -ForegroundColor Cyan
    Write-Host ' LocalAI Nightly Batch Sampler Repair v0.17.4' -ForegroundColor Cyan
    Write-Host (' Workspace: '+$WorkspaceRoot)
    Write-Host ' Restores eight previously smoke-tested sampler definitions.'
    Write-Host ' No model will be loaded and no benchmark job will be run.'
    Write-Host '============================================================' -ForegroundColor Cyan
    foreach ($entry in $targets) {
        if (-not (Test-Path -LiteralPath $entry.Path -PathType Leaf)) { throw ('Required installed file is missing: '+$entry.Path) }
        $originalBytes = [System.IO.File]::ReadAllBytes($entry.Path)
        $currentGit = Get-GitBlobSha1 -Bytes $originalBytes
        $originalText = [System.IO.File]::ReadAllText($entry.Path)
        $alreadyPatched = $false
        $candidateText = $originalText
        switch ($entry.Kind) {
            'Plan' {
                try { $currentPlan = $originalText | ConvertFrom-Json -ErrorAction Stop; Test-PlanComplete -Plan $currentPlan | Out-Null; $alreadyPatched=$true } catch { $alreadyPatched=$false }
                if (-not $alreadyPatched) {
                    if ($currentGit -ne $entry.BaselineGit) { throw ('Unrecognised installed baseline for '+$entry.Label+' | GitBlob='+$currentGit+'. Refusing to overwrite.') }
                    $candidateText = Get-UpdatedPlanText -OriginalText $originalText
                }
            }
            'Nightly' {
                $alreadyPatched = $originalText.Contains('missing its explicit Parameters object') -and $originalText.Contains('Per-model diagnostics:')
                if (-not $alreadyPatched) {
                    if ($currentGit -ne $entry.BaselineGit) { throw ('Unrecognised installed baseline for '+$entry.Label+' | GitBlob='+$currentGit+'. Refusing to overwrite.') }
                    $candidateText = Get-UpdatedNightlySource -OriginalText $originalText
                }
            }
            'Test' {
                $alreadyPatched = $originalText.Contains('Explicit supported sampler parameters exist:') -and $originalText.Contains('Per-model diagnostics:')
                # The test's second marker is the diagnostic string asserted in the updated source.
                if (-not $alreadyPatched) {
                    if ($currentGit -ne $entry.BaselineGit) { throw ('Unrecognised installed baseline for '+$entry.Label+' | GitBlob='+$currentGit+'. Refusing to overwrite.') }
                    $candidateText = Get-UpdatedTestSource -OriginalText $originalText
                    $alreadyPatched = $false
                }
            }
        }
        if ($entry.Kind -eq 'Plan') { $candidatePlan = $candidateText | ConvertFrom-Json -ErrorAction Stop; Test-PlanComplete -Plan $candidatePlan | Out-Null }
        if ($entry.Kind -in @('Nightly','Test')) {
            $tokens=$null;$parseErrors=$null
            [void][System.Management.Automation.Language.Parser]::ParseInput($candidateText,[ref]$tokens,[ref]$parseErrors)
            if (@($parseErrors).Count -gt 0) { throw ('Candidate parser check failed for '+$entry.Label+': '+(@($parseErrors | ForEach-Object { $_.Message }) -join '; ')) }
        }
        [void]$prepared.Add([pscustomobject]@{Label=$entry.Label;Path=$entry.Path;Kind=$entry.Kind;OriginalBytes=$originalBytes;OriginalSha256=(Get-FileSha256 -Path $entry.Path);OriginalGit=$currentGit;CandidateText=$candidateText;Changed=(-not $alreadyPatched)})
        if ($alreadyPatched) { Write-Host ('PASS  Already repaired: '+$entry.Label) -ForegroundColor Green }
        else { Write-Host ('PASS  Exact v0.17.0 source baseline recognised; candidate prepared: '+$entry.Label) -ForegroundColor Green }
    }
    Write-Host ''
    Write-Host 'PASS  All eight model-specific speculative presets have explicit numeric sampler parameters.' -ForegroundColor Green
    Write-Host 'PASS  Candidate NightlyQualification and regression-test scripts parse.' -ForegroundColor Green
    Write-Host ('Files requiring update: '+@($prepared | Where-Object { $_.Changed }).Count)
    foreach ($item in @($prepared | Where-Object { $_.Changed })) { Write-Host ('  UPDATE  '+$item.Label+' | current GitBlob='+$item.OriginalGit) }
    if ($PreflightOnly) { Write-Host ''; Write-Host 'PREFLIGHT ONLY: no files were changed.' -ForegroundColor Cyan; exit 0 }

    Write-Host ''
    Write-Host 'Backups will be written under C:\LocalAI\Backups\NightlyBatchSamplerRepair_v0.17.4.' -ForegroundColor Yellow
    Write-Host 'Updated PowerShell scripts are written and verified as UTF-8 with BOM.' -ForegroundColor Yellow
    Write-Host 'The regression test will verify both installed script BOMs. No inference or queue operation is performed.' -ForegroundColor Yellow
    $confirmation = Read-Host 'Type APPLY to install the reviewed repair'
    if ($confirmation -cne 'APPLY') { Write-Host 'Cancelled. No files were changed.' -ForegroundColor Yellow; exit 0 }

    $backupRoot = Join-Path $WorkspaceRoot ('Backups\NightlyBatchSamplerRepair_v0.17.4\'+(Get-Date -Format 'yyyyMMdd_HHmmss_fff'))
    New-Item -ItemType Directory -Path $backupRoot -Force | Out-Null
    $changed = New-Object System.Collections.ArrayList
    try {
        foreach ($item in $prepared) {
            $backup = Join-Path $backupRoot ($item.Label+'.original')
            [System.IO.File]::WriteAllBytes($backup,$item.OriginalBytes)
            if ((Get-FileSha256 -Path $backup) -ne $item.OriginalSha256) { throw ('Backup verification failed: '+$item.Label) }
            if (-not $item.Changed) { continue }
            $temp = $item.Path+'.samplerfix.tmp'
            $rollback = $item.Path+'.samplerfix.rollback'
            if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Force }
            if (Test-Path -LiteralPath $rollback) { throw ('Unexpected rollback file already exists; refusing to proceed: '+$rollback) }
            $writeBom = $item.Kind -in @('Nightly','Test')
            $writeEncoding = New-Object System.Text.UTF8Encoding($writeBom)
            [System.IO.File]::WriteAllText($temp,[string]$item.CandidateText,$writeEncoding)
            if ($writeBom) {
                $tempBytes = [System.IO.File]::ReadAllBytes($temp)
                $hasUtf8Bom = $tempBytes.Length -ge 3 -and $tempBytes[0] -eq 0xEF -and $tempBytes[1] -eq 0xBB -and $tempBytes[2] -eq 0xBF
                if (-not $hasUtf8Bom) { throw ('UTF-8 BOM verification failed: '+$item.Label) }
            }
            if ([System.IO.File]::ReadAllText($temp) -cne [string]$item.CandidateText) { throw ('Temporary candidate readback failed: '+$item.Label) }
            $candidateSha256 = Get-FileSha256 -Path $temp
            [System.IO.File]::Replace($temp,$item.Path,$rollback)
            [void]$changed.Add([pscustomobject]@{Path=$item.Path;Backup=$backup;OriginalSha256=$item.OriginalSha256;CandidateSha256=$candidateSha256;Rollback=$rollback;Label=$item.Label})
            if ((Get-FileSha256 -Path $item.Path) -ne $candidateSha256) { throw ('Installed file hash does not match the prepared candidate: '+$item.Label) }
            Write-Host ('REPLACED AND VERIFIED  '+$item.Label) -ForegroundColor Green
        }
        Write-Host ''
        Write-Host 'Running the revised Windows PowerShell 5.1 regression test...' -ForegroundColor Cyan
        $testLog = Join-Path $backupRoot 'RegressionTest.log'
        $powerShellExe = Join-Path $PSHOME 'powershell.exe'
        & $powerShellExe -NoLogo -NoProfile -ExecutionPolicy Bypass -File $testPath -WorkspaceRoot $WorkspaceRoot 2>&1 | Tee-Object -FilePath $testLog
        $testExit = $LASTEXITCODE
        if ($testExit -ne 0) { throw ('Regression test failed with exit code '+$testExit+'. Originals will be restored.') }
        foreach ($item in $changed) {
            if (-not (Test-Path -LiteralPath $item.Path -PathType Leaf)) { throw ('Post-write file missing: '+$item.Label) }
            if ((Get-FileSha256 -Path $item.Path) -ne $item.CandidateSha256) { throw ('Final installed file hash differs from the prepared candidate: '+$item.Label) }
        }
        Write-Host ''
        Write-Host 'SAMPLER REPAIR AND REGRESSION TEST PASSED.' -ForegroundColor Green
        Write-Host ('Verified backups: '+$backupRoot)
        Write-Host 'The nightly queue was not built, cleared or executed by this repair.'
    } catch {
        Write-Host ('ERROR: '+$_.Exception.Message) -ForegroundColor Red
        Write-Host 'Attempting verified restoration of every file replaced by this repair...' -ForegroundColor Yellow
        $restoreFailures = New-Object System.Collections.ArrayList
        foreach ($item in @($changed | Select-Object -Last $changed.Count)) {
            try {
                [System.IO.File]::Copy([string]$item.Backup,[string]$item.Path,$true)
                if ((Get-FileSha256 -Path $item.Path) -ne $item.OriginalSha256) { throw 'Restored hash differs from original backup.' }
                Write-Host ('RESTORED  '+$item.Label) -ForegroundColor Green
            } catch { [void]$restoreFailures.Add(($item.Label+': '+$_.Exception.Message)); Write-Host ('RESTORE FAILED  '+$item.Label) -ForegroundColor Red }
        }
        if ($restoreFailures.Count -gt 0) { throw ('Repair failed and one or more restorations require attention: '+($restoreFailures -join ' | ')) }
        throw 'Repair failed. All changed files were restored and SHA-256 verified.'
    }
} catch {
    Write-Host ''
    Write-Host ('REPAIR BLOCKED: '+$_.Exception.Message) -ForegroundColor Red
    exit 1
}
