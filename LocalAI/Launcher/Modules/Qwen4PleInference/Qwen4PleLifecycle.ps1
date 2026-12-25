Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'

function Get-Qwen4Sha256([string]$Path){
    if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){throw ('File missing: '+$Path)}
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}
function Write-Qwen4Json([string]$Path,$Object){
    $dir=Split-Path -Parent $Path
    if(-not(Test-Path -LiteralPath $dir -PathType Container)){New-Item -ItemType Directory -Path $dir -Force|Out-Null}
    $tmp=$Path+'.'+[Guid]::NewGuid().ToString('N')+'.tmp'
    try{
        [System.IO.File]::WriteAllText($tmp,(ConvertTo-Json -InputObject $Object -Depth 30),(New-Object System.Text.UTF8Encoding($false)))
        if(Test-Path -LiteralPath $Path -PathType Leaf){Move-Item -LiteralPath $tmp -Destination $Path -Force}else{[System.IO.File]::Move($tmp,$Path)}
    }finally{if(Test-Path -LiteralPath $tmp -PathType Leaf){Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue}}
}
function Get-Qwen4ProcessIdentity([int]$ProcessId){
    try{
        $p=Get-CimInstance -ClassName Win32_Process -Filter ('ProcessId='+$ProcessId) -ErrorAction Stop
        if($null -eq $p){return $null}
        $started=$null;$workingSet=$null;$privateBytes=$null
        try{$proc=Get-Process -Id $ProcessId -ErrorAction Stop;$started=$proc.StartTime.ToUniversalTime().ToString('o');$workingSet=[long]$proc.WorkingSet64;$privateBytes=[long]$proc.PrivateMemorySize64}catch{}
        return [pscustomobject]@{ProcessId=[int]$p.ProcessId;ExecutablePath=[string]$p.ExecutablePath;CommandLine=[string]$p.CommandLine;StartedAtUtc=$started;WorkingSetBytes=$workingSet;PrivateBytes=$privateBytes}
    }catch{return $null}
}
function Test-Qwen4OwnedProcess($State){
    if($null -eq $State -or [int]$State.ProcessId -le 0){return [pscustomobject]@{Exists=$false;Owned=$false;Reason='No process state.'}}
    $p=Get-Qwen4ProcessIdentity -ProcessId ([int]$State.ProcessId)
    if($null -eq $p){return [pscustomobject]@{Exists=$false;Owned=$false;Reason='Recorded PID no longer exists.'}}
    $command=$p.CommandLine
    $tests=@(
      [string]$State.ExecutablePath,
      [string]$State.ModelPath,
      [string]$State.PlePath,
      '--ple-rows disk',
      ('--ctx '+[string]$State.ContextTokens),
      '--kv q8',
      '--threads 4',
      '127.0.0.1:8081'
    )
    foreach($test in $tests){if($command.IndexOf($test,[System.StringComparison]::OrdinalIgnoreCase) -lt 0){return [pscustomobject]@{Exists=$true;Owned=$false;Reason=('Command line is missing owner argument: '+$test);Identity=$p}}}
    if(-not [string]::Equals($p.ExecutablePath,[string]$State.ExecutablePath,[System.StringComparison]::OrdinalIgnoreCase)){return [pscustomobject]@{Exists=$true;Owned=$false;Reason='Executable path mismatch';Identity=$p}}
    if(-not [string]::Equals($p.StartedAtUtc,[string]$State.StartedAtUtc,[System.StringComparison]::OrdinalIgnoreCase)){return [pscustomobject]@{Exists=$true;Owned=$false;Reason='Process start-time mismatch';Identity=$p}}
    return [pscustomobject]@{Exists=$true;Owned=$true;Reason='Exact PID, executable, start time, model, PLE, context, KV and port match';Identity=$p}
}
function Get-Qwen4SystemMemorySnapshot {
    $os=$null
    try{$os=Get-CimInstance Win32_OperatingSystem -ErrorAction Stop}catch{}
    $total=$null;$available=$null;$commit=$null;$commitLimit=$null;$commitPct=$null;$pageFileTotal=$null;$pageFileUsed=$null;$pageFileFree=$null
    if($os){$total=[long]$os.TotalVisibleMemorySize*1024;$available=[long]$os.FreePhysicalMemory*1024}
    try{$pageFiles=@(Get-CimInstance -ClassName Win32_PageFileUsage -ErrorAction Stop);if($pageFiles.Count){$pageFileTotal=[long](($pageFiles|Measure-Object -Property AllocatedBaseSize -Sum).Sum)*1MB;$pageFileUsed=[long](($pageFiles|Measure-Object -Property CurrentUsage -Sum).Sum)*1MB;$pageFileFree=[Math]::Max(0,$pageFileTotal-$pageFileUsed)}}catch{}
    try{$commit=(Get-Counter '\Memory\Committed Bytes' -ErrorAction Stop).CounterSamples[0].CookedValue;$commit=[long]$commit}catch{}
    try{$commitLimit=(Get-Counter '\Memory\Commit Limit' -ErrorAction Stop).CounterSamples[0].CookedValue;$commitLimit=[long]$commitLimit}catch{}
    if($null -ne $commit -and $null -ne $commitLimit -and $commitLimit -gt 0){$commitPct=[Math]::Round(($commit/$commitLimit)*100,2)}
    return [pscustomobject]@{TotalPhysicalBytes=$total;AvailablePhysicalBytes=$available;CommitBytes=$commit;CommitLimitBytes=$commitLimit;CommitPercent=$commitPct;PageFileAllocatedBytes=$pageFileTotal;PageFileUsedBytes=$pageFileUsed;PageFileFreeBytes=$pageFileFree;TimestampUtc=[DateTime]::UtcNow.ToString('o')}
}
function Get-Qwen4GpuSnapshot {
    $dedicatedUsed=$null;$dedicatedLimit=$null;$shared=$null;$util=$null
    try{$v=@(Get-Counter '\GPU Adapter Memory(*)\Dedicated Usage' -ErrorAction Stop | % CounterSamples | % {$_.CookedValue});if($v.Count){$dedicatedUsed=[long](($v|Measure-Object -Sum).Sum)}}catch{}
    try{$v=@(Get-Counter '\GPU Adapter Memory(*)\Dedicated Limit' -ErrorAction Stop | % CounterSamples | % {$_.CookedValue});if($v.Count){$dedicatedLimit=[long](($v|Measure-Object -Sum).Sum)}}catch{}
    try{$v=@(Get-Counter '\GPU Adapter Memory(*)\Shared Usage' -ErrorAction Stop | % CounterSamples | % {$_.CookedValue});if($v.Count){$shared=[long](($v|Measure-Object -Sum).Sum)}}catch{}
    try{$v=@(Get-Counter '\GPU Engine(*)\Utilization Percentage' -ErrorAction Stop | % CounterSamples | % {$_.CookedValue});if($v.Count){$util=[Math]::Round(($v|Measure-Object -Maximum).Maximum,2)}}catch{}
    $free=$null;if($null -ne $dedicatedUsed -and $null -ne $dedicatedLimit){$free=[Math]::Max(0,$dedicatedLimit-$dedicatedUsed)}
    return [pscustomobject]@{DedicatedUsedBytes=$dedicatedUsed;DedicatedLimitBytes=$dedicatedLimit;DedicatedFreeBytes=$free;SharedUsedBytes=$shared;MaxEngineUtilizationPercent=$util;TimestampUtc=[DateTime]::UtcNow.ToString('o')}
}
function Assert-Qwen4PreLoadMemory {
    param($System,$Gpu)
    if($null -eq $System.AvailablePhysicalBytes){throw 'Qwen4 memory gate: available physical RAM counter unavailable; no model load.'}
    if([long]$System.AvailablePhysicalBytes -lt 6442450944){throw ('Qwen4 memory gate: require 6 GiB available physical RAM before loading; currently {0} bytes.' -f $System.AvailablePhysicalBytes)}
    if($null -eq $System.CommitPercent -or [double]$System.CommitPercent -gt 75){throw ('Qwen4 memory gate: commit percent unavailable or above75%; current={0}.' -f $System.CommitPercent)}
    if($null -eq $Gpu.DedicatedFreeBytes -or [long]$Gpu.DedicatedFreeBytes -lt 1073741824){throw ('Qwen4 memory gate: require at least 1 GiB dedicated GPU memory free; current={0}.' -f $Gpu.DedicatedFreeBytes)}
}
function Assert-Qwen4PostLoadMemory {
    param($System,$Gpu)
    if($null -eq $System.AvailablePhysicalBytes -or [long]$System.AvailablePhysicalBytes -lt 2147483648){throw ('Qwen4 post-load safety gate: available physical RAM is unavailable or below2GiB ({0}).' -f $System.AvailablePhysicalBytes)}
    if($null -eq $System.CommitPercent -or [double]$System.CommitPercent -gt 85){throw ('Qwen4 post-load safety gate: commit percent unavailable or above85% ({0}).' -f $System.CommitPercent)}
    if($null -eq $Gpu.DedicatedFreeBytes -or [long]$Gpu.DedicatedFreeBytes -lt 536870912){throw ('Qwen4 post-load safety gate: less than512MiB dedicated VRAM remains or counter unavailable ({0}).' -f $Gpu.DedicatedFreeBytes)}
}
function Start-Qwen4OwnedServer {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$ExecutablePath,
        [Parameter(Mandatory=$true)][string]$ModelPath,
        [Parameter(Mandatory=$true)][string]$PlePath,
        [Parameter(Mandatory=$true)][string]$RuntimeSha256,
        [Parameter(Mandatory=$true)][string]$ModelSha256,
        [Parameter(Mandatory=$true)][string]$StatePath,
        [ValidateRange(2048,32768)][int]$ContextTokens=4096
    )
    if((Get-NetTCPConnection -LocalPort 8081 -State Listen -ErrorAction SilentlyContinue|Measure-Object).Count -gt 0){throw 'Port8081 already has a listener. No process is stopped.'}
    $system=Get-Qwen4SystemMemorySnapshot;$gpu=Get-Qwen4GpuSnapshot
    Assert-Qwen4PreLoadMemory -System $system -Gpu $gpu
    if((Get-Qwen4Sha256 $ExecutablePath) -ine $RuntimeSha256){throw 'Qwen4 runtime executable changed before launch.'}
    if((Get-Qwen4Sha256 $ModelPath) -ine $ModelSha256){throw 'Qwen4 model first shard changed before launch.'}
    $pleBefore=Get-Qwen4Sha256 $PlePath
    $arguments=@('serve','--model',$ModelPath,'--ple',$PlePath,'--ple-rows','disk','--gpu','--backend','vulkan','--ctx',[string]$ContextTokens,'--kv','q8','--threads','4','--addr','127.0.0.1:8081')
    $quoted=@($arguments|ForEach-Object{if($_ -match '\s'){' "'+$_+'" '}else{$_}})-join ' '
    $out=Join-Path (Split-Path -Parent $StatePath) ('qwen4_'+[Guid]::NewGuid().ToString('N')+'.stdout.log')
    $err=Join-Path (Split-Path -Parent $StatePath) ('qwen4_'+[Guid]::NewGuid().ToString('N')+'.stderr.log')
    $proc=Start-Process -FilePath $ExecutablePath -ArgumentList $quoted -WorkingDirectory (Split-Path -Parent $ExecutablePath) -PassThru -RedirectStandardOutput $out -RedirectStandardError $err
    try{$proc.PriorityClass=[System.Diagnostics.ProcessPriorityClass]::BelowNormal}catch{}
    $id=Get-Qwen4ProcessIdentity -ProcessId ([int]$proc.Id)
    if($null -eq $id){throw 'Could not establish Qwen4 process identity after launch.'}
    $state=[pscustomobject]@{
        SchemaVersion=1;Status='LaunchRequested';ProcessId=[int]$proc.Id;ExecutablePath=$ExecutablePath;ExecutableSha256=$RuntimeSha256
        ModelPath=$ModelPath;ModelSha256=$ModelSha256;PlePath=$PlePath;PleSha256=$pleBefore
        ContextTokens=$ContextTokens;KvCache='q8';Threads=4;PleRows='disk';Port=8081
        StartedAtUtc=$id.StartedAtUtc;CommandLine=$id.CommandLine;StdOutPath=$out;StdErrPath=$err
    }
    Write-Qwen4Json -Path $StatePath -Object $state
    $ready=$false;$lastError='';$watch=[System.Diagnostics.Stopwatch]::StartNew()
    while($watch.Elapsed.TotalMinutes -lt 10){
        if($proc.HasExited){throw ('Qwen4 RustingStrata exited before ready; exit code='+$proc.ExitCode)}
        try{$h=Invoke-RestMethod -Uri 'http://127.0.0.1:8081/health' -Method Get -TimeoutSec 5;if($h){$ready=$true;break}}catch{$lastError=$_.Exception.Message}
        Start-Sleep -Seconds 2
    }
    if(-not $ready){throw ('Qwen4 server ready timeout: '+$lastError)}
    $owner=Test-Qwen4OwnedProcess -State $state
    if(-not $owner.Owned){throw ('Qwen4 started but exact process ownership could not be proven: '+$owner.Reason)}
    $apiModel=Get-Qwen4EndpointModelId -BaseUrl 'http://127.0.0.1:8081'
    if($apiModel -cne 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS'){throw ('Qwen4 API returned unexpected model id: '+$apiModel)}
    $state.Status='Running';$state.ApiModelId=$apiModel
    $state.PostLoadMemory=Get-Qwen4SystemMemorySnapshot;$state.PostLoadGpu=Get-Qwen4GpuSnapshot
    Assert-Qwen4PostLoadMemory -System $state.PostLoadMemory -Gpu $state.PostLoadGpu
    if((Get-Qwen4Sha256 $PlePath) -ine $pleBefore){throw 'External PLE hash changed during Qwen4 load; no further action is permitted.'}
    Write-Qwen4Json -Path $StatePath -Object $state
    return $state
}
function Stop-Qwen4Server {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$StatePath)
    if(-not(Test-Path -LiteralPath $StatePath -PathType Leaf)){return [pscustomobject]@{Status='NoState'}}
    $state=Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8|ConvertFrom-Json
    $owner=Test-Qwen4OwnedProcess -State $state
    if(-not $owner.Exists){$state.Status='ProcessExited';Write-Qwen4Json -Path $StatePath -Object $state;return [pscustomobject]@{Status='AlreadyExited'}}
    if(-not $owner.Owned){$state.Status='RecoveryRequired';Write-Qwen4Json -Path $StatePath -Object $state;throw ('Qwen4 stop refused: '+$owner.Reason)}
    try{$unload=Invoke-Qwen4Unload -BaseUrl 'http://127.0.0.1:8081'}catch{$state.Status='RecoveryRequired_UnloadFailed';$state.RecoveryError=$_.Exception.Message;Write-Qwen4Json -Path $StatePath -Object $state;throw}
    $state.UnloadResponse=$unload;$state.UnloadConfirmed=$true
    $stop=Stop-Qwen4OwnedProcess -State $state
    $state.Status='Stopped';$state.StoppedAtUtc=[DateTime]::UtcNow.ToString('o')
    $pleAfter=Get-Qwen4Sha256 ([string]$state.PlePath)
    $state.PleSha256After=$pleAfter
    if($pleAfter -ine [string]$state.PleSha256){$state.Status='PLEIntegrityFailure';Write-Qwen4Json -Path $StatePath -Object $state;throw 'External PLE hash changed. Do not use or modify it; investigate immediately.'}
    Write-Qwen4Json -Path $StatePath -Object $state
    return [pscustomobject]@{Status='Stopped';Unload=$unload;ProcessStop=$stop;PleSha256After=$pleAfter}
}

function Get-Qwen4EndpointModelId {
    param([string]$BaseUrl)
    $models=Invoke-RestMethod -Uri ($BaseUrl+'/v1/models') -Method Get -TimeoutSec 15
    $ids=@($models.data|ForEach-Object{[string]$_.id})
    if($ids.Count -ne 1){throw ('Qwen4 API identity endpoint returned {0} model IDs; expected exactly1: {1}' -f $ids.Count,($ids -join ', '))}
    return $ids[0]
}
function Invoke-Qwen4ApiSmoke {
    param([string]$BaseUrl,[string]$ApiModelId,[int]$Repetitions=3)
    $rows=New-Object System.Collections.ArrayList
    for($i=1;$i -le $Repetitions;$i++){
        $body=[ordered]@{
            model=$ApiModelId
            messages=@([ordered]@{role='user';content='Return exactly QWEN4_RUNTIME_OK and nothing else.'})
            max_tokens=96
            stream=$false
            enable_thinking=$false
        }
        $serialized=ConvertTo-Json -InputObject $body -Depth 8 -Compress
        $response=$null;$failure=''
        try{$response=Invoke-RestMethod -Uri ($BaseUrl+'/v1/chat/completions') -Method Post -ContentType 'application/json' -Body $serialized -TimeoutSec 300}catch{$failure=$_.Exception.Message}
        $content='';$finish='';$returnedModel=''
        if($response){
            $returnedModel=[string]$response.model
            if($response.choices -and $response.choices.Count -gt 0){$content=[string]$response.choices[0].message.content;$finish=[string]$response.choices[0].finish_reason}
        }
        [void]$rows.Add([pscustomobject]@{
            Repetition=$i;SerializedRequest=$serialized;SerializedRequestSha256=(Get-FileHash -InputStream ([System.IO.MemoryStream]::new([System.Text.Encoding]::UTF8.GetBytes($serialized))) -Algorithm SHA256).Hash.ToLowerInvariant()
            ApiModelId=$ApiModelId;ReturnedModelId=$returnedModel;FinishReason=$finish;VisibleContent=$content;Failure=$failure
            Passed=([string]$returnedModel -eq $ApiModelId -and $finish -eq 'stop' -and $content.Trim() -ceq 'QWEN4_RUNTIME_OK' -and [string]::IsNullOrWhiteSpace($failure))
        })
    }
    return @($rows.ToArray())
}
function Invoke-Qwen4Unload {
    param([string]$BaseUrl)
    $response=Invoke-RestMethod -Uri ($BaseUrl+'/api/unload') -Method Post -ContentType 'application/json' -Body '{}' -TimeoutSec 120
    if([string]$response.status -ne 'ok' -or -not [bool]$response.success -or -not [bool]$response.unloaded){throw ('Qwen4 unload did not return authoritative success: '+(ConvertTo-Json $response -Compress -Depth 8))}
    return $response
}
function Stop-Qwen4OwnedProcess {
    param($State)
    $owner=Test-Qwen4OwnedProcess -State $State
    if(-not $owner.Exists){return [pscustomobject]@{Status='AlreadyExited';Owner=$owner}}
    if(-not $owner.Owned){throw ('Refusing to stop Qwen4 PID because ownership is not exact: '+$owner.Reason)}
    Stop-Process -Id ([int]$State.ProcessId) -ErrorAction Stop
    try{Wait-Process -Id ([int]$State.ProcessId) -Timeout 30 -ErrorAction Stop}catch{}
    if(Get-Process -Id ([int]$State.ProcessId) -ErrorAction SilentlyContinue){throw 'Qwen4 process remains after owned stop request.'}
    return [pscustomobject]@{Status='Stopped';Owner=$owner}
}
