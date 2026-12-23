[CmdletBinding()]
param()
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

function Test-ObjectProperty {
    param([Parameter(Mandatory=$true)]$Object,[Parameter(Mandatory=$true)][string]$Name)
    if ($null -eq $Object) { return $false }
    return ($null -ne $Object.PSObject.Properties[$Name])
}

$workspaceRoot = [System.IO.Path]::GetFullPath($PSScriptRoot)
$payloadRoot = Join-Path $workspaceRoot 'UpdatePayload'
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$backupRoot = Join-Path $workspaceRoot ('Backups\ContextHandoffManager_v0.9.1\{0}' -f $stamp)
Write-Host 'LocalAI Context and Handoff Manager v0.9.1' -ForegroundColor Cyan

$requiredFiles = @(
    'Launcher\Engine\PipelineEngine.ps1',
    'Launcher\Modules\PipelineRunner\run.ps1',
    'Config\Pipelines\Reasoning_To_Literary_Output_And_Integrity_Check.json',
    'Config\Pipelines\Mean_Publisher_Editorial_Diagnosis.json',
    'Config\Pipelines\Question_Assumption_And_Decision_Stress_Test.json'
)

foreach ($required in @(
    'Start_LocalAI.bat',
    (Join-Path $workspaceRoot 'Launcher\Modules\PipelineRunner\run.ps1'),
    (Join-Path $workspaceRoot 'Launcher\Modules\RuntimeManager\run.ps1'),
    (Join-Path $workspaceRoot 'Config\Pipelines'),
    (Join-Path $workspaceRoot 'Config\GenerationProfiles\KoboldCpp')
)) {
    if (-not (Test-Path -LiteralPath $required)) { throw ('Required installed component not found: {0}' -f $required) }
}
if (-not (Test-Path -LiteralPath $payloadRoot -PathType Container)) {
    throw 'UpdatePayload is missing. Extract the complete ZIP directly into C:\LocalAI.'
}
foreach ($relative in $requiredFiles) {
    $source = Join-Path $payloadRoot $relative
    if (-not (Test-Path -LiteralPath $source -PathType Leaf)) { throw ('Required update file missing: {0}' -f $relative) }
}

$engine = Get-Content -LiteralPath (Join-Path $payloadRoot 'Launcher\Engine\PipelineEngine.ps1') -Raw -Encoding UTF8
$runner = Get-Content -LiteralPath (Join-Path $payloadRoot 'Launcher\Modules\PipelineRunner\run.ps1') -Raw -Encoding UTF8
foreach ($marker in @('Get-LocalAIKoboldContextLimit','Get-LocalAIKoboldMessageTokenCount','Limit-LocalAITextToTokens','WasTruncated','Get-LocalAIHttpFailureDetails')) {
    if ($engine -notmatch [regex]::Escape($marker)) { throw ('Pipeline engine is missing required context-management function/marker: {0}' -f $marker) }
}
foreach ($marker in @('LastAttemptedStage','HandoffTokenLimits','Show-ContextDiagnostics','ExpandedUserPrompt')) {
    if ($runner -notmatch [regex]::Escape($marker)) { throw ('Pipeline runner is missing required handoff/diagnostic marker: {0}' -f $marker) }
}

# Parse all pipeline definitions. HandoffTokenLimits is optional by design:
# the first stage has no preceding model output, so it normally has no such property.
$parsedPipelines = @{}
foreach ($relative in @($requiredFiles | Where-Object { $_ -like '*.json' })) {
    $jsonPath = Join-Path $payloadRoot $relative
    try { $definition = Get-Content -LiteralPath $jsonPath -Raw -Encoding UTF8 | ConvertFrom-Json }
    catch { throw ('Invalid pipeline JSON {0}: {1}' -f $relative,$_.Exception.Message) }
    $parsedPipelines[$relative] = $definition
    if (Test-ObjectProperty -Object $definition -Name 'Stages') {
        foreach ($stage in @($definition.Stages)) {
            if (Test-ObjectProperty -Object $stage -Name 'HandoffTokenLimits') {
                $limits = $stage.HandoffTokenLimits
                if ($null -ne $limits) {
                    foreach ($property in $limits.PSObject.Properties) {
                        $n = 0
                        if (-not [int]::TryParse([string]$property.Value,[ref]$n) -or $n -lt 0) {
                            throw ('Pipeline {0}, stage {1}: handoff limit {2} must be a non-negative integer.' -f $relative,$stage.Id,$property.Name)
                        }
                    }
                }
            }
        }
    }
}

$main = $parsedPipelines['Config\Pipelines\Reasoning_To_Literary_Output_And_Integrity_Check.json']
if (-not (Test-ObjectProperty -Object $main -Name 'ContextManager')) { throw 'Main pipeline is missing ContextManager configuration.' }
if ([string]$main.ContextManager.Mode -ne 'ExactTokenizerPreflight' -or @($main.Stages).Count -ne 4 -or [string]$main.FinalOutputStageId -ne 'phi_integrity_audit') {
    throw 'Main pipeline context/final-output configuration did not validate.'
}
# Explicitly verify that the three downstream handoffs are present, without requiring
# the first DeepSeek stage to define a property it cannot use.
$requiredHandoffStages = @('ornith_independent_review','literary_output','phi_integrity_audit')
foreach ($stageId in $requiredHandoffStages) {
    $found = $false
    foreach ($stage in @($main.Stages)) {
        if ([string]$stage.Id -eq $stageId) {
            $found = $true
            if (-not (Test-ObjectProperty -Object $stage -Name 'HandoffTokenLimits') -or $null -eq $stage.HandoffTokenLimits) {
                throw ('Main pipeline downstream stage {0} is missing HandoffTokenLimits.' -f $stageId)
            }
        }
    }
    if (-not $found) { throw ('Main pipeline stage not found: {0}' -f $stageId) }
}

New-Item -ItemType Directory -Path $backupRoot -Force | Out-Null
$prefix = $workspaceRoot.TrimEnd('\') + '\'
foreach ($relative in $requiredFiles) {
    $source = Join-Path $payloadRoot $relative
    $destination = [System.IO.Path]::GetFullPath((Join-Path $workspaceRoot $relative))
    if (-not $destination.StartsWith($prefix,[System.StringComparison]::OrdinalIgnoreCase)) { throw ('Unsafe destination rejected: {0}' -f $relative) }
    $dir = Split-Path -Parent $destination
    if (-not (Test-Path -LiteralPath $dir -PathType Container)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    if (Test-Path -LiteralPath $destination -PathType Leaf) {
        $backup = Join-Path $backupRoot $relative
        $backupDir = Split-Path -Parent $backup
        if (-not (Test-Path -LiteralPath $backupDir -PathType Container)) { New-Item -ItemType Directory -Path $backupDir -Force | Out-Null }
        Copy-Item -LiteralPath $destination -Destination $backup -Force
    }
    Copy-Item -LiteralPath $source -Destination $destination -Force
    Write-Host ('Installed: {0}' -f $relative) -ForegroundColor Green
}
Write-Host ''
Write-Host 'Context and Handoff Manager v0.9.1 installed.' -ForegroundColor Green
Write-Host ('Backups: {0}' -f $backupRoot) -ForegroundColor DarkGray
Write-Host 'Only five allowlisted files were installed. Existing models, runtime profiles, RAG data and source documents were not changed.' -ForegroundColor Cyan
