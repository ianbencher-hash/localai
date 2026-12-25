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
    $launchPath=Join-Path $WorkspaceRoot ('Config\ModelProfiles\KoboldCpp\'+([System.IO.Path]::GetFileNameWithoutExtension($modelPath) -replace '[^A-Za-z0-9_-]','_')+'.json')
    if(-not(Test-Path -LiteralPath $launchPath -PathType Leaf)){return [pscustomobject]@{Approved=$false;Status='LaunchProfileMissing';Reason='The exact model launch profile is not present.';ApprovalId=''}}
    $launchHash=(Get-FileHash -LiteralPath $launchPath -Algorithm SHA256).Hash.ToLowerInvariant()
    foreach($approval in @($root.Approvals)){
        if([string]$approval.Status -ne 'Approved'){continue}
        if([string]$approval.ModelFile -ine [string]$ModelFile){continue}
        if([string]$approval.ModelSha256 -ine $modelHash){continue}
        if([string]$approval.LaunchProfileSha256 -ine $launchHash){continue}
        if([int]$approval.ContextTokens -ne $ContextTokens){continue}
        if([string]$approval.ComputerName -ine $env:COMPUTERNAME){continue}
        if([string]$approval.MeasurementMethod -notmatch '^(?i)target measured'){continue}
        if([long]$approval.MinimumAvailableRamBytes -lt 0 -or [long]$approval.ObservedPeakWorkingSetBytes -le 0){continue}
        return [pscustomobject]@{Approved=$true;Status='Approved';Reason='Exact model, launch profile, machine and context match a target-measured approval.';ApprovalId=[string]$approval.ApprovalId;Approval=$approval;ModelSha256=$modelHash;LaunchProfileSha256=$launchHash}
    }
    return [pscustomobject]@{Approved=$false;Status='NoExactApproval';Reason='No approved record matches exact model hash, launch-profile hash, computer and context.';ApprovalId=''}
}
function Assert-LocalAIContextMemoryApproval {
    param([Parameter(Mandatory=$true)][string]$WorkspaceRoot,[Parameter(Mandatory=$true)][string]$ModelFile,[Parameter(Mandatory=$true)][int]$ContextTokens)
    $result=Get-LocalAIContextMemoryApproval -WorkspaceRoot $WorkspaceRoot -ModelFile $ModelFile -ContextTokens $ContextTokens
    if(-not $result.Approved){throw ('Context override held: {0}. {1}' -f $result.Status,$result.Reason)}
    return $result
}
