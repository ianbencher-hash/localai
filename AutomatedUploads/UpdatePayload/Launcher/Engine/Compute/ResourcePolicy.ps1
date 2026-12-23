# LocalAI shared PowerShell resource-policy helpers.
# Dot-source this file from future sustained CPU-heavy PowerShell modules.
function Get-LocalAIResourceTaskPolicy {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$WorkspaceRoot,
        [Parameter(Mandatory=$true)][string]$TaskName
    )
    $root = [System.IO.Path]::GetFullPath($WorkspaceRoot)
    $path = Join-Path $root 'Config\Compute\ResourcePolicy.json'
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        return [pscustomobject]@{ WorkerCount=1; ProcessPriority='BelowNormal'; YieldMs=500; PolicyPath=$path; UsedDefaults=$true }
    }
    try { $policy = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json }
    catch { throw ('Compute policy JSON is invalid: {0}' -f $_.Exception.Message) }
    $result = [ordered]@{}
    if ($policy.Global) {
        foreach ($property in $policy.Global.PSObject.Properties) { $result[$property.Name] = $property.Value }
    }
    if ($policy.Tasks -and $policy.Tasks.PSObject.Properties.Name -contains $TaskName) {
        $task = $policy.Tasks.$TaskName
        foreach ($property in $task.PSObject.Properties) { $result[$property.Name] = $property.Value }
    }
    if (-not $result.Contains('WorkerCount')) { $result['WorkerCount'] = 1 }
    if (-not $result.Contains('ProcessPriority')) { $result['ProcessPriority'] = 'BelowNormal' }
    if (-not $result.Contains('YieldMs')) { $result['YieldMs'] = 500 }
    $result['PolicyPath'] = $path
    $result['UsedDefaults'] = $false
    return [pscustomobject]$result
}

function Set-LocalAIProcessPriority {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$WorkspaceRoot,
        [Parameter(Mandatory=$true)][string]$TaskName
    )
    $settings = Get-LocalAIResourceTaskPolicy -WorkspaceRoot $WorkspaceRoot -TaskName $TaskName
    $allowed = @('Idle','BelowNormal','Normal')
    if ($allowed -notcontains [string]$settings.ProcessPriority) { throw ('Unsupported process priority in compute policy: {0}' -f $settings.ProcessPriority) }
    $process = Get-Process -Id $PID -ErrorAction Stop
    $process.PriorityClass = [System.Enum]::Parse([System.Diagnostics.ProcessPriorityClass],[string]$settings.ProcessPriority,$true)
    return $settings
}
