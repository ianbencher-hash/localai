#requires -Version 5.1
Set-StrictMode -Version 2.0

function Get-LocalAIPromptObligationProperty {
    param([AllowNull()]$Object,[Parameter(Mandatory=$true)][string]$Name,$Default=$null)
    if ($null -eq $Object) { return $Default }
    if ($Object -is [System.Collections.IDictionary]) {
        if ($Object.Contains($Name)) { return $Object[$Name] }
        return $Default
    }
    $property=$Object.PSObject.Properties[$Name]
    if ($null -ne $property) { return $property.Value }
    return $Default
}

function Test-LocalAIPromptObligationPlan {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][AllowEmptyString()][string]$OriginalPrompt,
        [Parameter(Mandatory=$true)]$Plan,
        [ValidateRange(1,128)][int]$MaximumObligations=64
    )
    $errors=New-Object System.Collections.ArrayList
    $warnings=New-Object System.Collections.ArrayList
    $schema=Get-LocalAIPromptObligationProperty -Object $Plan -Name 'SchemaVersion' -Default 0
    $obligations=@(Get-LocalAIPromptObligationProperty -Object $Plan -Name 'Obligations' -Default @())
    $unclassified=@(Get-LocalAIPromptObligationProperty -Object $Plan -Name 'UnclassifiedSegments' -Default @())
    if ([int]$schema -ne 1) { [void]$errors.Add(('Unsupported obligation-plan SchemaVersion: {0}; expected 1.' -f $schema)) }
    if ([string]::IsNullOrWhiteSpace($OriginalPrompt)) { [void]$errors.Add('OriginalPrompt cannot be empty.') }
    if ($obligations.Count -lt 1) { [void]$errors.Add('At least one prompt obligation is required.') }
    if ($obligations.Count -gt $MaximumObligations) { [void]$errors.Add(('Obligation count {0} exceeds configured maximum {1}.' -f $obligations.Count,$MaximumObligations)) }
    if ($unclassified.Count -gt $MaximumObligations) { [void]$errors.Add(('Unclassified segment count exceeds configured maximum {0}.' -f $MaximumObligations)) }

    $allowedKinds=@('Request','Question','Constraint','Prohibition','Preference','Context','Format')
    $allowedAmbiguity=@('none','ambiguous','unresolved')
    $ids=@{}
    foreach ($obligation in $obligations) {
        $id=[string](Get-LocalAIPromptObligationProperty -Object $obligation -Name 'Id' -Default '')
        $kind=[string](Get-LocalAIPromptObligationProperty -Object $obligation -Name 'Kind' -Default '')
        $quote=[string](Get-LocalAIPromptObligationProperty -Object $obligation -Name 'SourceQuote' -Default '')
        $instruction=[string](Get-LocalAIPromptObligationProperty -Object $obligation -Name 'Instruction' -Default '')
        $required=Get-LocalAIPromptObligationProperty -Object $obligation -Name 'Required' -Default $null
        $ambiguity=[string](Get-LocalAIPromptObligationProperty -Object $obligation -Name 'Ambiguity' -Default 'none')
        if ($id -notmatch '^[A-Za-z0-9_-]{1,80}$') { [void]$errors.Add('Every obligation requires a safe, non-empty Id.'); continue }
        if ($ids.ContainsKey($id)) { [void]$errors.Add(('Duplicate obligation Id: {0}.' -f $id)); continue }
        $ids[$id]=$true
        if ($kind -notin $allowedKinds) { [void]$errors.Add(('Obligation {0} has unsupported Kind {1}.' -f $id,$kind)) }
        if ([string]::IsNullOrWhiteSpace($quote)) { [void]$errors.Add(('Obligation {0} has no SourceQuote.' -f $id)) }
        elseif ($quote.Length -gt 1200) { [void]$errors.Add(('Obligation {0} SourceQuote exceeds 1200 characters.' -f $id)) }
        elseif ($OriginalPrompt.IndexOf($quote,[System.StringComparison]::Ordinal) -lt 0) { [void]$errors.Add(('Obligation {0} SourceQuote is not an exact contiguous excerpt of the original prompt.' -f $id)) }
        if ([string]::IsNullOrWhiteSpace($instruction)) { [void]$errors.Add(('Obligation {0} has no actionable Instruction.' -f $id)) }
        if ($required -isnot [bool]) { [void]$errors.Add(('Obligation {0} must declare Boolean Required.' -f $id)) }
        if ($ambiguity -notin $allowedAmbiguity) { [void]$errors.Add(('Obligation {0} has unsupported Ambiguity value {1}.' -f $id,$ambiguity)) }
    }
    foreach ($segment in $unclassified) {
        $quote=[string](Get-LocalAIPromptObligationProperty -Object $segment -Name 'SourceQuote' -Default '')
        $reason=[string](Get-LocalAIPromptObligationProperty -Object $segment -Name 'Reason' -Default '')
        if ([string]::IsNullOrWhiteSpace($quote) -or $OriginalPrompt.IndexOf($quote,[System.StringComparison]::Ordinal) -lt 0) {
            [void]$errors.Add('Every UnclassifiedSegment SourceQuote must be a non-empty exact excerpt of the original prompt.')
        }
        if ([string]::IsNullOrWhiteSpace($reason)) { [void]$errors.Add('Every UnclassifiedSegment requires a Reason.') }
    }
    [void]$warnings.Add('Exact source-quote validation proves provenance, not completeness. A separate coverage review against the immutable original prompt remains mandatory.')
    return [pscustomobject]@{
        Passed=($errors.Count -eq 0)
        Status=$(if($errors.Count -eq 0){'STRUCTURALLY_VALID'}else{'INVALID'})
        ObligationCount=$obligations.Count
        UnclassifiedSegmentCount=$unclassified.Count
        ErrorCount=$errors.Count
        WarningCount=$warnings.Count
        CompletenessProven=$false
        CoverageReviewRequired=$true
        Errors=@($errors.ToArray())
        Warnings=@($warnings.ToArray())
    }
}
