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
        $started=$null
        try{$started=(Get-Process -Id $ProcessId -ErrorAction Stop).StartTime.ToUniversalTime().ToString('o')}catch{}
        return [pscustomobject]@{ProcessId=[int]$p.ProcessId;ExecutablePath=[string]$p.ExecutablePath;CommandLine=[string]$p.CommandLine;StartedAtUtc=$started}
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
      '--ctx 4096',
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
    $total=$null;$available=$null;$commit=$null;$commitLimit=$null;$commitPct=$null
    if($os){$total=[long]$os.TotalVisibleMemorySize*1024;$available=[long]$os.FreePhysicalMemory*1024}
    try{$commit=(Get-Counter '\Memory\Committed Bytes' -ErrorAction Stop).CounterSamples[0].CookedValue;$commit=[long]$commit}catch{}
    try{$commitLimit=(Get-Counter '\Memory\Commit Limit' -ErrorAction Stop).CounterSamples[0].CookedValue;$commitLimit=[long]$commitLimit}catch{}
    if($null -ne $commit -and $null -ne $commitLimit -and $commitLimit -gt 0){$commitPct=[Math]::Round(($commit/$commitLimit)*100,2)}
    return [pscustomobject]@{TotalPhysicalBytes=$total;AvailablePhysicalBytes=$available;CommitBytes=$commit;CommitLimitBytes=$commitLimit;CommitPercent=$commitPct;TimestampUtc=[DateTime]::UtcNow.ToString('o')}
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
