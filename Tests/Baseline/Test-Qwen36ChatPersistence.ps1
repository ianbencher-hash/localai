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
    $semanticProfile=Get-Qwen36InteractiveSemanticProfile
    Assert-True ($semanticProfile.PresetId -eq 'QWEN36-THINK-BASE' -and [double]$semanticProfile.Temperature -eq 1 -and [double]$semanticProfile.TopP -eq 0.95 -and [int]$semanticProfile.TopK -eq 20 -and [double]$semanticProfile.MinP -eq 0 -and [double]$semanticProfile.PresencePenalty -eq 1.5 -and [double]$semanticProfile.RepetitionPenalty -eq 1) 'Qwen semantic request parameters are sourced from the existing QWEN36-THINK-BASE registry profile.'
Assert-True ($script:Qwen36InteractiveMaxTokens -eq 32768) 'Production Qwen3.6 RPG completion ceiling defaults to 32K.'
# Keep legacy synthetic lifecycle fixtures small; separate assertions cover the production 32K default.
$script:Qwen36InteractiveMaxTokens=768
$script:Qwen36InteractiveMinimumVisibleTokens=128
if([string]::IsNullOrWhiteSpace($WorkerScript)){$WorkerScript=Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'Qwen36LeaseWorker.ps1'}
if(-not(Test-Path -LiteralPath $WorkerScript -PathType Leaf)){throw ('Lease worker script missing: '+$WorkerScript)}
$root=Join-Path $env:TEMP ('LocalAI-Baseline-Qwen36-'+[Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $root -Force|Out-Null

    # Prove production request construction consumes live registry values, not copied constants.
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
    $registryDrivenRequest=New-Qwen36CompletionRequest -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -SystemPrompt 'Registry flow test.' -History @() -UserText 'Test settings.' -MaxTokens 512 -ThinkingBudgetTokens 128 -RegistryPath $modifiedRegistryPath
    Assert-True ([double]$registryDrivenRequest.Body.temperature -eq 0.73 -and [double]$registryDrivenRequest.Body.top_p -eq 0.87 -and [int]$registryDrivenRequest.Body.top_k -eq 37 -and [double]$registryDrivenRequest.Body.min_p -eq 0.03 -and [double]$registryDrivenRequest.Body.presence_penalty -eq 0.4 -and [double]$registryDrivenRequest.Body.repeat_penalty -eq 1.07) 'Modified registry sampler values flow into the actual production completion request body.'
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
        return [pscustomobject]@{HttpStatus=200;Body=$body;Sha256=(Get-Qwen36Sha256Text -Text $body);Headers=@{}}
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
        return [pscustomobject]@{HttpStatus=200;Body=$body;Sha256=(Get-Qwen36Sha256Text -Text $body);Headers=@{}}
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

    # Simulate process death after the global lease is cleared but before conversation finalization.
    $unknownRequestId=[string]$unknownMetadata.Metadata.LastRequestId
    [void](Add-Qwen36ConversationEvent -ConversationId $unknownSendConversation.Metadata.ConversationId -EventType 'RequestOutcomeUnknownAcknowledgementPrepared' -Data ([ordered]@{RequestId=$unknownRequestId;PreparedAtUtc=[DateTime]::UtcNow.ToString('o');NoRetry=$true;Acknowledgement='Synthetic test operator acknowledged unknown outcome; do not replay.'}) -BasePath $root)
    Resolve-Qwen36UnknownLease -Confirmation 'I ACKNOWLEDGE THE PRIOR REQUEST OUTCOME IS UNKNOWN AND WILL NOT RETRY IT' -BasePath $root -ExpectedRequestId $unknownRequestId -ExpectedConversationId $unknownSendConversation.Metadata.ConversationId
    $afterSimulatedCrash=Get-Qwen36Conversation -ConversationId $unknownSendConversation.Metadata.ConversationId -BasePath $root
    Assert-True ($afterSimulatedCrash.Metadata.Status -eq 'OutcomeUnknown' -and (Get-Qwen36LeaseActive -BasePath $root).Status -eq 'Free') 'Crash fixture is in the exact intermediate state: global lease cleared, conversation not finalized.'
    $ackRecovery=Recover-Qwen36ConversationUnknownAcknowledgement -ConversationId $unknownSendConversation.Metadata.ConversationId -BasePath $root
    $afterAckRecovery=Get-Qwen36Conversation -ConversationId $unknownSendConversation.Metadata.ConversationId -BasePath $root
    $ackEvents=@($afterAckRecovery.Events|Where-Object {$_.EventType -eq 'RequestOutcomeUnknownAcknowledged' -and [string]$_.Data.RequestId -eq $unknownRequestId})
    $globalAckEvents=@((Read-Qwen36EventLog -Path (Get-Qwen36LeasePaths -BasePath $root).EventsPath)|Where-Object {$_.EventType -eq 'UnknownOutcomeAcknowledgedWithoutRetry' -and [string]$_.Data.RequestId -eq $unknownRequestId})
    Assert-True ($ackRecovery.Status -eq 'Acknowledged' -and $afterAckRecovery.Metadata.Status -eq 'Active' -and $ackEvents.Count -eq 1) 'Recovery completes conversation acknowledgement after the simulated crash.'
    Assert-True ($globalAckEvents.Count -eq 1) 'Unknown-outcome acknowledgement is idempotent and has one global durable acknowledgement.'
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
