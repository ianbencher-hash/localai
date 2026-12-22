# Shared installer validation helpers. Windows PowerShell 5.1 compatible.
function Get-LocalAIOptionalBooleanProperty {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][object]$InputObject,
        [Parameter(Mandatory=$true)][string]$Name,
        [bool]$Default=$false
    )
    if ($null -eq $InputObject) { return $Default }
    $property = $InputObject.PSObject.Properties[$Name]
    if ($null -eq $property) { return $Default }
    if ($null -eq $property.Value) { return $Default }
    if ($property.Value -is [bool]) { return [bool]$property.Value }
    $parsed = $false
    if ([bool]::TryParse([string]$property.Value, [ref]$parsed)) { return $parsed }
    throw ("Optional Boolean property '{0}' must be true/false or null; received '{1}'." -f $Name,[string]$property.Value)
}

function Get-LocalAIOptionalStringProperty {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][object]$InputObject,
        [Parameter(Mandatory=$true)][string]$Name,
        [string]$Default=''
    )
    if ($null -eq $InputObject) { return $Default }
    $property = $InputObject.PSObject.Properties[$Name]
    if ($null -eq $property -or $null -eq $property.Value) { return $Default }
    return [string]$property.Value
}

function Test-LocalAIInstallerValidationHelpers {
    [CmdletBinding()]
    param()
    $missing = [pscustomobject]@{ Id='missing' }
    $nullValue = [pscustomobject]@{ Id='null'; ReasoningRequired=$null }
    $falseValue = [pscustomobject]@{ Id='false'; ReasoningRequired=$false }
    $trueValue = [pscustomobject]@{ Id='true'; ReasoningRequired=$true }
    $stringFalse = [pscustomobject]@{ Id='string-false'; ReasoningRequired='false' }
    $stringTrue = [pscustomobject]@{ Id='string-true'; ReasoningRequired='true' }
    if ((Get-LocalAIOptionalBooleanProperty -InputObject $missing -Name 'ReasoningRequired' -Default:$false) -ne $false) { throw 'Missing optional Boolean property did not use the default.' }
    if ((Get-LocalAIOptionalBooleanProperty -InputObject $nullValue -Name 'ReasoningRequired' -Default:$false) -ne $false) { throw 'Null optional Boolean property did not use the default.' }
    if ((Get-LocalAIOptionalBooleanProperty -InputObject $falseValue -Name 'ReasoningRequired') -ne $false) { throw 'Explicit false Boolean value changed.' }
    if ((Get-LocalAIOptionalBooleanProperty -InputObject $trueValue -Name 'ReasoningRequired') -ne $true) { throw 'Explicit true Boolean value changed.' }
    if ((Get-LocalAIOptionalBooleanProperty -InputObject $stringFalse -Name 'ReasoningRequired') -ne $false) { throw 'String false did not parse as false.' }
    if ((Get-LocalAIOptionalBooleanProperty -InputObject $stringTrue -Name 'ReasoningRequired') -ne $true) { throw 'String true did not parse as true.' }
    $invalid = [pscustomobject]@{ Id='invalid'; ReasoningRequired='sometimes' }
    $rejected = $false
    try { $null = Get-LocalAIOptionalBooleanProperty -InputObject $invalid -Name 'ReasoningRequired' } catch { $rejected = $true }
    if (-not $rejected) { throw 'Invalid Boolean text was not rejected.' }
    return [pscustomobject]@{ Passed=$true; Cases=7; MissingOptionalPropertySafe=$true; InvalidValueRejected=$true }
}

function Test-LocalAIFileTransaction {
    [CmdletBinding()]
    param()
    # Exercise the exact copy-to-sibling-temp + Move-Item overwrite/rollback
    # pattern in an isolated TEMP folder before the installer touches the workspace.
    $testRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('LocalAI_InstallerTxn_' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $testRoot -Force | Out-Null
    try {
        $destination = Join-Path $testRoot 'existing.txt'
        $staged = Join-Path $testRoot 'staged.txt'
        $backup = Join-Path $testRoot 'backup.txt'
        [System.IO.File]::WriteAllText($destination,'OLD_CONTENT')
        [System.IO.File]::WriteAllText($staged,'NEW_CONTENT')
        Copy-Item -LiteralPath $destination -Destination $backup -Force

        $installTemp = Join-Path $testRoot 'install_temp.tmp'
        Copy-Item -LiteralPath $staged -Destination $installTemp -Force
        Move-Item -LiteralPath $installTemp -Destination $destination -Force
        if ([System.IO.File]::ReadAllText($destination) -ne 'NEW_CONTENT') { throw 'File transaction test failed: overwrite did not install the staged content.' }

        $restoreTemp = Join-Path $testRoot 'restore_temp.tmp'
        Copy-Item -LiteralPath $backup -Destination $restoreTemp -Force
        Move-Item -LiteralPath $restoreTemp -Destination $destination -Force
        if ([System.IO.File]::ReadAllText($destination) -ne 'OLD_CONTENT') { throw 'File transaction test failed: rollback did not restore the original content.' }

        $newDestination = Join-Path $testRoot 'new_destination.txt'
        $newTemp = Join-Path $testRoot 'new_temp.tmp'
        Copy-Item -LiteralPath $staged -Destination $newTemp -Force
        Move-Item -LiteralPath $newTemp -Destination $newDestination -Force
        if ([System.IO.File]::ReadAllText($newDestination) -ne 'NEW_CONTENT') { throw 'File transaction test failed: new-file installation failed.' }

        return [pscustomobject]@{ Passed=$true; Cases=3; ExistingFileOverwrite=$true; RollbackRestore=$true; NewFileInstall=$true }
    } finally {
        if (Test-Path -LiteralPath $testRoot -PathType Container) {
            Remove-Item -LiteralPath $testRoot -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}
