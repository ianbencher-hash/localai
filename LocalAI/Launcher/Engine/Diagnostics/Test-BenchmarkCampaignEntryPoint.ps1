[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$WorkspaceRoot
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

if ($PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSVersion.Minor -ne 1) {
    throw ('This regression must run under Windows PowerShell 5.1; found {0}.' -f $PSVersionTable.PSVersion)
}

$WorkspaceRoot = [System.IO.Path]::GetFullPath($WorkspaceRoot)
$wrapperPath = Join-Path $WorkspaceRoot 'Launcher\Modules\BenchmarkCampaigns\run.ps1'
$runnerPath = Join-Path $WorkspaceRoot 'Launcher\Modules\PipelineRunner\run.ps1'
$enginePath = Join-Path $WorkspaceRoot 'Launcher\Engine\PipelineEngine.ps1'
$selectionPath = Join-Path $WorkspaceRoot 'Launcher\Engine\SelectedModelConfiguration.ps1'
$thermalPath = Join-Path $WorkspaceRoot 'Launcher\Engine\Compute\ThermalPacing.ps1'

foreach ($requiredPath in @($wrapperPath,$runnerPath,$enginePath,$selectionPath,$thermalPath)) {
    if (-not (Test-Path -LiteralPath $requiredPath -PathType Leaf)) {
        throw ('Required campaign regression source is missing: {0}' -f $requiredPath)
    }
}

# Parse the exact production sources before constructing the disposable test copy.
$tokens = $null
$parseErrors = $null
[void][System.Management.Automation.Language.Parser]::ParseFile($wrapperPath,[ref]$tokens,[ref]$parseErrors)
if (@($parseErrors).Count -gt 0) {
    throw ('BenchmarkCampaigns wrapper did not parse: ' + (@($parseErrors | ForEach-Object { $_.Message }) -join '; '))
}

$tokens = $null
$parseErrors = $null
$runnerAst = [System.Management.Automation.Language.Parser]::ParseFile($runnerPath,[ref]$tokens,[ref]$parseErrors)
if (@($parseErrors).Count -gt 0) {
    throw ('PipelineRunner did not parse: ' + (@($parseErrors | ForEach-Object { $_.Message }) -join '; '))
}

if ($null -eq $runnerAst.ParamBlock) {
    throw 'PipelineRunner has no script parameter block.'
}
$campaignOnlyParameters = @(
    $runnerAst.ParamBlock.Parameters | Where-Object {
        $_.Name.VariablePath.UserPath -ieq 'CampaignOnly'
    }
)
if ($campaignOnlyParameters.Count -ne 1) {
    throw ('Expected exactly one PipelineRunner CampaignOnly parameter; found {0}.' -f $campaignOnlyParameters.Count)
}
if ($campaignOnlyParameters[0].StaticType.FullName -ne 'System.Management.Automation.SwitchParameter') {
    throw ('PipelineRunner CampaignOnly must remain a [switch]; found {0}.' -f $campaignOnlyParameters[0].StaticType.FullName)
}
$oldParameter = @(
    $runnerAst.ParamBlock.Parameters | Where-Object {
        $_.Name.VariablePath.UserPath -ieq 'OpenBenchmarkCampaign'
    }
)
if ($oldParameter.Count -ne 0) {
    throw 'PipelineRunner unexpectedly declares the obsolete OpenBenchmarkCampaign parameter.'
}

# Replace only the campaign function body in a temporary copy. The real wrapper,
# runner parameter block and CampaignOnly dispatch remain sourced from production.
# The stub proves dispatch was reached but cannot prepare a campaign, touch a queue,
# start a runtime or execute a benchmark.
$campaignFunctionAsts = @(
    $runnerAst.FindAll({
        param($node)
        $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
        $node.Name -eq 'Invoke-PipelineBenchmarkCampaign'
    },$true)
)
if ($campaignFunctionAsts.Count -ne 1) {
    throw ('Expected exactly one Invoke-PipelineBenchmarkCampaign function; found {0}.' -f $campaignFunctionAsts.Count)
}

$runnerText = [System.IO.File]::ReadAllText($runnerPath,[System.Text.Encoding]::UTF8)
$campaignFunctionAst = $campaignFunctionAsts[0]
$startOffset = [int]$campaignFunctionAst.Extent.StartOffset
$endOffset = [int]$campaignFunctionAst.Extent.EndOffset
if ($startOffset -lt 0 -or $endOffset -le $startOffset -or $endOffset -gt $runnerText.Length) {
    throw 'PipelineRunner campaign function AST offsets were invalid; refusing to create the test fixture.'
}

$campaignStub = @'
function Invoke-PipelineBenchmarkCampaign {
    $markerPath = [Environment]::GetEnvironmentVariable('LOCALAI_CAMPAIGN_TEST_MARKER')
    if ([string]::IsNullOrWhiteSpace($markerPath)) {
        throw 'Campaign dispatch test marker path was not supplied.'
    }
    [System.IO.File]::WriteAllText($markerPath,'CampaignOnlyDispatchReached')
}
'@
$instrumentedRunner = $runnerText.Substring(0,$startOffset) +
    $campaignStub +
    $runnerText.Substring($endOffset)

$tokens = $null
$parseErrors = $null
[void][System.Management.Automation.Language.Parser]::ParseInput($instrumentedRunner,[ref]$tokens,[ref]$parseErrors)
if (@($parseErrors).Count -gt 0) {
    throw ('Instrumented PipelineRunner fixture did not parse: ' + (@($parseErrors | ForEach-Object { $_.Message }) -join '; '))
}

$testRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('LocalAI-CampaignDispatch-' + [Guid]::NewGuid().ToString('N'))
$testPipelineModuleRoot = Join-Path $testRoot 'Launcher\Modules\PipelineRunner'
$testCampaignModuleRoot = Join-Path $testRoot 'Launcher\Modules\BenchmarkCampaigns'
$testEngineRoot = Join-Path $testRoot 'Launcher\Engine'
$testComputeRoot = Join-Path $testEngineRoot 'Compute'
$testConfigRoot = Join-Path $testRoot 'Config'
$testProfileRoot = Join-Path $testConfigRoot 'GenerationProfiles\KoboldCpp'
$testPipelineRoot = Join-Path $testConfigRoot 'Pipelines'
$testLogsRoot = Join-Path $testRoot 'Logs\Pipelines'
$markerPath = Join-Path $testRoot 'campaign-dispatch.marker'
$markerVariable = 'LOCALAI_CAMPAIGN_TEST_MARKER'
$previousMarker = [Environment]::GetEnvironmentVariable($markerVariable,'Process')
$readHostFunction = Get-Item -LiteralPath 'Function:\Read-Host' -ErrorAction SilentlyContinue

try {
    if ($null -ne $readHostFunction) {
        throw 'A Read-Host function already exists in the test scope; refusing to replace it.'
    }

    foreach ($directory in @($testPipelineModuleRoot,$testCampaignModuleRoot,$testComputeRoot,$testProfileRoot,$testPipelineRoot,$testLogsRoot)) {
        New-Item -ItemType Directory -Path $directory -Force | Out-Null
    }
    Copy-Item -LiteralPath $enginePath -Destination (Join-Path $testEngineRoot 'PipelineEngine.ps1')
    Copy-Item -LiteralPath $selectionPath -Destination (Join-Path $testEngineRoot 'SelectedModelConfiguration.ps1')
    Copy-Item -LiteralPath $thermalPath -Destination (Join-Path $testComputeRoot 'ThermalPacing.ps1')
    Copy-Item -LiteralPath $wrapperPath -Destination (Join-Path $testCampaignModuleRoot 'run.ps1')

    $testRunnerPath = Join-Path $testPipelineModuleRoot 'run.ps1'
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($testRunnerPath,$instrumentedRunner,$utf8NoBom)
    [System.IO.File]::WriteAllText((Join-Path $testConfigRoot 'Launcher.json'),'{"KoboldCppHost":"127.0.0.1","KoboldCppPort":5001,"KoboldCppApiKey":""}',$utf8NoBom)

    [Environment]::SetEnvironmentVariable($markerVariable,$markerPath,'Process')
    Set-Item -Path 'Function:\Read-Host' -Value {
        param([string]$Prompt)
        throw ('Unexpected interactive PipelineRunner path reached: {0}' -f $Prompt)
    }

    # This is the real BenchmarkCampaigns wrapper invoking the real PipelineRunner
    # parameter binder and real CampaignOnly dispatch in a disposable workspace.
    & (Join-Path $testCampaignModuleRoot 'run.ps1') -WorkspaceRoot $testRoot -ModuleRoot $testCampaignModuleRoot

    if (-not (Test-Path -LiteralPath $markerPath -PathType Leaf)) {
        throw 'Campaign-only dispatch marker was not created. The wrapper did not reach Invoke-PipelineBenchmarkCampaign.'
    }
    $marker = [System.IO.File]::ReadAllText($markerPath)
    if ($marker -cne 'CampaignOnlyDispatchReached') {
        throw ('Unexpected campaign dispatch marker contents: {0}' -f $marker)
    }

    if (Test-Path -LiteralPath (Join-Path $testRoot 'Launcher\State')) {
        throw 'Campaign state was created; the campaign stub should have stopped before campaign preparation.'
    }
    Write-Host 'PASS: actual BenchmarkCampaigns wrapper bound CampaignOnly and reached campaign dispatch under Windows PowerShell 5.1; campaign work was stubbed.' -ForegroundColor Green
}
finally {
    Remove-Item -LiteralPath 'Function:\Read-Host' -ErrorAction SilentlyContinue
    [Environment]::SetEnvironmentVariable($markerVariable,$previousMarker,'Process')
    if (Test-Path -LiteralPath $testRoot -PathType Container) {
        Remove-Item -LiteralPath $testRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}
