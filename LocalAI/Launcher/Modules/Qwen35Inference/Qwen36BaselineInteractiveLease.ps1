Set-StrictMode -Version 2.0

function Get-Qwen36LeasePaths {
    param([string]$BasePath = '')
    $root = Get-Qwen36BaselineDataRoot -BasePath $BasePath
    $folder = Join-Path $root 'InteractiveLease'
    return [pscustomobject]@{
        Root = $folder
        ActivePath = (Join-Path $folder 'active.json')
        EventsPath = (Join-Path $folder 'events.jsonl')
        ArchivePath = (Join-Path $folder 'Archive')
        MutexName = 'Local\LocalAI.Qwen36.InteractiveGeneration.v1'
    }
}

function Write-Qwen36LeaseEvent {
    param([string]$BasePath='',[string]$EventType,$Data)
    $paths = Get-Qwen36LeasePaths -BasePath $BasePath
    return Write-Qwen36AppendOnlyEvent -Path $paths.EventsPath -EventType $EventType -Data $Data
}

function Get-Qwen36LeaseActive {
    param([string]$BasePath='')
    $paths = Get-Qwen36LeasePaths -BasePath $BasePath
    if (-not (Test-Path -LiteralPath $paths.ActivePath -PathType Leaf)) {
        return [pscustomobject]@{SchemaVersion=1;Status='Free';UpdatedAtUtc='';RequestId='';ConversationId=''}
    }
    $active = Get-Content -LiteralPath $paths.ActivePath -Raw -Encoding UTF8 | ConvertFrom-Json
    if ([int]$active.SchemaVersion -ne 1 -or [string]$active.Status -notin @('Free','Acquired','DispatchStarted','RequestBytesCommitted','OutcomeUnknown','TerminalFailure','Completed')) {
        throw 'Interactive lease journal schema/state is invalid; preserved and blocked.'
    }
    return $active
}

function Set-Qwen36LeaseActive {
    param([Parameter(Mandatory=$true)]$State,[string]$BasePath='')
    $paths=Get-Qwen36LeasePaths -BasePath $BasePath
    if(-not(Test-Path -LiteralPath $paths.Root -PathType Container)){New-Item -ItemType Directory -Path $paths.Root -Force|Out-Null}
    $State.UpdatedAtUtc=[DateTime]::UtcNow.ToString('o')
    $names=@('SchemaVersion','Status','LeaseId','RequestId','ConversationId','PayloadSha256','OwnerPid','OwnerThreadId','AcquiredAtUtc','UpdatedAtUtc','DispatchId','RequestBytesCommitted','Outcome','ResponseSha256','HttpStatus','Reason','TerminalAtUtc')
    $record=[ordered]@{}
    foreach($name in $names){$property=$State.PSObject.Properties[$name];if($null -ne $property){$record[$name]=$property.Value}}
    Write-Qwen36AtomicJson -Path $paths.ActivePath -Value $record
}
function Get-Qwen36ConversationTerminalEvidence {
    param([string]$ConversationId,[string]$RequestId,[string]$BasePath='')
    if ([string]::IsNullOrWhiteSpace($ConversationId) -or [string]::IsNullOrWhiteSpace($RequestId)) { return $null }
    $conversation = Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
    foreach ($event in $conversation.Events) {
        $eventRequestId=''
        if($null -ne $event.Data.PSObject.Properties['RequestId']){$eventRequestId=[string]$event.Data.RequestId}
        if($eventRequestId -cne $RequestId){continue}
        if ([string]$event.EventType -in @('RequestResponseReceived','RequestTerminalFailure')) { return $event }
    }
    return $null
}

function Complete-Qwen36AbandonedLease {
    param([Parameter(Mandatory=$true)]$Active,[string]$BasePath='')
    $paths = Get-Qwen36LeasePaths -BasePath $BasePath
    $requestId = [string]$Active.RequestId
    $conversationId = [string]$Active.ConversationId
    if ([string]$Active.Status -eq 'Acquired') {
        [void](Write-Qwen36LeaseEvent -BasePath $BasePath -EventType 'LeaseRejectedBeforeDispatch' -Data ([ordered]@{RequestId=$requestId;ConversationId=$conversationId;Reason='Owner process exited before dispatch was entered.'}))
        $Active.Status='Free';$Active.Outcome='RejectedBeforeDispatch';$Active.TerminalAtUtc=[DateTime]::UtcNow.ToString('o')
        Set-Qwen36LeaseActive -State $Active -BasePath $BasePath
        return [pscustomobject]@{Status='RecoveredBeforeDispatch';RequestId=$requestId;ConversationId=$conversationId}
    }
    $terminal = Get-Qwen36ConversationTerminalEvidence -ConversationId $conversationId -RequestId $requestId -BasePath $BasePath
    if ($null -ne $terminal) {
        $outcome = if ([string]$terminal.EventType -eq 'RequestResponseReceived') {'Completed'} else {'TerminalFailure'}
        [void](Write-Qwen36LeaseEvent -BasePath $BasePath -EventType 'LeaseRecoveredFromConversationTerminalEvidence' -Data ([ordered]@{RequestId=$requestId;ConversationId=$conversationId;Outcome=$outcome;ConversationEventSha256=[string]$terminal.EventSha256}))
        $Active.Status='Free';$Active.Outcome=$outcome;$Active.TerminalAtUtc=[DateTime]::UtcNow.ToString('o')
        Set-Qwen36LeaseActive -State $Active -BasePath $BasePath
        return [pscustomobject]@{Status='RecoveredTerminal';RequestId=$requestId;ConversationId=$conversationId;Outcome=$outcome}
    }
    $Active.Status='OutcomeUnknown';$Active.Outcome='OutcomeUnknown';$Active.Reason='The lease owner exited after entering HTTP dispatch without durable terminal response evidence.'
    Set-Qwen36LeaseActive -State $Active -BasePath $BasePath
    [void](Write-Qwen36LeaseEvent -BasePath $BasePath -EventType 'LeaseOutcomeUnknownAfterOwnerExit' -Data ([ordered]@{RequestId=$requestId;ConversationId=$conversationId;Reason=$Active.Reason}))
    return [pscustomobject]@{Status='BlockedUnresolved';RequestId=$requestId;ConversationId=$conversationId;Reason=$Active.Reason}
}

function Close-Qwen36LeaseMutex {
    param($Mutex,[bool]$OwnsMutex)
    if($null -ne $Mutex){
        if($OwnsMutex){try{$Mutex.ReleaseMutex()}catch{}}
        try{$Mutex.Dispose()}catch{}
    }
}
function Enter-Qwen36InteractiveLease {
    param([Parameter(Mandatory=$true)][string]$ConversationId,[Parameter(Mandatory=$true)][string]$RequestId,[Parameter(Mandatory=$true)][string]$PayloadSha256,[string]$BasePath='')
    if($PayloadSha256 -notmatch '^[0-9a-f]{64}$'){throw 'Lease payload SHA-256 is invalid.'}
    $paths=Get-Qwen36LeasePaths -BasePath $BasePath
    if(-not(Test-Path -LiteralPath $paths.Root -PathType Container)){New-Item -ItemType Directory -Path $paths.Root -Force|Out-Null}
    $mutex=[System.Threading.Mutex]::new($false,$paths.MutexName);$ownsMutex=$false;$abandoned=$false
    try{
        try{$ownsMutex=$mutex.WaitOne(0)}catch [System.Threading.AbandonedMutexException]{$ownsMutex=$true;$abandoned=$true}
        if(-not $ownsMutex){$mutex.Dispose();return [pscustomobject]@{Status='Busy';Lease=$null;Reason='Another participating interactive client holds the Qwen generation lane. No dispatch was made.'}}
        $active=Get-Qwen36LeaseActive -BasePath $BasePath
        if(-not $abandoned -and [string]$active.Status -ne 'Free'){
            $recordedOwnerPid=0
            try{$recordedOwnerPid=[int]$active.OwnerPid}catch{$recordedOwnerPid=0}
            if($recordedOwnerPid -gt 0){
                $recordedOwner=Get-Process -Id $recordedOwnerPid -ErrorAction SilentlyContinue
                if($null -eq $recordedOwner){
                    # Some Windows PowerShell/.NET shutdown paths close the mutex handle
                    # without surfacing AbandonedMutexException to the next waiter.
                    # A missing recorded owner PID proves that this lease process is gone;
                    # a reused/live PID remains present and therefore blocks recovery.
                    $abandoned=$true
                }
            }
        }
        if($abandoned -and [string]$active.Status -ne 'Free'){
            $recovery=Complete-Qwen36AbandonedLease -Active $active -BasePath $BasePath
            if($recovery.Status -eq 'BlockedUnresolved'){
                Close-Qwen36LeaseMutex -Mutex $mutex -OwnsMutex $ownsMutex;$ownsMutex=$false
                return [pscustomobject]@{Status='BlockedUnresolved';Lease=$null;Reason=$recovery.Reason;RequestId=$RequestId;PreviousRequestId=$recovery.RequestId}
            }
            $active=Get-Qwen36LeaseActive -BasePath $BasePath
        }
        if([string]$active.Status -eq 'OutcomeUnknown'){
            $reason=[string]$active.Reason
            Close-Qwen36LeaseMutex -Mutex $mutex -OwnsMutex $ownsMutex;$ownsMutex=$false
            return [pscustomobject]@{Status='BlockedUnresolved';Lease=$null;Reason=$reason;PreviousRequestId=[string]$active.RequestId}
        }
        if([string]$active.Status -ne 'Free'){
            $status=[string]$active.Status
            Close-Qwen36LeaseMutex -Mutex $mutex -OwnsMutex $ownsMutex;$ownsMutex=$false
            return [pscustomobject]@{Status='Blocked';Lease=$null;Reason=('Persistent lease state is not free: '+$status)}
        }
        $lease=[pscustomobject]@{
            SchemaVersion=1;Status='Acquired';LeaseId=[Guid]::NewGuid().ToString('N')
            RequestId=$RequestId;ConversationId=$ConversationId;PayloadSha256=$PayloadSha256
            OwnerPid=$PID;OwnerThreadId=[Threading.Thread]::CurrentThread.ManagedThreadId
            AcquiredAtUtc=[DateTime]::UtcNow.ToString('o');UpdatedAtUtc=[DateTime]::UtcNow.ToString('o')
            DispatchId='';RequestBytesCommitted=0;Outcome='InProgress';ResponseSha256='';HttpStatus=0;Reason='';TerminalAtUtc=''
        }
        Set-Qwen36LeaseActive -State $lease -BasePath $BasePath
        [void](Write-Qwen36LeaseEvent -BasePath $BasePath -EventType 'InteractiveLeaseAcquired' -Data ([ordered]@{LeaseId=$lease.LeaseId;RequestId=$RequestId;ConversationId=$ConversationId;PayloadSha256=$PayloadSha256;OwnerPid=$PID}))
        $lease|Add-Member -NotePropertyName Mutex -NotePropertyValue $mutex
        $lease|Add-Member -NotePropertyName BasePath -NotePropertyValue $BasePath
        return [pscustomobject]@{Status='Admitted';Lease=$lease;Reason='Experimental interactive generation lease acquired.'}
    }catch{
        Close-Qwen36LeaseMutex -Mutex $mutex -OwnsMutex $ownsMutex;$ownsMutex=$false
        throw
    }
}

function Recover-Qwen36AbandonedInteractiveLease {
    param([string]$BasePath='')
    $paths=Get-Qwen36LeasePaths -BasePath $BasePath
    $mutex=[System.Threading.Mutex]::new($false,$paths.MutexName);$owns=$false;$abandoned=$false
    try{
        try{$owns=$mutex.WaitOne(0)}catch [System.Threading.AbandonedMutexException]{$owns=$true;$abandoned=$true}
        if(-not $owns){return [pscustomobject]@{Status='Busy';Recovered=$false;Reason='A participating interactive client still holds the generation lane.'}}
        $active=Get-Qwen36LeaseActive -BasePath $BasePath
        if([string]$active.Status -eq 'Free'){return [pscustomobject]@{Status='Free';Recovered=$false}}
        $recovery=Complete-Qwen36AbandonedLease -Active $active -BasePath $BasePath
        return $recovery
    }finally{
        if($owns){try{$mutex.ReleaseMutex()}catch{}}
        $mutex.Dispose()
    }
}

function Assert-Qwen36LeaseOwner {
    param([Parameter(Mandatory=$true)]$Lease)
    if ($null -eq $Lease.Mutex -or [int]$Lease.OwnerPid -ne $PID -or [int]$Lease.OwnerThreadId -ne [Threading.Thread]::CurrentThread.ManagedThreadId) {
        throw 'Interactive lease owner process/thread identity changed.'
    }
    if ([string]$Lease.Status -notin @('Acquired','DispatchStarted','RequestBytesCommitted','ResponseReceived')) {
        throw ('Interactive lease is not active: '+[string]$Lease.Status)
    }
}

function Start-Qwen36InteractiveDispatch {
    param([Parameter(Mandatory=$true)]$Lease,[Parameter(Mandatory=$true)][string]$Route)
    Assert-Qwen36LeaseOwner -Lease $Lease
    if ([string]$Lease.Status -ne 'Acquired') { throw 'An interactive lease permits exactly one dispatch.' }
    if ($Route -cne '/v1/messages/count_tokens' -and $Route -cne '/v1/chat/completions') { throw 'Interactive Qwen route is not allowlisted.' }
    $Lease.Status='DispatchStarted';$Lease.DispatchId=[Guid]::NewGuid().ToString('N')
    $paths=Get-Qwen36LeasePaths -BasePath ([string]$Lease.BasePath)
    Set-Qwen36LeaseActive -State $Lease -BasePath ([string]$Lease.BasePath)
    [void](Write-Qwen36LeaseEvent -BasePath ([string]$Lease.BasePath) -EventType 'InteractiveDispatchStarted' -Data ([ordered]@{RequestId=$Lease.RequestId;ConversationId=$Lease.ConversationId;DispatchId=$Lease.DispatchId;Route=$Route;PayloadSha256=$Lease.PayloadSha256}))
    return $Lease.DispatchId
}

function Set-Qwen36InteractiveRequestBytesCommitted {
    param([Parameter(Mandatory=$true)]$Lease,[Parameter(Mandatory=$true)][int]$ByteCount)
    Assert-Qwen36LeaseOwner -Lease $Lease
    if ([string]$Lease.Status -ne 'DispatchStarted' -or $ByteCount -lt 1) { throw 'Request bytes cannot be committed before dispatch or without a positive byte count.' }
    $Lease.Status='RequestBytesCommitted';$Lease.RequestBytesCommitted=$ByteCount
    Set-Qwen36LeaseActive -State $Lease -BasePath ([string]$Lease.BasePath)
    [void](Write-Qwen36LeaseEvent -BasePath ([string]$Lease.BasePath) -EventType 'InteractiveRequestBytesCommitted' -Data ([ordered]@{RequestId=$Lease.RequestId;DispatchId=$Lease.DispatchId;ByteCount=$ByteCount}))
}

function Complete-Qwen36InteractiveLease {
    param([Parameter(Mandatory=$true)]$Lease,[Parameter(Mandatory=$true)][ValidateSet('Completed','TerminalFailure','RejectedBeforeDispatch','OutcomeUnknown')][string]$Outcome,[string]$ResponseSha256='',[int]$HttpStatus=0,[string]$Reason='')
    Assert-Qwen36LeaseOwner -Lease $Lease
    if ($Outcome -eq 'RejectedBeforeDispatch' -and [string]$Lease.Status -ne 'Acquired') { throw 'A dispatch-entered lease cannot be rejected as pre-dispatch.' }
    if ($Outcome -eq 'OutcomeUnknown' -and [string]$Lease.Status -notin @('DispatchStarted','RequestBytesCommitted')) { throw 'OutcomeUnknown requires a dispatch-entered lease.' }
    if ($Outcome -in @('Completed','TerminalFailure') -and [string]$Lease.Status -notin @('DispatchStarted','RequestBytesCommitted')) { throw 'A terminal HTTP outcome requires a recorded dispatch.' }
    if ($Outcome -eq 'Completed' -and $ResponseSha256 -notmatch '^[0-9a-f]{64}$') { throw 'Completed response must have a SHA-256 digest.' }
    $Lease.Outcome=$Outcome;$Lease.ResponseSha256=$ResponseSha256;$Lease.HttpStatus=$HttpStatus;$Lease.Reason=$Reason;$Lease.TerminalAtUtc=[DateTime]::UtcNow.ToString('o')
    if ($Outcome -eq 'OutcomeUnknown') {
        $Lease.Status='OutcomeUnknown'
        [void](Write-Qwen36LeaseEvent -BasePath ([string]$Lease.BasePath) -EventType 'InteractiveOutcomeUnknown' -Data ([ordered]@{RequestId=$Lease.RequestId;ConversationId=$Lease.ConversationId;DispatchId=$Lease.DispatchId;Reason=$Reason}))
    } else {
        [void](Write-Qwen36LeaseEvent -BasePath ([string]$Lease.BasePath) -EventType ('Interactive'+$Outcome) -Data ([ordered]@{RequestId=$Lease.RequestId;ConversationId=$Lease.ConversationId;DispatchId=$Lease.DispatchId;ResponseSha256=$ResponseSha256;HttpStatus=$HttpStatus;Reason=$Reason}))
        $Lease.Status='Free'
    }
    Set-Qwen36LeaseActive -State $Lease -BasePath ([string]$Lease.BasePath)
    if ($Outcome -eq 'OutcomeUnknown') {
        $archivePaths=Get-Qwen36LeasePaths -BasePath ([string]$Lease.BasePath)
        $archive=Join-Path $archivePaths.ArchivePath ($Lease.RequestId+'.unknown.json')
        Write-Qwen36AtomicJson -Path $archive -Value $Lease
    }
    $mutex=$Lease.Mutex
    $Lease.Mutex=$null
    try { $mutex.ReleaseMutex() } finally { $mutex.Dispose() }
}

function Resolve-Qwen36UnknownLease {
    param(
        [Parameter(Mandatory=$true)][string]$Confirmation,
        [string]$BasePath='',
        [string]$ExpectedRequestId='',
        [string]$ExpectedConversationId=''
    )
    $required='I ACKNOWLEDGE THE PRIOR REQUEST OUTCOME IS UNKNOWN AND WILL NOT RETRY IT'
    if ($Confirmation -cne $required) { throw 'Exact unknown-outcome acknowledgement did not match; the lease remains blocked.' }
    $paths=Get-Qwen36LeasePaths -BasePath $BasePath
    $mutex=[System.Threading.Mutex]::new($false,$paths.MutexName)
    $owns=$false
    try {
        try { $owns=$mutex.WaitOne(0) }
        catch [System.Threading.AbandonedMutexException] { $owns=$true }
        if (-not $owns) { throw 'Cannot reconcile while another participating interactive client holds the generation lane.' }
        $active=Get-Qwen36LeaseActive -BasePath $BasePath
        if(-not [string]::IsNullOrWhiteSpace($ExpectedRequestId) -and [string]$active.RequestId -cne $ExpectedRequestId){
            throw 'The active lease request does not match the conversation acknowledgement intent.'
        }
        if(-not [string]::IsNullOrWhiteSpace($ExpectedConversationId) -and [string]$active.ConversationId -cne $ExpectedConversationId){
            throw 'The active lease conversation does not match the conversation acknowledgement intent.'
        }
        $leaseEvents=@(Read-Qwen36EventLog -Path $paths.EventsPath)
        $alreadyAcknowledged=@($leaseEvents|Where-Object {
            $eventRequestId=if($null -ne $_.Data.PSObject.Properties['RequestId']){[string]$_.Data.RequestId}else{''}
            ($eventRequestId -ceq [string]$active.RequestId) -and $_.EventType -eq 'UnknownOutcomeAcknowledgedWithoutRetry'
        })
        if([string]$active.Status -eq 'Free'){
            if($alreadyAcknowledged.Count -gt 0){return [pscustomobject]@{Status='AlreadyAcknowledged';RequestId=[string]$active.RequestId;ConversationId=[string]$active.ConversationId}}
            throw 'Lease is free but has no matching durable no-retry acknowledgement; it cannot be reconciled automatically.'
        }
        if([string]$active.Status -cne 'OutcomeUnknown') { throw ('No unresolved unknown outcome exists; current lease status='+[string]$active.Status) }
        if($alreadyAcknowledged.Count -eq 0){
            [void](Write-Qwen36LeaseEvent -BasePath $BasePath -EventType 'UnknownOutcomeAcknowledgedWithoutRetry' -Data ([ordered]@{RequestId=$active.RequestId;ConversationId=$active.ConversationId;DispatchId=$active.DispatchId;ResponseSha256=$active.ResponseSha256;AcknowledgedAtUtc=[DateTime]::UtcNow.ToString('o')}))
        }
        # The conversation's acknowledgement intent is already durable before this global block is released.
        $active.Status='Free';$active.Outcome='OutcomeUnknownAcknowledged';$active.Reason='Operator acknowledged unknown outcome; no replay was made.'
        Set-Qwen36LeaseActive -State $active -BasePath $BasePath
        return [pscustomobject]@{Status='Acknowledged';RequestId=[string]$active.RequestId;ConversationId=[string]$active.ConversationId}
    } finally {
        if ($owns) { try { $mutex.ReleaseMutex() } catch { } }
        $mutex.Dispose()
    }
}
