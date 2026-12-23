# LocalAI standalone benchmark batch disposition policy
# Windows PowerShell 5.1 compatible. Known result-quality failures are non-fatal;
# unknown classifications and execution/evidence-integrity failures fail closed.
Set-StrictMode -Version 2.0
function Get-StandaloneBatchDisposition {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][bool]$InferenceCompleted,
        [Parameter(Mandatory=$true)][bool]$RuntimeIdentityStable,
        [Parameter(Mandatory=$true)][bool]$RunEvidencePersisted,
        [Parameter(Mandatory=$true)][bool]$QualificationIndexPersisted,
        [string]$ResultClassification='Unclassified',
        [string]$CriticalError=''
    )
    if (-not [string]::IsNullOrWhiteSpace($CriticalError)) { return [pscustomobject]@{Disposition='Interrupt';Reason=('Critical execution/integrity error: '+$CriticalError)} }
    if (-not $InferenceCompleted) { return [pscustomobject]@{Disposition='Interrupt';Reason='Inference did not complete; execution integrity is unknown.'} }
    if (-not $RuntimeIdentityStable) { return [pscustomobject]@{Disposition='Interrupt';Reason='Runtime identity/ownership changed during inference.'} }
    if (-not $RunEvidencePersisted) { return [pscustomobject]@{Disposition='Interrupt';Reason='Run evidence could not be safely persisted.'} }
    if (-not $QualificationIndexPersisted) { return [pscustomobject]@{Disposition='Interrupt';Reason='Qualification evidence index could not be persisted.'} }

    $nonCriticalResults=@(
        'Complete','Truncated','Empty','MalformedOutput','MalformedJSON',
        'RawFormatNoncompliant','SchemaFailed','PossibleRepeatedLoop',
        'SemanticFailure','TaskFailure','MissingExtractedReasoningTrace',
        'NotApplicable_ReasoningTraceOnly','ClassificationMismatch',
        'ClassificationMismatch_NotReached','NotReached',
        'NotReached_ClassificationMismatch'
    )
    if ($nonCriticalResults -notcontains [string]$ResultClassification) {
        return [pscustomobject]@{Disposition='Interrupt';Reason=('Unknown result classification is not safe to continue: "'+[string]$ResultClassification+'".')}
    }
    return [pscustomobject]@{Disposition='Continue';Reason=('Inference, runtime and evidence integrity passed; known result classification "'+$ResultClassification+'" is non-critical.')}
}
