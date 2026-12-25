Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'

function Get-LocalAICounterAggregate {
    param([string]$CounterPath,[ValidateSet('Sum','Max','Average')][string]$Operation='Sum')
    try{
        $sample=Get-Counter -Counter $CounterPath -ErrorAction Stop
        $values=@($sample.CounterSamples | Where-Object {$null -ne $_.CookedValue} | ForEach-Object {[double]$_.CookedValue})
        if($values.Count -eq 0){return $null}
        switch($Operation){
            'Sum' {return [double](($values|Measure-Object -Sum).Sum)}
            'Max' {return [double](($values|Measure-Object -Maximum).Maximum)}
            'Average' {return [double](($values|Measure-Object -Average).Average)}
        }
    }catch{return $null}
}
function Get-LocalAIResourceSample {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$WorkspaceRoot,
        [Parameter(Mandatory=$true)][string]$Label,
        [int[]]$ProcessIds=@()
    )
    $timestamp=[DateTime]::UtcNow.ToString('o')
    $osInfo=$null
    try{$osInfo=Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop}catch{}
    $totalRam=$null;$availableRam=$null
    if($null -ne $osInfo){
        $totalRam=[long]$osInfo.TotalVisibleMemorySize*1024
        $availableRam=[long]$osInfo.FreePhysicalMemory*1024
    }
    $commitBytes=Get-LocalAICounterAggregate -CounterPath '\Memory\Committed Bytes'
    $commitLimit=Get-LocalAICounterAggregate -CounterPath '\Memory\Commit Limit'
    $cpuPct=Get-LocalAICounterAggregate -CounterPath '\Processor(_Total)\% Processor Time' -Operation Average
    $gpuDedicated=Get-LocalAICounterAggregate -CounterPath '\GPU Adapter Memory(*)\Dedicated Usage'
    $gpuDedicatedLimit=Get-LocalAICounterAggregate -CounterPath '\GPU Adapter Memory(*)\Dedicated Limit'
    $gpuShared=Get-LocalAICounterAggregate -CounterPath '\GPU Adapter Memory(*)\Shared Usage'
    $gpuUtil=Get-LocalAICounterAggregate -CounterPath '\GPU Engine(*)\Utilization Percentage' -Operation Max
    $gpuDedicatedFree=$null
    if($null -ne $gpuDedicated -and $null -ne $gpuDedicatedLimit){$gpuDedicatedFree=[Math]::Max(0,[double]$gpuDedicatedLimit-[double]$gpuDedicated)}
    $processSamples=New-Object System.Collections.ArrayList
    foreach($id in @($ProcessIds|Where-Object {$_ -gt 0}|Select-Object -Unique)){
        try{
            $proc=Get-Process -Id ([int]$id) -ErrorAction Stop
            $path=$null;$started=$null
            try{$path=$proc.Path}catch{}
            try{$started=$proc.StartTime.ToUniversalTime().ToString('o')}catch{}
            [void]$processSamples.Add([pscustomobject]@{
                ProcessId=[int]$proc.Id;ProcessName=[string]$proc.ProcessName;ExecutablePath=$path;StartedAtUtc=$started
                WorkingSetBytes=[long]$proc.WorkingSet64;PrivateBytes=[long]$proc.PrivateMemorySize64;Responding=$proc.Responding
            })
        }catch{
            [void]$processSamples.Add([pscustomobject]@{ProcessId=[int]$id;Status='Unavailable';Error=$_.Exception.Message})
        }
    }
    return [pscustomobject]@{
        SchemaVersion=1;TimestampUtc=$timestamp;Label=$Label;SamplingMethod='StageBoundaryCounters'
        ComputerName=$env:COMPUTERNAME;Processes=@($processSamples.ToArray())
        SystemMemory=[pscustomobject]@{TotalPhysicalBytes=$totalRam;AvailablePhysicalBytes=$availableRam;CommitBytes=$commitBytes;CommitLimitBytes=$commitLimit;CommitPercent=if($null -ne $commitBytes -and $commitLimit -gt 0){[Math]::Round(($commitBytes/$commitLimit)*100,2)}else{$null}}
        Cpu=[pscustomobject]@{TotalUtilizationPercent=$cpuPct}
        Gpu=[pscustomobject]@{DedicatedMemoryUsedBytes=$gpuDedicated;DedicatedMemoryLimitBytes=$gpuDedicatedLimit;DedicatedMemoryFreeBytes=$gpuDedicatedFree;SharedMemoryUsedBytes=$gpuShared;MaxEngineUtilizationPercent=$gpuUtil}
        Temperature=[pscustomobject]@{Status='NotMapped';ValueCelsius=$null;SensorId=$null;Note='No positively mapped target sensor is configured; no temperature is inferred.'}
        UnavailableFields=@(@(if($null -eq $totalRam){'TotalPhysicalBytes'}),@(if($null -eq $availableRam){'AvailablePhysicalBytes'}),@(if($null -eq $commitBytes){'CommitBytes'}),@(if($null -eq $commitLimit){'CommitLimitBytes'}),@(if($null -eq $cpuPct){'CpuUtilization'}),@(if($null -eq $gpuDedicated){'GpuDedicatedMemoryUsedBytes'}),@(if($null -eq $gpuDedicatedLimit){'GpuDedicatedMemoryLimitBytes'}),@(if($null -eq $gpuDedicatedFree){'GpuDedicatedMemoryFreeBytes'}),@(if($null -eq $gpuShared){'GpuSharedMemoryUsedBytes'}),@(if($null -eq $gpuUtil){'GpuEngineUtilization'}))
    }
}
function Save-LocalAIResourceSample {
    param([Parameter(Mandatory=$true)][string]$WorkspaceRoot,[Parameter(Mandatory=$true)]$Sample,[string]$RunId='')
    $root=Join-Path $WorkspaceRoot 'Logs\Benchmarks\ResourceSamples'
    if(-not(Test-Path -LiteralPath $root -PathType Container)){New-Item -ItemType Directory -Path $root -Force|Out-Null}
    $name=if([string]::IsNullOrWhiteSpace($RunId)){'resource_samples.jsonl'}else{($RunId+'_resource.jsonl')}
    $path=Join-Path $root $name
    $line=ConvertTo-Json -InputObject $Sample -Depth 12 -Compress
    Add-Content -LiteralPath $path -Value $line -Encoding UTF8
    return $path
}
