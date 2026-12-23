[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$WorkspaceRoot,
    [string]$OutputDirectory = '',
    [ValidateRange(1,500)][int]$MaxRuns = 30,
    [switch]$CopyToClipboard
)
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$WorkspaceRoot = [System.IO.Path]::GetFullPath($WorkspaceRoot)
if (-not (Test-Path -LiteralPath $WorkspaceRoot -PathType Container)) { throw ('WorkspaceRoot does not exist: ' + $WorkspaceRoot) }
if ([string]::IsNullOrWhiteSpace($OutputDirectory)) {
    $OutputDirectory = Join-Path $WorkspaceRoot ('Logs\ReviewPackets\' + (Get-Date -Format 'yyyyMMdd_HHmmss_fff'))
} elseif (-not [System.IO.Path]::IsPathRooted($OutputDirectory)) {
    $OutputDirectory = Join-Path $WorkspaceRoot $OutputDirectory
}
$OutputDirectory = [System.IO.Path]::GetFullPath($OutputDirectory)
$workspacePrefix = $WorkspaceRoot.TrimEnd([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar) + [System.IO.Path]::DirectorySeparatorChar
if (-not $OutputDirectory.StartsWith($workspacePrefix,[System.StringComparison]::OrdinalIgnoreCase)) { throw 'OutputDirectory must remain inside the workspace.' }
New-Item -ItemType Directory -Path $OutputDirectory -Force | Out-Null

function Get-ReviewValue {
    param([AllowNull()]$Object,[Parameter(Mandatory=$true)][string]$Name,$Default=$null)
    if ($null -eq $Object) { return $Default }
    if ($Object -is [System.Collections.IDictionary]) {
        if ($Object.Contains($Name)) { return $Object[$Name] }
        return $Default
    }
    $property = $Object.PSObject.Properties[$Name]
    if ($null -ne $property) { return $property.Value }
    return $Default
}
function Get-ReviewText {
    param([AllowNull()]$Value,[string]$Default='',[int]$MaxLength=500)
    if ($null -eq $Value) { return $Default }
    $text = ([string]$Value -replace '[\r\n\t]+',' ').Trim()
    if ([string]::IsNullOrWhiteSpace($text)) { return $Default }
    if ($text.Length -gt $MaxLength) {
        if ($MaxLength -le 3) { $text = $text.Substring(0,$MaxLength) }
        else { $text = $text.Substring(0,$MaxLength - 3) + '...' }
    }
    return $text
}
function Get-ReviewRelativePath {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return '' }
    try {
        if ([System.IO.Path]::IsPathRooted($Path)) { $full = [System.IO.Path]::GetFullPath($Path) }
        else { $full = [System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot $Path)) }
        if ($full.StartsWith($workspacePrefix,[System.StringComparison]::OrdinalIgnoreCase)) { return $full.Substring($workspacePrefix.Length).Replace('\','/') }
        return ('[outside workspace]/' + [System.IO.Path]::GetFileName($full))
    } catch { return [System.IO.Path]::GetFileName($Path) }
}
function Get-ReviewTextHash {
    param([AllowNull()]$Value)
    if ($null -eq $Value) { return '' }
    $text=[string]$Value
    if ($text.Length -eq 0) { return '' }
    $sha=[System.Security.Cryptography.SHA256]::Create()
    try {
        $bytes=[System.Text.Encoding]::UTF8.GetBytes($text)
        return ([System.BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-','').ToLowerInvariant()
    } finally { $sha.Dispose() }
}
function Get-ReviewSafeText {
    param([AllowNull()]$Value,[int]$MaxLength=500)
    if ($null -eq $Value) { return '' }
    # Redact before truncation. Otherwise a long quoted credential crossing the
    # excerpt boundary could leave a partial secret in the compact packet.
    $safe=([string]$Value -replace '[\r\n\t]+',' ').Trim()
    if ([string]::IsNullOrWhiteSpace($safe)) { return '' }
    $safe=[regex]::Replace($safe,'(?i)("(?:api[_-]?key|access[_-]?token|refresh[_-]?token|password|authorization)"\s*:\s*)"[^"]*"','$1"[REDACTED]"')
    $safe=[regex]::Replace($safe,'(?i)(api[_-]?key|access[_-]?token|refresh[_-]?token|password|authorization)\s*[:=]\s*(?:Bearer\s+)?[^\s,;]+','$1=[REDACTED]')
    $safe=[regex]::Replace($safe,'(?i)\bBearer\s+[A-Za-z0-9._~+/-]+=*','Bearer [REDACTED]')
    $safe=[regex]::Replace($safe,'(?i)[A-Z]:\\Users\\[^\\]+','[USER_PROFILE]')
    if ($safe.Length -gt $MaxLength) {
        if ($MaxLength -le 3) { $safe=$safe.Substring(0,$MaxLength) }
        else { $safe=$safe.Substring(0,$MaxLength - 3) + '...' }
    }
    return $safe
}
function Get-ReviewOutputExcerpt {
    param([AllowNull()]$Value,[int]$MaxLength=280)
    if ($null -eq $Value) { return '' }
    $text=[string]$Value
    # Some runtimes place private reasoning in tagged content. Remove complete
    # blocks and fail closed on an unmatched opening tag rather than exporting it.
    $text=[regex]::Replace($text,'(?is)<(think|analysis|reasoning|scratchpad)\b[^>]*>.*?</\1\s*>','[reasoning omitted]')
    $text=[regex]::Replace($text,'(?is)<(think|analysis|reasoning|scratchpad)\b[^>]*>.*$','[reasoning omitted]')
    return (Get-ReviewSafeText $text -MaxLength $MaxLength)
}
function Get-ReviewDurationSeconds {
    param($Start,$End)
    $a=[datetime]::MinValue
    $b=[datetime]::MinValue
    if ([datetime]::TryParse([string]$Start,[ref]$a) -and [datetime]::TryParse([string]$End,[ref]$b)) {
        return [math]::Round(($b-$a).TotalSeconds,2)
    }
    return $null
}
function Get-ReviewRuntimeSettings {
    param($Settings)
    if ($null -eq $Settings) { return $null }
    $mappings=@(
        @{Output='Backend';Names=@('Backend','backend')},
        @{Output='UseVulkan';Names=@('UseVulkan','use_vulkan')},
        @{Output='GpuLayers';Names=@('GpuLayers','gpu_layers')},
        @{Output='ContextSize';Names=@('ContextSize','context_size','Context','context')},
        @{Output='FlashAttention';Names=@('FlashAttention','flash_attention','UseFlashAttention')},
        @{Output='DefaultGenAmount';Names=@('DefaultGenAmount','default_gen_amount','MaxOutputTokens')},
        @{Output='KVCache';Names=@('KVCache','kv_cache')},
        @{Output='KVCacheType';Names=@('KVCacheType','kv_cache_type')},
        @{Output='Threads';Names=@('Threads','threads')},
        @{Output='BatchSize';Names=@('BatchSize','batch_size')},
        @{Output='PhysicalBatchSize';Names=@('PhysicalBatchSize','physical_batch_size')},
        @{Output='NoKVOffload';Names=@('NoKVOffload','no_kv_offload')},
        @{Output='LazyTensors';Names=@('LazyTensors','lazy_tensors')},
        @{Output='SmartCache';Names=@('SmartCache','smartcache')},
        @{Output='UseJinja';Names=@('UseJinja','use_jinja')},
        @{Output='JinjaThinking';Names=@('JinjaThinking','jinja_thinking')},
        @{Output='ThinkEffort';Names=@('ThinkEffort','think_effort')},
        @{Output='AllowSWA';Names=@('AllowSWA','allow_swa')},
        @{Output='ContextShift';Names=@('ContextShift','context_shift')},
        @{Output='FastForwarding';Names=@('FastForwarding','fast_forwarding','UseFastForwarding')},
        @{Output='MoECpuLayers';Names=@('MoECpuLayers','moe_cpu_layers')},
        @{Output='MoEExperts';Names=@('MoEExperts','moe_experts')},
        @{Output='MoECacheMiB';Names=@('MoECacheMiB','moe_cache_mib')},
        @{Output='FFNCpuLayers';Names=@('FFNCpuLayers','ffn_cpu_layers')},
        @{Output='Port';Names=@('Port','port')},
        @{Output='Host';Names=@('Host','host')}
    )
    $result=[ordered]@{}
    foreach($mapping in $mappings) {
        foreach($candidateName in $mapping.Names) {
            $value=Get-ReviewValue -Object $Settings -Name $candidateName -Default $null
            if ($null -ne $value) {
                $result[$mapping.Output]=$value
                break
            }
        }
    }
    if ($result.Count -eq 0) { return $null }
    return [pscustomobject]$result
}
function Get-ReviewHardwareSnapshot {
    param($Snapshot)
    if ($null -eq $Snapshot) { return $null }
    $mappings=@(
        @{Output='Timestamp';Names=@('Timestamp','timestamp','CapturedAt')},
        @{Output='CpuName';Names=@('CpuName','CPUName','cpu_name')},
        @{Output='CpuUsagePercent';Names=@('CpuUsagePercent','CPUUsagePercent','cpu_usage_percent')},
        @{Output='CpuTemperatureC';Names=@('CpuTemperatureC','CPUTemperatureC','cpu_temperature_c')},
        @{Output='CpuPackagePowerW';Names=@('CpuPackagePowerW','CPUPackagePowerW','cpu_package_power_w')},
        @{Output='GpuName';Names=@('GpuName','GPUName','gpu_name')},
        @{Output='GpuUsagePercent';Names=@('GpuUsagePercent','GPUUsagePercent','gpu_usage_percent')},
        @{Output='GpuTemperatureC';Names=@('GpuTemperatureC','GPUTemperatureC','gpu_temperature_c')},
        @{Output='GpuHotspotTemperatureC';Names=@('GpuHotspotTemperatureC','GPUHotspotTemperatureC','gpu_hotspot_temperature_c')},
        @{Output='GpuPowerW';Names=@('GpuPowerW','GPUPowerW','gpu_power_w')},
        @{Output='GpuPowerLimitW';Names=@('GpuPowerLimitW','GPUPowerLimitW','gpu_power_limit_w')},
        @{Output='GpuMemoryUsedMiB';Names=@('GpuMemoryUsedMiB','GPUMemoryUsedMiB','gpu_memory_used_mib')},
        @{Output='GpuMemoryTotalMiB';Names=@('GpuMemoryTotalMiB','GPUMemoryTotalMiB','gpu_memory_total_mib')},
        @{Output='RamUsedMiB';Names=@('RamUsedMiB','RAMUsedMiB','ram_used_mib')},
        @{Output='RamAvailableMiB';Names=@('RamAvailableMiB','RAMAvailableMiB','ram_available_mib')},
        @{Output='CommittedMiB';Names=@('CommittedMiB','CommitChargeMiB','committed_mib')},
        @{Output='ProcessWorkingSetMiB';Names=@('ProcessWorkingSetMiB','process_working_set_mib')},
        @{Output='ProcessPrivateMiB';Names=@('ProcessPrivateMiB','process_private_mib')}
    )
    $result=[ordered]@{}
    foreach($mapping in $mappings) {
        foreach($candidateName in $mapping.Names) {
            $value=Get-ReviewValue -Object $Snapshot -Name $candidateName -Default $null
            if ($null -ne $value) { $result[$mapping.Output]=$value; break }
        }
    }
    if ($result.Count -eq 0) { return $null }
    return [pscustomobject]$result
}
function Get-ReviewSafeLogLine {
    param([string]$Line)
    return (Get-ReviewSafeText $Line -MaxLength 350)
}
function Get-ReviewChildFiles {
    param([string]$Path,[string]$Filter='*',[switch]$Recurse,[System.Collections.ArrayList]$Warnings)
    if (-not (Test-Path -LiteralPath $Path -PathType Container)) { return @() }
    try {
        if ($Recurse) { return @(Get-ChildItem -LiteralPath $Path -Filter $Filter -File -Recurse -ErrorAction Stop) }
        return @(Get-ChildItem -LiteralPath $Path -Filter $Filter -File -ErrorAction Stop)
    } catch {
        if ($null -ne $Warnings) { [void]$Warnings.Add(('Could not enumerate {0}: {1}' -f (Get-ReviewRelativePath $Path),$_.Exception.Message)) }
        return @()
    }
}
function Get-ReviewPropertyCount {
    param([AllowNull()]$Object)
    if ($null -eq $Object) { return 0 }
    # Do not access .Count on PSObject.Properties. In Windows PowerShell 5.1
    # the member collection does not reliably expose Count through this path.
    # Explicit enumeration has stable zero/one/many behaviour.
    $count = 0
    foreach ($property in $Object.PSObject.Properties) { $count++ }
    return [int]$count
}
function Get-ReviewGenerationParameters {
    param($Request)
    $names=@('temperature','top_p','top_k','min_p','rep_pen','rep_pen_range','presence_penalty','frequency_penalty','max_tokens','seed','typical','typical_p','tfs','top_a','sampler_order','mirostat','mirostat_tau','mirostat_eta','dynatemp_range','dynatemp_exponent','min_keep','xtc_probability','xtc_threshold')
    $result=[ordered]@{}
    foreach($name in $names) {
        $value=Get-ReviewValue -Object $Request -Name $name -Default $null
        if ($null -ne $value) { $result[$name]=$value }
    }
    return [pscustomobject]$result
}
function Get-ReviewStageRecord {
    param($Stage)
    $request=Get-ReviewValue -Object $Stage -Name 'Request' -Default $null
    $response=Get-ReviewValue -Object $Stage -Name 'Response' -Default $null
    $usage=Get-ReviewValue -Object $response -Name 'usage' -Default $null
    $promptTokens=Get-ReviewValue -Object $Stage -Name 'PromptTokens' -Default (Get-ReviewValue -Object $usage -Name 'prompt_tokens' -Default $null)
    $completionTokens=Get-ReviewValue -Object $usage -Name 'completion_tokens' -Default $null
    $totalTokens=Get-ReviewValue -Object $usage -Name 'total_tokens' -Default $null
    $choices=@(Get-ReviewValue -Object $response -Name 'choices' -Default @())
    $firstChoice=$null
    if ($choices.Count -gt 0) { $firstChoice=$choices[0] }
    $finish=Get-ReviewValue -Object $Stage -Name 'FinishReason' -Default (Get-ReviewValue -Object $firstChoice -Name 'finish_reason' -Default $null)
    $validation=Get-ReviewValue -Object $Stage -Name 'OutputValidation' -Default $null
    $runtimeSettings=Get-ReviewValue -Object $Stage -Name 'RuntimeSettings' -Default (Get-ReviewValue -Object $Stage -Name 'LaunchSettings' -Default $null)
    $runtimeSettingsRecord=Get-ReviewRuntimeSettings $runtimeSettings
    $generationParameters=Get-ReviewGenerationParameters $request
    $hardwareRecord=Get-ReviewHardwareSnapshot (Get-ReviewValue -Object $Stage -Name 'HardwareSnapshot' -Default (Get-ReviewValue -Object $Stage -Name 'HardwareMetrics' -Default $null))
    $stageDuration=Get-ReviewDurationSeconds (Get-ReviewValue $Stage 'StartedAt' $null) (Get-ReviewValue $Stage 'CompletedAt' $null)
    $requestPayloadHash=''
    if ($null -ne $request) { $requestPayloadHash=Get-ReviewTextHash (ConvertTo-Json -InputObject $request -Depth 30 -Compress) }
    $outputValue=Get-ReviewValue -Object $Stage -Name 'Output' -Default ''
    $outputExcerpt=Get-ReviewOutputExcerpt $outputValue -MaxLength 280
    $stage=[ordered]@{
        Id=(Get-ReviewText (Get-ReviewValue $Stage 'Id' ''))
        Name=(Get-ReviewText (Get-ReviewValue $Stage 'Name' ''))
        Role=(Get-ReviewText (Get-ReviewValue $Stage 'StageRole' ''))
        Status=(Get-ReviewText (Get-ReviewValue $Stage 'Status' 'Unknown'))
        Model=(Get-ReviewText (Get-ReviewValue $Stage 'Model' ''))
        ModelFile=(Get-ReviewRelativePath (Get-ReviewValue $Stage 'ModelFile' ''))
        ModelSHA256=(Get-ReviewText (Get-ReviewValue $Stage 'ModelSHA256' ''))
        ModelProfileId=(Get-ReviewText (Get-ReviewValue $Stage 'ModelProfileId' ''))
        PresetId=(Get-ReviewText (Get-ReviewValue $Stage 'PresetId' ''))
        Preset=(Get-ReviewText (Get-ReviewValue $Stage 'Preset' ''))
        PresetProvenance=(Get-ReviewText (Get-ReviewValue $Stage 'PresetProvenance' ''))
        RuntimeBackend=(Get-ReviewText (Get-ReviewValue $Stage 'RuntimeBackend' ''))
        RuntimeVersion=(Get-ReviewText (Get-ReviewValue $Stage 'RuntimeVersion' ''))
        LaunchProfileId=(Get-ReviewText (Get-ReviewValue $Stage 'LaunchProfileId' ''))
        LaunchProfilePath=(Get-ReviewRelativePath (Get-ReviewValue $Stage 'LaunchProfilePath' ''))
        RuntimeSettings=$runtimeSettingsRecord
        HardwareSnapshot=$hardwareRecord
        PromptTokens=$promptTokens
        ContextLimitTokens=(Get-ReviewValue $Stage 'ContextLimitTokens' $null)
        RequestedMaxTokens=(Get-ReviewValue $Stage 'RequestedMaxTokens' (Get-ReviewValue $request 'max_tokens' $null))
        AppliedMaxTokens=(Get-ReviewValue $Stage 'AppliedMaxTokens' $null)
        CompletionTokens=$completionTokens
        TotalTokens=$totalTokens
        FinishReason=(Get-ReviewText $finish)
        Truncated=(Get-ReviewValue $Stage 'Truncated' $null)
        HttpStatus=(Get-ReviewValue $Stage 'HttpStatus' $null)
        DurationSeconds=$stageDuration
        GenerationParameters=$generationParameters
        GenerationParameterCount=(Get-ReviewPropertyCount -Object $generationParameters)
        MetadataCoverage=[pscustomobject]@{GenerationParameters=((Get-ReviewPropertyCount -Object $generationParameters) -gt 0);RuntimeSettings=($null -ne $runtimeSettingsRecord);HardwareSnapshot=($null -ne $hardwareRecord);StageTiming=($null -ne $stageDuration);OutputValidation=($null -ne $validation)}
        OutputValidationStatus=(Get-ReviewText (Get-ReviewValue $validation 'Status' ''))
        OutputValidationFailureCount=(Get-ReviewValue $validation 'FailureCount' $null)
        ErrorMessage=(Get-ReviewSafeText (Get-ReviewValue $Stage 'ErrorMessage' ''))
        RequestPayloadSHA256=$requestPayloadHash
        SystemPromptSHA256=(Get-ReviewTextHash (Get-ReviewValue $Stage 'SystemPrompt' ''))
        ExpandedPromptSHA256=(Get-ReviewTextHash (Get-ReviewValue $Stage 'ExpandedUserPrompt' ''))
        OutputSHA256=(Get-ReviewTextHash $outputValue)
        OutputCharacters=([string]$outputValue).Length
        OutputExcerptCharacters=$outputExcerpt.Length
        OutputExcerpt=$outputExcerpt
    }
    return [pscustomobject]$stage
}
function Get-ReviewRunRecord {
    param($Run,[string]$SourcePath)
    $stages=New-Object System.Collections.ArrayList
    foreach($stageItem in @(Get-ReviewValue $Run 'Stages' @())) { [void]$stages.Add((Get-ReviewStageRecord $stageItem)) }
    $assessment=Get-ReviewValue $Run 'FailureAssessment' $null
    $failureClass=Get-ReviewText (Get-ReviewValue $assessment 'Classification' '')
    if ([string]::IsNullOrWhiteSpace($failureClass)) {
        $lastStage=$null
        if ($stages.Count -gt 0) { $lastStage=$stages[$stages.Count-1] }
        if ($null -ne $lastStage -and [string]$lastStage.FinishReason -eq 'length') { $failureClass='OUTPUT_BUDGET_EXHAUSTED (inferred from finish_reason)' }
    }
    return [pscustomobject][ordered]@{
        RunId=(Get-ReviewText (Get-ReviewValue $Run 'RunId' ''))
        Name=(Get-ReviewText (Get-ReviewValue $Run 'Name' ''))
        PipelineId=(Get-ReviewText (Get-ReviewValue $Run 'PipelineId' ''))
        PipelinePurpose=(Get-ReviewText (Get-ReviewValue $Run 'PipelinePurpose' ''))
        Status=(Get-ReviewText (Get-ReviewValue $Run 'Status' 'Unknown'))
        StartedAt=(Get-ReviewText (Get-ReviewValue $Run 'StartedAt' ''))
        CompletedAt=(Get-ReviewText (Get-ReviewValue $Run 'CompletedAt' ''))
        DurationSeconds=(Get-ReviewDurationSeconds (Get-ReviewValue $Run 'StartedAt' $null) (Get-ReviewValue $Run 'CompletedAt' $null))
        Model=(Get-ReviewText (Get-ReviewValue $Run 'Model' ''))
        ModelFile=(Get-ReviewRelativePath (Get-ReviewValue $Run 'ModelFile' ''))
        ModelSHA256=(Get-ReviewText (Get-ReviewValue $Run 'ModelSHA256' ''))
        ModelProfile=(Get-ReviewText (Get-ReviewValue $Run 'ModelProfile' ''))
        ModelProfileId=(Get-ReviewText (Get-ReviewValue $Run 'ModelProfileId' ''))
        Endpoint=(Get-ReviewSafeText (Get-ReviewValue $Run 'Endpoint' '') -MaxLength 300)
        RuntimeName=(Get-ReviewText (Get-ReviewValue $Run 'RuntimeName' ''))
        RuntimeVersion=(Get-ReviewText (Get-ReviewValue $Run 'RuntimeVersion' ''))
        RuntimeBackend=(Get-ReviewText (Get-ReviewValue $Run 'RuntimeBackend' ''))
        LaunchProfileId=(Get-ReviewText (Get-ReviewValue $Run 'LaunchProfileId' ''))
        LaunchProfilePath=(Get-ReviewRelativePath (Get-ReviewValue $Run 'LaunchProfilePath' ''))
        RuntimeSettings=(Get-ReviewRuntimeSettings (Get-ReviewValue $Run 'RuntimeSettings' (Get-ReviewValue $Run 'LaunchSettings' $null)))
        HardwareSnapshot=(Get-ReviewHardwareSnapshot (Get-ReviewValue $Run 'HardwareSnapshot' (Get-ReviewValue $Run 'HardwareMetrics' $null)))
        LastCompletedStage=(Get-ReviewText (Get-ReviewValue $Run 'LastCompletedStage' ''))
        LastAttemptedStage=(Get-ReviewText (Get-ReviewValue $Run 'LastAttemptedStage' ''))
        FailureClassification=$failureClass
        FailureConfidence=(Get-ReviewText (Get-ReviewValue $assessment 'Confidence' ''))
        OriginalInputCharacters=([string](Get-ReviewValue $Run 'OriginalInput' '')).Length
        OriginalInputSHA256=(Get-ReviewTextHash (Get-ReviewValue $Run 'OriginalInput' ''))
        ErrorMessage=(Get-ReviewSafeText (Get-ReviewValue $Run 'ErrorMessage' ''))
        OutputValidationStatus=(Get-ReviewText (Get-ReviewValue $Run 'OutputValidationStatus' ''))
        OutputValidationFailureCount=(Get-ReviewValue $Run 'OutputValidationFailureCount' $null)
        CalculationVerificationStatus=(Get-ReviewText (Get-ReviewValue $Run 'CalculationVerificationStatus' ''))
        RetrievalStatus=(Get-ReviewText (Get-ReviewValue $Run 'RetrievalStatus' ''))
        RetrievalResultCount=(Get-ReviewValue $Run 'RetrievalResultCount' $null)
        BenchmarkDatasetName=(Get-ReviewText (Get-ReviewValue $Run 'BenchmarkDatasetName' ''))
        BenchmarkLogged=(Get-ReviewValue $Run 'BenchmarkLogged' $null)
        BenchmarkJsonPath=(Get-ReviewRelativePath (Get-ReviewValue $Run 'BenchmarkJsonPath' ''))
        BenchmarkTextPath=(Get-ReviewRelativePath (Get-ReviewValue $Run 'BenchmarkTextPath' ''))
        EngineeringBenchmarkTrack=(Get-ReviewText (Get-ReviewValue $Run 'EngineeringBenchmarkTrack' ''))
        EngineeringBenchmarkExperimentId=(Get-ReviewText (Get-ReviewValue $Run 'EngineeringBenchmarkExperimentId' ''))
        EngineeringBenchmarkJsonPath=(Get-ReviewRelativePath (Get-ReviewValue $Run 'EngineeringBenchmarkJsonPath' ''))
        EngineeringBenchmarkTextPath=(Get-ReviewRelativePath (Get-ReviewValue $Run 'EngineeringBenchmarkTextPath' ''))
        EngineeringBenchmarkHypothesis=(Get-ReviewText (Get-ReviewValue $Run 'EngineeringBenchmarkHypothesis' '') -MaxLength 1000)
        RecoveryCasePath=(Get-ReviewRelativePath (Get-ReviewValue $Run 'RecoveryCaseJsonPath' ''))
        ErrorEventPath=(Get-ReviewRelativePath (Get-ReviewValue $Run 'ErrorEventJsonPath' ''))
        SourcePath=$SourcePath
        StageCount=$stages.Count
        Stages=@($stages.ToArray())
    }
}
function Read-ReviewJsonFiles {
    param([string[]]$Roots,[string]$Kind,[System.Collections.ArrayList]$Warnings)
    $items=New-Object System.Collections.ArrayList
    foreach($candidateRoot in $Roots) {
        if (-not (Test-Path -LiteralPath $candidateRoot -PathType Container)) { continue }
        foreach($file in @(Get-ReviewChildFiles -Path $candidateRoot -Filter '*.json' -Recurse -Warnings $Warnings | Sort-Object LastWriteTime -Descending)) {
            try {
                $obj=Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
                [void]$items.Add([pscustomobject]@{Object=$obj;Path=$file.FullName;Kind=$Kind;LastWriteTime=$file.LastWriteTime})
            } catch {
                [void]$Warnings.Add(('Skipped malformed JSON ({0}): {1}' -f (Get-ReviewRelativePath $file.FullName),$_.Exception.Message))
            }
        }
    }
    return @($items.ToArray())
}

$warnings=New-Object System.Collections.ArrayList
$runRoots=@((Join-Path $WorkspaceRoot 'Logs\Pipelines'),(Join-Path $WorkspaceRoot 'Logs\Benchmarks'))
$runCandidates=@(Read-ReviewJsonFiles -Roots $runRoots -Kind 'Run' -Warnings $warnings)
$runMap=@{}
foreach($candidate in $runCandidates) {
    $runObj=$candidate.Object
    $runId=Get-ReviewText (Get-ReviewValue $runObj 'RunId' '')
    $stages=Get-ReviewValue $runObj 'Stages' $null
    if ([string]::IsNullOrWhiteSpace($runId) -or $null -eq $stages) { continue }
    $replaceExisting=$false
    if (-not $runMap.ContainsKey($runId)) { $replaceExisting=$true }
    else {
        $existing=$runMap[$runId]
        if (@($stages).Count -gt [int]$existing.StageCount) { $replaceExisting=$true }
        elseif (@($stages).Count -eq [int]$existing.StageCount -and $candidate.LastWriteTime -gt [datetime]$existing.SourceLastWriteTime) { $replaceExisting=$true }
    }
    if ($replaceExisting) {
        $record=Get-ReviewRunRecord -Run $runObj -SourcePath (Get-ReviewRelativePath $candidate.Path)
        $record | Add-Member -NotePropertyName SourceLastWriteTime -NotePropertyValue $candidate.LastWriteTime.ToString('o') -Force
        $runMap[$runId]=$record
    }
}
$uniqueRunCount=$runMap.Count
$runs=@($runMap.Values | Sort-Object StartedAt -Descending | Select-Object -First $MaxRuns)

$diagnostics=New-Object System.Collections.ArrayList
$diagnosticRoot=Join-Path $WorkspaceRoot 'Logs\Diagnostics'
if (Test-Path -LiteralPath $diagnosticRoot -PathType Container) {
    foreach($file in @(Get-ReviewChildFiles -Path $diagnosticRoot -Filter '*.txt' -Recurse -Warnings $warnings | Sort-Object LastWriteTime -Descending | Select-Object -First 80)) {
        try {
            $content=Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8
            $status='UNKNOWN'
            if ($content -match '(?im)^Status:\s*(PASS|FAIL|INFO)\s*$') { $status=$matches[1].ToUpperInvariant() }
            elseif ($content -match '(?im)^\s*(PASS|FAIL|INFO)\s+\|') { $status=$matches[1].ToUpperInvariant() }
            elseif ($content -match '(?im)\bPASS:\s*\d+\s*\|\s*FAIL:\s*\d+') { $status='SUMMARY' }
            $brief=''
            $lines=@($content -split "`r?`n")
            foreach($line in $lines) {
                if ($line -match '(?i)^(PASS|FAIL|INFO):|^(PASS|FAIL|INFO)\s+\|') { $brief=Get-ReviewText $line; break }
            }
            [void]$diagnostics.Add([pscustomobject]@{
                Path=(Get-ReviewRelativePath $file.FullName)
                Status=$status
                Title=(Get-ReviewText ($lines | Select-Object -First 2 | Select-Object -Last 1))
                Brief=$brief
                LastWriteTime=$file.LastWriteTime.ToString('o')
            })
        } catch { [void]$warnings.Add(('Could not read diagnostic report {0}: {1}' -f (Get-ReviewRelativePath $file.FullName),$_.Exception.Message)) }
    }
}

$pipelines=New-Object System.Collections.ArrayList
$pipelineRoot=Join-Path $WorkspaceRoot 'Config\Pipelines'
if (Test-Path -LiteralPath $pipelineRoot -PathType Container) {
    foreach($file in @(Get-ReviewChildFiles -Path $pipelineRoot -Filter '*.json' -Recurse -Warnings $warnings | Sort-Object FullName)) {
        try {
            $d=Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
            $stagesOut=New-Object System.Collections.ArrayList
            foreach($stage in @(Get-ReviewValue $d 'Stages' @())) {
                [void]$stagesOut.Add([pscustomobject]@{
                    Id=(Get-ReviewText (Get-ReviewValue $stage 'Id' ''))
                    Role=(Get-ReviewText (Get-ReviewValue $stage 'StageRole' ''))
                    ModelProfileId=(Get-ReviewText (Get-ReviewValue $stage 'ModelProfileId' ''))
                    ModelFile=(Get-ReviewRelativePath (Get-ReviewValue $stage 'ModelFile' ''))
                    PresetId=(Get-ReviewText (Get-ReviewValue $stage 'GenerationPresetId' (Get-ReviewValue $stage 'PresetId' '')))
                })
            }
            $rel=Get-ReviewRelativePath $file.FullName
            $life='Active'
            if ($rel -match '(?i)(^|/)Archive/') { $life='Archived' }
            [void]$pipelines.Add([pscustomobject]@{
                Id=(Get-ReviewText (Get-ReviewValue $d 'Id' $file.BaseName))
                Name=(Get-ReviewText (Get-ReviewValue $d 'Name' ''))
                Purpose=(Get-ReviewText (Get-ReviewValue $d 'PipelinePurpose' (Get-ReviewValue $d 'Description' '')))
                Lifecycle=$life
                Path=$rel
                StageCount=$stagesOut.Count
                Stages=@($stagesOut.ToArray())
            })
        } catch { [void]$warnings.Add(('Skipped pipeline definition {0}: {1}' -f (Get-ReviewRelativePath $file.FullName),$_.Exception.Message)) }
    }
}

$profiles=New-Object System.Collections.ArrayList
$profileRoot=Join-Path $WorkspaceRoot 'Config\GenerationProfiles\KoboldCpp'
if (Test-Path -LiteralPath $profileRoot -PathType Container) {
    foreach($file in @(Get-ReviewChildFiles -Path $profileRoot -Filter '*.json' -Warnings $warnings | Sort-Object Name)) {
        try {
            $p=Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
            $presetList=New-Object System.Collections.ArrayList
            foreach($preset in @(Get-ReviewValue $p 'Presets' @())) {
                $params=Get-ReviewValue $preset 'Parameters' $null
                [void]$presetList.Add([pscustomobject]@{
                    Id=(Get-ReviewText (Get-ReviewValue $preset 'Id' ''))
                    Name=(Get-ReviewText (Get-ReviewValue $preset 'Name' ''))
                    Status=(Get-ReviewText (Get-ReviewValue $preset 'Status' ''))
                    Provenance=(Get-ReviewText (Get-ReviewValue $preset 'Provenance' ''))
                    Parameters=(Get-ReviewGenerationParameters $params)
                })
            }
            [void]$profiles.Add([pscustomobject]@{
                Id=(Get-ReviewText (Get-ReviewValue $p 'Id' ''))
                Name=(Get-ReviewText (Get-ReviewValue $p 'Name' $file.BaseName))
                ModelFile=(Get-ReviewRelativePath (Get-ReviewValue $p 'ModelFile' ''))
                DefaultPreset=(Get-ReviewText (Get-ReviewValue $p 'DefaultPreset' ''))
                ReadyForGeneration=(Get-ReviewValue $p 'ReadyForGeneration' $null)
                Path=(Get-ReviewRelativePath $file.FullName)
                Presets=@($presetList.ToArray())
            })
        } catch { [void]$warnings.Add(('Skipped generation profile {0}: {1}' -f $file.Name,$_.Exception.Message)) }
    }
}

$runtimeProfiles=New-Object System.Collections.ArrayList
$runtimeProfileRoot=Join-Path $WorkspaceRoot 'Config\LaunchProfiles\KoboldCpp'
if (Test-Path -LiteralPath $runtimeProfileRoot -PathType Container) {
    foreach($file in @(Get-ReviewChildFiles -Path $runtimeProfileRoot -Filter '*.json' -Warnings $warnings | Sort-Object Name)) {
        try {
            $rp=Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
            [void]$runtimeProfiles.Add([pscustomobject]@{
                Id=(Get-ReviewText (Get-ReviewValue $rp 'Id' $file.BaseName))
                Name=(Get-ReviewText (Get-ReviewValue $rp 'Name' ''))
                ModelFile=(Get-ReviewRelativePath (Get-ReviewValue $rp 'ModelFile' ''))
                Backend=(Get-ReviewText (Get-ReviewValue $rp 'Backend' ''))
                Parameters=(Get-ReviewRuntimeSettings (Get-ReviewValue $rp 'Parameters' $rp))
                Path=(Get-ReviewRelativePath $file.FullName)
            })
        } catch { [void]$warnings.Add(('Skipped launch profile {0}: {1}' -f $file.Name,$_.Exception.Message)) }
    }
}

$activeRuntimeStates=New-Object System.Collections.ArrayList
$stateRoot=Join-Path $WorkspaceRoot 'Launcher\State'
if (Test-Path -LiteralPath $stateRoot -PathType Container) {
    foreach($file in @(Get-ReviewChildFiles -Path $stateRoot -Filter '*.json' -Warnings $warnings | Sort-Object LastWriteTime -Descending | Select-Object -First 10)) {
        try {
            $state=Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
            [void]$activeRuntimeStates.Add([pscustomobject]@{
                Path=(Get-ReviewRelativePath $file.FullName)
                ModelFile=(Get-ReviewRelativePath (Get-ReviewValue $state 'ModelFile' ''))
                ModelId=(Get-ReviewText (Get-ReviewValue $state 'ModelId' ''))
                Port=(Get-ReviewValue $state 'Port' $null)
                ProcessId=(Get-ReviewValue $state 'ProcessId' $null)
                LastWriteTime=$file.LastWriteTime.ToString('o')
            })
        } catch { [void]$warnings.Add(('Skipped runtime state {0}: {1}' -f $file.Name,$_.Exception.Message)) }
    }
}

$recoveryCases=New-Object System.Collections.ArrayList
$recoveryRoot=Join-Path $WorkspaceRoot 'Logs\Pipelines\RecoveryQueue'
if (Test-Path -LiteralPath $recoveryRoot -PathType Container) {
    foreach($file in @(Get-ReviewChildFiles -Path $recoveryRoot -Filter '*.json' -Recurse -Warnings $warnings | Sort-Object LastWriteTime -Descending | Select-Object -First 25)) {
        try {
            $case=Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
            $recoveryPrompt=Get-ReviewValue $case 'RecoveryPrompt' ''
            [void]$recoveryCases.Add([pscustomobject]@{
                SourceRunId=(Get-ReviewText (Get-ReviewValue $case 'SourceRunId' (Get-ReviewValue $case 'RunId' '')))
                PipelineId=(Get-ReviewText (Get-ReviewValue $case 'PipelineId' ''))
                PipelineName=(Get-ReviewText (Get-ReviewValue $case 'PipelineName' ''))
                FailureClass=(Get-ReviewText (Get-ReviewValue $case 'FailureClass' (Get-ReviewValue $case 'FailureClassification' '')))
                FailedStageId=(Get-ReviewText (Get-ReviewValue $case 'FailedStageId' ''))
                FailedStageName=(Get-ReviewText (Get-ReviewValue $case 'FailedStageName' ''))
                RecoveryPromptCharacters=([string]$recoveryPrompt).Length
                Path=(Get-ReviewRelativePath $file.FullName)
            })
        } catch { [void]$warnings.Add(('Skipped recovery case {0}: {1}' -f (Get-ReviewRelativePath $file.FullName),$_.Exception.Message)) }
    }
}

$calculationReports=New-Object System.Collections.ArrayList
$calculationRoot=Join-Path $WorkspaceRoot 'Logs\Calculations'
if (Test-Path -LiteralPath $calculationRoot -PathType Container) {
    foreach($file in @(Get-ReviewChildFiles -Path $calculationRoot -Filter '*.json' -Recurse -Warnings $warnings | Sort-Object LastWriteTime -Descending | Select-Object -First 30)) {
        try {
            $calc=Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
            [void]$calculationReports.Add([pscustomobject]@{
                RunId=(Get-ReviewText (Get-ReviewValue $calc 'RunId' ''))
                Status=(Get-ReviewText (Get-ReviewValue $calc 'Status' (Get-ReviewValue $calc 'VerificationStatus' '')))
                Passed=(Get-ReviewValue $calc 'Passed' $null)
                Failed=(Get-ReviewValue $calc 'Failed' $null)
                Path=(Get-ReviewRelativePath $file.FullName)
            })
        } catch { [void]$warnings.Add(('Skipped calculation report {0}: {1}' -f (Get-ReviewRelativePath $file.FullName),$_.Exception.Message)) }
    }
}

$errorEvents=New-Object System.Collections.ArrayList
$errorRoot=Join-Path $WorkspaceRoot 'Logs\Pipelines\ErrorArchive'
if (Test-Path -LiteralPath $errorRoot -PathType Container) {
    foreach($file in @(Get-ReviewChildFiles -Path $errorRoot -Filter '*.json' -Recurse -Warnings $warnings | Sort-Object LastWriteTime -Descending | Select-Object -First 40)) {
        try {
            $e=Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
            $stageEvidence=Get-ReviewValue $e 'StageEvidence' $null
            [void]$errorEvents.Add([pscustomobject]@{
                EventId=(Get-ReviewText (Get-ReviewValue $e 'EventId' $file.BaseName))
                RunId=(Get-ReviewText (Get-ReviewValue $e 'RunId' ''))
                PipelineId=(Get-ReviewText (Get-ReviewValue $e 'PipelineId' ''))
                Source=(Get-ReviewText (Get-ReviewValue $e 'Source' ''))
                Classification=(Get-ReviewText (Get-ReviewValue $e 'Classification' ''))
                Confidence=(Get-ReviewText (Get-ReviewValue $e 'Confidence' ''))
                StageId=(Get-ReviewText (Get-ReviewValue $stageEvidence 'StageId' ''))
                Model=(Get-ReviewText (Get-ReviewValue $stageEvidence 'Model' ''))
                PresetId=(Get-ReviewText (Get-ReviewValue $stageEvidence 'PresetId' ''))
                ErrorMessage=(Get-ReviewSafeText (Get-ReviewValue $e 'ErrorMessage' ''))
                Path=(Get-ReviewRelativePath $file.FullName)
            })
        } catch { [void]$warnings.Add(('Skipped error event {0}: {1}' -f (Get-ReviewRelativePath $file.FullName),$_.Exception.Message)) }
    }
}

$errorLogLines=New-Object System.Collections.ArrayList
$logsRoot=Join-Path $WorkspaceRoot 'Logs'
if (Test-Path -LiteralPath $logsRoot -PathType Container) {
    foreach($file in @(Get-ReviewChildFiles -Path $logsRoot -Filter 'pipeline_runner_errors.log' -Recurse -Warnings $warnings | Sort-Object LastWriteTime -Descending | Select-Object -First 3)) {
        try {
            $tail=@(Get-Content -LiteralPath $file.FullName -Encoding UTF8 -ErrorAction Stop | Select-Object -Last 20)
            foreach($line in $tail) {
                [void]$errorLogLines.Add([pscustomobject]@{Path=(Get-ReviewRelativePath $file.FullName);Line=(Get-ReviewSafeLogLine $line)})
            }
        } catch { [void]$warnings.Add(('Could not read runner error log {0}: {1}' -f (Get-ReviewRelativePath $file.FullName),$_.Exception.Message)) }
    }
}

$benchmarkAssets=New-Object System.Collections.ArrayList
$benchmarkAssetRoots=@((Join-Path $WorkspaceRoot 'Documentation\Benchmarks'),(Join-Path $WorkspaceRoot 'Config\Benchmarks'),(Join-Path $WorkspaceRoot 'Config\BenchmarkScenes'))
foreach($assetRoot in $benchmarkAssetRoots) {
    if (-not (Test-Path -LiteralPath $assetRoot -PathType Container)) { continue }
    foreach($file in @(Get-ReviewChildFiles -Path $assetRoot -Filter '*' -Recurse -Warnings $warnings | Where-Object { $_.Extension -match '(?i)^\.(txt|json|md|yaml|yml|csv)$' } | Sort-Object FullName)) {
        try {
            [void]$benchmarkAssets.Add([pscustomobject]@{
                Name=$file.Name
                Path=(Get-ReviewRelativePath $file.FullName)
                Extension=$file.Extension.ToLowerInvariant()
                LengthBytes=[long]$file.Length
                SHA256=(Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
                ModifiedAt=$file.LastWriteTime.ToString('o')
            })
        } catch { [void]$warnings.Add(('Could not fingerprint benchmark source {0}: {1}' -f (Get-ReviewRelativePath $file.FullName),$_.Exception.Message)) }
    }
}

$MaxMarkdownRuns=12
$summary=[pscustomobject]@{
    RunCount=$runs.Count
    MarkdownRunCount=[math]::Min($runs.Count,$MaxMarkdownRuns)
    DiscoveredUniqueRunCount=$uniqueRunCount
    OmittedRunCount=[math]::Max(0,($uniqueRunCount - $runs.Count))
    CompletedCount=@($runs | Where-Object {$_.Status -match '(?i)^(Completed|Success)$'}).Count
    FailedCount=@($runs | Where-Object {$_.Status -match '(?i)^(Failed|Error)$'}).Count
    OtherStatusCount=@($runs | Where-Object {$_.Status -notmatch '(?i)^(Completed|Success|Failed|Error)$'}).Count
    PipelineDefinitionCount=$pipelines.Count
    ActivePipelineCount=@($pipelines | Where-Object {$_.Lifecycle -eq 'Active'}).Count
    ArchivedPipelineCount=@($pipelines | Where-Object {$_.Lifecycle -eq 'Archived'}).Count
    GenerationProfileCount=$profiles.Count
    RuntimeProfileCount=$runtimeProfiles.Count
    ActiveRuntimeStateCount=$activeRuntimeStates.Count
    RecoveryCaseCount=$recoveryCases.Count
    CalculationReportCount=$calculationReports.Count
    DiagnosticReportCount=$diagnostics.Count
    ErrorEventCount=$errorEvents.Count
    BenchmarkAssetCount=$benchmarkAssets.Count
    WarningCount=$warnings.Count
}
$packet=[pscustomobject][ordered]@{
    SchemaVersion=1
    PacketType='LocalAI_Benchmark_Review_Packet'
    GeneratedAt=(Get-Date).ToString('o')
    WorkspaceRoot=$WorkspaceRoot
    Coverage=@('Pipeline and benchmark run JSON','Stage-level runtime/generation metadata and capture-coverage flags','Diagnostic reports','Benchmark source/scene fingerprints (content not copied)','Active and archived pipeline definitions','KoboldCpp generation profiles and presets','KoboldCpp launch profiles','Per-run error-event archive','Recent runner error-log lines with basic secret/path redaction')
    Summary=$summary
    Runs=@($runs)
    BenchmarkAssets=@($benchmarkAssets.ToArray())
    Diagnostics=@($diagnostics.ToArray())
    Pipelines=@($pipelines.ToArray())
    GenerationProfiles=@($profiles.ToArray())
    RuntimeProfiles=@($runtimeProfiles.ToArray())
    ActiveRuntimeStates=@($activeRuntimeStates.ToArray())
    RecoveryCases=@($recoveryCases.ToArray())
    CalculationReports=@($calculationReports.ToArray())
    ErrorEvents=@($errorEvents.ToArray())
    RecentRunnerErrors=@($errorLogLines.ToArray())
    Warnings=@($warnings.ToArray())
    Exclusions=@('Original/system/expanded prompts and full model outputs are not copied. A sanitized excerpt of up to 280 characters may be included for quick review.','Raw run JSON, recovery cases, benchmark logs and full stage records remain the authoritative evidence.','This exporter does not call an LLM, contact KoboldCpp, change profiles, or modify source logs.')
}
$jsonPath=Join-Path $OutputDirectory 'BenchmarkReviewPacket.json'
$markdownPath=Join-Path $OutputDirectory 'BenchmarkReviewPacket.md'
$jsonText=$packet | ConvertTo-Json -Depth 30
$jsonText | Set-Content -LiteralPath $jsonPath -Encoding UTF8

$md=New-Object System.Collections.Generic.List[string]
$md.Add('# LocalAI Benchmark / Pipeline Review Packet')
$md.Add('')
$md.Add(('Generated: {0}' -f $packet.GeneratedAt))
$md.Add(('Workspace: {0}' -f $WorkspaceRoot))
$md.Add('')
$md.Add('## Inventory')
$md.Add(('- Runs in JSON: {0} of {1} unique discovered (omitted {2}; completed {3}, failed {4}, other {5}; maximum {6})' -f $summary.RunCount,$summary.DiscoveredUniqueRunCount,$summary.OmittedRunCount,$summary.CompletedCount,$summary.FailedCount,$summary.OtherStatusCount,$MaxRuns))
$md.Add(('- Runs summarized below: {0} most recent; the JSON packet retains all {1} included runs.' -f $summary.MarkdownRunCount,$summary.RunCount))
$md.Add(('- Pipeline definitions: {0} active, {1} archived' -f $summary.ActivePipelineCount,$summary.ArchivedPipelineCount))
$md.Add(('- Generation profiles: {0}; runtime profiles: {1}; active runtime states: {2}; diagnostics: {3}; recovery cases: {4}; calculations: {5}; error events: {6}; benchmark assets: {7}; warnings: {8}' -f $summary.GenerationProfileCount,$summary.RuntimeProfileCount,$summary.ActiveRuntimeStateCount,$summary.DiagnosticReportCount,$summary.RecoveryCaseCount,$summary.CalculationReportCount,$summary.ErrorEventCount,$summary.BenchmarkAssetCount,$summary.WarningCount))
$md.Add('')
$md.Add('## Run results')
if ($runs.Count -eq 0) { $md.Add('No run JSON matching the expected RunId + Stages schema was found.') }
foreach($run in @($runs | Select-Object -First $MaxMarkdownRuns)) {
    $md.Add('')
    $md.Add(('### {0} | {1} | {2}' -f $run.RunId,$run.Status,$run.Name))
    $md.Add(('Pipeline: `{0}` | track: `{1}` | experiment: `{2}`' -f $run.PipelineId,$run.EngineeringBenchmarkTrack,$run.EngineeringBenchmarkExperimentId))
    $md.Add(('Time: {0} to {1} ({2}s) | model/profile: {3} / {4}' -f $run.StartedAt,$run.CompletedAt,$run.DurationSeconds,$run.Model,$run.ModelProfileId))
    if ($null -ne $run.HardwareSnapshot) { $md.Add(('Run hardware: {0}' -f (ConvertTo-Json -InputObject $run.HardwareSnapshot -Depth 8 -Compress))) }
    $md.Add(('Last completed: `{0}` | last attempted: `{1}` | failure: `{2}`' -f $run.LastCompletedStage,$run.LastAttemptedStage,$run.FailureClassification))
    if (-not [string]::IsNullOrWhiteSpace($run.ErrorMessage)) { $md.Add(('Error: {0}' -f $run.ErrorMessage)) }
    $md.Add(('Validation: {0} (failures {1}) | calculations: {2} | retrieval: {3} ({4} results)' -f $run.OutputValidationStatus,$run.OutputValidationFailureCount,$run.CalculationVerificationStatus,$run.RetrievalStatus,$run.RetrievalResultCount))
    $md.Add(('Benchmark dataset: `{0}` | logged: `{1}` | source: `{2}` | benchmark JSON/TXT: `{3}` / `{4}`' -f $run.BenchmarkDatasetName,$run.BenchmarkLogged,$run.SourcePath,$run.BenchmarkJsonPath,$run.BenchmarkTextPath))
    foreach($stage in $run.Stages) {
        $paramText=($stage.GenerationParameters.PSObject.Properties | ForEach-Object { '{0}={1}' -f $_.Name,$_.Value }) -join ', '
        $runtimeText='not captured'
        if ($null -ne $stage.RuntimeSettings) { $runtimeText=ConvertTo-Json -InputObject $stage.RuntimeSettings -Depth 8 -Compress }
        $hardwareText='not captured'
        if ($null -ne $stage.HardwareSnapshot) { $hardwareText=ConvertTo-Json -InputObject $stage.HardwareSnapshot -Depth 8 -Compress }
        $coverageText=ConvertTo-Json -InputObject $stage.MetadataCoverage -Depth 5 -Compress
        $md.Add(('  - **{0}** ({1}; {2}) model `{3}` file `{4}` SHA `{5}` profile `{6}` preset `{7}`; runtime `{8}` v`{9}`; launch `{10}`; prompt {11}/{12}; output requested/applied {13}/{14}; completion {15}; duration {16}s; finish `{17}`; truncated `{18}`; params: {19}; runtime settings: `{20}`; hardware: `{21}`; capture: `{22}`; output SHA256 `{23}`' -f $stage.Id,$stage.Status,$stage.Role,$stage.Model,$stage.ModelFile,$stage.ModelSHA256,$stage.ModelProfileId,$stage.PresetId,$stage.RuntimeBackend,$stage.RuntimeVersion,$stage.LaunchProfileId,$stage.PromptTokens,$stage.ContextLimitTokens,$stage.RequestedMaxTokens,$stage.AppliedMaxTokens,$stage.CompletionTokens,$stage.DurationSeconds,$stage.FinishReason,$stage.Truncated,$paramText,$runtimeText,$hardwareText,$coverageText,$stage.OutputSHA256))
        if (-not [string]::IsNullOrWhiteSpace($stage.ErrorMessage)) { $md.Add(('    Error: {0}' -f $stage.ErrorMessage)) }
        if (-not [string]::IsNullOrWhiteSpace($stage.OutputExcerpt)) { $md.Add(('    Output excerpt ({0} of {1} chars): {2}' -f $stage.OutputExcerptCharacters,$stage.OutputCharacters,$stage.OutputExcerpt)) }
    }
}
$md.Add('')
$md.Add('## Benchmark source definitions (fingerprints only)')
foreach($asset in $benchmarkAssets) { $md.Add(('- `{0}` ({1} bytes) SHA256 `{2}`; `{3}`' -f $asset.Path,$asset.LengthBytes,$asset.SHA256,$asset.ModifiedAt)) }
$md.Add('')
$md.Add('## Diagnostic results (most recent first)')
foreach($d in @($diagnostics | Select-Object -First 35)) { $md.Add(('- {0}: **{1}** | {2} | {3}' -f $d.Status,$d.Path,$d.Title,$d.Brief)) }
$md.Add('')
$md.Add('## Pipeline definitions')
foreach($p in $pipelines) {
    $stageNames=@($p.Stages | ForEach-Object { '{0}:{1}/{2}' -f $_.Id,$_.ModelProfileId,$_.PresetId }) -join '; '
    $md.Add(('- [{0}] `{1}` - {2}; stages: {3}; file: `{4}`' -f $p.Lifecycle,$p.Id,$p.Purpose,$stageNames,$p.Path))
}
$md.Add('')
$md.Add('## Generation profiles')
foreach($p in $profiles) {
    $md.Add(('- `{0}` / {1}; default `{2}`; file `{3}`' -f $p.Id,$p.Name,$p.DefaultPreset,$p.Path))
    foreach($preset in $p.Presets) {
        $presetParams=''
        if ($null -ne $preset.Parameters) { $presetParams=(($preset.Parameters.PSObject.Properties | ForEach-Object { '{0}={1}' -f $_.Name,$_.Value }) -join ', ') }
        $md.Add(('  - {0} [{1}] ({2}): {3}' -f $preset.Id,$preset.Status,$preset.Provenance,$presetParams))
    }
}
$md.Add('')
$md.Add('## Runtime launch profiles')
foreach($p in $runtimeProfiles) { $runtimeProfileParams='not captured'; if ($null -ne $p.Parameters) { $runtimeProfileParams=ConvertTo-Json -InputObject $p.Parameters -Depth 8 -Compress }; $md.Add(('- `{0}` / {1}; backend `{2}`; model `{3}`; settings `{4}`; file `{5}`' -f $p.Id,$p.Name,$p.Backend,$p.ModelFile,$runtimeProfileParams,$p.Path)) }
$md.Add('')
$md.Add('## Recovery cases')
foreach($r in $recoveryCases) { $md.Add(('- run `{0}` pipeline `{1}` failure `{2}` stage `{3}` / {4}; recovery prompt {5} chars; `{6}`' -f $r.SourceRunId,$r.PipelineId,$r.FailureClass,$r.FailedStageId,$r.FailedStageName,$r.RecoveryPromptCharacters,$r.Path)) }
$md.Add('')
$md.Add('## Calculation reports')
foreach($c in $calculationReports) { $md.Add(('- run `{0}` status `{1}` passed `{2}` failed `{3}`; `{4}`' -f $c.RunId,$c.Status,$c.Passed,$c.Failed,$c.Path)) }
$md.Add('')
$md.Add('## Active runtime state')
foreach($r in $activeRuntimeStates) { $md.Add(('- model `{0}` id `{1}` port `{2}` PID `{3}`; `{4}`' -f $r.ModelFile,$r.ModelId,$r.Port,$r.ProcessId,$r.Path)) }
$md.Add('')
$md.Add('## Error events')
foreach($e in $errorEvents) { $md.Add(('- `{0}` run `{1}` stage `{2}` class `{3}` model `{4}` preset `{5}`: {6} | `{7}`' -f $e.EventId,$e.RunId,$e.StageId,$e.Classification,$e.Model,$e.PresetId,$e.ErrorMessage,$e.Path)) }
$md.Add('')
$md.Add('## Recent runner errors')
foreach($e in $errorLogLines) { $md.Add(('- `{0}`: {1}' -f $e.Path,$e.Line)) }
$md.Add('')
$md.Add('## Warnings and interpretation limits')
foreach($w in $warnings) { $md.Add(('- {0}' -f $w)) }
if ($warnings.Count -eq 0) { $md.Add('- No malformed or unreadable source files were detected in scanned paths.') }
$md.Add('- This is a deterministic metadata extraction, not an LLM quality assessment.')
$md.Add('- A completed status is not a quality pass. Interpret output validation and stage-level evidence separately.')
$md.Add('- Inferred failure classifications are labelled as inferred; source classifications are not silently replaced.')
$md.Add('- Original prompts, expanded prompts and full outputs are omitted. Use the source paths and RunIds to inspect raw evidence.')
$markdownText=$md -join [Environment]::NewLine
$markdownText | Set-Content -LiteralPath $markdownPath -Encoding UTF8

$copied=$false
if ($CopyToClipboard) {
    try {
        if (Get-Command Set-Clipboard -ErrorAction SilentlyContinue) {
            Set-Clipboard -Value $markdownText
            $copied=$true
        }
    } catch { $copied=$false }
}
Write-Host ''
Write-Host 'Benchmark review packet created.' -ForegroundColor Green
Write-Host ('Runs: {0} | pipeline definitions: {1} | diagnostics: {2} | error events: {3} | warnings: {4}' -f $summary.RunCount,$summary.PipelineDefinitionCount,$summary.DiagnosticReportCount,$summary.ErrorEventCount,$summary.WarningCount)
Write-Host ('Markdown: {0}' -f $markdownPath) -ForegroundColor Cyan
Write-Host ('JSON: {0}' -f $jsonPath) -ForegroundColor DarkGray
if ($CopyToClipboard) {
    if ($copied) { Write-Host 'Compact Markdown report copied to clipboard.' -ForegroundColor Green }
    else { Write-Host 'Clipboard copy unavailable in this session. Open the Markdown report and copy its contents.' -ForegroundColor Yellow }
}
[pscustomobject]@{MarkdownPath=$markdownPath;JsonPath=$jsonPath;RunCount=$summary.RunCount;Warnings=$summary.WarningCount;ClipboardCopied=$copied}
