Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'

function New-LocalAIRpgTurnRequest {
    param([Parameter(Mandatory=$true)]$Campaign,[Parameter(Mandatory=$true)]$CurrentTurnEvent,[Parameter(Mandatory=$true)]$ContextPacket,[string]$ActorId='Dalen')
    if([string]$Campaign.Projection.Status -cne 'Active'){throw ('Campaign is not Active; current status is '+[string]$Campaign.Projection.Status+'.')}
    $allowed=@($ContextPacket.IncludedSourceEventIds)
    $sourceEvents=@($Campaign.Events|Where-Object{$allowed -contains [string]$_.EventId}|ForEach-Object{
        [pscustomobject]@{EventId=[string]$_.EventId;EventType=[string]$_.EventType;AtUtc=[string]$_.AtUtc;Data=$_.Data;SourceText=(Get-LocalAIRpgSourceText -Event $_)}
    })
    if(@($sourceEvents|Where-Object{$_.EventId -ceq [string]$CurrentTurnEvent.EventId}).Count -ne 1){throw 'Current player-turn event is absent from the bounded source catalogue.'}
    $state=[ordered]@{}
    foreach($key in $Campaign.Projection.Keys){if($key -cne 'RecentTurns'){$state[$key]=$Campaign.Projection[$key]}}
    return [pscustomobject][ordered]@{
        SchemaVersion=1
        CampaignId=[string]$Campaign.Metadata.CampaignId
        TurnId=[string]$CurrentTurnEvent.Data.TurnId
        ActorId=$ActorId
        PlayerAction=[string]$CurrentTurnEvent.Data.PlayerText
        Projection=$state
        SourceEvents=$sourceEvents
        SourceEventIds=@($sourceEvents|ForEach-Object{[string]$_.EventId})
        RecentAcceptedTurns=@($Campaign.Projection.RecentTurns)
        ContextPacketSha256=[string]$ContextPacket.PacketSha256
    }
}
function Test-LocalAIRpgTurnRequestAgainstCampaign {
    param([Parameter(Mandatory=$true)]$TurnRequest,[Parameter(Mandatory=$true)]$Campaign)
    $errors=New-Object System.Collections.ArrayList
    if([int](Get-LocalAIRpgField -Object $TurnRequest -Name 'SchemaVersion' -Default 0) -ne 1){[void]$errors.Add('Unsupported TurnRequest schema.')}
    if([string](Get-LocalAIRpgField -Object $TurnRequest -Name 'CampaignId' -Default '') -cne [string]$Campaign.Metadata.CampaignId){[void]$errors.Add('TurnRequest CampaignId does not match the selected campaign.')}
    if([string]$Campaign.Projection.Status -cne 'Active'){[void]$errors.Add('Campaign is not Active for a new TurnRequest.')}
    $expectedProjection=[ordered]@{}
    foreach($key in $Campaign.Projection.Keys){if($key -cne 'RecentTurns'){$expectedProjection[$key]=$Campaign.Projection[$key]}}
    $submittedProjection=Get-LocalAIRpgField -Object $TurnRequest -Name 'Projection' -Default $null
    if($null -eq $submittedProjection -or (ConvertTo-LocalAIRpgCompactJson -Value $expectedProjection) -cne (ConvertTo-LocalAIRpgCompactJson -Value $submittedProjection)){[void]$errors.Add('TurnRequest projection differs from the canonical campaign projection.')}
    $expectedRecent=Get-LocalAIRpgField -Object $Campaign.Projection -Name 'RecentTurns' -Default @()
    $submittedRecent=Get-LocalAIRpgField -Object $TurnRequest -Name 'RecentAcceptedTurns' -Default @()
    if((ConvertTo-LocalAIRpgCompactJson -Value $expectedRecent) -cne (ConvertTo-LocalAIRpgCompactJson -Value $submittedRecent)){[void]$errors.Add('TurnRequest recent-turn window differs from the canonical campaign projection.')}
    $packetHash=[string](Get-LocalAIRpgField -Object $TurnRequest -Name 'ContextPacketSha256' -Default '')
    if($packetHash -notmatch '^[0-9a-fA-F]{64}$'){[void]$errors.Add('TurnRequest ContextPacketSha256 is missing or malformed.')}
    $ids=@(Get-LocalAIRpgField -Object $TurnRequest -Name 'SourceEventIds' -Default @())
    $sources=@(Get-LocalAIRpgField -Object $TurnRequest -Name 'SourceEvents' -Default @())
    if($ids.Count -eq 0 -or $sources.Count -eq 0){[void]$errors.Add('TurnRequest source event catalogue is empty.')}
    if(@($ids|Select-Object -Unique).Count -ne $ids.Count){[void]$errors.Add('TurnRequest contains duplicate SourceEventIds.')}
    if($ids.Count -ne $sources.Count){[void]$errors.Add('TurnRequest SourceEventIds and SourceEvents counts differ.')}
    foreach($source in $sources){
        $id=[string](Get-LocalAIRpgField -Object $source -Name 'EventId' -Default '')
        if([string]::IsNullOrWhiteSpace($id) -or @($ids|Where-Object{[string]$_ -ceq $id}).Count -ne 1){[void]$errors.Add('TurnRequest SourceEvents contains an event not present exactly once in SourceEventIds.');continue}
        $canonical=@($Campaign.Events|Where-Object{[string]$_.EventId -ceq $id})
        if($canonical.Count -ne 1){[void]$errors.Add('TurnRequest source event is missing or ambiguous in the canonical campaign ledger: '+$id);continue}
        if([string](Get-LocalAIRpgField -Object $source -Name 'EventType' -Default '') -cne [string]$canonical[0].EventType){[void]$errors.Add('TurnRequest source EventType differs from canonical ledger: '+$id)}
        if([string](Get-LocalAIRpgField -Object $source -Name 'AtUtc' -Default '') -cne [string]$canonical[0].AtUtc){[void]$errors.Add('TurnRequest source timestamp differs from canonical ledger: '+$id)}
        $canonicalData=ConvertTo-LocalAIRpgCompactJson -Value $canonical[0].Data
        $submittedData=ConvertTo-LocalAIRpgCompactJson -Value (Get-LocalAIRpgField -Object $source -Name 'Data' -Default $null)
        if($canonicalData -cne $submittedData){[void]$errors.Add('TurnRequest source event data differs from canonical ledger: '+$id)}
        $canonicalText=Get-LocalAIRpgSourceText -Event $canonical[0]
        $submittedText=[string](Get-LocalAIRpgField -Object $source -Name 'SourceText' -Default '')
        if($canonicalText -cne $submittedText){[void]$errors.Add('TurnRequest source text differs from canonical ledger: '+$id)}
    }
    foreach($id in $ids){
        if(@($sources|Where-Object{[string]$_.EventId -ceq [string]$id}).Count -ne 1){[void]$errors.Add('TurnRequest SourceEventIds does not have exactly one matching event record: '+[string]$id)}
    }
    $turnId=[string](Get-LocalAIRpgField -Object $TurnRequest -Name 'TurnId' -Default '')
    $playerEvents=@($Campaign.Events|Where-Object{$_.EventType -eq 'PlayerTurnPrepared' -and [string]$_.Data.TurnId -ceq $turnId})
    if($playerEvents.Count -ne 1){[void]$errors.Add('TurnRequest must identify exactly one canonical PlayerTurnPrepared event for its TurnId.')}
    else{
        if([string](Get-LocalAIRpgField -Object $TurnRequest -Name 'PlayerAction' -Default '') -cne [string]$playerEvents[0].Data.PlayerText){[void]$errors.Add('TurnRequest PlayerAction differs from the canonical PlayerTurnPrepared event.')}
        if(@($ids|Where-Object{[string]$_ -ceq [string]$playerEvents[0].EventId}).Count -ne 1){[void]$errors.Add('TurnRequest source catalogue omits its canonical PlayerTurnPrepared event.')}
    }
    return [pscustomobject]@{Valid=($errors.Count -eq 0);Errors=@($errors.ToArray())}
}
function Test-LocalAIRpgPlayerAgency {
    param([Parameter(Mandatory=$true)][string]$Narration)
    $pattern='(?i)\bDalen\s+(?:says|said|asks|asked|decides|decided|chooses|chose|moves|moved|walks|walked|runs|ran|takes|took|draws|drew|fires|fired|hands|handed|opens|opened|enters|entered|leaves|left|thinks|thought|feels|felt|wants|wanted|agrees|agreed|attacks|attacked|pays|paid|accepts|accepted)\b'
    $matches=[regex]::Matches($Narration,$pattern)
    return [pscustomobject]@{Passed=($matches.Count -eq 0);Matches=@($matches|ForEach-Object{$_.Value})}
}
function New-LocalAIRpgTurnResult {
    param([Parameter(Mandatory=$true)][string]$TurnId,[Parameter(Mandatory=$true)][string]$Narration,[object[]]$StateProposals=@())
    return [pscustomobject][ordered]@{SchemaVersion=1;TurnId=$TurnId;Narration=$Narration;StateProposals=@($StateProposals)}
}
function Test-LocalAIRpgTurnResult {
    param([Parameter(Mandatory=$true)]$TurnRequest,[Parameter(Mandatory=$true)]$TurnResult,[Parameter(Mandatory=$true)]$Campaign)
    $errors=New-Object System.Collections.ArrayList
    $requestIntegrity=Test-LocalAIRpgTurnRequestAgainstCampaign -TurnRequest $TurnRequest -Campaign $Campaign
    if(-not $requestIntegrity.Valid){foreach($requestError in @($requestIntegrity.Errors)){[void]$errors.Add('Invalid TurnRequest: '+$requestError)}}
    if([int](Get-LocalAIRpgField -Object $TurnResult -Name 'SchemaVersion' -Default 0) -ne 1){[void]$errors.Add('Unsupported TurnResult schema.')}
    if([string](Get-LocalAIRpgField -Object $TurnResult -Name 'TurnId' -Default '') -cne [string]$TurnRequest.TurnId){[void]$errors.Add('TurnResult TurnId does not match the exact prepared turn.')}
    $narration=[string](Get-LocalAIRpgField -Object $TurnResult -Name 'Narration' -Default '')
    if([string]::IsNullOrWhiteSpace($narration)){[void]$errors.Add('Narration is missing or blank.')}
    else{$agency=Test-LocalAIRpgPlayerAgency -Narration $narration;if(-not $agency.Passed){[void]$errors.Add('Narration crosses the Dalen player-agency boundary: '+(@($agency.Matches)-join ', '))}}
    $proposals=@(Get-LocalAIRpgField -Object $TurnResult -Name 'StateProposals' -Default @())
    if($proposals.Count -gt 32){[void]$errors.Add('TurnResult exceeds the 32-proposal limit.')}
    foreach($proposal in $proposals){
        $v=Test-LocalAIRpgStateProposal -Proposal $proposal -Events @($TurnRequest.SourceEvents) -Projection $Campaign.Projection
        if(-not $v.Valid){[void]$errors.Add('State proposal rejected: '+(@($v.Errors)-join '; '))}
        foreach($sourceId in @($v.SourceEventIds)){
            if(@($TurnRequest.SourceEventIds|Where-Object{[string]$_ -ceq [string]$sourceId}).Count -ne 1){[void]$errors.Add('State proposal cites a source event outside this TurnRequest.')}
        }
    }
    return [pscustomobject]@{Valid=($errors.Count -eq 0);Errors=@($errors.ToArray());ProposalCount=$proposals.Count}
}
function ConvertFrom-LocalAIRpgTurnResponse {
    param([Parameter(Mandatory=$true)]$TurnRequest,[Parameter(Mandatory=$true)][string]$ResponseText)
    try{$parsed=ConvertFrom-Json -InputObject $ResponseText -ErrorAction Stop}
    catch{throw ('Adapter response was not valid JSON: '+$_.Exception.Message)}
    $narration=[string](Get-LocalAIRpgField -Object $parsed -Name 'narration' -Default '')
    $proposals=@(Get-LocalAIRpgField -Object $parsed -Name 'state_proposals' -Default @())
    $turnId=[string](Get-LocalAIRpgField -Object $parsed -Name 'turn_id' -Default $TurnRequest.TurnId)
    return New-LocalAIRpgTurnResult -TurnId $turnId -Narration $narration -StateProposals $proposals
}
function Invoke-LocalAIRpgQwenTurnAdapter {
    param([Parameter(Mandatory=$true)]$TurnRequest,[Parameter(Mandatory=$true)][string]$ResponseText)
    return ConvertFrom-LocalAIRpgTurnResponse -TurnRequest $TurnRequest -ResponseText $ResponseText
}
function Complete-LocalAIRpgTurnResult {
    param(
        [Parameter(Mandatory=$true)][string]$CampaignId,
        [Parameter(Mandatory=$true)]$TurnRequest,
        [Parameter(Mandatory=$true)]$TurnResult,
        [string]$AssistantJson='',
        [string]$RequestId='',
        [Parameter(Mandatory=$true)]$ExecutionProvenance,
        [string]$BasePath=''
    )
    $campaign=Get-LocalAIRpgCampaign -CampaignId $CampaignId -BasePath $BasePath
    if([string]$campaign.Metadata.CampaignId -cne [string]$TurnRequest.CampaignId){throw 'TurnRequest CampaignId does not match the selected canonical campaign.'}
    $validation=Test-LocalAIRpgTurnResult -TurnRequest $TurnRequest -TurnResult $TurnResult -Campaign $campaign
    if(-not $validation.Valid){throw ('TurnResult failed shared validation: '+(@($validation.Errors)-join ' | '))}
    $playerEvent=@($campaign.Events|Where-Object{$_.EventType -eq 'PlayerTurnPrepared' -and [string]$_.Data.TurnId -ceq [string]$TurnRequest.TurnId})
    if($playerEvent.Count -ne 1 -or [string]$playerEvent[0].Data.PlayerText -cne [string]$TurnRequest.PlayerAction){throw 'TurnRequest must reference exactly one matching canonical PlayerTurnPrepared source event.'}
    $turnNumber=[int]$campaign.Projection.TurnNumber+1
    [void](Write-LocalAIRpgCampaignEvent -CampaignId $CampaignId -EventType 'CampaignTurnCompleted' -Data ([ordered]@{
        TurnId=[string]$TurnRequest.TurnId
        TurnNumber=$turnNumber
        PlayerText=[string]$TurnRequest.PlayerAction
        Narration=[string]$TurnResult.Narration
        AssistantJson=$AssistantJson
        RequestId=$RequestId
        PlayerTurnEventId=[string]$playerEvent[0].EventId
    }) -OperationId ('rpg-turn-completed-'+[string]$TurnRequest.TurnId) -BasePath $BasePath)
    $stored=New-Object System.Collections.ArrayList
    foreach($proposal in @($TurnResult.StateProposals)){
        [void]$stored.Add((Store-LocalAIRpgStateProposal -CampaignId $CampaignId -Proposal $proposal -BasePath $BasePath))
    }
    $execution=[ordered]@{}
    if($ExecutionProvenance -is [System.Collections.IDictionary]){foreach($k in $ExecutionProvenance.Keys){$execution[[string]$k]=$ExecutionProvenance[$k]}}
    else{foreach($p in $ExecutionProvenance.PSObject.Properties){$execution[[string]$p.Name]=$p.Value}}
    $execution.TurnId=[string]$TurnRequest.TurnId
    $execution.RequestId=$RequestId
    [void](Write-LocalAIRpgExecutionProvenance -CampaignId $CampaignId -Provenance $execution -EventType 'ExecutionProvenanceRecorded' -BasePath $BasePath)
    $saved=Get-LocalAIRpgCampaign -CampaignId $CampaignId -BasePath $BasePath
    return [pscustomobject]@{
        CampaignId=$CampaignId;TurnId=[string]$TurnRequest.TurnId;TurnNumber=$turnNumber;RequestId=$RequestId
        Narration=[string]$TurnResult.Narration;Proposals=@($stored.ToArray());ExecutionProvenance=$saved.ExecutionProvenance
    }
}
