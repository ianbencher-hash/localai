Set-StrictMode -Version 2.0

$script:Qwen36InteractiveMaxTokens = 768
$script:Qwen36InteractiveContextTokens = 4096
$script:Qwen36InteractiveTemplateReserve = 384
$script:Qwen36InteractiveSafetyMargin = 192

function Get-Qwen36InteractiveProperty {
    param($Object,[string]$Name,$Default=$null)
    if($null -ne $Object -and $Object -is [System.Collections.IDictionary] -and $Object.Contains($Name)){return $Object[$Name]}
    if($null -ne $Object -and $null -ne $Object.PSObject.Properties[$Name]){return $Object.$Name}
    return $Default
}

function New-Qwen36MessagesCountRequest {
    param([string]$ApiModelId,[string]$SystemPrompt,[object[]]$History,[int]$MaxTokens=$script:Qwen36InteractiveMaxTokens)
    $messages=@()
    foreach($message in @($History)){
        $role=[string](Get-Qwen36InteractiveProperty -Object $message -Name 'role' -Default '')
        $content=[string](Get-Qwen36InteractiveProperty -Object $message -Name 'content' -Default '')
        if($role -notin @('user','assistant') -or [string]::IsNullOrWhiteSpace($content)){throw 'Conversation history contains an unsupported role or empty message.'}
        $messages+=,[ordered]@{role=$role;content=$content}
    }
    $body=[ordered]@{
        model=$ApiModelId
        system=$SystemPrompt
        messages=@($messages)
        max_tokens=$MaxTokens
        thinking=[ordered]@{type='enabled'}
    }
    return [pscustomobject]@{Body=$body;RequestJson=(ConvertTo-Qwen36CompactJson -Value $body);Messages=@($messages)}
}

function New-Qwen36CompletionRequest {
    param([string]$ApiModelId,[string]$SystemPrompt,[object[]]$History,[string]$UserText,[int]$MaxTokens=$script:Qwen36InteractiveMaxTokens)
    $messages=@()
    foreach($message in @($History)){
        $role=[string](Get-Qwen36InteractiveProperty -Object $message -Name 'role' -Default '')
        $content=[string](Get-Qwen36InteractiveProperty -Object $message -Name 'content' -Default '')
        if($role -notin @('user','assistant') -or [string]::IsNullOrWhiteSpace($content)){throw 'Conversation history contains an unsupported role or empty message.'}
        $messages+=,[ordered]@{role=$role;content=$content}
    }
    if([string]::IsNullOrWhiteSpace($UserText)){throw 'User message is empty.'}
    $messages+=,[ordered]@{role='user';content=$UserText}
    $generationMessages=@([ordered]@{role='system';content=$SystemPrompt}) + @($messages)
    $body=[ordered]@{
        model=$ApiModelId
        messages=@($generationMessages)
        max_tokens=$MaxTokens
        stream=$false
        chat_template_kwargs=[ordered]@{enable_thinking=$true}
    }
    return [pscustomobject]@{Body=$body;RequestJson=(ConvertTo-Qwen36CompactJson -Value $body);Messages=@($messages)}
}

function Test-Qwen36InteractiveMessageParity {
    param($CountRequest,$CompletionRequest)
    $errors=New-Object System.Collections.ArrayList
    $countBody=$CountRequest.Body;$completionBody=$CompletionRequest.Body
    $countSystem=[string](Get-Qwen36InteractiveProperty -Object $countBody -Name 'system' -Default '')
    $completionMessages=@(Get-Qwen36InteractiveProperty -Object $completionBody -Name 'messages' -Default @())
    if([string](Get-Qwen36InteractiveProperty -Object $countBody -Name 'model' -Default '') -cne [string](Get-Qwen36InteractiveProperty -Object $completionBody -Name 'model' -Default '')){[void]$errors.Add('ModelIdMismatch')}
    if($completionMessages.Count -lt 2){[void]$errors.Add('CompletionMessagesMissingSystemOrUser')}
    elseif([string]$completionMessages[0].role -cne 'system' -or [string]$completionMessages[0].content -cne $countSystem){[void]$errors.Add('SystemMessageMismatch')}
    $countMessages=@(Get-Qwen36InteractiveProperty -Object $countBody -Name 'messages' -Default @())
    $generationMessages=@()
    if($completionMessages.Count -gt 1){$generationMessages=@($completionMessages | Select-Object -Skip 1)}
    if($countMessages.Count -ne $generationMessages.Count){[void]$errors.Add(('MessageCountMismatch: count='+$countMessages.Count+'; generation='+$generationMessages.Count))}
    $length=[Math]::Min($countMessages.Count,$generationMessages.Count)
    for($i=0;$i -lt $length;$i++){
        if([string]$countMessages[$i].role -cne [string]$generationMessages[$i].role){[void]$errors.Add(('RoleMismatchAtMessage'+$i))}
        if([string]$countMessages[$i].content -cne [string]$generationMessages[$i].content){[void]$errors.Add(('ContentMismatchAtMessage'+$i))}
    }
    if([int](Get-Qwen36InteractiveProperty -Object $countBody -Name 'max_tokens' -Default 0) -ne [int](Get-Qwen36InteractiveProperty -Object $completionBody -Name 'max_tokens' -Default -1)){[void]$errors.Add('MaxTokensMismatch')}
    if([string](Get-Qwen36InteractiveProperty -Object (Get-Qwen36InteractiveProperty -Object $countBody -Name 'thinking' -Default $null) -Name 'type' -Default '') -cne 'enabled'){[void]$errors.Add('CountRouteThinkingNotEnabled')}
    $thinking=Get-Qwen36InteractiveProperty -Object (Get-Qwen36InteractiveProperty -Object $completionBody -Name 'chat_template_kwargs' -Default $null) -Name 'enable_thinking' -Default $false
    if($thinking -isnot [bool] -or -not [bool]$thinking){[void]$errors.Add('CompletionThinkingNotExplicitlyEnabled')}
    return [pscustomobject]@{Passed=($errors.Count -eq 0);Errors=@($errors.ToArray());CountMessageCount=$countMessages.Count;CompletionMessageCount=$generationMessages.Count}
}

function Get-Qwen36InteractiveContextBudget {
    param([Parameter(Mandatory=$true)][int]$InputTokens,[int]$MaxTokens=$script:Qwen36InteractiveMaxTokens,[int]$ContextTokens=$script:Qwen36InteractiveContextTokens,[int]$TemplateReserveTokens=$script:Qwen36InteractiveTemplateReserve,[int]$SafetyMarginTokens=$script:Qwen36InteractiveSafetyMargin)
    if($InputTokens -lt 1 -or $MaxTokens -lt 1 -or $ContextTokens -ne 4096 -or $TemplateReserveTokens -ne 384 -or $SafetyMarginTokens -ne 192){throw 'Invalid Qwen interactive context-budget contract.'}
    $required=$InputTokens+$MaxTokens+$TemplateReserveTokens+$SafetyMarginTokens
    return [pscustomobject]@{
        InputTokens=$InputTokens;RequestedOutputTokens=$MaxTokens;TemplateReserveTokens=$TemplateReserveTokens
        SafetyMarginTokens=$SafetyMarginTokens;RequiredTokens=$required;ContextTokens=$ContextTokens
        RemainingTokens=($ContextTokens-$required);Fits=($required -le $ContextTokens)
    }
}

function Assert-Qwen36InteractiveRuntime {
    param([Parameter(Mandatory=$true)][string]$StatePath)
    if(-not(Test-Path -LiteralPath $StatePath -PathType Leaf)){throw 'Qwen3.6 RustingStrata 1.8.9 is not started. Return to the Qwen menu and use the existing 1.8.9 start option first.'}
    $state=Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8|ConvertFrom-Json
    if([string]$state.Status -cne 'Running' -or [string]$state.RuntimeId -cne 'RustingStrata-1.8.9-Vulkan' -or [string]$state.ApiModelId -cne 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -or [int]$state.ContextTokens -ne 4096){
        throw 'Saved Qwen lifecycle state does not identify the approved running RustingStrata 1.8.9 / Qwen3.6 / 4096-token route.'
    }
    if([string]$state.SmokeStatus -cne 'Passed' -or -not [bool]$state.SmokeEvidenceReused -or [string]$state.SmokeEvidenceRunId -cne (Get-Qwen36AcceptedTechnicalSmokeRunId)){
        throw 'The server state does not prove reuse of the accepted Qwen3.6 1.8.9 technical smoke record.'
    }
    $owner=Get-Qwen36Ownership -State $state
    if(-not $owner.Exists -or -not $owner.Owned){throw ('Qwen runtime process ownership check failed: '+[string]$owner.Reason)}
    $health=Invoke-RestMethod -Uri ([string]$state.ApiBaseUri+'/health') -Method Get -TimeoutSec 5
    if([string]$health.status -cne 'ok'){throw 'Qwen runtime /health did not report status=ok.'}
    $models=Invoke-RestMethod -Uri ([string]$state.ApiBaseUri+'/v1/models') -Method Get -TimeoutSec 15
    $items=@($models.data)
    if($items.Count -ne 1 -or [string]$items[0].id -cne 'Qwen3.6-35B-A3B-UD-Q2_K_XL'){throw 'Qwen runtime API model identity mismatch.'}
    $props=Invoke-RestMethod -Uri ([string]$state.ApiBaseUri+'/props') -Method Get -TimeoutSec 15
    if([int]$props.default_generation_settings.n_ctx -ne 4096 -or [int]$props.total_slots -ne 1){throw 'Qwen runtime /props must report the fixed 4096 context and exactly one API slot.'}
    return [pscustomobject]@{State=$state;ApiBaseUri=([string]$state.ApiBaseUri);ApiModelId=[string]$items[0].id;ContextTokens=4096;Slots=1}
}

function Get-Qwen36InputTokenCount {
    param([Parameter(Mandatory=$true)][string]$ApiBaseUri,[Parameter(Mandatory=$true)]$CountRequest)
    $response=Invoke-RestMethod -Uri ($ApiBaseUri+'/v1/messages/count_tokens') -Method Post -ContentType 'application/json' -Body $CountRequest.RequestJson -TimeoutSec 60
    $tokens=Get-Qwen36InteractiveProperty -Object $response -Name 'input_tokens' -Default $null
    if($tokens -isnot [int] -and $tokens -isnot [long]){throw 'RustingStrata /v1/messages/count_tokens omitted an integer input_tokens value.'}
    if([int]$tokens -lt 1){throw 'RustingStrata /v1/messages/count_tokens returned an invalid input_tokens count.'}
    return [int]$tokens
}

function Invoke-Qwen36InteractiveHttpRequest {
    param([Parameter(Mandatory=$true)][string]$Uri,[Parameter(Mandatory=$true)][byte[]]$RequestBytes,[int]$TimeoutSeconds=3600,[scriptblock]$OnBytesCommitted)
    $request=[System.Net.HttpWebRequest]::Create($Uri)
    $request.Method='POST';$request.ContentType='application/json; charset=utf-8';$request.Accept='application/json'
    $request.UserAgent='LocalAI-Experimental-Qwen36-Chat/1';$request.Timeout=$TimeoutSeconds*1000;$request.ReadWriteTimeout=$TimeoutSeconds*1000
    $request.AllowAutoRedirect=$false;$request.Proxy=$null;$request.ContentLength=[Int64]$RequestBytes.Length
    $stream=$null;$response=$null
    try{
        $stream=$request.GetRequestStream()
        $stream.Write($RequestBytes,0,$RequestBytes.Length);$stream.Flush()
        if($null -ne $OnBytesCommitted){& $OnBytesCommitted -ByteCount $RequestBytes.Length}
        $stream.Dispose();$stream=$null
        $response=[System.Net.HttpWebResponse]$request.GetResponse()
        $reader=New-Object System.IO.StreamReader($response.GetResponseStream(),[System.Text.Encoding]::UTF8,$true)
        try{$body=$reader.ReadToEnd()}finally{$reader.Dispose()}
        $status=[int]$response.StatusCode
        return [pscustomobject]@{HttpStatus=$status;Body=$body;Sha256=(Get-Qwen36Sha256Text -Text $body);Headers=$response.Headers}
    } catch [System.Net.WebException] {
        if($null -ne $_.Exception.Response){
            $errorResponse=[System.Net.HttpWebResponse]$_.Exception.Response
            $status=[int]$errorResponse.StatusCode;$headers=$errorResponse.Headers
            $reader=New-Object System.IO.StreamReader($errorResponse.GetResponseStream(),[System.Text.Encoding]::UTF8,$true)
            try{$body=$reader.ReadToEnd()}finally{$reader.Dispose();$errorResponse.Dispose()}
            return [pscustomobject]@{HttpStatus=$status;Body=$body;Sha256=(Get-Qwen36Sha256Text -Text $body);Headers=$headers;IsHttpError=$true}
        }
        throw
    } finally {
        if($null -ne $stream){try{$stream.Dispose()}catch{}}
        if($null -ne $response){try{$response.Dispose()}catch{}}
    }
}

function Recover-Qwen36ConversationPendingRequest {
    param([Parameter(Mandatory=$true)][string]$ConversationId,[string]$BasePath='')
    $conversation=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
    if([string]$conversation.Metadata.Status -ne 'RequestPending'){return [pscustomobject]@{Status=[string]$conversation.Metadata.Status;Recovered=$false}}
    $prepared=@($conversation.Events|Where-Object {$_.EventType -eq 'RequestPrepared'})
    if($prepared.Count -eq 0){Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'Corrupt' -Reason 'RequestPending metadata has no RequestPrepared event.' -BasePath $BasePath;throw 'Pending conversation has no prepared request record.'}
    $pending=$prepared[$prepared.Count-1];$requestId=[string]$pending.Data.RequestId
    $refreshed=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
    $terminal=@($refreshed.Events|Where-Object {
        $rid=if($null -ne $_.Data.PSObject.Properties['RequestId']){[string]$_.Data.RequestId}else{''}
        ($rid -ceq $requestId) -and ($_.EventType -in @('RequestResponseReceived','RequestTerminalFailure','RequestOutcomeUnknown','RequestRejectedBeforeDispatch','RequestPreflightFailed'))
    })
    if($terminal.Count -gt 0){
        $last=$terminal[$terminal.Count-1]
        if([string]$last.EventType -eq 'RequestResponseReceived' -and [string]$refreshed.Metadata.Status -eq 'RequestPending'){
            $parityProperty=$last.Data.PSObject.Properties['PromptCountParityPassed']
            if($null -eq $parityProperty -or -not [bool]$last.Data.PromptCountParityPassed){
                Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'ParityMismatch' -Reason 'Recovered response lacks verified completion prompt-token parity.' -RequestId $requestId -BasePath $BasePath
                return [pscustomobject]@{Status='ParityMismatch';Recovered=$true;Outcome='CompletedWithParityMismatch'}
            }
            Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'Active' -Reason 'Recovered a durable terminal response from the append-only conversation journal.' -RequestId $requestId -BasePath $BasePath
            return [pscustomobject]@{Status='Active';Recovered=$true;Outcome='Completed'}
        }
        if([string]$last.EventType -eq 'RequestTerminalFailure' -and [string]$refreshed.Metadata.Status -eq 'RequestPending'){
            Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'Active' -Reason 'Recovered a durable terminal HTTP/runtime failure; the request was not retried.' -RequestId $requestId -BasePath $BasePath
            return [pscustomobject]@{Status='Active';Recovered=$true;Outcome='TerminalFailure'}
        }
        if([string]$last.EventType -eq 'RequestRejectedBeforeDispatch' -and [string]$refreshed.Metadata.Status -eq 'RequestPending'){
            Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'Active' -Reason 'Recovered a request proven not dispatched; it was not replayed.' -RequestId $requestId -BasePath $BasePath
            return [pscustomobject]@{Status='Active';Recovered=$true;Outcome='RejectedBeforeDispatch'}
        }
        if([string]$last.EventType -eq 'RequestOutcomeUnknown' -and [string]$refreshed.Metadata.Status -eq 'RequestPending'){
            Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'OutcomeUnknown' -Reason 'A prior dispatched request has no terminal response evidence. No retry is allowed.' -RequestId $requestId -BasePath $BasePath
            return [pscustomobject]@{Status='OutcomeUnknown';Recovered=$true;Outcome='OutcomeUnknown'}
        }
        return [pscustomobject]@{Status=[string]$refreshed.Metadata.Status;Recovered=$false}
    }
    $leaseRecovery=Recover-Qwen36AbandonedInteractiveLease -BasePath $BasePath
    if([string]$leaseRecovery.Status -eq 'Busy'){return [pscustomobject]@{Status='RequestPending';Recovered=$false;Reason=[string]$leaseRecovery.Reason}}
    $leasePaths=Get-Qwen36LeasePaths -BasePath $BasePath
    $leaseEvents=@(Read-Qwen36EventLog -Path $leasePaths.EventsPath)
    $forRequest=@($leaseEvents|Where-Object {
        $rid=if($null -ne $_.Data.PSObject.Properties['RequestId']){[string]$_.Data.RequestId}else{''}
        $rid -ceq $requestId
    })
    $acquired=@($forRequest|Where-Object {$_.EventType -eq 'InteractiveLeaseAcquired'})
    $rejected=@($forRequest|Where-Object {$_.EventType -eq 'LeaseRejectedBeforeDispatch'})
    if($acquired.Count -eq 0 -or $rejected.Count -gt 0){
        [void](Add-Qwen36ConversationEvent -ConversationId $ConversationId -EventType 'RequestRejectedBeforeDispatch' -Data ([ordered]@{RequestId=$requestId;UserText=[string]$pending.Data.UserText;Reason='Recovered prepared request with no HTTP generation dispatch. It was not replayed.'}) -BasePath $BasePath)
        Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'Active' -Reason 'Prepared request was proven not dispatched and was not replayed.' -RequestId $requestId -BasePath $BasePath
        return [pscustomobject]@{Status='Active';Recovered=$true;Outcome='RejectedBeforeDispatch'}
    }
    $active=Get-Qwen36LeaseActive -BasePath $BasePath
    if([string]$active.RequestId -ceq $requestId -and [string]$active.Status -eq 'OutcomeUnknown'){
        [void](Add-Qwen36ConversationEvent -ConversationId $ConversationId -EventType 'RequestOutcomeUnknown' -Data ([ordered]@{RequestId=$requestId;UserText=[string]$pending.Data.UserText;Reason=[string]$active.Reason;NoAutomaticRetry=$true}) -BasePath $BasePath)
        Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'OutcomeUnknown' -Reason ([string]$active.Reason) -RequestId $requestId -BasePath $BasePath
        return [pscustomobject]@{Status='OutcomeUnknown';Recovered=$true;Outcome='OutcomeUnknown'}
    }
    if([string]$active.RequestId -ceq $requestId -and [string]$active.Status -in @('Acquired','DispatchStarted','RequestBytesCommitted')){
        return [pscustomobject]@{Status='RequestPending';Recovered=$false;Reason='The lease still reports an active request. A second dispatch is blocked.'}
    }
    if(@($forRequest|Where-Object {$_.EventType -eq 'InteractiveOutcomeUnknown'}).Count -gt 0 -or @($forRequest|Where-Object {$_.EventType -eq 'InteractiveDispatchStarted'}).Count -gt 0){
        [void](Add-Qwen36ConversationEvent -ConversationId $ConversationId -EventType 'RequestOutcomeUnknown' -Data ([ordered]@{RequestId=$requestId;UserText=[string]$pending.Data.UserText;Reason='A dispatch was entered but no durable terminal response is available. No retry was made.'}) -BasePath $BasePath)
        Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'OutcomeUnknown' -Reason 'A prior request outcome is unresolved. Acknowledge it explicitly; never replay it.' -RequestId $requestId -BasePath $BasePath
        return [pscustomobject]@{Status='OutcomeUnknown';Recovered=$true;Outcome='OutcomeUnknown'}
    }
    return [pscustomobject]@{Status='RequestPending';Recovered=$false;Reason='Prepared request is awaiting lease recovery; no new generation is permitted.'}
}

function Get-Qwen36RuntimeIdentityForTurn {
    param(
        [Parameter(Mandatory=$true)][string]$StatePath,
        [Parameter(Mandatory=$true)][string]$ExpectedApiBaseUri,
        [Parameter(Mandatory=$true)][string]$ExpectedApiModelId,
        [scriptblock]$RuntimeValidator=$null
    )
    if($null -ne $RuntimeValidator){$runtime=& $RuntimeValidator -StatePath $StatePath}
    else{$runtime=Assert-Qwen36InteractiveRuntime -StatePath $StatePath}
    if($null -eq $runtime){throw 'Runtime identity validator returned no runtime record.'}
    if([string]$runtime.ApiBaseUri -cne $ExpectedApiBaseUri){throw 'The verified RustingStrata API endpoint differs from the console endpoint. Generation is blocked.'}
    if([string]$runtime.ApiModelId -cne $ExpectedApiModelId){throw 'The verified Qwen API model differs from the console model. Generation is blocked.'}
    if([int]$runtime.ContextTokens -ne 4096 -or [int]$runtime.Slots -ne 1){throw 'The verified runtime no longer satisfies the fixed 4096-context / one-slot contract.'}
    return $runtime
}

function Recover-Qwen36ConversationUnknownAcknowledgement {
    param([Parameter(Mandatory=$true)][string]$ConversationId,[string]$BasePath='')
    $conversation=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
    $prepared=@($conversation.Events|Where-Object {$_.EventType -eq 'RequestOutcomeUnknownAcknowledgementPrepared'})
    if($prepared.Count -eq 0){return [pscustomobject]@{Status='NoPendingAcknowledgement';Recovered=$false}}
    $intent=$prepared[$prepared.Count-1]
    $requestId=[string]$intent.Data.RequestId
    $finalized=@($conversation.Events|Where-Object {
        $eventRequestId=if($null -ne $_.Data.PSObject.Properties['RequestId']){[string]$_.Data.RequestId}else{''}
        ($eventRequestId -ceq $requestId) -and $_.EventType -eq 'RequestOutcomeUnknownAcknowledged'
    })
    if($finalized.Count -gt 0){
        # A previous acknowledgement must never overwrite a later request's Pending/OutcomeUnknown state.
        if([string]$conversation.Metadata.LastRequestId -ceq $requestId -and [string]$conversation.Metadata.Status -eq 'OutcomeUnknown'){
            Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'Active' -Reason 'Recovered the durable acknowledgement of an unknown outcome; the request was not replayed.' -RequestId $requestId -BasePath $BasePath
        }
        return [pscustomobject]@{Status='Acknowledged';Recovered=$true;RequestId=$requestId}
    }
    $active=Get-Qwen36LeaseActive -BasePath $BasePath
    if([string]$active.RequestId -cne $requestId -or [string]$active.ConversationId -cne $ConversationId){
        throw 'The pending conversation acknowledgement does not match the durable global lease identity; generation remains blocked.'
    }
    if([string]$active.Status -eq 'OutcomeUnknown'){
        Resolve-Qwen36UnknownLease -Confirmation 'I ACKNOWLEDGE THE PRIOR REQUEST OUTCOME IS UNKNOWN AND WILL NOT RETRY IT' -BasePath $BasePath -ExpectedRequestId $requestId -ExpectedConversationId $ConversationId
    }elseif([string]$active.Status -eq 'Free'){
        $leasePaths=Get-Qwen36LeasePaths -BasePath $BasePath
        $leaseEvents=@(Read-Qwen36EventLog -Path $leasePaths.EventsPath)
        $globalAcknowledgement=@($leaseEvents|Where-Object {
            $eventRequestId=if($null -ne $_.Data.PSObject.Properties['RequestId']){[string]$_.Data.RequestId}else{''}
            ($eventRequestId -ceq $requestId) -and $_.EventType -eq 'UnknownOutcomeAcknowledgedWithoutRetry'
        })
        if($globalAcknowledgement.Count -eq 0){throw 'Global lease is free but lacks the matching durable no-retry acknowledgement; generation remains blocked.'}
    }else{
        throw ('The lease is not in a recoverable acknowledgement state: '+[string]$active.Status)
    }
    $conversation=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
    $finalized=@($conversation.Events|Where-Object {
        $eventRequestId=if($null -ne $_.Data.PSObject.Properties['RequestId']){[string]$_.Data.RequestId}else{''}
        ($eventRequestId -ceq $requestId) -and $_.EventType -eq 'RequestOutcomeUnknownAcknowledged'
    })
    if($finalized.Count -eq 0){
        [void](Add-Qwen36ConversationEvent -ConversationId $ConversationId -EventType 'RequestOutcomeUnknownAcknowledged' -Data ([ordered]@{RequestId=$requestId;AcknowledgedAtUtc=[DateTime]::UtcNow.ToString('o');NoRetry=$true;RecoveredFromPreparedAcknowledgement=$true}) -BasePath $BasePath)
    }
    if([string]$conversation.Metadata.LastRequestId -ceq $requestId){
        Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'Active' -Reason 'The prior request remains unknown and was not replayed; its explicit no-retry acknowledgement is durable.' -RequestId $requestId -BasePath $BasePath
    }
    return [pscustomobject]@{Status='Acknowledged';Recovered=$true;RequestId=$requestId}
}

function Send-Qwen36ConversationTurn {
    param(
        [Parameter(Mandatory=$true)][string]$ConversationId,
        [Parameter(Mandatory=$true)][string]$UserText,
        [Parameter(Mandatory=$true)][string]$StatePath,
        [Parameter(Mandatory=$true)][string]$ApiBaseUri,
        [Parameter(Mandatory=$true)][string]$ApiModelId,
        [string]$BasePath='',
        [scriptblock]$RuntimeValidator=$null,
        [scriptblock]$CountTokenProvider=$null,
        [scriptblock]$CompletionTransport=$null
    )
    if([string]::IsNullOrWhiteSpace($UserText)){throw 'Message cannot be empty.'}
    [void](Recover-Qwen36ConversationUnknownAcknowledgement -ConversationId $ConversationId -BasePath $BasePath)
    $verifiedRuntime=Get-Qwen36RuntimeIdentityForTurn -StatePath $StatePath -ExpectedApiBaseUri $ApiBaseUri -ExpectedApiModelId $ApiModelId -RuntimeValidator $RuntimeValidator
    $conversation=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
    if([string]$conversation.Metadata.Status -eq 'RequestPending'){
        $recovery=Recover-Qwen36ConversationPendingRequest -ConversationId $ConversationId -BasePath $BasePath
        if([string]$recovery.Status -ne 'Active'){throw ('Conversation remains blocked: '+[string]$recovery.Status+' '+[string]$recovery.Reason)}
        $conversation=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
    }
    if([string]$conversation.Metadata.Status -ne 'Active'){throw ('Conversation status blocks generation: '+[string]$conversation.Metadata.Status+'. '+[string]$conversation.Metadata.StatusReason)}
    $history=@(Get-Qwen36ConversationHistory -ConversationId $ConversationId -BasePath $BasePath)
    $countHistory=@($history) + @([ordered]@{role='user';content=$UserText})
    $countRequest=New-Qwen36MessagesCountRequest -ApiModelId $ApiModelId -SystemPrompt ([string]$conversation.Metadata.SystemPrompt) -History $countHistory
    $completionRequest=New-Qwen36CompletionRequest -ApiModelId $ApiModelId -SystemPrompt ([string]$conversation.Metadata.SystemPrompt) -History $history -UserText $UserText
    $parity=Test-Qwen36InteractiveMessageParity -CountRequest $countRequest -CompletionRequest $completionRequest
    if(-not $parity.Passed){
        [void](Add-Qwen36ConversationEvent -ConversationId $ConversationId -EventType 'RequestParityMismatch' -Data ([ordered]@{Errors=@($parity.Errors);CountRequestSha256=(Get-Qwen36Sha256Text -Text $countRequest.RequestJson);CompletionRequestSha256=(Get-Qwen36Sha256Text -Text $completionRequest.RequestJson)}) -BasePath $BasePath)
        Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'ParityMismatch' -Reason (@($parity.Errors)-join '; ') -BasePath $BasePath
        throw ('Qwen count/completion message parity failed; no generation dispatched: '+(@($parity.Errors)-join '; '))
    }
    if($null -ne $CountTokenProvider){$inputTokens=[int](& $CountTokenProvider -ApiBaseUri $ApiBaseUri -CountRequest $countRequest)}
    else{$inputTokens=Get-Qwen36InputTokenCount -ApiBaseUri $ApiBaseUri -CountRequest $countRequest}
    $budget=Get-Qwen36InteractiveContextBudget -InputTokens $inputTokens
    if(-not $budget.Fits){
        [void](Add-Qwen36ConversationEvent -ConversationId $ConversationId -EventType 'RequestPreflightFailed' -Data ([ordered]@{InputTokens=$inputTokens;RequiredTokens=$budget.RequiredTokens;ContextTokens=$budget.ContextTokens;Reason='Request plus output budget, 384-token template reserve and 192-token safety margin exceeds 4096.'}) -BasePath $BasePath)
        throw ('Context preflight rejected the request: required='+$budget.RequiredTokens+'; context=4096. No generation was sent and no text was truncated.')
    }
    $requestId=[Guid]::NewGuid().ToString('N')
    $requestHash=Get-Qwen36Sha256Text -Text $completionRequest.RequestJson
    [void](Add-Qwen36ConversationEvent -ConversationId $ConversationId -EventType 'RequestPrepared' -Data ([ordered]@{RequestId=$requestId;UserText=$UserText;RequestSha256=$requestHash;InputTokens=$inputTokens;RequestedOutputTokens=$script:Qwen36InteractiveMaxTokens;TemplateReserveTokens=384;SafetyMarginTokens=192;ContextTokens=4096}) -BasePath $BasePath)
    Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'RequestPending' -Reason 'Request prepared; waiting for the experimental interactive generation lease.' -RequestId $requestId -BasePath $BasePath
    $leaseAdmission=Enter-Qwen36InteractiveLease -ConversationId $ConversationId -RequestId $requestId -PayloadSha256 $requestHash -BasePath $BasePath
    if([string]$leaseAdmission.Status -ne 'Admitted'){
        [void](Add-Qwen36ConversationEvent -ConversationId $ConversationId -EventType 'RequestRejectedBeforeDispatch' -Data ([ordered]@{RequestId=$requestId;UserText=$UserText;Reason=[string]$leaseAdmission.Reason;AdmissionStatus=[string]$leaseAdmission.Status}) -BasePath $BasePath)
        Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'Active' -Reason ('No generation dispatched: '+[string]$leaseAdmission.Reason) -RequestId $requestId -BasePath $BasePath
        throw ('Interactive lease '+[string]$leaseAdmission.Status+': '+[string]$leaseAdmission.Reason)
    }
    $lease=$leaseAdmission.Lease;$dispatchEntered=$false;$leaseFinalized=$false;$conversationTerminalWritten=$false
    try{
        # Revalidate process ownership and the complete API identity contract immediately before dispatch.
        $dispatchRuntime=Get-Qwen36RuntimeIdentityForTurn -StatePath $StatePath -ExpectedApiBaseUri $ApiBaseUri -ExpectedApiModelId $ApiModelId -RuntimeValidator $RuntimeValidator
        if([string]$dispatchRuntime.ApiBaseUri -cne [string]$verifiedRuntime.ApiBaseUri -or [string]$dispatchRuntime.ApiModelId -cne [string]$verifiedRuntime.ApiModelId){
            throw 'RustingStrata runtime identity changed between count preflight and generation dispatch.'
        }
        $dispatchId=Start-Qwen36InteractiveDispatch -Lease $lease -Route '/v1/chat/completions'
        $dispatchEntered=$true
        $onBytesCommitted={
            param($ByteCount)
            Set-Qwen36InteractiveRequestBytesCommitted -Lease $lease -ByteCount $ByteCount
        }
        if($null -ne $CompletionTransport){
            $http=& $CompletionTransport -Uri ($ApiBaseUri+'/v1/chat/completions') -RequestJson $completionRequest.RequestJson -OnBytesCommitted $onBytesCommitted
        }else{
            $encoding=New-Object System.Text.UTF8Encoding($false);$requestBytes=$encoding.GetBytes($completionRequest.RequestJson)
            $http=Invoke-Qwen36InteractiveHttpRequest -Uri ($ApiBaseUri+'/v1/chat/completions') -RequestBytes $requestBytes -TimeoutSeconds 3600 -OnBytesCommitted $onBytesCommitted
        }
        if($http.HttpStatus -lt 200 -or $http.HttpStatus -ge 300){
            [void](Add-Qwen36ConversationEvent -ConversationId $ConversationId -EventType 'RequestTerminalFailure' -Data ([ordered]@{RequestId=$requestId;UserText=$UserText;HttpStatus=$http.HttpStatus;ResponseSha256=$http.Sha256;ResponseBody=$http.Body;Reason='Runtime returned a terminal HTTP error response; no retry was made.'}) -BasePath $BasePath)
            $conversationTerminalWritten=$true
            Complete-Qwen36InteractiveLease -Lease $lease -Outcome TerminalFailure -ResponseSha256 $http.Sha256 -HttpStatus $http.HttpStatus -Reason 'Terminal HTTP error response.'
            $leaseFinalized=$true
            Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'Active' -Reason 'The last request returned a terminal HTTP failure. It was not retried.' -RequestId $requestId -BasePath $BasePath
            throw ('RustingStrata returned terminal HTTP '+$http.HttpStatus+': '+$http.Body)
        }
        try{$response=$http.Body|ConvertFrom-Json -ErrorAction Stop}
        catch{
            [void](Add-Qwen36ConversationEvent -ConversationId $ConversationId -EventType 'RequestTerminalFailure' -Data ([ordered]@{RequestId=$requestId;UserText=$UserText;HttpStatus=$http.HttpStatus;ResponseSha256=$http.Sha256;Reason='Runtime returned malformed JSON; no retry was made.'}) -BasePath $BasePath)
            $conversationTerminalWritten=$true
            Complete-Qwen36InteractiveLease -Lease $lease -Outcome TerminalFailure -ResponseSha256 $http.Sha256 -HttpStatus $http.HttpStatus -Reason 'Malformed terminal JSON.'
            $leaseFinalized=$true
            Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'Active' -Reason 'The last request returned malformed terminal JSON. It was not retried.' -RequestId $requestId -BasePath $BasePath
            throw 'RustingStrata returned malformed JSON. No automatic retry was made.'
        }
        $choices=@(Get-Qwen36InteractiveProperty -Object $response -Name 'choices' -Default @())
        if($choices.Count -lt 1){
            [void](Add-Qwen36ConversationEvent -ConversationId $ConversationId -EventType 'RequestTerminalFailure' -Data ([ordered]@{RequestId=$requestId;UserText=$UserText;HttpStatus=$http.HttpStatus;ResponseSha256=$http.Sha256;Reason='Runtime returned no completion choice.'}) -BasePath $BasePath)
            $conversationTerminalWritten=$true
            Complete-Qwen36InteractiveLease -Lease $lease -Outcome TerminalFailure -ResponseSha256 $http.Sha256 -HttpStatus $http.HttpStatus -Reason 'No completion choice.'
            $leaseFinalized=$true
            Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'Active' -Reason 'The runtime returned no completion choice. It was not retried.' -RequestId $requestId -BasePath $BasePath
            throw 'RustingStrata returned no completion choice. No automatic retry was made.'
        }
        $choice=$choices[0];$message=Get-Qwen36InteractiveProperty -Object $choice -Name 'message' -Default $null
        $assistantText=[string](Get-Qwen36InteractiveProperty -Object $message -Name 'content' -Default '')
        if([string]::IsNullOrWhiteSpace($assistantText)){
            [void](Add-Qwen36ConversationEvent -ConversationId $ConversationId -EventType 'RequestTerminalFailure' -Data ([ordered]@{RequestId=$requestId;UserText=$UserText;HttpStatus=$http.HttpStatus;ResponseSha256=$http.Sha256;Reason='Runtime returned an empty visible assistant message.';ReasoningText=[string](Get-Qwen36InteractiveProperty -Object $message -Name 'reasoning_content' -Default '')}) -BasePath $BasePath)
            $conversationTerminalWritten=$true
            Complete-Qwen36InteractiveLease -Lease $lease -Outcome TerminalFailure -ResponseSha256 $http.Sha256 -HttpStatus $http.HttpStatus -Reason 'Empty visible assistant message.'
            $leaseFinalized=$true
            Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'Active' -Reason 'The runtime returned an empty visible assistant message. It was not retried.' -RequestId $requestId -BasePath $BasePath
            throw 'RustingStrata returned an empty visible assistant message. No automatic retry was made.'
        }
        $usage=Get-Qwen36InteractiveProperty -Object $response -Name 'usage' -Default $null
        $actualPrompt=Get-Qwen36InteractiveProperty -Object $usage -Name 'prompt_tokens' -Default $null
        if($null -eq $actualPrompt -or [int]$actualPrompt -ne $inputTokens){
            [void](Add-Qwen36ConversationEvent -ConversationId $ConversationId -EventType 'RequestResponseReceived' -Data ([ordered]@{RequestId=$requestId;UserText=$UserText;AssistantText=$assistantText;ReasoningText=[string](Get-Qwen36InteractiveProperty -Object $message -Name 'reasoning_content' -Default '');HttpStatus=$http.HttpStatus;ResponseSha256=$http.Sha256;FinishReason=[string](Get-Qwen36InteractiveProperty -Object $choice -Name 'finish_reason' -Default '');PreflightInputTokens=$inputTokens;ActualPromptTokens=[int]$actualPrompt;PromptCountParityPassed=$false;ContextTokens=4096;RequestSha256=$requestHash;DispatchId=$dispatchId}) -BasePath $BasePath)
            $conversationTerminalWritten=$true
            Complete-Qwen36InteractiveLease -Lease $lease -Outcome Completed -ResponseSha256 $http.Sha256 -HttpStatus $http.HttpStatus -Reason 'Terminal response received; prompt usage count differed from preflight.'
            $leaseFinalized=$true
            Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'ParityMismatch' -Reason $(if($null -eq $actualPrompt){'Runtime response omitted usage.prompt_tokens; count-token parity is unverified.'}else{'Runtime usage.prompt_tokens='+[int]$actualPrompt+' differs from preflight input_tokens='+$inputTokens+'.'}) -RequestId $requestId -BasePath $BasePath
            throw 'Response saved, but runtime prompt-token count differs from preflight. Conversation paused for explicit parity acknowledgement.'
        }
        [void](Add-Qwen36ConversationEvent -ConversationId $ConversationId -EventType 'RequestResponseReceived' -Data ([ordered]@{RequestId=$requestId;UserText=$UserText;AssistantText=$assistantText;ReasoningText=[string](Get-Qwen36InteractiveProperty -Object $message -Name 'reasoning_content' -Default '');HttpStatus=$http.HttpStatus;ResponseSha256=$http.Sha256;FinishReason=[string](Get-Qwen36InteractiveProperty -Object $choice -Name 'finish_reason' -Default '');PreflightInputTokens=$inputTokens;ActualPromptTokens=$actualPrompt;PromptCountParityPassed=($null -ne $actualPrompt -and [int]$actualPrompt -eq $inputTokens);ContextTokens=4096;RequestSha256=$requestHash;DispatchId=$dispatchId}) -BasePath $BasePath)
        $conversationTerminalWritten=$true
        Complete-Qwen36InteractiveLease -Lease $lease -Outcome Completed -ResponseSha256 $http.Sha256 -HttpStatus $http.HttpStatus
        $leaseFinalized=$true
        Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'Active' -Reason '' -RequestId $requestId -BasePath $BasePath
        return [pscustomobject]@{RequestId=$requestId;Text=$assistantText;FinishReason=[string](Get-Qwen36InteractiveProperty -Object $choice -Name 'finish_reason' -Default '');InputTokens=$inputTokens;Budget=$budget;ResponseSha256=$http.Sha256}
    }catch{
        $failure=$_.Exception.Message
        if(-not $leaseFinalized){
            if(-not $dispatchEntered -and [string]$lease.Status -in @('DispatchStarted','RequestBytesCommitted')){$dispatchEntered=$true}
            if($dispatchEntered){
                if(-not $conversationTerminalWritten){
                    try{[void](Add-Qwen36ConversationEvent -ConversationId $ConversationId -EventType 'RequestOutcomeUnknown' -Data ([ordered]@{RequestId=$requestId;UserText=$UserText;Reason=$failure;DispatchId=[string]$lease.DispatchId;NoAutomaticRetry=$true}) -BasePath $BasePath)}catch{}
                    try{Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'OutcomeUnknown' -Reason 'A dispatch was entered without durable terminal response evidence. No automatic retry is allowed.' -RequestId $requestId -BasePath $BasePath}catch{}
                }
                try{Complete-Qwen36InteractiveLease -Lease $lease -Outcome OutcomeUnknown -Reason $failure}catch{}
            }else{
                try{Complete-Qwen36InteractiveLease -Lease $lease -Outcome RejectedBeforeDispatch -Reason $failure}catch{}
                try{[void](Add-Qwen36ConversationEvent -ConversationId $ConversationId -EventType 'RequestRejectedBeforeDispatch' -Data ([ordered]@{RequestId=$requestId;UserText=$UserText;Reason=$failure;NoDispatchEntered=$true}) -BasePath $BasePath)}catch{}
                try{Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'Active' -Reason 'Request was rejected before dispatch; it was not replayed.' -RequestId $requestId -BasePath $BasePath}catch{}
            }
        }
        throw
    }
}

function Resolve-Qwen36ConversationUnknownOutcome {
    param([Parameter(Mandatory=$true)][string]$ConversationId,[Parameter(Mandatory=$true)][string]$Confirmation,[string]$BasePath='')
    $required='I ACKNOWLEDGE THE PRIOR REQUEST OUTCOME IS UNKNOWN AND WILL NOT RETRY IT'
    if($Confirmation -cne $required){throw 'Exact unknown-outcome acknowledgement text did not match; the conversation remains blocked.'}
    $conversation=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
    $active=Get-Qwen36LeaseActive -BasePath $BasePath
    $requestId=[string]$conversation.Metadata.LastRequestId
    if([string]$conversation.Metadata.Status -eq 'Active'){
        $already=@($conversation.Events|Where-Object {$_.EventType -eq 'RequestOutcomeUnknownAcknowledged' -and [string]$_.Data.RequestId -ceq $requestId})
        if($already.Count -gt 0){return}
    }
    if([string]$conversation.Metadata.Status -cne 'OutcomeUnknown' -and [string]$active.Status -ne 'Free'){
        throw 'This conversation is not awaiting acknowledgement of an unknown outcome.'
    }
    if([string]$active.RequestId -cne $requestId -or [string]$active.ConversationId -cne $ConversationId){
        throw 'The global unresolved lease does not match this conversation request.'
    }
    $prepared=@($conversation.Events|Where-Object {$_.EventType -eq 'RequestOutcomeUnknownAcknowledgementPrepared' -and [string]$_.Data.RequestId -ceq $requestId})
    if($prepared.Count -eq 0){
        [void](Add-Qwen36ConversationEvent -ConversationId $ConversationId -EventType 'RequestOutcomeUnknownAcknowledgementPrepared' -Data ([ordered]@{RequestId=$requestId;PreparedAtUtc=[DateTime]::UtcNow.ToString('o');NoRetry=$true;Acknowledgement='User explicitly acknowledged that the request outcome is unknown and it must not be replayed.'}) -BasePath $BasePath)
    }
    [void](Recover-Qwen36ConversationUnknownAcknowledgement -ConversationId $ConversationId -BasePath $BasePath)
}

function Start-Qwen36ConversationConsole {
    param([Parameter(Mandatory=$true)][string]$StatePath,[string]$BasePath='')
    $runtime=Assert-Qwen36InteractiveRuntime -StatePath $StatePath
    $root=Get-Qwen36BaselineDataRoot -BasePath $BasePath
    Write-Host ''
    Write-Host 'EXPERIMENTAL QWEN3.6 CHAT' -ForegroundColor Cyan
    Write-Host 'This client serializes only participating LocalAI interactive clients. Other programs can still call RustingStrata directly.' -ForegroundColor Yellow
    Write-Host ('Runtime: RustingStrata 1.8.9 | Context: 4096 | API slots: 1 | Model: '+$runtime.ApiModelId)
    Write-Host 'No runtime start, model load, or automatic retry will be performed by this chat entry.'
    while($true){
        Write-Host ''
        Write-Host ' 1. New conversation'
        Write-Host ' 2. Open saved conversation'
        Write-Host ' 3. Acknowledge unknown outcome without retry'
        Write-Host ' 4. Acknowledge token-count parity mismatch'
        Write-Host ' 0. Return'
        $choice=Read-Host 'Select'
        switch($choice){
            '1' {
                $conversation=New-Qwen36Conversation -BasePath $root
                Write-Host ('Created conversation '+$conversation.Metadata.ConversationId) -ForegroundColor Green
                Invoke-Qwen36ConversationConsole -ConversationId $conversation.Metadata.ConversationId -StatePath $StatePath -ApiBaseUri $runtime.ApiBaseUri -ApiModelId $runtime.ApiModelId -BasePath $root
            }
            '2' {
                $items=@(Get-Qwen36ConversationList -BasePath $root)
                if($items.Count -eq 0){Write-Host 'No saved conversations.' -ForegroundColor Yellow;continue}
                foreach($item in $items){Write-Host ('{0}  {1}  {2}' -f $item.ConversationId,$item.Status,$item.UpdatedAtUtc)}
                $id=Read-Host 'Conversation ID'
                try{Invoke-Qwen36ConversationConsole -ConversationId $id -StatePath $StatePath -ApiBaseUri $runtime.ApiBaseUri -ApiModelId $runtime.ApiModelId -BasePath $root}catch{Write-Host $_.Exception.Message -ForegroundColor Red;[void](Read-Host 'Press Enter')}
            }
            '3' {
                $id=Read-Host 'Conversation ID'
                $phrase=Read-Host 'Type exactly: I ACKNOWLEDGE THE PRIOR REQUEST OUTCOME IS UNKNOWN AND WILL NOT RETRY IT'
                try{Resolve-Qwen36ConversationUnknownOutcome -ConversationId $id -Confirmation $phrase -BasePath $root;Write-Host 'Unknown outcome acknowledged; the request was not replayed.' -ForegroundColor Yellow}catch{Write-Host $_.Exception.Message -ForegroundColor Red}
                [void](Read-Host 'Press Enter')
            }
            '4' {
                $id=Read-Host 'Conversation ID'
                $phrase=Read-Host 'Type exactly: I ACCEPT THAT TOKEN-COUNT PARITY WAS NOT VERIFIED FOR THIS CONVERSATION'
                try{Confirm-Qwen36ConversationParityMismatch -ConversationId $id -Confirmation $phrase -BasePath $root;Write-Host 'Parity mismatch acknowledged; the original response remains recorded.' -ForegroundColor Yellow}catch{Write-Host $_.Exception.Message -ForegroundColor Red}
                [void](Read-Host 'Press Enter')
            }
            '0' {return}
            default {Write-Host 'Invalid selection.' -ForegroundColor Yellow}
        }
    }
}

function Invoke-Qwen36ConversationConsole {
    param([Parameter(Mandatory=$true)][string]$ConversationId,[Parameter(Mandatory=$true)][string]$StatePath,[Parameter(Mandatory=$true)][string]$ApiBaseUri,[Parameter(Mandatory=$true)][string]$ApiModelId,[string]$BasePath='')
    $conversation=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
    Write-Host ''
    Write-Host ('Conversation '+$ConversationId+' | Status '+$conversation.Metadata.Status) -ForegroundColor Cyan
    foreach($event in $conversation.Events){
        if([string]$event.EventType -eq 'RequestResponseReceived'){
            Write-Host ('YOU: '+[string]$event.Data.UserText)
            Write-Host ('QWEN: '+[string]$event.Data.AssistantText) -ForegroundColor Green
        }
    }
    while($true){
        $inputText=Read-Host 'You ( /back to return )'
        if($inputText -ceq '/back'){return}
        if([string]::IsNullOrWhiteSpace($inputText)){continue}
        try{
            $result=Send-Qwen36ConversationTurn -ConversationId $ConversationId -UserText $inputText -StatePath $StatePath -ApiBaseUri $ApiBaseUri -ApiModelId $ApiModelId -BasePath $BasePath
            Write-Host ''
            Write-Host $result.Text -ForegroundColor Green
            Write-Host ('[tokens '+$result.InputTokens+' + 768 output + 384 template reserve + 192 safety; context 4096]') -ForegroundColor DarkGray
        }catch{
            Write-Host ('Chat request stopped: '+$_.Exception.Message) -ForegroundColor Red
            if([string]((Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath).Metadata.Status) -in @('OutcomeUnknown','ParityMismatch')){
                Write-Host 'This conversation is paused. Use the corresponding explicit acknowledgement from the chat menu before continuing.' -ForegroundColor Yellow
                return
            }
        }
    }
}
