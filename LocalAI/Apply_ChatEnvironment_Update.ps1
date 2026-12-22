[CmdletBinding()]
param()

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$workspaceRoot = [System.IO.Path]::GetFullPath($PSScriptRoot)
$payloadRoot = Join-Path $PSScriptRoot 'UpdatePayload'
$configPath = Join-Path $workspaceRoot 'Config\Launcher.json'
$backupStamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$backupRoot = Join-Path $workspaceRoot ('Backups\ChatEnvironment_Update\{0}' -f $backupStamp)

function Write-UpdateMessage {
    param([string]$Message, [string]$Color = 'White')
    Write-Host $Message -ForegroundColor $Color
}

try {
    if (-not (Test-Path -LiteralPath (Join-Path $workspaceRoot 'Start_LocalAI.bat') -PathType Leaf) -or
        -not (Test-Path -LiteralPath (Join-Path $workspaceRoot 'Launcher\Core\Launcher.ps1') -PathType Leaf)) {
        throw 'This folder does not look like the LocalAI workspace root. Extract this update into C:\LocalAI, then run the BAT file from there.'
    }
    if (-not (Test-Path -LiteralPath $configPath -PathType Leaf)) {
        throw ('Launcher configuration not found: {0}' -f $configPath)
    }
    if (-not (Test-Path -LiteralPath $payloadRoot -PathType Container)) {
        throw ('Update payload folder not found: {0}' -f $payloadRoot)
    }

    New-Item -ItemType Directory -Path $backupRoot -Force | Out-Null
    $configBackupPath = Join-Path $backupRoot 'Config\Launcher.json'
    New-Item -ItemType Directory -Path (Split-Path -Parent $configBackupPath) -Force | Out-Null
    Copy-Item -LiteralPath $configPath -Destination $configBackupPath -Force

    Write-UpdateMessage ('LocalAI workspace: {0}' -f $workspaceRoot) Cyan
    Write-UpdateMessage ('Backup location:   {0}' -f $backupRoot) DarkGray

    $payloadFiles = @(Get-ChildItem -LiteralPath $payloadRoot -File -Recurse)
    if ($payloadFiles.Count -eq 0) { throw 'The update payload contains no files.' }

    foreach ($sourceFile in $payloadFiles) {
        $relativePath = $sourceFile.FullName.Substring($payloadRoot.TrimEnd('\').Length + 1)
        $destinationPath = Join-Path $workspaceRoot $relativePath
        $destinationDirectory = Split-Path -Parent $destinationPath
        if (-not (Test-Path -LiteralPath $destinationDirectory -PathType Container)) {
            New-Item -ItemType Directory -Path $destinationDirectory -Force | Out-Null
        }
        if (Test-Path -LiteralPath $destinationPath -PathType Leaf) {
            $backupPath = Join-Path $backupRoot $relativePath
            $backupDirectory = Split-Path -Parent $backupPath
            New-Item -ItemType Directory -Path $backupDirectory -Force | Out-Null
            Copy-Item -LiteralPath $destinationPath -Destination $backupPath -Force
        }
        Copy-Item -LiteralPath $sourceFile.FullName -Destination $destinationPath -Force
        Write-UpdateMessage ('Updated: {0}' -f $relativePath) Green
    }

    $config = Get-Content -LiteralPath $configPath -Raw -Encoding UTF8 | ConvertFrom-Json

    $defaults = [ordered]@{
        LauncherVersion = '0.2.0'
        KoboldCppHost = '127.0.0.1'
        KoboldCppPort = 5001
        KoboldCppStartupTimeoutSeconds = 900
        OpenWebUIPythonExecutable = '%APPDATA%\open-webui\python\python.exe'
        OpenWebUIWorkingDirectory = '%USERPROFILE%'
        OpenWebUIHost = '127.0.0.1'
        OpenWebUIPort = 8080
        OpenWebUIEmbeddingModelPath = 'Models\Embeddings\all-MiniLM-L6-v2'
        OpenWebUIStartupTimeoutSeconds = 600
        OpenWebUIAutoUpdateEmbeddingModel = $false
    }
    foreach ($entry in $defaults.GetEnumerator()) {
        if ($config.PSObject.Properties.Name -contains $entry.Key) {
            if ($entry.Key -eq 'LauncherVersion') { $config.$($entry.Key) = $entry.Value }
        } else {
            $config | Add-Member -MemberType NoteProperty -Name $entry.Key -Value $entry.Value
        }
    }

    $config | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $configPath -Encoding UTF8
    $null = Get-Content -LiteralPath $configPath -Raw -Encoding UTF8 | ConvertFrom-Json

    Write-UpdateMessage ''
    Write-UpdateMessage 'LocalAI Chat Environment update applied successfully.' Green
    Write-UpdateMessage 'Existing Launcher.json settings were preserved; only missing service settings were added.'
    Write-UpdateMessage 'Existing files replaced by this update were backed up before replacement.'
    Write-UpdateMessage 'No model files, application binaries, or RAG library files were changed.'
    Write-UpdateMessage ''
    Write-UpdateMessage 'Next: start Start_LocalAI.bat and select "Local Chat Environment".' Cyan
    Write-UpdateMessage ('If you need to roll back, the previous launcher files are in: {0}' -f $backupRoot) DarkGray
    exit 0
} catch {
    Write-UpdateMessage ('Update failed: {0}' -f $_.Exception.Message) Red
    Write-UpdateMessage 'The backup folder may contain the original files. Review it before retrying.' Yellow
    exit 1
}
