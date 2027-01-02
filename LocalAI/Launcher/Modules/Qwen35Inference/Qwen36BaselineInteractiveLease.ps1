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
        return [pscustomobject]@{SchemaVersion=1;Status='Free';UpdatedAtUtc='';RequestId='';ConversationId='';LeaseId='';DispatchId='';OwnerPid=0;OwnerThreadId=0;OwnerProcessStartTimeUtc='';AcquiredAtUtc='';PayloadSha256='';RequestBytesCommitted=0;Reason=''}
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
    $names=@('SchemaVersion','Status','LeaseId','RequestId','ConversationId','PayloadSha256','OwnerPid','OwnerThreadId','OwnerProcessStartTimeUtc','AdmissionProtocol','AcquiredAtUtc','UpdatedAtUtc','DispatchId','RequestBytesCommitted','Outcome','ResponseSha256','HttpStatus','Reason','TerminalAtUtc')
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


function Get-Qwen36LeaseIdentitySummary {
    param([Parameter(Mandatory=$true)]$Active)
    $ownerPid=0;$ownerThreadId=0;$bytes=0
    try{$ownerPid=[int]$Active.OwnerPid}catch{}
    try{$ownerThreadId=[int]$Active.OwnerThreadId}catch{}
    try{$bytes=[int]$Active.RequestBytesCommitted}catch{}
    $ownerProcessStartTimeUtc=''
    $ownerStartProperty=$Active.PSObject.Properties['OwnerProcessStartTimeUtc']
    if($null -ne $ownerStartProperty){$ownerProcessStartTimeUtc=[string]$ownerStartProperty.Value}
    return [pscustomobject]@{
        RequestId=[string]$Active.RequestId
        ConversationId=[string]$Active.ConversationId
        OwnerPid=$ownerPid
        OwnerThreadId=$ownerThreadId
        OwnerProcessStartTimeUtc=$ownerProcessStartTimeUtc
        LeaseId=[string]$Active.LeaseId
        DispatchId=[string]$Active.DispatchId
        Status=[string]$Active.Status
        AcquiredAtUtc=[string]$Active.AcquiredAtUtc
        UpdatedAtUtc=[string]$Active.UpdatedAtUtc
        RequestBytesCommitted=$bytes
        PayloadSha256=[string]$Active.PayloadSha256
        Reason=[string]$Active.Reason
    }
}

function Test-Qwen36LeaseIdentityMatches {
    param([Parameter(Mandatory=$true)]$Active,[Parameter(Mandatory=$true)]$Expected)
    foreach($fieldName in @('RequestId','ConversationId','LeaseId','DispatchId','OwnerPid','OwnerThreadId','OwnerProcessStartTimeUtc','PayloadSha256')){
        $activeField=$Active.PSObject.Properties[$fieldName]
        $expectedField=$Expected.PSObject.Properties[$fieldName]
        if($null -eq $activeField -or $null -eq $expectedField){return $false}
        if(-not [string]::Equals([string]$activeField.Value,[string]$expectedField.Value,[System.StringComparison]::Ordinal)){return $false}
    }
    return $true
}

function Get-Qwen36LeaseOwnerState {
    param([Parameter(Mandatory=$true)]$Active)
    $ownerPid=0
    try{$ownerPid=[int]$Active.OwnerPid}catch{}
    if($ownerPid -le 0){return [pscustomobject]@{State='Unverifiable';Reason='The persisted lease OwnerPid is missing or invalid.'}}
    $process=$null
    try{$process=[System.Diagnostics.Process]::GetProcessById($ownerPid)}
    catch [System.ArgumentException]{return [pscustomobject]@{State='Exited';Reason='The recorded owner PID is no longer present.'}}
    catch{return [pscustomobject]@{State='Unverifiable';Reason=('Could not inspect the recorded owner PID: '+$_.Exception.Message)}}
    try{
        $property=$Active.PSObject.Properties['OwnerProcessStartTimeUtc']
        if($null -eq $property -or [string]::IsNullOrWhiteSpace([string]$property.Value)){
            return [pscustomobject]@{State='IdentityUnavailable';Reason='The owner PID is live but this lease predates persisted process-start identity; PID reuse cannot be excluded.'}
        }
        $recorded=[DateTime]::Parse([string]$property.Value,[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::RoundtripKind).ToUniversalTime()
        $actual=$process.StartTime.ToUniversalTime()
        if($actual.Ticks -ne $recorded.Ticks){
            return [pscustomobject]@{State='PidReused';Reason=('PID '+$ownerPid+' now belongs to a different process instance; the recorded process-start identity does not match.')}
        }
        return [pscustomobject]@{State='Running';Reason='The exact recorded owner process instance is still running.'}
    }catch{
        return [pscustomobject]@{State='Unverifiable';Reason=('Could not verify recorded owner process identity: '+$_.Exception.Message)}
    }finally{
        if($null -ne $process){$process.Dispose()}
    }
}

function Get-Qwen36LeaseAdmissionProtocol {
    # This classifies persisted admission shape only; it cannot identify an exact historical package version.
    param([Parameter(Mandatory=$true)]$Active,[Parameter(Mandatory=$true)]$AcquiredEvent)
    $data=$AcquiredEvent.Data
    if($null -eq $data){throw 'Lease acquisition data is missing; the global lane remains blocked.'}

    $activeMarker=$Active.PSObject.Properties['AdmissionProtocol']
    $eventMarker=$data.PSObject.Properties['AdmissionProtocol']
    if(($null -eq $activeMarker) -xor ($null -eq $eventMarker)){
        throw 'Admission protocol marker is present in only one of active.json or InteractiveLeaseAcquired; the global lane remains blocked.'
    }

    $actualFields=@($data.PSObject.Properties|ForEach-Object{[string]$_.Name}|Sort-Object -CaseSensitive)
    $legacyFields=@('ConversationId','LeaseId','OwnerPid','PayloadSha256','RequestId')
    $currentFields=@('ConversationId','LeaseId','OwnerPid','OwnerProcessStartTimeUtc','OwnerThreadId','PayloadSha256','RequestId')
    $markedCurrentFields=@('AdmissionProtocol','ConversationId','LeaseId','OwnerPid','OwnerProcessStartTimeUtc','OwnerThreadId','PayloadSha256','RequestId')
    [Array]::Sort($legacyFields,[StringComparer]::Ordinal)
    [Array]::Sort($currentFields,[StringComparer]::Ordinal)
    [Array]::Sort($markedCurrentFields,[StringComparer]::Ordinal)

    $protocol=''
    if($null -ne $activeMarker -and $null -ne $eventMarker){
        if([string]$activeMarker.Value -cne 'Qwen36LeaseFirstV1' -or [string]$eventMarker.Value -cne 'Qwen36LeaseFirstV1'){
            throw 'Interactive lease admission protocol marker is unknown or contradictory; the global lane remains blocked.'
        }
        if(($actualFields -join '|') -cne ($markedCurrentFields -join '|')){
            throw 'Marker-bearing lease-first acquisition does not have the complete exact v0.1.6 identity field profile.'
        }
        $protocol='Qwen36LeaseFirstV1'
    }elseif(($actualFields -join '|') -ceq ($legacyFields -join '|')){
        $protocol='LegacyPreparedPendingLease'
    }elseif(($actualFields -join '|') -ceq ($currentFields -join '|')){
        $protocol='Qwen36LeaseFirstV1'
    }else{
        throw 'Lease acquisition field profile is partial, mixed, or unknown; the global lane remains blocked.'
    }

    $activeRequired=@('RequestId','ConversationId','LeaseId','PayloadSha256','OwnerPid','OwnerThreadId')
    foreach($name in $activeRequired){
        if($null -eq $Active.PSObject.Properties[$name]){
            throw ('Active lease identity is missing '+$name+'; the global lane remains blocked.')
        }
    }

    $requestId=[string]$Active.RequestId
    $conversationId=[string]$Active.ConversationId
    $leaseId=[string]$Active.LeaseId
    $payloadSha=[string]$Active.PayloadSha256
    if($requestId -notmatch '^[0-9a-fA-F]{32}$' -or
       $conversationId -notmatch '^[0-9a-fA-F]{32}$' -or
       $leaseId -notmatch '^[0-9a-fA-F]{32}$' -or
       $payloadSha -notmatch '^[0-9a-fA-F]{64}$'){
        throw 'Active lease identity or payload digest is malformed; the global lane remains blocked.'
    }

    try{
        $activeOwnerPid=[int]$Active.OwnerPid
        $activeOwnerThreadId=[int]$Active.OwnerThreadId
        $eventOwnerPid=[int]$data.OwnerPid
    }catch{
        throw 'Lease acquisition OwnerPid/OwnerThreadId identity is malformed; the global lane remains blocked.'
    }
    if($activeOwnerPid -le 0 -or $activeOwnerThreadId -le 0 -or $eventOwnerPid -le 0){
        throw 'Lease acquisition OwnerPid/OwnerThreadId identity is not positive; the global lane remains blocked.'
    }
    if([string]$data.RequestId -cne $requestId -or
       [string]$data.ConversationId -cne $conversationId -or
       [string]$data.LeaseId -cne $leaseId -or
       [string]$data.PayloadSha256 -cne $payloadSha -or
       $eventOwnerPid -ne $activeOwnerPid){
        throw 'Lease acquisition record does not match the active RequestId/ConversationId/LeaseId/PayloadSha256/OwnerPid tuple; the global lane remains blocked.'
    }

    if($protocol -ceq 'LegacyPreparedPendingLease'){
        if($null -ne $Active.PSObject.Properties['OwnerProcessStartTimeUtc']){
            throw 'Legacy admission record contains a current-only process-start identity field; the admission shape is mixed and remains blocked.'
        }
    }else{
        $activeStart=$Active.PSObject.Properties['OwnerProcessStartTimeUtc']
        $eventStart=$data.PSObject.Properties['OwnerProcessStartTimeUtc']
        $eventThread=$data.PSObject.Properties['OwnerThreadId']
        if($null -eq $activeStart -or $null -eq $eventStart -or $null -eq $eventThread){
            throw 'Lease-first admission is missing its complete process/thread identity tuple; the global lane remains blocked.'
        }
        $activeStartText=[string]$activeStart.Value
        $eventStartText=[string]$eventStart.Value
        if([string]::IsNullOrWhiteSpace($activeStartText) -or $activeStartText -cne $eventStartText){
            throw 'Lease-first acquisition process-start identity does not match active.json; the global lane remains blocked.'
        }
        try{
            [void]([DateTime]::Parse($activeStartText,[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::RoundtripKind))
            $eventThreadId=[int]$eventThread.Value
        }catch{
            throw 'Lease-first process-start/owner-thread identity is malformed; the global lane remains blocked.'
        }
        if($eventThreadId -le 0 -or $eventThreadId -ne $activeOwnerThreadId){
            throw 'Lease-first acquisition owner-thread identity does not match active.json; the global lane remains blocked.'
        }
    }
    return $protocol
}

function Get-Qwen36ConversationRequestRecoveryEvidence {
    param([Parameter(Mandatory=$true)]$Active,[string]$BasePath='')
    $requestId=[string]$Active.RequestId
    $conversationId=[string]$Active.ConversationId
    if($requestId -notmatch '^[0-9a-fA-F]{32}$' -or $conversationId -notmatch '^[0-9a-fA-F]{32}$'){
        throw 'Lease recovery identity is malformed; the global lane remains blocked.'
    }
    $conversation=Get-Qwen36Conversation -ConversationId $conversationId -BasePath $BasePath
    if([string]$conversation.Metadata.ConversationId -cne $conversationId){
        throw 'Lease ConversationId does not match the canonical conversation metadata identity; the global lane remains blocked.'
    }
    if([string]$conversation.Metadata.Status -notin @('RequestPending','OutcomeUnknown','Active')){
        throw ('Prior conversation status cannot be reconciled safely: '+[string]$conversation.Metadata.Status+'.')
    }
    $prepared=@($conversation.Events|Where-Object {
        $_.EventType -eq 'RequestPrepared' -and [string]$_.Data.RequestId -ceq $requestId
    })
    if($prepared.Count -ne 1){throw ('Expected exactly one matching RequestPrepared event; found '+$prepared.Count+'. The global lane remains blocked.')}
    $preparedHash=[string]$prepared[0].Data.RequestSha256
    if($preparedHash -notmatch '^[0-9a-fA-F]{64}$' -or $preparedHash -cne [string]$Active.PayloadSha256){
        throw 'The prepared-request hash does not match the active lease payload hash; the global lane remains blocked.'
    }

    $leasePaths=Get-Qwen36LeasePaths -BasePath $BasePath
    $leaseEvents=@(Read-Qwen36EventLog -Path $leasePaths.EventsPath)
    $forRequest=@($leaseEvents|Where-Object {
        $rid=if($null -ne $_.Data.PSObject.Properties['RequestId']){[string]$_.Data.RequestId}else{''}
        $rid -ceq $requestId
    })
    $statusHistory=Get-Qwen36ConversationRequestStatusHistory -Conversation $conversation -RequestId $requestId
    $requestPending=@($statusHistory.RequestPendingEvents)
    if($requestPending.Count -gt 1){throw 'Duplicate RequestPending status records exist for the prior request; the global lane remains blocked.'}
    if([string]$conversation.Metadata.Status -ceq 'RequestPending' -and $statusHistory.ActiveEvents.Count -gt 0){
        throw 'Conversation metadata is RequestPending while the matching status journal records Active; the global lane remains blocked.'
    }
    $metadataRequestMatches=([string]$conversation.Metadata.LastRequestId -ceq $requestId)
    if(-not $metadataRequestMatches -and -not (
        [string]$Active.Status -ceq 'Acquired' -and
        [string]$conversation.Metadata.Status -ceq 'Active' -and
        $statusHistory.Events.Count -eq 0
    )){
        throw 'Lease RequestId does not match conversation metadata; only a proven acquired-only, pre-status interrupted admission may retain the prior metadata RequestId.'
    }

    $acquired=@($forRequest|Where-Object {$_.EventType -eq 'InteractiveLeaseAcquired'})
    $relatedAcquired=@($leaseEvents|Where-Object{
        if([string]$_.EventType -cne 'InteractiveLeaseAcquired'){return $false}
        $rid='';$lid=''
        if($null -ne $_.Data -and $null -ne $_.Data.PSObject.Properties['RequestId']){$rid=[string]$_.Data.RequestId}
        if($null -ne $_.Data -and $null -ne $_.Data.PSObject.Properties['LeaseId']){$lid=[string]$_.Data.LeaseId}
        ($rid -ceq $requestId) -or ($lid -ceq [string]$Active.LeaseId)
    })
    if($acquired.Count -ne 1 -or $relatedAcquired.Count -ne 1){
        throw ('Expected exactly one acquisition record associated with the exact RequestId/LeaseId; found '+$relatedAcquired.Count+'.')
    }
    $admissionProtocol=Get-Qwen36LeaseAdmissionProtocol -Active $Active -AcquiredEvent $acquired[0]

    if($requestPending.Count -eq 0){
        if([string]$Active.Status -cne 'Acquired'){throw 'The RequestPending status event is missing after dispatch; the global lane remains blocked.'}
        if($admissionProtocol -ceq 'LegacyPreparedPendingLease'){throw 'Legacy prepared-before-lease admission requires its unique RequestPending status record; the global lane remains blocked.'}
        if([string]$conversation.Metadata.Status -notin @('Active','RequestPending')){throw 'A partial pre-dispatch request has an unsupported conversation status.'}
        if([string]$conversation.Metadata.Status -eq 'RequestPending' -and [string]$conversation.Metadata.LastRequestId -cne $requestId){throw 'Partial RequestPending metadata identifies a different RequestId.'}
    }

    # Sequence values are local to their own append-only journals. Only compare
    # conversation Sequence values to one another and lease Sequence values to
    # one another; the cross-journal admission order is established by timestamps.
    if($requestPending.Count -eq 1 -and [int]$prepared[0].Sequence -ge [int]$requestPending[0].Sequence){
        throw 'Prepared request and RequestPending status are not in the required conversation-journal sequence.'
    }

    $dispatch=@($forRequest|Where-Object {$_.EventType -eq 'InteractiveDispatchStarted'})
    $bytes=@($forRequest|Where-Object {$_.EventType -eq 'InteractiveRequestBytesCommitted'})
    $relatedDispatch=@($leaseEvents|Where-Object{
        if([string]$_.EventType -cne 'InteractiveDispatchStarted'){return $false}
        $rid='';$did=''
        if($null -ne $_.Data -and $null -ne $_.Data.PSObject.Properties['RequestId']){$rid=[string]$_.Data.RequestId}
        if($null -ne $_.Data -and $null -ne $_.Data.PSObject.Properties['DispatchId']){$did=[string]$_.Data.DispatchId}
        ($rid -ceq $requestId) -or (-not [string]::IsNullOrWhiteSpace([string]$Active.DispatchId) -and $did -ceq [string]$Active.DispatchId)
    })
    $relatedBytes=@($leaseEvents|Where-Object{
        if([string]$_.EventType -cne 'InteractiveRequestBytesCommitted'){return $false}
        $rid='';$did=''
        if($null -ne $_.Data -and $null -ne $_.Data.PSObject.Properties['RequestId']){$rid=[string]$_.Data.RequestId}
        if($null -ne $_.Data -and $null -ne $_.Data.PSObject.Properties['DispatchId']){$did=[string]$_.Data.DispatchId}
        ($rid -ceq $requestId) -or (-not [string]::IsNullOrWhiteSpace([string]$Active.DispatchId) -and $did -ceq [string]$Active.DispatchId)
    })

    $knownUnknown=@($forRequest|Where-Object {$_.EventType -eq 'InteractiveOutcomeUnknown'})
    if($knownUnknown.Count -gt 1){throw 'Duplicate InteractiveOutcomeUnknown events exist for the prior request; the global lane remains blocked.'}
    if($knownUnknown.Count -eq 1 -and (
        [string]$knownUnknown[0].Data.ConversationId -cne $conversationId -or
        [string]$knownUnknown[0].Data.DispatchId -cne [string]$Active.DispatchId)){
        throw 'InteractiveOutcomeUnknown evidence does not match the active lease identity.'
    }

    $activeBytes=0
    try{$activeBytes=[int]$Active.RequestBytesCommitted}catch{throw 'Active RequestBytesCommitted count is malformed; the global lane remains blocked.'}
    if($activeBytes -lt 0){throw 'Active RequestBytesCommitted count is negative; the global lane remains blocked.'}
    if([string]$Active.Status -eq 'Acquired'){
        if($dispatch.Count -ne 0 -or $relatedDispatch.Count -ne 0 -or $bytes.Count -ne 0 -or $relatedBytes.Count -ne 0 -or $activeBytes -ne 0){
            throw 'Acquired lease contains dispatch evidence; the global lane remains blocked due to contradictory state.'
        }
    }else{
        if($dispatch.Count -ne 1 -or $relatedDispatch.Count -ne 1){
            throw ('Expected exactly one dispatch-start record associated with the exact RequestId/DispatchId; found '+$relatedDispatch.Count+'.')
        }
        $dispatchFields=@($dispatch[0].Data.PSObject.Properties|ForEach-Object{[string]$_.Name}|Sort-Object -CaseSensitive)
        $expectedDispatchFields=@('ConversationId','DispatchId','PayloadSha256','RequestId','Route')
        [Array]::Sort($expectedDispatchFields,[StringComparer]::Ordinal)
        if(($dispatchFields -join '|') -cne ($expectedDispatchFields -join '|')){
            throw 'InteractiveDispatchStarted has a partial, mixed or unknown field profile; the global lane remains blocked.'
        }
        if([string]$Active.DispatchId -notmatch '^[0-9a-fA-F]{32}$' -or
           [string]$dispatch[0].Data.RequestId -cne $requestId -or
           [string]$dispatch[0].Data.Route -cne '/v1/chat/completions' -or
           [string]$dispatch[0].Data.PayloadSha256 -cne [string]$Active.PayloadSha256){
            throw 'Dispatch route/request/payload does not match the active generation request.'
        }
        if([string]$dispatch[0].Data.ConversationId -cne $conversationId -or [string]$dispatch[0].Data.DispatchId -cne [string]$Active.DispatchId){
            throw 'Dispatch record does not match the active lease identity; the global lane remains blocked.'
        }
        if([int]$dispatch[0].Sequence -le [int]$acquired[0].Sequence){
            throw 'Dispatch-start event does not follow lease acquisition in the global lease journal.'
        }
        if($activeBytes -gt 0){
            if($bytes.Count -ne 1 -or $relatedBytes.Count -ne 1){
                throw 'Expected exactly one request-bytes-committed record for the exact request/dispatch.'
            }
            $bytesFields=@($bytes[0].Data.PSObject.Properties|ForEach-Object{[string]$_.Name}|Sort-Object -CaseSensitive)
            $expectedBytesFields=@('ByteCount','DispatchId','RequestId')
            [Array]::Sort($expectedBytesFields,[StringComparer]::Ordinal)
            if(($bytesFields -join '|') -cne ($expectedBytesFields -join '|')){
                throw 'InteractiveRequestBytesCommitted has a partial, mixed or unknown field profile.'
            }
            if([int]$bytes[0].Sequence -le [int]$dispatch[0].Sequence -or
               [string]$bytes[0].Data.RequestId -cne $requestId -or
               [string]$bytes[0].Data.DispatchId -cne [string]$Active.DispatchId -or
               [int]$bytes[0].Data.ByteCount -ne $activeBytes){
                throw 'Request-bytes-committed journal evidence does not match the exact active lease/dispatch; the global lane remains blocked.'
            }
        }elseif($bytes.Count -ne 0 -or $relatedBytes.Count -ne 0){
            throw 'Lease has request-bytes-committed event evidence but active state records zero bytes; the global lane remains blocked.'
        }
        if([string]$Active.Status -ceq 'RequestBytesCommitted' -and $activeBytes -le 0){
            throw 'RequestBytesCommitted active status requires a positive committed byte count.'
        }
    }

    try{
        $preparedAt=([DateTime]::Parse([string]$prepared[0].AtUtc,[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::RoundtripKind)).ToUniversalTime()
        $acquiredAt=([DateTime]::Parse([string]$acquired[0].AtUtc,[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::RoundtripKind)).ToUniversalTime()
        $activeAcquiredAt=([DateTime]::Parse([string]$Active.AcquiredAtUtc,[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::RoundtripKind)).ToUniversalTime()
        if($requestPending.Count -eq 1){
            $requestPendingAt=([DateTime]::Parse([string]$requestPending[0].AtUtc,[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::RoundtripKind)).ToUniversalTime()
        }
        if($dispatch.Count -eq 1){
            $dispatchAt=([DateTime]::Parse([string]$dispatch[0].AtUtc,[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::RoundtripKind)).ToUniversalTime()
        }
        if($bytes.Count -eq 1){
            $bytesAt=([DateTime]::Parse([string]$bytes[0].AtUtc,[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::RoundtripKind)).ToUniversalTime()
        }
    }catch{
        throw ('Lease/request chronology timestamp is missing or invalid; the global lane remains blocked. '+$_.Exception.Message)
    }
    if($activeAcquiredAt -gt $acquiredAt){
        throw 'active.json AcquiredAtUtc is later than its durable acquisition event; the global lane remains blocked.'
    }
    if($admissionProtocol -ceq 'LegacyPreparedPendingLease'){
        if($requestPending.Count -ne 1){
            throw 'Legacy prepared-before-lease admission requires exactly one RequestPending status record.'
        }
        if($preparedAt -ge $requestPendingAt -or
           $requestPendingAt -ge $activeAcquiredAt -or
           $activeAcquiredAt -gt $acquiredAt){
            throw 'Legacy admission timestamps must be strictly ordered RequestPrepared < RequestPending < active acquisition < InteractiveLeaseAcquired.'
        }
    }else{
        if($acquiredAt -ge $preparedAt){
            throw 'Lease-first admission timestamps must be strictly ordered InteractiveLeaseAcquired < RequestPrepared.'
        }
        if($requestPending.Count -eq 1 -and $preparedAt -ge $requestPendingAt){
            throw 'Lease-first admission timestamps must be strictly ordered RequestPrepared < RequestPending.'
        }
    }
    if($dispatch.Count -eq 1){
        if($acquiredAt -ge $dispatchAt){
            throw 'InteractiveDispatchStarted timestamp does not follow acquisition; the global lane remains blocked.'
        }
        if($bytes.Count -eq 1 -and $dispatchAt -ge $bytesAt){
            throw 'InteractiveRequestBytesCommitted timestamp does not follow dispatch; the global lane remains blocked.'
        }
        if([int]$dispatch[0].Sequence -le [int]$acquired[0].Sequence){
            throw 'Dispatch-start event does not follow lease acquisition in the global lease journal.'
        }
        if($bytes.Count -eq 1 -and [int]$bytes[0].Sequence -le [int]$dispatch[0].Sequence){
            throw 'Request-bytes-committed event does not follow dispatch in the global lease journal.'
        }
    }

    $terminal=@($conversation.Events|Where-Object {
        $rid=if($null -ne $_.Data.PSObject.Properties['RequestId']){[string]$_.Data.RequestId}else{''}
        ($_.EventType -in @('RequestResponseReceived','RequestTerminalFailure')) -and $rid -ceq $requestId
    })
    $preDispatch=@($conversation.Events|Where-Object {
        $rid=if($null -ne $_.Data.PSObject.Properties['RequestId']){[string]$_.Data.RequestId}else{''}
        ($_.EventType -in @('RequestRejectedBeforeDispatch','RequestPreflightFailed')) -and $rid -ceq $requestId
    })
    $unknown=@($conversation.Events|Where-Object {
        $rid=if($null -ne $_.Data.PSObject.Properties['RequestId']){[string]$_.Data.RequestId}else{''}
        $_.EventType -eq 'RequestOutcomeUnknown' -and $rid -ceq $requestId
    })
    $allAcknowledged=@($conversation.Events|Where-Object {
        $rid=if($null -ne $_.Data.PSObject.Properties['RequestId']){[string]$_.Data.RequestId}else{''}
        $_.EventType -eq 'RequestOutcomeUnknownAcknowledged' -and $rid -ceq $requestId
    })
    foreach($ack in $allAcknowledged){
        $noRetryProperty=$null
        if($null -ne $ack.Data){$noRetryProperty=$ack.Data.PSObject.Properties['NoRetry']}
        if($null -eq $noRetryProperty -or $noRetryProperty.Value -isnot [bool] -or -not [bool]$noRetryProperty.Value){
            throw 'A matching conversation acknowledgement must carry an actual Boolean true NoRetry value.'
        }
    }
    $acknowledged=$allAcknowledged
    $preDispatchConflict=($preDispatch.Count -gt 0 -and (
        [string]$Active.Status -cne 'Acquired' -or $dispatch.Count -gt 0 -or $bytes.Count -gt 0
    ))
    if($terminal.Count -gt 1 -or $preDispatch.Count -gt 1 -or $preDispatchConflict -or
       $unknown.Count -gt 1 -or $acknowledged.Count -gt 1 -or
       ($terminal.Count -gt 0 -and ($unknown.Count -gt 0 -or $acknowledged.Count -gt 0)) -or
       ($acknowledged.Count -gt 0 -and $unknown.Count -ne 1)){
        throw 'Prior conversation contains conflicting terminal, rejection, unknown-outcome or acknowledgement records; the global lane remains blocked.'
    }
    if($terminal.Count -gt 0 -and [string]$Active.Status -eq 'Acquired'){
        throw 'Conversation terminal evidence conflicts with an Acquired-only global lease; the global lane remains blocked.'
    }
    return [pscustomobject]@{
        Conversation=$conversation
        PreparedEvent=$prepared[0]
        AdmissionProtocol=$admissionProtocol
        TerminalEvents=$terminal
        UnknownEvents=$unknown
        AcknowledgedEvents=$acknowledged
        LeaseEvents=$leaseEvents
        LeaseEventsForRequest=$forRequest
        DispatchEvents=$dispatch
    }
}


function Get-Qwen36RequestScopedAcknowledgementRecords {
    param(
        [Parameter(Mandatory=$true)][object[]]$Events,
        [Parameter(Mandatory=$true)][string]$EventType,
        [Parameter(Mandatory=$true)][string]$RequestId,
        [Parameter(Mandatory=$true)][string]$ConversationId,
        [Parameter(Mandatory=$true)][string]$LeaseId,
        [Parameter(Mandatory=$true)][string]$DispatchId,
        [switch]$AllowLegacyConversationRecord
    )
    $records=@($Events|Where-Object{[string]$_.EventType -ceq $EventType})
    foreach($record in $records){
        $data=$record.Data
        $requestProperty=$null;$conversationProperty=$null;$leaseProperty=$null;$dispatchProperty=$null
        if($null -ne $data){
            $requestProperty=$data.PSObject.Properties['RequestId']
            $conversationProperty=$data.PSObject.Properties['ConversationId']
            $leaseProperty=$data.PSObject.Properties['LeaseId']
            $dispatchProperty=$data.PSObject.Properties['DispatchId']
        }
        if($null -eq $requestProperty -or [string]::IsNullOrWhiteSpace([string]$requestProperty.Value)){
            throw ($EventType+' acknowledgement record is missing its RequestId; recovery remains blocked.')
        }
        $recordRequestId=[string]$requestProperty.Value
        $recordLeaseId=if($null -ne $leaseProperty){[string]$leaseProperty.Value}else{''}
        $recordDispatchId=if($null -ne $dispatchProperty){[string]$dispatchProperty.Value}else{''}
        # Only the previous local-journal schema is eligible: RequestId is present
        # and ConversationId, LeaseId and DispatchId are all absent. Partial tuples
        # are malformed, not legacy.
        $recordConversationId=if($null -ne $conversationProperty){[string]$conversationProperty.Value}else{$ConversationId}
        $legacyLocalSchema=(
            $AllowLegacyConversationRecord -and
            $EventType -in @('RequestOutcomeUnknownAcknowledgementPrepared','RequestOutcomeUnknownAcknowledged') -and
            $recordRequestId -ceq $RequestId -and
            $null -eq $conversationProperty -and $null -eq $leaseProperty -and $null -eq $dispatchProperty
        )
        $hasCompleteIdentity=($null -ne $conversationProperty -and $null -ne $leaseProperty -and $null -ne $dispatchProperty)
        $associated=($recordRequestId -ceq $RequestId -or $recordLeaseId -ceq $LeaseId -or $recordDispatchId -ceq $DispatchId)
        # Reject any partial/contradictory associated record, including foreign
        # RequestIds which reuse the target LeaseId or DispatchId.
        if($associated -and -not $legacyLocalSchema -and
           (-not $hasCompleteIdentity -or
            $recordRequestId -cne $RequestId -or $recordConversationId -cne $ConversationId -or
            $recordLeaseId -cne $LeaseId -or $recordDispatchId -cne $DispatchId)){
            throw ($EventType+' acknowledgement is associated with the target RequestId/LeaseId/DispatchId but lacks or contradicts the complete request identity tuple; recovery remains blocked.')
        }
    }
    return @($records|Where-Object{[string]$_.Data.RequestId -ceq $RequestId})
}

function Get-Qwen36UnknownOutcomeIdentityEvidence {
    param(
        [Parameter(Mandatory=$true)][string]$RequestId,
        [Parameter(Mandatory=$true)][string]$ConversationId,
        [string]$BasePath='',
        [switch]$RequireGlobalAcknowledgement
    )
    if($RequestId -notmatch '^[0-9a-fA-F]{32}$' -or $ConversationId -notmatch '^[0-9a-fA-F]{32}$'){
        throw 'Unknown-outcome acknowledgement identity is malformed; recovery remains blocked.'
    }
    $paths=Get-Qwen36LeasePaths -BasePath $BasePath
    $active=Get-Qwen36LeaseActive -BasePath $BasePath
    if([string]$active.RequestId -ceq $RequestId -and [string]$active.ConversationId -cne $ConversationId){
        throw 'The current lease has the requested RequestId but a contradictory ConversationId; recovery remains blocked.'
    }

    $isCurrent=([string]$active.RequestId -ceq $RequestId -and
        [string]$active.ConversationId -ceq $ConversationId -and
        [string]$active.Status -cin @('OutcomeUnknown','OutcomeUnknownAcknowledgementPending'))
    $lease=$null
    if($isCurrent){
        $lease=$active
        # Reuse the established active-request validator for canonical conversation,
        # acquisition, dispatch, payload, process and request-byte evidence.
        [void](Get-Qwen36ConversationRequestRecoveryEvidence -Active $lease -BasePath $BasePath)
    }else{
        # Historical requests are anchored to their own immutable per-request archive.
        # Never compare their identity with a newer request in active.json.
        $archivePath=Join-Path $paths.ArchivePath ($RequestId+'.unknown.json')
        if(-not(Test-Path -LiteralPath $archivePath -PathType Leaf)){
            throw 'Historical unknown request has no per-request archived lease; recovery remains blocked.'
        }
        try{$lease=Get-Content -LiteralPath $archivePath -Raw -Encoding UTF8|ConvertFrom-Json -ErrorAction Stop}
        catch{throw ('Historical unknown lease archive is unreadable; recovery remains blocked. '+$_.Exception.Message)}
    }

    $validLeaseStatus=([string]$lease.Status -ceq 'OutcomeUnknown' -or
        ($isCurrent -and [string]$lease.Status -ceq 'OutcomeUnknownAcknowledgementPending'))
    if([string]$lease.RequestId -cne $RequestId -or [string]$lease.ConversationId -cne $ConversationId -or
       -not $validLeaseStatus){
        throw 'The archived/active lease does not identify this exact unknown RequestId and ConversationId.'
    }
    $leaseId=[string]$lease.LeaseId
    $dispatchId=[string]$lease.DispatchId
    $payloadSha=[string]$lease.PayloadSha256
    if($leaseId -notmatch '^[0-9a-fA-F]{32}$' -or $dispatchId -notmatch '^[0-9a-fA-F]{32}$' -or
       $payloadSha -notmatch '^[0-9a-fA-F]{64}$'){
        throw 'The request-scoped lease archive lacks a valid LeaseId, DispatchId or payload digest.'
    }

    $conversation=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
    if([string]$conversation.Metadata.ConversationId -cne $ConversationId){
        throw 'The conversation archive does not match its canonical ConversationId.'
    }
    $prepared=@($conversation.Events|Where-Object{
        $_.EventType -eq 'RequestPrepared' -and [string]$_.Data.RequestId -ceq $RequestId
    })
    if($prepared.Count -ne 1 -or [string]$prepared[0].Data.RequestSha256 -cne $payloadSha){
        throw 'The exact conversation RequestPrepared event is missing, duplicated or contradicts the archived payload digest.'
    }
    $statusHistory=Get-Qwen36ConversationRequestStatusHistory -Conversation $conversation -RequestId $RequestId
    $unknownStatus=@($statusHistory.Events|Where-Object{[string]$_.Data.Status -ceq 'OutcomeUnknown'})
    if($statusHistory.RequestPendingEvents.Count -ne 1 -or $unknownStatus.Count -ne 1 -or
       [int]$statusHistory.RequestPendingEvents[0].Sequence -ge [int]$unknownStatus[0].Sequence){
        throw 'Historical acknowledgement requires one ordered RequestPending -> OutcomeUnknown status history.'
    }
    $conversationUnknown=@($conversation.Events|Where-Object{
        $_.EventType -eq 'RequestOutcomeUnknown' -and [string]$_.Data.RequestId -ceq $RequestId
    })
    if($conversationUnknown.Count -ne 1){
        throw 'Exactly one matching conversation RequestOutcomeUnknown event is required.'
    }
    if([int]$conversationUnknown[0].Sequence -ge [int]$unknownStatus[0].Sequence){
        throw 'The conversation RequestOutcomeUnknown event must precede the OutcomeUnknown status transition.'
    }
    $preparedAcknowledgements=@(Get-Qwen36RequestScopedAcknowledgementRecords -Events $conversation.Events -EventType 'RequestOutcomeUnknownAcknowledgementPrepared' -RequestId $RequestId -ConversationId $ConversationId -LeaseId $leaseId -DispatchId $dispatchId -AllowLegacyConversationRecord)
    if($preparedAcknowledgements.Count -gt 1){
        throw 'Duplicate prepared no-retry acknowledgement events exist for this RequestId.'
    }
    if($preparedAcknowledgements.Count -eq 1){
        $preparedAckData=$preparedAcknowledgements[0].Data
        $preparedNoRetry=$null;$preparedConversationId=$null;$preparedLeaseId=$null;$preparedDispatchId=$null
        $preparedAtProperty=$null;$preparedTextProperty=$null
        if($null -ne $preparedAckData){
            $preparedNoRetry=$preparedAckData.PSObject.Properties['NoRetry']
            $preparedConversationId=$preparedAckData.PSObject.Properties['ConversationId']
            $preparedLeaseId=$preparedAckData.PSObject.Properties['LeaseId']
            $preparedDispatchId=$preparedAckData.PSObject.Properties['DispatchId']
            $preparedAtProperty=$preparedAckData.PSObject.Properties['PreparedAtUtc']
            $preparedTextProperty=$preparedAckData.PSObject.Properties['Acknowledgement']
        }
        $preparedUsesLegacySchema=($null -eq $preparedConversationId -and $null -eq $preparedLeaseId -and $null -eq $preparedDispatchId)
        if(-not $preparedUsesLegacySchema -and
           ($null -eq $preparedConversationId -or $null -eq $preparedLeaseId -or $null -eq $preparedDispatchId -or
            [string]$preparedConversationId.Value -cne $ConversationId -or
            [string]$preparedLeaseId.Value -cne $leaseId -or [string]$preparedDispatchId.Value -cne $dispatchId)){
            throw 'New-format prepared intent must carry the exact ConversationId, LeaseId and DispatchId tuple.'
        }
        if([string]$preparedAckData.RequestId -cne $RequestId){
            throw 'Prepared no-retry acknowledgement does not identify the exact RequestId.'
        }
        if($null -eq $preparedNoRetry -or $preparedNoRetry.Value -isnot [bool] -or -not [bool]$preparedNoRetry.Value){
            throw 'Prepared no-retry acknowledgement must contain an actual Boolean true NoRetry value.'
        }
        if($null -eq $preparedAtProperty -or [string]::IsNullOrWhiteSpace([string]$preparedAtProperty.Value) -or
           $null -eq $preparedTextProperty -or [string]::IsNullOrWhiteSpace([string]$preparedTextProperty.Value)){
            throw 'Prepared no-retry acknowledgement is missing its durable preparation timestamp or acknowledgement text.'
        }
        try{[void][DateTime]::Parse([string]$preparedAtProperty.Value,[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::RoundtripKind)}
        catch{throw 'Prepared no-retry acknowledgement has an invalid preparation timestamp.'}
        if([int]$preparedAcknowledgements[0].Sequence -le [int]$conversationUnknown[0].Sequence -or
           [int]$preparedAcknowledgements[0].Sequence -le [int]$unknownStatus[0].Sequence){
            throw 'Prepared no-retry acknowledgement must follow the exact conversation unknown event and status.'
        }
    }

    $leaseEvents=@(Read-Qwen36EventLog -Path $paths.EventsPath)
    $forRequest=@($leaseEvents|Where-Object{
        $eventRequestId=''
        if($null -ne $_.Data -and $null -ne $_.Data.PSObject.Properties['RequestId']){$eventRequestId=[string]$_.Data.RequestId}
        $eventRequestId -ceq $RequestId
    })
    $acquired=@($forRequest|Where-Object{$_.EventType -eq 'InteractiveLeaseAcquired'})
    $dispatch=@($forRequest|Where-Object{$_.EventType -eq 'InteractiveDispatchStarted'})
    if($acquired.Count -ne 1 -or $dispatch.Count -ne 1){
        throw 'Historical request requires exactly one durable acquisition and one durable dispatch record.'
    }
    $acquiredData=$acquired[0].Data
    $dispatchData=$dispatch[0].Data
    if([string]$acquiredData.LeaseId -cne $leaseId -or [string]$acquiredData.ConversationId -cne $ConversationId -or
       [string]$acquiredData.PayloadSha256 -cne $payloadSha -or [int]$acquiredData.OwnerPid -ne [int]$lease.OwnerPid){
        throw 'The archived LeaseId/ConversationId/payload/owner does not match the durable acquisition record.'
    }
    if([int]$dispatch[0].Sequence -le [int]$acquired[0].Sequence -or
       [string]$dispatchData.ConversationId -cne $ConversationId -or [string]$dispatchData.DispatchId -cne $dispatchId -or
       [string]$dispatchData.PayloadSha256 -cne $payloadSha -or [string]$dispatchData.Route -cne '/v1/chat/completions'){
        throw 'The archived DispatchId/ConversationId/payload/route does not match the durable dispatch record.'
    }
    $bytes=@($forRequest|Where-Object{$_.EventType -eq 'InteractiveRequestBytesCommitted'})
    $requestBytes=0
    try{$requestBytes=[int]$lease.RequestBytesCommitted}catch{throw 'Archived request-byte count is invalid.'}
    if($requestBytes -gt 0){
        if($bytes.Count -ne 1 -or [int]$bytes[0].Data.ByteCount -ne $requestBytes -or
           [string]$bytes[0].Data.DispatchId -cne $dispatchId -or
           [int]$bytes[0].Sequence -le [int]$dispatch[0].Sequence){
            throw 'Archived request-byte evidence is missing, duplicated or contradicts the exact DispatchId.'
        }
    }elseif($bytes.Count -ne 0){
        throw 'The lease journal records request bytes that the archive says were not committed.'
    }

    $globalUnknown=@($forRequest|Where-Object{$_.EventType -in @('InteractiveOutcomeUnknown','LeaseOutcomeUnknownAfterOwnerExit')})
    if($globalUnknown.Count -lt 1){throw 'No durable global unknown-outcome observation exists for the archived request.'}
    foreach($unknownEvent in $globalUnknown){
        $data=$unknownEvent.Data
        if($null -eq $data -or $null -eq $data.PSObject.Properties['ConversationId'] -or
           [string]$data.ConversationId -cne $ConversationId -or
           ($null -ne $data.PSObject.Properties['LeaseId'] -and [string]$data.LeaseId -cne $leaseId) -or
           ($null -ne $data.PSObject.Properties['DispatchId'] -and [string]$data.DispatchId -cne $dispatchId) -or
           [int]$unknownEvent.Sequence -le [int]$dispatch[0].Sequence){
            throw 'A global unknown-outcome observation contradicts the archived ConversationId, LeaseId or DispatchId.'
        }
    }

    # Duplicate detection is RequestId-scoped, intentionally before ConversationId
    # filtering: a duplicate under a wrong ConversationId is still a duplicate.
    $globalAcknowledgements=@(Get-Qwen36RequestScopedAcknowledgementRecords -Events $leaseEvents -EventType 'UnknownOutcomeAcknowledgedWithoutRetry' -RequestId $RequestId -ConversationId $ConversationId -LeaseId $leaseId -DispatchId $dispatchId)
    if($globalAcknowledgements.Count -gt 1){
        throw 'Duplicate global UnknownOutcomeAcknowledgedWithoutRetry events exist for this RequestId, regardless of ConversationId.'
    }
    if($globalAcknowledgements.Count -eq 1){
        $ackData=$globalAcknowledgements[0].Data
        $noRetry=$null
        if($null -ne $ackData){$noRetry=$ackData.PSObject.Properties['NoRetry']}
        if([string]$ackData.ConversationId -cne $ConversationId -or
           [string]$ackData.LeaseId -cne $leaseId -or [string]$ackData.DispatchId -cne $dispatchId -or
           $null -eq $noRetry -or $noRetry.Value -isnot [bool] -or -not [bool]$noRetry.Value -or
           [int]$globalAcknowledgements[0].Sequence -le [int](($globalUnknown|Sort-Object Sequence -Descending|Select-Object -First 1).Sequence)){
            throw 'Global no-retry acknowledgement does not identify the exact archived ConversationId, LeaseId and DispatchId after unknown outcome.'
        }
    }elseif($RequireGlobalAcknowledgement -or -not $isCurrent){
        throw 'A historical request can only recover from its already-durable exact global no-retry acknowledgement.'
    }

    $conversationAcknowledgements=@(Get-Qwen36RequestScopedAcknowledgementRecords -Events $conversation.Events -EventType 'RequestOutcomeUnknownAcknowledged' -RequestId $RequestId -ConversationId $ConversationId -LeaseId $leaseId -DispatchId $dispatchId -AllowLegacyConversationRecord)
    if($conversationAcknowledgements.Count -gt 1){throw 'Duplicate conversation no-retry acknowledgement records exist for this RequestId.'}
    if($conversationAcknowledgements.Count -eq 1){
        $conversationAckData=$conversationAcknowledgements[0].Data
        $conversationNoRetry=$null;$conversationConversationId=$null;$conversationLeaseId=$null;$conversationDispatchId=$null
        $conversationAcknowledgedAt=$null;$legacyRecoveryMarker=$null
        if($null -ne $conversationAckData){
            $conversationNoRetry=$conversationAckData.PSObject.Properties['NoRetry']
            $conversationConversationId=$conversationAckData.PSObject.Properties['ConversationId']
            $conversationLeaseId=$conversationAckData.PSObject.Properties['LeaseId']
            $conversationDispatchId=$conversationAckData.PSObject.Properties['DispatchId']
            $conversationAcknowledgedAt=$conversationAckData.PSObject.Properties['AcknowledgedAtUtc']
            $legacyRecoveryMarker=$conversationAckData.PSObject.Properties['RecoveredFromPreparedAcknowledgement']
        }
        $conversationAckUsesLegacySchema=($null -eq $conversationConversationId -and $null -eq $conversationLeaseId -and $null -eq $conversationDispatchId)
        if($null -eq $conversationNoRetry -or $conversationNoRetry.Value -isnot [bool] -or -not [bool]$conversationNoRetry.Value){
            throw 'Conversation no-retry acknowledgement must contain an actual Boolean true NoRetry value.'
        }
        if($conversationAckUsesLegacySchema){
            if($globalAcknowledgements.Count -ne 1 -or $preparedAcknowledgements.Count -ne 1 -or
               $null -eq $legacyRecoveryMarker -or $legacyRecoveryMarker.Value -isnot [bool] -or -not [bool]$legacyRecoveryMarker.Value){
                throw 'Legacy conversation acknowledgement requires its exact prepared intent, exact durable global acknowledgement and Boolean recovery marker.'
            }
        }elseif($null -eq $conversationConversationId -or $null -eq $conversationLeaseId -or $null -eq $conversationDispatchId -or
               [string]$conversationConversationId.Value -cne $ConversationId -or
               [string]$conversationLeaseId.Value -cne $leaseId -or [string]$conversationDispatchId.Value -cne $dispatchId){
            throw 'New-format conversation acknowledgement must carry the exact ConversationId, LeaseId and DispatchId tuple.'
        }
        if([string]$conversationAckData.RequestId -cne $RequestId){
            throw 'Conversation no-retry acknowledgement does not identify the exact RequestId.'
        }
        if($null -eq $conversationAcknowledgedAt -or [string]::IsNullOrWhiteSpace([string]$conversationAcknowledgedAt.Value)){
            throw 'Conversation no-retry acknowledgement is missing its durable acknowledgement timestamp.'
        }
        try{[void][DateTime]::Parse([string]$conversationAcknowledgedAt.Value,[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::RoundtripKind)}
        catch{throw 'Conversation no-retry acknowledgement has an invalid acknowledgement timestamp.'}
        if($preparedAcknowledgements.Count -eq 1 -and
           [int]$preparedAcknowledgements[0].Sequence -ge [int]$conversationAcknowledgements[0].Sequence){
            throw 'The durable conversation acknowledgement must follow its exact prepared intent.'
        }
        if([int]$conversationAcknowledgements[0].Sequence -le [int]$conversationUnknown[0].Sequence -or
           [int]$conversationAcknowledgements[0].Sequence -le [int]$unknownStatus[0].Sequence){
            throw 'Conversation no-retry acknowledgement must follow the exact RequestOutcomeUnknown event and status.'
        }
        $activeStatusEvents=@($statusHistory.ActiveEvents)
        if($activeStatusEvents.Count -gt 1 -or
           ($activeStatusEvents.Count -eq 1 -and [int]$activeStatusEvents[0].Sequence -le [int]$conversationAcknowledgements[0].Sequence)){
            throw 'A matching Active status transition must be unique and follow the exact conversation acknowledgement.'
        }
    }

    return [pscustomobject]@{
        RequestId=$RequestId;ConversationId=$ConversationId;LeaseId=$leaseId;DispatchId=$dispatchId
        Lease=$lease;Active=$active;Conversation=$conversation;LeaseEvents=$leaseEvents
        GlobalAcknowledgement=if($globalAcknowledgements.Count -eq 1){$globalAcknowledgements[0]}else{$null}
        ConversationAcknowledgement=if($conversationAcknowledgements.Count -eq 1){$conversationAcknowledgements[0]}else{$null}
        IsHistorical=(-not $isCurrent)
    }
}

function Assert-Qwen36UnknownLeaseArchiveIdentity {
    param([Parameter(Mandatory=$true)][string]$ArchivePath,[Parameter(Mandatory=$true)]$Active)
    if(-not(Test-Path -LiteralPath $ArchivePath -PathType Leaf)){
        throw 'The request-scoped historical unknown lease archive is missing; the global lane remains blocked.'
    }
    try{$archive=Get-Content -LiteralPath $ArchivePath -Raw -Encoding UTF8|ConvertFrom-Json -ErrorAction Stop}
    catch{throw ('The request-scoped historical unknown lease archive is unreadable; the global lane remains blocked. '+$_.Exception.Message)}
    $archiveBytes=0;$activeBytes=0
    try{$archiveBytes=[int]$archive.RequestBytesCommitted;$activeBytes=[int]$Active.RequestBytesCommitted}
    catch{throw 'The historical unknown lease archive has a malformed committed-byte count.'}
    if([string]$archive.Status -cne 'OutcomeUnknown' -or
       [string]$archive.RequestId -cne [string]$Active.RequestId -or
       [string]$archive.ConversationId -cne [string]$Active.ConversationId -or
       [string]$archive.LeaseId -cne [string]$Active.LeaseId -or
       [string]$archive.DispatchId -cne [string]$Active.DispatchId -or
       [string]$archive.PayloadSha256 -cne [string]$Active.PayloadSha256 -or
       [int]$archive.OwnerPid -ne [int]$Active.OwnerPid -or
       $archiveBytes -ne $activeBytes){
        throw 'The historical unknown lease archive does not match the exact active RequestId/ConversationId/LeaseId/DispatchId/payload/owner/byte identity; the global lane remains blocked.'
    }
    return $archive
}
function Complete-Qwen36AbandonedLease {
    param([Parameter(Mandatory=$true)]$Active,[string]$BasePath='')
    $paths=Get-Qwen36LeasePaths -BasePath $BasePath
    $requestId=[string]$Active.RequestId
    $conversationId=[string]$Active.ConversationId
    $leaseIdentity=Get-Qwen36LeaseIdentitySummary -Active $Active
    if([string]$Active.Status -eq 'Acquired'){
        $conversationBeforePrepare=Get-Qwen36Conversation -ConversationId $conversationId -BasePath $BasePath
        $preparedBeforePrepare=@($conversationBeforePrepare.Events|Where-Object{$_.EventType -eq 'RequestPrepared' -and [string]$_.Data.RequestId -ceq $requestId})
        if($preparedBeforePrepare.Count -eq 0){
            $leasePathsBeforePrepare=Get-Qwen36LeasePaths -BasePath $BasePath
            $allLeaseEventsBeforePrepare=@(Read-Qwen36EventLog -Path $leasePathsBeforePrepare.EventsPath)
            $requestLeaseEventsBeforePrepare=@($allLeaseEventsBeforePrepare|Where-Object{
                $rid=if($null -ne $_.Data.PSObject.Properties['RequestId']){[string]$_.Data.RequestId}else{''}
                $rid -ceq $requestId
            })
            $acquiredBeforePrepare=@($requestLeaseEventsBeforePrepare|Where-Object{$_.EventType -eq 'InteractiveLeaseAcquired'})
            $dispatchBeforePrepare=@($requestLeaseEventsBeforePrepare|Where-Object{$_.EventType -eq 'InteractiveDispatchStarted'})
            $bytesBeforePrepare=@($requestLeaseEventsBeforePrepare|Where-Object{$_.EventType -eq 'InteractiveRequestBytesCommitted'})
            $conversationTerminalBeforePrepare=@($conversationBeforePrepare.Events|Where-Object{
                $rid=if($null -ne $_.Data.PSObject.Properties['RequestId']){[string]$_.Data.RequestId}else{''}
                $rid -ceq $requestId -and $_.EventType -in @('RequestResponseReceived','RequestTerminalFailure','RequestOutcomeUnknown')
            })
            if([string]$conversationBeforePrepare.Metadata.Status -ne 'Active' -or
               $dispatchBeforePrepare.Count -gt 0 -or $bytesBeforePrepare.Count -gt 0 -or
               [int]$Active.RequestBytesCommitted -ne 0 -or $conversationTerminalBeforePrepare.Count -gt 0 -or
               $acquiredBeforePrepare.Count -ne 1){
                throw 'An acquired lease without RequestPrepared has contradictory state; the generation lane remains blocked.'
            }
            $acquiredDataBeforePrepare=$acquiredBeforePrepare[0].Data
            $acquiredOnlyProtocol=Get-Qwen36LeaseAdmissionProtocol -Active $Active -AcquiredEvent $acquiredBeforePrepare[0]
            if($acquiredOnlyProtocol -cne 'Qwen36LeaseFirstV1'){
                throw 'An acquired-only lease cannot use the legacy prepared-before-lease admission protocol; the generation lane remains blocked.'
            }
            if([string]$acquiredDataBeforePrepare.LeaseId -cne [string]$Active.LeaseId -or
               [string]$acquiredDataBeforePrepare.ConversationId -cne $conversationId -or
               [string]$acquiredDataBeforePrepare.PayloadSha256 -cne [string]$Active.PayloadSha256 -or
               [int]$acquiredDataBeforePrepare.OwnerPid -ne [int]$Active.OwnerPid){
                throw 'An acquired-only lease does not match its durable acquisition identity; the generation lane remains blocked.'
            }
            $acquiredThreadBeforePrepare=$acquiredDataBeforePrepare.PSObject.Properties['OwnerThreadId']
            $activeThreadBeforePrepare=$Active.PSObject.Properties['OwnerThreadId']
            if($null -ne $acquiredThreadBeforePrepare -and $null -ne $activeThreadBeforePrepare -and
               [int]$acquiredThreadBeforePrepare.Value -ne [int]$activeThreadBeforePrepare.Value){
                throw 'An acquired-only lease has a different owner thread identity; the generation lane remains blocked.'
            }
            $acquiredStartBeforePrepare=$acquiredDataBeforePrepare.PSObject.Properties['OwnerProcessStartTimeUtc']
            $activeStartBeforePrepare=$Active.PSObject.Properties['OwnerProcessStartTimeUtc']
            if($null -ne $acquiredStartBeforePrepare -and $null -ne $activeStartBeforePrepare -and
               [string]$acquiredStartBeforePrepare.Value -cne [string]$activeStartBeforePrepare.Value){
                throw 'An acquired-only lease has a different process-start identity; the generation lane remains blocked.'
            }
            $alreadyRejectedBeforePrepare=@($conversationBeforePrepare.Events|Where-Object{
                $_.EventType -eq 'RequestRejectedBeforeDispatch' -and [string]$_.Data.RequestId -ceq $requestId
            })
            if($alreadyRejectedBeforePrepare.Count -gt 1){throw 'Acquired-only lease has duplicate conversation pre-dispatch rejection records.'}
            if($alreadyRejectedBeforePrepare.Count -eq 0){
                [void](Add-Qwen36ConversationEvent -ConversationId $conversationId -EventType 'RequestRejectedBeforeDispatch' -Data ([ordered]@{
                    RequestId=$requestId;Reason='The owner exited after global admission but before the request was prepared. No generation was dispatched.'
                    NoAutomaticRetry=$true;RequestPreparationCompleted=$false
                }) -BasePath $BasePath)
            }

            [void](Ensure-Qwen36ConversationActiveStatusEvent -ConversationId $conversationId -RequestId $requestId -Reason 'The owner exited after global admission but before request preparation; no generation was dispatched or replayed.' -BasePath $BasePath -AllowPriorRequestIdentity)
            $verifiedBeforePrepare=Get-Qwen36Conversation -ConversationId $conversationId -BasePath $BasePath
            $verifiedRejectionsBeforePrepare=@($verifiedBeforePrepare.Events|Where-Object{
                $_.EventType -eq 'RequestRejectedBeforeDispatch' -and [string]$_.Data.RequestId -ceq $requestId
            })
            $verifiedStatusBeforePrepare=Get-Qwen36ConversationRequestStatusHistory -Conversation $verifiedBeforePrepare -RequestId $requestId
            if($verifiedRejectionsBeforePrepare.Count -ne 1 -or [string]$verifiedBeforePrepare.Metadata.Status -cne 'Active' -or
               [string]$verifiedBeforePrepare.Metadata.LastRequestId -cne $requestId -or $verifiedStatusBeforePrepare.ActiveEvents.Count -ne 1){
                throw 'Acquired-only rejection, Active metadata, and its unique matching Active status event could not be verified.'
            }

            $alreadyGloballyRejectedBeforePrepare=@($requestLeaseEventsBeforePrepare|Where-Object{$_.EventType -eq 'LeaseRejectedBeforeDispatch'})
            if($alreadyGloballyRejectedBeforePrepare.Count -gt 1){throw 'Acquired-only lease has duplicate global pre-dispatch rejection records.'}
            if($alreadyGloballyRejectedBeforePrepare.Count -eq 1 -and
               ([string]$alreadyGloballyRejectedBeforePrepare[0].Data.LeaseId -cne [string]$Active.LeaseId -or
                [string]$alreadyGloballyRejectedBeforePrepare[0].Data.ConversationId -cne $conversationId)){
                throw 'Acquired-only global rejection does not match the exact active lease identity.'
            }
            if($alreadyGloballyRejectedBeforePrepare.Count -eq 0){
                [void](Write-Qwen36LeaseEvent -BasePath $BasePath -EventType 'LeaseRejectedBeforeDispatch' -Data ([ordered]@{
                    LeaseId=[string]$Active.LeaseId;RequestId=$requestId;ConversationId=$conversationId
                    Reason='Owner exited after global admission but before conversation request preparation.'
                }))
            }
            $verifiedGlobalRejectBeforePrepare=@(Read-Qwen36EventLog -Path $leasePathsBeforePrepare.EventsPath|Where-Object{
                $_.EventType -eq 'LeaseRejectedBeforeDispatch' -and [string]$_.Data.RequestId -ceq $requestId
            })
            if($verifiedGlobalRejectBeforePrepare.Count -ne 1 -or
               [string]$verifiedGlobalRejectBeforePrepare[0].Data.LeaseId -cne [string]$Active.LeaseId -or
               [string]$verifiedGlobalRejectBeforePrepare[0].Data.ConversationId -cne $conversationId){
                throw 'Acquired-only global rejection could not be verified exactly once before lease release.'
            }
            if(Get-Command Resolve-Qwen36RpgCampaignPreDispatchRejection -ErrorAction SilentlyContinue){
                $verifiedLeaseEventsBeforePrepare=@(Read-Qwen36EventLog -Path $leasePathsBeforePrepare.EventsPath|Where-Object{
                    [string]$_.Data.RequestId -ceq $requestId
                })
                [void](Resolve-Qwen36RpgCampaignPreDispatchRejection -ConversationId $conversationId -RequestId $requestId -Lease $leaseIdentity -LeaseEvents $verifiedLeaseEventsBeforePrepare -Reason 'The lease owner exited after admission but before request preparation; no HTTP dispatch occurred.' -BasePath $BasePath)
            }
            $Active.Status='Free';$Active.Outcome='RejectedBeforeDispatch'
            $Active.Reason='The acquired-only lease was proven not dispatched and was not replayed.'
            $Active.TerminalAtUtc=[DateTime]::UtcNow.ToString('o')
            Set-Qwen36LeaseActive -State $Active -BasePath $BasePath
            return [pscustomobject]@{Status='RecoveredBeforeRequestPrepared';RecoveryPhase='PreDispatchRecovered';RecoveryVerified=$true;RequestId=$requestId;ConversationId=$conversationId;PreviousRequestId=$requestId;PreviousConversationId=$conversationId;PreviousLeaseId=[string]$leaseIdentity.LeaseId;PreviousDispatchId=[string]$leaseIdentity.DispatchId;PreviousLease=$leaseIdentity;Lease=$leaseIdentity}
        }
    }
    $evidence=Get-Qwen36ConversationRequestRecoveryEvidence -Active $Active -BasePath $BasePath
    $conversation=$evidence.Conversation
    $conversationEvents=@($conversation.Events)
    $leaseEvents=@($evidence.LeaseEventsForRequest)
    $knownUnknown=@($leaseEvents|Where-Object{$_.EventType -eq 'InteractiveOutcomeUnknown'})

    if([string]$Active.Status -eq 'Acquired'){
        $rejected=@($conversationEvents|Where-Object{$_.EventType -eq 'RequestRejectedBeforeDispatch' -and [string]$_.Data.RequestId -ceq $requestId})
        if($rejected.Count -gt 1){throw 'Acquired lease has duplicate conversation pre-dispatch rejection records.'}
        if($rejected.Count -eq 0){
            [void](Add-Qwen36ConversationEvent -ConversationId $conversationId -EventType 'RequestRejectedBeforeDispatch' -Data ([ordered]@{
                RequestId=$requestId
                Reason='The lease owner exited before HTTP dispatch was entered. The prepared request was not replayed.'
                NoAutomaticRetry=$true
            }) -BasePath $BasePath)
        }
        $preparedRequestStatusHistory=Get-Qwen36ConversationRequestStatusHistory -Conversation $conversation -RequestId $requestId
        $allowPriorRequestIdentity=(
            [string]$conversation.Metadata.Status -ceq 'Active' -and
            $preparedRequestStatusHistory.Events.Count -eq 0
        )
        if($allowPriorRequestIdentity){
            [void](Ensure-Qwen36ConversationActiveStatusEvent -ConversationId $conversationId -RequestId $requestId -Reason 'Prepared request was proven not dispatched after its lease owner exited; it was not replayed.' -BasePath $BasePath -AllowPriorRequestIdentity)
        }else{
            [void](Ensure-Qwen36ConversationActiveStatusEvent -ConversationId $conversationId -RequestId $requestId -Reason 'Prepared request was proven not dispatched after its lease owner exited; it was not replayed.' -BasePath $BasePath)
        }
        $verifiedConversation=Get-Qwen36Conversation -ConversationId $conversationId -BasePath $BasePath
        $verifiedRejections=@($verifiedConversation.Events|Where-Object{
            $_.EventType -eq 'RequestRejectedBeforeDispatch' -and [string]$_.Data.RequestId -ceq $requestId
        })
        $verifiedStatusHistory=Get-Qwen36ConversationRequestStatusHistory -Conversation $verifiedConversation -RequestId $requestId
        if($verifiedRejections.Count -ne 1 -or [string]$verifiedConversation.Metadata.Status -cne 'Active' -or
           [string]$verifiedConversation.Metadata.LastRequestId -cne $requestId -or $verifiedStatusHistory.ActiveEvents.Count -ne 1){
            throw 'Prepared pre-dispatch rejection, exact Active metadata, and one matching Active status event must be durable before lease release.'
        }
        $globalRejected=@($evidence.LeaseEvents|Where-Object{$_.EventType -eq 'LeaseRejectedBeforeDispatch' -and [string]$_.Data.RequestId -ceq $requestId})
        if($globalRejected.Count -gt 1){throw 'Acquired lease has duplicate global pre-dispatch rejection records.'}
        if($globalRejected.Count -eq 1 -and
           ([string]$globalRejected[0].Data.LeaseId -cne [string]$Active.LeaseId -or
            [string]$globalRejected[0].Data.ConversationId -cne $conversationId)){
            throw 'Prepared lease global rejection does not match the exact active lease identity.'
        }
        if($globalRejected.Count -eq 0){
            [void](Write-Qwen36LeaseEvent -BasePath $BasePath -EventType 'LeaseRejectedBeforeDispatch' -Data ([ordered]@{LeaseId=[string]$Active.LeaseId;RequestId=$requestId;ConversationId=$conversationId;Reason='Owner process exited before dispatch was entered.'}))
        }
        $verifiedGlobalRejects=@(Read-Qwen36EventLog -Path $paths.EventsPath|Where-Object{
            $_.EventType -eq 'LeaseRejectedBeforeDispatch' -and [string]$_.Data.RequestId -ceq $requestId
        })
        if($verifiedGlobalRejects.Count -ne 1 -or
           [string]$verifiedGlobalRejects[0].Data.LeaseId -cne [string]$Active.LeaseId -or
           [string]$verifiedGlobalRejects[0].Data.ConversationId -cne $conversationId){
            throw 'Prepared global pre-dispatch rejection could not be verified exactly once before lease release.'
        }
        if(Get-Command Resolve-Qwen36RpgCampaignPreDispatchRejection -ErrorAction SilentlyContinue){
            $verifiedLeaseEvents=@(Read-Qwen36EventLog -Path $paths.EventsPath|Where-Object{
                [string]$_.Data.RequestId -ceq $requestId
            })
            [void](Resolve-Qwen36RpgCampaignPreDispatchRejection -ConversationId $conversationId -RequestId $requestId -Lease $leaseIdentity -LeaseEvents $verifiedLeaseEvents -Reason 'The lease owner exited after request preparation but before HTTP dispatch; no generation occurred.' -BasePath $BasePath)
        }
        $Active.Status='Free';$Active.Outcome='RejectedBeforeDispatch';$Active.Reason='The prepared request was proven not dispatched and was not replayed.';$Active.TerminalAtUtc=[DateTime]::UtcNow.ToString('o')
        Set-Qwen36LeaseActive -State $Active -BasePath $BasePath
        return [pscustomobject]@{Status='RecoveredBeforeDispatch';RecoveryPhase='PreDispatchRecovered';RecoveryVerified=$true;RequestId=$requestId;ConversationId=$conversationId;PreviousRequestId=$requestId;PreviousConversationId=$conversationId;PreviousLeaseId=[string]$leaseIdentity.LeaseId;PreviousDispatchId=[string]$leaseIdentity.DispatchId;PreviousLease=$leaseIdentity;Lease=$leaseIdentity}
    }

    if($evidence.TerminalEvents.Count -eq 1){
        $terminal=$evidence.TerminalEvents[0]
        $outcome=if([string]$terminal.EventType -eq 'RequestResponseReceived'){'Completed'}else{'TerminalFailure'}
        $globalTerminal=@($evidence.LeaseEvents|Where-Object{
            $_.EventType -eq 'LeaseRecoveredFromConversationTerminalEvidence' -and [string]$_.Data.RequestId -ceq $requestId
        })
        if($globalTerminal.Count -eq 0){
            [void](Write-Qwen36LeaseEvent -BasePath $BasePath -EventType 'LeaseRecoveredFromConversationTerminalEvidence' -Data ([ordered]@{
                LeaseId=[string]$Active.LeaseId;RequestId=$requestId;ConversationId=$conversationId;Outcome=$outcome;ConversationEventSha256=[string]$terminal.EventSha256
            }))
        }
        if([string]$conversation.Metadata.Status -eq 'RequestPending'){
            if($outcome -eq 'Completed'){
                $parityProperty=$terminal.Data.PSObject.Properties['PromptCountParityPassed']
                if($null -eq $parityProperty -or -not [bool]$terminal.Data.PromptCountParityPassed){
                    Set-Qwen36ConversationStatus -ConversationId $conversationId -Status 'ParityMismatch' -Reason 'Recovered durable response lacks verified completion prompt-token parity; response was not replayed.' -RequestId $requestId -BasePath $BasePath
                }else{
                    Set-Qwen36ConversationStatus -ConversationId $conversationId -Status 'Active' -Reason 'Recovered a durable terminal response from the append-only conversation journal; it was not replayed.' -RequestId $requestId -BasePath $BasePath
                }
            }else{
                Set-Qwen36ConversationStatus -ConversationId $conversationId -Status 'Active' -Reason 'Recovered a durable terminal failure from the append-only conversation journal; it was not retried.' -RequestId $requestId -BasePath $BasePath
            }
        }
        # Terminal response/failure is durable and conversation metadata has been
        # reconciled. Only now may the shared generation lane be released.
        $Active.Status='Free';$Active.Outcome=$outcome;$Active.TerminalAtUtc=[DateTime]::UtcNow.ToString('o')
        Set-Qwen36LeaseActive -State $Active -BasePath $BasePath
        return [pscustomobject]@{Status='RecoveredTerminal';RecoveryPhase='TerminalRecovered';RecoveryVerified=$true;RequestId=$requestId;ConversationId=$conversationId;PreviousRequestId=$requestId;PreviousConversationId=$conversationId;PreviousLeaseId=[string]$leaseIdentity.LeaseId;PreviousDispatchId=[string]$leaseIdentity.DispatchId;PreviousLease=$leaseIdentity;Outcome=$outcome;Lease=$leaseIdentity}
    }

    $conversationUnknown=@($conversationEvents|Where-Object{
        $rid=if($null -ne $_.Data.PSObject.Properties['RequestId']){[string]$_.Data.RequestId}else{''}
        $_.EventType -eq 'RequestOutcomeUnknown' -and $rid -ceq $requestId
    })
    if($conversationUnknown.Count -gt 1){throw 'Prior conversation contains duplicate RequestOutcomeUnknown records for the same request; the global lane remains blocked.'}
    $globalAcknowledged=@($evidence.LeaseEvents|Where-Object{
        $_.EventType -eq 'UnknownOutcomeAcknowledgedWithoutRetry' -and [string]$_.Data.RequestId -ceq $requestId
    })
    if($globalAcknowledged.Count -gt 0){
        [void](Get-Qwen36UnknownOutcomeIdentityEvidence -RequestId $requestId -ConversationId $conversationId -BasePath $BasePath -RequireGlobalAcknowledgement)
    }
    if($globalAcknowledged.Count -gt 1){throw 'Prior request has duplicate global no-retry acknowledgement records; the global lane remains blocked.'}
    if($globalAcknowledged.Count -eq 1){
        if([string]$Active.Status -cne 'OutcomeUnknown' -or $conversationUnknown.Count -ne 1){
            throw 'Global no-retry acknowledgement lacks the matching unknown lease/conversation state; recovery remains blocked.'
        }
        $globalAckData=$globalAcknowledged[0].Data
        $globalNoRetryProperty=$null
        if($null -ne $globalAckData){$globalNoRetryProperty=$globalAckData.PSObject.Properties['NoRetry']}
        if($null -eq $globalNoRetryProperty -or $globalNoRetryProperty.Value -isnot [bool] -or -not [bool]$globalNoRetryProperty.Value){
            throw 'The matching global no-retry acknowledgement must contain an actual Boolean true NoRetry value; the generation lane remains blocked.'
        }
        if([string]$globalAckData.LeaseId -cne [string]$Active.LeaseId -or
           [string]$globalAckData.DispatchId -cne [string]$Active.DispatchId){
            throw 'The matching global no-retry acknowledgement does not identify the exact active lease and dispatch; the generation lane remains blocked.'
        }
        # The global acknowledgement is already durable. Even when conversation
        # metadata says Active, the unique ordered Active journal event and any
        # linked campaign must pass the canonical finalizer before the lane is freed.
        return [pscustomobject]@{
            Status='BlockedUnresolved'
            RecoveryPhase='GlobalNoRetryPersistedAwaitingFinalization'
            RequestId=$requestId
            ConversationId=$conversationId
            PreviousRequestId=$requestId
            PreviousConversationId=$conversationId
            PreviousLeaseId=[string]$leaseIdentity.LeaseId
            PreviousDispatchId=[string]$leaseIdentity.DispatchId
            PreviousLease=$leaseIdentity
            Reason='Global no-retry acknowledgement is durable; conversation journal/metadata and linked campaign finalization must complete through the canonical finalizer.'
            Lease=$leaseIdentity
            RecoveryVerified=$true
        }
    }
    if($evidence.AcknowledgedEvents.Count -gt 0){
        throw 'Conversation no-retry acknowledgement exists without its matching global acknowledgement; the global lane remains blocked.'
    }

    $ownerExitedWithoutTerminal=($knownUnknown.Count -eq 0)
    if($ownerExitedWithoutTerminal){
        $reason='The lease owner exited after entering HTTP dispatch without durable terminal response evidence.'
    }else{
        $reason=[string]$Active.Reason
        if([string]::IsNullOrWhiteSpace($reason)){$reason=[string]$knownUnknown[0].Data.Reason}
        if([string]::IsNullOrWhiteSpace($reason)){$reason='The generation transport reported an unknown outcome; no automatic retry is permitted.'}
    }
    $Active.Status='OutcomeUnknown';$Active.Outcome='OutcomeUnknown';$Active.Reason=$reason
    $leaseIdentity.Status='OutcomeUnknown'
    Set-Qwen36LeaseActive -State $Active -BasePath $BasePath
    $globalUnknown=@($evidence.LeaseEvents|Where-Object{
        $_.EventType -eq 'LeaseOutcomeUnknownAfterOwnerExit' -and [string]$_.Data.RequestId -ceq $requestId -and [string]$_.Data.ConversationId -ceq $conversationId
    })
    if($ownerExitedWithoutTerminal -and $globalUnknown.Count -eq 0){
        [void](Write-Qwen36LeaseEvent -BasePath $BasePath -EventType 'LeaseOutcomeUnknownAfterOwnerExit' -Data ([ordered]@{
            LeaseId=[string]$Active.LeaseId;RequestId=$requestId;ConversationId=$conversationId;OwnerPid=[int]$Active.OwnerPid
            DispatchId=[string]$Active.DispatchId;Status='OutcomeUnknown';UpdatedAtUtc=[DateTime]::UtcNow.ToString('o')
            Reason=$reason;NoAutomaticRetry=$true
        }))
    }
    if($conversationUnknown.Count -eq 0){
        [void](Add-Qwen36ConversationEvent -ConversationId $conversationId -EventType 'RequestOutcomeUnknown' -Data ([ordered]@{
            RequestId=$requestId;ConversationId=$conversationId;LeaseId=[string]$Active.LeaseId;DispatchId=[string]$Active.DispatchId
            OwnerPid=[int]$Active.OwnerPid;Reason=$reason;NoAutomaticRetry=$true
            RecoveredAfterOwnerExit=$ownerExitedWithoutTerminal
            ReconciledFromExistingInteractiveOutcomeUnknown=(-not $ownerExitedWithoutTerminal)
        }) -BasePath $BasePath)
    }
    if([string]$conversation.Metadata.Status -cne 'OutcomeUnknown' -or [string]$conversation.Metadata.LastRequestId -cne $requestId){
        Set-Qwen36ConversationStatus -ConversationId $conversationId -Status 'OutcomeUnknown' -Reason $reason -RequestId $requestId -BasePath $BasePath
    }
    # Run the same request-scoped identity checks for automatic owner recovery,
    # after the unknown evidence is durable but before campaign reactivation or archive.
    [void](Get-Qwen36UnknownOutcomeIdentityEvidence -RequestId $requestId -ConversationId $conversationId -BasePath $BasePath)
    if(Get-Command Resolve-Qwen36RpgCampaignAbandonedLease -ErrorAction SilentlyContinue){
        [void](Resolve-Qwen36RpgCampaignAbandonedLease -ConversationId $conversationId -RequestId $requestId -Lease $leaseIdentity -LeaseEvents $leaseEvents -BasePath $BasePath)
    }
    # Owner-exit recovery used to leave no request-scoped historical lease. Persist
    # it before a later admitted request can replace active.json.
    if(-not(Test-Path -LiteralPath $paths.ArchivePath -PathType Container)){New-Item -ItemType Directory -Path $paths.ArchivePath -Force|Out-Null}
    $archivePath=Join-Path $paths.ArchivePath ($requestId+'.unknown.json')
    if(-not(Test-Path -LiteralPath $archivePath -PathType Leaf)){
        Write-Qwen36AtomicJson -Path $archivePath -Value $Active
    }
    [void](Assert-Qwen36UnknownLeaseArchiveIdentity -ArchivePath $archivePath -Active $Active)
    return [pscustomobject]@{
        Status='BlockedUnresolved';RecoveryPhase='UnknownReconciledAwaitingNoRetry';RecoveryVerified=$true
        RequestId=$requestId;ConversationId=$conversationId;PreviousRequestId=$requestId;PreviousConversationId=$conversationId
        PreviousLeaseId=[string]$leaseIdentity.LeaseId;PreviousDispatchId=[string]$leaseIdentity.DispatchId
        PreviousLease=$leaseIdentity;Lease=$leaseIdentity;Reason=$reason
    }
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
    $mutex=$null;$ownsMutex=$false;$abandoned=$false
    $previousIdentity=$null
    try{
        $mutex=[System.Threading.Mutex]::new($false,$paths.MutexName)
        try{$ownsMutex=$mutex.WaitOne(0)}catch [System.Threading.AbandonedMutexException]{$ownsMutex=$true;$abandoned=$true}
        if(-not $ownsMutex){
            Close-Qwen36LeaseMutex -Mutex $mutex -OwnsMutex $ownsMutex;$mutex=$null;$ownsMutex=$false
            return [pscustomobject]@{Status='Busy';RecoveryPhase='Busy';RecoveryVerified=$false;Lease=$null;RequestId=$RequestId;ConversationId=$ConversationId;Reason='Another participating interactive client holds the Qwen generation lane. No dispatch was made.'}
        }
        $active=Get-Qwen36LeaseActive -BasePath $BasePath
        if([string]$active.Status -ne 'Free'){
            $previousIdentity=Get-Qwen36LeaseIdentitySummary -Active $active
            $ownerState=Get-Qwen36LeaseOwnerState -Active $active
            $shouldReconcile=([string]$active.Status -ceq 'OutcomeUnknown' -or $abandoned -or
                [string]$ownerState.State -in @('Exited','PidReused'))
            if(-not $shouldReconcile){
                $phase=if([string]$ownerState.State -eq 'Running'){'OwnerStillActive'}else{'RecoveryFailedClosed'}
                $reason=if($phase -eq 'OwnerStillActive'){'The exact recorded lease owner process is still running; no recovery was attempted.'}else{[string]$ownerState.Reason}
                Close-Qwen36LeaseMutex -Mutex $mutex -OwnsMutex $ownsMutex;$mutex=$null;$ownsMutex=$false
                return [pscustomobject]@{
                    Status='Blocked';RecoveryPhase=$phase;RecoveryVerified=$false
                    Lease=$previousIdentity;RequestId=$RequestId;ConversationId=$ConversationId
                    PreviousRequestId=[string]$active.RequestId;PreviousConversationId=[string]$active.ConversationId
                    PreviousLeaseId=[string]$active.LeaseId;PreviousDispatchId=[string]$active.DispatchId
                    PreviousLease=$previousIdentity;Reason=$reason
                }
            }
            # Release this admission scope before Phase B can reacquire the same mutex.
            Close-Qwen36LeaseMutex -Mutex $mutex -OwnsMutex $ownsMutex
            $mutex=$null;$ownsMutex=$false
            $recovery=Recover-Qwen36AbandonedInteractiveLease -BasePath $BasePath -PriorMutexWasAbandoned:([bool]$abandoned) -ExpectedLeaseIdentity $previousIdentity
            $recoveryPhase=[string]$recovery.RecoveryPhase
            if($recoveryPhase -notin @('AcknowledgementFinalized','PreDispatchRecovered','TerminalRecovered','Free')){
                $status=if([string]$recovery.Status -eq 'Busy'){'Busy'}else{'BlockedUnresolved'}
                return [pscustomobject]@{
                    Status=$status;RecoveryPhase=$recoveryPhase;RecoveryVerified=[bool]$recovery.RecoveryVerified
                    Lease=$previousIdentity;RequestId=$RequestId;ConversationId=$ConversationId
                    PreviousRequestId=[string]$previousIdentity.RequestId;PreviousConversationId=[string]$previousIdentity.ConversationId
                    PreviousLeaseId=[string]$previousIdentity.LeaseId;PreviousDispatchId=[string]$previousIdentity.DispatchId
                    PreviousLease=$previousIdentity;Reason=[string]$recovery.Reason
                }
            }
            # Re-enter the fence only after recovery returned with its mutex released.
            $mutex=[System.Threading.Mutex]::new($false,$paths.MutexName)
            try{$ownsMutex=$mutex.WaitOne(0)}catch [System.Threading.AbandonedMutexException]{$ownsMutex=$true}
            if(-not $ownsMutex){
                Close-Qwen36LeaseMutex -Mutex $mutex -OwnsMutex $ownsMutex;$mutex=$null;$ownsMutex=$false
                return [pscustomobject]@{
                    Status='Busy';RecoveryPhase='BusyAfterRecovery';RecoveryVerified=$false
                    Lease=$previousIdentity;RequestId=$RequestId;ConversationId=$ConversationId
                    PreviousRequestId=[string]$previousIdentity.RequestId;PreviousConversationId=[string]$previousIdentity.ConversationId
                    PreviousLeaseId=[string]$previousIdentity.LeaseId;PreviousDispatchId=[string]$previousIdentity.DispatchId
                    PreviousLease=$previousIdentity;Reason='Another participating client acquired the generation mutex during recovery. This request was not admitted.'
                }
            }
            $active=Get-Qwen36LeaseActive -BasePath $BasePath
            $samePriorLease=Test-Qwen36LeaseIdentityMatches -Active $active -Expected $previousIdentity
            if(-not $samePriorLease -or [string]$active.Status -cne 'Free'){
                Close-Qwen36LeaseMutex -Mutex $mutex -OwnsMutex $ownsMutex;$mutex=$null;$ownsMutex=$false
                return [pscustomobject]@{
                    Status='Blocked';RecoveryPhase='NewerLeaseOwnsLane';RecoveryVerified=$false
                    Lease=(Get-Qwen36LeaseIdentitySummary -Active $active);RequestId=$RequestId;ConversationId=$ConversationId
                    PreviousRequestId=[string]$previousIdentity.RequestId;PreviousConversationId=[string]$previousIdentity.ConversationId
                    PreviousLeaseId=[string]$previousIdentity.LeaseId;PreviousDispatchId=[string]$previousIdentity.DispatchId
                    PreviousLease=$previousIdentity
                    Reason='The prior lease changed or another request owns the lane after the release/reacquire boundary. The stale snapshot was not used.'
                }
            }
        }
        if([string]$active.Status -ne 'Free'){
            Close-Qwen36LeaseMutex -Mutex $mutex -OwnsMutex $ownsMutex;$mutex=$null;$ownsMutex=$false
            return [pscustomobject]@{
                Status='Blocked';RecoveryPhase='RecoveryFailedClosed';RecoveryVerified=$false
                Lease=(Get-Qwen36LeaseIdentitySummary -Active $active);RequestId=$RequestId;ConversationId=$ConversationId
                Reason=('Persistent lease state is not free: '+[string]$active.Status)
            }
        }
        $lease=[pscustomobject]@{
            SchemaVersion=1;Status='Acquired';LeaseId=[Guid]::NewGuid().ToString('N')
            RequestId=$RequestId;ConversationId=$ConversationId;PayloadSha256=$PayloadSha256
            OwnerPid=$PID;OwnerThreadId=[Threading.Thread]::CurrentThread.ManagedThreadId;OwnerProcessStartTimeUtc=([System.Diagnostics.Process]::GetCurrentProcess().StartTime.ToUniversalTime().ToString('o'))
            AdmissionProtocol='Qwen36LeaseFirstV1'
            AcquiredAtUtc=[DateTime]::UtcNow.ToString('o');UpdatedAtUtc=[DateTime]::UtcNow.ToString('o')
            DispatchId='';RequestBytesCommitted=0;Outcome='InProgress';ResponseSha256='';HttpStatus=0;Reason='';TerminalAtUtc=''
        }
        Set-Qwen36LeaseActive -State $lease -BasePath $BasePath
        [void](Write-Qwen36LeaseEvent -BasePath $BasePath -EventType 'InteractiveLeaseAcquired' -Data ([ordered]@{LeaseId=$lease.LeaseId;RequestId=$RequestId;ConversationId=$ConversationId;PayloadSha256=$PayloadSha256;OwnerPid=$PID;OwnerThreadId=$lease.OwnerThreadId;OwnerProcessStartTimeUtc=$lease.OwnerProcessStartTimeUtc;AdmissionProtocol=[string]$lease.AdmissionProtocol}))
        $lease|Add-Member -NotePropertyName Mutex -NotePropertyValue $mutex
        $lease|Add-Member -NotePropertyName BasePath -NotePropertyValue $BasePath
        return [pscustomobject]@{Status='Admitted';RecoveryPhase='Admitted';RecoveryVerified=$true;Lease=$lease;RequestId=$RequestId;ConversationId=$ConversationId;Reason='Experimental interactive generation lease acquired.'}
    }catch{
        Close-Qwen36LeaseMutex -Mutex $mutex -OwnsMutex $ownsMutex
        $mutex=$null;$ownsMutex=$false
        throw
    }
}

function Complete-Qwen36VerifiedAbandonedLeasePhaseB {
    param([Parameter(Mandatory=$true)]$Recovery,[string]$BasePath='')
    $requestId=[string]$Recovery.RequestId
    $conversationId=[string]$Recovery.ConversationId
    $leaseIdentity=$Recovery.Lease
    try{
        if($requestId -notmatch '^[0-9a-fA-F]{32}$' -or $conversationId -notmatch '^[0-9a-fA-F]{32}$'){
            throw 'Phase B recovery result lacks the exact RequestId/ConversationId identity.'
        }
        if(-not (Get-Command Recover-Qwen36ConversationUnknownAcknowledgement -ErrorAction SilentlyContinue)){
            throw 'The acknowledgement finalizer is not loaded; the acknowledged lease remains blocked.'
        }
        $acknowledgementRecovery=Recover-Qwen36ConversationUnknownAcknowledgement -ConversationId $conversationId -ExpectedRequestId $requestId -BasePath $BasePath
        if([string]$acknowledgementRecovery.Status -notin @('Acknowledged','AcknowledgedSuperseded')){
            throw ('The durable global acknowledgement could not be fully finalized: '+[string]$acknowledgementRecovery.Status)
        }
        $identity=Get-Qwen36UnknownOutcomeIdentityEvidence -RequestId $requestId -ConversationId $conversationId -BasePath $BasePath -RequireGlobalAcknowledgement
        if($null -eq $identity.GlobalAcknowledgement -or $null -eq $identity.ConversationAcknowledgement){
            throw 'The exact global and conversation no-retry acknowledgements are not both durable after finalization.'
        }
        $conversation=Get-Qwen36Conversation -ConversationId $conversationId -BasePath $BasePath
        $history=Get-Qwen36ConversationRequestStatusHistory -Conversation $conversation -RequestId $requestId
        if([string]$conversation.Metadata.Status -cne 'Active' -or
           [string]$conversation.Metadata.LastRequestId -cne $requestId -or
           $history.RequestPendingEvents.Count -ne 1 -or
           @($history.Events|Where-Object{[string]$_.Data.Status -ceq 'OutcomeUnknown'}).Count -ne 1 -or
           $history.ActiveEvents.Count -ne 1){
            throw 'The exact conversation acknowledgement and ordered Active status history are not fully durable.'
        }
        $archivePath=Join-Path (Get-Qwen36LeasePaths -BasePath $BasePath).ArchivePath ($requestId+'.unknown.json')
        if(-not(Test-Path -LiteralPath $archivePath -PathType Leaf)){
            throw 'The request-scoped historical lease archive is missing after acknowledgement finalization.'
        }
        $archive=Get-Content -LiteralPath $archivePath -Raw -Encoding UTF8|ConvertFrom-Json -ErrorAction Stop
        if([string]$archive.RequestId -cne $requestId -or
           [string]$archive.ConversationId -cne $conversationId -or
           [string]$archive.LeaseId -cne [string]$identity.LeaseId -or
           [string]$archive.DispatchId -cne [string]$identity.DispatchId){
            throw 'The archived lease does not match the exact finalized acknowledgement identity.'
        }
        $activeAfter=Get-Qwen36LeaseActive -BasePath $BasePath
        $sameOldLeaseStillActive=(
            [string]$activeAfter.RequestId -ceq $requestId -and
            [string]$activeAfter.ConversationId -ceq $conversationId -and
            [string]$activeAfter.LeaseId -ceq [string]$identity.LeaseId -and
            [string]$activeAfter.DispatchId -ceq [string]$identity.DispatchId
        )
        $laneAvailable=$false
        if([string]$acknowledgementRecovery.Status -ceq 'Acknowledged'){
            if($sameOldLeaseStillActive){
                if([string]$activeAfter.Status -cne 'Free' -or [string]$activeAfter.Outcome -cne 'OutcomeUnknownAcknowledged'){
                    throw 'The exact current global lease did not reach its verified final Free state.'
                }
                $laneAvailable=$true
            }elseif([string]$activeAfter.Status -ceq 'Free'){
                throw 'The global active record was replaced without preserving the finalized prior request identity.'
            }
            # A different non-Free tuple means another client acquired the lane
            # after the old request was fully finalized. Report that separately;
            # it does not roll the prior acknowledgement back into Phase B.
        }elseif($sameOldLeaseStillActive -and [string]$activeAfter.Status -cne 'Free'){
            throw 'The acknowledgement was marked superseded while the same old lease still appears active.'
        }
        return [pscustomobject]@{
            Status=[string]$acknowledgementRecovery.Status
            RecoveryPhase='AcknowledgementFinalized'
            RecoveryVerified=$true
            Recovered=$true
            GlobalLaneAvailable=$laneAvailable
            CurrentLease=$(if(-not $laneAvailable -and [string]$activeAfter.Status -cne 'Free'){Get-Qwen36LeaseIdentitySummary -Active $activeAfter}else{$null})
            RequestId=$requestId
            ConversationId=$conversationId
            PreviousRequestId=$requestId
            PreviousConversationId=$conversationId
            PreviousLeaseId=[string]$identity.LeaseId
            PreviousDispatchId=[string]$identity.DispatchId
            PreviousLease=$leaseIdentity
            Lease=$leaseIdentity
            Reason=$(if($laneAvailable){'The exact global acknowledgement, conversation acknowledgement, ordered Active status, request archive and linked campaign finalization were re-read and verified; the lane is Free.'}else{'The prior acknowledgement and linked campaign are fully finalized, but another newer lease now owns the global lane.'})
        }
    }catch{
        return [pscustomobject]@{
            Status='BlockedUnresolved'
            RecoveryPhase='GlobalNoRetryPersistedAwaitingFinalization'
            RecoveryVerified=$false
            Recovered=$false
            RequestId=$requestId
            ConversationId=$conversationId
            PreviousRequestId=$requestId
            PreviousConversationId=$conversationId
            PreviousLeaseId=[string]$leaseIdentity.LeaseId
            PreviousDispatchId=[string]$leaseIdentity.DispatchId
            PreviousLease=$leaseIdentity
            Lease=$leaseIdentity
            Reason=('Global no-retry acknowledgement is durable, but finalization remains blocked: '+$_.Exception.Message)
        }
    }
}
function Recover-Qwen36AbandonedInteractiveLease {
    param([string]$BasePath='',[bool]$PriorMutexWasAbandoned=$false,$ExpectedLeaseIdentity=$null)
    $paths=Get-Qwen36LeasePaths -BasePath $BasePath
    $mutex=[System.Threading.Mutex]::new($false,$paths.MutexName);$owns=$false;$abandoned=$false
    $recovery=$null
    try{
        try{$owns=$mutex.WaitOne(0)}catch [System.Threading.AbandonedMutexException]{$owns=$true;$abandoned=$true}
        if(-not $owns){
            return [pscustomobject]@{Status='Busy';RecoveryPhase='Busy';RecoveryVerified=$false;Recovered=$false;Reason='A participating interactive client still holds the generation lane.'}
        }
        $active=Get-Qwen36LeaseActive -BasePath $BasePath
        if([string]$active.Status -eq 'Free'){
            return [pscustomobject]@{Status='Free';RecoveryPhase='Free';RecoveryVerified=$true;Recovered=$false}
        }
        $identity=Get-Qwen36LeaseIdentitySummary -Active $active
        if($null -ne $ExpectedLeaseIdentity -and -not (Test-Qwen36LeaseIdentityMatches -Active $active -Expected $ExpectedLeaseIdentity)){
            return [pscustomobject]@{
                Status='Blocked';RecoveryPhase='LeaseIdentityChangedBeforeRecovery';RecoveryVerified=$false;Recovered=$false
                RequestId=[string]$active.RequestId;ConversationId=[string]$active.ConversationId
                PreviousRequestId=[string]$active.RequestId;PreviousConversationId=[string]$active.ConversationId
                PreviousLeaseId=[string]$active.LeaseId;PreviousDispatchId=[string]$active.DispatchId
                PreviousLease=$identity;Lease=$identity
                Reason='The active lease identity changed after the original mutex observation. The stale recovery handoff was not applied.'
            }
        }
        if($PriorMutexWasAbandoned){
            if($null -eq $ExpectedLeaseIdentity){
                return [pscustomobject]@{
                    Status='Blocked';RecoveryPhase='AbandonedEvidenceUnbound';RecoveryVerified=$false;Recovered=$false
                    RequestId=[string]$active.RequestId;ConversationId=[string]$active.ConversationId
                    PreviousRequestId=[string]$active.RequestId;PreviousConversationId=[string]$active.ConversationId
                    PreviousLeaseId=[string]$active.LeaseId;PreviousDispatchId=[string]$active.DispatchId
                    PreviousLease=$identity;Lease=$identity
                    Reason='The original abandoned-mutex signal has no exact prior lease identity; recovery remains blocked.'
                }
            }
            # WaitOne normally succeeds here because Enter released the abandoned
            # mutex before this wrapper reacquired it. Preserve the original signal,
            # but bind it to the exact active lease and owner tuple observed earlier.
            $abandoned=$true
        }
        $ownerState=Get-Qwen36LeaseOwnerState -Active $active
        if([string]$active.Status -cne 'OutcomeUnknown' -and -not $abandoned -and [string]$ownerState.State -notin @('Exited','PidReused')){
            return [pscustomobject]@{
                Status='Blocked';RecoveryPhase='OwnerStillActive';RecoveryVerified=$false;Recovered=$false
                RequestId=[string]$active.RequestId;ConversationId=[string]$active.ConversationId
                PreviousRequestId=[string]$active.RequestId;PreviousConversationId=[string]$active.ConversationId
                PreviousLeaseId=[string]$active.LeaseId;PreviousDispatchId=[string]$active.DispatchId
                PreviousLease=$identity;Lease=$identity;Reason=[string]$ownerState.Reason
            }
        }
        try{
            $recovery=Complete-Qwen36AbandonedLease -Active $active -BasePath $BasePath
        }catch{
            $recovery=[pscustomobject]@{
                Status='BlockedUnresolved';RecoveryPhase='RecoveryFailedClosed';RecoveryVerified=$false;Recovered=$false
                RequestId=[string]$active.RequestId;ConversationId=[string]$active.ConversationId
                PreviousRequestId=[string]$active.RequestId;PreviousConversationId=[string]$active.ConversationId
                PreviousLeaseId=[string]$active.LeaseId;PreviousDispatchId=[string]$active.DispatchId
                PreviousLease=$identity;Lease=$identity
                Reason=('Recovery failed closed: '+$_.Exception.Message)
            }
        }
    }finally{
        if($owns){try{$mutex.ReleaseMutex()}catch{}}
        $mutex.Dispose()
    }
    if([string]$recovery.RecoveryPhase -ceq 'GlobalNoRetryPersistedAwaitingFinalization' -and [bool]$recovery.RecoveryVerified){
        # Phase B finalization reacquires the mutex only after the wrapper above
        # has released it, and verifies the prior request tuple after returning.
        return (Complete-Qwen36VerifiedAbandonedLeasePhaseB -Recovery $recovery -BasePath $BasePath)
    }
    return $recovery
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
        [string]$ExpectedConversationId='',
        [switch]$CallerOwnsMutex
    )
    $required='I ACKNOWLEDGE THE PRIOR REQUEST OUTCOME IS UNKNOWN AND WILL NOT RETRY IT'
    if($Confirmation -cne $required){throw 'Exact unknown-outcome acknowledgement did not match; the lease remains blocked.'}
    $paths=Get-Qwen36LeasePaths -BasePath $BasePath
    $mutex=$null;$owns=$false;$borrowed=[bool]$CallerOwnsMutex
    try{
        if(-not $borrowed){
            $mutex=[System.Threading.Mutex]::new($false,$paths.MutexName)
            try{$owns=$mutex.WaitOne(0)}catch [System.Threading.AbandonedMutexException]{$owns=$true}
            if(-not $owns){throw 'Cannot record no-retry acknowledgement while another participating interactive client holds the generation lane.'}
        }
        $active=Get-Qwen36LeaseActive -BasePath $BasePath
        if(-not [string]::IsNullOrWhiteSpace($ExpectedRequestId) -and [string]$active.RequestId -cne $ExpectedRequestId){
            throw 'The active lease request does not match the conversation acknowledgement intent.'
        }
        if(-not [string]::IsNullOrWhiteSpace($ExpectedConversationId) -and [string]$active.ConversationId -cne $ExpectedConversationId){
            throw 'The active lease conversation does not match the conversation acknowledgement intent.'
        }
        $identity=Get-Qwen36UnknownOutcomeIdentityEvidence -RequestId ([string]$active.RequestId) -ConversationId ([string]$active.ConversationId) -BasePath $BasePath
        $events=@(Read-Qwen36EventLog -Path $paths.EventsPath)
        $matching=@($events|Where-Object{
            [string]$_.Data.RequestId -ceq [string]$active.RequestId -and $_.EventType -eq 'UnknownOutcomeAcknowledgedWithoutRetry'
        })
        if($matching.Count -gt 1){throw 'Duplicate global no-retry acknowledgement records exist for this RequestId, regardless of ConversationId.'}
        if([string]$active.Status -eq 'Free'){
            if($matching.Count -eq 1){return [pscustomobject]@{Status='AlreadyAcknowledged';RequestId=[string]$active.RequestId;ConversationId=[string]$active.ConversationId}}
            throw 'Lease is free but has no matching durable no-retry acknowledgement; it cannot be reconciled automatically.'
        }
        if([string]$active.Outcome -ceq 'OutcomeUnknownAcknowledgementPending'){
            if($matching.Count -eq 1){return [pscustomobject]@{Status='AcknowledgementPending';RequestId=[string]$active.RequestId;ConversationId=[string]$active.ConversationId}}
            throw 'Lease is marked acknowledgement-pending but its exact global no-retry event is missing; the generation lane remains blocked.'
        }
        if([string]$active.Status -cne 'OutcomeUnknown'){throw ('No unresolved unknown outcome exists; current lease status='+[string]$active.Status)}
        if($matching.Count -eq 0){
            [void](Write-Qwen36LeaseEvent -BasePath $BasePath -EventType 'UnknownOutcomeAcknowledgedWithoutRetry' -Data ([ordered]@{
                RequestId=[string]$active.RequestId;ConversationId=[string]$active.ConversationId
                DispatchId=[string]$identity.DispatchId;LeaseId=[string]$identity.LeaseId
                ResponseSha256=[string]$active.ResponseSha256;AcknowledgedAtUtc=[DateTime]::UtcNow.ToString('o')
                NoRetry=$true
            }))
        }
        # Do not free active.json here. The matching conversation acknowledgement,
        # metadata and any linked RPG campaign must be durably finalized first.
        $active.Outcome='OutcomeUnknownAcknowledgementPending'
        $active.Reason='The exact prior request has a durable global no-retry acknowledgement; conversation finalization is still required.'
        Set-Qwen36LeaseActive -State $active -BasePath $BasePath
        return [pscustomobject]@{Status='AcknowledgementPending';RequestId=[string]$active.RequestId;ConversationId=[string]$active.ConversationId}
    }finally{
        if($owns){try{$mutex.ReleaseMutex()}catch{}}
        if($null -ne $mutex){$mutex.Dispose()}
    }
}
function Complete-Qwen36UnknownLeaseAcknowledgement {
    param([Parameter(Mandatory=$true)][string]$RequestId,[Parameter(Mandatory=$true)][string]$ConversationId,[string]$BasePath='', [switch]$CallerOwnsMutex)
    $paths=Get-Qwen36LeasePaths -BasePath $BasePath
    $preIdentity=Get-Qwen36UnknownOutcomeIdentityEvidence -RequestId $RequestId -ConversationId $ConversationId -BasePath $BasePath -RequireGlobalAcknowledgement
    $historicalWithoutLeaseLock=[bool]$preIdentity.IsHistorical
    $historicalActiveBefore=if($historicalWithoutLeaseLock -and (Test-Path -LiteralPath $paths.ActivePath -PathType Leaf)){[IO.File]::ReadAllText($paths.ActivePath)}else{''}
    $mutex=$null
    $owns=$false
    try{
        if(-not $historicalWithoutLeaseLock -and -not $CallerOwnsMutex){
            $mutex=[System.Threading.Mutex]::new($false,$paths.MutexName)
            try{$owns=$mutex.WaitOne(0)}catch [System.Threading.AbandonedMutexException]{$owns=$true}
            if(-not $owns){throw 'Cannot finalize no-retry acknowledgement while another participating interactive client holds the generation lane.'}
        }
        $identity=Get-Qwen36UnknownOutcomeIdentityEvidence -RequestId $RequestId -ConversationId $ConversationId -BasePath $BasePath -RequireGlobalAcknowledgement
        $active=Get-Qwen36LeaseActive -BasePath $BasePath
        $isCurrent=([string]$active.RequestId -ceq $RequestId -and [string]$active.ConversationId -ceq $ConversationId -and [string]$active.Status -ne 'Free')
        if(-not $isCurrent){
            # Historical finalization validates against the archived lease only and
            # must not write, free or otherwise alter a newer active.json lease.
            $activePath=$paths.ActivePath
            $activeBefore=if(Test-Path -LiteralPath $activePath -PathType Leaf){[IO.File]::ReadAllText($activePath)}else{''}
            if($activeBefore -cne $historicalActiveBefore){throw 'The newer active.json lease changed during historical finalization preflight; no lane release was attempted.'}
            $conversation=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
            $statusHistory=Get-Qwen36ConversationRequestStatusHistory -Conversation $conversation -RequestId $RequestId
            $conversationAck=@($conversation.Events|Where-Object{$_.EventType -eq 'RequestOutcomeUnknownAcknowledged' -and [string]$_.Data.RequestId -ceq $RequestId})
            if($conversationAck.Count -ne 1 -or $statusHistory.ActiveEvents.Count -ne 1 -or
               [string]$conversation.Metadata.LastRequestId -cne $RequestId -or [string]$conversation.Metadata.Status -cne 'Active'){
                throw 'Historical conversation acknowledgement is not fully finalized; the newer generation lease remains untouched.'
            }
            if(Get-Command Complete-Qwen36RpgCampaignUnknownAcknowledgement -ErrorAction SilentlyContinue){
                [void](Complete-Qwen36RpgCampaignUnknownAcknowledgement -ConversationId $ConversationId -RequestId $RequestId -BasePath $BasePath)
            }
            $activeAfter=if(Test-Path -LiteralPath $activePath -PathType Leaf){[IO.File]::ReadAllText($activePath)}else{''}
            if($activeBefore -cne $activeAfter){throw 'Historical acknowledgement finalization unexpectedly changed the newer active.json lease.'}
            return [pscustomobject]@{Status='AcknowledgedSuperseded';RequestId=$RequestId;ConversationId=$ConversationId;LeaseId=$identity.LeaseId;DispatchId=$identity.DispatchId}
        }
        if([string]$active.Status -notin @('OutcomeUnknown','OutcomeUnknownAcknowledgementPending','Free')){
            throw ('Active lease status cannot be finalized as no-retry acknowledged: '+[string]$active.Status)
        }
        $leaseEvents=@(Read-Qwen36EventLog -Path $paths.EventsPath)
        $globalAck=@($leaseEvents|Where-Object{
            [string]$_.Data.RequestId -ceq $RequestId -and $_.EventType -eq 'UnknownOutcomeAcknowledgedWithoutRetry'
        })
        if($globalAck.Count -ne 1){throw 'Exactly one matching global no-retry acknowledgement must be durable before releasing the lane.'}
        $globalNoRetryProperty=$null
        if($null -ne $globalAck[0].Data){$globalNoRetryProperty=$globalAck[0].Data.PSObject.Properties['NoRetry']}
        if($null -eq $globalNoRetryProperty -or $globalNoRetryProperty.Value -isnot [bool] -or -not [bool]$globalNoRetryProperty.Value){
            throw 'The matching global no-retry acknowledgement must contain an actual Boolean true NoRetry value; the generation lane remains blocked.'
        }
        $conversation=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
        # The shared validator enforces a strict Boolean acknowledgement and its exact
        # Pending -> OutcomeUnknown -> acknowledgement -> Active sequence.
        $statusHistory=Get-Qwen36ConversationRequestStatusHistory -Conversation $conversation -RequestId $RequestId
        if($statusHistory.ActiveEvents.Count -ne 1){
            throw 'Exactly one matching durable Active status event must follow the no-retry acknowledgement before releasing the lane.'
        }
        $conversationAck=@($conversation.Events|Where-Object{
            $rid=if($null -ne $_.Data.PSObject.Properties['RequestId']){[string]$_.Data.RequestId}else{''}
            $rid -ceq $RequestId -and $_.EventType -eq 'RequestOutcomeUnknownAcknowledged'
        })
        if($conversationAck.Count -ne 1){throw 'Exactly one matching conversation no-retry acknowledgement must be durable before releasing the lane.'}
        if([string]$conversation.Metadata.LastRequestId -cne $RequestId -or [string]$conversation.Metadata.Status -cne 'Active'){
            throw 'Conversation metadata does not identify the exact acknowledged request as Active; the global lane remains blocked.'
        }
        if(Get-Command Complete-Qwen36RpgCampaignUnknownAcknowledgement -ErrorAction SilentlyContinue){
            [void](Complete-Qwen36RpgCampaignUnknownAcknowledgement -ConversationId $ConversationId -RequestId $RequestId -BasePath $BasePath)
        }
        if([string]$active.Status -eq 'Free'){
            return [pscustomobject]@{Status='AlreadyFinalized';RequestId=$RequestId;ConversationId=$ConversationId}
        }
        # Revalidate after optional campaign finalization and immediately before release.
        $conversation=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
        $finalStatusHistory=Get-Qwen36ConversationRequestStatusHistory -Conversation $conversation -RequestId $RequestId
        if($finalStatusHistory.ActiveEvents.Count -ne 1 -or
           [string]$conversation.Metadata.LastRequestId -cne $RequestId -or [string]$conversation.Metadata.Status -cne 'Active'){
            throw 'The exact ordered conversation acknowledgement and Active status must remain durable immediately before global lease release.'
        }
        if(-not(Test-Path -LiteralPath $paths.ArchivePath -PathType Container)){New-Item -ItemType Directory -Path $paths.ArchivePath -Force|Out-Null}
        $archivePath=Join-Path $paths.ArchivePath ($RequestId+'.unknown.json')
        if(-not(Test-Path -LiteralPath $archivePath -PathType Leaf)){
            $archiveValue=$active|Select-Object *
            $archiveValue.Status='OutcomeUnknown'
            Write-Qwen36AtomicJson -Path $archivePath -Value $archiveValue
        }
        [void](Assert-Qwen36UnknownLeaseArchiveIdentity -ArchivePath $archivePath -Active $active)
        $active.Status='Free'
        $active.Outcome='OutcomeUnknownAcknowledged'
        $active.Reason='The exact prior request has matching durable global and conversation no-retry acknowledgements; any linked campaign was finalized.'
        $active.TerminalAtUtc=[DateTime]::UtcNow.ToString('o')
        Set-Qwen36LeaseActive -State $active -BasePath $BasePath
        return [pscustomobject]@{Status='Acknowledged';RequestId=$RequestId;ConversationId=$ConversationId}
    }finally{
        if($owns){try{$mutex.ReleaseMutex()}catch{}}
        if($null -ne $mutex){$mutex.Dispose()}
    }
}

