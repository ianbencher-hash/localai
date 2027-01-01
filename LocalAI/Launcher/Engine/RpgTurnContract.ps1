Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'

function New-LocalAIRpgTurnRequest {
    param([Parameter(Mandatory=$true)]$Campaign,[Parameter(Mandatory=$true)]$CurrentTurnEvent,[Parameter(Mandatory=$true)]$ContextPacket,[string]$ActorId='Dalen')
    if([string]$Campaign.Projection.Status -cne 'Active'){throw ('Campaign is not Active; current status is '+[string]$Campaign.Projection.Status+'.')}
    $allowedField=Get-LocalAIRpgCollectionField -Object $ContextPacket -Name 'IncludedSourceEventIds'
    $recentField=Get-LocalAIRpgCollectionField -Object $Campaign.Projection -Name 'RecentTurns' -AllowEmpty
    $campaignEvents=@($Campaign.Events)

    # Validate the original packet values before resolving any canonical event.
    # The constructor must not erase duplicates or foreign IDs by filtering first.
    $validatedSourceIds=New-Object 'System.Collections.Generic.List[string]'
    foreach($packetId in $allowedField.Value){
        if($packetId -isnot [string]){
            throw 'ContextPacket IncludedSourceEventIds contains a null or non-string event ID.'
        }
        if([string]::IsNullOrWhiteSpace($packetId)){
            throw 'ContextPacket IncludedSourceEventIds contains a blank event ID.'
        }
        if($packetId -notmatch '^[0-9a-fA-F]{32}$'){
            throw ('ContextPacket IncludedSourceEventIds contains a malformed event ID: '+$packetId)
        }
        foreach($priorId in $validatedSourceIds){
            if([string]::Equals([string]$priorId,$packetId,[System.StringComparison]::Ordinal)){
                throw ('ContextPacket IncludedSourceEventIds contains duplicate event ID: '+$packetId)
            }
        }

        [void]$validatedSourceIds.Add($packetId)
    }

    # Bind the caller's current event to one canonical PlayerTurnPrepared event
    # and its exact TurnId/player text before building the source catalogue.
    $currentEventIdField=Get-LocalAIRpgFieldState -Object $CurrentTurnEvent -Name 'EventId'
    $currentEventTypeField=Get-LocalAIRpgFieldState -Object $CurrentTurnEvent -Name 'EventType'
    $currentDataField=Get-LocalAIRpgFieldState -Object $CurrentTurnEvent -Name 'Data'
    if(-not $currentEventIdField.Exists -or $currentEventIdField.Value -isnot [string] -or
       [string]::IsNullOrWhiteSpace([string]$currentEventIdField.Value) -or
       [string]$currentEventIdField.Value -notmatch '^[0-9a-fA-F]{32}$'){
        throw 'CurrentTurnEvent must carry one well-formed canonical EventId.'
    }
    if(-not $currentEventTypeField.Exists -or $currentEventTypeField.Value -isnot [string] -or
       -not [string]::Equals([string]$currentEventTypeField.Value,'PlayerTurnPrepared',[System.StringComparison]::Ordinal)){
        throw 'CurrentTurnEvent must be a PlayerTurnPrepared event.'
    }
    if(-not $currentDataField.Exists -or $null -eq $currentDataField.Value){
        throw 'CurrentTurnEvent Data is missing or null.'
    }
    $currentTurnIdField=Get-LocalAIRpgFieldState -Object $currentDataField.Value -Name 'TurnId'
    $currentPlayerTextField=Get-LocalAIRpgFieldState -Object $currentDataField.Value -Name 'PlayerText'
    if(-not $currentTurnIdField.Exists -or $currentTurnIdField.Value -isnot [string] -or
       [string]::IsNullOrWhiteSpace([string]$currentTurnIdField.Value)){
        throw 'CurrentTurnEvent must carry a nonblank string TurnId.'
    }
    if(-not $currentPlayerTextField.Exists -or $currentPlayerTextField.Value -isnot [string]){
        throw 'CurrentTurnEvent must carry a string PlayerText.'
    }
    $turnId=[string]$currentTurnIdField.Value
    $playerAction=[string]$currentPlayerTextField.Value

    $currentCanonicalMatches=New-Object System.Collections.ArrayList
    $canonicalPlayerTurnMatches=New-Object System.Collections.ArrayList
    foreach($campaignEvent in $campaignEvents){
        if($null -eq $campaignEvent){throw 'Canonical campaign event catalogue contains a null record.'}
        $eventId=Get-LocalAIRpgFieldState -Object $campaignEvent -Name 'EventId'
        $eventType=Get-LocalAIRpgFieldState -Object $campaignEvent -Name 'EventType'
        $eventData=Get-LocalAIRpgFieldState -Object $campaignEvent -Name 'Data'
        if($eventId.Exists -and $eventId.Value -is [string] -and
           [string]::Equals([string]$eventId.Value,[string]$currentEventIdField.Value,[System.StringComparison]::Ordinal)){
            [void]$currentCanonicalMatches.Add($campaignEvent)
        }
        if($eventType.Exists -and $eventType.Value -is [string] -and
           [string]::Equals([string]$eventType.Value,'PlayerTurnPrepared',[System.StringComparison]::Ordinal) -and
           $eventData.Exists -and $null -ne $eventData.Value){
            $eventTurnId=Get-LocalAIRpgFieldState -Object $eventData.Value -Name 'TurnId'
            if($eventTurnId.Exists -and $eventTurnId.Value -is [string] -and
               [string]::Equals([string]$eventTurnId.Value,$turnId,[System.StringComparison]::Ordinal)){
                [void]$canonicalPlayerTurnMatches.Add($campaignEvent)
            }
        }
    }
    if($currentCanonicalMatches.Count -ne 1){
        throw ('CurrentTurnEvent must resolve to exactly one canonical event by EventId; found '+$currentCanonicalMatches.Count+'.')
    }
    if($canonicalPlayerTurnMatches.Count -ne 1){
        throw ('TurnId must resolve to exactly one canonical PlayerTurnPrepared event; found '+$canonicalPlayerTurnMatches.Count+'.')
    }

    # Only after every original packet item has passed shape, type, format and
    # uniqueness checks do IDs resolve against the canonical event catalogue.
    foreach($packetId in $validatedSourceIds){
        $canonicalMatches=New-Object System.Collections.ArrayList
        foreach($campaignEvent in $campaignEvents){
            if($null -eq $campaignEvent){throw 'Canonical campaign event catalogue contains a null record.'}
            $canonicalId=Get-LocalAIRpgFieldState -Object $campaignEvent -Name 'EventId'
            if($canonicalId.Exists -and $canonicalId.Value -is [string] -and
               [string]::Equals([string]$canonicalId.Value,$packetId,[System.StringComparison]::Ordinal)){
                [void]$canonicalMatches.Add($campaignEvent)
            }
        }
        if($canonicalMatches.Count -eq 0){
            throw ('ContextPacket IncludedSourceEventIds references a foreign or unknown canonical event ID: '+$packetId)
        }
        if($canonicalMatches.Count -ne 1){
            throw ('ContextPacket IncludedSourceEventIds resolves ambiguously to multiple canonical events: '+$packetId)
        }
    }
    $canonicalCurrentEvent=$currentCanonicalMatches[0]
    if(-not [string]::Equals([string]$canonicalCurrentEvent.EventType,'PlayerTurnPrepared',[System.StringComparison]::Ordinal) -or
       -not [string]::Equals([string]$canonicalCurrentEvent.Data.TurnId,$turnId,[System.StringComparison]::Ordinal) -or
       -not [string]::Equals([string]$canonicalCurrentEvent.Data.PlayerText,$playerAction,[System.StringComparison]::Ordinal) -or
       -not [string]::Equals([string]$canonicalPlayerTurnMatches[0].EventId,[string]$currentEventIdField.Value,[System.StringComparison]::Ordinal)){
        throw 'CurrentTurnEvent EventId, TurnId or PlayerAction does not match the exact canonical PlayerTurnPrepared event.'
    }

    $currentPacketMatches=0
    foreach($packetId in $validatedSourceIds){
        if([string]::Equals([string]$packetId,[string]$currentEventIdField.Value,[System.StringComparison]::Ordinal)){$currentPacketMatches++}
    }
    if($currentPacketMatches -ne 1){
        throw 'ContextPacket IncludedSourceEventIds must include the exact current PlayerTurnPrepared EventId exactly once.'
    }

    # Preserve the established deterministic catalogue order: canonical campaign
    # event order, not arbitrary caller packet order.
    $sourceEventList=New-Object System.Collections.ArrayList
    foreach($campaignEvent in $campaignEvents){
        $eventId=Get-LocalAIRpgFieldState -Object $campaignEvent -Name 'EventId'
        if(-not $eventId.Exists -or $eventId.Value -isnot [string]){continue}
        foreach($packetId in $validatedSourceIds){
            if([string]::Equals([string]$eventId.Value,[string]$packetId,[System.StringComparison]::Ordinal)){
                [void]$sourceEventList.Add($campaignEvent)
                break
            }
        }
    }
    if($sourceEventList.Count -ne $validatedSourceIds.Count){
        throw 'Validated IncludedSourceEventIds and canonical source catalogue cardinalities differ.'
    }
    $sourceEvents=@($sourceEventList.ToArray()|ForEach-Object{
        [pscustomobject]@{EventId=[string]$_.EventId;EventType=[string]$_.EventType;AtUtc=[string]$_.AtUtc;Data=$_.Data;SourceText=(Get-LocalAIRpgSourceText -Event $_)}
    })
    $sourceEventIds=@($sourceEvents|ForEach-Object{[string]$_.EventId})
    if($sourceEventIds.Count -ne $validatedSourceIds.Count){
        throw 'Constructed TurnRequest SourceEventIds count differs from the original context packet.'
    }
    foreach($packetId in $validatedSourceIds){
        $sourceMatches=0
        foreach($sourceId in $sourceEventIds){
            if([string]::Equals([string]$sourceId,[string]$packetId,[System.StringComparison]::Ordinal)){$sourceMatches++}
        }
        if($sourceMatches -ne 1){
            throw ('Constructed TurnRequest does not preserve exactly one source record for packet EventId: '+$packetId)
        }
    }

    $state=[ordered]@{}
    foreach($key in $Campaign.Projection.Keys){if($key -cne 'RecentTurns'){$state[$key]=$Campaign.Projection[$key]}}
    return [pscustomobject][ordered]@{
        SchemaVersion=1
        CampaignId=[string]$Campaign.Metadata.CampaignId
        TurnId=$turnId
        ActorId=$ActorId
        PlayerAction=$playerAction
        Projection=$state
        SourceEvents=$sourceEvents
        SourceEventIds=$sourceEventIds
        RecentAcceptedTurns=@($recentField.Value)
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
    $expectedRecentField=$null
    $submittedRecentField=$null
    try{$expectedRecentField=Get-LocalAIRpgCollectionField -Object $Campaign.Projection -Name 'RecentTurns' -AllowEmpty}
    catch{[void]$errors.Add($_.Exception.Message)}
    try{$submittedRecentField=Get-LocalAIRpgCollectionField -Object $TurnRequest -Name 'RecentAcceptedTurns' -AllowEmpty}
    catch{[void]$errors.Add($_.Exception.Message)}
    if($null -ne $expectedRecentField -and $null -ne $submittedRecentField){
        if((ConvertTo-LocalAIRpgCompactJson -Value $expectedRecentField.Value) -cne (ConvertTo-LocalAIRpgCompactJson -Value $submittedRecentField.Value)){[void]$errors.Add('TurnRequest recent-turn window differs from the canonical campaign projection.')}
    }
    $packetHash=[string](Get-LocalAIRpgField -Object $TurnRequest -Name 'ContextPacketSha256' -Default '')
    if($packetHash -notmatch '^[0-9a-fA-F]{64}$'){[void]$errors.Add('TurnRequest ContextPacketSha256 is missing or malformed.')}
    $idsField=$null
    $sourcesField=$null
    $ids=@()
    $sources=@()
    try{$idsField=Get-LocalAIRpgCollectionField -Object $TurnRequest -Name 'SourceEventIds'}
    catch{[void]$errors.Add($_.Exception.Message)}
    try{$sourcesField=Get-LocalAIRpgCollectionField -Object $TurnRequest -Name 'SourceEvents'}
    catch{[void]$errors.Add($_.Exception.Message)}
    if($null -ne $idsField){$ids=@($idsField.Value)}
    if($null -ne $sourcesField){$sources=@($sourcesField.Value)}
    if($null -ne $idsField -and $null -ne $sourcesField){
        if(@($ids|Select-Object -Unique).Count -ne $ids.Count){[void]$errors.Add('TurnRequest contains duplicate SourceEventIds.')}
        if($ids.Count -ne $sources.Count){[void]$errors.Add('TurnRequest SourceEventIds and SourceEvents counts differ.')}
    }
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
    $actions='says?|said|tells?|told|speaks?|spoke|asks?|asked|answers?|answered|replies|replied|decides?|decided|chooses?|chose|nods?|nodded|follows?|followed|moves?|moved|walks?|walked|runs?|ran|takes?|took|taken|draws?|drew|drawn|fires?|fired|hands?|handed|opens?|opened|enters?|entered|leaves?|left|thinks?|thought|feels?|felt|wants?|wanted|agrees?|agreed|attacks?|attacked|pays?|paid|accepts?|accepted|sits?|sat|stands?|stood|gets?|got|gives?|gave|grabs?|grabbed|picks?\s+up|picked\s+up|places?|placed|puts?|put|signs?|signed|turns?|turned|looks?|looked|reaches?|reached|waves?|waved|smiles?|smiled|laughs?|laughed|shakes?|shook|raises?|raised|lowers?|lowered|points?|pointed|starts?|started|stops?|stopped|continues?|continued|intends?|intended|plans?|planned|refuses?|refused|offers?|offered|promises?|promised'
    $direct='(?i)\b(?:Dalen|you)\s+(?:(?:do|does|did|will|would|could|can|should|must|may|might|have|has|had|don''t|doesn''t|didn''t|won''t|wouldn''t|can''t|cannot)\s+)?(?:(?:not|never)\s+)?(?:'+$actions+')\b'
    $progressive='(?i)\b(?:Dalen|you)\s+(?:am|are|is|was|were)\s+(?:(?:not|never)\s+)?(?:saying|telling|speaking|asking|answering|replying|deciding|choosing|nodding|following|moving|walking|running|taking|drawing|firing|handing|opening|entering|leaving|thinking|feeling|wanting|agreeing|attacking|paying|accepting|sitting|standing|getting|giving|grabbing|picking\s+up|placing|putting|signing|turning|looking|reaching|waving|smiling|laughing|shaking|raising|lowering|pointing|starting|stopping|continuing|intending|planning|refusing|offering|promising)\b'
    $speaker='(?i)\b(?:Dalen|you)\s*:\s*'
    $matches=New-Object System.Collections.ArrayList
    foreach($pattern in @($direct,$progressive,$speaker)){
        foreach($match in [regex]::Matches($Narration,$pattern)){[void]$matches.Add($match.Value)}
    }
    return [pscustomobject]@{Passed=($matches.Count -eq 0);Matches=@($matches.ToArray())}
}
function New-LocalAIRpgTurnResult {
    param([Parameter(Mandatory=$true)][string]$TurnId,[Parameter(Mandatory=$true)][string]$Narration,[AllowEmptyCollection()]$StateProposals=@())
    if($null -eq $StateProposals){throw 'StateProposals collection is explicitly null.'}
    if(-not (Test-LocalAIRpgCollectionValue -Value $StateProposals)){throw 'StateProposals must be an array or IList; scalar values are not accepted.'}
    return [pscustomobject][ordered]@{SchemaVersion=1;TurnId=$TurnId;Narration=$Narration;StateProposals=$StateProposals}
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
    $proposalsField=$null
    $proposals=@()
    try{$proposalsField=Get-LocalAIRpgCollectionField -Object $TurnResult -Name 'StateProposals' -AllowEmpty;$proposals=@($proposalsField.Value)}
    catch{[void]$errors.Add($_.Exception.Message)}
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
    $proposalField=Get-LocalAIRpgCollectionField -Object $parsed -Name 'state_proposals' -AllowEmpty
    $proposals=@($proposalField.Value)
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
        $TurnRequest=$null,
        $TurnResult=$null,
        [string]$AssistantJson='',
        [string]$RequestId='',
        $ExecutionProvenance=$null,
        [string]$BasePath='',
        [string]$TurnId='',
        [scriptblock]$FaultInjector=$null
    )
    if([string]::IsNullOrWhiteSpace($TurnId) -and $null -ne $TurnRequest){$TurnId=[string](Get-LocalAIRpgField -Object $TurnRequest -Name 'TurnId' -Default '')}
    if([string]::IsNullOrWhiteSpace($TurnId)){throw 'TurnId is required to complete or recover an RPG turn.'}
    $paths=Get-LocalAIRpgCampaignPaths -CampaignId $CampaignId -BasePath $BasePath
    $executionEvents=@()
    if(Test-Path -LiteralPath $paths.ExecutionPath -PathType Leaf){$executionEvents=@(Read-LocalAIRpgEventLog -Path $paths.ExecutionPath)}
    $intents=@($executionEvents|Where-Object{$_.EventType -eq 'TurnCompletionIntentRecorded' -and [string]$_.Data.TurnId -ceq $TurnId})
    if($intents.Count -gt 1){throw ('More than one turn-completion intent exists for TurnId '+$TurnId)}
    if($intents.Count -eq 1){
        $intent=$intents[0].Data
        $plan=$intent.Plan
        if($null -eq $plan){throw ('Turn-completion intent is missing its durable recovery plan: '+$TurnId)}
        $planHash=Get-LocalAIRpgSha256Text -Text (ConvertTo-LocalAIRpgCompactJson -Value $plan)
        if([string]$intent.PlanSha256 -cne $planHash){throw ('Turn-completion recovery plan hash mismatch: '+$TurnId)}
        $hasAnyInput=($null -ne $TurnRequest -or $null -ne $TurnResult -or $null -ne $ExecutionProvenance)
        if($hasAnyInput){
            if($null -eq $TurnRequest -or $null -eq $TurnResult -or $null -eq $ExecutionProvenance){throw 'A retry supplying new turn inputs must supply TurnRequest, TurnResult and ExecutionProvenance together.'}
            $inputSnapshot=[ordered]@{CampaignId=$CampaignId;TurnRequest=$TurnRequest;TurnResult=$TurnResult;AssistantJson=$AssistantJson;RequestId=$RequestId;ExecutionProvenance=$ExecutionProvenance}
            $inputHash=Get-LocalAIRpgSha256Text -Text (ConvertTo-LocalAIRpgCompactJson -Value $inputSnapshot)
            if([string]$intent.InputSha256 -cne $inputHash){throw ('TurnId already has a different persisted completion intent; refusing to replace its recovery plan: '+$TurnId)}
        }
    }else{
        if($null -eq $TurnRequest -or $null -eq $TurnResult -or $null -eq $ExecutionProvenance){throw ('No durable completion intent exists for '+$TurnId+'; TurnRequest, TurnResult and ExecutionProvenance are required to begin completion.')}
        if([string](Get-LocalAIRpgField -Object $TurnRequest -Name 'CampaignId' -Default '') -cne $CampaignId){throw 'TurnRequest CampaignId does not match the selected canonical campaign.'}
        if([string](Get-LocalAIRpgField -Object $TurnRequest -Name 'TurnId' -Default '') -cne $TurnId){throw 'TurnRequest TurnId does not match the requested completion identity.'}
        $campaign=Get-LocalAIRpgCampaign -CampaignId $CampaignId -BasePath $BasePath
        $validation=Test-LocalAIRpgTurnResult -TurnRequest $TurnRequest -TurnResult $TurnResult -Campaign $campaign
        if(-not $validation.Valid){throw ('TurnResult failed shared validation: '+(@($validation.Errors)-join ' | '))}
        $alreadyCompleted=@($campaign.Events|Where-Object{$_.EventType -eq 'CampaignTurnCompleted' -and [string]$_.Data.TurnId -ceq $TurnId})
        if($alreadyCompleted.Count -gt 0){throw ('A CampaignTurnCompleted event already exists without a recovery intent; refusing an unsafe replay: '+$TurnId)}
        $playerEvent=@($campaign.Events|Where-Object{$_.EventType -eq 'PlayerTurnPrepared' -and [string]$_.Data.TurnId -ceq $TurnId})
        if($playerEvent.Count -ne 1 -or [string]$playerEvent[0].Data.PlayerText -cne [string]$TurnRequest.PlayerAction){throw 'TurnRequest must reference exactly one matching canonical PlayerTurnPrepared source event.'}
        $turnNumber=[int]$campaign.Projection.TurnNumber+1
        $turnData=[ordered]@{
            TurnId=$TurnId
            TurnNumber=$turnNumber
            PlayerText=[string]$TurnRequest.PlayerAction
            Narration=[string]$TurnResult.Narration
            AssistantJson=$AssistantJson
            RequestId=$RequestId
            PlayerTurnEventId=[string]$playerEvent[0].EventId
        }
        $execution=[ordered]@{}
        if($ExecutionProvenance -is [System.Collections.IDictionary]){foreach($k in $ExecutionProvenance.Keys){$execution[[string]$k]=$ExecutionProvenance[$k]}}
        else{foreach($prop in $ExecutionProvenance.PSObject.Properties){$execution[[string]$prop.Name]=$prop.Value}}
        $execution.TurnId=$TurnId
        $execution.RequestId=$RequestId
        $createdAt=[DateTime]::UtcNow.ToString('o')
        $proposalItems=New-Object System.Collections.ArrayList
        $proposalIndex=0
        foreach($proposal in $TurnResult.StateProposals){
            $proposalId=(Get-LocalAIRpgSha256Text -Text ($CampaignId+'|'+$TurnId+'|'+[string]$proposalIndex)).Substring(0,32)
            [void]$proposalItems.Add([ordered]@{
                Proposal=$proposal
                ProposalId=$proposalId
                OperationId=('rpg-turn-proposal-'+$TurnId+'-'+[string]$proposalIndex)
                CreatedAtUtc=$createdAt
            })
            $proposalIndex++
        }
        $inputSnapshot=[ordered]@{CampaignId=$CampaignId;TurnRequest=$TurnRequest;TurnResult=$TurnResult;AssistantJson=$AssistantJson;RequestId=$RequestId;ExecutionProvenance=$ExecutionProvenance}
        $inputHash=Get-LocalAIRpgSha256Text -Text (ConvertTo-LocalAIRpgCompactJson -Value $inputSnapshot)
        $plan=[ordered]@{
            CampaignId=$CampaignId
            TurnId=$TurnId
            TurnNumber=$turnNumber
            TurnData=$turnData
            ProposalItems=@($proposalItems.ToArray())
            ExecutionProvenance=$execution
            ExecutionOperationId=('rpg-turn-execution-'+$TurnId)
            ExecutionAtUtc=$createdAt
            InputSha256=$inputHash
        }
        $planHash=Get-LocalAIRpgSha256Text -Text (ConvertTo-LocalAIRpgCompactJson -Value $plan)
        $intentData=[ordered]@{TurnId=$TurnId;InputSha256=$inputHash;PlanSha256=$planHash;Plan=$plan}
        $writtenIntent=Write-LocalAIRpgExecutionEvent -CampaignId $CampaignId -EventType 'TurnCompletionIntentRecorded' -Data $intentData -OperationId ('rpg-turn-completion-intent-'+$TurnId) -BasePath $BasePath
        $intent=$writtenIntent.Data
        $plan=$intent.Plan
    }
    if([string]$plan.CampaignId -cne $CampaignId -or [string]$plan.TurnId -cne $TurnId){throw 'Persisted turn-completion plan identity does not match the requested campaign/turn.'}
    $campaign=Get-LocalAIRpgCampaign -CampaignId $CampaignId -BasePath $BasePath
    $playerEvent=@($campaign.Events|Where-Object{$_.EventType -eq 'PlayerTurnPrepared' -and [string]$_.Data.TurnId -ceq $TurnId})
    if($playerEvent.Count -ne 1 -or [string]$playerEvent[0].EventId -cne [string]$plan.TurnData.PlayerTurnEventId -or [string]$playerEvent[0].Data.PlayerText -cne [string]$plan.TurnData.PlayerText){throw 'Persisted completion plan no longer matches its canonical PlayerTurnPrepared event.'}
    [void](Write-LocalAIRpgCampaignEvent -CampaignId $CampaignId -EventType 'CampaignTurnCompleted' -Data $plan.TurnData -OperationId ('rpg-turn-completed-'+$TurnId) -BasePath $BasePath)
    if($null -ne $FaultInjector){& $FaultInjector 'AfterCampaignTurnCompleted' -1}
    $stored=New-Object System.Collections.ArrayList
    $proposalIndex=0
    foreach($item in @($plan.ProposalItems)){
        $storedProposal=Store-LocalAIRpgStateProposal -CampaignId $CampaignId -Proposal $item.Proposal -ProposalId ([string]$item.ProposalId) -OperationId ([string]$item.OperationId) -CreatedAtUtc ([string]$item.CreatedAtUtc) -BasePath $BasePath
        [void]$stored.Add($storedProposal)
        if($null -ne $FaultInjector){& $FaultInjector 'AfterProposalStored' $proposalIndex}
        $proposalIndex++
    }
    [void](Write-LocalAIRpgExecutionProvenance -CampaignId $CampaignId -Provenance $plan.ExecutionProvenance -EventType 'ExecutionProvenanceRecorded' -OperationId ([string]$plan.ExecutionOperationId) -AtUtc ([string]$plan.ExecutionAtUtc) -BasePath $BasePath)
    if($null -ne $FaultInjector){& $FaultInjector 'AfterExecutionProvenance' -1}
    [void](Write-LocalAIRpgExecutionEvent -CampaignId $CampaignId -EventType 'TurnCompletionFinalized' -Data ([ordered]@{TurnId=$TurnId;PlanSha256=[string]$intent.PlanSha256}) -OperationId ('rpg-turn-completion-finalized-'+$TurnId) -BasePath $BasePath)
    $saved=Get-LocalAIRpgCampaign -CampaignId $CampaignId -BasePath $BasePath
    return [pscustomobject]@{
        CampaignId=$CampaignId;TurnId=$TurnId;TurnNumber=[int]$plan.TurnNumber;RequestId=[string]$plan.TurnData.RequestId
        Narration=[string]$plan.TurnData.Narration;Proposals=@($stored.ToArray());ExecutionProvenance=$saved.ExecutionProvenance
    }
}
