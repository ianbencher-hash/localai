# LocalAI standalone benchmark utilities. Windows PowerShell 5.1 compatible.
# JSON sampler values are parsed as numeric values and are never interpreted using
# the machine's regional decimal separator.

function ConvertTo-LocalAIStandaloneSamplerNumber {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][object]$Value,
        [Parameter(Mandatory=$true)][ValidateSet('temperature','top_p','top_k','min_p','rep_pen','rep_pen_range','presence_penalty','frequency_penalty')][string]$FieldName
    )
    if ($null -eq $Value -or $Value -is [bool]) {
        throw ('Sampler field {0} must be a JSON number.' -f $FieldName)
    }
    $typeCode = [System.Type]::GetTypeCode($Value.GetType())
    $numericTypeCodes = @(
        [System.TypeCode]::SByte,[System.TypeCode]::Byte,
        [System.TypeCode]::Int16,[System.TypeCode]::UInt16,
        [System.TypeCode]::Int32,[System.TypeCode]::UInt32,
        [System.TypeCode]::Int64,[System.TypeCode]::UInt64,
        [System.TypeCode]::Single,[System.TypeCode]::Double,
        [System.TypeCode]::Decimal
    )
    if ($numericTypeCodes -notcontains $typeCode) {
        throw ('Sampler field {0} must be a JSON number, not {1}.' -f $FieldName,$Value.GetType().FullName)
    }
    $invariantText = [System.Convert]::ToString($Value,[System.Globalization.CultureInfo]::InvariantCulture)
    $number = [double]0
    $styles = [System.Globalization.NumberStyles]::Float
    $culture = [System.Globalization.CultureInfo]::InvariantCulture
    if (-not [double]::TryParse($invariantText,$styles,$culture,[ref]$number)) {
        throw ('Sampler field {0} is not a valid invariant numeric value.' -f $FieldName)
    }
    if ([double]::IsNaN($number) -or [double]::IsInfinity($number)) {
        throw ('Sampler field {0} must be finite.' -f $FieldName)
    }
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

function Write-LocalAIJsonAtomically {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [Parameter(Mandatory=$true)]$InputObject,
        [int]$Depth = 60
    )
    $fullPath = [System.IO.Path]::GetFullPath($Path)
    $directory = Split-Path -Parent $fullPath
    if (-not (Test-Path -LiteralPath $directory -PathType Container)) {
        New-Item -ItemType Directory -Path $directory -Force | Out-Null
    }
    $temporary = $fullPath + '.' + [Guid]::NewGuid().ToString('N') + '.tmp'
    try {
        $json = ConvertTo-Json -InputObject $InputObject -Depth $Depth
        [System.IO.File]::WriteAllText($temporary,$json,(New-Object System.Text.UTF8Encoding($false)))
        if (Test-Path -LiteralPath $fullPath -PathType Leaf) {
            [System.IO.File]::Replace($temporary,$fullPath,$null)
        } else {
            [System.IO.File]::Move($temporary,$fullPath)
        }
    } finally {
        if (Test-Path -LiteralPath $temporary -PathType Leaf) {
            Remove-Item -LiteralPath $temporary -Force -ErrorAction SilentlyContinue
        }
    }
}

function Clear-LocalAIStandaloneQueueWithArchive {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)]$Queue,
        [Parameter(Mandatory=$true)][string]$QueuePath,
        [Parameter(Mandatory=$true)][string]$ArchiveDirectory
    )
    if ($null -eq $Queue -or $null -eq $Queue.PSObject.Properties['Jobs']) {
        throw 'Standalone benchmark queue is missing its Jobs collection. No changes were made.'
    }
    $jobs = @($Queue.Jobs)
    if ($jobs.Count -eq 0) {
        return [pscustomobject]@{Status='Empty';ArchivedCount=0;ArchivePath=$null;Message='Queue is already empty.'}
    }
    $running = @($jobs | Where-Object { [string]$_.Status -eq 'Running' })
    if ($running.Count -gt 0) {
        throw ('Queue clearing is blocked while {0} job(s) are marked Running. No changes were made.' -f $running.Count)
    }
    $fullArchiveDirectory = [System.IO.Path]::GetFullPath($ArchiveDirectory)
    if (-not (Test-Path -LiteralPath $fullArchiveDirectory -PathType Container)) {
        New-Item -ItemType Directory -Path $fullArchiveDirectory -Force | Out-Null
    }
    $stamp = Get-Date -Format 'yyyyMMdd_HHmmss_fff'
    $archiveId = [Guid]::NewGuid().ToString('N')
    $archivePath = Join-Path $fullArchiveDirectory ('StandaloneBenchmarkQueue_{0}_{1}.json' -f $stamp,$archiveId.Substring(0,8))
    $archiveDocument = [pscustomobject]@{
        SchemaVersion=1
        ArchiveId=$archiveId
        ArchivedAt=(Get-Date).ToString('o')
        ArchiveReason='UserRequestedQueueClear'
        OriginalJobCount=$jobs.Count
        QueueSnapshot=$Queue
    }
    Write-LocalAIJsonAtomically -Path $archivePath -InputObject $archiveDocument -Depth 60
    $archived = Get-Content -LiteralPath $archivePath -Raw -Encoding UTF8 | ConvertFrom-Json
    $archivedJobs = @($archived.QueueSnapshot.Jobs)
    if ([string]$archived.ArchiveId -ne $archiveId -or $archivedJobs.Count -ne $jobs.Count) {
        throw ('Queue archive verification failed. The active queue was not cleared. Archive retained at: ' + $archivePath)
    }
    $beforeIds = @($jobs | ForEach-Object { [string]$_.JobId } | Sort-Object)
    $afterIds = @($archivedJobs | ForEach-Object { [string]$_.JobId } | Sort-Object)
    if (($beforeIds -join '|') -ne ($afterIds -join '|')) {
        throw ('Queue archive job-identity verification failed. The active queue was not cleared. Archive retained at: ' + $archivePath)
    }

    $Queue.Jobs = @()
    if ($null -eq $Queue.PSObject.Properties['UpdatedAt']) {
        $Queue | Add-Member -NotePropertyName UpdatedAt -NotePropertyValue (Get-Date).ToString('o')
    } else {
        $Queue.UpdatedAt = (Get-Date).ToString('o')
    }
    Write-LocalAIJsonAtomically -Path $QueuePath -InputObject $Queue -Depth 60
    $cleared = Get-Content -LiteralPath $QueuePath -Raw -Encoding UTF8 | ConvertFrom-Json
    if (@($cleared.Jobs).Count -ne 0) {
        throw ('Queue clear readback failed. The archive is preserved at: ' + $archivePath)
    }
    return [pscustomobject]@{
        Status='ArchivedAndCleared'
        ArchivedCount=$jobs.Count
        ArchivePath=$archivePath
        Message=('Archived and cleared all {0} queue job(s). Existing run logs were not changed.' -f $jobs.Count)
    }
}
