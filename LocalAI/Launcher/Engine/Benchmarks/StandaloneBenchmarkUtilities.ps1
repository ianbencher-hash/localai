# LocalAI standalone benchmark utilities. Windows PowerShell 5.1 compatible.
# Numeric JSON fields are culture invariant. Queue states are normalized in one helper.

function ConvertTo-LocalAIStandaloneSamplerNumber {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][object]$Value,
        [Parameter(Mandatory=$true)][ValidateSet('temperature','top_p','top_k','min_p','rep_pen','rep_pen_range','presence_penalty','frequency_penalty')][string]$FieldName
    )
    if ($null -eq $Value -or $Value -is [bool]) { throw ('Sampler field {0} must be a JSON number.' -f $FieldName) }
    $typeCode = [System.Type]::GetTypeCode($Value.GetType())
    $numericTypeCodes = @([System.TypeCode]::SByte,[System.TypeCode]::Byte,[System.TypeCode]::Int16,[System.TypeCode]::UInt16,[System.TypeCode]::Int32,[System.TypeCode]::UInt32,[System.TypeCode]::Int64,[System.TypeCode]::UInt64,[System.TypeCode]::Single,[System.TypeCode]::Double,[System.TypeCode]::Decimal)
    if ($numericTypeCodes -notcontains $typeCode) { throw ('Sampler field {0} must be a JSON number, not {1}.' -f $FieldName,$Value.GetType().FullName) }
    $invariantText = [System.Convert]::ToString($Value,[System.Globalization.CultureInfo]::InvariantCulture)
    $number = [double]0
    if (-not [double]::TryParse($invariantText,[System.Globalization.NumberStyles]::Float,[System.Globalization.CultureInfo]::InvariantCulture,[ref]$number)) { throw ('Sampler field {0} is not a valid invariant numeric value.' -f $FieldName) }
    if ([double]::IsNaN($number) -or [double]::IsInfinity($number)) { throw ('Sampler field {0} must be finite.' -f $FieldName) }
    switch ($FieldName) {
        'temperature' { if ($number -lt 0 -or $number -gt 2) { throw 'Benchmark temperature outside 0..2.' } }
        'top_p' { if ($number -le 0 -or $number -gt 1) { throw 'Benchmark top_p outside (0..1].' } }
        'top_k' { if ($number -lt 0 -or $number -gt 1000) { throw 'Benchmark top_k outside 0..1000.' } }
        'min_p' { if ($number -lt 0 -or $number -gt 1) { throw 'Benchmark min_p outside 0..1.' } }
        'rep_pen' { if ($number -le 0 -or $number -gt 3) { throw 'Benchmark rep_pen outside (0..3].' } }
        'rep_pen_range' { if ($number -lt 0 -or $number -gt 32768) { throw 'Benchmark rep_pen_range outside 0..32768.' } }
        'presence_penalty' { if ($number -lt -2 -or $number -gt 2) { throw 'Benchmark presence penalty outside -2..2.' } }
        'frequency_penalty' { if ($number -lt -2 -or $number -gt 2) { throw 'Benchmark frequency penalty outside -2..2.' } }
    }
    return $number
}

function ConvertTo-LocalAIStandaloneIdleSeconds {
    [CmdletBinding()]
    param(
        [AllowNull()][object]$Value,
        [int]$DefaultValue=30
    )
    if ($null -eq $Value -or [string]::IsNullOrWhiteSpace([string]$Value)) {
        $number = $DefaultValue
    } else {
        if ($Value -is [bool]) { throw 'Post-run idle seconds must be a whole number from 0 through 3600.' }
        $text = [System.Convert]::ToString($Value,[System.Globalization.CultureInfo]::InvariantCulture)
        $number = 0
        if (-not [int]::TryParse($text,[System.Globalization.NumberStyles]::Integer,[System.Globalization.CultureInfo]::InvariantCulture,[ref]$number)) {
            throw 'Post-run idle seconds must be a whole number from 0 through 3600.'
        }
    }
    if ($number -lt 0 -or $number -gt 3600) { throw 'Post-run idle seconds must be between 0 and 3600.' }
    return [int]$number
}

function New-LocalAIStandaloneQueueJobsForModelPacks {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)]$Registry,
        [Parameter(Mandatory=$true)][string[]]$ModelIds,
        [string[]]$BenchmarkIds,
        [ValidateRange(0,3600)][int]$PostRunIdleSeconds=30
    )
    $PostRunIdleSeconds = ConvertTo-LocalAIStandaloneIdleSeconds -Value $PostRunIdleSeconds
    $requestedIds = @($ModelIds | ForEach-Object { ([string]$_).Trim() } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    if ($requestedIds.Count -eq 0) { throw 'Select at least one registered model pack.' }
    if ((@($requestedIds | Select-Object -Unique)).Count -ne $requestedIds.Count) { throw 'A model pack was selected more than once. Remove duplicate selections.' }
    if ($null -eq $Registry.Models -or $null -eq $Registry.Benchmarks) { throw 'Benchmark registry is missing Models or Benchmarks.' }
    $filterSupplied = $PSBoundParameters.ContainsKey('BenchmarkIds')
    $requestedBenchmarks = @()
    if ($filterSupplied) {
        $requestedBenchmarks = @($BenchmarkIds | ForEach-Object { ([string]$_).Trim() } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
        if ($requestedBenchmarks.Count -eq 0) { throw 'A supplied benchmark filter cannot be empty.' }
        if ((@($requestedBenchmarks | Select-Object -Unique)).Count -ne $requestedBenchmarks.Count) { throw 'A benchmark was selected more than once.' }
    }
    $jobs = New-Object System.Collections.ArrayList
    foreach ($modelId in $requestedIds) {
        $packMatches = @($Registry.Models | Where-Object { [string]$_.ModelId -eq $modelId })
        if ($packMatches.Count -ne 1) { throw ('Model pack is not registered or is ambiguous: ' + $modelId) }
        $pack = $packMatches[0]
        $assignments = @($pack.Assignments | ForEach-Object { [string]$_ })
        $presets = @($pack.Presets)
        if ($assignments.Count -eq 0) { throw ('Model pack has no assigned benchmarks: ' + $modelId) }
        if ($presets.Count -eq 0) { throw ('Model pack has no configured presets: ' + $modelId) }
        if ((@($assignments | Select-Object -Unique)).Count -ne $assignments.Count) { throw ('Model pack has duplicate benchmark assignments: ' + $modelId) }
        $presetIds = @($presets | ForEach-Object { [string]$_.Id })
        if ((@($presetIds | Select-Object -Unique)).Count -ne $presetIds.Count) { throw ('Model pack has duplicate preset IDs: ' + $modelId) }
        if ($filterSupplied) {
            foreach ($requestedBenchmark in $requestedBenchmarks) {
                if ($assignments -notcontains $requestedBenchmark) { throw ('Benchmark {0} is not assigned to model pack {1}.' -f $requestedBenchmark,$modelId) }
            }
            $selectedAssignments = @($assignments | Where-Object { $requestedBenchmarks -contains $_ })
        } else {
            $selectedAssignments = $assignments
        }
        foreach ($benchmarkId in $selectedAssignments) {
            $benchmarkMatches = @($Registry.Benchmarks | Where-Object { [string]$_.BenchmarkId -eq $benchmarkId })
            if ($benchmarkMatches.Count -ne 1) { throw ('Assigned benchmark is missing or ambiguous in the registry: ' + $benchmarkId) }
            foreach ($preset in $presets) {
                if ([string]::IsNullOrWhiteSpace([string]$preset.Id) -or $null -eq $preset.Parameters) { throw ('Preset definition is incomplete for model pack: ' + $modelId) }
                foreach ($property in @($preset.Parameters.PSObject.Properties)) {
                    if (Get-Command -Name ConvertTo-LocalAIStandaloneSamplerNumber -ErrorAction SilentlyContinue) {
                        [void](ConvertTo-LocalAIStandaloneSamplerNumber -Value $property.Value -FieldName ([string]$property.Name))
                    }
                }
                [void]$jobs.Add([pscustomobject]@{
                    JobId=[Guid]::NewGuid().ToString('N')
                    ModelId=$modelId
                    BenchmarkId=$benchmarkId
                    PresetId=[string]$preset.Id
                    AddedAt=(Get-Date).ToString('o')
                    StartedAt=$null
                    CompletedAt=$null
                    Status='Pending'
                    Attempts=0
                    LastRunId=$null
                    LastError=$null
                    AttemptHistory=@()
                    PostRunIdleSeconds=$PostRunIdleSeconds
                    PostRunIdleStatus='NotStarted'
                    PostRunIdleStartedAt=$null
                    PostRunIdleUntil=$null
                    PostRunIdleCompletedAt=$null
                })
            }
        }
    }
    return $jobs.ToArray()
}

function Add-LocalAIStandaloneQueueJobsToQueue {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)]$Queue,
        [Parameter(Mandatory=$true)][object[]]$NewJobs
    )
    if ($null -eq $Queue -or $null -eq $Queue.PSObject.Properties['Jobs']) { throw 'Active queue is missing its Jobs collection.' }
    $incoming = @($NewJobs)
    if ($incoming.Count -eq 0) { throw 'No new queue jobs were supplied.' }
    $running = @(Get-LocalAIStandaloneQueueJobsByStatus -Queue $Queue -Status 'Running')
    if ($running.Count -gt 0) { throw 'Cannot append a batch while a queue job is marked Running. Return to Queue Review after the running session ends.' }
    $existing = @($Queue.Jobs)
    $existingIds = @($existing | ForEach-Object { [string]$_.JobId })
    $incomingIds = @()
    foreach ($job in $incoming) {
        if ($null -eq $job -or [string]::IsNullOrWhiteSpace([string]$job.JobId) -or [string]$job.Status -ine 'Pending') { throw 'Every new batch job must have an ID and Pending status.' }
        $incomingIds += [string]$job.JobId
    }
    if ((@($incomingIds | Select-Object -Unique)).Count -ne $incomingIds.Count) { throw 'New batch contains duplicate job IDs.' }
    foreach ($jobId in $incomingIds) { if ($existingIds -contains $jobId) { throw ('New batch job ID already exists in the active queue: ' + $jobId) } }
    $Queue.Jobs = @($existing) + @($incoming)
    return [pscustomobject]@{AddedCount=$incoming.Count;PreviousCount=$existing.Count;TotalCount=@($Queue.Jobs).Count;AddedJobIds=$incomingIds}
}

function Get-LocalAIStandaloneQueueJobsByStatus {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Queue,[Parameter(Mandatory=$true)][string]$Status)
    $matchedJobs = New-Object System.Collections.ArrayList
    foreach ($job in @($Queue.Jobs)) {
        if ($null -eq $job) { continue }
        $property = $job.PSObject.Properties['Status']
        if ($null -eq $property) { continue }
        $actual = ([string]$property.Value).Trim()
        if ([string]::Equals($actual,$Status.Trim(),[System.StringComparison]::OrdinalIgnoreCase)) { [void]$matchedJobs.Add($job) }
    }
    return $matchedJobs.ToArray()
}

function Get-LocalAIStandaloneQueueStatusSummary {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Queue)
    $counts = @{}
    foreach ($job in @($Queue.Jobs)) {
        if ($null -eq $job) { $key='[NULL JOB]' }
        else {
            $property = $job.PSObject.Properties['Status']
            if ($null -eq $property) { $key='[MISSING STATUS]' }
            else { $key=([string]$property.Value).Trim(); if ([string]::IsNullOrWhiteSpace($key)) { $key='[EMPTY STATUS]' } }
        }
        if (-not $counts.ContainsKey($key)) { $counts[$key]=0 }
        $counts[$key]++
    }
    if ($counts.Count -eq 0) { return '(empty)' }
    $parts = New-Object System.Collections.ArrayList
    foreach ($key in @($counts.Keys | Sort-Object)) { [void]$parts.Add(('{0}={1}' -f $key,$counts[$key])) }
    return ($parts -join '; ')
}

function Write-LocalAIJsonAtomically {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)]$InputObject,[int]$Depth=60)
    $fullPath = [System.IO.Path]::GetFullPath($Path)
    $directory = Split-Path -Parent $fullPath
    if (-not (Test-Path -LiteralPath $directory -PathType Container)) { New-Item -ItemType Directory -Path $directory -Force | Out-Null }
    $id = [Guid]::NewGuid().ToString('N')
    $temporary = $fullPath + '.' + $id + '.tmp'
    $backup = $fullPath + '.' + $id + '.bak'
    $rollbackBackup = $fullPath + '.' + $id + '.rollback.bak'
    $expectedHash = $null
    $replacementCompleted = $false
    try {
        $json = ConvertTo-Json -InputObject $InputObject -Depth $Depth
        $encoding = New-Object System.Text.UTF8Encoding($false)
        [System.IO.File]::WriteAllText($temporary,$json,$encoding)
        $expectedHash = (Get-FileHash -LiteralPath $temporary -Algorithm SHA256).Hash.ToLowerInvariant()
        if (Test-Path -LiteralPath $fullPath -PathType Leaf) {
            # .NET Framework / Windows PowerShell 5.1: use an actual backup path,
            # never a null destinationBackupFileName.
            [System.IO.File]::Replace($temporary,$fullPath,$backup)
        } else {
            [System.IO.File]::Move($temporary,$fullPath)
        }
        $actualHash = (Get-FileHash -LiteralPath $fullPath -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($actualHash -ne $expectedHash) { throw ('Atomic JSON replacement hash mismatch: ' + $fullPath) }
        $replacementCompleted = $true
        if (Test-Path -LiteralPath $backup -PathType Leaf) { Remove-Item -LiteralPath $backup -Force -ErrorAction SilentlyContinue }
    } catch {
        $problem = $_.Exception.Message
        # If replacement occurred but verification failed, restore the previous
        # file from its explicit backup. Preserve the backup if rollback fails.
        if ((Test-Path -LiteralPath $backup -PathType Leaf) -and -not $replacementCompleted) {
            try {
                if (Test-Path -LiteralPath $fullPath -PathType Leaf) { [System.IO.File]::Replace($backup,$fullPath,$rollbackBackup) }
                else { [System.IO.File]::Move($backup,$fullPath) }
                if (Test-Path -LiteralPath $rollbackBackup -PathType Leaf) { Remove-Item -LiteralPath $rollbackBackup -Force }
            } catch { throw ('Atomic JSON write failed: {0}; rollback failed: {1}; backup preserved: {2}' -f $problem,$_.Exception.Message,$backup) }
        }
        throw
    } finally {
        if (Test-Path -LiteralPath $temporary -PathType Leaf) { Remove-Item -LiteralPath $temporary -Force -ErrorAction SilentlyContinue }
        if ($replacementCompleted -and (Test-Path -LiteralPath $backup -PathType Leaf)) { Remove-Item -LiteralPath $backup -Force -ErrorAction SilentlyContinue }
    }
}

function Clear-LocalAIStandaloneQueueWithArchive {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Queue,[Parameter(Mandatory=$true)][string]$QueuePath,[Parameter(Mandatory=$true)][string]$ArchiveDirectory)
    if ($null -eq $Queue -or $null -eq $Queue.PSObject.Properties['Jobs']) { throw 'Standalone benchmark queue is missing its Jobs collection. No changes were made.' }
    $jobs = @($Queue.Jobs)
    if ($jobs.Count -eq 0) { return [pscustomobject]@{Status='Empty';ArchivedCount=0;ArchivePath=$null;Message='Queue is already empty.'} }
    $running = @(Get-LocalAIStandaloneQueueJobsByStatus -Queue $Queue -Status 'Running')
    if ($running.Count -gt 0) { throw ('Queue clearing is blocked while {0} job(s) are marked Running. No changes were made.' -f $running.Count) }
    $fullQueuePath = [System.IO.Path]::GetFullPath($QueuePath)
    if (-not (Test-Path -LiteralPath $fullQueuePath -PathType Leaf)) { throw 'Active queue file is missing. No changes were made.' }
    $diskQueue = Get-Content -LiteralPath $fullQueuePath -Raw -Encoding UTF8 | ConvertFrom-Json
    if ([string]$diskQueue.QueueId -ne [string]$Queue.QueueId) { throw 'Queue identity changed since review. Reopen Queue Review and try again; no changes were made.' }
    $diskJobs = @($diskQueue.Jobs)
    if ($diskJobs.Count -ne $jobs.Count) { throw 'Queue contents changed since review. Reopen Queue Review and try again; no changes were made.' }
    $memoryIds = @($jobs | ForEach-Object { [string]$_.JobId } | Sort-Object)
    $diskIds = @($diskJobs | ForEach-Object { [string]$_.JobId } | Sort-Object)
    if (($memoryIds -join '|') -ne ($diskIds -join '|')) { throw 'Queue job identities changed since review. Reopen Queue Review and try again; no changes were made.' }
    $diskRunning = @(Get-LocalAIStandaloneQueueJobsByStatus -Queue $diskQueue -Status 'Running')
    if ($diskRunning.Count -gt 0) { throw ('The on-disk queue now contains {0} Running job(s). No changes were made.' -f $diskRunning.Count) }
    $fullArchiveDirectory = [System.IO.Path]::GetFullPath($ArchiveDirectory)
    if (-not (Test-Path -LiteralPath $fullArchiveDirectory -PathType Container)) { New-Item -ItemType Directory -Path $fullArchiveDirectory -Force | Out-Null }
    $stamp = Get-Date -Format 'yyyyMMdd_HHmmss_fff'
    $archiveId = [Guid]::NewGuid().ToString('N')
    $archivePath = Join-Path $fullArchiveDirectory ('StandaloneBenchmarkQueue_{0}_{1}.json' -f $stamp,$archiveId.Substring(0,8))
    $archiveDocument = [pscustomobject]@{SchemaVersion=1;ArchiveId=$archiveId;ArchivedAt=(Get-Date).ToString('o');ArchiveReason='UserRequestedQueueClear';OriginalJobCount=$diskJobs.Count;QueueSnapshot=$diskQueue}
    Write-LocalAIJsonAtomically -Path $archivePath -InputObject $archiveDocument -Depth 60
    $archived = Get-Content -LiteralPath $archivePath -Raw -Encoding UTF8 | ConvertFrom-Json
    $archivedJobs = @($archived.QueueSnapshot.Jobs)
    if ([string]$archived.ArchiveId -ne $archiveId -or $archivedJobs.Count -ne $diskJobs.Count) { throw ('Queue archive verification failed. The active queue was not cleared. Archive retained at: ' + $archivePath) }
    $beforeIds = @($diskJobs | ForEach-Object { [string]$_.JobId } | Sort-Object)
    $afterIds = @($archivedJobs | ForEach-Object { [string]$_.JobId } | Sort-Object)
    if (($beforeIds -join '|') -ne ($afterIds -join '|')) { throw ('Queue archive job-identity verification failed. The active queue was not cleared. Archive retained at: ' + $archivePath) }
    $clearedQueue = $diskQueue | ConvertTo-Json -Depth 60 | ConvertFrom-Json
    $clearedQueue.Jobs = @()
    $clearedQueue.UpdatedAt = (Get-Date).ToString('o')
    Write-LocalAIJsonAtomically -Path $fullQueuePath -InputObject $clearedQueue -Depth 60
    $cleared = Get-Content -LiteralPath $fullQueuePath -Raw -Encoding UTF8 | ConvertFrom-Json
    if (@($cleared.Jobs).Count -ne 0 -or [string]$cleared.QueueId -ne [string]$Queue.QueueId) { throw ('Queue clear readback failed. The archive is preserved at: ' + $archivePath) }
    $Queue.Jobs = @()
    if ($null -eq $Queue.PSObject.Properties['UpdatedAt']) { $Queue | Add-Member -NotePropertyName UpdatedAt -NotePropertyValue (Get-Date).ToString('o') } else { $Queue.UpdatedAt = (Get-Date).ToString('o') }
    return [pscustomobject]@{Status='ArchivedAndCleared';ArchivedCount=$diskJobs.Count;ArchivePath=$archivePath;Message=('Archived and cleared all {0} queue job(s). Existing run logs were not changed.' -f $diskJobs.Count)}
}


function ConvertTo-LocalAIJsonCandidate {
    [CmdletBinding()]
    param([AllowEmptyString()][string]$Text='')
    $raw=$Text
    $normalized=$raw
    $format='AsReturned_NoOuterFence'
    $applied=$false
    $match=[regex]::Match($raw,'(?is)^\s*\x60{3}(?:json)?\s*\r?\n(.*?)\r?\n\x60{3}\s*$')
    if($match.Success){$normalized=$match.Groups[1].Value.Trim();$format='MarkdownFenceViolation_NormalizedSingleOuterFence';$applied=$true}
    return [pscustomobject]@{RawText=$raw;NormalizedText=$normalized;RawFormatStatus=$format;NormalizationApplied=$applied}
}
