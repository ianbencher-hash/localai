[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$WorkspaceRoot,
    [Parameter(Mandatory=$true)][string]$ModuleRoot
)
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$enginePath=Join-Path $WorkspaceRoot 'Launcher\Engine\RAG\LibraryPrep.ps1'
if (-not (Test-Path -LiteralPath $enginePath -PathType Leaf)) { throw ('RAG library engine not found: {0}' -f $enginePath) }
. $enginePath
$context=Get-LAIRagContext -WorkspaceRoot $WorkspaceRoot
while ($true) {
    Clear-Host
    Write-Host '============================================================' -ForegroundColor DarkCyan
    Write-Host '                 RAG LIBRARY PREPARATION' -ForegroundColor Cyan
    Write-Host '============================================================' -ForegroundColor DarkCyan
    Write-Host ('Workspace: {0}' -f $WorkspaceRoot) -ForegroundColor DarkGray
    Write-Host ('Source:    {0}' -f $context.Sources[0].Path) -ForegroundColor DarkGray
    Write-Host ('Output:    {0}' -f $context.WorkingRoot) -ForegroundColor DarkGray
    Write-Host ''
    Write-Host '  1. Refresh source inventory (non-destructive)'
    Write-Host '  2. Prepare text documents from a selected file or folder'
    Write-Host '  3. Show inventory and preparation status'
    Write-Host '  4. Open read-only source library'
    Write-Host '  5. Open generated LocalAI working data'
    Write-Host '  6. Open RAG configuration'
    Write-Host '  7. Reset generated preparation data, back it up, and rescan source library'
    Write-Host '  0. Return to main menu'
    Write-Host ''
    $choice=Read-Host 'Select an option'
    try {
        switch ($choice) {
            '1' {
                $scan=Get-LAIRagInventory -Context $context
                Write-Host ''
                Write-Host ('Files: {0}; text-ready: {1}; deferred: {2}; unsupported: {3}' -f $scan.TotalFiles,$scan.SupportedTextFiles,$scan.DeferredFiles,$scan.UnsupportedFiles) -ForegroundColor Green
                Write-Host ('Inventory: {0}' -f (Join-Path $context.WorkingRoot 'Inventory\source_inventory.csv')) -ForegroundColor DarkGray
                [void](Read-Host 'Press Enter to return')
            }
            '2' {
                Write-Host 'Enter either a full Windows path or a path relative to the read-only source folder.' -ForegroundColor Cyan
                Write-Host 'Use . to select the entire source folder. Quoted paths are accepted. Start with a small test folder.' -ForegroundColor Yellow
                $selectedSource=$context.Sources[0]
                if ($context.Sources.Count -gt 1) {
                    Write-Host ''
                    for ($i=0; $i -lt $context.Sources.Count; $i++) { Write-Host ('  {0}. {1} ({2})' -f ($i+1),$context.Sources[$i].Name,$context.Sources[$i].RelativePath) }
                    $sourceNumber=Read-Host 'Select source number'
                    if ($sourceNumber -notmatch '^\d+$' -or [int]$sourceNumber -lt 1 -or [int]$sourceNumber -gt $context.Sources.Count) { throw 'Invalid source selection.' }
                    $selectedSource=$context.Sources[[int]$sourceNumber-1]
                }
                $keepPrompting=$true
                while ($keepPrompting) {
                    $selection=Read-Host 'Path to file or folder (Q to cancel)'
                    if ([string]::IsNullOrWhiteSpace($selection) -or $selection -match '^(?i)q(uit)?$') { break }
                    try {
                        Invoke-LAIRagIngestSelection -Context $context -Selection $selection -SourceId $selectedSource.Id | Out-Null
                        $keepPrompting=$false
                    } catch {
                        Write-Host ''
                        Write-Host ('Path or ingestion selection failed: {0}' -f $_.Exception.Message) -ForegroundColor Red
                        Write-Host 'Nothing was written to the source library. You can correct the path and try again.' -ForegroundColor Yellow
                        $again=Read-Host 'Try another path? (Y/N)'
                        if ($again -notmatch '^(?i)y(es)?$') { $keepPrompting=$false }
                    }
                }
                [void](Read-Host 'Press Enter to return')
            }
            '3' { Show-LAIRagStatus -Context $context; [void](Read-Host 'Press Enter to return') }
            '4' { Start-Process -FilePath 'explorer.exe' -ArgumentList ('"'+$context.Sources[0].Path+'"') | Out-Null }
            '5' { Start-Process -FilePath 'explorer.exe' -ArgumentList ('"'+$context.WorkingRoot+'"') | Out-Null }
            '6' { Start-Process -FilePath 'notepad.exe' -ArgumentList ('"'+(Join-Path $WorkspaceRoot 'Config\RAG\RAGConfig.json')+'"') | Out-Null }
            '7' { $reset=Reset-LAIRagWorkingDataAndRescan -Context $context; [void](Read-Host 'Press Enter to return') }
            '0' { return }
            default { Write-Host 'Invalid selection.' -ForegroundColor Yellow; Start-Sleep -Milliseconds 700 }
        }
    } catch {
        $caught=$_
        Write-Host ''
        Write-Host ('RAG operation failed: {0}' -f $caught.Exception.Message) -ForegroundColor Red
        try {
            $log=Join-Path $context.WorkingRoot 'Logs\rag-module-errors.log'
            Add-Content -LiteralPath $log -Encoding UTF8 -Value ('{0} | {1} | {2}:{3}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'),$caught.Exception.Message,$caught.InvocationInfo.ScriptName,$caught.InvocationInfo.ScriptLineNumber)
        } catch { }
        [void](Read-Host 'Press Enter to return to the RAG module menu')
    }
}
