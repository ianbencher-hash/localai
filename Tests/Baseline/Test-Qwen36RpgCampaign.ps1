[CmdletBinding()]
param()
$ErrorActionPreference='Stop'
$repoRoot=(Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..\..')).Path
$moduleRoot=Join-Path $repoRoot 'LocalAI\Launcher\Modules\Qwen35Inference'
$baselineConversationStorePath=Join-Path $moduleRoot 'Qwen36BaselineConversationStore.ps1'
$baselineInteractiveLeasePath=Join-Path $moduleRoot 'Qwen36BaselineInteractiveLease.ps1'
$baselineChatPath=Join-Path $moduleRoot 'Qwen36BaselineChat.ps1'
$baselineCampaignStorePath=Join-Path $moduleRoot 'Qwen36BaselineCampaignStore.ps1'
$baselineRpgPath=Join-Path $moduleRoot 'Qwen36BaselineRpg.ps1'
$baselineModulePaths=@($baselineConversationStorePath,$baselineInteractiveLeasePath,$baselineChatPath,$baselineCampaignStorePath,$baselineRpgPath)
foreach($baselinePath in $baselineModulePaths){
    if(-not(Test-Path -LiteralPath $baselinePath -PathType Leaf)){throw ('Required baseline Qwen component is missing: '+$baselinePath)}
}
$rpgSource=Get-Content -LiteralPath $baselineRpgPath -Raw -Encoding UTF8
$finalizerDefinitionCount=@([regex]::Matches($rpgSource,'(?im)^function Complete-Qwen36RpgCampaignUnknownAcknowledgement [{]')).Count
if($finalizerDefinitionCount -ne 1){throw ('Expected exactly one production campaign no-retry finalizer definition; found '+$finalizerDefinitionCount+'.')}
# Match the real run.ps1 component dot-source order exactly. The RPG module is last.
. $baselineConversationStorePath
. $baselineInteractiveLeasePath
. $baselineChatPath
. $baselineCampaignStorePath
. $baselineRpgPath
if($null -eq (Get-Command Complete-Qwen36RpgCampaignUnknownAcknowledgement -ErrorAction SilentlyContinue)){
    throw 'The production campaign no-retry finalizer was not bound by the actual component load sequence.'
}
$assertions=0
function Assert-True {param([bool]$Condition,[string]$Message) if(-not $Condition){throw ('ASSERTION FAILED: '+$Message)};$script:assertions++}
function Assert-Throws {param([scriptblock]$Action,[string]$Message) $threw=$false;try{& $Action}catch{$threw=$true};Assert-True $threw $Message}

function New-TestQwen36RpgIsolatedBasePath {
    param([Parameter(Mandatory=$true)][string]$ParentRoot,[Parameter(Mandatory=$true)][string]$Label)
    $safeLabel=($Label -replace '[^A-Za-z0-9_-]','-')
    $path=Join-Path $ParentRoot ('isolated-'+$safeLabel+'-'+[Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $path -Force|Out-Null
    return $path
}

function Add-TestQwen36RpgContextPacketEvent {
    param(
        [Parameter(Mandatory=$true)]$Campaign,
        [Parameter(Mandatory=$true)][string]$TurnId,
        [Parameter(Mandatory=$true)][string]$PacketSha256,
        [string]$BasePath='',
        [string]$OperationId=''
    )
    if([string]::IsNullOrWhiteSpace($OperationId)){$OperationId='context-packet-'+$TurnId}
    [void](Write-Qwen36RpgCampaignEvent -CampaignId $Campaign.Metadata.CampaignId -EventType 'RpgContextPacketPrepared' -Data ([ordered]@{
        TurnId=$TurnId;PacketVersion=1;PacketSha256=$PacketSha256
        IncludedSourceEventIds=@();ReferencedStateSourceEventIds=@();RecentSourceWindowEventIds=@()
        IncludedSourceEventReasons=@();ExcludedSourceEventIds=@();ExcludedReason=''
        SelectionPolicy='SyntheticFixture';RecentHistoryCount=0
    }) -OperationId $OperationId -BasePath $BasePath)
}

function New-TestQwen36RpgUnknownTurnFixture {
    param([Parameter(Mandatory=$true)]$Campaign,[Parameter(Mandatory=$true)][string]$RequestId,[string]$BasePath='')
    $conversationId=[string]$Campaign.Metadata.ConversationId
    if($RequestId -notmatch '^[0-9a-fA-F]{32}$'){throw 'Test unknown-outcome fixture requires a 32-character RequestId.'}
    $turnId=[Guid]::NewGuid().ToString('N')
    $contextSha=('a'*64)
    $player=Write-Qwen36RpgCampaignEvent -CampaignId $Campaign.Metadata.CampaignId -EventType 'PlayerTurnPrepared' -Data ([ordered]@{
        TurnId=$turnId
        PlayerText='Synthetic prepared Dalen action.'
        Actor='UserControlledDalen'
    }) -OperationId ('fixture-player-'+$RequestId) -BasePath $BasePath
    Add-TestQwen36RpgContextPacketEvent -Campaign $Campaign -TurnId $turnId -PacketSha256 $contextSha -BasePath $BasePath
    [void](Write-Qwen36RpgCampaignEvent -CampaignId $Campaign.Metadata.CampaignId -EventType 'CampaignTurnRequestLinked' -Data ([ordered]@{
        RequestId=$RequestId
        ConversationId=$conversationId
        TurnId=$turnId
        PlayerTurnEventId=[string]$player.EventId
        ContextPacketSha256=$contextSha
    }) -OperationId ('fixture-link-'+$RequestId) -BasePath $BasePath)
    $leaseIdentity=[ordered]@{
        RequestId=$RequestId
        ConversationId=$conversationId
        LeaseId=[Guid]::NewGuid().ToString('N')
        DispatchId=[Guid]::NewGuid().ToString('N')
        OwnerPid=1234
        OwnerThreadId=5678
        OwnerProcessStartTimeUtc=[DateTime]::UtcNow.ToString('o')
        PayloadSha256=('b'*64)
    }
    [void](Write-Qwen36RpgCampaignEvent -CampaignId $Campaign.Metadata.CampaignId -EventType 'CampaignTurnOutcomeUnknown' -Data ([ordered]@{
        RequestId=$RequestId
        ConversationId=$conversationId
        TurnId=$turnId
        PlayerTurnEventId=[string]$player.EventId
        LeaseIdentity=$leaseIdentity
        NoReplay=$true
        Reason='Synthetic unknown outcome fixture.'
    }) -OperationId ('fixture-unknown-'+$RequestId) -BasePath $BasePath)
    return [pscustomobject]@{RequestId=$RequestId;ConversationId=$conversationId;TurnId=$turnId;PlayerTurnEventId=[string]$player.EventId;LeaseIdentity=$leaseIdentity}
}

function New-TestQwen36RpgLeaseIdentityEvidence {
    param([Parameter(Mandatory=$true)]$Fixture)
    $lease=[pscustomobject]@{
        RequestId=[string]$Fixture.LeaseIdentity.RequestId
        ConversationId=[string]$Fixture.LeaseIdentity.ConversationId
        LeaseId=[string]$Fixture.LeaseIdentity.LeaseId
        DispatchId=[string]$Fixture.LeaseIdentity.DispatchId
        OwnerPid=[int]$Fixture.LeaseIdentity.OwnerPid
        OwnerThreadId=[int]$Fixture.LeaseIdentity.OwnerThreadId
        OwnerProcessStartTimeUtc=[string]$Fixture.LeaseIdentity.OwnerProcessStartTimeUtc
        PayloadSha256=[string]$Fixture.LeaseIdentity.PayloadSha256
    }
    $acquired=[pscustomobject]@{
        EventType='InteractiveLeaseAcquired'
        Sequence=1
        Data=[pscustomobject]@{
            RequestId=$lease.RequestId;ConversationId=$lease.ConversationId;LeaseId=$lease.LeaseId
            OwnerPid=$lease.OwnerPid;OwnerThreadId=$lease.OwnerThreadId
            OwnerProcessStartTimeUtc=$lease.OwnerProcessStartTimeUtc;PayloadSha256=$lease.PayloadSha256
        }
    }
    $dispatch=[pscustomobject]@{
        EventType='InteractiveDispatchStarted'
        Sequence=2
        Data=[pscustomobject]@{
            RequestId=$lease.RequestId;ConversationId=$lease.ConversationId;DispatchId=$lease.DispatchId
            PayloadSha256=$lease.PayloadSha256;Route='/v1/chat/completions'
        }
    }
    return [pscustomobject]@{Lease=$lease;LeaseEvents=@($acquired,$dispatch)}
}

function New-TestQwen36RpgAcknowledgedFinalizationFixture {
    param(
        [Parameter(Mandatory=$true)]$Campaign,
        [Parameter(Mandatory=$true)][string]$BasePath,
        [ValidateSet('Valid','ZeroLinks','DuplicateLinks','ContradictoryLink','MissingPacket','DuplicatePacket','MismatchedPacket')]
        [string]$EvidenceMode='Valid',
        [switch]$Historical
    )
    $requestId=[Guid]::NewGuid().ToString('N')
    $conversationId=[string]$Campaign.Metadata.ConversationId
    $leaseId=[Guid]::NewGuid().ToString('N')
    $dispatchId=[Guid]::NewGuid().ToString('N')
    $payloadSha=('9'*64)
    $ownerPid=2468
    $ownerThreadId=1357
    $processStart=[DateTime]::UtcNow.ToString('o')
    $leaseRecord=[pscustomobject]@{
        RequestId=$requestId;ConversationId=$conversationId;LeaseId=$leaseId;DispatchId=$dispatchId
        OwnerPid=$ownerPid;OwnerThreadId=$ownerThreadId;OwnerProcessStartTimeUtc=$processStart
        PayloadSha256=$payloadSha;Status='OutcomeUnknown';AcquiredAtUtc=''
        RequestBytesCommitted=0;Reason='Synthetic persisted finalization fixture.'
    }

    $player=Write-Qwen36RpgCampaignEvent -CampaignId $Campaign.Metadata.CampaignId -EventType 'PlayerTurnPrepared' -Data ([ordered]@{
        TurnId=([Guid]::NewGuid().ToString('N'));TurnNumber=1;PlayerText='Synthetic finalization player action.';Actor='UserControlledDalen'
    }) -OperationId ('finalize-player-'+$requestId) -BasePath $BasePath
    $turnId=[string]$player.Data.TurnId
    $packetSha=('8'*64)
    $packetEventSha=if($EvidenceMode -ceq 'MismatchedPacket'){('d'*64)}else{$packetSha}
    if($EvidenceMode -cne 'MissingPacket'){
        Add-TestQwen36RpgContextPacketEvent -Campaign $Campaign -TurnId $turnId -PacketSha256 $packetEventSha -BasePath $BasePath -OperationId ('finalize-packet-'+$requestId)
        if($EvidenceMode -ceq 'DuplicatePacket'){
            Add-TestQwen36RpgContextPacketEvent -Campaign $Campaign -TurnId $turnId -PacketSha256 $packetEventSha -BasePath $BasePath -OperationId ('finalize-packet-duplicate-'+$requestId)
        }
    }
    if($EvidenceMode -cne 'ZeroLinks'){
        [void](Write-Qwen36RpgCampaignEvent -CampaignId $Campaign.Metadata.CampaignId -EventType 'CampaignTurnRequestLinked' -Data ([ordered]@{
            RequestId=$requestId;ConversationId=$conversationId;TurnId=$turnId
            PlayerTurnEventId=[string]$player.EventId;ContextPacketSha256=$packetSha
        }) -OperationId ('finalize-link-'+$requestId) -BasePath $BasePath)
        if($EvidenceMode -in @('DuplicateLinks','ContradictoryLink')){
            $extraConversationId=if($EvidenceMode -ceq 'DuplicateLinks'){$conversationId}else{[Guid]::NewGuid().ToString('N')}
            [void](Write-Qwen36RpgCampaignEvent -CampaignId $Campaign.Metadata.CampaignId -EventType 'CampaignTurnRequestLinked' -Data ([ordered]@{
                RequestId=$requestId;ConversationId=$extraConversationId;TurnId=$turnId
                PlayerTurnEventId=([Guid]::NewGuid().ToString('N'));ContextPacketSha256=$packetSha
            }) -OperationId ('finalize-link-extra-'+$EvidenceMode+'-'+$requestId) -BasePath $BasePath)
        }
    }

    $leasePaths=Get-Qwen36LeasePaths -BasePath $BasePath
    $acquiredData=[ordered]@{
        RequestId=$requestId;ConversationId=$conversationId;LeaseId=$leaseId
        OwnerPid=$ownerPid;OwnerThreadId=$ownerThreadId;OwnerProcessStartTimeUtc=$processStart
        PayloadSha256=$payloadSha
    }
    $acquired=Write-Qwen36LeaseEvent -BasePath $BasePath -EventType 'InteractiveLeaseAcquired' -Data $acquiredData
    $acquiredAt=[string]$acquired.AtUtc
    $leaseRecord.AcquiredAtUtc=$acquiredAt

    $conversationDirectory=Get-Qwen36ConversationDirectory -ConversationId $conversationId -BasePath $BasePath
    $conversationEventsPath=Join-Path $conversationDirectory 'events.jsonl'
    [void](Write-Qwen36AppendOnlyEvent -Path $conversationEventsPath -EventType 'RequestPrepared' -Data ([ordered]@{
        RequestId=$requestId;UserText='Synthetic finalization request.';RequestSha256=$payloadSha
        RequestBytes=128;NoAutomaticRetry=$true
    }))
    Set-Qwen36ConversationStatus -ConversationId $conversationId -Status 'RequestPending' -Reason 'Synthetic request prepared.' -RequestId $requestId -BasePath $BasePath

    [void](Write-Qwen36LeaseEvent -BasePath $BasePath -EventType 'InteractiveDispatchStarted' -Data ([ordered]@{
        RequestId=$requestId;ConversationId=$conversationId;DispatchId=$dispatchId
        PayloadSha256=$payloadSha;Route='/v1/chat/completions'
    }))
    [void](Write-Qwen36AppendOnlyEvent -Path $conversationEventsPath -EventType 'RequestOutcomeUnknown' -Data ([ordered]@{
        RequestId=$requestId;ConversationId=$conversationId;DispatchId=$dispatchId
        Reason='Synthetic dispatched request outcome unknown.'
    }))
    Set-Qwen36ConversationStatus -ConversationId $conversationId -Status 'OutcomeUnknown' -Reason 'Synthetic dispatched request outcome unknown.' -RequestId $requestId -BasePath $BasePath
    [void](Write-Qwen36LeaseEvent -BasePath $BasePath -EventType 'InteractiveOutcomeUnknown' -Data ([ordered]@{
        RequestId=$requestId;ConversationId=$conversationId;LeaseId=$leaseId;DispatchId=$dispatchId
        Reason='Synthetic request owner exited after dispatch.'
    }))
    [void](Write-Qwen36RpgCampaignEvent -CampaignId $Campaign.Metadata.CampaignId -EventType 'CampaignTurnOutcomeUnknown' -Data ([ordered]@{
        RequestId=$requestId;ConversationId=$conversationId;TurnId=$turnId
        PlayerTurnEventId=[string]$player.EventId;LeaseIdentity=$leaseRecord
        NoReplay=$true;Reason='Synthetic persisted no-retry finalization fixture.'
    }) -OperationId ('finalize-unknown-'+$requestId) -BasePath $BasePath)

    [void](Write-Qwen36LeaseEvent -BasePath $BasePath -EventType 'UnknownOutcomeAcknowledgedWithoutRetry' -Data ([ordered]@{
        RequestId=$requestId;ConversationId=$conversationId;LeaseId=$leaseId;DispatchId=$dispatchId
        NoRetry=$true;AcknowledgedAtUtc=[DateTime]::UtcNow.ToString('o')
    }))
    [void](Write-Qwen36AppendOnlyEvent -Path $conversationEventsPath -EventType 'RequestOutcomeUnknownAcknowledged' -Data ([ordered]@{
        RequestId=$requestId;ConversationId=$conversationId;LeaseId=$leaseId;DispatchId=$dispatchId
        NoRetry=$true;AcknowledgedAtUtc=[DateTime]::UtcNow.ToString('o')
    }))
    Set-Qwen36ConversationStatus -ConversationId $conversationId -Status 'Active' -Reason 'Synthetic exact no-retry acknowledgement.' -RequestId $requestId -BasePath $BasePath

    $active=[pscustomobject]@{
        SchemaVersion=1;Status='OutcomeUnknown';RequestId=$requestId;ConversationId=$conversationId
        LeaseId=$leaseId;DispatchId=$dispatchId;OwnerPid=$ownerPid;OwnerThreadId=$ownerThreadId
        OwnerProcessStartTimeUtc=$processStart;AcquiredAtUtc=$acquiredAt;PayloadSha256=$payloadSha
        RequestBytesCommitted=0;Reason='Synthetic unknown outcome awaiting finalization.'
    }
    [void](New-Item -ItemType Directory -Path $leasePaths.ArchivePath -Force)
    Write-Qwen36AtomicJson -Path (Join-Path $leasePaths.ArchivePath ($requestId+'.unknown.json')) -Value $active

    if($Historical){
        $newerRequestId=[Guid]::NewGuid().ToString('N')
        $newerLeaseId=[Guid]::NewGuid().ToString('N')
        $newerPayloadSha=('7'*64)
        $newerProcessStart=[DateTime]::UtcNow.ToString('o')
        $newerAcquired=Write-Qwen36LeaseEvent -BasePath $BasePath -EventType 'InteractiveLeaseAcquired' -Data ([ordered]@{
            RequestId=$newerRequestId;ConversationId=$conversationId;LeaseId=$newerLeaseId
            OwnerPid=9876;OwnerThreadId=6789;OwnerProcessStartTimeUtc=$newerProcessStart
            PayloadSha256=$newerPayloadSha
        })
        [void](Write-Qwen36AppendOnlyEvent -Path $conversationEventsPath -EventType 'RequestPrepared' -Data ([ordered]@{
            RequestId=$newerRequestId;UserText='Synthetic newer request.';RequestSha256=$newerPayloadSha
            RequestBytes=32;NoAutomaticRetry=$true
        }))
        Set-Qwen36ConversationStatus -ConversationId $conversationId -Status 'RequestPending' -Reason 'Synthetic newer request pending.' -RequestId $newerRequestId -BasePath $BasePath
        $newerLease=[pscustomobject]@{
            SchemaVersion=1;Status='Acquired';RequestId=$newerRequestId;ConversationId=$conversationId
            LeaseId=$newerLeaseId;DispatchId=''
            OwnerPid=9876;OwnerThreadId=6789;OwnerProcessStartTimeUtc=$newerProcessStart
            AcquiredAtUtc=[string]$newerAcquired.AtUtc;PayloadSha256=$newerPayloadSha
            RequestBytesCommitted=0;Reason='Newer active lease must not be altered.'
        }
        Set-Qwen36LeaseActive -State $newerLease -BasePath $BasePath
        return [pscustomobject]@{
            RequestId=$requestId;ConversationId=$conversationId;TurnId=$turnId
            ContextPacketSha256=$packetSha;PacketEventSha256=$packetEventSha;LeaseIdentity=$leaseRecord
            NewerRequestId=$newerRequestId;NewerLease=$newerLease
        }
    }

    Set-Qwen36LeaseActive -State $active -BasePath $BasePath
    return [pscustomobject]@{
        RequestId=$requestId;ConversationId=$conversationId;TurnId=$turnId
        ContextPacketSha256=$packetSha;PacketEventSha256=$packetEventSha;LeaseIdentity=$leaseRecord;Active=$active
    }
}
function New-TestQwen36RpgPreDispatchLeaseFixture {
    param(
        [Parameter(Mandatory=$true)]$Campaign,
        [string]$BasePath='',
        [string]$PacketEventSha256='',
        [switch]$OmitPacketEvent
    )
    $requestId=[Guid]::NewGuid().ToString('N')
    $conversationId=[string]$Campaign.Metadata.ConversationId
    $turnId=[Guid]::NewGuid().ToString('N')
    $contextSha=('e'*64)
    $packetEventSha=if([string]::IsNullOrWhiteSpace($PacketEventSha256)){$contextSha}else{$PacketEventSha256}
    $player=Write-Qwen36RpgCampaignEvent -CampaignId $Campaign.Metadata.CampaignId -EventType 'PlayerTurnPrepared' -Data ([ordered]@{
        TurnId=$turnId;TurnNumber=1;PlayerText='Synthetic pre-dispatch rejected turn.';Actor='UserControlledDalen'
    }) -OperationId ('pre-dispatch-player-'+$requestId) -BasePath $BasePath
    if(-not $OmitPacketEvent){
        Add-TestQwen36RpgContextPacketEvent -Campaign $Campaign -TurnId $turnId -PacketSha256 $packetEventSha -BasePath $BasePath -OperationId ('pre-dispatch-packet-'+$requestId)
    }
    [void](Write-Qwen36RpgCampaignEvent -CampaignId $Campaign.Metadata.CampaignId -EventType 'CampaignTurnRequestLinked' -Data ([ordered]@{
        RequestId=$requestId;ConversationId=$conversationId;TurnId=$turnId
        PlayerTurnEventId=[string]$player.EventId;ContextPacketSha256=$contextSha
    }) -OperationId ('pre-dispatch-link-'+$requestId) -BasePath $BasePath)
    [void](Add-Qwen36ConversationEvent -ConversationId $conversationId -EventType 'RequestRejectedBeforeDispatch' -Data ([ordered]@{
        RequestId=$requestId;NoAutomaticRetry=$true;Reason='Synthetic owner exit before dispatch.'
    }) -BasePath $BasePath)
    [void](Ensure-Qwen36ConversationActiveStatusEvent -ConversationId $conversationId -RequestId $requestId -Reason 'Synthetic owner exit before dispatch.' -BasePath $BasePath -AllowPriorRequestIdentity)
    $lease=[pscustomobject]@{
        Status='Acquired';RequestId=$requestId;ConversationId=$conversationId
        LeaseId=[Guid]::NewGuid().ToString('N');DispatchId=''
        OwnerPid=2345;OwnerThreadId=6789;OwnerProcessStartTimeUtc=[DateTime]::UtcNow.ToString('o')
        PayloadSha256=('f'*64)
    }
    $events=@(
        [pscustomobject]@{EventType='InteractiveLeaseAcquired';Sequence=1;Data=[pscustomobject]@{
            RequestId=$requestId;ConversationId=$conversationId;LeaseId=$lease.LeaseId
            OwnerPid=$lease.OwnerPid;OwnerThreadId=$lease.OwnerThreadId
            OwnerProcessStartTimeUtc=$lease.OwnerProcessStartTimeUtc;PayloadSha256=$lease.PayloadSha256
        }},
        [pscustomobject]@{EventType='LeaseRejectedBeforeDispatch';Sequence=2;Data=[pscustomobject]@{
            RequestId=$requestId;ConversationId=$conversationId;LeaseId=$lease.LeaseId
        }}
    )
    return [pscustomobject]@{
        RequestId=$requestId;ConversationId=$conversationId;TurnId=$turnId
        PlayerTurnEventId=[string]$player.EventId;ContextPacketSha256=$contextSha;PacketEventSha256=$packetEventSha
        Lease=$lease;LeaseEvents=$events
    }
}
function New-TestQwen36RpgAbandonedLeaseFixture {
    param(
        [Parameter(Mandatory=$true)]$Campaign,
        [string]$BasePath='',
        [string]$PacketEventSha256='',
        [switch]$OmitPacketEvent
    )
    $requestId=[Guid]::NewGuid().ToString('N')
    $conversationId=[string]$Campaign.Metadata.ConversationId
    $turnId=[Guid]::NewGuid().ToString('N')
    $contextSha=('c'*64)
    $packetEventSha=if([string]::IsNullOrWhiteSpace($PacketEventSha256)){$contextSha}else{$PacketEventSha256}
    $player=Write-Qwen36RpgCampaignEvent -CampaignId $Campaign.Metadata.CampaignId -EventType 'PlayerTurnPrepared' -Data ([ordered]@{
        TurnId=$turnId;TurnNumber=1;PlayerText='Synthetic abandoned turn.';Actor='UserControlledDalen'
    }) -OperationId ('abandoned-player-'+$requestId) -BasePath $BasePath
    if(-not $OmitPacketEvent){
        Add-TestQwen36RpgContextPacketEvent -Campaign $Campaign -TurnId $turnId -PacketSha256 $packetEventSha -BasePath $BasePath -OperationId ('abandoned-packet-'+$requestId)
    }
    [void](Write-Qwen36RpgCampaignEvent -CampaignId $Campaign.Metadata.CampaignId -EventType 'CampaignTurnRequestLinked' -Data ([ordered]@{
        RequestId=$requestId;ConversationId=$conversationId;TurnId=$turnId
        PlayerTurnEventId=[string]$player.EventId;ContextPacketSha256=$contextSha
    }) -OperationId ('abandoned-link-'+$requestId) -BasePath $BasePath)
    $lease=[pscustomobject]@{
        Status='OutcomeUnknown';RequestId=$requestId;ConversationId=$conversationId
        LeaseId=[Guid]::NewGuid().ToString('N');DispatchId=[Guid]::NewGuid().ToString('N')
        OwnerPid=1234;OwnerThreadId=5678;OwnerProcessStartTimeUtc=[DateTime]::UtcNow.ToString('o')
        PayloadSha256=('d'*64)
    }
    $events=@(
        [pscustomobject]@{EventType='InteractiveLeaseAcquired';Sequence=1;Data=[pscustomobject]@{
            RequestId=$requestId;ConversationId=$conversationId;LeaseId=$lease.LeaseId
            OwnerPid=$lease.OwnerPid;OwnerThreadId=$lease.OwnerThreadId
            OwnerProcessStartTimeUtc=$lease.OwnerProcessStartTimeUtc;PayloadSha256=$lease.PayloadSha256
        }},
        [pscustomobject]@{EventType='InteractiveDispatchStarted';Sequence=2;Data=[pscustomobject]@{
            RequestId=$requestId;ConversationId=$conversationId;DispatchId=$lease.DispatchId
            PayloadSha256=$lease.PayloadSha256;Route='/v1/chat/completions'
        }}
    )
    return [pscustomobject]@{
        RequestId=$requestId;ConversationId=$conversationId;TurnId=$turnId
        PlayerTurnEventId=[string]$player.EventId;ContextPacketSha256=$contextSha;PacketEventSha256=$packetEventSha
        Lease=$lease;LeaseEvents=$events
    }
}
function Get-Qwen36RpgTurnConstructionSnapshot {
    param([Parameter(Mandatory=$true)]$Campaign,[string]$TurnId='',[string]$BasePath='')
    $executionEvents=@()
    if($null -ne $Campaign.ExecutionProvenance){$executionEvents=@($Campaign.ExecutionProvenance.Events)}
    $paths=Get-Qwen36RpgCampaignPaths -CampaignId ([string]$Campaign.Metadata.CampaignId) -BasePath $BasePath
    $fileSnapshots=[ordered]@{}
    foreach($entry in @(
        [pscustomobject]@{Name='MetadataFile';Path=$paths.MetadataPath},
        [pscustomobject]@{Name='EventsFile';Path=$paths.EventsPath},
        [pscustomobject]@{Name='ProjectionFile';Path=$paths.ProjectionPath},
        [pscustomobject]@{Name='ExecutionFile';Path=$paths.ExecutionPath}
    )){
        if(Test-Path -LiteralPath $entry.Path -PathType Leaf){
            $fileSnapshots[$entry.Name]=[Convert]::ToBase64String([IO.File]::ReadAllBytes($entry.Path))
        }else{
            $fileSnapshots[$entry.Name]='<missing>'
        }
    }
    return [pscustomobject]@{
        MetadataJson=(ConvertTo-Qwen36CompactJson -Value $Campaign.Metadata)
        EventsJson=(ConvertTo-Qwen36CompactJson -Value @($Campaign.Events))
        ProjectionJson=(ConvertTo-Qwen36CompactJson -Value $Campaign.Projection)
        ExecutionEventsJson=(ConvertTo-Qwen36CompactJson -Value $executionEvents)
        MetadataFile=$fileSnapshots.MetadataFile
        EventsFile=$fileSnapshots.EventsFile
        ProjectionFile=$fileSnapshots.ProjectionFile
        ExecutionFile=$fileSnapshots.ExecutionFile
        EventCount=@($Campaign.Events).Count
        ExecutionEventCount=@($executionEvents).Count
        CompletedCount=@($Campaign.Events|Where-Object{$_.EventType -eq 'CampaignTurnCompleted'}).Count
        StoredProposalCount=@($Campaign.Events|Where-Object{$_.EventType -eq 'StateProposalStored'}).Count
        CompletionIntentCount=@($executionEvents|Where-Object{$_.EventType -eq 'TurnCompletionIntentRecorded'}).Count
        PlayerPreparedCount=@($Campaign.Events|Where-Object{$_.EventType -eq 'PlayerTurnPrepared' -and [string]$_.Data.TurnId -ceq $TurnId}).Count
        PacketPreparedCount=@($Campaign.Events|Where-Object{$_.EventType -eq 'RpgContextPacketPrepared' -and [string]$_.Data.TurnId -ceq $TurnId}).Count
    }
}
function Test-Qwen36RpgTurnConstructionSnapshot {
    param([Parameter(Mandatory=$true)]$Before,[Parameter(Mandatory=$true)]$After)
    foreach($name in @('MetadataJson','EventsJson','ProjectionJson','ExecutionEventsJson','MetadataFile','EventsFile','ProjectionFile','ExecutionFile','EventCount','ExecutionEventCount','CompletedCount','StoredProposalCount','CompletionIntentCount','PlayerPreparedCount','PacketPreparedCount')){
        $beforeProperty=$Before.PSObject.Properties[$name]
        $afterProperty=$After.PSObject.Properties[$name]
        $beforeValue=if($null -eq $beforeProperty){''}else{[string]$beforeProperty.Value}
        $afterValue=if($null -eq $afterProperty){''}else{[string]$afterProperty.Value}
        if($beforeValue -cne $afterValue){return $false}
    }
    return $true
}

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
    $committedRejectHashes=@($afterConfirm.Events|ForEach-Object{[string]$_.EventSha256})
    Assert-Throws { Reject-Qwen36RpgStateProposal -CampaignId $id -ProposalId $stored.ProposalId -BasePath $root } 'A committed proposal cannot be changed to Rejected.'
    $afterCommittedReject=Get-Qwen36RpgCampaign -CampaignId $id -BasePath $root
    Assert-True (@($afterCommittedReject.Events|ForEach-Object{[string]$_.EventSha256}) -join ',' -ceq ($committedRejectHashes -join ',')) 'Rejecting a committed proposal appends no event and preserves every existing event hash.'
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

    $unrelatedPlayerEvent=Write-Qwen36RpgCampaignEvent -CampaignId $id -EventType 'PlayerTurnPrepared' -Data ([ordered]@{TurnId='unrelated-player-source';PlayerText='I ask whether the vendor accepts credits.';Actor='UserControlledDalen'}) -OperationId 'unrelated-player-source' -BasePath $root
    $narrationEvidenceEvent=Write-Qwen36RpgCampaignEvent -CampaignId $id -EventType 'NarrationEvidenceRecorded' -Data ([ordered]@{Narration='Dalen pays the vendor 5 credits for the docking pass.'}) -OperationId 'narration-credit-evidence' -BasePath $root
    $mixedCreditProposal=[ordered]@{operation='RecordCreditTransaction';data=[ordered]@{Type='Debit';Amount=5;Payer='Dalen';Payee='vendor';Reason='docking pass'};source_event_ids=@([string]$unrelatedPlayerEvent.EventId,[string]$narrationEvidenceEvent.EventId);evidence_quote='Dalen pays the vendor 5 credits for the docking pass'}
    $mixedCreditStored=Store-Qwen36RpgStateProposal -CampaignId $id -Proposal $mixedCreditProposal -BasePath $root
    Assert-True ($mixedCreditStored.Status -eq 'Invalid') 'An unrelated PlayerTurnPrepared ID cannot lend player authority to model narration evidence.'

    $negatedPlayerEvent=Write-Qwen36RpgCampaignEvent -CampaignId $id -EventType 'PlayerTurnPrepared' -Data ([ordered]@{TurnId='negated-credit-player-source';PlayerText='I did not pay the vendor 5 credits for the docking pass.';Actor='UserControlledDalen'}) -OperationId 'negated-credit-player-source' -BasePath $root
    $negatedCreditProposal=[ordered]@{operation='RecordCreditTransaction';data=[ordered]@{Type='Debit';Amount=5;Payer='Dalen';Payee='vendor';Reason='docking pass'};source_event_ids=@([string]$negatedPlayerEvent.EventId);evidence_quote='I did not pay the vendor 5 credits for the docking pass'}
    $negatedCreditStored=Store-Qwen36RpgStateProposal -CampaignId $id -Proposal $negatedCreditProposal -BasePath $root
    Assert-True ($negatedCreditStored.Status -eq 'Invalid') 'A negated player action cannot be converted into a positive Dalen debit.'

    $uncertainPlayerEvent=Write-Qwen36RpgCampaignEvent -CampaignId $id -EventType 'PlayerTurnPrepared' -Data ([ordered]@{TurnId='uncertain-credit-player-source';PlayerText='Maybe I paid the vendor 5 credits for the docking pass.';Actor='UserControlledDalen'}) -OperationId 'uncertain-credit-player-source' -BasePath $root
    $uncertainCreditProposal=[ordered]@{operation='RecordCreditTransaction';data=[ordered]@{Type='Debit';Amount=5;Payer='Dalen';Payee='vendor';Reason='docking pass'};source_event_ids=@([string]$uncertainPlayerEvent.EventId);evidence_quote='Maybe I paid the vendor 5 credits for the docking pass'}
    $uncertainCreditStored=Store-Qwen36RpgStateProposal -CampaignId $id -Proposal $uncertainCreditProposal -BasePath $root
    Assert-True ($uncertainCreditStored.Status -eq 'Invalid') 'An uncertain player action cannot be converted into a Dalen debit.'

    $wrongDirectionProposal=[ordered]@{operation='RecordCreditTransaction';data=[ordered]@{Type='Credit';Amount=5;Payer='Dalen';Payee='vendor';Reason='docking pass'};source_event_ids=@([string]$creditEvent.EventId);evidence_quote='I hand the vendor 5 credits for the docking pass'}
    $wrongDirectionStored=Store-Qwen36RpgStateProposal -CampaignId $id -Proposal $wrongDirectionProposal -BasePath $root
    Assert-True ($wrongDirectionStored.Status -eq 'Invalid') 'A Dalen-payer transaction cannot reverse the Debit/Credit direction.'

    $incomingPlayerEvent=Write-Qwen36RpgCampaignEvent -CampaignId $id -EventType 'PlayerTurnPrepared' -Data ([ordered]@{TurnId='incoming-credit-player-source';PlayerText='The vendor hands me 5 credits for the docking pass.';Actor='UserControlledDalen'}) -OperationId 'incoming-credit-player-source' -BasePath $root
    $incomingCreditProposal=[ordered]@{operation='RecordCreditTransaction';data=[ordered]@{Type='Credit';Amount=5;Payer='vendor';Payee='Dalen';Reason='docking pass'};source_event_ids=@([string]$incomingPlayerEvent.EventId);evidence_quote='The vendor hands me 5 credits for the docking pass'}
    $incomingCreditStored=Store-Qwen36RpgStateProposal -CampaignId $id -Proposal $incomingCreditProposal -BasePath $root
    Assert-True ($incomingCreditStored.Status -eq 'PendingConfirmation') 'An affirmative user-authored receipt can record a credit paid to Dalen with the correct Credit direction.'

    $wrongPayerProposal=[ordered]@{operation='RecordCreditTransaction';data=[ordered]@{Type='Credit';Amount=5;Payer='Mara';Payee='Dalen';Reason='docking pass'};source_event_ids=@([string]$incomingPlayerEvent.EventId);evidence_quote='The vendor hands me 5 credits for the docking pass'}
    $wrongPayerStored=Store-Qwen36RpgStateProposal -CampaignId $id -Proposal $wrongPayerProposal -BasePath $root
    Assert-True ($wrongPayerStored.Status -eq 'Invalid') 'A non-Dalen payer must be identified in the exact evidence quote; payer attribution cannot be reassigned to Mara.'

    $npcTransferEvent=Write-Qwen36RpgCampaignEvent -CampaignId $id -EventType 'PlayerTurnPrepared' -Data ([ordered]@{TurnId='npc-transfer-source';PlayerText='I watch Mara pay Sella 5 credits for the docking pass.';Actor='UserControlledDalen'}) -OperationId 'npc-transfer-source' -BasePath $root
    $npcTransferProposal=[ordered]@{operation='RecordCreditTransaction';data=[ordered]@{Type='Debit';Amount=5;Payer='Mara';Payee='Sella';Reason='docking pass'};source_event_ids=@([string]$npcTransferEvent.EventId);evidence_quote='Mara pay Sella 5 credits for the docking pass'}
    $npcTransferStored=Store-Qwen36RpgStateProposal -CampaignId $id -Proposal $npcTransferProposal -BasePath $root
    Assert-True ($npcTransferStored.Status -eq 'Invalid') 'NPC-to-NPC payments are not recorded in Dalen personal credit movement.'

    $rejectionEvent=Write-Qwen36RpgCampaignEvent -CampaignId $id -EventType 'PlayerTurnPrepared' -Data ([ordered]@{TurnId='proposal-rejection-source';PlayerText='I ask the vendor to print a receipt.';Actor='UserControlledDalen'}) -OperationId 'proposal-rejection-source' -BasePath $root
    $rejectionProposal=[ordered]@{operation='RecordFact';data=[ordered]@{FactText='print a receipt'};source_event_ids=@([string]$rejectionEvent.EventId);evidence_quote='I ask the vendor to print a receipt'}
    $pendingForRejection=Store-Qwen36RpgStateProposal -CampaignId $id -Proposal $rejectionProposal -BasePath $root
    Assert-True ($pendingForRejection.Status -eq 'PendingConfirmation') 'A valid proposal is held for explicit confirmation or rejection.'
    $beforeRejection=Get-Qwen36RpgCampaign -CampaignId $id -BasePath $root
    $beforeRejectionHashes=@($beforeRejection.Events|ForEach-Object{[string]$_.EventSha256})
    $rejectedCampaign=Reject-Qwen36RpgStateProposal -CampaignId $id -ProposalId $pendingForRejection.ProposalId -Reason 'Synthetic player rejection.' -BasePath $root
    $afterRejection=Get-Qwen36RpgCampaign -CampaignId $id -BasePath $root
    $prefixHashesPreserved=$true
    for($hashIndex=0;$hashIndex -lt $beforeRejectionHashes.Count;$hashIndex++){if([string]$afterRejection.Events[$hashIndex].EventSha256 -cne [string]$beforeRejectionHashes[$hashIndex]){$prefixHashesPreserved=$false}}
    $rejectedRecord=@($afterRejection.Projection.PendingProposals|Where-Object{[string]$_.ProposalId -ceq [string]$pendingForRejection.ProposalId})
    Assert-True ($prefixHashesPreserved -and $afterRejection.Events.Count -eq ($beforeRejection.Events.Count+1)) 'Rejection appends one auditable event while preserving every prior event hash.'
    Assert-True ($rejectedRecord.Count -eq 1 -and [string]$rejectedRecord[0].Status -ceq 'Rejected' -and $afterRejection.Projection.Credits.NetRecordedMovement -eq $beforeRejection.Projection.Credits.NetRecordedMovement) 'Rejecting a pending proposal changes only its proposal status, not canonical campaign facts or credit state.'
    $rejectionEventCount=$afterRejection.Events.Count
    [void](Reject-Qwen36RpgStateProposal -CampaignId $id -ProposalId $pendingForRejection.ProposalId -Reason 'Repeated rejection.' -BasePath $root)
    Assert-True ((Get-Qwen36RpgCampaign -CampaignId $id -BasePath $root).Events.Count -eq $rejectionEventCount) 'Repeating a rejection is idempotent and does not append another ledger event.'
    $beforeInvalidRejectCount=(Get-Qwen36RpgCampaign -CampaignId $id -BasePath $root).Events.Count
    Assert-Throws { Reject-Qwen36RpgStateProposal -CampaignId $id -ProposalId $wrongPayerStored.ProposalId -BasePath $root } 'An Invalid proposal cannot enter the Rejected transition.'
    Assert-Throws { Reject-Qwen36RpgStateProposal -CampaignId $id -ProposalId '00000000000000000000000000000000' -BasePath $root } 'An unknown ProposalId cannot append a rejection event.'
    Assert-True ((Get-Qwen36RpgCampaign -CampaignId $id -BasePath $root).Events.Count -eq $beforeInvalidRejectCount) 'Invalid and unknown rejection attempts preserve the ledger byte-for-byte.'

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
    $dalenPositionEvent=Write-Qwen36RpgCampaignEvent -CampaignId $id -EventType 'PlayerTurnPrepared' -Data ([ordered]@{TurnId='dalen-position-user-turn';PlayerText='I stand beside the cantina entrance.';Actor='UserControlledDalen'}) -OperationId 'dalen-position-user-turn' -BasePath $root
    $dalenPositionByPlayer=[ordered]@{operation='SetCharacterPosition';data=[ordered]@{CharacterName='Dalen';Position='cantina entrance';PresenceStatus='Present'};source_event_ids=@([string]$dalenPositionEvent.EventId);evidence_quote='I stand beside the cantina entrance'}
    $dalenPositionStored=Store-Qwen36RpgStateProposal -CampaignId $id -Proposal $dalenPositionByPlayer -BasePath $root
    Assert-True ($dalenPositionStored.Status -eq 'PendingConfirmation') 'First-person player text can establish Dalen position only when its own exact quote and action support the proposal.'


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
    foreach($agedSourceEvent in @($timelineEvent,$positionNarrationEvent,$dalenPositionEvent,$timeEvent)){
        Assert-True (@($packet.ReferencedStateSourceEventIds) -contains [string]$agedSourceEvent.EventId -and @($packet.IncludedSourceEventIds) -contains [string]$agedSourceEvent.EventId) ('Canonical chronology, character-position and in-world-time evidence remains in the packet after aging: '+[string]$agedSourceEvent.EventId)
    }
    $agedTurnRequest=New-LocalAIRpgTurnRequest -Campaign (Get-Qwen36RpgCampaign -CampaignId $id -BasePath $root) -CurrentTurnEvent $turnEvent -ContextPacket $packet -ActorId 'Dalen'
    foreach($agedSourceEvent in @($timelineEvent,$positionNarrationEvent,$dalenPositionEvent,$timeEvent)){
        Assert-True (@($agedTurnRequest.SourceEventIds) -contains [string]$agedSourceEvent.EventId -and @($agedTurnRequest.SourceEvents|Where-Object{$_.EventId -ceq [string]$agedSourceEvent.EventId}).Count -eq 1) ('TurnRequest catalogue retains the aged canonical source reference: '+[string]$agedSourceEvent.EventId)
    }
    $agedDesk=Get-LocalAIRpgCampaignDesk -CampaignId $id -BasePath $root
    foreach($agedSourceEvent in @($timelineEvent,$positionNarrationEvent,$dalenPositionEvent,$timeEvent)){
        Assert-True (@($agedDesk.SourceEventIds) -contains [string]$agedSourceEvent.EventId) ('Campaign Desk retains the aged canonical source reference: '+[string]$agedSourceEvent.EventId)
    }
    Assert-True ($packet.SystemPrompt.Contains('I pick up the datapad and keep it.') -and $packet.SystemPrompt.Contains([string]$playerEvent.EventId)) 'Older canonical facts retain exact source text and source-event identity in the context catalogue.'
    Assert-True (@($packet.ExcludedSourceEventIds).Count -gt 0) 'Unreferenced older events are excluded from the context packet with an explicit omitted-ID list.'
    Assert-True ($packet.SystemPrompt.Contains('"BalanceStatus":"Known"') -or $packet.SystemPrompt.Contains('BalanceStatus')) 'Context packet includes canonical balance status rather than a guessed value.'

    # Dalen agency guard rejects model-authored player actions and permits world/NPC narration.
    Assert-True ((Test-Qwen36RpgDalenAgency -Narration 'The dock officer waits for your answer.').Passed) 'Neutral NPC narration passes the agency guard.'
    Assert-True (-not (Test-Qwen36RpgDalenAgency -Narration 'Dalen walks into the cantina and orders a drink.').Passed) 'The agency guard rejects an unstated Dalen action.'
    Assert-True (-not (Test-Qwen36RpgDalenAgency -Narration 'Dalen nods and follows the vendor.').Passed) 'The agency guard rejects ordinary unlisted third-person actions.'
    Assert-True (-not (Test-Qwen36RpgDalenAgency -Narration 'You pay the vendor and take the docking pass.').Passed) 'The agency guard rejects second-person actions and decisions.'
    Assert-True (-not (Test-Qwen36RpgDalenAgency -Narration 'You tell the vendor to wait.').Passed) 'The agency guard rejects second-person player dialogue.'
    Assert-True ((Test-Qwen36RpgDalenAgency -Narration 'The vendor asks you a question and waits.').Passed) 'The agency guard does not mistake the player as an object of an NPC action.'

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
    # Inject malformed source IDs only at the real production constructor
    # handoff. PlayerTurnPrepared and RpgContextPacketPrepared are already durable
    # at this point; they form the snapshot baseline, not a constructor side effect.
    $script:qwenOriginalTurnRequestConstructor=(Get-Command -Name 'New-LocalAIRpgTurnRequest' -CommandType Function).ScriptBlock
    if($null -eq $script:qwenOriginalTurnRequestConstructor){throw 'The shared New-LocalAIRpgTurnRequest constructor is unavailable for the Qwen caller test.'}
    $script:qwenBadPacketKind=''
    $script:qwenConstructorBoundarySnapshot=$null
    Set-Item -Path Function:\New-LocalAIRpgTurnRequest -Value {
        param($Campaign,$CurrentTurnEvent,$ContextPacket,[string]$ActorId='Dalen')
        $script:qwenConstructorBoundarySnapshot=Get-Qwen36RpgTurnConstructionSnapshot -Campaign $Campaign -TurnId ([string]$CurrentTurnEvent.Data.TurnId) -BasePath $script:root
        $script:qwenConstructorBoundaryTurnId=[string]$CurrentTurnEvent.Data.TurnId
        $badIds=@($ContextPacket.IncludedSourceEventIds)
        if($script:qwenBadPacketKind -ceq 'duplicate'){
            $badIds+=@([string]$CurrentTurnEvent.EventId)
        }elseif($script:qwenBadPacketKind -ceq 'foreign'){
            $badIds+=@([Guid]::NewGuid().ToString('N'))
        }else{
            throw ('Unexpected Qwen source packet test mode: '+[string]$script:qwenBadPacketKind)
        }
        $badPacket=[pscustomobject]@{
            PacketSha256=[string]$ContextPacket.PacketSha256
            IncludedSourceEventIds=$badIds
        }
        return (& $script:qwenOriginalTurnRequestConstructor -Campaign $Campaign -CurrentTurnEvent $CurrentTurnEvent -ContextPacket $badPacket -ActorId $ActorId)
    }
    try{
        foreach($badPacketKind in @('duplicate','foreign')){
            $script:qwenBadPacketKind=$badPacketKind
            $script:qwenConstructorBoundarySnapshot=$null
            $blockedConversation=New-Qwen36Conversation -BasePath $root -ContextTokens 16384 -SystemPrompt ('Qwen '+$badPacketKind+' packet rejection fixture.')
            $blockedCampaign=New-Qwen36RpgCampaign -CampaignName ('Qwen '+$badPacketKind+' packet rejection') -ConversationId $blockedConversation.Metadata.ConversationId -ContextTokens 16384 -BasePath $root
            $script:qwenBlockedCompletionCalls=0
            $blockedCompletionTransport={
                param($Uri,$RequestJson,$OnBytesCommitted)
                $script:qwenBlockedCompletionCalls++
                throw 'Qwen completion sentinel must not be reached after source packet rejection.'
            }
            $blockedError=''
            try{
                [void](Invoke-Qwen36RpgTurn -CampaignId $blockedCampaign.Metadata.CampaignId -PlayerText ('I ask about the '+$badPacketKind+' source packet.') -StatePath 'synthetic-runtime.json' -ApiBaseUri 'http://127.0.0.1:8081' -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -BasePath $root -RuntimeValidator $runtimeValidator -CountTokenProvider $countProvider -CompletionTransport $blockedCompletionTransport)
            }catch{$blockedError=$_.Exception.Message}
            Assert-True ($blockedError.Contains($(if($badPacketKind -ceq 'duplicate'){'duplicate event ID'}else{'foreign or unknown canonical event ID'}))) ('Qwen '+$badPacketKind+' packet is rejected by the shared constructor at the production handoff.')
            Assert-True ($null -ne $script:qwenConstructorBoundarySnapshot) ('Qwen '+$badPacketKind+' caller reached the constructor after its caller-prepared records were persisted.')
            Assert-True ([int]$script:qwenConstructorBoundarySnapshot.PlayerPreparedCount -eq 1 -and
                [int]$script:qwenConstructorBoundarySnapshot.PacketPreparedCount -eq 1) ('Qwen '+$badPacketKind+' snapshot baseline contains exactly the caller-prepared PlayerTurnPrepared and RpgContextPacketPrepared events.')
            Assert-True ($script:qwenBlockedCompletionCalls -eq 0) ('Qwen '+$badPacketKind+' packet never reaches the completion-generation transport.')
            $blockedAfter=Get-Qwen36RpgCampaign -CampaignId $blockedCampaign.Metadata.CampaignId -BasePath $root
            $blockedAfterSnapshot=Get-Qwen36RpgTurnConstructionSnapshot -Campaign $blockedAfter -TurnId $script:qwenConstructorBoundaryTurnId -BasePath $root
            Assert-True (Test-Qwen36RpgTurnConstructionSnapshot -Before $script:qwenConstructorBoundarySnapshot -After $blockedAfterSnapshot) ('Qwen '+$badPacketKind+' constructor rejection adds no campaign, projection, execution/provenance or completion-plan writes beyond PlayerTurnPrepared/RpgContextPacketPrepared.')
            Assert-True (@($blockedAfter.Events|Where-Object{$_.EventType -eq 'CampaignTurnCompleted'}).Count -eq 0 -and
                @($blockedAfter.Events|Where-Object{$_.EventType -eq 'StateProposalStored'}).Count -eq 0 -and
                [int]$blockedAfter.Projection.TurnNumber -eq [int]$blockedCampaign.Projection.TurnNumber) ('Qwen '+$badPacketKind+' rejection accepts no turn, stores no proposal and leaves canonical state unchanged.')
        }
    }finally{
        Set-Item -Path Function:\New-LocalAIRpgTurnRequest -Value $script:qwenOriginalTurnRequestConstructor
        Remove-Variable -Scope Script -Name qwenBadPacketKind -ErrorAction SilentlyContinue
        Remove-Variable -Scope Script -Name qwenConstructorBoundarySnapshot -ErrorAction SilentlyContinue
        Remove-Variable -Scope Script -Name qwenConstructorBoundaryTurnId -ErrorAction SilentlyContinue
        Remove-Variable -Scope Script -Name qwenOriginalTurnRequestConstructor -ErrorAction SilentlyContinue
    }

    $turn1=Invoke-Qwen36RpgTurn -CampaignId $turnCampaign.Metadata.CampaignId -PlayerText 'I ask the dock officer whether the cargo is cleared.' -StatePath 'synthetic-runtime.json' -ApiBaseUri 'http://127.0.0.1:8081' -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -BasePath $root -RuntimeValidator $runtimeValidator -CountTokenProvider $countProvider -CompletionTransport $completionTransport
    Assert-True ($turn1.TurnNumber -eq 1 -and $turn1.Narration -like 'The dock officer*') 'One player input produces one accepted Qwen RPG turn and returns only validated narration.'
    $afterTurn1=Get-Qwen36RpgCampaign -CampaignId $turnCampaign.Metadata.CampaignId -BasePath $root
    Assert-True ($afterTurn1.Projection.TurnNumber -eq 1 -and $afterTurn1.Events.EventType -contains 'CampaignTurnCompleted') 'Accepted RPG turn is durably persisted in the campaign event ledger.'
    $completedTurnEvent=@($afterTurn1.Events|Where-Object{$_.EventType -eq 'CampaignTurnCompleted'})[-1]
    $requestLinks=@($afterTurn1.Events|Where-Object{
        $_.EventType -eq 'CampaignTurnRequestLinked' -and [string]$_.Data.RequestId -ceq [string]$turn1.RequestId
    })
    $linkedPlayerEvents=@($afterTurn1.Events|Where-Object{
        $_.EventType -eq 'PlayerTurnPrepared' -and [string]$_.EventId -ceq [string]$requestLinks[0].Data.PlayerTurnEventId -and [string]$_.Data.TurnId -ceq [string]$requestLinks[0].Data.TurnId
    })
    Assert-True ($requestLinks.Count -eq 1 -and [string]$requestLinks[0].Data.ConversationId -ceq [string]$afterTurn1.Metadata.ConversationId -and [string]$requestLinks[0].Data.TurnId -ceq [string]$turn1.TurnId -and $linkedPlayerEvents.Count -eq 1) 'Shared-core request linkage is exact and resolves to one prepared player turn.'
    $executionTurn=$afterTurn1.ExecutionProvenance.LastTurn
    Assert-True ([int]$executionTurn.InputTokens -eq 256 -and [int]$executionTurn.OutputTokens -eq 32) 'Separate execution journal records actual completion usage distinctly from cap.'
    Assert-True (-not (Test-Qwen36RpgHasField -Object $completedTurnEvent.Data -Name 'InputTokens') -and -not (Test-Qwen36RpgHasField -Object $completedTurnEvent.Data -Name 'ModelId')) 'Canonical campaign turn event excludes backend/model/token provenance.'
    Assert-True ([int]$script:lastRpgCompletionRequest.max_tokens -ge 8192 -and [int]$script:lastRpgCompletionRequest.chat_template_kwargs.thinking_budget -le 16384) 'RPG request preserves at least the configured visible response floor and caps thinking separately.'
    Assert-True ([int]$executionTurn.ContextBudget.RequiredTokens -le [int]$executionTurn.ContextBudget.ContextTokens -and [bool]$executionTurn.ContextBudget.Fits) 'Separate execution journal records a fitting context budget with reserves.'
    $packetEvent=@($afterTurn1.Events|Where-Object{$_.EventType -eq 'RpgContextPacketPrepared'})[-1]
    Assert-True ($packetEvent.Data.SelectionPolicy -eq 'Recent24EventsPlusAllCanonicalProjectionSourceReferences' -and @($packetEvent.Data.IncludedSourceEventReasons).Count -eq @($packetEvent.Data.IncludedSourceEventIds).Count) 'RPG packet event records why each source event was included.'
    Assert-True ($script:lastRpgCompletionRequest.messages[0].content -like '*PLAYER AGENCY IS ABSOLUTE*') 'The Qwen generation receives the explicit player-agency contract.'
    Assert-True (@($script:lastRpgCompletionRequest.messages).Count -eq 2) 'First RPG turn uses compact campaign context without replaying an unrelated chat transcript.'

    $turn2=Invoke-Qwen36RpgTurn -CampaignId $turnCampaign.Metadata.CampaignId -PlayerText 'I ask who owns the sealed cargo.' -StatePath 'synthetic-runtime.json' -ApiBaseUri 'http://127.0.0.1:8081' -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -BasePath $root -RuntimeValidator $runtimeValidator -CountTokenProvider $countProvider -CompletionTransport $completionTransport
    Assert-True ($turn2.TurnNumber -eq 2) 'A second player input advances the campaign exactly one turn.'
    Assert-True (@($script:lastRpgCompletionRequest.messages).Count -eq 4 -and $script:lastRpgCompletionRequest.messages[1].content -eq 'I ask the dock officer whether the cargo is cleared.') 'Second turn includes only the bounded recent accepted RPG turn and the new player input.'
    Assert-True ($script:lastRpgCompletionRequest.messages[2].content -like '{"narration"*') 'Recent assistant history is the exact previous accepted JSON response.'

    # A third accepted turn proves the bounded recent-turn collection is retained at multiple items.
    $turn3=Invoke-Qwen36RpgTurn -CampaignId $turnCampaign.Metadata.CampaignId -PlayerText 'I ask whether the cargo can be inspected.' -StatePath 'synthetic-runtime.json' -ApiBaseUri 'http://127.0.0.1:8081' -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -BasePath $root -RuntimeValidator $runtimeValidator -CountTokenProvider $countProvider -CompletionTransport $completionTransport
    Assert-True ($turn3.TurnNumber -eq 3) 'A third player input advances the campaign exactly one turn.'
    Assert-True (@($script:lastRpgCompletionRequest.messages).Count -eq 6) 'Third turn preserves two complete recent accepted turns without collapsing their collection shape.'
    Assert-True ($script:lastRpgCompletionRequest.messages[1].content -eq 'I ask the dock officer whether the cargo is cleared.' -and $script:lastRpgCompletionRequest.messages[3].content -eq 'I ask who owns the sealed cargo.' -and $script:lastRpgCompletionRequest.messages[4].content -like '{"narration"*') 'Third turn history retains both earlier user/assistant pairs in order.'
    $afterTurn3=Get-Qwen36RpgCampaign -CampaignId $turnCampaign.Metadata.CampaignId -BasePath $root
    Assert-True ($afterTurn3.Projection.TurnNumber -eq 3 -and @($afterTurn3.Projection.RecentTurns).Count -eq 3) 'Canonical recent-turn projection preserves zero, one and multiple accepted turn records.'

    # Invalid structured output is recorded as rejected; it is never automatically retried or applied.
    $script:fakeRpgResponse='not-json'
    Assert-Throws {
        Invoke-Qwen36RpgTurn -CampaignId $turnCampaign.Metadata.CampaignId -PlayerText 'I ask for an update.' -StatePath 'synthetic-runtime.json' -ApiBaseUri 'http://127.0.0.1:8081' -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -BasePath $root -RuntimeValidator $runtimeValidator -CountTokenProvider $countProvider -CompletionTransport $completionTransport
    } 'Malformed model output is rejected without automatic retry.'
    $afterInvalid=Get-Qwen36RpgCampaign -CampaignId $turnCampaign.Metadata.CampaignId -BasePath $root
    Assert-True ($afterInvalid.Projection.TurnNumber -eq 3 -and @($afterInvalid.Events|Where-Object{$_.EventType -eq 'CampaignTurnRejected'}).Count -eq 1) 'Rejected output does not advance or mutate canonical campaign state.'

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
    $originalProjectionWriterScriptBlock = (Get-Item -Path Function:\Save-LocalAIRpgCampaignProjection).ScriptBlock
    if ($null -eq $originalProjectionWriterScriptBlock) { throw 'Could not capture the original shared-core projection writer.' }
    try {
        Set-Item -Path Function:\Save-LocalAIRpgCampaignProjection -Value {
            param([string]$CampaignId,[string]$BasePath='')
            $script:consoleRebuildCalls++
            return [pscustomobject]@{Status='Fresh'}
        }
        Invoke-Qwen36RpgCampaignConsole -CampaignId $consoleCampaign.Metadata.CampaignId -StatePath 'synthetic-runtime.json' -Runtime ([pscustomobject]@{ContextTokens=16384;ApiBaseUri='http://127.0.0.1:8081';ApiModelId='Qwen3.6-35B-A3B-UD-Q2_K_XL'}) -BasePath $root
        Assert-True ($script:consoleTurnInputs.Count -eq 2 -and $script:consoleTurnInputs[0] -ceq 'I examine the controller log.' -and $script:consoleTurnInputs[1] -ceq 'I ask Leena about the postponed flush.') 'Second player action reaches the turn handler immediately after first turn.'
        Assert-True ($script:consoleReviewCalls -eq 1) 'Campaign Controls choice 2 calls proposal review exactly once.'
        Assert-True ($script:consoleRebuildCalls -eq 1) 'Campaign Controls choice 3 reaches the aliased projection-writer test double exactly once; the real shared-core writer is not invoked.'
    } finally {
        Set-Item -Path Function:\Save-LocalAIRpgCampaignProjection -Value $originalProjectionWriterScriptBlock
    }
    Assert-True (@($script:consoleReadPrompts|Where-Object{$_ -match 'Press Enter'}).Count -eq 0) 'No post-turn Enter pause consumes the next action.'
    Assert-True (@($script:consoleReadPrompts|Where-Object{$_ -match '/menu controls; /back or 0 returns'}).Count -eq 4) 'Dalen prompt resumes immediately after successful turns and controls.'

    $script:consoleInputQueue=New-Object System.Collections.Queue
    $script:consoleInputQueue.Enqueue('0')
    Invoke-Qwen36RpgCampaignConsole -CampaignId $consoleCampaign.Metadata.CampaignId -StatePath 'synthetic-runtime.json' -Runtime ([pscustomobject]@{ContextTokens=16384;ApiBaseUri='http://127.0.0.1:8081';ApiModelId='Qwen3.6-35B-A3B-UD-Q2_K_XL'}) -BasePath $root
    Assert-True ($script:consoleTurnInputs.Count -eq 2) 'The active-prompt 0 alias returns without dispatching another turn.'
    # Exercise production Busy recovery -> Chat display -> RPG controls, plus the
    # stale RequestPending -> mutex-reacquiring no-lease classifier -> UI/control path.
    # Resolve child-process dependencies from this test's own invocation context.
    $repoRoot=(Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..\..')).Path
    $powerShellExe=Join-Path $PSHOME 'powershell.exe'
    if(-not(Test-Path -LiteralPath $powerShellExe -PathType Leaf)){throw ('Cannot resolve the current Windows PowerShell executable: '+$powerShellExe)}
    # Busy is backed by a distinct child process which actually owns the named mutex.
    $busyRoot=Join-Path $env:TEMP ('LocalAI-Baseline-RPG-Busy-'+[Guid]::NewGuid().ToString('N'))
    $busyHolderScript=Join-Path $busyRoot 'Hold-RpgIntegrationMutex.ps1'
    $busyReadyPath=Join-Path $busyRoot 'mutex-ready.json'
    $busyReleasePath=Join-Path $busyRoot 'release-mutex.signal'
    $busyStdoutPath=Join-Path $busyRoot 'holder.stdout.txt'
    $busyStderrPath=Join-Path $busyRoot 'holder.stderr.txt'
    $busyProcess=$null
    $freeRoot=Join-Path $env:TEMP ('LocalAI-Baseline-RPG-Free-'+[Guid]::NewGuid().ToString('N'))
    try{
        New-Item -ItemType Directory -Path $busyRoot -Force|Out-Null
        $busyHolderBody=@'
param([string]$BasePath,[string]$RepoRoot,[string]$ReadyPath,[string]$ReleasePath)
$ErrorActionPreference='Stop'
$moduleRoot=Join-Path $RepoRoot 'LocalAI\Launcher\Modules\Qwen35Inference'
. (Join-Path $moduleRoot 'Qwen36BaselineConversationStore.ps1')
. (Join-Path $moduleRoot 'Qwen36BaselineInteractiveLease.ps1')
$paths=Get-Qwen36LeasePaths -BasePath $BasePath
$mutex=[System.Threading.Mutex]::new($false,$paths.MutexName)
$owns=$false
try{
    try{$owns=$mutex.WaitOne(0)}catch [System.Threading.AbandonedMutexException]{$owns=$true}
    if(-not $owns){throw 'Busy fixture child could not acquire the production Qwen generation mutex.'}
    [ordered]@{Ready=$true;ProcessId=$PID;MutexName=$paths.MutexName}|ConvertTo-Json -Compress|Set-Content -LiteralPath $ReadyPath -Encoding UTF8
    while(-not (Test-Path -LiteralPath $ReleasePath -PathType Leaf)){Start-Sleep -Milliseconds 25}
}finally{
    if($owns){try{$mutex.ReleaseMutex()}catch{}}
    $mutex.Dispose()
}
'@
        [System.IO.File]::WriteAllText($busyHolderScript,$busyHolderBody,(New-Object System.Text.UTF8Encoding($false)))
        $busyArgs=@('-NoProfile','-ExecutionPolicy','Bypass','-File',$busyHolderScript,'-BasePath',$root,'-RepoRoot',$repoRoot,'-ReadyPath',$busyReadyPath,'-ReleasePath',$busyReleasePath)
        $busyProcess=Start-Process -FilePath $powerShellExe -ArgumentList $busyArgs -PassThru -WindowStyle Hidden -RedirectStandardOutput $busyStdoutPath -RedirectStandardError $busyStderrPath
        $busyDeadline=[DateTime]::UtcNow.AddSeconds(15)
        while(-not(Test-Path -LiteralPath $busyReadyPath -PathType Leaf) -and -not $busyProcess.HasExited -and [DateTime]::UtcNow -lt $busyDeadline){Start-Sleep -Milliseconds 50}
        Assert-True ((Test-Path -LiteralPath $busyReadyPath -PathType Leaf) -and -not $busyProcess.HasExited) 'Separate process acquired the actual named Qwen mutex before production Busy recovery is observed.'
        $busyReady=Get-Content -LiteralPath $busyReadyPath -Raw -Encoding UTF8|ConvertFrom-Json
        Assert-True ([int]$busyReady.ProcessId -eq $busyProcess.Id -and [string]$busyReady.MutexName -ceq (Get-Qwen36LeasePaths -BasePath $root).MutexName) 'Busy holder signal identifies the exact live process and production mutex.'
        $busyRecovery=Recover-Qwen36AbandonedInteractiveLease -BasePath $root
        Assert-True ([string]$busyRecovery.Status -ceq 'Busy' -and [string]$busyRecovery.RecoveryPhase -ceq 'Busy' -and
            $null -eq $busyRecovery.PSObject.Properties['PreviousLease'] -and
            $null -eq $busyRecovery.PSObject.Properties['RequestId'] -and
            $null -eq $busyRecovery.PSObject.Properties['ConversationId']) 'Real Recover-Qwen36AbandonedInteractiveLease returns Busy without reading or inventing lease identity.'
        $busyDisplay=Get-Qwen36UnresolvedLeaseDisplay -BasePath $root
        Assert-True ($null -ne $busyDisplay -and [string]$busyDisplay.Status -ceq 'Busy' -and
            $busyDisplay.IdentityAvailable -eq $false -and
            $null -eq $busyDisplay.PSObject.Properties['RequestId'] -and
            $null -eq $busyDisplay.PSObject.Properties['ConversationId']) 'Production Chat display preserves Busy as identity-unavailable.'
        $script:consoleInputQueue=New-Object System.Collections.Queue
        $script:consoleInputQueue.Enqueue('4')
        $script:consoleInputQueue.Enqueue('0')
        $script:consoleReadPrompts=New-Object System.Collections.ArrayList
        $script:consoleDisplayLines.Clear()
        $script:resolveCallCount=0
        $busyControlResult=Invoke-Qwen36RpgCampaignControls -CampaignId $consoleCampaign.Metadata.CampaignId -BasePath $root
        Assert-True ($busyControlResult -ceq 'Back' -and $script:resolveCallCount -eq 0) 'Production RPG controls consume the real Chat Busy result and do not call the no-retry resolver.'
        Assert-True (@($script:consoleReadPrompts|Where-Object{$_ -like '*RequestId*' -or $_ -like 'Type exactly:*'}).Count -eq 0) 'Real Busy recovery never prompts for unavailable request identity or acknowledgement.'
        Assert-True (@($script:consoleDisplayLines|Where-Object{$_ -like '*busy*' -or $_ -like '*identity*'}).Count -gt 0) 'RPG controls explain that Busy lease identity is unavailable.'
    }finally{
        if($null -ne $busyProcess -and -not $busyProcess.HasExited){
            [System.IO.File]::WriteAllText($busyReleasePath,'release',(New-Object System.Text.UTF8Encoding($false)))
            if(-not $busyProcess.WaitForExit(15000)){try{$busyProcess.Kill()}catch{};throw 'Busy mutex-holder process did not release its test mutex.'}
        }
        if(Test-Path -LiteralPath $busyRoot -PathType Container){Remove-Item -LiteralPath $busyRoot -Recurse -Force -ErrorAction SilentlyContinue}
    }

    # The lane is genuinely Free, but this conversation is a stale prepared request.
    # Recover-Qwen36ConversationPendingRequest must take the Free branch and call
    # Complete-Qwen36ConversationPendingRequestWithoutLease, which reacquires the
    # production mutex and rechecks Free before recording a no-dispatch rejection.
    try{
        New-Item -ItemType Directory -Path $freeRoot -Force|Out-Null
        $freeConversation=New-Qwen36Conversation -BasePath $freeRoot -ContextTokens 16384
        $freeCampaign=New-Qwen36RpgCampaign -CampaignName 'Free lane stale-pending fixture' -ConversationId $freeConversation.Metadata.ConversationId -ContextTokens 16384 -BasePath $freeRoot
        $freeRequestId=[Guid]::NewGuid().ToString('N')
        $freeUserText='Synthetic request prepared before an owner exit with no lease admission.'
        $freePayloadSha256=Get-Qwen36Sha256Text -Text $freeUserText
        [void](Add-Qwen36ConversationEvent -ConversationId $freeConversation.Metadata.ConversationId -EventType 'RequestPrepared' -Data ([ordered]@{
            RequestId=$freeRequestId;UserText=$freeUserText;RequestSha256=$freePayloadSha256
        }) -BasePath $freeRoot)
        Set-Qwen36ConversationStatus -ConversationId $freeConversation.Metadata.ConversationId -Status 'RequestPending' -Reason 'Synthetic owner exit after durable preparation and before lease admission.' -RequestId $freeRequestId -BasePath $freeRoot

        $pendingBefore=Get-Qwen36Conversation -ConversationId $freeConversation.Metadata.ConversationId -BasePath $freeRoot
        $pendingHistoryBefore=Get-Qwen36ConversationRequestStatusHistory -Conversation $pendingBefore -RequestId $freeRequestId
        $leaseEventsBefore=@(Read-Qwen36EventLog -Path (Get-Qwen36LeasePaths -BasePath $freeRoot).EventsPath)
        $activeBefore=Get-Qwen36LeaseActive -BasePath $freeRoot
        Assert-True ([string]$pendingBefore.Metadata.Status -ceq 'RequestPending' -and [string]$pendingBefore.Metadata.LastRequestId -ceq $freeRequestId -and
            $pendingHistoryBefore.RequestPendingEvents.Count -eq 1 -and $pendingHistoryBefore.ActiveEvents.Count -eq 0) 'Stale fixture begins with one exact RequestPending status and no Active status.'
        Assert-True ([string]$activeBefore.Status -ceq 'Free' -and
            @($leaseEventsBefore|Where-Object{[string]$_.Data.RequestId -ceq $freeRequestId}).Count -eq 0) 'Stale fixture begins with a genuinely Free global lane and no lease journal evidence for its request.'

        $freePendingRecovery=Recover-Qwen36ConversationPendingRequest -ConversationId $freeConversation.Metadata.ConversationId -BasePath $freeRoot
        $pendingAfter=Get-Qwen36Conversation -ConversationId $freeConversation.Metadata.ConversationId -BasePath $freeRoot
        $pendingHistoryAfter=Get-Qwen36ConversationRequestStatusHistory -Conversation $pendingAfter -RequestId $freeRequestId
        $leaseEventsAfter=@(Read-Qwen36EventLog -Path (Get-Qwen36LeasePaths -BasePath $freeRoot).EventsPath)
        $freeActiveAfter=Get-Qwen36LeaseActive -BasePath $freeRoot
        $freeRejected=@($pendingAfter.Events|Where-Object{$_.EventType -eq 'RequestRejectedBeforeDispatch' -and [string]$_.Data.RequestId -ceq $freeRequestId})
        $freeTerminal=@($pendingAfter.Events|Where-Object{
            [string]$_.Data.RequestId -ceq $freeRequestId -and $_.EventType -in @('RequestResponseReceived','RequestTerminalFailure','RequestOutcomeUnknown','RequestPreflightFailed')
        })
        $freeLeaseEvidence=@($leaseEventsAfter|Where-Object{[string]$_.Data.RequestId -ceq $freeRequestId})
        Assert-True ([string]$freePendingRecovery.Status -ceq 'Active' -and [bool]$freePendingRecovery.Recovered -and
            [string]$freePendingRecovery.Outcome -ceq 'RejectedBeforeDispatch' -and
            [string]$freePendingRecovery.RecoveryPhase -ceq 'PreDispatchRecovered' -and [bool]$freePendingRecovery.RecoveryVerified -and
            [string]$freePendingRecovery.RequestId -ceq $freeRequestId) 'Production pending recovery classifies the exact stale request as PreDispatchRecovered through the Free no-lease path.'
        Assert-True ([string]$pendingAfter.Metadata.Status -ceq 'Active' -and [string]$pendingAfter.Metadata.LastRequestId -ceq $freeRequestId -and
            $pendingHistoryAfter.RequestPendingEvents.Count -eq 1 -and $pendingHistoryAfter.ActiveEvents.Count -eq 1 -and
            [int]$pendingHistoryAfter.RequestPendingEvents[0].Sequence -lt [int]$freeRejected[0].Sequence -and
            [int]$freeRejected[0].Sequence -lt [int]$pendingHistoryAfter.ActiveEvents[0].Sequence) 'Production classifier persists the exact rejection between RequestPending and Active, then verifies the Active status.'
        Assert-True ($freeRejected.Count -eq 1 -and $freeRejected[0].Data.NoAutomaticRetry -is [bool] -and [bool]$freeRejected[0].Data.NoAutomaticRetry -and
            [string]$freeRejected[0].Data.RequestId -ceq $freeRequestId -and [string]$freeRejected[0].Data.UserText -ceq $freeUserText -and
            $freeTerminal.Count -eq 0) 'Stale request gets one typed no-automatic-retry rejection and no response, terminal-failure, unknown or preflight event.'
        Assert-True ([string]$freeActiveAfter.Status -ceq 'Free' -and
            @($freeLeaseEvidence|Where-Object{$_.EventType -eq 'InteractiveLeaseAcquired'}).Count -eq 0 -and
            @($freeLeaseEvidence|Where-Object{$_.EventType -eq 'InteractiveDispatchStarted'}).Count -eq 0 -and
            @($freeLeaseEvidence|Where-Object{$_.EventType -eq 'InteractiveRequestBytesCommitted'}).Count -eq 0 -and
            @($freeLeaseEvidence|Where-Object{$_.EventType -in @('InteractiveOutcomeUnknown','LeaseOutcomeUnknownAfterOwnerExit','UnknownOutcomeAcknowledgedWithoutRetry','LeaseRejectedBeforeDispatch')}).Count -eq 0) 'Under-mutex Free recheck leaves the shared lane Free and proves zero acquisition, dispatch, committed-byte or terminal lease evidence.'

        # Now pass the production-recovered Active conversation and Free lane
        # through the real Chat display and RPG controls.
        $freeDisplay=Get-Qwen36UnresolvedLeaseDisplay -BasePath $freeRoot
        Assert-True ($null -eq $freeDisplay) 'Production Chat display sees the classifier-recovered Free lane as clear.'
        $freeActive=Get-Qwen36LeaseActive -BasePath $freeRoot
        Assert-True ([string]$freeActive.Status -ceq 'Free') 'Production Chat display preserves the post-classification Free state.'
        $script:consoleInputQueue=New-Object System.Collections.Queue
        $script:consoleInputQueue.Enqueue('4')
        $script:consoleInputQueue.Enqueue('0')
        $script:consoleReadPrompts=New-Object System.Collections.ArrayList
        $script:consoleDisplayLines.Clear()
        $script:resolveCallCount=0
        $freeControlResult=Invoke-Qwen36RpgCampaignControls -CampaignId $freeCampaign.Metadata.CampaignId -BasePath $freeRoot
        Assert-True ($freeControlResult -ceq 'Back' -and $script:resolveCallCount -eq 0) 'Production RPG controls treat the classifier-recovered Free lane as clear and do not enter no-retry acknowledgement.'
        Assert-True (@($script:consoleReadPrompts|Where-Object{$_ -like 'Type exactly:*' -or $_ -like '*RequestId*'}).Count -eq 0) 'Production Free Chat/RPG path does not solicit acknowledgement or unavailable lease identity.'
    }finally{
        if(Test-Path -LiteralPath $freeRoot -PathType Container){Remove-Item -LiteralPath $freeRoot -Recurse -Force -ErrorAction SilentlyContinue}
    }


    Remove-Item Function:\Read-Host -ErrorAction SilentlyContinue
    # OutcomeUnknown always routes to acknowledgement controls, never to ordinary Dalen input.
    $unknownConsoleConversation=New-Qwen36Conversation -BasePath $root -ContextTokens 16384
    $unknownConsoleCampaign=New-Qwen36RpgCampaign -CampaignName 'Unknown console routing fixture' -ConversationId $unknownConsoleConversation.Metadata.ConversationId -ContextTokens 16384 -BasePath $root
    $consoleUnknownFixture=New-TestQwen36RpgUnknownTurnFixture -Campaign $unknownConsoleCampaign -RequestId ([Guid]::NewGuid().ToString('N')) -BasePath $root

    # A dead lease owner that never entered HTTP dispatch must reject the linked
    # prepared campaign turn, rather than leave an orphaned request link or mark it
    # OutcomeUnknown.
    $preDispatchConversation=New-Qwen36Conversation -BasePath $root -ContextTokens 16384
    $preDispatchCampaign=New-Qwen36RpgCampaign -CampaignName 'Pre-dispatch abandoned lease campaign fixture' -ConversationId $preDispatchConversation.Metadata.ConversationId -ContextTokens 16384 -BasePath $root
    $preDispatchFixture=New-TestQwen36RpgPreDispatchLeaseFixture -Campaign $preDispatchCampaign -BasePath $root
    $preDispatchResult=Resolve-Qwen36RpgCampaignPreDispatchRejection -ConversationId $preDispatchFixture.ConversationId -RequestId $preDispatchFixture.RequestId -Lease $preDispatchFixture.Lease -LeaseEvents $preDispatchFixture.LeaseEvents -Reason 'The acquired lease ended before dispatch.' -BasePath $root
    $preDispatchAfter=Get-Qwen36RpgCampaign -CampaignId $preDispatchCampaign.Metadata.CampaignId -BasePath $root
    $preDispatchRejected=@($preDispatchAfter.Events|Where-Object{$_.EventType -eq 'CampaignTurnRejected' -and [string]$_.Data.RequestId -ceq $preDispatchFixture.RequestId})
    Assert-True ($preDispatchResult.Status -ceq 'RejectedBeforeDispatch' -and $preDispatchAfter.Projection.Status -ceq 'Active') 'Abandoned acquired-only lease records a rejected campaign turn without changing Active campaign status.'
    Assert-True ($preDispatchRejected.Count -eq 1 -and $preDispatchRejected[0].Data.NoAutomaticRetry -is [bool] -and -not [bool]$preDispatchRejected[0].Data.GenerationDispatched) 'Pre-dispatch campaign rejection records a typed no-retry decision and explicit no-dispatch proof.'
    $preDispatchAgain=Resolve-Qwen36RpgCampaignPreDispatchRejection -ConversationId $preDispatchFixture.ConversationId -RequestId $preDispatchFixture.RequestId -Lease $preDispatchFixture.Lease -LeaseEvents $preDispatchFixture.LeaseEvents -Reason 'Repeated recovery.' -BasePath $root
    Assert-True ($preDispatchAgain.Status -ceq 'AlreadyRejectedBeforeDispatch' -and @((Get-Qwen36RpgCampaign -CampaignId $preDispatchCampaign.Metadata.CampaignId -BasePath $root).Events|Where-Object{$_.EventType -eq 'CampaignTurnRejected' -and [string]$_.Data.RequestId -ceq $preDispatchFixture.RequestId}).Count -eq 1) 'Pre-dispatch campaign rejection recovery is idempotent.'

    # Campaignless legacy admission remains recoverable with the original five-field
    # acquisition record. Campaign-only owner thread/process-start identity is absent.
    $legacyPreDispatchConversation=New-Qwen36Conversation -BasePath $root -ContextTokens 16384
    $legacyPreDispatchRequestId=[Guid]::NewGuid().ToString('N')
    $legacyPreDispatchLeaseId=[Guid]::NewGuid().ToString('N')
    $legacyPreDispatchPayloadSha=('a'*64)
    $legacyPreDispatchLease=[pscustomobject]@{
        Status='Acquired'
        RequestId=$legacyPreDispatchRequestId
        ConversationId=[string]$legacyPreDispatchConversation.Metadata.ConversationId
        LeaseId=$legacyPreDispatchLeaseId
        OwnerPid=3456
        PayloadSha256=$legacyPreDispatchPayloadSha
    }
    $legacyPreDispatchEvents=@(
        [pscustomobject]@{EventType='InteractiveLeaseAcquired';Sequence=1;Data=[pscustomobject]@{
            ConversationId=$legacyPreDispatchLease.ConversationId
            LeaseId=$legacyPreDispatchLease.LeaseId
            OwnerPid=$legacyPreDispatchLease.OwnerPid
            PayloadSha256=$legacyPreDispatchLease.PayloadSha256
            RequestId=$legacyPreDispatchLease.RequestId
        }},
        [pscustomobject]@{EventType='LeaseRejectedBeforeDispatch';Sequence=2;Data=[pscustomobject]@{
            RequestId=$legacyPreDispatchLease.RequestId
            ConversationId=$legacyPreDispatchLease.ConversationId
            LeaseId=$legacyPreDispatchLease.LeaseId
        }}
    )
    $legacyPreDispatchResult=Resolve-Qwen36RpgCampaignPreDispatchRejection -ConversationId $legacyPreDispatchLease.ConversationId -RequestId $legacyPreDispatchLease.RequestId -Lease $legacyPreDispatchLease -LeaseEvents $legacyPreDispatchEvents -Reason 'Legacy campaignless acquired lease ended before dispatch.' -BasePath $root
    Assert-True ($legacyPreDispatchResult.Status -ceq 'NoLinkedCampaign' -and [string]$legacyPreDispatchResult.RequestId -ceq $legacyPreDispatchRequestId) 'Campaignless legacy five-field acquired/rejection evidence returns NoLinkedCampaign without modern owner thread/process-start fields.'


    # Each malformed unrelated campaign uses an isolated root and a valid target request.
    foreach($route in @('PreDispatch','Abandoned')){
        $caseRoot=New-TestQwen36RpgIsolatedBasePath -ParentRoot $root -Label ('recovery-malformed-'+$route)
        $targetConversation=New-Qwen36Conversation -BasePath $caseRoot -ContextTokens 16384
        $targetCampaign=New-Qwen36RpgCampaign -CampaignName ('Valid target '+$route) -ConversationId $targetConversation.Metadata.ConversationId -ContextTokens 16384 -BasePath $caseRoot
        if($route -ceq 'PreDispatch'){
            $fixture=New-TestQwen36RpgPreDispatchLeaseFixture -Campaign $targetCampaign -BasePath $caseRoot
        }else{
            $fixture=New-TestQwen36RpgAbandonedLeaseFixture -Campaign $targetCampaign -BasePath $caseRoot
        }
        $unrelatedConversation=New-Qwen36Conversation -BasePath $caseRoot -ContextTokens 16384
        $unrelatedCampaign=New-Qwen36RpgCampaign -CampaignName ('Malformed unrelated '+$route) -ConversationId $unrelatedConversation.Metadata.ConversationId -ContextTokens 16384 -BasePath $caseRoot
        $metadataPath=Join-Path (Join-Path (Get-Qwen36RpgCampaignRoot -BasePath $caseRoot) ([string]$unrelatedCampaign.Metadata.CampaignId)) 'campaign.json'
        $metadata=Get-Content -LiteralPath $metadataPath -Raw -Encoding UTF8|ConvertFrom-Json
        $metadata.ConversationId=''
        Write-Qwen36AtomicJson -Path $metadataPath -Value $metadata
        $before=Get-Qwen36RpgCampaign -CampaignId $targetCampaign.Metadata.CampaignId -BasePath $caseRoot
        $beforeProjection=ConvertTo-Qwen36CompactJson -Value $before.Projection
        $beforeCount=@($before.Events).Count
        $failureMessage=''
        try{
            if($route -ceq 'PreDispatch'){
                [void](Resolve-Qwen36RpgCampaignPreDispatchRejection -ConversationId $fixture.ConversationId -RequestId $fixture.RequestId -Lease $fixture.Lease -LeaseEvents $fixture.LeaseEvents -Reason 'Malformed unrelated metadata must fail closed.' -BasePath $caseRoot)
            }else{
                [void](Resolve-Qwen36RpgCampaignAbandonedLease -ConversationId $fixture.ConversationId -RequestId $fixture.RequestId -Lease $fixture.Lease -LeaseEvents $fixture.LeaseEvents -BasePath $caseRoot)
            }
        }catch{$failureMessage=$_.Exception.Message}
        Assert-True ($failureMessage -like '*ConversationId is missing or malformed*') ($route+' discovery fails specifically on malformed canonical ConversationId in a separate unrelated campaign.')
        $after=Get-Qwen36RpgCampaign -CampaignId $targetCampaign.Metadata.CampaignId -BasePath $caseRoot
        $targetOutcomeEvents=@($after.Events|Where-Object{
            $_.EventType -in @('CampaignTurnRejected','CampaignTurnOutcomeUnknown') -and [string]$_.Data.RequestId -ceq $fixture.RequestId
        })
        Assert-True (@($after.Events).Count -eq $beforeCount -and
            (ConvertTo-Qwen36CompactJson -Value $after.Projection) -ceq $beforeProjection -and
            $targetOutcomeEvents.Count -eq 0) ($route+' malformed unrelated discovery metadata causes no target campaign event or projection mutation.')
    }

    # RequestId cardinality is checked before ConversationId filtering on both recovery routes.
    $dupPreRoot=New-TestQwen36RpgIsolatedBasePath -ParentRoot $root -Label 'recovery-duplicate-pre-link'
    $dupPreConversation=New-Qwen36Conversation -BasePath $dupPreRoot -ContextTokens 16384
    $dupPreCampaign=New-Qwen36RpgCampaign -CampaignName 'Conflicting duplicate pre-dispatch link' -ConversationId $dupPreConversation.Metadata.ConversationId -ContextTokens 16384 -BasePath $dupPreRoot
    $dupPre=New-TestQwen36RpgPreDispatchLeaseFixture -Campaign $dupPreCampaign -BasePath $dupPreRoot
    [void](Write-Qwen36RpgCampaignEvent -CampaignId $dupPreCampaign.Metadata.CampaignId -EventType 'CampaignTurnRequestLinked' -Data ([ordered]@{
        RequestId=$dupPre.RequestId;ConversationId=([Guid]::NewGuid().ToString('N'));TurnId=$dupPre.TurnId
        PlayerTurnEventId=$dupPre.PlayerTurnEventId;ContextPacketSha256=$dupPre.ContextPacketSha256
    }) -OperationId ('duplicate-pre-link-'+$dupPre.RequestId) -BasePath $dupPreRoot)
    $dupPreBefore=Get-Qwen36RpgCampaign -CampaignId $dupPreCampaign.Metadata.CampaignId -BasePath $dupPreRoot
    $dupPreBeforeProjection=ConvertTo-Qwen36CompactJson -Value $dupPreBefore.Projection
    $dupPreBeforeCount=@($dupPreBefore.Events).Count
    $dupPreFailure=''
    try{[void](Resolve-Qwen36RpgCampaignPreDispatchRejection -ConversationId $dupPre.ConversationId -RequestId $dupPre.RequestId -Lease $dupPre.Lease -LeaseEvents $dupPre.LeaseEvents -Reason 'Conflicting duplicate link.' -BasePath $dupPreRoot)}
    catch{$dupPreFailure=$_.Exception.Message}
    Assert-True ($dupPreFailure -like '*requires exactly one CampaignTurnRequestLinked event*found 2*') 'Pre-dispatch resolver identifies duplicate RequestId link cardinality before comparing ConversationId.'
    $dupPreAfter=Get-Qwen36RpgCampaign -CampaignId $dupPreCampaign.Metadata.CampaignId -BasePath $dupPreRoot
    Assert-True (@($dupPreAfter.Events).Count -eq $dupPreBeforeCount -and
        (ConvertTo-Qwen36CompactJson -Value $dupPreAfter.Projection) -ceq $dupPreBeforeProjection -and
        @($dupPreAfter.Events|Where-Object{$_.EventType -eq 'CampaignTurnRejected' -and [string]$_.Data.RequestId -ceq $dupPre.RequestId}).Count -eq 0) 'Pre-dispatch duplicate-link rejection leaves campaign event count/projection unchanged.'

    $dupAbandonedRoot=New-TestQwen36RpgIsolatedBasePath -ParentRoot $root -Label 'recovery-duplicate-abandoned-link'
    $dupAbandonedConversation=New-Qwen36Conversation -BasePath $dupAbandonedRoot -ContextTokens 16384
    $dupAbandonedCampaign=New-Qwen36RpgCampaign -CampaignName 'Conflicting duplicate abandoned link' -ConversationId $dupAbandonedConversation.Metadata.ConversationId -ContextTokens 16384 -BasePath $dupAbandonedRoot
    $dupAbandoned=New-TestQwen36RpgAbandonedLeaseFixture -Campaign $dupAbandonedCampaign -BasePath $dupAbandonedRoot
    [void](Write-Qwen36RpgCampaignEvent -CampaignId $dupAbandonedCampaign.Metadata.CampaignId -EventType 'CampaignTurnRequestLinked' -Data ([ordered]@{
        RequestId=$dupAbandoned.RequestId;ConversationId=([Guid]::NewGuid().ToString('N'));TurnId=$dupAbandoned.TurnId
        PlayerTurnEventId=$dupAbandoned.PlayerTurnEventId;ContextPacketSha256=$dupAbandoned.ContextPacketSha256
    }) -OperationId ('duplicate-abandoned-link-'+$dupAbandoned.RequestId) -BasePath $dupAbandonedRoot)
    $dupAbandonedBefore=Get-Qwen36RpgCampaign -CampaignId $dupAbandonedCampaign.Metadata.CampaignId -BasePath $dupAbandonedRoot
    $dupAbandonedBeforeProjection=ConvertTo-Qwen36CompactJson -Value $dupAbandonedBefore.Projection
    $dupAbandonedBeforeCount=@($dupAbandonedBefore.Events).Count
    $dupAbandonedFailure=''
    try{[void](Resolve-Qwen36RpgCampaignAbandonedLease -ConversationId $dupAbandoned.ConversationId -RequestId $dupAbandoned.RequestId -Lease $dupAbandoned.Lease -LeaseEvents $dupAbandoned.LeaseEvents -BasePath $dupAbandonedRoot)}
    catch{$dupAbandonedFailure=$_.Exception.Message}
    Assert-True ($dupAbandonedFailure -like '*requires exactly one CampaignTurnRequestLinked event*found 2*') 'Abandoned resolver identifies duplicate RequestId link cardinality before comparing ConversationId.'
    $dupAbandonedAfter=Get-Qwen36RpgCampaign -CampaignId $dupAbandonedCampaign.Metadata.CampaignId -BasePath $dupAbandonedRoot
    Assert-True (@($dupAbandonedAfter.Events).Count -eq $dupAbandonedBeforeCount -and
        (ConvertTo-Qwen36CompactJson -Value $dupAbandonedAfter.Projection) -ceq $dupAbandonedBeforeProjection -and
        @($dupAbandonedAfter.Events|Where-Object{$_.EventType -eq 'CampaignTurnOutcomeUnknown' -and [string]$_.Data.RequestId -ceq $dupAbandoned.RequestId}).Count -eq 0) 'Abandoned duplicate-link rejection leaves campaign event count/projection unchanged.'

    # Recovery packet fixtures independently construct zero, two, or one unequal packet record.
    foreach($route in @('PreDispatch','Abandoned')){
        foreach($failure in @('Missing','Duplicate','Mismatch')){
            $caseRoot=New-TestQwen36RpgIsolatedBasePath -ParentRoot $root -Label ('recovery-packet-'+$route+'-'+$failure)
            $packetConversation=New-Qwen36Conversation -BasePath $caseRoot -ContextTokens 16384
            $packetCampaign=New-Qwen36RpgCampaign -CampaignName ('Packet '+$route+' '+$failure) -ConversationId $packetConversation.Metadata.ConversationId -ContextTokens 16384 -BasePath $caseRoot
            $fixtureOptions=@{Campaign=$packetCampaign;BasePath=$caseRoot}
            if($failure -ceq 'Missing'){
                $fixtureOptions.OmitPacketEvent=$true
            }elseif($failure -ceq 'Mismatch'){
                $fixtureOptions.PacketEventSha256=('d'*64)
            }
            if($route -ceq 'PreDispatch'){
                $fixture=New-TestQwen36RpgPreDispatchLeaseFixture @fixtureOptions
            }else{
                $fixture=New-TestQwen36RpgAbandonedLeaseFixture @fixtureOptions
            }
            if($failure -ceq 'Duplicate'){
                Add-TestQwen36RpgContextPacketEvent -Campaign $packetCampaign -TurnId $fixture.TurnId -PacketSha256 $fixture.PacketEventSha256 -BasePath $caseRoot -OperationId ('duplicate-packet-'+$route+'-'+$fixture.RequestId)
            }
            $before=Get-Qwen36RpgCampaign -CampaignId $packetCampaign.Metadata.CampaignId -BasePath $caseRoot
            $beforeProjection=ConvertTo-Qwen36CompactJson -Value $before.Projection
            $beforeCount=@($before.Events).Count
            $packetEvents=@($before.Events|Where-Object{
                $_.EventType -eq 'RpgContextPacketPrepared' -and [string]$_.Data.TurnId -ceq $fixture.TurnId
            })
            $expectedCount=if($failure -ceq 'Missing'){0}elseif($failure -ceq 'Duplicate'){2}else{1}
            Assert-True ($packetEvents.Count -eq $expectedCount) ($route+' '+$failure+' fixture has exactly '+$expectedCount+' packet event(s) for the exact TurnId.')
            if($failure -ceq 'Mismatch'){
                Assert-True (
                    [string]$packetEvents[0].Data.PacketSha256 -ceq [string]$fixture.PacketEventSha256 -and
                    [string]$packetEvents[0].Data.PacketSha256 -cne [string]$fixture.ContextPacketSha256 -and
                    [string]$packetEvents[0].Data.PacketSha256 -match '^[0-9a-fA-F]{64}$'
                ) ($route+' mismatch fixture has one canonical packet-event digest, returned by the fixture, different from the linked ContextPacketSha256.')
            }elseif($failure -ceq 'Duplicate'){
                Assert-True (
                    [string]$fixture.PacketEventSha256 -ceq [string]$fixture.ContextPacketSha256 -and
                    @($packetEvents|Where-Object{[string]$_.Data.PacketSha256 -ceq [string]$fixture.PacketEventSha256}).Count -eq 2 -and
                    @($packetEvents|Select-Object -ExpandProperty EventId -Unique).Count -eq 2
                ) ($route+' duplicate fixture persists two distinct packet journal records with the exact returned packet digest for the TurnId.')
            }else{
                Assert-True ([string]$fixture.PacketEventSha256 -ceq [string]$fixture.ContextPacketSha256) ($route+' missing fixture returns the exact linked packet digest despite intentionally omitting its packet event.')
            }
            $capturedFailure=''
            try{
                if($route -ceq 'PreDispatch'){
                    [void](Resolve-Qwen36RpgCampaignPreDispatchRejection -ConversationId $fixture.ConversationId -RequestId $fixture.RequestId -Lease $fixture.Lease -LeaseEvents $fixture.LeaseEvents -Reason ('Packet '+$failure) -BasePath $caseRoot)
                }else{
                    [void](Resolve-Qwen36RpgCampaignAbandonedLease -ConversationId $fixture.ConversationId -RequestId $fixture.RequestId -Lease $fixture.Lease -LeaseEvents $fixture.LeaseEvents -BasePath $caseRoot)
                }
            }catch{$capturedFailure=$_.Exception.Message}
            if($failure -ceq 'Mismatch'){
                Assert-True ($capturedFailure -like '*context digest does not match its exact RpgContextPacketPrepared event*') ($route+' mismatch case fails specifically on digest inequality, not duplicate cardinality.')
            }else{
                Assert-True ($capturedFailure -like ('*requires exactly one RpgContextPacketPrepared event*found '+$expectedCount+'*')) ($route+' '+$failure+' case fails specifically on packet cardinality '+$expectedCount+'.')
            }
            $after=Get-Qwen36RpgCampaign -CampaignId $packetCampaign.Metadata.CampaignId -BasePath $caseRoot
            $outcomes=@($after.Events|Where-Object{
                $_.EventType -in @('CampaignTurnRejected','CampaignTurnOutcomeUnknown') -and [string]$_.Data.RequestId -ceq $fixture.RequestId
            })
            Assert-True (@($after.Events).Count -eq $beforeCount -and
                (ConvertTo-Qwen36CompactJson -Value $after.Projection) -ceq $beforeProjection -and
                $outcomes.Count -eq 0) ($route+' '+$failure+' evidence rejection performs no campaign event or projection mutation.')
        }
    }

    # A linked campaign must reject an incomplete modern identity before it appends
    # CampaignTurnRejected or changes the deterministic projection.
    $missingPreDispatchConversation=New-Qwen36Conversation -BasePath $root -ContextTokens 16384
    $missingPreDispatchCampaign=New-Qwen36RpgCampaign -CampaignName 'Missing process-start pre-dispatch identity fixture' -ConversationId $missingPreDispatchConversation.Metadata.ConversationId -ContextTokens 16384 -BasePath $root
    $missingPreDispatchFixture=New-TestQwen36RpgPreDispatchLeaseFixture -Campaign $missingPreDispatchCampaign -BasePath $root
    $missingPreDispatchLease=[pscustomobject]@{}
    foreach($property in $missingPreDispatchFixture.Lease.PSObject.Properties){
        if($property.Name -cne 'OwnerProcessStartTimeUtc'){
            $missingPreDispatchLease|Add-Member -NotePropertyName $property.Name -NotePropertyValue $property.Value
        }
    }
    $missingPreDispatchBefore=Get-Qwen36RpgCampaign -CampaignId $missingPreDispatchCampaign.Metadata.CampaignId -BasePath $root
    $missingPreDispatchBeforeProjection=ConvertTo-Json -InputObject $missingPreDispatchBefore.Projection -Depth 64 -Compress
    $missingPreDispatchBeforeEventCount=@($missingPreDispatchBefore.Events).Count
    Assert-Throws {
        Resolve-Qwen36RpgCampaignPreDispatchRejection -ConversationId $missingPreDispatchFixture.ConversationId -RequestId $missingPreDispatchFixture.RequestId -Lease $missingPreDispatchLease -LeaseEvents $missingPreDispatchFixture.LeaseEvents -Reason 'Missing modern process-start identity.' -BasePath $root
    } 'Linked campaign pre-dispatch recovery rejects a missing owner process-start timestamp.'
    $missingPreDispatchAfter=Get-Qwen36RpgCampaign -CampaignId $missingPreDispatchCampaign.Metadata.CampaignId -BasePath $root
    Assert-True (@($missingPreDispatchAfter.Events).Count -eq $missingPreDispatchBeforeEventCount -and
        @($missingPreDispatchAfter.Events|Where-Object{$_.EventType -eq 'CampaignTurnRejected' -and [string]$_.Data.RequestId -ceq $missingPreDispatchFixture.RequestId}).Count -eq 0 -and
        (ConvertTo-Json -InputObject $missingPreDispatchAfter.Projection -Depth 64 -Compress) -ceq $missingPreDispatchBeforeProjection) 'Missing linked pre-dispatch owner process-start identity is rejected before any campaign event or projection mutation.'
    $badPreDispatchLease=[pscustomobject]@{}
    foreach($property in $preDispatchFixture.Lease.PSObject.Properties){$badPreDispatchLease|Add-Member -NotePropertyName $property.Name -NotePropertyValue $property.Value}
    $badPreDispatchLease.OwnerThreadId++
    Assert-Throws { Resolve-Qwen36RpgCampaignPreDispatchRejection -ConversationId $preDispatchFixture.ConversationId -RequestId $preDispatchFixture.RequestId -Lease $badPreDispatchLease -LeaseEvents $preDispatchFixture.LeaseEvents -Reason 'Mismatch.' -BasePath $root } 'Pre-dispatch campaign reconciliation rejects a lease owner-thread mismatch against acquisition evidence.'

    # A process can also exit after RequestPrepared/RequestPending but before
    # dispatch. Recover that exact transition as a rejection, not as an unknown outcome.
    $preparedCrashConversation=New-Qwen36Conversation -BasePath $root -ContextTokens 16384
    $preparedCrashCampaign=New-Qwen36RpgCampaign -CampaignName 'Prepared pre-dispatch abandoned lease fixture' -ConversationId $preparedCrashConversation.Metadata.ConversationId -ContextTokens 16384 -BasePath $root
    $preparedCrashRequestId=[Guid]::NewGuid().ToString('N')
    $preparedCrashTurnId=[Guid]::NewGuid().ToString('N')
    $preparedCrashPlayer=Write-Qwen36RpgCampaignEvent -CampaignId $preparedCrashCampaign.Metadata.CampaignId -EventType 'PlayerTurnPrepared' -Data ([ordered]@{
        TurnId=$preparedCrashTurnId;TurnNumber=1;PlayerText='Synthetic prepared-before-dispatch turn.';Actor='UserControlledDalen'
    }) -OperationId ('prepared-crash-player-'+$preparedCrashRequestId) -BasePath $root
    $preparedCrashContextSha=Get-Qwen36Sha256Text -Text ('prepared-crash-context-'+$preparedCrashRequestId)
    Add-TestQwen36RpgContextPacketEvent -Campaign $preparedCrashCampaign -TurnId $preparedCrashTurnId -PacketSha256 $preparedCrashContextSha -BasePath $root
    $preparedCrashText='Synthetic prepared request that exits before dispatch.'
    $preparedCrashPayload=Get-Qwen36Sha256Text -Text $preparedCrashText
    [void](Write-Qwen36RpgCampaignEvent -CampaignId $preparedCrashCampaign.Metadata.CampaignId -EventType 'CampaignTurnRequestLinked' -Data ([ordered]@{
        RequestId=$preparedCrashRequestId;ConversationId=[string]$preparedCrashConversation.Metadata.ConversationId
        TurnId=$preparedCrashTurnId;PlayerTurnEventId=[string]$preparedCrashPlayer.EventId
        ContextPacketSha256=$preparedCrashContextSha
    }) -OperationId ('prepared-crash-link-'+$preparedCrashRequestId) -BasePath $root)
    $preparedCrashAdmission=Enter-Qwen36ConversationRequestLease -ConversationId ([string]$preparedCrashConversation.Metadata.ConversationId) -RequestId $preparedCrashRequestId -PayloadSha256 $preparedCrashPayload -PreparedData ([ordered]@{
        RequestId=$preparedCrashRequestId;UserText=$preparedCrashText;RequestSha256=$preparedCrashPayload
    }) -BasePath $root
    Assert-True ($preparedCrashAdmission.Status -ceq 'Admitted' -and [string]$preparedCrashAdmission.Lease.Status -ceq 'Acquired') 'Prepared-before-dispatch recovery fixture owns one exact acquired lease after RequestPending.'
    $preparedCrashIdentity=Get-Qwen36LeaseIdentitySummary -Active $preparedCrashAdmission.Lease
    [void](Add-Qwen36ConversationEvent -ConversationId ([string]$preparedCrashConversation.Metadata.ConversationId) -EventType 'RequestRejectedBeforeDispatch' -Data ([ordered]@{
        RequestId=$preparedCrashRequestId;UserText=$preparedCrashText;Reason='Synthetic lease owner exited after RequestPending but before dispatch.'
        NoAutomaticRetry=$true
    }) -BasePath $root)
    [void](Ensure-Qwen36ConversationActiveStatusEvent -ConversationId ([string]$preparedCrashConversation.Metadata.ConversationId) -RequestId $preparedCrashRequestId -Reason 'Synthetic lease owner exited before HTTP dispatch.' -BasePath $root)
    [void](Write-Qwen36LeaseEvent -BasePath $root -EventType 'LeaseRejectedBeforeDispatch' -Data ([ordered]@{
        LeaseId=[string]$preparedCrashIdentity.LeaseId;RequestId=$preparedCrashRequestId
        ConversationId=[string]$preparedCrashConversation.Metadata.ConversationId
        Reason='Synthetic owner exit after request preparation and before dispatch.'
    }))
    $preparedCrashLeasePaths=Get-Qwen36LeasePaths -BasePath $root
    $preparedCrashLeaseEvents=@(Read-Qwen36EventLog -Path $preparedCrashLeasePaths.EventsPath|Where-Object{[string]$_.Data.RequestId -ceq $preparedCrashRequestId})
    Close-Qwen36LeaseMutex -Mutex $preparedCrashAdmission.Lease.Mutex -OwnsMutex $true
    $preparedCrashAdmission.Lease.Mutex=$null
    $preparedCrashResult=Resolve-Qwen36RpgCampaignPreDispatchRejection -ConversationId ([string]$preparedCrashConversation.Metadata.ConversationId) -RequestId $preparedCrashRequestId -Lease $preparedCrashIdentity -LeaseEvents $preparedCrashLeaseEvents -Reason 'The prepared request exited before HTTP dispatch.' -BasePath $root
    $preparedCrashAfter=Get-Qwen36RpgCampaign -CampaignId $preparedCrashCampaign.Metadata.CampaignId -BasePath $root
    $preparedCrashRejected=@($preparedCrashAfter.Events|Where-Object{$_.EventType -eq 'CampaignTurnRejected' -and [string]$_.Data.RequestId -ceq $preparedCrashRequestId})
    Assert-True ($preparedCrashResult.Status -ceq 'RejectedBeforeDispatch' -and $preparedCrashAfter.Projection.Status -ceq 'Active') 'Prepared-before-dispatch recovery rejects exactly the linked RPG turn and leaves the campaign Active.'
    Assert-True ($preparedCrashRejected.Count -eq 1 -and $preparedCrashRejected[0].Data.NoAutomaticRetry -is [bool] -and [bool]$preparedCrashRejected[0].Data.NoAutomaticRetry -and $preparedCrashRejected[0].Data.GenerationDispatched -is [bool] -and -not [bool]$preparedCrashRejected[0].Data.GenerationDispatched) 'Prepared-before-dispatch recovery persists typed no-retry and no-generation evidence.'
    $preparedCrashAgain=Resolve-Qwen36RpgCampaignPreDispatchRejection -ConversationId ([string]$preparedCrashConversation.Metadata.ConversationId) -RequestId $preparedCrashRequestId -Lease $preparedCrashIdentity -LeaseEvents $preparedCrashLeaseEvents -Reason 'Repeated prepared recovery.' -BasePath $root
    Assert-True ($preparedCrashAgain.Status -ceq 'AlreadyRejectedBeforeDispatch' -and @((Get-Qwen36RpgCampaign -CampaignId $preparedCrashCampaign.Metadata.CampaignId -BasePath $root).Events|Where-Object{$_.EventType -eq 'CampaignTurnRejected' -and [string]$_.Data.RequestId -ceq $preparedCrashRequestId}).Count -eq 1) 'Prepared-before-dispatch campaign reconciliation is idempotent.'

    # Abandoned-owner Phase A must persist the RPG campaign unknown outcome before
    # the user acknowledgement. Reconciliation is idempotent and journal-bound.
    $abandonedConversation=New-Qwen36Conversation -BasePath $root -ContextTokens 16384
    $abandonedCampaign=New-Qwen36RpgCampaign -CampaignName 'Abandoned lease campaign fixture' -ConversationId $abandonedConversation.Metadata.ConversationId -ContextTokens 16384 -BasePath $root
    $abandonedFixture=New-TestQwen36RpgAbandonedLeaseFixture -Campaign $abandonedCampaign -BasePath $root
    $abandonedResult=Resolve-Qwen36RpgCampaignAbandonedLease -ConversationId $abandonedFixture.ConversationId -RequestId $abandonedFixture.RequestId -Lease $abandonedFixture.Lease -LeaseEvents $abandonedFixture.LeaseEvents -BasePath $root
    $abandonedAfter=Get-Qwen36RpgCampaign -CampaignId $abandonedCampaign.Metadata.CampaignId -BasePath $root
    $abandonedUnknown=@($abandonedAfter.Events|Where-Object{$_.EventType -eq 'CampaignTurnOutcomeUnknown' -and [string]$_.Data.RequestId -ceq $abandonedFixture.RequestId})
    Assert-True ($abandonedResult.Status -ceq 'OutcomeUnknown' -and $abandonedAfter.Projection.Status -ceq 'OutcomeUnknown') 'Abandoned lease Phase A writes the exact linked RPG campaign OutcomeUnknown before acknowledgement.'
    Assert-True ($abandonedUnknown.Count -eq 1 -and [bool]$abandonedUnknown[0].Data.NoReplay -and [string]$abandonedUnknown[0].Data.LeaseIdentity.DispatchId -ceq [string]$abandonedFixture.Lease.DispatchId) 'Abandoned campaign outcome stores one no-replay event with the full dispatch-bound lease identity.'
    $abandonedAgain=Resolve-Qwen36RpgCampaignAbandonedLease -ConversationId $abandonedFixture.ConversationId -RequestId $abandonedFixture.RequestId -Lease $abandonedFixture.Lease -LeaseEvents $abandonedFixture.LeaseEvents -BasePath $root
    $abandonedAfterRepeat=Get-Qwen36RpgCampaign -CampaignId $abandonedCampaign.Metadata.CampaignId -BasePath $root
    Assert-True ($abandonedAgain.Status -ceq 'AlreadyOutcomeUnknown' -and @($abandonedAfterRepeat.Events|Where-Object{$_.EventType -eq 'CampaignTurnOutcomeUnknown' -and [string]$_.Data.RequestId -ceq $abandonedFixture.RequestId}).Count -eq 1) 'Repeated abandoned-lease reconciliation is idempotent.'
    $badAbandonedLease=[pscustomobject]@{}
    foreach($property in $abandonedFixture.Lease.PSObject.Properties){$badAbandonedLease|Add-Member -NotePropertyName $property.Name -NotePropertyValue $property.Value}
    $badAbandonedLease.LeaseId=[Guid]::NewGuid().ToString('N')
    Assert-Throws { Resolve-Qwen36RpgCampaignAbandonedLease -ConversationId $abandonedFixture.ConversationId -RequestId $abandonedFixture.RequestId -Lease $badAbandonedLease -LeaseEvents $abandonedFixture.LeaseEvents -BasePath $root } 'Abandoned campaign reconciliation rejects an in-memory lease whose eight-field tuple conflicts with the acquisition journal.'

    # A linked campaign must reject a dispatched abandoned lease without its modern
    # process-start identity before CampaignTurnOutcomeUnknown or projection mutation.
    $missingAbandonedConversation=New-Qwen36Conversation -BasePath $root -ContextTokens 16384
    $missingAbandonedCampaign=New-Qwen36RpgCampaign -CampaignName 'Missing process-start abandoned identity fixture' -ConversationId $missingAbandonedConversation.Metadata.ConversationId -ContextTokens 16384 -BasePath $root
    $missingAbandonedFixture=New-TestQwen36RpgAbandonedLeaseFixture -Campaign $missingAbandonedCampaign -BasePath $root
    $missingAbandonedLease=[pscustomobject]@{}
    foreach($property in $missingAbandonedFixture.Lease.PSObject.Properties){
        if($property.Name -cne 'OwnerProcessStartTimeUtc'){
            $missingAbandonedLease|Add-Member -NotePropertyName $property.Name -NotePropertyValue $property.Value
        }
    }
    $missingAbandonedBefore=Get-Qwen36RpgCampaign -CampaignId $missingAbandonedCampaign.Metadata.CampaignId -BasePath $root
    $missingAbandonedBeforeProjection=ConvertTo-Json -InputObject $missingAbandonedBefore.Projection -Depth 64 -Compress
    $missingAbandonedBeforeEventCount=@($missingAbandonedBefore.Events).Count
    Assert-Throws {
        Resolve-Qwen36RpgCampaignAbandonedLease -ConversationId $missingAbandonedFixture.ConversationId -RequestId $missingAbandonedFixture.RequestId -Lease $missingAbandonedLease -LeaseEvents $missingAbandonedFixture.LeaseEvents -BasePath $root
    } 'Linked campaign abandoned-lease recovery rejects a missing owner process-start timestamp.'
    $missingAbandonedAfter=Get-Qwen36RpgCampaign -CampaignId $missingAbandonedCampaign.Metadata.CampaignId -BasePath $root
    Assert-True (@($missingAbandonedAfter.Events).Count -eq $missingAbandonedBeforeEventCount -and
        @($missingAbandonedAfter.Events|Where-Object{$_.EventType -eq 'CampaignTurnOutcomeUnknown' -and [string]$_.Data.RequestId -ceq $missingAbandonedFixture.RequestId}).Count -eq 0 -and
        (ConvertTo-Json -InputObject $missingAbandonedAfter.Projection -Depth 64 -Compress) -ceq $missingAbandonedBeforeProjection) 'Missing linked abandoned-lease process-start identity is rejected before any campaign event or projection mutation.'

    # Direct production-finalizer tests each use an isolated base root.
    $finalizerRoot=New-TestQwen36RpgIsolatedBasePath -ParentRoot $root -Label 'finalizer-valid'
    $finalizerConversation=New-Qwen36Conversation -BasePath $finalizerRoot -ContextTokens 16384
    $finalizerCampaign=New-Qwen36RpgCampaign -CampaignName 'Direct finalizer happy-path fixture' -ConversationId $finalizerConversation.Metadata.ConversationId -ContextTokens 16384 -BasePath $finalizerRoot
    $finalizerFixture=New-TestQwen36RpgAcknowledgedFinalizationFixture -Campaign $finalizerCampaign -BasePath $finalizerRoot
    $finalizerBefore=Get-Qwen36RpgCampaign -CampaignId $finalizerCampaign.Metadata.CampaignId -BasePath $finalizerRoot
    $finalizerConversationBefore=Get-Qwen36Conversation -ConversationId $finalizerFixture.ConversationId -BasePath $finalizerRoot
    $preAckValidRequestId=Assert-Qwen36RpgUnknownOutcomeRequestIdentity -Campaign $finalizerBefore -Conversation $finalizerConversationBefore -BasePath $finalizerRoot
    Assert-True ($preAckValidRequestId -ceq $finalizerFixture.RequestId) 'Production pre-acknowledgement validator accepts the exact current RequestId, archived lease and durable turn/packet link.'
    $finalizerResult=Complete-Qwen36RpgCampaignUnknownAcknowledgement -ConversationId $finalizerFixture.ConversationId -RequestId $finalizerFixture.RequestId -BasePath $finalizerRoot
    $finalizerAfter=Get-Qwen36RpgCampaign -CampaignId $finalizerCampaign.Metadata.CampaignId -BasePath $finalizerRoot
    $finalizerActive=@($finalizerAfter.Events|Where-Object{$_.EventType -eq 'CampaignStatusChanged' -and [string]$_.Data.Status -ceq 'Active' -and [string]$_.Data.RequestId -ceq $finalizerFixture.RequestId})
    Assert-True ($finalizerResult.Status -ceq 'CampaignReactivated' -and $finalizerAfter.Projection.Status -ceq 'Active') 'Production no-retry finalizer returns its CampaignReactivated contract for a fully evidenced linked campaign.'
    Assert-True ($finalizerActive.Count -eq 1 -and [string]$finalizerActive[0].Data.TurnId -ceq $finalizerFixture.TurnId) 'Production finalizer writes exactly one Active event for the validated exact turn.'
    $finalizerCount=$finalizerAfter.Events.Count
    $finalizerRepeat=Complete-Qwen36RpgCampaignUnknownAcknowledgement -ConversationId $finalizerFixture.ConversationId -RequestId $finalizerFixture.RequestId -BasePath $finalizerRoot
    $finalizerRepeatedCampaign=Get-Qwen36RpgCampaign -CampaignId $finalizerCampaign.Metadata.CampaignId -BasePath $finalizerRoot
    Assert-True ($finalizerRepeat.Status -ceq 'AlreadyActive' -and $finalizerRepeatedCampaign.Events.Count -eq $finalizerCount) 'Production finalizer is idempotent and does not append a second Active event.'

    # Campaignless compatibility is independently exercised in an empty campaign root.
    $campaignlessRoot=New-TestQwen36RpgIsolatedBasePath -ParentRoot $root -Label 'finalizer-campaignless'
    $campaignlessResult=Complete-Qwen36RpgCampaignUnknownAcknowledgement -ConversationId ([Guid]::NewGuid().ToString('N')) -RequestId ([Guid]::NewGuid().ToString('N')) -BasePath $campaignlessRoot
    Assert-True ($campaignlessResult.Status -ceq 'NoLinkedCampaign') 'Campaignless legacy acknowledgement remains a safe NoLinkedCampaign no-op.'

    # The target campaign is valid; a different malformed unrelated directory forces
    # fail-closed discovery before the target campaign or projection can be mutated.
    $badDiscoveryRoot=New-TestQwen36RpgIsolatedBasePath -ParentRoot $root -Label 'finalizer-malformed-unrelated'
    $badTargetConversation=New-Qwen36Conversation -BasePath $badDiscoveryRoot -ContextTokens 16384
    $badTargetCampaign=New-Qwen36RpgCampaign -CampaignName 'Valid finalizer target' -ConversationId $badTargetConversation.Metadata.ConversationId -ContextTokens 16384 -BasePath $badDiscoveryRoot
    $badTargetFixture=New-TestQwen36RpgAcknowledgedFinalizationFixture -Campaign $badTargetCampaign -BasePath $badDiscoveryRoot
    $badUnrelatedConversation=New-Qwen36Conversation -BasePath $badDiscoveryRoot -ContextTokens 16384
    $badUnrelatedCampaign=New-Qwen36RpgCampaign -CampaignName 'Separate malformed unrelated campaign' -ConversationId $badUnrelatedConversation.Metadata.ConversationId -ContextTokens 16384 -BasePath $badDiscoveryRoot
    $badUnrelatedPath=Join-Path (Join-Path (Get-Qwen36RpgCampaignRoot -BasePath $badDiscoveryRoot) ([string]$badUnrelatedCampaign.Metadata.CampaignId)) 'campaign.json'
    $badUnrelatedMetadata=Get-Content -LiteralPath $badUnrelatedPath -Raw -Encoding UTF8|ConvertFrom-Json
    $badUnrelatedMetadata.ConversationId='not-a-canonical-conversation-id'
    Write-Qwen36AtomicJson -Path $badUnrelatedPath -Value $badUnrelatedMetadata
    $badTargetBefore=Get-Qwen36RpgCampaign -CampaignId $badTargetCampaign.Metadata.CampaignId -BasePath $badDiscoveryRoot
    $badTargetProjection=ConvertTo-Qwen36CompactJson -Value $badTargetBefore.Projection
    $badTargetCount=@($badTargetBefore.Events).Count
    $badDiscoveryFailure=''
    try{
        [void](Complete-Qwen36RpgCampaignUnknownAcknowledgement -ConversationId $badTargetFixture.ConversationId -RequestId $badTargetFixture.RequestId -BasePath $badDiscoveryRoot)
    }catch{$badDiscoveryFailure=$_.Exception.Message}
    Assert-True ($badDiscoveryFailure -like '*ConversationId is missing or malformed*') 'Production finalizer rejects a separate malformed unrelated campaign directory after the target itself is valid.'
    $badTargetAfter=Get-Qwen36RpgCampaign -CampaignId $badTargetCampaign.Metadata.CampaignId -BasePath $badDiscoveryRoot
    Assert-True (@($badTargetAfter.Events).Count -eq $badTargetCount -and
        (ConvertTo-Qwen36CompactJson -Value $badTargetAfter.Projection) -ceq $badTargetProjection -and
        @($badTargetAfter.Events|Where-Object{$_.EventType -eq 'CampaignStatusChanged' -and [string]$_.Data.Status -ceq 'Active' -and [string]$_.Data.RequestId -ceq $badTargetFixture.RequestId}).Count -eq 0) 'Malformed unrelated metadata causes no target campaign event, Active transition or projection mutation.'

    # The production finalizer must distinguish zero/duplicate/contradictory RequestId
    # links and missing/duplicate/mismatched packet evidence. Each case has its own root.
    foreach($failure in @('ZeroLinks','DuplicateLinks','ContradictoryLink','MissingPacket','DuplicatePacket','MismatchedPacket')){
        $caseRoot=New-TestQwen36RpgIsolatedBasePath -ParentRoot $root -Label ('finalizer-'+$failure)
        $evidenceConversation=New-Qwen36Conversation -BasePath $caseRoot -ContextTokens 16384
        $evidenceCampaign=New-Qwen36RpgCampaign -CampaignName ('Direct finalizer '+$failure) -ConversationId $evidenceConversation.Metadata.ConversationId -ContextTokens 16384 -BasePath $caseRoot
        $evidenceFixture=New-TestQwen36RpgAcknowledgedFinalizationFixture -Campaign $evidenceCampaign -BasePath $caseRoot -EvidenceMode $failure
        $evidenceBefore=Get-Qwen36RpgCampaign -CampaignId $evidenceCampaign.Metadata.CampaignId -BasePath $caseRoot
        $evidenceBeforeProjection=ConvertTo-Qwen36CompactJson -Value $evidenceBefore.Projection
        $evidenceBeforeCount=@($evidenceBefore.Events).Count
        $requestLinks=@($evidenceBefore.Events|Where-Object{$_.EventType -eq 'CampaignTurnRequestLinked' -and [string]$_.Data.RequestId -ceq $evidenceFixture.RequestId})
        $packetEvents=@($evidenceBefore.Events|Where-Object{$_.EventType -eq 'RpgContextPacketPrepared' -and [string]$_.Data.TurnId -ceq $evidenceFixture.TurnId})
        $expectedLinks=if($failure -ceq 'ZeroLinks'){0}elseif($failure -in @('DuplicateLinks','ContradictoryLink')){2}else{1}
        $expectedPackets=if($failure -ceq 'MissingPacket'){0}elseif($failure -ceq 'DuplicatePacket'){2}else{1}
        Assert-True ($requestLinks.Count -eq $expectedLinks) ('Finalizer '+$failure+' fixture contains exactly '+$expectedLinks+' request link(s) for the RequestId.')
        Assert-True ($packetEvents.Count -eq $expectedPackets) ('Finalizer '+$failure+' fixture contains exactly '+$expectedPackets+' packet event(s) for the TurnId.')
        if($failure -ceq 'MismatchedPacket'){
            $packetDigest=[string]$packetEvents[0].Data.PacketSha256
            Assert-True ($packetDigest -ceq [string]$evidenceFixture.PacketEventSha256 -and
                $packetDigest -cne [string]$evidenceFixture.ContextPacketSha256 -and
                $packetDigest.Length -eq 64 -and $packetDigest -match '^[0-9a-fA-F]{64}') 'Finalizer mismatch fixture contains one canonical returned packet-event digest unequal to the linked digest.'
        }elseif($failure -ceq 'DuplicatePacket'){
            Assert-True ([string]$evidenceFixture.PacketEventSha256 -ceq [string]$evidenceFixture.ContextPacketSha256 -and
                @($packetEvents|Where-Object{[string]$_.Data.PacketSha256 -ceq [string]$evidenceFixture.PacketEventSha256}).Count -eq 2 -and
                @($packetEvents|Select-Object -ExpandProperty EventId -Unique).Count -eq 2) 'Finalizer duplicate packet fixture contains two distinct events with the exact returned matching digest.'
        }elseif($failure -ceq 'MissingPacket'){
            Assert-True ([string]$evidenceFixture.PacketEventSha256 -ceq [string]$evidenceFixture.ContextPacketSha256) 'Finalizer missing packet fixture returns the exact linked digest despite omitting the packet event.'
        }
        $capturedFailure=''
        try{
            [void](Complete-Qwen36RpgCampaignUnknownAcknowledgement -ConversationId $evidenceFixture.ConversationId -RequestId $evidenceFixture.RequestId -BasePath $caseRoot)
        }catch{$capturedFailure=$_.Exception.Message}
        if($failure -ceq 'ZeroLinks'){
            Assert-True ($capturedFailure -like '*requires exactly one CampaignTurnRequestLinked event*found 0*') 'Production finalizer rejects zero request links for the intended cardinality reason.'
        }elseif($failure -in @('DuplicateLinks','ContradictoryLink')){
            Assert-True ($capturedFailure -like '*requires exactly one CampaignTurnRequestLinked event*found 2*') ('Production finalizer rejects '+$failure+' before filtering by ConversationId.')
        }elseif($failure -ceq 'MissingPacket'){
            Assert-True ($capturedFailure -like '*requires exactly one RpgContextPacketPrepared event*found 0*') 'Production finalizer rejects missing packet evidence for the intended cardinality reason.'
        }elseif($failure -ceq 'DuplicatePacket'){
            Assert-True ($capturedFailure -like '*requires exactly one RpgContextPacketPrepared event*found 2*') 'Production finalizer rejects duplicate packet evidence for the intended cardinality reason.'
        }else{
            Assert-True ($capturedFailure -like '*context digest does not match its exact RpgContextPacketPrepared event*') 'Production finalizer rejects a unique but digest-mismatched packet for the intended inequality reason.'
        }
        $evidenceAfter=Get-Qwen36RpgCampaign -CampaignId $evidenceCampaign.Metadata.CampaignId -BasePath $caseRoot
        Assert-True (@($evidenceAfter.Events).Count -eq $evidenceBeforeCount -and
            (ConvertTo-Qwen36CompactJson -Value $evidenceAfter.Projection) -ceq $evidenceBeforeProjection -and
            @($evidenceAfter.Events|Where-Object{$_.EventType -eq 'CampaignStatusChanged' -and [string]$_.Data.Status -ceq 'Active' -and [string]$_.Data.RequestId -ceq $evidenceFixture.RequestId}).Count -eq 0) ('Production finalizer rejects '+$failure+' before Active or event/projection mutation.')
    }

    # A historical archive and a distinct newer active lease are both persisted.
    # The real finalizer must validate the historical record without altering the newer lease.
    $historicalRoot=New-TestQwen36RpgIsolatedBasePath -ParentRoot $root -Label 'finalizer-historical'
    $historicalConversation=New-Qwen36Conversation -BasePath $historicalRoot -ContextTokens 16384
    $historicalCampaign=New-Qwen36RpgCampaign -CampaignName 'Historical finalizer fixture' -ConversationId $historicalConversation.Metadata.ConversationId -ContextTokens 16384 -BasePath $historicalRoot
    $historicalFixture=New-TestQwen36RpgAcknowledgedFinalizationFixture -Campaign $historicalCampaign -BasePath $historicalRoot -Historical
    $historicalLeasePaths=Get-Qwen36LeasePaths -BasePath $historicalRoot
    $newerActiveBefore=[IO.File]::ReadAllText($historicalLeasePaths.ActivePath)
    $newerStateBefore=Get-Qwen36LeaseActive -BasePath $historicalRoot
    Assert-True ([string]$newerStateBefore.RequestId -ceq $historicalFixture.NewerRequestId -and [string]$newerStateBefore.Status -ceq 'Acquired') 'Historical fixture has a real newer acquired lease in active.json.'
    $historicalBefore=Get-Qwen36RpgCampaign -CampaignId $historicalCampaign.Metadata.CampaignId -BasePath $historicalRoot
    $historicalBeforeProjection=ConvertTo-Qwen36CompactJson -Value $historicalBefore.Projection
    $historicalBeforeCount=@($historicalBefore.Events).Count
    $historicalResult=Complete-Qwen36RpgCampaignUnknownAcknowledgement -ConversationId $historicalFixture.ConversationId -RequestId $historicalFixture.RequestId -BasePath $historicalRoot
    $historicalAfter=Get-Qwen36RpgCampaign -CampaignId $historicalCampaign.Metadata.CampaignId -BasePath $historicalRoot
    $newerActiveAfter=[IO.File]::ReadAllText($historicalLeasePaths.ActivePath)
    $newerStateAfter=Get-Qwen36LeaseActive -BasePath $historicalRoot
    Assert-True ($historicalResult.Status -ceq 'AcknowledgedSuperseded' -and $newerActiveBefore -ceq $newerActiveAfter) 'Historical production finalization preserves newer active.json byte-for-byte.'
    Assert-True ([string]$newerStateAfter.RequestId -ceq $historicalFixture.NewerRequestId -and [string]$newerStateAfter.LeaseId -ceq [string]$historicalFixture.NewerLease.LeaseId -and [string]$newerStateAfter.Status -ceq 'Acquired') 'Historical finalization preserves the newer active lease identity and state.'
    Assert-True (@($historicalAfter.Events).Count -eq $historicalBeforeCount -and
        (ConvertTo-Qwen36CompactJson -Value $historicalAfter.Projection) -ceq $historicalBeforeProjection -and
        @($historicalAfter.Events|Where-Object{$_.EventType -eq 'CampaignStatusChanged' -and [string]$_.Data.Status -ceq 'Active' -and [string]$_.Data.RequestId -ceq $historicalFixture.RequestId}).Count -eq 0) 'Historical finalization validates but does not rewrite the historical campaign or newer lease.'

        # The real pre-acknowledgement validator must reject contradictory request links
    # before the caller may solicit the user's no-retry acknowledgement.
    $preAckDuplicateRoot=New-TestQwen36RpgIsolatedBasePath -ParentRoot $root -Label 'preack-duplicate-link'
    $preAckDuplicateConversation=New-Qwen36Conversation -BasePath $preAckDuplicateRoot -ContextTokens 16384
    $preAckDuplicateCampaign=New-Qwen36RpgCampaign -CampaignName 'Pre-ack contradictory duplicate link' -ConversationId $preAckDuplicateConversation.Metadata.ConversationId -ContextTokens 16384 -BasePath $preAckDuplicateRoot
    $preAckDuplicateFixture=New-TestQwen36RpgAcknowledgedFinalizationFixture -Campaign $preAckDuplicateCampaign -BasePath $preAckDuplicateRoot
    [void](Write-Qwen36RpgCampaignEvent -CampaignId $preAckDuplicateCampaign.Metadata.CampaignId -EventType 'CampaignTurnRequestLinked' -Data ([ordered]@{
        RequestId=$preAckDuplicateFixture.RequestId;ConversationId=([Guid]::NewGuid().ToString('N'))
        TurnId=$preAckDuplicateFixture.TurnId;PlayerTurnEventId=([Guid]::NewGuid().ToString('N'))
        ContextPacketSha256=$preAckDuplicateFixture.ContextPacketSha256
    }) -OperationId ('preack-duplicate-link-'+$preAckDuplicateFixture.RequestId) -BasePath $preAckDuplicateRoot)
    $preAckDuplicateCampaignRead=Get-Qwen36RpgCampaign -CampaignId $preAckDuplicateCampaign.Metadata.CampaignId -BasePath $preAckDuplicateRoot
    $preAckDuplicateBeforeProjection=ConvertTo-Qwen36CompactJson -Value $preAckDuplicateCampaignRead.Projection
    $preAckDuplicateBeforeCount=@($preAckDuplicateCampaignRead.Events).Count
    $preAckDuplicateConversationRead=Get-Qwen36Conversation -ConversationId $preAckDuplicateFixture.ConversationId -BasePath $preAckDuplicateRoot
    $preAckDuplicateFailure=''
    try{
        [void](Assert-Qwen36RpgUnknownOutcomeRequestIdentity -Campaign $preAckDuplicateCampaignRead -Conversation $preAckDuplicateConversationRead -BasePath $preAckDuplicateRoot)
    }catch{$preAckDuplicateFailure=$_.Exception.Message}
    Assert-True ($preAckDuplicateFailure -like '*requires exactly one CampaignTurnRequestLinked event*found 2*') 'Pre-acknowledgement validator rejects all RequestId-scoped links before comparing the contradictory ConversationId.'
    $preAckDuplicateAfter=Get-Qwen36RpgCampaign -CampaignId $preAckDuplicateCampaign.Metadata.CampaignId -BasePath $preAckDuplicateRoot
    Assert-True (@($preAckDuplicateAfter.Events).Count -eq $preAckDuplicateBeforeCount -and
        (ConvertTo-Qwen36CompactJson -Value $preAckDuplicateAfter.Projection) -ceq $preAckDuplicateBeforeProjection) 'Pre-acknowledgement duplicate-link rejection preserves campaign event count and projection.'
    Assert-True (@($preAckDuplicateAfter.Events|Where-Object{$_.EventType -eq 'CampaignStatusChanged' -and [string]$_.Data.Status -ceq 'Active' -and [string]$_.Data.RequestId -ceq $preAckDuplicateFixture.RequestId}).Count -eq 0) 'Pre-acknowledgement duplicate-link rejection performs no Active campaign write.'

    $preAckMismatchRoot=New-TestQwen36RpgIsolatedBasePath -ParentRoot $root -Label 'preack-packet-mismatch'
    $preAckMismatchConversation=New-Qwen36Conversation -BasePath $preAckMismatchRoot -ContextTokens 16384
    $preAckMismatchCampaign=New-Qwen36RpgCampaign -CampaignName 'Pre-ack packet digest mismatch' -ConversationId $preAckMismatchConversation.Metadata.ConversationId -ContextTokens 16384 -BasePath $preAckMismatchRoot
    $preAckMismatchFixture=New-TestQwen36RpgAcknowledgedFinalizationFixture -Campaign $preAckMismatchCampaign -BasePath $preAckMismatchRoot -EvidenceMode 'MismatchedPacket'
    $preAckMismatchCampaignRead=Get-Qwen36RpgCampaign -CampaignId $preAckMismatchCampaign.Metadata.CampaignId -BasePath $preAckMismatchRoot
    $preAckMismatchBeforeProjection=ConvertTo-Qwen36CompactJson -Value $preAckMismatchCampaignRead.Projection
    $preAckMismatchBeforeCount=@($preAckMismatchCampaignRead.Events).Count
    $preAckMismatchConversationRead=Get-Qwen36Conversation -ConversationId $preAckMismatchFixture.ConversationId -BasePath $preAckMismatchRoot
    $preAckMismatchFailure=''
    try{
        [void](Assert-Qwen36RpgUnknownOutcomeRequestIdentity -Campaign $preAckMismatchCampaignRead -Conversation $preAckMismatchConversationRead -BasePath $preAckMismatchRoot)
    }catch{$preAckMismatchFailure=$_.Exception.Message}
    Assert-True ($preAckMismatchFailure -like '*context digest does not match its exact RpgContextPacketPrepared event*') 'Pre-acknowledgement validator rejects a unique packet event with the wrong canonical digest before any user prompt.'
    $preAckMismatchAfter=Get-Qwen36RpgCampaign -CampaignId $preAckMismatchCampaign.Metadata.CampaignId -BasePath $preAckMismatchRoot
    Assert-True (@($preAckMismatchAfter.Events).Count -eq $preAckMismatchBeforeCount -and
        (ConvertTo-Qwen36CompactJson -Value $preAckMismatchAfter.Projection) -ceq $preAckMismatchBeforeProjection) 'Pre-acknowledgement packet-digest rejection preserves campaign event count and projection.'
    Assert-True (@($preAckMismatchAfter.Events|Where-Object{$_.EventType -eq 'CampaignStatusChanged' -and [string]$_.Data.Status -ceq 'Active' -and [string]$_.Data.RequestId -ceq $preAckMismatchFixture.RequestId}).Count -eq 0) 'Pre-acknowledgement packet-digest rejection performs no Active campaign write.'

$mismatchConversation=New-Qwen36Conversation -BasePath $root -ContextTokens 16384
    $mismatchCampaign=New-Qwen36RpgCampaign -CampaignName 'Request identity mismatch fixture' -ConversationId $mismatchConversation.Metadata.ConversationId -ContextTokens 16384 -BasePath $root
    $mismatchFixture=New-TestQwen36RpgUnknownTurnFixture -Campaign $mismatchCampaign -RequestId ([Guid]::NewGuid().ToString('N')) -BasePath $root

    $matchingConversation=New-Qwen36Conversation -BasePath $root -ContextTokens 16384
    $matchingCampaign=New-Qwen36RpgCampaign -CampaignName 'Matching request acknowledgement fixture' -ConversationId $matchingConversation.Metadata.ConversationId -ContextTokens 16384 -BasePath $root
    $priorMatchingFixture=New-TestQwen36RpgUnknownTurnFixture -Campaign $matchingCampaign -RequestId ([Guid]::NewGuid().ToString('N')) -BasePath $root
    [void](Write-Qwen36RpgCampaignEvent -CampaignId $matchingCampaign.Metadata.CampaignId -EventType 'CampaignStatusChanged' -Data ([ordered]@{
        Status='Active';Reason='Prior request completed no-retry acknowledgement.';RequestId=$priorMatchingFixture.RequestId
        TurnId=$priorMatchingFixture.TurnId;PlayerTurnEventId=$priorMatchingFixture.PlayerTurnEventId
    }) -OperationId ('prior-matching-active-'+$priorMatchingFixture.RequestId) -BasePath $root)
    $matchingFixture=New-TestQwen36RpgUnknownTurnFixture -Campaign $matchingCampaign -RequestId ([Guid]::NewGuid().ToString('N')) -BasePath $root

    $recoveryConversation=New-Qwen36Conversation -BasePath $root -ContextTokens 16384
    $recoveryCampaign=New-Qwen36RpgCampaign -CampaignName 'Durable acknowledgement recovery fixture' -ConversationId $recoveryConversation.Metadata.ConversationId -ContextTokens 16384 -BasePath $root
    $recoveryFixture=New-TestQwen36RpgUnknownTurnFixture -Campaign $recoveryCampaign -RequestId ([Guid]::NewGuid().ToString('N')) -BasePath $root

    $script:fakeRpgConversation=$null
    $script:fakeBlockingLease=$null
    $script:fakeLeaseIdentityEvidence=$null
    $script:activeRpgCampaignIdForResolver=''
    $script:resolveCallCount=0
    $script:consoleDisplayLines=New-Object System.Collections.ArrayList
    function Get-Qwen36UnresolvedLeaseDisplay {param([string]$BasePath='') return $script:fakeBlockingLease}
    function Get-Qwen36UnknownOutcomeIdentityEvidence {
        param([string]$RequestId,[string]$ConversationId,[string]$BasePath='',[switch]$RequireGlobalAcknowledgement)
        if($null -eq $script:fakeLeaseIdentityEvidence -or
           [string]$script:fakeLeaseIdentityEvidence.Lease.RequestId -cne $RequestId -or
           [string]$script:fakeLeaseIdentityEvidence.Lease.ConversationId -cne $ConversationId){
            throw 'Synthetic exact lease evidence does not match the requested RequestId/ConversationId.'
        }
        return $script:fakeLeaseIdentityEvidence
    }
    function Get-Qwen36Conversation {param([string]$ConversationId,[string]$BasePath='') return $script:fakeRpgConversation}
    function Resolve-Qwen36ConversationUnknownOutcome {
        param([string]$ConversationId,[string]$ExpectedRequestId,[string]$Confirmation,[string]$BasePath='')
        $script:resolveCallCount++
        if($Confirmation -cne 'I ACKNOWLEDGE THE PRIOR REQUEST OUTCOME IS UNKNOWN AND WILL NOT RETRY IT'){throw 'Synthetic acknowledgement phrase mismatch.'}
        $requestId=[string]$ExpectedRequestId
        if($requestId -cne [string]$script:fakeRpgConversation.Metadata.LastRequestId -or $ConversationId -cne [string]$script:fakeRpgConversation.Metadata.ConversationId){throw 'Synthetic resolver received a mismatched identity.'}
        $existing=@($script:fakeRpgConversation.Events|Where-Object{$_.EventType -eq 'RequestOutcomeUnknownAcknowledged' -and [string]$_.Data.RequestId -ceq $requestId})
        if($existing.Count -eq 0){
            $script:fakeRpgConversation.Events=@($script:fakeRpgConversation.Events)+@([pscustomobject]@{EventType='RequestOutcomeUnknownAcknowledged';Sequence=3;Data=[pscustomobject]@{RequestId=$requestId;NoRetry=$true}})
        }
        $script:fakeRpgConversation.Metadata.Status='Active'
        $campaign=Get-Qwen36RpgCampaign -CampaignId $script:activeRpgCampaignIdForResolver -BasePath $BasePath
        $link=@($campaign.Events|Where-Object{$_.EventType -eq 'CampaignTurnRequestLinked' -and [string]$_.Data.RequestId -ceq $requestId})
        if($link.Count -ne 1){throw 'Synthetic resolver cannot find the exact campaign link.'}
        $activated=@($campaign.Events|Where-Object{$_.EventType -eq 'CampaignStatusChanged' -and [string]$_.Data.Status -ceq 'Active' -and [string]$_.Data.RequestId -ceq $requestId})
        if($activated.Count -eq 0){
            [void](Write-Qwen36RpgCampaignEvent -CampaignId $script:activeRpgCampaignIdForResolver -EventType 'CampaignStatusChanged' -Data ([ordered]@{
                Status='Active'
                Reason='Synthetic durable no-retry campaign finalization.'
                RequestId=$requestId
                TurnId=[string]$link[0].Data.TurnId
                PlayerTurnEventId=[string]$link[0].Data.PlayerTurnEventId
            }) -OperationId ('fixture-ack-'+$requestId) -BasePath $BasePath)
        }
    }
    function Read-Host {
        param([string]$Prompt)
        [void]$script:consoleReadPrompts.Add($Prompt)
        if($script:consoleInputQueue.Count -eq 0){throw ('Unexpected prompt in OutcomeUnknown test: '+$Prompt)}
        return [string]$script:consoleInputQueue.Dequeue()
    }
    function Write-Host {
        param([AllowNull()][object]$Object,[ConsoleColor]$ForegroundColor,[switch]$NoNewline)
        [void]$script:consoleDisplayLines.Add([string]$Object)
    }

    $script:consoleInputQueue=New-Object System.Collections.Queue
    $script:consoleInputQueue.Enqueue('/back')
    $script:consoleReadPrompts=New-Object System.Collections.ArrayList
    $script:consoleTurnCountBeforeUnknown=[int]$script:consoleTurnInputs.Count
    Invoke-Qwen36RpgCampaignConsole -CampaignId $unknownConsoleCampaign.Metadata.CampaignId -StatePath 'synthetic-runtime.json' -Runtime ([pscustomobject]@{ContextTokens=16384;ApiBaseUri='http://127.0.0.1:8081';ApiModelId='Qwen3.6-35B-A3B-UD-Q2_K_XL'}) -BasePath $root
    Assert-True (@($script:consoleReadPrompts|Where-Object{$_ -like 'Dalen action*'}).Count -eq 0) 'OutcomeUnknown console does not solicit ordinary Dalen action text.'
    Assert-True (@($script:consoleDisplayLines|Where-Object{$_ -eq ' 4. Recheck campaign recovery state'}).Count -gt 0) 'OutcomeUnknown console without a verified matching global identity exposes only recovery recheck, not acknowledgement.'
    Assert-True (@($script:consoleDisplayLines|Where-Object{$_ -eq ' 1. Resume Dalen action / dialogue'}).Count -eq 0) 'OutcomeUnknown controls do not offer Resume.'
    Assert-True ($script:consoleTurnInputs.Count -eq $script:consoleTurnCountBeforeUnknown) 'OutcomeUnknown routing dispatches no player action.'

    $script:fakeBlockingLease=$null
    $script:fakeRpgConversation=[pscustomobject]@{Metadata=[pscustomobject]@{Status='OutcomeUnknown';LastRequestId=([Guid]::NewGuid().ToString('N'));ConversationId=[string]$mismatchCampaign.Metadata.ConversationId};Events=@()}
    $script:consoleInputQueue=New-Object System.Collections.Queue
    $script:consoleInputQueue.Enqueue('4')
    $script:consoleInputQueue.Enqueue('0')
    $script:consoleReadPrompts=New-Object System.Collections.ArrayList
    $script:consoleDisplayLines.Clear()
    $script:resolveCallCount=0
    $mismatchReturn=Invoke-Qwen36RpgCampaignControls -CampaignId $mismatchCampaign.Metadata.CampaignId -BasePath $root
    $mismatchAfter=Get-Qwen36RpgCampaign -CampaignId $mismatchCampaign.Metadata.CampaignId -BasePath $root
    Assert-True ($mismatchReturn -ceq 'Back') 'Mismatched RequestId control stays paused until the user exits.'
    Assert-True ($script:resolveCallCount -eq 0) 'Mismatched RequestId does not call the shared resolver.'
    Assert-True (@($script:consoleReadPrompts|Where-Object{$_ -like 'Type exactly:*'}).Count -eq 0) 'Mismatched RequestId is rejected before acknowledgement is solicited.'
    Assert-True ($mismatchAfter.Projection.Status -ceq 'OutcomeUnknown') 'Mismatched RequestId leaves the campaign OutcomeUnknown.'
    Assert-True (@($mismatchAfter.Events|Where-Object{$_.EventType -eq 'CampaignStatusChanged' -and [string]$_.Data.Status -ceq 'Active'}).Count -eq 0) 'Mismatched RequestId does not append CampaignStatusChanged=Active.'

    $script:fakeBlockingLease=[pscustomobject]@{
        Status='OutcomeUnknown';RecoveryPhase='UnknownReconciledAwaitingNoRetry';RecoveryVerified=$true;IdentityAvailable=$true
        RequestId=[string]$matchingFixture.RequestId;ConversationId=[string]$matchingFixture.ConversationId
    }
    $script:activeRpgCampaignIdForResolver=[string]$matchingCampaign.Metadata.CampaignId
    $script:fakeRpgConversation=[pscustomobject]@{Metadata=[pscustomobject]@{Status='OutcomeUnknown';LastRequestId=[string]$matchingFixture.RequestId;ConversationId=[string]$matchingFixture.ConversationId};Events=@()}
    $script:fakeLeaseIdentityEvidence=New-TestQwen36RpgLeaseIdentityEvidence -Fixture $matchingFixture
    $wrongCampaignIdentity=Get-Qwen36RpgCampaign -CampaignId $matchingCampaign.Metadata.CampaignId -BasePath $root
    $wrongUnknown=$wrongCampaignIdentity.Events|Where-Object{$_.EventType -eq 'CampaignTurnOutcomeUnknown' -and [string]$_.Data.RequestId -ceq [string]$matchingFixture.RequestId}|Select-Object -First 1
    $wrongUnknown.Data.LeaseIdentity.LeaseId=[Guid]::NewGuid().ToString('N')
    Assert-True (@($wrongCampaignIdentity.Events|Where-Object{$_.EventType -eq 'CampaignTurnOutcomeUnknown'}).Count -eq 2) 'Campaign may retain prior finalized unknown outcomes while selecting the current RequestId.'
    Assert-Throws { Assert-Qwen36RpgUnknownOutcomeRequestIdentity -Campaign $wrongCampaignIdentity -Conversation $script:fakeRpgConversation -BasePath $root } 'Campaign cannot prompt for acknowledgement when its stored lease tuple differs from the exact archive/journal identity.'
    $script:consoleInputQueue=New-Object System.Collections.Queue
    $script:consoleInputQueue.Enqueue('4')
    $script:consoleInputQueue.Enqueue('I ACKNOWLEDGE THE PRIOR REQUEST OUTCOME IS UNKNOWN AND WILL NOT RETRY IT')
    $script:consoleReadPrompts=New-Object System.Collections.ArrayList
    $script:resolveCallCount=0
    $matchingReturn=Invoke-Qwen36RpgCampaignControls -CampaignId $matchingCampaign.Metadata.CampaignId -BasePath $root
    $matchingAfter=Get-Qwen36RpgCampaign -CampaignId $matchingCampaign.Metadata.CampaignId -BasePath $root
    $matchingAck=@($script:fakeRpgConversation.Events|Where-Object{$_.EventType -eq 'RequestOutcomeUnknownAcknowledged' -and [string]$_.Data.RequestId -ceq [string]$matchingFixture.RequestId})
    Assert-True ($matchingReturn -ceq 'Resume' -and $matchingAfter.Projection.Status -ceq 'Active') 'Matching RequestId acknowledgement activates campaign after conversation acknowledgement.'
    Assert-True ($script:resolveCallCount -eq 1 -and $matchingAck.Count -eq 1) 'Matching RequestId produces one durable no-retry acknowledgement.'
    Assert-True ([string](@($matchingAfter.Events|Where-Object{$_.EventType -eq 'CampaignStatusChanged' -and [string]$_.Data.Status -ceq 'Active'})[-1].Data.RequestId) -ceq [string]$matchingFixture.RequestId) 'Campaign Active event uses the same acknowledged RequestId.'

    # Simulate a crash after conversation acknowledgement is durable but before campaign activation.
    $script:fakeBlockingLease=[pscustomobject]@{
        Status='OutcomeUnknown';RecoveryPhase='UnknownReconciledAwaitingNoRetry';RecoveryVerified=$true;IdentityAvailable=$true
        RequestId=[string]$recoveryFixture.RequestId;ConversationId=[string]$recoveryFixture.ConversationId
    }
    $script:activeRpgCampaignIdForResolver=[string]$recoveryCampaign.Metadata.CampaignId
    $script:fakeRpgConversation=[pscustomobject]@{
        Metadata=[pscustomobject]@{Status='Active';LastRequestId=[string]$recoveryFixture.RequestId;ConversationId=[string]$recoveryFixture.ConversationId}
        Events=@([pscustomobject]@{EventType='RequestOutcomeUnknownAcknowledged';Sequence=3;Data=[pscustomobject]@{RequestId=[string]$recoveryFixture.RequestId;NoRetry=$true}})
    }
    $script:fakeLeaseIdentityEvidence=New-TestQwen36RpgLeaseIdentityEvidence -Fixture $recoveryFixture
    $script:consoleInputQueue=New-Object System.Collections.Queue
    $script:consoleInputQueue.Enqueue('4')
    $script:consoleInputQueue.Enqueue('I ACKNOWLEDGE THE PRIOR REQUEST OUTCOME IS UNKNOWN AND WILL NOT RETRY IT')
    $script:consoleReadPrompts=New-Object System.Collections.ArrayList
    $script:resolveCallCount=0
    $recoveryReturn=Invoke-Qwen36RpgCampaignControls -CampaignId $recoveryCampaign.Metadata.CampaignId -BasePath $root
    $recoveryAfter=Get-Qwen36RpgCampaign -CampaignId $recoveryCampaign.Metadata.CampaignId -BasePath $root
    $recoveryAck=@($script:fakeRpgConversation.Events|Where-Object{$_.EventType -eq 'RequestOutcomeUnknownAcknowledged' -and [string]$_.Data.RequestId -ceq [string]$recoveryFixture.RequestId})
    Assert-True ($recoveryReturn -ceq 'Resume' -and $recoveryAfter.Projection.Status -ceq 'Active') 'Crash recovery activates campaign after matching durable acknowledgement.'
    Assert-True ($script:resolveCallCount -eq 1 -and $recoveryAck.Count -eq 1) 'Crash recovery is idempotent and does not append a duplicate acknowledgement.'

    Remove-Item Function:\Read-Host -ErrorAction SilentlyContinue
    Remove-Item Function:\Write-Host -ErrorAction SilentlyContinue
    Remove-Item Function:\Get-Qwen36Conversation -ErrorAction SilentlyContinue
    Remove-Item Function:\Get-Qwen36UnresolvedLeaseDisplay -ErrorAction SilentlyContinue
    Remove-Item Function:\Get-Qwen36UnknownOutcomeIdentityEvidence -ErrorAction SilentlyContinue
    Remove-Item Function:\Resolve-Qwen36ConversationUnknownOutcome -ErrorAction SilentlyContinue

    $crossModeTestPath=Join-Path $PSScriptRoot 'Test-LocalAIRpgCrossMode.ps1'
    & "$PSHOME\powershell.exe" -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $crossModeTestPath
    if($LASTEXITCODE -ne 0){throw 'Shared RPG cross-mode synthetic tests failed.'}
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