[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$WorkspaceRoot,
    [Parameter(Mandatory=$true)][string]$ModuleRoot
)
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$WorkspaceRoot = [System.IO.Path]::GetFullPath($WorkspaceRoot)
$engine = Join-Path $WorkspaceRoot 'Launcher\Engine\CalculationVerifier.py'
$example = Join-Path $WorkspaceRoot 'Config\Calculations\Examples\KestrelShelf_CalculationPlan.json'
$calcRoot = [System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot 'Config\Calculations'))
$outputRoot = Join-Path $WorkspaceRoot 'Logs\Calculations'
$indexConfigPath = Join-Path $WorkspaceRoot 'Config\RAG\EmbeddingIndex.json'
$pythonPath = ''
if (Test-Path -LiteralPath $indexConfigPath -PathType Leaf) {
    try {
        $indexConfig = Get-Content -LiteralPath $indexConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($indexConfig.PSObject.Properties.Name -contains 'PythonExecutable') { $pythonPath = [string]$indexConfig.PythonExecutable }
    } catch { }
}
if ([string]::IsNullOrWhiteSpace($pythonPath)) {
    if ([string]::IsNullOrWhiteSpace($env:APPDATA)) { throw 'APPDATA is unavailable and no PythonExecutable is configured.' }
    $pythonPath = Join-Path $env:APPDATA 'open-webui\python\python.exe'
} else { $pythonPath = [Environment]::ExpandEnvironmentVariables($pythonPath) }
$pythonPath = [System.IO.Path]::GetFullPath($pythonPath)
if (-not (Test-Path -LiteralPath $engine -PathType Leaf)) { throw ('Calculation verifier engine not found: {0}' -f $engine) }
if (-not (Test-Path -LiteralPath $pythonPath -PathType Leaf)) { throw ('Python runtime not found: {0}' -f $pythonPath) }
if (-not (Test-Path -LiteralPath $outputRoot -PathType Container)) { New-Item -ItemType Directory -Path $outputRoot -Force | Out-Null }
if (-not (Test-Path -LiteralPath (Join-Path $calcRoot 'Inbox') -PathType Container)) { New-Item -ItemType Directory -Path (Join-Path $calcRoot 'Inbox') -Force | Out-Null }

function Invoke-CalculationCommand {
    param([string]$Command,[string]$InputPath='')
    $pythonArgs = @($engine,$Command)
    if ($Command -eq 'verify') {
        $pythonArgs += @('--input',$InputPath,'--output',(Join-Path $outputRoot ((Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_calculation_verification.json')))
    }
    Write-Host ('Python: {0}' -f $pythonPath) -ForegroundColor DarkGray
    Write-Host ('Engine: {0}' -f $engine) -ForegroundColor DarkGray
    & $pythonPath @pythonArgs
    if ($LASTEXITCODE -ne 0) { throw ('Calculation verifier returned exit code {0}.' -f $LASTEXITCODE) }
}

while ($true) {
    Clear-Host
    Write-Host '============================================================' -ForegroundColor DarkCyan
    Write-Host '           DETERMINISTIC CALCULATION VERIFIER' -ForegroundColor Cyan
    Write-Host '============================================================' -ForegroundColor DarkCyan
    Write-Host '  1. Run Kestrel Shelf arithmetic self-test'
    Write-Host '  2. Verify a structured calculation plan from Inbox'
    Write-Host '  3. Open calculation Inbox'
    Write-Host '  4. Open calculation reports'
    Write-Host '  5. Run verifier self-test'
    Write-Host '  0. Return to main menu'
    Write-Host ''
    $choice = Read-Host 'Select an option'
    try {
        switch ($choice) {
            '1' {
                Invoke-CalculationCommand -Command 'verify' -InputPath $example
                [void](Read-Host 'Press Enter to return')
            }
            '2' {
                $raw = Read-Host 'Enter JSON filename in Config\Calculations\Inbox (or full path inside Config\Calculations)'
                if ([string]::IsNullOrWhiteSpace($raw)) { break }
                $raw = $raw.Trim().Trim('"')
                if (-not [System.IO.Path]::IsPathRooted($raw)) { $raw = Join-Path (Join-Path $calcRoot 'Inbox') $raw }
                $full = [System.IO.Path]::GetFullPath($raw)
                $prefix = $calcRoot.TrimEnd('\') + '\'
                if (-not $full.StartsWith($prefix,[System.StringComparison]::OrdinalIgnoreCase)) { throw 'Calculation plans must be inside Config\Calculations. Copy the plan into Inbox first.' }
                if (-not (Test-Path -LiteralPath $full -PathType Leaf)) { throw ('Calculation plan not found: {0}' -f $full) }
                Invoke-CalculationCommand -Command 'verify' -InputPath $full
                [void](Read-Host 'Press Enter to return')
            }
            '3' { Start-Process explorer.exe -ArgumentList ('"'+(Join-Path $calcRoot 'Inbox')+'"') | Out-Null }
            '4' { Start-Process explorer.exe -ArgumentList ('"'+$outputRoot+'"') | Out-Null }
            '5' { Invoke-CalculationCommand -Command 'self-test'; [void](Read-Host 'Press Enter to return') }
            '0' { return }
            default { Write-Host 'Invalid selection.' -ForegroundColor Yellow; Start-Sleep -Milliseconds 700 }
        }
    } catch {
        Write-Host ('Calculation verification failed: {0}' -f $_.Exception.Message) -ForegroundColor Red
        try {
            Add-Content -LiteralPath (Join-Path $WorkspaceRoot 'Logs\Calculations\calculation-verifier-errors.log') -Encoding UTF8 -Value ('{0} | {1} | {2}:{3}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'),$_.Exception.Message,$_.InvocationInfo.ScriptName,$_.InvocationInfo.ScriptLineNumber)
        } catch { }
        [void](Read-Host 'Press Enter to return to verifier menu')
    }
}
