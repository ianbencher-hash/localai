[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$BasePath,
    [Parameter(Mandatory=$true)][string]$ConversationId,
    [Parameter(Mandatory=$true)][string]$RequestId,
    [Parameter(Mandatory=$true)][ValidateSet('Busy','AbandonBeforeDispatch','AbandonAfterDispatch','HoldForBusy')][string]$Mode,
    [Parameter(Mandatory=$true)][string]$ResultPath,
    [string]$ReleasePath=''
)
$ErrorActionPreference='Stop'
try{
$here=Split-Path -Parent $MyInvocation.MyCommand.Path
$repoRoot=[System.IO.Path]::GetFullPath((Join-Path $here '..\..'))
$moduleRoot=Join-Path $repoRoot 'LocalAI\Launcher\Modules\Qwen35Inference'
. (Join-Path $moduleRoot 'Qwen36BaselineConversationStore.ps1')
. (Join-Path $moduleRoot 'Qwen36BaselineInteractiveLease.ps1')
. (Join-Path $moduleRoot 'Qwen36BaselineChat.ps1')
$payload=Get-Qwen36Sha256Text -Text $RequestId
if($Mode -in @('AbandonBeforeDispatch','AbandonAfterDispatch')){
    [void](Add-Qwen36ConversationEvent -ConversationId $ConversationId -EventType 'RequestPrepared' -Data ([ordered]@{
        RequestId=$RequestId;UserText='Synthetic worker request; never replay.'
        RequestSha256=$payload;InputTokens=1;ContextTokens=4096;ContextProfileId='CTX4096'
    }) -BasePath $BasePath)
    Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'RequestPending' -Reason 'Synthetic worker prepared the request before lease admission.' -RequestId $RequestId -BasePath $BasePath
}
$result=Enter-Qwen36InteractiveLease -ConversationId $ConversationId -RequestId $RequestId -PayloadSha256 $payload -BasePath $BasePath
if($Mode -eq 'Busy'){
    [ordered]@{Status=[string]$result.Status;Reason=[string]$result.Reason}|ConvertTo-Json -Compress|Set-Content -LiteralPath $ResultPath -Encoding UTF8
    if($result.Status -eq 'Admitted'){Complete-Qwen36InteractiveLease -Lease $result.Lease -Outcome RejectedBeforeDispatch -Reason 'Busy-worker cleanup.'}
    exit 0
}
if($result.Status -ne 'Admitted'){throw ('Worker could not acquire lease: '+$result.Status+' '+$result.Reason)}
if($Mode -eq 'AbandonAfterDispatch'){
    [void](Start-Qwen36InteractiveDispatch -Lease $result.Lease -Route '/v1/chat/completions')
    Set-Qwen36InteractiveRequestBytesCommitted -Lease $result.Lease -ByteCount 12415
}
[ordered]@{Status=[string]$result.Status;LeaseId=[string]$result.Lease.LeaseId;OwnerPid=$PID}|ConvertTo-Json -Compress|Set-Content -LiteralPath $ResultPath -Encoding UTF8
if($Mode -eq 'HoldForBusy'){
    if([string]::IsNullOrWhiteSpace($ReleasePath)){throw 'HoldForBusy mode requires ReleasePath.'}
    $deadline=[DateTime]::UtcNow.AddSeconds(45)
    while(-not(Test-Path -LiteralPath $ReleasePath -PathType Leaf)){
        if([DateTime]::UtcNow -ge $deadline){throw 'Timed out waiting for the synthetic busy-lease release signal.'}
        Start-Sleep -Milliseconds 50
    }
    Complete-Qwen36InteractiveLease -Lease $result.Lease -Outcome RejectedBeforeDispatch -Reason 'Synthetic end-to-end Busy transport test cleanup.'
    exit 0
}
# Intentional process exit while owning the mutex: the parent test verifies abandoned-mutex recovery.
exit 0

}catch{
    $message=[string]$_.Exception.Message
    $diagnostic=[ordered]@{
        Status='Error'
        Error=$message
        FullyQualifiedErrorId=[string]$_.FullyQualifiedErrorId
        Category=[string]$_.CategoryInfo.Category
        ScriptStackTrace=[string]$_.ScriptStackTrace
        At=[DateTime]::UtcNow.ToString('o')
    }
    try{
        $diagnosticJson=ConvertTo-Json -InputObject $diagnostic -Depth 8 -Compress
        [System.IO.File]::WriteAllText($ResultPath,$diagnosticJson,(New-Object System.Text.UTF8Encoding($false)))
    }catch{}
    Write-Error ('LEASE_WORKER_FAILURE: '+$message+' | '+[string]$_.ScriptStackTrace) -ErrorAction Continue
    exit 1
}
