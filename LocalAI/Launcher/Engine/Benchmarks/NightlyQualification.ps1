# Nightly single-model launch/preset qualification. Integrates with the existing
# Standalone Model Benchmark Workbench queue and Runtime Manager. PS 5.1.
$script:NightlyPlanPath = Join-Path $WorkspaceRoot 'Config\Benchmarks\Standalone\NightlyExperimentPlan.json'
$script:NightlyPreflightRoot = Join-Path $WorkspaceRoot 'Logs\Diagnostics\NightlyPreflight'
$script:NightlyEvidenceIndexPath = Join-Path $WorkspaceRoot 'Logs\Benchmarks\StandaloneModel\QualificationIndex.json'
$script:NightlyQueuePath = $queuePath
$script:NightlyCooldownPath = Join-Path $WorkspaceRoot 'Launcher\Engine\Compute\ThermalCooldownGate.ps1'
if (Test-Path -LiteralPath $script:NightlyCooldownPath -PathType Leaf) { . $script:NightlyCooldownPath }


function Get-NightlyObjectValue {
    param($Object,[string]$Name,$Default=$null)
    if ($null -eq $Object) { return $Default }
    if ($null -ne $Object.PSObject.Properties[$Name]) { return $Object.PSObject.Properties[$Name].Value }
    return $Default
}
function Get-NightlyPreflightSmokeMaxTokens {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$ModelId)
    # DeepSeek's inherited thinking template consumed the prior 96-token smoke
    # allowance before reaching the required JSON. This override is diagnostic
    # preflight only; benchmark scene budgets and generation presets are untouched.
    if ([string]::Equals($ModelId,'DeepSeek-R1-Distill-Llama-8B-Uncensored',[System.StringComparison]::OrdinalIgnoreCase)) {
        return 512
    }
    return 96
}

function Get-NightlySmokeIdentityKey {
    param([string]$ModelId,[string]$LaunchProfileId,[string]$PresetId)
    return (('{0}|{1}|{2}' -f $ModelId,$LaunchProfileId,$PresetId).ToLowerInvariant())
}
function Get-NightlyBudgetIdentityKey {
    param([string]$ModelId,[string]$LaunchProfileId,[string]$BenchmarkId)
    return (('{0}|{1}|{2}' -f $ModelId,$LaunchProfileId,$BenchmarkId).ToLowerInvariant())
}
function Get-NightlyPreflightSmokeSelection {
    [CmdletBinding()]
    param([object[]]$UniqueGroups,[object[]]$PriorSmokeTests)
    $priorPasses=@{}
    foreach($record in @($PriorSmokeTests)){
        if($null -eq $record){continue}
        $isPass=([string]$record.Status -eq 'PASS') -or ([string]$record.Status -eq 'CARRIED_FORWARD' -and [string](Get-NightlyObjectValue -Object $record -Name 'OriginalStatus' -Default '') -eq 'PASS')
        if(-not $isPass){continue}
        $key=Get-NightlySmokeIdentityKey -ModelId ([string]$record.ModelId) -LaunchProfileId ([string]$record.LaunchProfileId) -PresetId ([string]$record.PresetId)
        if($priorPasses.ContainsKey($key)){throw ('Prior preflight contains duplicate passing smoke identity: '+$key)}
        $priorPasses[$key]=$record
    }
    $selected=New-Object System.Collections.Generic.List[object]
    $carried=New-Object System.Collections.Generic.List[object]
    foreach($group in @($UniqueGroups)){
        $groupJobs=@($group.Group)
        if($groupJobs.Count -eq 0){continue}
        $job=$groupJobs[0]
        $key=Get-NightlySmokeIdentityKey -ModelId ([string]$job.ModelId) -LaunchProfileId ([string]$job.LaunchProfileId) -PresetId ([string]$job.PresetId)
        if($priorPasses.ContainsKey($key)){$carried.Add($priorPasses[$key])}else{$selected.Add($group)}
    }
    return [pscustomobject]@{SelectedGroups=@($selected.ToArray());CarriedForward=@($carried.ToArray());PlannedCount=@($UniqueGroups).Count}
}
function Get-NightlyCompatiblePreflightReport {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$PlanHash,[Parameter(Mandatory=$true)][object[]]$QueueJobs,[Parameter(Mandatory=$true)][object[]]$UniqueGroups)
    if(-not(Test-Path -LiteralPath $script:NightlyPreflightRoot -PathType Container)){return $null}
    $expectedSmoke=@{}
    foreach($group in @($UniqueGroups)){
        $groupJobs=@($group.Group);if($groupJobs.Count -eq 0){continue};$job=$groupJobs[0]
        $expectedSmoke[(Get-NightlySmokeIdentityKey -ModelId ([string]$job.ModelId) -LaunchProfileId ([string]$job.LaunchProfileId) -PresetId ([string]$job.PresetId))]=$true
    }
    $expectedBudgets=@{}
    foreach($job in @($QueueJobs)){
        $key=Get-NightlyBudgetIdentityKey -ModelId ([string]$job.ModelId) -LaunchProfileId ([string]$job.LaunchProfileId) -BenchmarkId ([string]$job.BenchmarkId)
        $expectedBudgets[$key]=$true
    }
    $files=@(Get-ChildItem -LiteralPath $script:NightlyPreflightRoot -Filter 'Preflight_*.json' -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTimeUtc -Descending)
    foreach($file in $files){
        try{
            $candidate=Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
            if([string]$candidate.PlanHash -ne $PlanHash){continue}
            $smokeMap=@{};$invalid=$false
            $candidateCarriedSmoke=Get-NightlyObjectValue -Object $candidate -Name 'CarriedForwardSmokeTests' -Default @()
            $priorSmokeRecords=@(@($candidate.SmokeTests)+@($candidateCarriedSmoke))
            foreach($record in $priorSmokeRecords){
                if($null -eq $record){continue}
                $key=Get-NightlySmokeIdentityKey -ModelId ([string]$record.ModelId) -LaunchProfileId ([string]$record.LaunchProfileId) -PresetId ([string]$record.PresetId)
                if(-not $expectedSmoke.ContainsKey($key) -or $smokeMap.ContainsKey($key)){$invalid=$true;break}
                $status=[string]$record.Status
                if($status -notin @('PASS','FAIL') -and -not ($status -eq 'CARRIED_FORWARD' -and [string](Get-NightlyObjectValue -Object $record -Name 'OriginalStatus' -Default '') -eq 'PASS')){$invalid=$true;break}
                $smokeMap[$key]=$record
            }
            if($invalid -or $smokeMap.Count -ne $expectedSmoke.Count){continue}
            foreach($key in $expectedSmoke.Keys){if(-not $smokeMap.ContainsKey($key)){$invalid=$true;break}}
            if($invalid){continue}
            $budgetMap=@{}
            foreach($record in @($candidate.SceneOutputBudgetChecks)){
                if($null -eq $record){continue}
                $key=Get-NightlyBudgetIdentityKey -ModelId ([string]$record.ModelId) -LaunchProfileId ([string]$record.LaunchProfileId) -BenchmarkId ([string]$record.BenchmarkId)
                if(-not $expectedBudgets.ContainsKey($key) -or $budgetMap.ContainsKey($key)){$invalid=$true;break}
                $status=[string]$record.Status
                if($status -ne 'PASS' -and -not ($status -eq 'CARRIED_FORWARD' -and [string](Get-NightlyObjectValue -Object $record -Name 'OriginalStatus' -Default '') -eq 'PASS')){$invalid=$true;break}
                $budgetMap[$key]=$record
            }
            if($invalid -or $budgetMap.Count -ne $expectedBudgets.Count){continue}
            foreach($key in $expectedBudgets.Keys){if(-not $budgetMap.ContainsKey($key)){$invalid=$true;break}}
            if($invalid){continue}
            return $candidate
        }catch{continue}
    }
    return $null
}

function Get-NightlyTextHash {
    param([AllowEmptyString()][string]$Text='')
    $bytes=(New-Object System.Text.UTF8Encoding($false)).GetBytes($Text)
    $sha=[System.Security.Cryptography.SHA256]::Create()
    try{return ([System.BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-','').ToLowerInvariant()}finally{$sha.Dispose()}
}

function Get-NightlyJsonHash {
    param($Value)
    $json = ConvertTo-Json -InputObject $Value -Depth 60 -Compress
    $bytes = (New-Object System.Text.UTF8Encoding($false)).GetBytes($json)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try { return ([System.BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-','').ToLowerInvariant() }
    finally { $sha.Dispose() }
}
function Get-NightlyModelFingerprint {
    param([Parameter(Mandatory=$true)][string]$Path)
    $file = Get-Item -LiteralPath $Path -ErrorAction Stop
    $stream = [System.IO.File]::Open($Path,[System.IO.FileMode]::Open,[System.IO.FileAccess]::Read,[System.IO.FileShare]::Read)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $sampleBytes = [Math]::Min(1048576,[long]$stream.Length)
        $buffer = New-Object byte[] ([int]$sampleBytes)
        $read=0;while($read -lt $buffer.Length){$count=$stream.Read($buffer,$read,$buffer.Length-$read);if($count -le 0){throw 'Unable to read the complete first model fingerprint sample.'};$read+=$count}
        $first = $sha.ComputeHash($buffer)
        $last = @()
        if ($stream.Length -gt $sampleBytes) {
            $stream.Seek([long]($stream.Length - $sampleBytes),[System.IO.SeekOrigin]::Begin) | Out-Null
            $lastBuffer = New-Object byte[] ([int]$sampleBytes)
            $read=0;while($read -lt $lastBuffer.Length){$count=$stream.Read($lastBuffer,$read,$lastBuffer.Length-$read);if($count -le 0){throw 'Unable to read the complete last model fingerprint sample.'};$read+=$count}
            $last = $sha.ComputeHash($lastBuffer)
        } else { $last = $first }
        $combined = New-Object byte[] ($first.Length + $last.Length)
        [Array]::Copy($first,0,$combined,0,$first.Length)
        [Array]::Copy($last,0,$combined,$first.Length,$last.Length)
        $fingerprint = [System.BitConverter]::ToString($sha.ComputeHash($combined)).Replace('-','').ToLowerInvariant()
    } finally { $stream.Dispose(); $sha.Dispose() }
    return [pscustomobject]@{Path=$Path;LengthBytes=[long]$file.Length;LastWriteTimeUtc=$file.LastWriteTimeUtc.ToString('o');Fingerprint=$fingerprint;Strength='FirstAndLast1MiB_SHA256_plus_length_and_mtime';FullFileSHA256='NotComputed_ModelFileMayBeLarge'}
}
function Get-NightlyModelCondition {
    param([Parameter(Mandatory=$true)][string]$ModelId)
    $matrix = Get-Content -LiteralPath $script:NightlyPlanPath -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
    $matches = @($matrix.ModelConditions | Where-Object { [string]$_.ModelId -eq $ModelId })
    if ($matches.Count -ne 1) { throw ('Nightly condition mapping missing or ambiguous for model: ' + $ModelId) }
    return $matches[0]
}
function Get-NightlySafeId {
    param([string]$Value)
    $safe = $Value -replace '[^A-Za-z0-9_-]','_'
    if ([string]::IsNullOrWhiteSpace($safe)) { return 'Model' }
    return $safe
}
function Get-NightlyResourceSnapshot {
    [CmdletBinding()]
    param([string]$ModelId='',[string]$LaunchProfileId='',[string]$PresetId='',[string]$Phase='Unspecified')
    $freeBytes=$null;$totalBytes=$null;$memoryStatus='Unavailable';$memoryError=$null
    try {
        $os=Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
        if($null -eq $os.FreePhysicalMemory -or $null -eq $os.TotalVisibleMemorySize){throw 'Win32_OperatingSystem did not return physical-memory counters.'}
        $freeBytes=[long]$os.FreePhysicalMemory * 1KB
        $totalBytes=[long]$os.TotalVisibleMemorySize * 1KB
        $memoryStatus='Observed'
    } catch { $memoryError=$_.Exception.Message }
    $processId=$null;$workingSet=$null;$privateBytes=$null;$threadCount=$null;$processStatus='Unavailable'
    try {
        $statePath=Join-Path $WorkspaceRoot ('Launcher\State\koboldcpp-port-{0}.json' -f $apiPort)
        if(Test-Path -LiteralPath $statePath -PathType Leaf){
            $state=Get-Content -LiteralPath $statePath -Raw -Encoding UTF8|ConvertFrom-Json -ErrorAction Stop
            $processId=[int]$state.ProcessId
            $process=Get-Process -Id $processId -ErrorAction Stop
            $workingSet=[long]$process.WorkingSet64
            $privateBytes=[long]$process.PrivateMemorySize64
            $threadCount=[int]$process.Threads.Count
            $processStatus='Observed'
        } else { $processStatus='NoManagedRuntimeState' }
    } catch { $processStatus='Unavailable';if(-not $memoryError){$memoryError=$_.Exception.Message} }
    return [pscustomobject]@{
        Timestamp=(Get-Date).ToString('o');ModelId=$ModelId;LaunchProfileId=$LaunchProfileId;PresetId=$PresetId;Phase=$Phase
        SystemRamStatus=$memoryStatus;SystemRamAvailableBytes=$freeBytes;SystemRamTotalBytes=$totalBytes
        RuntimeProcessStatus=$processStatus;RuntimeProcessId=$processId;RuntimeWorkingSetBytes=$workingSet;RuntimePrivateMemoryBytes=$privateBytes;RuntimeThreadCount=$threadCount
        Error=$memoryError;ThresholdApplied=$false
    }
}
function Get-NightlyLaunchVariant {
    param([Parameter(Mandatory=$true)]$Binding,[Parameter(Mandatory=$true)][string]$VariantId,[Parameter(Mandatory=$true)][int]$ContextSize,[string]$Status='CONTROLLED',[switch]$CreateIfMissing)
    $baselinePath = Get-OrCreateKoboldLaunchProfile -ModelFile ([string]$Binding.ModelFile) -FullModelPath ([string]$Binding.FullPath)
    $baseline = Get-LocalAIJsonFile -Path $baselinePath
    if (-not [string]::Equals([string]$baseline.ModelFile,[string]$Binding.ModelFile,[System.StringComparison]::OrdinalIgnoreCase)) { throw 'Baseline runtime profile does not target the exact GGUF.' }
    if ($VariantId -eq 'NATIVE-BASELINE') {
        return [pscustomobject]@{Id='NATIVE-BASELINE';Name='Native baseline';Status='BASELINE';Path=$baselinePath;Profile=$baseline;Hash=(Get-FileHash -LiteralPath $baselinePath -Algorithm SHA256).Hash.ToLowerInvariant();Provenance='Existing LocalAI/KoboldCpp launch profile; stable control.'}
    }
    $variantRoot = Join-Path (Split-Path -Parent $baselinePath) ('Variants\' + (Get-NightlySafeId -Value ([System.IO.Path]::GetFileNameWithoutExtension([string]$Binding.FullPath))))
    $variantName = (Get-NightlySafeId -Value $VariantId) + '.json'
    $variantPath = Join-Path $variantRoot $variantName
    if (Test-Path -LiteralPath $variantPath -PathType Leaf) {
        $existing = Get-LocalAIJsonFile -Path $variantPath
        if (-not [string]::Equals([string]$existing.ModelFile,[string]$Binding.ModelFile,[System.StringComparison]::OrdinalIgnoreCase) -or [int]$existing.ContextSize -ne $ContextSize -or -not [string]::Equals([string]$existing.ProfileId,$VariantId,[System.StringComparison]::OrdinalIgnoreCase) -or -not [string]::Equals([string]$existing.Status,$Status,[System.StringComparison]::OrdinalIgnoreCase)) { throw ('Existing launch variant does not match the planned definition: ' + $variantPath) }
        foreach($field in @('Backend','GpuLayers','Threads','Host','Port','VisionProjectorFile')){
            $baselineValue=[string](Get-NightlyObjectValue -Object $baseline -Name $field -Default '')
            $existingValue=[string](Get-NightlyObjectValue -Object $existing -Name $field -Default '')
            if(-not [string]::Equals($baselineValue,$existingValue,[System.StringComparison]::OrdinalIgnoreCase)){throw ('Existing launch variant is not a one-factor context clone; field '+$field+' differs from baseline: '+$variantPath)}
        }
        return [pscustomobject]@{Id=[string]$existing.ProfileId;Name=[string]$existing.ProfileName;Status=[string]$existing.Status;Path=$variantPath;Profile=$existing;Hash=(Get-FileHash -LiteralPath $variantPath -Algorithm SHA256).Hash.ToLowerInvariant();Provenance=[string]$existing.Provenance}
    }
    if (-not $CreateIfMissing) { throw ('Required immutable launch variant is missing; rebuild the nightly queue to create it: ' + $variantPath) }
    $clone = $baseline | ConvertTo-Json -Depth 20 | ConvertFrom-Json
    $clone.ContextSize = $ContextSize
    $clone | Add-Member -Force -NotePropertyName ProfileId -NotePropertyValue $VariantId
    $clone | Add-Member -Force -NotePropertyName ProfileName -NotePropertyValue $VariantId
    $clone | Add-Member -Force -NotePropertyName Version -NotePropertyValue 1
    $clone | Add-Member -Force -NotePropertyName ParentProfileId -NotePropertyValue 'NATIVE-BASELINE'
    $clone | Add-Member -Force -NotePropertyName Status -NotePropertyValue $Status
    $clone | Add-Member -Force -NotePropertyName Provenance -NotePropertyValue ('Nightly experiment clone of native baseline. Only ContextSize changed to {0}; no other launch fields intentionally changed.' -f $ContextSize)
    $clone | Add-Member -Force -NotePropertyName CreatedAt -NotePropertyValue (Get-Date).ToString('o')
    $clone | Add-Member -Force -NotePropertyName ExperimentHypothesis -NotePropertyValue 'Measure context-window effect while holding runtime backend/offload/thread policy and baseline sampler constant.'
    if (Test-Path -LiteralPath $variantPath) { throw 'Refusing to overwrite existing launch variant.' }
    Write-LocalAIJsonAtomically -Path $variantPath -InputObject $clone -Depth 30
    return [pscustomobject]@{Id=$VariantId;Name=$VariantId;Status=$Status;Path=$variantPath;Profile=$clone;Hash=(Get-FileHash -LiteralPath $variantPath -Algorithm SHA256).Hash.ToLowerInvariant();Provenance=[string]$clone.Provenance}
}
function Add-NightlyPresetsToPack {
    param([Parameter(Mandatory=$true)]$Pack,[Parameter(Mandatory=$true)]$Condition)
    foreach ($spec in @($Condition.SpeculativeA,$Condition.SpeculativeB)) {
        if ($null -eq $spec -or [string]::IsNullOrWhiteSpace([string]$spec.PresetId)) {
            throw ('Nightly plan has a missing speculative preset definition for model: ' + [string]$Pack.ModelId)
        }
        if ([string]::IsNullOrWhiteSpace([string]$spec.Name)) {
            throw ('Nightly plan speculative preset has no Name: model {0}, preset {1}.' -f [string]$Pack.ModelId,[string]$spec.PresetId)
        }
        if ($null -eq $spec.Parameters -or @($spec.Parameters.PSObject.Properties).Count -eq 0) {
            throw ('Nightly plan speculative preset is missing its explicit Parameters object: model {0}, preset {1}.' -f [string]$Pack.ModelId,[string]$spec.PresetId)
        }
        $allowedParameters = @('temperature','top_p','top_k','min_p','rep_pen','rep_pen_range','presence_penalty','frequency_penalty')
        foreach ($parameter in @($spec.Parameters.PSObject.Properties)) {
            if ($allowedParameters -notcontains [string]$parameter.Name) {
                throw ('Unsupported speculative sampler field "{0}": model {1}, preset {2}.' -f [string]$parameter.Name,[string]$Pack.ModelId,[string]$spec.PresetId)
            }
            $numericValue = 0.0
            if ($null -eq $parameter.Value -or -not [double]::TryParse([string]$parameter.Value,[ref]$numericValue) -or [double]::IsNaN($numericValue) -or [double]::IsInfinity($numericValue)) {
                throw ('Non-numeric speculative sampler value "{0}": model {1}, preset {2}.' -f [string]$parameter.Name,[string]$Pack.ModelId,[string]$spec.PresetId)
            }
        }
        $existing = @($Pack.Presets | Where-Object { [string]$_.Id -eq [string]$spec.PresetId })
        if ($existing.Count -gt 1) { throw ('Duplicate speculative preset ID: ' + $spec.PresetId) }
        if ($existing.Count -eq 1) {
            $existingParameters = Get-NightlyObjectValue -Object $existing[0] -Name 'Parameters' -Default $null
            if ($null -eq $existingParameters -or (Get-NightlyJsonHash -Value $existingParameters) -ne (Get-NightlyJsonHash -Value $spec.Parameters)) {
                throw ('Existing model-pack preset parameters differ from the explicit nightly plan: model {0}, preset {1}.' -f [string]$Pack.ModelId,[string]$spec.PresetId)
            }
        } else {
            $preset = [pscustomobject]@{
                Id=[string]$spec.PresetId
                Name=[string]$spec.Name
                Parameters=$spec.Parameters
                Status='SPECULATIVE'
                Provenance=[string](Get-NightlyObjectValue -Object $spec -Name 'Provenance' -Default ('Nightly experiment hypothesis: '+[string]$spec.Hypothesis))
                Hypothesis=[string]$spec.Hypothesis
                ExpectedBenefit=[string]$spec.ExpectedBenefit
                AnticipatedFailureMode=[string]$spec.FailureMode
            }
            $Pack.Presets = @($Pack.Presets) + @($preset)
        }
    }
    return $Pack
}
function New-NightlyQueueCell {
    param($Pack,$Binding,$Launch,$PresetId,$BenchmarkId,$ConditionId,$ConditionStatus,$Hypothesis='',$ExpectedBenefit='',$FailureMode='',$RepeatIndex=1,$ExecutionOrder=0,$TaskRole='',$OutputTokenAllowance=0)
    $scene = Get-StandaloneBenchmark -BenchmarkId $BenchmarkId
    $preset = Get-StandalonePreset -Pack $Pack -PresetId $PresetId
    return [pscustomobject]@{
        JobId=[Guid]::NewGuid().ToString('N')
        RunId=(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
        ModelId=[string]$Pack.ModelId
        OutputTokenAllowance=[int]$OutputTokenAllowance
        BenchmarkId=[string]$BenchmarkId
        PresetId=[string]$PresetId
        TaskRole=[string]$TaskRole
        LaunchProfileId=[string]$Launch.Id
        LaunchProfilePath=[string]$Launch.Path
        LaunchProfileSHA256=[string]$Launch.Hash
        ExperimentConditionId=[string]$ConditionId
        ExperimentStatus=[string]$ConditionStatus
        ExperimentHypothesis=[string]$Hypothesis
        ExpectedBenefit=[string]$ExpectedBenefit
        AnticipatedFailureMode=[string]$FailureMode
        IsSpeculative=([string]$ConditionStatus -eq 'SPECULATIVE')
        RepeatIndex=[int]$RepeatIndex
        ExecutionOrder=[int]$ExecutionOrder
        SceneSHA256=(Get-FileHash -LiteralPath $scene.Path -Algorithm SHA256).Hash.ToLowerInvariant()
        ModelFile=[string]$Binding.ModelFile
        ModelFingerprint=Get-NightlyModelFingerprint -Path ([string]$Binding.FullPath)
        GenerationProfilePath=[string]$Binding.ProfilePath
        GenerationProfileSHA256=(Get-FileHash -LiteralPath $Binding.ProfilePath -Algorithm SHA256).Hash.ToLowerInvariant()
        AddedAt=(Get-Date).ToString('o')
        StartedAt=$null
        CompletedAt=$null
        Status='Pending'
        Attempts=0
        LastRunId=$null
        LastError=$null
        AttemptHistory=@()
        PostRunIdleSeconds=30
        PostRunIdleStatus='NotStarted'
        PostRunIdleStartedAt=$null
        PostRunIdleUntil=$null
        PostRunIdleCompletedAt=$null
    }
}
function New-LocalAINightlyQueuePlan {
    [CmdletBinding()]
    param([switch]$CreateLaunchProfiles)
    $matrix = Get-Content -LiteralPath $script:NightlyPlanPath -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
    $cells = New-Object System.Collections.ArrayList
    $included = New-Object System.Collections.ArrayList
    $excluded = New-Object System.Collections.ArrayList
    $order = 0
    foreach ($definition in @($matrix.ModelConditions)) {
        $modelCells = New-Object System.Collections.ArrayList
        $modelIncluded = $null
        $modelStartOrder = $order
        try {
            $pack = Get-StandalonePack -ModelId ([string]$definition.ModelId)
            $binding = Get-StandaloneModelBinding -Pack $pack
            Add-NightlyPresetsToPack -Pack $pack -Condition $definition | Out-Null
            $base = Get-NightlyLaunchVariant -Binding $binding -VariantId 'NATIVE-BASELINE' -ContextSize 4096
            # Preserve a model's actual native ContextSize. The 4096 value above
            # is only a fallback for the default starter profile; an existing
            # user-edited baseline remains authoritative.
            $baseContext = [int]$base.Profile.ContextSize
            $control = Get-NightlyLaunchVariant -Binding $binding -VariantId 'CONTROL-CTX3072' -ContextSize 3072 -Status 'CONTROLLED' -CreateIfMissing:$CreateLaunchProfiles
            $specA = Get-NightlyLaunchVariant -Binding $binding -VariantId 'SPEC-A-CTX6144' -ContextSize 6144 -Status 'SPECULATIVE' -CreateIfMissing:$CreateLaunchProfiles
            $scenes = @($pack.Assignments | ForEach-Object { [string]$_ })
            if ($scenes.Count -ne 4) { throw ('Expected exactly four assigned scenes; found {0}.' -f $scenes.Count) }
            $allowanceProperty=$pack.PSObject.Properties['OutputTokenAllowance']; $modelOutputTokenAllowance=0
            if ($null -eq $allowanceProperty -or -not [int]::TryParse([string]$allowanceProperty.Value,[ref]$modelOutputTokenAllowance) -or $modelOutputTokenAllowance -lt 128 -or $modelOutputTokenAllowance -gt 4096) { throw ('Model pack has an invalid OutputTokenAllowance: '+[string]$pack.ModelId) }
            $modelIncluded = [pscustomobject]@{ModelId=[string]$pack.ModelId;ModelFile=[string]$binding.ModelFile;GenerationProfile=[string]$binding.Profile.Id;LaunchProfiles=3;SceneIds=$scenes;OutputTokenAllowance=$modelOutputTokenAllowance}
            foreach ($sceneId in $scenes) {
                $order++
                [void]$modelCells.Add((New-NightlyQueueCell -Pack $pack -Binding $binding -Launch $base -PresetId ([string]$definition.BaselinePresetId) -BenchmarkId $sceneId -ConditionId 'BASELINE' -ConditionStatus 'BASELINE' -ExecutionOrder $order -TaskRole ([string]$definition.TaskRole) -OutputTokenAllowance $modelOutputTokenAllowance))
                $order++
                $candidateId=[string]$definition.CandidatePresetId
                $candidateStatus='PROVISIONAL';$candidateHypothesis='Replay the strongest currently supported task-role sampler candidate; it remains provisional pending repeats and human review.'
                                $candidateIsRepeatValue = Get-NightlyObjectValue -Object $definition -Name 'CandidateIsRepeat' -Default $false
                if ($candidateIsRepeatValue -isnot [bool]) { throw ('CandidateIsRepeat must be a JSON boolean when supplied for model: ' + [string]$definition.ModelId) }
                $candidateIsRepeat = [bool]$candidateIsRepeatValue
                if ($candidateIsRepeat -or $candidateId -eq [string]$definition.BaselinePresetId) { $candidateStatus='REPEAT';$candidateHypothesis='No distinct candidate is supported strongly enough to justify promotion; repeat the stable baseline.' }
                [void]$modelCells.Add((New-NightlyQueueCell -Pack $pack -Binding $binding -Launch $base -PresetId $candidateId -BenchmarkId $sceneId -ConditionId 'CANDIDATE' -ConditionStatus $candidateStatus -Hypothesis $candidateHypothesis -ExpectedBenefit 'Test reproducibility of the role-specific candidate or stable control.' -FailureMode 'A single repeated success is insufficient for qualification.' -RepeatIndex 2 -ExecutionOrder $order -TaskRole ([string]$definition.TaskRole) -OutputTokenAllowance $modelOutputTokenAllowance))
                $order++
                [void]$modelCells.Add((New-NightlyQueueCell -Pack $pack -Binding $binding -Launch $control -PresetId ([string]$definition.BaselinePresetId) -BenchmarkId $sceneId -ConditionId 'CONTROLLED-CTX3072' -ConditionStatus 'CONTROLLED' -Hypothesis 'Measure context-size effect only; preserve the baseline generation preset and all other launch values.' -ExpectedBenefit 'Reduce KV-cache/context resource demand with a measured effect on task quality.' -FailureMode 'Prompt/output budget may become constrained or long-context evidence may be lost.' -ExecutionOrder $order -TaskRole ([string]$definition.TaskRole) -OutputTokenAllowance $modelOutputTokenAllowance))
                $order++
                [void]$modelCells.Add((New-NightlyQueueCell -Pack $pack -Binding $binding -Launch $specA -PresetId ([string]$definition.SpeculativeA.PresetId) -BenchmarkId $sceneId -ConditionId 'SPECULATIVE-A' -ConditionStatus 'SPECULATIVE' -Hypothesis ([string]$definition.SpeculativeA.Hypothesis) -ExpectedBenefit ([string]$definition.SpeculativeA.ExpectedBenefit) -FailureMode ([string]$definition.SpeculativeA.FailureMode) -ExecutionOrder $order -TaskRole ([string]$definition.TaskRole) -OutputTokenAllowance $modelOutputTokenAllowance))
                $order++
                [void]$modelCells.Add((New-NightlyQueueCell -Pack $pack -Binding $binding -Launch $control -PresetId ([string]$definition.SpeculativeB.PresetId) -BenchmarkId $sceneId -ConditionId 'SPECULATIVE-B' -ConditionStatus 'SPECULATIVE' -Hypothesis ([string]$definition.SpeculativeB.Hypothesis) -ExpectedBenefit ([string]$definition.SpeculativeB.ExpectedBenefit) -FailureMode ([string]$definition.SpeculativeB.FailureMode) -ExecutionOrder $order -TaskRole ([string]$definition.TaskRole) -OutputTokenAllowance $modelOutputTokenAllowance))
            }
            foreach ($modelCell in $modelCells) { [void]$cells.Add($modelCell) }
            [void]$included.Add($modelIncluded)
        } catch {
            $order = $modelStartOrder
            [void]$excluded.Add([pscustomobject]@{ModelId=[string]$definition.ModelId;Reason=$_.Exception.Message})
        }
    }
    $expectedConditionIds = @($matrix.LaunchConditions | ForEach-Object { [string]$_.ConditionId })
    $conditionCount = $expectedConditionIds.Count
    if ($conditionCount -ne 5 -or (@($expectedConditionIds | Select-Object -Unique)).Count -ne $conditionCount) { throw ('Expected exactly five unique planned conditions per scene; found {0}.' -f $conditionCount) }
    $includedIds = @($included | ForEach-Object { [string]$_.ModelId })
    $excludedIds = @($excluded | ForEach-Object { [string]$_.ModelId })
    $overlap = @($includedIds | Where-Object { $excludedIds -contains $_ })
    if ($overlap.Count -gt 0) { throw ('Model packs cannot be both included and excluded: ' + ($overlap -join ', ')) }
    foreach ($excludedId in $excludedIds) {
        if (@($cells | Where-Object { [string]$_.ModelId -eq $excludedId }).Count -gt 0) { throw ('Excluded model contributed partial queue cells: ' + $excludedId) }
    }
    foreach ($entry in @($included)) {
        foreach ($sceneId in @($entry.SceneIds)) {
            $sceneCells = @($cells | Where-Object { [string]$_.ModelId -eq [string]$entry.ModelId -and [string]$_.BenchmarkId -eq [string]$sceneId })
            if ($sceneCells.Count -ne $conditionCount) { throw ('Model pack {0}, scene {1}: expected {2} cells, found {3}.' -f $entry.ModelId,$sceneId,$conditionCount,$sceneCells.Count) }
            foreach ($conditionId in $expectedConditionIds) {
                if (@($sceneCells | Where-Object { [string]$_.ExperimentConditionId -eq $conditionId }).Count -ne 1) { throw ('Model pack {0}, scene {1}: condition {2} is missing or duplicated.' -f $entry.ModelId,$sceneId,$conditionId) }
            }
        }
    }
    $requiredModelIds=@($matrix.RequiredModelIds | ForEach-Object { [string]$_ })
    if ($requiredModelIds.Count -ne 4 -or (@($requiredModelIds | Select-Object -Unique)).Count -ne 4) { throw 'The revised nightly plan must declare exactly four unique RequiredModelIds.' }
    $missingRequired = @($requiredModelIds | Where-Object { $includedIds -notcontains $_ })
    if ($included.Count -eq 0 -or $missingRequired.Count -gt 0) {
        $exclusionDetails = @($excluded | ForEach-Object { '{0}: {1}' -f [string]$_.ModelId,[string]$_.Reason })
        $detailText = if ($exclusionDetails.Count -gt 0) { $exclusionDetails -join ' | ' } else { 'No per-model exclusion reason was recorded.' }
        throw ("Nightly queue build blocked. No partial queue was saved. Required model(s) not eligible: {0}. Per-model diagnostics: {1}" -f ($missingRequired -join ', '),$detailText)
    }
    foreach ($includedId in $includedIds) { if ($requiredModelIds -notcontains $includedId) { throw ('Unexpected model included in ordinary nightly matrix: '+$includedId) } }
    $target=[int]$matrix.TargetRunCount
    if ($target -ne 80) { throw ('Ordinary four-model nightly target must be exactly 80; found '+$target) }
    $allowFallbackPadding=[bool](Get-NightlyObjectValue -Object $matrix -Name 'AllowFallbackPadding' -Default $false)
    if (-not $allowFallbackPadding -and $cells.Count -ne $target) { throw ('Exact nightly matrix mismatch: expected '+$target+' cells, found '+$cells.Count) }
    # If some registered packs are absent, fill the target with additional
    # control/candidate repeats across the remaining eligible models. Repeats
    # are explicit, separately identified attempts and never masquerade as new
    # configurations. With all five eligible packs the target is exactly 100.
    $extra = 0
    if ($allowFallbackPadding -and $cells.Count -lt [Math]::Max(90,$target)) {
        # Spread fallback controls round-robin across all eligible models before
        # moving to the next assigned scene. This avoids giving the first model
        # every extra repeat merely because it appears first in registry order.
        $eligiblePacks = @($included)
        $round = 3
        while ($cells.Count -lt [Math]::Max(90,$target)) {
            for ($sceneIndex = 0; $sceneIndex -lt 4; $sceneIndex++) {
                foreach ($entry in $eligiblePacks) {
                    if ($cells.Count -ge [Math]::Max(90,$target)) { break }
                    $sceneIds = @($entry.SceneIds)
                    if ($sceneIndex -ge $sceneIds.Count) { continue }
                    $definition = @($matrix.ModelConditions | Where-Object { [string]$_.ModelId -eq [string]$entry.ModelId })[0]
                    $pack = Get-StandalonePack -ModelId ([string]$entry.ModelId)
                    $binding = Get-StandaloneModelBinding -Pack $pack
                    Add-NightlyPresetsToPack -Pack $pack -Condition $definition | Out-Null
                    $base = Get-NightlyLaunchVariant -Binding $binding -VariantId 'NATIVE-BASELINE' -ContextSize 4096
                    $extra++;$order++
                    [void]$cells.Add((New-NightlyQueueCell -Pack $pack -Binding $binding -Launch $base -PresetId ([string]$definition.BaselinePresetId) -BenchmarkId ([string]$sceneIds[$sceneIndex]) -ConditionId ('REPEAT-CONTROL-R{0}' -f $round) -ConditionStatus 'REPEAT' -Hypothesis 'Additional control repeat added transparently because fewer than five active model packs passed exact-file discovery.' -ExpectedBenefit 'Increase evidence count for consistency without inventing model eligibility.' -FailureMode 'Repeat variability may remain high; no qualification from one added repeat.' -RepeatIndex $round -ExecutionOrder $order -TaskRole ([string]$definition.TaskRole) -OutputTokenAllowance ([int]$entry.OutputTokenAllowance)))
                }
                if ($cells.Count -ge [Math]::Max(90,$target)) { break }
            }
            $round++
            if ($round -gt 40) { break }
        }
    }
    # Group execution by model and launch-profile path to avoid unnecessary
    # reloads. Each cell retains a unique, preallocated RunId and its original
    # condition/repeat identity; no generation is concurrent.
    $cellArray = @($cells.ToArray() | Sort-Object ModelId,LaunchProfilePath,BenchmarkId,ExecutionOrder)
    for($orderedIndex=0;$orderedIndex -lt $cellArray.Count;$orderedIndex++){$cellArray[$orderedIndex].ExecutionOrder=$orderedIndex+1}
    $modelInventory = @($included.ToArray())
    $excludedInventory = @($excluded.ToArray())
    $descriptor = [ordered]@{
        SchemaVersion=1;PlanId=[string]$matrix.PlanId;TargetRunCount=$target;RequiredModelIds=$requiredModelIds;AllowFallbackPadding=$allowFallbackPadding;ContinueAfterNotReachedClassification=[bool](Get-NightlyObjectValue -Object $matrix -Name 'ContinueAfterNotReachedClassification' -Default $true);SupersedesPlanHash=[string](Get-NightlyObjectValue -Object $matrix -Name 'SupersedesPlanHash' -Default '');ArchiveSupersededPlanAfterVerification=[bool](Get-NightlyObjectValue -Object $matrix -Name 'ArchiveSupersededPlanAfterVerification' -Default $false);DeepSeekPolicy=$matrix.DeepSeekPolicy;MatrixSHA256=(Get-FileHash -LiteralPath $script:NightlyPlanPath -Algorithm SHA256).Hash.ToLowerInvariant()
        RegistrySHA256=(Get-FileHash -LiteralPath $registryPath -Algorithm SHA256).Hash.ToLowerInvariant()
        RuntimeExecutable=$exePath;RuntimeExecutableVersion=$null;RuntimeExecutableSHA256=$null;ApiEndpoint=$baseUrl
        ModelInventory=$modelInventory;Exclusions=$excludedInventory
        Cells=@($cellArray | ForEach-Object { [ordered]@{ModelId=$_.ModelId;OutputTokenAllowance=$_.OutputTokenAllowance;ModelFile=$_.ModelFile;ModelFingerprint=$_.ModelFingerprint;LaunchProfileId=$_.LaunchProfileId;LaunchProfilePath=$_.LaunchProfilePath;LaunchProfileSHA256=$_.LaunchProfileSHA256;GenerationPresetId=$_.PresetId;GenerationProfilePath=$_.GenerationProfilePath;GenerationProfileSHA256=$_.GenerationProfileSHA256;BenchmarkId=$_.BenchmarkId;SceneSHA256=$_.SceneSHA256;ConditionId=$_.ExperimentConditionId;ConditionStatus=$_.ExperimentStatus;Hypothesis=$_.ExperimentHypothesis;ExpectedBenefit=$_.ExpectedBenefit;AnticipatedFailureMode=$_.AnticipatedFailureMode;IsSpeculative=$_.IsSpeculative;TaskRole=$_.TaskRole;RepeatIndex=$_.RepeatIndex;ExecutionOrder=$_.ExecutionOrder} })
    }
    if (Test-Path -LiteralPath $exePath -PathType Leaf) { $descriptor.RuntimeExecutableSHA256=(Get-FileHash -LiteralPath $exePath -Algorithm SHA256).Hash.ToLowerInvariant(); try{$descriptor.RuntimeExecutableVersion=[System.Diagnostics.FileVersionInfo]::GetVersionInfo($exePath).FileVersion}catch{} }
    $hash = Get-NightlyJsonHash -Value $descriptor
    foreach($cell in $cellArray){$cell | Add-Member -Force -NotePropertyName PlanHash -NotePropertyValue $hash}
    return [pscustomobject]@{Matrix=$matrix;Descriptor=$descriptor;PlanHash=$hash;Cells=$cellArray;Included=$modelInventory;Excluded=$excludedInventory;RunCount=$cellArray.Count;SpeculativeCount=@($cellArray | Where-Object { $_.IsSpeculative }).Count;UniqueLaunchProfiles=@($cellArray | ForEach-Object { $_.ModelId+'|'+$_.LaunchProfileId } | Select-Object -Unique).Count;UniqueGenerationPresets=@($cellArray | ForEach-Object { $_.ModelId+'|'+$_.PresetId } | Select-Object -Unique).Count}
}
function Build-NightlyQualificationQueue {
    $plan = New-LocalAINightlyQueuePlan -CreateLaunchProfiles
    if ($plan.RunCount -ne 80) { throw ('Revised ordinary nightly target must be exactly 80 jobs: '+$plan.RunCount) }
    $queue = Get-StandaloneQueue
    $activeExecutions = @($queue.Jobs | Where-Object { [string]$_.Status -in @('Running','Interrupted') })
    if ($activeExecutions.Count -gt 0) { throw ('The active queue contains {0} Running/Interrupted jobs. Resolve these explicitly before building a replacement plan.' -f $activeExecutions.Count) }
    $unfinished = @($queue.Jobs | Where-Object { [string]$_.Status -eq 'Pending' })
    if ($unfinished.Count -gt 0) {
        $supersedesHash = [string](Get-NightlyObjectValue -Object $plan.Matrix -Name 'SupersedesPlanHash' -Default '')
        $archiveApproved = [bool](Get-NightlyObjectValue -Object $plan.Matrix -Name 'ArchiveSupersededPlanAfterVerification' -Default $false)
        $activePlanHash = [string](Get-NightlyObjectValue -Object $queue.NightlyPlan -Name 'PlanHash' -Default '')
        if (-not $archiveApproved -or [string]::IsNullOrWhiteSpace($supersedesHash) -or $activePlanHash -ne $supersedesHash) {
            throw ('The active queue still has {0} Pending jobs and is not the explicitly superseded plan. No queue was replaced.' -f $unfinished.Count)
        }
    }
    if (@($queue.Jobs).Count -gt 0 -and (Test-Path -LiteralPath $queuePath -PathType Leaf)) {
        $archiveRoot = Join-Path $WorkspaceRoot 'Logs\Benchmarks\StandaloneModel\QueueArchive'
        if (-not (Test-Path -LiteralPath $archiveRoot -PathType Container)) { New-Item -ItemType Directory -Path $archiveRoot -Force | Out-Null }
        $archive = Join-Path $archiveRoot ('Queue_' + (Get-Date -Format 'yyyyMMdd_HHmmss_fff') + '.json')
        $sourceHash = (Get-FileHash -LiteralPath $queuePath -Algorithm SHA256).Hash.ToLowerInvariant()
        Copy-Item -LiteralPath $queuePath -Destination $archive
        $archiveHash = (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($sourceHash -ne $archiveHash) { throw 'Superseded queue archive SHA-256 does not match the active queue. The active queue was not replaced.' }
        $archiveQueue = Get-Content -LiteralPath $archive -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
        if (@($archiveQueue.Jobs).Count -ne @($queue.Jobs).Count) { throw 'Superseded queue archive job count differs from the active queue. The active queue was not replaced.' }
        if ($unfinished.Count -gt 0 -and [string]$archiveQueue.NightlyPlan.PlanHash -ne [string]$plan.Matrix.SupersedesPlanHash) {
            throw 'Verified archive contains a different plan identity than the declared superseded plan. The active queue was not replaced.'
        }
        Write-Host ('Superseded queue archived and verified: {0} | SHA256={1}' -f $archive,$archiveHash) -ForegroundColor Yellow
    }
    $queue.Jobs = @($plan.Cells)
    $queue.NightlyPlan = [pscustomobject]@{PlanId=[string]$plan.Matrix.PlanId;DisplayName=[string]$plan.Matrix.DisplayName;PlanHash=[string]$plan.PlanHash;QueueIdsHash=(Get-NightlyJsonHash -Value @($plan.Cells | Sort-Object ExecutionOrder | ForEach-Object {[ordered]@{JobId=$_.JobId;RunId=$_.RunId}}));BuiltAt=(Get-Date).ToString('o');RunCount=[int]$plan.RunCount;ModelCount=@($plan.Included).Count;SceneCount=@($plan.Cells | ForEach-Object { $_.BenchmarkId } | Select-Object -Unique).Count;UniqueLaunchConfigurations=[int]$plan.UniqueLaunchProfiles;UniqueGenerationPresets=[int]$plan.UniqueGenerationPresets;SpeculativeCells=[int]$plan.SpeculativeCount;Exclusions=@($plan.Excluded);Descriptor=$plan.Descriptor;PreflightStatus='NotRun';PreflightPlanHash='';PreflightReportPath='';PreflightAt=''}
    Save-StandaloneQueue -Queue $queue
    Write-Host '';Write-Host ('Nightly queue built: {0} inference runs' -f $plan.RunCount) -ForegroundColor Green
    Write-Host ('Models: {0}; scenes: {1}; unique model/launch profiles: {2}; unique model/presets: {3}; speculative cells: {4}' -f $queue.NightlyPlan.ModelCount,$queue.NightlyPlan.SceneCount,$plan.UniqueLaunchProfiles,$plan.UniqueGenerationPresets,$plan.SpeculativeCount)
    if (@($plan.Excluded).Count -gt 0) { Write-Host 'Excluded model packs:' -ForegroundColor Yellow; foreach($e in $plan.Excluded){Write-Host ('  {0}: {1}' -f $e.ModelId,$e.Reason) -ForegroundColor DarkYellow} }
    Write-Host ('Plan hash: {0}' -f $plan.PlanHash) -ForegroundColor DarkGray
    return $queue.NightlyPlan
}
function Add-StandaloneQualificationIndexRecord {
    param([Parameter(Mandatory=$true)]$RunRecord)
    $path=$script:NightlyEvidenceIndexPath
    $directory=Split-Path -Parent $path;if(-not(Test-Path -LiteralPath $directory -PathType Container)){New-Item -ItemType Directory -Path $directory -Force|Out-Null}
    $index=[pscustomobject]@{SchemaVersion=1;IndexId='LocalAI_Standalone_Qualification_Evidence';Records=@()}
    if(Test-Path -LiteralPath $path -PathType Leaf){$index=Get-Content -LiteralPath $path -Raw -Encoding UTF8|ConvertFrom-Json -ErrorAction Stop;if([int]$index.SchemaVersion -ne 1 -or [string]$index.IndexId -ne 'LocalAI_Standalone_Qualification_Evidence'){throw 'Standalone qualification evidence index schema/identity mismatch.'}}
    if(@($index.Records | Where-Object { [string]$_.RunId -eq [string]$RunRecord.RunId }).Count -gt 0){throw ('Evidence index already contains RunId; refusing to rewrite: '+$RunRecord.RunId)}
    $record=[pscustomobject]@{
      RunId=[string]$RunRecord.RunId;QueueJobId=[string]$RunRecord.QueueJobId;PlanHash=[string]$RunRecord.PlanHash;ExecutionOrder=$RunRecord.ExecutionOrder;RepeatIndex=$RunRecord.RepeatIndex
      Model=[string]$RunRecord.Model;ModelFile=[string]$RunRecord.ModelFile;ModelFingerprint=$RunRecord.ModelFingerprint
      LaunchProfileId=[string]$RunRecord.LaunchProfileId;LaunchProfileSHA256=[string]$RunRecord.LaunchProfileSHA256;LaunchSettings=$RunRecord.RuntimeSettings
      GenerationPresetId=[string]$RunRecord.PresetId;GenerationPresetParameters=$RunRecord.PlannedSamplerParameters;GenerationProfileSHA256=[string]$RunRecord.GenerationProfileSHA256
      BenchmarkId=[string]$RunRecord.BenchmarkId;BenchmarkSceneSHA256=[string]$RunRecord.BenchmarkSceneSHA256;TaskRole=[string]$RunRecord.TaskRole;ExperimentConditionId=[string]$RunRecord.ExperimentConditionId;ExperimentStatus=[string]$RunRecord.ExperimentStatus;Speculative=[bool]$RunRecord.IsSpeculative;WasTruncated=[bool]$RunRecord.WasTruncated;FinishReason=[string]$RunRecord.FinishReason;Hypothesis=[string]$RunRecord.ExperimentHypothesis;ExpectedBenefit=[string]$RunRecord.ExpectedBenefit;AnticipatedFailureMode=[string]$RunRecord.AnticipatedFailureMode
      RuntimeVersion=[string]$RunRecord.RuntimeVersion;RuntimeBackend=[string]$RunRecord.RuntimeBackend;RuntimePort=$RunRecord.RuntimePort;RuntimeProcessId=$RunRecord.RuntimeProcessId
      StartedAt=[string]$RunRecord.StartedAt;CompletedAt=[string]$RunRecord.CompletedAt;GenerationDurationSeconds=$RunRecord.GenerationDurationSeconds;CooldownReason=[string]$RunRecord.CooldownReason;CooldownDurationSeconds=$RunRecord.CooldownDurationSeconds;QueueWaitSeconds=(Get-NightlyObjectValue -Object $RunRecord -Name 'QueueWaitSeconds' -Default $null);WallDurationSeconds=$RunRecord.DurationSeconds
      GenerationStatus=[string]$RunRecord.StageSuccess;RawFormatStatus=[string]$RunRecord.RawFormatStatus;SchemaStatus=[string]$RunRecord.SchemaSuccess;DeterministicSemanticStatus=[string]$RunRecord.DeterministicSemanticStatus;HumanSemanticReview='Pending';RoleQuality='PendingHumanReview';RuntimeStability=[string]$RunRecord.RuntimeStability;TaskSuccess=[string]$RunRecord.TaskSuccess;QualificationStatus='UNQUALIFIED';EvidenceCount=1;Confidence='INSUFFICIENT_SINGLE_RUN'
      OutputPath=[string]$RunRecord.RunTextPath;RunJsonPath=[string]$RunRecord.RunJsonPath;RawOutputSHA256=$RunRecord.RawOutputSHA256
      TelemetryStatus='Unavailable_TimerFallback';TemperatureC=$null;CpuUtilizationPercent=$null;GpuUtilizationPercent=$null;VramBytes=$null;SystemRamBytes=$null
      IndexedAt=(Get-Date).ToString('o')
    }
    $index.Records=@($index.Records)+@($record)
    Write-LocalAIJsonAtomically -Path $path -InputObject $index -Depth 50
    $readback=Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
    if(@($readback.Records | Where-Object { [string]$_.RunId -eq [string]$RunRecord.RunId }).Count -ne 1){throw 'Qualification evidence index readback failed.'}
    return $path
}
function Get-LocalAINormalizedJsonOutput {
    param([AllowEmptyString()][string]$RawText='')
    $trim=$RawText.Trim();$candidate=$trim;$format='RawJson'
    if($trim -match '(?is)^```(?:json)?\s*(.*?)\s*```$'){$candidate=$Matches[1].Trim();$format='MarkdownFencedJson'}
    elseif($trim -match '(?m)^\s*```'){$format='MalformedOrMixedMarkdownFence';return [pscustomobject]@{RawFormatStatus=$format;ParseStatus='Failed';NormalizedText=$null;Parsed=$null;Error='Output contains Markdown fences plus non-wrapper content; no substring extraction was attempted.'}}
    try{$parsed=ConvertFrom-Json -InputObject $candidate -ErrorAction Stop;return [pscustomobject]@{RawFormatStatus=$format;ParseStatus='Passed';NormalizedText=$candidate;Parsed=$parsed;Error=$null}}
    catch{return [pscustomobject]@{RawFormatStatus=$format;ParseStatus='Failed';NormalizedText=$null;Parsed=$null;Error=$_.Exception.Message}}
}
function Get-NightlyQueueCellDescriptor {
    param([Parameter(Mandatory=$true)][object[]]$Jobs)
    return @($Jobs | Sort-Object ModelId,LaunchProfilePath,BenchmarkId,ExecutionOrder | ForEach-Object {
        [ordered]@{ModelId=$_.ModelId;OutputTokenAllowance=$_.OutputTokenAllowance;ModelFile=$_.ModelFile;ModelFingerprint=$_.ModelFingerprint;LaunchProfileId=$_.LaunchProfileId;LaunchProfilePath=$_.LaunchProfilePath;LaunchProfileSHA256=$_.LaunchProfileSHA256;GenerationPresetId=$_.PresetId;GenerationProfilePath=$_.GenerationProfilePath;GenerationProfileSHA256=$_.GenerationProfileSHA256;BenchmarkId=$_.BenchmarkId;SceneSHA256=$_.SceneSHA256;ConditionId=$_.ExperimentConditionId;ConditionStatus=$_.ExperimentStatus;Hypothesis=$_.ExperimentHypothesis;ExpectedBenefit=$_.ExpectedBenefit;AnticipatedFailureMode=$_.AnticipatedFailureMode;IsSpeculative=$_.IsSpeculative;TaskRole=$_.TaskRole;RepeatIndex=$_.RepeatIndex;ExecutionOrder=$_.ExecutionOrder}
    })
}
function Test-NightlySceneOutputBudget {
    param([Parameter(Mandatory=$true)]$Scene,[Parameter(Mandatory=$true)]$ModelProfile,[Parameter(Mandatory=$true)][int]$RequestedMaxTokens)
    $messages=@()
    if([string]$ModelProfile.SystemPromptPolicy -eq 'UserMessageOnly'){
        $combined=([string]$Scene.Scene.SystemPrompt+"`n`n"+[string]$Scene.Scene.UserPrompt).Trim()
        $messages=@(@{role='user';content=$combined})
    } else {
        $messages=@(@{role='system';content=[string]$Scene.Scene.SystemPrompt},@{role='user';content=[string]$Scene.Scene.UserPrompt})
    }
    $contextLimit=Get-LocalAIKoboldContextLimit -BaseUrl $baseUrl
    $promptTokens=Get-LocalAIKoboldMessageTokenCount -BaseUrl $baseUrl -Messages $messages
    $budget=Get-LocalAIOutputBudgetPlan -ContextLimitTokens $contextLimit -PromptTokens $promptTokens -SafetyMarginTokens 192 -RequestedMaxTokens $RequestedMaxTokens -MinimumOutputTokens 192
    return [pscustomobject]@{BenchmarkId=[string]$Scene.Scene.BenchmarkId;PromptTokens=[int]$promptTokens;ContextLimitTokens=[int]$contextLimit;RequestedMaxTokens=$RequestedMaxTokens;AppliedMaxTokens=[int]$budget.AppliedMaxTokens;SafetyMarginTokens=192;MinimumOutputTokens=192;Reduced=([int]$budget.AppliedMaxTokens -lt $RequestedMaxTokens)}
}
function Invoke-NightlyPreflight {
    param([switch]$Force)
    $queue=Get-StandaloneQueue
    if($null -eq $queue.NightlyPlan){throw 'Build the nightly qualification queue before running preflight.'}
    $plan=New-LocalAINightlyQueuePlan
    $storedHash=[string]$queue.NightlyPlan.PlanHash
    $reportId=(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
    $checks=New-Object System.Collections.ArrayList;$warnings=New-Object System.Collections.ArrayList;$smokes=New-Object System.Collections.ArrayList
    $blockers=New-Object System.Collections.ArrayList
    $budgetChecks=New-Object System.Collections.ArrayList
    $resourceSnapshots=New-Object System.Collections.ArrayList
    $budgetChecked=@{}
    # Preflight must verify the same runner/index source contract used after each real benchmark.
    try {
        $runnerSourcePath = Join-Path $WorkspaceRoot 'Launcher\Modules\StandaloneBenchmarks\run.ps1'
        $qualificationSourcePath = Join-Path $WorkspaceRoot 'Launcher\Engine\Benchmarks\NightlyQualification.ps1'
        if (-not (Test-Path -LiteralPath $runnerSourcePath -PathType Leaf)) { throw 'Standalone benchmark runner source is missing.' }
        if (-not (Test-Path -LiteralPath $qualificationSourcePath -PathType Leaf)) { throw 'Nightly qualification source is missing.' }
        $runnerSourceText = [System.IO.File]::ReadAllText($runnerSourcePath)
        $qualificationSourceText = [System.IO.File]::ReadAllText($qualificationSourcePath)
        if (-not $runnerSourceText.Contains('QueueWaitSeconds=$queueWaitSeconds')) { throw 'Run-record schema does not declare QueueWaitSeconds.' }
        if (-not $qualificationSourceText.Contains('QueueWaitSeconds=(Get-NightlyObjectValue -Object `$RunRecord -Name ''QueueWaitSeconds'' -Default `$null)')) { throw 'Qualification index does not use a safe optional QueueWaitSeconds read.' }
        [void]$checks.Add([pscustomobject]@{Id='qualification_index_contract';Status='PASS';Detail='Run-record queue-wait field and optional-safe qualification-index read are present.'})
    } catch {
        [void]$blockers.Add(('Qualification evidence-index source contract: '+$_.Exception.Message))
        [void]$checks.Add([pscustomobject]@{Id='qualification_index_contract';Status='FAIL';Detail=$_.Exception.Message})
    }
    if($plan.PlanHash -ne $storedHash){[void]$blockers.Add('Plan/configuration hash changed since queue build. Rebuild the queue before preflight.')}
    if($plan.RunCount -ne [int]$queue.NightlyPlan.RunCount){[void]$blockers.Add('Queue run count differs from the recomputed plan.')}
    foreach($job in @($queue.Jobs)){
      try{
        $pack=Get-StandalonePack -ModelId ([string]$job.ModelId);$binding=Get-StandaloneModelBinding -Pack $pack
        $condition=Get-NightlyModelCondition -ModelId ([string]$job.ModelId);Add-NightlyPresetsToPack -Pack $pack -Condition $condition | Out-Null
        $scene=Get-StandaloneBenchmark -BenchmarkId ([string]$job.BenchmarkId)
        $preset=Get-StandalonePreset -Pack $pack -PresetId ([string]$job.PresetId)
        if(-not(Test-Path -LiteralPath ([string]$job.LaunchProfilePath) -PathType Leaf)){throw 'Queue launch profile missing.'}
        $lp=Get-Content -LiteralPath ([string]$job.LaunchProfilePath) -Raw -Encoding UTF8|ConvertFrom-Json
        if(-not [string]::Equals([string]$lp.ModelFile,[string]$binding.ModelFile,[System.StringComparison]::OrdinalIgnoreCase)){throw 'Queue launch profile targets a different GGUF.'}
        if((Get-FileHash -LiteralPath ([string]$job.LaunchProfilePath) -Algorithm SHA256).Hash.ToLowerInvariant() -ne [string]$job.LaunchProfileSHA256){throw 'Queue launch profile hash changed after queue construction.'}
        if((Get-FileHash -LiteralPath $scene.Path -Algorithm SHA256).Hash.ToLowerInvariant() -ne [string]$job.SceneSHA256){throw 'Benchmark scene hash changed after queue construction.'}
        if(-not [string]::Equals([string]$binding.ModelFile,[string]$job.ModelFile,[System.StringComparison]::OrdinalIgnoreCase)){throw 'Queue model identity differs from the current exact GGUF binding.'}
        $freshFingerprint=Get-NightlyModelFingerprint -Path ([string]$binding.FullPath)
        if([string]$freshFingerprint.Fingerprint -ne [string]$job.ModelFingerprint.Fingerprint -or [long]$freshFingerprint.LengthBytes -ne [long]$job.ModelFingerprint.LengthBytes){throw 'GGUF fingerprint or file length changed after queue construction.'}
        if((Get-FileHash -LiteralPath ([string]$binding.ProfilePath) -Algorithm SHA256).Hash.ToLowerInvariant() -ne [string]$job.GenerationProfileSHA256){throw 'Generation profile hash changed after queue construction.'}
        if($lp.PSObject.Properties.Name -contains 'GpuLayers' -and [int]$lp.GpuLayers -lt -1){throw 'Invalid GPU layer value.'}
        [void]$checks.Add([pscustomobject]@{Id='static_cell';ModelId=$job.ModelId;BenchmarkId=$job.BenchmarkId;LaunchProfileId=$job.LaunchProfileId;PresetId=$job.PresetId;Status='PASS';Detail='Exact model/fingerprint, scene/hash, launch-profile/hash and generation preset/hash resolved.'})
      }catch{[void]$blockers.Add(('Static cell {0}/{1}/{2}: {3}' -f $job.ModelId,$job.LaunchProfileId,$job.PresetId,$_.Exception.Message));[void]$checks.Add([pscustomobject]@{Id='static_cell';ModelId=$job.ModelId;BenchmarkId=$job.BenchmarkId;LaunchProfileId=$job.LaunchProfileId;PresetId=$job.PresetId;Status='FAIL';Detail=$_.Exception.Message})}
    }
    $jobIds=@($queue.Jobs | ForEach-Object {[string]$_.JobId});$runIds=@($queue.Jobs | ForEach-Object {[string]$_.RunId})
    if((@($jobIds|Select-Object -Unique)).Count -ne $jobIds.Count){[void]$blockers.Add('Queue contains duplicate JobIds.')}
    if((@($runIds|Select-Object -Unique)).Count -ne $runIds.Count -or @($runIds|Where-Object{[string]::IsNullOrWhiteSpace($_)}).Count -gt 0){[void]$blockers.Add('Queue contains duplicate or missing preallocated RunIds.')}
    $queueIdsHash=Get-NightlyJsonHash -Value @($queue.Jobs | Sort-Object ExecutionOrder | ForEach-Object {[ordered]@{JobId=$_.JobId;RunId=$_.RunId}})
    if($queueIdsHash -ne [string]$queue.NightlyPlan.QueueIdsHash){[void]$blockers.Add('Preallocated queue JobId/RunId identity changed after build.')}
    $actualCellDescriptor=Get-NightlyQueueCellDescriptor -Jobs @($queue.Jobs)
    if((Get-NightlyJsonHash -Value $actualCellDescriptor) -ne (Get-NightlyJsonHash -Value $plan.Descriptor.Cells)){[void]$blockers.Add('Queued experiment cells differ from the recomputed immutable plan descriptor.')}
    $disk=Get-PSDrive -Name ([System.IO.Path]::GetPathRoot($WorkspaceRoot).TrimEnd(':/\')) -ErrorAction SilentlyContinue
    if($null -eq $disk){[void]$warnings.Add('Could not read free disk space for the workspace volume.')}elseif([long]$disk.Free -lt 2GB){[void]$blockers.Add('Less than 2 GiB free on the workspace volume; evidence/log write space is insufficient.')}
    [void]$warnings.Add('Thermal/CPU/GPU telemetry is unavailable to this preflight. The shared timer policy is 30 seconds after ordinary completed inference and 60 seconds total for generations >=45 seconds; no fan, BIOS, GPU-power or Windows power-plan controls are touched.')
    if(@($resourceSnapshots|Where-Object{$_.SystemRamStatus -eq 'Unavailable'}).Count -gt 0){[void]$warnings.Add('One or more Windows physical-RAM snapshots were unavailable; RAM values remain null. No estimated or zero-filled values are substituted.')}
    if(@($resourceSnapshots|Where-Object{$_.RuntimeProcessStatus -eq 'Unavailable'}).Count -gt 0){[void]$warnings.Add('One or more KoboldCpp process-memory snapshots were unavailable; per-process counters remain null.')}
    if(-not(Test-Path -LiteralPath $exePath -PathType Leaf)){[void]$blockers.Add('Configured KoboldCpp executable is missing.')}
    $unique = @($queue.Jobs | Group-Object { [string]$_.ModelId+'|'+[string]$_.LaunchProfileId+'|'+[string]$_.PresetId })
    $priorPreflight=Get-NightlyCompatiblePreflightReport -PlanHash $storedHash -QueueJobs @($queue.Jobs) -UniqueGroups $unique
    $carriedForwardSmokeTests=New-Object System.Collections.ArrayList
    $carriedForwardBudgetCount=0
    if($null -ne $priorPreflight){
        $priorCarriedSmoke=Get-NightlyObjectValue -Object $priorPreflight -Name 'CarriedForwardSmokeTests' -Default @()
        $priorSmokeRecords=@(@($priorPreflight.SmokeTests)+@($priorCarriedSmoke))
        $smokeSelection=Get-NightlyPreflightSmokeSelection -UniqueGroups $unique -PriorSmokeTests $priorSmokeRecords
        $smokeGroups=@($smokeSelection.SelectedGroups)
        foreach($priorSmoke in @($smokeSelection.CarriedForward)){
            [void]$carriedForwardSmokeTests.Add([pscustomobject]@{ModelId=$priorSmoke.ModelId;LaunchProfileId=$priorSmoke.LaunchProfileId;PresetId=$priorSmoke.PresetId;Status='CARRIED_FORWARD';OriginalStatus='PASS';SourcePreflightId=[string]$priorPreflight.PreflightId;SourceCreatedAt=[string]$priorPreflight.CreatedAt;SourceJsonPath=[string](Get-NightlyObjectValue -Object $priorSmoke -Name 'JsonPath' -Default '')})
        }
        foreach($priorBudget in @($priorPreflight.SceneOutputBudgetChecks)){
            $budgetCopy=$priorBudget | ConvertTo-Json -Depth 30 | ConvertFrom-Json
            $budgetCopy | Add-Member -Force -NotePropertyName OriginalStatus -NotePropertyValue 'PASS'
            $budgetCopy | Add-Member -Force -NotePropertyName Status -NotePropertyValue 'CARRIED_FORWARD'
            $budgetCopy | Add-Member -Force -NotePropertyName SourcePreflightId -NotePropertyValue ([string]$priorPreflight.PreflightId)
            [void]$budgetChecks.Add($budgetCopy)
            $budgetKey=[string]$budgetCopy.ModelId+'|'+[string]$budgetCopy.LaunchProfileId
            $budgetChecked[$budgetKey]=$true
            $carriedForwardBudgetCount++
        }
        if($carriedForwardSmokeTests.Count -gt 0){[void]$warnings.Add(('Reused {0} previously passing smoke configurations from matching PlanHash preflight {1}; only failed or missing configurations are re-tested.' -f $carriedForwardSmokeTests.Count,$priorPreflight.PreflightId))}
        if($carriedForwardBudgetCount -gt 0){[void]$warnings.Add(('Reused {0} previously passing scene output-budget checks from matching PlanHash preflight {1}; all queue cells and input hashes were revalidated in this run.' -f $carriedForwardBudgetCount,$priorPreflight.PreflightId))}
    } else {
        $smokeGroups=$unique
    }
    foreach($group in $smokeGroups){
      $job=$group.Group[0]
      $response=$null
      $smokeInvocationSeconds=$null
      $generationCompletedAt=$null
      $smokeTimer=$null
      $launchStart=$null
      $cooldownDecision=$null
      $cooldownResult=$null
      $normalized=$null
      $smokeRequestedMaxTokens=Get-NightlyPreflightSmokeMaxTokens -ModelId ([string]$job.ModelId)
      $smokeAppliedMaxTokens=$null
      $smokeCompletionTokens=$null
      $smokeReasoningText=''
      $smokeReasoningSource=''
      $smokeStage='BeforeModelLoadSnapshot'
      try{
        $pack=Get-StandalonePack -ModelId ([string]$job.ModelId);$binding=Get-StandaloneModelBinding -Pack $pack
        $condition=Get-NightlyModelCondition -ModelId ([string]$job.ModelId);Add-NightlyPresetsToPack -Pack $pack -Condition $condition | Out-Null
        Write-Host ('Preflight smoke: {0} | {1} | {2}' -f $job.ModelId,$job.LaunchProfileId,$job.PresetId) -ForegroundColor Cyan
        [void]$resourceSnapshots.Add((Get-NightlyResourceSnapshot -ModelId ([string]$job.ModelId) -LaunchProfileId ([string]$job.LaunchProfileId) -PresetId ([string]$job.PresetId) -Phase 'BeforeModelLoad'))
        $launchStart=Get-Date
        $started=Start-OrSwitchModel -TargetModelFile ([string]$binding.ModelFile) -LaunchProfilePath ([string]$job.LaunchProfilePath) -Quiet
        if(-not $started){throw 'Runtime Manager failed to load or verify the selected model/launch profile.'}
        $context=Get-LocalAIActiveModelContext -WorkspaceRoot $WorkspaceRoot -BaseUrl $baseUrl -Port $apiPort
        if(-not [string]::Equals([string]$context.ModelFile,[string]$binding.ModelFile,[System.StringComparison]::OrdinalIgnoreCase)){throw 'Active API model identity does not match the exact target GGUF.'}
        $genProfile=Get-LocalAIModelGenerationProfile -WorkspaceRoot $WorkspaceRoot -ModelContext $context
        if(-not [string]::Equals([string]$genProfile.Profile.Id,[string]$binding.Profile.Id,[System.StringComparison]::OrdinalIgnoreCase)){throw 'Active model resolved to a different generation profile than the registry binding.'}
        if((Get-FileHash -LiteralPath $genProfile.Path -Algorithm SHA256).Hash.ToLowerInvariant() -ne [string]$job.GenerationProfileSHA256){throw 'Active generation profile hash differs from the queued evidence identity.'}
        $budgetKey=[string]$job.ModelId+'|'+[string]$job.LaunchProfileId
        if(-not $budgetChecked.ContainsKey($budgetKey)){
            $budgetChecked[$budgetKey]=$true
            $sceneIds=@($queue.Jobs | Where-Object {[string]$_.ModelId -eq [string]$job.ModelId -and [string]$_.LaunchProfileId -eq [string]$job.LaunchProfileId} | ForEach-Object {[string]$_.BenchmarkId} | Select-Object -Unique)
            foreach($sceneId in $sceneIds){
                $budgetScene=Get-StandaloneBenchmark -BenchmarkId $sceneId
                if ([int]$job.OutputTokenAllowance -ne [int]$pack.OutputTokenAllowance) { throw ('Queued output-token allowance differs from model pack: '+[string]$job.ModelId) }
                $budgetResult=Test-NightlySceneOutputBudget -Scene $budgetScene -ModelProfile $genProfile.Profile -RequestedMaxTokens ([int]$pack.OutputTokenAllowance)
                [void]$budgetChecks.Add([pscustomobject]@{ModelId=$job.ModelId;LaunchProfileId=$job.LaunchProfileId;BenchmarkId=$sceneId;Status='PASS';Result=$budgetResult})
                if($budgetResult.Reduced){[void]$warnings.Add(('Output budget reduced for {0}/{1}/{2}: requested {3}, available {4}; actual generation must still satisfy the task.' -f $job.ModelId,$job.LaunchProfileId,$sceneId,$budgetResult.RequestedMaxTokens,$budgetResult.AppliedMaxTokens))}
            }
        }
        $preset=Get-StandalonePreset -Pack $pack -PresetId ([string]$job.PresetId)
        $smokePrompt='Return exactly one JSON object with exactly two keys: "ok" (boolean true) and "message" (short string). Do not use Markdown fences or any text outside the JSON object.'
        $smokeSystem='This is a local runtime/preset preflight, not a qualification benchmark. Follow the exact output contract.'
        $runtimeBeforeSmoke=Get-CurrentRuntime
        if(-not $runtimeBeforeSmoke.ApiReady -or -not $runtimeBeforeSmoke.SafeToManage -or -not $runtimeBeforeSmoke.State){throw 'Runtime process ownership/API readiness could not be verified before preflight smoke generation.'}
        $smokeProcessId=[int]$runtimeBeforeSmoke.State.ProcessId
        $smokeStage='InferenceRequest'
        $smokeTimer=[System.Diagnostics.Stopwatch]::StartNew()
        try {
          $response=Invoke-LocalAIChatCompletion -BaseUrl $baseUrl -ModelId ([string]$context.ModelId) -SystemPrompt $smokeSystem -UserPrompt $smokePrompt -Preset $preset -ModelProfile $genProfile.Profile -MaxTokens $smokeRequestedMaxTokens -TimeoutSeconds 180 -ApiKey $apiKey -SafetyMarginTokens 96 -MinimumOutputTokens 32
        } finally {
          if($null -ne $smokeTimer -and $smokeTimer.IsRunning){$smokeTimer.Stop()}
          if($null -ne $smokeTimer){$smokeInvocationSeconds=[Math]::Round($smokeTimer.Elapsed.TotalSeconds,2)}
          $generationCompletedAt=Get-Date
        }
        $smokeAppliedMaxTokens=Get-NightlyObjectValue -Object $response -Name 'AppliedMaxTokens' -Default $null
        $smokeCompletionTokens=Get-NightlyObjectValue -Object $response -Name 'CompletionTokens' -Default $null
        $smokeReasoningText=[string](Get-NightlyObjectValue -Object $response -Name 'ReasoningText' -Default '')
        $smokeReasoningSource=[string](Get-NightlyObjectValue -Object $response -Name 'ReasoningSource' -Default '')
        $smokeStage='RuntimeIdentityAfterInference'
        $runtimeAfterSmoke=Get-CurrentRuntime
        if(-not $runtimeAfterSmoke.ApiReady -or -not $runtimeAfterSmoke.SafeToManage -or -not $runtimeAfterSmoke.State -or [int]$runtimeAfterSmoke.State.ProcessId -ne $smokeProcessId){throw 'Runtime process ownership/identity changed during preflight smoke generation.'}
        $smokeStage='CooldownPolicy'
        $cooldownDecision=Get-LocalAIThermalCooldownDecision -GenerationSeconds ([double]$smokeInvocationSeconds) -ComputeHeavy $false -RequestedIdleSeconds 30 -FallbackSeconds 60 -LongGenerationThresholdSeconds 45
        $cooldownStart=Get-Date
        $cooldownResult=Wait-LocalAIThermalCooldown -Decision $cooldownDecision -Label ('Nightly preflight '+$job.ModelId+'/'+$job.PresetId)
        $smokeStage='OutputValidation'
        if($response.WasTruncated){throw 'Preflight smoke generation was truncated.'}
        $normalized=Get-LocalAINormalizedJsonOutput -RawText ([string]$response.Text)
        if($normalized.ParseStatus -ne 'Passed'){throw ('Smoke response could not be parsed as JSON: '+$normalized.Error)}
        $parsed=$normalized.Parsed
        if($null -eq $parsed -or -not ($parsed -is [System.Management.Automation.PSCustomObject])){throw 'Smoke response root must be one JSON object.'};$smokeKeys=@($parsed.PSObject.Properties.Name);if($smokeKeys.Count -ne 2 -or $smokeKeys -notcontains 'ok' -or $parsed.ok -isnot [bool] -or -not $parsed.ok -or $smokeKeys -notcontains 'message' -or $parsed.message -isnot [string]){throw 'Smoke response JSON schema check failed: expected exactly {ok:boolean true,message:string}.'}
        $smokeStage='EvidenceWrite'
        $smokeRecord=[pscustomobject]@{SchemaVersion=1;Track='PREFLIGHT_DIAGNOSTIC_ONLY';PreflightId=$reportId;ModelId=$job.ModelId;ModelFile=$binding.ModelFile;LaunchProfileId=$job.LaunchProfileId;LaunchProfilePath=$job.LaunchProfilePath;LaunchProfileSHA256=(Get-FileHash -LiteralPath $job.LaunchProfilePath -Algorithm SHA256).Hash.ToLowerInvariant();PresetId=$job.PresetId;RequestedSmokeMaxTokens=[int]$smokeRequestedMaxTokens;AppliedSmokeMaxTokens=$smokeAppliedMaxTokens;CompletionTokens=$smokeCompletionTokens;ReasoningOutputPresent=(![string]::IsNullOrWhiteSpace($smokeReasoningText));ReasoningSource=$smokeReasoningSource;ReasoningText=$smokeReasoningText;PresetParameters=$preset.Parameters;GenerationProfilePath=$genProfile.Path;GenerationProfileSHA256=(Get-FileHash -LiteralPath $genProfile.Path -Algorithm SHA256).Hash.ToLowerInvariant();StartedAt=$launchStart.ToString('o');GenerationCompletedAt=$generationCompletedAt.ToString('o');InvocationElapsedSeconds=$smokeInvocationSeconds;DurationScope='Wall-clock around Invoke-LocalAIChatCompletion; includes context/token-count helper requests and the completion request.';CooldownReason=$cooldownDecision.Reason;CooldownSeconds=$cooldownResult.ActualSeconds;CooldownCompletedAt=$cooldownResult.CompletedAt;TelemetryStatus=$cooldownDecision.TelemetryStatus;Request=$response.Request;Response=$response.Response;RawOutput=[string]$response.Text;RawFormatStatus=$normalized.RawFormatStatus;NormalizedOutput=$normalized.NormalizedText;ParseStatus=$normalized.ParseStatus;FinishReason=$response.FinishReason;WasTruncated=$response.WasTruncated;Status='PASS'}
        $fileBase=Join-Path $script:NightlyPreflightRoot ($reportId+'_'+(Get-NightlySafeId -Value $job.ModelId)+'_'+(Get-NightlySafeId -Value $job.LaunchProfileId)+'_'+(Get-NightlySafeId -Value $job.PresetId))
        if(-not(Test-Path -LiteralPath $script:NightlyPreflightRoot -PathType Container)){New-Item -ItemType Directory -Path $script:NightlyPreflightRoot -Force|Out-Null}
        $smokeJson=$fileBase+'.json';$rawText=$fileBase+'.txt'
        $expectedRecordHash=Get-NightlyJsonHash -Value $smokeRecord
        Write-LocalAIJsonAtomically -Path $smokeJson -InputObject $smokeRecord -Depth 40
        [System.IO.File]::WriteAllText($rawText,[string]$response.Text,(New-Object System.Text.UTF8Encoding($false)))
        $readBack=Get-Content -LiteralPath $smokeJson -Raw -Encoding UTF8 | ConvertFrom-Json
        $actualRecordHash=Get-NightlyJsonHash -Value $readBack
        $jsonHash=(Get-FileHash -LiteralPath $smokeJson -Algorithm SHA256).Hash.ToLowerInvariant()
        $expectedRawHash=Get-NightlyTextHash -Text ([string]$response.Text)
        $actualRawHash=Get-NightlyTextHash -Text ([System.IO.File]::ReadAllText($rawText))
        if([string]$readBack.PreflightId -ne $reportId -or $actualRecordHash -ne $expectedRecordHash -or $actualRawHash -ne $expectedRawHash){throw 'Preflight evidence write/readback semantic hash check failed.'}
        if($normalized.RawFormatStatus -ne 'RawJson'){[void]$warnings.Add(('Raw format warning for {0}/{1}/{2}: {3}; normalized parse passed.' -f $job.ModelId,$job.LaunchProfileId,$job.PresetId,$normalized.RawFormatStatus))}
        [void]$resourceSnapshots.Add((Get-NightlyResourceSnapshot -ModelId ([string]$job.ModelId) -LaunchProfileId ([string]$job.LaunchProfileId) -PresetId ([string]$job.PresetId) -Phase 'AfterSmokeAndCooldown'))
        [void]$smokes.Add([pscustomobject]@{ModelId=$job.ModelId;LaunchProfileId=$job.LaunchProfileId;PresetId=$job.PresetId;Status='PASS';RequestedSmokeMaxTokens=[int]$smokeRequestedMaxTokens;AppliedSmokeMaxTokens=$smokeAppliedMaxTokens;CompletionTokens=$smokeCompletionTokens;ReasoningOutputPresent=(![string]::IsNullOrWhiteSpace($smokeReasoningText));ReasoningSource=$smokeReasoningSource;RawFormatStatus=$normalized.RawFormatStatus;InvocationElapsedSeconds=$smokeInvocationSeconds;DurationScope='Invoke-LocalAIChatCompletion wall-clock elapsed; includes context/token-count helper requests and the completion request.';JsonPath=$smokeJson;TextPath=$rawText;EvidenceSHA256=$jsonHash;InferenceCompleted=$true})
      }catch{
        $smokeError=$_.Exception.Message
        $failureJson='';$failureText='';$failureEvidenceError=''
        $rawOutput='';$rawRequest=$null;$rawResponse=$null;$rawFinishReason='';$rawWasTruncated=$null
        $rawAppliedMaxTokens=$smokeAppliedMaxTokens;$rawCompletionTokens=$smokeCompletionTokens
        $rawReasoningText=$smokeReasoningText;$rawReasoningSource=$smokeReasoningSource
        if($null -ne $response){
          $rawOutput=[string](Get-NightlyObjectValue -Object $response -Name 'Text' -Default '')
          $rawRequest=Get-NightlyObjectValue -Object $response -Name 'Request' -Default $null
          $rawResponse=Get-NightlyObjectValue -Object $response -Name 'Response' -Default $null
          $rawFinishReason=[string](Get-NightlyObjectValue -Object $response -Name 'FinishReason' -Default '')
          $rawWasTruncated=Get-NightlyObjectValue -Object $response -Name 'WasTruncated' -Default $null
          $rawAppliedMaxTokens=Get-NightlyObjectValue -Object $response -Name 'AppliedMaxTokens' -Default $rawAppliedMaxTokens
          $rawCompletionTokens=Get-NightlyObjectValue -Object $response -Name 'CompletionTokens' -Default $rawCompletionTokens
          $rawReasoningText=[string](Get-NightlyObjectValue -Object $response -Name 'ReasoningText' -Default $rawReasoningText)
          $rawReasoningSource=[string](Get-NightlyObjectValue -Object $response -Name 'ReasoningSource' -Default $rawReasoningSource)
        }
        try{
          if(-not(Test-Path -LiteralPath $script:NightlyPreflightRoot -PathType Container)){New-Item -ItemType Directory -Path $script:NightlyPreflightRoot -Force|Out-Null}
          $failureBase=Join-Path $script:NightlyPreflightRoot ($reportId+'_'+(Get-NightlySafeId -Value $job.ModelId)+'_'+(Get-NightlySafeId -Value $job.LaunchProfileId)+'_'+(Get-NightlySafeId -Value $job.PresetId)+'_failure')
          $failureJson=$failureBase+'.json';$failureText=$failureBase+'.txt'
          $failureRecord=[pscustomobject]@{
            SchemaVersion=1;Track='PREFLIGHT_DIAGNOSTIC_ONLY';PreflightId=$reportId;ModelId=$job.ModelId;LaunchProfileId=$job.LaunchProfileId;PresetId=$job.PresetId
            StartedAt=$(if($null -ne $launchStart){$launchStart.ToString('o')}else{$null});GenerationCompletedAt=$(if($null -ne $generationCompletedAt){$generationCompletedAt.ToString('o')}else{$null})
             InferenceCompleted=($null -ne $response);InvocationElapsedSeconds=$smokeInvocationSeconds
             RequestedSmokeMaxTokens=[int]$smokeRequestedMaxTokens;AppliedSmokeMaxTokens=$rawAppliedMaxTokens;CompletionTokens=$rawCompletionTokens
             ReasoningOutputPresent=(![string]::IsNullOrWhiteSpace($rawReasoningText));ReasoningSource=$rawReasoningSource;ReasoningText=$rawReasoningText
            DurationScope='Wall-clock around Invoke-LocalAIChatCompletion; includes context/token-count helper requests and the completion request.'
            FailureStage=$smokeStage;Status='FAIL';Error=$smokeError
            Request=$rawRequest;Response=$rawResponse;RawOutput=$rawOutput;RawOutputSHA256=(Get-NightlyTextHash -Text $rawOutput)
            FinishReason=$rawFinishReason;WasTruncated=$rawWasTruncated
            CooldownReason=$(if($null -ne $cooldownDecision){[string]$cooldownDecision.Reason}else{''})
            CooldownSeconds=$(if($null -ne $cooldownResult){$cooldownResult.ActualSeconds}else{$null})
            ParseStatus=$(if($null -ne $normalized){[string]$normalized.ParseStatus}else{''})
            RawFormatStatus=$(if($null -ne $normalized){[string]$normalized.RawFormatStatus}else{''})
          }
          $failureHash=Get-NightlyJsonHash -Value $failureRecord
          Write-LocalAIJsonAtomically -Path $failureJson -InputObject $failureRecord -Depth 40
          [System.IO.File]::WriteAllText($failureText,$rawOutput,(New-Object System.Text.UTF8Encoding($false)))
          $failureReadBack=Get-Content -LiteralPath $failureJson -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
          if((Get-NightlyJsonHash -Value $failureReadBack) -ne $failureHash -or (Get-NightlyTextHash -Text ([System.IO.File]::ReadAllText($failureText))) -ne (Get-NightlyTextHash -Text $rawOutput)){throw 'Failure evidence write/readback hash check failed.'}
        }catch{$failureEvidenceError=$_.Exception.Message}
        try{[void]$resourceSnapshots.Add((Get-NightlyResourceSnapshot -ModelId ([string]$job.ModelId) -LaunchProfileId ([string]$job.LaunchProfileId) -PresetId ([string]$job.PresetId) -Phase 'AfterSmokeFailure'))}catch{}
        $blockerText='Smoke {0}/{1}/{2}: {3}' -f $job.ModelId,$job.LaunchProfileId,$job.PresetId,$smokeError
        if(-not [string]::IsNullOrWhiteSpace($failureEvidenceError)){$blockerText+=' (failure evidence write also failed: '+$failureEvidenceError+')'}
        [void]$blockers.Add($blockerText)
        [void]$smokes.Add([pscustomobject]@{ModelId=$job.ModelId;LaunchProfileId=$job.LaunchProfileId;PresetId=$job.PresetId;Status='FAIL';FailureStage=$smokeStage;InferenceCompleted=($null -ne $response);RequestedSmokeMaxTokens=[int]$smokeRequestedMaxTokens;AppliedSmokeMaxTokens=$rawAppliedMaxTokens;CompletionTokens=$rawCompletionTokens;ReasoningOutputPresent=(![string]::IsNullOrWhiteSpace($rawReasoningText));ReasoningSource=$rawReasoningSource;InvocationElapsedSeconds=$smokeInvocationSeconds;DurationScope='Invoke-LocalAIChatCompletion wall-clock elapsed; includes context/token-count helper requests and the completion request.';FailureJsonPath=$failureJson;FailureTextPath=$failureText;Error=$smokeError})
      }
    }
    # Exercise queue checkpoint serialization and a no-duplicate resume simulation
    # with a disposable file. Never mutate the active queue or historical run logs.
    try{
      $tmpPath=Join-Path $script:NightlyPreflightRoot ($reportId+'_checkpoint_test.json')
      $fixture=[pscustomobject]@{SchemaVersion=1;PreflightId=$reportId;Jobs=@([pscustomobject]@{JobId='fixture-1';RunId='fixture-run-1';Status='Completed'},[pscustomobject]@{JobId='fixture-2';RunId='fixture-run-2';Status='Pending'})}
      Write-LocalAIJsonAtomically -Path $tmpPath -InputObject $fixture -Depth 10
      $loaded=Get-Content -LiteralPath $tmpPath -Raw -Encoding UTF8|ConvertFrom-Json
      $resumable=@($loaded.Jobs|Where-Object{$_.Status -eq 'Pending'})
      if($resumable.Count -ne 1 -or [string]$resumable[0].JobId -ne 'fixture-2'){throw 'Checkpoint resume fixture would repeat a completed job or lose a pending job.'}
      Remove-Item -LiteralPath $tmpPath -Force
      [void]$checks.Add([pscustomobject]@{Id='checkpoint_resume_fixture';Status='PASS';Detail='Disposable checkpoint write/readback and no-duplicate resume simulation passed.'})
    }catch{[void]$blockers.Add(('Checkpoint/resume simulation: '+$_.Exception.Message))}
    # Exercise one second of the exact shared cooldown gate; full policy remains
    # 60 seconds when triggered by an inference or a >=45s generation.
    try{$normalDecision=Get-LocalAIThermalCooldownDecision -GenerationSeconds 10 -ComputeHeavy $false -RequestedIdleSeconds 30 -FallbackSeconds 60 -LongGenerationThresholdSeconds 45;$longDecision=Get-LocalAIThermalCooldownDecision -GenerationSeconds 45 -ComputeHeavy $false -RequestedIdleSeconds 30 -FallbackSeconds 60 -LongGenerationThresholdSeconds 45;if([int]$normalDecision.EffectiveCooldownSeconds -ne 30 -or [int]$longDecision.EffectiveCooldownSeconds -ne 60){throw 'Cooldown policy must resolve to 30s ordinary / 60s long, not additive.'};$cool=Wait-LocalAIThermalCooldown -Decision $longDecision -Label 'Preflight scheduler test' -TestOnlySeconds 1;[void]$checks.Add([pscustomobject]@{Id='shared_cooldown_gate';Status='PASS';Detail='Timer scheduler executed a 1s test cycle; policy arithmetic verified 30s ordinary / 60s total for >=45s generation.'})}catch{[void]$blockers.Add(('Shared cooldown gate: '+$_.Exception.Message))}
    if($blockers.Count -gt 0){$status='BLOCKED'}elseif($warnings.Count -gt 0){$status='READY_WITH_WARNINGS'}else{$status='READY'}
    $report=[pscustomobject]@{SchemaVersion=1;ReportType='LocalAI_Nightly_Qualification_Preflight';PreflightId=$reportId;Status=$status;PlanHash=$storedHash;RecomputedPlanHash=$plan.PlanHash;CreatedAt=(Get-Date).ToString('o');RunCount=$queue.NightlyPlan.RunCount;ModelCount=$queue.NightlyPlan.ModelCount;SceneCount=$queue.NightlyPlan.SceneCount;UniqueRuntimePresetConfigurations=$unique.Count;SmokeCoverage=[pscustomobject]@{Scope=$(if($null -ne $priorPreflight){'FailedOrMissingOnlyForMatchingPlanHash'}else{'FullMatrix_NoCompatiblePriorReport'});PlannedConfigurations=$unique.Count;ExecutedThisPreflight=$smokes.Count;CarriedForwardPassingConfigurations=$carriedForwardSmokeTests.Count;PriorPreflightId=$(if($null -ne $priorPreflight){[string]$priorPreflight.PreflightId}else{''})};CarriedForwardSmokeTests=@($carriedForwardSmokeTests.ToArray());CarriedForwardSceneOutputBudgetCheckCount=$carriedForwardBudgetCount;StaticChecks=@($checks.ToArray());SceneOutputBudgetChecks=@($budgetChecks.ToArray());SmokeTests=@($smokes.ToArray());ResourceSnapshots=@($resourceSnapshots.ToArray());Warnings=@($warnings.ToArray());Blockers=@($blockers.ToArray());TelemetryStatus='UNAVAILABLE';TemperatureC=$null;GpuUtilizationPercent=$null;VramBytes=$null;DiskFreeBytes=$(if($disk){[long]$disk.Free}else{$null});EvidenceIndexPath=$script:NightlyEvidenceIndexPath;Policy=[pscustomobject]@{OutputTokenAllowancePolicy='One fixed requested completion-token allowance per model across every assigned scene and launch condition; preflight records context-limited applied caps.';Concurrency=1;FreshContextPerRun=$true;EveryInferenceIdleSeconds=30;LongGenerationThresholdSeconds=45;LongGenerationIdleSeconds=60;CooldownIsMinimumNotAdditive=$true;SmokeRetryPolicy='Re-test failed or missing model/launch/preset configurations only when a prior report has the same PlanHash and complete smoke plus scene-budget coverage; otherwise run full matrix.';SmokeTokenBudgetPolicy=[pscustomobject]@{DefaultTokens=96;DeepSeekR1Tokens=512;Scope='Preflight diagnostic smoke only; benchmark scene output budgets and generation presets are unchanged.'};NoPowerFanOrBiosChanges=$true;DurationMeasurementScope='Invoke-LocalAIChatCompletion wall-clock; includes context/token-count helper requests and completion request.'}}
    if(-not(Test-Path -LiteralPath $script:NightlyPreflightRoot -PathType Container)){New-Item -ItemType Directory -Path $script:NightlyPreflightRoot -Force|Out-Null}
    $reportPath=Join-Path $script:NightlyPreflightRoot ('Preflight_'+$reportId+'.json')
    $expectedReportHash=Get-NightlyJsonHash -Value $report
    Write-LocalAIJsonAtomically -Path $reportPath -InputObject $report -Depth 60
    $reportReadBack=Get-Content -LiteralPath $reportPath -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
    if((Get-NightlyJsonHash -Value $reportReadBack) -ne $expectedReportHash){throw 'Preflight report JSON readback integrity check failed.'}
    $preflightIndexPath=Join-Path $WorkspaceRoot 'Logs\Benchmarks\StandaloneModel\PreflightQualificationIndex.json'
    $preflightIndex=[pscustomobject]@{SchemaVersion=1;IndexId='LocalAI_Nightly_Preflight_Diagnostics';Records=@()}
    if(Test-Path -LiteralPath $preflightIndexPath -PathType Leaf){$preflightIndex=Get-Content -LiteralPath $preflightIndexPath -Raw -Encoding UTF8|ConvertFrom-Json -ErrorAction Stop;if([int]$preflightIndex.SchemaVersion -ne 1 -or [string]$preflightIndex.IndexId -ne 'LocalAI_Nightly_Preflight_Diagnostics'){throw 'Preflight diagnostic index schema/identity mismatch; report remains saved.'}}
    if(@($preflightIndex.Records|Where-Object{[string]$_.PreflightId -eq $reportId}).Count -gt 0){throw 'Duplicate preflight diagnostic index ID; report remains saved.'}
    $preflightIndex.Records=@($preflightIndex.Records)+@([pscustomobject]@{PreflightId=$reportId;Track='PREFLIGHT_DIAGNOSTIC_ONLY';Status=$status;PlanHash=$storedHash;ReportPath=$reportPath;ModelCount=$report.ModelCount;RunCount=$report.RunCount;UniqueConfigurations=$unique.Count;SmokeExecutedCount=$smokes.Count;SmokePassCount=@($smokes|Where-Object{$_.Status -eq 'PASS'}).Count;SmokeFailCount=@($smokes|Where-Object{$_.Status -eq 'FAIL'}).Count;SmokeCarriedForwardCount=$carriedForwardSmokeTests.Count;SceneBudgetCarriedForwardCount=$carriedForwardBudgetCount;TelemetryStatus='UNAVAILABLE';CreatedAt=$report.CreatedAt})
    Write-LocalAIJsonAtomically -Path $preflightIndexPath -InputObject $preflightIndex -Depth 30
    $textPath=[System.IO.Path]::ChangeExtension($reportPath,'.txt')
    $lines=New-Object System.Collections.Generic.List[string];$lines.Add(('Status: '+$status));$lines.Add(('PlanHash: '+$storedHash));$lines.Add(('Runs: '+$report.RunCount));$lines.Add(('Unique model/launch/preset combinations: '+$unique.Count));$lines.Add(('Smoke configurations executed this preflight: '+$smokes.Count));$lines.Add(('Previously passing smoke configurations carried forward: '+$carriedForwardSmokeTests.Count));$lines.Add(('Scene output-budget checks recorded: '+$budgetChecks.Count+' (carried forward: '+$carriedForwardBudgetCount+')'));if($null -ne $priorPreflight){$lines.Add(('Prior matching preflight: '+[string]$priorPreflight.PreflightId))};$lines.Add('');foreach($b in $blockers){$lines.Add(('BLOCKER: '+$b))};foreach($w in $warnings){$lines.Add(('WARNING: '+$w))};[System.IO.File]::WriteAllLines($textPath,$lines,(New-Object System.Text.UTF8Encoding($false)))
        foreach($preflightProperty in @('PreflightPlanHash','PreflightReportPath','PreflightAt')){
        if($null -eq $queue.NightlyPlan.PSObject.Properties[$preflightProperty]){
            Add-Member -InputObject $queue.NightlyPlan -MemberType NoteProperty -Name $preflightProperty -Value ''
        }
    }
    $queue.NightlyPlan.PreflightStatus=$status
    $queue.NightlyPlan.PreflightPlanHash=$storedHash
    $queue.NightlyPlan.PreflightReportPath=$reportPath
    $queue.NightlyPlan.PreflightAt=$report.CreatedAt
    Save-StandaloneQueue -Queue $queue
    Write-Host '';Write-Host ('Nightly preflight: '+$status) -ForegroundColor $(if($status -eq 'BLOCKED'){'Red'}elseif($status -eq 'READY_WITH_WARNINGS'){'Yellow'}else{'Green'})
    Write-Host ('Report: '+$reportPath);Write-Host ('Dynamic smoke tests this preflight: {0} / {1} passed; carried forward prior PASS: {2}' -f @($smokes|Where-Object{$_.Status -eq 'PASS'}).Count,$smokes.Count,$carriedForwardSmokeTests.Count)
    if($blockers.Count -gt 0){foreach($b in $blockers){Write-Host ('BLOCKED: '+$b) -ForegroundColor Red}}
    if($warnings.Count -gt 0){foreach($w in $warnings){Write-Host ('WARNING: '+$w) -ForegroundColor Yellow}}
    return $report
}
function Test-NightlyPreflightGate {
    param([Parameter(Mandatory=$true)]$Queue)
    if($null -eq $Queue.NightlyPlan){return $true}
    $path=[string]$Queue.NightlyPlan.PreflightReportPath
    if([string]::IsNullOrWhiteSpace($path) -or -not(Test-Path -LiteralPath $path -PathType Leaf)){throw 'Nightly batch is BLOCKED: no successful preflight report exists.'}
    $report=Get-Content -LiteralPath $path -Raw -Encoding UTF8|ConvertFrom-Json -ErrorAction Stop
    if([string]$report.Status -notin @('READY','READY_WITH_WARNINGS')){throw ('Nightly batch is BLOCKED by preflight status: '+[string]$report.Status)}
    if([string]$report.PlanHash -ne [string]$Queue.NightlyPlan.PlanHash -or [string]$Queue.NightlyPlan.PreflightPlanHash -ne [string]$Queue.NightlyPlan.PlanHash){throw 'Nightly preflight is stale or belongs to a different plan hash. Run preflight again.'}
    $recomputed=New-LocalAINightlyQueuePlan
    if([string]$recomputed.PlanHash -ne [string]$Queue.NightlyPlan.PlanHash){throw 'Nightly model/config/scene/runtime inputs changed after preflight. Rebuild and preflight the queue.'}
    $actual=Get-NightlyQueueCellDescriptor -Jobs @($Queue.Jobs)
    if((Get-NightlyJsonHash -Value $actual) -ne (Get-NightlyJsonHash -Value $Queue.NightlyPlan.Descriptor.Cells)){throw 'Nightly queue cells were edited after preflight. Rebuild and rerun preflight.'}
    $jobIds=@($Queue.Jobs|ForEach-Object{[string]$_.JobId});$runIds=@($Queue.Jobs|ForEach-Object{[string]$_.RunId})
    if((@($jobIds|Select-Object -Unique)).Count -ne $jobIds.Count -or (@($runIds|Select-Object -Unique)).Count -ne $runIds.Count){throw 'Nightly queue contains duplicate identifiers.'}
    $queueIdsHash=Get-NightlyJsonHash -Value @($Queue.Jobs | Sort-Object ExecutionOrder | ForEach-Object {[ordered]@{JobId=$_.JobId;RunId=$_.RunId}})
    if($queueIdsHash -ne [string]$Queue.NightlyPlan.QueueIdsHash){throw 'Nightly queue JobId/RunId mapping changed after preflight.'}
    return $true
}
