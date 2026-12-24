# Qwen3.6 / RustingStrata v1.8.8 lifecycle adapter.
# Windows PowerShell 5.1. Separate from the KoboldCpp Runtime Manager.

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

function Get-Qwen36Sha256 {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw ('File not found: ' + $Path) }
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}
function Write-Qwen36Json {
    param($Record,[string]$Path)
    $parent=Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $parent -PathType Container)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
    $temp=$Path+'.'+[Guid]::NewGuid().ToString('N')+'.tmp'
    try { $Record | ConvertTo-Json -Depth 24 | Set-Content -LiteralPath $temp -Encoding UTF8; Move-Item -LiteralPath $temp -Destination $Path -Force }
    finally { if (Test-Path -LiteralPath $temp -PathType Leaf) { Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue } }
}
function ConvertTo-Qwen36Arg {
    param([AllowEmptyString()][string]$Value)
    if ($Value -notmatch '[\s"]') { return $Value }
    return '"' + $Value.Replace('"','\"') + '"'
}
function Get-Qwen36System {
    $osCaption='';$osVersion='';$osBuild='';$gpu=@();$drivers=@();$total=$null;$free=$null
    try { $o=Get-CimInstance Win32_OperatingSystem;$osCaption=[string]$o.Caption;$osVersion=[string]$o.Version;$osBuild=[string]$o.BuildNumber;$total=[Int64]$o.TotalVisibleMemorySize*1KB;$free=[Int64]$o.FreePhysicalMemory*1KB } catch { }
    try { foreach($a in @(Get-CimInstance Win32_VideoController)) { $gpu+=([string]$a.Name);$drivers+=([string]$a.DriverVersion) } } catch { }
    return [pscustomobject]@{ComputerName=$env:COMPUTERNAME;OS=$osCaption;OSVersion=$osVersion;OSBuild=$osBuild;GPUs=@($gpu);GpuDriverVersions=@($drivers);TotalPhysicalMemoryBytes=$total;FreePhysicalMemoryBytes=$free;LogicalProcessors=[Environment]::ProcessorCount;CpuTemperature='Not measured';DedicatedGpuMemory='Not measured'}
}
function Test-Qwen36Port {
    param([int]$Port=8081)
    try { return (@(Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction Stop).Count -gt 0) }
    catch {
        $c=New-Object System.Net.Sockets.TcpClient
        try { $a=$c.BeginConnect('127.0.0.1',$Port,$null,$null);if(-not $a.AsyncWaitHandle.WaitOne(300)){return $false};try{$c.EndConnect($a);return $true}catch{return $false} }
        finally { $c.Close() }
    }
}
function Get-Qwen36Runtime {
    param($Model)
    $r=@($Model.RuntimeCandidates | Where-Object { [string]$_.RuntimeId -eq 'RustingStrata-1.8.8-Vulkan' })
    if($r.Count -ne 1){throw 'Registry must contain one RustingStrata 1.8.8 Vulkan runtime candidate.'}
    return $r[0]
}
function Invoke-Qwen36Cli {
    param([string]$Executable,[string[]]$Arguments,[string]$ModelId,[string]$ModelPath,[string]$ModelHash,[string]$RuntimeHash,[string]$Label,[string]$RunRoot,[int]$Cooldown=30)
    if(-not(Test-Path -LiteralPath $Executable -PathType Leaf)){throw('Executable missing: '+$Executable)}
    $folder=Join-Path $RunRoot (Get-Date -Format 'yyyy-MM-dd')
    if(-not(Test-Path -LiteralPath $folder -PathType Container)){New-Item -ItemType Directory -Path $folder -Force|Out-Null}
    $id=(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
    $out=Join-Path $folder ($id+'.stdout.tmp');$err=Join-Path $folder ($id+'.stderr.tmp')
    $line=(@($Arguments|ForEach-Object{ConvertTo-Qwen36Arg ([string]$_)}) -join ' ')
    $oldV=$env:STRATA_VERBOSE;$oldU=$env:STRATA_NO_UPDATE_CHECK;$exit=-999;$failure=''
    try {
        $env:STRATA_VERBOSE='1';$env:STRATA_NO_UPDATE_CHECK='1'
        $p=Start-Process -FilePath $Executable -ArgumentList $line -WorkingDirectory (Split-Path -Parent $Executable) -PassThru -Wait -RedirectStandardOutput $out -RedirectStandardError $err
        $exit=[int]$p.ExitCode
    } catch { $failure=$_.Exception.Message }
    finally {
        if($null -eq $oldV){Remove-Item Env:\STRATA_VERBOSE -ErrorAction SilentlyContinue}else{$env:STRATA_VERBOSE=$oldV}
        if($null -eq $oldU){Remove-Item Env:\STRATA_NO_UPDATE_CHECK -ErrorAction SilentlyContinue}else{$env:STRATA_NO_UPDATE_CHECK=$oldU}
    }
    $stdout='';$stderr=''
    if(Test-Path -LiteralPath $out -PathType Leaf){$stdout=Get-Content -LiteralPath $out -Raw -Encoding UTF8;Remove-Item -LiteralPath $out -Force}
    if(Test-Path -LiteralPath $err -PathType Leaf){$stderr=Get-Content -LiteralPath $err -Raw -Encoding UTF8;Remove-Item -LiteralPath $err -Force}
    $record=[pscustomobject]@{SchemaVersion=1;RunId=$id;Label=$Label;ModelId=$ModelId;RuntimeId='RustingStrata-1.8.8-Vulkan';ModelPath=$ModelPath;ModelSha256=$ModelHash;Executable=$Executable;RuntimeSha256=$RuntimeHash;Arguments=@($Arguments);CommandLine=($Executable+' '+$line);StartedAt=(Get-Date).ToString('o');ExitCode=$exit;ProcessError=$failure;StdOut=$stdout;StdErr=$stderr;System=(Get-Qwen36System);CooldownSeconds=$Cooldown;TemperatureMeasured=$false;Note='Technical runtime evidence only; no semantic/role score.'}
    $json=Join-Path $folder ($id+'.json');Write-Qwen36Json -Record $record -Path $json
    @('RunId: '+$id,'Label: '+$Label,'Model: '+$ModelId,'ModelPath: '+$ModelPath,'ModelSHA256: '+$ModelHash,'RuntimeSHA256: '+$RuntimeHash,'ExitCode: '+$exit,'Command: '+$record.CommandLine,'','--- STDOUT ---',$stdout,'','--- STDERR ---',$stderr,'JSON: '+$json)|Set-Content -LiteralPath (Join-Path $folder ($id+'.txt')) -Encoding UTF8
    Write-Host ('Evidence JSON: '+$json) -ForegroundColor DarkGray
    if($Cooldown -gt 0){Write-Host ('Cooldown: '+$Cooldown+' seconds (not temperature control).') -ForegroundColor DarkYellow;Start-Sleep -Seconds $Cooldown}
    return [pscustomobject]@{Record=$record;ExitCode=$exit}
}

function Invoke-Qwen36Preflight {
    param([string]$WorkspaceRoot,$Model,[string]$ModelPath,$Runtime,[string]$RunRoot,[string]$GatePath)
    $exe=[System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot ([string]$Runtime.ExecutableRelativePath)))
    if(-not(Test-Path -LiteralPath $exe -PathType Leaf)){throw('RustingStrata v1.8.8 missing. Run the Qwen3.6 runtime download option: '+$exe)}
    $expectedModel=([string]$Model.KnownSha256).ToLowerInvariant();$expectedExe=([string]$Runtime.ExpectedSha256).ToLowerInvariant()
    if($expectedModel -notmatch '^[0-9a-f]{64}$' -or $expectedExe -notmatch '^[0-9a-f]{64}$'){throw 'Registry model/runtime SHA-256 pins are missing or invalid.'}
    Write-Host 'Reading the full model file once for SHA-256 verification. Do not run another large file scan at the same time.' -ForegroundColor Yellow
    $info=Get-Item -LiteralPath $ModelPath;$actualModel=Get-Qwen36Sha256 -Path $ModelPath
    if($actualModel -ne $expectedModel){$r=[pscustomobject]@{SchemaVersion=1;Status='ModelHashMismatch';Expected=$expectedModel;Actual=$actualModel;ModelPath=$ModelPath;CheckedAt=(Get-Date).ToString('o')};Write-Qwen36Json -Record $r -Path $GatePath;throw 'Qwen3.6 model SHA-256 mismatch. No runtime check or model load was started.'}
    $actualExe=Get-Qwen36Sha256 -Path $exe
    if($actualExe -ne $expectedExe){$r=[pscustomobject]@{SchemaVersion=1;Status='RuntimeHashMismatch';Expected=$expectedExe;Actual=$actualExe;Executable=$exe;CheckedAt=(Get-Date).ToString('o')};Write-Qwen36Json -Record $r -Path $GatePath;throw 'RustingStrata executable SHA-256 mismatch. No runtime check was started.'}
    $args=@('check','--model',$ModelPath,'--backend','vulkan')
    $run=Invoke-Qwen36Cli -Executable $exe -Arguments $args -ModelId ([string]$Model.ModelId) -ModelPath $ModelPath -ModelHash $actualModel -RuntimeHash $actualExe -Label 'RustingStrata Qwen3.6 Vulkan capability check' -RunRoot $RunRoot -Cooldown 30
    $diagnostic=[string]$run.Record.StdOut+[Environment]::NewLine+[string]$run.Record.StdErr
    # RustingStrata v1.8.8's `check` command opens the Vulkan backend and runs its no-weight-upload
    # SPIR-V/shared-memory preflight. Backend initialization itself refuses Vulkan <1.3,
    # unsupported subgroup sizes/features, and logs the selected device/coherent-memory status.
    $vulkan='';$deviceLine=''
    foreach($line in @($diagnostic -split '[\r\n]+')){
        if($line -match '(?i)\bvulkan\s*:'){$vulkan=[string]$line}
        if($line -match '(?i)\bvulkan device\s+\d+\s*:\s*(.+)
    Write-Qwen36Json -Record $gate -Path $GatePath
    Write-Host ('Qwen3.6 hardware/runtime gate: '+$status) -ForegroundColor $(if($status -eq 'Passed'){'Green'}elseif($status -eq 'Failed'){'Red'}else{'Yellow'})
    Write-Host $reason
    Write-Host ('Gate record: '+$GatePath) -ForegroundColor DarkGray
    return $gate
}

function Test-Qwen36Gate {
    param([string]$GatePath)
    if(-not(Test-Path -LiteralPath $GatePath -PathType Leaf)){throw 'No Qwen3.6 gate record. Run the capability preflight first.'}
    $g=Get-Content -LiteralPath $GatePath -Raw -Encoding UTF8|ConvertFrom-Json
    if([string]$g.Status -ne 'Passed'){throw('Qwen3.6 gate is not passed: '+[string]$g.Status)}
    if(-not(Test-Path -LiteralPath ([string]$g.ModelPath) -PathType Leaf) -or -not(Test-Path -LiteralPath ([string]$g.Executable) -PathType Leaf)){throw 'Qualified model or runtime file is missing.'}
    $f=Get-Item -LiteralPath ([string]$g.ModelPath)
    if([Int64]$f.Length -ne [Int64]$g.ModelBytes -or $f.LastWriteTimeUtc.ToString('o') -ne [string]$g.ModelLastWriteTimeUtc){throw 'Model file metadata changed after qualification; rerun the SHA-256 preflight.'}
    if((Get-Qwen36Sha256 -Path ([string]$g.Executable)) -ne [string]$g.RuntimeSha256){throw 'Runtime executable changed after qualification; rerun the preflight.'}
    return $g
}

function Get-Qwen36Ownership {
    param($State)
    $id=[int]$State.ProcessId
    if($id -le 0){return [pscustomobject]@{Exists=$false;Owned=$false;Reason='No PID recorded'}}
    $c=$null;try{$c=Get-CimInstance Win32_Process -Filter ('ProcessId = '+$id) -ErrorAction Stop}catch{}
    if($null -eq $c){return [pscustomobject]@{Exists=$false;Owned=$false;Reason='Recorded process is absent'}}
    $exe=[System.IO.Path]::GetFullPath([string]$State.Executable)
    if([string]::IsNullOrWhiteSpace([string]$c.ExecutablePath) -or -not [string]::Equals([System.IO.Path]::GetFullPath([string]$c.ExecutablePath),$exe,[System.StringComparison]::OrdinalIgnoreCase)){return [pscustomobject]@{Exists=$true;Owned=$false;Reason='Executable path does not match'}}
    $cmd=[string]$c.CommandLine
    if($cmd.IndexOf([string]$State.ModelPath,[System.StringComparison]::OrdinalIgnoreCase) -lt 0 -or $cmd.IndexOf('127.0.0.1:8081',[System.StringComparison]::OrdinalIgnoreCase) -lt 0){return [pscustomobject]@{Exists=$true;Owned=$false;Reason='Command line/model/port identity does not match'}}
    try{$p=Get-Process -Id $id -ErrorAction Stop;$actual=$p.StartTime.ToUniversalTime();$expected=[DateTime]::Parse([string]$State.ProcessStartTimeUtc).ToUniversalTime();if([Math]::Abs(($actual-$expected).TotalSeconds) -gt 2){return [pscustomobject]@{Exists=$true;Owned=$false;Reason='Process start time does not match'}}}catch{return [pscustomobject]@{Exists=$true;Owned=$false;Reason='Process start time could not be verified'}}
    return [pscustomobject]@{Exists=$true;Owned=$true;Reason='Executable, PID, command line, model, port and start time match'}
}
function Get-Qwen36Status {
    param([string]$StatePath)
    if(-not(Test-Path -LiteralPath $StatePath -PathType Leaf)){return [pscustomobject]@{Status='Stopped';Message='No owned server is recorded.'}}
    $s=Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8|ConvertFrom-Json
    $o=Get-Qwen36Ownership -State $s
    if(-not $o.Exists){return [pscustomobject]@{Status='ExitedOrCrashed';Message='Recorded process is gone; logs/state are preserved.'}}
    if(-not $o.Owned){return [pscustomobject]@{Status='PIDIdentityMismatch';Message=$o.Reason+'; do not stop this PID.'}}
    try{$h=Invoke-RestMethod -Uri ([string]$s.ApiBaseUri+'/health') -Method Get -TimeoutSec 4;return [pscustomobject]@{Status=[string]$h.status;Message=('Owned process verified; waiting='+[string]$h.waiting)}}catch{return [pscustomobject]@{Status='HealthUnavailable';Message='Owned PID exists but /health is unavailable.'}}
}
function Archive-Qwen36StaleState {
    param([string]$StatePath)
    if(-not(Test-Path -LiteralPath $StatePath -PathType Leaf)){Write-Host 'No stale state exists.';return}
    $s=Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8|ConvertFrom-Json
    $o=Get-Qwen36Ownership -State $s
    if($o.Exists){throw('State not archived because PID still exists: '+$o.Reason)}
    $dst=$StatePath+'.exited-'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.json'
    Move-Item -LiteralPath $StatePath -Destination $dst
    Write-Host ('Exited/crashed state preserved as: '+$dst) -ForegroundColor Yellow
}

function Start-Qwen36Server {
    param([string]$GatePath,[string]$StatePath,[string]$RunRoot)
    $g=Test-Qwen36Gate -GatePath $GatePath
    if(Test-Path -LiteralPath $StatePath -PathType Leaf){$s=Get-Qwen36Status -StatePath $StatePath;if($s.Status -eq 'ExitedOrCrashed'){Archive-Qwen36StaleState -StatePath $StatePath}else{throw('Lifecycle state already exists: '+$s.Status+'. '+$s.Message)}}
    if(Test-Qwen36Port){throw 'Port 8081 is already listening. LocalAI refuses to attach to or terminate an unknown process.'}
    $folder=Join-Path $RunRoot (Get-Date -Format 'yyyy-MM-dd')
    if(-not(Test-Path -LiteralPath $folder -PathType Container)){New-Item -ItemType Directory -Path $folder -Force|Out-Null}
    $id=(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
    $out=Join-Path $folder ($id+'.server.stdout.log');$err=Join-Path $folder ($id+'.server.stderr.log')
    $args=@('serve','--model',[string]$g.ModelPath,'--gpu','--backend','vulkan','--ctx','4096','--threads','4','--addr','127.0.0.1:8081')
    $line=(@($args|ForEach-Object{ConvertTo-Qwen36Arg ([string]$_)}) -join ' ')
    $s=[pscustomobject]@{SchemaVersion=1;RunId=$id;Status='LaunchRequested';ModelId=[string]$g.ModelId;ModelPath=[string]$g.ModelPath;ModelSha256=[string]$g.ModelSha256;Executable=[string]$g.Executable;RuntimeSha256=[string]$g.RuntimeSha256;ApiBaseUri='http://127.0.0.1:8081';Port=8081;Arguments=@($args);CommandLine=([string]$g.Executable+' '+$line);ProcessId=0;ProcessStartTimeUtc='';StdOutPath=$out;StdErrPath=$err;RequestedAt=(Get-Date).ToString('o');Failure=''}
    Write-Qwen36Json -Record $s -Path $StatePath
    $oldV=$env:STRATA_VERBOSE;$oldU=$env:STRATA_NO_UPDATE_CHECK
    try{$env:STRATA_VERBOSE='1';$env:STRATA_NO_UPDATE_CHECK='1';$p=Start-Process -FilePath ([string]$g.Executable) -ArgumentList $line -WorkingDirectory (Split-Path -Parent ([string]$g.Executable)) -PassThru -RedirectStandardOutput $out -RedirectStandardError $err}
    catch{$s.Status='LaunchFailed';$s.Failure=$_.Exception.Message;Write-Qwen36Json -Record $s -Path $StatePath;throw}
    finally{if($null -eq $oldV){Remove-Item Env:\STRATA_VERBOSE -ErrorAction SilentlyContinue}else{$env:STRATA_VERBOSE=$oldV};if($null -eq $oldU){Remove-Item Env:\STRATA_NO_UPDATE_CHECK -ErrorAction SilentlyContinue}else{$env:STRATA_NO_UPDATE_CHECK=$oldU}}
    try{$p.PriorityClass=[System.Diagnostics.ProcessPriorityClass]::BelowNormal}catch{Write-Host 'Could not lower server priority; the engine remains capped at four worker threads.' -ForegroundColor Yellow}
    Start-Sleep -Seconds 2;$p.Refresh()
    if($p.HasExited){$s.Status='ExitedDuringStartup';$s.Failure=('Process exit code '+$p.ExitCode);Write-Qwen36Json -Record $s -Path $StatePath;throw $s.Failure}
    $s.ProcessId=[int]$p.Id;$s.ProcessStartTimeUtc=$p.StartTime.ToUniversalTime().ToString('o');$s.Status='Loading';Write-Qwen36Json -Record $s -Path $StatePath
    Write-Host 'Loading Qwen3.6. Waiting for the isolated loopback health endpoint.' -ForegroundColor Cyan
    $deadline=(Get-Date).AddMinutes(10);$next=(Get-Date).AddSeconds(30);$samples=New-Object System.Collections.ArrayList;$health=$null
    while((Get-Date) -lt $deadline){
        $p.Refresh();if($p.HasExited){break}
        try{$health=Invoke-RestMethod -Uri 'http://127.0.0.1:8081/health' -Method Get -TimeoutSec 4;if([string]$health.status -eq 'ok'){break}}catch{}
        if($samples.Count -lt 60 -and ($samples.Count -eq 0 -or ((Get-Date)-[DateTime]::Parse([string]$samples[$samples.Count-1].At)).TotalSeconds -ge 10)){
            try{$os=Get-CimInstance Win32_OperatingSystem;$p.Refresh();[void]$samples.Add([pscustomobject]@{At=(Get-Date).ToString('o');WorkingSetBytes=[Int64]$p.WorkingSet64;PrivateBytes=[Int64]$p.PrivateMemorySize64;PeakWorkingSetBytes=[Int64]$p.PeakWorkingSet64;FreePhysicalMemoryBytes=([Int64]$os.FreePhysicalMemory*1KB)})}catch{}
        }
        if((Get-Date) -ge $next){Write-Host ('Still loading; PID '+$p.Id+'.');$next=(Get-Date).AddSeconds(30)}
        Start-Sleep -Seconds 5
    }
    $s.ResourceSamples=@($samples.ToArray())
    $p.Refresh()
    if($p.HasExited){$s.Status='ExitedDuringLoad';$s.Failure=('Process exit code '+$p.ExitCode);Write-Qwen36Json -Record $s -Path $StatePath;throw($s.Failure+'. Logs preserved.')}
    if($null -eq $health -or [string]$health.status -ne 'ok'){$s.Status='HealthTimeout';$s.Failure='No healthy response within ten minutes. State/logs preserved; do not start another instance.';Write-Qwen36Json -Record $s -Path $StatePath;throw $s.Failure}
    $models=Invoke-RestMethod -Uri 'http://127.0.0.1:8081/v1/models' -Method Get -TimeoutSec 15
    $items=@($models.data)
    if($items.Count -lt 1 -or [string]::IsNullOrWhiteSpace([string]$items[0].id)){$s.Status='ModelIdentityUnavailable';$s.Failure='/v1/models returned no model identity.';Write-Qwen36Json -Record $s -Path $StatePath;throw $s.Failure}
    $apiId=[string]$items[0].id;$stem=[System.IO.Path]::GetFileNameWithoutExtension([string]$g.ModelPath)
    if($apiId.IndexOf($stem,[System.StringComparison]::OrdinalIgnoreCase) -lt 0){$s.Status='ModelIdentityMismatch';$s.Failure=('API model ID does not match expected GGUF name: '+$apiId);$s.ApiModelId=$apiId;Write-Qwen36Json -Record $s -Path $StatePath;throw $s.Failure}
    $request=[pscustomobject]@{model=$apiId;messages=@([pscustomobject]@{role='user';content='Reply with exactly the text QWEN36_RUNTIME_OK.'});max_tokens=48;stream=$false}
    $smokeRuns=New-Object System.Collections.ArrayList
    for($smokeIndex=1;$smokeIndex -le 3;$smokeIndex++){
        $smokeStarted=(Get-Date).ToString('o')
        $smoke=Invoke-RestMethod -Uri 'http://127.0.0.1:8081/v1/chat/completions' -Method Post -ContentType 'application/json' -Body ($request|ConvertTo-Json -Depth 10) -TimeoutSec 300
        $choice=@($smoke.choices|Select-Object -First 1)
        if($choice.Count -ne 1 -or $null -eq $choice[0].message){$s.Status='SmokeFailed';$s.Failure=('API smoke repetition '+$smokeIndex+' returned no message.');Write-Qwen36Json -Record $s -Path $StatePath;throw $s.Failure}
        $msg=$choice[0].message;$content=[string]$msg.content;$reasoning=[string]$msg.reasoning_content
        if([string]::IsNullOrWhiteSpace($content) -and [string]::IsNullOrWhiteSpace($reasoning)){$s.Status='SmokeFailed';$s.Failure=('API smoke repetition '+$smokeIndex+' returned empty content and reasoning.');Write-Qwen36Json -Record $s -Path $StatePath;throw $s.Failure}
        [void]$smokeRuns.Add([pscustomobject]@{Repetition=$smokeIndex;StartedAt=$smokeStarted;EndedAt=(Get-Date).ToString('o');Response=$smoke;FinishReason=[string]$choice[0].finish_reason;ContentCharacters=$content.Length;ReasoningCharacters=$reasoning.Length})
        Write-Host ('Qwen3.6 API smoke {0}/3 completed.' -f $smokeIndex) -ForegroundColor Green
    }
    $smokeRecord=[pscustomobject]@{SchemaVersion=1;RunId=$id;RuntimeId='RustingStrata-1.8.8-Vulkan';ModelId=[string]$g.ModelId;ModelPath=[string]$g.ModelPath;ModelSha256=[string]$g.ModelSha256;RuntimeSha256=[string]$g.RuntimeSha256;ApiBaseUri='http://127.0.0.1:8081';ApiModelId=$apiId;Request=$request;Repetitions=@($smokeRuns.ToArray());RepetitionCount=$smokeRuns.Count;SemanticScore='NotScored';System=(Get-Qwen36System);Note='Three technical API smoke repetitions only. No semantic/role qualification.'}
    $smokePath=Join-Path $folder ($id+'.api-smoke.json');Write-Qwen36Json -Record $smokeRecord -Path $smokePath
    $s.Status='Running';$s.ApiModelId=$apiId;$s.SmokeStatus='Passed';$s.SmokeRepetitions=3;$s.SmokeRecordPath=$smokePath;$s.StartedAt=(Get-Date).ToString('o')
    Write-Qwen36Json -Record $s -Path $StatePath
    Write-Host 'Qwen3.6 server is healthy at http://127.0.0.1:8081. Model identity and API smoke passed; semantic quality is not scored.' -ForegroundColor Green
    Write-Host ('PID: '+$s.ProcessId+' | API model: '+$apiId+' | Smoke record: '+$smokePath)
    return $s
}

function Stop-Qwen36Server {
    param([string]$StatePath)
    if(-not(Test-Path -LiteralPath $StatePath -PathType Leaf)){Write-Host 'No LocalAI-owned Qwen3.6 server is recorded.';return}
    $s=Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8|ConvertFrom-Json;$o=Get-Qwen36Ownership -State $s
    if(-not $o.Exists){$s.Status='ExitedOrCrashed';$s.Failure='Recorded process was already absent; nothing was stopped.';Write-Qwen36Json -Record $s -Path $StatePath;throw 'Recorded Qwen3.6 process is gone. State and logs were preserved.'}
    if(-not $o.Owned){throw('Refusing to stop PID '+$s.ProcessId+': '+$o.Reason)}
    $health=Invoke-RestMethod -Uri ([string]$s.ApiBaseUri+'/health') -Method Get -TimeoutSec 5
    if($null -eq $health.waiting -or [int]$health.waiting -ne 0){throw 'Health did not confirm zero waiting/active requests. Server remains running.'}
    Write-Host 'Unloading the Qwen3.6 model through /api/unload...'
    [void](Invoke-RestMethod -Uri ([string]$s.ApiBaseUri+'/api/unload') -Method Post -ContentType 'application/json' -Body '{}' -TimeoutSec 60)
    $unloaded=$false
    for($i=0;$i -lt 30;$i++){try{$h=Invoke-RestMethod -Uri ([string]$s.ApiBaseUri+'/health') -Method Get -TimeoutSec 4;if(($h.PSObject.Properties.Name -contains 'unloaded' -and [bool]$h.unloaded) -or [string]$h.status -eq 'no model'){$unloaded=$true;break}}catch{};Start-Sleep -Seconds 2}
    if(-not $unloaded){throw 'RustingStrata did not confirm unload. Process was not stopped.'}
    $o=Get-Qwen36Ownership -State $s
    if(-not $o.Exists -or -not $o.Owned){throw('Process ownership changed after unload; termination refused. '+$o.Reason)}
    Stop-Process -Id ([int]$s.ProcessId) -Force -ErrorAction Stop
    $stopped=$false;for($i=0;$i -lt 20;$i++){if(-not(Get-Process -Id ([int]$s.ProcessId) -ErrorAction SilentlyContinue)){$stopped=$true;break};Start-Sleep -Milliseconds 500}
    if(-not $stopped){throw 'Owned process did not exit; lifecycle record was retained.'}
    $s.Status='Stopped';$s.StoppedAt=(Get-Date).ToString('o');$s.LastHealthStatus='unloaded'
    $archive=$StatePath+'.stopped-'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.json';Write-Qwen36Json -Record $s -Path $archive;Remove-Item -LiteralPath $StatePath -Force
    Write-Host ('Qwen3.6 unloaded; exact LocalAI-owned process stopped. Record: '+$archive) -ForegroundColor Green
}

function Invoke-Qwen36Benchmark {
    param([string]$GatePath,[string]$RunRoot)
    $g=Test-Qwen36Gate -GatePath $GatePath
    if(Test-Qwen36Port){throw 'Port 8081 is occupied. Stop the owned server before using the CLI benchmark.'}
    $ready=Read-Host 'Unload other large models and confirm the laptop is clear. Type READY for the 4096-context technical benchmark'
    if($ready -cne 'READY'){Write-Host 'Benchmark cancelled.';return}
    $args=@('bench','--model',[string]$g.ModelPath,'--gpu','--backend','vulkan','--ctx','4096','--pp','512,2048','--tg','128','--reps','2','--threads','4')
    $result=Invoke-Qwen36Cli -Executable ([string]$g.Executable) -Arguments $args -ModelId ([string]$g.ModelId) -ModelPath ([string]$g.ModelPath) -ModelHash ([string]$g.ModelSha256) -RuntimeHash ([string]$g.RuntimeSha256) -Label 'RustingStrata Qwen3.6 Vulkan technical benchmark' -RunRoot $RunRoot -Cooldown 60
    if($result.ExitCode -ne 0){Write-Host ('Benchmark failed with exit code '+$result.ExitCode+'. No automatic retry.') -ForegroundColor Red}
}
){$deviceLine=[string]$Matches[1]}
    }
    $coherent='NotReported'
    if($diagnostic -match '(?i)device-coherent memory\s+yes'){$coherent='Yes'}
    elseif($diagnostic -match '(?i)device-coherent memory\s+no'){$coherent='No'}
    $targetGpuMatched=($deviceLine -match '(?i)RX\s*6600M')
    $status='ReviewRequired'
    $reason='Vulkan backend preflight did not provide complete target-GPU/coherent-memory evidence. No server or inference was started.'
    if($run.ExitCode -ne 0){$status='Failed';$reason='RustingStrata Vulkan backend initialization or model shared-memory preflight failed. See captured error and capability transcript.'}
    elseif($coherent -eq 'No'){$status='Failed';$reason='The AMD adapter reports no device-coherent memory; the mixed VRAM/host expert path would be unreliable/slow.'}
    elseif(-not $targetGpuMatched){$status='ReviewRequired';$reason='The selected Vulkan device could not be confirmed as the laptop RX 6600M. No server or inference was started.'}
    elseif($coherent -eq 'Yes' -and -not [string]::IsNullOrWhiteSpace($vulkan)){$status='Passed';$reason='RustingStrata v1.8.8 Vulkan backend initialization and no-weight-upload model preflight passed on the RX 6600M; Vulkan requirements are enforced by backend initialization and device-coherent memory was explicitly reported yes.'}
    $gate=[pscustomobject]@{SchemaVersion=1;QualificationId=$run.Record.RunId;Status=$status;Reason=$reason;ModelId=[string]$Model.ModelId;ModelPath=$ModelPath;ModelBytes=[Int64]$info.Length;ModelLastWriteTimeUtc=$info.LastWriteTimeUtc.ToString('o');ModelSha256=$actualModel;RuntimeId='RustingStrata-1.8.8-Vulkan';RuntimeVersion='1.8.8';Executable=$exe;RuntimeSha256=$actualExe;Backend='Vulkan';SelectedDeviceLine=$deviceLine;BackendDetailLine=$vulkan;TargetGpuMatched=$targetGpuMatched;DeviceCoherentMemory=$coherent;VulkanApiVersion='Backend initialization requires >=1.3 (actual version not printed by check)';SubgroupSize='Backend initialization requires supported subgroup 32 or fixed64 (actual size not printed by check)';CheckExitCode=$run.ExitCode;CheckStdOut=[string]$run.Record.StdOut;CheckStdErr=[string]$run.Record.StdErr;System=(Get-Qwen36System);CheckedAt=(Get-Date).ToString('o');CheckScope='No model weights uploaded; no inference performed. Vulkan backend initialized and required SPIR-V/shared-memory pairs checked.';Note='Technical compatibility gate only. Does not qualify semantic quality or a model role.'}
    Write-Qwen36Json -Record $gate -Path $GatePath
    Write-Host ('Qwen3.6 hardware/runtime gate: '+$status) -ForegroundColor $(if($status -eq 'Passed'){'Green'}elseif($status -eq 'Failed'){'Red'}else{'Yellow'})
    Write-Host $reason
    Write-Host ('Gate record: '+$GatePath) -ForegroundColor DarkGray
    return $gate
}

function Test-Qwen36Gate {
    param([string]$GatePath)
    if(-not(Test-Path -LiteralPath $GatePath -PathType Leaf)){throw 'No Qwen3.6 gate record. Run the capability preflight first.'}
    $g=Get-Content -LiteralPath $GatePath -Raw -Encoding UTF8|ConvertFrom-Json
    if([string]$g.Status -ne 'Passed'){throw('Qwen3.6 gate is not passed: '+[string]$g.Status)}
    if(-not(Test-Path -LiteralPath ([string]$g.ModelPath) -PathType Leaf) -or -not(Test-Path -LiteralPath ([string]$g.Executable) -PathType Leaf)){throw 'Qualified model or runtime file is missing.'}
    $f=Get-Item -LiteralPath ([string]$g.ModelPath)
    if([Int64]$f.Length -ne [Int64]$g.ModelBytes -or $f.LastWriteTimeUtc.ToString('o') -ne [string]$g.ModelLastWriteTimeUtc){throw 'Model file metadata changed after qualification; rerun the SHA-256 preflight.'}
    if((Get-Qwen36Sha256 -Path ([string]$g.Executable)) -ne [string]$g.RuntimeSha256){throw 'Runtime executable changed after qualification; rerun the preflight.'}
    return $g
}

function Get-Qwen36Ownership {
    param($State)
    $id=[int]$State.ProcessId
    if($id -le 0){return [pscustomobject]@{Exists=$false;Owned=$false;Reason='No PID recorded'}}
    $c=$null;try{$c=Get-CimInstance Win32_Process -Filter ('ProcessId = '+$id) -ErrorAction Stop}catch{}
    if($null -eq $c){return [pscustomobject]@{Exists=$false;Owned=$false;Reason='Recorded process is absent'}}
    $exe=[System.IO.Path]::GetFullPath([string]$State.Executable)
    if([string]::IsNullOrWhiteSpace([string]$c.ExecutablePath) -or -not [string]::Equals([System.IO.Path]::GetFullPath([string]$c.ExecutablePath),$exe,[System.StringComparison]::OrdinalIgnoreCase)){return [pscustomobject]@{Exists=$true;Owned=$false;Reason='Executable path does not match'}}
    $cmd=[string]$c.CommandLine
    if($cmd.IndexOf([string]$State.ModelPath,[System.StringComparison]::OrdinalIgnoreCase) -lt 0 -or $cmd.IndexOf('127.0.0.1:8081',[System.StringComparison]::OrdinalIgnoreCase) -lt 0){return [pscustomobject]@{Exists=$true;Owned=$false;Reason='Command line/model/port identity does not match'}}
    try{$p=Get-Process -Id $id -ErrorAction Stop;$actual=$p.StartTime.ToUniversalTime();$expected=[DateTime]::Parse([string]$State.ProcessStartTimeUtc).ToUniversalTime();if([Math]::Abs(($actual-$expected).TotalSeconds) -gt 2){return [pscustomobject]@{Exists=$true;Owned=$false;Reason='Process start time does not match'}}}catch{return [pscustomobject]@{Exists=$true;Owned=$false;Reason='Process start time could not be verified'}}
    return [pscustomobject]@{Exists=$true;Owned=$true;Reason='Executable, PID, command line, model, port and start time match'}
}
function Get-Qwen36Status {
    param([string]$StatePath)
    if(-not(Test-Path -LiteralPath $StatePath -PathType Leaf)){return [pscustomobject]@{Status='Stopped';Message='No owned server is recorded.'}}
    $s=Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8|ConvertFrom-Json
    $o=Get-Qwen36Ownership -State $s
    if(-not $o.Exists){return [pscustomobject]@{Status='ExitedOrCrashed';Message='Recorded process is gone; logs/state are preserved.'}}
    if(-not $o.Owned){return [pscustomobject]@{Status='PIDIdentityMismatch';Message=$o.Reason+'; do not stop this PID.'}}
    try{$h=Invoke-RestMethod -Uri ([string]$s.ApiBaseUri+'/health') -Method Get -TimeoutSec 4;return [pscustomobject]@{Status=[string]$h.status;Message=('Owned process verified; waiting='+[string]$h.waiting)}}catch{return [pscustomobject]@{Status='HealthUnavailable';Message='Owned PID exists but /health is unavailable.'}}
}
function Archive-Qwen36StaleState {
    param([string]$StatePath)
    if(-not(Test-Path -LiteralPath $StatePath -PathType Leaf)){Write-Host 'No stale state exists.';return}
    $s=Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8|ConvertFrom-Json
    $o=Get-Qwen36Ownership -State $s
    if($o.Exists){throw('State not archived because PID still exists: '+$o.Reason)}
    $dst=$StatePath+'.exited-'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.json'
    Move-Item -LiteralPath $StatePath -Destination $dst
    Write-Host ('Exited/crashed state preserved as: '+$dst) -ForegroundColor Yellow
}

function Start-Qwen36Server {
    param([string]$GatePath,[string]$StatePath,[string]$RunRoot)
    $g=Test-Qwen36Gate -GatePath $GatePath
    if(Test-Path -LiteralPath $StatePath -PathType Leaf){$s=Get-Qwen36Status -StatePath $StatePath;if($s.Status -eq 'ExitedOrCrashed'){Archive-Qwen36StaleState -StatePath $StatePath}else{throw('Lifecycle state already exists: '+$s.Status+'. '+$s.Message)}}
    if(Test-Qwen36Port){throw 'Port 8081 is already listening. LocalAI refuses to attach to or terminate an unknown process.'}
    $folder=Join-Path $RunRoot (Get-Date -Format 'yyyy-MM-dd')
    if(-not(Test-Path -LiteralPath $folder -PathType Container)){New-Item -ItemType Directory -Path $folder -Force|Out-Null}
    $id=(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
    $out=Join-Path $folder ($id+'.server.stdout.log');$err=Join-Path $folder ($id+'.server.stderr.log')
    $args=@('serve','--model',[string]$g.ModelPath,'--gpu','--backend','vulkan','--ctx','4096','--threads','4','--addr','127.0.0.1:8081')
    $line=(@($args|ForEach-Object{ConvertTo-Qwen36Arg ([string]$_)}) -join ' ')
    $s=[pscustomobject]@{SchemaVersion=1;RunId=$id;Status='LaunchRequested';ModelId=[string]$g.ModelId;ModelPath=[string]$g.ModelPath;ModelSha256=[string]$g.ModelSha256;Executable=[string]$g.Executable;RuntimeSha256=[string]$g.RuntimeSha256;ApiBaseUri='http://127.0.0.1:8081';Port=8081;Arguments=@($args);CommandLine=([string]$g.Executable+' '+$line);ProcessId=0;ProcessStartTimeUtc='';StdOutPath=$out;StdErrPath=$err;RequestedAt=(Get-Date).ToString('o');Failure=''}
    Write-Qwen36Json -Record $s -Path $StatePath
    $oldV=$env:STRATA_VERBOSE;$oldU=$env:STRATA_NO_UPDATE_CHECK
    try{$env:STRATA_VERBOSE='1';$env:STRATA_NO_UPDATE_CHECK='1';$p=Start-Process -FilePath ([string]$g.Executable) -ArgumentList $line -WorkingDirectory (Split-Path -Parent ([string]$g.Executable)) -PassThru -RedirectStandardOutput $out -RedirectStandardError $err}
    catch{$s.Status='LaunchFailed';$s.Failure=$_.Exception.Message;Write-Qwen36Json -Record $s -Path $StatePath;throw}
    finally{if($null -eq $oldV){Remove-Item Env:\STRATA_VERBOSE -ErrorAction SilentlyContinue}else{$env:STRATA_VERBOSE=$oldV};if($null -eq $oldU){Remove-Item Env:\STRATA_NO_UPDATE_CHECK -ErrorAction SilentlyContinue}else{$env:STRATA_NO_UPDATE_CHECK=$oldU}}
    try{$p.PriorityClass=[System.Diagnostics.ProcessPriorityClass]::BelowNormal}catch{Write-Host 'Could not lower server priority; the engine remains capped at four worker threads.' -ForegroundColor Yellow}
    Start-Sleep -Seconds 2;$p.Refresh()
    if($p.HasExited){$s.Status='ExitedDuringStartup';$s.Failure=('Process exit code '+$p.ExitCode);Write-Qwen36Json -Record $s -Path $StatePath;throw $s.Failure}
    $s.ProcessId=[int]$p.Id;$s.ProcessStartTimeUtc=$p.StartTime.ToUniversalTime().ToString('o');$s.Status='Loading';Write-Qwen36Json -Record $s -Path $StatePath
    Write-Host 'Loading Qwen3.6. Waiting for the isolated loopback health endpoint.' -ForegroundColor Cyan
    $deadline=(Get-Date).AddMinutes(10);$next=(Get-Date).AddSeconds(30);$samples=New-Object System.Collections.ArrayList;$health=$null
    while((Get-Date) -lt $deadline){
        $p.Refresh();if($p.HasExited){break}
        try{$health=Invoke-RestMethod -Uri 'http://127.0.0.1:8081/health' -Method Get -TimeoutSec 4;if([string]$health.status -eq 'ok'){break}}catch{}
        if($samples.Count -lt 60 -and ($samples.Count -eq 0 -or ((Get-Date)-[DateTime]::Parse([string]$samples[$samples.Count-1].At)).TotalSeconds -ge 10)){
            try{$os=Get-CimInstance Win32_OperatingSystem;$p.Refresh();[void]$samples.Add([pscustomobject]@{At=(Get-Date).ToString('o');WorkingSetBytes=[Int64]$p.WorkingSet64;PrivateBytes=[Int64]$p.PrivateMemorySize64;PeakWorkingSetBytes=[Int64]$p.PeakWorkingSet64;FreePhysicalMemoryBytes=([Int64]$os.FreePhysicalMemory*1KB)})}catch{}
        }
        if((Get-Date) -ge $next){Write-Host ('Still loading; PID '+$p.Id+'.');$next=(Get-Date).AddSeconds(30)}
        Start-Sleep -Seconds 5
    }
    $s.ResourceSamples=@($samples.ToArray())
    $p.Refresh()
    if($p.HasExited){$s.Status='ExitedDuringLoad';$s.Failure=('Process exit code '+$p.ExitCode);Write-Qwen36Json -Record $s -Path $StatePath;throw($s.Failure+'. Logs preserved.')}
    if($null -eq $health -or [string]$health.status -ne 'ok'){$s.Status='HealthTimeout';$s.Failure='No healthy response within ten minutes. State/logs preserved; do not start another instance.';Write-Qwen36Json -Record $s -Path $StatePath;throw $s.Failure}
    $models=Invoke-RestMethod -Uri 'http://127.0.0.1:8081/v1/models' -Method Get -TimeoutSec 15
    $items=@($models.data)
    if($items.Count -lt 1 -or [string]::IsNullOrWhiteSpace([string]$items[0].id)){$s.Status='ModelIdentityUnavailable';$s.Failure='/v1/models returned no model identity.';Write-Qwen36Json -Record $s -Path $StatePath;throw $s.Failure}
    $apiId=[string]$items[0].id;$stem=[System.IO.Path]::GetFileNameWithoutExtension([string]$g.ModelPath)
    if($apiId.IndexOf($stem,[System.StringComparison]::OrdinalIgnoreCase) -lt 0){$s.Status='ModelIdentityMismatch';$s.Failure=('API model ID does not match expected GGUF name: '+$apiId);$s.ApiModelId=$apiId;Write-Qwen36Json -Record $s -Path $StatePath;throw $s.Failure}
    $request=[pscustomobject]@{model=$apiId;messages=@([pscustomobject]@{role='user';content='Reply with exactly the text QWEN36_RUNTIME_OK.'});max_tokens=48;stream=$false}
    $smoke=Invoke-RestMethod -Uri 'http://127.0.0.1:8081/v1/chat/completions' -Method Post -ContentType 'application/json' -Body ($request|ConvertTo-Json -Depth 10) -TimeoutSec 300
    $choice=@($smoke.choices|Select-Object -First 1)
    if($choice.Count -ne 1 -or $null -eq $choice[0].message){$s.Status='SmokeFailed';$s.Failure='API smoke returned no message.';Write-Qwen36Json -Record $s -Path $StatePath;throw $s.Failure}
    $msg=$choice[0].message;$content=[string]$msg.content;$reasoning=[string]$msg.reasoning_content
    if([string]::IsNullOrWhiteSpace($content) -and [string]::IsNullOrWhiteSpace($reasoning)){$s.Status='SmokeFailed';$s.Failure='API smoke message was empty.';Write-Qwen36Json -Record $s -Path $StatePath;throw $s.Failure}
    $smokeRecord=[pscustomobject]@{SchemaVersion=1;RunId=$id;RuntimeId='RustingStrata-1.8.8-Vulkan';ModelId=[string]$g.ModelId;ModelPath=[string]$g.ModelPath;ModelSha256=[string]$g.ModelSha256;RuntimeSha256=[string]$g.RuntimeSha256;ApiBaseUri='http://127.0.0.1:8081';ApiModelId=$apiId;Request=$request;Response=$smoke;FinishReason=[string]$choice[0].finish_reason;ContentCharacters=$content.Length;ReasoningCharacters=$reasoning.Length;SemanticScore='NotScored';System=(Get-Qwen36System);Note='Technical API smoke only; no semantic/role qualification.'}
    $smokePath=Join-Path $folder ($id+'.api-smoke.json');Write-Qwen36Json -Record $smokeRecord -Path $smokePath
    $s.Status='Running';$s.ApiModelId=$apiId;$s.SmokeStatus='Passed';$s.SmokeRecordPath=$smokePath;$s.StartedAt=(Get-Date).ToString('o')
    Write-Qwen36Json -Record $s -Path $StatePath
    Write-Host 'Qwen3.6 server is healthy at http://127.0.0.1:8081. Model identity and API smoke passed; semantic quality is not scored.' -ForegroundColor Green
    Write-Host ('PID: '+$s.ProcessId+' | API model: '+$apiId+' | Smoke record: '+$smokePath)
    return $s
}

function Stop-Qwen36Server {
    param([string]$StatePath)
    if(-not(Test-Path -LiteralPath $StatePath -PathType Leaf)){Write-Host 'No LocalAI-owned Qwen3.6 server is recorded.';return}
    $s=Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8|ConvertFrom-Json;$o=Get-Qwen36Ownership -State $s
    if(-not $o.Exists){$s.Status='ExitedOrCrashed';$s.Failure='Recorded process was already absent; nothing was stopped.';Write-Qwen36Json -Record $s -Path $StatePath;throw 'Recorded Qwen3.6 process is gone. State and logs were preserved.'}
    if(-not $o.Owned){throw('Refusing to stop PID '+$s.ProcessId+': '+$o.Reason)}
    $health=Invoke-RestMethod -Uri ([string]$s.ApiBaseUri+'/health') -Method Get -TimeoutSec 5
    if($null -eq $health.waiting -or [int]$health.waiting -ne 0){throw 'Health did not confirm zero waiting/active requests. Server remains running.'}
    Write-Host 'Unloading the Qwen3.6 model through /api/unload...'
    [void](Invoke-RestMethod -Uri ([string]$s.ApiBaseUri+'/api/unload') -Method Post -ContentType 'application/json' -Body '{}' -TimeoutSec 60)
    $unloaded=$false
    for($i=0;$i -lt 30;$i++){try{$h=Invoke-RestMethod -Uri ([string]$s.ApiBaseUri+'/health') -Method Get -TimeoutSec 4;if(($h.PSObject.Properties.Name -contains 'unloaded' -and [bool]$h.unloaded) -or [string]$h.status -eq 'no model'){$unloaded=$true;break}}catch{};Start-Sleep -Seconds 2}
    if(-not $unloaded){throw 'RustingStrata did not confirm unload. Process was not stopped.'}
    $o=Get-Qwen36Ownership -State $s
    if(-not $o.Exists -or -not $o.Owned){throw('Process ownership changed after unload; termination refused. '+$o.Reason)}
    Stop-Process -Id ([int]$s.ProcessId) -Force -ErrorAction Stop
    $stopped=$false;for($i=0;$i -lt 20;$i++){if(-not(Get-Process -Id ([int]$s.ProcessId) -ErrorAction SilentlyContinue)){$stopped=$true;break};Start-Sleep -Milliseconds 500}
    if(-not $stopped){throw 'Owned process did not exit; lifecycle record was retained.'}
    $s.Status='Stopped';$s.StoppedAt=(Get-Date).ToString('o');$s.LastHealthStatus='unloaded'
    $archive=$StatePath+'.stopped-'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.json';Write-Qwen36Json -Record $s -Path $archive;Remove-Item -LiteralPath $StatePath -Force
    Write-Host ('Qwen3.6 unloaded; exact LocalAI-owned process stopped. Record: '+$archive) -ForegroundColor Green
}

function Invoke-Qwen36Benchmark {
    param([string]$GatePath,[string]$RunRoot)
    $g=Test-Qwen36Gate -GatePath $GatePath
    if(Test-Qwen36Port){throw 'Port 8081 is occupied. Stop the owned server before using the CLI benchmark.'}
    $ready=Read-Host 'Unload other large models and confirm the laptop is clear. Type READY for the 4096-context technical benchmark'
    if($ready -cne 'READY'){Write-Host 'Benchmark cancelled.';return}
    $args=@('bench','--model',[string]$g.ModelPath,'--gpu','--backend','vulkan','--ctx','4096','--pp','512,2048','--tg','128','--reps','2','--threads','4')
    $result=Invoke-Qwen36Cli -Executable ([string]$g.Executable) -Arguments $args -ModelId ([string]$g.ModelId) -ModelPath ([string]$g.ModelPath) -ModelHash ([string]$g.ModelSha256) -RuntimeHash ([string]$g.RuntimeSha256) -Label 'RustingStrata Qwen3.6 Vulkan technical benchmark' -RunRoot $RunRoot -Cooldown 60
    if($result.ExitCode -ne 0){Write-Host ('Benchmark failed with exit code '+$result.ExitCode+'. No automatic retry.') -ForegroundColor Red}
}
