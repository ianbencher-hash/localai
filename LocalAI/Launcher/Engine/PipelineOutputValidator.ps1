# LocalAI Pipeline Output Contract Validator v0.13.1
# PowerShell 5.1-safe array handling. Deterministic checks only.
Set-StrictMode -Version 2.0

function Assert-LocalAIOutputValidationSettings {
    param([Parameter(Mandatory=$true)]$Settings,[string]$StageId='')
    $enabled=[bool](Get-LocalAIPropertyValue -Object $Settings -Name 'Enabled' -Default $false)
    if (-not $enabled) { return $true }
    $minWords=[int](Get-LocalAIPropertyValue -Object $Settings -Name 'MinWords' -Default 0)
    $maxWords=[int](Get-LocalAIPropertyValue -Object $Settings -Name 'MaxWords' -Default 0)
    if ($minWords -lt 1 -or $minWords -gt 50000) { throw ('OutputValidation for stage {0}: MinWords must be 1..50000.' -f $StageId) }
    if ($maxWords -lt $minWords -or $maxWords -gt 50000) { throw ('OutputValidation for stage {0}: MaxWords must be >= MinWords and <= 50000.' -f $StageId) }
    $onFailure=[string](Get-LocalAIPropertyValue -Object $Settings -Name 'OnFailure' -Default 'Warn')
    if ($onFailure -notin @('Warn','Stop')) { throw ('OutputValidation for stage {0}: OnFailure must be Warn or Stop.' -f $StageId) }
    $requiredTerms=Get-LocalAIPropertyValue -Object $Settings -Name 'RequiredTerms' -Default @()
    if ($null -ne $requiredTerms -and @($requiredTerms).Count -gt 25) { throw ('OutputValidation for stage {0}: maximum 25 RequiredTerms.' -f $StageId) }
    foreach ($term in @($requiredTerms)) {
        $value=[string]$term
        if ([string]::IsNullOrWhiteSpace($value) -or $value.Length -gt 100) { throw ('OutputValidation for stage {0}: each RequiredTerm must contain 1..100 characters.' -f $StageId) }
    }
    $startRegex=[string](Get-LocalAIPropertyValue -Object $Settings -Name 'StartRegex' -Default '')
    if ($startRegex.Length -gt 300) { throw ('OutputValidation for stage {0}: StartRegex exceeds 300 characters.' -f $StageId) }
    if (-not [string]::IsNullOrWhiteSpace($startRegex)) {
        try { [void][regex]::Match('', $startRegex, [System.Text.RegularExpressions.RegexOptions]::CultureInvariant, [TimeSpan]::FromMilliseconds(250)) }
        catch { throw ('OutputValidation for stage {0}: invalid or unsafe StartRegex: {1}' -f $StageId,$_.Exception.Message) }
    }
    return $true
}

function Assert-LocalAIPassGateSettings {
    param([Parameter(Mandatory=$true)]$Settings,[string]$StageId='')
    $enabled=[bool](Get-LocalAIPropertyValue -Object $Settings -Name 'Enabled' -Default $false)
    if (-not $enabled) { return $true }
    $upstream=Get-LocalAIPropertyValue -Object $Settings -Name 'UpstreamValidationStages' -Default @()
    if ($null -eq $upstream -or @($upstream).Count -lt 1 -or @($upstream).Count -gt 10) { throw ('PassGate for stage {0}: UpstreamValidationStages must contain 1..10 stage IDs.' -f $StageId) }
    foreach ($id in @($upstream)) {
        if ([string]$id -notmatch '^[A-Za-z0-9_-]{1,100}$') { throw ('PassGate for stage {0}: invalid upstream stage ID.' -f $StageId) }
    }
    $passRegex=[string](Get-LocalAIPropertyValue -Object $Settings -Name 'PassRegex' -Default '(?im)^\s*PASS\b')
    if ($passRegex.Length -gt 300) { throw ('PassGate for stage {0}: PassRegex exceeds 300 characters.' -f $StageId) }
    try { [void][regex]::Match('', $passRegex, [System.Text.RegularExpressions.RegexOptions]::CultureInvariant, [TimeSpan]::FromMilliseconds(250)) }
    catch { throw ('PassGate for stage {0}: invalid or unsafe PassRegex: {1}' -f $StageId,$_.Exception.Message) }
    return $true
}

function Get-LocalAIOutputWordCount {
    param([AllowEmptyString()][string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return 0 }
    return [regex]::Matches($Text, "[\p{L}\p{N}]+(?:['\u2019][\p{L}\p{N}]+)*", [System.Text.RegularExpressions.RegexOptions]::CultureInvariant).Count
}

function Invoke-LocalAIOutputContractValidation {
    param([AllowEmptyString()][string]$Text,[Parameter(Mandatory=$true)]$Settings,[string]$StageId='')
    [void](Assert-LocalAIOutputValidationSettings -Settings $Settings -StageId $StageId)
    $wordCount=Get-LocalAIOutputWordCount -Text $Text
    $minWords=[int](Get-LocalAIPropertyValue -Object $Settings -Name 'MinWords' -Default 0)
    $maxWords=[int](Get-LocalAIPropertyValue -Object $Settings -Name 'MaxWords' -Default 0)
    $checks=@()
    $checks+= [pscustomobject]@{Name='Minimum word count';Passed=($wordCount -ge $minWords);Detail=('Observed {0}; minimum {1}.' -f $wordCount,$minWords)}
    $checks+= [pscustomobject]@{Name='Maximum word count';Passed=($wordCount -le $maxWords);Detail=('Observed {0}; maximum {1}.' -f $wordCount,$maxWords)}
    $requiredTerms=Get-LocalAIPropertyValue -Object $Settings -Name 'RequiredTerms' -Default @()
    foreach ($term in @($requiredTerms)) {
        $found=($Text.IndexOf([string]$term,[System.StringComparison]::OrdinalIgnoreCase) -ge 0)
        $checks+= [pscustomobject]@{Name=('Required term: '+[string]$term);Passed=$found;Detail=$(if($found){'Present.'}else{'Missing.'})}
    }
    $startRegex=[string](Get-LocalAIPropertyValue -Object $Settings -Name 'StartRegex' -Default '')
    if (-not [string]::IsNullOrWhiteSpace($startRegex)) {
        $startPassed=$false
        try { $startPassed=[regex]::IsMatch($Text,$startRegex,[System.Text.RegularExpressions.RegexOptions]::CultureInvariant,[TimeSpan]::FromMilliseconds(250)) } catch { $startPassed=$false }
        $checks+= [pscustomobject]@{Name='Opening pattern';Passed=$startPassed;Detail=$(if($startPassed){'Opening pattern matched.'}else{'Opening pattern did not match.'})}
    }
    $failed=@($checks | Where-Object { -not $_.Passed })
    $status=if($failed.Count -eq 0){'PASS'}else{'FAIL'}
    $lines=@()
    $lines+=('OUTPUT CONTRACT {0}: stage={1}; words={2}; required={3}-{4}.' -f $status,$StageId,$wordCount,$minWords,$maxWords)
    foreach ($check in $checks) { $state=if($check.Passed){'PASS'}else{'FAIL'}; $lines+=('- {0}: {1} {2}' -f $state,$check.Name,$check.Detail) }
    $report=$lines -join "`n"
    return [pscustomobject]@{StageId=$StageId;Status=$status;WordCount=$wordCount;MinWords=$minWords;MaxWords=$maxWords;OnFailure=[string](Get-LocalAIPropertyValue -Object $Settings -Name 'OnFailure' -Default 'Warn');Checks=@($checks);FailedChecks=@($failed);Report=$report}
}

function Invoke-LocalAIPassGate {
    param([string]$OutputText,[Parameter(Mandatory=$true)]$Settings,[hashtable]$ValidationResults=@{},[string]$StageId='')
    [void](Assert-LocalAIPassGateSettings -Settings $Settings -StageId $StageId)
    $upstream=@(Get-LocalAIPropertyValue -Object $Settings -Name 'UpstreamValidationStages' -Default @())
    $failedStages=@()
    foreach ($id in $upstream) {
        if (-not $ValidationResults.ContainsKey([string]$id)) { throw ('PassGate stage {0} cannot find validation result for upstream stage {1}.' -f $StageId,$id) }
        $result=$ValidationResults[[string]$id]
        if ([string]$result.Status -ne 'PASS') { $failedStages+= $result }
    }
    $passRegex=[string](Get-LocalAIPropertyValue -Object $Settings -Name 'PassRegex' -Default '(?im)^\s*PASS\b')
    $claimedPass=$false
    try { $claimedPass=[regex]::IsMatch($OutputText,$passRegex,[System.Text.RegularExpressions.RegexOptions]::CultureInvariant,[TimeSpan]::FromMilliseconds(250)) } catch { $claimedPass=$false }
    if ($failedStages.Count -gt 0 -and $claimedPass) {
        $lines=@()
        $lines+= 'REQUIRED CORRECTIONS - AUTOMATIC CONTRACT GATE OVERRULED THE AUDITOR PASS.'
        $lines+= 'The model auditor returned PASS, but deterministic upstream output-contract checks failed. The PASS is not accepted.'
        foreach ($failedStage in $failedStages) { $lines+= ''; $lines+= [string]$failedStage.Report }
        $lines+= ''
        $lines+= 'Correct the draft against the original source and the audit constraints. Do not invent details. Produce the required final deliverable only after every hard contract failure is fixed.'
        $effective=$lines -join "`n"
        return [pscustomobject]@{StageId=$StageId;Status='OVERRIDDEN';OverrideApplied=$true;ClaimedPass=$true;FailedUpstreamStages=@($failedStages | ForEach-Object {$_.StageId});EffectiveOutput=$effective;Report=$effective}
    }
    $report=if($failedStages.Count -gt 0){'UPSTREAM CONTRACT FAILURES REMAIN. Auditor did not return PASS; preserve its correction output and do not treat the audit as a clearance.'}else{'PASS GATE: no failed upstream deterministic output contracts.'}
    return [pscustomobject]@{StageId=$StageId;Status=if($failedStages.Count -gt 0){'BLOCKED'}else{'PASS'};OverrideApplied=$false;ClaimedPass=$claimedPass;FailedUpstreamStages=@($failedStages | ForEach-Object {$_.StageId});EffectiveOutput=$OutputText;Report=$report}
}
