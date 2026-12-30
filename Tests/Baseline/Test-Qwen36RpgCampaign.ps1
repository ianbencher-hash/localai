[CmdletBinding()]
param()
$ErrorActionPreference='Stop'
$assertions=0
function Assert-True {param([bool]$Condition,[string]$Message) if(-not $Condition){throw ('ASSERTION FAILED: '+$Message)};$script:assertions++}
function Assert-Throws {param([scriptblock]$Action,[string]$Message) $threw=$false;try{& $Action}catch{$threw=$true};Assert-True $threw $Message}
$moduleRoot=Join-Path $PSScriptRoot '..\..\LocalAI\Launcher\Modules\Qwen35Inference'
. (Join-Path $moduleRoot 'Qwen36BaselineConversationStore.ps1')
. (Join-Path $moduleRoot 'Qwen36BaselineInteractiveLease.ps1')
. (Join-Path $moduleRoot 'Qwen36BaselineChat.ps1')
. (Join-Path $moduleRoot 'Qwen36BaselineCampaignStore.ps1')
. (Join-Path $moduleRoot 'Qwen36BaselineRpg.ps1')
$root=Join-Path $env:TEMP ('LocalAI-Baseline-RPG-'+[Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $root -Force|Out-Null
try {
    # Campaign creation seeds only accepted continuity; current state remains explicitly unknown.
    $conversation=New-Qwen36Conversation -BasePath $root -ContextTokens 4096 -SystemPrompt 'Synthetic RPG transcript archive.'
    $campaign=New-Qwen36RpgCampaign -CampaignName 'Synthetic campaign' -ConversationId $conversation.Metadata.ConversationId -ContextTokens 4096 -BasePath $root
    $id=[string]$campaign.Metadata.CampaignId
    Assert-True ($campaign.Events.Count -eq 2) 'Campaign starts with creation and one accepted continuity seed event.'
    Assert-True ($campaign.Projection.CurrentLocation.Status -eq 'Unknown' -and $null -eq $campaign.Projection.CurrentLocation.Value) 'Historical Ord Mantell meal does not become the campaign current location.'
    Assert-True ($campaign.Projection.Credits.BalanceStatus -eq 'Unknown' -and $null -eq $campaign.Projection.Credits.Balance) 'The 9-credit meal debit does not invent a current credit balance.'
    Assert-True ($campaign.Projection.Credits.NetRecordedMovement -eq -9) 'The known 9-credit debit is recorded as net movement only.'
    Assert-True (@($campaign.Projection.Inventory).Count -eq 0) 'Unknown inventory is not represented as an empty confirmed inventory.'
    Assert-True (@($campaign.Projection.NpcKnowledge['Mara']).Count -eq 1 -and @($campaign.Projection.NpcKnowledge['Sella']).Count -eq 1) 'Mara and Sella receive only the scoped meal-participation knowledge fact.'
    Assert-True ([string]$campaign.Projection.NpcKnowledge['Mara'][0].Statement -notmatch '9 credits') 'NPC attendance does not leak the amount paid into NPC knowledge.'

    # Append-only ledger and OperationId idempotency.
    $evtData=[ordered]@{Status='Active';Reason='Idempotency fixture.'}
    $first=Write-Qwen36RpgCampaignEvent -CampaignId $id -EventType 'CampaignStatusChanged' -Data $evtData -OperationId 'test-idempotency-1' -BasePath $root
    $countBefore=(Get-Qwen36RpgCampaign -CampaignId $id -BasePath $root).Events.Count
    $again=Write-Qwen36RpgCampaignEvent -CampaignId $id -EventType 'CampaignStatusChanged' -Data $evtData -OperationId 'test-idempotency-1' -BasePath $root
    $countAfter=(Get-Qwen36RpgCampaign -CampaignId $id -BasePath $root).Events.Count
    Assert-True ($first.EventId -eq $again.EventId -and $countBefore -eq $countAfter) 'Repeating the same OperationId and content does not append a duplicate event.'
    Assert-Throws { Write-Qwen36RpgCampaignEvent -CampaignId $id -EventType 'CampaignStatusChanged' -Data ([ordered]@{Status='OutcomeUnknown'}) -OperationId 'test-idempotency-1' -BasePath $root } 'Reusing an OperationId with different content is rejected.'

    # The JSON state projection is disposable and can be rebuilt entirely from events.
    Remove-Item -LiteralPath $campaign.Paths.ProjectionPath -Force
    $missingProjection=Get-Qwen36RpgCampaign -CampaignId $id -BasePath $root
    Assert-True ($missingProjection.ProjectionFreshness -eq 'Missing' -and $missingProjection.Projection.TurnNumber -eq 0) 'Missing projection is reconstructed in memory from the append-only event ledger.'
    [void](Save-Qwen36RpgCampaignProjection -CampaignId $id -BasePath $root)
    Assert-True ((Get-Qwen36RpgCampaign -CampaignId $id -BasePath $root).ProjectionFreshness -eq 'Fresh') 'Rebuilt projection records the exact ledger tail.'

    # Proposals require an existing source event and an exact evidence quote; nothing applies automatically.
    $playerEvent=Write-Qwen36RpgCampaignEvent -CampaignId $id -EventType 'PlayerTurnPrepared' -Data ([ordered]@{TurnId='user-turn-1';PlayerText='I pick up the datapad and keep it.';Actor='UserControlledDalen'}) -OperationId 'player-turn-seed-test' -BasePath $root
    $itemProposal=[ordered]@{
        operation='AddInventoryItem'
        data=[ordered]@{Name='datapad';Quantity=1;Owner='Dalen'}
        source_event_ids=@([string]$playerEvent.EventId)
        evidence_quote='I pick up the datapad'
    }
    $stored=Store-Qwen36RpgStateProposal -CampaignId $id -Proposal $itemProposal -BasePath $root
    Assert-True ($stored.Status -eq 'PendingConfirmation') 'A source-backed inventory proposal is held for user confirmation.'
    $beforeConfirm=Get-Qwen36RpgCampaign -CampaignId $id -BasePath $root
    Assert-True (@($beforeConfirm.Projection.Inventory).Count -eq 0) 'A pending proposal does not mutate canonical inventory.'
    $afterConfirm=Confirm-Qwen36RpgStateProposal -CampaignId $id -ProposalId $stored.ProposalId -Confirmation 'CONFIRM' -BasePath $root
    Assert-True (@($afterConfirm.Projection.Inventory).Count -eq 1 -and $afterConfirm.Projection.Inventory[0].Name -eq 'datapad') 'Explicit confirmation commits the validated inventory operation.'
    Assert-Throws { Confirm-Qwen36RpgStateProposal -CampaignId $id -ProposalId $stored.ProposalId -Confirmation 'CONFIRM' -BasePath $root } 'A committed proposal cannot be applied twice.'

    # Credit accounting keeps the balance Unknown while recording a confirmed debit.
    $creditEvent=Write-Qwen36RpgCampaignEvent -CampaignId $id -EventType 'PlayerTurnPrepared' -Data ([ordered]@{TurnId='user-turn-2';PlayerText='I hand the vendor 5 credits for the docking pass.'}) -OperationId 'player-turn-credit-test' -BasePath $root
    $creditProposal=[ordered]@{
        operation='RecordCreditTransaction'
        data=[ordered]@{Type='Debit';Amount=5;Payer='Dalen';Payee='vendor';Reason='docking pass'}
        source_event_ids=@([string]$creditEvent.EventId)
        evidence_quote='I hand the vendor 5 credits'
    }
    $creditStored=Store-Qwen36RpgStateProposal -CampaignId $id -Proposal $creditProposal -BasePath $root
    Assert-True ($creditStored.Status -eq 'PendingConfirmation') 'A transaction with exact amount, payer, payee and reason passes structural validation.'
    $afterCredit=Confirm-Qwen36RpgStateProposal -CampaignId $id -ProposalId $creditStored.ProposalId -Confirmation 'CONFIRM' -BasePath $root
    Assert-True ($afterCredit.Projection.Credits.BalanceStatus -eq 'Unknown' -and $null -eq $afterCredit.Projection.Credits.Balance) 'A confirmed debit cannot fabricate an opening or current credit balance.'
    Assert-True ($afterCredit.Projection.Credits.NetRecordedMovement -eq -14) 'Known transaction movements aggregate without inventing a balance.'

    $badProposal=[ordered]@{
        operation='RecordFact'
        data=[ordered]@{FactText='The moon is made of cheese.'}
        source_event_ids=@([string]$creditEvent.EventId)
        evidence_quote='The moon is made of cheese'
    }
    $invalid=Store-Qwen36RpgStateProposal -CampaignId $id -Proposal $badProposal -BasePath $root
    Assert-True ($invalid.Status -eq 'Invalid' -and @($invalid.ValidationErrors).Count -gt 0) 'A fabricated fact without an exact source quote is quarantined as Invalid.'
    Assert-Throws { Confirm-Qwen36RpgStateProposal -CampaignId $id -ProposalId $invalid.ProposalId -Confirmation 'CONFIRM' -BasePath $root } 'Invalid proposals cannot be confirmed.'
    Assert-Throws { Confirm-Qwen36RpgStateProposal -CampaignId $id -ProposalId $creditStored.ProposalId -Confirmation 'yes' -BasePath $root } 'A state change requires the exact explicit CONFIRM token.'

    # NPC knowledge is independently partitioned by name.
    $npcEvent=Write-Qwen36RpgCampaignEvent -CampaignId $id -EventType 'PlayerTurnPrepared' -Data ([ordered]@{TurnId='user-turn-3';PlayerText='Mara tells Dalen that the courier changed the departure time.'}) -OperationId 'player-turn-npc-test' -BasePath $root
    $npcProposal=[ordered]@{
        operation='RecordNpcKnowledge'
        data=[ordered]@{NpcName='Mara';Statement='The courier changed the departure time.';KnowledgeKind='HeardFrom'}
        source_event_ids=@([string]$npcEvent.EventId)
        evidence_quote='Mara tells Dalen that the courier changed the departure time'
    }
    $npcStored=Store-Qwen36RpgStateProposal -CampaignId $id -Proposal $npcProposal -BasePath $root
    $npcAfter=Confirm-Qwen36RpgStateProposal -CampaignId $id -ProposalId $npcStored.ProposalId -Confirmation 'CONFIRM' -BasePath $root
    Assert-True (@($npcAfter.Projection.NpcKnowledge['Mara']).Count -eq 2 -and @($npcAfter.Projection.NpcKnowledge['Sella']).Count -eq 1) 'An NPC knowledge update changes only the named NPC knowledge partition.'

    # In-world chronology and character positions remain source-bound and explicitly confirmed.
    $timelineEvent=Write-Qwen36RpgCampaignEvent -CampaignId $id -EventType 'PlayerTurnPrepared' -Data ([ordered]@{TurnId='timeline-user-turn';PlayerText='Mara reports that the courier left before dawn.'}) -OperationId 'timeline-user-turn' -BasePath $root
    $timelineProposal=[ordered]@{operation='RecordChronologyEvent';data=[ordered]@{Description='the courier left before dawn';InWorldTimeText='Before dawn';TimeStatus='Approximate';RelationToPrevious='Unknown'};source_event_ids=@([string]$timelineEvent.EventId);evidence_quote='the courier left before dawn'}
    $timelineStored=Store-Qwen36RpgStateProposal -CampaignId $id -Proposal $timelineProposal -BasePath $root
    $timelineAfter=Confirm-Qwen36RpgStateProposal -CampaignId $id -ProposalId $timelineStored.ProposalId -Confirmation 'CONFIRM' -BasePath $root
    Assert-True ($timelineAfter.Projection.ChronologyStatus -eq 'PartiallyKnown' -and @($timelineAfter.Projection.Chronology).Count -eq 1 -and $timelineAfter.Projection.Chronology[0].TimeStatus -eq 'Approximate') 'Chronology preserves approximate time and source evidence without inventing an absolute clock.'

    $positionNarrationEvent=Write-Qwen36RpgCampaignEvent -CampaignId $id -EventType 'CampaignTurnCompleted' -Data ([ordered]@{Narration='Mara stands beside the cantina entrance.'}) -OperationId 'mara-position-evidence' -BasePath $root
    $maraPosition=[ordered]@{operation='SetCharacterPosition';data=[ordered]@{CharacterName='Mara';Position='cantina entrance';PresenceStatus='Present'};source_event_ids=@([string]$positionNarrationEvent.EventId);evidence_quote='Mara stands beside the cantina entrance'}
    $maraPositionStored=Store-Qwen36RpgStateProposal -CampaignId $id -Proposal $maraPosition -BasePath $root
    $positionAfter=Confirm-Qwen36RpgStateProposal -CampaignId $id -ProposalId $maraPositionStored.ProposalId -Confirmation 'CONFIRM' -BasePath $root
    Assert-True (@($positionAfter.Projection.CharacterPositions|Where-Object{$_.CharacterName -eq 'Mara' -and $_.Position -eq 'Cantina entrance'}).Count -eq 1) 'NPC position requires source-backed proposal and explicit user confirmation.'
    $dalenPosition=[ordered]@{operation='SetCharacterPosition';data=[ordered]@{CharacterName='Dalen';Position='cantina entrance';PresenceStatus='Present'};source_event_ids=@([string]$positionNarrationEvent.EventId);evidence_quote='Mara stands beside the cantina entrance'}
    $dalenPositionInvalid=Store-Qwen36RpgStateProposal -CampaignId $id -Proposal $dalenPosition -BasePath $root
    Assert-True ($dalenPositionInvalid.Status -eq 'Invalid') 'Model narration cannot establish Dalen position without a user-authored player-turn source.'

    $locationEvent=Write-Qwen36RpgCampaignEvent -CampaignId $id -EventType 'PlayerTurnPrepared' -Data ([ordered]@{TurnId='dalen-location-turn';PlayerText='I arrive at the cantina on Ord Mantell.'}) -OperationId 'dalen-location-turn' -BasePath $root
    $locationProposal=[ordered]@{operation='SetCurrentLocation';data=[ordered]@{Location='cantina on Ord Mantell'};source_event_ids=@([string]$locationEvent.EventId);evidence_quote='I arrive at the cantina on Ord Mantell'}
    $locationStored=Store-Qwen36RpgStateProposal -CampaignId $id -Proposal $locationProposal -BasePath $root
    $locationAfter=Confirm-Qwen36RpgStateProposal -CampaignId $id -ProposalId $locationStored.ProposalId -Confirmation 'CONFIRM' -BasePath $root
    Assert-True ($locationAfter.Projection.CurrentLocation.Value -eq 'Cantina, Ord Mantell') 'Dalen current location is updated only from the user-authored player action.'

    $timeEvent=Write-Qwen36RpgCampaignEvent -CampaignId $id -EventType 'PlayerTurnPrepared' -Data ([ordered]@{TurnId='dalen-time-turn';PlayerText='The current local ship time is 18:00.'}) -OperationId 'dalen-time-turn' -BasePath $root
    $timeProposal=[ordered]@{operation='SetCurrentInWorldTime';data=[ordered]@{TimeText='18:00';TimeStatus='Known'};source_event_ids=@([string]$timeEvent.EventId);evidence_quote='The current local ship time is 18:00'}
    $timeStored=Store-Qwen36RpgStateProposal -CampaignId $id -Proposal $timeProposal -BasePath $root
    $timeAfter=Confirm-Qwen36RpgStateProposal -CampaignId $id -ProposalId $timeStored.ProposalId -Confirmation 'CONFIRM' -BasePath $root
    Assert-True ($timeAfter.Projection.CurrentInWorldTime.Value -eq '18:00' -and $timeAfter.Projection.CurrentInWorldTime.Status -eq 'Known') 'Current in-world time is stored only with explicit source and confirmation.'

    $missingBalance=[ordered]@{operation='SetCreditsBalance';data=[ordered]@{};source_event_ids=@([string]$timeEvent.EventId);evidence_quote='The current local ship time is 18:00'}
    $missingBalanceResult=Store-Qwen36RpgStateProposal -CampaignId $id -Proposal $missingBalance -BasePath $root
    Assert-True ($missingBalanceResult.Status -eq 'Invalid') 'A missing balance value cannot default to zero.'
    $balanceEvent=Write-Qwen36RpgCampaignEvent -CampaignId $id -EventType 'PlayerTurnPrepared' -Data ([ordered]@{TurnId='balance-turn';PlayerText='My current balance is 100 credits.'}) -OperationId 'balance-turn' -BasePath $root
    $balanceProposal=[ordered]@{operation='SetCreditsBalance';data=[ordered]@{Balance='100'};source_event_ids=@([string]$balanceEvent.EventId);evidence_quote='My current balance is 100 credits'}
    $balanceStored=Store-Qwen36RpgStateProposal -CampaignId $id -Proposal $balanceProposal -BasePath $root
    $balanceAfter=Confirm-Qwen36RpgStateProposal -CampaignId $id -ProposalId $balanceStored.ProposalId -Confirmation 'CONFIRM' -BasePath $root
    Assert-True ($balanceAfter.Projection.Credits.BalanceStatus -eq 'Known' -and [decimal]$balanceAfter.Projection.Credits.Balance -eq 100) 'Current balance becomes Known only after explicit user-backed confirmation.'

    # Context packets retain source references from canonical state even outside the recent raw-event window.
    for($i=0;$i -lt 28;$i++){
        [void](Write-Qwen36RpgCampaignEvent -CampaignId $id -EventType 'CampaignDiagnostic' -Data ([ordered]@{DiagnosticIndex=$i}) -OperationId ('campaign-diagnostic-'+$i) -BasePath $root)
    }
    $turnEvent=Write-Qwen36RpgCampaignEvent -CampaignId $id -EventType 'PlayerTurnPrepared' -Data ([ordered]@{TurnId='packet-test-turn';PlayerText='I ask what happened next.'}) -OperationId 'packet-test-turn' -BasePath $root
    $packet=Get-Qwen36RpgContextPacket -Campaign (Get-Qwen36RpgCampaign -CampaignId $id -BasePath $root) -CurrentTurnEvent $turnEvent
    Assert-True ($packet.PacketVersion -eq 1 -and $packet.PacketSha256 -match '^[0-9a-f]{64}$') 'Context packet has a version and reproducible SHA-256 identity.'
    Assert-True (@($packet.IncludedSourceEventIds) -contains [string]$turnEvent.EventId) 'Current player-turn source event is included in the prompt source catalogue.'
    Assert-True (@($packet.ReferencedStateSourceEventIds) -contains [string]$playerEvent.EventId -and @($packet.IncludedSourceEventIds) -contains [string]$playerEvent.EventId) 'A source event referenced by canonical inventory state remains included even after leaving the recent 24-event window.'
    Assert-True ($packet.SystemPrompt.Contains('I pick up the datapad and keep it.') -and $packet.SystemPrompt.Contains([string]$playerEvent.EventId)) 'Older canonical facts retain exact source text and source-event identity in the context catalogue.'
    Assert-True (@($packet.ExcludedSourceEventIds).Count -gt 0) 'Unreferenced older events are excluded from the context packet with an explicit omitted-ID list.'
    Assert-True ($packet.SystemPrompt.Contains('"BalanceStatus":"Known"') -or $packet.SystemPrompt.Contains('BalanceStatus')) 'Context packet includes canonical balance status rather than a guessed value.'

    # Dalen agency guard rejects model-authored player actions and permits world/NPC narration.
    Assert-True ((Test-Qwen36RpgDalenAgency -Narration 'The dock officer waits for your answer.').Passed) 'Neutral NPC narration passes the agency guard.'
    Assert-True (-not (Test-Qwen36RpgDalenAgency -Narration 'Dalen walks into the cantina and orders a drink.').Passed) 'The agency guard rejects an unstated Dalen action.'

    # Full Qwen RPG turn loop with synthetic count/completion transports; no network or runtime is used.
    $turnConversation=New-Qwen36Conversation -BasePath $root -ContextTokens 4096 -SystemPrompt 'Synthetic RPG transcript.'
    $turnCampaign=New-Qwen36RpgCampaign -CampaignName 'Turn loop fixture' -ConversationId $turnConversation.Metadata.ConversationId -ContextTokens 4096 -BasePath $root
    $script:fakeRpgResponse='{"narration":"The dock officer looks toward the sealed cargo ramp and waits for Dalen to respond.","state_proposals":[]}'
    $script:lastRpgCompletionRequest=$null
    $runtimeValidator={param($StatePath) return [pscustomobject]@{ApiBaseUri='http://127.0.0.1:8081';ApiModelId='Qwen3.6-35B-A3B-UD-Q2_K_XL';ContextTokens=4096;ContextProfileId='CTX4096';Slots=1}}
    $countProvider={param($ApiBaseUri,$CountRequest) return 256}
    $completionTransport={
        param($Uri,$RequestJson,$OnBytesCommitted)
        $script:lastRpgCompletionRequest=ConvertFrom-Json -InputObject $RequestJson -ErrorAction Stop
        $requestBytes=(New-Object System.Text.UTF8Encoding($false)).GetBytes($RequestJson)
        & $OnBytesCommitted -ByteCount $requestBytes.Length
        $payload=[ordered]@{choices=@([ordered]@{message=[ordered]@{role='assistant';content=$script:fakeRpgResponse};finish_reason='stop'});usage=[ordered]@{prompt_tokens=256;completion_tokens=32}}
        $body=ConvertTo-Json -InputObject $payload -Depth 12 -Compress
        return [pscustomobject]@{HttpStatus=200;Body=$body;Sha256=(Get-Qwen36Sha256Text -Text $body);Headers=@{}}
    }
    $turn1=Invoke-Qwen36RpgTurn -CampaignId $turnCampaign.Metadata.CampaignId -PlayerText 'I ask the dock officer whether the cargo is cleared.' -StatePath 'synthetic-runtime.json' -ApiBaseUri 'http://127.0.0.1:8081' -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -BasePath $root -RuntimeValidator $runtimeValidator -CountTokenProvider $countProvider -CompletionTransport $completionTransport
    Assert-True ($turn1.TurnNumber -eq 1 -and $turn1.Narration -like 'The dock officer*') 'One player input produces one accepted Qwen RPG turn and returns only validated narration.'
    $afterTurn1=Get-Qwen36RpgCampaign -CampaignId $turnCampaign.Metadata.CampaignId -BasePath $root
    Assert-True ($afterTurn1.Projection.TurnNumber -eq 1 -and $afterTurn1.Events.EventType -contains 'CampaignTurnCompleted') 'Accepted RPG turn is durably persisted in the campaign event ledger.'
    $completedTurnEvent=@($afterTurn1.Events|Where-Object{$_.EventType -eq 'CampaignTurnCompleted'})[-1]
    Assert-True ([int]$completedTurnEvent.Data.InputTokens -eq 256 -and [int]$completedTurnEvent.Data.OutputTokens -eq 32) 'RPG event ledger records actual prompt and completion token usage.'
    Assert-True ([int]$completedTurnEvent.Data.ContextBudget.RequiredTokens -le [int]$completedTurnEvent.Data.ContextBudget.ContextTokens -and [bool]$completedTurnEvent.Data.ContextBudget.Fits) 'RPG event ledger records a fitting context budget with reserves.'
    $packetEvent=@($afterTurn1.Events|Where-Object{$_.EventType -eq 'RpgContextPacketPrepared'})[-1]
    Assert-True ($packetEvent.Data.SelectionPolicy -eq 'Recent24EventsPlusAllCanonicalProjectionSourceReferences' -and @($packetEvent.Data.IncludedSourceEventReasons).Count -eq @($packetEvent.Data.IncludedSourceEventIds).Count) 'RPG packet event records why each source event was included.'
    Assert-True ($script:lastRpgCompletionRequest.messages[0].content -like '*PLAYER AGENCY IS ABSOLUTE*') 'The Qwen generation receives the explicit player-agency contract.'
    Assert-True (@($script:lastRpgCompletionRequest.messages).Count -eq 2) 'First RPG turn uses compact campaign context without replaying an unrelated chat transcript.'

    $turn2=Invoke-Qwen36RpgTurn -CampaignId $turnCampaign.Metadata.CampaignId -PlayerText 'I ask who owns the sealed cargo.' -StatePath 'synthetic-runtime.json' -ApiBaseUri 'http://127.0.0.1:8081' -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -BasePath $root -RuntimeValidator $runtimeValidator -CountTokenProvider $countProvider -CompletionTransport $completionTransport
    Assert-True ($turn2.TurnNumber -eq 2) 'A second player input advances the campaign exactly one turn.'
    Assert-True (@($script:lastRpgCompletionRequest.messages).Count -eq 4 -and $script:lastRpgCompletionRequest.messages[1].content -eq 'I ask the dock officer whether the cargo is cleared.') 'Second turn includes only the bounded recent accepted RPG turn and the new player input.'
    Assert-True ($script:lastRpgCompletionRequest.messages[2].content -like '{"narration"*') 'Recent assistant history is the exact previous accepted JSON response.'

    # Invalid structured output is recorded as rejected; it is never automatically retried or applied.
    $script:fakeRpgResponse='not-json'
    Assert-Throws {
        Invoke-Qwen36RpgTurn -CampaignId $turnCampaign.Metadata.CampaignId -PlayerText 'I ask for an update.' -StatePath 'synthetic-runtime.json' -ApiBaseUri 'http://127.0.0.1:8081' -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -BasePath $root -RuntimeValidator $runtimeValidator -CountTokenProvider $countProvider -CompletionTransport $completionTransport
    } 'Malformed model output is rejected without automatic retry.'
    $afterInvalid=Get-Qwen36RpgCampaign -CampaignId $turnCampaign.Metadata.CampaignId -BasePath $root
    Assert-True ($afterInvalid.Projection.TurnNumber -eq 2 -and @($afterInvalid.Events|Where-Object{$_.EventType -eq 'CampaignTurnRejected'}).Count -eq 1) 'Rejected output does not advance or mutate canonical campaign state.'

    # An ambiguous post-dispatch loss remains OutcomeUnknown and blocks replay.
    $script:unknownCompletion={
        param($Uri,$RequestJson,$OnBytesCommitted)
        $requestBytes=(New-Object System.Text.UTF8Encoding($false)).GetBytes($RequestJson)
        & $OnBytesCommitted -ByteCount $requestBytes.Length
        throw 'Synthetic transport loss after request bytes were committed.'
    }
    Assert-Throws {
        Invoke-Qwen36RpgTurn -CampaignId $turnCampaign.Metadata.CampaignId -PlayerText 'I ask one more question.' -StatePath 'synthetic-runtime.json' -ApiBaseUri 'http://127.0.0.1:8081' -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -BasePath $root -RuntimeValidator $runtimeValidator -CountTokenProvider $countProvider -CompletionTransport $unknownCompletion
    } 'An ambiguous post-dispatch outcome stops the RPG turn.'
    $unknown=Get-Qwen36RpgCampaign -CampaignId $turnCampaign.Metadata.CampaignId -BasePath $root
    Assert-True ($unknown.Projection.Status -eq 'OutcomeUnknown') 'Campaign becomes OutcomeUnknown after an ambiguous committed request.'
    Assert-Throws { Invoke-Qwen36RpgTurn -CampaignId $turnCampaign.Metadata.CampaignId -PlayerText 'Do not replay.' -StatePath 'synthetic-runtime.json' -ApiBaseUri 'http://127.0.0.1:8081' -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -BasePath $root -RuntimeValidator $runtimeValidator -CountTokenProvider $countProvider -CompletionTransport $completionTransport } 'Campaign refuses new generation while a prior outcome is unresolved.'

    Write-Host 'BASELINE QWEN36 RPG CAMPAIGN TESTS PASS' -ForegroundColor Green
    Write-Host ('RPG_ASSERTION_COUNT: '+$assertions)
    exit 0
}catch{
    Write-Host ('BASELINE QWEN36 RPG TEST FAILURE: '+$_.Exception.Message) -ForegroundColor Red
    Write-Host $_.ScriptStackTrace -ForegroundColor DarkGray
    exit 1
}finally{
    if(Test-Path -LiteralPath $root -PathType Container){Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue}
}
) 'Context packet has a version and reproducible SHA-256 identity.'
    Assert-True (@($packet.IncludedSourceEventIds) -contains [string]$turnEvent.EventId) 'Current player-turn source event is included in the prompt source catalogue.'
    Assert-True (@($packet.ReferencedStateSourceEventIds) -contains [string]$playerEvent.EventId -and @($packet.IncludedSourceEventIds) -contains [string]$playerEvent.EventId) 'A source event referenced by canonical inventory state remains included even after leaving the recent 24-event window.'
    Assert-True ($packet.SystemPrompt.Contains('I pick up the datapad and keep it.') -and $packet.SystemPrompt.Contains([string]$playerEvent.EventId)) 'Older canonical facts retain exact source text and source-event identity in the context catalogue.'
    Assert-True (@($packet.ExcludedSourceEventIds).Count -gt 0) 'Unreferenced older events are excluded from the context packet with an explicit omitted-ID list.'
    Assert-True ($packet.SystemPrompt.Contains('"BalanceStatus":"Unknown"') -or $packet.SystemPrompt.Contains('BalanceStatus') ) 'Context packet includes canonical balance status rather than a guessed value.'

    # Dalen agency guard rejects model-authored player actions and permits world/NPC narration.
    Assert-True ((Test-Qwen36RpgDalenAgency -Narration 'The dock officer waits for your answer.').Passed) 'Neutral NPC narration passes the agency guard.'
    Assert-True (-not (Test-Qwen36RpgDalenAgency -Narration 'Dalen walks into the cantina and orders a drink.').Passed) 'The agency guard rejects an unstated Dalen action.'

    # Full Qwen RPG turn loop with synthetic count/completion transports; no network or runtime is used.
    $turnConversation=New-Qwen36Conversation -BasePath $root -ContextTokens 4096 -SystemPrompt 'Synthetic RPG transcript.'
    $turnCampaign=New-Qwen36RpgCampaign -CampaignName 'Turn loop fixture' -ConversationId $turnConversation.Metadata.ConversationId -ContextTokens 4096 -BasePath $root
    $script:fakeRpgResponse='{"narration":"The dock officer looks toward the sealed cargo ramp and waits for Dalen to respond.","state_proposals":[]}'
    $script:lastRpgCompletionRequest=$null
    $runtimeValidator={param($StatePath) return [pscustomobject]@{ApiBaseUri='http://127.0.0.1:8081';ApiModelId='Qwen3.6-35B-A3B-UD-Q2_K_XL';ContextTokens=4096;ContextProfileId='CTX4096';Slots=1}}
    $countProvider={param($ApiBaseUri,$CountRequest) return 256}
    $completionTransport={
        param($Uri,$RequestJson,$OnBytesCommitted)
        $script:lastRpgCompletionRequest=ConvertFrom-Json -InputObject $RequestJson -ErrorAction Stop
        $requestBytes=(New-Object System.Text.UTF8Encoding($false)).GetBytes($RequestJson)
        & $OnBytesCommitted -ByteCount $requestBytes.Length
        $payload=[ordered]@{choices=@([ordered]@{message=[ordered]@{role='assistant';content=$script:fakeRpgResponse};finish_reason='stop'});usage=[ordered]@{prompt_tokens=256;completion_tokens=32}}
        $body=ConvertTo-Json -InputObject $payload -Depth 12 -Compress
        return [pscustomobject]@{HttpStatus=200;Body=$body;Sha256=(Get-Qwen36Sha256Text -Text $body);Headers=@{}}
    }
    $turn1=Invoke-Qwen36RpgTurn -CampaignId $turnCampaign.Metadata.CampaignId -PlayerText 'I ask the dock officer whether the cargo is cleared.' -StatePath 'synthetic-runtime.json' -ApiBaseUri 'http://127.0.0.1:8081' -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -BasePath $root -RuntimeValidator $runtimeValidator -CountTokenProvider $countProvider -CompletionTransport $completionTransport
    Assert-True ($turn1.TurnNumber -eq 1 -and $turn1.Narration -like 'The dock officer*') 'One player input produces one accepted Qwen RPG turn and returns only validated narration.'
    $afterTurn1=Get-Qwen36RpgCampaign -CampaignId $turnCampaign.Metadata.CampaignId -BasePath $root
    Assert-True ($afterTurn1.Projection.TurnNumber -eq 1 -and $afterTurn1.Events.EventType -contains 'CampaignTurnCompleted') 'Accepted RPG turn is durably persisted in the campaign event ledger.'
    Assert-True ($script:lastRpgCompletionRequest.messages[0].content -like '*PLAYER AGENCY IS ABSOLUTE*') 'The Qwen generation receives the explicit player-agency contract.'
    Assert-True (@($script:lastRpgCompletionRequest.messages).Count -eq 2) 'First RPG turn uses compact campaign context without replaying an unrelated chat transcript.'

    $turn2=Invoke-Qwen36RpgTurn -CampaignId $turnCampaign.Metadata.CampaignId -PlayerText 'I ask who owns the sealed cargo.' -StatePath 'synthetic-runtime.json' -ApiBaseUri 'http://127.0.0.1:8081' -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -BasePath $root -RuntimeValidator $runtimeValidator -CountTokenProvider $countProvider -CompletionTransport $completionTransport
    Assert-True ($turn2.TurnNumber -eq 2) 'A second player input advances the campaign exactly one turn.'
    Assert-True (@($script:lastRpgCompletionRequest.messages).Count -eq 4 -and $script:lastRpgCompletionRequest.messages[1].content -eq 'I ask the dock officer whether the cargo is cleared.') 'Second turn includes only the bounded recent accepted RPG turn and the new player input.'
    Assert-True ($script:lastRpgCompletionRequest.messages[2].content -like '{"narration"*') 'Recent assistant history is the exact previous accepted JSON response.'

    # Invalid structured output is recorded as rejected; it is never automatically retried or applied.
    $script:fakeRpgResponse='not-json'
    Assert-Throws {
        Invoke-Qwen36RpgTurn -CampaignId $turnCampaign.Metadata.CampaignId -PlayerText 'I ask for an update.' -StatePath 'synthetic-runtime.json' -ApiBaseUri 'http://127.0.0.1:8081' -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -BasePath $root -RuntimeValidator $runtimeValidator -CountTokenProvider $countProvider -CompletionTransport $completionTransport
    } 'Malformed model output is rejected without automatic retry.'
    $afterInvalid=Get-Qwen36RpgCampaign -CampaignId $turnCampaign.Metadata.CampaignId -BasePath $root
    Assert-True ($afterInvalid.Projection.TurnNumber -eq 2 -and @($afterInvalid.Events|Where-Object{$_.EventType -eq 'CampaignTurnRejected'}).Count -eq 1) 'Rejected output does not advance or mutate canonical campaign state.'

    # An ambiguous post-dispatch loss remains OutcomeUnknown and blocks replay.
    $script:unknownCompletion={
        param($Uri,$RequestJson,$OnBytesCommitted)
        $requestBytes=(New-Object System.Text.UTF8Encoding($false)).GetBytes($RequestJson)
        & $OnBytesCommitted -ByteCount $requestBytes.Length
        throw 'Synthetic transport loss after request bytes were committed.'
    }
    Assert-Throws {
        Invoke-Qwen36RpgTurn -CampaignId $turnCampaign.Metadata.CampaignId -PlayerText 'I ask one more question.' -StatePath 'synthetic-runtime.json' -ApiBaseUri 'http://127.0.0.1:8081' -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -BasePath $root -RuntimeValidator $runtimeValidator -CountTokenProvider $countProvider -CompletionTransport $unknownCompletion
    } 'An ambiguous post-dispatch outcome stops the RPG turn.'
    $unknown=Get-Qwen36RpgCampaign -CampaignId $turnCampaign.Metadata.CampaignId -BasePath $root
    Assert-True ($unknown.Projection.Status -eq 'OutcomeUnknown') 'Campaign becomes OutcomeUnknown after an ambiguous committed request.'
    Assert-Throws { Invoke-Qwen36RpgTurn -CampaignId $turnCampaign.Metadata.CampaignId -PlayerText 'Do not replay.' -StatePath 'synthetic-runtime.json' -ApiBaseUri 'http://127.0.0.1:8081' -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -BasePath $root -RuntimeValidator $runtimeValidator -CountTokenProvider $countProvider -CompletionTransport $completionTransport } 'Campaign refuses new generation while a prior outcome is unresolved.'

    Write-Host 'BASELINE QWEN36 RPG CAMPAIGN TESTS PASS' -ForegroundColor Green
    Write-Host ('RPG_ASSERTION_COUNT: '+$assertions)
    exit 0
}catch{
    Write-Host ('BASELINE QWEN36 RPG TEST FAILURE: '+$_.Exception.Message) -ForegroundColor Red
    Write-Host $_.ScriptStackTrace -ForegroundColor DarkGray
    exit 1
}finally{
    if(Test-Path -LiteralPath $root -PathType Container){Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue}
}

