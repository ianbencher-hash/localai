Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'

function Get-LocalAIRpgLegacyPipelineDefinition {
    param([Parameter(Mandatory=$true)][string]$PipelineDefinitionPath)
    if(-not(Test-Path -LiteralPath $PipelineDefinitionPath -PathType Leaf)){throw ('Legacy RPG pipeline definition is missing: '+$PipelineDefinitionPath)}
    $definition=Get-Content -LiteralPath $PipelineDefinitionPath -Raw -Encoding UTF8|ConvertFrom-Json -ErrorAction Stop
    if([int]$definition.SchemaVersion -ne 1 -or [string]$definition.Id -cne 'Rpg_TwoRoleLegacy_v1'){throw 'Legacy RPG pipeline identity/schema mismatch.'}
    if(@($definition.Stages).Count -ne 2){throw 'The legacy RPG adapter is restricted to exactly two serial roles.'}
    if([string]$definition.Stages[0].Id -cne 'continuity_state_proposal' -or [string]$definition.Stages[1].Id -cne 'narration_final_result'){throw 'Legacy RPG stages must be ordered continuity/state proposal then narration/final result.'}
    if([string]$definition.ModelBinding -cne 'ActiveKoboldCppModel'){throw 'Legacy RPG pipeline must use the active KoboldCpp model; dynamic role selection is deferred.'}
    return $definition
}
function ConvertTo-LocalAIRpgAdapterOutputText {
    param([Parameter(Mandatory=$true)]$Value)
    if($Value -is [string]){return $Value}
    if($null -eq $Value){return ''}
    return ConvertTo-Json -InputObject $Value -Depth 32 -Compress
}
function Invoke-LocalAIRpgLegacyTurnAdapter {
    param(
        [Parameter(Mandatory=$true)]$TurnRequest,
        [Parameter(Mandatory=$true)][string]$PipelineDefinitionPath,
        [scriptblock]$StageInvoker=$null
    )
    $definition=Get-LocalAIRpgLegacyPipelineDefinition -PipelineDefinitionPath $PipelineDefinitionPath
    $turnRequestJson=ConvertTo-Json -InputObject $TurnRequest -Depth 40 -Compress
    $finalOutput=''
    $pipelineRunId=''
    $pipelineRunJsonPath=''
    $run=$null
    if($null -ne $StageInvoker){
        $previousOutput=''
        foreach($stage in @($definition.Stages)){
            $stageResult=& $StageInvoker -Stage $stage -TurnRequest $TurnRequest -PreviousOutput $previousOutput
            $previousOutput=ConvertTo-LocalAIRpgAdapterOutputText -Value $stageResult
            if([string]::IsNullOrWhiteSpace($previousOutput)){throw ('Legacy RPG stage returned empty output: '+[string]$stage.Id)}
        }
        $finalOutput=$previousOutput
    }else{
        if($null -eq (Get-Command -Name 'Invoke-PipelineDefinition' -ErrorAction SilentlyContinue)){throw 'Legacy RPG adapter requires PipelineRunner Invoke-PipelineDefinition or an injected StageInvoker.'}
        $script:LastPipelineRunId=''
        $script:LastPipelineRunJsonPath=''
        Invoke-PipelineDefinition -PipelineId ([string]$definition.Id) -InputTextOverride $turnRequestJson -NonInteractiveBenchmarkRun
        $pipelineRunJsonPath=[string]$script:LastPipelineRunJsonPath
        $pipelineRunId=[string]$script:LastPipelineRunId
        if([string]::IsNullOrWhiteSpace($pipelineRunJsonPath) -or -not(Test-Path -LiteralPath $pipelineRunJsonPath -PathType Leaf)){throw 'Legacy RPG pipeline completed without a durable run archive.'}
        $run=Get-Content -LiteralPath $pipelineRunJsonPath -Raw -Encoding UTF8|ConvertFrom-Json -ErrorAction Stop
        $finalOutput=[string](Get-LocalAIRpgField -Object $run -Name 'FinalOutput' -Default '')
        if([string]::IsNullOrWhiteSpace($finalOutput)){throw 'Legacy RPG pipeline run archive contains no final output.'}
    }
    $turnResult=ConvertFrom-LocalAIRpgTurnResponse -TurnRequest $TurnRequest -ResponseText $finalOutput
    $roles=@($definition.Stages|ForEach-Object{[string]$_.StageRole})
    return [pscustomobject]@{
        TurnResult=$turnResult
        AssistantJson=$finalOutput
        ExecutionProvenance=[pscustomobject]@{Mode='Legacy';ModelId='';RuntimeId='KoboldCpp';Role='TwoRoleLegacy';Roles=$roles;PipelineRunId=$pipelineRunId;PipelineRunJsonPath=$pipelineRunJsonPath}
        PipelineRunId=$pipelineRunId
        PipelineRunJsonPath=$pipelineRunJsonPath
    }
}
function Invoke-LocalAIRpgLegacyCampaignTurn {
    param(
        [Parameter(Mandatory=$true)]$TurnRequest,
        [Parameter(Mandatory=$true)][string]$PipelineDefinitionPath,
        [string]$BasePath='',
        [scriptblock]$StageInvoker=$null,
        [scriptblock]$FaultInjector=$null
    )
    $campaignId=[string](Get-LocalAIRpgField -Object $TurnRequest -Name 'CampaignId' -Default '')
    $turnId=[string](Get-LocalAIRpgField -Object $TurnRequest -Name 'TurnId' -Default '')
    if([string]::IsNullOrWhiteSpace($campaignId) -or [string]::IsNullOrWhiteSpace($turnId)){throw 'Legacy campaign turn requires an exact CampaignId and TurnId.'}
    $paths=Get-LocalAIRpgCampaignPaths -CampaignId $campaignId -BasePath $BasePath
    $executionEvents=@()
    if(Test-Path -LiteralPath $paths.ExecutionPath -PathType Leaf){$executionEvents=@(Read-LocalAIRpgEventLog -Path $paths.ExecutionPath)}
    $intentEvents=@($executionEvents|Where-Object{$_.EventType -eq 'TurnCompletionIntentRecorded'})
    $finalizedIds=@($executionEvents|Where-Object{$_.EventType -eq 'TurnCompletionFinalized'}|ForEach-Object{[string]$_.Data.TurnId})
    $otherPending=@($intentEvents|Where-Object{[string]$_.Data.TurnId -cne $turnId -and $finalizedIds -notcontains [string]$_.Data.TurnId})
    if($otherPending.Count -gt 0){throw ('An earlier turn has an incomplete durable completion plan and must be recovered first: '+[string]$otherPending[0].Data.TurnId+'. No model generation was started.')}
    $matchingIntents=@($intentEvents|Where-Object{[string]$_.Data.TurnId -ceq $turnId})
    if($matchingIntents.Count -gt 1){throw ('More than one durable completion intent exists for TurnId '+$turnId)}
    if($matchingIntents.Count -eq 1){
        $recovered=Complete-LocalAIRpgTurnResult -CampaignId $campaignId -TurnId $turnId -BasePath $BasePath
        $campaign=Get-LocalAIRpgCampaign -CampaignId $campaignId -BasePath $BasePath
        $wasFinalized=($finalizedIds -contains $turnId)
        return [pscustomobject]@{
            TurnResult=$null
            AssistantJson=''
            ExecutionProvenance=$campaign.ExecutionProvenance.LastTurn
            Completed=$recovered
            PipelineRunId=[string](Get-LocalAIRpgField -Object $campaign.ExecutionProvenance.LastTurn -Name 'PipelineRunId' -Default '')
            PipelineRunJsonPath=[string](Get-LocalAIRpgField -Object $campaign.ExecutionProvenance.LastTurn -Name 'PipelineRunJsonPath' -Default '')
            RecoveryStatus=$(if($wasFinalized){'AlreadyCompleted'}else{'Recovered'})
        }
    }
    $campaign=Get-LocalAIRpgCampaign -CampaignId $campaignId -BasePath $BasePath
    $alreadyCompleted=@($campaign.Events|Where-Object{$_.EventType -eq 'CampaignTurnCompleted' -and [string]$_.Data.TurnId -ceq $turnId})
    if($alreadyCompleted.Count -gt 0){throw ('CampaignTurnCompleted exists without its durable recovery intent; refusing to replay legacy generation for '+$turnId)}
    $requestValidation=Test-LocalAIRpgTurnRequestAgainstCampaign -TurnRequest $TurnRequest -Campaign $campaign
    if(-not $requestValidation.Valid){throw ('Legacy TurnRequest failed shared validation: '+(@($requestValidation.Errors)-join '; '))}
    $adapted=Invoke-LocalAIRpgLegacyTurnAdapter -TurnRequest $TurnRequest -PipelineDefinitionPath $PipelineDefinitionPath -StageInvoker $StageInvoker
    $campaign=Get-LocalAIRpgCampaign -CampaignId $campaignId -BasePath $BasePath
    $resultValidation=Test-LocalAIRpgTurnResult -TurnRequest $TurnRequest -TurnResult $adapted.TurnResult -Campaign $campaign
    if(-not $resultValidation.Valid){throw ('Legacy TurnResult failed shared validation: '+(@($resultValidation.Errors)-join '; '))}
    $playerEvents=@($campaign.Events|Where-Object{$_.EventType -eq 'PlayerTurnPrepared' -and [string]$_.Data.TurnId -ceq $turnId})
    if($playerEvents.Count -ne 1){throw 'Legacy TurnRequest must resolve to exactly one canonical PlayerTurnPrepared event.'}
    $requestId=[string](Get-LocalAIRpgField -Object $playerEvents[0].Data -Name 'RequestId' -Default '')
    if([string]::IsNullOrWhiteSpace($requestId)){$requestId=[string]$adapted.PipelineRunId}
    if([string]::IsNullOrWhiteSpace($requestId)){$requestId='legacy-turn-'+$turnId}
    $completionArgs=[ordered]@{
        CampaignId=$campaignId
        TurnRequest=$TurnRequest
        TurnResult=$adapted.TurnResult
        AssistantJson=[string]$adapted.AssistantJson
        RequestId=$requestId
        ExecutionProvenance=$adapted.ExecutionProvenance
        BasePath=$BasePath
    }
    if($null -ne $FaultInjector){$completionArgs.FaultInjector=$FaultInjector}
    $completed=Complete-LocalAIRpgTurnResult @completionArgs
    return [pscustomobject]@{
        TurnResult=$adapted.TurnResult
        AssistantJson=[string]$adapted.AssistantJson
        ExecutionProvenance=$adapted.ExecutionProvenance
        Completed=$completed
        PipelineRunId=[string]$adapted.PipelineRunId
        PipelineRunJsonPath=[string]$adapted.PipelineRunJsonPath
        RecoveryStatus='Completed'
    }
}
