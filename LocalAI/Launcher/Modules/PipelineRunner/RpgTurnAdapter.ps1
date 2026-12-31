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
        ExecutionProvenance=[pscustomobject]@{Mode='Legacy';ModelId='';RuntimeId='KoboldCpp';Role='TwoRoleLegacy';Roles=$roles;PipelineRunId=$pipelineRunId;PipelineRunJsonPath=$pipelineRunJsonPath}
        PipelineRunId=$pipelineRunId
        PipelineRunJsonPath=$pipelineRunJsonPath
    }
}
