[CmdletBinding()]
param([string]$WorkspaceRoot='')
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
if([string]::IsNullOrWhiteSpace($WorkspaceRoot)){$WorkspaceRoot=Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $PSScriptRoot))}
$WorkspaceRoot=[System.IO.Path]::GetFullPath($WorkspaceRoot)
$moduleRoot=Join-Path $WorkspaceRoot 'Launcher\Modules\Qwen4PleInference'
$lifecyclePath=Join-Path $moduleRoot 'Qwen4PleLifecycle.ps1'
if(-not(Test-Path -LiteralPath $lifecyclePath -PathType Leaf)){throw 'Qwen4 PLE lifecycle script is missing.'}
. $lifecyclePath
$registryPath=Join-Path $WorkspaceRoot 'Config\InferenceRuntimes\Qwen35RuntimeRegistry.json'
$registry=Get-Content -LiteralPath $registryPath -Raw -Encoding UTF8|ConvertFrom-Json
$model=@($registry.Models|Where-Object{$_.ModelId -eq 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS'})
if($model.Count -ne 1){throw 'Registry must contain exactly one Swift Qwen4 IQ3_XXS model entry.'}
$model=$model[0]
$runtime=@($model.RuntimeCandidates|Where-Object{$_.RuntimeId -eq 'RustingStrata-1.8.9-Vulkan'})
if($runtime.Count -ne 1){throw 'RustingStrata 1.8.9 Vulkan Qwen4 runtime candidate missing.'}
$runtime=$runtime[0]
$modelRoot='Models\GGUF'
$launcher=Get-Content -LiteralPath (Join-Path $WorkspaceRoot 'Config\Launcher.json') -Raw -Encoding UTF8|ConvertFrom-Json
if($launcher.ModelRoot){$modelRoot=[string]$launcher.ModelRoot}
$modelRootPath=[System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot $modelRoot))
$firstMatches=@(Get-ChildItem -LiteralPath $modelRootPath -Filter ([string]$model.ExpectedFirstShard) -File -Recurse -ErrorAction SilentlyContinue)
if($firstMatches.Count -ne 1){throw ('Expected exactly one Qwen4 first GGUF shard; found '+$firstMatches.Count)}
$modelPath=[System.IO.Path]::GetFullPath($firstMatches[0].FullName)
$plePath=[string]$model.PleSourcePath
if(-not [System.IO.Path]::IsPathRooted($plePath)){throw 'Qwen4 external PLE path must remain absolute and exact.'}
$exe=[System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot ([string]$runtime.ExecutableRelativePath)))
$runRoot=Join-Path $WorkspaceRoot 'Logs\Benchmarks\Qwen4Ple'
$stateRoot=Join-Path $WorkspaceRoot 'Launcher\State'
foreach($d in @($runRoot,$stateRoot)){if(-not(Test-Path -LiteralPath $d -PathType Container)){New-Item -ItemType Directory -Path $d -Force|Out-Null}}
$statePath=Join-Path $stateRoot 'Qwen4PleRuntimeState.json'
$gatePath=Join-Path $stateRoot 'Qwen4PleTechnicalGate.json'
$port=8081;$baseUrl='http://127.0.0.1:8081'
function Write-Qwen4Record($Object,[string]$Name){
    $folder=Join-Path $runRoot (Get-Date -Format 'yyyy-MM-dd')
    if(-not(Test-Path -LiteralPath $folder -PathType Container)){New-Item -ItemType Directory -Path $folder -Force|Out-Null}
    $path=Join-Path $folder ($Name+'.json');Write-Qwen4Json -Path $path -Object $Object;return $path
}
function Get-PortListener {
    try{return @(Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction Stop)}catch{return @()}
}
function Invoke-Qwen4TechnicalQualification {
    $record=[ordered]@{
        SchemaVersion=1;QualificationId=(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
        Status='Started';RuntimeId=[string]$runtime.RuntimeId;RuntimeVersion=[string]$runtime.RuntimeVersion;RuntimePath=$exe
        ModelId=[string]$model.ModelId;FirstShardPath=$modelPath;FirstShardExpectedSha256=[string]$model.KnownFirstShardSha256
        SecondShardExpectedFile=[string]$model.ExpectedSecondShardLink;SecondShardExpectedSha256=[string]$model.KnownSecondShardSha256
        PlePath=$plePath;PleExpectedSha256=[string]$model.PleSha256;PleSizeBytes=[long]$model.PleSizeBytes
        ContextTokens=4096;KvCache='q8';Threads=4;PleRows='disk';ApiBind='127.0.0.1:8081'
        StartedAtUtc=[DateTime]::UtcNow.ToString('o');PreLoadMemory=$null;PostLoadMemory=$null;Gpu=$null
        ProcessId=$null;CommandLine=$null;ApiModelId=$null;SmokeResults=@();UnloadResponse=$null;StopStatus='NotStarted'
        FirstShardSha256Before=$null;PleSha256Before=$null;FirstShardSha256After=$null;PleSha256After=$null
        SecondShardLocalPath='';SecondShardLocalSha256=$null;Warnings=@();Failure=''
        Temperature=[pscustomobject]@{Status='NotMapped';ValueCelsius=$null}
    }
    $serverProcess=$null;$loaded=$false
    try{
        if(-not(Test-Path -LiteralPath $exe -PathType Leaf)){throw ('RustingStrata 1.8.9 executable missing: '+$exe)}
        $runtimeHash=Get-Qwen4Sha256 $exe
        if($runtimeHash -ine [string]$runtime.ExpectedSha256){throw ('RustingStrata executable hash mismatch. Expected {0}, got {1}' -f $runtime.ExpectedSha256,$runtimeHash)}
        $record.RuntimeSha256=$runtimeHash
        if(-not(Test-Path -LiteralPath $modelPath -PathType Leaf)){throw 'Qwen4 first shard is missing.'}
        $firstInfo=Get-Item -LiteralPath $modelPath
        if([long]$firstInfo.Length -ne [long]$model.KnownFirstShardSizeBytes){throw 'Qwen4 first shard size mismatch.'}
        $record.FirstShardSha256Before=Get-Qwen4Sha256 $modelPath
        if($record.FirstShardSha256Before -ine [string]$model.KnownFirstShardSha256){throw 'Qwen4 first shard SHA-256 mismatch.'}
        if(-not(Test-Path -LiteralPath $plePath -PathType Leaf)){throw ('External Q8_0 PLE is missing at exact path: '+$plePath)}
        $pleInfo=Get-Item -LiteralPath $plePath
        if([long]$pleInfo.Length -ne [long]$model.PleSizeBytes){throw ('External PLE size mismatch. Expected {0}; actual {1}' -f $model.PleSizeBytes,$pleInfo.Length)}
        $record.PleSha256Before=Get-Qwen4Sha256 $plePath
        if($record.PleSha256Before -ine [string]$model.PleSha256){throw 'External read-only Q8_0 PLE SHA-256 mismatch.'}
        $secondPath=Join-Path (Split-Path -Parent $modelPath) ([string]$model.ExpectedSecondShardLink)
        $record.SecondShardLocalPath=$secondPath
        if(-not(Test-Path -LiteralPath $secondPath -PathType Leaf)){throw 'Qwen4 GGUF shard2 is missing beside shard1. The external Q8_0 PLE is a separate dependency and is not a substitute for the model split shard.'}
        $secondInfo=Get-Item -LiteralPath $secondPath
        if([long]$secondInfo.Length -ne [long]$model.KnownSecondShardSizeBytes){throw 'Qwen4 second-shard size mismatch.'}
        $record.SecondShardLocalSha256=Get-Qwen4Sha256 $secondPath
        if($record.SecondShardLocalSha256 -ine [string]$model.KnownSecondShardSha256){throw 'Qwen4 second-shard SHA-256 mismatch.'}
        if((Get-PortListener).Count -gt 0){throw 'Port8081 already has a listener. No process is stopped; resolve ownership before Qwen4 load.'}
        $record.PreLoadMemory=Get-Qwen4SystemMemorySnapshot
        $record.Gpu=Get-Qwen4GpuSnapshot
        Assert-Qwen4PreLoadMemory -System $record.PreLoadMemory -Gpu $record.Gpu
        # Re-check the immutable external dependency immediately before launch.
        if((Get-Qwen4Sha256 $plePath) -ine [string]$record.PleSha256Before){throw 'PLE changed between preflight and launch. No process started.'}
        $arguments=@('serve','--model',$modelPath,'--ple',$plePath,'--ple-rows','disk','--gpu','--backend','vulkan','--ctx','4096','--kv','q8','--threads','4','--addr','127.0.0.1:8081')
        $quoted=@($arguments|ForEach-Object{if($_ -match '\s'){' "'+$_+'" '}else{$_}}) -join ' '
        $startedAtUtc=[DateTime]::UtcNow.ToString('o')
        $stdout=Join-Path $runRoot ($record.QualificationId+'.stdout.log')
        $stderr=Join-Path $runRoot ($record.QualificationId+'.stderr.log')
        $serverProcess=Start-Process -FilePath $exe -ArgumentList $quoted -WorkingDirectory (Split-Path -Parent $exe) -PassThru -RedirectStandardOutput $stdout -RedirectStandardError $stderr
        try{$serverProcess.PriorityClass=[System.Diagnostics.ProcessPriorityClass]::BelowNormal}catch{}
        $identity=Get-Qwen4ProcessIdentity -ProcessId ([int]$serverProcess.Id)
        if($null -eq $identity){throw 'Could not read exact Qwen4 process identity after launch.'}
        $startedAtUtc=[string]$identity.StartedAtUtc
        $record.ProcessId=[int]$serverProcess.Id;$record.CommandLine=[string]$identity.CommandLine
        $state=[pscustomobject]@{
            SchemaVersion=1;Status='LaunchRequested';QualificationId=[string]$record.QualificationId
            ProcessId=[int]$serverProcess.Id;ExecutablePath=$exe;ExecutableSha256=$runtimeHash
            ModelPath=$modelPath;ModelSha256=[string]$record.FirstShardSha256Before
            PlePath=$plePath;PleSha256=[string]$record.PleSha256Before
            ContextTokens=4096;KvCache='q8';Threads=4;PleRows='disk';Port=8081
            StartedAtUtc=$startedAtUtc;CommandLine=$record.CommandLine
        }
        Write-Qwen4Json -Path $statePath -Object $state
        $ready=$false;$lastError=''
        $watch=[System.Diagnostics.Stopwatch]::StartNew()
        while($watch.Elapsed.TotalMinutes -lt 10){
            if($serverProcess.HasExited){throw ('RustingStrata exited before readiness. ExitCode='+$serverProcess.ExitCode)}
            try{$health=Invoke-RestMethod -Uri ($baseUrl+'/health') -Method Get -TimeoutSec 5;if($health){$ready=$true;break}}catch{$lastError=$_.Exception.Message}
            Start-Sleep -Seconds 2
        }
        if(-not $ready){throw ('Qwen4 server readiness timeout: '+$lastError)}
        $owner=Test-Qwen4OwnedProcess -State $state
        if(-not $owner.Owned){throw ('Qwen4 process ownership verification failed: '+$owner.Reason)}
        $apiModel=Get-Qwen4EndpointModelId -BaseUrl $baseUrl
        if($apiModel -cne [string]$model.ModelId){throw ('API model ID mismatch. Expected {0}, received {1}' -f $model.ModelId,$apiModel)}
        $record.ApiModelId=$apiModel;$state.Status='Running';$state.ApiModelId=$apiModel;Write-Qwen4Json -Path $statePath -Object $state
        $loaded=$true
        $record.PostLoadMemory=Get-Qwen4SystemMemorySnapshot;$record.PostLoadGpu=Get-Qwen4GpuSnapshot
        Assert-Qwen4PostLoadMemory -System $record.PostLoadMemory -Gpu $record.PostLoadGpu
        $record.SmokeResults=Invoke-Qwen4ApiSmoke -BaseUrl $baseUrl -ApiModelId $apiModel -Repetitions 3
        if(@($record.SmokeResults|Where-Object{$_.Passed}).Count -ne 3){throw 'Qwen4 96-token visible API smoke did not pass 3/3.'}
        $record.UnloadResponse=Invoke-Qwen4Unload -BaseUrl $baseUrl
        $record.UnloadConfirmed=$true
        $record.StopStatus=(Stop-Qwen4OwnedProcess -State $state).Status
        $loaded=$false
        $record.FirstShardSha256After=Get-Qwen4Sha256 $modelPath
        $record.SecondShardSha256After=Get-Qwen4Sha256 $secondPath
        $record.PleSha256After=Get-Qwen4Sha256 $plePath
        if($record.FirstShardSha256After -ine $record.FirstShardSha256Before){throw 'Qwen4 first shard hash changed during runtime; investigate read-only violation.'}
        if($record.SecondShardSha256After -ine [string]$record.SecondShardLocalSha256){throw 'Qwen4 second shard hash changed during runtime; investigate read-only violation.'}
        if($record.PleSha256After -ine $record.PleSha256Before){throw 'External PLE hash changed during runtime; investigate immediately. PLE must remain read-only.'}
        $record.Status='PassedTechnicalGate'
    }catch{
        $record.Status='FailedTechnicalGate';$record.Failure=$_.Exception.Message
        if($serverProcess -and -not $serverProcess.HasExited){
            try{
                $state=Get-Content -LiteralPath $statePath -Raw -Encoding UTF8|ConvertFrom-Json
                $owner=Test-Qwen4OwnedProcess -State $state
                if($owner.Owned){
                    $unloadSafe=$false
                    if($loaded){
                        try{$record.UnloadResponse=Invoke-Qwen4Unload -BaseUrl $baseUrl;$record.UnloadConfirmed=$true;$unloadSafe=$true}catch{$record.Warnings+=('Unload recovery failed; process will be preserved for manual recovery: '+$_.Exception.Message)}
                    }else{$unloadSafe=$true}
                    if($unloadSafe){try{$record.StopStatus=(Stop-Qwen4OwnedProcess -State $state).Status}catch{$record.Warnings+=('Owner-aware stop failed: '+$_.Exception.Message)}}
                    else{$record.StopStatus='RecoveryRequired_UnloadNotConfirmed';$state.Status='RecoveryRequired';Write-Qwen4Json -Path $statePath -Object $state}
                }else{$record.Warnings+=('Recovery refused stop because process ownership was not exact: '+$owner.Reason)}
            }catch{$record.Warnings+=('Recovery step failed: '+$_.Exception.Message)}
        }
    }finally{
        $record.EndedAtUtc=[DateTime]::UtcNow.ToString('o')
        $record.FinalMemory=Get-Qwen4SystemMemorySnapshot;$record.FinalGpu=Get-Qwen4GpuSnapshot
        if((Test-Path -LiteralPath $plePath -PathType Leaf) -and [string]::IsNullOrWhiteSpace([string]$record.PleSha256After)){
            try{$record.PleSha256After=Get-Qwen4Sha256 $plePath}catch{$record.Warnings+=('PLE final verification failed: '+$_.Exception.Message)}
        }
        if($record.Status -eq 'PassedTechnicalGate'){
            Write-Qwen4Json -Path $gatePath -Object ([pscustomobject]@{
                SchemaVersion=1;Status='Passed';QualificationId=$record.QualificationId;PassedAtUtc=$record.EndedAtUtc
                ModelId=$record.ModelId;FirstShardSha256=$record.FirstShardSha256After;SecondShardSha256=[string]$model.KnownSecondShardSha256
                PlePath=$record.PlePath;PleSha256=$record.PleSha256After;RuntimeId=$record.RuntimeId;RuntimeSha256=$record.RuntimeSha256
                ContextTokens=4096;KvCache='q8';Threads=4;PleRows='disk';ApiModelId=$record.ApiModelId
                SmokePasses=3;UnloadConfirmed=$true;StopStatus=$record.StopStatus
            })
        }else{
            Write-Qwen4Json -Path $gatePath -Object ([pscustomobject]@{SchemaVersion=1;Status='Failed';QualificationId=$record.QualificationId;FailedAtUtc=$record.EndedAtUtc;Failure=$record.Failure;ModelSha256=$record.FirstShardSha256Before;PleSha256=$record.PleSha256Before;RuntimeSha256=$record.RuntimeSha256})
        }
        $null=Write-Qwen4Record -Object $record -Name ([string]$record.QualificationId)
    }
    return $record
}
while($true){
    Clear-Host
    Write-Host '============================================================' -ForegroundColor DarkCyan
    Write-Host '        QWEN4 READ-ONLY PLE TECHNICAL GATE' -ForegroundColor Cyan
    Write-Host '============================================================' -ForegroundColor DarkGray
    Write-Host 'The external Q8_0 PLE under E:\RAG is read-only. This module never copies, moves, renames or writes it.'
    Write-Host '1. Verify exact model / PLE / runtime hashes only'
    Write-Host '2. Run technical load, 96-token smoke (3/3), unload and owner-aware stop'
    Write-Host '3. Open Qwen4 technical logs'
    Write-Host '4. Run Qwen4 seven-request semantic pilot (requires Passed technical gate)'
    Write-Host '0. Return'
    $choice=Read-Host 'Select an option'
    switch($choice){
      '1' {
        $runtimeHash=if(Test-Path -LiteralPath $exe){Get-Qwen4Sha256 $exe}else{'Missing'}
        $firstHash=if(Test-Path -LiteralPath $modelPath){Get-Qwen4Sha256 $modelPath}else{'Missing'}
        $pleHash=if(Test-Path -LiteralPath $plePath){Get-Qwen4Sha256 $plePath}else{'Missing'}
        Write-Host ('Runtime: '+$runtimeHash)
        Write-Host ('First shard: '+$firstHash)
        Write-Host ('External PLE: '+$pleHash)
        if(Test-Path -LiteralPath (Join-Path (Split-Path -Parent $modelPath) ([string]$model.ExpectedSecondShardLink))){Write-Host ('Second shard: '+(Get-Qwen4Sha256 (Join-Path (Split-Path -Parent $modelPath) ([string]$model.ExpectedSecondShardLink))))}
        [void](Read-Host 'Press Enter to return')
      }
      '2' {
        if((Read-Host 'This performs a real Qwen4 load on the target using the read-only external PLE. Type RUN to proceed') -cne 'RUN'){continue}
        $record=Invoke-Qwen4TechnicalQualification
        Write-Host ('Technical gate status: '+$record.Status)
        if($record.Status -eq 'PassedTechnicalGate'){Write-Host 'Qwen4 technical gate passed. The independent seven-request semantic pilot is now eligible for orchestrator approval.' -ForegroundColor Green}
        else{Write-Host ('Blocked: '+$record.Failure) -ForegroundColor Red}
        [void](Read-Host 'Press Enter to return')
      }
      '3' {if(Test-Path -LiteralPath $runRoot){Start-Process explorer.exe -ArgumentList ('"'+$runRoot+'"')};[void](Read-Host 'Press Enter to return')}
      '4' {
        if(-not(Test-Path -LiteralPath $gatePath -PathType Leaf) -or [string](Get-Content -LiteralPath $gatePath -Raw -Encoding UTF8|ConvertFrom-Json).Status -ne 'Passed'){Write-Host 'Qwen4 technical PLE gate has not passed. Semantic pilot remains unavailable.' -ForegroundColor Yellow;[void](Read-Host 'Press Enter to return');continue}
        & (Join-Path $moduleRoot 'Qwen4SemanticPilot.ps1') -WorkspaceRoot $WorkspaceRoot
        [void](Read-Host 'Press Enter to return')
      }
      '0' {return}
      default {Write-Host 'Invalid selection.' -ForegroundColor Yellow;Start-Sleep -Milliseconds 600}
    }
}
