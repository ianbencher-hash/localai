Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'

function Add-Qwen36RpgReferencedIds {
    param([System.Collections.ArrayList]$Target,[hashtable]$Seen,$Records)
    foreach($record in @($Records)){
        foreach($sourceId in @(Get-Qwen36RpgField -Object $record -Name 'SourceEventIds' -Default @())){
            $id=[string]$sourceId
            if(-not [string]::IsNullOrWhiteSpace($id) -and -not $Seen.ContainsKey($id)){
                $Seen[$id]=$true
                [void]$Target.Add($id)
            }
        }
    }
}
function Get-Qwen36RpgReferencedSourceEventIds {
    param([Parameter(Mandatory=$true)]$Projection)
    $ids=New-Object System.Collections.ArrayList
    $seen=@{}
    Add-Qwen36RpgReferencedIds -Target $ids -Seen $seen -Records @($Projection.Facts)
    Add-Qwen36RpgReferencedIds -Target $ids -Seen $seen -Records @($Projection.Credits.Transactions)
    foreach($balanceSourceId in @($Projection.Credits.BalanceSourceEventIds)){
        $balanceId=[string]$balanceSourceId
        if(-not [string]::IsNullOrWhiteSpace($balanceId) -and -not $seen.ContainsKey($balanceId)){$seen[$balanceId]=$true;[void]$ids.Add($balanceId)}
    }
    Add-Qwen36RpgReferencedIds -Target $ids -Seen $seen -Records @($Projection.CurrentLocation)
    Add-Qwen36RpgReferencedIds -Target $ids -Seen $seen -Records @($Projection.Inventory)
    Add-Qwen36RpgReferencedIds -Target $ids -Seen $seen -Records @($Projection.Relationships)
    Add-Qwen36RpgReferencedIds -Target $ids -Seen $seen -Records @($Projection.UnresolvedThreads)
    Add-Qwen36RpgReferencedIds -Target $ids -Seen $seen -Records @($Projection.RecentTurns)
    Add-Qwen36RpgReferencedIds -Target $ids -Seen $seen -Records @($Projection.PendingProposals)
    if($Projection.NpcKnowledge -is [System.Collections.IDictionary]){
        foreach($npcName in $Projection.NpcKnowledge.Keys){
            Add-Qwen36RpgReferencedIds -Target $ids -Seen $seen -Records @($Projection.NpcKnowledge[$npcName])
        }
    }else{
        foreach($property in $Projection.NpcKnowledge.PSObject.Properties){
            Add-Qwen36RpgReferencedIds -Target $ids -Seen $seen -Records @($property.Value)
        }
    }
    @($ids.ToArray())
}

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
    $referencedIds=@(Get-Qwen36RpgReferencedSourceEventIds -Projection $projection)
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
You are the game master and narrator for a persistent Star Wars RPG campaign. This is Qwen-only mode. You control NPCs and the world, never the player character Dalen.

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
    $pattern='(?i)\bDalen\s+(?:says|said|asks|asked|decides|decided|chooses|chose|moves|moved|walks|walked|runs|ran|takes|took|draws|drew|fires|fired|hands|handed|opens|opened|enters|entered|leaves|left|thinks|thought|feels|felt|wants|wanted|agrees|agreed|attacks|attacked|pays|paid|accepts|accepted)\b'
    $matches=[regex]::Matches($Narration,$pattern)
    return [pscustomobject]@{Passed=($matches.Count -eq 0);Matches=@($matches|ForEach-Object{$_.Value})}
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
    if([string]$campaign.Metadata.RuntimeId -cne 'RustingStrata-1.8.9-Vulkan' -or [string]$campaign.Metadata.ModelId -cne 'Qwen3.6-35B-A3B-UD-Q2_K_XL'){throw 'This demonstrator supports only Qwen3.6 on RustingStrata 1.8.9.'}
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
    $requestId=[Guid]::NewGuid().ToString('N')

    try{
    [void](Write-Qwen36RpgCampaignEvent -CampaignId $CampaignId -EventType 'CampaignTurnRequestLinked' -Data ([ordered]@{
        RequestId=$requestId
        ConversationId=[string]$campaign.Metadata.ConversationId
        TurnId=$turnId
        PlayerTurnEventId=[string]$playerEvent.EventId
        ContextPacketSha256=[string]$packet.PacketSha256
    }) -OperationId ('rpg-turn-request-link-'+$requestId) -BasePath $BasePath)
        $sendArgs=@{
            ConversationId=[string]$campaign.Metadata.ConversationId
            RequestIdOverride=$requestId
            UserText=$PlayerText
            StatePath=$StatePath
            ApiBaseUri=$ApiBaseUri
            ApiModelId=$ApiModelId
            BasePath=$BasePath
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
        $requestRejected=@($conversation.Events|Where-Object{
            $_.EventType -eq 'RequestRejectedBeforeDispatch' -and [string]$_.Data.RequestId -ceq $requestId
        })
        $requestLink=@((Get-Qwen36RpgCampaign -CampaignId $CampaignId -BasePath $BasePath).Events|Where-Object{
            $_.EventType -eq 'CampaignTurnRequestLinked' -and [string]$_.Data.RequestId -ceq $requestId -and
            [string]$_.Data.ConversationId -ceq [string]$campaign.Metadata.ConversationId -and
            [string]$_.Data.TurnId -ceq $turnId -and [string]$_.Data.PlayerTurnEventId -ceq [string]$playerEvent.EventId
        })
        $isExactUnknown=(
            [string]$conversation.Metadata.Status -ceq 'OutcomeUnknown' -and
            [string]$conversation.Metadata.LastRequestId -ceq $requestId -and
            $prepared.Count -eq 1 -and $requestLink.Count -eq 1
        )
        if($isExactUnknown){
            [void](Write-Qwen36RpgCampaignEvent -CampaignId $CampaignId -EventType 'CampaignTurnOutcomeUnknown' -Data ([ordered]@{
                TurnId=$turnId;PlayerTurnEventId=[string]$playerEvent.EventId;RequestId=$requestId
                ConversationId=[string]$campaign.Metadata.ConversationId;Reason=$failure;NoReplay=$true
            }) -OperationId ('rpg-turn-unknown-'+$turnId) -BasePath $BasePath)
        }else{
            $rejectData=[ordered]@{
                TurnId=$turnId
                PlayerTurnEventId=[string]$playerEvent.EventId
                AttemptRequestId=$requestId
                Reason=$failure
                NoAutomaticRetry=$true
                GenerationDispatched=$false
            }
            if($requestRejected.Count -eq 1){
                $rejectData.RequestId=$requestId
                $rejectData.BlockingLease=$requestRejected[0].Data.BlockingLease
            }
            [void](Write-Qwen36RpgCampaignEvent -CampaignId $CampaignId -EventType 'CampaignTurnRejected' -Data $rejectData -OperationId ('rpg-turn-rejected-'+$turnId) -BasePath $BasePath)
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
    if([string]::IsNullOrWhiteSpace($narration)){
        [void](Write-Qwen36RpgCampaignEvent -CampaignId $CampaignId -EventType 'CampaignTurnRejected' -Data ([ordered]@{TurnId=$turnId;PlayerTurnEventId=[string]$playerEvent.EventId;RequestId=[string]$result.RequestId;Reason='Narration field is missing or blank.';ResponseSha256=[string]$result.ResponseSha256;NoAutomaticRetry=$true}) -OperationId ('rpg-turn-empty-narration-'+$turnId) -BasePath $BasePath)
        throw 'Qwen RPG response contained no narration. No campaign state was changed.'
    }
    $agency=Test-Qwen36RpgDalenAgency -Narration $narration
    if(-not $agency.Passed){
        [void](Write-Qwen36RpgCampaignEvent -CampaignId $CampaignId -EventType 'CampaignTurnRejected' -Data ([ordered]@{TurnId=$turnId;PlayerTurnEventId=[string]$playerEvent.EventId;RequestId=[string]$result.RequestId;Reason='Narration appears to author an unstated Dalen action or dialogue.';AgencyMatches=@($agency.Matches);ResponseSha256=[string]$result.ResponseSha256;NoAutomaticRetry=$true}) -OperationId ('rpg-turn-agency-rejected-'+$turnId) -BasePath $BasePath)
        throw ('Narration rejected by player-agency gate: '+(@($agency.Matches)-join ', '))
    }
    if($null -ne $ProgressCallback){& $ProgressCallback ([pscustomobject]@{Stage='Saving validated campaign ledger';ElapsedSeconds=0;GeneratedCharacters=0})}
    [void](Write-Qwen36RpgCampaignEvent -CampaignId $CampaignId -EventType 'CampaignTurnCompleted' -Data ([ordered]@{
        TurnId=$turnId
        TurnNumber=$turnNumber
        PlayerText=$PlayerText
        Narration=$narration
        AssistantJson=[string]$result.Text
        RequestId=[string]$result.RequestId
        ContextPacketSha256=[string]$packet.PacketSha256
        PlayerTurnEventId=[string]$playerEvent.EventId
        InputTokens=[int]$result.InputTokens
        ActualPromptTokens=[int]$result.InputTokens
        OutputTokens=$result.OutputTokens
        ActualCompletionTokensReported=($null -ne $result.OutputTokens)
        ActualCompletionTokens=$result.OutputTokens
        ContextTokens=[int]$result.ContextTokens
        ContextProfileId=[string]$result.ContextProfileId
        ContextBudget=[ordered]@{
            RequestedOutputTokens=[int]$result.Budget.RequestedOutputTokens
            EffectiveOutputTokens=[int]$result.Budget.EffectiveOutputTokens
            ThinkingBudgetTokens=[int]$result.Budget.ThinkingBudgetTokens
            MinimumVisibleTokens=[int]$result.Budget.MinimumVisibleTokens
            VisibleResponseAllowanceTokens=[int]$result.Budget.VisibleResponseAllowanceTokens
            AvailableOutputTokens=[int]$result.Budget.AvailableOutputTokens
            TemplateReserveTokens=[int]$result.Budget.TemplateReserveTokens
            SafetyMarginTokens=[int]$result.Budget.SafetyMarginTokens
            RequiredTokens=[int]$result.Budget.RequiredTokens
            ContextTokens=[int]$result.Budget.ContextTokens
            RemainingTokens=[int]$result.Budget.RemainingTokens
            Fits=[bool]$result.Budget.Fits
        }
        ContextPacketVersion=[int]$packet.PacketVersion
        IncludedSourceEventIds=@($packet.IncludedSourceEventIds)
        ReferencedStateSourceEventIds=@($packet.ReferencedStateSourceEventIds)
        RecentSourceWindowEventIds=@($packet.RecentSourceWindowEventIds)
        ExcludedSourceEventIds=@($packet.ExcludedSourceEventIds)
        ExcludedReason=[string]$packet.ExcludedReason
        FinishReason=[string]$result.FinishReason
        HttpStatus=[int]$result.HttpStatus
        Timings=$result.Timings
        ElapsedSeconds=$result.ElapsedSeconds
    }) -OperationId ('rpg-turn-completed-'+$turnId) -BasePath $BasePath)
    $stored=New-Object System.Collections.ArrayList
    foreach($proposal in $proposals){
        [void]$stored.Add((Store-Qwen36RpgStateProposal -CampaignId $CampaignId -Proposal $proposal -BasePath $BasePath))
    }
    if($null -ne $ProgressCallback){& $ProgressCallback ([pscustomobject]@{Stage='Campaign ledger saved';ElapsedSeconds=0;GeneratedCharacters=0})}
    return [pscustomobject]@{
        CampaignId=$CampaignId
        TurnId=$turnId
        TurnNumber=$turnNumber
        RequestId=[string]$result.RequestId
        Narration=$narration
        Proposals=@($stored.ToArray())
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
    Write-Host ('Context: '+$Campaign.Metadata.ContextTokens+' ('+$Campaign.Metadata.ContextProfileId+') | projection: '+$Campaign.ProjectionFreshness) -ForegroundColor DarkGray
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
    param([Parameter(Mandatory=$true)]$Campaign,[Parameter(Mandatory=$true)]$Conversation)
    if([string]$Campaign.Projection.Status -cne 'OutcomeUnknown'){throw 'The RPG campaign is no longer awaiting an unknown-outcome acknowledgement.'}
    $unknownEvents=@($Campaign.Events|Where-Object{$_.EventType -eq 'CampaignTurnOutcomeUnknown'})
    if($unknownEvents.Count -lt 1){throw 'Campaign is marked OutcomeUnknown but has no matching unknown-outcome event.'}
    $requestId=[string]$unknownEvents[$unknownEvents.Count-1].Data.RequestId
    if([string]::IsNullOrWhiteSpace($requestId)){throw 'Latest campaign unknown-outcome event has no exact RequestId.'}
    $conversationRequestId=[string]$Conversation.Metadata.LastRequestId
    if($conversationRequestId -cne $requestId){throw ('Campaign RequestId does not match conversation LastRequestId. Campaign='+$requestId+'; conversation='+$conversationRequestId+'.')}
    $conversationStatus=[string]$Conversation.Metadata.Status
    if($conversationStatus -ceq 'OutcomeUnknown'){return $requestId}
    if($conversationStatus -ceq 'Active'){
        $acknowledged=@($Conversation.Events|Where-Object{$_.EventType -eq 'RequestOutcomeUnknownAcknowledged' -and [string]$_.Data.RequestId -ceq $requestId})
        if($acknowledged.Count -gt 0){return $requestId}
    }
    throw ('Conversation status '+$conversationStatus+' is not a matching unresolved or acknowledged request state.')
}

function Invoke-Qwen36RpgCampaignControls {
    param([Parameter(Mandatory=$true)][string]$CampaignId,[string]$BasePath='')
    while($true){
        # Global recovery runs before campaign control derivation. Phase B is
        # automatically finalized by the shared recovery coordinator.
        $blockingLease=Get-Qwen36UnresolvedLeaseDisplay -BasePath $BasePath
        $campaign=Get-Qwen36RpgCampaign -CampaignId $CampaignId -BasePath $BasePath
        $outcomeUnknown=([string]$campaign.Projection.Status -ceq 'OutcomeUnknown')
        $campaignUnknownEvents=@($campaign.Events|Where-Object{$_.EventType -eq 'CampaignTurnOutcomeUnknown'})
        $campaignRequestId=''
        if($campaignUnknownEvents.Count -gt 0){$campaignRequestId=[string]$campaignUnknownEvents[$campaignUnknownEvents.Count-1].Data.RequestId}
        $blockingMatchesCampaign=(
            $null -ne $blockingLease -and
            [string]$blockingLease.ConversationId -ceq [string]$campaign.Metadata.ConversationId -and
            [string]$blockingLease.RequestId -ceq $campaignRequestId -and
            -not [string]::IsNullOrWhiteSpace($campaignRequestId)
        )
        Write-Host ''
        Write-Host 'CAMPAIGN CONTROLS' -ForegroundColor Cyan
        if($null -ne $blockingLease){
            if([string]$blockingLease.RecoveryPhase -ceq 'GlobalNoRetryPersistedAwaitingFinalization'){
                Write-Host ('The no-retry decision for RequestId '+$blockingLease.RequestId+' is already durable. Conversation/campaign finalization is still blocked.') -ForegroundColor Red
                Write-Host ('Recovery: '+$blockingLease.RecoveryPhase+'. '+$blockingLease.RecoveryReason) -ForegroundColor Yellow
                Write-Host ' 4. Retry automatic finalization of the exact prior request'
            }elseif([string]$blockingLease.RecoveryPhase -ceq 'UnknownReconciledAwaitingNoRetry' -and [bool]$blockingLease.RecoveryVerified){
                if($blockingMatchesCampaign){
                    Write-Host 'This campaign turn is OutcomeUnknown. No Dalen action is accepted until the exact turn is acknowledged without retry.' -ForegroundColor Yellow
                    Write-Host ('Blocking RequestId: '+$blockingLease.RequestId)
                    Write-Host ' 4. Acknowledge this campaign turn without retry'
                }else{
                    Write-Host ('The shared generation lane is blocked by a different prior request: '+$blockingLease.RequestId+' in conversation '+$blockingLease.ConversationId+'.') -ForegroundColor Yellow
                    Write-Host 'This request is not attached to the current campaign. The campaign remains unchanged.'
                    Write-Host ' 4. Inspect / acknowledge the foreign blocking request without retry'
                }
            }else{
                Write-Host ('The shared generation lane remains blocked by RequestId '+$blockingLease.RequestId+' in conversation '+$blockingLease.ConversationId+'.') -ForegroundColor Yellow
                Write-Host ('Recovery: '+$blockingLease.RecoveryPhase+'. '+$blockingLease.RecoveryReason) -ForegroundColor Red
                Write-Host ' 4. Inspect the blocked recovery state (no acknowledgement prompt is available)'
            }
        }elseif($outcomeUnknown){
            Write-Host 'Campaign is paused with an unknown outcome, but no current matching global lease is available for acknowledgement.' -ForegroundColor Red
            Write-Host 'No acknowledgement phrase will be requested without the exact global request identity.'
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
            '1' {
                if($outcomeUnknown -or $null -ne $blockingLease){
                    Write-Host 'Resume is unavailable while an unknown campaign outcome or global lease blocks the lane.' -ForegroundColor Yellow
                    continue
                }
                return 'Resume'
            }
            '2' {
                if($outcomeUnknown -or $null -ne $blockingLease){
                    Write-Host 'Proposal review is unavailable until the global lease is reconciled.' -ForegroundColor Yellow
                    continue
                }
                Review-Qwen36RpgPendingProposals -CampaignId $CampaignId -BasePath $BasePath
            }
            '3' {
                if($outcomeUnknown -or $null -ne $blockingLease){
                    Write-Host 'Projection rebuild is unavailable until the global lease is reconciled.' -ForegroundColor Yellow
                    continue
                }
                [void](Save-Qwen36RpgCampaignProjection -CampaignId $CampaignId -BasePath $BasePath)
                Write-Host 'Projection rebuilt from append-only events.' -ForegroundColor Green
            }
            '4' {
                try{
                    $blockingLease=Get-Qwen36UnresolvedLeaseDisplay -BasePath $BasePath
                    $campaign=Get-Qwen36RpgCampaign -CampaignId $CampaignId -BasePath $BasePath
                    $outcomeUnknown=([string]$campaign.Projection.Status -ceq 'OutcomeUnknown')
                    $campaignUnknownEvents=@($campaign.Events|Where-Object{$_.EventType -eq 'CampaignTurnOutcomeUnknown'})
                    $campaignRequestId=''
                    if($campaignUnknownEvents.Count -gt 0){$campaignRequestId=[string]$campaignUnknownEvents[$campaignUnknownEvents.Count-1].Data.RequestId}
                    if($null -eq $blockingLease){
                        Write-Host 'No global lease is waiting for a new no-retry acknowledgement. A stale campaign marker is not sufficient authorization.' -ForegroundColor Yellow
                        continue
                    }
                    if([string]$blockingLease.RecoveryPhase -ceq 'GlobalNoRetryPersistedAwaitingFinalization'){
                        Write-Host ('The no-retry acknowledgement is already durable for '+$blockingLease.RequestId+'. Automatic finalization remains blocked: '+$blockingLease.RecoveryReason) -ForegroundColor Red
                        Write-Host 'No second acknowledgement will be requested; the generation lane remains blocked.' -ForegroundColor Yellow
                        continue
                    }
                    if([string]$blockingLease.RecoveryPhase -cne 'UnknownReconciledAwaitingNoRetry' -or
                       [string]$blockingLease.Status -cne 'OutcomeUnknown' -or -not [bool]$blockingLease.RecoveryVerified){
                        Write-Host ('Acknowledgement is unavailable. Recovery phase: '+$blockingLease.RecoveryPhase+'. '+$blockingLease.RecoveryReason) -ForegroundColor Red
                        Write-Host 'The global lease remains blocked. No request was replayed.' -ForegroundColor Yellow
                        continue
                    }
                    $sameCampaignRequest=(
                        $outcomeUnknown -and
                        [string]$campaign.Metadata.ConversationId -ceq [string]$blockingLease.ConversationId -and
                        $campaignRequestId -ceq [string]$blockingLease.RequestId
                    )
                    if($sameCampaignRequest){
                        $conversationId=[string]$campaign.Metadata.ConversationId
                        $conversation=Get-Qwen36Conversation -ConversationId $conversationId -BasePath $BasePath
                        $requestId=Assert-Qwen36RpgUnknownOutcomeRequestIdentity -Campaign $campaign -Conversation $conversation
                        if($requestId -cne [string]$blockingLease.RequestId){throw 'Campaign and global blocker RequestId changed during phase validation.'}
                        Write-Host 'The prior campaign turn outcome is unknown. It will not be replayed.' -ForegroundColor Yellow
                        $phrase=Read-Host 'Type exactly: I ACKNOWLEDGE THE PRIOR REQUEST OUTCOME IS UNKNOWN AND WILL NOT RETRY IT'
                        $campaign=Get-Qwen36RpgCampaign -CampaignId $CampaignId -BasePath $BasePath
                        $conversation=Get-Qwen36Conversation -ConversationId $conversationId -BasePath $BasePath
                        $confirmedRequestId=Assert-Qwen36RpgUnknownOutcomeRequestIdentity -Campaign $campaign -Conversation $conversation
                        if($confirmedRequestId -cne $requestId -or $confirmedRequestId -cne [string]$blockingLease.RequestId){
                            throw 'RequestId changed during acknowledgement; campaign remains paused.'
                        }
                        Resolve-Qwen36ConversationUnknownOutcome -ConversationId $conversationId -ExpectedRequestId $requestId -Confirmation $phrase -BasePath $BasePath
                        $campaignAfter=Get-Qwen36RpgCampaign -CampaignId $CampaignId -BasePath $BasePath
                        if([string]$campaignAfter.Projection.Status -cne 'Active'){throw 'Campaign did not become Active after the exact durable no-retry acknowledgement.'}
                        Write-Host 'Unknown campaign outcome acknowledged without retry. The campaign finalizer completed before lane release.' -ForegroundColor Yellow
                        return 'Resume'
                    }

                    Write-Host 'The following prior request blocks the global lane. It is not attached to this campaign.' -ForegroundColor Yellow
                    Write-Host ('RequestId: '+$blockingLease.RequestId)
                    Write-Host ('ConversationId: '+$blockingLease.ConversationId)
                    $selectedRequestId=Read-Host 'Type the exact blocking RequestId to select it for no-retry acknowledgement'
                    if($selectedRequestId -cne [string]$blockingLease.RequestId){
                        throw 'Selected RequestId did not match. The current campaign and foreign conversation remain unchanged.'
                    }
                    $globalPhrase=Read-Host 'Type exactly: I ACKNOWLEDGE THE PRIOR REQUEST OUTCOME IS UNKNOWN AND WILL NOT RETRY IT'
                    Resolve-Qwen36ConversationUnknownOutcome -ConversationId ([string]$blockingLease.ConversationId) -ExpectedRequestId ([string]$blockingLease.RequestId) -Confirmation $globalPhrase -BasePath $BasePath
                    $campaignAfterForeign=Get-Qwen36RpgCampaign -CampaignId $CampaignId -BasePath $BasePath
                    if([string]$campaignAfterForeign.Projection.Status -cne [string]$campaign.Projection.Status -or
                       @($campaignAfterForeign.Events|Where-Object{$_.EventType -eq 'CampaignTurnOutcomeUnknown' -and [string]$_.Data.RequestId -ceq [string]$blockingLease.RequestId}).Count -gt 0){
                        throw 'Foreign blocker acknowledgement unexpectedly changed or linked the current campaign.'
                    }
                    Write-Host 'The foreign blocking request was finalized without retry. This campaign was not modified or associated with it.' -ForegroundColor Yellow
                    return 'Back'
                }catch{
                    Write-Host ('Acknowledgement / recovery action failed: '+$_.Exception.Message) -ForegroundColor Red
                }
            }
            default {
                if($outcomeUnknown -or $null -ne $blockingLease){Write-Host 'Only the exact no-retry recovery route or return-to-menu route is available.' -ForegroundColor Yellow}
                else{Write-Host 'Invalid campaign control selection.' -ForegroundColor Yellow}
            }
        }
    }
}
function Invoke-Qwen36RpgCampaignConsole {
    param([Parameter(Mandatory=$true)][string]$CampaignId,[Parameter(Mandatory=$true)][string]$StatePath,[Parameter(Mandatory=$true)]$Runtime,[string]$BasePath='')
    $campaign=Get-Qwen36RpgCampaign -CampaignId $CampaignId -BasePath $BasePath
    if([int]$campaign.Metadata.ContextTokens -ne [int]$Runtime.ContextTokens){throw 'Campaign context does not match the live Qwen startup context. Open a matching campaign or restart using the campaign profile.'}
    while($true){
        $blockingLease=Get-Qwen36UnresolvedLeaseDisplay -BasePath $BasePath
        $campaign=Get-Qwen36RpgCampaign -CampaignId $CampaignId -BasePath $BasePath
        Show-Qwen36RpgCampaignState -Campaign $campaign
        if([string]$campaign.Projection.Status -ceq 'OutcomeUnknown' -or $null -ne $blockingLease){
            if($null -ne $blockingLease){
                Write-Host ('Shared generation lease: '+$blockingLease.RequestId+' | '+$blockingLease.Status+' | '+$blockingLease.RecoveryStatus) -ForegroundColor Yellow
            }
            Write-Host 'Campaign actions are blocked until the matching prior request is reconciled and, where applicable, explicitly acknowledged without retry.' -ForegroundColor Yellow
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
            $blockingLease=Get-Qwen36UnresolvedLeaseDisplay -BasePath $BasePath
            if($null -ne $blockingLease){
                Write-Host ('No generation was dispatched for this action. The blocker is prior RequestId '+$blockingLease.RequestId+' in conversation '+$blockingLease.ConversationId+'. Use /menu, then option 4, to inspect and acknowledge that exact request without retry.') -ForegroundColor Yellow
            }
        }
    }
}

function Start-Qwen36RpgConsole {
    param([Parameter(Mandatory=$true)][string]$StatePath,[string]$BasePath='')
    $runtime=Assert-Qwen36InteractiveRuntime -StatePath $StatePath
    Write-Host ''
    Write-Host 'QWEN3.6 RPG DEMONSTRATOR' -ForegroundColor Cyan
    Write-Host 'Qwen-only | one generation per player turn | append-only campaign state | Dalen remains user-controlled'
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
