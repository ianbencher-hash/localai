[CmdletBinding()]
param(
    [string]$WorkspaceRoot = 'C:\LocalAI',
    [string]$Archive = ''
)
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$downloadRoot = Join-Path $WorkspaceRoot 'Downloads\Qwen35InferenceRuntimes'
$baseName = 'PolyStrata-v0.2.20-poly.16-bb3381bda362.zip'
if ([string]::IsNullOrWhiteSpace($Archive)) {
    $canonicalZip = Join-Path $downloadRoot $baseName
    $partial = $canonicalZip + '.partial'
    if (Test-Path -LiteralPath $canonicalZip -PathType Leaf) {
        $Archive = $canonicalZip
        Write-Host 'Archive discovery: selected promoted canonical ZIP.'
    } elseif (Test-Path -LiteralPath $partial -PathType Leaf) {
        $Archive = $partial
        Write-Host 'Archive discovery: selected resumable partial ZIP.'
    } else {
        $preserved = @(Get-ChildItem -LiteralPath $downloadRoot -Filter ($baseName + '.preexisting-*') -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending)
        if ($preserved.Count -gt 0) {
            $Archive = $preserved[0].FullName
            Write-Host 'Archive discovery: canonical ZIP and partial were absent; selected newest preserved ZIP copy.'
        } else {
            Write-Host 'No PolyStrata archive candidate was found.' -ForegroundColor Red
            Write-Host ("Checked: {0}" -f $canonicalZip)
            Write-Host ("Checked: {0}" -f $partial)
            exit 2
        }
    }
}
if (-not (Test-Path -LiteralPath $Archive -PathType Leaf)) {
    Write-Host ("Archive not found: {0}" -f $Archive) -ForegroundColor Red
    exit 2
}
Add-Type -AssemblyName System.IO.Compression -ErrorAction Stop
Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction Stop
function Get-GitBlobSha1FromBytes {
    param([byte[]]$Bytes)
    $header = [System.Text.Encoding]::ASCII.GetBytes(('blob {0}' -f $Bytes.Length))
    $memory = New-Object System.IO.MemoryStream
    $sha = [System.Security.Cryptography.SHA1]::Create()
    try {
        $memory.Write($header,0,$header.Length)
        $memory.WriteByte(0)
        $memory.Write($Bytes,0,$Bytes.Length)
        return ([BitConverter]::ToString($sha.ComputeHash($memory.ToArray()))).Replace('-','').ToLowerInvariant()
    } finally { $sha.Dispose(); $memory.Dispose() }
}
function Convert-CrlfToLfBytes {
    param([byte[]]$Bytes)
    $memory = New-Object System.IO.MemoryStream
    try {
        for ($i = 0; $i -lt $Bytes.Length; $i++) {
            if ($Bytes[$i] -eq 13 -and ($i + 1) -lt $Bytes.Length -and $Bytes[$i + 1] -eq 10) {
                $memory.WriteByte(10)
                $i++
            } else { $memory.WriteByte($Bytes[$i]) }
        }
        return ,$memory.ToArray()
    } finally { $memory.Dispose() }
}
$expected = [ordered]@{
    'START-HERE.bat' = 'ff9d44c58016430d2fb8512cdeef3a23df29f2ea'
    'terminal\setup.py' = 'e74a192bd31137c003978564eddf252124f6b98e'
    'docs\AMD_HIP.md' = '00151e5d4ffd3a088866edfda28679acd2114b9e'
    'docs\models\qwen4.md' = 'e81cf3c3f993453ef1e9c331ac101f17686d38df'
    'polystrata.py' = '0aae4f68437a912da6b9285395dda7b8bbc2e45f'
}
Write-Host ("Archive: {0}" -f $Archive)
$item = Get-Item -LiteralPath $Archive
Write-Host ("Bytes: {0}" -f $item.Length)
Write-Host ("ZIP SHA-256: {0}" -f (Get-FileHash -LiteralPath $Archive -Algorithm SHA256).Hash.ToLowerInvariant())
$zip = $null
$all = $true
try {
    $zip = [System.IO.Compression.ZipFile]::OpenRead($Archive)
    $start = $null
    foreach ($entry in $zip.Entries) {
        if ([string]$entry.FullName -match '(^|/)START-HERE\.bat$') { $start = $entry; break }
    }
    if ($null -eq $start) {
        Write-Host 'ZIP has no START-HERE.bat entry. Archive is incomplete or not the requested source snapshot.' -ForegroundColor Red
        exit 1
    }
    $slash = $start.FullName.LastIndexOf('/')
    $prefix = if ($slash -ge 0) { $start.FullName.Substring(0,$slash + 1) } else { '' }
    Write-Host ("Source prefix: {0}" -f $prefix)
    foreach ($relative in $expected.Keys) {
        $entryName = $prefix + ([string]$relative).Replace('\','/')
        $entry = $zip.GetEntry($entryName)
        if ($null -eq $entry) {
            Write-Host ("MISSING ZIP ENTRY: {0}" -f $entryName) -ForegroundColor Red
            $all = $false
            continue
        }
        $stream = $entry.Open()
        $memory = New-Object System.IO.MemoryStream
        try { $stream.CopyTo($memory); $bytes = $memory.ToArray() }
        finally { $memory.Dispose(); $stream.Dispose() }
        $raw = Get-GitBlobSha1FromBytes -Bytes $bytes
        $normalizedBytes = Convert-CrlfToLfBytes -Bytes $bytes
        $actual = Get-GitBlobSha1FromBytes -Bytes $normalizedBytes
        if ($actual -eq [string]$expected[$relative]) {
            if ($raw -eq [string]$expected[$relative]) {
                Write-Host ("{0}: {1} bytes; exact Git blob {2}; PASS" -f $relative,$bytes.Length,$raw) -ForegroundColor Green
            } else {
                Write-Host ("{0}: {1} raw bytes; {2} normalised bytes; normalised Git blob {3}; raw Git blob {4}; PASS (CRLF only)" -f $relative,$bytes.Length,$normalizedBytes.Length,$actual,$raw) -ForegroundColor Green
            }
        } else {
            Write-Host ("{0}: expected {1}; normalised actual {2}; raw actual {3}; FAIL" -f $relative,$expected[$relative],$actual,$raw) -ForegroundColor Red
            $all = $false
        }
    }
} catch {
    Write-Host ("ZIP read/verification error: {0}" -f $_.Exception.Message) -ForegroundColor Red
    exit 1
} finally {
    if ($null -ne $zip) { $zip.Dispose() }
}
if ($all) {
    Write-Host 'RESULT: All five pinned source files match. The archive was read only and left unchanged.' -ForegroundColor Green
    exit 0
}
Write-Host 'RESULT: One or more pinned source checks failed. The archive was left unchanged.' -ForegroundColor Red
exit 1
