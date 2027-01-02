Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'

function Get-Qwen36RpgContextPacket {
    param([Parameter(Mandatory=$true)]$Campaign,[Parameter(Mandatory=$true)]$CurrentTurnEvent)
    $projection=$Campaign.Projection
    $state=[ordered]@{}
    foreach($key in $projection.Keys){if($key -cne 'RecentTurns'){$state[$key]=$projection[$key]}}
    $events=@($Campaign.Events)
    $window=24
    $tail=@()
    if($events.Count -le $window){$tail=@($events)}else{$tail=@($events[($events.Count-$window)..($events.Count-1)])}
    $tailIds=@($tail|ForEach-Object{[string]$_.EventId})
    $referencedIds=@(Get-LocalAIRpgReferencedSourceEventIds -Projection $projection)
    $wanted=@{}
    foreach($id in $tailIds){$wanted[[string]$id]=$true}
    foreach($id in $referencedIds){$wanted[[string]$id]=$true}
    $included=@($events|Where-Object{$wanted.ContainsKey([string]$_.EventId)})
    $includedIds=@($included|ForEach-Object{[string]$_.EventId})
    foreach($id in $referencedIds){
        if($includedIds -notcontains [string]$id){throw ('Canonical RPG projection refers to a missing source event: '+[string]$id)}
    }
    if($includedIds -notcontains [string]$CurrentTurnEvent.EventId){throw 'Current player turn is missing from the bounded context packet source catalogue.'}
    $sourceCatalog=New-Object System.Collections.ArrayList
    foreach($event in $included){
        $sourceText=Get-Qwen36RpgSourceText -Event $event
        [void]$sourceCatalog.Add([ordered]@{EventId=[string]$event.EventId;EventType=[string]$event.EventType;AtUtc=[string]$event.AtUtc;SourceText=$sourceText})
    }
    $excluded=@($events|Where-Object{$includedIds -notcontains [string]$_.EventId}|ForEach-Object{[string]$_.EventId})
    $recent=@()
    foreach($turn in @($projection.RecentTurns)){
        $recent+=@([ordered]@{role='user';content=[string]$turn.PlayerText})
        $recent+=@([ordered]@{role='assistant';content=[string]$turn.AssistantJson})
    }
    $stateJson=ConvertTo-Qwen36CompactJson -Value $state
    $catalogJson=ConvertTo-Qwen36CompactJson -Value @($sourceCatalog.ToArray())
    $allowedJson=ConvertTo-Qwen36CompactJson -Value $includedIds
    $systemPrompt=@"
You are one generation adapter for a persistent Star Wars RPG campaign. You use the shared campaign projection, source catalogue and TurnRequest/TurnResult contract. You control NPCs and the world, never the player character Dalen.

PLAYER AGENCY IS ABSOLUTE:
- The user alone authors Dalen's speech, actions, movement, decisions, intentions and inner thoughts.
- Never write that Dalen says, does, decides, moves, thinks, feels, agrees, attacks, accepts, pays or otherwise acts unless the user explicitly stated that action in the current or established campaign source.
- You may describe NPCs and the world reacting to the player's declared action. Do not complete an unstated action for Dalen.
- If an outcome depends on an unstated choice, stop at the decision point and ask the user.

CANONICAL STATE:
- The JSON below is the authoritative state projection rebuilt from the append-only campaign ledger.
- A field marked Unknown is unknown. Never invent a credit balance, inventory, current location, in-world time, chronology, character position or relationship value.
- Chronology records preserve exact time text and whether time is known, approximate, unknown or disputed; do not infer absolute dates from event sequence.
- Character/world position is per-character and source-bound. A character's position is not proof that another character is present.
- The Ord Mantell meal is a historical event, not proof that the campaign's current location is Ord Mantell.
- NPC knowledge is per-character. A fact known by Dalen or one NPC is not automatically known by another.
- Preserve established facts, source attribution, chronology uncertainty, units, negations and disputed/unknown status.

STATE PROPOSALS:
- State changes are suggestions only. The deterministic controller validates them and the user explicitly confirms every proposal before it changes canonical state.
- Every proposal must cite one or more allowed source event IDs and an exact evidence quote that occurs in the cited source.
- Do not propose facts that have no source evidence. Do not assume NPC knowledge without a source.
- Credit amounts must be positive values with explicit Debit/Credit type, payer, payee and reason. An unknown current balance stays unknown after a transaction.
- When the current PlayerTurnPrepared source text explicitly says “I hand the vendor 5 credits for the docking pass.”, propose exactly one RecordCreditTransaction with Type=Debit, Amount=5, Payer=Dalen, Payee=vendor and Reason=docking pass. Cite that exact PlayerTurnPrepared EventId and use the exact player text as EvidenceQuote. Do not set or infer an absolute balance.
- Do not propose that transaction for a different or merely implied action.
- Available source event IDs: $allowedJson

OUTPUT CONTRACT:
Return only one valid JSON object, no Markdown fences and no text outside the JSON:
{
  "narration": "The scene text shown to the player.",
  "state_proposals": [
    {
      "operation": "SetCurrentLocation | SetCurrentInWorldTime | RecordChronologyEvent | SetCharacterPosition | SetCreditsBalance | RecordCreditTransaction | AddInventoryItem | RecordNpcKnowledge | SetRelationship | AddUnresolvedThread | ResolveUnresolvedThread | RecordFact",
      "data": {},
      "source_event_ids": ["an exact allowed event ID"],
      "evidence_quote": "an exact substring from the cited source event"
    }
  ]
}
- Use an empty state_proposals array when no canonical state change is justified.
- Do not use Dalen's agency as a proposal. The user controls Dalen.
- Narration should be immersive, but facts and NPC knowledge must remain source-bounded.
- If required information is missing, ask a question in narration and leave the relevant state Unknown.

AUTHORITATIVE CAMPAIGN STATE JSON:
$stateJson

SOURCE EVENT CATALOGUE (source text shown for citation; IDs must be copied exactly):
$catalogJson
"@
    $packet=[ordered]@{
        PacketVersion=1
        CampaignId=[string]$Campaign.Metadata.CampaignId
        TurnEventId=[string]$CurrentTurnEvent.EventId
        IncludedSourceEventIds=$includedIds
        ReferencedStateSourceEventIds=$referencedIds
        RecentSourceWindowEventIds=$tailIds
        ExcludedSourceEventIds=$excluded
        ExcludedReason='Unreferenced older raw events remain excluded; all source events referenced by canonical state plus the recent 24-event window are included.'
        RecentHistoryCount=$recent.Count
        SystemPrompt=$systemPrompt
        History=@($recent)
    }
    $packetHash=Get-Qwen36Sha256Text -Text (ConvertTo-Qwen36CompactJson -Value $packet)
    return [pscustomobject]@{
        PacketVersion=1
        PacketSha256=$packetHash
        IncludedSourceEventIds=$includedIds
        ReferencedStateSourceEventIds=$referencedIds
        RecentSourceWindowEventIds=$tailIds
        ExcludedSourceEventIds=$excluded
        ExcludedReason=[string]$packet.ExcludedReason
        SystemPrompt=$systemPrompt
        History=@($recent)
    }
}

function Test-Qwen36RpgDalenAgency {
    param([Parameter(Mandatory=$true)][string]$Narration)
    return Test-LocalAIRpgPlayerAgency -Narration $Narration
}

function Invoke-Qwen36RpgTurn {
    param(
        [Parameter(Mandatory=$true)][string]$CampaignId,
        [Parameter(Mandatory=$true)][string]$PlayerText,
        [Parameter(Mandatory=$true)][string]$StatePath,
        [Parameter(Mandatory=$true)][string]$ApiBaseUri,
        [Parameter(Mandatory=$true)][string]$ApiModelId,
        [string]$BasePath='',
        [scriptblock]$RuntimeValidator=$null,
        [scriptblock]$CountTokenProvider=$null,
        [scriptblock]$CompletionTransport=$null,
        [scriptblock]$ProgressCallback=$null
    )
    if([string]::IsNullOrWhiteSpace($PlayerText)){throw 'Player turn cannot be empty.'}
    $campaign=Get-Qwen36RpgCampaign -CampaignId $CampaignId -BasePath $BasePath
    if([string]$campaign.Projection.Status -cne 'Active'){throw ('Campaign is not Active; current status is '+[string]$campaign.Projection.Status+'.')}
    $turnId=[Guid]::NewGuid().ToString('N')
    $turnNumber=[int]$campaign.Projection.TurnNumber+1
    $playerEvent=Write-Qwen36RpgCampaignEvent -CampaignId $CampaignId -EventType 'PlayerTurnPrepared' -Data ([ordered]@{TurnId=$turnId;TurnNumber=$turnNumber;PlayerText=$PlayerText;Actor='UserControlledDalen'}) -OperationId ('player-turn-prepared-'+$turnId) -BasePath $BasePath
    $campaign=Get-Qwen36RpgCampaign -CampaignId $CampaignId -BasePath $BasePath
    $packet=Get-Qwen36RpgContextPacket -Campaign $campaign -CurrentTurnEvent $playerEvent
    $sourceReasons=New-Object System.Collections.ArrayList
    foreach($sourceId in @($packet.IncludedSourceEventIds)){
        $isCanonical=($packet.ReferencedStateSourceEventIds -contains [string]$sourceId)
        $isRecent=($packet.RecentSourceWindowEventIds -contains [string]$sourceId)
        $reason=if($isCanonical -and $isRecent){'CanonicalStateReferenceAndRecentSourceWindow'}elseif($isCanonical){'CanonicalStateReference'}else{'RecentSourceWindow'}
        [void]$sourceReasons.Add([ordered]@{EventId=[string]$sourceId;Reason=$reason})
    }
    [void](Write-Qwen36RpgCampaignEvent -CampaignId $CampaignId -EventType 'RpgContextPacketPrepared' -Data ([ordered]@{
        TurnId=$turnId
        PacketVersion=$packet.PacketVersion
        PacketSha256=$packet.PacketSha256
        IncludedSourceEventIds=@($packet.IncludedSourceEventIds)
        ReferencedStateSourceEventIds=@($packet.ReferencedStateSourceEventIds)
        RecentSourceWindowEventIds=@($packet.RecentSourceWindowEventIds)
        IncludedSourceEventReasons=@($sourceReasons.ToArray())
        ExcludedSourceEventIds=@($packet.ExcludedSourceEventIds)
        ExcludedReason=$packet.ExcludedReason
        SelectionPolicy='Recent24EventsPlusAllCanonicalProjectionSourceReferences'
        RecentHistoryCount=@($packet.History).Count
    }) -OperationId ('rpg-context-packet-'+$turnId) -BasePath $BasePath)
    $campaign=Get-Qwen36RpgCampaign -CampaignId $CampaignId -BasePath $BasePath
    $turnRequest=New-LocalAIRpgTurnRequest -Campaign $campaign -CurrentTurnEvent $playerEvent -ContextPacket $packet -ActorId 'Dalen'
    $requestId=[Guid]::NewGuid().ToString('N')
    [void](Write-Qwen36RpgCampaignEvent -CampaignId $CampaignId -EventType 'CampaignTurnRequestLinked' -Data ([ordered]@{
        RequestId=$requestId
        ConversationId=[string]$campaign.Metadata.ConversationId
        TurnId=$turnId
        PlayerTurnEventId=[string]$playerEvent.EventId
        ContextPacketSha256=[string]$packet.PacketSha256
    }) -OperationId ('campaign-turn-request-link-'+$requestId) -BasePath $BasePath)
    try{
        $sendArgs=@{
            ConversationId=[string]$campaign.Metadata.ConversationId
            UserText=$PlayerText
            StatePath=$StatePath
            ApiBaseUri=$ApiBaseUri
            ApiModelId=$ApiModelId
            BasePath=$BasePath
            RequestIdOverride=$requestId
            UseContextOverride=$true
            SystemPromptOverride=[string]$packet.SystemPrompt
            HistoryOverride=@($packet.History)
            MinimumVisibleTokens=8192
        }
        if($null -ne $RuntimeValidator){$sendArgs.RuntimeValidator=$RuntimeValidator}
        if($null -ne $CountTokenProvider){$sendArgs.CountTokenProvider=$CountTokenProvider}
        if($null -ne $CompletionTransport){$sendArgs.CompletionTransport=$CompletionTransport}
        if($null -ne $ProgressCallback){$sendArgs.ProgressCallback=$ProgressCallback}
        $result=Send-Qwen36ConversationTurn @sendArgs
    }catch{
        $failure=$_.Exception.Message
        $conversation=Get-Qwen36Conversation -ConversationId ([string]$campaign.Metadata.ConversationId) -BasePath $BasePath
        $prepared=@($conversation.Events|Where-Object{
            $_.EventType -eq 'RequestPrepared' -and [string]$_.Data.RequestId -ceq $requestId
        })
        $unknownConversationEvents=@($conversation.Events|Where-Object{
            $_.EventType -eq 'RequestOutcomeUnknown' -and [string]$_.Data.RequestId -ceq $requestId
        })
        $requestRejected=@($conversation.Events|Where-Object{
            $_.EventType -eq 'RequestRejectedBeforeDispatch' -and [string]$_.Data.RequestId -ceq $requestId
        })
        $preflightFailed=@($conversation.Events|Where-Object{
            $_.EventType -eq 'RequestPreflightFailed' -and [string]$_.Data.RequestId -ceq $requestId
        })
        $knownTerminal=@($conversation.Events|Where-Object{
            $_.EventType -in @('RequestResponseReceived','RequestTerminalFailure') -and [string]$_.Data.RequestId -ceq $requestId
        })
        $leasePaths=Get-Qwen36LeasePaths -BasePath $BasePath
        $leaseRequestEvents=@()
        if(Test-Path -LiteralPath $leasePaths.EventsPath -PathType Leaf){
            $leaseRequestEvents=@(Read-Qwen36EventLog -Path $leasePaths.EventsPath|Where-Object{
                [string]$_.Data.RequestId -ceq $requestId
            })
        }
        $acquired=@($leaseRequestEvents|Where-Object{$_.EventType -eq 'InteractiveLeaseAcquired'})
        $dispatch=@($leaseRequestEvents|Where-Object{$_.EventType -eq 'InteractiveDispatchStarted'})
        $bytes=@($leaseRequestEvents|Where-Object{$_.EventType -eq 'InteractiveRequestBytesCommitted'})
        $isExactUnknown=(
            [string]$conversation.Metadata.Status -ceq 'OutcomeUnknown' -and
            [string]$conversation.Metadata.LastRequestId -ceq $requestId -and
            $prepared.Count -eq 1 -and $unknownConversationEvents.Count -eq 1 -and
            $knownTerminal.Count -eq 0 -and $requestRejected.Count -eq 0 -and $preflightFailed.Count -eq 0
        )
        if($isExactUnknown){
            $statusHistory=Get-Qwen36ConversationRequestStatusHistory -Conversation $conversation -RequestId $requestId
            $unknownStatus=@($statusHistory.Events|Where-Object{[string]$_.Data.Status -ceq 'OutcomeUnknown'})
            if($statusHistory.RequestPendingEvents.Count -ne 1 -or $unknownStatus.Count -ne 1 -or
               [int]$statusHistory.RequestPendingEvents[0].Sequence -ge [int]$unknownStatus[0].Sequence){
                throw ('RPG request '+$requestId+' has OutcomeUnknown metadata without the exact Pending -> OutcomeUnknown status history. Original failure: '+$failure)
            }
            if($dispatch.Count -ne 1 -or $bytes.Count -gt 1 -or $acquired.Count -ne 1){
                throw ('RPG request '+$requestId+' has an unknown conversation outcome without one exact acquisition/dispatch identity. Original failure: '+$failure)
            }
            $identity=Get-Qwen36UnknownOutcomeIdentityEvidence -RequestId $requestId -ConversationId ([string]$campaign.Metadata.ConversationId) -BasePath $BasePath
            $leaseIdentity=New-Qwen36RpgCampaignLeaseIdentityRecord -Lease $identity.Lease -RequestId $requestId -ConversationId ([string]$campaign.Metadata.ConversationId) -LeaseEvents $identity.LeaseEvents
            $linkedCampaign=Get-Qwen36RpgCampaign -CampaignId $CampaignId -BasePath $BasePath
            $requestLinks=@($linkedCampaign.Events|Where-Object{
                $_.EventType -eq 'CampaignTurnRequestLinked' -and [string]$_.Data.RequestId -ceq $requestId
            })
            if($requestLinks.Count -ne 1 -or
               [string]$requestLinks[0].Data.ConversationId -cne [string]$campaign.Metadata.ConversationId -or
               [string]$requestLinks[0].Data.TurnId -cne $turnId -or
               [string]$requestLinks[0].Data.PlayerTurnEventId -cne [string]$playerEvent.EventId -or
               [string]$requestLinks[0].Data.ContextPacketSha256 -cne [string]$packet.PacketSha256){
                throw ('RPG request '+$requestId+' no longer has one exact campaign turn link. Original failure: '+$failure)
            }
            $existingUnknown=@($linkedCampaign.Events|Where-Object{
                $_.EventType -eq 'CampaignTurnOutcomeUnknown' -and [string]$_.Data.RequestId -ceq $requestId
            })
            if($existingUnknown.Count -gt 1){throw 'Duplicate campaign unknown-outcome events exist for the exact RequestId.'}
            if($existingUnknown.Count -eq 1){
                $existingNoReplay=$existingUnknown[0].Data.PSObject.Properties['NoReplay']
                if([string]$existingUnknown[0].Data.TurnId -cne $turnId -or
                   [string]$existingUnknown[0].Data.PlayerTurnEventId -cne [string]$playerEvent.EventId -or
                   -not (Test-Qwen36RpgCampaignLeaseIdentityMatches -Actual $existingUnknown[0].Data.LeaseIdentity -Expected $leaseIdentity) -or
                   $null -eq $existingNoReplay -or $existingNoReplay.Value -isnot [bool] -or -not [bool]$existingNoReplay.Value){
                    throw 'Existing campaign unknown-outcome event conflicts with the exact request/turn/lease identity.'
                }
            }else{
                [void](Write-Qwen36RpgCampaignEvent -CampaignId $CampaignId -EventType 'CampaignTurnOutcomeUnknown' -Data ([ordered]@{
                    TurnId=$turnId
                    PlayerTurnEventId=[string]$playerEvent.EventId
                    RequestId=$requestId
                    ConversationId=[string]$campaign.Metadata.ConversationId
                    LeaseIdentity=$leaseIdentity
                    Reason=$failure
                    NoReplay=$true
                    SynchronousUnknownOutcome=$true
                }) -OperationId ('rpg-turn-unknown-'+$turnId) -BasePath $BasePath)
            }
        }else{
            $dispatchProven=($dispatch.Count -eq 1 -and $acquired.Count -eq 1)
            $preDispatchProven=(
                $dispatch.Count -eq 0 -and $bytes.Count -eq 0 -and
                (($requestRejected.Count -eq 1 -and $preflightFailed.Count -eq 0) -or
                 ($preflightFailed.Count -eq 1 -and $requestRejected.Count -eq 0) -or
                 ($prepared.Count -eq 0 -and $acquired.Count -eq 0 -and $knownTerminal.Count -eq 0))
            )
            $knownTerminalProven=($knownTerminal.Count -eq 1 -and $unknownConversationEvents.Count -eq 0)
            if(-not $preDispatchProven -and -not $knownTerminalProven){
                throw ('RPG request '+$requestId+' has no classifiable durable terminal or pre-dispatch evidence. The campaign request link is preserved and no campaign outcome was guessed. Original failure: '+$failure)
            }
            [void](Write-Qwen36RpgCampaignEvent -CampaignId $CampaignId -EventType 'CampaignTurnRejected' -Data ([ordered]@{
                TurnId=$turnId
                PlayerTurnEventId=[string]$playerEvent.EventId
                RequestId=$requestId
                ConversationId=[string]$campaign.Metadata.ConversationId
                Reason=$failure
                NoAutomaticRetry=$true
                GenerationDispatched=[bool]$dispatchProven
                DispatchEvidenceCount=$dispatch.Count
                PreDispatchRejected=([bool]$preDispatchProven)
                TerminalEventType=if($knownTerminalProven){[string]$knownTerminal[0].EventType}else{''}
            }) -OperationId ('rpg-turn-rejected-'+$turnId) -BasePath $BasePath)
        }
        throw
    }
    if($null -ne $ProgressCallback){& $ProgressCallback ([pscustomobject]@{Stage='Validating complete RPG response';ElapsedSeconds=0;GeneratedCharacters=0})}
    if([string]$result.FinishReason -cne 'stop'){
        [void](Write-Qwen36RpgCampaignEvent -CampaignId $CampaignId -EventType 'CampaignTurnRejected' -Data ([ordered]@{TurnId=$turnId;PlayerTurnEventId=[string]$playerEvent.EventId;RequestId=[string]$result.RequestId;FinishReason=[string]$result.FinishReason;Reason='Generation did not finish with stop; output is not accepted as a complete RPG turn.';NoAutomaticRetry=$true}) -OperationId ('rpg-turn-incomplete-'+$turnId) -BasePath $BasePath)
        throw ('RPG turn output is incomplete (finish_reason='+[string]$result.FinishReason+'). It was saved in the conversation but not accepted into the campaign ledger.')
    }
    try{$parsed=ConvertFrom-Json -InputObject ([string]$result.Text) -ErrorAction Stop}
    catch{
        [void](Write-Qwen36RpgCampaignEvent -CampaignId $CampaignId -EventType 'CampaignTurnRejected' -Data ([ordered]@{TurnId=$turnId;PlayerTurnEventId=[string]$playerEvent.EventId;RequestId=[string]$result.RequestId;Reason='Response did not satisfy strict JSON output contract.';ResponseSha256=[string]$result.ResponseSha256;NoAutomaticRetry=$true}) -OperationId ('rpg-turn-invalid-json-'+$turnId) -BasePath $BasePath)
        throw 'Qwen RPG response was not valid strict JSON. No narration or state proposal was applied; no automatic retry was made.'
    }
    $narration=[string](Get-Qwen36RpgField -Object $parsed -Name 'narration' -Default '')
    $proposals=@(Get-Qwen36RpgField -Object $parsed -Name 'state_proposals' -Default @())
    $turnResult=Invoke-LocalAIRpgQwenTurnAdapter -TurnRequest $turnRequest -ResponseText ([string]$result.Text)
    $currentCampaign=Get-Qwen36RpgCampaign -CampaignId $CampaignId -BasePath $BasePath
    $narration=[string]$turnResult.Narration
    $proposals=@($turnResult.StateProposals)
    $validation=Test-LocalAIRpgTurnResult -TurnRequest $turnRequest -TurnResult $turnResult -Campaign $currentCampaign
    if(-not $validation.Valid){
        [void](Write-Qwen36RpgCampaignEvent -CampaignId $CampaignId -EventType 'CampaignTurnRejected' -Data ([ordered]@{TurnId=$turnId;PlayerTurnEventId=[string]$playerEvent.EventId;RequestId=[string]$result.RequestId;Reason='Shared TurnResult contract validation failed.';ValidationErrors=@($validation.Errors);ResponseSha256=[string]$result.ResponseSha256;NoAutomaticRetry=$true}) -OperationId ('rpg-turn-contract-rejected-'+$turnId) -BasePath $BasePath)
        throw ('Qwen RPG response rejected by shared TurnResult contract: '+(@($validation.Errors)-join '; '))
    }
    if($null -ne $ProgressCallback){& $ProgressCallback ([pscustomobject]@{Stage='Saving validated campaign ledger';ElapsedSeconds=0;GeneratedCharacters=0})}
    $execution=[ordered]@{
        Mode='Qwen'
        ModelId=$ApiModelId
        RuntimeId='RustingStrata-1.8.9-Vulkan'
        Role='Qwen RPG Narrator'
        Roles=@('Qwen RPG Narrator')
        ContextTokens=[int]$result.ContextTokens
        ContextProfileId=[string]$result.ContextProfileId
        ContextBudget=$result.Budget
        InputTokens=[int]$result.InputTokens
        OutputTokens=$result.OutputTokens
        FinishReason=[string]$result.FinishReason
        HttpStatus=[int]$result.HttpStatus
        Timings=$result.Timings
        ElapsedSeconds=$result.ElapsedSeconds
    }
    $completed=Complete-LocalAIRpgTurnResult -CampaignId $CampaignId -TurnRequest $turnRequest -TurnResult $turnResult -AssistantJson ([string]$result.Text) -RequestId ([string]$result.RequestId) -ExecutionProvenance $execution -BasePath $BasePath
    if($null -ne $ProgressCallback){& $ProgressCallback ([pscustomobject]@{Stage='Campaign ledger saved';ElapsedSeconds=0;GeneratedCharacters=0})}
    return [pscustomobject]@{
        CampaignId=$CampaignId
        TurnId=$turnId
        TurnNumber=$completed.TurnNumber
        RequestId=[string]$result.RequestId
        Narration=$narration
        Proposals=@($completed.Proposals)
        InputTokens=[int]$result.InputTokens
        ContextTokens=[int]$result.ContextTokens
        ContextProfileId=[string]$result.ContextProfileId
        ContextPacketSha256=[string]$packet.PacketSha256
        ContextBudget=$result.Budget
        OutputTokens=$result.OutputTokens
        ActualCompletionTokensReported=($null -ne $result.OutputTokens)
        ActualCompletionTokens=$result.OutputTokens
        ElapsedSeconds=$result.ElapsedSeconds
        HttpStatus=$result.HttpStatus
        FinishReason=$result.FinishReason
    }
}

function Get-Qwen36RpgProposalSummary {
    param([Parameter(Mandatory=$true)]$Proposal)
    $data=$Proposal.Data
    switch([string]$Proposal.Operation){
        'SetCurrentLocation' {return ('Set campaign current location to '+[string]$data.Location)}
        'SetCreditsBalance' {return ('Set confirmed credit balance to '+[string]$data.Balance)}
        'RecordCreditTransaction' {return ('Record '+[string]$data.Type+' of '+[string]$data.Amount+' credits; payer='+[string]$data.Payer+'; payee='+[string]$data.Payee+'; reason='+[string]$data.Reason)}
        'AddInventoryItem' {return ('Add '+[string]$data.Quantity+' x '+[string]$data.Name+'; owner='+[string]$data.Owner)}
        'RecordNpcKnowledge' {return ('Record knowledge for '+[string]$data.NpcName+': '+[string]$data.Statement)}
        'SetRelationship' {return ('Record relationship context for '+[string]$data.NpcName+': '+[string]$data.Statement)}
        'AddUnresolvedThread' {return ('Add unresolved thread: '+[string]$data.Description)}
        'ResolveUnresolvedThread' {return ('Resolve thread '+[string]$data.ThreadId)}
        'RecordFact' {return ('Record fact: '+[string]$data.FactText)}
        default {return ('Unknown operation: '+[string]$Proposal.Operation)}
    }
}

function Review-Qwen36RpgPendingProposals {
    param([Parameter(Mandatory=$true)][string]$CampaignId,[string]$BasePath='')
    $campaign=Get-Qwen36RpgCampaign -CampaignId $CampaignId -BasePath $BasePath
    foreach($proposal in @($campaign.Projection.PendingProposals|Where-Object{[string]$_.Status -eq 'PendingConfirmation'})){
        Write-Host ''
        Write-Host ('Proposal '+[string]$proposal.ProposalId) -ForegroundColor Cyan
        Write-Host (Get-Qwen36RpgProposalSummary -Proposal $proposal)
        Write-Host ('Evidence quote: '+[string]$proposal.EvidenceQuote) -ForegroundColor DarkGray
        Write-Host ('Sources: '+(@($proposal.SourceEventIds)-join ', ')) -ForegroundColor DarkGray
        $choice=Read-Host 'Type CONFIRM to apply; REJECT to reject; Enter to leave pending'
        if($choice -ceq 'CONFIRM'){
            try{[void](Confirm-Qwen36RpgStateProposal -CampaignId $CampaignId -ProposalId ([string]$proposal.ProposalId) -Confirmation 'CONFIRM' -BasePath $BasePath);Write-Host 'State change committed to the event ledger.' -ForegroundColor Green}
            catch{Write-Host ('Proposal was not applied: '+$_.Exception.Message) -ForegroundColor Red}
        }elseif($choice -ceq 'REJECT'){
            [void](Reject-Qwen36RpgStateProposal -CampaignId $CampaignId -ProposalId ([string]$proposal.ProposalId) -BasePath $BasePath)
            Write-Host 'Proposal rejected; canonical state unchanged.' -ForegroundColor Yellow
        }
    }
}

function Get-Qwen36RpgConsoleInputKind {
    param([AllowNull()][string]$InputText)
    if($InputText -ceq '/menu'){return 'Menu'}
    if($InputText -ceq '/back' -or $InputText -ceq '0'){return 'Back'}
    if([string]::IsNullOrWhiteSpace($InputText)){return 'Empty'}
    return 'Action'
}

function Get-Qwen36RpgCompletionUsageLabel {
    param([AllowNull()]$OutputTokens)
    $value=[string]$OutputTokens
    if($value -notmatch '^\d+$'){return 'actual completion tokens not reported'}
    return ('actual completion tokens '+$value)
}

function Show-Qwen36RpgCampaignState {
    param([Parameter(Mandatory=$true)]$Campaign)
    $p=$Campaign.Projection
    Write-Host ''
    Write-Host ('Campaign: '+$Campaign.Metadata.CampaignName+' | Turn '+$p.TurnNumber+' | '+$p.Status) -ForegroundColor Cyan
    $contextTokens=Get-Qwen36RpgField -Object $Campaign.ExecutionProvenance -Name 'ContextTokens' -Default (Get-Qwen36RpgField -Object $Campaign.Metadata -Name 'ContextTokens' -Default 0)
    $contextProfileId=Get-Qwen36RpgField -Object $Campaign.ExecutionProvenance -Name 'ContextProfileId' -Default (Get-Qwen36RpgField -Object $Campaign.Metadata -Name 'ContextProfileId' -Default '')
    Write-Host ('Context: '+$contextTokens+' ('+$contextProfileId+') | projection: '+$Campaign.ProjectionFreshness) -ForegroundColor DarkGray
    if([string]$p.CurrentLocation.Status -eq 'Unknown'){Write-Host 'Current location: UNKNOWN'}else{Write-Host ('Current location: '+$p.CurrentLocation.Value)}
    if([string]$p.Credits.BalanceStatus -eq 'Unknown'){Write-Host ('Credits balance: UNKNOWN; recorded net movement: '+$p.Credits.NetRecordedMovement)}else{Write-Host ('Credits balance: '+$p.Credits.Balance+'; recorded net movement: '+$p.Credits.NetRecordedMovement)}
    if(@($p.Inventory).Count -eq 0){Write-Host 'Inventory: UNKNOWN / no confirmed items'}else{foreach($item in $p.Inventory){Write-Host ('  '+$item.Quantity+' x '+$item.Name+' ('+$item.Owner+')')}}
    if([string]$p.ChronologyStatus -eq 'Unknown'){Write-Host 'In-world chronology: UNKNOWN'}else{Write-Host ('In-world chronology: '+@($p.Chronology).Count+' confirmed event records')}
    if([string]$p.CurrentInWorldTime.Status -eq 'Unknown'){Write-Host 'Current in-world time: UNKNOWN'}else{Write-Host ('Current in-world time: '+$p.CurrentInWorldTime.Value+' ('+$p.CurrentInWorldTime.Status+')')}
    if([string]$p.InventoryStatus -eq 'Unknown'){Write-Host 'Inventory completeness: UNKNOWN'}else{Write-Host ('Inventory completeness: '+$p.InventoryStatus)}
    if([string]$p.RelationshipStatus -eq 'Unknown'){Write-Host 'Relationship coverage: UNKNOWN'}else{Write-Host ('Relationship coverage: '+$p.RelationshipStatus)}
    Write-Host ('Character position records: '+@($p.CharacterPositions).Count)
    Write-Host ('NPC knowledge records: '+(@($p.NpcKnowledge.Keys).Count)+' characters with scoped records')
    Write-Host ('Unresolved threads: '+(@($p.UnresolvedThreads|Where-Object{$_.Status -eq 'Open'}).Count))
    Write-Host ('Pending state proposals: '+(@($p.PendingProposals|Where-Object{$_.Status -eq 'PendingConfirmation'}).Count))
}

function Assert-Qwen36RpgUnknownOutcomeRequestIdentity {
    param([Parameter(Mandatory=$true)]$Campaign,[Parameter(Mandatory=$true)]$Conversation,[string]$BasePath='')
    if([string]$Campaign.Projection.Status -cne 'OutcomeUnknown'){
        throw 'The RPG campaign is no longer awaiting an unknown-outcome acknowledgement.'
    }
    $requestId=[string]$Conversation.Metadata.LastRequestId
    if($requestId -notmatch '^[0-9a-fA-F]{32}


function Assert-Qwen36RpgCampaignDiscoveryMetadata {
    param([Parameter(Mandatory=$true)]$Metadata,[Parameter(Mandatory=$true)][string]$DirectoryName)
    if($null -eq $Metadata -or $null -eq $Metadata.PSObject.Properties['SchemaVersion'] -or
       $null -eq $Metadata.PSObject.Properties['CampaignId'] -or
       $null -eq $Metadata.PSObject.Properties['ConversationId']){
        throw ('Cannot prove RPG campaign identity because required metadata fields are missing: '+$DirectoryName)
    }
    if([int]$Metadata.SchemaVersion -ne 1 -or [string]$Metadata.CampaignId -cne $DirectoryName){
        throw ('Cannot prove RPG campaign identity because schema or CampaignId is invalid: '+$DirectoryName)
    }
    $conversationId=[string]$Metadata.ConversationId
    if([string]::IsNullOrWhiteSpace($conversationId) -or $conversationId -notmatch '^[0-9a-fA-F]{32}$'){
        throw ('Cannot prove RPG campaign identity because ConversationId is missing or malformed: '+$DirectoryName)
    }
}

function Assert-Qwen36RpgCampaignRequestLink {
    param([Parameter(Mandatory=$true)]$Campaign,[Parameter(Mandatory=$true)][string]$ConversationId,[Parameter(Mandatory=$true)][string]$RequestId)
    $links=@($Campaign.Events|Where-Object{
        $_.EventType -eq 'CampaignTurnRequestLinked' -and [string]$_.Data.RequestId -ceq $RequestId
    })
    if($links.Count -ne 1){
        throw ('RPG campaign requires exactly one CampaignTurnRequestLinked event for RequestId '+$RequestId+'; found '+$links.Count+'.')
    }
    $link=$links[0].Data
    $turnId=[string]$link.TurnId
    $playerTurnEventId=[string]$link.PlayerTurnEventId
    $contextPacketSha256=[string]$link.ContextPacketSha256
    if([string]$link.ConversationId -cne $ConversationId -or
       [string]::IsNullOrWhiteSpace($turnId) -or $turnId -notmatch '^[0-9a-fA-F]{32}$' -or
       [string]::IsNullOrWhiteSpace($playerTurnEventId) -or $playerTurnEventId -notmatch '^[0-9a-fA-F]{32}$' -or
       $contextPacketSha256 -notmatch '^[0-9a-fA-F]{64}$'){
        throw 'The unique RPG campaign request link has malformed or contradictory ConversationId, TurnId, PlayerTurnEventId or context digest identity.'
    }
    $players=@($Campaign.Events|Where-Object{
        $_.EventType -eq 'PlayerTurnPrepared' -and [string]$_.EventId -ceq $playerTurnEventId -and [string]$_.Data.TurnId -ceq $turnId
    })
    if($players.Count -ne 1){throw 'RPG campaign request link must resolve to exactly one matching PlayerTurnPrepared event.'}
    $packets=@($Campaign.Events|Where-Object{
        $_.EventType -eq 'RpgContextPacketPrepared' -and [string]$_.Data.TurnId -ceq $turnId
    })
    if($packets.Count -ne 1){
        throw ('RPG campaign request link requires exactly one RpgContextPacketPrepared event for TurnId '+$turnId+'; found '+$packets.Count+'.')
    }
    $packetSha256=[string]$packets[0].Data.PacketSha256
    if($packetSha256 -notmatch '^[0-9a-fA-F]{64}$' -or $packetSha256 -cne $contextPacketSha256){
        throw 'RPG campaign request-link context digest does not match its exact RpgContextPacketPrepared event.'
    }
    return [pscustomobject]@{
        TurnId=$turnId;PlayerTurnEventId=$playerTurnEventId;ContextPacketSha256=$contextPacketSha256
        LinkEvent=$links[0];PlayerTurnEvent=$players[0];ContextPacketEvent=$packets[0]
    }
}

function New-Qwen36RpgCampaignLeaseIdentityRecord {
    param(
        [Parameter(Mandatory=$true)]$Lease,
        [Parameter(Mandatory=$true)][string]$RequestId,
        [Parameter(Mandatory=$true)][string]$ConversationId,
        [object[]]$LeaseEvents=$null
    )
    if($null -eq $Lease){throw 'RPG unknown outcome has no exact lease identity object.'}
    $required=@('RequestId','ConversationId','LeaseId','DispatchId','OwnerPid','OwnerThreadId','OwnerProcessStartTimeUtc','PayloadSha256')
    foreach($field in $required){
        if($null -eq $Lease.PSObject.Properties[$field]){
            throw ('RPG campaign lease identity is missing required field '+$field+'.')
        }
    }
    $statusProperty=$Lease.PSObject.Properties['Status']
    if($null -ne $statusProperty -and [string]$statusProperty.Value -cnotin @('OutcomeUnknown','OutcomeUnknownAcknowledgementPending')){
        throw 'RPG campaign lease identity does not represent an exact unknown-outcome lease.'
    }
    $leaseRequestId=[string]$Lease.RequestId
    $leaseConversationId=[string]$Lease.ConversationId
    $leaseId=[string]$Lease.LeaseId
    $dispatchId=[string]$Lease.DispatchId
    $payloadSha256=[string]$Lease.PayloadSha256
    $ownerProcessStartTimeUtc=[string]$Lease.OwnerProcessStartTimeUtc
    $ownerPid=0
    $ownerThreadId=0
    try{
        $ownerPid=[int]$Lease.OwnerPid
        $ownerThreadId=[int]$Lease.OwnerThreadId
    }catch{
        throw 'RPG campaign lease owner PID/thread identity is malformed.'
    }
    if($leaseRequestId -cne $RequestId -or $leaseConversationId -cne $ConversationId){
        throw 'RPG campaign lease identity does not match the exact RequestId/ConversationId.'
    }
    if($leaseRequestId -notmatch '^[0-9a-fA-F]{32}$' -or
       $leaseConversationId -notmatch '^[0-9a-fA-F]{32}$' -or
       $leaseId -notmatch '^[0-9a-fA-F]{32}$' -or
       $dispatchId -notmatch '^[0-9a-fA-F]{32}$' -or
       $payloadSha256 -notmatch '^[0-9a-fA-F]{64}$'){
        throw 'RPG campaign lease identity contains a malformed GUID or payload SHA256.'
    }
    if($ownerPid -le 0 -or $ownerThreadId -le 0){
        throw 'RPG campaign lease owner PID/thread identity must be positive.'
    }
    if([string]::IsNullOrWhiteSpace($ownerProcessStartTimeUtc)){
        throw 'RPG campaign lease identity is missing its owner process-start timestamp.'
    }
    try{
        [void][DateTime]::Parse($ownerProcessStartTimeUtc,[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::RoundtripKind)
    }catch{
        throw 'RPG campaign lease owner process-start timestamp is invalid.'
    }
    if($null -ne $LeaseEvents){
        $requestEvents=@($LeaseEvents|Where-Object{
            $rid=''
            if($null -ne $_.Data -and $null -ne $_.Data.PSObject.Properties['RequestId']){$rid=[string]$_.Data.RequestId}
            $rid -ceq $RequestId
        })
        $acquired=@($requestEvents|Where-Object{$_.EventType -eq 'InteractiveLeaseAcquired'})
        $dispatched=@($requestEvents|Where-Object{$_.EventType -eq 'InteractiveDispatchStarted'})
        if($acquired.Count -ne 1 -or $dispatched.Count -ne 1){
            throw 'RPG campaign identity requires exactly one request-scoped lease acquisition and dispatch journal record.'
        }
        $acquiredData=$acquired[0].Data
        foreach($field in @('RequestId','ConversationId','LeaseId','OwnerPid','OwnerThreadId','OwnerProcessStartTimeUtc','PayloadSha256')){
            $property=$acquiredData.PSObject.Properties[$field]
            if($null -eq $property -or [string]$property.Value -cne [string]$Lease.$field){
                throw ('RPG archived lease identity contradicts the durable InteractiveLeaseAcquired field '+$field+'.')
            }
        }
        $dispatchData=$dispatched[0].Data
        foreach($field in @('RequestId','ConversationId','DispatchId','PayloadSha256')){
            $property=$dispatchData.PSObject.Properties[$field]
            if($null -eq $property -or [string]$property.Value -cne [string]$Lease.$field){
                throw ('RPG archived lease identity contradicts the durable InteractiveDispatchStarted field '+$field+'.')
            }
        }
        if([string]$dispatchData.Route -cne '/v1/chat/completions' -or
           [int]$dispatched[0].Sequence -le [int]$acquired[0].Sequence){
            throw 'RPG archived dispatch identity is not the exact ordered chat-completion dispatch after acquisition.'
        }
    }
    return [pscustomobject][ordered]@{
        RequestId=$leaseRequestId
        ConversationId=$leaseConversationId
        LeaseId=$leaseId
        DispatchId=$dispatchId
        OwnerPid=$ownerPid
        OwnerThreadId=$ownerThreadId
        OwnerProcessStartTimeUtc=$ownerProcessStartTimeUtc
        PayloadSha256=$payloadSha256
    }
}

function Test-Qwen36RpgCampaignLeaseIdentityMatches {
    param([Parameter(Mandatory=$true)]$Actual,[Parameter(Mandatory=$true)]$Expected)
    foreach($field in @('RequestId','ConversationId','LeaseId','DispatchId','OwnerPid','OwnerThreadId','OwnerProcessStartTimeUtc','PayloadSha256')){
        $actualProperty=$Actual.PSObject.Properties[$field]
        $expectedProperty=$Expected.PSObject.Properties[$field]
        if($null -eq $actualProperty -or $null -eq $expectedProperty){return $false}
        if(-not [string]::Equals([string]$actualProperty.Value,[string]$expectedProperty.Value,[System.StringComparison]::Ordinal)){return $false}
    }
    return $true
}

function Resolve-Qwen36RpgCampaignPreDispatchRejection {
    param(
        [Parameter(Mandatory=$true)][string]$ConversationId,
        [Parameter(Mandatory=$true)][string]$RequestId,
        [Parameter(Mandatory=$true)]$Lease,
        [Parameter(Mandatory=$true)][object[]]$LeaseEvents,
        [Parameter(Mandatory=$true)][string]$Reason,
        [string]$BasePath=''
    )
    if($RequestId -notmatch '^[0-9a-fA-F]{32}$' -or $ConversationId -notmatch '^[0-9a-fA-F]{32}$'){
        throw 'Pre-dispatch campaign reconciliation requires exact GUID RequestId and ConversationId.'
    }
    if([string]$Lease.Status -cne 'Acquired' -or
       [string]$Lease.RequestId -cne $RequestId -or [string]$Lease.ConversationId -cne $ConversationId){
        throw 'Pre-dispatch campaign reconciliation lease is not the exact acquired RequestId/ConversationId.'
    }
    # Validate the legacy admission identity and durable pre-dispatch transition
    # before campaign lookup. These fields exist in both the original five-field
    # lease protocol and the modern protocol; owner thread/process identity does not.
    $leaseId=[string]$Lease.LeaseId
    $payloadSha256=[string]$Lease.PayloadSha256
    $ownerPid=0
    try{$ownerPid=[int]$Lease.OwnerPid}catch{
        throw 'Pre-dispatch campaign lease owner PID identity is malformed.'
    }
    if($leaseId -notmatch '^[0-9a-fA-F]{32}$' -or $payloadSha256 -notmatch '^[0-9a-fA-F]{64}$' -or $ownerPid -le 0){
        throw 'Pre-dispatch campaign lease legacy identity is incomplete or malformed.'
    }
    $requestEvents=@($LeaseEvents|Where-Object{
        $rid='';if($null -ne $_.Data -and $null -ne $_.Data.PSObject.Properties['RequestId']){$rid=[string]$_.Data.RequestId}
        $rid -ceq $RequestId
    })
    $acquired=@($requestEvents|Where-Object{$_.EventType -eq 'InteractiveLeaseAcquired'})
    $dispatch=@($requestEvents|Where-Object{$_.EventType -eq 'InteractiveDispatchStarted'})
    $bytes=@($requestEvents|Where-Object{$_.EventType -eq 'InteractiveRequestBytesCommitted'})
    $globalRejected=@($requestEvents|Where-Object{$_.EventType -eq 'LeaseRejectedBeforeDispatch'})
    if($acquired.Count -ne 1 -or $dispatch.Count -ne 0 -or $bytes.Count -ne 0 -or $globalRejected.Count -ne 1 -or
       [int]$globalRejected[0].Sequence -le [int]$acquired[0].Sequence){
        throw 'Pre-dispatch campaign rejection requires one ordered acquisition/rejection pair, with no dispatch or request bytes.'
    }
    $acquiredData=$acquired[0].Data
    foreach($field in @('RequestId','ConversationId','LeaseId','OwnerPid','PayloadSha256')){
        $property=$acquiredData.PSObject.Properties[$field]
        if($null -eq $property -or [string]$property.Value -cne [string]$Lease.$field){
            throw ('Pre-dispatch campaign lease contradicts legacy InteractiveLeaseAcquired field '+$field+'.')
        }
    }
    $rejectData=$globalRejected[0].Data
    if([string]$rejectData.LeaseId -cne $leaseId -or
       [string]$rejectData.RequestId -cne $RequestId -or
       [string]$rejectData.ConversationId -cne $ConversationId){
        throw 'Global pre-dispatch rejection does not match the exact acquired lease identity.'
    }
    $root=Get-Qwen36RpgCampaignRoot -BasePath $BasePath
    if(-not(Test-Path -LiteralPath $root -PathType Container)){
        return [pscustomobject]@{Status='NoLinkedCampaign';CampaignId='';RequestId=$RequestId}
    }
    $matches=New-Object System.Collections.ArrayList
    foreach($directory in @(Get-ChildItem -LiteralPath $root -Directory)){
        $metadataPath=Join-Path $directory.FullName 'campaign.json'
        if(-not(Test-Path -LiteralPath $metadataPath -PathType Leaf)){throw ('Cannot prove pre-dispatch campaign linkage because metadata is missing: '+$directory.Name)}
        try{$metadata=Get-Content -LiteralPath $metadataPath -Raw -Encoding UTF8|ConvertFrom-Json -ErrorAction Stop}
        catch{throw ('Cannot prove pre-dispatch campaign linkage because metadata is corrupt ('+$directory.Name+'): '+$_.Exception.Message)}
        Assert-Qwen36RpgCampaignDiscoveryMetadata -Metadata $metadata -DirectoryName $directory.Name
        if([string]$metadata.ConversationId -ceq $ConversationId){[void]$matches.Add([string]$directory.Name)}
    }
    if($matches.Count -eq 0){return [pscustomobject]@{Status='NoLinkedCampaign';CampaignId='';RequestId=$RequestId}}
    if($matches.Count -ne 1){throw 'ConversationId maps to multiple RPG campaigns during pre-dispatch recovery.'}
    $campaignId=[string]$matches[0]
    $campaign=Get-Qwen36RpgCampaign -CampaignId $campaignId -BasePath $BasePath
    if([string]$campaign.Metadata.ConversationId -cne $ConversationId){throw 'Campaign ConversationId changed during pre-dispatch reconciliation.'}
    if([string]$campaign.Projection.Status -cne 'Active'){throw 'Pre-dispatch rejection cannot modify a non-Active campaign.'}
    $requestLink=Assert-Qwen36RpgCampaignRequestLink -Campaign $campaign -ConversationId $ConversationId -RequestId $RequestId
    $turnId=[string]$requestLink.TurnId
    $playerTurnEventId=[string]$requestLink.PlayerTurnEventId
    $contextPacketSha256=[string]$requestLink.ContextPacketSha256

    # A linked campaign requires the complete modern owner identity. Defer this
    # requirement until unique campaign and exact request/turn/player-event linkage
    # are proven so campaignless legacy recovery remains compatible.
    foreach($field in @('OwnerThreadId','OwnerProcessStartTimeUtc')){
        if($null -eq $Lease.PSObject.Properties[$field]){
            throw ('Linked RPG campaign pre-dispatch lease identity is missing required field '+$field+'.')
        }
    }
    $ownerThreadId=0
    try{$ownerThreadId=[int]$Lease.OwnerThreadId}catch{
        throw 'Linked RPG campaign pre-dispatch lease owner thread identity is malformed.'
    }
    $ownerProcessStartTimeUtc=[string]$Lease.OwnerProcessStartTimeUtc
    if($ownerThreadId -le 0 -or [string]::IsNullOrWhiteSpace($ownerProcessStartTimeUtc)){
        throw 'Linked RPG campaign pre-dispatch lease modern owner identity is incomplete or malformed.'
    }
    try{[void][DateTime]::Parse($ownerProcessStartTimeUtc,[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::RoundtripKind)}
    catch{throw 'Linked RPG campaign pre-dispatch lease process-start timestamp is invalid.'}
    foreach($field in @('RequestId','ConversationId','LeaseId','OwnerPid','OwnerThreadId','OwnerProcessStartTimeUtc','PayloadSha256')){
        $property=$acquiredData.PSObject.Properties[$field]
        if($null -eq $property -or [string]$property.Value -cne [string]$Lease.$field){
            throw ('Linked RPG campaign pre-dispatch lease contradicts InteractiveLeaseAcquired field '+$field+'.')
        }
    }

    $conversation=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
    $conversationRejected=@($conversation.Events|Where-Object{
        $_.EventType -eq 'RequestRejectedBeforeDispatch' -and [string]$_.Data.RequestId -ceq $RequestId
    })
    $conversationTerminal=@($conversation.Events|Where-Object{
        $_.EventType -in @('RequestOutcomeUnknown','RequestResponseReceived','RequestTerminalFailure') -and [string]$_.Data.RequestId -ceq $RequestId
    })
    $statusHistory=Get-Qwen36ConversationRequestStatusHistory -Conversation $conversation -RequestId $RequestId
    $conversationNoRetry=$conversationRejected[0].Data.PSObject.Properties['NoAutomaticRetry']
    $prepared=@($conversation.Events|Where-Object{$_.EventType -eq 'RequestPrepared' -and [string]$_.Data.RequestId -ceq $RequestId})
    if($conversationRejected.Count -ne 1 -or $conversationTerminal.Count -ne 0 -or
       $null -eq $conversationNoRetry -or $conversationNoRetry.Value -isnot [bool] -or -not [bool]$conversationNoRetry.Value -or
       [string]$conversation.Metadata.Status -cne 'Active' -or [string]$conversation.Metadata.LastRequestId -cne $RequestId -or
       $statusHistory.ActiveEvents.Count -ne 1 -or $statusHistory.RequestPendingEvents.Count -gt 1 -or
       $prepared.Count -ne $statusHistory.RequestPendingEvents.Count -or
       [int]$conversationRejected[0].Sequence -ge [int]$statusHistory.ActiveEvents[0].Sequence){
        throw 'Conversation pre-dispatch rejection and Active status are not durable for the exact request.'
    }
    if($statusHistory.RequestPendingEvents.Count -eq 1 -and
       ([int]$prepared[0].Sequence -ge [int]$statusHistory.RequestPendingEvents[0].Sequence -or
        [int]$statusHistory.RequestPendingEvents[0].Sequence -ge [int]$conversationRejected[0].Sequence)){
        throw 'Prepared request, Pending status, and pre-dispatch rejection chronology is invalid.'
    }
    $completed=@($campaign.Events|Where-Object{$_.EventType -eq 'CampaignTurnCompleted' -and [string]$_.Data.RequestId -ceq $RequestId})
    $unknown=@($campaign.Events|Where-Object{$_.EventType -eq 'CampaignTurnOutcomeUnknown' -and [string]$_.Data.RequestId -ceq $RequestId})
    $rejected=@($campaign.Events|Where-Object{$_.EventType -eq 'CampaignTurnRejected' -and [string]$_.Data.RequestId -ceq $RequestId})
    if($completed.Count -gt 0 -or $unknown.Count -gt 0){throw 'Pre-dispatch recovery conflicts with an already completed or unknown campaign outcome.'}
    if($rejected.Count -gt 1){throw 'Duplicate campaign pre-dispatch rejection events exist for the exact RequestId.'}
    if($rejected.Count -eq 1){
        $existing=$rejected[0].Data
        if([string]$existing.TurnId -cne $turnId -or [string]$existing.PlayerTurnEventId -cne $playerTurnEventId){
            throw 'Existing campaign rejection does not match the exact pre-dispatch turn link.'
        }
        $noRetry=$existing.PSObject.Properties['NoAutomaticRetry']
        if($null -eq $noRetry -or $noRetry.Value -isnot [bool] -or -not [bool]$noRetry.Value){
            throw 'Existing campaign pre-dispatch rejection lacks actual Boolean NoAutomaticRetry=true.'
        }
        return [pscustomobject]@{Status='AlreadyRejectedBeforeDispatch';CampaignId=$campaignId;RequestId=$RequestId;TurnId=$turnId}
    }
    [void](Write-Qwen36RpgCampaignEvent -CampaignId $campaignId -EventType 'CampaignTurnRejected' -Data ([ordered]@{
        RequestId=$RequestId
        ConversationId=$ConversationId
        TurnId=$turnId
        PlayerTurnEventId=$playerTurnEventId
        ContextPacketSha256=$contextPacketSha256
        Reason=$Reason
        NoAutomaticRetry=$true
        GenerationDispatched=$false
        PreDispatchRejected=$true
        DispatchEvidenceCount=0
    }) -OperationId ('campaign-turn-pre-dispatch-rejected-'+$RequestId) -BasePath $BasePath)
    return [pscustomobject]@{Status='RejectedBeforeDispatch';CampaignId=$campaignId;RequestId=$RequestId;TurnId=$turnId;PlayerTurnEventId=$playerTurnEventId}
}

function Resolve-Qwen36RpgCampaignAbandonedLease {
    param([Parameter(Mandatory=$true)][string]$ConversationId,[Parameter(Mandatory=$true)][string]$RequestId,[Parameter(Mandatory=$true)]$Lease,[Parameter(Mandatory=$true)][object[]]$LeaseEvents,[string]$BasePath='')
    if($RequestId -notmatch '^[0-9a-fA-F]{32}$' -or $ConversationId -notmatch '^[0-9a-fA-F]{32}$'){
        throw 'Abandoned campaign reconciliation requires exact GUID RequestId and ConversationId.'
    }
    if($null -eq $Lease.PSObject.Properties['RequestId'] -or
       $null -eq $Lease.PSObject.Properties['ConversationId'] -or
       [string]$Lease.RequestId -cne $RequestId -or [string]$Lease.ConversationId -cne $ConversationId){
        throw 'Abandoned campaign lease does not identify the exact RequestId/ConversationId.'
    }
    $root=Get-Qwen36RpgCampaignRoot -BasePath $BasePath
    if(-not(Test-Path -LiteralPath $root -PathType Container)){
        return [pscustomobject]@{Status='NoLinkedCampaign';CampaignId='';RequestId=$RequestId}
    }
    $matches=New-Object System.Collections.ArrayList
    foreach($directory in @(Get-ChildItem -LiteralPath $root -Directory)){
        $metadataPath=Join-Path $directory.FullName 'campaign.json'
        if(-not(Test-Path -LiteralPath $metadataPath -PathType Leaf)){
            throw ('Cannot prove RPG campaign linkage because campaign metadata is missing: '+$directory.Name)
        }
        try{$metadata=Get-Content -LiteralPath $metadataPath -Raw -Encoding UTF8|ConvertFrom-Json -ErrorAction Stop}
        catch{throw ('Cannot prove RPG campaign linkage because campaign metadata is corrupt ('+$directory.Name+'): '+$_.Exception.Message)}
        Assert-Qwen36RpgCampaignDiscoveryMetadata -Metadata $metadata -DirectoryName $directory.Name
        if([string]$metadata.ConversationId -ceq $ConversationId){[void]$matches.Add([string]$directory.Name)}
    }
    if($matches.Count -eq 0){return [pscustomobject]@{Status='NoLinkedCampaign';CampaignId='';RequestId=$RequestId}}
    if($matches.Count -ne 1){throw ('ConversationId maps to '+$matches.Count+' RPG campaigns; campaign outcome is ambiguous.')}
    $campaignId=[string]$matches[0]
    $campaign=Get-Qwen36RpgCampaign -CampaignId $campaignId -BasePath $BasePath
    if([string]$campaign.Metadata.ConversationId -cne $ConversationId){throw 'RPG campaign ConversationId changed during abandoned-lease reconciliation.'}
    $requestLink=Assert-Qwen36RpgCampaignRequestLink -Campaign $campaign -ConversationId $ConversationId -RequestId $RequestId
    $turnId=[string]$requestLink.TurnId
    $playerTurnEventId=[string]$requestLink.PlayerTurnEventId
    $contextPacketSha256=[string]$requestLink.ContextPacketSha256
    # Only a proven linked campaign requires the complete modern eight-field
    # lease identity and its exact acquisition/dispatch journal evidence.
    $leaseIdentity=New-Qwen36RpgCampaignLeaseIdentityRecord -Lease $Lease -RequestId $RequestId -ConversationId $ConversationId -LeaseEvents $LeaseEvents
    $completed=@($campaign.Events|Where-Object{
        $_.EventType -eq 'CampaignTurnCompleted' -and [string]$_.Data.RequestId -ceq $RequestId
    })
    $rejected=@($campaign.Events|Where-Object{
        $_.EventType -eq 'CampaignTurnRejected' -and [string]$_.Data.TurnId -ceq $turnId
    })
    if($completed.Count -gt 0 -or $rejected.Count -gt 0){
        throw 'RPG campaign already contains a completed or rejected record for the linked turn; unknown-outcome recovery would conflict.'
    }
    $unknown=@($campaign.Events|Where-Object{
        $_.EventType -eq 'CampaignTurnOutcomeUnknown' -and [string]$_.Data.RequestId -ceq $RequestId
    })
    if($unknown.Count -gt 1){throw 'RPG campaign has duplicate unknown-outcome records for the exact RequestId.'}
    if($unknown.Count -eq 1){
        $existingNoReplay=$unknown[0].Data.PSObject.Properties['NoReplay']
        if([string]$unknown[0].Data.TurnId -cne $turnId -or
           [string]$unknown[0].Data.PlayerTurnEventId -cne $playerTurnEventId -or
           [string]$unknown[0].Data.ConversationId -cne $ConversationId -or
           -not (Test-Qwen36RpgCampaignLeaseIdentityMatches -Actual $unknown[0].Data.LeaseIdentity -Expected $leaseIdentity) -or
           $null -eq $existingNoReplay -or $existingNoReplay.Value -isnot [bool] -or -not [bool]$existingNoReplay.Value){
            throw 'Existing CampaignTurnOutcomeUnknown does not match the exact request, turn and eight-field lease identity.'
        }
        return [pscustomobject]@{Status='AlreadyOutcomeUnknown';CampaignId=$campaignId;TurnId=$turnId;PlayerTurnEventId=$playerTurnEventId;RequestId=$RequestId}
    }
    [void](Write-Qwen36RpgCampaignEvent -CampaignId $campaignId -EventType 'CampaignTurnOutcomeUnknown' -Data ([ordered]@{
        TurnId=$turnId
        PlayerTurnEventId=$playerTurnEventId
        RequestId=$RequestId
        ConversationId=$ConversationId
        LeaseIdentity=$leaseIdentity
        Reason='The exact linked generation request entered dispatch and has no durable terminal conversation event. No replay is allowed.'
        NoReplay=$true
        RecoveredFromAbandonedLease=$true
    }) -OperationId ('campaign-turn-unknown-lease-'+$RequestId) -BasePath $BasePath)
    return [pscustomobject]@{Status='OutcomeUnknown';CampaignId=$campaignId;TurnId=$turnId;PlayerTurnEventId=$playerTurnEventId;RequestId=$RequestId}
}

function Complete-Qwen36RpgCampaignUnknownAcknowledgement {
    param([Parameter(Mandatory=$true)][string]$ConversationId,[Parameter(Mandatory=$true)][string]$RequestId,[string]$BasePath='')
    $root=Get-Qwen36RpgCampaignRoot -BasePath $BasePath
    if(-not(Test-Path -LiteralPath $root -PathType Container)){
        return [pscustomobject]@{Status='NoLinkedCampaign';CampaignId='';RequestId=$RequestId}
    }
    $matches=New-Object System.Collections.ArrayList
    foreach($directory in @(Get-ChildItem -LiteralPath $root -Directory)){
        $metadataPath=Join-Path $directory.FullName 'campaign.json'
        if(-not(Test-Path -LiteralPath $metadataPath -PathType Leaf)){throw ('Cannot prove campaign acknowledgement linkage because metadata is missing: '+$directory.Name)}
        try{$metadata=Get-Content -LiteralPath $metadataPath -Raw -Encoding UTF8|ConvertFrom-Json -ErrorAction Stop}
        catch{throw ('Cannot prove campaign acknowledgement linkage because metadata is corrupt ('+$directory.Name+'): '+$_.Exception.Message)}
        Assert-Qwen36RpgCampaignDiscoveryMetadata -Metadata $metadata -DirectoryName ([string]$directory.Name)
        if([string]$metadata.ConversationId -ceq $ConversationId){[void]$matches.Add([string]$directory.Name)}
    }
    if($matches.Count -eq 0){return [pscustomobject]@{Status='NoLinkedCampaign';CampaignId='';RequestId=$RequestId}}
    if($matches.Count -ne 1){throw 'ConversationId maps to multiple RPG campaigns during no-retry acknowledgement.'}
    $campaignId=[string]$matches[0]
    $campaign=Get-Qwen36RpgCampaign -CampaignId $campaignId -BasePath $BasePath
    if([string]$campaign.Metadata.ConversationId -cne $ConversationId){throw 'Campaign ConversationId changed during no-retry acknowledgement.'}
    $conversation=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
    $identity=Get-Qwen36UnknownOutcomeIdentityEvidence -RequestId $RequestId -ConversationId $ConversationId -BasePath $BasePath -RequireGlobalAcknowledgement
    if($null -eq $identity.GlobalAcknowledgement -or $null -eq $identity.ConversationAcknowledgement){
        throw 'Campaign reactivation requires both exact durable global and conversation no-retry acknowledgements.'
    }
    $globalNoRetry=$identity.GlobalAcknowledgement.Data.PSObject.Properties['NoRetry']
    $conversationNoRetry=$identity.ConversationAcknowledgement.Data.PSObject.Properties['NoRetry']
    if($null -eq $globalNoRetry -or $globalNoRetry.Value -isnot [bool] -or -not [bool]$globalNoRetry.Value -or
       $null -eq $conversationNoRetry -or $conversationNoRetry.Value -isnot [bool] -or -not [bool]$conversationNoRetry.Value){
        throw 'Both campaign finalization acknowledgements must contain an actual Boolean NoRetry=true.'
    }
    $isHistorical=([string]$conversation.Metadata.LastRequestId -cne $RequestId)
    if(-not $isHistorical -and [string]$conversation.Metadata.Status -cne 'Active'){
        throw 'Conversation metadata does not identify the exact acknowledged RequestId as Active; campaign acknowledgement is not applied.'
    }
    $leaseIdentity=New-Qwen36RpgCampaignLeaseIdentityRecord -Lease $identity.Lease -RequestId $RequestId -ConversationId $ConversationId -LeaseEvents $identity.LeaseEvents
    $statusHistory=Get-Qwen36ConversationRequestStatusHistory -Conversation $conversation -RequestId $RequestId
    $pendingEvents=@($statusHistory.RequestPendingEvents)
    $outcomeUnknownEvents=@($statusHistory.Events|Where-Object{[string]$_.Data.Status -ceq 'OutcomeUnknown'})
    $activeEvents=@($statusHistory.ActiveEvents)
    if($statusHistory.Events.Count -ne 3 -or $pendingEvents.Count -ne 1 -or
       $outcomeUnknownEvents.Count -ne 1 -or $activeEvents.Count -ne 1 -or
       [int]$pendingEvents[0].Sequence -ge [int]$outcomeUnknownEvents[0].Sequence -or
       [int]$outcomeUnknownEvents[0].Sequence -ge [int]$identity.ConversationAcknowledgement.Sequence -or
       [int]$identity.ConversationAcknowledgement.Sequence -ge [int]$activeEvents[0].Sequence){
        throw 'Campaign finalization requires exactly one RequestPending, one OutcomeUnknown, and one Active status event in order, with a valid no-retry acknowledgement between OutcomeUnknown and Active.'
    }
    $requestLink=Assert-Qwen36RpgCampaignRequestLink -Campaign $campaign -ConversationId $ConversationId -RequestId $RequestId
    $turnId=[string]$requestLink.TurnId
    $playerTurnEventId=[string]$requestLink.PlayerTurnEventId
    $completed=@($campaign.Events|Where-Object{
        $_.EventType -eq 'CampaignTurnCompleted' -and [string]$_.Data.RequestId -ceq $RequestId
    })
    $rejected=@($campaign.Events|Where-Object{
        $_.EventType -eq 'CampaignTurnRejected' -and [string]$_.Data.TurnId -ceq $turnId
    })
    if($completed.Count -gt 0 -or $rejected.Count -gt 0){
        throw 'RPG campaign already contains a completed or rejected record for the linked turn; no-retry activation would conflict.'
    }
    $unknown=@($campaign.Events|Where-Object{
        $_.EventType -eq 'CampaignTurnOutcomeUnknown' -and [string]$_.Data.RequestId -ceq $RequestId
    })
    if($unknown.Count -eq 0){throw 'The linked campaign has no matching CampaignTurnOutcomeUnknown record; acknowledgement cannot reactivate it.'}
    if($unknown.Count -ne 1){
        throw 'Campaign contains duplicate unknown-outcome records for the acknowledged RequestId.'
    }
    $unknownData=$unknown[0].Data
    $noReplay=$unknownData.PSObject.Properties['NoReplay']
    if([string]$unknownData.TurnId -cne $turnId -or
       [string]$unknownData.PlayerTurnEventId -cne $playerTurnEventId -or
       [string]$unknownData.ConversationId -cne $ConversationId -or
       -not (Test-Qwen36RpgCampaignLeaseIdentityMatches -Actual $unknownData.LeaseIdentity -Expected $leaseIdentity) -or
       $null -eq $noReplay -or $noReplay.Value -isnot [bool] -or -not [bool]$noReplay.Value){
        throw 'Campaign unknown-outcome record does not match the exact acknowledged RequestId-to-turn link and eight-field lease identity.'
    }
    $reactivations=@($campaign.Events|Where-Object{
        $_.EventType -eq 'CampaignStatusChanged' -and [string]$_.Data.Status -ceq 'Active' -and [string]$_.Data.RequestId -ceq $RequestId
    })
    if($reactivations.Count -gt 1){throw 'Duplicate campaign Active finalization events exist for the acknowledged RequestId.'}
    if([string]$campaign.Projection.Status -ceq 'Active'){
        if($reactivations.Count -ne 1 -or
           [string]$reactivations[0].Data.TurnId -cne $turnId -or
           [string]$reactivations[0].Data.PlayerTurnEventId -cne $playerTurnEventId){
            throw 'Campaign is Active without exactly one matching request-scoped no-retry finalization event.'
        }
        return [pscustomobject]@{Status='AlreadyActive';CampaignId=$campaignId;RequestId=$RequestId;TurnId=$turnId}
    }
    if($isHistorical){
        return [pscustomobject]@{Status='AcknowledgedSuperseded';CampaignId=$campaignId;RequestId=$RequestId;TurnId=$turnId}
    }
    if([string]$campaign.Projection.Status -cne 'OutcomeUnknown'){
        throw ('Campaign status is not recoverable after exact acknowledgement: '+[string]$campaign.Projection.Status)
    }
    [void](Write-Qwen36RpgCampaignEvent -CampaignId $campaignId -EventType 'CampaignStatusChanged' -Data ([ordered]@{
        Status='Active';Reason='User acknowledged the matching unknown prior outcome without retry.';RequestId=$RequestId
        TurnId=$turnId;PlayerTurnEventId=$playerTurnEventId
    }) -OperationId ('campaign-unknown-ack-'+$RequestId) -BasePath $BasePath)
    return [pscustomobject]@{Status='CampaignReactivated';CampaignId=$campaignId;RequestId=$RequestId;TurnId=$turnId;PlayerTurnEventId=$playerTurnEventId}
}

function Invoke-Qwen36RpgCampaignControls {
    param([Parameter(Mandatory=$true)][string]$CampaignId,[string]$BasePath='')
    while($true){
        $campaign=Get-Qwen36RpgCampaign -CampaignId $CampaignId -BasePath $BasePath
        $blockingLease=Get-Qwen36UnresolvedLeaseDisplay -BasePath $BasePath
        $outcomeUnknown=([string]$campaign.Projection.Status -ceq 'OutcomeUnknown')
        $identityAvailable=($null -ne $blockingLease -and $null -ne $blockingLease.PSObject.Properties['IdentityAvailable'] -and [bool]$blockingLease.IdentityAvailable)
        $campaignRequestId=''
        if($identityAvailable -and $null -ne $blockingLease -and
           [string]$blockingLease.ConversationId -ceq [string]$campaign.Metadata.ConversationId){
            $campaignRequestId=[string]$blockingLease.RequestId
        }
        Write-Host ''
        Write-Host 'CAMPAIGN CONTROLS' -ForegroundColor Cyan
        if($null -ne $blockingLease -and -not $identityAvailable){
            Write-Host 'The shared generation lane is busy or recovery has no lock-consistent identity.' -ForegroundColor Yellow
            Write-Host ([string]$blockingLease.RecoveryReason) -ForegroundColor Red
            Write-Host 'No RequestId or ConversationId is available. No acknowledgement will be requested.'
            Write-Host ' 4. Recheck recovery state'
        }elseif($null -ne $blockingLease -and [string]$blockingLease.RecoveryPhase -ceq 'GlobalNoRetryPersistedAwaitingFinalization'){
            Write-Host 'The exact no-retry decision is durable; Phase B finalization remains blocked.' -ForegroundColor Yellow
            Write-Host 'No second acknowledgement phrase will be requested.'
            Write-Host ' 4. Retry automatic finalization'
        }elseif($null -ne $blockingLease -and [string]$blockingLease.Status -ceq 'OutcomeUnknown' -and [string]$blockingLease.RecoveryPhase -ceq 'UnknownReconciledAwaitingNoRetry' -and [bool]$blockingLease.RecoveryVerified){
            if($outcomeUnknown -and [string]$campaign.Metadata.ConversationId -ceq [string]$blockingLease.ConversationId -and $campaignRequestId -ceq [string]$blockingLease.RequestId){
                Write-Host 'This campaign turn has an unknown outcome and will not be replayed.' -ForegroundColor Yellow
            }else{
                Write-Host 'A verified foreign request blocks the shared generation lane. The current campaign remains unchanged.' -ForegroundColor Yellow
            }
            Write-Host ' 4. Inspect / acknowledge the exact prior request without retry'
        }elseif($null -ne $blockingLease){
            Write-Host ('The generation lane remains blocked. Recovery phase: '+[string]$blockingLease.RecoveryPhase+'.') -ForegroundColor Yellow
            Write-Host ([string]$blockingLease.RecoveryReason)
            Write-Host 'Acknowledgement is unavailable until the exact recovery phase is verified.'
            Write-Host ' 4. Recheck recovery state'
        }elseif($outcomeUnknown){
            Write-Host 'Campaign is paused with an unknown outcome, but no matching global lease identity is available.' -ForegroundColor Red
            Write-Host 'No acknowledgement phrase is available without exact global identity.'
            Write-Host ' 4. Recheck campaign recovery state'
        }else{
            Write-Host ' 1. Resume Dalen action / dialogue'
            Write-Host ' 2. Review pending state proposals'
            Write-Host ' 3. Rebuild derived state projection'
        }
        Write-Host ' 0 or /back. Return to RPG menu'
        $choice=Read-Host 'Campaign controls'
        if($choice -ceq '0' -or $choice -ceq '/back'){return 'Back'}
        switch($choice){
            '1' {if($outcomeUnknown -or $null -ne $blockingLease){Write-Host 'Resume is unavailable while recovery blocks the lane.' -ForegroundColor Yellow;continue};return 'Resume'}
            '2' {if($outcomeUnknown -or $null -ne $blockingLease){Write-Host 'Proposal review is unavailable until the lane is clear.' -ForegroundColor Yellow;continue};Review-Qwen36RpgPendingProposals -CampaignId $CampaignId -BasePath $BasePath}
            '3' {if($outcomeUnknown -or $null -ne $blockingLease){Write-Host 'Projection rebuild is unavailable until the lane is clear.' -ForegroundColor Yellow;continue};[void](Save-Qwen36RpgCampaignProjection -CampaignId $CampaignId -BasePath $BasePath);Write-Host 'Projection rebuilt from append-only events.' -ForegroundColor Green}
            '4' {
                try{
                    $blockingLease=Get-Qwen36UnresolvedLeaseDisplay -BasePath $BasePath
                    $identityAvailable=($null -ne $blockingLease -and $null -ne $blockingLease.PSObject.Properties['IdentityAvailable'] -and [bool]$blockingLease.IdentityAvailable)
                    if(-not $identityAvailable){Write-Host 'Recovery has no verified identity. No acknowledgement phrase was requested.' -ForegroundColor Yellow;continue}
                    if([string]$blockingLease.RecoveryPhase -ceq 'GlobalNoRetryPersistedAwaitingFinalization'){Write-Host 'Phase B is already durable. No second acknowledgement phrase will be requested.' -ForegroundColor Yellow;continue}
                    if([string]$blockingLease.Status -cne 'OutcomeUnknown' -or [string]$blockingLease.RecoveryPhase -cne 'UnknownReconciledAwaitingNoRetry' -or -not [bool]$blockingLease.RecoveryVerified){Write-Host 'The verified Phase A gate is not satisfied. No phrase was requested.' -ForegroundColor Yellow;continue}
                    $requestId=[string]$blockingLease.RequestId
                    $conversationId=[string]$blockingLease.ConversationId
                    if($requestId -notmatch '^[0-9a-fA-F]{32}$' -or $conversationId -notmatch '^[0-9a-fA-F]{32}$'){throw 'Verified Phase A result lacks exact request/conversation identity.'}
                    $campaign=Get-Qwen36RpgCampaign -CampaignId $CampaignId -BasePath $BasePath
                    $sameCampaign=([string]$campaign.Metadata.ConversationId -ceq $conversationId -and $outcomeUnknown -and $campaignRequestId -ceq $requestId)
                    if($sameCampaign){
                        $conversation=Get-Qwen36Conversation -ConversationId $conversationId -BasePath $BasePath
                        if((Assert-Qwen36RpgUnknownOutcomeRequestIdentity -Campaign $campaign -Conversation $conversation -BasePath $BasePath) -cne $requestId){throw 'Campaign/global RequestId mismatch.'}
                    }else{
                        Write-Host 'The verified prior request belongs to another conversation; the current campaign will not be modified.' -ForegroundColor Yellow
                        $selected=Read-Host 'Type the exact blocking RequestId to select it for no-retry acknowledgement'
                        if($selected -cne $requestId){throw 'Selected RequestId did not match.'}
                    }
                    $phrase=Read-Host 'Type exactly: I ACKNOWLEDGE THE PRIOR REQUEST OUTCOME IS UNKNOWN AND WILL NOT RETRY IT'
                    $latest=Get-Qwen36UnresolvedLeaseDisplay -BasePath $BasePath
                    $latestIdentity=($null -ne $latest -and $null -ne $latest.PSObject.Properties['IdentityAvailable'] -and [bool]$latest.IdentityAvailable)
                    if(-not $latestIdentity -or [string]$latest.Status -cne 'OutcomeUnknown' -or [string]$latest.RecoveryPhase -cne 'UnknownReconciledAwaitingNoRetry' -or -not [bool]$latest.RecoveryVerified -or [string]$latest.RequestId -cne $requestId -or [string]$latest.ConversationId -cne $conversationId){throw 'The exact verified blocker changed during acknowledgement entry; no resolver call was made.'}
                    Resolve-Qwen36ConversationUnknownOutcome -ConversationId $conversationId -ExpectedRequestId $requestId -Confirmation $phrase -BasePath $BasePath
                    if($sameCampaign){
                        $campaignAfter=Get-Qwen36RpgCampaign -CampaignId $CampaignId -BasePath $BasePath
                        if([string]$campaignAfter.Projection.Status -cne 'Active'){throw 'Matching campaign finalization is not durable; Dalen remains blocked.'}
                        Write-Host 'The exact campaign turn was acknowledged without retry.' -ForegroundColor Yellow
                        return 'Resume'
                    }
                    Write-Host 'The foreign prior request was finalized without retry. The current campaign was not modified.' -ForegroundColor Yellow
                    return 'Back'
                }catch{Write-Host ('Recovery action failed: '+$_.Exception.Message) -ForegroundColor Red}
            }
            default {Write-Host 'Only a verified no-retry recovery route or return-to-menu is available.' -ForegroundColor Yellow}
        }
    }
}

function Invoke-Qwen36RpgCampaignConsole {
    param([Parameter(Mandatory=$true)][string]$CampaignId,[Parameter(Mandatory=$true)][string]$StatePath,[Parameter(Mandatory=$true)]$Runtime,[string]$BasePath='')
    $campaign=Get-Qwen36RpgCampaign -CampaignId $CampaignId -BasePath $BasePath
    $storedContextTokens=Get-Qwen36RpgField -Object $campaign.ExecutionProvenance -Name 'ContextTokens' -Default (Get-Qwen36RpgField -Object $campaign.Metadata -Name 'ContextTokens' -Default 0)
    if([int]$storedContextTokens -ne [int]$Runtime.ContextTokens){throw 'Campaign context does not match the live Qwen startup context. Open a matching campaign or restart using the campaign profile.'}
    while($true){
        $campaign=Get-Qwen36RpgCampaign -CampaignId $CampaignId -BasePath $BasePath
        Show-Qwen36RpgCampaignState -Campaign $campaign
        $blockingLease=Get-Qwen36UnresolvedLeaseDisplay -BasePath $BasePath
        if($null -ne $blockingLease -and [string]$campaign.Projection.Status -cne 'OutcomeUnknown'){
            $identityAvailable=($null -ne $blockingLease.PSObject.Properties['IdentityAvailable'] -and [bool]$blockingLease.IdentityAvailable)
            if($identityAvailable){Write-Host ('Generation is blocked by a verified prior request in phase '+[string]$blockingLease.RecoveryPhase+'.') -ForegroundColor Yellow}
            else{Write-Host ('Generation is blocked or busy. Recovery phase: '+[string]$blockingLease.RecoveryPhase+'. '+[string]$blockingLease.RecoveryReason) -ForegroundColor Yellow;Write-Host 'No request identity is available; no acknowledgement prompt will be shown.'}
            $controlResult=Invoke-Qwen36RpgCampaignControls -CampaignId $CampaignId -BasePath $BasePath
            if($controlResult -ceq 'Back'){return}
            continue
        }
        if([string]$campaign.Projection.Status -ceq 'OutcomeUnknown'){
            Write-Host 'Campaign actions are blocked. Acknowledge the unknown outcome without retry before continuing.' -ForegroundColor Yellow
            $controlResult=Invoke-Qwen36RpgCampaignControls -CampaignId $CampaignId -BasePath $BasePath
            if($controlResult -ceq 'Back'){return}
            continue
        }
        Write-Host ''
        Write-Host ('Context profile: '+[int]$Runtime.ContextTokens+' tokens | RPG visible-response floor: 8192 tokens') -ForegroundColor DarkGray
        $inputText=Read-Host 'Dalen action / dialogue (/menu controls; /back or 0 returns)'
        $inputKind=Get-Qwen36RpgConsoleInputKind -InputText $inputText
        if($inputKind -ceq 'Back'){return}
        if($inputKind -ceq 'Empty'){continue}
        if($inputKind -ceq 'Menu'){
            $controlResult=Invoke-Qwen36RpgCampaignControls -CampaignId $CampaignId -BasePath $BasePath
            if($controlResult -ceq 'Back'){return}
            continue
        }
        if([string]$campaign.Projection.Status -cne 'Active'){
            Write-Host ('Campaign is '+[string]$campaign.Projection.Status+'. No player action was dispatched. Use /menu to review campaign controls or acknowledge an unknown outcome.') -ForegroundColor Yellow
            continue
        }
        try{
            $progressWatch=[System.Diagnostics.Stopwatch]::StartNew()
            $progressCallback={
                param($progressState)
                $presentation=Get-Qwen36InteractiveProgressPresentation -ProgressState $progressState -ElapsedSeconds $progressWatch.Elapsed.TotalSeconds
                if($presentation.HasPercent){Write-Progress -Activity 'Qwen RPG turn' -Status $presentation.Status -PercentComplete $presentation.PercentComplete}
                else{Write-Progress -Activity 'Qwen RPG turn' -Status $presentation.Status}
            }
            & $progressCallback ([pscustomobject]@{Stage='Preparing RPG context';ElapsedSeconds=0;GeneratedCharacters=0})
            $result=Invoke-Qwen36RpgTurn -CampaignId $CampaignId -PlayerText $inputText -StatePath $StatePath -ApiBaseUri ([string]$Runtime.ApiBaseUri) -ApiModelId ([string]$Runtime.ApiModelId) -BasePath $BasePath -ProgressCallback $progressCallback
            Write-Progress -Activity 'Qwen RPG turn' -Completed
            Write-Host ''
            Write-Host $result.Narration -ForegroundColor Green
            Write-Host ('[Turn '+$result.TurnNumber+' | input '+$result.InputTokens+' | completion cap effective/requested '+$result.ContextBudget.EffectiveOutputTokens+'/'+$result.ContextBudget.RequestedOutputTokens+' | '+(Get-Qwen36RpgCompletionUsageLabel -OutputTokens $result.OutputTokens)+' | thinking budget '+$result.ContextBudget.ThinkingBudgetTokens+' | visible-response allowance '+$result.ContextBudget.VisibleResponseAllowanceTokens+' | template reserve 384 | safety margin 192 | elapsed '+([TimeSpan]::FromSeconds([double]$result.ElapsedSeconds).ToString('c'))+' | context '+$result.ContextTokens+' ('+$result.ContextProfileId+')]') -ForegroundColor DarkGray
            if(@($result.Proposals).Count -gt 0){Write-Host ('State proposals returned: '+@($result.Proposals).Count+'; none are applied automatically.') -ForegroundColor Yellow}
        }catch{
            Write-Progress -Activity 'Qwen RPG turn' -Completed
            Write-Host ('RPG turn stopped: '+$_.Exception.Message) -ForegroundColor Red
        }
    }
}

function Start-Qwen36RpgConsole {
    param([Parameter(Mandatory=$true)][string]$StatePath,[string]$BasePath='')
    $runtime=Assert-Qwen36InteractiveRuntime -StatePath $StatePath
    Write-Host ''
    Write-Host 'QWEN3.6 RPG DEMONSTRATOR' -ForegroundColor Cyan
    Write-Host 'Shared append-only campaign state | Qwen turn adapter | Dalen remains user-controlled'
    if([int]$runtime.ContextTokens -eq 4096){Write-Host '4K is a technical fallback only; it cannot satisfy the RPG 8K visible-response floor.' -ForegroundColor Yellow}
    elseif([int]$runtime.ContextTokens -eq 16384){Write-Host '16K is a constrained profile; complex RPG target is 128K. Target qualification is performed separately by the Project Owner.' -ForegroundColor Yellow}
    elseif([int]$runtime.ContextTokens -eq 131072){Write-Host '128K complex-RPG target selected; target qualification is the Project Owner offline task.' -ForegroundColor Yellow}
    else{Write-Host 'Selected context profile is an intermediate candidate; target qualification is the Project Owner offline task.' -ForegroundColor Yellow}
    while($true){
        Write-Host ''
        Write-Host ' 1. New campaign'
        Write-Host ' 2. Open saved campaign'
        Write-Host ' 3. List campaigns'
        Write-Host ' 0. Return'
        $choice=Read-Host 'Select'
        switch($choice){
            '1' {
                $name=Read-Host 'Campaign name'
                if([string]::IsNullOrWhiteSpace($name)){continue}
                try{
                    $conversation=New-Qwen36Conversation -BasePath $BasePath -ContextTokens ([int]$runtime.ContextTokens) -SystemPrompt 'Qwen3.6 RPG conversation archive. The append-only campaign ledger is authoritative; this transcript is an audit record.'
                    $campaign=New-Qwen36RpgCampaign -CampaignName $name -ConversationId ([string]$conversation.Metadata.ConversationId) -ContextTokens ([int]$runtime.ContextTokens) -BasePath $BasePath
                    Write-Host ('Created campaign '+$campaign.Metadata.CampaignId) -ForegroundColor Green
                    Invoke-Qwen36RpgCampaignConsole -CampaignId ([string]$campaign.Metadata.CampaignId) -StatePath $StatePath -Runtime $runtime -BasePath $BasePath
                }catch{Write-Host ('Campaign creation/open failed: '+$_.Exception.Message) -ForegroundColor Red;[void](Read-Host 'Press Enter')}
            }
            '2' {
                $items=@(Get-Qwen36RpgCampaignList -BasePath $BasePath)
                if($items.Count -eq 0){Write-Host 'No saved campaigns.' -ForegroundColor Yellow;continue}
                foreach($item in $items){Write-Host ('{0} | {1} | turns {2} | {3}' -f $item.CampaignId,$item.CampaignName,$item.TurnNumber,$item.Status)}
                $id=Read-Host 'Campaign ID'
                try{Invoke-Qwen36RpgCampaignConsole -CampaignId $id -StatePath $StatePath -Runtime $runtime -BasePath $BasePath}catch{Write-Host $_.Exception.Message -ForegroundColor Red;[void](Read-Host 'Press Enter')}
            }
            '3' {
                foreach($item in @(Get-Qwen36RpgCampaignList -BasePath $BasePath)){Write-Host ('{0} | {1} | turns {2} | context {3} | {4}' -f $item.CampaignId,$item.CampaignName,$item.TurnNumber,$item.ContextTokens,$item.Status)}
                [void](Read-Host 'Press Enter')
            }
            '0' {return}
            default {Write-Host 'Invalid selection.' -ForegroundColor Yellow}
        }
    }
}
){throw 'Conversation has no valid exact RequestId for campaign acknowledgement.'}
    $conversationId=[string]$Campaign.Metadata.ConversationId
    if([string]$Conversation.Metadata.ConversationId -cne $conversationId){
        throw 'Campaign and conversation canonical ConversationIds differ.'
    }
    $unknownEvents=@($Campaign.Events|Where-Object{
        $_.EventType -eq 'CampaignTurnOutcomeUnknown' -and [string]$_.Data.RequestId -ceq $requestId
    })
    if($unknownEvents.Count -ne 1){throw 'Campaign must contain exactly one unknown-outcome event for the current exact RequestId.'}
    $unknown=$unknownEvents[0].Data
    if([string]$unknown.ConversationId -cne $conversationId){
        throw 'Campaign unknown-outcome event does not identify the campaign ConversationId.'
    }
    $noReplay=$unknown.PSObject.Properties['NoReplay']
    if($null -eq $noReplay -or $noReplay.Value -isnot [bool] -or -not [bool]$noReplay.Value){
        throw 'Campaign unknown-outcome event must carry an actual Boolean NoReplay=true.'
    }
    $identityEvidence=Get-Qwen36UnknownOutcomeIdentityEvidence -RequestId $requestId -ConversationId $conversationId -BasePath $BasePath
    if($null -eq $identityEvidence -or $null -eq $identityEvidence.Lease -or $null -eq $identityEvidence.LeaseEvents){
        throw 'The exact archived lease and journal evidence is unavailable for campaign acknowledgement.'
    }
    $archivedIdentity=New-Qwen36RpgCampaignLeaseIdentityRecord -Lease $identityEvidence.Lease -RequestId $requestId -ConversationId $conversationId -LeaseEvents $identityEvidence.LeaseEvents
    if(-not (Test-Qwen36RpgCampaignLeaseIdentityMatches -Actual $unknown.LeaseIdentity -Expected $archivedIdentity)){
        throw 'Campaign unknown-outcome event does not match the exact archived eight-field lease identity.'
    }
    $requestLink=Assert-Qwen36RpgCampaignRequestLink -Campaign $Campaign -ConversationId $conversationId -RequestId $requestId
    if([string]$unknown.TurnId -cne [string]$requestLink.TurnId -or
       [string]$unknown.PlayerTurnEventId -cne [string]$requestLink.PlayerTurnEventId){
        throw 'Campaign unknown-outcome event does not match the exact validated RequestId-to-turn/player-event link.'
    }
    $conversationStatus=[string]$Conversation.Metadata.Status
    if($conversationStatus -ceq 'OutcomeUnknown'){return $requestId}
    if($conversationStatus -ceq 'Active'){
        $acknowledged=@($Conversation.Events|Where-Object{
            $_.EventType -eq 'RequestOutcomeUnknownAcknowledged' -and [string]$_.Data.RequestId -ceq $requestId
        })
        if($acknowledged.Count -eq 1){
            $noRetry=$acknowledged[0].Data.PSObject.Properties['NoRetry']
            if($null -ne $noRetry -and $noRetry.Value -is [bool] -and [bool]$noRetry.Value){return $requestId}
        }
    }
    throw ('Conversation status '+$conversationStatus+' is not a matching unresolved or acknowledged request state.')
}


function Assert-Qwen36RpgCampaignDiscoveryMetadata {
    param([Parameter(Mandatory=$true)]$Metadata,[Parameter(Mandatory=$true)][string]$DirectoryName)
    if($null -eq $Metadata -or $null -eq $Metadata.PSObject.Properties['SchemaVersion'] -or
       $null -eq $Metadata.PSObject.Properties['CampaignId'] -or
       $null -eq $Metadata.PSObject.Properties['ConversationId']){
        throw ('Cannot prove RPG campaign identity because required metadata fields are missing: '+$DirectoryName)
    }
    if([int]$Metadata.SchemaVersion -ne 1 -or [string]$Metadata.CampaignId -cne $DirectoryName){
        throw ('Cannot prove RPG campaign identity because schema or CampaignId is invalid: '+$DirectoryName)
    }
    $conversationId=[string]$Metadata.ConversationId
    if([string]::IsNullOrWhiteSpace($conversationId) -or $conversationId -notmatch '^[0-9a-fA-F]{32}$'){
        throw ('Cannot prove RPG campaign identity because ConversationId is missing or malformed: '+$DirectoryName)
    }
}

function Assert-Qwen36RpgCampaignRequestLink {
    param([Parameter(Mandatory=$true)]$Campaign,[Parameter(Mandatory=$true)][string]$ConversationId,[Parameter(Mandatory=$true)][string]$RequestId)
    $links=@($Campaign.Events|Where-Object{
        $_.EventType -eq 'CampaignTurnRequestLinked' -and [string]$_.Data.RequestId -ceq $RequestId
    })
    if($links.Count -ne 1){
        throw ('RPG campaign requires exactly one CampaignTurnRequestLinked event for RequestId '+$RequestId+'; found '+$links.Count+'.')
    }
    $link=$links[0].Data
    $turnId=[string]$link.TurnId
    $playerTurnEventId=[string]$link.PlayerTurnEventId
    $contextPacketSha256=[string]$link.ContextPacketSha256
    if([string]$link.ConversationId -cne $ConversationId -or
       [string]::IsNullOrWhiteSpace($turnId) -or $turnId -notmatch '^[0-9a-fA-F]{32}$' -or
       [string]::IsNullOrWhiteSpace($playerTurnEventId) -or $playerTurnEventId -notmatch '^[0-9a-fA-F]{32}$' -or
       $contextPacketSha256 -notmatch '^[0-9a-fA-F]{64}$'){
        throw 'The unique RPG campaign request link has malformed or contradictory ConversationId, TurnId, PlayerTurnEventId or context digest identity.'
    }
    $players=@($Campaign.Events|Where-Object{
        $_.EventType -eq 'PlayerTurnPrepared' -and [string]$_.EventId -ceq $playerTurnEventId -and [string]$_.Data.TurnId -ceq $turnId
    })
    if($players.Count -ne 1){throw 'RPG campaign request link must resolve to exactly one matching PlayerTurnPrepared event.'}
    $packets=@($Campaign.Events|Where-Object{
        $_.EventType -eq 'RpgContextPacketPrepared' -and [string]$_.Data.TurnId -ceq $turnId
    })
    if($packets.Count -ne 1){
        throw ('RPG campaign request link requires exactly one RpgContextPacketPrepared event for TurnId '+$turnId+'; found '+$packets.Count+'.')
    }
    $packetSha256=[string]$packets[0].Data.PacketSha256
    if($packetSha256 -notmatch '^[0-9a-fA-F]{64}$' -or $packetSha256 -cne $contextPacketSha256){
        throw 'RPG campaign request-link context digest does not match its exact RpgContextPacketPrepared event.'
    }
    return [pscustomobject]@{
        TurnId=$turnId;PlayerTurnEventId=$playerTurnEventId;ContextPacketSha256=$contextPacketSha256
        LinkEvent=$links[0];PlayerTurnEvent=$players[0];ContextPacketEvent=$packets[0]
    }
}

function New-Qwen36RpgCampaignLeaseIdentityRecord {
    param(
        [Parameter(Mandatory=$true)]$Lease,
        [Parameter(Mandatory=$true)][string]$RequestId,
        [Parameter(Mandatory=$true)][string]$ConversationId,
        [object[]]$LeaseEvents=$null
    )
    if($null -eq $Lease){throw 'RPG unknown outcome has no exact lease identity object.'}
    $required=@('RequestId','ConversationId','LeaseId','DispatchId','OwnerPid','OwnerThreadId','OwnerProcessStartTimeUtc','PayloadSha256')
    foreach($field in $required){
        if($null -eq $Lease.PSObject.Properties[$field]){
            throw ('RPG campaign lease identity is missing required field '+$field+'.')
        }
    }
    $statusProperty=$Lease.PSObject.Properties['Status']
    if($null -ne $statusProperty -and [string]$statusProperty.Value -cnotin @('OutcomeUnknown','OutcomeUnknownAcknowledgementPending')){
        throw 'RPG campaign lease identity does not represent an exact unknown-outcome lease.'
    }
    $leaseRequestId=[string]$Lease.RequestId
    $leaseConversationId=[string]$Lease.ConversationId
    $leaseId=[string]$Lease.LeaseId
    $dispatchId=[string]$Lease.DispatchId
    $payloadSha256=[string]$Lease.PayloadSha256
    $ownerProcessStartTimeUtc=[string]$Lease.OwnerProcessStartTimeUtc
    $ownerPid=0
    $ownerThreadId=0
    try{
        $ownerPid=[int]$Lease.OwnerPid
        $ownerThreadId=[int]$Lease.OwnerThreadId
    }catch{
        throw 'RPG campaign lease owner PID/thread identity is malformed.'
    }
    if($leaseRequestId -cne $RequestId -or $leaseConversationId -cne $ConversationId){
        throw 'RPG campaign lease identity does not match the exact RequestId/ConversationId.'
    }
    if($leaseRequestId -notmatch '^[0-9a-fA-F]{32}$' -or
       $leaseConversationId -notmatch '^[0-9a-fA-F]{32}$' -or
       $leaseId -notmatch '^[0-9a-fA-F]{32}$' -or
       $dispatchId -notmatch '^[0-9a-fA-F]{32}$' -or
       $payloadSha256 -notmatch '^[0-9a-fA-F]{64}$'){
        throw 'RPG campaign lease identity contains a malformed GUID or payload SHA256.'
    }
    if($ownerPid -le 0 -or $ownerThreadId -le 0){
        throw 'RPG campaign lease owner PID/thread identity must be positive.'
    }
    if([string]::IsNullOrWhiteSpace($ownerProcessStartTimeUtc)){
        throw 'RPG campaign lease identity is missing its owner process-start timestamp.'
    }
    try{
        [void][DateTime]::Parse($ownerProcessStartTimeUtc,[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::RoundtripKind)
    }catch{
        throw 'RPG campaign lease owner process-start timestamp is invalid.'
    }
    if($null -ne $LeaseEvents){
        $requestEvents=@($LeaseEvents|Where-Object{
            $rid=''
            if($null -ne $_.Data -and $null -ne $_.Data.PSObject.Properties['RequestId']){$rid=[string]$_.Data.RequestId}
            $rid -ceq $RequestId
        })
        $acquired=@($requestEvents|Where-Object{$_.EventType -eq 'InteractiveLeaseAcquired'})
        $dispatched=@($requestEvents|Where-Object{$_.EventType -eq 'InteractiveDispatchStarted'})
        if($acquired.Count -ne 1 -or $dispatched.Count -ne 1){
            throw 'RPG campaign identity requires exactly one request-scoped lease acquisition and dispatch journal record.'
        }
        $acquiredData=$acquired[0].Data
        foreach($field in @('RequestId','ConversationId','LeaseId','OwnerPid','OwnerThreadId','OwnerProcessStartTimeUtc','PayloadSha256')){
            $property=$acquiredData.PSObject.Properties[$field]
            if($null -eq $property -or [string]$property.Value -cne [string]$Lease.$field){
                throw ('RPG archived lease identity contradicts the durable InteractiveLeaseAcquired field '+$field+'.')
            }
        }
        $dispatchData=$dispatched[0].Data
        foreach($field in @('RequestId','ConversationId','DispatchId','PayloadSha256')){
            $property=$dispatchData.PSObject.Properties[$field]
            if($null -eq $property -or [string]$property.Value -cne [string]$Lease.$field){
                throw ('RPG archived lease identity contradicts the durable InteractiveDispatchStarted field '+$field+'.')
            }
        }
        if([string]$dispatchData.Route -cne '/v1/chat/completions' -or
           [int]$dispatched[0].Sequence -le [int]$acquired[0].Sequence){
            throw 'RPG archived dispatch identity is not the exact ordered chat-completion dispatch after acquisition.'
        }
    }
    return [pscustomobject][ordered]@{
        RequestId=$leaseRequestId
        ConversationId=$leaseConversationId
        LeaseId=$leaseId
        DispatchId=$dispatchId
        OwnerPid=$ownerPid
        OwnerThreadId=$ownerThreadId
        OwnerProcessStartTimeUtc=$ownerProcessStartTimeUtc
        PayloadSha256=$payloadSha256
    }
}

function Test-Qwen36RpgCampaignLeaseIdentityMatches {
    param([Parameter(Mandatory=$true)]$Actual,[Parameter(Mandatory=$true)]$Expected)
    foreach($field in @('RequestId','ConversationId','LeaseId','DispatchId','OwnerPid','OwnerThreadId','OwnerProcessStartTimeUtc','PayloadSha256')){
        $actualProperty=$Actual.PSObject.Properties[$field]
        $expectedProperty=$Expected.PSObject.Properties[$field]
        if($null -eq $actualProperty -or $null -eq $expectedProperty){return $false}
        if(-not [string]::Equals([string]$actualProperty.Value,[string]$expectedProperty.Value,[System.StringComparison]::Ordinal)){return $false}
    }
    return $true
}

function Resolve-Qwen36RpgCampaignPreDispatchRejection {
    param(
        [Parameter(Mandatory=$true)][string]$ConversationId,
        [Parameter(Mandatory=$true)][string]$RequestId,
        [Parameter(Mandatory=$true)]$Lease,
        [Parameter(Mandatory=$true)][object[]]$LeaseEvents,
        [Parameter(Mandatory=$true)][string]$Reason,
        [string]$BasePath=''
    )
    if($RequestId -notmatch '^[0-9a-fA-F]{32}$' -or $ConversationId -notmatch '^[0-9a-fA-F]{32}$'){
        throw 'Pre-dispatch campaign reconciliation requires exact GUID RequestId and ConversationId.'
    }
    if([string]$Lease.Status -cne 'Acquired' -or
       [string]$Lease.RequestId -cne $RequestId -or [string]$Lease.ConversationId -cne $ConversationId){
        throw 'Pre-dispatch campaign reconciliation lease is not the exact acquired RequestId/ConversationId.'
    }
    # Validate the legacy admission identity and durable pre-dispatch transition
    # before campaign lookup. These fields exist in both the original five-field
    # lease protocol and the modern protocol; owner thread/process identity does not.
    $leaseId=[string]$Lease.LeaseId
    $payloadSha256=[string]$Lease.PayloadSha256
    $ownerPid=0
    try{$ownerPid=[int]$Lease.OwnerPid}catch{
        throw 'Pre-dispatch campaign lease owner PID identity is malformed.'
    }
    if($leaseId -notmatch '^[0-9a-fA-F]{32}$' -or $payloadSha256 -notmatch '^[0-9a-fA-F]{64}$' -or $ownerPid -le 0){
        throw 'Pre-dispatch campaign lease legacy identity is incomplete or malformed.'
    }
    $requestEvents=@($LeaseEvents|Where-Object{
        $rid='';if($null -ne $_.Data -and $null -ne $_.Data.PSObject.Properties['RequestId']){$rid=[string]$_.Data.RequestId}
        $rid -ceq $RequestId
    })
    $acquired=@($requestEvents|Where-Object{$_.EventType -eq 'InteractiveLeaseAcquired'})
    $dispatch=@($requestEvents|Where-Object{$_.EventType -eq 'InteractiveDispatchStarted'})
    $bytes=@($requestEvents|Where-Object{$_.EventType -eq 'InteractiveRequestBytesCommitted'})
    $globalRejected=@($requestEvents|Where-Object{$_.EventType -eq 'LeaseRejectedBeforeDispatch'})
    if($acquired.Count -ne 1 -or $dispatch.Count -ne 0 -or $bytes.Count -ne 0 -or $globalRejected.Count -ne 1 -or
       [int]$globalRejected[0].Sequence -le [int]$acquired[0].Sequence){
        throw 'Pre-dispatch campaign rejection requires one ordered acquisition/rejection pair, with no dispatch or request bytes.'
    }
    $acquiredData=$acquired[0].Data
    foreach($field in @('RequestId','ConversationId','LeaseId','OwnerPid','PayloadSha256')){
        $property=$acquiredData.PSObject.Properties[$field]
        if($null -eq $property -or [string]$property.Value -cne [string]$Lease.$field){
            throw ('Pre-dispatch campaign lease contradicts legacy InteractiveLeaseAcquired field '+$field+'.')
        }
    }
    $rejectData=$globalRejected[0].Data
    if([string]$rejectData.LeaseId -cne $leaseId -or
       [string]$rejectData.RequestId -cne $RequestId -or
       [string]$rejectData.ConversationId -cne $ConversationId){
        throw 'Global pre-dispatch rejection does not match the exact acquired lease identity.'
    }
    $root=Get-Qwen36RpgCampaignRoot -BasePath $BasePath
    if(-not(Test-Path -LiteralPath $root -PathType Container)){
        return [pscustomobject]@{Status='NoLinkedCampaign';CampaignId='';RequestId=$RequestId}
    }
    $matches=New-Object System.Collections.ArrayList
    foreach($directory in @(Get-ChildItem -LiteralPath $root -Directory)){
        $metadataPath=Join-Path $directory.FullName 'campaign.json'
        if(-not(Test-Path -LiteralPath $metadataPath -PathType Leaf)){throw ('Cannot prove pre-dispatch campaign linkage because metadata is missing: '+$directory.Name)}
        try{$metadata=Get-Content -LiteralPath $metadataPath -Raw -Encoding UTF8|ConvertFrom-Json -ErrorAction Stop}
        catch{throw ('Cannot prove pre-dispatch campaign linkage because metadata is corrupt ('+$directory.Name+'): '+$_.Exception.Message)}
        Assert-Qwen36RpgCampaignDiscoveryMetadata -Metadata $metadata -DirectoryName $directory.Name
        if([string]$metadata.ConversationId -ceq $ConversationId){[void]$matches.Add([string]$directory.Name)}
    }
    if($matches.Count -eq 0){return [pscustomobject]@{Status='NoLinkedCampaign';CampaignId='';RequestId=$RequestId}}
    if($matches.Count -ne 1){throw 'ConversationId maps to multiple RPG campaigns during pre-dispatch recovery.'}
    $campaignId=[string]$matches[0]
    $campaign=Get-Qwen36RpgCampaign -CampaignId $campaignId -BasePath $BasePath
    if([string]$campaign.Metadata.ConversationId -cne $ConversationId){throw 'Campaign ConversationId changed during pre-dispatch reconciliation.'}
    if([string]$campaign.Projection.Status -cne 'Active'){throw 'Pre-dispatch rejection cannot modify a non-Active campaign.'}
    $requestLink=Assert-Qwen36RpgCampaignRequestLink -Campaign $campaign -ConversationId $ConversationId -RequestId $RequestId
    $turnId=[string]$requestLink.TurnId
    $playerTurnEventId=[string]$requestLink.PlayerTurnEventId
    $contextPacketSha256=[string]$requestLink.ContextPacketSha256

    # A linked campaign requires the complete modern owner identity. Defer this
    # requirement until unique campaign and exact request/turn/player-event linkage
    # are proven so campaignless legacy recovery remains compatible.
    foreach($field in @('OwnerThreadId','OwnerProcessStartTimeUtc')){
        if($null -eq $Lease.PSObject.Properties[$field]){
            throw ('Linked RPG campaign pre-dispatch lease identity is missing required field '+$field+'.')
        }
    }
    $ownerThreadId=0
    try{$ownerThreadId=[int]$Lease.OwnerThreadId}catch{
        throw 'Linked RPG campaign pre-dispatch lease owner thread identity is malformed.'
    }
    $ownerProcessStartTimeUtc=[string]$Lease.OwnerProcessStartTimeUtc
    if($ownerThreadId -le 0 -or [string]::IsNullOrWhiteSpace($ownerProcessStartTimeUtc)){
        throw 'Linked RPG campaign pre-dispatch lease modern owner identity is incomplete or malformed.'
    }
    try{[void][DateTime]::Parse($ownerProcessStartTimeUtc,[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::RoundtripKind)}
    catch{throw 'Linked RPG campaign pre-dispatch lease process-start timestamp is invalid.'}
    foreach($field in @('RequestId','ConversationId','LeaseId','OwnerPid','OwnerThreadId','OwnerProcessStartTimeUtc','PayloadSha256')){
        $property=$acquiredData.PSObject.Properties[$field]
        if($null -eq $property -or [string]$property.Value -cne [string]$Lease.$field){
            throw ('Linked RPG campaign pre-dispatch lease contradicts InteractiveLeaseAcquired field '+$field+'.')
        }
    }

    $conversation=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
    $conversationRejected=@($conversation.Events|Where-Object{
        $_.EventType -eq 'RequestRejectedBeforeDispatch' -and [string]$_.Data.RequestId -ceq $RequestId
    })
    $conversationTerminal=@($conversation.Events|Where-Object{
        $_.EventType -in @('RequestOutcomeUnknown','RequestResponseReceived','RequestTerminalFailure') -and [string]$_.Data.RequestId -ceq $RequestId
    })
    $statusHistory=Get-Qwen36ConversationRequestStatusHistory -Conversation $conversation -RequestId $RequestId
    $conversationNoRetry=$conversationRejected[0].Data.PSObject.Properties['NoAutomaticRetry']
    $prepared=@($conversation.Events|Where-Object{$_.EventType -eq 'RequestPrepared' -and [string]$_.Data.RequestId -ceq $RequestId})
    if($conversationRejected.Count -ne 1 -or $conversationTerminal.Count -ne 0 -or
       $null -eq $conversationNoRetry -or $conversationNoRetry.Value -isnot [bool] -or -not [bool]$conversationNoRetry.Value -or
       [string]$conversation.Metadata.Status -cne 'Active' -or [string]$conversation.Metadata.LastRequestId -cne $RequestId -or
       $statusHistory.ActiveEvents.Count -ne 1 -or $statusHistory.RequestPendingEvents.Count -gt 1 -or
       $prepared.Count -ne $statusHistory.RequestPendingEvents.Count -or
       [int]$conversationRejected[0].Sequence -ge [int]$statusHistory.ActiveEvents[0].Sequence){
        throw 'Conversation pre-dispatch rejection and Active status are not durable for the exact request.'
    }
    if($statusHistory.RequestPendingEvents.Count -eq 1 -and
       ([int]$prepared[0].Sequence -ge [int]$statusHistory.RequestPendingEvents[0].Sequence -or
        [int]$statusHistory.RequestPendingEvents[0].Sequence -ge [int]$conversationRejected[0].Sequence)){
        throw 'Prepared request, Pending status, and pre-dispatch rejection chronology is invalid.'
    }
    $completed=@($campaign.Events|Where-Object{$_.EventType -eq 'CampaignTurnCompleted' -and [string]$_.Data.RequestId -ceq $RequestId})
    $unknown=@($campaign.Events|Where-Object{$_.EventType -eq 'CampaignTurnOutcomeUnknown' -and [string]$_.Data.RequestId -ceq $RequestId})
    $rejected=@($campaign.Events|Where-Object{$_.EventType -eq 'CampaignTurnRejected' -and [string]$_.Data.RequestId -ceq $RequestId})
    if($completed.Count -gt 0 -or $unknown.Count -gt 0){throw 'Pre-dispatch recovery conflicts with an already completed or unknown campaign outcome.'}
    if($rejected.Count -gt 1){throw 'Duplicate campaign pre-dispatch rejection events exist for the exact RequestId.'}
    if($rejected.Count -eq 1){
        $existing=$rejected[0].Data
        if([string]$existing.TurnId -cne $turnId -or [string]$existing.PlayerTurnEventId -cne $playerTurnEventId){
            throw 'Existing campaign rejection does not match the exact pre-dispatch turn link.'
        }
        $noRetry=$existing.PSObject.Properties['NoAutomaticRetry']
        if($null -eq $noRetry -or $noRetry.Value -isnot [bool] -or -not [bool]$noRetry.Value){
            throw 'Existing campaign pre-dispatch rejection lacks actual Boolean NoAutomaticRetry=true.'
        }
        return [pscustomobject]@{Status='AlreadyRejectedBeforeDispatch';CampaignId=$campaignId;RequestId=$RequestId;TurnId=$turnId}
    }
    [void](Write-Qwen36RpgCampaignEvent -CampaignId $campaignId -EventType 'CampaignTurnRejected' -Data ([ordered]@{
        RequestId=$RequestId
        ConversationId=$ConversationId
        TurnId=$turnId
        PlayerTurnEventId=$playerTurnEventId
        ContextPacketSha256=$contextPacketSha256
        Reason=$Reason
        NoAutomaticRetry=$true
        GenerationDispatched=$false
        PreDispatchRejected=$true
        DispatchEvidenceCount=0
    }) -OperationId ('campaign-turn-pre-dispatch-rejected-'+$RequestId) -BasePath $BasePath)
    return [pscustomobject]@{Status='RejectedBeforeDispatch';CampaignId=$campaignId;RequestId=$RequestId;TurnId=$turnId;PlayerTurnEventId=$playerTurnEventId}
}

function Resolve-Qwen36RpgCampaignAbandonedLease {
    param([Parameter(Mandatory=$true)][string]$ConversationId,[Parameter(Mandatory=$true)][string]$RequestId,[Parameter(Mandatory=$true)]$Lease,[Parameter(Mandatory=$true)][object[]]$LeaseEvents,[string]$BasePath='')
    if($RequestId -notmatch '^[0-9a-fA-F]{32}$' -or $ConversationId -notmatch '^[0-9a-fA-F]{32}$'){
        throw 'Abandoned campaign reconciliation requires exact GUID RequestId and ConversationId.'
    }
    if($null -eq $Lease.PSObject.Properties['RequestId'] -or
       $null -eq $Lease.PSObject.Properties['ConversationId'] -or
       [string]$Lease.RequestId -cne $RequestId -or [string]$Lease.ConversationId -cne $ConversationId){
        throw 'Abandoned campaign lease does not identify the exact RequestId/ConversationId.'
    }
    $root=Get-Qwen36RpgCampaignRoot -BasePath $BasePath
    if(-not(Test-Path -LiteralPath $root -PathType Container)){
        return [pscustomobject]@{Status='NoLinkedCampaign';CampaignId='';RequestId=$RequestId}
    }
    $matches=New-Object System.Collections.ArrayList
    foreach($directory in @(Get-ChildItem -LiteralPath $root -Directory)){
        $metadataPath=Join-Path $directory.FullName 'campaign.json'
        if(-not(Test-Path -LiteralPath $metadataPath -PathType Leaf)){
            throw ('Cannot prove RPG campaign linkage because campaign metadata is missing: '+$directory.Name)
        }
        try{$metadata=Get-Content -LiteralPath $metadataPath -Raw -Encoding UTF8|ConvertFrom-Json -ErrorAction Stop}
        catch{throw ('Cannot prove RPG campaign linkage because campaign metadata is corrupt ('+$directory.Name+'): '+$_.Exception.Message)}
        Assert-Qwen36RpgCampaignDiscoveryMetadata -Metadata $metadata -DirectoryName $directory.Name
        if([string]$metadata.ConversationId -ceq $ConversationId){[void]$matches.Add([string]$directory.Name)}
    }
    if($matches.Count -eq 0){return [pscustomobject]@{Status='NoLinkedCampaign';CampaignId='';RequestId=$RequestId}}
    if($matches.Count -ne 1){throw ('ConversationId maps to '+$matches.Count+' RPG campaigns; campaign outcome is ambiguous.')}
    $campaignId=[string]$matches[0]
    $campaign=Get-Qwen36RpgCampaign -CampaignId $campaignId -BasePath $BasePath
    if([string]$campaign.Metadata.ConversationId -cne $ConversationId){throw 'RPG campaign ConversationId changed during abandoned-lease reconciliation.'}
    $requestLink=Assert-Qwen36RpgCampaignRequestLink -Campaign $campaign -ConversationId $ConversationId -RequestId $RequestId
    $turnId=[string]$requestLink.TurnId
    $playerTurnEventId=[string]$requestLink.PlayerTurnEventId
    $contextPacketSha256=[string]$requestLink.ContextPacketSha256
    # Only a proven linked campaign requires the complete modern eight-field
    # lease identity and its exact acquisition/dispatch journal evidence.
    $leaseIdentity=New-Qwen36RpgCampaignLeaseIdentityRecord -Lease $Lease -RequestId $RequestId -ConversationId $ConversationId -LeaseEvents $LeaseEvents
    $completed=@($campaign.Events|Where-Object{
        $_.EventType -eq 'CampaignTurnCompleted' -and [string]$_.Data.RequestId -ceq $RequestId
    })
    $rejected=@($campaign.Events|Where-Object{
        $_.EventType -eq 'CampaignTurnRejected' -and [string]$_.Data.TurnId -ceq $turnId
    })
    if($completed.Count -gt 0 -or $rejected.Count -gt 0){
        throw 'RPG campaign already contains a completed or rejected record for the linked turn; unknown-outcome recovery would conflict.'
    }
    $unknown=@($campaign.Events|Where-Object{
        $_.EventType -eq 'CampaignTurnOutcomeUnknown' -and [string]$_.Data.RequestId -ceq $RequestId
    })
    if($unknown.Count -gt 1){throw 'RPG campaign has duplicate unknown-outcome records for the exact RequestId.'}
    if($unknown.Count -eq 1){
        $existingNoReplay=$unknown[0].Data.PSObject.Properties['NoReplay']
        if([string]$unknown[0].Data.TurnId -cne $turnId -or
           [string]$unknown[0].Data.PlayerTurnEventId -cne $playerTurnEventId -or
           [string]$unknown[0].Data.ConversationId -cne $ConversationId -or
           -not (Test-Qwen36RpgCampaignLeaseIdentityMatches -Actual $unknown[0].Data.LeaseIdentity -Expected $leaseIdentity) -or
           $null -eq $existingNoReplay -or $existingNoReplay.Value -isnot [bool] -or -not [bool]$existingNoReplay.Value){
            throw 'Existing CampaignTurnOutcomeUnknown does not match the exact request, turn and eight-field lease identity.'
        }
        return [pscustomobject]@{Status='AlreadyOutcomeUnknown';CampaignId=$campaignId;TurnId=$turnId;PlayerTurnEventId=$playerTurnEventId;RequestId=$RequestId}
    }
    [void](Write-Qwen36RpgCampaignEvent -CampaignId $campaignId -EventType 'CampaignTurnOutcomeUnknown' -Data ([ordered]@{
        TurnId=$turnId
        PlayerTurnEventId=$playerTurnEventId
        RequestId=$RequestId
        ConversationId=$ConversationId
        LeaseIdentity=$leaseIdentity
        Reason='The exact linked generation request entered dispatch and has no durable terminal conversation event. No replay is allowed.'
        NoReplay=$true
        RecoveredFromAbandonedLease=$true
    }) -OperationId ('campaign-turn-unknown-lease-'+$RequestId) -BasePath $BasePath)
    return [pscustomobject]@{Status='OutcomeUnknown';CampaignId=$campaignId;TurnId=$turnId;PlayerTurnEventId=$playerTurnEventId;RequestId=$RequestId}
}

function Complete-Qwen36RpgCampaignUnknownAcknowledgement {
    param([Parameter(Mandatory=$true)][string]$ConversationId,[Parameter(Mandatory=$true)][string]$RequestId,[string]$BasePath='')
    $root=Get-Qwen36RpgCampaignRoot -BasePath $BasePath
    if(-not(Test-Path -LiteralPath $root -PathType Container)){
        return [pscustomobject]@{Status='NoLinkedCampaign';CampaignId='';RequestId=$RequestId}
    }
    $matches=New-Object System.Collections.ArrayList
    foreach($directory in @(Get-ChildItem -LiteralPath $root -Directory)){
        $metadataPath=Join-Path $directory.FullName 'campaign.json'
        if(-not(Test-Path -LiteralPath $metadataPath -PathType Leaf)){throw ('Cannot prove campaign acknowledgement linkage because metadata is missing: '+$directory.Name)}
        try{$metadata=Get-Content -LiteralPath $metadataPath -Raw -Encoding UTF8|ConvertFrom-Json -ErrorAction Stop}
        catch{throw ('Cannot prove campaign acknowledgement linkage because metadata is corrupt ('+$directory.Name+'): '+$_.Exception.Message)}
        if([int]$metadata.SchemaVersion -ne 1 -or [string]$metadata.CampaignId -cne [string]$directory.Name){
            throw ('Cannot prove campaign acknowledgement linkage because metadata identity is invalid: '+$directory.Name)
        }
        if([string]$metadata.ConversationId -ceq $ConversationId){[void]$matches.Add([string]$directory.Name)}
    }
    if($matches.Count -eq 0){return [pscustomobject]@{Status='NoLinkedCampaign';CampaignId='';RequestId=$RequestId}}
    if($matches.Count -ne 1){throw 'ConversationId maps to multiple RPG campaigns during no-retry acknowledgement.'}
    $campaignId=[string]$matches[0]
    $campaign=Get-Qwen36RpgCampaign -CampaignId $campaignId -BasePath $BasePath
    if([string]$campaign.Metadata.ConversationId -cne $ConversationId){throw 'Campaign ConversationId changed during no-retry acknowledgement.'}
    $conversation=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
    $identity=Get-Qwen36UnknownOutcomeIdentityEvidence -RequestId $RequestId -ConversationId $ConversationId -BasePath $BasePath -RequireGlobalAcknowledgement
    if($null -eq $identity.GlobalAcknowledgement -or $null -eq $identity.ConversationAcknowledgement){
        throw 'Campaign reactivation requires both exact durable global and conversation no-retry acknowledgements.'
    }
    $globalNoRetry=$identity.GlobalAcknowledgement.Data.PSObject.Properties['NoRetry']
    $conversationNoRetry=$identity.ConversationAcknowledgement.Data.PSObject.Properties['NoRetry']
    if($null -eq $globalNoRetry -or $globalNoRetry.Value -isnot [bool] -or -not [bool]$globalNoRetry.Value -or
       $null -eq $conversationNoRetry -or $conversationNoRetry.Value -isnot [bool] -or -not [bool]$conversationNoRetry.Value){
        throw 'Both campaign finalization acknowledgements must contain an actual Boolean NoRetry=true.'
    }
    if([string]$conversation.Metadata.LastRequestId -cne $RequestId){
        return [pscustomobject]@{Status='AcknowledgedSuperseded';CampaignId=$campaignId;RequestId=$RequestId}
    }
    if([string]$conversation.Metadata.Status -cne 'Active'){
        throw 'Conversation metadata does not identify the exact acknowledged RequestId as Active; campaign acknowledgement is not applied.'
    }
    $leaseIdentity=New-Qwen36RpgCampaignLeaseIdentityRecord -Lease $identity.Lease -RequestId $RequestId -ConversationId $ConversationId -LeaseEvents $identity.LeaseEvents
    $statusHistory=Get-Qwen36ConversationRequestStatusHistory -Conversation $conversation -RequestId $RequestId
    $pendingEvents=@($statusHistory.RequestPendingEvents)
    $outcomeUnknownEvents=@($statusHistory.Events|Where-Object{[string]$_.Data.Status -ceq 'OutcomeUnknown'})
    $activeEvents=@($statusHistory.ActiveEvents)
    if($statusHistory.Events.Count -ne 3 -or $pendingEvents.Count -ne 1 -or
       $outcomeUnknownEvents.Count -ne 1 -or $activeEvents.Count -ne 1 -or
       [int]$pendingEvents[0].Sequence -ge [int]$outcomeUnknownEvents[0].Sequence -or
       [int]$outcomeUnknownEvents[0].Sequence -ge [int]$identity.ConversationAcknowledgement.Sequence -or
       [int]$identity.ConversationAcknowledgement.Sequence -ge [int]$activeEvents[0].Sequence){
        throw 'Campaign reactivation requires exactly one RequestPending, one OutcomeUnknown, and one Active status event in order, with a valid no-retry acknowledgement between OutcomeUnknown and Active.'
    }
    $links=@($campaign.Events|Where-Object{
        $_.EventType -eq 'CampaignTurnRequestLinked' -and [string]$_.Data.RequestId -ceq $RequestId
    })
    if($links.Count -eq 0){throw 'The mapped RPG campaign has no exact RequestId-to-turn link; no-retry acknowledgement cannot be finalized.'}
    if($links.Count -ne 1){throw 'RPG campaign request link is ambiguous during no-retry acknowledgement.'}
    $link=$links[0].Data
    $turnId=[string]$link.TurnId
    $playerTurnEventId=[string]$link.PlayerTurnEventId
    if([string]$link.ConversationId -cne $ConversationId -or
       [string]::IsNullOrWhiteSpace($turnId) -or
       [string]::IsNullOrWhiteSpace($playerTurnEventId) -or
       [string]$link.ContextPacketSha256 -notmatch '^[0-9a-fA-F]{64}$'){
        throw 'RPG campaign request link lacks an exact ConversationId, TurnId, PlayerTurnEventId or context-packet digest.'
    }
    $playerEvents=@($campaign.Events|Where-Object{
        [string]$_.EventId -ceq $playerTurnEventId -and $_.EventType -eq 'PlayerTurnPrepared' -and [string]$_.Data.TurnId -ceq $turnId
    })
    if($playerEvents.Count -ne 1){throw 'RPG campaign no-retry link does not resolve to exactly one matching PlayerTurnPrepared event.'}
    $completed=@($campaign.Events|Where-Object{
        $_.EventType -eq 'CampaignTurnCompleted' -and [string]$_.Data.RequestId -ceq $RequestId
    })
    $rejected=@($campaign.Events|Where-Object{
        $_.EventType -eq 'CampaignTurnRejected' -and [string]$_.Data.TurnId -ceq $turnId
    })
    if($completed.Count -gt 0 -or $rejected.Count -gt 0){
        throw 'RPG campaign already contains a completed or rejected record for the linked turn; no-retry activation would conflict.'
    }
    $unknown=@($campaign.Events|Where-Object{
        $_.EventType -eq 'CampaignTurnOutcomeUnknown' -and [string]$_.Data.RequestId -ceq $RequestId
    })
    if($unknown.Count -eq 0){return [pscustomobject]@{Status='NoUnknownCampaignTurn';CampaignId=$campaignId;RequestId=$RequestId}}
    if($unknown.Count -ne 1){
        throw 'Campaign contains duplicate unknown-outcome records for the acknowledged RequestId.'
    }
    $unknownData=$unknown[0].Data
    $noReplay=$unknownData.PSObject.Properties['NoReplay']
    if([string]$unknownData.TurnId -cne $turnId -or
       [string]$unknownData.PlayerTurnEventId -cne $playerTurnEventId -or
       [string]$unknownData.ConversationId -cne $ConversationId -or
       -not (Test-Qwen36RpgCampaignLeaseIdentityMatches -Actual $unknownData.LeaseIdentity -Expected $leaseIdentity) -or
       $null -eq $noReplay -or $noReplay.Value -isnot [bool] -or -not [bool]$noReplay.Value){
        throw 'Campaign unknown-outcome record does not match the exact acknowledged RequestId-to-turn link and eight-field lease identity.'
    }
    $reactivations=@($campaign.Events|Where-Object{
        $_.EventType -eq 'CampaignStatusChanged' -and [string]$_.Data.Status -ceq 'Active' -and [string]$_.Data.RequestId -ceq $RequestId
    })
    if($reactivations.Count -gt 1){throw 'Duplicate campaign Active finalization events exist for the acknowledged RequestId.'}
    if([string]$campaign.Projection.Status -ceq 'Active'){
        if($reactivations.Count -ne 1 -or
           [string]$reactivations[0].Data.TurnId -cne $turnId -or
           [string]$reactivations[0].Data.PlayerTurnEventId -cne $playerTurnEventId){
            throw 'Campaign is Active without exactly one matching request-scoped no-retry finalization event.'
        }
        return [pscustomobject]@{Status='AlreadyActive';CampaignId=$campaignId;RequestId=$RequestId;TurnId=$turnId}
    }
    if([string]$campaign.Projection.Status -cne 'OutcomeUnknown'){
        throw ('Campaign status is not recoverable after exact acknowledgement: '+[string]$campaign.Projection.Status)
    }
    [void](Write-Qwen36RpgCampaignEvent -CampaignId $campaignId -EventType 'CampaignStatusChanged' -Data ([ordered]@{
        Status='Active';Reason='User acknowledged the matching unknown prior outcome without retry.';RequestId=$RequestId
        TurnId=$turnId;PlayerTurnEventId=$playerTurnEventId
    }) -OperationId ('campaign-unknown-ack-'+$RequestId) -BasePath $BasePath)
    return [pscustomobject]@{Status='CampaignReactivated';CampaignId=$campaignId;RequestId=$RequestId;TurnId=$turnId;PlayerTurnEventId=$playerTurnEventId}
}

function Invoke-Qwen36RpgCampaignControls {
    param([Parameter(Mandatory=$true)][string]$CampaignId,[string]$BasePath='')
    while($true){
        $campaign=Get-Qwen36RpgCampaign -CampaignId $CampaignId -BasePath $BasePath
        $blockingLease=Get-Qwen36UnresolvedLeaseDisplay -BasePath $BasePath
        $outcomeUnknown=([string]$campaign.Projection.Status -ceq 'OutcomeUnknown')
        $identityAvailable=($null -ne $blockingLease -and $null -ne $blockingLease.PSObject.Properties['IdentityAvailable'] -and [bool]$blockingLease.IdentityAvailable)
        $campaignRequestId=''
        if($identityAvailable -and $null -ne $blockingLease -and
           [string]$blockingLease.ConversationId -ceq [string]$campaign.Metadata.ConversationId){
            $campaignRequestId=[string]$blockingLease.RequestId
        }
        Write-Host ''
        Write-Host 'CAMPAIGN CONTROLS' -ForegroundColor Cyan
        if($null -ne $blockingLease -and -not $identityAvailable){
            Write-Host 'The shared generation lane is busy or recovery has no lock-consistent identity.' -ForegroundColor Yellow
            Write-Host ([string]$blockingLease.RecoveryReason) -ForegroundColor Red
            Write-Host 'No RequestId or ConversationId is available. No acknowledgement will be requested.'
            Write-Host ' 4. Recheck recovery state'
        }elseif($null -ne $blockingLease -and [string]$blockingLease.RecoveryPhase -ceq 'GlobalNoRetryPersistedAwaitingFinalization'){
            Write-Host 'The exact no-retry decision is durable; Phase B finalization remains blocked.' -ForegroundColor Yellow
            Write-Host 'No second acknowledgement phrase will be requested.'
            Write-Host ' 4. Retry automatic finalization'
        }elseif($null -ne $blockingLease -and [string]$blockingLease.Status -ceq 'OutcomeUnknown' -and [string]$blockingLease.RecoveryPhase -ceq 'UnknownReconciledAwaitingNoRetry' -and [bool]$blockingLease.RecoveryVerified){
            if($outcomeUnknown -and [string]$campaign.Metadata.ConversationId -ceq [string]$blockingLease.ConversationId -and $campaignRequestId -ceq [string]$blockingLease.RequestId){
                Write-Host 'This campaign turn has an unknown outcome and will not be replayed.' -ForegroundColor Yellow
            }else{
                Write-Host 'A verified foreign request blocks the shared generation lane. The current campaign remains unchanged.' -ForegroundColor Yellow
            }
            Write-Host ' 4. Inspect / acknowledge the exact prior request without retry'
        }elseif($null -ne $blockingLease){
            Write-Host ('The generation lane remains blocked. Recovery phase: '+[string]$blockingLease.RecoveryPhase+'.') -ForegroundColor Yellow
            Write-Host ([string]$blockingLease.RecoveryReason)
            Write-Host 'Acknowledgement is unavailable until the exact recovery phase is verified.'
            Write-Host ' 4. Recheck recovery state'
        }elseif($outcomeUnknown){
            Write-Host 'Campaign is paused with an unknown outcome, but no matching global lease identity is available.' -ForegroundColor Red
            Write-Host 'No acknowledgement phrase is available without exact global identity.'
            Write-Host ' 4. Recheck campaign recovery state'
        }else{
            Write-Host ' 1. Resume Dalen action / dialogue'
            Write-Host ' 2. Review pending state proposals'
            Write-Host ' 3. Rebuild derived state projection'
        }
        Write-Host ' 0 or /back. Return to RPG menu'
        $choice=Read-Host 'Campaign controls'
        if($choice -ceq '0' -or $choice -ceq '/back'){return 'Back'}
        switch($choice){
            '1' {if($outcomeUnknown -or $null -ne $blockingLease){Write-Host 'Resume is unavailable while recovery blocks the lane.' -ForegroundColor Yellow;continue};return 'Resume'}
            '2' {if($outcomeUnknown -or $null -ne $blockingLease){Write-Host 'Proposal review is unavailable until the lane is clear.' -ForegroundColor Yellow;continue};Review-Qwen36RpgPendingProposals -CampaignId $CampaignId -BasePath $BasePath}
            '3' {if($outcomeUnknown -or $null -ne $blockingLease){Write-Host 'Projection rebuild is unavailable until the lane is clear.' -ForegroundColor Yellow;continue};[void](Save-Qwen36RpgCampaignProjection -CampaignId $CampaignId -BasePath $BasePath);Write-Host 'Projection rebuilt from append-only events.' -ForegroundColor Green}
            '4' {
                try{
                    $blockingLease=Get-Qwen36UnresolvedLeaseDisplay -BasePath $BasePath
                    $identityAvailable=($null -ne $blockingLease -and $null -ne $blockingLease.PSObject.Properties['IdentityAvailable'] -and [bool]$blockingLease.IdentityAvailable)
                    if(-not $identityAvailable){Write-Host 'Recovery has no verified identity. No acknowledgement phrase was requested.' -ForegroundColor Yellow;continue}
                    if([string]$blockingLease.RecoveryPhase -ceq 'GlobalNoRetryPersistedAwaitingFinalization'){Write-Host 'Phase B is already durable. No second acknowledgement phrase will be requested.' -ForegroundColor Yellow;continue}
                    if([string]$blockingLease.Status -cne 'OutcomeUnknown' -or [string]$blockingLease.RecoveryPhase -cne 'UnknownReconciledAwaitingNoRetry' -or -not [bool]$blockingLease.RecoveryVerified){Write-Host 'The verified Phase A gate is not satisfied. No phrase was requested.' -ForegroundColor Yellow;continue}
                    $requestId=[string]$blockingLease.RequestId
                    $conversationId=[string]$blockingLease.ConversationId
                    if($requestId -notmatch '^[0-9a-fA-F]{32}$' -or $conversationId -notmatch '^[0-9a-fA-F]{32}$'){throw 'Verified Phase A result lacks exact request/conversation identity.'}
                    $campaign=Get-Qwen36RpgCampaign -CampaignId $CampaignId -BasePath $BasePath
                    $sameCampaign=([string]$campaign.Metadata.ConversationId -ceq $conversationId -and $outcomeUnknown -and $campaignRequestId -ceq $requestId)
                    if($sameCampaign){
                        $conversation=Get-Qwen36Conversation -ConversationId $conversationId -BasePath $BasePath
                        if((Assert-Qwen36RpgUnknownOutcomeRequestIdentity -Campaign $campaign -Conversation $conversation -BasePath $BasePath) -cne $requestId){throw 'Campaign/global RequestId mismatch.'}
                    }else{
                        Write-Host 'The verified prior request belongs to another conversation; the current campaign will not be modified.' -ForegroundColor Yellow
                        $selected=Read-Host 'Type the exact blocking RequestId to select it for no-retry acknowledgement'
                        if($selected -cne $requestId){throw 'Selected RequestId did not match.'}
                    }
                    $phrase=Read-Host 'Type exactly: I ACKNOWLEDGE THE PRIOR REQUEST OUTCOME IS UNKNOWN AND WILL NOT RETRY IT'
                    $latest=Get-Qwen36UnresolvedLeaseDisplay -BasePath $BasePath
                    $latestIdentity=($null -ne $latest -and $null -ne $latest.PSObject.Properties['IdentityAvailable'] -and [bool]$latest.IdentityAvailable)
                    if(-not $latestIdentity -or [string]$latest.Status -cne 'OutcomeUnknown' -or [string]$latest.RecoveryPhase -cne 'UnknownReconciledAwaitingNoRetry' -or -not [bool]$latest.RecoveryVerified -or [string]$latest.RequestId -cne $requestId -or [string]$latest.ConversationId -cne $conversationId){throw 'The exact verified blocker changed during acknowledgement entry; no resolver call was made.'}
                    Resolve-Qwen36ConversationUnknownOutcome -ConversationId $conversationId -ExpectedRequestId $requestId -Confirmation $phrase -BasePath $BasePath
                    if($sameCampaign){
                        $campaignAfter=Get-Qwen36RpgCampaign -CampaignId $CampaignId -BasePath $BasePath
                        if([string]$campaignAfter.Projection.Status -cne 'Active'){throw 'Matching campaign finalization is not durable; Dalen remains blocked.'}
                        Write-Host 'The exact campaign turn was acknowledged without retry.' -ForegroundColor Yellow
                        return 'Resume'
                    }
                    Write-Host 'The foreign prior request was finalized without retry. The current campaign was not modified.' -ForegroundColor Yellow
                    return 'Back'
                }catch{Write-Host ('Recovery action failed: '+$_.Exception.Message) -ForegroundColor Red}
            }
            default {Write-Host 'Only a verified no-retry recovery route or return-to-menu is available.' -ForegroundColor Yellow}
        }
    }
}

function Invoke-Qwen36RpgCampaignConsole {
    param([Parameter(Mandatory=$true)][string]$CampaignId,[Parameter(Mandatory=$true)][string]$StatePath,[Parameter(Mandatory=$true)]$Runtime,[string]$BasePath='')
    $campaign=Get-Qwen36RpgCampaign -CampaignId $CampaignId -BasePath $BasePath
    $storedContextTokens=Get-Qwen36RpgField -Object $campaign.ExecutionProvenance -Name 'ContextTokens' -Default (Get-Qwen36RpgField -Object $campaign.Metadata -Name 'ContextTokens' -Default 0)
    if([int]$storedContextTokens -ne [int]$Runtime.ContextTokens){throw 'Campaign context does not match the live Qwen startup context. Open a matching campaign or restart using the campaign profile.'}
    while($true){
        $campaign=Get-Qwen36RpgCampaign -CampaignId $CampaignId -BasePath $BasePath
        Show-Qwen36RpgCampaignState -Campaign $campaign
        $blockingLease=Get-Qwen36UnresolvedLeaseDisplay -BasePath $BasePath
        if($null -ne $blockingLease -and [string]$campaign.Projection.Status -cne 'OutcomeUnknown'){
            $identityAvailable=($null -ne $blockingLease.PSObject.Properties['IdentityAvailable'] -and [bool]$blockingLease.IdentityAvailable)
            if($identityAvailable){Write-Host ('Generation is blocked by a verified prior request in phase '+[string]$blockingLease.RecoveryPhase+'.') -ForegroundColor Yellow}
            else{Write-Host ('Generation is blocked or busy. Recovery phase: '+[string]$blockingLease.RecoveryPhase+'. '+[string]$blockingLease.RecoveryReason) -ForegroundColor Yellow;Write-Host 'No request identity is available; no acknowledgement prompt will be shown.'}
            $controlResult=Invoke-Qwen36RpgCampaignControls -CampaignId $CampaignId -BasePath $BasePath
            if($controlResult -ceq 'Back'){return}
            continue
        }
        if([string]$campaign.Projection.Status -ceq 'OutcomeUnknown'){
            Write-Host 'Campaign actions are blocked. Acknowledge the unknown outcome without retry before continuing.' -ForegroundColor Yellow
            $controlResult=Invoke-Qwen36RpgCampaignControls -CampaignId $CampaignId -BasePath $BasePath
            if($controlResult -ceq 'Back'){return}
            continue
        }
        Write-Host ''
        Write-Host ('Context profile: '+[int]$Runtime.ContextTokens+' tokens | RPG visible-response floor: 8192 tokens') -ForegroundColor DarkGray
        $inputText=Read-Host 'Dalen action / dialogue (/menu controls; /back or 0 returns)'
        $inputKind=Get-Qwen36RpgConsoleInputKind -InputText $inputText
        if($inputKind -ceq 'Back'){return}
        if($inputKind -ceq 'Empty'){continue}
        if($inputKind -ceq 'Menu'){
            $controlResult=Invoke-Qwen36RpgCampaignControls -CampaignId $CampaignId -BasePath $BasePath
            if($controlResult -ceq 'Back'){return}
            continue
        }
        if([string]$campaign.Projection.Status -cne 'Active'){
            Write-Host ('Campaign is '+[string]$campaign.Projection.Status+'. No player action was dispatched. Use /menu to review campaign controls or acknowledge an unknown outcome.') -ForegroundColor Yellow
            continue
        }
        try{
            $progressWatch=[System.Diagnostics.Stopwatch]::StartNew()
            $progressCallback={
                param($progressState)
                $presentation=Get-Qwen36InteractiveProgressPresentation -ProgressState $progressState -ElapsedSeconds $progressWatch.Elapsed.TotalSeconds
                if($presentation.HasPercent){Write-Progress -Activity 'Qwen RPG turn' -Status $presentation.Status -PercentComplete $presentation.PercentComplete}
                else{Write-Progress -Activity 'Qwen RPG turn' -Status $presentation.Status}
            }
            & $progressCallback ([pscustomobject]@{Stage='Preparing RPG context';ElapsedSeconds=0;GeneratedCharacters=0})
            $result=Invoke-Qwen36RpgTurn -CampaignId $CampaignId -PlayerText $inputText -StatePath $StatePath -ApiBaseUri ([string]$Runtime.ApiBaseUri) -ApiModelId ([string]$Runtime.ApiModelId) -BasePath $BasePath -ProgressCallback $progressCallback
            Write-Progress -Activity 'Qwen RPG turn' -Completed
            Write-Host ''
            Write-Host $result.Narration -ForegroundColor Green
            Write-Host ('[Turn '+$result.TurnNumber+' | input '+$result.InputTokens+' | completion cap effective/requested '+$result.ContextBudget.EffectiveOutputTokens+'/'+$result.ContextBudget.RequestedOutputTokens+' | '+(Get-Qwen36RpgCompletionUsageLabel -OutputTokens $result.OutputTokens)+' | thinking budget '+$result.ContextBudget.ThinkingBudgetTokens+' | visible-response allowance '+$result.ContextBudget.VisibleResponseAllowanceTokens+' | template reserve 384 | safety margin 192 | elapsed '+([TimeSpan]::FromSeconds([double]$result.ElapsedSeconds).ToString('c'))+' | context '+$result.ContextTokens+' ('+$result.ContextProfileId+')]') -ForegroundColor DarkGray
            if(@($result.Proposals).Count -gt 0){Write-Host ('State proposals returned: '+@($result.Proposals).Count+'; none are applied automatically.') -ForegroundColor Yellow}
        }catch{
            Write-Progress -Activity 'Qwen RPG turn' -Completed
            Write-Host ('RPG turn stopped: '+$_.Exception.Message) -ForegroundColor Red
        }
    }
}

function Start-Qwen36RpgConsole {
    param([Parameter(Mandatory=$true)][string]$StatePath,[string]$BasePath='')
    $runtime=Assert-Qwen36InteractiveRuntime -StatePath $StatePath
    Write-Host ''
    Write-Host 'QWEN3.6 RPG DEMONSTRATOR' -ForegroundColor Cyan
    Write-Host 'Shared append-only campaign state | Qwen turn adapter | Dalen remains user-controlled'
    if([int]$runtime.ContextTokens -eq 4096){Write-Host '4K is a technical fallback only; it cannot satisfy the RPG 8K visible-response floor.' -ForegroundColor Yellow}
    elseif([int]$runtime.ContextTokens -eq 16384){Write-Host '16K is a constrained profile; complex RPG target is 128K. Target qualification is performed separately by the Project Owner.' -ForegroundColor Yellow}
    elseif([int]$runtime.ContextTokens -eq 131072){Write-Host '128K complex-RPG target selected; target qualification is the Project Owner offline task.' -ForegroundColor Yellow}
    else{Write-Host 'Selected context profile is an intermediate candidate; target qualification is the Project Owner offline task.' -ForegroundColor Yellow}
    while($true){
        Write-Host ''
        Write-Host ' 1. New campaign'
        Write-Host ' 2. Open saved campaign'
        Write-Host ' 3. List campaigns'
        Write-Host ' 0. Return'
        $choice=Read-Host 'Select'
        switch($choice){
            '1' {
                $name=Read-Host 'Campaign name'
                if([string]::IsNullOrWhiteSpace($name)){continue}
                try{
                    $conversation=New-Qwen36Conversation -BasePath $BasePath -ContextTokens ([int]$runtime.ContextTokens) -SystemPrompt 'Qwen3.6 RPG conversation archive. The append-only campaign ledger is authoritative; this transcript is an audit record.'
                    $campaign=New-Qwen36RpgCampaign -CampaignName $name -ConversationId ([string]$conversation.Metadata.ConversationId) -ContextTokens ([int]$runtime.ContextTokens) -BasePath $BasePath
                    Write-Host ('Created campaign '+$campaign.Metadata.CampaignId) -ForegroundColor Green
                    Invoke-Qwen36RpgCampaignConsole -CampaignId ([string]$campaign.Metadata.CampaignId) -StatePath $StatePath -Runtime $runtime -BasePath $BasePath
                }catch{Write-Host ('Campaign creation/open failed: '+$_.Exception.Message) -ForegroundColor Red;[void](Read-Host 'Press Enter')}
            }
            '2' {
                $items=@(Get-Qwen36RpgCampaignList -BasePath $BasePath)
                if($items.Count -eq 0){Write-Host 'No saved campaigns.' -ForegroundColor Yellow;continue}
                foreach($item in $items){Write-Host ('{0} | {1} | turns {2} | {3}' -f $item.CampaignId,$item.CampaignName,$item.TurnNumber,$item.Status)}
                $id=Read-Host 'Campaign ID'
                try{Invoke-Qwen36RpgCampaignConsole -CampaignId $id -StatePath $StatePath -Runtime $runtime -BasePath $BasePath}catch{Write-Host $_.Exception.Message -ForegroundColor Red;[void](Read-Host 'Press Enter')}
            }
            '3' {
                foreach($item in @(Get-Qwen36RpgCampaignList -BasePath $BasePath)){Write-Host ('{0} | {1} | turns {2} | context {3} | {4}' -f $item.CampaignId,$item.CampaignName,$item.TurnNumber,$item.ContextTokens,$item.Status)}
                [void](Read-Host 'Press Enter')
            }
            '0' {return}
            default {Write-Host 'Invalid selection.' -ForegroundColor Yellow}
        }
    }
}
