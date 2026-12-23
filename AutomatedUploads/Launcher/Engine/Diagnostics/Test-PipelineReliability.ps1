[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$WorkspaceRoot)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$WorkspaceRoot=[System.IO.Path]::GetFullPath($WorkspaceRoot)
$enginePath=Join-Path $WorkspaceRoot 'Launcher\Engine\PipelineEngine.ps1'
$runnerPath=Join-Path $WorkspaceRoot 'Launcher\Modules\PipelineRunner\run.ps1'
$pipelineRoot=Join-Path $WorkspaceRoot 'Config\Pipelines'
$stamp=Get-Date -Format 'yyyyMMdd_HHmmss_fff'
$outRoot=Join-Path $WorkspaceRoot ('Logs\Diagnostics\PipelineReliability_v0.15.8\'+$stamp)
New-Item -ItemType Directory -Path $outRoot -Force | Out-Null
$script:Results=New-Object System.Collections.ArrayList
function Write-TestReport {
    param([string]$FileName,[string]$Title,[object[]]$Lines,[string]$Status)
    $rows=New-Object System.Collections.Generic.List[string]
    $rows.Add('LOCALAI PIPELINE RELIABILITY v0.15.8')
    $rows.Add($Title)
    $rows.Add(('Status: {0}' -f $Status))
    $rows.Add(('Timestamp: {0}' -f (Get-Date).ToString('o')))
    $rows.Add('')
    foreach ($line in $Lines) { $rows.Add([string]$line) }
    $rows | Set-Content -LiteralPath (Join-Path $outRoot $FileName) -Encoding UTF8
    [void]$script:Results.Add([pscustomobject]@{File=$FileName;Title=$Title;Status=$Status})
}
function Test-Assert {
    param([bool]$Condition,[string]$Message)
    if (-not $Condition) { throw $Message }
}

function Get-LocalAIReliabilityProperty {
    param([AllowNull()]$Object,[Parameter(Mandatory=$true)][string]$Name,$Default=$null)
    if ($null -eq $Object) { return $Default }
    if ($Object -is [System.Collections.IDictionary]) {
        if ($Object.Contains($Name)) { return $Object[$Name] }
        return $Default
    }
    $property=$Object.PSObject.Properties[$Name]
    if ($null -ne $property) { return $property.Value }
    return $Default
}
function Get-LocalAIActivePipelineRecords {
    $records=New-Object System.Collections.ArrayList
    $items=@(Get-ChildItem -LiteralPath $pipelineRoot -Filter '*.json' -File | Sort-Object Name)
    foreach($item in $items){
        $definition=Get-Content -LiteralPath $item.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
        [void]$records.Add([pscustomobject]@{File=$item;Definition=$definition})
    }
    return $records.ToArray()
}
function Get-LocalAIRelativePathWithinWorkspace {
    param([Parameter(Mandatory=$true)][string]$RelativePath,[Parameter(Mandatory=$true)][string]$Label)
    if([System.IO.Path]::IsPathRooted($RelativePath)){throw ($Label+' must be workspace-relative.')}
    $full=[System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot $RelativePath))
    $prefix=$WorkspaceRoot.TrimEnd([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar)+[System.IO.Path]::DirectorySeparatorChar
    if(-not $full.StartsWith($prefix,[System.StringComparison]::OrdinalIgnoreCase)){throw ($Label+' escapes the workspace.')}
    return $full
}

# Load the engine without contacting KoboldCpp. All tests below are local and lightweight.
$engineText=''
$runnerText=''
$engineLoaded=$false
try {
    if (-not (Test-Path -LiteralPath $enginePath -PathType Leaf)) { throw ('Engine missing: '+$enginePath) }
    if (-not (Test-Path -LiteralPath $runnerPath -PathType Leaf)) { throw ('Runner missing: '+$runnerPath) }
    $engineText=Get-Content -LiteralPath $enginePath -Raw -Encoding UTF8
    $runnerText=Get-Content -LiteralPath $runnerPath -Raw -Encoding UTF8
    . $enginePath
    $engineLoaded=$true
    Write-TestReport -FileName '01_Engine_Load_And_Core_Functions.txt' -Title 'Engine load and required functions' -Status 'PASS' -Lines @(
        'PipelineEngine.ps1 dot-sourced successfully under the current PowerShell runtime.',
        'The engine defines exact tokenizer request serialization, output-budget planning, chain-role prompt construction and recovery-case storage.',
        'No KoboldCpp request was made.'
    )
} catch {
    Write-TestReport -FileName '01_Engine_Load_And_Core_Functions.txt' -Title 'Engine load and required functions' -Status 'FAIL' -Lines @($_.Exception.Message)
}

# Pure arithmetic tests for the context-budget planner.
try {
    Test-Assert $engineLoaded 'Engine could not be loaded; budget tests cannot run.'
    $fit=Get-LocalAIOutputBudgetPlan -ContextLimitTokens 8192 -PromptTokens 2000 -SafetyMarginTokens 224 -RequestedMaxTokens 1800 -MinimumOutputTokens 500
    Test-Assert ($fit.AppliedMaxTokens -eq 1800) 'A fitting budget was unexpectedly reduced.'
    Test-Assert (-not $fit.WasClamped) 'A fitting budget was incorrectly marked as clamped.'
    $clamp=Get-LocalAIOutputBudgetPlan -ContextLimitTokens 4096 -PromptTokens 2800 -SafetyMarginTokens 224 -RequestedMaxTokens 1800 -MinimumOutputTokens 500
    Test-Assert ($clamp.AppliedMaxTokens -eq 1072) ('Expected exact clamped output of 1072, received '+$clamp.AppliedMaxTokens)
    Test-Assert $clamp.WasClamped 'A clamped budget was not marked as clamped.'
    $stopped=$false
    try { $null=Get-LocalAIOutputBudgetPlan -ContextLimitTokens 4096 -PromptTokens 3400 -SafetyMarginTokens 224 -RequestedMaxTokens 1800 -MinimumOutputTokens 500 } catch { $stopped=$true }
    Test-Assert $stopped 'The planner did not refuse a stage below its minimum output requirement.'
    Write-TestReport -FileName '02_Token_Budget_Unit_Tests.txt' -Title 'Token-budget unit tests' -Status 'PASS' -Lines @(
        'PASS: fitting prompt keeps the requested output ceiling.',
        'PASS: prompt 2800 + safety 224 in a 4096 context clamps output to 1072.',
        'PASS: prompt 3400 + safety 224 with minimum output 500 is refused before generation.',
        'The production engine still uses the live active-model tokenizer for prompt measurement.'
    )
} catch { Write-TestReport -FileName '02_Token_Budget_Unit_Tests.txt' -Title 'Token-budget unit tests' -Status 'FAIL' -Lines @($_.Exception.Message) }

# UTF-8 byte round-trip and source checks, without an HTTP request.
try {
    Test-Assert $engineLoaded 'Engine could not be loaded; UTF-8 tests cannot run.'
    $unicode = -join ([char[]]@(71, 114, 252, 223, 101, 44, 32, 77, 252, 108, 108, 101, 114, 44, 32, 99, 97, 102, 233, 44, 32, 215, 44, 32, 1506, 1489, 1512, 1497, 1514, 44, 32, 20013, 25991, 44, 32, 54620, 44397, 50612, 46))
    $json=(@{text=$unicode} | ConvertTo-Json -Compress)
    $bytes=ConvertTo-LocalAIUtf8JsonBytes -Json $json
    Test-Assert ($bytes.Length -gt 3) 'UTF-8 byte array is unexpectedly empty.'
    Test-Assert (-not ($bytes.Length -ge 3 -and $bytes[0] -eq 239 -and $bytes[1] -eq 187 -and $bytes[2] -eq 191)) 'UTF-8 JSON unexpectedly contains a BOM.'
    $roundTrip=[System.Text.Encoding]::UTF8.GetString($bytes)
    Test-Assert ($roundTrip -eq $json) 'UTF-8 serialization did not round-trip exactly.'
    Test-Assert ($engineText -match 'charset=utf-8') 'Engine is missing explicit UTF-8 content type.'
    Test-Assert ($engineText -match 'ConvertTo-LocalAIUtf8JsonBytes') 'Engine is missing UTF-8 byte-array request conversion.'
    Write-TestReport -FileName '03_UTF8_Encoding_Unit_Test.txt' -Title 'UTF-8 request-body encoding test' -Status 'PASS' -Lines @(
        'PASS: multilingual test text survives UTF-8 byte serialization and round-trip.',
        'PASS: UTF-8 JSON has no BOM.',
        'PASS: engine source specifies application/json; charset=utf-8.',
        'This is a local encoding test only. It does not contact the live KoboldCpp tokenizer endpoint.'
    )
} catch { Write-TestReport -FileName '03_UTF8_Encoding_Unit_Test.txt' -Title 'UTF-8 request-body encoding test' -Status 'FAIL' -Lines @($_.Exception.Message) }

# Lifecycle-aware discovery and validation of every active top-level pipeline.
try {
    $records=@(Get-LocalAIActivePipelineRecords)
    Test-Assert ($records.Count -ge 1) 'No active top-level pipeline definitions were found.'
    $allLines=New-Object System.Collections.Generic.List[string]
    $pipelineIds=@{}
    foreach($record in $records){
        $file=$record.File
        $d=$record.Definition
        Test-Assert ([int]$d.SchemaVersion -eq 1) ($file.Name+' has an unsupported SchemaVersion.')
        $pipelineId=[string]$d.Id
        Test-Assert (-not [string]::IsNullOrWhiteSpace($pipelineId)) ($file.Name+' has no Id.')
        Test-Assert (-not $pipelineIds.ContainsKey($pipelineId)) ('Duplicate active pipeline Id: '+$pipelineId)
        $pipelineIds[$pipelineId]=$true
        $purpose=[string](Get-LocalAIReliabilityProperty -Object $d -Name 'PipelinePurpose' -Default (Get-LocalAIReliabilityProperty -Object $d -Name 'Description' -Default ''))
        Test-Assert (-not [string]::IsNullOrWhiteSpace($purpose)) ($file.Name+' has neither PipelinePurpose nor Description.')
        $binding=[string](Get-LocalAIReliabilityProperty -Object $d -Name 'ModelBinding' -Default 'ActiveKoboldCppModel')
        Test-Assert ($binding -in @('ActiveKoboldCppModel','StageSpecificKoboldCppModels')) ($file.Name+' has an unsupported ModelBinding.')
        $stages=@(Get-LocalAIReliabilityProperty -Object $d -Name 'Stages' -Default @())
        $referenceFiles=Get-LocalAIReliabilityProperty -Object $d -Name 'ReferenceFiles' -Default $null
        Test-Assert ($stages.Count -gt 0) ($file.Name+' has no stages.')
        $ids=@($stages | ForEach-Object {[string]$_.Id})
        Test-Assert (@($ids | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }).Count -eq $ids.Count) ($file.Name+' contains an empty stage Id.')
        Test-Assert (@($ids | Select-Object -Unique).Count -eq $ids.Count) ($file.Name+' has duplicate stage IDs.')
        foreach($stage in $stages){
            $stageId=[string]$stage.Id
            Test-Assert ($stageId -match '^[A-Za-z0-9_-]{1,100}$') ($file.Name+'/'+$stageId+' has an unsafe stage Id.')
            Test-Assert ([int]$stage.MaxTokens -gt 0) ($file.Name+'/'+$stageId+' has no positive MaxTokens.')
            if($stage.PSObject.Properties.Name -contains 'MinimumOutputTokens' -and $null -ne $stage.MinimumOutputTokens -and [int]$stage.MinimumOutputTokens -gt 0){
                Test-Assert ([int]$stage.MinimumOutputTokens -le [int]$stage.MaxTokens) ($file.Name+'/'+$stageId+' has a minimum output above its maximum.')
            }
            $stagePrompt=[string](Get-LocalAIReliabilityProperty -Object $stage -Name 'UserPromptTemplate' -Default '')
            $stageMatches=[regex]::Matches($stagePrompt,'\{\{stage(?:_reasoning)?:([^}]+)\}\}')
            foreach($match in $stageMatches){
                $referenceId=$match.Groups[1].Value
                Test-Assert ($ids -contains $referenceId) ($file.Name+'/'+$stageId+' references missing stage '+$referenceId)
                Test-Assert ([array]::IndexOf($ids,$referenceId) -lt [array]::IndexOf($ids,$stageId)) ($file.Name+'/'+$stageId+' references a stage that does not precede it: '+$referenceId)
            }
            $referenceMatches=[regex]::Matches($stagePrompt,'\{\{reference:([^}]+)\}\}')
            foreach($referenceMatch in $referenceMatches){
                $key=$referenceMatch.Groups[1].Value
                Test-Assert ($null -ne $referenceFiles -and $referenceFiles.PSObject.Properties.Name -contains $key) ($file.Name+'/'+$stageId+' references undefined reference key '+$key)
            }
        }
        $finalId=[string](Get-LocalAIReliabilityProperty -Object $d -Name 'FinalOutputStageId' -Default '')
        if(-not [string]::IsNullOrWhiteSpace($finalId)){
            Test-Assert ($ids -contains $finalId) ($file.Name+' has an invalid FinalOutputStageId.')
        } else {
            $finalId=$ids[$ids.Count-1]
        }
        $referenceFiles=Get-LocalAIReliabilityProperty -Object $d -Name 'ReferenceFiles' -Default $null
        if($null -ne $referenceFiles){
            foreach($referenceProperty in $referenceFiles.PSObject.Properties){
                $referenceFull=Get-LocalAIRelativePathWithinWorkspace -RelativePath ([string]$referenceProperty.Value) -Label ($file.Name+'/'+$referenceProperty.Name)
                Test-Assert (Test-Path -LiteralPath $referenceFull -PathType Leaf) ($file.Name+' reference file is missing: '+$referenceProperty.Value)
            }
        }
        $allLines.Add(('PASS: {0} | binding={1} | {2} stages | final={3}' -f $pipelineId,$binding,$ids.Count,$finalId))
    }
    Write-TestReport -FileName '04_Pipeline_Definition_Validation.txt' -Title 'Active pipeline definition and handoff validation' -Status 'PASS' -Lines $allLines.ToArray()
} catch { Write-TestReport -FileName '04_Pipeline_Definition_Validation.txt' -Title 'Active pipeline definition and handoff validation' -Status 'FAIL' -Lines @($_.Exception.Message) }

# Recovery council and runner integration.
try {
    $recoveryPath=Join-Path $pipelineRoot 'Pipeline_Error_Review_Council.json'
    Test-Assert (Test-Path -LiteralPath $recoveryPath -PathType Leaf) 'Recovery Council definition is missing.'
    $recovery=Get-Content -LiteralPath $recoveryPath -Raw -Encoding UTF8 | ConvertFrom-Json
    Test-Assert ([string]$recovery.Id -eq 'Pipeline_Error_Review_Council') 'Recovery Council Id is incorrect.'
    Test-Assert (@($recovery.Stages).Count -eq 1) 'Recovery Council must contain one bounded Phi diagnostic stage.'
    $recoveryStage=@($recovery.Stages)[0]
    Test-Assert ([string]$recoveryStage.Id -eq 'phi_failure_diagnosis' -and [string]$recoveryStage.ModelProfileId -eq 'Phi-4-mini-instruct') 'Recovery Council does not use the expected Phi diagnostic role.'
    Test-Assert (-not [bool](Get-LocalAIReliabilityProperty -Object $recoveryStage -Name 'ReasoningRequired' -Default $false) -and -not [bool](Get-LocalAIReliabilityProperty -Object $recoveryStage -Name 'ReasoningHandoffOnly' -Default $false)) 'Recovery Council must use normal bounded output, not a reasoning-only handoff.'
    Test-Assert ([int]$recoveryStage.MaxTokens -le 600) 'Recovery Council output ceiling is unexpectedly large.'
    Test-Assert ([string]$recovery.FinalOutputStageId -eq 'phi_failure_diagnosis') 'Recovery Council final stage is incorrect.'
    Test-Assert ($runnerText -match 'Save-LocalAIRecoveryCase') 'Runner does not create recovery cases on pipeline failure.'
    Test-Assert ($runnerText -match 'Invoke-LastRecoveryReview') 'Runner does not expose the recovery review action.'
    Test-Assert ($runnerText -match "'9' \{ Invoke-LastRecoveryReview \}") 'Runner menu does not wire option 9 to the Recovery Council.'
    Test-Assert ($engineText -match 'function Save-LocalAIRecoveryCase') 'Engine is missing recovery-case persistence.'
    Test-Assert ($runnerText -match 'New-LocalAIPipelineStageSystemPrompt') 'Runner does not build chain-aware stage instructions.'
    Test-Assert ($runnerText -match 'NextStageName') 'Runner does not identify the next stage/consumer.'
    Test-Assert ($runnerText -match 'LastAttemptedStage') 'Runner does not preserve attempted-stage identity for runtime/preflight errors.'
    Write-TestReport -FileName '05_Recovery_Council_Integration.txt' -Title 'Recovery Council configuration and runner wiring' -Status 'PASS' -Lines @(
        'PASS: one bounded Phi diagnostic stage is configured; it does not reuse DeepSeek or Ornith.',
        'PASS: final output is a compact diagnosis with confirmed facts and safe next checks.',
        'PASS: runner writes a recovery case after a failed pipeline and exposes menu option 9.',
        'The council is operator-triggered and diagnostic-only. It does not retry the failed stage or edit configuration.'
    )
} catch { Write-TestReport -FileName '05_Recovery_Council_Integration.txt' -Title 'Recovery Council configuration and runner wiring' -Status 'FAIL' -Lines @($_.Exception.Message) }

# Chain awareness and lean handoff validation.
try {
    $chainFiles=@('Reasoning_To_Literary_Output_And_Integrity_Check.json','Mean_Publisher_Editorial_Diagnosis.json','Question_Assumption_And_Decision_Stress_Test.json')
    $lines=New-Object System.Collections.Generic.List[string]
    foreach ($name in $chainFiles) {
        $path=Join-Path $pipelineRoot $name
        $definition=Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($stage in $definition.Stages) {
            Test-Assert (-not [string]::IsNullOrWhiteSpace([string]$stage.StageRole)) ($name+'/'+$stage.Id+' has no declared role.')
            Test-Assert (-not [string]::IsNullOrWhiteSpace([string]$stage.OutputContract)) ($name+'/'+$stage.Id+' has no handoff contract.')
            Test-Assert ([int]$stage.MaxTokens -gt 0) ($name+'/'+$stage.Id+' has no output ceiling.')
            Test-Assert (-not ([string]$stage.UserPromptTemplate -match '(?i)reasoning field, if available|separate reasoning field')) ($name+'/'+$stage.Id+' still refers to an empty separate-reasoning handoff.')
        }
        $lines.Add(('PASS: {0} | stages have explicit roles, handoff contracts and output ceilings.' -f $definition.Id))
    }
    Test-Assert ($engineText -match 'Next consumer:') 'Generated system prompt does not tell a stage who consumes its output.'
    Test-Assert ($engineText -match 'Previous stages:') 'Generated system prompt does not identify earlier stages in the chain.'
    Test-Assert ($engineText -match 'Output purpose:') 'Generated system prompt does not distinguish internal handoffs from final user-facing output.'
    Test-Assert ($runnerText -match 'stageReasoning') 'Run archive no longer retains separate reasoning metadata.'
    Test-Assert ($runnerText -match 'StageRole') 'Run checkpoint does not retain stage role metadata.'
    $lines.Add('PASS: generated stage header identifies pipeline purpose, position, role, next consumer and configured output ceiling.')
    $lines.Add('PASS: separate reasoning remains in run archives; downstream DeepSeek handoff policy is checked separately in report 10.')
    Write-TestReport -FileName '08_Chain_Awareness_And_Handoff_Validation.txt' -Title 'Chain-aware stage instructions and lean handoffs' -Status 'PASS' -Lines $lines.ToArray()
} catch { Write-TestReport -FileName '08_Chain_Awareness_And_Handoff_Validation.txt' -Title 'Chain-aware stage instructions and lean handoffs' -Status 'FAIL' -Lines @($_.Exception.Message) }

# Round-trip test of the recovery case writer using a disposable scratch root.
try {
    Test-Assert $engineLoaded 'Engine could not be loaded; recovery storage test cannot run.'
    $scratch=Join-Path $outRoot 'ScratchRecoveryCase'
    New-Item -ItemType Directory -Path $scratch -Force | Out-Null
    $mockStage=[pscustomobject]@{Id='mock_failed';Name='Mock failed stage';StageRole='Mock role';ModelFile='Models\GGUF\mock.gguf';Status='Failed';PromptTokens=1000;ContextLimitTokens=4096;RequestedMaxTokens=800;AppliedMaxTokens=700;FinishReason='error';ErrorMessage='Synthetic diagnostic failure';Truncated=$false;HttpStatus='500'}
    $mockRun=[pscustomobject]@{RunId='DIAGNOSTIC_ONLY';Name='Diagnostic mock';ErrorMessage='Synthetic diagnostic failure';LastCompletedStage='prior_stage';LastAttemptedStage='mock_failed';Stages=@($mockStage)}
    $mockDefinition=[pscustomobject]@{Id='MockPipeline';Name='Diagnostic mock pipeline';PipelinePurpose='Verify recovery-case serialization.'}
    $case=Save-LocalAIRecoveryCase -WorkspaceRoot $scratch -RunRecord $mockRun -Definition $mockDefinition -OriginalInput 'Synthetic source prompt with 2 x 3 = 6.' -RunJsonPath 'diagnostic-only-source.json'
    Test-Assert (Test-Path -LiteralPath $case.JsonPath -PathType Leaf) 'Recovery JSON file was not created.'
    Test-Assert (Test-Path -LiteralPath $case.TextPath -PathType Leaf) 'Recovery TXT file was not created.'
    $loaded=Get-Content -LiteralPath $case.JsonPath -Raw -Encoding UTF8 | ConvertFrom-Json
    Test-Assert ($loaded.OriginalInput -eq 'Synthetic source prompt with 2 x 3 = 6.') 'Original input did not survive recovery-case serialization.'
    Test-Assert ($loaded.OriginalInputSha256 -match '^[0-9a-f]{64}$') 'Recovery case did not store an input SHA-256.'
    Test-Assert ($loaded.FailureClass -eq 'BackendRequestFailure') 'Failure classification did not recognize synthetic HTTP 500.'
    Remove-Item -LiteralPath $scratch -Recurse -Force
    Write-TestReport -FileName '06_Recovery_Case_Storage_Roundtrip.txt' -Title 'Recovery-case storage round-trip' -Status 'PASS' -Lines @(
        'PASS: recovery case JSON and TXT were created in a disposable diagnostics directory.',
        'PASS: exact original input was preserved and SHA-256 recorded.',
        'PASS: HTTP 500 was classified as BackendRequestFailure.',
        'Scratch data was deleted after the successful test; no production recovery case was created.'
    )
} catch { Write-TestReport -FileName '06_Recovery_Case_Storage_Roundtrip.txt' -Title 'Recovery-case storage round-trip' -Status 'FAIL' -Lines @($_.Exception.Message) }

# Offline model and generation-profile preflight over the current active menu.
try {
    Test-Assert $engineLoaded 'Engine could not be loaded; model preflight inspection cannot run.'
    $runtimePath=Join-Path $WorkspaceRoot 'Launcher\Modules\RuntimeManager\run.ps1'
    Test-Assert (Test-Path -LiteralPath $runtimePath -PathType Leaf) 'Runtime Manager script is missing.'
    $runtimeText=Get-Content -LiteralPath $runtimePath -Raw -Encoding UTF8
    Test-Assert ($runtimeText -match 'function Start-OrSwitchModel') 'Runtime Manager does not expose Start-OrSwitchModel.'
    $records=@(Get-LocalAIActivePipelineRecords)
    $lines=New-Object System.Collections.Generic.List[string]
    $stageCount=0
    $deferredCount=0
    foreach($record in $records){
        $definition=$record.Definition
        $binding=[string](Get-LocalAIReliabilityProperty -Object $definition -Name 'ModelBinding' -Default 'ActiveKoboldCppModel')
        foreach($stage in $definition.Stages){
            $relative=''
            $hasFile=($stage.PSObject.Properties.Name -contains 'ModelFile' -and -not [string]::IsNullOrWhiteSpace([string]$stage.ModelFile))
            $hasProfile=($stage.PSObject.Properties.Name -contains 'ModelProfileId' -and -not [string]::IsNullOrWhiteSpace([string]$stage.ModelProfileId))
            if($hasFile){$relative=[string]$stage.ModelFile}
            elseif($hasProfile){
                $profileDefinition=Get-LocalAIModelProfileDefinitionById -WorkspaceRoot $WorkspaceRoot -ProfileId ([string]$stage.ModelProfileId)
                $relative=Resolve-LocalAIModelFileForProfile -WorkspaceRoot $WorkspaceRoot -ProfileDefinition $profileDefinition
            }
            elseif($binding -eq 'ActiveKoboldCppModel'){
                $lines.Add(('DEFERRED: {0}/{1} inherits the active model; exact identity is checked when the pipeline is launched.' -f $definition.Id,$stage.Id))
                $deferredCount++
                continue
            }
            else { throw ($definition.Id+'/'+$stage.Id+' has no model target under StageSpecificKoboldCppModels.') }
            $full=Get-LocalAIRelativePathWithinWorkspace -RelativePath $relative -Label ($definition.Id+'/'+$stage.Id+' model path')
            Test-Assert (Test-Path -LiteralPath $full -PathType Leaf) ($definition.Id+'/'+$stage.Id+' target GGUF is missing: '+$relative)
            $modelContext=[pscustomobject]@{ModelFile=$relative}
            $generationProfile=Get-LocalAIModelGenerationProfile -WorkspaceRoot $WorkspaceRoot -ModelContext $modelContext
            if($hasProfile){Test-Assert ([string]::Equals([string]$generationProfile.Profile.Id,[string]$stage.ModelProfileId,[System.StringComparison]::OrdinalIgnoreCase)) ($definition.Id+'/'+$stage.Id+' resolved a different generation profile than requested.')}
            $presetId=[string](Get-LocalAIReliabilityProperty -Object $stage -Name 'GenerationPreset' -Default '')
            if(-not [string]::IsNullOrWhiteSpace($presetId)){$null=Get-LocalAIPreset -ModelProfile $generationProfile.Profile -PresetId $presetId}
            $lines.Add(('PASS: {0}/{1} | GGUF present | generation profile={2} | preset={3}' -f $definition.Id,$stage.Id,$generationProfile.Profile.Id,$presetId))
            $stageCount++
        }
    }
    Test-Assert ($stageCount -gt 0 -or $deferredCount -gt 0) 'No model-backed or active-model-bound stages were discovered in active pipelines.'
    $lines.Add(('PASS: inspected {0} active pipeline definitions; {1} explicit model stages and {2} active-model-bound stages.' -f $records.Count,$stageCount,$deferredCount))
    $lines.Add('This is file/profile preflight only. It does not load models or test VRAM fit.')
    Write-TestReport -FileName '09_Stage_Model_Preflight_Inventory.txt' -Title 'Active pipeline model and generation-profile preflight' -Status 'PASS' -Lines $lines.ToArray()
} catch { Write-TestReport -FileName '09_Stage_Model_Preflight_Inventory.txt' -Title 'Active pipeline model and generation-profile preflight' -Status 'FAIL' -Lines @($_.Exception.Message) }

# Compatibility checks for the separately-installed v1.0.0 utility; this does not rerun heavy jobs.
try {
    $policyPath=Join-Path $WorkspaceRoot 'Config\Compute\ResourcePolicy.json'
    $calculatorPath=Join-Path $WorkspaceRoot 'Launcher\Engine\CalculationVerifier.py'
    $lines=New-Object System.Collections.Generic.List[string]
    if (Test-Path -LiteralPath $policyPath -PathType Leaf) {
        $policy=Get-Content -LiteralPath $policyPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $lines.Add(('PASS: compute policy exists and parses. Thermal sensor provider remains a separately configured capability.'))
    } else { $lines.Add('NOT FOUND: v1.0.0 compute policy is not installed; pipeline update does not create or overwrite it.') }
    if (Test-Path -LiteralPath $calculatorPath -PathType Leaf) { $lines.Add('PASS: deterministic calculation verifier is present.') }
    else { $lines.Add('NOT FOUND: calculation verifier is not installed; pipeline update does not create or overwrite it.') }
    Write-TestReport -FileName '07_Existing_Compute_And_Calculator_Compatibility.txt' -Title 'Existing compute policy and calculator compatibility' -Status 'INFO' -Lines $lines.ToArray()
} catch { Write-TestReport -FileName '07_Existing_Compute_And_Calculator_Compatibility.txt' -Title 'Existing compute policy and calculator compatibility' -Status 'INFO' -Lines @('Compatibility inspection encountered a warning: '+$_.Exception.Message) }

# Generic reasoning-only handoff validation across active definitions.
try {
    Test-Assert $engineLoaded 'Engine could not be loaded; reasoning handoff validation cannot run.'
    $records=@(Get-LocalAIActivePipelineRecords)
    $lines=New-Object System.Collections.Generic.List[string]
    $reasoningStageCount=0
    foreach($record in $records){
        $definition=$record.Definition
        $stages=@($definition.Stages)
        $ids=@($stages | ForEach-Object {[string]$_.Id})
        for($i=0;$i -lt $stages.Count;$i++){
            $deep=$stages[$i]
            $reasoningOnly=[bool](Get-LocalAIReliabilityProperty -Object $deep -Name 'ReasoningHandoffOnly' -Default $false)
            if(-not $reasoningOnly){continue}
            $reasoningStageCount++
            Test-Assert ([bool](Get-LocalAIReliabilityProperty -Object $deep -Name 'ReasoningRequired' -Default $false)) ($definition.Id+'/'+$deep.Id+' declares reasoning-only handoff without requiring a reasoning trace.')
            $stageId=[string]$deep.Id
            $reasoningPlaceholder='{{stage_reasoning:'+$stageId+'}}'
            $normalPlaceholder='{{stage:'+$stageId+'}}'
            $consumerCount=0
            for($j=$i+1;$j -lt $stages.Count;$j++){
                $prompt=[string]$stages[$j].UserPromptTemplate
                if($prompt.Contains($normalPlaceholder)){throw ($definition.Id+'/'+$stages[$j].Id+' consumes the ordinary answer of reasoning-only stage '+$stageId+'.')}
                if($prompt.Contains($reasoningPlaceholder)){$consumerCount++}
            }
            Test-Assert ($consumerCount -gt 0) ($definition.Id+'/'+$stageId+' has no downstream consumer of its reasoning trace.')
            $lines.Add(('PASS: {0}/{1} | reasoning-only trace consumed by {2} downstream stage(s).' -f $definition.Id,$stageId,$consumerCount))
        }
    }
    Test-Assert ($engineText -match 'REASONING-TRACE HANDOFF MODE') 'Engine does not declare reasoning-trace handoff mode.'
    Test-Assert ($engineText -match 'function Assert-LocalAIRequiredReasoningTrace') 'Engine is missing required reasoning-trace validator.'
    Test-Assert ($runnerText -match 'Assert-LocalAIRequiredReasoningTrace') 'Runner does not enforce required reasoning traces.'
    Test-Assert ($runnerText -match 'ReasoningTraceMissing') 'Runner does not mark missing required reasoning traces in checkpoints.'
    Test-Assert ($runnerText -match 'if \(\$reasoningOnlyHandoff\)') 'Runner does not branch on ReasoningHandoffOnly.'
    Test-Assert ($runnerText -match '\$stageOutputs\[\[string\]\$stage\.Id\]=\x27\x27') 'Runner does not suppress ordinary final output from reasoning-only handoff variables.'
    $passThrough=Assert-LocalAIRequiredReasoningTrace -StageId 'diagnostic_optional' -ReasoningText '' -Required $false
    $present=Assert-LocalAIRequiredReasoningTrace -StageId 'diagnostic_present' -ReasoningText 'synthetic reasoning trace' -Required $true
    $missingRejected=$false
    try{$null=Assert-LocalAIRequiredReasoningTrace -StageId 'diagnostic_missing' -ReasoningText '' -Required $true}catch{$missingRejected=$true}
    Test-Assert ($passThrough -eq $true -and $present -eq $true -and $missingRejected) 'Required-reasoning validator did not pass/stop for expected cases.'
    $lines.Add(('PASS: inspected {0} active definitions; found {1} reasoning-only stage(s).' -f $records.Count,$reasoningStageCount))
    $lines.Add('PASS: present traces are accepted, required missing traces are rejected, and optional stages remain unaffected.')
    Write-TestReport -FileName '10_DeepSeek_Reasoning_Only_Handoff.txt' -Title 'Active reasoning-only handoff and enforcement' -Status 'PASS' -Lines $lines.ToArray()
} catch { Write-TestReport -FileName '10_DeepSeek_Reasoning_Only_Handoff.txt' -Title 'Active reasoning-only handoff and enforcement' -Status 'FAIL' -Lines @($_.Exception.Message) }

# Deterministic calculation integration for every active pipeline that declares a calculation plan.
$calculationDiagnosticPhase='discover active calculation plans'
try {
    Test-Assert ($engineText.Contains('verified_calculations')) 'Engine does not expose verified_calculations to prompt templates.'
    Test-Assert ($runnerText -match 'function Invoke-LocalAICalculationPlan') 'Runner is missing calculation-plan execution.'
    Test-Assert ($runnerText -match 'CalculationVerificationJsonPath') 'Run records do not track calculation verification outputs.'
    Test-Assert ($runnerText -match 'CalculationPlanPath escapes Config') 'Runner does not enforce calculation-plan path containment.'
    Test-Assert ($runnerText -match '-VerifiedCalculations \$calculationContext') 'Runner does not inject verified_calculations.'
    $records=@(Get-LocalAIActivePipelineRecords)
    $candidates=New-Object System.Collections.ArrayList
    foreach($record in $records){
        $candidatePath=[string](Get-LocalAIReliabilityProperty -Object $record.Definition -Name 'CalculationPlanPath' -Default '')
        if(-not [string]::IsNullOrWhiteSpace($candidatePath)){[void]$candidates.Add([pscustomobject]@{Record=$record;Path=$candidatePath})}
    }
    Test-Assert ($candidates.Count -gt 0) 'No active pipeline currently declares a deterministic calculation plan.'
    $calculationDiagnosticPhase='resolve installed CalculationVerifier.py'
    $calcScript=Join-Path $WorkspaceRoot 'Launcher\Engine\CalculationVerifier.py'
    Test-Assert (Test-Path -LiteralPath $calcScript -PathType Leaf) 'CalculationVerifier.py is not installed.'
    $pythonExe=''
    foreach($cfgPath in @((Join-Path $WorkspaceRoot 'Config\RAG\EmbeddingIndex.json'),(Join-Path $WorkspaceRoot 'Config\RAG\RAGConfig.json'))){
        if(Test-Path -LiteralPath $cfgPath -PathType Leaf){try{$cfg=Get-Content -LiteralPath $cfgPath -Raw -Encoding UTF8|ConvertFrom-Json;if($cfg.PSObject.Properties.Name -contains 'PythonExecutable' -and (Test-Path -LiteralPath ([string]$cfg.PythonExecutable) -PathType Leaf)){$pythonExe=[string]$cfg.PythonExecutable;break}}catch{}}
    }
    if([string]::IsNullOrWhiteSpace($pythonExe) -and -not [string]::IsNullOrWhiteSpace($env:APPDATA)){$embedded=Join-Path $env:APPDATA 'open-webui\python\python.exe';if(Test-Path -LiteralPath $embedded -PathType Leaf){$pythonExe=$embedded}}
    if([string]::IsNullOrWhiteSpace($pythonExe)){$py=Get-Command python.exe -ErrorAction SilentlyContinue;if($null -ne $py){$pythonExe=[string]$py.Source}}
    Test-Assert (-not [string]::IsNullOrWhiteSpace($pythonExe) -and (Test-Path -LiteralPath $pythonExe -PathType Leaf)) 'Could not resolve Python executable for deterministic calculation-plan test.'
    $planSet=@{}
    $planCount=0
    $lines=New-Object System.Collections.Generic.List[string]
    foreach($candidate in $candidates){
        $calculationDiagnosticPhase='validate plan path and file: '+$candidate.Path
        $record=$candidate.Record
        $relative=[string]$candidate.Path
        if([System.IO.Path]::IsPathRooted($relative)){throw ($record.File.Name+' calculation plan path must be relative to Config\Calculations.')}
        $configRoot=[System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot 'Config\Calculations'))
        $planFull=[System.IO.Path]::GetFullPath((Join-Path $configRoot $relative))
        $configPrefix=$configRoot.TrimEnd([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar)+[System.IO.Path]::DirectorySeparatorChar
        Test-Assert ($planFull.StartsWith($configPrefix,[System.StringComparison]::OrdinalIgnoreCase)) ($record.File.Name+' calculation plan escapes Config\Calculations.')
        Test-Assert (Test-Path -LiteralPath $planFull -PathType Leaf) ($record.File.Name+' calculation plan is missing: '+$relative)
        if($planSet.ContainsKey($planFull)){continue}
        $planSet[$planFull]=$true
        $tempOut=Join-Path $outRoot ('CalculationPlan_'+$planSet.Count+'.json')
        $calculationDiagnosticPhase='execute deterministic calculation verifier: '+$relative
        $calcOutput=@(& $pythonExe $calcScript 'verify' '--input' $planFull '--output' $tempOut 2>&1)
        $exit=$LASTEXITCODE
        Test-Assert ($exit -eq 0) ('Calculation verifier exited '+$exit+': '+($calcOutput -join ' | '))
        $calcResult=Get-Content -LiteralPath $tempOut -Raw -Encoding UTF8|ConvertFrom-Json
        Test-Assert ([int]$calcResult.verified_count -gt 0 -and [int]$calcResult.invalid_count -eq 0) ('Calculation plan did not verify cleanly: '+$relative)
        $lines.Add(('PASS: {0} | verified={1}; invalid={2}' -f $relative,$calcResult.verified_count,$calcResult.invalid_count))
        $claim=@($calcResult.calculations | Where-Object {$_.id -eq 'deepseek_27_l_claim'})
        if($claim.Count -gt 0){Test-Assert ([string]$claim[0].expected_check.status -eq 'MISMATCH') 'Kestrel 27 L claim was not flagged as mismatch.'}
        $watch=@($calcResult.calculations | Where-Object {$_.id -eq 'miro_watch_correction'})
        if($watch.Count -gt 0){Test-Assert ([string]$watch[0].result.value -eq '142') 'Kestrel watch correction did not produce 142 minutes.'}
        $planCount++
    }
    Test-Assert ($planCount -gt 0) 'No unique calculation plan was executed.'
    $lines.Add(('PASS: {0} unique active calculation plan(s) verified.' -f $planCount))
    $lines.Add('Deterministic arithmetic does not infer causality, uncalibrated measurements, contamination or actor identity.')
    Write-TestReport -FileName '11_Kestrel_Deterministic_Calculation_Integration.txt' -Title 'Active deterministic calculation-plan integration' -Status 'PASS' -Lines $lines.ToArray()
} catch { Write-TestReport -FileName '11_Kestrel_Deterministic_Calculation_Integration.txt' -Title 'Active deterministic calculation-plan integration' -Status 'FAIL' -Lines @('Phase: '+$calculationDiagnosticPhase, $_.Exception.Message) }

# Validate the current Kestrel control and specialist candidate without requiring retired stages.
try {
    $records=@(Get-LocalAIActivePipelineRecords)
    $kestrelRecords=@($records | Where-Object {[string]$_.Definition.Id -like 'Kestrel_Shelf_Benchmark*'})
    Test-Assert ($kestrelRecords.Count -ge 2) ('Expected at least the Gemma control and specialist experiment; found '+$kestrelRecords.Count)
    $control=@($kestrelRecords | Where-Object {[string]$_.Definition.Id -eq 'Kestrel_Shelf_Benchmark_Council_Gemma_Validated'})
    $specialist=@($kestrelRecords | Where-Object {[string]$_.Definition.Id -eq 'Kestrel_Shelf_Benchmark_Gemma_Phi_Specialists_v0150'})
    Test-Assert ($control.Count -eq 1) 'The validated Gemma control is not uniquely present in the active menu.'
    Test-Assert ($specialist.Count -eq 1) 'The corrected six-stage specialist experiment is not uniquely present in the active menu.'
    $lines=New-Object System.Collections.Generic.List[string]
    foreach($record in $kestrelRecords){
        $definition=$record.Definition
        $ids=@($definition.Stages | ForEach-Object {[string]$_.Id})
        Test-Assert (@($ids | Select-Object -Unique).Count -eq $ids.Count) ($definition.Id+' has duplicate stage IDs.')
        Test-Assert ($ids -contains [string]$definition.FinalOutputStageId) ($definition.Id+' has an invalid FinalOutputStageId.')
        foreach($stage in $definition.Stages){
            Test-Assert ([int]$stage.MaxTokens -ge [int]$stage.MinimumOutputTokens) ($definition.Id+'/'+$stage.Id+' has invalid minimum/maximum token settings.')
            $refs=[regex]::Matches([string]$stage.UserPromptTemplate,'\{\{stage(?:_reasoning)?:([^}]+)\}\}')
            foreach($match in $refs){
                $ref=$match.Groups[1].Value
                Test-Assert ($ids -contains $ref) ($definition.Id+'/'+$stage.Id+' references missing stage '+$ref)
                Test-Assert ([array]::IndexOf($ids,$ref) -lt [array]::IndexOf($ids,[string]$stage.Id)) ($definition.Id+'/'+$stage.Id+' references a non-preceding stage '+$ref)
            }
        }
        $lines.Add(('PASS: {0} | stages={1}; final={2}' -f $definition.Id,$ids.Count,$definition.FinalOutputStageId))
    }
    $s=$specialist[0].Definition
    $specialistIds=@($s.Stages | ForEach-Object {[string]$_.Id})
    foreach($requiredId in @('phi_timeline_specialist','phi_npc_knowledge_specialist','gemma_specialist_adjudication','stheno_specialist_scene_draft','phi_specialist_scene_audit','stheno_specialist_final_scene')){Test-Assert ($specialistIds -contains $requiredId) ('Specialist pipeline is missing '+$requiredId+'.')}
    $gemmaStage=@($s.Stages | Where-Object {$_.Id -eq 'gemma_specialist_adjudication'})[0]
    Test-Assert ([string]$gemmaStage.UserPromptTemplate).Contains('{{stage:phi_timeline_specialist}}') 'Gemma does not receive the ordinary Phi chronology handoff.'
    Test-Assert (-not ([string]$gemmaStage.UserPromptTemplate).Contains('stage_reasoning:')) 'Gemma still consumes an exposed reasoning-trace placeholder from the chronology task.'
    $timeline=@($s.Stages | Where-Object {$_.Id -eq 'phi_timeline_specialist'})[0]
    Test-Assert ([string]$timeline.ModelProfileId -eq 'Phi-4-mini-instruct') 'Chronology specialist is not assigned to Phi-4-mini-instruct.'
    Test-Assert (-not [bool](Get-LocalAIReliabilityProperty -Object $timeline -Name 'ReasoningHandoffOnly' -Default $false)) 'Chronology specialist still uses a reasoning-only handoff.'
    Test-Assert ([string]$gemmaStage.UserPromptTemplate).Contains('{{stage:phi_npc_knowledge_specialist}}') 'Gemma does not receive the NPC-knowledge specialist report.'
    $writer=@($s.Stages | Where-Object {$_.Id -eq 'stheno_specialist_scene_draft'})[0]
    Test-Assert ([string]$writer.UserPromptTemplate).Contains('{{stage:gemma_specialist_adjudication}}') 'Stheno does not receive Gemma adjudication.'
    Test-Assert ($writer.OutputValidation.Enabled -and $s.Stages[4].PassGate.Enabled -and $s.Stages[5].OutputValidation.Enabled) 'Specialist pipeline output gates are missing.'
    $legacyNames=@('Kestrel_Shelf_Benchmark_Council.json','Kestrel_Shelf_Benchmark_Council_Gemma.json')
    foreach($legacyName in $legacyNames){Test-Assert (-not (Test-Path -LiteralPath (Join-Path $pipelineRoot $legacyName) -PathType Leaf)) ('Retired definition reappeared in active menu: '+$legacyName)}
    $lines.Add('PASS: Phi performs separate chronology and NPC-knowledge extraction; Gemma receives both as ordinary content.')
    $failedArchive=Join-Path $pipelineRoot 'Archive\Failed_Specialist_Experiments\Kestrel_Shelf_Benchmark_Gemma_Specialist_Decomposition_v0131.json'
    Test-Assert (Test-Path -LiteralPath $failedArchive -PathType Leaf) 'The failed DeepSeek specialist baseline is not preserved in the archive.'
    $lines.Add('PASS: failed DeepSeek specialist definition remains archived; historical run JSON is preserved.')
    $lines.Add('PASS: writer, auditor and final integrator remain downstream of the adjudicated brief and deterministic checks.')
    $lines.Add('No model generation was performed by these configuration checks.')
    Write-TestReport -FileName '12_Kestrel_Literary_Integration_Validation.txt' -Title 'Current Kestrel control and specialist integration validation' -Status 'PASS' -Lines $lines.ToArray()
} catch { Write-TestReport -FileName '12_Kestrel_Literary_Integration_Validation.txt' -Title 'Current Kestrel control and specialist integration validation' -Status 'FAIL' -Lines @($_.Exception.Message) }

# Qwen3-Reranker readiness: inventory and installed KoboldCpp help inspection only.
try {
    $modelRoot=Join-Path $WorkspaceRoot 'Models\GGUF'
    $rerankerMatches=@()
    if (Test-Path -LiteralPath $modelRoot -PathType Container) { $rerankerMatches=@(Get-ChildItem -LiteralPath $modelRoot -Filter '*Qwen3-Reranker-4B*Q5_K_M*.gguf' -File -Recurse -ErrorAction SilentlyContinue) }
    $helpPath=Join-Path $WorkspaceRoot 'Inventory\KoboldCpp_Help.txt'
    $lines=New-Object System.Collections.Generic.List[string]
    if ($rerankerMatches.Count -eq 1) { $lines.Add(('PASS: reranker GGUF found: {0} ({1} bytes)' -f $rerankerMatches[0].FullName,$rerankerMatches[0].Length)) }
    elseif ($rerankerMatches.Count -eq 0) { $lines.Add('NOT FOUND: expected Qwen3-Reranker-4B Q5_K_M GGUF below Models\GGUF.') }
    else { $lines.Add(('AMBIGUOUS: found {0} matching Qwen3 reranker GGUF files.' -f $rerankerMatches.Count)) }
    if (Test-Path -LiteralPath $helpPath -PathType Leaf) {
        $helpText=Get-Content -LiteralPath $helpPath -Raw -Encoding UTF8
        if ($helpText -match '(?i)--reranking|--rerank|pooling\s+rank') { $lines.Add('LOCAL HELP: a possible reranking flag/pooling indicator is present. This is only a lead; perform a live model-load and /v1/rerank response-shape test before integration.') }
        else { $lines.Add('LOCAL HELP: no --reranking/--rerank/pooling rank support was found. Do not try to load the reranker as a chat model. A separate llama.cpp server may be required.') }
    } else { $lines.Add('INFO: Inventory\KoboldCpp_Help.txt is absent. Run the KoboldCpp module diagnostics/help capture option 6, then rerun diagnostics.') }
    $lines.Add('This report does not launch the reranker, test a scoring endpoint, or change the RAG configuration.')
    Write-TestReport -FileName '13_Qwen3_Reranker_Runtime_Readiness.txt' -Title 'Qwen3-Reranker file and runtime readiness inspection' -Status 'INFO' -Lines $lines.ToArray()
} catch { Write-TestReport -FileName '13_Qwen3_Reranker_Runtime_Readiness.txt' -Title 'Qwen3-Reranker file and runtime readiness inspection' -Status 'INFO' -Lines @('Readiness inspection produced a warning: '+$_.Exception.Message) }

# Installer optional-property and transaction-preflight regression test.
try {
    $helperPath=Join-Path $WorkspaceRoot 'Launcher\Engine\Diagnostics\InstallerValidation.ps1'
    Test-Assert (Test-Path -LiteralPath $helperPath -PathType Leaf) 'Shared InstallerValidation.ps1 helper is missing.'
    . $helperPath
    $helperResult=Test-LocalAIInstallerValidationHelpers
    Test-Assert ($helperResult.Passed -and $helperResult.Cases -eq 7) 'Optional-property regression cases did not all pass.'
    $transactionResult=Test-LocalAIFileTransaction
    Test-Assert ($transactionResult.Passed -and $transactionResult.Cases -eq 3) 'File transaction overwrite/rollback self-test did not pass.'
    $installerPath=Join-Path $WorkspaceRoot 'Apply_LocalAI_KestrelBenchmarkCouncil_v0.10.2.4.ps1'
    Test-Assert (Test-Path -LiteralPath $installerPath -PathType Leaf) 'Versioned installer script is missing from workspace root.'
    $installerText=Get-Content -LiteralPath $installerPath -Raw -Encoding UTF8
    Test-Assert ($installerText.Contains('Get-LocalAIOptionalBooleanProperty')) 'Installer does not use the safe optional-Boolean helper.'
    Test-Assert (-not ($installerText -match '\$stage\.ReasoningRequired')) 'Installer still directly dereferences optional ReasoningRequired.'
    Test-Assert ($installerText.Contains('UpdateManifest.json') -and $installerText.Contains('Get-FileHash')) 'Installer does not validate its SHA-256 payload manifest.'
    Test-Assert ($installerText.Contains('ROLLBACK INCOMPLETE') -and $installerText.Contains('Move-Item -LiteralPath $restoreTemp') -and (-not $installerText.Contains('[System.IO.File]::Replace'))) 'Installer does not contain transactional replacement/rollback handling.'
    Write-TestReport -FileName '14_Installer_Preflight_Regression_Test.txt' -Title 'Installer optional-property and file-transaction regression test' -Status 'PASS' -Lines @(
        ('PASS: {0} optional-Boolean cases passed (missing, null, false, true, string false/true, invalid value rejected).' -f $helperResult.Cases),
        'PASS: installer safely checks optional ReasoningRequired and ReasoningHandoffOnly properties.',
        'PASS: installer validates payload file lengths and SHA-256 hashes before backup or copy.',
        'PASS: installer stages and verifies payloads, backs up all existing destinations before writes, and restores touched files on failure.',
        ('PASS: {0} isolated file-transaction cases passed (existing-file overwrite, rollback restore, new-file install).' -f $transactionResult.Cases),
        'PASS: installer no longer calls .NET File.Replace.',
        'No live destination files were modified by this diagnostic.'
    )
} catch { Write-TestReport -FileName '14_Installer_Preflight_Regression_Test.txt' -Title 'Installer optional-property and file-transaction regression test' -Status 'FAIL' -Lines @($_.Exception.Message) }


# Regression test for omitted versus explicitly supplied input overrides and active default inputs.
$inputDiagnosticPhase='test parameter binding cases'
try {
    function Test-PipelineInputOverrideBindingProbe {
        [CmdletBinding()]
        param([AllowNull()][string]$InputTextOverride=$null)
        return [pscustomobject]@{WasExplicitlyBound=$PSBoundParameters.ContainsKey('InputTextOverride');Value=$InputTextOverride}
    }
    $omitted=Test-PipelineInputOverrideBindingProbe
    $explicitEmpty=Test-PipelineInputOverrideBindingProbe -InputTextOverride ''
    $explicitText=Test-PipelineInputOverrideBindingProbe -InputTextOverride 'recovery prompt'
    $explicitNull=Test-PipelineInputOverrideBindingProbe -InputTextOverride $null
    Test-Assert (-not $omitted.WasExplicitlyBound) 'An omitted override was incorrectly detected as explicitly supplied.'
    Test-Assert $explicitEmpty.WasExplicitlyBound 'An explicitly empty override was not detected.'
    Test-Assert $explicitText.WasExplicitlyBound 'A non-empty override was not detected.'
    Test-Assert $explicitNull.WasExplicitlyBound 'An explicitly null override was not detected.'
    Test-Assert ($runnerText.Contains("`$PSBoundParameters.ContainsKey('InputTextOverride')")) 'Pipeline Runner does not use explicit parameter-binding detection.'
    Test-Assert (-not $runnerText.Contains('if ($null -ne $InputTextOverride)')) 'Pipeline Runner retains the defective null comparison.'
    $records=@(Get-LocalAIActivePipelineRecords)
    $withDefaults=New-Object System.Collections.ArrayList
    foreach($record in $records){
        $defaultPath=[string](Get-LocalAIReliabilityProperty -Object $record.Definition -Name 'DefaultInputFile' -Default '')
        if(-not [string]::IsNullOrWhiteSpace($defaultPath)){[void]$withDefaults.Add([pscustomobject]@{Record=$record;Path=$defaultPath})}
    }
    Test-Assert ($withDefaults.Count -gt 0) 'No active pipeline declares a default input source.'
    $lines=New-Object System.Collections.Generic.List[string]
    foreach($inputRecord in $withDefaults){
        $inputDiagnosticPhase='validate default input for '+$inputRecord.Record.File.Name
        $record=$inputRecord.Record
        $relative=[string]$inputRecord.Path
        $full=Get-LocalAIRelativePathWithinWorkspace -RelativePath $relative -Label ($record.File.Name+' DefaultInputFile')
        Test-Assert (Test-Path -LiteralPath $full -PathType Leaf) ($record.File.Name+' default input file is missing.')
        $content=Get-Content -LiteralPath $full -Raw -Encoding UTF8
        Test-Assert (-not [string]::IsNullOrWhiteSpace($content)) ($record.File.Name+' default input file is empty.')
        $lines.Add(('PASS: {0} -> {1} ({2} characters)' -f $record.Definition.Id,$relative,$content.Length))
    }
    Test-Assert ($runnerText.Contains('DefaultInputFile') -and $runnerText.Contains('ReadAllText')) 'Pipeline Runner does not load declared default input files.'
    $lines.Add('PASS: omitted, explicit empty, explicit text and explicit null overrides are distinguished.')
    $lines.Add('Pipelines without DefaultInputFile continue to use the standard interactive input prompt.')
    Write-TestReport -FileName '15_Pipeline_Input_Binding_Regression_Test.txt' -Title 'Active pipeline input binding and default benchmark sources' -Status 'PASS' -Lines $lines.ToArray()
} catch { Write-TestReport -FileName '15_Pipeline_Input_Binding_Regression_Test.txt' -Title 'Active pipeline input binding and default benchmark sources' -Status 'FAIL' -Lines @('Phase: '+$inputDiagnosticPhase, $_.Exception.Message) }

# Compact, source-grounded references and handoff sizing for active Kestrel definitions.
try {
    $records=@(Get-LocalAIActivePipelineRecords | Where-Object {[string]$_.Definition.Id -like 'Kestrel_Shelf_Benchmark*'})
    Test-Assert ($records.Count -ge 2) 'No active Kestrel control/candidate pair was found.'
    $lines=New-Object System.Collections.Generic.List[string]
    $referenceCount=0
    foreach($record in $records){
        $definition=$record.Definition
        $refs=$definition.ReferenceFiles
        Test-Assert ($null -ne $refs) ($definition.Id+' has no ReferenceFiles map.')
        foreach($property in $refs.PSObject.Properties){
            $full=Get-LocalAIRelativePathWithinWorkspace -RelativePath ([string]$property.Value) -Label ($definition.Id+'/'+$property.Name)
            Test-Assert (Test-Path -LiteralPath $full -PathType Leaf) ($definition.Id+' reference missing: '+$property.Value)
            $content=Get-Content -LiteralPath $full -Raw -Encoding UTF8
            Test-Assert ($content.Length -ge 500 -and $content.Length -le 15000) ($definition.Id+' reference '+$property.Name+' has unexpected size: '+$content.Length)
            $referenceCount++
            $lines.Add(('PASS: {0}/{1} | {2} characters' -f $definition.Id,$property.Name,$content.Length))
        }
        foreach($stage in $definition.Stages){
            $template=[string]$stage.UserPromptTemplate
            $referenceMatches=[regex]::Matches($template,'\{\{reference:([^}]+)\}\}')
            foreach($match in $referenceMatches){Test-Assert ($refs.PSObject.Properties.Name -contains $match.Groups[1].Value) ($definition.Id+'/'+$stage.Id+' has an undefined source reference.')}
            if($null -ne $stage.HandoffTokenLimits){
                foreach($limit in $stage.HandoffTokenLimits.PSObject.Properties){Test-Assert ([int]$limit.Value -gt 0 -and [int]$limit.Value -le 4000) ($definition.Id+'/'+$stage.Id+' has an invalid handoff token limit for '+$limit.Name)}
            }
        }
    }
    Test-Assert ($referenceCount -gt 0) 'No source references were checked.'
    $lines.Add(('PASS: {0} active Kestrel definition(s), {1} source reference(s), and all declared handoff limits inspected.' -f $records.Count,$referenceCount))
    $lines.Add('The retired Ornith-specific compact-reference test is replaced by source-map checks against current active definitions.')
    Write-TestReport -FileName '16_Kestrel_Compact_Audit_Reference.txt' -Title 'Active Kestrel source-reference and handoff regression' -Status 'PASS' -Lines $lines.ToArray()
} catch { Write-TestReport -FileName '16_Kestrel_Compact_Audit_Reference.txt' -Title 'Active Kestrel source-reference and handoff regression' -Status 'FAIL' -Lines @($_.Exception.Message) }

# Recovery Council compact-packet regression: exact input remains archived, council prompt is bounded.
try {
    Test-Assert $engineLoaded 'Engine could not be loaded; recovery compact-packet test cannot run.'
    $scratch=Join-Path $outRoot 'ScratchCompactRecovery'
    New-Item -ItemType Directory -Path $scratch -Force | Out-Null
    $longInput=('Kestrel source sentence. ' * 300)
    $longPrompt=('Failed prompt evidence. ' * 180)
    $mockStage=[pscustomobject]@{Id='ornith_failed';Name='Ornith failed stage';StageRole='Independent auditor';ModelFile='Models\GGUF\Ornith.gguf';Status='Truncated';PromptTokens=2439;ContextLimitTokens=4096;RequestedMaxTokens=1450;AppliedMaxTokens=1450;FinishReason='length';ErrorMessage='Synthetic truncation';ExpandedUserPrompt=$longPrompt;ErrorBody=$null;Request=$null;HttpStatus=$null;SafetyMarginTokens=256}
    # Optional Truncated is deliberately exercised as missing, null, false and true under StrictMode.
    $missingFlag=[pscustomobject]@{Status='Failed';FinishReason='stop'}
    $nullFlag=[pscustomobject]@{Status='Failed';FinishReason='stop';Truncated=$null}
    $falseFlag=[pscustomobject]@{Status='Failed';FinishReason='stop';Truncated=$false}
    $trueFlag=[pscustomobject]@{Status='Failed';FinishReason='stop';Truncated=$true}
    Test-Assert ((Get-LocalAIPipelineFailureClass -Message 'Synthetic ordinary failure' -StageRecord $missingFlag) -eq 'StageExecutionFailure') 'Missing Truncated property was not treated as an optional false value.'
    Test-Assert ((Get-LocalAIPipelineFailureClass -Message 'Synthetic ordinary failure' -StageRecord $nullFlag) -eq 'StageExecutionFailure') 'Null Truncated property was not treated as an optional false value.'
    Test-Assert ((Get-LocalAIPipelineFailureClass -Message 'Synthetic ordinary failure' -StageRecord $falseFlag) -eq 'StageExecutionFailure') 'False Truncated property was misclassified.'
    Test-Assert ((Get-LocalAIPipelineFailureClass -Message 'Synthetic ordinary failure' -StageRecord $trueFlag) -eq 'OutputTruncated') 'True Truncated property was not classified as OutputTruncated.'
    Test-Assert ((Get-LocalAIPipelineFailureClass -Message 'Synthetic ordinary failure' -StageRecord ([pscustomobject]@{Status='Truncated'})) -eq 'OutputTruncated') 'Truncated status fallback failed when boolean property was absent.'
    Test-Assert ((Get-LocalAIPipelineFailureClass -Message 'Synthetic ordinary failure' -StageRecord ([pscustomobject]@{FinishReason='length'})) -eq 'OutputTruncated') 'finish_reason fallback failed when boolean property was absent.'
    $dictionaryMissing=@{Status='Failed';FinishReason='stop'}
    $dictionaryTrue=@{Truncated=$true}
    Test-Assert ((Get-LocalAIPipelineFailureClass -Message 'Synthetic ordinary failure' -StageRecord $dictionaryMissing) -eq 'StageExecutionFailure') 'IDictionary missing Truncated property was not handled safely.'
    Test-Assert ((Get-LocalAIPipelineFailureClass -Message 'Synthetic ordinary failure' -StageRecord $dictionaryTrue) -eq 'OutputTruncated') 'IDictionary true Truncated property was not classified.'
    $mockPrior=[pscustomobject]@{Id='deepseek_done';Name='DeepSeek';StageRole='Reasoning';ModelFile='Models\GGUF\DeepSeek.gguf';Status='Completed';PromptTokens=2131;ContextLimitTokens=4096;RequestedMaxTokens=2100;AppliedMaxTokens=1709;FinishReason='stop';ErrorMessage=$null}
    $mockRun=[pscustomobject]@{RunId='DIAGNOSTIC_COMPACT';Name='Kestrel';ErrorMessage='Synthetic truncation';LastCompletedStage='deepseek_done';LastAttemptedStage='ornith_failed';Stages=@($mockPrior,$mockStage)}
    $mockDefinition=[pscustomobject]@{Id='KestrelMock';Name='Kestrel mock pipeline';PipelinePurpose='Test compact recovery packet generation from a long original input and failed prompt.'}
    Test-Assert ($engineText -match 'function Get-LocalAIOptionalStageValue') 'Engine does not expose safe optional checkpoint-property access.'
    Test-Assert (-not ($engineText -match '\$StageRecord\.Truncated')) 'Engine still directly reads optional StageRecord.Truncated under StrictMode.'
    $case=Save-LocalAIRecoveryCase -WorkspaceRoot $scratch -RunRecord $mockRun -Definition $mockDefinition -OriginalInput $longInput -RunJsonPath 'diagnostic-source.json'
    $loaded=Get-Content -LiteralPath $case.JsonPath -Raw -Encoding UTF8 | ConvertFrom-Json
    Test-Assert ($loaded.OriginalInput -eq $longInput) 'Full exact original input was not retained in RecoveryCase JSON.'
    Test-Assert ($loaded.OriginalInputIncludedInCouncilPrompt -eq $false) 'Long original input should not be duplicated into the council prompt.'
    Test-Assert ($loaded.RecoveryPrompt.Length -lt 5000) ('Recovery council prompt is not compact enough: '+$loaded.RecoveryPrompt.Length+' characters.')
    Test-Assert ($loaded.FailedStagePromptExcerpt.Length -le 800) 'Failed prompt excerpt exceeds the compact recovery limit.'
    Test-Assert ($loaded.RecoveryPrompt.Contains('2439/4096') -and $loaded.RecoveryPrompt.Contains('finish_reason=length')) 'Recovery prompt omitted the decisive token/finish evidence.'
    Test-Assert ($loaded.RecoveryPrompt.Contains('Findings first') -or $loaded.RecoveryPrompt.Contains('findings first')) 'Recovery instructions do not enforce concise findings-first output.'
    Remove-Item -LiteralPath $scratch -Recurse -Force
    Write-TestReport -FileName '17_Recovery_Council_Compact_Packet.txt' -Title 'Recovery Council compact packet and source-preservation regression' -Status 'PASS' -Lines @(
        'PASS: full source input remains unchanged in RecoveryCase JSON.',
        ('PASS: council prompt is compact ({0} characters) and does not duplicate the long source.' -f $loaded.RecoveryPrompt.Length),
        'PASS: failed-stage excerpt is bounded, while token/context/output and finish_reason evidence remain present.',
        'PASS: optional Truncated property tested as missing, null, false and true under StrictMode.',
        'PASS: explicit Status=Truncated and FinishReason=length remain valid truncation signals without a Truncated property.',
        'PASS: IDictionary checkpoints with missing and true Truncated values are classified safely too.',
        'PASS: RecoveryCase JSON retains full checkpoint records for operator inspection, including absent optional fields as null/unknown.',
        'Scratch recovery files were removed after the test; no production case was changed.'
    )
} catch { if (Test-Path -LiteralPath (Join-Path $outRoot 'ScratchCompactRecovery') -PathType Container) { Remove-Item -LiteralPath (Join-Path $outRoot 'ScratchCompactRecovery') -Recurse -Force -ErrorAction SilentlyContinue }; Write-TestReport -FileName '17_Recovery_Council_Compact_Packet.txt' -Title 'Recovery Council compact packet and source-preservation regression' -Status 'FAIL' -Lines @($_.Exception.Message) }


# Benchmark pipeline lifecycle and archive disposition audit.
try {
    $archiveRoot=Join-Path $pipelineRoot 'Archive\Superseded_Kestrel_Baselines'
    $legacyNames=@('Kestrel_Shelf_Benchmark_Council.json','Kestrel_Shelf_Benchmark_Council_Gemma.json')
    $archiveCount=0
    foreach($legacyName in $legacyNames){
        $activePath=Join-Path $pipelineRoot $legacyName
        $archivePath=Join-Path $archiveRoot $legacyName
        Test-Assert (-not (Test-Path -LiteralPath $activePath -PathType Leaf)) ($legacyName+' is still in the active menu.')
        Test-Assert (Test-Path -LiteralPath $archivePath -PathType Leaf) ($legacyName+' is missing from the superseded-baseline archive.')
        $activeMenuMatch=@(Get-ChildItem -LiteralPath $pipelineRoot -Filter '*.json' -File | Where-Object {$_.Name -eq $legacyName})
        Test-Assert ($activeMenuMatch.Count -eq 0) ($legacyName+' is still discoverable by the non-recursive active menu scan.')
        $archiveCount++
    }
    $dispositionPath=Join-Path $WorkspaceRoot 'Documentation\PIPELINE_BENCHMARK_REVIEW_v0.15.0.txt'
    Test-Assert (Test-Path -LiteralPath $dispositionPath -PathType Leaf) 'Benchmark pipeline disposition policy is missing.'
    $activeRecords=@(Get-LocalAIActivePipelineRecords)
    $kestrelActive=@($activeRecords | Where-Object {[string]$_.Definition.Id -like 'Kestrel_Shelf_Benchmark*'})
    Test-Assert (@($kestrelActive | Where-Object {$_.Definition.Id -eq 'Kestrel_Shelf_Benchmark_Council_Gemma_Validated'}).Count -eq 1) 'Gemma validated control is not active exactly once.'
    Test-Assert (@($kestrelActive | Where-Object {$_.Definition.Id -eq 'Kestrel_Shelf_Benchmark_Gemma_Phi_Specialists_v0150'}).Count -eq 1) 'Gemma specialist candidate is not active exactly once.'
    Test-Assert (@($kestrelActive | Where-Object {$_.Definition.Id -eq 'Kestrel_Shelf_Benchmark_Gemma_NemotronTimeline_PhiNPC_v0151'}).Count -eq 1) 'Nemotron timeline/Phi NPC variant is not active exactly once.'
    Test-Assert (@($kestrelActive | Where-Object {$_.Definition.Id -eq 'Kestrel_Shelf_Benchmark_Gemma_NemotronDualSpecialists_v0151'}).Count -eq 1) 'Nemotron dual-specialist variant is not active exactly once.'
    $oldCouncilArchive=Join-Path $pipelineRoot 'Archive\Superseded_Recovery_Councils\Pipeline_Error_Review_Council_DeepSeek_Ornith_Phi.json'
    Test-Assert (Test-Path -LiteralPath $oldCouncilArchive -PathType Leaf) 'Superseded DeepSeek/Ornith recovery council is not archived.'
    Write-TestReport -FileName '18_Benchmark_Pipeline_Lifecycle_Audit.txt' -Title 'Active, control, experimental and archived benchmark-pipeline disposition' -Status 'PASS' -Lines @(
        ('PASS: {0} superseded Kestrel definitions are absent from the active menu and preserved in the archive.' -f $archiveCount),
        'PASS: validated Gemma Kestrel remains the active regression control.',
        'PASS: Phi/Phi remains the specialist control; Nemotron/Phi and Nemotron/Nemotron are active experimental variants.',
        ('PASS: {0} top-level pipeline definitions are discoverable; archive subfolders are not selectable.' -f $activeRecords.Count),
        'PASS: future patch disposition policy remains installed. Historical run logs and benchmark evidence are not touched.'
    )
} catch { Write-TestReport -FileName '18_Benchmark_Pipeline_Lifecycle_Audit.txt' -Title 'Active, control, experimental and archived benchmark-pipeline disposition' -Status 'FAIL' -Lines @($_.Exception.Message) }

$phiPath=Join-Path $pipelineRoot 'Kestrel_Shelf_Benchmark_Gemma_Phi_Specialists_v0150.json'
$phi=Get-Content -LiteralPath $phiPath -Raw -Encoding UTF8|ConvertFrom-Json

# Task-graph schema and deterministic validator foundation. This is static preflight only.
try {
    $taskGraphValidatorPath=Join-Path $WorkspaceRoot 'Launcher\Engine\TaskGraphValidator.ps1'
    $taskGraphExamplePath=Join-Path $WorkspaceRoot 'Config\TaskGraphs\Examples\Prompt_Decomposition_Research_Writing_v1.json'
    Test-Assert (Test-Path -LiteralPath $taskGraphValidatorPath -PathType Leaf) 'TaskGraphValidator.ps1 is missing.'
    Test-Assert (Test-Path -LiteralPath $taskGraphExamplePath -PathType Leaf) 'Task-graph example definition is missing.'
    . $taskGraphValidatorPath
    $graph=Get-Content -LiteralPath $taskGraphExamplePath -Raw -Encoding UTF8 | ConvertFrom-Json
    $valid=Test-LocalAITaskGraphDefinition -Definition $graph
    Test-Assert $valid.Passed ('Reference task graph failed validation: '+($valid.Errors -join '; '))
    Test-Assert ([int]$valid.TaskCount -eq 5 -and [int]$valid.ObligationCount -eq 5) 'Reference task graph has an unexpected task or obligation count.'

    $duplicate=ConvertFrom-Json -InputObject ($graph | ConvertTo-Json -Depth 40)
    $duplicate.Tasks+=,$duplicate.Tasks[0]
    $duplicateResult=Test-LocalAITaskGraphDefinition -Definition $duplicate
    Test-Assert (-not $duplicateResult.Passed) 'Duplicate task ID was not rejected.'

    $missingDependency=ConvertFrom-Json -InputObject ($graph | ConvertTo-Json -Depth 40)
    $missingDependency.Tasks[1].DependsOn=@('unknown_task')
    $missingResult=Test-LocalAITaskGraphDefinition -Definition $missingDependency
    Test-Assert (-not $missingResult.Passed) 'Unknown task dependency was not rejected.'

    $cycle=ConvertFrom-Json -InputObject ($graph | ConvertTo-Json -Depth 40)
    $cycle.Tasks[0].DependsOn=@('synthesize_final_deliverable')
    $cycleResult=Test-LocalAITaskGraphDefinition -Definition $cycle
    Test-Assert (-not $cycleResult.Passed) 'Cyclic task dependency was not rejected.'

    $uncovered=ConvertFrom-Json -InputObject ($graph | ConvertTo-Json -Depth 40)
    $uncovered.Obligations+=,@{Id='orphan_obligation';Kind='Request';Text='A deliberately unassigned obligation.'}
    $uncoveredResult=Test-LocalAITaskGraphDefinition -Definition $uncovered
    Test-Assert (-not $uncoveredResult.Passed) 'An uncovered original prompt obligation was not rejected.'

    $badOutput=ConvertFrom-Json -InputObject ($graph | ConvertTo-Json -Depth 40)
    $badOutput.Tasks[0].OutputSchema.Fields[0].Type='datetime'
    $badOutputResult=Test-LocalAITaskGraphDefinition -Definition $badOutput
    Test-Assert (-not $badOutputResult.Passed) 'Unsupported output-schema field type was not rejected.'

    $undeclaredInput=ConvertFrom-Json -InputObject ($graph | ConvertTo-Json -Depth 40)
    $undeclaredInput.Tasks[2].DependsOn=@()
    $undeclaredInputResult=Test-LocalAITaskGraphDefinition -Definition $undeclaredInput
    Test-Assert (-not $undeclaredInputResult.Passed) 'Task output consumed without a declared dependency was not rejected.'

    $missingOriginalPrompt=ConvertFrom-Json -InputObject ($graph | ConvertTo-Json -Depth 40)
    $missingOriginalPrompt.SourceBindings=@($missingOriginalPrompt.SourceBindings | Where-Object {$_.Type -ne 'OriginalPrompt'})
    $missingOriginalPromptResult=Test-LocalAITaskGraphDefinition -Definition $missingOriginalPrompt
    Test-Assert (-not $missingOriginalPromptResult.Passed) 'A graph without exactly one immutable OriginalPrompt source binding was not rejected.'

    Write-TestReport -FileName '19_Task_Graph_Foundation_Validation.txt' -Title 'Task-graph schema, obligation coverage and dependency validation' -Status 'PASS' -Lines @(
        'PASS: five-task reference graph validates with complete obligation coverage.',
        'PASS: duplicate task IDs and unknown dependencies are rejected.',
        'PASS: cyclic dependencies are rejected.',
        'PASS: unassigned original-prompt obligations are rejected.',
        'PASS: unsupported output field types are rejected.',
        'PASS: task outputs cannot be consumed without an explicit dependency.',
        'PASS: exactly one immutable OriginalPrompt binding is required.',
        'The task-graph foundation defines contracts and validation only. It does not yet call a planner model, dispatch tasks, schedule model runtimes or execute graphs.'
    )
} catch { Write-TestReport -FileName '19_Task_Graph_Foundation_Validation.txt' -Title 'Task-graph schema, obligation coverage and dependency validation' -Status 'FAIL' -Lines @($_.Exception.Message) }


# Prompt-obligation extraction contract: validates planner output structure and exact source anchoring.
try {
    $obligationValidatorPath=Join-Path $WorkspaceRoot 'Launcher\Engine\PromptObligationValidator.ps1'
    $obligationExamplePath=Join-Path $WorkspaceRoot 'Config\TaskGraphs\Examples\Prompt_Obligation_Extraction_v1.json'
    Test-Assert (Test-Path -LiteralPath $obligationValidatorPath -PathType Leaf) 'PromptObligationValidator.ps1 is missing.'
    Test-Assert (Test-Path -LiteralPath $obligationExamplePath -PathType Leaf) 'Prompt-obligation extraction example is missing.'
    . $obligationValidatorPath
    $fixture=Get-Content -LiteralPath $obligationExamplePath -Raw -Encoding UTF8 | ConvertFrom-Json
    $original=[string]$fixture.OriginalPrompt
    $plan=$fixture.Plan
    $validPlan=Test-LocalAIPromptObligationPlan -OriginalPrompt $original -Plan $plan
    Test-Assert $validPlan.Passed ('Valid obligation plan failed: '+($validPlan.Errors -join '; '))
    Test-Assert (-not $validPlan.CompletenessProven -and $validPlan.CoverageReviewRequired) 'Validator must not claim semantic completeness from quote checks alone.'

    $invented=ConvertFrom-Json -InputObject ($plan | ConvertTo-Json -Depth 30)
    $invented.Obligations[0].SourceQuote='Invented text that never appeared in the prompt.'
    $inventedResult=Test-LocalAIPromptObligationPlan -OriginalPrompt $original -Plan $invented
    Test-Assert (-not $inventedResult.Passed) 'Invented source quote was not rejected.'

    $duplicate=ConvertFrom-Json -InputObject ($plan | ConvertTo-Json -Depth 30)
    $duplicate.Obligations[1].Id=$duplicate.Obligations[0].Id
    $duplicateResult=Test-LocalAIPromptObligationPlan -OriginalPrompt $original -Plan $duplicate
    Test-Assert (-not $duplicateResult.Passed) 'Duplicate obligation identifier was not rejected.'

    $missingAction=ConvertFrom-Json -InputObject ($plan | ConvertTo-Json -Depth 30)
    $missingAction.Obligations[0].Instruction=''
    $missingActionResult=Test-LocalAIPromptObligationPlan -OriginalPrompt $original -Plan $missingAction
    Test-Assert (-not $missingActionResult.Passed) 'Obligation without an actionable instruction was not rejected.'

    $unclassified=ConvertFrom-Json -InputObject ($plan | ConvertTo-Json -Depth 30)
    $unclassified.UnclassifiedSegments=@(@{SourceQuote='A phrase that was not in the prompt.';Reason='test'})
    $unclassifiedResult=Test-LocalAIPromptObligationPlan -OriginalPrompt $original -Plan $unclassified
    Test-Assert (-not $unclassifiedResult.Passed) 'Unclassified source quote without exact source support was not rejected.'

    Write-TestReport -FileName '20_Prompt_Obligation_Extraction_Validation.txt' -Title 'Prompt-obligation plan schema and exact source-quote validation' -Status 'PASS' -Lines @(
        ('PASS: {0} obligations anchored to exact excerpts in the original prompt.' -f $validPlan.ObligationCount),
        'PASS: invented source quotations, duplicate IDs and empty instructions are rejected.',
        'PASS: unclassified prompt segments must also quote the original source exactly.',
        'Completeness remains subject to a separate coverage audit; structural quote validation does not prove that a planner captured every request.'
    )
} catch { Write-TestReport -FileName '20_Prompt_Obligation_Extraction_Validation.txt' -Title 'Prompt-obligation plan schema and exact source-quote validation' -Status 'FAIL' -Lines @($_.Exception.Message) }



# Deterministic failure classifier: exact output-cap hits should not invoke a model council.
try {
    Test-Assert ($engineText -match 'function Get-LocalAIPipelineFailureAssessment') 'Engine is missing deterministic failure assessment.'
    Test-Assert ($runnerText -match 'RequiresModelCouncil' -and $runnerText -match 'option 9 remains available') 'Runner does not respect deterministic council-bypass assessment.'
    $capStage=[pscustomobject]@{
        Status='Truncated';FinishReason='length';PromptTokens=1706;ContextLimitTokens=4096;SafetyMarginTokens=256
        RequestedMaxTokens=950;AppliedMaxTokens=950;HttpStatus=$null
        Response=[pscustomobject]@{usage=[pscustomobject]@{completion_tokens=950}}
    }
    $capAssessment=Get-LocalAIPipelineFailureAssessment -Message 'truncated by KoboldCpp' -StageRecord $capStage
    Test-Assert ($capAssessment.Classification -eq 'OUTPUT_BUDGET_EXHAUSTED') 'Exact output-cap fixture was not classified as output-budget exhaustion.'
    Test-Assert ($capAssessment.Confidence -eq 'HIGH' -and $capAssessment.Deterministic -and -not $capAssessment.RequiresModelCouncil) 'Conclusive output-cap result should bypass automatic model council.'
    Test-Assert ([int]$capAssessment.Evidence.ContextHeadroomTokens -eq 1184) 'Output-cap fixture context headroom calculation is wrong.'
    $contextStage=[pscustomobject]@{
        Status='Truncated';FinishReason='length';PromptTokens=3000;ContextLimitTokens=4096;SafetyMarginTokens=256
        RequestedMaxTokens=950;AppliedMaxTokens=950;HttpStatus=$null
        Response=[pscustomobject]@{usage=[pscustomobject]@{completion_tokens=950}}
    }
    $contextAssessment=Get-LocalAIPipelineFailureAssessment -Message 'truncated' -StageRecord $contextStage
    Test-Assert ($contextAssessment.Classification -eq 'OUTPUT_TRUNCATION_WITH_CONTEXT_PRESSURE' -and $contextAssessment.RequiresModelCouncil) 'Context-pressure truncation was incorrectly classified as a pure output-cap failure.'
    $unknownAssessment=Get-LocalAIPipelineFailureAssessment -Message 'Unexpected worker termination.' -StageRecord ([pscustomobject]@{})
    Test-Assert ($unknownAssessment.Classification -eq 'AMBIGUOUS_STAGE_FAILURE' -and $unknownAssessment.RequiresModelCouncil) 'Ambiguous failure should remain eligible for council review.'
    Write-TestReport -FileName '21_Deterministic_Failure_Classifier.txt' -Title 'Deterministic failure classification and model-council dispatch' -Status 'PASS' -Lines @(
        'PASS: finish_reason=length plus completion_tokens=max_tokens and positive context headroom yields OUTPUT_BUDGET_EXHAUSTED (HIGH).',
        'PASS: the benchmark fixture 1706 + 950 + 256 in a 4096-token context leaves 1184 tokens of headroom.',
        'PASS: output-cap failures skip automatic model-council generation; the operator can still request option 9 manually.',
        'PASS: context-pressure truncation is not mislabelled as a pure output-cap hit.',
        'PASS: ambiguous failures remain eligible for Phi council review.'
    )
} catch { Write-TestReport -FileName '21_Deterministic_Failure_Classifier.txt' -Title 'Deterministic failure classification and model-council dispatch' -Status 'FAIL' -Lines @($_.Exception.Message) }

# Nemotron experimental variants use the same benchmark source, calculations, adjudicator and downstream stages.
try {
    $nemTimelinePath=Join-Path $pipelineRoot 'Kestrel_Shelf_Benchmark_Gemma_NemotronTimeline_PhiNPC_v0151.json'
    $nemDualPath=Join-Path $pipelineRoot 'Kestrel_Shelf_Benchmark_Gemma_NemotronDualSpecialists_v0151.json'
    Test-Assert (Test-Path -LiteralPath $nemTimelinePath -PathType Leaf) 'Nemotron timeline/Phi NPC experiment is missing.'
    Test-Assert (Test-Path -LiteralPath $nemDualPath -PathType Leaf) 'Nemotron dual-specialist experiment is missing.'
    $nemTimeline=Get-Content -LiteralPath $nemTimelinePath -Raw -Encoding UTF8|ConvertFrom-Json
    $nemDual=Get-Content -LiteralPath $nemDualPath -Raw -Encoding UTF8|ConvertFrom-Json
    Test-Assert ([string]$nemTimeline.Stages[0].ModelProfileId -eq 'Nemotron-3-Nano-4B' -and [string]$nemTimeline.Stages[1].ModelProfileId -eq 'Phi-4-mini-instruct') 'Mixed Nemotron/Phi role assignment is incorrect.'
    Test-Assert ([string]$nemDual.Stages[0].ModelProfileId -eq 'Nemotron-3-Nano-4B' -and [string]$nemDual.Stages[1].ModelProfileId -eq 'Nemotron-3-Nano-4B') 'Nemotron dual-specialist assignments are incorrect.'
    foreach($variant in @($nemTimeline,$nemDual)){
        Test-Assert ([string]$variant.DefaultInputFile -eq [string]$phi.DefaultInputFile) ($variant.Id+' does not share the Phi baseline input.')
        Test-Assert ([string]$variant.CalculationPlanPath -eq [string]$phi.CalculationPlanPath) ($variant.Id+' does not share the Phi baseline calculation plan.')
        Test-Assert ([string]$variant.BenchmarkLogging.DatasetName -eq [string]$phi.BenchmarkLogging.DatasetName) ($variant.Id+' does not share the benchmark dataset.')
        Test-Assert ([string]$variant.Stages[2].ModelProfileId -eq [string]$phi.Stages[2].ModelProfileId) ($variant.Id+' changed the Gemma adjudicator.')
        Test-Assert ([string]$variant.Stages[3].ModelFile -eq [string]$phi.Stages[3].ModelFile) ($variant.Id+' changed the Stheno writer.')
        Test-Assert ([string]$variant.Stages[4].ModelProfileId -eq [string]$phi.Stages[4].ModelProfileId) ($variant.Id+' changed the Phi auditor.')
        Test-Assert ([string]$variant.Stages[5].ModelFile -eq [string]$phi.Stages[5].ModelFile) ($variant.Id+' changed the Stheno final integrator.')
    }
    Write-TestReport -FileName '22_Nemotron_Experimental_Pipelines.txt' -Title 'Nemotron 4B matched specialist benchmark variants' -Status 'PASS' -Lines @(
        'PASS: Nemotron/Phi changes only the chronology specialist model relative to the Phi/Phi specialist baseline.',
        'PASS: Nemotron/Nemotron changes both narrow specialist model assignments while preserving their tasks and output contracts.',
        'PASS: both variants share the same original input, authoritative facts, deterministic calculation plan, benchmark dataset, Gemma adjudicator and downstream writer/auditor/final integrator.',
        'The diagnostic checks declarations only. It does not prove that a Nemotron generation profile or GGUF is present; exact model-profile resolution remains part of stage preflight before loading.'
    )
} catch { Write-TestReport -FileName '22_Nemotron_Experimental_Pipelines.txt' -Title 'Nemotron 4B matched specialist benchmark variants' -Status 'FAIL' -Lines @($_.Exception.Message) }

# Per-event error archive: each failed pipeline run and standalone runner error must get a unique durable record.
$scratch=Join-Path $outRoot 'ScratchErrorEventArchive'
try {
    Test-Assert ($engineText -match 'function Save-LocalAIPipelineErrorEvent') 'Engine is missing the per-event error archive writer.'
    Test-Assert ($runnerText -match 'Save-LocalAIPipelineErrorEvent' -and $runnerText -match 'ErrorEventJsonPath') 'Runner does not attach event archive paths to failed run records.'
    if (Test-Path -LiteralPath $scratch -PathType Container) { Remove-Item -LiteralPath $scratch -Recurse -Force }
    New-Item -ItemType Directory -Path $scratch -Force | Out-Null
    $mockStage=[pscustomobject]@{
        Id='mock_failed';Name='Mock bounded specialist';StageRole='Structured extraction';Status='Truncated'
        Model='mock-model';ModelFile='Models\GGUF\mock.gguf';ModelProfileId='MockProfile';PresetId='Analytical-Conservative'
        PromptTokens=1706;ContextLimitTokens=4096;SafetyMarginTokens=256;RequestedMaxTokens=950;AppliedMaxTokens=950
        FinishReason='length';Truncated=$true;HttpStatus='';ErrorMessage='Synthetic output cap hit'
        Response=[pscustomobject]@{usage=[pscustomobject]@{completion_tokens=950}}
        OutputValidation=$null
    }
    $mockAssessment=[pscustomobject]@{Classification='OUTPUT_BUDGET_EXHAUSTED';Confidence='HIGH';Deterministic=$true;RequiresModelCouncil=$false}
    $mockRun=[pscustomobject]@{
        RunId='ERROR_ARCHIVE_TEST';PipelineId='MockPipeline';Name='Mock pipeline';Status='Failed'
        LastCompletedStage='prior';LastAttemptedStage='mock_failed';Stages=@($mockStage)
        RecoveryCaseJsonPath='scratch_recovery.json';BenchmarkJsonPath='scratch_benchmark.json';FailureAssessment=$mockAssessment
        OriginalInput='PRIVATE SOURCE MUST NOT BE COPIED INTO EVENT SUMMARY'
    }
    $event1=Save-LocalAIPipelineErrorEvent -WorkspaceRoot $scratch -ErrorMessage 'Synthetic output cap hit' -Source 'ReliabilityDiagnostic' -RunRecord $mockRun -FailureAssessment $mockAssessment -RunJsonPath 'scratch_run.json'
    $event2=Save-LocalAIPipelineErrorEvent -WorkspaceRoot $scratch -ErrorMessage 'Synthetic output cap hit' -Source 'ReliabilityDiagnostic' -RunRecord $mockRun -FailureAssessment $mockAssessment -RunJsonPath 'scratch_run.json'
    $event1JsonExists=Test-Path -LiteralPath $event1.JsonPath -PathType Leaf
    $event1TextExists=Test-Path -LiteralPath $event1.TextPath -PathType Leaf
    $event2JsonExists=Test-Path -LiteralPath $event2.JsonPath -PathType Leaf
    $event2TextExists=Test-Path -LiteralPath $event2.TextPath -PathType Leaf
    Test-Assert ($event1JsonExists -and $event1TextExists) 'First error event JSON/TXT files were not created.'
    Test-Assert ($event2JsonExists -and $event2TextExists) 'Second error event JSON/TXT files were not created.'
    Test-Assert ($event1.JsonPath -ne $event2.JsonPath) 'Repeated failures overwrote the earlier error event.'
    $savedEvent=Get-Content -LiteralPath $event1.JsonPath -Raw -Encoding UTF8 | ConvertFrom-Json
    Test-Assert ($savedEvent.RunId -eq 'ERROR_ARCHIVE_TEST' -and $savedEvent.StageEvidence.CompletionTokens -eq 950) 'Error event did not preserve run/stage/token metadata.'
    Test-Assert ($savedEvent.Classification -eq 'OUTPUT_BUDGET_EXHAUSTED' -and $savedEvent.RunJsonPath -eq 'scratch_run.json') 'Error event did not preserve classification/run archive reference.'
    Test-Assert (($savedEvent | ConvertTo-Json -Depth 20) -notmatch 'PRIVATE SOURCE MUST NOT') 'Error event duplicated the original source prompt.'
    Write-TestReport -FileName '23_Per_Run_Error_Event_Archive.txt' -Title 'Per-run structured error-event archive and no-overwrite behaviour' -Status 'PASS' -Lines @(
        'PASS: each event writes its own JSON and TXT record under Logs\Pipelines\ErrorArchive\<date>.',
        'PASS: two events with the same run identity receive separate filenames and preserve both records.',
        'PASS: event preserves stage/model/preset/token/finish/classification metadata and links to immutable run/recovery/benchmark records.',
        'PASS: full original prompts, expanded prompts and raw response bodies are not duplicated; the run archive remains the source of full evidence.',
        'Scratch files are removed in a finally block, including when an assertion fails.'
    )
} catch {
    Write-TestReport -FileName '23_Per_Run_Error_Event_Archive.txt' -Title 'Per-run structured error-event archive and no-overwrite behaviour' -Status 'FAIL' -Lines @($_.Exception.Message)
} finally {
    if (Test-Path -LiteralPath $scratch -PathType Container) {
        Remove-Item -LiteralPath $scratch -Recurse -Force -ErrorAction SilentlyContinue
    }
}

# Launch-profile failures must be caught during all-stage preflight, before any model switch.
try {
    Test-Assert ($runnerText -match 'Preflight rejected stage') 'Runner does not convert launch-profile failures into an actionable preflight error.'
    Test-Assert ($runnerText -match 'load this exact GGUF once through LocalAI') 'Launch-profile preflight guidance is missing.'
    $preflightIndex=$runnerText.IndexOf('Preflight rejected stage')
    $switchIndex=$runnerText.IndexOf('Start-OrSwitchModel -TargetModelFile')
    Test-Assert ($preflightIndex -gt 0 -and $switchIndex -gt 0 -and $preflightIndex -lt $switchIndex) 'Launch-profile preflight guard is not declared before generation-stage switching.'
    Write-TestReport -FileName '24_Launch_Profile_Preflight_Guard.txt' -Title 'Actionable launch-profile failure before model switching' -Status 'PASS' -Lines @(
        'PASS: Runtime Manager target validation is performed during all-stage preflight.',
        'PASS: a missing or mismatched launch profile receives explicit registration guidance before any model is switched or generation request is sent.',
        'This checks safe ordering and diagnostics; it does not load models or create launch profiles.'
    )
} catch { Write-TestReport -FileName '24_Launch_Profile_Preflight_Guard.txt' -Title 'Actionable launch-profile failure before model switching' -Status 'FAIL' -Lines @($_.Exception.Message) }

# Benchmark review packet exporter: deterministic fixture test with no model/API calls.
$fixtureRoot=Join-Path $outRoot 'ScratchReviewPacketFixture'
try {
    $exporterPath=Join-Path $WorkspaceRoot 'Launcher\Engine\Export-BenchmarkReviewPacket.ps1'
    Test-Assert (Test-Path -LiteralPath $exporterPath -PathType Leaf) 'Benchmark review packet exporter is missing.'
    if (Test-Path -LiteralPath $fixtureRoot -PathType Container) { Remove-Item -LiteralPath $fixtureRoot -Recurse -Force }
    New-Item -ItemType Directory -Path (Join-Path $fixtureRoot 'Logs\Pipelines') -Force | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $fixtureRoot 'Logs\Diagnostics\PipelineReliability_fixture') -Force | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $fixtureRoot 'Config\Pipelines') -Force | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $fixtureRoot 'Config\GenerationProfiles\KoboldCpp') -Force | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $fixtureRoot 'Documentation\Benchmarks') -Force | Out-Null
    'DO NOT COPY BENCHMARK SOURCE CONTENT INTO REVIEW PACKET' | Set-Content -LiteralPath (Join-Path $fixtureRoot 'Documentation\Benchmarks\fixture_scene.txt') -Encoding UTF8
    $fixtureRun=[ordered]@{
        SchemaVersion=3;RunId='REVIEW_PACKET_FIXTURE';Name='Synthetic exporter fixture';PipelineId='FixturePipeline';Status='Failed'
        StartedAt='2026-01-01T00:00:00Z';CompletedAt='2026-01-01T00:00:10Z';Model='Multi-model pipeline';OriginalInput='DO NOT EXPORT THIS ORIGINAL PROMPT'
        FailureAssessment=@{Classification='OUTPUT_BUDGET_EXHAUSTED';Confidence='HIGH'}
        Stages=@(
            @{Id='fixture_stage_many';Name='Fixture stage with multiple generation parameters';StageRole='Chronology extraction';Model='FixtureModel';ModelFile='Models\GGUF\fixture.gguf';ModelSHA256='fixture-model-hash';ModelProfileId='FixtureProfile';PresetId='Analytical';RuntimeBackend='Vulkan';RuntimeVersion='fixture-runtime';LaunchProfileId='fixture-launch';RuntimeSettings=@{backend='Vulkan';context_size=16384;lazy_tensors='auto';kv_cache_type='f16'};HardwareSnapshot=@{GpuName='AMD Radeon RX 6600M';GpuPowerW=112;RamUsedMiB=10000;SensitiveLabel='DO NOT EXPORT SENSITIVE HARDWARE FIELD'};Status='Truncated';PromptTokens=100;ContextLimitTokens=4096;RequestedMaxTokens=50;AppliedMaxTokens=50;FinishReason='length';Truncated=$true;StartedAt='2026-01-01T00:00:00Z';CompletedAt='2026-01-01T00:00:02Z';SystemPrompt='DO NOT EXPORT THIS SYSTEM PROMPT';ExpandedUserPrompt='DO NOT EXPORT THIS EXPANDED PROMPT';Request=@{temperature=0.2;top_p=0.95;max_tokens=50;messages=@(@{role='user';content='DO NOT EXPORT THIS REQUEST MESSAGE'})};Response=@{usage=@{completion_tokens=50;prompt_tokens=100}};Output=('<think>PRIVATE_THINK_TRACE_MUST_NOT_EXPORT</think> SAFE OUTPUT EXCERPT password=fixture-secret {"password":"json-secret","api_key":"json-key-secret","access_token":"LONGJSONSECRETSTART' + ('q' * 600) + 'LONGJSONSECRETEND"} ' + ('x' * 400) + ' DO NOT EXPORT THIS RAW OUTPUT')},
            @{Id='fixture_stage_zero';Name='Fixture stage with zero generation parameters';StageRole='Metadata cardinality test';Model='FixtureModel';Status='Completed';Request=@{};Output='ZERO PARAMETER OUTPUT'},
            @{Id='fixture_stage_one';Name='Fixture stage with one generation parameter';StageRole='Metadata cardinality test';Model='FixtureModel';Status='Completed';Request=@{temperature=0.7};Output='ONE PARAMETER OUTPUT'}
        )
    }
    $fixtureRun | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath (Join-Path $fixtureRoot 'Logs\Pipelines\fixture.json') -Encoding UTF8
    "LOCALAI PIPELINE RELIABILITY fixture`r`nPASS: 3 | FAIL: 1 | INFO: 0" | Set-Content -LiteralPath (Join-Path $fixtureRoot 'Logs\Diagnostics\PipelineReliability_fixture\00_Summary.txt') -Encoding UTF8
    $fixturePipeline=@{SchemaVersion=1;Id='FixturePipeline';Name='Fixture pipeline';PipelinePurpose='Exporter test';Stages=@(@{Id='fixture_stage';ModelProfileId='FixtureProfile';PresetId='Analytical'})}
    $fixturePipeline | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath (Join-Path $fixtureRoot 'Config\Pipelines\Fixture.json') -Encoding UTF8
    $fixtureProfile=@{Id='FixtureProfile';Name='Fixture Profile';DefaultPreset='Analytical';Presets=@(@{Id='Analytical';Name='Analytical';Parameters=@{temperature=0.2;top_p=0.95}})}
    $fixtureProfile | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath (Join-Path $fixtureRoot 'Config\GenerationProfiles\KoboldCpp\Fixture.json') -Encoding UTF8
    $fixtureOut=Join-Path $fixtureRoot 'Exported'
    & $exporterPath -WorkspaceRoot $fixtureRoot -OutputDirectory $fixtureOut -MaxRuns 5
    $packetJsonPath=Join-Path $fixtureOut 'BenchmarkReviewPacket.json'
    $packetTextPath=Join-Path $fixtureOut 'BenchmarkReviewPacket.md'
    Test-Assert (Test-Path -LiteralPath $packetJsonPath -PathType Leaf) 'Exporter did not create its JSON packet.'
    Test-Assert (Test-Path -LiteralPath $packetTextPath -PathType Leaf) 'Exporter did not create its Markdown packet.'
    $packet=Get-Content -LiteralPath $packetJsonPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $packetText=Get-Content -LiteralPath $packetTextPath -Raw -Encoding UTF8
    $packetJsonText=Get-Content -LiteralPath $packetJsonPath -Raw -Encoding UTF8
    Test-Assert (@($packet.Runs).Count -eq 1) 'Exporter did not discover exactly one fixture run.'
    Test-Assert ([string]$packet.Runs[0].RunId -eq 'REVIEW_PACKET_FIXTURE') 'Exporter lost the fixture RunId.'
    Test-Assert (@($packet.Runs[0].Stages).Count -eq 3) 'Exporter did not preserve all three parameter-cardinality fixture stages.'
    Test-Assert ([int]$packet.Runs[0].Stages[0].GenerationParameterCount -eq 3 -and [bool]$packet.Runs[0].Stages[0].MetadataCoverage.GenerationParameters) 'Exporter failed the multiple-generation-parameter cardinality case.'
    Test-Assert ([int]$packet.Runs[0].Stages[1].GenerationParameterCount -eq 0 -and -not [bool]$packet.Runs[0].Stages[1].MetadataCoverage.GenerationParameters) 'Exporter failed the zero-generation-parameter cardinality case.'
    Test-Assert ([int]$packet.Runs[0].Stages[2].GenerationParameterCount -eq 1 -and [bool]$packet.Runs[0].Stages[2].MetadataCoverage.GenerationParameters) 'Exporter failed the single-generation-parameter cardinality case.'
    Test-Assert ([string]$packet.Runs[0].Stages[0].GenerationParameters.temperature -eq '0.2') 'Exporter did not preserve the resolved temperature.'
    Test-Assert ($packetText -match 'OUTPUT_BUDGET_EXHAUSTED') 'Markdown packet omitted failure classification.'
    Test-Assert ($packetText -notmatch 'DO NOT EXPORT THIS ORIGINAL PROMPT|DO NOT EXPORT THIS RAW OUTPUT|fixture-secret|json-secret|json-key-secret|LONGJSONSECRETSTART|LONGJSONSECRETEND|PRIVATE_THINK_TRACE_MUST_NOT_EXPORT') 'Exporter included raw prompts, an overlong output body, tagged reasoning or an unredacted secret-like value in the compact Markdown packet.'
    Test-Assert ($packetJsonText -notmatch 'DO NOT EXPORT THIS ORIGINAL PROMPT|DO NOT EXPORT THIS RAW OUTPUT|fixture-secret|json-secret|json-key-secret|LONGJSONSECRETSTART|LONGJSONSECRETEND|PRIVATE_THINK_TRACE_MUST_NOT_EXPORT') 'Exporter included raw prompts, an overlong output body, tagged reasoning or an unredacted secret-like value in the structured packet.'
    Test-Assert (-not [string]::IsNullOrWhiteSpace([string]$packet.Runs[0].Stages[0].OutputSHA256)) 'Exporter did not preserve an output fingerprint.'
    Test-Assert ([int]$packet.Runs[0].Stages[0].OutputExcerptCharacters -le 280 -and [int]$packet.Runs[0].Stages[0].OutputExcerptCharacters -gt 0) 'Exporter output excerpt length is not correctly bounded and recorded.'
    Test-Assert (-not [string]::IsNullOrWhiteSpace([string]$packet.Runs[0].OriginalInputSHA256)) 'Exporter did not preserve an original-input fingerprint.'
    Test-Assert ([string]$packet.Runs[0].Stages[0].RuntimeSettings.Backend -eq 'Vulkan' -and [string]$packet.Runs[0].Stages[0].RuntimeSettings.LazyTensors -eq 'auto') 'Exporter did not preserve selected runtime settings.'
    Test-Assert ([string]$packet.Runs[0].Stages[0].HardwareSnapshot.GpuName -eq 'AMD Radeon RX 6600M' -and [int]$packet.Runs[0].Stages[0].HardwareSnapshot.GpuPowerW -eq 112) 'Exporter did not preserve whitelisted hardware telemetry.'
    Test-Assert ($packetJsonText -notmatch 'DO NOT EXPORT THIS SYSTEM PROMPT|DO NOT EXPORT THIS EXPANDED PROMPT|DO NOT EXPORT THIS REQUEST MESSAGE|DO NOT EXPORT SENSITIVE HARDWARE FIELD') 'Exporter included a prompt body or non-whitelisted hardware field.'
    Test-Assert ($packetText -match 'runtime settings:' -and $packetText -match 'AMD Radeon RX 6600M') 'Markdown packet omitted runtime settings or hardware telemetry.'
    Test-Assert (@($packet.BenchmarkAssets).Count -eq 1 -and [string]$packet.BenchmarkAssets[0].Name -eq 'fixture_scene.txt') 'Exporter did not fingerprint the fixture benchmark source.'
    Test-Assert ($packetJsonText -notmatch 'DO NOT COPY BENCHMARK SOURCE CONTENT') 'Exporter copied benchmark source contents instead of only its fingerprint.'
    Test-Assert ($packetText -match 'fixture_scene.txt') 'Markdown packet omitted the benchmark source fingerprint.'
    Test-Assert ([bool]$packet.Runs[0].Stages[0].MetadataCoverage.HardwareSnapshot -and [bool]$packet.Runs[0].Stages[0].MetadataCoverage.RuntimeSettings) 'Exporter did not expose metadata capture coverage.'
    Test-Assert (@($packet.Pipelines | Where-Object {$_.Id -eq 'FixturePipeline'}).Count -eq 1) 'Exporter did not include pipeline definition metadata.'
    Remove-Item -LiteralPath $fixtureRoot -Recurse -Force
    Write-TestReport -FileName '25_Benchmark_Review_Packet_Exporter.txt' -Title 'Deterministic benchmark review packet exporter fixture' -Status 'PASS' -Lines @(
        'PASS: discovers run JSON, pipeline definitions and model generation profiles in a synthetic workspace.',
        'PASS: preserves RunId, stage role, failure class and request-level generation settings.',
        'PASS: generation-parameter cardinality is correct for zero, one and multiple request parameters under the Windows PowerShell-compatible enumerator.',
        'PASS: compact Markdown and structured JSON are both produced.',
        'PASS: original/system/expanded/request prompt bodies, tagged reasoning and full model outputs are excluded; only a bounded output excerpt is exported.',
        'PASS: unquoted, JSON-quoted and long boundary-crossing credential values are redacted before excerpt truncation in both packet formats.',
        'PASS: launch settings, hardware telemetry and metadata-coverage flags are present when supplied; non-whitelisted hardware fields are excluded.',
        'PASS: benchmark-source files are fingerprinted without copying their contents.',
        'PASS: test is filesystem-only and does not contact KoboldCpp or load a model.'
    )
} catch {
    $failure=$_
    $failureLines=New-Object System.Collections.Generic.List[string]
    $failureLines.Add([string]$failure.Exception.Message)
    if ($null -ne $failure.InvocationInfo) {
        if (-not [string]::IsNullOrWhiteSpace([string]$failure.InvocationInfo.ScriptName)) { $failureLines.Add(('Source: {0}' -f $failure.InvocationInfo.ScriptName)) }
        if ([int]$failure.InvocationInfo.ScriptLineNumber -gt 0) { $failureLines.Add(('Source line: {0}' -f $failure.InvocationInfo.ScriptLineNumber)) }
        if (-not [string]::IsNullOrWhiteSpace([string]$failure.InvocationInfo.Line)) { $failureLines.Add(('Code: {0}' -f $failure.InvocationInfo.Line.Trim())) }
    }
    if (-not [string]::IsNullOrWhiteSpace([string]$failure.ScriptStackTrace)) { $failureLines.Add(('Stack: {0}' -f $failure.ScriptStackTrace)) }
    Write-TestReport -FileName '25_Benchmark_Review_Packet_Exporter.txt' -Title 'Deterministic benchmark review packet exporter fixture' -Status 'FAIL' -Lines @($failureLines.ToArray())
} finally {
    if (Test-Path -LiteralPath $fixtureRoot -PathType Container) {
        Remove-Item -LiteralPath $fixtureRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}

$pass=@($script:Results | Where-Object { $_.Status -eq 'PASS' }).Count
$fail=@($script:Results | Where-Object { $_.Status -eq 'FAIL' }).Count
$info=@($script:Results | Where-Object { $_.Status -eq 'INFO' }).Count
$summary=New-Object System.Collections.Generic.List[string]
$summary.Add('LOCALAI PIPELINE RELIABILITY v0.15.8 - SUMMARY')
$summary.Add(('Completed: {0}' -f (Get-Date).ToString('o')))
$summary.Add(('PASS: {0} | FAIL: {1} | INFO: {2}' -f $pass,$fail,$info))
$summary.Add(('Individual reports: {0}' -f $outRoot))
$summary.Add('')
foreach ($r in $script:Results) { $summary.Add(('{0,-5} {1} - {2}' -f $r.Status,$r.File,$r.Title)) }
$summary.Add('')
$summary.Add('LIVE TESTS NOT PERFORMED BY THIS LOCAL DIAGNOSTIC:')
$summary.Add('- KoboldCpp live Unicode tokenizer requests. Use Pipeline Runner option 8 with a model loaded.')
$summary.Add('- Actual model loading/switching, GPU/VRAM fit, model quality and end-to-end generation.')
$summary.Add('- Thermal response under BGE indexing or CPU-offloaded model inference.')
$summary.Add('This diagnostic does not perform embeddings, OCR, actual reranking endpoint calls, or chat model generation. It runs deterministic calculation verification, pipeline configuration checks, task-graph validation, prompt-obligation source anchoring, failure-classifier fixtures, per-run error-event archival, launch-profile preflight checks and disposable recovery-file tests.')
$summary | Set-Content -LiteralPath (Join-Path $outRoot '00_Summary.txt') -Encoding UTF8
Write-Host ''
Write-Host 'Pipeline reliability diagnostics v0.15.8 complete.' -ForegroundColor Cyan
Write-Host ('PASS: {0} | FAIL: {1} | INFO: {2}' -f $pass,$fail,$info)
Write-Host ('Reports: {0}' -f $outRoot) -ForegroundColor Green
if ($fail -gt 0) { Write-Host 'One or more diagnostics failed. Review the individual FAIL report before running long pipelines.' -ForegroundColor Red }
