# LocalAI RAG Library Preparation Engine v0.6.1
# Windows PowerShell 5.1 compatible. Read-only source handling; derived output only under RagRoot\_LocalAI.
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

function Get-LAIRagJson {
    param([Parameter(Mandatory=$true)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw ('Required JSON file not found: {0}' -f $Path) }
    try { return (Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json) }
    catch { throw ('Invalid JSON in {0}: {1}' -f $Path,$_.Exception.Message) }
}
function Test-LAIRagPathInside {
    param([Parameter(Mandatory=$true)][string]$Parent,[Parameter(Mandatory=$true)][string]$Candidate)
    $parentFull=[System.IO.Path]::GetFullPath($Parent).TrimEnd([char[]]@('\','/'))
    $candidateFull=[System.IO.Path]::GetFullPath($Candidate)
    if ([string]::Equals($candidateFull,$parentFull,[System.StringComparison]::OrdinalIgnoreCase)) { return $true }
    $separator=[System.IO.Path]::DirectorySeparatorChar
    $parentPrefix=$parentFull+$separator
    return $candidateFull.StartsWith($parentPrefix,[System.StringComparison]::OrdinalIgnoreCase)
}
function Resolve-LAIRagSelectionPath {
    param([Parameter(Mandatory=$true)][string]$Selection,[Parameter(Mandatory=$true)]$Source)
    $clean=$Selection.Trim()
    if ($clean.Length -ge 2) {
        if (($clean.StartsWith('"') -and $clean.EndsWith('"')) -or ($clean.StartsWith("'") -and $clean.EndsWith("'"))) {
            $clean=$clean.Substring(1,$clean.Length-2).Trim()
        }
    }
    $clean=[Environment]::ExpandEnvironmentVariables($clean)
    if ([string]::IsNullOrWhiteSpace($clean)) { throw 'No file or folder path was entered.' }
    try {
        if ([System.IO.Path]::IsPathRooted($clean)) { return [System.IO.Path]::GetFullPath($clean) }
        return [System.IO.Path]::GetFullPath((Join-Path $Source.Path $clean))
    } catch {
        throw ('The entered path could not be interpreted. Paste either a full Windows path or a path relative to the selected source folder. Details: {0}' -f $_.Exception.Message)
    }
}
function Get-LAIRagSha256Text {
    param([string]$Text)
    $bytes=[System.Text.Encoding]::UTF8.GetBytes($Text)
    $sha=[System.Security.Cryptography.SHA256]::Create()
    try { $hash=$sha.ComputeHash($bytes); return ([System.BitConverter]::ToString($hash).Replace('-','').ToLowerInvariant()) }
    finally { $sha.Dispose() }
}
function Write-LAIRagJsonAtomic {
    param([string]$Path,[object]$Value)
    $parent=Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $parent -PathType Container)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
    $temp=$Path+'.tmp'
    $json=ConvertTo-Json -InputObject $Value -Depth 30
    Set-Content -LiteralPath $temp -Value $json -Encoding UTF8
    Move-Item -LiteralPath $temp -Destination $Path -Force
}
function Write-LAIRagLog {
    param([string]$WorkspaceRoot,[string]$Message)
    $logDir=Join-Path $WorkspaceRoot 'Logs\RAG'
    if (-not (Test-Path -LiteralPath $logDir -PathType Container)) { New-Item -ItemType Directory -Path $logDir -Force | Out-Null }
    Add-Content -LiteralPath (Join-Path $logDir 'library-preparation.log') -Encoding UTF8 -Value ('{0} | {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'),$Message)
}
function Get-LAIRagContext {
    param([string]$WorkspaceRoot)
    $launcher=Get-LAIRagJson -Path (Join-Path $WorkspaceRoot 'Config\Launcher.json')
    $cfg=Get-LAIRagJson -Path (Join-Path $WorkspaceRoot 'Config\RAG\RAGConfig.json')
    $registryPath=Join-Path $WorkspaceRoot ([string]$cfg.SourceRegistry)
    $registry=Get-LAIRagJson -Path $registryPath
    $ragRoot=[System.IO.Path]::GetFullPath([string]$launcher.RagRoot)
    if (-not (Test-Path -LiteralPath $ragRoot -PathType Container)) { throw ('Configured RagRoot does not exist: {0}' -f $ragRoot) }
    $working=Join-Path $ragRoot ([string]$cfg.WorkingFolderName)
    foreach ($folder in @('Inventory','Documents','Chunks','Logs')) {
        $p=Join-Path $working $folder
        if (-not (Test-Path -LiteralPath $p -PathType Container)) { New-Item -ItemType Directory -Path $p -Force | Out-Null }
    }
    $sources=@()
    foreach ($source in @($registry.Sources)) {
        if ($source.Enabled -ne $true) { continue }
        if ($source.ReadOnly -ne $true) { throw ('Source {0} is not marked ReadOnly. This module only accepts read-only sources.' -f $source.Id) }
        $path=[System.IO.Path]::GetFullPath((Join-Path $ragRoot ([string]$source.Path)))
        if (-not (Test-LAIRagPathInside -Parent $ragRoot -Candidate $path)) { throw ('Source path escapes configured RagRoot: {0}' -f $source.Path) }
        if (-not (Test-Path -LiteralPath $path -PathType Container)) { Write-LAIRagLog -WorkspaceRoot $WorkspaceRoot -Message ('Source path missing: '+$path); continue }
        $sources += [pscustomobject]@{Id=[string]$source.Id;Name=[string]$source.Name;Path=$path;RelativePath=[string]$source.Path;ReadOnly=$true}
    }
    if (@($sources).Count -eq 0) { throw 'No enabled source folders were found. Check Config\RAG\SourceRegistry.json and Config\Launcher.json.' }
    return [pscustomobject]@{WorkspaceRoot=$WorkspaceRoot;RagRoot=$ragRoot;WorkingRoot=$working;Config=$cfg;Sources=@($sources)}
}
function Get-LAIRagFileClass {
    param([string]$Extension,$Config)
    $ext=$Extension.ToLowerInvariant()
    if (@($Config.Ingestion.SupportedTextExtensions) -contains $ext) { return 'SupportedText' }
    if ($Config.Ingestion.DeferredExtensions.PSObject.Properties.Name -contains $ext) { return 'DeferredAdapter' }
    return 'Unsupported'
}
function Get-LAIRagInventory {
    param($Context)
    $rows=New-Object System.Collections.Generic.List[object]
    $errors=New-Object System.Collections.Generic.List[string]
    foreach ($source in @($Context.Sources)) {
        Write-Host ('Scanning: {0}' -f $source.Path) -ForegroundColor Cyan
        try {
            $scanErrors=@()
            Get-ChildItem -LiteralPath $source.Path -File -Recurse -Force -ErrorAction SilentlyContinue -ErrorVariable +scanErrors | ForEach-Object {
                $file=$_
                $class=Get-LAIRagFileClass -Extension $file.Extension -Config $Context.Config
                $relative=$file.FullName.Substring($source.Path.TrimEnd('\').Length).TrimStart('\')
                $rows.Add([pscustomobject]@{
                    SourceId=$source.Id;SourceName=$source.Name;RelativePath=$relative;FullPath=$file.FullName
                    Extension=$file.Extension.ToLowerInvariant();Bytes=[int64]$file.Length
                    LastWriteUtc=$file.LastWriteTimeUtc.ToString('o');Class=$class
                    Status=$(if ($class -eq 'SupportedText') {'ReadyForTextIngestion'} elseif ($class -eq 'DeferredAdapter') {'RequiresFormatAdapter'} else {'Unsupported'})
                    Reason=$(if ($class -eq 'DeferredAdapter') {[string]$Context.Config.Ingestion.DeferredExtensions.PSObject.Properties[$file.Extension.ToLowerInvariant()].Value} elseif ($class -eq 'Unsupported') {'No ingestion adapter registered.'} else {''})
                })
            }
            foreach ($scanError in @($scanErrors)) { $errors.Add(('{0}: {1}' -f $source.Path,$scanError.Exception.Message)) }
        } catch { $errors.Add(('{0}: {1}' -f $source.Path,$_.Exception.Message)) }
    }
    $items=@($rows.ToArray())
    $stamp=Get-Date -Format 'yyyyMMdd_HHmmss'
    $record=[pscustomobject]@{SchemaVersion=1;GeneratedAtUtc=[DateTime]::UtcNow.ToString('o');RagRoot=$Context.RagRoot;SourceFolders=@($Context.Sources | ForEach-Object {$_.RelativePath});TotalFiles=$items.Count;SupportedTextFiles=@($items | Where-Object {$_.Class -eq 'SupportedText'}).Count;DeferredFiles=@($items | Where-Object {$_.Class -eq 'DeferredAdapter'}).Count;UnsupportedFiles=@($items | Where-Object {$_.Class -eq 'Unsupported'}).Count;TotalBytes=[int64](($items | Measure-Object -Property Bytes -Sum).Sum);Errors=@($errors);Files=$items}
    $inventoryJson=Join-Path $Context.WorkingRoot 'Inventory\source_inventory.json'
    $inventoryCsv=Join-Path $Context.WorkingRoot 'Inventory\source_inventory.csv'
    Write-LAIRagJsonAtomic -Path $inventoryJson -Value $record
    if ($items.Count -gt 0) { $items | Export-Csv -LiteralPath $inventoryCsv -NoTypeInformation -Encoding UTF8 }
    else { 'SourceId,SourceName,RelativePath,FullPath,Extension,Bytes,LastWriteUtc,Class,Status,Reason' | Set-Content -LiteralPath $inventoryCsv -Encoding UTF8 }
    Write-LAIRagLog -WorkspaceRoot $Context.WorkspaceRoot -Message ('Inventory scanned: {0} files; {1} supported; {2} deferred; {3} unsupported.' -f $items.Count,$record.SupportedTextFiles,$record.DeferredFiles,$record.UnsupportedFiles)
    return $record
}
function Convert-LAIRagLine {
    param([string]$Line,[string]$Extension)
    $v=$Line
    if ($Extension -in @('.srt','.vtt')) {
        if ($v -match '^\s*\d+\s*$' -or $v -match '^\s*(WEBVTT|NOTE)\b' -or $v -match '^\s*\d{2}:\d{2}(:\d{2})?[\.,]\d{3}\s+-->') { return '' }
    }
    if ($Extension -in @('.html','.htm')) {
        $v=[regex]::Replace($v,'(?is)<(script|style)\b[^>]*>.*?</\1>',' ')
        $v=[regex]::Replace($v,'<[^>]+>',' ')
        $v=[System.Net.WebUtility]::HtmlDecode($v)
    }
    return $v.TrimEnd()
}
function Write-LAIRagChunk {
    param([System.IO.StreamWriter]$Writer,[string]$DocumentId,[int]$ChunkNumber,[long]$StartChar,[string]$Text)
    $clean=$Text.Trim()
    if ([string]::IsNullOrWhiteSpace($clean)) { return $false }
    $record=[ordered]@{ChunkId=('{0}-{1:D7}' -f $DocumentId,$ChunkNumber);DocumentId=$DocumentId;ChunkIndex=$ChunkNumber;StartChar=$StartChar;EndChar=($StartChar+$clean.Length);CharacterCount=$clean.Length;Text=$clean}
    $Writer.WriteLine((ConvertTo-Json -InputObject $record -Compress -Depth 8))
    return $true
}
function Invoke-LAIRagIngestFile {
    param($Context,$Source,[System.IO.FileInfo]$File,[hashtable]$ExistingDocuments)
    $relative=$File.FullName.Substring($Source.Path.TrimEnd('\').Length).TrimStart('\')
    $fingerprint=('{0}|{1}|{2}' -f $relative,$File.Length,$File.LastWriteTimeUtc.Ticks)
    $documentId=Get-LAIRagSha256Text -Text ($Source.Id+'|'+$relative.ToLowerInvariant())
    $chunkPath=Join-Path $Context.WorkingRoot ('Chunks\'+$documentId+'.jsonl')
    $tempChunkPath=$chunkPath+'.tmp'
    if ($Context.Config.Ingestion.SkipUnchangedFiles -and $ExistingDocuments.ContainsKey($documentId)) {
        $old=$ExistingDocuments[$documentId]
        if ([string]$old.Fingerprint -eq $fingerprint -and (Test-Path -LiteralPath $chunkPath -PathType Leaf)) { return [pscustomobject]@{Status='SkippedUnchanged';Document=$old} }
    }
    $target=[int]$Context.Config.Chunker.TargetCharacters
    $overlap=[int]$Context.Config.Chunker.OverlapCharacters
    if ($target -lt 1000 -or $overlap -lt 0 -or $overlap -ge ($target/2)) { throw 'Invalid chunk settings. TargetCharacters must be >=1000; overlap must be less than half the target.' }
    $chunkDir=Split-Path -Parent $chunkPath
    if (-not (Test-Path -LiteralPath $chunkDir -PathType Container)) { New-Item -ItemType Directory -Path $chunkDir -Force | Out-Null }
    $writer=$null; $reader=$null
    $chunkCount=0; $windowStart=[long]0; $totalChars=[long]0; $buffer=New-Object System.Text.StringBuilder
    try {
        $utf8=New-Object System.Text.UTF8Encoding($false)
        $writer=New-Object System.IO.StreamWriter($tempChunkPath,$false,$utf8)
        $reader=New-Object System.IO.StreamReader($File.FullName,$true)
        while (($line=$reader.ReadLine()) -ne $null) {
            $text=Convert-LAIRagLine -Line $line -Extension $File.Extension.ToLowerInvariant()
            if ([string]::IsNullOrWhiteSpace($text)) { continue }
            [void]$buffer.Append($text).Append("`n")
            $totalChars += ($text.Length+1)
            while ($buffer.Length -ge $target) {
                $cut=$target
                $current=$buffer.ToString(0,$target)
                $lastBreak=$current.LastIndexOf("`n")
                if ($lastBreak -ge [int]($target*0.60)) { $cut=$lastBreak+1 }
                $part=$buffer.ToString(0,$cut)
                $chunkCount++
                [void](Write-LAIRagChunk -Writer $writer -DocumentId $documentId -ChunkNumber $chunkCount -StartChar $windowStart -Text $part)
                $advance=[Math]::Max(1,($cut-$overlap))
                $windowStart += $advance
                $remaining=$buffer.ToString().Substring($advance)
                [void]$buffer.Clear()
                [void]$buffer.Append($remaining)
            }
        }
        if ($buffer.Length -gt 0 -and -not [string]::IsNullOrWhiteSpace($buffer.ToString())) {
            $chunkCount++
            [void](Write-LAIRagChunk -Writer $writer -DocumentId $documentId -ChunkNumber $chunkCount -StartChar $windowStart -Text $buffer.ToString())
        }
        $writer.Flush()
    } catch {
        if ($writer) { $writer.Dispose(); $writer=$null }
        if (Test-Path -LiteralPath $tempChunkPath) { Remove-Item -LiteralPath $tempChunkPath -Force -ErrorAction SilentlyContinue }
        throw
    } finally {
        if ($reader) { $reader.Dispose() }
        if ($writer) { $writer.Dispose() }
    }
    if ($chunkCount -eq 0) { if (Test-Path -LiteralPath $tempChunkPath) { Remove-Item -LiteralPath $tempChunkPath -Force }; throw ('No extractable text remained after format cleanup: {0}' -f $File.FullName) }
    if (-not (Test-Path -LiteralPath $tempChunkPath -PathType Leaf)) { throw ('Temporary chunk output was not created for {0}.' -f $File.FullName) }
    Move-Item -LiteralPath $tempChunkPath -Destination $chunkPath -Force
    $doc=[pscustomobject]@{
        DocumentId=$documentId;SourceId=$Source.Id;SourceName=$Source.Name;SourceRelativePath=($Source.RelativePath+'\'+$relative).TrimStart('\')
        FileName=$File.Name;Extension=$File.Extension.ToLowerInvariant();Bytes=[int64]$File.Length;LastWriteUtc=$File.LastWriteTimeUtc.ToString('o')
        Fingerprint=$fingerprint;IndexedAtUtc=[DateTime]::UtcNow.ToString('o');ChunkCount=$chunkCount;ChunkFile=('Chunks\'+$documentId+'.jsonl')
        ChunkerVersion=[string]$Context.Config.Chunker.Version;TargetCharacters=$target;OverlapCharacters=$overlap;ContentProcessing='Plain text extraction; no OCR; HTML tags removed; SRT/VTT timestamps skipped.'
        FileSha256=$null;Language='Undetermined';EmbeddingStatus='NotGenerated';RetrievalStatus='NotIndexed'
    }
    return [pscustomobject]@{Status='Ingested';Document=$doc;TotalCharacters=$totalChars}
}
function Invoke-LAIRagIngestSelection {
    param($Context,[string]$Selection,[string]$SourceId='')
    if ([string]::IsNullOrWhiteSpace($SourceId)) { $source=$Context.Sources[0] }
    else {
        $sourceMatches=@($Context.Sources | Where-Object { $_.Id -eq $SourceId } | Select-Object -First 1)
        if ($sourceMatches.Count -eq 0) { throw ('Configured RAG source not found: {0}' -f $SourceId) }
        $source=$sourceMatches[0]
    }
    $candidate=Resolve-LAIRagSelectionPath -Selection $Selection -Source $source
    if (-not (Test-LAIRagPathInside -Parent $source.Path -Candidate $candidate)) {
        throw ('Selected path is outside the configured read-only source folder. Allowed source root: {0}' -f $source.Path)
    }
    if (-not (Test-Path -LiteralPath $candidate)) { throw ('Selected path not found: {0}' -f $candidate) }
    if (Test-Path -LiteralPath $candidate -PathType Leaf) { $files=@(Get-Item -LiteralPath $candidate) }
    elseif (Test-Path -LiteralPath $candidate -PathType Container) { $files=@(Get-ChildItem -LiteralPath $candidate -File -Recurse -ErrorAction SilentlyContinue) }
    else { throw 'Selected path is neither a file nor a directory.' }
    $ready=@($files | Where-Object { (Get-LAIRagFileClass -Extension $_.Extension -Config $Context.Config) -eq 'SupportedText' })
    $deferred=@($files | Where-Object { (Get-LAIRagFileClass -Extension $_.Extension -Config $Context.Config) -eq 'DeferredAdapter' })
    $bytes=[int64](($ready | Measure-Object -Property Length -Sum).Sum)
    Write-Host ''
    Write-Host ('Selection: {0}' -f $candidate)
    Write-Host ('Files found: {0}; supported text files: {1}; deferred formats: {2}' -f $files.Count,$ready.Count,$deferred.Count)
    Write-Host ('Supported source size: {0:N2} GB' -f ($bytes/1GB))
    if ($deferred.Count -gt 0) { Write-Host 'Note: .json, PDFs and other deferred formats will not be modified or ingested.' -ForegroundColor Yellow }
    if ($ready.Count -eq 0) { Write-Host 'No supported text files in this selection.' -ForegroundColor Yellow; return }
    if ($bytes -gt 1GB -or $ready.Count -gt 50) { Write-Host 'This is a large ingestion selection. Consider starting with a small test folder.' -ForegroundColor Yellow }
    $confirm=Read-Host 'Ingest supported files into the separate LocalAI working area? (y/N)'
    if ($confirm -notmatch '^(?i)y(es)?$') { Write-Host 'Cancelled. No source files were changed.' -ForegroundColor Yellow; return }
    $manifestPath=Join-Path $Context.WorkingRoot 'Documents\documents.json'
    $existing=@{}
    if (Test-Path -LiteralPath $manifestPath -PathType Leaf) {
        $oldDb=Get-LAIRagJson -Path $manifestPath
        foreach ($d in @($oldDb.Documents)) { if ($d.DocumentId) { $existing[[string]$d.DocumentId]=$d } }
    }
    $results=New-Object System.Collections.Generic.List[object]
    $counter=0
    foreach ($file in $ready) {
        $counter++
        Write-Progress -Activity 'Preparing RAG library documents' -Status ('{0}/{1}: {2}' -f $counter,$ready.Count,$file.Name) -PercentComplete ([int](100*$counter/$ready.Count))
        $sourceForFile=$source
        if (-not $file.FullName.StartsWith($source.Path.TrimEnd('\')+'\',[System.StringComparison]::OrdinalIgnoreCase)) { continue }
        try {
            $r=Invoke-LAIRagIngestFile -Context $Context -Source $sourceForFile -File $file -ExistingDocuments $existing
            $existing[[string]$r.Document.DocumentId]=$r.Document
            $results.Add([pscustomobject]@{File=$file.FullName;Status=$r.Status;Chunks=$r.Document.ChunkCount})
            Write-LAIRagLog -WorkspaceRoot $Context.WorkspaceRoot -Message ('{0}: {1}; chunks={2}' -f $r.Status,$file.FullName,$r.Document.ChunkCount)
        } catch {
            $results.Add([pscustomobject]@{File=$file.FullName;Status='Failed';Chunks=0;Error=$_.Exception.Message})
            Write-LAIRagLog -WorkspaceRoot $Context.WorkspaceRoot -Message ('FAILED: {0}; {1}' -f $file.FullName,$_.Exception.Message)
        }
    }
    Write-Progress -Activity 'Preparing RAG library documents' -Completed
    $docs=@($existing.Values | Sort-Object SourceRelativePath)
    $db=[pscustomobject]@{SchemaVersion=1;UpdatedAtUtc=[DateTime]::UtcNow.ToString('o');RagRoot=$Context.RagRoot;DocumentCount=$docs.Count;ChunkCount=[int](($docs | Measure-Object -Property ChunkCount -Sum).Sum);Documents=$docs}
    Write-LAIRagJsonAtomic -Path $manifestPath -Value $db
    $summary=[pscustomobject]@{CompletedAtUtc=[DateTime]::UtcNow.ToString('o');SelectedFiles=$files.Count;SupportedFiles=$ready.Count;Ingested=@($results | Where-Object {$_.Status -eq 'Ingested'}).Count;SkippedUnchanged=@($results | Where-Object {$_.Status -eq 'SkippedUnchanged'}).Count;Failed=@($results | Where-Object {$_.Status -eq 'Failed'}).Count;ChunkCountAdded=[int](($results | Measure-Object -Property Chunks -Sum).Sum);Results=@($results.ToArray())}
    $runName='ingestion_'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'.json'
    Write-LAIRagJsonAtomic -Path (Join-Path $Context.WorkingRoot ('Logs\'+$runName)) -Value $summary
    Write-Host ''
    Write-Host ('Ingested: {0}; unchanged: {1}; failed: {2}' -f $summary.Ingested,$summary.SkippedUnchanged,$summary.Failed) -ForegroundColor Cyan
    Write-Host ('Document manifest: {0}' -f $manifestPath) -ForegroundColor DarkGray
    return $summary
}
function Reset-LAIRagWorkingDataAndRescan {
    param([Parameter(Mandatory=$true)]$Context)
    $workingRoot=[System.IO.Path]::GetFullPath([string]$Context.WorkingRoot)
    if ([string]::Equals($workingRoot.TrimEnd([char[]]@('\','/')),([System.IO.Path]::GetFullPath([string]$Context.RagRoot)).TrimEnd([char[]]@('\','/')),[System.StringComparison]::OrdinalIgnoreCase)) {
        throw ('Configured working folder is RagRoot itself; refusing to reset it: {0}' -f $workingRoot)
    }
    if (-not (Test-LAIRagPathInside -Parent $Context.RagRoot -Candidate $workingRoot)) {
        throw ('Configured working folder is outside RagRoot; refusing to reset it: {0}' -f $workingRoot)
    }
    if ($workingRoot -match '^[A-Za-z]:\\?$' -or $workingRoot -eq [System.IO.Path]::GetPathRoot($workingRoot)) {
        throw ('Refusing to reset a drive root: {0}' -f $workingRoot)
    }
    Write-Host ''
    Write-Host 'RESET AND RESCAN' -ForegroundColor Yellow
    Write-Host 'This resets only LocalAI-generated preparation data.' -ForegroundColor Yellow
    $sourcePaths=(@($Context.Sources | ForEach-Object { $_.Path }) -join '; ')
    Write-Host ('Source files will remain untouched: {0}' -f $sourcePaths)
    Write-Host ('Current generated data: {0}' -f $workingRoot)
    Write-Host 'Existing inventory, prepared-document manifests, chunks and logs will be moved into a timestamped backup.'
    Write-Host 'A fresh inventory will then be generated from the configured source folders.'
    Write-Host ''
    $confirmation=Read-Host 'Type RESET to continue'
    if ($confirmation -cne 'RESET') {
        Write-Host 'Reset cancelled. Existing generated data was not changed.' -ForegroundColor Yellow
        return [pscustomobject]@{Status='Cancelled';BackupPath=$null;Inventory=$null}
    }
    $dataRoot=Split-Path -Parent $workingRoot
    $backupParent=Join-Path $dataRoot 'Backups'
    $stamp=Get-Date -Format 'yyyyMMdd_HHmmss_fff'
    $backupPath=Join-Path $backupParent ('LibraryPrep_'+$stamp)
    if (-not (Test-Path -LiteralPath $backupParent -PathType Container)) {
        New-Item -ItemType Directory -Path $backupParent -Force | Out-Null
    }
    if (Test-Path -LiteralPath $workingRoot -PathType Container) {
        Move-Item -LiteralPath $workingRoot -Destination $backupPath -ErrorAction Stop
        Write-LAIRagLog -WorkspaceRoot $Context.WorkspaceRoot -Message ('Reset backup created: '+$backupPath)
    }
    $freshContext=Get-LAIRagContext -WorkspaceRoot $Context.WorkspaceRoot
    $inventory=Get-LAIRagInventory -Context $freshContext
    Write-Host ''
    Write-Host ('Fresh inventory created. Files: {0}; text-ready: {1}; deferred: {2}; unsupported: {3}' -f $inventory.TotalFiles,$inventory.SupportedTextFiles,$inventory.DeferredFiles,$inventory.UnsupportedFiles) -ForegroundColor Green
    if (Test-Path -LiteralPath $backupPath -PathType Container) { Write-Host ('Previous generated data backup: {0}' -f $backupPath) -ForegroundColor DarkGray }
    return [pscustomobject]@{Status='ResetAndRescanned';BackupPath=$backupPath;Inventory=$inventory}
}

function Show-LAIRagStatus {
    param($Context)
    $invPath=Join-Path $Context.WorkingRoot 'Inventory\source_inventory.json'
    $docPath=Join-Path $Context.WorkingRoot 'Documents\documents.json'
    Write-Host '' -ForegroundColor Cyan
    Write-Host ('Source root:  {0}' -f $Context.Sources[0].Path)
    Write-Host ('Working data: {0}' -f $Context.WorkingRoot)
    if (Test-Path -LiteralPath $invPath -PathType Leaf) {
        $inv=Get-LAIRagJson -Path $invPath
        Write-Host ('Last scan: {0}; files: {1}; text-ready: {2}; deferred: {3}; unsupported: {4}' -f $inv.GeneratedAtUtc,$inv.TotalFiles,$inv.SupportedTextFiles,$inv.DeferredFiles,$inv.UnsupportedFiles)
    } else { Write-Host 'Source inventory: not scanned yet.' }
    if (Test-Path -LiteralPath $docPath -PathType Leaf) {
        $db=Get-LAIRagJson -Path $docPath
        Write-Host ('Prepared documents: {0}; prepared chunks: {1}; embedding vectors: not generated' -f $db.DocumentCount,$db.ChunkCount)
    } else { Write-Host 'Prepared documents: none yet.' }
    Write-Host 'Embedding backend: not activated in this release.' -ForegroundColor Yellow
}
