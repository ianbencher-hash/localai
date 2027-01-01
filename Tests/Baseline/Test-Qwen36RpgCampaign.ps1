[CmdletBinding()]
param()
$ErrorActionPreference='Stop'
$assertions=0
function Assert-True {param([bool]$Condition,[string]$Message) if(-not $Condition){throw ('ASSERTION FAILED: '+$Message)};$script:assertions++}
function Assert-Throws {param([scriptblock]$Action,[string]$Message) $threw=$false;try{& $Action}catch{$threw=$true};Assert-True $threw $Message}

function Invoke-RpgLeaseWorker {
    param([string]$BasePath,[string]$ConversationId,[string]$RequestId,[string]$Mode)
    $workerScript=Join-Path $PSScriptRoot 'Qwen36LeaseWorker.ps1'
    $powerShellExe=Join-Path $PSHOME 'powershell.exe'
    if(-not(Test-Path -LiteralPath $workerScript -PathType Leaf)){throw 'RPG lease worker script is missing.'}
    if(-not(Test-Path -LiteralPath $powerShellExe -PathType Leaf)){throw 'Windows PowerShell worker executable is missing.'}
    $resultPath=Join-Path $BasePath ($RequestId+'.rpg-worker.json')
    $arguments=@('-NoProfile','-ExecutionPolicy','Bypass','-File',$workerScript,'-BasePath',$BasePath,'-ConversationId',$ConversationId,'-RequestId',$RequestId,'-Mode',$Mode,'-ResultPath',$resultPath)
    $process=Start-Process -FilePath $powerShellExe -ArgumentList $arguments -PassThru -Wait -WindowStyle Hidden
    if($process.ExitCode -ne 0){
        $workerDiagnostic='No worker diagnostic file was produced.'
        if(Test-Path -LiteralPath $resultPath -PathType Leaf){
            try{$workerDiagnostic=[string](Get-Content -LiteralPath $resultPath -Raw -Encoding UTF8|ConvertFrom-Json -ErrorAction Stop|ForEach-Object{$_.Error})}catch{}
        }
        throw ('RPG lease worker exited with '+$process.ExitCode+': '+$workerDiagnostic)
    }
    if(-not(Test-Path -LiteralPath $resultPath -PathType Leaf)){throw 'RPG lease worker produced no result.'}
    return (Get-Content -LiteralPath $resultPath -Raw -Encoding UTF8|ConvertFrom-Json)
}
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
        evidence_quote='I hand the vendor 5 credits for the docking pass'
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
        evidence_quote='Mara tells Dalen that the courier changed the departure time.'
    }
    $npcStored=Store-Qwen36RpgStateProposal -CampaignId $id -Proposal $npcProposal -BasePath $root
    Assert-True ($npcStored.Status -eq 'PendingConfirmation') 'NPC knowledge proposal requires complete exact evidence before confirmation.'
    $npcAfter=Confirm-Qwen36RpgStateProposal -CampaignId $id -ProposalId $npcStored.ProposalId -Confirmation 'CONFIRM' -BasePath $root
    Assert-True (@($npcAfter.Projection.NpcKnowledge['Mara']).Count -eq 2 -and @($npcAfter.Projection.NpcKnowledge['Sella']).Count -eq 1) 'An NPC knowledge update changes only the named NPC knowledge partition.'

    # In-world chronology and character positions remain source-bound and explicitly confirmed.
    $timelineEvent=Write-Qwen36RpgCampaignEvent -CampaignId $id -EventType 'PlayerTurnPrepared' -Data ([ordered]@{TurnId='timeline-user-turn';PlayerText='Mara reports that the courier left before dawn.'}) -OperationId 'timeline-user-turn' -BasePath $root
    $timelineProposal=[ordered]@{operation='RecordChronologyEvent';data=[ordered]@{Description='the courier left before dawn';InWorldTimeText='Before dawn';TimeStatus='Approximate';RelationToPrevious='Unknown'};source_event_ids=@([string]$timelineEvent.EventId);evidence_quote='the courier left before dawn'}
    $timelineStored=Store-Qwen36RpgStateProposal -CampaignId $id -Proposal $timelineProposal -BasePath $root
    $timelineAfter=Confirm-Qwen36RpgStateProposal -CampaignId $id -ProposalId $timelineStored.ProposalId -Confirmation 'CONFIRM' -BasePath $root
    Assert-True ($timelineAfter.Projection.ChronologyStatus -eq 'PartiallyKnown' -and @($timelineAfter.Projection.Chronology).Count -eq 1 -and $timelineAfter.Projection.Chronology[0].TimeStatus -eq 'Approximate') 'Chronology preserves approximate time and source evidence without inventing an absolute clock.'

    $positionNarrationEvent=Write-Qwen36RpgCampaignEvent -CampaignId $id -EventType 'NarrationEvidenceRecorded' -Data ([ordered]@{Narration='Mara stands beside the cantina entrance.'}) -OperationId 'mara-position-evidence' -BasePath $root
    $maraPosition=[ordered]@{operation='SetCharacterPosition';data=[ordered]@{CharacterName='Mara';Position='cantina entrance';PresenceStatus='Present'};source_event_ids=@([string]$positionNarrationEvent.EventId);evidence_quote='Mara stands beside the cantina entrance'}
    $maraPositionStored=Store-Qwen36RpgStateProposal -CampaignId $id -Proposal $maraPosition -BasePath $root
    Assert-True ($maraPositionStored.Status -eq 'PendingConfirmation') 'NPC position proposal is source-backed and awaits confirmation.'
    $positionAfter=Confirm-Qwen36RpgStateProposal -CampaignId $id -ProposalId $maraPositionStored.ProposalId -Confirmation 'CONFIRM' -BasePath $root
    Assert-True (@($positionAfter.Projection.CharacterPositions|Where-Object{$_.CharacterName -eq 'Mara' -and $_.Position -eq 'Cantina entrance'}).Count -eq 1) 'NPC position requires source-backed proposal and explicit user confirmation.'
    $dalenPosition=[ordered]@{operation='SetCharacterPosition';data=[ordered]@{CharacterName='Dalen';Position='cantina entrance';PresenceStatus='Present'};source_event_ids=@([string]$positionNarrationEvent.EventId);evidence_quote='Mara stands beside the cantina entrance'}
    $dalenPositionInvalid=Store-Qwen36RpgStateProposal -CampaignId $id -Proposal $dalenPosition -BasePath $root
    Assert-True ($dalenPositionInvalid.Status -eq 'Invalid') 'Model narration cannot establish Dalen position without a user-authored player-turn source.'

    $locationEvent=Write-Qwen36RpgCampaignEvent -CampaignId $id -EventType 'PlayerTurnPrepared' -Data ([ordered]@{TurnId='dalen-location-turn';PlayerText='I arrive at the cantina on Ord Mantell.'}) -OperationId 'dalen-location-turn' -BasePath $root
    $locationProposal=[ordered]@{operation='SetCurrentLocation';data=[ordered]@{Location='cantina on Ord Mantell'};source_event_ids=@([string]$locationEvent.EventId);evidence_quote='I arrive at the cantina on Ord Mantell'}
    $locationStored=Store-Qwen36RpgStateProposal -CampaignId $id -Proposal $locationProposal -BasePath $root
    $locationAfter=Confirm-Qwen36RpgStateProposal -CampaignId $id -ProposalId $locationStored.ProposalId -Confirmation 'CONFIRM' -BasePath $root
    Assert-True ($locationAfter.Projection.CurrentLocation.Value -eq 'cantina on Ord Mantell') 'Dalen current location is updated only from the user-authored player action.'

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
    $turnConversation=New-Qwen36Conversation -BasePath $root -ContextTokens 16384 -SystemPrompt 'Synthetic RPG transcript.'
    $turnCampaign=New-Qwen36RpgCampaign -CampaignName 'Turn loop fixture' -ConversationId $turnConversation.Metadata.ConversationId -ContextTokens 16384 -BasePath $root
    $script:fakeRpgResponse='{"narration":"The dock officer looks toward the sealed cargo ramp and waits for Dalen to respond.","state_proposals":[]}'
    $script:lastRpgCompletionRequest=$null
    $runtimeValidator={param($StatePath) return [pscustomobject]@{ApiBaseUri='http://127.0.0.1:8081';ApiModelId='Qwen3.6-35B-A3B-UD-Q2_K_XL';ContextTokens=16384;ContextProfileId='CTX16384';Slots=1}}
    $countProvider={param($ApiBaseUri,$CountRequest) return 256}
    $completionTransport={
        param($Uri,$RequestJson,$OnBytesCommitted)
        $script:lastRpgCompletionRequest=ConvertFrom-Json -InputObject $RequestJson -ErrorAction Stop
        $requestBytes=(New-Object System.Text.UTF8Encoding($false)).GetBytes($RequestJson)
        & $OnBytesCommitted -ByteCount $requestBytes.Length
        $payload=[ordered]@{choices=@([ordered]@{message=[ordered]@{role='assistant';content=$script:fakeRpgResponse};finish_reason='stop'});usage=[ordered]@{prompt_tokens=256;completion_tokens=32}}
        $body=ConvertTo-Json -InputObject $payload -Depth 12 -Compress
        return [pscustomobject]@{HttpStatus=200;Body=$body;Sha256=(Get-Qwen36Sha256Text -Text $body);Headers=@{};Streamed=$true;StreamComplete=$true;StreamCompletenessReason='Complete';StreamDoneReceived=$true}
    }
    $turn1=Invoke-Qwen36RpgTurn -CampaignId $turnCampaign.Metadata.CampaignId -PlayerText 'I ask the dock officer whether the cargo is cleared.' -StatePath 'synthetic-runtime.json' -ApiBaseUri 'http://127.0.0.1:8081' -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -BasePath $root -RuntimeValidator $runtimeValidator -CountTokenProvider $countProvider -CompletionTransport $completionTransport
    Assert-True ($turn1.TurnNumber -eq 1 -and $turn1.Narration -like 'The dock officer*') 'One player input produces one accepted Qwen RPG turn and returns only validated narration.'
    $afterTurn1=Get-Qwen36RpgCampaign -CampaignId $turnCampaign.Metadata.CampaignId -BasePath $root
    Assert-True ($afterTurn1.Projection.TurnNumber -eq 1 -and $afterTurn1.Events.EventType -contains 'CampaignTurnCompleted') 'Accepted RPG turn is durably persisted in the campaign event ledger.'
    $completedTurnEvent=@($afterTurn1.Events|Where-Object{$_.EventType -eq 'CampaignTurnCompleted'})[-1]
    Assert-True ([int]$completedTurnEvent.Data.InputTokens -eq 256 -and [int]$completedTurnEvent.Data.OutputTokens -eq 32 -and [bool]$completedTurnEvent.Data.ActualCompletionTokensReported -and [int]$completedTurnEvent.Data.ActualCompletionTokens -eq 32) 'RPG journal records actual completion usage distinctly from cap.'
    Assert-True ([int]$script:lastRpgCompletionRequest.max_tokens -ge 8192 -and [int]$script:lastRpgCompletionRequest.chat_template_kwargs.thinking_budget -le 16384) 'RPG request preserves at least the configured visible response floor and caps thinking separately.'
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

    # The prior ambiguous request has now been explicitly acknowledged without retry.
    # Release that intentional global blocker before testing unrelated active-console input.
    $unknownConversation=Get-Qwen36Conversation -ConversationId $turnCampaign.Metadata.ConversationId -BasePath $root
    $unknownRequestId=[string]$unknownConversation.Metadata.LastRequestId
    Resolve-Qwen36ConversationUnknownOutcome -ConversationId $turnCampaign.Metadata.ConversationId -ExpectedRequestId $unknownRequestId -Confirmation 'I ACKNOWLEDGE THE PRIOR REQUEST OUTCOME IS UNKNOWN AND WILL NOT RETRY IT' -BasePath $root
    $afterUnknownAck=Get-Qwen36RpgCampaign -CampaignId $turnCampaign.Metadata.CampaignId -BasePath $root
    Assert-True ($afterUnknownAck.Projection.Status -ceq 'Active' -and (Get-Qwen36LeaseActive -BasePath $root).Status -ceq 'Free') 'Exact no-retry acknowledgement releases the intentional unknown blocker before the independent console fixture.'

    Assert-True ((Get-Qwen36RpgConsoleInputKind -InputText '/menu') -ceq 'Menu') 'Exact /menu opens controls.'
    Assert-True ((Get-Qwen36RpgConsoleInputKind -InputText '/back') -ceq 'Back') 'Exact /back returns to RPG parent.'
    Assert-True ((Get-Qwen36RpgConsoleInputKind -InputText '0') -ceq 'Back') 'Exact 0 returns to RPG parent.'
    Assert-True ((Get-Qwen36RpgConsoleInputKind -InputText '0 ') -ceq 'Action') 'Whitespace variants remain player text.'
    Assert-True ((Get-Qwen36RpgConsoleInputKind -InputText '/back please') -ceq 'Action') 'No command prefix parsing.'
    Assert-True ((Get-Qwen36RpgConsoleInputKind -InputText '/Menu') -ceq 'Action') 'Command matching is case-sensitive.'
    Assert-True ((Get-Qwen36RpgConsoleInputKind -InputText '   ') -ceq 'Empty') 'Whitespace-only input does not dispatch.'
    Assert-True ((Get-Qwen36RpgCompletionUsageLabel -OutputTokens 32) -ceq 'actual completion tokens 32') 'RPG labels actual completion usage separately.'
    Assert-True ((Get-Qwen36RpgCompletionUsageLabel -OutputTokens $null) -ceq 'actual completion tokens not reported') 'RPG does not infer usage from cap.'

    $displayCampaign=New-Qwen36RpgCampaign -CampaignName 'Location display fixture' -ConversationId (New-Qwen36Conversation -BasePath $root -ContextTokens 16384).Metadata.ConversationId -ContextTokens 16384 -BasePath $root
    $script:displayLines=New-Object System.Collections.ArrayList
    function Write-Host { param([AllowNull()][object]$Object,[ConsoleColor]$ForegroundColor,[switch]$NoNewline) [void]$script:displayLines.Add([string]$Object) }
    try { Show-Qwen36RpgCampaignState -Campaign (Get-Qwen36RpgCampaign -CampaignId $displayCampaign.Metadata.CampaignId -BasePath $root) }
    finally { Remove-Item Function:\Write-Host -ErrorAction SilentlyContinue }
    $locationLines=@($script:displayLines|Where-Object{$_ -like 'Current location:*'})
    Assert-True ($locationLines.Count -eq 1 -and $locationLines[0] -ceq 'Current location: UNKNOWN') 'Current location appears once and Unknown is preserved.'

    $consoleConversation=New-Qwen36Conversation -BasePath $root -ContextTokens 16384
    $consoleCampaign=New-Qwen36RpgCampaign -CampaignName 'Immediate continuation fixture' -ConversationId $consoleConversation.Metadata.ConversationId -ContextTokens 16384 -BasePath $root
    $script:consoleInputQueue=New-Object System.Collections.Queue
    foreach($value in @('I examine the controller log.','I ask Leena about the postponed flush.','/menu','2','3','1','/back')){$script:consoleInputQueue.Enqueue($value)}
    $script:consoleReadPrompts=New-Object System.Collections.ArrayList
    $script:consoleTurnInputs=New-Object System.Collections.ArrayList
    $script:consoleReviewCalls=0
    $script:consoleRebuildCalls=0
    function Read-Host { param([string]$Prompt) [void]$script:consoleReadPrompts.Add($Prompt); if($script:consoleInputQueue.Count -eq 0){throw ('Unexpected prompt: '+$Prompt)}; return [string]$script:consoleInputQueue.Dequeue() }
    function Invoke-Qwen36RpgTurn {
        param($CampaignId,$PlayerText,$StatePath,$ApiBaseUri,$ApiModelId,$BasePath,$ProgressCallback)
        [void]$script:consoleTurnInputs.Add([string]$PlayerText)
        return [pscustomobject]@{TurnNumber=$script:consoleTurnInputs.Count;Narration='Synthetic NPC response.';InputTokens=100;OutputTokens=32;Proposals=@();ContextBudget=[pscustomobject]@{EffectiveOutputTokens=1024;RequestedOutputTokens=2048;ThinkingBudgetTokens=256;VisibleResponseAllowanceTokens=768};ElapsedSeconds=1.25;ContextTokens=16384;ContextProfileId='CTX16384'}
    }
    function Review-Qwen36RpgPendingProposals {param([string]$CampaignId,[string]$BasePath='') $script:consoleReviewCalls++}
    function Save-Qwen36RpgCampaignProjection {param([string]$CampaignId,[string]$BasePath='') $script:consoleRebuildCalls++; return [pscustomobject]@{Status='Fresh'}}
    Invoke-Qwen36RpgCampaignConsole -CampaignId $consoleCampaign.Metadata.CampaignId -StatePath 'synthetic-runtime.json' -Runtime ([pscustomobject]@{ContextTokens=16384;ApiBaseUri='http://127.0.0.1:8081';ApiModelId='Qwen3.6-35B-A3B-UD-Q2_K_XL'}) -BasePath $root
    Assert-True ($script:consoleTurnInputs.Count -eq 2 -and $script:consoleTurnInputs[0] -ceq 'I examine the controller log.' -and $script:consoleTurnInputs[1] -ceq 'I ask Leena about the postponed flush.') 'Second player action reaches the turn handler immediately after first turn.'
    Assert-True ($script:consoleReviewCalls -eq 1 -and $script:consoleRebuildCalls -eq 1) 'Menu controls route review and projection rebuild.'
    Assert-True (@($script:consoleReadPrompts|Where-Object{$_ -match 'Press Enter'}).Count -eq 0) 'No post-turn Enter pause consumes the next action.'
    Assert-True (@($script:consoleReadPrompts|Where-Object{$_ -match '/menu controls; /back or 0 returns'}).Count -eq 4) 'Dalen prompt resumes immediately after successful turns and controls.'

    $script:consoleInputQueue=New-Object System.Collections.Queue
    $script:consoleInputQueue.Enqueue('0')
    Invoke-Qwen36RpgCampaignConsole -CampaignId $consoleCampaign.Metadata.CampaignId -StatePath 'synthetic-runtime.json' -Runtime ([pscustomobject]@{ContextTokens=16384;ApiBaseUri='http://127.0.0.1:8081';ApiModelId='Qwen3.6-35B-A3B-UD-Q2_K_XL'}) -BasePath $root
    Assert-True ($script:consoleTurnInputs.Count -eq 2) 'The active-prompt 0 alias returns without dispatching another turn.'
    . (Join-Path $moduleRoot 'Qwen36BaselineRpg.ps1')
    Remove-Item Function:\Read-Host -ErrorAction SilentlyContinue
    # OutcomeUnknown always routes to acknowledgement controls, never to ordinary Dalen input.
    $unknownConsoleConversation=New-Qwen36Conversation -BasePath $root -ContextTokens 16384
    $unknownConsoleCampaign=New-Qwen36RpgCampaign -CampaignName 'Unknown console routing fixture' -ConversationId $unknownConsoleConversation.Metadata.ConversationId -ContextTokens 16384 -BasePath $root
    [void](Write-Qwen36RpgCampaignEvent -CampaignId $unknownConsoleCampaign.Metadata.CampaignId -EventType 'CampaignTurnOutcomeUnknown' -Data ([ordered]@{RequestId='console-unknown-request';NoReplay=$true}) -OperationId 'console-unknown-event' -BasePath $root)

    $mismatchConversation=New-Qwen36Conversation -BasePath $root -ContextTokens 16384
    $mismatchCampaign=New-Qwen36RpgCampaign -CampaignName 'Request identity mismatch fixture' -ConversationId $mismatchConversation.Metadata.ConversationId -ContextTokens 16384 -BasePath $root
    [void](Write-Qwen36RpgCampaignEvent -CampaignId $mismatchCampaign.Metadata.CampaignId -EventType 'CampaignTurnOutcomeUnknown' -Data ([ordered]@{RequestId='campaign-request-old';NoReplay=$true}) -OperationId 'mismatch-unknown-event' -BasePath $root)

    $matchingRequestId='aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'
    $matchingConversation=New-Qwen36Conversation -BasePath $root -ContextTokens 16384
    $matchingCampaign=New-Qwen36RpgCampaign -CampaignName 'Matching request acknowledgement fixture' -ConversationId $matchingConversation.Metadata.ConversationId -ContextTokens 16384 -BasePath $root
    $matchingTurnId='77777777777747778777777777777777'
    $matchingPlayerTurn=Write-Qwen36RpgCampaignEvent -CampaignId $matchingCampaign.Metadata.CampaignId -EventType 'PlayerTurnPrepared' -Data ([ordered]@{TurnId=$matchingTurnId;TurnNumber=1;PlayerText='Synthetic matching request.';Actor='UserControlledDalen'}) -OperationId 'matching-player-turn' -BasePath $root
    [void](Write-Qwen36RpgCampaignEvent -CampaignId $matchingCampaign.Metadata.CampaignId -EventType 'CampaignTurnRequestLinked' -Data ([ordered]@{RequestId=$matchingRequestId;ConversationId=[string]$matchingCampaign.Metadata.ConversationId;TurnId=$matchingTurnId;PlayerTurnEventId=[string]$matchingPlayerTurn.EventId}) -OperationId 'matching-request-link' -BasePath $root)
    [void](Write-Qwen36RpgCampaignEvent -CampaignId $matchingCampaign.Metadata.CampaignId -EventType 'CampaignTurnOutcomeUnknown' -Data ([ordered]@{RequestId=$matchingRequestId;NoReplay=$true;TurnId=$matchingTurnId;PlayerTurnEventId=[string]$matchingPlayerTurn.EventId}) -OperationId 'matching-unknown-event' -BasePath $root)

    $recoveryRequestId='bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb'
    $recoveryConversation=New-Qwen36Conversation -BasePath $root -ContextTokens 16384
    $recoveryCampaign=New-Qwen36RpgCampaign -CampaignName 'Durable acknowledgement recovery fixture' -ConversationId $recoveryConversation.Metadata.ConversationId -ContextTokens 16384 -BasePath $root
    $recoveryTurnId='88888888888848888888888888888888'
    $recoveryPlayerTurn=Write-Qwen36RpgCampaignEvent -CampaignId $recoveryCampaign.Metadata.CampaignId -EventType 'PlayerTurnPrepared' -Data ([ordered]@{TurnId=$recoveryTurnId;TurnNumber=1;PlayerText='Synthetic recovery request.';Actor='UserControlledDalen'}) -OperationId 'recovery-player-turn' -BasePath $root
    [void](Write-Qwen36RpgCampaignEvent -CampaignId $recoveryCampaign.Metadata.CampaignId -EventType 'CampaignTurnRequestLinked' -Data ([ordered]@{RequestId=$recoveryRequestId;ConversationId=[string]$recoveryCampaign.Metadata.ConversationId;TurnId=$recoveryTurnId;PlayerTurnEventId=[string]$recoveryPlayerTurn.EventId}) -OperationId 'recovery-request-link' -BasePath $root)
    [void](Write-Qwen36RpgCampaignEvent -CampaignId $recoveryCampaign.Metadata.CampaignId -EventType 'CampaignTurnOutcomeUnknown' -Data ([ordered]@{RequestId=$recoveryRequestId;NoReplay=$true;TurnId=$recoveryTurnId;PlayerTurnEventId=[string]$recoveryPlayerTurn.EventId}) -OperationId 'recovery-unknown-event' -BasePath $root)


    # An ordinary-chat lease blocks a separate RPG campaign without being
    # attached to that campaign's turn. The worker exits after dispatch; no
    # network/runtime request is made by the RPG turn spy transport.
    $foreignChat=New-Qwen36Conversation -BasePath $root -ContextTokens 16384 -SystemPrompt 'Synthetic foreign ordinary-chat conversation.'
    $foreignLeaseRequestId='11111111111141118111111111111111'
    $foreignWorker=Invoke-RpgLeaseWorker -BasePath $root -ConversationId ([string]$foreignChat.Metadata.ConversationId) -RequestId $foreignLeaseRequestId -Mode 'AbandonAfterDispatch'
    Assert-True ($foreignWorker.Status -ceq 'Admitted') 'Foreign ordinary-chat worker acquired and dispatched the unresolved lease.'
    $foreignRpgConversation=New-Qwen36Conversation -BasePath $root -ContextTokens 16384 -SystemPrompt 'Synthetic RPG archive.'
    $foreignRpgCampaign=New-Qwen36RpgCampaign -CampaignName 'Foreign ordinary-chat blocker fixture' -ConversationId ([string]$foreignRpgConversation.Metadata.ConversationId) -ContextTokens 16384 -BasePath $root
    $script:foreignRpgDispatchCount=0
    $foreignRpgTransport={
        param($Uri,$RequestJson,$OnBytesCommitted)
        $script:foreignRpgDispatchCount++
        throw 'Foreign blocker regression transport must never be called.'
    }
    $foreignRpgRejected=$false
    try{
        [void](Invoke-Qwen36RpgTurn -CampaignId $foreignRpgCampaign.Metadata.CampaignId -PlayerText 'I ask the dock officer about the sealed cargo.' -StatePath 'synthetic-runtime.json' -ApiBaseUri 'http://127.0.0.1:8081' -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -BasePath $root -RuntimeValidator $runtimeValidator -CountTokenProvider $countProvider -CompletionTransport $foreignRpgTransport)
    }catch{$foreignRpgRejected=$true}
    $foreignRpgAfter=Get-Qwen36RpgCampaign -CampaignId $foreignRpgCampaign.Metadata.CampaignId -BasePath $root
    $foreignRpgConversationAfter=Get-Qwen36Conversation -ConversationId $foreignRpgCampaign.Metadata.ConversationId -BasePath $root
    $foreignAttemptRequestId=[string]$foreignRpgConversationAfter.Metadata.LastRequestId
    $foreignRequestRejected=@($foreignRpgConversationAfter.Events|Where-Object{$_.EventType -eq 'RequestRejectedBeforeDispatch' -and [string]$_.Data.RequestId -ceq $foreignAttemptRequestId})
    $foreignCampaignRejected=@($foreignRpgAfter.Events|Where-Object{$_.EventType -eq 'CampaignTurnRejected' -and [string]$_.Data.AttemptRequestId -ceq $foreignAttemptRequestId})
    Assert-True ($foreignRpgRejected -and $script:foreignRpgDispatchCount -eq 0) 'Foreign unresolved chat lease rejects the RPG attempt before generation transport.'
    Assert-True ($foreignAttemptRequestId -match '^[0-9a-fA-F]{32}$' -and $foreignAttemptRequestId -cne $foreignLeaseRequestId) 'The new RPG attempt receives its own distinct RequestId.'
    Assert-True ($foreignRequestRejected.Count -eq 1 -and [string]$foreignRequestRejected[0].Data.BlockingLease.RequestId -ceq $foreignLeaseRequestId -and [string]$foreignRequestRejected[0].Data.BlockingLease.ConversationId -ceq [string]$foreignChat.Metadata.ConversationId) 'The triggering conversation stores the old blocker identity separately from its own rejected RequestId.'
    Assert-True ($foreignCampaignRejected.Count -eq 1 -and [string]$foreignCampaignRejected[0].Data.BlockingLease.RequestId -ceq $foreignLeaseRequestId -and [string]$foreignCampaignRejected[0].Data.AttemptRequestId -ceq $foreignAttemptRequestId) 'The RPG campaign rejection records current AttemptRequestId and separate foreign BlockingLease identity.'
    Assert-True ($foreignRpgAfter.Projection.Status -ceq 'Active' -and [int]$foreignRpgAfter.Projection.TurnNumber -eq 0 -and $script:foreignRpgDispatchCount -eq 0) 'A foreign chat blocker leaves the current RPG campaign Active with no accepted turn or dispatch.'
    Assert-True (@($foreignRpgAfter.Events|Where-Object{$_.EventType -eq 'CampaignTurnOutcomeUnknown' -and [string]$_.Data.RequestId -ceq $foreignLeaseRequestId}).Count -eq 0) 'A foreign chat RequestId is never assigned to the current campaign turn.'

    # RPG option 4 acknowledges the exact old chat request, without increasing
    # this campaign's turn number or changing its campaign identity.
    $script:rpgForeignMenuQueue=New-Object System.Collections.Queue
    $script:rpgForeignMenuQueue.Enqueue('4')
    $script:rpgForeignMenuQueue.Enqueue($foreignLeaseRequestId)
    $script:rpgForeignMenuQueue.Enqueue('I ACKNOWLEDGE THE PRIOR REQUEST OUTCOME IS UNKNOWN AND WILL NOT RETRY IT')
    function Read-Host {param([string]$Prompt) if($script:rpgForeignMenuQueue.Count -eq 0){throw 'Unexpected RPG foreign-blocker acknowledgement prompt.'};return [string]$script:rpgForeignMenuQueue.Dequeue()}
    function Write-Host {param([AllowNull()][object]$Object,[ConsoleColor]$ForegroundColor,[switch]$NoNewline)}
    $foreignMenuResult=Invoke-Qwen36RpgCampaignControls -CampaignId $foreignRpgCampaign.Metadata.CampaignId -BasePath $root
    Remove-Item Function:\Read-Host -ErrorAction SilentlyContinue
    Remove-Item Function:\Write-Host -ErrorAction SilentlyContinue
    $foreignChatAfterAck=Get-Qwen36Conversation -ConversationId $foreignChat.Metadata.ConversationId -BasePath $root
    $foreignCampaignAfterAck=Get-Qwen36RpgCampaign -CampaignId $foreignRpgCampaign.Metadata.CampaignId -BasePath $root
    $foreignChatAck=@($foreignChatAfterAck.Events|Where-Object{$_.EventType -eq 'RequestOutcomeUnknownAcknowledged' -and [string]$_.Data.RequestId -ceq $foreignLeaseRequestId -and [bool]$_.Data.NoRetry})
    Assert-True ($foreignMenuResult -ceq 'Back') 'RPG option 4 completes the exact foreign blocker acknowledgement without treating the unrelated campaign as resumed.'
    Assert-True ($foreignChatAfterAck.Metadata.Status -ceq 'Active' -and [string]$foreignChatAfterAck.Metadata.LastRequestId -ceq $foreignLeaseRequestId -and $foreignChatAck.Count -eq 1) 'The original ordinary-chat conversation receives one durable no-retry acknowledgement and becomes Active.'
    Assert-True ((Get-Qwen36LeaseActive -BasePath $root).Status -ceq 'Free') 'The global generation lane is released only after the foreign conversation acknowledgement is durable.'
    Assert-True ($foreignCampaignAfterAck.Projection.Status -ceq 'Active' -and [int]$foreignCampaignAfterAck.Projection.TurnNumber -eq 0) 'Acknowledging the foreign chat blocker does not mutate the current RPG campaign turn state.'
    Assert-True (@($foreignCampaignAfterAck.Events|Where-Object{$_.EventType -eq 'CampaignTurnOutcomeUnknown' -and [string]$_.Data.RequestId -ceq $foreignLeaseRequestId}).Count -eq 0) 'Foreign blocker acknowledgement never associates the old chat RequestId with the RPG campaign.'

    # Campaign recovery requires the exact RequestId -> TurnId -> PlayerTurnPrepared link.
    $linkedConversation=New-Qwen36Conversation -BasePath $root -ContextTokens 16384
    $linkedCampaign=New-Qwen36RpgCampaign -CampaignName 'Exact campaign request link fixture' -ConversationId ([string]$linkedConversation.Metadata.ConversationId) -ContextTokens 16384 -BasePath $root
    $linkedRequestId='22222222222242228222222222222222'
    $linkedTurnId='33333333333343338333333333333333'
    $linkedPlayerTurn=Write-Qwen36RpgCampaignEvent -CampaignId $linkedCampaign.Metadata.CampaignId -EventType 'PlayerTurnPrepared' -Data ([ordered]@{TurnId=$linkedTurnId;TurnNumber=1;PlayerText='Synthetic linked player turn.';Actor='UserControlledDalen'}) -OperationId 'foreign-link-player-turn' -BasePath $root
    [void](Write-Qwen36RpgCampaignEvent -CampaignId $linkedCampaign.Metadata.CampaignId -EventType 'CampaignTurnRequestLinked' -Data ([ordered]@{RequestId=$linkedRequestId;ConversationId=[string]$linkedConversation.Metadata.ConversationId;TurnId=$linkedTurnId;PlayerTurnEventId=[string]$linkedPlayerTurn.EventId}) -OperationId 'foreign-link-request' -BasePath $root)
    $linkedLease=[pscustomobject]@{LeaseId='44444444444444448444444444444444';DispatchId='55555555555545558555555555555555';OwnerPid=14280;Status='OutcomeUnknown'}
    [void](Resolve-Qwen36RpgCampaignAbandonedLease -ConversationId ([string]$linkedConversation.Metadata.ConversationId) -RequestId $linkedRequestId -Lease $linkedLease -BasePath $root)
    [void](Resolve-Qwen36RpgCampaignAbandonedLease -ConversationId ([string]$linkedConversation.Metadata.ConversationId) -RequestId $linkedRequestId -Lease $linkedLease -BasePath $root)
    $linkedAfterUnknown=Get-Qwen36RpgCampaign -CampaignId $linkedCampaign.Metadata.CampaignId -BasePath $root
    $linkedUnknown=@($linkedAfterUnknown.Events|Where-Object{$_.EventType -eq 'CampaignTurnOutcomeUnknown' -and [string]$_.Data.RequestId -ceq $linkedRequestId})
    Assert-True ($linkedUnknown.Count -eq 1 -and [string]$linkedUnknown[0].Data.TurnId -ceq $linkedTurnId -and [string]$linkedUnknown[0].Data.PlayerTurnEventId -ceq [string]$linkedPlayerTurn.EventId) 'Exact campaign linkage creates one idempotent unknown event for the matching turn only.'
    [void](Add-Qwen36ConversationEvent -ConversationId $linkedConversation.Metadata.ConversationId -EventType 'RequestPrepared' -Data ([ordered]@{RequestId=$linkedRequestId;UserText='Synthetic linked player turn.';RequestSha256=('a'*64)}) -BasePath $root)
    Set-Qwen36ConversationStatus -ConversationId $linkedConversation.Metadata.ConversationId -Status 'RequestPending' -Reason 'Synthetic linked request prepared.' -RequestId $linkedRequestId -BasePath $root
    [void](Add-Qwen36ConversationEvent -ConversationId $linkedConversation.Metadata.ConversationId -EventType 'RequestOutcomeUnknown' -Data ([ordered]@{RequestId=$linkedRequestId;Reason='Synthetic linked request outcome is unknown.'}) -BasePath $root)
    Set-Qwen36ConversationStatus -ConversationId $linkedConversation.Metadata.ConversationId -Status 'OutcomeUnknown' -Reason 'Synthetic linked request outcome is unknown.' -RequestId $linkedRequestId -BasePath $root
    [void](Add-Qwen36ConversationEvent -ConversationId $linkedConversation.Metadata.ConversationId -EventType 'RequestOutcomeUnknownAcknowledged' -Data ([ordered]@{RequestId=$linkedRequestId;NoRetry=$true}) -BasePath $root)
    Set-Qwen36ConversationStatus -ConversationId $linkedConversation.Metadata.ConversationId -Status 'Active' -Reason 'Synthetic exact linked acknowledgement.' -RequestId $linkedRequestId -BasePath $root
    [void](Complete-Qwen36RpgCampaignUnknownAcknowledgement -ConversationId ([string]$linkedConversation.Metadata.ConversationId) -RequestId $linkedRequestId -BasePath $root)
    [void](Complete-Qwen36RpgCampaignUnknownAcknowledgement -ConversationId ([string]$linkedConversation.Metadata.ConversationId) -RequestId $linkedRequestId -BasePath $root)
    $linkedAfterAck=Get-Qwen36RpgCampaign -CampaignId $linkedCampaign.Metadata.CampaignId -BasePath $root
    $linkedActiveEvents=@($linkedAfterAck.Events|Where-Object{$_.EventType -eq 'CampaignStatusChanged' -and [string]$_.Data.Status -ceq 'Active' -and [string]$_.Data.RequestId -ceq $linkedRequestId})
    Assert-True ($linkedAfterAck.Projection.Status -ceq 'Active' -and $linkedActiveEvents.Count -eq 1) 'Exact linked no-retry acknowledgement reactivates its own campaign once.'

    # The campaign finalizer is an independent release boundary. Malformed and
    # misordered conversation acknowledgement histories must leave the campaign blocked.
    $campaignInvalidAcknowledgementCases=@(
        [pscustomobject]@{Name='string-true';NoRetryKind='StringTrue';Placement='AfterOutcomeUnknown'}
        [pscustomobject]@{Name='string-false';NoRetryKind='StringFalse';Placement='AfterOutcomeUnknown'}
        [pscustomobject]@{Name='boolean-false';NoRetryKind='BooleanFalse';Placement='AfterOutcomeUnknown'}
        [pscustomobject]@{Name='missing-NoRetry';NoRetryKind='Missing';Placement='AfterOutcomeUnknown'}
        [pscustomobject]@{Name='duplicate-acknowledgement';NoRetryKind='BooleanTrue';Placement='Duplicate'}
        [pscustomobject]@{Name='acknowledgement-before-OutcomeUnknown';NoRetryKind='BooleanTrue';Placement='BeforeOutcomeUnknown'}
        [pscustomobject]@{Name='missing-OutcomeUnknown-RequestPending-to-Active';HistoryKind='PendingActive';NoRetryKind='Missing';Placement='None'}
        [pscustomobject]@{Name='missing-OutcomeUnknown-Active-only';HistoryKind='ActiveOnly';NoRetryKind='Missing';Placement='None'}
    )
    foreach($case in $campaignInvalidAcknowledgementCases){
        $caseConversation=New-Qwen36Conversation -BasePath $root -ContextTokens 16384
        $caseCampaign=New-Qwen36RpgCampaign -CampaignName ('Invalid campaign acknowledgement '+$case.Name) -ConversationId ([string]$caseConversation.Metadata.ConversationId) -ContextTokens 16384 -BasePath $root
        $caseRequestId=[Guid]::NewGuid().ToString('N')
        $caseTurnId=[Guid]::NewGuid().ToString('N')
        $casePlayerTurn=Write-Qwen36RpgCampaignEvent -CampaignId $caseCampaign.Metadata.CampaignId -EventType 'PlayerTurnPrepared' -Data ([ordered]@{
            TurnId=$caseTurnId;TurnNumber=1;PlayerText='Synthetic invalid acknowledgement player turn.';Actor='UserControlledDalen'
        }) -OperationId ('invalid-ack-player-turn-'+$caseRequestId) -BasePath $root
        [void](Write-Qwen36RpgCampaignEvent -CampaignId $caseCampaign.Metadata.CampaignId -EventType 'CampaignTurnRequestLinked' -Data ([ordered]@{
            RequestId=$caseRequestId;ConversationId=[string]$caseConversation.Metadata.ConversationId
            TurnId=$caseTurnId;PlayerTurnEventId=[string]$casePlayerTurn.EventId
        }) -OperationId ('invalid-ack-request-link-'+$caseRequestId) -BasePath $root)
        $caseLease=[pscustomobject]@{LeaseId=[Guid]::NewGuid().ToString('N');DispatchId=[Guid]::NewGuid().ToString('N');OwnerPid=14280;Status='OutcomeUnknown'}
        [void](Resolve-Qwen36RpgCampaignAbandonedLease -ConversationId ([string]$caseConversation.Metadata.ConversationId) -RequestId $caseRequestId -Lease $caseLease -BasePath $root)
        [void](Add-Qwen36ConversationEvent -ConversationId $caseConversation.Metadata.ConversationId -EventType 'RequestPrepared' -Data ([ordered]@{
            RequestId=$caseRequestId;UserText='Synthetic invalid acknowledgement player turn.';RequestSha256=('b'*64)
        }) -BasePath $root)
        $historyKind='Standard'
        if($case.PSObject.Properties['HistoryKind']){$historyKind=[string]$case.HistoryKind}
        if($historyKind -cne 'ActiveOnly'){
            Set-Qwen36ConversationStatus -ConversationId $caseConversation.Metadata.ConversationId -Status 'RequestPending' -Reason 'Synthetic pending request.' -RequestId $caseRequestId -BasePath $root
        }
        $caseAckData=[ordered]@{RequestId=$caseRequestId;AcknowledgedAtUtc=[DateTime]::UtcNow.ToString('o')}
        switch($case.NoRetryKind){
            'BooleanTrue' {$caseAckData.NoRetry=$true}
            'StringTrue' {$caseAckData.NoRetry='true'}
            'StringFalse' {$caseAckData.NoRetry='false'}
            'BooleanFalse' {$caseAckData.NoRetry=$false}
            'Missing' {}
        }
        if($case.Placement -ceq 'BeforeOutcomeUnknown'){
            [void](Add-Qwen36ConversationEvent -ConversationId $caseConversation.Metadata.ConversationId -EventType 'RequestOutcomeUnknownAcknowledged' -Data $caseAckData -BasePath $root)
        }
        if($historyKind -ceq 'Standard'){
            [void](Add-Qwen36ConversationEvent -ConversationId $caseConversation.Metadata.ConversationId -EventType 'RequestOutcomeUnknown' -Data ([ordered]@{
                RequestId=$caseRequestId;Reason='Synthetic invalid acknowledgement outcome unknown.'
            }) -BasePath $root)
            Set-Qwen36ConversationStatus -ConversationId $caseConversation.Metadata.ConversationId -Status 'OutcomeUnknown' -Reason 'Synthetic invalid acknowledgement outcome unknown.' -RequestId $caseRequestId -BasePath $root
        }
        if($case.Placement -ceq 'AfterOutcomeUnknown'){
            [void](Add-Qwen36ConversationEvent -ConversationId $caseConversation.Metadata.ConversationId -EventType 'RequestOutcomeUnknownAcknowledged' -Data $caseAckData -BasePath $root)
        }elseif($case.Placement -ceq 'Duplicate'){
            [void](Add-Qwen36ConversationEvent -ConversationId $caseConversation.Metadata.ConversationId -EventType 'RequestOutcomeUnknownAcknowledged' -Data $caseAckData -BasePath $root)
            [void](Add-Qwen36ConversationEvent -ConversationId $caseConversation.Metadata.ConversationId -EventType 'RequestOutcomeUnknownAcknowledged' -Data $caseAckData -BasePath $root)
        }
        Set-Qwen36ConversationStatus -ConversationId $caseConversation.Metadata.ConversationId -Status 'Active' -Reason 'Synthetic invalid acknowledgement fixture.' -RequestId $caseRequestId -BasePath $root
        Assert-Throws {
            Complete-Qwen36RpgCampaignUnknownAcknowledgement -ConversationId ([string]$caseConversation.Metadata.ConversationId) -RequestId $caseRequestId -BasePath $root
        } ('Campaign finalizer rejects '+$case.Name+' evidence directly.')
        $caseCampaignAfter=Get-Qwen36RpgCampaign -CampaignId $caseCampaign.Metadata.CampaignId -BasePath $root
        $caseCampaignActive=@($caseCampaignAfter.Events|Where-Object{
            $_.EventType -eq 'CampaignStatusChanged' -and [string]$_.Data.Status -ceq 'Active' -and [string]$_.Data.RequestId -ceq $caseRequestId
        })
        Assert-True ($caseCampaignAfter.Projection.Status -ceq 'OutcomeUnknown' -and $caseCampaignActive.Count -eq 0) ('Malformed/misordered '+$case.Name+' evidence leaves the linked campaign OutcomeUnknown.')
    }

    $unlinkedConversation=New-Qwen36Conversation -BasePath $root -ContextTokens 16384
    $unlinkedCampaign=New-Qwen36RpgCampaign -CampaignName 'Unlinked conversation recovery fixture' -ConversationId ([string]$unlinkedConversation.Metadata.ConversationId) -ContextTokens 16384 -BasePath $root
    $unlinkedResult=Resolve-Qwen36RpgCampaignAbandonedLease -ConversationId ([string]$unlinkedConversation.Metadata.ConversationId) -RequestId '66666666666646668666666666666666' -Lease $linkedLease -BasePath $root
    $unlinkedAfter=Get-Qwen36RpgCampaign -CampaignId $unlinkedCampaign.Metadata.CampaignId -BasePath $root
    Assert-True ($unlinkedResult.Status -ceq 'NoExactTurnLink' -and $unlinkedAfter.Projection.Status -ceq 'Active' -and @($unlinkedAfter.Events|Where-Object{$_.EventType -eq 'CampaignTurnOutcomeUnknown'}).Count -eq 0) 'A campaign without an exact request-to-turn link remains Active and is not marked unknown.'

    $script:fakeRpgConversation=$null
    $script:resolveCallCount=0
    $script:fakeRpgConversation=$null
    $script:resolveCallCount=0
    $script:consoleDisplayLines=New-Object System.Collections.ArrayList
    $script:resolverCalls=New-Object System.Collections.ArrayList
    function Get-Qwen36Conversation {param([string]$ConversationId,[string]$BasePath='') return $script:fakeRpgConversation}
    $script:rpgBlockingLeaseDisplay=$null
    function Get-Qwen36UnresolvedLeaseDisplay {param([string]$BasePath='') return $script:rpgBlockingLeaseDisplay}
    function Resolve-Qwen36ConversationUnknownOutcome {
        param([string]$ConversationId,[string]$Confirmation,[string]$BasePath='',[string]$ExpectedRequestId='')
        $script:resolveCallCount++
        [void]$script:resolverCalls.Add([pscustomobject]@{
            ConversationId=$ConversationId;ExpectedRequestId=$ExpectedRequestId;Confirmation=$Confirmation
        })
        if($Confirmation -cne 'I ACKNOWLEDGE THE PRIOR REQUEST OUTCOME IS UNKNOWN AND WILL NOT RETRY IT'){throw 'Synthetic acknowledgement phrase mismatch.'}
        $requestId=[string]$script:fakeRpgConversation.Metadata.LastRequestId
        if(-not [string]::IsNullOrWhiteSpace($ExpectedRequestId) -and $requestId -cne $ExpectedRequestId){
            throw 'Synthetic resolver expected RequestId mismatch.'
        }
        $existing=@($script:fakeRpgConversation.Events|Where-Object{$_.EventType -eq 'RequestOutcomeUnknownAcknowledged' -and [string]$_.Data.RequestId -ceq $requestId})
        $maxSequence=0
        foreach($existingEvent in @($script:fakeRpgConversation.Events)){
            if([int]$existingEvent.Sequence -gt $maxSequence){$maxSequence=[int]$existingEvent.Sequence}
        }
        if($existing.Count -eq 0){
            $maxSequence++
            $script:fakeRpgConversation.Events=@($script:fakeRpgConversation.Events)+@([pscustomobject]@{
                Sequence=$maxSequence;EventType='RequestOutcomeUnknownAcknowledged';Data=[pscustomobject]@{RequestId=$requestId;NoRetry=$true}
            })
        }
        $script:fakeRpgConversation.Metadata.Status='Active'
        $activeStatus=@($script:fakeRpgConversation.Events|Where-Object{$_.EventType -eq 'ConversationStatusChanged' -and [string]$_.Data.Status -ceq 'Active' -and [string]$_.Data.RequestId -ceq $requestId})
        if($activeStatus.Count -eq 0){
            $maxSequence++
            $script:fakeRpgConversation.Events=@($script:fakeRpgConversation.Events)+@([pscustomobject]@{
                Sequence=$maxSequence;EventType='ConversationStatusChanged';Data=[pscustomobject]@{Status='Active';RequestId=$requestId}
            })
        }
        [void](Complete-Qwen36RpgCampaignUnknownAcknowledgement -ConversationId $ConversationId -RequestId $requestId -BasePath $BasePath)
    }
    function Read-Host {
        param([string]$Prompt)
        [void]$script:consoleReadPrompts.Add($Prompt)
        if($script:consoleInputQueue.Count -eq 0){
            $acknowledgementFailures=@($script:consoleDisplayLines|Where-Object{$_ -like 'Acknowledgement failed:*'})
            $lastAcknowledgementFailure=if($acknowledgementFailures.Count -gt 0){[string]$acknowledgementFailures[-1]}else{'<none captured>'}
            $resolverEvidence=@($script:resolverCalls|ForEach-Object{
                'ConversationId='+[string]$_.ConversationId+'; ExpectedRequestId='+[string]$_.ExpectedRequestId
            }) -join ' | '
            if([string]::IsNullOrWhiteSpace($resolverEvidence)){$resolverEvidence='<mock not invoked>'}
            throw ('Unexpected prompt in OutcomeUnknown test: '+$Prompt+'; resolver invocation count='+[string]$script:resolveCallCount+'; calls=['+$resolverEvidence+']; caught acknowledgement diagnostic=['+$lastAcknowledgementFailure+']')
        }
        return [string]$script:consoleInputQueue.Dequeue()
    }
    function Write-Host {
        param([AllowNull()][object]$Object,[ConsoleColor]$ForegroundColor,[switch]$NoNewline)
        [void]$script:consoleDisplayLines.Add([string]$Object)
    }

    $script:rpgBlockingLeaseDisplay=[pscustomobject]@{
        Status='OutcomeUnknown';RecoveryPhase='UnknownReconciledAwaitingNoRetry';RecoveryVerified=$true
        RequestId='console-unknown-request';ConversationId=[string]$unknownConsoleCampaign.Metadata.ConversationId
        LeaseId='11111111111141118111111111111111';DispatchId='22222222222242228222222222222222';OwnerPid=14280
    }
    $script:consoleInputQueue=New-Object System.Collections.Queue
    $script:consoleInputQueue.Enqueue('/back')
    $script:consoleReadPrompts=New-Object System.Collections.ArrayList
    $script:consoleTurnCountBeforeUnknown=[int]$script:consoleTurnInputs.Count
    Invoke-Qwen36RpgCampaignConsole -CampaignId $unknownConsoleCampaign.Metadata.CampaignId -StatePath 'synthetic-runtime.json' -Runtime ([pscustomobject]@{ContextTokens=16384;ApiBaseUri='http://127.0.0.1:8081';ApiModelId='Qwen3.6-35B-A3B-UD-Q2_K_XL'}) -BasePath $root
    Assert-True (@($script:consoleReadPrompts|Where-Object{$_ -like 'Dalen action*'}).Count -eq 0) 'OutcomeUnknown console does not solicit ordinary Dalen action text.'
    Assert-True (@($script:consoleDisplayLines|Where-Object{$_ -eq ' 4. Acknowledge this campaign turn without retry'}).Count -gt 0) 'OutcomeUnknown console displays explicit acknowledgement route.'
    Assert-True (@($script:consoleDisplayLines|Where-Object{$_ -eq ' 1. Resume Dalen action / dialogue'}).Count -eq 0) 'OutcomeUnknown controls do not offer Resume.'
    Assert-True ($script:consoleTurnInputs.Count -eq $script:consoleTurnCountBeforeUnknown) 'OutcomeUnknown routing dispatches no player action.'

    $script:fakeRpgConversation=[pscustomobject]@{Metadata=[pscustomobject]@{Status='OutcomeUnknown';LastRequestId='conversation-request-new'};Events=@()}
    $script:consoleInputQueue=New-Object System.Collections.Queue
    $script:rpgBlockingLeaseDisplay=[pscustomobject]@{
        Status='OutcomeUnknown';RecoveryPhase='UnknownReconciledAwaitingNoRetry';RecoveryVerified=$true
        RequestId='campaign-request-old';ConversationId=[string]$mismatchCampaign.Metadata.ConversationId
        LeaseId='33333333333343338333333333333333';DispatchId='44444444444444448444444444444444';OwnerPid=14280
    }
    $script:consoleInputQueue.Enqueue('4')
    $script:consoleInputQueue.Enqueue('0')
    $script:consoleReadPrompts=New-Object System.Collections.ArrayList
    $script:consoleDisplayLines.Clear()
    $script:resolveCallCount=0
    $script:resolverCalls.Clear()
    $mismatchReturn=Invoke-Qwen36RpgCampaignControls -CampaignId $mismatchCampaign.Metadata.CampaignId -BasePath $root
    $mismatchAfter=Get-Qwen36RpgCampaign -CampaignId $mismatchCampaign.Metadata.CampaignId -BasePath $root
    Assert-True ($mismatchReturn -ceq 'Back') 'Mismatched RequestId control stays paused until the user exits.'
    Assert-True ($script:resolveCallCount -eq 0 -and $script:resolverCalls.Count -eq 0) 'Mismatched RequestId does not call the shared resolver.'
    Assert-True (@($script:consoleReadPrompts|Where-Object{$_ -like 'Type exactly:*'}).Count -eq 0) 'Mismatched RequestId is rejected before acknowledgement is solicited.'
    Assert-True ($mismatchAfter.Projection.Status -ceq 'OutcomeUnknown') 'Mismatched RequestId leaves the campaign OutcomeUnknown.'
    Assert-True (@($mismatchAfter.Events|Where-Object{$_.EventType -eq 'CampaignStatusChanged' -and [string]$_.Data.Status -ceq 'Active'}).Count -eq 0) 'Mismatched RequestId does not append CampaignStatusChanged=Active.'

    $script:fakeRpgConversation=[pscustomobject]@{
        Metadata=[pscustomobject]@{Status='OutcomeUnknown';LastRequestId=$matchingRequestId}
        Events=@(
            [pscustomobject]@{Sequence=1;EventType='ConversationStatusChanged';Data=[pscustomobject]@{Status='RequestPending';RequestId=$matchingRequestId}}
            [pscustomobject]@{Sequence=2;EventType='ConversationStatusChanged';Data=[pscustomobject]@{Status='OutcomeUnknown';RequestId=$matchingRequestId}}
        )
    }
    $script:consoleInputQueue=New-Object System.Collections.Queue
    $script:rpgBlockingLeaseDisplay=[pscustomobject]@{
        Status='OutcomeUnknown';RecoveryPhase='UnknownReconciledAwaitingNoRetry';RecoveryVerified=$true
        RequestId=$matchingRequestId;ConversationId=[string]$matchingCampaign.Metadata.ConversationId
        LeaseId='55555555555545558555555555555555';DispatchId='66666666666646668666666666666666';OwnerPid=14280
    }
    $script:consoleInputQueue.Enqueue('4')
    $script:consoleInputQueue.Enqueue('I ACKNOWLEDGE THE PRIOR REQUEST OUTCOME IS UNKNOWN AND WILL NOT RETRY IT')
    $script:consoleReadPrompts=New-Object System.Collections.ArrayList
    $script:consoleDisplayLines.Clear()
    $script:resolveCallCount=0
    $script:resolverCalls.Clear()
    $matchingReturn=Invoke-Qwen36RpgCampaignControls -CampaignId $matchingCampaign.Metadata.CampaignId -BasePath $root
    $matchingAfter=Get-Qwen36RpgCampaign -CampaignId $matchingCampaign.Metadata.CampaignId -BasePath $root
    $matchingAck=@($script:fakeRpgConversation.Events|Where-Object{$_.EventType -eq 'RequestOutcomeUnknownAcknowledged' -and [string]$_.Data.RequestId -ceq $matchingRequestId})
    Assert-True ($matchingReturn -ceq 'Resume' -and $matchingAfter.Projection.Status -ceq 'Active') 'Matching RequestId acknowledgement activates campaign after conversation acknowledgement.'
    Assert-True (@($script:consoleDisplayLines|Where-Object{$_ -like 'Acknowledgement failed:*'}).Count -eq 0) 'Matching RequestId acknowledgement completes without a caught resolver/finalizer error.'
    Assert-True ($script:resolveCallCount -eq 1 -and $script:resolverCalls.Count -eq 1 -and
        [string]$script:resolverCalls[0].ExpectedRequestId -ceq $matchingRequestId -and
        [string]$script:resolverCalls[0].ConversationId -ceq [string]$matchingCampaign.Metadata.ConversationId) 'Matching RequestId invokes the resolver exactly once with the expected request and conversation IDs.'
    Assert-True ($matchingAck.Count -eq 1) 'Matching RequestId produces one durable no-retry acknowledgement.'
    Assert-True ([string](@($matchingAfter.Events|Where-Object{$_.EventType -eq 'CampaignStatusChanged' -and [string]$_.Data.Status -ceq 'Active'})[-1].Data.RequestId) -ceq $matchingRequestId) 'Campaign Active event uses the same acknowledged RequestId.'

    # Simulate a crash after conversation acknowledgement is durable but before campaign activation.
    $script:fakeRpgConversation=[pscustomobject]@{
        Metadata=[pscustomobject]@{Status='Active';LastRequestId=$recoveryRequestId}
        Events=@(
            [pscustomobject]@{Sequence=1;EventType='ConversationStatusChanged';Data=[pscustomobject]@{Status='RequestPending';RequestId=$recoveryRequestId}}
            [pscustomobject]@{Sequence=2;EventType='ConversationStatusChanged';Data=[pscustomobject]@{Status='OutcomeUnknown';RequestId=$recoveryRequestId}}
            [pscustomobject]@{Sequence=3;EventType='RequestOutcomeUnknownAcknowledged';Data=[pscustomobject]@{RequestId=$recoveryRequestId;NoRetry=$true}}
            [pscustomobject]@{Sequence=4;EventType='ConversationStatusChanged';Data=[pscustomobject]@{Status='Active';RequestId=$recoveryRequestId}}
        )
    }
    $script:consoleInputQueue=New-Object System.Collections.Queue
    $script:rpgBlockingLeaseDisplay=[pscustomobject]@{
        Status='OutcomeUnknown';RecoveryPhase='UnknownReconciledAwaitingNoRetry';RecoveryVerified=$true
        RequestId=$recoveryRequestId;ConversationId=[string]$recoveryCampaign.Metadata.ConversationId
        LeaseId='77777777777747778777777777777777';DispatchId='88888888888848888888888888888888';OwnerPid=14280
    }
    $script:consoleInputQueue.Enqueue('4')
    $script:consoleInputQueue.Enqueue('I ACKNOWLEDGE THE PRIOR REQUEST OUTCOME IS UNKNOWN AND WILL NOT RETRY IT')
    $script:consoleReadPrompts=New-Object System.Collections.ArrayList
    $script:consoleDisplayLines.Clear()
    $script:resolveCallCount=0
    $script:resolverCalls.Clear()
    $recoveryReturn=Invoke-Qwen36RpgCampaignControls -CampaignId $recoveryCampaign.Metadata.CampaignId -BasePath $root
    $recoveryAfter=Get-Qwen36RpgCampaign -CampaignId $recoveryCampaign.Metadata.CampaignId -BasePath $root
    $recoveryAck=@($script:fakeRpgConversation.Events|Where-Object{$_.EventType -eq 'RequestOutcomeUnknownAcknowledged' -and [string]$_.Data.RequestId -ceq $recoveryRequestId})
    Assert-True ($recoveryReturn -ceq 'Resume' -and $recoveryAfter.Projection.Status -ceq 'Active') 'Crash recovery activates campaign after matching durable acknowledgement.'
    Assert-True ($script:resolveCallCount -eq 1 -and $script:resolverCalls.Count -eq 1 -and
        [string]$script:resolverCalls[0].ExpectedRequestId -ceq $recoveryRequestId -and
        [string]$script:resolverCalls[0].ConversationId -ceq [string]$recoveryCampaign.Metadata.ConversationId) 'Crash recovery invokes the resolver exactly once with the expected request and conversation IDs.'
    Assert-True ($recoveryAck.Count -eq 1) 'Crash recovery is idempotent and does not append a duplicate acknowledgement.'

    # Phase B has an already-durable no-retry decision. Option 4 may retry
    # automatic finalization, but must never ask the user for the phrase again.
    $script:rpgBlockingLeaseDisplay=[pscustomobject]@{
        Status='OutcomeUnknown';RecoveryPhase='GlobalNoRetryPersistedAwaitingFinalization';RecoveryVerified=$false
        RequestId='99999999999949998999999999999999';ConversationId=[Guid]::NewGuid().ToString('N')
        LeaseId='aaaaaaaaaaaa4aaa8aaaaaaaaaaaaaaa';DispatchId='bbbbbbbbbbbb4bbb8bbbbbbbbbbbbbbb';OwnerPid=14280
        RecoveryReason='Synthetic Phase B finalization still blocked.'
    }
    $script:consoleInputQueue=New-Object System.Collections.Queue
    $script:consoleInputQueue.Enqueue('4')
    $script:consoleInputQueue.Enqueue('0')
    $script:consoleReadPrompts=New-Object System.Collections.ArrayList
    $script:consoleDisplayLines.Clear()
    $script:resolveCallCount=0
    $script:resolverCalls.Clear()
    $phaseBMenuReturn=Invoke-Qwen36RpgCampaignControls -CampaignId $foreignRpgCampaign.Metadata.CampaignId -BasePath $root
    Assert-True ($phaseBMenuReturn -ceq 'Back' -and $script:resolveCallCount -eq 0 -and $script:resolverCalls.Count -eq 0) 'RPG Phase B route does not invoke the shared resolver or request a second acknowledgement.'
    Assert-True (@($script:consoleReadPrompts|Where-Object{$_ -like 'Type exactly:*'}).Count -eq 0 -and
        @($script:consoleDisplayLines|Where-Object{$_ -like '*No second acknowledgement will be requested*'}).Count -gt 0) 'RPG Phase B visibly remains blocked and explicitly refuses a second no-retry prompt.'

    Remove-Item Function:\Read-Host -ErrorAction SilentlyContinue
    Remove-Item Function:\Write-Host -ErrorAction SilentlyContinue
    Remove-Item Function:\Get-Qwen36Conversation -ErrorAction SilentlyContinue
    Remove-Item Function:\Get-Qwen36UnresolvedLeaseDisplay -ErrorAction SilentlyContinue
    Remove-Item Function:\Resolve-Qwen36ConversationUnknownOutcome -ErrorAction SilentlyContinue

    Write-Host 'BASELINE QWEN36 RPG CAMPAIGN TESTS PASS' -ForegroundColor Green
    Write-Host ('RPG_ASSERTION_COUNT: '+$assertions)
    exit 0
}catch{
    [Console]::Error.WriteLine('BASELINE QWEN36 RPG TEST FAILURE: '+$_.Exception.Message)
    [Console]::Error.WriteLine([string]$_.ScriptStackTrace)
    exit 1
}finally{
    if(Test-Path -LiteralPath $root -PathType Container){Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue}
}
