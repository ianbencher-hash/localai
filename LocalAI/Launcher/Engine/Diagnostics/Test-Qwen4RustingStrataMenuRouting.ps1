[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$WorkspaceRoot
)

$ErrorActionPreference = 'Stop'
$script:AssertionCount = 0
$script:FixtureRoot = Join-Path $env:TEMP ('LocalAI-Qwen4-RustingStrata-Menu-' + [Guid]::NewGuid().ToString('N'))

function Assert-Qwen4Menu {
    param([bool]$Condition,[string]$Message)
    $script:AssertionCount++
    if (-not $Condition) { throw ('ASSERTION FAILED: ' + $Message) }
}

function Get-Qwen4MenuFunctionAst {
    param($Ast,[string]$Name)
    $functionMatches = @($Ast.FindAll({
        param($node)
        $node -is [System.Management.Automation.Language.FunctionDefinitionAst]
    }, $true) | Where-Object { $_.Name -ceq $Name })
    if ($functionMatches.Count -ne 1) { throw ('Expected exactly one function named ' + $Name + '; found ' + $functionMatches.Count) }
    return $functionMatches[0]
}

function Get-Qwen4MenuSha256 {
    param([string]$Path)
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256 -ErrorAction Stop).Hash.ToLowerInvariant()
}

function Get-Qwen4MenuFileSnapshot {
    param([string]$Path)
    $item = Get-Item -LiteralPath $Path -ErrorAction Stop
    return [pscustomobject]@{
        Path = [System.IO.Path]::GetFullPath($Path)
        Length = [Int64]$item.Length
        LastWriteTimeUtc = $item.LastWriteTimeUtc.ToString('o')
        Sha256 = (Get-Qwen4MenuSha256 -Path $Path)
    }
}

try {
    $sourceWorkspace = [System.IO.Path]::GetFullPath($WorkspaceRoot)
    $sourceRunnerPath = Join-Path $sourceWorkspace 'Launcher\Modules\Qwen35Inference\run.ps1'
    $sourceModuleManifestPath = Join-Path $sourceWorkspace 'Launcher\Modules\Qwen35Inference\module.json'
    $sourceAdapterPath = Join-Path $sourceWorkspace 'Launcher\Modules\Qwen35Inference\Qwen4RustingStrataLifecycle.ps1'
    $sourceCampaignPath = Join-Path $sourceWorkspace 'Config\Benchmarks\ExecutionCampaign\ExecutionCampaign_v0.5.json'
    $sourceRegistryPath = Join-Path $sourceWorkspace 'Config\InferenceRuntimes\Qwen35RuntimeRegistry.json'

    foreach ($requiredSource in @($sourceRunnerPath,$sourceModuleManifestPath,$sourceAdapterPath,$sourceCampaignPath,$sourceRegistryPath)) {
        if (-not (Test-Path -LiteralPath $requiredSource -PathType Leaf)) { throw ('Required Qwen4 routing source is missing: ' + $requiredSource) }
    }

    $runnerTokens = $null
    $runnerErrors = $null
    $runnerAst = [System.Management.Automation.Language.Parser]::ParseFile($sourceRunnerPath,[ref]$runnerTokens,[ref]$runnerErrors)
    if (@($runnerErrors).Count -gt 0) { throw ('Qwen inference runner parser errors: ' + (@($runnerErrors | ForEach-Object { $_.Message }) -join '; ')) }

    $moduleManifest = Get-Content -LiteralPath $sourceModuleManifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $requiredAdapterPath = 'Launcher\Modules\Qwen35Inference\Qwen4RustingStrataLifecycle.ps1'
    $requiredAdapterMatches = @($moduleManifest.RequiredPaths | Where-Object { [string]$_ -ceq $requiredAdapterPath })
    Assert-Qwen4Menu ($requiredAdapterMatches.Count -eq 1) 'module.json RequiredPaths must contain the existing Qwen4 RustingStrata lifecycle adapter exactly once'

    $runnerText = Get-Content -LiteralPath $sourceRunnerPath -Raw -Encoding UTF8
    Assert-Qwen4Menu ($runnerText.Contains('$qwen4LifecyclePath = Join-Path $ModuleRoot ''Qwen4RustingStrataLifecycle.ps1''')) 'runner does not resolve the Qwen4 lifecycle adapter from ModuleRoot'
    Assert-Qwen4Menu ($runnerText.Contains('. $qwen4LifecyclePath')) 'runner does not dot-source the Qwen4 lifecycle adapter'
    Assert-Qwen4Menu ($runnerText.Contains('$qwen4GatePath = Join-Path $stateRoot ''Qwen4RustingStrata189Gate.json''')) 'Qwen4 does not have an independent gate path'
    Assert-Qwen4Menu ($runnerText.Contains('$qwen4StatePath = Join-Path $stateRoot ''Qwen4RustingStrata189Server.json''')) 'Qwen4 does not have an independent server-state path'

    $switchCandidates = @($runnerAst.FindAll({
        param($node)
        $node -is [System.Management.Automation.Language.SwitchStatementAst]
    }, $true) | Where-Object { $_.Extent.Text.Contains("'22'") -and $_.Extent.Text.Contains("'25'") -and $_.Extent.Text.Contains("'0'") })
    if ($switchCandidates.Count -ne 1) { throw ('Expected exactly one main-menu switch with Qwen4 and PolyStrata routes; found ' + $switchCandidates.Count) }
    $menuSwitchScript = [scriptblock]::Create($switchCandidates[0].Extent.Text)

    $polySetupAst = Get-Qwen4MenuFunctionAst -Ast $runnerAst -Name 'Install-SwiftQwen4PolyStrata'
    $polyBenchmarkAst = Get-Qwen4MenuFunctionAst -Ast $runnerAst -Name 'Run-PolyStrataBenchmark'
    Assert-Qwen4Menu ($null -ne $polySetupAst -and $null -ne $polyBenchmarkAst) 'existing PolyStrata setup and comparison functions must remain present as separate functions'

    foreach ($functionName in @('Qualify-RustingStrata189Qwen36','Start-RustingStrata189Qwen36','Stop-RustingStrata189Qwen36')) {
        [void](Get-Qwen4MenuFunctionAst -Ast $runnerAst -Name $functionName)
    }
    Assert-Qwen4Menu ($runnerText.Contains("'18' { Qualify-RustingStrata189Qwen36;")) 'existing Qwen3.6 qualification menu mapping changed'
    Assert-Qwen4Menu ($runnerText.Contains("'19' { Start-RustingStrata189Qwen36;")) 'existing Qwen3.6 start menu mapping changed'
    Assert-Qwen4Menu ($runnerText.Contains("'20' { Stop-RustingStrata189Qwen36;")) 'existing Qwen3.6 stop menu mapping changed'
    Assert-Qwen4Menu ($runnerText.Contains('22. Qualify Swift Qwen4 + RustingStrata 1.8.9')) 'distinct visible Qwen4 technical qualification label is missing'
    Assert-Qwen4Menu ($runnerText.Contains('23. Recover/stop Swift Qwen4 + RustingStrata 1.8.9')) 'distinct visible Qwen4 recovery/stop label is missing'
    Assert-Qwen4Menu ($runnerText.Contains('24. Prepare PolyStrata v0.2.20-poly.16 Swift Qwen4 staged comparison')) 'PolyStrata setup is not visibly labelled as a separate staged comparison'
    Assert-Qwen4Menu ($runnerText.Contains('25. Run PolyStrata Swift Qwen4 staged comparison benchmark')) 'PolyStrata benchmark is not visibly labelled as a separate comparison route'

    $fixtureWorkspace = Join-Path $script:FixtureRoot 'LocalAI'
    $fixtureModuleRoot = Join-Path $fixtureWorkspace 'Launcher\Modules\Qwen35Inference'
    $fixtureStateRoot = Join-Path $fixtureWorkspace 'Launcher\State'
    $fixtureModelRoot = Join-Path $fixtureWorkspace 'Models\GGUF'
    $fixtureCampaignRoot = Join-Path $fixtureWorkspace 'Config\Benchmarks\ExecutionCampaign'
    $fixtureRegistryRoot = Join-Path $fixtureWorkspace 'Config\InferenceRuntimes'
    $fixtureRuntimeRoot = Join-Path $fixtureWorkspace 'Applications\Other\RustingStrata\v1.8.9'
    $fixturePleRoot = Join-Path $script:FixtureRoot 'SyntheticExternalPLE'

    foreach ($directory in @($fixtureModuleRoot,$fixtureStateRoot,$fixtureModelRoot,$fixtureCampaignRoot,$fixtureRegistryRoot,$fixtureRuntimeRoot,$fixturePleRoot)) {
        New-Item -ItemType Directory -Path $directory -Force | Out-Null
    }

    Copy-Item -LiteralPath $sourceAdapterPath -Destination (Join-Path $fixtureModuleRoot 'Qwen4RustingStrataLifecycle.ps1') -Force
    Copy-Item -LiteralPath $sourceModuleManifestPath -Destination (Join-Path $fixtureModuleRoot 'module.json') -Force
    $fixtureRequiredAdapter = Join-Path $fixtureWorkspace $requiredAdapterPath
    Assert-Qwen4Menu (Test-Path -LiteralPath $fixtureRequiredAdapter -PathType Leaf) 'the adapter referenced by module.json RequiredPaths was not staged in the synthetic workspace'

    $firstShardName = 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS-00001-of-00002.gguf'
    $secondShardName = 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS-00002-of-00002.gguf'
    $firstShardPath = Join-Path $fixtureModelRoot $firstShardName
    $secondShardPath = Join-Path $fixtureModelRoot $secondShardName
    $plePath = Join-Path $fixturePleRoot 'synthetic-qwen4-ple-placeholder.gguf_file'
    $runtimePath = Join-Path $fixtureRuntimeRoot 'rustingstrata.exe'

    [System.IO.File]::WriteAllBytes($firstShardPath,[System.Text.Encoding]::ASCII.GetBytes('synthetic Swift Qwen4 first-shard placeholder; not a model'))
    [System.IO.File]::WriteAllBytes($secondShardPath,[System.Text.Encoding]::ASCII.GetBytes('synthetic Swift Qwen4 second-shard placeholder; not a model'))
    [System.IO.File]::WriteAllBytes($plePath,[System.Text.Encoding]::ASCII.GetBytes('synthetic external Q8 PLE placeholder; not a PLE'))
    [System.IO.File]::WriteAllBytes($runtimePath,[System.Text.Encoding]::ASCII.GetBytes('synthetic RustingStrata executable placeholder; not executable'))
    $firstSnapshot = Get-Qwen4MenuFileSnapshot -Path $firstShardPath
    $secondSnapshot = Get-Qwen4MenuFileSnapshot -Path $secondShardPath
    $pleSnapshot = Get-Qwen4MenuFileSnapshot -Path $plePath
    $runtimeSnapshot = Get-Qwen4MenuFileSnapshot -Path $runtimePath

    $launcherConfig = [pscustomobject]@{ModelRoot='Models\GGUF'}
    $launcherConfigPath = Join-Path $fixtureWorkspace 'Config\Launcher.json'
    Set-Content -LiteralPath $launcherConfigPath -Value (ConvertTo-Json -InputObject $launcherConfig -Depth 5) -Encoding UTF8

    $campaign = Get-Content -LiteralPath $sourceCampaignPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $campaignModels = @($campaign.QwenModels | Where-Object { [string]$_.ModelId -ceq 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS' })
    Assert-Qwen4Menu ($campaignModels.Count -eq 1) 'source campaign must have exactly one Swift Qwen4 definition'
    $campaignModel = $campaignModels[0]
    $campaignModel.RuntimeId = 'RustingStrata-1.8.9-Vulkan'
    $campaignModel.FirstShardBytes = $firstSnapshot.Length
    $campaignModel.FirstShardSha256 = $firstSnapshot.Sha256
    $campaignModel.PlePath = $plePath
    $campaignModel.PleBytes = $pleSnapshot.Length
    $campaignModel.PleSha256 = $pleSnapshot.Sha256
    $campaignModel.RuntimeRelativePath = 'Applications\Other\RustingStrata\v1.8.9\rustingstrata.exe'
    $campaignModel.RuntimeSha256 = $runtimeSnapshot.Sha256
    $fixtureCampaignPath = Join-Path $fixtureCampaignRoot 'ExecutionCampaign_v0.5.json'
    Set-Content -LiteralPath $fixtureCampaignPath -Value (ConvertTo-Json -InputObject $campaign -Depth 50) -Encoding UTF8

    $registry = Get-Content -LiteralPath $sourceRegistryPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $registryModelMatches = @($registry.Models | Where-Object { [string]$_.ModelId -ceq 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS' })
    Assert-Qwen4Menu ($registryModelMatches.Count -eq 1) 'source runtime registry must have exactly one Swift Qwen4 definition'
    $registryModel = $registryModelMatches[0]
    $registryModel.ExpectedFirstShard = $firstShardName
    $registryModel.ExpectedSecondShardLink = $secondShardName
    $registryModel.KnownFirstShardSizeBytes = $firstSnapshot.Length
    $registryModel.KnownFirstShardSha256 = $firstSnapshot.Sha256
    $registryModel.PleSourcePath = $plePath
    $registryModel.PleSizeBytes = $pleSnapshot.Length
    $registryModel.PleSha256 = $pleSnapshot.Sha256
    $registryModel.InitialPilotProfile.PlePath = $plePath
    $runtimeMatches = @($registryModel.RuntimeCandidates | Where-Object { [string]$_.RuntimeId -ceq 'RustingStrata-1.8.9-Vulkan' })
    Assert-Qwen4Menu ($runtimeMatches.Count -eq 1) 'source runtime registry must have exactly one preferred RustingStrata 1.8.9 candidate'
    $runtimeCandidate = $runtimeMatches[0]
    $runtimeCandidate.ExpectedSha256 = $runtimeSnapshot.Sha256
    $runtimeArgumentList = @($runtimeCandidate.ModelArguments | ForEach-Object { [string]$_ })
    $pleArgumentIndex = [Array]::IndexOf($runtimeArgumentList,'--ple')
    if ($pleArgumentIndex -lt 0 -or ($pleArgumentIndex + 1) -ge $runtimeArgumentList.Count) { throw 'Synthetic preferred runtime candidate has no --ple argument pair.' }
    $runtimeArgumentList[$pleArgumentIndex + 1] = $plePath
    $runtimeCandidate.ModelArguments = $runtimeArgumentList
    Set-Content -LiteralPath (Join-Path $fixtureRegistryRoot 'Qwen35RuntimeRegistry.json') -Value (ConvertTo-Json -InputObject $registry -Depth 50) -Encoding UTF8

    $fixtureAdapterManifest = Get-Content -LiteralPath (Join-Path $fixtureModuleRoot 'module.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    Assert-Qwen4Menu (@($fixtureAdapterManifest.RequiredPaths | Where-Object { [string]$_ -ceq $requiredAdapterPath }).Count -eq 1) 'synthetic workspace does not preserve the RequiredPaths adapter locator'

    $adapterTokens = $null
    $adapterErrors = $null
    $adapterAst = [System.Management.Automation.Language.Parser]::ParseFile($fixtureRequiredAdapter,[ref]$adapterTokens,[ref]$adapterErrors)
    if (@($adapterErrors).Count -gt 0) { throw ('Qwen4 lifecycle adapter parser errors: ' + (@($adapterErrors | ForEach-Object { $_.Message }) -join '; ')) }
    . $fixtureRequiredAdapter

    $WorkspaceRoot = $fixtureWorkspace
    $ModuleRoot = $fixtureModuleRoot
    $script:WorkspaceRoot = $fixtureWorkspace
    $script:ModuleRoot = $fixtureModuleRoot
    $registry = Get-Content -LiteralPath (Join-Path $fixtureRegistryRoot 'Qwen35RuntimeRegistry.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    $script:registry = $registry
    $script:runRoot = Join-Path $fixtureWorkspace 'Logs\Benchmarks\InferenceRuntimes'
    $script:qwen4GatePath = Join-Path $fixtureStateRoot 'Qwen4RustingStrata189Gate.json'
    $script:qwen4StatePath = Join-Path $fixtureStateRoot 'Qwen4RustingStrata189Server.json'
    $script:qwen4RunRoot = Join-Path $script:runRoot 'Qwen4RustingStrata189'

    foreach ($functionName in @('Get-Qwen4Inputs','Test-Qwen4Gate','Test-Qwen4OwnedProcess','Start-Qwen4Server','Stop-Qwen4Server','Invoke-Qwen4TechnicalQualification')) {
        Assert-Qwen4Menu ((Get-Command $functionName -CommandType Function -ErrorAction SilentlyContinue) -ne $null) ('Required Qwen4 lifecycle function was not loaded from RequiredPaths: ' + $functionName)
    }

    $campaignModel = Get-Content -LiteralPath $fixtureCampaignPath -Raw -Encoding UTF8 | ConvertFrom-Json | ForEach-Object { $_.QwenModels | Where-Object { [string]$_.ModelId -ceq 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS' } } | Select-Object -First 1
    $resolvedInputs = Get-Qwen4Inputs -WorkspaceRoot $fixtureWorkspace -ModelDefinition $campaignModel
    Assert-Qwen4Menu ([string]$campaignModel.RuntimeId -ceq 'RustingStrata-1.8.9-Vulkan') 'campaign model does not identify the preferred RustingStrata 1.8.9 runtime'
    Assert-Qwen4Menu ([string]$campaignModel.QualifiedStatus -ceq 'UnqualifiedOnTarget') 'campaign definition must continue to mark Qwen4 unqualified on target'
    Assert-Qwen4Menu ($runnerText.Contains('target qualification remains UnqualifiedOnTarget')) 'Qwen4 runtime status display does not retain its unqualified-on-target warning'
    Assert-Qwen4Menu ([string]$campaignModel.ModelId -ceq 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS') 'campaign model identity is not the Swift Qwen4 model'
    $resolvedFirstPath = [System.IO.Path]::GetFullPath([string]$resolvedInputs.FirstShard)
    $resolvedSecondPath = [System.IO.Path]::GetFullPath([string]$resolvedInputs.SecondShard)
    $expectedFirstPath = [System.IO.Path]::GetFullPath($firstShardPath)
    $expectedSecondPath = [System.IO.Path]::GetFullPath($secondShardPath)
    $firstPathMatches = [string]::Equals($resolvedFirstPath,$expectedFirstPath,[System.StringComparison]::OrdinalIgnoreCase)
    $secondPathMatches = [string]::Equals($resolvedSecondPath,$expectedSecondPath,[System.StringComparison]::OrdinalIgnoreCase)
    Assert-Qwen4Menu $firstPathMatches ('Qwen4 adapter first-shard path mismatch. Expected=' + $expectedFirstPath + '; actual=' + $resolvedFirstPath)
    Assert-Qwen4Menu $secondPathMatches ('Qwen4 adapter second-shard path mismatch. Expected=' + $expectedSecondPath + '; actual=' + $resolvedSecondPath)
    $resolvedPlePath = [System.IO.Path]::GetFullPath([string]$resolvedInputs.PlePath)
    $resolvedRuntimePath = [System.IO.Path]::GetFullPath([string]$resolvedInputs.RuntimePath)
    Assert-Qwen4Menu ([string]::Equals($resolvedPlePath,[System.IO.Path]::GetFullPath($plePath),[System.StringComparison]::OrdinalIgnoreCase)) 'Qwen4 adapter did not resolve the synthetic fixture-local PLE path'
    Assert-Qwen4Menu ([string]::Equals($resolvedRuntimePath,[System.IO.Path]::GetFullPath($runtimePath),[System.StringComparison]::OrdinalIgnoreCase)) 'Qwen4 adapter did not resolve the synthetic fixture-local runtime path'
    $fixtureRootFull = [System.IO.Path]::GetFullPath($script:FixtureRoot).TrimEnd([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar)
    $plePathInsideFixture = $resolvedPlePath.StartsWith($fixtureRootFull + [System.IO.Path]::DirectorySeparatorChar,[System.StringComparison]::OrdinalIgnoreCase)
    Assert-Qwen4Menu $plePathInsideFixture ('Qwen4 synthetic adapter resolved a PLE outside its disposable fixture: ' + $resolvedPlePath)
    Assert-Qwen4Menu ($resolvedInputs.PlePath -notmatch '^[Ee]:\\RAG\\') 'Qwen4 synthetic adapter referenced the real E:\RAG PLE'

    $script:syntheticRunning = $false
    $script:syntheticPid = 4242
    $script:syntheticStartTimeUtc = [DateTime]::UtcNow.AddMinutes(-3)
    $script:syntheticProcess = $null
    $script:syntheticCommandLine = ''
    $script:syntheticStartProcessCalls = 0
    $script:syntheticStopProcessCalls = 0
    $script:syntheticRestRequests = New-Object System.Collections.ArrayList
    $script:syntheticChatCalls = 0

    function Get-NetTCPConnection {
        [CmdletBinding()]
        param([int]$LocalPort,[string]$State)
        if ($script:syntheticRunning -and $LocalPort -eq 8081) {
            return [pscustomobject]@{LocalPort=$LocalPort;State='Listen';OwningProcess=[int]$script:syntheticPid}
        }
        return @()
    }
    function Get-Process {
        [CmdletBinding()]
        param([int]$Id)
        if ($PSBoundParameters.ContainsKey('Id')) {
            if ($script:syntheticRunning -and $Id -eq $script:syntheticPid) { return $script:syntheticProcess }
            return $null
        }
        return @()
    }
    function Get-CimInstance {
        [CmdletBinding()]
        param([Parameter(Position=0)][string]$ClassName,[string]$Filter)
        if ($ClassName -ceq 'Win32_OperatingSystem') {
            return [pscustomobject]@{TotalVisibleMemorySize=16777216;FreePhysicalMemory=8388608}
        }
        if ($ClassName -ceq 'Win32_PageFileUsage') {
            return [pscustomobject]@{Name='C:\pagefile.sys';CurrentUsage=512;AllocatedBaseSize=16384;PeakUsage=1024}
        }
        if ($ClassName -ceq 'Win32_Process' -and $script:syntheticRunning) {
            return [pscustomobject]@{ExecutablePath=$runtimePath;CommandLine=$script:syntheticCommandLine}
        }
        return $null
    }
    function Start-Process {
        [CmdletBinding()]
        param(
            [string]$FilePath,
            [string]$ArgumentList,
            [string]$WorkingDirectory,
            [switch]$PassThru,
            [string]$RedirectStandardOutput,
            [string]$RedirectStandardError
        )
        $script:syntheticStartProcessCalls++
        $script:syntheticCommandLine = [string]$ArgumentList
        $script:syntheticRunning = $true
        $script:syntheticProcess = [pscustomobject]@{
            Id=[int]$script:syntheticPid
            StartTime=$script:syntheticStartTimeUtc
            HasExited=$false
            ExitCode=0
            ProcessName='rustingstrata'
            PriorityClass='Normal'
        }
        $script:syntheticProcess | Add-Member -MemberType ScriptMethod -Name Refresh -Value {} -Force
        return $script:syntheticProcess
    }
    function Stop-Process {
        [CmdletBinding()]
        param([int]$Id,[switch]$Force)
        $script:syntheticStopProcessCalls++
        if ($Id -ne $script:syntheticPid) { throw ('Unexpected synthetic Stop-Process PID: ' + $Id) }
        $script:syntheticRunning = $false
    }
    function Wait-Process {
        [CmdletBinding()]
        param([int]$Id,[int]$Timeout)
        return
    }
    function Start-Sleep {
        [CmdletBinding()]
        param([int]$Seconds,[int]$Milliseconds)
        return
    }
    function Invoke-RestMethod {
        [CmdletBinding()]
        param([string]$Uri,[string]$Method,[string]$ContentType,[string]$Body,[int]$TimeoutSec)
        [void]$script:syntheticRestRequests.Add([string]$Uri)
        if ([string]$Uri -like '*/health') { return [pscustomobject]@{status='ok'} }
        if ([string]$Uri -like '*/v1/models') { return [pscustomobject]@{data=@([pscustomobject]@{id='Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS'})} }
        if ([string]$Uri -like '*/props') { return [pscustomobject]@{default_generation_settings=[pscustomobject]@{n_ctx=4096};total_slots=1} }
        if ([string]$Uri -like '*/api/unload') { return [pscustomobject]@{success=$true;unloaded=$true;waiting=0} }
        if ([string]$Uri -like '*/v1/chat/completions') {
            $script:syntheticChatCalls++
            throw 'Synthetic test must never invoke a Qwen4 completion/smoke request.'
        }
        throw ('Unexpected synthetic HTTP route: ' + $Uri)
    }

    $beforeFiles = @(
        (Get-Qwen4MenuFileSnapshot -Path $firstShardPath),
        (Get-Qwen4MenuFileSnapshot -Path $secondShardPath),
        (Get-Qwen4MenuFileSnapshot -Path $plePath),
        (Get-Qwen4MenuFileSnapshot -Path $runtimePath)
    )
    $gateRecord = [pscustomobject]@{
        SchemaVersion=1
        Status='FingerprintPassed'
        ModelId=[string]$campaignModel.ModelId
        RuntimeId=[string]$campaignModel.RuntimeId
        FirstShard=$beforeFiles[0]
        SecondShard=$beforeFiles[1]
        Ple=$beforeFiles[2]
        Runtime=$beforeFiles[3]
    }
    Write-Qwen4Json -Record $gateRecord -Path $script:qwen4GatePath

    $startedState = Start-Qwen4Server -WorkspaceRoot $fixtureWorkspace -GatePath $script:qwen4GatePath -StatePath $script:qwen4StatePath -RunRoot $script:qwen4RunRoot -ContextTokens 4096 -AllowFingerprintGate
    Assert-Qwen4Menu ($script:syntheticStartProcessCalls -eq 1) 'synthetic Qwen4 lifecycle start did not call the stubbed Start-Process adapter exactly once'
    Assert-Qwen4Menu ([string]$startedState.Status -ceq 'Ready') 'synthetic Qwen4 lifecycle did not reach the Ready state'
    Assert-Qwen4Menu ([string]$startedState.ModelId -ceq 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS') 'synthetic Qwen4 state has the wrong model identity'
    Assert-Qwen4Menu ([string]$startedState.RuntimeId -ceq 'RustingStrata-1.8.9-Vulkan') 'synthetic Qwen4 state has the wrong runtime identity'
    Assert-Qwen4Menu ([int]$startedState.ContextTokens -eq 4096) 'Qwen4 context is not pinned to 4096'
    Assert-Qwen4Menu ([int]$startedState.ApiContextTokens -eq 4096) 'Qwen4 state did not persist the API-confirmed 4096 context'
    Assert-Qwen4Menu ([int]$startedState.ApiTotalSlots -eq 1) 'Qwen4 state did not persist the API-confirmed single slot'
    Assert-Qwen4Menu ([string]$script:syntheticCommandLine -match '--gpu.*--backend vulkan.*--ctx 4096.*--kv q8.*--threads 4.*--parallel 1.*--ple.*--ple-rows disk') 'synthetic Qwen4 start did not retain the GPU/Vulkan/4096/Q8/four-thread/one-slot/disk-PLE arguments in the adapter command line'
    $pleArgumentMatch = [regex]::Match([string]$script:syntheticCommandLine,'--ple\s+(?:"(?<quoted>[^"]+)"|(?<plain>\S+))\s+--ple-rows')
    Assert-Qwen4Menu $pleArgumentMatch.Success ('synthetic Qwen4 start did not include a parseable --ple argument: ' + [string]$script:syntheticCommandLine)
    $capturedPlePath = if ($pleArgumentMatch.Groups['quoted'].Success) { $pleArgumentMatch.Groups['quoted'].Value } else { $pleArgumentMatch.Groups['plain'].Value }
    $expectedPlePath = [System.IO.Path]::GetFullPath($plePath)
    $capturedPlePath = [System.IO.Path]::GetFullPath($capturedPlePath)
    if (-not [string]::Equals($capturedPlePath,$expectedPlePath,[System.StringComparison]::OrdinalIgnoreCase)) {
        Write-Host ('Captured synthetic PLE path: ' + $capturedPlePath) -ForegroundColor Yellow
        Write-Host ('Expected synthetic PLE path: ' + $expectedPlePath) -ForegroundColor Yellow
    }
    Assert-Qwen4Menu ([string]::Equals($capturedPlePath,$expectedPlePath,[System.StringComparison]::OrdinalIgnoreCase)) 'synthetic Qwen4 start did not use the fixture-local PLE placeholder'
    $modelArgumentMatch = [regex]::Match([string]$script:syntheticCommandLine,'--model\s+(?:"(?<quoted>[^"]+)"|(?<plain>\S+))\s+--gpu')
    Assert-Qwen4Menu $modelArgumentMatch.Success ('synthetic Qwen4 start did not include a parseable --model argument: ' + [string]$script:syntheticCommandLine)
    $capturedModelPath = if ($modelArgumentMatch.Groups['quoted'].Success) { $modelArgumentMatch.Groups['quoted'].Value } else { $modelArgumentMatch.Groups['plain'].Value }
    $expectedModelPath = [System.IO.Path]::GetFullPath($firstShardPath)
    $capturedModelPath = [System.IO.Path]::GetFullPath($capturedModelPath)
    if (-not [string]::Equals($capturedModelPath,$expectedModelPath,[System.StringComparison]::OrdinalIgnoreCase)) {
        Write-Host ('Captured synthetic model path: ' + $capturedModelPath) -ForegroundColor Yellow
        Write-Host ('Expected synthetic model path: ' + $expectedModelPath) -ForegroundColor Yellow
    }
    Assert-Qwen4Menu ([string]::Equals($capturedModelPath,$expectedModelPath,[System.StringComparison]::OrdinalIgnoreCase)) 'synthetic Qwen4 start did not use the fixture-local Swift Qwen4 first shard'
    Assert-Qwen4Menu ($script:syntheticChatCalls -eq 0) 'synthetic Qwen4 lifecycle start unexpectedly ran inference'

    $stopResult = Stop-Qwen4Server -StatePath $script:qwen4StatePath
    Assert-Qwen4Menu ([string]$stopResult.Status -ceq 'Stopped') 'synthetic Qwen4 exact-owner stop did not complete'
    Assert-Qwen4Menu ($script:syntheticStopProcessCalls -eq 1) 'synthetic Qwen4 stop did not stop the exact synthetic PID once'
    $stoppedState = Get-Content -LiteralPath $script:qwen4StatePath -Raw -Encoding UTF8 | ConvertFrom-Json
    Assert-Qwen4Menu ([string]$stoppedState.StopPhase -ceq 'Completed' -and [string]$stoppedState.UnloadStatus -ceq 'Confirmed') 'synthetic Qwen4 stop did not persist explicit API unload acknowledgement and Completed state'
    Assert-Qwen4Menu ($script:syntheticRestRequests -contains 'http://127.0.0.1:8081/api/unload') 'synthetic Qwen4 stop did not use the Qwen4 API unload route'
    Assert-Qwen4Menu ($script:syntheticChatCalls -eq 0) 'synthetic Qwen4 start/stop invoked a chat completion route'

    $afterFiles = @(
        (Get-Qwen4MenuFileSnapshot -Path $firstShardPath),
        (Get-Qwen4MenuFileSnapshot -Path $secondShardPath),
        (Get-Qwen4MenuFileSnapshot -Path $plePath),
        (Get-Qwen4MenuFileSnapshot -Path $runtimePath)
    )
    for ($i=0; $i -lt $beforeFiles.Count; $i++) {
        Assert-Qwen4Menu ($beforeFiles[$i].Length -eq $afterFiles[$i].Length -and $beforeFiles[$i].Sha256 -ceq $afterFiles[$i].Sha256 -and $beforeFiles[$i].LastWriteTimeUtc -ceq $afterFiles[$i].LastWriteTimeUtc) ('synthetic Qwen4 lifecycle modified a placeholder model/PLE/runtime file: ' + $beforeFiles[$i].Path)
    }

    $badIdentityState = $startedState | ConvertTo-Json -Depth 40 | ConvertFrom-Json
    $badIdentityState.ProcessStartTimeUtc = $script:syntheticStartTimeUtc.AddSeconds(-30).ToString('o')
    $badIdentityState.Status = 'Running'
    $badIdentityState.StopPhase = 'NotStarted'
    $badIdentityPath = Join-Path $fixtureStateRoot 'Qwen4RustingStrata189-PidStartMismatch.json'
    Set-Content -LiteralPath $badIdentityPath -Value (ConvertTo-Json -InputObject $badIdentityState -Depth 40) -Encoding UTF8
    $script:syntheticRunning = $true
    $script:syntheticStopProcessCalls = 0
    $restCountBeforeMismatch = $script:syntheticRestRequests.Count
    $identityFailure = $null
    try { Stop-Qwen4Server -StatePath $badIdentityPath } catch { $identityFailure = $_.Exception }
    Assert-Qwen4Menu ($null -ne $identityFailure -and $identityFailure.Message -like '*PID start time changed*') 'Qwen4 stop did not reject a synthetic PID start-time mismatch'
    Assert-Qwen4Menu ($script:syntheticStopProcessCalls -eq 0) 'Qwen4 stop attempted to terminate a PID whose start-time identity did not match'
    Assert-Qwen4Menu ($script:syntheticRestRequests.Count -eq $restCountBeforeMismatch) 'Qwen4 stop sent an unload request after ownership verification failed'
    Assert-Qwen4Menu ((Test-Path -LiteralPath $badIdentityPath -PathType Leaf)) 'Qwen4 ownership refusal deleted the recovery state'
    $badIdentityRetained = Get-Content -LiteralPath $badIdentityPath -Raw -Encoding UTF8 | ConvertFrom-Json
    Assert-Qwen4Menu ([string]$badIdentityRetained.Status -ceq 'OwnershipUnverified' -and [string]$badIdentityRetained.StopPhase -ceq 'Blocked') 'Qwen4 ownership refusal did not persist a blocked recovery state'
    $script:syntheticRunning = $false

    # Extract only the Qwen4/Qwen3.6/PolyStrata menu functions. The actual Qwen4
    # qualification function is deliberately replaced by a stub before menu selection.
    $registry = Get-Content -LiteralPath (Join-Path $fixtureRegistryRoot 'Qwen35RuntimeRegistry.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    $script:registry = $registry
    foreach ($functionName in @('Get-RegistryModel','Get-RustingStrata189Qwen4ModelDefinition','Qualify-RustingStrata189Qwen4','Stop-RustingStrata189Qwen4')) {
        $functionAst = Get-Qwen4MenuFunctionAst -Ast $runnerAst -Name $functionName
        . ([scriptblock]::Create($functionAst.Extent.Text))
    }

    $script:menuDispatch = New-Object System.Collections.ArrayList
    $script:qualificationCalls = 0
    $script:qualificationArguments = $null
    $script:menuStopCalls = 0
    $script:menuStopPath = ''
    function Confirm-BenchmarkEnvironment { return $true }
    function Invoke-Qwen4TechnicalQualification {
        param([string]$WorkspaceRoot,$ModelDefinition,[string]$GatePath,[string]$StatePath,[string]$RunRoot)
        $script:qualificationCalls++
        $script:qualificationArguments = [pscustomobject]@{WorkspaceRoot=$WorkspaceRoot;ModelDefinition=$ModelDefinition;GatePath=$GatePath;StatePath=$StatePath;RunRoot=$RunRoot}
        [void]$script:menuDispatch.Add('Qwen4TechnicalQualificationAdapter')
    }
    function Stop-Qwen4Server {
        param([string]$StatePath)
        $script:menuStopCalls++
        $script:menuStopPath = $StatePath
        [void]$script:menuDispatch.Add('Qwen4StopAdapter')
        return [pscustomobject]@{Status='SyntheticStopDispatched';Message='Synthetic menu dispatch only.'}
    }
    function Qualify-RustingStrata189Qwen36 { [void]$script:menuDispatch.Add('Qwen36Qualification') }
    function Start-RustingStrata189Qwen36 { [void]$script:menuDispatch.Add('Qwen36Start') }
    function Stop-RustingStrata189Qwen36 { [void]$script:menuDispatch.Add('Qwen36Stop') }
    function Install-SwiftQwen4PolyStrata { [void]$script:menuDispatch.Add('PolyStrataSetup') }
    function Run-PolyStrataBenchmark { [void]$script:menuDispatch.Add('PolyStrataBenchmark') }
    function Read-Host { param([string]$Prompt); return '' }

    function Invoke-Qwen4TestMenuChoice {
        param([string]$Value)
        $choice = $Value
        . $script:menuSwitchScript
    }
    $script:menuSwitchScript = $menuSwitchScript

    $script:menuDispatch.Clear()
    Invoke-Qwen4TestMenuChoice -Value '22'
    Assert-Qwen4Menu ($script:menuDispatch.Count -eq 1 -and $script:menuDispatch[0] -ceq 'Qwen4TechnicalQualificationAdapter') 'menu option 22 did not dispatch exclusively to the Qwen4 technical qualification adapter'
    Assert-Qwen4Menu ($script:qualificationCalls -eq 1) 'Qwen4 technical qualification route was not invoked exactly once through the stub'
    Assert-Qwen4Menu ([string]$script:qualificationArguments.ModelDefinition.ModelId -ceq 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS') 'Qwen4 qualification route supplied the wrong model definition'
    Assert-Qwen4Menu ([string]$script:qualificationArguments.ModelDefinition.RuntimeId -ceq 'RustingStrata-1.8.9-Vulkan') 'Qwen4 qualification route did not use the preferred RustingStrata 1.8.9 runtime identity'
    Assert-Qwen4Menu ($script:qualificationArguments.StatePath -ceq $script:qwen4StatePath) 'Qwen4 qualification route used the wrong independent lifecycle state path'

    $script:menuDispatch.Clear()
    Invoke-Qwen4TestMenuChoice -Value '23'
    Assert-Qwen4Menu ($script:menuDispatch.Count -eq 1 -and $script:menuDispatch[0] -ceq 'Qwen4StopAdapter') 'menu option 23 did not dispatch exclusively to the Qwen4 recovery/stop adapter'
    Assert-Qwen4Menu ($script:menuStopCalls -eq 1 -and $script:menuStopPath -ceq $script:qwen4StatePath) 'Qwen4 recovery/stop route supplied the wrong independent state path'

    $script:menuDispatch.Clear()
    Invoke-Qwen4TestMenuChoice -Value '24'
    Assert-Qwen4Menu ($script:menuDispatch.Count -eq 1 -and $script:menuDispatch[0] -ceq 'PolyStrataSetup') 'menu option 24 did not remain on the distinct PolyStrata staged-comparison setup path'
    $script:menuDispatch.Clear()
    Invoke-Qwen4TestMenuChoice -Value '25'
    Assert-Qwen4Menu ($script:menuDispatch.Count -eq 1 -and $script:menuDispatch[0] -ceq 'PolyStrataBenchmark') 'menu option 25 did not remain on the distinct PolyStrata comparison benchmark path'

    foreach ($route in @(
        @{Choice='18';Expected='Qwen36Qualification'},
        @{Choice='19';Expected='Qwen36Start'},
        @{Choice='20';Expected='Qwen36Stop'}
    )) {
        $script:menuDispatch.Clear()
        Invoke-Qwen4TestMenuChoice -Value $route.Choice
        Assert-Qwen4Menu ($script:menuDispatch.Count -eq 1 -and $script:menuDispatch[0] -ceq $route.Expected) ('Existing Qwen3.6 menu choice ' + $route.Choice + ' no longer dispatches to ' + $route.Expected)
    }

    Assert-Qwen4Menu ($script:syntheticStartProcessCalls -eq 1) 'Qwen4 menu selection started more than the single synthetic lifecycle process'
    Assert-Qwen4Menu ($script:syntheticChatCalls -eq 0) 'Qwen4 menu-selection regression invoked model inference'
    Write-Host ('QWEN4 RUSTINGSTRATA MENU/LIFECYCLE SYNTHETIC ASSERTION COUNT: ' + $script:AssertionCount) -ForegroundColor Green
} finally {
    $script:syntheticRunning = $false
    if (Test-Path -LiteralPath $script:FixtureRoot -PathType Container) {
        Remove-Item -LiteralPath $script:FixtureRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}
