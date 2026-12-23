[CmdletBinding()]
param(
    [string]$WorkspaceRoot = 'C:\LocalAI',
    [string]$Archive = ''
)
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($Archive)) {
    $Archive = Join-Path $WorkspaceRoot 'Downloads\Qwen35InferenceRuntimes\PolyStrata-v0.2.20-poly.16-bb3381bda362.zip.partial'
}
if (-not (Test-Path -LiteralPath $Archive -PathType Leaf)) {
    throw "Archive not found: $Archive"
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
$expected = [ordered]@{
    'START-HERE.bat' = 'ff9d44c58016430d2fb8512cdeef3a23df29f2ea'
    'terminal\setup.py' = 'e74a192bd31137c003978564eddf252124f6b98e'
    'docs\AMD_HIP.md' = '00151e5d4ffd3a088866edfda28679acd2114b9e'
    'docs\models\qwen4.md' = 'e81cf3c3f993453ef1e9c331ac101f17686d38df'
    'polystrata.py' = '0aae4f68437a912da6b9285395dda7b8bbc2e45f'
}
Write-Host "Archive: $Archive"
$item=Get-Item -LiteralPath $Archive
Write-Host ("Bytes: {0}" -f $item.Length)
Write-Host ("ZIP SHA-256: {0}" -f (Get-FileHash -LiteralPath $Archive -Algorithm SHA256).Hash.ToLowerInvariant())
$zip=[System.IO.Compression.ZipFile]::OpenRead($Archive)
try {
    $start=$null
    foreach($entry in $zip.Entries){ if ([string]$entry.FullName -match '(^|/)START-HERE\.bat$') {$start=$entry;break} }
    if($null -eq $start){ throw 'ZIP has no START-HERE.bat entry. The archive is incomplete or is not the requested source snapshot.' }
    $slash=$start.FullName.LastIndexOf('/')
    $prefix=if($slash -ge 0){$start.FullName.Substring(0,$slash+1)}else{''}
    Write-Host "Source prefix: $prefix"
    $all=$true
    foreach($rel in $expected.Keys){
        $entryName=$prefix+([string]$rel).Replace('\','/')
        $entry=$zip.GetEntry($entryName)
        if($null -eq $entry){ Write-Host "MISSING ZIP ENTRY: $entryName" -ForegroundColor Red; $all=$false; continue }
        $stream=$entry.Open();$memory=New-Object System.IO.MemoryStream
        try{$stream.CopyTo($memory);$bytes=$memory.ToArray()}finally{$memory.Dispose();$stream.Dispose()}
        $actual=Get-GitBlobSha1FromBytes -Bytes $bytes
        $ok=($actual -eq [string]$expected[$rel])
        $colour=if($ok){'Green'}else{'Red'}
        Write-Host ("{0}: {1} bytes; expected {2}; actual {3}; {4}" -f $rel,$bytes.Length,$expected[$rel],$actual,($(if($ok){'PASS'}else{'FAIL'}))) -ForegroundColor $colour
        if(-not $ok){$all=$false}
    }
    if($all){Write-Host 'RESULT: All pinned source files match. The downloaded archive is valid.' -ForegroundColor Green; exit 0}
    Write-Host 'RESULT: At least one source check failed. The archive has been left unchanged.' -ForegroundColor Red
    exit 1
} finally {$zip.Dispose()}
