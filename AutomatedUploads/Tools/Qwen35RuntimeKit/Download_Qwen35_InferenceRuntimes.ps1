[CmdletBinding()]
param(
    [string]$WorkspaceRoot = '',
    [switch]$Qwen36Only,
    [switch]$LlamaCppB13689Only,
    [switch]$LlamaCppB13515Only,
    [switch]$RustingStrata189Only,
    [switch]$SkipLlamaCppNext,
    [switch]$SkipPolyStrataSource
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

function Resolve-WorkspaceRoot {
    param([string]$Candidate)
    if (-not [string]::IsNullOrWhiteSpace($Candidate) -and (Test-Path -LiteralPath (Join-Path $Candidate 'Config\Launcher.json') -PathType Leaf)) {
        return [System.IO.Path]::GetFullPath($Candidate)
    }
    $p = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..'))
    if (Test-Path -LiteralPath (Join-Path $p 'Config\Launcher.json') -PathType Leaf) { return $p }
    throw 'Could not locate LocalAI workspace from this script. Pass -WorkspaceRoot explicitly.'
}
function Get-Sha256 {
    param([string]$Path)
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}
function Get-GitBlobSha1 {
    <#
      Verify extracted PolyStrata text files using the same CRLF-to-LF rule as
      the ZIP-entry verifier. Only CRLF pairs are normalised; all other bytes
      (including BOMs, whitespace and encoding markers) remain significant.
    #>
    param([string]$Path)
    $bytes = [System.IO.File]::ReadAllBytes($Path)
    $normalisedBytes = Convert-CrlfToLfBytes -Bytes $bytes
    $header = [System.Text.Encoding]::ASCII.GetBytes(('blob {0}' -f $normalisedBytes.Length) + [char]0)
    $payload = New-Object byte[] ($header.Length + $normalisedBytes.Length)
    [Array]::Copy($header,0,$payload,0,$header.Length)
    [Array]::Copy($normalisedBytes,0,$payload,$header.Length,$normalisedBytes.Length)
    $sha = [System.Security.Cryptography.SHA1]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash($payload))).Replace('-','').ToLowerInvariant() }
    finally { $sha.Dispose() }
}
function Get-GitBlobSha1Raw {
    param([string]$Path)
    $bytes = [System.IO.File]::ReadAllBytes($Path)
    $header = [System.Text.Encoding]::ASCII.GetBytes(('blob {0}' -f $bytes.Length) + [char]0)
    $payload = New-Object byte[] ($header.Length + $bytes.Length)
    [Array]::Copy($header,0,$payload,0,$header.Length)
    [Array]::Copy($bytes,0,$payload,$header.Length,$bytes.Length)
    $sha = [System.Security.Cryptography.SHA1]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash($payload))).Replace('-','').ToLowerInvariant() }
    finally { $sha.Dispose() }
}
function Write-LogLine {
    param([string]$Message)
    $line = '{0}  {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message
    Add-Content -LiteralPath $script:LogFile -Value $line -Encoding UTF8
    Write-Host $Message
}
function Download-FileResumable {
    param(
        [Parameter(Mandatory=$true)][string]$Url,
        [Parameter(Mandatory=$true)][string]$Destination,
        [Parameter(Mandatory=$true)][string]$ExpectedSha256,
        [Parameter(Mandatory=$true)][Int64]$ExpectedBytes,
        [Parameter(Mandatory=$true)][string]$Label
    )
    $directory = Split-Path -Parent $Destination
    if (-not (Test-Path -LiteralPath $directory -PathType Container)) { New-Item -ItemType Directory -Path $directory -Force | Out-Null }
    if (Test-Path -LiteralPath $Destination -PathType Leaf) {
        $existing = Get-Item -LiteralPath $Destination
        if ($existing.Length -eq $ExpectedBytes -and (Get-Sha256 $Destination) -eq $ExpectedSha256.ToLowerInvariant()) {
            Write-LogLine ("Already installed and SHA-256 verified: {0}" -f $Label)
            return $Destination
        }
        $quarantine = $Destination + '.preexisting-' + (Get-Date -Format 'yyyyMMdd_HHmmss')
        Move-Item -LiteralPath $Destination -Destination $quarantine
        Write-LogLine ("Preserved non-matching existing file at: {0}" -f $quarantine)
    }
    $partial = $Destination + '.partial'
    if (Test-Path -LiteralPath $partial -PathType Leaf) {
        $partialLength = (Get-Item -LiteralPath $partial).Length
        if ($partialLength -eq $ExpectedBytes) {
            $partialHash = Get-Sha256 $partial
            if ($partialHash -eq $ExpectedSha256.ToLowerInvariant()) {
                Move-Item -LiteralPath $partial -Destination $Destination
                Write-LogLine ("Recovered a complete, already verified partial download: {0}" -f $Label)
                return $Destination
            }
            $badPartial = $partial + '.sha256-failed-' + (Get-Date -Format 'yyyyMMdd_HHmmss')
            Move-Item -LiteralPath $partial -Destination $badPartial
            Write-LogLine ("Preserved a complete partial with a SHA-256 mismatch: {0}" -f $badPartial)
        } elseif ($partialLength -gt $ExpectedBytes) {
            $badPartial = $partial + '.size-failed-' + (Get-Date -Format 'yyyyMMdd_HHmmss')
            Move-Item -LiteralPath $partial -Destination $badPartial
            Write-LogLine ("Preserved an oversized partial download: {0}" -f $badPartial)
        }
    }
    Write-LogLine ("Downloading {0}; resumable file: {1}" -f $Label, $partial)
    $curl = Get-Command 'curl.exe' -ErrorAction SilentlyContinue
    if (-not $curl) { throw 'curl.exe was not found. Windows 10/11 normally includes it; install a current Windows build or add curl.exe to PATH.' }
    $curlArgs = @('--location','--fail','--show-error','--retry','4','--retry-delay','3','--continue-at','-','--output',$partial,$Url)
    & $curl.Source @curlArgs
    if ($LASTEXITCODE -ne 0) {
        # curl can return HTTP 416 when a previous attempt completed the file but was interrupted before promotion.
        if ((Test-Path -LiteralPath $partial -PathType Leaf) -and (Get-Item -LiteralPath $partial).Length -eq $ExpectedBytes -and (Get-Sha256 $partial) -eq $ExpectedSha256.ToLowerInvariant()) {
            Move-Item -LiteralPath $partial -Destination $Destination
            Write-LogLine ("Recovered a complete, verified partial after curl exit {0}: {1}" -f $LASTEXITCODE,$Label)
            return $Destination
        }
        throw ("curl.exe failed for {0} (exit {1}). The .partial file was retained for resume." -f $Label,$LASTEXITCODE)
    }
    if (-not (Test-Path -LiteralPath $partial -PathType Leaf)) { throw ("Download did not create a file for {0}." -f $Label) }
    $length = (Get-Item -LiteralPath $partial).Length
    if ($length -ne $ExpectedBytes) {
        $bad = $partial + '.size-failed-' + (Get-Date -Format 'yyyyMMdd_HHmmss')
        Move-Item -LiteralPath $partial -Destination $bad
        throw ("Size mismatch for {0}: expected {1}, received {2}. File preserved as {3}." -f $Label,$ExpectedBytes,$length,$bad)
    }
    $hash = Get-Sha256 $partial
    if ($hash -ne $ExpectedSha256.ToLowerInvariant()) {
        $bad = $partial + '.sha256-failed-' + (Get-Date -Format 'yyyyMMdd_HHmmss')
        Move-Item -LiteralPath $partial -Destination $bad
        throw ("SHA-256 mismatch for {0}: expected {1}, received {2}. File preserved as {3}." -f $Label,$ExpectedSha256,$hash,$bad)
    }
    Move-Item -LiteralPath $partial -Destination $Destination
    Write-LogLine ("Verified {0}: {1} bytes, SHA-256 {2}" -f $Label,$length,$hash)
    return $Destination
}
function Install-ZipRuntime {
    param([string]$Archive,[string]$Destination,[string]$Version,[string]$Label,[string[]]$RequiredFiles)
    if (Test-Path -LiteralPath $Destination -PathType Container) {
        $marker = Join-Path $Destination 'localai-runtime-install.json'
        if (Test-Path -LiteralPath $marker -PathType Leaf) {
            try {
                $m = Get-Content -LiteralPath $marker -Raw -Encoding UTF8 | ConvertFrom-Json
                if ([string]$m.Version -eq $Version) {
                    $complete = $true
                    foreach ($required in $RequiredFiles) {
                        $leaf = Split-Path -Leaf $required
                        $found = Get-ChildItem -LiteralPath $Destination -Filter $leaf -File -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
                        if (-not $found) { $complete = $false }
                    }
                    if ($complete) { Write-LogLine ("Runtime already installed: {0} {1}" -f $Label,$Version); return }
                }
            } catch { }
        }
        $preserved = $Destination + '.preexisting-' + (Get-Date -Format 'yyyyMMdd_HHmmss')
        Move-Item -LiteralPath $Destination -Destination $preserved
        Write-LogLine ("Preserved existing runtime directory: {0}" -f $preserved)
    }
    $temp = $Destination + '.extracting-' + [Guid]::NewGuid().ToString('N')
    try {
        New-Item -ItemType Directory -Path $temp -Force | Out-Null
        Expand-Archive -LiteralPath $Archive -DestinationPath $temp -Force
        $foundRoot = $temp
        foreach ($required in $RequiredFiles) {
            $found = Get-ChildItem -LiteralPath $temp -Filter (Split-Path -Leaf $required) -File -Recurse | Select-Object -First 1
            if (-not $found) { throw ("{0} archive is missing expected file: {1}" -f $Label,$required) }
            $foundRoot = $found.Directory.FullName
            break
        }
        # Flatten the release's single top-level folder, if present.
        $children = @(Get-ChildItem -LiteralPath $temp -Force)
        if ($children.Count -eq 1 -and $children[0].PSIsContainer) { $sourceRoot = $children[0].FullName } else { $sourceRoot = $temp }
        New-Item -ItemType Directory -Path $Destination -Force | Out-Null
        foreach ($item in Get-ChildItem -LiteralPath $sourceRoot -Force) {
            Move-Item -LiteralPath $item.FullName -Destination $Destination
        }
        foreach ($required in $RequiredFiles) {
            if (-not (Test-Path -LiteralPath (Join-Path $Destination $required) -PathType Leaf)) {
                $leaf = Split-Path -Leaf $required
                $match = Get-ChildItem -LiteralPath $Destination -Filter $leaf -File -Recurse | Select-Object -First 1
                if (-not $match) { throw ("Extracted {0} is missing required executable: {1}" -f $Label,$required) }
            }
        }
        $manifest = [pscustomobject]@{Product=$Label;Version=$Version;InstalledAt=(Get-Date).ToString('o');Archive=(Split-Path -Leaf $Archive);ArchiveSha256=(Get-Sha256 $Archive);Source='Official GitHub release'}
        $manifest | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $Destination 'localai-runtime-install.json') -Encoding UTF8
        Write-LogLine ("Installed {0} {1} into {2}" -f $Label,$Version,$Destination)
    } finally {
        if (Test-Path -LiteralPath $temp -PathType Container) { Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue }
    }
}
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
    } finally {
        $sha.Dispose()
        $memory.Dispose()
    }
}
function Convert-CrlfToLfBytes {
    <#
      Git stores text blobs with LF line endings. Some ZIP creation/download paths
      materialise Windows text files with CRLF. Normalise only CRLF pairs; do not
      alter any other byte, encoding marker, whitespace or file content.
    #>
    param([byte[]]$Bytes)
    $memory = New-Object System.IO.MemoryStream
    try {
        for ($i = 0; $i -lt $Bytes.Length; $i++) {
            if ($Bytes[$i] -eq 13 -and ($i + 1) -lt $Bytes.Length -and $Bytes[$i + 1] -eq 10) {
                $memory.WriteByte(10)
                $i++
            } else {
                $memory.WriteByte($Bytes[$i])
            }
        }
        return ,$memory.ToArray()
    } finally {
        $memory.Dispose()
    }
}
function Test-PolyStrataSourceArchive {
    [CmdletBinding()]
    param([string]$Archive,[hashtable]$ExpectedFiles)
    if (-not (Test-Path -LiteralPath $Archive -PathType Leaf)) {
        Write-LogLine ("PolyStrata verification: archive not found: {0}" -f $Archive)
        return $false
    }
    $zip = $null
    try {
        # Read ZIP entries directly. Expand-Archive was previously used here, but it
        # concealed the reason for a failed check and needlessly extracted the full tree.
        Add-Type -AssemblyName System.IO.Compression -ErrorAction Stop
        Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction Stop
        $zip = [System.IO.Compression.ZipFile]::OpenRead($Archive)
        $startEntry = $null
        foreach ($entry in $zip.Entries) {
            if ([string]$entry.FullName -match '(^|/)START-HERE\.bat$') { $startEntry = $entry; break }
        }
        if ($null -eq $startEntry) {
            Write-LogLine 'PolyStrata verification failed: ZIP has no START-HERE.bat entry.'
            return $false
        }
        $slash = ([string]$startEntry.FullName).LastIndexOf('/')
        $prefix = if ($slash -ge 0) { ([string]$startEntry.FullName).Substring(0,$slash + 1) } else { '' }
        Write-LogLine ("PolyStrata ZIP opened; root prefix: {0}" -f $prefix)
        foreach ($relative in $ExpectedFiles.Keys) {
            $entryName = $prefix + ([string]$relative).Replace('\','/')
            $entry = $zip.GetEntry($entryName)
            if ($null -eq $entry) {
                Write-LogLine ("PolyStrata verification failed: missing ZIP entry '{0}' (resolved from '{1}')." -f $entryName,$relative)
                return $false
            }
            $input = $entry.Open()
            $memory = New-Object System.IO.MemoryStream
            try {
                $input.CopyTo($memory)
                $bytes = $memory.ToArray()
            } finally {
                $memory.Dispose()
                $input.Dispose()
            }
            $rawBlob = Get-GitBlobSha1FromBytes -Bytes $bytes
            $normalizedBytes = Convert-CrlfToLfBytes -Bytes $bytes
            $actual = Get-GitBlobSha1FromBytes -Bytes $normalizedBytes
            $expected = [string]$ExpectedFiles[$relative]
            if ($actual -ne $expected) {
                Write-LogLine ("PolyStrata Git-blob mismatch: {0}; raw-bytes={1}; normalized-bytes={2}; expected={3}; normalized-actual={4}; raw-actual={5}" -f $relative,$bytes.Length,$normalizedBytes.Length,$expected,$actual,$rawBlob)
                return $false
            }
            if ($rawBlob -eq $expected) {
                Write-LogLine ("PolyStrata source verified: {0} ({1} bytes; exact Git blob {2})" -f $relative,$bytes.Length,$rawBlob)
            } else {
                Write-LogLine ("PolyStrata source verified: {0} ({1} raw bytes; {2} bytes after CRLF-to-LF normalisation; normalised Git blob {3}; raw Git blob {4})" -f $relative,$bytes.Length,$normalizedBytes.Length,$actual,$rawBlob)
            }
        }
        return $true
    } catch {
        Write-LogLine ("PolyStrata ZIP verification error: {0}" -f $_.Exception.Message)
        return $false
    } finally {
        if ($null -ne $zip) { $zip.Dispose() }
    }
}
$WorkspaceRoot = Resolve-WorkspaceRoot $WorkspaceRoot
if (-not [Environment]::Is64BitOperatingSystem) { throw 'These runtime packages target Windows x64 only.' }
$runtimeRoot = Join-Path $WorkspaceRoot 'Applications\Other'
$downloadRoot = Join-Path $WorkspaceRoot 'Downloads\Qwen35InferenceRuntimes'
$logRoot = Join-Path $WorkspaceRoot 'Logs\Downloads'
foreach ($path in @($runtimeRoot,$downloadRoot,$logRoot)) { if (-not (Test-Path -LiteralPath $path -PathType Container)) { New-Item -ItemType Directory -Path $path -Force | Out-Null } }
$script:LogFile = Join-Path $logRoot ('qwen35-runtime-download-{0}.log' -f (Get-Date -Format 'yyyyMMdd_HHmmss'))
try { Start-Transcript -Path ($script:LogFile + '.transcript.txt') -Force | Out-Null } catch { }

$downloadManifest = New-Object System.Collections.ArrayList
try {
    $selectedModes = @([bool]$Qwen36Only,[bool]$LlamaCppB13689Only,[bool]$LlamaCppB13515Only,[bool]$RustingStrata189Only)
    if (@($selectedModes | Where-Object { $_ }).Count -gt 1) { throw 'Choose one isolated downloader mode only.' }
    if ($RustingStrata189Only) {
        Write-Host 'Pinned RustingStrata v1.8.9 Windows x64 only. Existing v1.8.8 is preserved.' -ForegroundColor Cyan
        $rusting189 = [pscustomobject]@{
            Version='1.8.9'
            Url='https://github.com/RustingStudio/RustingStrata/releases/download/v1.8.9/rustingstrata-windows-x86_64.exe'
            Bytes=40129024
            Sha256='a5947afc4747dee51e3dd86ab2dfbcb212ec3aba84a6e8c799a03814d6ae38a6'
            Destination=(Join-Path $runtimeRoot 'RustingStrata\v1.8.9\rustingstrata.exe')
        }
        $null = Download-FileResumable -Url $rusting189.Url -Destination $rusting189.Destination -ExpectedSha256 $rusting189.Sha256 -ExpectedBytes $rusting189.Bytes -Label 'RustingStrata v1.8.9 Windows x64'
        [void]$downloadManifest.Add([pscustomobject]@{Product='RustingStrata';Version='1.8.9';Backend='Vulkan';Path=(Split-Path -Parent $rusting189.Destination);Sha256=$rusting189.Sha256;Role='Preferred Qwen-family runtime candidate; target preflight required; v1.8.8 remains untouched'})
        $manifestPath = Join-Path $runtimeRoot 'Qwen35RuntimeDownloads.json'
        $result = [pscustomobject]@{SchemaVersion=1;CreatedAt=(Get-Date).ToString('o');WorkspaceRoot=$WorkspaceRoot;Runtimes=@($downloadManifest.ToArray());ModelWeightsDownloaded=$false;RagFilesModified=$false;Notes=@('This isolated mode downloads only the official RustingStrata v1.8.9 Windows x64 executable. The v1.8.8 baseline is not modified or removed.','No llama.cpp, PolyStrata, model weights, Qwen4 PLE, KoboldCpp, Open WebUI or E:\\RAG files are changed.','SHA-256 and exact byte length are checked before the executable is accepted. Target Vulkan and model preflight must still pass before inference.') }
        $result | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $manifestPath -Encoding UTF8
        Write-LogLine ('RustingStrata v1.8.9 downloaded and SHA-256 verified: ' + $rusting189.Destination)
        Write-LogLine ('Manifest: ' + $manifestPath)
        return
    }
    if ($LlamaCppB13515Only) {
        Write-Host 'Pinned llama.cpp b13515 historical Vulkan baseline only.' -ForegroundColor Cyan
        $llama13515 = [pscustomobject]@{Version='b13515';Url='https://github.com/ggml-org/llama.cpp/releases/download/b13515/llama-b13515-bin-win-vulkan-x64.zip';Bytes=31044975;Sha256='89b93b9db7e98e1f4d91530cfb7f9ffcbc3119a7a7c4f8ef984eb9127564effa';Destination=(Join-Path $downloadRoot 'llama-b13515-win-vulkan-x64.zip');Install=(Join-Path $runtimeRoot 'llama.cpp\b13515-vulkan')}
        $file = Download-FileResumable -Url $llama13515.Url -Destination $llama13515.Destination -ExpectedSha256 $llama13515.Sha256 -ExpectedBytes $llama13515.Bytes -Label 'llama.cpp b13515 Windows x64 Vulkan'
        Install-ZipRuntime -Archive $file -Destination $llama13515.Install -Version 'b13515' -Label 'llama.cpp Vulkan x64' -RequiredFiles @('llama-bench.exe')
        [void]$downloadManifest.Add([pscustomobject]@{Product='llama.cpp';Version='b13515';Backend='Vulkan';Path=$llama13515.Install;Sha256=$llama13515.Sha256;Role='Pinned historical baseline'})
        $manifestPath = Join-Path $runtimeRoot 'Qwen35RuntimeDownloads.json'
        $result = [pscustomobject]@{SchemaVersion=1;CreatedAt=(Get-Date).ToString('o');WorkspaceRoot=$WorkspaceRoot;Runtimes=@($downloadManifest.ToArray());ModelWeightsDownloaded=$false;RagFilesModified=$false;Notes=@('This mode downloads only llama.cpp b13515 Windows Vulkan x64. No RustingStrata, later llama.cpp releases, PolyStrata, model weights or E:\RAG files are changed.')}
        $result | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $manifestPath -Encoding UTF8
        Write-LogLine ('llama.cpp b13515 installed and SHA-256 verified: ' + $llama13515.Install)
        Write-LogLine ('Manifest: ' + $manifestPath)
        return
    }
    if ($LlamaCppB13689Only) {
        Write-Host 'Optional llama.cpp b13689 Vulkan pre-release comparison only.' -ForegroundColor Cyan
        Write-Host 'This release is not being selected as an AMD/Qwen-specific improvement.' -ForegroundColor Yellow
        $llama13689 = [pscustomobject]@{Version='b13689';Url='https://github.com/ggml-org/llama.cpp/releases/download/b13689/llama-b13689-bin-win-vulkan-x64.zip';Bytes=31168276;Sha256='3511cbf8e60bcaa85bc11d5ad52ac5f1524992f76ff96f260975c1d8215c00f5';Destination=(Join-Path $downloadRoot 'llama-b13689-win-vulkan-x64.zip');Install=(Join-Path $runtimeRoot 'llama.cpp\b13689-vulkan')}
        $file = Download-FileResumable -Url $llama13689.Url -Destination $llama13689.Destination -ExpectedSha256 $llama13689.Sha256 -ExpectedBytes $llama13689.Bytes -Label 'llama.cpp b13689 Windows x64 Vulkan (optional pre-release comparison)'
        Install-ZipRuntime -Archive $file -Destination $llama13689.Install -Version 'b13689' -Label 'llama.cpp Vulkan x64' -RequiredFiles @('llama-bench.exe')
        [void]$downloadManifest.Add([pscustomobject]@{Product='llama.cpp';Version='b13689';Backend='Vulkan';Path=$llama13689.Install;Sha256=$llama13689.Sha256;Role='Optional latest b-series pre-release comparison; no AMD/Qwen-specific improvement claimed'})
        $manifestPath = Join-Path $runtimeRoot 'Qwen35RuntimeDownloads.json'
        $result = [pscustomobject]@{SchemaVersion=1;CreatedAt=(Get-Date).ToString('o');WorkspaceRoot=$WorkspaceRoot;Runtimes=@($downloadManifest.ToArray());ModelWeightsDownloaded=$false;RagFilesModified=$false;Notes=@('b13689 is an optional b-series pre-release published 2026-12-24. Its listed release change is not a Qwen/AMD-specific optimization.','This mode downloads only llama.cpp b13689 Windows Vulkan x64. No RustingStrata, older llama.cpp releases, PolyStrata, model weights or E:\RAG files are changed.')}
        $result | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $manifestPath -Encoding UTF8
        Write-LogLine ('llama.cpp b13689 installed and SHA-256 verified: ' + $llama13689.Install)
        Write-LogLine ('Manifest: ' + $manifestPath)
        return
    }
    Write-Host 'Qwen 35B inference runtime downloader v0.1.4' -ForegroundColor Cyan
    Write-Host ('LocalAI workspace: {0}' -f $WorkspaceRoot)
    Write-Host 'No model weights are downloaded. No files in E:\RAG are moved or modified.' -ForegroundColor DarkGray
    Write-Host 'Each package is checked against the official release SHA-256 before extraction.' -ForegroundColor DarkGray

    if (-not $Qwen36Only) {
        # llama.cpp b13515 is retained as the historical Vulkan baseline from the earlier kit.
        $llama13515 = [pscustomobject]@{Version='b13515';Url='https://github.com/ggml-org/llama.cpp/releases/download/b13515/llama-b13515-bin-win-vulkan-x64.zip';Bytes=31044975;Sha256='89b93b9db7e98e1f4d91530cfb7f9ffcbc3119a7a7c4f8ef984eb9127564effa';Destination=(Join-Path $downloadRoot 'llama-b13515-win-vulkan-x64.zip');Install=(Join-Path $runtimeRoot 'llama.cpp\b13515-vulkan')}
        $file = Download-FileResumable -Url $llama13515.Url -Destination $llama13515.Destination -ExpectedSha256 $llama13515.Sha256 -ExpectedBytes $llama13515.Bytes -Label 'llama.cpp b13515 Windows x64 Vulkan'
        Install-ZipRuntime -Archive $file -Destination $llama13515.Install -Version 'b13515' -Label 'llama.cpp Vulkan x64' -RequiredFiles @('llama-bench.exe')
        [void]$downloadManifest.Add([pscustomobject]@{Product='llama.cpp';Version='b13515';Backend='Vulkan';Path=$llama13515.Install;Sha256=$llama13515.Sha256;Role='Pinned historical baseline'})

        if (-not $SkipLlamaCppNext) {
        $llama13604 = [pscustomobject]@{Version='b13604';Url='https://github.com/ggml-org/llama.cpp/releases/download/b13604/llama-b13604-bin-win-vulkan-x64.zip';Bytes=31132407;Sha256='9abf9b95fa803fb9f8a716b9460283511e4ac590310b72685f8b80932af94e27';Destination=(Join-Path $downloadRoot 'llama-b13604-win-vulkan-x64.zip');Install=(Join-Path $runtimeRoot 'llama.cpp\b13604-vulkan')}
        $file = Download-FileResumable -Url $llama13604.Url -Destination $llama13604.Destination -ExpectedSha256 $llama13604.Sha256 -ExpectedBytes $llama13604.Bytes -Label 'llama.cpp b13604 Windows x64 Vulkan (newer pre-release comparison)'
        Install-ZipRuntime -Archive $file -Destination $llama13604.Install -Version 'b13604' -Label 'llama.cpp Vulkan x64' -RequiredFiles @('llama-bench.exe')
        [void]$downloadManifest.Add([pscustomobject]@{Product='llama.cpp';Version='b13604';Backend='Vulkan';Path=$llama13604.Install;Sha256=$llama13604.Sha256;Role='Newer pre-release comparison; not a replacement for b13515'})
        }
    }

    $rusting = [pscustomobject]@{Version='1.8.8';Url='https://github.com/RustingStudio/RustingStrata/releases/download/v1.8.8/rustingstrata-windows-x86_64.exe';Bytes=38588928;Sha256='7f9540076886255edeb8fc82a15295bb688ce1fd23b2cc4015673e353f1d4e5a';Destination=(Join-Path $runtimeRoot 'RustingStrata\v1.8.8\rustingstrata.exe')}
    $null = Download-FileResumable -Url $rusting.Url -Destination $rusting.Destination -ExpectedSha256 $rusting.Sha256 -ExpectedBytes $rusting.Bytes -Label 'RustingStrata v1.8.8 Windows x64'
    [void]$downloadManifest.Add([pscustomobject]@{Product='RustingStrata';Version='1.8.8';Backend='Vulkan (AMD unvalidated on gfx1032)';Path=(Split-Path -Parent $rusting.Destination);Sha256=$rusting.Sha256;Role='Qwen3.6 candidate; run hardware preflight before inference'})

    if (-not $Qwen36Only -and -not $SkipPolyStrataSource) {
        # Pin the source snapshot to the peeled immutable commit behind v0.2.20-poly.16.
        # GitHub does not publish a SHA-256 for source archives; we verify the commit-specific contents and record the ZIP hash.
        $polyTag = 'v0.2.20-poly.16'
        $polyCommit = 'bb3381bda362cfac82dd15ae5ff791f95672f9ce'
        $polyUrl = 'https://codeload.github.com/simplexai-labs/PolyStrata/zip/' + $polyCommit
        $polyZip = Join-Path $downloadRoot ('PolyStrata-' + $polyTag + '-' + $polyCommit.Substring(0,12) + '.zip')
        $partial = $polyZip + '.partial'
        $polyCritical = @{
            'START-HERE.bat'='ff9d44c58016430d2fb8512cdeef3a23df29f2ea'
            'terminal\setup.py'='e74a192bd31137c003978564eddf252124f6b98e'
            'docs\AMD_HIP.md'='00151e5d4ffd3a088866edfda28679acd2114b9e'
            'docs\models\qwen4.md'='e81cf3c3f993453ef1e9c331ac101f17686d38df'
            'polystrata.py'='0aae4f68437a912da6b9285395dda7b8bbc2e45f'
        }
        $archiveReady = $false
        if (Test-Path -LiteralPath $polyZip -PathType Leaf) {
            if (Test-PolyStrataSourceArchive -Archive $polyZip -ExpectedFiles $polyCritical) {
                $archiveReady = $true
                Write-LogLine 'Existing promoted PolyStrata ZIP passed commit-pinned verification; no download required.'
            } else {
                $badZip = $polyZip + '.verification-failed-' + (Get-Date -Format 'yyyyMMdd_HHmmss')
                Move-Item -LiteralPath $polyZip -Destination $badZip
                Write-LogLine ("Preserved an existing PolyStrata ZIP that failed verification: {0}" -f $badZip)
            }
        }
        if (-not $archiveReady) {
            if ((Test-Path -LiteralPath $partial -PathType Leaf) -and (Test-PolyStrataSourceArchive -Archive $partial -ExpectedFiles $polyCritical)) {
                Move-Item -LiteralPath $partial -Destination $polyZip
                $archiveReady = $true
                Write-LogLine 'Recovered a complete PolyStrata source archive from the resumable partial file after verifying its pinned source files.'
            }
        }
        if (-not $archiveReady) {
            Write-LogLine ("Downloading PolyStrata source snapshot {0} (commit-pinned; GitHub publishes no source-archive checksum)." -f $polyTag)
            $curl = Get-Command 'curl.exe' -ErrorAction SilentlyContinue
            if (-not $curl) { throw 'curl.exe was not found; cannot download PolyStrata source snapshot.' }
            & $curl.Source '--location' '--fail' '--show-error' '--retry' '4' '--retry-delay' '3' '--continue-at' '-' '--output' $partial $polyUrl
            if ($LASTEXITCODE -ne 0) {
                if (-not (Test-PolyStrataSourceArchive -Archive $partial -ExpectedFiles $polyCritical)) { throw ("PolyStrata source download failed (exit {0}); partial retained for resume." -f $LASTEXITCODE) }
                Write-LogLine 'curl returned non-zero after transfer, but the complete PolyStrata archive passed pinned source-file verification.'
            }
            if (-not (Test-PolyStrataSourceArchive -Archive $partial -ExpectedFiles $polyCritical)) { throw 'PolyStrata source archive failed commit-pinned content verification; partial retained.' }
            Move-Item -LiteralPath $partial -Destination $polyZip
            Write-LogLine 'Promoted fully verified PolyStrata partial archive to its canonical ZIP filename.'
        }
        $polyDestination = Join-Path $runtimeRoot ('PolyStrata\' + $polyTag)
        if (Test-Path -LiteralPath $polyDestination -PathType Container) {
            $marker = Join-Path $polyDestination 'localai-polystrata-source.json'
            $same = $false
            if (Test-Path -LiteralPath $marker -PathType Leaf) {
                try {
                    $pm = Get-Content -LiteralPath $marker -Raw -Encoding UTF8 | ConvertFrom-Json
                    $same = ([string]$pm.Commit -eq $polyCommit)
                    if ($same) {
                        foreach ($relative in $polyCritical.Keys) {
                            $criticalPath = Join-Path $polyDestination $relative
                            if (-not (Test-Path -LiteralPath $criticalPath -PathType Leaf) -or (Get-GitBlobSha1 $criticalPath) -ne [string]$polyCritical[$relative]) { $same = $false; break }
                        }
                    }
                } catch { $same = $false }
            }
            if (-not $same) {
                $preserved = $polyDestination + '.preexisting-' + (Get-Date -Format 'yyyyMMdd_HHmmss')
                Move-Item -LiteralPath $polyDestination -Destination $preserved
                Write-LogLine ("Preserved existing PolyStrata directory: {0}" -f $preserved)
            }
        }
        if (-not (Test-Path -LiteralPath $polyDestination -PathType Container)) {
            $temp = $polyDestination + '.extracting-' + [Guid]::NewGuid().ToString('N')
            try {
                New-Item -ItemType Directory -Path $temp -Force | Out-Null
                Expand-Archive -LiteralPath $polyZip -DestinationPath $temp -Force
                $start = Get-ChildItem -LiteralPath $temp -Filter 'START-HERE.bat' -File -Recurse | Select-Object -First 1
                if (-not $start) { throw 'Pinned PolyStrata source archive is missing START-HERE.bat.' }
                $sourceRoot = $start.Directory.FullName
                if (-not (Test-Path -LiteralPath (Join-Path $sourceRoot 'terminal\setup.py') -PathType Leaf)) { throw 'Pinned PolyStrata source archive is missing terminal\setup.py.' }
                New-Item -ItemType Directory -Path (Split-Path -Parent $polyDestination) -Force | Out-Null
                Move-Item -LiteralPath $sourceRoot -Destination $polyDestination
            } finally {
                if (Test-Path -LiteralPath $temp -PathType Container) { Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue }
            }
        }
        foreach ($relative in $polyCritical.Keys) {
            $criticalPath = Join-Path $polyDestination $relative
            if (-not (Test-Path -LiteralPath $criticalPath -PathType Leaf)) { throw ('PolyStrata source file is missing after extraction: ' + $relative) }
            $actual = Get-GitBlobSha1 $criticalPath
            $rawActual = Get-GitBlobSha1Raw $criticalPath
            if ($actual -ne [string]$polyCritical[$relative]) {
                throw ('PolyStrata extracted source Git-blob verification failed for {0}; expected {1}, normalized actual {2}, raw actual {3}. Only CRLF-to-LF normalization is allowed. The source folder was preserved for inspection.' -f $relative,$polyCritical[$relative],$actual,$rawActual)
            }
            if ($rawActual -eq [string]$polyCritical[$relative]) {
                Write-LogLine ("PolyStrata extracted source verified: {0} (exact Git blob {1})" -f $relative,$actual)
            } else {
                Write-LogLine ("PolyStrata extracted source verified: {0} (CRLF-only line-ending difference; normalized Git blob {1}; raw Git blob {2})" -f $relative,$actual,$rawActual)
            }
        }
        $sourceMarker = [pscustomobject]@{Product='PolyStrata';Version=$polyTag;Commit=$polyCommit;SourceUrl=$polyUrl;ArchiveSha256=(Get-Sha256 $polyZip);InstalledAt=(Get-Date).ToString('o');ChecksumNote='Immutable commit URL; critical source files are verified against Git blob SHA-1 after CRLF-to-LF normalization only. Raw ZIP SHA-256 is recorded. GitHub did not publish a source-archive SHA-256.'}
        $sourceMarker | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $polyDestination 'localai-polystrata-source.json') -Encoding UTF8
        [void]$downloadManifest.Add([pscustomobject]@{Product='PolyStrata';Version=$polyTag;Commit=$polyCommit;Backend='Windows AMD HIP source build required for strata-poly; gfx1032 is an unvalidated target';Path=$polyDestination;Sha256=$sourceMarker.ArchiveSha256;Role='Swift Qwen4 runtime source and model installer'})
    }

    if ($Qwen36Only) { Write-LogLine 'Qwen36Only mode: llama.cpp baselines and PolyStrata source were intentionally not downloaded.' }

    $manifestPath = Join-Path $runtimeRoot 'Qwen35RuntimeDownloads.json'
    $result = [pscustomobject]@{SchemaVersion=1;CreatedAt=(Get-Date).ToString('o');WorkspaceRoot=$WorkspaceRoot;Runtimes=@($downloadManifest.ToArray());ModelWeightsDownloaded=$false;RagFilesModified=$false;Notes=@('llama.cpp b13515 is pinned as the historical Vulkan baseline. b13604 is a separate newer pre-release comparison.','RustingStrata 1.8.8 is installed as an experimental AMD Vulkan candidate; gfx1032 is not listed as a validated GPU.','PolyStrata source is pinned to an immutable commit. Windows strata-poly for AMD is compiled locally by PolyStrata setup; that separate setup may download AMD TheRock wheels and requires VS2022 C++ Build Tools.','No model weights, PLE files, KoboldCpp files, Open WebUI files, OMEN Gaming Hub settings or E:\RAG files are changed by this downloader.')}
    $result | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $manifestPath -Encoding UTF8
    Write-LogLine ''
    Write-LogLine 'Runtime software download and verification completed.'
    Write-LogLine ('Manifest: {0}' -f $manifestPath)
    Write-LogLine 'Next: restart LocalAI and open Qwen 35B Inference and Runtime Benchmarks.'
    Write-LogLine 'The Swift Qwen4 HIP engine is not built by this downloader. Use the module setup option after confirming the model shard and E:\RAG PLE file.'
    return
} catch {
    Write-LogLine ('ERROR: ' + $_.Exception.Message)
    throw
} finally {
    try { Stop-Transcript | Out-Null } catch { }
}
