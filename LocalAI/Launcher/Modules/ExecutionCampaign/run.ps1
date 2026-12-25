[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$WorkspaceRoot,[Parameter(Mandatory=$true)][string]$ModuleRoot)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$WorkspaceRoot=[System.IO.Path]::GetFullPath($WorkspaceRoot)
$enginePath=Join-Path $WorkspaceRoot 'Launcher\Engine\Benchmarks\ExecutionCampaignEngine.ps1'
if(-not(Test-Path -LiteralPath $enginePath -PathType Leaf)){throw 'Integrated Execution Campaign engine is missing.'}
. $enginePath -WorkspaceRoot $WorkspaceRoot

function Select-ECWinner {
    param([string]$ModelId)
    $model=Get-ECModelDefinition -ModelId $ModelId
    Write-Host ''
    Write-Host ('Primary-ladder conditions for '+$ModelId) -ForegroundColor Cyan
    for($i=0;$i -lt @($model.PrimaryConditions).Count;$i++){
        $condition=$model.PrimaryConditions[$i]
        Write-Host (' {0}. {1} | {2}' -f ($i+1),$condition.Id,(ConvertTo-Json -InputObject $condition.Parameters -Compress))
    }
    $choice=Read-Host 'Select the human-reviewed winner number (0 cancels)'
    if($choice -notmatch '^\d+$' -or [int]$choice -lt 1 -or [int]$choice -gt @($model.PrimaryConditions).Count){return}
    Release-ECWinnerCrossValidation -ModelId $ModelId -WinnerPresetId ([string]$model.PrimaryConditions[[int]$choice-1].Id)
}
function Invoke-ECReviewOne {
    $runId=Read-Host 'RunId to review (blank cancels)'
    if([string]::IsNullOrWhiteSpace($runId)){return}
    $state=Get-ECState
    $job=@($state.Jobs|Where-Object {$_.RunId -eq $runId})|Select-Object -First 1
    if($null -eq $job -or -not(Test-Path -LiteralPath $job.EvidencePath -PathType Leaf)){throw 'RunId not found in campaign evidence index.'}
    Write-Host ('Evidence file: '+$job.EvidencePath) -ForegroundColor DarkGray
    Start-Process -FilePath 'notepad.exe' -ArgumentList ('"'+$job.EvidencePath+'"')
    $decision=Read-Host 'Decision: APPROVE, HOLD or REJECT'
    if($decision -notin @('APPROVE','HOLD','REJECT')){Write-Host 'No review decision recorded.' -ForegroundColor Yellow;return}
    $comment=Read-Host 'Review comment (optional)'
    Set-ECJobReview -RunId $runId -Decision $decision -Comment $comment
}
function Invoke-ECResumeHeld {
    $modelId=Read-Host 'Exact ModelId'
    $sceneId=Read-Host 'Exact BenchmarkId'
    Resume-ECHeldLane -ModelId $modelId -SceneId $sceneId
}
function Invoke-ECReviewDistillOutcome {
    $state=Get-ECState
    $reviews=Get-ECProperty -Object $state -Name 'ComponentReviews' -Default $null
    $comparison=Get-ECProperty -Object $reviews -Name 'BM_DISTILL_COMPARISON' -Default $null
    if($null -eq $comparison -or -not(Test-Path -LiteralPath ([string]$comparison.EvidencePath) -PathType Leaf)){throw 'No BM-DISTILL comparison evidence is available.'}
    Write-Host ('Evidence: '+$comparison.EvidencePath) -ForegroundColor DarkGray
    Start-Process -FilePath 'notepad.exe' -ArgumentList ('"'+[string]$comparison.EvidencePath+'"')
    $quality=Read-Host 'Final quality: NON_INFERIOR, IMPROVED, REGRESSED or FAILED'
    $hard=[int](Read-Host 'Hard constraints retained [0-7]')
    $source=[int](Read-Host 'Source IDs retained [0-12]')
    $uncertainty=Read-Host 'Uncertainty retained? YES or NO'
    $helper=Read-Host 'Helper work correctness: PASS, PARTIAL or FAIL'
    $rederive=Read-Host 'Downstream re-derivation required? YES or NO'
    $repeated=Read-Host 'Downstream helper work repeated? YES or NO'
    $repairPrompt=[int](Read-Host 'Repair/verification prompt tokens (exact; 0 only if none)')
    $repairCompletion=[int](Read-Host 'Repair/verification completion tokens (exact; 0 only if none)')
    $context=Read-Host 'Context disposition: CONTEXT_RELIEF_WIN, NO_CONTEXT_RELIEF, NOT_MATERIAL or PENDING'
    $workload=Read-Host 'Workload disposition: WORKLOAD_RELIEF_WIN, NO_WORKLOAD_RELIEF or PENDING'
    $rationale=Read-Host 'Evidence-based rationale (required)'
    Set-ECDistillOutcomeReview -ComparisonRunId ([string]$comparison.RunId) -FinalQualityDisposition $quality -HardObligationCoverage $hard -SourceIdCoverage $source -UncertaintyRetention $uncertainty -HelperWorkCorrectness $helper -DownstreamReDerivationRequired $rederive -DownstreamHelperWorkRepeated $repeated -RepairVerificationPromptTokens $repairPrompt -RepairVerificationCompletionTokens $repairCompletion -ContextReliefDisposition $context -WorkloadReliefDisposition $workload -Rationale $rationale
}

function Invoke-ECReleaseKestrelDirectGemma {
    $rationale=Read-Host 'Why is the one-shot direct Gemma Kestrel comparator being released?'
    Release-ECKestrelDirectGemma -Rationale $rationale
}
function Invoke-ECReviewGemmaArchivedPair {
    $path=Join-Path $WorkspaceRoot 'Config\Benchmarks\ExecutionCampaign\SpeculativeEvidence\GEMMA-G0-G5-MATCHED-BM-SYNTH-001.json'
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw 'Archived G0/G5 matched-pair dossier is missing from the installed package.'}
    Start-Process -FilePath 'notepad.exe' -ArgumentList ('"'+$path+'"')
    $decision=Read-Host 'Decision: PROMISING_FOR_REFINEMENT, NO_FURTHER_TEST, REGRESSED or INSUFFICIENT_EVIDENCE'
    $rationale=Read-Host 'Human semantic-review rationale (required)'
    Set-ECGemmaArchivedPairReview -Decision $decision -Rationale $rationale
}
function Invoke-ECReleaseGemmaG4Viability {
    $rationale=Read-Host 'Why is the one-shot G4 viability retest being released?'
    Release-ECGemmaG4Viability -Rationale $rationale
}
function Show-ECMenu {
    Clear-Host
    Write-Host '============================================================' -ForegroundColor DarkCyan
    Write-Host '             INTEGRATED EXECUTION CAMPAIGN v0.5' -ForegroundColor Cyan
    Write-Host '============================================================' -ForegroundColor DarkCyan
    Show-ECCampaignStatus
    Write-Host '  1. Show/initialize campaign status'
    Write-Host '  2. Run Qwen3.6 seven-request semantic pilot'
    Write-Host '  3. Qualify Qwen4 exact GGUF + read-only PLE + RustingStrata 1.8.9'
    Write-Host '  4. Run Qwen4 seven-request semantic pilot'
    Write-Host '  5. Review and release Qwen3.6 48-request matrix'
    Write-Host '  6. Run released Qwen3.6 48-request matrix'
    Write-Host '  7. Review and release Qwen4 48-request matrix'
    Write-Host '  8. Run released Qwen4 48-request matrix'
    Write-Host '  9. Run approved legacy 42-request core (Gemma / Phi / Nemotron / DeepSeek trace)'
    Write-Host ' 10. Release conditional Nemotron six-request follow-up'
    Write-Host ' 11. Run released Nemotron conditional follow-up'
    Write-Host ' 12. Select Gemma winner for semantic cross-validation'
    Write-Host ' 13. Select Phi winner for semantic cross-validation'
    Write-Host ' 14. Run/resume the matched multi-model pipeline pilot'
    Write-Host ' 15. Export campaign review packet and open evidence folder'
    Write-Host ' 16. Review one run by RunId'
    Write-Host ' 17. Resume interrupted jobs'
    Write-Host ' 18. Resume one repaired model/scene lane'
    Write-Host ' 19. Run independent BM-TRACK and synthetic BM-ROUTE component pilots'
    Write-Host ' 20. Select BM-DISTILL helper after TRACK and v0.5 role-evidence review'
    Write-Host ' 21. Run selected BM-DISTILL packet candidate'
    Write-Host ' 22. Release direct/assisted Gemma comparison after packet approval'
    Write-Host ' 23. Run paired BM-DISTILL Gemma continuation'
    Write-Host ' 24. Record human-reviewed context/workload outcomes'
    Write-Host ' 25. Release one direct-Gemma Kestrel comparator (explicit rationale required)'
    Write-Host ' 26. Run the released one-shot direct-Gemma Kestrel comparator'
    Write-Host ' 27. Review archived matched Gemma G0 vs G5 BM-SYNTH evidence (no rerun)'
    Write-Host ' 28. Release one-shot G4 high-exploration viability retest (3072 context)'
    Write-Host ' 29. Run released one-shot G4 viability retest'
    Write-Host '  0. Return to the LocalAI launcher'
    Write-Host ''
}
while($true){
    Show-ECMenu
    $choice=Read-Host 'Select an option'
    try{
        switch($choice){
            '1'{Show-ECCampaignStatus;[void](Read-Host 'Press Enter to return')}
            '2'{Invoke-ECQwenPilot36;[void](Read-Host 'Press Enter to return')}
            '3'{Invoke-ECQwen4TechnicalQualification;[void](Read-Host 'Press Enter to return')}
            '4'{Invoke-ECQwenPilot4;[void](Read-Host 'Press Enter to return')}
            '5'{
                Write-Host 'Qwen3.6 release units require individual APPROVE and valid immutable evidence.'
                $unit=Read-Host 'Unit: BASELINE:BM-CHRON-001 / BASELINE:BM-SYNTH-001 / BASELINE:BM-WRITE-001 / BASELINE:BM-SEMANTIC-001 / PRESET-A / PRESET-B / PRESET-C'
                Release-ECQwenFullQueue -ModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -ReleaseUnit $unit
            }
            '6'{Invoke-ECQwenFull36;[void](Read-Host 'Press Enter to return')}
            '7'{Release-ECQwenFullQueue -ModelId 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS'}
            '8'{Invoke-ECQwenFull4;[void](Read-Host 'Press Enter to return')}
            '9'{
                $state=Get-ECState
                $review=Get-ECProperty -Object $state.PilotReviews -Name 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -Default $null
                if($null -eq $review -or [string]$review.Decision -ne 'APPROVE'){throw 'Legacy core release is sequenced after human approval of the Qwen3.6 seven-request semantic pilot.'}
                Invoke-ECLegacyCore
                [void](Read-Host 'Press Enter to return')
            }
            '10'{Release-ECNemotronConditional;[void](Read-Host 'Press Enter to return')}
            '11'{Invoke-ECLegacyPhase -Phase 'NEMOTRON_CONDITIONAL';[void](Read-Host 'Press Enter to return')}
            '12'{Select-ECWinner -ModelId 'Gemma-4-26B-A4B'}
            '13'{Select-ECWinner -ModelId 'Phi-4-mini-instruct'}
            '14'{
                Assert-ECNoQwenRuntime
                $pipeline=Join-Path $WorkspaceRoot 'Launcher\Modules\PipelineRunner\run.ps1'
                if(-not(Test-Path -LiteralPath $pipeline -PathType Leaf)){throw 'Pipeline Runner module is missing.'}
                $ceiling=Start-LocalAITemporaryProcessorCeiling -WorkspaceRoot $WorkspaceRoot -MaximumPerformancePercent ([int]$script:ECManifest.ExecutionPolicy.ProcessorMaximumPerformanceCeilingPercent)
                try{
                    & $pipeline -WorkspaceRoot $WorkspaceRoot -ModuleRoot (Split-Path -Parent $pipeline) -CampaignOnly
                }finally{
                    $restore=Restore-LocalAITemporaryProcessorCeiling -WorkspaceRoot $WorkspaceRoot
                    Write-Host ('Matched pipeline temporary processor ceiling restore: '+$restore.Status+' | '+$restore.Message) -ForegroundColor Green
                }
                [void](Read-Host 'Press Enter to return')
            }
            '15'{Export-ECReviewPacket;[void](Read-Host 'Press Enter to return')}
            '16'{Invoke-ECReviewOne}
            '17'{Resume-ECInterruptedJobs;[void](Read-Host 'Press Enter to return')}
            '18'{Invoke-ECResumeHeld;[void](Read-Host 'Press Enter to return')}
            '19'{Invoke-ECComponentPilots -RunTrack -RunRoute;[void](Read-Host 'Press Enter to return')}
            '20'{$helper=Read-Host 'Helper ModelId: Phi-4-mini-instruct or Nemotron-3-Nano-4B';$rationale=Read-Host 'TRACK and v0.5 role evidence rationale';Release-ECComponentDistillCandidate -ModelId $helper -Rationale $rationale}
            '21'{Invoke-ECComponentDistillPacket;[void](Read-Host 'Press Enter to return')}
            '22'{Release-ECComponentDistillContinuation;[void](Read-Host 'Press Enter to return')}
            '23'{Invoke-ECComponentDistillComparison;[void](Read-Host 'Press Enter to return')}
            '24'{Invoke-ECReviewDistillOutcome;[void](Read-Host 'Press Enter to return')}
            '25'{Invoke-ECReleaseKestrelDirectGemma;[void](Read-Host 'Press Enter to return')}
            '26'{Invoke-ECKestrelDirectGemma;[void](Read-Host 'Press Enter to return')}
            '27'{Invoke-ECReviewGemmaArchivedPair;[void](Read-Host 'Press Enter to return')}
            '28'{Invoke-ECReleaseGemmaG4Viability;[void](Read-Host 'Press Enter to return')}
            '29'{Invoke-ECGemmaG4Viability;[void](Read-Host 'Press Enter to return')}
            '0'{return}
            default{Write-Host 'Invalid selection.' -ForegroundColor Yellow;Start-Sleep -Milliseconds 700}
        }
    }catch{
        Write-Host ''
        Write-Host ('Execution campaign operation failed: '+$_.Exception.Message) -ForegroundColor Red
        [void](Read-Host 'Press Enter to return to the campaign menu')
    }
}
