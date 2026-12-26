[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$WorkspaceRoot)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
if($PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSVersion.Minor -ne 1){throw ("Expected Windows PowerShell 5.1; found {0}." -f $PSVersionTable.PSVersion)}
function Assert-Regression{param([string]$Name,[bool]$Passed,[string]$Detail='');if(-not $Passed){throw ("FAIL: {0}. {1}" -f $Name,$Detail)};Write-Host ("PASS: {0}" -f $Name) -ForegroundColor Green}
$root=[System.IO.Path]::GetFullPath($WorkspaceRoot)
$menuPath=Join-Path $root 'Launcher\Modules\ExecutionCampaign\run.ps1'
$enginePath=Join-Path $root 'Launcher\Engine\Benchmarks\ExecutionCampaignEngine.ps1'
$menuTokens=$null;$menuErrors=$null;$menuAst=[System.Management.Automation.Language.Parser]::ParseFile($menuPath,[ref]$menuTokens,[ref]$menuErrors)
if(@($menuErrors).Count -gt 0){throw 'Execution Campaign menu parse failed.'}
$switchAst=$menuAst.Find({param($node)$node -is [System.Management.Automation.Language.SwitchStatementAst] -and $node.Extent.Text -match "'9'\s*\{"},$true)
Assert-Regression 'Actual menu switch contains option 9' ($null -ne $switchAst)
$switchText=[string]$switchAst.Extent.Text
Assert-Regression 'Option 9 has no Qwen pilot review dependency' ($switchText -notmatch 'PilotReviews' -and $switchText -notmatch 'Legacy core release is sequenced after human approval')
$engineTokens=$null;$engineErrors=$null;$engineAst=[System.Management.Automation.Language.Parser]::ParseFile($enginePath,[ref]$engineTokens,[ref]$engineErrors)
if(@($engineErrors).Count -gt 0){throw 'Execution Campaign engine parse failed.'}
$coreAst=$engineAst.Find({param($node)$node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Invoke-ECLegacyCore'},$true)
$phaseAst=$engineAst.Find({param($node)$node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Invoke-ECLegacyPhase'},$true)
Assert-Regression 'Real legacy dispatcher and phase exist' ($null -ne $coreAst -and $null -ne $phaseAst)
$script:LegacyDispatchCalls=0;$script:LegacyStateReads=0;$script:LegacyReviewReads=0
function Get-ECState{$script:LegacyStateReads++;return $script:LegacyStateFixture}
function Get-ECProperty{param($Object,[string]$Name,$Default);$script:LegacyReviewReads++;return $Default}
function Invoke-ECLegacyCore{$script:LegacyDispatchCalls++}
function Read-Host{param([string]$Prompt)return ''}
$pending=New-Object PSObject;$pending|Add-Member -NotePropertyName 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -NotePropertyValue ([pscustomobject]@{Decision='PENDING'})
$held=New-Object PSObject;$held|Add-Member -NotePropertyName 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -NotePropertyValue ([pscustomobject]@{Decision='HOLD'})
$scenarios=@([pscustomobject]@{Name='PilotReviews absent';State=(New-Object PSObject -Property @{Jobs=@()})},[pscustomobject]@{Name='PilotReviews empty';State=([pscustomobject]@{Jobs=@();PilotReviews=(New-Object PSObject)})},[pscustomobject]@{Name='Pilot pending';State=([pscustomobject]@{Jobs=@();PilotReviews=$pending})},[pscustomobject]@{Name='Pilot held';State=([pscustomobject]@{Jobs=@();PilotReviews=$held})})
$failed=New-Object System.Collections.ArrayList
foreach($scenario in $scenarios){$script:LegacyStateFixture=$scenario.State;$script:LegacyDispatchCalls=0;$script:LegacyStateReads=0;$script:LegacyReviewReads=0;$choice='9';. ([scriptblock]::Create($switchText));if($script:LegacyDispatchCalls -ne 1 -or $script:LegacyStateReads -ne 0 -or $script:LegacyReviewReads -ne 0){[void]$failed.Add($scenario.Name)}}
Assert-Regression 'Option 9 dispatches with absent, empty, pending and held Qwen pilot state' ($failed.Count -eq 0) (($failed -join ', '))
. ([scriptblock]::Create($coreAst.Extent.Text))
$script:LegacyStateFixture=[pscustomobject]@{Jobs=@([pscustomobject]@{Phase='LEGACY_CORE';Status='Queued'})}
$script:LegacyPhaseCalls=0;$script:LegacyPhaseArgs=@()
function Get-ECState{return $script:LegacyStateFixture}
function Invoke-ECLegacyPhase{param([string]$Phase='LEGACY_CORE');$script:LegacyPhaseCalls++;$script:LegacyPhaseArgs+=$Phase}
Invoke-ECLegacyCore
Assert-Regression 'Real legacy dispatcher forwards queued LEGACY_CORE phase' ($script:LegacyPhaseCalls -eq 1 -and $script:LegacyPhaseArgs[0] -eq 'LEGACY_CORE')
$script:LegacyPhaseCalls=0;$script:LegacyPhaseArgs=@()
$script:LegacyStateFixture=[pscustomobject]@{Jobs=@([pscustomobject]@{Phase='LEGACY_CORE';Status='Completed'},[pscustomobject]@{Phase='LEGACY_CORE';Status='HeldForReview'},[pscustomobject]@{Phase='QWEN_PILOT_Q36';Status='Queued'})}
Invoke-ECLegacyCore
Assert-Regression 'Real legacy dispatcher does not dispatch without queued legacy jobs' ($script:LegacyPhaseCalls -eq 0)
$phaseText=[string]$phaseAst.Extent.Text
$guards=$phaseText.Contains('Assert-ECNoQwenRuntime') -and $phaseText.Contains("Status -eq 'Queued'") -and $phaseText.Contains('Start-OrSwitchModel') -and $phaseText.Contains('Restore-LocalAITemporaryProcessorCeiling')
Assert-Regression 'Legacy phase preserves runtime exclusion, queue checks, model load and ceiling restoration' $guards
Write-Host 'Execution Campaign legacy-core independence regression: PASS' -ForegroundColor Green
