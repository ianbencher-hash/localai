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
