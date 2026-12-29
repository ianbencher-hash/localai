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
if([string]::IsNullOrWhiteSpace($WorkerScript)){$WorkerScript=Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'Qwen36LeaseWorker.ps1'}
if(-not(Test-Path -LiteralPath $WorkerScript -PathType Leaf)){throw ('Lease worker script missing: '+$WorkerScript)}
$root=Join-Path $env:TEMP ('LocalAI-Baseline-Qwen36-'+[Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $root -Force|Out-Null
$powerShellExe=Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
function Invoke-LeaseWorker {
    param([string]$ConversationId,[string]$RequestId,[string]$Mode)
    $resultPath=Join-Path $root ($RequestId+'.worker.json')
    $argumentList=@('-NoProfile','-ExecutionPolicy','Bypass','-File',$WorkerScript,'-BasePath',$root,'-ConversationId',$ConversationId,'-RequestId',$RequestId,'-Mode',$Mode,'-ResultPath',$resultPath)
    $process=Start-Process -FilePath $powerShellExe -ArgumentList $argumentList -PassThru -Wait -WindowStyle Hidden
    if($process.ExitCode -ne 0){throw ('Lease worker exited with '+$process.ExitCode+' ('+$Mode+').')}
    if(-not(Test-Path -LiteralPath $resultPath -PathType Leaf)){throw ('Lease worker produced no result ('+$Mode+').')}
    return (Get-Content -LiteralPath $resultPath -Raw -Encoding UTF8|ConvertFrom-Json)
}
try{
    # Conversation create/reopen and two complete turns persist in ordered history.
    $conversation=New-Qwen36Conversation -BasePath $root -SystemPrompt 'Synthetic test system instruction.'
    $id=[string]$conversation.Metadata.ConversationId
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
    $completion.Body.messages[2].content='Tampered assistant message.'
    $mismatch=Test-Qwen36InteractiveMessageParity -CountRequest $count -CompletionRequest $completion
    Assert-True (-not $mismatch.Passed -and @($mismatch.Errors|Where-Object {$_ -like 'ContentMismatchAtMessage*'}).Count -gt 0) 'Changed content in an earlier turn fails parity.'

    # Exact fixed-context boundary; no truncation or context growth.
    $exact=Get-Qwen36InteractiveContextBudget -InputTokens 2752
    $over=Get-Qwen36InteractiveContextBudget -InputTokens 2753
    Assert-True ($exact.Fits -and $exact.RequiredTokens -eq 4096 -and $exact.RemainingTokens -eq 0) 'Exact 4096-token budget boundary is accepted.'
    Assert-True (-not $over.Fits -and $over.RequiredTokens -eq 4097 -and $over.ContextTokens -eq 4096) 'One token over the fixed context is rejected.'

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
    $beforeWorker=Invoke-LeaseWorker -ConversationId $before.Metadata.ConversationId -RequestId 'abandon-before' -Mode 'AbandonBeforeDispatch'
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
    Assert-True (@($eventsBefore|Where-Object {$_.EventType -eq 'LeaseRejectedBeforeDispatch' -and $_.Data.RequestId -eq 'abandon-before'}).Count -eq 1) 'Pre-dispatch crash is recorded as rejected and never replayed.'
    Complete-Qwen36InteractiveLease -Lease $afterBefore.Lease -Outcome RejectedBeforeDispatch -Reason 'Synthetic pre-dispatch recovery cleanup.'

    # Process exit after dispatch is unresolved and blocks the next participating client.
    $unknown=New-Qwen36Conversation -BasePath $root
    $unknownWorker=Invoke-LeaseWorker -ConversationId $unknown.Metadata.ConversationId -RequestId 'abandon-after' -Mode 'AbandonAfterDispatch'
    Assert-True ($unknownWorker.Status -eq 'Admitted') 'Crash worker acquired lease before dispatch.'
    $blocked=Enter-Qwen36InteractiveLease -ConversationId $unknown.Metadata.ConversationId -RequestId 'must-not-enter' -PayloadSha256 ('c'*64) -BasePath $root
    Assert-True ($blocked.Status -eq 'BlockedUnresolved') 'Abandoned post-dispatch lease becomes OutcomeUnknown and blocks generation.'
    $active=Get-Qwen36LeaseActive -BasePath $root
    Assert-True ($active.Status -eq 'OutcomeUnknown' -and $active.RequestId -eq 'abandon-after') 'Unresolved request identity remains durable.'
    Resolve-Qwen36UnknownLease -Confirmation 'I ACKNOWLEDGE THE PRIOR REQUEST OUTCOME IS UNKNOWN AND WILL NOT RETRY IT' -BasePath $root
    $resolved=Enter-Qwen36InteractiveLease -ConversationId $unknown.Metadata.ConversationId -RequestId 'new-after-ack' -PayloadSha256 ('d'*64) -BasePath $root
    Assert-True ($resolved.Status -eq 'Admitted') 'Explicit no-retry acknowledgement reopens the generation lane.'
    Complete-Qwen36InteractiveLease -Lease $resolved.Lease -Outcome RejectedBeforeDispatch -Reason 'Synthetic unknown-outcome recovery cleanup.'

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
