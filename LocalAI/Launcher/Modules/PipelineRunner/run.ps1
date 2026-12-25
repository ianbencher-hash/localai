[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$WorkspaceRoot,
    [Parameter(Mandatory=$true)][string]$ModuleRoot,
    [switch]$OpenBenchmarkCampaign
)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
# Model-picker selection sets the single-request default only; explicit pipeline-stage presets remain authoritative.
$script:SelectedModelConfigurationWarningShown=$false
$WorkspaceRoot=[System.IO.Path]::GetFullPath($WorkspaceRoot)
$enginePath=Join-Path $WorkspaceRoot 'Launcher\Engine\PipelineEngine.ps1'
$profileRoot=Join-Path $WorkspaceRoot 'Config\GenerationProfiles\KoboldCpp'
$pipelineRoot=Join-Path $WorkspaceRoot 'Config\Pipelines'
$launcherConfigPath=Join-Path $WorkspaceRoot 'Config\Launcher.json'
$runtimeManagerPath=Join-Path $WorkspaceRoot 'Launcher\Modules\RuntimeManager\run.ps1'
. $enginePath
$selectedModelConfigurationPath=Join-Path $WorkspaceRoot 'Launcher\Engine\SelectedModelConfiguration.ps1'
if (-not (Test-Path -LiteralPath $selectedModelConfigurationPath -PathType Leaf)) { throw 'Selected model configuration integration is missing.' }
. $selectedModelConfigurationPath
$thermalPacingPath=Join-Path $WorkspaceRoot 'Launcher\Engine\Compute\ThermalPacing.ps1'
if (-not (Test-Path -LiteralPath $thermalPacingPath -PathType Leaf)) { throw 'Workload-aware thermal pacing engine is missing.' }
. $thermalPacingPath
$resourceSamplingPath=Join-Path $WorkspaceRoot 'Launcher\Engine\Compute\ResourceSampling.ps1'
$contextMemoryGatePath=Join-Path $WorkspaceRoot 'Launcher\Engine\Compute\ContextMemoryGate.ps1'
if(Test-Path -LiteralPath $resourceSamplingPath -PathType Leaf){. $resourceSamplingPath}
if(Test-Path -LiteralPath $contextMemoryGatePath -PathType Leaf){. $contextMemoryGatePath}
$script:ThermalConsecutiveHeavyRuns = 0
$outputValidatorPath=Join-Path $WorkspaceRoot 'Launcher\Engine\PipelineOutputValidator.ps1'
if (Test-Path -LiteralPath $outputValidatorPath -PathType Leaf) { . $outputValidatorPath }
$config=Get-LocalAIJsonFile -Path $launcherConfigPath
$apiHost='127.0.0.1'; $apiPort=5001; $apiKey=''
if ($config.PSObject.Properties.Name -contains 'KoboldCppHost' -and $config.KoboldCppHost) { $apiHost=[string]$config.KoboldCppHost }
if ($config.PSObject.Properties.Name -contains 'KoboldCppPort' -and $config.KoboldCppPort) { $apiPort=[int]$config.KoboldCppPort }
if ($config.PSObject.Properties.Name -contains 'KoboldCppApiKey' -and $config.KoboldCppApiKey) { $apiKey=[string]$config.KoboldCppApiKey }
if ($apiHost -notin @('127.0.0.1','localhost')) { throw 'Pipeline runner permits loopback KoboldCpp hosts only.' }
if ($apiPort -lt 1024 -or $apiPort -gt 65535) { throw 'KoboldCppPort must be between 1024 and 65535.' }
$baseUrl='http://{0}:{1}/v1' -f $apiHost,$apiPort
$logRoot=Join-Path $WorkspaceRoot 'Logs\Pipelines'
foreach ($p in @($profileRoot,$pipelineRoot,$logRoot)) { if (-not (Test-Path -LiteralPath $p -PathType Container)) { New-Item -ItemType Directory -Path $p -Force | Out-Null } }
function Get-ActiveContextAndProfile {
    $context=Get-LocalAIActiveModelContext -WorkspaceRoot $WorkspaceRoot -BaseUrl $baseUrl -Port $apiPort
    $resolved=Get-LocalAIModelGenerationProfile -WorkspaceRoot $WorkspaceRoot -ModelContext $context
    $selection=Get-LocalAISelectedModelConfiguration -WorkspaceRoot $WorkspaceRoot -ModelContext $context -ResolvedProfile $resolved
    if ([string]$selection.SelectionStatus -eq 'IgnoredInvalid' -and -not $script:SelectedModelConfigurationWarningShown) {
        Write-Host ('Saved model configuration was ignored: '+[string]$selection.SelectionReason) -ForegroundColor Yellow
        $script:SelectedModelConfigurationWarningShown=$true
    }
    return [pscustomobject]@{
        Context=$context;Resolved=$resolved;Profile=$selection.Profile;ProfilePath=$resolved.Path
        SelectedPresetId=[string]$selection.SelectedPresetId;SelectedPresetName=[string]$selection.SelectedPresetName
        SelectionStatus=[string]$selection.SelectionStatus;SelectionSource=[string]$selection.SelectionSource
    }
}
function Read-UserInputText {
    Write-Host 'Enter text, or enter @ followed by a text-file path to load its contents.' -ForegroundColor DarkGray
    $value=Read-Host 'Input'; if ([string]::IsNullOrWhiteSpace($value)) { throw 'No input was supplied.' }
    if ($value.StartsWith('@')) { $pathText=$value.Substring(1).Trim().Trim('"'); $pathText=[Environment]::ExpandEnvironmentVariables($pathText); if (-not [System.IO.Path]::IsPathRooted($pathText)) { $pathText=Join-Path $WorkspaceRoot $pathText }; if (-not (Test-Path -LiteralPath $pathText -PathType Leaf)) { throw ('Input file not found: {0}' -f $pathText) }; $content=Get-Content -LiteralPath $pathText -Raw -Encoding UTF8; if ([string]::IsNullOrWhiteSpace($content)) { throw 'The selected input file is empty.' }; return $content }
    return $value
}
function Select-Preset {
    param([Parameter(Mandatory=$true)]$ModelProfile)
    Write-Host ''; Write-Host ('Generation presets for: {0}' -f $ModelProfile.Name) -ForegroundColor Cyan
    $items=@($ModelProfile.Presets)
    for ($i=0;$i -lt (@($items)).Count;$i++) { $p=$items[$i]; $color='White'; if ([string]$p.Status -eq 'Experimental') { $color='Yellow' }; if ([string]$p.Status -eq 'NotConfigured') { $color='DarkGray' }; Write-Host (' {0}. {1} [{2}]' -f ($i+1),$p.Name,$p.Status) -ForegroundColor $color; Write-Host ('    {0}' -f $p.Description) -ForegroundColor DarkGray }
    $defaultId=[string]$ModelProfile.DefaultPreset; Write-Host (' Press Enter for default: {0}' -f $defaultId) -ForegroundColor DarkGray; Write-Host ' 0. Back'
    $choice=Read-Host 'Preset number'
    if ([string]::IsNullOrWhiteSpace($choice)) { return (Get-LocalAIPreset -ModelProfile $ModelProfile -PresetId $defaultId) }
    if ($choice -eq '0') { return $null }; if ($choice -notmatch '^\d+$') { throw 'Invalid preset selection.' }
    $index=[int]$choice-1; if ($index -lt 0 -or $index -ge (@($items)).Count) { throw 'Invalid preset selection.' }
    return (Get-LocalAIPreset -ModelProfile $ModelProfile -PresetId ([string]$items[$index].Id))
}
function Get-LocalAIPipelineBenchmarkPreset {
    param([Parameter(Mandatory=$true)]$Definition,[Parameter(Mandatory=$true)]$ModelProfile,[Parameter(Mandatory=$true)][string]$PresetId,[string]$PresetSetId='')
    $base=Get-LocalAIPreset -ModelProfile $ModelProfile -PresetId $PresetId
    if ([string]::IsNullOrWhiteSpace($PresetSetId)) { return $base }
    $sets=@()
    if ($Definition.PSObject.Properties.Name -contains 'BenchmarkPresetSets' -and $null -ne $Definition.BenchmarkPresetSets) {
        $sets=@($Definition.BenchmarkPresetSets | Where-Object { [string]$_.Id -eq $PresetSetId })
    }
    if ($sets.Count -ne 1) { throw ('Benchmark preset set {0} is not defined exactly once in pipeline {1}.' -f $PresetSetId,$Definition.Id) }
    $byProfile=$sets[0].ByProfileId
    if ($null -eq $byProfile) { return $base }
    $overrideProperty=$byProfile.PSObject.Properties[[string]$ModelProfile.Id]
    if ($null -eq $overrideProperty) { return $base }
    $overrideParameters=$overrideProperty.Value
    if ($null -ne $overrideParameters.PSObject.Properties['Parameters']) { $overrideParameters=$overrideParameters.Parameters }
    $allowed=@('temperature','top_p','top_k','min_p','rep_pen','rep_pen_range','presence_penalty','frequency_penalty')
    $validated=[ordered]@{}
    foreach ($prop in $overrideParameters.PSObject.Properties) {
        if ($allowed -notcontains $prop.Name) { throw ('Unsupported benchmark sampler field {0} for {1}.' -f $prop.Name,$ModelProfile.Id) }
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
        $validated[$prop.Name]=$prop.Value
    }
    if ($validated.Count -eq 0) { throw ('Benchmark preset override {0}/{1} has no sampler fields.' -f $PresetSetId,$ModelProfile.Id) }
    return [pscustomobject]@{
        Id=([string]$base.Id+'@'+$PresetSetId);Name=([string]$base.Name+' / '+$PresetSetId)
        Description='Temporary benchmark-only sampler override; does not modify the installed GenerationProfile.'
        Status='BenchmarkOnly';Provenance=('Campaign preset set '+$PresetSetId+'; profile '+[string]$ModelProfile.Id)
        Notes='Stored in the immutable run request. Existing profile preset IDs and values are unchanged.'
        Parameters=([pscustomobject]$validated)
    }
}
function New-RunRecord {
    param([string]$Name,[string]$Model,[string]$ModelFile,[string]$ProfileId,[string]$ProfileName,[string]$BenchmarkCampaignJobId='',[int]$BenchmarkReplicationIndex=1)
    return [pscustomobject]@{SchemaVersion=3;BenchmarkCampaignJobId=$BenchmarkCampaignJobId;BenchmarkReplicationIndex=$BenchmarkReplicationIndex;RunId=(Get-Date -Format 'yyyyMMdd_HHmmss_fff');Name=$Name;PipelineId=$null;PipelinePurpose=$null;OriginalInput=$null;Status='Running';StartedAt=(Get-Date).ToString('o');CompletedAt=$null;Model=$Model;ModelFile=$ModelFile;ModelProfile=$ProfileName;ModelProfileId=$ProfileId;Endpoint=$baseUrl;LastCompletedStage=$null;LastAttemptedStage=$null;FinalOutputStageId=$null;FinalOutputLabel=$null;FinalOutput=$null;ErrorMessage=$null;FailureAssessment=$null;RecoveryCaseJsonPath=$null;RecoveryCaseTextPath=$null;CalculationPlanPath=$null;CalculationVerificationJsonPath=$null;CalculationVerificationTextPath=$null;CalculationVerificationStatus=$null;CalculationExtractionEnabled=$false;CalculationExtractionStageId=$null;CalculationExtractionStatus=$null;CalculationExtractionSourcePath=$null;CalculationExtractionCandidatePath=$null;CalculationExtractionJsonPath=$null;CalculationExtractionTextPath=$null;ReferenceFilesLoaded=@();RetrievalStatus=$null;RetrievalPacketPath=$null;RetrievalQuery=$null;RetrievalResultCount=0;RetrievalModelFingerprint=$null;RetrievalStdoutPath=$null;BenchmarkOptIn=$false;BenchmarkDatasetName=$null;BenchmarkLogged=$false;BenchmarkFolder=$null;BenchmarkJsonPath=$null;BenchmarkTextPath=$null;BenchmarkError=$null;BenchmarkCampaignId='';BenchmarkPresetSetId='';BenchmarkConditionRole='';ThermalPacingHistory=@();EngineeringBenchmarkProjectId='LocalAI_System_Engineering';EngineeringBenchmarkTrack='';EngineeringBenchmarkExperimentId='';EngineeringBenchmarkHypothesis='';EngineeringBenchmarkFolder=$null;EngineeringBenchmarkJsonPath=$null;EngineeringBenchmarkTextPath=$null;ErrorEventJsonPath=$null;ErrorEventTextPath=$null;OutputValidationStatus='NotConfigured';OutputValidationFailureCount=0;Stages=@()}
}
function Invoke-SingleRequest {
    $ctx=Get-ActiveContextAndProfile
    Write-Host ('Active model: {0}' -f $ctx.Context.ModelFile) -ForegroundColor Green
    Write-Host ('Matched profile: {0}' -f $ctx.Profile.Name) -ForegroundColor Green
    if (-not [string]::IsNullOrWhiteSpace([string]$ctx.SelectedPresetId)) {
        Write-Host ('Model-configuration default: {0}' -f $ctx.SelectedPresetName) -ForegroundColor DarkCyan
    }
    $preset=Select-Preset -ModelProfile $ctx.Profile; if ($null -eq $preset) { return }
    $inputText=Read-UserInputText; $modelId=$ctx.Context.ModelId
    $maxText=Read-Host 'Maximum response tokens (default 768)'; $maxTokens=768
    if (-not [string]::IsNullOrWhiteSpace($maxText)) { if ($maxText -notmatch '^\d+$') { throw 'Maximum response tokens must be a whole number.' }; $maxTokens=[int]$maxText }
    $systemPrompt='Answer the user directly. Follow the request and do not invent unsupported facts.'
    $record=New-RunRecord -Name ('PresetTest_'+$preset.Id) -Model $modelId -ModelFile $ctx.Context.ModelFile -ProfileId $ctx.Profile.Id -ProfileName $ctx.Profile.Name
    try {
        $result=Invoke-LocalAIChatCompletion -BaseUrl $baseUrl -ModelId $modelId -SystemPrompt $systemPrompt -UserPrompt $inputText -Preset $preset -ModelProfile $ctx.Profile -MaxTokens $maxTokens -ApiKey $apiKey
        $record.Stages=@([pscustomobject]@{Id='single_request';Name='Single request';Preset=$preset.Name;PresetStatus=$preset.Status;PresetProvenance=$preset.Provenance;Status='Completed';StartedAt=$record.StartedAt;CompletedAt=(Get-Date).ToString('o');Request=$result.Request;Response=$result.Response;Reasoning=[string]$result.ReasoningText;ReasoningSource=[string]$result.ReasoningSource;Output=$result.Text})
        $record.LastCompletedStage='single_request'; $record.Status='Completed'; $record.CompletedAt=(Get-Date).ToString('o'); $saved=Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record
        Write-Host ''; Write-Host '===== MODEL RESPONSE =====' -ForegroundColor Green; Write-Host $result.Text; Write-Host ''; Write-Host ('Run log: {0}' -f $saved.JsonPath) -ForegroundColor DarkGray
    } catch {
        $singleFailure=$_; $singleErrorMessage=$singleFailure.Exception.Message
        $singleScriptName=[string]$singleFailure.InvocationInfo.ScriptName; $singleLineNumber=0; $singleSourceLine=[string]$singleFailure.InvocationInfo.Line
        try { $singleLineNumber=[int]$singleFailure.InvocationInfo.ScriptLineNumber } catch { }
        $record.Status='Failed'; $record.ErrorMessage=$singleErrorMessage; $record.CompletedAt=(Get-Date).ToString('o')
        $saved=Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record
        try { $event=Save-LocalAIPipelineErrorEvent -WorkspaceRoot $WorkspaceRoot -ErrorMessage $singleErrorMessage -Source 'SingleRequest' -RunRecord $record -RunJsonPath $saved.JsonPath -ScriptName $singleScriptName -LineNumber $singleLineNumber -SourceLine $singleSourceLine; $record.ErrorEventJsonPath=$event.JsonPath; $record.ErrorEventTextPath=$event.TextPath; [void](Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record) } catch { Write-Host ('Could not archive single-request error event: {0}' -f $_.Exception.Message) -ForegroundColor Yellow }
        throw
    }
    [void](Read-Host 'Press Enter to return')
}
function Get-LocalAICalculationPython {
    $candidateConfigs=@(
        (Join-Path $WorkspaceRoot 'Config\RAG\EmbeddingIndex.json'),
        (Join-Path $WorkspaceRoot 'Config\RAG\RAGConfig.json')
    )
    foreach ($configPath in $candidateConfigs) {
        if (Test-Path -LiteralPath $configPath -PathType Leaf) {
            try {
                $cfg=Get-LocalAIJsonFile -Path $configPath
                if ($cfg.PSObject.Properties.Name -contains 'PythonExecutable' -and -not [string]::IsNullOrWhiteSpace([string]$cfg.PythonExecutable)) {
                    $configured=[string]$cfg.PythonExecutable
                    if (Test-Path -LiteralPath $configured -PathType Leaf) { return $configured }
                }
            } catch { }
        }
    }
    if (-not [string]::IsNullOrWhiteSpace($env:APPDATA)) {
        $embedded=Join-Path $env:APPDATA 'open-webui\python\python.exe'
        if (Test-Path -LiteralPath $embedded -PathType Leaf) { return $embedded }
    }
    $command=Get-Command python.exe -ErrorAction SilentlyContinue
    if ($null -ne $command -and (Test-Path -LiteralPath $command.Source -PathType Leaf)) { return [string]$command.Source }
    throw 'No Python executable was found for the deterministic calculation verifier. Configure PythonExecutable in Config\RAG\EmbeddingIndex.json or install the existing Open WebUI embedded Python runtime.'
}
function Get-LocalAIPropertyValue {
    param([Parameter(Mandatory=$true)]$Object,[Parameter(Mandatory=$true)][string]$Name,$Default=$null)
    if ($null -ne $Object -and $Object.PSObject.Properties.Name -contains $Name) { return $Object.$Name }
    return $Default
}
function Get-LocalAIContainedPath {
    param([Parameter(Mandatory=$true)][string]$Parent,[Parameter(Mandatory=$true)][string]$Relative,[Parameter(Mandatory=$true)][string]$Label)
    if ([string]::IsNullOrWhiteSpace($Relative) -or [System.IO.Path]::IsPathRooted($Relative)) { throw ($Label+' must be a non-empty relative path.') }
    $parentFull=[System.IO.Path]::GetFullPath($Parent)
    $candidate=[System.IO.Path]::GetFullPath((Join-Path $parentFull $Relative))
    $prefix=$parentFull.TrimEnd([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar)+[System.IO.Path]::DirectorySeparatorChar
    if (-not $candidate.StartsWith($prefix,[System.StringComparison]::OrdinalIgnoreCase)) { throw ($Label+' resolves outside its allowed root.') }
    return $candidate
}
function Invoke-LocalAIRetrieval {
    param([Parameter(Mandatory=$true)]$Settings,[Parameter(Mandatory=$true)][string]$Query,[Parameter(Mandatory=$true)][string]$RunId)
    if ($Settings.PSObject.Properties.Name -notcontains 'TopK') { $topK=2 } else { $topK=[int]$Settings.TopK }
    if ($topK -lt 1 -or $topK -gt 10) { throw 'Retrieval.TopK must be between 1 and 10 for the current local-context profile.' }
    if ([string]::IsNullOrWhiteSpace($Query)) { throw 'Retrieval query is empty.' }
    $maxQueryCharacters=12000
    if ($Settings.PSObject.Properties.Name -contains 'MaxQueryCharacters') { $maxQueryCharacters=[int]$Settings.MaxQueryCharacters }
    if ($maxQueryCharacters -lt 1000 -or $maxQueryCharacters -gt 24000) { throw 'Retrieval.MaxQueryCharacters must be between 1000 and 24000.' }
    if ($Query.Length -gt $maxQueryCharacters) { throw ('Original prompt is {0} characters, exceeding Retrieval.MaxQueryCharacters={1}. No text was shortened; add a dedicated query-decomposition stage before enabling retrieval for prompts of this size.' -f $Query.Length,$maxQueryCharacters) }
    $ragConfigPath=Join-Path $WorkspaceRoot 'Config\RAG\RAGConfig.json'
    $indexConfigPath=Join-Path $WorkspaceRoot 'Config\RAG\EmbeddingIndex.json'
    $enginePath=Join-Path $WorkspaceRoot 'Launcher\Engine\RAG\EmbeddingIndex.py'
    foreach ($requiredPath in @($ragConfigPath,$indexConfigPath,$enginePath)) {
        if (-not (Test-Path -LiteralPath $requiredPath -PathType Leaf)) { throw ('Required RAG retrieval component is missing: '+$requiredPath) }
    }
    $ragConfig=Get-LocalAIJsonFile -Path $ragConfigPath
    $indexConfig=Get-LocalAIJsonFile -Path $indexConfigPath
    $ragRootText=[string](Get-LocalAIPropertyValue -Object $config -Name 'RagRoot' -Default '')
    if ([string]::IsNullOrWhiteSpace($ragRootText)) { throw 'Config\Launcher.json has no RagRoot. Retrieval cannot determine the read-only library/index location.' }
    $ragRoot=[System.IO.Path]::GetFullPath([Environment]::ExpandEnvironmentVariables($ragRootText))
    if (-not (Test-Path -LiteralPath $ragRoot -PathType Container)) { throw ('Configured RagRoot does not exist: '+$ragRoot) }
    $workingName=[string](Get-LocalAIPropertyValue -Object $ragConfig -Name 'WorkingFolderName' -Default '')
    $workingRoot=Get-LocalAIContainedPath -Parent $ragRoot -Relative $workingName -Label 'RAG WorkingFolderName'
    if (-not (Test-Path -LiteralPath $workingRoot -PathType Container)) { throw ('RAG generated working folder does not exist: '+$workingRoot) }
    $indexDirectory=[string](Get-LocalAIPropertyValue -Object $indexConfig -Name 'IndexDirectory' -Default '')
    $indexRoot=Get-LocalAIContainedPath -Parent $workingRoot -Relative $indexDirectory -Label 'RAG IndexDirectory'
    $denseDb=Join-Path $indexRoot 'dense_index.sqlite3'
    if (-not (Test-Path -LiteralPath $denseDb -PathType Leaf)) { throw ('BGE-M3 dense index is missing: '+$denseDb) }
    $modelPath=[string](Get-LocalAIPropertyValue -Object $indexConfig -Name 'ModelPath' -Default '')
    if ([string]::IsNullOrWhiteSpace($modelPath) -or -not (Test-Path -LiteralPath $modelPath -PathType Container)) { throw 'Configured local BGE-M3 ModelPath is missing or invalid.' }
    $pythonExe=Get-LocalAICalculationPython
    # Check the existing dense/lexical index before unloading a running model.
    # The status command reads SQLite metadata only; it does not load BGE-M3.
    $statusArguments=@($enginePath,'status','--rag-config',$ragConfigPath,'--index-config',$indexConfigPath,'--rag-root',$ragRoot)
    $statusOutput=@(& $pythonExe @statusArguments 2>&1)
    $statusExit=$LASTEXITCODE
    $statusText=$statusOutput -join "`n"
    if ($statusExit -ne 0) { throw ('RAG index status preflight failed: '+$statusText) }
    if ($statusText -notmatch '(?im)^last_run_status:\s*complete\s*$') { throw 'The BGE-M3 dense index is not marked complete. No model was unloaded and no embedding model was loaded.' }
    if ($statusText -notmatch '(?im)^lexical_index_status:\s*complete\s*$') { throw 'The FTS5 lexical index is not marked complete. Rebuild the lexical index before using hybrid retrieval. No model was unloaded.' }
    $requiredModelFiles=@('model.safetensors','config.json','config_sentence_transformers.json','sentence_bert_config.json','modules.json','tokenizer.json','tokenizer_config.json','special_tokens_map.json','sentencepiece.bpe.model','1_Pooling\config.json')
    foreach ($relativeModelFile in $requiredModelFiles) { if (-not (Test-Path -LiteralPath (Join-Path $modelPath $relativeModelFile) -PathType Leaf)) { throw ('Local BGE-M3 model files are incomplete: '+(Join-Path $modelPath $relativeModelFile)+'. No model was unloaded.') } }
    $releaseRuntime=$true
    if ($Settings.PSObject.Properties.Name -contains 'ReleaseManagedRuntimeForMemory') { $releaseRuntime=[bool]$Settings.ReleaseManagedRuntimeForMemory }
    if ($releaseRuntime) {
        $runtime=Get-CurrentRuntime
        if ($runtime.Exists) {
            if (-not $runtime.SafeToManage) { throw ('BGE-M3 retrieval needs RAM headroom, but a KoboldCpp process is running without verified LocalAI ownership. Close that instance manually. No process was stopped. Details: '+$runtime.Reason) }
            if (-not (Stop-CurrentManagedRuntime -Quiet)) { throw 'The verified LocalAI-managed KoboldCpp process could not be safely released for BGE-M3 retrieval. No further pipeline stage was started.' }
        }
    }
    $retrievalRoot=Join-Path $workingRoot 'Retrieval'
    if (-not (Test-Path -LiteralPath $retrievalRoot -PathType Container)) { New-Item -ItemType Directory -Path $retrievalRoot -Force | Out-Null }
    $packetPath=Join-Path $retrievalRoot ($RunId+'_PipelineRetrieval.json')
    $logRoot=Join-Path $WorkspaceRoot 'Logs\Pipelines'
    if (-not (Test-Path -LiteralPath $logRoot -PathType Container)) { New-Item -ItemType Directory -Path $logRoot -Force | Out-Null }
    $stdoutPath=Join-Path $logRoot ($RunId+'_Retrieval.stdout.txt')
    $arguments=@($enginePath,'hybrid-search','--rag-config',$ragConfigPath,'--index-config',$indexConfigPath,'--rag-root',$ragRoot,'--top-k',[string]$topK,'--query',$Query,'--output-json',$packetPath)
    $processOutput=@(& $pythonExe @arguments 2>&1)
    $exitCode=$LASTEXITCODE
    if ($processOutput.Count -gt 0) { $processOutput | ForEach-Object { [string]$_ } | Set-Content -LiteralPath $stdoutPath -Encoding UTF8 }
    if ($exitCode -ne 0) {
        if ($processOutput.Count -gt 0) { throw ('BGE-M3 hybrid retrieval exited with code {0}: {1}. See {2}' -f $exitCode,($processOutput -join ' | '),$stdoutPath) }
        throw ('BGE-M3 hybrid retrieval exited with code {0}. See {1}' -f $exitCode,$stdoutPath)
    }
    if (-not (Test-Path -LiteralPath $packetPath -PathType Leaf)) { throw 'RAG engine returned success but did not create the retrieval packet.' }
    $packet=Get-LocalAIJsonFile -Path $packetPath
    if ([int]$packet.SchemaVersion -ne 1) { throw 'Unsupported retrieval packet schema.' }
    if (-not [string]::Equals([string]$packet.Query,$Query,[System.StringComparison]::Ordinal)) { throw 'Retrieval packet query does not exactly match the original user prompt.' }
    if ([string]::IsNullOrWhiteSpace([string]$packet.ModelFingerprint)) { throw 'Retrieval packet has no BGE-M3 model fingerprint.' }
    $results=@($packet.Results)
    $evidence=New-Object System.Collections.Generic.List[string]
    $evidence.Add('LOCAL LIBRARY EVIDENCE. Retrieval is relevance ranking, not proof of truth. Preserve source distinctions and cite the supplied source references.')
    if ($results.Count -eq 0) {
        $evidence.Add('NO MATCHING PASSAGES WERE RETURNED. Do not imply that the local library supports an answer.')
    } else {
        for ($i=0;$i -lt $results.Count;$i++) {
            $item=$results[$i]
            if ([string]::IsNullOrWhiteSpace([string]$item.chunk_id) -or [string]::IsNullOrWhiteSpace([string]$item.source_relative_path) -or [string]::IsNullOrWhiteSpace([string]$item.text)) { throw ('Retrieval result {0} is missing a chunk ID, source path or text.' -f ($i+1)) }
            $sourceName=[string]$item.source_name
            if ([string]::IsNullOrWhiteSpace($sourceName)) { $sourceName=[string]$item.filename }
            $evidence.Add(('['+($i+1)+'] SOURCE: '+$sourceName+' | PATH: '+[string]$item.source_relative_path+' | CHUNK: '+[string]$item.chunk_id+' | METHOD: '+[string]$item.retrieval_method+' | RRF: '+[string]$item.rrf_score))
            $evidence.Add([string]$item.text)
            $evidence.Add('')
        }
    }
    return [pscustomobject]@{Status=$(if ($results.Count -gt 0) {'Retrieved'} else {'NoMatches'});PacketPath=$packetPath;Query=$Query;ResultCount=$results.Count;ModelFingerprint=[string]$packet.ModelFingerprint;Mode=[string]$packet.Mode;Evidence=($evidence -join "`n");Packet=$packet;StdoutPath=$stdoutPath}
}
function Save-LocalAIBenchmarkCopy {
    param([Parameter(Mandatory=$true)]$SavedRun,[Parameter(Mandatory=$true)]$RunRecord)
    if (-not [bool]$RunRecord.BenchmarkOptIn) { return $null }
    $safePipeline=([string]$RunRecord.PipelineId -replace '[^A-Za-z0-9_-]','_')
    $safeDataset=([string]$RunRecord.BenchmarkDatasetName -replace '[^A-Za-z0-9_-]','_')
    if ([string]::IsNullOrWhiteSpace($safeDataset)) { $safeDataset='General' }
    $folder=Join-Path (Join-Path (Join-Path $WorkspaceRoot 'Logs\Benchmarks') $safeDataset) $safePipeline
    if (-not (Test-Path -LiteralPath $folder -PathType Container)) { New-Item -ItemType Directory -Path $folder -Force | Out-Null }
    $base=Join-Path $folder ([string]$RunRecord.RunId)
    $jsonPath=$base+'.json'; $textPath=$base+'.txt'
    Copy-Item -LiteralPath $SavedRun.JsonPath -Destination $jsonPath -Force
    Copy-Item -LiteralPath $SavedRun.TextPath -Destination $textPath -Force
    # Preserve the legacy dataset folder and mirror all opted-in runs into one shared engineering benchmark.
    $projectId=([string](Get-LocalAIPropertyValue -Object $RunRecord -Name 'EngineeringBenchmarkProjectId' -Default 'LocalAI_System_Engineering') -replace '[^A-Za-z0-9_-]','_')
    if ([string]::IsNullOrWhiteSpace($projectId)) { $projectId='LocalAI_System_Engineering' }
    $engineeringFolder=Join-Path (Join-Path (Join-Path (Join-Path $WorkspaceRoot 'Logs\Benchmarks') $projectId) $safeDataset) $safePipeline
    if (-not (Test-Path -LiteralPath $engineeringFolder -PathType Container)) { New-Item -ItemType Directory -Path $engineeringFolder -Force | Out-Null }
    $engineeringBase=Join-Path $engineeringFolder ([string]$RunRecord.RunId)
    $engineeringJsonPath=$engineeringBase+'.json'; $engineeringTextPath=$engineeringBase+'.txt'
    Copy-Item -LiteralPath $SavedRun.JsonPath -Destination $engineeringJsonPath -Force
    Copy-Item -LiteralPath $SavedRun.TextPath -Destination $engineeringTextPath -Force
    return [pscustomobject]@{Folder=$folder;JsonPath=$jsonPath;TextPath=$textPath;EngineeringFolder=$engineeringFolder;EngineeringJsonPath=$engineeringJsonPath;EngineeringTextPath=$engineeringTextPath}
}

function Invoke-LocalAICalculationPlan {
    param([Parameter(Mandatory=$true)][string]$RelativePlanPath,[Parameter(Mandatory=$true)][string]$RunId)
    $calcRoot=[System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot 'Config\Calculations'))
    if ([System.IO.Path]::IsPathRooted($RelativePlanPath)) { throw 'CalculationPlanPath must be relative to Config\Calculations.' }
    $planFull=[System.IO.Path]::GetFullPath((Join-Path $calcRoot $RelativePlanPath))
    $rootPrefix=$calcRoot.TrimEnd([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar)+[System.IO.Path]::DirectorySeparatorChar
    if (-not $planFull.StartsWith($rootPrefix,[System.StringComparison]::OrdinalIgnoreCase)) { throw 'CalculationPlanPath escapes Config\Calculations; refusing to execute it.' }
    if ([System.IO.Path]::GetExtension($planFull) -ne '.json' -or -not (Test-Path -LiteralPath $planFull -PathType Leaf)) { throw ('Calculation plan not found or not a JSON file: '+$planFull) }
    $verifierPath=Join-Path $WorkspaceRoot 'Launcher\Engine\CalculationVerifier.py'
    if (-not (Test-Path -LiteralPath $verifierPath -PathType Leaf)) { throw ('Deterministic calculation verifier is missing: '+$verifierPath) }
    $pythonExe=Get-LocalAICalculationPython
    $outputRoot=Join-Path $WorkspaceRoot 'Logs\Calculations\Pipelines'
    if (-not (Test-Path -LiteralPath $outputRoot -PathType Container)) { New-Item -ItemType Directory -Path $outputRoot -Force | Out-Null }
    $jsonPath=Join-Path $outputRoot ($RunId+'_CalculationVerification.json')
    $stdoutPath=Join-Path $outputRoot ($RunId+'_CalculationVerifier.stdout.txt')
    $stderrPath=Join-Path $outputRoot ($RunId+'_CalculationVerifier.stderr.txt')
    $processOutput=@(& $pythonExe $verifierPath 'verify' '--input' $planFull '--output' $jsonPath 2>&1)
    $exitCode=$LASTEXITCODE
    if ($processOutput.Count -gt 0) { $processOutput | ForEach-Object { [string]$_ } | Set-Content -LiteralPath $stdoutPath -Encoding UTF8 }
    if ($exitCode -ne 0) {
        if ($processOutput.Count -gt 0) { throw ('Calculation verifier exited with code {0}: {1}' -f $exitCode,($processOutput -join ' | ')) }
        throw ('Calculation verifier exited with code {0}. See {1}' -f $exitCode,$stdoutPath)
    }
    if (-not (Test-Path -LiteralPath $jsonPath -PathType Leaf)) { throw 'Calculation verifier returned success but did not create its structured output.' }
    $result=Get-LocalAIJsonFile -Path $jsonPath
    if ([int]$result.invalid_count -gt 0) { throw ('Calculation verifier returned {0} invalid or unsupported calculations; see {1}' -f $result.invalid_count,$jsonPath) }
    $textPath=[System.IO.Path]::ChangeExtension($jsonPath,'.txt')
    if (-not (Test-Path -LiteralPath $textPath -PathType Leaf)) { throw 'Calculation verifier did not create its readable report.' }
    # Build a compact, auditable packet for model prompts. The full report and JSON stay on disk.
    $summary=New-Object System.Collections.Generic.List[string]
    $summary.Add(('DETERMINISTIC CALCULATION VERIFICATION: {0} verified; {1} invalid/unsupported.' -f $result.verified_count,$result.invalid_count))
    foreach ($item in $result.calculations) {
        if ([string]$item.status -ne 'verified') { $summary.Add(('UNSUPPORTED {0}: {1}' -f $item.id,$item.error)); continue }
        $r=$item.result
        $line=('{0}={1} {2}' -f $item.id,$r.value,$r.unit)
        if ([decimal]$r.uncertainty_abs -ne 0) { $line+=(' (interval {0}..{1}; +/-{2})' -f $r.interval_low,$r.interval_high,$r.uncertainty_abs) }
        if ($null -ne $item.expected_check -and [string]$item.expected_check.status -eq 'MISMATCH') { $line+=(' | CLAIM MISMATCH: supplied {0} {1}; discrepancy {2} {1}' -f $item.expected_check.provided_value,$item.expected_check.provided_unit,$item.expected_check.difference_from_calculated) }
        $summary.Add($line)
    }
    $summary.Add('Arithmetic and units only. No causal interpretation. Pump output is nominal because calibration is overdue; watch correction remains approximate.')
    return [pscustomobject]@{JsonPath=$jsonPath;TextPath=$textPath;PlanPath=$planFull;Status='Verified';Context=($summary -join "`n");Result=$result}
}

function Invoke-LocalAICalculationExtraction {
    param(
        [Parameter(Mandatory=$true)][string]$SourceText,
        [Parameter(Mandatory=$true)][string]$CandidateText,
        [Parameter(Mandatory=$true)][string]$RunId
    )
    $verifierPath=Join-Path $WorkspaceRoot 'Launcher\Engine\CalculationVerifier.py'
    if (-not (Test-Path -LiteralPath $verifierPath -PathType Leaf)) { throw ('Deterministic calculation verifier is missing: '+$verifierPath) }
    if ([string]::IsNullOrWhiteSpace($SourceText) -or [string]::IsNullOrWhiteSpace($CandidateText)) { throw 'Calculation extraction requires both the exact original input and a non-empty candidate JSON response.' }
    $pythonExe=Get-LocalAICalculationPython
    $outputRoot=Join-Path $WorkspaceRoot 'Logs\Calculations\Pipelines'
    if (-not (Test-Path -LiteralPath $outputRoot -PathType Container)) { New-Item -ItemType Directory -Path $outputRoot -Force | Out-Null }
    $sourcePath=Join-Path $outputRoot ($RunId+'_CalculationExtraction_Source.txt')
    $candidatePath=Join-Path $outputRoot ($RunId+'_CalculationExtraction_Candidates.json')
    $jsonPath=Join-Path $outputRoot ($RunId+'_CalculationExtraction_Verification.json')
    $stdoutPath=Join-Path $outputRoot ($RunId+'_CalculationExtraction_Verifier.stdout.txt')
    $utf8NoBom=New-Object System.Text.UTF8Encoding -ArgumentList $false
    [System.IO.File]::WriteAllText($sourcePath,$SourceText,$utf8NoBom)
    [System.IO.File]::WriteAllText($candidatePath,$CandidateText,$utf8NoBom)
    $processOutput=@(& $pythonExe $verifierPath 'verify-extracted' '--source-file' $sourcePath '--candidate-input' $candidatePath '--output' $jsonPath 2>&1)
    $exitCode=$LASTEXITCODE
    if ($processOutput.Count -gt 0) { $processOutput | ForEach-Object { [string]$_ } | Set-Content -LiteralPath $stdoutPath -Encoding UTF8 }
    if ($exitCode -ne 0) {
        if ($processOutput.Count -gt 0) { throw ('Source-grounded calculation extraction verifier exited with code {0}: {1}' -f $exitCode,($processOutput -join ' | ')) }
        throw ('Source-grounded calculation extraction verifier exited with code {0}. See {1}' -f $exitCode,$stdoutPath)
    }
    if (-not (Test-Path -LiteralPath $jsonPath -PathType Leaf)) { throw 'Calculation extraction verifier returned success but did not create its structured output.' }
    $result=Get-LocalAIJsonFile -Path $jsonPath
    $textPath=[System.IO.Path]::ChangeExtension($jsonPath,'.txt')
    if (-not (Test-Path -LiteralPath $textPath -PathType Leaf)) { throw 'Calculation extraction verifier did not create its readable report.' }
    $summary=New-Object System.Collections.Generic.List[string]
    $summary.Add(('SOURCE-GROUNDED NUMERICAL CLAIM CHECK: {0} candidates; {1} arithmetic calculations; {2} ambiguous/not calculated; {3} unsupported; {4} reported mismatches.' -f $result.candidate_count,$result.verified_count,$result.ambiguous_count,$result.invalid_count,$result.mismatch_count))
    $summary.Add('Important: source quotations, explicit numeric literals, units and arithmetic are checked. The extractor-proposed mathematical relationship itself is NOT independently validated; results are conditional on that proposed relationship.')
    if (@($result.calculations).Count -eq 0 -and @($result.unresolved_claims).Count -eq 0) {
        $summary.Add('No arithmetic claim candidates or unresolved arithmetic claims were extracted. No numerical calculation was performed.')
    } else {
        foreach ($item in $result.calculations) {
            if ([string]$item.status -ne 'verified') {
                $summary.Add(('UNSUPPORTED / NOT CALCULATED {0}: {1}' -f $item.id,$item.error))
                continue
            }
            $r=$item.result
            $line=('{0}={1} {2} (conditional on model-proposed {3})' -f $item.id,$r.value,$r.unit,$item.operation)
            if ([decimal]$r.uncertainty_abs -ne 0) { $line+=(' interval {0}..{1}; +/-{2}' -f $r.interval_low,$r.interval_high,$r.uncertainty_abs) }
            if ($null -ne $item.expected_check -and [string]$item.expected_check.status -eq 'MISMATCH') { $line+=(' | REPORTED CLAIM MISMATCH: {0} {1}; difference {2} {1}' -f $item.expected_check.provided_value,$item.expected_check.provided_unit,$item.expected_check.difference_from_calculated) }
            elseif ($null -ne $item.expected_check -and [string]$item.expected_check.status -eq 'MATCH') { $line+=' | Reported value matches arithmetic.' }
            $summary.Add($line)
        }
        foreach ($item in $result.unresolved_claims) {
            $summary.Add(('AMBIGUOUS / NOT CALCULATED {0}: {1}' -f $item.id,$item.reason))
        }
    }
    if (@($result.unassigned_numeric_literals).Count -gt 0) {
        $summary.Add(('Unassigned numeric literals (may include dates, times, IDs or values not requiring arithmetic): {0}' -f (($result.unassigned_numeric_literals | Select-Object -First 30) -join ', ')))
    }
    $summary.Add('Do not infer causality, select hypotheses or treat missing extraction candidates as proof that no other numerical claim exists.')
    return [pscustomobject]@{
        JsonPath=$jsonPath;TextPath=$textPath;SourcePath=$sourcePath;CandidatePath=$candidatePath;
        Status='CompletedWithSourceGrounding';Context=($summary -join "`n");Result=$result
    }
}

function Invoke-PipelineDefinition {
    param([string]$PipelineId='', [AllowNull()][string]$InputTextOverride=$null,[string]$BenchmarkPresetSetId='', [string]$BenchmarkCampaignId='', [string]$BenchmarkConditionRole='', [string]$BenchmarkCampaignJobId='', [int]$BenchmarkReplicationIndex=1, [switch]$NonInteractiveBenchmarkRun)
    $ctx = $null
    try { $ctx = Get-ActiveContextAndProfile } catch { }
    $allDefinitionFiles=@(Get-ChildItem -LiteralPath $pipelineRoot -Filter '*.json' -File | Sort-Object Name)
    $normalDefinitionFiles=New-Object System.Collections.ArrayList
    foreach ($candidateFile in $allDefinitionFiles) {
        try {
            $candidateDefinition=Get-LocalAIJsonFile -Path $candidateFile.FullName
            if (-not [bool](Get-LocalAIPropertyValue -Object $candidateDefinition -Name 'BenchmarkOnly' -Default $false)) { [void]$normalDefinitionFiles.Add($candidateFile) }
        } catch { [void]$normalDefinitionFiles.Add($candidateFile) }
    }
    $files=@($normalDefinitionFiles.ToArray())
    if ((@($files)).Count -eq 0) { Write-Host 'No pipeline definitions found.' -ForegroundColor Yellow; [void](Read-Host 'Press Enter'); return }
    if ($ctx) { Write-Host ('Currently loaded model: {0}' -f $ctx.Context.ModelFile) -ForegroundColor Green }
    else { Write-Host 'No active model detected. Pipelines with explicit stage model paths can load their own models.' -ForegroundColor DarkGray }
    $definition=$null
    if ([string]::IsNullOrWhiteSpace($PipelineId)) {
        Write-Host ''; Write-Host 'Available pipelines' -ForegroundColor Cyan
        for ($i=0;$i -lt (@($files)).Count;$i++) { try { $item=Get-LocalAIJsonFile -Path $files[$i].FullName; Write-Host (' {0}. {1} - {2}' -f ($i+1),$item.Name,$item.Description) } catch { Write-Host (' {0}. {1} (invalid JSON: {2})' -f ($i+1),$files[$i].Name,$_.Exception.Message) -ForegroundColor Yellow } }
        Write-Host ' 0. Back'; $choice=Read-Host 'Pipeline number'; if ($choice -eq '0') { return }; if ($choice -notmatch '^\d+$') { throw 'Invalid pipeline selection.' }
        $index=[int]$choice-1; if ($index -lt 0 -or $index -ge (@($files)).Count) { throw 'Invalid pipeline selection.' }
        $definition=Get-LocalAIJsonFile -Path $files[$index].FullName
    } else {
        $pipelineMatches=New-Object System.Collections.ArrayList
        foreach ($file in $allDefinitionFiles) { try { $candidate=Get-LocalAIJsonFile -Path $file.FullName; if ([string]::Equals([string]$candidate.Id,$PipelineId,[System.StringComparison]::OrdinalIgnoreCase)) { [void]$pipelineMatches.Add($candidate) } } catch { } }
        if ($pipelineMatches.Count -ne 1) { throw ('Recovery pipeline lookup expected one definition with Id {0}; found {1}.' -f $PipelineId,$pipelineMatches.Count) }
        $definition=$pipelineMatches[0]
    }
    if ([int]$definition.SchemaVersion -ne 1) { throw 'Unsupported pipeline SchemaVersion.' }
    if ([string]$definition.ModelBinding -notin @('ActiveKoboldCppModel','StageSpecificKoboldCppModels')) { throw 'Unsupported ModelBinding. Use ActiveKoboldCppModel or StageSpecificKoboldCppModels.' }
    if ($null -eq $definition.Stages -or (@($definition.Stages)).Count -eq 0) { throw 'Pipeline contains no stages.' }
    $stageIdPositions=@{}
    for ($contractIndex=0;$contractIndex -lt (@($definition.Stages)).Count;$contractIndex++) {
        $contractStage=$definition.Stages[$contractIndex]
        $contractStageId=[string]$contractStage.Id
        if ([string]::IsNullOrWhiteSpace($contractStageId) -or $contractStageId -notmatch '^[A-Za-z0-9_-]{1,100}$') { throw 'Every stage requires a safe non-empty Id.' }
        if ($stageIdPositions.ContainsKey($contractStageId)) { throw ('Duplicate stage Id: '+$contractStageId) }
        $stageIdPositions[$contractStageId]=$contractIndex
        $hasOutputValidation=($contractStage.PSObject.Properties.Name -contains 'OutputValidation' -and $null -ne $contractStage.OutputValidation -and [bool](Get-LocalAIPropertyValue -Object $contractStage.OutputValidation -Name 'Enabled' -Default $false))
        $hasPassGate=($contractStage.PSObject.Properties.Name -contains 'PassGate' -and $null -ne $contractStage.PassGate -and [bool](Get-LocalAIPropertyValue -Object $contractStage.PassGate -Name 'Enabled' -Default $false))
        if (($hasOutputValidation -or $hasPassGate) -and -not (Test-Path -LiteralPath $outputValidatorPath -PathType Leaf)) { throw 'This pipeline declares deterministic output contracts, but Launcher\Engine\PipelineOutputValidator.ps1 is missing.' }
        if ($hasOutputValidation) { [void](Assert-LocalAIOutputValidationSettings -Settings $contractStage.OutputValidation -StageId $contractStageId) }
        if ($hasPassGate) {
            [void](Assert-LocalAIPassGateSettings -Settings $contractStage.PassGate -StageId $contractStageId)
            foreach ($upstreamId in @($contractStage.PassGate.UpstreamValidationStages)) {
                if (-not $stageIdPositions.ContainsKey([string]$upstreamId)) { throw ('PassGate on {0} references an unknown or later stage: {1}' -f $contractStageId,$upstreamId) }
                if ([int]$stageIdPositions[[string]$upstreamId] -ge $contractIndex) { throw ('PassGate on {0} must reference earlier stages only: {1}' -f $contractStageId,$upstreamId) }
                $upstreamStage=$definition.Stages[[int]$stageIdPositions[[string]$upstreamId]]
                if ($upstreamStage.PSObject.Properties.Name -notcontains 'OutputValidation' -or -not [bool](Get-LocalAIPropertyValue -Object $upstreamStage.OutputValidation -Name 'Enabled' -Default $false)) { throw ('PassGate upstream stage {0} has no enabled OutputValidation contract.' -f $upstreamId) }
            }
        }
    }
    $calculationExtractionEnabled=$false
    $calculationExtractionStageId=''
    if ($definition.PSObject.Properties.Name -contains 'CalculationExtraction' -and $null -ne $definition.CalculationExtraction) {
        $calculationExtractionSettings=$definition.CalculationExtraction
        $calculationExtractionEnabled=[bool](Get-LocalAIPropertyValue -Object $calculationExtractionSettings -Name 'Enabled' -Default $false)
        if ($calculationExtractionEnabled) {
            $calculationExtractionStageId=[string](Get-LocalAIPropertyValue -Object $calculationExtractionSettings -Name 'StageId' -Default '')
            if ([string]::IsNullOrWhiteSpace($calculationExtractionStageId)) { throw 'CalculationExtraction.Enabled requires a StageId.' }
            if ($definition.PSObject.Properties.Name -contains 'CalculationPlanPath' -and -not [string]::IsNullOrWhiteSpace([string]$definition.CalculationPlanPath)) { throw 'A pipeline cannot enable both a fixed CalculationPlanPath and dynamic CalculationExtraction. Use one explicit source of calculation candidates.' }
            if ([string]$definition.Stages[0].Id -ne $calculationExtractionStageId) { throw 'The CalculationExtraction stage must be the first pipeline stage so calculation verification completes before the analytical chain.' }
            if (@($definition.Stages | Where-Object { [string]$_.Id -eq $calculationExtractionStageId }).Count -ne 1) { throw 'CalculationExtraction.StageId must identify exactly one stage.' }
        }
    }
    $benchmarkOptIn=$false
    $benchmarkDataset=''
    if ($definition.PSObject.Properties.Name -contains 'BenchmarkLogging' -and $null -ne $definition.BenchmarkLogging) {
        $benchmarkSettings=$definition.BenchmarkLogging
        $benchmarkEnabled=[bool](Get-LocalAIPropertyValue -Object $benchmarkSettings -Name 'Enabled' -Default $false)
        $promptForOptIn=[bool](Get-LocalAIPropertyValue -Object $benchmarkSettings -Name 'PromptForOptIn' -Default $true)
        $benchmarkDataset=[string](Get-LocalAIPropertyValue -Object $benchmarkSettings -Name 'DatasetName' -Default 'General')
        if ($NonInteractiveBenchmarkRun) { $benchmarkOptIn=$benchmarkEnabled }
        elseif ($benchmarkEnabled -and $promptForOptIn) {
            Write-Host ''
            Write-Host 'Benchmark copy is separate from the normal immutable run archive.' -ForegroundColor DarkGray
            $benchmarkAnswer=Read-Host 'Add this run to the comparison benchmark? (Y/N)'
            $benchmarkOptIn=($benchmarkAnswer -match '^(?i)y(es)?$')
        } elseif ($benchmarkEnabled) { $benchmarkOptIn=$true }
    }
    # A typed [string] parameter with a default of $null can appear as an empty
    # string under Windows PowerShell 5.1 even when the caller omitted it.
    # Detect explicit binding through PSBoundParameters instead of comparing
    # the value with $null.
    $hasInputOverride = $PSBoundParameters.ContainsKey('InputTextOverride')
    if ($hasInputOverride) {
        $inputText = [string]$InputTextOverride
        if ([string]::IsNullOrWhiteSpace($inputText)) { throw 'The supplied pipeline input override is empty.' }
    }
    elseif ($definition.PSObject.Properties.Name -contains 'DefaultInputFile' -and -not [string]::IsNullOrWhiteSpace([string]$definition.DefaultInputFile)) {
        $defaultInputRelative = [string]$definition.DefaultInputFile
        if ([System.IO.Path]::IsPathRooted($defaultInputRelative)) { throw 'DefaultInputFile must be relative to the LocalAI workspace.' }
        $defaultInputFull = [System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot $defaultInputRelative))
        $workspacePrefix = $WorkspaceRoot.TrimEnd([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar) + [System.IO.Path]::DirectorySeparatorChar
        if (-not $defaultInputFull.StartsWith($workspacePrefix,[System.StringComparison]::OrdinalIgnoreCase)) { throw 'DefaultInputFile escapes the LocalAI workspace; refusing to load it.' }
        if (-not (Test-Path -LiteralPath $defaultInputFull -PathType Leaf)) { throw ('Pipeline default input file not found: {0}' -f $defaultInputFull) }
        $inputText = [System.IO.File]::ReadAllText($defaultInputFull,[System.Text.Encoding]::UTF8)
        if ([string]::IsNullOrWhiteSpace($inputText)) { throw ('Pipeline default input file is empty: {0}' -f $defaultInputFull) }
        Write-Host ('Loaded pipeline default input: {0} ({1} characters)' -f $defaultInputRelative,$inputText.Length) -ForegroundColor Green
    }
    else { $inputText=Read-UserInputText }
    $record=New-RunRecord -Name ([string]$definition.Name) -Model 'Multi-model pipeline' -ModelFile '' -ProfileId 'multi-model' -ProfileName 'Stage-specific model profiles' -BenchmarkCampaignJobId $BenchmarkCampaignJobId -BenchmarkReplicationIndex $BenchmarkReplicationIndex
    $record.PipelineId=[string]$definition.Id
    $record.BenchmarkCampaignId=$BenchmarkCampaignId
    $record.BenchmarkPresetSetId=$BenchmarkPresetSetId
    $record.BenchmarkConditionRole=$BenchmarkConditionRole
    $script:LastPipelineRunId=[string]$record.RunId
    $script:LastPipelineRunJsonPath=''
    $record.PipelinePurpose=if ($definition.PSObject.Properties.Name -contains 'PipelinePurpose') {[string]$definition.PipelinePurpose} else {[string]$definition.Description}
    $record.OriginalInput=$inputText
    $record.BenchmarkOptIn=$benchmarkOptIn; $record.BenchmarkDatasetName=$benchmarkDataset
    $record.EngineeringBenchmarkTrack=if ([string]::IsNullOrWhiteSpace($benchmarkDataset)) {'General'} else {$benchmarkDataset}
    if ($definition.PSObject.Properties.Name -contains 'EngineeringBenchmark' -and $null -ne $definition.EngineeringBenchmark) {
        $record.EngineeringBenchmarkProjectId=[string](Get-LocalAIPropertyValue -Object $definition.EngineeringBenchmark -Name 'ProjectId' -Default 'LocalAI_System_Engineering')
        $record.EngineeringBenchmarkTrack=[string](Get-LocalAIPropertyValue -Object $definition.EngineeringBenchmark -Name 'Track' -Default $record.EngineeringBenchmarkTrack)
        $record.EngineeringBenchmarkExperimentId=[string](Get-LocalAIPropertyValue -Object $definition.EngineeringBenchmark -Name 'ExperimentId' -Default '')
        $record.EngineeringBenchmarkHypothesis=[string](Get-LocalAIPropertyValue -Object $definition.EngineeringBenchmark -Name 'Hypothesis' -Default '')
    }
    if ($record.EngineeringBenchmarkProjectId -notmatch '^[A-Za-z0-9_-]{1,64}$') { throw 'EngineeringBenchmark.ProjectId must use 1..64 letters, numbers, underscores or hyphens.' }
    $record.CalculationExtractionEnabled=$calculationExtractionEnabled
    if ($calculationExtractionEnabled) { $record.CalculationExtractionStageId=$calculationExtractionStageId; $record.CalculationExtractionStatus='Pending' }
    $stageOutputs=@{}; $stageReasoning=@{}; $stageValidationReports=@{}; $stageValidationResults=@{}; $previousOutput=''; $previousReasoning=''; $resolvedStageModelFiles=@{}; $calculationContext=''; $retrievedEvidence=''
    try {
    if (-not (Test-Path -LiteralPath $runtimeManagerPath -PathType Leaf)) { throw 'Runtime Manager is not installed. Apply the multi-model pipeline update first.' }
    # Load the same safety-checked Runtime Manager functions used by its interactive module.
    . $runtimeManagerPath -WorkspaceRoot $WorkspaceRoot -ModuleRoot (Split-Path -Parent $runtimeManagerPath) -LibraryMode

    # Load declared pipeline reference files once, before any model is stopped or started.
    # ReferenceFiles maps safe short keys to workspace-relative UTF-8 text files.
    $referenceTexts=@{}
    if ($definition.PSObject.Properties.Name -contains 'ReferenceFiles' -and $null -ne $definition.ReferenceFiles) {
        $workspacePrefixForRefs=$WorkspaceRoot.TrimEnd([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar) + [System.IO.Path]::DirectorySeparatorChar
        foreach ($referenceProperty in $definition.ReferenceFiles.PSObject.Properties) {
            $referenceKey=[string]$referenceProperty.Name
            $referenceRelative=[string]$referenceProperty.Value
            if ($referenceKey -notmatch '^[A-Za-z0-9_-]{1,64}$') { throw ('Invalid pipeline reference key: {0}' -f $referenceKey) }
            if ([string]::IsNullOrWhiteSpace($referenceRelative) -or [System.IO.Path]::IsPathRooted($referenceRelative)) { throw ('Reference file {0} must use a non-empty workspace-relative path.' -f $referenceKey) }
            $referenceFull=[System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot $referenceRelative))
            if (-not $referenceFull.StartsWith($workspacePrefixForRefs,[System.StringComparison]::OrdinalIgnoreCase)) { throw ('Reference file {0} escapes the LocalAI workspace.' -f $referenceKey) }
            if (-not (Test-Path -LiteralPath $referenceFull -PathType Leaf)) { throw ('Pipeline reference file not found: {0}' -f $referenceRelative) }
            $referenceText=[System.IO.File]::ReadAllText($referenceFull,[System.Text.Encoding]::UTF8)
            if ([string]::IsNullOrWhiteSpace($referenceText)) { throw ('Pipeline reference file is empty: {0}' -f $referenceRelative) }
            $referenceTexts[$referenceKey]=$referenceText
            $record.ReferenceFilesLoaded=@($record.ReferenceFilesLoaded)+@([pscustomobject]@{Key=$referenceKey;Path=$referenceRelative;CharacterCount=$referenceText.Length})
            Write-Host ('Loaded pipeline reference: {0} ({1} characters)' -f $referenceRelative,$referenceText.Length) -ForegroundColor DarkGray
        }
    }

    # Preflight all stage targets and generation presets before stopping or loading any model.
    $plannedModelFile = if ($ctx) { [string]$ctx.Context.ModelFile } else { '' }
    $preflight = @()
    $resolvedStageModelFiles = @{}
    foreach ($stage in $definition.Stages) {
        if ([string]::IsNullOrWhiteSpace([string]$stage.Id)) { throw 'Every stage requires an Id.' }
        $record.LastAttemptedStage=[string]$stage.Id
        $systemPrompt=[string]$stage.SystemPrompt; $template=[string]$stage.UserPromptTemplate
        if ([string]::IsNullOrWhiteSpace($systemPrompt) -or [string]::IsNullOrWhiteSpace($template)) { throw ('Stage {0} requires SystemPrompt and UserPromptTemplate.' -f $stage.Id) }
        $hasModelFile = ($stage.PSObject.Properties.Name -contains 'ModelFile' -and -not [string]::IsNullOrWhiteSpace([string]$stage.ModelFile))
        $hasModelProfileId = ($stage.PSObject.Properties.Name -contains 'ModelProfileId' -and -not [string]::IsNullOrWhiteSpace([string]$stage.ModelProfileId))
        if ($hasModelFile -and $hasModelProfileId) { throw ('Stage {0} must use either ModelFile or ModelProfileId, not both.' -f $stage.Id) }
        if ($hasModelFile) {
            $plannedModelFile=[string]$stage.ModelFile
            if ([System.IO.Path]::IsPathRooted($plannedModelFile)) { throw ('Stage {0} ModelFile must be workspace-relative.' -f $stage.Id) }
        } elseif ($hasModelProfileId) {
            $profileDefinition=Get-LocalAIModelProfileDefinitionById -WorkspaceRoot $WorkspaceRoot -ProfileId ([string]$stage.ModelProfileId)
            $plannedModelFile=Resolve-LocalAIModelFileForProfile -WorkspaceRoot $WorkspaceRoot -ProfileDefinition $profileDefinition
        }
        if ([string]::IsNullOrWhiteSpace($plannedModelFile)) { throw ('Stage {0} has no ModelFile, ModelProfileId, or active model to inherit.' -f $stage.Id) }
        $plannedContext=[pscustomobject]@{ModelFile=$plannedModelFile}
        try { [void](Test-TargetModelFile -ModelFile $plannedModelFile) }
        catch {
            $targetPreflightError=$_.Exception.Message
            if ($targetPreflightError -match '(?i)launch profile') {
                throw ('Preflight rejected stage {0}: {1} The model was not switched and no generation request was sent. Verify that the Runtime Manager has launch-profile registration support, or load this exact GGUF once through LocalAI > KoboldCpp to register its launch profile.' -f $stage.Id,$targetPreflightError)
            }
            throw
        }
        $plannedProfile=Get-LocalAIModelGenerationProfile -WorkspaceRoot $WorkspaceRoot -ModelContext $plannedContext
        if ($hasModelProfileId -and -not [string]::Equals([string]$plannedProfile.Profile.Id,[string]$stage.ModelProfileId,[System.StringComparison]::OrdinalIgnoreCase)) { throw ('Stage {0} resolved to profile {1}, not requested profile {2}.' -f $stage.Id,$plannedProfile.Profile.Id,$stage.ModelProfileId) }
        $plannedPreset=Get-LocalAIPipelineBenchmarkPreset -Definition $definition -ModelProfile $plannedProfile.Profile -PresetId ([string]$stage.GenerationPreset) -PresetSetId $BenchmarkPresetSetId
        $resolvedStageModelFiles[[string]$stage.Id]=$plannedModelFile
        $preflight += [pscustomobject]@{StageId=[string]$stage.Id;ModelFile=$plannedModelFile;Profile=$plannedProfile.Profile;ProfilePath=$plannedProfile.Path;PresetId=[string]$plannedPreset.Id}
    }
    if ([string]$definition.ModelBinding -eq 'StageSpecificKoboldCppModels') {
        foreach ($stage in $definition.Stages) {
            $hasFile=($stage.PSObject.Properties.Name -contains 'ModelFile' -and -not [string]::IsNullOrWhiteSpace([string]$stage.ModelFile))
            $hasProfile=($stage.PSObject.Properties.Name -contains 'ModelProfileId' -and -not [string]::IsNullOrWhiteSpace([string]$stage.ModelProfileId))
            if (-not ($hasFile -or $hasProfile)) { throw ('StageSpecificKoboldCppModels requires ModelFile or ModelProfileId on every stage. Missing on {0}.' -f $stage.Id) }
        }
    }

    if ($definition.PSObject.Properties.Name -contains 'Retrieval' -and $null -ne $definition.Retrieval -and [bool](Get-LocalAIPropertyValue -Object $definition.Retrieval -Name 'Enabled' -Default $false)) {
        $retrievalConsumerCount=@($definition.Stages | Where-Object { ([string]$_.UserPromptTemplate).Contains('{{retrieved_evidence}}') }).Count
        if ($retrievalConsumerCount -eq 0) { throw 'Retrieval is enabled, but no stage UserPromptTemplate contains {{retrieved_evidence}}. Refusing to spend CPU/RAM on evidence that no model will receive.' }
        $record.LastAttemptedStage='shared_library_retrieval'
        Write-Host 'Running shared BGE-M3 + FTS5 hybrid retrieval before model generation.' -ForegroundColor Cyan
        $retrievalResult=Invoke-LocalAIRetrieval -Settings $definition.Retrieval -Query $inputText -RunId ([string]$record.RunId)
        $retrievedEvidence=[string]$retrievalResult.Evidence
        $record.RetrievalStatus=[string]$retrievalResult.Status
        $record.RetrievalPacketPath=[string]$retrievalResult.PacketPath
        $record.RetrievalQuery=[string]$retrievalResult.Query
        $record.RetrievalResultCount=[int]$retrievalResult.ResultCount
        $record.RetrievalModelFingerprint=[string]$retrievalResult.ModelFingerprint
        $record.RetrievalStdoutPath=[string]$retrievalResult.StdoutPath
        [void](Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record)
        Write-Host ('Retrieval status: {0}; passages: {1}; packet: {2}' -f $retrievalResult.Status,$retrievalResult.ResultCount,$retrievalResult.PacketPath) -ForegroundColor Green
    }

    if ($definition.PSObject.Properties.Name -contains 'CalculationPlanPath' -and -not [string]::IsNullOrWhiteSpace([string]$definition.CalculationPlanPath)) {
        $record.CalculationPlanPath=[string]$definition.CalculationPlanPath
        $record.LastAttemptedStage='calculation_preflight'
        Write-Host ('Running deterministic calculation plan: {0}' -f $definition.CalculationPlanPath) -ForegroundColor Cyan
        $calculationResult=Invoke-LocalAICalculationPlan -RelativePlanPath ([string]$definition.CalculationPlanPath) -RunId ([string]$record.RunId)
        $calculationContext=[string]$calculationResult.Context
        $record.CalculationVerificationJsonPath=[string]$calculationResult.JsonPath
        $record.CalculationVerificationTextPath=[string]$calculationResult.TextPath
        $record.CalculationVerificationStatus=[string]$calculationResult.Status
        [void](Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record)
        Write-Host ('Calculation verification complete: {0} verified; report: {1}' -f $calculationResult.Result.verified_count,$calculationResult.TextPath) -ForegroundColor Green
    }
    $stageCount=@($definition.Stages).Count
        $stageIndex=0
        foreach ($stage in $definition.Stages) {
            $stageIndex++
            $record.LastAttemptedStage=[string]$stage.Id
            [void](Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record)
            $targetModelFile = [string]$resolvedStageModelFiles[[string]$stage.Id]
            $stageContextTokens=0;$approval=$null
            if (-not [string]::IsNullOrWhiteSpace($targetModelFile)) {
                Write-Host ''; Write-Host ('Preparing model for stage: {0}' -f $stage.Name) -ForegroundColor Cyan
                if($stage.PSObject.Properties.Name -contains 'ContextPlan' -and $null -ne $stage.ContextPlan){
                    $stageContextTokens=[int](Get-LocalAIPropertyValue -Object $stage.ContextPlan -Name 'ContextTokens' -Default 0)
                    if($stageContextTokens -gt 0){$approval=Assert-LocalAIContextMemoryApproval -WorkspaceRoot $WorkspaceRoot -ModelFile $targetModelFile -ContextTokens $stageContextTokens}
                }
                if (-not (Start-OrSwitchModel -TargetModelFile $targetModelFile -ContextOverrideTokens $stageContextTokens -Quiet)) {
                    throw ('Runtime Manager could not safely load/verify target model for stage {0}: {1}' -f $stage.Id,$targetModelFile)
                }
            }
            $ctx=Get-ActiveContextAndProfile
            if (-not [string]::IsNullOrWhiteSpace($targetModelFile) -and -not [string]::Equals([string]$ctx.Context.ModelFile,$targetModelFile,[System.StringComparison]::OrdinalIgnoreCase)) { throw ('Active GGUF does not match stage {0} target. No request was sent.' -f $stage.Id) }
            $runtimeCheck=Get-CurrentRuntime
            if (-not $runtimeCheck.ApiReady -or -not $runtimeCheck.SafeToManage -or -not $runtimeCheck.State -or -not [string]::Equals([string]$runtimeCheck.State.ModelFile,[string]$ctx.Context.ModelFile,[System.StringComparison]::OrdinalIgnoreCase)) { throw ('Runtime ownership or model identity verification failed before stage {0}. No generation request was sent.' -f $stage.Id) }
            $profile=$ctx.Profile; $modelId=$ctx.Context.ModelId
            $preset=Get-LocalAIPipelineBenchmarkPreset -Definition $definition -ModelProfile $profile -PresetId ([string]$stage.GenerationPreset) -PresetSetId $BenchmarkPresetSetId
            $template=[string]$stage.UserPromptTemplate
            $handoffLimits=$null
            if ($stage.PSObject.Properties.Name -contains 'HandoffTokenLimits') { $handoffLimits=$stage.HandoffTokenLimits }
            $userPrompt=Expand-LocalAIPromptTemplate -Template $template -InputText $inputText -PreviousOutput $previousOutput -PreviousReasoning $previousReasoning -StageOutputs $stageOutputs -StageReasoning $stageReasoning -HandoffTokenLimits $handoffLimits -BaseUrl $baseUrl -VerifiedCalculations $calculationContext -RetrievedEvidence $retrievedEvidence -ReferenceTexts $referenceTexts -StageValidationReports $stageValidationReports
            if ([regex]::IsMatch($userPrompt,'\{\{stage_validation:[A-Za-z0-9_-]+\}\}')) { throw ('Stage {0} contains an unresolved stage_validation placeholder. A required validation report is missing.' -f $stage.Id) }
            $maxTokens=768; if ($stage.PSObject.Properties.Name -contains 'MaxTokens' -and $stage.MaxTokens) { $maxTokens=[int]$stage.MaxTokens }
            $contextConfig=$null
            if ($definition.PSObject.Properties.Name -contains 'ContextManager') { $contextConfig=$definition.ContextManager }
            $safetyMargin=192; $minimumOutput=192
            if ($null -ne $contextConfig) {
                if ($contextConfig.PSObject.Properties.Name -contains 'SafetyMarginTokens') { $safetyMargin=[int]$contextConfig.SafetyMarginTokens }
                if ($contextConfig.PSObject.Properties.Name -contains 'MinimumOutputTokens') { $minimumOutput=[int]$contextConfig.MinimumOutputTokens }
            }
            if ($stage.PSObject.Properties.Name -contains 'MinimumOutputTokens' -and $stage.MinimumOutputTokens) { $minimumOutput=[int]$stage.MinimumOutputTokens }
            $nextStageName='Final user-facing stage'
            if ($stageIndex -lt $stageCount) { $nextStageName=[string]$definition.Stages[$stageIndex].Name }
            $systemPrompt=New-LocalAIPipelineStageSystemPrompt -Definition $definition -Stage $stage -StageIndex $stageIndex -StageCount $stageCount -MaxTokens $maxTokens -NextStageName $nextStageName
            Write-Host ('Running stage {0}/{1}: {2} [{3}; {4}; {5}]' -f $stageIndex,$stageCount,$stage.Name,$profile.Name,$preset.Name,$preset.Status) -ForegroundColor Cyan
            if ($null -ne $handoffLimits) { Write-Host ('Handoff limits: {0}' -f (($handoffLimits.PSObject.Properties | ForEach-Object { '{0}={1}' -f $_.Name,$_.Value }) -join '; ')) -ForegroundColor DarkGray }
            $stageStarted=(Get-Date).ToString('o')
            $stageReasoningRequired=$false; $stageReasoningHandoffOnly=$false
            if ($stage.PSObject.Properties.Name -contains 'ReasoningRequired') { $stageReasoningRequired=[bool]$stage.ReasoningRequired }
            if ($stage.PSObject.Properties.Name -contains 'ReasoningHandoffOnly') { $stageReasoningHandoffOnly=[bool]$stage.ReasoningHandoffOnly }
            $stageRecord=[pscustomobject]@{
                ResourceStartSample=$null;ResourceEndSample=$null;ResourceSamplePath='';ContextOverrideTokens=0;ContextMemoryApprovalId='';RepairAttempts=@()
                Id=[string]$stage.Id;Name=[string]$stage.Name;StageRole=[string]$stage.StageRole;OutputContract=[string]$stage.OutputContract;StageIndex=$stageIndex;StageCount=$stageCount;NextStageName=$nextStageName;SystemPrompt=$systemPrompt;Model=$modelId;ModelFile=$ctx.Context.ModelFile;ModelProfile=$profile.Name;ModelProfileId=$profile.Id;ProcessId=$ctx.Context.ProcessId
                Reasoning='';ReasoningSource='';ReasoningRequired=$stageReasoningRequired;ReasoningHandoffOnly=$stageReasoningHandoffOnly;ReasoningTraceMissing=$false;Preset=$preset.Name;PresetId=$preset.Id;PresetStatus=$preset.Status;PresetProvenance=$preset.Provenance;Status='Running';StartedAt=$stageStarted;CompletedAt=$null;Request=$null;Response=$null;Output='';ErrorMessage=$null;ErrorBody=$null;HttpStatus=$null
                PromptTokens=$null;ContextLimitTokens=$null;SafetyMarginTokens=$safetyMargin;RequestedMaxTokens=$maxTokens;AppliedMaxTokens=$null;FinishReason=$null;Truncated=$false;HandoffTokenLimits=$handoffLimits;ExpandedUserPrompt=$userPrompt;ThermalPacingDecision=$null;ThermalPacingWait=$null
                CalculationExtractionStatus=$null;CalculationExtractionJsonPath=$null;OutputValidation=$null;PassGate=$null;EffectiveHandoffOutput=''
            }
            $record.Stages=@($record.Stages)+@($stageRecord); $record.LastAttemptedStage=[string]$stage.Id
            if($stageContextTokens -gt 0){$stageRecord.ContextOverrideTokens=$stageContextTokens;$stageRecord.ContextMemoryApprovalId=[string]$approval.ApprovalId}
            if(Get-Command Get-LocalAIResourceSample -ErrorAction SilentlyContinue){
                $stageRecord.ResourceStartSample=Get-LocalAIResourceSample -WorkspaceRoot $WorkspaceRoot -Label ('{0}:Start' -f $stage.Id) -ProcessIds @([int]$ctx.Context.ProcessId)
                $stageRecord.ResourceSamplePath=Save-LocalAIResourceSample -WorkspaceRoot $WorkspaceRoot -Sample $stageRecord.ResourceStartSample -RunId ([string]$record.RunId)
            }
            [void](Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record)
            try {
                $result=Invoke-LocalAIChatCompletion -BaseUrl $baseUrl -ModelId $modelId -SystemPrompt $systemPrompt -UserPrompt $userPrompt -Preset $preset -ModelProfile $profile -MaxTokens $maxTokens -ApiKey $apiKey -SafetyMarginTokens $safetyMargin -MinimumOutputTokens $minimumOutput -RequireFullOutputBudget:$NonInteractiveBenchmarkRun
            } catch {
                $failure=$_.Exception
                $stageRecord.Status='Failed'; $stageRecord.CompletedAt=(Get-Date).ToString('o'); $stageRecord.ErrorMessage=$failure.Message
                try { if ($failure.Data.Contains('Request')) { $stageRecord.Request=$failure.Data['Request'] } } catch { }
                try { if ($failure.Data.Contains('HttpStatus')) { $stageRecord.HttpStatus=$failure.Data['HttpStatus'] } } catch { }
                try { if ($failure.Data.Contains('ResponseBody')) { $stageRecord.ErrorBody=$failure.Data['ResponseBody'] } } catch { }
                try { if ($failure.Data.Contains('StrictBudgetPreflight')) { $stageRecord | Add-Member -NotePropertyName StrictBudgetPreflight -NotePropertyValue $failure.Data['StrictBudgetPreflight'] -Force } } catch { }
                try { if ($failure.Data.Contains('PromptTokens')) { $stageRecord.PromptTokens=$failure.Data['PromptTokens'] } } catch { }
                try { if ($failure.Data.Contains('ContextLimitTokens')) { $stageRecord.ContextLimitTokens=$failure.Data['ContextLimitTokens'] } } catch { }
                try { if ($failure.Data.Contains('SafetyMarginTokens')) { $stageRecord.SafetyMarginTokens=$failure.Data['SafetyMarginTokens'] } } catch { }
                try { if ($failure.Data.Contains('RequestedMaxTokens')) { $stageRecord.RequestedMaxTokens=$failure.Data['RequestedMaxTokens'] } } catch { }
                try { if ($failure.Data.Contains('AppliedMaxTokens')) { $stageRecord.AppliedMaxTokens=$failure.Data['AppliedMaxTokens'] } } catch { }
                [void](Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record)
                throw
            }
            $stageRecord.Reasoning=[string]$result.ReasoningText; $stageRecord.ReasoningSource=[string]$result.ReasoningSource
            $stageRecord.Status=if ($result.WasTruncated) {'Truncated'} else {'Completed'}
            $stageRecord.CompletedAt=(Get-Date).ToString('o'); $stageRecord.Request=$result.Request; $stageRecord.Response=$result.Response; $stageRecord.Output=$result.Text
            $stageRecord.PromptTokens=$result.PromptTokens; $stageRecord.ContextLimitTokens=$result.ContextLimitTokens; $stageRecord.SafetyMarginTokens=$result.SafetyMarginTokens
            $stageRecord.RequestedMaxTokens=$result.RequestedMaxTokens; $stageRecord.AppliedMaxTokens=$result.AppliedMaxTokens; $stageRecord.FinishReason=$result.FinishReason; $stageRecord.Truncated=$result.WasTruncated
            if ($NonInteractiveBenchmarkRun -or -not [string]::IsNullOrWhiteSpace($BenchmarkCampaignId)) {
                $generationSeconds=[Math]::Round(((Get-Date)-[DateTime]::Parse([string]$stageStarted)).TotalSeconds,2)
                $thermalDecision=Get-LocalAIThermalPacingDecision -GenerationSeconds $generationSeconds -PromptTokens ([int]$result.PromptTokens) -CompletionTokens ([int]$result.CompletionTokens) -ConsecutiveHeavyRuns ([int]$script:ThermalConsecutiveHeavyRuns)
                $stageRecord.ThermalPacingDecision=$thermalDecision
                if ([string]$thermalDecision.WorkloadClass -in @('Heavy','VeryHeavy')) { $script:ThermalConsecutiveHeavyRuns++ } else { $script:ThermalConsecutiveHeavyRuns=0 }
                $stageRecord.ThermalPacingWait=Wait-LocalAIThermalPacing -Decision $thermalDecision -Label ([string]$stage.Name)
                $record.ThermalPacingHistory=@($record.ThermalPacingHistory)+@([pscustomobject]@{StageId=[string]$stage.Id;Decision=$thermalDecision;Wait=$stageRecord.ThermalPacingWait})
            } else {
                $stageRecord.ThermalPacingDecision=[pscustomobject]@{PolicyId='WorkloadAwareThermalPacing_v1';Status='NotApplied';Reason='Adaptive pacing is enabled for benchmark runs, not ordinary interactive pipelines.'}
                $stageRecord.ThermalPacingWait=[pscustomobject]@{Status='NotApplied';ActualSeconds=0}
            }
            if(Get-Command Get-LocalAIResourceSample -ErrorAction SilentlyContinue){
                $stageRecord.ResourceEndSample=Get-LocalAIResourceSample -WorkspaceRoot $WorkspaceRoot -Label ('{0}:End' -f $stage.Id) -ProcessIds @([int]$ctx.Context.ProcessId)
                $stageRecord.ResourceSamplePath=Save-LocalAIResourceSample -WorkspaceRoot $WorkspaceRoot -Sample $stageRecord.ResourceEndSample -RunId ([string]$record.RunId)
            }
            if ($result.WasTruncated) {
                [void](Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record)
                throw ('Stage {0} was truncated by KoboldCpp (finish_reason={1}; prompt={2}/{3}; requested output={4}; applied output={5}). Pipeline stopped; incomplete output was not handed to the next model.' -f $stage.Id,$result.FinishReason,$result.PromptTokens,$result.ContextLimitTokens,$result.RequestedMaxTokens,$result.AppliedMaxTokens)
            }
            $requiresReasoning=$false
            if ($stage.PSObject.Properties.Name -contains 'ReasoningRequired') { $requiresReasoning=[bool]$stage.ReasoningRequired }
            try { [void](Assert-LocalAIRequiredReasoningTrace -StageId ([string]$stage.Id) -ReasoningText ([string]$result.ReasoningText) -Required $requiresReasoning) } catch {
                $stageRecord.Status='Failed'; $stageRecord.ReasoningTraceMissing=$true; $stageRecord.ErrorMessage=$_.Exception.Message
                [void](Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record)
                throw
            }
            if ($stage.PSObject.Properties.Name -contains 'ReasoningSourceRequired' -and -not [string]::IsNullOrWhiteSpace([string]$stage.ReasoningSourceRequired)) {
                $requiredReasoningSource=[string]$stage.ReasoningSourceRequired
                if (-not [string]::Equals([string]$result.ReasoningSource,$requiredReasoningSource,[System.StringComparison]::OrdinalIgnoreCase)) {
                    $sourceError=('Stage {0} required reasoning source "{1}" but received "{2}". The trace was not handed downstream.' -f $stage.Id,$requiredReasoningSource,$result.ReasoningSource)
                    $stageRecord.Status='Failed'; $stageRecord.ReasoningTraceMissing=$true; $stageRecord.ErrorMessage=$sourceError
                    [void](Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record)
                    throw $sourceError
                }
            }
            $record.LastCompletedStage=[string]$stage.Id
            $effectiveHandoffText=[string]$result.Text
            $validationResult=$null
            if ($stage.PSObject.Properties.Name -contains 'OutputValidation' -and $null -ne $stage.OutputValidation -and [bool](Get-LocalAIPropertyValue -Object $stage.OutputValidation -Name 'Enabled' -Default $false)) {
                $validationResult=Invoke-LocalAIOutputContractValidation -Text ([string]$result.Text) -Settings $stage.OutputValidation -StageId ([string]$stage.Id)
                $stageRecord.OutputValidation=$validationResult
                $stageValidationResults[[string]$stage.Id]=$validationResult
                $stageValidationReports[[string]$stage.Id]=[string]$validationResult.Report
                if ([string]$validationResult.Status -eq 'FAIL') {
                    $record.OutputValidationFailureCount=[int]$record.OutputValidationFailureCount+1
                    $record.OutputValidationStatus=if ([string]$validationResult.OnFailure -eq 'Stop') {'Failed'} else {'Warning'}
                    Write-Host ('Output contract {0} for {1}: {2} words; required {3}-{4}.' -f $validationResult.Status,$stage.Id,$validationResult.WordCount,$validationResult.MinWords,$validationResult.MaxWords) -ForegroundColor Yellow
                } else {
                    if ([string]$record.OutputValidationStatus -eq 'NotConfigured') { $record.OutputValidationStatus='PASS' }
                    Write-Host ('Output contract PASS for {0}: {1} words.' -f $stage.Id,$validationResult.WordCount) -ForegroundColor Green
                }
            }
            if($null -ne $validationResult -and [string]$validationResult.Status -eq 'FAIL' -and $stage.PSObject.Properties.Name -contains 'ContractRepair' -and [bool](Get-LocalAIPropertyValue -Object $stage.ContractRepair -Name 'Enabled' -Default $false)){
                $repairMax=[int](Get-LocalAIPropertyValue -Object $stage.ContractRepair -Name 'MaxAttempts' -Default 1)
                if($repairMax -gt 1){throw 'ContractRepair currently permits at most one repair attempt.'}
                for($repairIndex=1;$repairIndex -le $repairMax -and [string]$validationResult.Status -eq 'FAIL';$repairIndex++){
                    $repairSuffix=[string](Get-LocalAIPropertyValue -Object $stage.ContractRepair -Name 'PromptSuffix' -Default '')
                    if([string]::IsNullOrWhiteSpace($repairSuffix)){throw ('ContractRepair is enabled for stage {0} without a PromptSuffix.' -f $stage.Id)}
                    $repairPrompt=$userPrompt+[Environment]::NewLine+[Environment]::NewLine+'OUTPUT CONTRACT REPAIR (attempt '+$repairIndex+')'+[Environment]::NewLine+$repairSuffix+[Environment]::NewLine+'Do not reduce the requested output allowance. Preserve all original requirements and produce the complete compliant output.'
                    $repairStarted=(Get-Date).ToString('o')
                    $repairResourceStart=$null;$repairResourceEnd=$null
                    if(Get-Command Get-LocalAIResourceSample -ErrorAction SilentlyContinue){
                        $repairResourceStart=Get-LocalAIResourceSample -WorkspaceRoot $WorkspaceRoot -Label ('{0}:Repair{1}:Start' -f $stage.Id,$repairIndex) -ProcessIds @([int]$ctx.Context.ProcessId)
                        $null=Save-LocalAIResourceSample -WorkspaceRoot $WorkspaceRoot -Sample $repairResourceStart -RunId ([string]$record.RunId)
                    }
                    $repairResult=Invoke-LocalAIChatCompletion -BaseUrl $baseUrl -ModelId $modelId -SystemPrompt $systemPrompt -UserPrompt $repairPrompt -Preset $preset -ModelProfile $profile -MaxTokens $maxTokens -ApiKey $apiKey -SafetyMarginTokens $safetyMargin -MinimumOutputTokens $minimumOutput -RequireFullOutputBudget:$NonInteractiveBenchmarkRun
                    if(Get-Command Get-LocalAIResourceSample -ErrorAction SilentlyContinue){
                        $repairResourceEnd=Get-LocalAIResourceSample -WorkspaceRoot $WorkspaceRoot -Label ('{0}:Repair{1}:End' -f $stage.Id,$repairIndex) -ProcessIds @([int]$ctx.Context.ProcessId)
                        $null=Save-LocalAIResourceSample -WorkspaceRoot $WorkspaceRoot -Sample $repairResourceEnd -RunId ([string]$record.RunId)
                    }
                    $repairSeconds=[Math]::Round(((Get-Date)-[DateTime]::Parse([string]$repairStarted)).TotalSeconds,2)
                    $repairThermalDecision=Get-LocalAIThermalPacingDecision -GenerationSeconds $repairSeconds -PromptTokens ([int]$repairResult.PromptTokens) -CompletionTokens ([int]$repairResult.CompletionTokens) -ConsecutiveHeavyRuns ([int]$script:ThermalConsecutiveHeavyRuns)
                    if([string]$repairThermalDecision.WorkloadClass -in @('Heavy','VeryHeavy')){$script:ThermalConsecutiveHeavyRuns++}else{$script:ThermalConsecutiveHeavyRuns=0}
                    $repairThermalWait=Wait-LocalAIThermalPacing -Decision $repairThermalDecision -Label ([string]$stage.Name+' repair')
                    if($repairResult.WasTruncated){throw ('Contract repair for stage {0} was truncated. The original output contract and token allowance were preserved; no partial repair was handed downstream.' -f $stage.Id)}
                    $repairValidation=Invoke-LocalAIOutputContractValidation -Text ([string]$repairResult.Text) -Settings $stage.OutputValidation -StageId ([string]$stage.Id)
                    $stageRecord.RepairAttempts=@($stageRecord.RepairAttempts)+@([pscustomobject]@{
                        Attempt=$repairIndex;StartedAt=$repairStarted;CompletedAt=(Get-Date).ToString('o')
                        Request=$repairResult.Request;Response=$repairResult.Response;Output=$repairResult.Text
                        PromptTokens=$repairResult.PromptTokens;ContextLimitTokens=$repairResult.ContextLimitTokens
                        RequestedMaxTokens=$repairResult.RequestedMaxTokens;AppliedMaxTokens=$repairResult.AppliedMaxTokens
                        FinishReason=$repairResult.FinishReason;Truncated=$repairResult.WasTruncated;Validation=$repairValidation
                        ResourceStartSample=$repairResourceStart;ResourceEndSample=$repairResourceEnd
                        ThermalPacingDecision=$repairThermalDecision;ThermalPacingWait=$repairThermalWait
                    })
                    $result=$repairResult;$validationResult=$repairValidation;$effectiveHandoffText=[string]$repairResult.Text
                    $stageRecord.Output=[string]$result.Text;$stageRecord.Request=$result.Request;$stageRecord.Response=$result.Response
                    $stageRecord.PromptTokens=$result.PromptTokens;$stageRecord.ContextLimitTokens=$result.ContextLimitTokens
                    $stageRecord.RequestedMaxTokens=$result.RequestedMaxTokens;$stageRecord.AppliedMaxTokens=$result.AppliedMaxTokens
                    $stageRecord.FinishReason=$result.FinishReason;$stageRecord.Truncated=$result.WasTruncated
                    $stageRecord.OutputValidation=$validationResult
                    $stageValidationResults[[string]$stage.Id]=$validationResult
                    $stageValidationReports[[string]$stage.Id]=[string]$validationResult.Report
                    if([string]$validationResult.Status -eq 'PASS'){
                        if([int]$record.OutputValidationFailureCount -gt 0){$record.OutputValidationFailureCount=[int]$record.OutputValidationFailureCount-1}
                        if([int]$record.OutputValidationFailureCount -eq 0){$record.OutputValidationStatus='PASS'}
                        Write-Host ('Output contract repaired and passed for {0} on one same-budget attempt.' -f $stage.Id) -ForegroundColor Green
                    }
                }
                if([string]$validationResult.Status -eq 'FAIL' -and [string](Get-LocalAIPropertyValue -Object $stage.ContractRepair -Name 'FailurePolicy' -Default 'Stop') -eq 'Stop'){
                    [void](Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record)
                    throw ('Output contract remained failed after one repair attempt for stage {0}. The original allowance and contract remain unchanged.' -f $stage.Id)
                }
            }
            if ($stage.PSObject.Properties.Name -contains 'PassGate' -and $null -ne $stage.PassGate -and [bool](Get-LocalAIPropertyValue -Object $stage.PassGate -Name 'Enabled' -Default $false)) {
                $passGateResult=Invoke-LocalAIPassGate -OutputText ([string]$result.Text) -Settings $stage.PassGate -ValidationResults $stageValidationResults -StageId ([string]$stage.Id)
                $stageRecord.PassGate=$passGateResult
                $stageValidationReports[[string]$stage.Id]=[string]$passGateResult.Report
                if ([bool]$passGateResult.OverrideApplied) {
                    $effectiveHandoffText=[string]$passGateResult.EffectiveOutput
                    Write-Host 'Automatic PASS gate overruled the model auditor because an upstream output contract failed.' -ForegroundColor Yellow
                }
            }
            $reasoningOnlyHandoff=[bool](Get-LocalAIPropertyValue -Object $stage -Name 'ReasoningHandoffOnly' -Default $false)
            if($reasoningOnlyHandoff){
                $stageRecord.EffectiveHandoffOutput=[string]$result.ReasoningText
                $stageRecord.EffectiveHandoffOutputSource=[string]$result.ReasoningSource
                $traceBytes=[System.Text.Encoding]::UTF8.GetBytes([string]$result.ReasoningText)
                $traceHash=[System.Security.Cryptography.SHA256]::Create()
                try{$stageRecord.EffectiveHandoffOutputSha256=([BitConverter]::ToString($traceHash.ComputeHash($traceBytes))).Replace('-','').ToLowerInvariant()}finally{$traceHash.Dispose()}
            }else{$stageRecord.EffectiveHandoffOutput=$effectiveHandoffText;$stageRecord.EffectiveHandoffOutputSource='assistant content'}
            if ($null -ne $validationResult -and [string]$validationResult.Status -eq 'FAIL' -and [string]$validationResult.OnFailure -eq 'Stop') {
                [void](Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record)
                throw ('Output contract failed for stage {0}. Pipeline stopped before presenting a non-compliant final output. See Stage.OutputValidation in the run archive.' -f $stage.Id)
            }
            $record.LastCompletedStage=[string]$stage.Id; $record.ModelFile=[string]$ctx.Context.ModelFile; $record.Model=$modelId; $record.ModelProfile=$profile.Name; $record.ModelProfileId=$profile.Id
            $reasoningOnlyHandoff=$false
            if ($stage.PSObject.Properties.Name -contains 'ReasoningHandoffOnly') { $reasoningOnlyHandoff=[bool]$stage.ReasoningHandoffOnly }
            if ($reasoningOnlyHandoff) {
                # Preserve the normal answer only in the run archive. Do not expose it via previous_output or stage:<id> variables.
                $previousOutput=''; $stageOutputs[[string]$stage.Id]=''
                $previousReasoning=[string]$result.ReasoningText; $stageReasoning[[string]$stage.Id]=[string]$result.ReasoningText
            } else {
                $previousOutput=$effectiveHandoffText; $previousReasoning=[string]$result.ReasoningText
                $stageOutputs[[string]$stage.Id]=$effectiveHandoffText; $stageReasoning[[string]$stage.Id]=[string]$result.ReasoningText
            }
            if ($calculationExtractionEnabled -and [string]$stage.Id -eq $calculationExtractionStageId) {
                Write-Host 'Validating extracted calculation candidates against the exact original prompt...' -ForegroundColor Cyan
                $extractionResult=Invoke-LocalAICalculationExtraction -SourceText $inputText -CandidateText ([string]$result.Text) -RunId ([string]$record.RunId)
                $calculationContext=[string]$extractionResult.Context
                $record.CalculationExtractionStatus=[string]$extractionResult.Status
                $record.CalculationExtractionSourcePath=[string]$extractionResult.SourcePath
                $record.CalculationExtractionCandidatePath=[string]$extractionResult.CandidatePath
                $record.CalculationExtractionJsonPath=[string]$extractionResult.JsonPath
                $record.CalculationExtractionTextPath=[string]$extractionResult.TextPath
                $stageRecord.CalculationExtractionStatus=[string]$extractionResult.Status
                $stageRecord.CalculationExtractionJsonPath=[string]$extractionResult.JsonPath
                Write-Host ('Numerical candidates checked: {0} arithmetic verified; {1} ambiguous; {2} unsupported; {3} reported mismatches.' -f $extractionResult.Result.verified_count,$extractionResult.Result.ambiguous_count,$extractionResult.Result.invalid_count,$extractionResult.Result.mismatch_count) -ForegroundColor Green
            }
            [void](Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record)
            Write-Host ('Completed: {0} | prompt {1}/{2} tokens | output budget {3}/{4}' -f $stage.Name,$result.PromptTokens,$result.ContextLimitTokens,$result.AppliedMaxTokens,$result.RequestedMaxTokens) -ForegroundColor Green
        }
        $finalStageId = [string]$record.LastCompletedStage
        if ($definition.PSObject.Properties.Name -contains 'FinalOutputStageId' -and -not [string]::IsNullOrWhiteSpace([string]$definition.FinalOutputStageId)) {
            $finalStageId = [string]$definition.FinalOutputStageId
            if (-not $stageOutputs.ContainsKey($finalStageId)) { throw ('Configured FinalOutputStageId {0} did not produce an output.' -f $finalStageId) }
        }
        $finalStage = @($definition.Stages | Where-Object { [string]$_.Id -eq $finalStageId } | Select-Object -First 1)
        if ($finalStage.Count -ne 1) { throw ('Final output stage {0} is missing or ambiguous.' -f $finalStageId) }
        $record.FinalOutputStageId = $finalStageId
        $record.FinalOutputLabel = if ($definition.PSObject.Properties.Name -contains 'FinalOutputLabel' -and -not [string]::IsNullOrWhiteSpace([string]$definition.FinalOutputLabel)) { [string]$definition.FinalOutputLabel } else { [string]$finalStage[0].Name }
        $record.FinalOutput = [string]$stageOutputs[$finalStageId]
        $record.Status='Completed'; $record.CompletedAt=(Get-Date).ToString('o'); $saved=Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record
        $script:LastPipelineRunJsonPath=[string]$saved.JsonPath
        if ($record.BenchmarkOptIn) {
            try {
                $benchmarkFiles=Save-LocalAIBenchmarkCopy -SavedRun $saved -RunRecord $record
                $record.BenchmarkLogged=$true; $record.BenchmarkFolder=$benchmarkFiles.Folder; $record.BenchmarkJsonPath=$benchmarkFiles.JsonPath; $record.BenchmarkTextPath=$benchmarkFiles.TextPath
                $record.EngineeringBenchmarkFolder=$benchmarkFiles.EngineeringFolder; $record.EngineeringBenchmarkJsonPath=$benchmarkFiles.EngineeringJsonPath; $record.EngineeringBenchmarkTextPath=$benchmarkFiles.EngineeringTextPath
                $saved=Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record
                [void](Save-LocalAIBenchmarkCopy -SavedRun $saved -RunRecord $record)
            } catch {
                $record.BenchmarkLogged=$false; $record.BenchmarkError=$_.Exception.Message
                $saved=Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record
                Write-Host ('Benchmark copy failed; ordinary run archive remains saved. Details: {0}' -f $record.BenchmarkError) -ForegroundColor Yellow
            }
        }
        Write-Host ''; Write-Host ('===== FINAL OUTPUT: {0} =====' -f $record.FinalOutputLabel) -ForegroundColor Green; Write-Host $record.FinalOutput; Write-Host ''; Write-Host ('Run log: {0}' -f $saved.JsonPath) -ForegroundColor DarkGray
        if ($record.BenchmarkLogged) { Write-Host ('Benchmark copy: {0}' -f $record.BenchmarkJsonPath) -ForegroundColor DarkGray; Write-Host ('Engineering benchmark: {0}' -f $record.EngineeringBenchmarkJsonPath) -ForegroundColor DarkGray }
    } catch {
        $failureMessage=$_.Exception.Message
        $record.Status='Failed'; $record.ErrorMessage=$failureMessage; $record.CompletedAt=(Get-Date).ToString('o')
        $attemptedId=[string]$record.LastAttemptedStage
        if (-not [string]::IsNullOrWhiteSpace($attemptedId)) {
            $attemptedRecords=@($record.Stages | Where-Object { [string]$_.Id -eq $attemptedId } | Select-Object -Last 1)
            if ($attemptedRecords.Count -eq 0) {
                $plannedStage=@($definition.Stages | Where-Object { [string]$_.Id -eq $attemptedId } | Select-Object -First 1)
                if ($plannedStage.Count -eq 1) {
                    $plannedFile=''; $plannedRole=''; $plannedContract=''; $plannedProfileId=''; $plannedHandoff=$null; $plannedPresetId=''; $plannedMaxTokens=$null
                    if ($resolvedStageModelFiles.ContainsKey($attemptedId)) { $plannedFile=[string]$resolvedStageModelFiles[$attemptedId] }
                    if ($plannedStage[0].PSObject.Properties.Name -contains 'StageRole') { $plannedRole=[string]$plannedStage[0].StageRole }
                    if ($plannedStage[0].PSObject.Properties.Name -contains 'OutputContract') { $plannedContract=[string]$plannedStage[0].OutputContract }
                    if ($plannedStage[0].PSObject.Properties.Name -contains 'ModelProfileId') { $plannedProfileId=[string]$plannedStage[0].ModelProfileId }
                    if ($plannedStage[0].PSObject.Properties.Name -contains 'HandoffTokenLimits') { $plannedHandoff=$plannedStage[0].HandoffTokenLimits }
                    if ($plannedStage[0].PSObject.Properties.Name -contains 'GenerationPreset') { $plannedPresetId=[string]$plannedStage[0].GenerationPreset }
                    if ($plannedStage[0].PSObject.Properties.Name -contains 'MaxTokens') { $plannedMaxTokens=$plannedStage[0].MaxTokens }
                    $record.Stages=@($record.Stages)+@([pscustomobject]@{
                        Id=$attemptedId;Name=[string]$plannedStage[0].Name;StageRole=$plannedRole;OutputContract=$plannedContract
                        StageIndex=$null;StageCount=@($definition.Stages).Count;NextStageName='';SystemPrompt='';Model='';ModelFile=$plannedFile;ModelProfile='';ModelProfileId=$plannedProfileId;ProcessId=$null
                        Reasoning='';ReasoningSource='';Preset=$plannedPresetId;PresetId='';PresetStatus='';PresetProvenance='';Status='Failed';StartedAt=(Get-Date).ToString('o');CompletedAt=(Get-Date).ToString('o')
                        Request=$null;Response=$null;Output='';ErrorMessage=$failureMessage;ErrorBody=$null;HttpStatus=$null;PromptTokens=$null;ContextLimitTokens=$null;SafetyMarginTokens=$null
                        RequestedMaxTokens=$plannedMaxTokens;AppliedMaxTokens=$null;FinishReason='not_started';Truncated=$false;HandoffTokenLimits=$plannedHandoff;ExpandedUserPrompt=''
                    })
                }
            } else {
                $attemptedRecord=$attemptedRecords[0]
                if ([string]$attemptedRecord.Status -in @('Preparing','Running')) { $attemptedRecord.Status='Failed' }
                if ([string]::IsNullOrWhiteSpace([string]$attemptedRecord.ErrorMessage)) { $attemptedRecord.ErrorMessage=$failureMessage }
                if ($null -eq $attemptedRecord.CompletedAt) { $attemptedRecord.CompletedAt=(Get-Date).ToString('o') }
            }
        }
        $saved=Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record
        $script:LastPipelineRunJsonPath=[string]$saved.JsonPath
        if ($record.BenchmarkOptIn) {
            try {
                $benchmarkFiles=Save-LocalAIBenchmarkCopy -SavedRun $saved -RunRecord $record
                $record.BenchmarkLogged=$true; $record.BenchmarkFolder=$benchmarkFiles.Folder; $record.BenchmarkJsonPath=$benchmarkFiles.JsonPath; $record.BenchmarkTextPath=$benchmarkFiles.TextPath
                $record.EngineeringBenchmarkFolder=$benchmarkFiles.EngineeringFolder; $record.EngineeringBenchmarkJsonPath=$benchmarkFiles.EngineeringJsonPath; $record.EngineeringBenchmarkTextPath=$benchmarkFiles.EngineeringTextPath
                $saved=Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record
                [void](Save-LocalAIBenchmarkCopy -SavedRun $saved -RunRecord $record)
            } catch {
                $record.BenchmarkLogged=$false; $record.BenchmarkError=$_.Exception.Message
                $saved=Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record
                Write-Host ('Benchmark copy failed; ordinary failure archive remains saved. Details: {0}' -f $record.BenchmarkError) -ForegroundColor Yellow
            }
        }
        try {
            $recoveryCase=Save-LocalAIRecoveryCase -WorkspaceRoot $WorkspaceRoot -RunRecord $record -Definition $definition -OriginalInput $inputText -RunJsonPath $saved.JsonPath
            $record.RecoveryCaseJsonPath=$recoveryCase.JsonPath; $record.RecoveryCaseTextPath=$recoveryCase.TextPath
            [void](Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record)
            Write-Host ('Recovery case created: {0}' -f $recoveryCase.TextPath) -ForegroundColor Yellow
        } catch { Write-Host ('Could not create recovery case: {0}' -f $_.Exception.Message) -ForegroundColor Red; $recoveryCase=$null }
        if ($null -ne $recoveryCase -and $null -ne $recoveryCase.Assessment) {
            $record.FailureAssessment=$recoveryCase.Assessment
            [void](Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record)
            Write-Host ('Deterministic failure classification: {0} ({1})' -f $recoveryCase.Assessment.Classification,$recoveryCase.Assessment.Confidence) -ForegroundColor Yellow
            Write-Host ([string]$recoveryCase.Assessment.Explanation) -ForegroundColor DarkGray
        }
        try {
            $errorEvent=Save-LocalAIPipelineErrorEvent -WorkspaceRoot $WorkspaceRoot -ErrorMessage $failureMessage -Source 'PipelineExecution' -RunRecord $record -FailureAssessment $record.FailureAssessment -RunJsonPath $saved.JsonPath
            $record.ErrorEventJsonPath=$errorEvent.JsonPath; $record.ErrorEventTextPath=$errorEvent.TextPath
            $saved=Save-LocalAIRun -WorkspaceRoot $WorkspaceRoot -RunRecord $record
            if ($record.BenchmarkOptIn) { try { [void](Save-LocalAIBenchmarkCopy -SavedRun $saved -RunRecord $record) } catch { Write-Host ('Error event was archived, but benchmark mirror refresh failed: {0}' -f $_.Exception.Message) -ForegroundColor Yellow } }
            Write-Host ('Error event archive: {0}' -f $errorEvent.JsonPath) -ForegroundColor DarkGray
        } catch { Write-Host ('Could not archive pipeline error event: {0}' -f $_.Exception.Message) -ForegroundColor Yellow }
        if ($null -ne $recoveryCase -and [string]$definition.Id -ne 'Pipeline_Error_Review_Council') {
            if ($null -ne $recoveryCase.Assessment -and -not [bool]$recoveryCase.Assessment.RequiresModelCouncil) {
                Write-Host 'The failure is deterministically classified. A model council call was skipped to conserve resources; option 9 remains available for an explicit second opinion.' -ForegroundColor Green
            } else {
                $sendToCouncil='N'
                if (-not $NonInteractiveBenchmarkRun) { $sendToCouncil=Read-Host 'Send this ambiguous failure to the separate Recovery Council now? (Y/N)' }
                if ($sendToCouncil -match '^(?i)y(es)?$') {
                    try {
                        $councilCase=Get-LocalAIJsonFile -Path $recoveryCase.JsonPath
                        Invoke-PipelineDefinition -PipelineId 'Pipeline_Error_Review_Council' -InputTextOverride ([string]$councilCase.RecoveryPrompt)
                    }
                    catch { Write-Host ('The Recovery Council could not complete. Its own checkpoint, if created, remains in Logs\Pipelines. Details: {0}' -f $_.Exception.Message) -ForegroundColor Red }
                }
            }
        }
        Write-Host ('Pipeline failed after stage: {0}' -f $record.LastCompletedStage) -ForegroundColor Red; Write-Host ('Checkpoint: {0}' -f $saved.JsonPath) -ForegroundColor DarkGray; throw
    }
    $script:LastPipelineRunJsonPath=[string]$saved.JsonPath
    if (-not $NonInteractiveBenchmarkRun) { [void](Read-Host 'Press Enter to return') }
}


function Save-PipelineBenchmarkCampaignState {
    param([Parameter(Mandatory=$true)]$State,[Parameter(Mandatory=$true)][string]$Path)
    $State.UpdatedAt=(Get-Date).ToString('o')
    $directory=Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $directory -PathType Container)) { New-Item -ItemType Directory -Path $directory -Force | Out-Null }
    $temporary=$Path+'.'+[Guid]::NewGuid().ToString('N')+'.tmp'
    try {
        $json=ConvertTo-Json -InputObject $State -Depth 40
        [System.IO.File]::WriteAllText($temporary,$json,(New-Object System.Text.UTF8Encoding($false)))
        if (Test-Path -LiteralPath $Path -PathType Leaf) { Move-Item -LiteralPath $temporary -Destination $Path -Force }
        else { [System.IO.File]::Move($temporary,$Path) }
    } finally {
        if (Test-Path -LiteralPath $temporary -PathType Leaf) { Remove-Item -LiteralPath $temporary -Force -ErrorAction SilentlyContinue }
    }
}
function Resolve-PipelineCampaignInput {
    param([Parameter(Mandatory=$true)]$Scenario)
    $source=$Scenario.InputSource
    if ($null -eq $source -or [string]::IsNullOrWhiteSpace([string]$source.Path)) { throw ('Scenario has no input source: '+$Scenario.Id) }
    $relative=[string]$source.Path
    if ([System.IO.Path]::IsPathRooted($relative)) { throw 'Pipeline campaign input source must be workspace-relative.' }
    $root=[System.IO.Path]::GetFullPath($WorkspaceRoot).TrimEnd('\')+'\'
    $path=[System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot $relative))
    if (-not $path.StartsWith($root,[System.StringComparison]::OrdinalIgnoreCase)) { throw ('Pipeline campaign input escapes workspace root: '+$relative) }
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw ('Pipeline campaign input is missing: '+$path) }
    $sourceHash=(Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant()
    $mode=[string]$source.Mode
    if ($mode -eq 'File') {
        $inputText=[System.IO.File]::ReadAllText($path,[System.Text.Encoding]::UTF8)
    } elseif ($mode -eq 'SceneJson') {
        $scene=Get-LocalAIJsonFile -Path $path
        foreach ($required in @('SystemPrompt','UserPrompt')) {
            if ($null -eq $scene.PSObject.Properties[$required]) { throw ('Scene input is missing '+$required+': '+$path) }
        }
        $inputText=([string]$scene.SystemPrompt+[Environment]::NewLine+[Environment]::NewLine+[string]$scene.UserPrompt)
    } else {
        throw ('Unsupported pipeline campaign input mode: '+$mode)
    }
    if ([string]::IsNullOrWhiteSpace($inputText)) { throw ('Pipeline campaign input resolved to empty text: '+$path) }
    $bytes=[System.Text.Encoding]::UTF8.GetBytes($inputText)
    $sha=[System.Security.Cryptography.SHA256]::Create()
    try { $inputHash=([BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-','').ToLowerInvariant() }
    finally { $sha.Dispose() }
    return [pscustomobject]@{Text=$inputText;Path=$path;SourceSHA256=$sourceHash;InputSHA256=$inputHash}
}
function Invoke-PipelineBenchmarkCampaign {
    $manifestPath=Join-Path $WorkspaceRoot 'Config\Benchmarks\Pipelines\Matched_MultiModel_Support_Pilot_v0160.json'
    if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) { throw ('Matched pipeline pilot manifest is missing: '+$manifestPath) }
    $manifest=Get-LocalAIJsonFile -Path $manifestPath
    if ([int]$manifest.SchemaVersion -ne 1 -or [string]$manifest.CampaignId -ne 'Matched_MultiModel_Support_Pilot_v0160') { throw 'Matched pipeline pilot manifest identity/schema mismatch.' }
    if (@($manifest.Scenarios).Count -ne 3 -or @($manifest.PresetSetIds).Count -ne 3) { throw 'Matched pipeline pilot must contain exactly three scenarios and three matched preset sets.' }
    if ([int]$manifest.ExecutionPolicy.ConcurrentGenerations -ne 1) { throw 'Pipeline campaign policy must remain serial.' }
    $manifestHash=(Get-FileHash -LiteralPath $manifestPath -Algorithm SHA256).Hash.ToLowerInvariant()
    $stateRoot=Join-Path $WorkspaceRoot 'Launcher\State'
    $statePath=Join-Path $stateRoot 'PipelineBenchmarkCampaign_v0160.json'
    $planned=New-Object System.Collections.ArrayList
    foreach ($scenario in @($manifest.Scenarios)) {
        foreach ($presetSetId in @($manifest.PresetSetIds)) {
            foreach ($condition in @(
                [pscustomobject]@{Role='Control';PipelineId=[string]$scenario.ControlPipelineId},
                [pscustomobject]@{Role='Candidate';PipelineId=[string]$scenario.CandidatePipelineId}
            )) {
                [void]$planned.Add([pscustomobject]@{
                    JobId=('{0}__{1}__{2}' -f $scenario.Id,$condition.Role,$presetSetId)
                    ScenarioId=[string]$scenario.Id;ScenarioLabel=[string]$scenario.Label
                    Role=[string]$condition.Role;PipelineId=[string]$condition.PipelineId;PresetSetId=[string]$presetSetId
                    Status='Pending';Attempt=0;ReplicationIndex=1;RunId='';RunJsonPath='';InputSHA256='';SourceSHA256='';PipelineDefinitionSHA256=''
                    StartedAt=$null;CompletedAt=$null;ErrorMessage='';AttemptHistory=@()
                })
            }
        }
    }
    if (Test-Path -LiteralPath $statePath -PathType Leaf) {
        $state=Get-LocalAIJsonFile -Path $statePath
        if ([string]$state.CampaignId -ne [string]$manifest.CampaignId -or [string]$state.ManifestSHA256 -ne $manifestHash) {
            throw ('Existing pipeline campaign state belongs to another manifest. Preserve it before starting this campaign: '+$statePath)
        }
        if (@($state.Jobs).Count -ne $planned.Count) { throw 'Existing campaign state job count does not match manifest.' }
        foreach($stateJob in @($state.Jobs)) { if($null -eq $stateJob.PSObject.Properties['ReplicationIndex']) { $stateJob | Add-Member -NotePropertyName ReplicationIndex -NotePropertyValue 1 } }
    } else {
        $state=[pscustomobject]@{
            SchemaVersion=1;CampaignId=[string]$manifest.CampaignId;CampaignName=[string]$manifest.Name
            ManifestPath=$manifestPath;ManifestSHA256=$manifestHash;CreatedAt=(Get-Date).ToString('o');UpdatedAt=(Get-Date).ToString('o')
            Status='Prepared';ConcurrentGenerations=1;Jobs=@($planned.ToArray())
        }
        Save-PipelineBenchmarkCampaignState -State $state -Path $statePath
    }
    $logRoot=Join-Path $WorkspaceRoot 'Logs\Pipelines'
    $recoveredRunning=@($state.Jobs | Where-Object { [string]$_.Status -eq 'Running' })
    foreach($interruptedJob in $recoveredRunning){
        $previousStartedAt=[string]$interruptedJob.StartedAt
        $matchingRun=$null
        if(Test-Path -LiteralPath $logRoot -PathType Container){
            foreach($candidateLog in @(Get-ChildItem -LiteralPath $logRoot -Filter '*.json' -File -Recurse | Sort-Object LastWriteTime -Descending)){
                try{
                    $candidateRecord=Get-Content -LiteralPath $candidateLog.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
                    if($null -ne $candidateRecord.PSObject.Properties['BenchmarkCampaignJobId'] -and [string]$candidateRecord.BenchmarkCampaignJobId -eq [string]$interruptedJob.JobId){
                        $matchingRun=[pscustomobject]@{RunId=[string]$candidateRecord.RunId;Path=$candidateLog.FullName;Status=[string]$candidateRecord.Status;LastCompletedStage=[string]$candidateRecord.LastCompletedStage}
                        break
                    }
                }catch{}
            }
        }
        $interruptedJob.Status='Interrupted'
        $interruptedJob.CompletedAt=(Get-Date).ToString('o')
        $interruptedJob.ErrorMessage='The previous campaign process ended while this cell was marked Running. The partial pipeline archive was searched and linked if found. Requeue requires explicit RESUME.'
        if($null -ne $matchingRun){
            $interruptedJob.RunId=$matchingRun.RunId
            $interruptedJob.RunJsonPath=$matchingRun.Path
            $interruptedJob.ErrorMessage+=(' Recovered archive status={0}; last completed stage={1}.' -f $matchingRun.Status,$matchingRun.LastCompletedStage)
        }
        $interruptedJob.AttemptHistory=@($interruptedJob.AttemptHistory)+@([pscustomobject]@{
            Attempt=[int]$interruptedJob.Attempt;Status='Interrupted';RunId=[string]$interruptedJob.RunId;RunJsonPath=[string]$interruptedJob.RunJsonPath
            StartedAt=$previousStartedAt;CompletedAt=[string]$interruptedJob.CompletedAt;ErrorMessage=[string]$interruptedJob.ErrorMessage
            InputSHA256=[string]$interruptedJob.InputSHA256;SourceSHA256=[string]$interruptedJob.SourceSHA256;PipelineDefinitionSHA256=[string]$interruptedJob.PipelineDefinitionSHA256
        })
    }
    if($recoveredRunning.Count -gt 0){Save-PipelineBenchmarkCampaignState -State $state -Path $statePath}
    $interrupted=@($state.Jobs | Where-Object { [string]$_.Status -eq 'Interrupted' })
    $pending=@($state.Jobs | Where-Object { [string]$_.Status -eq 'Pending' })
    $failed=@($state.Jobs | Where-Object { [string]$_.Status -in @('Failed','HeldSharedRuntimeFailure') })
    Write-Host ''
    Write-Host 'MATCHED MULTI-SCENARIO SUPPORT-MODEL PILOT' -ForegroundColor Cyan
    Write-Host ('Campaign: {0}' -f $manifest.CampaignId)
    Write-Host ('Matched pipeline jobs: {0}; pending: {1}; interrupted: {2}; previous failed/held: {3}' -f @($state.Jobs).Count,$pending.Count,$interrupted.Count,$failed.Count)
    Write-Host ('Preset sets: {0}' -f (@($manifest.PresetSetIds) -join ', '))
    Write-Host 'Each matched control/candidate pair uses the same input, rubric and final-output contract.'
    Write-Host 'All model generations are serial. Independent failed cells are recorded; other pending cells continue.'
    Write-Host ('Checkpoint: {0}' -f $statePath) -ForegroundColor DarkGray
    if ($pending.Count -eq 0 -and $interrupted.Count -eq 0) {
        $heldBefore=@($state.Jobs | Where-Object { [string]$_.Status -eq 'HeldSharedRuntimeFailure' })
        if($heldBefore.Count -gt 0){
            Write-Host ('{0} cell(s) remain held by a shared runtime/identity failure. Resolve the runtime and use a new versioned campaign state; REPEAT will not bypass these holds.' -f $heldBefore.Count) -ForegroundColor Red
            return
        }
        $repeatCandidates=@($state.Jobs | Where-Object { [string]$_.Status -in @('Completed','Failed') })
        if($repeatCandidates.Count -gt 0){
            Write-Host ('No pending cells remain. {0} completed/failed cells are available for a matched independent replication.' -f $repeatCandidates.Count) -ForegroundColor Yellow
            $repeat=Read-Host 'Type REPEAT to run another matched replication of all completed/failed cells, or 0 to finish'
            if($repeat -ceq 'REPEAT'){
                foreach($item in $repeatCandidates){
                    $item.ReplicationIndex=[int]$item.ReplicationIndex+1
                    $item.Status='Pending'
                    $item.ErrorMessage='Requeued by explicit REPEAT as a new independent matched replication. Previous RunIds and outputs remain in AttemptHistory.'
                }
                Save-PipelineBenchmarkCampaignState -State $state -Path $statePath
            }else{
                Write-Host 'No additional replication queued.' -ForegroundColor DarkGray
                return
            }
        }else{
            Write-Host 'No pending cells remain. Completed and failed run evidence is preserved.' -ForegroundColor Yellow
            return
        }
    }
    $resumeInterrupted=$false
    $confirmation=Read-Host ('Type RUN for {0} pending cells; RESUME to requeue {1} interrupted cells as fresh attempts; or 0 to cancel' -f $pending.Count,$interrupted.Count)
    if($confirmation -ceq 'RESUME'){
        foreach($item in $interrupted){$item.Status='Pending';$item.ErrorMessage='Requeued by explicit RESUME. The prior interrupted attempt and partial archive remain in AttemptHistory.'}
        Save-PipelineBenchmarkCampaignState -State $state -Path $statePath
        $resumeInterrupted=$true
    }elseif($confirmation -cne 'RUN'){
        Write-Host 'Campaign not started.' -ForegroundColor DarkGray
        return
    }
    $pending=@($state.Jobs | Where-Object { [string]$_.Status -eq 'Pending' })
    if($pending.Count -eq 0){Write-Host 'No runnable cells were selected.' -ForegroundColor Yellow;return}

    $state.Status='InProgress'
    Save-PipelineBenchmarkCampaignState -State $state -Path $statePath
    $sharedRuntimeFailure=$false
    $script:ThermalConsecutiveHeavyRuns=0
    foreach ($job in $pending) {
        $scenario=@($manifest.Scenarios | Where-Object { [string]$_.Id -eq [string]$job.ScenarioId }) | Select-Object -First 1
        if ($null -eq $scenario) { throw ('Campaign scenario missing: '+$job.ScenarioId) }
        $resolvedInput=Resolve-PipelineCampaignInput -Scenario $scenario
        $definitionPath=Join-Path $pipelineRoot ([string]$job.PipelineId+'.json')
        if (-not (Test-Path -LiteralPath $definitionPath -PathType Leaf)) { throw ('Pipeline campaign definition missing: '+$definitionPath) }
        $definitionHash=(Get-FileHash -LiteralPath $definitionPath -Algorithm SHA256).Hash.ToLowerInvariant()
        $job.Attempt=[int]$job.Attempt+1
        $job.Status='Running';$job.StartedAt=(Get-Date).ToString('o');$job.CompletedAt=$null;$job.ErrorMessage=''
        $job.InputSHA256=$resolvedInput.InputSHA256;$job.SourceSHA256=$resolvedInput.SourceSHA256
        $job.PipelineDefinitionSHA256=$definitionHash
        $script:LastPipelineRunId='';$script:LastPipelineRunJsonPath=''
        Save-PipelineBenchmarkCampaignState -State $state -Path $statePath
        $finishedBefore=@($state.Jobs | Where-Object { [string]$_.Status -in @('Completed','Failed','HeldSharedRuntimeFailure') }).Count
        Write-Host ''
        Write-Host ('[{0}/{1}] {2} | {3} | {4} | {5}' -f ($finishedBefore+1),@($state.Jobs).Count,$job.ScenarioLabel,$job.Role,$job.PresetSetId,$job.PipelineId) -ForegroundColor Cyan
        try {
            Invoke-PipelineDefinition -PipelineId ([string]$job.PipelineId) -InputTextOverride ([string]$resolvedInput.Text) -BenchmarkPresetSetId ([string]$job.PresetSetId) -BenchmarkCampaignId ([string]$manifest.CampaignId) -BenchmarkConditionRole ([string]$job.Role) -BenchmarkCampaignJobId ([string]$job.JobId) -BenchmarkReplicationIndex ([int]$job.ReplicationIndex) -NonInteractiveBenchmarkRun
            $job.Status='Completed'
        } catch {
            $job.Status='Failed';$job.ErrorMessage=$_.Exception.Message
            Write-Host ('Pipeline cell failed; preserved and continuing: {0}' -f $job.ErrorMessage) -ForegroundColor Red
            if ($job.ErrorMessage -match '(?i)Runtime ownership|ownership could not be verified|API model identity|server.*not ready|Runtime Manager could not safely load|port.*unmanaged') { $sharedRuntimeFailure=$true }
        }
        $job.RunId=[string]$script:LastPipelineRunId
        $job.RunJsonPath=[string]$script:LastPipelineRunJsonPath
        $job.CompletedAt=(Get-Date).ToString('o')
        $job.AttemptHistory=@($job.AttemptHistory)+@([pscustomobject]@{
            Attempt=[int]$job.Attempt;ReplicationIndex=[int]$job.ReplicationIndex;Status=[string]$job.Status;RunId=[string]$job.RunId;RunJsonPath=[string]$job.RunJsonPath
            StartedAt=[string]$job.StartedAt;CompletedAt=[string]$job.CompletedAt;ErrorMessage=[string]$job.ErrorMessage
            InputSHA256=[string]$resolvedInput.InputSHA256;SourceSHA256=[string]$resolvedInput.SourceSHA256;PipelineDefinitionSHA256=$definitionHash
        })
        Save-PipelineBenchmarkCampaignState -State $state -Path $statePath
        if ($sharedRuntimeFailure) {
            foreach ($remaining in @($state.Jobs | Where-Object { [string]$_.Status -eq 'Pending' })) {
                $remaining.Status='HeldSharedRuntimeFailure'
                $remaining.ErrorMessage='Held because shared runtime ownership/model identity failed. Verify runtime and server ownership before further execution.'
            }
            Save-PipelineBenchmarkCampaignState -State $state -Path $statePath
            break
        }
    }
    $completed=@($state.Jobs | Where-Object { [string]$_.Status -eq 'Completed' }).Count
    $failedNow=@($state.Jobs | Where-Object { [string]$_.Status -eq 'Failed' }).Count
    $held=@($state.Jobs | Where-Object { [string]$_.Status -eq 'HeldSharedRuntimeFailure' }).Count
    $pendingNow=@($state.Jobs | Where-Object { [string]$_.Status -eq 'Pending' }).Count
    $interruptedNow=@($state.Jobs | Where-Object { [string]$_.Status -eq 'Interrupted' }).Count
    if ($pendingNow -eq 0 -and $interruptedNow -eq 0 -and $failedNow -eq 0 -and $held -eq 0) { $state.Status='Completed' }
    elseif ($held -gt 0) { $state.Status='HeldSharedRuntimeFailure' }
    elseif ($interruptedNow -gt 0) { $state.Status='Interrupted' }
    elseif ($failedNow -gt 0) { $state.Status='CompletedWithFailures' }
    else { $state.Status='InProgress' }
    Save-PipelineBenchmarkCampaignState -State $state -Path $statePath
    Write-Host ''
    Write-Host ('Matched pipeline pilot finished. Completed={0}; failed={1}; held={2}; interrupted={3}; pending={4}.' -f $completed,$failedNow,$held,$interruptedNow,$pendingNow) -ForegroundColor Cyan
    Write-Host ('Individual run archives and campaign checkpoint: {0}' -f $statePath) -ForegroundColor DarkGray
}

function Invoke-LastRecoveryReview {
    $queueRoot=Join-Path $WorkspaceRoot 'Logs\Pipelines\RecoveryQueue'
    if (-not (Test-Path -LiteralPath $queueRoot -PathType Container)) { Write-Host 'No recovery cases exist yet.' -ForegroundColor Yellow; [void](Read-Host 'Press Enter to return'); return }
    $cases=@(Get-ChildItem -LiteralPath $queueRoot -Filter '*_RecoveryCase.json' -File | Sort-Object LastWriteTime -Descending)
    if ($cases.Count -eq 0) { Write-Host 'No recovery cases exist yet.' -ForegroundColor Yellow; [void](Read-Host 'Press Enter to return'); return }
    $selected=$cases[0]
    $case=Get-LocalAIJsonFile -Path $selected.FullName
    if ([string]::IsNullOrWhiteSpace([string]$case.RecoveryPrompt)) { throw ('Recovery case has no RecoveryPrompt: {0}' -f $selected.FullName) }
    Write-Host ''; Write-Host 'Latest pipeline recovery case' -ForegroundColor Cyan
    Write-Host ('Pipeline: {0}' -f $case.PipelineName)
    Write-Host ('Failure class: {0}' -f $case.FailureClass)
    Write-Host ('Source run: {0}' -f $case.SourceRunId)
    Write-Host ('Case file: {0}' -f $selected.FullName) -ForegroundColor DarkGray
    Write-Host 'The council will diagnose the failure and recommend safe next steps. It will not retry or modify the failed pipeline.' -ForegroundColor Yellow
    $confirm=Read-Host 'Run the Recovery Council on this case now? (Y/N)'
    if ($confirm -notmatch '^(?i)y(es)?$') { return }
    Invoke-PipelineDefinition -PipelineId 'Pipeline_Error_Review_Council' -InputTextOverride ([string]$case.RecoveryPrompt)
}
function Invoke-PipelineReliabilityDiagnostics {
    $diagnosticPath=Join-Path $WorkspaceRoot 'Launcher\Engine\Diagnostics\Test-PipelineReliability.ps1'
    $researchDiagnosticPath=Join-Path $WorkspaceRoot 'Launcher\Engine\Diagnostics\Test-PipelineResearchFoundation.ps1'
    $calculationDiagnosticPath=Join-Path $WorkspaceRoot 'Launcher\Engine\Diagnostics\Test-CalculationClaimExtraction.ps1'
    $outputContractDiagnosticPath=Join-Path $WorkspaceRoot 'Launcher\Engine\Diagnostics\Test-PipelineOutputContracts.ps1'
    if (-not (Test-Path -LiteralPath $diagnosticPath -PathType Leaf)) { throw ('Pipeline reliability diagnostic script not found: {0}' -f $diagnosticPath) }
    if (-not (Test-Path -LiteralPath $researchDiagnosticPath -PathType Leaf)) { throw ('Pipeline research-foundation diagnostic script not found: {0}' -f $researchDiagnosticPath) }
    if (-not (Test-Path -LiteralPath $calculationDiagnosticPath -PathType Leaf)) { throw ('Calculation claim extraction diagnostic script not found: {0}' -f $calculationDiagnosticPath) }
    if (-not (Test-Path -LiteralPath $outputContractDiagnosticPath -PathType Leaf)) { throw ('Pipeline output-contract diagnostic script not found: {0}' -f $outputContractDiagnosticPath) }
    Write-Host ''; Write-Host 'Running existing pipeline reliability diagnostics...' -ForegroundColor Cyan
    & $diagnosticPath -WorkspaceRoot $WorkspaceRoot
    Write-Host ''; Write-Host 'Running Pipeline Research Foundation diagnostics...' -ForegroundColor Cyan
    $researchResult=@(& $researchDiagnosticPath -WorkspaceRoot $WorkspaceRoot)
    $researchExitCode=0
    if ($researchResult.Count -gt 0) {
        try { $researchExitCode=[int]$researchResult[-1] } catch { $researchExitCode=1 }
    } else { $researchExitCode=1 }
    if ($researchExitCode -ne 0) { Write-Host 'Pipeline Research Foundation diagnostics reported a failure. Review its timestamped report.' -ForegroundColor Red }
    Write-Host ''; Write-Host 'Running source-grounded calculation extraction diagnostics...' -ForegroundColor Cyan
    $calculationResult=@(& $calculationDiagnosticPath -WorkspaceRoot $WorkspaceRoot)
    $calculationExitCode=0
    if ($calculationResult.Count -gt 0) { try { $calculationExitCode=[int]$calculationResult[-1] } catch { $calculationExitCode=1 } } else { $calculationExitCode=1 }
    if ($calculationExitCode -ne 0) { Write-Host 'Calculation extraction diagnostics reported a failure. Review its timestamped report.' -ForegroundColor Red }
    Write-Host ''; Write-Host 'Running deterministic pipeline output-contract diagnostics...' -ForegroundColor Cyan
    $outputContractResult=@(& $outputContractDiagnosticPath -WorkspaceRoot $WorkspaceRoot)
    $outputContractExitCode=0
    if ($outputContractResult.Count -gt 0) { try { $outputContractExitCode=[int]$outputContractResult[-1] } catch { $outputContractExitCode=1 } } else { $outputContractExitCode=1 }
    if ($outputContractExitCode -ne 0) { Write-Host 'Pipeline output-contract diagnostics reported a failure. Review its timestamped report.' -ForegroundColor Red }
    [void](Read-Host 'Press Enter to return')
}

function Invoke-BenchmarkReviewPacket {
    $exporterPath=Join-Path $WorkspaceRoot 'Launcher\Engine\Export-BenchmarkReviewPacket.ps1'
    if (-not (Test-Path -LiteralPath $exporterPath -PathType Leaf)) { throw ('Benchmark review packet exporter not found: {0}' -f $exporterPath) }
    try {
        & $exporterPath -WorkspaceRoot $WorkspaceRoot -MaxRuns 30 -CopyToClipboard | Out-Null
    } catch {
        $detail=$_.Exception.Message
        $invocation=$_.InvocationInfo
        if ($null -ne $invocation) {
            if (-not [string]::IsNullOrWhiteSpace([string]$invocation.ScriptName)) {
                $detail += (' | Source: {0}' -f $invocation.ScriptName)
            }
            if ([int]$invocation.ScriptLineNumber -gt 0) {
                $detail += (' | Source line: {0}' -f $invocation.ScriptLineNumber)
            }
            if (-not [string]::IsNullOrWhiteSpace([string]$invocation.Line)) {
                $detail += (' | Code: {0}' -f $invocation.Line.Trim())
            }
        }
        if (-not [string]::IsNullOrWhiteSpace([string]$_.ScriptStackTrace)) {
            $detail += (' | Stack: {0}' -f $_.ScriptStackTrace)
        }
        throw ('Benchmark review packet export failed: ' + $detail)
    }
    [void](Read-Host 'Press Enter to return')
}

function Show-ContextDiagnostics {
    $ctx=Get-ActiveContextAndProfile
    $limit=Get-LocalAIKoboldContextLimit -BaseUrl $baseUrl
    # Deliberately exercises non-ASCII text that Windows PowerShell 5.1 can
    # corrupt if JSON strings are not sent as explicit UTF-8 byte arrays.
    $unicodeTest='UTF-8 tokenizer test: Gr'+([char]0x00FC)+([char]0x00DF)+'e, M'+([char]0x00FC)+'ller, caf'+([char]0x00E9)+', '+([char]0x00D7)+', 2 '+([char]0x00D7)+' 3 = 6; '+([char]0x05E2)+([char]0x05D1)+([char]0x05E8)+([char]0x05D9)+([char]0x05EA)+'; '+([char]0x4E2D)+([char]0x6587)+'; '+([char]0xD55C)+([char]0xAD6D)+([char]0xC5B4)+'.'
    $textCount=Get-LocalAIKoboldTextTokenCount -BaseUrl $baseUrl -Text $unicodeTest
    $messages=@(@{role='system';content='LocalAI UTF-8 context diagnostic.'},@{role='user';content=$unicodeTest})
    $messageCount=Get-LocalAIKoboldMessageTokenCount -BaseUrl $baseUrl -Messages $messages
    Write-Host ''; Write-Host 'KoboldCpp Context and UTF-8 Diagnostics' -ForegroundColor Cyan
    Write-Host ('Active model: {0}' -f $ctx.Context.ModelFile)
    Write-Host ('Model API ID: {0}' -f $ctx.Context.ModelId)
    Write-Host ('Actual allocated context: {0} tokens' -f $limit) -ForegroundColor Green
    Write-Host ('Unicode text tokenizer: {0} tokens' -f $textCount) -ForegroundColor Green
    Write-Host ('Unicode chat-message tokenizer: {0} tokens' -f $messageCount) -ForegroundColor Green
    $unicodeDisplayText=$unicodeTest.Substring('UTF-8 tokenizer test: '.Length)
    Write-Host ('Test characters: {0}' -f $unicodeDisplayText) -ForegroundColor DarkGray
    Write-Host 'Endpoint: /api/extra/tokencount (prompt and OpenAI message formats)' -ForegroundColor DarkGray
    Write-Host 'No generation request was sent.' -ForegroundColor DarkGray
    Write-Host ''; [void](Read-Host 'Press Enter to return')
}
function Show-ActiveProfile {
    $ctx=Get-ActiveContextAndProfile; $profile=$ctx.Profile
    Write-Host ''; Write-Host ('Model: {0}' -f $ctx.Context.ModelFile) -ForegroundColor Green; Write-Host ('Profile: {0}' -f $profile.Name) -ForegroundColor Cyan; Write-Host ('System prompt policy: {0}' -f $profile.SystemPromptPolicy); if ($profile.ProfileNotes) { Write-Host ([string]$profile.ProfileNotes) -ForegroundColor DarkGray }
    foreach ($p in $profile.Presets) {
        Write-Host ''; Write-Host ('{0} [{1}]' -f $p.Name,$p.Status) -ForegroundColor Cyan; Write-Host $p.Description
        Write-Host ('Provenance: {0}' -f $p.Provenance) -ForegroundColor DarkGray
        if ($p.Notes) { Write-Host ('Notes: {0}' -f $p.Notes) -ForegroundColor DarkGray }
        foreach ($prop in $p.Parameters.PSObject.Properties) { Write-Host ('  {0,-20} {1}' -f $prop.Name,$prop.Value) }
    }
    Write-Host ''; [void](Read-Host 'Press Enter to return')
}
function Show-ProfileCatalogue {
    Write-Host ''; Write-Host 'Registered model generation profiles' -ForegroundColor Cyan
    foreach ($file in @(Get-ChildItem -LiteralPath $profileRoot -Filter '*.json' -File | Sort-Object Name)) { try { $p=Get-LocalAIJsonFile -Path $file.FullName; $state=if ($p.ReadyForGeneration) {'Ready'} else {'Not configured'}; Write-Host (' {0,-24} {1,-17} {2}' -f $p.Id,$state,$p.Name) } catch { Write-Host (' {0} [INVALID: {1}]' -f $file.Name,$_.Exception.Message) -ForegroundColor Red } }
    Write-Host ''; [void](Read-Host 'Press Enter to return')
}
function Show-ModelAndPipelineFilesMenu {
    while ($true) {
        Clear-Host
        Write-Host 'MODEL AND PIPELINE FILES' -ForegroundColor Cyan
        Write-Host ' 1. Edit the active model generation profile'
        Write-Host ' 2. List registered model profiles'
        Write-Host ' 3. Open ordinary pipeline definitions folder'
        Write-Host ' 4. Open model generation profiles folder'
        Write-Host ' 0. Back'
        $choice=Read-Host 'Select an option'
        switch ($choice) {
            '1' { $ctx=Get-ActiveContextAndProfile; Start-Process -FilePath 'notepad.exe' -ArgumentList ('"'+$ctx.ProfilePath+'"') | Out-Null }
            '2' { Show-ProfileCatalogue }
            '3' { Start-Process -FilePath 'explorer.exe' -ArgumentList ('"'+$pipelineRoot+'"') | Out-Null }
            '4' { Start-Process -FilePath 'explorer.exe' -ArgumentList ('"'+$profileRoot+'"') | Out-Null }
            '0' { return }
            default { Write-Host 'Invalid selection.' -ForegroundColor Yellow; Start-Sleep -Milliseconds 600 }
        }
    }
}
function Show-PipelineSupportMenu {
    while ($true) {
        Clear-Host
        Write-Host 'DIAGNOSTICS, RECOVERY AND REVIEW' -ForegroundColor Cyan
        Write-Host ' 1. Check active context and tokenizer'
        Write-Host ' 2. Review latest pipeline failure with Recovery Council'
        Write-Host ' 3. Run pipeline reliability diagnostics'
        Write-Host ' 4. Export benchmark and pipeline review packet'
        Write-Host ' 0. Back'
        $choice=Read-Host 'Select an option'
        switch ($choice) {
            '1' { Show-ContextDiagnostics }
            '2' { Invoke-LastRecoveryReview }
            '3' { Invoke-PipelineReliabilityDiagnostics }
            '4' { Invoke-BenchmarkReviewPacket }
            '0' { return }
            default { Write-Host 'Invalid selection.' -ForegroundColor Yellow; Start-Sleep -Milliseconds 600 }
        }
    }
}

# Benchmark Campaign Center calls this runner directly with the campaign switch.
# Keep the campaign outside the ordinary pipeline picker and its everyday menu.
if ($OpenBenchmarkCampaign) {
    Invoke-PipelineBenchmarkCampaign
    return
}

while ($true) {
    $script:LastArchivedErrorMessage=''
    Clear-Host
    Write-Host '============================================================' -ForegroundColor DarkCyan
    Write-Host '          PIPELINE WORKBENCH AND MODEL PRESETS' -ForegroundColor Cyan
    Write-Host '============================================================' -ForegroundColor DarkCyan
    Write-Host ('KoboldCpp endpoint: {0}' -f $baseUrl) -ForegroundColor DarkGray
    try {
        $ctx=Get-ActiveContextAndProfile
        Write-Host ('Loaded model: {0}' -f $ctx.Context.ModelFile) -ForegroundColor Green
        Write-Host ('Generation profile: {0}' -f $ctx.Profile.Name) -ForegroundColor Green
    } catch {
        Write-Host ('Model profile: unavailable - {0}' -f $_.Exception.Message) -ForegroundColor Yellow
    }
    Write-Host ''
    Write-Host ' 1. Run a normal multi-model pipeline'
    Write-Host ' 2. Send one request using the active model preset'
    Write-Host ' 3. View active model presets and provenance'
    Write-Host ' 4. Model and pipeline files'
    Write-Host ' 5. Diagnostics, recovery and review'
    Write-Host ' 0. Return to the main launcher'
    Write-Host ''
    $choice=Read-Host 'Select an option'
    try {
        switch ($choice) {
            '1' { Invoke-PipelineDefinition }
            '2' { Invoke-SingleRequest }
            '3' { Show-ActiveProfile }
            '4' { Show-ModelAndPipelineFilesMenu }
            '5' { Show-PipelineSupportMenu }
            '0' { return }
            default { Write-Host 'Invalid selection.' -ForegroundColor Yellow; Start-Sleep -Milliseconds 700 }
        }
    }
    catch {
        $caught = $_
        $lineNumber = 0
        $scriptName = ''
        $sourceLine = ''
        try { $lineNumber = [int]$caught.InvocationInfo.ScriptLineNumber } catch { }
        try { $scriptName = [string]$caught.InvocationInfo.ScriptName } catch { }
        try { $sourceLine = ([string]$caught.InvocationInfo.Line).Trim() } catch { }
        Write-Host ''
        Write-Host ('Operation failed: {0}' -f $caught.Exception.Message) -ForegroundColor Red
        if ($lineNumber -gt 0) { Write-Host ('Location: {0}:{1}' -f $scriptName,$lineNumber) -ForegroundColor DarkYellow }
        if (-not [string]::IsNullOrWhiteSpace($sourceLine)) { Write-Host ('Code: {0}' -f $sourceLine) -ForegroundColor DarkGray }
        $errorEventPath=''
        try {
            if ([string]$script:LastArchivedErrorMessage -ne [string]$caught.Exception.Message) {
                $menuEvent=Save-LocalAIPipelineErrorEvent -WorkspaceRoot $WorkspaceRoot -ErrorMessage $caught.Exception.Message -Source 'RunnerMenuOperation' -ScriptName $scriptName -LineNumber $lineNumber -SourceLine $sourceLine
                $errorEventPath=[string]$menuEvent.JsonPath
            }
            $errorLog = Join-Path $WorkspaceRoot 'Logs\Pipelines\pipeline_runner_errors.log'
            $errorDir = Split-Path -Parent $errorLog
            if (-not (Test-Path -LiteralPath $errorDir -PathType Container)) { New-Item -ItemType Directory -Path $errorDir -Force | Out-Null }
            Add-Content -LiteralPath $errorLog -Encoding UTF8 -Value ('{0} | {1} | {2}:{3} | {4} | event={5}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'),$caught.Exception.Message,$scriptName,$lineNumber,$sourceLine,$errorEventPath)
        } catch { }
        $script:LastArchivedErrorMessage=''
        [void](Read-Host 'Press Enter to return to the module menu')
    }
}
