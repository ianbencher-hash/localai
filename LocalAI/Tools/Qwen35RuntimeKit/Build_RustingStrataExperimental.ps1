[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$WorkspaceRoot,
    [switch]$BuildApproved
)
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$SourceCommit = '1b0149cd6fa264df2d0ae3a5901c792becca262a'
$SourceUrl = 'https://github.com/RustingStudio/RustingStrata.git'
$RuntimeVersion = 'main-1b0149cd'
$SourceRelative = 'Downloads\Qwen35InferenceRuntimes\RustingStrata-main-1b0149cd-source'
$RuntimeRelative = 'Applications\Other\RustingStrata\Experimental\main-1b0149cd'
$OutputExeName = 'rustingstrata.exe'
$RequiredEnvName = 'STRATA_VK_GEMMI_SINGLE'
$RequiredEnvValue = '1'

$WorkspaceRoot = [System.IO.Path]::GetFullPath($WorkspaceRoot)
if (-not (Test-Path -LiteralPath (Join-Path $WorkspaceRoot 'Config\Launcher.json') -PathType Leaf)) {
    throw ('LocalAI workspace not found: ' + $WorkspaceRoot)
}
if (-not [Environment]::Is64BitOperatingSystem) { throw 'The experimental runtime build targets Windows x64 only.' }

$downloadRoot = Join-Path $WorkspaceRoot 'Downloads\Qwen35InferenceRuntimes'
$runtimeRoot = Join-Path $WorkspaceRoot $RuntimeRelative
$sourceRoot = Join-Path $WorkspaceRoot $SourceRelative
$logRoot = Join-Path $WorkspaceRoot 'Logs\Builds'
foreach ($directory in @($downloadRoot,$runtimeRoot,$logRoot)) {
    if (-not (Test-Path -LiteralPath $directory -PathType Container)) { New-Item -ItemType Directory -Path $directory -Force | Out-Null }
}
$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
$buildLog = Join-Path $logRoot ('RustingStrata_' + $RuntimeVersion + '_' + $stamp + '.log')
$transcript = $buildLog + '.transcript.txt'
try { Start-Transcript -Path $transcript -Force | Out-Null } catch { }

function Invoke-GitChecked {
    param([string[]]$GitArguments,[string]$Label)
    Write-Host ('Git: ' + $Label) -ForegroundColor DarkGray
    & git @GitArguments
    if ($LASTEXITCODE -ne 0) { throw ('Git failed (' + $LASTEXITCODE + '): ' + $Label) }
}
function Get-Hash {
    param([string]$Path)
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}
function Get-ToolVersion {
    param([string]$Tool,[string[]]$Arguments)
    $lines = @(& $Tool @Arguments 2>&1)
    if ($LASTEXITCODE -ne 0) { throw ($Tool + ' did not run successfully: ' + ($lines -join ' ')) }
    return (($lines -join ' ').Trim())
}

try {
    Write-Host ''
    Write-Host 'RUSTINGSTRATA EXPERIMENTAL WINDOWS SOURCE BUILD' -ForegroundColor Cyan
    Write-Host ('Pinned source: ' + $SourceCommit)
    Write-Host ('Runtime output: ' + (Join-Path $runtimeRoot $OutputExeName))
    Write-Host ('Build log: ' + $buildLog)
    Write-Host ''
    Write-Host 'This builds a separate experimental executable. It does not start inference or modify v1.8.8.' -ForegroundColor Yellow
    Write-Host 'It downloads the pinned RustingStrata source and Cargo dependencies. No Rust/MSVC toolchains are installed by this script.' -ForegroundColor Yellow

    $git = Get-Command git.exe -ErrorAction SilentlyContinue
    $cargo = Get-Command cargo.exe -ErrorAction SilentlyContinue
    $rustc = Get-Command rustc.exe -ErrorAction SilentlyContinue
    if (-not $git -or -not $cargo -or -not $rustc) {
        throw 'Missing build prerequisite. Install Git for Windows and Rust 1.95+ (rustc/cargo) yourself, then install Visual Studio 2022 C++ Build Tools. This script intentionally does not install toolchains or alter PATH.'
    }
    $rustVersion = Get-ToolVersion -Tool $rustc.Source -Arguments @('--version')
    $cargoVersion = Get-ToolVersion -Tool $cargo.Source -Arguments @('--version')
    $rustMatch = [regex]::Match($rustVersion,'rustc\s+(\d+\.\d+\.\d+)')
    if (-not $rustMatch.Success) { throw ('Could not parse rustc version: ' + $rustVersion) }
    $parsedRust = [Version]$rustMatch.Groups[1].Value
    if ($parsedRust -lt [Version]'1.95.0') { throw ('Rust 1.95 or newer is required. Found: ' + $rustVersion) }

    $programFilesX86 = [Environment]::GetFolderPath('ProgramFilesX86')
    $vswhere = Join-Path $programFilesX86 'Microsoft Visual Studio\Installer\vswhere.exe'
    if (-not (Test-Path -LiteralPath $vswhere -PathType Leaf)) { throw 'Visual Studio Installer vswhere.exe was not found. Install Visual Studio 2022 C++ Build Tools with the x64/x86 C++ tools workload; this script will not install it.' }
    $vsLines = @(& $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath)
    if ($LASTEXITCODE -ne 0 -or $vsLines.Count -lt 1 -or [string]::IsNullOrWhiteSpace([string]$vsLines[0])) {
        throw 'Visual Studio C++ x64/x86 Build Tools were not detected by vswhere. Install the C++ Build Tools workload first.'
    }
    $vsPath = [string]$vsLines[0]
    $vsDevCmd = Join-Path $vsPath 'Common7\Tools\VsDevCmd.bat'
    if (-not (Test-Path -LiteralPath $vsDevCmd -PathType Leaf)) { throw ('VsDevCmd.bat missing from detected Visual Studio installation: ' + $vsPath) }

    $os = Get-CimInstance Win32_OperatingSystem
    $freeRam = [Int64]$os.FreePhysicalMemory * 1KB
    if ($freeRam -lt 6GB) { throw ('Only {0:N2} GiB RAM is currently free. Close memory-heavy apps/models and retry when at least 6 GiB is free.' -f ($freeRam / 1GB)) }
    $rootDrive = [System.IO.Path]::GetPathRoot($WorkspaceRoot).TrimEnd('\').TrimEnd(':')
    $drive = Get-PSDrive -Name $rootDrive -ErrorAction Stop
    if ([Int64]$drive.Free -lt 12GB) { throw ('The {0}: drive has only {1:N2} GiB free. Allow at least 12 GiB for source, Cargo cache and build output.' -f $rootDrive,($drive.Free/1GB)) }

    $busy = @(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -match '^(koboldcpp|llama-server|llama-cli|rustingstrata|llama-bench)$' })
    if ($busy.Count -gt 0) {
        throw ('A potentially active inference/benchmark process was detected: ' + (($busy | ForEach-Object { $_.ProcessName + ' PID ' + $_.Id }) -join ', ') + '. Stop it through its owning runtime manager; this build script will not terminate processes.')
    }

    Write-Host ('Detected: ' + $rustVersion)
    Write-Host ('Detected: ' + $cargoVersion)
    Write-Host ('Detected Visual Studio C++ tools: ' + $vsPath)
    Write-Host ('Free RAM: {0:N2} GiB; free workspace drive: {1:N2} GiB' -f ($freeRam/1GB),($drive.Free/1GB))
    Write-Host 'The source and Rust crate dependencies may require a substantial download. Build concurrency is capped at four jobs.' -ForegroundColor Yellow
    if (-not $BuildApproved) {
        $approval = Read-Host 'Type BUILD to fetch pinned source/dependencies and compile this experimental runtime'
        if ($approval -cne 'BUILD') { Write-Host 'Build cancelled. No source download or compilation started.' -ForegroundColor Yellow; return }
    }

    if (-not (Test-Path -LiteralPath (Join-Path $sourceRoot '.git') -PathType Container)) {
        if (Test-Path -LiteralPath $sourceRoot) { throw ('Source path exists but is not a Git checkout. Preserve and inspect it; refusing to overwrite: ' + $sourceRoot) }
        New-Item -ItemType Directory -Path $sourceRoot -Force | Out-Null
        Invoke-GitChecked -GitArguments @('-C',$sourceRoot,'init') -Label 'initialize pinned source checkout'
        Invoke-GitChecked -GitArguments @('-C',$sourceRoot,'remote','add','origin',$SourceUrl) -Label 'set official source origin'
    } else {
        $origin = (& git -C $sourceRoot remote get-url origin 2>&1 | Out-String).Trim()
        if ($LASTEXITCODE -ne 0 -or $origin -notmatch 'RustingStudio/RustingStrata') { throw ('Existing source checkout has an unexpected Git origin: ' + $origin) }
        $dirty = @(& git -C $sourceRoot status --porcelain)
        if ($LASTEXITCODE -ne 0 -or $dirty.Count -gt 0) { throw 'Existing experimental source checkout is dirty. It was left untouched; inspect it before retrying.' }
    }
    Invoke-GitChecked -GitArguments @('-C',$sourceRoot,'fetch','--depth','1','origin',$SourceCommit) -Label ('fetch exact commit ' + $SourceCommit)
    Invoke-GitChecked -GitArguments @('-C',$sourceRoot,'checkout','--detach','FETCH_HEAD') -Label 'checkout detached pinned commit'
    $actualCommit = (& git -C $sourceRoot rev-parse HEAD 2>&1 | Out-String).Trim()
    if ($LASTEXITCODE -ne 0 -or $actualCommit -ne $SourceCommit) { throw ('Source commit mismatch. Expected ' + $SourceCommit + ', received ' + $actualCommit) }
    $dirtyAfterCheckout = @(& git -C $sourceRoot status --porcelain)
    if ($LASTEXITCODE -ne 0 -or $dirtyAfterCheckout.Count -gt 0) { throw 'Pinned source checkout is unexpectedly dirty.' }

    $cargoToml = Get-Content -LiteralPath (Join-Path $sourceRoot 'Cargo.toml') -Raw -Encoding UTF8
    if ($cargoToml -notmatch '(?m)^rust-version\s*=\s*"1\.95"') { throw 'Pinned source Cargo.toml no longer advertises the expected Rust 1.95 minimum.' }
    $vulkanSource = Get-Content -LiteralPath (Join-Path $sourceRoot 'src\vulkan\mod.rs') -Raw -Encoding UTF8
    if ($vulkanSource -notmatch 'STRATA_VK_GEMMI_SINGLE') { throw 'Pinned source does not contain the expected opt-in GEMMI single-buffer path.' }

    $cargoLock = Join-Path $sourceRoot 'Cargo.lock'
    if (-not (Test-Path -LiteralPath $cargoLock -PathType Leaf)) { throw 'Pinned source is missing Cargo.lock; refusing an unlocked dependency build.' }
    $buildCommand = '""' + $vsDevCmd + '" -no_logo -arch=x64 -host_arch=x64 && set CARGO_BUILD_JOBS=4 && cargo build --release --locked > "' + $buildLog + '" 2>&1"'
    Write-Host ''
    Write-Host 'Compiling pinned source with cargo build --release --locked (four jobs, below-normal priority).' -ForegroundColor Cyan
    Write-Host 'The build log will be retained even if compilation fails.' -ForegroundColor DarkGray
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $env:ComSpec
    $psi.Arguments = '/d /s /c ' + $buildCommand
    $psi.WorkingDirectory = $sourceRoot
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $false
    $process = [System.Diagnostics.Process]::Start($psi)
    try { $process.PriorityClass = [System.Diagnostics.ProcessPriorityClass]::BelowNormal } catch { }
    $lastShown = ''
    while (-not $process.HasExited) {
        Start-Sleep -Seconds 20
        if (Test-Path -LiteralPath $buildLog -PathType Leaf) {
            $tail = @(Get-Content -LiteralPath $buildLog -Tail 4 -ErrorAction SilentlyContinue)
            $tailText = $tail -join [Environment]::NewLine
            if (-not [string]::IsNullOrWhiteSpace($tailText) -and $tailText -ne $lastShown) {
                Write-Host ''
                Write-Host 'Build output (latest lines):' -ForegroundColor DarkGray
                $tail | ForEach-Object { Write-Host $_ }
                $lastShown = $tailText
            }
        }
        $process.Refresh()
    }
    $process.WaitForExit()
    if ($process.ExitCode -ne 0) {
        if (Test-Path -LiteralPath $buildLog -PathType Leaf) { Get-Content -LiteralPath $buildLog -Tail 60 | ForEach-Object { Write-Host $_ } }
        throw ('Cargo build failed with exit code ' + $process.ExitCode + '. Full log: ' + $buildLog)
    }

    $builtExe = Join-Path $sourceRoot 'target\release\rustingstrata.exe'
    if (-not (Test-Path -LiteralPath $builtExe -PathType Leaf)) { throw ('Cargo returned success but executable is missing: ' + $builtExe) }
    $builtHash = Get-Hash -Path $builtExe
    $runtimeExe = Join-Path $runtimeRoot $OutputExeName
    $tempExe = $runtimeExe + '.new-' + [Guid]::NewGuid().ToString('N')
    Copy-Item -LiteralPath $builtExe -Destination $tempExe -Force
    if ((Get-Hash -Path $tempExe) -ne $builtHash) { Remove-Item -LiteralPath $tempExe -Force -ErrorAction SilentlyContinue; throw 'Built executable copy SHA-256 mismatch; runtime destination was not changed.' }
    if (Test-Path -LiteralPath $runtimeExe -PathType Leaf) {
        $preserve = $runtimeExe + '.preexisting-' + (Get-Date -Format 'yyyyMMdd_HHmmss')
        Move-Item -LiteralPath $runtimeExe -Destination $preserve
        Write-Host ('Preserved previous experimental executable: ' + $preserve) -ForegroundColor Yellow
    }
    Move-Item -LiteralPath $tempExe -Destination $runtimeExe

    $manifest = [pscustomobject]@{
        SchemaVersion=1
        Product='RustingStrata experimental Vulkan source build'
        RuntimeVersion=$RuntimeVersion
        SourceRepository=$SourceUrl
        SourceCommit=$actualCommit
        SourceRelativePath=$SourceRelative
        BuiltAt=(Get-Date).ToString('o')
        BuildCommand='cargo build --release --locked'
        BuildJobs=4
        BuildPriority='BelowNormal best-effort'
        RustcVersion=$rustVersion
        CargoVersion=$cargoVersion
        VisualStudioInstallation=$vsPath
        VsDevCmdPath=$vsDevCmd
        ExecutableRelativePath=(Join-Path $RuntimeRelative $OutputExeName)
        ExecutableSha256=$builtHash
        RequiredEnvironment=@{STRATA_VK_GEMMI_SINGLE='1'}
        EnvironmentScope='Process-only for experimental runtime child; prior PowerShell process environment is restored immediately after process creation.'
        ExperimentalKernel='Opt-in single-buffered Vulkan GEMMI DP path; not enabled in stable v1.8.8.'
        BuildLog=$buildLog
        NoInferenceStarted=$true
    }
    $manifestPath = Join-Path $runtimeRoot 'localai-build-manifest.json'
    $manifest | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $manifestPath -Encoding UTF8
    Write-Host ''
    Write-Host 'EXPERIMENTAL RUSTINGSTRATA BUILD VERIFIED' -ForegroundColor Green
    Write-Host ('Source commit: ' + $actualCommit)
    Write-Host ('Executable SHA-256: ' + $builtHash)
    Write-Host ('Executable: ' + $runtimeExe)
    Write-Host ('Build manifest: ' + $manifestPath)
    Write-Host 'No model was loaded and no inference process was started.' -ForegroundColor Yellow
    Start-Sleep -Seconds 60
} catch {
    Write-Host ('EXPERIMENTAL BUILD FAILED: ' + $_.Exception.Message) -ForegroundColor Red
    Write-Host ('Build log: ' + $buildLog) -ForegroundColor DarkGray
    throw
} finally {
    try { Stop-Transcript | Out-Null } catch { }
}
