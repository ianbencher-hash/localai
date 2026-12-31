Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'

function Get-Qwen36RpgField {
    param([Parameter(Mandatory=$true)]$Object,[Parameter(Mandatory=$true)][string]$Name,$Default=$null)
    if($null -eq $Object){return $Default}
    if($Object -is [System.Collections.IDictionary]){if($Object.Contains($Name)){return $Object[$Name]};return $Default}
    $p=$Object.PSObject.Properties[$Name]
    if($null -ne $p){return $p.Value}
    return $Default
}
function Test-Qwen36RpgHasField {
    param($Object,[string]$Name)
    if($null -eq $Object){return $false}
    if($Object -is [System.Collections.IDictionary]){return [bool]$Object.Contains($Name)}
    return ($null -ne $Object.PSObject.Properties[$Name])
}
function ConvertTo-Qwen36RpgDecimal {
    param([Parameter(Mandatory=$true)]$Value,[Parameter(Mandatory=$true)][string]$FieldName)
    if($null -eq $Value){throw ($FieldName+' is required.')}
    $text=''
    if($Value -is [System.IFormattable]){$text=$Value.ToString($null,[System.Globalization.CultureInfo]::InvariantCulture)}else{$text=[string]$Value}
    $styles=[System.Globalization.NumberStyles]::AllowLeadingWhite -bor [System.Globalization.NumberStyles]::AllowTrailingWhite -bor [System.Globalization.NumberStyles]::AllowLeadingSign -bor [System.Globalization.NumberStyles]::AllowDecimalPoint
    $parsed=[decimal]0
    if(-not [decimal]::TryParse($text,$styles,[System.Globalization.CultureInfo]::InvariantCulture,[ref]$parsed)){throw ($FieldName+' must be a valid invariant-culture decimal.')}
    return $parsed
}
function Get-Qwen36RpgCampaignRoot {
    param([string]$BasePath='')
    Join-Path (Get-Qwen36BaselineDataRoot -BasePath $BasePath) 'Campaigns'
}
function Get-Qwen36RpgCampaignPaths {
    param([Parameter(Mandatory=$true)][string]$CampaignId,[string]$BasePath='')
    if($CampaignId -notmatch '^[0-9a-fA-F]{32}$'){throw 'RPG campaign ID is malformed.'}
    $dir=Join-Path (Get-Qwen36RpgCampaignRoot -BasePath $BasePath) $CampaignId
    [pscustomobject]@{Directory=$dir;MetadataPath=(Join-Path $dir 'campaign.json');EventsPath=(Join-Path $dir 'events.jsonl');ProjectionPath=(Join-Path $dir 'projection.json')}
}
function New-Qwen36RpgProjection {
    param([string]$CampaignId,[string]$Name='',[string]$ConversationId='',[int]$ContextTokens=4096,[string]$ContextProfileId='CTX4096')
    [ordered]@{
        SchemaVersion=1;CampaignId=$CampaignId;CampaignName=$Name;Status='Active';ConversationId=$ConversationId
        ModelId='Qwen3.6-35B-A3B-UD-Q2_K_XL';RuntimeId='RustingStrata-1.8.9-Vulkan'
        ContextTokens=$ContextTokens;ContextProfileId=$ContextProfileId;TurnNumber=0;CreatedAtUtc='';UpdatedAtUtc=''
        ChronologyStatus='Unknown';Chronology=@();CurrentInWorldTime=[ordered]@{Status='Unknown';Value=$null;SourceEventIds=@()}
        CurrentLocation=[ordered]@{Status='Unknown';Value=$null;SourceEventIds=@()}
        CharacterPositionStatus='Unknown';CharacterPositions=@()
        Credits=[ordered]@{BalanceStatus='Unknown';Balance=$null;BalanceSourceEventIds=@();NetRecordedMovement=[decimal]0;Transactions=@()}
        InventoryStatus='Unknown';Inventory=@()
        RelationshipStatus='Unknown';Relationships=@();NpcKnowledge=@{};Facts=@();UnresolvedThreads=@();RecentTurns=@()
        PendingProposals=@();LastEventSequence=0;LastEventSha256=''
    }
}
function Get-Qwen36RpgSourceText {
    param($Event)
    $parts=New-Object System.Collections.ArrayList
    foreach($field in @('PlayerText','UserText','FactText','Statement','Description','Text','Narration')){
        $v=Get-Qwen36RpgField -Object $Event.Data -Name $field -Default ''
        if(-not [string]::IsNullOrWhiteSpace([string]$v)){[void]$parts.Add([string]$v)}
    }
    @($parts.ToArray()) -join [Environment]::NewLine
}
function Test-Qwen36RpgTextEvidence {
    param([string]$Value,[string]$Quote)
    if([string]::IsNullOrWhiteSpace($Value) -or [string]::IsNullOrWhiteSpace($Quote)){return $false}
    return ($Quote.IndexOf($Value,[System.StringComparison]::OrdinalIgnoreCase) -ge 0)
}
function Test-Qwen36RpgStateProposal {
    param([Parameter(Mandatory=$true)]$Proposal,[Parameter(Mandatory=$true)][array]$Events,[Parameter(Mandatory=$true)]$Projection)
    $op=[string](Get-Qwen36RpgField -Object $Proposal -Name 'Operation' -Default (Get-Qwen36RpgField -Object $Proposal -Name 'operation' -Default ''))
    $data=Get-Qwen36RpgField -Object $Proposal -Name 'Data' -Default (Get-Qwen36RpgField -Object $Proposal -Name 'data' -Default $null)
    $ids=@(Get-Qwen36RpgField -Object $Proposal -Name 'SourceEventIds' -Default (Get-Qwen36RpgField -Object $Proposal -Name 'source_event_ids' -Default @()))
    $quote=[string](Get-Qwen36RpgField -Object $Proposal -Name 'EvidenceQuote' -Default (Get-Qwen36RpgField -Object $Proposal -Name 'evidence_quote' -Default ''))
    $errors=New-Object System.Collections.ArrayList
    $allowed=@('SetCurrentLocation','SetCurrentInWorldTime','RecordChronologyEvent','SetCharacterPosition','SetCreditsBalance','RecordCreditTransaction','AddInventoryItem','RecordNpcKnowledge','SetRelationship','AddUnresolvedThread','ResolveUnresolvedThread','RecordFact')
    if($allowed -notcontains $op){[void]$errors.Add('Unsupported operation: '+$op)}
    if($null -eq $data){[void]$errors.Add('Proposal data is missing.')}
    if($ids.Count -lt 1){[void]$errors.Add('At least one source event ID is required.')}
    $matched=New-Object System.Collections.ArrayList
    foreach($id in $ids){
        $hit=@($Events|Where-Object {[string]$_.EventId -ceq [string]$id})
        if($hit.Count -ne 1){[void]$errors.Add('Source event ID is missing or ambiguous: '+[string]$id)}else{[void]$matched.Add($hit[0])}
    }
    if([string]::IsNullOrWhiteSpace($quote)){[void]$errors.Add('An exact evidence quote is required.')}
    elseif($matched.Count -gt 0){
        $found=$false
        foreach($event in $matched){if((Get-Qwen36RpgSourceText -Event $event).IndexOf($quote,[StringComparison]::OrdinalIgnoreCase) -ge 0){$found=$true}}
        if(-not $found){[void]$errors.Add('Evidence quote does not occur in any cited source event.')}
    }
    if($null -ne $data){
        switch($op){
            'SetCurrentLocation' {
                $location=[string](Get-Qwen36RpgField $data 'Location' '')
                if([string]::IsNullOrWhiteSpace($location)){[void]$errors.Add('Location is required.')}
                elseif(-not (Test-Qwen36RpgTextEvidence -Value $location -Quote $quote)){[void]$errors.Add('Location must occur in the exact cited source quote.')}
                if(@($matched|Where-Object{$_.EventType -eq 'PlayerTurnPrepared'}).Count -lt 1){[void]$errors.Add('Current location requires an explicit user-authored player-turn source; model narration cannot move Dalen.')}
            }
            'SetCurrentInWorldTime' {
                $time=[string](Get-Qwen36RpgField $data 'TimeText' '')
                $status=[string](Get-Qwen36RpgField $data 'TimeStatus' '')
                if([string]::IsNullOrWhiteSpace($time)){[void]$errors.Add('Current in-world time text is required.')}
                elseif(-not (Test-Qwen36RpgTextEvidence -Value $time -Quote $quote)){[void]$errors.Add('Current in-world time must occur in the exact cited source quote.')}
                if($status -notin @('Known','Approximate','Disputed')){[void]$errors.Add('Current time status must be Known, Approximate or Disputed.')}
            }
            'RecordChronologyEvent' {
                $description=[string](Get-Qwen36RpgField $data 'Description' '')
                if([string]::IsNullOrWhiteSpace($description)){[void]$errors.Add('Chronology event Description is required.')}
                elseif(-not (Test-Qwen36RpgTextEvidence -Value $description -Quote $quote)){[void]$errors.Add('Chronology event description must occur in the exact cited source quote.')}
                $timeStatus=[string](Get-Qwen36RpgField $data 'TimeStatus' 'Unknown')
                if($timeStatus -notin @('Known','Approximate','Unknown','Disputed')){[void]$errors.Add('Chronology TimeStatus is unsupported.')}
                $timeText=[string](Get-Qwen36RpgField $data 'InWorldTimeText' '')
                if($timeStatus -in @('Known','Approximate') -and [string]::IsNullOrWhiteSpace($timeText)){[void]$errors.Add('Known or approximate chronology requires explicit in-world time text.')}
                if($timeStatus -in @('Known','Approximate') -and -not (Test-Qwen36RpgTextEvidence -Value $timeText -Quote $quote)){[void]$errors.Add('Chronology time text must occur in the exact cited source quote.')}
                $relation=[string](Get-Qwen36RpgField $data 'RelationToPrevious' 'Unknown')
                if($relation -notin @('Before','After','Simultaneous','Unknown','Disputed')){[void]$errors.Add('Chronology relation is unsupported.')}
            }
            'SetCharacterPosition' {
                $character=[string](Get-Qwen36RpgField $data 'CharacterName' '')
                $position=[string](Get-Qwen36RpgField $data 'Position' '')
                $presence=[string](Get-Qwen36RpgField $data 'PresenceStatus' 'Present')
                if([string]::IsNullOrWhiteSpace($character) -or [string]::IsNullOrWhiteSpace($position)){[void]$errors.Add('CharacterName and Position are required.')}
                if($presence -notin @('Present','Absent','Uncertain')){[void]$errors.Add('PresenceStatus must be Present, Absent or Uncertain.')}
                if(-not (Test-Qwen36RpgTextEvidence -Value $character -Quote $quote) -or -not (Test-Qwen36RpgTextEvidence -Value $position -Quote $quote)){[void]$errors.Add('Character name and position must occur in the exact cited source quote.')}
                if($character -ieq 'Dalen' -and @($matched|Where-Object{$_.EventType -eq 'PlayerTurnPrepared'}).Count -lt 1){[void]$errors.Add('Dalen position can only be sourced from the user-authored player turn, not model narration.')}
            }
            'SetCreditsBalance' {
                if(-not (Test-Qwen36RpgHasField -Object $data -Name 'Balance')){[void]$errors.Add('Balance field is required.')}
                else{try{$rawBalance=Get-Qwen36RpgField $data 'Balance';$b=ConvertTo-Qwen36RpgDecimal -Value $rawBalance -FieldName 'Balance';if($b -lt 0){[void]$errors.Add('Balance cannot be negative.')};if(-not (Test-Qwen36RpgTextEvidence -Value ([string]$rawBalance) -Quote $quote)){[void]$errors.Add('Balance value must occur in the exact cited source quote.')}}catch{[void]$errors.Add($_.Exception.Message)}}
            }
            'RecordCreditTransaction' {
                if([string](Get-Qwen36RpgField $data 'Type' '') -notin @('Debit','Credit')){[void]$errors.Add('Transaction Type must be Debit or Credit.')}
                try{$rawAmount=Get-Qwen36RpgField $data 'Amount';$a=ConvertTo-Qwen36RpgDecimal -Value $rawAmount -FieldName 'Transaction Amount';if($a -le 0){[void]$errors.Add('Transaction amount must be positive.')};if(-not (Test-Qwen36RpgTextEvidence -Value ([string]$rawAmount) -Quote $quote)){[void]$errors.Add('Transaction amount must occur in the exact cited source quote.')}}catch{[void]$errors.Add($_.Exception.Message)}
                foreach($f in @('Payer','Payee','Reason')){if([string]::IsNullOrWhiteSpace([string](Get-Qwen36RpgField $data $f ''))){[void]$errors.Add($f+' is required.')}}
                foreach($f in @('Payee','Reason')){$v=[string](Get-Qwen36RpgField $data $f '');if(-not [string]::IsNullOrWhiteSpace($v) -and -not (Test-Qwen36RpgTextEvidence -Value $v -Quote $quote)){[void]$errors.Add($f+' must occur in the exact cited source quote.')}}
                if([string](Get-Qwen36RpgField $data 'Payer' '') -ieq 'Dalen' -and @($matched|Where-Object{$_.EventType -eq 'PlayerTurnPrepared'}).Count -lt 1){[void]$errors.Add('A Dalen-paid transaction requires an explicit user-authored player-turn source.')}
                if([string](Get-Qwen36RpgField $data 'Type' '') -eq 'Debit' -and [string]$Projection.Credits.BalanceStatus -eq 'Known'){
                    try{if((ConvertTo-Qwen36RpgDecimal -Value (Get-Qwen36RpgField $data 'Amount') -FieldName 'Transaction Amount') -gt [decimal]$Projection.Credits.Balance){[void]$errors.Add('Debit exceeds the confirmed current credit balance.')}}catch{}
                }
            }
            'AddInventoryItem' {
                $itemName=[string](Get-Qwen36RpgField $data 'Name' '')
                if([string]::IsNullOrWhiteSpace($itemName)){[void]$errors.Add('Item Name is required.')}
                elseif(-not (Test-Qwen36RpgTextEvidence -Value $itemName -Quote $quote)){[void]$errors.Add('Inventory item name must occur in the exact cited source quote.')}
                try{$q=[int](Get-Qwen36RpgField $data 'Quantity');if($q -lt 1 -or $q -gt 1000000){[void]$errors.Add('Quantity must be 1..1,000,000.')}}catch{[void]$errors.Add('Quantity must be an integer.')}
                if([string](Get-Qwen36RpgField $data 'Owner' '') -notin @('Dalen','NPC','World','Unknown')){[void]$errors.Add('Owner must be Dalen, NPC, World or Unknown.')}
                if([string](Get-Qwen36RpgField $data 'Owner' '') -ieq 'Dalen' -and @($matched|Where-Object{$_.EventType -eq 'PlayerTurnPrepared'}).Count -lt 1){[void]$errors.Add('Dalen inventory ownership requires explicit user-authored player-turn evidence.')}
            }
            'RecordNpcKnowledge' {
                foreach($f in @('NpcName','Statement')){
                    $v=[string](Get-Qwen36RpgField $data $f '')
                    if([string]::IsNullOrWhiteSpace($v)){[void]$errors.Add($f+' is required.')}
                    elseif(-not (Test-Qwen36RpgTextEvidence -Value $v -Quote $quote)){[void]$errors.Add($f+' must occur in the exact cited source quote.')}
                }
                if([string](Get-Qwen36RpgField $data 'KnowledgeKind' '') -notin @('Witnessed','HeardFrom','Reported','DoesNotHaveEstablishedKnowledge','Uncertain')){[void]$errors.Add('KnowledgeKind is unsupported.')}
            }
            'SetRelationship' {
                $npc=[string](Get-Qwen36RpgField $data 'NpcName' '')
                $statement=[string](Get-Qwen36RpgField $data 'Statement' '')
                if([string]::IsNullOrWhiteSpace($npc) -or [string]::IsNullOrWhiteSpace($statement)){[void]$errors.Add('NpcName and Statement are required.')}
                elseif(-not (Test-Qwen36RpgTextEvidence -Value $npc -Quote $quote) -or -not (Test-Qwen36RpgTextEvidence -Value $statement -Quote $quote)){[void]$errors.Add('Relationship NPC and statement must occur in the exact cited source quote.')}
            }
            'AddUnresolvedThread' {
                $description=[string](Get-Qwen36RpgField $data 'Description' '')
                if([string]::IsNullOrWhiteSpace($description)){[void]$errors.Add('Thread Description is required.')}
                elseif(-not (Test-Qwen36RpgTextEvidence -Value $description -Quote $quote)){[void]$errors.Add('Thread description must occur in the exact cited source quote.')}
            }
            'ResolveUnresolvedThread' {
                $tid=[string](Get-Qwen36RpgField $data 'ThreadId' '')
                if([string]::IsNullOrWhiteSpace($tid) -or @($Projection.UnresolvedThreads|Where-Object{[string]$_.ThreadId -ceq $tid -and [string]$_.Status -eq 'Open'}).Count -ne 1){[void]$errors.Add('An existing open ThreadId is required.')}
            }
            'RecordFact' {
                $factText=[string](Get-Qwen36RpgField $data 'FactText' '')
                if([string]::IsNullOrWhiteSpace($factText)){[void]$errors.Add('FactText is required.')}
                elseif(-not (Test-Qwen36RpgTextEvidence -Value $factText -Quote $quote)){[void]$errors.Add('FactText must occur in the exact cited source quote.')}
            }
        }
    }
    [pscustomobject]@{Valid=($errors.Count -eq 0);Errors=@($errors.ToArray());Operation=$op;Data=$data;SourceEventIds=$ids;EvidenceQuote=$quote}
}
function Add-Qwen36RpgProjectionCommittedChange {
    param($Projection,$Event)
    $proposal=$Event.Data.Proposal
    $d=$proposal.Data
    $op=[string]$proposal.Operation
    $sources=@($proposal.SourceEventIds)
    $proposalId=[string]$proposal.ProposalId
    $at=[string]$Event.AtUtc
    switch($op){
        'SetCurrentLocation' {$Projection.CurrentLocation=[ordered]@{Status='UserConfirmed';Value=[string]$d.Location;SourceEventIds=$sources;UpdatedAtUtc=$at}}
        'SetCurrentInWorldTime' {$Projection.CurrentInWorldTime=[ordered]@{Status=[string]$d.TimeStatus;Value=[string]$d.TimeText;SourceEventIds=$sources;UpdatedAtUtc=$at}}
        'RecordChronologyEvent' {$Projection.ChronologyStatus='PartiallyKnown';$Projection.Chronology=@($Projection.Chronology)+@([ordered]@{ChronologyId=$proposalId;Description=[string]$d.Description;InWorldTimeText=[string]$d.InWorldTimeText;TimeStatus=[string](Get-Qwen36RpgField $d 'TimeStatus' 'Unknown');RelationToPrevious=[string](Get-Qwen36RpgField $d 'RelationToPrevious' 'Unknown');SourceEventIds=$sources;Status='UserConfirmed';RecordedAtUtc=$at})}
        'SetCharacterPosition' {$Projection.CharacterPositionStatus='PartiallyKnown';$Projection.CharacterPositions=@($Projection.CharacterPositions)+@([ordered]@{PositionId=$proposalId;CharacterName=[string]$d.CharacterName;Position=[string]$d.Position;PresenceStatus=[string](Get-Qwen36RpgField $d 'PresenceStatus' 'Present');SourceEventIds=$sources;Status='UserConfirmed';RecordedAtUtc=$at})}
        'SetCreditsBalance' {$Projection.Credits.BalanceStatus='Known';$Projection.Credits.Balance=(ConvertTo-Qwen36RpgDecimal -Value $d.Balance -FieldName 'Balance');$Projection.Credits.BalanceSourceEventIds=$sources;$Projection.Credits.BalanceUpdatedAtUtc=$at}
        'RecordCreditTransaction' {
            $amount=ConvertTo-Qwen36RpgDecimal -Value $d.Amount -FieldName 'Transaction Amount';$signed=if([string]$d.Type -eq 'Debit'){- $amount}else{$amount}
            $Projection.Credits.NetRecordedMovement=[decimal]$Projection.Credits.NetRecordedMovement+$signed
            if([string]$Projection.Credits.BalanceStatus -eq 'Known'){$Projection.Credits.Balance=[decimal]$Projection.Credits.Balance+$signed}
            $Projection.Credits.Transactions=@($Projection.Credits.Transactions)+@([ordered]@{TransactionId=$proposalId;Type=[string]$d.Type;Amount=$amount;Currency='credits';Payer=[string]$d.Payer;Payee=[string]$d.Payee;Reason=[string]$d.Reason;SourceEventIds=$sources;RecordedAtUtc=$at;BalanceAfterStatus=[string]$Projection.Credits.BalanceStatus;BalanceAfter=$Projection.Credits.Balance})
        }
        'AddInventoryItem' {$Projection.InventoryStatus='PartiallyKnown';$Projection.Inventory=@($Projection.Inventory)+@([ordered]@{ItemId=$proposalId;Name=[string]$d.Name;Quantity=[int]$d.Quantity;Owner=[string]$d.Owner;Status='UserConfirmed';SourceEventIds=$sources;RecordedAtUtc=$at})}
        'RecordNpcKnowledge' {
            $npc=[string]$d.NpcName;$current=@(Get-Qwen36RpgField $Projection.NpcKnowledge $npc @())
            $Projection.NpcKnowledge[$npc]=@($current)+@([ordered]@{KnowledgeId=$proposalId;Statement=[string]$d.Statement;KnowledgeKind=[string]$d.KnowledgeKind;Status='UserConfirmed';SourceEventIds=$sources;RecordedAtUtc=$at})
        }
        'SetRelationship' {$Projection.RelationshipStatus='PartiallyKnown';$Projection.Relationships=@($Projection.Relationships)+@([ordered]@{RelationshipId=$proposalId;NpcName=[string]$d.NpcName;Statement=[string]$d.Statement;Status='UserConfirmed';SourceEventIds=$sources;RecordedAtUtc=$at})}
        'AddUnresolvedThread' {$Projection.UnresolvedThreads=@($Projection.UnresolvedThreads)+@([ordered]@{ThreadId=$proposalId;Description=[string]$d.Description;Status='Open';SourceEventIds=$sources;CreatedAtUtc=$at})}
        'ResolveUnresolvedThread' {foreach($thread in @($Projection.UnresolvedThreads)){if([string]$thread.ThreadId -ceq [string]$d.ThreadId){$thread.Status='Resolved';$thread.ResolvedAtUtc=$at;$thread.ResolutionSourceEventIds=$sources}}}
        'RecordFact' {$Projection.Facts=@($Projection.Facts)+@([ordered]@{FactId=$proposalId;FactText=[string]$d.FactText;Status='UserConfirmed';SourceEventIds=$sources;RecordedAtUtc=$at})}
        default {throw ('Unsupported committed state change: '+$op)}
    }
    foreach($collectionName in @('PendingProposals')){
        $items=@($Projection[$collectionName])
        for($i=0;$i -lt $items.Count;$i++){if([string]$items[$i].ProposalId -ceq $proposalId){$items[$i].Status='Committed';$items[$i].UpdatedAtUtc=$at}}
        $Projection[$collectionName]=$items
    }
}
function Get-Qwen36RpgCampaignProjection {
    param([string]$CampaignId,[string]$MetadataPath,[string]$EventsPath)
    $metadata=Get-Content -LiteralPath $MetadataPath -Raw -Encoding UTF8|ConvertFrom-Json
    if([int]$metadata.SchemaVersion -ne 1 -or [string]$metadata.CampaignId -cne $CampaignId){throw 'RPG campaign metadata identity/schema mismatch.'}
    $events=@(Read-Qwen36EventLog -Path $EventsPath)
    if($events.Count -lt 1 -or [string]$events[0].EventType -cne 'CampaignCreated'){throw 'RPG ledger is missing its campaign creation event.'}
    if($events.Count -gt 1 -and [string]$events[1].EventType -cne 'ContinuityFactRecorded'){throw 'RPG ledger is missing its accepted continuity seed event.'}
    $p=New-Qwen36RpgProjection -CampaignId $CampaignId -Name ([string]$metadata.CampaignName) -ConversationId ([string]$metadata.ConversationId) -ContextTokens ([int]$metadata.ContextTokens) -ContextProfileId ([string]$metadata.ContextProfileId)
    $p.CreatedAtUtc=[string]$metadata.CreatedAtUtc
    foreach($e in $events){
        $d=$e.Data
        switch([string]$e.EventType){
            'ContinuityFactRecorded' {
                $p.Facts=@($p.Facts)+@([ordered]@{FactId=[string]$d.FactId;FactText=[string]$d.FactText;Status='Established';SourceEventIds=@([string]$e.EventId);InWorldTimeStatus='Unknown'})
                $amount=[decimal]$d.Amount
                $p.Credits.NetRecordedMovement=[decimal]$p.Credits.NetRecordedMovement-$amount
                $p.Credits.Transactions=@($p.Credits.Transactions)+@([ordered]@{TransactionId=[string]$d.FactId;Type='Debit';Amount=$amount;Currency='credits';Payer='Dalen';Payee='UnknownMealProvider';Reason='Meal with Mara and Sella';SourceEventIds=@([string]$e.EventId);RecordedAtUtc=[string]$e.AtUtc;BalanceAfterStatus='Unknown';BalanceAfter=$null})
                foreach($npc in @('Mara','Sella')){$p.NpcKnowledge[$npc]=@([ordered]@{KnowledgeId=('seed-meal-attendance-'+$npc.ToLowerInvariant());Statement='Participated in the Ord Mantell meal with Dalen.';KnowledgeKind='DirectParticipant';Status='Established';SourceEventIds=@([string]$e.EventId)})}
            }
            'CampaignStatusChanged' {$p.Status=[string]$d.Status}
            'CampaignTurnCompleted' {
                $turn=[ordered]@{
                    TurnId=[string]$d.TurnId
                    TurnNumber=[int]$d.TurnNumber
                    PlayerText=[string]$d.PlayerText
                    Narration=[string]$d.Narration
                    AssistantJson=[string]$d.AssistantJson
                    RequestId=[string]$d.RequestId
                    ContextPacketSha256=[string]$d.ContextPacketSha256
                    InputTokens=[int](Get-Qwen36RpgField $d 'InputTokens' 0)
                    ActualPromptTokens=[int](Get-Qwen36RpgField $d 'ActualPromptTokens' 0)
                    OutputTokens=(Get-Qwen36RpgField $d 'OutputTokens' $null)
                    ActualCompletionTokensReported=[bool](Get-Qwen36RpgField $d 'ActualCompletionTokensReported' ($null -ne (Get-Qwen36RpgField $d 'OutputTokens' $null)))
                    ActualCompletionTokens=(Get-Qwen36RpgField $d 'ActualCompletionTokens' (Get-Qwen36RpgField $d 'OutputTokens' $null))
                    ContextTokens=[int](Get-Qwen36RpgField $d 'ContextTokens' 0)
                    ContextProfileId=[string](Get-Qwen36RpgField $d 'ContextProfileId' '')
                    ContextBudget=(Get-Qwen36RpgField $d 'ContextBudget' $null)
                    ContextPacketVersion=[int](Get-Qwen36RpgField $d 'ContextPacketVersion' 1)
                    IncludedSourceEventIds=@(Get-Qwen36RpgField $d 'IncludedSourceEventIds' @())
                    ReferencedStateSourceEventIds=@(Get-Qwen36RpgField $d 'ReferencedStateSourceEventIds' @())
                    RecentSourceWindowEventIds=@(Get-Qwen36RpgField $d 'RecentSourceWindowEventIds' @())
                    ExcludedSourceEventIds=@(Get-Qwen36RpgField $d 'ExcludedSourceEventIds' @())
                    ExcludedReason=[string](Get-Qwen36RpgField $d 'ExcludedReason' '')
                    SourceEventIds=@([string]$d.PlayerTurnEventId)
                    AtUtc=[string]$e.AtUtc
                }
                $p.TurnNumber=[Math]::Max([int]$p.TurnNumber,[int]$turn.TurnNumber);$p.RecentTurns=@($p.RecentTurns)+@($turn)
                if($p.RecentTurns.Count -gt 8){$p.RecentTurns=@($p.RecentTurns[($p.RecentTurns.Count-8)..($p.RecentTurns.Count-1)])}
                $p.Status='Active'
            }
            'CampaignTurnRejected' {$p.UpdatedAtUtc=[string]$e.AtUtc}
            'CampaignTurnOutcomeUnknown' {$p.Status='OutcomeUnknown'}
            'StateProposalStored' {$p.PendingProposals=@($p.PendingProposals)+@($d.Proposal)}
            'StateProposalCommitted' {Add-Qwen36RpgProjectionCommittedChange -Projection $p -Event $e}
            'StateProposalRejected' {
                $proposalId=[string]$d.ProposalId
                for($i=0;$i -lt $p.PendingProposals.Count;$i++){if([string]$p.PendingProposals[$i].ProposalId -ceq $proposalId){$p.PendingProposals[$i].Status='Rejected';$p.PendingProposals[$i].StatusReason=[string]$d.Reason}}
            }
        }
        $p.LastEventSequence=[int]$e.Sequence;$p.LastEventSha256=[string]$e.EventSha256;$p.UpdatedAtUtc=[string]$e.AtUtc
    }
    [pscustomobject]@{Metadata=$metadata;Projection=$p;Events=$events}
}
function Write-Qwen36RpgCampaignEvent {
    param([string]$CampaignId,[string]$EventType,$Data,[string]$OperationId='',[string]$BasePath='')
    $paths=Get-Qwen36RpgCampaignPaths -CampaignId $CampaignId -BasePath $BasePath
    if(-not(Test-Path -LiteralPath $paths.MetadataPath -PathType Leaf)){throw 'Cannot append to a missing RPG campaign.'}
    $mutex=New-Object System.Threading.Mutex($false,('Local\LocalAI.Baseline.RPG.Campaign.'+$CampaignId))
    $held=$false
    try{
        try{$held=$mutex.WaitOne(15000)}catch [System.Threading.AbandonedMutexException]{$held=$true}
        if(-not $held){throw 'Timed out waiting for campaign event-ledger mutex.'}
        $payload=[ordered]@{}
        if($Data -is [System.Collections.IDictionary]){foreach($k in $Data.Keys){$payload[[string]$k]=$Data[$k]}}else{foreach($prop in $Data.PSObject.Properties){$payload[[string]$prop.Name]=$prop.Value}}
        if(-not [string]::IsNullOrWhiteSpace($OperationId)){
            $payload.OperationId=$OperationId
            $hash=Get-Qwen36Sha256Text -Text (ConvertTo-Qwen36CompactJson -Value $payload)
            $matches=@(Read-Qwen36EventLog -Path $paths.EventsPath|Where-Object{[string](Get-Qwen36RpgField $_.Data 'OperationId' '') -ceq $OperationId})
            if($matches.Count -gt 0){
                $prior=$matches[0];$priorData=[ordered]@{}
                foreach($k in $prior.Data.PSObject.Properties){if($k.Name -cne 'OperationPayloadSha256'){$priorData[$k.Name]=$k.Value}}
                if([string]$prior.EventType -cne $EventType -or (Get-Qwen36Sha256Text -Text (ConvertTo-Qwen36CompactJson -Value $priorData)) -cne $hash){throw ('OperationId reused with different campaign data: '+$OperationId)}
                return $prior
            }
            $payload.OperationPayloadSha256=$hash
        }
        $event=Write-Qwen36AppendOnlyEvent -Path $paths.EventsPath -EventType $EventType -Data $payload
        $rebuilt=Get-Qwen36RpgCampaignProjection -CampaignId $CampaignId -MetadataPath $paths.MetadataPath -EventsPath $paths.EventsPath
        Write-Qwen36AtomicJson -Path $paths.ProjectionPath -Value $rebuilt.Projection
        return $event
    }finally{if($held){try{$mutex.ReleaseMutex()}catch{}};$mutex.Dispose()}
}
function New-Qwen36RpgCampaign {
    param([string]$CampaignName,[string]$ConversationId,[int]$ContextTokens,[string]$BasePath='')
    if([string]::IsNullOrWhiteSpace($CampaignName)){throw 'Campaign name cannot be blank.'}
    $profile=Get-Qwen36ContextProfile -ContextTokens $ContextTokens
    $id=[Guid]::NewGuid().ToString('N');$paths=Get-Qwen36RpgCampaignPaths -CampaignId $id -BasePath $BasePath
    New-Item -ItemType Directory -Path $paths.Directory -Force|Out-Null
    $now=[DateTime]::UtcNow.ToString('o')
    $meta=[pscustomobject]@{SchemaVersion=1;CampaignId=$id;CampaignName=$CampaignName;Status='Active';ConversationId=$ConversationId;ModelId='Qwen3.6-35B-A3B-UD-Q2_K_XL';RuntimeId='RustingStrata-1.8.9-Vulkan';ContextTokens=$ContextTokens;ContextProfileId=[string]$profile.Id;CreatedAtUtc=$now}
    Write-Qwen36AtomicJson -Path $paths.MetadataPath -Value $meta
    [void](Write-Qwen36RpgCampaignEvent -CampaignId $id -EventType 'CampaignCreated' -Data ([ordered]@{CampaignName=$CampaignName;ConversationId=$ConversationId;ContextTokens=$ContextTokens;ContextProfileId=$profile.Id}) -OperationId ('campaign-created-'+$id) -BasePath $BasePath)
    [void](Write-Qwen36RpgCampaignEvent -CampaignId $id -EventType 'ContinuityFactRecorded' -Data ([ordered]@{FactId='seed-ord-mantell-meal-9-credits';FactText='Dalen paid 9 credits for a meal on Ord Mantell with Mara and Sella.';Amount=9;HistoricalLocation='Ord Mantell';Participants=@('Mara','Sella');InWorldTimeStatus='Unknown';CurrentLocationEffect='None';CurrentBalanceEffect='Unknown';SourceLabel='Accepted baseline project continuity seed'}) -OperationId 'seed-ord-mantell-meal-9-credits' -BasePath $BasePath)
    Get-Qwen36RpgCampaign -CampaignId $id -BasePath $BasePath
}
function Save-Qwen36RpgCampaignProjection {
    param([string]$CampaignId,[string]$BasePath='')
    $paths=Get-Qwen36RpgCampaignPaths -CampaignId $CampaignId -BasePath $BasePath
    $rebuilt=Get-Qwen36RpgCampaignProjection -CampaignId $CampaignId -MetadataPath $paths.MetadataPath -EventsPath $paths.EventsPath
    Write-Qwen36AtomicJson -Path $paths.ProjectionPath -Value $rebuilt.Projection
    return $rebuilt.Projection
}
function Get-Qwen36RpgCampaign {
    param([string]$CampaignId,[string]$BasePath='')
    $paths=Get-Qwen36RpgCampaignPaths -CampaignId $CampaignId -BasePath $BasePath
    if(-not(Test-Path -LiteralPath $paths.MetadataPath -PathType Leaf)){throw ('RPG campaign not found: '+$CampaignId)}
    $rebuilt=Get-Qwen36RpgCampaignProjection -CampaignId $CampaignId -MetadataPath $paths.MetadataPath -EventsPath $paths.EventsPath
    $freshness='Missing'
    if(Test-Path -LiteralPath $paths.ProjectionPath -PathType Leaf){
        try{$saved=Get-Content -LiteralPath $paths.ProjectionPath -Raw -Encoding UTF8|ConvertFrom-Json;if([int]$saved.LastEventSequence -eq [int]$rebuilt.Projection.LastEventSequence -and [string]$saved.LastEventSha256 -ceq [string]$rebuilt.Projection.LastEventSha256){$freshness='Fresh'}else{$freshness='StaleRebuildable'}}catch{$freshness='CorruptRebuildable'}
    }
    [pscustomobject]@{Metadata=$rebuilt.Metadata;Projection=$rebuilt.Projection;Events=$rebuilt.Events;ProjectionFreshness=$freshness;Paths=$paths}
}
function Get-Qwen36RpgCampaignList {
    param([string]$BasePath='')
    $root=Get-Qwen36RpgCampaignRoot -BasePath $BasePath
    if(-not(Test-Path -LiteralPath $root -PathType Container)){return @()}
    $items=New-Object System.Collections.ArrayList
    foreach($dir in @(Get-ChildItem -LiteralPath $root -Directory|Sort-Object LastWriteTimeUtc -Descending)){
        try{$c=Get-Qwen36RpgCampaign -CampaignId $dir.Name -BasePath $BasePath;[void]$items.Add([pscustomobject]@{CampaignId=$dir.Name;CampaignName=[string]$c.Metadata.CampaignName;Status=[string]$c.Projection.Status;TurnNumber=[int]$c.Projection.TurnNumber;ContextTokens=[int]$c.Metadata.ContextTokens;ProjectionFreshness=$c.ProjectionFreshness})}
        catch{[void]$items.Add([pscustomobject]@{CampaignId=$dir.Name;CampaignName='';Status='Corrupt';TurnNumber=0;ContextTokens=$null;ProjectionFreshness='Corrupt'})}
    }
    @($items.ToArray())
}

function Resolve-Qwen36RpgCampaignAbandonedLease {
    param([Parameter(Mandatory=$true)][string]$ConversationId,[Parameter(Mandatory=$true)][string]$RequestId,[Parameter(Mandatory=$true)]$Lease,[string]$BasePath='')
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
        if([int]$metadata.SchemaVersion -ne 1 -or [string]$metadata.CampaignId -cne [string]$directory.Name){
            throw ('Cannot prove RPG campaign linkage because campaign metadata identity is invalid: '+$directory.Name)
        }
        if([string]$metadata.ConversationId -ceq $ConversationId){[void]$matches.Add([string]$directory.Name)}
    }
    if($matches.Count -eq 0){return [pscustomobject]@{Status='NoLinkedCampaign';CampaignId='';RequestId=$RequestId}}
    if($matches.Count -ne 1){throw ('ConversationId maps to '+$matches.Count+' RPG campaigns; campaign outcome is ambiguous.')}
    $campaignId=[string]$matches[0]
    $campaign=Get-Qwen36RpgCampaign -CampaignId $campaignId -BasePath $BasePath
    if([string]$campaign.Metadata.ConversationId -cne $ConversationId){throw 'RPG campaign ConversationId changed during abandoned-lease reconciliation.'}
    $links=@($campaign.Events|Where-Object{
        $_.EventType -eq 'CampaignTurnRequestLinked' -and [string]$_.Data.RequestId -ceq $RequestId
    })
    if($links.Count -eq 0){
        return [pscustomobject]@{Status='NoExactTurnLink';CampaignId=$campaignId;RequestId=$RequestId}
    }
    if($links.Count -ne 1){throw 'RPG campaign has duplicate RequestId-to-turn link records; campaign outcome is ambiguous.'}
    $link=$links[0].Data
    $turnId=[string]$link.TurnId
    $playerTurnEventId=[string]$link.PlayerTurnEventId
    if([string]$link.ConversationId -cne $ConversationId -or
       [string]::IsNullOrWhiteSpace($turnId) -or
       [string]::IsNullOrWhiteSpace($playerTurnEventId)){
        throw 'RPG turn link does not contain an exact ConversationId, TurnId and PlayerTurnEventId.'
    }
    $playerEvents=@($campaign.Events|Where-Object{
        [string]$_.EventId -ceq $playerTurnEventId -and $_.EventType -eq 'PlayerTurnPrepared' -and [string]$_.Data.TurnId -ceq $turnId
    })
    if($playerEvents.Count -ne 1){throw 'RPG turn link does not resolve to exactly one matching PlayerTurnPrepared event.'}
    $unknown=@($campaign.Events|Where-Object{
        $_.EventType -eq 'CampaignTurnOutcomeUnknown' -and [string]$_.Data.RequestId -ceq $RequestId
    })
    if($unknown.Count -gt 0){
        foreach($event in $unknown){
            if([string]$event.Data.TurnId -cne $turnId -or [string]$event.Data.PlayerTurnEventId -cne $playerTurnEventId){
                throw 'Existing CampaignTurnOutcomeUnknown record conflicts with the exact RequestId-to-turn link.'
            }
        }
        return [pscustomobject]@{Status='AlreadyOutcomeUnknown';CampaignId=$campaignId;TurnId=$turnId;PlayerTurnEventId=$playerTurnEventId;RequestId=$RequestId}
    }
    $completed=@($campaign.Events|Where-Object{
        $_.EventType -eq 'CampaignTurnCompleted' -and [string]$_.Data.RequestId -ceq $RequestId
    })
    $rejected=@($campaign.Events|Where-Object{
        $_.EventType -eq 'CampaignTurnRejected' -and [string]$_.Data.TurnId -ceq $turnId
    })
    if($completed.Count -gt 0 -or $rejected.Count -gt 0){
        throw 'RPG campaign already contains a completed or rejected record for the linked turn; unknown-outcome recovery would conflict.'
    }
    [void](Write-Qwen36RpgCampaignEvent -CampaignId $campaignId -EventType 'CampaignTurnOutcomeUnknown' -Data ([ordered]@{
        TurnId=$turnId
        PlayerTurnEventId=$playerTurnEventId
        RequestId=$RequestId
        ConversationId=$ConversationId
        LeaseId=[string]$Lease.LeaseId
        DispatchId=[string]$Lease.DispatchId
        OwnerPid=[int]$Lease.OwnerPid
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
    if([string]$conversation.Metadata.LastRequestId -cne $RequestId -or [string]$conversation.Metadata.Status -cne 'Active'){
        throw 'Conversation metadata does not identify the exact acknowledged RequestId as Active; campaign acknowledgement is not applied.'
    }
    # This helper is a release boundary in its own right. The shared validator
    # permits ordinary Active-only and Pending -> Active histories, so require
    # the exact unknown-outcome transition before campaign reactivation.
    $statusHistory=Get-Qwen36ConversationRequestStatusHistory -Conversation $conversation -RequestId $RequestId
    $pendingEvents=@($statusHistory.RequestPendingEvents)
    $outcomeUnknownEvents=@($statusHistory.Events|Where-Object{[string]$_.Data.Status -ceq 'OutcomeUnknown'})
    $activeEvents=@($statusHistory.ActiveEvents)
    if($statusHistory.Events.Count -ne 3 -or $pendingEvents.Count -ne 1 -or
       $outcomeUnknownEvents.Count -ne 1 -or $activeEvents.Count -ne 1 -or
       [int]$pendingEvents[0].Sequence -ge [int]$outcomeUnknownEvents[0].Sequence -or
       [int]$outcomeUnknownEvents[0].Sequence -ge [int]$activeEvents[0].Sequence){
        throw 'Campaign reactivation requires exactly one RequestPending, one OutcomeUnknown, and one Active status event in order, with a valid no-retry acknowledgement between OutcomeUnknown and Active.'
    }
    $links=@($campaign.Events|Where-Object{
        $_.EventType -eq 'CampaignTurnRequestLinked' -and [string]$_.Data.RequestId -ceq $RequestId -and [string]$_.Data.ConversationId -ceq $ConversationId
    })
    if($links.Count -eq 0){return [pscustomobject]@{Status='NoExactTurnLink';CampaignId=$campaignId;RequestId=$RequestId}}
    if($links.Count -ne 1){throw 'RPG campaign request link is ambiguous during no-retry acknowledgement.'}
    $link=$links[0].Data
    $turnId=[string]$link.TurnId
    $playerTurnEventId=[string]$link.PlayerTurnEventId
    if([string]::IsNullOrWhiteSpace($turnId) -or [string]::IsNullOrWhiteSpace($playerTurnEventId)){throw 'RPG campaign request link lacks TurnId or PlayerTurnEventId.'}
    $playerEvents=@($campaign.Events|Where-Object{
        [string]$_.EventId -ceq $playerTurnEventId -and $_.EventType -eq 'PlayerTurnPrepared' -and [string]$_.Data.TurnId -ceq $turnId
    })
    if($playerEvents.Count -ne 1){throw 'RPG campaign no-retry link does not resolve to exactly one matching PlayerTurnPrepared event.'}
    $unknown=@($campaign.Events|Where-Object{
        $_.EventType -eq 'CampaignTurnOutcomeUnknown' -and [string]$_.Data.RequestId -ceq $RequestId
    })
    if($unknown.Count -eq 0){return [pscustomobject]@{Status='NoUnknownCampaignTurn';CampaignId=$campaignId;RequestId=$RequestId}}
    if($unknown.Count -ne 1 -or
       [string]$unknown[0].Data.TurnId -cne $turnId -or
       [string]$unknown[0].Data.PlayerTurnEventId -cne $playerTurnEventId){
        throw 'Campaign unknown-outcome record does not match the exact acknowledged RequestId-to-turn link.'
    }
    if([string]$campaign.Projection.Status -eq 'Active'){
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

function Store-Qwen36RpgStateProposal {
    param([string]$CampaignId,$Proposal,[string]$BasePath='')
    $c=Get-Qwen36RpgCampaign -CampaignId $CampaignId -BasePath $BasePath
    $v=Test-Qwen36RpgStateProposal -Proposal $Proposal -Events $c.Events -Projection $c.Projection
    $id=[Guid]::NewGuid().ToString('N')
    $record=[ordered]@{ProposalId=$id;Operation=$v.Operation;Data=$v.Data;SourceEventIds=$v.SourceEventIds;EvidenceQuote=$v.EvidenceQuote;Status=$(if($v.Valid){'PendingConfirmation'}else{'Invalid'});RequiresUserConfirmation=$true;ValidationErrors=@($v.Errors);CreatedAtUtc=[DateTime]::UtcNow.ToString('o');UpdatedAtUtc=[DateTime]::UtcNow.ToString('o');StatusReason=''}
    [void](Write-Qwen36RpgCampaignEvent -CampaignId $CampaignId -EventType 'StateProposalStored' -Data ([ordered]@{Proposal=$record}) -OperationId ('proposal-stored-'+$id) -BasePath $BasePath)
    [pscustomobject]$record
}
function Confirm-Qwen36RpgStateProposal {
    param([string]$CampaignId,[string]$ProposalId,[string]$Confirmation,[string]$BasePath='')
    if($Confirmation -cne 'CONFIRM'){throw 'Type exactly CONFIRM to apply this proposal.'}
    $c=Get-Qwen36RpgCampaign -CampaignId $CampaignId -BasePath $BasePath
    $matches=@($c.Projection.PendingProposals|Where-Object{[string]$_.ProposalId -ceq $ProposalId -and [string]$_.Status -eq 'PendingConfirmation'})
    if($matches.Count -ne 1){throw 'No valid pending proposal with that ID exists.'}
    $p=$matches[0];$v=Test-Qwen36RpgStateProposal -Proposal ([ordered]@{Operation=$p.Operation;Data=$p.Data;SourceEventIds=$p.SourceEventIds;EvidenceQuote=$p.EvidenceQuote}) -Events $c.Events -Projection $c.Projection
    if(-not $v.Valid){throw ('Proposal no longer passes deterministic validation: '+(@($v.Errors)-join '; '))}
    [void](Write-Qwen36RpgCampaignEvent -CampaignId $CampaignId -EventType 'StateProposalCommitted' -Data ([ordered]@{ProposalId=$ProposalId;Proposal=$p;ConfirmedAtUtc=[DateTime]::UtcNow.ToString('o');ConfirmedBy='User'}) -OperationId ('proposal-committed-'+$ProposalId) -BasePath $BasePath)
    Get-Qwen36RpgCampaign -CampaignId $CampaignId -BasePath $BasePath
}
function Reject-Qwen36RpgStateProposal {
    param([string]$CampaignId,[string]$ProposalId,[string]$Reason='Rejected by user.',[string]$BasePath='')
    [void](Write-Qwen36RpgCampaignEvent -CampaignId $CampaignId -EventType 'StateProposalRejected' -Data ([ordered]@{ProposalId=$ProposalId;Reason=$Reason;RejectedAtUtc=[DateTime]::UtcNow.ToString('o')}) -OperationId ('proposal-rejected-'+$ProposalId) -BasePath $BasePath)
    Get-Qwen36RpgCampaign -CampaignId $CampaignId -BasePath $BasePath
}
