[CmdletBinding()]
param([string]$WorkspaceRoot = '')
$ErrorActionPreference='Stop'
if ([string]::IsNullOrWhiteSpace($WorkspaceRoot)) {
    $WorkspaceRoot=Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $PSScriptRoot))
}
$WorkspaceRoot=[System.IO.Path]::GetFullPath($WorkspaceRoot)
$manifestPath=Join-Path $WorkspaceRoot 'Config\Benchmarks\Pipelines\Matched_MultiModel_Support_Pilot_v0160.json'
$pipelineRoot=Join-Path $WorkspaceRoot 'Config\Pipelines'
$checks=New-Object System.Collections.ArrayList
function Add-Check([string]$Name,[bool]$Passed,[string]$Detail) {
    [void]$script:checks.Add([pscustomobject]@{Name=$Name;Passed=$Passed;Detail=$Detail})
    if(-not $Passed){Write-Host "[FAIL] $Name - $Detail" -ForegroundColor Red}
    else{Write-Host "[PASS] $Name" -ForegroundColor Green}
}
$pipelineEnginePath=Join-Path $WorkspaceRoot 'Launcher\Engine\PipelineEngine.ps1'
if(-not(Test-Path -LiteralPath $pipelineEnginePath -PathType Leaf)){throw "Pipeline engine missing for direct handoff regression: $pipelineEnginePath"}
. $pipelineEnginePath
$traceFixture=('EXACT API TRACE: '+[char]0x03B1+[char]0x03B2+[Environment]::NewLine+'source-line-2')
$normalFixture='ORDINARY ASSISTANT FINAL: this text must not be handed downstream.'
$fixtureResponse=[pscustomobject]@{choices=@([pscustomobject]@{message=[pscustomobject]@{content=$normalFixture;reasoning_content=$traceFixture};finish_reason='stop'})}
$traceHandoff=Get-LocalAIReasoningTraceHandoff -Response $fixtureResponse
$expectedTraceBytes=[System.Text.Encoding]::UTF8.GetBytes($traceFixture)
$expectedSha=[System.Security.Cryptography.SHA256]::Create()
try{$expectedTraceHash=([System.BitConverter]::ToString($expectedSha.ComputeHash($expectedTraceBytes))).Replace('-','').ToLowerInvariant()}finally{$expectedSha.Dispose()}
Add-Check 'DeepSeek handoff uses exact API reasoning_content bytes, not assistant content' ([string]$traceHandoff.Text -ceq $traceFixture -and [string]$traceHandoff.Text -cne $normalFixture -and [string]$traceHandoff.Source -ceq 'API message reasoning_content field') 'Reasoning handoff must be the exact distinct API message field.'
Add-Check 'DeepSeek reasoning byte count and SHA-256 match the UTF-8 field bytes' ([int]$traceHandoff.ByteCount -eq $expectedTraceBytes.Length -and [string]$traceHandoff.SHA256 -eq $expectedTraceHash -and [Convert]::ToBase64String([byte[]]$traceHandoff.Bytes) -eq [Convert]::ToBase64String([byte[]]$expectedTraceBytes)) 'Recorded digest/byte count must identify the exact reasoning_content value.'
$missingTraceRejected=$false
try{$missingTrace=[pscustomobject]@{choices=@([pscustomobject]@{message=[pscustomobject]@{content='<think>not-authoritative</think> ordinary answer'}})};$null=Get-LocalAIReasoningTraceHandoff -Response $missingTrace}catch{$missingTraceRejected=$true}
Add-Check 'DeepSeek missing reasoning_content fails closed without content/thinking fallback' $missingTraceRejected 'Missing API reasoning_content must not fall back to message.content, reasoning or thinking.'
$attributionFixture=[pscustomobject]@{
    Status='Failed';LastAttemptedStage='final_writer';FinalOutputStageId='final_writer'
    StageAttribution=@();FinalDeterministicStatus='NotEvaluated';FinalSemanticStatus='';EndToEndStatus='';EndToEndFailureStageId='';EndToEndAttribution=$null
    Stages=@(
        [pscustomobject]@{Id='reasoning_helper';StageRole='Trace helper';Model='DeepSeek';Status='Completed';TechnicalStatus='PASS';ContractStatus='PASS';SemanticStatus='PENDING_HUMAN_REVIEW';ReasoningSource='API message reasoning_content field';ReasoningSourceSHA256=$traceHandoff.SHA256;ReasoningByteCount=$traceHandoff.ByteCount;EffectiveHandoffSource='API message reasoning_content field';EffectiveHandoffSHA256=$traceHandoff.SHA256;EffectiveHandoffByteCount=$traceHandoff.ByteCount},
        [pscustomobject]@{Id='final_writer';StageRole='Final writer';Model='Gemma';Status='Failed';TechnicalStatus='FAIL';ContractStatus='NotEvaluated';SemanticStatus='PENDING_HUMAN_REVIEW';EffectiveHandoffSource='';EffectiveHandoffSHA256='';EffectiveHandoffByteCount=0}
    )
}
$endToEnd=Update-LocalAIPipelineAttribution -RunRecord $attributionFixture
Add-Check 'End-to-end attribution preserves earlier stage PASS when a later writer fails' ([string]$attributionFixture.StageAttribution[0].TechnicalStatus -eq 'PASS' -and [string]$attributionFixture.StageAttribution[1].TechnicalStatus -eq 'FAIL' -and [string]$attributionFixture.EndToEndStatus -eq 'FAILED' -and [string]$attributionFixture.EndToEndFailureStageId -eq 'final_writer') 'Later-stage failure must not retroactively alter prior-stage technical/contract evidence.'

if(-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)){throw "Matched pipeline manifest missing: $manifestPath"}
$manifest=Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
Add-Check 'Manifest identity and three scenarios' ([int]$manifest.SchemaVersion -eq 1 -and [string]$manifest.CampaignId -eq 'Matched_MultiModel_Support_Pilot_v0160' -and @($manifest.Scenarios).Count -eq 3) ([string]$manifest.CampaignId)
Add-Check 'Exactly three matched sampler sets' (@($manifest.PresetSetIds).Count -eq 3 -and (@($manifest.PresetSetIds|Select-Object -Unique)).Count -eq 3) (@($manifest.PresetSetIds -join ','))
Add-Check 'Serial execution policy' ([int]$manifest.ExecutionPolicy.ConcurrentGenerations -eq 1) ([string]$manifest.ExecutionPolicy.ConcurrentGenerations)
$expectedJobs=@($manifest.Scenarios).Count*2*@($manifest.PresetSetIds).Count
$expectedStages=0
$allGood=$true
foreach($scenario in @($manifest.Scenarios)){
    $controlPath=Join-Path $pipelineRoot ([string]$scenario.ControlPipelineId+'.json')
    $candidatePath=Join-Path $pipelineRoot ([string]$scenario.CandidatePipelineId+'.json')
    if(-not (Test-Path -LiteralPath $controlPath -PathType Leaf) -or -not (Test-Path -LiteralPath $candidatePath -PathType Leaf)){
        Add-Check ("Definitions exist: "+$scenario.Id) $false 'Control or candidate definition missing.'
        $allGood=$false
        continue
    }
    $control=Get-Content -LiteralPath $controlPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $candidate=Get-Content -LiteralPath $candidatePath -Raw -Encoding UTF8 | ConvertFrom-Json
    $expectedStages += @($control.Stages).Count + @($candidate.Stages).Count
    $sourceSame=([string]$scenario.InputSource.Mode -ne '') -and ([string]$scenario.InputSource.Path -ne '')
    $benchmarkOnly=[bool]$control.BenchmarkOnly -and [bool]$candidate.BenchmarkOnly
    Add-Check ("Paired definitions marked BenchmarkOnly: "+$scenario.Id) $benchmarkOnly ("control="+$control.Id+"; candidate="+$candidate.Id)
    Add-Check ("Common input source declared: "+$scenario.Id) $sourceSame ([string]$scenario.InputSource.Path)
    $lastControl=@($control.Stages|Where-Object{[string]$_.Id -eq [string]$control.FinalOutputStageId})|Select-Object -First 1
    $lastCandidate=@($candidate.Stages|Where-Object{[string]$_.Id -eq [string]$candidate.FinalOutputStageId})|Select-Object -First 1
    $contractControl='';$contractCandidate=''
    if($null -ne $lastControl -and $lastControl.PSObject.Properties.Name -contains 'OutputContract'){$contractControl=[string]$lastControl.OutputContract}
    if($null -ne $lastCandidate -and $lastCandidate.PSObject.Properties.Name -contains 'OutputContract'){$contractCandidate=[string]$lastCandidate.OutputContract}
    if($scenario.Id -eq 'KESTREL-RPG'){
        $sameCalculation=([string]$control.CalculationPlanPath -eq [string]$candidate.CalculationPlanPath)
        $controlRef=[string]$control.ReferenceFiles.kestrel_audit_facts
        $candidateRef=[string]$candidate.ReferenceFiles.kestrel_audit_facts
        $sameCalculation=$sameCalculation -and ($controlRef -eq $candidateRef)
        $sameCalculation=$sameCalculation -and ([string]$control.DefaultInputFile -eq [string]$candidate.DefaultInputFile)
        Add-Check 'Kestrel shared input, calculation plan and authoritative facts' $sameCalculation ("input="+$control.DefaultInputFile+"; calculation="+$control.CalculationPlanPath+"; reference="+$controlRef)
        $sceneContract=([string]$lastControl.Name -match 'final|integration') -and ([string]$lastCandidate.Name -match 'final|integration')
        $controlValidation=ConvertTo-Json -InputObject $lastControl.OutputValidation -Depth 12 -Compress
        $candidateValidation=ConvertTo-Json -InputObject $lastCandidate.OutputValidation -Depth 12 -Compress
        $sameFinalValidation=($controlValidation -eq $candidateValidation)
        Add-Check 'Kestrel matched final output gates' ($sceneContract -and $sameFinalValidation) ("control="+$lastControl.Id+"; candidate="+$lastCandidate.Id+"; validationMatch="+$sameFinalValidation)
    } else {
        Add-Check ("Final output contract parity: "+$scenario.Id) ($contractControl -eq $contractCandidate) 'Control and candidate final OutputContract text must match exactly.'
        if($scenario.Id -eq 'CAUSAL-EVIDENCE'){
            $trace=@($candidate.Stages|Where-Object{$_.PSObject.Properties.Name -contains 'ReasoningSourceRequired'})
            $strict=($trace.Count -eq 1 -and [string]$trace[0].ReasoningSourceRequired -eq 'API message reasoning_content field' -and [bool]$trace[0].ReasoningHandoffOnly -and [bool]$trace[0].ReasoningRequired)
            Add-Check 'DeepSeek route requires API reasoning_content only' $strict 'No ordinary assistant content or extracted think block may qualify as a trace handoff.'
        }
    }
    $profileIds=New-Object System.Collections.ArrayList
    foreach($stage in @($control.Stages)+@($candidate.Stages)){
        if($stage.PSObject.Properties.Name -contains 'ModelProfileId' -and -not [string]::IsNullOrWhiteSpace([string]$stage.ModelProfileId)){
            if(-not $profileIds.Contains([string]$stage.ModelProfileId)){[void]$profileIds.Add([string]$stage.ModelProfileId)}
        } elseif($stage.PSObject.Properties.Name -contains 'ModelFile' -and [string]$stage.ModelFile -match 'Stheno'){
            if(-not $profileIds.Contains('L3-8B-Stheno-v3.2')){[void]$profileIds.Add('L3-8B-Stheno-v3.2')}
        }
    }
    foreach($presetSetId in @('P1-Conservative','P2-Exploratory')){
        $controlSet=@($control.BenchmarkPresetSets|Where-Object{[string]$_.Id -eq $presetSetId})|Select-Object -First 1
        $candidateSet=@($candidate.BenchmarkPresetSets|Where-Object{[string]$_.Id -eq $presetSetId})|Select-Object -First 1
        $covered=$null -ne $controlSet -and $null -ne $candidateSet
        if($covered){
            foreach($profileId in @($profileIds)){
                if($null -eq $controlSet.ByProfileId.PSObject.Properties[[string]$profileId] -or $null -eq $candidateSet.ByProfileId.PSObject.Properties[[string]$profileId]){$covered=$false}
            }
        }
        Add-Check ("Matched "+$presetSetId+" covers all paired role profiles: "+$scenario.Id) $covered (@($profileIds)-join ',')
    }
}
Add-Check 'Campaign contains 18 matched pipeline cells' ($expectedJobs -eq 18) ([string]$expectedJobs)
$expectedStagesAcrossSets=$expectedStages*@($manifest.PresetSetIds).Count
Add-Check 'Campaign contains 51 serial model-stage generations' ($expectedStagesAcrossSets -eq 51) ([string]$expectedStagesAcrossSets)
$passed=@($checks|Where-Object{$_.Passed}).Count
$failed=$checks.Count-$passed
Write-Host ("Matched pipeline pilot diagnostics: PASS={0}; FAIL={1}" -f $passed,$failed)
if($failed -gt 0){exit 1}
exit 0
