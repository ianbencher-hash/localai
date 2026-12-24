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

function Test-Qwen36PortListening {
    param([int]$Port = 8081)
    try { return (@(Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction Stop).Count -gt 0) }
    catch {
        $client = New-Object System.Net.Sockets.TcpClient
        try {
            $async = $client.BeginConnect('127.0.0.1',$Port,$null,$null)
            if (-not $async.AsyncWaitHandle.WaitOne(300)) { return $false }
            try { $client.EndConnect($async); return $true } catch { return $false }
        } finally { $client.Close() }
    }
}
function Get-Qwen36Runtime {
    param($Model,[string]$RuntimeId = 'RustingStrata-1.8.8-Vulkan')
    $matches = @($Model.RuntimeCandidates | Where-Object { [string]$_.RuntimeId -eq $RuntimeId })
    if ($matches.Count -ne 1) { throw ('Registry must contain exactly one runtime candidate: ' + $RuntimeId) }
    return $matches[0]
}
function Invoke-Qwen36Cli {
    param([string]$Executable,[string[]]$Arguments,[string]$ModelId,[string]$ModelPath,[string]$ModelHash,[string]$RuntimeHash,[string]$Label,[string]$RunRoot,[int]$CooldownSeconds = 0,[string]$RuntimeId = 'RustingStrata-1.8.8-Vulkan',[hashtable]$EnvironmentVariables = @{})
    $folder=Join-Path $RunRoot (Get-Date -Format 'yyyy-MM-dd')
    if(-not(Test-Path -LiteralPath $folder -PathType Container)){New-Item -ItemType Directory -Path $folder -Force|Out-Null}
    $id=(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
    # Permanent raw logs are retained even if later evidence serialization fails.
    $out=Join-Path $folder ($id+'.stdout.log')
    $err=Join-Path $folder ($id+'.stderr.log')
    $line=(@($Arguments|ForEach-Object{ConvertTo-Qwen36Argument ([string]$_)}) -join ' ')
    $environmentNames=@('STRATA_VERBOSE','STRATA_NO_UPDATE_CHECK')+@($EnvironmentVariables.Keys)
    $oldEnvironment=@{}
    foreach($name in @($environmentNames|Select-Object -Unique)){
        $oldEnvironment[[string]$name]=[Environment]::GetEnvironmentVariable([string]$name,[EnvironmentVariableTarget]::Process)
    }
    $exit=-999;$failure='';$started=(Get-Date).ToString('o');$process=$null;$priorityApplied=$false
    $waitWatch=[System.Diagnostics.Stopwatch]::StartNew()
    $spinner=@('|','/','-','\')
    try{
        Write-Host ''
        Write-Host ('Starting external runtime phase: {0}' -f $Label) -ForegroundColor Cyan
        Write-Host 'Progress is indeterminate while the runtime performs its own Vulkan/model check; elapsed time and activity heartbeat remain visible.' -ForegroundColor DarkGray
        [Environment]::SetEnvironmentVariable('STRATA_VERBOSE','1',[EnvironmentVariableTarget]::Process)
        [Environment]::SetEnvironmentVariable('STRATA_NO_UPDATE_CHECK','1',[EnvironmentVariableTarget]::Process)
        foreach($key in $EnvironmentVariables.Keys){
            $envValue=[System.Convert]::ToString($EnvironmentVariables[$key],[Globalization.CultureInfo]::InvariantCulture)
            [Environment]::SetEnvironmentVariable([string]$key,$envValue,[EnvironmentVariableTarget]::Process)
        }
        $process=Start-Process -FilePath $Executable -ArgumentList $line -WorkingDirectory (Split-Path -Parent $Executable) -PassThru -RedirectStandardOutput $out -RedirectStandardError $err
        try{$process.PriorityClass=[System.Diagnostics.ProcessPriorityClass]::BelowNormal;$priorityApplied=$true}catch{}
        while(-not $process.WaitForExit(1000)){
            $frame=$spinner[[int]($waitWatch.Elapsed.TotalSeconds%$spinner.Count)]
            Write-Progress -Activity $Label -Status ('Still running {0} | elapsed {1} | waiting for child process' -f $frame,$waitWatch.Elapsed.ToString('hh\:mm\:ss'))
        }
        $process.WaitForExit()
        $exit=[int]$process.ExitCode
    }catch{$failure=$_.Exception.Message}
    finally{
        $waitWatch.Stop()
        foreach($name in @($oldEnvironment.Keys)){
            try{[Environment]::SetEnvironmentVariable([string]$name,$oldEnvironment[$name],[EnvironmentVariableTarget]::Process)}
            catch{$failure+=(' Environment restore failed for {0}: {1}' -f $name,$_.Exception.Message)}
        }
        try{Write-Progress -Activity $Label -Completed}catch{}
    }
    Write-Host ('External runtime phase finished after {0}; exit code {1}.' -f $waitWatch.Elapsed.ToString('hh\:mm\:ss'),$exit) -ForegroundColor $(if($exit -eq 0){'Green'}else{'Yellow'})

    $stdout='';$stderr='';$record=$null;$evidenceStatus='Failed';$evidenceError='';$evidenceErrorType='';$evidenceErrorStack=''
    $stage='ReadStandardOutput'
    $json=Join-Path $folder ($id+'.json')
    $text=Join-Path $folder ($id+'.txt')
    $failurePath=Join-Path $folder ($id+'.evidence-failure.txt')
    try{
        if(Test-Path -LiteralPath $out -PathType Leaf){$stdout=[System.IO.File]::ReadAllText($out,[System.Text.Encoding]::UTF8)}
        $stage='ReadStandardError'
        if(Test-Path -LiteralPath $err -PathType Leaf){$stderr=[System.IO.File]::ReadAllText($err,[System.Text.Encoding]::UTF8)}
        $stage='CollectPostRunSystemSnapshot'
        try{$system=Get-Qwen36SystemSnapshot}catch{$system=[pscustomobject]@{SnapshotStatus='Unavailable';SnapshotError=$_.Exception.Message}}
        $stage='BuildRuntimeEvidenceRecord'
        $record=[pscustomobject]@{
            SchemaVersion=2;RunId=$id;Label=$Label;ModelId=$ModelId;RuntimeId=$RuntimeId
            RuntimeEnvironment=$EnvironmentVariables;ModelPath=$ModelPath;ModelSha256=$ModelHash
            Executable=$Executable;RuntimeSha256=$RuntimeHash;Arguments=@($Arguments)
            CommandLine=($Executable+' '+$line);StartedAt=$started;EndedAt=(Get-Date).ToString('o')
            ExitCode=$exit;ProcessId=$(if($process){[Int64]$process.Id}else{$null})
            PriorityClass='BelowNormal';PriorityApplied=$priorityApplied
            ProcessError=$failure;StdOut=$stdout;StdErr=$stderr;StdOutPath=$out;StdErrPath=$err
            System=$system;CooldownSeconds=$CooldownSeconds;TemperatureMeasured=$false
            ExternalPhaseElapsedSeconds=$waitWatch.Elapsed.TotalSeconds
            EvidenceStatus='Complete';EvidenceError=''
            Note='Technical runtime evidence only; no semantic/model-role score.'
        }
        $stage='WriteRuntimeJsonEvidence'
        Write-Qwen36Json -Record $record -Path $json
        $stage='WriteReadableRuntimeEvidence'
        $envText=ConvertTo-Json -InputObject $EnvironmentVariables -Compress -Depth 4
        $lines=[string[]]@(
            ('RunId: '+$id),('Label: '+$Label),('Runtime: '+$RuntimeId),('Model: '+$ModelId),
            ('ModelSHA256: '+$ModelHash),('RuntimeSHA256: '+$RuntimeHash),
            ('RuntimeEnvironment: '+[string]$envText),('ExitCode: '+[string]$exit),
            ('ProcessError: '+$failure),('ExternalPhaseElapsedSeconds: '+[string]$record.ExternalPhaseElapsedSeconds),
            ('Command: '+$record.CommandLine),'','--- STDOUT ---',$stdout,'','--- STDERR ---',$stderr,
            ('JSON: '+$json),('Raw stdout: '+$out),('Raw stderr: '+$err)
        )
        [System.IO.File]::WriteAllLines($text,$lines,[System.Text.Encoding]::UTF8)
        $evidenceStatus='Complete'
        Write-Host ('Evidence JSON: {0}' -f $json) -ForegroundColor DarkGray
    }catch{
        $evidenceError=$_.Exception.Message;$evidenceErrorType=$_.Exception.GetType().FullName;$evidenceErrorStack=$_.ScriptStackTrace
        if($null -ne $record){
            $record.EvidenceStatus='Failed';$record.EvidenceError=$evidenceError
            try{Write-Qwen36Json -Record $record -Path $json}catch{}
        }else{
            $record=[pscustomobject]@{
                SchemaVersion=2;RunId=$id;Label=$Label;ModelId=$ModelId;RuntimeId=$RuntimeId
                Executable=$Executable;ModelPath=$ModelPath;ExitCode=$exit;ProcessError=$failure
                StdOut=$stdout;StdErr=$stderr;StdOutPath=$out;StdErrPath=$err
                ExternalPhaseElapsedSeconds=$waitWatch.Elapsed.TotalSeconds
                EvidenceStatus='Failed';EvidenceError=$evidenceError
            }
        }
        $failureLines=[string[]]@(
            ('RunId: '+$id),('FailedStage: '+$stage),('RuntimeExitCode: '+[string]$exit),
            ('FailureType: '+$evidenceErrorType),('Failure: '+$evidenceError),
            ('ScriptStackTrace: '+$evidenceErrorStack),('Raw stdout: '+$out),('Raw stderr: '+$err)
        )
        try{[System.IO.File]::WriteAllLines($failurePath,$failureLines,[System.Text.Encoding]::UTF8)}catch{}
        Write-Host ('Runtime evidence finalization failed at stage {0}: {1}' -f $stage,$evidenceError) -ForegroundColor Red
        Write-Host ('Raw stdout retained: {0}' -f $out) -ForegroundColor Yellow
        Write-Host ('Raw stderr retained: {0}' -f $err) -ForegroundColor Yellow
        Write-Host ('Evidence failure detail: {0}' -f $failurePath) -ForegroundColor Yellow
    }
    if($exit -eq 0 -and $evidenceStatus -eq 'Complete'){Write-Host ('Completed: {0}' -f $Label) -ForegroundColor Green}
    elseif($exit -eq 0){Write-Host 'External process returned 0, but evidence is incomplete; qualification remains blocked.' -ForegroundColor Red}
    else{Write-Host ('Failed or returned non-zero exit code ({0}): {1}' -f $exit,$Label) -ForegroundColor Yellow}
    if($CooldownSeconds -gt 0){Write-Host ('Idle cooldown: {0}s' -f $CooldownSeconds) -ForegroundColor DarkGray;Start-Sleep -Seconds $CooldownSeconds}
    return [pscustomobject]@{
        Record=$record;ExitCode=$exit;JsonPath=$json;EvidenceStatus=$evidenceStatus
        EvidenceError=$evidenceError;EvidenceErrorType=$evidenceErrorType
        StdOutPath=$out;StdErrPath=$err;EvidenceFailurePath=$failurePath
        ExternalPhaseElapsedSeconds=$waitWatch.Elapsed.TotalSeconds
    }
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
    # Invalidate a previous Passed gate before this new attempt begins.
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

    $runtimeHashWatch=$null
    try {
        $preflightRecord.FailurePhase='RuntimeSha256'
        $runtimeInfo=Get-Item -LiteralPath $exe -ErrorAction Stop
        $runtimeHashWatch=[System.Diagnostics.Stopwatch]::StartNew()
        $preflightRecord.RuntimeHashStartedAt=(Get-Date).ToString('o')
        Write-Qwen36Json -Record $preflightRecord -Path $diagnosticPath
        Write-Host ('RustingStrata executable integrity scan scope: {0:N2} MiB, one file: {1}' -f ($runtimeInfo.Length/1MB),$exe) -ForegroundColor Cyan
        Write-Host 'Verifying the pinned RustingStrata executable SHA-256...' -ForegroundColor Yellow
        $actualRuntime=Get-Qwen36Sha256 -Path $exe -ProgressActivity 'RustingStrata executable SHA-256'
        $runtimeHashWatch.Stop()
        $runtimeHashSeconds=[Math]::Max(0.001,$runtimeHashWatch.Elapsed.TotalSeconds)
        $runtimeHashRate=($runtimeInfo.Length/1MB)/$runtimeHashSeconds
        $preflightRecord.RuntimeHashCompletedAt=(Get-Date).ToString('o')
        $preflightRecord.RuntimeHashElapsedSeconds=$runtimeHashWatch.Elapsed.TotalSeconds
        $preflightRecord.RuntimeHashMiBPerSecond=$runtimeHashRate
        Write-Host ('RustingStrata executable SHA-256 completed in {0}; average {1:N1} MiB/s.' -f $runtimeHashWatch.Elapsed.ToString('c'),$runtimeHashRate) -ForegroundColor Green
        if($actualRuntime -ne $expectedRuntime){throw ('RustingStrata SHA-256 mismatch. Expected {0}; actual {1}. No runtime check was started.' -f $expectedRuntime,$actualRuntime)}
        $preflightRecord.Status='StartingVulkanCheck';$preflightRecord.Phase='VulkanModelCheck';$preflightRecord.FailurePhase='VulkanModelCheck'
        Set-Qwen36RecordProperty -Record $preflightRecord -Name 'ActualRuntimeSha256' -Value $actualRuntime
        Write-Qwen36Json -Record $preflightRecord -Path $diagnosticPath
        # The external check performs no weight upload or inference. No fixed idle cooldown is inserted.
        $run=Invoke-Qwen36Cli -Executable $exe -Arguments @('check','--model',$ModelPath,'--backend','vulkan') -ModelId ([string]$Model.ModelId) -ModelPath $ModelPath -ModelHash $actualModel -RuntimeHash $actualRuntime -Label ('RustingStrata Vulkan and no-weight-upload model preflight: '+$runtimeId) -RunRoot $RunRoot -CooldownSeconds 0 -RuntimeId $runtimeId -EnvironmentVariables $runtimeEnvironment
        Set-Qwen36RecordProperty -Record $preflightRecord -Name 'RuntimeProcessId' -Value $run.Record.ProcessId
        Set-Qwen36RecordProperty -Record $preflightRecord -Name 'RuntimeProcessExitCode' -Value $run.ExitCode
        Set-Qwen36RecordProperty -Record $preflightRecord -Name 'RuntimeProcessEvidenceStatus' -Value $run.EvidenceStatus
        Set-Qwen36RecordProperty -Record $preflightRecord -Name 'RuntimeProcessEvidencePath' -Value $run.JsonPath
        Set-Qwen36RecordProperty -Record $preflightRecord -Name 'RuntimeProcessStdOutPath' -Value $run.StdOutPath
        Set-Qwen36RecordProperty -Record $preflightRecord -Name 'RuntimeProcessStdErrPath' -Value $run.StdErrPath
        Write-Qwen36Json -Record $preflightRecord -Path $diagnosticPath
        if([string]$run.EvidenceStatus -ne 'Complete'){throw ('RustingStrata process returned exit code {0}, but evidence finalization failed: {1} {2}' -f $run.ExitCode,$run.EvidenceErrorType,$run.EvidenceError)}
        $diagnostic=[string]$run.Record.StdOut+[Environment]::NewLine+[string]$run.Record.StdErr
        $selected='';$detail=''
        foreach($line in [regex]::Split($diagnostic,'\r?\n')){
            if($line -match '(?i)vulkan device\s+\d+\s*:\s*(.+)
function Test-Qwen36Gate {
    param([string]$GatePath)
    if (-not (Test-Path -LiteralPath $GatePath -PathType Leaf)) { throw 'No Qwen3.6 gate record. Run option 3 first.' }
    $gate = Get-Content -LiteralPath $GatePath -Raw -Encoding UTF8 | ConvertFrom-Json
    if ([string]$gate.Status -ne 'Passed') { throw ('Qwen3.6 gate is not passed: '+[string]$gate.Status) }
    if (-not (Test-Path -LiteralPath ([string]$gate.ModelPath) -PathType Leaf)) { throw 'Qualified model is missing.' }
    if (-not (Test-Path -LiteralPath ([string]$gate.Executable) -PathType Leaf)) { throw 'Qualified executable is missing.' }
    $file = Get-Item -LiteralPath ([string]$gate.ModelPath)
    if ([Int64]$file.Length -ne [Int64]$gate.ModelBytes -or $file.LastWriteTimeUtc.ToString('o') -ne [string]$gate.ModelLastWriteTimeUtc) { throw 'Model file changed after qualification. Re-run option 3.' }
    if ((Get-Qwen36Sha256 -Path ([string]$gate.Executable)) -ne [string]$gate.RuntimeSha256) { throw 'Runtime file changed after qualification. Re-run the matching runtime qualification.' }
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
    if (-not $owner.Exists) { return [pscustomobject]@{Status='ExitedOrCrashed';Message='PID gone; state/logs preserved.'} }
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

function Start-Qwen36Server {
    param([string]$GatePath,[string]$StatePath,[string]$RunRoot)
    $gate = Test-Qwen36Gate -GatePath $GatePath
    if (Test-Path -LiteralPath $StatePath -PathType Leaf) {
        $old = Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8 | ConvertFrom-Json
        $owner = Get-Qwen36Ownership -State $old
        if ($owner.Exists) { throw ('Qwen3.6 state has a live/ambiguous PID: '+$owner.Reason) }
        Archive-Qwen36StaleState -StatePath $StatePath
    }
    if (Test-Qwen36PortListening -Port 8081) { throw 'Port 8081 already listening. Unknown process left untouched.' }

    $folder = Join-Path $RunRoot (Get-Date -Format 'yyyy-MM-dd')
    if (-not (Test-Path -LiteralPath $folder -PathType Container)) { New-Item -ItemType Directory -Path $folder -Force | Out-Null }
    $id = (Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
    $stdout = Join-Path $folder ($id+'.server.stdout.log')
    $stderr = Join-Path $folder ($id+'.server.stderr.log')
    $serverArgs = @('serve','--model',[string]$gate.ModelPath,'--gpu','--backend','vulkan','--ctx','4096','--threads','4','--addr','127.0.0.1:8081')
    $line = (@($serverArgs | ForEach-Object { ConvertTo-Qwen36Argument ([string]$_) }) -join ' ')
    $state = [pscustomobject]@{SchemaVersion=1;RunId=$id;Status='LaunchRequested';ModelId=[string]$gate.ModelId;ModelPath=[string]$gate.ModelPath;ModelSha256=[string]$gate.ModelSha256;RuntimeId=[string]$gate.RuntimeId;RuntimeEnvironment=$gate.RuntimeEnvironment;Executable=[string]$gate.Executable;RuntimeSha256=[string]$gate.RuntimeSha256;ApiBaseUri='http://127.0.0.1:8081';Port=8081;ProcessId=0;ProcessStartTimeUtc='';StdOutPath=$stdout;StdErrPath=$stderr;RequestedAt=(Get-Date).ToString('o');ResourceSamples=@();Failure=''}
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
    $stem=[System.IO.Path]::GetFileNameWithoutExtension([string]$gate.ModelPath)
    if ($apiModel.IndexOf($stem,[System.StringComparison]::OrdinalIgnoreCase) -lt 0) { $state.Status='ModelIdentityMismatch';$state.ApiModelId=$apiModel;$state.Failure='API ID does not match expected GGUF filename';Write-Qwen36Json -Record $state -Path $StatePath;throw $state.Failure }

    $request=[pscustomobject]@{model=$apiModel;messages=@([pscustomobject]@{role='user';content='Reply with exactly the text QWEN36_RUNTIME_OK.'});max_tokens=48;stream=$false}
    $smokes=New-Object System.Collections.ArrayList
    for ($i=1;$i -le 3;$i++) {
        $response=Invoke-RestMethod -Uri 'http://127.0.0.1:8081/v1/chat/completions' -Method Post -ContentType 'application/json' -Body ($request|ConvertTo-Json -Depth 10) -TimeoutSec 300
        $choices=@($response.choices|Select-Object -First 1)
        if ($choices.Count -ne 1 -or $null -eq $choices[0].message) { $state.Status='SmokeFailed';$state.Failure='No completion message at repetition '+$i;Write-Qwen36Json -Record $state -Path $StatePath;throw $state.Failure }
        $message=$choices[0].message
        if ([string]::IsNullOrWhiteSpace([string]$message.content) -and [string]::IsNullOrWhiteSpace([string]$message.reasoning_content)) { $state.Status='SmokeFailed';$state.Failure='Empty completion at repetition '+$i;Write-Qwen36Json -Record $state -Path $StatePath;throw $state.Failure }
        [void]$smokes.Add([pscustomobject]@{Repetition=$i;Response=$response;FinishReason=[string]$choices[0].finish_reason;RecordedAt=(Get-Date).ToString('o')})
        Write-Host ('Qwen3.6 API smoke '+$i+'/3 passed.') -ForegroundColor Green
    }
    $smokeRecord=[pscustomobject]@{SchemaVersion=1;RunId=$id;ModelId=[string]$gate.ModelId;ModelPath=[string]$gate.ModelPath;ModelSha256=[string]$gate.ModelSha256;RuntimeId=[string]$gate.RuntimeId;RuntimeEnvironment=$gate.RuntimeEnvironment;RuntimeSha256=[string]$gate.RuntimeSha256;ApiBaseUri='http://127.0.0.1:8081';ApiModelId=$apiModel;Request=$request;Repetitions=@($smokes.ToArray());RepetitionCount=$smokes.Count;SemanticScore='NotScored';System=(Get-Qwen36SystemSnapshot);Note='Technical smoke only, no semantic/model-role qualification.'}
    $smokePath=Join-Path $folder ($id+'.api-smoke.json')
    Write-Qwen36Json -Record $smokeRecord -Path $smokePath
    $state.Status='Running';$state.ApiModelId=$apiModel;$state.SmokeStatus='Passed';$state.SmokeRepetitions=3;$state.SmokeRecordPath=$smokePath;$state.LastHealthStatus='ok'
    Write-Qwen36Json -Record $state -Path $StatePath
    Write-Host 'Qwen3.6 healthy at http://127.0.0.1:8081. Model identity and three API smoke repetitions passed; semantics not scored.' -ForegroundColor Green
    Write-Host ('PID: '+$state.ProcessId+'; model API ID: '+$apiModel+'; smoke evidence: '+$smokePath)
    return $state
}
function Stop-Qwen36Server {
    param([string]$StatePath)
    if (-not (Test-Path -LiteralPath $StatePath -PathType Leaf)) { Write-Host 'No Qwen3.6 server state found.';return }
    $state=Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8|ConvertFrom-Json
    $owner=Get-Qwen36Ownership -State $state
    if (-not $owner.Exists) {
        $state.Status='ExitedOrCrashed'
        $state.Failure='Recorded process is absent when stop/recovery was requested.'
        $archive=$StatePath+'.exited-'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.json'
        Write-Qwen36Json -Record $state -Path $archive
        Remove-Item -LiteralPath $StatePath -Force
        Write-Host ('No running process remained. Crash/exit record preserved: '+$archive) -ForegroundColor Yellow
        return
    }
    if (-not $owner.Owned) { throw ('Refusing to stop PID: '+$owner.Reason) }

    # During a failed model load, no API generation has been issued yet. The user explicitly
    # selected Stop, so terminate only the exact owned PID and preserve the load-failure record.
    if ([string]$state.Status -in @('Loading','HealthTimeout','ExitedDuringLoad') -and [string]$state.SmokeStatus -ne 'Passed') {
        $healthReady=$false
        try {
            $probe=Invoke-RestMethod -Uri ([string]$state.ApiBaseUri+'/health') -Method Get -TimeoutSec 4
            if ([string]$probe.status -eq 'ok') { $healthReady=$true }
        } catch { }
        if (-not $healthReady) {
            $owner=Get-Qwen36Ownership -State $state
            if (-not $owner.Exists) {
                $state.Status='ExitedOrCrashed'
                $state.Failure='Process exited during failed-load recovery.'
                $archive=$StatePath+'.exited-'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.json'
                Write-Qwen36Json -Record $state -Path $archive
                Remove-Item -LiteralPath $StatePath -Force
                Write-Host ('Process already exited; record preserved: '+$archive) -ForegroundColor Yellow
                return
            }
            if (-not $owner.Owned) { throw ('PID identity changed. Termination refused: '+$owner.Reason) }
            Stop-Process -Id ([int]$state.ProcessId) -Force -ErrorAction Stop
            $stopped=$false
            for ($i=0;$i -lt 20;$i++) {
                if (-not (Get-Process -Id ([int]$state.ProcessId) -ErrorAction SilentlyContinue)) { $stopped=$true;break }
                Start-Sleep -Milliseconds 500
            }
            if (-not $stopped) { throw 'Owned failed-load process did not exit; lifecycle state preserved.' }
            $state.Status='StoppedAfterFailedLoad'
            $state.StoppedAt=(Get-Date).ToString('o')
            $state.Failure='User requested stop while the API was not healthy; no generation was issued before the health gate.'
            $archive=$StatePath+'.failed-load-stopped-'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.json'
            Write-Qwen36Json -Record $state -Path $archive
            Remove-Item -LiteralPath $StatePath -Force
            Write-Host ('Failed-load process stopped safely; record: '+$archive) -ForegroundColor Yellow
            return
        }
    }

    $health=Invoke-RestMethod -Uri ([string]$state.ApiBaseUri+'/health') -Method Get -TimeoutSec 5
    if ($null -eq $health.waiting -or [int]$health.waiting -ne 0) { throw 'Health did not confirm waiting=0. Server remains running.' }
    $unload=Invoke-RestMethod -Uri ([string]$state.ApiBaseUri+'/api/unload') -Method Post -ContentType 'application/json' -Body '{}' -TimeoutSec 60
    if ($null -ne $unload.unloaded -and -not [bool]$unload.unloaded) { throw 'RustingStrata did not confirm unload. Server remains running.' }
    $unloaded=$false
    for ($i=0;$i -lt 30;$i++) {
        try {
            $h=Invoke-RestMethod -Uri ([string]$state.ApiBaseUri+'/health') -Method Get -TimeoutSec 4
            if ($h.PSObject.Properties.Name -contains 'unloaded' -and [bool]$h.unloaded) { $unloaded=$true;break }
        } catch { }
        Start-Sleep -Seconds 2
    }
    if (-not $unloaded) { throw 'health unloaded=true was not observed; server left running.' }
    $owner=Get-Qwen36Ownership -State $state
    if ($owner.Exists -and -not $owner.Owned) { throw ('Process identity changed after unload. Stop refused: '+$owner.Reason) }
    if ($owner.Exists) {
        Stop-Process -Id ([int]$state.ProcessId) -Force -ErrorAction Stop
        $stopped=$false
        for ($i=0;$i -lt 20;$i++) {
            if (-not (Get-Process -Id ([int]$state.ProcessId) -ErrorAction SilentlyContinue)) { $stopped=$true;break }
            Start-Sleep -Milliseconds 500
        }
        if (-not $stopped) { throw 'Owned process did not exit; state preserved.' }
    }
    $state.Status='Stopped';$state.StoppedAt=(Get-Date).ToString('o');$state.LastHealthStatus='unloaded'
    $archive=$StatePath+'.stopped-'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.json'
    Write-Qwen36Json -Record $state -Path $archive
    Remove-Item -LiteralPath $StatePath -Force
    Write-Host ('Qwen3.6 unloaded; owned process stopped. Record: '+$archive) -ForegroundColor Green
}

function Invoke-Qwen36Benchmark {
    param([string]$GatePath,[string]$RunRoot)
    $gate=Test-Qwen36Gate -GatePath $GatePath
    if (Test-Qwen36PortListening -Port 8081) { throw 'Port 8081 is occupied. Stop Qwen3.6 first.' }
    $benchArgs=@('bench','--model',[string]$gate.ModelPath,'--gpu','--backend','vulkan','--ctx','4096','--pp','512,2048','--tg','128','--reps','2','--threads','4')
    $runtimeEnvironment = @{}
    if ($gate.PSObject.Properties.Name -contains 'RuntimeEnvironment' -and $null -ne $gate.RuntimeEnvironment) { foreach ($property in $gate.RuntimeEnvironment.PSObject.Properties) { $runtimeEnvironment[$property.Name] = [string]$property.Value } }
    $run=Invoke-Qwen36Cli -Executable ([string]$gate.Executable) -Arguments $benchArgs -ModelId ([string]$gate.ModelId) -ModelPath ([string]$gate.ModelPath) -ModelHash ([string]$gate.ModelSha256) -RuntimeHash ([string]$gate.RuntimeSha256) -Label ('RustingStrata Qwen3.6 technical benchmark: '+[string]$gate.RuntimeId) -RunRoot $RunRoot -CooldownSeconds 60 -RuntimeId ([string]$gate.RuntimeId) -EnvironmentVariables $runtimeEnvironment
    if ($run.ExitCode -ne 0) { Write-Host ('Technical benchmark failed with exit code '+$run.ExitCode+'. No retry.') -ForegroundColor Red }
}
){$selected=[string]$Matches[1]}
            if($line -match '(?i)vulkan:\s*(.+)
function Test-Qwen36Gate {
    param([string]$GatePath)
    if (-not (Test-Path -LiteralPath $GatePath -PathType Leaf)) { throw 'No Qwen3.6 gate record. Run option 3 first.' }
    $gate = Get-Content -LiteralPath $GatePath -Raw -Encoding UTF8 | ConvertFrom-Json
    if ([string]$gate.Status -ne 'Passed') { throw ('Qwen3.6 gate is not passed: '+[string]$gate.Status) }
    if (-not (Test-Path -LiteralPath ([string]$gate.ModelPath) -PathType Leaf)) { throw 'Qualified model is missing.' }
    if (-not (Test-Path -LiteralPath ([string]$gate.Executable) -PathType Leaf)) { throw 'Qualified executable is missing.' }
    $file = Get-Item -LiteralPath ([string]$gate.ModelPath)
    if ([Int64]$file.Length -ne [Int64]$gate.ModelBytes -or $file.LastWriteTimeUtc.ToString('o') -ne [string]$gate.ModelLastWriteTimeUtc) { throw 'Model file changed after qualification. Re-run option 3.' }
    if ((Get-Qwen36Sha256 -Path ([string]$gate.Executable)) -ne [string]$gate.RuntimeSha256) { throw 'Runtime file changed after qualification. Re-run the matching runtime qualification.' }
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
    if (-not $owner.Exists) { return [pscustomobject]@{Status='ExitedOrCrashed';Message='PID gone; state/logs preserved.'} }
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

function Start-Qwen36Server {
    param([string]$GatePath,[string]$StatePath,[string]$RunRoot)
    $gate = Test-Qwen36Gate -GatePath $GatePath
    if (Test-Path -LiteralPath $StatePath -PathType Leaf) {
        $old = Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8 | ConvertFrom-Json
        $owner = Get-Qwen36Ownership -State $old
        if ($owner.Exists) { throw ('Qwen3.6 state has a live/ambiguous PID: '+$owner.Reason) }
        Archive-Qwen36StaleState -StatePath $StatePath
    }
    if (Test-Qwen36PortListening -Port 8081) { throw 'Port 8081 already listening. Unknown process left untouched.' }

    $folder = Join-Path $RunRoot (Get-Date -Format 'yyyy-MM-dd')
    if (-not (Test-Path -LiteralPath $folder -PathType Container)) { New-Item -ItemType Directory -Path $folder -Force | Out-Null }
    $id = (Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
    $stdout = Join-Path $folder ($id+'.server.stdout.log')
    $stderr = Join-Path $folder ($id+'.server.stderr.log')
    $serverArgs = @('serve','--model',[string]$gate.ModelPath,'--gpu','--backend','vulkan','--ctx','4096','--threads','4','--addr','127.0.0.1:8081')
    $line = (@($serverArgs | ForEach-Object { ConvertTo-Qwen36Argument ([string]$_) }) -join ' ')
    $state = [pscustomobject]@{SchemaVersion=1;RunId=$id;Status='LaunchRequested';ModelId=[string]$gate.ModelId;ModelPath=[string]$gate.ModelPath;ModelSha256=[string]$gate.ModelSha256;RuntimeId=[string]$gate.RuntimeId;RuntimeEnvironment=$gate.RuntimeEnvironment;Executable=[string]$gate.Executable;RuntimeSha256=[string]$gate.RuntimeSha256;ApiBaseUri='http://127.0.0.1:8081';Port=8081;ProcessId=0;ProcessStartTimeUtc='';StdOutPath=$stdout;StdErrPath=$stderr;RequestedAt=(Get-Date).ToString('o');ResourceSamples=@();Failure=''}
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
    $stem=[System.IO.Path]::GetFileNameWithoutExtension([string]$gate.ModelPath)
    if ($apiModel.IndexOf($stem,[System.StringComparison]::OrdinalIgnoreCase) -lt 0) { $state.Status='ModelIdentityMismatch';$state.ApiModelId=$apiModel;$state.Failure='API ID does not match expected GGUF filename';Write-Qwen36Json -Record $state -Path $StatePath;throw $state.Failure }

    $request=[pscustomobject]@{model=$apiModel;messages=@([pscustomobject]@{role='user';content='Reply with exactly the text QWEN36_RUNTIME_OK.'});max_tokens=48;stream=$false}
    $smokes=New-Object System.Collections.ArrayList
    for ($i=1;$i -le 3;$i++) {
        $response=Invoke-RestMethod -Uri 'http://127.0.0.1:8081/v1/chat/completions' -Method Post -ContentType 'application/json' -Body ($request|ConvertTo-Json -Depth 10) -TimeoutSec 300
        $choices=@($response.choices|Select-Object -First 1)
        if ($choices.Count -ne 1 -or $null -eq $choices[0].message) { $state.Status='SmokeFailed';$state.Failure='No completion message at repetition '+$i;Write-Qwen36Json -Record $state -Path $StatePath;throw $state.Failure }
        $message=$choices[0].message
        if ([string]::IsNullOrWhiteSpace([string]$message.content) -and [string]::IsNullOrWhiteSpace([string]$message.reasoning_content)) { $state.Status='SmokeFailed';$state.Failure='Empty completion at repetition '+$i;Write-Qwen36Json -Record $state -Path $StatePath;throw $state.Failure }
        [void]$smokes.Add([pscustomobject]@{Repetition=$i;Response=$response;FinishReason=[string]$choices[0].finish_reason;RecordedAt=(Get-Date).ToString('o')})
        Write-Host ('Qwen3.6 API smoke '+$i+'/3 passed.') -ForegroundColor Green
    }
    $smokeRecord=[pscustomobject]@{SchemaVersion=1;RunId=$id;ModelId=[string]$gate.ModelId;ModelPath=[string]$gate.ModelPath;ModelSha256=[string]$gate.ModelSha256;RuntimeId=[string]$gate.RuntimeId;RuntimeEnvironment=$gate.RuntimeEnvironment;RuntimeSha256=[string]$gate.RuntimeSha256;ApiBaseUri='http://127.0.0.1:8081';ApiModelId=$apiModel;Request=$request;Repetitions=@($smokes.ToArray());RepetitionCount=$smokes.Count;SemanticScore='NotScored';System=(Get-Qwen36SystemSnapshot);Note='Technical smoke only, no semantic/model-role qualification.'}
    $smokePath=Join-Path $folder ($id+'.api-smoke.json')
    Write-Qwen36Json -Record $smokeRecord -Path $smokePath
    $state.Status='Running';$state.ApiModelId=$apiModel;$state.SmokeStatus='Passed';$state.SmokeRepetitions=3;$state.SmokeRecordPath=$smokePath;$state.LastHealthStatus='ok'
    Write-Qwen36Json -Record $state -Path $StatePath
    Write-Host 'Qwen3.6 healthy at http://127.0.0.1:8081. Model identity and three API smoke repetitions passed; semantics not scored.' -ForegroundColor Green
    Write-Host ('PID: '+$state.ProcessId+'; model API ID: '+$apiModel+'; smoke evidence: '+$smokePath)
    return $state
}
function Stop-Qwen36Server {
    param([string]$StatePath)
    if (-not (Test-Path -LiteralPath $StatePath -PathType Leaf)) { Write-Host 'No Qwen3.6 server state found.';return }
    $state=Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8|ConvertFrom-Json
    $owner=Get-Qwen36Ownership -State $state
    if (-not $owner.Exists) {
        $state.Status='ExitedOrCrashed'
        $state.Failure='Recorded process is absent when stop/recovery was requested.'
        $archive=$StatePath+'.exited-'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.json'
        Write-Qwen36Json -Record $state -Path $archive
        Remove-Item -LiteralPath $StatePath -Force
        Write-Host ('No running process remained. Crash/exit record preserved: '+$archive) -ForegroundColor Yellow
        return
    }
    if (-not $owner.Owned) { throw ('Refusing to stop PID: '+$owner.Reason) }

    # During a failed model load, no API generation has been issued yet. The user explicitly
    # selected Stop, so terminate only the exact owned PID and preserve the load-failure record.
    if ([string]$state.Status -in @('Loading','HealthTimeout','ExitedDuringLoad') -and [string]$state.SmokeStatus -ne 'Passed') {
        $healthReady=$false
        try {
            $probe=Invoke-RestMethod -Uri ([string]$state.ApiBaseUri+'/health') -Method Get -TimeoutSec 4
            if ([string]$probe.status -eq 'ok') { $healthReady=$true }
        } catch { }
        if (-not $healthReady) {
            $owner=Get-Qwen36Ownership -State $state
            if (-not $owner.Exists) {
                $state.Status='ExitedOrCrashed'
                $state.Failure='Process exited during failed-load recovery.'
                $archive=$StatePath+'.exited-'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.json'
                Write-Qwen36Json -Record $state -Path $archive
                Remove-Item -LiteralPath $StatePath -Force
                Write-Host ('Process already exited; record preserved: '+$archive) -ForegroundColor Yellow
                return
            }
            if (-not $owner.Owned) { throw ('PID identity changed. Termination refused: '+$owner.Reason) }
            Stop-Process -Id ([int]$state.ProcessId) -Force -ErrorAction Stop
            $stopped=$false
            for ($i=0;$i -lt 20;$i++) {
                if (-not (Get-Process -Id ([int]$state.ProcessId) -ErrorAction SilentlyContinue)) { $stopped=$true;break }
                Start-Sleep -Milliseconds 500
            }
            if (-not $stopped) { throw 'Owned failed-load process did not exit; lifecycle state preserved.' }
            $state.Status='StoppedAfterFailedLoad'
            $state.StoppedAt=(Get-Date).ToString('o')
            $state.Failure='User requested stop while the API was not healthy; no generation was issued before the health gate.'
            $archive=$StatePath+'.failed-load-stopped-'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.json'
            Write-Qwen36Json -Record $state -Path $archive
            Remove-Item -LiteralPath $StatePath -Force
            Write-Host ('Failed-load process stopped safely; record: '+$archive) -ForegroundColor Yellow
            return
        }
    }

    $health=Invoke-RestMethod -Uri ([string]$state.ApiBaseUri+'/health') -Method Get -TimeoutSec 5
    if ($null -eq $health.waiting -or [int]$health.waiting -ne 0) { throw 'Health did not confirm waiting=0. Server remains running.' }
    $unload=Invoke-RestMethod -Uri ([string]$state.ApiBaseUri+'/api/unload') -Method Post -ContentType 'application/json' -Body '{}' -TimeoutSec 60
    if ($null -ne $unload.unloaded -and -not [bool]$unload.unloaded) { throw 'RustingStrata did not confirm unload. Server remains running.' }
    $unloaded=$false
    for ($i=0;$i -lt 30;$i++) {
        try {
            $h=Invoke-RestMethod -Uri ([string]$state.ApiBaseUri+'/health') -Method Get -TimeoutSec 4
            if ($h.PSObject.Properties.Name -contains 'unloaded' -and [bool]$h.unloaded) { $unloaded=$true;break }
        } catch { }
        Start-Sleep -Seconds 2
    }
    if (-not $unloaded) { throw 'health unloaded=true was not observed; server left running.' }
    $owner=Get-Qwen36Ownership -State $state
    if ($owner.Exists -and -not $owner.Owned) { throw ('Process identity changed after unload. Stop refused: '+$owner.Reason) }
    if ($owner.Exists) {
        Stop-Process -Id ([int]$state.ProcessId) -Force -ErrorAction Stop
        $stopped=$false
        for ($i=0;$i -lt 20;$i++) {
            if (-not (Get-Process -Id ([int]$state.ProcessId) -ErrorAction SilentlyContinue)) { $stopped=$true;break }
            Start-Sleep -Milliseconds 500
        }
        if (-not $stopped) { throw 'Owned process did not exit; state preserved.' }
    }
    $state.Status='Stopped';$state.StoppedAt=(Get-Date).ToString('o');$state.LastHealthStatus='unloaded'
    $archive=$StatePath+'.stopped-'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.json'
    Write-Qwen36Json -Record $state -Path $archive
    Remove-Item -LiteralPath $StatePath -Force
    Write-Host ('Qwen3.6 unloaded; owned process stopped. Record: '+$archive) -ForegroundColor Green
}

function Invoke-Qwen36Benchmark {
    param([string]$GatePath,[string]$RunRoot)
    $gate=Test-Qwen36Gate -GatePath $GatePath
    if (Test-Qwen36PortListening -Port 8081) { throw 'Port 8081 is occupied. Stop Qwen3.6 first.' }
    $benchArgs=@('bench','--model',[string]$gate.ModelPath,'--gpu','--backend','vulkan','--ctx','4096','--pp','512,2048','--tg','128','--reps','2','--threads','4')
    $runtimeEnvironment = @{}
    if ($gate.PSObject.Properties.Name -contains 'RuntimeEnvironment' -and $null -ne $gate.RuntimeEnvironment) { foreach ($property in $gate.RuntimeEnvironment.PSObject.Properties) { $runtimeEnvironment[$property.Name] = [string]$property.Value } }
    $run=Invoke-Qwen36Cli -Executable ([string]$gate.Executable) -Arguments $benchArgs -ModelId ([string]$gate.ModelId) -ModelPath ([string]$gate.ModelPath) -ModelHash ([string]$gate.ModelSha256) -RuntimeHash ([string]$gate.RuntimeSha256) -Label ('RustingStrata Qwen3.6 technical benchmark: '+[string]$gate.RuntimeId) -RunRoot $RunRoot -CooldownSeconds 60 -RuntimeId ([string]$gate.RuntimeId) -EnvironmentVariables $runtimeEnvironment
    if ($run.ExitCode -ne 0) { Write-Host ('Technical benchmark failed with exit code '+$run.ExitCode+'. No retry.') -ForegroundColor Red }
}
){$detail=[string]$Matches[1]}
        }
        $coherent='NotReported'
        if($diagnostic -match '(?i)device-coherent memory\s+yes'){$coherent='Yes'}
        elseif($diagnostic -match '(?i)device-coherent memory\s+no'){$coherent='No'}
        $target=($selected -match '(?i)RX\s*6600M')
        $status='ReviewRequired';$reason='RX 6600M and coherent-memory evidence incomplete.'
        if($run.ExitCode -ne 0){$status='Failed';$reason='Vulkan initialization or model shared-memory check failed.'}
        elseif($coherent -eq 'No'){$status='Failed';$reason='AMD device reports no device-coherent memory; mixed host/GPU experts are not qualified.'}
        elseif(-not $target){$status='ReviewRequired';$reason='Selected Vulkan device could not be confirmed as RX 6600M.'}
        elseif($coherent -eq 'Yes' -and -not [string]::IsNullOrWhiteSpace($detail)){$status='Passed';$reason='Vulkan backend and model preflight passed on RX 6600M; device-coherent memory reported yes.'}
        $gate=[pscustomobject]@{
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
        $preflightRecord.Status='Completed';$preflightRecord.Phase='Complete';$preflightRecord.FailurePhase=''
        Set-Qwen36RecordProperty -Record $preflightRecord -Name 'GateStatus' -Value $status
        Set-Qwen36RecordProperty -Record $preflightRecord -Name 'GateReason' -Value $reason
        $preflightRecord.CompletedAt=(Get-Date).ToString('o')
        Write-Qwen36Json -Record $preflightRecord -Path $diagnosticPath
        $gate|Add-Member -NotePropertyName PreflightDiagnosticPath -NotePropertyValue $diagnosticPath
        Write-Qwen36Json -Record $gate -Path $GatePath
        Write-Host ('Qwen3.6 runtime gate: '+$status) -ForegroundColor Yellow
        Write-Host $reason
        Write-Host ('Gate record: '+$GatePath) -ForegroundColor DarkGray
        Write-Host ('Preflight phase record: '+$diagnosticPath) -ForegroundColor DarkGray
        return $gate
    }catch{
        $failureMessage=$_.Exception.Message;$failureType=$_.Exception.GetType().FullName;$failureStack=$_.ScriptStackTrace
        $failurePhase=[string]$preflightRecord.FailurePhase
        if($null -ne $runtimeHashWatch){
            if($runtimeHashWatch.IsRunning){$runtimeHashWatch.Stop()}
            $preflightRecord.RuntimeHashElapsedSeconds=$runtimeHashWatch.Elapsed.TotalSeconds
            $preflightRecord.RuntimeHashCompletedAt=(Get-Date).ToString('o')
        }
        $preflightRecord.Status='Failed';$preflightRecord.Phase=$failurePhase
        Set-Qwen36RecordProperty -Record $preflightRecord -Name 'FailureType' -Value $failureType
        Set-Qwen36RecordProperty -Record $preflightRecord -Name 'Failure' -Value $failureMessage
        Set-Qwen36RecordProperty -Record $preflightRecord -Name 'FailureScriptStack' -Value $failureStack
        $systemAfterFailure=$null;try{$systemAfterFailure=Get-Qwen36SystemSnapshot}catch{}
        Set-Qwen36RecordProperty -Record $preflightRecord -Name 'SystemAfterFailure' -Value $systemAfterFailure
        $preflightRecord.CompletedAt=(Get-Date).ToString('o')
        try{Write-Qwen36Json -Record $preflightRecord -Path $diagnosticPath}catch{}
        $failedGate=[pscustomobject]@{SchemaVersion=1;Status='PreflightFailed';Reason=$failureMessage;ModelId=[string]$Model.ModelId;ModelPath=$ModelPath;Executable=$exe;RuntimeId=$runtimeId;FailureType=$failureType;Failure=$failureMessage;FailureScriptStack=$failureStack;PreflightDiagnosticPath=$diagnosticPath;CheckedAt=(Get-Date).ToString('o')}
        try{Write-Qwen36Json -Record $failedGate -Path $GatePath}catch{}
        Write-Host ('RustingStrata qualification stopped during {0}: {1}' -f $failurePhase,$failureMessage) -ForegroundColor Red
        Write-Host ('Preflight diagnostic: {0}' -f $diagnosticPath) -ForegroundColor Yellow
        throw
    }
function Test-Qwen36Gate {
    param([string]$GatePath)
    if (-not (Test-Path -LiteralPath $GatePath -PathType Leaf)) { throw 'No Qwen3.6 gate record. Run option 3 first.' }
    $gate = Get-Content -LiteralPath $GatePath -Raw -Encoding UTF8 | ConvertFrom-Json
    if ([string]$gate.Status -ne 'Passed') { throw ('Qwen3.6 gate is not passed: '+[string]$gate.Status) }
    if (-not (Test-Path -LiteralPath ([string]$gate.ModelPath) -PathType Leaf)) { throw 'Qualified model is missing.' }
    if (-not (Test-Path -LiteralPath ([string]$gate.Executable) -PathType Leaf)) { throw 'Qualified executable is missing.' }
    $file = Get-Item -LiteralPath ([string]$gate.ModelPath)
    if ([Int64]$file.Length -ne [Int64]$gate.ModelBytes -or $file.LastWriteTimeUtc.ToString('o') -ne [string]$gate.ModelLastWriteTimeUtc) { throw 'Model file changed after qualification. Re-run option 3.' }
    if ((Get-Qwen36Sha256 -Path ([string]$gate.Executable)) -ne [string]$gate.RuntimeSha256) { throw 'Runtime file changed after qualification. Re-run the matching runtime qualification.' }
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
    if (-not $owner.Exists) { return [pscustomobject]@{Status='ExitedOrCrashed';Message='PID gone; state/logs preserved.'} }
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

function Start-Qwen36Server {
    param([string]$GatePath,[string]$StatePath,[string]$RunRoot)
    $gate = Test-Qwen36Gate -GatePath $GatePath
    if (Test-Path -LiteralPath $StatePath -PathType Leaf) {
        $old = Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8 | ConvertFrom-Json
        $owner = Get-Qwen36Ownership -State $old
        if ($owner.Exists) { throw ('Qwen3.6 state has a live/ambiguous PID: '+$owner.Reason) }
        Archive-Qwen36StaleState -StatePath $StatePath
    }
    if (Test-Qwen36PortListening -Port 8081) { throw 'Port 8081 already listening. Unknown process left untouched.' }

    $folder = Join-Path $RunRoot (Get-Date -Format 'yyyy-MM-dd')
    if (-not (Test-Path -LiteralPath $folder -PathType Container)) { New-Item -ItemType Directory -Path $folder -Force | Out-Null }
    $id = (Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
    $stdout = Join-Path $folder ($id+'.server.stdout.log')
    $stderr = Join-Path $folder ($id+'.server.stderr.log')
    $serverArgs = @('serve','--model',[string]$gate.ModelPath,'--gpu','--backend','vulkan','--ctx','4096','--threads','4','--addr','127.0.0.1:8081')
    $line = (@($serverArgs | ForEach-Object { ConvertTo-Qwen36Argument ([string]$_) }) -join ' ')
    $state = [pscustomobject]@{SchemaVersion=1;RunId=$id;Status='LaunchRequested';ModelId=[string]$gate.ModelId;ModelPath=[string]$gate.ModelPath;ModelSha256=[string]$gate.ModelSha256;RuntimeId=[string]$gate.RuntimeId;RuntimeEnvironment=$gate.RuntimeEnvironment;Executable=[string]$gate.Executable;RuntimeSha256=[string]$gate.RuntimeSha256;ApiBaseUri='http://127.0.0.1:8081';Port=8081;ProcessId=0;ProcessStartTimeUtc='';StdOutPath=$stdout;StdErrPath=$stderr;RequestedAt=(Get-Date).ToString('o');ResourceSamples=@();Failure=''}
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
    $stem=[System.IO.Path]::GetFileNameWithoutExtension([string]$gate.ModelPath)
    if ($apiModel.IndexOf($stem,[System.StringComparison]::OrdinalIgnoreCase) -lt 0) { $state.Status='ModelIdentityMismatch';$state.ApiModelId=$apiModel;$state.Failure='API ID does not match expected GGUF filename';Write-Qwen36Json -Record $state -Path $StatePath;throw $state.Failure }

    $request=[pscustomobject]@{model=$apiModel;messages=@([pscustomobject]@{role='user';content='Reply with exactly the text QWEN36_RUNTIME_OK.'});max_tokens=48;stream=$false}
    $smokes=New-Object System.Collections.ArrayList
    for ($i=1;$i -le 3;$i++) {
        $response=Invoke-RestMethod -Uri 'http://127.0.0.1:8081/v1/chat/completions' -Method Post -ContentType 'application/json' -Body ($request|ConvertTo-Json -Depth 10) -TimeoutSec 300
        $choices=@($response.choices|Select-Object -First 1)
        if ($choices.Count -ne 1 -or $null -eq $choices[0].message) { $state.Status='SmokeFailed';$state.Failure='No completion message at repetition '+$i;Write-Qwen36Json -Record $state -Path $StatePath;throw $state.Failure }
        $message=$choices[0].message
        if ([string]::IsNullOrWhiteSpace([string]$message.content) -and [string]::IsNullOrWhiteSpace([string]$message.reasoning_content)) { $state.Status='SmokeFailed';$state.Failure='Empty completion at repetition '+$i;Write-Qwen36Json -Record $state -Path $StatePath;throw $state.Failure }
        [void]$smokes.Add([pscustomobject]@{Repetition=$i;Response=$response;FinishReason=[string]$choices[0].finish_reason;RecordedAt=(Get-Date).ToString('o')})
        Write-Host ('Qwen3.6 API smoke '+$i+'/3 passed.') -ForegroundColor Green
    }
    $smokeRecord=[pscustomobject]@{SchemaVersion=1;RunId=$id;ModelId=[string]$gate.ModelId;ModelPath=[string]$gate.ModelPath;ModelSha256=[string]$gate.ModelSha256;RuntimeId=[string]$gate.RuntimeId;RuntimeEnvironment=$gate.RuntimeEnvironment;RuntimeSha256=[string]$gate.RuntimeSha256;ApiBaseUri='http://127.0.0.1:8081';ApiModelId=$apiModel;Request=$request;Repetitions=@($smokes.ToArray());RepetitionCount=$smokes.Count;SemanticScore='NotScored';System=(Get-Qwen36SystemSnapshot);Note='Technical smoke only, no semantic/model-role qualification.'}
    $smokePath=Join-Path $folder ($id+'.api-smoke.json')
    Write-Qwen36Json -Record $smokeRecord -Path $smokePath
    $state.Status='Running';$state.ApiModelId=$apiModel;$state.SmokeStatus='Passed';$state.SmokeRepetitions=3;$state.SmokeRecordPath=$smokePath;$state.LastHealthStatus='ok'
    Write-Qwen36Json -Record $state -Path $StatePath
    Write-Host 'Qwen3.6 healthy at http://127.0.0.1:8081. Model identity and three API smoke repetitions passed; semantics not scored.' -ForegroundColor Green
    Write-Host ('PID: '+$state.ProcessId+'; model API ID: '+$apiModel+'; smoke evidence: '+$smokePath)
    return $state
}
function Stop-Qwen36Server {
    param([string]$StatePath)
    if (-not (Test-Path -LiteralPath $StatePath -PathType Leaf)) { Write-Host 'No Qwen3.6 server state found.';return }
    $state=Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8|ConvertFrom-Json
    $owner=Get-Qwen36Ownership -State $state
    if (-not $owner.Exists) {
        $state.Status='ExitedOrCrashed'
        $state.Failure='Recorded process is absent when stop/recovery was requested.'
        $archive=$StatePath+'.exited-'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.json'
        Write-Qwen36Json -Record $state -Path $archive
        Remove-Item -LiteralPath $StatePath -Force
        Write-Host ('No running process remained. Crash/exit record preserved: '+$archive) -ForegroundColor Yellow
        return
    }
    if (-not $owner.Owned) { throw ('Refusing to stop PID: '+$owner.Reason) }

    # During a failed model load, no API generation has been issued yet. The user explicitly
    # selected Stop, so terminate only the exact owned PID and preserve the load-failure record.
    if ([string]$state.Status -in @('Loading','HealthTimeout','ExitedDuringLoad') -and [string]$state.SmokeStatus -ne 'Passed') {
        $healthReady=$false
        try {
            $probe=Invoke-RestMethod -Uri ([string]$state.ApiBaseUri+'/health') -Method Get -TimeoutSec 4
            if ([string]$probe.status -eq 'ok') { $healthReady=$true }
        } catch { }
        if (-not $healthReady) {
            $owner=Get-Qwen36Ownership -State $state
            if (-not $owner.Exists) {
                $state.Status='ExitedOrCrashed'
                $state.Failure='Process exited during failed-load recovery.'
                $archive=$StatePath+'.exited-'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.json'
                Write-Qwen36Json -Record $state -Path $archive
                Remove-Item -LiteralPath $StatePath -Force
                Write-Host ('Process already exited; record preserved: '+$archive) -ForegroundColor Yellow
                return
            }
            if (-not $owner.Owned) { throw ('PID identity changed. Termination refused: '+$owner.Reason) }
            Stop-Process -Id ([int]$state.ProcessId) -Force -ErrorAction Stop
            $stopped=$false
            for ($i=0;$i -lt 20;$i++) {
                if (-not (Get-Process -Id ([int]$state.ProcessId) -ErrorAction SilentlyContinue)) { $stopped=$true;break }
                Start-Sleep -Milliseconds 500
            }
            if (-not $stopped) { throw 'Owned failed-load process did not exit; lifecycle state preserved.' }
            $state.Status='StoppedAfterFailedLoad'
            $state.StoppedAt=(Get-Date).ToString('o')
            $state.Failure='User requested stop while the API was not healthy; no generation was issued before the health gate.'
            $archive=$StatePath+'.failed-load-stopped-'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.json'
            Write-Qwen36Json -Record $state -Path $archive
            Remove-Item -LiteralPath $StatePath -Force
            Write-Host ('Failed-load process stopped safely; record: '+$archive) -ForegroundColor Yellow
            return
        }
    }

    $health=Invoke-RestMethod -Uri ([string]$state.ApiBaseUri+'/health') -Method Get -TimeoutSec 5
    if ($null -eq $health.waiting -or [int]$health.waiting -ne 0) { throw 'Health did not confirm waiting=0. Server remains running.' }
    $unload=Invoke-RestMethod -Uri ([string]$state.ApiBaseUri+'/api/unload') -Method Post -ContentType 'application/json' -Body '{}' -TimeoutSec 60
    if ($null -ne $unload.unloaded -and -not [bool]$unload.unloaded) { throw 'RustingStrata did not confirm unload. Server remains running.' }
    $unloaded=$false
    for ($i=0;$i -lt 30;$i++) {
        try {
            $h=Invoke-RestMethod -Uri ([string]$state.ApiBaseUri+'/health') -Method Get -TimeoutSec 4
            if ($h.PSObject.Properties.Name -contains 'unloaded' -and [bool]$h.unloaded) { $unloaded=$true;break }
        } catch { }
        Start-Sleep -Seconds 2
    }
    if (-not $unloaded) { throw 'health unloaded=true was not observed; server left running.' }
    $owner=Get-Qwen36Ownership -State $state
    if ($owner.Exists -and -not $owner.Owned) { throw ('Process identity changed after unload. Stop refused: '+$owner.Reason) }
    if ($owner.Exists) {
        Stop-Process -Id ([int]$state.ProcessId) -Force -ErrorAction Stop
        $stopped=$false
        for ($i=0;$i -lt 20;$i++) {
            if (-not (Get-Process -Id ([int]$state.ProcessId) -ErrorAction SilentlyContinue)) { $stopped=$true;break }
            Start-Sleep -Milliseconds 500
        }
        if (-not $stopped) { throw 'Owned process did not exit; state preserved.' }
    }
    $state.Status='Stopped';$state.StoppedAt=(Get-Date).ToString('o');$state.LastHealthStatus='unloaded'
    $archive=$StatePath+'.stopped-'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.json'
    Write-Qwen36Json -Record $state -Path $archive
    Remove-Item -LiteralPath $StatePath -Force
    Write-Host ('Qwen3.6 unloaded; owned process stopped. Record: '+$archive) -ForegroundColor Green
}

function Invoke-Qwen36Benchmark {
    param([string]$GatePath,[string]$RunRoot)
    $gate=Test-Qwen36Gate -GatePath $GatePath
    if (Test-Qwen36PortListening -Port 8081) { throw 'Port 8081 is occupied. Stop Qwen3.6 first.' }
    $benchArgs=@('bench','--model',[string]$gate.ModelPath,'--gpu','--backend','vulkan','--ctx','4096','--pp','512,2048','--tg','128','--reps','2','--threads','4')
    $runtimeEnvironment = @{}
    if ($gate.PSObject.Properties.Name -contains 'RuntimeEnvironment' -and $null -ne $gate.RuntimeEnvironment) { foreach ($property in $gate.RuntimeEnvironment.PSObject.Properties) { $runtimeEnvironment[$property.Name] = [string]$property.Value } }
    $run=Invoke-Qwen36Cli -Executable ([string]$gate.Executable) -Arguments $benchArgs -ModelId ([string]$gate.ModelId) -ModelPath ([string]$gate.ModelPath) -ModelHash ([string]$gate.ModelSha256) -RuntimeHash ([string]$gate.RuntimeSha256) -Label ('RustingStrata Qwen3.6 technical benchmark: '+[string]$gate.RuntimeId) -RunRoot $RunRoot -CooldownSeconds 60 -RuntimeId ([string]$gate.RuntimeId) -EnvironmentVariables $runtimeEnvironment
    if ($run.ExitCode -ne 0) { Write-Host ('Technical benchmark failed with exit code '+$run.ExitCode+'. No retry.') -ForegroundColor Red }
}
