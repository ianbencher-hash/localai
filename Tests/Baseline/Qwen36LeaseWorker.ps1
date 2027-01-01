[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$BasePath,
    [Parameter(Mandatory=$true)][string]$ConversationId,
    [Parameter(Mandatory=$true)][string]$RequestId,
    [Parameter(Mandatory=$true)][ValidateSet('Busy','AbandonBeforeDispatch','AbandonAfterDispatch','HoldForBusy','AdmissionRaceFirst','RecoverPending','StalePendingFirst','AbandonAfterLeaseAcquire','AbandonAfterRequestPrepared','CrashAfterPreDispatchRejectionPersisted','FailPreDispatchRejectionStatusPersistence','FailPreDispatchActiveStatusEventAppend')][string]$Mode,
    [Parameter(Mandatory=$true)][string]$ResultPath,
    [string]$ReleasePath=''
)
$ErrorActionPreference='Stop'
# The catch block executes after dot-sourced modules enable StrictMode 2.0.
# Define the script-scope variable before those modules so every worker mode
# can write a diagnostic even when it never initializes the fault counter.
$script:syntheticRuntimeValidationState=$null
$script:partialStatusAppendState=$null
function Write-WorkerResult {
    param($Value)
    $json=ConvertTo-Json -InputObject $Value -Depth 12 -Compress
    [System.IO.File]::WriteAllText($ResultPath,$json,(New-Object System.Text.UTF8Encoding($false)))
}
function Wait-WorkerRelease {
    param([string]$SignalPath,[string]$Reason)
    if([string]::IsNullOrWhiteSpace($SignalPath)){throw ($Reason+' requires ReleasePath.')}
    $deadline=[DateTime]::UtcNow.AddSeconds(45)
    while(-not(Test-Path -LiteralPath $SignalPath -PathType Leaf)){
        if([DateTime]::UtcNow -ge $deadline){throw ('Timed out waiting for '+$Reason+' release signal.')}
        Start-Sleep -Milliseconds 50
    }
}
try{
    $here=Split-Path -Parent $MyInvocation.MyCommand.Path
    $repoRoot=[System.IO.Path]::GetFullPath((Join-Path $here '..\..'))
    $moduleRoot=Join-Path $repoRoot 'LocalAI\Launcher\Modules\Qwen35Inference'
    . (Join-Path $moduleRoot 'Qwen36BaselineConversationStore.ps1')
    . (Join-Path $moduleRoot 'Qwen36BaselineInteractiveLease.ps1')
    . (Join-Path $moduleRoot 'Qwen36BaselineChat.ps1')
    $payload=Get-Qwen36Sha256Text -Text $RequestId

    if($Mode -eq 'RecoverPending'){
        $recovery=Recover-Qwen36ConversationPendingRequest -ConversationId $ConversationId -BasePath $BasePath
        # Outcome and Reason are not present on every valid recovery result.
        # Read them through PSObject.Properties to remain safe under StrictMode.
        $outcomeProperty=$recovery.PSObject.Properties['Outcome']
        $reasonProperty=$recovery.PSObject.Properties['Reason']
        $outcome=if($null -ne $outcomeProperty){[string]$outcomeProperty.Value}else{''}
        $reason=if($null -ne $reasonProperty){[string]$reasonProperty.Value}else{''}
        Write-WorkerResult ([ordered]@{
            Status=[string]$recovery.Status
            Recovered=[bool]$recovery.Recovered
            Outcome=$outcome
            Reason=$reason
        })
        exit 0
    }

    if($Mode -eq 'Busy'){
        $result=Enter-Qwen36InteractiveLease -ConversationId $ConversationId -RequestId $RequestId -PayloadSha256 $payload -BasePath $BasePath
        Write-WorkerResult ([ordered]@{Status=[string]$result.Status;Reason=[string]$result.Reason})
        if($result.Status -eq 'Admitted'){
            Complete-Qwen36InteractiveLease -Lease $result.Lease -Outcome RejectedBeforeDispatch -Reason 'Busy-worker cleanup.'
        }
        exit 0
    }

    if($Mode -eq 'HoldForBusy'){
        $result=Enter-Qwen36InteractiveLease -ConversationId $ConversationId -RequestId $RequestId -PayloadSha256 $payload -BasePath $BasePath
        if($result.Status -ne 'Admitted'){throw ('Busy-holder could not acquire lease: '+$result.Status+' '+$result.Reason)}
        Write-WorkerResult ([ordered]@{Status=[string]$result.Status;LeaseId=[string]$result.Lease.LeaseId;OwnerPid=$PID})
        Wait-WorkerRelease -SignalPath $ReleasePath -Reason 'HoldForBusy mode'
        Complete-Qwen36InteractiveLease -Lease $result.Lease -Outcome RejectedBeforeDispatch -Reason 'Synthetic end-to-end Busy transport test cleanup.'
        exit 0
    }

    $preparedData=[ordered]@{
        RequestId=$RequestId
        UserText='Synthetic worker request; never replay.'
        RequestSha256=$payload
        InputTokens=1
        ContextTokens=4096
        ContextProfileId='CTX4096'
    }

    if($Mode -in @('CrashAfterPreDispatchRejectionPersisted','FailPreDispatchRejectionStatusPersistence','FailPreDispatchActiveStatusEventAppend')){
        # A captured mutable object keeps the call count shared across invocations
        # of this GetNewClosure() scriptblock in Windows PowerShell 5.1.
        $script:syntheticRuntimeValidationState=[pscustomobject]@{Calls=0}
        $runtimeValidator={
            param([string]$StatePath)
            $syntheticRuntimeValidationState.Calls=[int]$syntheticRuntimeValidationState.Calls+1
            if([int]$syntheticRuntimeValidationState.Calls -eq 2){
                throw 'Synthetic runtime identity revalidation failure before HTTP dispatch.'
            }
            return [pscustomobject]@{
                ApiBaseUri='http://127.0.0.1:8081'
                ApiModelId='Qwen3.6-35B-A3B-UD-Q2_K_XL'
                ContextTokens=4096
                Slots=1
            }
        }.GetNewClosure()
        $countProvider={param($ApiBaseUri,$CountRequest) return 1}.GetNewClosure()
        $persistedCallback=$null
        if($Mode -eq 'CrashAfterPreDispatchRejectionPersisted'){
            $persistedCallback={
                param($boundary)
                throw 'Synthetic process interruption after durable conversation rejection/status and before global lease release.'
            }.GetNewClosure()
        }elseif($Mode -eq 'FailPreDispatchRejectionStatusPersistence'){
            $conversationBeforeSend=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
            $script:failedConversationMetadataPath=[string]$conversationBeforeSend.MetadataPath
            $script:realQwen36AtomicWriter=(Get-Command Write-Qwen36AtomicJson).ScriptBlock
            function Write-Qwen36AtomicJson {
                param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)]$Value)
                if([string]::Equals($Path,$script:failedConversationMetadataPath,[StringComparison]::OrdinalIgnoreCase) -and [string]$Value.Status -ceq 'Active'){
                    throw 'Synthetic pre-dispatch conversation metadata persistence failure.'
                }
                & $script:realQwen36AtomicWriter -Path $Path -Value $Value
            }
        }else{
            $conversationBeforeSend=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
            $script:failedConversationEventsPath=[string]$conversationBeforeSend.EventsPath
            $script:realAppendOnlyWriter=(Get-Command Write-Qwen36AppendOnlyEvent).ScriptBlock
            $script:partialStatusAppendState=[pscustomobject]@{
                TargetPath=$script:failedConversationEventsPath
                TotalCalls=0
                TargetPathCalls=0
                TargetEventCalls=0
                InjectedFailures=0
                LastPath=''
                LastEventType=''
                LastStatus=''
            }
            function Write-Qwen36AppendOnlyEvent {
                param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)][string]$EventType,[Parameter(Mandatory=$true)]$Data)
                $state=$script:partialStatusAppendState
                $state.TotalCalls=[int]$state.TotalCalls+1
                $state.LastPath=[string]$Path
                $state.LastEventType=[string]$EventType
                $statusValue=$null
                if($Data -is [System.Collections.IDictionary]){
                    if($Data.Contains('Status')){$statusValue=$Data['Status']}
                }elseif($null -ne $Data){
                    $statusProperty=$Data.PSObject.Properties['Status']
                    if($null -ne $statusProperty){$statusValue=$statusProperty.Value}
                }
                $state.LastStatus=if($null -ne $statusValue){[string]$statusValue}else{''}
                if([string]::Equals($Path,[string]$state.TargetPath,[StringComparison]::OrdinalIgnoreCase)){
                    $state.TargetPathCalls=[int]$state.TargetPathCalls+1
                    if($EventType -ceq 'ConversationStatusChanged' -and $state.LastStatus -ceq 'Active'){
                        $state.TargetEventCalls=[int]$state.TargetEventCalls+1
                        $state.InjectedFailures=[int]$state.InjectedFailures+1
                        throw 'Synthetic pre-dispatch Active status-event append failure after metadata persistence.'
                    }
                }
                & $script:realAppendOnlyWriter -Path $Path -EventType $EventType -Data $Data
            }
        }
        [void](Send-Qwen36ConversationTurn -ConversationId $ConversationId -UserText 'Synthetic pre-dispatch fault-injection request.' -StatePath 'synthetic-runtime-state.json' -ApiBaseUri 'http://127.0.0.1:8081' -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -BasePath $BasePath -RuntimeValidator $runtimeValidator -CountTokenProvider $countProvider -RequestIdOverride $RequestId -AfterPreDispatchRejectionPersistedCallback $persistedCallback)
        throw ('Fault-injection worker unexpectedly returned from '+$Mode+'.')
    }

    if($Mode -eq 'StalePendingFirst'){
        # Deliberately model a stale pre-fix client continuation: it publishes
        # RequestPending before it owns the global lease, then pauses while a
        # second process performs legitimate no-dispatch recovery.
        [void](Add-Qwen36ConversationEvent -ConversationId $ConversationId -EventType 'RequestPrepared' -Data $preparedData -BasePath $BasePath)
        Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'RequestPending' -Reason 'Synthetic stale client wrote RequestPending before lease ownership.' -RequestId $RequestId -BasePath $BasePath
        Write-WorkerResult ([ordered]@{Status='PausedBeforeLease';OwnerPid=$PID})
        Wait-WorkerRelease -SignalPath $ReleasePath -Reason 'StalePendingFirst mode'
        $staleLease=Enter-Qwen36InteractiveLease -ConversationId $ConversationId -RequestId $RequestId -PayloadSha256 $payload -BasePath $BasePath
        if($staleLease.Status -ne 'Admitted'){throw ('Stale client could not obtain the now-free test lease: '+$staleLease.Status+' '+$staleLease.Reason)}
        $dispatchRefused=$false
        $refusalReason=''
        try{
            [void](Assert-Qwen36ConversationRequestMayDispatch -ConversationId $ConversationId -RequestId $RequestId -PayloadSha256 $payload -Lease $staleLease.Lease -BasePath $BasePath)
        }catch{
            $dispatchRefused=$true
            $refusalReason=$_.Exception.Message
        }
        if(-not $dispatchRefused){
            Complete-Qwen36InteractiveLease -Lease $staleLease.Lease -Outcome RejectedBeforeDispatch -Reason 'Test failure cleanup: stale request was unexpectedly dispatchable.'
            throw 'Stale request passed the dispatch guard after durable RequestRejectedBeforeDispatch evidence.'
        }
        Complete-Qwen36InteractiveLease -Lease $staleLease.Lease -Outcome RejectedBeforeDispatch -Reason 'Stale request was refused after durable pre-dispatch rejection evidence.'
        $conversation=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
        $leasePaths=Get-Qwen36LeasePaths -BasePath $BasePath
        $leaseEvents=@(Read-Qwen36EventLog -Path $leasePaths.EventsPath)
        Write-WorkerResult ([ordered]@{
            Status='DispatchRefusedAfterDurableRejection'
            RequestId=$RequestId
            RefusalReason=$refusalReason
            RejectionCount=@($conversation.Events|Where-Object{$_.EventType -eq 'RequestRejectedBeforeDispatch' -and [string]$_.Data.RequestId -ceq $RequestId}).Count
            DispatchCount=@($leaseEvents|Where-Object{$_.EventType -eq 'InteractiveDispatchStarted' -and [string]$_.Data.RequestId -ceq $RequestId}).Count
        })
        exit 0
    }

    if($Mode -in @('AbandonAfterLeaseAcquire','AbandonAfterRequestPrepared')){
        $partialLease=Enter-Qwen36InteractiveLease -ConversationId $ConversationId -RequestId $RequestId -PayloadSha256 $payload -BasePath $BasePath
        if($partialLease.Status -ne 'Admitted'){throw ('Partial-write worker could not acquire lease: '+$partialLease.Status+' '+$partialLease.Reason)}
        if($Mode -eq 'AbandonAfterRequestPrepared'){
            [void](Add-Qwen36ConversationEvent -ConversationId $ConversationId -EventType 'RequestPrepared' -Data $preparedData -BasePath $BasePath)
        }
        Write-WorkerResult ([ordered]@{
            Status=[string]$Mode
            LeaseId=[string]$partialLease.Lease.LeaseId
            OwnerPid=$PID
        })
        exit 0
    }

    $afterPending=$null
    if($Mode -eq 'AdmissionRaceFirst'){
        $afterPending={
            param($stage)
            Write-WorkerResult ([ordered]@{
                Status='PausedAfterRequestPending'
                RequestId=$RequestId
                LeaseId=[string]$stage.LeaseId
                OwnerPid=$PID
            })
            Wait-WorkerRelease -SignalPath $ReleasePath -Reason 'AdmissionRaceFirst mode'
        }.GetNewClosure()
    }

    $admission=Enter-Qwen36ConversationRequestLease -ConversationId $ConversationId -RequestId $RequestId -PayloadSha256 $payload -PreparedData $preparedData -BasePath $BasePath -AfterRequestPendingCallback $afterPending
    if($admission.Status -ne 'Admitted'){throw ('Worker could not enter atomic request admission: '+$admission.Status+' '+$admission.Reason)}
    $lease=$admission.Lease

    if($Mode -in @('AbandonAfterDispatch','AdmissionRaceFirst')){
        [void](Assert-Qwen36ConversationRequestMayDispatch -ConversationId $ConversationId -RequestId $RequestId -PayloadSha256 $payload -Lease $lease -BasePath $BasePath)
        [void](Start-Qwen36InteractiveDispatch -Lease $lease -Route '/v1/chat/completions')
        Set-Qwen36InteractiveRequestBytesCommitted -Lease $lease -ByteCount 12415
    }

    $finalStatus=if($Mode -eq 'AdmissionRaceFirst'){'DispatchedAndAbandoned'}else{[string]$admission.Status}
    Write-WorkerResult ([ordered]@{Status=$finalStatus;LeaseId=[string]$lease.LeaseId;OwnerPid=$PID})
    # Intentional process exit while owning the mutex: parent tests verify
    # abandoned-mutex pre-dispatch and post-dispatch recovery.
    exit 0
}catch{
    $message=[string]$_.Exception.Message
    $diagnostic=[ordered]@{
        Status='Error'
        Error=$message
        FullyQualifiedErrorId=[string]$_.FullyQualifiedErrorId
        Category=[string]$_.CategoryInfo.Category
        ScriptStackTrace=[string]$_.ScriptStackTrace
        At=[DateTime]::UtcNow.ToString('o')
    }
    if($null -ne $script:syntheticRuntimeValidationState){
        $diagnostic.RuntimeValidationCalls=[int]$script:syntheticRuntimeValidationState.Calls
    }
    if($null -ne $script:partialStatusAppendState){
        $diagnostic.PartialStatusAppendFaultInjection=[pscustomobject]@{
            TargetPath=[string]$script:partialStatusAppendState.TargetPath
            TotalCalls=[int]$script:partialStatusAppendState.TotalCalls
            TargetPathCalls=[int]$script:partialStatusAppendState.TargetPathCalls
            TargetEventCalls=[int]$script:partialStatusAppendState.TargetEventCalls
            InjectedFailures=[int]$script:partialStatusAppendState.InjectedFailures
            LastPath=[string]$script:partialStatusAppendState.LastPath
            LastEventType=[string]$script:partialStatusAppendState.LastEventType
            LastStatus=[string]$script:partialStatusAppendState.LastStatus
        }
    }
    try{Write-WorkerResult $diagnostic}catch{}
    Write-Error ('LEASE_WORKER_FAILURE: '+$message+' | '+[string]$_.ScriptStackTrace) -ErrorAction Continue
    exit 1
}
