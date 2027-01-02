Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$script:BaselineDemoPackageId = 'LOCALAI_BASELINE_QWEN_RPG_DEMO'
$script:BaselineDemoPackageVersion = '0.1.4'
$script:BaselineDemoTransactionSchemaVersion = 2
$script:BaselineDemoPayloadPaths = @(
    'Launcher/Modules/Qwen35Inference/RustingStrataLifecycle.ps1',
    'Launcher/Modules/Qwen35Inference/Qwen36BaselineConversationStore.ps1',
    'Launcher/Modules/Qwen35Inference/Qwen36BaselineInteractiveLease.ps1',
    'Launcher/Modules/Qwen35Inference/Qwen36BaselineChat.ps1',
    'Launcher/Modules/Qwen35Inference/Qwen36BaselineCampaignStore.ps1',
    'Launcher/Modules/Qwen35Inference/Qwen36BaselineRpg.ps1',
    'Launcher/Modules/Qwen35Inference/run.ps1',
    'Launcher/Modules/Qwen35Inference/module.json',
    'Launcher/Engine/RpgCampaignCore.ps1',
    'Launcher/Engine/RpgTurnContract.ps1',
    'Launcher/Modules/PipelineRunner/RpgTurnAdapter.ps1',
    'Launcher/Modules/PipelineRunner/run.ps1',
    'Config/Pipelines/Rpg_TwoRoleLegacy_v1.json'
)

function Get-BaselineDemoCanonicalPath {
    param([Parameter(Mandatory=$true)][string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { throw 'A filesystem path is required.' }
    return [System.IO.Path]::GetFullPath($Path)
}

function Test-BaselineDemoMissingPathException {
    param([Parameter(Mandatory=$true)][System.Exception]$Exception)
    $current=$Exception
    while($null -ne $current){
        if($current -is [System.IO.FileNotFoundException] -or $current -is [System.IO.DirectoryNotFoundException]){return $true}
        $current=$current.InnerException
    }
    return $false
}

function Assert-BaselineDemoNoReparsePoints {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [switch]$AllowMissingTail
    )
    $full = Get-BaselineDemoCanonicalPath -Path $Path
    $volumeRoot = [System.IO.Path]::GetPathRoot($full)
    if ([string]::IsNullOrWhiteSpace($volumeRoot)) { throw ('Path has no filesystem root: ' + $full) }
    $current = $volumeRoot
    $rootAttributes = [System.IO.File]::GetAttributes($current)
    if (($rootAttributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
        throw ('Filesystem root is a reparse point: ' + $current)
    }
    $tail = $full.Substring($volumeRoot.Length)
    $separatorChars = [char[]]@([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar)
    $components = @($tail.Split($separatorChars,[System.StringSplitOptions]::RemoveEmptyEntries))
    foreach ($component in $components) {
        if ([string]::IsNullOrWhiteSpace($component) -or $component -eq '.' -or $component -eq '..') {
            throw ('Path contains a non-canonical component: ' + $full)
        }
        $current = Join-Path $current $component
        try {
            $attributes = [System.IO.File]::GetAttributes($current)
        } catch {
            $missing = Test-BaselineDemoMissingPathException -Exception $_.Exception
            if ($missing -and $AllowMissingTail) { return $full }
            throw ('Cannot safely inspect filesystem component "' + $current + '": ' + $_.Exception.Message)
        }
        if (($attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
            throw ('Reparse-point filesystem component is prohibited: ' + $current)
        }
    }
    return $full
}

function Assert-BaselineDemoRelativePath {
    param([Parameter(Mandatory=$true)][string]$RelativePath,[string]$Label='Relative path')
    if ([string]::IsNullOrWhiteSpace($RelativePath) -or
        [System.IO.Path]::IsPathRooted($RelativePath) -or
        $RelativePath.Contains(':') -or
        $RelativePath.Contains('\') -or
        $RelativePath.StartsWith('/') -or
        $RelativePath.EndsWith('/') -or
        $RelativePath.Contains('//') -or
        $RelativePath -match '[<>:"|?*]' -or
        $RelativePath -match '[\. ](/|$)') {
        throw ($Label + ' is rooted, traversing, alternate-stream or non-canonical.')
    }
    foreach ($component in $RelativePath.Split('/')) {
        if ([string]::IsNullOrWhiteSpace($component) -or $component -eq '.' -or $component -eq '..' -or
            $component.EndsWith('.') -or $component.EndsWith(' ')) {
            throw ($Label + ' contains an invalid path component.')
        }
    }
}

function Get-BaselineDemoContainedPath {
    param(
        [Parameter(Mandatory=$true)][string]$Root,
        [Parameter(Mandatory=$true)][string]$RelativePath,
        [string]$Label='Contained path',
        [switch]$AllowMissingTail
    )
    Assert-BaselineDemoRelativePath -RelativePath $RelativePath -Label $Label
    $canonicalRoot = Get-BaselineDemoCanonicalPath -Path $Root
    [void](Assert-BaselineDemoNoReparsePoints -Path $canonicalRoot)
    $nativeRelative = $RelativePath.Replace('/',[string][System.IO.Path]::DirectorySeparatorChar)
    $full = Get-BaselineDemoCanonicalPath -Path (Join-Path $canonicalRoot $nativeRelative)
    $prefix = $canonicalRoot.TrimEnd([char[]]@('\','/')) + [System.IO.Path]::DirectorySeparatorChar
    if (-not $full.StartsWith($prefix,[System.StringComparison]::OrdinalIgnoreCase)) {
        throw ($Label + ' escaped its allowed root.')
    }
    [void](Assert-BaselineDemoNoReparsePoints -Path $full -AllowMissingTail:$AllowMissingTail)
    return $full
}

function Ensure-BaselineDemoDirectory {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$Path)
    $full = Get-BaselineDemoCanonicalPath -Path $Path
    $volumeRoot = [System.IO.Path]::GetPathRoot($full)
    [void](Assert-BaselineDemoNoReparsePoints -Path $volumeRoot)
    $tail = $full.Substring($volumeRoot.Length)
    $separatorChars = [char[]]@([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar)
    $components = @($tail.Split($separatorChars,[System.StringSplitOptions]::RemoveEmptyEntries))
    $current = $volumeRoot
    foreach ($component in $components) {
        $candidate = Join-Path $current $component
        [void](Assert-BaselineDemoNoReparsePoints -Path $current)
        $exists = $false
        try {
            $attributes = [System.IO.File]::GetAttributes($candidate)
            $exists = $true
            if (($attributes -band [System.IO.FileAttributes]::Directory) -eq 0) {
                throw ('A required directory path is occupied by a file: ' + $candidate)
            }
            if (($attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
                throw ('A required directory is a reparse point: ' + $candidate)
            }
        } catch {
            $missing = Test-BaselineDemoMissingPathException -Exception $_.Exception
            if (-not $missing) { throw }
        }
        if (-not $exists) {
            [void](Assert-BaselineDemoNoReparsePoints -Path $current)
            [void][System.IO.Directory]::CreateDirectory($candidate)
            [void](Assert-BaselineDemoNoReparsePoints -Path $candidate)
        }
        $current = $candidate
    }
    [void](Assert-BaselineDemoNoReparsePoints -Path $full)
    return $full
}

function Get-BaselineDemoGitBlobSha1 {
    param([Parameter(Mandatory=$true)][string]$Path)
    [void](Assert-BaselineDemoNoReparsePoints -Path $Path)
    $bytes=[System.IO.File]::ReadAllBytes($Path)
    $header=[System.Text.Encoding]::ASCII.GetBytes(('blob '+[string]$bytes.Length+[char]0))
    $content=New-Object byte[] ($header.Length+$bytes.Length)
    [Array]::Copy($header,0,$content,0,$header.Length)
    [Array]::Copy($bytes,0,$content,$header.Length,$bytes.Length)
    $sha=[System.Security.Cryptography.SHA1]::Create()
    try{return ([BitConverter]::ToString($sha.ComputeHash($content))).Replace('-','').ToLowerInvariant()}
    finally{$sha.Dispose()}
}

function Get-BaselineDemoHash {
    param([Parameter(Mandatory=$true)][string]$Path)
    [void](Assert-BaselineDemoNoReparsePoints -Path $Path)
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256 -ErrorAction Stop).Hash.ToLowerInvariant()
}

function Copy-BaselineDemoFileSafe {
    param(
        [Parameter(Mandatory=$true)][string]$Source,
        [Parameter(Mandatory=$true)][string]$Destination,
        [switch]$Overwrite
    )
    [void](Assert-BaselineDemoNoReparsePoints -Path $Source)
    $sourceAttributes = [System.IO.File]::GetAttributes($Source)
    if (($sourceAttributes -band [System.IO.FileAttributes]::Directory) -ne 0) { throw ('Copy source is not a file: ' + $Source) }
    $destinationFull = Get-BaselineDemoCanonicalPath -Path $Destination
    $parent = Split-Path -Parent $destinationFull
    [void](Ensure-BaselineDemoDirectory -Path $parent)
    [void](Assert-BaselineDemoNoReparsePoints -Path $Source)
    [void](Assert-BaselineDemoNoReparsePoints -Path $destinationFull -AllowMissingTail)
    if ([System.IO.File]::Exists($destinationFull) -and -not $Overwrite) { throw ('Copy destination already exists: ' + $destinationFull) }
    [System.IO.File]::Copy($Source,$destinationFull,[bool]$Overwrite)
    [void](Assert-BaselineDemoNoReparsePoints -Path $destinationFull)
}

function Remove-BaselineDemoFileSafe {
    param([Parameter(Mandatory=$true)][string]$Path)
    $full = Get-BaselineDemoCanonicalPath -Path $Path
    [void](Assert-BaselineDemoNoReparsePoints -Path $full)
    if ([System.IO.Directory]::Exists($full)) { throw ('Refusing file removal for a directory: ' + $full) }
    if ([System.IO.File]::Exists($full)) { [System.IO.File]::Delete($full) }
    [void](Assert-BaselineDemoNoReparsePoints -Path $full -AllowMissingTail)
}

function Write-BaselineDemoJsonAtomic {
    param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)]$Value)
    $full = Get-BaselineDemoCanonicalPath -Path $Path
    $parent = Split-Path -Parent $full
    [void](Ensure-BaselineDemoDirectory -Path $parent)
    [void](Assert-BaselineDemoNoReparsePoints -Path $full -AllowMissingTail)
    $temp = $full + '.tmp-' + [Guid]::NewGuid().ToString('N')
    $replaceBackup = $full + '.replace-backup-' + [Guid]::NewGuid().ToString('N')
    $json = ConvertTo-Json -InputObject $Value -Depth 40
    $encoding = New-Object System.Text.UTF8Encoding($false)
    try {
        [void](Assert-BaselineDemoNoReparsePoints -Path $parent)
        [void](Assert-BaselineDemoNoReparsePoints -Path $temp -AllowMissingTail)
        [System.IO.File]::WriteAllText($temp,$json,$encoding)
        $tempHash = Get-BaselineDemoHash -Path $temp
        [void](Assert-BaselineDemoNoReparsePoints -Path $parent)
        [void](Assert-BaselineDemoNoReparsePoints -Path $full -AllowMissingTail)
        if ([System.IO.File]::Exists($full)) {
            [void](Assert-BaselineDemoNoReparsePoints -Path $replaceBackup -AllowMissingTail)
            [System.IO.File]::Replace($temp,$full,$replaceBackup,$true)
        } else {
            [System.IO.File]::Move($temp,$full)
        }
        if ((Get-BaselineDemoHash -Path $full) -cne $tempHash) { throw ('Atomic JSON readback hash mismatch: ' + $full) }
        if ([System.IO.File]::Exists($replaceBackup)) {
            [void](Assert-BaselineDemoNoReparsePoints -Path $replaceBackup)
            Remove-BaselineDemoFileSafe -Path $replaceBackup
        }
    } finally {
        if ([System.IO.File]::Exists($temp)) {
            [void](Assert-BaselineDemoNoReparsePoints -Path $temp)
            Remove-BaselineDemoFileSafe -Path $temp
        }
    }
}

function Read-BaselineDemoJsonSafe {
    param([Parameter(Mandatory=$true)][string]$Path)
    [void](Assert-BaselineDemoNoReparsePoints -Path $Path)
    return (Get-Content -LiteralPath $Path -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop)
}

function Remove-BaselineDemoDirectoryTreeSafe {
    param([Parameter(Mandatory=$true)][string]$Path)
    $full=Get-BaselineDemoCanonicalPath -Path $Path
    [void](Assert-BaselineDemoNoReparsePoints -Path $full)
    if(-not [System.IO.Directory]::Exists($full)){return}
    $items=@(Get-ChildItem -LiteralPath $full -Force -ErrorAction Stop)
    foreach($item in $items){
        $child=[System.IO.Path]::GetFullPath($item.FullName)
        [void](Assert-BaselineDemoNoReparsePoints -Path $child)
        if(($item.Attributes -band [System.IO.FileAttributes]::Directory) -ne 0){
            Remove-BaselineDemoDirectoryTreeSafe -Path $child
        }else{
            Remove-BaselineDemoFileSafe -Path $child
        }
    }
    [void](Assert-BaselineDemoNoReparsePoints -Path $full)
    [System.IO.Directory]::Delete($full,$false)
}

function Get-BaselineDemoSha256Text {
    param([Parameter(Mandatory=$true)][string]$Text)
    $encoding=New-Object System.Text.UTF8Encoding($false)
    $sha=[System.Security.Cryptography.SHA256]::Create()
    try{return ([BitConverter]::ToString($sha.ComputeHash($encoding.GetBytes($Text)))).Replace('-','').ToLowerInvariant()}
    finally{$sha.Dispose()}
}

function Get-BaselineDemoTransactionIdentitySha256 {
    param([Parameter(Mandatory=$true)]$Transaction)
    $lines=New-Object System.Collections.ArrayList
    foreach($field in @('SchemaVersion','PackageId','PackageVersion','InstallId','WorkspaceRoot','SourceCommit','PackageManifestSha256','FilesystemHelperSha256')){
        [void]$lines.Add($field+'='+[string]$Transaction.$field)
    }
    foreach($item in @($Transaction.Files|Sort-Object RelativePath)){
        [void]$lines.Add(([string]$item.RelativePath)+'|'+([string]$item.BackupRelativePath)+'|'+([string]$item.ExistedBefore)+'|'+([string]$item.OriginalSha256)+'|'+([string]$item.OriginalBytes)+'|'+([string]$item.InstalledSha256)+'|'+([string]$item.InstalledBytes))
    }
    return Get-BaselineDemoSha256Text -Text (@($lines.ToArray()) -join [Environment]::NewLine)
}
