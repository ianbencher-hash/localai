[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$WorkspaceRoot,
    [Parameter(Mandatory=$true)][string]$ModuleRoot
)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$WorkspaceRoot=[System.IO.Path]::GetFullPath($WorkspaceRoot)
$campaignRoot=Join-Path $WorkspaceRoot 'Config\Benchmarks\Campaigns'
$statePath=Join-Path $WorkspaceRoot 'Launcher\State\IntegratedCampaignState_v0510.json'
$reportRoot=Join-Path $WorkspaceRoot 'Logs\Benchmarks\CampaignReview'
function Get-Json([string]$Path){
    if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){return $null}
    try{return (Get-Content -LiteralPath $Path -Raw -Encoding UTF8|ConvertFrom-Json)}catch{throw ('Invalid campaign JSON {0}: {1}' -f $Path,$_.Exception.Message)}
}
function Get-ManifestStatus([string]$FileName){
    $path=Join-Path $campaignRoot $FileName
    $m=Get-Json $path
    if($null -eq $m){return [pscustomobject]@{Name=$FileName;Status='Missing';Jobs=0;Path=$path}}
    $jobs=@()
    if($m.PSObject.Properties.Name -contains 'Jobs'){$jobs=@($m.Jobs)}
    $states=@{}
    foreach($job in $jobs){$status=[string]$job.Status;if(-not $states.ContainsKey($status)){$states[$status]=0};$states[$status]++}
    $declaredJobs=[int]$jobs.Count
    if($m.PSObject.Properties.Name -contains 'DeclaredJobCount'){$declaredJobs=[int]$m.DeclaredJobCount}
    return [pscustomobject]@{Name=$FileName;Status=[string]$m.Status;Jobs=[int]$jobs.Count;DeclaredJobs=$declaredJobs;States=$states;Path=$path;CampaignId=[string]$m.CampaignId}
}
function Show-CampaignReadiness {
    Clear-Host
    Write-Host 'INTEGRATED BENCHMARK CAMPAIGN READINESS' -ForegroundColor Cyan
    Write-Host 'No queue is started from this menu. Gated means a prerequisite or human approval remains.' -ForegroundColor DarkGray
    $names=@(
      'InitialStandalone18_SourceRecovery_v0.1.json',
      'LegacyTargetedCore42_v0.5.1.json',
      'NemotronConditionalOneFactor6_v0.5.1.json',
      'Qwen36_1.8.8_SemanticPilot7_v0.5.1.json',
      'Qwen36_1.8.8_FullMatrix48_v0.5.1.json',
      'Qwen36_1.8.9_SemanticPilot7_v0.5.1.json',
      'Qwen36_1.8.9_FullMatrix48_v0.5.1.json',
      'Qwen4_RuntimeEntry_v0.5.1.json',
      'Qwen4_SemanticPilot7_v0.5.1.json',
      'Qwen4_FullMatrix48_v0.5.1.json',
      'PipelineP0CausalMatchedRepeats6_v0.1.json',
      'PipelineSemanticPhiDisposition_v0.1.json'
    )
    foreach($name in $names){
        $item=Get-ManifestStatus $name
        Write-Host ('{0,-52} {1,-42} {2,3}/{3,3}' -f $item.Name,$item.Status,$item.Jobs,$item.DeclaredJobs)
        if($item.States){Write-Host ('    Job states: '+(($item.States.GetEnumerator()|Sort-Object Name|ForEach-Object{'{0}={1}' -f $_.Name,$_.Value}) -join ', ')) -ForegroundColor DarkGray}
    }
    Write-Host ''
    Write-Host 'Next gates:' -ForegroundColor Yellow
    Write-Host '  - Recover exact first-wave standalone 18 job definitions. Current source lane is empty by design.'
    Write-Host '  - Run corrected RustingStrata 1.8.8 96-token visible smoke (3/3) after target module installation.'
    Write-Host '  - Demonstrate exact Qwen OpenAI chat-template token parity before semantic dispatch.'
    Write-Host '  - Obtain target-measured context approval for 6144 Kestrel stages.'
    Write-Host '  - Review pilot results with Orchestrator before opening either 48-generation Qwen matrix.'
    Write-Host ''
    [void](Read-Host 'Press Enter to return')
}
function Write-ReviewLastCampaign {
    if(-not(Test-Path -LiteralPath $reportRoot -PathType Container)){New-Item -ItemType Directory -Path $reportRoot -Force|Out-Null}
    $state=Get-Json $statePath
    $report=[ordered]@{
        SchemaVersion=1;CreatedAtUtc=[DateTime]::UtcNow.ToString('o')
        ReviewSource='IntegratedCampaignState_v0510.json when present; otherwise historical v0.16.0 checkpoint'
        NewCampaignStateFound=($null -ne $state)
        Status=if($state){[string]$state.Status}else{'ReviewHistoricalCampaign'}
        Jobs=@();Counts=@{};ModelStageGenerations=$null;PlannedModelStageGenerations=51;RunIds=@();CampaignStatePath=$statePath
        HistoricalPipelineStatePath=(Join-Path $WorkspaceRoot 'Archive\BenchmarkCampaign_v0160\State\PipelineBenchmarkCampaign_v0160.json')
        HistoricalPipelineReview='18 pipeline cells, 12 completed, 6 failed, 51 planned serial model-stage generations. P0/P1/P2 are screening sampler conditions, not repetitions.'
        Gates=@(
          'Initial standalone 18 source recovery is unresolved.',
          'Legacy targeted 42 is prepared but target strict-fit/profile checks are pending.',
          'Qwen3.6 1.8.8 corrected smoke and exact chat-template token parity are required.',
          'Qwen3.6 1.8.9 technical smoke passed but semantic pilot remains gated.',
          'Qwen4 model/PLE lifecycle has not passed on target.',
          'Kestrel 6144-context stages remain held pending measured memory approval.',
          'Qwen 48-generation matrices remain gated until seven-request pilots are reviewed with Orchestrator.'
        )
        NextAvailableAction='Review lane readiness; do not start gated queues.'
    }
    $reviewState=$state
    if($null -eq $reviewState -and (Test-Path -LiteralPath $report.HistoricalPipelineStatePath -PathType Leaf)){
        $reviewState=Get-Json $report.HistoricalPipelineStatePath
        $report.ReviewSource='Archived immutable v0.16.0 campaign checkpoint; no new integrated campaign has run in this workspace.'
        $report.Status='HistoricalPipelineCompletedWithFailures'
    }
    if($null -ne $reviewState){
        $jobs=@();if($reviewState.PSObject.Properties.Name -contains 'Jobs'){$jobs=@($reviewState.Jobs)}
        $counts=@{}
        foreach($job in $jobs){$st=[string]$job.Status;if(-not $counts.ContainsKey($st)){$counts[$st]=0};$counts[$st]++}
        $report.Jobs=$jobs
        $report.Counts=$counts
        if($reviewState.PSObject.Properties.Name -contains 'ModelStageGenerations'){$report.ModelStageGenerations=[int]$reviewState.ModelStageGenerations}
        $report.RunIds=@($jobs|ForEach-Object{[string]$_.RunId}|Where-Object{$_}|Select-Object -Unique)
        if($null -eq $state){$report.NextAvailableAction='Review the 12 completed v0.16.0 outputs. Six Kestrel cells failed and must not be bulk-rerun. See the v0.16.1 held repair definitions.'}
        else{$report.NextAvailableAction='Continue only the next status-eligible lane after its recorded prerequisites pass.'}
    }
    $jsonPath=Join-Path $reportRoot 'Review_Last_Campaign.json'
    $mdPath=Join-Path $reportRoot 'Review_Last_Campaign.md'
    $report|ConvertTo-Json -Depth 30|Set-Content -LiteralPath $jsonPath -Encoding UTF8
    $lines=New-Object System.Collections.ArrayList
    [void]$lines.Add('# Review Last Campaign')
    [void]$lines.Add('')
    [void]$lines.Add(('Created UTC: '+$report.CreatedAtUtc))
    [void]$lines.Add(('Status: '+$report.Status))
    [void]$lines.Add(('New integrated state found: '+$report.NewCampaignStateFound))
    [void]$lines.Add(('Model-stage generations: '+$report.ModelStageGenerations))
    [void]$lines.Add(('RunIds: '+(@($report.RunIds) -join ', ')))
    [void]$lines.Add('')
    [void]$lines.Add('## Counts')
    if($report.Counts.Count -eq 0){[void]$lines.Add('No new integrated campaign state exists. Historical run evidence is preserved separately.')}
    else{foreach($entry in $report.Counts.GetEnumerator()){[void]$lines.Add(('{0}: {1}' -f $entry.Name,$entry.Value))}}
    [void]$lines.Add('')
    [void]$lines.Add('## Gates')
    foreach($gate in $report.Gates){[void]$lines.Add('- '+$gate)}
    [void]$lines.Add('')
    [void]$lines.Add('## Next action')
    [void]$lines.Add([string]$report.NextAvailableAction)
    [void]$lines.Add('')
    [void]$lines.Add(('Machine report: '+$jsonPath))
    [System.IO.File]::WriteAllLines($mdPath,[string[]]$lines.ToArray(),(New-Object System.Text.UTF8Encoding($false)))
    Write-Host 'Review packet written.' -ForegroundColor Green
    Write-Host ('  Human report: {0}' -f $mdPath)
    Write-Host ('  Machine report: {0}' -f $jsonPath)
    Write-Host ('  State: {0}' -f $statePath)
    [void](Read-Host 'Press Enter to return')
}
function Open-CampaignFolder([string]$Path){
    if(-not(Test-Path -LiteralPath $Path -PathType Container)){New-Item -ItemType Directory -Path $Path -Force|Out-Null}
    Start-Process -FilePath 'explorer.exe' -ArgumentList ('"'+$Path+'"')|Out-Null
}
while($true){
    Clear-Host
    Write-Host '============================================================' -ForegroundColor DarkCyan
    Write-Host '       INTEGRATED BENCHMARK CAMPAIGNS' -ForegroundColor Cyan
    Write-Host '============================================================' -ForegroundColor DarkCyan
    Write-Host 'Independent versioned lanes; no automatic queue start.'
    Write-Host ''
    Write-Host ' 1. Show lane readiness and job counts'
    Write-Host ' 2. Review Last Campaign (write human + machine report)'
    Write-Host ' 3. Open versioned campaign manifests'
    Write-Host ' 4. Open benchmark evidence and historical archives'
    Write-Host ' 5. Open generated campaign review reports'
    Write-Host ' 0. Return to main launcher'
    Write-Host ''
    $choice=Read-Host 'Select an option'
    switch($choice){
        '1' { Show-CampaignReadiness }
        '2' { Write-ReviewLastCampaign }
        '3' { Open-CampaignFolder $campaignRoot }
        '4' { Open-CampaignFolder (Join-Path $WorkspaceRoot 'Logs\Benchmarks') }
        '5' { Open-CampaignFolder $reportRoot }
        '0' { return }
        default { Write-Host 'Invalid selection.' -ForegroundColor Yellow; Start-Sleep -Milliseconds 700 }
    }
}
