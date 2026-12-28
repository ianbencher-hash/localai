[CmdletBinding()]
param(
    [string]$WorkspaceRoot = '',
    [string]$ReportRoot = '',
    [string]$ManifestPath = '',
    [switch]$SkipHardwareSnapshot,
    [switch]$SkipDynamicDiscovery,
    [switch]$SkipLargeFileHash
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$script:FirstRcLogPath = ''
$script:FirstRcDefaultManifestPath = Join-Path $PSScriptRoot 'FirstRC_OfflineArtifactManifest.json'

function Write-PreflightLog {
    param([Parameter(Mandatory=$true)][string]$Message)
    $line = '{0}  {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message
    if (-not [string]::IsNullOrWhiteSpace([string]$script:FirstRcLogPath)) {
        Add-Content -LiteralPath $script:FirstRcLogPath -Value $line -Encoding UTF8
    }
    Write-Host $Message
}

function Resolve-ContainedWorkspacePath {
    param(
        [Parameter(Mandatory=$true)][string]$Root,
        [Parameter(Mandatory=$true)][string]$RelativePath
    )
    $relative = $RelativePath.Replace('/','\')
    if ([string]::IsNullOrWhiteSpace($relative) -or [System.IO.Path]::IsPathRooted($relative) -or $relative -match '^[A-Za-z]:' -or $relative -match '(^|\\)\.\.(\\|$)') {
        throw ('Refused non-relative or traversing artifact path: ' + $RelativePath)
    }
    $full = [System.IO.Path]::GetFullPath((Join-Path $Root $relative))
    $prefix = $Root.TrimEnd('\') + '\'
    if (-not $full.StartsWith($prefix,[System.StringComparison]::OrdinalIgnoreCase)) {
        throw ('Refused artifact path outside workspace: ' + $RelativePath)
    }
    return $full
}

function Get-RelativeWorkspacePath {
    param([string]$Root,[string]$FullPath)
    $full = [System.IO.Path]::GetFullPath($FullPath)
    $prefix = $Root.TrimEnd('\') + '\'
    if (-not $full.StartsWith($prefix,[System.StringComparison]::OrdinalIgnoreCase)) {
        return ('OUTSIDE_WORKSPACE\' + [System.IO.Path]::GetFileName($full))
    }
    return $full.Substring($prefix.Length)
}

function Get-ReadOnlySha256 {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [string]$Label = 'file'
    )
    $initial = Get-Item -LiteralPath $Path -ErrorAction Stop
    if ($initial.PSIsContainer -or $initial.Length -le 0) {
        throw ('Refusing to hash an empty file or directory: ' + $Label)
    }

    $expectedLength = [Int64]$initial.Length
    $bufferSize = 1048576
    $buffer = New-Object byte[] $bufferSize
    $stream = $null
    $sha = $null
    $processed = [Int64]0
    $lastUi = [Int64]0
    $watch = [System.Diagnostics.Stopwatch]::StartNew()

    try {
        $stream = [System.IO.FileStream]::new(
            $Path,
            [System.IO.FileMode]::Open,
            [System.IO.FileAccess]::Read,
            [System.IO.FileShare]::Read,
            $bufferSize,
            [System.IO.FileOptions]::SequentialScan
        )
        $sha = [System.Security.Cryptography.SHA256]::Create()

        while (($read = $stream.Read($buffer,0,$buffer.Length)) -gt 0) {
            [void]$sha.TransformBlock($buffer,0,$read,$buffer,0)
            $processed += $read
            if (($processed - $lastUi) -ge 268435456 -or $processed -eq $expectedLength) {
                $elapsed = [Math]::Max(0.001,$watch.Elapsed.TotalSeconds)
                $percent = [int][Math]::Floor(($processed * 100.0) / $expectedLength)
                $rate = ($processed / 1MB) / $elapsed
                $status = ('{0}% | {1:N2}/{2:N2} GiB | {3:N1} MiB/s | elapsed {4}' -f $percent,($processed/1GB),($expectedLength/1GB),$rate,$watch.Elapsed.ToString('hh\:mm\:ss'))
                Write-Progress -Activity ('Read-only SHA-256: ' + $Label) -Status $status -PercentComplete ([Math]::Min(99,[Math]::Max(0,$percent)))
                Write-Host ('  {0}' -f $status)
                if (-not [string]::IsNullOrWhiteSpace([string]$script:FirstRcLogPath)) { Add-Content -LiteralPath $script:FirstRcLogPath -Value ('{0}  {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'),$status) -Encoding UTF8 }
                $lastUi = $processed
            }
        }

        $empty = New-Object byte[] 0
        [void]$sha.TransformFinalBlock($empty,0,0)
        $final = Get-Item -LiteralPath $Path -ErrorAction Stop
        if ($processed -ne $expectedLength -or [Int64]$final.Length -ne $expectedLength -or $final.LastWriteTimeUtc -ne $initial.LastWriteTimeUtc) {
            throw ('File length or write-time changed during read-only hashing: ' + $Label)
        }

        return [pscustomobject]@{
            Sha256 = [BitConverter]::ToString($sha.Hash).Replace('-','').ToLowerInvariant()
            Bytes = [Int64]$processed
            ElapsedSeconds = [Math]::Round($watch.Elapsed.TotalSeconds,3)
        }
    }
    finally {
        $watch.Stop()
        Write-Progress -Activity ('Read-only SHA-256: ' + $Label) -Completed
        if ($null -ne $stream) { $stream.Dispose() }
        if ($null -ne $sha) { $sha.Dispose() }
        $buffer = $null
    }
}

function Get-ArtifactObservation {
    param(
        [Parameter(Mandatory=$true)][string]$Root,
        [Parameter(Mandatory=$true)]$Item,
        [switch]$SkipLargeFileHash
    )
    $relative = [string]$Item.Path
    $required = [bool]$Item.Required
    $applicable = $true
    if ($null -ne $Item.PSObject.Properties['Applicable']) { $applicable = [bool]$Item.Applicable }
    $expected = ''
    if ($null -ne $Item.PSObject.Properties['ExpectedSha256']) { $expected = ([string]$Item.ExpectedSha256).ToLowerInvariant() }
    $largeFile = $false
    if ($null -ne $Item.PSObject.Properties['LargeFile']) { $largeFile = [bool]$Item.LargeFile }
    $record = [ordered]@{
        Id = [string]$Item.Id
        Path = $relative
        Required = $required
        Status = 'Unverified'
        Bytes = $null
        Sha256 = ''
        ExpectedSha256 = $expected
        Verification = 'ObservedOnly'
        Purpose = [string]$Item.Purpose
        Reason = ''
    }

    if (-not $applicable) {
        $record.Status = 'Not applicable'
        $record.Verification = 'ScopeDecision'
        $record.Reason = 'The pinned first-RC Qwen3.6 text-model route declares no separate external projector or PLE dependency.'
        return [pscustomobject]$record
    }

    try {
        $full = Resolve-ContainedWorkspacePath -Root $Root -RelativePath $relative
    }
    catch {
        $record.Status = 'Mismatch'
        $record.Verification = 'RefusedPath'
        $record.Reason = $_.Exception.Message
        return [pscustomobject]$record
    }

    if (-not (Test-Path -LiteralPath $full -PathType Leaf)) {
        $record.Status = 'Missing'
        $record.Reason = 'Exact allowlisted file path was not present.'
        return [pscustomobject]$record
    }

    try {
        $info = Get-Item -LiteralPath $full -ErrorAction Stop
        $record.Bytes = [Int64]$info.Length
        if ($largeFile -and $SkipLargeFileHash) {
            $record.Status = 'Unverified'
            $record.Verification = 'HashDeferredByTestOnlySwitch'
            $record.Reason = 'Large-file hashing was skipped by an explicit test-only option.'
            return [pscustomobject]$record
        }

        $digest = Get-ReadOnlySha256 -Path $full -Label $relative
        $record.Bytes = [Int64]$digest.Bytes
        $record.Sha256 = [string]$digest.Sha256
        if (-not [string]::IsNullOrWhiteSpace($expected)) {
            $record.Verification = 'PinnedSha256'
            if ($record.Sha256 -eq $expected) {
                $record.Status = 'Verified'
                $record.Reason = 'SHA-256 matches the pinned identity.'
            } else {
                $record.Status = 'Mismatch'
                $record.Reason = 'SHA-256 does not match the pinned identity.'
            }
        } else {
            $record.Status = 'Unverified'
            $record.Verification = 'ObservedSha256Only'
            $record.Reason = 'File exists and its SHA-256 was recorded, but no accepted expected hash is pinned.'
        }
    }
    catch {
        $record.Status = 'Unverified'
        $record.Verification = 'ReadOrHashFailure'
        $record.Reason = $_.Exception.Message
    }

    return [pscustomobject]$record
}

function Get-FileVersionSummary {
    param([string]$Path)
    try {
        $version = [System.Diagnostics.FileVersionInfo]::GetVersionInfo($Path)
        return [pscustomobject]@{
            FileVersion = [string]$version.FileVersion
            ProductVersion = [string]$version.ProductVersion
            ProductName = [string]$version.ProductName
            CompanyName = [string]$version.CompanyName
        }
    }
    catch {
        return [pscustomobject]@{ FileVersion=''; ProductVersion=''; ProductName=''; CompanyName='' }
    }
}

function Get-ProfileFacts {
    param([Parameter(Mandatory=$true)]$Profile)
    $allowed = @(
        'ModelFile','VisionProjectorFile','Backend','ContextSize','GpuLayers',
        'Port','Host','Threads','Template','ChatTemplate','PromptTemplate',
        'Preset','PresetId','DefaultPreset','Tokenizer','TokenizerPath'
    )
    $facts = [ordered]@{}
    foreach ($name in $allowed) {
        if ($null -ne $Profile.PSObject.Properties[$name]) {
            $facts[$name] = $Profile.$name
        }
    }
    return [pscustomobject]$facts
}

function Protect-ProcessPath {
    param([string]$Path,[string]$Root)
    if ([string]::IsNullOrWhiteSpace($Path)) { return '' }
    $full = [System.IO.Path]::GetFullPath($Path)
    $rootPrefix = $Root.TrimEnd('\') + '\'
    if ($full.StartsWith($rootPrefix,[System.StringComparison]::OrdinalIgnoreCase)) {
        return $full.Substring($rootPrefix.Length)
    }
    $systemRoot = [string]$env:SystemRoot
    if (-not [string]::IsNullOrWhiteSpace($systemRoot) -and $full.StartsWith($systemRoot.TrimEnd('\') + '\',[System.StringComparison]::OrdinalIgnoreCase)) {
        return '%SystemRoot%' + $full.Substring($systemRoot.TrimEnd('\').Length)
    }
    $userRoot = [string]$env:USERPROFILE
    if (-not [string]::IsNullOrWhiteSpace($userRoot) -and $full.StartsWith($userRoot.TrimEnd('\') + '\',[System.StringComparison]::OrdinalIgnoreCase)) {
        return '%USERPROFILE%' + $full.Substring($userRoot.TrimEnd('\').Length)
    }
    return ('OUTSIDE_WORKSPACE\' + [System.IO.Path]::GetFileName($full))
}

function Get-ProcessOwnerSid {
    param($Process)
    try {
        $owner = Invoke-CimMethod -InputObject $Process -MethodName GetOwnerSid -ErrorAction Stop
        if ($owner.ReturnValue -eq 0 -and -not [string]::IsNullOrWhiteSpace([string]$owner.Sid)) {
            return [string]$owner.Sid
        }
    }
    catch { }
    return 'Unverified'
}

function Get-LocalAiProcessSnapshot {
    param(
        [Parameter(Mandatory=$true)][string]$Root,
        [int[]]$ExpectedPorts,
        [string]$KoboldExecutableRelativePath
    )
    $listeners = @()
    $processRecords = @()
    $pidSet = New-Object 'System.Collections.Generic.HashSet[int]'
    $portStatus = 'Verified'

    if (-not (Get-Command Get-NetTCPConnection -ErrorAction SilentlyContinue)) {
        $portStatus = 'Unverified'
    } else {
        foreach ($port in @($ExpectedPorts | Select-Object -Unique)) {
            try {
                $connections = @(Get-NetTCPConnection -State Listen -LocalPort $port -ErrorAction Stop)
                foreach ($connection in $connections) {
                    [void]$pidSet.Add([int]$connection.OwningProcess)
                    $listeners += [pscustomobject]@{
                        LocalAddress = [string]$connection.LocalAddress
                        LocalPort = [int]$connection.LocalPort
                        ProcessId = [int]$connection.OwningProcess
                        Status = 'Listener observed; no connection or API request was made.'
                    }
                }
            }
            catch {
                $portStatus = 'Unverified'
            }
        }
    }

    $koboldFullPath = ''
    try {
        $koboldFullPath = Resolve-ContainedWorkspacePath -Root $Root -RelativePath $KoboldExecutableRelativePath
    } catch { }

    try {
        $known = @(Get-CimInstance -ClassName Win32_Process -Property ProcessId,ParentProcessId,SessionId,Name,ExecutablePath,CreationDate -ErrorAction Stop)
        foreach ($process in $known) {
            $nameMatch = [string]$process.Name -imatch '^(koboldcpp-nocuda|koboldcpp|rustingstrata|llama-server)\.exe$'
            $pathMatch = $false
            if ($koboldFullPath -and $process.ExecutablePath) {
                try {
                    $pathMatch = [string]::Equals([System.IO.Path]::GetFullPath([string]$process.ExecutablePath),$koboldFullPath,[System.StringComparison]::OrdinalIgnoreCase)
                } catch { }
            }
            if ($nameMatch -or $pathMatch -or $pidSet.Contains([int]$process.ProcessId)) {
                $creation = ''
                try { $creation = ([datetime]$process.CreationDate).ToUniversalTime().ToString('o') } catch { }
                $processRecords += [pscustomobject]@{
                    ProcessId = [int]$process.ProcessId
                    ParentProcessId = [int]$process.ParentProcessId
                    SessionId = [int]$process.SessionId
                    CreationTimeUtc = $creation
                    ImageName = [string]$process.Name
                    ExecutablePath = Protect-ProcessPath -Path ([string]$process.ExecutablePath) -Root $Root
                    OwnerSid = Get-ProcessOwnerSid -Process $process
                    MatchedKnownRuntimeName = [bool]$nameMatch
                    MatchedConfiguredKoboldExecutable = [bool]$pathMatch
                    IsExpectedPortOwner = [bool]$pidSet.Contains([int]$process.ProcessId)
                    CommandLineCollected = $false
                }
            }
        }
    }
    catch {
        $processRecords += [pscustomobject]@{
            ProcessId=$null;ParentProcessId=$null;SessionId=$null;CreationTimeUtc=''
            ImageName='';ExecutablePath='';OwnerSid='Unverified'
            MatchedKnownRuntimeName=$false;MatchedConfiguredKoboldExecutable=$false
            IsExpectedPortOwner=$false;CommandLineCollected=$false
            CollectionError='Win32_Process metadata query failed.'
        }
    }

    return [pscustomobject]@{
        ExpectedPorts = @($ExpectedPorts | Select-Object -Unique)
        ListenerQueryStatus = $portStatus
        Listeners = @($listeners)
        Processes = @($processRecords)
        ProcessCommandLinesCollected = $false
        RuntimeApisProbed = $false
    }
}

function Get-HardwareSnapshot {
    param([Parameter(Mandatory=$true)][string]$Root)
    $os = $null
    $cpu = @()
    $gpus = @()
    $ram = $null
    $storage = @()
    $dotNetRelease = $null
    $vulkan = @()
    $telemetry = [ordered]@{
        CpuMemoryDiskCounters = 'Unverified'
        GpuEngineCounterSets = @()
        GpuTelemetryProvider = 'No vendor telemetry client started; availability is reported from registered Windows counter sets only.'
    }

    try {
        $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop |
            Select-Object -First 1 Caption,Version,BuildNumber,OSArchitecture,TotalVisibleMemorySize,FreePhysicalMemory
    } catch { }

    try {
        $cpu = @(Get-CimInstance -ClassName Win32_Processor -ErrorAction Stop |
            Select-Object Name,NumberOfCores,NumberOfLogicalProcessors,MaxClockSpeed)
    } catch { }

    try {
        $gpus = @(Get-CimInstance -ClassName Win32_VideoController -ErrorAction Stop |
            Select-Object Name,DriverVersion,VideoProcessor,PNPDeviceID)
    } catch { }

    if ($os) {
        $ram = [pscustomobject]@{
            TotalBytes = [Int64]([Int64]$os.TotalVisibleMemorySize * 1024)
            FreeBytes = [Int64]([Int64]$os.FreePhysicalMemory * 1024)
        }
    }

    try {
        $storage = @(Get-CimInstance -ClassName Win32_LogicalDisk -Filter "DeviceID='C:' OR DeviceID='E:'" -ErrorAction Stop |
            Select-Object DeviceID,DriveType,FileSystem,Size,FreeSpace)
    } catch { }

    try {
        $dotNet = Get-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\NET Framework Setup\NDP\v4\Full' -ErrorAction Stop
        if ($dotNet.PSObject.Properties.Name -contains 'Release') { $dotNetRelease = [int]$dotNet.Release }
    } catch { }

    foreach ($registryPath in @(
        'HKLM:\SOFTWARE\Khronos\Vulkan\Drivers',
        'HKLM:\SOFTWARE\WOW6432Node\Khronos\Vulkan\Drivers'
    )) {
        try {
            $properties = Get-ItemProperty -Path $registryPath -ErrorAction Stop
            foreach ($property in $properties.PSObject.Properties) {
                if ($property.Name -notmatch '^PS') {
                    $vulkan += [pscustomobject]@{
                        Registry = $registryPath
                        ManifestPath = Protect-ProcessPath -Path ([string]$property.Name) -Root $Root
                        Enabled = [bool]([int]$property.Value -eq 0)
                    }
                }
            }
        } catch { }
    }

    try {
        $counterSets = @(Get-Counter -ListSet '*GPU*' -ErrorAction Stop |
            Select-Object -ExpandProperty CounterSetName -Unique)
        $telemetry.GpuEngineCounterSets = @($counterSets)
    } catch {
        $telemetry.GpuEngineCounterSets = @()
    }

    if (Get-Command Get-Counter -ErrorAction SilentlyContinue) {
        $telemetry.CpuMemoryDiskCounters = 'Get-Counter is available; counter names only were queried, no samples collected.'
    }

    return [pscustomobject]@{
        OperatingSystem = $os
        PowerShellVersion = $PSVersionTable.PSVersion.ToString()
        PowerShellEdition = [string]$PSVersionTable.PSEdition
        DotNetFrameworkRelease = $dotNetRelease
        ProcessArchitecture = [string]$env:PROCESSOR_ARCHITECTURE
        Cpu = @($cpu)
        PhysicalMemory = $ram
        Gpus = @($gpus)
        VulkanDriverRegistry = @($vulkan)
        StorageSummary = @($storage)
        TelemetryAvailability = [pscustomobject]$telemetry
        TemperatureSensorsRead = $false
        LiveCpuGpuSamplesCollected = $false
        RuntimeApisProbed = $false
    }
}

function Invoke-FirstRcPreflight {
    [CmdletBinding()]
    param(
        [string]$WorkspaceRoot = '',
        [string]$ReportRoot = '',
        [string]$ManifestPath = '',
        [switch]$SkipHardwareSnapshot,
        [switch]$SkipDynamicDiscovery,
        [switch]$SkipLargeFileHash
    )

    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    if ([string]::IsNullOrWhiteSpace($WorkspaceRoot)) {
        $WorkspaceRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..'))
    } else {
        $WorkspaceRoot = [System.IO.Path]::GetFullPath($WorkspaceRoot)
    }

    if ([string]::IsNullOrWhiteSpace($ReportRoot)) {
        if (-not [string]::IsNullOrWhiteSpace([string]$env:LOCALAPPDATA)) {
            $ReportRoot = Join-Path $env:LOCALAPPDATA 'LocalAI\FirstRC-Preflight-Reports'
        } else {
            $ReportRoot = Join-Path $env:TEMP 'LocalAI-FirstRC-Preflight-Reports'
        }
    }
    $ReportRoot = [System.IO.Path]::GetFullPath($ReportRoot)
    $rootPrefix = $WorkspaceRoot.TrimEnd('\') + '\'
    if ([string]::Equals($ReportRoot,$WorkspaceRoot,[System.StringComparison]::OrdinalIgnoreCase) -or $ReportRoot.StartsWith($rootPrefix,[System.StringComparison]::OrdinalIgnoreCase)) {
        throw 'Report output must be outside the LocalAI workspace. No report directory was created.'
    }

    if ([string]::IsNullOrWhiteSpace($ManifestPath)) { $ManifestPath = $script:FirstRcDefaultManifestPath }
    if (-not (Test-Path -LiteralPath $ManifestPath -PathType Leaf)) {
        throw ('Offline artifact manifest is missing: ' + $ManifestPath)
    }

    if (-not (Test-Path -LiteralPath $WorkspaceRoot -PathType Container)) {
        throw ('Workspace root does not exist: ' + $WorkspaceRoot)
    }

    if (-not (Test-Path -LiteralPath $ReportRoot -PathType Container)) {
        New-Item -ItemType Directory -Path $ReportRoot -Force | Out-Null
    }

    $reportId = 'FirstRC_Preflight_{0}' -f (Get-Date -Format 'yyyyMMdd_HHmmss_fff')
    $script:FirstRcLogPath = Join-Path $ReportRoot ($reportId + '.log')
    $jsonPath = Join-Path $ReportRoot ($reportId + '.json')
    $textPath = Join-Path $ReportRoot ($reportId + '.txt')
    Write-PreflightLog 'FIRST-RC READ-ONLY INVENTORY / OFFLINE PREFLIGHT'
    Write-PreflightLog ('Workspace root: {0}' -f $WorkspaceRoot)
    Write-PreflightLog 'No runtime/API health request, model load, inference, service, process control, firewall, ACL, power, download or repair action will be performed.'

    $manifest = Get-Content -LiteralPath $ManifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
    if ([int]$manifest.SchemaVersion -ne 1 -or [string]$manifest.ManifestId -ne 'LOCALAI_FIRST_RC_OFFLINE_PREFLIGHT') {
        throw 'Offline artifact manifest identity or schema version is not supported.'
    }

    $artifacts = @()
    $i = 0
    foreach ($item in @($manifest.Items)) {
        $i++
        Write-PreflightLog ('[{0}/{1}] Inspecting allowlisted file: {2}' -f $i,@($manifest.Items).Count,[string]$item.Path)
        $observation = Get-ArtifactObservation -Root $WorkspaceRoot -Item $item -SkipLargeFileHash:$SkipLargeFileHash
        $artifacts += $observation
    }

    $launcherConfigSummary = [pscustomobject]@{ Status='Unverified'; ModelRoot='Models\GGUF'; KoboldCppExecutable='Applications\KoboldCpp\koboldcpp-nocuda.exe'; KoboldCppPort=5001; OpenWebUIPort=8080 }
    $registrySummary = [pscustomobject]@{ Status='Unverified'; QwenModelId=''; QwenModelFile=''; QwenModelSha256=''; RustingStrata189Path=''; RustingStrata189Sha256=''; ContextTokens=$null; PresetId='' }
    $baselineSummary = [pscustomobject]@{
        Status='Unverified'
        Source='No active or historical baseline was assumed.'
        ModelFile=''
        ModelBytes=$null
        ModelSha256=''
        ProcessId=$null
        StateStartedAt=''
        ObservedProcessCreationTimeUtc=''
        ProcessMatch='Unverified'
        ProfilePath=''
        ProfileSha256=''
        ProfileFacts=$null
        TemplateIdentity='Not separately verified; GGUF embedded metadata is not parsed.'
        PresetIdentity='Not separately verified.'
        VisionProjector=$null
    }
    $dynamicPortList = @(5001,8081,8080)

    if (-not $SkipDynamicDiscovery) {
        $launcherPath = Join-Path $WorkspaceRoot 'Config\Launcher.json'
        if (Test-Path -LiteralPath $launcherPath -PathType Leaf) {
            try {
                $launcher = Get-Content -LiteralPath $launcherPath -Raw -Encoding UTF8 | ConvertFrom-Json
                $modelRootRelative = [string]$launcher.ModelRoot
                if ([string]::IsNullOrWhiteSpace($modelRootRelative)) { $modelRootRelative = 'Models\GGUF' }
                $koboldExeRelative = [string]$launcher.KoboldCppExecutable
                if ([string]::IsNullOrWhiteSpace($koboldExeRelative)) { $koboldExeRelative = 'Applications\KoboldCpp\koboldcpp-nocuda.exe' }
                $koboldPort = 5001
                if ($null -ne $launcher.PSObject.Properties['KoboldCppPort']) { $koboldPort = [int]$launcher.KoboldCppPort }
                $openWebUiPort = 8080
                if ($null -ne $launcher.PSObject.Properties['OpenWebUIPort']) { $openWebUiPort = [int]$launcher.OpenWebUIPort }
                $qwenPort = 8081
                if ($koboldPort -lt 1024 -or $koboldPort -gt 65535 -or $openWebUiPort -lt 1024 -or $openWebUiPort -gt 65535) {
                    throw 'Launcher endpoint configuration contains an invalid TCP port.'
                }
                [void](Resolve-ContainedWorkspacePath -Root $WorkspaceRoot -RelativePath $modelRootRelative)
                [void](Resolve-ContainedWorkspacePath -Root $WorkspaceRoot -RelativePath $koboldExeRelative)
                $dynamicPortList = @($koboldPort,$qwenPort,$openWebUiPort)
                $launcherConfigSummary = [pscustomobject]@{
                    Status='Observed'
                    ModelRoot=$modelRootRelative
                    KoboldCppExecutable=$koboldExeRelative
                    KoboldCppPort=$koboldPort
                    OpenWebUIPort=$openWebUiPort
                }

                $koboldItem = [pscustomobject]@{
                    Id='installed-koboldcpp-executable'
                    Path=$koboldExeRelative
                    Required=$true
                    ExpectedSha256=''
                    Purpose='Installed KoboldCpp executable; version and SHA-256 are observed, not treated as accepted identity.'
                }
                $koboldObservation = Get-ArtifactObservation -Root $WorkspaceRoot -Item $koboldItem -SkipLargeFileHash:$SkipLargeFileHash
                $artifacts += $koboldObservation
                if ($koboldObservation.Status -eq 'Verified' -or $koboldObservation.Status -eq 'Unverified') {
                    $fullKobold = Resolve-ContainedWorkspacePath -Root $WorkspaceRoot -RelativePath $koboldExeRelative
                    $launcherConfigSummary | Add-Member -NotePropertyName KoboldCppVersion -NotePropertyValue (Get-FileVersionSummary -Path $fullKobold) -Force
                }
            }
            catch {
                $launcherConfigSummary = [pscustomobject]@{ Status='Mismatch'; ModelRoot=''; KoboldCppExecutable=''; KoboldCppPort=$null; OpenWebUIPort=$null; Error=$_.Exception.Message }
            }
        }

        $registryPath = Join-Path $WorkspaceRoot 'Config\InferenceRuntimes\Qwen35RuntimeRegistry.json'
        if (Test-Path -LiteralPath $registryPath -PathType Leaf) {
            try {
                $registry = Get-Content -LiteralPath $registryPath -Raw -Encoding UTF8 | ConvertFrom-Json
                if ([string]$registry.RegistryId -ne 'Qwen35_Inference_Runtime_Registry' -or [int]$registry.SchemaVersion -ne 1 -or [int]$registry.ExecutionPolicy.ConcurrentGenerations -ne 1) {
                    throw 'Qwen runtime registry identity, schema or serial-generation policy mismatch.'
                }

                $qwenModels = @($registry.Models | Where-Object { [string]$_.ModelId -eq 'Qwen3.6-35B-A3B-UD-Q2_K_XL' })
                if ($qwenModels.Count -ne 1) { throw 'The exact Qwen3.6 model identity is missing or ambiguous in the runtime registry.' }
                $qwen = $qwenModels[0]
                $expectedModelHash = '96b9c0af5c77a4ecaabe3983175112b5ece763261c1ece12b2494b692a70dad7'
                if ([string]$qwen.ExpectedFileName -ne 'Qwen3.6-35B-A3B-UD-Q2_K_XL.gguf' -or [string]$qwen.KnownSha256 -ne $expectedModelHash) {
                    throw 'Qwen3.6 model filename or SHA-256 declaration differs from the PM-pinned candidate.'
                }
                $runtimeMatches = @($qwen.RuntimeCandidates | Where-Object { [string]$_.RuntimeId -eq 'RustingStrata-1.8.9-Vulkan' })
                if ($runtimeMatches.Count -ne 1) { throw 'The pinned RustingStrata v1.8.9 runtime entry is missing or ambiguous.' }
                $runtime = $runtimeMatches[0]
                $expectedRuntimeHash = 'a5947afc4747dee51e3dd86ab2dfbcb212ec3aba84a6e8c799a03814d6ae38a6'
                $expectedRuntimePath = 'Applications\Other\RustingStrata\v1.8.9\rustingstrata.exe'
                if ([string]$runtime.ExecutableRelativePath -ne $expectedRuntimePath -or [string]$runtime.ExpectedSha256 -ne $expectedRuntimeHash) {
                    throw 'RustingStrata v1.8.9 executable path or SHA-256 declaration differs from the PM-pinned candidate.'
                }

                $modelRootRelative = [string]$launcherConfigSummary.ModelRoot
                if ([string]::IsNullOrWhiteSpace($modelRootRelative)) { $modelRootRelative = 'Models\GGUF' }
                $qwenModelPath = Join-Path $modelRootRelative ([string]$qwen.ExpectedFileName)
                $qwenItem = [pscustomobject]@{
                    Id='qwen36-model'
                    Path=$qwenModelPath
                    Required=$true
                    ExpectedSha256=$expectedModelHash
                    LargeFile=$true
                    Purpose='First-RC Qwen3.6 model candidate; pinned SHA-256; no model load or inference.'
                }
                $artifacts += Get-ArtifactObservation -Root $WorkspaceRoot -Item $qwenItem -SkipLargeFileHash:$SkipLargeFileHash

                $runtimeItem = [pscustomobject]@{
                    Id='rustingstrata-1.8.9-executable'
                    Path=$expectedRuntimePath
                    Required=$true
                    ExpectedSha256=$expectedRuntimeHash
                    Purpose='First-RC Qwen runtime candidate executable; pinned SHA-256.'
                }
                $runtimeObservation = Get-ArtifactObservation -Root $WorkspaceRoot -Item $runtimeItem -SkipLargeFileHash:$SkipLargeFileHash
                $artifacts += $runtimeObservation
                $runtimeVersion = $null
                if ($runtimeObservation.Status -eq 'Verified' -or $runtimeObservation.Status -eq 'Unverified') {
                    $runtimeFull = Resolve-ContainedWorkspacePath -Root $WorkspaceRoot -RelativePath $expectedRuntimePath
                    $runtimeVersion = Get-FileVersionSummary -Path $runtimeFull
                }

                $registrySummary = [pscustomobject]@{
                    Status='Observed; declarations matched the pinned candidate values.'
                    QwenModelId=[string]$qwen.ModelId
                    QwenModelFile=[string]$qwen.ExpectedFileName
                    QwenModelSha256=[string]$qwen.KnownSha256
                    RustingStrata189Path=$expectedRuntimePath
                    RustingStrata189Sha256=[string]$runtime.ExpectedSha256
                    RustingStrata189Version=$runtimeVersion
                    ContextTokens=[int]$qwen.TechnicalEntryProfile.ContextTokens
                    ApiPort=[int]$qwen.TechnicalEntryProfile.ApiPort
                    ApiBind=[string]$qwen.TechnicalEntryProfile.ApiBind
                    PresetId=[string]$qwen.SemanticEntryProfile.PresetId
                    TokenizerStatus='GGUF-embedded metadata is not parsed; no separate tokenizer path is pinned by this registry.'
                    SidecarStatus='No Qwen3.6 external projector/PLE sidecar is declared by the pinned text-model entry.'
                }
            }
            catch {
                $registrySummary = [pscustomobject]@{ Status='Mismatch'; Error=$_.Exception.Message }
            }
        }

        $statePath = Join-Path $WorkspaceRoot ('Launcher\State\koboldcpp-port-{0}.json' -f [int]$launcherConfigSummary.KoboldCppPort)
        if (Test-Path -LiteralPath $statePath -PathType Leaf) {
            try {
                $state = Get-Content -LiteralPath $statePath -Raw -Encoding UTF8 | ConvertFrom-Json
                $modelRelative = [string]$state.ModelFile
                $statePort = [int]$state.Port
                $expectedPort = [int]$launcherConfigSummary.KoboldCppPort
                if ([string]::IsNullOrWhiteSpace($modelRelative) -or $statePort -ne $expectedPort) {
                    throw 'KoboldCpp state record lacks its model path or its port differs from Launcher.json.'
                }
                $modelFull = Resolve-ContainedWorkspacePath -Root $WorkspaceRoot -RelativePath $modelRelative
                $modelPrefix = [System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot ([string]$launcherConfigSummary.ModelRoot))).TrimEnd('\') + '\'
                if (-not $modelFull.StartsWith($modelPrefix,[System.StringComparison]::OrdinalIgnoreCase)) {
                    throw 'KoboldCpp state model path is outside the configured model root.'
                }

                $stateModelItem = [pscustomobject]@{
                    Id='koboldcpp-state-model'
                    Path=$modelRelative
                    Required=$false
                    ExpectedSha256=''
                    LargeFile=$true
                    Purpose='Model named by the launcher state record; historical/active candidate only until accepted baseline identity is located.'
                }
                $stateModelObservation = Get-ArtifactObservation -Root $WorkspaceRoot -Item $stateModelItem -SkipLargeFileHash:$SkipLargeFileHash
                $artifacts += $stateModelObservation

                $stem = [System.IO.Path]::GetFileNameWithoutExtension($modelFull)
                $safeStem = $stem -replace '[^A-Za-z0-9_-]','_'
                $profileRelative = 'Config\ModelProfiles\KoboldCpp\' + $safeStem + '.json'
                $profileFull = Resolve-ContainedWorkspacePath -Root $WorkspaceRoot -RelativePath $profileRelative
                $profileObservation = Get-ArtifactObservation -Root $WorkspaceRoot -Item ([pscustomobject]@{
                    Id='koboldcpp-selected-model-profile'
                    Path=$profileRelative
                    Required=$false
                    ExpectedSha256=''
                    Purpose='Exact profile path derived by the existing KoboldCpp launcher from the selected model filename.'
                })
                $artifacts += $profileObservation
                $profileFacts = $null
                $projectorObservation = $null
                if (Test-Path -LiteralPath $profileFull -PathType Leaf) {
                    $profile = Get-Content -LiteralPath $profileFull -Raw -Encoding UTF8 | ConvertFrom-Json
                    $profileFacts = Get-ProfileFacts -Profile $profile
                    if (-not [string]::IsNullOrWhiteSpace([string]$profile.ModelFile) -and [string]$profile.ModelFile -ne $modelRelative) {
                        throw 'Selected model profile ModelFile does not match the state-record model path.'
                    }
                    if (-not [string]::IsNullOrWhiteSpace([string]$profile.VisionProjectorFile)) {
                        $projectorRelative = [string]$profile.VisionProjectorFile
                        $projectorFull = Resolve-ContainedWorkspacePath -Root $WorkspaceRoot -RelativePath $projectorRelative
                        $projectorObservation = Get-ArtifactObservation -Root $WorkspaceRoot -Item ([pscustomobject]@{
                            Id='koboldcpp-selected-vision-projector'
                            Path=$projectorRelative
                            Required=$false
                            ExpectedSha256=''
                            Purpose='Vision projector explicitly referenced by the selected KoboldCpp model profile.'
                        })
                        $artifacts += $projectorObservation
                    }
                }

                $baselineSummary = [pscustomobject]@{
                    Status='Observed candidate; not qualification-verified.'
                    Source='Launcher\State\koboldcpp-port-{port}.json'
                    ModelFile=$modelRelative
                    ModelBytes=$stateModelObservation.Bytes
                    ModelSha256=$stateModelObservation.Sha256
                    ProcessId=$(if ($null -ne $state.PSObject.Properties['ProcessId']) { [int]$state.ProcessId } else { $null })
                    StateStartedAt=$(if ($null -ne $state.PSObject.Properties['StartedAt']) { [string]$state.StartedAt } else { '' })
                    ObservedProcessCreationTimeUtc=''
                    ProcessMatch='Not yet correlated; see process and listener evidence below.'
                    ProfilePath=$profileRelative
                    ProfileSha256=$(if ($profileObservation) { $profileObservation.Sha256 } else { '' })
                    ProfileFacts=$profileFacts
                    TemplateIdentity=$(if ($null -ne $profileFacts -and ($profileFacts.PSObject.Properties.Name -contains 'Template' -or $profileFacts.PSObject.Properties.Name -contains 'ChatTemplate' -or $profileFacts.PSObject.Properties.Name -contains 'PromptTemplate')) { 'Explicit template field(s) captured from the selected profile.' } else { 'No explicit template field in selected profile; GGUF embedded metadata is not parsed.' })
                    PresetIdentity=$(if ($null -ne $profileFacts -and ($profileFacts.PSObject.Properties.Name -contains 'Preset' -or $profileFacts.PSObject.Properties.Name -contains 'PresetId' -or $profileFacts.PSObject.Properties.Name -contains 'DefaultPreset')) { 'Explicit preset field(s) captured from selected profile.' } else { 'No explicit preset identity in selected profile.' })
                    VisionProjector=$projectorObservation
                }
            }
            catch {
                $baselineSummary = [pscustomobject]@{
                    Status='Mismatch'
                    Error=$_.Exception.Message
                    ModelFile='';ModelBytes=$null;ModelSha256='';ProcessId=$null
                    StateStartedAt='';ObservedProcessCreationTimeUtc=''
                    ProcessMatch='Unverified; state/profile parsing failed.'
                    ProfilePath='';ProfileSha256='';ProfileFacts=$null
                    TemplateIdentity='Not verified due state/profile parsing failure.'
                    PresetIdentity='Not verified.'
                    VisionProjector=$null
                }
            }
        } else {
            $baselineSummary = [pscustomobject]@{
                Status='Unverified'
                Source='Exact configured KoboldCpp state file was absent.'
                ModelFile='';ModelBytes=$null;ModelSha256='';ProcessId=$null
                StateStartedAt='';ObservedProcessCreationTimeUtc=''
                ProcessMatch='Unverified';ProfilePath='';ProfileSha256=''
                ProfileFacts=$null
                TemplateIdentity='Not verified.'
                PresetIdentity='Not verified.'
                VisionProjector=$null
            }
        }
    }

    $processSnapshot = $null
    if (-not $SkipHardwareSnapshot) {
        Write-PreflightLog 'Collecting read-only Windows, CPU, RAM, storage, GPU/Vulkan registry and telemetry-availability metadata.'
        $hardware = Get-HardwareSnapshot -Root $WorkspaceRoot
        Write-PreflightLog 'Collecting exact-name LocalAI process identities and listener metadata for configured endpoints only.'
        $processSnapshot = Get-LocalAiProcessSnapshot -Root $WorkspaceRoot -ExpectedPorts $dynamicPortList -KoboldExecutableRelativePath ([string]$launcherConfigSummary.KoboldCppExecutable)
    } else {
        $hardware = [pscustomobject]@{ Status='Skipped by explicit test-only option.' }
        $processSnapshot = [pscustomobject]@{ Status='Skipped by explicit test-only option.'; ProcessCommandLinesCollected=$false; RuntimeApisProbed=$false }
    }

    if ($null -ne $baselineSummary.ProcessId -and $null -ne $processSnapshot.Processes) {
        $baselinePidMatches = @($processSnapshot.Processes | Where-Object { $_.ProcessId -eq [int]$baselineSummary.ProcessId })
        if ($baselinePidMatches.Count -eq 1 -and $baselinePidMatches[0].MatchedConfiguredKoboldExecutable) {
            $baselineSummary.ObservedProcessCreationTimeUtc = [string]$baselinePidMatches[0].CreationTimeUtc
            $baselineSummary.ProcessMatch = 'Limited candidate correlation: state PID and executable path match. The launcher state record has no exact process-creation FILETIME; exact process-instance continuity remains Unverified.'
        } elseif ($baselinePidMatches.Count -eq 1) {
            $baselineSummary.ProcessMatch = 'PID exists, but executable identity does not match the configured KoboldCpp path.'
        } else {
            $baselineSummary.ProcessMatch = 'Historical state candidate only; its recorded PID was not observed among exact runtime/listener identities.'
        }
    }

    $requiredMissing = @($artifacts | Where-Object { $_.Required -and $_.Status -eq 'Missing' }).Count
    $requiredMismatch = @($artifacts | Where-Object { $_.Required -and $_.Status -eq 'Mismatch' }).Count
    $requiredUnverified = @($artifacts | Where-Object { $_.Required -and $_.Status -eq 'Unverified' }).Count
    $optionalMissing = @($artifacts | Where-Object { -not $_.Required -and $_.Status -eq 'Missing' }).Count
    $notApplicable = @($artifacts | Where-Object { $_.Status -eq 'Not applicable' }).Count

    if ($requiredMismatch -gt 0 -or $launcherConfigSummary.Status -eq 'Mismatch' -or $registrySummary.Status -eq 'Mismatch' -or $baselineSummary.Status -eq 'Mismatch') {
        $artifactAssessment = 'Blocked'
    } elseif ($requiredMissing -gt 0) {
        $artifactAssessment = 'Setup required'
    } elseif ($requiredUnverified -gt 0) {
        $artifactAssessment = 'Unverified'
    } else {
        $artifactAssessment = 'Ready'
    }

    $overallReadiness = if ($artifactAssessment -eq 'Blocked') { 'Blocked' } elseif ($artifactAssessment -eq 'Setup required') { 'Setup required' } else { 'Unverified' }
    $reasons = @(
        'This read-only inventory does not prove HGC/P6-A lease and journal correctness.',
        'This read-only inventory does not prove WFP ALE or any other runtime no-bypass enforcement on the target.',
        'This read-only inventory does not load a model, probe a runtime API, qualify semantic output, or execute the 72-hour offline demonstration.',
        'A discovered KoboldCpp state/profile is only a baseline candidate until its exact model/runtime/profile/template identity is matched to accepted historical qualification evidence.'
    )

    $report = [pscustomobject]@{
        SchemaVersion = 1
        ReportId = $reportId
        CreatedAt = (Get-Date).ToUniversalTime().ToString('o')
        SourceBase = 'PR16@83e9dcbe8155a8b91d1af60bc308428c88c38c61'
        ManifestId = [string]$manifest.ManifestId
        WorkspaceRoot = $WorkspaceRoot
        ReportOutputRelative = '%LOCALAPPDATA%\LocalAI\FirstRC-Preflight-Reports'
        ArtifactAssessment = $artifactAssessment
        OverallFirstRcReadiness = $overallReadiness
        Counts = [pscustomobject]@{
            Verified = @($artifacts | Where-Object Status -eq 'Verified').Count
            Missing = @($artifacts | Where-Object Status -eq 'Missing').Count
            Mismatch = @($artifacts | Where-Object Status -eq 'Mismatch').Count
            Unverified = @($artifacts | Where-Object Status -eq 'Unverified').Count
            RequiredMissing = $requiredMissing
            RequiredMismatch = $requiredMismatch
            RequiredUnverified = $requiredUnverified
            OptionalMissing = $optionalMissing
            NotApplicable = $notApplicable
        }
        LauncherConfiguration = $launcherConfigSummary
        QwenRuntimeRegistry = $registrySummary
        KoboldCppBaselineCandidate = $baselineSummary
        Hardware = $hardware
        LocalAiProcessesAndListeners = $processSnapshot
        Artifacts = @($artifacts)
        Limitations = @($reasons)
        NoChangeGuarantee = [pscustomobject]@{
            WorkspaceFilesCreatedOrChanged = $false
            ModelFilesReadOnly = $true
            RuntimeExecutablesStarted = $false
            RuntimeApisProbed = $false
            ModelLoadedOrInferenceStarted = $false
            ProcessesTerminatedOrControlled = $false
            FirewallAclCngTpmPowerChanged = $false
            OpenWebUiDatabaseOrDataRead = $false
            ExternalRagDataReadOrChanged = $false
            CampaignOrProjectConfigurationChanged = $false
            NetworkRequestsMade = $false
            Notes = 'The only files written by this collector are timestamped report, text summary and log files below the dedicated report output folder outside the workspace.'
        }
        ElapsedSeconds = [Math]::Round($watch.Elapsed.TotalSeconds,3)
    }

    $report | ConvertTo-Json -Depth 14 | Set-Content -LiteralPath $jsonPath -Encoding UTF8
    $summaryLines = [System.Collections.Generic.List[string]]::new()
    $summaryLines.Add('LOCALAI FIRST-RC READ-ONLY INVENTORY / OFFLINE PREFLIGHT')
    $summaryLines.Add(('Report: {0}' -f $reportId))
    $summaryLines.Add(('Created UTC: {0}' -f $report.CreatedAt))
    $summaryLines.Add(('Workspace: {0}' -f $WorkspaceRoot))
    $summaryLines.Add(('Artifact assessment: {0}' -f $artifactAssessment))
    $summaryLines.Add(('Overall first-RC readiness: {0}' -f $overallReadiness))
    $summaryLines.Add(('Counts: verified={0}; missing={1}; mismatch={2}; unverified={3}; not applicable={4}' -f $report.Counts.Verified,$report.Counts.Missing,$report.Counts.Mismatch,$report.Counts.Unverified,$report.Counts.NotApplicable))
    $summaryLines.Add('')
    $summaryLines.Add('ARTIFACTS')
    foreach ($artifact in $artifacts) {
        $summaryLines.Add(('[{0}] {1} | {2} bytes | SHA256={3} | {4}' -f $artifact.Status,$artifact.Id,$artifact.Bytes,$artifact.Sha256,$artifact.Path))
        if (-not [string]::IsNullOrWhiteSpace($artifact.Reason)) { $summaryLines.Add(('  {0}' -f $artifact.Reason)) }
    }
    $summaryLines.Add('')
    $summaryLines.Add('KOBOLDCPP BASELINE CANDIDATE')
    $summaryLines.Add(('Status: {0}' -f $baselineSummary.Status))
    $summaryLines.Add(('Model: {0}' -f $baselineSummary.ModelFile))
    $summaryLines.Add(('Model SHA256: {0}' -f $baselineSummary.ModelSha256))
    $summaryLines.Add(('State StartedAt: {0}' -f $baselineSummary.StateStartedAt))
    $summaryLines.Add(('Recorded ProcessId: {0}' -f $baselineSummary.ProcessId))
    $summaryLines.Add(('Observed process creation UTC: {0}' -f $baselineSummary.ObservedProcessCreationTimeUtc))
    $summaryLines.Add(('Process match: {0}' -f $baselineSummary.ProcessMatch))
    $summaryLines.Add(('Profile: {0}' -f $baselineSummary.ProfilePath))
    $summaryLines.Add(('Template: {0}' -f $baselineSummary.TemplateIdentity))
    $summaryLines.Add(('Preset: {0}' -f $baselineSummary.PresetIdentity))
    $summaryLines.Add('')
    $summaryLines.Add('LIMITATIONS')
    foreach ($reason in $reasons) { $summaryLines.Add(('- ' + $reason)) }
    $summaryLines.Add('')
    $summaryLines.Add('No runtime/API probe, model load, inference, service/process control, download, repair, update, install, firewall, ACL, CNG, TPM or power change was performed.')
    $summaryLines.Add('No Open WebUI database/data or external RAG data was read. No broad drive crawl was performed.')
    $summaryLines.Add(('Elapsed seconds: {0}' -f $report.ElapsedSeconds))
    $summaryLines | Set-Content -LiteralPath $textPath -Encoding UTF8

    Write-PreflightLog ('Artifact assessment: {0}' -f $artifactAssessment)
    Write-PreflightLog ('Overall first-RC readiness: {0}' -f $overallReadiness)
    Write-PreflightLog ('Report JSON: {0}' -f $jsonPath)
    Write-PreflightLog ('Human-readable report: {0}' -f $textPath)
    Write-PreflightLog ('Log: {0}' -f $script:FirstRcLogPath)
    $watch.Stop()
    return [pscustomobject]@{
        ExitCode = $(if ($artifactAssessment -eq 'Blocked') { 2 } elseif ($artifactAssessment -eq 'Setup required') { 1 } else { 0 })
        ReportId = $reportId
        JsonPath = $jsonPath
        TextPath = $textPath
        LogPath = $script:FirstRcLogPath
        ArtifactAssessment = $artifactAssessment
        OverallFirstRcReadiness = $overallReadiness
        Report = $report
    }
}

if ($MyInvocation.InvocationName -ne '.') {
    try {
        $result = Invoke-FirstRcPreflight -WorkspaceRoot $WorkspaceRoot -ReportRoot $ReportRoot -ManifestPath $ManifestPath -SkipHardwareSnapshot:$SkipHardwareSnapshot -SkipDynamicDiscovery:$SkipDynamicDiscovery -SkipLargeFileHash:$SkipLargeFileHash
        exit ([int]$result.ExitCode)
    }
    catch {
        Write-Host ''
        Write-Host ('FIRST-RC PREFLIGHT FAILED: {0}' -f $_.Exception.Message) -ForegroundColor Red
        Write-Host 'No target files are intentionally changed. Any report already created remains in the dedicated report folder.' -ForegroundColor Yellow
        exit 3
    }
}
