# Independent runtime launch-profile and generation-preset selection for the
# existing LocalAI > KoboldCpp module. Windows PowerShell 5.1 compatible.
function Get-LocalAIProfileSafeName {
    param([string]$Value)
    $safe = $Value -replace '[^A-Za-z0-9_-]','_'
    if ([string]::IsNullOrWhiteSpace($safe)) { $safe = 'Model' }
    return $safe
}
function Get-LocalAIProfileFileHash {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw ('Profile file not found: ' + $Path) }
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}
function Get-LocalAIProfileJson {
    param([string]$Path)
    try { return (Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop) }
    catch { throw ('Invalid JSON profile {0}: {1}' -f $Path,$_.Exception.Message) }
}
function Write-LocalAIProfileJsonAtomic {
    param([string]$Path,$Value)
    $dir = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $dir -PathType Container)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $tmp = $Path + '.' + [Guid]::NewGuid().ToString('N') + '.tmp'
    $json = ConvertTo-Json -InputObject $Value -Depth 30
    [System.IO.File]::WriteAllText($tmp,$json,(New-Object System.Text.UTF8Encoding($false)))
    try {
        if (Test-Path -LiteralPath $Path -PathType Leaf) {
            throw ('Refusing to overwrite an existing immutable profile: ' + $Path)
        }
        [System.IO.File]::Move($tmp,$Path)
    } finally { if (Test-Path -LiteralPath $tmp -PathType Leaf) { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue } }
}
function Get-LocalAISelectableLaunchProfiles {
    param([Parameter(Mandatory=$true)]$ModelEntry,$BaselineProfile)
    $items = New-Object System.Collections.ArrayList
    $baseline = $BaselineProfile | ConvertTo-Json -Depth 20 | ConvertFrom-Json
    if ($baseline.PSObject.Properties.Name -notcontains 'ProfileId') { $baseline | Add-Member -NotePropertyName ProfileId -NotePropertyValue 'NATIVE-BASELINE' }
    if ($baseline.PSObject.Properties.Name -notcontains 'ProfileName') { $baseline | Add-Member -NotePropertyName ProfileName -NotePropertyValue 'Native baseline' }
    if ($baseline.PSObject.Properties.Name -notcontains 'Status') { $baseline | Add-Member -NotePropertyName Status -NotePropertyValue 'BASELINE' }
    [void]$items.Add([pscustomobject]@{Profile=$baseline;Path=$ModelEntry.ProfilePath;Id=[string]$baseline.ProfileId;Name=[string]$baseline.ProfileName;Status='BASELINE';Provenance='Existing launcher starter profile; preserve as reproducible control.';Hash=(Get-LocalAIProfileFileHash -Path $ModelEntry.ProfilePath)})
    $variantRoot = Join-Path (Split-Path -Parent $ModelEntry.ProfilePath) 'Variants'
    if (Test-Path -LiteralPath $variantRoot -PathType Container) {
        foreach ($file in @(Get-ChildItem -LiteralPath $variantRoot -Filter '*.json' -File -Recurse | Sort-Object FullName)) {
            try {
                $p = Get-LocalAIProfileJson -Path $file.FullName
                if (-not [string]::Equals([string]$p.ModelFile,[string]$ModelEntry.RelativePath,[System.StringComparison]::OrdinalIgnoreCase)) { continue }
                if ([string]::IsNullOrWhiteSpace([string]$p.ProfileId) -or [string]::IsNullOrWhiteSpace([string]$p.ProfileName)) { continue }
                [void]$items.Add([pscustomobject]@{Profile=$p;Path=$file.FullName;Id=[string]$p.ProfileId;Name=[string]$p.ProfileName;Status=[string]$p.Status;Provenance=[string]$p.Provenance;Hash=(Get-LocalAIProfileFileHash -Path $file.FullName)})
            } catch { Write-KoboldLog ('Ignored invalid launch-profile variant {0}: {1}' -f $file.FullName,$_.Exception.Message) }
        }
    }
    return @($items.ToArray() | Sort-Object @{Expression={switch ([string]$_.Status) {'QUALIFIED' {0} 'PROVISIONAL' {1} 'BASELINE' {2} 'EXPERIMENTAL' {3} 'MANUAL' {4} default {5}}}},Name)
}
function Test-LocalAIKoboldLaunchProfile {
    param([Parameter(Mandatory=$true)]$Profile,[Parameter(Mandatory=$true)]$ModelEntry)
    if (-not [string]::Equals([string]$Profile.ModelFile,[string]$ModelEntry.RelativePath,[System.StringComparison]::OrdinalIgnoreCase)) { throw 'Launch profile ModelFile does not identify the selected exact GGUF.' }
    if ([string]$Profile.Backend -notin @('Vulkan','CPU')) { throw 'Backend must be Vulkan or CPU.' }
    $context = 0; if (-not [int]::TryParse([string]$Profile.ContextSize,[ref]$context) -or $context -lt 256 -or $context -gt 524288) { throw 'ContextSize must be an integer from 256 through 524288.' }
    $layers = 0; if (-not [int]::TryParse([string]$Profile.GpuLayers,[ref]$layers) -or $layers -lt -1 -or $layers -gt 999) { throw 'GpuLayers must be -1 (AutoFit) or an integer from 0 through 999.' }
    if ([string]$Profile.Host -notin @('127.0.0.1','localhost')) { throw 'Only loopback hosts are allowed.' }
    $port = 0; if (-not [int]::TryParse([string]$Profile.Port,[ref]$port) -or $port -lt 1024 -or $port -gt 65535) { throw 'Port must be an integer from 1024 through 65535.' }
    if ($null -ne $Profile.Threads -and -not [string]::IsNullOrWhiteSpace([string]$Profile.Threads)) {
        $threadCount=0; if(-not [int]::TryParse([string]$Profile.Threads,[ref]$threadCount) -or $threadCount -lt 1){throw 'Threads must be blank (central default) or a positive integer.'}
        $policyCap = [int]$policyMaxThreads
        if ($threadCount -gt $policyCap) { throw ('Threads exceeds the central LocalAI policy cap ({0}).' -f $policyCap) }
    }
    if (-not [string]::IsNullOrWhiteSpace([string]$Profile.VisionProjectorFile)) {
        $projector = Resolve-WorkspacePath -RelativePath ([string]$Profile.VisionProjectorFile)
        if (-not (Test-Path -LiteralPath $projector -PathType Leaf)) { throw ('Vision projector not found: ' + $Profile.VisionProjectorFile) }
    }
    return $true
}
function New-LocalAIManualLaunchProfile {
    param([Parameter(Mandatory=$true)]$ModelEntry,[Parameter(Mandatory=$true)]$ParentItem)
    $clone = $ParentItem.Profile | ConvertTo-Json -Depth 20 | ConvertFrom-Json
    Write-Host 'Clone and edit a launch profile. The parent and native baseline will remain unchanged.' -ForegroundColor Cyan
    $name = Read-Host 'New profile name (required)'
    if ([string]::IsNullOrWhiteSpace($name)) { throw 'A profile name is required.' }
    $contextText = Read-Host ('Context size [{0}]' -f $clone.ContextSize); if (-not [string]::IsNullOrWhiteSpace($contextText)) { $clone.ContextSize=[int]$contextText }
    $backendText = Read-Host ('Backend Vulkan or CPU [{0}]' -f $clone.Backend); if (-not [string]::IsNullOrWhiteSpace($backendText)) { $clone.Backend=$backendText.Trim() }
    if ([string]$clone.Backend -eq 'Vulkan') { $gpuText=Read-Host ('GPU layers (-1=AutoFit) [{0}]' -f $clone.GpuLayers); if (-not [string]::IsNullOrWhiteSpace($gpuText)) { $clone.GpuLayers=[int]$gpuText } }
    $threadText = Read-Host ('CPU threads (blank=central default) [{0}]' -f $clone.Threads); if (-not [string]::IsNullOrWhiteSpace($threadText)) { $clone.Threads=[int]$threadText }
    Test-LocalAIKoboldLaunchProfile -Profile $clone -ModelEntry $ModelEntry | Out-Null
    $id = 'MANUAL-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [Guid]::NewGuid().ToString('N').Substring(0,6)
    $clone | Add-Member -Force -NotePropertyName ProfileId -NotePropertyValue $id
    $clone | Add-Member -Force -NotePropertyName ProfileName -NotePropertyValue $name
    $clone | Add-Member -Force -NotePropertyName Version -NotePropertyValue 1
    $clone | Add-Member -Force -NotePropertyName ParentProfileId -NotePropertyValue ([string]$ParentItem.Id)
    $clone | Add-Member -Force -NotePropertyName Status -NotePropertyValue 'MANUAL'
    $clone | Add-Member -Force -NotePropertyName Provenance -NotePropertyValue 'User-created immutable clone; supported fields only. No prior qualification.'
    $clone | Add-Member -Force -NotePropertyName CreatedAt -NotePropertyValue (Get-Date).ToString('o')
    $clone | Add-Member -Force -NotePropertyName ProfileDiff -NotePropertyValue ([pscustomobject]@{ParentProfileId=[string]$ParentItem.Id;ContextSize=[int]$clone.ContextSize;Backend=[string]$clone.Backend;GpuLayers=[int]$clone.GpuLayers;Threads=$clone.Threads})
    $variantRoot = Join-Path (Split-Path -Parent $ModelEntry.ProfilePath) ('Variants\' + (Get-LocalAIProfileSafeName -Value $ModelEntry.File.BaseName))
    $fileName = (Get-LocalAIProfileSafeName -Value $id) + '.json'
    $path = Join-Path $variantRoot $fileName
    if (Test-Path -LiteralPath $path) { throw 'Generated profile ID collision. No profile was overwritten.' }
    Write-LocalAIProfileJsonAtomic -Path $path -Value $clone
    return [pscustomobject]@{Profile=$clone;Path=$path;Id=$id;Name=$name;Status='MANUAL';Provenance=[string]$clone.Provenance;Hash=(Get-LocalAIProfileFileHash -Path $path)}
}

function Get-LocalAIQualificationRecommendation {
    param([Parameter(Mandatory=$true)]$ModelEntry,[string]$TaskRole='')
    if([string]::IsNullOrWhiteSpace($TaskRole)){return $null}
    $indexPath=Join-Path $WorkspaceRoot 'Logs\Benchmarks\StandaloneModel\QualificationIndex.json'
    $reviewPath=Join-Path $WorkspaceRoot 'Logs\Benchmarks\StandaloneModel\QualificationReviews.json'
    if(-not(Test-Path -LiteralPath $indexPath -PathType Leaf) -or -not(Test-Path -LiteralPath $reviewPath -PathType Leaf)){return $null}
    try{
        $index=Get-Content -LiteralPath $indexPath -Raw -Encoding UTF8|ConvertFrom-Json -ErrorAction Stop
        $reviews=Get-Content -LiteralPath $reviewPath -Raw -Encoding UTF8|ConvertFrom-Json -ErrorAction Stop
        if([int]$index.SchemaVersion -ne 1 -or [string]$index.IndexId -ne 'LocalAI_Standalone_Qualification_Evidence' -or [int]$reviews.SchemaVersion -ne 1 -or [string]$reviews.ReviewId -ne 'LocalAI_Standalone_Qualification_Reviews'){return $null}
        $eligible=New-Object System.Collections.ArrayList
        foreach($record in @($index.Records)){
            if(-not [string]::Equals([string]$record.ModelFile,[string]$ModelEntry.RelativePath,[System.StringComparison]::OrdinalIgnoreCase)){continue}
            if(-not [string]::Equals([string]$record.TaskRole,$TaskRole,[System.StringComparison]::OrdinalIgnoreCase)){continue}
            $wasTruncated=$false;if($record.PSObject.Properties.Name -contains 'WasTruncated'){$wasTruncated=[bool]$record.WasTruncated}
            if([string]$record.GenerationStatus -ne 'Completed' -or [string]$record.RuntimeStability -ne 'Stable' -or $wasTruncated -or [string]$record.OutputIntegrityStatus -notin @('Complete') -or @('RawJson','NotApplicable') -notcontains [string]$record.RawFormatStatus){continue}
            if([string]$record.SchemaStatus -eq 'Fail'){continue}
            $review=@($reviews.Records|Where-Object{[string]$_.RunId -eq [string]$record.RunId})
            if($review.Count -ne 1 -or -not [bool]$review[0].ApprovedForRole -or -not [string]::Equals([string]$review[0].TaskRole,[string]$record.TaskRole,[System.StringComparison]::OrdinalIgnoreCase)){continue}
            $scores=@([double]$review[0].TaskQuality,[double]$review[0].Factuality,[double]$review[0].InstructionAdherence,[double]$review[0].Grounding)
            if(@($scores|Where-Object{$_ -lt 0 -or $_ -gt 5}).Count -gt 0){continue}
            $mean=($scores|Measure-Object -Average).Average
            [void]$eligible.Add([pscustomobject]@{RunId=[string]$record.RunId;BenchmarkId=[string]$record.BenchmarkId;LaunchProfileId=[string]$record.LaunchProfileId;LaunchProfileSHA256=[string]$record.LaunchProfileSHA256;GenerationPresetId=[string]$record.GenerationPresetId;GenerationProfileSHA256=[string]$record.GenerationProfileSHA256;Score=[double]$mean;ReviewNotes=[string]$review[0].Notes})
        }
        $groups=@($eligible|Group-Object { $_.LaunchProfileId+'|'+$_.LaunchProfileSHA256+'|'+$_.GenerationPresetId+'|'+$_.GenerationProfileSHA256 })
        $ranked=New-Object System.Collections.ArrayList
        foreach($group in $groups){
            $records=@($group.Group);$distinctRuns=@($records|Select-Object -ExpandProperty RunId -Unique);$distinctScenes=@($records|Select-Object -ExpandProperty BenchmarkId -Unique)
            $avg=($records|Measure-Object -Property Score -Average).Average
            if($distinctRuns.Count -ge 3 -and $distinctScenes.Count -ge 2 -and $avg -ge 4.0){
                [void]$ranked.Add([pscustomobject]@{LaunchProfileId=$records[0].LaunchProfileId;LaunchProfileSHA256=$records[0].LaunchProfileSHA256;GenerationPresetId=$records[0].GenerationPresetId;GenerationProfileSHA256=$records[0].GenerationProfileSHA256;EvidenceRuns=$distinctRuns.Count;DistinctScenes=$distinctScenes.Count;MeanHumanScore=[Math]::Round([double]$avg,2);RunIds=$distinctRuns})
            }
        }
        if($ranked.Count -eq 0){return $null}
        return @($ranked|Sort-Object @{Expression='MeanHumanScore';Descending=$true},@{Expression='EvidenceRuns';Descending=$true})[0]
    }catch{Write-KoboldLog ('Qualification recommendation unavailable; native baseline remains default: '+$_.Exception.Message);return $null}
}
function Add-LocalAIQualificationReview {
    param([Parameter(Mandatory=$true)]$ModelEntry,[string]$TaskRole='')
    $indexPath=Join-Path $WorkspaceRoot 'Logs\Benchmarks\StandaloneModel\QualificationIndex.json'
    if(-not(Test-Path -LiteralPath $indexPath -PathType Leaf)){Write-Host 'No standalone qualification evidence index exists yet.' -ForegroundColor Yellow;return}
    $index=Get-Content -LiteralPath $indexPath -Raw -Encoding UTF8|ConvertFrom-Json -ErrorAction Stop
    if([int]$index.SchemaVersion -ne 1 -or [string]$index.IndexId -ne 'LocalAI_Standalone_Qualification_Evidence'){throw 'Qualification evidence index identity/schema mismatch.'}
    $reviewPath=Join-Path $WorkspaceRoot 'Logs\Benchmarks\StandaloneModel\QualificationReviews.json'
    if(Test-Path -LiteralPath $reviewPath -PathType Leaf){$reviews=Get-Content -LiteralPath $reviewPath -Raw -Encoding UTF8|ConvertFrom-Json -ErrorAction Stop;if([int]$reviews.SchemaVersion -ne 1 -or [string]$reviews.ReviewId -ne 'LocalAI_Standalone_Qualification_Reviews'){throw 'Qualification review journal identity/schema mismatch.'}}
    else{$reviews=[pscustomobject]@{SchemaVersion=1;ReviewId='LocalAI_Standalone_Qualification_Reviews';Policy='Append-only human reviews. A recommendation requires at least 3 approved independent run IDs across at least 2 scenes for the exact same model, launch profile/hash, generation preset/profile hash and task role.';Records=@()}}
    $done=@($reviews.Records|ForEach-Object{[string]$_.RunId})
    $candidates=@($index.Records|Where-Object{[string]::Equals([string]$_.ModelFile,[string]$ModelEntry.RelativePath,[System.StringComparison]::OrdinalIgnoreCase) -and ($done -notcontains [string]$_.RunId) -and ([string]$_.GenerationStatus -eq 'Completed')})
    if($candidates.Count -eq 0){Write-Host 'No unreviewed completed runs are available for this exact GGUF.' -ForegroundColor Yellow;return}
    Write-Host '';Write-Host 'Completed evidence available for manual review:' -ForegroundColor Cyan
    for($i=0;$i -lt $candidates.Count;$i++){ $r=$candidates[$i];Write-Host (' {0}. {1} | {2} | launch={3} | preset={4} | role={5} | schema={6} | integrity={7}' -f ($i+1),$r.RunId,$r.BenchmarkId,$r.LaunchProfileId,$r.GenerationPresetId,$r.TaskRole,$r.SchemaStatus,$r.OutputIntegrityStatus);Write-Host ('    '+[string]$r.OutputPath) -ForegroundColor DarkGray }
    $choice=Read-Host 'Run number to review (0 cancels)';if($choice -notmatch '^\d+$' -or [int]$choice -lt 1 -or [int]$choice -gt $candidates.Count){return}
    $record=$candidates[[int]$choice-1]
    if(-not [string]::IsNullOrWhiteSpace($TaskRole) -and -not [string]::Equals([string]$record.TaskRole,$TaskRole,[System.StringComparison]::OrdinalIgnoreCase)){Write-Host 'Selected evidence was generated for a different task role; it will not qualify under the current role.' -ForegroundColor Yellow}
    if([string]$record.OutputPath -and (Test-Path -LiteralPath ([string]$record.OutputPath) -PathType Leaf)){try{Start-Process -FilePath 'notepad.exe' -ArgumentList ('"'+[string]$record.OutputPath+'"') -Wait}catch{Write-Host ('Open this evidence manually: '+$record.OutputPath) -ForegroundColor Yellow}}
    $role=Read-Host ('Reviewed task role ['+[string]$record.TaskRole+']');if([string]::IsNullOrWhiteSpace($role)){$role=[string]$record.TaskRole}
    $scores=[ordered]@{}
    foreach($field in @('TaskQuality','Factuality','InstructionAdherence','Grounding')){$raw=Read-Host ($field+' score 0-5');$v=0.0;if(-not [double]::TryParse($raw,[System.Globalization.NumberStyles]::Float,[System.Globalization.CultureInfo]::InvariantCulture,[ref]$v) -or $v -lt 0 -or $v -gt 5){throw ('Invalid '+$field+' score; review was not saved.')};$scores[$field]=$v}
    $approvedText=Read-Host 'Approve this exact configuration for the reviewed role? (Y/N)';$approved=($approvedText -match '(?i)^y$')
    $notes=Read-Host 'Review notes (required)';if([string]::IsNullOrWhiteSpace($notes)){throw 'Review notes are required; review was not saved.'}
    $new=[pscustomobject]@{ReviewId=[Guid]::NewGuid().ToString('N');RunId=[string]$record.RunId;ModelFile=[string]$record.ModelFile;LaunchProfileId=[string]$record.LaunchProfileId;LaunchProfileSHA256=[string]$record.LaunchProfileSHA256;GenerationPresetId=[string]$record.GenerationPresetId;GenerationProfileSHA256=[string]$record.GenerationProfileSHA256;BenchmarkId=[string]$record.BenchmarkId;TaskRole=$role;TaskQuality=$scores.TaskQuality;Factuality=$scores.Factuality;InstructionAdherence=$scores.InstructionAdherence;Grounding=$scores.Grounding;ApprovedForRole=$approved;Notes=$notes;ReviewedAt=(Get-Date).ToString('o')}
    $reviews.Records=@($reviews.Records)+@($new)
    $tmp=$reviewPath+'.'+[Guid]::NewGuid().ToString('N')+'.tmp';[System.IO.File]::WriteAllText($tmp,($reviews|ConvertTo-Json -Depth 40),(New-Object System.Text.UTF8Encoding($false)));if(Test-Path -LiteralPath $reviewPath -PathType Leaf){[System.IO.File]::Replace($tmp,$reviewPath,$reviewPath+'.bak')}else{[System.IO.File]::Move($tmp,$reviewPath)}
    if(Test-Path -LiteralPath ($reviewPath+'.bak') -PathType Leaf){Remove-Item -LiteralPath ($reviewPath+'.bak') -Force -ErrorAction SilentlyContinue}
    Write-Host ('Human review appended. Review ID: '+$new.ReviewId) -ForegroundColor Green
}
function Show-LocalAIResolvedConfigurationSummary {
    param($ModelEntry,$LaunchItem,$GenerationItem,[string]$RuntimeExecutablePath='',[string]$TaskRole='')
    $version='Unknown';if($RuntimeExecutablePath -and (Test-Path -LiteralPath $RuntimeExecutablePath -PathType Leaf)){try{$version=[System.Diagnostics.FileVersionInfo]::GetVersionInfo($RuntimeExecutablePath).FileVersion}catch{}}
    Write-Host '';Write-Host 'Resolved LocalAI launch configuration' -ForegroundColor Cyan
    Write-Host ('Exact GGUF: {0} ({1:N0} bytes)' -f $ModelEntry.RelativePath,[long]$ModelEntry.File.Length)
    Write-Host ('Runtime: KoboldCpp {0}; executable={1}' -f $version,$RuntimeExecutablePath)
    Write-Host ('Launch profile: {0} [{1}] status={2}' -f $LaunchItem.Name,$LaunchItem.Id,$LaunchItem.Status)
    Write-Host ('  Backend={0}; context={1}; GPU layers={2}; CPU threads={3}; host={4}; port={5}' -f $LaunchItem.Profile.Backend,$LaunchItem.Profile.ContextSize,$LaunchItem.Profile.GpuLayers,$LaunchItem.Profile.Threads,$LaunchItem.Profile.Host,$LaunchItem.Profile.Port)
    Write-Host ('  Profile SHA256: '+$LaunchItem.Hash)
    if($GenerationItem){Write-Host ('Generation: {0} [{1}] status={2}' -f $GenerationItem.Name,$GenerationItem.Id,$GenerationItem.Status);Write-Host ('  Sampler parameters: '+($GenerationItem.Preset.Parameters|ConvertTo-Json -Compress -Depth 8));Write-Host ('  Template/thinking controls: not modified or verified by this selector.')}
    else{Write-Host 'Generation preset: not selected in coordinator mode; the calling pipeline supplies its own registry preset.'}
    Write-Host ('Task role: '+$TaskRole)
    $recommendation=Get-LocalAIQualificationRecommendation -ModelEntry $ModelEntry -TaskRole $TaskRole
    if($recommendation){Write-Host ('Reviewed recommendation for this task role: {0} + {1}; mean human score {2}/5 across {3} reviewed runs.' -f $recommendation.LaunchProfileId,$recommendation.GenerationPresetId,$recommendation.MeanHumanScore,$recommendation.EvidenceRuns) -ForegroundColor Green}
    else{Write-Host 'No exact-configuration recommendation has enough reviewed evidence. Native baseline remains the control; PROVISIONAL labels are not qualifications.' -ForegroundColor Yellow}
    $answer=Read-Host 'Type LOAD to start this exact configuration; anything else cancels'
    if($answer -cne 'LOAD'){throw 'Model load cancelled; no runtime process was changed.'}
}

function Select-LocalAIRuntimeLaunchProfile {
    param([Parameter(Mandatory=$true)]$ModelEntry,$BaselineProfile,[string]$RequestedPath='',[string]$TaskRole='')
    $items = @(Get-LocalAISelectableLaunchProfiles -ModelEntry $ModelEntry -BaselineProfile $BaselineProfile)
    $recommendation = Get-LocalAIQualificationRecommendation -ModelEntry $ModelEntry -TaskRole $TaskRole
    if ($recommendation) {
        $best=@($items | Where-Object { [string]$_.Id -eq [string]$recommendation.LaunchProfileId -and [string]$_.Hash -eq [string]$recommendation.LaunchProfileSHA256 })
        if($best.Count -eq 1){$items=@($best)+@($items | Where-Object { -not ([string]$_.Id -eq [string]$recommendation.LaunchProfileId -and [string]$_.Hash -eq [string]$recommendation.LaunchProfileSHA256) })}
    }
    if (-not [string]::IsNullOrWhiteSpace($RequestedPath)) {
        if ([System.IO.Path]::IsPathRooted($RequestedPath)) { $requested=[System.IO.Path]::GetFullPath($RequestedPath) } else { $requested=[System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot $RequestedPath)) }
        $matches = @($items | Where-Object { [string]::Equals([System.IO.Path]::GetFullPath([string]$_.Path),$requested,[System.StringComparison]::OrdinalIgnoreCase) })
        if ($matches.Count -ne 1) { throw 'Requested launch profile path does not uniquely match a profile for the exact model.' }
        Test-LocalAIKoboldLaunchProfile -Profile $matches[0].Profile -ModelEntry $ModelEntry | Out-Null
        return $matches[0]
    }
    while ($true) {
        Write-Host ''; Write-Host ('Runtime launch profiles for {0}' -f $ModelEntry.File.Name) -ForegroundColor Cyan
        if($recommendation){Write-Host ('Human-reviewed recommendation: '+$recommendation.LaunchProfileId+' + '+$recommendation.GenerationPresetId+' ('+$recommendation.MeanHumanScore+'/5; '+$recommendation.EvidenceRuns+' runs)') -ForegroundColor Green}else{Write-Host 'No reviewed evidence currently qualifies a launch/preset recommendation for this role; baseline remains the control.' -ForegroundColor Yellow}
        for ($i=0;$i -lt $items.Count;$i++) {
            $p=$items[$i]
            $tag='';if($recommendation -and [string]$recommendation.LaunchProfileId -eq [string]$p.Id -and [string]$recommendation.LaunchProfileSHA256 -eq [string]$p.Hash){$tag=' [REVIEWED ROLE CANDIDATE]'}
            Write-Host (' {0}. {1} [{2}]{7}  ctx={3}; backend={4}; GPU layers={5}; threads={6}' -f ($i+1),$p.Name,$p.Status,$p.Profile.ContextSize,$p.Profile.Backend,$p.Profile.GpuLayers,$p.Profile.Threads,$tag)
            Write-Host ('    {0}' -f $p.Provenance) -ForegroundColor DarkGray
        }
        Write-Host (' {0}. Clone and edit selected profile' -f ($items.Count+1)); Write-Host ' R. Review an existing benchmark run'; Write-Host ' 0. Back'
        $choice=Read-Host 'Launch profile number'
        if($choice -match '(?i)^r$'){Add-LocalAIQualificationReview -ModelEntry $ModelEntry -TaskRole $TaskRole;continue}
        if ($choice -eq '0') { return $null }
        if ($choice -notmatch '^\d+$') { Write-Host 'Invalid selection.' -ForegroundColor Yellow; continue }
        $index=[int]$choice-1
        if ($index -eq $items.Count) { $parent=Select-LocalAIRuntimeLaunchProfile -ModelEntry $ModelEntry -BaselineProfile $BaselineProfile -TaskRole $TaskRole; if ($null -ne $parent) { $created=New-LocalAIManualLaunchProfile -ModelEntry $ModelEntry -ParentItem $parent; $items+= $created }; continue }
        if ($index -lt 0 -or $index -ge $items.Count) { Write-Host 'Invalid selection.' -ForegroundColor Yellow; continue }
        Test-LocalAIKoboldLaunchProfile -Profile $items[$index].Profile -ModelEntry $ModelEntry | Out-Null
        return $items[$index]
    }
}
function Get-LocalAISelectedGenerationProfile {
    param([Parameter(Mandatory=$true)]$ModelEntry)
    $engine = Join-Path $WorkspaceRoot 'Launcher\Engine\PipelineEngine.ps1'
    if (-not (Test-Path -LiteralPath $engine -PathType Leaf)) { throw 'PipelineEngine.ps1 is required to resolve model-specific generation presets.' }
    . $engine
    $context = [pscustomobject]@{ModelFile=[string]$ModelEntry.RelativePath}
    return (Get-LocalAIModelGenerationProfile -WorkspaceRoot $WorkspaceRoot -ModelContext $context)
}
function Test-LocalAIGenerationPresetParameters {
    param([Parameter(Mandatory=$true)]$Parameters)
    $allowed=@('temperature','top_p','top_k','min_p','rep_pen','rep_pen_range','presence_penalty','frequency_penalty')
    $props=@($Parameters.PSObject.Properties)
    if($props.Count -eq 0){throw 'At least one supported sampler parameter is required.'}
    foreach($prop in $props){
        if($allowed -notcontains [string]$prop.Name){throw ('Unsupported generation parameter: '+[string]$prop.Name)}
        if($null -eq $prop.Value -or $prop.Value -is [bool]){throw ('Sampler parameter must be numeric: '+[string]$prop.Name)}
        $value=0.0
        $raw=[System.Convert]::ToString($prop.Value,[System.Globalization.CultureInfo]::InvariantCulture)
        if(-not [double]::TryParse($raw,[System.Globalization.NumberStyles]::Float,[System.Globalization.CultureInfo]::InvariantCulture,[ref]$value) -or [double]::IsNaN($value) -or [double]::IsInfinity($value)){throw ('Invalid finite numeric value for '+[string]$prop.Name)}
        switch([string]$prop.Name){
            'temperature' {if($value -lt 0 -or $value -gt 2){throw 'temperature must be within 0..2.'}}
            'top_p' {if($value -le 0 -or $value -gt 1){throw 'top_p must be within (0..1].'}}
            'top_k' {if($value -lt 0 -or $value -gt 1000 -or [Math]::Floor($value) -ne $value){throw 'top_k must be an integer within 0..1000.'}}
            'min_p' {if($value -lt 0 -or $value -gt 1){throw 'min_p must be within 0..1.'}}
            'rep_pen' {if($value -le 0 -or $value -gt 3){throw 'rep_pen must be within (0..3].'}}
            'rep_pen_range' {if($value -lt 0 -or $value -gt 32768 -or [Math]::Floor($value) -ne $value){throw 'rep_pen_range must be an integer within 0..32768.'}}
            'presence_penalty' {if($value -lt -2 -or $value -gt 2){throw 'presence_penalty must be within -2..2.'}}
            'frequency_penalty' {if($value -lt -2 -or $value -gt 2){throw 'frequency_penalty must be within -2..2.'}}
        }
    }
    return $true
}
function New-LocalAIManualGenerationPreset {
    param([Parameter(Mandatory=$true)]$ModelEntry,[Parameter(Mandatory=$true)]$Profile)
    $supported=@('temperature','top_p','top_k','min_p','rep_pen','rep_pen_range','presence_penalty','frequency_penalty')
    $parent=@($Profile.Profile.Presets|Where-Object{[string]$_.Status -match '(?i)^(native|baseline|observed|qualified)$'}|Select-Object -First 1)
    $parentPreset=if($parent.Count -gt 0){$parent[0]}else{@($Profile.Profile.Presets|Select-Object -First 1)[0]}
    $values=[ordered]@{}
    foreach($key in $supported){$inherited=$null;$hasInherited=$false;if($parentPreset -and $parentPreset.Parameters -and $parentPreset.Parameters.PSObject.Properties.Name -contains $key){$inherited=$parentPreset.Parameters.$key;$hasInherited=$true};$label=if($hasInherited){'ENTER=keep '+[string]$inherited+'; -=omit; or enter new value'}else{'ENTER=omit; or enter new value'};$text=Read-Host ($key+' ('+$label+')');if([string]::IsNullOrWhiteSpace($text)){if($hasInherited){$values[$key]=$inherited}}elseif($text -ne '-'){$value=0.0;if(-not [double]::TryParse($text,[System.Globalization.NumberStyles]::Float,[System.Globalization.CultureInfo]::InvariantCulture,[ref]$value)){throw ('Invalid invariant numeric value for '+$key)};$values[$key]=$value}}
    if($values.Count -eq 0){throw 'At least one supported sampler parameter is required.'}
    Test-LocalAIGenerationPresetParameters -Parameters ([pscustomobject]$values) | Out-Null
    $name=Read-Host 'Manual preset name';if([string]::IsNullOrWhiteSpace($name)){throw 'Preset name is required.'}
    $id='MANUAL-'+(Get-Date -Format 'yyyyMMdd-HHmmss')+'-'+[Guid]::NewGuid().ToString('N').Substring(0,6)
    $preset=[pscustomobject]@{Id=$id;Name=$name;Description='User-created clone of a model-specific generation preset; request-level sampler parameters only.';Status='MANUAL';Provenance=('Cloned from generation profile '+[string]$Profile.Profile.Id+' and preset '+[string]$parentPreset.Id+'; created '+(Get-Date).ToString('o'));Notes='No claim that template/Jinja/thinking settings were changed.';ParentPresetId=[string]$parentPreset.Id;Parameters=[pscustomobject]$values}
    $variantRoot=Join-Path (Split-Path -Parent ([string]$Profile.Path)) 'Variants'
    $dir=Join-Path $variantRoot (Get-LocalAIProfileSafeName -Value ([string]$Profile.Profile.Id))
    $path=Join-Path $dir ($id+'.json')
    $sidecar=[pscustomobject]@{SchemaVersion=1;Id=$id;ModelFile=[string]$ModelEntry.RelativePath;ParentProfileId=[string]$Profile.Profile.Id;ParentProfilePath=[string]$Profile.Path;ParentProfileSHA256=(Get-LocalAIProfileFileHash -Path ([string]$Profile.Path));ParentPresetId=[string]$parentPreset.Id;Preset=$preset;CreatedAt=(Get-Date).ToString('o')}
    Write-LocalAIProfileJsonAtomic -Path $path -Value $sidecar
    return [pscustomobject]@{Preset=$preset;Path=$path;Id=$id;Name=$name;Status='MANUAL';Provenance=[string]$preset.Provenance;SidecarSHA256=(Get-LocalAIProfileFileHash -Path $path)}
}
function Get-LocalAIBenchmarkGenerationPresetItems {
    param([Parameter(Mandatory=$true)]$ModelEntry,$ProfileDefinition)
    $items=New-Object System.Collections.ArrayList
    $registryPath=Join-Path $WorkspaceRoot 'Config\Benchmarks\Standalone\Registry.json'
    if(-not(Test-Path -LiteralPath $registryPath -PathType Leaf)){return @()}
    $registry=Get-LocalAIProfileJson -Path $registryPath
    $packs=@($registry.Models|Where-Object{[string]$_.ProfileId -eq [string]$ProfileDefinition.Profile.Id})
    if($packs.Count -ne 1){return @()}
    $pack=$packs[0]
    foreach($preset in @($pack.Presets)){
        [void]$items.Add([pscustomobject]@{Preset=$preset;Source='StandaloneRegistry';Path=$null})
    }
    $nightlyPath=Join-Path $WorkspaceRoot 'Config\Benchmarks\Standalone\NightlyExperimentPlan.json'
    if(Test-Path -LiteralPath $nightlyPath -PathType Leaf){
        $nightly=Get-LocalAIProfileJson -Path $nightlyPath
        $conditions=@($nightly.ModelConditions|Where-Object{[string]$_.ModelId -eq [string]$pack.ModelId})
        if($conditions.Count -eq 1){
            foreach($spec in @($conditions[0].SpeculativeA,$conditions[0].SpeculativeB)){
                if($null -ne $spec -and -not [string]::IsNullOrWhiteSpace([string]$spec.PresetId)){
                    $preset=[pscustomobject]@{Id=[string]$spec.PresetId;Name=[string]$spec.Name;Description='Nightly speculative sampler hypothesis; unqualified.';Status='SPECULATIVE';Provenance=('Nightly plan hypothesis: '+[string]$spec.Hypothesis);Hypothesis=[string]$spec.Hypothesis;ExpectedBenefit=[string]$spec.ExpectedBenefit;AnticipatedFailureMode=[string]$spec.FailureMode;Parameters=$spec.Parameters}
                    if(@($items|Where-Object{[string]$_.Preset.Id -eq [string]$preset.Id}).Count -eq 0){[void]$items.Add([pscustomobject]@{Preset=$preset;Source='NightlyPlan';Path=$null})}
                }
            }
        }
    }
    return @($items.ToArray())
}
function New-LocalAIRegistryPresetSidecar {
    param([Parameter(Mandatory=$true)]$ModelEntry,$ProfileDefinition,[Parameter(Mandatory=$true)]$Preset)
    $profileHash=Get-LocalAIProfileFileHash -Path ([string]$ProfileDefinition.Path)
    $variantRoot=Join-Path (Split-Path -Parent ([string]$ProfileDefinition.Path)) 'Variants'
    $dir=Join-Path $variantRoot (Get-LocalAIProfileSafeName -Value ([string]$ProfileDefinition.Profile.Id))
    $path=Join-Path $dir ((Get-LocalAIProfileSafeName -Value ([string]$Preset.Id))+'.json')
    if(Test-Path -LiteralPath $path -PathType Leaf){
        $existing=Get-LocalAIProfileJson -Path $path
        if(-not [string]::Equals([string]$existing.ModelFile,[string]$ModelEntry.RelativePath,[System.StringComparison]::OrdinalIgnoreCase) -or
           -not [string]::Equals([string]$existing.ParentProfileSHA256,$profileHash,[System.StringComparison]::OrdinalIgnoreCase) -or
           -not [string]::Equals([string]$existing.Id,[string]$Preset.Id,[System.StringComparison]::OrdinalIgnoreCase) -or
           (ConvertTo-Json -InputObject $existing.Preset.Parameters -Depth 10 -Compress) -cne (ConvertTo-Json -InputObject $Preset.Parameters -Depth 10 -Compress)){
            throw ('Existing generation preset sidecar conflicts with this registered preset; refusing to overwrite: '+$path)
        }
        return [pscustomobject]@{Path=$path;SHA256=(Get-LocalAIProfileFileHash -Path $path)}
    }
    $sidecar=[pscustomobject]@{SchemaVersion=1;Id=[string]$Preset.Id;ModelFile=[string]$ModelEntry.RelativePath;ParentProfileId=[string]$ProfileDefinition.Profile.Id;ParentProfilePath=[string]$ProfileDefinition.Path;ParentProfileSHA256=$profileHash;ParentPresetId='StandaloneRegistry';Preset=$Preset;CreatedAt=(Get-Date).ToString('o')}
    Write-LocalAIProfileJsonAtomic -Path $path -Value $sidecar
    return [pscustomobject]@{Path=$path;SHA256=(Get-LocalAIProfileFileHash -Path $path)}
}
function Select-LocalAIGenerationPreset {
    param([Parameter(Mandatory=$true)]$ModelEntry,$ProfileDefinition,[string]$TaskRole='',$LaunchItem=$null)
    $profile=$ProfileDefinition.Profile
    $recommendation=Get-LocalAIQualificationRecommendation -ModelEntry $ModelEntry -TaskRole $TaskRole
    $items=New-Object System.Collections.ArrayList
    foreach($preset in @($profile.Presets)){
        [void]$items.Add([pscustomobject]@{Preset=$preset;Source='Native';Path=[string]$ProfileDefinition.Path})
    }
    foreach($candidate in @(Get-LocalAIBenchmarkGenerationPresetItems -ModelEntry $ModelEntry -ProfileDefinition $ProfileDefinition)){
        if(@($items|Where-Object{[string]$_.Preset.Id -eq [string]$candidate.Preset.Id}).Count -eq 0){[void]$items.Add($candidate)}
    }
    $variantRoot=Join-Path (Split-Path -Parent ([string]$ProfileDefinition.Path)) 'Variants'
    if(Test-Path -LiteralPath $variantRoot -PathType Container){
      foreach($sidecarFile in @(Get-ChildItem -LiteralPath $variantRoot -Filter '*.json' -File -Recurse | Sort-Object FullName)){
        try{
          $sidecar=Get-LocalAIProfileJson -Path $sidecarFile.FullName
          $currentParentHash=Get-LocalAIProfileFileHash -Path ([string]$ProfileDefinition.Path)
          if([string]::Equals([string]$sidecar.ModelFile,[string]$ModelEntry.RelativePath,[System.StringComparison]::OrdinalIgnoreCase) -and
             [string]::Equals([string]$sidecar.ParentProfileId,[string]$profile.Id,[System.StringComparison]::OrdinalIgnoreCase) -and
             [string]::Equals([System.IO.Path]::GetFullPath([string]$sidecar.ParentProfilePath),[System.IO.Path]::GetFullPath([string]$ProfileDefinition.Path),[System.StringComparison]::OrdinalIgnoreCase) -and
             [string]::Equals([string]$sidecar.ParentProfileSHA256,$currentParentHash,[System.StringComparison]::OrdinalIgnoreCase) -and $sidecar.Preset -and
             @($items|Where-Object{[string]$_.Preset.Id -eq [string]$sidecar.Preset.Id}).Count -eq 0){
                [void]$items.Add([pscustomobject]@{Preset=$sidecar.Preset;Source='Sidecar';Path=$sidecarFile.FullName})
          }
        }catch{}
      }
    }
    $items=@($items.ToArray() | Sort-Object @{Expression={switch ([string]$_.Preset.Status) {'Qualified' {0} 'PROVISIONAL' {1} 'Baseline' {2} 'Observed' {2} 'Experimental' {3} 'SPECULATIVE' {4} 'MANUAL' {5} default {6}}}},@{Expression={if($recommendation -and $LaunchItem -and [string]$recommendation.LaunchProfileId -eq [string]$LaunchItem.Id -and [string]$recommendation.LaunchProfileSHA256 -eq [string]$LaunchItem.Hash -and [string]$recommendation.GenerationPresetId -eq [string]$_.Preset.Id){0}else{1}}},@{Expression={$_.Preset.Name}})
    while($true){
      Write-Host '';Write-Host ('Generation presets for {0}' -f $profile.Name) -ForegroundColor Cyan
      if($recommendation -and $LaunchItem -and [string]$recommendation.LaunchProfileId -eq [string]$LaunchItem.Id -and [string]$recommendation.LaunchProfileSHA256 -eq [string]$LaunchItem.Hash){Write-Host ('Human-reviewed role candidate: '+$recommendation.GenerationPresetId+' ('+$recommendation.MeanHumanScore+'/5; '+$recommendation.EvidenceRuns+' runs)') -ForegroundColor Green}
      for($i=0;$i -lt $items.Count;$i++){
        $item=$items[$i];$p=$item.Preset;$tag=''
        if($recommendation -and $LaunchItem -and [string]$recommendation.LaunchProfileId -eq [string]$LaunchItem.Id -and [string]$recommendation.LaunchProfileSHA256 -eq [string]$LaunchItem.Hash -and [string]$recommendation.GenerationPresetId -eq [string]$p.Id){$tag=' [REVIEWED ROLE CANDIDATE]'}
        Write-Host (' {0}. {1} [{2}] ({3}){4}' -f ($i+1),$p.Name,$p.Status,$item.Source,$tag)
        Write-Host ('    {0}' -f $p.Provenance) -ForegroundColor DarkGray
      }
      Write-Host (' {0}. Clone/create manual generation preset' -f ($items.Count+1));Write-Host ' 0. Back'
      $choice=Read-Host 'Generation preset number';if($choice -eq '0'){return $null};if($choice -notmatch '^\d+$'){Write-Host 'Invalid selection.' -ForegroundColor Yellow;continue};$idx=[int]$choice-1
      if($idx -eq $items.Count){$manual=New-LocalAIManualGenerationPreset -ModelEntry $ModelEntry -Profile $ProfileDefinition;return [pscustomobject]@{Preset=$manual.Preset;Path=$manual.Path;Id=$manual.Id;Name=$manual.Name;Status=$manual.Status;Provenance=$manual.Provenance;TaskRole=$TaskRole}}
      if($idx -lt 0 -or $idx -ge $items.Count){Write-Host 'Invalid selection.' -ForegroundColor Yellow;continue}
      $selected=$items[$idx];$preset=$selected.Preset
      if([string]$preset.Status -eq 'NotConfigured'){Write-Host 'This preset is not configured and cannot be selected.' -ForegroundColor Yellow;continue}
      try{Test-LocalAIGenerationPresetParameters -Parameters $preset.Parameters | Out-Null}catch{Write-Host ('Preset rejected: '+$_.Exception.Message) -ForegroundColor Yellow;continue}
      $selectedPath=[string]$selected.Path
      if([string]$selected.Source -in @('StandaloneRegistry','NightlyPlan')){
        try{$saved=New-LocalAIRegistryPresetSidecar -ModelEntry $ModelEntry -ProfileDefinition $ProfileDefinition -Preset $preset;$selectedPath=[string]$saved.Path}catch{Write-Host ('Preset sidecar rejected: '+$_.Exception.Message) -ForegroundColor Yellow;continue}
      }
      return [pscustomobject]@{Preset=$preset;Path=$selectedPath;Id=[string]$preset.Id;Name=[string]$preset.Name;Status=[string]$preset.Status;Provenance=[string]$preset.Provenance;TaskRole=$TaskRole}
    }
}
function Save-LocalAISelectedModelConfiguration {
    param($ModelEntry,$LaunchItem,$GenerationItem)
    $stateRoot=Join-Path $WorkspaceRoot 'Launcher\State';if(-not(Test-Path -LiteralPath $stateRoot -PathType Container)){New-Item -ItemType Directory -Path $stateRoot -Force|Out-Null}
    $path=Join-Path $stateRoot 'SelectedModelConfiguration.json'
    $record=[pscustomobject]@{SchemaVersion=1;SelectedAt=(Get-Date).ToString('o');ModelFile=[string]$ModelEntry.RelativePath;ModelLength=[long]$ModelEntry.File.Length;ModelLastWriteTime=$ModelEntry.File.LastWriteTime.ToString('o');LaunchProfileId=[string]$LaunchItem.Id;LaunchProfilePath=[string]$LaunchItem.Path;LaunchProfileSHA256=[string]$LaunchItem.Hash;LaunchProfileStatus=[string]$LaunchItem.Status;GenerationProfileId=[string]$GenerationItem.ProfileId;GenerationProfilePath=[string]$GenerationItem.ProfilePath;GenerationProfileSHA256=[string]$GenerationItem.ProfileSHA256;GenerationPresetId=[string]$GenerationItem.Id;GenerationPresetName=[string]$GenerationItem.Name;GenerationPresetStatus=[string]$GenerationItem.Status;GenerationPresetParameters=$GenerationItem.Preset.Parameters;GenerationPresetSidecarPath=[string]$GenerationItem.Path;GenerationPresetSidecarSHA256=$(if($GenerationItem.Path -and (Test-Path -LiteralPath ([string]$GenerationItem.Path) -PathType Leaf)){Get-LocalAIProfileFileHash -Path ([string]$GenerationItem.Path)}else{''});TaskRole=[string]$GenerationItem.TaskRole;ThinkingModeStatus='Not controlled by this launcher; inherited template state remains unverified.'}
    $tmp=$path+'.'+[Guid]::NewGuid().ToString('N')+'.tmp';[System.IO.File]::WriteAllText($tmp,($record|ConvertTo-Json -Depth 30),(New-Object System.Text.UTF8Encoding($false)));Move-Item -LiteralPath $tmp -Destination $path -Force
    return $path
}
function Invoke-LocalAISingleModelSelectionFlow {
    param([Parameter(Mandatory=$true)]$ModelEntry,$BaselineProfile,[string]$RequestedLaunchProfilePath='')
    $role=Read-Host 'Target role (use exact label when applicable: Structured extraction and evidence auditing; Chronology, planning and uncertainty tracking; Evidence adjudication and synthesis; Causal analysis and hypothesis testing; Constrained prose, dialogue and revision. Or enter RPG GM/general.)'
    $launch=Select-LocalAIRuntimeLaunchProfile -ModelEntry $ModelEntry -BaselineProfile $BaselineProfile -RequestedPath $RequestedLaunchProfilePath -TaskRole $role
    if($null -eq $launch){return $null}
    $genProfile=Get-LocalAISelectedGenerationProfile -ModelEntry $ModelEntry
    $gen=Select-LocalAIGenerationPreset -ModelEntry $ModelEntry -ProfileDefinition $genProfile -TaskRole $role -LaunchItem $launch
    if($null -eq $gen){return $null}
    $presetRecord=[pscustomobject]@{ProfileId=[string]$genProfile.Profile.Id;ProfilePath=[string]$genProfile.Path;ProfileSHA256=(Get-LocalAIProfileFileHash -Path ([string]$genProfile.Path));Preset=$gen.Preset;Id=$gen.Id;Name=$gen.Name;Status=$gen.Status;Path=$gen.Path;TaskRole=$role}
    return [pscustomobject]@{Launch=$launch;Generation=$presetRecord;TaskRole=$role}
}
