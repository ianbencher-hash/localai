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
function Get-CrossModeCampaignJournalSnapshot {
    param([Parameter(Mandatory=$true)][string]$CampaignId,[Parameter(Mandatory=$true)][string]$BasePath)
    $paths=Get-LocalAIRpgCampaignPaths -CampaignId $CampaignId -BasePath $BasePath
    $snapshot=[ordered]@{}
    foreach($entry in @(
        [pscustomobject]@{Name='Metadata';Path=$paths.MetadataPath},
        [pscustomobject]@{Name='Events';Path=$paths.EventsPath},
        [pscustomobject]@{Name='Projection';Path=$paths.ProjectionPath},
        [pscustomobject]@{Name='Execution';Path=$paths.ExecutionPath}
    )){
        if(Test-Path -LiteralPath $entry.Path -PathType Leaf){
            $snapshot[$entry.Name]=[Convert]::ToBase64String([IO.File]::ReadAllBytes($entry.Path))
        }else{
            $snapshot[$entry.Name]='<missing>'
        }
    }
    return [pscustomobject]$snapshot
}
function Test-CrossModeCampaignJournalSnapshot {
    param([Parameter(Mandatory=$true)]$Before,[Parameter(Mandatory=$true)]$After)
    foreach($name in @('Metadata','Events','Projection','Execution')){
        if([string](Get-LocalAIRpgField -Object $Before -Name $name -Default '') -cne
           [string](Get-LocalAIRpgField -Object $After -Name $name -Default '')){return $false}
    }
    return $true
}

function Assert-CrossModeSessionJournal {
    param(
        [Parameter(Mandatory=$true)][string]$CampaignId,
        [Parameter(Mandatory=$true)][int]$ExpectedEventCount,
        [Parameter(Mandatory=$true)][AllowEmptyCollection()][string[]]$ExpectedEventTypes,
        [Parameter(Mandatory=$true)][AllowEmptyCollection()][string[]]$ExpectedCommitProposalIds,
        [Parameter(Mandatory=$true)][string]$BasePath,
        [Parameter(Mandatory=$true)][string]$Label
    )
    $campaign=Get-LocalAIRpgCampaign -CampaignId $CampaignId -BasePath $BasePath
    $before=Get-CrossModeCampaignJournalSnapshot -CampaignId $CampaignId -BasePath $BasePath
    $journal=@(Get-LocalAIRpgSessionJournal -CampaignId $CampaignId -BasePath $BasePath)
    $after=Get-CrossModeCampaignJournalSnapshot -CampaignId $CampaignId -BasePath $BasePath
    Assert-CrossMode (Test-CrossModeCampaignJournalSnapshot -Before $before -After $after) ($Label+' Session Journal read leaves metadata, event ledger, projection and execution journal byte-for-byte unchanged.')

    $events=@($campaign.Events)
    $expectedTypes=@($ExpectedEventTypes)
    Assert-CrossMode ($events.Count -eq $ExpectedEventCount -and $journal.Count -eq $ExpectedEventCount -and $expectedTypes.Count -eq $ExpectedEventCount) ($Label+' Session Journal returns the complete expected '+$ExpectedEventCount+'-row campaign ledger.')
    for($i=0;$i -lt $ExpectedEventCount;$i++){
        $expectedEvent=$events[$i]
        $row=$journal[$i]
        $expectedSourceText=Get-LocalAIRpgSourceText -Event $expectedEvent
        $dataMatches=(ConvertTo-LocalAIRpgCompactJson -Value $row.Data) -ceq (ConvertTo-LocalAIRpgCompactJson -Value $expectedEvent.Data)
        Assert-CrossMode (
            [int]$row.Sequence -eq [int]$expectedEvent.Sequence -and
            [string]$row.EventId -ceq [string]$expectedEvent.EventId -and
            [string]$row.AtUtc -ceq [string]$expectedEvent.AtUtc -and
            [string]$row.EventType -ceq [string]$expectedEvent.EventType -and
            [string]$row.SourceText -ceq [string]$expectedSourceText -and
            $dataMatches
        ) ($Label+' journal row '+$i+' exactly matches its campaign ledger event and preserves sequence order, metadata, source text and Data.')
        Assert-CrossMode ([string]$row.EventType -ceq [string]$expectedTypes[$i]) ($Label+' journal row '+$i+' has the expected fixture EventType in order.')
    }

    $committedRows=@($journal|Where-Object{$_.EventType -ceq 'StateProposalCommitted'})
    $actualIds=@($committedRows|ForEach-Object{[string]$_.Data.ProposalId})
    $expectedIds=@($ExpectedCommitProposalIds)
    $expectedUnique=@($expectedIds|Select-Object -Unique)
    $actualUnique=@($actualIds|Select-Object -Unique)
    $expectedKey=[string]::Join('|',[string[]]@($expectedUnique|Sort-Object -CaseSensitive))
    $actualKey=[string]::Join('|',[string[]]@($actualUnique|Sort-Object -CaseSensitive))
    Assert-CrossMode (
        $committedRows.Count -eq $expectedIds.Count -and
        $expectedUnique.Count -eq $expectedIds.Count -and
        $actualUnique.Count -eq $actualIds.Count -and
        $actualKey -ceq $expectedKey
    ) ($Label+' Session Journal exposes exactly the expected committed ProposalId set, without missing IDs, duplicates or extras.')
    foreach($proposalId in $expectedIds){
        Assert-CrossMode (@($committedRows|Where-Object{[string]$_.Data.ProposalId -ceq [string]$proposalId}).Count -eq 1) ($Label+' committed ProposalId '+$proposalId+' occurs exactly once in the Session Journal.')
    }
}

function Copy-CrossModeMap {
    param($InputObject,[string]$OmitField='')
    $copy=[ordered]@{}
    if($InputObject -is [System.Collections.IDictionary]){
        foreach($key in $InputObject.Keys){if([string]$key -cne $OmitField){$copy[[string]$key]=$InputObject[$key]}}
    }else{
        foreach($property in $InputObject.PSObject.Properties){if([string]$property.Name -cne $OmitField){$copy[[string]$property.Name]=$property.Value}}
    }
    return $copy
}
function Copy-CrossModeObject {
    param($InputObject,[string]$OmitField='')
    return [pscustomobject](Copy-CrossModeMap -InputObject $InputObject -OmitField $OmitField)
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


    # Session Journal cardinality zero: the newly created campaign has only its
    # creation and accepted-continuity events, before any player turn is prepared.
    $zeroCommitEventTypes=@('CampaignCreated','ContinuityFactRecorded')
    Assert-CrossModeSessionJournal -CampaignId $qwenCampaign.Metadata.CampaignId -ExpectedEventCount 2 -ExpectedEventTypes $zeroCommitEventTypes -ExpectedCommitProposalIds @() -BasePath $tempRoot -Label 'Qwen zero-commit fixture'
    Assert-CrossModeSessionJournal -CampaignId $legacyCampaign.Metadata.CampaignId -ExpectedEventCount 2 -ExpectedEventTypes $zeroCommitEventTypes -ExpectedCommitProposalIds @() -BasePath $tempRoot -Label 'Legacy zero-commit fixture'

    $playerAction='I hand the vendor 5 credits for the docking pass.'
    $turnId=[Guid]::NewGuid().ToString('N')
    $qwenPlayerEvent=Write-LocalAIRpgCampaignEvent -CampaignId $qwenCampaign.Metadata.CampaignId -EventType 'PlayerTurnPrepared' -Data ([ordered]@{TurnId=$turnId;PlayerText=$playerAction;RequestId=('synthetic-'+$turnId);ActorId='Dalen'}) -OperationId ('crossmode-player-turn-'+$turnId) -BasePath $tempRoot
    $legacyPlayerEvent=Write-LocalAIRpgCampaignEvent -CampaignId $legacyCampaign.Metadata.CampaignId -EventType 'PlayerTurnPrepared' -Data ([ordered]@{TurnId=$turnId;PlayerText=$playerAction;RequestId=('synthetic-'+$turnId);ActorId='Dalen'}) -OperationId ('crossmode-player-turn-'+$turnId) -BasePath $tempRoot
    $qwenCampaign=Get-LocalAIRpgCampaign -CampaignId $qwenCampaign.Metadata.CampaignId -BasePath $tempRoot
    $legacyCampaign=Get-LocalAIRpgCampaign -CampaignId $legacyCampaign.Metadata.CampaignId -BasePath $tempRoot
    $qwenPacket=[pscustomobject]@{PacketSha256=(Get-LocalAIRpgSha256Text -Text ('qwen-'+$turnId));IncludedSourceEventIds=@($qwenCampaign.Events|ForEach-Object{[string]$_.EventId})}
    $legacyPacket=[pscustomobject]@{PacketSha256=(Get-LocalAIRpgSha256Text -Text ('legacy-'+$turnId));IncludedSourceEventIds=@($legacyCampaign.Events|ForEach-Object{[string]$_.EventId})}
    $qwenTurnRequest=New-LocalAIRpgTurnRequest -Campaign $qwenCampaign -CurrentTurnEvent $qwenPlayerEvent -ContextPacket $qwenPacket -ActorId 'Dalen'
    # Producer-boundary compatibility: malformed packet IDs must fail before
    # the Legacy adapter can invoke either an injected StageInvoker or the real
    # Invoke-PipelineDefinition path. Snapshot all four campaign/provenance files
    # at the constructor boundary and compare them byte-for-byte after rejection.
    $script:invalidSourcePipelineDefinitionCalls=0
    function Invoke-PipelineDefinition {
        param([string]$PipelineId,[string]$InputTextOverride,[switch]$NonInteractiveBenchmarkRun)
        $script:invalidSourcePipelineDefinitionCalls++
        throw 'Invoke-PipelineDefinition must not be entered for a rejected source packet.'
    }
    foreach($badPacketKind in @('duplicate','foreign')){
        $legacyBoundaryCampaign=Get-LocalAIRpgCampaign -CampaignId $legacyCampaign.Metadata.CampaignId -BasePath $tempRoot
        $legacyBoundaryPacket=Copy-CrossModeObject -InputObject $legacyPacket
        $legacyBoundaryIds=@($legacyPacket.IncludedSourceEventIds)
        if($badPacketKind -ceq 'duplicate'){
            $legacyBoundaryIds+=@([string]$legacyPlayerEvent.EventId)
        }else{
            $legacyBoundaryIds+=@([Guid]::NewGuid().ToString('N'))
        }
        $legacyBoundaryPacket.IncludedSourceEventIds=$legacyBoundaryIds
        $legacyBoundaryBefore=Get-CrossModeCampaignJournalSnapshot -CampaignId $legacyCampaign.Metadata.CampaignId -BasePath $tempRoot
        $script:invalidSourceStageCalls=New-Object System.Collections.ArrayList
        $invalidSourceStageInvoker={
            param($Stage,$TurnRequest,$PreviousOutput)
            [void]$script:invalidSourceStageCalls.Add([string]$Stage.Id)
            return '{}'
        }
        $legacyBoundaryError=''
        try{
            $badLegacyTurnRequest=New-LocalAIRpgTurnRequest -Campaign $legacyBoundaryCampaign -CurrentTurnEvent $legacyPlayerEvent -ContextPacket $legacyBoundaryPacket -ActorId 'Dalen'
            [void](Invoke-LocalAIRpgLegacyCampaignTurn -TurnRequest $badLegacyTurnRequest -PipelineDefinitionPath $pipelinePath -BasePath $tempRoot -StageInvoker $invalidSourceStageInvoker)
        }catch{$legacyBoundaryError=$_.Exception.Message}
        $expectedProducerError=if($badPacketKind -ceq 'duplicate'){'duplicate event ID'}else{'foreign or unknown canonical event ID'}
        Assert-CrossMode ($legacyBoundaryError.Contains($expectedProducerError)) ('Legacy '+$badPacketKind+' packet IDs are rejected by New-LocalAIRpgTurnRequest before the campaign adapter.')

        $legacyPipelineBoundaryError=''
        try{
            $badLegacyPipelineRequest=New-LocalAIRpgTurnRequest -Campaign $legacyBoundaryCampaign -CurrentTurnEvent $legacyPlayerEvent -ContextPacket $legacyBoundaryPacket -ActorId 'Dalen'
            [void](Invoke-LocalAIRpgLegacyCampaignTurn -TurnRequest $badLegacyPipelineRequest -PipelineDefinitionPath $pipelinePath -BasePath $tempRoot)
        }catch{$legacyPipelineBoundaryError=$_.Exception.Message}
        Assert-CrossMode ($legacyPipelineBoundaryError.Contains($expectedProducerError)) ('Legacy '+$badPacketKind+' packet IDs are rejected before the no-StageInvoker pipeline route.')
        Assert-CrossMode (@($script:invalidSourceStageCalls).Count -eq 0) ('Legacy '+$badPacketKind+' packet IDs never enter StageInvoker.')
        Assert-CrossMode ($script:invalidSourcePipelineDefinitionCalls -eq 0) ('Legacy '+$badPacketKind+' packet IDs never enter Invoke-PipelineDefinition on the normal pipeline route.')
        $legacyBoundaryAfter=Get-CrossModeCampaignJournalSnapshot -CampaignId $legacyCampaign.Metadata.CampaignId -BasePath $tempRoot
        Assert-CrossMode (Test-CrossModeCampaignJournalSnapshot -Before $legacyBoundaryBefore -After $legacyBoundaryAfter) ('Legacy '+$badPacketKind+' producer rejection leaves campaign metadata, event ledger, projection and execution/provenance journal byte-for-byte unchanged.')
    }
    Remove-Item Function:\Invoke-PipelineDefinition -ErrorAction SilentlyContinue

    $legacyTurnRequest=New-LocalAIRpgTurnRequest -Campaign $legacyCampaign -CurrentTurnEvent $legacyPlayerEvent -ContextPacket $legacyPacket -ActorId 'Dalen'
    $qwenProposal=New-CrossModeProposal -EventId $qwenPlayerEvent.EventId -Quote $playerAction
    $script:legacyProposal=New-CrossModeProposal -EventId $legacyPlayerEvent.EventId -Quote $playerAction

    # Collection-shape contract at the shared engine boundary.
    $emptyShape=Get-LocalAIRpgCollectionField -Object ([ordered]@{Items=@()}) -Name 'Items' -AllowEmpty
    $oneShape=Get-LocalAIRpgCollectionField -Object ([ordered]@{Items=@('one')}) -Name 'Items' -AllowEmpty
    $manyShape=Get-LocalAIRpgCollectionField -Object ([ordered]@{Items=@('one','two')}) -Name 'Items' -AllowEmpty
    Assert-CrossMode ($emptyShape.Value -is [System.Collections.IList] -and $emptyShape.Value.Count -eq 0) 'Explicit empty collection shape is preserved.'
    Assert-CrossMode ($oneShape.Value -is [System.Collections.IList] -and $oneShape.Value.Count -eq 1 -and $oneShape.Value[0] -ceq 'one') 'One-item collection shape is preserved without scalar unrolling.'
    Assert-CrossMode ($manyShape.Value -is [System.Collections.IList] -and $manyShape.Value.Count -eq 2) 'Multiple-item collection shape is preserved.'
    Assert-CrossModeThrows { Get-LocalAIRpgCollectionField -Object ([ordered]@{}) -Name 'Items' -AllowEmpty } 'Missing collections are not defaulted to empty.'
    Assert-CrossModeThrows { Get-LocalAIRpgCollectionField -Object ([ordered]@{Items=$null}) -Name 'Items' -AllowEmpty } 'Explicit null collections are distinct from missing collections.'
    Assert-CrossModeThrows { Get-LocalAIRpgCollectionField -Object ([ordered]@{Items='one'}) -Name 'Items' -AllowEmpty } 'Scalar strings are not promoted to one-item collections.'
    Assert-CrossModeThrows { Get-LocalAIRpgCollectionField -Object ([ordered]@{Items=@()}) -Name 'Items' } 'Required non-empty collections reject explicit empty arrays.'

    # The TurnRequest producer and validator carry recent-turn windows of zero, one and multiple records.
    $recentCases=@(
        [pscustomobject]@{Label='zero';Items=@()},
        [pscustomobject]@{Label='one';Items=@([pscustomobject]@{TurnId='recent-1';Narration='First recent turn'})},
        [pscustomobject]@{Label='multiple';Items=@([pscustomobject]@{TurnId='recent-1';Narration='First recent turn'},[pscustomobject]@{TurnId='recent-2';Narration='Second recent turn'})}
    )
    foreach($recentCase in $recentCases){
        $shapeProjection=Copy-CrossModeMap -InputObject $qwenCampaign.Projection
        $shapeProjection['RecentTurns']=$recentCase.Items
        $shapeCampaign=[pscustomobject]@{Metadata=$qwenCampaign.Metadata;Events=$qwenCampaign.Events;Projection=$shapeProjection}
        $shapeRequest=New-LocalAIRpgTurnRequest -Campaign $shapeCampaign -CurrentTurnEvent $qwenPlayerEvent -ContextPacket $qwenPacket -ActorId 'Dalen'
        $shapeValidation=Test-LocalAIRpgTurnRequestAgainstCampaign -TurnRequest $shapeRequest -Campaign $shapeCampaign
        Assert-CrossMode ($shapeRequest.RecentAcceptedTurns -is [System.Collections.IList] -and @($shapeRequest.RecentAcceptedTurns).Count -eq $recentCase.Items.Count) ('TurnRequest producer preserves '+$recentCase.Label+' recent-turn arrays.')
        Assert-CrossMode ([bool]$shapeValidation.Valid) ('TurnRequest validator accepts matching '+$recentCase.Label+' recent-turn arrays.')
    }
    foreach($badProjectionKind in @('missing','null','scalar')){
        $badProjection=Copy-CrossModeMap -InputObject $qwenCampaign.Projection
        if($badProjectionKind -ceq 'missing'){$badProjection.Remove('RecentTurns')}elseif($badProjectionKind -ceq 'null'){$badProjection['RecentTurns']=$null}else{$badProjection['RecentTurns']='one'}
        $badCampaign=[pscustomobject]@{Metadata=$qwenCampaign.Metadata;Events=$qwenCampaign.Events;Projection=$badProjection}
        Assert-CrossModeThrows { New-LocalAIRpgTurnRequest -Campaign $badCampaign -CurrentTurnEvent $qwenPlayerEvent -ContextPacket $qwenPacket -ActorId 'Dalen' } ('TurnRequest producer rejects '+$badProjectionKind+' canonical RecentTurns.')
    }
    $oneItemPacket=[pscustomobject]@{PacketSha256=(Get-LocalAIRpgSha256Text -Text 'one-source-context-packet');IncludedSourceEventIds=@([string]$qwenPlayerEvent.EventId)}
    $oneItemPacketRequest=New-LocalAIRpgTurnRequest -Campaign $qwenCampaign -CurrentTurnEvent $qwenPlayerEvent -ContextPacket $oneItemPacket -ActorId 'Dalen'
    $oneItemPacketValidation=Test-LocalAIRpgTurnRequestAgainstCampaign -TurnRequest $oneItemPacketRequest -Campaign $qwenCampaign
    Assert-CrossMode ([bool]$oneItemPacketValidation.Valid -and $oneItemPacketRequest.SourceEventIds.Count -eq 1 -and $oneItemPacketRequest.SourceEvents.Count -eq 1) 'One-item IncludedSourceEventIds produces one-item canonical source catalogues.'
    foreach($badKind in @('missing','null','scalar')){
        if($badKind -ceq 'missing'){$badRequest=Copy-CrossModeObject -InputObject $qwenTurnRequest -OmitField 'RecentAcceptedTurns'}
        else{$badRequest=Copy-CrossModeObject -InputObject $qwenTurnRequest;if($badKind -ceq 'null'){$badRequest.RecentAcceptedTurns=$null}else{$badRequest.RecentAcceptedTurns='one'}}
        $badValidation=Test-LocalAIRpgTurnRequestAgainstCampaign -TurnRequest $badRequest -Campaign $qwenCampaign
        $expected=if($badKind -ceq 'missing'){'Collection field is missing: RecentAcceptedTurns'}elseif($badKind -ceq 'null'){'Collection field is explicitly null: RecentAcceptedTurns'}else{'Collection field must be an array or IList: RecentAcceptedTurns'}
        Assert-CrossMode (-not [bool]$badValidation.Valid -and @($badValidation.Errors|Where-Object{$_ -like ('*'+$expected+'*')}).Count -eq 1) ('RecentAcceptedTurns '+$badKind+' shape is rejected distinctly.')
    }

    # Required source catalogues reject zero/missing/null/scalar, while one/many entries validate.
    $oneSourceRequest=Copy-CrossModeObject -InputObject $qwenTurnRequest
    $oneSourceRecord=@($qwenTurnRequest.SourceEvents|Where-Object{$_.EventId -ceq [string]$qwenPlayerEvent.EventId})[0]
    $oneSourceRequest.SourceEventIds=@([string]$qwenPlayerEvent.EventId)
    $oneSourceRequest.SourceEvents=@($oneSourceRecord)
    $oneSourceValidation=Test-LocalAIRpgTurnRequestAgainstCampaign -TurnRequest $oneSourceRequest -Campaign $qwenCampaign
    Assert-CrossMode ([bool]$oneSourceValidation.Valid -and $oneSourceRequest.SourceEventIds.Count -eq 1 -and $oneSourceRequest.SourceEvents.Count -eq 1) 'One-item SourceEventIds and SourceEvents catalogues validate.'
    $manySourceValidation=Test-LocalAIRpgTurnRequestAgainstCampaign -TurnRequest $qwenTurnRequest -Campaign $qwenCampaign
    Assert-CrossMode ([bool]$manySourceValidation.Valid -and $qwenTurnRequest.SourceEventIds.Count -gt 1 -and $qwenTurnRequest.SourceEvents.Count -gt 1) 'Multiple-item SourceEventIds and SourceEvents catalogues validate.'
    $reversedPacket=Copy-CrossModeObject -InputObject $qwenPacket
    $reversedPacketIds=@($qwenPacket.IncludedSourceEventIds)
    [Array]::Reverse($reversedPacketIds)
    $reversedPacket.IncludedSourceEventIds=$reversedPacketIds
    $reversedPacketRequest=New-LocalAIRpgTurnRequest -Campaign $qwenCampaign -CurrentTurnEvent $qwenPlayerEvent -ContextPacket $reversedPacket -ActorId 'Dalen'
    $expectedCanonicalSourceOrder=@($qwenCampaign.Events|Where-Object{
        $eventId=[string]$_.EventId
        @($reversedPacketIds|Where-Object{[string]::Equals([string]$_,$eventId,[System.StringComparison]::Ordinal)}).Count -gt 0
    }|ForEach-Object{[string]$_.EventId})
    Assert-CrossMode (($reversedPacketRequest.SourceEventIds -join '|') -ceq ($expectedCanonicalSourceOrder -join '|') -and
        ($reversedPacketRequest.SourceEventIds -join '|') -cne ($reversedPacketIds -join '|')) 'Request construction preserves canonical campaign-event ordering even when the packet ID list is reversed.'

    $zeroSourceRequest=Copy-CrossModeObject -InputObject $qwenTurnRequest
    $zeroSourceRequest.SourceEventIds=@()
    $zeroSourceRequest.SourceEvents=@()
    $zeroSourceValidation=Test-LocalAIRpgTurnRequestAgainstCampaign -TurnRequest $zeroSourceRequest -Campaign $qwenCampaign
    Assert-CrossMode (-not [bool]$zeroSourceValidation.Valid -and @($zeroSourceValidation.Errors|Where-Object{$_ -like '*Collection field must contain at least one item: SourceEventIds*'}).Count -eq 1 -and @($zeroSourceValidation.Errors|Where-Object{$_ -like '*Collection field must contain at least one item: SourceEvents*'}).Count -eq 1) 'Zero-item source catalogues are rejected at the shared contract.'
    foreach($fieldName in @('SourceEventIds','SourceEvents')){
        foreach($badKind in @('missing','null','scalar')){
            if($badKind -ceq 'missing'){$badRequest=Copy-CrossModeObject -InputObject $qwenTurnRequest -OmitField $fieldName}
            else{
                $badRequest=Copy-CrossModeObject -InputObject $qwenTurnRequest
                if($badKind -ceq 'null'){$badRequest.$fieldName=$null}else{$badRequest.$fieldName='one'}
            }
            $badValidation=Test-LocalAIRpgTurnRequestAgainstCampaign -TurnRequest $badRequest -Campaign $qwenCampaign
            $expected=if($badKind -ceq 'missing'){'Collection field is missing: '+$fieldName}elseif($badKind -ceq 'null'){'Collection field is explicitly null: '+$fieldName}else{'Collection field must be an array or IList: '+$fieldName}
            Assert-CrossMode (-not [bool]$badValidation.Valid -and @($badValidation.Errors|Where-Object{$_ -like ('*'+$expected+'*')}).Count -eq 1) ('TurnRequest '+$fieldName+' '+$badKind+' shape is rejected.')
        }
    }
    foreach($packetKind in @('missing','null','scalar','zero')){
        if($packetKind -ceq 'missing'){$badPacket=Copy-CrossModeObject -InputObject $qwenPacket -OmitField 'IncludedSourceEventIds'}
        else{
            $badPacket=Copy-CrossModeObject -InputObject $qwenPacket
            if($packetKind -ceq 'null'){$badPacket.IncludedSourceEventIds=$null}elseif($packetKind -ceq 'scalar'){$badPacket.IncludedSourceEventIds='one'}else{$badPacket.IncludedSourceEventIds=@()}
        }
        Assert-CrossModeThrows { New-LocalAIRpgTurnRequest -Campaign $qwenCampaign -CurrentTurnEvent $qwenPlayerEvent -ContextPacket $badPacket -ActorId 'Dalen' } ('TurnRequest producer rejects '+$packetKind+' IncludedSourceEventIds.')
    }
    # Original packet item validation covers null/blank/non-string/malformed
    # values and ambiguous canonical IDs, all before any catalogue is constructed.
    foreach($malformedCase in @(
        [pscustomobject]@{Name='null';Value=$null;Expected='null or non-string'},
        [pscustomobject]@{Name='blank';Value=' ';Expected='blank event ID'},
        [pscustomobject]@{Name='non-string';Value=42;Expected='null or non-string'},
        [pscustomobject]@{Name='malformed';Value='not-a-canonical-event-id';Expected='malformed event ID'}
    )){
        $badPacket=Copy-CrossModeObject -InputObject $qwenPacket
        $badIds=New-Object System.Collections.ArrayList
        foreach($existingId in @($qwenPacket.IncludedSourceEventIds)){[void]$badIds.Add($existingId)}
        [void]$badIds.Add($malformedCase.Value)
        $badPacket.IncludedSourceEventIds=$badIds
        $before=Get-CrossModeCampaignJournalSnapshot -CampaignId $qwenCampaign.Metadata.CampaignId -BasePath $tempRoot
        $producerError=''
        try{[void](New-LocalAIRpgTurnRequest -Campaign $qwenCampaign -CurrentTurnEvent $qwenPlayerEvent -ContextPacket $badPacket -ActorId 'Dalen')}
        catch{$producerError=$_.Exception.Message}
        Assert-CrossMode ($producerError.Contains([string]$malformedCase.Expected)) ('TurnRequest producer rejects '+$malformedCase.Name+' original source ID values without coercion.')
        $after=Get-CrossModeCampaignJournalSnapshot -CampaignId $qwenCampaign.Metadata.CampaignId -BasePath $tempRoot
        Assert-CrossMode (Test-CrossModeCampaignJournalSnapshot -Before $before -After $after) ('Rejected '+$malformedCase.Name+' source ID leaves campaign and provenance journals unchanged.')
    }
    $ambiguousEvents=@($qwenCampaign.Events)+@($qwenCampaign.Events[0])
    $ambiguousCampaign=[pscustomobject]@{Metadata=$qwenCampaign.Metadata;Events=$ambiguousEvents;Projection=$qwenCampaign.Projection}
    $ambiguousError=''
    try{[void](New-LocalAIRpgTurnRequest -Campaign $ambiguousCampaign -CurrentTurnEvent $qwenPlayerEvent -ContextPacket $qwenPacket -ActorId 'Dalen')}
    catch{$ambiguousError=$_.Exception.Message}
    Assert-CrossMode ($ambiguousError.Contains('resolves ambiguously to multiple canonical events')) 'TurnRequest producer rejects a packet EventId that resolves to multiple canonical records.'

    $currentOmittedPacket=Copy-CrossModeObject -InputObject $qwenPacket
    $currentOmittedPacket.IncludedSourceEventIds=@($qwenPacket.IncludedSourceEventIds|Where-Object{[string]$_ -cne [string]$qwenPlayerEvent.EventId})
    $currentOmittedError=''
    try{[void](New-LocalAIRpgTurnRequest -Campaign $qwenCampaign -CurrentTurnEvent $qwenPlayerEvent -ContextPacket $currentOmittedPacket -ActorId 'Dalen')}
    catch{$currentOmittedError=$_.Exception.Message}
    Assert-CrossMode ($currentOmittedError -like '*must include the exact current PlayerTurnPrepared EventId exactly once*') 'TurnRequest producer requires the exact current PlayerTurnPrepared source ID.'

    $mismatchedCurrentEvent=Copy-CrossModeObject -InputObject $qwenPlayerEvent
    $mismatchedCurrentData=Copy-CrossModeObject -InputObject $qwenPlayerEvent.Data
    $mismatchedCurrentData.PlayerText='A different current player action.'
    $mismatchedCurrentEvent.Data=$mismatchedCurrentData
    $mismatchedCurrentError=''
    try{[void](New-LocalAIRpgTurnRequest -Campaign $qwenCampaign -CurrentTurnEvent $mismatchedCurrentEvent -ContextPacket $qwenPacket -ActorId 'Dalen')}
    catch{$mismatchedCurrentError=$_.Exception.Message}
    Assert-CrossMode ($mismatchedCurrentError.Contains('does not match the exact canonical PlayerTurnPrepared event')) 'TurnRequest producer binds CurrentTurnEvent PlayerAction to its canonical event.'


    # TurnResult production, validation and JSON parsing preserve zero, one and multiple proposals.
    $factProposal=[pscustomobject][ordered]@{Operation='RecordFact';Data=[pscustomobject][ordered]@{FactText='docking pass'};SourceEventIds=@([string]$qwenPlayerEvent.EventId);EvidenceQuote=$playerAction}
    $resultCases=@(
        [pscustomobject]@{Label='zero';Result=(New-LocalAIRpgTurnResult -TurnId $turnId -Narration 'The vendor waits for Dalen to respond.' -StateProposals @());Count=0},
        [pscustomobject]@{Label='one';Result=(New-LocalAIRpgTurnResult -TurnId $turnId -Narration 'The vendor waits for Dalen to respond.' -StateProposals @($qwenProposal));Count=1},
        [pscustomobject]@{Label='multiple';Result=(New-LocalAIRpgTurnResult -TurnId $turnId -Narration 'The vendor waits for Dalen to respond.' -StateProposals @($qwenProposal,$factProposal));Count=2}
    )
    foreach($resultCase in $resultCases){
        $resultValidation=Test-LocalAIRpgTurnResult -TurnRequest $qwenTurnRequest -TurnResult $resultCase.Result -Campaign $qwenCampaign
        Assert-CrossMode ($resultCase.Result.StateProposals -is [System.Collections.IList] -and $resultCase.Result.StateProposals.Count -eq $resultCase.Count -and [bool]$resultValidation.Valid) ('TurnResult '+$resultCase.Label+' StateProposals array validates with preserved shape.')
        $json=ConvertTo-Json -InputObject ([ordered]@{schema_version=1;turn_id=$turnId;narration='The vendor waits for Dalen to respond.';state_proposals=@($resultCase.Result.StateProposals)}) -Depth 20 -Compress
        $parsed=ConvertFrom-LocalAIRpgTurnResponse -TurnRequest $qwenTurnRequest -ResponseText $json
        Assert-CrossMode ($parsed.StateProposals -is [System.Collections.IList] -and $parsed.StateProposals.Count -eq $resultCase.Count) ('JSON parser preserves a '+$resultCase.Label+'-item StateProposals array.')
    }
    foreach($badKind in @('missing','null','scalar')){
        if($badKind -ceq 'missing'){$badResult=Copy-CrossModeObject -InputObject $resultCases[0].Result -OmitField 'StateProposals'}
        else{$badResult=Copy-CrossModeObject -InputObject $resultCases[0].Result;if($badKind -ceq 'null'){$badResult.StateProposals=$null}else{$badResult.StateProposals='one'}}
        $badValidation=Test-LocalAIRpgTurnResult -TurnRequest $qwenTurnRequest -TurnResult $badResult -Campaign $qwenCampaign
        $expected=if($badKind -ceq 'missing'){'Collection field is missing: StateProposals'}elseif($badKind -ceq 'null'){'Collection field is explicitly null: StateProposals'}else{'Collection field must be an array or IList: StateProposals'}
        Assert-CrossMode (-not [bool]$badValidation.Valid -and @($badValidation.Errors|Where-Object{$_ -like ('*'+$expected+'*')}).Count -eq 1) ('TurnResult StateProposals '+$badKind+' shape is rejected.')
    }
    Assert-CrossModeThrows { New-LocalAIRpgTurnResult -TurnId $turnId -Narration 'The vendor waits.' -StateProposals $null } 'TurnResult producer rejects explicit null.'
    Assert-CrossModeThrows { New-LocalAIRpgTurnResult -TurnId $turnId -Narration 'The vendor waits.' -StateProposals 'one' } 'TurnResult producer rejects scalar input.'
    foreach($badJson in @(
        '{"narration":"The vendor waits."}',
        '{"narration":"The vendor waits.","state_proposals":null}',
        '{"narration":"The vendor waits.","state_proposals":"one"}'
    )){
        Assert-CrossModeThrows { ConvertFrom-LocalAIRpgTurnResponse -TurnRequest $qwenTurnRequest -ResponseText $badJson } 'JSON response parser rejects missing/null/scalar state_proposals.'
    }

    # Proposal evidence source IDs allow one/multiple, reject empty/missing/null/scalar, and retain the snake-case alias.
    $proposalShapeCampaign=New-LocalAIRpgCampaign -CampaignName 'Proposal collection-shape fixture' -ConversationId ('proposal-shape-'+[Guid]::NewGuid().ToString('N')) -BasePath $tempRoot
    $shapeText='I hand the vendor 5 credits for the docking pass.'
    $shapePlayerEvent=Write-LocalAIRpgCampaignEvent -CampaignId $proposalShapeCampaign.Metadata.CampaignId -EventType 'PlayerTurnPrepared' -Data ([ordered]@{TurnId='proposal-shape-player';PlayerText=$shapeText;Actor='UserControlledDalen';ActorId='Dalen'}) -OperationId 'proposal-shape-player' -BasePath $tempRoot
    $shapeNarrationEvent=Write-LocalAIRpgCampaignEvent -CampaignId $proposalShapeCampaign.Metadata.CampaignId -EventType 'NarrationEvidenceRecorded' -Data ([ordered]@{Narration=$shapeText}) -OperationId 'proposal-shape-narration' -BasePath $tempRoot
    $proposalShapeCampaign=Get-LocalAIRpgCampaign -CampaignId $proposalShapeCampaign.Metadata.CampaignId -BasePath $tempRoot
    $proposalBase=[ordered]@{Operation='RecordCreditTransaction';Data=[ordered]@{Type='Debit';Amount=5;Payer='Dalen';Payee='vendor';Reason='docking pass'};EvidenceQuote=$shapeText}
    $proposalOne=Copy-CrossModeMap -InputObject $proposalBase
    $proposalOne['SourceEventIds']=@([string]$shapePlayerEvent.EventId)
    $proposalOneValidation=Test-LocalAIRpgStateProposal -Proposal $proposalOne -Events @($proposalShapeCampaign.Events) -Projection $proposalShapeCampaign.Projection
    Assert-CrossMode ([bool]$proposalOneValidation.Valid -and $proposalOneValidation.SourceEventIds.Count -eq 1) 'One-item proposal SourceEventIds validate.'
    $proposalMany=Copy-CrossModeMap -InputObject $proposalBase
    $proposalMany['SourceEventIds']=@([string]$shapePlayerEvent.EventId,[string]$shapeNarrationEvent.EventId)
    $proposalManyValidation=Test-LocalAIRpgStateProposal -Proposal $proposalMany -Events @($proposalShapeCampaign.Events) -Projection $proposalShapeCampaign.Projection
    Assert-CrossMode ([bool]$proposalManyValidation.Valid -and $proposalManyValidation.SourceEventIds.Count -eq 2) 'Multiple-item proposal SourceEventIds validate.'
    $proposalSnake=Copy-CrossModeMap -InputObject $proposalBase
    $proposalSnake['source_event_ids']=@([string]$shapePlayerEvent.EventId)
    $snakeValidation=Test-LocalAIRpgStateProposal -Proposal $proposalSnake -Events @($proposalShapeCampaign.Events) -Projection $proposalShapeCampaign.Projection
    Assert-CrossMode ([bool]$snakeValidation.Valid) 'The legacy snake-case source_event_ids alias remains supported.'

    # Empty event collections are valid validator inputs, but never authoritative evidence.
    $emptyAuthoritySource=Get-LocalAIRpgAuthoritativePlayerSource -Events @() -EvidenceQuote $shapeText
    Assert-CrossMode ($null -eq $emptyAuthoritySource) 'The authoritative-player-source helper accepts an empty collection and returns no source.'
    $emptyEventsValidation=Test-LocalAIRpgStateProposal -Proposal $proposalOne -Events @() -Projection $proposalShapeCampaign.Projection
    Assert-CrossMode (-not [bool]$emptyEventsValidation.Valid -and
        @($emptyEventsValidation.Errors|Where-Object{$_ -ceq ('Source event ID is missing or ambiguous: '+[string]$shapePlayerEvent.EventId)}).Count -eq 1 -and
        @($emptyEventsValidation.Errors|Where-Object{$_ -ceq 'A Dalen-controlled credit transaction must quote the exact authoritative PlayerTurnPrepared source; model narration cannot establish it.'}).Count -eq 1) 'An empty validator event collection returns structured source-missing and authoritative-player errors without a parameter-binding exception.'

    # Unknown source IDs and duplicate matches are normal invalid evidence, never binder failures or arbitrary selection.
    $unmatchedProposal=Copy-CrossModeMap -InputObject $proposalBase
    $unmatchedProposal['SourceEventIds']=@('ffffffffffffffffffffffffffffffff')
    $unmatchedValidation=Test-LocalAIRpgStateProposal -Proposal $unmatchedProposal -Events @($proposalShapeCampaign.Events) -Projection $proposalShapeCampaign.Projection
    Assert-CrossMode (-not [bool]$unmatchedValidation.Valid -and
        @($unmatchedValidation.Errors|Where-Object{$_ -ceq 'Source event ID is missing or ambiguous: ffffffffffffffffffffffffffffffff'}).Count -eq 1 -and
        @($unmatchedValidation.Errors|Where-Object{$_ -ceq 'A Dalen-controlled credit transaction must quote the exact authoritative PlayerTurnPrepared source; model narration cannot establish it.'}).Count -eq 1) 'An unknown source ID fails closed with structured missing-source and authoritative-player errors.'

    $duplicateSourceEvents=@($proposalShapeCampaign.Events)+@($proposalShapeCampaign.Events|Where-Object{[string]$_.EventId -ceq [string]$shapePlayerEvent.EventId})
    $duplicateSourceValidation=Test-LocalAIRpgStateProposal -Proposal $proposalOne -Events $duplicateSourceEvents -Projection $proposalShapeCampaign.Projection
    Assert-CrossMode (-not [bool]$duplicateSourceValidation.Valid -and
        @($duplicateSourceValidation.Errors|Where-Object{$_ -ceq ('Source event ID is missing or ambiguous: '+[string]$shapePlayerEvent.EventId)}).Count -eq 1) 'A duplicated source EventId is rejected as ambiguous rather than selecting one event.'

    $secondPlayerAuthorityEvent=[pscustomobject]@{
        EventId='eeeeeeeeeeee4eee8eeeeeeeeeeeeeee';EventType='PlayerTurnPrepared'
        Data=[pscustomobject]@{PlayerText=$shapeText;Actor='Player';ActorId='Player'}
    }
    $ambiguousAuthorityEvents=@($proposalShapeCampaign.Events)+@($secondPlayerAuthorityEvent)
    $ambiguousAuthorityProposal=Copy-CrossModeMap -InputObject $proposalBase
    $ambiguousAuthorityProposal['SourceEventIds']=@([string]$shapePlayerEvent.EventId,[string]$secondPlayerAuthorityEvent.EventId)
    $ambiguousAuthorityValidation=Test-LocalAIRpgStateProposal -Proposal $ambiguousAuthorityProposal -Events $ambiguousAuthorityEvents -Projection $proposalShapeCampaign.Projection
    Assert-CrossMode (-not [bool]$ambiguousAuthorityValidation.Valid -and
        @($ambiguousAuthorityValidation.Errors|Where-Object{$_ -ceq 'A Dalen-controlled credit transaction must quote the exact authoritative PlayerTurnPrepared source; model narration cannot establish it.'}).Count -eq 1) 'Multiple matching PlayerTurnPrepared sources remain ambiguous and cannot establish authoritative player evidence.'
    foreach($badKind in @('missing','null','scalar','zero')){
        $badProposal=Copy-CrossModeMap -InputObject $proposalBase
        if($badKind -ceq 'null'){$badProposal['SourceEventIds']=$null}elseif($badKind -ceq 'scalar'){$badProposal['SourceEventIds']='one'}elseif($badKind -ceq 'zero'){$badProposal['SourceEventIds']=@()}
        $badValidation=Test-LocalAIRpgStateProposal -Proposal $badProposal -Events @($proposalShapeCampaign.Events) -Projection $proposalShapeCampaign.Projection
        $expected=if($badKind -ceq 'missing'){'SourceEventIds field is missing.'}elseif($badKind -ceq 'null'){'SourceEventIds field is explicitly null.'}elseif($badKind -ceq 'scalar'){'SourceEventIds must be an array or IList; scalar values are not accepted.'}else{'At least one source event ID is required.'}
        Assert-CrossMode (-not [bool]$badValidation.Valid -and @($badValidation.Errors|Where-Object{$_ -ceq $expected}).Count -eq 1) ('Proposal SourceEventIds '+$badKind+' shape is rejected.')
        $badEmptyEventsValidation=Test-LocalAIRpgStateProposal -Proposal $badProposal -Events @() -Projection $proposalShapeCampaign.Projection
        Assert-CrossMode (-not [bool]$badEmptyEventsValidation.Valid -and @($badEmptyEventsValidation.Errors|Where-Object{$_ -ceq $expected}).Count -eq 1) ('Proposal SourceEventIds '+$badKind+' shape remains structured-invalid with an empty event collection.')
    }

    # Stable ProposalId retries keep the raw shape distinction without duplicating invalid events.
    $stableProposalId='aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'
    $stableMissing=Copy-CrossModeMap -InputObject $proposalBase
    $storedMissing=Store-LocalAIRpgStateProposal -CampaignId $proposalShapeCampaign.Metadata.CampaignId -Proposal $stableMissing -ProposalId $stableProposalId -BasePath $tempRoot
    $storedCount=(Get-LocalAIRpgCampaign -CampaignId $proposalShapeCampaign.Metadata.CampaignId -BasePath $tempRoot).Events.Count
    $retriedMissing=Store-LocalAIRpgStateProposal -CampaignId $proposalShapeCampaign.Metadata.CampaignId -Proposal $stableMissing -ProposalId $stableProposalId -BasePath $tempRoot
    $retriedCount=(Get-LocalAIRpgCampaign -CampaignId $proposalShapeCampaign.Metadata.CampaignId -BasePath $tempRoot).Events.Count
    Assert-CrossMode ($storedMissing.Status -ceq 'Invalid' -and $retriedMissing.ProposalId -ceq $stableProposalId -and $retriedCount -eq $storedCount) 'Same-shape invalid stable proposal retry returns the stored record without a duplicate event.'
    $stableNull=Copy-CrossModeMap -InputObject $proposalBase
    $stableNull['SourceEventIds']=$null
    Assert-CrossModeThrows { Store-LocalAIRpgStateProposal -CampaignId $proposalShapeCampaign.Metadata.CampaignId -Proposal $stableNull -ProposalId $stableProposalId -BasePath $tempRoot } 'Stable ProposalId rejects a missing-to-null SourceEventIds shape change.'
    $stableScalar=Copy-CrossModeMap -InputObject $proposalBase
    $stableScalar['SourceEventIds']='one'
    Assert-CrossModeThrows { Store-LocalAIRpgStateProposal -CampaignId $proposalShapeCampaign.Metadata.CampaignId -Proposal $stableScalar -ProposalId $stableProposalId -BasePath $tempRoot } 'Stable ProposalId rejects a missing-to-scalar SourceEventIds shape change.'

    # NPC knowledge collections: missing/empty/one/multiple and malformed null/scalar buckets.
    $npcProjection=New-LocalAIRpgProjection -CampaignId ([Guid]::NewGuid().ToString('N'))
    function Add-CrossModeNpcKnowledge {
        param($Projection,[string]$NpcName)
        $proposal=[pscustomobject]@{ProposalId=[Guid]::NewGuid().ToString('N');Operation='RecordNpcKnowledge';Data=[pscustomobject]@{NpcName=$NpcName;Statement='A source-backed statement';KnowledgeKind='HeardFrom'};SourceEventIds=@('source-one')}
        $event=[pscustomobject]@{AtUtc='2027-01-01T00:00:00Z';Data=[pscustomobject]@{Proposal=$proposal}}
        Add-LocalAIRpgProjectionCommittedChange -Projection $Projection -Event $event
    }
    function Invoke-CrossModeProjectionCommit {
        param($Projection,[string]$Operation)
        $data=switch($Operation){
            'RecordChronologyEvent' {[pscustomobject]@{Description='A chronology note';InWorldTimeText='';TimeStatus='Unknown';RelationToPrevious='Unknown'}}
            'SetCharacterPosition' {[pscustomobject]@{CharacterName='Mara';Position='near the cargo ramp';PresenceStatus='Present'}}
            'RecordCreditTransaction' {[pscustomobject]@{Type='Debit';Amount=5;Payer='Dalen';Payee='vendor';Reason='docking pass'}}
            'AddInventoryItem' {[pscustomobject]@{Name='inspection token';Quantity=1;Owner='Dalen'}}
            'SetRelationship' {[pscustomobject]@{NpcName='Mara';Statement='A known associate'}}
            'AddUnresolvedThread' {[pscustomobject]@{Description='Inspect the sealed cargo'}}
            'RecordFact' {[pscustomobject]@{FactText='The docking pass was paid'}}
            'SetCurrentLocation' {[pscustomobject]@{Location='the cargo ramp'}}
            default {throw ('Unsupported projection test operation: '+$Operation)}
        }
        $proposal=[pscustomobject]@{ProposalId=[Guid]::NewGuid().ToString('N');Operation=$Operation;Data=$data;SourceEventIds=@('source-one')}
        $event=[pscustomobject]@{AtUtc='2027-01-01T00:00:00Z';Data=[pscustomobject]@{Proposal=$proposal}}
        Add-LocalAIRpgProjectionCommittedChange -Projection $Projection -Event $event
    }
    function Set-CrossModeProjectionCollection {
        param($Projection,[string]$FieldName,$Value,[switch]$Remove)
        if($FieldName.StartsWith('Credits.')){
            $nestedName=$FieldName.Substring(8)
            if($Remove){$Projection.Credits.Remove($nestedName)}else{$Projection.Credits[$nestedName]=$Value}
        }else{
            if($Remove){$Projection.Remove($FieldName)}else{$Projection[$FieldName]=$Value}
        }
    }
    function New-CrossModeUnresolvedThreadRecord {
        param([string]$ThreadId,[string]$Description,[string]$Status='Open',[string[]]$SourceEventIds=@('source-one'),[string]$CreatedAtUtc='2027-01-01T00:00:00Z')
        return [ordered]@{
            ThreadId=$ThreadId
            Description=$Description
            Status=$Status
            SourceEventIds=@($SourceEventIds)
            CreatedAtUtc=$CreatedAtUtc
        }
    }
    function Write-CrossModeThreadCommit {
        param([string]$CampaignId,[string]$Operation,[string]$ProposalId,[string]$ThreadId,[string]$Description,[string]$SourceEventId,[string]$EvidenceQuote,[string]$OperationId,[string]$BasePath)
        $data=if($Operation -ceq 'AddUnresolvedThread'){[ordered]@{Description=$Description}}else{[ordered]@{ThreadId=$ThreadId}}
        $proposal=[ordered]@{
            ProposalId=$ProposalId
            Operation=$Operation
            Data=$data
            SourceEventIds=@($SourceEventId)
            EvidenceQuote=$EvidenceQuote
        }
        return Write-LocalAIRpgCampaignEvent -CampaignId $CampaignId -EventType 'StateProposalCommitted' -Data ([ordered]@{
            ProposalId=$ProposalId
            Proposal=$proposal
            ConfirmedAtUtc='2027-01-01T00:00:00Z'
            ConfirmedBy='User'
        }) -OperationId $OperationId -BasePath $BasePath
    }
    Add-CrossModeNpcKnowledge -Projection $npcProjection -NpcName 'MissingBucket'
    Assert-CrossMode ($npcProjection.NpcKnowledge['MissingBucket'].Count -eq 1) 'An absent NPC bucket starts at zero and accepts the first committed item.'
    $npcProjection.NpcKnowledge['EmptyBucket']=@()
    Add-CrossModeNpcKnowledge -Projection $npcProjection -NpcName 'EmptyBucket'
    Assert-CrossMode ($npcProjection.NpcKnowledge['EmptyBucket'].Count -eq 1) 'An explicit empty NPC array accepts its first committed item.'
    $npcProjection.NpcKnowledge['OneBucket']=@([pscustomobject]@{SourceEventIds=@();Statement='Existing one'})
    Add-CrossModeNpcKnowledge -Projection $npcProjection -NpcName 'OneBucket'
    Assert-CrossMode ($npcProjection.NpcKnowledge['OneBucket'].Count -eq 2) 'A one-item NPC bucket retains its existing entry when appending.'
    $npcProjection.NpcKnowledge['ManyBucket']=@([pscustomobject]@{SourceEventIds=@();Statement='Existing one'},[pscustomobject]@{SourceEventIds=@();Statement='Existing two'})
    Add-CrossModeNpcKnowledge -Projection $npcProjection -NpcName 'ManyBucket'
    Assert-CrossMode ($npcProjection.NpcKnowledge['ManyBucket'].Count -eq 3) 'A multiple-item NPC bucket retains all existing entries when appending.'
    $npcProjection.NpcKnowledge['NullBucket']=$null
    Assert-CrossModeThrows { Add-CrossModeNpcKnowledge -Projection $npcProjection -NpcName 'NullBucket' } 'An explicit null NPC collection is not treated as empty.'
    $npcProjection.NpcKnowledge['ScalarBucket']='one'
    Assert-CrossModeThrows { Add-CrossModeNpcKnowledge -Projection $npcProjection -NpcName 'ScalarBucket' } 'A scalar NPC value is not promoted to an array.'

    # Every committed-change append/read path preserves empty, one and multiple collections.
    $projectionCollectionCases=@(
        [pscustomobject]@{Field='Chronology';Operation='RecordChronologyEvent';Appends=$true},
        [pscustomobject]@{Field='CharacterPositions';Operation='SetCharacterPosition';Appends=$true},
        [pscustomobject]@{Field='Credits.Transactions';Operation='RecordCreditTransaction';Appends=$true},
        [pscustomobject]@{Field='Inventory';Operation='AddInventoryItem';Appends=$true},
        [pscustomobject]@{Field='Relationships';Operation='SetRelationship';Appends=$true},
        [pscustomobject]@{Field='UnresolvedThreads';Operation='AddUnresolvedThread';Appends=$true},
        [pscustomobject]@{Field='Facts';Operation='RecordFact';Appends=$true},
        [pscustomobject]@{Field='PendingProposals';Operation='SetCurrentLocation';Appends=$false}
    )
    foreach($collectionCase in $projectionCollectionCases){
        foreach($sizeCase in @(
            [pscustomobject]@{Label='zero';Items=@()},
            [pscustomobject]@{Label='one';Items=@([pscustomobject]@{ProposalId='existing-1';ThreadId='existing-1';Item='existing one'})},
            [pscustomobject]@{Label='multiple';Items=@([pscustomobject]@{ProposalId='existing-1';ThreadId='existing-1';Item='existing one'},[pscustomobject]@{ProposalId='existing-2';ThreadId='existing-2';Item='existing two'})}
        )){
            $projectionFixture=New-LocalAIRpgProjection -CampaignId ([Guid]::NewGuid().ToString('N'))
            $collectionItems=$sizeCase.Items
            if($collectionCase.Field -ceq 'UnresolvedThreads'){
                $collectionItems=New-Object System.Collections.ArrayList
                foreach($existingThread in $sizeCase.Items){
                    [void]$collectionItems.Add((New-CrossModeUnresolvedThreadRecord -ThreadId ([string]$existingThread.ThreadId) -Description ([string]$existingThread.Item)))
                }
            }
            Set-CrossModeProjectionCollection -Projection $projectionFixture -FieldName $collectionCase.Field -Value $collectionItems
            Invoke-CrossModeProjectionCommit -Projection $projectionFixture -Operation $collectionCase.Operation
            if($collectionCase.Field.StartsWith('Credits.')){$afterCollection=$projectionFixture.Credits[$collectionCase.Field.Substring(8)]}else{$afterCollection=$projectionFixture[$collectionCase.Field]}
            $expectedCount=$collectionItems.Count
            if($collectionCase.Appends){$expectedCount++}
            Assert-CrossMode ($afterCollection -is [System.Collections.IList] -and $afterCollection.Count -eq $expectedCount) ('Committed projection '+$collectionCase.Operation+' preserves '+$sizeCase.Label+' collection input.')
        }
        foreach($badKind in @('missing','null','scalar')){
            $projectionFixture=New-LocalAIRpgProjection -CampaignId ([Guid]::NewGuid().ToString('N'))
            if($badKind -ceq 'missing'){Set-CrossModeProjectionCollection -Projection $projectionFixture -FieldName $collectionCase.Field -Value $null -Remove}
            elseif($badKind -ceq 'null'){Set-CrossModeProjectionCollection -Projection $projectionFixture -FieldName $collectionCase.Field -Value $null}
            else{Set-CrossModeProjectionCollection -Projection $projectionFixture -FieldName $collectionCase.Field -Value 'one'}
            Assert-CrossModeThrows { Invoke-CrossModeProjectionCommit -Projection $projectionFixture -Operation $collectionCase.Operation } ('Committed projection '+$collectionCase.Operation+' rejects '+$badKind+' '+$collectionCase.Field+' collection shape.')
        }
    }
    $resolveSourceText='I inspect the sealed cargo manifest and report back.'
    $resolveSourceEvent=[pscustomobject]@{EventId='source-one';EventType='PlayerTurnPrepared';Data=[ordered]@{PlayerText=$resolveSourceText;Actor='UserControlledDalen'}}
    $resolveSourceEvents=@($resolveSourceEvent)
    $resolveSourceIds=@('source-one')
    $resolveAtUtc='2027-01-01T00:00:00Z'
    foreach($resolveCount in @(0,1,2)){
        $projectionFixture=New-LocalAIRpgProjection -CampaignId ([Guid]::NewGuid().ToString('N'))
        $threads=@()
        if($resolveCount -ge 1){$threads+=,(New-CrossModeUnresolvedThreadRecord -ThreadId 'thread-one' -Description 'Inspect the sealed cargo manifest' -SourceEventIds @('seed-source-one'))}
        if($resolveCount -ge 2){$threads+=,(New-CrossModeUnresolvedThreadRecord -ThreadId 'thread-two' -Description 'Check the service hatch' -SourceEventIds @('seed-source-two'))}
        $projectionFixture.UnresolvedThreads=$threads
        $resolveProposal=[ordered]@{
            ProposalId=('resolve-'+$resolveCount)
            Operation='ResolveUnresolvedThread'
            Data=[ordered]@{ThreadId='thread-one'}
            SourceEventIds=$resolveSourceIds
            EvidenceQuote=$resolveSourceText
        }
        $resolveEvent=[pscustomobject]@{AtUtc=$resolveAtUtc;Data=[ordered]@{Proposal=$resolveProposal}}
        if($resolveCount -eq 0){
            $beforeThreads=ConvertTo-LocalAIRpgCompactJson -Value $projectionFixture.UnresolvedThreads
            $validation=Test-LocalAIRpgStateProposal -Proposal $resolveProposal -Events $resolveSourceEvents -Projection $projectionFixture
            Assert-CrossMode (-not [bool]$validation.Valid) 'ResolveUnresolvedThread validation rejects an unknown target in an empty collection.'
            Assert-CrossModeThrows { Add-LocalAIRpgProjectionCommittedChange -Projection $projectionFixture -Event $resolveEvent } 'ResolveUnresolvedThread replay with zero entries rejects an unknown target.'
            Assert-CrossMode ((ConvertTo-LocalAIRpgCompactJson -Value $projectionFixture.UnresolvedThreads) -ceq $beforeThreads) 'A zero-match ResolveUnresolvedThread leaves the collection unchanged.'
        }else{
            $targetBefore=Copy-CrossModeMap -InputObject $projectionFixture.UnresolvedThreads[0]
            $unrelatedBefore=''
            if($resolveCount -eq 2){$unrelatedBefore=ConvertTo-LocalAIRpgCompactJson -Value $projectionFixture.UnresolvedThreads[1]}
            Add-LocalAIRpgProjectionCommittedChange -Projection $projectionFixture -Event $resolveEvent
            $resolved=$projectionFixture.UnresolvedThreads[0]
            $expectedResolved=Copy-CrossModeMap -InputObject $targetBefore
            $expectedResolved['Status']='Resolved'
            $expectedResolved['ResolvedAtUtc']=$resolveAtUtc
            $expectedResolved['ResolutionSourceEventIds']=$resolveSourceIds
            Assert-CrossMode ($projectionFixture.UnresolvedThreads -is [System.Collections.IList] -and
                $projectionFixture.UnresolvedThreads.Count -eq $resolveCount -and
                $resolved -is [System.Collections.Specialized.OrderedDictionary] -and
                [string]$resolved.Status -ceq 'Resolved' -and
                [string]$resolved.ResolvedAtUtc -ceq $resolveAtUtc -and
                (ConvertTo-LocalAIRpgCompactJson -Value @($resolved.ResolutionSourceEventIds)) -ceq (ConvertTo-LocalAIRpgCompactJson -Value $resolveSourceIds) -and
                (ConvertTo-LocalAIRpgCompactJson -Value $resolved) -ceq (ConvertTo-LocalAIRpgCompactJson -Value $expectedResolved)) ('ResolveUnresolvedThread preserves a '+$resolveCount+'-item collection, existing target fields, and exact resolution metadata on the ordered target.')
            if($resolveCount -eq 2){
                Assert-CrossMode ([string]$projectionFixture.UnresolvedThreads[1].ThreadId -ceq 'thread-two' -and
                    (ConvertTo-LocalAIRpgCompactJson -Value $projectionFixture.UnresolvedThreads[1]) -ceq $unrelatedBefore) 'Resolving one thread leaves the unrelated ordered record, its fields and its position unchanged.'
            }
        }
    }
    foreach($resolveCase in @(
        [pscustomobject]@{Name='one-open-one-resolved';Records=@(
            (New-CrossModeUnresolvedThreadRecord -ThreadId 'thread-duplicate' -Description 'Open duplicate' -Status 'Open'),
            (New-CrossModeUnresolvedThreadRecord -ThreadId 'thread-duplicate' -Description 'Already resolved duplicate' -Status 'Resolved')
        )},
        [pscustomobject]@{Name='duplicate-open';Records=@(
            (New-CrossModeUnresolvedThreadRecord -ThreadId 'thread-duplicate' -Description 'Open first'),
            (New-CrossModeUnresolvedThreadRecord -ThreadId 'thread-duplicate' -Description 'Open second')
        )},
        [pscustomobject]@{Name='single-resolved';Records=@(
            (New-CrossModeUnresolvedThreadRecord -ThreadId 'thread-duplicate' -Description 'Already resolved' -Status 'Resolved')
        )}
    )){
        $projectionFixture=New-LocalAIRpgProjection -CampaignId ([Guid]::NewGuid().ToString('N'))
        $projectionFixture.UnresolvedThreads=@($resolveCase.Records)
        $beforeThreads=ConvertTo-LocalAIRpgCompactJson -Value $projectionFixture.UnresolvedThreads
        $resolveProposal=[ordered]@{
            ProposalId=('reject-'+$resolveCase.Name)
            Operation='ResolveUnresolvedThread'
            Data=[ordered]@{ThreadId='thread-duplicate'}
            SourceEventIds=$resolveSourceIds
            EvidenceQuote=$resolveSourceText
        }
        $resolveEvent=[pscustomobject]@{AtUtc=$resolveAtUtc;Data=[ordered]@{Proposal=$resolveProposal}}
        $validation=Test-LocalAIRpgStateProposal -Proposal $resolveProposal -Events $resolveSourceEvents -Projection $projectionFixture
        Assert-CrossMode (-not [bool]$validation.Valid) ('ResolveUnresolvedThread proposal validation rejects '+$resolveCase.Name+' identity state.')
        Assert-CrossModeThrows { Add-LocalAIRpgProjectionCommittedChange -Projection $projectionFixture -Event $resolveEvent } ('ResolveUnresolvedThread replay rejects '+$resolveCase.Name+' identity state.')
        Assert-CrossMode ((ConvertTo-LocalAIRpgCompactJson -Value $projectionFixture.UnresolvedThreads) -ceq $beforeThreads) ('Rejected '+$resolveCase.Name+' identity leaves every thread record and field unchanged.')
    }
    foreach($resolveKind in @('missing','null','scalar')){
        $projectionFixture=New-LocalAIRpgProjection -CampaignId ([Guid]::NewGuid().ToString('N'))
        if($resolveKind -ceq 'missing'){$projectionFixture.Remove('UnresolvedThreads')}elseif($resolveKind -ceq 'null'){$projectionFixture.UnresolvedThreads=$null}else{$projectionFixture.UnresolvedThreads='one'}
        $resolveProposal=[pscustomobject]@{ProposalId='resolve-one';Operation='ResolveUnresolvedThread';Data=[pscustomobject]@{ThreadId='thread-one'};SourceEventIds=@('source-one')}
        $resolveEvent=[pscustomobject]@{AtUtc='2027-01-01T00:00:00Z';Data=[pscustomobject]@{Proposal=$resolveProposal}}
        Assert-CrossModeThrows { Add-LocalAIRpgProjectionCommittedChange -Projection $projectionFixture -Event $resolveEvent } ('ResolveUnresolvedThread rejects '+$resolveKind+' UnresolvedThreads collection shape.')
    }
    foreach($commitCase in @(
        [pscustomobject]@{Name='zero-target';AddFirst=$false;ResolveFirst=$false;AddDuplicate=$false},
        [pscustomobject]@{Name='single-resolved';AddFirst=$true;ResolveFirst=$true;AddDuplicate=$false},
        [pscustomobject]@{Name='duplicate-open';AddFirst=$true;ResolveFirst=$false;AddDuplicate=$true},
        [pscustomobject]@{Name='one-open-one-resolved';AddFirst=$true;ResolveFirst=$true;AddDuplicate=$true}
    )){
        $commitCampaign=New-LocalAIRpgCampaign -CampaignName ('Resolve commit boundary '+$commitCase.Name) -ConversationId ('resolve-commit-'+$commitCase.Name+'-'+[Guid]::NewGuid().ToString('N')) -BasePath $tempRoot
        $commitSourceText='I inspect the sealed cargo manifest and report back.'
        $commitSource=Write-LocalAIRpgCampaignEvent -CampaignId $commitCampaign.Metadata.CampaignId -EventType 'PlayerTurnPrepared' -Data ([ordered]@{
            TurnId=('resolve-commit-'+$commitCase.Name)
            PlayerText=$commitSourceText
            Actor='UserControlledDalen'
        }) -OperationId ('resolve-commit-source-'+$commitCase.Name) -BasePath $tempRoot
        $commitThreadId=[Guid]::NewGuid().ToString('N')
        if($commitCase.AddFirst){
            [void](Write-CrossModeThreadCommit -CampaignId $commitCampaign.Metadata.CampaignId -Operation 'AddUnresolvedThread' -ProposalId $commitThreadId -ThreadId $commitThreadId -Description 'inspect the sealed cargo manifest' -SourceEventId ([string]$commitSource.EventId) -EvidenceQuote 'I inspect the sealed cargo manifest' -OperationId ('resolve-commit-add-first-'+$commitCase.Name) -BasePath $tempRoot)
        }
        if($commitCase.ResolveFirst){
            [void](Write-CrossModeThreadCommit -CampaignId $commitCampaign.Metadata.CampaignId -Operation 'ResolveUnresolvedThread' -ProposalId ([Guid]::NewGuid().ToString('N')) -ThreadId $commitThreadId -Description '' -SourceEventId ([string]$commitSource.EventId) -EvidenceQuote $commitSourceText -OperationId ('resolve-commit-resolve-first-'+$commitCase.Name) -BasePath $tempRoot)
        }
        if($commitCase.AddDuplicate){
            [void](Write-CrossModeThreadCommit -CampaignId $commitCampaign.Metadata.CampaignId -Operation 'AddUnresolvedThread' -ProposalId $commitThreadId -ThreadId $commitThreadId -Description 'inspect the sealed cargo manifest again' -SourceEventId ([string]$commitSource.EventId) -EvidenceQuote 'I inspect the sealed cargo manifest' -OperationId ('resolve-commit-add-duplicate-'+$commitCase.Name) -BasePath $tempRoot)
        }
        $beforeRejectedCommit=Get-LocalAIRpgCampaign -CampaignId $commitCampaign.Metadata.CampaignId -BasePath $tempRoot
        $beforeRejectedThreads=ConvertTo-LocalAIRpgCompactJson -Value $beforeRejectedCommit.Projection.UnresolvedThreads
        $beforeRejectedEventCount=$beforeRejectedCommit.Events.Count
        $rejectedResolveId=[Guid]::NewGuid().ToString('N')
        $rejectedResolveProposal=[ordered]@{
            ProposalId=$rejectedResolveId
            Operation='ResolveUnresolvedThread'
            Data=[ordered]@{ThreadId=$commitThreadId}
            SourceEventIds=@([string]$commitSource.EventId)
            EvidenceQuote=$commitSourceText
        }
        $rejectedResolveData=[ordered]@{
            ProposalId=$rejectedResolveId
            Proposal=$rejectedResolveProposal
            ConfirmedAtUtc='2027-01-01T00:00:00Z'
            ConfirmedBy='User'
        }
        Assert-CrossModeThrows {
            Write-LocalAIRpgCampaignEvent -CampaignId $commitCampaign.Metadata.CampaignId -EventType 'StateProposalCommitted' -Data $rejectedResolveData -OperationId ('resolve-commit-rejected-'+$commitCase.Name) -BasePath $tempRoot
        } ('The locked commit preflight rejects '+$commitCase.Name+' target identity before appending the committed event.')
        $afterRejectedCommit=Get-LocalAIRpgCampaign -CampaignId $commitCampaign.Metadata.CampaignId -BasePath $tempRoot
        Assert-CrossMode ($afterRejectedCommit.Events.Count -eq $beforeRejectedEventCount -and
            @($afterRejectedCommit.Events|Where-Object{$_.EventType -eq 'StateProposalCommitted' -and [string]$_.Data.ProposalId -ceq $rejectedResolveId}).Count -eq 0 -and
            (ConvertTo-LocalAIRpgCompactJson -Value $afterRejectedCommit.Projection.UnresolvedThreads) -ceq $beforeRejectedThreads) ('Rejected '+$commitCase.Name+' commit leaves the event ledger and every thread record unchanged.')

        # Bypass the commit writer only to simulate a malformed historical ledger.
        # Event replay must independently reject the same target before mutation.
        $commitPaths=Get-LocalAIRpgCampaignPaths -CampaignId $commitCampaign.Metadata.CampaignId -BasePath $tempRoot
        $cacheBeforeReplay=[Convert]::ToBase64String([IO.File]::ReadAllBytes($commitPaths.ProjectionPath))
        [void](Write-LocalAIRpgAppendOnlyEvent -Path $commitPaths.EventsPath -EventType 'StateProposalCommitted' -Data $rejectedResolveData)
        $replayRejected=$false
        try{[void](Get-LocalAIRpgCampaign -CampaignId $commitCampaign.Metadata.CampaignId -BasePath $tempRoot)}catch{$replayRejected=$true}
        $cacheAfterReplay=[Convert]::ToBase64String([IO.File]::ReadAllBytes($commitPaths.ProjectionPath))
        Assert-CrossMode ($replayRejected -and $cacheAfterReplay -ceq $cacheBeforeReplay) ('Ledger replay independently rejects '+$commitCase.Name+' target identity and does not overwrite the last valid projection cache.')
    }
    foreach($pendingKind in @('missing','null','scalar')){
        $projectionFixture=New-LocalAIRpgProjection -CampaignId ([Guid]::NewGuid().ToString('N'))
        if($pendingKind -ceq 'missing'){$projectionFixture.Remove('PendingProposals')}elseif($pendingKind -ceq 'null'){$projectionFixture.PendingProposals=$null}else{$projectionFixture.PendingProposals='one'}
        $pendingProposal=[pscustomobject]@{ProposalId='pending-shape';Operation='SetCurrentLocation';Data=[pscustomobject]@{Location='cargo ramp'};SourceEventIds=@('source-one')}
        $pendingEvent=[pscustomobject]@{AtUtc='2027-01-01T00:00:00Z';Data=[pscustomobject]@{Proposal=$pendingProposal}}
        Assert-CrossModeThrows { Add-LocalAIRpgProjectionCommittedChange -Projection $projectionFixture -Event $pendingEvent } ('Committed projection rejects '+$pendingKind+' PendingProposals shape.')
    }

    # Canonical projection source readers validate top-level, nested and per-record reference collections.
    $emptyProjection=New-LocalAIRpgProjection -CampaignId ([Guid]::NewGuid().ToString('N'))
    Assert-CrossMode (@(Get-LocalAIRpgReferencedSourceEventIds -Projection $emptyProjection).Count -eq 0) 'An empty structurally complete projection yields zero source references.'
    $emptyProjection.Facts=@([pscustomobject]@{SourceEventIds=@()},[pscustomobject]@{SourceEventIds=@('fact-one','fact-two')})
    $factReferences=Get-LocalAIRpgReferencedSourceEventIds -Projection $emptyProjection
    Assert-CrossMode (@($factReferences|Where-Object{$_ -ceq 'fact-one'}).Count -eq 1 -and @($factReferences|Where-Object{$_ -ceq 'fact-two'}).Count -eq 1) 'Projection source reader retains multiple IDs and tolerates explicit empty record source lists.'
    $oneReferenceProjection=New-LocalAIRpgProjection -CampaignId ([Guid]::NewGuid().ToString('N'))
    $oneReferenceProjection.Facts=@([pscustomobject]@{SourceEventIds=@('fact-single')})
    $oneFactReferences=@(Get-LocalAIRpgReferencedSourceEventIds -Projection $oneReferenceProjection)
    Assert-CrossMode (@($oneFactReferences).Count -eq 1 -and $oneFactReferences[0] -ceq 'fact-single') 'Projection source reader preserves a one-item record SourceEventIds list.'
    $balanceReferenceProjection=New-LocalAIRpgProjection -CampaignId ([Guid]::NewGuid().ToString('N'))
    $balanceReferenceProjection.Credits.BalanceSourceEventIds=@()
    Assert-CrossMode (@(Get-LocalAIRpgReferencedSourceEventIds -Projection $balanceReferenceProjection).Count -eq 0) 'An empty Credits.BalanceSourceEventIds list contributes zero references.'
    $balanceReferenceProjection.Credits.BalanceSourceEventIds=@('balance-one')
    $oneBalanceReferences=@(Get-LocalAIRpgReferencedSourceEventIds -Projection $balanceReferenceProjection)
    Assert-CrossMode (@($oneBalanceReferences).Count -eq 1 -and $oneBalanceReferences[0] -ceq 'balance-one') 'One Credits.BalanceSourceEventIds item is retained.'
    $balanceReferenceProjection.Credits.BalanceSourceEventIds=@('balance-one','balance-two')
    $manyBalanceReferences=Get-LocalAIRpgReferencedSourceEventIds -Projection $balanceReferenceProjection
    Assert-CrossMode (@($manyBalanceReferences).Count -eq 2 -and @($manyBalanceReferences|Where-Object{$_ -ceq 'balance-two'}).Count -eq 1) 'Multiple Credits.BalanceSourceEventIds items are retained.'
    $locationReferenceProjection=New-LocalAIRpgProjection -CampaignId ([Guid]::NewGuid().ToString('N'))
    $locationReferenceProjection.CurrentLocation.SourceEventIds=@('location-one')
    $locationReferenceProjection.CurrentInWorldTime.SourceEventIds=@('time-one','time-two')
    $locationTimeReferences=Get-LocalAIRpgReferencedSourceEventIds -Projection $locationReferenceProjection
    Assert-CrossMode (@($locationTimeReferences).Count -eq 3 -and @($locationTimeReferences|Where-Object{$_ -ceq 'location-one'}).Count -eq 1 -and @($locationTimeReferences|Where-Object{$_ -ceq 'time-two'}).Count -eq 1) 'CurrentLocation and CurrentInWorldTime zero/one/multiple source lists are traversed without collapse.'
    foreach($badKind in @('missing','null','scalar')){
        $record=if($badKind -ceq 'missing'){[pscustomobject]@{}}elseif($badKind -ceq 'null'){[pscustomobject]@{SourceEventIds=$null}}else{[pscustomobject]@{SourceEventIds='one'}}
        $target=New-Object System.Collections.ArrayList
        Assert-CrossModeThrows { Add-LocalAIRpgReferencedIds -Target $target -Seen @{} -Records @($record) } ('Record SourceEventIds '+$badKind+' shape is rejected.')
    }
    foreach($fieldName in @('Facts','Chronology','CharacterPositions','Inventory','Relationships','UnresolvedThreads','RecentTurns','PendingProposals','Credits.Transactions','Credits.BalanceSourceEventIds','NpcKnowledge')){
        foreach($badKind in @('missing','null','scalar')){
            $badProjection=New-LocalAIRpgProjection -CampaignId ([Guid]::NewGuid().ToString('N'))
            if($fieldName -ceq 'Credits.Transactions'){
                if($badKind -ceq 'missing'){$badProjection.Credits.Remove('Transactions')}elseif($badKind -ceq 'null'){$badProjection.Credits.Transactions=$null}else{$badProjection.Credits.Transactions='one'}
            }elseif($fieldName -ceq 'Credits.BalanceSourceEventIds'){
                if($badKind -ceq 'missing'){$badProjection.Credits.Remove('BalanceSourceEventIds')}elseif($badKind -ceq 'null'){$badProjection.Credits.BalanceSourceEventIds=$null}else{$badProjection.Credits.BalanceSourceEventIds='one'}
            }else{
                if($badKind -ceq 'missing'){$badProjection.Remove($fieldName)}elseif($badKind -ceq 'null'){$badProjection[$fieldName]=$null}else{$badProjection[$fieldName]='one'}
            }
            Assert-CrossModeThrows { Get-LocalAIRpgReferencedSourceEventIds -Projection $badProjection } ('Projection '+$fieldName+' '+$badKind+' shape is rejected.')
        }
    }
    foreach($recordField in @('CurrentLocation','CurrentInWorldTime')){
        foreach($badKind in @('missing','null','scalar')){
            $badProjection=New-LocalAIRpgProjection -CampaignId ([Guid]::NewGuid().ToString('N'))
            if($badKind -ceq 'missing'){$badProjection[$recordField].Remove('SourceEventIds')}elseif($badKind -ceq 'null'){$badProjection[$recordField]['SourceEventIds']=$null}else{$badProjection[$recordField]['SourceEventIds']='one'}
            Assert-CrossModeThrows { Get-LocalAIRpgReferencedSourceEventIds -Projection $badProjection } ('Projection '+$recordField+' SourceEventIds '+$badKind+' shape is rejected.')
        }
    }
    foreach($replayShapeField in @('SourceEventIds','ValidationErrors')){
        foreach($badKind in @('missing','null','scalar')){
            $replayCampaign=New-LocalAIRpgCampaign -CampaignName 'Malformed proposal replay fixture' -ConversationId ('replay-shape-'+[Guid]::NewGuid().ToString('N')) -BasePath $tempRoot
            $storedProposal=[ordered]@{ProposalId='replay-shape';Operation='RecordFact';Data=[ordered]@{FactText='A replay fixture fact'};SourceEventIds=@();EvidenceQuote='';ValidationErrors=@();Status='Invalid'}
            if($badKind -ceq 'missing'){$storedProposal.Remove($replayShapeField)}
            elseif($badKind -ceq 'null'){$storedProposal[$replayShapeField]=$null}
            else{$storedProposal[$replayShapeField]='one'}
            Assert-CrossModeThrows { Write-LocalAIRpgCampaignEvent -CampaignId $replayCampaign.Metadata.CampaignId -EventType 'StateProposalStored' -Data ([ordered]@{Proposal=$storedProposal}) -OperationId ('replay-shape-'+$replayShapeField+'-'+$badKind) -BasePath $tempRoot | Out-Null } ('Projection rebuild rejects '+$badKind+' persisted proposal '+$replayShapeField+' collection shape.')
            $replayPaths=Get-LocalAIRpgCampaignPaths -CampaignId $replayCampaign.Metadata.CampaignId -BasePath $tempRoot
            $rawReplayEvents=@(Read-LocalAIRpgEventLog -Path $replayPaths.EventsPath)
            Assert-CrossMode ($rawReplayEvents[-1].EventType -ceq 'StateProposalStored') ('Malformed '+$replayShapeField+' fixture was persisted before projection rejection.')
            Assert-CrossModeThrows { Get-LocalAIRpgCampaign -CampaignId $replayCampaign.Metadata.CampaignId -BasePath $tempRoot } ('Subsequent ledger read continues to reject '+$badKind+' persisted proposal '+$replayShapeField+' collection shape.')
        }
    }
    foreach($replayCount in @(0,1,2)){
        $replayCampaign=New-LocalAIRpgCampaign -CampaignName 'Pending proposal replay fixture' -ConversationId ('replay-count-'+$replayCount+'-'+[Guid]::NewGuid().ToString('N')) -BasePath $tempRoot
        for($i=0;$i -lt $replayCount;$i++){
            $validationErrors=@()
            if($i -eq 0){$validationErrors=@('Synthetic pending validation fixture')}
            if($i -eq 1){$validationErrors=@('Synthetic validation fixture one','Synthetic validation fixture two')}
            $storedProposal=[ordered]@{ProposalId=('replay-'+$i);Operation='RecordFact';Data=[ordered]@{FactText=('Replay fact '+$i)};SourceEventIds=@();EvidenceQuote='';ValidationErrors=$validationErrors;Status='Invalid'}
            Write-LocalAIRpgCampaignEvent -CampaignId $replayCampaign.Metadata.CampaignId -EventType 'StateProposalStored' -Data ([ordered]@{Proposal=$storedProposal}) -OperationId ('replay-count-'+$replayCount+'-'+$i) -BasePath $tempRoot | Out-Null
        }
        $replayed=Get-LocalAIRpgCampaign -CampaignId $replayCampaign.Metadata.CampaignId -BasePath $tempRoot
        Assert-CrossMode (@($replayed.Projection.PendingProposals).Count -eq $replayCount) ('Ledger rebuild preserves '+$replayCount+' PendingProposals.')
        foreach($replayedProposal in $replayed.Projection.PendingProposals){Assert-CrossMode ($replayedProposal.ValidationErrors -is [System.Collections.IList]) 'Ledger rebuild preserves ValidationErrors as an array property.'}
        if($replayCount -eq 2){Assert-CrossMode ($replayed.Projection.PendingProposals[1].ValidationErrors.Count -eq 2) 'Ledger rebuild preserves a multiple-item ValidationErrors array.'}
    }

    # Execution provenance Roles is optional but, when present, must retain an actual list.
    $rolesCampaign=New-LocalAIRpgCampaign -CampaignName 'Execution Roles shape fixture' -ConversationId ('roles-shape-'+[Guid]::NewGuid().ToString('N')) -BasePath $tempRoot
    Write-LocalAIRpgExecutionProvenance -CampaignId $rolesCampaign.Metadata.CampaignId -Provenance ([ordered]@{Mode='Synthetic';Role='Optional'}) -OperationId 'roles-omitted' -BasePath $tempRoot | Out-Null
    $rolesAfterOmitted=(Get-LocalAIRpgExecutionProvenance -CampaignId $rolesCampaign.Metadata.CampaignId -BasePath $tempRoot).LastTurn
    Assert-CrossMode ($rolesAfterOmitted.Roles -is [System.Collections.IList] -and $rolesAfterOmitted.Roles.Count -eq 0) 'Omitted optional Roles becomes an explicit empty array.'
    foreach($roleCase in @(
        [pscustomobject]@{Label='zero';Roles=@()},
        [pscustomobject]@{Label='one';Roles=@('RPG Narrator')},
        [pscustomobject]@{Label='multiple';Roles=@('Continuity','Narration')}
    )){
        Write-LocalAIRpgExecutionProvenance -CampaignId $rolesCampaign.Metadata.CampaignId -Provenance ([ordered]@{Mode='Synthetic';Role='Roles fixture';Roles=$roleCase.Roles}) -OperationId ('roles-'+$roleCase.Label) -BasePath $tempRoot | Out-Null
        $lastRoles=(Get-LocalAIRpgExecutionProvenance -CampaignId $rolesCampaign.Metadata.CampaignId -BasePath $tempRoot).LastTurn.Roles
        Assert-CrossMode ($lastRoles -is [System.Collections.IList] -and $lastRoles.Count -eq $roleCase.Roles.Count) ('Roles preserves '+$roleCase.Label+' list.')
    }
    $rolesEventCount=(Get-LocalAIRpgExecutionProvenance -CampaignId $rolesCampaign.Metadata.CampaignId -BasePath $tempRoot).Events.Count
    Assert-CrossModeThrows { Write-LocalAIRpgExecutionProvenance -CampaignId $rolesCampaign.Metadata.CampaignId -Provenance ([ordered]@{Mode='Synthetic';Roles=$null}) -OperationId 'roles-null' -BasePath $tempRoot } 'Explicit null Roles rejects.'
    Assert-CrossModeThrows { Write-LocalAIRpgExecutionProvenance -CampaignId $rolesCampaign.Metadata.CampaignId -Provenance ([ordered]@{Mode='Synthetic';Roles='Narration'}) -OperationId 'roles-scalar' -BasePath $tempRoot } 'Scalar Roles rejects.'
    Assert-CrossMode ((Get-LocalAIRpgExecutionProvenance -CampaignId $rolesCampaign.Metadata.CampaignId -BasePath $tempRoot).Events.Count -eq $rolesEventCount) 'Rejected Roles shapes append no provenance event.'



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
    $legacy=Invoke-LocalAIRpgLegacyCampaignTurn -TurnRequest $legacyTurnRequest -PipelineDefinitionPath $pipelinePath -BasePath $tempRoot -StageInvoker $stageInvoker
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
    Assert-CrossMode ($legacy.RecoveryStatus -ceq 'Completed' -and @($legacy.Completed.Proposals).Count -eq 1) 'Legacy public campaign-turn adapter completes the validated turn and persists one pending proposal through the shared lifecycle.'

    $invalidLegacyCampaign=New-LocalAIRpgCampaign -CampaignName 'Invalid legacy proposal remains uncommitted' -ConversationId ('invalid-legacy-'+[Guid]::NewGuid().ToString('N')) -BasePath $tempRoot -ExecutionProvenance ([ordered]@{Mode='Legacy';RuntimeId='KoboldCpp';Role='TwoRoleLegacy';Roles=@('Continuity / state proposal','Narration / final structured result')})
    $invalidLegacyTurnId=[Guid]::NewGuid().ToString('N')
    $invalidLegacyText='I hand the vendor 5 credits for the docking pass.'
    $invalidLegacyEvent=Write-LocalAIRpgCampaignEvent -CampaignId $invalidLegacyCampaign.Metadata.CampaignId -EventType 'PlayerTurnPrepared' -Data ([ordered]@{TurnId=$invalidLegacyTurnId;PlayerText=$invalidLegacyText;Actor='UserControlledDalen';ActorId='Dalen'}) -OperationId ('invalid-legacy-player-'+$invalidLegacyTurnId) -BasePath $tempRoot
    $invalidLegacyCampaign=Get-LocalAIRpgCampaign -CampaignId $invalidLegacyCampaign.Metadata.CampaignId -BasePath $tempRoot
    $invalidLegacyPacket=[pscustomobject]@{PacketSha256=(Get-LocalAIRpgSha256Text -Text ('invalid-legacy-'+$invalidLegacyTurnId));IncludedSourceEventIds=@($invalidLegacyCampaign.Events|ForEach-Object{[string]$_.EventId})}
    $invalidLegacyRequest=New-LocalAIRpgTurnRequest -Campaign $invalidLegacyCampaign -CurrentTurnEvent $invalidLegacyEvent -ContextPacket $invalidLegacyPacket -ActorId 'Dalen'
    $invalidLegacyProposal=New-CrossModeProposal -EventId $invalidLegacyEvent.EventId -Quote $invalidLegacyText
    $invalidLegacyProposal.Data.Payer='Mara'
    $invalidLegacyInvoker={
        param($Stage,$TurnRequest,$PreviousOutput)
        if([string]$Stage.Id -ceq 'continuity_state_proposal'){return 'synthetic continuity output'}
        return ConvertTo-Json -InputObject ([ordered]@{schema_version=1;turn_id=[string]$TurnRequest.TurnId;narration='The vendor waits for the next instruction.';state_proposals=@($invalidLegacyProposal)}) -Depth 16 -Compress
    }
    Assert-CrossModeThrows { Invoke-LocalAIRpgLegacyCampaignTurn -TurnRequest $invalidLegacyRequest -PipelineDefinitionPath $pipelinePath -BasePath $tempRoot -StageInvoker $invalidLegacyInvoker } 'The legacy public adapter rejects invalid source/payer evidence before canonical completion.'
    $invalidLegacyAfter=Get-LocalAIRpgCampaign -CampaignId $invalidLegacyCampaign.Metadata.CampaignId -BasePath $tempRoot
    Assert-CrossMode (@($invalidLegacyAfter.Events|Where-Object{$_.EventType -eq 'CampaignTurnCompleted'}).Count -eq 0 -and @($invalidLegacyAfter.Events|Where-Object{$_.EventType -eq 'StateProposalStored'}).Count -eq 0 -and @($invalidLegacyAfter.ExecutionProvenance.Events|Where-Object{$_.EventType -eq 'TurnCompletionIntentRecorded'}).Count -eq 0) 'Invalid legacy TurnResult leaves the campaign domain ledger and execution completion journal unchanged.'

    $invalidLegacyCollectionStageCalls=New-Object System.Collections.ArrayList
    $invalidLegacyCollectionInvoker={
        param($Stage,$TurnRequest,$PreviousOutput)
        [void]$script:invalidLegacyCollectionStageCalls.Add([string]$Stage.Id)
        return '{}'
    }
    $legacyBeforeCollectionChecks=Get-LocalAIRpgCampaign -CampaignId $invalidLegacyCampaign.Metadata.CampaignId -BasePath $tempRoot
    foreach($badKind in @('missing','null','scalar')){
        if($badKind -ceq 'missing'){$badCollectionRequest=Copy-CrossModeObject -InputObject $invalidLegacyRequest -OmitField 'RecentAcceptedTurns'}
        else{$badCollectionRequest=Copy-CrossModeObject -InputObject $invalidLegacyRequest;if($badKind -ceq 'null'){$badCollectionRequest.RecentAcceptedTurns=$null}else{$badCollectionRequest.RecentAcceptedTurns='one'}}
        Assert-CrossModeThrows { Invoke-LocalAIRpgLegacyCampaignTurn -TurnRequest $badCollectionRequest -PipelineDefinitionPath $pipelinePath -BasePath $tempRoot -StageInvoker $invalidLegacyCollectionInvoker } ('Legacy public adapter rejects '+$badKind+' RecentAcceptedTurns before role execution.')
        Assert-CrossMode (@($script:invalidLegacyCollectionStageCalls).Count -eq 0) ('Legacy adapter does not invoke a stage for '+$badKind+' RecentAcceptedTurns.')
        $legacyAfterCollectionCheck=Get-LocalAIRpgCampaign -CampaignId $invalidLegacyCampaign.Metadata.CampaignId -BasePath $tempRoot
        Assert-CrossMode ($legacyAfterCollectionCheck.Events.Count -eq $legacyBeforeCollectionChecks.Events.Count -and $legacyAfterCollectionCheck.ExecutionProvenance.Events.Count -eq $legacyBeforeCollectionChecks.ExecutionProvenance.Events.Count) ('Legacy '+$badKind+' RecentAcceptedTurns rejection has no campaign or provenance side effects.')
    }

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
    $legacyCompleted=$legacy.Completed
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


    # Session Journal cardinality one: both independently completed campaigns
    # have only their main-turn proposal explicitly committed at this checkpoint.
    $oneCommitEventTypes=@('CampaignCreated','ContinuityFactRecorded','PlayerTurnPrepared','CampaignTurnCompleted','StateProposalStored','StateProposalCommitted')
    Assert-CrossModeSessionJournal -CampaignId $qwenCampaign.Metadata.CampaignId -ExpectedEventCount 6 -ExpectedEventTypes $oneCommitEventTypes -ExpectedCommitProposalIds @($qwenProposalId) -BasePath $tempRoot -Label 'Qwen one-commit fixture'
    Assert-CrossModeSessionJournal -CampaignId $legacyCampaign.Metadata.CampaignId -ExpectedEventCount 6 -ExpectedEventTypes $oneCommitEventTypes -ExpectedCommitProposalIds @($legacyProposalId) -BasePath $tempRoot -Label 'Legacy one-commit fixture'

    # Persist the complete unresolved-thread lifecycle through the shared event ledger
    # for both Qwen and Legacy, then prove a missing projection cache is rebuildable.
    $qwenThreadProposalIds=@()
    $legacyThreadProposalIds=@()
    foreach($modeCase in @(
        [pscustomobject]@{Mode='Qwen';CampaignId=[string]$qwenCampaign.Metadata.CampaignId},
        [pscustomobject]@{Mode='Legacy';CampaignId=[string]$legacyCampaign.Metadata.CampaignId}
    )){
        $threadSourceText='I inspect the sealed cargo manifest and leave the damaged service hatch for later.'
        $threadSource=Write-LocalAIRpgCampaignEvent -CampaignId $modeCase.CampaignId -EventType 'PlayerTurnPrepared' -Data ([ordered]@{
            TurnId=('thread-lifecycle-'+$modeCase.Mode)
            PlayerText=$threadSourceText
            Actor='UserControlledDalen'
            ActorId='Dalen'
        }) -OperationId ('thread-lifecycle-source-'+$modeCase.Mode) -BasePath $tempRoot
        $primaryThreadProposalId=[Guid]::NewGuid().ToString('N')
        $primaryAdd=Store-LocalAIRpgStateProposal -CampaignId $modeCase.CampaignId -Proposal ([ordered]@{
            Operation='AddUnresolvedThread'
            Data=[ordered]@{Description='inspect the sealed cargo manifest'}
            SourceEventIds=@([string]$threadSource.EventId)
            EvidenceQuote='I inspect the sealed cargo manifest'
        }) -ProposalId $primaryThreadProposalId -BasePath $tempRoot
        $primaryAddBeforeConfirm=Get-LocalAIRpgCampaign -CampaignId $modeCase.CampaignId -BasePath $tempRoot
        Assert-CrossMode ($primaryAdd.Status -ceq 'PendingConfirmation' -and
            @($primaryAddBeforeConfirm.Events|Where-Object{$_.EventType -eq 'StateProposalStored' -and [string]$_.Data.Proposal.ProposalId -ceq $primaryThreadProposalId}).Count -eq 1) ($modeCase.Mode+' AddUnresolvedThread is durably stored once before confirmation.')
        $primaryAddConfirmed=Confirm-LocalAIRpgStateProposal -CampaignId $modeCase.CampaignId -ProposalId $primaryThreadProposalId -Confirmation 'CONFIRM' -BasePath $tempRoot
        $primaryOpen=@($primaryAddConfirmed.Projection.UnresolvedThreads|Where-Object{[string]$_.ThreadId -ceq $primaryThreadProposalId})
        Assert-CrossMode ($primaryOpen.Count -eq 1 -and $primaryOpen[0] -is [System.Collections.Specialized.OrderedDictionary] -and
            [string]$primaryOpen[0].Status -ceq 'Open' -and
            (ConvertTo-LocalAIRpgCompactJson -Value @($primaryOpen[0].SourceEventIds)) -ceq (ConvertTo-LocalAIRpgCompactJson -Value @([string]$threadSource.EventId)) -and
            @($primaryAddConfirmed.Events|Where-Object{$_.EventType -eq 'StateProposalCommitted' -and [string]$_.Data.ProposalId -ceq $primaryThreadProposalId}).Count -eq 1) ($modeCase.Mode+' AddUnresolvedThread confirmation creates one canonical ordered open record with exact source attribution.')

        $unrelatedThreadProposalId=[Guid]::NewGuid().ToString('N')
        $unrelatedAdd=Store-LocalAIRpgStateProposal -CampaignId $modeCase.CampaignId -Proposal ([ordered]@{
            Operation='AddUnresolvedThread'
            Data=[ordered]@{Description='the damaged service hatch'}
            SourceEventIds=@([string]$threadSource.EventId)
            EvidenceQuote='the damaged service hatch'
        }) -ProposalId $unrelatedThreadProposalId -BasePath $tempRoot
        $unrelatedAddConfirmed=Confirm-LocalAIRpgStateProposal -CampaignId $modeCase.CampaignId -ProposalId $unrelatedThreadProposalId -Confirmation 'CONFIRM' -BasePath $tempRoot
        $unrelatedBefore=ConvertTo-LocalAIRpgCompactJson -Value $unrelatedAddConfirmed.Projection.UnresolvedThreads[1]
        $orderedThreadIdsBefore=@($unrelatedAddConfirmed.Projection.UnresolvedThreads|ForEach-Object{[string]$_.ThreadId})

        $resolveProposalId=[Guid]::NewGuid().ToString('N')
        $threadProposalIds=@($primaryThreadProposalId,$unrelatedThreadProposalId,$resolveProposalId)
        if($modeCase.Mode -ceq 'Qwen'){$qwenThreadProposalIds=$threadProposalIds}else{$legacyThreadProposalIds=$threadProposalIds}
        $resolveStored=Store-LocalAIRpgStateProposal -CampaignId $modeCase.CampaignId -Proposal ([ordered]@{
            Operation='ResolveUnresolvedThread'
            Data=[ordered]@{ThreadId=$primaryThreadProposalId}
            SourceEventIds=@([string]$threadSource.EventId)
            EvidenceQuote='I inspect the sealed cargo manifest'
        }) -ProposalId $resolveProposalId -BasePath $tempRoot
        Assert-CrossMode ($resolveStored.Status -ceq 'PendingConfirmation') ($modeCase.Mode+' ResolveUnresolvedThread is stored as a pending proposal after the exact open target is found.')
        [void](Confirm-LocalAIRpgStateProposal -CampaignId $modeCase.CampaignId -ProposalId $resolveProposalId -Confirmation 'CONFIRM' -BasePath $tempRoot)
        $resolvedCampaign=Get-LocalAIRpgCampaign -CampaignId $modeCase.CampaignId -BasePath $tempRoot
        $resolveCommit=@($resolvedCampaign.Events|Where-Object{$_.EventType -eq 'StateProposalCommitted' -and [string]$_.Data.ProposalId -ceq $resolveProposalId})
        $resolvedTarget=@($resolvedCampaign.Projection.UnresolvedThreads|Where-Object{[string]$_.ThreadId -ceq $primaryThreadProposalId})
        $unrelatedAfter=@($resolvedCampaign.Projection.UnresolvedThreads|Where-Object{[string]$_.ThreadId -ceq $unrelatedThreadProposalId})
        Assert-CrossMode ($resolveCommit.Count -eq 1 -and $resolvedTarget.Count -eq 1 -and
            [string]$resolvedTarget[0].Status -ceq 'Resolved' -and
            [string]$resolvedTarget[0].ResolvedAtUtc -ceq [string]$resolveCommit[0].AtUtc -and
            (ConvertTo-LocalAIRpgCompactJson -Value @($resolvedTarget[0].ResolutionSourceEventIds)) -ceq (ConvertTo-LocalAIRpgCompactJson -Value @([string]$threadSource.EventId))) ($modeCase.Mode+' resolve commit records one exact timestamp and exact ResolutionSourceEventIds.')
        Assert-CrossMode ($resolvedCampaign.Projection.UnresolvedThreads.Count -eq 2 -and
            (ConvertTo-LocalAIRpgCompactJson -Value $unrelatedAfter[0]) -ceq $unrelatedBefore -and
            (ConvertTo-LocalAIRpgCompactJson -Value @($resolvedCampaign.Projection.UnresolvedThreads|ForEach-Object{[string]$_.ThreadId})) -ceq (ConvertTo-LocalAIRpgCompactJson -Value $orderedThreadIdsBefore)) ($modeCase.Mode+' resolve changes only the target and preserves unrelated record content and ordering.')
        Assert-CrossMode (@($resolvedCampaign.Events|Where-Object{$_.EventType -eq 'StateProposalStored' -and [string]$_.Data.Proposal.ProposalId -ceq $resolveProposalId}).Count -eq 1) ($modeCase.Mode+' resolve proposal identity has exactly one durable stored event.')
        foreach($proposalIdentity in @($primaryThreadProposalId,$unrelatedThreadProposalId,$resolveProposalId)){
            Assert-CrossMode (@($resolvedCampaign.Events|Where-Object{$_.EventType -eq 'StateProposalStored' -and [string]$_.Data.Proposal.ProposalId -ceq $proposalIdentity}).Count -eq 1 -and
                @($resolvedCampaign.Events|Where-Object{$_.EventType -eq 'StateProposalCommitted' -and [string]$_.Data.ProposalId -ceq $proposalIdentity}).Count -eq 1) ($modeCase.Mode+' proposal '+$proposalIdentity+' has exactly one durable stored event and one committed event.')
        }
        $threadPaths=Get-LocalAIRpgCampaignPaths -CampaignId $modeCase.CampaignId -BasePath $tempRoot
        [void](Save-LocalAIRpgCampaignProjection -CampaignId $modeCase.CampaignId -BasePath $tempRoot)
        Assert-CrossMode ((Get-LocalAIRpgCampaign -CampaignId $modeCase.CampaignId -BasePath $tempRoot).ProjectionFreshness -ceq 'Fresh') ($modeCase.Mode+' resolved projection cache is fresh before reconstruction test.')
        Remove-Item -LiteralPath $threadPaths.ProjectionPath -Force
        $rebuiltMissingCache=Get-LocalAIRpgCampaign -CampaignId $modeCase.CampaignId -BasePath $tempRoot
        $rebuiltTarget=@($rebuiltMissingCache.Projection.UnresolvedThreads|Where-Object{[string]$_.ThreadId -ceq $primaryThreadProposalId})
        Assert-CrossMode ($rebuiltMissingCache.ProjectionFreshness -ceq 'Missing' -and $rebuiltTarget.Count -eq 1 -and
            [string]$rebuiltTarget[0].Status -ceq 'Resolved' -and
            [string]$rebuiltTarget[0].ResolvedAtUtc -ceq [string]$resolveCommit[0].AtUtc -and
            (ConvertTo-LocalAIRpgCompactJson -Value @($rebuiltTarget[0].ResolutionSourceEventIds)) -ceq (ConvertTo-LocalAIRpgCompactJson -Value @([string]$threadSource.EventId))) ($modeCase.Mode+' missing-cache reconstruction replays the resolved state and exact source attribution from the ledger.')
        [void](Save-LocalAIRpgCampaignProjection -CampaignId $modeCase.CampaignId -BasePath $tempRoot)
        $rebuiltFresh=Get-LocalAIRpgCampaign -CampaignId $modeCase.CampaignId -BasePath $tempRoot
        Assert-CrossMode ($rebuiltFresh.ProjectionFreshness -ceq 'Fresh' -and
            [string]$rebuiltFresh.Projection.UnresolvedThreads[0].Status -ceq 'Resolved') ($modeCase.Mode+' rebuilt projection cache is fresh and retains the committed resolution.')
    }

    $desk=Get-LocalAIRpgCampaignDesk -CampaignId $qwenCampaign.Metadata.CampaignId -BasePath $tempRoot
    Assert-CrossMode ([string]$desk.Credits.BalanceStatus -ceq 'Unknown') 'Read-only Campaign Desk preserves Unknown balance.'
    Assert-CrossMode (@($desk.SourceEventIds|Where-Object{[string]$_ -ceq [string]$qwenPlayerEvent.EventId}).Count -eq 1) 'Campaign Desk exposes source-event references.'

    # Session Journal cardinality multiple: each mode has its own independently
    # generated main-turn ID and three thread-lifecycle IDs. The full fixture is
    # exactly 13 ordered campaign events, with four committed proposal identities.
    $qwenExpectedCommitProposalIds=@($qwenProposalId)+@($qwenThreadProposalIds)
    $legacyExpectedCommitProposalIds=@($legacyProposalId)+@($legacyThreadProposalIds)
    $multipleCommitEventTypes=@(
        'CampaignCreated',
        'ContinuityFactRecorded',
        'PlayerTurnPrepared',
        'CampaignTurnCompleted',
        'StateProposalStored',
        'StateProposalCommitted',
        'PlayerTurnPrepared',
        'StateProposalStored',
        'StateProposalCommitted',
        'StateProposalStored',
        'StateProposalCommitted',
        'StateProposalStored',
        'StateProposalCommitted'
    )
    Assert-CrossModeSessionJournal -CampaignId $qwenCampaign.Metadata.CampaignId -ExpectedEventCount 13 -ExpectedEventTypes $multipleCommitEventTypes -ExpectedCommitProposalIds $qwenExpectedCommitProposalIds -BasePath $tempRoot -Label 'Qwen four-commit fixture'
    Assert-CrossModeSessionJournal -CampaignId $legacyCampaign.Metadata.CampaignId -ExpectedEventCount 13 -ExpectedEventTypes $multipleCommitEventTypes -ExpectedCommitProposalIds $legacyExpectedCommitProposalIds -BasePath $tempRoot -Label 'Legacy four-commit fixture'
    # Cross-version stable ProposalId retry: exact invalid a7c44 persisted record.
    # The prior writer defaulted a missing source list to @() and persisted the legacy
    # validator message. Replaying this journal must return that record without rewrite.
    $legacyRetryCampaign=New-LocalAIRpgCampaign -CampaignName 'Legacy stable proposal retry' -ConversationId ('legacy-retry-'+[Guid]::NewGuid().ToString('N')) -BasePath $tempRoot
    $legacyRetryProposalId='bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb'
    $legacyRetryFact='the courier printed a docking-pass receipt'
    $legacyRetryProposal=[ordered]@{
        Operation='RecordFact'
        Data=[ordered]@{FactText=$legacyRetryFact}
        EvidenceQuote=$legacyRetryFact
    }
    $legacyRetryCreatedAt='2026-12-31T23:59:00.0000000Z'
    $legacyPersistedInvalidProposal=[ordered]@{
        ProposalId=$legacyRetryProposalId
        Operation='RecordFact'
        Data=[ordered]@{FactText=$legacyRetryFact}
        SourceEventIds=@()
        EvidenceQuote=$legacyRetryFact
        Status='Invalid'
        RequiresUserConfirmation=$true
        ValidationErrors=@('At least one source event ID is required.')
        CreatedAtUtc=$legacyRetryCreatedAt
        UpdatedAtUtc=$legacyRetryCreatedAt
        StatusReason=''
    }
    [void](Write-LocalAIRpgCampaignEvent -CampaignId $legacyRetryCampaign.Metadata.CampaignId -EventType 'StateProposalStored' -Data ([ordered]@{Proposal=$legacyPersistedInvalidProposal}) -OperationId ('proposal-stored-'+$legacyRetryProposalId) -BasePath $tempRoot)
    $legacyRetryBefore=Get-LocalAIRpgCampaign -CampaignId $legacyRetryCampaign.Metadata.CampaignId -BasePath $tempRoot
    $legacyFactsBefore=@($legacyRetryBefore.Projection.Facts).Count
    $legacyStoredBefore=@($legacyRetryBefore.Events|Where-Object{$_.EventType -eq 'StateProposalStored' -and [string]$_.Data.Proposal.ProposalId -ceq $legacyRetryProposalId})
    $legacyRetryResult=Store-LocalAIRpgStateProposal -CampaignId $legacyRetryCampaign.Metadata.CampaignId -Proposal $legacyRetryProposal -ProposalId $legacyRetryProposalId -BasePath $tempRoot
    $legacyRetryAfter=Get-LocalAIRpgCampaign -CampaignId $legacyRetryCampaign.Metadata.CampaignId -BasePath $tempRoot
    $legacyStoredAfter=@($legacyRetryAfter.Events|Where-Object{$_.EventType -eq 'StateProposalStored' -and [string]$_.Data.Proposal.ProposalId -ceq $legacyRetryProposalId})
    $legacyReopenedProposal=@($legacyRetryAfter.Projection.PendingProposals|Where-Object{[string]$_.ProposalId -ceq $legacyRetryProposalId})
    Assert-CrossMode ($legacyRetryResult.Status -ceq 'Invalid' -and @($legacyRetryResult.ValidationErrors).Count -eq 1 -and [string]$legacyRetryResult.ValidationErrors[0] -ceq 'At least one source event ID is required.') 'Equivalent missing-source retry returns the exact legacy Invalid record and original validation error.'
    Assert-CrossMode ($legacyStoredBefore.Count -eq 1 -and $legacyStoredAfter.Count -eq 1 -and [string]$legacyStoredAfter[0].EventId -ceq [string]$legacyStoredBefore[0].EventId) 'Legacy stable ProposalId retry does not append or replace the original StateProposalStored event.'
    Assert-CrossMode ($legacyReopenedProposal.Count -eq 1 -and [string]$legacyReopenedProposal[0].Status -ceq 'Invalid' -and [string]$legacyReopenedProposal[0].ValidationErrors[0] -ceq 'At least one source event ID is required.') 'Reopening the legacy ledger keeps its invalid proposal visible with unchanged validation errors.'
    Assert-CrossMode (@($legacyReopenedProposal[0].SourceEventIds).Count -eq 0 -and @($legacyRetryAfter.Projection.Facts).Count -eq $legacyFactsBefore -and @($legacyRetryAfter.Events|Where-Object{$_.EventType -eq 'StateProposalCommitted' -and [string]$_.Data.ProposalId -ceq $legacyRetryProposalId}).Count -eq 0) 'Legacy retry leaves the empty source list and canonical facts unchanged; it never commits the Invalid proposal.'
    Assert-CrossModeThrows { Confirm-LocalAIRpgStateProposal -CampaignId $legacyRetryCampaign.Metadata.CampaignId -ProposalId $legacyRetryProposalId -Confirmation 'CONFIRM' -BasePath $tempRoot } 'An Invalid legacy proposal cannot be promoted through explicit confirmation.'

    $legacyNullRetry=Copy-CrossModeMap -InputObject $legacyRetryProposal
    $legacyNullRetry['SourceEventIds']=$null
    Assert-CrossModeThrows { Store-LocalAIRpgStateProposal -CampaignId $legacyRetryCampaign.Metadata.CampaignId -Proposal $legacyNullRetry -ProposalId $legacyRetryProposalId -BasePath $tempRoot } 'Legacy stable ProposalId does not equate a missing source list with explicit null.'
    $legacyScalarRetry=Copy-CrossModeMap -InputObject $legacyRetryProposal
    $legacyScalarRetry['SourceEventIds']='one'
    Assert-CrossModeThrows { Store-LocalAIRpgStateProposal -CampaignId $legacyRetryCampaign.Metadata.CampaignId -Proposal $legacyScalarRetry -ProposalId $legacyRetryProposalId -BasePath $tempRoot } 'Legacy stable ProposalId does not equate a missing source list with a scalar.'
    $legacyChangedOperation=Copy-CrossModeMap -InputObject $legacyRetryProposal
    $legacyChangedOperation['Operation']='AddUnresolvedThread'
    Assert-CrossModeThrows { Store-LocalAIRpgStateProposal -CampaignId $legacyRetryCampaign.Metadata.CampaignId -Proposal $legacyChangedOperation -ProposalId $legacyRetryProposalId -BasePath $tempRoot } 'Legacy stable ProposalId rejects a changed operation.'
    $legacyChangedData=Copy-CrossModeMap -InputObject $legacyRetryProposal
    $legacyChangedData['Data']=[ordered]@{FactText='the courier printed a different receipt'}
    Assert-CrossModeThrows { Store-LocalAIRpgStateProposal -CampaignId $legacyRetryCampaign.Metadata.CampaignId -Proposal $legacyChangedData -ProposalId $legacyRetryProposalId -BasePath $tempRoot } 'Legacy stable ProposalId rejects changed proposal data.'
    $legacyChangedEvidence=Copy-CrossModeMap -InputObject $legacyRetryProposal
    $legacyChangedEvidence['EvidenceQuote']='a different evidence quote'
    Assert-CrossModeThrows { Store-LocalAIRpgStateProposal -CampaignId $legacyRetryCampaign.Metadata.CampaignId -Proposal $legacyChangedEvidence -ProposalId $legacyRetryProposalId -BasePath $tempRoot } 'Legacy stable ProposalId rejects changed evidence text.'
    $legacyChangedSources=Copy-CrossModeMap -InputObject $legacyRetryProposal
    $legacyChangedSources['SourceEventIds']=@('0123456789abcdef0123456789abcdef')
    Assert-CrossModeThrows { Store-LocalAIRpgStateProposal -CampaignId $legacyRetryCampaign.Metadata.CampaignId -Proposal $legacyChangedSources -ProposalId $legacyRetryProposalId -BasePath $tempRoot } 'Legacy stable ProposalId rejects changed source IDs.'

    # Same-version missing-shape retries retain the current validation contract.
    $sameVersionRetryCampaign=New-LocalAIRpgCampaign -CampaignName 'Current stable proposal retry' -ConversationId ('current-retry-'+[Guid]::NewGuid().ToString('N')) -BasePath $tempRoot
    $sameVersionRetryId='cccccccccccccccccccccccccccccccc'
    $sameVersionRetryFirst=Store-LocalAIRpgStateProposal -CampaignId $sameVersionRetryCampaign.Metadata.CampaignId -Proposal $legacyRetryProposal -ProposalId $sameVersionRetryId -BasePath $tempRoot
    $sameVersionStoredBefore=@((Get-LocalAIRpgCampaign -CampaignId $sameVersionRetryCampaign.Metadata.CampaignId -BasePath $tempRoot).Events|Where-Object{$_.EventType -eq 'StateProposalStored' -and [string]$_.Data.Proposal.ProposalId -ceq $sameVersionRetryId})
    $sameVersionRetrySecond=Store-LocalAIRpgStateProposal -CampaignId $sameVersionRetryCampaign.Metadata.CampaignId -Proposal $legacyRetryProposal -ProposalId $sameVersionRetryId -BasePath $tempRoot
    $sameVersionRetryAfter=Get-LocalAIRpgCampaign -CampaignId $sameVersionRetryCampaign.Metadata.CampaignId -BasePath $tempRoot
    $sameVersionStoredAfter=@($sameVersionRetryAfter.Events|Where-Object{$_.EventType -eq 'StateProposalStored' -and [string]$_.Data.Proposal.ProposalId -ceq $sameVersionRetryId})
    Assert-CrossMode ($sameVersionRetryFirst.Status -ceq 'Invalid' -and [string]$sameVersionRetryFirst.ValidationErrors[0] -ceq 'SourceEventIds field is missing.' -and $sameVersionRetrySecond.Status -ceq 'Invalid' -and $sameVersionStoredBefore.Count -eq 1 -and $sameVersionStoredAfter.Count -eq 1) 'Same-version stable ProposalId retry preserves the current missing-source validation error without duplication.'

    $sameVersionInvalidConfirmRejected=$false
    try{[void](Confirm-LocalAIRpgStateProposal -CampaignId $sameVersionRetryCampaign.Metadata.CampaignId -ProposalId $sameVersionRetryId -Confirmation 'CONFIRM' -BasePath $tempRoot)}catch{$sameVersionInvalidConfirmRejected=$true}
    $sameVersionAfterConfirm=Get-LocalAIRpgCampaign -CampaignId $sameVersionRetryCampaign.Metadata.CampaignId -BasePath $tempRoot
    Assert-CrossMode ($sameVersionInvalidConfirmRejected -and @($sameVersionAfterConfirm.Events|Where-Object{$_.EventType -eq 'StateProposalCommitted' -and [string]$_.Data.ProposalId -ceq $sameVersionRetryId}).Count -eq 0) 'An Invalid stable-ID proposal cannot be promoted through Confirm after empty-event validation.'

    # Zero-item source-list retries are stable too; shape changes remain a hard conflict.
    $stableZeroRetryCampaign=New-LocalAIRpgCampaign -CampaignName 'Current stable zero-source retry' -ConversationId ('current-zero-retry-'+[Guid]::NewGuid().ToString('N')) -BasePath $tempRoot
    $stableZeroRetryId='eeeeeeeeeeee4eee8eeeeeeeeeeeeeee'
    $stableZeroProposal=Copy-CrossModeMap -InputObject $proposalBase
    $stableZeroProposal['SourceEventIds']=@()
    $stableZeroFirst=Store-LocalAIRpgStateProposal -CampaignId $stableZeroRetryCampaign.Metadata.CampaignId -Proposal $stableZeroProposal -ProposalId $stableZeroRetryId -BasePath $tempRoot
    $stableZeroStoredBefore=@((Get-LocalAIRpgCampaign -CampaignId $stableZeroRetryCampaign.Metadata.CampaignId -BasePath $tempRoot).Events|Where-Object{$_.EventType -eq 'StateProposalStored' -and [string]$_.Data.Proposal.ProposalId -ceq $stableZeroRetryId})
    $stableZeroSecond=Store-LocalAIRpgStateProposal -CampaignId $stableZeroRetryCampaign.Metadata.CampaignId -Proposal $stableZeroProposal -ProposalId $stableZeroRetryId -BasePath $tempRoot
    $stableZeroAfter=Get-LocalAIRpgCampaign -CampaignId $stableZeroRetryCampaign.Metadata.CampaignId -BasePath $tempRoot
    $stableZeroStoredAfter=@($stableZeroAfter.Events|Where-Object{$_.EventType -eq 'StateProposalStored' -and [string]$_.Data.Proposal.ProposalId -ceq $stableZeroRetryId})
    Assert-CrossMode ($stableZeroFirst.Status -ceq 'Invalid' -and @($stableZeroFirst.ValidationErrors|Where-Object{$_ -ceq 'At least one source event ID is required.'}).Count -eq 1 -and
        $stableZeroSecond.Status -ceq 'Invalid' -and $stableZeroStoredBefore.Count -eq 1 -and $stableZeroStoredAfter.Count -eq 1 -and
        [string]$stableZeroStoredAfter[0].EventId -ceq [string]$stableZeroStoredBefore[0].EventId) 'Zero-source stable ProposalId retry returns the original Invalid record without appending a duplicate event.'
    $stableZeroChangedShape=Copy-CrossModeMap -InputObject $stableZeroProposal
    $stableZeroChangedShape['SourceEventIds']=@('ffffffffffffffffffffffffffffffff')
    Assert-CrossModeThrows { Store-LocalAIRpgStateProposal -CampaignId $stableZeroRetryCampaign.Metadata.CampaignId -Proposal $stableZeroChangedShape -ProposalId $stableZeroRetryId -BasePath $tempRoot } 'Zero-source stable ProposalId rejects a changed source-ID collection.'
    $stableZeroConfirmRejected=$false
    try{[void](Confirm-LocalAIRpgStateProposal -CampaignId $stableZeroRetryCampaign.Metadata.CampaignId -ProposalId $stableZeroRetryId -Confirmation 'CONFIRM' -BasePath $tempRoot)}catch{$stableZeroConfirmRejected=$true}
    $stableZeroAfterConfirm=Get-LocalAIRpgCampaign -CampaignId $stableZeroRetryCampaign.Metadata.CampaignId -BasePath $tempRoot
    Assert-CrossMode ($stableZeroConfirmRejected -and @($stableZeroAfterConfirm.Events|Where-Object{$_.EventType -eq 'StateProposalCommitted' -and [string]$_.Data.ProposalId -ceq $stableZeroRetryId}).Count -eq 0) 'Zero-source Invalid stable proposal cannot be promoted through confirmation and remains uncommitted after the attempt.'

    # Duplicate persisted stable IDs fail closed rather than choosing one of several records.
    $duplicateRetryCampaign=New-LocalAIRpgCampaign -CampaignName 'Duplicate stable proposal IDs' -ConversationId ('duplicate-retry-'+[Guid]::NewGuid().ToString('N')) -BasePath $tempRoot
    $duplicateRetryId='dddddddddddddddddddddddddddddddd'
    $duplicateRetryRecord=Copy-CrossModeMap -InputObject $legacyPersistedInvalidProposal
    $duplicateRetryRecord['ProposalId']=$duplicateRetryId
    [void](Write-LocalAIRpgCampaignEvent -CampaignId $duplicateRetryCampaign.Metadata.CampaignId -EventType 'StateProposalStored' -Data ([ordered]@{Proposal=$duplicateRetryRecord}) -OperationId 'duplicate-legacy-proposal-one' -BasePath $tempRoot)
    [void](Write-LocalAIRpgCampaignEvent -CampaignId $duplicateRetryCampaign.Metadata.CampaignId -EventType 'StateProposalStored' -Data ([ordered]@{Proposal=$duplicateRetryRecord}) -OperationId 'duplicate-legacy-proposal-two' -BasePath $tempRoot)
    Assert-CrossModeThrows { Store-LocalAIRpgStateProposal -CampaignId $duplicateRetryCampaign.Metadata.CampaignId -Proposal $legacyRetryProposal -ProposalId $duplicateRetryId -BasePath $tempRoot } 'Duplicate persisted ProposalId records are rejected rather than treated as retry success.'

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
    $script:afterEventStageCalls=New-Object System.Collections.ArrayList
    $afterEventStageInvoker={
        param($Stage,$TurnRequest,$PreviousOutput)
        [void]$script:afterEventStageCalls.Add([string]$Stage.Id)
        if([string]$Stage.Id -ceq 'continuity_state_proposal'){return 'synthetic continuity output'}
        return ConvertTo-Json -InputObject ([ordered]@{schema_version=1;turn_id=[string]$TurnRequest.TurnId;narration=[string]$afterEventFixture.Result.Narration;state_proposals=@($afterEventFixture.Result.StateProposals)}) -Depth 16 -Compress
    }
    Assert-CrossModeThrows {
        Invoke-LocalAIRpgLegacyCampaignTurn -TurnRequest $afterEventFixture.Request -PipelineDefinitionPath $pipelinePath -BasePath $tempRoot -StageInvoker $afterEventStageInvoker -FaultInjector $afterEventFault
    } 'Fault injection stops after CampaignTurnCompleted through the legacy campaign-turn path.'
    $afterEventPartial=Get-LocalAIRpgCampaign -CampaignId $afterEventFixture.Campaign.Metadata.CampaignId -BasePath $tempRoot
    Assert-CrossMode (@($afterEventPartial.Events|Where-Object{$_.EventType -eq 'CampaignTurnCompleted' -and [string]$_.Data.TurnId -ceq $afterEventFixture.TurnId}).Count -eq 1 -and $afterEventPartial.Projection.PendingProposals.Count -eq 0) 'The after-event interruption fixture records exactly one completion event and no proposals yet.'
    $afterEventRecovered=Invoke-LocalAIRpgLegacyCampaignTurn -TurnRequest $afterEventFixture.Request -PipelineDefinitionPath $pipelinePath -BasePath $tempRoot -StageInvoker $afterEventStageInvoker
    $afterEventFinal=Get-LocalAIRpgCampaign -CampaignId $afterEventFixture.Campaign.Metadata.CampaignId -BasePath $tempRoot
    $afterEventExecution=@($afterEventFinal.ExecutionProvenance.Events|Where-Object{$_.EventType -eq 'ExecutionProvenanceRecorded' -and [string]$_.Data.TurnId -ceq $afterEventFixture.TurnId})
    $afterEventProposals=@($afterEventFinal.Projection.PendingProposals|Where-Object{@($_.SourceEventIds) -contains [string]$afterEventFixture.Event.EventId})
    Assert-CrossMode (@($afterEventFinal.Events|Where-Object{$_.EventType -eq 'CampaignTurnCompleted' -and [string]$_.Data.TurnId -ceq $afterEventFixture.TurnId}).Count -eq 1) 'Retry after the completion-event interruption does not duplicate the completed turn.'
    Assert-CrossMode ($afterEventProposals.Count -eq 2 -and $afterEventExecution.Count -eq 1) 'Retry recovers both proposals and exactly one matching execution-provenance record.'
    Assert-CrossMode ($script:afterEventStageCalls.Count -eq 2 -and $afterEventRecovered.RecoveryStatus -ceq 'Recovered') 'Recovery after CampaignTurnCompleted skips both legacy model stages; no model replay occurs.'

    $midProposalFixture=New-CrossModeRecoveryFixture -Name 'Crash midway through proposals' -Root $tempRoot
    $midProposalFault={
        param($Phase,$Index)
        if([string]$Phase -ceq 'AfterProposalStored' -and [int]$Index -eq 0){throw 'Synthetic interruption after the first stored proposal.'}
    }
    $script:midProposalStageCalls=New-Object System.Collections.ArrayList
    $midProposalStageInvoker={
        param($Stage,$TurnRequest,$PreviousOutput)
        [void]$script:midProposalStageCalls.Add([string]$Stage.Id)
        if([string]$Stage.Id -ceq 'continuity_state_proposal'){return 'synthetic continuity output'}
        return ConvertTo-Json -InputObject ([ordered]@{schema_version=1;turn_id=[string]$TurnRequest.TurnId;narration=[string]$midProposalFixture.Result.Narration;state_proposals=@($midProposalFixture.Result.StateProposals)}) -Depth 16 -Compress
    }
    Assert-CrossModeThrows {
        Invoke-LocalAIRpgLegacyCampaignTurn -TurnRequest $midProposalFixture.Request -PipelineDefinitionPath $pipelinePath -BasePath $tempRoot -StageInvoker $midProposalStageInvoker -FaultInjector $midProposalFault
    } 'Fault injection stops midway through proposal storage through the legacy campaign-turn path.'
    $midProposalPartial=Get-LocalAIRpgCampaign -CampaignId $midProposalFixture.Campaign.Metadata.CampaignId -BasePath $tempRoot
    $partialProposals=@($midProposalPartial.Projection.PendingProposals|Where-Object{@($_.SourceEventIds) -contains [string]$midProposalFixture.Event.EventId})
    Assert-CrossMode ($partialProposals.Count -eq 1) 'The midway interruption leaves exactly the first proposal stored.'
    $firstStableProposalId=[string]$partialProposals[0].ProposalId
    $midProposalRecovered=Invoke-LocalAIRpgLegacyCampaignTurn -TurnRequest $midProposalFixture.Request -PipelineDefinitionPath $pipelinePath -BasePath $tempRoot -StageInvoker $midProposalStageInvoker
    $midProposalFinal=Get-LocalAIRpgCampaign -CampaignId $midProposalFixture.Campaign.Metadata.CampaignId -BasePath $tempRoot
    $finalProposals=@($midProposalFinal.Projection.PendingProposals|Where-Object{@($_.SourceEventIds) -contains [string]$midProposalFixture.Event.EventId})
    $finalExecution=@($midProposalFinal.ExecutionProvenance.Events|Where-Object{$_.EventType -eq 'ExecutionProvenanceRecorded' -and [string]$_.Data.TurnId -ceq $midProposalFixture.TurnId})
    Assert-CrossMode ($finalProposals.Count -eq 2 -and @($finalProposals|Where-Object{$_.ProposalId -ceq $firstStableProposalId}).Count -eq 1) 'Recovery preserves the stable first ProposalId and adds exactly one second proposal.'
    Assert-CrossMode (@($midProposalFinal.Events|Where-Object{$_.EventType -eq 'CampaignTurnCompleted' -and [string]$_.Data.TurnId -ceq $midProposalFixture.TurnId}).Count -eq 1 -and $finalExecution.Count -eq 1) 'Mid-proposal recovery ends with one completed turn and one execution-provenance record.'
    Assert-CrossMode ($script:midProposalStageCalls.Count -eq 2 -and $midProposalRecovered.RecoveryStatus -ceq 'Recovered') 'Recovery after partial proposal persistence resumes from deterministic IDs without invoking either legacy model stage again.'
    Write-Host 'LOCALAI RPG CROSS-MODE TESTS PASS' -ForegroundColor Green
    Write-Host ('LOCALAI_RPG_CROSSMODE_ASSERTION_COUNT: '+$script:assertions)
}catch{
    Write-Host ('LOCALAI RPG CROSS-MODE TEST FAILURE: '+$_.Exception.Message) -ForegroundColor Red
    Write-Host $_.ScriptStackTrace -ForegroundColor DarkGray
    exit 1
}finally{
    if(Test-Path -LiteralPath $tempRoot -PathType Container){Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue}
}
