Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$launcherRoot=Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$sharedCorePath=Join-Path $launcherRoot 'Engine\RpgCampaignCore.ps1'
$sharedContractPath=Join-Path $launcherRoot 'Engine\RpgTurnContract.ps1'
foreach($sharedPath in @($sharedCorePath,$sharedContractPath)){
    if(-not(Test-Path -LiteralPath $sharedPath -PathType Leaf)){throw ('Shared RPG core dependency is missing: '+$sharedPath)}
}
. $sharedCorePath
. $sharedContractPath
Set-Alias -Name Get-Qwen36RpgField -Value Get-LocalAIRpgField
Set-Alias -Name Test-Qwen36RpgHasField -Value Test-LocalAIRpgHasField
Set-Alias -Name ConvertTo-Qwen36RpgDecimal -Value ConvertTo-LocalAIRpgDecimal
Set-Alias -Name Get-Qwen36RpgCampaignRoot -Value Get-LocalAIRpgCampaignRoot
Set-Alias -Name Get-Qwen36RpgCampaignPaths -Value Get-LocalAIRpgCampaignPaths
Set-Alias -Name New-Qwen36RpgProjection -Value New-LocalAIRpgProjection
Set-Alias -Name Get-Qwen36RpgSourceText -Value Get-LocalAIRpgSourceText
Set-Alias -Name Test-Qwen36RpgTextEvidence -Value Test-LocalAIRpgTextEvidence
Set-Alias -Name Test-Qwen36RpgStateProposal -Value Test-LocalAIRpgStateProposal
Set-Alias -Name Add-Qwen36RpgProjectionCommittedChange -Value Add-LocalAIRpgProjectionCommittedChange
Set-Alias -Name Get-Qwen36RpgCampaignProjection -Value Get-LocalAIRpgCampaignProjection
Set-Alias -Name Write-Qwen36RpgCampaignEvent -Value Write-LocalAIRpgCampaignEvent
Set-Alias -Name Save-Qwen36RpgCampaignProjection -Value Save-LocalAIRpgCampaignProjection
Set-Alias -Name Get-Qwen36RpgCampaign -Value Get-LocalAIRpgCampaign
Set-Alias -Name Get-Qwen36RpgCampaignList -Value Get-LocalAIRpgCampaignList
Set-Alias -Name Store-Qwen36RpgStateProposal -Value Store-LocalAIRpgStateProposal
Set-Alias -Name Confirm-Qwen36RpgStateProposal -Value Confirm-LocalAIRpgStateProposal
Set-Alias -Name Reject-Qwen36RpgStateProposal -Value Reject-LocalAIRpgStateProposal

function New-Qwen36RpgCampaign {
    param([string]$CampaignName,[string]$ConversationId,[int]$ContextTokens,[string]$BasePath='')
    $profile=Get-Qwen36ContextProfile -ContextTokens $ContextTokens
    $execution=[ordered]@{
        Mode='Qwen'
        ModelId='Qwen3.6-35B-A3B-UD-Q2_K_XL'
        RuntimeId='RustingStrata-1.8.9-Vulkan'
        Role='Qwen RPG Narrator'
        Roles=@('Qwen RPG Narrator')
        ContextTokens=$ContextTokens
        ContextProfileId=[string]$profile.Id
    }
    return New-LocalAIRpgCampaign -CampaignName $CampaignName -ConversationId $ConversationId -ExecutionProvenance $execution -BasePath $BasePath
}
