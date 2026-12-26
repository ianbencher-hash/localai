# Qwen3.6 / RustingStrata v1.8.8 lifecycle adapter. Independent of KoboldCpp.
# Windows PowerShell 5.1. Runtime compatibility and model-role quality remain separate.

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

function Get-Qwen36Sha256 {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [string]$ProgressActivity = 'Verifying SHA-256',
        [string]$ProgressPath = ''
    )
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw ('File missing: ' + $Path) }

    $initialInfo = Get-Item -LiteralPath $Path -ErrorAction Stop
    [Int64]$expectedBytes = $initialInfo.Length
    if ($expectedBytes -le 0) { throw ('Cannot hash an empty file: ' + $Path) }

    # Explicit bounded-memory sequential hashing with a fixed 1 MiB buffer. The model is never read into one large byte array.
    # Asynchronous reads let the console keep displaying a heartbeat even when storage is slow.
    [int]$bufferSize = 1048576
    $buffer = New-Object byte[] $bufferSize
    $stream = $null
    $sha = $null
    $processed = [Int64]0
    $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
    $lastUiSeconds = -1.0
    $lastPercent = -1
    $lastProgressFileSeconds = -1.0
    $spinner = @('|','/','-','\')
    try {
        $options = [System.IO.FileOptions]::SequentialScan -bor [System.IO.FileOptions]::Asynchronous
        $stream = [System.IO.FileStream]::new(
            $Path,
            [System.IO.FileMode]::Open,
            [System.IO.FileAccess]::Read,
            [System.IO.FileShare]::Read,
            $bufferSize,
            $options
        )
        $sha = [System.Security.Cryptography.SHA256]::Create()

        while ($true) {
            $pendingRead = $stream.BeginRead($buffer,0,$buffer.Length,$null,$null)
            $waitHandle = $pendingRead.AsyncWaitHandle
            try {
                while (-not $waitHandle.WaitOne(250)) {
                    $elapsed = [Math]::Max(0.001,$stopwatch.Elapsed.TotalSeconds)
                    $percent = [int][Math]::Floor(($processed * 100.0) / $expectedBytes)
                    $rateMiB = ($processed / 1MB) / $elapsed
                    $spin = $spinner[[int]([Math]::Floor($elapsed * 4) % $spinner.Count)]
                    $status = ('{0}% | {1:N2}/{2:N2} GiB | {3:N1} MiB/s | elapsed {4} | reading {5}' -f $percent,($processed/1GB),($expectedBytes/1GB),$rateMiB,$stopwatch.Elapsed.ToString('hh\:mm\:ss'),$spin)
                    if ($elapsed -ge 2 -and $rateMiB -gt 0) {
                        $remainingSeconds = (($expectedBytes - $processed) / 1MB) / $rateMiB
                        if ($remainingSeconds -ge 0 -and $remainingSeconds -lt 86400) {
                            $status += (' | ETA {0}' -f ([TimeSpan]::FromSeconds($remainingSeconds).ToString('hh\:mm\:ss')))
                        }
                    }
                    Write-Progress -Activity ($ProgressActivity + ': ' + [System.IO.Path]::GetFileName($Path)) -Status $status -PercentComplete ([Math]::Min(99,[Math]::Max(0,$percent)))
                    if (-not [string]::IsNullOrWhiteSpace($ProgressPath) -and (($stopwatch.Elapsed.TotalSeconds - $lastProgressFileSeconds) -ge 1.0)) {
                        Publish-Qwen36HashProgress -Path $ProgressPath -Status 'Running' -Phase 'WaitingForRead' -BytesRead $processed -TotalBytes $expectedBytes -RateMiB $rateMiB -ElapsedSeconds $stopwatch.Elapsed.TotalSeconds
                        $lastProgressFileSeconds = $stopwatch.Elapsed.TotalSeconds
                    }
                }
                $read = $stream.EndRead($pendingRead)
            } finally {
                if ($null -ne $waitHandle) { $waitHandle.Dispose() }
            }

            if ($read -le 0) { break }
            [void]$sha.TransformBlock($buffer,0,$read,$buffer,0)
            $processed += $read

            $elapsed = [Math]::Max(0.001,$stopwatch.Elapsed.TotalSeconds)
            $percent = [int][Math]::Floor(($processed * 100.0) / $expectedBytes)
            if (($stopwatch.Elapsed.TotalSeconds - $lastUiSeconds) -ge 0.25 -or $percent -gt $lastPercent -or $processed -ge $expectedBytes) {
                $rateMiB = ($processed / 1MB) / $elapsed
                $status = ('{0}% | {1:N2}/{2:N2} GiB | {3:N1} MiB/s | elapsed {4}' -f $percent,($processed/1GB),($expectedBytes/1GB),$rateMiB,$stopwatch.Elapsed.ToString('hh\:mm\:ss'))
                if ($elapsed -ge 2 -and $rateMiB -gt 0) {
                    $remainingSeconds = (($expectedBytes - $processed) / 1MB) / $rateMiB
                    if ($remainingSeconds -ge 0 -and $remainingSeconds -lt 86400) {
                        $status += (' | ETA {0}' -f ([TimeSpan]::FromSeconds($remainingSeconds).ToString('hh\:mm\:ss')))
                    }
                }
                Write-Progress -Activity ($ProgressActivity + ': ' + [System.IO.Path]::GetFileName($Path)) -Status $status -PercentComplete ([Math]::Min(99,[Math]::Max(0,$percent)))
                $lastUiSeconds = $stopwatch.Elapsed.TotalSeconds
                $lastPercent = $percent
                if (-not [string]::IsNullOrWhiteSpace($ProgressPath) -and (($stopwatch.Elapsed.TotalSeconds - $lastProgressFileSeconds) -ge 1.0 -or $processed -ge $expectedBytes)) {
                    Publish-Qwen36HashProgress -Path $ProgressPath -Status 'Running' -Phase 'Hashing' -BytesRead $processed -TotalBytes $expectedBytes -RateMiB $rateMiB -ElapsedSeconds $stopwatch.Elapsed.TotalSeconds
                    $lastProgressFileSeconds = $stopwatch.Elapsed.TotalSeconds
                }
            }
        }

        $empty = New-Object byte[] 0
        [void]$sha.TransformFinalBlock($empty,0,0)
        if ($processed -ne $expectedBytes) {
            throw ('File length changed or an incomplete read occurred while hashing. Expected {0} bytes; read {1}.' -f $expectedBytes,$processed)
        }
        $finalInfo = Get-Item -LiteralPath $Path -ErrorAction Stop
        if ([Int64]$finalInfo.Length -ne $expectedBytes -or $finalInfo.LastWriteTimeUtc -ne $initialInfo.LastWriteTimeUtc) {
            throw ('File metadata changed during SHA-256 verification: ' + $Path)
        }
        $hash = [BitConverter]::ToString($sha.Hash).Replace('-','').ToLowerInvariant()
        $stopwatch.Stop()
        Write-Progress -Activity ($ProgressActivity + ': ' + [System.IO.Path]::GetFileName($Path)) -Status ('100% | {0:N2} GiB verified | elapsed {1}' -f ($processed/1GB),$stopwatch.Elapsed.ToString('hh\:mm\:ss')) -PercentComplete 100
        Write-Progress -Activity ($ProgressActivity + ': ' + [System.IO.Path]::GetFileName($Path)) -Completed
        if (-not [string]::IsNullOrWhiteSpace($ProgressPath)) { Publish-Qwen36HashProgress -Path $ProgressPath -Status 'Completed' -Phase 'Complete' -BytesRead $processed -TotalBytes $expectedBytes -RateMiB (($processed/1MB)/[Math]::Max(0.001,$stopwatch.Elapsed.TotalSeconds)) -ElapsedSeconds $stopwatch.Elapsed.TotalSeconds }
        return $hash
    } catch {
        try {
            Write-Progress -Activity ($ProgressActivity + ': ' + [System.IO.Path]::GetFileName($Path)) -Status 'Hash verification failed; diagnostics are being recorded.' -Completed
        } catch { }
        throw
    } finally {
        if ($null -ne $stream) { $stream.Dispose() }
        if ($null -ne $sha) { $sha.Dispose() }
        $buffer = $null
    }
}
function Set-Qwen36RecordProperty {
    param(
        [Parameter(Mandatory=$true)]$Record,
        [Parameter(Mandatory=$true)][string]$Name,
        $Value
    )
    $property = $Record.PSObject.Properties[$Name]
    if ($null -eq $property) {
        $Record | Add-Member -MemberType NoteProperty -Name $Name -Value $Value -Force
    } else {
        $property.Value = $Value
    }
}

function Initialize-Qwen36ServerState {
    param([Parameter(Mandatory=$true)]$State)
    if ($null -eq $State) { throw 'Cannot initialize a null Qwen3.6 server-state record.' }
    # v0.2.7: older v0.2.5/v0.2.6 records predate stop-phase fields. Add defaults
    # before recovery reads or writes them; preserve every value already recorded.
    $defaults = [ordered]@{
        ApiModelId=''
        SmokeStatus='NotRun'
        SmokeRepetitions=0
        SmokeRecordPath=''
        LastHealthStatus='NotChecked'
        StoppedAt=''
        StopPhase='NotStarted'
        StopFailurePhase=''
        StopFailure=''
        UnloadStatus='NotAttempted'
        UnloadResponse=$null
        ProcessStopMethod=''
        StopUpdatedAt=''
        StopMessage=''
    }
    foreach ($name in $defaults.Keys) {
        if ($null -eq $State.PSObject.Properties[[string]$name]) {
            Set-Qwen36RecordProperty -Record $State -Name ([string]$name) -Value $defaults[$name]
        }
    }
    return $State
}

function Write-Qwen36Json {
    param($Record,[string]$Path)
    $parent = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $parent -PathType Container)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
    $temp = $Path + '.' + [Guid]::NewGuid().ToString('N') + '.tmp'
    try {
        $Record | ConvertTo-Json -Depth 24 | Set-Content -LiteralPath $temp -Encoding UTF8
        Move-Item -LiteralPath $temp -Destination $Path -Force | Out-Null
    } finally {
        if (Test-Path -LiteralPath $temp -PathType Leaf) { Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue }
    }
}

function Publish-Qwen36HashProgress {
    param([string]$Path,[string]$Status,[string]$Phase,[Int64]$BytesRead,[Int64]$TotalBytes,[double]$RateMiB,[double]$ElapsedSeconds)
    if ([string]::IsNullOrWhiteSpace($Path)) { return }
    $percent = 0
    if ($TotalBytes -gt 0) { $percent = [int][Math]::Min(100,[Math]::Floor(($BytesRead*100.0)/$TotalBytes)) }
    $etaSeconds = $null
    if ($RateMiB -gt 0 -and $TotalBytes -gt $BytesRead) {
        $candidate = (($TotalBytes-$BytesRead)/1MB)/$RateMiB
        if ($candidate -ge 0 -and $candidate -lt 86400) { $etaSeconds = [double]$candidate }
    }
    $record = [pscustomobject]@{
        SchemaVersion=1;Status=$Status;Phase=$Phase;BytesRead=$BytesRead;TotalBytes=$TotalBytes
        PercentComplete=$percent;RateMiBPerSecond=$RateMiB;ElapsedSeconds=$ElapsedSeconds;EtaSeconds=$etaSeconds
        UpdatedAt=(Get-Date).ToString('o');WorkerProcessId=$PID
    }
    Write-Qwen36Json -Record $record -Path $Path
}

function ConvertTo-Qwen36Argument {
    param([string]$Value)
    if ($Value -match '[\s"]') { return '"' + $Value.Replace('"','\"') + '"' }
    return $Value
}
function Get-Qwen36SystemSnapshot {
    $os = $null; $gpu = @(); $drivers = @(); $process = $null; $pageFiles = @()
    try { $os = Get-CimInstance Win32_OperatingSystem } catch { }
    try {
        foreach ($item in @(Get-CimInstance Win32_VideoController)) {
            $gpu += [string]$item.Name
            $drivers += [string]$item.DriverVersion
        }
    } catch { }
    try { $process = Get-Process -Id $PID -ErrorAction Stop; $process.Refresh() } catch { }
    try {
        $pageFiles = @(Get-CimInstance Win32_PageFileUsage | ForEach-Object {
            [pscustomobject]@{
                Name=[string]$_.Name
                AllocatedBaseSizeBytes=([Int64]$_.AllocatedBaseSize * 1MB)
                CurrentUsageBytes=([Int64]$_.CurrentUsage * 1MB)
                PeakUsageBytes=([Int64]$_.PeakUsage * 1MB)
            }
        })
    } catch { }
    $total = $null; $free = $null; $totalVirtual = $null; $freeVirtual = $null; $caption = ''; $version = ''
    if ($null -ne $os) {
        $total = [Int64]$os.TotalVisibleMemorySize * 1KB
        $free = [Int64]$os.FreePhysicalMemory * 1KB
        $totalVirtual = [Int64]$os.TotalVirtualMemorySize * 1KB
        $freeVirtual = [Int64]$os.FreeVirtualMemory * 1KB
        $caption = [string]$os.Caption
        $version = [string]$os.Version
    }
    return [pscustomobject]@{
        ComputerName=$env:COMPUTERNAME
        OsCaption=$caption
        OsVersion=$version
        GpuNames=@($gpu)
        GpuDriverVersions=@($drivers)
        Is64BitOperatingSystem=[Environment]::Is64BitOperatingSystem
        Is64BitPowerShellProcess=[Environment]::Is64BitProcess
        PowerShellVersion=$PSVersionTable.PSVersion.ToString()
        PowerShellProcessId=$PID
        TotalPhysicalMemoryBytes=$total
        FreePhysicalMemoryBytes=$free
        TotalVirtualMemoryBytes=$totalVirtual
        FreeVirtualMemoryBytes=$freeVirtual
        PowerShellWorkingSetBytes=$(if($process){[Int64]$process.WorkingSet64}else{$null})
        PowerShellPrivateBytes=$(if($process){[Int64]$process.PrivateMemorySize64}else{$null})
        PowerShellVirtualBytes=$(if($process){[Int64]$process.VirtualMemorySize64}else{$null})
        PageFileUsage=@($pageFiles)
        LogicalProcessors=[Environment]::ProcessorCount
        CpuTemperature='Not measured'
        DedicatedGpuMemory='Not measured'
    }
}
function Get-Qwen36AcceptedTechnicalSmokeRunId { return '20261225_064253_897_debbbe0a' }
function Resolve-Qwen36AcceptedSmokeRecordPath {
    param([string]$WorkspaceRoot,[string]$RunId=(Get-Qwen36AcceptedTechnicalSmokeRunId))
    $approvedRunId=Get-Qwen36AcceptedTechnicalSmokeRunId
    if([string]$RunId -cne $approvedRunId){throw 'Only the explicitly accepted Qwen3.6 smoke RunId may be reused.'}
    $searchRoot=Join-Path ([System.IO.Path]::GetFullPath($WorkspaceRoot)) 'Logs\Benchmarks\InferenceRuntimes'
    if(-not(Test-Path -LiteralPath $searchRoot -PathType Container)){throw ('Accepted smoke search root is missing: '+$searchRoot+'. No inference was sent.')}
    $leaf=$approvedRunId+'.api-smoke.json'
    $matches=@(Get-ChildItem -LiteralPath $searchRoot -Filter $leaf -File -Recurse -ErrorAction SilentlyContinue)
    if($matches.Count -ne 1){throw ('Expected exactly one accepted smoke JSON named '+$leaf+'; found '+$matches.Count+'. No inference was sent.')}
    return [System.IO.Path]::GetFullPath([string]$matches[0].FullName)
}

function Invoke-Qwen36HashWorker {
    param([string]$Path,[string]$WorkerScriptPath,[string]$RunRoot,[string]$Label = 'Qwen3.6 model SHA-256')

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw ('Hash worker input file missing: '+$Path) }
    if (-not (Test-Path -LiteralPath $WorkerScriptPath -PathType Leaf)) { throw ('Isolated hash worker script missing: '+$WorkerScriptPath) }

    $systemBefore = Get-Qwen36SystemSnapshot
    if ($systemBefore.Is64BitOperatingSystem -and -not $systemBefore.Is64BitPowerShellProcess) {
        throw 'Isolated hash worker refused: parent LocalAI controller is 32-bit PowerShell on a 64-bit OS. Restart through 64-bit Windows PowerShell.'
    }

    $folder = Join-Path $RunRoot (Get-Date -Format 'yyyy-MM-dd')
    if (-not (Test-Path -LiteralPath $folder -PathType Container)) { New-Item -ItemType Directory -Path $folder -Force | Out-Null }
    $id = (Get-Date -Format 'yyyyMMdd_HHmmss_fff') + '_' + [Guid]::NewGuid().ToString('N').Substring(0,8)
    $progressPath = Join-Path $folder ($id+'.hash-progress.json')
    $resultPath = Join-Path $folder ($id+'.hash-worker.json')
    $parentRecordPath = Join-Path $folder ($id+'.hash-supervisor.json')
    $stdoutPath = Join-Path $folder ($id+'.hash-worker.stdout.tmp')
    $stderrPath = Join-Path $folder ($id+'.hash-worker.stderr.tmp')
    $powerShellExe = Join-Path $PSHOME 'powershell.exe'
    if (-not (Test-Path -LiteralPath $powerShellExe -PathType Leaf)) { throw ('PowerShell host executable not found: '+$powerShellExe) }

    $arguments = @('-NoLogo','-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-File',$WorkerScriptPath,'-Path',$Path,'-ProgressPath',$progressPath,'-ResultPath',$resultPath)
    $line = (@($arguments | ForEach-Object { ConvertTo-Qwen36Argument ([string]$_) }) -join ' ')
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    $process = $null
    $processExit = -999
    $launchFailure = ''
    $lastProgress = $null
    $lastProgressAt = $null
    $spinner = @('|','/','-','\')
    $tick = 0

    Write-Host ''
    Write-Host ('Starting isolated hash worker: {0}' -f $Label) -ForegroundColor Cyan
    Write-Host 'Only the worker owns the large-file stream and hash buffer. LocalAI remains the supervising controller.' -ForegroundColor DarkGray
    try {
        $process = Start-Process -FilePath $powerShellExe -ArgumentList $line -WorkingDirectory (Split-Path -Parent $WorkerScriptPath) -PassThru -WindowStyle Hidden -RedirectStandardOutput $stdoutPath -RedirectStandardError $stderrPath
        try { $process.PriorityClass = [System.Diagnostics.ProcessPriorityClass]::BelowNormal } catch { }
        while (-not $process.WaitForExit(1000)) {
            $tick++
            if (Test-Path -LiteralPath $progressPath -PathType Leaf) {
                try {
                    $candidate = Get-Content -LiteralPath $progressPath -Raw -Encoding UTF8 | ConvertFrom-Json
                    if ($null -ne $candidate -and [string]$candidate.Status -eq 'Running') {
                        $lastProgress = $candidate
                        $lastProgressAt = Get-Date
                    }
                } catch { }
            }
            $frame = $spinner[$tick % $spinner.Count]
            if ($null -ne $lastProgress) {
                $age = 999
                if ($null -ne $lastProgressAt) { $age = [Math]::Max(0,((Get-Date)-$lastProgressAt).TotalSeconds) }
                $percent = [int]$lastProgress.PercentComplete
                $status = ('{0}% | {1:N2}/{2:N2} GiB | {3:N1} MiB/s | elapsed {4}' -f $percent,([Int64]$lastProgress.BytesRead/1GB),([Int64]$lastProgress.TotalBytes/1GB),[double]$lastProgress.RateMiBPerSecond,$watch.Elapsed.ToString('hh\:mm\:ss'))
                if ($null -ne $lastProgress.EtaSeconds) { $status += (' | ETA {0}' -f ([TimeSpan]::FromSeconds([double]$lastProgress.EtaSeconds).ToString('hh\:mm\:ss'))) }
                if ($age -gt 4) { $status += (' | worker heartbeat delayed {0:N0}s {1}' -f $age,$frame) }
                Write-Progress -Activity $Label -Status $status -PercentComplete ([Math]::Min(99,[Math]::Max(0,$percent)))
            } else {
                Write-Progress -Activity $Label -Status ('Waiting for isolated worker {0} | elapsed {1}' -f $frame,$watch.Elapsed.ToString('hh\:mm\:ss'))
            }
        }
        $process.WaitForExit()
        $processExit = [int]$process.ExitCode
        $watch.Stop()
        Write-Progress -Activity $Label -Completed
    } catch {
        $launchFailure = $_.Exception.Message
        $watch.Stop()
        try { Write-Progress -Activity $Label -Completed } catch { }
    }

    $stdout = ''; $stderr = ''
    if (Test-Path -LiteralPath $stdoutPath -PathType Leaf) {
        try { $stdout = Get-Content -LiteralPath $stdoutPath -Raw -Encoding UTF8 } catch { }
        Remove-Item -LiteralPath $stdoutPath -Force -ErrorAction SilentlyContinue
    }
    if (Test-Path -LiteralPath $stderrPath -PathType Leaf) {
        try { $stderr = Get-Content -LiteralPath $stderrPath -Raw -Encoding UTF8 } catch { }
        Remove-Item -LiteralPath $stderrPath -Force -ErrorAction SilentlyContinue
    }

    $workerResult = $null
    if (Test-Path -LiteralPath $resultPath -PathType Leaf) {
        try { $workerResult = Get-Content -LiteralPath $resultPath -Raw -Encoding UTF8 | ConvertFrom-Json } catch { }
    }
    $systemAfter = $null
    try { $systemAfter = Get-Qwen36SystemSnapshot } catch { }
    $inputInfo = Get-Item -LiteralPath $Path -ErrorAction SilentlyContinue
    $parentRecord = [pscustomobject]@{
        SchemaVersion=1
        RunId=$id
        Status=$(if($processExit -eq 0 -and $null -ne $workerResult -and [string]$workerResult.Status -eq 'Completed'){'Completed'}else{'Failed'})
        Label=$Label
        InputPath=$Path
        InputBytes=$(if($inputInfo){[Int64]$inputInfo.Length}else{$null})
        WorkerScript=$WorkerScriptPath
        WorkerExecutable=$powerShellExe
        WorkerProcessId=$(if($process){[int]$process.Id}else{$null})
        WorkerExitCode=$processExit
        LaunchFailure=$launchFailure
        ElapsedSeconds=$watch.Elapsed.TotalSeconds
        ProgressPath=$progressPath
        WorkerResultPath=$resultPath
        WorkerStdOut=$stdout
        WorkerStdErr=$stderr
        WorkerResult=$workerResult
        ControllerSystemBefore=$systemBefore
        ControllerSystemAfter=$systemAfter
        RecordedAt=(Get-Date).ToString('o')
        CleanupScope='Only the isolated hash worker is owned by this operation. No inference server or system-wide cache is stopped or purged.'
    }
    Write-Qwen36Json -Record $parentRecord -Path $parentRecordPath

    if ([string]$parentRecord.Status -ne 'Completed') {
        Write-Host ('Isolated hash worker failed with exit code {0}. LocalAI controller remains active.' -f $processExit) -ForegroundColor Red
        Write-Host ('Worker result: {0}' -f $resultPath) -ForegroundColor Yellow
        Write-Host ('Supervisor record: {0}' -f $parentRecordPath) -ForegroundColor Yellow
        if (-not [string]::IsNullOrWhiteSpace($launchFailure)) { throw ('Could not run isolated hash worker: '+$launchFailure+'; supervisor record: '+$parentRecordPath) }
        throw ('Isolated hash worker failed (exit '+$processExit+'). No inference process or system-wide cache was terminated. Supervisor record: '+$parentRecordPath)
    }

    Write-Host ('Isolated model hash completed in {0}; worker process exited and released its process-local memory.' -f $watch.Elapsed.ToString('hh\:mm\:ss')) -ForegroundColor Green
    Write-Host ('Hash worker evidence: {0}' -f $resultPath) -ForegroundColor DarkGray
    Write-Host ('Hash supervisor evidence: {0}' -f $parentRecordPath) -ForegroundColor DarkGray
    return [pscustomobject]@{
        ActualSha256=[string]$workerResult.ActualSha256
        WorkerProcessId=[int]$process.Id
        WorkerResultPath=$resultPath
        SupervisorRecordPath=$parentRecordPath
        SystemBefore=$systemBefore
        SystemAfter=$systemAfter
    }
}

function Get-Qwen36PortListenerInfo {
    param([int]$Port = 8081)
    $records = New-Object System.Collections.ArrayList
    $connections = @()
    try { $connections = @(Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction Stop) } catch { }
    foreach ($connection in $connections) {
        $processId = [int]$connection.OwningProcess
        $processInfo = $null
        if ($processId -gt 0) {
            try { $processInfo = Get-CimInstance Win32_Process -Filter ('ProcessId = '+$processId) -ErrorAction Stop } catch { }
        }
        [void]$records.Add([pscustomobject]@{
            Port=$Port
            ProcessId=$processId
            Executable=$(if($processInfo){[string]$processInfo.ExecutablePath}else{''})
            CommandLine=$(if($processInfo){[string]$processInfo.CommandLine}else{''})
            OwnerKnown=($null -ne $processInfo)
        })
    }

    # Fallback only confirms that a listener exists; it does not guess its owner.
    if ($records.Count -eq 0) {
        $client = New-Object System.Net.Sockets.TcpClient
        try {
            $async = $client.BeginConnect('127.0.0.1',$Port,$null,$null)
            if ($async.AsyncWaitHandle.WaitOne(300)) {
                try {
                    $client.EndConnect($async)
                    [void]$records.Add([pscustomobject]@{Port=$Port;ProcessId=0;Executable='';CommandLine='';OwnerKnown=$false})
                } catch { }
            }
        } catch { }
        finally { $client.Close() }
    }
    return @($records.ToArray())
}

function Format-Qwen36PortListenerInfo {
    param([object[]]$Listeners)
    $parts = @()
    foreach ($listener in @($Listeners)) {
        if ([int]$listener.ProcessId -gt 0) {
            $exeName = 'executable unavailable'
            if (-not [string]::IsNullOrWhiteSpace([string]$listener.Executable)) {
                $exeName = [System.IO.Path]::GetFileName([string]$listener.Executable)
            }
            $parts += ('PID {0} ({1})' -f [int]$listener.ProcessId,$exeName)
        } else {
            $parts += 'listener detected; owning PID unavailable'
        }
    }
    return ($parts -join '; ')
}

function Test-Qwen36PortListening {
    param([int]$Port = 8081)
    return (@(Get-Qwen36PortListenerInfo -Port $Port).Count -gt 0)
}

function Get-Qwen36Runtime {
    param($Model,[string]$RuntimeId = 'RustingStrata-1.8.8-Vulkan')
    $matches = @($Model.RuntimeCandidates | Where-Object { [string]$_.RuntimeId -eq $RuntimeId })
    if ($matches.Count -ne 1) { throw ('Registry must contain exactly one runtime candidate: ' + $RuntimeId) }
    return $matches[0]
}
function Invoke-Qwen36Cli {
    param([string]$Executable,[string[]]$Arguments,[string]$ModelId,[string]$ModelPath,[string]$ModelHash,[string]$RuntimeHash,[string]$Label,[string]$RunRoot,[int]$CooldownSeconds = 30,[string]$RuntimeId = 'RustingStrata-1.8.8-Vulkan',[hashtable]$EnvironmentVariables = @{})
    $folder = Join-Path $RunRoot (Get-Date -Format 'yyyy-MM-dd')
    if (-not (Test-Path -LiteralPath $folder -PathType Container)) { New-Item -ItemType Directory -Path $folder -Force | Out-Null }
    $id = (Get-Date -Format 'yyyyMMdd_HHmmss_fff') + '_' + [Guid]::NewGuid().ToString('N').Substring(0,8)
    $out = Join-Path $folder ($id + '.stdout.log'); $err = Join-Path $folder ($id + '.stderr.log')
    $line = (@($Arguments | ForEach-Object { ConvertTo-Qwen36Argument ([string]$_) }) -join ' ')
    $environmentNames = @('STRATA_VERBOSE','STRATA_NO_UPDATE_CHECK') + @($EnvironmentVariables.Keys)
    $oldEnvironment = @{}
    foreach ($name in @($environmentNames | Select-Object -Unique)) { $oldEnvironment[$name] = [Environment]::GetEnvironmentVariable([string]$name,[EnvironmentVariableTarget]::Process) }
    $exit = -999; $failure = ''; $started = (Get-Date).ToString('o'); $process = $null
    $waitWatch = [System.Diagnostics.Stopwatch]::StartNew()
    $spinner = @('|','/','-','\')
    try {
        Write-Host ''
        Write-Host ('Starting external runtime phase: {0}' -f $Label) -ForegroundColor Cyan
        Write-Host 'Progress is indeterminate while the runtime performs its own Vulkan/model check; elapsed time and activity heartbeat will remain visible.' -ForegroundColor DarkGray
        [Environment]::SetEnvironmentVariable('STRATA_VERBOSE','1',[EnvironmentVariableTarget]::Process)
        [Environment]::SetEnvironmentVariable('STRATA_NO_UPDATE_CHECK','1',[EnvironmentVariableTarget]::Process)
        foreach ($key in $EnvironmentVariables.Keys) { [Environment]::SetEnvironmentVariable([string]$key,[string]$EnvironmentVariables[$key],[EnvironmentVariableTarget]::Process) }
        $process = Start-Process -FilePath $Executable -ArgumentList $line -WorkingDirectory (Split-Path -Parent $Executable) -PassThru -RedirectStandardOutput $out -RedirectStandardError $err
        try { $process.PriorityClass = [System.Diagnostics.ProcessPriorityClass]::BelowNormal } catch { }
        $tick = 0
        while (-not $process.WaitForExit(1000)) {
            $frame = $spinner[$tick % $spinner.Count]
            $status = ('Still running {0} | elapsed {1} | waiting for child process' -f $frame,$waitWatch.Elapsed.ToString('hh\:mm\:ss'))
            Write-Progress -Activity $Label -Status $status
            $tick++
        }
        $process.WaitForExit()
        $waitWatch.Stop()
        Write-Progress -Activity $Label -Completed
        $exit = [int]$process.ExitCode
        Write-Host ('External runtime phase finished after {0}; exit code {1}.' -f $waitWatch.Elapsed.ToString('hh\:mm\:ss'),$exit) -ForegroundColor $(if($exit -eq 0){'Green'}else{'Yellow'})
    } catch {
        $failure = $_.Exception.Message
        $waitWatch.Stop()
        try { Write-Progress -Activity $Label -Completed } catch { }
    }
    finally {
        foreach ($name in @($oldEnvironment.Keys)) { [Environment]::SetEnvironmentVariable([string]$name,$oldEnvironment[$name],[EnvironmentVariableTarget]::Process) }
    }
    $stdout = ''; $stderr = ''
    if (Test-Path -LiteralPath $out -PathType Leaf) { $stdout = [System.IO.File]::ReadAllText($out,[System.Text.Encoding]::UTF8) }
    if (Test-Path -LiteralPath $err -PathType Leaf) { $stderr = [System.IO.File]::ReadAllText($err,[System.Text.Encoding]::UTF8) }
    $record = [pscustomobject]@{SchemaVersion=1;RunId=$id;Label=$Label;ModelId=$ModelId;RuntimeId=$RuntimeId;RuntimeEnvironment=$EnvironmentVariables;ModelPath=$ModelPath;ModelSha256=$ModelHash;Executable=$Executable;RuntimeSha256=$RuntimeHash;Arguments=@($Arguments);CommandLine=($Executable+' '+$line);StartedAt=$started;EndedAt=(Get-Date).ToString('o');ExitCode=$exit;ProcessId=$(if($process){[Int64]$process.Id}else{$null});EvidenceStatus='Complete';EvidenceError='';ProcessError=$failure;StdOut=$stdout;StdErr=$stderr;StdOutPath=$out;StdErrPath=$err;System=(Get-Qwen36SystemSnapshot);CooldownSeconds=$CooldownSeconds;TemperatureMeasured=$false;ExternalPhaseElapsedSeconds=$waitWatch.Elapsed.TotalSeconds;Note='Technical runtime evidence only; no semantic/model-role score.'}
    $json = Join-Path $folder ($id + '.json')
    Write-Qwen36Json -Record $record -Path $json
    @('RunId: '+$id,'Label: '+$Label,'Runtime: '+$RuntimeId,'Model: '+$ModelId,'ModelSHA256: '+$ModelHash,'RuntimeSHA256: '+$RuntimeHash,'RuntimeEnvironment: '+(ConvertTo-Json -InputObject $EnvironmentVariables -Compress -Depth 4),'ExitCode: '+$exit,'ProcessError: '+$failure,'ExternalPhaseElapsedSeconds: '+$record.ExternalPhaseElapsedSeconds,'Command: '+$record.CommandLine,'','--- STDOUT ---',$stdout,'','--- STDERR ---',$stderr,'JSON: '+$json) | Set-Content -LiteralPath (Join-Path $folder ($id+'.txt')) -Encoding UTF8
    Write-Host ('Evidence JSON: {0}' -f $json) -ForegroundColor DarkGray
    if ($CooldownSeconds -gt 0) { Write-Host ('Idle cooldown: {0}s' -f $CooldownSeconds) -ForegroundColor DarkGray; Start-Sleep -Seconds $CooldownSeconds }
    return [pscustomobject]@{Record=$record;ExitCode=$exit;JsonPath=$json;EvidenceStatus='Complete';StdOutPath=$out;StdErrPath=$err}
}

function Invoke-Qwen36Preflight {
    param([string]$WorkspaceRoot,$Model,[string]$ModelPath,$Runtime,[string]$RunRoot,[string]$GatePath,[string]$HashWorkerScriptPath)
    $exe = [System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot ([string]$Runtime.ExecutableRelativePath)))
    if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) { throw ('Selected RustingStrata runtime executable is missing. Install/build the selected candidate first: '+$exe) }
    $runtimeId = [string]$Runtime.RuntimeId
    $runtimeVersion = [string]$Runtime.RuntimeVersion
    $runtimeEnvironment = @{}
    if ($Runtime.PSObject.Properties.Name -contains 'RequiredEnvironment') {
        foreach ($entry in @($Runtime.RequiredEnvironment)) {
            if (-not [string]::IsNullOrWhiteSpace([string]$entry.Name)) { $runtimeEnvironment[[string]$entry.Name] = [string]$entry.Value }
        }
    }
    $expectedModel = ([string]$Model.KnownSha256).ToLowerInvariant()
    $expectedRuntime = ([string]$Runtime.ExpectedSha256).ToLowerInvariant()
    $buildManifest = $null
    $buildManifestPath = ''
    if ($Runtime.PSObject.Properties.Name -contains 'BuildManifestRelativePath' -and -not [string]::IsNullOrWhiteSpace([string]$Runtime.BuildManifestRelativePath)) {
        $buildManifestPath = [System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot ([string]$Runtime.BuildManifestRelativePath)))
        if (-not (Test-Path -LiteralPath $buildManifestPath -PathType Leaf)) { throw ('Experimental runtime build manifest is missing: ' + $buildManifestPath) }
        $buildManifest = Get-Content -LiteralPath $buildManifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
        if ([string]$buildManifest.SourceCommit -ne [string]$Runtime.SourceCommit) { throw 'Experimental runtime source commit does not match the registry pin.' }
        if (-not $runtimeEnvironment.ContainsKey('STRATA_VK_GEMMI_SINGLE') -or [string]$buildManifest.RequiredEnvironment.STRATA_VK_GEMMI_SINGLE -ne [string]$runtimeEnvironment['STRATA_VK_GEMMI_SINGLE']) { throw 'Experimental runtime build manifest and registry disagree about the required Vulkan kernel environment.' }
        $expectedRuntime = ([string]$buildManifest.ExecutableSha256).ToLowerInvariant()
    }
    if ($expectedModel -notmatch '^[0-9a-f]{64}$' -or $expectedRuntime -notmatch '^[0-9a-f]{64}$') { throw 'Model/runtime SHA-256 pin or build-manifest hash missing or invalid.' }

    $modelInfo = Get-Item -LiteralPath $ModelPath -ErrorAction Stop
    $systemBefore = Get-Qwen36SystemSnapshot
    $dateFolder = Join-Path $RunRoot (Get-Date -Format 'yyyy-MM-dd')
    if (-not (Test-Path -LiteralPath $dateFolder -PathType Container)) { New-Item -ItemType Directory -Path $dateFolder -Force | Out-Null }
    $preflightId = (Get-Date -Format 'yyyyMMdd_HHmmss_fff') + '_' + [Guid]::NewGuid().ToString('N').Substring(0,8)
    $diagnosticPath = Join-Path $dateFolder ($preflightId + '.preflight.json')
    $preflightRecord = [pscustomobject]@{
        SchemaVersion=1
        RunId=$preflightId
        Status='HashingModel'
        Phase='ModelSha256'
        ModelPath=$ModelPath
        ModelBytes=[Int64]$modelInfo.Length
        ExpectedModelSha256=$expectedModel
        RuntimeId=$runtimeId
        RuntimeExecutable=$exe
        SystemBeforeHash=$systemBefore
        StartedAt=(Get-Date).ToString('o')
        HashMethod='SHA256 over asynchronous sequential FileStream reads; fixed 1 MiB buffer'
        Scope='Integrity verification only; no model weights uploaded and no inference started'
        HashWorkerProcessId=$null
        HashWorkerResultPath=''
        HashSupervisorRecordPath=''
        SystemAfterHashWorker=$null
        ActualModelSha256=''
        ModelHashCompletedAt=''
        ActualRuntimeSha256=''
        RuntimeBytes=[Int64]((Get-Item -LiteralPath $exe).Length)
        RuntimeHashStartedAt=''
        RuntimeHashCompletedAt=''
        RuntimeHashElapsedSeconds=$null
        RuntimeHashMiBPerSecond=$null
        RuntimeProcessId=$null
        RuntimeProcessExitCode=$null
        RuntimeProcessEvidenceStatus=''
        RuntimeProcessEvidencePath=''
        RuntimeProcessStdOutPath=''
        RuntimeProcessStdErrPath=''
        FailurePhase=''
        FailureScriptStack=''
        GateStatus=''
        GateReason=''
        FailureType=''
        Failure=''
        SystemAfterFailure=$null
        CompletedAt=''
    }
    Write-Qwen36Json -Record $preflightRecord -Path $diagnosticPath
    $pendingGate = [pscustomobject]@{
        SchemaVersion=1;Status='PreflightInProgress';Reason='A newer qualification attempt has started.'
        ModelId=[string]$Model.ModelId;ModelPath=$ModelPath;Executable=$exe;RuntimeId=$runtimeId
        StartedAt=$preflightRecord.StartedAt;PreflightDiagnosticPath=$diagnosticPath
    }
    Write-Qwen36Json -Record $pendingGate -Path $GatePath

    Write-Host ''
    Write-Host ('PowerShell process: {0}-bit; OS: {1}-bit' -f $(if($systemBefore.Is64BitPowerShellProcess){64}else{32}),$(if($systemBefore.Is64BitOperatingSystem){64}else{32})) -ForegroundColor DarkGray
    if ($null -ne $systemBefore.FreePhysicalMemoryBytes) {
        Write-Host ('Memory before hash: {0:N2} GiB free physical / {1:N2} GiB total' -f ($systemBefore.FreePhysicalMemoryBytes/1GB),($systemBefore.TotalPhysicalMemoryBytes/1GB)) -ForegroundColor DarkGray
    } else {
        Write-Host 'Memory before hash: OS memory counters unavailable.' -ForegroundColor Yellow
    }
    if ($null -ne $systemBefore.FreeVirtualMemoryBytes) {
        Write-Host ('OS-reported free virtual memory: {0:N2} GiB' -f ($systemBefore.FreeVirtualMemoryBytes/1GB)) -ForegroundColor DarkGray
    }
    if ($null -ne $systemBefore.PowerShellPrivateBytes) {
        Write-Host ('PowerShell private memory: {0:N2} MiB' -f ($systemBefore.PowerShellPrivateBytes/1MB)) -ForegroundColor DarkGray
    }
    Write-Host ('Model integrity scan scope: {0:N2} GiB, one file only: {1}' -f ($modelInfo.Length/1GB),$ModelPath) -ForegroundColor Cyan
    Write-Host 'Hashing uses a fixed 1 MiB buffer and a live progress bar; it does not load the GGUF into RAM.' -ForegroundColor DarkGray

    if ($systemBefore.Is64BitOperatingSystem -and -not $systemBefore.Is64BitPowerShellProcess) {
        $preflightRecord.Status='Blocked'
        $preflightRecord.Phase='ProcessArchitecture'
        $preflightRecord.Failure='A 32-bit PowerShell process was detected on a 64-bit OS.'
        Set-Qwen36RecordProperty -Record $preflightRecord -Name 'CompletedAt' -Value (Get-Date).ToString('o')
        Write-Qwen36Json -Record $preflightRecord -Path $diagnosticPath
        throw ('Preflight stopped before hashing: LocalAI is running under 32-bit PowerShell on a 64-bit OS. Restart the launcher using 64-bit Windows PowerShell. Diagnostic: '+$diagnosticPath)
    }

    Write-Host 'Verifying the pinned Qwen3.6 GGUF SHA-256...' -ForegroundColor Yellow
    try {
        $hashWorkerExecution = Invoke-Qwen36HashWorker -Path $ModelPath -WorkerScriptPath $HashWorkerScriptPath -RunRoot $RunRoot -Label 'Qwen3.6 isolated model SHA-256'
        $actualModel = [string]$hashWorkerExecution.ActualSha256
        Set-Qwen36RecordProperty -Record $preflightRecord -Name 'HashWorkerProcessId' -Value $hashWorkerExecution.WorkerProcessId
        Set-Qwen36RecordProperty -Record $preflightRecord -Name 'HashWorkerResultPath' -Value $hashWorkerExecution.WorkerResultPath
        Set-Qwen36RecordProperty -Record $preflightRecord -Name 'HashSupervisorRecordPath' -Value $hashWorkerExecution.SupervisorRecordPath
        Set-Qwen36RecordProperty -Record $preflightRecord -Name 'SystemAfterHashWorker' -Value $hashWorkerExecution.SystemAfter
    } catch {
        $failureMessage = $_.Exception.Message
        $failureType = $_.Exception.GetType().FullName
        $systemAfter = $null
        try { $systemAfter = Get-Qwen36SystemSnapshot } catch { }
        $preflightRecord.Status='Failed'
        $preflightRecord.Phase='ModelSha256'
        Set-Qwen36RecordProperty -Record $preflightRecord -Name 'FailureType' -Value $failureType
        Set-Qwen36RecordProperty -Record $preflightRecord -Name 'Failure' -Value $failureMessage
        Set-Qwen36RecordProperty -Record $preflightRecord -Name 'SystemAfterFailure' -Value $systemAfter
        $preflightRecord.CompletedAt=(Get-Date).ToString('o')
        try { Write-Qwen36Json -Record $preflightRecord -Path $diagnosticPath } catch { }
        Write-Host ''
        Write-Host ('Model SHA-256 verification failed before Vulkan initialization: {0}' -f $failureMessage) -ForegroundColor Red
        Write-Host ('Diagnostic record: {0}' -f $diagnosticPath) -ForegroundColor Yellow
        throw
    }
    $preflightRecord.Status='ModelHashVerified'
    $preflightRecord.Phase='RuntimeSha256'
    Set-Qwen36RecordProperty -Record $preflightRecord -Name 'ActualModelSha256' -Value $actualModel
    Set-Qwen36RecordProperty -Record $preflightRecord -Name 'ModelHashCompletedAt' -Value (Get-Date).ToString('o')
    Write-Qwen36Json -Record $preflightRecord -Path $diagnosticPath

    if ($actualModel -ne $expectedModel) {
        $bad = [pscustomobject]@{SchemaVersion=1;Status='ModelHashMismatch';ModelPath=$ModelPath;ExpectedSha256=$expectedModel;ActualSha256=$actualModel;CheckedAt=(Get-Date).ToString('o')}
        Write-Qwen36Json -Record $bad -Path $GatePath
        throw 'Qwen3.6 model SHA-256 mismatch. No runtime check or load was started.'
    }

    try {
    $preflightRecord.FailurePhase='RuntimeSha256'
    $runtimeInfo=Get-Item -LiteralPath $exe -ErrorAction Stop
    $runtimeHashWatch=[System.Diagnostics.Stopwatch]::StartNew()
    $preflightRecord.RuntimeHashStartedAt=(Get-Date).ToString('o')
    Write-Qwen36Json -Record $preflightRecord -Path $diagnosticPath
    Write-Host ('RustingStrata executable integrity scan scope: {0:N2} MiB, one file: {1}' -f ($runtimeInfo.Length/1MB),$exe) -ForegroundColor Cyan
    Write-Host 'Verifying the pinned RustingStrata executable SHA-256...' -ForegroundColor Yellow
    $actualRuntime = Get-Qwen36Sha256 -Path $exe -ProgressActivity 'RustingStrata executable SHA-256'
    $runtimeHashWatch.Stop()
    $runtimeHashSeconds=[Math]::Max(0.001,$runtimeHashWatch.Elapsed.TotalSeconds)
    $preflightRecord.RuntimeHashCompletedAt=(Get-Date).ToString('o')
    $preflightRecord.RuntimeHashElapsedSeconds=$runtimeHashWatch.Elapsed.TotalSeconds
    $preflightRecord.RuntimeHashMiBPerSecond=($runtimeInfo.Length/1MB)/$runtimeHashSeconds
    Write-Host ('RustingStrata executable SHA-256 completed in {0}; average {1:N1} MiB/s.' -f $runtimeHashWatch.Elapsed.ToString('c'),$preflightRecord.RuntimeHashMiBPerSecond) -ForegroundColor Green
    if ($actualRuntime -ne $expectedRuntime) {
        $bad = [pscustomobject]@{SchemaVersion=1;Status='RuntimeHashMismatch';Executable=$exe;ExpectedSha256=$expectedRuntime;ActualSha256=$actualRuntime;CheckedAt=(Get-Date).ToString('o')}
        Write-Qwen36Json -Record $bad -Path $GatePath
        throw 'RustingStrata SHA-256 mismatch. No runtime check was started.'
    }
    $preflightRecord.Status='StartingVulkanCheck'
    $preflightRecord.Phase='VulkanModelCheck'
    $preflightRecord.FailurePhase='VulkanModelCheck'
    Set-Qwen36RecordProperty -Record $preflightRecord -Name 'ActualRuntimeSha256' -Value $actualRuntime
    Write-Qwen36Json -Record $preflightRecord -Path $diagnosticPath

    # check initializes Vulkan and checks model SPIR-V/shared-memory needs. It does not upload weights or infer.
    # Backend initialization enforces Vulkan 1.3, subgroup size and required compute features.
    $run = Invoke-Qwen36Cli -Executable $exe -Arguments @('check','--model',$ModelPath,'--backend','vulkan') -ModelId ([string]$Model.ModelId) -ModelPath $ModelPath -ModelHash $actualModel -RuntimeHash $actualRuntime -Label ('RustingStrata Vulkan and no-weight-upload model preflight: '+$runtimeId) -RunRoot $RunRoot -CooldownSeconds 0 -RuntimeId $runtimeId -EnvironmentVariables $runtimeEnvironment
    Set-Qwen36RecordProperty -Record $preflightRecord -Name 'RuntimeProcessId' -Value $run.Record.ProcessId
    Set-Qwen36RecordProperty -Record $preflightRecord -Name 'RuntimeProcessExitCode' -Value $run.ExitCode
    Set-Qwen36RecordProperty -Record $preflightRecord -Name 'RuntimeProcessEvidenceStatus' -Value $run.EvidenceStatus
    Set-Qwen36RecordProperty -Record $preflightRecord -Name 'RuntimeProcessEvidencePath' -Value $run.JsonPath
    Set-Qwen36RecordProperty -Record $preflightRecord -Name 'RuntimeProcessStdOutPath' -Value $run.StdOutPath
    Set-Qwen36RecordProperty -Record $preflightRecord -Name 'RuntimeProcessStdErrPath' -Value $run.StdErrPath
    Write-Qwen36Json -Record $preflightRecord -Path $diagnosticPath
    $diagnostic = [string]$run.Record.StdOut + [Environment]::NewLine + [string]$run.Record.StdErr
    $selected = ''; $detail = ''
    foreach ($line in [regex]::Split($diagnostic,'\r?\n')) {
        if ($line -match '(?i)vulkan device\s+\d+\s*:\s*(.+)$') { $selected = [string]$Matches[1] }
        if ($line -match '(?i)vulkan:\s*(.+)$') { $detail = [string]$Matches[1] }
    }
    $coherent = 'NotReported'
    if ($diagnostic -match '(?i)device-coherent memory\s+yes') { $coherent = 'Yes' }
    elseif ($diagnostic -match '(?i)device-coherent memory\s+no') { $coherent = 'No' }
    $target = ($selected -match '(?i)RX\s*6600M')
    $status = 'ReviewRequired'; $reason = 'RX 6600M and coherent-memory evidence incomplete.'
    if ($run.ExitCode -ne 0) { $status='Failed';$reason='Vulkan initialization or model shared-memory check failed.' }
    elseif ($coherent -eq 'No') { $status='Failed';$reason='AMD device reports no device-coherent memory; mixed host/GPU experts are not qualified.' }
    elseif (-not $target) { $status='ReviewRequired';$reason='Selected Vulkan device could not be confirmed as RX 6600M.' }
    elseif ($coherent -eq 'Yes' -and -not [string]::IsNullOrWhiteSpace($detail)) { $status='Passed';$reason='Vulkan backend and model preflight passed on RX 6600M; device-coherent memory reported yes.' }
    $gate = [pscustomobject]@{
        SchemaVersion=1;QualificationId=$run.Record.RunId;Status=$status;Reason=$reason
        ModelId=[string]$Model.ModelId;ModelPath=$ModelPath;ModelBytes=[Int64]$modelInfo.Length;ModelLastWriteTimeUtc=$modelInfo.LastWriteTimeUtc.ToString('o');ModelSha256=$actualModel
        RuntimeId=$runtimeId;RuntimeVersion=$runtimeVersion;Executable=$exe;RuntimeSha256=$actualRuntime;BuildManifestPath=$buildManifestPath;SourceCommit=$(if($buildManifest){[string]$buildManifest.SourceCommit}else{''});RuntimeEnvironment=$runtimeEnvironment
        Backend='Vulkan';SelectedDeviceLine=$selected;BackendDetailLine=$detail;TargetGpuMatched=$target;DeviceCoherentMemory=$coherent
        VulkanRequirement='Backend enforces Vulkan 1.3; check does not print actual version.'
        SubgroupRequirement='Backend enforces subgroup 32 or fixed64 and required compute features.'
        CheckExitCode=$run.ExitCode;CheckStdOut=[string]$run.Record.StdOut;CheckStdErr=[string]$run.Record.StdErr
        System=(Get-Qwen36SystemSnapshot);CheckedAt=(Get-Date).ToString('o')
        CheckScope='No weight upload or inference. Vulkan backend and model shared-memory preflight only.'
        Note='Technical compatibility gate only; not semantic/model-role qualification.'
    }
    $preflightRecord.Status='Completed'
    $preflightRecord.Phase='Complete'
    Set-Qwen36RecordProperty -Record $preflightRecord -Name 'GateStatus' -Value $status
    Set-Qwen36RecordProperty -Record $preflightRecord -Name 'GateReason' -Value $reason
    $preflightRecord.CompletedAt=(Get-Date).ToString('o')
    Write-Qwen36Json -Record $preflightRecord -Path $diagnosticPath
    $gate | Add-Member -NotePropertyName PreflightDiagnosticPath -NotePropertyValue $diagnosticPath
    Write-Qwen36Json -Record $gate -Path $GatePath
    Write-Host ('Qwen3.6 runtime gate: '+$status) -ForegroundColor Yellow
    Write-Host $reason
    Write-Host ('Gate record: '+$GatePath) -ForegroundColor DarkGray
    Write-Host ('Preflight phase record: '+$diagnosticPath) -ForegroundColor DarkGray
    return $gate
    } catch {
        $failureMessage=$_.Exception.Message
        $failureType=$_.Exception.GetType().FullName
        $failureStack=$_.ScriptStackTrace
        if ($null -ne $runtimeHashWatch) {
            if ($runtimeHashWatch.IsRunning) { $runtimeHashWatch.Stop() }
            $preflightRecord.RuntimeHashElapsedSeconds=$runtimeHashWatch.Elapsed.TotalSeconds
            $preflightRecord.RuntimeHashCompletedAt=(Get-Date).ToString('o')
        }
        $preflightRecord.Status='Failed'
        Set-Qwen36RecordProperty -Record $preflightRecord -Name 'FailureType' -Value $failureType
        Set-Qwen36RecordProperty -Record $preflightRecord -Name 'Failure' -Value $failureMessage
        Set-Qwen36RecordProperty -Record $preflightRecord -Name 'FailureScriptStack' -Value $failureStack
        $systemAfterFailure=$null
        try { $systemAfterFailure=Get-Qwen36SystemSnapshot } catch { }
        Set-Qwen36RecordProperty -Record $preflightRecord -Name 'SystemAfterFailure' -Value $systemAfterFailure
        $preflightRecord.CompletedAt=(Get-Date).ToString('o')
        try { Write-Qwen36Json -Record $preflightRecord -Path $diagnosticPath } catch { }
        $failedGate=[pscustomobject]@{
            SchemaVersion=1;Status='PreflightFailed';Reason=$failureMessage
            ModelId=[string]$Model.ModelId;ModelPath=$ModelPath;Executable=$exe;RuntimeId=$runtimeId
            FailureType=$failureType;Failure=$failureMessage;FailureScriptStack=$failureStack
            PreflightDiagnosticPath=$diagnosticPath;CheckedAt=(Get-Date).ToString('o')
        }
        try { Write-Qwen36Json -Record $failedGate -Path $GatePath } catch { }
        Write-Host ('RustingStrata qualification stopped during {0}: {1}' -f [string]$preflightRecord.FailurePhase,$failureMessage) -ForegroundColor Red
        Write-Host ('Preflight diagnostic: {0}' -f $diagnosticPath) -ForegroundColor Yellow
        throw
    }
}

function Test-Qwen36Gate {
    param([string]$GatePath)
    if (-not (Test-Path -LiteralPath $GatePath -PathType Leaf)) { throw 'No Qwen3.6 gate record. Run option 3 first.' }
    $gate = Get-Content -LiteralPath $GatePath -Raw -Encoding UTF8 | ConvertFrom-Json
    if ([string]$gate.Status -ne 'Passed') { throw ('Qwen3.6 gate is not passed: '+[string]$gate.Status) }
    if (-not (Test-Path -LiteralPath ([string]$gate.ModelPath) -PathType Leaf)) { throw 'Qualified model is missing.' }
    if (-not (Test-Path -LiteralPath ([string]$gate.Executable) -PathType Leaf)) { throw 'Qualified executable is missing.' }
    $file = Get-Item -LiteralPath ([string]$gate.ModelPath)
    if ([Int64]$file.Length -ne [Int64]$gate.ModelBytes -or $file.LastWriteTimeUtc.ToString('o') -ne [string]$gate.ModelLastWriteTimeUtc) { throw 'Model file changed after qualification. Re-run the matching runtime qualification.' }
    if([string]$gate.RuntimeId -ceq 'RustingStrata-1.8.9-Vulkan'){
        $actualModelSha256=Get-Qwen36Sha256 -Path ([string]$gate.ModelPath)
        if($actualModelSha256 -cne [string]$gate.ModelSha256){throw 'Qwen3.6 model SHA-256 changed after qualification. No runtime was started.'}
    }
    if ((Get-Qwen36Sha256 -Path ([string]$gate.Executable)) -cne [string]$gate.RuntimeSha256) { throw 'Runtime file SHA-256 changed after qualification. No runtime was started.' }
    if ($gate.PSObject.Properties.Name -contains 'BuildManifestPath' -and -not [string]::IsNullOrWhiteSpace([string]$gate.BuildManifestPath)) {
        if (-not (Test-Path -LiteralPath ([string]$gate.BuildManifestPath) -PathType Leaf)) { throw 'Experimental build manifest disappeared after qualification.' }
        $manifest = Get-Content -LiteralPath ([string]$gate.BuildManifestPath) -Raw -Encoding UTF8 | ConvertFrom-Json
        if ([string]$manifest.SourceCommit -ne [string]$gate.SourceCommit -or [string]$manifest.ExecutableSha256 -ne [string]$gate.RuntimeSha256) { throw 'Experimental source/build identity changed after qualification. Re-run option 11.' }
    }
    return $gate
}
function Get-Qwen36Ownership {
    param($State)
    $id = [int]$State.ProcessId
    if ($id -le 0) { return [pscustomobject]@{Exists=$false;Owned=$false;Reason='No PID recorded'} }
    $cim = $null
    try { $cim = Get-CimInstance Win32_Process -Filter ('ProcessId = '+$id) -ErrorAction Stop } catch { }
    if ($null -eq $cim) { return [pscustomobject]@{Exists=$false;Owned=$false;Reason='PID absent'} }
    $actualExe = [string]$cim.ExecutablePath
    $expectedExe = [System.IO.Path]::GetFullPath([string]$State.Executable)
    if ([string]::IsNullOrWhiteSpace($actualExe) -or -not [string]::Equals([System.IO.Path]::GetFullPath($actualExe),$expectedExe,[System.StringComparison]::OrdinalIgnoreCase)) { return [pscustomobject]@{Exists=$true;Owned=$false;Reason='Executable mismatch'} }
    $cmd = [string]$cim.CommandLine
    if ($cmd.IndexOf([string]$State.ModelPath,[System.StringComparison]::OrdinalIgnoreCase) -lt 0 -or $cmd.IndexOf('127.0.0.1:8081',[System.StringComparison]::OrdinalIgnoreCase) -lt 0) { return [pscustomobject]@{Exists=$true;Owned=$false;Reason='Model path/port mismatch'} }
    try {
        $p = Get-Process -Id $id -ErrorAction Stop
        $actualStart = $p.StartTime.ToUniversalTime()
        $expectedStart = [DateTime]::Parse([string]$State.ProcessStartTimeUtc).ToUniversalTime()
        if ([Math]::Abs(($actualStart-$expectedStart).TotalSeconds) -gt 2) { return [pscustomobject]@{Exists=$true;Owned=$false;Reason='Process start time mismatch'} }
    } catch { return [pscustomobject]@{Exists=$true;Owned=$false;Reason='Could not verify process start time'} }
    return [pscustomobject]@{Exists=$true;Owned=$true;Reason='PID/executable/model/port/start time match'}
}
function Get-Qwen36Status {
    param([string]$StatePath)
    if (-not (Test-Path -LiteralPath $StatePath -PathType Leaf)) { return [pscustomobject]@{Status='Stopped';Message='No LocalAI-owned server state.'} }
    $state = Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8 | ConvertFrom-Json
    $owner = Get-Qwen36Ownership -State $state
    if (-not $owner.Exists) { return [pscustomobject]@{Status='ExitedUnknownCause';Message='Recorded PID is absent; exit cause is unknown. State/logs preserved.'} }
    if (-not $owner.Owned) { return [pscustomobject]@{Status='PIDIdentityMismatch';Message=$owner.Reason+'; do not stop this PID.'} }
    try {
        $health = Invoke-RestMethod -Uri ([string]$state.ApiBaseUri+'/health') -Method Get -TimeoutSec 4
        return [pscustomobject]@{Status=[string]$state.Status;Message=('Owned process; health='+[string]$health.status+'; waiting='+[string]$health.waiting)}
    } catch { return [pscustomobject]@{Status=[string]$state.Status;Message='Owned PID exists but health endpoint unavailable.'} }
}
function Archive-Qwen36StaleState {
    param([string]$StatePath)
    if (-not (Test-Path -LiteralPath $StatePath -PathType Leaf)) { return }
    $old = Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8 | ConvertFrom-Json
    $owner = Get-Qwen36Ownership -State $old
    if ($owner.Exists) { throw ('Will not archive a state with a live/ambiguous PID: '+$owner.Reason) }
    $archive = $StatePath+'.exited-'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.json'
    Move-Item -LiteralPath $StatePath -Destination $archive
    Write-Host ('Exited/crashed state preserved: '+$archive) -ForegroundColor Yellow
}

function Get-Qwen36OptionalPropertyValue {
    param(
        $InputObject,
        [Parameter(Mandatory=$true)][string]$Name,
        $DefaultValue = $null
    )
    if ($null -eq $InputObject) { return $DefaultValue }
    try {
        $property = $InputObject.PSObject.Properties[$Name]
        if ($null -ne $property) { return $property.Value }
    } catch { }
    if ($InputObject -is [System.Collections.IDictionary]) {
        try {
            if ($InputObject.Contains($Name)) { return $InputObject[$Name] }
        } catch {
            try { return $InputObject[$Name] } catch { }
        }
    }
    return $DefaultValue
}

function Test-Qwen36SmokeResponse {
    param(
        $Response,
        [string]$ExpectedVisibleContent,
        [string]$RequestFailure = ''
    )
    $choicesValue = Get-Qwen36OptionalPropertyValue -InputObject $Response -Name 'choices'
    $choices = @($choicesValue | Select-Object -First 1)
    $message = $null
    $finishReason = ''
    $visibleContent = ''
    $reasoningLength = 0

    if ($choices.Count -eq 1 -and $null -ne $choices[0]) {
        $message = Get-Qwen36OptionalPropertyValue -InputObject $choices[0] -Name 'message'
        $finishReason = [string](Get-Qwen36OptionalPropertyValue -InputObject $choices[0] -Name 'finish_reason' -DefaultValue '')
        if ($null -ne $message) {
            $visibleValue = Get-Qwen36OptionalPropertyValue -InputObject $message -Name 'content' -DefaultValue ''
            if ($null -ne $visibleValue) { $visibleContent = [string]$visibleValue }
            $reasoningValue = Get-Qwen36OptionalPropertyValue -InputObject $message -Name 'reasoning_content' -DefaultValue ''
            if ($null -ne $reasoningValue) { $reasoningLength = ([string]$reasoningValue).Length }
        }
    }

    $passed = $false
    $failureReason = ''
    if (-not [string]::IsNullOrWhiteSpace($RequestFailure)) {
        $failureReason = 'Request failed: ' + $RequestFailure
    } elseif ($null -eq $message) {
        $failureReason = 'No assistant message was returned.'
    } elseif ($finishReason -ne 'stop') {
        $failureReason = ('Incomplete/abnormal finish_reason: ' + $finishReason)
    } elseif ($visibleContent.Trim() -cne $ExpectedVisibleContent) {
        $failureReason = ('Visible content mismatch. Expected exact marker; received ' + $visibleContent.Length + ' characters.')
    } else {
        $passed = $true
    }

    return [pscustomobject]@{
        Passed = [bool]$passed
        Failure = $failureReason
        FinishReason = $finishReason
        VisibleContent = $visibleContent
        VisibleContentLength = $visibleContent.Length
        ReasoningContentLength = $reasoningLength
        Response = $Response
    }
}


function Test-Qwen36QualifiedSmokeRecord {
    param([string]$SmokeRecordPath,$Gate,[string]$ExpectedApiModelId,[switch]$WaiveHistoricalEnvironmentMatch)
    $errors=New-Object System.Collections.ArrayList
    if(-not(Test-Path -LiteralPath $SmokeRecordPath -PathType Leaf)){
        [void]$errors.Add('QualifiedSmokeRecordMissing')
        return [pscustomobject]@{Passed=$false;Errors=@($errors.ToArray());Record=$null}
    }
    try{$smoke=Get-Content -LiteralPath $SmokeRecordPath -Raw -Encoding UTF8|ConvertFrom-Json}
    catch{
        [void]$errors.Add('QualifiedSmokeRecordUnreadable')
        return [pscustomobject]@{Passed=$false;Errors=@($errors.ToArray());Record=$null}
    }
    if([string]$smoke.SmokeStatus -cne 'Passed' -or [int]$smoke.RepetitionCount -ne 3){[void]$errors.Add('SmokeStatusOrRepetitionCountMismatch')}
    if([string]$smoke.ModelId -cne [string]$Gate.ModelId -or [string]$smoke.ModelSha256 -cne [string]$Gate.ModelSha256){[void]$errors.Add('SmokeModelIdentityMismatch')}
    if([string]$smoke.RuntimeId -cne [string]$Gate.RuntimeId -or [string]$smoke.RuntimeSha256 -cne [string]$Gate.RuntimeSha256){[void]$errors.Add('SmokeRuntimeIdentityMismatch')}
    if([string]$smoke.ApiModelId -cne $ExpectedApiModelId){[void]$errors.Add('SmokeApiModelIdentityMismatch')}
    if([string]$smoke.ApiBaseUri -cne 'http://127.0.0.1:8081' -or [string]::IsNullOrWhiteSpace([string]$smoke.RunId)){[void]$errors.Add('SmokeRunOrApiEndpointMissing')}
    if([string]$smoke.ExpectedVisibleContent -cne 'QWEN36_RUNTIME_OK'){[void]$errors.Add('SmokeExpectedMarkerMismatch')}
    $request=Get-Qwen36OptionalPropertyValue -InputObject $smoke -Name 'Request'
    $messages=@(Get-Qwen36OptionalPropertyValue -InputObject $request -Name 'messages' -Default @())
    if([string](Get-Qwen36OptionalPropertyValue -InputObject $request -Name 'model' -Default '') -cne $ExpectedApiModelId -or
       [int](Get-Qwen36OptionalPropertyValue -InputObject $request -Name 'max_tokens' -Default 0) -ne 96 -or
       (Get-Qwen36OptionalPropertyValue -InputObject $request -Name 'stream' -Default $true) -ne $false -or
       (Get-Qwen36OptionalPropertyValue -InputObject $request -Name 'enable_thinking' -Default $true) -ne $false -or
       [string](Get-Qwen36OptionalPropertyValue -InputObject $request -Name 'reasoning_effort' -Default '') -cne 'off' -or
       [double](Get-Qwen36OptionalPropertyValue -InputObject $request -Name 'temperature' -Default -1) -ne 0 -or
       $messages.Count -ne 1 -or
       [string](Get-Qwen36OptionalPropertyValue -InputObject $messages[0] -Name 'role' -Default '') -cne 'user' -or
       [string](Get-Qwen36OptionalPropertyValue -InputObject $messages[0] -Name 'content' -Default '') -cne 'Reply with exactly the text QWEN36_RUNTIME_OK.'){
        [void]$errors.Add('SmokeRequestContractMismatch')
    }
    $repetitions=@($smoke.Repetitions)
    if($repetitions.Count -ne 3){[void]$errors.Add('SmokeRepetitionsArrayCountMismatch')}
    foreach($repetition in $repetitions){
        $response=Get-Qwen36OptionalPropertyValue -InputObject $repetition -Name 'Response'
        $choices=@(Get-Qwen36OptionalPropertyValue -InputObject $response -Name 'choices' -Default @())
        $choice=$null;if($choices.Count -eq 1){$choice=$choices[0]}
        $responseMessage=Get-Qwen36OptionalPropertyValue -InputObject $choice -Name 'message'
        $rawVisible=[string](Get-Qwen36OptionalPropertyValue -InputObject $responseMessage -Name 'content' -Default '')
        $rawFinish=[string](Get-Qwen36OptionalPropertyValue -InputObject $choice -Name 'finish_reason' -Default '')
        if($repetition.Passed -ne $true -or [string]$repetition.FinishReason -cne 'stop' -or [string]$repetition.VisibleContent -cne 'QWEN36_RUNTIME_OK' -or
           $choices.Count -ne 1 -or $rawFinish -cne 'stop' -or $rawVisible -cne 'QWEN36_RUNTIME_OK'){
            [void]$errors.Add(('SmokeRepetitionFailed: '+[string]$repetition.Repetition))
        }
    }
    $currentSystem=Get-Qwen36SystemSnapshot
    if($WaiveHistoricalEnvironmentMatch){
        if([string]$smoke.RunId -cne (Get-Qwen36AcceptedTechnicalSmokeRunId)){[void]$errors.Add('HistoricalEnvironmentWaiverNotAuthorizedForSmokeRunId')}
        foreach($field in @('ComputerName','OsCaption','OsVersion','PowerShellVersion')){if([string]::IsNullOrWhiteSpace([string]$currentSystem.$field)){[void]$errors.Add(('CurrentEnvironmentSnapshotIncomplete: '+$field))}}
        if(@($currentSystem.GpuNames).Count -lt 1 -or @($currentSystem.GpuDriverVersions).Count -lt 1){[void]$errors.Add('CurrentEnvironmentGpuSnapshotIncomplete')}
    }else{
        foreach($field in @('ComputerName','OsCaption','OsVersion','GpuNames','GpuDriverVersions','Is64BitOperatingSystem','Is64BitPowerShellProcess','PowerShellVersion')){
            $expected=$null
            if($null -ne $smoke.System){$expected=$smoke.System.$field}
            if((ConvertTo-Json -InputObject $currentSystem.$field -Depth 12 -Compress) -cne (ConvertTo-Json -InputObject $expected -Depth 12 -Compress)){[void]$errors.Add(('TechnicalSmokeEnvironmentChanged: '+$field))}
        }
    }
    return [pscustomobject]@{Passed=($errors.Count -eq 0);Errors=@($errors.ToArray());Record=$smoke;CurrentSystem=$currentSystem;HistoricalEnvironmentComparisonWaived=[bool]$WaiveHistoricalEnvironmentMatch}
}

function Start-Qwen36Server {
    param([string]$GatePath,[string]$StatePath,[string]$RunRoot,[int]$ContextTokens=4096,[string]$QualifiedSmokeRecordPath='',[switch]$WaiveHistoricalEnvironmentMatch)
    $gate = Test-Qwen36Gate -GatePath $GatePath
    if($ContextTokens -lt 1024 -or $ContextTokens -gt 4096){throw 'Qwen3.6 semantic context must be within the locally validated 1024..4096 range. A larger context requires a separate technical qualification.'}
    if([string]$gate.RuntimeId -ceq 'RustingStrata-1.8.9-Vulkan'){
        if(-not $WaiveHistoricalEnvironmentMatch -or [string]::IsNullOrWhiteSpace($QualifiedSmokeRecordPath)){throw 'RustingStrata 1.8.9 requires the accepted reused smoke record. New inference fallback is disabled for this target.'}
        if([System.IO.Path]::GetFileName($QualifiedSmokeRecordPath) -cne ((Get-Qwen36AcceptedTechnicalSmokeRunId)+'.api-smoke.json')){throw 'RustingStrata 1.8.9 received a smoke file other than the accepted RunId.'}
    }elseif($WaiveHistoricalEnvironmentMatch){throw 'Historical environment comparison waiver is valid only for RustingStrata 1.8.9.'}
    if (Test-Path -LiteralPath $StatePath -PathType Leaf) {
        $old = Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8 | ConvertFrom-Json
        $owner = Get-Qwen36Ownership -State $old
        if ($owner.Exists) { throw ('Qwen3.6 state has a live/ambiguous PID: '+$owner.Reason) }
        Archive-Qwen36StaleState -StatePath $StatePath
    }
    $portListeners = @(Get-Qwen36PortListenerInfo -Port 8081)
    if ($portListeners.Count -gt 0) {
        $listenerSummary = Format-Qwen36PortListenerInfo -Listeners $portListeners
        throw ('Port 8081 is occupied by {0}. No process was stopped.' -f $listenerSummary)
    }

    $folder = Join-Path $RunRoot (Get-Date -Format 'yyyy-MM-dd')
    if (-not (Test-Path -LiteralPath $folder -PathType Container)) { New-Item -ItemType Directory -Path $folder -Force | Out-Null }
    $id = (Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
    $stdout = Join-Path $folder ($id+'.server.stdout.log')
    $stderr = Join-Path $folder ($id+'.server.stderr.log')
    $serverArgs = @('serve','--model',[string]$gate.ModelPath,'--gpu','--backend','vulkan','--ctx',[string]$ContextTokens,'--threads','4','--addr','127.0.0.1:8081')
    $line = (@($serverArgs | ForEach-Object { ConvertTo-Qwen36Argument ([string]$_) }) -join ' ')
    $state = [pscustomobject]@{SchemaVersion=1;RunId=$id;Status='LaunchRequested';ModelId=[string]$gate.ModelId;ModelPath=[string]$gate.ModelPath;ModelSha256=[string]$gate.ModelSha256;RuntimeId=[string]$gate.RuntimeId;RuntimeEnvironment=$gate.RuntimeEnvironment;ServerArguments=@($serverArgs);RendererMode='GGUF_DEFAULT_TEMPLATE';JinjaEnabled=$false;ChatTemplateOverride='';Executable=[string]$gate.Executable;RuntimeSha256=[string]$gate.RuntimeSha256;ApiBaseUri='http://127.0.0.1:8081';Port=8081;ContextTokens=[int]$ContextTokens;ProcessId=0;ProcessStartTimeUtc='';StdOutPath=$stdout;StdErrPath=$stderr;RequestedAt=(Get-Date).ToString('o');ResourceSamples=@();Failure='';ApiModelId='';SmokeStatus='NotRun';SmokeRepetitions=0;SmokeRecordPath='';SmokeEvidenceReused=$false;SmokeEvidenceRunId='';LastHealthStatus='NotChecked';StoppedAt='';StopPhase='NotStarted';StopFailurePhase='';StopFailure='';UnloadStatus='NotAttempted';UnloadResponse=$null;ProcessStopMethod='';StopUpdatedAt='';StopMessage=''}
    Set-Qwen36RecordProperty -Record $state -Name 'System' -Value (Get-Qwen36SystemSnapshot)
    Set-Qwen36RecordProperty -Record $state -Name 'LiveApiProps' -Value $null
    Set-Qwen36RecordProperty -Record $state -Name 'ApiContextTokens' -Value 0
    Set-Qwen36RecordProperty -Record $state -Name 'ApiSlots' -Value 0
    Set-Qwen36RecordProperty -Record $state -Name 'RuntimeBuildInfo' -Value $null
    Set-Qwen36RecordProperty -Record $state -Name 'ProcessGoneVerified' -Value $false
    Set-Qwen36RecordProperty -Record $state -Name 'PortFreeVerified' -Value $false
    Set-Qwen36RecordProperty -Record $state -Name 'HistoricalEnvironmentComparisonWaived' -Value $false
    Write-Qwen36Json -Record $state -Path $StatePath
    $runtimeEnvironment = @{}
    if ($gate.PSObject.Properties.Name -contains 'RuntimeEnvironment' -and $null -ne $gate.RuntimeEnvironment) {
        foreach ($property in $gate.RuntimeEnvironment.PSObject.Properties) { $runtimeEnvironment[$property.Name] = [string]$property.Value }
    }
    $environmentNames = @('STRATA_VERBOSE','STRATA_NO_UPDATE_CHECK') + @($runtimeEnvironment.Keys)
    $oldEnvironment = @{}
    foreach ($name in @($environmentNames | Select-Object -Unique)) { $oldEnvironment[$name] = [Environment]::GetEnvironmentVariable([string]$name,[EnvironmentVariableTarget]::Process) }
    try {
        [Environment]::SetEnvironmentVariable('STRATA_VERBOSE','1',[EnvironmentVariableTarget]::Process)
        [Environment]::SetEnvironmentVariable('STRATA_NO_UPDATE_CHECK','1',[EnvironmentVariableTarget]::Process)
        foreach ($key in $runtimeEnvironment.Keys) { [Environment]::SetEnvironmentVariable([string]$key,[string]$runtimeEnvironment[$key],[EnvironmentVariableTarget]::Process) }
        $process = Start-Process -FilePath ([string]$gate.Executable) -ArgumentList $line -WorkingDirectory (Split-Path -Parent ([string]$gate.Executable)) -PassThru -RedirectStandardOutput $stdout -RedirectStandardError $stderr
    } catch {
        $state.Status='LaunchFailed';$state.Failure=$_.Exception.Message;Write-Qwen36Json -Record $state -Path $StatePath;throw
    } finally {
        foreach ($name in @($oldEnvironment.Keys)) { [Environment]::SetEnvironmentVariable([string]$name,$oldEnvironment[$name],[EnvironmentVariableTarget]::Process) }
    }
    try { $process.PriorityClass=[System.Diagnostics.ProcessPriorityClass]::BelowNormal } catch { Write-Host 'Could not lower process priority; CPU threads remain capped at four.' -ForegroundColor Yellow }
    Start-Sleep -Seconds 2
    $process.Refresh()
    if ($process.HasExited) { $state.Status='ExitedDuringStartup';$state.Failure='Exit code '+$process.ExitCode;Write-Qwen36Json -Record $state -Path $StatePath;throw $state.Failure }
    $state.ProcessId=[int]$process.Id
    $state.ProcessStartTimeUtc=$process.StartTime.ToUniversalTime().ToString('o')
    $state.Status='Loading'
    Write-Qwen36Json -Record $state -Path $StatePath

    Write-Host 'Loading Qwen3.6; sampling process and host memory while watching /health.' -ForegroundColor Cyan
    Write-Host 'No automatic restart or process termination on timeout.' -ForegroundColor Yellow
    $deadline=(Get-Date).AddMinutes(10);$lastSample=(Get-Date).AddSeconds(-10);$nextNotice=(Get-Date).AddSeconds(30)
    $samples=New-Object System.Collections.ArrayList;$health=$null
    while ((Get-Date) -lt $deadline) {
        $process.Refresh()
        if ($process.HasExited) { break }
        try {
            $health=Invoke-RestMethod -Uri 'http://127.0.0.1:8081/health' -Method Get -TimeoutSec 4
            $state.LastHealthStatus=[string]$health.status
            if ([string]$health.status -eq 'ok') { break }
        } catch { $state.LastHealthStatus='LoadingOrUnavailable' }
        if (((Get-Date)-$lastSample).TotalSeconds -ge 10) {
            try {
                $os=Get-CimInstance Win32_OperatingSystem;$process.Refresh()
                [void]$samples.Add([pscustomobject]@{At=(Get-Date).ToString('o');WorkingSetBytes=[Int64]$process.WorkingSet64;PrivateBytes=[Int64]$process.PrivateMemorySize64;PeakWorkingSetBytes=[Int64]$process.PeakWorkingSet64;FreePhysicalMemoryBytes=([Int64]$os.FreePhysicalMemory*1KB)})
            } catch { }
            $lastSample=Get-Date
        }
        if ((Get-Date) -ge $nextNotice) { Write-Host ('Still loading. PID '+$state.ProcessId+'; health='+$state.LastHealthStatus) -ForegroundColor DarkYellow;$nextNotice=(Get-Date).AddSeconds(30) }
        Start-Sleep -Seconds 5
    }
    $state.ResourceSamples=@($samples.ToArray())
    $process.Refresh()
    if ($process.HasExited) { $state.Status='ExitedDuringLoad';$state.Failure='Exit code '+$process.ExitCode;Write-Qwen36Json -Record $state -Path $StatePath;throw ($state.Failure+'. Logs preserved.') }
    if ($null -eq $health -or [string]$health.status -ne 'ok') { $state.Status='HealthTimeout';$state.Failure='No healthy response within ten minutes. Process state/logs preserved.';Write-Qwen36Json -Record $state -Path $StatePath;throw $state.Failure }

    $modelList=Invoke-RestMethod -Uri 'http://127.0.0.1:8081/v1/models' -Method Get -TimeoutSec 15
    $models=@($modelList.data)
    if ($models.Count -lt 1 -or [string]::IsNullOrWhiteSpace([string]$models[0].id)) { $state.Status='ModelIdentityUnavailable';$state.Failure='/v1/models has no model ID';Write-Qwen36Json -Record $state -Path $StatePath;throw $state.Failure }
    $apiModel=[string]$models[0].id
    if($models.Count -ne 1 -or $apiModel -cne [string]$gate.ModelId){$state.Status='ModelIdentityMismatch';$state.ApiModelId=$apiModel;$state.Failure=('Expected exactly one /v1/models ID equal to '+[string]$gate.ModelId+'; received count='+$models.Count+'; first ID='+$apiModel);Write-Qwen36Json -Record $state -Path $StatePath;throw $state.Failure}

    $props=Invoke-RestMethod -Uri 'http://127.0.0.1:8081/props' -Method Get -TimeoutSec 20
    $propsSettings=Get-Qwen36OptionalPropertyValue -InputObject $props -Name 'default_generation_settings'
    $propsContextValue=Get-Qwen36OptionalPropertyValue -InputObject $propsSettings -Name 'n_ctx'
    $propsContext=0;if($null -ne $propsContextValue){try{$propsContext=[int]$propsContextValue}catch{$propsContext=0}}
    $propsSlotsValue=Get-Qwen36OptionalPropertyValue -InputObject $props -Name 'total_slots'
    $propsSlots=0;if($null -ne $propsSlotsValue){try{$propsSlots=[int]$propsSlotsValue}catch{$propsSlots=0}}
    $buildInfo=Get-Qwen36OptionalPropertyValue -InputObject $props -Name 'build_info'
    $buildInfoText=ConvertTo-Json -InputObject $buildInfo -Depth 20 -Compress
    $propsErrors=New-Object System.Collections.ArrayList
    if($propsContext -ne $ContextTokens){[void]$propsErrors.Add(('Applied context mismatch: expected '+$ContextTokens+'; actual '+$propsContext))}
    if($null -eq $propsSlotsValue -or $propsSlots -ne 1){[void]$propsErrors.Add(('Expected exactly one API slot; actual '+$propsSlots))}
    if($null -eq $buildInfo -or [string]::IsNullOrWhiteSpace([string]$buildInfoText)){[void]$propsErrors.Add('/props build_info is missing')}
    if([string]$gate.RuntimeId -ceq 'RustingStrata-1.8.9-Vulkan' -and $buildInfoText -notmatch '(?<!\d)1\.8\.9(?!\d)'){[void]$propsErrors.Add('/props build_info does not identify RustingStrata 1.8.9')}
    Set-Qwen36RecordProperty -Record $state -Name 'ApiContextTokens' -Value $propsContext
    Set-Qwen36RecordProperty -Record $state -Name 'ApiSlots' -Value $propsSlots
    Set-Qwen36RecordProperty -Record $state -Name 'RuntimeBuildInfo' -Value $buildInfo
    Set-Qwen36RecordProperty -Record $state -Name 'LiveApiProps' -Value $props
    Set-Qwen36RecordProperty -Record $state -Name 'System' -Value (Get-Qwen36SystemSnapshot)
    if($propsErrors.Count -gt 0){$state.Status='RuntimePropsIdentityMismatch';$state.Failure=(@($propsErrors.ToArray()) -join '; ');Write-Qwen36Json -Record $state -Path $StatePath;throw $state.Failure}

    if(-not [string]::IsNullOrWhiteSpace($QualifiedSmokeRecordPath)){
        if($WaiveHistoricalEnvironmentMatch){$qualifiedSmoke=Test-Qwen36QualifiedSmokeRecord -SmokeRecordPath $QualifiedSmokeRecordPath -Gate $gate -ExpectedApiModelId $apiModel -WaiveHistoricalEnvironmentMatch}
        else{$qualifiedSmoke=Test-Qwen36QualifiedSmokeRecord -SmokeRecordPath $QualifiedSmokeRecordPath -Gate $gate -ExpectedApiModelId $apiModel}
        if(-not $qualifiedSmoke.Passed){
            $state.Status='SmokeEvidenceInvalid'
            $state.SmokeStatus='Failed'
            $state.Failure='Previously passed technical smoke could not be reused: '+(@($qualifiedSmoke.Errors)-join '; ')
            Write-Qwen36Json -Record $state -Path $StatePath
            throw $state.Failure
        }
        $state.Status='Running'
        $state.ApiModelId=$apiModel
        $state.SmokeStatus='Passed'
        $state.SmokeRepetitions=3
        $state.SmokeRecordPath=$QualifiedSmokeRecordPath
        $state.SmokeEvidenceReused=$true
        $state.SmokeEvidenceRunId=[string]$qualifiedSmoke.Record.RunId
        $state.HistoricalEnvironmentComparisonWaived=[bool]$WaiveHistoricalEnvironmentMatch
        Set-Qwen36RecordProperty -Record $state -Name 'System' -Value $qualifiedSmoke.CurrentSystem
        $state.LastHealthStatus='ok'
        Write-Qwen36Json -Record $state -Path $StatePath
        Write-Host ('Reused prior three-repetition Qwen3.6 technical smoke evidence: '+[string]$qualifiedSmoke.Record.RunId) -ForegroundColor Green
        Write-Host 'No additional technical smoke generation requests were sent.'
        return $state
    }
    $expectedSmokeText='QWEN36_RUNTIME_OK'
    # Fallback is retained for explicit technical qualification only. The semantic pilot
    # controller always supplies a previously verified smoke record and never enters this block.
    # This is a transport + visible-completion check, not a model-quality benchmark.
    $request=[pscustomobject]@{
        model=$apiModel
        messages=@([pscustomobject]@{role='user';content=('Reply with exactly the text '+$expectedSmokeText+'.')})
        max_tokens=96
        stream=$false
        enable_thinking=$false
        reasoning_effort='off'
        temperature=0
    }
    $smokes=New-Object System.Collections.ArrayList
    $smokePath=Join-Path $folder ($id+'.api-smoke.json')
    $smokeRecord=[pscustomobject]@{
        SchemaVersion=2
        RunId=$id
        ModelId=[string]$gate.ModelId
        ModelPath=[string]$gate.ModelPath
        ModelSha256=[string]$gate.ModelSha256
        RuntimeId=[string]$gate.RuntimeId
        RuntimeEnvironment=$gate.RuntimeEnvironment
        RuntimeSha256=[string]$gate.RuntimeSha256
        ApiBaseUri='http://127.0.0.1:8081'
        ApiModelId=$apiModel
        Request=$request
        ExpectedVisibleContent=$expectedSmokeText
        SmokeStatus='InProgress'
        Repetitions=@()
        RepetitionCount=0
        SemanticScore='NotScored'
        System=(Get-Qwen36SystemSnapshot)
        Note='Technical API smoke only. Each repetition must end normally and return the exact visible assistant content. Thinking is disabled only for this transport/completion probe; role quality is not scored.'
    }
    $state.Status='Running'
    $state.SmokeStatus='InProgress'
    $state.SmokeRepetitions=0
    $state.SmokeRecordPath=$smokePath
    Write-Qwen36Json -Record $smokeRecord -Path $smokePath
    Write-Qwen36Json -Record $state -Path $StatePath

    for ($i=1;$i -le 3;$i++) {
        $response=$null
        $attemptFailure=''
        try {
            $response=Invoke-RestMethod -Uri 'http://127.0.0.1:8081/v1/chat/completions' -Method Post -ContentType 'application/json' -Body ($request|ConvertTo-Json -Depth 10) -TimeoutSec 300
        } catch {
            $attemptFailure=$_.Exception.Message
        }

        $smokeCheck=Test-Qwen36SmokeResponse -Response $response -ExpectedVisibleContent $expectedSmokeText -RequestFailure $attemptFailure
        $passed=[bool]$smokeCheck.Passed

        [void]$smokes.Add([pscustomobject]@{
            Repetition=$i
            Passed=$passed
            FinishReason=[string]$smokeCheck.FinishReason
            VisibleContent=[string]$smokeCheck.VisibleContent
            VisibleContentLength=[int]$smokeCheck.VisibleContentLength
            ReasoningContentLength=[int]$smokeCheck.ReasoningContentLength
            Failure=[string]$smokeCheck.Failure
            Response=$response
            RecordedAt=(Get-Date).ToString('o')
        })
        $smokeRecord.Repetitions=@($smokes.ToArray())
        $smokeRecord.RepetitionCount=$smokes.Count
        $smokeRecord.SmokeStatus=$(if($passed -and $smokes.Count -eq 3){'Passed'}elseif($passed){'InProgress'}else{'Failed'})
        $smokeRecord.System=Get-Qwen36SystemSnapshot
        Write-Qwen36Json -Record $smokeRecord -Path $smokePath

        if (-not $passed) {
            $state.Status='SmokeFailed'
            $state.SmokeStatus='Failed'
            $state.SmokeRepetitions=($i-1)
            $state.SmokeRecordPath=$smokePath
            $state.Failure=('API smoke repetition {0}/3 failed: {1}' -f $i,$failureReason)
            Write-Qwen36Json -Record $state -Path $StatePath
            throw $state.Failure
        }

        $state.SmokeRepetitions=$i
        Write-Qwen36Json -Record $state -Path $StatePath
        Write-Host ('Qwen3.6 visible API completion '+$i+'/3 passed.') -ForegroundColor Green
    }

    $state.Status='Running'
    $state.ApiModelId=$apiModel
    $state.SmokeStatus='Passed'
    $state.SmokeRepetitions=3
    $state.SmokeRecordPath=$smokePath
    $state.LastHealthStatus='ok'
    Write-Qwen36Json -Record $state -Path $StatePath
    Write-Host 'Qwen3.6 healthy at http://127.0.0.1:8081. Model identity and three exact visible API completions passed; semantic role quality remains unscored.' -ForegroundColor Green
    Write-Host ('PID: '+$state.ProcessId+'; model API ID: '+$apiModel+'; smoke evidence: '+$smokePath)
    return $state
}
function Set-Qwen36StopPhase {
    param($State,[string]$StatePath,[string]$Phase,[string]$Message = '')
    $State.StopPhase = $Phase
    $State.StopUpdatedAt = (Get-Date).ToString('o')
    if (-not [string]::IsNullOrWhiteSpace($Message)) { $State.StopMessage = $Message }
    Write-Qwen36Json -Record $State -Path $StatePath
    if ([string]::IsNullOrWhiteSpace($Message)) {
        Write-Host ('Server stop phase: {0}' -f $Phase) -ForegroundColor Cyan
    } else {
        Write-Host ('Server stop phase: {0} | {1}' -f $Phase,$Message) -ForegroundColor Cyan
    }
}

function Invoke-Qwen36ApiUnload {
    param([string]$ApiBaseUri,[int]$TimeoutSeconds = 300)

    # RustingStrata v1.8.8 returns the authoritative unloaded=true acknowledgement
    # from POST /api/unload. After explicit unload, /health reports 503 "no model";
    # "unloaded=true" on /health is the separate auto-unload state. Do not poll for it.
    $health = Invoke-RestMethod -Uri ($ApiBaseUri+'/health') -Method Get -TimeoutSec 5
    if ($null -eq $health -or $null -eq $health.PSObject.Properties['status'] -or [string]$health.status -ne 'ok') {
        throw 'Pre-unload health check did not report status=ok. The model was not unloaded.'
    }
    if ($null -eq $health.PSObject.Properties['waiting']) {
        throw 'Pre-unload health response did not include the waiting count. The model was not unloaded.'
    }
    $waiting = [int]$health.waiting
    if ($waiting -ne 0) {
        throw ('Server reports {0} active or queued API request(s). No unload or process stop was attempted.' -f $waiting)
    }

    Write-Host 'API unload request sent; waiting for RustingStrata to finish the unload response.' -ForegroundColor DarkYellow
    $unload = Invoke-RestMethod -Uri ($ApiBaseUri+'/api/unload') -Method Post -ContentType 'application/json' -Body '{}' -TimeoutSec $TimeoutSeconds
    if ($null -eq $unload -or
        $null -eq $unload.PSObject.Properties['status'] -or
        $null -eq $unload.PSObject.Properties['success'] -or
        $null -eq $unload.PSObject.Properties['unloaded'] -or
        [string]$unload.status -ne 'ok' -or
        -not [bool]$unload.success -or
        -not [bool]$unload.unloaded) {
        throw 'POST /api/unload did not return status=ok, success=true and unloaded=true. The server process was left running.'
    }

    return [pscustomobject]@{
        HealthStatus=[string]$health.status
        Waiting=$waiting
        UnloadStatus=[string]$unload.status
        Success=[bool]$unload.success
        Unloaded=[bool]$unload.unloaded
        Model=$(if($null -ne $unload.PSObject.Properties['model']){$unload.model}else{$null})
        ApiResponse=$unload
        ConfirmedAt=(Get-Date).ToString('o')
    }
}

function Stop-Qwen36Server {
    param([string]$StatePath)
    if (-not (Test-Path -LiteralPath $StatePath -PathType Leaf)) {
        Write-Host 'No Qwen3.6 server state found.'
        return
    }

    $state = $null
    $phase = 'ReadState'
    try {
        $state = Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8 | ConvertFrom-Json
        $state = Initialize-Qwen36ServerState -State $state
        $state.StopFailure = ''
        $state.StopFailurePhase = ''
        $state.UnloadResponse = $null
        $state.UnloadStatus = 'NotAttempted'
        Set-Qwen36StopPhase -State $state -StatePath $StatePath -Phase $phase -Message 'State loaded and normalized.'

        $phase = 'InitialOwnershipCheck'
        Set-Qwen36StopPhase -State $state -StatePath $StatePath -Phase $phase
        $owner = Get-Qwen36Ownership -State $state
        if (-not $owner.Exists) {
            $state.Status = 'ExitedUnknownCause'
            $state.StopMessage = 'Recorded process is absent. Exit cause cannot be established from the saved PID alone.'
            $state.StopPhase = 'ProcessAlreadyExited'
            $state.StopUpdatedAt = (Get-Date).ToString('o')
            $archive = $StatePath+'.exited-unknown-'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.json'
            Write-Qwen36Json -Record $state -Path $archive
            Remove-Item -LiteralPath $StatePath -Force
            Write-Host ('Recorded process has already exited; cause unknown. Evidence: '+$archive) -ForegroundColor Yellow
            return
        }
        if (-not $owner.Owned) {
            throw ('Refusing to stop PID: '+$owner.Reason)
        }

        # If loading never reached a healthy API and no smoke request passed, recovery
        # may terminate only the exact owned process after repeating every ownership check.
        if ([string]$state.Status -in @('Loading','HealthTimeout','ExitedDuringLoad','ModelIdentityUnavailable','ModelIdentityMismatch','SmokeFailed') -and [string]$state.SmokeStatus -ne 'Passed') {
            $phase = 'FailedLoadHealthCheck'
            Set-Qwen36StopPhase -State $state -StatePath $StatePath -Phase $phase -Message 'Checking whether the API ever became healthy.'
            $healthReady = $false
            try {
                $probe = Invoke-RestMethod -Uri ([string]$state.ApiBaseUri+'/health') -Method Get -TimeoutSec 5
                if ($null -ne $probe -and $null -ne $probe.PSObject.Properties['status'] -and [string]$probe.status -eq 'ok') { $healthReady = $true }
            } catch { }

            if (-not $healthReady) {
                $phase = 'FailedLoadOwnershipRecheck'
                Set-Qwen36StopPhase -State $state -StatePath $StatePath -Phase $phase -Message 'API is not healthy; verifying the exact process again before recovery.'
                $owner = Get-Qwen36Ownership -State $state
                if (-not $owner.Exists) {
                    $state.Status = 'ExitedUnknownCause'
                    $state.StopPhase = 'ProcessExitedDuringRecovery'
                    $state.StopMessage = 'Process exited during failed-load recovery; exit cause unknown.'
                    $state.StopUpdatedAt = (Get-Date).ToString('o')
                    $archive = $StatePath+'.exited-unknown-'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.json'
                    Write-Qwen36Json -Record $state -Path $archive
                    Remove-Item -LiteralPath $StatePath -Force
                    Write-Host ('Process already exited during recovery; cause unknown. Evidence: '+$archive) -ForegroundColor Yellow
                    return
                }
                if (-not $owner.Owned) { throw ('PID identity changed. Termination refused: '+$owner.Reason) }

                $phase = 'TerminateOwnedFailedLoadProcess'
                Set-Qwen36StopPhase -State $state -StatePath $StatePath -Phase $phase -Message 'Stopping only the verified Qwen process because its API is not healthy and no smoke test passed.'
                Stop-Process -Id ([int]$state.ProcessId) -Force -ErrorAction Stop
                $stopped = $false
                for ($i=0; $i -lt 20; $i++) {
                    if (-not (Get-Process -Id ([int]$state.ProcessId) -ErrorAction SilentlyContinue)) { $stopped = $true; break }
                    Start-Sleep -Milliseconds 500
                }
                if (-not $stopped) { throw 'Verified failed-load process did not exit within ten seconds; lifecycle state preserved.' }

                $state.Status = 'StoppedAfterFailedLoad'
                $state.StoppedAt = (Get-Date).ToString('o')
                $state.ProcessStopMethod = 'ExactPidForceAfterFailedLoadHealthCheck'
                $state.StopMessage = 'User requested recovery. API was not healthy and no API smoke request had passed.'
                $state.StopPhase = 'Completed'
                $state.StopUpdatedAt = (Get-Date).ToString('o')
                $archive = $StatePath+'.failed-load-stopped-'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.json'
                Write-Qwen36Json -Record $state -Path $archive
                Remove-Item -LiteralPath $StatePath -Force
                Write-Host ('Failed-load process stopped by exact PID after ownership recheck. Evidence: '+$archive) -ForegroundColor Yellow
                return
            }
        }

        $phase = 'PreUnloadHealthCheck'
        Set-Qwen36StopPhase -State $state -StatePath $StatePath -Phase $phase -Message 'Checking health and active request count.'
        $phase = 'ApiUnloadRequest'
        Set-Qwen36StopPhase -State $state -StatePath $StatePath -Phase $phase -Message 'POST /api/unload; the API response is the unload confirmation.'
        $unloadResult = Invoke-Qwen36ApiUnload -ApiBaseUri ([string]$state.ApiBaseUri) -TimeoutSeconds 300
        $state.UnloadStatus = 'Confirmed'
        $state.UnloadResponse = $unloadResult
        $state.LastHealthStatus = 'unloaded'

        $phase = 'UnloadConfirmed'
        Set-Qwen36StopPhase -State $state -StatePath $StatePath -Phase $phase -Message 'RustingStrata confirmed success=true and unloaded=true.'

        $phase = 'PostUnloadOwnershipCheck'
        Set-Qwen36StopPhase -State $state -StatePath $StatePath -Phase $phase -Message 'Rechecking PID, executable, model path, port and process start time.'
        $owner = Get-Qwen36Ownership -State $state
        if (-not $owner.Exists) {
            $state.Status = 'Stopped'
            $state.StoppedAt = (Get-Date).ToString('o')
            $state.StopPhase = 'Completed'
            $state.ProcessStopMethod = 'ProcessExitedAfterApiUnload'
            $state.StopMessage = 'API unload was confirmed; the recorded process was already absent.'
            $state.StopUpdatedAt = (Get-Date).ToString('o')
            Set-Qwen36RecordProperty -Record $state -Name 'ProcessGoneVerified' -Value $true
            $remainingListeners = @(Get-Qwen36PortListenerInfo -Port 8081)
            if($remainingListeners.Count -gt 0){throw ('Port 8081 remains occupied after the recorded process exited: '+(Format-Qwen36PortListenerInfo -Listeners $remainingListeners))}
            Set-Qwen36RecordProperty -Record $state -Name 'PortFreeVerified' -Value $true
            $archive = $StatePath+'.stopped-'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.json'
            Write-Qwen36Json -Record $state -Path $archive
            Remove-Item -LiteralPath $StatePath -Force
            Write-Host ('API unload confirmed; server process had already exited. Evidence: '+$archive) -ForegroundColor Green
            return
        }
        if (-not $owner.Owned) {
            throw ('Process identity changed after model unload. Server stop refused: '+$owner.Reason)
        }

        # v1.8.8 exposes model unload, not a server-shutdown route. On Windows,
        # Ctrl+C is documented as immediate (no request drain). Since /api/unload
        # replies only after active requests finish and the model is freed, terminate
        # only the exact verified server PID after that positive acknowledgement.
        $phase = 'TerminateOwnedServerAfterUnload'
        Set-Qwen36StopPhase -State $state -StatePath $StatePath -Phase $phase -Message 'Model is unloaded and requests are complete; terminating the exact verified server PID.'
        Stop-Process -Id ([int]$state.ProcessId) -Force -ErrorAction Stop
        $stopped = $false
        for ($i=0; $i -lt 20; $i++) {
            if (-not (Get-Process -Id ([int]$state.ProcessId) -ErrorAction SilentlyContinue)) { $stopped = $true; break }
            Start-Sleep -Milliseconds 500
        }
        if (-not $stopped) { throw 'Verified server process did not exit within ten seconds after confirmed model unload; state preserved.' }
        $ownerAfterStop=Get-Qwen36Ownership -State $state
        if($ownerAfterStop.Exists){throw ('Recorded PID still exists or was reused after stop; stopped evidence not written: '+$ownerAfterStop.Reason)}
        Set-Qwen36RecordProperty -Record $state -Name 'ProcessGoneVerified' -Value $true
        $remainingListeners = @(Get-Qwen36PortListenerInfo -Port 8081)
        if($remainingListeners.Count -gt 0){throw ('Port 8081 remains occupied after stopping the exact Qwen PID: '+(Format-Qwen36PortListenerInfo -Listeners $remainingListeners))}
        Set-Qwen36RecordProperty -Record $state -Name 'PortFreeVerified' -Value $true
        Set-Qwen36RecordProperty -Record $state -Name 'System' -Value (Get-Qwen36SystemSnapshot)

        $state.Status = 'Stopped'
        $state.StoppedAt = (Get-Date).ToString('o')
        $state.ProcessStopMethod = 'ExactPidForceAfterApiUnload'
        $state.LastHealthStatus = 'unloaded'
        $state.StopPhase = 'Completed'
        $state.StopUpdatedAt = (Get-Date).ToString('o')
        $state.StopMessage = 'RustingStrata confirmed model unload; the exact server process was then stopped.'
        $archive = $StatePath+'.stopped-'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.json'
        Write-Qwen36Json -Record $state -Path $archive
        Remove-Item -LiteralPath $StatePath -Force
        Write-Host ('Qwen3.6 API unload confirmed; verified server process stopped. Evidence: '+$archive) -ForegroundColor Green
    } catch {
        if ($null -ne $state) {
            try {
                $state.StopFailurePhase = $phase
                $state.StopFailure = $_.Exception.Message
                $state.StopPhase = 'Failed'
                $state.StopUpdatedAt = (Get-Date).ToString('o')
                Write-Qwen36Json -Record $state -Path $StatePath
            } catch { }
            Write-Host ('Server stop failed during {0}: {1}' -f $phase,$_.Exception.Message) -ForegroundColor Red
            Write-Host ('Lifecycle state retained: {0}' -f $StatePath) -ForegroundColor Yellow
        }
        throw
    }
}

function Invoke-Qwen36Benchmark {
    param([string]$GatePath,[string]$RunRoot)
    $gate=Test-Qwen36Gate -GatePath $GatePath
    $portListeners = @(Get-Qwen36PortListenerInfo -Port 8081)
    if ($portListeners.Count -gt 0) {
        $listenerSummary = Format-Qwen36PortListenerInfo -Listeners $portListeners
        throw ('Port 8081 is occupied by {0}. No process was stopped.' -f $listenerSummary)
    }
    $benchArgs=@('bench','--model',[string]$gate.ModelPath,'--gpu','--backend','vulkan','--ctx','4096','--pp','512,2048','--tg','128','--reps','2','--threads','4')
    $runtimeEnvironment = @{}
    if ($gate.PSObject.Properties.Name -contains 'RuntimeEnvironment' -and $null -ne $gate.RuntimeEnvironment) { foreach ($property in $gate.RuntimeEnvironment.PSObject.Properties) { $runtimeEnvironment[$property.Name] = [string]$property.Value } }
    $run=Invoke-Qwen36Cli -Executable ([string]$gate.Executable) -Arguments $benchArgs -ModelId ([string]$gate.ModelId) -ModelPath ([string]$gate.ModelPath) -ModelHash ([string]$gate.ModelSha256) -RuntimeHash ([string]$gate.RuntimeSha256) -Label ('RustingStrata Qwen3.6 technical benchmark: '+[string]$gate.RuntimeId) -RunRoot $RunRoot -CooldownSeconds 60 -RuntimeId ([string]$gate.RuntimeId) -EnvironmentVariables $runtimeEnvironment
    if ($run.ExitCode -ne 0) { Write-Host ('Technical benchmark failed with exit code '+$run.ExitCode+'. No retry.') -ForegroundColor Red }
}
