[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$BasePath,
    [Parameter(Mandatory=$true)][string]$ConversationId,
    [Parameter(Mandatory=$true)][string]$RequestId,
    [Parameter(Mandatory=$true)][ValidateSet('Busy','AbandonBeforeDispatch','AbandonAfterDispatch')][string]$Mode,
    [Parameter(Mandatory=$true)][string]$ResultPath
)
$ErrorActionPreference='Stop'
$here=Split-Path -Parent $MyInvocation.MyCommand.Path
$repoRoot=[System.IO.Path]::GetFullPath((Join-Path $here '..\..'))
$moduleRoot=Join-Path $repoRoot 'LocalAI\Launcher\Modules\Qwen35Inference'
. (Join-Path $moduleRoot 'Qwen36BaselineConversationStore.ps1')
. (Join-Path $moduleRoot 'Qwen36BaselineInteractiveLease.ps1')
$payload=Get-Qwen36Sha256Text -Text $RequestId
$result=Enter-Qwen36InteractiveLease -ConversationId $ConversationId -RequestId $RequestId -PayloadSha256 $payload -BasePath $BasePath
if($Mode -eq 'Busy'){
    [ordered]@{Status=[string]$result.Status;Reason=[string]$result.Reason}|ConvertTo-Json -Compress|Set-Content -LiteralPath $ResultPath -Encoding UTF8
    if($result.Status -eq 'Admitted'){Complete-Qwen36InteractiveLease -Lease $result.Lease -Outcome RejectedBeforeDispatch -Reason 'Busy-worker cleanup.'}
    exit 0
}
if($result.Status -ne 'Admitted'){throw ('Worker could not acquire lease: '+$result.Status+' '+$result.Reason)}
if($Mode -eq 'AbandonAfterDispatch'){
    [void](Start-Qwen36InteractiveDispatch -Lease $result.Lease -Route '/v1/chat/completions')
}
[ordered]@{Status=[string]$result.Status;LeaseId=[string]$result.Lease.LeaseId}|ConvertTo-Json -Compress|Set-Content -LiteralPath $ResultPath -Encoding UTF8
# Intentional process exit while owning the mutex: the parent test verifies abandoned-mutex recovery.
exit 0
