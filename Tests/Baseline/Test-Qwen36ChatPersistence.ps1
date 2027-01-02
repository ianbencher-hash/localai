[CmdletBinding()]
param([string]$WorkerScript='')
$ErrorActionPreference='Stop'
$assertions=0
function Assert-True {
    param([bool]$Condition,[string]$Message)
    if(-not $Condition){throw ('ASSERTION FAILED: '+$Message)}
    $script:assertions++
}
function Assert-Throws {
    param([scriptblock]$Action,[string]$Message)
    $threw=$false
    try{& $Action}catch{$threw=$true}
    Assert-True $threw $Message
}
$repoRoot=[System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..'))
$moduleRoot=Join-Path $repoRoot 'LocalAI\Launcher\Modules\Qwen35Inference'
. (Join-Path $moduleRoot 'Qwen36BaselineConversationStore.ps1')
. (Join-Path $moduleRoot 'Qwen36BaselineInteractiveLease.ps1')
. (Join-Path $moduleRoot 'Qwen36BaselineChat.ps1')
. (Join-Path $moduleRoot 'Qwen36BaselineCampaignStore.ps1')
. (Join-Path $moduleRoot 'Qwen36BaselineRpg.ps1')
    $semanticProfile=Get-Qwen36InteractiveSemanticProfile
    Assert-True ($semanticProfile.PresetId -eq 'QWEN36-THINK-BASE' -and [double]$semanticProfile.Temperature -eq 1 -and [double]$semanticProfile.TopP -eq 0.95 -and [int]$semanticProfile.TopK -eq 20 -and [double]$semanticProfile.MinP -eq 0 -and [double]$semanticProfile.PresencePenalty -eq 1.5 -and [double]$semanticProfile.RepetitionPenalty -eq 1) 'Qwen semantic request parameters are sourced from the existing QWEN36-THINK-BASE registry profile.'
Assert-True ($script:Qwen36InteractiveMaxTokens -eq 32768) 'Production Qwen3.6 RPG completion ceiling defaults to 32K.'
Assert-True (Test-Qwen36InteractiveJsonInteger -Value ([int]16384)) 'A CLR integer representing a JSON integer passes the strict integer predicate.'
Assert-True (-not (Test-Qwen36InteractiveJsonInteger -Value ([double]16384.0))) 'An integral-valued floating-point number is not accepted as a JSON integer.'
Assert-True (-not (Test-Qwen36InteractiveJsonInteger -Value ([decimal]16384))) 'A decimal CLR value is not accepted as a JSON integer.'
Assert-True (-not (Test-Qwen36InteractiveJsonInteger -Value '16384')) 'A numeric string is not accepted as a JSON integer.'
Assert-True (-not (Test-Qwen36InteractiveJsonInteger -Value $true)) 'A Boolean is not accepted as a JSON integer.'
# Keep legacy synthetic lifecycle fixtures small; separate assertions cover the production 32K default.
$script:Qwen36InteractiveMaxTokens=768
$script:Qwen36InteractiveMinimumVisibleTokens=128
if([string]::IsNullOrWhiteSpace($WorkerScript)){$WorkerScript=Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'Qwen36LeaseWorker.ps1'}
if(-not(Test-Path -LiteralPath $WorkerScript -PathType Leaf)){throw ('Lease worker script missing: '+$WorkerScript)}
$root=Join-Path $env:TEMP ('LocalAI-Baseline-Qwen36-'+[Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $root -Force|Out-Null

    # Prove registry snapshots flow through production parity and the dispatched request.
    $registryPath=Join-Path $repoRoot 'LocalAI\Config\InferenceRuntimes\Qwen35RuntimeRegistry.json'
    $registryObject=Get-Content -LiteralPath $registryPath -Raw -Encoding UTF8|ConvertFrom-Json
    $registryModel=@($registryObject.Models|Where-Object{$_.ModelId -eq 'Qwen3.6-35B-A3B-UD-Q2_K_XL'})[0]
    $registryModel.SemanticEntryProfile.Temperature=0.73
    $registryModel.SemanticEntryProfile.TopP=0.87
    $registryModel.SemanticEntryProfile.TopK=37
    $registryModel.SemanticEntryProfile.MinP=0.03
    $registryModel.SemanticEntryProfile.PresencePenalty=0.4
    $registryModel.SemanticEntryProfile.RepetitionPenalty=1.07
    $modifiedRegistryPath=Join-Path $root 'modified-qwen-runtime-registry.json'
    [System.IO.File]::WriteAllText($modifiedRegistryPath,(ConvertTo-Json -InputObject $registryObject -Depth 30),(New-Object System.Text.UTF8Encoding($false)))
    $defaultSnapshot=Get-Qwen36InteractiveSemanticProfileSnapshot
    $defaultCount=New-Qwen36MessagesCountRequest -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -SystemPrompt 'Registry flow test.' -History @([ordered]@{role='user';content='Test settings.'}) -MaxTokens 512 -ThinkingBudgetTokens 128
    $defaultRequest=New-Qwen36CompletionRequest -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -SystemPrompt 'Registry flow test.' -History @() -UserText 'Test settings.' -MaxTokens 512 -ThinkingBudgetTokens 128 -SemanticProfileSnapshot $defaultSnapshot
    $defaultParity=Test-Qwen36InteractiveMessageParity -CountRequest $defaultCount -CompletionRequest $defaultRequest
    Assert-True ($defaultParity.Passed) 'Default QWEN36-THINK-BASE profile passes the production request parity validator.'
    $registryDrivenRequest=New-Qwen36CompletionRequest -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -SystemPrompt 'Registry flow test.' -History @() -UserText 'Test settings.' -MaxTokens 512 -ThinkingBudgetTokens 128 -RegistryPath $modifiedRegistryPath
    $registryDrivenCount=New-Qwen36MessagesCountRequest -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -SystemPrompt 'Registry flow test.' -History @([ordered]@{role='user';content='Test settings.'}) -MaxTokens 512 -ThinkingBudgetTokens 128
    $registryDrivenParity=Test-Qwen36InteractiveMessageParity -CountRequest $registryDrivenCount -CompletionRequest $registryDrivenRequest
    Assert-True ([double]$registryDrivenRequest.Body.temperature -eq 0.73 -and [double]$registryDrivenRequest.Body.top_p -eq 0.87 -and [int]$registryDrivenRequest.Body.top_k -eq 37 -and [double]$registryDrivenRequest.Body.min_p -eq 0.03 -and [double]$registryDrivenRequest.Body.presence_penalty -eq 0.4 -and [double]$registryDrivenRequest.Body.repeat_penalty -eq 1.07 -and $registryDrivenParity.Passed) 'Modified registry sampler values and min_p pass the production profile-driven parity validator.'
    $typedProfileRequest=New-Qwen36CompletionRequest -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -SystemPrompt 'Registry flow test.' -History @() -UserText 'Test settings.' -MaxTokens 512 -ThinkingBudgetTokens 128 -RegistryPath $modifiedRegistryPath
    $typedProfileRequest.Body.min_p=[string]$typedProfileRequest.Body.min_p
    $typedProfileParity=Test-Qwen36InteractiveMessageParity -CountRequest $registryDrivenCount -CompletionRequest $typedProfileRequest
    Assert-True (-not $typedProfileParity.Passed -and $typedProfileParity.Errors -contains 'MinPProfileMismatch') 'A string-valued sampler field is rejected even when its numeric text matches the profile.'
    $tamperedJsonRequest=New-Qwen36CompletionRequest -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -SystemPrompt 'Registry flow test.' -History @() -UserText 'Test settings.' -MaxTokens 512 -ThinkingBudgetTokens 128 -RegistryPath $modifiedRegistryPath
    $tamperedJsonBody=ConvertFrom-Json -InputObject $tamperedJsonRequest.RequestJson
    $tamperedJsonBody.min_p=0.031
    $tamperedJsonRequest.RequestJson=ConvertTo-Qwen36CompactJson -Value $tamperedJsonBody
    $tamperedJsonParity=Test-Qwen36InteractiveMessageParity -CountRequest $registryDrivenCount -CompletionRequest $tamperedJsonRequest
    Assert-True (-not $tamperedJsonParity.Passed -and $tamperedJsonParity.Errors -contains 'SerializedMinPProfileMismatch') 'Serialized dispatch JSON is checked independently against the selected registry profile.'
    $modifiedInvalidObject=Get-Content -LiteralPath $modifiedRegistryPath -Raw -Encoding UTF8|ConvertFrom-Json
    $invalidModel=@($modifiedInvalidObject.Models|Where-Object{$_.ModelId -eq 'Qwen3.6-35B-A3B-UD-Q2_K_XL'})[0]
    $invalidModel.SemanticEntryProfile.TopK=-1
    $invalidRegistryPath=Join-Path $root 'invalid-qwen-runtime-registry.json'
    [System.IO.File]::WriteAllText($invalidRegistryPath,(ConvertTo-Json -InputObject $modifiedInvalidObject -Depth 30),(New-Object System.Text.UTF8Encoding($false)))
    Assert-Throws { Get-Qwen36InteractiveSemanticProfileSnapshot -RegistryPath $invalidRegistryPath } 'Invalid registry sampler values fail during snapshot validation.'
    $missingProfileObject=Get-Content -LiteralPath $registryPath -Raw -Encoding UTF8|ConvertFrom-Json
    $missingProfileModel=@($missingProfileObject.Models|Where-Object{$_.ModelId -eq 'Qwen3.6-35B-A3B-UD-Q2_K_XL'})[0]
    [void]$missingProfileModel.SemanticEntryProfile.PSObject.Properties.Remove('MinP')
    $missingProfilePath=Join-Path $root 'missing-minp-qwen-runtime-registry.json'
    [System.IO.File]::WriteAllText($missingProfilePath,(ConvertTo-Json -InputObject $missingProfileObject -Depth 30),(New-Object System.Text.UTF8Encoding($false)))
    Assert-Throws { Get-Qwen36InteractiveSemanticProfileSnapshot -RegistryPath $missingProfilePath } 'A missing required sampler field is rejected during profile snapshot validation.'
$powerShellExe=Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
function New-Qwen36DispatchGuardFixture {
    param([Parameter(Mandatory=$true)][string]$RequestId)
    $fixtureBasePath=Join-Path $root 'DispatchGuardFixtures'
    $fixtureConversation=New-Qwen36Conversation -BasePath $fixtureBasePath -SystemPrompt 'Dispatch guard RequestId-less creation-event regression.'
    $fixturePayloadSha=Get-Qwen36Sha256Text -Text ('dispatch-guard-'+$RequestId)
    $fixturePreparedData=[ordered]@{
        RequestId=$RequestId
        UserText='Synthetic dispatch-guard request.'
        RequestSha256=$fixturePayloadSha
    }
    $fixtureAdmission=Enter-Qwen36ConversationRequestLease -ConversationId $fixtureConversation.Metadata.ConversationId -RequestId $RequestId -PayloadSha256 $fixturePayloadSha -PreparedData $fixturePreparedData -BasePath $fixtureBasePath
    if([string]$fixtureAdmission.Status -cne 'Admitted'){throw ('Dispatch-guard regression fixture could not acquire its lease: '+[string]$fixtureAdmission.Status+' '+[string]$fixtureAdmission.Reason)}
    if([string]$fixtureAdmission.Lease.BasePath -cne $fixtureBasePath){throw 'Dispatch-guard regression fixture lease did not retain its isolated BasePath.'}
    return [pscustomobject]@{
        Conversation=$fixtureConversation
        BasePath=$fixtureBasePath
        RequestId=$RequestId
        PayloadSha256=$fixturePayloadSha
        Lease=$fixtureAdmission.Lease
    }
}
function Invoke-LeaseWorker {
    param([string]$ConversationId,[string]$RequestId,[string]$Mode,[string]$BasePath='')
    if([string]::IsNullOrWhiteSpace($BasePath)){$BasePath=$root}
    $resultPath=Join-Path $BasePath ($RequestId+'.worker.json')
    $workerToRun=$WorkerScript
    $extraArguments=@()
    if($Mode -eq 'AbandonAfterLeaseAcquire'){
        $workerToRun=Join-Path $BasePath ('IntegratedLeaseWorker-'+$Mode+'.ps1')
        $workerBody=@'
param([string]$BasePath,[string]$ConversationId,[string]$RequestId,[string]$Mode,[string]$ResultPath,[string]$RepoRoot)
$ErrorActionPreference='Stop'
$moduleRoot=Join-Path $RepoRoot 'LocalAI\Launcher\Modules\Qwen35Inference'
. (Join-Path $moduleRoot 'Qwen36BaselineConversationStore.ps1')
. (Join-Path $moduleRoot 'Qwen36BaselineInteractiveLease.ps1')
. (Join-Path $moduleRoot 'Qwen36BaselineChat.ps1')
$payload=Get-Qwen36Sha256Text -Text $RequestId
if($Mode -ceq 'AbandonAfterLeaseAcquire'){
    $result=Enter-Qwen36InteractiveLease -ConversationId $ConversationId -RequestId $RequestId -PayloadSha256 $payload -BasePath $BasePath
}else{
    $preparedData=[ordered]@{
        RequestId=$RequestId
        UserText='Synthetic worker prepared request.'
        RequestSha256=$payload
        CountDispatchEntered=$false
        GenerationDispatched=$false
    }
    $result=Enter-Qwen36ConversationRequestLease -ConversationId $ConversationId -RequestId $RequestId -PayloadSha256 $payload -PreparedData $preparedData -BasePath $BasePath
}
if([string]$result.Status -cne 'Admitted'){throw ('Worker admission failed: '+[string]$result.Status+' '+[string]$result.Reason)}
[ordered]@{Status=[string]$Mode;AdmissionStatus=[string]$result.Status;RequestId=$RequestId;ConversationId=$ConversationId}|ConvertTo-Json -Compress|Set-Content -LiteralPath $ResultPath -Encoding UTF8
# Intentional process exit while owning the mutex: the parent exercises abandoned recovery.
exit 0
'@
        [System.IO.File]::WriteAllText($workerToRun,$workerBody,(New-Object System.Text.UTF8Encoding($false)))
        $extraArguments=@('-RepoRoot',$repoRoot)
    }
    $argumentList=@('-NoProfile','-ExecutionPolicy','Bypass','-File',$workerToRun,'-BasePath',$BasePath,'-ConversationId',$ConversationId,'-RequestId',$RequestId,'-Mode',$Mode,'-ResultPath',$resultPath)+$extraArguments
    $process=Start-Process -FilePath $powerShellExe -ArgumentList $argumentList -PassThru -Wait -WindowStyle Hidden
    if($process.ExitCode -ne 0){
        $workerDiagnostic='No worker diagnostic file was produced.'
        if(Test-Path -LiteralPath $resultPath -PathType Leaf){
            try{$workerDiagnostic=[string](Get-Content -LiteralPath $resultPath -Raw -Encoding UTF8|ConvertFrom-Json -ErrorAction Stop|ForEach-Object{$_.Error})}catch{}
        }
        throw ('Lease worker exited with '+$process.ExitCode+' ('+$Mode+'): '+$workerDiagnostic)
    }
    if(-not(Test-Path -LiteralPath $resultPath -PathType Leaf)){throw ('Lease worker produced no result ('+$Mode+').')}
    return (Get-Content -LiteralPath $resultPath -Raw -Encoding UTF8|ConvertFrom-Json)
}
function Invoke-Qwen36TestAbandonedMutexOwnerThread {
    param([Parameter(Mandatory=$true)][string]$MutexName)
    if($null -eq ('LocalAIQwen36AbandonedMutexThreadFixture' -as [type])){
        Add-Type -TypeDefinition @'
using System;
using System.Threading;

public static class LocalAIQwen36AbandonedMutexThreadFixture
{
    public static Mutex MutexHandle;
    public static Thread OwnerThread;
    public static int OwnerThreadManagedId;
    public static bool Acquired;
    public static string Failure;

    public static int Abandon(string mutexName)
    {
        MutexHandle = new Mutex(false, mutexName);
        OwnerThreadManagedId = 0;
        Acquired = false;
        Failure = null;
        OwnerThread = new Thread(new ThreadStart(delegate()
        {
            try
            {
                try { MutexHandle.WaitOne(); Acquired = true; }
                catch (AbandonedMutexException) { Acquired = true; }
                OwnerThreadManagedId = Thread.CurrentThread.ManagedThreadId;
            }
            catch (Exception error) { Failure = error.ToString(); }
        }));
        OwnerThread.IsBackground = true;
        OwnerThread.Start();
        if (!OwnerThread.Join(TimeSpan.FromSeconds(10)))
            throw new TimeoutException("Synthetic mutex owner thread did not terminate.");
        if (OwnerThread.IsAlive || !Acquired || OwnerThreadManagedId <= 0)
            throw new InvalidOperationException("Synthetic mutex owner thread did not acquire and abandon the mutex: " + Failure);
        return OwnerThreadManagedId;
    }

    public static void DisposeHandle()
    {
        if (MutexHandle != null)
        {
            MutexHandle.Dispose();
            MutexHandle = null;
        }
    }
}
'@ -ErrorAction Stop
    }
    return [LocalAIQwen36AbandonedMutexThreadFixture]::Abandon($MutexName)
}

function Close-Qwen36TestAbandonedMutexOwnerThread {
    if($null -ne ('LocalAIQwen36AbandonedMutexThreadFixture' -as [type])){
        [LocalAIQwen36AbandonedMutexThreadFixture]::DisposeHandle()
    }
}

function Set-Qwen36TestLeaseJournalMutation {
    param([Parameter(Mandatory=$true)][string]$BasePath,[Parameter(Mandatory=$true)][string]$RequestId,[Parameter(Mandatory=$true)][string]$Mutation)
    $paths=Get-Qwen36LeasePaths -BasePath $BasePath
    $events=@(Read-Qwen36EventLog -Path $paths.EventsPath)
    $rewritten=New-Object System.Collections.ArrayList
    foreach($event in $events){
        $eventRequestId=''
        if($null -ne $event.Data -and $null -ne $event.Data.PSObject.Properties['RequestId']){
            $eventRequestId=[string]$event.Data.RequestId
        }
        $isTarget=($eventRequestId -ceq $RequestId)
        $isAcquired=($isTarget -and [string]$event.EventType -ceq 'InteractiveLeaseAcquired')
        $isDispatch=($isTarget -and [string]$event.EventType -ceq 'InteractiveDispatchStarted')
        if($isAcquired -and $Mutation -ceq 'JournalMissingAcquisition'){continue}
        if($isDispatch -and $Mutation -ceq 'JournalMissingDispatch'){continue}
        $data=$event.Data
        if(($isAcquired -and $Mutation -in @('JournalMissingAcquisitionLeaseId','JournalWrongAcquisitionLeaseId')) -or
           ($isDispatch -and $Mutation -in @('JournalMissingDispatchId','JournalWrongDispatchId'))){
            $copy=[ordered]@{}
            foreach($property in $data.PSObject.Properties){$copy[$property.Name]=$property.Value}
            if($isAcquired){
                if($Mutation -ceq 'JournalMissingAcquisitionLeaseId'){$copy.Remove('LeaseId')}
                else{$copy.LeaseId='ffffffffffffffffffffffffffffffff'}
            }else{
                if($Mutation -ceq 'JournalMissingDispatchId'){$copy.Remove('DispatchId')}
                else{$copy.DispatchId='eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee'}
            }
            $data=$copy
        }
        [void]$rewritten.Add([pscustomobject]@{
            EventType=[string]$event.EventType;Data=$data;AtUtc=[string]$event.AtUtc;EventId=[string]$event.EventId
        })
        if(($isAcquired -and $Mutation -ceq 'JournalDuplicateAcquisition') -or
           ($isDispatch -and $Mutation -ceq 'JournalDuplicateDispatch')){
            [void]$rewritten.Add([pscustomobject]@{
                EventType=[string]$event.EventType;Data=$data;AtUtc=[string]$event.AtUtc;EventId=[Guid]::NewGuid().ToString('N')
            })
        }
    }
    $lines=New-Object System.Collections.Generic.List[string]
    $sequence=0;$previousHash=''
    foreach($item in $rewritten){
        $sequence++
        $base=[ordered]@{
            SchemaVersion=1;Sequence=$sequence;EventId=$item.EventId;AtUtc=$item.AtUtc
            EventType=$item.EventType;Data=$item.Data;PreviousEventSha256=$previousHash
        }
        $hash=Get-Qwen36Sha256Text -Text (ConvertTo-Qwen36CompactJson -Value $base)
        $record=[ordered]@{}
        foreach($key in $base.Keys){$record[$key]=$base[$key]}
        $record.EventSha256=$hash
        [void]$lines.Add((ConvertTo-Qwen36CompactJson -Value $record))
        $previousHash=$hash
    }
    [IO.File]::WriteAllLines($paths.EventsPath,$lines.ToArray(),(New-Object System.Text.UTF8Encoding($false)))
}

function New-Qwen36AdmissionProtocolRecoveryFixture {
    param(
        [Parameter(Mandatory=$true)][string]$Name,
        [ValidateSet('LegacyPreparedPendingLease','LeaseFirstMarkerless','LeaseFirstMarked')][string]$Protocol,
        [int]$OwnerPid=2000000000,
        [int]$OwnerThreadId=17
    )
    $basePath=Join-Path $root ('AdmissionProtocol-'+$Name)
    $conversation=New-Qwen36Conversation -BasePath $basePath -SystemPrompt ('Synthetic admission protocol recovery fixture '+$Name+'.')
    $conversationId=[string]$conversation.Metadata.ConversationId
    $requestId=[Guid]::NewGuid().ToString('N')
    $leaseId=[Guid]::NewGuid().ToString('N')
    $dispatchId=[Guid]::NewGuid().ToString('N')
    $payloadSha=Get-Qwen36Sha256Text -Text ('admission-protocol-fixture-'+$Name+'-'+$requestId)
    $preparedData=[ordered]@{
        RequestId=$requestId;UserText=('Synthetic no-replay recovery request '+$Name+'.');RequestSha256=$payloadSha
        InputTokens=23;RequestedOutputTokens=512;EffectiveOutputTokens=512;ThinkingBudgetTokens=128
        ContextTokens=16384;ContextProfileId='CTX16384'
    }

    if($Protocol -ceq 'LegacyPreparedPendingLease'){
        [void](Add-Qwen36ConversationEvent -ConversationId $conversationId -EventType 'RequestPrepared' -Data $preparedData -BasePath $basePath)
        Start-Sleep -Milliseconds 3
        Set-Qwen36ConversationStatus -ConversationId $conversationId -Status 'RequestPending' -Reason 'Legacy prepared/pending-before-lease fixture.' -RequestId $requestId -BasePath $basePath
        Start-Sleep -Milliseconds 3
    }

    $startTime='2026-01-01T00:00:00.0000000Z'
    if($OwnerPid -eq $PID){$startTime=[System.Diagnostics.Process]::GetCurrentProcess().StartTime.ToUniversalTime().ToString('o')}
    $activeAcquiredAtUtc=[DateTime]::UtcNow.AddSeconds(-1).ToString('o')
    if($Protocol -ceq 'LegacyPreparedPendingLease'){
        # Legacy acquisition follows durable RequestPending; retain that chronology
        # rather than borrowing the lease-first fixture's older timestamp.
        $activeAcquiredAtUtc=[DateTime]::UtcNow.ToString('o')
    }
    $state=[ordered]@{
        SchemaVersion=1;Status='Acquired';LeaseId=$leaseId;RequestId=$requestId;ConversationId=$conversationId
        PayloadSha256=$payloadSha;OwnerPid=$OwnerPid;OwnerThreadId=$OwnerThreadId
        AcquiredAtUtc=$activeAcquiredAtUtc;UpdatedAtUtc=[DateTime]::UtcNow.ToString('o')
        DispatchId='';RequestBytesCommitted=0;Outcome='InProgress';ResponseSha256='';HttpStatus=0;Reason='';TerminalAtUtc=''
    }
    if($Protocol -ne 'LegacyPreparedPendingLease'){
        $state.OwnerProcessStartTimeUtc=$startTime
        if($Protocol -ceq 'LeaseFirstMarked'){$state.AdmissionProtocol='Qwen36LeaseFirstV1'}
    }
    $active=[pscustomobject]$state
    Set-Qwen36LeaseActive -State $active -BasePath $basePath

    $acquiredData=[ordered]@{
        LeaseId=$leaseId;RequestId=$requestId;ConversationId=$conversationId;PayloadSha256=$payloadSha;OwnerPid=$OwnerPid
    }
    if($Protocol -ne 'LegacyPreparedPendingLease'){
        $acquiredData.OwnerThreadId=$OwnerThreadId
        $acquiredData.OwnerProcessStartTimeUtc=[string]$active.OwnerProcessStartTimeUtc
        if($Protocol -ceq 'LeaseFirstMarked'){$acquiredData.AdmissionProtocol='Qwen36LeaseFirstV1'}
    }
    [void](Write-Qwen36LeaseEvent -BasePath $basePath -EventType 'InteractiveLeaseAcquired' -Data $acquiredData)

    if($Protocol -ne 'LegacyPreparedPendingLease'){
        Start-Sleep -Milliseconds 3
        [void](Add-Qwen36ConversationEvent -ConversationId $conversationId -EventType 'RequestPrepared' -Data $preparedData -BasePath $basePath)
        Start-Sleep -Milliseconds 3
        Set-Qwen36ConversationStatus -ConversationId $conversationId -Status 'RequestPending' -Reason 'Lease-first prepared/pending fixture.' -RequestId $requestId -BasePath $basePath
    }

    Start-Sleep -Milliseconds 3
    $active.Status='DispatchStarted';$active.DispatchId=$dispatchId
    Set-Qwen36LeaseActive -State $active -BasePath $basePath
    [void](Write-Qwen36LeaseEvent -BasePath $basePath -EventType 'InteractiveDispatchStarted' -Data ([ordered]@{
        RequestId=$requestId;ConversationId=$conversationId;DispatchId=$dispatchId;Route='/v1/chat/completions';PayloadSha256=$payloadSha
    }))
    Start-Sleep -Milliseconds 3
    $active.Status='RequestBytesCommitted';$active.RequestBytesCommitted=1234
    Set-Qwen36LeaseActive -State $active -BasePath $basePath
    [void](Write-Qwen36LeaseEvent -BasePath $basePath -EventType 'InteractiveRequestBytesCommitted' -Data ([ordered]@{
        RequestId=$requestId;DispatchId=$dispatchId;ByteCount=1234
    }))

    # Reopen all persisted inputs before recovery. Both append-only logs retain
    # independently valid sequence/hash chains.
    $reopenedConversation=Get-Qwen36Conversation -ConversationId $conversationId -BasePath $basePath
    $reopenedActive=Get-Qwen36LeaseActive -BasePath $basePath
    $reopenedLeaseEvents=@(Read-Qwen36EventLog -Path (Get-Qwen36LeasePaths -BasePath $basePath).EventsPath)
    if(@($reopenedConversation.Events|Where-Object{$_.EventType -eq 'RequestPrepared' -and [string]$_.Data.RequestId -ceq $requestId}).Count -ne 1 -or
       @($reopenedConversation.Events|Where-Object{$_.EventType -eq 'ConversationStatusChanged' -and [string]$_.Data.RequestId -ceq $requestId -and [string]$_.Data.Status -ceq 'RequestPending'}).Count -ne 1 -or
       @($reopenedLeaseEvents|Where-Object{$_.EventType -eq 'InteractiveLeaseAcquired' -and [string]$_.Data.RequestId -ceq $requestId}).Count -ne 1){
        throw 'Persisted admission protocol fixture did not reopen with its exact Prepared/Pending/acquired records.'
    }
    return [pscustomobject]@{
        Name=$Name;Protocol=$Protocol;BasePath=$basePath;ConversationId=$conversationId;RequestId=$requestId
        LeaseId=$leaseId;DispatchId=$dispatchId;PayloadSha256=$payloadSha
        ConversationEventsPath=(Join-Path (Get-Qwen36ConversationDirectory -ConversationId $conversationId -BasePath $basePath) 'events.jsonl')
        LeaseEventsPath=(Get-Qwen36LeasePaths -BasePath $basePath).EventsPath
        ActivePath=(Get-Qwen36LeasePaths -BasePath $basePath).ActivePath
        Conversation=$reopenedConversation;Active=$reopenedActive;LeaseEvents=$reopenedLeaseEvents
    }
}

function Set-Qwen36TestJournalEventMutation {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [Parameter(Mandatory=$true)][string]$RequestId,
        [Parameter(Mandatory=$true)][string]$EventType,
        [Parameter(Mandatory=$true)][ValidateSet('SetField','RemoveField','Duplicate','RemoveEvent','SetTimestamp')][string]$Mutation,
        [string]$Field='',
        $Value=$null,
        [string]$Status=''
    )
    $events=@(Read-Qwen36EventLog -Path $Path)
    $rewritten=New-Object System.Collections.Generic.List[object]
    $matched=$false
    foreach($event in $events){
        $eventRequestId=''
        if($null -ne $event.Data -and $null -ne $event.Data.PSObject.Properties['RequestId']){$eventRequestId=[string]$event.Data.RequestId}
        $target=([string]$event.EventType -ceq $EventType -and $eventRequestId -ceq $RequestId)
        if($target -and -not [string]::IsNullOrWhiteSpace($Status)){$target=([string]$event.Data.Status -ceq $Status)}
        if(-not $target){
            [void]$rewritten.Add([pscustomobject]@{EventType=[string]$event.EventType;Data=$event.Data;AtUtc=[string]$event.AtUtc;EventId=[string]$event.EventId})
            continue
        }
        $matched=$true
        if($Mutation -ceq 'RemoveEvent'){continue}
        $data=$event.Data
        if($Mutation -in @('SetField','RemoveField')){
            $copy=[ordered]@{}
            foreach($property in $event.Data.PSObject.Properties){$copy[$property.Name]=$property.Value}
            if($Mutation -ceq 'SetField'){$copy[$Field]=$Value}
            else{[void]$copy.Remove($Field)}
            $data=$copy
        }
        $atUtc=[string]$event.AtUtc
        if($Mutation -ceq 'SetTimestamp'){$atUtc=[string]$Value}
        [void]$rewritten.Add([pscustomobject]@{EventType=[string]$event.EventType;Data=$data;AtUtc=$atUtc;EventId=[string]$event.EventId})
        if($Mutation -ceq 'Duplicate'){
            [void]$rewritten.Add([pscustomobject]@{EventType=[string]$event.EventType;Data=$data;AtUtc=$atUtc;EventId=[Guid]::NewGuid().ToString('N')})
        }
    }
    if(-not $matched){throw ('Test journal mutation did not find '+$EventType+' for RequestId '+$RequestId+'.')}
    $lines=New-Object System.Collections.Generic.List[string]
    $sequence=0;$previousHash=''
    foreach($item in $rewritten){
        $sequence++
        $base=[ordered]@{
            SchemaVersion=1;Sequence=$sequence;EventId=$item.EventId;AtUtc=$item.AtUtc
            EventType=$item.EventType;Data=$item.Data;PreviousEventSha256=$previousHash
        }
        $hash=Get-Qwen36Sha256Text -Text (ConvertTo-Qwen36CompactJson -Value $base)
        $record=[ordered]@{}
        foreach($key in $base.Keys){$record[$key]=$base[$key]}
        $record.EventSha256=$hash
        [void]$lines.Add((ConvertTo-Qwen36CompactJson -Value $record))
        $previousHash=$hash
    }
    [IO.File]::WriteAllLines($Path,$lines.ToArray(),(New-Object System.Text.UTF8Encoding($false)))
}

function Move-Qwen36TestJournalEventBefore {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [Parameter(Mandatory=$true)][string]$RequestId,
        [Parameter(Mandatory=$true)][string]$EventType,
        [Parameter(Mandatory=$true)][string]$BeforeEventType
    )
    $events=@(Read-Qwen36EventLog -Path $Path)
    $target=@($events|Where-Object{$_.EventType -ceq $EventType -and [string]$_.Data.RequestId -ceq $RequestId})
    $before=@($events|Where-Object{$_.EventType -ceq $BeforeEventType -and [string]$_.Data.RequestId -ceq $RequestId})
    if($target.Count -ne 1 -or $before.Count -ne 1){throw 'Journal event reorder requires exactly one target and one anchor event.'}
    $reordered=New-Object System.Collections.Generic.List[object]
    $inserted=$false
    foreach($event in $events){
        if([string]$event.EventType -ceq $EventType -and [string]$event.Data.RequestId -ceq $RequestId){continue}
        if(-not $inserted -and [string]$event.EventType -ceq $BeforeEventType -and [string]$event.Data.RequestId -ceq $RequestId){
            [void]$reordered.Add([pscustomobject]@{EventType=[string]$target[0].EventType;Data=$target[0].Data;AtUtc=[string]$target[0].AtUtc;EventId=[string]$target[0].EventId})
            $inserted=$true
        }
        [void]$reordered.Add([pscustomobject]@{EventType=[string]$event.EventType;Data=$event.Data;AtUtc=[string]$event.AtUtc;EventId=[string]$event.EventId})
    }
    if(-not $inserted){throw 'Journal event reorder anchor was not found after target selection.'}
    $lines=New-Object System.Collections.Generic.List[string]
    $sequence=0;$previousHash=''
    foreach($item in $reordered){
        $sequence++
        $base=[ordered]@{
            SchemaVersion=1;Sequence=$sequence;EventId=$item.EventId;AtUtc=$item.AtUtc
            EventType=$item.EventType;Data=$item.Data;PreviousEventSha256=$previousHash
        }
        $hash=Get-Qwen36Sha256Text -Text (ConvertTo-Qwen36CompactJson -Value $base)
        $record=[ordered]@{}
        foreach($key in $base.Keys){$record[$key]=$base[$key]}
        $record.EventSha256=$hash
        [void]$lines.Add((ConvertTo-Qwen36CompactJson -Value $record))
        $previousHash=$hash
    }
    [IO.File]::WriteAllLines($Path,$lines.ToArray(),(New-Object System.Text.UTF8Encoding($false)))
}


function Set-Qwen36TestActiveField {
    param([Parameter(Mandatory=$true)][string]$BasePath,[Parameter(Mandatory=$true)][string]$Field,$Value=$null,[switch]$Remove)
    $path=(Get-Qwen36LeasePaths -BasePath $BasePath).ActivePath
    $active=Get-Qwen36LeaseActive -BasePath $BasePath
    $property=$active.PSObject.Properties[$Field]
    if($Remove){
        if($null -ne $property){[void]$active.PSObject.Properties.Remove($Field)}
    }elseif($null -ne $property){
        $property.Value=$Value
    }else{
        $active|Add-Member -MemberType NoteProperty -Name $Field -Value $Value
    }
    Write-Qwen36AtomicJson -Path $path -Value $active
}

function Assert-Qwen36AdmissionRecoveryRejected {
    param([Parameter(Mandatory=$true)]$Fixture,[Parameter(Mandatory=$true)][string]$Label)
    $activeBefore=[IO.File]::ReadAllText($Fixture.ActivePath)
    $leaseBefore=[IO.File]::ReadAllText($Fixture.LeaseEventsPath)
    $metadataPath=Join-Path (Get-Qwen36ConversationDirectory -ConversationId $Fixture.ConversationId -BasePath $Fixture.BasePath) 'conversation.json'
    $metadataBefore=[IO.File]::ReadAllText($metadataPath)
    $conversationBefore=[IO.File]::ReadAllText($Fixture.ConversationEventsPath)
    Assert-Throws {
        [void](Get-Qwen36ConversationRequestRecoveryEvidence -Active (Get-Qwen36LeaseActive -BasePath $Fixture.BasePath) -BasePath $Fixture.BasePath)
    } ('Shared recovery validator rejects '+$Label+'.')
    Assert-True ($activeBefore -ceq [IO.File]::ReadAllText($Fixture.ActivePath) -and
        $leaseBefore -ceq [IO.File]::ReadAllText($Fixture.LeaseEventsPath) -and
        $metadataBefore -ceq [IO.File]::ReadAllText($metadataPath) -and
        $conversationBefore -ceq [IO.File]::ReadAllText($Fixture.ConversationEventsPath)) ('Rejected '+$Label+' leaves active.json and both journal/metadata sets byte-for-byte unchanged.')
}


function New-Qwen36AcknowledgementFinalizerFixture {
    param(
        [Parameter(Mandatory=$true)][string]$Name,
        [ValidateSet('StringTrue','StringFalse','BooleanFalse','Missing','BooleanTrue')][string]$NoRetryKind='BooleanTrue',
        [ValidateSet('BeforeOutcomeUnknown','AfterOutcomeUnknown','AfterActive','Duplicate','MissingOutcomeUnknownStatus')][string]$AcknowledgementPlacement='AfterOutcomeUnknown',
        [ValidateSet('None','MissingRequestId','MissingLeaseId','WrongLeaseId','MissingDispatchId','WrongDispatchId','WrongConversationId','DuplicateWrongConversation','GlobalWrongRequestId','ConversationWrongRequestId','PreparedWrongRequestId','ConversationMissingRequestId','ConversationMissingLeaseId','ConversationWrongLeaseId','ConversationMissingDispatchId','ConversationWrongDispatchId','PreparedMissingRequestId','PreparedMissingLeaseId','PreparedWrongLeaseId','PreparedMissingDispatchId','PreparedWrongDispatchId','PreparedMissingConversationId','PreparedWrongConversationId','PreparedLegacyAbbreviated','PreparedAndConversationLegacyAbbreviated','MissingConversationId','ConversationMissingConversationId','ConversationWrongConversationId','JournalMissingAcquisitionLeaseId','JournalWrongAcquisitionLeaseId','JournalMissingDispatchId','JournalWrongDispatchId','JournalMissingAcquisition','JournalDuplicateAcquisition','JournalMissingDispatch','JournalDuplicateDispatch')][string]$IdentityMutation='None',
        [switch]$SkipConversationAcknowledgement,
        [switch]$SkipPreparedIntent,
        [switch]$SkipGlobalAcknowledgement
    )
    $fixtureBasePath=Join-Path $root ('AcknowledgementFinalizer-'+[Guid]::NewGuid().ToString('N'))
    $fixtureConversation=New-Qwen36Conversation -BasePath $fixtureBasePath -SystemPrompt ('Acknowledgement finalizer regression: '+$Name)
    $requestId=[Guid]::NewGuid().ToString('N')
    $userText='Acknowledgement finalizer regression request: '+$Name
    $payloadSha=Get-Qwen36Sha256Text -Text $userText
    $preparedData=[ordered]@{RequestId=$requestId;UserText=$userText;RequestSha256=$payloadSha}
    $admission=Enter-Qwen36ConversationRequestLease -ConversationId $fixtureConversation.Metadata.ConversationId -RequestId $requestId -PayloadSha256 $payloadSha -PreparedData $preparedData -BasePath $fixtureBasePath
    if([string]$admission.Status -cne 'Admitted'){throw ('Acknowledgement fixture admission failed: '+[string]$admission.Status)}
    [void](Start-Qwen36InteractiveDispatch -Lease $admission.Lease -Route '/v1/chat/completions')
    Set-Qwen36InteractiveRequestBytesCommitted -Lease $admission.Lease -ByteCount 1
    Complete-Qwen36InteractiveLease -Lease $admission.Lease -Outcome OutcomeUnknown -Reason ('Synthetic unresolved request for '+$Name)
    $current=Get-Qwen36Conversation -ConversationId $fixtureConversation.Metadata.ConversationId -BasePath $fixtureBasePath
    $fixtureLease=Get-Qwen36LeaseActive -BasePath $fixtureBasePath
    $appendPreparedIntent={
        $intentData=[ordered]@{
            RequestId=$requestId;ConversationId=[string]$fixtureConversation.Metadata.ConversationId
            LeaseId=[string]$fixtureLease.LeaseId;DispatchId=[string]$fixtureLease.DispatchId
            PreparedAtUtc=[DateTime]::UtcNow.ToString('o');NoRetry=$true
            Acknowledgement='Synthetic operator acknowledged unknown outcome; do not retry.'
        }
        switch($IdentityMutation){
            'PreparedMissingRequestId' {$intentData.Remove('RequestId')}
            'PreparedWrongRequestId' {$intentData.RequestId='dddddddddddddddddddddddddddddddd'}
            'PreparedMissingConversationId' {$intentData.Remove('ConversationId')}
            'PreparedWrongConversationId' {$intentData.ConversationId='cccccccccccccccccccccccccccccccc'}
            'PreparedMissingLeaseId' {$intentData.Remove('LeaseId')}
            'PreparedWrongLeaseId' {$intentData.LeaseId='ffffffffffffffffffffffffffffffff'}
            'PreparedMissingDispatchId' {$intentData.Remove('DispatchId')}
            'PreparedWrongDispatchId' {$intentData.DispatchId='eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee'}
        }
        if($IdentityMutation -in @('PreparedLegacyAbbreviated','PreparedAndConversationLegacyAbbreviated')){
            $intentData.Remove('ConversationId');$intentData.Remove('LeaseId');$intentData.Remove('DispatchId')
        }
        [void](Add-Qwen36ConversationEvent -ConversationId $fixtureConversation.Metadata.ConversationId -EventType 'RequestOutcomeUnknownAcknowledgementPrepared' -Data $intentData -BasePath $fixtureBasePath)
    }
    $appendAcknowledgement={
        param([string]$Kind)
        $data=[ordered]@{
            RequestId=$requestId;ConversationId=[string]$fixtureConversation.Metadata.ConversationId
            LeaseId=[string]$fixtureLease.LeaseId;DispatchId=[string]$fixtureLease.DispatchId
            AcknowledgedAtUtc=[DateTime]::UtcNow.ToString('o')
        }
        switch($IdentityMutation){
            'ConversationMissingRequestId' {$data.Remove('RequestId')}
            'ConversationWrongRequestId' {$data.RequestId='eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee'}
            'ConversationMissingConversationId' {$data.Remove('ConversationId')}
            'ConversationWrongConversationId' {$data.ConversationId='cccccccccccccccccccccccccccccccc'}
            'ConversationMissingLeaseId' {$data.Remove('LeaseId')}
            'ConversationWrongLeaseId' {$data.LeaseId='ffffffffffffffffffffffffffffffff'}
            'ConversationMissingDispatchId' {$data.Remove('DispatchId')}
            'ConversationWrongDispatchId' {$data.DispatchId='eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee'}
        }
        switch($Kind){
            'BooleanTrue' {$data.NoRetry=$true}
            'StringTrue' {$data.NoRetry='true'}
            'StringFalse' {$data.NoRetry='false'}
            'BooleanFalse' {$data.NoRetry=$false}
            'Missing' {}
            default {throw ('Unsupported synthetic NoRetry kind: '+$Kind)}
        }
        if($IdentityMutation -ceq 'PreparedAndConversationLegacyAbbreviated'){
            $data.Remove('ConversationId');$data.Remove('LeaseId');$data.Remove('DispatchId')
            $data.RecoveredFromPreparedAcknowledgement=$true
        }
        [void](Add-Qwen36ConversationEvent -ConversationId $fixtureConversation.Metadata.ConversationId -EventType 'RequestOutcomeUnknownAcknowledged' -Data $data -BasePath $fixtureBasePath)
    }
    if($AcknowledgementPlacement -ceq 'BeforeOutcomeUnknown' -and -not $SkipPreparedIntent){
        & $appendPreparedIntent
        if(-not $SkipConversationAcknowledgement){& $appendAcknowledgement $NoRetryKind}
    }
    [void](Add-Qwen36ConversationEvent -ConversationId $fixtureConversation.Metadata.ConversationId -EventType 'RequestOutcomeUnknown' -Data ([ordered]@{
        RequestId=$requestId;Reason='Synthetic dispatched request outcome is unknown.'
    }) -BasePath $fixtureBasePath)
    if($AcknowledgementPlacement -cne 'MissingOutcomeUnknownStatus'){
        Set-Qwen36ConversationStatus -ConversationId $fixtureConversation.Metadata.ConversationId -Status 'OutcomeUnknown' -Reason 'Synthetic dispatched request outcome is unknown.' -RequestId $requestId -BasePath $fixtureBasePath
    }
    if(-not $SkipPreparedIntent -and $AcknowledgementPlacement -cne 'BeforeOutcomeUnknown' -and $AcknowledgementPlacement -cne 'MissingOutcomeUnknownStatus'){
        & $appendPreparedIntent
    }
    if($AcknowledgementPlacement -ceq 'AfterActive'){
        [void](Write-Qwen36AppendOnlyEvent -Path $current.EventsPath -EventType 'ConversationStatusChanged' -Data ([ordered]@{
            Status='Active';Reason='Synthetic out-of-order Active status event.';RequestId=$requestId
        }))
        if(-not $SkipConversationAcknowledgement){& $appendAcknowledgement $NoRetryKind}
    }elseif($AcknowledgementPlacement -ceq 'AfterOutcomeUnknown'){
        if(-not $SkipConversationAcknowledgement){& $appendAcknowledgement $NoRetryKind}
    }elseif($AcknowledgementPlacement -ceq 'Duplicate'){
        if(-not $SkipConversationAcknowledgement){
            & $appendAcknowledgement $NoRetryKind
            & $appendAcknowledgement $NoRetryKind
        }
    }
    $globalAckData=[ordered]@{
        RequestId=$requestId;ConversationId=[string]$fixtureConversation.Metadata.ConversationId
        LeaseId=[string]$fixtureLease.LeaseId;DispatchId=[string]$fixtureLease.DispatchId
        AcknowledgedAtUtc=[DateTime]::UtcNow.ToString('o');NoRetry=$true
    }
    switch($IdentityMutation){
        'MissingRequestId' {$globalAckData.Remove('RequestId')}
        'MissingConversationId' {$globalAckData.Remove('ConversationId')}
        'GlobalWrongRequestId' {$globalAckData.RequestId='ffffffffffffffffffffffffffffffff'}
        'MissingLeaseId' {$globalAckData.Remove('LeaseId')}
        'WrongLeaseId' {$globalAckData.LeaseId='ffffffffffffffffffffffffffffffff'}
        'MissingDispatchId' {$globalAckData.Remove('DispatchId')}
        'WrongDispatchId' {$globalAckData.DispatchId='eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee'}
        'WrongConversationId' {$globalAckData.ConversationId='dddddddddddddddddddddddddddddddd'}
    }
    if(-not $SkipGlobalAcknowledgement){
        [void](Write-Qwen36LeaseEvent -BasePath $fixtureBasePath -EventType 'UnknownOutcomeAcknowledgedWithoutRetry' -Data $globalAckData)
        if($IdentityMutation -ceq 'DuplicateWrongConversation'){
            $duplicateData=[ordered]@{
                RequestId=$requestId;ConversationId='cccccccccccccccccccccccccccccccc'
                LeaseId=[string]$fixtureLease.LeaseId;DispatchId=[string]$fixtureLease.DispatchId
                AcknowledgedAtUtc=[DateTime]::UtcNow.ToString('o');NoRetry=$true
            }
            [void](Write-Qwen36LeaseEvent -BasePath $fixtureBasePath -EventType 'UnknownOutcomeAcknowledgedWithoutRetry' -Data $duplicateData)
        }
        $fixtureLease.Outcome='OutcomeUnknownAcknowledgementPending'
        $fixtureLease.Reason='Synthetic exact global acknowledgement is durable; conversation finalization remains pending.'
        Set-Qwen36LeaseActive -State $fixtureLease -BasePath $fixtureBasePath
    }
    return [pscustomobject]@{
        BasePath=$fixtureBasePath;ConversationId=[string]$fixtureConversation.Metadata.ConversationId
        RequestId=$requestId;LeaseId=[string]$fixtureLease.LeaseId;DispatchId=[string]$fixtureLease.DispatchId
    }
}
function New-Qwen36AbandonedLeaseGlobalAcknowledgementFixture {
    param(
        [Parameter(Mandatory=$true)][string]$Name,
        [ValidateSet('StringTrue','StringFalse','BooleanFalse','Missing','BooleanTrue')][string]$NoRetryKind,
        [ValidateSet('None','MissingRequestId','MissingLeaseId','WrongLeaseId','MissingDispatchId','WrongDispatchId','WrongConversationId','DuplicateWrongConversation','GlobalWrongRequestId','ConversationWrongRequestId','PreparedWrongRequestId','ConversationMissingRequestId','ConversationMissingLeaseId','ConversationWrongLeaseId','ConversationMissingDispatchId','ConversationWrongDispatchId','PreparedMissingRequestId','PreparedMissingLeaseId','PreparedWrongLeaseId','PreparedMissingDispatchId','PreparedWrongDispatchId','PreparedMissingConversationId','PreparedWrongConversationId','PreparedLegacyAbbreviated','PreparedAndConversationLegacyAbbreviated','MissingConversationId','ConversationMissingConversationId','ConversationWrongConversationId','JournalMissingAcquisitionLeaseId','JournalWrongAcquisitionLeaseId','JournalMissingDispatchId','JournalWrongDispatchId','JournalMissingAcquisition','JournalDuplicateAcquisition','JournalMissingDispatch','JournalDuplicateDispatch')][string]$IdentityMutation='None',
        [switch]$SkipConversationAcknowledgement
    )
    $fixtureBasePath=Join-Path $root ('AbandonedLeaseGlobalAck-'+[Guid]::NewGuid().ToString('N'))
    $fixtureConversation=New-Qwen36Conversation -BasePath $fixtureBasePath -SystemPrompt ('Abandoned lease global acknowledgement regression: '+$Name)
    $requestId=[Guid]::NewGuid().ToString('N')
    $userText='Abandoned lease global acknowledgement regression: '+$Name
    $payloadSha=Get-Qwen36Sha256Text -Text $userText
    $preparedData=[ordered]@{RequestId=$requestId;UserText=$userText;RequestSha256=$payloadSha}
    $admission=Enter-Qwen36ConversationRequestLease -ConversationId $fixtureConversation.Metadata.ConversationId -RequestId $requestId -PayloadSha256 $payloadSha -PreparedData $preparedData -BasePath $fixtureBasePath
    if([string]$admission.Status -cne 'Admitted'){throw ('Global acknowledgement fixture admission failed: '+[string]$admission.Status)}
    [void](Start-Qwen36InteractiveDispatch -Lease $admission.Lease -Route '/v1/chat/completions')
    Set-Qwen36InteractiveRequestBytesCommitted -Lease $admission.Lease -ByteCount 1
    Complete-Qwen36InteractiveLease -Lease $admission.Lease -Outcome OutcomeUnknown -Reason ('Synthetic unresolved request for '+$Name)
    [void](Add-Qwen36ConversationEvent -ConversationId $fixtureConversation.Metadata.ConversationId -EventType 'RequestOutcomeUnknown' -Data ([ordered]@{
        RequestId=$requestId;Reason='Synthetic dispatched request outcome is unknown.'
    }) -BasePath $fixtureBasePath)
    Set-Qwen36ConversationStatus -ConversationId $fixtureConversation.Metadata.ConversationId -Status 'OutcomeUnknown' -Reason 'Synthetic dispatched request outcome is unknown.' -RequestId $requestId -BasePath $fixtureBasePath

    $campaign=New-Qwen36RpgCampaign -CampaignName ('Global acknowledgement fixture '+$Name) -ConversationId $fixtureConversation.Metadata.ConversationId -ContextTokens 16384 -BasePath $fixtureBasePath
    $turnId=[Guid]::NewGuid().ToString('N')
    $playerTurn=Write-Qwen36RpgCampaignEvent -CampaignId $campaign.Metadata.CampaignId -EventType 'PlayerTurnPrepared' -Data ([ordered]@{
        TurnId=$turnId;TurnNumber=1;PlayerText='Synthetic player turn for global acknowledgement validation.';Actor='UserControlledDalen'
    }) -OperationId ('global-ack-player-turn-'+$requestId) -BasePath $fixtureBasePath
    [void](Write-Qwen36RpgCampaignEvent -CampaignId $campaign.Metadata.CampaignId -EventType 'CampaignTurnRequestLinked' -Data ([ordered]@{
        RequestId=$requestId;ConversationId=[string]$fixtureConversation.Metadata.ConversationId
        TurnId=$turnId;PlayerTurnEventId=[string]$playerTurn.EventId
        ContextPacketSha256=(Get-Qwen36Sha256Text -Text ('global-ack-context-'+$requestId))
    }) -OperationId ('global-ack-request-link-'+$requestId) -BasePath $fixtureBasePath)
    $active=Get-Qwen36LeaseActive -BasePath $fixtureBasePath
    $activeLeaseEvents=@(Read-Qwen36EventLog -Path (Get-Qwen36LeasePaths -BasePath $fixtureBasePath).EventsPath|Where-Object{[string]$_.Data.RequestId -ceq $requestId})
    [void](Resolve-Qwen36RpgCampaignAbandonedLease -ConversationId ([string]$fixtureConversation.Metadata.ConversationId) -RequestId $requestId -Lease $active -LeaseEvents $activeLeaseEvents -BasePath $fixtureBasePath)

    # Conversation evidence is valid and complete. Only the global acknowledgement
    # payload varies, isolating the automatic global-release bypass.
    if(-not $SkipConversationAcknowledgement){
        $conversationAckData=[ordered]@{
            RequestId=$requestId;ConversationId=[string]$fixtureConversation.Metadata.ConversationId
            LeaseId=[string]$active.LeaseId;DispatchId=[string]$active.DispatchId
            NoRetry=$true;AcknowledgedAtUtc=[DateTime]::UtcNow.ToString('o')
        }
        switch($IdentityMutation){
            'ConversationMissingRequestId' {$conversationAckData.Remove('RequestId')}
            'ConversationWrongRequestId' {$conversationAckData.RequestId='eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee'}
            'ConversationMissingConversationId' {$conversationAckData.Remove('ConversationId')}
            'ConversationWrongConversationId' {$conversationAckData.ConversationId='cccccccccccccccccccccccccccccccc'}
            'ConversationMissingLeaseId' {$conversationAckData.Remove('LeaseId')}
            'ConversationWrongLeaseId' {$conversationAckData.LeaseId='ffffffffffffffffffffffffffffffff'}
            'ConversationMissingDispatchId' {$conversationAckData.Remove('DispatchId')}
            'ConversationWrongDispatchId' {$conversationAckData.DispatchId='eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee'}
        }
        [void](Add-Qwen36ConversationEvent -ConversationId $fixtureConversation.Metadata.ConversationId -EventType 'RequestOutcomeUnknownAcknowledged' -Data $conversationAckData -BasePath $fixtureBasePath)
        if($IdentityMutation -notlike 'Conversation*'){
            Set-Qwen36ConversationStatus -ConversationId $fixtureConversation.Metadata.ConversationId -Status 'Active' -Reason 'Synthetic valid conversation acknowledgement.' -RequestId $requestId -BasePath $fixtureBasePath
        }
    }

    if($IdentityMutation -like 'Prepared*'){
        $preparedIntentData=[ordered]@{
            RequestId=$requestId;ConversationId=[string]$fixtureConversation.Metadata.ConversationId
            LeaseId=[string]$active.LeaseId;DispatchId=[string]$active.DispatchId
            PreparedAtUtc=[DateTime]::UtcNow.ToString('o');NoRetry=$true
            Acknowledgement='Synthetic operator acknowledged unknown outcome; do not retry.'
        }
        switch($IdentityMutation){
            'PreparedMissingRequestId' {$preparedIntentData.Remove('RequestId')}
            'PreparedWrongRequestId' {$preparedIntentData.RequestId='dddddddddddddddddddddddddddddddd'}
            'PreparedMissingConversationId' {$preparedIntentData.Remove('ConversationId')}
            'PreparedWrongConversationId' {$preparedIntentData.ConversationId='cccccccccccccccccccccccccccccccc'}
            'PreparedMissingLeaseId' {$preparedIntentData.Remove('LeaseId')}
            'PreparedWrongLeaseId' {$preparedIntentData.LeaseId='ffffffffffffffffffffffffffffffff'}
            'PreparedMissingDispatchId' {$preparedIntentData.Remove('DispatchId')}
            'PreparedWrongDispatchId' {$preparedIntentData.DispatchId='eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee'}
        }
        if($IdentityMutation -in @('PreparedLegacyAbbreviated','PreparedAndConversationLegacyAbbreviated')){
            $preparedIntentData.Remove('ConversationId');$preparedIntentData.Remove('LeaseId');$preparedIntentData.Remove('DispatchId')
        }
        [void](Add-Qwen36ConversationEvent -ConversationId $fixtureConversation.Metadata.ConversationId -EventType 'RequestOutcomeUnknownAcknowledgementPrepared' -Data $preparedIntentData -BasePath $fixtureBasePath)
    }
    $globalAckData=[ordered]@{
        RequestId=$requestId;ConversationId=[string]$fixtureConversation.Metadata.ConversationId
        LeaseId=[string]$active.LeaseId;DispatchId=[string]$active.DispatchId
        AcknowledgedAtUtc=[DateTime]::UtcNow.ToString('o')
    }
    switch($NoRetryKind){
        'StringTrue' {$globalAckData.NoRetry='true'}
        'StringFalse' {$globalAckData.NoRetry='false'}
        'BooleanFalse' {$globalAckData.NoRetry=$false}
        'Missing' {}
        'BooleanTrue' {$globalAckData.NoRetry=$true}
    }
    switch($IdentityMutation){
        'MissingRequestId' {$globalAckData.Remove('RequestId')}
        'MissingConversationId' {$globalAckData.Remove('ConversationId')}
        'GlobalWrongRequestId' {$globalAckData.RequestId='ffffffffffffffffffffffffffffffff'}
        'MissingLeaseId' {$globalAckData.Remove('LeaseId')}
        'WrongLeaseId' {$globalAckData.LeaseId='ffffffffffffffffffffffffffffffff'}
        'MissingDispatchId' {$globalAckData.Remove('DispatchId')}
        'WrongDispatchId' {$globalAckData.DispatchId='eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee'}
        'WrongConversationId' {$globalAckData.ConversationId='dddddddddddddddddddddddddddddddd'}
    }
    [void](Write-Qwen36LeaseEvent -BasePath $fixtureBasePath -EventType 'UnknownOutcomeAcknowledgedWithoutRetry' -Data $globalAckData)
    if($IdentityMutation -ceq 'DuplicateWrongConversation'){
        [void](Write-Qwen36LeaseEvent -BasePath $fixtureBasePath -EventType 'UnknownOutcomeAcknowledgedWithoutRetry' -Data ([ordered]@{
            RequestId=$requestId;ConversationId='cccccccccccccccccccccccccccccccc'
            LeaseId=[string]$active.LeaseId;DispatchId=[string]$active.DispatchId;NoRetry=$true
        }))
    }
    return [pscustomobject]@{
        BasePath=$fixtureBasePath;ConversationId=[string]$fixtureConversation.Metadata.ConversationId
        RequestId=$requestId;CampaignId=[string]$campaign.Metadata.CampaignId
    }
}
function New-Qwen36HistoricalAcknowledgementFixture {
    param(
        [Parameter(Mandatory=$true)][string]$Name,
        [ValidateSet('None','MissingRequestId','MissingLeaseId','WrongLeaseId','MissingDispatchId','WrongDispatchId','WrongConversationId','DuplicateWrongConversation','GlobalWrongRequestId','ConversationWrongRequestId','PreparedWrongRequestId','ConversationMissingRequestId','ConversationMissingLeaseId','ConversationWrongLeaseId','ConversationMissingDispatchId','ConversationWrongDispatchId','PreparedMissingRequestId','PreparedMissingLeaseId','PreparedWrongLeaseId','PreparedMissingDispatchId','PreparedWrongDispatchId','PreparedMissingConversationId','PreparedWrongConversationId','PreparedLegacyAbbreviated','PreparedAndConversationLegacyAbbreviated','MissingConversationId','ConversationMissingConversationId','ConversationWrongConversationId','JournalMissingAcquisitionLeaseId','JournalWrongAcquisitionLeaseId','JournalMissingDispatchId','JournalWrongDispatchId','JournalMissingAcquisition','JournalDuplicateAcquisition','JournalMissingDispatch','JournalDuplicateDispatch')][string]$IdentityMutation='None',
        [switch]$MissingConversationAcknowledgement
    )
    $fixture=New-Qwen36AcknowledgementFinalizerFixture -Name $Name -NoRetryKind 'BooleanTrue' -AcknowledgementPlacement 'AfterOutcomeUnknown' -IdentityMutation $IdentityMutation -SkipConversationAcknowledgement:$MissingConversationAcknowledgement

    # Link an unresolved campaign turn to the older request. The campaign must remain
    # unresolved on invalid identity and be finalized only after valid recovery.
    $campaign=New-Qwen36RpgCampaign -CampaignName ('Historical acknowledgement fixture '+$Name) -ConversationId $fixture.ConversationId -ContextTokens 16384 -BasePath $fixture.BasePath
    $turnId=[Guid]::NewGuid().ToString('N')
    $playerTurn=Write-Qwen36RpgCampaignEvent -CampaignId $campaign.Metadata.CampaignId -EventType 'PlayerTurnPrepared' -Data ([ordered]@{
        TurnId=$turnId;TurnNumber=1;PlayerText='Synthetic historical recovery turn.';Actor='UserControlledDalen'
    }) -OperationId ('historical-player-'+$fixture.RequestId) -BasePath $fixture.BasePath
    [void](Write-Qwen36RpgCampaignEvent -CampaignId $campaign.Metadata.CampaignId -EventType 'CampaignTurnRequestLinked' -Data ([ordered]@{
        RequestId=$fixture.RequestId;ConversationId=$fixture.ConversationId;TurnId=$turnId
        PlayerTurnEventId=[string]$playerTurn.EventId
        ContextPacketSha256=(Get-Qwen36Sha256Text -Text ('historical-context-'+$fixture.RequestId))
    }) -OperationId ('historical-link-'+$fixture.RequestId) -BasePath $fixture.BasePath)

    $oldActive=Get-Qwen36LeaseActive -BasePath $fixture.BasePath
    if([string]$oldActive.RequestId -cne $fixture.RequestId -or [string]$oldActive.Status -cne 'OutcomeUnknown'){
        throw 'Historical fixture does not own the expected original unknown lease.'
    }
    $archivePath=Join-Path (Get-Qwen36LeasePaths -BasePath $fixture.BasePath).ArchivePath ($fixture.RequestId+'.unknown.json')
    if(-not(Test-Path -LiteralPath $archivePath -PathType Leaf)){throw 'Historical fixture is missing its original archived lease.'}
    $oldLeaseEvents=@(Read-Qwen36EventLog -Path (Get-Qwen36LeasePaths -BasePath $fixture.BasePath).EventsPath|Where-Object{[string]$_.Data.RequestId -ceq $fixture.RequestId})
    [void](Resolve-Qwen36RpgCampaignAbandonedLease -ConversationId $fixture.ConversationId -RequestId $fixture.RequestId -Lease $oldActive -LeaseEvents $oldLeaseEvents -BasePath $fixture.BasePath)
    $oldActive.Status='Free';$oldActive.Outcome='SupersededFixtureSetup'
    Set-Qwen36LeaseActive -State $oldActive -BasePath $fixture.BasePath

    $newConversation=New-Qwen36Conversation -BasePath $fixture.BasePath -SystemPrompt 'Newer active request must remain unchanged.'
    $newRequestId=[Guid]::NewGuid().ToString('N')
    $newText='Newer active request '+$newRequestId
    $newPayload=Get-Qwen36Sha256Text -Text $newText
    $newPrepared=[ordered]@{RequestId=$newRequestId;UserText=$newText;RequestSha256=$newPayload}
    $newAdmission=Enter-Qwen36ConversationRequestLease -ConversationId $newConversation.Metadata.ConversationId -RequestId $newRequestId -PayloadSha256 $newPayload -PreparedData $newPrepared -BasePath $fixture.BasePath
    if([string]$newAdmission.Status -cne 'Admitted'){throw ('Could not establish newer active lease for historical fixture: '+[string]$newAdmission.Status)}
    return [pscustomobject]@{
        BasePath=$fixture.BasePath;ConversationId=$fixture.ConversationId;RequestId=$fixture.RequestId
        LeaseId=$fixture.LeaseId;DispatchId=$fixture.DispatchId;CampaignId=[string]$campaign.Metadata.CampaignId
        NewerConversationId=[string]$newConversation.Metadata.ConversationId;NewerRequestId=$newRequestId
        NewerLease=$newAdmission.Lease;ActivePath=(Get-Qwen36LeasePaths -BasePath $fixture.BasePath).ActivePath
    }
}

try{
    # A worker mode which never initializes the runtime-validation fault counter
    # must still write its ordinary diagnostic after the modules enable StrictMode.
    $uninitializedCounterConversationId='aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'
    $uninitializedCounterRequestId='99999999999949998999999999999999'
    $uninitializedCounterResultPath=Join-Path $root 'uninitialized-counter.worker.json'
    $uninitializedCounterArgs=@('-NoProfile','-ExecutionPolicy','Bypass','-File',$WorkerScript,'-BasePath',$root,'-ConversationId',$uninitializedCounterConversationId,'-RequestId',$uninitializedCounterRequestId,'-Mode','RecoverPending','-ResultPath',$uninitializedCounterResultPath)
    $uninitializedCounterProcess=Start-Process -FilePath $powerShellExe -ArgumentList $uninitializedCounterArgs -PassThru -Wait -WindowStyle Hidden
    $uninitializedCounterDiagnostic=$null
    if(Test-Path -LiteralPath $uninitializedCounterResultPath -PathType Leaf){
        $uninitializedCounterDiagnostic=Get-Content -LiteralPath $uninitializedCounterResultPath -Raw -Encoding UTF8|ConvertFrom-Json -ErrorAction Stop
    }
    $uninitializedCounterCallsProperty=$null
    if($null -ne $uninitializedCounterDiagnostic){
        $uninitializedCounterCallsProperty=$uninitializedCounterDiagnostic.PSObject.Properties['RuntimeValidationCalls']
    }
    Write-Host ('UNINITIALIZED COUNTER WORKER EXIT CODE: '+[string]$uninitializedCounterProcess.ExitCode) -ForegroundColor Yellow
    Write-Host ('UNINITIALIZED COUNTER WORKER DIAGNOSTIC: '+(ConvertTo-Json -InputObject $uninitializedCounterDiagnostic -Compress -Depth 12)) -ForegroundColor Yellow
    Assert-True ($uninitializedCounterProcess.ExitCode -eq 1 -and
        $null -ne $uninitializedCounterDiagnostic -and
        [string]$uninitializedCounterDiagnostic.Status -ceq 'Error' -and
        [string]$uninitializedCounterDiagnostic.Error -like ('Conversation metadata not found: '+$uninitializedCounterConversationId) -and
        -not [string]::IsNullOrWhiteSpace([string]$uninitializedCounterDiagnostic.FullyQualifiedErrorId) -and
        $null -eq $uninitializedCounterCallsProperty) 'A RecoverPending worker error with no fault-counter initialization still writes its diagnostic JSON under StrictMode.'

    # The dispatch guard must safely inspect a new conversation whose initial
    # ConversationCreated event intentionally has no RequestId property.
    $dispatchGuardFixture=New-Qwen36DispatchGuardFixture -RequestId 'dddddddddddd4ddd8ddddddddddddddd'
    $dispatchGuardCheck=Assert-Qwen36ConversationRequestMayDispatch -ConversationId $dispatchGuardFixture.Conversation.Metadata.ConversationId -RequestId $dispatchGuardFixture.RequestId -PayloadSha256 $dispatchGuardFixture.PayloadSha256 -Lease $dispatchGuardFixture.Lease -BasePath $dispatchGuardFixture.BasePath
    Assert-True ($dispatchGuardCheck.Passed -and $dispatchGuardCheck.RequestId -ceq $dispatchGuardFixture.RequestId) 'Dispatch guard accepts a correctly prepared pending request despite the RequestId-less ConversationCreated event.'
    $dispatchGuardLeaseEvents=@(Read-Qwen36EventLog -Path (Get-Qwen36LeasePaths -BasePath $dispatchGuardFixture.BasePath).EventsPath|Where-Object{[string]$_.Data.RequestId -ceq $dispatchGuardFixture.RequestId})
    Assert-True (@($dispatchGuardLeaseEvents|Where-Object{$_.EventType -eq 'InteractiveDispatchStarted'}).Count -eq 0 -and @($dispatchGuardLeaseEvents|Where-Object{$_.EventType -eq 'InteractiveRequestBytesCommitted'}).Count -eq 0) 'The direct dispatch-guard regression records no dispatch or committed request bytes.'
    Complete-Qwen36InteractiveLease -Lease $dispatchGuardFixture.Lease -Outcome RejectedBeforeDispatch -Reason 'Synthetic dispatch-guard success-path regression cleanup.'

    # Matching terminal and pre-dispatch rejection records continue to block dispatch.
    foreach($terminalFixtureCase in @(
        [pscustomobject]@{RequestId='eeeeeeeeeeee4eee8eeeeeeeeeeeeeee';EventType='RequestTerminalFailure'},
        [pscustomobject]@{RequestId='ffffffffffff4fff8fffffffffffffff';EventType='RequestRejectedBeforeDispatch'}
    )){
        $terminalFixture=New-Qwen36DispatchGuardFixture -RequestId $terminalFixtureCase.RequestId
        [void](Add-Qwen36ConversationEvent -ConversationId $terminalFixture.Conversation.Metadata.ConversationId -EventType $terminalFixtureCase.EventType -Data ([ordered]@{
            RequestId=$terminalFixture.RequestId
            Reason='Synthetic matching terminal/rejection event for dispatch-guard regression.'
            NoAutomaticRetry=$true
        }) -BasePath $terminalFixture.BasePath)
        Assert-Throws {
            Assert-Qwen36ConversationRequestMayDispatch -ConversationId $terminalFixture.Conversation.Metadata.ConversationId -RequestId $terminalFixture.RequestId -PayloadSha256 $terminalFixture.PayloadSha256 -Lease $terminalFixture.Lease -BasePath $terminalFixture.BasePath
        } ('Dispatch guard rejects a matching durable '+$terminalFixtureCase.EventType+' record.')
        $terminalFixtureLeaseEvents=@(Read-Qwen36EventLog -Path (Get-Qwen36LeasePaths -BasePath $terminalFixture.BasePath).EventsPath|Where-Object{[string]$_.Data.RequestId -ceq $terminalFixture.RequestId})
        Assert-True (@($terminalFixtureLeaseEvents|Where-Object{$_.EventType -eq 'InteractiveDispatchStarted'}).Count -eq 0 -and @($terminalFixtureLeaseEvents|Where-Object{$_.EventType -eq 'InteractiveRequestBytesCommitted'}).Count -eq 0) ('Matching '+$terminalFixtureCase.EventType+' keeps the synthetic lease pre-dispatch with zero request bytes.')
        Complete-Qwen36InteractiveLease -Lease $terminalFixture.Lease -Outcome RejectedBeforeDispatch -Reason 'Synthetic terminal-event guard regression cleanup.'
    }

    # Conversation create/reopen and two complete turns persist in ordered history.
    $conversation=New-Qwen36Conversation -BasePath $root -SystemPrompt 'Synthetic test system instruction.'
    $id=[string]$conversation.Metadata.ConversationId
    $admissionFilterRequestId='cccccccccccc4ccc8ccccccccccccccc'
    $creationOnlyDuplicates=@(Get-Qwen36ConversationRequestAdmissionDuplicates -Events $conversation.Events -RequestId $admissionFilterRequestId)
    Assert-True ($creationOnlyDuplicates.Count -eq 0) 'The RequestId-less ConversationCreated event is safely ignored by the request-admission duplicate scan.'
    $syntheticPreparedDuplicate=[pscustomobject]@{EventType='RequestPrepared';Data=[pscustomobject]@{RequestId=$admissionFilterRequestId}}
    $syntheticRejectedDuplicate=[pscustomobject]@{EventType='RequestRejectedBeforeDispatch';Data=[pscustomobject]@{RequestId=$admissionFilterRequestId}}
    $preparedDuplicateScanEvents=@($conversation.Events)+@($syntheticPreparedDuplicate)
    $rejectedDuplicateScanEvents=@($conversation.Events)+@($syntheticRejectedDuplicate)
    $preparedDuplicateMatches=@(Get-Qwen36ConversationRequestAdmissionDuplicates -Events $preparedDuplicateScanEvents -RequestId $admissionFilterRequestId)
    $rejectedDuplicateMatches=@(Get-Qwen36ConversationRequestAdmissionDuplicates -Events $rejectedDuplicateScanEvents -RequestId $admissionFilterRequestId)
    Assert-True ($preparedDuplicateMatches.Count -eq 1 -and $preparedDuplicateMatches[0].EventType -ceq 'RequestPrepared') 'A true duplicate RequestPrepared identity is still detected by the admission scan.'
    Assert-True ($rejectedDuplicateMatches.Count -eq 1 -and $rejectedDuplicateMatches[0].EventType -ceq 'RequestRejectedBeforeDispatch') 'A true duplicate RequestRejectedBeforeDispatch identity is still detected by the admission scan.'
    Assert-True ($conversation.Metadata.Status -eq 'Active') 'New conversation starts Active.'
    [void](Add-Qwen36ConversationEvent -ConversationId $id -EventType 'RequestPrepared' -Data ([ordered]@{RequestId='req-1';UserText='First question.'}) -BasePath $root)
    [void](Add-Qwen36ConversationEvent -ConversationId $id -EventType 'RequestResponseReceived' -Data ([ordered]@{RequestId='req-1';UserText='First question.';AssistantText='First answer.'}) -BasePath $root)
    [void](Add-Qwen36ConversationEvent -ConversationId $id -EventType 'RequestPrepared' -Data ([ordered]@{RequestId='req-2';UserText='Second question.'}) -BasePath $root)
    [void](Add-Qwen36ConversationEvent -ConversationId $id -EventType 'RequestResponseReceived' -Data ([ordered]@{RequestId='req-2';UserText='Second question.';AssistantText='Second answer.'}) -BasePath $root)
    $reopened=Get-Qwen36Conversation -ConversationId $id -BasePath $root
    $history=@(Get-Qwen36ConversationHistory -ConversationId $id -BasePath $root)
    Assert-True ($history.Count -eq 4) 'Two persisted turns reopen as four ordered messages.'
    Assert-True ($history[0].role -eq 'user' -and $history[1].role -eq 'assistant' -and $history[2].role -eq 'user' -and $history[3].role -eq 'assistant') 'Conversation role order is preserved.'
    Assert-True ($history[0].content -eq 'First question.' -and $history[3].content -eq 'Second answer.') 'Conversation message content is preserved.'
    Assert-True ($reopened.Events.Count -eq 5) 'Creation and four append-only events remain present.'
    $conversationList=@(Get-Qwen36ConversationList -BasePath $root)
    Assert-True ($conversationList.Count -eq 1) 'Saved conversation appears in the conversation list.'

    # Multi-turn token-count and completion builders must contain identical system/history content.
    $system='Synthetic system prompt.'
    $historyForRequest=@(
        [ordered]@{role='user';content='Turn one user.'},
        [ordered]@{role='assistant';content='Turn one assistant.'},
        [ordered]@{role='user';content='Turn two user.'},
        [ordered]@{role='assistant';content='Turn two assistant.'}
    )
    $newUser='Turn three user.'
    $countHistory=@($historyForRequest)+@([ordered]@{role='user';content=$newUser})
    $count=New-Qwen36MessagesCountRequest -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -SystemPrompt $system -History $countHistory
    $completion=New-Qwen36CompletionRequest -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -SystemPrompt $system -History $historyForRequest -UserText $newUser
    $parity=Test-Qwen36InteractiveMessageParity -CountRequest $count -CompletionRequest $completion
    Assert-True $parity.Passed 'Multi-turn count and completion messages match exactly.'
    Assert-True ($parity.CountMessageCount -eq 5 -and $parity.CompletionMessageCount -eq 5) 'All five non-system turns are represented in both requests.'
    Assert-True ($completion.Body.messages[0].role -eq 'system' -and $completion.Body.messages[5].content -eq $newUser) 'Completion request has system-first, ordered full history.'

    # Every serialized dispatch field must remain identical to the validated in-memory body.
    $serializedTamperCases=@(
        [pscustomobject]@{Name='messages and message content';Field='messages'},
        [pscustomobject]@{Name='model';Field='model'},
        [pscustomobject]@{Name='larger max_tokens effective budget';Field='max_tokens'},
        [pscustomobject]@{Name='thinking_budget';Field='thinking_budget'},
        [pscustomobject]@{Name='chat_template_kwargs';Field='chat_template_kwargs'}
    )
    foreach($serializedTamperCase in $serializedTamperCases){
        $serializedTamperPayload=ConvertFrom-Json -InputObject $completion.RequestJson -ErrorAction Stop
        switch($serializedTamperCase.Field){
            'messages' {$serializedTamperPayload.messages[1].content='Serialized user content diverges.'}
            'model' {$serializedTamperPayload.model='Different serialized model.'}
            'max_tokens' {$serializedTamperPayload.max_tokens=[int]$serializedTamperPayload.max_tokens+1}
            'thinking_budget' {$serializedTamperPayload.thinking_budget=[int]$serializedTamperPayload.thinking_budget+1}
            'chat_template_kwargs' {$serializedTamperPayload.chat_template_kwargs.enable_thinking=$false}
        }
        $serializedTamperRequest=[pscustomobject]@{
            Body=$completion.Body
            RequestJson=(ConvertTo-Qwen36CompactJson -Value $serializedTamperPayload)
            SemanticProfileSnapshot=$completion.SemanticProfileSnapshot
        }
        $serializedTamperParity=Test-Qwen36InteractiveMessageParity -CountRequest $count -CompletionRequest $serializedTamperRequest
        Assert-True (-not $serializedTamperParity.Passed -and @($serializedTamperParity.Errors|Where-Object{$_ -eq 'SerializedCompletionPayloadMismatch'}).Count -eq 1) ('Serialized '+$serializedTamperCase.Name+' tampering fails complete dispatch-payload parity.')
    }

    $completion.Body.messages[2].content='Tampered assistant message.'
    $mismatch=Test-Qwen36InteractiveMessageParity -CountRequest $count -CompletionRequest $completion
    Assert-True (-not $mismatch.Passed -and @($mismatch.Errors|Where-Object {$_ -like 'ContentMismatchAtMessage*'}).Count -gt 0) 'Changed content in an earlier turn fails parity.'

    # Exact fixed-context boundary; no truncation or context growth.
    $exact=Get-Qwen36InteractiveContextBudget -InputTokens 2752 -MaxTokens 768 -MinimumVisibleTokens 384 -RequestedThinkingBudgetTokens 384
    $over=Get-Qwen36InteractiveContextBudget -InputTokens 2753 -MaxTokens 768 -MinimumVisibleTokens 384 -RequestedThinkingBudgetTokens 384
    Assert-True ($exact.Fits -and $exact.RequiredTokens -eq 4096 -and $exact.RemainingTokens -eq 0) 'Exact 4096-token budget boundary is accepted.'
    Assert-True ($over.Fits -and $over.EffectiveOutputTokens -eq 767 -and $over.VisibleResponseAllowanceTokens -ge 384 -and $over.RequiredTokens -eq 4096) 'One token beyond the requested completion target is clamped to the remaining context while preserving visible output.'
    $genericBudget=Get-LocalAIRpgResponseBudget -InputTokens 1000 -ContextTokens 32768
    Assert-True ($genericBudget.Fits -and $genericBudget.RequestedOutputTokens -eq 16384 -and $genericBudget.EffectiveOutputTokens -eq 16384 -and $genericBudget.ThinkingBudgetTokens -eq 0 -and $genericBudget.VisibleResponseAllowanceTokens -eq 16384) 'Shared non-Qwen RPG policy defaults to a 16K completion allowance without an unrequested thinking budget.'
    $genericClamp=Get-LocalAIRpgResponseBudget -InputTokens 1000 -ContextTokens 10000
    Assert-True ($genericClamp.Fits -and $genericClamp.EffectiveOutputTokens -eq 8424 -and $genericClamp.VisibleResponseAllowanceTokens -eq 8424) 'Shared non-Qwen RPG policy clamps completion to actual remaining context after reserves.'
    $streamAccumulator=New-Qwen36InteractiveStreamAccumulator
    $streamFirst=ConvertFrom-Json -InputObject '{"choices":[{"index":0,"delta":{"content":"Hello","reasoning_content":"private "},"finish_reason":null}]}'
    $streamSecond=ConvertFrom-Json -InputObject '{"choices":[{"index":0,"delta":{"content":" world","reasoning_content":"reasoning"},"finish_reason":"stop"}],"usage":{"prompt_tokens":80,"completion_tokens":12,"completion_tokens_details":{"reasoning_tokens":4}},"timings":{"prompt_ms":50,"predicted_ms":120}}'
    $streamStateOne=Add-Qwen36InteractiveStreamChunk -Accumulator $streamAccumulator -Chunk $streamFirst
    $streamStateTwo=Add-Qwen36InteractiveStreamChunk -Accumulator $streamAccumulator -Chunk $streamSecond
    $streamResponse=ConvertFrom-Json -InputObject (ConvertTo-Qwen36InteractiveStreamResponse -Accumulator $streamAccumulator)
    Assert-True ($streamStateOne.GeneratedCharacters -eq 5 -and $streamStateTwo.GeneratedCharacters -eq 11 -and $streamStateTwo.FinishReason -eq 'stop') 'Stream accumulator tracks visible deltas and terminal finish reason across separate SSE chunks.'
    Assert-True ($streamResponse.choices[0].message.content -eq 'Hello world' -and $streamResponse.choices[0].message.reasoning_content -eq 'private reasoning') 'Stream accumulator returns exact visible and separate reasoning content for controlled post-stream validation.'
    Assert-True ($streamResponse.usage.prompt_tokens -eq 80 -and $streamResponse.usage.completion_tokens_details.reasoning_tokens -eq 4 -and $streamResponse.timings.predicted_ms -eq 120) 'Stream accumulator preserves terminal usage, reasoning-token and timing metadata.'
    $streamMissingDone=New-Qwen36InteractiveStreamAccumulator
    $streamMissingDone.FinishReason='stop'
    $missingDoneState=Get-Qwen36InteractiveStreamCompleteness -Accumulator $streamMissingDone
    Assert-True (-not $missingDoneState.Complete -and $missingDoneState.Reason -eq 'MissingDoneSentinel') 'A stream reaching EOF without the [DONE] sentinel is explicitly incomplete even when it has a stop finish reason.'
    $streamMissingFinish=New-Qwen36InteractiveStreamAccumulator
    $streamMissingFinish.DoneReceived=$true
    $missingFinishState=Get-Qwen36InteractiveStreamCompleteness -Accumulator $streamMissingFinish
    Assert-True (-not $missingFinishState.Complete -and $missingFinishState.Reason -eq 'UnexpectedFinishReason') 'A stream with [DONE] but no terminal finish reason is explicitly incomplete.'
    $streamLength=New-Qwen36InteractiveStreamAccumulator
    $streamLength.DoneReceived=$true
    $streamLength.FinishReason='length'
    $lengthState=Get-Qwen36InteractiveStreamCompleteness -Accumulator $streamLength
    Assert-True (-not $lengthState.Complete -and $lengthState.Reason -eq 'CompletionLimitReached') 'A stream ending at the completion limit is not accepted as a complete assistant response.'
    $streamComplete=New-Qwen36InteractiveStreamAccumulator
    $streamComplete.DoneReceived=$true
    $streamComplete.FinishReason='stop'
    Assert-True ((Get-Qwen36InteractiveStreamCompleteness -Accumulator $streamComplete).Complete) 'Only a stop finish reason followed by [DONE] satisfies streamed completion.'
    $validChunk=ConvertTo-Json -InputObject ([ordered]@{choices=@([ordered]@{index=0;delta=[ordered]@{content='SSE accepted'};finish_reason='stop'})}) -Depth 12 -Compress
    $validSse='data: '+$validChunk+[Environment]::NewLine+[Environment]::NewLine+'data: [DONE]'+[Environment]::NewLine+[Environment]::NewLine
    $validSseReader=[System.IO.StringReader]::new($validSse)
    $validSseResponse=Read-Qwen36InteractiveStreamingResponse -Reader $validSseReader -ContentType 'text/event-stream; charset=utf-8'
    $validSseBody=ConvertFrom-Json -InputObject $validSseResponse.Body
    Assert-True ($validSseResponse.Streamed -and $validSseResponse.StreamComplete -and $validSseResponse.StreamDoneReceived -and $validSseBody.choices[0].finish_reason -eq 'stop') 'Production SSE reader accepts a correctly framed stop-plus-DONE response.'
    $rawJsonReader=[System.IO.StringReader]::new('{"choices":[{"message":{"role":"assistant","content":"raw JSON"},"finish_reason":"stop"}]}')
    $rawJsonResponse=Read-Qwen36InteractiveStreamingResponse -Reader $rawJsonReader -ContentType 'application/json'
    Assert-True (-not $rawJsonResponse.Streamed -and -not $rawJsonResponse.StreamComplete -and $rawJsonResponse.StreamCompletenessReason -eq 'UnexpectedNonSseResponse') 'Production SSE reader rejects an unexpected 2xx JSON response body.'
    $missingDoneReader=[System.IO.StringReader]::new('data: '+$validChunk+[Environment]::NewLine+[Environment]::NewLine)
    $missingDoneResponse=Read-Qwen36InteractiveStreamingResponse -Reader $missingDoneReader -ContentType 'text/event-stream'
    Assert-True ($missingDoneResponse.Streamed -and -not $missingDoneResponse.StreamComplete -and -not $missingDoneResponse.StreamDoneReceived -and $missingDoneResponse.StreamCompletenessReason -eq 'MissingDoneSentinel') 'Production SSE reader rejects EOF after finish_reason=stop when [DONE] is absent.'
    $malformedSseReader=[System.IO.StringReader]::new('data: {not-json}'+[Environment]::NewLine+[Environment]::NewLine)
    $malformedSseResponse=Read-Qwen36InteractiveStreamingResponse -Reader $malformedSseReader -ContentType 'text/event-stream'
    Assert-True (-not $malformedSseResponse.StreamComplete -and $malformedSseResponse.StreamCompletenessReason -eq 'MalformedDataFrame') 'Production SSE reader rejects malformed JSON event frames.'
    $truncatedSseReader=[System.IO.StringReader]::new('data: '+$validChunk)
    $truncatedSseResponse=Read-Qwen36InteractiveStreamingResponse -Reader $truncatedSseReader -ContentType 'text/event-stream'
    Assert-True (-not $truncatedSseResponse.StreamComplete -and $truncatedSseResponse.StreamCompletenessReason -eq 'TruncatedSseFrame') 'Production SSE reader rejects an unterminated final SSE event.'
    $truncatedDoneReader=[System.IO.StringReader]::new('data: '+$validChunk+[Environment]::NewLine+[Environment]::NewLine+'data: [DONE]'+[Environment]::NewLine)
    $truncatedDoneResponse=Read-Qwen36InteractiveStreamingResponse -Reader $truncatedDoneReader -ContentType 'text/event-stream'
    Assert-True (-not $truncatedDoneResponse.StreamComplete -and -not $truncatedDoneResponse.StreamDoneReceived -and $truncatedDoneResponse.StreamCompletenessReason -eq 'TruncatedDoneSentinel') 'Production SSE reader rejects EOF before the [DONE] event delimiter.'
    $lengthChunk=ConvertTo-Json -InputObject ([ordered]@{choices=@([ordered]@{index=0;delta=[ordered]@{};finish_reason='length'})}) -Depth 12 -Compress
    $lengthSseReader=[System.IO.StringReader]::new('data: '+$lengthChunk+[Environment]::NewLine+[Environment]::NewLine+'data: [DONE]'+[Environment]::NewLine+[Environment]::NewLine)
    $lengthSseResponse=Read-Qwen36InteractiveStreamingResponse -Reader $lengthSseReader -ContentType 'text/event-stream'
    Assert-True (-not $lengthSseResponse.StreamComplete -and $lengthSseResponse.StreamDoneReceived -and $lengthSseResponse.StreamCompletenessReason -eq 'CompletionLimitReached') 'Production SSE reader rejects [DONE] when the terminal finish reason is length.'

    foreach($finishConflictCase in @(
        [pscustomobject]@{Name='length then stop';First='length';Second='stop'},
        [pscustomobject]@{Name='stop then length';First='stop';Second='length'}
    )){
        $firstFinishChunk=ConvertTo-Json -InputObject ([ordered]@{choices=@([ordered]@{index=0;delta=[ordered]@{content='first'};finish_reason=$finishConflictCase.First})}) -Depth 12 -Compress
        $secondFinishChunk=ConvertTo-Json -InputObject ([ordered]@{choices=@([ordered]@{index=0;delta=[ordered]@{content='second'};finish_reason=$finishConflictCase.Second})}) -Depth 12 -Compress
        $conflictingFinishSse='data: '+$firstFinishChunk+[Environment]::NewLine+[Environment]::NewLine+'data: '+$secondFinishChunk+[Environment]::NewLine+[Environment]::NewLine+'data: [DONE]'+[Environment]::NewLine+[Environment]::NewLine
        $conflictingFinishReader=[System.IO.StringReader]::new($conflictingFinishSse)
        $conflictingFinishResponse=Read-Qwen36InteractiveStreamingResponse -Reader $conflictingFinishReader -ContentType 'text/event-stream'
        $conflictingFinishBody=ConvertFrom-Json -InputObject $conflictingFinishResponse.Body
        Assert-True ($conflictingFinishResponse.Streamed -and -not $conflictingFinishResponse.StreamComplete -and $conflictingFinishResponse.StreamDoneReceived -and $conflictingFinishResponse.StreamCompletenessReason -eq 'ConflictingFinishReasons' -and $conflictingFinishBody.choices[0].finish_reason -ceq $finishConflictCase.First) ('Production SSE reader preserves the first finish reason and rejects conflicting '+$finishConflictCase.Name+' metadata.')
    }

    $prefill=Get-Qwen36InteractivePrefillProgress -Slots @([pscustomobject]@{n_prompt_tokens=800;n_prompt_tokens_processed=200})
    Assert-True ($prefill.PromptTokens -eq 800 -and $prefill.PromptTokensProcessed -eq 200 -and $prefill.PrefillPercent -eq 25) 'RustingStrata slot telemetry reports its measured 25 percent prompt-prefill progress.'
    $noPrefill=Get-Qwen36InteractivePrefillProgress -Slots @([pscustomobject]@{state='idle'})
    Assert-True ($null -eq $noPrefill) 'Unavailable prefill counters produce no fabricated percentage.'
    $progressWithoutPrefill=Get-Qwen36InteractiveProgressPresentation -ProgressState ([pscustomobject]@{Stage='Preparing request';ElapsedSeconds=0;GeneratedCharacters=0}) -ElapsedSeconds 12.5
    $progressWithoutPrefillText=[string]$progressWithoutPrefill.Status
    Assert-True (-not [bool]$progressWithoutPrefill.HasPercent -and $progressWithoutPrefillText.Contains('Preparing request') -and $progressWithoutPrefillText.Contains('elapsed')) ('Progress presentation safely handles objects with no Prefill property, suppresses percentages and retains elapsed time. Actual status: '+$progressWithoutPrefillText)
    $progressWithPrefill=Get-Qwen36InteractiveProgressPresentation -ProgressState ([pscustomobject]@{Stage='Prefill';ElapsedSeconds=4;Prefill=$prefill;GeneratedCharacters=0}) -ElapsedSeconds 4
    Assert-True ($progressWithPrefill.HasPercent -and $progressWithPrefill.PercentComplete -eq 25 -and $progressWithPrefill.Status -like '*200/800*') 'Progress presentation exposes only the validated live prefill percentage.'
    $budget128=Get-Qwen36InteractiveContextBudget -InputTokens 6000 -ContextTokens 131072 -MaxTokens 32768 -MinimumVisibleTokens 8192 -RequestedThinkingBudgetTokens 16384
    Assert-True ($budget128.Fits -and $budget128.EffectiveOutputTokens -eq 32768 -and $budget128.ThinkingBudgetTokens -eq 16384 -and $budget128.VisibleResponseAllowanceTokens -eq 16384) '128K Qwen context retains the 32K completion ceiling, a 16K thinking cap and at least 8K visible output.'
    $budget16=Get-Qwen36InteractiveContextBudget -InputTokens 2048 -ContextTokens 16384 -MaxTokens 32768 -MinimumVisibleTokens 8192 -RequestedThinkingBudgetTokens 16384
    Assert-True ($budget16.Fits -and $budget16.EffectiveOutputTokens -eq 13760 -and $budget16.ThinkingBudgetTokens -eq 5568 -and $budget16.VisibleResponseAllowanceTokens -eq 8192) '16K context clamps completion and thinking budgets while preserving the full 8K visible-response floor.'
    $budgetTooSmall=Get-Qwen36InteractiveContextBudget -InputTokens 2048 -ContextTokens 8192 -MaxTokens 32768 -MinimumVisibleTokens 8192 -RequestedThinkingBudgetTokens 16384
    Assert-True (-not $budgetTooSmall.Fits -and $budgetTooSmall.EffectiveOutputTokens -eq 0) 'A context that cannot preserve the minimum visible response is rejected before dispatch.'

    # Context profile catalogue, dynamic token budgets and the synthetic live /props gate.
    $profiles=@(Get-Qwen36ContextProfiles)
    Assert-True ($profiles.Count -eq 6) 'Six authorized Qwen3.6 startup context profiles are available, including the 128K qualification target.'
    Assert-True (@($profiles|Where-Object {$_.ContextTokens -eq 4096 -and -not $_.Experimental -and $_.Status -eq 'KnownTargetDemonstratedFallback'}).Count -eq 1) 'Only 4K is the known target-demonstrated fallback.'
    Assert-True (@($profiles|Where-Object {$_.ContextTokens -eq 16384 -and $_.Status -eq 'ProvisionalRpgProfile'}).Count -eq 1) '16K is the provisional RPG profile, not target-qualified.'
    Assert-True (@($profiles|Where-Object {$_.ContextTokens -eq 131072 -and $_.Status -eq 'TargetQualificationRequired' -and $_.Experimental}).Count -eq 1) '128K is present as the intended complex-RPG target but remains unqualified on the target machine.'
    foreach($profile in $profiles){
        $exactInput=[int]$profile.ContextTokens-768-384-192
        $exactBudget=Get-Qwen36InteractiveContextBudget -InputTokens $exactInput -ContextTokens ([int]$profile.ContextTokens) -MaxTokens 768 -MinimumVisibleTokens 384 -RequestedThinkingBudgetTokens 384
        $overBudget=Get-Qwen36InteractiveContextBudget -InputTokens ($exactInput+1) -ContextTokens ([int]$profile.ContextTokens) -MaxTokens 768 -MinimumVisibleTokens 384 -RequestedThinkingBudgetTokens 384
        Assert-True ($exactBudget.Fits -and $exactBudget.RequiredTokens -eq $profile.ContextTokens -and $exactBudget.RemainingTokens -eq 0) ('Exact token boundary accepted for '+$profile.Id+'.')
        Assert-True ($overBudget.Fits -and $overBudget.EffectiveOutputTokens -eq 767 -and $overBudget.RequiredTokens -eq $profile.ContextTokens) ('One token beyond requested output is clamped within '+$profile.Id+'.')
    }
    Assert-Throws { Get-Qwen36ContextProfile -ContextTokens 12288 } 'Unsupported context sizes are rejected rather than rounded.'
    Assert-True ((Get-Qwen36ContextProfile -ContextTokens 131072).Id -eq 'CTX131072') 'The exact 128K context profile resolves without rounding.'
    $profileStatePath=Join-Path $root 'synthetic-8192-runtime.json'
    $profileState=[pscustomobject]@{SchemaVersion=1;Status='Running';RuntimeId='RustingStrata-1.8.9-Vulkan';ApiModelId='Qwen3.6-35B-A3B-UD-Q2_K_XL';ApiBaseUri='http://127.0.0.1:8081';ContextTokens=8192;ContextProfileId='CTX8192';ApiContextTokens=8192;SmokeStatus='Passed';SmokeEvidenceReused=$true;SmokeEvidenceRunId='20261225_064253_897_debbbe0a'}
    Write-Qwen36AtomicJson -Path $profileStatePath -Value $profileState
    $script:syntheticPropsContext=8192
    $profileApiInvoker={
        param($Uri,$Method,$TimeoutSec)
        if($Uri -like '*/health'){return [pscustomobject]@{status='ok'}}
        if($Uri -like '*/v1/models'){return [pscustomobject]@{data=@([pscustomobject]@{id='Qwen3.6-35B-A3B-UD-Q2_K_XL'})}}
        if($Uri -like '*/props'){return [pscustomobject]@{default_generation_settings=[pscustomobject]@{n_ctx=$script:syntheticPropsContext};total_slots=1}}
        throw ('Unexpected synthetic API URI: '+$Uri)
    }
    $profileOwnerValidator={param($State) return [pscustomobject]@{Exists=$true;Owned=$true;Reason='Synthetic owner identity accepted.'}}
    $profileRuntime=Assert-Qwen36InteractiveRuntime -StatePath $profileStatePath -ApiInvoker $profileApiInvoker -OwnershipValidator $profileOwnerValidator -AcceptedSmokeRunId '20261225_064253_897_debbbe0a'
    Assert-True ($profileRuntime.ContextTokens -eq 8192 -and $profileRuntime.ContextProfileId -eq 'CTX8192') 'Saved 8K runtime state and live API /props are accepted when they match exactly.'
    $script:syntheticPropsContext=16384
    Assert-Throws { Assert-Qwen36InteractiveRuntime -StatePath $profileStatePath -ApiInvoker $profileApiInvoker -OwnershipValidator $profileOwnerValidator } 'A live API /props context mismatch is rejected before any completion dispatch.'
    $script:syntheticPropsContext=8192

    $profileConversation=New-Qwen36Conversation -BasePath $root -ContextTokens 16384
    $reopenedProfileConversation=Get-Qwen36Conversation -ConversationId $profileConversation.Metadata.ConversationId -BasePath $root
    Assert-True ($reopenedProfileConversation.Metadata.ContextTokens -eq 16384 -and $reopenedProfileConversation.Metadata.ContextProfileId -eq 'CTX16384') 'Saved conversation reopens with the exact selected context profile.'
    $mismatchValidator={param($StatePath) return [pscustomobject]@{ApiBaseUri='http://127.0.0.1:8081';ApiModelId='Qwen3.6-35B-A3B-UD-Q2_K_XL';ContextTokens=8192;ContextProfileId='CTX8192';Slots=1}}
    $script:mismatchCountCalls=0;$script:mismatchCompletionCalls=0
    $mismatchCount={param($ApiBaseUri,$CountRequest)$script:mismatchCountCalls++;return 100}
    $mismatchCompletion={param($Uri,$RequestJson,$OnBytesCommitted)$script:mismatchCompletionCalls++;throw 'A mismatched saved context must not dispatch.'}
    Assert-Throws { Send-Qwen36ConversationTurn -ConversationId $profileConversation.Metadata.ConversationId -UserText 'Must not dispatch with a mismatched context.' -StatePath 'synthetic-runtime-state.json' -ApiBaseUri 'http://127.0.0.1:8081' -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -BasePath $root -RuntimeValidator $mismatchValidator -CountTokenProvider $mismatchCount -CompletionTransport $mismatchCompletion } 'Saved conversation context mismatch blocks the send path.'
    Assert-True ($script:mismatchCountCalls -eq 0 -and $script:mismatchCompletionCalls -eq 0) 'Context mismatch blocks count and generation dispatch before any runtime request.'

    # Exercise the complete production Send-Qwen36ConversationTurn path with synthetic transports.
    $script:syntheticRuntimeChecks=0
    $script:syntheticProgressStages=New-Object System.Collections.ArrayList
    $progressRecorder={param($ProgressState)[void]$script:syntheticProgressStages.Add([string]$ProgressState.Stage)}
    $script:syntheticCountCalls=New-Object System.Collections.ArrayList
    $script:syntheticCompletionCalls=New-Object System.Collections.ArrayList
    $runtimeValidator={
        param($StatePath)
        $script:syntheticRuntimeChecks++
        return [pscustomobject]@{
            ApiBaseUri='http://127.0.0.1:8081'
            ApiModelId='Qwen3.6-35B-A3B-UD-Q2_K_XL'
            ContextTokens=4096
            Slots=1
        }
    }
    $countProvider={
        param($ApiBaseUri,$CountRequest)
        if($ApiBaseUri -cne 'http://127.0.0.1:8081'){throw 'Synthetic count provider received an unexpected API base URI.'}
        [void]$script:syntheticCountCalls.Add($CountRequest)
        return 128
    }
    $successTransport={
        param($Uri,$RequestJson,$OnBytesCommitted)
        if($Uri -cne 'http://127.0.0.1:8081/v1/chat/completions'){throw ('Unexpected synthetic completion URI: '+$Uri)}
        $parsed=ConvertFrom-Json -InputObject $RequestJson -ErrorAction Stop
        [void]$script:syntheticCompletionCalls.Add($parsed)
        $requestBytes=(New-Object System.Text.UTF8Encoding($false)).GetBytes($RequestJson)
        & $OnBytesCommitted -ByteCount $requestBytes.Length
        $answer='Synthetic answer '+$script:syntheticCompletionCalls.Count
        $payload=[ordered]@{
            choices=@([ordered]@{message=[ordered]@{role='assistant';content=$answer};finish_reason='stop'})
            usage=[ordered]@{prompt_tokens=128}
        }
        $body=ConvertTo-Json -InputObject $payload -Depth 12 -Compress
        return [pscustomobject]@{HttpStatus=200;Body=$body;Sha256=(Get-Qwen36Sha256Text -Text $body);Headers=@{};Streamed=$true;StreamComplete=$true;StreamCompletenessReason='Complete';StreamDoneReceived=$true}
    }
    $sendConversation=New-Qwen36Conversation -BasePath $root -SystemPrompt 'Synthetic end-to-end system prompt.'
    $sendOne=Send-Qwen36ConversationTurn -ConversationId $sendConversation.Metadata.ConversationId -UserText 'First end-to-end user turn.' -StatePath 'synthetic-runtime-state.json' -ApiBaseUri 'http://127.0.0.1:8081' -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -BasePath $root -RuntimeValidator $runtimeValidator -CountTokenProvider $countProvider -CompletionTransport $successTransport -ProgressCallback $progressRecorder
    $sendTwo=Send-Qwen36ConversationTurn -ConversationId $sendConversation.Metadata.ConversationId -UserText 'Second end-to-end user turn.' -StatePath 'synthetic-runtime-state.json' -ApiBaseUri 'http://127.0.0.1:8081' -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -BasePath $root -RuntimeValidator $runtimeValidator -CountTokenProvider $countProvider -CompletionTransport $successTransport -ProgressCallback $progressRecorder
    Assert-True ($sendOne.Text -eq 'Synthetic answer 1' -and $sendTwo.Text -eq 'Synthetic answer 2') 'Actual send orchestration returns both synthetic assistant responses.'
    Assert-True ($script:syntheticRuntimeChecks -eq 4) 'Runtime identity is revalidated before preflight and again before each generation dispatch.'
    Assert-True ($script:syntheticCountCalls.Count -eq 4 -and $script:syntheticCompletionCalls.Count -eq 2) 'Two user turns each perform an initial and effective-budget count plus one completion dispatch.'
    Assert-True (@($script:syntheticProgressStages|Where-Object{$_ -eq 'Preparing request'}).Count -eq 2 -and @($script:syntheticProgressStages|Where-Object{$_ -eq 'Prompt counted'}).Count -eq 2 -and @($script:syntheticProgressStages|Where-Object{$_ -eq 'Prompt prefill / waiting for first token'}).Count -eq 2 -and @($script:syntheticProgressStages|Where-Object{$_ -eq 'Validating response'}).Count -eq 2) 'Injected turns report preparation, token counting, prefill/waiting and validation progress stages.'
    $secondCountMessages=@($script:syntheticCountCalls[3].Body.messages)
    $secondCompletionMessages=@($script:syntheticCompletionCalls[1].messages)
    Assert-True ($secondCountMessages.Count -eq 3 -and $secondCompletionMessages.Count -eq 4) 'Second complete send carries the entire first turn plus the second user turn.'
    Assert-True ([int]$script:syntheticCountCalls[3].Body.max_tokens -eq [int]$script:syntheticCompletionCalls[1].max_tokens -and [int]$script:syntheticCountCalls[3].Body.thinking.budget_tokens -eq [int]$script:syntheticCompletionCalls[1].thinking_budget) 'Effective count and completion requests carry identical output and thinking budgets.'
    Assert-True ($secondCountMessages[0].content -eq 'First end-to-end user turn.' -and $secondCountMessages[1].content -eq 'Synthetic answer 1' -and $secondCountMessages[2].content -eq 'Second end-to-end user turn.') 'Second count-token payload contains the exact ordered conversation history.'
    Assert-True ($secondCompletionMessages[0].role -eq 'system' -and $secondCompletionMessages[1].content -eq 'First end-to-end user turn.' -and $secondCompletionMessages[3].content -eq 'Second end-to-end user turn.') 'Second completion payload carries matching system and full ordered history.'
    $sendHistory=@(Get-Qwen36ConversationHistory -ConversationId $sendConversation.Metadata.ConversationId -BasePath $root)
    Assert-True ($sendHistory.Count -eq 4 -and $sendHistory[3].content -eq 'Synthetic answer 2') 'Both actual sends are durably saved and reopen as complete history.'
    $sendConversationEvents=@(Get-Qwen36Conversation -ConversationId $sendConversation.Metadata.ConversationId -BasePath $root).Events
    $successfulResponseEvent=@($sendConversationEvents|Where-Object{$_.EventType -eq 'RequestResponseReceived'})[-1]
    Assert-True ([int]$successfulResponseEvent.Data.Budget.InputTokens -eq 128 -and [int]$successfulResponseEvent.Data.Budget.RequestedOutputTokens -eq [int]$script:Qwen36InteractiveMaxTokens -and [int]$successfulResponseEvent.Data.Budget.EffectiveOutputTokens -eq [int]$script:Qwen36InteractiveMaxTokens -and [int]$successfulResponseEvent.Data.Budget.TemplateReserveTokens -eq 384 -and [int]$successfulResponseEvent.Data.Budget.SafetyMarginTokens -eq 192) 'Successful response record persists the complete input/output/thinking/reserve/context budget telemetry.'
    $sendRequestIds=@($sendConversationEvents|Where-Object {$_.EventType -eq 'RequestPrepared'}|ForEach-Object {[string]$_.Data.RequestId})
    $sendLeaseEvents=@((Read-Qwen36EventLog -Path (Get-Qwen36LeasePaths -BasePath $root).EventsPath)|Where-Object {$sendRequestIds -contains [string]$_.Data.RequestId})
    Assert-True (@($sendLeaseEvents|Where-Object {$_.EventType -eq 'InteractiveDispatchStarted'}).Count -eq 2) 'Exactly one generation dispatch is recorded for each successful send.'
    Assert-True (@($sendLeaseEvents|Where-Object {$_.EventType -eq 'InteractiveRequestBytesCommitted'}).Count -eq 2 -and @($sendLeaseEvents|Where-Object {$_.EventType -eq 'InteractiveCompleted'}).Count -eq 2) 'Both successful sends commit request bytes and finish with durable terminal lease events.'


    # Exercise altered registry settings through actual Send validation and dispatch.
    $registrySendConversation=New-Qwen36Conversation -BasePath $root -SystemPrompt 'Modified registry end-to-end test.'
    $script:registryDispatchedBody=$null
    $registryCountState=[pscustomobject]@{Count=0;Requests=(New-Object System.Collections.ArrayList)}
    $baselineRegistryObject=Get-Content -LiteralPath $registryPath -Raw -Encoding UTF8|ConvertFrom-Json
    $changingRegistryCount={
        param($ApiBaseUri,$CountRequest)
        $registryCountState.Count=[int]$registryCountState.Count+1
        [void]$registryCountState.Requests.Add($CountRequest)
        if($registryCountState.Count -eq 1){
            [System.IO.File]::WriteAllText($modifiedRegistryPath,(ConvertTo-Json -InputObject $baselineRegistryObject -Depth 30),(New-Object System.Text.UTF8Encoding($false)))
        }
        return 128
    }.GetNewClosure()
    $registrySendTransport={
        param($Uri,$RequestJson,$OnBytesCommitted)
        $requestBytes=(New-Object System.Text.UTF8Encoding($false)).GetBytes($RequestJson)
        & $OnBytesCommitted -ByteCount $requestBytes.Length
        $script:registryDispatchedBody=ConvertFrom-Json -InputObject $RequestJson -ErrorAction Stop
        $body=ConvertTo-Json -InputObject ([ordered]@{choices=@([ordered]@{message=[ordered]@{role='assistant';content='Modified registry accepted.'};finish_reason='stop'});usage=[ordered]@{prompt_tokens=128}}) -Depth 12 -Compress
        return [pscustomobject]@{HttpStatus=200;Body=$body;Sha256=(Get-Qwen36Sha256Text -Text $body);Headers=@{};Streamed=$true;StreamComplete=$true;StreamCompletenessReason='Complete';StreamDoneReceived=$true}
    }
    $registrySendResult=Send-Qwen36ConversationTurn -ConversationId $registrySendConversation.Metadata.ConversationId -UserText 'Use the altered registry profile.' -StatePath 'synthetic-runtime-state.json' -ApiBaseUri 'http://127.0.0.1:8081' -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -BasePath $root -RuntimeValidator $runtimeValidator -CountTokenProvider $changingRegistryCount -CompletionTransport $registrySendTransport -RegistryPath $modifiedRegistryPath
    Assert-True ($registrySendResult.Text -eq 'Modified registry accepted.' -and [double]$script:registryDispatchedBody.temperature -eq 0.73 -and [double]$script:registryDispatchedBody.top_p -eq 0.87 -and [int]$script:registryDispatchedBody.top_k -eq 37 -and [double]$script:registryDispatchedBody.min_p -eq 0.03 -and [double]$script:registryDispatchedBody.presence_penalty -eq 0.4 -and [double]$script:registryDispatchedBody.repeat_penalty -eq 1.07) 'The six altered registry sampler values reach the dispatched completion body unchanged.'
    Assert-True ($registryCountState.Count -eq 2) 'The registry snapshot survives both count passes without rereading a changed registry file.'
    Assert-True ($registryCountState.Requests.Count -eq 2 -and $null -eq (Get-Qwen36InteractiveProperty -Object $registryCountState.Requests[0].Body -Name 'temperature' -Default $null) -and $null -eq (Get-Qwen36InteractiveProperty -Object $registryCountState.Requests[0].Body -Name 'min_p' -Default $null)) 'Sampler profile fields remain off the token-count route.'

    # A body/profile mismatch is durably rejected before token count and generation dispatch.
    $badProfileConversation=New-Qwen36Conversation -BasePath $root -SystemPrompt 'Profile mismatch must fail before token count.'
    $script:badProfileCountCalls=0
    $script:badProfileDispatchCalls=0
    $badProfileCount={param($ApiBaseUri,$CountRequest)$script:badProfileCountCalls++;return 128}
    $badProfileTransport={param($Uri,$RequestJson,$OnBytesCommitted)$script:badProfileDispatchCalls++;throw 'Mismatched profile request must never dispatch.'}
    $tamperingBuilder={
        param($ApiModelId,$SystemPrompt,$History,$UserText,$MaxTokens,$ThinkingBudgetTokens,$SemanticProfileSnapshot)
        $candidate=New-Qwen36CompletionRequest -ApiModelId $ApiModelId -SystemPrompt $SystemPrompt -History $History -UserText $UserText -MaxTokens $MaxTokens -ThinkingBudgetTokens $ThinkingBudgetTokens -SemanticProfileSnapshot $SemanticProfileSnapshot
        $candidate.Body.min_p=[double]$candidate.Body.min_p+0.01
        return $candidate
    }
    Assert-Throws {
        Send-Qwen36ConversationTurn -ConversationId $badProfileConversation.Metadata.ConversationId -UserText 'Tampered sampler must be rejected.' -StatePath 'synthetic-runtime-state.json' -ApiBaseUri 'http://127.0.0.1:8081' -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -BasePath $root -RuntimeValidator $runtimeValidator -CountTokenProvider $badProfileCount -CompletionTransport $badProfileTransport -CompletionRequestBuilder $tamperingBuilder
    } 'Production Send rejects a completion body that diverges from its selected registry profile.'
    $badProfileEvents=@(Get-Qwen36Conversation -ConversationId $badProfileConversation.Metadata.ConversationId -BasePath $root).Events
    $badProfileMismatch=@($badProfileEvents|Where-Object{$_.EventType -eq 'RequestParityMismatch'})[-1]
    Assert-True ($script:badProfileCountCalls -eq 0 -and $script:badProfileDispatchCalls -eq 0 -and $badProfileMismatch.Data.Errors -contains 'MinPProfileMismatch') 'Profile mismatch is durable and rejected before token counting or dispatch.'
    Assert-True ((Get-Qwen36Conversation -ConversationId $badProfileConversation.Metadata.ConversationId -BasePath $root).Metadata.Status -eq 'ParityMismatch') 'Profile mismatch leaves the conversation paused in ParityMismatch.'

    # A numeric string in nested chat_template_kwargs.thinking_budget must fail even
    # when Body and RequestJson contain the exact same value and recursive parity passes.
    $thinkingBudgetSendState=[pscustomobject]@{CountCalls=0;DispatchCalls=0}
    $thinkingBudgetStringBuilder={
        param($ApiModelId,$SystemPrompt,$History,$UserText,$MaxTokens,$ThinkingBudgetTokens,$SemanticProfileSnapshot)
        $candidate=New-Qwen36CompletionRequest -ApiModelId $ApiModelId -SystemPrompt $SystemPrompt -History $History -UserText $UserText -MaxTokens $MaxTokens -ThinkingBudgetTokens $ThinkingBudgetTokens -SemanticProfileSnapshot $SemanticProfileSnapshot
        $candidate.Body.chat_template_kwargs.thinking_budget=[string]$candidate.Body.thinking_budget
        $candidate.RequestJson=ConvertTo-Qwen36CompactJson -Value $candidate.Body
        return $candidate
    }.GetNewClosure()
    $thinkingBudgetStringCount={
        param($ApiBaseUri,$CountRequest)
        $thinkingBudgetSendState.CountCalls=[int]$thinkingBudgetSendState.CountCalls+1
        return 128
    }.GetNewClosure()
    $thinkingBudgetStringTransport={
        param($Uri,$RequestJson,$OnBytesCommitted)
        $thinkingBudgetSendState.DispatchCalls=[int]$thinkingBudgetSendState.DispatchCalls+1
        throw 'A string-typed nested thinking_budget must never reach generation dispatch.'
    }.GetNewClosure()
    $thinkingBudgetStringConversation=New-Qwen36Conversation -BasePath $root -SystemPrompt 'Nested thinking_budget numeric-string test.'
    Assert-Throws {
        Send-Qwen36ConversationTurn -ConversationId $thinkingBudgetStringConversation.Metadata.ConversationId -UserText 'Reject numeric string in nested thinking budget.' -StatePath 'synthetic-runtime-state.json' -ApiBaseUri 'http://127.0.0.1:8081' -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -BasePath $root -RuntimeValidator $runtimeValidator -CountTokenProvider $thinkingBudgetStringCount -CompletionTransport $thinkingBudgetStringTransport -CompletionRequestBuilder $thinkingBudgetStringBuilder
    } 'Production Send rejects a numeric string in nested chat_template_kwargs.thinking_budget.'
    $thinkingBudgetStringEvents=@(Get-Qwen36Conversation -ConversationId $thinkingBudgetStringConversation.Metadata.ConversationId -BasePath $root).Events
    $thinkingBudgetStringMismatch=@($thinkingBudgetStringEvents|Where-Object{$_.EventType -eq 'RequestParityMismatch'})[-1]
    Assert-True ($null -ne $thinkingBudgetStringMismatch -and $thinkingBudgetStringMismatch.Data.Errors -contains 'CompletionThinkingBudgetMismatch') 'Nested thinking_budget string produces a durable, explicit parity failure.'
    Assert-True ($thinkingBudgetSendState.CountCalls -eq 0 -and $thinkingBudgetSendState.DispatchCalls -eq 0 -and (Get-Qwen36Conversation -ConversationId $thinkingBudgetStringConversation.Metadata.ConversationId -BasePath $root).Metadata.Status -eq 'ParityMismatch') 'Identical string Body/RequestJson nested thinking_budget fails before count and generation dispatch.'

    # preserve_thinking is a required JSON Boolean true, not a truthy PowerShell value.
    # Keep the serialized JSON identical to the mutated Body so this isolates REG-02's type gate.
    $preserveBuilderState=[pscustomobject]@{Value=$true;RemoveProperty=$false}
    $preserveSendState=[pscustomobject]@{CountCalls=0;DispatchCalls=0}
    $preserveThinkingBuilder={
        param($ApiModelId,$SystemPrompt,$History,$UserText,$MaxTokens,$ThinkingBudgetTokens,$SemanticProfileSnapshot)
        $candidate=New-Qwen36CompletionRequest -ApiModelId $ApiModelId -SystemPrompt $SystemPrompt -History $History -UserText $UserText -MaxTokens $MaxTokens -ThinkingBudgetTokens $ThinkingBudgetTokens -SemanticProfileSnapshot $SemanticProfileSnapshot
        if($preserveBuilderState.RemoveProperty){[void]$candidate.Body.chat_template_kwargs.Remove('preserve_thinking')}
        else{$candidate.Body.chat_template_kwargs.preserve_thinking=$preserveBuilderState.Value}
        $candidate.RequestJson=ConvertTo-Qwen36CompactJson -Value $candidate.Body
        return $candidate
    }.GetNewClosure()
    $preserveCountProvider={
        param($ApiBaseUri,$CountRequest)
        $preserveSendState.CountCalls=[int]$preserveSendState.CountCalls+1
        return 128
    }.GetNewClosure()
    $preserveCompletionTransport={
        param($Uri,$RequestJson,$OnBytesCommitted)
        $preserveSendState.DispatchCalls=[int]$preserveSendState.DispatchCalls+1
        throw 'Invalid preserve_thinking metadata must never reach generation dispatch.'
    }.GetNewClosure()
    $preserveThinkingCases=@(
        [pscustomobject]@{Name='Boolean false';Value=$false;RemoveProperty=$false},
        [pscustomobject]@{Name='string false';Value='false';RemoveProperty=$false},
        [pscustomobject]@{Name='string true';Value='true';RemoveProperty=$false},
        [pscustomobject]@{Name='arbitrary non-empty string';Value='preserved';RemoveProperty=$false},
        [pscustomobject]@{Name='integer one';Value=1;RemoveProperty=$false},
        [pscustomobject]@{Name='null';Value=$null;RemoveProperty=$false},
        [pscustomobject]@{Name='missing property';Value=$null;RemoveProperty=$true}
    )
    foreach($preserveThinkingCase in $preserveThinkingCases){
        $preserveBuilderState.Value=$preserveThinkingCase.Value
        $preserveBuilderState.RemoveProperty=[bool]$preserveThinkingCase.RemoveProperty
        $preserveConversation=New-Qwen36Conversation -BasePath $root -SystemPrompt ('Invalid preserve_thinking '+$preserveThinkingCase.Name)
        Assert-Throws {
            Send-Qwen36ConversationTurn -ConversationId $preserveConversation.Metadata.ConversationId -UserText 'Reject invalid preserve_thinking type.' -StatePath 'synthetic-runtime-state.json' -ApiBaseUri 'http://127.0.0.1:8081' -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -BasePath $root -RuntimeValidator $runtimeValidator -CountTokenProvider $preserveCountProvider -CompletionTransport $preserveCompletionTransport -CompletionRequestBuilder $preserveThinkingBuilder
        } ('Production Send rejects preserve_thinking case: '+$preserveThinkingCase.Name+'.')
        $preserveEvents=@(Get-Qwen36Conversation -ConversationId $preserveConversation.Metadata.ConversationId -BasePath $root).Events
        $preserveMismatch=@($preserveEvents|Where-Object{$_.EventType -eq 'RequestParityMismatch'})[-1]
        Assert-True ($null -ne $preserveMismatch -and $preserveMismatch.Data.Errors -contains 'CompletionPreserveThinkingNotEnabled') ('preserve_thinking '+$preserveThinkingCase.Name+' receives the dedicated strict Boolean validation error.')
        Assert-True ($preserveSendState.CountCalls -eq 0 -and $preserveSendState.DispatchCalls -eq 0 -and (Get-Qwen36Conversation -ConversationId $preserveConversation.Metadata.ConversationId -BasePath $root).Metadata.Status -eq 'ParityMismatch') ('preserve_thinking '+$preserveThinkingCase.Name+' is durably rejected before token counting and dispatch.')
    }

    # A missing or invalid registry field fails before the count provider or generation transport.
    $invalidProfileConversation=New-Qwen36Conversation -BasePath $root
    $script:invalidProfileCountCalls=0
    $script:invalidProfileDispatchCalls=0
    $invalidProfileCount={param($ApiBaseUri,$CountRequest)$script:invalidProfileCountCalls++;return 128}
    $invalidProfileTransport={param($Uri,$RequestJson,$OnBytesCommitted)$script:invalidProfileDispatchCalls++;throw 'Invalid registry must never dispatch.'}
    Assert-Throws {
        Send-Qwen36ConversationTurn -ConversationId $invalidProfileConversation.Metadata.ConversationId -UserText 'Invalid registry profile must be blocked.' -StatePath 'synthetic-runtime-state.json' -ApiBaseUri 'http://127.0.0.1:8081' -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -BasePath $root -RuntimeValidator $runtimeValidator -CountTokenProvider $invalidProfileCount -CompletionTransport $invalidProfileTransport -RegistryPath $invalidRegistryPath
    } 'Production Send rejects invalid registry profile settings before token counting.'
    $invalidProfileEvents=@(Get-Qwen36Conversation -ConversationId $invalidProfileConversation.Metadata.ConversationId -BasePath $root).Events
    $invalidProfileFailure=@($invalidProfileEvents|Where-Object{$_.EventType -eq 'RequestPreflightFailed'})[-1]
    Assert-True ($script:invalidProfileCountCalls -eq 0 -and $script:invalidProfileDispatchCalls -eq 0 -and $invalidProfileFailure.Data.FailureCode -eq 'SemanticProfileInvalid' -and -not [bool]$invalidProfileFailure.Data.GenerationDispatched) 'Invalid registry failure is explicit, durable and pre-dispatch.'

    # Empty visible output ending at the completion ceiling must retain usage diagnostics and never retry.
    $emptyConversation=New-Qwen36Conversation -BasePath $root -SystemPrompt 'Synthetic empty-visible response test.'
    $script:emptyCompletionCalls=0
    $emptyCount={param($ApiBaseUri,$CountRequest) return 128}
    $emptyTransport={
        param($Uri,$RequestJson,$OnBytesCommitted)
        $script:emptyCompletionCalls++
        $requestBytes=(New-Object System.Text.UTF8Encoding($false)).GetBytes($RequestJson)
        & $OnBytesCommitted -ByteCount $requestBytes.Length
        $payload=[ordered]@{
            choices=@([ordered]@{message=[ordered]@{role='assistant';content='';reasoning_content='synthetic hidden reasoning text'};finish_reason='length'})
            usage=[ordered]@{prompt_tokens=128;completion_tokens=768;completion_tokens_details=[ordered]@{reasoning_tokens=700}}
        }
        $body=ConvertTo-Json -InputObject $payload -Depth 12 -Compress
        return [pscustomobject]@{HttpStatus=200;Body=$body;Sha256=(Get-Qwen36Sha256Text -Text $body);Headers=@{};Streamed=$true;StreamComplete=$false;StreamCompletenessReason='CompletionLimitReached';StreamDoneReceived=$true}
    }
    Assert-Throws {
        Send-Qwen36ConversationTurn -ConversationId $emptyConversation.Metadata.ConversationId -UserText 'Generate a complete response.' -StatePath 'synthetic-runtime-state.json' -ApiBaseUri 'http://127.0.0.1:8081' -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -BasePath $root -RuntimeValidator $runtimeValidator -CountTokenProvider $emptyCount -CompletionTransport $emptyTransport -MinimumVisibleTokens 128
    } 'Empty visible response ending at length is rejected as an incomplete result.'
    $emptyEvents=@(Get-Qwen36Conversation -ConversationId $emptyConversation.Metadata.ConversationId -BasePath $root).Events
    $emptyFailure=@($emptyEvents|Where-Object{$_.EventType -eq 'RequestTerminalFailure'})[-1]
    Assert-True ($script:emptyCompletionCalls -eq 1 -and $emptyFailure.Data.FinishReason -eq 'length' -and [int]$emptyFailure.Data.CompletionTokens -eq 768 -and [bool]$emptyFailure.Data.VisibleContentEmpty) 'Empty visible failure records finish_reason=length, completion_tokens=768 and visible-content-empty status after exactly one generation.'
    Assert-True ([int]$emptyFailure.Data.ReasoningContentCharacters -eq 'synthetic hidden reasoning text'.Length -and [int]$emptyFailure.Data.ReasoningContentTokens -eq 700 -and [int]$emptyFailure.Data.RequestMaxTokens -eq 768 -and [int]$emptyFailure.Data.ThinkingBudgetTokens -eq 640 -and [int]$emptyFailure.Data.HttpStatus -eq 200) 'Empty visible failure records reasoning metadata, request/thinking budgets and HTTP status without persisting reasoning text.'
    Assert-True ([int]$emptyFailure.Data.Budget.InputTokens -eq 128 -and [int]$emptyFailure.Data.Budget.RequestedOutputTokens -eq 768 -and [int]$emptyFailure.Data.Budget.EffectiveOutputTokens -eq 768 -and [int]$emptyFailure.Data.Budget.TemplateReserveTokens -eq 384 -and [int]$emptyFailure.Data.Budget.SafetyMarginTokens -eq 192 -and [int]$emptyFailure.Data.Budget.ContextTokens -eq 4096) 'Terminal failure record repeats input, requested/effective completion, thinking, template/safety reserves and context in its structured budget telemetry.'
    Assert-True ($null -eq $emptyFailure.Data.PSObject.Properties['ReasoningText'] -and $null -eq $emptyFailure.Data.PSObject.Properties['ResponseBody']) 'Ordinary failure telemetry does not store private reasoning or the full response body.'

    # Incomplete SSE output must be discarded before it can enter chat history.
    $incompleteConversation=New-Qwen36Conversation -BasePath $root -SystemPrompt 'Synthetic incomplete stream test.'
    $script:incompleteCompletionCalls=0
    $incompleteTransport={
        param($Uri,$RequestJson,$OnBytesCommitted)
        $script:incompleteCompletionCalls++
        $requestBytes=(New-Object System.Text.UTF8Encoding($false)).GetBytes($RequestJson)
        & $OnBytesCommitted -ByteCount $requestBytes.Length
        $payload=[ordered]@{
            choices=@([ordered]@{message=[ordered]@{role='assistant';content='This is only a partial answer.'};finish_reason='stop'})
            usage=[ordered]@{prompt_tokens=128;completion_tokens=20}
        }
        $body=ConvertTo-Json -InputObject $payload -Depth 12 -Compress
        return [pscustomobject]@{HttpStatus=200;Body=$body;Sha256=(Get-Qwen36Sha256Text -Text $body);Headers=@{};Streamed=$true;StreamComplete=$false;StreamCompletenessReason='MissingDoneSentinel';StreamDoneReceived=$false}
    }
    Assert-Throws {
        Send-Qwen36ConversationTurn -ConversationId $incompleteConversation.Metadata.ConversationId -UserText 'Return a complete reply.' -StatePath 'synthetic-runtime-state.json' -ApiBaseUri 'http://127.0.0.1:8081' -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -BasePath $root -RuntimeValidator $runtimeValidator -CountTokenProvider $emptyCount -CompletionTransport $incompleteTransport -MinimumVisibleTokens 128
    } 'An incomplete SSE response is rejected before assistant text can be committed.'
    $incompleteConversationAfter=Get-Qwen36Conversation -ConversationId $incompleteConversation.Metadata.ConversationId -BasePath $root
    $incompleteFailure=@($incompleteConversationAfter.Events|Where-Object{$_.EventType -eq 'RequestTerminalFailure'})[-1]
    $incompleteHistory=@(Get-Qwen36ConversationHistory -ConversationId $incompleteConversation.Metadata.ConversationId -BasePath $root)
    Assert-True ($script:incompleteCompletionCalls -eq 1 -and $incompleteFailure.Data.StreamCompletenessReason -eq 'MissingDoneSentinel' -and [bool]$incompleteFailure.Data.VisibleContentPersisted -eq $false -and [int]$incompleteFailure.Data.PartialVisibleContentCharacters -eq 'This is only a partial answer.'.Length) 'Incomplete stream failure records reason and partial character count after one dispatch, without storing partial content.'
    Assert-True ($incompleteHistory.Count -eq 0 -and @($incompleteConversationAfter.Events|Where-Object{$_.EventType -eq 'RequestResponseReceived'}).Count -eq 0) 'Incomplete streamed text is absent from reusable conversation history and successful response events.'


    # A 2xx raw JSON completion body cannot pass the production stream boundary.
    foreach($rawCase in @(
        [pscustomobject]@{Name='missing finish reason';FinishReason=$null},
        [pscustomobject]@{Name='finish stop without DONE';FinishReason='stop'},
        [pscustomobject]@{Name='unexpected finish reason';FinishReason='length'}
    )){
        $rawConversation=New-Qwen36Conversation -BasePath $root -SystemPrompt ('Raw JSON '+$rawCase.Name)
        $rawJsonState=[pscustomobject]@{Calls=0}
        $rawJsonTransport={
            param($Uri,$RequestJson,$OnBytesCommitted)
            $rawJsonState.Calls=[int]$rawJsonState.Calls+1
            $requestBytes=(New-Object System.Text.UTF8Encoding($false)).GetBytes($RequestJson)
            & $OnBytesCommitted -ByteCount $requestBytes.Length
            $choice=[ordered]@{message=[ordered]@{role='assistant';content='Must not be saved.'}}
            if($null -ne $rawCase.FinishReason){$choice.finish_reason=$rawCase.FinishReason}
            $body=ConvertTo-Json -InputObject ([ordered]@{choices=@($choice);usage=[ordered]@{prompt_tokens=128;completion_tokens=12}}) -Depth 12 -Compress
            return [pscustomobject]@{HttpStatus=200;Body=$body;Sha256=(Get-Qwen36Sha256Text -Text $body);Headers=@{};Streamed=$false;StreamComplete=$false;StreamCompletenessReason='UnexpectedNonSseResponse';StreamDoneReceived=$false}
        }.GetNewClosure()
        Assert-Throws {
            Send-Qwen36ConversationTurn -ConversationId $rawConversation.Metadata.ConversationId -UserText 'Reject raw JSON.' -StatePath 'synthetic-runtime-state.json' -ApiBaseUri 'http://127.0.0.1:8081' -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -BasePath $root -RuntimeValidator $runtimeValidator -CountTokenProvider $countProvider -CompletionTransport $rawJsonTransport
        } ('Production Send rejects 2xx raw JSON with '+$rawCase.Name+'.')
        $rawAfter=Get-Qwen36Conversation -ConversationId $rawConversation.Metadata.ConversationId -BasePath $root
        $rawFailure=@($rawAfter.Events|Where-Object{$_.EventType -eq 'RequestTerminalFailure'})[-1]
        Assert-True ($rawJsonState.Calls -eq 1 -and $rawAfter.Metadata.Status -eq 'Active' -and $rawFailure.Data.StreamCompletenessReason -eq 'UnexpectedNonSseResponse' -and -not [bool]$rawFailure.Data.VisibleContentPersisted) ('Raw JSON '+$rawCase.Name+' is terminally rejected and not saved.')
        Assert-True (@(Get-Qwen36ConversationHistory -ConversationId $rawConversation.Metadata.ConversationId -BasePath $root).Count -eq 0) ('Raw JSON '+$rawCase.Name+' does not enter reusable history.')
    }

    # Missing or false transport metadata cannot be used to bypass the production send gate.
    $metadataCases=@(
        [pscustomobject]@{Name='missing Streamed and completeness metadata';Mode='missing-all'},
        [pscustomobject]@{Name='missing StreamComplete metadata';Mode='missing-complete'},
        [pscustomobject]@{Name='Streamed false';Mode='false'},
        [pscustomobject]@{Name='missing DONE metadata';Mode='missing-done'},
        [pscustomobject]@{Name='DONE not received';Mode='false-done'},
        [pscustomobject]@{Name='StreamComplete false despite Complete reason';Mode='false-complete'},
        [pscustomobject]@{Name='finish reason is not stop despite Complete metadata';Mode='bad-finish'},
        [pscustomobject]@{Name='Streamed string false';Mode='bad-streamed-string-false'},
        [pscustomobject]@{Name='Streamed arbitrary string';Mode='bad-streamed-string-other'},
        [pscustomobject]@{Name='Streamed integer';Mode='bad-streamed-integer'},
        [pscustomobject]@{Name='StreamComplete string false';Mode='bad-complete-string-false'},
        [pscustomobject]@{Name='StreamComplete arbitrary string';Mode='bad-complete-string-other'},
        [pscustomobject]@{Name='StreamComplete integer';Mode='bad-complete-integer'},
        [pscustomobject]@{Name='StreamDoneReceived string false';Mode='bad-done-string-false'},
        [pscustomobject]@{Name='StreamDoneReceived arbitrary string';Mode='bad-done-string-other'},
        [pscustomobject]@{Name='StreamDoneReceived integer';Mode='bad-done-integer'}
    )
    foreach($metadataCase in $metadataCases){
        $metadataConversation=New-Qwen36Conversation -BasePath $root -SystemPrompt ('Stream metadata '+$metadataCase.Name)
        $metadataTransport={
            param($Uri,$RequestJson,$OnBytesCommitted)
            $requestBytes=(New-Object System.Text.UTF8Encoding($false)).GetBytes($RequestJson)
            & $OnBytesCommitted -ByteCount $requestBytes.Length
            $metadataFinishReason=if($metadataCase.Mode -eq 'bad-finish'){'length'}else{'stop'}
            $body=ConvertTo-Json -InputObject ([ordered]@{choices=@([ordered]@{message=[ordered]@{role='assistant';content='Unverified stream output.'};finish_reason=$metadataFinishReason});usage=[ordered]@{prompt_tokens=128}}) -Depth 12 -Compress
            $result=[ordered]@{HttpStatus=200;Body=$body;Sha256=(Get-Qwen36Sha256Text -Text $body);Headers=@{};Streamed=$true;StreamComplete=$true;StreamCompletenessReason='Complete';StreamDoneReceived=$true}
            switch($metadataCase.Mode){
                'missing-all' {$result.Remove('Streamed');$result.Remove('StreamComplete');$result.Remove('StreamCompletenessReason');$result.Remove('StreamDoneReceived')}
                'missing-complete' {$result.Remove('StreamComplete')}
                'false' {$result.Streamed=$false;$result.StreamComplete=$false;$result.StreamCompletenessReason='UnexpectedNonSseResponse';$result.StreamDoneReceived=$false}
                'missing-done' {$result.Remove('StreamDoneReceived')}
                'false-done' {$result.StreamDoneReceived=$false}
                'false-complete' {$result.StreamComplete=$false}
                'bad-finish' {}
                'bad-streamed-string-false' {$result.Streamed='false'}
                'bad-streamed-string-other' {$result.Streamed='not-a-boolean'}
                'bad-streamed-integer' {$result.Streamed=1}
                'bad-complete-string-false' {$result.StreamComplete='false'}
                'bad-complete-string-other' {$result.StreamComplete='truthy'}
                'bad-complete-integer' {$result.StreamComplete=1}
                'bad-done-string-false' {$result.StreamDoneReceived='false'}
                'bad-done-string-other' {$result.StreamDoneReceived='yes'}
                'bad-done-integer' {$result.StreamDoneReceived=1}
            }
            return [pscustomobject]$result
        }.GetNewClosure()
        Assert-Throws {
            Send-Qwen36ConversationTurn -ConversationId $metadataConversation.Metadata.ConversationId -UserText 'Reject incomplete stream metadata.' -StatePath 'synthetic-runtime-state.json' -ApiBaseUri 'http://127.0.0.1:8081' -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -BasePath $root -RuntimeValidator $runtimeValidator -CountTokenProvider $countProvider -CompletionTransport $metadataTransport
        } ('Production Send rejects custom transport case: '+$metadataCase.Name+'.')
        $metadataAfter=Get-Qwen36Conversation -ConversationId $metadataConversation.Metadata.ConversationId -BasePath $root
        $metadataFailure=@($metadataAfter.Events|Where-Object{$_.EventType -eq 'RequestTerminalFailure'})[-1]
        $expectedMetadataFailureReason=switch -Wildcard ($metadataCase.Mode){
            'missing-all' {'MissingStreamedMetadata'}
            'missing-complete' {'MissingStreamCompletenessMetadata'}
            'false' {'UnexpectedNonSseResponse'}
            'missing-done' {'MissingDoneSentinelMetadata'}
            'false-done' {'MissingDoneSentinel'}
            'false-complete' {'IncompleteStream'}
            'bad-finish' {'UnexpectedFinishReason'}
            'bad-streamed-*' {'InvalidStreamedMetadataType'}
            'bad-complete-*' {'InvalidStreamCompleteMetadataType'}
            'bad-done-*' {'InvalidStreamDoneReceivedMetadataType'}
        }
        $expectedFinish=if($metadataCase.Mode -eq 'bad-finish'){'length'}else{'stop'}
        Assert-True ($metadataAfter.Metadata.Status -eq 'Active' -and $metadataFailure.Data.VisibleContentPersisted -eq $false -and $metadataFailure.Data.FinishReason -eq $expectedFinish -and $metadataFailure.Data.StreamCompletenessReason -eq $expectedMetadataFailureReason) ('Custom transport case '+$metadataCase.Name+' is terminal and cannot commit visible text.')
        Assert-True (@(Get-Qwen36ConversationHistory -ConversationId $metadataConversation.Metadata.ConversationId -BasePath $root).Count -eq 0) ('Custom transport case '+$metadataCase.Name+' never enters reusable history.')
    }

    # Context rejection runs through Send itself and must not acquire/dispatch a generation.
    $overContextConversation=New-Qwen36Conversation -BasePath $root
    $overContextCount={param($ApiBaseUri,$CountRequest) return 2753}
    $script:overContextCompletionCalls=0
    $mustNotDispatch={param($Uri,$RequestJson,$OnBytesCommitted) $script:overContextCompletionCalls++;throw 'Completion transport must not be called for over-context requests.'}
    Assert-Throws {
        Send-Qwen36ConversationTurn -ConversationId $overContextConversation.Metadata.ConversationId -UserText 'Too long for the visible response floor.' -StatePath 'synthetic-runtime-state.json' -ApiBaseUri 'http://127.0.0.1:8081' -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -BasePath $root -RuntimeValidator $runtimeValidator -CountTokenProvider $overContextCount -CompletionTransport $mustNotDispatch -MinimumVisibleTokens 1024
    } 'Actual send path rejects over-context input before generation.'
    $overEvents=@(Get-Qwen36Conversation -ConversationId $overContextConversation.Metadata.ConversationId -BasePath $root).Events
    Assert-True ($script:overContextCompletionCalls -eq 0 -and @($overEvents|Where-Object {$_.EventType -eq 'RequestPreflightFailed'}).Count -eq 1) 'Over-context send records preflight failure and performs no completion dispatch.'

    # A runtime identity change between count and completion must fail closed before dispatch.
    $driftConversation=New-Qwen36Conversation -BasePath $root
    $script:driftValidationCalls=0
    $driftValidator={
        param($StatePath)
        $script:driftValidationCalls++
        if($script:driftValidationCalls -ge 2){throw 'Synthetic runtime identity changed before generation dispatch.'}
        return [pscustomobject]@{ApiBaseUri='http://127.0.0.1:8081';ApiModelId='Qwen3.6-35B-A3B-UD-Q2_K_XL';ContextTokens=4096;Slots=1}
    }
    $script:driftCompletionCalls=0
    $driftTransport={param($Uri,$RequestJson,$OnBytesCommitted) $script:driftCompletionCalls++;throw 'Drifted runtime must not receive a generation request.'}
    Assert-Throws {
        Send-Qwen36ConversationTurn -ConversationId $driftConversation.Metadata.ConversationId -UserText 'Runtime identity drift test.' -StatePath 'synthetic-runtime-state.json' -ApiBaseUri 'http://127.0.0.1:8081' -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -BasePath $root -RuntimeValidator $driftValidator -CountTokenProvider $countProvider -CompletionTransport $driftTransport
    } 'Actual send revalidates runtime identity immediately before dispatch.'
    $driftLease=Get-Qwen36LeaseActive -BasePath $root
    Assert-True ($script:driftValidationCalls -eq 2 -and $script:driftCompletionCalls -eq 0 -and $driftLease.Status -eq 'Free') 'Runtime drift releases only a pre-dispatch lease and sends no generation.'

    # Hold the actual named mutex in another process and verify Send returns Busy without dispatch.
    $busySendConversation=New-Qwen36Conversation -BasePath $root
    $holdResultPath=Join-Path $root 'send-busy-holder.json'
    $holdReleasePath=Join-Path $root 'send-busy-release.signal'
    $holdArguments=@('-NoProfile','-ExecutionPolicy','Bypass','-File',$WorkerScript,'-BasePath',$root,'-ConversationId',[string]$busySendConversation.Metadata.ConversationId,'-RequestId','send-busy-holder','-Mode','HoldForBusy','-ResultPath',$holdResultPath,'-ReleasePath',$holdReleasePath)
    $holdProcess=Start-Process -FilePath $powerShellExe -ArgumentList $holdArguments -PassThru -WindowStyle Hidden
    try{
        $holdDeadline=[DateTime]::UtcNow.AddSeconds(15)
        while(-not(Test-Path -LiteralPath $holdResultPath -PathType Leaf) -and -not $holdProcess.HasExited -and [DateTime]::UtcNow -lt $holdDeadline){Start-Sleep -Milliseconds 100}
        Assert-True (Test-Path -LiteralPath $holdResultPath -PathType Leaf) 'Separate worker acquired the named lease before testing Send Busy.'
        $holdResult=Get-Content -LiteralPath $holdResultPath -Raw -Encoding UTF8|ConvertFrom-Json
        Assert-True ($holdResult.Status -eq 'Admitted') 'Separate Busy-holder process was admitted.'
        $beforeBusyCompletionCount=$script:syntheticCompletionCalls.Count
        Assert-Throws {
            Send-Qwen36ConversationTurn -ConversationId $busySendConversation.Metadata.ConversationId -UserText 'This request must be Busy.' -StatePath 'synthetic-runtime-state.json' -ApiBaseUri 'http://127.0.0.1:8081' -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -BasePath $root -RuntimeValidator $runtimeValidator -CountTokenProvider $countProvider -CompletionTransport $successTransport
        } 'Actual Send path fails closed when another participating process owns the generation lease.'
        Assert-True ($script:syntheticCompletionCalls.Count -eq $beforeBusyCompletionCount) 'Busy send does not enter the completion transport or dispatch generation.'
    }finally{
        Set-Content -LiteralPath $holdReleasePath -Value 'release' -Encoding ASCII
        if(-not $holdProcess.HasExited){[void]$holdProcess.WaitForExit(15000)}
    }

    # Actual send transport ambiguity after bytes commit must persist OutcomeUnknown and never replay.
    $unknownSendConversation=New-Qwen36Conversation -BasePath $root
    $script:ambiguousTransportCalls=0
    $ambiguousTransport={
        param($Uri,$RequestJson,$OnBytesCommitted)
        $script:ambiguousTransportCalls++
        $requestBytes=(New-Object System.Text.UTF8Encoding($false)).GetBytes($RequestJson)
        & $OnBytesCommitted -ByteCount $requestBytes.Length
        throw 'Synthetic connection loss after request bytes were committed.'
    }
    Assert-Throws {
        Send-Qwen36ConversationTurn -ConversationId $unknownSendConversation.Metadata.ConversationId -UserText 'Ambiguous request must never be replayed.' -StatePath 'synthetic-runtime-state.json' -ApiBaseUri 'http://127.0.0.1:8081' -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -BasePath $root -RuntimeValidator $runtimeValidator -CountTokenProvider $countProvider -CompletionTransport $ambiguousTransport
    } 'Actual send marks a post-dispatch transport loss as unresolved.'
    $unknownMetadata=Get-Qwen36Conversation -ConversationId $unknownSendConversation.Metadata.ConversationId -BasePath $root
    $unknownActive=Get-Qwen36LeaseActive -BasePath $root
    Assert-True ($unknownMetadata.Metadata.Status -eq 'OutcomeUnknown' -and $unknownActive.Status -eq 'OutcomeUnknown') 'Ambiguous actual send durably blocks both conversation and participating-client lease.'
    $countCallsBeforeBlockedRetry=$script:syntheticCountCalls.Count
    Assert-Throws {
        Send-Qwen36ConversationTurn -ConversationId $unknownSendConversation.Metadata.ConversationId -UserText 'Do not replay the previous request.' -StatePath 'synthetic-runtime-state.json' -ApiBaseUri 'http://127.0.0.1:8081' -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -BasePath $root -RuntimeValidator $runtimeValidator -CountTokenProvider $countProvider -CompletionTransport $ambiguousTransport
    } 'A second actual send is refused while the original result is unresolved.'
    Assert-True ($script:ambiguousTransportCalls -eq 1 -and $script:syntheticCountCalls.Count -eq $countCallsBeforeBlockedRetry) 'Unresolved request is never counted or dispatched again.'

    # Simulate process death after the global no-retry acknowledgement is recorded but before conversation finalization.
    $unknownRequestId=[string]$unknownMetadata.Metadata.LastRequestId
    [void](Add-Qwen36ConversationEvent -ConversationId $unknownSendConversation.Metadata.ConversationId -EventType 'RequestOutcomeUnknownAcknowledgementPrepared' -Data ([ordered]@{RequestId=$unknownRequestId;PreparedAtUtc=[DateTime]::UtcNow.ToString('o');NoRetry=$true;Acknowledgement='Synthetic test operator acknowledged unknown outcome; do not replay.'}) -BasePath $root)
    $preparedOnlyActivePath=(Get-Qwen36LeasePaths -BasePath $root).ActivePath
    $preparedOnlyActiveBefore=[IO.File]::ReadAllText($preparedOnlyActivePath)
    $preparedOnlyLeaseEventsBefore=@(Read-Qwen36EventLog -Path (Get-Qwen36LeasePaths -BasePath $root).EventsPath)
    Assert-Throws {
        Recover-Qwen36ConversationUnknownAcknowledgement -ConversationId $unknownSendConversation.Metadata.ConversationId -ExpectedRequestId $unknownRequestId -BasePath $root
    } 'A prepared intent alone cannot create the global no-retry acknowledgement or complete conversation recovery.'
    Assert-Throws {
        Complete-Qwen36UnknownLeaseAcknowledgement -RequestId $unknownRequestId -ConversationId $unknownSendConversation.Metadata.ConversationId -BasePath $root
    } 'A prepared intent alone cannot satisfy the finalizer or release the global lane.'
    $preparedOnlyConversationAfter=Get-Qwen36Conversation -ConversationId $unknownSendConversation.Metadata.ConversationId -BasePath $root
    $preparedOnlyLeaseEventsAfter=@(Read-Qwen36EventLog -Path (Get-Qwen36LeasePaths -BasePath $root).EventsPath)
    Assert-True ([IO.File]::ReadAllText($preparedOnlyActivePath) -ceq $preparedOnlyActiveBefore -and
        @($preparedOnlyLeaseEventsAfter|Where-Object{$_.EventType -eq 'UnknownOutcomeAcknowledgedWithoutRetry'}).Count -eq
        @($preparedOnlyLeaseEventsBefore|Where-Object{$_.EventType -eq 'UnknownOutcomeAcknowledgedWithoutRetry'}).Count -and
        @($preparedOnlyConversationAfter.Events|Where-Object{$_.EventType -eq 'RequestOutcomeUnknownAcknowledged'}).Count -eq 0 -and
        $preparedOnlyConversationAfter.Metadata.Status -ceq 'OutcomeUnknown') 'Prepared-only recovery leaves lease bytes, global acknowledgement history and conversation state unchanged.'
    Resolve-Qwen36UnknownLease -Confirmation 'I ACKNOWLEDGE THE PRIOR REQUEST OUTCOME IS UNKNOWN AND WILL NOT RETRY IT' -BasePath $root -ExpectedRequestId $unknownRequestId -ExpectedConversationId $unknownSendConversation.Metadata.ConversationId
    $ackPendingLease=Get-Qwen36LeaseActive -BasePath $root
    Assert-True ($ackPendingLease.Status -ceq 'OutcomeUnknown' -and $ackPendingLease.Outcome -ceq 'OutcomeUnknownAcknowledgementPending') 'Global acknowledgement keeps Status=OutcomeUnknown while recording acknowledgement-pending in the separate Outcome field.'

    # Test the direct finalizer's missing-conversation-acknowledgement boundary
    # independently of normal admission, which is allowed to finish successful Phase B.
    $missingConversationAckActivePath=(Get-Qwen36LeasePaths -BasePath $root).ActivePath
    $missingConversationAckActiveBefore=[IO.File]::ReadAllText($missingConversationAckActivePath)
    Assert-Throws {
        Complete-Qwen36UnknownLeaseAcknowledgement -RequestId $unknownRequestId -ConversationId $unknownSendConversation.Metadata.ConversationId -BasePath $root
    } 'The direct finalizer fails closed when the global no-retry acknowledgement exists but the conversation acknowledgement is missing.'
    $afterRejectedMissingFinalizer=Get-Qwen36Conversation -ConversationId $unknownSendConversation.Metadata.ConversationId -BasePath $root
    $missingConversationAckHistory=Get-Qwen36ConversationRequestStatusHistory -Conversation $afterRejectedMissingFinalizer -RequestId $unknownRequestId
    $missingConversationAckUnknownStatuses=@($missingConversationAckHistory.Events|Where-Object{[string]$_.Data.Status -ceq 'OutcomeUnknown'})
    $missingConversationAckEvents=@($afterRejectedMissingFinalizer.Events|Where-Object{
        $_.EventType -eq 'RequestOutcomeUnknownAcknowledged' -and [string]$_.Data.RequestId -ceq $unknownRequestId
    })
    $missingConversationAckGlobalEvents=@((Read-Qwen36EventLog -Path (Get-Qwen36LeasePaths -BasePath $root).EventsPath)|Where-Object{
        $_.EventType -eq 'UnknownOutcomeAcknowledgedWithoutRetry' -and [string]$_.Data.RequestId -ceq $unknownRequestId
    })
    $missingConversationAckGlobalNoRetryProperty=$null
    if($missingConversationAckGlobalEvents.Count -eq 1 -and $null -ne $missingConversationAckGlobalEvents[0].Data){
        $missingConversationAckGlobalNoRetryProperty=$missingConversationAckGlobalEvents[0].Data.PSObject.Properties['NoRetry']
    }
    Assert-True ([IO.File]::ReadAllText($missingConversationAckActivePath) -ceq $missingConversationAckActiveBefore -and
        $afterRejectedMissingFinalizer.Metadata.Status -ceq 'OutcomeUnknown' -and
        $missingConversationAckHistory.RequestPendingEvents.Count -eq 1 -and $missingConversationAckUnknownStatuses.Count -eq 1 -and
        $missingConversationAckHistory.ActiveEvents.Count -eq 0 -and $missingConversationAckEvents.Count -eq 0 -and
        $ackPendingLease.Status -ceq 'OutcomeUnknown' -and $ackPendingLease.Outcome -ceq 'OutcomeUnknownAcknowledgementPending' -and
        $missingConversationAckGlobalEvents.Count -eq 1 -and
        $null -ne $missingConversationAckGlobalNoRetryProperty -and
        $missingConversationAckGlobalNoRetryProperty.Value -is [bool] -and [bool]$missingConversationAckGlobalNoRetryProperty.Value -and
        [string]$missingConversationAckGlobalEvents[0].Data.RequestId -ceq $unknownRequestId -and
        [string]$missingConversationAckGlobalEvents[0].Data.ConversationId -ceq $unknownSendConversation.Metadata.ConversationId -and
        [string]$missingConversationAckGlobalEvents[0].Data.LeaseId -ceq [string]$ackPendingLease.LeaseId -and
        [string]$missingConversationAckGlobalEvents[0].Data.DispatchId -ceq [string]$ackPendingLease.DispatchId) 'A failed direct finalizer preserves the exact blocked lease, missing conversation acknowledgement and single exact Boolean-true global acknowledgement.'

    # Only now exercise successful Phase B conversation recovery and canonical release.
    $ackRecovery=Recover-Qwen36ConversationUnknownAcknowledgement -ConversationId $unknownSendConversation.Metadata.ConversationId -BasePath $root
    $afterAckRecovery=Get-Qwen36Conversation -ConversationId $unknownSendConversation.Metadata.ConversationId -BasePath $root
    $ackEvents=@($afterAckRecovery.Events|Where-Object {$_.EventType -eq 'RequestOutcomeUnknownAcknowledged' -and [string]$_.Data.RequestId -ceq $unknownRequestId})
    $globalAckEvents=@((Read-Qwen36EventLog -Path (Get-Qwen36LeasePaths -BasePath $root).EventsPath)|Where-Object {$_.EventType -eq 'UnknownOutcomeAcknowledgedWithoutRetry' -and [string]$_.Data.RequestId -ceq $unknownRequestId})
    $ackHistory=Get-Qwen36ConversationRequestStatusHistory -Conversation $afterAckRecovery -RequestId $unknownRequestId
    $ackUnknownStatuses=@($ackHistory.Events|Where-Object{[string]$_.Data.Status -ceq 'OutcomeUnknown'})
    $ackNoRetryProperty=$null
    $globalAckNoRetryProperty=$null
    if($ackEvents.Count -eq 1 -and $null -ne $ackEvents[0].Data){$ackNoRetryProperty=$ackEvents[0].Data.PSObject.Properties['NoRetry']}
    if($globalAckEvents.Count -eq 1 -and $null -ne $globalAckEvents[0].Data){$globalAckNoRetryProperty=$globalAckEvents[0].Data.PSObject.Properties['NoRetry']}
    $ackArchivePath=Join-Path (Get-Qwen36LeasePaths -BasePath $root).ArchivePath ($unknownRequestId+'.unknown.json')
    $ackArchiveRecord=$null
    if(Test-Path -LiteralPath $ackArchivePath -PathType Leaf){$ackArchiveRecord=Get-Content -LiteralPath $ackArchivePath -Raw -Encoding UTF8|ConvertFrom-Json}
    Assert-True ($ackRecovery.Status -eq 'Acknowledged' -and
        $afterAckRecovery.Metadata.Status -ceq 'Active' -and [string]$afterAckRecovery.Metadata.LastRequestId -ceq $unknownRequestId -and
        $ackEvents.Count -eq 1 -and $null -ne $ackNoRetryProperty -and $ackNoRetryProperty.Value -is [bool] -and [bool]$ackNoRetryProperty.Value -and
        [string]$ackEvents[0].Data.RequestId -ceq $unknownRequestId -and
        [string]$ackEvents[0].Data.ConversationId -ceq $unknownSendConversation.Metadata.ConversationId -and
        [string]$ackEvents[0].Data.LeaseId -ceq [string]$ackPendingLease.LeaseId -and
        [string]$ackEvents[0].Data.DispatchId -ceq [string]$ackPendingLease.DispatchId -and
        $ackHistory.RequestPendingEvents.Count -eq 1 -and $ackUnknownStatuses.Count -eq 1 -and $ackHistory.ActiveEvents.Count -eq 1 -and
        [int]$ackHistory.RequestPendingEvents[0].Sequence -lt [int]$ackUnknownStatuses[0].Sequence -and
        [int]$ackUnknownStatuses[0].Sequence -lt [int]$ackEvents[0].Sequence -and
        [int]$ackEvents[0].Sequence -lt [int]$ackHistory.ActiveEvents[0].Sequence -and
        $globalAckEvents.Count -eq 1 -and $null -ne $globalAckNoRetryProperty -and
        $globalAckNoRetryProperty.Value -is [bool] -and [bool]$globalAckNoRetryProperty.Value -and
        [string]$globalAckEvents[0].Data.ConversationId -ceq $unknownSendConversation.Metadata.ConversationId -and
        [string]$globalAckEvents[0].Data.LeaseId -ceq [string]$ackPendingLease.LeaseId -and
        [string]$globalAckEvents[0].Data.DispatchId -ceq [string]$ackPendingLease.DispatchId -and
        $null -ne $ackArchiveRecord -and [string]$ackArchiveRecord.Status -ceq 'OutcomeUnknown' -and
        [string]$ackArchiveRecord.RequestId -ceq $unknownRequestId -and
        [string]$ackArchiveRecord.ConversationId -ceq $unknownSendConversation.Metadata.ConversationId -and
        [string]$ackArchiveRecord.LeaseId -ceq [string]$ackPendingLease.LeaseId -and
        [string]$ackArchiveRecord.DispatchId -ceq [string]$ackPendingLease.DispatchId -and
        (Get-Qwen36LeaseActive -BasePath $root).Status -eq 'Free') 'Successful Phase B writes one exact Boolean-true conversation acknowledgement, preserves Pending-to-unknown-to-acknowledged-to-Active ordering, validates the request archive identity and only then frees the global lane.'
    [void](Recover-Qwen36ConversationUnknownAcknowledgement -ConversationId $unknownSendConversation.Metadata.ConversationId -BasePath $root)
    Resolve-Qwen36ConversationUnknownOutcome -ConversationId $unknownSendConversation.Metadata.ConversationId -Confirmation 'I ACKNOWLEDGE THE PRIOR REQUEST OUTCOME IS UNKNOWN AND WILL NOT RETRY IT' -BasePath $root
    $idempotentAckEvents=@((Get-Qwen36Conversation -ConversationId $unknownSendConversation.Metadata.ConversationId -BasePath $root).Events|Where-Object {$_.EventType -eq 'RequestOutcomeUnknownAcknowledged' -and [string]$_.Data.RequestId -eq $unknownRequestId})
    Assert-True ($idempotentAckEvents.Count -eq 1) 'Repeating the explicit acknowledgement is idempotent and adds no duplicate journal event.'
    Assert-True (@(Get-Qwen36ConversationHistory -ConversationId $unknownSendConversation.Metadata.ConversationId -BasePath $root).Count -eq 0) 'Acknowledging an unknown outcome does not invent or replay an assistant response.'
    $postAckCountIndex=$script:syntheticCountCalls.Count
    $continued=Send-Qwen36ConversationTurn -ConversationId $unknownSendConversation.Metadata.ConversationId -UserText 'Continue with a new request after acknowledgement.' -StatePath 'synthetic-runtime-state.json' -ApiBaseUri 'http://127.0.0.1:8081' -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -BasePath $root -RuntimeValidator $runtimeValidator -CountTokenProvider $countProvider -CompletionTransport $successTransport
    $continuationMessages=@($script:syntheticCountCalls[$postAckCountIndex].Body.messages)
    Assert-True ($continued.Text -like 'Synthetic answer*' -and $continuationMessages.Count -eq 1 -and $continuationMessages[0].content -eq 'Continue with a new request after acknowledgement.') 'A new post-acknowledgement turn continues without replaying the unknown user request.'
    [void](Add-Qwen36ConversationEvent -ConversationId $unknownSendConversation.Metadata.ConversationId -EventType 'RequestPrepared' -Data ([ordered]@{RequestId='later-pending-request';UserText='A later request has not yet completed.'}) -BasePath $root)
    Set-Qwen36ConversationStatus -ConversationId $unknownSendConversation.Metadata.ConversationId -Status 'RequestPending' -Reason 'Synthetic later request is still pending.' -RequestId 'later-pending-request' -BasePath $root
    [void](Recover-Qwen36ConversationUnknownAcknowledgement -ConversationId $unknownSendConversation.Metadata.ConversationId -BasePath $root)
    $laterPending=Get-Qwen36Conversation -ConversationId $unknownSendConversation.Metadata.ConversationId -BasePath $root
    Assert-True ($laterPending.Metadata.Status -eq 'RequestPending' -and $laterPending.Metadata.LastRequestId -eq 'later-pending-request') 'A completed older acknowledgement cannot overwrite the state of a later pending request.'

    # A valid conversation acknowledgement without the final Active status event is a
    # legitimate crash intermediate, but it must not release the generation lane.
    $ackWithoutActiveEvent=New-Qwen36AcknowledgementFinalizerFixture -Name 'valid-ack-missing-Active-event' -NoRetryKind 'BooleanTrue' -AcknowledgementPlacement 'AfterOutcomeUnknown'
    Assert-Throws {
        Complete-Qwen36UnknownLeaseAcknowledgement -RequestId $ackWithoutActiveEvent.RequestId -ConversationId $ackWithoutActiveEvent.ConversationId -BasePath $ackWithoutActiveEvent.BasePath
    } 'The global finalizer refuses an acknowledgement history whose Active status event is not yet durable.'
    $beforeActiveRecovery=Get-Qwen36Conversation -ConversationId $ackWithoutActiveEvent.ConversationId -BasePath $ackWithoutActiveEvent.BasePath
    Assert-True ($beforeActiveRecovery.Metadata.Status -eq 'OutcomeUnknown' -and (Get-Qwen36LeaseActive -BasePath $ackWithoutActiveEvent.BasePath).Status -eq 'OutcomeUnknown') 'A missing Active status event does not release the global generation lane.'
    $activeEventRecovery=Recover-Qwen36ConversationUnknownAcknowledgement -ConversationId $ackWithoutActiveEvent.ConversationId -BasePath $ackWithoutActiveEvent.BasePath
    Assert-True ($activeEventRecovery.Status -eq 'Acknowledged' -and
        (Get-Qwen36Conversation -ConversationId $ackWithoutActiveEvent.ConversationId -BasePath $ackWithoutActiveEvent.BasePath).Metadata.Status -eq 'Active' -and
        (Get-Qwen36LeaseActive -BasePath $ackWithoutActiveEvent.BasePath).Status -eq 'Free') 'Recovery persists the ordered Active event before releasing the lane.'

    # Simulate process death after Active metadata is written but before its journal
    # event is appended. Recovery must repair only the missing event after validating ack history.
    $metadataFirstFixture=New-Qwen36AcknowledgementFinalizerFixture -Name 'metadata-Active-without-event' -NoRetryKind 'BooleanTrue' -AcknowledgementPlacement 'AfterOutcomeUnknown'
    $metadataFirstConversation=Get-Qwen36Conversation -ConversationId $metadataFirstFixture.ConversationId -BasePath $metadataFirstFixture.BasePath
    $metadataFirstConversation.Metadata.Status='Active'
    $metadataFirstConversation.Metadata.LastRequestId=$metadataFirstFixture.RequestId
    Write-Qwen36AtomicJson -Path $metadataFirstConversation.MetadataPath -Value $metadataFirstConversation.Metadata
    Assert-Throws {
        Complete-Qwen36UnknownLeaseAcknowledgement -RequestId $metadataFirstFixture.RequestId -ConversationId $metadataFirstFixture.ConversationId -BasePath $metadataFirstFixture.BasePath
    } 'The finalizer refuses Active metadata without the required durable Active status event.'
    $metadataFirstRecovery=Recover-Qwen36ConversationUnknownAcknowledgement -ConversationId $metadataFirstFixture.ConversationId -BasePath $metadataFirstFixture.BasePath
    $metadataFirstAfter=Get-Qwen36Conversation -ConversationId $metadataFirstFixture.ConversationId -BasePath $metadataFirstFixture.BasePath
    $metadataFirstHistory=Get-Qwen36ConversationRequestStatusHistory -Conversation $metadataFirstAfter -RequestId $metadataFirstFixture.RequestId
    Assert-True ($metadataFirstRecovery.Status -eq 'Acknowledged' -and $metadataFirstAfter.Metadata.Status -eq 'Active' -and $metadataFirstHistory.ActiveEvents.Count -eq 1 -and
        (Get-Qwen36LeaseActive -BasePath $metadataFirstFixture.BasePath).Status -eq 'Free') 'Recovery repairs the missing Active event and releases the lane only after ordered history is durable.'

    # Malformed, duplicate, and out-of-order acknowledgements must fail closed through
    # both the conversation recovery path and the final global lease-release path.
    $invalidAcknowledgementCases=@(
        [pscustomobject]@{Name='string-true';NoRetryKind='StringTrue';Placement='AfterOutcomeUnknown'}
        [pscustomobject]@{Name='string-false';NoRetryKind='StringFalse';Placement='AfterOutcomeUnknown'}
        [pscustomobject]@{Name='boolean-false';NoRetryKind='BooleanFalse';Placement='AfterOutcomeUnknown'}
        [pscustomobject]@{Name='missing-NoRetry';NoRetryKind='Missing';Placement='AfterOutcomeUnknown'}
        [pscustomobject]@{Name='duplicate-acknowledgement';NoRetryKind='BooleanTrue';Placement='Duplicate'}
        [pscustomobject]@{Name='acknowledgement-before-OutcomeUnknown';NoRetryKind='BooleanTrue';Placement='BeforeOutcomeUnknown'}
        [pscustomobject]@{Name='acknowledgement-after-Active';NoRetryKind='BooleanTrue';Placement='AfterActive'}
        [pscustomobject]@{Name='missing-OutcomeUnknown-status';NoRetryKind='BooleanTrue';Placement='MissingOutcomeUnknownStatus';MetadataStatus='RequestPending'}
    )
    foreach($case in $invalidAcknowledgementCases){
        $fixture=New-Qwen36AcknowledgementFinalizerFixture -Name $case.Name -NoRetryKind $case.NoRetryKind -AcknowledgementPlacement $case.Placement
        Assert-Throws {
            Recover-Qwen36ConversationUnknownAcknowledgement -ConversationId $fixture.ConversationId -BasePath $fixture.BasePath
        } ('Conversation acknowledgement recovery rejects '+$case.Name+'.')
        Assert-Throws {
            Complete-Qwen36UnknownLeaseAcknowledgement -RequestId $fixture.RequestId -ConversationId $fixture.ConversationId -BasePath $fixture.BasePath
        } ('Global lease finalization independently rejects '+$case.Name+'.')
        $afterInvalidRecovery=Get-Qwen36Conversation -ConversationId $fixture.ConversationId -BasePath $fixture.BasePath
        $activeAfterInvalidRecovery=Get-Qwen36LeaseActive -BasePath $fixture.BasePath
        $expectedMetadataStatus='OutcomeUnknown'
        $caseMetadataStatusProperty=$case.PSObject.Properties['MetadataStatus']
        if($null -ne $caseMetadataStatusProperty){$expectedMetadataStatus=[string]$caseMetadataStatusProperty.Value}
        Assert-True ($afterInvalidRecovery.Metadata.Status -eq $expectedMetadataStatus -and
            $activeAfterInvalidRecovery.Status -eq 'OutcomeUnknown' -and $activeAfterInvalidRecovery.RequestId -ceq $fixture.RequestId) ('Malformed '+$case.Name+' evidence does not advance conversation metadata or release the global lease.')
        $competingAdmission=Enter-Qwen36InteractiveLease -ConversationId $fixture.ConversationId -RequestId ([Guid]::NewGuid().ToString('N')) -PayloadSha256 ('f'*64) -BasePath $fixture.BasePath
        Assert-True ($competingAdmission.Status -eq 'BlockedUnresolved' -and (Get-Qwen36LeaseActive -BasePath $fixture.BasePath).Status -eq 'OutcomeUnknown') ('Competing admission remains blocked for '+$case.Name+'.')
    }

    # Automatic abandoned-lease recovery must validate the global acknowledgement
    # payload before campaign finalization or release of the generation lane.
    $invalidGlobalAcknowledgementCases=@(
        [pscustomobject]@{Name='missing-NoRetry';NoRetryKind='Missing'}
        [pscustomobject]@{Name='boolean-false';NoRetryKind='BooleanFalse'}
        [pscustomobject]@{Name='string-true';NoRetryKind='StringTrue'}
        [pscustomobject]@{Name='string-false';NoRetryKind='StringFalse'}
    )
    foreach($case in $invalidGlobalAcknowledgementCases){
        $fixture=New-Qwen36AbandonedLeaseGlobalAcknowledgementFixture -Name $case.Name -NoRetryKind $case.NoRetryKind
        $automaticRecovery=Recover-Qwen36AbandonedInteractiveLease -BasePath $fixture.BasePath
        $leaseAfter=Get-Qwen36LeaseActive -BasePath $fixture.BasePath
        $campaignAfter=Get-Qwen36RpgCampaign -CampaignId $fixture.CampaignId -BasePath $fixture.BasePath
        $campaignActiveEvents=@($campaignAfter.Events|Where-Object{
            $_.EventType -eq 'CampaignStatusChanged' -and [string]$_.Data.Status -ceq 'Active' -and [string]$_.Data.RequestId -ceq $fixture.RequestId
        })
        Assert-True ($automaticRecovery.Status -eq 'BlockedUnresolved' -and $leaseAfter.Status -eq 'OutcomeUnknown' -and
            [string]$leaseAfter.RequestId -ceq $fixture.RequestId) ('Automatic abandoned-lease recovery keeps the global lane blocked for malformed global acknowledgement '+$case.Name+'.')
        Assert-True ($campaignAfter.Projection.Status -ceq 'OutcomeUnknown' -and $campaignActiveEvents.Count -eq 0) ('Malformed global acknowledgement '+$case.Name+' cannot reactivate the linked campaign.')
    }

    # A terminal HTTP response is preserved as failure and is never automatically retried.
    $terminalConversation=New-Qwen36Conversation -BasePath $root
    $script:terminalTransportCalls=0
    $terminalTransport={
        param($Uri,$RequestJson,$OnBytesCommitted)
        $script:terminalTransportCalls++
        $requestBytes=(New-Object System.Text.UTF8Encoding($false)).GetBytes($RequestJson)
        & $OnBytesCommitted -ByteCount $requestBytes.Length
        $body='{"error":"synthetic terminal failure"}'
        return [pscustomobject]@{HttpStatus=503;Body=$body;Sha256=(Get-Qwen36Sha256Text -Text $body);Headers=@{}}
    }
    Assert-Throws {
        Send-Qwen36ConversationTurn -ConversationId $terminalConversation.Metadata.ConversationId -UserText 'Terminal failure should be persisted.' -StatePath 'synthetic-runtime-state.json' -ApiBaseUri 'http://127.0.0.1:8081' -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -BasePath $root -RuntimeValidator $runtimeValidator -CountTokenProvider $countProvider -CompletionTransport $terminalTransport
    } 'Actual send handles a terminal synthetic HTTP failure.'
    $terminalReopened=Get-Qwen36Conversation -ConversationId $terminalConversation.Metadata.ConversationId -BasePath $root
    Assert-True ($script:terminalTransportCalls -eq 1 -and $terminalReopened.Metadata.Status -eq 'Active' -and @($terminalReopened.Events|Where-Object {$_.EventType -eq 'RequestTerminalFailure'}).Count -eq 1) 'Terminal failure is durably recorded once and does not become an automatic retry.'

    # Tampering with a stored event is detected by the hash chain.
    $tamper=New-Qwen36Conversation -BasePath $root
    [void](Add-Qwen36ConversationEvent -ConversationId $tamper.Metadata.ConversationId -EventType 'TestRecord' -Data ([ordered]@{Value='OriginalValue'}) -BasePath $root)
    $tamperPath=$tamper.EventsPath
    $raw=[IO.File]::ReadAllText($tamperPath)
    $raw=$raw.Replace('OriginalValue','ChangedValue')
    [IO.File]::WriteAllText($tamperPath,$raw,(New-Object System.Text.UTF8Encoding($false)))
    Assert-Throws { Get-Qwen36Conversation -ConversationId $tamper.Metadata.ConversationId -BasePath $root } 'Event journal hash-chain detects edited event content.'

    # A second process cannot acquire the same named-mutex lane.
    $busyConversation=New-Qwen36Conversation -BasePath $root
    $held=Enter-Qwen36InteractiveLease -ConversationId $busyConversation.Metadata.ConversationId -RequestId 'parent-held' -PayloadSha256 ('a'*64) -BasePath $root
    Assert-True ($held.Status -eq 'Admitted') 'Primary process acquires the generation lease.'
    $busy=Invoke-LeaseWorker -ConversationId $busyConversation.Metadata.ConversationId -RequestId 'child-busy' -Mode 'Busy'
    Assert-True ($busy.Status -eq 'Busy') 'Second process receives Busy before dispatch.'
    Complete-Qwen36InteractiveLease -Lease $held.Lease -Outcome RejectedBeforeDispatch -Reason 'Synthetic lease contention test cleanup.'

    # Process exit before dispatch is safely recovered without inference or replay.
    $before=New-Qwen36Conversation -BasePath $root
    $beforeRequestId='11111111111141118111111111111111'
    $beforeWorker=Invoke-LeaseWorker -ConversationId $before.Metadata.ConversationId -RequestId $beforeRequestId -Mode 'AbandonBeforeDispatch'
    Assert-True ($beforeWorker.Status -eq 'Admitted') 'Crash worker acquired pre-dispatch lease.'
    $afterBefore=Enter-Qwen36InteractiveLease -ConversationId $before.Metadata.ConversationId -RequestId 'after-before' -PayloadSha256 ('b'*64) -BasePath $root
    if($afterBefore.Status -ne 'Admitted'){
        Write-Host ('PRE-DISPATCH RECOVERY DIAGNOSTIC: status='+[string]$afterBefore.Status+'; reason='+[string]$afterBefore.Reason) -ForegroundColor Yellow
        Write-Host ('ACTIVE LEASE: '+(ConvertTo-Json -InputObject (Get-Qwen36LeaseActive -BasePath $root) -Compress -Depth 8)) -ForegroundColor Yellow
        $leaseEvents=Read-Qwen36EventLog -Path (Get-Qwen36LeasePaths -BasePath $root).EventsPath
        Write-Host ('LEASE EVENTS: '+(ConvertTo-Json -InputObject @($leaseEvents|Select-Object -Last 5) -Compress -Depth 8)) -ForegroundColor Yellow
    }
    Assert-True ($afterBefore.Status -eq 'Admitted') ('Abandoned pre-dispatch lease is recovered; status='+[string]$afterBefore.Status+'; reason='+[string]$afterBefore.Reason)
    $eventsBefore=@(Read-Qwen36EventLog -Path (Get-Qwen36LeasePaths -BasePath $root).EventsPath)
    Assert-True (@($eventsBefore|Where-Object {$_.EventType -eq 'LeaseRejectedBeforeDispatch' -and $_.Data.RequestId -eq $beforeRequestId}).Count -eq 1) 'Pre-dispatch crash is recorded as rejected and never replayed.'
    $beforeConversationAfter=Get-Qwen36Conversation -ConversationId $before.Metadata.ConversationId -BasePath $root
    Assert-True ($beforeConversationAfter.Metadata.Status -eq 'Active' -and @($beforeConversationAfter.Events|Where-Object{$_.EventType -eq 'RequestRejectedBeforeDispatch' -and [string]$_.Data.RequestId -ceq $beforeRequestId}).Count -eq 1) 'Abandoned pre-dispatch recovery reconciles its exact conversation and does not leave it RequestPending.'
    Complete-Qwen36InteractiveLease -Lease $afterBefore.Lease -Outcome RejectedBeforeDispatch -Reason 'Synthetic pre-dispatch recovery cleanup.'

    # Crash at the two partial-write boundaries inside lease-first admission.
    $acquiredOnlyConversation=New-Qwen36Conversation -BasePath $root
    $acquiredOnlyRequestId='55555555555545558555555555555555'
    $acquiredOnlyWorker=Invoke-LeaseWorker -ConversationId $acquiredOnlyConversation.Metadata.ConversationId -RequestId $acquiredOnlyRequestId -Mode 'AbandonAfterLeaseAcquire'
    Assert-True ($acquiredOnlyWorker.Status -eq 'AbandonAfterLeaseAcquire' -and $acquiredOnlyWorker.AdmissionStatus -eq 'Admitted') 'Worker records the AbandonAfterLeaseAcquire scenario marker and confirms the underlying lease admission succeeded before exiting without RequestPrepared.'
    $acquiredOnlyRecovery=Recover-Qwen36AbandonedInteractiveLease -BasePath $root
    $acquiredOnlyAfter=Get-Qwen36Conversation -ConversationId $acquiredOnlyConversation.Metadata.ConversationId -BasePath $root
    $acquiredOnlyActive=Get-Qwen36LeaseActive -BasePath $root
    Assert-True ($acquiredOnlyRecovery.Status -eq 'RecoveredBeforeRequestPrepared' -and $acquiredOnlyActive.Status -eq 'Free') 'Acquired-only crash is recovered as a proven pre-dispatch rejection and releases the lane.'
    Assert-True (@($acquiredOnlyAfter.Events|Where-Object{$_.EventType -eq 'RequestRejectedBeforeDispatch' -and [string]$_.Data.RequestId -ceq $acquiredOnlyRequestId}).Count -eq 1) 'Acquired-only crash gets one durable conversation rejection.'
    Assert-True ($acquiredOnlyAfter.Metadata.Status -eq 'Active' -and $acquiredOnlyAfter.Metadata.LastRequestId -ceq $acquiredOnlyRequestId -and @($acquiredOnlyAfter.Events|Where-Object{$_.EventType -eq 'ConversationStatusChanged' -and [string]$_.Data.RequestId -ceq $acquiredOnlyRequestId -and [string]$_.Data.Status -ceq 'Active'}).Count -eq 1) 'Acquired-only recovery binds exact Active metadata to exactly one matching Active status event.'
    Assert-True (@((Read-Qwen36EventLog -Path (Get-Qwen36LeasePaths -BasePath $root).EventsPath)|Where-Object{$_.EventType -eq 'LeaseRejectedBeforeDispatch' -and [string]$_.Data.RequestId -ceq $acquiredOnlyRequestId}).Count -eq 1) 'Acquired-only crash gets one matching global rejection record.'

    $preparedOnlyConversation=New-Qwen36Conversation -BasePath $root
    $preparedOnlyRequestId='66666666666646668666666666666666'
    $preparedOnlyWorker=Invoke-LeaseWorker -ConversationId $preparedOnlyConversation.Metadata.ConversationId -RequestId $preparedOnlyRequestId -Mode 'AbandonAfterRequestPrepared'
    Assert-True ($preparedOnlyWorker.Status -eq 'AbandonAfterRequestPrepared') 'Worker exits after RequestPrepared is appended but before RequestPending metadata/status is written.'
    $preparedOnlyPending=Get-Qwen36Conversation -ConversationId $preparedOnlyConversation.Metadata.ConversationId -BasePath $root
    Assert-True ($preparedOnlyPending.Metadata.Status -eq 'Active' -and $preparedOnlyPending.Metadata.LastRequestId -ne $preparedOnlyRequestId) 'Partial request-preparation fixture retains prior Active metadata before recovery.'
    $script:realPreparedOnlyAppendWriter=(Get-Command Write-Qwen36AppendOnlyEvent).ScriptBlock
    $script:preparedOnlyFailedEventsPath=[string]$preparedOnlyPending.EventsPath
    function Write-Qwen36AppendOnlyEvent {
        param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)][string]$EventType,[Parameter(Mandatory=$true)]$Data)
        if([string]::Equals($Path,$script:preparedOnlyFailedEventsPath,[StringComparison]::OrdinalIgnoreCase) -and
           $EventType -ceq 'ConversationStatusChanged' -and [string]$Data.Status -ceq 'Active' -and
           [string]$Data.RequestId -ceq $script:preparedOnlyRequestId){
            throw 'Synthetic prepared-only Active status-event append failure after prior-identity metadata repair.'
        }
        & $script:realPreparedOnlyAppendWriter -Path $Path -EventType $EventType -Data $Data
    }
    try{
        $preparedOnlyFailedRecovery=Recover-Qwen36AbandonedInteractiveLease -BasePath $root
    }finally{
        Remove-Item Function:\Write-Qwen36AppendOnlyEvent -ErrorAction SilentlyContinue
        Set-Item -Path Function:\Write-Qwen36AppendOnlyEvent -Value $script:realPreparedOnlyAppendWriter
    }
    $preparedOnlyFailedAfter=Get-Qwen36Conversation -ConversationId $preparedOnlyConversation.Metadata.ConversationId -BasePath $root
    $preparedOnlyFailedActive=Get-Qwen36LeaseActive -BasePath $root
    $preparedOnlyFailedGlobal=Read-Qwen36EventLog -Path (Get-Qwen36LeasePaths -BasePath $root).EventsPath
    Assert-True ($preparedOnlyFailedRecovery.Status -eq 'BlockedUnresolved' -and $preparedOnlyFailedActive.Status -eq 'Acquired' -and
        $preparedOnlyFailedAfter.Metadata.Status -eq 'Active' -and $preparedOnlyFailedAfter.Metadata.LastRequestId -ceq $preparedOnlyRequestId -and
        @($preparedOnlyFailedAfter.Events|Where-Object{$_.EventType -eq 'ConversationStatusChanged' -and [string]$_.Data.RequestId -ceq $preparedOnlyRequestId -and [string]$_.Data.Status -ceq 'Active'}).Count -eq 0 -and
        @($preparedOnlyFailedGlobal|Where-Object{$_.EventType -eq 'LeaseRejectedBeforeDispatch' -and [string]$_.Data.RequestId -ceq $preparedOnlyRequestId}).Count -eq 0) 'Prepared-only identity-repair event failure keeps the exact global lease Acquired and writes no global rejection.'
    $preparedOnlyRecovery=Recover-Qwen36AbandonedInteractiveLease -BasePath $root
    $preparedOnlyAfter=Get-Qwen36Conversation -ConversationId $preparedOnlyConversation.Metadata.ConversationId -BasePath $root
    $preparedOnlyActive=Get-Qwen36LeaseActive -BasePath $root
    Assert-True ($preparedOnlyRecovery.Status -eq 'RecoveredBeforeDispatch' -and $preparedOnlyActive.Status -eq 'Free') 'Prepared-only crash is safely recovered as not dispatched only after status repair is durable.'
    Assert-True (@($preparedOnlyAfter.Events|Where-Object{$_.EventType -eq 'RequestRejectedBeforeDispatch' -and [string]$_.Data.RequestId -ceq $preparedOnlyRequestId}).Count -eq 1 -and $preparedOnlyAfter.Metadata.LastRequestId -ceq $preparedOnlyRequestId) 'Prepared-only crash receives one durable rejection and restores exact request metadata identity.'
    Assert-True (@($preparedOnlyAfter.Events|Where-Object{$_.EventType -eq 'ConversationStatusChanged' -and [string]$_.Data.RequestId -ceq $preparedOnlyRequestId -and [string]$_.Data.Status -ceq 'Active'}).Count -eq 1) 'Prepared-only recovery appends exactly one Active status event after its missing RequestPending write.'

    # Fault injection at the corrected cleanup boundary: the worker exits after the
    # conversation rejection and Active metadata are durable, but before the global
    # lease is marked Free or its mutex is released.
    $persistedCrashConversation=New-Qwen36Conversation -BasePath $root
    $persistedCrashRequestId='77777777777747778777777777777777'
    $persistedCrashResultPath=Join-Path $root 'persisted-rejection-boundary.worker.json'
    $persistedCrashArgs=@('-NoProfile','-ExecutionPolicy','Bypass','-File',$WorkerScript,'-BasePath',$root,'-ConversationId',[string]$persistedCrashConversation.Metadata.ConversationId,'-RequestId',$persistedCrashRequestId,'-Mode','CrashAfterPreDispatchRejectionPersisted','-ResultPath',$persistedCrashResultPath)
    $persistedCrashProcess=Start-Process -FilePath $powerShellExe -ArgumentList $persistedCrashArgs -PassThru -Wait -WindowStyle Hidden
    $persistedCrashDiagnostic=$null
    try{
        if(-not(Test-Path -LiteralPath $persistedCrashResultPath -PathType Leaf)){throw 'Worker result diagnostic file was not created.'}
        $persistedCrashDiagnostic=Get-Content -LiteralPath $persistedCrashResultPath -Raw -Encoding UTF8|ConvertFrom-Json -ErrorAction Stop
    }catch{
        $persistedCrashDiagnostic=[pscustomobject]@{
            Status='DiagnosticReadError'
            Error=$_.Exception.Message
            FullyQualifiedErrorId=[string]$_.FullyQualifiedErrorId
            Category=[string]$_.CategoryInfo.Category
            ScriptStackTrace=[string]$_.ScriptStackTrace
        }
    }
    $persistedCrashBefore=Get-Qwen36Conversation -ConversationId $persistedCrashConversation.Metadata.ConversationId -BasePath $root
    $persistedCrashActiveBefore=Get-Qwen36LeaseActive -BasePath $root
    $persistedCrashLeaseEventsBefore=@(Read-Qwen36EventLog -Path (Get-Qwen36LeasePaths -BasePath $root).EventsPath)
    $persistedCrashRejectionCount=@($persistedCrashBefore.Events|Where-Object{$_.EventType -eq 'RequestRejectedBeforeDispatch' -and [string]$_.Data.RequestId -ceq $persistedCrashRequestId}).Count
    $persistedCrashActiveStatusCount=@($persistedCrashBefore.Events|Where-Object{$_.EventType -eq 'ConversationStatusChanged' -and [string]$_.Data.RequestId -ceq $persistedCrashRequestId -and [string]$_.Data.Status -ceq 'Active'}).Count
    $persistedCrashDispatchCount=@($persistedCrashLeaseEventsBefore|Where-Object{$_.EventType -eq 'InteractiveDispatchStarted' -and [string]$_.Data.RequestId -ceq $persistedCrashRequestId}).Count
    $persistedCrashGlobalRejectionCount=@($persistedCrashLeaseEventsBefore|Where-Object{$_.EventType -eq 'InteractiveRejectedBeforeDispatch' -and [string]$_.Data.RequestId -ceq $persistedCrashRequestId}).Count
    Write-Host ('PERSISTED REJECTION WORKER EXIT CODE: '+[string]$persistedCrashProcess.ExitCode) -ForegroundColor Yellow
    Write-Host ('PERSISTED REJECTION WORKER DIAGNOSTIC: '+(ConvertTo-Json -InputObject $persistedCrashDiagnostic -Compress -Depth 12)) -ForegroundColor Yellow
    Write-Host ('PERSISTED REJECTION CONVERSATION BOUNDARY: '+(ConvertTo-Json -InputObject ([ordered]@{
        Status=[string]$persistedCrashBefore.Metadata.Status
        LastRequestId=[string]$persistedCrashBefore.Metadata.LastRequestId
        RequestRejectedBeforeDispatchCount=$persistedCrashRejectionCount
        MatchingActiveStatusEventCount=$persistedCrashActiveStatusCount
    }) -Compress -Depth 8)) -ForegroundColor Yellow
    Write-Host ('PERSISTED REJECTION GLOBAL LEASE BOUNDARY: '+(ConvertTo-Json -InputObject ([ordered]@{
        Active=$persistedCrashActiveBefore
        MatchingLeaseEvents=@($persistedCrashLeaseEventsBefore|Where-Object{$null -ne $_.Data -and [string]$_.Data.RequestId -ceq $persistedCrashRequestId}|Select-Object Sequence,EventType,Data)
        InteractiveDispatchStartedCount=$persistedCrashDispatchCount
        InteractiveRejectedBeforeDispatchCount=$persistedCrashGlobalRejectionCount
    }) -Compress -Depth 12)) -ForegroundColor Yellow
    Assert-True ($persistedCrashProcess.ExitCode -eq 1 -and [string]$persistedCrashDiagnostic.Error -like '*Synthetic process interruption after durable conversation rejection/status*' -and [int]$persistedCrashDiagnostic.RuntimeValidationCalls -eq 2) 'Fault injection terminates the worker exactly after conversation persistence and before lease release on the second runtime validation.'
    Assert-True ($persistedCrashBefore.Metadata.Status -eq 'Active' -and $persistedCrashBefore.Metadata.LastRequestId -ceq $persistedCrashRequestId -and $persistedCrashRejectionCount -eq 1 -and $persistedCrashActiveStatusCount -eq 1) 'The interrupted worker leaves one exact rejection, Active metadata, and one matching Active status event.'
    Assert-True ($persistedCrashActiveBefore.Status -eq 'Acquired' -and [string]$persistedCrashActiveBefore.RequestId -ceq $persistedCrashRequestId -and $persistedCrashDispatchCount -eq 0 -and $persistedCrashGlobalRejectionCount -eq 0) 'The global lease remains Acquired and no global rejection/release or HTTP dispatch is recorded before recovery.'
    $persistedCrashRecovery=Recover-Qwen36AbandonedInteractiveLease -BasePath $root
    $persistedCrashAfter=Get-Qwen36Conversation -ConversationId $persistedCrashConversation.Metadata.ConversationId -BasePath $root
    $persistedCrashActiveAfter=Get-Qwen36LeaseActive -BasePath $root
    $persistedCrashLeaseEventsAfter=@(Read-Qwen36EventLog -Path (Get-Qwen36LeasePaths -BasePath $root).EventsPath)
    Assert-True ($persistedCrashRecovery.Status -eq 'RecoveredBeforeDispatch' -and $persistedCrashActiveAfter.Status -eq 'Free') 'Recovery reconciles the interrupted persisted rejection before releasing the global generation lane.'
    Assert-True ($persistedCrashAfter.Metadata.Status -eq 'Active' -and @($persistedCrashAfter.Events|Where-Object{$_.EventType -eq 'RequestRejectedBeforeDispatch' -and [string]$_.Data.RequestId -ceq $persistedCrashRequestId}).Count -eq 1 -and @($persistedCrashLeaseEventsAfter|Where-Object{$_.EventType -eq 'LeaseRejectedBeforeDispatch' -and [string]$_.Data.RequestId -ceq $persistedCrashRequestId}).Count -eq 1) 'Recovery preserves the exact conversation rejection and records one matching global pre-dispatch rejection.'

    # Metadata persistence failure must not mark the global lease Free. The durable
    # RequestRejectedBeforeDispatch event is reconciled only after the owner exits.
    $failedPersistConversation=New-Qwen36Conversation -BasePath $root
    $failedPersistRequestId='88888888888848888888888888888888'
    $failedPersistResultPath=Join-Path $root 'failed-rejection-persistence.worker.json'
    $failedPersistArgs=@('-NoProfile','-ExecutionPolicy','Bypass','-File',$WorkerScript,'-BasePath',$root,'-ConversationId',[string]$failedPersistConversation.Metadata.ConversationId,'-RequestId',$failedPersistRequestId,'-Mode','FailPreDispatchRejectionStatusPersistence','-ResultPath',$failedPersistResultPath)
    $failedPersistProcess=Start-Process -FilePath $powerShellExe -ArgumentList $failedPersistArgs -PassThru -Wait -WindowStyle Hidden
    $failedPersistDiagnostic=Get-Content -LiteralPath $failedPersistResultPath -Raw -Encoding UTF8|ConvertFrom-Json
    $failedPersistBefore=Get-Qwen36Conversation -ConversationId $failedPersistConversation.Metadata.ConversationId -BasePath $root
    $failedPersistActiveBefore=Get-Qwen36LeaseActive -BasePath $root
    $failedPersistLeaseEventsBefore=@(Read-Qwen36EventLog -Path (Get-Qwen36LeasePaths -BasePath $root).EventsPath)
    Assert-True ($failedPersistProcess.ExitCode -eq 1 -and [string]$failedPersistDiagnostic.Error -like '*Synthetic runtime identity revalidation failure*') 'Synthetic metadata-persistence failure reaches the pre-dispatch cleanup error path.'
    Assert-True ($failedPersistBefore.Metadata.Status -eq 'RequestPending' -and @($failedPersistBefore.Events|Where-Object{$_.EventType -eq 'RequestRejectedBeforeDispatch' -and [string]$_.Data.RequestId -ceq $failedPersistRequestId}).Count -eq 1) 'When Active metadata persistence fails, the rejection event remains durable but the conversation stays RequestPending.'
    Assert-True ($failedPersistActiveBefore.Status -eq 'Acquired' -and [string]$failedPersistActiveBefore.RequestId -ceq $failedPersistRequestId -and @($failedPersistLeaseEventsBefore|Where-Object{$_.EventType -eq 'InteractiveRejectedBeforeDispatch' -and [string]$_.Data.RequestId -ceq $failedPersistRequestId}).Count -eq 0) 'Failed conversation metadata persistence does not free or globally reject the acquired lease.'
    $failedPersistRecovery=Recover-Qwen36AbandonedInteractiveLease -BasePath $root
    $failedPersistAfter=Get-Qwen36Conversation -ConversationId $failedPersistConversation.Metadata.ConversationId -BasePath $root
    $failedPersistActiveAfter=Get-Qwen36LeaseActive -BasePath $root
    Assert-True ($failedPersistRecovery.Status -eq 'RecoveredBeforeDispatch' -and $failedPersistActiveAfter.Status -eq 'Free' -and $failedPersistAfter.Metadata.Status -eq 'Active') 'Abandoned-owner recovery later completes the exact pre-dispatch rejection and restores Active status after the persistence fault clears.'
    Assert-True (@($failedPersistAfter.Events|Where-Object{$_.EventType -eq 'ConversationStatusChanged' -and [string]$_.Data.RequestId -ceq $failedPersistRequestId -and [string]$_.Data.Status -ceq 'Active'}).Count -eq 1) 'Recovery records exactly one matching Active status event after the earlier metadata-write failure.'

    # KESTREL-02 precise partial write: Active metadata succeeds, then its matching
    # ConversationStatusChanged append fails. Recovery must repair the missing event
    # exactly once before writing the global rejection or freeing the generation lane.
    $partialStatusConversation=New-Qwen36Conversation -BasePath $root
    $partialStatusRequestId='99999999999949998999999999999999'
    $partialStatusResultPath=Join-Path $root 'partial-active-status-event.worker.json'
    $partialStatusArgs=@('-NoProfile','-ExecutionPolicy','Bypass','-File',$WorkerScript,'-BasePath',$root,'-ConversationId',[string]$partialStatusConversation.Metadata.ConversationId,'-RequestId',$partialStatusRequestId,'-Mode','FailPreDispatchActiveStatusEventAppend','-ResultPath',$partialStatusResultPath)
    $partialStatusProcess=Start-Process -FilePath $powerShellExe -ArgumentList $partialStatusArgs -PassThru -Wait -WindowStyle Hidden
    $partialStatusDiagnostic=$null
    try{
        if(-not(Test-Path -LiteralPath $partialStatusResultPath -PathType Leaf)){throw 'Partial-status worker result diagnostic file was not created.'}
        $partialStatusDiagnostic=Get-Content -LiteralPath $partialStatusResultPath -Raw -Encoding UTF8|ConvertFrom-Json -ErrorAction Stop
    }catch{
        $partialStatusDiagnostic=[pscustomobject]@{
            Status='DiagnosticReadError'
            Error=$_.Exception.Message
            FullyQualifiedErrorId=[string]$_.FullyQualifiedErrorId
            Category=[string]$_.CategoryInfo.Category
            ScriptStackTrace=[string]$_.ScriptStackTrace
        }
    }
    $partialStatusBefore=Get-Qwen36Conversation -ConversationId $partialStatusConversation.Metadata.ConversationId -BasePath $root
    $partialStatusLeaseBefore=Get-Qwen36LeaseActive -BasePath $root
    $partialStatusGlobalBefore=@(Read-Qwen36EventLog -Path (Get-Qwen36LeasePaths -BasePath $root).EventsPath)
    $partialStatusRejectionCount=@($partialStatusBefore.Events|Where-Object{$_.EventType -eq 'RequestRejectedBeforeDispatch' -and [string]$_.Data.RequestId -ceq $partialStatusRequestId}).Count
    $partialStatusActiveStatusCount=@($partialStatusBefore.Events|Where-Object{$_.EventType -eq 'ConversationStatusChanged' -and [string]$_.Data.RequestId -ceq $partialStatusRequestId -and [string]$_.Data.Status -ceq 'Active'}).Count
    $partialStatusPendingStatusCount=@($partialStatusBefore.Events|Where-Object{$_.EventType -eq 'ConversationStatusChanged' -and [string]$_.Data.RequestId -ceq $partialStatusRequestId -and [string]$_.Data.Status -ceq 'RequestPending'}).Count
    $partialStatusMatchingGlobalEvents=@($partialStatusGlobalBefore|Where-Object{$null -ne $_.Data -and [string]$_.Data.RequestId -ceq $partialStatusRequestId})
    Write-Host ('PARTIAL STATUS WORKER EXIT CODE: '+[string]$partialStatusProcess.ExitCode) -ForegroundColor Yellow
    Write-Host ('PARTIAL STATUS WORKER DIAGNOSTIC: '+(ConvertTo-Json -InputObject $partialStatusDiagnostic -Compress -Depth 12)) -ForegroundColor Yellow
    Write-Host ('PARTIAL STATUS CONVERSATION BOUNDARY: '+(ConvertTo-Json -InputObject ([ordered]@{
        Status=[string]$partialStatusBefore.Metadata.Status
        LastRequestId=[string]$partialStatusBefore.Metadata.LastRequestId
        RequestRejectedBeforeDispatchCount=$partialStatusRejectionCount
        RequestPendingStatusEventCount=$partialStatusPendingStatusCount
        ActiveStatusEventCount=$partialStatusActiveStatusCount
    }) -Compress -Depth 8)) -ForegroundColor Yellow
    Write-Host ('PARTIAL STATUS GLOBAL LEASE BOUNDARY: '+(ConvertTo-Json -InputObject ([ordered]@{
        Active=$partialStatusLeaseBefore
        MatchingLeaseEvents=@($partialStatusMatchingGlobalEvents|Select-Object Sequence,EventType,Data)
    }) -Compress -Depth 12)) -ForegroundColor Yellow
    Assert-True ($partialStatusProcess.ExitCode -eq 1 -and [string]$partialStatusDiagnostic.Error -like '*Synthetic runtime identity revalidation failure before HTTP dispatch*') 'The runtime-identity validator triggers pre-dispatch cleanup; the worker preserves its primary exception when secondary Active-status event persistence fails.'
    Assert-True ($null -ne $partialStatusDiagnostic.PSObject.Properties['RuntimeValidationCalls'] -and [int]$partialStatusDiagnostic.RuntimeValidationCalls -eq 2) 'The primary pre-dispatch fault occurs on exactly the second runtime-identity validation call.'
    Assert-True ($null -ne $partialStatusDiagnostic.PartialStatusAppendFaultInjection -and [int]$partialStatusDiagnostic.PartialStatusAppendFaultInjection.TargetEventCalls -eq 1) 'The partial-status interceptor matched exactly one target Active status event.'
    Assert-True ($null -ne $partialStatusDiagnostic.PartialStatusAppendFaultInjection -and [int]$partialStatusDiagnostic.PartialStatusAppendFaultInjection.InjectedFailures -eq 1) 'The partial-status interceptor injected exactly one append failure.'
    Assert-True ($partialStatusBefore.Metadata.Status -eq 'Active' -and $partialStatusBefore.Metadata.LastRequestId -ceq $partialStatusRequestId) 'The precise partial-write fixture leaves Active metadata with the exact LastRequestId.'
    Assert-True (@($partialStatusBefore.Events|Where-Object{$_.EventType -eq 'RequestRejectedBeforeDispatch' -and [string]$_.Data.RequestId -ceq $partialStatusRequestId}).Count -eq 1 -and @($partialStatusBefore.Events|Where-Object{$_.EventType -eq 'ConversationStatusChanged' -and [string]$_.Data.RequestId -ceq $partialStatusRequestId -and [string]$_.Data.Status -ceq 'Active'}).Count -eq 0) 'Before recovery, one rejection exists but its matching Active status event is absent.'
    Assert-True ($partialStatusLeaseBefore.Status -eq 'Acquired' -and [string]$partialStatusLeaseBefore.RequestId -ceq $partialStatusRequestId -and @($partialStatusGlobalBefore|Where-Object{$_.EventType -eq 'LeaseRejectedBeforeDispatch' -and [string]$_.Data.RequestId -ceq $partialStatusRequestId}).Count -eq 0 -and @($partialStatusGlobalBefore|Where-Object{$_.EventType -eq 'InteractiveRejectedBeforeDispatch' -and [string]$_.Data.RequestId -ceq $partialStatusRequestId}).Count -eq 0 -and @($partialStatusGlobalBefore|Where-Object{$_.EventType -eq 'InteractiveDispatchStarted' -and [string]$_.Data.RequestId -ceq $partialStatusRequestId}).Count -eq 0) 'Status-event append failure leaves the global lease Acquired and records neither rejection release nor dispatch.'
    $partialStatusRecovery=Recover-Qwen36AbandonedInteractiveLease -BasePath $root
    $partialStatusAfter=Get-Qwen36Conversation -ConversationId $partialStatusConversation.Metadata.ConversationId -BasePath $root
    $partialStatusLeaseAfter=Get-Qwen36LeaseActive -BasePath $root
    $partialStatusGlobalAfter=@(Read-Qwen36EventLog -Path (Get-Qwen36LeasePaths -BasePath $root).EventsPath)
    $partialStatusHistory=Get-Qwen36ConversationRequestStatusHistory -Conversation $partialStatusAfter -RequestId $partialStatusRequestId
    Assert-True ($partialStatusRecovery.Status -eq 'RecoveredBeforeDispatch' -and $partialStatusLeaseAfter.Status -eq 'Free') 'Abandoned-owner recovery repairs conversation status before releasing the global lease.'
    Assert-True ($partialStatusAfter.Metadata.Status -eq 'Active' -and $partialStatusAfter.Metadata.LastRequestId -ceq $partialStatusRequestId -and $partialStatusHistory.ActiveEvents.Count -eq 1 -and $partialStatusHistory.RequestPendingEvents.Count -eq 1) 'Recovery appends exactly one matching Active status event after the existing RequestPending event.'
    Assert-True (@($partialStatusAfter.Events|Where-Object{$_.EventType -eq 'RequestRejectedBeforeDispatch' -and [string]$_.Data.RequestId -ceq $partialStatusRequestId}).Count -eq 1 -and @($partialStatusGlobalAfter|Where-Object{$_.EventType -eq 'LeaseRejectedBeforeDispatch' -and [string]$_.Data.RequestId -ceq $partialStatusRequestId -and [string]$_.Data.LeaseId -ceq [string]$partialStatusLeaseAfter.LeaseId -and [string]$_.Data.ConversationId -ceq [string]$partialStatusConversation.Metadata.ConversationId}).Count -eq 1) 'Recovery preserves one conversation rejection and one identity-matched global rejection.'
    [void](Recover-Qwen36AbandonedInteractiveLease -BasePath $root)
    $partialStatusAfterRepeat=Get-Qwen36Conversation -ConversationId $partialStatusConversation.Metadata.ConversationId -BasePath $root
    Assert-True (@($partialStatusAfterRepeat.Events|Where-Object{$_.EventType -eq 'ConversationStatusChanged' -and [string]$_.Data.RequestId -ceq $partialStatusRequestId -and [string]$_.Data.Status -ceq 'Active'}).Count -eq 1) 'A repeated recovery observation does not duplicate the repaired Active status event.'

    # Duplicate and out-of-order status history is contradictory evidence. It must
    # leave the Acquired lease blocked instead of guessing which status is authoritative.
    $duplicateStatusBasePath=Join-Path $root 'ContradictoryHistory-DuplicateStatus'
    New-Item -ItemType Directory -Path $duplicateStatusBasePath -Force|Out-Null
    $duplicateStatusConversation=New-Qwen36Conversation -BasePath $duplicateStatusBasePath
    $duplicateStatusRequestId='aaaaaaaaaaaa4aaa8aaaaaaaaaaaaaaa'
    $duplicateStatusWorker=Invoke-LeaseWorker -ConversationId $duplicateStatusConversation.Metadata.ConversationId -RequestId $duplicateStatusRequestId -Mode 'AbandonAfterRequestPrepared' -BasePath $duplicateStatusBasePath
    Assert-True ($duplicateStatusWorker.Status -eq 'AbandonAfterRequestPrepared') 'Duplicate-status fixture leaves a prepared request under an abandoned Acquired lease.'
    [void](Write-Qwen36AppendOnlyEvent -Path $duplicateStatusConversation.EventsPath -EventType 'ConversationStatusChanged' -Data ([ordered]@{Status='Active';RequestId=$duplicateStatusRequestId;Reason='Synthetic contradictory status.'}))
    [void](Write-Qwen36AppendOnlyEvent -Path $duplicateStatusConversation.EventsPath -EventType 'ConversationStatusChanged' -Data ([ordered]@{Status='Active';RequestId=$duplicateStatusRequestId;Reason='Synthetic duplicate status.'}))
    $duplicateStatusRecovery=Recover-Qwen36AbandonedInteractiveLease -BasePath $duplicateStatusBasePath
    Assert-True ($duplicateStatusRecovery.Status -eq 'BlockedUnresolved' -and (Get-Qwen36LeaseActive -BasePath $duplicateStatusBasePath).Status -eq 'Acquired') 'Duplicate matching Active status history fails closed and keeps its isolated global lease acquired.'

    $outOfOrderStatusBasePath=Join-Path $root 'ContradictoryHistory-OutOfOrderStatus'
    New-Item -ItemType Directory -Path $outOfOrderStatusBasePath -Force|Out-Null
    $outOfOrderStatusConversation=New-Qwen36Conversation -BasePath $outOfOrderStatusBasePath
    $outOfOrderStatusRequestId='bbbbbbbbbbbb4bbb8bbbbbbbbbbbbbbb'
    $outOfOrderStatusWorker=Invoke-LeaseWorker -ConversationId $outOfOrderStatusConversation.Metadata.ConversationId -RequestId $outOfOrderStatusRequestId -Mode 'AbandonAfterRequestPrepared' -BasePath $outOfOrderStatusBasePath
    Assert-True ($outOfOrderStatusWorker.Status -eq 'AbandonAfterRequestPrepared') 'Out-of-order-status fixture leaves a prepared request under an abandoned Acquired lease.'
    [void](Write-Qwen36AppendOnlyEvent -Path $outOfOrderStatusConversation.EventsPath -EventType 'ConversationStatusChanged' -Data ([ordered]@{Status='Active';RequestId=$outOfOrderStatusRequestId;Reason='Synthetic out-of-order status.'}))
    [void](Write-Qwen36AppendOnlyEvent -Path $outOfOrderStatusConversation.EventsPath -EventType 'ConversationStatusChanged' -Data ([ordered]@{Status='RequestPending';RequestId=$outOfOrderStatusRequestId;Reason='Synthetic reversed pending status.'}))
    $outOfOrderStatusRecovery=Recover-Qwen36AbandonedInteractiveLease -BasePath $outOfOrderStatusBasePath
    Assert-True ($outOfOrderStatusRecovery.Status -eq 'BlockedUnresolved' -and (Get-Qwen36LeaseActive -BasePath $outOfOrderStatusBasePath).Status -eq 'Acquired') 'Out-of-order RequestPending/Active status history fails closed and keeps its isolated global lease acquired.'

    # Same-ConversationId two-process interleaving: the first client owns the
    # global mutex before RequestPending is visible, so recovery cannot reject it.
    $raceConversation=New-Qwen36Conversation -BasePath $root
    $raceRequestId='33333333333343338333333333333333'
    $raceReadyPath=Join-Path $root 'same-conversation-admission-first.ready.json'
    $raceReleasePath=Join-Path $root 'same-conversation-admission-first.release'
    $raceFirstArgs=@('-NoProfile','-ExecutionPolicy','Bypass','-File',$WorkerScript,'-BasePath',$root,'-ConversationId',[string]$raceConversation.Metadata.ConversationId,'-RequestId',$raceRequestId,'-Mode','AdmissionRaceFirst','-ResultPath',$raceReadyPath,'-ReleasePath',$raceReleasePath)
    $raceFirstProcess=Start-Process -FilePath $powerShellExe -ArgumentList $raceFirstArgs -PassThru -WindowStyle Hidden
    try{
        $raceReadyDeadline=[DateTime]::UtcNow.AddSeconds(20)
        while(-not(Test-Path -LiteralPath $raceReadyPath -PathType Leaf) -and -not $raceFirstProcess.HasExited -and [DateTime]::UtcNow -lt $raceReadyDeadline){Start-Sleep -Milliseconds 50}
        Assert-True (Test-Path -LiteralPath $raceReadyPath -PathType Leaf) 'First same-conversation worker reaches the deterministic pause after RequestPending while already owning the global lease.'
        $raceReady=Get-Content -LiteralPath $raceReadyPath -Raw -Encoding UTF8|ConvertFrom-Json
        Assert-True ($raceReady.Status -eq 'PausedAfterRequestPending') 'Race worker is paused at the formerly vulnerable RequestPending boundary.'
        $racePending=Get-Qwen36Conversation -ConversationId $raceConversation.Metadata.ConversationId -BasePath $root
        $raceAcquired=@((Read-Qwen36EventLog -Path (Get-Qwen36LeasePaths -BasePath $root).EventsPath)|Where-Object{$_.EventType -eq 'InteractiveLeaseAcquired' -and [string]$_.Data.RequestId -ceq $raceRequestId})
        Assert-True ($racePending.Metadata.Status -eq 'RequestPending' -and $racePending.Metadata.LastRequestId -ceq $raceRequestId -and $raceAcquired.Count -eq 1) 'RequestPending is observable only after the exact first request has acquired the global lease.'

        $raceRecoveryPath=Join-Path $root 'same-conversation-admission-recovery.json'
        $raceRecoveryStdoutPath=Join-Path $root 'same-conversation-admission-recovery.stdout.log'
        $raceRecoveryStderrPath=Join-Path $root 'same-conversation-admission-recovery.stderr.log'
        $raceRecoveryArgs=@('-NoProfile','-ExecutionPolicy','Bypass','-File',$WorkerScript,'-BasePath',$root,'-ConversationId',[string]$raceConversation.Metadata.ConversationId,'-RequestId','33333333333343338333333333333334','-Mode','RecoverPending','-ResultPath',$raceRecoveryPath)
        $raceRecoveryProcess=$null
        $raceRecoveryLaunchError=''
        try{
            $raceRecoveryProcess=Start-Process -FilePath $powerShellExe -ArgumentList $raceRecoveryArgs -PassThru -Wait -WindowStyle Hidden -RedirectStandardOutput $raceRecoveryStdoutPath -RedirectStandardError $raceRecoveryStderrPath
        }catch{
            $raceRecoveryLaunchError=$_.Exception.Message
        }
        $raceRecoveryExitCode=-1
        if($null -ne $raceRecoveryProcess){$raceRecoveryExitCode=[int]$raceRecoveryProcess.ExitCode}
        $raceRecoveryDiagnostic=$null
        $raceRecoveryDiagnosticReadError=''
        if(Test-Path -LiteralPath $raceRecoveryPath -PathType Leaf){
            try{
                $raceRecoveryDiagnostic=Get-Content -LiteralPath $raceRecoveryPath -Raw -Encoding UTF8|ConvertFrom-Json -ErrorAction Stop
            }catch{
                $raceRecoveryDiagnosticReadError=$_.Exception.Message
            }
        }
        $raceRecoveryStdout=''
        $raceRecoveryStderr=''
        if(Test-Path -LiteralPath $raceRecoveryStdoutPath -PathType Leaf){$raceRecoveryStdout=[string](Get-Content -LiteralPath $raceRecoveryStdoutPath -Raw -Encoding UTF8)}
        if(Test-Path -LiteralPath $raceRecoveryStderrPath -PathType Leaf){$raceRecoveryStderr=[string](Get-Content -LiteralPath $raceRecoveryStderrPath -Raw -Encoding UTF8)}
        Write-Host ('SAME-CONVERSATION RECOVERY CHILD EXIT CODE: '+[string]$raceRecoveryExitCode) -ForegroundColor Yellow
        Write-Host ('SAME-CONVERSATION RECOVERY CHILD DIAGNOSTIC: '+(ConvertTo-Json -InputObject $raceRecoveryDiagnostic -Compress -Depth 12)) -ForegroundColor Yellow
        Write-Host ('SAME-CONVERSATION RECOVERY CHILD DIAGNOSTIC READ ERROR: '+$raceRecoveryDiagnosticReadError) -ForegroundColor Yellow
        Write-Host ('SAME-CONVERSATION RECOVERY CHILD LAUNCH ERROR: '+$raceRecoveryLaunchError) -ForegroundColor Yellow
        Write-Host ('SAME-CONVERSATION RECOVERY CHILD STDOUT: '+$raceRecoveryStdout) -ForegroundColor Yellow
        Write-Host ('SAME-CONVERSATION RECOVERY CHILD STDERR: '+$raceRecoveryStderr) -ForegroundColor Yellow
        Assert-True ($null -ne $raceRecoveryProcess -and $raceRecoveryExitCode -eq 0 -and $null -ne $raceRecoveryDiagnostic) ('Second process completes its same-ConversationId recovery attempt while the first request is paused. ExitCode='+[string]$raceRecoveryExitCode+' Diagnostic='+(ConvertTo-Json -InputObject $raceRecoveryDiagnostic -Compress -Depth 12)+' DiagnosticReadError='+$raceRecoveryDiagnosticReadError+' LaunchError='+$raceRecoveryLaunchError+' Stdout='+$raceRecoveryStdout+' Stderr='+$raceRecoveryStderr)
        $raceRecoveryAttempt=$raceRecoveryDiagnostic
        $raceAfterSecond=Get-Qwen36Conversation -ConversationId $raceConversation.Metadata.ConversationId -BasePath $root
        $raceRejectedBeforeResume=@($raceAfterSecond.Events|Where-Object{$_.EventType -eq 'RequestRejectedBeforeDispatch' -and [string]$_.Data.RequestId -ceq $raceRequestId})
        Assert-True ($raceRecoveryAttempt.Status -eq 'RequestPending' -and -not [bool]$raceRecoveryAttempt.Recovered) 'Concurrent recovery sees the owned live lease and leaves the first request pending.'
        Assert-True ($raceRejectedBeforeResume.Count -eq 0) 'Concurrent recovery cannot write RequestRejectedBeforeDispatch while the first client owns the global admission mutex.'

        [System.IO.File]::WriteAllText($raceReleasePath,'release',(New-Object System.Text.UTF8Encoding($false)))
        if(-not $raceFirstProcess.WaitForExit(15000)){throw 'First same-conversation worker did not finish after release.'}
        Assert-True ($raceFirstProcess.ExitCode -eq 0) 'First same-conversation worker exits after entering dispatch and committing request bytes.'
        $raceFirstResult=Get-Content -LiteralPath $raceReadyPath -Raw -Encoding UTF8|ConvertFrom-Json
        Assert-True ($raceFirstResult.Status -eq 'DispatchedAndAbandoned') 'First request dispatched once after the competing recovery attempt.'

        $raceCrashRecovery=Recover-Qwen36ConversationPendingRequest -ConversationId $raceConversation.Metadata.ConversationId -BasePath $root
        $raceAfterCrash=Get-Qwen36Conversation -ConversationId $raceConversation.Metadata.ConversationId -BasePath $root
        $raceUnknownCount=@($raceAfterCrash.Events|Where-Object{$_.EventType -eq 'RequestOutcomeUnknown' -and [string]$_.Data.RequestId -ceq $raceRequestId}).Count
        $raceRejectedCount=@($raceAfterCrash.Events|Where-Object{$_.EventType -eq 'RequestRejectedBeforeDispatch' -and [string]$_.Data.RequestId -ceq $raceRequestId}).Count
        $raceActiveAfter=Get-Qwen36LeaseActive -BasePath $root
        Assert-True ($raceCrashRecovery.Status -eq 'OutcomeUnknown' -and [bool]$raceCrashRecovery.Recovered -and
            [string]$raceCrashRecovery.RecoveryPhase -ceq 'UnknownReconciledAwaitingNoRetry' -and [bool]$raceCrashRecovery.RecoveryVerified -and
            [string]$raceCrashRecovery.PreviousRequestId -ceq $raceRequestId -and
            [string]$raceCrashRecovery.PreviousConversationId -ceq $raceConversation.Metadata.ConversationId -and
            [string]$raceCrashRecovery.PreviousLeaseId -ceq [string]$raceActiveAfter.LeaseId -and
            [string]$raceCrashRecovery.PreviousDispatchId -ceq [string]$raceActiveAfter.DispatchId -and
            $raceAfterCrash.Metadata.Status -eq 'OutcomeUnknown' -and $raceUnknownCount -eq 1 -and $raceRejectedCount -eq 0 -and
            $raceActiveAfter.Status -eq 'OutcomeUnknown') 'Same-conversation owner exit is verified as Phase A with the exact prior tuple while the global lane stays blocked and the request is never rejected or replayed.'
        Resolve-Qwen36ConversationUnknownOutcome -ConversationId $raceConversation.Metadata.ConversationId -ExpectedRequestId $raceRequestId -Confirmation 'I ACKNOWLEDGE THE PRIOR REQUEST OUTCOME IS UNKNOWN AND WILL NOT RETRY IT' -BasePath $root
        $raceAcknowledged=Get-Qwen36Conversation -ConversationId $raceConversation.Metadata.ConversationId -BasePath $root
        $raceActive=Get-Qwen36LeaseActive -BasePath $root
        Assert-True ($raceAcknowledged.Metadata.Status -eq 'Active' -and $raceActive.Status -eq 'Free') 'The interrupted dispatched request remains explicitly acknowledgeable after the corrected admission sequence.'
        Assert-True (@($raceAcknowledged.Events|Where-Object{$_.EventType -eq 'RequestOutcomeUnknownAcknowledged' -and [string]$_.Data.RequestId -ceq $raceRequestId -and [bool]$_.Data.NoRetry}).Count -eq 1) 'The recovered request receives one exact durable no-retry acknowledgement.'
    }finally{
        if(-not(Test-Path -LiteralPath $raceReleasePath -PathType Leaf)){[System.IO.File]::WriteAllText($raceReleasePath,'release',(New-Object System.Text.UTF8Encoding($false)))}
        if(-not $raceFirstProcess.HasExited){[void]$raceFirstProcess.WaitForExit(15000)}
    }

    # A stale continuation from the former ordering must recheck durable state
    # immediately before dispatch. If recovery has already rejected it, the
    # exact RequestId cannot enter HTTP dispatch even if the global lease is free.
    $staleRaceConversation=New-Qwen36Conversation -BasePath $root
    $staleRaceRequestId='44444444444444448444444444444444'
    $staleReadyPath=Join-Path $root 'stale-request-before-lease.ready.json'
    $staleReleasePath=Join-Path $root 'stale-request-before-lease.release'
    $staleFirstArgs=@('-NoProfile','-ExecutionPolicy','Bypass','-File',$WorkerScript,'-BasePath',$root,'-ConversationId',[string]$staleRaceConversation.Metadata.ConversationId,'-RequestId',$staleRaceRequestId,'-Mode','StalePendingFirst','-ResultPath',$staleReadyPath,'-ReleasePath',$staleReleasePath)
    $staleFirstProcess=Start-Process -FilePath $powerShellExe -ArgumentList $staleFirstArgs -PassThru -WindowStyle Hidden
    try{
        $staleReadyDeadline=[DateTime]::UtcNow.AddSeconds(20)
        while(-not(Test-Path -LiteralPath $staleReadyPath -PathType Leaf) -and -not $staleFirstProcess.HasExited -and [DateTime]::UtcNow -lt $staleReadyDeadline){Start-Sleep -Milliseconds 50}
        Assert-True (Test-Path -LiteralPath $staleReadyPath -PathType Leaf) 'Stale-continuation worker pauses after preparing RequestPending and before lease acquisition.'
        $staleRecoveryPath=Join-Path $root 'stale-request-recovery.json'
        $staleRecoveryArgs=@('-NoProfile','-ExecutionPolicy','Bypass','-File',$WorkerScript,'-BasePath',$root,'-ConversationId',[string]$staleRaceConversation.Metadata.ConversationId,'-RequestId','44444444444444448444444444444445','-Mode','RecoverPending','-ResultPath',$staleRecoveryPath)
        $staleRecoveryProcess=Start-Process -FilePath $powerShellExe -ArgumentList $staleRecoveryArgs -PassThru -Wait -WindowStyle Hidden
        Assert-True ($staleRecoveryProcess.ExitCode -eq 0 -and (Test-Path -LiteralPath $staleRecoveryPath -PathType Leaf)) 'Second process durably recovers the stale pre-lease request.'
        $staleRecovered=Get-Content -LiteralPath $staleRecoveryPath -Raw -Encoding UTF8|ConvertFrom-Json
        $stalePendingAfterRecovery=Get-Qwen36Conversation -ConversationId $staleRaceConversation.Metadata.ConversationId -BasePath $root
        Assert-True ($staleRecovered.Status -eq 'Active' -and @($stalePendingAfterRecovery.Events|Where-Object{$_.EventType -eq 'RequestRejectedBeforeDispatch' -and [string]$_.Data.RequestId -ceq $staleRaceRequestId}).Count -eq 1) 'Recovery writes one durable RequestRejectedBeforeDispatch before the stale client resumes.'
        [System.IO.File]::WriteAllText($staleReleasePath,'release',(New-Object System.Text.UTF8Encoding($false)))
        if(-not $staleFirstProcess.WaitForExit(15000)){throw 'Stale-continuation worker did not finish after release.'}
        Assert-True ($staleFirstProcess.ExitCode -eq 0) 'Stale-continuation worker exits normally after its dispatch guard refuses the request.'
        $staleFirstResult=Get-Content -LiteralPath $staleReadyPath -Raw -Encoding UTF8|ConvertFrom-Json
        $staleLeaseEvents=@(Read-Qwen36EventLog -Path (Get-Qwen36LeasePaths -BasePath $root).EventsPath)
        Assert-True ($staleFirstResult.Status -eq 'DispatchRefusedAfterDurableRejection' -and $staleFirstResult.RejectionCount -eq 1 -and $staleFirstResult.DispatchCount -eq 0) 'A durable pre-dispatch rejection prevents a stale continuation from entering generation dispatch.'
        Assert-True (@($staleLeaseEvents|Where-Object{$_.EventType -eq 'InteractiveDispatchStarted' -and [string]$_.Data.RequestId -ceq $staleRaceRequestId}).Count -eq 0 -and (Get-Qwen36LeaseActive -BasePath $root).Status -eq 'Free') 'The rejected stale request has no global dispatch evidence and releases its test lease.'
    }finally{
        if(-not(Test-Path -LiteralPath $staleReleasePath -PathType Leaf)){[System.IO.File]::WriteAllText($staleReleasePath,'release',(New-Object System.Text.UTF8Encoding($false)))}
        if(-not $staleFirstProcess.HasExited){[void]$staleFirstProcess.WaitForExit(15000)}
    }

    # Owner-supplied incident identity fixture: seven-record conversation history,
    # original chat request, original lease identity and the three duplicate global
    # outcome observations. The test directly exercises source reconciliation without
    # requiring the old PID to exist on the GitHub runner.
    # Explicit admission protocol compatibility: the pinned v0.1.2/v0.1.5
    # five-field prepared/pending-before-lease shape, markerless accepted v0.1.6,
    # and the new marker-bearing lease-first protocol.
    foreach($protocolCase in @(
        [pscustomobject]@{Name='legacy-prepared-pending-before-lease';Protocol='LegacyPreparedPendingLease'},
        [pscustomobject]@{Name='accepted-v016-markerless-lease-first';Protocol='LeaseFirstMarkerless'},
        [pscustomobject]@{Name='new-marker-bearing-lease-first';Protocol='LeaseFirstMarked'}
    )){
        $fixture=New-Qwen36AdmissionProtocolRecoveryFixture -Name $protocolCase.Name -Protocol $protocolCase.Protocol
        $acquired=@($fixture.LeaseEvents|Where-Object{$_.EventType -eq 'InteractiveLeaseAcquired' -and [string]$_.Data.RequestId -ceq $fixture.RequestId})[0]
        $prepared=@($fixture.Conversation.Events|Where-Object{$_.EventType -eq 'RequestPrepared' -and [string]$_.Data.RequestId -ceq $fixture.RequestId})[0]
        $pending=@($fixture.Conversation.Events|Where-Object{$_.EventType -eq 'ConversationStatusChanged' -and [string]$_.Data.RequestId -ceq $fixture.RequestId -and [string]$_.Data.Status -ceq 'RequestPending'})[0]
        $eventFields=@($acquired.Data.PSObject.Properties|ForEach-Object{[string]$_.Name}|Sort-Object -CaseSensitive)
        $preparedAt=([DateTime]::Parse([string]$prepared.AtUtc,[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::RoundtripKind)).ToUniversalTime()
        $pendingAt=([DateTime]::Parse([string]$pending.AtUtc,[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::RoundtripKind)).ToUniversalTime()
        $activeAcquiredAt=([DateTime]::Parse([string]$fixture.Active.AcquiredAtUtc,[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::RoundtripKind)).ToUniversalTime()
        $acquiredEventAt=([DateTime]::Parse([string]$acquired.AtUtc,[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::RoundtripKind)).ToUniversalTime()
        if($protocolCase.Protocol -ceq 'LegacyPreparedPendingLease'){
            Assert-True (($eventFields -join '|') -ceq 'ConversationId|LeaseId|OwnerPid|PayloadSha256|RequestId' -and
                [int]$prepared.Sequence -lt [int]$pending.Sequence -and
                $preparedAt -lt $pendingAt -and
                $pendingAt -lt $activeAcquiredAt -and
                $activeAcquiredAt -le $acquiredEventAt) 'Legacy fixture has the exact five-field old event shape and complete Prepared < Pending < active acquisition <= acquisition-event chronology.'
        }elseif($protocolCase.Protocol -ceq 'LeaseFirstMarkerless'){
            Assert-True (($eventFields -join '|') -ceq 'ConversationId|LeaseId|OwnerPid|OwnerProcessStartTimeUtc|OwnerThreadId|PayloadSha256|RequestId' -and
                $null -eq $fixture.Active.PSObject.Properties['AdmissionProtocol'] -and
                $activeAcquiredAt -le $acquiredEventAt -and
                $acquiredEventAt -lt $preparedAt -and
                $preparedAt -lt $pendingAt) 'Markerless accepted v0.1.6 fixture has its complete current identity shape and Active acquisition <= acquisition event < Prepared < Pending chronology.'
        }else{
            Assert-True (($eventFields -join '|') -ceq 'AdmissionProtocol|ConversationId|LeaseId|OwnerPid|OwnerProcessStartTimeUtc|OwnerThreadId|PayloadSha256|RequestId' -and
                [string]$fixture.Active.AdmissionProtocol -ceq 'Qwen36LeaseFirstV1' -and
                [string]$acquired.Data.AdmissionProtocol -ceq 'Qwen36LeaseFirstV1' -and
                $activeAcquiredAt -le $acquiredEventAt -and
                $acquiredEventAt -lt $preparedAt -and
                $preparedAt -lt $pendingAt) 'New lease-first fixture persists the discriminator and complete Active acquisition <= acquisition event < Prepared < Pending chronology.'
        }
        $dispatchCountBefore=@($fixture.LeaseEvents|Where-Object{$_.EventType -eq 'InteractiveDispatchStarted' -and [string]$_.Data.RequestId -ceq $fixture.RequestId}).Count
        $bytesCountBefore=@($fixture.LeaseEvents|Where-Object{$_.EventType -eq 'InteractiveRequestBytesCommitted' -and [string]$_.Data.RequestId -ceq $fixture.RequestId}).Count
        $recovery=Complete-Qwen36AbandonedLease -Active (Get-Qwen36LeaseActive -BasePath $fixture.BasePath) -BasePath $fixture.BasePath
        $after=Get-Qwen36Conversation -ConversationId $fixture.ConversationId -BasePath $fixture.BasePath
        $leaseAfter=@(Read-Qwen36EventLog -Path $fixture.LeaseEventsPath)
        Assert-True ($recovery.Status -ceq 'BlockedUnresolved' -and $after.Metadata.Status -ceq 'OutcomeUnknown' -and
            @($after.Events|Where-Object{$_.EventType -eq 'RequestOutcomeUnknown' -and [string]$_.Data.RequestId -ceq $fixture.RequestId}).Count -eq 1) ('Valid '+$protocolCase.Protocol+' record is reconciled by exact request identity.')
        Assert-True (@($leaseAfter|Where-Object{$_.EventType -eq 'InteractiveDispatchStarted' -and [string]$_.Data.RequestId -ceq $fixture.RequestId}).Count -eq $dispatchCountBefore -and
            @($leaseAfter|Where-Object{$_.EventType -eq 'InteractiveRequestBytesCommitted' -and [string]$_.Data.RequestId -ceq $fixture.RequestId}).Count -eq $bytesCountBefore -and
            @($after.Events|Where-Object{$_.EventType -eq 'RequestOutcomeUnknownAcknowledged' -and [string]$_.Data.RequestId -ceq $fixture.RequestId}).Count -eq 0 -and
            @($leaseAfter|Where-Object{$_.EventType -eq 'UnknownOutcomeAcknowledgedWithoutRetry' -and [string]$_.Data.RequestId -ceq $fixture.RequestId}).Count -eq 0) ('Valid '+$protocolCase.Protocol+' recovery does not redispatch or fabricate acknowledgement.')
    }

    $writerBase=Join-Path $root 'AdmissionProtocol-actual-writer-marker'
    $writerConversation=New-Qwen36Conversation -BasePath $writerBase -SystemPrompt 'Actual admission writer marker assertion.'
    $writerRequestId=[Guid]::NewGuid().ToString('N')
    $writerPayload=Get-Qwen36Sha256Text -Text 'actual-writer-admission-protocol-marker'
    $writerAdmission=Enter-Qwen36InteractiveLease -ConversationId $writerConversation.Metadata.ConversationId -RequestId $writerRequestId -PayloadSha256 $writerPayload -BasePath $writerBase
    $writerActive=Get-Qwen36LeaseActive -BasePath $writerBase
    $writerAcquired=@(Read-Qwen36EventLog -Path (Get-Qwen36LeasePaths -BasePath $writerBase).EventsPath|Where-Object{$_.EventType -eq 'InteractiveLeaseAcquired' -and [string]$_.Data.RequestId -ceq $writerRequestId})
    Assert-True ($writerAdmission.Status -ceq 'Admitted' -and [string]$writerActive.AdmissionProtocol -ceq 'Qwen36LeaseFirstV1' -and
        $writerAcquired.Count -eq 1 -and [string]$writerAcquired[0].Data.AdmissionProtocol -ceq 'Qwen36LeaseFirstV1') 'Production lease writer persists the explicit protocol discriminator in active.json and the acquisition event.'
    Complete-Qwen36InteractiveLease -Lease $writerAdmission.Lease -Outcome RejectedBeforeDispatch -Reason 'Admission protocol marker writer test cleanup.'

    $legacyTie=New-Qwen36AdmissionProtocolRecoveryFixture -Name 'legacy-tied-prepared-pending' -Protocol 'LegacyPreparedPendingLease'
    $tiePrepared=@($legacyTie.Conversation.Events|Where-Object{$_.EventType -eq 'RequestPrepared' -and [string]$_.Data.RequestId -ceq $legacyTie.RequestId})[0]
    Set-Qwen36TestJournalEventMutation -Path $legacyTie.ConversationEventsPath -RequestId $legacyTie.RequestId -EventType 'ConversationStatusChanged' -Mutation 'SetTimestamp' -Value ([string]$tiePrepared.AtUtc) -Status 'RequestPending'
    Assert-Qwen36AdmissionRecoveryRejected -Fixture $legacyTie -Label 'a tied legacy Prepared/Pending timestamp'

    $legacyRegression=New-Qwen36AdmissionProtocolRecoveryFixture -Name 'legacy-acquisition-before-pending' -Protocol 'LegacyPreparedPendingLease'
    $regressionPending=@($legacyRegression.Conversation.Events|Where-Object{$_.EventType -eq 'ConversationStatusChanged' -and [string]$_.Data.RequestId -ceq $legacyRegression.RequestId -and [string]$_.Data.Status -ceq 'RequestPending'})[0]
    $pendingTime=[DateTime]::Parse([string]$regressionPending.AtUtc).ToUniversalTime()
    Set-Qwen36TestJournalEventMutation -Path $legacyRegression.LeaseEventsPath -RequestId $legacyRegression.RequestId -EventType 'InteractiveLeaseAcquired' -Mutation 'SetTimestamp' -Value ($pendingTime.AddSeconds(-1).ToString('o'))
    Assert-Qwen36AdmissionRecoveryRejected -Fixture $legacyRegression -Label 'a legacy acquisition timestamp preceding RequestPending'

    $legacyInvalidTime=New-Qwen36AdmissionProtocolRecoveryFixture -Name 'legacy-invalid-acquisition-time' -Protocol 'LegacyPreparedPendingLease'
    Set-Qwen36TestJournalEventMutation -Path $legacyInvalidTime.LeaseEventsPath -RequestId $legacyInvalidTime.RequestId -EventType 'InteractiveLeaseAcquired' -Mutation 'SetTimestamp' -Value 'invalid-time'
    Assert-Qwen36AdmissionRecoveryRejected -Fixture $legacyInvalidTime -Label 'an invalid legacy acquisition timestamp'

    $legacyMissingPending=New-Qwen36AdmissionProtocolRecoveryFixture -Name 'legacy-missing-pending' -Protocol 'LegacyPreparedPendingLease'
    Set-Qwen36TestJournalEventMutation -Path $legacyMissingPending.ConversationEventsPath -RequestId $legacyMissingPending.RequestId -EventType 'ConversationStatusChanged' -Mutation 'RemoveEvent' -Status 'RequestPending'
    Assert-Qwen36AdmissionRecoveryRejected -Fixture $legacyMissingPending -Label 'a legacy record with no RequestPending event'

    $legacyDuplicatePending=New-Qwen36AdmissionProtocolRecoveryFixture -Name 'legacy-duplicate-pending' -Protocol 'LegacyPreparedPendingLease'
    Set-Qwen36TestJournalEventMutation -Path $legacyDuplicatePending.ConversationEventsPath -RequestId $legacyDuplicatePending.RequestId -EventType 'ConversationStatusChanged' -Mutation 'Duplicate' -Status 'RequestPending'
    Assert-Qwen36AdmissionRecoveryRejected -Fixture $legacyDuplicatePending -Label 'duplicate legacy RequestPending events'

    $unknownMarker=New-Qwen36AdmissionProtocolRecoveryFixture -Name 'unknown-admission-marker' -Protocol 'LeaseFirstMarked'
    Set-Qwen36TestActiveField -BasePath $unknownMarker.BasePath -Field 'AdmissionProtocol' -Value 'Qwen36LeaseFirstV99'
    Set-Qwen36TestJournalEventMutation -Path $unknownMarker.LeaseEventsPath -RequestId $unknownMarker.RequestId -EventType 'InteractiveLeaseAcquired' -Mutation 'SetField' -Field 'AdmissionProtocol' -Value 'Qwen36LeaseFirstV99'
    Assert-Qwen36AdmissionRecoveryRejected -Fixture $unknownMarker -Label 'an unknown protocol marker'

    $activeOnlyMarker=New-Qwen36AdmissionProtocolRecoveryFixture -Name 'active-only-admission-marker' -Protocol 'LeaseFirstMarked'
    Set-Qwen36TestJournalEventMutation -Path $activeOnlyMarker.LeaseEventsPath -RequestId $activeOnlyMarker.RequestId -EventType 'InteractiveLeaseAcquired' -Mutation 'RemoveField' -Field 'AdmissionProtocol'
    Assert-Qwen36AdmissionRecoveryRejected -Fixture $activeOnlyMarker -Label 'a marker present only in active.json'

    $eventOnlyMarker=New-Qwen36AdmissionProtocolRecoveryFixture -Name 'event-only-admission-marker' -Protocol 'LeaseFirstMarked'
    Set-Qwen36TestActiveField -BasePath $eventOnlyMarker.BasePath -Field 'AdmissionProtocol' -Remove
    Assert-Qwen36AdmissionRecoveryRejected -Fixture $eventOnlyMarker -Label 'a marker present only in the acquisition event'

    $legacyMixed=New-Qwen36AdmissionProtocolRecoveryFixture -Name 'legacy-mixed-current-field' -Protocol 'LegacyPreparedPendingLease'
    Set-Qwen36TestJournalEventMutation -Path $legacyMixed.LeaseEventsPath -RequestId $legacyMixed.RequestId -EventType 'InteractiveLeaseAcquired' -Mutation 'SetField' -Field 'OwnerThreadId' -Value 17
    Assert-Qwen36AdmissionRecoveryRejected -Fixture $legacyMixed -Label 'a legacy event with an extra current-only field'

    $legacyMissingOwner=New-Qwen36AdmissionProtocolRecoveryFixture -Name 'legacy-missing-owner-pid' -Protocol 'LegacyPreparedPendingLease'
    Set-Qwen36TestJournalEventMutation -Path $legacyMissingOwner.LeaseEventsPath -RequestId $legacyMissingOwner.RequestId -EventType 'InteractiveLeaseAcquired' -Mutation 'RemoveField' -Field 'OwnerPid'
    Assert-Qwen36AdmissionRecoveryRejected -Fixture $legacyMissingOwner -Label 'a legacy acquisition missing OwnerPid'

    $markedMissingThread=New-Qwen36AdmissionProtocolRecoveryFixture -Name 'marked-current-missing-thread' -Protocol 'LeaseFirstMarked'
    Set-Qwen36TestJournalEventMutation -Path $markedMissingThread.LeaseEventsPath -RequestId $markedMissingThread.RequestId -EventType 'InteractiveLeaseAcquired' -Mutation 'RemoveField' -Field 'OwnerThreadId'
    Assert-Qwen36AdmissionRecoveryRejected -Fixture $markedMissingThread -Label 'a marker-bearing current record missing owner-thread identity'

    $currentMissingStart=New-Qwen36AdmissionProtocolRecoveryFixture -Name 'current-missing-process-start' -Protocol 'LeaseFirstMarkerless'
    Set-Qwen36TestJournalEventMutation -Path $currentMissingStart.LeaseEventsPath -RequestId $currentMissingStart.RequestId -EventType 'InteractiveLeaseAcquired' -Mutation 'RemoveField' -Field 'OwnerProcessStartTimeUtc'
    Assert-Qwen36AdmissionRecoveryRejected -Fixture $currentMissingStart -Label 'a current lease-first record missing process-start identity'

    foreach($identityCase in @(
        [pscustomobject]@{Field='RequestId';Value='ffffffffffffffffffffffffffffffff'},
        [pscustomobject]@{Field='ConversationId';Value='eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee'},
        [pscustomobject]@{Field='LeaseId';Value='dddddddddddd4ddd8ddddddddddddddd'},
        [pscustomobject]@{Field='PayloadSha256';Value=('a'*64)},
        [pscustomobject]@{Field='OwnerPid';Value=1234567}
    )){
        $fixture=New-Qwen36AdmissionProtocolRecoveryFixture -Name ('acquisition-mismatch-'+$identityCase.Field) -Protocol 'LeaseFirstMarked'
        Set-Qwen36TestJournalEventMutation -Path $fixture.LeaseEventsPath -RequestId $fixture.RequestId -EventType 'InteractiveLeaseAcquired' -Mutation 'SetField' -Field $identityCase.Field -Value $identityCase.Value
        Assert-Qwen36AdmissionRecoveryRejected -Fixture $fixture -Label ('acquisition '+$identityCase.Field+' mismatch')
    }
    foreach($identityCase in @(
        [pscustomobject]@{Field='RequestId';Value='ffffffffffffffffffffffffffffffff'},
        [pscustomobject]@{Field='ConversationId';Value='eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee'},
        [pscustomobject]@{Field='LeaseId';Value='dddddddddddd4ddd8ddddddddddddddd'},
        [pscustomobject]@{Field='PayloadSha256';Value=('a'*64)},
        [pscustomobject]@{Field='OwnerPid';Value=1234567},
        [pscustomobject]@{Field='OwnerThreadId';Value=99},
        [pscustomobject]@{Field='OwnerProcessStartTimeUtc';Value='2026-01-02T00:00:00.0000000Z'}
    )){
        $fixture=New-Qwen36AdmissionProtocolRecoveryFixture -Name ('active-mismatch-'+$identityCase.Field) -Protocol 'LeaseFirstMarked'
        Set-Qwen36TestActiveField -BasePath $fixture.BasePath -Field $identityCase.Field -Value $identityCase.Value
        Assert-Qwen36AdmissionRecoveryRejected -Fixture $fixture -Label ('active.json '+$identityCase.Field+' mismatch')
    }

    $duplicateAcquire=New-Qwen36AdmissionProtocolRecoveryFixture -Name 'duplicate-acquisition' -Protocol 'LeaseFirstMarked'
    Set-Qwen36TestJournalEventMutation -Path $duplicateAcquire.LeaseEventsPath -RequestId $duplicateAcquire.RequestId -EventType 'InteractiveLeaseAcquired' -Mutation 'Duplicate'
    Assert-Qwen36AdmissionRecoveryRejected -Fixture $duplicateAcquire -Label 'a duplicate acquisition event'

    $wrongDispatch=New-Qwen36AdmissionProtocolRecoveryFixture -Name 'wrong-dispatch-id' -Protocol 'LeaseFirstMarked'
    Set-Qwen36TestJournalEventMutation -Path $wrongDispatch.LeaseEventsPath -RequestId $wrongDispatch.RequestId -EventType 'InteractiveDispatchStarted' -Mutation 'SetField' -Field 'DispatchId' -Value 'bbbbbbbbbbbb4bbb8bbbbbbbbbbbbbbb'
    Assert-Qwen36AdmissionRecoveryRejected -Fixture $wrongDispatch -Label 'a dispatch record with the wrong DispatchId'

    $duplicateDispatch=New-Qwen36AdmissionProtocolRecoveryFixture -Name 'duplicate-dispatch' -Protocol 'LeaseFirstMarked'
    Set-Qwen36TestJournalEventMutation -Path $duplicateDispatch.LeaseEventsPath -RequestId $duplicateDispatch.RequestId -EventType 'InteractiveDispatchStarted' -Mutation 'Duplicate'
    Assert-Qwen36AdmissionRecoveryRejected -Fixture $duplicateDispatch -Label 'duplicate dispatch records'

    $wrongBytes=New-Qwen36AdmissionProtocolRecoveryFixture -Name 'wrong-byte-count' -Protocol 'LeaseFirstMarked'
    Set-Qwen36TestJournalEventMutation -Path $wrongBytes.LeaseEventsPath -RequestId $wrongBytes.RequestId -EventType 'InteractiveRequestBytesCommitted' -Mutation 'SetField' -Field 'ByteCount' -Value 1233
    Assert-Qwen36AdmissionRecoveryRejected -Fixture $wrongBytes -Label 'a mismatched committed-byte count'

    $duplicateBytes=New-Qwen36AdmissionProtocolRecoveryFixture -Name 'duplicate-bytes' -Protocol 'LeaseFirstMarked'
    Set-Qwen36TestJournalEventMutation -Path $duplicateBytes.LeaseEventsPath -RequestId $duplicateBytes.RequestId -EventType 'InteractiveRequestBytesCommitted' -Mutation 'Duplicate'
    Assert-Qwen36AdmissionRecoveryRejected -Fixture $duplicateBytes -Label 'duplicate committed-byte events'

    $missingBytes=New-Qwen36AdmissionProtocolRecoveryFixture -Name 'missing-bytes' -Protocol 'LeaseFirstMarked'
    Set-Qwen36TestJournalEventMutation -Path $missingBytes.LeaseEventsPath -RequestId $missingBytes.RequestId -EventType 'InteractiveRequestBytesCommitted' -Mutation 'RemoveEvent'
    Assert-Qwen36AdmissionRecoveryRejected -Fixture $missingBytes -Label 'positive active bytes without a matching committed-byte event'

    $bytesTie=New-Qwen36AdmissionProtocolRecoveryFixture -Name 'dispatch-bytes-time-tie' -Protocol 'LeaseFirstMarked'
    $dispatchEvent=@(Read-Qwen36EventLog -Path $bytesTie.LeaseEventsPath|Where-Object{$_.EventType -eq 'InteractiveDispatchStarted' -and [string]$_.Data.RequestId -ceq $bytesTie.RequestId})[0]
    Set-Qwen36TestJournalEventMutation -Path $bytesTie.LeaseEventsPath -RequestId $bytesTie.RequestId -EventType 'InteractiveRequestBytesCommitted' -Mutation 'SetTimestamp' -Value ([string]$dispatchEvent.AtUtc)
    Assert-Qwen36AdmissionRecoveryRejected -Fixture $bytesTie -Label 'a tied dispatch/committed-byte timestamp'

    $dispatchSequence=New-Qwen36AdmissionProtocolRecoveryFixture -Name 'dispatch-before-acquisition-sequence' -Protocol 'LeaseFirstMarked'
    Move-Qwen36TestJournalEventBefore -Path $dispatchSequence.LeaseEventsPath -RequestId $dispatchSequence.RequestId -EventType 'InteractiveDispatchStarted' -BeforeEventType 'InteractiveLeaseAcquired'
    Assert-Qwen36AdmissionRecoveryRejected -Fixture $dispatchSequence -Label 'dispatch sequence preceding acquisition despite later timestamp'

    $bytesSequence=New-Qwen36AdmissionProtocolRecoveryFixture -Name 'bytes-before-dispatch-sequence' -Protocol 'LeaseFirstMarked'
    Move-Qwen36TestJournalEventBefore -Path $bytesSequence.LeaseEventsPath -RequestId $bytesSequence.RequestId -EventType 'InteractiveRequestBytesCommitted' -BeforeEventType 'InteractiveDispatchStarted'
    Assert-Qwen36AdmissionRecoveryRejected -Fixture $bytesSequence -Label 'committed-byte sequence preceding dispatch despite later timestamp'

    $terminalConflict=New-Qwen36AdmissionProtocolRecoveryFixture -Name 'terminal-unknown-conflict' -Protocol 'LeaseFirstMarked'
    [void](Add-Qwen36ConversationEvent -ConversationId $terminalConflict.ConversationId -EventType 'RequestOutcomeUnknown' -Data ([ordered]@{RequestId=$terminalConflict.RequestId;Reason='Synthetic unknown.'}) -BasePath $terminalConflict.BasePath)
    [void](Add-Qwen36ConversationEvent -ConversationId $terminalConflict.ConversationId -EventType 'RequestResponseReceived' -Data ([ordered]@{RequestId=$terminalConflict.RequestId;AssistantText='Contradictory durable terminal response.'}) -BasePath $terminalConflict.BasePath)
    Assert-Qwen36AdmissionRecoveryRejected -Fixture $terminalConflict -Label 'contradictory terminal and unknown-outcome events'

    $ackWithoutUnknown=New-Qwen36AdmissionProtocolRecoveryFixture -Name 'ack-without-unknown' -Protocol 'LeaseFirstMarked'
    [void](Add-Qwen36ConversationEvent -ConversationId $ackWithoutUnknown.ConversationId -EventType 'RequestOutcomeUnknownAcknowledged' -Data ([ordered]@{RequestId=$ackWithoutUnknown.RequestId;NoRetry=$true}) -BasePath $ackWithoutUnknown.BasePath)
    Assert-Qwen36AdmissionRecoveryRejected -Fixture $ackWithoutUnknown -Label 'an acknowledgement without a matching unknown-outcome event'

    $dispatchPayload=New-Qwen36AdmissionProtocolRecoveryFixture -Name 'dispatch-payload-mismatch' -Protocol 'LeaseFirstMarked'
    Set-Qwen36TestJournalEventMutation -Path $dispatchPayload.LeaseEventsPath -RequestId $dispatchPayload.RequestId -EventType 'InteractiveDispatchStarted' -Mutation 'SetField' -Field 'PayloadSha256' -Value ('d'*64)
    Assert-Qwen36AdmissionRecoveryRejected -Fixture $dispatchPayload -Label 'a dispatch record with the wrong payload digest'

    $dispatchRoute=New-Qwen36AdmissionProtocolRecoveryFixture -Name 'dispatch-route-mismatch' -Protocol 'LeaseFirstMarked'
    Set-Qwen36TestJournalEventMutation -Path $dispatchRoute.LeaseEventsPath -RequestId $dispatchRoute.RequestId -EventType 'InteractiveDispatchStarted' -Mutation 'SetField' -Field 'Route' -Value '/v1/other'
    Assert-Qwen36AdmissionRecoveryRejected -Fixture $dispatchRoute -Label 'a dispatch record with a non-chat route'

    $bytesDispatch=New-Qwen36AdmissionProtocolRecoveryFixture -Name 'committed-bytes-dispatch-mismatch' -Protocol 'LeaseFirstMarked'
    Set-Qwen36TestJournalEventMutation -Path $bytesDispatch.LeaseEventsPath -RequestId $bytesDispatch.RequestId -EventType 'InteractiveRequestBytesCommitted' -Mutation 'SetField' -Field 'DispatchId' -Value 'bbbbbbbbbbbb4bbb8bbbbbbbbbbbbbbb'
    Assert-Qwen36AdmissionRecoveryRejected -Fixture $bytesDispatch -Label 'committed bytes associated with a different DispatchId'

    $dispatchTie=New-Qwen36AdmissionProtocolRecoveryFixture -Name 'acquisition-dispatch-time-tie' -Protocol 'LeaseFirstMarked'
    $dispatchTieAcquired=@(Read-Qwen36EventLog -Path $dispatchTie.LeaseEventsPath|Where-Object{$_.EventType -eq 'InteractiveLeaseAcquired' -and [string]$_.Data.RequestId -ceq $dispatchTie.RequestId})[0]
    Set-Qwen36TestJournalEventMutation -Path $dispatchTie.LeaseEventsPath -RequestId $dispatchTie.RequestId -EventType 'InteractiveDispatchStarted' -Mutation 'SetTimestamp' -Value ([string]$dispatchTieAcquired.AtUtc)
    Assert-Qwen36AdmissionRecoveryRejected -Fixture $dispatchTie -Label 'a tied acquisition/dispatch timestamp'

    $ackFalse=New-Qwen36AdmissionProtocolRecoveryFixture -Name 'false-no-retry-acknowledgement' -Protocol 'LeaseFirstMarked'
    [void](Add-Qwen36ConversationEvent -ConversationId $ackFalse.ConversationId -EventType 'RequestOutcomeUnknown' -Data ([ordered]@{RequestId=$ackFalse.RequestId;Reason='Synthetic unknown before malformed acknowledgement.'}) -BasePath $ackFalse.BasePath)
    [void](Add-Qwen36ConversationEvent -ConversationId $ackFalse.ConversationId -EventType 'RequestOutcomeUnknownAcknowledged' -Data ([ordered]@{RequestId=$ackFalse.RequestId;NoRetry=$false}) -BasePath $ackFalse.BasePath)
    Assert-Qwen36AdmissionRecoveryRejected -Fixture $ackFalse -Label 'a conversation acknowledgement without Boolean true NoRetry'

    $terminalAckConflict=New-Qwen36AdmissionProtocolRecoveryFixture -Name 'terminal-ack-conflict' -Protocol 'LeaseFirstMarked'
    [void](Add-Qwen36ConversationEvent -ConversationId $terminalAckConflict.ConversationId -EventType 'RequestOutcomeUnknown' -Data ([ordered]@{RequestId=$terminalAckConflict.RequestId;Reason='Synthetic unknown.'}) -BasePath $terminalAckConflict.BasePath)
    [void](Add-Qwen36ConversationEvent -ConversationId $terminalAckConflict.ConversationId -EventType 'RequestOutcomeUnknownAcknowledged' -Data ([ordered]@{RequestId=$terminalAckConflict.RequestId;NoRetry=$true}) -BasePath $terminalAckConflict.BasePath)
    [void](Add-Qwen36ConversationEvent -ConversationId $terminalAckConflict.ConversationId -EventType 'RequestTerminalFailure' -Data ([ordered]@{RequestId=$terminalAckConflict.RequestId;Reason='Contradictory terminal failure.'}) -BasePath $terminalAckConflict.BasePath)
    Assert-Qwen36AdmissionRecoveryRejected -Fixture $terminalAckConflict -Label 'a terminal result contradicting unknown and acknowledged outcome evidence'

    foreach($blockedCase in @(
        [pscustomobject]@{Name='blocked-unresolved';OwnerPid=2000000000;Corrupt=$true;Expected='BlockedUnresolved'},
        [pscustomobject]@{Name='blocked-live-owner';OwnerPid=$PID;Corrupt=$false;Expected='Blocked'}
    )){
        $blocked=New-Qwen36AdmissionProtocolRecoveryFixture -Name ('pending-caller-'+$blockedCase.Name) -Protocol 'LeaseFirstMarked' -OwnerPid ([int]$blockedCase.OwnerPid)
        if($blockedCase.Corrupt){
            Set-Qwen36TestJournalEventMutation -Path $blocked.LeaseEventsPath -RequestId $blocked.RequestId -EventType 'InteractiveLeaseAcquired' -Mutation 'SetField' -Field 'PayloadSha256' -Value ('c'*64)
        }
        $other=New-Qwen36Conversation -BasePath $blocked.BasePath -SystemPrompt 'Unrelated pending request must remain byte-for-byte unchanged.'
        $otherRequest=[Guid]::NewGuid().ToString('N')
        $otherHash=Get-Qwen36Sha256Text -Text ('unrelated-pending-'+$otherRequest)
        [void](Add-Qwen36ConversationEvent -ConversationId $other.Metadata.ConversationId -EventType 'RequestPrepared' -Data ([ordered]@{
            RequestId=$otherRequest;UserText='Unrelated request.';RequestSha256=$otherHash
        }) -BasePath $blocked.BasePath)
        Set-Qwen36ConversationStatus -ConversationId $other.Metadata.ConversationId -Status 'RequestPending' -Reason 'Synthetic pending request blocked by global lease.' -RequestId $otherRequest -BasePath $blocked.BasePath
        $otherDirectory=Get-Qwen36ConversationDirectory -ConversationId $other.Metadata.ConversationId -BasePath $blocked.BasePath
        $otherMetadataPath=Join-Path $otherDirectory 'conversation.json'
        $otherEventsPath=Join-Path $otherDirectory 'events.jsonl'
        $priorMetadataPath=Join-Path (Get-Qwen36ConversationDirectory -ConversationId $blocked.ConversationId -BasePath $blocked.BasePath) 'conversation.json'
        $snapshots=@(
            [IO.File]::ReadAllText($otherMetadataPath),
            [IO.File]::ReadAllText($otherEventsPath),
            [IO.File]::ReadAllText($priorMetadataPath),
            [IO.File]::ReadAllText($blocked.ConversationEventsPath),
            [IO.File]::ReadAllText($blocked.ActivePath),
            [IO.File]::ReadAllText($blocked.LeaseEventsPath)
        )
        $result=Recover-Qwen36ConversationPendingRequest -ConversationId $other.Metadata.ConversationId -BasePath $blocked.BasePath
        Assert-True ([string]$result.Status -ceq $blockedCase.Expected) ('Pending recovery caller propagates '+$blockedCase.Expected+' immediately.')
        Assert-True ($snapshots[0] -ceq [IO.File]::ReadAllText($otherMetadataPath) -and
            $snapshots[1] -ceq [IO.File]::ReadAllText($otherEventsPath) -and
            $snapshots[2] -ceq [IO.File]::ReadAllText($priorMetadataPath) -and
            $snapshots[3] -ceq [IO.File]::ReadAllText($blocked.ConversationEventsPath)) ('Pending recovery '+$blockedCase.Name+' makes no local conversation event or metadata changes.')
        Assert-True ($snapshots[4] -ceq [IO.File]::ReadAllText($blocked.ActivePath) -and
            $snapshots[5] -ceq [IO.File]::ReadAllText($blocked.LeaseEventsPath)) ('Pending recovery '+$blockedCase.Name+' does not mutate, acknowledge or release the global lease.')
    }

    $incidentConversationId='b1873b4f25db4176835b06c98f5abcf8'
    $incidentRequestId='911f413bd7ce4892acd81b21b0615324'
    $incidentLeaseId='73dd75f8706b4ac5bfd8ace95a214e5c'
    $incidentDispatchId='c651178a532445f8b1271bfa6eacf8a3'
    $incidentPayloadSha='87159465ced796700b008b659498ce1a57bad36d0e075b8aa8f2ef0a08f064da'
    $incidentConversationDirectory=Get-Qwen36ConversationDirectory -ConversationId $incidentConversationId -BasePath $root
    New-Item -ItemType Directory -Path $incidentConversationDirectory -Force|Out-Null
    $incidentMetadata=[pscustomobject]@{
        SchemaVersion=1
        ConversationId=$incidentConversationId
        Status='RequestPending'
        ModelId='Qwen3.6-35B-A3B-UD-Q2_K_XL'
        RuntimeId='RustingStrata-1.8.9-Vulkan'
        ContextTokens=65536
        ContextProfileId='CTX65536'
        ContextProfileStatus='VeryDeepExperimental'
        SystemPrompt='Ordinary local assistant system prompt; synthetic incident fixture.'
        CreatedAtUtc='2026-12-30T18:31:17.8200756Z'
        UpdatedAtUtc='2026-12-30T18:36:54.0238286Z'
        LastRequestId=$incidentRequestId
        StatusReason='Request prepared; waiting for the experimental interactive generation lease.'
    }
    $incidentMetadataPath=Join-Path $incidentConversationDirectory 'conversation.json'
    $incidentEventsPath=Join-Path $incidentConversationDirectory 'events.jsonl'
    Write-Qwen36AtomicJson -Path $incidentMetadataPath -Value $incidentMetadata
    $priorSuccessfulRequestId='bd61971c880b42a09d92aaca6ab2a866'
    $priorSuccessfulRequestSha='19811ca2483d6fc25a001ab549dc38ca6edf85754093ce951ee1a29c0ed29bbe'
    [void](Write-Qwen36AppendOnlyEvent -Path $incidentEventsPath -EventType 'ConversationCreated' -Data ([ordered]@{
        ConversationId=$incidentConversationId;ModelId='Qwen3.6-35B-A3B-UD-Q2_K_XL';RuntimeId='RustingStrata-1.8.9-Vulkan';ContextTokens=65536;ContextProfileId='CTX65536'
    }))
    [void](Write-Qwen36AppendOnlyEvent -Path $incidentEventsPath -EventType 'RequestPrepared' -Data ([ordered]@{
        RequestId=$priorSuccessfulRequestId;UserText='Synthetic representation of earlier successful chat request.'
        RequestSha256=$priorSuccessfulRequestSha;InputTokens=1701;RequestedOutputTokens=32768;EffectiveOutputTokens=32768
        ThinkingBudgetTokens=16384;ContextTokens=65536;ContextProfileId='CTX65536'
    }))
    [void](Write-Qwen36AppendOnlyEvent -Path $incidentEventsPath -EventType 'ConversationStatusChanged' -Data ([ordered]@{
        Status='RequestPending';Reason='Earlier request prepared.';RequestId=$priorSuccessfulRequestId
    }))
    [void](Write-Qwen36AppendOnlyEvent -Path $incidentEventsPath -EventType 'RequestResponseReceived' -Data ([ordered]@{
        RequestId=$priorSuccessfulRequestId;UserText='Synthetic representation of earlier successful chat request.'
        AssistantText='Synthetic durable visible response for the earlier request.'
        HttpStatus=200;ResponseSha256='e9e3073ed2bf0495c73794fe4e1d50a57a85855ea9862be6441fe01fb0ad913e'
        FinishReason='stop';PromptCountParityPassed=$true;CompletionTokens=5703
    }))
    [void](Write-Qwen36AppendOnlyEvent -Path $incidentEventsPath -EventType 'ConversationStatusChanged' -Data ([ordered]@{
        Status='Active';Reason='Earlier request completed.';RequestId=$priorSuccessfulRequestId
    }))
    [void](Write-Qwen36AppendOnlyEvent -Path $incidentEventsPath -EventType 'RequestPrepared' -Data ([ordered]@{
        RequestId=$incidentRequestId;UserText='0';RequestSha256=$incidentPayloadSha;InputTokens=2542
        RequestedOutputTokens=32768;EffectiveOutputTokens=32768;ThinkingBudgetTokens=16384
        ContextTokens=65536;ContextProfileId='CTX65536'
    }))
    [void](Write-Qwen36AppendOnlyEvent -Path $incidentEventsPath -EventType 'ConversationStatusChanged' -Data ([ordered]@{
        Status='RequestPending';Reason='Request prepared; waiting for the experimental interactive generation lease.';RequestId=$incidentRequestId
    }))
    $incidentLeaseAcquiredAtUtc=[DateTime]::UtcNow.ToString('o')
    [void](Write-Qwen36LeaseEvent -BasePath $root -EventType 'InteractiveLeaseAcquired' -Data ([ordered]@{
        LeaseId=$incidentLeaseId;RequestId=$incidentRequestId;ConversationId=$incidentConversationId
        PayloadSha256=$incidentPayloadSha;OwnerPid=14280
    }))
    [void](Write-Qwen36LeaseEvent -BasePath $root -EventType 'InteractiveDispatchStarted' -Data ([ordered]@{
        RequestId=$incidentRequestId;ConversationId=$incidentConversationId;DispatchId=$incidentDispatchId
        Route='/v1/chat/completions';PayloadSha256=$incidentPayloadSha
    }))
    [void](Write-Qwen36LeaseEvent -BasePath $root -EventType 'InteractiveRequestBytesCommitted' -Data ([ordered]@{
        RequestId=$incidentRequestId;DispatchId=$incidentDispatchId;ByteCount=12415
    }))
    $incidentAcquired=@(Read-Qwen36EventLog -Path (Get-Qwen36LeasePaths -BasePath $root).EventsPath|Where-Object{$_.EventType -eq 'InteractiveLeaseAcquired' -and [string]$_.Data.RequestId -ceq $incidentRequestId})[0]
    $incidentPrepared=@(Read-Qwen36EventLog -Path $incidentEventsPath|Where-Object{$_.EventType -eq 'RequestPrepared' -and [string]$_.Data.RequestId -ceq $incidentRequestId})[0]
    $incidentPending=@(Read-Qwen36EventLog -Path $incidentEventsPath|Where-Object{$_.EventType -eq 'ConversationStatusChanged' -and [string]$_.Data.RequestId -ceq $incidentRequestId -and [string]$_.Data.Status -ceq 'RequestPending'})[0]
    $incidentAcquiredFields=@($incidentAcquired.Data.PSObject.Properties|ForEach-Object{[string]$_.Name}|Sort-Object -CaseSensitive)
    Assert-True (($incidentAcquiredFields -join '|') -ceq 'ConversationId|LeaseId|OwnerPid|PayloadSha256|RequestId' -and
        [int]$incidentPrepared.Sequence -lt [int]$incidentPending.Sequence -and
        [DateTime]::Parse([string]$incidentPrepared.AtUtc) -lt [DateTime]::Parse([string]$incidentPending.AtUtc) -and
        [DateTime]::Parse([string]$incidentPending.AtUtc) -lt [DateTime]::Parse([string]$incidentLeaseAcquiredAtUtc) -and
        [DateTime]::Parse([string]$incidentLeaseAcquiredAtUtc) -le [DateTime]::Parse([string]$incidentAcquired.AtUtc)) 'The pinned incident reproduction now uses the exact legacy five-field acquisition schema and Prepared/Pending-before-lease chronology.'
    $incidentUnknownReason='The lease owner exited after entering HTTP dispatch without durable terminal response evidence.'
    foreach($duplicateNumber in 1..3){
        [void](Write-Qwen36LeaseEvent -BasePath $root -EventType 'LeaseOutcomeUnknownAfterOwnerExit' -Data ([ordered]@{
            RequestId=$incidentRequestId;ConversationId=$incidentConversationId;Reason=$incidentUnknownReason
        }))
    }
    $incidentActive=[pscustomobject]@{
        SchemaVersion=1;Status='OutcomeUnknown';LeaseId=$incidentLeaseId;RequestId=$incidentRequestId
        ConversationId=$incidentConversationId;PayloadSha256=$incidentPayloadSha;OwnerPid=14280;OwnerThreadId=16
        AcquiredAtUtc=$incidentLeaseAcquiredAtUtc;UpdatedAtUtc='2026-12-31T00:51:52.6276868Z'
        DispatchId=$incidentDispatchId;RequestBytesCommitted=12415;Outcome='OutcomeUnknown'
        ResponseSha256='';HttpStatus=0;Reason=$incidentUnknownReason;TerminalAtUtc=''
    }
    Set-Qwen36LeaseActive -State $incidentActive -BasePath $root
    $incidentRecovery=Complete-Qwen36AbandonedLease -Active (Get-Qwen36LeaseActive -BasePath $root) -BasePath $root
    $incidentConversationAfter=Get-Qwen36Conversation -ConversationId $incidentConversationId -BasePath $root
    $incidentLeaseEvents=@(Read-Qwen36EventLog -Path (Get-Qwen36LeasePaths -BasePath $root).EventsPath)
    Assert-True ($incidentRecovery.Status -eq 'BlockedUnresolved' -and $incidentConversationAfter.Metadata.Status -eq 'OutcomeUnknown' -and $incidentConversationAfter.Metadata.LastRequestId -ceq $incidentRequestId) 'Owner-supplied original ordinary-chat request is reconciled by its exact RequestId and ConversationId.'
    Assert-True (@($incidentConversationAfter.Events|Where-Object{$_.EventType -eq 'RequestResponseReceived' -and [string]$_.Data.RequestId -ceq $priorSuccessfulRequestId}).Count -eq 1 -and @($incidentConversationAfter.Events|Where-Object{$_.EventType -eq 'RequestResponseReceived' -and [string]$_.Data.RequestId -ceq $incidentRequestId}).Count -eq 0) 'The earlier bd619... terminal response is not misattributed to the later 911f... unresolved request.'
    Assert-True (@($incidentConversationAfter.Events|Where-Object{$_.EventType -eq 'RequestOutcomeUnknown' -and [string]$_.Data.RequestId -ceq $incidentRequestId}).Count -eq 1) 'Incident recovery appends exactly one RequestOutcomeUnknown to the original conversation.'
    Assert-True (@($incidentLeaseEvents|Where-Object{$_.EventType -eq 'LeaseOutcomeUnknownAfterOwnerExit' -and [string]$_.Data.RequestId -ceq $incidentRequestId}).Count -eq 3) 'Incident recovery preserves the three historical global unknown observations without appending a fourth.'
    Assert-True ([string](Get-Qwen36LeaseActive -BasePath $root).RequestId -ceq $incidentRequestId -and [string](Get-Qwen36LeaseActive -BasePath $root).LeaseId -ceq $incidentLeaseId) 'Incident recovery preserves the exact original global lease identity.'
    Resolve-Qwen36ConversationUnknownOutcome -ConversationId $incidentConversationId -ExpectedRequestId $incidentRequestId -Confirmation 'I ACKNOWLEDGE THE PRIOR REQUEST OUTCOME IS UNKNOWN AND WILL NOT RETRY IT' -BasePath $root
    $incidentAcknowledged=Get-Qwen36Conversation -ConversationId $incidentConversationId -BasePath $root
    Assert-True ($incidentAcknowledged.Metadata.Status -eq 'Active' -and (Get-Qwen36LeaseActive -BasePath $root).Status -eq 'Free') 'Incident no-retry acknowledgement finalizes the exact conversation before releasing the global lease.'

    # Process exit after dispatch is unresolved and blocks the next participating client.
    $unknown=New-Qwen36Conversation -BasePath $root
    $unknownRequestId='22222222222242228222222222222222'
    $unknownWorker=Invoke-LeaseWorker -ConversationId $unknown.Metadata.ConversationId -RequestId $unknownRequestId -Mode 'AbandonAfterDispatch'
    Assert-True ($unknownWorker.Status -eq 'Admitted') 'Crash worker acquired lease before dispatch.'
    $blocked=Enter-Qwen36InteractiveLease -ConversationId $unknown.Metadata.ConversationId -RequestId 'must-not-enter' -PayloadSha256 ('c'*64) -BasePath $root
    Assert-True ($blocked.Status -eq 'BlockedUnresolved') 'Abandoned post-dispatch lease becomes OutcomeUnknown and blocks generation.'
    $active=Get-Qwen36LeaseActive -BasePath $root
    Assert-True ($active.Status -eq 'OutcomeUnknown' -and $active.RequestId -eq $unknownRequestId) 'Unresolved request identity remains durable.'
    $unknownConversationAfter=Get-Qwen36Conversation -ConversationId $unknown.Metadata.ConversationId -BasePath $root
    Assert-True ($unknownConversationAfter.Metadata.Status -eq 'OutcomeUnknown' -and $unknownConversationAfter.Metadata.LastRequestId -eq $unknownRequestId) 'Abandoned post-dispatch recovery reconciles the exact prior conversation.'
    Assert-True (@($unknownConversationAfter.Events|Where-Object{$_.EventType -eq 'RequestOutcomeUnknown' -and [string]$_.Data.RequestId -ceq $unknownRequestId}).Count -eq 1) 'The exact prior conversation receives one durable RequestOutcomeUnknown event.'
    $unknownArchivePath=Join-Path (Get-Qwen36LeasePaths -BasePath $root).ArchivePath ($unknownRequestId+'.unknown.json')
    $unknownArchiveRecord=$null
    if(Test-Path -LiteralPath $unknownArchivePath -PathType Leaf){$unknownArchiveRecord=Get-Content -LiteralPath $unknownArchivePath -Raw -Encoding UTF8|ConvertFrom-Json}
    Assert-True ($null -ne $unknownArchiveRecord -and [string]$unknownArchiveRecord.RequestId -ceq $unknownRequestId -and [string]$unknownArchiveRecord.LeaseId -ceq [string]$active.LeaseId -and [string]$unknownArchiveRecord.DispatchId -ceq [string]$active.DispatchId) 'Automatic owner-exit recovery archives the exact unknown lease before a newer request can take ownership.'

    [void](Recover-Qwen36AbandonedInteractiveLease -BasePath $root)
    [void](Recover-Qwen36AbandonedInteractiveLease -BasePath $root)
    $unknownLeaseEvents=@(Read-Qwen36EventLog -Path (Get-Qwen36LeasePaths -BasePath $root).EventsPath)
    Assert-True (@($unknownLeaseEvents|Where-Object{$_.EventType -eq 'LeaseOutcomeUnknownAfterOwnerExit' -and [string]$_.Data.RequestId -ceq $unknownRequestId}).Count -eq 1) 'Repeated recovery does not append duplicate global unknown-outcome events.'
    $unknownConversationAfter=Get-Qwen36Conversation -ConversationId $unknown.Metadata.ConversationId -BasePath $root
    Assert-True (@($unknownConversationAfter.Events|Where-Object{$_.EventType -eq 'RequestOutcomeUnknown' -and [string]$_.Data.RequestId -ceq $unknownRequestId}).Count -eq 1) 'Repeated recovery does not append duplicate conversation unknown-outcome events.'

    # The next unrelated client is rejected before generation dispatch and carries the
    # blocking lease identity separately from its own RequestId.
    $foreignConversation=New-Qwen36Conversation -BasePath $root
    $script:foreignGenerationDispatches=0
    $foreignTransport={
        param($Uri,$RequestJson,$OnBytesCommitted)
        $script:foreignGenerationDispatches++
        throw 'A new request blocked by an unresolved prior lease must not reach generation transport.'
    }
    Assert-Throws {
        Send-Qwen36ConversationTurn -ConversationId $foreignConversation.Metadata.ConversationId -UserText 'Separate triggering client request.' -StatePath 'synthetic-runtime-state.json' -ApiBaseUri 'http://127.0.0.1:8081' -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -BasePath $root -RuntimeValidator $runtimeValidator -CountTokenProvider $countProvider -CompletionTransport $foreignTransport
    } 'A new unrelated chat request is refused while the old lease remains unresolved.'
    $foreignAfter=Get-Qwen36Conversation -ConversationId $foreignConversation.Metadata.ConversationId -BasePath $root
    $foreignRejected=@($foreignAfter.Events|Where-Object{$_.EventType -eq 'RequestRejectedBeforeDispatch' -and [string]$_.Data.RequestId -ceq [string]$foreignAfter.Metadata.LastRequestId})
    Assert-True ($script:foreignGenerationDispatches -eq 0 -and $foreignAfter.Metadata.Status -eq 'Active' -and $foreignRejected.Count -eq 1) 'The new request is durably rejected before dispatch and never sent to generation.'
    Assert-True ([string]$foreignRejected[0].Data.BlockingLease.RequestId -ceq $unknownRequestId -and [string]$foreignRejected[0].Data.BlockingLease.ConversationId -ceq $unknown.Metadata.ConversationId -and [string]$foreignRejected[0].Data.RequestId -cne $unknownRequestId) 'The triggering request and blocking prior lease identity remain distinct.'
    Assert-True ((Get-Qwen36LeaseActive -BasePath $root).RequestId -ceq $unknownRequestId) 'A rejected triggering request cannot overwrite the original global lease identity.'

    # Process identity distinguishes the exact owner from a reused PID and legacy
    # records whose live PID cannot be correlated to a process-start timestamp.
    $currentProcess=[System.Diagnostics.Process]::GetCurrentProcess()
    try{$currentStart=$currentProcess.StartTime.ToUniversalTime().ToString('o')}finally{$currentProcess.Dispose()}
    $sameOwner=[pscustomobject]@{OwnerPid=$PID;OwnerProcessStartTimeUtc=$currentStart}
    $reusedOwner=[pscustomobject]@{OwnerPid=$PID;OwnerProcessStartTimeUtc='2000-01-01T00:00:00.0000000Z'}
    $legacyOwner=[pscustomobject]@{OwnerPid=$PID}
    Assert-True ((Get-Qwen36LeaseOwnerState -Active $sameOwner).State -ceq 'Running') 'Matching PID and process-start timestamp identify the original live owner.'
    Assert-True ((Get-Qwen36LeaseOwnerState -Active $reusedOwner).State -ceq 'PidReused') 'A live PID with a different process-start timestamp is identified as PID reuse.'
    Assert-True ((Get-Qwen36LeaseOwnerState -Active $legacyOwner).State -ceq 'IdentityUnavailable') 'A legacy live PID without process-start identity fails closed.'

    # The mutex owner thread can die while its PowerShell process remains alive.
    # The original AbandonedMutexException must survive Enter's release/reacquire
    # handoff and remain bound to the exact persisted owner/lease identity.
    $abandonedThreadFixture=$null
    try{
        $abandonedMutexName=[string](Get-Qwen36LeasePaths -BasePath $root).MutexName
        $abandonedOwnerThreadId=Invoke-Qwen36TestAbandonedMutexOwnerThread -MutexName $abandonedMutexName
        $abandonedThreadFixture=New-Qwen36AdmissionProtocolRecoveryFixture -Name 'same-process-abandoned-owner-thread' -Protocol 'LeaseFirstMarked' -OwnerPid $PID -OwnerThreadId $abandonedOwnerThreadId
        $abandonedOwnerState=Get-Qwen36LeaseOwnerState -Active $abandonedThreadFixture.Active
        Assert-True ($abandonedOwnerThreadId -ne [Threading.Thread]::CurrentThread.ManagedThreadId -and
            -not [LocalAIQwen36AbandonedMutexThreadFixture]::OwnerThread.IsAlive -and
            [int]$abandonedThreadFixture.Active.OwnerPid -eq $PID -and
            [string]$abandonedThreadFixture.Active.OwnerProcessStartTimeUtc -ceq $currentStart -and
            [string]$abandonedOwnerState.State -ceq 'Running') 'Fixture has a terminated mutex-owning thread but the exact recorded PowerShell process instance is still running.'

        $abandonedTrigger=New-Qwen36Conversation -BasePath $abandonedThreadFixture.BasePath -SystemPrompt 'Trigger admission must recover an abandoned owner thread.'
        $abandonedTriggerRequest=[Guid]::NewGuid().ToString('N')
        $abandonedAdmission=Enter-Qwen36InteractiveLease -ConversationId $abandonedTrigger.Metadata.ConversationId -RequestId $abandonedTriggerRequest -PayloadSha256 (Get-Qwen36Sha256Text -Text 'abandoned-thread-trigger') -BasePath $abandonedThreadFixture.BasePath
        $abandonedActiveAfter=Get-Qwen36LeaseActive -BasePath $abandonedThreadFixture.BasePath
        $abandonedConversationAfter=Get-Qwen36Conversation -ConversationId $abandonedThreadFixture.ConversationId -BasePath $abandonedThreadFixture.BasePath
        Assert-True ($abandonedAdmission.Status -ceq 'BlockedUnresolved' -and
            [string]$abandonedAdmission.RecoveryPhase -ceq 'UnknownReconciledAwaitingNoRetry' -and
            [bool]$abandonedAdmission.RecoveryVerified -and
            [string]$abandonedActiveAfter.Status -ceq 'OutcomeUnknown' -and
            [string]$abandonedActiveAfter.RequestId -ceq $abandonedThreadFixture.RequestId) 'Real admission recovery preserves the original abandoned-mutex signal after reacquisition instead of returning OwnerStillActive.'
        Assert-True (@($abandonedConversationAfter.Events|Where-Object{
            $_.EventType -eq 'RequestOutcomeUnknown' -and [string]$_.Data.RequestId -ceq $abandonedThreadFixture.RequestId
        }).Count -eq 1 -and
            [string]$abandonedConversationAfter.Metadata.Status -ceq 'OutcomeUnknown') 'Same-process abandoned-thread recovery reconciles exactly the prior conversation/request once.'

        # The wrapper must reject stale abandonment evidence if a different lease
        # identity is present when it reacquires the mutex.
        $staleEvidenceFixture=New-Qwen36AdmissionProtocolRecoveryFixture -Name 'abandoned-evidence-stale-tuple' -Protocol 'LeaseFirstMarked'
        $staleExpected=Get-Qwen36LeaseIdentitySummary -Active $staleEvidenceFixture.Active
        $staleCurrent=Get-Qwen36LeaseActive -BasePath $staleEvidenceFixture.BasePath
        $staleCurrent.LeaseId=[Guid]::NewGuid().ToString('N')
        Set-Qwen36LeaseActive -State $staleCurrent -BasePath $staleEvidenceFixture.BasePath
        $staleActiveBefore=[IO.File]::ReadAllText((Get-Qwen36LeasePaths -BasePath $staleEvidenceFixture.BasePath).ActivePath)
        $staleEventsBefore=[IO.File]::ReadAllText((Get-Qwen36LeasePaths -BasePath $staleEvidenceFixture.BasePath).EventsPath)
        $staleEvidenceResult=Recover-Qwen36AbandonedInteractiveLease -BasePath $staleEvidenceFixture.BasePath -PriorMutexWasAbandoned -ExpectedLeaseIdentity $staleExpected
        Assert-True ($staleEvidenceResult.Status -ceq 'Blocked' -and
            [string]$staleEvidenceResult.RecoveryPhase -ceq 'LeaseIdentityChangedBeforeRecovery' -and
            [IO.File]::ReadAllText((Get-Qwen36LeasePaths -BasePath $staleEvidenceFixture.BasePath).ActivePath) -ceq $staleActiveBefore -and
            [IO.File]::ReadAllText((Get-Qwen36LeasePaths -BasePath $staleEvidenceFixture.BasePath).EventsPath) -ceq $staleEventsBefore) 'Recovery refuses stale abandonment evidence when the persisted active lease tuple has changed.'
    }finally{
        if($null -ne $abandonedThreadFixture){
            $cleanupActive=Get-Qwen36LeaseActive -BasePath $abandonedThreadFixture.BasePath
            if([string]$cleanupActive.Status -ne 'Free'){
                $cleanupActive.Status='Free';$cleanupActive.Outcome='SyntheticTestCleanup'
                Set-Qwen36LeaseActive -State $cleanupActive -BasePath $abandonedThreadFixture.BasePath
            }
        }
        Close-Qwen36TestAbandonedMutexOwnerThread
    }

    # The acknowledgement control presents the exact global identity and requires
    # the operator to select that RequestId before entering the no-retry phrase.
    $script:menuInputQueue=New-Object System.Collections.Queue
    $script:menuInputQueue.Enqueue($unknownRequestId)
    $script:menuInputQueue.Enqueue('I ACKNOWLEDGE THE PRIOR REQUEST OUTCOME IS UNKNOWN AND WILL NOT RETRY IT')
    function Read-Host {param([string]$Prompt) if($script:menuInputQueue.Count -eq 0){throw 'Unexpected no-retry acknowledgement prompt.'};return [string]$script:menuInputQueue.Dequeue()}
    function Write-Host {param([AllowNull()][object]$Object,[ConsoleColor]$ForegroundColor,[switch]$NoNewline)}
    $menuAck=Invoke-Qwen36InteractiveLeaseAcknowledgement -BasePath $root
    Remove-Item Function:\Read-Host -ErrorAction SilentlyContinue
    Remove-Item Function:\Write-Host -ErrorAction SilentlyContinue
    Assert-True ($menuAck -and (Get-Qwen36LeaseActive -BasePath $root).Status -eq 'Free') 'Chat menu no-retry route releases the lane only after exact identity-bound durable acknowledgement.'
    $acknowledgedConversation=Get-Qwen36Conversation -ConversationId $unknown.Metadata.ConversationId -BasePath $root
    Assert-True ($acknowledgedConversation.Metadata.Status -eq 'Active' -and @($acknowledgedConversation.Events|Where-Object{$_.EventType -eq 'RequestOutcomeUnknownAcknowledged' -and [string]$_.Data.RequestId -ceq $unknownRequestId -and [bool]$_.Data.NoRetry}).Count -eq 1) 'Menu acknowledgement is durable in the original conversation journal before new requests are admitted.'
    $resolved=Enter-Qwen36InteractiveLease -ConversationId $unknown.Metadata.ConversationId -RequestId 'new-after-ack' -PayloadSha256 ('d'*64) -BasePath $root
    Assert-True ($resolved.Status -eq 'Admitted') 'Explicit no-retry acknowledgement reopens the generation lane.'
    Complete-Qwen36InteractiveLease -Lease $resolved.Lease -Outcome RejectedBeforeDispatch -Reason 'Synthetic unknown-outcome recovery cleanup.'

    # Recovery must fail closed when the prior conversation journal is corrupt or missing.
    $corruptConversation=New-Qwen36Conversation -BasePath $root
    $corruptRequestId=[Guid]::NewGuid().ToString('N')
    $corruptWorker=Invoke-LeaseWorker -ConversationId $corruptConversation.Metadata.ConversationId -RequestId $corruptRequestId -Mode 'AbandonAfterDispatch'
    Assert-True ($corruptWorker.Status -eq 'Admitted') 'Corrupt-journal worker acquired and dispatched its synthetic prepared request.'
    $corruptRaw=[IO.File]::ReadAllText($corruptConversation.EventsPath)
    $corruptRaw=$corruptRaw.Replace($corruptRequestId,'ffffffffffffffffffffffffffffffff')
    [IO.File]::WriteAllText($corruptConversation.EventsPath,$corruptRaw,(New-Object System.Text.UTF8Encoding($false)))
    $corruptRecovery=Recover-Qwen36AbandonedInteractiveLease -BasePath $root
    $corruptActive=Get-Qwen36LeaseActive -BasePath $root
    Assert-True ($corruptRecovery.Status -eq 'BlockedUnresolved' -and -not [bool]$corruptRecovery.RecoveryVerified -and $corruptActive.Status -ne 'Free' -and $corruptActive.RequestId -ceq $corruptRequestId) 'Corrupt prior conversation journal leaves the exact global lease blocked.'
    $corruptActive.Status='Free';$corruptActive.Outcome='SyntheticTestCleanup';Set-Qwen36LeaseActive -State $corruptActive -BasePath $root

    $missingConversation=New-Qwen36Conversation -BasePath $root
    $missingRequestId=[Guid]::NewGuid().ToString('N')
    $missingWorker=Invoke-LeaseWorker -ConversationId $missingConversation.Metadata.ConversationId -RequestId $missingRequestId -Mode 'AbandonAfterDispatch'
    Assert-True ($missingWorker.Status -eq 'Admitted') 'Missing-journal worker acquired and dispatched its synthetic prepared request.'
    Remove-Item -LiteralPath $missingConversation.EventsPath -Force
    $missingRecovery=Recover-Qwen36AbandonedInteractiveLease -BasePath $root
    $missingActive=Get-Qwen36LeaseActive -BasePath $root
    Assert-True ($missingRecovery.Status -eq 'BlockedUnresolved' -and -not [bool]$missingRecovery.RecoveryVerified -and $missingActive.Status -ne 'Free' -and $missingActive.RequestId -ceq $missingRequestId) 'Missing prior conversation journal leaves the exact global lease blocked.'
    $missingActive.Status='Free';$missingActive.Outcome='SyntheticTestCleanup';Set-Qwen36LeaseActive -State $missingActive -BasePath $root

    $mismatchConversation=New-Qwen36Conversation -BasePath $root
    $otherConversation=New-Qwen36Conversation -BasePath $root
    $mismatchRequestId=[Guid]::NewGuid().ToString('N')
    $mismatchWorker=Invoke-LeaseWorker -ConversationId $mismatchConversation.Metadata.ConversationId -RequestId $mismatchRequestId -Mode 'AbandonAfterDispatch'
    Assert-True ($mismatchWorker.Status -eq 'Admitted') 'Identity-mismatch worker acquired and dispatched its synthetic prepared request.'
    $mismatchActive=Get-Qwen36LeaseActive -BasePath $root
    $mismatchActive.ConversationId=[string]$otherConversation.Metadata.ConversationId
    Set-Qwen36LeaseActive -State $mismatchActive -BasePath $root
    $identityMismatchRecovery=Recover-Qwen36AbandonedInteractiveLease -BasePath $root
    $identityMismatchActive=Get-Qwen36LeaseActive -BasePath $root
    Assert-True ($identityMismatchRecovery.Status -eq 'BlockedUnresolved' -and -not [bool]$identityMismatchRecovery.RecoveryVerified -and $identityMismatchActive.Status -ne 'Free' -and $identityMismatchActive.RequestId -ceq $mismatchRequestId) 'Mismatched RequestId/ConversationId identity leaves the global lease blocked.'
    $identityMismatchActive.Status='Free';$identityMismatchActive.Outcome='SyntheticTestCleanup';Set-Qwen36LeaseActive -State $identityMismatchActive -BasePath $root

    # If the unknown conversation event is appended but metadata persistence fails,
    # the global lane remains blocked; a later recovery completes metadata idempotently.
    $persistenceConversation=New-Qwen36Conversation -BasePath $root
    $persistenceRequestId=[Guid]::NewGuid().ToString('N')
    $persistenceWorker=Invoke-LeaseWorker -ConversationId $persistenceConversation.Metadata.ConversationId -RequestId $persistenceRequestId -Mode 'AbandonAfterDispatch'
    Assert-True ($persistenceWorker.Status -eq 'Admitted') 'Persistence-failure worker acquired and dispatched its synthetic prepared request.'
    $script:realAtomicWriter=(Get-Command Write-Qwen36AtomicJson).ScriptBlock
    $script:failedMetadataPath=[string]$persistenceConversation.MetadataPath
    function Write-Qwen36AtomicJson {
        param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)]$Value)
        if([string]::Equals($Path,$script:failedMetadataPath,[StringComparison]::OrdinalIgnoreCase)){
            throw 'Synthetic conversation metadata atomic-persistence failure.'
        }
        & $script:realAtomicWriter -Path $Path -Value $Value
    }
    $persistenceFailure=Recover-Qwen36AbandonedInteractiveLease -BasePath $root
    $persistenceActive=Get-Qwen36LeaseActive -BasePath $root
    $persistenceIntermediate=Get-Qwen36Conversation -ConversationId $persistenceConversation.Metadata.ConversationId -BasePath $root
    Assert-True ($persistenceFailure.Status -eq 'BlockedUnresolved' -and -not [bool]$persistenceFailure.RecoveryVerified -and $persistenceActive.Status -eq 'OutcomeUnknown') 'Failed conversation metadata persistence does not release the global lane.'
    Assert-True ($persistenceIntermediate.Metadata.Status -eq 'RequestPending' -and @($persistenceIntermediate.Events|Where-Object{$_.EventType -eq 'RequestOutcomeUnknown' -and [string]$_.Data.RequestId -ceq $persistenceRequestId}).Count -eq 1) 'The durable unknown event is retained while failed metadata persistence is reported.'
    Remove-Item Function:\Write-Qwen36AtomicJson -ErrorAction SilentlyContinue
    Set-Item -Path Function:\Write-Qwen36AtomicJson -Value $script:realAtomicWriter
    $persistenceRetry=Recover-Qwen36ConversationPendingRequest -ConversationId $persistenceConversation.Metadata.ConversationId -BasePath $root
    $persistenceAfter=Get-Qwen36Conversation -ConversationId $persistenceConversation.Metadata.ConversationId -BasePath $root
    Assert-True ($persistenceRetry.Status -eq 'OutcomeUnknown' -and [bool]$persistenceRetry.Recovered -and
        [string]$persistenceRetry.RecoveryPhase -ceq 'UnknownReconciledAwaitingNoRetry' -and [bool]$persistenceRetry.RecoveryVerified -and
        $persistenceAfter.Metadata.Status -eq 'OutcomeUnknown' -and (Get-Qwen36LeaseActive -BasePath $root).Status -eq 'OutcomeUnknown') 'Retry through the pending-request caller completes metadata recovery as Phase A without releasing the unknown lease.'
    Assert-True (@($persistenceAfter.Events|Where-Object{$_.EventType -eq 'RequestOutcomeUnknown' -and [string]$_.Data.RequestId -ceq $persistenceRequestId}).Count -eq 1) 'Retry after persistence failure does not duplicate the conversation unknown event.'

    # The pending-request caller must preserve the exact foreign conversation across Phase A.
    $phaseAForeign=New-Qwen36AcknowledgementFinalizerFixture -Name 'foreign-phase-a-blocker' -NoRetryKind 'BooleanTrue' -AcknowledgementPlacement 'AfterOutcomeUnknown' -SkipPreparedIntent -SkipConversationAcknowledgement -SkipGlobalAcknowledgement
    $phaseACaller=New-Qwen36Conversation -BasePath $phaseAForeign.BasePath -SystemPrompt 'Caller must remain byte-identical while a foreign Phase A lease blocks the lane.'
    $phaseACallerRequest=[Guid]::NewGuid().ToString('N')
    [void](Add-Qwen36ConversationEvent -ConversationId $phaseACaller.Metadata.ConversationId -EventType 'RequestPrepared' -Data ([ordered]@{
        RequestId=$phaseACallerRequest;UserText='A separate caller request.';RequestSha256=(Get-Qwen36Sha256Text -Text 'A separate caller request.')
    }) -BasePath $phaseAForeign.BasePath)
    Set-Qwen36ConversationStatus -ConversationId $phaseACaller.Metadata.ConversationId -Status 'RequestPending' -Reason 'Foreign Phase A caller fixture.' -RequestId $phaseACallerRequest -BasePath $phaseAForeign.BasePath
    $phaseACallerDirectory=Get-Qwen36ConversationDirectory -ConversationId $phaseACaller.Metadata.ConversationId -BasePath $phaseAForeign.BasePath
    $phaseACallerMetadataPath=Join-Path $phaseACallerDirectory 'conversation.json'
    $phaseACallerEventsPath=Join-Path $phaseACallerDirectory 'events.jsonl'
    $phaseACallerMetadataBefore=[IO.File]::ReadAllText($phaseACallerMetadataPath)
    $phaseACallerEventsBefore=[IO.File]::ReadAllText($phaseACallerEventsPath)
    $phaseAForeignResult=Recover-Qwen36ConversationPendingRequest -ConversationId $phaseACaller.Metadata.ConversationId -BasePath $phaseAForeign.BasePath
    Assert-True ($phaseAForeignResult.Status -eq 'BlockedUnresolved' -and -not [bool]$phaseAForeignResult.Recovered -and
        [string]$phaseAForeignResult.RecoveryPhase -ceq 'UnknownReconciledAwaitingNoRetry' -and
        [string]$phaseAForeignResult.PreviousRequestId -ceq $phaseAForeign.RequestId -and
        [string]$phaseAForeignResult.PreviousConversationId -ceq $phaseAForeign.ConversationId) 'A foreign Phase A blocker is reported with its exact prior request identity.'
    Assert-True ([IO.File]::ReadAllText($phaseACallerMetadataPath) -ceq $phaseACallerMetadataBefore -and
        [IO.File]::ReadAllText($phaseACallerEventsPath) -ceq $phaseACallerEventsBefore) 'Foreign Phase A leaves the caller conversation metadata and journal byte-identical.'
    # The chat acknowledgement entry point asks for the phrase only in verified Phase A.
    $phaseAAdmissionRequest=[Guid]::NewGuid().ToString('N')
    $phaseAAdmission=Enter-Qwen36InteractiveLease -ConversationId ([Guid]::NewGuid().ToString('N') -replace '-','') -RequestId $phaseAAdmissionRequest -PayloadSha256 (Get-Qwen36Sha256Text -Text 'phase-a-new-admission-must-remain-blocked') -BasePath $phaseAForeign.BasePath
    $phaseAForeignEvents=@(Read-Qwen36EventLog -Path (Get-Qwen36LeasePaths -BasePath $phaseAForeign.BasePath).EventsPath)
    Assert-True ($phaseAAdmission.Status -eq 'BlockedUnresolved' -and
        [string]$phaseAAdmission.RecoveryPhase -ceq 'UnknownReconciledAwaitingNoRetry' -and [bool]$phaseAAdmission.RecoveryVerified -and
        [string]$phaseAAdmission.PreviousRequestId -ceq $phaseAForeign.RequestId -and
        [string]$phaseAAdmission.PreviousConversationId -ceq $phaseAForeign.ConversationId -and
        @($phaseAForeignEvents|Where-Object{$_.EventType -eq 'InteractiveLeaseAcquired' -and [string]$_.Data.RequestId -ceq $phaseAAdmissionRequest}).Count -eq 0) 'New admission is refused in Phase A with exact blocker identity and no acquisition for the new request.'

    $script:ackUiInput=New-Object System.Collections.Queue
    $script:ackUiInput.Enqueue($phaseAForeign.RequestId)
    $script:ackUiInput.Enqueue('I ACKNOWLEDGE THE PRIOR REQUEST OUTCOME IS UNKNOWN AND WILL NOT RETRY IT')
    $script:ackUiPrompts=New-Object System.Collections.ArrayList
    $script:ackUiOutput=New-Object System.Collections.ArrayList
    function Read-Host {param([string]$Prompt) [void]$script:ackUiPrompts.Add($Prompt);return $script:ackUiInput.Dequeue()}
    function Write-Host {param([object]$Object,[string]$ForegroundColor) [void]$script:ackUiOutput.Add([string]$Object)}
    $phaseAChatUi=Invoke-Qwen36InteractiveLeaseAcknowledgement -BasePath $phaseAForeign.BasePath
    $phaseAConversationAfterUi=Get-Qwen36Conversation -ConversationId $phaseAForeign.ConversationId -BasePath $phaseAForeign.BasePath
    Assert-True ($phaseAChatUi -eq $true -and $script:ackUiPrompts.Count -eq 2 -and
        [string]$script:ackUiPrompts[0] -like '*exact prior RequestId*' -and
        [string]$script:ackUiPrompts[1] -like '*Type exactly:*') 'The chat acknowledgement entry point requests the exact Phase A RequestId and phrase.'
    Assert-True ($phaseAConversationAfterUi.Metadata.Status -ceq 'Active' -and
        (Get-Qwen36LeaseActive -BasePath $phaseAForeign.BasePath).Status -ceq 'Free' -and
        [IO.File]::ReadAllText($phaseACallerMetadataPath) -ceq $phaseACallerMetadataBefore -and
        [IO.File]::ReadAllText($phaseACallerEventsPath) -ceq $phaseACallerEventsBefore) 'Phase A chat acknowledgement finalizes only the blocker and preserves the foreign caller byte-for-byte.'
    Remove-Item Function:\Read-Host -ErrorAction SilentlyContinue
    Remove-Item Function:\Write-Host -ErrorAction SilentlyContinue



    # Same-conversation Phase B through the pending-request caller. The exact
    # linked campaign must finalize before the caller returns Active.
    $phaseBSameCaller=New-Qwen36AbandonedLeaseGlobalAcknowledgementFixture -Name 'same-conversation-phase-b-pending-caller' -NoRetryKind 'BooleanTrue' -SkipConversationAcknowledgement
    $phaseBSameCallerMetadata=Get-Qwen36Conversation -ConversationId $phaseBSameCaller.ConversationId -BasePath $phaseBSameCaller.BasePath
    $phaseBSameCallerMetadata.Metadata.Status='RequestPending'
    Write-Qwen36AtomicJson -Path $phaseBSameCallerMetadata.MetadataPath -Value $phaseBSameCallerMetadata.Metadata
    $phaseBSameCallerResult=Recover-Qwen36ConversationPendingRequest -ConversationId $phaseBSameCaller.ConversationId -BasePath $phaseBSameCaller.BasePath
    $phaseBSameConversationAfter=Get-Qwen36Conversation -ConversationId $phaseBSameCaller.ConversationId -BasePath $phaseBSameCaller.BasePath
    $phaseBSameStatusHistory=Get-Qwen36ConversationRequestStatusHistory -Conversation $phaseBSameConversationAfter -RequestId $phaseBSameCaller.RequestId
    $phaseBSameCampaignAfter=Get-Qwen36RpgCampaign -CampaignId $phaseBSameCaller.CampaignId -BasePath $phaseBSameCaller.BasePath
    $phaseBSameCampaignActive=@($phaseBSameCampaignAfter.Events|Where-Object{
        $_.EventType -eq 'CampaignStatusChanged' -and [string]$_.Data.Status -ceq 'Active' -and [string]$_.Data.RequestId -ceq $phaseBSameCaller.RequestId
    })
    Assert-True ($phaseBSameCallerResult.Status -ceq 'Active' -and [bool]$phaseBSameCallerResult.Recovered -and
        [string]$phaseBSameCallerResult.RecoveryPhase -ceq 'AcknowledgementFinalized' -and [bool]$phaseBSameCallerResult.RecoveryVerified -and
        $phaseBSameConversationAfter.Metadata.Status -ceq 'Active' -and $phaseBSameStatusHistory.ActiveEvents.Count -eq 1) 'Same-conversation Phase B pending recovery returns Active only after full conversation acknowledgement read-back.'
    Assert-True ($phaseBSameCampaignAfter.Projection.Status -ceq 'Active' -and $phaseBSameCampaignActive.Count -eq 1 -and
        (Get-Qwen36LeaseActive -BasePath $phaseBSameCaller.BasePath).Status -ceq 'Free') 'Same-conversation Phase B finalizes the exact linked campaign before freeing the global lane.'

    # A durable Phase B acknowledgement is finalized automatically before an unrelated
    # pending caller is independently rejected for having no acquisition/dispatch/bytes.
    $phaseBForeign=New-Qwen36AcknowledgementFinalizerFixture -Name 'foreign-phase-b-blocker' -NoRetryKind 'BooleanTrue' -AcknowledgementPlacement 'AfterOutcomeUnknown'
    $phaseBCaller=New-Qwen36Conversation -BasePath $phaseBForeign.BasePath -SystemPrompt 'Caller own pending request must not inherit the foreign RequestId.'
    $phaseBCallerRequest=[Guid]::NewGuid().ToString('N')
    [void](Add-Qwen36ConversationEvent -ConversationId $phaseBCaller.Metadata.ConversationId -EventType 'RequestPrepared' -Data ([ordered]@{
        RequestId=$phaseBCallerRequest;UserText='Independent caller request.';RequestSha256=(Get-Qwen36Sha256Text -Text 'Independent caller request.')
    }) -BasePath $phaseBForeign.BasePath)
    Set-Qwen36ConversationStatus -ConversationId $phaseBCaller.Metadata.ConversationId -Status 'RequestPending' -Reason 'Foreign Phase B caller fixture.' -RequestId $phaseBCallerRequest -BasePath $phaseBForeign.BasePath
    $phaseBForeignResult=Recover-Qwen36ConversationPendingRequest -ConversationId $phaseBCaller.Metadata.ConversationId -BasePath $phaseBForeign.BasePath
    $phaseBCallerAfter=Get-Qwen36Conversation -ConversationId $phaseBCaller.Metadata.ConversationId -BasePath $phaseBForeign.BasePath
    $phaseBForeignAfter=Get-Qwen36Conversation -ConversationId $phaseBForeign.ConversationId -BasePath $phaseBForeign.BasePath
    $phaseBForeignAck=@($phaseBForeignAfter.Events|Where-Object{$_.EventType -eq 'RequestOutcomeUnknownAcknowledged' -and [string]$_.Data.RequestId -ceq $phaseBForeign.RequestId})
    Assert-True ($phaseBForeignResult.Status -eq 'Active' -and [bool]$phaseBForeignResult.Recovered -and
        [string]$phaseBForeignResult.RecoveryPhase -ceq 'PreDispatchRecovered' -and
        $phaseBCallerAfter.Metadata.Status -ceq 'Active' -and [string]$phaseBCallerAfter.Metadata.LastRequestId -ceq $phaseBCallerRequest) 'Foreign Phase B finalizes first, then independently classifies the caller as pre-dispatch rejected.'
    Assert-True ($phaseBForeignAck.Count -eq 1 -and $phaseBForeignAfter.Metadata.Status -ceq 'Active' -and
        (Get-Qwen36LeaseActive -BasePath $phaseBForeign.BasePath).Status -ceq 'Free') 'Phase B creates one exact prior conversation acknowledgement and frees the lane only after finalization.'
    Assert-True (@($phaseBCallerAfter.Events|Where-Object{$_.EventType -eq 'RequestRejectedBeforeDispatch' -and [string]$_.Data.RequestId -ceq $phaseBCallerRequest}).Count -eq 1 -and
        @($phaseBCallerAfter.Events|Where-Object{$_.EventType -eq 'RequestRejectedBeforeDispatch' -and [string]$_.Data.RequestId -ceq $phaseBForeign.RequestId}).Count -eq 0) 'Foreign Phase B never transfers the prior RequestId onto the caller conversation.'

    # Phase B with a linked campaign and Active metadata but no durable Active status
    # Phase B repair of metadata-Active / missing-Active-event also uses the
    # canonical release boundary when no RPG campaign is linked.
    $phaseBNoCampaign=New-Qwen36AcknowledgementFinalizerFixture -Name 'phase-b-no-campaign-active-metadata-missing-event' -NoRetryKind 'BooleanTrue' -AcknowledgementPlacement 'AfterOutcomeUnknown'
    $phaseBNoCampaignConversation=Get-Qwen36Conversation -ConversationId $phaseBNoCampaign.ConversationId -BasePath $phaseBNoCampaign.BasePath
    $phaseBNoCampaignConversation.Metadata.Status='Active'
    $phaseBNoCampaignConversation.Metadata.LastRequestId=$phaseBNoCampaign.RequestId
    Write-Qwen36AtomicJson -Path $phaseBNoCampaignConversation.MetadataPath -Value $phaseBNoCampaignConversation.Metadata
    $phaseBNoCampaignBeforeHistory=Get-Qwen36ConversationRequestStatusHistory -Conversation (Get-Qwen36Conversation -ConversationId $phaseBNoCampaign.ConversationId -BasePath $phaseBNoCampaign.BasePath) -RequestId $phaseBNoCampaign.RequestId
    Assert-True ($phaseBNoCampaignBeforeHistory.ActiveEvents.Count -eq 0 -and (Get-Qwen36LeaseActive -BasePath $phaseBNoCampaign.BasePath).Status -eq 'OutcomeUnknown') 'No-campaign Phase B begins with Active metadata but no durable Active status event.'
    $phaseBNoCampaignRecovery=Recover-Qwen36AbandonedInteractiveLease -BasePath $phaseBNoCampaign.BasePath
    $phaseBNoCampaignAfter=Get-Qwen36Conversation -ConversationId $phaseBNoCampaign.ConversationId -BasePath $phaseBNoCampaign.BasePath
    $phaseBNoCampaignHistory=Get-Qwen36ConversationRequestStatusHistory -Conversation $phaseBNoCampaignAfter -RequestId $phaseBNoCampaign.RequestId
    Assert-True ($phaseBNoCampaignRecovery.Status -eq 'Acknowledged' -and
        [string]$phaseBNoCampaignRecovery.RecoveryPhase -ceq 'AcknowledgementFinalized' -and
        $phaseBNoCampaignAfter.Metadata.Status -ceq 'Active' -and $phaseBNoCampaignHistory.ActiveEvents.Count -eq 1 -and
        (Get-Qwen36LeaseActive -BasePath $phaseBNoCampaign.BasePath).Status -ceq 'Free') 'No-campaign Phase B repairs the unique Active event and releases only after full conversation read-back.'

    # The admission path must release, finalize and reacquire/fence the exact old
    # lease before a new request can be admitted.
    $phaseBAdmissionFixture=New-Qwen36AcknowledgementFinalizerFixture -Name 'phase-b-new-admission-fence' -NoRetryKind 'BooleanTrue' -AcknowledgementPlacement 'AfterOutcomeUnknown'
    $phaseBAdmissionConversation=New-Qwen36Conversation -BasePath $phaseBAdmissionFixture.BasePath -SystemPrompt 'New request after Phase B.'
    $phaseBAdmissionRequest=[Guid]::NewGuid().ToString('N')
    $phaseBAdmissionResult=Enter-Qwen36InteractiveLease -ConversationId $phaseBAdmissionConversation.Metadata.ConversationId -RequestId $phaseBAdmissionRequest -PayloadSha256 (Get-Qwen36Sha256Text -Text 'new request after acknowledged Phase B') -BasePath $phaseBAdmissionFixture.BasePath
    $phaseBAdmissionOldConversation=Get-Qwen36Conversation -ConversationId $phaseBAdmissionFixture.ConversationId -BasePath $phaseBAdmissionFixture.BasePath
    $phaseBAdmissionActive=Get-Qwen36LeaseActive -BasePath $phaseBAdmissionFixture.BasePath
    Assert-True ($phaseBAdmissionResult.Status -eq 'Admitted' -and
        [string]$phaseBAdmissionResult.RecoveryPhase -ceq 'Admitted' -and
        $phaseBAdmissionOldConversation.Metadata.Status -ceq 'Active' -and
        $phaseBAdmissionActive.Status -ceq 'Acquired' -and
        [string]$phaseBAdmissionActive.RequestId -ceq $phaseBAdmissionRequest -and
        [string]$phaseBAdmissionActive.ConversationId -ceq $phaseBAdmissionConversation.Metadata.ConversationId) 'New admission occurs only after Phase B finalization and exact prior-lease release/reacquire fencing.'
    Complete-Qwen36InteractiveLease -Lease $phaseBAdmissionResult.Lease -Outcome RejectedBeforeDispatch -Reason 'Synthetic admission-fence test cleanup.'


    # event must repair that event, finalize the exact campaign, then release the lane.
    $phaseBCampaignFixture=New-Qwen36AbandonedLeaseGlobalAcknowledgementFixture -Name 'phase-b-active-metadata-missing-status-event' -NoRetryKind 'BooleanTrue' -SkipConversationAcknowledgement
    $phaseBCampaignConversation=Get-Qwen36Conversation -ConversationId $phaseBCampaignFixture.ConversationId -BasePath $phaseBCampaignFixture.BasePath
    $phaseBActiveLease=Get-Qwen36LeaseActive -BasePath $phaseBCampaignFixture.BasePath
    [void](Add-Qwen36ConversationEvent -ConversationId $phaseBCampaignFixture.ConversationId -EventType 'RequestOutcomeUnknownAcknowledged' -Data ([ordered]@{
        RequestId=$phaseBCampaignFixture.RequestId;ConversationId=$phaseBCampaignFixture.ConversationId
        LeaseId=[string]$phaseBActiveLease.LeaseId;DispatchId=[string]$phaseBActiveLease.DispatchId
        AcknowledgedAtUtc=[DateTime]::UtcNow.ToString('o');NoRetry=$true
    }) -BasePath $phaseBCampaignFixture.BasePath)
    $phaseBCampaignConversation.Metadata.Status='Active'
    $phaseBCampaignConversation.Metadata.LastRequestId=$phaseBCampaignFixture.RequestId
    Write-Qwen36AtomicJson -Path $phaseBCampaignConversation.MetadataPath -Value $phaseBCampaignConversation.Metadata
    $phaseBBeforeHistory=Get-Qwen36ConversationRequestStatusHistory -Conversation (Get-Qwen36Conversation -ConversationId $phaseBCampaignFixture.ConversationId -BasePath $phaseBCampaignFixture.BasePath) -RequestId $phaseBCampaignFixture.RequestId
    Assert-True ($phaseBBeforeHistory.ActiveEvents.Count -eq 0 -and (Get-Qwen36LeaseActive -BasePath $phaseBCampaignFixture.BasePath).Status -eq 'OutcomeUnknown') 'Phase B fixture begins with already-Active metadata but no Active journal event while the lane remains blocked.'
    $phaseBCampaignRecovery=Recover-Qwen36AbandonedInteractiveLease -BasePath $phaseBCampaignFixture.BasePath
    $phaseBCampaignConversationAfter=Get-Qwen36Conversation -ConversationId $phaseBCampaignFixture.ConversationId -BasePath $phaseBCampaignFixture.BasePath
    $phaseBCampaignHistoryAfter=Get-Qwen36ConversationRequestStatusHistory -Conversation $phaseBCampaignConversationAfter -RequestId $phaseBCampaignFixture.RequestId
    $phaseBCampaignAfter=Get-Qwen36RpgCampaign -CampaignId $phaseBCampaignFixture.CampaignId -BasePath $phaseBCampaignFixture.BasePath
    $phaseBCampaignActive=@($phaseBCampaignAfter.Events|Where-Object{
        $_.EventType -eq 'CampaignStatusChanged' -and [string]$_.Data.Status -ceq 'Active' -and [string]$_.Data.RequestId -ceq $phaseBCampaignFixture.RequestId
    })
    Assert-True ($phaseBCampaignRecovery.Status -eq 'Acknowledged' -and
        [string]$phaseBCampaignRecovery.RecoveryPhase -ceq 'AcknowledgementFinalized' -and [bool]$phaseBCampaignRecovery.RecoveryVerified -and
        $phaseBCampaignConversationAfter.Metadata.Status -eq 'Active' -and $phaseBCampaignHistoryAfter.ActiveEvents.Count -eq 1) 'Phase B repairs the missing Active event and verifies the conversation before final completion.'
    Assert-True ($phaseBCampaignAfter.Projection.Status -ceq 'Active' -and $phaseBCampaignActive.Count -eq 1 -and
        (Get-Qwen36LeaseActive -BasePath $phaseBCampaignFixture.BasePath).Status -eq 'Free') 'The exact linked campaign is reactivated once before the global lane becomes Free.'

    # The canonical release boundary must validate an existing archive before
    # setting active.json Free. A corrupt archive leaves Phase B blocked.
    $phaseBCorruptArchive=New-Qwen36AcknowledgementFinalizerFixture -Name 'phase-b-corrupt-existing-archive' -NoRetryKind 'BooleanTrue' -AcknowledgementPlacement 'AfterOutcomeUnknown'
    $phaseBCorruptActive=Get-Qwen36LeaseActive -BasePath $phaseBCorruptArchive.BasePath
    $phaseBCorruptPaths=Get-Qwen36LeasePaths -BasePath $phaseBCorruptArchive.BasePath
    New-Item -ItemType Directory -Path $phaseBCorruptPaths.ArchivePath -Force|Out-Null
    $phaseBCorruptArchivePath=Join-Path $phaseBCorruptPaths.ArchivePath ($phaseBCorruptArchive.RequestId+'.unknown.json')
    $phaseBCorruptArchiveValue=$phaseBCorruptActive|Select-Object *
    $phaseBCorruptArchiveValue.DispatchId='eeeeeeeeeeee4eee8eeeeeeeeeeeeeee'
    Write-Qwen36AtomicJson -Path $phaseBCorruptArchivePath -Value $phaseBCorruptArchiveValue
    $phaseBCorruptActiveBefore=[IO.File]::ReadAllText($phaseBCorruptPaths.ActivePath)
    $phaseBCorruptRecovery=Recover-Qwen36AbandonedInteractiveLease -BasePath $phaseBCorruptArchive.BasePath
    Assert-True ($phaseBCorruptRecovery.Status -eq 'BlockedUnresolved' -and
        [string]$phaseBCorruptRecovery.RecoveryPhase -ceq 'GlobalNoRetryPersistedAwaitingFinalization' -and
        -not [bool]$phaseBCorruptRecovery.RecoveryVerified -and
        [IO.File]::ReadAllText($phaseBCorruptPaths.ActivePath) -ceq $phaseBCorruptActiveBefore -and
        (Get-Qwen36LeaseActive -BasePath $phaseBCorruptArchive.BasePath).Status -ceq 'OutcomeUnknown') 'A contradictory pre-existing archive is detected before the canonical finalizer can release the global generation lane.'
    # A second client must remain blocked when Phase B cannot validate the old archive.
    $phaseBCorruptAdmissionConversation=New-Qwen36Conversation -BasePath $phaseBCorruptArchive.BasePath -SystemPrompt 'Must not enter while the prior archive is corrupt.'
    $phaseBCorruptAdmissionRequest=[Guid]::NewGuid().ToString('N')
    $phaseBCorruptActiveBeforeAdmission=[IO.File]::ReadAllText($phaseBCorruptPaths.ActivePath)
    $phaseBCorruptIdentityBeforeAdmission=Get-Qwen36LeaseActive -BasePath $phaseBCorruptArchive.BasePath
    $phaseBCorruptLeaseEventsBeforeAdmission=@(Read-Qwen36EventLog -Path $phaseBCorruptPaths.EventsPath)
    $phaseBCorruptSecondAdmission=Enter-Qwen36InteractiveLease -ConversationId $phaseBCorruptAdmissionConversation.Metadata.ConversationId -RequestId $phaseBCorruptAdmissionRequest -PayloadSha256 (Get-Qwen36Sha256Text -Text 'second client blocked by corrupt Phase B archive') -BasePath $phaseBCorruptArchive.BasePath
    $phaseBCorruptActiveAfterAdmission=[IO.File]::ReadAllText($phaseBCorruptPaths.ActivePath)
    $phaseBCorruptIdentityAfterAdmission=Get-Qwen36LeaseActive -BasePath $phaseBCorruptArchive.BasePath
    $phaseBCorruptLeaseEventsAfterAdmission=@(Read-Qwen36EventLog -Path $phaseBCorruptPaths.EventsPath)
    $phaseBCorruptNewAcquisitions=@($phaseBCorruptLeaseEventsAfterAdmission|Where-Object{
        $_.EventType -eq 'InteractiveLeaseAcquired' -and [string]$_.Data.RequestId -ceq $phaseBCorruptAdmissionRequest
    })
    Assert-True ($phaseBCorruptSecondAdmission.Status -ceq 'BlockedUnresolved' -and
        [string]$phaseBCorruptSecondAdmission.RecoveryPhase -ceq 'GlobalNoRetryPersistedAwaitingFinalization' -and
        -not [bool]$phaseBCorruptSecondAdmission.RecoveryVerified -and $phaseBCorruptNewAcquisitions.Count -eq 0 -and
        $phaseBCorruptActiveBeforeAdmission -ceq $phaseBCorruptActiveAfterAdmission -and
        [string]$phaseBCorruptIdentityAfterAdmission.Status -ceq 'OutcomeUnknown' -and
        [string]$phaseBCorruptIdentityAfterAdmission.RequestId -ceq [string]$phaseBCorruptIdentityBeforeAdmission.RequestId -and
        [string]$phaseBCorruptIdentityAfterAdmission.ConversationId -ceq [string]$phaseBCorruptIdentityBeforeAdmission.ConversationId -and
        [string]$phaseBCorruptIdentityAfterAdmission.LeaseId -ceq [string]$phaseBCorruptIdentityBeforeAdmission.LeaseId -and
        [string]$phaseBCorruptIdentityAfterAdmission.DispatchId -ceq [string]$phaseBCorruptIdentityBeforeAdmission.DispatchId -and
        [string]$phaseBCorruptIdentityAfterAdmission.PayloadSha256 -ceq [string]$phaseBCorruptIdentityBeforeAdmission.PayloadSha256 -and
        [int]$phaseBCorruptIdentityAfterAdmission.OwnerPid -eq [int]$phaseBCorruptIdentityBeforeAdmission.OwnerPid -and
        [int]$phaseBCorruptIdentityAfterAdmission.OwnerThreadId -eq [int]$phaseBCorruptIdentityBeforeAdmission.OwnerThreadId -and
        [string]$phaseBCorruptIdentityAfterAdmission.OwnerProcessStartTimeUtc -ceq [string]$phaseBCorruptIdentityBeforeAdmission.OwnerProcessStartTimeUtc) 'A failed Phase B admission neither acquires for the second client nor changes any byte or identity of the prior active lease.'
    $script:phaseBChatPromptCount=0
    $script:phaseBChatUiOutput=New-Object System.Collections.ArrayList
    function Read-Host {param([string]$Prompt) $script:phaseBChatPromptCount++;throw 'Phase B chat UI must not request a second acknowledgement.'}
    function Write-Host {param([object]$Object,[ConsoleColor]$ForegroundColor) [void]$script:phaseBChatUiOutput.Add([string]$Object)}
    $phaseBChatUi=Invoke-Qwen36InteractiveLeaseAcknowledgement -BasePath $phaseBCorruptArchive.BasePath
    Remove-Item Function:\Read-Host -ErrorAction SilentlyContinue
    Remove-Item Function:\Write-Host -ErrorAction SilentlyContinue
    Assert-True (-not [bool]$phaseBChatUi -and $script:phaseBChatPromptCount -eq 0 -and
        @($script:phaseBChatUiOutput|Where-Object{$_ -like '*No second acknowledgement will be requested*'}).Count -gt 0) 'The chat acknowledgement UI surfaces Phase B finalization failure without soliciting the no-retry phrase again.'
    $script:phaseRefreshCallCount=0
    $script:phaseRefreshPromptCount=0
    $script:phaseRefreshOutput=New-Object System.Collections.ArrayList
    function Get-Qwen36UnresolvedLeaseDisplay {
        param([string]$BasePath='')
        $script:phaseRefreshCallCount++
        if($script:phaseRefreshCallCount -eq 1){
            return [pscustomobject]@{
                Status='OutcomeUnknown';RecoveryPhase='UnknownReconciledAwaitingNoRetry';RecoveryVerified=$true
                RequestId='cccccccccccc4ccc8ccccccccccccccc';ConversationId='dddddddddddd4ddd8ddddddddddddddd'
                LeaseId='aaaaaaaaaaaa4aaa8aaaaaaaaaaaaaaa';DispatchId='bbbbbbbbbbbb4bbb8bbbbbbbbbbbbbbb'
            }
        }
        return [pscustomobject]@{
            Status='OutcomeUnknown';RecoveryPhase='GlobalNoRetryPersistedAwaitingFinalization';RecoveryVerified=$false
            RequestId='cccccccccccc4ccc8ccccccccccccccc';ConversationId='dddddddddddd4ddd8ddddddddddddddd'
            LeaseId='aaaaaaaaaaaa4aaa8aaaaaaaaaaaaaaa';DispatchId='bbbbbbbbbbbb4bbb8bbbbbbbbbbbbbbb'
            RecoveryReason='Synthetic phase transition after selection.'
        }
    }
    function Read-Host {param([string]$Prompt) $script:phaseRefreshPromptCount++;if($Prompt -like '*exact prior RequestId*'){return 'cccccccccccc4ccc8ccccccccccccccc'};throw 'The UI must not prompt for the no-retry phrase after a concurrent Phase B transition.'}
    function Write-Host {param([object]$Object,[ConsoleColor]$ForegroundColor) [void]$script:phaseRefreshOutput.Add([string]$Object)}
    $phaseShiftUi=Invoke-Qwen36InteractiveLeaseAcknowledgement -BasePath $root
    Remove-Item Function:\Read-Host -ErrorAction SilentlyContinue
    Remove-Item Function:\Write-Host -ErrorAction SilentlyContinue
    Remove-Item Function:\Get-Qwen36UnresolvedLeaseDisplay -ErrorAction SilentlyContinue
    Assert-True (-not [bool]$phaseShiftUi -and $script:phaseRefreshCallCount -eq 2 -and
        $script:phaseRefreshPromptCount -eq 1 -and
        @($script:phaseRefreshOutput|Where-Object{$_ -like '*different recovery phase*'}).Count -gt 0) 'Chat acknowledgement UI refreshes after RequestId selection and never prompts when the blocker transitioned from Phase A to Phase B.'


    $generatedFullTuple=New-Qwen36AcknowledgementFinalizerFixture -Name 'production-full-tuple-writers' -NoRetryKind 'BooleanTrue' -AcknowledgementPlacement 'AfterOutcomeUnknown' -SkipPreparedIntent -SkipConversationAcknowledgement -SkipGlobalAcknowledgement
    Resolve-Qwen36ConversationUnknownOutcome -ConversationId $generatedFullTuple.ConversationId -ExpectedRequestId $generatedFullTuple.RequestId -Confirmation 'I ACKNOWLEDGE THE PRIOR REQUEST OUTCOME IS UNKNOWN AND WILL NOT RETRY IT' -BasePath $generatedFullTuple.BasePath
    $generatedConversation=Get-Qwen36Conversation -ConversationId $generatedFullTuple.ConversationId -BasePath $generatedFullTuple.BasePath
    $generatedPrepared=@($generatedConversation.Events|Where-Object{$_.EventType -eq 'RequestOutcomeUnknownAcknowledgementPrepared' -and [string]$_.Data.RequestId -ceq $generatedFullTuple.RequestId})
    $generatedConversationAck=@($generatedConversation.Events|Where-Object{$_.EventType -eq 'RequestOutcomeUnknownAcknowledged' -and [string]$_.Data.RequestId -ceq $generatedFullTuple.RequestId})
    $generatedGlobalAck=@((Read-Qwen36EventLog -Path (Get-Qwen36LeasePaths -BasePath $generatedFullTuple.BasePath).EventsPath)|Where-Object{$_.EventType -eq 'UnknownOutcomeAcknowledgedWithoutRetry' -and [string]$_.Data.RequestId -ceq $generatedFullTuple.RequestId})
    Assert-True ($generatedPrepared.Count -eq 1 -and [string]$generatedPrepared[0].Data.ConversationId -ceq $generatedFullTuple.ConversationId -and
        [string]$generatedPrepared[0].Data.LeaseId -ceq $generatedFullTuple.LeaseId -and [string]$generatedPrepared[0].Data.DispatchId -ceq $generatedFullTuple.DispatchId) 'Production prepared intent persists the complete four-part identity.'
    Assert-True ($generatedConversationAck.Count -eq 1 -and [string]$generatedConversationAck[0].Data.ConversationId -ceq $generatedFullTuple.ConversationId -and
        [string]$generatedConversationAck[0].Data.LeaseId -ceq $generatedFullTuple.LeaseId -and [string]$generatedConversationAck[0].Data.DispatchId -ceq $generatedFullTuple.DispatchId -and
        $generatedConversationAck[0].Data.NoRetry -is [bool] -and [bool]$generatedConversationAck[0].Data.NoRetry) 'Production conversation acknowledgement persists the full identity tuple and Boolean no-retry value.'
    Assert-True ($generatedGlobalAck.Count -eq 1 -and [string]$generatedGlobalAck[0].Data.ConversationId -ceq $generatedFullTuple.ConversationId -and
        [string]$generatedGlobalAck[0].Data.LeaseId -ceq $generatedFullTuple.LeaseId -and [string]$generatedGlobalAck[0].Data.DispatchId -ceq $generatedFullTuple.DispatchId -and
        $generatedGlobalAck[0].Data.NoRetry -is [bool] -and [bool]$generatedGlobalAck[0].Data.NoRetry -and
        (Get-Qwen36LeaseActive -BasePath $generatedFullTuple.BasePath).Status -ceq 'Free') 'Explicit confirmation writes the exact global acknowledgement before lane release.'

    # Shared request-scoped identity validator: active and historical routes must
    # reject missing/contradictory identity evidence before any state move.
    $identityMutationCases=@(
        [pscustomobject]@{Name='missing LeaseId';Mutation='MissingLeaseId'},
        [pscustomobject]@{Name='wrong LeaseId';Mutation='WrongLeaseId'},
        [pscustomobject]@{Name='missing DispatchId';Mutation='MissingDispatchId'},
        [pscustomobject]@{Name='wrong DispatchId';Mutation='WrongDispatchId'},
        [pscustomobject]@{Name='wrong ConversationId';Mutation='WrongConversationId'},
        [pscustomobject]@{Name='global acknowledgement missing RequestId';Mutation='MissingRequestId'},
        [pscustomobject]@{Name='global acknowledgement missing ConversationId';Mutation='MissingConversationId'},
        [pscustomobject]@{Name='global acknowledgement wrong RequestId with target LeaseId/DispatchId';Mutation='GlobalWrongRequestId'},
        [pscustomobject]@{Name='conversation acknowledgement wrong RequestId with target LeaseId/DispatchId';Mutation='ConversationWrongRequestId'},
        [pscustomobject]@{Name='prepared acknowledgement wrong RequestId with target LeaseId/DispatchId';Mutation='PreparedWrongRequestId'},
        [pscustomobject]@{Name='duplicate acknowledgement with wrong ConversationId';Mutation='DuplicateWrongConversation'},
        [pscustomobject]@{Name='conversation acknowledgement missing RequestId';Mutation='ConversationMissingRequestId'},
        [pscustomobject]@{Name='conversation acknowledgement missing ConversationId';Mutation='ConversationMissingConversationId'},
        [pscustomobject]@{Name='conversation acknowledgement wrong ConversationId';Mutation='ConversationWrongConversationId'},
        [pscustomobject]@{Name='conversation acknowledgement missing LeaseId';Mutation='ConversationMissingLeaseId'},
        [pscustomobject]@{Name='conversation acknowledgement wrong LeaseId';Mutation='ConversationWrongLeaseId'},
        [pscustomobject]@{Name='conversation acknowledgement missing DispatchId';Mutation='ConversationMissingDispatchId'},
        [pscustomobject]@{Name='conversation acknowledgement wrong DispatchId';Mutation='ConversationWrongDispatchId'},
        [pscustomobject]@{Name='prepared acknowledgement missing RequestId';Mutation='PreparedMissingRequestId'},
        [pscustomobject]@{Name='prepared acknowledgement missing ConversationId';Mutation='PreparedMissingConversationId'},
        [pscustomobject]@{Name='prepared acknowledgement wrong ConversationId';Mutation='PreparedWrongConversationId'},
        [pscustomobject]@{Name='prepared acknowledgement missing LeaseId';Mutation='PreparedMissingLeaseId'},
        [pscustomobject]@{Name='prepared acknowledgement wrong LeaseId';Mutation='PreparedWrongLeaseId'},
        [pscustomobject]@{Name='prepared acknowledgement missing DispatchId';Mutation='PreparedMissingDispatchId'},
        [pscustomobject]@{Name='prepared acknowledgement wrong DispatchId';Mutation='PreparedWrongDispatchId'},
        [pscustomobject]@{Name='missing acquisition LeaseId';Mutation='JournalMissingAcquisitionLeaseId'},
        [pscustomobject]@{Name='wrong acquisition LeaseId';Mutation='JournalWrongAcquisitionLeaseId'},
        [pscustomobject]@{Name='missing acquisition record';Mutation='JournalMissingAcquisition'},
        [pscustomobject]@{Name='duplicate acquisition record';Mutation='JournalDuplicateAcquisition'},
        [pscustomobject]@{Name='missing dispatch DispatchId';Mutation='JournalMissingDispatchId'},
        [pscustomobject]@{Name='wrong dispatch DispatchId';Mutation='JournalWrongDispatchId'},
        [pscustomobject]@{Name='missing dispatch record';Mutation='JournalMissingDispatch'},
        [pscustomobject]@{Name='duplicate dispatch record';Mutation='JournalDuplicateDispatch'}
    )
    # Automatic abandoned-owner recovery uses the same request identity validator.
    # Invalid global acknowledgement or lease-journal identity leaves both the
    # conversation and linked campaign unresolved and keeps active.json blocked.
    foreach($case in $identityMutationCases){
        $skipConversationAcknowledgement=($case.Mutation -notlike 'Conversation*')
        $automatic=New-Qwen36AbandonedLeaseGlobalAcknowledgementFixture -Name ('automatic-identity-'+$case.Mutation) -NoRetryKind 'BooleanTrue' -IdentityMutation $case.Mutation -SkipConversationAcknowledgement:$skipConversationAcknowledgement
        $automaticLeaseEventsBefore=@(Read-Qwen36EventLog -Path (Get-Qwen36LeasePaths -BasePath $automatic.BasePath).EventsPath)
        $automaticConversationBefore=Get-Qwen36Conversation -ConversationId $automatic.ConversationId -BasePath $automatic.BasePath
        if($case.Mutation -like 'Journal*'){
            Set-Qwen36TestLeaseJournalMutation -BasePath $automatic.BasePath -RequestId $automatic.RequestId -Mutation $case.Mutation
        }
        $automaticRecovery=Recover-Qwen36AbandonedInteractiveLease -BasePath $automatic.BasePath
        $automaticActive=Get-Qwen36LeaseActive -BasePath $automatic.BasePath
        $automaticConversation=Get-Qwen36Conversation -ConversationId $automatic.ConversationId -BasePath $automatic.BasePath
        $automaticCampaign=Get-Qwen36RpgCampaign -CampaignId $automatic.CampaignId -BasePath $automatic.BasePath
        $automaticLeaseEventsAfter=@(Read-Qwen36EventLog -Path (Get-Qwen36LeasePaths -BasePath $automatic.BasePath).EventsPath)
        $automaticConversationAfter=Get-Qwen36Conversation -ConversationId $automatic.ConversationId -BasePath $automatic.BasePath
        Assert-True ($automaticRecovery.Status -eq 'BlockedUnresolved' -and $automaticActive.Status -eq 'OutcomeUnknown' -and
            $automaticConversation.Metadata.Status -eq 'OutcomeUnknown' -and $automaticCampaign.Projection.Status -eq 'OutcomeUnknown') ('Automatic recovery fails closed for '+$case.Name+' without activating conversation/campaign or releasing the lane.')
        Assert-True (@($automaticLeaseEventsAfter|Where-Object{$_.EventType -eq 'UnknownOutcomeAcknowledgedWithoutRetry'}).Count -eq @($automaticLeaseEventsBefore|Where-Object{$_.EventType -eq 'UnknownOutcomeAcknowledgedWithoutRetry'}).Count -and
            @($automaticConversationAfter.Events|Where-Object{$_.EventType -in @('RequestOutcomeUnknownAcknowledged','RequestOutcomeUnknownAcknowledgementPrepared')}).Count -eq
            @($automaticConversationBefore.Events|Where-Object{$_.EventType -in @('RequestOutcomeUnknownAcknowledged','RequestOutcomeUnknownAcknowledgementPrepared')}).Count) ('Automatic recovery appends no replacement acknowledgement for '+$case.Name+'.')
    }

    $automaticLegacyPrepared=New-Qwen36AbandonedLeaseGlobalAcknowledgementFixture -Name 'automatic-legacy-prepared-marker-is-not-ack' -NoRetryKind 'BooleanTrue' -IdentityMutation 'PreparedLegacyAbbreviated' -SkipConversationAcknowledgement
    $automaticLegacyBefore=[IO.File]::ReadAllText((Get-Qwen36LeasePaths -BasePath $automaticLegacyPrepared.BasePath).ActivePath)
    $automaticLegacyRecovery=Recover-Qwen36AbandonedInteractiveLease -BasePath $automaticLegacyPrepared.BasePath
    $automaticLegacyAfter=[IO.File]::ReadAllText((Get-Qwen36LeasePaths -BasePath $automaticLegacyPrepared.BasePath).ActivePath)
    $automaticLegacyConversation=Get-Qwen36Conversation -ConversationId $automaticLegacyPrepared.ConversationId -BasePath $automaticLegacyPrepared.BasePath
    Assert-True ($automaticLegacyRecovery.Status -eq 'BlockedUnresolved' -and
        [string](Get-Qwen36LeaseActive -BasePath $automaticLegacyPrepared.BasePath).Status -in @('OutcomeUnknown','OutcomeUnknownAcknowledgementPending') -and
        $automaticLegacyConversation.Metadata.Status -ceq 'OutcomeUnknown' -and
        @($automaticLegacyConversation.Events|Where-Object{$_.EventType -eq 'RequestOutcomeUnknownAcknowledged'}).Count -eq 0) 'Automatic recovery cannot promote a legacy prepared intent into conversation acknowledgement or lane release.'
    Assert-True ($automaticLegacyBefore -ceq $automaticLegacyAfter) 'Automatic prepared-intent observation preserves unresolved lease bytes.'

    foreach($case in $identityMutationCases){
        $fixture=New-Qwen36AcknowledgementFinalizerFixture -Name ('active-identity-'+$case.Mutation) -NoRetryKind 'BooleanTrue' -AcknowledgementPlacement 'AfterOutcomeUnknown' -IdentityMutation $case.Mutation
        if($case.Mutation -like 'Journal*'){Set-Qwen36TestLeaseJournalMutation -BasePath $fixture.BasePath -RequestId $fixture.RequestId -Mutation $case.Mutation}
        $activeBefore=[IO.File]::ReadAllText((Get-Qwen36LeasePaths -BasePath $fixture.BasePath).ActivePath)
        $leaseEventsBefore=@(Read-Qwen36EventLog -Path (Get-Qwen36LeasePaths -BasePath $fixture.BasePath).EventsPath)
        $conversationEventsBefore=(Get-Qwen36Conversation -ConversationId $fixture.ConversationId -BasePath $fixture.BasePath).Events
        Assert-Throws {
            Resolve-Qwen36UnknownLease -Confirmation 'I ACKNOWLEDGE THE PRIOR REQUEST OUTCOME IS UNKNOWN AND WILL NOT RETRY IT' -BasePath $fixture.BasePath -ExpectedRequestId $fixture.RequestId -ExpectedConversationId $fixture.ConversationId
        } ('Active direct lease resolver rejects '+$case.Name+'.')
        Assert-Throws {
            Recover-Qwen36ConversationUnknownAcknowledgement -ConversationId $fixture.ConversationId -ExpectedRequestId $fixture.RequestId -BasePath $fixture.BasePath
        } ('Active conversation recovery rejects '+$case.Name+'.')
        Assert-Throws {
            Complete-Qwen36UnknownLeaseAcknowledgement -RequestId $fixture.RequestId -ConversationId $fixture.ConversationId -BasePath $fixture.BasePath
        } ('Active finalizer rejects '+$case.Name+'.')
        Assert-Throws {
            Resolve-Qwen36ConversationUnknownOutcome -ConversationId $fixture.ConversationId -ExpectedRequestId $fixture.RequestId -Confirmation 'I ACKNOWLEDGE THE PRIOR REQUEST OUTCOME IS UNKNOWN AND WILL NOT RETRY IT' -BasePath $fixture.BasePath
        } ('Outer conversation resolver rejects '+$case.Name+'.')
        $activeAfter=[IO.File]::ReadAllText((Get-Qwen36LeasePaths -BasePath $fixture.BasePath).ActivePath)
        $conversationAfter=Get-Qwen36Conversation -ConversationId $fixture.ConversationId -BasePath $fixture.BasePath
        $leaseEventsAfter=@(Read-Qwen36EventLog -Path (Get-Qwen36LeasePaths -BasePath $fixture.BasePath).EventsPath)
        $conversationEventsAfter=(Get-Qwen36Conversation -ConversationId $fixture.ConversationId -BasePath $fixture.BasePath).Events
        Assert-True ($activeBefore -ceq $activeAfter -and $conversationAfter.Metadata.Status -ceq 'OutcomeUnknown') ('Fail-closed active '+$case.Name+' preserves active lease and unresolved conversation state.')
        Assert-True ($leaseEventsAfter.Count -eq $leaseEventsBefore.Count -and $conversationEventsAfter.Count -eq $conversationEventsBefore.Count) ('Fail-closed active '+$case.Name+' appends no replacement global, conversation or prepared acknowledgement record.')
    }

    # Valid historical recovery must use the archived older lease while a newer lease
    # owns active.json. The raw active.json bytes are compared before and after every route.
    $historicalValid=New-Qwen36HistoricalAcknowledgementFixture -Name 'valid-old-request-with-newer-owner' -MissingConversationAcknowledgement
    try{
        $validFullConversation=Get-Qwen36Conversation -ConversationId $historicalValid.ConversationId -BasePath $historicalValid.BasePath
        $validFullPrepared=@($validFullConversation.Events|Where-Object{$_.EventType -eq 'RequestOutcomeUnknownAcknowledgementPrepared' -and [string]$_.Data.RequestId -ceq $historicalValid.RequestId})
        Assert-True ($validFullPrepared.Count -eq 1 -and [string]$validFullPrepared[0].Data.ConversationId -ceq $historicalValid.ConversationId -and
            [string]$validFullPrepared[0].Data.LeaseId -ceq $historicalValid.LeaseId -and [string]$validFullPrepared[0].Data.DispatchId -ceq $historicalValid.DispatchId) 'New-format historical fixture carries the full prepared identity tuple.'
        $newerBefore=[IO.File]::ReadAllText($historicalValid.ActivePath)
        Resolve-Qwen36ConversationUnknownOutcome -ConversationId $historicalValid.ConversationId -ExpectedRequestId $historicalValid.RequestId -Confirmation 'I ACKNOWLEDGE THE PRIOR REQUEST OUTCOME IS UNKNOWN AND WILL NOT RETRY IT' -BasePath $historicalValid.BasePath
        $newerAfter=[IO.File]::ReadAllText($historicalValid.ActivePath)
        $historicalConversation=Get-Qwen36Conversation -ConversationId $historicalValid.ConversationId -BasePath $historicalValid.BasePath
        $historicalCampaign=Get-Qwen36RpgCampaign -CampaignId $historicalValid.CampaignId -BasePath $historicalValid.BasePath
        Assert-True ($historicalConversation.Metadata.Status -ceq 'Active' -and
            @($historicalConversation.Events|Where-Object{$_.EventType -eq 'RequestOutcomeUnknownAcknowledged' -and [string]$_.Data.RequestId -ceq $historicalValid.RequestId -and $_.Data.NoRetry -is [bool] -and [bool]$_.Data.NoRetry}).Count -eq 1) 'Outer historical resolver finalizes the exact older conversation with one Boolean no-retry acknowledgement.'
        Assert-True ($newerBefore -ceq $newerAfter -and [string](Get-Qwen36LeaseActive -BasePath $historicalValid.BasePath).RequestId -ceq $historicalValid.NewerRequestId) 'Historical recovery leaves the newer active.json lease byte-for-byte unchanged.'
        Assert-True ($historicalCampaign.Projection.Status -ceq 'Active') 'Valid historical recovery reactivates the linked older campaign turn.'
        $newerBeforeFinalizer=[IO.File]::ReadAllText($historicalValid.ActivePath)
        $historicalFinalizer=Complete-Qwen36UnknownLeaseAcknowledgement -RequestId $historicalValid.RequestId -ConversationId $historicalValid.ConversationId -BasePath $historicalValid.BasePath
        $newerAfterFinalizer=[IO.File]::ReadAllText($historicalValid.ActivePath)
        Assert-True ($historicalFinalizer.Status -eq 'AcknowledgedSuperseded' -and $newerBeforeFinalizer -ceq $newerAfterFinalizer) 'Standalone historical finalizer is idempotent and does not release or alter the newer lease.'
    }finally{
        Complete-Qwen36InteractiveLease -Lease $historicalValid.NewerLease -Outcome RejectedBeforeDispatch -Reason 'Historical acknowledgement regression cleanup.'
    }

    $historicalLegacy=New-Qwen36HistoricalAcknowledgementFixture -Name 'legacy-prepared-and-conversation-ack-with-newer-owner' -IdentityMutation 'PreparedAndConversationLegacyAbbreviated'
    try{
        $legacyConversation=Get-Qwen36Conversation -ConversationId $historicalLegacy.ConversationId -BasePath $historicalLegacy.BasePath
        $legacyPrepared=@($legacyConversation.Events|Where-Object{$_.EventType -eq 'RequestOutcomeUnknownAcknowledgementPrepared' -and [string]$_.Data.RequestId -ceq $historicalLegacy.RequestId})
        $legacyConversationAck=@($legacyConversation.Events|Where-Object{$_.EventType -eq 'RequestOutcomeUnknownAcknowledged' -and [string]$_.Data.RequestId -ceq $historicalLegacy.RequestId})
        Assert-True ($legacyPrepared.Count -eq 1 -and $null -eq $legacyPrepared[0].Data.PSObject.Properties['ConversationId'] -and
            $null -eq $legacyPrepared[0].Data.PSObject.Properties['LeaseId'] -and $null -eq $legacyPrepared[0].Data.PSObject.Properties['DispatchId'] -and
            [string]$legacyPrepared[0].Data.Acknowledgement -ne '') 'Legacy prepared fixture reproduces the previous all-IDs-absent schema.'
        Assert-True ($legacyConversationAck.Count -eq 1 -and $null -eq $legacyConversationAck[0].Data.PSObject.Properties['ConversationId'] -and
            $null -eq $legacyConversationAck[0].Data.PSObject.Properties['LeaseId'] -and $null -eq $legacyConversationAck[0].Data.PSObject.Properties['DispatchId'] -and
            $legacyConversationAck[0].Data.NoRetry -is [bool] -and [bool]$legacyConversationAck[0].Data.NoRetry -and
            $legacyConversationAck[0].Data.RecoveredFromPreparedAcknowledgement -is [bool] -and [bool]$legacyConversationAck[0].Data.RecoveredFromPreparedAcknowledgement) 'Legacy conversation ack fixture reproduces the previous recovery-marked schema.'
        $legacyNewerBefore=[IO.File]::ReadAllText($historicalLegacy.ActivePath)
        Resolve-Qwen36ConversationUnknownOutcome -ConversationId $historicalLegacy.ConversationId -ExpectedRequestId $historicalLegacy.RequestId -Confirmation 'I ACKNOWLEDGE THE PRIOR REQUEST OUTCOME IS UNKNOWN AND WILL NOT RETRY IT' -BasePath $historicalLegacy.BasePath
        $legacyNewerAfter=[IO.File]::ReadAllText($historicalLegacy.ActivePath)
        $legacyConversationAfter=Get-Qwen36Conversation -ConversationId $historicalLegacy.ConversationId -BasePath $historicalLegacy.BasePath
        $legacyCampaignAfter=Get-Qwen36RpgCampaign -CampaignId $historicalLegacy.CampaignId -BasePath $historicalLegacy.BasePath
        Assert-True ($legacyConversationAfter.Metadata.Status -ceq 'Active' -and $legacyCampaignAfter.Projection.Status -ceq 'Active') 'Verified legacy local ack records recover the historical conversation and campaign.'
        Assert-True ($legacyNewerBefore -ceq $legacyNewerAfter -and [string](Get-Qwen36LeaseActive -BasePath $historicalLegacy.BasePath).RequestId -ceq $historicalLegacy.NewerRequestId) 'Legacy historical recovery preserves the newer active lease byte-for-byte.'
        $legacyFinalizer=Complete-Qwen36UnknownLeaseAcknowledgement -RequestId $historicalLegacy.RequestId -ConversationId $historicalLegacy.ConversationId -BasePath $historicalLegacy.BasePath
        Assert-True ($legacyFinalizer.Status -eq 'AcknowledgedSuperseded' -and $legacyNewerBefore -ceq [IO.File]::ReadAllText($historicalLegacy.ActivePath)) 'Legacy historical finalizer does not release the newer lease.'
    }finally{
        Complete-Qwen36InteractiveLease -Lease $historicalLegacy.NewerLease -Outcome RejectedBeforeDispatch -Reason 'Legacy historical acknowledgement regression cleanup.'
    }

    foreach($case in $identityMutationCases){
        $historical=New-Qwen36HistoricalAcknowledgementFixture -Name ('historical-identity-'+$case.Mutation) -IdentityMutation $case.Mutation
        try{
            if($case.Mutation -like 'Journal*'){Set-Qwen36TestLeaseJournalMutation -BasePath $historical.BasePath -RequestId $historical.RequestId -Mutation $case.Mutation}
            $newerBefore=[IO.File]::ReadAllText($historical.ActivePath)
            $conversationBefore=Get-Qwen36Conversation -ConversationId $historical.ConversationId -BasePath $historical.BasePath
            $campaignBefore=Get-Qwen36RpgCampaign -CampaignId $historical.CampaignId -BasePath $historical.BasePath
            $leaseEventsBefore=@(Read-Qwen36EventLog -Path (Get-Qwen36LeasePaths -BasePath $historical.BasePath).EventsPath)
            $conversationEventsBefore=$conversationBefore.Events
            Assert-Throws {
                Resolve-Qwen36ConversationUnknownOutcome -ConversationId $historical.ConversationId -ExpectedRequestId $historical.RequestId -Confirmation 'I ACKNOWLEDGE THE PRIOR REQUEST OUTCOME IS UNKNOWN AND WILL NOT RETRY IT' -BasePath $historical.BasePath
            } ('Outer historical resolver rejects '+$case.Name+'.')
            Assert-Throws {
                Recover-Qwen36ConversationUnknownAcknowledgement -ConversationId $historical.ConversationId -ExpectedRequestId $historical.RequestId -BasePath $historical.BasePath
            } ('Historical recovery rejects '+$case.Name+'.')
            Assert-Throws {
                Complete-Qwen36UnknownLeaseAcknowledgement -RequestId $historical.RequestId -ConversationId $historical.ConversationId -BasePath $historical.BasePath
            } ('Historical finalizer rejects '+$case.Name+'.')
            $newerAfter=[IO.File]::ReadAllText($historical.ActivePath)
            $conversationAfter=Get-Qwen36Conversation -ConversationId $historical.ConversationId -BasePath $historical.BasePath
            $campaignAfter=Get-Qwen36RpgCampaign -CampaignId $historical.CampaignId -BasePath $historical.BasePath
            Assert-True ($newerBefore -ceq $newerAfter -and [string](Get-Qwen36LeaseActive -BasePath $historical.BasePath).RequestId -ceq $historical.NewerRequestId) ('Invalid historical '+$case.Name+' leaves newer active.json byte-for-byte unchanged.')
            $leaseEventsAfter=@(Read-Qwen36EventLog -Path (Get-Qwen36LeasePaths -BasePath $historical.BasePath).EventsPath)
            Assert-True ($conversationBefore.Metadata.Status -ceq 'OutcomeUnknown' -and $conversationAfter.Metadata.Status -ceq 'OutcomeUnknown' -and $campaignAfter.Projection.Status -ceq $campaignBefore.Projection.Status) ('Invalid historical '+$case.Name+' leaves conversation and campaign unresolved.')
            Assert-True ($leaseEventsAfter.Count -eq $leaseEventsBefore.Count -and $conversationAfter.Events.Count -eq $conversationEventsBefore.Count) ('Invalid historical '+$case.Name+' appends no replacement acknowledgement and leaves the newer lease history untouched.')
        }finally{
            Complete-Qwen36InteractiveLease -Lease $historical.NewerLease -Outcome RejectedBeforeDispatch -Reason 'Invalid historical acknowledgement regression cleanup.'
        }
    }

    # Missing archive and archive/journal contradictions must also fail closed.
    $missingArchive=New-Qwen36HistoricalAcknowledgementFixture -Name 'missing-archive'
    try{
        $missingArchivePath=Join-Path (Get-Qwen36LeasePaths -BasePath $missingArchive.BasePath).ArchivePath ($missingArchive.RequestId+'.unknown.json')
        Remove-Item -LiteralPath $missingArchivePath -Force
        $newerBefore=[IO.File]::ReadAllText($missingArchive.ActivePath)
        Assert-Throws {
            Resolve-Qwen36ConversationUnknownOutcome -ConversationId $missingArchive.ConversationId -ExpectedRequestId $missingArchive.RequestId -Confirmation 'I ACKNOWLEDGE THE PRIOR REQUEST OUTCOME IS UNKNOWN AND WILL NOT RETRY IT' -BasePath $missingArchive.BasePath
        } 'Historical resolver rejects missing request archive.'
        Assert-True ($newerBefore -ceq [IO.File]::ReadAllText($missingArchive.ActivePath)) 'Missing historical archive leaves newer active lease untouched.'
    }finally{
        Complete-Qwen36InteractiveLease -Lease $missingArchive.NewerLease -Outcome RejectedBeforeDispatch -Reason 'Missing archive regression cleanup.'
    }

    Assert-True (Test-Qwen36ChatReturnCommand -InputText '/back') 'Chat /back returns to the parent menu.'
    Assert-True (Test-Qwen36ChatReturnCommand -InputText '0') 'Chat 0 is an exact return alias.'
    Assert-True (-not (Test-Qwen36ChatReturnCommand -InputText '0 ')) 'Chat input is not trimmed for command matching.'
    Assert-True (-not (Test-Qwen36ChatReturnCommand -InputText '/back please')) 'Chat does not parse command prefixes.'
    Assert-True (-not (Test-Qwen36ChatReturnCommand -InputText '/BACK')) 'Chat command matching is case-sensitive.'
    Assert-True ((Get-Qwen36ChatCompletionUsageLabel -OutputTokens 32) -ceq 'actual completion tokens 32') 'Chat actual usage is shown separately from cap.'
    Assert-True ((Get-Qwen36ChatCompletionUsageLabel -OutputTokens $null) -ceq 'actual completion tokens not reported') 'Chat missing usage is not represented as zero.'
    Write-Host 'BASELINE QWEN36 CHAT/PERSISTENCE TESTS PASS' -ForegroundColor Green
    Write-Host ('BASELINE_ASSERTION_COUNT: '+$assertions)
    exit 0
}catch{
    Write-Host ('BASELINE QWEN36 TEST FAILURE: '+$_.Exception.Message) -ForegroundColor Red
    Write-Host $_.ScriptStackTrace -ForegroundColor DarkGray
    exit 1
}finally{
    if(Test-Path -LiteralPath $root -PathType Container){Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue}
}
