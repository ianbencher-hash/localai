[CmdletBinding()]
param([string]$WorkspaceRoot='')
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$engineRoot=Split-Path -Parent $PSScriptRoot
. (Join-Path $engineRoot 'PipelineEngine.ps1')
. (Join-Path $engineRoot 'SelectedModelConfiguration.ps1')

$checks=New-Object System.Collections.ArrayList
function Add-Check {
    param([string]$Name,[bool]$Passed,[string]$Detail='')
    [void]$script:checks.Add([pscustomobject]@{Name=$Name;Passed=$Passed;Detail=$Detail})
    if ($Passed) { Write-Host ('[PASS] '+$Name) -ForegroundColor Green }
    else { Write-Host ('[FAIL] '+$Name+' - '+$Detail) -ForegroundColor Red }
}
function Write-TestJson {
    param([string]$Path,$Value)
    $directory=Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $directory -PathType Container)) {
        New-Item -ItemType Directory -Path $directory -Force | Out-Null
    }
    $Value | ConvertTo-Json -Depth 40 | Set-Content -LiteralPath $Path -Encoding UTF8
}
function New-BaseSelection {
    param([string]$PresetId='preset-2')
    $modelInfo=Get-Item -LiteralPath $script:modelPath
    return [pscustomobject]@{
        ModelFile='Models\sample.gguf'
        ModelLength=[long]$modelInfo.Length
        ModelLastWriteTime=$modelInfo.LastWriteTime.ToString('o')
        LaunchProfileSHA256=$script:launchHash
        GenerationProfilePath=$script:profilePath
        GenerationProfileSHA256=$script:profileHash
        GenerationPresetId=$PresetId
        GenerationPresetName=$PresetId
        GenerationPresetStatus='Ready'
        GenerationPresetSidecarPath=$script:profilePath
        GenerationPresetSidecarSHA256=''
        TaskRole='IgnoredLegacyField'
    }
}
function Invoke-Selection {
    param($Selection)
    if ($null -eq $Selection) {
        if (Test-Path -LiteralPath $script:selectionPath -PathType Leaf) {
            Remove-Item -LiteralPath $script:selectionPath -Force
        }
    } else {
        Write-TestJson -Path $script:selectionPath -Value $Selection
    }
    return (Get-LocalAISelectedModelConfiguration -WorkspaceRoot $script:workspace -ModelContext $script:modelContext -ResolvedProfile $script:resolvedProfile)
}
function Assert-IgnoredSelection {
    param([string]$Name,$Selection)
    $result=Invoke-Selection -Selection $Selection
    $valid=($result.SelectionStatus -eq 'IgnoredInvalid' -and [string]$result.Profile.DefaultPreset -eq 'preset-1')
    Add-Check -Name $Name -Passed $valid -Detail ([string]$result.SelectionReason)
}
function New-ManualPresetSelection {
    param([string]$SidecarPath,[string]$SidecarHash)
    $selection=New-BaseSelection -PresetId 'manual-preset-1'
    $selection.GenerationPresetName='Manual test preset'
    $selection.GenerationPresetStatus='Ready'
    $selection.GenerationPresetSidecarPath=$SidecarPath
    $selection.GenerationPresetSidecarSHA256=$SidecarHash
    return $selection
}

$script:workspace=Join-Path ([System.IO.Path]::GetTempPath()) ('LocalAI-SelectedPreset-'+[Guid]::NewGuid().ToString('N'))
$script:selectionPath=Join-Path $script:workspace 'Launcher\State\SelectedModelConfiguration.json'
$script:statePath=Join-Path $script:workspace 'Launcher\State\koboldcpp-port-5001.json'
$script:modelPath=Join-Path $script:workspace 'Models\sample.gguf'
$script:profilePath=Join-Path $script:workspace 'Config\GenerationProfiles\KoboldCpp\sample.json'
$script:launchHash=('a'*64)
New-Item -ItemType Directory -Path (Split-Path -Parent $script:statePath) -Force | Out-Null
New-Item -ItemType Directory -Path (Split-Path -Parent $script:modelPath) -Force | Out-Null
New-Item -ItemType Directory -Path (Split-Path -Parent $script:profilePath) -Force | Out-Null
Set-Content -LiteralPath $script:modelPath -Value 'test model bytes' -Encoding ASCII -NoNewline
$state=[pscustomobject]@{Port=5001;LaunchProfileSHA256=$script:launchHash}
Write-TestJson -Path $script:statePath -Value $state
$script:modelContext=[pscustomobject]@{
    ModelFile='Models\sample.gguf'
    StatePath=$script:statePath
    ProcessId=1234
    Port=5001
}
$profile=[pscustomobject]@{
    Id='sample-profile'
    Name='Selected preset test profile'
    ModelFile='Models\sample.gguf'
    ReadyForGeneration=$true
    DefaultPreset='preset-1'
    Presets=@(
        [pscustomobject]@{Id='preset-1';Name='Default';Status='Ready';Description='Base default';Notes='';Provenance='Base profile';Parameters=[pscustomobject]@{temperature=0.2;top_p=0.9}}
        [pscustomobject]@{Id='preset-2';Name='Analytical';Status='Ready';Description='Base analytical';Notes='';Provenance='Base profile';Parameters=[pscustomobject]@{temperature=0.3;top_p=0.9}}
        [pscustomobject]@{Id='preset-3';Name='Unconfigured';Status='NotConfigured';Description='Not ready';Notes='Not configured';Provenance='Base profile';Parameters=[pscustomobject]@{temperature=0.4;top_p=0.9}}
        [pscustomobject]@{Id='preset-4';Name='Creative';Status='Ready';Description='Base creative';Notes='';Provenance='Base profile';Parameters=[pscustomobject]@{temperature=0.8;top_p=0.95}}
    )
}
Write-TestJson -Path $script:profilePath -Value $profile
$script:profileHash=(Get-FileHash -LiteralPath $script:profilePath -Algorithm SHA256).Hash.ToLowerInvariant()
$script:resolvedProfile=[pscustomobject]@{Profile=$profile;Path=$script:profilePath}
$originalProfileHash=$script:profileHash

# Missing selection is a normal state and must preserve the standard profile.
$result=Invoke-Selection -Selection $null
Add-Check -Name 'Missing selection falls back to the unchanged profile' -Passed ($result.SelectionStatus -eq 'NotFound' -and $result.Profile.DefaultPreset -eq 'preset-1')

# A verified profile preset changes only the in-memory default.
$selection=New-BaseSelection -PresetId 'preset-2'
$result=Invoke-Selection -Selection $selection
$profileStillUnchanged=((Get-FileHash -LiteralPath $script:profilePath -Algorithm SHA256).Hash.ToLowerInvariant() -eq $originalProfileHash)
Add-Check -Name 'Valid profile preset is applied as the in-memory default' -Passed ($result.SelectionStatus -eq 'Applied' -and $result.Profile.DefaultPreset -eq 'preset-2' -and $result.SelectedPresetId -eq 'preset-2' -and $result.SelectionSource -eq 'GenerationProfile')
Add-Check -Name 'Resolved profile object and on-disk profile remain unchanged' -Passed ($profile.DefaultPreset -eq 'preset-1' -and $profileStillUnchanged)

# Explicitly selected but unconfigured base presets must not be promoted.
$selection=New-BaseSelection -PresetId 'preset-3'
$selection.GenerationPresetStatus='Ready'
Assert-IgnoredSelection -Name 'Selection cannot promote a NotConfigured profile preset' -Selection $selection

# Identity failures are ignored and never replace the base profile.
$selection=New-BaseSelection
$selection.ModelLength=[long]$selection.ModelLength+1
Assert-IgnoredSelection -Name 'Stale model length is rejected' -Selection $selection

$selection=New-BaseSelection
$selection.LaunchProfileSHA256=('b'*64)
Assert-IgnoredSelection -Name 'Stale launch-profile hash is rejected' -Selection $selection

$selection=New-BaseSelection
$selection.GenerationProfileSHA256=('b'*64)
Assert-IgnoredSelection -Name 'Stale generation-profile hash is rejected' -Selection $selection

$selection=New-BaseSelection
$selection.ModelFile='Models\other.gguf'
Assert-IgnoredSelection -Name 'Different active model identity is rejected' -Selection $selection

# A valid external sidecar is accepted only when its hash and parent identity match.
$sidecarPath=Join-Path $script:workspace 'Launcher\State\ManualPreset.json'
$sidecar=[pscustomobject]@{
    Id='manual-preset-1'
    ModelFile='Models\sample.gguf'
    ParentProfileSHA256=$script:profileHash
    Preset=[pscustomobject]@{
        Id='manual-preset-1';Name='Manual test preset';Status='Ready'
        Description='Manual sidecar preset';Notes='Test only';Provenance='User sidecar'
        Parameters=[pscustomobject]@{temperature=0.55;top_p=0.92}
    }
}
Write-TestJson -Path $sidecarPath -Value $sidecar
$sidecarHash=(Get-FileHash -LiteralPath $sidecarPath -Algorithm SHA256).Hash.ToLowerInvariant()
$selection=New-ManualPresetSelection -SidecarPath $sidecarPath -SidecarHash $sidecarHash
$result=Invoke-Selection -Selection $selection
Add-Check -Name 'Valid manual sidecar preset is applied' -Passed ($result.SelectionStatus -eq 'Applied' -and $result.Profile.DefaultPreset -eq 'manual-preset-1' -and $result.SelectionSource -eq 'ManualSidecar')
Add-Check -Name 'Manual sidecar leaves the installed profile unchanged' -Passed ($profile.DefaultPreset -eq 'preset-1' -and (Get-FileHash -LiteralPath $script:profilePath -Algorithm SHA256).Hash.ToLowerInvariant() -eq $originalProfileHash)

$selection=New-ManualPresetSelection -SidecarPath (Join-Path $script:workspace 'Launcher\State\MissingPreset.json') -SidecarHash ('c'*64)
Assert-IgnoredSelection -Name 'Missing manual sidecar is rejected' -Selection $selection

$selection=New-ManualPresetSelection -SidecarPath $sidecarPath -SidecarHash ('c'*64)
Assert-IgnoredSelection -Name 'Changed manual sidecar hash is rejected' -Selection $selection

$badParentSidecar=[pscustomobject]@{
    Id='manual-preset-1'
    ModelFile='Models\sample.gguf'
    ParentProfileSHA256=('b'*64)
    Preset=$sidecar.Preset
}
Write-TestJson -Path $sidecarPath -Value $badParentSidecar
$badParentHash=(Get-FileHash -LiteralPath $sidecarPath -Algorithm SHA256).Hash.ToLowerInvariant()
$selection=New-ManualPresetSelection -SidecarPath $sidecarPath -SidecarHash $badParentHash
Assert-IgnoredSelection -Name 'Manual sidecar from a different parent profile is rejected' -Selection $selection

$sidecar.Preset.Status='NotConfigured'
Write-TestJson -Path $sidecarPath -Value $sidecar
$badStatusHash=(Get-FileHash -LiteralPath $sidecarPath -Algorithm SHA256).Hash.ToLowerInvariant()
$selection=New-ManualPresetSelection -SidecarPath $sidecarPath -SidecarHash $badStatusHash
Assert-IgnoredSelection -Name 'NotConfigured manual preset is rejected' -Selection $selection

$sidecar.Preset.Status='Ready'
$sidecar.Preset.Parameters.top_p=1.5
Write-TestJson -Path $sidecarPath -Value $sidecar
$badParametersHash=(Get-FileHash -LiteralPath $sidecarPath -Algorithm SHA256).Hash.ToLowerInvariant()
$selection=New-ManualPresetSelection -SidecarPath $sidecarPath -SidecarHash $badParametersHash
Assert-IgnoredSelection -Name 'Invalid manual sampler values are rejected' -Selection $selection

$passed=@($checks | Where-Object { $_.Passed }).Count
$failed=$checks.Count-$passed
Write-Host ('Selected model preset integration diagnostics: PASS={0}; FAIL={1}' -f $passed,$failed)
Remove-Item -LiteralPath $script:workspace -Recurse -Force
if ($failed -gt 0) { exit 1 }
exit 0
