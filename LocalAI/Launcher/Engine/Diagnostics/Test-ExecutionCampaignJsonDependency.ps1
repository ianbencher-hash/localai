[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$WorkspaceRoot)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
if($PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSVersion.Minor -ne 1){throw ("Expected Windows PowerShell 5.1; found {0}." -f $PSVersionTable.PSVersion)}
function Assert-Regression{param([string]$Name,[bool]$Passed,[string]$Detail='');if(-not $Passed){throw ("FAIL: {0}. {1}" -f $Name,$Detail)};Write-Host ("PASS: {0}" -f $Name) -ForegroundColor Green}
$root=[System.IO.Path]::GetFullPath($WorkspaceRoot)
$engineSource=Join-Path $root 'Launcher\Engine\Benchmarks\ExecutionCampaignEngine.ps1'
$modulePath=Join-Path $root 'Launcher\Modules\ExecutionCampaign\module.json'
$utilityRelative='Launcher\Engine\Benchmarks\StandaloneBenchmarkUtilities.ps1'
$module=Get-Content -LiteralPath $modulePath -Raw -Encoding UTF8|ConvertFrom-Json
$requiredUtilityCount=@($module.RequiredPaths|Where-Object {[string]$_ -ceq $utilityRelative}).Count
Assert-Regression 'Execution Campaign manifest declares JSON utility exactly once' ($requiredUtilityCount -eq 1) ("RequiredPaths count={0}" -f $requiredUtilityCount)
$tempRoot=Join-Path $env:TEMP ('LocalAI-EC-JsonDependency-'+[Guid]::NewGuid().ToString('N'))
$missingWorkspace=Join-Path $tempRoot 'MissingUtility';$validWorkspace=Join-Path $tempRoot 'ValidWorkspace'
New-Item -ItemType Directory -Path $missingWorkspace -Force|Out-Null
New-Item -ItemType Directory -Path $validWorkspace -Force|Out-Null
try{
 $missingMessage=''
 try{. $engineSource -WorkspaceRoot $missingWorkspace;throw 'Engine unexpectedly loaded without StandaloneBenchmarkUtilities.ps1.'}catch{$missingMessage=$_.Exception.Message}
 $missingClear=$missingMessage -match 'StandaloneBenchmarkUtilities\.ps1' -and $missingMessage -match 'required dependency'
 $stateCreated=Test-Path -LiteralPath (Join-Path $missingWorkspace 'Launcher\State')
 $campaignLogsCreated=Test-Path -LiteralPath (Join-Path $missingWorkspace 'Logs\Benchmarks\ExecutionCampaign')
 $runtimeLogsCreated=Test-Path -LiteralPath (Join-Path $missingWorkspace 'Logs\RuntimeManager')
 Assert-Regression 'Missing utility fails before campaign/runtime initialization' ($missingClear -and -not $stateCreated -and -not $campaignLogsCreated -and -not $runtimeLogsCreated) $missingMessage
 $relativeFiles=@('Config\Benchmarks\ExecutionCampaign\ExecutionCampaign_v0.5.json','Launcher\Engine\Benchmarks\ExecutionCampaignEngine.ps1','Launcher\Engine\Benchmarks\StandaloneBenchmarkUtilities.ps1','Launcher\Engine\PipelineEngine.ps1','Launcher\Engine\Compute\TemporaryProcessorCeiling.ps1','Launcher\Engine\Compute\ThermalPacing.ps1','Launcher\Modules\RuntimeManager\run.ps1')
 foreach($relative in $relativeFiles){$source=Join-Path $root $relative;if(-not(Test-Path -LiteralPath $source -PathType Leaf)){throw ("Fixture source missing: {0}" -f $relative)};$destination=Join-Path $validWorkspace $relative;$dir=Split-Path -Parent $destination;if(-not(Test-Path -LiteralPath $dir -PathType Container)){New-Item -ItemType Directory -Path $dir -Force|Out-Null};Copy-Item -LiteralPath $source -Destination $destination -Force}
 [System.IO.File]::WriteAllText((Join-Path $validWorkspace 'Config\Launcher.json'),'{"KoboldCppPort":5001}',(New-Object System.Text.UTF8Encoding($false)))
 function Invoke-SyntheticJournalFixture{
  param([string]$EnginePath,[string]$FixtureWorkspace,[string]$JournalPath)
  . $EnginePath -WorkspaceRoot $FixtureWorkspace
  $atomic=Get-Command Write-LocalAIJsonAtomically -CommandType Function -ErrorAction SilentlyContinue
  $journalWriter=Get-Command Write-LocalAITemporaryProcessorCeilingJournal -CommandType Function -ErrorAction SilentlyContinue
  if($null -eq $atomic -or $null -eq $journalWriter){throw 'Actual engine load order did not expose both writers in one scope.'}
  $script:PowerSettingPathCalls=0
  function Start-LocalAITemporaryProcessorCeiling{$script:PowerSettingPathCalls++;throw 'Start/power-setting path must not be invoked.'}
  function Restore-LocalAITemporaryProcessorCeiling{$script:PowerSettingPathCalls++;throw 'Restore/power-setting path must not be invoked.'}
  $journal=[pscustomobject]@{SchemaVersion=1;Status='Prepared';OriginalSchemeGuid=[Guid]::NewGuid().ToString();OriginalAC=[UInt32]100;OriginalDC=[UInt32]100;AppliedAC=[UInt32]80;AppliedDC=[UInt32]80;RequestedMaximumPerformancePercent=80;SettingGuid='bc5038f7-23e0-4960-96da-33abaf5935ec';SubgroupGuid='54533251-82be-4824-96c1-47b60b740d00'}
  Write-LocalAITemporaryProcessorCeilingJournal -Path $JournalPath -Journal $journal
  $readBack=Get-Content -LiteralPath $JournalPath -Raw -Encoding UTF8|ConvertFrom-Json
  $leftovers=@(Get-ChildItem -LiteralPath (Split-Path -Parent $JournalPath) -Force|Where-Object {$_.Name -match '\.(tmp|bak|rollback\.bak)$'})
  [pscustomobject]@{ReadBackMatches=([int]$readBack.SchemaVersion -eq 1 -and [string]$readBack.Status -eq 'Prepared' -and [string]$readBack.OriginalSchemeGuid -eq [string]$journal.OriginalSchemeGuid -and [UInt32]$readBack.OriginalAC -eq 100 -and [UInt32]$readBack.OriginalDC -eq 100 -and [UInt32]$readBack.AppliedAC -eq 80 -and [UInt32]$readBack.AppliedDC -eq 80);NoTemporaryFiles=($leftovers.Count -eq 0);PowerSettingPathCalls=[int]$script:PowerSettingPathCalls}
 }
 $journalPath=Join-Path $validWorkspace 'Launcher\State\SyntheticProcessorCeilingJournal.json'
 $result=Invoke-SyntheticJournalFixture -EnginePath (Join-Path $validWorkspace 'Launcher\Engine\Benchmarks\ExecutionCampaignEngine.ps1') -FixtureWorkspace $validWorkspace -JournalPath $journalPath
 Assert-Regression 'Real Execution Campaign load order exposes shared JSON writer to journal writer' $result.ReadBackMatches
 Assert-Regression 'Synthetic journal has no temporary or backup residue' $result.NoTemporaryFiles
 Assert-Regression 'Synthetic journal test performs zero processor power-setting operations' ($result.PowerSettingPathCalls -eq 0) ("Power-setting calls={0}" -f $result.PowerSettingPathCalls)
}finally{if(Test-Path -LiteralPath $tempRoot){Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue}}
Write-Host 'Execution Campaign JSON dependency regression: PASS' -ForegroundColor Green
