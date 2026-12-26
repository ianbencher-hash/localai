# LocalAI Pipeline Engine v0.10.0
# Windows PowerShell 5.1 compatible. Serial execution; stage-specific model switching uses Runtime Manager.
function Get-LocalAIJsonFile {
    param([Parameter(Mandatory=$true)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw ('Required JSON file not found: {0}' -f $Path) }
    try { return (Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json) }
    catch { throw ('Invalid JSON in {0}: {1}' -f $Path, $_.Exception.Message) }
}
function Get-LocalAIActiveModel {
    param([Parameter(Mandatory=$true)][string]$BaseUrl)
    $uri=$BaseUrl.TrimEnd('/')+'/models'
    try { $result=Invoke-RestMethod -Uri $uri -Method Get -TimeoutSec 15 }
    catch { throw ('Cannot query KoboldCpp at {0}. Start the model server first. Details: {1}' -f $uri,$_.Exception.Message) }
    if ($null -eq $result.data -or @($result.data).Count -eq 0) { throw ('KoboldCpp returned no models at {0}.' -f $uri) }
    $modelId=[string]$result.data[0].id
    if ([string]::IsNullOrWhiteSpace($modelId)) { throw 'KoboldCpp returned a model entry without an id.' }
    return $modelId
}
function Get-LocalAIActiveModelContext {
    param([Parameter(Mandatory=$true)][string]$WorkspaceRoot,[Parameter(Mandatory=$true)][string]$BaseUrl,[Parameter(Mandatory=$true)][int]$Port)
    $modelId=Get-LocalAIActiveModel -BaseUrl $BaseUrl
    $statePath=Join-Path $WorkspaceRoot ('Launcher\State\koboldcpp-port-{0}.json' -f $Port)
    if (-not (Test-Path -LiteralPath $statePath -PathType Leaf)) {
        throw ('Cannot safely identify the GGUF behind API model id "{0}". Launch the model through LocalAI > KoboldCpp so the launcher records its exact model file. No generation settings were applied.' -f $modelId)
    }
    $state=Get-LocalAIJsonFile -Path $statePath
    if (-not $state.ModelFile -or [string]::IsNullOrWhiteSpace([string]$state.ModelFile)) { throw 'KoboldCpp state file has no ModelFile. Restart the model through the LocalAI KoboldCpp module.' }
    if ($state.Port -and [int]$state.Port -ne $Port) { throw 'KoboldCpp state file port does not match the configured API port.' }
    if ($state.ProcessId) {
        $proc=Get-Process -Id ([int]$state.ProcessId) -ErrorAction SilentlyContinue
        if (-not $proc) { throw 'The process recorded for the active KoboldCpp model is no longer running. Restart it through LocalAI.' }
    }
    return [pscustomobject]@{ ModelId=$modelId; ModelFile=[string]$state.ModelFile; StatePath=$statePath; ProcessId=[int]$state.ProcessId; Port=$Port }
}
function Get-LocalAIModelProfileDefinitionById {
    param([Parameter(Mandatory=$true)][string]$WorkspaceRoot,[Parameter(Mandatory=$true)][string]$ProfileId)
    $root=Join-Path $WorkspaceRoot 'Config\GenerationProfiles\KoboldCpp'
    if (-not (Test-Path -LiteralPath $root -PathType Container)) { throw ('Model generation profile folder not found: {0}' -f $root) }
    $profileHits=New-Object System.Collections.ArrayList
    foreach ($file in @(Get-ChildItem -LiteralPath $root -Filter '*.json' -File | Sort-Object Name)) {
        $candidate=Get-LocalAIJsonFile -Path $file.FullName
        if ([string]::Equals([string]$candidate.Id,$ProfileId,[System.StringComparison]::OrdinalIgnoreCase)) {
            [void]$profileHits.Add([pscustomobject]@{Profile=$candidate;Path=$file.FullName})
        }
    }
    if (($profileHits).Count -eq 0) { throw ('No generation profile has Id "{0}".' -f $ProfileId) }
    if (($profileHits).Count -gt 1) { throw ('More than one generation profile has Id "{0}". Profile IDs must be unique.' -f $ProfileId) }
    return $profileHits[0]
}
function Resolve-LocalAIModelFileForProfile {
    param([Parameter(Mandatory=$true)][string]$WorkspaceRoot,[Parameter(Mandatory=$true)]$ProfileDefinition)
    $profile=$ProfileDefinition.Profile
    if (-not [string]::IsNullOrWhiteSpace([string]$profile.ModelFile)) { return [string]$profile.ModelFile }
    $launcherConfigPath=Join-Path $WorkspaceRoot 'Config\Launcher.json'
    $launcherConfig=Get-LocalAIJsonFile -Path $launcherConfigPath
    $modelRootRelative='Models\GGUF'
    if ($launcherConfig.PSObject.Properties.Name -contains 'ModelRoot' -and -not [string]::IsNullOrWhiteSpace([string]$launcherConfig.ModelRoot)) { $modelRootRelative=[string]$launcherConfig.ModelRoot }
    $modelRoot=[System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot $modelRootRelative))
    if (-not (Test-Path -LiteralPath $modelRoot -PathType Container)) { throw ('Configured model directory not found: {0}' -f $modelRoot) }
    $patterns=@($profile.ModelFilePatterns | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
    if ((@($patterns)).Count -eq 0) { throw ('Profile {0} has no ModelFile or ModelFilePatterns for automatic model-file resolution.' -f $profile.Id) }
    $ggufMatches=New-Object System.Collections.ArrayList
    foreach ($file in @(Get-ChildItem -LiteralPath $modelRoot -Filter '*.gguf' -File -Recurse | Sort-Object FullName)) {
        foreach ($pattern in $patterns) {
            if ($file.Name -like [string]$pattern) { [void]$ggufMatches.Add($file); break }
        }
    }
    if ($ggufMatches.Count -eq 0) { throw ('No GGUF file in {0} matches profile {1} patterns: {2}' -f $modelRoot,$profile.Id,($patterns -join '; ')) }
    if ($ggufMatches.Count -gt 1) {
        $found=@($ggufMatches | ForEach-Object { $_.FullName }) -join [Environment]::NewLine
        throw ('Profile {0} matched more than one GGUF. Set an exact ModelFile in its generation profile or in the pipeline stage:`n{1}' -f $profile.Id,$found)
    }
    $workspaceFull=[System.IO.Path]::GetFullPath($WorkspaceRoot).TrimEnd('\')+'\'
    $full=[System.IO.Path]::GetFullPath($ggufMatches[0].FullName)
    if (-not $full.StartsWith($workspaceFull,[System.StringComparison]::OrdinalIgnoreCase)) { throw 'Resolved GGUF path unexpectedly falls outside the LocalAI workspace.' }
    return $full.Substring($workspaceFull.Length).Replace('/','\')
}
function Get-LocalAIModelGenerationProfile {
    param([Parameter(Mandatory=$true)][string]$WorkspaceRoot,[Parameter(Mandatory=$true)]$ModelContext)
    $root=Join-Path $WorkspaceRoot 'Config\GenerationProfiles\KoboldCpp'
    if (-not (Test-Path -LiteralPath $root -PathType Container)) { throw ('Model-specific generation profile folder not found: {0}' -f $root) }
    $exact=@(); $candidateMatches=@()
    foreach ($file in @(Get-ChildItem -LiteralPath $root -Filter '*.json' -File | Sort-Object Name)) {
        $p=Get-LocalAIJsonFile -Path $file.FullName
        if ($p.ModelFile -and [string]::Equals([string]$p.ModelFile,[string]$ModelContext.ModelFile,[System.StringComparison]::OrdinalIgnoreCase)) { $exact+= [pscustomobject]@{Profile=$p;Path=$file.FullName}; continue }
        foreach ($wild in @($p.ModelFilePatterns)) { if (-not [string]::IsNullOrWhiteSpace([string]$wild) -and ([string]$ModelContext.ModelFile -like [string]$wild)) { $candidateMatches+= [pscustomobject]@{Profile=$p;Path=$file.FullName}; break } }
    }
    if ((@($exact)).Count -gt 0) { $candidateMatches=$exact }
    if ((@($candidateMatches)).Count -eq 0) { throw ('No generation profile matches active model file: {0}. Create a model-specific profile; the runner will not use global defaults.' -f $ModelContext.ModelFile) }
    if ((@($candidateMatches)).Count -gt 1) { throw ('More than one generation profile matches {0}. Make ModelFile/ModelFilePatterns unique.' -f $ModelContext.ModelFile) }
    $profile=$candidateMatches[0].Profile
    if (-not $profile.ReadyForGeneration) { throw ('The profile for {0} is not ready for generation. Reason: {1}' -f $profile.Name,$profile.ProfileNotes) }
    if (@($profile.Presets).Count -ne 4) { throw ('Profile {0} must define exactly four conceptual presets.' -f $profile.Name) }
    return [pscustomobject]@{ Profile=$profile; Path=$candidateMatches[0].Path }
}
function Get-LocalAIPreset {
    param([Parameter(Mandatory=$true)]$ModelProfile,[Parameter(Mandatory=$true)][string]$PresetId)
    $match=@($ModelProfile.Presets | Where-Object { ([string]$_.Id -ieq $PresetId) -or ([string]$_.Name -ieq $PresetId) } | Select-Object -First 1)
    if ((@($match)).Count -eq 0) { throw ('Preset {0} is not defined for model profile {1}.' -f $PresetId,$ModelProfile.Name) }
    $preset=$match[0]
    if ([string]$preset.Status -eq 'NotConfigured') { throw ('Preset {0} for {1} is not configured: {2}' -f $preset.Name,$ModelProfile.Name,$preset.Notes) }
    if ($null -eq $preset.Parameters) { throw ('Preset {0} has no Parameters object.' -f $preset.Id) }
    $allowed=@('temperature','top_p','top_k','min_p','rep_pen','rep_pen_range','presence_penalty','frequency_penalty')
    foreach ($prop in $preset.Parameters.PSObject.Properties) {
        if ($allowed -notcontains $prop.Name) { throw ('Unsupported sampler field "{0}" in {1}/{2}.' -f $prop.Name,$ModelProfile.Id,$preset.Id) }
        $v=[double]$prop.Value
        switch ($prop.Name) {
            'temperature' { if ($v -lt 0 -or $v -gt 2) { throw 'Temperature must be between 0 and 2.' } }
            'top_p' { if ($v -le 0 -or $v -gt 1) { throw 'top_p must be greater than 0 and at most 1.' } }
            'top_k' { if ($v -lt 0) { throw 'top_k cannot be negative.' } }
            'min_p' { if ($v -lt 0 -or $v -gt 1) { throw 'min_p must be between 0 and 1.' } }
            'rep_pen' { if ($v -le 0) { throw 'rep_pen must be greater than zero.' } }
            'rep_pen_range' { if ($v -lt 0) { throw 'rep_pen_range cannot be negative.' } }
            'presence_penalty' { if ($v -lt -2 -or $v -gt 2) { throw 'presence_penalty must be between -2 and 2.' } }
            'frequency_penalty' { if ($v -lt -2 -or $v -gt 2) { throw 'frequency_penalty must be between -2 and 2.' } }
        }
    }
    if ((@($preset.Parameters.PSObject.Properties)).Count -eq 0) { throw ('Preset {0} has no sampler values configured.' -f $preset.Id) }
    return $preset
}
function Invoke-LocalAIChatCompletion {
    param([Parameter(Mandatory=$true)][string]$BaseUrl,[Parameter(Mandatory=$true)][string]$ModelId,[Parameter(Mandatory=$true)][string]$SystemPrompt,[Parameter(Mandatory=$true)][string]$UserPrompt,[Parameter(Mandatory=$true)]$Preset,[Parameter(Mandatory=$true)]$ModelProfile,[int]$MaxTokens=768,[int]$TimeoutSeconds=3600,[string]$ApiKey='', [int]$SafetyMarginTokens=192,[int]$MinimumOutputTokens=192,[switch]$RequireFullOutputBudget)
    if ($MaxTokens -lt 1 -or $MaxTokens -gt 32768) { throw 'MaxTokens must be between 1 and 32768.' }
    if ([string]::IsNullOrWhiteSpace($UserPrompt)) { throw 'The user prompt cannot be empty.' }
    $messages=@()
    if ([string]$ModelProfile.SystemPromptPolicy -eq 'UserMessageOnly') {
        $combined=([string]$SystemPrompt + "`n`n" + [string]$UserPrompt).Trim()
        $messages=@(@{role='user';content=$combined})
    } else {
        $messages=@(@{role='system';content=$SystemPrompt},@{role='user';content=$UserPrompt})
    }
    $contextLimit=Get-LocalAIKoboldContextLimit -BaseUrl $BaseUrl
    $promptTokens=Get-LocalAIKoboldMessageTokenCount -BaseUrl $BaseUrl -Messages $messages
    $budgetPlan=Get-LocalAIOutputBudgetPlan -ContextLimitTokens $contextLimit -PromptTokens $promptTokens -SafetyMarginTokens $SafetyMarginTokens -RequestedMaxTokens $MaxTokens -MinimumOutputTokens $MinimumOutputTokens
    $availableOutput=[int]$budgetPlan.AvailableOutputTokens
    $appliedMaxTokens=[int]$budgetPlan.AppliedMaxTokens
    if ($RequireFullOutputBudget -and $appliedMaxTokens -lt $MaxTokens) {
        $strictError=[System.InvalidOperationException]::new(('Strict benchmark budget rejected before dispatch: prompt={0}; requested output={1}; available output={2}; context={3}; safety margin={4}. No generation request was sent.' -f $promptTokens,$MaxTokens,$availableOutput,$contextLimit,$SafetyMarginTokens))
        $strictError.Data['StrictBudgetPreflight']=[pscustomobject]@{PromptTokens=$promptTokens;RequestedMaxTokens=$MaxTokens;AvailableOutputTokens=$availableOutput;AppliedMaxTokens=$appliedMaxTokens;ContextLimitTokens=$contextLimit;SafetyMarginTokens=$SafetyMarginTokens;GenerationDispatched=$false}
        throw $strictError
    }
    if ($appliedMaxTokens -lt $MaxTokens) {
        Write-Host ('Context manager reduced output budget from {0} to {1} tokens (prompt {2}/{3}; safety margin {4}).' -f $MaxTokens,$appliedMaxTokens,$promptTokens,$contextLimit,$SafetyMarginTokens) -ForegroundColor Yellow
    }
    $body=[ordered]@{model=$ModelId;messages=$messages;max_tokens=[int]$appliedMaxTokens;stream=$false}
    foreach ($prop in $Preset.Parameters.PSObject.Properties) { $body[$prop.Name]=$prop.Value }
    $json=$body | ConvertTo-Json -Depth 30 -Compress
    $jsonBytes=ConvertTo-LocalAIUtf8JsonBytes -Json $json
    $headers=@{}; if (-not [string]::IsNullOrWhiteSpace($ApiKey)) { $headers['Authorization']='Bearer '+$ApiKey }
    $uri=$BaseUrl.TrimEnd('/')+'/chat/completions'
    try {
        if ((@($headers.Keys)).Count -gt 0) { $response=Invoke-RestMethod -Uri $uri -Method Post -Headers $headers -ContentType 'application/json; charset=utf-8' -Body $jsonBytes -TimeoutSec $TimeoutSeconds }
        else { $response=Invoke-RestMethod -Uri $uri -Method Post -ContentType 'application/json; charset=utf-8' -Body $jsonBytes -TimeoutSec $TimeoutSeconds }
    } catch {
        $details=Get-LocalAIHttpFailureDetails -Exception $_.Exception
        $message='Chat completion request failed at {0}: {1}' -f $uri,$_.Exception.Message
        if (-not [string]::IsNullOrWhiteSpace([string]$details.Status)) { $message += ' (HTTP '+$details.Status+')' }
        if (-not [string]::IsNullOrWhiteSpace([string]$details.Body)) { $message += ' Response body: '+$details.Body }
        $wrapped=[System.Exception]::new($message,$_.Exception)
        $wrapped.Data['Request']=$body; $wrapped.Data['RequestJson']=$json; $wrapped.Data['HttpStatus']=$details.Status; $wrapped.Data['ResponseBody']=$details.Body; $wrapped.Data['PromptTokens']=$promptTokens; $wrapped.Data['ContextLimitTokens']=$contextLimit; $wrapped.Data['SafetyMarginTokens']=$SafetyMarginTokens; $wrapped.Data['RequestedMaxTokens']=$MaxTokens; $wrapped.Data['AppliedMaxTokens']=$appliedMaxTokens
        throw $wrapped
    }
    if ($null -eq $response.choices -or (@($response.choices)).Count -eq 0) { throw 'KoboldCpp returned no completion choices.' }
    $choice=$response.choices[0]
    $message=$choice.message
    $content=[string]$message.content
    $reasoning=''; $reasoningSource=''
    if ($null -ne $message) {
        foreach ($fieldName in @('reasoning_content','reasoning','thinking')) {
            if ($message.PSObject.Properties.Name -contains $fieldName) {
                $candidate=[string]$message.$fieldName
                if (-not [string]::IsNullOrWhiteSpace($candidate)) { $reasoning=$candidate; $reasoningSource='API message '+$fieldName+' field'; break }
            }
        }
    }
    if ([string]::IsNullOrWhiteSpace($reasoning)) {
        $thinkMatch=[regex]::Match($content,'(?is)<think>(.*?)</think>')
        if ($thinkMatch.Success) {
            $reasoning=$thinkMatch.Groups[1].Value.Trim()
            $content=($content.Remove($thinkMatch.Index,$thinkMatch.Length)).Trim()
            $reasoningSource='Extracted closed <think> block from message content'
        } else {
            $openThink=[regex]::Match($content,'(?is)<think>(.*)$')
            if ($openThink.Success -and [string]$choice.finish_reason -eq 'length') {
                $reasoning=$openThink.Groups[1].Value.Trim(); $content=''
                $reasoningSource='Extracted unclosed <think> block; generation ended at token limit'
            }
        }
    }
    $finishReason=[string]$choice.finish_reason
    $completionTokens=0
    try { $completionTokens=[int]$response.usage.completion_tokens } catch { }
    $wasTruncated=($finishReason -eq 'length' -or ($completionTokens -gt 0 -and $completionTokens -ge $appliedMaxTokens))
    if ([string]::IsNullOrWhiteSpace($content) -and -not $wasTruncated) { throw 'KoboldCpp returned an empty assistant message. Check model console and model-specific sampler settings.' }
    return [pscustomobject]@{
        Request=$body;Response=$response;Text=$content;ReasoningText=$reasoning;ReasoningSource=$reasoningSource;Model=$ModelId;PresetId=[string]$Preset.Id
        PromptTokens=[int]$promptTokens;ContextLimitTokens=[int]$contextLimit;SafetyMarginTokens=[int]$SafetyMarginTokens;RequestedMaxTokens=[int]$MaxTokens;AppliedMaxTokens=[int]$appliedMaxTokens;FinishReason=$finishReason;CompletionTokens=$completionTokens;WasTruncated=[bool]$wasTruncated;TokenCountMethod='KoboldCpp /api/extra/tokencount with OpenAI chat messages; UTF-8 bytes, no BOM'
    }
}


function Get-LocalAIUtf8TextDigest {
    param([AllowEmptyString()][string]$Text)
    $bytes=[System.Text.Encoding]::UTF8.GetBytes($Text)
    $sha=[System.Security.Cryptography.SHA256]::Create()
    try {
        $digest=$sha.ComputeHash($bytes)
        $hash=([System.BitConverter]::ToString($digest)).Replace('-','').ToLowerInvariant()
    } finally { $sha.Dispose() }
    return [pscustomobject]@{Bytes=$bytes;ByteCount=[int]$bytes.Length;SHA256=$hash}
}
function Get-LocalAIReasoningTraceHandoff {
    param([Parameter(Mandatory=$true)]$Response)
    if($null -eq $Response){throw 'ReasoningTraceMissing: completion response is null.'}
    $choicesProperty=$Response.PSObject.Properties['choices']
    if($null -eq $choicesProperty){throw 'ReasoningTraceMissing: response has no choices collection.'}
    $choices=@($choicesProperty.Value)
    if($choices.Count -lt 1 -or $null -eq $choices[0]){throw 'ReasoningTraceMissing: response has no first choice.'}
    $messageProperty=$choices[0].PSObject.Properties['message']
    if($null -eq $messageProperty -or $null -eq $messageProperty.Value){throw 'ReasoningTraceMissing: first choice has no assistant message.'}
    $reasoningProperty=$messageProperty.Value.PSObject.Properties['reasoning_content']
    if($null -eq $reasoningProperty -or $null -eq $reasoningProperty.Value){throw 'ReasoningTraceMissing: API message.reasoning_content field is absent; no alternate field or assistant content fallback is permitted.'}
    $trace=[string]$reasoningProperty.Value
    if([string]::IsNullOrWhiteSpace($trace)){throw 'ReasoningTraceMissing: API message.reasoning_content field is empty; no alternate field or assistant content fallback is permitted.'}
    $digest=Get-LocalAIUtf8TextDigest -Text $trace
    return [pscustomobject]@{Text=$trace;Source='API message reasoning_content field';ByteCount=[int]$digest.ByteCount;SHA256=[string]$digest.SHA256;Bytes=$digest.Bytes}
}
function Update-LocalAIPipelineAttribution {
    param([Parameter(Mandatory=$true)]$RunRecord)
    $rows=New-Object System.Collections.ArrayList
    foreach($stage in @($RunRecord.Stages)){
        $stageId=[string](Get-LocalAIOptionalStageValue -InputObject $stage -Name 'Id' -Default '')
        $stageStatus=[string](Get-LocalAIOptionalStageValue -InputObject $stage -Name 'Status' -Default 'NotStarted')
        $technical=[string](Get-LocalAIOptionalStageValue -InputObject $stage -Name 'TechnicalStatus' -Default '')
        if([string]::IsNullOrWhiteSpace($technical) -or $technical -eq 'InProgress'){
            if($stageStatus -eq 'Completed'){$technical='PASS'}
            elseif($stageStatus -in @('Failed','Truncated')){$technical='FAIL'}
            elseif($stageStatus -eq 'CompletedWithWarnings'){$technical='WARN'}
            else{$technical='PENDING'}
        }
        $contract=[string](Get-LocalAIOptionalStageValue -InputObject $stage -Name 'ContractStatus' -Default '')
        if([string]::IsNullOrWhiteSpace($contract) -or $contract -eq 'NotEvaluated'){
            $validation=Get-LocalAIOptionalStageValue -InputObject $stage -Name 'OutputValidation' -Default $null
            if($null -ne $validation -and -not [string]::IsNullOrWhiteSpace([string]$validation.Status)){$contract=[string]$validation.Status}
            else{$contract='NOT_CONFIGURED'}
        }
        $handoffSource=[string](Get-LocalAIOptionalStageValue -InputObject $stage -Name 'EffectiveHandoffSource' -Default '')
        $handoffHash=[string](Get-LocalAIOptionalStageValue -InputObject $stage -Name 'EffectiveHandoffSHA256' -Default '')
        $handoffBytes=Get-LocalAIOptionalStageValue -InputObject $stage -Name 'EffectiveHandoffByteCount' -Default $null
        $coverage='NoHandoffRecorded'
        if($handoffSource -eq 'API message reasoning_content field'){$coverage='ReasoningContentOnly'}
        elseif(-not [string]::IsNullOrWhiteSpace($handoffSource)){$coverage='AssistantContent'}
        [void]$rows.Add([pscustomobject]@{
            StageId=$stageId;StageRole=[string](Get-LocalAIOptionalStageValue -InputObject $stage -Name 'StageRole' -Default '')
            Model=[string](Get-LocalAIOptionalStageValue -InputObject $stage -Name 'Model' -Default '')
            StageStatus=$stageStatus;TechnicalStatus=$technical;ContractStatus=$contract
            SemanticStatus=[string](Get-LocalAIOptionalStageValue -InputObject $stage -Name 'SemanticStatus' -Default 'PENDING_HUMAN_REVIEW')
            ReasoningSource=[string](Get-LocalAIOptionalStageValue -InputObject $stage -Name 'ReasoningSource' -Default '')
            ReasoningSourceSHA256=[string](Get-LocalAIOptionalStageValue -InputObject $stage -Name 'ReasoningSourceSHA256' -Default '')
            ReasoningByteCount=(Get-LocalAIOptionalStageValue -InputObject $stage -Name 'ReasoningByteCount' -Default $null)
            HandoffSource=$handoffSource;HandoffCoverage=$coverage;HandoffSHA256=$handoffHash;HandoffByteCount=$handoffBytes
        })
    }
    $RunRecord.StageAttribution=@($rows.ToArray())
    $finalId=[string](Get-LocalAIOptionalStageValue -InputObject $RunRecord -Name 'FinalOutputStageId' -Default '')
    $finalRow=@($RunRecord.StageAttribution|Where-Object {$_.StageId -eq $finalId}|Select-Object -First 1)
    if($finalRow.Count -eq 1){$RunRecord.FinalDeterministicStatus=[string]$finalRow[0].ContractStatus}else{$RunRecord.FinalDeterministicStatus='NOT_AVAILABLE'}
    $RunRecord.FinalSemanticStatus='PENDING_HUMAN_REVIEW'
    $failedRows=@($RunRecord.StageAttribution|Where-Object {$_.TechnicalStatus -eq 'FAIL'})
    if([string]$RunRecord.Status -eq 'Failed'){
        $RunRecord.EndToEndStatus='FAILED'
        $RunRecord.EndToEndFailureStageId=[string](Get-LocalAIOptionalStageValue -InputObject $RunRecord -Name 'LastAttemptedStage' -Default '')
    } elseif([string]$RunRecord.Status -eq 'Completed'){
        if($failedRows.Count -gt 0 -or @($RunRecord.StageAttribution|Where-Object {$_.ContractStatus -eq 'FAIL'}).Count -gt 0){$RunRecord.EndToEndStatus='COMPLETED_WITH_WARNINGS'}
        else{$RunRecord.EndToEndStatus='COMPLETED_PENDING_SEMANTIC_REVIEW'}
        $RunRecord.EndToEndFailureStageId=''
    } else {$RunRecord.EndToEndStatus='IN_PROGRESS';$RunRecord.EndToEndFailureStageId=''}
    $RunRecord.EndToEndAttribution=[pscustomobject]@{
        StageCount=[int]$RunRecord.StageAttribution.Count
        TechnicalPassCount=@($RunRecord.StageAttribution|Where-Object {$_.TechnicalStatus -eq 'PASS'}).Count
        TechnicalFailureCount=@($RunRecord.StageAttribution|Where-Object {$_.TechnicalStatus -eq 'FAIL'}).Count
        ContractPassCount=@($RunRecord.StageAttribution|Where-Object {$_.ContractStatus -eq 'PASS'}).Count
        ContractFailureCount=@($RunRecord.StageAttribution|Where-Object {$_.ContractStatus -eq 'FAIL'}).Count
        SemanticPendingCount=@($RunRecord.StageAttribution|Where-Object {$_.SemanticStatus -eq 'PENDING_HUMAN_REVIEW'}).Count
        FinalDeterministicStatus=[string]$RunRecord.FinalDeterministicStatus;FinalSemanticStatus=[string]$RunRecord.FinalSemanticStatus
        OverallStatus=[string]$RunRecord.EndToEndStatus;FailureStageId=[string]$RunRecord.EndToEndFailureStageId
    }
    return $RunRecord.EndToEndAttribution
}

function Save-LocalAIRun {
    param([Parameter(Mandatory=$true)][string]$WorkspaceRoot,[Parameter(Mandatory=$true)]$RunRecord)
    $runRoot=Join-Path $WorkspaceRoot 'Logs\Pipelines'
    if (-not (Test-Path -LiteralPath $runRoot -PathType Container)) { New-Item -ItemType Directory -Path $runRoot -Force | Out-Null }
    $runId=[string]$RunRecord.RunId; if ([string]::IsNullOrWhiteSpace($runId)) { $runId=Get-Date -Format 'yyyyMMdd_HHmmss_fff' }
    $safeName=([string]$RunRecord.Name -replace '[^A-Za-z0-9_-]','_'); $base=Join-Path $runRoot ('{0}_{1}' -f $runId,$safeName)
    $RunRecord | ConvertTo-Json -Depth 50 | Set-Content -LiteralPath ($base+'.json') -Encoding UTF8
    $lines=New-Object System.Collections.Generic.List[string]; $lines.Add(('Run: {0}' -f $RunRecord.Name)); $lines.Add(('Started: {0}' -f $RunRecord.StartedAt)); $lines.Add(('Model: {0}' -f $RunRecord.Model)); $lines.Add(('Model profile: {0}' -f $RunRecord.ModelProfile)); $lines.Add('')
    foreach ($stage in $RunRecord.Stages) {
        $stageId=''; $stageName=''; $stagePreset=''
        if ($stage.PSObject.Properties.Name -contains 'Id') { $stageId=[string]$stage.Id }
        if ($stage.PSObject.Properties.Name -contains 'Name') { $stageName=[string]$stage.Name }
        if ($stage.PSObject.Properties.Name -contains 'Preset') { $stagePreset=[string]$stage.Preset }
        $lines.Add(('===== {0} | {1} | {2} =====' -f $stageId,$stageName,$stagePreset))
        if (($stage.PSObject.Properties.Name -contains 'ModelFile') -and $stage.ModelFile) { $lines.Add(('Model file: {0}' -f $stage.ModelFile)) }
        if (($stage.PSObject.Properties.Name -contains 'ModelProfile') -and $stage.ModelProfile) { $lines.Add(('Model profile: {0}' -f $stage.ModelProfile)) }
        if (($stage.PSObject.Properties.Name -contains 'Reasoning') -and -not [string]::IsNullOrWhiteSpace([string]$stage.Reasoning)) { $lines.Add('----- SEPARATE REASONING FIELD -----'); $lines.Add([string]$stage.Reasoning); $lines.Add('') }
        if ($stage.PSObject.Properties.Name -contains 'Output') { $lines.Add([string]$stage.Output) }
        $lines.Add('')
    }
    $lines | Set-Content -LiteralPath ($base+'.txt') -Encoding UTF8
    return [pscustomobject]@{JsonPath=($base+'.json');TextPath=($base+'.txt')}
}
function Get-LocalAIApiRoot {
    param([Parameter(Mandatory=$true)][string]$BaseUrl)
    return ($BaseUrl.TrimEnd('/') -replace '/v1$','')
}

function ConvertTo-LocalAIUtf8JsonBytes {
    param([Parameter(Mandatory=$true)][string]$Json)
    # GetBytes emits UTF-8 without a BOM. Passing byte[] prevents Windows PowerShell 5.1
    # from re-encoding non-ASCII JSON using the active legacy Windows code page.
    return ,([System.Text.Encoding]::UTF8.GetBytes($Json))
}
function Get-LocalAIKoboldContextLimit {
    param([Parameter(Mandatory=$true)][string]$BaseUrl)
    $root=Get-LocalAIApiRoot -BaseUrl $BaseUrl
    foreach ($path in @('/api/extra/true_max_context_length','/api/v1/config/max_context_length')) {
        try {
            $r=Invoke-RestMethod -Uri ($root+$path) -Method Get -TimeoutSec 15
            $value=$null
            if ($r -is [ValueType]) { $value=[int]$r }
            elseif ($null -ne $r -and $r.PSObject.Properties.Name -contains 'value') { $value=[int]$r.value }
            elseif ($null -ne $r -and $r.PSObject.Properties.Name -contains 'result') { $value=[int]$r.result }
            if ($null -ne $value -and $value -gt 0) { return [int]$value }
        } catch { }
    }
    throw 'Could not determine the active KoboldCpp context length from /api/extra/true_max_context_length or /api/v1/config/max_context_length. No generation request was sent.'
}
function Get-LocalAIKoboldTextTokenization {
    param([Parameter(Mandatory=$true)][string]$BaseUrl,[Parameter(Mandatory=$true)][string]$Text)
    $root=Get-LocalAIApiRoot -BaseUrl $BaseUrl
    $body=@{prompt=$Text} | ConvertTo-Json -Depth 10 -Compress
    $bodyBytes=ConvertTo-LocalAIUtf8JsonBytes -Json $body
    try { $r=Invoke-RestMethod -Uri ($root+'/api/extra/tokencount') -Method Post -ContentType 'application/json; charset=utf-8' -Body $bodyBytes -TimeoutSec 60 }
    catch {
        $details=Get-LocalAIHttpFailureDetails -Exception $_.Exception
        $message='KoboldCpp tokenizer request failed: {0}' -f $_.Exception.Message
        if ($details.Status) { $message += ' (HTTP '+$details.Status+')' }
        if ($details.Body) { $message += ' Response body: '+$details.Body }
        throw $message
    }
    $count=$null
    if ($null -ne $r -and $r.PSObject.Properties.Name -contains 'value') { $count=[int]$r.value }
    elseif ($null -ne $r -and $r.PSObject.Properties.Name -contains 'count') { $count=[int]$r.count }
    if ($null -eq $count) { throw 'KoboldCpp token-count endpoint returned no usable count.' }
    $ids=@()
    if ($null -ne $r -and $r.PSObject.Properties.Name -contains 'ids') { $ids=@($r.ids) }
    return [pscustomobject]@{Count=[int]$count;Ids=$ids}
}
function Get-LocalAIKoboldTextTokenCount {
    param([Parameter(Mandatory=$true)][string]$BaseUrl,[Parameter(Mandatory=$true)][string]$Text)
    $tokenization=Get-LocalAIKoboldTextTokenization -BaseUrl $BaseUrl -Text $Text
    return [int]$tokenization.Count
}
function Get-LocalAIKoboldMessageTokenCount {
    param([Parameter(Mandatory=$true)][string]$BaseUrl,[Parameter(Mandatory=$true)][object[]]$Messages)
    $root=Get-LocalAIApiRoot -BaseUrl $BaseUrl
    $body=@{messages=@($Messages)} | ConvertTo-Json -Depth 30 -Compress
    $bodyBytes=ConvertTo-LocalAIUtf8JsonBytes -Json $body
    try { $r=Invoke-RestMethod -Uri ($root+'/api/extra/tokencount') -Method Post -ContentType 'application/json; charset=utf-8' -Body $bodyBytes -TimeoutSec 60 }
    catch {
        $details=Get-LocalAIHttpFailureDetails -Exception $_.Exception
        $message='KoboldCpp message-tokenizer request failed: {0}' -f $_.Exception.Message
        if ($details.Status) { $message += ' (HTTP '+$details.Status+')' }
        if ($details.Body) { $message += ' Response body: '+$details.Body }
        throw $message
    }
    if ($null -ne $r -and $r.PSObject.Properties.Name -contains 'value') { return [int]$r.value }
    if ($null -ne $r -and $r.PSObject.Properties.Name -contains 'count') { return [int]$r.count }
    throw 'KoboldCpp message-tokenizer endpoint returned no usable count.'
}
function Limit-LocalAITextToTokens {
    param([Parameter(Mandatory=$true)][string]$BaseUrl,[Parameter(Mandatory=$true)][string]$Text,[Parameter(Mandatory=$true)][int]$MaxTokens,[string]$SourceLabel='handoff')
    if ($MaxTokens -lt 1) { return ('[OMITTED BY CONTEXT POLICY: {0}]' -f $SourceLabel) }
    if ([string]::IsNullOrEmpty($Text)) { return $Text }
    $tokenization=Get-LocalAIKoboldTextTokenization -BaseUrl $BaseUrl -Text $Text
    if ($tokenization.Count -le $MaxTokens) { return $Text }
    $prefix=''
    if (@($tokenization.Ids).Count -gt 0) {
        try {
            $ids=@($tokenization.Ids | Select-Object -First $MaxTokens)
            $root=Get-LocalAIApiRoot -BaseUrl $BaseUrl
            $detokenizeBody=@{ids=$ids} | ConvertTo-Json -Depth 10 -Compress
            $detokenizeBytes=ConvertTo-LocalAIUtf8JsonBytes -Json $detokenizeBody
            $detokenized=Invoke-RestMethod -Uri ($root+'/api/extra/detokenize') -Method Post -ContentType 'application/json; charset=utf-8' -Body $detokenizeBytes -TimeoutSec 60
            if ($null -ne $detokenized -and $detokenized.PSObject.Properties.Name -contains 'result') { $prefix=[string]$detokenized.result }
        } catch { $prefix='' }
    }
    # Fallback for builds that omit token ids or detokenize output: binary-search a Unicode-safe prefix.
    if ([string]::IsNullOrEmpty($prefix)) {
        $low=0; $high=$Text.Length; $best=0
        while ($low -le $high) {
            $mid=[int][Math]::Floor(($low+$high)/2)
            if ($mid -gt 0 -and $mid -lt $Text.Length -and [char]::IsHighSurrogate($Text[$mid-1]) -and [char]::IsLowSurrogate($Text[$mid])) { $mid-- }
            if ($mid -lt 0) { $mid=0 }
            $candidate=$Text.Substring(0,$mid)
            $candidateCount=Get-LocalAIKoboldTextTokenCount -BaseUrl $BaseUrl -Text $candidate
            if ($candidateCount -le $MaxTokens) { $best=$mid; $low=$mid+1 } else { $high=$mid-1 }
        }
        if ($best -le 0) { return ('[OMITTED: {0} exceeded its {1}-token handoff budget.]' -f $SourceLabel,$MaxTokens) }
        $prefix=$Text.Substring(0,$best).TrimEnd()
    }
    $marker="`n`n[HANDOFF TRUNCATED: showing the first {0} tokens of {1}; the complete stage output remains in the run log.]" -f $MaxTokens,$SourceLabel
    return ($prefix + $marker)
}
function Get-LocalAIHandoffLimit {
    param([object]$Limits,[string]$Key)
    if ($null -eq $Limits -or [string]::IsNullOrWhiteSpace($Key)) { return $null }
    $prop=$Limits.PSObject.Properties[$Key]
    if ($null -eq $prop) { return $null }
    return [int]$prop.Value
}
function Assert-LocalAIRequiredReasoningTrace {
    param([Parameter(Mandatory=$true)][string]$StageId,[AllowEmptyString()][string]$ReasoningText='',[bool]$Required=$false)
    if (-not $Required) { return $true }
    if ([string]::IsNullOrWhiteSpace($ReasoningText)) {
        throw ('Stage {0} requires a model-exposed reasoning trace, but KoboldCpp returned neither a separate reasoning field nor an extractable <think> block. The ordinary assistant final answer is retained in the run archive but is not eligible for downstream handoff. Pipeline stopped safely.' -f $StageId)
    }
    return $true
}

function Expand-LocalAIPromptTemplate {
    param([Parameter(Mandatory=$true)][string]$Template,[Parameter(Mandatory=$true)][string]$InputText,[string]$PreviousOutput='',[string]$PreviousReasoning='',[hashtable]$StageOutputs=@{},[hashtable]$StageReasoning=@{},[object]$HandoffTokenLimits=$null,[string]$BaseUrl='',[string]$VerifiedCalculations='',[string]$RetrievedEvidence='',[hashtable]$ReferenceTexts=@{},[hashtable]$StageValidationReports=@{})
    $expanded=$Template
    $sources=@{}
    $sources['input']=$InputText
    $sources['previous_output']=$PreviousOutput
    $sources['previous_reasoning']=$PreviousReasoning
    $sources['verified_calculations']=$VerifiedCalculations
    $sources['retrieved_evidence']=$RetrievedEvidence
    foreach ($key in $StageOutputs.Keys) { $sources[('stage:'+[string]$key)]=[string]$StageOutputs[$key] }
    foreach ($key in $StageReasoning.Keys) { $sources[('stage_reasoning:'+[string]$key)]=[string]$StageReasoning[$key] }
    foreach ($key in $ReferenceTexts.Keys) { $sources[('reference:'+[string]$key)]=[string]$ReferenceTexts[$key] }
    foreach ($key in $StageValidationReports.Keys) { $sources[('stage_validation:'+[string]$key)]=[string]$StageValidationReports[$key] }
    foreach ($key in $sources.Keys) {
        $value=[string]$sources[$key]
        $limit=Get-LocalAIHandoffLimit -Limits $HandoffTokenLimits -Key ([string]$key)
        if ($null -ne $limit) { $value=Limit-LocalAITextToTokens -BaseUrl $BaseUrl -Text $value -MaxTokens $limit -SourceLabel ([string]$key) }
        $placeholder='{{'+[string]$key+'}}'
        $expanded=$expanded.Replace($placeholder,$value)
    }
    return $expanded
}
function Get-LocalAIHttpFailureDetails {
    param([System.Exception]$Exception)
    $status=''; $responseBody=''
    try {
        $response=$Exception.Response
        if ($null -ne $response) {
            try { $status=[string][int]$response.StatusCode } catch { }
            try {
                $stream=$response.GetResponseStream()
                if ($null -ne $stream) { $reader=New-Object System.IO.StreamReader($stream); $responseBody=$reader.ReadToEnd(); $reader.Dispose() }
            } catch {
                try { if ($response.Content) { $responseBody=[string]$response.Content.ReadAsStringAsync().GetAwaiter().GetResult() } } catch { }
            }
        }
    } catch { }
    return [pscustomobject]@{Status=$status;Body=$responseBody}
}

# v0.10.0: pure token-budget planning, chain-aware role instructions, and recoverable failure packets.
function Get-LocalAIOutputBudgetPlan {
    param(
        [Parameter(Mandatory=$true)][int]$ContextLimitTokens,
        [Parameter(Mandatory=$true)][int]$PromptTokens,
        [Parameter(Mandatory=$true)][int]$SafetyMarginTokens,
        [Parameter(Mandatory=$true)][int]$RequestedMaxTokens,
        [Parameter(Mandatory=$true)][int]$MinimumOutputTokens
    )
    if ($ContextLimitTokens -lt 1 -or $PromptTokens -lt 0 -or $SafetyMarginTokens -lt 0 -or $RequestedMaxTokens -lt 1 -or $MinimumOutputTokens -lt 1) {
        throw 'Invalid token-budget inputs. Context and requested/minimum output must be positive; prompt and safety values cannot be negative.'
    }
    $available=$ContextLimitTokens-$PromptTokens-$SafetyMarginTokens
    if ($available -lt $MinimumOutputTokens) {
        $ex=[System.Exception]::new(('Context preflight refused stage: prompt uses {0} tokens; context is {1}; safety margin is {2}; only {3} output tokens remain, below the required minimum {4}. No generation request was sent.' -f $PromptTokens,$ContextLimitTokens,$SafetyMarginTokens,$available,$MinimumOutputTokens))
        $ex.Data['PromptTokens']=$PromptTokens
        $ex.Data['ContextLimitTokens']=$ContextLimitTokens
        $ex.Data['SafetyMarginTokens']=$SafetyMarginTokens
        $ex.Data['RequestedMaxTokens']=$RequestedMaxTokens
        $ex.Data['AppliedMaxTokens']=0
        $ex.Data['GenerationDispatched']=$false
        $ex.Data['StrictBudgetPreflight']=[pscustomobject]@{
            PromptTokens=$PromptTokens;RequestedMaxTokens=$RequestedMaxTokens;AvailableOutputTokens=$available
            AppliedMaxTokens=0;ContextLimitTokens=$ContextLimitTokens;SafetyMarginTokens=$SafetyMarginTokens
            MinimumOutputTokens=$MinimumOutputTokens;GenerationDispatched=$false
        }
        throw $ex
    }
    return [pscustomobject]@{
        ContextLimitTokens=$ContextLimitTokens
        PromptTokens=$PromptTokens
        SafetyMarginTokens=$SafetyMarginTokens
        AvailableOutputTokens=$available
        RequestedMaxTokens=$RequestedMaxTokens
        AppliedMaxTokens=[Math]::Min($RequestedMaxTokens,$available)
        WasClamped=([Math]::Min($RequestedMaxTokens,$available) -lt $RequestedMaxTokens)
        MinimumOutputTokens=$MinimumOutputTokens
    }
}

function New-LocalAIPipelineStageSystemPrompt {
    param(
        [Parameter(Mandatory=$true)]$Definition,
        [Parameter(Mandatory=$true)]$Stage,
        [Parameter(Mandatory=$true)][int]$StageIndex,
        [Parameter(Mandatory=$true)][int]$StageCount,
        [Parameter(Mandatory=$true)][int]$MaxTokens,
        [string]$NextStageName='Final user-facing stage'
    )
    $pipelineName=[string]$Definition.Name
    $pipelinePurpose=''
    if ($Definition.PSObject.Properties.Name -contains 'PipelinePurpose') { $pipelinePurpose=[string]$Definition.PipelinePurpose }
    if ([string]::IsNullOrWhiteSpace($pipelinePurpose)) { $pipelinePurpose=[string]$Definition.Description }
    $role=''
    if ($Stage.PSObject.Properties.Name -contains 'StageRole') { $role=[string]$Stage.StageRole }
    if ([string]::IsNullOrWhiteSpace($role)) { $role=[string]$Stage.Name }
    $contract=''
    if ($Stage.PSObject.Properties.Name -contains 'OutputContract') { $contract=[string]$Stage.OutputContract }
    $priorNames=New-Object System.Collections.Generic.List[string]
    for ($i=0;$i -lt ($StageIndex-1);$i++) { $priorNames.Add([string]$Definition.Stages[$i].Name) }
    $priorSummary='None; this is the first stage.'
    if ($priorNames.Count -gt 0) { $priorSummary=$priorNames -join ' -> ' }
    $outputPurpose='Your output is an internal handoff to the next stage. Do not address the user as though the pipeline were finished.'
    if ($StageIndex -ge $StageCount) { $outputPurpose='You are the final stage. Produce the user-facing result required by this pipeline and its final output contract.' }
    $reasoningHandoffBlock=''
    if (($Stage.PSObject.Properties.Name -contains 'ReasoningHandoffOnly') -and [bool]$Stage.ReasoningHandoffOnly) {
        $reasoningHandoffBlock=@"
REASONING-TRACE HANDOFF MODE (MANDATORY)
Your model-exposed reasoning trace is the analytical work product for the next stage, which is an independent auditor. The pipeline captures only the separate reasoning field supplied by the model API (or a closed <think> block extracted from assistant content) for this handoff. Your ordinary assistant final answer is retained in the run archive for audit only; it is NOT passed to the next stage and is NOT authoritative. Do not spend the output budget drafting the user's requested final deliverable. Make the reasoning trace useful to the auditor: put the most consequential observations early; distinguish supplied facts, deductions, assumptions and hypotheses; expose calculations, contradictions, alternatives, missing evidence and uncertainty. Do not claim certainty where the source does not support it.
"@
    }
    $roleBlock=@"
PIPELINE CHAIN CONTEXT (MANDATORY)
Pipeline: $pipelineName
Overall purpose: $pipelinePurpose
Your position: stage $StageIndex of $StageCount
Previous stages: $priorSummary
Your assigned role: $role
Next consumer: $NextStageName
Output purpose: $outputPurpose
Configured output ceiling: $MaxTokens tokens. Exact context preflight may reduce the effective ceiling.

This request is one link in a multi-stage process, not an instruction to perform every role in the pipeline. Complete only your assigned role. Use the supplied original material and preceding findings as evidence; you have not necessarily seen every intermediate thought or every source held by earlier stages. Do not repeat work already assigned to other stages, invent missing results, or silently resolve disputed facts. Make your response useful to the next consumer. Put the verdict or principal result first, followed by the most important supporting findings, qualifications, units, dates, and source references. Avoid long introductions, repeated source text, and unrelated advice. If the evidence is insufficient, state exactly what is missing.

Output contract for this stage:
$contract
"@
    if (-not [string]::IsNullOrWhiteSpace($reasoningHandoffBlock)) { return ($roleBlock.Trim() + "`n`n" + [string]$Stage.SystemPrompt + "`n`n" + $reasoningHandoffBlock).Trim() }
    return ($roleBlock.Trim() + "`n`n" + [string]$Stage.SystemPrompt).Trim()
}

function Get-LocalAIOptionalStageValue {
    param([object]$InputObject,[Parameter(Mandatory=$true)][string]$Name,[object]$Default=$null)
    if ($null -eq $InputObject) { return $Default }
    if ($InputObject -is [System.Collections.IDictionary]) {
        if ($InputObject.Contains($Name)) {
            $value=$InputObject[$Name]
            if ($null -ne $value) { return $value }
        }
        return $Default
    }
    $property=$InputObject.PSObject.Properties[$Name]
    if ($null -ne $property -and $null -ne $property.Value) { return $property.Value }
    return $Default
}

function Get-LocalAIPipelineFailureClass {
    param([string]$Message,[object]$StageRecord=$null)
    $m=[string]$Message
    $truncatedValue=Get-LocalAIOptionalStageValue -InputObject $StageRecord -Name 'Truncated' -Default:$false
    $stageStatus=[string](Get-LocalAIOptionalStageValue -InputObject $StageRecord -Name 'Status' -Default '')
    $finishReason=[string](Get-LocalAIOptionalStageValue -InputObject $StageRecord -Name 'FinishReason' -Default '')
    if ([bool]$truncatedValue -or $stageStatus -eq 'Truncated' -or $finishReason -eq 'length' -or $m -match '(?i)truncated by KoboldCpp|finish_reason=length') { return 'OutputTruncated' }
    if ($m -match '(?i)Context preflight refused|below the required minimum|output tokens remain') { return 'ContextBudgetExceeded' }
    if ($m -match '(?i)tokenizer|token.?count|tokencount|detokeniz') { return 'TokenizerRequestFailure' }
    $httpStatus=[string](Get-LocalAIOptionalStageValue -InputObject $StageRecord -Name 'HttpStatus' -Default '')
    if ($httpStatus -match '^[45]\d\d$') { return 'BackendRequestFailure' }
    if ($m -match '(?i)HTTP\s*[45]\d\d|\([45]\d\d\)|Internal Server Error|Chat completion request failed|Cannot query KoboldCpp|KoboldCpp returned no models') { return 'BackendRequestFailure' }
    if ($m -match '(?i)Runtime Manager|model.*(not found|match|load)|GGUF|generation profile') { return 'ModelOrRuntimeFailure' }
    if ($m -match '(?i)JSON|schema|placeholder|FinalOutputStageId|validation') { return 'PipelineDefinitionOrValidation' }
    return 'StageExecutionFailure'
}


function Get-LocalAIPipelineFailureAssessment {
    param([string]$Message,[object]$StageRecord=$null)
    $finish=[string](Get-LocalAIOptionalStageValue -InputObject $StageRecord -Name 'FinishReason' -Default '')
    $status=[string](Get-LocalAIOptionalStageValue -InputObject $StageRecord -Name 'Status' -Default '')
    $prompt=Get-LocalAIOptionalStageValue -InputObject $StageRecord -Name 'PromptTokens' -Default $null
    $context=Get-LocalAIOptionalStageValue -InputObject $StageRecord -Name 'ContextLimitTokens' -Default $null
    $margin=Get-LocalAIOptionalStageValue -InputObject $StageRecord -Name 'SafetyMarginTokens' -Default $null
    $requested=Get-LocalAIOptionalStageValue -InputObject $StageRecord -Name 'RequestedMaxTokens' -Default $null
    $applied=Get-LocalAIOptionalStageValue -InputObject $StageRecord -Name 'AppliedMaxTokens' -Default $null
    $response=Get-LocalAIOptionalStageValue -InputObject $StageRecord -Name 'Response' -Default $null
    $usage=Get-LocalAIOptionalStageValue -InputObject $response -Name 'usage' -Default $null
    $completion=Get-LocalAIOptionalStageValue -InputObject $usage -Name 'completion_tokens' -Default $null
    $http=Get-LocalAIOptionalStageValue -InputObject $StageRecord -Name 'HttpStatus' -Default $null
    $hasNumbers=($null -ne $prompt -and $null -ne $context -and $null -ne $margin -and $null -ne $applied)
    $headroom=$null
    if($hasNumbers){
        try{$headroom=[int]$context-[int]$prompt-[int]$applied-[int]$margin}catch{$headroom=$null}
    }
    $outputAtCap=($finish -eq 'length' -and $null -ne $completion -and [int]$applied -gt 0 -and [int]$completion -ge [int]$applied)
    $evidence=[pscustomobject]@{
        FinishReason=$finish;StageStatus=$status;PromptTokens=$prompt;ContextLimitTokens=$context
        SafetyMarginTokens=$margin;RequestedMaxTokens=$requested;AppliedMaxTokens=$applied
        CompletionTokens=$completion;ContextHeadroomTokens=$headroom;HttpStatus=$http
    }
    $classification='AMBIGUOUS_STAGE_FAILURE';$confidence='LOW';$deterministic=$false;$requiresCouncil=$true
    $explanation='Available metadata does not uniquely identify the failure cause. A bounded model review may add value.'
    $checks=@('Inspect the exact failed request and backend response retained in the run archive.','Check the model/runtime state without restarting or terminating an unverified process.','Do not retry until the failure cause and next experiment are explicitly chosen.')
    if($outputAtCap -and $null -ne $headroom -and [int]$headroom -ge 0){
        $classification='OUTPUT_BUDGET_EXHAUSTED';$confidence='HIGH';$deterministic=$true;$requiresCouncil=$false
        $explanation=('finish_reason=length and completion_tokens reached applied_max_tokens ({0}/{1}); prompt + output + safety margin used {2}/{3} context tokens, leaving {4} tokens of headroom. This is an output-ceiling hit, not context-window exhaustion.' -f $completion,$applied,([int]$prompt+[int]$completion+[int]$margin),$context,$headroom)
        $checks=@('Preserve the failed run and its exact prompt/response as benchmark evidence.','For a new experiment, reduce or partition the assigned task before increasing the output cap.','Do not rerun the same configuration merely to obtain a different truncation point.')
    } elseif($finish -eq 'length' -and $null -ne $headroom -and [int]$headroom -lt 0){
        $classification='OUTPUT_TRUNCATION_WITH_CONTEXT_PRESSURE';$confidence='MEDIUM';$deterministic=$false;$requiresCouncil=$true
        $explanation='The response ended at a length limit, but the recorded prompt, output and safety margin also exceed the declared context. Output and context pressure are not cleanly separable.'
        $checks=@('Recheck the exact-tokenizer counts and applied output budget.','Inspect reference/handoff sizes for unnecessary duplication.','Avoid increasing output allowance until the context arithmetic is resolved.')
    } elseif([string]$Message -match '(?i)Context preflight refused|below the required minimum|output tokens remain'){
        $classification='CONTEXT_BUDGET_REJECTED';$confidence='HIGH';$deterministic=$true;$requiresCouncil=$false
        $explanation='The local context preflight rejected the request before a valid generation could proceed.'
        $checks=@('Reduce source duplication or split the task.','Keep the configured safety margin and minimum output safeguards.','Retry only as a separately recorded, controlled experiment.')
    } elseif([string]$Message -match '(?i)tokenizer|token.?count|tokencount|detokeniz'){
        $classification='TOKENIZER_SERVICE_FAILURE';$confidence='HIGH';$deterministic=$true;$requiresCouncil=$false
        $explanation='The failure message identifies a tokenizer/token-count service path; model reasoning is not needed to classify this class.'
        $checks=@('Check the local tokenizer endpoint and server logs.','Do not fall back to approximate token counts.','Repeat the tokenizer diagnostic before generation.')
    } elseif(([string]$http -match '^[45]\d\d$') -or ([string]$Message -match '(?i)HTTP\s*[45]\d\d|Internal Server Error|Chat completion request failed')){
        $classification='BACKEND_HTTP_FAILURE';$confidence='HIGH';$deterministic=$true;$requiresCouncil=$false
        $explanation='The recorded HTTP status or failure text identifies a backend request failure; the precise backend cause may still require its own logs.'
        $checks=@('Preserve the HTTP status and response body.','Inspect the backend log at the matching timestamp.','Avoid changing sampler or prompt settings until the backend response is understood.')
    } elseif([string]$Message -match '(?i)Runtime Manager|model.*(not found|match|load)|GGUF|generation profile'){
        $classification='MODEL_OR_RUNTIME_RESOLUTION_FAILURE';$confidence='HIGH';$deterministic=$true;$requiresCouncil=$false
        $explanation='The failure identifies model/profile/runtime resolution rather than a content-generation problem.'
        $checks=@('Verify the exact GGUF path and unique generation-profile match.','Check the LocalAI-owned launch profile and process identity.','Do not terminate unmanaged KoboldCpp processes.')
    } elseif([string]$Message -match '(?i)JSON|schema|placeholder|FinalOutputStageId|validation'){
        $classification='PIPELINE_DEFINITION_OR_VALIDATION_FAILURE';$confidence='HIGH';$deterministic=$true;$requiresCouncil=$false
        $explanation='The error identifies a definition, schema, placeholder or deterministic validation failure.'
        $checks=@('Inspect the named definition and its exact schema version.','Run the relevant static diagnostic.','Do not load a model until preflight passes.')
    }
    return [pscustomobject]@{
        SchemaVersion=1;Classification=$classification;LegacyFailureClass=(Get-LocalAIPipelineFailureClass -Message $Message -StageRecord $StageRecord)
        Confidence=$confidence;Deterministic=$deterministic;RequiresModelCouncil=$requiresCouncil
        Explanation=$explanation;Evidence=$evidence;SafeNextChecks=@($checks)
    }
}

function Save-LocalAIPipelineErrorEvent {
    param(
        [Parameter(Mandatory=$true)][string]$WorkspaceRoot,
        [Parameter(Mandatory=$true)][string]$ErrorMessage,
        [string]$Source='PipelineRunner',
        [object]$RunRecord=$null,
        [object]$FailureAssessment=$null,
        [string]$RunJsonPath='',
        [string]$ScriptName='',
        [int]$LineNumber=0,
        [string]$SourceLine=''
    )
    $now=Get-Date
    $eventId=$now.ToString('yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
    $archiveRoot=Join-Path $WorkspaceRoot 'Logs\Pipelines\ErrorArchive'
    $dayRoot=Join-Path $archiveRoot $now.ToString('yyyy-MM-dd')
    if(-not(Test-Path -LiteralPath $dayRoot -PathType Container)){New-Item -ItemType Directory -Path $dayRoot -Force|Out-Null}
    $runId='';$pipelineId='';$pipelineName='';$lastCompleted='';$lastAttempted='';$status='RunnerError';$recoveryJson='';$benchmarkJson=''
    $stage=$null;$assessment=$FailureAssessment
    if($null -ne $RunRecord){
        $runId=[string](Get-LocalAIOptionalStageValue -InputObject $RunRecord -Name 'RunId' -Default '')
        $pipelineId=[string](Get-LocalAIOptionalStageValue -InputObject $RunRecord -Name 'PipelineId' -Default '')
        $pipelineName=[string](Get-LocalAIOptionalStageValue -InputObject $RunRecord -Name 'Name' -Default '')
        $lastCompleted=[string](Get-LocalAIOptionalStageValue -InputObject $RunRecord -Name 'LastCompletedStage' -Default '')
        $lastAttempted=[string](Get-LocalAIOptionalStageValue -InputObject $RunRecord -Name 'LastAttemptedStage' -Default '')
        $status=[string](Get-LocalAIOptionalStageValue -InputObject $RunRecord -Name 'Status' -Default 'Failed')
        $recoveryJson=[string](Get-LocalAIOptionalStageValue -InputObject $RunRecord -Name 'RecoveryCaseJsonPath' -Default '')
        $benchmarkJson=[string](Get-LocalAIOptionalStageValue -InputObject $RunRecord -Name 'BenchmarkJsonPath' -Default '')
        if($null -eq $assessment){$assessment=Get-LocalAIOptionalStageValue -InputObject $RunRecord -Name 'FailureAssessment' -Default $null}
        $stageRows=@(Get-LocalAIOptionalStageValue -InputObject $RunRecord -Name 'Stages' -Default @())
        if(-not [string]::IsNullOrWhiteSpace($lastAttempted)){
            $matches=@($stageRows|Where-Object{[string](Get-LocalAIOptionalStageValue -InputObject $_ -Name 'Id' -Default '') -eq $lastAttempted}|Select-Object -Last 1)
            if($matches.Count -eq 1){$stage=$matches[0]}
        }
        if($null -eq $stage -and $stageRows.Count -gt 0){$stage=$stageRows[-1]}
    }
    $response=Get-LocalAIOptionalStageValue -InputObject $stage -Name 'Response' -Default $null
    $usage=Get-LocalAIOptionalStageValue -InputObject $response -Name 'usage' -Default $null
    $validation=Get-LocalAIOptionalStageValue -InputObject $stage -Name 'OutputValidation' -Default $null
    $stageEvidence=$null
    if($null -ne $stage){
        $stageEvidence=[pscustomobject]@{
            Id=(Get-LocalAIOptionalStageValue -InputObject $stage -Name 'Id' -Default '')
            Name=(Get-LocalAIOptionalStageValue -InputObject $stage -Name 'Name' -Default '')
            StageRole=(Get-LocalAIOptionalStageValue -InputObject $stage -Name 'StageRole' -Default '')
            Status=(Get-LocalAIOptionalStageValue -InputObject $stage -Name 'Status' -Default '')
            Model=(Get-LocalAIOptionalStageValue -InputObject $stage -Name 'Model' -Default '')
            ModelFile=(Get-LocalAIOptionalStageValue -InputObject $stage -Name 'ModelFile' -Default '')
            ModelProfileId=(Get-LocalAIOptionalStageValue -InputObject $stage -Name 'ModelProfileId' -Default '')
            PresetId=(Get-LocalAIOptionalStageValue -InputObject $stage -Name 'PresetId' -Default '')
            PromptTokens=(Get-LocalAIOptionalStageValue -InputObject $stage -Name 'PromptTokens' -Default $null)
            ContextLimitTokens=(Get-LocalAIOptionalStageValue -InputObject $stage -Name 'ContextLimitTokens' -Default $null)
            SafetyMarginTokens=(Get-LocalAIOptionalStageValue -InputObject $stage -Name 'SafetyMarginTokens' -Default $null)
            RequestedMaxTokens=(Get-LocalAIOptionalStageValue -InputObject $stage -Name 'RequestedMaxTokens' -Default $null)
            AppliedMaxTokens=(Get-LocalAIOptionalStageValue -InputObject $stage -Name 'AppliedMaxTokens' -Default $null)
            CompletionTokens=(Get-LocalAIOptionalStageValue -InputObject $usage -Name 'completion_tokens' -Default $null)
            FinishReason=(Get-LocalAIOptionalStageValue -InputObject $stage -Name 'FinishReason' -Default '')
            Truncated=(Get-LocalAIOptionalStageValue -InputObject $stage -Name 'Truncated' -Default $false)
            HttpStatus=(Get-LocalAIOptionalStageValue -InputObject $stage -Name 'HttpStatus' -Default '')
            ErrorMessage=(Get-LocalAIOptionalStageValue -InputObject $stage -Name 'ErrorMessage' -Default '')
            OutputValidation=$validation
        }
    }
    $classification='RUNNER_EXCEPTION';$confidence='NOT_ASSESSED';$deterministic=$true
    if($null -ne $assessment){
        $classification=[string](Get-LocalAIOptionalStageValue -InputObject $assessment -Name 'Classification' -Default $classification)
        $confidence=[string](Get-LocalAIOptionalStageValue -InputObject $assessment -Name 'Confidence' -Default $confidence)
        $deterministic=[bool](Get-LocalAIOptionalStageValue -InputObject $assessment -Name 'Deterministic' -Default $deterministic)
    }
    $event=[pscustomobject]@{
        SchemaVersion=1;EventId=$eventId;OccurredAt=$now.ToString('o');Source=$Source
        RunId=$runId;PipelineId=$pipelineId;PipelineName=$pipelineName;RunStatus=$status
        LastCompletedStage=$lastCompleted;LastAttemptedStage=$lastAttempted
        Classification=$classification;Confidence=$confidence;Deterministic=$deterministic
        ErrorMessage=$ErrorMessage;StageEvidence=$stageEvidence
        FailureAssessment=$assessment
        Invocation=[pscustomobject]@{ScriptName=$ScriptName;LineNumber=$LineNumber;SourceLine=$SourceLine}
        RunJsonPath=$RunJsonPath;RecoveryCaseJsonPath=$recoveryJson;BenchmarkJsonPath=$benchmarkJson
        PrivacyNote='Full source prompt, expanded prompts, model outputs and raw response bodies are not duplicated here; follow RunJsonPath and RecoveryCaseJsonPath.'
    }
    $safeRun=if([string]::IsNullOrWhiteSpace($runId)){'standalone'}else{($runId -replace '[^A-Za-z0-9_-]','_')}
    $safePipe=if([string]::IsNullOrWhiteSpace($pipelineId)){'runner'}else{($pipelineId -replace '[^A-Za-z0-9_-]','_')}
    $stem=$now.ToString('HHmmss_fff')+'_'+$safePipe+'_'+$safeRun+'_'+$eventId.Substring($eventId.Length-8)
    $jsonPath=Join-Path $dayRoot ($stem+'.json')
    $textPath=Join-Path $dayRoot ($stem+'.txt')
    $utf8=New-Object System.Text.UTF8Encoding -ArgumentList $false
    [System.IO.File]::WriteAllText($jsonPath,($event|ConvertTo-Json -Depth 24),$utf8)
    $lines=@(
        'LOCALAI PIPELINE ERROR EVENT',
        ('Event ID: {0}' -f $eventId),
        ('Occurred: {0}' -f $event.OccurredAt),
        ('Source: {0}' -f $Source),
        ('Pipeline: {0} [{1}]' -f $pipelineName,$pipelineId),
        ('Run ID: {0}' -f $runId),
        ('Last completed stage: {0}' -f $lastCompleted),
        ('Last attempted stage: {0}' -f $lastAttempted),
        ('Classification: {0} ({1}; deterministic={2})' -f $classification,$confidence,$deterministic),
        ('Error: {0}' -f $ErrorMessage),
        ('Run archive: {0}' -f $RunJsonPath),
        ('Recovery case: {0}' -f $recoveryJson),
        ('Benchmark archive: {0}' -f $benchmarkJson),
        ('Stage evidence: {0}' -f $(if($null -eq $stageEvidence){'not available'}else{($stageEvidence|ConvertTo-Json -Compress -Depth 8)})),
        ('Invocation: {0}:{1} | {2}' -f $ScriptName,$LineNumber,$SourceLine),
        $event.PrivacyNote
    )
    [System.IO.File]::WriteAllLines($textPath,[string[]]$lines,$utf8)
    $script:LastArchivedErrorMessage=$ErrorMessage
    return [pscustomobject]@{EventId=$eventId;JsonPath=$jsonPath;TextPath=$textPath}
}

function Save-LocalAIRecoveryCase {
    param(
        [Parameter(Mandatory=$true)][string]$WorkspaceRoot,
        [Parameter(Mandatory=$true)]$RunRecord,
        [Parameter(Mandatory=$true)]$Definition,
        [Parameter(Mandatory=$true)][string]$OriginalInput,
        [string]$RunJsonPath=''
    )
    $queueRoot=Join-Path $WorkspaceRoot 'Logs\Pipelines\RecoveryQueue'
    if (-not (Test-Path -LiteralPath $queueRoot -PathType Container)) { New-Item -ItemType Directory -Path $queueRoot -Force | Out-Null }
    $failedStage=$null
    if ($RunRecord.LastAttemptedStage) {
        $hits=@($RunRecord.Stages | Where-Object { [string]$_.Id -eq [string]$RunRecord.LastAttemptedStage } | Select-Object -Last 1)
        if ($hits.Count -eq 1) { $failedStage=$hits[0] }
    }
    $caseId=(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+([string]$RunRecord.RunId -replace '[^A-Za-z0-9_-]','_')
    $errorMessage=[string]$RunRecord.ErrorMessage
    $failureClass=Get-LocalAIPipelineFailureClass -Message $errorMessage -StageRecord $failedStage
    $failureAssessment=Get-LocalAIPipelineFailureAssessment -Message $errorMessage -StageRecord $failedStage
    $originalSha=''
    try { $sha=[System.Security.Cryptography.SHA256]::Create(); $hash=$sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($OriginalInput)); $originalSha=([System.BitConverter]::ToString($hash)).Replace('-','').ToLowerInvariant(); $sha.Dispose() } catch { }
    $inputForCouncil=$OriginalInput
    $inputIncluded=$true
    if ($OriginalInput.Length -gt 4500) {
        $inputForCouncil='[Original input is longer than 4,500 characters and is intentionally not duplicated into the council prompt to protect its context budget. The complete, exact input remains preserved in this RecoveryCase JSON and the source run JSON for the operator to inspect. The council model cannot open local files. Character count: '+$OriginalInput.Length+']'
        $inputIncluded=$false
    }
    $failedPromptExcerpt='[No failed-stage prompt was available; failure may have occurred before generation.]'
    $failedPromptWasClipped=$false
    if ($null -ne $failedStage -and $failedStage.PSObject.Properties.Name -contains 'ExpandedUserPrompt' -and -not [string]::IsNullOrWhiteSpace([string]$failedStage.ExpandedUserPrompt)) {
        $failedPromptExcerpt=[string]$failedStage.ExpandedUserPrompt
        if ($failedPromptExcerpt.Length -gt 700) { $failedPromptExcerpt=$failedPromptExcerpt.Substring(0,700)+"`n[EXCERPT CLIPPED; exact request remains in the run archive.]"; $failedPromptWasClipped=$true }
    }
    $failedResponseBodyExcerpt='[No HTTP response body was captured.]'
    $failedResponseBodyWasClipped=$false
    if ($null -ne $failedStage -and $failedStage.PSObject.Properties.Name -contains 'ErrorBody' -and -not [string]::IsNullOrWhiteSpace([string]$failedStage.ErrorBody)) {
        $failedResponseBodyExcerpt=[string]$failedStage.ErrorBody
        if ($failedResponseBodyExcerpt.Length -gt 500) { $failedResponseBodyExcerpt=$failedResponseBodyExcerpt.Substring(0,500)+"`n[HTTP excerpt clipped; exact response remains in the run archive.]"; $failedResponseBodyWasClipped=$true }
    }
    $failedRequestSummary='[No generation request was sent or no request metadata was captured.]'
    if ($null -ne $failedStage -and $failedStage.PSObject.Properties.Name -contains 'Request' -and $null -ne $failedStage.Request) {
        $r=$failedStage.Request
        $requestModel=''; $requestMax=''; $requestStream=''
        if ($r -is [System.Collections.IDictionary]) {
            if ($r.Contains('model')) { $requestModel=[string]$r['model'] }
            if ($r.Contains('max_tokens')) { $requestMax=[string]$r['max_tokens'] }
            if ($r.Contains('stream')) { $requestStream=[string]$r['stream'] }
        } else {
            if ($r.PSObject.Properties.Name -contains 'model') { $requestModel=[string]$r.model }
            if ($r.PSObject.Properties.Name -contains 'max_tokens') { $requestMax=[string]$r.max_tokens }
            if ($r.PSObject.Properties.Name -contains 'stream') { $requestStream=[string]$r.stream }
        }
        $failedRequestSummary=('model={0}; max_tokens={1}; stream={2}; prompt_tokens={3}; context={4}; safety_margin={5}' -f $requestModel,$requestMax,$requestStream,[string](Get-LocalAIOptionalStageValue -InputObject $failedStage -Name 'PromptTokens' -Default ''),[string](Get-LocalAIOptionalStageValue -InputObject $failedStage -Name 'ContextLimitTokens' -Default ''),[string](Get-LocalAIOptionalStageValue -InputObject $failedStage -Name 'SafetyMarginTokens' -Default ''))
    }
    $stageRows=@()
    $compactCheckpointLines=New-Object System.Collections.Generic.List[string]
    foreach ($s in @($RunRecord.Stages)) {
        $stageRows+= [pscustomobject]@{
            Id=[string](Get-LocalAIOptionalStageValue -InputObject $s -Name 'Id' -Default '')
            Name=[string](Get-LocalAIOptionalStageValue -InputObject $s -Name 'Name' -Default '')
            Role=[string](Get-LocalAIOptionalStageValue -InputObject $s -Name 'StageRole' -Default '')
            ModelFile=[string](Get-LocalAIOptionalStageValue -InputObject $s -Name 'ModelFile' -Default '')
            Status=[string](Get-LocalAIOptionalStageValue -InputObject $s -Name 'Status' -Default '')
            PromptTokens=$(Get-LocalAIOptionalStageValue -InputObject $s -Name 'PromptTokens' -Default $null)
            ContextLimitTokens=$(Get-LocalAIOptionalStageValue -InputObject $s -Name 'ContextLimitTokens' -Default $null)
            RequestedMaxTokens=$(Get-LocalAIOptionalStageValue -InputObject $s -Name 'RequestedMaxTokens' -Default $null)
            AppliedMaxTokens=$(Get-LocalAIOptionalStageValue -InputObject $s -Name 'AppliedMaxTokens' -Default $null)
            FinishReason=$(Get-LocalAIOptionalStageValue -InputObject $s -Name 'FinishReason' -Default '')
            Truncated=$(Get-LocalAIOptionalStageValue -InputObject $s -Name 'Truncated' -Default $null)
            ErrorMessage=$(Get-LocalAIOptionalStageValue -InputObject $s -Name 'ErrorMessage' -Default '')
        }
        $compactCheckpointLines.Add(('{0}: status={1}; model={2}; prompt={3}/{4}; requested/applied={5}/{6}; finish={7}; truncated={8}' -f [string](Get-LocalAIOptionalStageValue -InputObject $s -Name 'Id' -Default ''),[string](Get-LocalAIOptionalStageValue -InputObject $s -Name 'Status' -Default ''),[string](Get-LocalAIOptionalStageValue -InputObject $s -Name 'ModelFile' -Default ''),[string](Get-LocalAIOptionalStageValue -InputObject $s -Name 'PromptTokens' -Default ''),[string](Get-LocalAIOptionalStageValue -InputObject $s -Name 'ContextLimitTokens' -Default ''),[string](Get-LocalAIOptionalStageValue -InputObject $s -Name 'RequestedMaxTokens' -Default ''),[string](Get-LocalAIOptionalStageValue -InputObject $s -Name 'AppliedMaxTokens' -Default ''),[string](Get-LocalAIOptionalStageValue -InputObject $s -Name 'FinishReason' -Default ''),[string](Get-LocalAIOptionalStageValue -InputObject $s -Name 'Truncated' -Default 'unknown')))
    }
    $failedSummary='No individual failed-stage record was available; see the source run JSON.'
    if ($null -ne $failedStage) {
        $failedSummary=('Stage {0} ({1}), role={2}, model={3}, status={4}, prompt={5}/{6}, requested_output={7}, applied_output={8}, finish_reason={9}, truncated={10}, HTTP={11}. Error: {12}' -f [string](Get-LocalAIOptionalStageValue -InputObject $failedStage -Name 'Id' -Default ''),[string](Get-LocalAIOptionalStageValue -InputObject $failedStage -Name 'Name' -Default ''),[string](Get-LocalAIOptionalStageValue -InputObject $failedStage -Name 'StageRole' -Default ''),[string](Get-LocalAIOptionalStageValue -InputObject $failedStage -Name 'ModelFile' -Default ''),[string](Get-LocalAIOptionalStageValue -InputObject $failedStage -Name 'Status' -Default ''),[string](Get-LocalAIOptionalStageValue -InputObject $failedStage -Name 'PromptTokens' -Default ''),[string](Get-LocalAIOptionalStageValue -InputObject $failedStage -Name 'ContextLimitTokens' -Default ''),[string](Get-LocalAIOptionalStageValue -InputObject $failedStage -Name 'RequestedMaxTokens' -Default ''),[string](Get-LocalAIOptionalStageValue -InputObject $failedStage -Name 'AppliedMaxTokens' -Default ''),[string](Get-LocalAIOptionalStageValue -InputObject $failedStage -Name 'FinishReason' -Default ''),[string](Get-LocalAIOptionalStageValue -InputObject $failedStage -Name 'Truncated' -Default 'unknown'),[string](Get-LocalAIOptionalStageValue -InputObject $failedStage -Name 'HttpStatus' -Default ''),[string](Get-LocalAIOptionalStageValue -InputObject $failedStage -Name 'ErrorMessage' -Default ''))
    }
    $inputForCouncil=$OriginalInput
    $inputIncluded=$true
    if ($OriginalInput.Length -gt 1800) {
        $inputForCouncil='[Long original input omitted from the model prompt to preserve diagnostic capacity. Exact input is preserved in the RecoveryCase JSON and source run. Character count: '+$OriginalInput.Length+'; SHA-256: '+$originalSha+']'
        $inputIncluded=$false
    }
    $purposeForCouncil=[string]$Definition.PipelinePurpose
    if ($purposeForCouncil.Length -gt 450) { $purposeForCouncil=$purposeForCouncil.Substring(0,450)+' [purpose clipped; full value retained in RecoveryCase JSON]' }
    $compactCheckpointSummary=($compactCheckpointLines -join "`n")
    if ($compactCheckpointSummary.Length -gt 1800) { $compactCheckpointSummary=$compactCheckpointSummary.Substring(0,1800)+"`n[Checkpoint summary clipped; all checkpoint data remains in RecoveryCase JSON.]" }
    $recoveryPrompt=@"
LOCALAI PIPELINE FAILURE REVIEW
Case: $caseId
Pipeline: $($Definition.Name) [$($Definition.Id)]
Purpose: $purposeForCouncil
Source run ID: $($RunRecord.RunId) (local run JSON path is retained for the operator, not accessible to the model)
Failure class: $failureClass
Last completed stage: $($RunRecord.LastCompletedStage)
Last attempted stage: $($RunRecord.LastAttemptedStage)

CONFIRMED FAILED-STAGE METADATA:
$failedSummary
Request: $failedRequestSummary
Run-level error: $errorMessage

DETERMINISTIC FAILURE ASSESSMENT:
Classification: $($failureAssessment.Classification)
Confidence: $($failureAssessment.Confidence)
Deterministic: $($failureAssessment.Deterministic)
Model council required: $($failureAssessment.RequiresModelCouncil)
Explanation: $($failureAssessment.Explanation)
Measurements: finish=$($failureAssessment.Evidence.FinishReason); prompt=$($failureAssessment.Evidence.PromptTokens)/$($failureAssessment.Evidence.ContextLimitTokens); requested/applied=$($failureAssessment.Evidence.RequestedMaxTokens)/$($failureAssessment.Evidence.AppliedMaxTokens); completion=$($failureAssessment.Evidence.CompletionTokens); headroom=$($failureAssessment.Evidence.ContextHeadroomTokens)

PRIOR / ATTEMPTED STAGE CHECKPOINTS:
$compactCheckpointSummary

FAILED PROMPT EXCERPT (at most 700 characters; exact prompt remains archived):
$failedPromptExcerpt

HTTP RESPONSE EXCERPT:
$failedResponseBodyExcerpt

ORIGINAL INPUT STATUS:
Included in this diagnostic prompt: $inputIncluded
Original character count: $($OriginalInput.Length)
SHA-256: $originalSha
$inputForCouncil

TASK:
Diagnose this pipeline failure, not the original user task. Use only the evidence above. Do not claim to have opened local files. Separate confirmed facts, likely explanations, alternatives and missing evidence. Pay particular attention to the failed stage's actual prompt/context/output measurements and finish reason. Recommend a short, ordered set of safe checks. Do not rerun the failed stage, modify configuration, delete files, terminate unidentified processes or weaken token safeguards. Be concise: findings first, then no more than five diagnostic actions.
"@
    $case=[ordered]@{
        SchemaVersion=1;RecoveryCaseId=$caseId;CreatedAt=(Get-Date).ToString('o');FailureClass=$failureClass;FailureAssessment=$failureAssessment
        PipelineId=[string]$Definition.Id;PipelineName=[string]$Definition.Name;PipelinePurpose=[string]$Definition.PipelinePurpose
        SourceRunId=[string]$RunRecord.RunId;SourceRunJsonPath=$RunJsonPath
        LastCompletedStage=[string]$RunRecord.LastCompletedStage;LastAttemptedStage=[string]$RunRecord.LastAttemptedStage
        ErrorMessage=$errorMessage;FailedStage=$failedSummary;StageCheckpoints=$stageRows
        OriginalInput=$OriginalInput;OriginalInputSha256=$originalSha;OriginalInputIncludedInCouncilPrompt=$inputIncluded
        FailedStagePromptExcerpt=$failedPromptExcerpt;FailedStagePromptExcerptClipped=$failedPromptWasClipped
        FailedResponseBodyExcerpt=$failedResponseBodyExcerpt;FailedResponseBodyExcerptClipped=$failedResponseBodyWasClipped
        FailedRequestSummary=$failedRequestSummary
        RecoveryPrompt=$recoveryPrompt
    }
    $base=Join-Path $queueRoot ($caseId+'_RecoveryCase')
    $jsonPath=$base+'.json'; $textPath=$base+'.txt'
    $case | ConvertTo-Json -Depth 30 | Set-Content -LiteralPath $jsonPath -Encoding UTF8
    $lines=New-Object System.Collections.Generic.List[string]
    $lines.Add('LOCALAI PIPELINE RECOVERY CASE'); $lines.Add(('Case ID: {0}' -f $caseId)); $lines.Add(('Pipeline: {0}' -f $Definition.Name)); $lines.Add(('Failure class: {0}' -f $failureClass)); $lines.Add(('Deterministic assessment: {0} ({1}; model council required={2})' -f $failureAssessment.Classification,$failureAssessment.Confidence,$failureAssessment.RequiresModelCouncil)); $lines.Add($failureAssessment.Explanation); $lines.Add(('Source run: {0}' -f $RunJsonPath)); $lines.Add(''); $lines.Add('FAILED STAGE'); $lines.Add($failedSummary); $lines.Add(''); $lines.Add('RUN-LEVEL ERROR'); $lines.Add($errorMessage); $lines.Add(''); $lines.Add(('Original input SHA-256: {0}' -f $originalSha)); $lines.Add(('Original input included in council prompt: {0}' -f $inputIncluded)); $lines.Add(('Failed-stage prompt excerpt clipped: {0}' -f $failedPromptWasClipped)); $lines.Add(('HTTP body excerpt clipped: {0}' -f $failedResponseBodyWasClipped)); $lines.Add(''); $lines.Add('RECOVERY PROMPT'); $lines.Add($recoveryPrompt)
    $lines | Set-Content -LiteralPath $textPath -Encoding UTF8
    return [pscustomobject]@{RecoveryCaseId=$caseId;JsonPath=$jsonPath;TextPath=$textPath;FailureClass=$failureClass;Assessment=$failureAssessment}
}

