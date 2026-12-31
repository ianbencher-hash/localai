Set-StrictMode -Version 2.0

function Get-Qwen36BaselineDataRoot {
    param([string]$BasePath = '')
    if ([string]::IsNullOrWhiteSpace($BasePath)) {
        if ([string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) {
            throw 'LOCALAPPDATA is unavailable; the conversation store cannot choose a safe user-data location.'
        }
        $BasePath = Join-Path $env:LOCALAPPDATA 'LocalAI\Baseline'
    }
    return [System.IO.Path]::GetFullPath($BasePath)
}
function ConvertTo-Qwen36CompactJson {
    param([Parameter(Mandatory=$true)]$Value)
    return ConvertTo-Json -InputObject $Value -Depth 40 -Compress
}
function Get-Qwen36Sha256Bytes {
    param([Parameter(Mandatory=$true)][byte[]]$Bytes)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash($Bytes))).Replace('-','').ToLowerInvariant() }
    finally { $sha.Dispose() }
}
function Get-Qwen36Sha256Text {
    param([Parameter(Mandatory=$true)][string]$Text)
    $encoding = New-Object System.Text.UTF8Encoding($false)
    return Get-Qwen36Sha256Bytes -Bytes $encoding.GetBytes($Text)
}
function Write-Qwen36AtomicJson {
    param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)]$Value)
    $directory = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $directory -PathType Container)) { New-Item -ItemType Directory -Path $directory -Force | Out-Null }
    $nonce=[Guid]::NewGuid().ToString('N')
    $temporary = Join-Path $directory ('.' + [IO.Path]::GetFileName($Path) + '.' + $nonce + '.tmp')
    $backup = Join-Path $directory ('.' + [IO.Path]::GetFileName($Path) + '.' + $nonce + '.bak')
    $encoding = New-Object System.Text.UTF8Encoding($false)
    $bytes = $encoding.GetBytes((ConvertTo-Qwen36CompactJson -Value $Value))
    $replacementSucceeded=$false
    try {
        [IO.File]::WriteAllBytes($temporary,$bytes)
        if (Test-Path -LiteralPath $Path -PathType Leaf) { [IO.File]::Replace($temporary,$Path,$backup) }
        else { [IO.File]::Move($temporary,$Path) }
        $readBack = [IO.File]::ReadAllBytes($Path)
        if ((Get-Qwen36Sha256Bytes -Bytes $readBack) -ne (Get-Qwen36Sha256Bytes -Bytes $bytes)) { throw ('Atomic JSON readback hash mismatch: ' + $Path) }
        $replacementSucceeded=$true
    } finally {
        if (Test-Path -LiteralPath $temporary -PathType Leaf) { Remove-Item -LiteralPath $temporary -Force -ErrorAction SilentlyContinue }
        if ($replacementSucceeded -and (Test-Path -LiteralPath $backup -PathType Leaf)) { Remove-Item -LiteralPath $backup -Force -ErrorAction SilentlyContinue }
    }
}
function Get-Qwen36EventBaseRecord {
    param([Parameter(Mandatory=$true)]$Record)
    return [ordered]@{
        SchemaVersion=[int]$Record.SchemaVersion;Sequence=[int]$Record.Sequence;EventId=[string]$Record.EventId
        AtUtc=[string]$Record.AtUtc;EventType=[string]$Record.EventType;Data=$Record.Data
        PreviousEventSha256=[string]$Record.PreviousEventSha256
    }
}
function Read-Qwen36EventLog {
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
        $base = Get-Qwen36EventBaseRecord -Record $record
        $computed = Get-Qwen36Sha256Text -Text (ConvertTo-Qwen36CompactJson -Value $base)
        if ([string]$record.EventSha256 -cne $computed) { throw ('Event SHA-256 mismatch in append-only journal: ' + $Path) }
        [void]$records.Add($record);$previousHash=$computed;$expectedSequence++
    }
    return @($records.ToArray())
}
function Write-Qwen36AppendOnlyEvent {
    param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)][string]$EventType,[Parameter(Mandatory=$true)]$Data)
    $directory = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $directory -PathType Container)) { New-Item -ItemType Directory -Path $directory -Force | Out-Null }
    $existing = @(Read-Qwen36EventLog -Path $Path);$sequence=$existing.Count+1;$previousHash=''
    if ($existing.Count -gt 0) { $previousHash=[string]$existing[$existing.Count-1].EventSha256 }
    $base = [ordered]@{SchemaVersion=1;Sequence=$sequence;EventId=[Guid]::NewGuid().ToString('N');AtUtc=[DateTime]::UtcNow.ToString('o');EventType=$EventType;Data=$Data;PreviousEventSha256=$previousHash}
    $hash=Get-Qwen36Sha256Text -Text (ConvertTo-Qwen36CompactJson -Value $base)
    $record=[ordered]@{};foreach($key in $base.Keys){$record[$key]=$base[$key]};$record.EventSha256=$hash
    $line=(ConvertTo-Qwen36CompactJson -Value $record)+[Environment]::NewLine
    $encoding=New-Object System.Text.UTF8Encoding($false);$bytes=$encoding.GetBytes($line);$stream=$null
    try {$stream=[IO.File]::Open($Path,[IO.FileMode]::Append,[IO.FileAccess]::Write,[IO.FileShare]::Read);$stream.Write($bytes,0,$bytes.Length);$stream.Flush($true)}
    finally {if($null -ne $stream){$stream.Dispose()}}
    return [pscustomobject]$record
}
function Get-Qwen36ConversationDirectory {
    param([Parameter(Mandatory=$true)][string]$ConversationId,[string]$BasePath='')
    if ($ConversationId -notmatch '^[0-9a-fA-F]{32}$') { throw 'Conversation ID is malformed.' }
    return Join-Path (Join-Path (Get-Qwen36BaselineDataRoot -BasePath $BasePath) 'Conversations') $ConversationId
}
function New-Qwen36Conversation {
    param([string]$BasePath='',[string]$SystemPrompt='You are a helpful local assistant. Answer directly, distinguish facts from uncertainty, and do not invent unsupported details.',[int]$ContextTokens=4096)
    $profile=Get-Qwen36ContextProfile -ContextTokens $ContextTokens
    $root=Get-Qwen36BaselineDataRoot -BasePath $BasePath;$id=[Guid]::NewGuid().ToString('N')
    $directory=Join-Path (Join-Path $root 'Conversations') $id;New-Item -ItemType Directory -Path $directory -Force|Out-Null
    $now=[DateTime]::UtcNow.ToString('o')
    $metadata=[pscustomobject]@{SchemaVersion=1;ConversationId=$id;Status='Active';ModelId='Qwen3.6-35B-A3B-UD-Q2_K_XL';RuntimeId='RustingStrata-1.8.9-Vulkan';ContextTokens=$ContextTokens;ContextProfileId=[string]$profile.Id;ContextProfileStatus=[string]$profile.Status;SystemPrompt=$SystemPrompt;CreatedAtUtc=$now;UpdatedAtUtc=$now;LastRequestId='';StatusReason=''}
    Write-Qwen36AtomicJson -Path (Join-Path $directory 'conversation.json') -Value $metadata
    [void](Write-Qwen36AppendOnlyEvent -Path (Join-Path $directory 'events.jsonl') -EventType 'ConversationCreated' -Data ([ordered]@{ConversationId=$id;ModelId=$metadata.ModelId;RuntimeId=$metadata.RuntimeId;ContextTokens=$ContextTokens;ContextProfileId=[string]$profile.Id}))
    return Get-Qwen36Conversation -ConversationId $id -BasePath $root
}
function Get-Qwen36Conversation {
    param([Parameter(Mandatory=$true)][string]$ConversationId,[string]$BasePath='')
    $directory=Get-Qwen36ConversationDirectory -ConversationId $ConversationId -BasePath $BasePath
    $metadataPath=Join-Path $directory 'conversation.json';$eventsPath=Join-Path $directory 'events.jsonl'
    if(-not(Test-Path -LiteralPath $metadataPath -PathType Leaf)){throw ('Conversation metadata not found: '+$ConversationId)}
    $metadata=Get-Content -LiteralPath $metadataPath -Raw -Encoding UTF8|ConvertFrom-Json
    if([int]$metadata.SchemaVersion -ne 1 -or [string]$metadata.ConversationId -cne $ConversationId){throw 'Conversation metadata identity/schema mismatch.'}
    $contextTokens=4096
    if($null -ne $metadata.PSObject.Properties['ContextTokens']){$contextTokens=[int]$metadata.ContextTokens}
    $profile=Get-Qwen36ContextProfile -ContextTokens $contextTokens
    if($null -ne $metadata.PSObject.Properties['ContextProfileId'] -and [string]$metadata.ContextProfileId -cne [string]$profile.Id){throw 'Conversation context profile ID does not match its saved context token count.'}
    $events=@(Read-Qwen36EventLog -Path $eventsPath)
    if($events.Count -lt 1 -or [string]$events[0].EventType -cne 'ConversationCreated'){throw 'Conversation event history is missing its creation record.'}
    return [pscustomobject]@{Metadata=$metadata;Events=$events;Directory=$directory;EventsPath=$eventsPath;MetadataPath=$metadataPath}
}
function Get-Qwen36ConversationHistory {
    param([Parameter(Mandatory=$true)][string]$ConversationId,[string]$BasePath='')
    $conversation=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath;$messages=New-Object System.Collections.ArrayList
    foreach($event in $conversation.Events){
        if([string]$event.EventType -eq 'RequestResponseReceived'){
            [void]$messages.Add([ordered]@{role='user';content=[string]$event.Data.UserText})
            [void]$messages.Add([ordered]@{role='assistant';content=[string]$event.Data.AssistantText})
        }
    }
    return @($messages.ToArray())
}
function Add-Qwen36ConversationEvent {
    param([Parameter(Mandatory=$true)][string]$ConversationId,[Parameter(Mandatory=$true)][string]$EventType,[Parameter(Mandatory=$true)]$Data,[string]$BasePath='')
    $conversation=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
    if([string]$conversation.Metadata.Status -notin @('Active','ParityMismatch','OutcomeUnknown','RequestPending')){throw ('Conversation is not writable; status='+[string]$conversation.Metadata.Status)}
    return Write-Qwen36AppendOnlyEvent -Path $conversation.EventsPath -EventType $EventType -Data $Data
}
function Set-Qwen36ConversationStatus {
    param([Parameter(Mandatory=$true)][string]$ConversationId,[Parameter(Mandatory=$true)][string]$Status,[string]$Reason='',[string]$RequestId='',[string]$BasePath='')
    $conversation=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
    $conversation.Metadata.Status=$Status;$conversation.Metadata.StatusReason=$Reason;$conversation.Metadata.LastRequestId=$RequestId;$conversation.Metadata.UpdatedAtUtc=[DateTime]::UtcNow.ToString('o')
    Write-Qwen36AtomicJson -Path $conversation.MetadataPath -Value $conversation.Metadata
    [void](Write-Qwen36AppendOnlyEvent -Path $conversation.EventsPath -EventType 'ConversationStatusChanged' -Data ([ordered]@{Status=$Status;Reason=$Reason;RequestId=$RequestId}))
}

function Get-Qwen36ConversationRequestStatusHistory {
    param([Parameter(Mandatory=$true)]$Conversation,[Parameter(Mandatory=$true)][string]$RequestId)
    if($RequestId -notmatch '^[0-9a-fA-F]{32}$'){throw 'Conversation status-history RequestId is malformed.'}
    $statusEvents=@($Conversation.Events|Where-Object{
        if($_.EventType -ne 'ConversationStatusChanged'){return $false}
        $rid=if($null -ne $_.Data.PSObject.Properties['RequestId']){[string]$_.Data.RequestId}else{''}
        return ($rid -ceq $RequestId)
    })
    $pending=@($statusEvents|Where-Object{[string]$_.Data.Status -ceq 'RequestPending'})
    $unknown=@($statusEvents|Where-Object{[string]$_.Data.Status -ceq 'OutcomeUnknown'})
    $active=@($statusEvents|Where-Object{[string]$_.Data.Status -ceq 'Active'})
    $unsupported=@($statusEvents|Where-Object{[string]$_.Data.Status -cnotin @('RequestPending','OutcomeUnknown','Active')})
    $acknowledgementEvents=@($Conversation.Events|Where-Object{
        if($_.EventType -ne 'RequestOutcomeUnknownAcknowledged'){return $false}
        $rid=if($null -ne $_.Data.PSObject.Properties['RequestId']){[string]$_.Data.RequestId}else{''}
        return ($rid -ceq $RequestId)
    })
    $validAcknowledgements=@($acknowledgementEvents|Where-Object{
        $noRetryProperty=$_.Data.PSObject.Properties['NoRetry']
        return ($null -ne $noRetryProperty -and $noRetryProperty.Value -is [bool] -and [bool]$noRetryProperty.Value)
    })
    if($pending.Count -gt 1){throw ('Duplicate matching RequestPending status events exist for RequestId '+$RequestId+'.')}
    if($unknown.Count -gt 1){throw ('Duplicate matching OutcomeUnknown status events exist for RequestId '+$RequestId+'.')}
    if($active.Count -gt 1){throw ('Duplicate matching Active status events exist for RequestId '+$RequestId+'.')}
    if($acknowledgementEvents.Count -gt 1){throw ('Duplicate matching no-retry acknowledgement events exist for RequestId '+$RequestId+'.')}
    if($acknowledgementEvents.Count -eq 1 -and $validAcknowledgements.Count -ne 1){
        throw ('Matching no-retry acknowledgement is malformed for RequestId '+$RequestId+'.')
    }
    if($unsupported.Count -gt 0){throw ('Contradictory matching conversation status history exists for RequestId '+$RequestId+'.')}
    if($unknown.Count -eq 1){
        if($pending.Count -ne 1){
            throw ('OutcomeUnknown status lacks exactly one matching RequestPending status event for RequestId '+$RequestId+'.')
        }
        if([int]$pending[0].Sequence -ge [int]$unknown[0].Sequence){
            throw ('Contradictory matching conversation status order exists for RequestId '+$RequestId+'.')
        }
        if($acknowledgementEvents.Count -eq 1 -and [int]$unknown[0].Sequence -ge [int]$acknowledgementEvents[0].Sequence){
            throw ('No-retry acknowledgement precedes the matching OutcomeUnknown status for RequestId '+$RequestId+'.')
        }
        if($active.Count -eq 1){
            if($acknowledgementEvents.Count -ne 1){
                throw ('OutcomeUnknown-to-Active status transition lacks an explicit matching no-retry acknowledgement for RequestId '+$RequestId+'.')
            }
            if([int]$acknowledgementEvents[0].Sequence -ge [int]$active[0].Sequence){
                throw ('No-retry acknowledgement does not precede the matching Active status for RequestId '+$RequestId+'.')
            }
        }
    }else{
        if($acknowledgementEvents.Count -gt 0){
            throw ('No-retry acknowledgement exists without a matching OutcomeUnknown status for RequestId '+$RequestId+'.')
        }
        if($pending.Count -eq 1 -and $active.Count -eq 1 -and [int]$pending[0].Sequence -ge [int]$active[0].Sequence){
            throw ('Contradictory matching conversation status order exists for RequestId '+$RequestId+'.')
        }
    }
    return [pscustomobject]@{Events=$statusEvents;RequestPendingEvents=$pending;ActiveEvents=$active}
}

function Ensure-Qwen36ConversationActiveStatusEvent {
    param(
        [Parameter(Mandatory=$true)][string]$ConversationId,
        [Parameter(Mandatory=$true)][string]$RequestId,
        [string]$Reason='',
        [string]$BasePath='',
        [switch]$AllowPriorRequestIdentity
    )
    $conversation=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
    $history=Get-Qwen36ConversationRequestStatusHistory -Conversation $conversation -RequestId $RequestId

    if($AllowPriorRequestIdentity){
        if([string]$conversation.Metadata.Status -cne 'Active'){
            throw 'An acquired-only pre-prepare lease requires Active conversation metadata before status recovery.'
        }
        if($history.Events.Count -eq 0){
            if([string]$conversation.Metadata.LastRequestId -cne $RequestId){
                Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'Active' -Reason $Reason -RequestId $RequestId -BasePath $BasePath
            }else{
                [void](Write-Qwen36AppendOnlyEvent -Path $conversation.EventsPath -EventType 'ConversationStatusChanged' -Data ([ordered]@{Status='Active';Reason=$Reason;RequestId=$RequestId}))
            }
        }elseif($history.RequestPendingEvents.Count -eq 0 -and $history.ActiveEvents.Count -eq 1 -and
            [string]$conversation.Metadata.LastRequestId -ceq $RequestId){
            # The complete Active status write already survived an earlier recovery attempt.
        }else{
            throw 'Acquired-only lease has contradictory request-specific status history; the global lane remains blocked.'
        }
    }else{
        if([string]$conversation.Metadata.LastRequestId -cne $RequestId){
            throw 'Conversation metadata LastRequestId does not match the exact pre-dispatch request.'
        }
        if([string]$conversation.Metadata.Status -ceq 'RequestPending'){
            if($history.ActiveEvents.Count -ne 0){
                throw 'Conversation metadata is RequestPending but its request-specific journal already records Active.'
            }
            Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'Active' -Reason $Reason -RequestId $RequestId -BasePath $BasePath
        }elseif([string]$conversation.Metadata.Status -ceq 'Active'){
            if($history.ActiveEvents.Count -eq 0){
                # Metadata may have been written before the append-only status event failed.
                # Repair only the missing event; never rewrite metadata or duplicate history.
                [void](Write-Qwen36AppendOnlyEvent -Path $conversation.EventsPath -EventType 'ConversationStatusChanged' -Data ([ordered]@{Status='Active';Reason=$Reason;RequestId=$RequestId}))
            }
        }else{
            throw ('Conversation status cannot be reconciled to Active: '+[string]$conversation.Metadata.Status+'.')
        }
    }

    $verified=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
    $verifiedHistory=Get-Qwen36ConversationRequestStatusHistory -Conversation $verified -RequestId $RequestId
    if([string]$verified.Metadata.Status -cne 'Active' -or [string]$verified.Metadata.LastRequestId -cne $RequestId -or
       $verifiedHistory.ActiveEvents.Count -ne 1){
        throw 'Exact Active conversation metadata and one matching Active status event could not be verified.'
    }
    return $verified
}
function Confirm-Qwen36ConversationParityMismatch {
    param([Parameter(Mandatory=$true)][string]$ConversationId,[Parameter(Mandatory=$true)][string]$Confirmation,[string]$BasePath='')
    $required='I ACCEPT THAT TOKEN-COUNT PARITY WAS NOT VERIFIED FOR THIS CONVERSATION'
    if($Confirmation -cne $required){throw 'Explicit parity acknowledgement text did not match; conversation remains blocked.'}
    $conversation=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
    if([string]$conversation.Metadata.Status -cne 'ParityMismatch'){throw 'Conversation is not awaiting parity acknowledgement.'}
    [void](Write-Qwen36AppendOnlyEvent -Path $conversation.EventsPath -EventType 'ParityMismatchAcknowledged' -Data ([ordered]@{AcknowledgedAtUtc=[DateTime]::UtcNow.ToString('o')}))
    Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'Active' -Reason 'Operator explicitly accepted the recorded token-count parity mismatch.' -BasePath $BasePath
}
function Get-Qwen36ConversationList {
    param([string]$BasePath='')
    $root=Join-Path (Get-Qwen36BaselineDataRoot -BasePath $BasePath) 'Conversations'
    if(-not(Test-Path -LiteralPath $root -PathType Container)){return @()}
    $items=New-Object System.Collections.ArrayList
    foreach($directory in @(Get-ChildItem -LiteralPath $root -Directory|Sort-Object LastWriteTimeUtc -Descending)){
        $metadataPath=Join-Path $directory.FullName 'conversation.json'
        if(-not(Test-Path -LiteralPath $metadataPath -PathType Leaf)){continue}
        try{$metadata=Get-Content -LiteralPath $metadataPath -Raw -Encoding UTF8|ConvertFrom-Json;if([int]$metadata.SchemaVersion -eq 1 -and [string]$metadata.ConversationId -eq $directory.Name){$context=4096;if($null -ne $metadata.PSObject.Properties['ContextTokens']){$context=[int]$metadata.ContextTokens};$profile=Get-Qwen36ContextProfile -ContextTokens $context;[void]$items.Add([pscustomobject]@{ConversationId=[string]$metadata.ConversationId;Status=[string]$metadata.Status;UpdatedAtUtc=[string]$metadata.UpdatedAtUtc;StatusReason=[string]$metadata.StatusReason;ContextTokens=$context;ContextProfileId=[string]$profile.Id})}}
        catch{[void]$items.Add([pscustomobject]@{ConversationId=$directory.Name;Status='Corrupt';UpdatedAtUtc='';StatusReason=$_.Exception.Message;ContextTokens=$null;ContextProfileId='Unknown'})}
    }
    return @($items.ToArray())
}
