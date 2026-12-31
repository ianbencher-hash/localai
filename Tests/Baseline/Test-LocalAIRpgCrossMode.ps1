[CmdletBinding()]
param()
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$repoRoot=Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$corePath=Join-Path $repoRoot 'LocalAI\Launcher\Engine\RpgCampaignCore.ps1'
$contractPath=Join-Path $repoRoot 'LocalAI\Launcher\Engine\RpgTurnContract.ps1'
$adapterPath=Join-Path $repoRoot 'LocalAI\Launcher\Modules\PipelineRunner\RpgTurnAdapter.ps1'
$pipelinePath=Join-Path $repoRoot 'LocalAI\Config\Pipelines\Rpg_TwoRoleLegacy_v1.json'
foreach($path in @($corePath,$contractPath,$adapterPath,$pipelinePath)){if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw ('Missing shared RPG test dependency: '+$path)}}
. $corePath
. $contractPath
. $adapterPath

$script:assertions=0
function Assert-CrossMode {
    param([bool]$Condition,[string]$Message)
    $script:assertions++
    if(-not $Condition){throw ('ASSERTION FAILED: '+$Message)}
}
function Assert-CrossModeThrows {
    param([scriptblock]$Action,[string]$Message)
    $script:assertions++
    $threw=$false
    try{& $Action}catch{$threw=$true}
    if(-not $threw){throw ('ASSERTION FAILED: '+$Message)}
}
function New-CrossModeProposal {
    param([string]$EventId,[string]$Quote)
    return [pscustomobject][ordered]@{
        Operation='RecordCreditTransaction'
        Data=[pscustomobject][ordered]@{Type='Debit';Amount=5;Payer='Dalen';Payee='vendor';Reason='docking pass'}
        SourceEventIds=@($EventId)
        EvidenceQuote=$Quote
    }
}
function Get-CrossModeProjectionSummary {
    param($Campaign)
    $p=$Campaign.Projection
    $transactions=@($p.Credits.Transactions|ForEach-Object{
        [ordered]@{
            Type=[string]$_.Type;Amount=[decimal]$_.Amount;Payer=[string]$_.Payer
            Payee=[string]$_.Payee;Reason=[string]$_.Reason
            BalanceAfterStatus=[string]$_.BalanceAfterStatus;BalanceAfter=$_.BalanceAfter
        }
    })
    return [ordered]@{
        Status=[string]$p.Status
        TurnNumber=[int]$p.TurnNumber
        CurrentLocationStatus=[string]$p.CurrentLocation.Status
        CurrentLocationValue=$p.CurrentLocation.Value
        CurrentInWorldTimeStatus=[string]$p.CurrentInWorldTime.Status
        ChronologyStatus=[string]$p.ChronologyStatus
        CreditBalanceStatus=[string]$p.Credits.BalanceStatus
        CreditBalance=$p.Credits.Balance
        NetRecordedMovement=[decimal]$p.Credits.NetRecordedMovement
        Transactions=$transactions
        InventoryStatus=[string]$p.InventoryStatus
        RelationshipStatus=[string]$p.RelationshipStatus
    }
}

$tempRoot=Join-Path ([System.IO.Path]::GetTempPath()) ('LocalAIRpgCrossMode_'+[Guid]::NewGuid().ToString('N'))
try{
    New-Item -ItemType Directory -Path $tempRoot -Force|Out-Null
    $qwenCampaign=New-LocalAIRpgCampaign -CampaignName 'Matched docking pass Qwen' -ConversationId ('synthetic-qwen-'+[Guid]::NewGuid().ToString('N')) -BasePath $tempRoot -ExecutionProvenance ([ordered]@{Mode='Qwen';ModelId='Synthetic-Qwen';RuntimeId='Synthetic';Role='RPG Narrator';Roles=@('RPG Narrator');ContextTokens=16384;ContextProfileId='CTX16384'})
    $legacyCampaign=New-LocalAIRpgCampaign -CampaignName 'Matched docking pass Legacy' -ConversationId ('synthetic-legacy-'+[Guid]::NewGuid().ToString('N')) -BasePath $tempRoot -ExecutionProvenance ([ordered]@{Mode='Legacy';ModelId='Synthetic-Legacy';RuntimeId='KoboldCpp';Role='TwoRoleLegacy';Roles=@('Continuity / state proposal','Narration / final structured result')})
    foreach($c in @($qwenCampaign,$legacyCampaign)){
        Assert-CrossMode ([string]$c.Projection.Credits.BalanceStatus -ceq 'Unknown') 'Initial absolute credit balance remains Unknown.'
        Assert-CrossMode ([string]$c.Projection.CurrentLocation.Status -ceq 'Unknown') 'Initial current location remains Unknown.'
        Assert-CrossMode ([decimal]$c.Projection.Credits.NetRecordedMovement -eq -9) 'The historical 9-credit meal is retained as -9 recorded movement.'
    }

    $playerAction='I hand the vendor 5 credits for the docking pass.'
    $turnId=[Guid]::NewGuid().ToString('N')
    $qwenPlayerEvent=Write-LocalAIRpgCampaignEvent -CampaignId $qwenCampaign.Metadata.CampaignId -EventType 'PlayerTurnPrepared' -Data ([ordered]@{TurnId=$turnId;PlayerText=$playerAction;RequestId=('synthetic-'+$turnId);ActorId='Dalen'}) -OperationId ('crossmode-player-turn-'+$turnId) -BasePath $tempRoot
    $legacyPlayerEvent=Write-LocalAIRpgCampaignEvent -CampaignId $legacyCampaign.Metadata.CampaignId -EventType 'PlayerTurnPrepared' -Data ([ordered]@{TurnId=$turnId;PlayerText=$playerAction;RequestId=('synthetic-'+$turnId);ActorId='Dalen'}) -OperationId ('crossmode-player-turn-'+$turnId) -BasePath $tempRoot
    $qwenCampaign=Get-LocalAIRpgCampaign -CampaignId $qwenCampaign.Metadata.CampaignId -BasePath $tempRoot
    $legacyCampaign=Get-LocalAIRpgCampaign -CampaignId $legacyCampaign.Metadata.CampaignId -BasePath $tempRoot
    $qwenPacket=[pscustomobject]@{PacketSha256=(Get-LocalAIRpgSha256Text -Text ('qwen-'+$turnId));IncludedSourceEventIds=@($qwenCampaign.Events|ForEach-Object{[string]$_.EventId})}
    $legacyPacket=[pscustomobject]@{PacketSha256=(Get-LocalAIRpgSha256Text -Text ('legacy-'+$turnId));IncludedSourceEventIds=@($legacyCampaign.Events|ForEach-Object{[string]$_.EventId})}
    $qwenTurnRequest=New-LocalAIRpgTurnRequest -Campaign $qwenCampaign -CurrentTurnEvent $qwenPlayerEvent -ContextPacket $qwenPacket -ActorId 'Dalen'
    $legacyTurnRequest=New-LocalAIRpgTurnRequest -Campaign $legacyCampaign -CurrentTurnEvent $legacyPlayerEvent -ContextPacket $legacyPacket -ActorId 'Dalen'
    $qwenProposal=New-CrossModeProposal -EventId $qwenPlayerEvent.EventId -Quote $playerAction
    $script:legacyProposal=New-CrossModeProposal -EventId $legacyPlayerEvent.EventId -Quote $playerAction

    $script:legacyStageCalls=New-Object System.Collections.ArrayList
    $stageInvoker={
        param($Stage,$TurnRequest,$PreviousOutput)
        [void]$script:legacyStageCalls.Add([string]$Stage.Id)
        if([string]$Stage.Id -ceq 'continuity_state_proposal'){
            return ConvertTo-Json -InputObject ([ordered]@{state_proposals=@($script:legacyProposal)}) -Depth 12 -Compress
        }
        if([string]$Stage.Id -ceq 'narration_final_result'){
            $prior=ConvertFrom-Json -InputObject $PreviousOutput
            return ConvertTo-Json -InputObject ([ordered]@{
                schema_version=1
                turn_id=[string]$TurnRequest.TurnId
                narration='The vendor sets the docking pass beside the register and waits.'
                state_proposals=@($prior.state_proposals)
            }) -Depth 16 -Compress
        }
        throw ('Unexpected legacy stage: '+[string]$Stage.Id)
    }
    $legacy=Invoke-LocalAIRpgLegacyTurnAdapter -TurnRequest $legacyTurnRequest -PipelineDefinitionPath $pipelinePath -StageInvoker $stageInvoker
    Assert-CrossMode (@($script:legacyStageCalls).Count -eq 2) 'Legacy adapter invokes exactly two serial roles.'
    Assert-CrossMode ([string]$script:legacyStageCalls[0] -ceq 'continuity_state_proposal' -and [string]$script:legacyStageCalls[1] -ceq 'narration_final_result') 'Legacy roles execute in the required order.'

    $qwenJson=ConvertTo-Json -InputObject ([ordered]@{
        schema_version=1
        turn_id=[string]$qwenTurnRequest.TurnId
        narration='The vendor sets the docking pass beside the register and waits.'
        state_proposals=@($qwenProposal)
    }) -Depth 16 -Compress
    $qwen=Invoke-LocalAIRpgQwenTurnAdapter -TurnRequest $qwenTurnRequest -ResponseText $qwenJson

    $legacyValidation=Test-LocalAIRpgTurnResult -TurnRequest $legacyTurnRequest -TurnResult $legacy.TurnResult -Campaign $legacyCampaign
    $qwenValidation=Test-LocalAIRpgTurnResult -TurnRequest $qwenTurnRequest -TurnResult $qwen -Campaign $qwenCampaign
    Assert-CrossMode ([bool]$legacyValidation.Valid -and [bool]$qwenValidation.Valid) 'Both adapters return valid results under the same contract.'
    Assert-CrossMode ([string]$legacy.TurnResult.TurnId -ceq [string]$qwen.TurnId) 'Both adapters preserve the same exact prepared TurnId.'
    Assert-CrossMode ([string]$legacy.TurnResult.Narration -ceq [string]$qwen.Narration) 'Both adapters return equivalent narration.'
    Assert-CrossMode ([string]$legacy.TurnResult.StateProposals[0].Operation -ceq [string]$qwen.StateProposals[0].Operation) 'Both adapters propose the same state operation.'
    Assert-CrossMode ([decimal]$legacy.TurnResult.StateProposals[0].Data.Amount -eq [decimal]$qwen.StateProposals[0].Data.Amount) 'Both adapters propose the same amount.'
    Assert-CrossMode ([string]$legacy.TurnResult.StateProposals[0].Data.Payer -ceq [string]$qwen.StateProposals[0].Data.Payer -and [string]$legacy.TurnResult.StateProposals[0].Data.Payee -ceq [string]$qwen.StateProposals[0].Data.Payee -and [string]$legacy.TurnResult.StateProposals[0].Data.Reason -ceq [string]$qwen.StateProposals[0].Data.Reason) 'Both adapters propose the same payer, payee and reason.'
    Assert-CrossMode ([string]$legacy.TurnResult.StateProposals[0].EvidenceQuote -ceq [string]$qwen.StateProposals[0].EvidenceQuote) 'Both adapters use the same exact evidence quote.'
    Assert-CrossMode ([string]$legacy.TurnResult.StateProposals[0].SourceEventIds[0] -ceq [string]$legacyPlayerEvent.EventId -and [string]$qwen.StateProposals[0].SourceEventIds[0] -ceq [string]$qwenPlayerEvent.EventId) 'Each adapter cites its own exact PlayerTurnPrepared event.'

    Assert-CrossModeThrows { Invoke-LocalAIRpgQwenTurnAdapter -TurnRequest $qwenTurnRequest -ResponseText '{"narration":' } 'Truncated JSON is rejected by the shared adapter contract.'
    $tamperedTurnRequest=ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject $qwenTurnRequest -Depth 40 -Compress)
    foreach($source in @($tamperedTurnRequest.SourceEvents)){if([string]$source.EventId -ceq [string]$qwenPlayerEvent.EventId){$source.Data.PlayerText='I hand the vendor 50 credits for the docking pass.'}}
    $tamperedRequestValidation=Test-LocalAIRpgTurnRequestAgainstCampaign -TurnRequest $tamperedTurnRequest -Campaign $qwenCampaign
    Assert-CrossMode (-not [bool]$tamperedRequestValidation.Valid) 'Tampered TurnRequest source data is rejected against the canonical ledger.'
    $wrongEvidence=New-CrossModeProposal -EventId $qwenPlayerEvent.EventId -Quote 'the vendor has no credits'
    $badEvidenceResult=New-LocalAIRpgTurnResult -TurnId $turnId -Narration 'The vendor waits.' -StateProposals @($wrongEvidence)
    $badEvidence=Test-LocalAIRpgTurnResult -TurnRequest $qwenTurnRequest -TurnResult $badEvidenceResult -Campaign $qwenCampaign
    Assert-CrossMode (-not [bool]$badEvidence.Valid) 'Missing/invalid evidence prevents result acceptance.'
    $missingSource=New-CrossModeProposal -EventId '00000000000000000000000000000000' -Quote $playerAction
    $missingSourceResult=New-LocalAIRpgTurnResult -TurnId $turnId -Narration 'The vendor waits.' -StateProposals @($missingSource)
    $missingSourceValidation=Test-LocalAIRpgTurnResult -TurnRequest $qwenTurnRequest -TurnResult $missingSourceResult -Campaign $qwenCampaign
    Assert-CrossMode (-not [bool]$missingSourceValidation.Valid) 'A source event outside the TurnRequest is rejected.'
    $agencyResult=New-LocalAIRpgTurnResult -TurnId $turnId -Narration 'Dalen pays the vendor and takes the docking pass.' -StateProposals @()
    $agencyValidation=Test-LocalAIRpgTurnResult -TurnRequest $qwenTurnRequest -TurnResult $agencyResult -Campaign $qwenCampaign
    Assert-CrossMode (-not [bool]$agencyValidation.Valid) 'Narration that authors Dalen action is rejected.'

    $beforeQwen=Get-LocalAIRpgCampaign -CampaignId $qwenCampaign.Metadata.CampaignId -BasePath $tempRoot
    $beforeLegacy=Get-LocalAIRpgCampaign -CampaignId $legacyCampaign.Metadata.CampaignId -BasePath $tempRoot
    Assert-CrossMode ([decimal]$beforeQwen.Projection.Credits.NetRecordedMovement -eq -9 -and [decimal]$beforeLegacy.Projection.Credits.NetRecordedMovement -eq -9) 'Neither adapter changes recorded credit movement before canonical completion.'
    Assert-CrossMode ([string]$beforeQwen.Projection.Credits.BalanceStatus -ceq 'Unknown' -and [string]$beforeLegacy.Projection.Credits.BalanceStatus -ceq 'Unknown') 'Neither adapter manufactures an absolute credit balance.'
    Assert-CrossMode ([string]$beforeQwen.Projection.CurrentLocation.Status -ceq 'Unknown' -and [string]$beforeLegacy.Projection.CurrentLocation.Status -ceq 'Unknown') 'Neither adapter manufactures current location.'

    $qwenExecution=[ordered]@{Mode='Qwen';ModelId='Synthetic-Qwen';RuntimeId='Synthetic';Role='RPG Narrator';Roles=@('RPG Narrator');Timings=[ordered]@{TotalMilliseconds=1};InputTokens=120;OutputTokens=60;ContextTokens=16384;ContextProfileId='CTX16384'}
    $qwenCompleted=Complete-LocalAIRpgTurnResult -CampaignId $qwenCampaign.Metadata.CampaignId -TurnRequest $qwenTurnRequest -TurnResult $qwen -AssistantJson $qwenJson -RequestId ('synthetic-'+$turnId) -ExecutionProvenance $qwenExecution -BasePath $tempRoot
    $legacyCompleted=Complete-LocalAIRpgTurnResult -CampaignId $legacyCampaign.Metadata.CampaignId -TurnRequest $legacyTurnRequest -TurnResult $legacy.TurnResult -AssistantJson '' -RequestId ('synthetic-'+$turnId) -ExecutionProvenance $legacy.ExecutionProvenance -BasePath $tempRoot
    $pendingQwen=Get-LocalAIRpgCampaign -CampaignId $qwenCampaign.Metadata.CampaignId -BasePath $tempRoot
    $pendingLegacy=Get-LocalAIRpgCampaign -CampaignId $legacyCampaign.Metadata.CampaignId -BasePath $tempRoot
    foreach($pending in @($pendingQwen,$pendingLegacy)){
        Assert-CrossMode ([decimal]$pending.Projection.Credits.NetRecordedMovement -eq -9) 'Persisting a TurnResult leaves the 5-credit proposal pending and projection movement unchanged.'
        Assert-CrossMode ([string]$pending.Projection.Credits.BalanceStatus -ceq 'Unknown') 'Pending state proposal leaves absolute balance Unknown.'
        Assert-CrossMode (@($pending.Projection.PendingProposals|Where-Object{$_.Status -eq 'PendingConfirmation'}).Count -eq 1) 'Exactly one 5-credit debit is pending confirmation.'
        $turnEvent=@($pending.Events|Where-Object{$_.EventType -eq 'CampaignTurnCompleted' -and [string]$_.Data.TurnId -ceq $turnId})[0]
        Assert-CrossMode (-not (Test-LocalAIRpgHasField -Object $turnEvent.Data -Name 'ModelId') -and -not (Test-LocalAIRpgHasField -Object $turnEvent.Data -Name 'RuntimeId') -and -not (Test-LocalAIRpgHasField -Object $turnEvent.Data -Name 'Timings')) 'Canonical CampaignTurnCompleted event contains no model/runtime/timing provenance.'
    }
    Assert-CrossMode ([string]$pendingQwen.ExecutionProvenance.LastTurn.Mode -ceq 'Qwen' -and [string]$pendingQwen.ExecutionProvenance.LastTurn.ModelId -ceq 'Synthetic-Qwen') 'Qwen execution provenance is stored outside canonical campaign state.'
    Assert-CrossMode ([string]$pendingLegacy.ExecutionProvenance.LastTurn.Mode -ceq 'Legacy' -and [string]$pendingLegacy.ExecutionProvenance.LastTurn.RuntimeId -ceq 'KoboldCpp') 'Legacy execution provenance is stored outside canonical campaign state.'

    $qwenProposalId=[string]$pendingQwen.Projection.PendingProposals[0].ProposalId
    $legacyProposalId=[string]$pendingLegacy.Projection.PendingProposals[0].ProposalId
    $confirmedQwen=Confirm-LocalAIRpgStateProposal -CampaignId $qwenCampaign.Metadata.CampaignId -ProposalId $qwenProposalId -Confirmation 'CONFIRM' -BasePath $tempRoot
    $confirmedLegacy=Confirm-LocalAIRpgStateProposal -CampaignId $legacyCampaign.Metadata.CampaignId -ProposalId $legacyProposalId -Confirmation 'CONFIRM' -BasePath $tempRoot
    foreach($confirmed in @($confirmedQwen,$confirmedLegacy)){
        Assert-CrossMode ([decimal]$confirmed.Projection.Credits.NetRecordedMovement -eq -14) 'Explicit confirmation records the additional 5-credit debit; cumulative movement is -14.'
        Assert-CrossMode ([string]$confirmed.Projection.Credits.BalanceStatus -ceq 'Unknown') 'Debit confirmation never invents the absolute credit balance.'
        Assert-CrossMode ([string]$confirmed.Projection.CurrentLocation.Status -ceq 'Unknown') 'Debit confirmation does not infer a current location.'
        Assert-CrossMode ([decimal]$confirmed.Projection.Credits.Transactions[-1].Amount -eq 5 -and [string]$confirmed.Projection.Credits.Transactions[-1].Payer -ceq 'Dalen') 'Committed transaction records the exact 5-credit Dalen debit.'
    }
    $qwenSummary=ConvertTo-Json -InputObject (Get-CrossModeProjectionSummary -Campaign $confirmedQwen) -Depth 32 -Compress
    $legacySummary=ConvertTo-Json -InputObject (Get-CrossModeProjectionSummary -Campaign $confirmedLegacy) -Depth 32 -Compress
    Assert-CrossMode ($qwenSummary -ceq $legacySummary) 'Qwen and Legacy produce equivalent confirmed canonical projections.'

    $desk=Get-LocalAIRpgCampaignDesk -CampaignId $qwenCampaign.Metadata.CampaignId -BasePath $tempRoot
    $journal=Get-LocalAIRpgSessionJournal -CampaignId $qwenCampaign.Metadata.CampaignId -BasePath $tempRoot
    Assert-CrossMode ([string]$desk.Credits.BalanceStatus -ceq 'Unknown') 'Read-only Campaign Desk preserves Unknown balance.'
    Assert-CrossMode (@($desk.SourceEventIds|Where-Object{[string]$_ -ceq [string]$qwenPlayerEvent.EventId}).Count -eq 1) 'Campaign Desk exposes source-event references.'
    Assert-CrossMode (@($journal|Where-Object{$_.EventType -eq 'StateProposalCommitted'}).Count -eq 1) 'Read-only Session Journal exposes explicit proposal commitment.'
    # Durable completion intent must allow recovery without asking the model to replay.
    function New-CrossModeRecoveryFixture {
        param([string]$Name,[string]$Root)
        $campaign=New-LocalAIRpgCampaign -CampaignName $Name -ConversationId ('recovery-'+[Guid]::NewGuid().ToString('N')) -BasePath $Root -ExecutionProvenance ([ordered]@{Mode='Synthetic';ModelId='Synthetic';RuntimeId='Synthetic';Role='RPG Recovery Test';Roles=@('RPG Recovery Test')})
        $turnId=[Guid]::NewGuid().ToString('N')
        $playerText='I hand the vendor 5 credits for the docking pass and ask for a printed receipt.'
        $event=Write-LocalAIRpgCampaignEvent -CampaignId $campaign.Metadata.CampaignId -EventType 'PlayerTurnPrepared' -Data ([ordered]@{TurnId=$turnId;PlayerText=$playerText;Actor='UserControlledDalen';ActorId='Dalen'}) -OperationId ('recovery-player-'+$turnId) -BasePath $Root
        $campaign=Get-LocalAIRpgCampaign -CampaignId $campaign.Metadata.CampaignId -BasePath $Root
        $packet=[pscustomobject]@{PacketSha256=(Get-LocalAIRpgSha256Text -Text ('recovery-'+$turnId));IncludedSourceEventIds=@($campaign.Events|ForEach-Object{[string]$_.EventId})}
        $request=New-LocalAIRpgTurnRequest -Campaign $campaign -CurrentTurnEvent $event -ContextPacket $packet -ActorId 'Dalen'
        $transaction=New-CrossModeProposal -EventId $event.EventId -Quote 'I hand the vendor 5 credits for the docking pass'
        $fact=[pscustomobject][ordered]@{Operation='RecordFact';Data=[pscustomobject][ordered]@{FactText='printed receipt'};SourceEventIds=@([string]$event.EventId);EvidenceQuote='ask for a printed receipt'}
        $result=New-LocalAIRpgTurnResult -TurnId $turnId -Narration 'The vendor places the docking pass and a printed receipt on the counter.' -StateProposals @($transaction,$fact)
        $execution=[ordered]@{Mode='Synthetic';ModelId='Synthetic';RuntimeId='Synthetic';Role='RPG Recovery Test';Roles=@('RPG Recovery Test');Timings=[ordered]@{TotalMilliseconds=1};InputTokens=20;OutputTokens=10}
        return [pscustomobject]@{Campaign=$campaign;TurnId=$turnId;Event=$event;Request=$request;Result=$result;Execution=$execution}
    }

    $afterEventFixture=New-CrossModeRecoveryFixture -Name 'Crash after completion event' -Root $tempRoot
    $afterEventFault={
        param($Phase,$Index)
        if([string]$Phase -ceq 'AfterCampaignTurnCompleted'){throw 'Synthetic interruption after CampaignTurnCompleted.'}
    }
    Assert-CrossModeThrows {
        Complete-LocalAIRpgTurnResult -CampaignId $afterEventFixture.Campaign.Metadata.CampaignId -TurnRequest $afterEventFixture.Request -TurnResult $afterEventFixture.Result -RequestId 'recovery-after-event' -ExecutionProvenance $afterEventFixture.Execution -BasePath $tempRoot -FaultInjector $afterEventFault
    } 'Fault injection stops after the campaign completion event.'
    $afterEventPartial=Get-LocalAIRpgCampaign -CampaignId $afterEventFixture.Campaign.Metadata.CampaignId -BasePath $tempRoot
    Assert-CrossMode (@($afterEventPartial.Events|Where-Object{$_.EventType -eq 'CampaignTurnCompleted' -and [string]$_.Data.TurnId -ceq $afterEventFixture.TurnId}).Count -eq 1 -and $afterEventPartial.Projection.PendingProposals.Count -eq 0) 'The after-event interruption fixture records exactly one completion event and no proposals yet.'
    $afterEventRecovered=Complete-LocalAIRpgTurnResult -CampaignId $afterEventFixture.Campaign.Metadata.CampaignId -TurnId $afterEventFixture.TurnId -BasePath $tempRoot
    $afterEventFinal=Get-LocalAIRpgCampaign -CampaignId $afterEventFixture.Campaign.Metadata.CampaignId -BasePath $tempRoot
    $afterEventExecution=@($afterEventFinal.ExecutionProvenance.Events|Where-Object{$_.EventType -eq 'ExecutionProvenanceRecorded' -and [string]$_.Data.TurnId -ceq $afterEventFixture.TurnId})
    $afterEventProposals=@($afterEventFinal.Projection.PendingProposals|Where-Object{@($_.SourceEventIds) -contains [string]$afterEventFixture.Event.EventId})
    Assert-CrossMode (@($afterEventFinal.Events|Where-Object{$_.EventType -eq 'CampaignTurnCompleted' -and [string]$_.Data.TurnId -ceq $afterEventFixture.TurnId}).Count -eq 1) 'Retry after the completion-event interruption does not duplicate the completed turn.'
    Assert-CrossMode ($afterEventProposals.Count -eq 2 -and $afterEventExecution.Count -eq 1) 'Retry recovers both proposals and exactly one matching execution-provenance record.'

    $midProposalFixture=New-CrossModeRecoveryFixture -Name 'Crash midway through proposals' -Root $tempRoot
    $midProposalFault={
        param($Phase,$Index)
        if([string]$Phase -ceq 'AfterProposalStored' -and [int]$Index -eq 0){throw 'Synthetic interruption after the first stored proposal.'}
    }
    Assert-CrossModeThrows {
        Complete-LocalAIRpgTurnResult -CampaignId $midProposalFixture.Campaign.Metadata.CampaignId -TurnRequest $midProposalFixture.Request -TurnResult $midProposalFixture.Result -RequestId 'recovery-mid-proposal' -ExecutionProvenance $midProposalFixture.Execution -BasePath $tempRoot -FaultInjector $midProposalFault
    } 'Fault injection stops midway through proposal storage.'
    $midProposalPartial=Get-LocalAIRpgCampaign -CampaignId $midProposalFixture.Campaign.Metadata.CampaignId -BasePath $tempRoot
    $partialProposals=@($midProposalPartial.Projection.PendingProposals|Where-Object{@($_.SourceEventIds) -contains [string]$midProposalFixture.Event.EventId})
    Assert-CrossMode ($partialProposals.Count -eq 1) 'The midway interruption leaves exactly the first proposal stored.'
    $firstStableProposalId=[string]$partialProposals[0].ProposalId
    $midProposalRecovered=Complete-LocalAIRpgTurnResult -CampaignId $midProposalFixture.Campaign.Metadata.CampaignId -TurnId $midProposalFixture.TurnId -BasePath $tempRoot
    $midProposalFinal=Get-LocalAIRpgCampaign -CampaignId $midProposalFixture.Campaign.Metadata.CampaignId -BasePath $tempRoot
    $finalProposals=@($midProposalFinal.Projection.PendingProposals|Where-Object{@($_.SourceEventIds) -contains [string]$midProposalFixture.Event.EventId})
    $finalExecution=@($midProposalFinal.ExecutionProvenance.Events|Where-Object{$_.EventType -eq 'ExecutionProvenanceRecorded' -and [string]$_.Data.TurnId -ceq $midProposalFixture.TurnId})
    Assert-CrossMode ($finalProposals.Count -eq 2 -and @($finalProposals|Where-Object{$_.ProposalId -ceq $firstStableProposalId}).Count -eq 1) 'Recovery preserves the stable first ProposalId and adds exactly one second proposal.'
    Assert-CrossMode (@($midProposalFinal.Events|Where-Object{$_.EventType -eq 'CampaignTurnCompleted' -and [string]$_.Data.TurnId -ceq $midProposalFixture.TurnId}).Count -eq 1 -and $finalExecution.Count -eq 1) 'Mid-proposal recovery ends with one completed turn and one execution-provenance record.'
    Write-Host 'LOCALAI RPG CROSS-MODE TESTS PASS' -ForegroundColor Green
    Write-Host ('LOCALAI_RPG_CROSSMODE_ASSERTION_COUNT: '+$script:assertions)
}catch{
    Write-Host ('LOCALAI RPG CROSS-MODE TEST FAILURE: '+$_.Exception.Message) -ForegroundColor Red
    Write-Host $_.ScriptStackTrace -ForegroundColor DarkGray
    exit 1
}finally{
    if(Test-Path -LiteralPath $tempRoot -PathType Container){Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue}
}
