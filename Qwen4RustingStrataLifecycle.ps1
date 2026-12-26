# Qwen4 RustingStrata 1.8.9 lifecycle adapter.
# Independent of KoboldCpp and Qwen3.6. External PLE is read-only.
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

function Get-Qwen4RunId {
    return ('{0}_{1}' -f (Get-Date -Format 'yyyyMMdd_HHmmss_fff'),[Guid]::NewGuid().ToString('N').Substring(0,8))
}
function Get-Qwen4Sha256 {
    param([Parameter(Mandatory=$true)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw ('File missing: '+$Path) }
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256 -ErrorAction Stop).Hash.ToLowerInvariant()
}
function Write-Qwen4Json {
    param([Parameter(Mandatory=$true)]$Record,[Parameter(Mandatory=$true)][string]$Path)
    $directory=Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $directory -PathType Container)) { New-Item -ItemType Directory -Path $directory -Force | Out-Null }
    $temporary=$Path+'.'+[Guid]::NewGuid().ToString('N')+'.tmp'
    try {
        [System.IO.File]::WriteAllText($temporary,(ConvertTo-Json -InputObject $Record -Depth 40),(New-Object System.Text.UTF8Encoding($false)))
        if (Test-Path -LiteralPath $Path -PathType Leaf) { Move-Item -LiteralPath $temporary -Destination $Path -Force }
        else { [System.IO.File]::Move($temporary,$Path) }
    } finally {
        if (Test-Path -LiteralPath $temporary -PathType Leaf) { Remove-Item -LiteralPath $temporary -Force -ErrorAction SilentlyContinue }
    }
}
function Get-Qwen4PortOwnerPid {
    param([int]$Port=8081)
    try {
        $listeners=@(Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction Stop)
        if ($listeners.Count -gt 0) { return [int]$listeners[0].OwningProcess }
    } catch {
        try {
            $rows=@(netstat.exe -ano -p tcp 2>$null | Select-String -Pattern (':'+$Port+'\s+.*LISTENING\s+(\d+)$'))
            if ($rows.Count -gt 0 -and $rows[0].Matches.Count -gt 0) { return [int]$rows[0].Matches[0].Groups[1].Value }
        } catch { }
    }
    return 0
}
function Get-Qwen4MemorySnapshot {
    $os=Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
    $page=@()
    try { $page=@(Get-CimInstance -ClassName Win32_PageFileUsage -ErrorAction Stop | ForEach-Object { [pscustomobject]@{Name=[string]$_.Name;CurrentUsageMB=[int]$_.CurrentUsage;AllocatedBaseSizeMB=[int]$_.AllocatedBaseSize;PeakUsageMB=[int]$_.PeakUsage} }) } catch { }
    return [pscustomobject]@{
        At=(Get-Date).ToString('o')
        TotalPhysicalBytes=[Int64]$os.TotalVisibleMemorySize*1KB
        FreePhysicalBytes=[Int64]$os.FreePhysicalMemory*1KB
        PageFiles=$page
        PageFileCurrentUsageMB=[int](($page | Measure-Object -Property CurrentUsageMB -Sum).Sum)
        CpuCount=[Environment]::ProcessorCount
    }
}
function Get-Qwen4ArgumentsLine {
    param([string[]]$Arguments)
    $quoted=foreach($argument in $Arguments) {
        $value=[string]$argument
        if ($value -match '[\s"]') { '"'+$value.Replace('"','\"')+'"' } else { $value }
    }
    return ($quoted -join ' ')
}
function Get-Qwen4Inputs {
    param([Parameter(Mandatory=$true)][string]$WorkspaceRoot,[Parameter(Mandatory=$true)]$ModelDefinition)
    $configPath=Join-Path $WorkspaceRoot 'Config\Launcher.json'
    if (-not (Test-Path -LiteralPath $configPath -PathType Leaf)) { throw 'Config\Launcher.json is missing.' }
    $launcher=Get-Content -LiteralPath $configPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $modelRoot='Models\GGUF'
    if ($launcher.PSObject.Properties.Name -contains 'ModelRoot' -and -not [string]::IsNullOrWhiteSpace([string]$launcher.ModelRoot)) { $modelRoot=[string]$launcher.ModelRoot }
    $modelRootPath=[System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot $modelRoot))
    if (-not (Test-Path -LiteralPath $modelRootPath -PathType Container)) { throw ('Model root is missing: '+$modelRootPath) }
    $firstMatches=@(Get-ChildItem -LiteralPath $modelRootPath -Filter ([string]$ModelDefinition.ExpectedFirstShard) -File -Recurse -ErrorAction SilentlyContinue)
    if ($firstMatches.Count -ne 1) { throw ('Expected exactly one Qwen4 first shard under the configured ModelRoot; found '+$firstMatches.Count+'.') }
    $first=$firstMatches[0].FullName
    $second=Join-Path $firstMatches[0].DirectoryName ([string]$ModelDefinition.ExpectedSecondShard)
    if (-not (Test-Path -LiteralPath $second -PathType Leaf)) { throw ('Qwen4 split GGUF second shard is missing beside the first shard: '+$second) }
    $ple=[string]$ModelDefinition.PlePath
    if (-not [System.IO.Path]::IsPathRooted($ple) -or -not (Test-Path -LiteralPath $ple -PathType Leaf)) { throw ('The exact external read-only Qwen4 PLE is missing: '+$ple) }
    $runtime=[System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot ([string]$ModelDefinition.RuntimeRelativePath)))
    if (-not (Test-Path -LiteralPath $runtime -PathType Leaf)) { throw ('RustingStrata 1.8.9 executable is missing: '+$runtime) }
    return [pscustomobject]@{LauncherConfig=$launcher;ModelRoot=$modelRootPath;FirstShard=[System.IO.Path]::GetFullPath($first);SecondShard=[System.IO.Path]::GetFullPath($second);PlePath=[System.IO.Path]::GetFullPath($ple);RuntimePath=$runtime}
}
function Test-Qwen4NoCompetingRuntime {
    param([int]$Port=8081)
    $listeners=@()
    foreach($portNumber in @(5001,$Port)) {
        $pidNumber=Get-Qwen4PortOwnerPid -Port $portNumber
        if($pidNumber -gt 0){$listeners+=@([pscustomobject]@{Port=$portNumber;ProcessId=$pidNumber})}
    }
    if($listeners.Count -gt 0){
        $description=($listeners | ForEach-Object {'port '+$_.Port+' PID '+$_.ProcessId}) -join '; '
        throw ('Another inference/runtime process already owns a required local API port. No process was stopped: '+$description)
    }
    $known=@(Get-Process -ErrorAction SilentlyContinue | Where-Object {$_.ProcessName -match '^(koboldcpp|llama-server|rustingstrata)$'})
    if($known.Count -gt 0){
        $labels=@($known | ForEach-Object {$_.ProcessName+' PID '+$_.Id})
        throw ('A competing inference executable is running. Stop it through its own verified launcher first: '+($labels -join '; '))
    }
}
function Test-Qwen4Gate {
    param([Parameter(Mandatory=$true)][string]$GatePath,[Parameter(Mandatory=$true)][string]$WorkspaceRoot,[Parameter(Mandatory=$true)]$ModelDefinition,[switch]$AllowFingerprintGate)
    if(-not(Test-Path -LiteralPath $GatePath -PathType Leaf)){throw 'Qwen4 technical gate is missing. Run the Qwen4 technical qualification first.'}
    $gate=Get-Content -LiteralPath $GatePath -Raw -Encoding UTF8|ConvertFrom-Json
    $allowedGateStatuses=@('PassedForSemanticPilot')
    if($AllowFingerprintGate){$allowedGateStatuses+=@('FingerprintPassed')}
    if($allowedGateStatuses -notcontains [string]$gate.Status){throw ('Qwen4 technical gate is not passed: '+[string]$gate.Status)}
    if([string]$gate.ModelId -ne [string]$ModelDefinition.ModelId -or [string]$gate.RuntimeId -ne [string]$ModelDefinition.RuntimeId){throw 'Qwen4 technical gate model/runtime identity does not match the campaign manifest.'}
    $inputInfo=Get-Qwen4Inputs -WorkspaceRoot $WorkspaceRoot -ModelDefinition $ModelDefinition
    $pairs=@(
        [pscustomobject]@{Path=$inputInfo.FirstShard;Recorded=$gate.FirstShard},
        [pscustomobject]@{Path=$inputInfo.SecondShard;Recorded=$gate.SecondShard},
        [pscustomobject]@{Path=$inputInfo.PlePath;Recorded=$gate.Ple},
        [pscustomobject]@{Path=$inputInfo.RuntimePath;Recorded=$gate.Runtime}
    )
    foreach($pair in $pairs){
        $now=Get-Item -LiteralPath $pair.Path -ErrorAction Stop
        if([Int64]$now.Length -ne [Int64]$pair.Recorded.Length -or $now.LastWriteTimeUtc.ToString('o') -ne [string]$pair.Recorded.LastWriteTimeUtc){throw ('A Qwen4 input changed since technical qualification. Requalify before reuse: '+$pair.Path)}
    }
    if((Get-Qwen4Sha256 -Path $inputInfo.RuntimePath) -ne [string]$gate.Runtime.Sha256){throw 'RustingStrata executable SHA-256 changed since Qwen4 qualification.'}
    return [pscustomobject]@{Gate=$gate;Inputs=$inputInfo}
}
function Test-Qwen4OwnedProcess {
    param([Parameter(Mandatory=$true)]$State)
    $process=Get-Process -Id ([int]$State.ProcessId) -ErrorAction SilentlyContinue
    if($null -eq $process){return [pscustomobject]@{Owned=$false;Reason='Recorded PID is no longer running.';Process=$null}}
    $cim=Get-CimInstance -ClassName Win32_Process -Filter ('ProcessId = {0}' -f [int]$State.ProcessId) -ErrorAction SilentlyContinue | Select-Object -First 1
    if($null -eq $cim -or [string]::IsNullOrWhiteSpace([string]$cim.ExecutablePath)){return [pscustomobject]@{Owned=$false;Reason='Process executable identity is unavailable.';Process=$process}}
    $actual=[System.IO.Path]::GetFullPath([string]$cim.ExecutablePath)
    $expected=[System.IO.Path]::GetFullPath([string]$State.Executable)
    if(-not [string]::Equals($actual,$expected,[System.StringComparison]::OrdinalIgnoreCase)){return [pscustomobject]@{Owned=$false;Reason='Executable path does not match the recorded RustingStrata binary.';Process=$process}}
    $command=[string]$cim.CommandLine
    foreach($required in @([string]$State.FirstShard,[string]$State.PlePath,'--ple-rows','disk','--ctx',[string]$State.ContextTokens,'--kv','q8','--threads','4','--parallel','1','--backend','vulkan','--gpu')){
        if($command.IndexOf($required,[System.StringComparison]::OrdinalIgnoreCase)-lt 0){return [pscustomobject]@{Owned=$false;Reason=('Command line no longer matches the recorded Qwen4 invocation: '+$required);Process=$process}}
    }
    try{
        $start=$process.StartTime.ToUniversalTime().ToString('o')
        if($start -ne [string]$State.ProcessStartTimeUtc){return [pscustomobject]@{Owned=$false;Reason='PID start time changed.';Process=$process}}
    }catch{return [pscustomobject]@{Owned=$false;Reason='Could not verify process start time.';Process=$process}}
    $owner=Get-Qwen4PortOwnerPid -Port ([int]$State.Port)
    if($owner -ne [int]$State.ProcessId){return [pscustomobject]@{Owned=$false;Reason=('API port owner mismatch. Expected PID '+$State.ProcessId+'; found '+$owner+'.');Process=$process}}
    return [pscustomobject]@{Owned=$true;Reason='Exact executable, command line, PID start time and API port ownership match.';Process=$process;Cim=$cim}
}
function Stop-Qwen4Server {
    param([Parameter(Mandatory=$true)][string]$StatePath)
    if(-not(Test-Path -LiteralPath $StatePath -PathType Leaf)){return [pscustomobject]@{Status='NotRunning';Message='No Qwen4 server state file exists.'}}
    $state=Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8|ConvertFrom-Json
    $owned=Test-Qwen4OwnedProcess -State $state
    if(-not $owned.Owned){
        if($null -eq $owned.Process -and (Get-Qwen4PortOwnerPid -Port ([int]$state.Port)) -eq 0){
            $state.Status='ProcessAlreadyExited';$state.StopPhase='Completed';$state.StopMessage=$owned.Reason;$state.StoppedAt=(Get-Date).ToString('o');Write-Qwen4Json -Record $state -Path $StatePath
            return [pscustomobject]@{Status='ProcessAlreadyExited';Message=$owned.Reason}
        }
        $state.Status='OwnershipUnverified';$state.StopPhase='Blocked';$state.StopFailure=$owned.Reason;Write-Qwen4Json -Record $state -Path $StatePath
        throw ('Refusing to stop Qwen4 because ownership could not be verified: '+$owned.Reason)
    }
    $state.StopPhase='UnloadRequested';Write-Qwen4Json -Record $state -Path $StatePath
    try{
        $unload=Invoke-RestMethod -Uri ('http://127.0.0.1:{0}/api/unload' -f [int]$state.Port) -Method Post -ContentType 'application/json' -Body '{}' -TimeoutSec 600
        $state.UnloadResponse=$unload
        $waiting=0
        if($null -ne $unload.PSObject.Properties['waiting']){$waiting=[int]$unload.waiting}
        if([bool]$unload.success -ne $true -or [bool]$unload.unloaded -ne $true -or $waiting -gt 0){throw 'RustingStrata did not confirm a complete unload with no waiting requests.'}
        $state.UnloadStatus='Confirmed';$state.StopPhase='UnloadConfirmed';Write-Qwen4Json -Record $state -Path $StatePath
    }catch{
        $state.UnloadStatus='Failed';$state.StopPhase='UnloadFailed';$state.StopFailure=$_.Exception.Message;Write-Qwen4Json -Record $state -Path $StatePath
        throw
    }
    $ownedAfter=Test-Qwen4OwnedProcess -State $state
    if(-not $ownedAfter.Owned){$state.StopPhase='OwnershipChangedAfterUnload';$state.StopFailure=$ownedAfter.Reason;Write-Qwen4Json -Record $state -Path $StatePath;throw ('Process ownership changed after unload. No process was stopped: '+$ownedAfter.Reason)}
    $state.StopPhase='ProcessStopRequested';Write-Qwen4Json -Record $state -Path $StatePath
    Stop-Process -Id ([int]$state.ProcessId) -ErrorAction Stop
    try{Wait-Process -Id ([int]$state.ProcessId) -Timeout 20 -ErrorAction Stop}catch{}
    if(Get-Process -Id ([int]$state.ProcessId) -ErrorAction SilentlyContinue){
        $ownedFinal=Test-Qwen4OwnedProcess -State $state
        if(-not $ownedFinal.Owned){throw ('Qwen4 process did not exit and ownership no longer validates; refusing force stop. '+$ownedFinal.Reason)}
        Stop-Process -Id ([int]$state.ProcessId) -Force -ErrorAction Stop
        try{Wait-Process -Id ([int]$state.ProcessId) -Timeout 10 -ErrorAction Stop}catch{}
    }
    if(Get-Process -Id ([int]$state.ProcessId) -ErrorAction SilentlyContinue){$state.StopPhase='ProcessStopFailed';$state.StopFailure='Verified PID did not exit after normal and force stop requests.';Write-Qwen4Json -Record $state -Path $StatePath;throw $state.StopFailure}
    $state.StopPhase='Completed';$state.Status='Stopped';$state.StoppedAt=(Get-Date).ToString('o');$state.StopFailure='';Write-Qwen4Json -Record $state -Path $StatePath
    return [pscustomobject]@{Status='Stopped';Message='Explicit unload acknowledged; exact verified Qwen4 process stopped.';RunId=$state.RunId}
}
function Start-Qwen4Server {
    param([Parameter(Mandatory=$true)][string]$WorkspaceRoot,[Parameter(Mandatory=$true)][string]$GatePath,[Parameter(Mandatory=$true)][string]$StatePath,[Parameter(Mandatory=$true)][string]$RunRoot,[int]$ContextTokens=4096,[switch]$AllowFingerprintGate)
    $manifestPath=Join-Path $WorkspaceRoot 'Config\Benchmarks\ExecutionCampaign\ExecutionCampaign_v0.5.json'
    if(-not(Test-Path -LiteralPath $manifestPath -PathType Leaf)){throw ('Execution campaign manifest is missing: '+$manifestPath)}
    $modelDefinition=(Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8|ConvertFrom-Json).QwenModels | Where-Object {$_.ModelId -eq 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS'} | Select-Object -First 1
    if($null -eq $modelDefinition){throw 'Qwen4 definition is missing from campaign manifest.'}
    $validated=Test-Qwen4Gate -GatePath $GatePath -WorkspaceRoot $WorkspaceRoot -ModelDefinition $modelDefinition -AllowFingerprintGate:$AllowFingerprintGate
    if($ContextTokens -ne [int]$modelDefinition.InitialContextTokens){throw 'Qwen4 semantic context is pinned to the exact technical qualification value of 4096 until a separate context tier passes technical qualification.'}
    if(Test-Path -LiteralPath $StatePath -PathType Leaf){
        $old=Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8|ConvertFrom-Json
        $owner=Test-Qwen4OwnedProcess -State $old
        if($owner.Owned){throw 'A Qwen4 server is already active. Use the current server state or stop it through the Qwen4 adapter before changing context.'}
        if($null -ne $owner.Process -or (Get-Qwen4PortOwnerPid -Port 8081)-gt 0){throw ('A previous Qwen4 state has ambiguous ownership and will not be overwritten: '+$owner.Reason)}
    }
    Test-Qwen4NoCompetingRuntime -Port 8081
    $memory=Get-Qwen4MemorySnapshot
    if([Int64]$memory.FreePhysicalBytes -lt 3GB){throw ('Qwen4 start held: only {0:N2} GiB physical memory is free; minimum preflight reserve is 3 GiB.' -f ($memory.FreePhysicalBytes/1GB))}
    if(-not(Test-Path -LiteralPath $RunRoot -PathType Container)){New-Item -ItemType Directory -Path $RunRoot -Force|Out-Null}
    $dateFolder=Join-Path $RunRoot (Get-Date -Format 'yyyy-MM-dd')
    if(-not(Test-Path -LiteralPath $dateFolder -PathType Container)){New-Item -ItemType Directory -Path $dateFolder -Force|Out-Null}
    $runId=Get-Qwen4RunId
    $stdout=Join-Path $dateFolder ($runId+'.server.stdout.log')
    $stderr=Join-Path $dateFolder ($runId+'.server.stderr.log')
    $arguments=@('serve','--model',$validated.Inputs.FirstShard,'--gpu','--backend','vulkan','--ctx',[string]$ContextTokens,'--kv','q8','--threads','4','--parallel','1','--addr','127.0.0.1:8081','--ple',$validated.Inputs.PlePath,'--ple-rows','disk')
    $argumentLine=Get-Qwen4ArgumentsLine -Arguments $arguments
    $state=[pscustomobject]@{
        SchemaVersion=1;RunId=$runId;Status='LaunchRequested';ModelId=[string]$modelDefinition.ModelId;RuntimeId=[string]$modelDefinition.RuntimeId
        Executable=$validated.Inputs.RuntimePath;RuntimeSha256=[string]$validated.Gate.Runtime.Sha256;FirstShard=$validated.Inputs.FirstShard
        SecondShard=$validated.Inputs.SecondShard;PlePath=$validated.Inputs.PlePath;ContextTokens=[int]$ContextTokens;Port=8081;ProcessId=0
        ProcessStartTimeUtc='';CommandLine=$argumentLine;StdOutPath=$stdout;StdErrPath=$stderr;StartedAt=(Get-Date).ToString('o')
        ApiModelId='';HealthStatus='NotChecked';ResourceSamples=@();SmokeStatus='NotRequested';UnloadStatus='NotAttempted';StopPhase='NotStarted';StopFailure=''
    }
    Write-Qwen4Json -Record $state -Path $StatePath
    $environmentNames=@('STRATA_NO_UPDATE_CHECK','STRATA_VERBOSE')
    $oldEnvironment=@{}
    foreach($name in $environmentNames){$oldEnvironment[$name]=[Environment]::GetEnvironmentVariable($name,[EnvironmentVariableTarget]::Process)}
    try{
        [Environment]::SetEnvironmentVariable('STRATA_NO_UPDATE_CHECK','1',[EnvironmentVariableTarget]::Process)
        [Environment]::SetEnvironmentVariable('STRATA_VERBOSE','1',[EnvironmentVariableTarget]::Process)
        $process=Start-Process -FilePath $validated.Inputs.RuntimePath -ArgumentList $argumentLine -WorkingDirectory (Split-Path -Parent $validated.Inputs.RuntimePath) -PassThru -RedirectStandardOutput $stdout -RedirectStandardError $stderr
    }finally{
        foreach($name in $oldEnvironment.Keys){[Environment]::SetEnvironmentVariable($name,$oldEnvironment[$name],[EnvironmentVariableTarget]::Process)}
    }
    try{$process.PriorityClass=[System.Diagnostics.ProcessPriorityClass]::BelowNormal}catch{}
    Start-Sleep -Seconds 2
    $process.Refresh()
    if($process.HasExited){$state.Status='ExitedDuringStartup';$state.Failure='Exit code '+$process.ExitCode;Write-Qwen4Json -Record $state -Path $StatePath;throw $state.Failure}
    $state.ProcessId=[int]$process.Id
    $state.ProcessStartTimeUtc=$process.StartTime.ToUniversalTime().ToString('o')
    $state.Status='Loading'
    Write-Qwen4Json -Record $state -Path $StatePath
    $deadline=(Get-Date).AddMinutes(10)
    $samples=New-Object System.Collections.ArrayList
    $lowMemorySamples=0
    $health=$null
    while((Get-Date)-lt $deadline){
        $process.Refresh()
        if($process.HasExited){break}
        try{
            $health=Invoke-RestMethod -Uri 'http://127.0.0.1:8081/health' -Method Get -TimeoutSec 4
            $state.HealthStatus=[string]$health.status
            if([string]$health.status -eq 'ok'){break}
        }catch{$state.HealthStatus='LoadingOrUnavailable'}
        if(@($samples).Count -eq 0 -or ((Get-Date)-[datetime]$samples[$samples.Count-1].At).TotalSeconds -ge 10){
            $snapshot=Get-Qwen4MemorySnapshot
            [void]$samples.Add($snapshot)
            if([Int64]$snapshot.FreePhysicalBytes -lt 1GB){$lowMemorySamples++}else{$lowMemorySamples=0}
            $state.ResourceSamples=@($samples.ToArray())
            Write-Qwen4Json -Record $state -Path $StatePath
            Write-Host ('Qwen4 loading: free RAM {0:N2} GiB; pagefile used {1} MiB.' -f ($snapshot.FreePhysicalBytes/1GB),$snapshot.PageFileCurrentUsageMB) -ForegroundColor DarkYellow
            if($lowMemorySamples -ge 3){
                $state.Status='ResourcePressure';$state.Failure='Free physical memory remained below 1 GiB for three resource samples. Load is held and no semantic request will be sent.';Write-Qwen4Json -Record $state -Path $StatePath
                try{Stop-Qwen4Server -StatePath $StatePath|Out-Null}catch{Write-Host ('Qwen4 unload/stop needs manual recovery: '+$_.Exception.Message) -ForegroundColor Red}
                throw $state.Failure
            }
        }
        Start-Sleep -Seconds 5
    }
    $process.Refresh()
    if($process.HasExited){$state.Status='ExitedDuringLoad';$state.Failure='Exit code '+$process.ExitCode;Write-Qwen4Json -Record $state -Path $StatePath;throw ($state.Failure+'. Server logs preserved.')}
    if($null -eq $health -or [string]$health.status -ne 'ok'){$state.Status='HealthTimeout';$state.Failure='Health endpoint did not become ready within ten minutes. Process preserved for explicit owner-aware recovery.';Write-Qwen4Json -Record $state -Path $StatePath;throw $state.Failure}
    $models=Invoke-RestMethod -Uri 'http://127.0.0.1:8081/v1/models' -Method Get -TimeoutSec 20
    $modelList=@($models.data)
    if($modelList.Count -lt 1 -or [string]::IsNullOrWhiteSpace([string]$modelList[0].id)){$state.Status='ApiModelIdentityMissing';$state.Failure='/v1/models returned no loaded model identity.';Write-Qwen4Json -Record $state -Path $StatePath;throw $state.Failure}
    $apiModelId=[string]$modelList[0].id
    if($apiModelId.IndexOf('Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS',[StringComparison]::OrdinalIgnoreCase)-lt 0){$state.Status='ApiModelIdentityMismatch';$state.ApiModelId=$apiModelId;$state.Failure=('API model identity does not match the expected Swift Qwen4 GGUF: '+$apiModelId);Write-Qwen4Json -Record $state -Path $StatePath;throw $state.Failure}
    $props=Invoke-RestMethod -Uri 'http://127.0.0.1:8081/props' -Method Get -TimeoutSec 20
    $actualContext=$null
    try{$actualContext=[int]$props.default_generation_settings.n_ctx}catch{}
    if($actualContext -ne [int]$ContextTokens){$state.Status='AppliedContextMismatch';$state.ApiModelId=$apiModelId;$state.Failure=('Server context mismatch. Expected '+$ContextTokens+'; found '+$actualContext+'.');Write-Qwen4Json -Record $state -Path $StatePath;throw $state.Failure}
    if($null -eq $props.PSObject.Properties['total_slots'] -or [int]$props.total_slots -ne 1){$state.Status='AppliedSlotMismatch';$state.ApiModelId=$apiModelId;$state.ApiTotalSlots=$props.total_slots;$state.Failure=('Serial policy requires exactly one API slot; found '+[string]$props.total_slots+'.');Write-Qwen4Json -Record $state -Path $StatePath;throw $state.Failure}
    $state.ApiModelId=$apiModelId
    $state.ApiContextTokens=$actualContext
    $state.ApiTotalSlots=$props.total_slots
    $state.Status='Ready'
    $state.LoadedAt=(Get-Date).ToString('o')
    Write-Qwen4Json -Record $state -Path $StatePath
    return $state
}
function Invoke-Qwen4TechnicalSmoke {
    param([Parameter(Mandatory=$true)]$State,[Parameter(Mandatory=$true)][string]$RunRoot)
    $expected='QWEN4_RUNTIME_OK'
    $request=[ordered]@{
        model=[string]$State.ApiModelId
        messages=@(@{role='user';content=('Reply with exactly the text '+$expected+'.')})
        max_tokens=96
        stream=$false
        enable_thinking=$false
        reasoning_effort='off'
        temperature=0
    }
    $repetitions=New-Object System.Collections.ArrayList
    for($i=1;$i -le 3;$i++){
        $response=Invoke-RestMethod -Uri 'http://127.0.0.1:8081/v1/chat/completions' -Method Post -ContentType 'application/json' -Body ($request|ConvertTo-Json -Depth 12) -TimeoutSec 300
        $choice=@($response.choices)|Select-Object -First 1
        if($null -eq $choice){throw 'Qwen4 smoke returned no completion choice.'}
        $message=$choice.message
        $visible=''
        if($null -ne $message -and $null -ne $message.PSObject.Properties['content']){$visible=[string]$message.content}
        $finish=[string]$choice.finish_reason
        $pass=($visible.Trim() -ceq $expected -and $finish -eq 'stop')
        [void]$repetitions.Add([pscustomobject]@{Repetition=$i;VisibleContent=$visible;FinishReason=$finish;PromptTokens=$response.usage.prompt_tokens;CompletionTokens=$response.usage.completion_tokens;Passed=$pass;Response=$response})
        if(-not $pass){throw ('Qwen4 visible API smoke failed on repetition '+$i+'. Expected exact content and finish_reason=stop.')}
    }
    return [pscustomobject]@{Expected=$expected;Request=$request;Repetitions=@($repetitions.ToArray());Passed=(@($repetitions|Where-Object{-not $_.Passed}).Count -eq 0)}
}
function Invoke-Qwen4TechnicalQualification {
    param([Parameter(Mandatory=$true)][string]$WorkspaceRoot,[Parameter(Mandatory=$true)]$ModelDefinition,[Parameter(Mandatory=$true)][string]$GatePath,[Parameter(Mandatory=$true)][string]$StatePath,[Parameter(Mandatory=$true)][string]$RunRoot)
    $inputs=Get-Qwen4Inputs -WorkspaceRoot $WorkspaceRoot -ModelDefinition $ModelDefinition
    $beforeFirst=Get-Item -LiteralPath $inputs.FirstShard
    $beforeSecond=Get-Item -LiteralPath $inputs.SecondShard
    $beforePle=Get-Item -LiteralPath $inputs.PlePath
    $beforeRuntime=Get-Item -LiteralPath $inputs.RuntimePath
    Write-Host 'Verifying exact Swift Qwen4 first shard, second-shard companion, read-only external PLE and RustingStrata 1.8.9.' -ForegroundColor Cyan
    Write-Host 'The external PLE is opened for read-only hashing; no files under E:\RAG are modified.' -ForegroundColor DarkYellow
    if([Int64]$beforeFirst.Length -ne [Int64]$ModelDefinition.FirstShardBytes){throw 'Qwen4 first shard size does not match the pinned manifest.'}
    if((Get-Qwen4Sha256 -Path $inputs.FirstShard) -ne [string]$ModelDefinition.FirstShardSha256){throw 'Qwen4 first shard SHA-256 does not match the pinned manifest.'}
    if([Int64]$beforePle.Length -ne [Int64]$ModelDefinition.PleBytes){throw 'Qwen4 PLE size does not match the pinned manifest.'}
    if((Get-Qwen4Sha256 -Path $inputs.PlePath) -ne [string]$ModelDefinition.PleSha256){throw 'Qwen4 PLE SHA-256 does not match the pinned manifest.'}
    if([Int64]$beforeRuntime.Length -le 0 -or (Get-Qwen4Sha256 -Path $inputs.RuntimePath) -ne [string]$ModelDefinition.RuntimeSha256){throw 'RustingStrata 1.8.9 executable SHA-256 mismatch.'}
    $secondHash=Get-Qwen4Sha256 -Path $inputs.SecondShard
    $afterFirst=Get-Item -LiteralPath $inputs.FirstShard
    $afterSecond=Get-Item -LiteralPath $inputs.SecondShard
    $afterPle=Get-Item -LiteralPath $inputs.PlePath
    $afterRuntime=Get-Item -LiteralPath $inputs.RuntimePath
    foreach($pair in @(@($beforeFirst,$afterFirst),@($beforeSecond,$afterSecond),@($beforePle,$afterPle),@($beforeRuntime,$afterRuntime))){
        if([Int64]$pair[0].Length -ne [Int64]$pair[1].Length -or $pair[0].LastWriteTimeUtc -ne $pair[1].LastWriteTimeUtc){throw 'A Qwen4 model/PLE/runtime file changed during read-only fingerprinting.'}
    }
    $record=[pscustomobject]@{
        SchemaVersion=1;Status='FingerprintPassed';ModelId=[string]$ModelDefinition.ModelId;RuntimeId=[string]$ModelDefinition.RuntimeId
        FirstShard=[pscustomobject]@{Path=$inputs.FirstShard;Length=[Int64]$afterFirst.Length;LastWriteTimeUtc=$afterFirst.LastWriteTimeUtc.ToString('o');Sha256=[string]$ModelDefinition.FirstShardSha256}
        SecondShard=[pscustomobject]@{Path=$inputs.SecondShard;Length=[Int64]$afterSecond.Length;LastWriteTimeUtc=$afterSecond.LastWriteTimeUtc.ToString('o');Sha256=$secondHash}
        Ple=[pscustomobject]@{Path=$inputs.PlePath;Length=[Int64]$afterPle.Length;LastWriteTimeUtc=$afterPle.LastWriteTimeUtc.ToString('o');Sha256=[string]$ModelDefinition.PleSha256;Access='ReadOnly'}
        Runtime=[pscustomobject]@{Path=$inputs.RuntimePath;Length=[Int64]$afterRuntime.Length;LastWriteTimeUtc=$afterRuntime.LastWriteTimeUtc.ToString('o');Sha256=[string]$ModelDefinition.RuntimeSha256}
        ContextTokens=4096;KvCache='q8';CpuThreads=4;ParallelRequests=1;PleRows='disk';SmokeStatus='NotRun';SmokeRepetitions=0;CreatedAt=(Get-Date).ToString('o')
    }
    Write-Qwen4Json -Record $record -Path $GatePath
    $previousRunId=''
    if(Test-Path -LiteralPath $StatePath -PathType Leaf){
        try{$previousRunId=[string](Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8|ConvertFrom-Json).RunId}catch{}
    }
    $startAttempted=$true
    try{
        $server=Start-Qwen4Server -WorkspaceRoot $WorkspaceRoot -GatePath $GatePath -StatePath $StatePath -RunRoot $RunRoot -ContextTokens 4096 -AllowFingerprintGate
        $smoke=Invoke-Qwen4TechnicalSmoke -State $server -RunRoot $RunRoot
        $record.SmokeStatus='Passed';$record.SmokeRepetitions=3;$record.SmokeRecord=$smoke
        $record.QualifiedAt=(Get-Date).ToString('o')
        $record.Status='UnloadPending'
        Write-Qwen4Json -Record $record -Path $GatePath
    }finally{
        $newRunId=''
        $newPid=0
        $newStatus=''
        if(Test-Path -LiteralPath $StatePath -PathType Leaf){
            try{
                $liveState=Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8|ConvertFrom-Json
                $newRunId=[string]$liveState.RunId
                $newPid=[int]$liveState.ProcessId
                $newStatus=[string]$liveState.Status
            }catch{}
        }
        if($startAttempted -and $newPid -gt 0 -and $newRunId -ne $previousRunId -and $newStatus -notin @('Stopped','ProcessAlreadyExited')){
            try{
                $stop=Stop-Qwen4Server -StatePath $StatePath
                $record.StopStatus=[string]$stop.Status
            }catch{
                $record.StopStatus='Failed'
                $record.StopFailure=$_.Exception.Message
                $record.Status='StopFailed'
                Write-Qwen4Json -Record $record -Path $GatePath
                throw
            }
        }elseif($newRunId -eq $previousRunId -and $previousRunId -ne ''){
            $record.StopStatus='PreExistingServerNotTouched'
        }else{
            $record.StopStatus='NoNewOwnedProcessToStop'
        }
    }
    if([string]$record.StopStatus -ne 'Stopped'){ $record.Status='StopFailed';$record.StopFailure='Technical qualification requires explicit unload and exact PID stop to complete with Status=Stopped.';Write-Qwen4Json -Record $record -Path $GatePath;throw $record.StopFailure }
    $record.Status='PassedForSemanticPilot'
    $record.QualifiedForSemanticPilot=$true
    $record.CompletedAt=(Get-Date).ToString('o')
    Write-Qwen4Json -Record $record -Path $GatePath
    return $record
}
