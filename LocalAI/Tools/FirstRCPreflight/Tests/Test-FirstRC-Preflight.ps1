[CmdletBinding()]
param()

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$script:AssertionCount = 0

function Assert-True {
    param([bool]$Condition,[string]$Message)
    $script:AssertionCount++
    if (-not $Condition) { throw ('ASSERTION FAILED: ' + $Message) }
}

$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$collector = Join-Path (Split-Path -Parent $here) 'FirstRC_OfflinePreflight.ps1'
$bat = Join-Path (Split-Path -Parent $here) 'FirstRC_OfflinePreflight.bat'
$manifestFile = Join-Path (Split-Path -Parent $here) 'FirstRC_OfflineArtifactManifest.json'

$tokens = $null
$parseErrors = $null
[void][System.Management.Automation.Language.Parser]::ParseFile($collector,[ref]$tokens,[ref]$parseErrors)
Assert-True ($parseErrors.Count -eq 0) ('Collector parser errors: ' + (($parseErrors | ForEach-Object Message) -join '; '))
Assert-True ($PSVersionTable.PSVersion.Major -eq 5 -and $PSVersionTable.PSVersion.Minor -eq 1 -and $PSVersionTable.PSEdition -eq 'Desktop') ('Expected Windows PowerShell 5.1 Desktop; received ' + $PSVersionTable.PSVersion + ' / ' + $PSVersionTable.PSEdition)
$frameworkInfo = Get-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\NET Framework Setup\NDP\v4\Full' -ErrorAction Stop
Assert-True ([int]$frameworkInfo.Release -ge 528040) ('Expected .NET Framework 4.8 or later; received release ' + $frameworkInfo.Release)
$shippedManifest = Get-Content -LiteralPath $manifestFile -Raw -Encoding UTF8 | ConvertFrom-Json
Assert-True ([string]$shippedManifest.ManifestId -eq 'LOCALAI_FIRST_RC_OFFLINE_PREFLIGHT') 'Shipped manifest identity must match the collector contract.'
$schemaPath = Join-Path (Split-Path -Parent $collector) 'FirstRC_OfflineInventory_Report_Schema.json'
$knownDependenciesPath = Join-Path (Split-Path -Parent $collector) 'KNOWN_UNVERIFIED_DEPENDENCIES.txt'
Assert-True (Test-Path -LiteralPath $schemaPath -PathType Leaf) 'Report JSON schema must be present with the kit.'
Assert-True (Test-Path -LiteralPath $knownDependenciesPath -PathType Leaf) 'Known unverified dependency report must be present with the kit.'
$schema = Get-Content -LiteralPath $schemaPath -Raw -Encoding UTF8 | ConvertFrom-Json
Assert-True ([string]$schema.title -eq 'LocalAI First-RC Offline Preflight Report') 'Report schema title must match the collector output.'
Assert-True ((Get-Content -LiteralPath $knownDependenciesPath -Raw -Encoding UTF8).Contains('UNVERIFIED means no current target evidence')) 'Dependency report must distinguish unverified from missing.'
Assert-True (@($shippedManifest.Items | Where-Object { $_.Id -eq 'qwen36-external-projector-or-ple' -and $_.Applicable -eq $false }).Count -eq 1) 'Qwen3.6 text-model sidecar must remain explicitly not applicable.'

$testRoot = Join-Path $env:TEMP ('FirstRC-Preflight-Test-' + [Guid]::NewGuid().ToString('N'))
$workspace = Join-Path $testRoot 'workspace'
$reports = Join-Path $testRoot 'reports'
New-Item -ItemType Directory -Path $workspace -Force | Out-Null
New-Item -ItemType Directory -Path $reports -Force | Out-Null
$goodPath = Join-Path $workspace 'Fixture\good.bin'
$mismatchPath = Join-Path $workspace 'Fixture\mismatch.bin'
New-Item -ItemType Directory -Path (Split-Path -Parent $goodPath) -Force | Out-Null
[System.IO.File]::WriteAllText($goodPath,'first-rc-preflight-fixture')
[System.IO.File]::WriteAllText($mismatchPath,'different-fixture')

$goodHash = (Get-FileHash -LiteralPath $goodPath -Algorithm SHA256).Hash.ToLowerInvariant()
$customManifest = Join-Path $testRoot 'test-manifest.json'
$manifest = [pscustomobject]@{
    ManifestId='LOCALAI_FIRST_RC_OFFLINE_PREFLIGHT'
    SchemaVersion=1
    Items=@(
        [pscustomobject]@{Id='good';Path='Fixture/good.bin';Required=$true;ExpectedSha256=$goodHash;Purpose='Known positive test fixture.'},
        [pscustomobject]@{Id='mismatch';Path='Fixture/mismatch.bin';Required=$true;ExpectedSha256=('0'*64);Purpose='Known negative hash fixture.'},
        [pscustomobject]@{Id='missing';Path='Fixture/missing.bin';Required=$true;ExpectedSha256=$goodHash;Purpose='Known missing required fixture.'},
        [pscustomobject]@{Id='optional-missing';Path='Fixture/optional.bin';Required=$false;ExpectedSha256='';Purpose='Known optional missing fixture.'},
        [pscustomobject]@{Id='not-applicable';Path='';Required=$false;Applicable=$false;ExpectedSha256='';Purpose='Known scope exclusion fixture.'}
    )
}
$manifest | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $customManifest -Encoding UTF8

. $collector
$goodDigest = Get-ReadOnlySha256 -Path $goodPath -Label 'test-good'
Assert-True ($goodDigest.Sha256 -eq $goodHash) 'Read-only streaming SHA-256 must match Get-FileHash.'
Assert-True ($goodDigest.Bytes -eq (Get-Item $goodPath).Length) 'Hasher byte count must match file size.'

$badRelativeRejected = $false
try { [void](Resolve-ContainedWorkspacePath -Root $workspace -RelativePath '..\outside.bin') }
catch { $badRelativeRejected = $true }
Assert-True $badRelativeRejected 'Path traversal must be rejected.'

$workspaceBefore = @(
    Get-ChildItem -LiteralPath $workspace -File -Recurse |
        ForEach-Object {
            [pscustomobject]@{
                Path=$_.FullName.Substring($workspace.Length)
                Length=$_.Length
                Hash=(Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash
            }
        }
)
$result = Invoke-FirstRcPreflight -WorkspaceRoot $workspace -ReportRoot $reports -ManifestPath $customManifest -SkipHardwareSnapshot -SkipDynamicDiscovery
Assert-True (Test-Path -LiteralPath $result.JsonPath -PathType Leaf) 'JSON report must be created in the separate report root.'
Assert-True (Test-Path -LiteralPath $result.TextPath -PathType Leaf) 'Text report must be created in the separate report root.'
Assert-True (Test-Path -LiteralPath $result.LogPath -PathType Leaf) 'Log must be created in the separate report root.'
Assert-True ($result.ArtifactAssessment -eq 'Blocked') 'Required mismatch/missing fixtures must block artifact assessment.'
Assert-True ($result.OverallFirstRcReadiness -eq 'Blocked') 'Overall readiness must preserve the blocked result.'
Assert-True ($result.Report.NoChangeGuarantee.WorkspaceFilesCreatedOrChanged -eq $false) 'Report must state that workspace files were not changed.'
Assert-True ($result.Report.NoChangeGuarantee.NetworkRequestsMade -eq $false) 'Report must state that no network request was made.'
Assert-True ($result.Report.NoChangeGuarantee.RuntimeApisProbed -eq $false) 'Report must state that no runtime API was probed.'
Assert-True ($result.Report.LocalAiProcessesAndListeners.ProcessCommandLinesCollected -eq $false) 'Process command lines must not be collected.'

$byId = @{}
foreach ($artifact in $result.Report.Artifacts) { $byId[[string]$artifact.Id] = $artifact }
Assert-True ($byId.good.Status -eq 'Verified') 'Known hash fixture must be verified.'
Assert-True ($byId.mismatch.Status -eq 'Mismatch') 'Known wrong hash fixture must be marked mismatch.'
Assert-True ($byId.missing.Status -eq 'Missing') 'Missing required fixture must be marked missing.'
Assert-True ($byId.'optional-missing'.Status -eq 'Missing') 'Optional absent fixture must remain explicitly missing.'
Assert-True ($byId.'not-applicable'.Status -eq 'Not applicable') 'Explicit scope exclusion must be reported as not applicable.'

$workspaceAfter = @(
    Get-ChildItem -LiteralPath $workspace -File -Recurse |
        ForEach-Object {
            [pscustomobject]@{
                Path=$_.FullName.Substring($workspace.Length)
                Length=$_.Length
                Hash=(Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash
            }
        }
)
Assert-True ($workspaceBefore.Count -eq $workspaceAfter.Count) 'Collector must not create or delete any file in the workspace.'
for ($i=0; $i -lt $workspaceBefore.Count; $i++) {
    Assert-True ($workspaceBefore[$i].Path -eq $workspaceAfter[$i].Path) 'Workspace path list must remain unchanged.'
    Assert-True ($workspaceBefore[$i].Hash -eq $workspaceAfter[$i].Hash) 'Workspace file bytes must remain unchanged.'
}

$collectorText = Get-Content -LiteralPath $collector -Raw
foreach ($forbidden in @('Invoke-WebRequest','Invoke-RestMethod','System.Net.Http','Start-Process','Stop-Process','New-Service','Set-NetFirewall','Set-NetIPsec','Set-ItemProperty','Remove-Item')) {
    Assert-True (-not $collectorText.Contains($forbidden)) ('Forbidden operation token found in collector: ' + $forbidden)
}
$collectorText = Get-Content -LiteralPath $collector -Raw
Assert-True (-not $collectorText.Contains('Active candidate: state PID')) 'State PID plus executable path must not be overstated as exact process-instance proof.'
Assert-True ($collectorText.Contains('exact process-instance continuity remains Unverified')) 'Process-instance uncertainty must be explicitly reported.'
Assert-True (-not $collectorText.Contains('[System.Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture')) 'Collector architecture reporting must not depend on a newer runtime API.'
Assert-True ($collectorText.Contains('Unverified; state/profile parsing failed.')) 'Malformed launcher state/profile must still yield a complete diagnostic report.'
$batText = Get-Content -LiteralPath $bat -Raw
Assert-True ($batText.Contains('-NoProfile')) 'BAT launcher must use NoProfile.'
Assert-True ($batText.Contains('-ExecutionPolicy Bypass')) 'BAT launcher must use the documented process-scoped execution-policy bypass.'
Assert-True ($batText.Contains('pause')) 'BAT launcher must pause so the window does not vanish.'

Write-Host 'FIRST-RC PREFLIGHT TESTS PASS' -ForegroundColor Green
Write-Host ('TEST_RUNTIME: Windows PowerShell {0}; .NET Framework release {1}' -f $PSVersionTable.PSVersion,$frameworkInfo.Release)
Write-Host ('ASSERTION_COUNT: ' + $script:AssertionCount)
Write-Host 'Assertions cover parser/runtime version, shipped manifest, streaming hash, path containment, pinned match, mismatch, missing, not-applicable, report outputs, no-workspace-change, no-network/no-runtime API, no-process-commandline and launcher contract.'
Write-Host ('Temporary fixture root: {0}' -f $testRoot)
Remove-Item -LiteralPath $testRoot -Recurse -Force
