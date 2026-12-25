# LocalAI Selected Model Configuration bridge v0.1.0
# Applies a verified model-picker preset as an in-memory profile default only.
# Pipeline stages with explicit GenerationPreset values remain unchanged.
function Get-LocalAISelectedModelConfiguration {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$WorkspaceRoot,
        [Parameter(Mandatory=$true)]$ModelContext,
        [Parameter(Mandatory=$true)]$ResolvedProfile
    )
    $baseProfile=$ResolvedProfile.Profile
    $result=[ordered]@{
        Profile=$baseProfile
        SelectedPresetId=''
        SelectedPresetName=''
        SelectionStatus='NotFound'
        SelectionReason='No selected model configuration file exists.'
        SelectionSource=''
    }
    $selectionPath=Join-Path $WorkspaceRoot 'Launcher\State\SelectedModelConfiguration.json'
    if (-not (Test-Path -LiteralPath $selectionPath -PathType Leaf)) {
        return [pscustomobject]$result
    }
    try {
        $selection=Get-LocalAIJsonFile -Path $selectionPath
        $requiredFields=@(
            'ModelFile','ModelLength','ModelLastWriteTime','LaunchProfileSHA256',
            'GenerationProfilePath','GenerationProfileSHA256','GenerationPresetId',
            'GenerationPresetSidecarPath'
        )
        foreach ($field in $requiredFields) {
            if ($null -eq $selection.PSObject.Properties[$field]) {
                throw ('Selected model configuration is missing required field: '+$field)
            }
        }

        $modelFileText=[string]$ModelContext.ModelFile
        if ([string]::IsNullOrWhiteSpace($modelFileText) -or
            -not [string]::Equals([string]$selection.ModelFile,$modelFileText,[System.StringComparison]::OrdinalIgnoreCase)) {
            throw 'Selected configuration does not identify the active model file.'
        }
        if ([System.IO.Path]::IsPathRooted($modelFileText)) {
            $modelPath=[System.IO.Path]::GetFullPath($modelFileText)
        } else {
            $modelPath=[System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot $modelFileText))
        }
        if (-not (Test-Path -LiteralPath $modelPath -PathType Leaf)) {
            throw 'Selected configuration model file is missing.'
        }
        $modelInfo=Get-Item -LiteralPath $modelPath -ErrorAction Stop
        if ([long]$selection.ModelLength -ne [long]$modelInfo.Length) {
            throw 'Selected configuration model length no longer matches the active model file.'
        }
        $actualModelLastWrite=$modelInfo.LastWriteTime.ToString('o')
        if (-not [string]::Equals([string]$selection.ModelLastWriteTime,$actualModelLastWrite,[System.StringComparison]::Ordinal)) {
            throw 'Selected configuration model timestamp no longer matches the active model file.'
        }

        $statePath=[string]$ModelContext.StatePath
        if ([string]::IsNullOrWhiteSpace($statePath) -or -not (Test-Path -LiteralPath $statePath -PathType Leaf)) {
            throw 'Active runtime state is missing; selected configuration cannot be verified.'
        }
        $state=Get-LocalAIJsonFile -Path $statePath
        $activeLaunchHash=''
        if ($null -ne $state.PSObject.Properties['LaunchProfileSHA256']) {
            $activeLaunchHash=[string]$state.LaunchProfileSHA256
        }
        $selectedLaunchHash=[string]$selection.LaunchProfileSHA256
        if ($activeLaunchHash -notmatch '^[0-9a-fA-F]{64}$' -or
            $selectedLaunchHash -notmatch '^[0-9a-fA-F]{64}$' -or
            -not [string]::Equals($selectedLaunchHash,$activeLaunchHash,[System.StringComparison]::OrdinalIgnoreCase)) {
            throw 'Selected configuration launch-profile identity is stale or invalid.'
        }

        $resolvedProfilePath=[System.IO.Path]::GetFullPath([string]$ResolvedProfile.Path)
        $selectedProfilePathText=[string]$selection.GenerationProfilePath
        if ([string]::IsNullOrWhiteSpace($selectedProfilePathText)) {
            throw 'Selected configuration generation-profile path is empty.'
        }
        if ([System.IO.Path]::IsPathRooted($selectedProfilePathText)) {
            $selectedProfilePath=[System.IO.Path]::GetFullPath($selectedProfilePathText)
        } else {
            $selectedProfilePath=[System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot $selectedProfilePathText))
        }
        if (-not [string]::Equals($selectedProfilePath,$resolvedProfilePath,[System.StringComparison]::OrdinalIgnoreCase)) {
            throw 'Selected configuration does not identify the resolved generation profile.'
        }
        $currentProfileHash=(Get-FileHash -LiteralPath $resolvedProfilePath -Algorithm SHA256).Hash.ToLowerInvariant()
        $selectedProfileHash=[string]$selection.GenerationProfileSHA256
        if ($selectedProfileHash -notmatch '^[0-9a-fA-F]{64}$' -or
            -not [string]::Equals($selectedProfileHash,$currentProfileHash,[System.StringComparison]::OrdinalIgnoreCase)) {
            throw 'Selected configuration generation-profile hash is stale or invalid.'
        }

        $presetId=[string]$selection.GenerationPresetId
        if ([string]::IsNullOrWhiteSpace($presetId)) {
            throw 'Selected configuration has no generation preset ID.'
        }
        $sidecarPathText=[string]$selection.GenerationPresetSidecarPath
        if ([string]::IsNullOrWhiteSpace($sidecarPathText)) {
            throw 'Selected configuration has no preset source path.'
        }
        if ([System.IO.Path]::IsPathRooted($sidecarPathText)) {
            $sidecarPath=[System.IO.Path]::GetFullPath($sidecarPathText)
        } else {
            $sidecarPath=[System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot $sidecarPathText))
        }

        $presetDefinition=$null
        $presetParameters=$null
        $selectionSource=''
        if ([string]::Equals($sidecarPath,$resolvedProfilePath,[System.StringComparison]::OrdinalIgnoreCase)) {
            $basePresetMatches=@($baseProfile.Presets | Where-Object {
                [string]::Equals([string]$_.Id,$presetId,[System.StringComparison]::OrdinalIgnoreCase)
            })
            if ($basePresetMatches.Count -ne 1) {
                throw 'Selected model preset is not uniquely present in its generation profile.'
            }
            $presetDefinition=$basePresetMatches[0]
            $presetParameters=$presetDefinition.Parameters
            $selectionSource='GenerationProfile'
        } else {
            if (-not (Test-Path -LiteralPath $sidecarPath -PathType Leaf)) {
                throw 'Selected manual generation preset sidecar is missing.'
            }
            $expectedSidecarHash=[string]$selection.GenerationPresetSidecarSHA256
            if ($expectedSidecarHash -notmatch '^[0-9a-fA-F]{64}$') {
                throw 'Selected manual generation preset sidecar hash is missing or invalid.'
            }
            $actualSidecarHash=(Get-FileHash -LiteralPath $sidecarPath -Algorithm SHA256).Hash.ToLowerInvariant()
            if (-not [string]::Equals($actualSidecarHash,$expectedSidecarHash,[System.StringComparison]::OrdinalIgnoreCase)) {
                throw 'Selected manual generation preset sidecar hash changed.'
            }
            $sidecar=Get-LocalAIJsonFile -Path $sidecarPath
            if (-not [string]::Equals([string]$sidecar.ModelFile,$modelFileText,[System.StringComparison]::OrdinalIgnoreCase) -or
                -not [string]::Equals([string]$sidecar.ParentProfileSHA256,$currentProfileHash,[System.StringComparison]::OrdinalIgnoreCase) -or
                -not [string]::Equals([string]$sidecar.Id,$presetId,[System.StringComparison]::OrdinalIgnoreCase)) {
                throw 'Selected manual generation sidecar does not match the active model/profile/preset identity.'
            }
            $presetDefinition=$sidecar.Preset
            if ($null -eq $presetDefinition) {
                throw 'Selected generation preset sidecar has no Preset object.'
            }
            $presetParameters=$presetDefinition.Parameters
            $selectionSource='ManualSidecar'
        }
        if ($null -eq $presetDefinition -or $null -eq $presetParameters) {
            throw 'Selected generation preset has no valid definition or Parameters object.'
        }

        # Clone before modifying. Neither the resolved profile object nor its file is changed.
        $profileCopy=$baseProfile | ConvertTo-Json -Depth 40 | ConvertFrom-Json
        $chosen=$presetDefinition | ConvertTo-Json -Depth 40 | ConvertFrom-Json
        if ($null -eq $chosen) {
            throw 'Selected generation preset could not be reconstructed from its validated source.'
        }
        $chosen.Id=$presetId
        $chosenNameProperty=$chosen.PSObject.Properties['Name']
        $chosenName=if ($null -ne $chosenNameProperty) { [string]$chosenNameProperty.Value } else { '' }
        if ([string]::IsNullOrWhiteSpace($chosenName)) {
            $selectedNameProperty=$selection.PSObject.Properties['GenerationPresetName']
            if ($null -ne $selectedNameProperty) { $chosenName=[string]$selectedNameProperty.Value }
        }
        if ([string]::IsNullOrWhiteSpace($chosenName)) { throw 'Selected generation preset has no display name.' }
        if ($null -eq $chosenNameProperty) { Add-Member -InputObject $chosen -MemberType NoteProperty -Name 'Name' -Value $chosenName } else { $chosenNameProperty.Value=$chosenName }
        $chosenStatusProperty=$chosen.PSObject.Properties['Status']
        $chosenStatus=if ($null -ne $chosenStatusProperty) { [string]$chosenStatusProperty.Value } else { '' }
        if ([string]::IsNullOrWhiteSpace($chosenStatus)) {
            $selectedStatusProperty=$selection.PSObject.Properties['GenerationPresetStatus']
            if ($null -ne $selectedStatusProperty) { $chosenStatus=[string]$selectedStatusProperty.Value }
        }
        if ([string]::IsNullOrWhiteSpace($chosenStatus)) { throw 'Selected generation preset has no status.' }
        if ($null -eq $chosenStatusProperty) { Add-Member -InputObject $chosen -MemberType NoteProperty -Name 'Status' -Value $chosenStatus } else { $chosenStatusProperty.Value=$chosenStatus }
        $chosen.Parameters=$presetParameters
        foreach ($metadataName in @('Description','Notes','Provenance')) {
            if ($null -eq $chosen.PSObject.Properties[$metadataName]) {
                $defaultText=''
                if ($metadataName -eq 'Provenance') {
                    $defaultText='Selected model configuration; source '+$selectionSource+'.'
                }
                Add-Member -InputObject $chosen -MemberType NoteProperty -Name $metadataName -Value $defaultText
            }
        }
        if ([string]::IsNullOrWhiteSpace([string]$chosen.Provenance)) {
            $chosen.Provenance='Selected model configuration; source '+$selectionSource+'.'
        }
        $kept=@($profileCopy.Presets | Where-Object {
            -not [string]::Equals([string]$_.Id,$presetId,[System.StringComparison]::OrdinalIgnoreCase)
        })
        $profileCopy.Presets=@($kept)+@($chosen)
        $profileCopy.DefaultPreset=$presetId

        # Reuse the engine's sampler validation before exposing this as the default.
        [void](Get-LocalAIPreset -ModelProfile $profileCopy -PresetId $presetId)
        $result.Profile=$profileCopy
        $result.SelectedPresetId=$presetId
        $result.SelectedPresetName=[string]$chosen.Name
        $result.SelectionStatus='Applied'
        $result.SelectionReason='All model, launch-profile, generation-profile and preset-source identity checks passed.'
        $result.SelectionSource=$selectionSource
    } catch {
        $result.SelectionStatus='IgnoredInvalid'
        $result.SelectionReason=$_.Exception.Message
    }
    return [pscustomobject]$result
}
