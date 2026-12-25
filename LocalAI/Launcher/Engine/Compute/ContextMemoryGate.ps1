Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$resourceEnginePath=Join-Path $PSScriptRoot 'ResourceSampling.ps1'
if(Test-Path -LiteralPath $resourceEnginePath -PathType Leaf){. $resourceEnginePath}

function Get-LocalAIContextMemoryApproval {
    param([Parameter(Mandatory=$true)][string]$WorkspaceRoot,[Parameter(Mandatory=$true)][string]$ModelFile,[Parameter(Mandatory=$true)][int]$ContextTokens)
    $approvalPath=Join-Path $WorkspaceRoot 'Launcher\State\ContextMemoryApprovals.json'
    if(-not(Test-Path -LiteralPath $approvalPath -PathType Leaf)){
        return [pscustomobject]@{Approved=$false;Status='NoApprovalFile';Reason='No target-side context-memory approval record exists.';ApprovalId=''}
    }
    try{$root=Get-Content -LiteralPath $approvalPath -Raw -Encoding UTF8|ConvertFrom-Json}catch{return [pscustomobject]@{Approved=$false;Status='InvalidApprovalFile';Reason=$_.Exception.Message;ApprovalId=''}}
    $modelPath=[System.IO.Path]::GetFullPath((Join-Path $WorkspaceRoot $ModelFile))
    if(-not(Test-Path -LiteralPath $modelPath -PathType Leaf)){return [pscustomobject]@{Approved=$false;Status='ModelMissing';Reason='Target GGUF is not present.';ApprovalId=''}}
    $modelHash=(Get-FileHash -LiteralPath $modelPath -Algorithm SHA256).Hash.ToLowerInvariant()
    $profileRoot=Join-Path $WorkspaceRoot 'Config\ModelProfiles\KoboldCpp'
    $launchMatches=New-Object System.Collections.ArrayList
    if(Test-Path -LiteralPath $profileRoot -PathType Container){
        foreach($candidate in @(Get-ChildItem -LiteralPath $profileRoot -Filter '*.json' -File)){
            try{$profile=Get-Content -LiteralPath $candidate.FullName -Raw -Encoding UTF8|ConvertFrom-Json}catch{continue}
            $profileModel=([string]$profile.ModelFile).Replace('/','\').TrimStart('\')
            $requestedModel=$ModelFile.Replace('/','\').TrimStart('\')
            if([string]::Equals($profileModel,$requestedModel,[System.StringComparison]::OrdinalIgnoreCase)){[void]$launchMatches.Add($candidate.FullName)}
        }
    }
    if($launchMatches.Count -ne 1){return [pscustomobject]@{Approved=$false;Status='LaunchProfileMissingOrAmbiguous';Reason='The exact model must have exactly one persistent launch profile.';ApprovalId=''}}
    $launchPath=[string]$launchMatches[0]
    $launchHash=(Get-FileHash -LiteralPath $launchPath -Algorithm SHA256).Hash.ToLowerInvariant()
    foreach($approval in @($root.Approvals)){
        if([string]$approval.Status -ne 'Approved'){continue}
        if([string]$approval.ModelFile -ine [string]$ModelFile){continue}
        if([string]$approval.ModelSha256 -ine $modelHash){continue}
        if([string]$approval.LaunchProfileSha256 -ine $launchHash){continue}
        if([int]$approval.ContextTokens -ne $ContextTokens){continue}
        if([string]$approval.ComputerName -ine $env:COMPUTERNAME){continue}
        if([string]$approval.MeasurementMethod -notmatch '^(?i)target measured'){continue}
        if([long]$approval.MinimumAvailableRamBytes -lt 2147483648 -or [long]$approval.ObservedPeakWorkingSetBytes -le 0){continue}
        if($null -eq $approval.MinimumGpuFreeBytes -or [long]$approval.MinimumGpuFreeBytes -lt 1073741824){continue}
        if($null -eq $approval.MaximumCommitPercent -or [double]$approval.MaximumCommitPercent -gt 85){continue}
        return [pscustomobject]@{Approved=$true;Status='Approved';Reason='Exact model, launch profile, machine and context match a target-measured approval with conservative RAM/GPU/commit reserves.';ApprovalId=[string]$approval.ApprovalId;Approval=$approval;ModelSha256=$modelHash;LaunchProfileSha256=$launchHash;LaunchProfilePath=$launchPath}
    }
    return [pscustomobject]@{Approved=$false;Status='NoExactApproval';Reason='No approved record matches exact model hash, launch-profile hash, computer and context.';ApprovalId=''}
}
function Assert-LocalAIContextMemoryApproval {
    param([Parameter(Mandatory=$true)][string]$WorkspaceRoot,[Parameter(Mandatory=$true)][string]$ModelFile,[Parameter(Mandatory=$true)][int]$ContextTokens)
    $result=Get-LocalAIContextMemoryApproval -WorkspaceRoot $WorkspaceRoot -ModelFile $ModelFile -ContextTokens $ContextTokens
    if(-not $result.Approved){throw ('Context override held: {0}. {1}' -f $result.Status,$result.Reason)}
    return $result
}
