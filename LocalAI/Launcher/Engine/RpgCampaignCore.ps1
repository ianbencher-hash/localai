Set-StrictMode -Version 2.0

function Get-LocalAIRpgDataRoot {
    param([string]$BasePath = '')
    if ([string]::IsNullOrWhiteSpace($BasePath)) {
        if ([string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) {
            throw 'LOCALAPPDATA is unavailable; the conversation store cannot choose a safe user-data location.'
        }
        $BasePath = Join-Path $env:LOCALAPPDATA 'LocalAI\Baseline'
    }
    return [System.IO.Path]::GetFullPath($BasePath)
}
function ConvertTo-LocalAIRpgCompactJson {
    param([Parameter(Mandatory=$true)][AllowEmptyCollection()]$Value)
    return ConvertTo-Json -InputObject $Value -Depth 40 -Compress
}
function Get-LocalAIRpgSha256Bytes {
    param([Parameter(Mandatory=$true)][byte[]]$Bytes)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash($Bytes))).Replace('-','').ToLowerInvariant() }
    finally { $sha.Dispose() }
}
function Get-LocalAIRpgSha256Text {
    param([Parameter(Mandatory=$true)][string]$Text)
    $encoding = New-Object System.Text.UTF8Encoding($false)
    return Get-LocalAIRpgSha256Bytes -Bytes $encoding.GetBytes($Text)
}
function Write-LocalAIRpgAtomicJson {
    param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)]$Value)
    $directory = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $directory -PathType Container)) { New-Item -ItemType Directory -Path $directory -Force | Out-Null }
    $nonce=[Guid]::NewGuid().ToString('N')
    $temporary = Join-Path $directory ('.' + [IO.Path]::GetFileName($Path) + '.' + $nonce + '.tmp')
    $backup = Join-Path $directory ('.' + [IO.Path]::GetFileName($Path) + '.' + $nonce + '.bak')
    $encoding = New-Object System.Text.UTF8Encoding($false)
    $bytes = $encoding.GetBytes((ConvertTo-LocalAIRpgCompactJson -Value $Value))
    $replacementSucceeded=$false
    try {
        [IO.File]::WriteAllBytes($temporary,$bytes)
        if (Test-Path -LiteralPath $Path -PathType Leaf) { [IO.File]::Replace($temporary,$Path,$backup) }
        else { [IO.File]::Move($temporary,$Path) }
        $readBack = [IO.File]::ReadAllBytes($Path)
        if ((Get-LocalAIRpgSha256Bytes -Bytes $readBack) -ne (Get-LocalAIRpgSha256Bytes -Bytes $bytes)) { throw ('Atomic JSON readback hash mismatch: ' + $Path) }
        $replacementSucceeded=$true
    } finally {
        if (Test-Path -LiteralPath $temporary -PathType Leaf) { Remove-Item -LiteralPath $temporary -Force -ErrorAction SilentlyContinue }
        if ($replacementSucceeded -and (Test-Path -LiteralPath $backup -PathType Leaf)) { Remove-Item -LiteralPath $backup -Force -ErrorAction SilentlyContinue }
    }
}
function Get-LocalAIRpgEventBaseRecord {
    param([Parameter(Mandatory=$true)]$Record)
    return [ordered]@{
        SchemaVersion=[int]$Record.SchemaVersion;Sequence=[int]$Record.Sequence;EventId=[string]$Record.EventId
        AtUtc=[string]$Record.AtUtc;EventType=[string]$Record.EventType;Data=$Record.Data
        PreviousEventSha256=[string]$Record.PreviousEventSha256
    }
}
function Read-LocalAIRpgEventLog {
    param([Parameter(Mandatory=$true)][string]$Path)
    $records = New-Object System.Collections.ArrayList
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return @() }
    $lines = [IO.File]::ReadAllLines($Path,[Text.Encoding]::UTF8)
    $expectedSequence = 1; $previousHash = ''
    foreach ($line in $lines) {
        if ([string]::IsNullOrWhiteSpace($line)) { throw ('Blank event record in append-only journal: ' + $Path) }
        try { $record = ConvertFrom-Json -InputObject $line -ErrorAction Stop }
        catch { throw ('Malformed event JSON in {0}: {1}' -f $Path,$_.Exception.Message) }
        if ([int]$record.SchemaVersion -ne 1 -or [int]$record.Sequence -ne $expectedSequence) { throw ('Event schema or sequence gap in append-only journal: ' + $Path) }
        if ([string]$record.PreviousEventSha256 -cne $previousHash) { throw ('Event hash-chain predecessor mismatch in append-only journal: ' + $Path) }
        $base = Get-LocalAIRpgEventBaseRecord -Record $record
        $computed = Get-LocalAIRpgSha256Text -Text (ConvertTo-LocalAIRpgCompactJson -Value $base)
        if ([string]$record.EventSha256 -cne $computed) { throw ('Event SHA-256 mismatch in append-only journal: ' + $Path) }
        [void]$records.Add($record);$previousHash=$computed;$expectedSequence++
    }
    return @($records.ToArray())
}
function Write-LocalAIRpgAppendOnlyEvent {
    param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)][string]$EventType,[Parameter(Mandatory=$true)]$Data)
    $directory = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $directory -PathType Container)) { New-Item -ItemType Directory -Path $directory -Force | Out-Null }
    $existing = @(Read-LocalAIRpgEventLog -Path $Path);$sequence=$existing.Count+1;$previousHash=''
    if ($existing.Count -gt 0) { $previousHash=[string]$existing[$existing.Count-1].EventSha256 }
    $base = [ordered]@{SchemaVersion=1;Sequence=$sequence;EventId=[Guid]::NewGuid().ToString('N');AtUtc=[DateTime]::UtcNow.ToString('o');EventType=$EventType;Data=$Data;PreviousEventSha256=$previousHash}
    $hash=Get-LocalAIRpgSha256Text -Text (ConvertTo-LocalAIRpgCompactJson -Value $base)
    $record=[ordered]@{};foreach($key in $base.Keys){$record[$key]=$base[$key]};$record.EventSha256=$hash
    $line=(ConvertTo-LocalAIRpgCompactJson -Value $record)+[Environment]::NewLine
    $encoding=New-Object System.Text.UTF8Encoding($false);$bytes=$encoding.GetBytes($line);$stream=$null
    try {$stream=[IO.File]::Open($Path,[IO.FileMode]::Append,[IO.FileAccess]::Write,[IO.FileShare]::Read);$stream.Write($bytes,0,$bytes.Length);$stream.Flush($true)}
    finally {if($null -ne $stream){$stream.Dispose()}}
    return [pscustomobject]$record
}
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'

function Get-LocalAIRpgField {
    param([Parameter(Mandatory=$true)]$Object,[Parameter(Mandatory=$true)][string]$Name,$Default=$null)
    if($null -eq $Object){return $Default}
    if($Object -is [System.Collections.IDictionary]){if($Object.Contains($Name)){return $Object[$Name]};return $Default}
    $p=$Object.PSObject.Properties[$Name]
    if($null -ne $p){return $p.Value}
    return $Default
}
function Get-LocalAIRpgFieldState {
    param($Object,[Parameter(Mandatory=$true)][string]$Name)
    $exists=$false
    $value=$null
    if($null -ne $Object){
        if($Object -is [System.Collections.IDictionary]){
            if($Object.Contains($Name)){$exists=$true;$value=$Object[$Name]}
        }else{
            $property=$Object.PSObject.Properties[$Name]
            if($null -ne $property){$exists=$true;$value=$property.Value}
        }
    }
    return [pscustomobject]@{Exists=$exists;Value=$value}
}
function Test-LocalAIRpgCollectionValue {
    param($Value)
    if($null -eq $Value -or $Value -is [string] -or $Value -is [System.Collections.IDictionary]){return $false}
    return [bool]($Value -is [System.Collections.IList])
}
function Get-LocalAIRpgCollectionField {
    param($Object,[Parameter(Mandatory=$true)][string]$Name,[switch]$AllowEmpty)
    $field=Get-LocalAIRpgFieldState -Object $Object -Name $Name
    if(-not $field.Exists){throw ('Collection field is missing: '+$Name)}
    if($null -eq $field.Value){throw ('Collection field is explicitly null: '+$Name)}
    if(-not (Test-LocalAIRpgCollectionValue -Value $field.Value)){throw ('Collection field must be an array or IList: '+$Name)}
    if(-not $AllowEmpty -and $field.Value.Count -lt 1){throw ('Collection field must contain at least one item: '+$Name)}
    return $field
}
function Get-LocalAIRpgProposalSourceEventIdsField {
    param($Proposal)
    $field=Get-LocalAIRpgFieldState -Object $Proposal -Name 'SourceEventIds'
    if(-not $field.Exists){$field=Get-LocalAIRpgFieldState -Object $Proposal -Name 'source_event_ids'}
    return $field
}
function Test-LocalAIRpgHasField {
    param($Object,[string]$Name)
    if($null -eq $Object){return $false}
    if($Object -is [System.Collections.IDictionary]){return [bool]$Object.Contains($Name)}
    return ($null -ne $Object.PSObject.Properties[$Name])
}

function Get-LocalAIRpgUnresolvedThreadTarget {
    param([Parameter(Mandatory=$true)]$Projection,[Parameter(Mandatory=$true)][string]$ThreadId)
    if([string]::IsNullOrWhiteSpace($ThreadId)){throw 'ResolveUnresolvedThread ThreadId is required.'}
    $threadsField=Get-LocalAIRpgCollectionField -Object $Projection -Name 'UnresolvedThreads' -AllowEmpty
    $matchingThreadRecords=New-Object System.Collections.ArrayList
    foreach($thread in $threadsField.Value){
        if($null -eq $thread -or $thread -isnot [System.Collections.Specialized.OrderedDictionary]){
            throw 'UnresolvedThreads entries must use the canonical ordered-dictionary record shape.'
        }
        if(-not $thread.Contains('ThreadId') -or [string]::IsNullOrWhiteSpace([string]$thread['ThreadId'])){
            throw 'UnresolvedThreads record is missing its canonical ThreadId.'
        }
        if(-not $thread.Contains('Status')){
            throw ('UnresolvedThreads record is missing Status: '+[string]$thread['ThreadId'])
        }
        if([string]$thread['ThreadId'] -ceq $ThreadId){[void]$matchingThreadRecords.Add($thread)}
    }
    if($matchingThreadRecords.Count -ne 1){
        throw ('ResolveUnresolvedThread must match exactly one total record for ThreadId '+$ThreadId+'; matches='+[string]$matchingThreadRecords.Count)
    }
    $target=$matchingThreadRecords[0]
    if([string]$target['Status'] -cne 'Open'){
        throw ('ResolveUnresolvedThread target is not Open: '+$ThreadId)
    }
    return $target
}
function ConvertTo-LocalAIRpgDecimal {
    param([Parameter(Mandatory=$true)]$Value,[Parameter(Mandatory=$true)][string]$FieldName)
    if($null -eq $Value){throw ($FieldName+' is required.')}
    $text=''
    if($Value -is [System.IFormattable]){$text=$Value.ToString($null,[System.Globalization.CultureInfo]::InvariantCulture)}else{$text=[string]$Value}
    $styles=[System.Globalization.NumberStyles]::AllowLeadingWhite -bor [System.Globalization.NumberStyles]::AllowTrailingWhite -bor [System.Globalization.NumberStyles]::AllowLeadingSign -bor [System.Globalization.NumberStyles]::AllowDecimalPoint
    $parsed=[decimal]0
    if(-not [decimal]::TryParse($text,$styles,[System.Globalization.CultureInfo]::InvariantCulture,[ref]$parsed)){throw ($FieldName+' must be a valid invariant-culture decimal.')}
    return $parsed
}
function Get-LocalAIRpgCampaignRoot {
    param([string]$BasePath='')
    Join-Path (Get-LocalAIRpgDataRoot -BasePath $BasePath) 'Campaigns'
}
function Get-LocalAIRpgCampaignPaths {
    param([Parameter(Mandatory=$true)][string]$CampaignId,[string]$BasePath='')
    if($CampaignId -notmatch '^[0-9a-fA-F]{32}$'){throw 'RPG campaign ID is malformed.'}
    $dir=Join-Path (Get-LocalAIRpgCampaignRoot -BasePath $BasePath) $CampaignId
    [pscustomobject]@{Directory=$dir;MetadataPath=(Join-Path $dir 'campaign.json');EventsPath=(Join-Path $dir 'events.jsonl');ProjectionPath=(Join-Path $dir 'projection.json');ExecutionPath=(Join-Path $dir 'execution.jsonl')}
}
function New-LocalAIRpgProjection {
    param([string]$CampaignId,[string]$Name='',[string]$ConversationId='')
    [ordered]@{
        SchemaVersion=1;CampaignId=$CampaignId;CampaignName=$Name;Status='Active';ConversationId=$ConversationId
        TurnNumber=0;CreatedAtUtc='';UpdatedAtUtc=''
        ChronologyStatus='Unknown';Chronology=@();CurrentInWorldTime=[ordered]@{Status='Unknown';Value=$null;SourceEventIds=@()}
        CurrentLocation=[ordered]@{Status='Unknown';Value=$null;SourceEventIds=@()}
        CharacterPositionStatus='Unknown';CharacterPositions=@()
        Credits=[ordered]@{BalanceStatus='Unknown';Balance=$null;BalanceSourceEventIds=@();NetRecordedMovement=[decimal]0;Transactions=@()}
        InventoryStatus='Unknown';Inventory=@()
        RelationshipStatus='Unknown';Relationships=@();NpcKnowledge=@{};Facts=@();UnresolvedThreads=@();RecentTurns=@()
        PendingProposals=@();LastEventSequence=0;LastEventSha256=''
    }
}
function Get-LocalAIRpgSourceText {
    param($Event)
    $parts=New-Object System.Collections.ArrayList
    foreach($field in @('PlayerText','UserText','FactText','Statement','Description','Text','Narration')){
        $v=Get-LocalAIRpgField -Object $Event.Data -Name $field -Default ''
        if(-not [string]::IsNullOrWhiteSpace([string]$v)){[void]$parts.Add([string]$v)}
    }
    @($parts.ToArray()) -join [Environment]::NewLine
}
function Test-LocalAIRpgTextEvidence {
    param([string]$Value,[string]$Quote)
    if([string]::IsNullOrWhiteSpace($Value) -or [string]::IsNullOrWhiteSpace($Quote)){return $false}
    return ($Quote.IndexOf($Value,[System.StringComparison]::OrdinalIgnoreCase) -ge 0)
}
function Get-LocalAIRpgAuthoritativePlayerSource {
    param([Parameter(Mandatory=$true)][AllowEmptyCollection()][array]$Events,[Parameter(Mandatory=$true)][string]$EvidenceQuote)
    $matchingThreadRecords=New-Object System.Collections.ArrayList
    foreach($event in $Events){
        if([string](Get-LocalAIRpgField -Object $event -Name 'EventType' -Default '') -cne 'PlayerTurnPrepared'){continue}
        $playerText=[string](Get-LocalAIRpgField -Object $event.Data -Name 'PlayerText' -Default '')
        if([string]::IsNullOrWhiteSpace($playerText) -or $playerText.IndexOf($EvidenceQuote,[System.StringComparison]::OrdinalIgnoreCase) -lt 0){continue}
        $actor=[string](Get-LocalAIRpgField -Object $event.Data -Name 'Actor' -Default '')
        $actorId=[string](Get-LocalAIRpgField -Object $event.Data -Name 'ActorId' -Default '')
        if(-not [string]::IsNullOrWhiteSpace($actor) -and $actor -notin @('Dalen','UserControlledDalen','Player','User','UserControlledPlayer')){continue}
        if(-not [string]::IsNullOrWhiteSpace($actorId) -and $actorId -notin @('Dalen','Player')){continue}
        [void]$matchingThreadRecords.Add($event)
    }
    if($matchingThreadRecords.Count -eq 1){return $matchingThreadRecords[0]}
    return $null
}

function Test-LocalAIRpgPlayerActionEvidence {
    param(
        [Parameter(Mandatory=$true)]$Event,
        [string]$EvidenceQuote='',
        [string]$ActionPattern='',
        [bool]$AllowUncertainty=$false
    )
    $text=[string](Get-LocalAIRpgField -Object $Event.Data -Name 'PlayerText' -Default '')
    if([string]::IsNullOrWhiteSpace($text)){return $false}
    if(-not [string]::IsNullOrWhiteSpace($EvidenceQuote) -and $text.IndexOf($EvidenceQuote,[System.StringComparison]::OrdinalIgnoreCase) -lt 0){return $false}
    $validationText=if([string]::IsNullOrWhiteSpace($EvidenceQuote)){$text}else{$EvidenceQuote}
    $negationPattern='(?i)\b(?:not|never|no|didn''t|doesn''t|don''t|isn''t|wasn''t|won''t|wouldn''t|can''t|cannot|haven''t|hasn''t|hadn''t)\b'
    if([regex]::IsMatch($validationText,$negationPattern)){return $false}
    if(-not $AllowUncertainty){
        $uncertaintyPattern='(?i)\b(?:maybe|perhaps|possibly|probably|might|could|would|may|if|whether|unsure|uncertain|not\s+sure|think|suppose|seems?)\b'
        if([regex]::IsMatch($validationText,$uncertaintyPattern)){return $false}
    }
    if(-not [string]::IsNullOrWhiteSpace($ActionPattern) -and -not [regex]::IsMatch($validationText,$ActionPattern)){return $false}
    return $true
}
function Test-LocalAIRpgStateProposal {
    param([Parameter(Mandatory=$true)]$Proposal,[Parameter(Mandatory=$true)][AllowEmptyCollection()][array]$Events,[Parameter(Mandatory=$true)]$Projection)
    $op=[string](Get-LocalAIRpgField -Object $Proposal -Name 'Operation' -Default (Get-LocalAIRpgField -Object $Proposal -Name 'operation' -Default ''))
    $data=Get-LocalAIRpgField -Object $Proposal -Name 'Data' -Default (Get-LocalAIRpgField -Object $Proposal -Name 'data' -Default $null)
    $sourceIdsField=Get-LocalAIRpgProposalSourceEventIdsField -Proposal $Proposal
    $ids=@()
    $quote=[string](Get-LocalAIRpgField -Object $Proposal -Name 'EvidenceQuote' -Default (Get-LocalAIRpgField -Object $Proposal -Name 'evidence_quote' -Default ''))
    $errors=New-Object System.Collections.ArrayList
    if(-not $sourceIdsField.Exists){[void]$errors.Add('SourceEventIds field is missing.')}
    elseif($null -eq $sourceIdsField.Value){[void]$errors.Add('SourceEventIds field is explicitly null.')}
    elseif(-not (Test-LocalAIRpgCollectionValue -Value $sourceIdsField.Value)){[void]$errors.Add('SourceEventIds must be an array or IList; scalar values are not accepted.')}
    else{
        $ids=@($sourceIdsField.Value)
        if($ids.Count -lt 1){[void]$errors.Add('At least one source event ID is required.')}
    }
    $allowed=@('SetCurrentLocation','SetCurrentInWorldTime','RecordChronologyEvent','SetCharacterPosition','SetCreditsBalance','RecordCreditTransaction','AddInventoryItem','RecordNpcKnowledge','SetRelationship','AddUnresolvedThread','ResolveUnresolvedThread','RecordFact')
    if($allowed -notcontains $op){[void]$errors.Add('Unsupported operation: '+$op)}
    if($null -eq $data){[void]$errors.Add('Proposal data is missing.')}
    $matched=New-Object System.Collections.ArrayList
    foreach($id in $ids){
        $hit=@($Events|Where-Object {[string]$_.EventId -ceq [string]$id})
        if($hit.Count -ne 1){[void]$errors.Add('Source event ID is missing or ambiguous: '+[string]$id)}else{[void]$matched.Add($hit[0])}
    }
    if([string]::IsNullOrWhiteSpace($quote)){[void]$errors.Add('An exact evidence quote is required.')}
    elseif($matched.Count -gt 0){
        $found=$false
        foreach($event in $matched){if((Get-LocalAIRpgSourceText -Event $event).IndexOf($quote,[StringComparison]::OrdinalIgnoreCase) -ge 0){$found=$true}}
        if(-not $found){[void]$errors.Add('Evidence quote does not occur in any cited source event.')}
    }
    $playerAuthoritySource=$null
    if(-not [string]::IsNullOrWhiteSpace($quote)){$playerAuthoritySource=Get-LocalAIRpgAuthoritativePlayerSource -Events @($matched.ToArray()) -EvidenceQuote $quote}
    if($null -ne $data){
        switch($op){
            'SetCurrentLocation' {
                $location=[string](Get-LocalAIRpgField $data 'Location' '')
                if([string]::IsNullOrWhiteSpace($location)){[void]$errors.Add('Location is required.')}
                elseif(-not (Test-LocalAIRpgTextEvidence -Value $location -Quote $quote)){[void]$errors.Add('Location must occur in the exact cited source quote.')}
                if($null -eq $playerAuthoritySource){[void]$errors.Add('Current location evidence must be quoted from the exact authoritative PlayerTurnPrepared source; model narration cannot move Dalen.')}
                elseif(-not (Test-LocalAIRpgPlayerActionEvidence -Event $playerAuthoritySource -EvidenceQuote $quote -ActionPattern '(?i)\b(?:I|Dalen)\s+(?:am|was|arrive(?:d)?|enter(?:ed)?|leave|left|walk(?:ed)?|move(?:d)?|travel(?:ed|led)?|go|went|come|came|stay(?:ed)?|remain(?:ed)?|stand|stood)\b')){[void]$errors.Add('Current location requires an affirmative, non-negated and non-uncertain player action in that same source event.')}
            }
            'SetCurrentInWorldTime' {
                $time=[string](Get-LocalAIRpgField $data 'TimeText' '')
                $status=[string](Get-LocalAIRpgField $data 'TimeStatus' '')
                if([string]::IsNullOrWhiteSpace($time)){[void]$errors.Add('Current in-world time text is required.')}
                elseif(-not (Test-LocalAIRpgTextEvidence -Value $time -Quote $quote)){[void]$errors.Add('Current in-world time must occur in the exact cited source quote.')}
                if($status -notin @('Known','Approximate','Disputed')){[void]$errors.Add('Current time status must be Known, Approximate or Disputed.')}
            }
            'RecordChronologyEvent' {
                $description=[string](Get-LocalAIRpgField $data 'Description' '')
                if([string]::IsNullOrWhiteSpace($description)){[void]$errors.Add('Chronology event Description is required.')}
                elseif(-not (Test-LocalAIRpgTextEvidence -Value $description -Quote $quote)){[void]$errors.Add('Chronology event description must occur in the exact cited source quote.')}
                $timeStatus=[string](Get-LocalAIRpgField $data 'TimeStatus' 'Unknown')
                if($timeStatus -notin @('Known','Approximate','Unknown','Disputed')){[void]$errors.Add('Chronology TimeStatus is unsupported.')}
                $timeText=[string](Get-LocalAIRpgField $data 'InWorldTimeText' '')
                if($timeStatus -in @('Known','Approximate') -and [string]::IsNullOrWhiteSpace($timeText)){[void]$errors.Add('Known or approximate chronology requires explicit in-world time text.')}
                if($timeStatus -in @('Known','Approximate') -and -not (Test-LocalAIRpgTextEvidence -Value $timeText -Quote $quote)){[void]$errors.Add('Chronology time text must occur in the exact cited source quote.')}
                $relation=[string](Get-LocalAIRpgField $data 'RelationToPrevious' 'Unknown')
                if($relation -notin @('Before','After','Simultaneous','Unknown','Disputed')){[void]$errors.Add('Chronology relation is unsupported.')}
            }
            'SetCharacterPosition' {
                $character=[string](Get-LocalAIRpgField $data 'CharacterName' '')
                $position=[string](Get-LocalAIRpgField $data 'Position' '')
                $presence=[string](Get-LocalAIRpgField $data 'PresenceStatus' 'Present')
                if([string]::IsNullOrWhiteSpace($character) -or [string]::IsNullOrWhiteSpace($position)){[void]$errors.Add('CharacterName and Position are required.')}
                if($presence -notin @('Present','Absent','Uncertain')){[void]$errors.Add('PresenceStatus must be Present, Absent or Uncertain.')}
                if(($character -ine 'Dalen' -and -not (Test-LocalAIRpgTextEvidence -Value $character -Quote $quote)) -or -not (Test-LocalAIRpgTextEvidence -Value $position -Quote $quote)){[void]$errors.Add('Character name (when not the player character) and position must occur in the exact cited source quote.')}
                if($character -ieq 'Dalen'){
                    if($null -eq $playerAuthoritySource){[void]$errors.Add('Dalen position evidence must be quoted from the exact authoritative PlayerTurnPrepared source, not model narration.')}
                    elseif(-not (Test-LocalAIRpgPlayerActionEvidence -Event $playerAuthoritySource -EvidenceQuote $quote -ActionPattern '(?i)\b(?:I|Dalen)\s+(?:(?:am|was)\s+(?:at|in|inside|near|beside|by)\b|(?:stand|stood|sit|sat|wait|waited|remain|remained|stay|stayed|move|moved|walk|walked|arrive|arrived|enter|entered|leave|left)\b)' -AllowUncertainty ($presence -eq 'Uncertain'))){[void]$errors.Add('Dalen position must be stated by the player in the same source event; negation is never accepted and uncertainty must remain explicitly Uncertain.')}
                }
            }
            'SetCreditsBalance' {
                if(-not (Test-LocalAIRpgHasField -Object $data -Name 'Balance')){[void]$errors.Add('Balance field is required.')}
                else{try{$rawBalance=Get-LocalAIRpgField $data 'Balance';$b=ConvertTo-LocalAIRpgDecimal -Value $rawBalance -FieldName 'Balance';if($b -lt 0){[void]$errors.Add('Balance cannot be negative.')};if(-not (Test-LocalAIRpgTextEvidence -Value ([string]$rawBalance) -Quote $quote)){[void]$errors.Add('Balance value must occur in the exact cited source quote.')}}catch{[void]$errors.Add($_.Exception.Message)}}
                if($null -eq $playerAuthoritySource){[void]$errors.Add('A Dalen credit balance must be quoted from the exact authoritative PlayerTurnPrepared source.')}
                elseif(-not (Test-LocalAIRpgPlayerActionEvidence -Event $playerAuthoritySource -EvidenceQuote $quote)){[void]$errors.Add('A Dalen credit balance cannot be established from negated or uncertain player text.')}
            }
            'RecordCreditTransaction' {
                if([string](Get-LocalAIRpgField $data 'Type' '') -notin @('Debit','Credit')){[void]$errors.Add('Transaction Type must be Debit or Credit.')}
                try{$rawAmount=Get-LocalAIRpgField $data 'Amount';$a=ConvertTo-LocalAIRpgDecimal -Value $rawAmount -FieldName 'Transaction Amount';if($a -le 0){[void]$errors.Add('Transaction amount must be positive.')};if(-not (Test-LocalAIRpgTextEvidence -Value ([string]$rawAmount) -Quote $quote)){[void]$errors.Add('Transaction amount must occur in the exact cited source quote.')}}catch{[void]$errors.Add($_.Exception.Message)}
                foreach($f in @('Payer','Payee','Reason')){if([string]::IsNullOrWhiteSpace([string](Get-LocalAIRpgField $data $f ''))){[void]$errors.Add($f+' is required.')}}
                foreach($f in @('Payer','Payee','Reason')){
                    $v=[string](Get-LocalAIRpgField $data $f '')
                    if($f -in @('Payer','Payee') -and $v -ieq 'Dalen'){continue}
                    if(-not [string]::IsNullOrWhiteSpace($v) -and -not (Test-LocalAIRpgTextEvidence -Value $v -Quote $quote)){[void]$errors.Add($f+' must occur in the exact cited source quote.')}
                }
                $payer=[string](Get-LocalAIRpgField $data 'Payer' '')
                $payee=[string](Get-LocalAIRpgField $data 'Payee' '')
                $transactionType=[string](Get-LocalAIRpgField $data 'Type' '')
                if($payer -ieq 'Dalen' -and $payee -ieq 'Dalen'){
                    [void]$errors.Add('Dalen cannot be both payer and payee in one credit transaction.')
                }elseif($payer -ine 'Dalen' -and $payee -ine 'Dalen'){
                    [void]$errors.Add('A campaign credit transaction must involve Dalen as exactly one of payer or payee; NPC-to-NPC transfers are outside this ledger.')
                }elseif($null -eq $playerAuthoritySource){
                    [void]$errors.Add('A Dalen-controlled credit transaction must quote the exact authoritative PlayerTurnPrepared source; model narration cannot establish it.')
                }elseif($payer -ieq 'Dalen'){
                    if($transactionType -cne 'Debit'){[void]$errors.Add('A Dalen-paid transfer must be recorded as a Debit.')}
                    $outboundPattern='(?i)\b(?:I|Dalen)\s+(?:hand|hands|handed|give|gives|gave|pay|pays|paid|spend|spends|spent|transfer|transfers|transferred|buy|buys|bought|purchase|purchases|purchased|send|sends|sent)\b'
                    if(-not (Test-LocalAIRpgPlayerActionEvidence -Event $playerAuthoritySource -EvidenceQuote $quote -ActionPattern $outboundPattern)){[void]$errors.Add('A Dalen debit requires an affirmative outbound payment/transfer action in the same player source event.')}
                }else{
                    if($transactionType -cne 'Credit'){[void]$errors.Add('A transfer paid to Dalen must be recorded as a Credit.')}
                    $inboundPattern='(?i)\b(?:I|Dalen)\s+(?:receive|receives|received|get|gets|got|earn|earns|earned|collect|collects|collected|accept|accepts|accepted)\b|\b[A-Za-z][A-Za-z''-]*\s+(?:give|gives|gave|hand|hands|handed|pay|pays|paid)\s+(?:me|Dalen)\b'
                    if(-not (Test-LocalAIRpgPlayerActionEvidence -Event $playerAuthoritySource -EvidenceQuote $quote -ActionPattern $inboundPattern)){[void]$errors.Add('A Dalen credit requires an affirmative receipt action in the same player source event.')}
                }
                if([string](Get-LocalAIRpgField $data 'Type' '') -eq 'Debit' -and [string]$Projection.Credits.BalanceStatus -eq 'Known'){
                    try{if((ConvertTo-LocalAIRpgDecimal -Value (Get-LocalAIRpgField $data 'Amount') -FieldName 'Transaction Amount') -gt [decimal]$Projection.Credits.Balance){[void]$errors.Add('Debit exceeds the confirmed current credit balance.')}}catch{}
                }
            }
            'AddInventoryItem' {
                $itemName=[string](Get-LocalAIRpgField $data 'Name' '')
                if([string]::IsNullOrWhiteSpace($itemName)){[void]$errors.Add('Item Name is required.')}
                elseif(-not (Test-LocalAIRpgTextEvidence -Value $itemName -Quote $quote)){[void]$errors.Add('Inventory item name must occur in the exact cited source quote.')}
                try{$q=[int](Get-LocalAIRpgField $data 'Quantity');if($q -lt 1 -or $q -gt 1000000){[void]$errors.Add('Quantity must be 1..1,000,000.')}}catch{[void]$errors.Add('Quantity must be an integer.')}
                if([string](Get-LocalAIRpgField $data 'Owner' '') -notin @('Dalen','NPC','World','Unknown')){[void]$errors.Add('Owner must be Dalen, NPC, World or Unknown.')}
                if([string](Get-LocalAIRpgField $data 'Owner' '') -ieq 'Dalen'){
                    if($null -eq $playerAuthoritySource){[void]$errors.Add('Dalen inventory ownership must quote the exact authoritative PlayerTurnPrepared source.')}
                    elseif(-not (Test-LocalAIRpgPlayerActionEvidence -Event $playerAuthoritySource -EvidenceQuote $quote -ActionPattern '(?i)\b(?:I|Dalen)\s+(?:pick(?:ed)?\s+up|take|takes|took|grab|grabs|grabbed|keep|keeps|kept|carry|carries|carried|own|owns|owned|receive|receives|received|equip|equips|equipped)\b')){[void]$errors.Add('Dalen inventory ownership requires an affirmative pickup or possession action in the same player source event.')}
                }
            }
            'RecordNpcKnowledge' {
                foreach($f in @('NpcName','Statement')){
                    $v=[string](Get-LocalAIRpgField $data $f '')
                    if([string]::IsNullOrWhiteSpace($v)){[void]$errors.Add($f+' is required.')}
                    elseif(-not (Test-LocalAIRpgTextEvidence -Value $v -Quote $quote)){[void]$errors.Add($f+' must occur in the exact cited source quote.')}
                }
                if([string](Get-LocalAIRpgField $data 'KnowledgeKind' '') -notin @('Witnessed','HeardFrom','Reported','DoesNotHaveEstablishedKnowledge','Uncertain')){[void]$errors.Add('KnowledgeKind is unsupported.')}
            }
            'SetRelationship' {
                $npc=[string](Get-LocalAIRpgField $data 'NpcName' '')
                $statement=[string](Get-LocalAIRpgField $data 'Statement' '')
                if([string]::IsNullOrWhiteSpace($npc) -or [string]::IsNullOrWhiteSpace($statement)){[void]$errors.Add('NpcName and Statement are required.')}
                elseif(-not (Test-LocalAIRpgTextEvidence -Value $npc -Quote $quote) -or -not (Test-LocalAIRpgTextEvidence -Value $statement -Quote $quote)){[void]$errors.Add('Relationship NPC and statement must occur in the exact cited source quote.')}
            }
            'AddUnresolvedThread' {
                $description=[string](Get-LocalAIRpgField $data 'Description' '')
                if([string]::IsNullOrWhiteSpace($description)){[void]$errors.Add('Thread Description is required.')}
                elseif(-not (Test-LocalAIRpgTextEvidence -Value $description -Quote $quote)){[void]$errors.Add('Thread description must occur in the exact cited source quote.')}
            }
            'ResolveUnresolvedThread' {
                $tid=[string](Get-LocalAIRpgField $data 'ThreadId' '')
                try{[void](Get-LocalAIRpgUnresolvedThreadTarget -Projection $Projection -ThreadId $tid)}
                catch{[void]$errors.Add($_.Exception.Message)}
            }
            'RecordFact' {
                $factText=[string](Get-LocalAIRpgField $data 'FactText' '')
                if([string]::IsNullOrWhiteSpace($factText)){[void]$errors.Add('FactText is required.')}
                elseif(-not (Test-LocalAIRpgTextEvidence -Value $factText -Quote $quote)){[void]$errors.Add('FactText must occur in the exact cited source quote.')}
            }
        }
    }
    [pscustomobject]@{Valid=($errors.Count -eq 0);Errors=@($errors.ToArray());Operation=$op;Data=$data;SourceEventIds=$ids;EvidenceQuote=$quote}
}
function Add-LocalAIRpgProjectionCommittedChange {
    param($Projection,$Event)
    $proposal=$Event.Data.Proposal
    $d=$proposal.Data
    $op=[string]$proposal.Operation
    $sourceIdsField=Get-LocalAIRpgCollectionField -Object $proposal -Name 'SourceEventIds'
    $sources=@($sourceIdsField.Value)
    $proposalId=[string]$proposal.ProposalId
    $at=[string]$Event.AtUtc
    $pendingField=Get-LocalAIRpgCollectionField -Object $Projection -Name 'PendingProposals' -AllowEmpty
    $pendingItems=@($pendingField.Value)
    switch($op){
        'SetCurrentLocation' {$Projection.CurrentLocation=[ordered]@{Status='UserConfirmed';Value=[string]$d.Location;SourceEventIds=$sources;UpdatedAtUtc=$at}}
        'SetCurrentInWorldTime' {$Projection.CurrentInWorldTime=[ordered]@{Status=[string]$d.TimeStatus;Value=[string]$d.TimeText;SourceEventIds=$sources;UpdatedAtUtc=$at}}
        'RecordChronologyEvent' {
            $itemsField=Get-LocalAIRpgCollectionField -Object $Projection -Name 'Chronology' -AllowEmpty
            $items=@($itemsField.Value)
            $Projection.ChronologyStatus='PartiallyKnown'
            $Projection.Chronology=@($items)+@([ordered]@{ChronologyId=$proposalId;Description=[string]$d.Description;InWorldTimeText=[string]$d.InWorldTimeText;TimeStatus=[string](Get-LocalAIRpgField $d 'TimeStatus' 'Unknown');RelationToPrevious=[string](Get-LocalAIRpgField $d 'RelationToPrevious' 'Unknown');SourceEventIds=$sources;Status='UserConfirmed';RecordedAtUtc=$at})
        }
        'SetCharacterPosition' {
            $itemsField=Get-LocalAIRpgCollectionField -Object $Projection -Name 'CharacterPositions' -AllowEmpty
            $items=@($itemsField.Value)
            $Projection.CharacterPositionStatus='PartiallyKnown'
            $Projection.CharacterPositions=@($items)+@([ordered]@{PositionId=$proposalId;CharacterName=[string]$d.CharacterName;Position=[string]$d.Position;PresenceStatus=[string](Get-LocalAIRpgField $d 'PresenceStatus' 'Present');SourceEventIds=$sources;Status='UserConfirmed';RecordedAtUtc=$at})
        }
        'SetCreditsBalance' {$Projection.Credits.BalanceStatus='Known';$Projection.Credits.Balance=(ConvertTo-LocalAIRpgDecimal -Value $d.Balance -FieldName 'Balance');$Projection.Credits.BalanceSourceEventIds=$sources;$Projection.Credits.BalanceUpdatedAtUtc=$at}
        'RecordCreditTransaction' {
            $itemsField=Get-LocalAIRpgCollectionField -Object $Projection.Credits -Name 'Transactions' -AllowEmpty
            $items=@($itemsField.Value)
            $amount=ConvertTo-LocalAIRpgDecimal -Value $d.Amount -FieldName 'Transaction Amount'
            $signed=if([string]$d.Type -eq 'Debit'){- $amount}else{$amount}
            $Projection.Credits.NetRecordedMovement=[decimal]$Projection.Credits.NetRecordedMovement+$signed
            if([string]$Projection.Credits.BalanceStatus -eq 'Known'){$Projection.Credits.Balance=[decimal]$Projection.Credits.Balance+$signed}
            $Projection.Credits.Transactions=@($items)+@([ordered]@{TransactionId=$proposalId;Type=[string]$d.Type;Amount=$amount;Currency='credits';Payer=[string]$d.Payer;Payee=[string]$d.Payee;Reason=[string]$d.Reason;SourceEventIds=$sources;RecordedAtUtc=$at;BalanceAfterStatus=[string]$Projection.Credits.BalanceStatus;BalanceAfter=$Projection.Credits.Balance})
        }
        'AddInventoryItem' {
            $itemsField=Get-LocalAIRpgCollectionField -Object $Projection -Name 'Inventory' -AllowEmpty
            $items=@($itemsField.Value)
            $Projection.InventoryStatus='PartiallyKnown'
            $Projection.Inventory=@($items)+@([ordered]@{ItemId=$proposalId;Name=[string]$d.Name;Quantity=[int]$d.Quantity;Owner=[string]$d.Owner;Status='UserConfirmed';SourceEventIds=$sources;RecordedAtUtc=$at})
        }
        'RecordNpcKnowledge' {
            $knowledgeField=Get-LocalAIRpgFieldState -Object $Projection -Name 'NpcKnowledge'
            if(-not $knowledgeField.Exists -or $null -eq $knowledgeField.Value -or $knowledgeField.Value -isnot [System.Collections.IDictionary]){throw 'Projection NpcKnowledge must be a present, non-null dictionary.'}
            $npc=[string]$d.NpcName
            $currentField=Get-LocalAIRpgFieldState -Object $knowledgeField.Value -Name $npc
            if(-not $currentField.Exists){$current=@()}
            elseif($null -eq $currentField.Value){throw ('NPC knowledge collection is explicitly null: '+$npc)}
            elseif(-not (Test-LocalAIRpgCollectionValue -Value $currentField.Value)){throw ('NPC knowledge value must be an array or IList: '+$npc)}
            else{$current=@($currentField.Value)}
            $knowledgeField.Value[$npc]=@($current)+@([ordered]@{KnowledgeId=$proposalId;Statement=[string]$d.Statement;KnowledgeKind=[string]$d.KnowledgeKind;Status='UserConfirmed';SourceEventIds=$sources;RecordedAtUtc=$at})
        }
        'SetRelationship' {
            $itemsField=Get-LocalAIRpgCollectionField -Object $Projection -Name 'Relationships' -AllowEmpty
            $items=@($itemsField.Value)
            $Projection.RelationshipStatus='PartiallyKnown'
            $Projection.Relationships=@($items)+@([ordered]@{RelationshipId=$proposalId;NpcName=[string]$d.NpcName;Statement=[string]$d.Statement;Status='UserConfirmed';SourceEventIds=$sources;RecordedAtUtc=$at})
        }
        'AddUnresolvedThread' {
            $itemsField=Get-LocalAIRpgCollectionField -Object $Projection -Name 'UnresolvedThreads' -AllowEmpty
            $items=@($itemsField.Value)
            $Projection.UnresolvedThreads=@($items)+@([ordered]@{ThreadId=$proposalId;Description=[string]$d.Description;Status='Open';SourceEventIds=$sources;CreatedAtUtc=$at})
        }
        'ResolveUnresolvedThread' {
            $itemsField=Get-LocalAIRpgCollectionField -Object $Projection -Name 'UnresolvedThreads' -AllowEmpty
            $items=@($itemsField.Value)
            $target=Get-LocalAIRpgUnresolvedThreadTarget -Projection $Projection -ThreadId ([string]$d.ThreadId)
            $target['Status']='Resolved'
            $target['ResolvedAtUtc']=$at
            $target['ResolutionSourceEventIds']=$sources
            $Projection.UnresolvedThreads=$items
        }
        'RecordFact' {
            $itemsField=Get-LocalAIRpgCollectionField -Object $Projection -Name 'Facts' -AllowEmpty
            $items=@($itemsField.Value)
            $Projection.Facts=@($items)+@([ordered]@{FactId=$proposalId;FactText=[string]$d.FactText;Status='UserConfirmed';SourceEventIds=$sources;RecordedAtUtc=$at})
        }
        default {throw ('Unsupported committed state change: '+$op)}
    }
    for($i=0;$i -lt $pendingItems.Count;$i++){if([string]$pendingItems[$i].ProposalId -ceq $proposalId){$pendingItems[$i].Status='Committed';$pendingItems[$i].UpdatedAtUtc=$at}}
    $Projection.PendingProposals=$pendingItems
}
function Get-LocalAIRpgCampaignProjection {
    param([string]$CampaignId,[string]$MetadataPath,[string]$EventsPath)
    $metadata=Get-Content -LiteralPath $MetadataPath -Raw -Encoding UTF8|ConvertFrom-Json
    if([int]$metadata.SchemaVersion -ne 1 -or [string]$metadata.CampaignId -cne $CampaignId){throw 'RPG campaign metadata identity/schema mismatch.'}
    $events=@(Read-LocalAIRpgEventLog -Path $EventsPath)
    if($events.Count -lt 1 -or [string]$events[0].EventType -cne 'CampaignCreated'){throw 'RPG ledger is missing its campaign creation event.'}
    if($events.Count -gt 1 -and [string]$events[1].EventType -cne 'ContinuityFactRecorded'){throw 'RPG ledger is missing its accepted continuity seed event.'}
    $p=New-LocalAIRpgProjection -CampaignId $CampaignId -Name ([string]$metadata.CampaignName) -ConversationId ([string]$metadata.ConversationId)
    $p.CreatedAtUtc=[string]$metadata.CreatedAtUtc
    foreach($e in $events){
        $d=$e.Data
        switch([string]$e.EventType){
            'ContinuityFactRecorded' {
                $factsField=Get-LocalAIRpgCollectionField -Object $p -Name 'Facts' -AllowEmpty
                $transactionsField=Get-LocalAIRpgCollectionField -Object $p.Credits -Name 'Transactions' -AllowEmpty
                $knowledgeField=Get-LocalAIRpgFieldState -Object $p -Name 'NpcKnowledge'
                if(-not $knowledgeField.Exists -or $null -eq $knowledgeField.Value -or $knowledgeField.Value -isnot [System.Collections.IDictionary]){throw 'Projection NpcKnowledge must be a present, non-null dictionary during continuity replay.'}
                $p.Facts=@($factsField.Value)+@([ordered]@{FactId=[string]$d.FactId;FactText=[string]$d.FactText;Status='Established';SourceEventIds=@([string]$e.EventId);InWorldTimeStatus='Unknown'})
                $amount=[decimal]$d.Amount
                $p.Credits.NetRecordedMovement=[decimal]$p.Credits.NetRecordedMovement-$amount
                $p.Credits.Transactions=@($transactionsField.Value)+@([ordered]@{TransactionId=[string]$d.FactId;Type='Debit';Amount=$amount;Currency='credits';Payer='Dalen';Payee='UnknownMealProvider';Reason='Meal with Mara and Sella';SourceEventIds=@([string]$e.EventId);RecordedAtUtc=[string]$e.AtUtc;BalanceAfterStatus='Unknown';BalanceAfter=$null})
                foreach($npc in @('Mara','Sella')){$knowledgeField.Value[$npc]=@([ordered]@{KnowledgeId=('seed-meal-attendance-'+$npc.ToLowerInvariant());Statement='Participated in the Ord Mantell meal with Dalen.';KnowledgeKind='DirectParticipant';Status='Established';SourceEventIds=@([string]$e.EventId)})}
            }
            'CampaignStatusChanged' {$p.Status=[string]$d.Status}
            'CampaignTurnCompleted' {
                $turn=[ordered]@{
                    TurnId=[string]$d.TurnId
                    TurnNumber=[int]$d.TurnNumber
                    PlayerText=[string]$d.PlayerText
                    Narration=[string]$d.Narration
                    AssistantJson=[string](Get-LocalAIRpgField $d 'AssistantJson' '')
                    RequestId=[string](Get-LocalAIRpgField $d 'RequestId' '')
                    SourceEventIds=@([string]$d.PlayerTurnEventId)
                    AtUtc=[string]$e.AtUtc
                }
                $recentField=Get-LocalAIRpgCollectionField -Object $p -Name 'RecentTurns' -AllowEmpty
                $recentTurns=@($recentField.Value)+@($turn)
                $p.TurnNumber=[Math]::Max([int]$p.TurnNumber,[int]$turn.TurnNumber);$p.RecentTurns=$recentTurns
                if($p.RecentTurns.Count -gt 8){$p.RecentTurns=@($p.RecentTurns[($p.RecentTurns.Count-8)..($p.RecentTurns.Count-1)])}
                $p.Status='Active'
            }
            'CampaignTurnRejected' {$p.UpdatedAtUtc=[string]$e.AtUtc}
            'CampaignTurnOutcomeUnknown' {$p.Status='OutcomeUnknown'}
            'StateProposalStored' {
                $pendingField=Get-LocalAIRpgCollectionField -Object $p -Name 'PendingProposals' -AllowEmpty
                [void](Get-LocalAIRpgCollectionField -Object $d.Proposal -Name 'SourceEventIds' -AllowEmpty)
                [void](Get-LocalAIRpgCollectionField -Object $d.Proposal -Name 'ValidationErrors' -AllowEmpty)
                $p.PendingProposals=@($pendingField.Value)+@($d.Proposal)
            }
            'StateProposalCommitted' {Add-LocalAIRpgProjectionCommittedChange -Projection $p -Event $e}
            'StateProposalRejected' {
                $proposalId=[string]$d.ProposalId
                $pendingField=Get-LocalAIRpgCollectionField -Object $p -Name 'PendingProposals' -AllowEmpty
                $pendingItems=@($pendingField.Value)
                $matchingThreadRecords=@($pendingItems|Where-Object{[string]$_.ProposalId -ceq $proposalId -and [string]$_.Status -ceq 'PendingConfirmation'})
                if($matchingThreadRecords.Count -ne 1){throw ('StateProposalRejected must target exactly one pending proposal: '+$proposalId)}
                for($i=0;$i -lt $pendingItems.Count;$i++){if([string]$pendingItems[$i].ProposalId -ceq $proposalId){$pendingItems[$i].Status='Rejected';$pendingItems[$i].StatusReason=[string]$d.Reason;$pendingItems[$i].UpdatedAtUtc=[string]$e.AtUtc}}
                $p.PendingProposals=$pendingItems
            }
        }
        $p.LastEventSequence=[int]$e.Sequence;$p.LastEventSha256=[string]$e.EventSha256;$p.UpdatedAtUtc=[string]$e.AtUtc
    }
    [void](Get-LocalAIRpgReferencedSourceEventIds -Projection $p)
    [pscustomobject]@{Metadata=$metadata;Projection=$p;Events=$events}
}
function Write-LocalAIRpgCampaignEvent {
    param([string]$CampaignId,[string]$EventType,$Data,[string]$OperationId='',[string]$BasePath='')
    $paths=Get-LocalAIRpgCampaignPaths -CampaignId $CampaignId -BasePath $BasePath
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
            $hash=Get-LocalAIRpgSha256Text -Text (ConvertTo-LocalAIRpgCompactJson -Value $payload)
            $matchingThreadRecords=@(Read-LocalAIRpgEventLog -Path $paths.EventsPath|Where-Object{[string](Get-LocalAIRpgField $_.Data 'OperationId' '') -ceq $OperationId})
            if($matchingThreadRecords.Count -gt 0){
                $prior=$matchingThreadRecords[0];$priorData=[ordered]@{}
                foreach($k in $prior.Data.PSObject.Properties){if($k.Name -cne 'OperationPayloadSha256'){$priorData[$k.Name]=$k.Value}}
                if([string]$prior.EventType -cne $EventType -or (Get-LocalAIRpgSha256Text -Text (ConvertTo-LocalAIRpgCompactJson -Value $priorData)) -cne $hash){throw ('OperationId reused with different campaign data: '+$OperationId)}
                return $prior
            }
            $payload.OperationPayloadSha256=$hash
        }
        if([string]$EventType -eq 'StateProposalCommitted'){
            $committedProposal=Get-LocalAIRpgField -Object $payload -Name 'Proposal' -Default $null
            $committedOperation=[string](Get-LocalAIRpgField -Object $committedProposal -Name 'Operation' -Default '')
            if($committedOperation -eq 'ResolveUnresolvedThread'){
                $beforeCommit=Get-LocalAIRpgCampaignProjection -CampaignId $CampaignId -MetadataPath $paths.MetadataPath -EventsPath $paths.EventsPath
                $commitValidation=Test-LocalAIRpgStateProposal -Proposal $committedProposal -Events $beforeCommit.Events -Projection $beforeCommit.Projection
                if(-not [bool]$commitValidation.Valid){
                    throw ('ResolveUnresolvedThread commit preflight rejected the current target identity: '+(@($commitValidation.Errors)-join '; '))
                }
            }
        }
        $event=Write-LocalAIRpgAppendOnlyEvent -Path $paths.EventsPath -EventType $EventType -Data $payload
        $rebuilt=Get-LocalAIRpgCampaignProjection -CampaignId $CampaignId -MetadataPath $paths.MetadataPath -EventsPath $paths.EventsPath
        Write-LocalAIRpgAtomicJson -Path $paths.ProjectionPath -Value $rebuilt.Projection
        return $event
    }finally{if($held){try{$mutex.ReleaseMutex()}catch{}};$mutex.Dispose()}
}

function Write-LocalAIRpgExecutionEvent {
    param(
        [Parameter(Mandatory=$true)][string]$CampaignId,
        [Parameter(Mandatory=$true)][string]$EventType,
        [Parameter(Mandatory=$true)]$Data,
        [Parameter(Mandatory=$true)][string]$OperationId,
        [string]$BasePath=''
    )
    if([string]::IsNullOrWhiteSpace($OperationId)){throw 'Execution journal OperationId cannot be blank.'}
    $paths=Get-LocalAIRpgCampaignPaths -CampaignId $CampaignId -BasePath $BasePath
    if(-not(Test-Path -LiteralPath $paths.MetadataPath -PathType Leaf)){throw 'Cannot append execution journal data for a missing campaign.'}
    $mutex=New-Object System.Threading.Mutex($false,('Local\LocalAI.Baseline.RPG.Execution.'+$CampaignId))
    $held=$false
    try{
        try{$held=$mutex.WaitOne(15000)}catch [System.Threading.AbandonedMutexException]{$held=$true}
        if(-not $held){throw 'Timed out waiting for campaign execution-journal mutex.'}
        $payload=[ordered]@{}
        if($Data -is [System.Collections.IDictionary]){foreach($key in $Data.Keys){$payload[[string]$key]=$Data[$key]}}
        else{foreach($property in $Data.PSObject.Properties){$payload[[string]$property.Name]=$property.Value}}
        $payload.OperationId=$OperationId
        $operationHash=Get-LocalAIRpgSha256Text -Text (ConvertTo-LocalAIRpgCompactJson -Value $payload)
        $matchingThreadRecords=@(Read-LocalAIRpgEventLog -Path $paths.ExecutionPath|Where-Object{[string](Get-LocalAIRpgField -Object $_.Data -Name 'OperationId' -Default '') -ceq $OperationId})
        if($matchingThreadRecords.Count -gt 1){throw ('Execution OperationId appears more than once: '+$OperationId)}
        if($matchingThreadRecords.Count -eq 1){
            $prior=$matchingThreadRecords[0]
            $priorData=[ordered]@{}
            foreach($property in $prior.Data.PSObject.Properties){if($property.Name -cne 'OperationPayloadSha256'){$priorData[$property.Name]=$property.Value}}
            if([string]$prior.EventType -cne $EventType -or (Get-LocalAIRpgSha256Text -Text (ConvertTo-LocalAIRpgCompactJson -Value $priorData)) -cne $operationHash){throw ('Execution OperationId reused with different data: '+$OperationId)}
            return $prior
        }
        $payload.OperationPayloadSha256=$operationHash
        return Write-LocalAIRpgAppendOnlyEvent -Path $paths.ExecutionPath -EventType $EventType -Data $payload
    }finally{if($held){try{$mutex.ReleaseMutex()}catch{}};$mutex.Dispose()}
}

function Write-LocalAIRpgExecutionProvenance {
    param(
        [Parameter(Mandatory=$true)][string]$CampaignId,
        [Parameter(Mandatory=$true)]$Provenance,
        [string]$EventType='ExecutionProvenanceRecorded',
        [string]$BasePath='',
        [string]$OperationId='',
        [string]$AtUtc=''
    )
    $paths=Get-LocalAIRpgCampaignPaths -CampaignId $CampaignId -BasePath $BasePath
    if(-not(Test-Path -LiteralPath $paths.MetadataPath -PathType Leaf)){throw 'Cannot record execution provenance for a missing campaign.'}
    $at=if([string]::IsNullOrWhiteSpace($AtUtc)){[DateTime]::UtcNow.ToString('o')}else{$AtUtc}
    $rolesField=Get-LocalAIRpgFieldState -Object $Provenance -Name 'Roles'
    $roles=@()
    if($rolesField.Exists){
        if($null -eq $rolesField.Value){throw 'Execution provenance Roles is explicitly null; omit the optional field or provide an array.'}
        if(-not (Test-LocalAIRpgCollectionValue -Value $rolesField.Value)){throw 'Execution provenance Roles must be an array or IList.'}
        $roles=@($rolesField.Value)
    }
    $data=[ordered]@{Mode=[string](Get-LocalAIRpgField $Provenance 'Mode' '');ModelId=[string](Get-LocalAIRpgField $Provenance 'ModelId' '');RuntimeId=[string](Get-LocalAIRpgField $Provenance 'RuntimeId' '');Role=[string](Get-LocalAIRpgField $Provenance 'Role' '');Roles=$roles;ContextTokens=(Get-LocalAIRpgField $Provenance 'ContextTokens' $null);ContextProfileId=[string](Get-LocalAIRpgField $Provenance 'ContextProfileId' '');TurnId=[string](Get-LocalAIRpgField $Provenance 'TurnId' '');RequestId=[string](Get-LocalAIRpgField $Provenance 'RequestId' '');Timings=(Get-LocalAIRpgField $Provenance 'Timings' $null);InputTokens=(Get-LocalAIRpgField $Provenance 'InputTokens' $null);OutputTokens=(Get-LocalAIRpgField $Provenance 'OutputTokens' $null);FinishReason=[string](Get-LocalAIRpgField $Provenance 'FinishReason' '');HttpStatus=(Get-LocalAIRpgField $Provenance 'HttpStatus' $null);ContextBudget=(Get-LocalAIRpgField $Provenance 'ContextBudget' $null);PipelineRunId=[string](Get-LocalAIRpgField $Provenance 'PipelineRunId' '');PipelineRunJsonPath=[string](Get-LocalAIRpgField $Provenance 'PipelineRunJsonPath' '');AtUtc=$at}
    if([string]::IsNullOrWhiteSpace($OperationId)){return Write-LocalAIRpgAppendOnlyEvent -Path $paths.ExecutionPath -EventType $EventType -Data $data}
    return Write-LocalAIRpgExecutionEvent -CampaignId $CampaignId -EventType $EventType -Data $data -OperationId $OperationId -BasePath $BasePath
}
function Get-LocalAIRpgExecutionProvenance {
    param([Parameter(Mandatory=$true)][string]$CampaignId,[string]$BasePath='')
    $paths=Get-LocalAIRpgCampaignPaths -CampaignId $CampaignId -BasePath $BasePath
    $events=@()
    if(Test-Path -LiteralPath $paths.ExecutionPath -PathType Leaf){$events=@(Read-LocalAIRpgEventLog -Path $paths.ExecutionPath)}
    $profile=@($events|Where-Object{$_.EventType -eq 'ExecutionProfileRecorded'}|Select-Object -Last 1)
    $turn=@($events|Where-Object{$_.EventType -eq 'ExecutionProvenanceRecorded'}|Select-Object -Last 1)
    $combined=[ordered]@{Mode='';ModelId='';RuntimeId='';Role='';Roles=@();ContextTokens=$null;ContextProfileId='';LastTurn=$null;Events=$events}
    if($profile.Count -gt 0){foreach($property in $profile[0].Data.PSObject.Properties){$combined[$property.Name]=$property.Value}}
    if($turn.Count -gt 0){$combined.LastTurn=$turn[0].Data}
    return [pscustomobject]$combined
}
function Add-LocalAIRpgReferencedIds {
    param([System.Collections.ArrayList]$Target,[hashtable]$Seen,[AllowEmptyCollection()][object[]]$Records)
    foreach($record in $Records){
        $sourceIdsField=Get-LocalAIRpgCollectionField -Object $record -Name 'SourceEventIds' -AllowEmpty
        foreach($sourceId in $sourceIdsField.Value){
            $id=[string]$sourceId
            if(-not [string]::IsNullOrWhiteSpace($id) -and -not $Seen.ContainsKey($id)){$Seen[$id]=$true;[void]$Target.Add($id)}
        }
    }
}
function Get-LocalAIRpgReferencedSourceEventIds {
    param([Parameter(Mandatory=$true)]$Projection)
    $ids=New-Object System.Collections.ArrayList;$seen=@{}
    foreach($collectionName in @('Facts','Chronology','CharacterPositions','Inventory','Relationships','UnresolvedThreads','RecentTurns','PendingProposals')){
        $recordsField=Get-LocalAIRpgCollectionField -Object $Projection -Name $collectionName -AllowEmpty
        Add-LocalAIRpgReferencedIds -Target $ids -Seen $seen -Records @($recordsField.Value)
    }
    $transactionsField=Get-LocalAIRpgCollectionField -Object $Projection.Credits -Name 'Transactions' -AllowEmpty
    Add-LocalAIRpgReferencedIds -Target $ids -Seen $seen -Records @($transactionsField.Value)
    $balanceIdsField=Get-LocalAIRpgCollectionField -Object $Projection.Credits -Name 'BalanceSourceEventIds' -AllowEmpty
    foreach($balanceSourceId in $balanceIdsField.Value){
        $balanceId=[string]$balanceSourceId
        if(-not [string]::IsNullOrWhiteSpace($balanceId) -and -not $seen.ContainsKey($balanceId)){$seen[$balanceId]=$true;[void]$ids.Add($balanceId)}
    }
    if($null -eq $Projection.CurrentLocation){throw 'Projection CurrentLocation object is missing or null.'}
    if($null -eq $Projection.CurrentInWorldTime){throw 'Projection CurrentInWorldTime object is missing or null.'}
    Add-LocalAIRpgReferencedIds -Target $ids -Seen $seen -Records @($Projection.CurrentLocation)
    Add-LocalAIRpgReferencedIds -Target $ids -Seen $seen -Records @($Projection.CurrentInWorldTime)
    $knowledgeField=Get-LocalAIRpgFieldState -Object $Projection -Name 'NpcKnowledge'
    if(-not $knowledgeField.Exists){throw 'Projection NpcKnowledge map is missing.'}
    if($null -eq $knowledgeField.Value){throw 'Projection NpcKnowledge map is explicitly null.'}
    if($knowledgeField.Value -is [System.Collections.IDictionary]){
        foreach($npcName in $knowledgeField.Value.Keys){
            $bucket=Get-LocalAIRpgCollectionField -Object $knowledgeField.Value -Name ([string]$npcName) -AllowEmpty
            Add-LocalAIRpgReferencedIds -Target $ids -Seen $seen -Records @($bucket.Value)
        }
    }elseif($knowledgeField.Value -is [System.Management.Automation.PSCustomObject]){
        foreach($property in $knowledgeField.Value.PSObject.Properties){
            $bucket=Get-LocalAIRpgCollectionField -Object $knowledgeField.Value -Name ([string]$property.Name) -AllowEmpty
            Add-LocalAIRpgReferencedIds -Target $ids -Seen $seen -Records @($bucket.Value)
        }
    }else{
        throw 'Projection NpcKnowledge must be a dictionary or object map.'
    }
    @($ids.ToArray())
}
function Get-LocalAIRpgCampaignDesk {
    param([Parameter(Mandatory=$true)][string]$CampaignId,[string]$BasePath='')
    $campaign=Get-LocalAIRpgCampaign -CampaignId $CampaignId -BasePath $BasePath
    $p=$campaign.Projection
    [pscustomobject]@{
        CampaignId=$CampaignId;CampaignName=[string]$campaign.Metadata.CampaignName;Status=[string]$p.Status;TurnNumber=[int]$p.TurnNumber
        CurrentLocation=$p.CurrentLocation;CurrentInWorldTime=$p.CurrentInWorldTime;ChronologyStatus=[string]$p.ChronologyStatus
        Credits=$p.Credits;InventoryStatus=[string]$p.InventoryStatus;Inventory=@($p.Inventory)
        RelationshipStatus=[string]$p.RelationshipStatus;Relationships=@($p.Relationships);CharacterPositions=@($p.CharacterPositions)
        NpcKnowledge=$p.NpcKnowledge;UnresolvedThreads=@($p.UnresolvedThreads);PendingProposals=@($p.PendingProposals)
        ProjectionFreshness=[string]$campaign.ProjectionFreshness
        SourceEventIds=@(Get-LocalAIRpgReferencedSourceEventIds -Projection $p)
    }
}
function Get-LocalAIRpgSessionJournal {
    param([Parameter(Mandatory=$true)][string]$CampaignId,[string]$BasePath='')
    $campaign=Get-LocalAIRpgCampaign -CampaignId $CampaignId -BasePath $BasePath
    $rows=New-Object System.Collections.ArrayList
    foreach($event in @($campaign.Events)){
        [void]$rows.Add([pscustomobject]@{Sequence=[int]$event.Sequence;EventId=[string]$event.EventId;AtUtc=[string]$event.AtUtc;EventType=[string]$event.EventType;SourceText=(Get-LocalAIRpgSourceText -Event $event);Data=$event.Data})
    }
    @($rows.ToArray())
}
function Show-LocalAIRpgCampaignDesk {
    param([Parameter(Mandatory=$true)][string]$CampaignId,[string]$BasePath='')
    $desk=Get-LocalAIRpgCampaignDesk -CampaignId $CampaignId -BasePath $BasePath
    Write-Host ('CAMPAIGN DESK: '+$desk.CampaignName+' | '+$desk.Status+' | turn '+$desk.TurnNumber) -ForegroundColor Cyan
    if([string]$desk.CurrentLocation.Status -eq 'Unknown'){Write-Host 'Location: UNKNOWN'}else{Write-Host ('Location: '+$desk.CurrentLocation.Value)}
    if([string]$desk.Credits.BalanceStatus -eq 'Unknown'){Write-Host ('Credits: UNKNOWN; recorded net movement '+$desk.Credits.NetRecordedMovement)}else{Write-Host ('Credits: '+$desk.Credits.Balance+'; recorded net movement '+$desk.Credits.NetRecordedMovement)}
    Write-Host ('Open threads: '+@($desk.UnresolvedThreads|Where-Object{$_.Status -eq 'Open'}).Count+'; pending proposals: '+@($desk.PendingProposals|Where-Object{$_.Status -eq 'PendingConfirmation'}).Count)
    foreach($item in @($desk.Credits.Transactions)){Write-Host ('Credit transaction '+$item.TransactionId+' | '+$item.Type+' '+$item.Amount+' | payer='+$item.Payer+' | source='+(@($item.SourceEventIds)-join ','))}
}
function Show-LocalAIRpgSessionJournal {
    param([Parameter(Mandatory=$true)][string]$CampaignId,[string]$BasePath='')
    foreach($event in @(Get-LocalAIRpgSessionJournal -CampaignId $CampaignId -BasePath $BasePath)){
        Write-Host ('#{0} {1} {2} | {3}' -f $event.Sequence,$event.AtUtc,$event.EventType,$event.EventId)
        if(-not [string]::IsNullOrWhiteSpace([string]$event.SourceText)){Write-Host ('  '+$event.SourceText)}
    }
}

function New-LocalAIRpgCampaign {
    param([string]$CampaignName,[string]$ConversationId,[string]$BasePath='',[object]$ExecutionProvenance=$null)
    if([string]::IsNullOrWhiteSpace($CampaignName)){throw 'Campaign name cannot be blank.'}
    $id=[Guid]::NewGuid().ToString('N');$paths=Get-LocalAIRpgCampaignPaths -CampaignId $id -BasePath $BasePath
    New-Item -ItemType Directory -Path $paths.Directory -Force|Out-Null
    $now=[DateTime]::UtcNow.ToString('o')
    $meta=[pscustomobject]@{SchemaVersion=1;CampaignId=$id;CampaignName=$CampaignName;Status='Active';ConversationId=$ConversationId;CreatedAtUtc=$now}
    Write-LocalAIRpgAtomicJson -Path $paths.MetadataPath -Value $meta
    [void](Write-LocalAIRpgCampaignEvent -CampaignId $id -EventType 'CampaignCreated' -Data ([ordered]@{CampaignName=$CampaignName;ConversationId=$ConversationId}) -OperationId ('campaign-created-'+$id) -BasePath $BasePath)
    [void](Write-LocalAIRpgCampaignEvent -CampaignId $id -EventType 'ContinuityFactRecorded' -Data ([ordered]@{FactId='seed-ord-mantell-meal-9-credits';FactText='Dalen paid 9 credits for a meal on Ord Mantell with Mara and Sella.';Amount=9;HistoricalLocation='Ord Mantell';Participants=@('Mara','Sella');InWorldTimeStatus='Unknown';CurrentLocationEffect='None';CurrentBalanceEffect='Unknown';SourceLabel='Accepted baseline project continuity seed'}) -OperationId 'seed-ord-mantell-meal-9-credits' -BasePath $BasePath)
    if($null -ne $ExecutionProvenance){[void](Write-LocalAIRpgExecutionProvenance -CampaignId $id -Provenance $ExecutionProvenance -EventType 'ExecutionProfileRecorded' -BasePath $BasePath)}
    Get-LocalAIRpgCampaign -CampaignId $id -BasePath $BasePath
}
function Save-LocalAIRpgCampaignProjection {
    param([string]$CampaignId,[string]$BasePath='')
    $paths=Get-LocalAIRpgCampaignPaths -CampaignId $CampaignId -BasePath $BasePath
    $rebuilt=Get-LocalAIRpgCampaignProjection -CampaignId $CampaignId -MetadataPath $paths.MetadataPath -EventsPath $paths.EventsPath
    Write-LocalAIRpgAtomicJson -Path $paths.ProjectionPath -Value $rebuilt.Projection
    return $rebuilt.Projection
}
function Get-LocalAIRpgCampaign {
    param([string]$CampaignId,[string]$BasePath='')
    $paths=Get-LocalAIRpgCampaignPaths -CampaignId $CampaignId -BasePath $BasePath
    if(-not(Test-Path -LiteralPath $paths.MetadataPath -PathType Leaf)){throw ('RPG campaign not found: '+$CampaignId)}
    $rebuilt=Get-LocalAIRpgCampaignProjection -CampaignId $CampaignId -MetadataPath $paths.MetadataPath -EventsPath $paths.EventsPath
    $freshness='Missing'
    if(Test-Path -LiteralPath $paths.ProjectionPath -PathType Leaf){
        try{$saved=Get-Content -LiteralPath $paths.ProjectionPath -Raw -Encoding UTF8|ConvertFrom-Json;if([int]$saved.LastEventSequence -eq [int]$rebuilt.Projection.LastEventSequence -and [string]$saved.LastEventSha256 -ceq [string]$rebuilt.Projection.LastEventSha256){$freshness='Fresh'}else{$freshness='StaleRebuildable'}}catch{$freshness='CorruptRebuildable'}
    }
    $execution=Get-LocalAIRpgExecutionProvenance -CampaignId $CampaignId -BasePath $BasePath
    [pscustomobject]@{Metadata=$rebuilt.Metadata;Projection=$rebuilt.Projection;Events=$rebuilt.Events;ExecutionProvenance=$execution;ProjectionFreshness=$freshness;Paths=$paths}
}
function Get-LocalAIRpgCampaignList {
    param([string]$BasePath='')
    $root=Get-LocalAIRpgCampaignRoot -BasePath $BasePath
    if(-not(Test-Path -LiteralPath $root -PathType Container)){return @()}
    $items=New-Object System.Collections.ArrayList
    foreach($dir in @(Get-ChildItem -LiteralPath $root -Directory|Sort-Object LastWriteTimeUtc -Descending)){
        try{$c=Get-LocalAIRpgCampaign -CampaignId $dir.Name -BasePath $BasePath;$contextTokens=Get-LocalAIRpgField -Object $c.ExecutionProvenance -Name 'ContextTokens' -Default (Get-LocalAIRpgField -Object $c.Metadata -Name 'ContextTokens' -Default $null);[void]$items.Add([pscustomobject]@{CampaignId=$dir.Name;CampaignName=[string]$c.Metadata.CampaignName;Status=[string]$c.Projection.Status;TurnNumber=[int]$c.Projection.TurnNumber;ContextTokens=$contextTokens;Mode=[string](Get-LocalAIRpgField -Object $c.ExecutionProvenance -Name 'Mode' -Default '');ProjectionFreshness=$c.ProjectionFreshness})}
        catch{[void]$items.Add([pscustomobject]@{CampaignId=$dir.Name;CampaignName='';Status='Corrupt';TurnNumber=0;ContextTokens=$null;Mode='';ProjectionFreshness='Corrupt'})}
    }
    @($items.ToArray())
}
function Store-LocalAIRpgStateProposal {
    param([string]$CampaignId,$Proposal,[string]$BasePath='',[string]$ProposalId='',[string]$OperationId='',[string]$CreatedAtUtc='')
    $c=Get-LocalAIRpgCampaign -CampaignId $CampaignId -BasePath $BasePath
    $requestedOperation=[string](Get-LocalAIRpgField -Object $Proposal -Name 'Operation' -Default (Get-LocalAIRpgField -Object $Proposal -Name 'operation' -Default ''))
    $requestedData=Get-LocalAIRpgField -Object $Proposal -Name 'Data' -Default (Get-LocalAIRpgField -Object $Proposal -Name 'data' -Default $null)
    $requestedSourceField=Get-LocalAIRpgProposalSourceEventIdsField -Proposal $Proposal
    $requestedSources=@()
    $requestedSourceShapeError=''
    if(-not $requestedSourceField.Exists){$requestedSourceShapeError='SourceEventIds field is missing.'}
    elseif($null -eq $requestedSourceField.Value){$requestedSourceShapeError='SourceEventIds field is explicitly null.'}
    elseif(-not (Test-LocalAIRpgCollectionValue -Value $requestedSourceField.Value)){$requestedSourceShapeError='SourceEventIds must be an array or IList; scalar values are not accepted.'}
    else{$requestedSources=@($requestedSourceField.Value);if($requestedSources.Count -lt 1){$requestedSourceShapeError='At least one source event ID is required.'}}
    $requestedQuote=[string](Get-LocalAIRpgField -Object $Proposal -Name 'EvidenceQuote' -Default (Get-LocalAIRpgField -Object $Proposal -Name 'evidence_quote' -Default ''))
    if(-not [string]::IsNullOrWhiteSpace($ProposalId)){
        if($ProposalId -notmatch '^[0-9a-fA-F]{32}$'){throw 'Stable RPG ProposalId is malformed.'}

        $existingEvents=@($c.Events|Where-Object{$_.EventType -eq 'StateProposalStored' -and [string]$_.Data.Proposal.ProposalId -ceq $ProposalId})
        if($existingEvents.Count -gt 1){throw ('Stable ProposalId appears more than once in the campaign ledger: '+$ProposalId)}
        if($existingEvents.Count -eq 1){
            $existing=$existingEvents[0].Data.Proposal
            $existingSourceIds=Get-LocalAIRpgCollectionField -Object $existing -Name 'SourceEventIds' -AllowEmpty
            $existingErrors=Get-LocalAIRpgCollectionField -Object $existing -Name 'ValidationErrors' -AllowEmpty
            $matchingThreadRecordsCurrentSourceShape=(
                [string]::IsNullOrEmpty($requestedSourceShapeError) -or
                @($existingErrors.Value|Where-Object{[string]$_ -ceq $requestedSourceShapeError}).Count -gt 0
            )
            # a7c44 persisted a missing SourceEventIds field as an empty array and
            # the legacy validator error. Accept only that exact Invalid record shape;
            # explicit null/scalar inputs and all other legacy records remain distinct.
            $matchingThreadRecordsLegacyMissingSourceShape=(
                (-not [bool]$requestedSourceField.Exists) -and
                $requestedSources.Count -eq 0 -and
                [string]$existing.Status -ceq 'Invalid' -and
                $existingSourceIds.Value.Count -eq 0 -and
                @($existingErrors.Value|Where-Object{[string]$_ -ceq 'At least one source event ID is required.'}).Count -eq 1 -and
                @($existingErrors.Value).Count -eq 1
            )
            $sourceShapeMatches=($matchingThreadRecordsCurrentSourceShape -or $matchingThreadRecordsLegacyMissingSourceShape)
            if(-not $sourceShapeMatches -or
               [string]$existing.Operation -cne $requestedOperation -or
               (ConvertTo-LocalAIRpgCompactJson -Value $existing.Data) -cne (ConvertTo-LocalAIRpgCompactJson -Value $requestedData) -or
               (ConvertTo-LocalAIRpgCompactJson -Value @($existingSourceIds.Value)) -cne (ConvertTo-LocalAIRpgCompactJson -Value $requestedSources) -or
               [string]$existing.EvidenceQuote -cne $requestedQuote){throw ('Stable ProposalId was reused with different proposal content: '+$ProposalId)}
            return [pscustomobject]$existing
        }
    }
    $v=Test-LocalAIRpgStateProposal -Proposal $Proposal -Events $c.Events -Projection $c.Projection
    $id=if([string]::IsNullOrWhiteSpace($ProposalId)){[Guid]::NewGuid().ToString('N')}else{$ProposalId.ToLowerInvariant()}
    $at=if([string]::IsNullOrWhiteSpace($CreatedAtUtc)){[DateTime]::UtcNow.ToString('o')}else{$CreatedAtUtc}
    $record=[ordered]@{ProposalId=$id;Operation=$v.Operation;Data=$v.Data;SourceEventIds=$v.SourceEventIds;EvidenceQuote=$v.EvidenceQuote;Status=$(if($v.Valid){'PendingConfirmation'}else{'Invalid'});RequiresUserConfirmation=$true;ValidationErrors=@($v.Errors);CreatedAtUtc=$at;UpdatedAtUtc=$at;StatusReason=''}
    $operation=if([string]::IsNullOrWhiteSpace($OperationId)){'proposal-stored-'+$id}else{$OperationId}
    [void](Write-LocalAIRpgCampaignEvent -CampaignId $CampaignId -EventType 'StateProposalStored' -Data ([ordered]@{Proposal=$record}) -OperationId $operation -BasePath $BasePath)
    [pscustomobject]$record
}
function Confirm-LocalAIRpgStateProposal {
    param([string]$CampaignId,[string]$ProposalId,[string]$Confirmation,[string]$BasePath='')
    if($Confirmation -cne 'CONFIRM'){throw 'Type exactly CONFIRM to apply this proposal.'}
    $c=Get-LocalAIRpgCampaign -CampaignId $CampaignId -BasePath $BasePath
    $matchingThreadRecords=@($c.Projection.PendingProposals|Where-Object{[string]$_.ProposalId -ceq $ProposalId -and [string]$_.Status -eq 'PendingConfirmation'})
    if($matchingThreadRecords.Count -ne 1){throw 'No valid pending proposal with that ID exists.'}
    $p=$matchingThreadRecords[0];$v=Test-LocalAIRpgStateProposal -Proposal ([ordered]@{Operation=$p.Operation;Data=$p.Data;SourceEventIds=$p.SourceEventIds;EvidenceQuote=$p.EvidenceQuote}) -Events $c.Events -Projection $c.Projection
    if(-not $v.Valid){throw ('Proposal no longer passes deterministic validation: '+(@($v.Errors)-join '; '))}
    [void](Write-LocalAIRpgCampaignEvent -CampaignId $CampaignId -EventType 'StateProposalCommitted' -Data ([ordered]@{ProposalId=$ProposalId;Proposal=$p;ConfirmedAtUtc=[DateTime]::UtcNow.ToString('o');ConfirmedBy='User'}) -OperationId ('proposal-committed-'+$ProposalId) -BasePath $BasePath)
    Get-LocalAIRpgCampaign -CampaignId $CampaignId -BasePath $BasePath
}
function Reject-LocalAIRpgStateProposal {
    param([string]$CampaignId,[string]$ProposalId,[string]$Reason='Rejected by user.',[string]$BasePath='')
    $campaign=Get-LocalAIRpgCampaign -CampaignId $CampaignId -BasePath $BasePath
    $pending=@($campaign.Projection.PendingProposals|Where-Object{[string]$_.ProposalId -ceq $ProposalId -and [string]$_.Status -ceq 'PendingConfirmation'})
    if($pending.Count -ne 1){
        $alreadyRejected=@($campaign.Projection.PendingProposals|Where-Object{[string]$_.ProposalId -ceq $ProposalId -and [string]$_.Status -ceq 'Rejected'})
        $rejectionEvents=@($campaign.Events|Where-Object{$_.EventType -eq 'StateProposalRejected' -and [string]$_.Data.ProposalId -ceq $ProposalId})
        if($pending.Count -eq 0 -and $alreadyRejected.Count -eq 1 -and $rejectionEvents.Count -eq 1){return $campaign}
        throw 'No valid pending proposal with that ID exists; committed, invalid, rejected or unknown proposals cannot be rejected.'
    }
    [void](Write-LocalAIRpgCampaignEvent -CampaignId $CampaignId -EventType 'StateProposalRejected' -Data ([ordered]@{ProposalId=$ProposalId;Reason=$Reason;RejectedAtUtc=[DateTime]::UtcNow.ToString('o')}) -OperationId ('proposal-rejected-'+$ProposalId) -BasePath $BasePath)
    Get-LocalAIRpgCampaign -CampaignId $CampaignId -BasePath $BasePath
}
