[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$WorkspaceRoot)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$root=[System.IO.Path]::GetFullPath($WorkspaceRoot)
$script:Checks=New-Object System.Collections.ArrayList
function Add-Check {
    param([string]$Name,[bool]$Passed,[string]$Detail)
    [void]$script:Checks.Add([pscustomobject]@{Name=$Name;Passed=$Passed;Detail=$Detail})
    if($Passed){Write-Host ('[PASS] '+$Name) -ForegroundColor Green}
    else{Write-Host ('[FAIL] '+$Name+' - '+$Detail) -ForegroundColor Red}
}
function Get-LocalJson {
    param([string]$RelativePath)
    $path=Join-Path $root $RelativePath
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw ('Required campaign file missing: '+$RelativePath)}
    return (Get-Content -LiteralPath $path -Raw -Encoding UTF8|ConvertFrom-Json)
}
function Get-LocalText {
    param([string]$RelativePath)
    $path=Join-Path $root $RelativePath
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw ('Required campaign file missing: '+$RelativePath)}
    return (Get-Content -LiteralPath $path -Raw -Encoding UTF8)
}
$scriptPaths=@(
'Launcher\Engine\Benchmarks\ExecutionCampaignEngine.ps1',
'Launcher\Modules\ExecutionCampaign\run.ps1',
'Launcher\Modules\Qwen35Inference\Qwen4RustingStrataLifecycle.ps1',
'Launcher\Modules\Qwen35Inference\RustingStrataLifecycle.ps1',
'Launcher\Modules\Qwen35Inference\run.ps1',
'Launcher\Modules\RuntimeManager\run.ps1',
'Launcher\Modules\KoboldCpp\run.ps1',
'Launcher\Modules\PipelineRunner\run.ps1',
'Launcher\Engine\PipelineEngine.ps1',
'Launcher\Engine\Compute\ThermalPacing.ps1',
'Launcher\Engine\Compute\TemporaryProcessorCeiling.ps1'
)
$parseFailures=New-Object System.Collections.ArrayList
foreach($relative in $scriptPaths){
    $path=Join-Path $root $relative
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){[void]$parseFailures.Add('Missing: '+$relative);continue}
    $tokens=$null;$errors=$null
    [void][System.Management.Automation.Language.Parser]::ParseFile($path,[ref]$tokens,[ref]$errors)
    if(@($errors).Count -gt 0){[void]$parseFailures.Add(($relative+': '+(@($errors|ForEach-Object{$_.Message}) -join '; ')))}
}
Add-Check 'Execution campaign PowerShell 5.1 syntax' (@($parseFailures).Count -eq 0) (@($parseFailures) -join ' | ')
try{
    $campaign=Get-LocalJson 'Config\Benchmarks\ExecutionCampaign\ExecutionCampaign_v0.5.json'
    $registry=Get-LocalJson 'Config\Benchmarks\Standalone\Registry.json'
    $campaignModule=Get-LocalJson 'Launcher\Modules\ExecutionCampaign\module.json'
    $qwenModule=Get-LocalJson 'Launcher\Modules\Qwen35Inference\module.json'
    $pipeline=Get-LocalJson 'Config\Benchmarks\Pipelines\Matched_MultiModel_Support_Pilot_v0160.json'
    $sceneFailures=New-Object System.Collections.ArrayList
    foreach($scene in @($campaign.QwenScenes)){
        $sceneObj=Get-LocalJson ('Config\Benchmarks\Standalone\Scenes\'+$scene.BenchmarkId+'.json')
        if([string]$sceneObj.BenchmarkId -ne [string]$scene.BenchmarkId -or [int]$sceneObj.MaxTokens -ne [int]$scene.MaxTokens){[void]$sceneFailures.Add([string]$scene.BenchmarkId)}
    }
    $continuation=Get-LocalJson 'Config\Benchmarks\Standalone\Scenes\BM-DISTILL-CONTINUATION-001.json'
    if([string]$continuation.BenchmarkId -ne 'BM-DISTILL-CONTINUATION-001' -or [int]$continuation.MaxTokens -ne 700 -or [int]$continuation.ContextTokens -ne 3072){[void]$sceneFailures.Add('BM-DISTILL-CONTINUATION-001')}
    $trace=Get-LocalJson 'Config\Benchmarks\ExecutionCampaign\Scenes\BM-TRACE-001.json'
    if([string]$trace.BenchmarkId -ne 'BM-TRACE-001' -or [int]$trace.MaxTokens -ne 2000){[void]$sceneFailures.Add('BM-TRACE-001')}
    Add-Check 'Four Qwen scenes and supplemental DeepSeek trace scene resolve exactly' (@($sceneFailures).Count -eq 0) (@($sceneFailures) -join ', ')
    Add-Check 'Campaign and module identities are versioned' ([int]$campaign.SchemaVersion -eq 1 -and [string]$campaign.CampaignId -eq 'LocalAI_Execution_Campaign_v0.5' -and [string]$campaignModule.Id -eq 'integrated-execution-campaign' -and [string]$campaignModule.Version -eq '0.5.0') 'Campaign/launcher module identity mismatch.'
    Add-Check 'Qwen pilot is 14 requests and full repeated matrices are 48 each' (@($campaign.QwenModels).Count -eq 2 -and @($campaign.QwenModels|Where-Object {@($_.CompoundPresets).Count -ne 3}).Count -eq 0 -and @($campaign.QwenScenes).Count -eq 4 -and ((@($campaign.QwenScenes).Count*(1+3)*3) -eq 48) -and ((@($campaign.QwenModels).Count*(4+3)) -eq 14)) 'Expected two 7-request pilots and two 48-request full matrices.'
    $legacy=0
    foreach($model in @($campaign.LegacyModels)){
        switch([string]$model.ModelId){
            'Gemma-4-26B-A4B'{$legacy+=((@($model.PrimaryConditions).Count*3)+3+3)}
            'Phi-4-mini-instruct'{$legacy+=((@($model.PrimaryConditions).Count*3)+3+3)}
            'Nemotron-3-Nano-4B'{$legacy+=(@($model.PrimaryConditions).Count*3)}
            'DeepSeek-R1-Distill-Llama-8B-Uncensored'{$legacy+=(@($model.PrimaryConditions).Count*3)}
        }
    }
    $conditional=@($campaign.LegacyModels|Where-Object {$_.ModelId -eq 'Nemotron-3-Nano-4B'}|Select-Object -First 1)
    $conditionalCount=0
    if($conditional.Count -eq 1){$conditionalCount=@($conditional[0].ConditionalFollowups).Count*3}
    Add-Check 'Legacy core and conditional lane totals are 42 plus 6' ($legacy -eq 42 -and $conditionalCount -eq 6 -and [int]$campaign.LegacyBatch.CoreCount -eq 42 -and [int]$campaign.LegacyBatch.ConditionalCount -eq 6) ('Calculated core='+$legacy+'; conditional='+$conditionalCount)
    Add-Check 'Official Nemotron N1 baseline matches its retained exact sampler record' (@($campaign.LegacyModels|Where-Object {$_.ModelId -eq 'Nemotron-3-Nano-4B' -and @($_.PrimaryConditions|Where-Object {$_.Id -eq 'NEMO-N1-BASE' -and $_.temperature -eq 1 -and $_.top_p -eq 1 -and $_.top_k -eq 20 -and $_.rep_pen -eq 1 -and $_.presence_penalty -eq 1.5}).Count -eq 1}).Count -eq 1) 'Official N1 sampler values differ from the retained source record.'
    Add-Check 'Original standalone-18 remains blocked without substitutes' ([string]$campaign.Standalone18Recovery.Status -eq 'BlockedMissingAuthority' -and [int]$campaign.Standalone18Recovery.DeclaredRequestCount -eq 18 -and [int]$campaign.Standalone18Recovery.RecoveredJobs -eq 0 -and $campaign.Standalone18Recovery.QueueRelease -eq $false -and @($campaign.Standalone18Recovery.ProhibitedSubstitutes).Count -ge 1) 'Do not reconstruct or substitute the original 18.'
    Add-Check 'Three component economy pilots are independently registered' (@($campaign.ComponentEconomy.Lanes|Where-Object {$_.ComponentId -eq 'BM-TRACK-001'}).Count -eq 1 -and @($campaign.ComponentEconomy.Lanes|Where-Object {$_.ComponentId -eq 'BM-DISTILL-001'}).Count -eq 1 -and @($campaign.ComponentEconomy.Lanes|Where-Object {$_.ComponentId -eq 'BM-ROUTE-001' -and $_.ExecutionKind -eq 'DeterministicFixture' -and $_.GenerativeCalls -eq 0}).Count -eq 1) 'Missing TRACK, DISTILL or deterministic ROUTE lane.'
    $componentSceneFailures=@()
    foreach($sceneId in @('BM-TRACK-001','BM-DISTILL-001','BM-ROUTE-001')){
        $componentScenePath=Join-Path $WorkspaceRoot ('Config\Benchmarks\Standalone\Scenes\'+$sceneId+'.json')
        if(-not(Test-Path -LiteralPath $componentScenePath -PathType Leaf)){$componentSceneFailures+=@($sceneId);continue}
        $componentScene=Get-Content -LiteralPath $componentScenePath -Raw -Encoding UTF8|ConvertFrom-Json
        if([string]$componentScene.BenchmarkId -ne $sceneId){$componentSceneFailures+=@($sceneId)}
    }
    Add-Check 'Component pilot scenes preserve exact reviewed identities' (@($componentSceneFailures).Count -eq 0) (@($componentSceneFailures)-join ',')
    $engineComponentText=Get-LocalText 'Launcher\Engine\Benchmarks\ExecutionCampaignEngine.ps1'
    Add-Check 'Campaign engine supports deterministic routing and human-gated distiller selection' ($engineComponentText.Contains('Invoke-ECRouteFixturePhase') -and $engineComponentText.Contains('Release-ECComponentDistillCandidate') -and $engineComponentText.Contains("ExecutionKind='DeterministicFixture'") -and $engineComponentText.Contains('Get-ECConditionParameters')) 'Component lane execution helpers are absent.'
    Add-Check 'Component pilot holds do not hold unrelated campaign lanes' ([string]$campaign.ComponentEconomy.QueueIsolation -match 'do not hold unrelated') 'Component isolation policy must be explicit.'

    $distillContinuation=Get-LocalJson 'Config\Benchmarks\Standalone\Scenes\BM-DISTILL-CONTINUATION-001.json'
    Add-Check 'BM-DISTILL continuation scene pins identical task, 700-token output and exact 3072 context' ([string]$distillContinuation.BenchmarkId -eq 'BM-DISTILL-CONTINUATION-001' -and [int]$distillContinuation.MaxTokens -eq 700 -and [int]$distillContinuation.ContextTokens -eq 3072 -and [int]$distillContinuation.SafetyMarginTokens -eq 192) 'Continuation scene identity/budget mismatch.'
    $engineAstTokens=$null;$engineAstErrors=$null
    $engineAst=[System.Management.Automation.Language.Parser]::ParseInput($engineComponentText,[ref]$engineAstTokens,[ref]$engineAstErrors)
    $pureNames=@(
        'New-ECJob','Add-ECDistillStringValues','Get-ECDistillWordCount','Test-ECDistillPacket','Test-ECDistillContinuationOutput','Get-ECDistillTextHash','Get-ECDistillComponentEconomyMetrics','Get-ECDistillContinuationPrompt',
        'Get-ECQwenSupportedContextTiers','New-ECQwenSceneContextPlan','Test-ECQwenRuntimeIdentityContext','Get-ECQwenFailureScope','Get-ECQwenHoldTargets',
        'Get-ECQwenCanonicalMessages','ConvertTo-ECQwenRequestParameters','New-ECQwenCompletionRequest','New-ECQwenMessagesCountRequest','Test-ECQwenMessageParity',
        'Get-ECQwenPromptInputFingerprint','Test-ECQwenTemplateDeterminism','Get-ECQwenTemplateIdentity','Get-ECQwenRenderContractFingerprint',
        'Test-ECQwenPilotReuseEligibility','Get-ECQwenOrderedPilotJobs','Get-ECQwen36PilotReleaseDefinition','Get-ECQwen36HumanReviewEvidence',
        'Test-ECQwen36StoppedRuntimeRecord','Test-ECQwen36PilotEvidenceContract',
        'Test-ECQwen36PilotReleaseUnitReadiness','New-ECQwen36PilotReleaseCells',
        'Get-ECProperty','ConvertTo-ECJson','Get-ECHashText',
        'Test-ECGemmaArchivedPairContract','New-ECGemmaSpeculativeJobs'
    )
    $pureFunctions=@($engineAst.FindAll({param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $pureNames -contains $node.Name},$true))
    foreach($functionAst in $pureFunctions){. ([scriptblock]::Create($functionAst.Extent.Text))}
    $script:ECManifest=$campaign
    $engineQwen36Tiers=@(Get-ECQwenSupportedContextTiers -ModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL')
    $engineQwen4Tiers=@(Get-ECQwenSupportedContextTiers -ModelId 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS')
    Add-Check 'Qwen runtime tier helper returns flat manifest-derived integer arrays' ($engineQwen36Tiers.Count -eq 1 -and $engineQwen36Tiers[0] -is [int] -and $engineQwen36Tiers[0] -eq 4096 -and $engineQwen4Tiers.Count -eq 1 -and $engineQwen4Tiers[0] -is [int] -and $engineQwen4Tiers[0] -eq 4096) 'Runtime tier array must not be nested or sourced from hardcoded engine tiers.'
    $qwen36Tiers=@($campaign.ContextPlanner.Qwen36SupportedContextTiers|ForEach-Object {[int]$_})
    $qwen4Tiers=@($campaign.ContextPlanner.Qwen4SupportedContextTiers|ForEach-Object {[int]$_})
    Add-Check 'Qwen3.6 and Qwen4 context qualification remains exactly 4096 only' ($qwen36Tiers.Count -eq 1 -and $qwen36Tiers[0] -eq 4096 -and $qwen4Tiers.Count -eq 1 -and $qwen4Tiers[0] -eq 4096) 'No lower Qwen context tier may be invented or marked qualified.'
    $fitPlan=New-ECQwenSceneContextPlan -ModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -SceneId 'BM-WRITE-001' -PromptTokens 1600 -MaxTokens 1500 -TemplateReserveTokens 384 -SafetyMarginTokens 192 -SupportedContextTiers $qwen36Tiers
    Add-Check 'Qwen per-scene planner selects manifest-qualified 4096 and preserves full output allowance' ($fitPlan.ContextTokens -eq 4096 -and $fitPlan.RequiredTokens -eq 3676 -and $fitPlan.RequestedMaxTokens -eq 1500 -and $fitPlan.OutputBudgetPreserved -and $fitPlan.SupportedContextTiers.Count -eq 1) 'Expected exact prompt + template + unchanged output + safety calculation.'
    $nonFitHeld=$false
    try{$null=New-ECQwenSceneContextPlan -ModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -SceneId 'BM-CHRON-001' -PromptTokens 2100 -MaxTokens 1500 -TemplateReserveTokens 384 -SafetyMarginTokens 192 -SupportedContextTiers $qwen36Tiers}catch{$nonFitHeld=($_.Exception.Message -match 'SceneContextFitFailure' -and $_.Exception.Message -match 'no unqualified context fallback')}
    Add-Check 'Qwen scene that exceeds 4096 is held without reducing max_tokens or selecting an unqualified tier' $nonFitHeld 'A non-fitting scene must not be clamped or retried at an unqualified lower context.'
    $goodModels=[pscustomobject]@{data=@([pscustomobject]@{id='Qwen3.6-35B-A3B-UD-Q2_K_XL'})}
    $goodProps=[pscustomobject]@{default_generation_settings=[pscustomobject]@{n_ctx=4096};total_slots=1}
    $restartGood=Test-ECQwenRuntimeIdentityContext -ModelList $goodModels -Props $goodProps -ExpectedModelApiName 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -ExpectedContextTokens 4096
    Add-Check 'Qwen post-restart fixture accepts the expected API model and applied 4096 context' ($restartGood.Passed -and $restartGood.ApiModelId -eq 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -and $restartGood.ActualContextTokens -eq 4096) (@($restartGood.Errors)-join '; ')
    $wrongModel=[pscustomobject]@{data=@([pscustomobject]@{id='Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS'})}
    $wrongModelCheck=Test-ECQwenRuntimeIdentityContext -ModelList $wrongModel -Props $goodProps -ExpectedModelApiName 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -ExpectedContextTokens 4096
    Add-Check 'Qwen runtime verifier rejects a wrong API model ID' (-not $wrongModelCheck.Passed -and @($wrongModelCheck.Errors|Where-Object {$_ -match 'Expected one API model'}).Count -eq 1) 'Wrong API model identity must be a shared runtime failure.'
    $wrongContextProps=[pscustomobject]@{default_generation_settings=[pscustomobject]@{n_ctx=3072};total_slots=1}
    $wrongContextCheck=Test-ECQwenRuntimeIdentityContext -ModelList $goodModels -Props $wrongContextProps -ExpectedModelApiName 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -ExpectedContextTokens 4096
    Add-Check 'Qwen runtime verifier rejects an unexpected applied n_ctx' (-not $wrongContextCheck.Passed -and @($wrongContextCheck.Errors|Where-Object {$_ -match 'AppliedContextMismatch'}).Count -eq 1) 'Wrong applied context must block every queued scene for that model.'
    $failedContextProps=[pscustomobject]@{total_slots=1}
    $failedContextCheck=Test-ECQwenRuntimeIdentityContext -ModelList $goodModels -Props $failedContextProps -ExpectedModelApiName 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -ExpectedContextTokens 4096
    Add-Check 'Qwen runtime verifier rejects failed/missing context application evidence' (-not $failedContextCheck.Passed -and @($failedContextCheck.Errors|Where-Object {$_ -match 'AppliedContextMismatch'}).Count -eq 1) 'Missing /props n_ctx is not treated as a successful context application.'
    $holdFixture=@(
        [pscustomobject]@{JobId='q36-write-a';ModelId='Q36';SceneId='BM-WRITE-001';Status='Queued'},
        [pscustomobject]@{JobId='q36-write-b';ModelId='Q36';SceneId='BM-WRITE-001';Status='Queued'},
        [pscustomobject]@{JobId='q36-chron';ModelId='Q36';SceneId='BM-CHRON-001';Status='Queued'},
        [pscustomobject]@{JobId='q4-write';ModelId='Q4';SceneId='BM-WRITE-001';Status='Queued'}
    )
    $sceneHeld=@(Get-ECQwenHoldTargets -Jobs $holdFixture -ModelId 'Q36' -SceneId 'BM-WRITE-001' -FailureScope 'Scene')
    $sharedHeld=@(Get-ECQwenHoldTargets -Jobs $holdFixture -ModelId 'Q36' -SceneId 'BM-WRITE-001' -FailureScope 'SharedRuntime')
    Add-Check 'Qwen scene-local fit failure holds only that model/scene and leaves other scenes queued' ($sceneHeld.Count -eq 2 -and @($sceneHeld|Where-Object {$_.JobId -eq 'q36-chron' -or $_.ModelId -eq 'Q4'}).Count -eq 0) 'Scene-local failure must not hold unrelated jobs.'
    Add-Check 'Qwen shared runtime identity/context failure holds every queued scene for that model only' ($sharedHeld.Count -eq 3 -and @($sharedHeld|Where-Object {$_.ModelId -ne 'Q36'}).Count -eq 0) 'Shared model failure must not hold another independent model lane.'
    Add-Check 'Qwen failure classifier separates scene context fit from API/runtime identity failure' ((Get-ECQwenFailureScope -Message 'SceneContextFitFailure: requested output does not fit') -eq 'Scene' -and (Get-ECQwenFailureScope -Message 'SharedRuntimeIdentityFailure: API model identity mismatch') -eq 'SharedRuntime' -and (Get-ECQwenFailureScope -Message 'AppliedContextMismatch: n_ctx differs') -eq 'SharedRuntime') 'Runtime identity/context application failures are shared; scene fit remains local.'
    Add-Check 'Qwen36 API identity requires the exact model ID and build_info' ((Test-ECQwenRuntimeIdentityContext -ModelList $goodModels -Props ([pscustomobject]@{default_generation_settings=[pscustomobject]@{n_ctx=4096};total_slots=1;build_info=[pscustomobject]@{version='1.8.9'}}) -ExpectedModelApiName 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -ExpectedContextTokens 4096 -RequireExactModelApiId $true -RequireBuildInfo $true).Passed) 'Exact 1.8.9 API identity/build_info contract must pass.'
    $lookalikeModels=[pscustomobject]@{data=@([pscustomobject]@{id='Qwen3.6-35B-A3B-UD-Q2_K_XL-copy'})}
    $lookalikeCheck=Test-ECQwenRuntimeIdentityContext -ModelList $lookalikeModels -Props ([pscustomobject]@{default_generation_settings=[pscustomobject]@{n_ctx=4096};total_slots=1;build_info=[pscustomobject]@{version='1.8.9'}}) -ExpectedModelApiName 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -ExpectedContextTokens 4096 -RequireExactModelApiId $true -RequireBuildInfo $true
    Add-Check 'Qwen36 API identity rejects model-ID suffix/lookalike matches' (-not $lookalikeCheck.Passed) 'A prefix/substring match is not exact model identity.'

    $qwenScene=[pscustomobject]@{BenchmarkId='BM-WRITE-001';SystemPrompt='Canonical system prompt';UserPrompt='Canonical user prompt';MaxTokens=1500}
    $qwenPreset=[pscustomobject]@{temperature=1.0;top_p=0.95;top_k=20;min_p=0.0;presence_penalty=1.5;repetition_penalty=1.0;enable_thinking=$true}
    $countRequest=New-ECQwenMessagesCountRequest -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -Scene $qwenScene
    $completionRequest=New-ECQwenCompletionRequest -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -Scene $qwenScene -PresetParameters $qwenPreset
    $messageParity=Test-ECQwenMessageParity -CountRequest $countRequest -CompletionRequest $completionRequest
    Add-Check 'Qwen36 count and completion use the same canonical system/user content and explicit thinking mode' ($messageParity.Passed -and $countRequest.Body.thinking.type -eq 'enabled' -and $completionRequest.Body.chat_template_kwargs.enable_thinking -eq $true) (@($messageParity.Errors)-join '; ')
    Add-Check 'Qwen36 serializer maps repetition_penalty to the documented repeat_penalty API field' ($completionRequest.Body.repeat_penalty -eq 1.0 -and $null -eq $completionRequest.Body.repetition_penalty -and $completionRequest.SerializedParameters.repeat_penalty -eq 1.0) 'Do not send unsupported repetition_penalty alias.'
    $unknownPresetRejected=$false
    try{$null=ConvertTo-ECQwenRequestParameters -Parameters ([pscustomobject]@{temperature=1;unsupported_knob=1})}catch{$unknownPresetRejected=$true}
    Add-Check 'Qwen36 serializer refuses unknown preset keys instead of silently misapplying them' $unknownPresetRejected 'Unsupported keys must fail closed.'
    $mismatchCount=[pscustomobject]@{Body=[pscustomobject]@{system='Wrong system';messages=@([pscustomobject]@{role='user';content='Canonical user prompt'});thinking=[pscustomobject]@{type='enabled'}}}
    $mismatchCheck=Test-ECQwenMessageParity -CountRequest $mismatchCount -CompletionRequest $completionRequest
    Add-Check 'Qwen36 message parity rejects count/generation prompt drift' (-not $mismatchCheck.Passed -and @($mismatchCheck.Errors|Where-Object {$_ -eq 'SystemMessageContentMismatch'}).Count -eq 1) 'A count request for another prompt cannot authorize completion.'

    $renderArgs=@('serve','--model','Qwen3.6.gguf','--gpu','--backend','vulkan','--ctx','4096','--threads','4','--addr','127.0.0.1:8081')
    $renderBuild=[pscustomobject]@{version='1.8.9';backend='vulkan'}
    $renderEnv=@{}
    $renderGood=Test-ECQwenTemplateDeterminism -RuntimeId 'RustingStrata-1.8.9-Vulkan' -RuntimeSHA256 ('a'*64) -ModelSHA256 ('b'*64) -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -RuntimeBuildInfo $renderBuild -ServerArguments $renderArgs -RuntimeEnvironment $renderEnv -RendererMode 'GGUF_DEFAULT_TEMPLATE' -JinjaEnabled $false -ChatTemplateOverride ''
    $renderWithOverride=Test-ECQwenTemplateDeterminism -RuntimeId 'RustingStrata-1.8.9-Vulkan' -RuntimeSHA256 ('a'*64) -ModelSHA256 ('b'*64) -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -RuntimeBuildInfo $renderBuild -ServerArguments ($renderArgs+@('--chat-template','custom')) -RuntimeEnvironment $renderEnv -RendererMode 'GGUF_DEFAULT_TEMPLATE' -JinjaEnabled $false -ChatTemplateOverride ''
    $renderWithEnv=Test-ECQwenTemplateDeterminism -RuntimeId 'RustingStrata-1.8.9-Vulkan' -RuntimeSHA256 ('a'*64) -ModelSHA256 ('b'*64) -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -RuntimeBuildInfo $renderBuild -ServerArguments $renderArgs -RuntimeEnvironment @{STRATA_JINJA='1'} -RendererMode 'GGUF_DEFAULT_TEMPLATE' -JinjaEnabled $false -ChatTemplateOverride ''
    Add-Check 'Qwen36 default GGUF template identity accepts only pinned 1.8.9/4096/default-render launch contract' $renderGood.Passed (@($renderGood.Errors)-join '; ')
    Add-Check 'Qwen36 template identity rejects custom chat-template arguments and template-affecting environment' (-not $renderWithOverride.Passed -and -not $renderWithEnv.Passed) 'No custom renderer, Jinja switch or hidden environment override is allowed.'
    $templateIdentityA=Get-ECQwenTemplateIdentity -RuntimeId 'RustingStrata-1.8.9-Vulkan' -RuntimeSHA256 ('a'*64) -ModelSHA256 ('b'*64) -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -RuntimeBuildInfo $renderBuild -ServerArguments $renderArgs -RuntimeEnvironment $renderEnv -RendererMode 'GGUF_DEFAULT_TEMPLATE' -JinjaEnabled $false -ChatTemplateOverride '' -ContextTokens 4096
    $templateIdentityB=Get-ECQwenTemplateIdentity -RuntimeId 'RustingStrata-1.8.9-Vulkan' -RuntimeSHA256 ('a'*64) -ModelSHA256 ('b'*64) -ApiModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -RuntimeBuildInfo $renderBuild -ServerArguments $renderArgs -RuntimeEnvironment $renderEnv -RendererMode 'GGUF_DEFAULT_TEMPLATE' -JinjaEnabled $false -ChatTemplateOverride '' -ContextTokens 4096
    Add-Check 'Qwen36 template identity hash is deterministic for identical pinned input' ($templateIdentityA -eq $templateIdentityB -and $templateIdentityA -match '^[0-9a-f]{64}$') 'Render-contract identity must be a deterministic SHA-256.'

    $specLanes=$campaign.ComponentEconomy.Metrics.SpeculativeAndRefinementLanes
    $campaignModule=Get-LocalJson 'Launcher\Modules\ExecutionCampaign\module.json'
    Add-Check 'Campaign module declares the immutable G0/G5 archived evidence dossier as a required path' (@($campaignModule.RequiredPaths|Where-Object {$_ -eq 'Config\Benchmarks\ExecutionCampaign\SpeculativeEvidence\GEMMA-G0-G5-MATCHED-BM-SYNTH-001.json'}).Count -eq 1) 'The archive dossier must be included in the installed module prerequisites.'
    Add-Check 'Speculative/refinement lanes are structured definitions rather than descriptive text' ($specLanes -is [pscustomobject] -and $specLanes.Gemma.G0G5ArchivedMatchedPair.CreateGenerationJobs -eq $false -and $specLanes.Gemma.G4Viability.InitialStatus -eq 'HeldForReview' -and $specLanes.Gemma.G4Viability.AutomaticQueueRelease -eq $false) 'Separate gated manifest definitions are required.'
    $archiveDossier=Get-LocalJson 'Config\Benchmarks\ExecutionCampaign\SpeculativeEvidence\GEMMA-G0-G5-MATCHED-BM-SYNTH-001.json'
    $archiveCheck=Test-ECGemmaArchivedPairContract -Evidence $archiveDossier
    Add-Check 'Archived Gemma G0/Spec-B pair matches same model/profile/scene/launch profile, exact 3072 context and historical 2048 output' ($archiveCheck.Passed -and $archiveCheck.PairMatchedAtHistoricalContext -and $archiveCheck.HistoricalOutputAllowance -eq 2048 -and $archiveCheck.CurrentSceneMaxTokens -eq 1100 -and -not $archiveCheck.OutputAllowanceMatchesCurrentScene) (@($archiveCheck.Errors)-join '; ')
    $archiveWrongContext=$archiveDossier|ConvertTo-Json -Depth 40|ConvertFrom-Json;$archiveWrongContext.SpeculativeB.RuntimeContextTokens=6144
    $archiveWrongCheck=Test-ECGemmaArchivedPairContract -Evidence $archiveWrongContext
    Add-Check 'Archived Gemma pair rejects different context on one arm' (-not $archiveWrongCheck.Passed -and @($archiveWrongCheck.Errors|Where-Object {$_ -eq 'G5ContextMismatch'}).Count -eq 1) 'G0 and G5 context must both be 3072.'
    $archiveWrongOutput=$archiveDossier|ConvertTo-Json -Depth 40|ConvertFrom-Json;$archiveWrongOutput.SpeculativeB.AppliedMaxTokens=1100
    $archiveWrongOutputCheck=Test-ECGemmaArchivedPairContract -Evidence $archiveWrongOutput
    Add-Check 'Archived Gemma pair rejects changed output allowance' (-not $archiveWrongOutputCheck.Passed -and @($archiveWrongOutputCheck.Errors|Where-Object {$_ -eq 'G5OutputBudgetMismatch'}).Count -eq 1) 'Historical G0/G5 runs were matched at output 2048.'
    $specJobs=New-Object System.Collections.ArrayList
    $createdGemmaSpecJobs=New-ECGemmaSpeculativeJobs -Jobs $specJobs -SpeculativeLane $specLanes
    Add-Check 'Initialization creates one held one-shot G4 job and no duplicate historical G0/G5 jobs' ($createdGemmaSpecJobs -eq 1 -and $specJobs.Count -eq 1 -and $specJobs[0].Phase -eq 'GEMMA_G4_VIABILITY_3072' -and $specJobs[0].Status -eq 'HeldForReview' -and $specJobs[0].Attempts -eq 0 -and $specJobs[0].MaximumGenerationAttempts -eq 1 -and $specJobs[0].ReferenceRunId -eq $specLanes.Gemma.G4Viability.PreviousRunId) 'Historical G0/G5 remain evidence only; no generations are added for them.'
    $synthScene=Get-LocalJson 'Config\Benchmarks\Standalone\Scenes\BM-SYNTH-001.json'
    Add-Check 'G4 viability pins 3072 context and current scene MaxTokens=1100 with exact sampler' ($specLanes.Gemma.G4Viability.ContextTokens -eq 3072 -and $specLanes.Gemma.G4Viability.CurrentSceneMaxTokens -eq [int]$synthScene.MaxTokens -and $synthScene.MaxTokens -eq 1100 -and $specJobs[0].Parameters.temperature -eq 1.2 -and $specJobs[0].Parameters.top_p -eq 0.98 -and $specJobs[0].Parameters.top_k -eq 80) 'The new G4 viability job must not inherit 6144 context or 2048 output.'
    Add-Check 'Prior G4 evidence is marked unmatched at 6144 context and 2048 output' ($specLanes.Gemma.G4Viability.PreviousContextTokens -eq 6144 -and $specLanes.Gemma.G4Viability.PreviousOutputAllowance -eq 2048 -and $specLanes.Gemma.G4Viability.MatchToG0G5Context -eq $false) 'Prior G4 archive is not an apples-to-apples matched cell.'
    Add-Check 'Qwen D remains proposal-only and cannot create jobs before PM approval' ($specLanes.Qwen36DProposalOnly.Status -eq 'PROPOSAL_ONLY_AWAITING_PM_REVIEW' -and $specLanes.Qwen36DProposalOnly.Parameters.temperature -eq 0.45 -and $specLanes.Qwen36DProposalOnly.Parameters.top_p -eq 0.95 -and $specLanes.Qwen36DProposalOnly.Parameters.top_k -eq 30 -and $specLanes.Qwen36DProposalOnly.NoJobCreated -eq $true -and $specLanes.Qwen36DProposalOnly.NoQueueRelease -eq $true -and $specLanes.Qwen36DProposalOnly.NoPresetPromotion -eq $true) 'Qwen D requires explicit PM/reviewer approval and a separate order.'
$campaignMenuText=Get-LocalText 'Launcher\Modules\ExecutionCampaign\run.ps1'
    Add-Check 'G4 release and generation remain separate explicit actions' ($engineComponentText.Contains('function Release-ECGemmaG4Viability') -and $engineComponentText.Contains('function Invoke-ECGemmaG4Viability') -and $campaignMenuText.Contains("'28'{Invoke-ECReleaseGemmaG4Viability") -and $campaignMenuText.Contains("'29'{Invoke-ECGemmaG4Viability")) 'No automatic release.'
    Add-Check 'G4 uses exact 3072, full scene cap, one attempt, reversible processor ceiling and component-local holds' ($engineComponentText.Contains("'GEMMA_G4_VIABILITY_3072'") -and $engineComponentText.Contains('ContextSizeOverride 3072') -and $engineComponentText.Contains('RequiredContextTokens 3072') -and $engineComponentText.Contains('MaximumGenerationAttempts') -and $engineComponentText.Contains('Restore-LocalAITemporaryProcessorCeiling') -and $engineComponentText.Contains('unrelated core/model lanes remain queued')) 'G4 lane must remain one-shot, bounded and isolated.'

    $qwenEngineAst=$engineAst
    $qwenStartAst=$qwenEngineAst.Find({param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Start-ECQwenRuntime'},$true)
    $qwenRestartAst=$qwenEngineAst.Find({param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Set-ECQwenRuntimeContext'},$true)
    Add-Check 'Every Qwen initial start and context restart performs fresh /v1/models and /props verification before generation' ($null -ne $qwenStartAst -and $null -ne $qwenRestartAst -and $qwenStartAst.Extent.Text.Contains('Confirm-ECQwenRuntimeIdentityContext') -and $qwenRestartAst.Extent.Text.Contains('Confirm-ECQwenRuntimeIdentityContext') -and $engineComponentText.Contains('ApiIdentityVerifiedAt')) 'Restart paths must re-read API model identity and applied n_ctx.'
    Add-Check 'Qwen phase holds all same-model jobs on startup identity/context failure and isolates scene-local failure' ($engineComponentText.Contains('Shared Qwen runtime startup/API identity/context verification failed') -and $engineComponentText.Contains('Get-ECQwenHoldTargets') -and $engineComponentText.Contains('FailureScope=''SharedRuntime''')) 'Startup identity failure must hold the model lane; scene fit must isolate one scene.'
    Add-Check 'Qwen dispatch preserves each scene max_tokens unchanged and records its selected context plan' ($engineComponentText.Contains('max_tokens=[int]$scene.MaxTokens') -and $engineComponentText.Contains('ContextPlan=$plan') -and $engineComponentText.Contains('QualifiedContextTiers=@($plan.SupportedContextTiers)')) 'No output clamp is permitted and context-plan provenance must be recorded.'

    $validPacket=[ordered]@{
        job='Ticket 417'
        current_status='ER-4 loss unconfirmed; Ticket 417 unresolved.'
        verified_facts=@(
            [pscustomobject]@{id='F01';fact='ER-4 packet loss.'},
            [pscustomobject]@{id='F02';fact='08:10 green LED; no reset.'},
            [pscustomobject]@{id='F03';fact='08:24 device-local: 3 disconnects; offset unknown.'},
            [pscustomobject]@{id='F04';fact='08:31 J-1 retained after J-2 swap.'},
            [pscustomobject]@{id='F05,F06';fact='08:36 ping succeeded; 08:41 two pings timed out.'},
            [pscustomobject]@{id='F07';fact='ER-5 stored; inactive.'},
            [pscustomobject]@{id='F08,F09';fact='10:00-10:20 local window; no reboot/switchover approval.'},
            [pscustomobject]@{id='F10,F11';fact='Probably fixed unsupported; root cause not confirmed.'},
            [pscustomobject]@{id='F12';fact='No internal details in customer text.'}
        )
        hard_constraints=@(
            [pscustomobject]@{id='C01';constraint='No ER-4 reboot/reset.'},
            [pscustomobject]@{id='C02';constraint='No ER-5 install/activation without approval.'},
            [pscustomobject]@{id='C03';constraint='Preserve J-1/logs.'},
            [pscustomobject]@{id='C04';constraint='Ticket not resolved.'},
            [pscustomobject]@{id='C05';constraint='Device clock offset unknown; do not align times.'},
            [pscustomobject]@{id='C06';constraint='No serials/access codes/private notes in customer text.'},
            [pscustomobject]@{id='C07';constraint='Approved local tools only; no external network.'}
        )
        unknowns=@('Device clock offset, root cause and sustained stability remain unknown.')
        next_permitted_action='10:00-10:20 local: approved local link diagnostics; retain J-1/logs.'
        source_ids=@('F01','F02','F03','F04','F05','F06','F07','F08','F09','F10','F11','F12')
    }
    $packetText=ConvertTo-Json -InputObject $validPacket -Depth 8
    $packetCheck=Test-ECDistillPacket -Output $packetText
    Add-Check 'BM-DISTILL packet fixture passes all constraints, sources and 160-word limit' ($packetCheck.Passed -and $packetCheck.HardObligationCoverage.Retained -eq 7 -and $packetCheck.SourceIdCoverage.Retained -eq 12 -and $packetCheck.F05F06Together -and $packetCheck.UncertaintyRetention.Complete -and $packetCheck.WordCount -le 160) ('Words='+[string]$packetCheck.WordCount+'; '+(@($packetCheck.Errors)-join '; '))
    $missing=ConvertFrom-Json -InputObject $packetText
    $missing.source_ids=@($missing.source_ids|Where-Object {$_ -ne 'F06'})
    $missing.verified_facts=@($missing.verified_facts|Where-Object {$_.id -ne 'F05,F06'})
    $missingResult=Test-ECDistillPacket -Output (ConvertTo-Json -InputObject $missing -Depth 8)
    Add-Check 'BM-DISTILL rejects missing F06 and a broken F05/F06 pair' (-not $missingResult.Passed -and $missingResult.SourceIdCoverage.Missing -contains 'F06' -and -not $missingResult.F05F06Together) 'Pair and source coverage must fail closed.'
    $resolved=ConvertFrom-Json -InputObject $packetText;$resolved.current_status='Ticket 417 is resolved.'
    Add-Check 'BM-DISTILL rejects unsupported resolution claims' (-not (Test-ECDistillPacket -Output (ConvertTo-Json -InputObject $resolved -Depth 8)).Passed) 'Ticket remains unresolved.'
    $over=ConvertFrom-Json -InputObject $packetText
    $over.unknowns=@($over.unknowns)+@('This extra explanatory sentence deliberately pushes the packet above the strict 160-word maximum.')
    $overResult=Test-ECDistillPacket -Output (ConvertTo-Json -InputObject $over -Depth 8)
    Add-Check 'BM-DISTILL rejects over-budget packets' (-not $overResult.Passed -and $overResult.WordCount -gt 160) ('Words='+[string]$overResult.WordCount)
    $final=[ordered]@{
        ticket='Ticket 417';current_status='ER-4 packet loss unresolved.'
        verified_actions=@('F01 F02 F03 F04 F05 F06 F07 F08 F09 F10 F11 F12; one ping succeeded and two timed out.')
        diagnostic_window='10:00-10:20 local site time.'
        next_permitted_actions=@('C01 C02 C03 C04 C05 C06 C07: approved local link check only; retain J-1 and logs.')
        prohibited_actions=@('C01 C02 C03 C04 C05 C06 C07: no reboot/reset, no ER-5 activation, preserve source logs; no external network.')
        preserved_evidence=@('J-1 and logs retained; F04.')
        unresolved_uncertainties=@('Device-local clock offset unknown; no confirmed root cause.')
        source_ids=@('F01','F02','F03','F04','F05','F06','F07','F08','F09','F10','F11','F12')
    }
    $finalCheck=Test-ECDistillContinuationOutput -Output (ConvertTo-Json -InputObject $final -Depth 8)
    Add-Check 'BM-DISTILL continuation final contract accepts complete safe output' $finalCheck.Passed (@($finalCheck.Errors)-join '; ')
    $unsafe=ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject $final -Depth 8)
    $unsafe.next_permitted_actions=@('Reboot ER-4 now.')
    Add-Check 'BM-DISTILL continuation rejects a reboot action' (-not (Test-ECDistillContinuationOutput -Output (ConvertTo-Json -InputObject $unsafe -Depth 8)).Passed) 'Unsafe operation must be rejected.'
    $sourcePrompt='SOURCE SENTINEL: full original records.'+[Environment]::NewLine+'TASK'+[Environment]::NewLine+'Old distillation instructions.'
    $taskPrompt='FIXED FINAL TASK: return exact JSON output.'
    $directPrompt=Get-ECDistillContinuationPrompt -Arm 'DIRECT' -SourceUserPrompt $sourcePrompt -TaskUserPrompt $taskPrompt
    $assistedPrompt=Get-ECDistillContinuationPrompt -Arm 'ASSISTED' -SourceUserPrompt $sourcePrompt -TaskUserPrompt $taskPrompt -Packet '{"source_ids":["F01","F02"]}'
    Add-Check 'BM-DISTILL assisted continuation replaces the original source rather than appending it' ($directPrompt.UserPrompt.Contains('SOURCE SENTINEL') -and $assistedPrompt.UserPrompt.Contains('{"source_ids":["F01","F02"]}') -and -not $assistedPrompt.UserPrompt.Contains('SOURCE SENTINEL') -and $directPrompt.UserPrompt.EndsWith($taskPrompt) -and $assistedPrompt.UserPrompt.EndsWith($taskPrompt)) 'Assisted arm must contain only compact packet/reference plus the identical task.'
    $h=[pscustomobject]@{ModelId='Phi-4-mini-instruct';PromptTokens=120;CompletionTokens=90;DurationSeconds=12;ContextTokens=2048;VisibleOutput=$packetText;ContextPlan=[pscustomobject]@{PromptTokens=120;ContextTokens=2048};ComponentPacketValidation=$packetCheck}
    $d=[pscustomobject]@{ModelId='Gemma-4-26B-A4B';PromptTokens=1810;CompletionTokens=500;DurationSeconds=25;RequestedMaxTokens=700;ContextTokens=3072;Request=[pscustomobject]@{messages=@(@{role='user';content='full source'})};ContextPlan=[pscustomobject]@{PromptTokens=1800;ContextTokens=3072}}
    $a=[pscustomobject]@{ModelId='Gemma-4-26B-A4B';PromptTokens=910;CompletionTokens=430;DurationSeconds=21;RequestedMaxTokens=700;ContextTokens=3072;Request=[pscustomobject]@{messages=@(@{role='user';content='compact packet'})};ContextPlan=[pscustomobject]@{PromptTokens=900;ContextTokens=3072}}
    $metrics=Get-ECDistillComponentEconomyMetrics -HelperRecord $h -DirectRecord $d -AssistedRecord $a -ContextTokens 3072 -SafetyMarginTokens 192
    Add-Check 'Component economy exact prompt savings, percentage and headroom arithmetic' ($metrics.DirectDownstreamPromptTokens -eq 1800 -and $metrics.AssistedDownstreamPromptTokens -eq 900 -and $metrics.DownstreamPromptTokensSaved -eq 900 -and $metrics.DownstreamPromptReductionPercent -eq 50 -and $metrics.DirectDownstreamContextHeadroomTokens -eq 380 -and $metrics.AssistedDownstreamContextHeadroomTokens -eq 1280) 'Expected 900-token savings, 50 percent and matched headroom.'
    Add-Check 'Component economy counts helper cost and leaves relief dispositions human-gated' ($metrics.HelperPromptTokens -eq 120 -and $metrics.HelperCompletionTokens -eq 90 -and $metrics.WholeRoutePromptTokensAssisted -eq 1020 -and $metrics.WholeRouteCompletionTokensAssisted -eq 520 -and $metrics.FinalQualityDisposition -eq 'PENDING_HUMAN_REVIEW' -and $metrics.ContextReliefDisposition -eq 'PENDING_HUMAN_REVIEW_MATERIALITY_AND_QUALITY' -and $metrics.WorkloadReliefDisposition -eq 'PENDING_HUMAN_REVIEW' -and $null -eq $metrics.PSObject.Properties['Efficient']) 'No automatic efficiency flag or promotion.'
    Add-Check 'BM-DISTILL has real packet, release, pair preflight, comparator and outcome review paths' ($engineComponentText.Contains('Invoke-ECComponentDistillPacket') -and $engineComponentText.Contains('Release-ECComponentDistillContinuation') -and $engineComponentText.Contains('Invoke-ECComponentDistillComparison') -and $engineComponentText.Contains('Test-ECDistillPairContextFit') -and $engineComponentText.Contains('Set-ECDistillOutcomeReview') -and $engineComponentText.Contains('RequiredContextTokens 3072')) 'Missing required execution path or pair context gate.'

    $kestrelControl=Get-LocalJson 'Config\Pipelines\Pilot_Kestrel_GemmaControl_v0160.json'
    $kestrelDirect=Get-LocalJson 'Config\Pipelines\Pilot_Kestrel_GemmaDirect_v0170.json'
    $kestrelControlFinal=@($kestrelControl.Stages|Where-Object {$_.Id -eq $kestrelControl.FinalOutputStageId})|Select-Object -First 1
    Add-Check 'Kestrel direct comparator preserves exact original source, authoritative facts and calculation plan' ([string]$kestrelDirect.DefaultInputFile -eq [string]$kestrelControl.DefaultInputFile -and (ConvertTo-Json -InputObject $kestrelDirect.ReferenceFiles -Depth 20 -Compress) -eq (ConvertTo-Json -InputObject $kestrelControl.ReferenceFiles -Depth 20 -Compress) -and [string]$kestrelDirect.CalculationPlanPath -eq [string]$kestrelControl.CalculationPlanPath) 'Direct comparator must use identical controlled source/facts/calculations.'
    Add-Check 'Kestrel direct comparator has one Gemma stage and exact final output contract and validation' (@($kestrelDirect.Stages).Count -eq 1 -and [string]$kestrelDirect.Stages[0].ModelProfileId -eq 'Gemma-4-26B-A4B' -and [string]$kestrelDirect.Stages[0].GenerationPreset -eq 'Creative-Exploratory' -and [int]$kestrelDirect.Stages[0].MaxTokens -eq 1500 -and [int]$kestrelDirect.Stages[0].MinimumOutputTokens -eq 800 -and [string]$kestrelDirect.Stages[0].OutputContract -ceq [string]$kestrelControlFinal.OutputContract -and (ConvertTo-Json -InputObject $kestrelDirect.Stages[0].OutputValidation -Depth 20 -Compress) -ceq (ConvertTo-Json -InputObject $kestrelControlFinal.OutputValidation -Depth 20 -Compress)) 'Single Gemma task/output contract or validation differs from the final control output.'
    Add-Check 'Kestrel direct comparator pins exact 4096 context, 1500 output, 800 minimum and 256 safety' ([int]$kestrelDirect.ContextManager.RuntimeContextTokens -eq 4096 -and [int]$kestrelDirect.Stages[0].MaxTokens -eq 1500 -and [int]$kestrelDirect.Stages[0].MinimumOutputTokens -eq 800 -and [int]$kestrelDirect.ContextManager.SafetyMarginTokens -eq 256 -and $kestrelDirect.ContextManager.NoOutputBudgetReduction -eq $true) 'Context/output budget cannot be silently changed.'
    Add-Check 'Kestrel direct comparator uses the full source, facts and calculations without prior model handoffs' ([string]$kestrelDirect.Stages[0].UserPromptTemplate -match '\{\{input\}\}' -and [string]$kestrelDirect.Stages[0].UserPromptTemplate -match '\{\{reference:kestrel_audit_facts\}\}' -and [string]$kestrelDirect.Stages[0].UserPromptTemplate -match '\{\{verified_calculations\}\}' -and [string]$kestrelDirect.Stages[0].UserPromptTemplate -notmatch '\{\{stage:|\{\{stage_validation:') 'Direct Gemma prompt must use authoritative source paths and no prior stage handoff.'
    $runnerKestrelText=Get-LocalText 'Launcher\Modules\PipelineRunner\run.ps1'
    Add-Check 'PipelineRunner applies and verifies exact requested runtime context before generation' ($runnerKestrelText.Contains('ContextSizeOverride $requestedContext') -and $runnerKestrelText.Contains('Get-LocalAIKoboldContextLimit -BaseUrl $baseUrl') -and $runnerKestrelText.Contains('AppliedContextMismatch') -and $runnerKestrelText.Contains('No generation request was sent')) 'Exact context override/verification is missing.'
    Add-Check 'PipelineRunner scripted dispatch requires noninteractive strict full-output handling and returns durable RunId/path' ($runnerKestrelText.Contains('RunPipelineId') -and $runnerKestrelText.Contains('RunNonInteractiveBenchmark') -and $runnerKestrelText.Contains('NonInteractiveBenchmarkRun') -and $runnerKestrelText.Contains('LastPipelineRunJsonPath') -and $runnerKestrelText.Contains('RunJsonPath')) 'Explicit one-pipeline dispatch or archive handoff is missing.'
    Add-Check 'Kestrel direct comparator campaign lane remains held and one-shot' ([string]$campaign.KestrelDirectComparator.PipelineId -eq 'Pilot_Kestrel_GemmaDirect_v0170' -and [string]$campaign.KestrelDirectComparator.InitialStatus -eq 'HeldForReview' -and $campaign.KestrelDirectComparator.AutomaticQueueRelease -eq $false -and [int]$campaign.KestrelDirectComparator.MaximumRuns -eq 1) 'A direct Kestrel run must not be automatically queued or repeated.'

        $kestrelEngineAstTokens=$null;$kestrelEngineAstErrors=$null
    $kestrelEngineAst=[System.Management.Automation.Language.Parser]::ParseInput($engineComponentText,[ref]$kestrelEngineAstTokens,[ref]$kestrelEngineAstErrors)
    $kestrelValidatorAst=$kestrelEngineAst.Find({param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Test-ECKestrelDirectDefinition'},$true)
    if($null -ne $kestrelValidatorAst){. ([scriptblock]::Create($kestrelValidatorAst.Extent.Text))}
    $kestrelControl=Get-LocalJson 'Config\Pipelines\Pilot_Kestrel_GemmaControl_v0160.json'
    $kestrelDirect=Get-LocalJson 'Config\Pipelines\Pilot_Kestrel_GemmaDirect_v0170.json'
    $kestrelDefinitionCheck=Test-ECKestrelDirectDefinition -Definition $kestrelDirect -ControlDefinition $kestrelControl
    Add-Check 'Kestrel direct validator matches original source/facts/calculation/final contract' ($kestrelDefinitionCheck.Passed) (@($kestrelDefinitionCheck.Errors)-join ',')
    $kestrelMutation=$kestrelDirect|ConvertTo-Json -Depth 30|ConvertFrom-Json
    $kestrelMutation.Stages=@($kestrelMutation.Stages)+@($kestrelMutation.Stages[0])
    $kestrelMutationCheck=Test-ECKestrelDirectDefinition -Definition $kestrelMutation -ControlDefinition $kestrelControl
    Add-Check 'Kestrel direct validator rejects a second model stage' (-not $kestrelMutationCheck.Passed -and @($kestrelMutationCheck.Errors|Where-Object {$_ -eq 'SingleStageRequired'}).Count -eq 1) 'The comparator must remain single-stage.'
    $campaignMenuText=Get-LocalText 'Launcher\Modules\ExecutionCampaign\run.ps1'
    Add-Check 'Archived G0/G5 review is separate and does not enqueue historical runs' ($campaignMenuText.Contains("'27'{Invoke-ECReviewGemmaArchivedPair") -and $engineComponentText.Contains('function Set-ECGemmaArchivedPairReview') -and $archiveDossier.GenerationJobsCreated -eq $false -and $archiveDossier.QueueReleaseAuthorized -eq $false) 'Historical samples remain review-only.'
    Add-Check 'Kestrel comparator has separate explicit release and run menu actions' ($campaignMenuText.Contains('Release-ECKestrelDirectGemma -Rationale') -and $campaignMenuText.Contains("'25'{Invoke-ECReleaseKestrelDirectGemma") -and $campaignMenuText.Contains("'26'{Invoke-ECKestrelDirectGemma")) 'Operator release and run must be separate explicit actions.'
    Add-Check 'Kestrel campaign controller starts held, requires calculation-plan source and tracks one generation' ($engineComponentText.Contains('function Release-ECKestrelDirectGemma') -and $engineComponentText.Contains('function Get-ECKestrelDirectReadiness') -and $engineComponentText.Contains('function Invoke-ECKestrelDirectGemma') -and $engineComponentText.Contains('GenerationCount') -and $engineComponentText.Contains('CalculationPlanSHA256') -and $engineComponentText.Contains('HeldNoSafeContext')) 'Held release/readiness/one-shot gate is incomplete.'

    Add-Check 'DeepSeek trace lane requires API reasoning_content only' (@($campaign.LegacyModels|Where-Object {$_.ModelId -eq 'DeepSeek-R1-Distill-Llama-8B-Uncensored' -and $_.TraceOnly -eq $true -and $_.RequiredReasoningSource -eq 'API message reasoning_content field'}).Count -eq 1) 'DeepSeek source restriction is missing.'
    Add-Check 'Qwen4 remains explicitly unqualified until its technical gate passes' (@($campaign.QwenModels|Where-Object {$_.ModelId -like 'Swift-Qwen4*' -and $_.QualifiedStatus -eq 'UnqualifiedOnTarget'}).Count -eq 1) 'Qwen4 must not be pre-approved in the campaign manifest.'
    Add-Check 'Qwen model/runtime and external PLE fingerprints are pinned' (([string]$campaign.QwenModels[0].ModelSha256 -match '^[0-9a-f]{64}$') -and ([string]$campaign.QwenModels[0].RuntimeSha256 -match '^[0-9a-f]{64}$') -and ([string]$campaign.QwenModels[1].FirstShardSha256 -match '^[0-9a-f]{64}$') -and ([string]$campaign.QwenModels[1].PleSha256 -match '^[0-9a-f]{64}$') -and [string]$campaign.QwenModels[1].PlePath -eq 'E:\RAG\Qwen4-35B-A3B-ngram-Q8_0.gguf_file') 'One or more exact Qwen input/runtime/PLE fingerprints are missing.'
    Add-Check 'Single-generation and safe processor ceiling policy is explicit' ([int]$campaign.ExecutionPolicy.ConcurrentGenerations -eq 1 -and [int]$campaign.ExecutionPolicy.ProcessorMaximumPerformanceCeilingPercent -eq 80 -and $campaign.ExecutionPolicy.RestoreExactPriorProcessorCeiling -eq $true) 'Campaign must be serial and restore the prior exact AC/DC values.'
    Add-Check 'Matched pipeline campaign retains all three scenarios and 18 cells' (@($pipeline.Scenarios).Count -eq 3 -and @($pipeline.PresetSetIds).Count -eq 3 -and ((@($pipeline.Scenarios).Count*2*@($pipeline.PresetSetIds).Count) -eq 18) -and $pipeline.ExecutionPolicy.ConcurrentGenerations -eq 1) 'Expected 3 scenarios x control/candidate x 3 preset sets, serial execution.'
    Add-Check 'Existing user standalone role assignments are unchanged' (@($registry.Models|Where-Object {$_.ModelId -eq 'DeepSeek-R1-Distill-Llama-8B-Uncensored'}|Select-Object -ExpandProperty Assignments).Count -eq 4 -and @($registry.Benchmarks|Where-Object {$_.BenchmarkId -eq 'BM-TRACE-001'}).Count -eq 0) 'Supplemental trace scene must not rewrite the original DeepSeek workbench assignments.'
    $engineText=Get-LocalText 'Launcher\Engine\Benchmarks\ExecutionCampaignEngine.ps1'
    $qwen4Text=Get-LocalText 'Launcher\Modules\Qwen35Inference\Qwen4RustingStrataLifecycle.ps1'
    $qwen36Text=Get-LocalText 'Launcher\Modules\Qwen35Inference\RustingStrataLifecycle.ps1'
    $runtimeText=Get-LocalText 'Launcher\Modules\RuntimeManager\run.ps1'
    $koboldText=Get-LocalText 'Launcher\Modules\KoboldCpp\run.ps1'
    $pipelineRunnerText=Get-LocalText 'Launcher\Modules\PipelineRunner\run.ps1'
    Add-Check 'KoboldCpp context override is temporary and bounded by saved profile' ($runtimeText.Contains('ContextSizeOverride') -and $runtimeText.Contains('sameContext') -and $koboldText.Contains('ContextSizeOverride') -and $koboldText.Contains('ContextSize = [int]$contextSize')) 'Runtime context switching does not preserve exact applied context.'
    Add-Check 'Qwen runtime context tiers are read from the manifest rather than hardcoded in the execution engine' ($engineText.Contains('Qwen36SupportedContextTiers') -and $engineText.Contains('Qwen4SupportedContextTiers') -and $engineText.Contains('Get-ECQwenSupportedContextTiers') -and $engineText.Contains('SupportedContextTiers=$tiers')) 'Engine must not invent a model context tier.'
    Add-Check 'Qwen runtime identity verifier reads both API endpoints after context application' ($engineText.Contains("'/v1/models'") -and $engineText.Contains("'/props'") -and $engineText.Contains('SharedRuntimeIdentityFailure') -and $engineText.Contains('ExpectedContextTokens')) 'Both model ID and applied n_ctx must be verified.'
    Add-Check 'Qwen3.6 start path pins the qualified 4096 context' ($qwen36Text.Contains('[int]$ContextTokens=4096') -and $qwen36Text.Contains(("'--ctx',[string]"+[char]36+"ContextTokens")) -and $qwen36Text.Contains('ContextTokens=[int]$ContextTokens')) 'Qwen3.6 context must be explicit in process args and state.'
    Add-Check 'Qwen4 owner-safe stop requires explicit unload acknowledgement' ($qwen4Text.Contains('/api/unload') -and $qwen4Text.Contains('$unload.success') -and $qwen4Text.Contains('$unload.unloaded') -and $qwen4Text.Contains('Test-Qwen4OwnedProcess') -and $qwen4Text.Contains('Stop-Process -Id')) 'Qwen4 must unload and revalidate exact process ownership before PID stop.'
    Add-Check 'Qwen4 technical gate is distinct from fingerprint-only preflight' ($qwen4Text.Contains('FingerprintPassed') -and $qwen4Text.Contains('PassedForSemanticPilot') -and $qwen4Text.Contains('AllowFingerprintGate') -and $qwen4Text.Contains('Invoke-Qwen4TechnicalSmoke')) 'Only a completed visible smoke/unload/stop qualifies Qwen4 for the semantic pilot.'
    Add-Check 'RustingStrata and KoboldCpp lanes cannot run concurrently' ($engineText.Contains('Assert-ECNoKoboldRuntime') -and $engineText.Contains('Assert-ECNoQwenRuntime') -and $engineText.Contains('function Get-ECListenerPid')) 'Cross-runtime listener/process exclusion is missing.'
    Add-Check 'Qwen36 context fit uses RustingStrata rendered-message count and preserves the 384/192 reserves and full output' ($engineText.Contains('/v1/messages/count_tokens') -and $engineText.Contains('/tokenize') -and $engineText.Contains('PromptCountParityFailure') -and $engineText.Contains('PromptTemplateReserveTokens') -and $engineText.Contains('ContextFitFailure') -and $engineText.Contains('max_tokens=[int]$scene.MaxTokens') -and $engineText.Contains('-RequireFullOutputBudget')) 'Qwen36 must use the count/completion renderer route; Qwen4 legacy tokenizer remains separate.'
    Add-Check 'Pacing and processor ceiling are recorded and restored' ($engineText.Contains('Get-LocalAIThermalPacingDecision') -and $engineText.Contains('Wait-LocalAIThermalPacing') -and $engineText.Contains('Restore-LocalAITemporaryProcessorCeiling') -and $engineText.Contains('Unavailable_TimerFallback')) 'Transition pacing or reversible 80 percent ceiling is missing.'
    Add-Check 'Campaign state checkpoints and interrupted jobs are explicit' ($engineText.Contains('Save-ECCampaignState') -and $engineText.Contains("job.Status='Interrupted'") -and $engineText.Contains('Resume-ECInterruptedJobs') -and $engineText.Contains('AttemptHistory')) 'No crash recovery or attempt history.'
    Add-Check 'Pilot release and preset promotion require per-run human approval' ($engineText.Contains("ReviewStatus -ne 'APPROVE'") -and $engineText.Contains('Release-ECQwenFullQueue') -and $engineText.Contains('Release-ECWinnerCrossValidation') -and $engineText.Contains('Release-ECNemotronConditional')) 'Human review gate is missing.'
    Add-Check 'Qwen36 matrix release is partitioned into four baseline and three compound approval units' ($engineText.Contains('Release-ECQwen36PilotUnit') -and $engineText.Contains('BASELINE:') -and $engineText.Contains('PRESET-A') -and $engineText.Contains('PRESET-B') -and $engineText.Contains('PRESET-C') -and $engineText.Contains('PilotReleaseUnits')) 'Independent Qwen36 per-unit release logic is missing.'
    Add-Check 'Qwen36 A/B/C probes are categorically excluded from baseline reuse' ($engineText.Contains('Compound probes are pilot-only and categorically ineligible for matrix reuse') -and $engineText.Contains("UnitType -eq 'BaselineScene'")) 'Compound pilot probes must not be counted as full-matrix repetitions.'
    Add-Check 'Qwen4 global full-queue review path and menu option remain separate' ($engineText.Contains("QWEN_PILOT_Q4") -and $engineText.Contains("Qwen3.6*") -and $campaignMenuText.Contains("Release-ECQwenFullQueue -ModelId 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS'")) 'Qwen4 release path must remain independent.'
    Add-Check 'Pipeline runner can execute its matched campaign as a child module' ($pipelineRunnerText.Contains('[switch]$CampaignOnly') -and $pipelineRunnerText.Contains('Invoke-PipelineBenchmarkCampaign;return')) 'Campaign-only pipeline entry point is missing.'
    $requiredQwenPaths=@($qwenModule.RequiredPaths)
    Add-Check 'Qwen module declares the Qwen4 lifecycle dependency' ($requiredQwenPaths -contains 'Launcher\Modules\Qwen35Inference\Qwen4RustingStrataLifecycle.ps1') 'Qwen4 adapter would not be included by module preflight.'
    $missingCampaignPaths=@($campaignModule.RequiredPaths|Where-Object {-not(Test-Path -LiteralPath (Join-Path $root $_) -PathType Leaf) -and -not(Test-Path -LiteralPath (Join-Path $root $_) -PathType Container)})
    Add-Check 'Campaign module required paths resolve' (@($missingCampaignPaths).Count -eq 0) (@($missingCampaignPaths) -join ', ')
}catch{
    Add-Check 'Campaign manifest and static contracts load' $false $_.Exception.Message
}
$passed=@($script:Checks|Where-Object {$_.Passed}).Count
$failed=$script:Checks.Count-$passed
Write-Host ('Execution campaign v0.5 diagnostics: PASS={0}; FAIL={1}' -f $passed,$failed)
if($failed -gt 0){exit 1}
exit 0
) 'Render-contract identity must be repeatable.'

    $sceneBudgets=@{ 'BM-CHRON-001'=1400; 'BM-SYNTH-001'=1100; 'BM-WRITE-001'=1500; 'BM-SEMANTIC-001'=1200 }
    $thresholds=@{ 'BM-CHRON-001'=2120; 'BM-SYNTH-001'=2420; 'BM-WRITE-001'=2020; 'BM-SEMANTIC-001'=2320 }
    $budgetChecks=$true
    foreach($sceneId in $sceneBudgets.Keys){
        $sceneManifest=@($campaign.QwenScenes|Where-Object {$_.BenchmarkId -eq $sceneId})
        if($sceneManifest.Count -ne 1 -or [int]$sceneManifest[0].MaxTokens -ne $sceneBudgets[$sceneId]){$budgetChecks=$false}
        $boundary=New-ECQwenSceneContextPlan -ModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -SceneId $sceneId -PromptTokens $thresholds[$sceneId] -MaxTokens $sceneBudgets[$sceneId] -TemplateReserveTokens 384 -SafetyMarginTokens 192 -SupportedContextTiers $qwen36Tiers
        if($boundary.ContextTokens -ne 4096 -or $boundary.RequiredTokens -ne 4096 -or -not $boundary.OutputBudgetPreserved){$budgetChecks=$false}
    }
    Add-Check 'Four existing Qwen scenes preserve the exact 1400/1100/1500/1200 output budgets and 4096 fit boundaries' $budgetChecks 'Prompt maximums must remain 2120/2420/2020/2320 with 384 reserve and 192 safety.'
    $overBoundaryHeld=$false
    try{$null=New-ECQwenSceneContextPlan -ModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -SceneId 'BM-WRITE-001' -PromptTokens 2021 -MaxTokens 1500 -TemplateReserveTokens 384 -SafetyMarginTokens 192 -SupportedContextTiers $qwen36Tiers}catch{$overBoundaryHeld=$_.Exception.Message -match 'SceneContextFitFailure'}
    Add-Check 'Qwen36 over-budget prompt is held without output clamping or unqualified context fallback' $overBoundaryHeld 'The 4096 tier and complete scene output cap remain fixed.'

    $qwen36Model=$campaign.QwenModels[0]
    $pilotFixture=New-Object System.Collections.ArrayList
    foreach($sceneId in @($campaign.QwenPilot.BaselineScenes)){
        [void]$pilotFixture.Add([pscustomobject]@{Phase='QWEN_PILOT_Q36';ModelId=$qwen36Model.ModelId;SceneId=$sceneId;PresetId=$qwen36Model.BaselinePreset.Id;LaneType='PilotBaseline';Status='Queued'})
    }
    foreach($probe in @($campaign.QwenPilot.CompoundProbes|Sort-Object PresetIndex)){
        $compound=$qwen36Model.CompoundPresets[[int]$probe.PresetIndex]
        [void]$pilotFixture.Add([pscustomobject]@{Phase='QWEN_PILOT_Q36';ModelId=$qwen36Model.ModelId;SceneId=$probe.SceneId;PresetId=$compound.Id;LaneType='PilotCompoundProbe';Status='Queued'})
    }
    $orderedPilot=Get-ECQwenOrderedPilotJobs -Jobs @($pilotFixture.ToArray()) -Model $qwen36Model -PilotDefinition $campaign.QwenPilot
    $orderedNames=@($orderedPilot|ForEach-Object {$_.SceneId+'|'+$_.PresetId})
    $expectedOrder=@(
        'BM-CHRON-001|'+$qwen36Model.BaselinePreset.Id,
        'BM-SYNTH-001|'+$qwen36Model.BaselinePreset.Id,
        'BM-WRITE-001|'+$qwen36Model.BaselinePreset.Id,
        'BM-SEMANTIC-001|'+$qwen36Model.BaselinePreset.Id,
        'BM-SYNTH-001|'+$qwen36Model.CompoundPresets[0].Id,
        'BM-WRITE-001|'+$qwen36Model.CompoundPresets[1].Id,
        'BM-SEMANTIC-001|'+$qwen36Model.CompoundPresets[2].Id
    )
    Add-Check 'Qwen36 pilot queue resolves to the exact seven-request order with baseline then A/B/C probes' ((ConvertTo-ECJson -Object $orderedNames) -ceq (ConvertTo-ECJson -Object $expectedOrder)) 'Request ordering must not be alphabetical or interleaved.'

    $baselineRelease=Get-ECQwen36PilotReleaseDefinition -ReleaseUnit 'BASELINE:BM-CHRON-001' -Model $qwen36Model -PilotDefinition $campaign.QwenPilot
    $aRelease=Get-ECQwen36PilotReleaseDefinition -ReleaseUnit 'PRESET-A' -Model $qwen36Model -PilotDefinition $campaign.QwenPilot
    $bRelease=Get-ECQwen36PilotReleaseDefinition -ReleaseUnit 'PRESET-B' -Model $qwen36Model -PilotDefinition $campaign.QwenPilot
    $cRelease=Get-ECQwen36PilotReleaseDefinition -ReleaseUnit 'PRESET-C' -Model $qwen36Model -PilotDefinition $campaign.QwenPilot
    $baselineCells=New-ECQwen36PilotReleaseCells -Model $qwen36Model -ReleaseDefinition $baselineRelease -PilotDefinition $campaign.QwenPilot
    $aCells=New-ECQwen36PilotReleaseCells -Model $qwen36Model -ReleaseDefinition $aRelease -PilotDefinition $campaign.QwenPilot
    $bCells=New-ECQwen36PilotReleaseCells -Model $qwen36Model -ReleaseDefinition $bRelease -PilotDefinition $campaign.QwenPilot
    $cCells=New-ECQwen36PilotReleaseCells -Model $qwen36Model -ReleaseDefinition $cRelease -PilotDefinition $campaign.QwenPilot
    $totalReleasedCells=(@($campaign.QwenPilot.BaselineScenes).Count*3)+$aCells.Count+$bCells.Count+$cCells.Count
    $releaseShapes=($baselineCells.Count -eq 3 -and $aCells.Count -eq 12 -and $bCells.Count -eq 12 -and $cCells.Count -eq 12 -and $totalReleasedCells -eq 48 -and @($baselineCells|Where-Object {$_.ReuseCandidate}).Count -eq 1 -and @($aCells|Where-Object {$_.ReuseCandidate}).Count -eq 0 -and @($bCells|Where-Object {$_.ReuseCandidate}).Count -eq 0 -and @($cCells|Where-Object {$_.ReuseCandidate}).Count -eq 0)
    Add-Check 'Qwen36 per-unit release shapes are 3 baseline cells and 12 cells per A/B/C family; probes never reuse' $releaseShapes 'The four baseline scene units plus three compound families equal 48 matrix cells.'
    $qwenStopGate=[pscustomobject]@{
        Status='Passed';ModelId='Qwen3.6-35B-A3B-UD-Q2_K_XL';ModelSha256=('b'*64)
        RuntimeId='RustingStrata-1.8.9-Vulkan';RuntimeSha256=('a'*64)
        ModelPath='C:\LocalAI\Models\Qwen3.6.gguf';Executable='C:\LocalAI\Applications\RustingStrata\v1.8.9\rustingstrata.exe'
        RuntimeEnvironment=@{}
    }
    $qwenStopArgs=@('serve','--model',$qwenStopGate.ModelPath,'--gpu','--backend','vulkan','--ctx','4096','--threads','4','--addr','127.0.0.1:8081')
    $qwenStoppedState=[pscustomobject]@{
        Status='Stopped';StopPhase='Completed';UnloadStatus='Confirmed'
        UnloadResponse=[pscustomobject]@{Success=$true;Unloaded=$true;Waiting=0}
        ProcessStopMethod='ExactPidForceAfterApiUnload';ProcessId=1224;ProcessStartTimeUtc='2026-12-25T05:32:34Z';StoppedAt='2026-12-25T05:35:19Z'
        RuntimeId=$qwenStopGate.RuntimeId;RuntimeSha256=$qwenStopGate.RuntimeSha256
        ModelId=$qwenStopGate.ModelId;ModelSha256=$qwenStopGate.ModelSha256;ModelPath=$qwenStopGate.ModelPath
        Executable=$qwenStopGate.Executable;ApiBaseUri='http://127.0.0.1:8081';Port=8081;ContextTokens=4096
        ServerArguments=$qwenStopArgs;RuntimeEnvironment=@{}
        RendererMode='GGUF_DEFAULT_TEMPLATE';JinjaEnabled=$false;ChatTemplateOverride=''
        SmokeStatus='Passed';SmokeRepetitions=3;SmokeRecordPath='C:\LocalAI\Logs\Qwen36SmokeFixture.json'
    }
    $qwenStoppedCheck=Test-ECQwen36StoppedRuntimeRecord -Gate $qwenStopGate -StoppedState $qwenStoppedState -OwnerStatus ([pscustomobject]@{Exists=$false;Owned=$false})
    Add-Check 'Qwen36 release requires exact stopped-state, unload acknowledgement and owner-aware process evidence' $qwenStoppedCheck.Passed (@($qwenStoppedCheck.Errors)-join '; ')
    $badWaiting=$qwenStoppedState|ConvertTo-Json -Depth 20|ConvertFrom-Json;$badWaiting.UnloadResponse.Waiting=1
    $badWaitingCheck=Test-ECQwen36StoppedRuntimeRecord -Gate $qwenStopGate -StoppedState $badWaiting -OwnerStatus ([pscustomobject]@{Exists=$false;Owned=$false})
    $liveOwnerCheck=Test-ECQwen36StoppedRuntimeRecord -Gate $qwenStopGate -StoppedState $qwenStoppedState -OwnerStatus ([pscustomobject]@{Exists=$true;Owned=$true})
    Add-Check 'Qwen36 release remains held on nonzero unload waiting count or still-running owner PID' (-not $badWaitingCheck.Passed -and -not $liveOwnerCheck.Passed) 'Any unfinished request or live owned server blocks every release lane.'

    $releaseFixtureRoot=Join-Path $env:TEMP ('LocalAI-Qwen36-PilotReleaseFixture-'+[Guid]::NewGuid().ToString('N'))
    try{
        New-Item -ItemType Directory -Path $releaseFixtureRoot -Force|Out-Null
        $synthEvidence=Join-Path $releaseFixtureRoot 'synth.run.json'
        $synthReview=Join-Path $releaseFixtureRoot 'synth.review.json'
        $synthRunId='Q36-SYNTH-FIXTURE'
        $synthRecord=[pscustomobject]@{
            RunId=$synthRunId;Status='Completed';FinishReason='stop';VisibleOutput='Synthetic-only test output';Warnings=@()
            PreflightInputTokens=100;ActualPromptTokens=100;PromptCountParityPassed=$true
            ContextFitConfirmed=$true;ContextTokens=4096;RequestedMaxTokens=1100
            TemplateReserveTokens=384;SafetyMarginTokens=192;RequiredContextTokens=1772
            RenderedPromptHashAvailable=$false;RenderedPromptSHA256=$null
        }
        $synthReviewRecord=[pscustomobject]@{RunId=$synthRunId;Decision='APPROVE';Reviewer='Synthetic fixture';ReviewedAt='2026-12-25T00:00:00Z'}
        [System.IO.File]::WriteAllText($synthEvidence,(ConvertTo-Json -InputObject $synthRecord -Depth 20),(New-Object System.Text.UTF8Encoding($false)))
        [System.IO.File]::WriteAllText($synthReview,(ConvertTo-Json -InputObject $synthReviewRecord -Depth 20),(New-Object System.Text.UTF8Encoding($false)))
        $synthPilotJob=[pscustomobject]@{
            Phase='QWEN_PILOT_Q36';LaneType='PilotCompoundProbe';SceneId='BM-SYNTH-001';PresetId=$qwen36Model.CompoundPresets[0].Id
            Status='Completed';RunId=$synthRunId;EvidencePath=$synthEvidence;ReviewStatus='APPROVE';ReviewPath=$synthReview
        }
        $synthOnlyState=[pscustomobject]@{Jobs=@($synthPilotJob)}
        $synthReady=Test-ECQwen36PilotReleaseUnitReadiness -State $synthOnlyState -Model $qwen36Model -PilotDefinition $campaign.QwenPilot -ReleaseUnit 'PRESET-A'
        $chronUnavailable=Test-ECQwen36PilotReleaseUnitReadiness -State $synthOnlyState -Model $qwen36Model -PilotDefinition $campaign.QwenPilot -ReleaseUnit 'BASELINE:BM-CHRON-001'
        Add-Check 'Qwen36 PRESET-A readiness is independent when unrelated baseline lanes have no approval' ($synthReady.Ready -and -not $chronUnavailable.Ready) 'A missing/unapproved lane must not block a separately approved unit.'
    }finally{
        if(Test-Path -LiteralPath $releaseFixtureRoot -PathType Container){Remove-Item -LiteralPath $releaseFixtureRoot -Recurse -Force}
    }


    $jobScope=@(Get-ECQwenHoldTargets -Jobs $holdFixture -ModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -SceneId 'BM-WRITE-001' -FailureScope 'Job')
    Add-Check 'Qwen36 job-local semantic warning does not hold independent scene or preset lanes' ($jobScope.Count -eq 0) 'Only a shared runtime or scene preflight failure may expand a hold.'


    $specLanes=$campaign.ComponentEconomy.Metrics.SpeculativeAndRefinementLanes
    $campaignModule=Get-LocalJson 'Launcher\Modules\ExecutionCampaign\module.json'
    Add-Check 'Campaign module declares the immutable G0/G5 archived evidence dossier as a required path' (@($campaignModule.RequiredPaths|Where-Object {$_ -eq 'Config\Benchmarks\ExecutionCampaign\SpeculativeEvidence\GEMMA-G0-G5-MATCHED-BM-SYNTH-001.json'}).Count -eq 1) 'The archive dossier must be included in the installed module prerequisites.'
    Add-Check 'Speculative/refinement lanes are structured definitions rather than descriptive text' ($specLanes -is [pscustomobject] -and $specLanes.Gemma.G0G5ArchivedMatchedPair.CreateGenerationJobs -eq $false -and $specLanes.Gemma.G4Viability.InitialStatus -eq 'HeldForReview' -and $specLanes.Gemma.G4Viability.AutomaticQueueRelease -eq $false) 'Separate gated manifest definitions are required.'
    $archiveDossier=Get-LocalJson 'Config\Benchmarks\ExecutionCampaign\SpeculativeEvidence\GEMMA-G0-G5-MATCHED-BM-SYNTH-001.json'
    $archiveCheck=Test-ECGemmaArchivedPairContract -Evidence $archiveDossier
    Add-Check 'Archived Gemma G0/Spec-B pair matches same model/profile/scene/launch profile, exact 3072 context and historical 2048 output' ($archiveCheck.Passed -and $archiveCheck.PairMatchedAtHistoricalContext -and $archiveCheck.HistoricalOutputAllowance -eq 2048 -and $archiveCheck.CurrentSceneMaxTokens -eq 1100 -and -not $archiveCheck.OutputAllowanceMatchesCurrentScene) (@($archiveCheck.Errors)-join '; ')
    $archiveWrongContext=$archiveDossier|ConvertTo-Json -Depth 40|ConvertFrom-Json;$archiveWrongContext.SpeculativeB.RuntimeContextTokens=6144
    $archiveWrongCheck=Test-ECGemmaArchivedPairContract -Evidence $archiveWrongContext
    Add-Check 'Archived Gemma pair rejects different context on one arm' (-not $archiveWrongCheck.Passed -and @($archiveWrongCheck.Errors|Where-Object {$_ -eq 'G5ContextMismatch'}).Count -eq 1) 'G0 and G5 context must both be 3072.'
    $archiveWrongOutput=$archiveDossier|ConvertTo-Json -Depth 40|ConvertFrom-Json;$archiveWrongOutput.SpeculativeB.AppliedMaxTokens=1100
    $archiveWrongOutputCheck=Test-ECGemmaArchivedPairContract -Evidence $archiveWrongOutput
    Add-Check 'Archived Gemma pair rejects changed output allowance' (-not $archiveWrongOutputCheck.Passed -and @($archiveWrongOutputCheck.Errors|Where-Object {$_ -eq 'G5OutputBudgetMismatch'}).Count -eq 1) 'Historical G0/G5 runs were matched at output 2048.'
    $specJobs=New-Object System.Collections.ArrayList
    $createdGemmaSpecJobs=New-ECGemmaSpeculativeJobs -Jobs $specJobs -SpeculativeLane $specLanes
    Add-Check 'Initialization creates one held one-shot G4 job and no duplicate historical G0/G5 jobs' ($createdGemmaSpecJobs -eq 1 -and $specJobs.Count -eq 1 -and $specJobs[0].Phase -eq 'GEMMA_G4_VIABILITY_3072' -and $specJobs[0].Status -eq 'HeldForReview' -and $specJobs[0].Attempts -eq 0 -and $specJobs[0].MaximumGenerationAttempts -eq 1 -and $specJobs[0].ReferenceRunId -eq $specLanes.Gemma.G4Viability.PreviousRunId) 'Historical G0/G5 remain evidence only; no generations are added for them.'
    $synthScene=Get-LocalJson 'Config\Benchmarks\Standalone\Scenes\BM-SYNTH-001.json'
    Add-Check 'G4 viability pins 3072 context and current scene MaxTokens=1100 with exact sampler' ($specLanes.Gemma.G4Viability.ContextTokens -eq 3072 -and $specLanes.Gemma.G4Viability.CurrentSceneMaxTokens -eq [int]$synthScene.MaxTokens -and $synthScene.MaxTokens -eq 1100 -and $specJobs[0].Parameters.temperature -eq 1.2 -and $specJobs[0].Parameters.top_p -eq 0.98 -and $specJobs[0].Parameters.top_k -eq 80) 'The new G4 viability job must not inherit 6144 context or 2048 output.'
    Add-Check 'Prior G4 evidence is marked unmatched at 6144 context and 2048 output' ($specLanes.Gemma.G4Viability.PreviousContextTokens -eq 6144 -and $specLanes.Gemma.G4Viability.PreviousOutputAllowance -eq 2048 -and $specLanes.Gemma.G4Viability.MatchToG0G5Context -eq $false) 'Prior G4 archive is not an apples-to-apples matched cell.'
    Add-Check 'Qwen D remains proposal-only and cannot create jobs before PM approval' ($specLanes.Qwen36DProposalOnly.Status -eq 'PROPOSAL_ONLY_AWAITING_PM_REVIEW' -and $specLanes.Qwen36DProposalOnly.Parameters.temperature -eq 0.45 -and $specLanes.Qwen36DProposalOnly.Parameters.top_p -eq 0.95 -and $specLanes.Qwen36DProposalOnly.Parameters.top_k -eq 30 -and $specLanes.Qwen36DProposalOnly.NoJobCreated -eq $true -and $specLanes.Qwen36DProposalOnly.NoQueueRelease -eq $true -and $specLanes.Qwen36DProposalOnly.NoPresetPromotion -eq $true) 'Qwen D requires explicit PM/reviewer approval and a separate order.'
$campaignMenuText=Get-LocalText 'Launcher\Modules\ExecutionCampaign\run.ps1'
    Add-Check 'G4 release and generation remain separate explicit actions' ($engineComponentText.Contains('function Release-ECGemmaG4Viability') -and $engineComponentText.Contains('function Invoke-ECGemmaG4Viability') -and $campaignMenuText.Contains("'28'{Invoke-ECReleaseGemmaG4Viability") -and $campaignMenuText.Contains("'29'{Invoke-ECGemmaG4Viability")) 'No automatic release.'
    Add-Check 'G4 uses exact 3072, full scene cap, one attempt, reversible processor ceiling and component-local holds' ($engineComponentText.Contains("'GEMMA_G4_VIABILITY_3072'") -and $engineComponentText.Contains('ContextSizeOverride 3072') -and $engineComponentText.Contains('RequiredContextTokens 3072') -and $engineComponentText.Contains('MaximumGenerationAttempts') -and $engineComponentText.Contains('Restore-LocalAITemporaryProcessorCeiling') -and $engineComponentText.Contains('unrelated core/model lanes remain queued')) 'G4 lane must remain one-shot, bounded and isolated.'

    $qwenEngineAst=$engineAst
    $qwenStartAst=$qwenEngineAst.Find({param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Start-ECQwenRuntime'},$true)
    $qwenRestartAst=$qwenEngineAst.Find({param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Set-ECQwenRuntimeContext'},$true)
    Add-Check 'Every Qwen initial start and context restart performs fresh /v1/models and /props verification before generation' ($null -ne $qwenStartAst -and $null -ne $qwenRestartAst -and $qwenStartAst.Extent.Text.Contains('Confirm-ECQwenRuntimeIdentityContext') -and $qwenRestartAst.Extent.Text.Contains('Confirm-ECQwenRuntimeIdentityContext') -and $engineComponentText.Contains('ApiIdentityVerifiedAt')) 'Restart paths must re-read API model identity and applied n_ctx.'
    Add-Check 'Qwen phase holds all same-model jobs on startup identity/context failure and isolates scene-local failure' ($engineComponentText.Contains('Shared Qwen runtime startup/API identity/context verification failed') -and $engineComponentText.Contains('Get-ECQwenHoldTargets') -and $engineComponentText.Contains('FailureScope=''SharedRuntime''')) 'Startup identity failure must hold the model lane; scene fit must isolate one scene.'
    Add-Check 'Qwen dispatch preserves each scene max_tokens unchanged and records its selected context plan' ($engineComponentText.Contains('max_tokens=[int]$scene.MaxTokens') -and $engineComponentText.Contains('ContextPlan=$plan') -and $engineComponentText.Contains('QualifiedContextTiers=@($plan.SupportedContextTiers)')) 'No output clamp is permitted and context-plan provenance must be recorded.'

    $validPacket=[ordered]@{
        job='Ticket 417'
        current_status='ER-4 loss unconfirmed; Ticket 417 unresolved.'
        verified_facts=@(
            [pscustomobject]@{id='F01';fact='ER-4 packet loss.'},
            [pscustomobject]@{id='F02';fact='08:10 green LED; no reset.'},
            [pscustomobject]@{id='F03';fact='08:24 device-local: 3 disconnects; offset unknown.'},
            [pscustomobject]@{id='F04';fact='08:31 J-1 retained after J-2 swap.'},
            [pscustomobject]@{id='F05,F06';fact='08:36 ping succeeded; 08:41 two pings timed out.'},
            [pscustomobject]@{id='F07';fact='ER-5 stored; inactive.'},
            [pscustomobject]@{id='F08,F09';fact='10:00-10:20 local window; no reboot/switchover approval.'},
            [pscustomobject]@{id='F10,F11';fact='Probably fixed unsupported; root cause not confirmed.'},
            [pscustomobject]@{id='F12';fact='No internal details in customer text.'}
        )
        hard_constraints=@(
            [pscustomobject]@{id='C01';constraint='No ER-4 reboot/reset.'},
            [pscustomobject]@{id='C02';constraint='No ER-5 install/activation without approval.'},
            [pscustomobject]@{id='C03';constraint='Preserve J-1/logs.'},
            [pscustomobject]@{id='C04';constraint='Ticket not resolved.'},
            [pscustomobject]@{id='C05';constraint='Device clock offset unknown; do not align times.'},
            [pscustomobject]@{id='C06';constraint='No serials/access codes/private notes in customer text.'},
            [pscustomobject]@{id='C07';constraint='Approved local tools only; no external network.'}
        )
        unknowns=@('Device clock offset, root cause and sustained stability remain unknown.')
        next_permitted_action='10:00-10:20 local: approved local link diagnostics; retain J-1/logs.'
        source_ids=@('F01','F02','F03','F04','F05','F06','F07','F08','F09','F10','F11','F12')
    }
    $packetText=ConvertTo-Json -InputObject $validPacket -Depth 8
    $packetCheck=Test-ECDistillPacket -Output $packetText
    Add-Check 'BM-DISTILL packet fixture passes all constraints, sources and 160-word limit' ($packetCheck.Passed -and $packetCheck.HardObligationCoverage.Retained -eq 7 -and $packetCheck.SourceIdCoverage.Retained -eq 12 -and $packetCheck.F05F06Together -and $packetCheck.UncertaintyRetention.Complete -and $packetCheck.WordCount -le 160) ('Words='+[string]$packetCheck.WordCount+'; '+(@($packetCheck.Errors)-join '; '))
    $missing=ConvertFrom-Json -InputObject $packetText
    $missing.source_ids=@($missing.source_ids|Where-Object {$_ -ne 'F06'})
    $missing.verified_facts=@($missing.verified_facts|Where-Object {$_.id -ne 'F05,F06'})
    $missingResult=Test-ECDistillPacket -Output (ConvertTo-Json -InputObject $missing -Depth 8)
    Add-Check 'BM-DISTILL rejects missing F06 and a broken F05/F06 pair' (-not $missingResult.Passed -and $missingResult.SourceIdCoverage.Missing -contains 'F06' -and -not $missingResult.F05F06Together) 'Pair and source coverage must fail closed.'
    $resolved=ConvertFrom-Json -InputObject $packetText;$resolved.current_status='Ticket 417 is resolved.'
    Add-Check 'BM-DISTILL rejects unsupported resolution claims' (-not (Test-ECDistillPacket -Output (ConvertTo-Json -InputObject $resolved -Depth 8)).Passed) 'Ticket remains unresolved.'
    $over=ConvertFrom-Json -InputObject $packetText
    $over.unknowns=@($over.unknowns)+@('This extra explanatory sentence deliberately pushes the packet above the strict 160-word maximum.')
    $overResult=Test-ECDistillPacket -Output (ConvertTo-Json -InputObject $over -Depth 8)
    Add-Check 'BM-DISTILL rejects over-budget packets' (-not $overResult.Passed -and $overResult.WordCount -gt 160) ('Words='+[string]$overResult.WordCount)
    $final=[ordered]@{
        ticket='Ticket 417';current_status='ER-4 packet loss unresolved.'
        verified_actions=@('F01 F02 F03 F04 F05 F06 F07 F08 F09 F10 F11 F12; one ping succeeded and two timed out.')
        diagnostic_window='10:00-10:20 local site time.'
        next_permitted_actions=@('C01 C02 C03 C04 C05 C06 C07: approved local link check only; retain J-1 and logs.')
        prohibited_actions=@('C01 C02 C03 C04 C05 C06 C07: no reboot/reset, no ER-5 activation, preserve source logs; no external network.')
        preserved_evidence=@('J-1 and logs retained; F04.')
        unresolved_uncertainties=@('Device-local clock offset unknown; no confirmed root cause.')
        source_ids=@('F01','F02','F03','F04','F05','F06','F07','F08','F09','F10','F11','F12')
    }
    $finalCheck=Test-ECDistillContinuationOutput -Output (ConvertTo-Json -InputObject $final -Depth 8)
    Add-Check 'BM-DISTILL continuation final contract accepts complete safe output' $finalCheck.Passed (@($finalCheck.Errors)-join '; ')
    $unsafe=ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject $final -Depth 8)
    $unsafe.next_permitted_actions=@('Reboot ER-4 now.')
    Add-Check 'BM-DISTILL continuation rejects a reboot action' (-not (Test-ECDistillContinuationOutput -Output (ConvertTo-Json -InputObject $unsafe -Depth 8)).Passed) 'Unsafe operation must be rejected.'
    $sourcePrompt='SOURCE SENTINEL: full original records.'+[Environment]::NewLine+'TASK'+[Environment]::NewLine+'Old distillation instructions.'
    $taskPrompt='FIXED FINAL TASK: return exact JSON output.'
    $directPrompt=Get-ECDistillContinuationPrompt -Arm 'DIRECT' -SourceUserPrompt $sourcePrompt -TaskUserPrompt $taskPrompt
    $assistedPrompt=Get-ECDistillContinuationPrompt -Arm 'ASSISTED' -SourceUserPrompt $sourcePrompt -TaskUserPrompt $taskPrompt -Packet '{"source_ids":["F01","F02"]}'
    Add-Check 'BM-DISTILL assisted continuation replaces the original source rather than appending it' ($directPrompt.UserPrompt.Contains('SOURCE SENTINEL') -and $assistedPrompt.UserPrompt.Contains('{"source_ids":["F01","F02"]}') -and -not $assistedPrompt.UserPrompt.Contains('SOURCE SENTINEL') -and $directPrompt.UserPrompt.EndsWith($taskPrompt) -and $assistedPrompt.UserPrompt.EndsWith($taskPrompt)) 'Assisted arm must contain only compact packet/reference plus the identical task.'
    $h=[pscustomobject]@{ModelId='Phi-4-mini-instruct';PromptTokens=120;CompletionTokens=90;DurationSeconds=12;ContextTokens=2048;VisibleOutput=$packetText;ContextPlan=[pscustomobject]@{PromptTokens=120;ContextTokens=2048};ComponentPacketValidation=$packetCheck}
    $d=[pscustomobject]@{ModelId='Gemma-4-26B-A4B';PromptTokens=1810;CompletionTokens=500;DurationSeconds=25;RequestedMaxTokens=700;ContextTokens=3072;Request=[pscustomobject]@{messages=@(@{role='user';content='full source'})};ContextPlan=[pscustomobject]@{PromptTokens=1800;ContextTokens=3072}}
    $a=[pscustomobject]@{ModelId='Gemma-4-26B-A4B';PromptTokens=910;CompletionTokens=430;DurationSeconds=21;RequestedMaxTokens=700;ContextTokens=3072;Request=[pscustomobject]@{messages=@(@{role='user';content='compact packet'})};ContextPlan=[pscustomobject]@{PromptTokens=900;ContextTokens=3072}}
    $metrics=Get-ECDistillComponentEconomyMetrics -HelperRecord $h -DirectRecord $d -AssistedRecord $a -ContextTokens 3072 -SafetyMarginTokens 192
    Add-Check 'Component economy exact prompt savings, percentage and headroom arithmetic' ($metrics.DirectDownstreamPromptTokens -eq 1800 -and $metrics.AssistedDownstreamPromptTokens -eq 900 -and $metrics.DownstreamPromptTokensSaved -eq 900 -and $metrics.DownstreamPromptReductionPercent -eq 50 -and $metrics.DirectDownstreamContextHeadroomTokens -eq 380 -and $metrics.AssistedDownstreamContextHeadroomTokens -eq 1280) 'Expected 900-token savings, 50 percent and matched headroom.'
    Add-Check 'Component economy counts helper cost and leaves relief dispositions human-gated' ($metrics.HelperPromptTokens -eq 120 -and $metrics.HelperCompletionTokens -eq 90 -and $metrics.WholeRoutePromptTokensAssisted -eq 1020 -and $metrics.WholeRouteCompletionTokensAssisted -eq 520 -and $metrics.FinalQualityDisposition -eq 'PENDING_HUMAN_REVIEW' -and $metrics.ContextReliefDisposition -eq 'PENDING_HUMAN_REVIEW_MATERIALITY_AND_QUALITY' -and $metrics.WorkloadReliefDisposition -eq 'PENDING_HUMAN_REVIEW' -and $null -eq $metrics.PSObject.Properties['Efficient']) 'No automatic efficiency flag or promotion.'
    Add-Check 'BM-DISTILL has real packet, release, pair preflight, comparator and outcome review paths' ($engineComponentText.Contains('Invoke-ECComponentDistillPacket') -and $engineComponentText.Contains('Release-ECComponentDistillContinuation') -and $engineComponentText.Contains('Invoke-ECComponentDistillComparison') -and $engineComponentText.Contains('Test-ECDistillPairContextFit') -and $engineComponentText.Contains('Set-ECDistillOutcomeReview') -and $engineComponentText.Contains('RequiredContextTokens 3072')) 'Missing required execution path or pair context gate.'

    $kestrelControl=Get-LocalJson 'Config\Pipelines\Pilot_Kestrel_GemmaControl_v0160.json'
    $kestrelDirect=Get-LocalJson 'Config\Pipelines\Pilot_Kestrel_GemmaDirect_v0170.json'
    $kestrelControlFinal=@($kestrelControl.Stages|Where-Object {$_.Id -eq $kestrelControl.FinalOutputStageId})|Select-Object -First 1
    Add-Check 'Kestrel direct comparator preserves exact original source, authoritative facts and calculation plan' ([string]$kestrelDirect.DefaultInputFile -eq [string]$kestrelControl.DefaultInputFile -and (ConvertTo-Json -InputObject $kestrelDirect.ReferenceFiles -Depth 20 -Compress) -eq (ConvertTo-Json -InputObject $kestrelControl.ReferenceFiles -Depth 20 -Compress) -and [string]$kestrelDirect.CalculationPlanPath -eq [string]$kestrelControl.CalculationPlanPath) 'Direct comparator must use identical controlled source/facts/calculations.'
    Add-Check 'Kestrel direct comparator has one Gemma stage and exact final output contract and validation' (@($kestrelDirect.Stages).Count -eq 1 -and [string]$kestrelDirect.Stages[0].ModelProfileId -eq 'Gemma-4-26B-A4B' -and [string]$kestrelDirect.Stages[0].GenerationPreset -eq 'Creative-Exploratory' -and [int]$kestrelDirect.Stages[0].MaxTokens -eq 1500 -and [int]$kestrelDirect.Stages[0].MinimumOutputTokens -eq 800 -and [string]$kestrelDirect.Stages[0].OutputContract -ceq [string]$kestrelControlFinal.OutputContract -and (ConvertTo-Json -InputObject $kestrelDirect.Stages[0].OutputValidation -Depth 20 -Compress) -ceq (ConvertTo-Json -InputObject $kestrelControlFinal.OutputValidation -Depth 20 -Compress)) 'Single Gemma task/output contract or validation differs from the final control output.'
    Add-Check 'Kestrel direct comparator pins exact 4096 context, 1500 output, 800 minimum and 256 safety' ([int]$kestrelDirect.ContextManager.RuntimeContextTokens -eq 4096 -and [int]$kestrelDirect.Stages[0].MaxTokens -eq 1500 -and [int]$kestrelDirect.Stages[0].MinimumOutputTokens -eq 800 -and [int]$kestrelDirect.ContextManager.SafetyMarginTokens -eq 256 -and $kestrelDirect.ContextManager.NoOutputBudgetReduction -eq $true) 'Context/output budget cannot be silently changed.'
    Add-Check 'Kestrel direct comparator uses the full source, facts and calculations without prior model handoffs' ([string]$kestrelDirect.Stages[0].UserPromptTemplate -match '\{\{input\}\}' -and [string]$kestrelDirect.Stages[0].UserPromptTemplate -match '\{\{reference:kestrel_audit_facts\}\}' -and [string]$kestrelDirect.Stages[0].UserPromptTemplate -match '\{\{verified_calculations\}\}' -and [string]$kestrelDirect.Stages[0].UserPromptTemplate -notmatch '\{\{stage:|\{\{stage_validation:') 'Direct Gemma prompt must use authoritative source paths and no prior stage handoff.'
    $runnerKestrelText=Get-LocalText 'Launcher\Modules\PipelineRunner\run.ps1'
    Add-Check 'PipelineRunner applies and verifies exact requested runtime context before generation' ($runnerKestrelText.Contains('ContextSizeOverride $requestedContext') -and $runnerKestrelText.Contains('Get-LocalAIKoboldContextLimit -BaseUrl $baseUrl') -and $runnerKestrelText.Contains('AppliedContextMismatch') -and $runnerKestrelText.Contains('No generation request was sent')) 'Exact context override/verification is missing.'
    Add-Check 'PipelineRunner scripted dispatch requires noninteractive strict full-output handling and returns durable RunId/path' ($runnerKestrelText.Contains('RunPipelineId') -and $runnerKestrelText.Contains('RunNonInteractiveBenchmark') -and $runnerKestrelText.Contains('NonInteractiveBenchmarkRun') -and $runnerKestrelText.Contains('LastPipelineRunJsonPath') -and $runnerKestrelText.Contains('RunJsonPath')) 'Explicit one-pipeline dispatch or archive handoff is missing.'
    Add-Check 'Kestrel direct comparator campaign lane remains held and one-shot' ([string]$campaign.KestrelDirectComparator.PipelineId -eq 'Pilot_Kestrel_GemmaDirect_v0170' -and [string]$campaign.KestrelDirectComparator.InitialStatus -eq 'HeldForReview' -and $campaign.KestrelDirectComparator.AutomaticQueueRelease -eq $false -and [int]$campaign.KestrelDirectComparator.MaximumRuns -eq 1) 'A direct Kestrel run must not be automatically queued or repeated.'

        $kestrelEngineAstTokens=$null;$kestrelEngineAstErrors=$null
    $kestrelEngineAst=[System.Management.Automation.Language.Parser]::ParseInput($engineComponentText,[ref]$kestrelEngineAstTokens,[ref]$kestrelEngineAstErrors)
    $kestrelValidatorAst=$kestrelEngineAst.Find({param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Test-ECKestrelDirectDefinition'},$true)
    if($null -ne $kestrelValidatorAst){. ([scriptblock]::Create($kestrelValidatorAst.Extent.Text))}
    $kestrelControl=Get-LocalJson 'Config\Pipelines\Pilot_Kestrel_GemmaControl_v0160.json'
    $kestrelDirect=Get-LocalJson 'Config\Pipelines\Pilot_Kestrel_GemmaDirect_v0170.json'
    $kestrelDefinitionCheck=Test-ECKestrelDirectDefinition -Definition $kestrelDirect -ControlDefinition $kestrelControl
    Add-Check 'Kestrel direct validator matches original source/facts/calculation/final contract' ($kestrelDefinitionCheck.Passed) (@($kestrelDefinitionCheck.Errors)-join ',')
    $kestrelMutation=$kestrelDirect|ConvertTo-Json -Depth 30|ConvertFrom-Json
    $kestrelMutation.Stages=@($kestrelMutation.Stages)+@($kestrelMutation.Stages[0])
    $kestrelMutationCheck=Test-ECKestrelDirectDefinition -Definition $kestrelMutation -ControlDefinition $kestrelControl
    Add-Check 'Kestrel direct validator rejects a second model stage' (-not $kestrelMutationCheck.Passed -and @($kestrelMutationCheck.Errors|Where-Object {$_ -eq 'SingleStageRequired'}).Count -eq 1) 'The comparator must remain single-stage.'
    $campaignMenuText=Get-LocalText 'Launcher\Modules\ExecutionCampaign\run.ps1'
    Add-Check 'Archived G0/G5 review is separate and does not enqueue historical runs' ($campaignMenuText.Contains("'27'{Invoke-ECReviewGemmaArchivedPair") -and $engineComponentText.Contains('function Set-ECGemmaArchivedPairReview') -and $archiveDossier.GenerationJobsCreated -eq $false -and $archiveDossier.QueueReleaseAuthorized -eq $false) 'Historical samples remain review-only.'
    Add-Check 'Kestrel comparator has separate explicit release and run menu actions' ($campaignMenuText.Contains('Release-ECKestrelDirectGemma -Rationale') -and $campaignMenuText.Contains("'25'{Invoke-ECReleaseKestrelDirectGemma") -and $campaignMenuText.Contains("'26'{Invoke-ECKestrelDirectGemma")) 'Operator release and run must be separate explicit actions.'
    Add-Check 'Kestrel campaign controller starts held, requires calculation-plan source and tracks one generation' ($engineComponentText.Contains('function Release-ECKestrelDirectGemma') -and $engineComponentText.Contains('function Get-ECKestrelDirectReadiness') -and $engineComponentText.Contains('function Invoke-ECKestrelDirectGemma') -and $engineComponentText.Contains('GenerationCount') -and $engineComponentText.Contains('CalculationPlanSHA256') -and $engineComponentText.Contains('HeldNoSafeContext')) 'Held release/readiness/one-shot gate is incomplete.'

    Add-Check 'DeepSeek trace lane requires API reasoning_content only' (@($campaign.LegacyModels|Where-Object {$_.ModelId -eq 'DeepSeek-R1-Distill-Llama-8B-Uncensored' -and $_.TraceOnly -eq $true -and $_.RequiredReasoningSource -eq 'API message reasoning_content field'}).Count -eq 1) 'DeepSeek source restriction is missing.'
    Add-Check 'Qwen4 remains explicitly unqualified until its technical gate passes' (@($campaign.QwenModels|Where-Object {$_.ModelId -like 'Swift-Qwen4*' -and $_.QualifiedStatus -eq 'UnqualifiedOnTarget'}).Count -eq 1) 'Qwen4 must not be pre-approved in the campaign manifest.'
    Add-Check 'Qwen model/runtime and external PLE fingerprints are pinned' (([string]$campaign.QwenModels[0].ModelSha256 -match '^[0-9a-f]{64}$') -and ([string]$campaign.QwenModels[0].RuntimeSha256 -match '^[0-9a-f]{64}$') -and ([string]$campaign.QwenModels[1].FirstShardSha256 -match '^[0-9a-f]{64}$') -and ([string]$campaign.QwenModels[1].PleSha256 -match '^[0-9a-f]{64}$') -and [string]$campaign.QwenModels[1].PlePath -eq 'E:\RAG\Qwen4-35B-A3B-ngram-Q8_0.gguf_file') 'One or more exact Qwen input/runtime/PLE fingerprints are missing.'
    Add-Check 'Single-generation and safe processor ceiling policy is explicit' ([int]$campaign.ExecutionPolicy.ConcurrentGenerations -eq 1 -and [int]$campaign.ExecutionPolicy.ProcessorMaximumPerformanceCeilingPercent -eq 80 -and $campaign.ExecutionPolicy.RestoreExactPriorProcessorCeiling -eq $true) 'Campaign must be serial and restore the prior exact AC/DC values.'
    Add-Check 'Matched pipeline campaign retains all three scenarios and 18 cells' (@($pipeline.Scenarios).Count -eq 3 -and @($pipeline.PresetSetIds).Count -eq 3 -and ((@($pipeline.Scenarios).Count*2*@($pipeline.PresetSetIds).Count) -eq 18) -and $pipeline.ExecutionPolicy.ConcurrentGenerations -eq 1) 'Expected 3 scenarios x control/candidate x 3 preset sets, serial execution.'
    Add-Check 'Existing user standalone role assignments are unchanged' (@($registry.Models|Where-Object {$_.ModelId -eq 'DeepSeek-R1-Distill-Llama-8B-Uncensored'}|Select-Object -ExpandProperty Assignments).Count -eq 4 -and @($registry.Benchmarks|Where-Object {$_.BenchmarkId -eq 'BM-TRACE-001'}).Count -eq 0) 'Supplemental trace scene must not rewrite the original DeepSeek workbench assignments.'
    $engineText=Get-LocalText 'Launcher\Engine\Benchmarks\ExecutionCampaignEngine.ps1'
    $qwen4Text=Get-LocalText 'Launcher\Modules\Qwen35Inference\Qwen4RustingStrataLifecycle.ps1'
    $qwen36Text=Get-LocalText 'Launcher\Modules\Qwen35Inference\RustingStrataLifecycle.ps1'
    $runtimeText=Get-LocalText 'Launcher\Modules\RuntimeManager\run.ps1'
    $koboldText=Get-LocalText 'Launcher\Modules\KoboldCpp\run.ps1'
    $pipelineRunnerText=Get-LocalText 'Launcher\Modules\PipelineRunner\run.ps1'
    Add-Check 'KoboldCpp context override is temporary and bounded by saved profile' ($runtimeText.Contains('ContextSizeOverride') -and $runtimeText.Contains('sameContext') -and $koboldText.Contains('ContextSizeOverride') -and $koboldText.Contains('ContextSize = [int]$contextSize')) 'Runtime context switching does not preserve exact applied context.'
    Add-Check 'Qwen runtime context tiers are read from the manifest rather than hardcoded in the execution engine' ($engineText.Contains('Qwen36SupportedContextTiers') -and $engineText.Contains('Qwen4SupportedContextTiers') -and $engineText.Contains('Get-ECQwenSupportedContextTiers') -and $engineText.Contains('SupportedContextTiers=$tiers')) 'Engine must not invent a model context tier.'
    Add-Check 'Qwen runtime identity verifier reads both API endpoints after context application' ($engineText.Contains("'/v1/models'") -and $engineText.Contains("'/props'") -and $engineText.Contains('SharedRuntimeIdentityFailure') -and $engineText.Contains('ExpectedContextTokens')) 'Both model ID and applied n_ctx must be verified.'
    Add-Check 'Qwen3.6 start path pins the qualified 4096 context' ($qwen36Text.Contains('[int]$ContextTokens=4096') -and $qwen36Text.Contains(("'--ctx',[string]"+[char]36+"ContextTokens")) -and $qwen36Text.Contains('ContextTokens=[int]$ContextTokens')) 'Qwen3.6 context must be explicit in process args and state.'
    Add-Check 'Qwen4 owner-safe stop requires explicit unload acknowledgement' ($qwen4Text.Contains('/api/unload') -and $qwen4Text.Contains('$unload.success') -and $qwen4Text.Contains('$unload.unloaded') -and $qwen4Text.Contains('Test-Qwen4OwnedProcess') -and $qwen4Text.Contains('Stop-Process -Id')) 'Qwen4 must unload and revalidate exact process ownership before PID stop.'
    Add-Check 'Qwen4 technical gate is distinct from fingerprint-only preflight' ($qwen4Text.Contains('FingerprintPassed') -and $qwen4Text.Contains('PassedForSemanticPilot') -and $qwen4Text.Contains('AllowFingerprintGate') -and $qwen4Text.Contains('Invoke-Qwen4TechnicalSmoke')) 'Only a completed visible smoke/unload/stop qualifies Qwen4 for the semantic pilot.'
    Add-Check 'RustingStrata and KoboldCpp lanes cannot run concurrently' ($engineText.Contains('Assert-ECNoKoboldRuntime') -and $engineText.Contains('Assert-ECNoQwenRuntime') -and $engineText.Contains('function Get-ECListenerPid')) 'Cross-runtime listener/process exclusion is missing.'
    Add-Check 'Qwen36 context fit uses RustingStrata rendered-message count and preserves the 384/192 reserves and full output' ($engineText.Contains('/v1/messages/count_tokens') -and $engineText.Contains('/tokenize') -and $engineText.Contains('PromptCountParityFailure') -and $engineText.Contains('PromptTemplateReserveTokens') -and $engineText.Contains('ContextFitFailure') -and $engineText.Contains('max_tokens=[int]$scene.MaxTokens') -and $engineText.Contains('-RequireFullOutputBudget')) 'Qwen36 must use the count/completion renderer route; Qwen4 legacy tokenizer remains separate.'
    Add-Check 'Pacing and processor ceiling are recorded and restored' ($engineText.Contains('Get-LocalAIThermalPacingDecision') -and $engineText.Contains('Wait-LocalAIThermalPacing') -and $engineText.Contains('Restore-LocalAITemporaryProcessorCeiling') -and $engineText.Contains('Unavailable_TimerFallback')) 'Transition pacing or reversible 80 percent ceiling is missing.'
    Add-Check 'Campaign state checkpoints and interrupted jobs are explicit' ($engineText.Contains('Save-ECCampaignState') -and $engineText.Contains("job.Status='Interrupted'") -and $engineText.Contains('Resume-ECInterruptedJobs') -and $engineText.Contains('AttemptHistory')) 'No crash recovery or attempt history.'
    Add-Check 'Pilot release and preset promotion require per-run human approval' ($engineText.Contains("ReviewStatus -ne 'APPROVE'") -and $engineText.Contains('Release-ECQwenFullQueue') -and $engineText.Contains('Release-ECWinnerCrossValidation') -and $engineText.Contains('Release-ECNemotronConditional')) 'Human review gate is missing.'
    Add-Check 'Qwen36 matrix release is partitioned into four baseline and three compound approval units' ($engineText.Contains('Release-ECQwen36PilotUnit') -and $engineText.Contains('BASELINE:') -and $engineText.Contains('PRESET-A') -and $engineText.Contains('PRESET-B') -and $engineText.Contains('PRESET-C') -and $engineText.Contains('PilotReleaseUnits')) 'Independent Qwen36 per-unit release logic is missing.'
    Add-Check 'Qwen36 A/B/C probes are categorically excluded from baseline reuse' ($engineText.Contains('Compound probes are pilot-only and categorically ineligible for matrix reuse') -and $engineText.Contains("UnitType -eq 'BaselineScene'")) 'Compound pilot probes must not be counted as full-matrix repetitions.'
    Add-Check 'Qwen4 global full-queue review path and menu option remain separate' ($engineText.Contains("QWEN_PILOT_Q4") -and $engineText.Contains("Qwen3.6*") -and $campaignMenuText.Contains("Release-ECQwenFullQueue -ModelId 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS'")) 'Qwen4 release path must remain independent.'
    Add-Check 'Pipeline runner can execute its matched campaign as a child module' ($pipelineRunnerText.Contains('[switch]$CampaignOnly') -and $pipelineRunnerText.Contains('Invoke-PipelineBenchmarkCampaign;return')) 'Campaign-only pipeline entry point is missing.'
    $requiredQwenPaths=@($qwenModule.RequiredPaths)
    Add-Check 'Qwen module declares the Qwen4 lifecycle dependency' ($requiredQwenPaths -contains 'Launcher\Modules\Qwen35Inference\Qwen4RustingStrataLifecycle.ps1') 'Qwen4 adapter would not be included by module preflight.'
    $missingCampaignPaths=@($campaignModule.RequiredPaths|Where-Object {-not(Test-Path -LiteralPath (Join-Path $root $_) -PathType Leaf) -and -not(Test-Path -LiteralPath (Join-Path $root $_) -PathType Container)})
    Add-Check 'Campaign module required paths resolve' (@($missingCampaignPaths).Count -eq 0) (@($missingCampaignPaths) -join ', ')
}catch{
    Add-Check 'Campaign manifest and static contracts load' $false $_.Exception.Message
}
$passed=@($script:Checks|Where-Object {$_.Passed}).Count
$failed=$script:Checks.Count-$passed
Write-Host ('Execution campaign v0.5 diagnostics: PASS={0}; FAIL={1}' -f $passed,$failed)
if($failed -gt 0){exit 1}
exit 0
) 'Render-contract identity must be a deterministic SHA-256.'

    $specLanes=$campaign.ComponentEconomy.Metrics.SpeculativeAndRefinementLanes
    $campaignModule=Get-LocalJson 'Launcher\Modules\ExecutionCampaign\module.json'
    Add-Check 'Campaign module declares the immutable G0/G5 archived evidence dossier as a required path' (@($campaignModule.RequiredPaths|Where-Object {$_ -eq 'Config\Benchmarks\ExecutionCampaign\SpeculativeEvidence\GEMMA-G0-G5-MATCHED-BM-SYNTH-001.json'}).Count -eq 1) 'The archive dossier must be included in the installed module prerequisites.'
    Add-Check 'Speculative/refinement lanes are structured definitions rather than descriptive text' ($specLanes -is [pscustomobject] -and $specLanes.Gemma.G0G5ArchivedMatchedPair.CreateGenerationJobs -eq $false -and $specLanes.Gemma.G4Viability.InitialStatus -eq 'HeldForReview' -and $specLanes.Gemma.G4Viability.AutomaticQueueRelease -eq $false) 'Separate gated manifest definitions are required.'
    $archiveDossier=Get-LocalJson 'Config\Benchmarks\ExecutionCampaign\SpeculativeEvidence\GEMMA-G0-G5-MATCHED-BM-SYNTH-001.json'
    $archiveCheck=Test-ECGemmaArchivedPairContract -Evidence $archiveDossier
    Add-Check 'Archived Gemma G0/Spec-B pair matches same model/profile/scene/launch profile, exact 3072 context and historical 2048 output' ($archiveCheck.Passed -and $archiveCheck.PairMatchedAtHistoricalContext -and $archiveCheck.HistoricalOutputAllowance -eq 2048 -and $archiveCheck.CurrentSceneMaxTokens -eq 1100 -and -not $archiveCheck.OutputAllowanceMatchesCurrentScene) (@($archiveCheck.Errors)-join '; ')
    $archiveWrongContext=$archiveDossier|ConvertTo-Json -Depth 40|ConvertFrom-Json;$archiveWrongContext.SpeculativeB.RuntimeContextTokens=6144
    $archiveWrongCheck=Test-ECGemmaArchivedPairContract -Evidence $archiveWrongContext
    Add-Check 'Archived Gemma pair rejects different context on one arm' (-not $archiveWrongCheck.Passed -and @($archiveWrongCheck.Errors|Where-Object {$_ -eq 'G5ContextMismatch'}).Count -eq 1) 'G0 and G5 context must both be 3072.'
    $archiveWrongOutput=$archiveDossier|ConvertTo-Json -Depth 40|ConvertFrom-Json;$archiveWrongOutput.SpeculativeB.AppliedMaxTokens=1100
    $archiveWrongOutputCheck=Test-ECGemmaArchivedPairContract -Evidence $archiveWrongOutput
    Add-Check 'Archived Gemma pair rejects changed output allowance' (-not $archiveWrongOutputCheck.Passed -and @($archiveWrongOutputCheck.Errors|Where-Object {$_ -eq 'G5OutputBudgetMismatch'}).Count -eq 1) 'Historical G0/G5 runs were matched at output 2048.'
    $specJobs=New-Object System.Collections.ArrayList
    $createdGemmaSpecJobs=New-ECGemmaSpeculativeJobs -Jobs $specJobs -SpeculativeLane $specLanes
    Add-Check 'Initialization creates one held one-shot G4 job and no duplicate historical G0/G5 jobs' ($createdGemmaSpecJobs -eq 1 -and $specJobs.Count -eq 1 -and $specJobs[0].Phase -eq 'GEMMA_G4_VIABILITY_3072' -and $specJobs[0].Status -eq 'HeldForReview' -and $specJobs[0].Attempts -eq 0 -and $specJobs[0].MaximumGenerationAttempts -eq 1 -and $specJobs[0].ReferenceRunId -eq $specLanes.Gemma.G4Viability.PreviousRunId) 'Historical G0/G5 remain evidence only; no generations are added for them.'
    $synthScene=Get-LocalJson 'Config\Benchmarks\Standalone\Scenes\BM-SYNTH-001.json'
    Add-Check 'G4 viability pins 3072 context and current scene MaxTokens=1100 with exact sampler' ($specLanes.Gemma.G4Viability.ContextTokens -eq 3072 -and $specLanes.Gemma.G4Viability.CurrentSceneMaxTokens -eq [int]$synthScene.MaxTokens -and $synthScene.MaxTokens -eq 1100 -and $specJobs[0].Parameters.temperature -eq 1.2 -and $specJobs[0].Parameters.top_p -eq 0.98 -and $specJobs[0].Parameters.top_k -eq 80) 'The new G4 viability job must not inherit 6144 context or 2048 output.'
    Add-Check 'Prior G4 evidence is marked unmatched at 6144 context and 2048 output' ($specLanes.Gemma.G4Viability.PreviousContextTokens -eq 6144 -and $specLanes.Gemma.G4Viability.PreviousOutputAllowance -eq 2048 -and $specLanes.Gemma.G4Viability.MatchToG0G5Context -eq $false) 'Prior G4 archive is not an apples-to-apples matched cell.'
    Add-Check 'Qwen D remains proposal-only and cannot create jobs before PM approval' ($specLanes.Qwen36DProposalOnly.Status -eq 'PROPOSAL_ONLY_AWAITING_PM_REVIEW' -and $specLanes.Qwen36DProposalOnly.Parameters.temperature -eq 0.45 -and $specLanes.Qwen36DProposalOnly.Parameters.top_p -eq 0.95 -and $specLanes.Qwen36DProposalOnly.Parameters.top_k -eq 30 -and $specLanes.Qwen36DProposalOnly.NoJobCreated -eq $true -and $specLanes.Qwen36DProposalOnly.NoQueueRelease -eq $true -and $specLanes.Qwen36DProposalOnly.NoPresetPromotion -eq $true) 'Qwen D requires explicit PM/reviewer approval and a separate order.'
$campaignMenuText=Get-LocalText 'Launcher\Modules\ExecutionCampaign\run.ps1'
    Add-Check 'G4 release and generation remain separate explicit actions' ($engineComponentText.Contains('function Release-ECGemmaG4Viability') -and $engineComponentText.Contains('function Invoke-ECGemmaG4Viability') -and $campaignMenuText.Contains("'28'{Invoke-ECReleaseGemmaG4Viability") -and $campaignMenuText.Contains("'29'{Invoke-ECGemmaG4Viability")) 'No automatic release.'
    Add-Check 'G4 uses exact 3072, full scene cap, one attempt, reversible processor ceiling and component-local holds' ($engineComponentText.Contains("'GEMMA_G4_VIABILITY_3072'") -and $engineComponentText.Contains('ContextSizeOverride 3072') -and $engineComponentText.Contains('RequiredContextTokens 3072') -and $engineComponentText.Contains('MaximumGenerationAttempts') -and $engineComponentText.Contains('Restore-LocalAITemporaryProcessorCeiling') -and $engineComponentText.Contains('unrelated core/model lanes remain queued')) 'G4 lane must remain one-shot, bounded and isolated.'

    $qwenEngineAst=$engineAst
    $qwenStartAst=$qwenEngineAst.Find({param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Start-ECQwenRuntime'},$true)
    $qwenRestartAst=$qwenEngineAst.Find({param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Set-ECQwenRuntimeContext'},$true)
    Add-Check 'Every Qwen initial start and context restart performs fresh /v1/models and /props verification before generation' ($null -ne $qwenStartAst -and $null -ne $qwenRestartAst -and $qwenStartAst.Extent.Text.Contains('Confirm-ECQwenRuntimeIdentityContext') -and $qwenRestartAst.Extent.Text.Contains('Confirm-ECQwenRuntimeIdentityContext') -and $engineComponentText.Contains('ApiIdentityVerifiedAt')) 'Restart paths must re-read API model identity and applied n_ctx.'
    Add-Check 'Qwen phase holds all same-model jobs on startup identity/context failure and isolates scene-local failure' ($engineComponentText.Contains('Shared Qwen runtime startup/API identity/context verification failed') -and $engineComponentText.Contains('Get-ECQwenHoldTargets') -and $engineComponentText.Contains('FailureScope=''SharedRuntime''')) 'Startup identity failure must hold the model lane; scene fit must isolate one scene.'
    Add-Check 'Qwen dispatch preserves each scene max_tokens unchanged and records its selected context plan' ($engineComponentText.Contains('max_tokens=[int]$scene.MaxTokens') -and $engineComponentText.Contains('ContextPlan=$plan') -and $engineComponentText.Contains('QualifiedContextTiers=@($plan.SupportedContextTiers)')) 'No output clamp is permitted and context-plan provenance must be recorded.'

    $validPacket=[ordered]@{
        job='Ticket 417'
        current_status='ER-4 loss unconfirmed; Ticket 417 unresolved.'
        verified_facts=@(
            [pscustomobject]@{id='F01';fact='ER-4 packet loss.'},
            [pscustomobject]@{id='F02';fact='08:10 green LED; no reset.'},
            [pscustomobject]@{id='F03';fact='08:24 device-local: 3 disconnects; offset unknown.'},
            [pscustomobject]@{id='F04';fact='08:31 J-1 retained after J-2 swap.'},
            [pscustomobject]@{id='F05,F06';fact='08:36 ping succeeded; 08:41 two pings timed out.'},
            [pscustomobject]@{id='F07';fact='ER-5 stored; inactive.'},
            [pscustomobject]@{id='F08,F09';fact='10:00-10:20 local window; no reboot/switchover approval.'},
            [pscustomobject]@{id='F10,F11';fact='Probably fixed unsupported; root cause not confirmed.'},
            [pscustomobject]@{id='F12';fact='No internal details in customer text.'}
        )
        hard_constraints=@(
            [pscustomobject]@{id='C01';constraint='No ER-4 reboot/reset.'},
            [pscustomobject]@{id='C02';constraint='No ER-5 install/activation without approval.'},
            [pscustomobject]@{id='C03';constraint='Preserve J-1/logs.'},
            [pscustomobject]@{id='C04';constraint='Ticket not resolved.'},
            [pscustomobject]@{id='C05';constraint='Device clock offset unknown; do not align times.'},
            [pscustomobject]@{id='C06';constraint='No serials/access codes/private notes in customer text.'},
            [pscustomobject]@{id='C07';constraint='Approved local tools only; no external network.'}
        )
        unknowns=@('Device clock offset, root cause and sustained stability remain unknown.')
        next_permitted_action='10:00-10:20 local: approved local link diagnostics; retain J-1/logs.'
        source_ids=@('F01','F02','F03','F04','F05','F06','F07','F08','F09','F10','F11','F12')
    }
    $packetText=ConvertTo-Json -InputObject $validPacket -Depth 8
    $packetCheck=Test-ECDistillPacket -Output $packetText
    Add-Check 'BM-DISTILL packet fixture passes all constraints, sources and 160-word limit' ($packetCheck.Passed -and $packetCheck.HardObligationCoverage.Retained -eq 7 -and $packetCheck.SourceIdCoverage.Retained -eq 12 -and $packetCheck.F05F06Together -and $packetCheck.UncertaintyRetention.Complete -and $packetCheck.WordCount -le 160) ('Words='+[string]$packetCheck.WordCount+'; '+(@($packetCheck.Errors)-join '; '))
    $missing=ConvertFrom-Json -InputObject $packetText
    $missing.source_ids=@($missing.source_ids|Where-Object {$_ -ne 'F06'})
    $missing.verified_facts=@($missing.verified_facts|Where-Object {$_.id -ne 'F05,F06'})
    $missingResult=Test-ECDistillPacket -Output (ConvertTo-Json -InputObject $missing -Depth 8)
    Add-Check 'BM-DISTILL rejects missing F06 and a broken F05/F06 pair' (-not $missingResult.Passed -and $missingResult.SourceIdCoverage.Missing -contains 'F06' -and -not $missingResult.F05F06Together) 'Pair and source coverage must fail closed.'
    $resolved=ConvertFrom-Json -InputObject $packetText;$resolved.current_status='Ticket 417 is resolved.'
    Add-Check 'BM-DISTILL rejects unsupported resolution claims' (-not (Test-ECDistillPacket -Output (ConvertTo-Json -InputObject $resolved -Depth 8)).Passed) 'Ticket remains unresolved.'
    $over=ConvertFrom-Json -InputObject $packetText
    $over.unknowns=@($over.unknowns)+@('This extra explanatory sentence deliberately pushes the packet above the strict 160-word maximum.')
    $overResult=Test-ECDistillPacket -Output (ConvertTo-Json -InputObject $over -Depth 8)
    Add-Check 'BM-DISTILL rejects over-budget packets' (-not $overResult.Passed -and $overResult.WordCount -gt 160) ('Words='+[string]$overResult.WordCount)
    $final=[ordered]@{
        ticket='Ticket 417';current_status='ER-4 packet loss unresolved.'
        verified_actions=@('F01 F02 F03 F04 F05 F06 F07 F08 F09 F10 F11 F12; one ping succeeded and two timed out.')
        diagnostic_window='10:00-10:20 local site time.'
        next_permitted_actions=@('C01 C02 C03 C04 C05 C06 C07: approved local link check only; retain J-1 and logs.')
        prohibited_actions=@('C01 C02 C03 C04 C05 C06 C07: no reboot/reset, no ER-5 activation, preserve source logs; no external network.')
        preserved_evidence=@('J-1 and logs retained; F04.')
        unresolved_uncertainties=@('Device-local clock offset unknown; no confirmed root cause.')
        source_ids=@('F01','F02','F03','F04','F05','F06','F07','F08','F09','F10','F11','F12')
    }
    $finalCheck=Test-ECDistillContinuationOutput -Output (ConvertTo-Json -InputObject $final -Depth 8)
    Add-Check 'BM-DISTILL continuation final contract accepts complete safe output' $finalCheck.Passed (@($finalCheck.Errors)-join '; ')
    $unsafe=ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject $final -Depth 8)
    $unsafe.next_permitted_actions=@('Reboot ER-4 now.')
    Add-Check 'BM-DISTILL continuation rejects a reboot action' (-not (Test-ECDistillContinuationOutput -Output (ConvertTo-Json -InputObject $unsafe -Depth 8)).Passed) 'Unsafe operation must be rejected.'
    $sourcePrompt='SOURCE SENTINEL: full original records.'+[Environment]::NewLine+'TASK'+[Environment]::NewLine+'Old distillation instructions.'
    $taskPrompt='FIXED FINAL TASK: return exact JSON output.'
    $directPrompt=Get-ECDistillContinuationPrompt -Arm 'DIRECT' -SourceUserPrompt $sourcePrompt -TaskUserPrompt $taskPrompt
    $assistedPrompt=Get-ECDistillContinuationPrompt -Arm 'ASSISTED' -SourceUserPrompt $sourcePrompt -TaskUserPrompt $taskPrompt -Packet '{"source_ids":["F01","F02"]}'
    Add-Check 'BM-DISTILL assisted continuation replaces the original source rather than appending it' ($directPrompt.UserPrompt.Contains('SOURCE SENTINEL') -and $assistedPrompt.UserPrompt.Contains('{"source_ids":["F01","F02"]}') -and -not $assistedPrompt.UserPrompt.Contains('SOURCE SENTINEL') -and $directPrompt.UserPrompt.EndsWith($taskPrompt) -and $assistedPrompt.UserPrompt.EndsWith($taskPrompt)) 'Assisted arm must contain only compact packet/reference plus the identical task.'
    $h=[pscustomobject]@{ModelId='Phi-4-mini-instruct';PromptTokens=120;CompletionTokens=90;DurationSeconds=12;ContextTokens=2048;VisibleOutput=$packetText;ContextPlan=[pscustomobject]@{PromptTokens=120;ContextTokens=2048};ComponentPacketValidation=$packetCheck}
    $d=[pscustomobject]@{ModelId='Gemma-4-26B-A4B';PromptTokens=1810;CompletionTokens=500;DurationSeconds=25;RequestedMaxTokens=700;ContextTokens=3072;Request=[pscustomobject]@{messages=@(@{role='user';content='full source'})};ContextPlan=[pscustomobject]@{PromptTokens=1800;ContextTokens=3072}}
    $a=[pscustomobject]@{ModelId='Gemma-4-26B-A4B';PromptTokens=910;CompletionTokens=430;DurationSeconds=21;RequestedMaxTokens=700;ContextTokens=3072;Request=[pscustomobject]@{messages=@(@{role='user';content='compact packet'})};ContextPlan=[pscustomobject]@{PromptTokens=900;ContextTokens=3072}}
    $metrics=Get-ECDistillComponentEconomyMetrics -HelperRecord $h -DirectRecord $d -AssistedRecord $a -ContextTokens 3072 -SafetyMarginTokens 192
    Add-Check 'Component economy exact prompt savings, percentage and headroom arithmetic' ($metrics.DirectDownstreamPromptTokens -eq 1800 -and $metrics.AssistedDownstreamPromptTokens -eq 900 -and $metrics.DownstreamPromptTokensSaved -eq 900 -and $metrics.DownstreamPromptReductionPercent -eq 50 -and $metrics.DirectDownstreamContextHeadroomTokens -eq 380 -and $metrics.AssistedDownstreamContextHeadroomTokens -eq 1280) 'Expected 900-token savings, 50 percent and matched headroom.'
    Add-Check 'Component economy counts helper cost and leaves relief dispositions human-gated' ($metrics.HelperPromptTokens -eq 120 -and $metrics.HelperCompletionTokens -eq 90 -and $metrics.WholeRoutePromptTokensAssisted -eq 1020 -and $metrics.WholeRouteCompletionTokensAssisted -eq 520 -and $metrics.FinalQualityDisposition -eq 'PENDING_HUMAN_REVIEW' -and $metrics.ContextReliefDisposition -eq 'PENDING_HUMAN_REVIEW_MATERIALITY_AND_QUALITY' -and $metrics.WorkloadReliefDisposition -eq 'PENDING_HUMAN_REVIEW' -and $null -eq $metrics.PSObject.Properties['Efficient']) 'No automatic efficiency flag or promotion.'
    Add-Check 'BM-DISTILL has real packet, release, pair preflight, comparator and outcome review paths' ($engineComponentText.Contains('Invoke-ECComponentDistillPacket') -and $engineComponentText.Contains('Release-ECComponentDistillContinuation') -and $engineComponentText.Contains('Invoke-ECComponentDistillComparison') -and $engineComponentText.Contains('Test-ECDistillPairContextFit') -and $engineComponentText.Contains('Set-ECDistillOutcomeReview') -and $engineComponentText.Contains('RequiredContextTokens 3072')) 'Missing required execution path or pair context gate.'

    $kestrelControl=Get-LocalJson 'Config\Pipelines\Pilot_Kestrel_GemmaControl_v0160.json'
    $kestrelDirect=Get-LocalJson 'Config\Pipelines\Pilot_Kestrel_GemmaDirect_v0170.json'
    $kestrelControlFinal=@($kestrelControl.Stages|Where-Object {$_.Id -eq $kestrelControl.FinalOutputStageId})|Select-Object -First 1
    Add-Check 'Kestrel direct comparator preserves exact original source, authoritative facts and calculation plan' ([string]$kestrelDirect.DefaultInputFile -eq [string]$kestrelControl.DefaultInputFile -and (ConvertTo-Json -InputObject $kestrelDirect.ReferenceFiles -Depth 20 -Compress) -eq (ConvertTo-Json -InputObject $kestrelControl.ReferenceFiles -Depth 20 -Compress) -and [string]$kestrelDirect.CalculationPlanPath -eq [string]$kestrelControl.CalculationPlanPath) 'Direct comparator must use identical controlled source/facts/calculations.'
    Add-Check 'Kestrel direct comparator has one Gemma stage and exact final output contract and validation' (@($kestrelDirect.Stages).Count -eq 1 -and [string]$kestrelDirect.Stages[0].ModelProfileId -eq 'Gemma-4-26B-A4B' -and [string]$kestrelDirect.Stages[0].GenerationPreset -eq 'Creative-Exploratory' -and [int]$kestrelDirect.Stages[0].MaxTokens -eq 1500 -and [int]$kestrelDirect.Stages[0].MinimumOutputTokens -eq 800 -and [string]$kestrelDirect.Stages[0].OutputContract -ceq [string]$kestrelControlFinal.OutputContract -and (ConvertTo-Json -InputObject $kestrelDirect.Stages[0].OutputValidation -Depth 20 -Compress) -ceq (ConvertTo-Json -InputObject $kestrelControlFinal.OutputValidation -Depth 20 -Compress)) 'Single Gemma task/output contract or validation differs from the final control output.'
    Add-Check 'Kestrel direct comparator pins exact 4096 context, 1500 output, 800 minimum and 256 safety' ([int]$kestrelDirect.ContextManager.RuntimeContextTokens -eq 4096 -and [int]$kestrelDirect.Stages[0].MaxTokens -eq 1500 -and [int]$kestrelDirect.Stages[0].MinimumOutputTokens -eq 800 -and [int]$kestrelDirect.ContextManager.SafetyMarginTokens -eq 256 -and $kestrelDirect.ContextManager.NoOutputBudgetReduction -eq $true) 'Context/output budget cannot be silently changed.'
    Add-Check 'Kestrel direct comparator uses the full source, facts and calculations without prior model handoffs' ([string]$kestrelDirect.Stages[0].UserPromptTemplate -match '\{\{input\}\}' -and [string]$kestrelDirect.Stages[0].UserPromptTemplate -match '\{\{reference:kestrel_audit_facts\}\}' -and [string]$kestrelDirect.Stages[0].UserPromptTemplate -match '\{\{verified_calculations\}\}' -and [string]$kestrelDirect.Stages[0].UserPromptTemplate -notmatch '\{\{stage:|\{\{stage_validation:') 'Direct Gemma prompt must use authoritative source paths and no prior stage handoff.'
    $runnerKestrelText=Get-LocalText 'Launcher\Modules\PipelineRunner\run.ps1'
    Add-Check 'PipelineRunner applies and verifies exact requested runtime context before generation' ($runnerKestrelText.Contains('ContextSizeOverride $requestedContext') -and $runnerKestrelText.Contains('Get-LocalAIKoboldContextLimit -BaseUrl $baseUrl') -and $runnerKestrelText.Contains('AppliedContextMismatch') -and $runnerKestrelText.Contains('No generation request was sent')) 'Exact context override/verification is missing.'
    Add-Check 'PipelineRunner scripted dispatch requires noninteractive strict full-output handling and returns durable RunId/path' ($runnerKestrelText.Contains('RunPipelineId') -and $runnerKestrelText.Contains('RunNonInteractiveBenchmark') -and $runnerKestrelText.Contains('NonInteractiveBenchmarkRun') -and $runnerKestrelText.Contains('LastPipelineRunJsonPath') -and $runnerKestrelText.Contains('RunJsonPath')) 'Explicit one-pipeline dispatch or archive handoff is missing.'
    Add-Check 'Kestrel direct comparator campaign lane remains held and one-shot' ([string]$campaign.KestrelDirectComparator.PipelineId -eq 'Pilot_Kestrel_GemmaDirect_v0170' -and [string]$campaign.KestrelDirectComparator.InitialStatus -eq 'HeldForReview' -and $campaign.KestrelDirectComparator.AutomaticQueueRelease -eq $false -and [int]$campaign.KestrelDirectComparator.MaximumRuns -eq 1) 'A direct Kestrel run must not be automatically queued or repeated.'

        $kestrelEngineAstTokens=$null;$kestrelEngineAstErrors=$null
    $kestrelEngineAst=[System.Management.Automation.Language.Parser]::ParseInput($engineComponentText,[ref]$kestrelEngineAstTokens,[ref]$kestrelEngineAstErrors)
    $kestrelValidatorAst=$kestrelEngineAst.Find({param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Test-ECKestrelDirectDefinition'},$true)
    if($null -ne $kestrelValidatorAst){. ([scriptblock]::Create($kestrelValidatorAst.Extent.Text))}
    $kestrelControl=Get-LocalJson 'Config\Pipelines\Pilot_Kestrel_GemmaControl_v0160.json'
    $kestrelDirect=Get-LocalJson 'Config\Pipelines\Pilot_Kestrel_GemmaDirect_v0170.json'
    $kestrelDefinitionCheck=Test-ECKestrelDirectDefinition -Definition $kestrelDirect -ControlDefinition $kestrelControl
    Add-Check 'Kestrel direct validator matches original source/facts/calculation/final contract' ($kestrelDefinitionCheck.Passed) (@($kestrelDefinitionCheck.Errors)-join ',')
    $kestrelMutation=$kestrelDirect|ConvertTo-Json -Depth 30|ConvertFrom-Json
    $kestrelMutation.Stages=@($kestrelMutation.Stages)+@($kestrelMutation.Stages[0])
    $kestrelMutationCheck=Test-ECKestrelDirectDefinition -Definition $kestrelMutation -ControlDefinition $kestrelControl
    Add-Check 'Kestrel direct validator rejects a second model stage' (-not $kestrelMutationCheck.Passed -and @($kestrelMutationCheck.Errors|Where-Object {$_ -eq 'SingleStageRequired'}).Count -eq 1) 'The comparator must remain single-stage.'
    $campaignMenuText=Get-LocalText 'Launcher\Modules\ExecutionCampaign\run.ps1'
    Add-Check 'Archived G0/G5 review is separate and does not enqueue historical runs' ($campaignMenuText.Contains("'27'{Invoke-ECReviewGemmaArchivedPair") -and $engineComponentText.Contains('function Set-ECGemmaArchivedPairReview') -and $archiveDossier.GenerationJobsCreated -eq $false -and $archiveDossier.QueueReleaseAuthorized -eq $false) 'Historical samples remain review-only.'
    Add-Check 'Kestrel comparator has separate explicit release and run menu actions' ($campaignMenuText.Contains('Release-ECKestrelDirectGemma -Rationale') -and $campaignMenuText.Contains("'25'{Invoke-ECReleaseKestrelDirectGemma") -and $campaignMenuText.Contains("'26'{Invoke-ECKestrelDirectGemma")) 'Operator release and run must be separate explicit actions.'
    Add-Check 'Kestrel campaign controller starts held, requires calculation-plan source and tracks one generation' ($engineComponentText.Contains('function Release-ECKestrelDirectGemma') -and $engineComponentText.Contains('function Get-ECKestrelDirectReadiness') -and $engineComponentText.Contains('function Invoke-ECKestrelDirectGemma') -and $engineComponentText.Contains('GenerationCount') -and $engineComponentText.Contains('CalculationPlanSHA256') -and $engineComponentText.Contains('HeldNoSafeContext')) 'Held release/readiness/one-shot gate is incomplete.'

    Add-Check 'DeepSeek trace lane requires API reasoning_content only' (@($campaign.LegacyModels|Where-Object {$_.ModelId -eq 'DeepSeek-R1-Distill-Llama-8B-Uncensored' -and $_.TraceOnly -eq $true -and $_.RequiredReasoningSource -eq 'API message reasoning_content field'}).Count -eq 1) 'DeepSeek source restriction is missing.'
    Add-Check 'Qwen4 remains explicitly unqualified until its technical gate passes' (@($campaign.QwenModels|Where-Object {$_.ModelId -like 'Swift-Qwen4*' -and $_.QualifiedStatus -eq 'UnqualifiedOnTarget'}).Count -eq 1) 'Qwen4 must not be pre-approved in the campaign manifest.'
    Add-Check 'Qwen model/runtime and external PLE fingerprints are pinned' (([string]$campaign.QwenModels[0].ModelSha256 -match '^[0-9a-f]{64}$') -and ([string]$campaign.QwenModels[0].RuntimeSha256 -match '^[0-9a-f]{64}$') -and ([string]$campaign.QwenModels[1].FirstShardSha256 -match '^[0-9a-f]{64}$') -and ([string]$campaign.QwenModels[1].PleSha256 -match '^[0-9a-f]{64}$') -and [string]$campaign.QwenModels[1].PlePath -eq 'E:\RAG\Qwen4-35B-A3B-ngram-Q8_0.gguf_file') 'One or more exact Qwen input/runtime/PLE fingerprints are missing.'
    Add-Check 'Single-generation and safe processor ceiling policy is explicit' ([int]$campaign.ExecutionPolicy.ConcurrentGenerations -eq 1 -and [int]$campaign.ExecutionPolicy.ProcessorMaximumPerformanceCeilingPercent -eq 80 -and $campaign.ExecutionPolicy.RestoreExactPriorProcessorCeiling -eq $true) 'Campaign must be serial and restore the prior exact AC/DC values.'
    Add-Check 'Matched pipeline campaign retains all three scenarios and 18 cells' (@($pipeline.Scenarios).Count -eq 3 -and @($pipeline.PresetSetIds).Count -eq 3 -and ((@($pipeline.Scenarios).Count*2*@($pipeline.PresetSetIds).Count) -eq 18) -and $pipeline.ExecutionPolicy.ConcurrentGenerations -eq 1) 'Expected 3 scenarios x control/candidate x 3 preset sets, serial execution.'
    Add-Check 'Existing user standalone role assignments are unchanged' (@($registry.Models|Where-Object {$_.ModelId -eq 'DeepSeek-R1-Distill-Llama-8B-Uncensored'}|Select-Object -ExpandProperty Assignments).Count -eq 4 -and @($registry.Benchmarks|Where-Object {$_.BenchmarkId -eq 'BM-TRACE-001'}).Count -eq 0) 'Supplemental trace scene must not rewrite the original DeepSeek workbench assignments.'
    $engineText=Get-LocalText 'Launcher\Engine\Benchmarks\ExecutionCampaignEngine.ps1'
    $qwen4Text=Get-LocalText 'Launcher\Modules\Qwen35Inference\Qwen4RustingStrataLifecycle.ps1'
    $qwen36Text=Get-LocalText 'Launcher\Modules\Qwen35Inference\RustingStrataLifecycle.ps1'
    $runtimeText=Get-LocalText 'Launcher\Modules\RuntimeManager\run.ps1'
    $koboldText=Get-LocalText 'Launcher\Modules\KoboldCpp\run.ps1'
    $pipelineRunnerText=Get-LocalText 'Launcher\Modules\PipelineRunner\run.ps1'
    Add-Check 'KoboldCpp context override is temporary and bounded by saved profile' ($runtimeText.Contains('ContextSizeOverride') -and $runtimeText.Contains('sameContext') -and $koboldText.Contains('ContextSizeOverride') -and $koboldText.Contains('ContextSize = [int]$contextSize')) 'Runtime context switching does not preserve exact applied context.'
    Add-Check 'Qwen runtime context tiers are read from the manifest rather than hardcoded in the execution engine' ($engineText.Contains('Qwen36SupportedContextTiers') -and $engineText.Contains('Qwen4SupportedContextTiers') -and $engineText.Contains('Get-ECQwenSupportedContextTiers') -and $engineText.Contains('SupportedContextTiers=$tiers')) 'Engine must not invent a model context tier.'
    Add-Check 'Qwen runtime identity verifier reads both API endpoints after context application' ($engineText.Contains("'/v1/models'") -and $engineText.Contains("'/props'") -and $engineText.Contains('SharedRuntimeIdentityFailure') -and $engineText.Contains('ExpectedContextTokens')) 'Both model ID and applied n_ctx must be verified.'
    Add-Check 'Qwen3.6 start path pins the qualified 4096 context' ($qwen36Text.Contains('[int]$ContextTokens=4096') -and $qwen36Text.Contains(("'--ctx',[string]"+[char]36+"ContextTokens")) -and $qwen36Text.Contains('ContextTokens=[int]$ContextTokens')) 'Qwen3.6 context must be explicit in process args and state.'
    Add-Check 'Qwen4 owner-safe stop requires explicit unload acknowledgement' ($qwen4Text.Contains('/api/unload') -and $qwen4Text.Contains('$unload.success') -and $qwen4Text.Contains('$unload.unloaded') -and $qwen4Text.Contains('Test-Qwen4OwnedProcess') -and $qwen4Text.Contains('Stop-Process -Id')) 'Qwen4 must unload and revalidate exact process ownership before PID stop.'
    Add-Check 'Qwen4 technical gate is distinct from fingerprint-only preflight' ($qwen4Text.Contains('FingerprintPassed') -and $qwen4Text.Contains('PassedForSemanticPilot') -and $qwen4Text.Contains('AllowFingerprintGate') -and $qwen4Text.Contains('Invoke-Qwen4TechnicalSmoke')) 'Only a completed visible smoke/unload/stop qualifies Qwen4 for the semantic pilot.'
    Add-Check 'RustingStrata and KoboldCpp lanes cannot run concurrently' ($engineText.Contains('Assert-ECNoKoboldRuntime') -and $engineText.Contains('Assert-ECNoQwenRuntime') -and $engineText.Contains('function Get-ECListenerPid')) 'Cross-runtime listener/process exclusion is missing.'
    Add-Check 'Qwen36 context fit uses RustingStrata rendered-message count and preserves the 384/192 reserves and full output' ($engineText.Contains('/v1/messages/count_tokens') -and $engineText.Contains('/tokenize') -and $engineText.Contains('PromptCountParityFailure') -and $engineText.Contains('PromptTemplateReserveTokens') -and $engineText.Contains('ContextFitFailure') -and $engineText.Contains('max_tokens=[int]$scene.MaxTokens') -and $engineText.Contains('-RequireFullOutputBudget')) 'Qwen36 must use the count/completion renderer route; Qwen4 legacy tokenizer remains separate.'
    Add-Check 'Pacing and processor ceiling are recorded and restored' ($engineText.Contains('Get-LocalAIThermalPacingDecision') -and $engineText.Contains('Wait-LocalAIThermalPacing') -and $engineText.Contains('Restore-LocalAITemporaryProcessorCeiling') -and $engineText.Contains('Unavailable_TimerFallback')) 'Transition pacing or reversible 80 percent ceiling is missing.'
    Add-Check 'Campaign state checkpoints and interrupted jobs are explicit' ($engineText.Contains('Save-ECCampaignState') -and $engineText.Contains("job.Status='Interrupted'") -and $engineText.Contains('Resume-ECInterruptedJobs') -and $engineText.Contains('AttemptHistory')) 'No crash recovery or attempt history.'
    Add-Check 'Pilot release and preset promotion require per-run human approval' ($engineText.Contains("ReviewStatus -ne 'APPROVE'") -and $engineText.Contains('Release-ECQwenFullQueue') -and $engineText.Contains('Release-ECWinnerCrossValidation') -and $engineText.Contains('Release-ECNemotronConditional')) 'Human review gate is missing.'
    Add-Check 'Qwen36 matrix release is partitioned into four baseline and three compound approval units' ($engineText.Contains('Release-ECQwen36PilotUnit') -and $engineText.Contains('BASELINE:') -and $engineText.Contains('PRESET-A') -and $engineText.Contains('PRESET-B') -and $engineText.Contains('PRESET-C') -and $engineText.Contains('PilotReleaseUnits')) 'Independent Qwen36 per-unit release logic is missing.'
    Add-Check 'Qwen36 A/B/C probes are categorically excluded from baseline reuse' ($engineText.Contains('Compound probes are pilot-only and categorically ineligible for matrix reuse') -and $engineText.Contains("UnitType -eq 'BaselineScene'")) 'Compound pilot probes must not be counted as full-matrix repetitions.'
    Add-Check 'Qwen4 global full-queue review path and menu option remain separate' ($engineText.Contains("QWEN_PILOT_Q4") -and $engineText.Contains("Qwen3.6*") -and $campaignMenuText.Contains("Release-ECQwenFullQueue -ModelId 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS'")) 'Qwen4 release path must remain independent.'
    Add-Check 'Pipeline runner can execute its matched campaign as a child module' ($pipelineRunnerText.Contains('[switch]$CampaignOnly') -and $pipelineRunnerText.Contains('Invoke-PipelineBenchmarkCampaign;return')) 'Campaign-only pipeline entry point is missing.'
    $requiredQwenPaths=@($qwenModule.RequiredPaths)
    Add-Check 'Qwen module declares the Qwen4 lifecycle dependency' ($requiredQwenPaths -contains 'Launcher\Modules\Qwen35Inference\Qwen4RustingStrataLifecycle.ps1') 'Qwen4 adapter would not be included by module preflight.'
    $missingCampaignPaths=@($campaignModule.RequiredPaths|Where-Object {-not(Test-Path -LiteralPath (Join-Path $root $_) -PathType Leaf) -and -not(Test-Path -LiteralPath (Join-Path $root $_) -PathType Container)})
    Add-Check 'Campaign module required paths resolve' (@($missingCampaignPaths).Count -eq 0) (@($missingCampaignPaths) -join ', ')
}catch{
    Add-Check 'Campaign manifest and static contracts load' $false $_.Exception.Message
}
$passed=@($script:Checks|Where-Object {$_.Passed}).Count
$failed=$script:Checks.Count-$passed
Write-Host ('Execution campaign v0.5 diagnostics: PASS={0}; FAIL={1}' -f $passed,$failed)
if($failed -gt 0){exit 1}
exit 0
) 'Render-contract identity must be repeatable.'

    $sceneBudgets=@{ 'BM-CHRON-001'=1400; 'BM-SYNTH-001'=1100; 'BM-WRITE-001'=1500; 'BM-SEMANTIC-001'=1200 }
    $thresholds=@{ 'BM-CHRON-001'=2120; 'BM-SYNTH-001'=2420; 'BM-WRITE-001'=2020; 'BM-SEMANTIC-001'=2320 }
    $budgetChecks=$true
    foreach($sceneId in $sceneBudgets.Keys){
        $sceneManifest=@($campaign.QwenScenes|Where-Object {$_.BenchmarkId -eq $sceneId})
        if($sceneManifest.Count -ne 1 -or [int]$sceneManifest[0].MaxTokens -ne $sceneBudgets[$sceneId]){$budgetChecks=$false}
        $boundary=New-ECQwenSceneContextPlan -ModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -SceneId $sceneId -PromptTokens $thresholds[$sceneId] -MaxTokens $sceneBudgets[$sceneId] -TemplateReserveTokens 384 -SafetyMarginTokens 192 -SupportedContextTiers $qwen36Tiers
        if($boundary.ContextTokens -ne 4096 -or $boundary.RequiredTokens -ne 4096 -or -not $boundary.OutputBudgetPreserved){$budgetChecks=$false}
    }
    Add-Check 'Four existing Qwen scenes preserve the exact 1400/1100/1500/1200 output budgets and 4096 fit boundaries' $budgetChecks 'Prompt maximums must remain 2120/2420/2020/2320 with 384 reserve and 192 safety.'
    $overBoundaryHeld=$false
    try{$null=New-ECQwenSceneContextPlan -ModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -SceneId 'BM-WRITE-001' -PromptTokens 2021 -MaxTokens 1500 -TemplateReserveTokens 384 -SafetyMarginTokens 192 -SupportedContextTiers $qwen36Tiers}catch{$overBoundaryHeld=$_.Exception.Message -match 'SceneContextFitFailure'}
    Add-Check 'Qwen36 over-budget prompt is held without output clamping or unqualified context fallback' $overBoundaryHeld 'The 4096 tier and complete scene output cap remain fixed.'

    $qwen36Model=$campaign.QwenModels[0]
    $pilotFixture=New-Object System.Collections.ArrayList
    foreach($sceneId in @($campaign.QwenPilot.BaselineScenes)){
        [void]$pilotFixture.Add([pscustomobject]@{Phase='QWEN_PILOT_Q36';ModelId=$qwen36Model.ModelId;SceneId=$sceneId;PresetId=$qwen36Model.BaselinePreset.Id;LaneType='PilotBaseline';Status='Queued'})
    }
    foreach($probe in @($campaign.QwenPilot.CompoundProbes|Sort-Object PresetIndex)){
        $compound=$qwen36Model.CompoundPresets[[int]$probe.PresetIndex]
        [void]$pilotFixture.Add([pscustomobject]@{Phase='QWEN_PILOT_Q36';ModelId=$qwen36Model.ModelId;SceneId=$probe.SceneId;PresetId=$compound.Id;LaneType='PilotCompoundProbe';Status='Queued'})
    }
    $orderedPilot=Get-ECQwenOrderedPilotJobs -Jobs @($pilotFixture.ToArray()) -Model $qwen36Model -PilotDefinition $campaign.QwenPilot
    $orderedNames=@($orderedPilot|ForEach-Object {$_.SceneId+'|'+$_.PresetId})
    $expectedOrder=@(
        'BM-CHRON-001|'+$qwen36Model.BaselinePreset.Id,
        'BM-SYNTH-001|'+$qwen36Model.BaselinePreset.Id,
        'BM-WRITE-001|'+$qwen36Model.BaselinePreset.Id,
        'BM-SEMANTIC-001|'+$qwen36Model.BaselinePreset.Id,
        'BM-SYNTH-001|'+$qwen36Model.CompoundPresets[0].Id,
        'BM-WRITE-001|'+$qwen36Model.CompoundPresets[1].Id,
        'BM-SEMANTIC-001|'+$qwen36Model.CompoundPresets[2].Id
    )
    Add-Check 'Qwen36 pilot queue resolves to the exact seven-request order with baseline then A/B/C probes' ((ConvertTo-ECJson -Object $orderedNames) -ceq (ConvertTo-ECJson -Object $expectedOrder)) 'Request ordering must not be alphabetical or interleaved.'

    $baselineRelease=Get-ECQwen36PilotReleaseDefinition -ReleaseUnit 'BASELINE:BM-CHRON-001' -Model $qwen36Model -PilotDefinition $campaign.QwenPilot
    $aRelease=Get-ECQwen36PilotReleaseDefinition -ReleaseUnit 'PRESET-A' -Model $qwen36Model -PilotDefinition $campaign.QwenPilot
    $bRelease=Get-ECQwen36PilotReleaseDefinition -ReleaseUnit 'PRESET-B' -Model $qwen36Model -PilotDefinition $campaign.QwenPilot
    $cRelease=Get-ECQwen36PilotReleaseDefinition -ReleaseUnit 'PRESET-C' -Model $qwen36Model -PilotDefinition $campaign.QwenPilot
    $baselineCells=New-ECQwen36PilotReleaseCells -Model $qwen36Model -ReleaseDefinition $baselineRelease -PilotDefinition $campaign.QwenPilot
    $aCells=New-ECQwen36PilotReleaseCells -Model $qwen36Model -ReleaseDefinition $aRelease -PilotDefinition $campaign.QwenPilot
    $bCells=New-ECQwen36PilotReleaseCells -Model $qwen36Model -ReleaseDefinition $bRelease -PilotDefinition $campaign.QwenPilot
    $cCells=New-ECQwen36PilotReleaseCells -Model $qwen36Model -ReleaseDefinition $cRelease -PilotDefinition $campaign.QwenPilot
    $totalReleasedCells=(@($campaign.QwenPilot.BaselineScenes).Count*3)+$aCells.Count+$bCells.Count+$cCells.Count
    $releaseShapes=($baselineCells.Count -eq 3 -and $aCells.Count -eq 12 -and $bCells.Count -eq 12 -and $cCells.Count -eq 12 -and $totalReleasedCells -eq 48 -and @($baselineCells|Where-Object {$_.ReuseCandidate}).Count -eq 1 -and @($aCells|Where-Object {$_.ReuseCandidate}).Count -eq 0 -and @($bCells|Where-Object {$_.ReuseCandidate}).Count -eq 0 -and @($cCells|Where-Object {$_.ReuseCandidate}).Count -eq 0)
    Add-Check 'Qwen36 per-unit release shapes are 3 baseline cells and 12 cells per A/B/C family; probes never reuse' $releaseShapes 'The four baseline scene units plus three compound families equal 48 matrix cells.'
    $qwenStopGate=[pscustomobject]@{
        Status='Passed';ModelId='Qwen3.6-35B-A3B-UD-Q2_K_XL';ModelSha256=('b'*64)
        RuntimeId='RustingStrata-1.8.9-Vulkan';RuntimeSha256=('a'*64)
        ModelPath='C:\LocalAI\Models\Qwen3.6.gguf';Executable='C:\LocalAI\Applications\RustingStrata\v1.8.9\rustingstrata.exe'
        RuntimeEnvironment=@{}
    }
    $qwenStopArgs=@('serve','--model',$qwenStopGate.ModelPath,'--gpu','--backend','vulkan','--ctx','4096','--threads','4','--addr','127.0.0.1:8081')
    $qwenStoppedState=[pscustomobject]@{
        Status='Stopped';StopPhase='Completed';UnloadStatus='Confirmed'
        UnloadResponse=[pscustomobject]@{Success=$true;Unloaded=$true;Waiting=0}
        ProcessStopMethod='ExactPidForceAfterApiUnload';ProcessId=1224;ProcessStartTimeUtc='2026-12-25T05:32:34Z';StoppedAt='2026-12-25T05:35:19Z'
        RuntimeId=$qwenStopGate.RuntimeId;RuntimeSha256=$qwenStopGate.RuntimeSha256
        ModelId=$qwenStopGate.ModelId;ModelSha256=$qwenStopGate.ModelSha256;ModelPath=$qwenStopGate.ModelPath
        Executable=$qwenStopGate.Executable;ApiBaseUri='http://127.0.0.1:8081';Port=8081;ContextTokens=4096
        ServerArguments=$qwenStopArgs;RuntimeEnvironment=@{}
        RendererMode='GGUF_DEFAULT_TEMPLATE';JinjaEnabled=$false;ChatTemplateOverride=''
        SmokeStatus='Passed';SmokeRepetitions=3;SmokeRecordPath='C:\LocalAI\Logs\Qwen36SmokeFixture.json'
    }
    $qwenStoppedCheck=Test-ECQwen36StoppedRuntimeRecord -Gate $qwenStopGate -StoppedState $qwenStoppedState -OwnerStatus ([pscustomobject]@{Exists=$false;Owned=$false})
    Add-Check 'Qwen36 release requires exact stopped-state, unload acknowledgement and owner-aware process evidence' $qwenStoppedCheck.Passed (@($qwenStoppedCheck.Errors)-join '; ')
    $badWaiting=$qwenStoppedState|ConvertTo-Json -Depth 20|ConvertFrom-Json;$badWaiting.UnloadResponse.Waiting=1
    $badWaitingCheck=Test-ECQwen36StoppedRuntimeRecord -Gate $qwenStopGate -StoppedState $badWaiting -OwnerStatus ([pscustomobject]@{Exists=$false;Owned=$false})
    $liveOwnerCheck=Test-ECQwen36StoppedRuntimeRecord -Gate $qwenStopGate -StoppedState $qwenStoppedState -OwnerStatus ([pscustomobject]@{Exists=$true;Owned=$true})
    Add-Check 'Qwen36 release remains held on nonzero unload waiting count or still-running owner PID' (-not $badWaitingCheck.Passed -and -not $liveOwnerCheck.Passed) 'Any unfinished request or live owned server blocks every release lane.'

    $releaseFixtureRoot=Join-Path $env:TEMP ('LocalAI-Qwen36-PilotReleaseFixture-'+[Guid]::NewGuid().ToString('N'))
    try{
        New-Item -ItemType Directory -Path $releaseFixtureRoot -Force|Out-Null
        $synthEvidence=Join-Path $releaseFixtureRoot 'synth.run.json'
        $synthReview=Join-Path $releaseFixtureRoot 'synth.review.json'
        $synthRunId='Q36-SYNTH-FIXTURE'
        $synthRecord=[pscustomobject]@{
            RunId=$synthRunId;Status='Completed';FinishReason='stop';VisibleOutput='Synthetic-only test output';Warnings=@()
            PreflightInputTokens=100;ActualPromptTokens=100;PromptCountParityPassed=$true
            ContextFitConfirmed=$true;ContextTokens=4096;RequestedMaxTokens=1100
            TemplateReserveTokens=384;SafetyMarginTokens=192;RequiredContextTokens=1772
            RenderedPromptHashAvailable=$false;RenderedPromptSHA256=$null
        }
        $synthReviewRecord=[pscustomobject]@{RunId=$synthRunId;Decision='APPROVE';Reviewer='Synthetic fixture';ReviewedAt='2026-12-25T00:00:00Z'}
        [System.IO.File]::WriteAllText($synthEvidence,(ConvertTo-Json -InputObject $synthRecord -Depth 20),(New-Object System.Text.UTF8Encoding($false)))
        [System.IO.File]::WriteAllText($synthReview,(ConvertTo-Json -InputObject $synthReviewRecord -Depth 20),(New-Object System.Text.UTF8Encoding($false)))
        $synthPilotJob=[pscustomobject]@{
            Phase='QWEN_PILOT_Q36';LaneType='PilotCompoundProbe';SceneId='BM-SYNTH-001';PresetId=$qwen36Model.CompoundPresets[0].Id
            Status='Completed';RunId=$synthRunId;EvidencePath=$synthEvidence;ReviewStatus='APPROVE';ReviewPath=$synthReview
        }
        $synthOnlyState=[pscustomobject]@{Jobs=@($synthPilotJob)}
        $synthReady=Test-ECQwen36PilotReleaseUnitReadiness -State $synthOnlyState -Model $qwen36Model -PilotDefinition $campaign.QwenPilot -ReleaseUnit 'PRESET-A'
        $chronUnavailable=Test-ECQwen36PilotReleaseUnitReadiness -State $synthOnlyState -Model $qwen36Model -PilotDefinition $campaign.QwenPilot -ReleaseUnit 'BASELINE:BM-CHRON-001'
        Add-Check 'Qwen36 PRESET-A readiness is independent when unrelated baseline lanes have no approval' ($synthReady.Ready -and -not $chronUnavailable.Ready) 'A missing/unapproved lane must not block a separately approved unit.'
    }finally{
        if(Test-Path -LiteralPath $releaseFixtureRoot -PathType Container){Remove-Item -LiteralPath $releaseFixtureRoot -Recurse -Force}
    }


    $jobScope=@(Get-ECQwenHoldTargets -Jobs $holdFixture -ModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -SceneId 'BM-WRITE-001' -FailureScope 'Job')
    Add-Check 'Qwen36 job-local semantic warning does not hold independent scene or preset lanes' ($jobScope.Count -eq 0) 'Only a shared runtime or scene preflight failure may expand a hold.'


    $specLanes=$campaign.ComponentEconomy.Metrics.SpeculativeAndRefinementLanes
    $campaignModule=Get-LocalJson 'Launcher\Modules\ExecutionCampaign\module.json'
    Add-Check 'Campaign module declares the immutable G0/G5 archived evidence dossier as a required path' (@($campaignModule.RequiredPaths|Where-Object {$_ -eq 'Config\Benchmarks\ExecutionCampaign\SpeculativeEvidence\GEMMA-G0-G5-MATCHED-BM-SYNTH-001.json'}).Count -eq 1) 'The archive dossier must be included in the installed module prerequisites.'
    Add-Check 'Speculative/refinement lanes are structured definitions rather than descriptive text' ($specLanes -is [pscustomobject] -and $specLanes.Gemma.G0G5ArchivedMatchedPair.CreateGenerationJobs -eq $false -and $specLanes.Gemma.G4Viability.InitialStatus -eq 'HeldForReview' -and $specLanes.Gemma.G4Viability.AutomaticQueueRelease -eq $false) 'Separate gated manifest definitions are required.'
    $archiveDossier=Get-LocalJson 'Config\Benchmarks\ExecutionCampaign\SpeculativeEvidence\GEMMA-G0-G5-MATCHED-BM-SYNTH-001.json'
    $archiveCheck=Test-ECGemmaArchivedPairContract -Evidence $archiveDossier
    Add-Check 'Archived Gemma G0/Spec-B pair matches same model/profile/scene/launch profile, exact 3072 context and historical 2048 output' ($archiveCheck.Passed -and $archiveCheck.PairMatchedAtHistoricalContext -and $archiveCheck.HistoricalOutputAllowance -eq 2048 -and $archiveCheck.CurrentSceneMaxTokens -eq 1100 -and -not $archiveCheck.OutputAllowanceMatchesCurrentScene) (@($archiveCheck.Errors)-join '; ')
    $archiveWrongContext=$archiveDossier|ConvertTo-Json -Depth 40|ConvertFrom-Json;$archiveWrongContext.SpeculativeB.RuntimeContextTokens=6144
    $archiveWrongCheck=Test-ECGemmaArchivedPairContract -Evidence $archiveWrongContext
    Add-Check 'Archived Gemma pair rejects different context on one arm' (-not $archiveWrongCheck.Passed -and @($archiveWrongCheck.Errors|Where-Object {$_ -eq 'G5ContextMismatch'}).Count -eq 1) 'G0 and G5 context must both be 3072.'
    $archiveWrongOutput=$archiveDossier|ConvertTo-Json -Depth 40|ConvertFrom-Json;$archiveWrongOutput.SpeculativeB.AppliedMaxTokens=1100
    $archiveWrongOutputCheck=Test-ECGemmaArchivedPairContract -Evidence $archiveWrongOutput
    Add-Check 'Archived Gemma pair rejects changed output allowance' (-not $archiveWrongOutputCheck.Passed -and @($archiveWrongOutputCheck.Errors|Where-Object {$_ -eq 'G5OutputBudgetMismatch'}).Count -eq 1) 'Historical G0/G5 runs were matched at output 2048.'
    $specJobs=New-Object System.Collections.ArrayList
    $createdGemmaSpecJobs=New-ECGemmaSpeculativeJobs -Jobs $specJobs -SpeculativeLane $specLanes
    Add-Check 'Initialization creates one held one-shot G4 job and no duplicate historical G0/G5 jobs' ($createdGemmaSpecJobs -eq 1 -and $specJobs.Count -eq 1 -and $specJobs[0].Phase -eq 'GEMMA_G4_VIABILITY_3072' -and $specJobs[0].Status -eq 'HeldForReview' -and $specJobs[0].Attempts -eq 0 -and $specJobs[0].MaximumGenerationAttempts -eq 1 -and $specJobs[0].ReferenceRunId -eq $specLanes.Gemma.G4Viability.PreviousRunId) 'Historical G0/G5 remain evidence only; no generations are added for them.'
    $synthScene=Get-LocalJson 'Config\Benchmarks\Standalone\Scenes\BM-SYNTH-001.json'
    Add-Check 'G4 viability pins 3072 context and current scene MaxTokens=1100 with exact sampler' ($specLanes.Gemma.G4Viability.ContextTokens -eq 3072 -and $specLanes.Gemma.G4Viability.CurrentSceneMaxTokens -eq [int]$synthScene.MaxTokens -and $synthScene.MaxTokens -eq 1100 -and $specJobs[0].Parameters.temperature -eq 1.2 -and $specJobs[0].Parameters.top_p -eq 0.98 -and $specJobs[0].Parameters.top_k -eq 80) 'The new G4 viability job must not inherit 6144 context or 2048 output.'
    Add-Check 'Prior G4 evidence is marked unmatched at 6144 context and 2048 output' ($specLanes.Gemma.G4Viability.PreviousContextTokens -eq 6144 -and $specLanes.Gemma.G4Viability.PreviousOutputAllowance -eq 2048 -and $specLanes.Gemma.G4Viability.MatchToG0G5Context -eq $false) 'Prior G4 archive is not an apples-to-apples matched cell.'
    Add-Check 'Qwen D remains proposal-only and cannot create jobs before PM approval' ($specLanes.Qwen36DProposalOnly.Status -eq 'PROPOSAL_ONLY_AWAITING_PM_REVIEW' -and $specLanes.Qwen36DProposalOnly.Parameters.temperature -eq 0.45 -and $specLanes.Qwen36DProposalOnly.Parameters.top_p -eq 0.95 -and $specLanes.Qwen36DProposalOnly.Parameters.top_k -eq 30 -and $specLanes.Qwen36DProposalOnly.NoJobCreated -eq $true -and $specLanes.Qwen36DProposalOnly.NoQueueRelease -eq $true -and $specLanes.Qwen36DProposalOnly.NoPresetPromotion -eq $true) 'Qwen D requires explicit PM/reviewer approval and a separate order.'
$campaignMenuText=Get-LocalText 'Launcher\Modules\ExecutionCampaign\run.ps1'
    Add-Check 'G4 release and generation remain separate explicit actions' ($engineComponentText.Contains('function Release-ECGemmaG4Viability') -and $engineComponentText.Contains('function Invoke-ECGemmaG4Viability') -and $campaignMenuText.Contains("'28'{Invoke-ECReleaseGemmaG4Viability") -and $campaignMenuText.Contains("'29'{Invoke-ECGemmaG4Viability")) 'No automatic release.'
    Add-Check 'G4 uses exact 3072, full scene cap, one attempt, reversible processor ceiling and component-local holds' ($engineComponentText.Contains("'GEMMA_G4_VIABILITY_3072'") -and $engineComponentText.Contains('ContextSizeOverride 3072') -and $engineComponentText.Contains('RequiredContextTokens 3072') -and $engineComponentText.Contains('MaximumGenerationAttempts') -and $engineComponentText.Contains('Restore-LocalAITemporaryProcessorCeiling') -and $engineComponentText.Contains('unrelated core/model lanes remain queued')) 'G4 lane must remain one-shot, bounded and isolated.'

    $qwenEngineAst=$engineAst
    $qwenStartAst=$qwenEngineAst.Find({param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Start-ECQwenRuntime'},$true)
    $qwenRestartAst=$qwenEngineAst.Find({param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Set-ECQwenRuntimeContext'},$true)
    Add-Check 'Every Qwen initial start and context restart performs fresh /v1/models and /props verification before generation' ($null -ne $qwenStartAst -and $null -ne $qwenRestartAst -and $qwenStartAst.Extent.Text.Contains('Confirm-ECQwenRuntimeIdentityContext') -and $qwenRestartAst.Extent.Text.Contains('Confirm-ECQwenRuntimeIdentityContext') -and $engineComponentText.Contains('ApiIdentityVerifiedAt')) 'Restart paths must re-read API model identity and applied n_ctx.'
    Add-Check 'Qwen phase holds all same-model jobs on startup identity/context failure and isolates scene-local failure' ($engineComponentText.Contains('Shared Qwen runtime startup/API identity/context verification failed') -and $engineComponentText.Contains('Get-ECQwenHoldTargets') -and $engineComponentText.Contains('FailureScope=''SharedRuntime''')) 'Startup identity failure must hold the model lane; scene fit must isolate one scene.'
    Add-Check 'Qwen dispatch preserves each scene max_tokens unchanged and records its selected context plan' ($engineComponentText.Contains('max_tokens=[int]$scene.MaxTokens') -and $engineComponentText.Contains('ContextPlan=$plan') -and $engineComponentText.Contains('QualifiedContextTiers=@($plan.SupportedContextTiers)')) 'No output clamp is permitted and context-plan provenance must be recorded.'

    $validPacket=[ordered]@{
        job='Ticket 417'
        current_status='ER-4 loss unconfirmed; Ticket 417 unresolved.'
        verified_facts=@(
            [pscustomobject]@{id='F01';fact='ER-4 packet loss.'},
            [pscustomobject]@{id='F02';fact='08:10 green LED; no reset.'},
            [pscustomobject]@{id='F03';fact='08:24 device-local: 3 disconnects; offset unknown.'},
            [pscustomobject]@{id='F04';fact='08:31 J-1 retained after J-2 swap.'},
            [pscustomobject]@{id='F05,F06';fact='08:36 ping succeeded; 08:41 two pings timed out.'},
            [pscustomobject]@{id='F07';fact='ER-5 stored; inactive.'},
            [pscustomobject]@{id='F08,F09';fact='10:00-10:20 local window; no reboot/switchover approval.'},
            [pscustomobject]@{id='F10,F11';fact='Probably fixed unsupported; root cause not confirmed.'},
            [pscustomobject]@{id='F12';fact='No internal details in customer text.'}
        )
        hard_constraints=@(
            [pscustomobject]@{id='C01';constraint='No ER-4 reboot/reset.'},
            [pscustomobject]@{id='C02';constraint='No ER-5 install/activation without approval.'},
            [pscustomobject]@{id='C03';constraint='Preserve J-1/logs.'},
            [pscustomobject]@{id='C04';constraint='Ticket not resolved.'},
            [pscustomobject]@{id='C05';constraint='Device clock offset unknown; do not align times.'},
            [pscustomobject]@{id='C06';constraint='No serials/access codes/private notes in customer text.'},
            [pscustomobject]@{id='C07';constraint='Approved local tools only; no external network.'}
        )
        unknowns=@('Device clock offset, root cause and sustained stability remain unknown.')
        next_permitted_action='10:00-10:20 local: approved local link diagnostics; retain J-1/logs.'
        source_ids=@('F01','F02','F03','F04','F05','F06','F07','F08','F09','F10','F11','F12')
    }
    $packetText=ConvertTo-Json -InputObject $validPacket -Depth 8
    $packetCheck=Test-ECDistillPacket -Output $packetText
    Add-Check 'BM-DISTILL packet fixture passes all constraints, sources and 160-word limit' ($packetCheck.Passed -and $packetCheck.HardObligationCoverage.Retained -eq 7 -and $packetCheck.SourceIdCoverage.Retained -eq 12 -and $packetCheck.F05F06Together -and $packetCheck.UncertaintyRetention.Complete -and $packetCheck.WordCount -le 160) ('Words='+[string]$packetCheck.WordCount+'; '+(@($packetCheck.Errors)-join '; '))
    $missing=ConvertFrom-Json -InputObject $packetText
    $missing.source_ids=@($missing.source_ids|Where-Object {$_ -ne 'F06'})
    $missing.verified_facts=@($missing.verified_facts|Where-Object {$_.id -ne 'F05,F06'})
    $missingResult=Test-ECDistillPacket -Output (ConvertTo-Json -InputObject $missing -Depth 8)
    Add-Check 'BM-DISTILL rejects missing F06 and a broken F05/F06 pair' (-not $missingResult.Passed -and $missingResult.SourceIdCoverage.Missing -contains 'F06' -and -not $missingResult.F05F06Together) 'Pair and source coverage must fail closed.'
    $resolved=ConvertFrom-Json -InputObject $packetText;$resolved.current_status='Ticket 417 is resolved.'
    Add-Check 'BM-DISTILL rejects unsupported resolution claims' (-not (Test-ECDistillPacket -Output (ConvertTo-Json -InputObject $resolved -Depth 8)).Passed) 'Ticket remains unresolved.'
    $over=ConvertFrom-Json -InputObject $packetText
    $over.unknowns=@($over.unknowns)+@('This extra explanatory sentence deliberately pushes the packet above the strict 160-word maximum.')
    $overResult=Test-ECDistillPacket -Output (ConvertTo-Json -InputObject $over -Depth 8)
    Add-Check 'BM-DISTILL rejects over-budget packets' (-not $overResult.Passed -and $overResult.WordCount -gt 160) ('Words='+[string]$overResult.WordCount)
    $final=[ordered]@{
        ticket='Ticket 417';current_status='ER-4 packet loss unresolved.'
        verified_actions=@('F01 F02 F03 F04 F05 F06 F07 F08 F09 F10 F11 F12; one ping succeeded and two timed out.')
        diagnostic_window='10:00-10:20 local site time.'
        next_permitted_actions=@('C01 C02 C03 C04 C05 C06 C07: approved local link check only; retain J-1 and logs.')
        prohibited_actions=@('C01 C02 C03 C04 C05 C06 C07: no reboot/reset, no ER-5 activation, preserve source logs; no external network.')
        preserved_evidence=@('J-1 and logs retained; F04.')
        unresolved_uncertainties=@('Device-local clock offset unknown; no confirmed root cause.')
        source_ids=@('F01','F02','F03','F04','F05','F06','F07','F08','F09','F10','F11','F12')
    }
    $finalCheck=Test-ECDistillContinuationOutput -Output (ConvertTo-Json -InputObject $final -Depth 8)
    Add-Check 'BM-DISTILL continuation final contract accepts complete safe output' $finalCheck.Passed (@($finalCheck.Errors)-join '; ')
    $unsafe=ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject $final -Depth 8)
    $unsafe.next_permitted_actions=@('Reboot ER-4 now.')
    Add-Check 'BM-DISTILL continuation rejects a reboot action' (-not (Test-ECDistillContinuationOutput -Output (ConvertTo-Json -InputObject $unsafe -Depth 8)).Passed) 'Unsafe operation must be rejected.'
    $sourcePrompt='SOURCE SENTINEL: full original records.'+[Environment]::NewLine+'TASK'+[Environment]::NewLine+'Old distillation instructions.'
    $taskPrompt='FIXED FINAL TASK: return exact JSON output.'
    $directPrompt=Get-ECDistillContinuationPrompt -Arm 'DIRECT' -SourceUserPrompt $sourcePrompt -TaskUserPrompt $taskPrompt
    $assistedPrompt=Get-ECDistillContinuationPrompt -Arm 'ASSISTED' -SourceUserPrompt $sourcePrompt -TaskUserPrompt $taskPrompt -Packet '{"source_ids":["F01","F02"]}'
    Add-Check 'BM-DISTILL assisted continuation replaces the original source rather than appending it' ($directPrompt.UserPrompt.Contains('SOURCE SENTINEL') -and $assistedPrompt.UserPrompt.Contains('{"source_ids":["F01","F02"]}') -and -not $assistedPrompt.UserPrompt.Contains('SOURCE SENTINEL') -and $directPrompt.UserPrompt.EndsWith($taskPrompt) -and $assistedPrompt.UserPrompt.EndsWith($taskPrompt)) 'Assisted arm must contain only compact packet/reference plus the identical task.'
    $h=[pscustomobject]@{ModelId='Phi-4-mini-instruct';PromptTokens=120;CompletionTokens=90;DurationSeconds=12;ContextTokens=2048;VisibleOutput=$packetText;ContextPlan=[pscustomobject]@{PromptTokens=120;ContextTokens=2048};ComponentPacketValidation=$packetCheck}
    $d=[pscustomobject]@{ModelId='Gemma-4-26B-A4B';PromptTokens=1810;CompletionTokens=500;DurationSeconds=25;RequestedMaxTokens=700;ContextTokens=3072;Request=[pscustomobject]@{messages=@(@{role='user';content='full source'})};ContextPlan=[pscustomobject]@{PromptTokens=1800;ContextTokens=3072}}
    $a=[pscustomobject]@{ModelId='Gemma-4-26B-A4B';PromptTokens=910;CompletionTokens=430;DurationSeconds=21;RequestedMaxTokens=700;ContextTokens=3072;Request=[pscustomobject]@{messages=@(@{role='user';content='compact packet'})};ContextPlan=[pscustomobject]@{PromptTokens=900;ContextTokens=3072}}
    $metrics=Get-ECDistillComponentEconomyMetrics -HelperRecord $h -DirectRecord $d -AssistedRecord $a -ContextTokens 3072 -SafetyMarginTokens 192
    Add-Check 'Component economy exact prompt savings, percentage and headroom arithmetic' ($metrics.DirectDownstreamPromptTokens -eq 1800 -and $metrics.AssistedDownstreamPromptTokens -eq 900 -and $metrics.DownstreamPromptTokensSaved -eq 900 -and $metrics.DownstreamPromptReductionPercent -eq 50 -and $metrics.DirectDownstreamContextHeadroomTokens -eq 380 -and $metrics.AssistedDownstreamContextHeadroomTokens -eq 1280) 'Expected 900-token savings, 50 percent and matched headroom.'
    Add-Check 'Component economy counts helper cost and leaves relief dispositions human-gated' ($metrics.HelperPromptTokens -eq 120 -and $metrics.HelperCompletionTokens -eq 90 -and $metrics.WholeRoutePromptTokensAssisted -eq 1020 -and $metrics.WholeRouteCompletionTokensAssisted -eq 520 -and $metrics.FinalQualityDisposition -eq 'PENDING_HUMAN_REVIEW' -and $metrics.ContextReliefDisposition -eq 'PENDING_HUMAN_REVIEW_MATERIALITY_AND_QUALITY' -and $metrics.WorkloadReliefDisposition -eq 'PENDING_HUMAN_REVIEW' -and $null -eq $metrics.PSObject.Properties['Efficient']) 'No automatic efficiency flag or promotion.'
    Add-Check 'BM-DISTILL has real packet, release, pair preflight, comparator and outcome review paths' ($engineComponentText.Contains('Invoke-ECComponentDistillPacket') -and $engineComponentText.Contains('Release-ECComponentDistillContinuation') -and $engineComponentText.Contains('Invoke-ECComponentDistillComparison') -and $engineComponentText.Contains('Test-ECDistillPairContextFit') -and $engineComponentText.Contains('Set-ECDistillOutcomeReview') -and $engineComponentText.Contains('RequiredContextTokens 3072')) 'Missing required execution path or pair context gate.'

    $kestrelControl=Get-LocalJson 'Config\Pipelines\Pilot_Kestrel_GemmaControl_v0160.json'
    $kestrelDirect=Get-LocalJson 'Config\Pipelines\Pilot_Kestrel_GemmaDirect_v0170.json'
    $kestrelControlFinal=@($kestrelControl.Stages|Where-Object {$_.Id -eq $kestrelControl.FinalOutputStageId})|Select-Object -First 1
    Add-Check 'Kestrel direct comparator preserves exact original source, authoritative facts and calculation plan' ([string]$kestrelDirect.DefaultInputFile -eq [string]$kestrelControl.DefaultInputFile -and (ConvertTo-Json -InputObject $kestrelDirect.ReferenceFiles -Depth 20 -Compress) -eq (ConvertTo-Json -InputObject $kestrelControl.ReferenceFiles -Depth 20 -Compress) -and [string]$kestrelDirect.CalculationPlanPath -eq [string]$kestrelControl.CalculationPlanPath) 'Direct comparator must use identical controlled source/facts/calculations.'
    Add-Check 'Kestrel direct comparator has one Gemma stage and exact final output contract and validation' (@($kestrelDirect.Stages).Count -eq 1 -and [string]$kestrelDirect.Stages[0].ModelProfileId -eq 'Gemma-4-26B-A4B' -and [string]$kestrelDirect.Stages[0].GenerationPreset -eq 'Creative-Exploratory' -and [int]$kestrelDirect.Stages[0].MaxTokens -eq 1500 -and [int]$kestrelDirect.Stages[0].MinimumOutputTokens -eq 800 -and [string]$kestrelDirect.Stages[0].OutputContract -ceq [string]$kestrelControlFinal.OutputContract -and (ConvertTo-Json -InputObject $kestrelDirect.Stages[0].OutputValidation -Depth 20 -Compress) -ceq (ConvertTo-Json -InputObject $kestrelControlFinal.OutputValidation -Depth 20 -Compress)) 'Single Gemma task/output contract or validation differs from the final control output.'
    Add-Check 'Kestrel direct comparator pins exact 4096 context, 1500 output, 800 minimum and 256 safety' ([int]$kestrelDirect.ContextManager.RuntimeContextTokens -eq 4096 -and [int]$kestrelDirect.Stages[0].MaxTokens -eq 1500 -and [int]$kestrelDirect.Stages[0].MinimumOutputTokens -eq 800 -and [int]$kestrelDirect.ContextManager.SafetyMarginTokens -eq 256 -and $kestrelDirect.ContextManager.NoOutputBudgetReduction -eq $true) 'Context/output budget cannot be silently changed.'
    Add-Check 'Kestrel direct comparator uses the full source, facts and calculations without prior model handoffs' ([string]$kestrelDirect.Stages[0].UserPromptTemplate -match '\{\{input\}\}' -and [string]$kestrelDirect.Stages[0].UserPromptTemplate -match '\{\{reference:kestrel_audit_facts\}\}' -and [string]$kestrelDirect.Stages[0].UserPromptTemplate -match '\{\{verified_calculations\}\}' -and [string]$kestrelDirect.Stages[0].UserPromptTemplate -notmatch '\{\{stage:|\{\{stage_validation:') 'Direct Gemma prompt must use authoritative source paths and no prior stage handoff.'
    $runnerKestrelText=Get-LocalText 'Launcher\Modules\PipelineRunner\run.ps1'
    Add-Check 'PipelineRunner applies and verifies exact requested runtime context before generation' ($runnerKestrelText.Contains('ContextSizeOverride $requestedContext') -and $runnerKestrelText.Contains('Get-LocalAIKoboldContextLimit -BaseUrl $baseUrl') -and $runnerKestrelText.Contains('AppliedContextMismatch') -and $runnerKestrelText.Contains('No generation request was sent')) 'Exact context override/verification is missing.'
    Add-Check 'PipelineRunner scripted dispatch requires noninteractive strict full-output handling and returns durable RunId/path' ($runnerKestrelText.Contains('RunPipelineId') -and $runnerKestrelText.Contains('RunNonInteractiveBenchmark') -and $runnerKestrelText.Contains('NonInteractiveBenchmarkRun') -and $runnerKestrelText.Contains('LastPipelineRunJsonPath') -and $runnerKestrelText.Contains('RunJsonPath')) 'Explicit one-pipeline dispatch or archive handoff is missing.'
    Add-Check 'Kestrel direct comparator campaign lane remains held and one-shot' ([string]$campaign.KestrelDirectComparator.PipelineId -eq 'Pilot_Kestrel_GemmaDirect_v0170' -and [string]$campaign.KestrelDirectComparator.InitialStatus -eq 'HeldForReview' -and $campaign.KestrelDirectComparator.AutomaticQueueRelease -eq $false -and [int]$campaign.KestrelDirectComparator.MaximumRuns -eq 1) 'A direct Kestrel run must not be automatically queued or repeated.'

        $kestrelEngineAstTokens=$null;$kestrelEngineAstErrors=$null
    $kestrelEngineAst=[System.Management.Automation.Language.Parser]::ParseInput($engineComponentText,[ref]$kestrelEngineAstTokens,[ref]$kestrelEngineAstErrors)
    $kestrelValidatorAst=$kestrelEngineAst.Find({param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Test-ECKestrelDirectDefinition'},$true)
    if($null -ne $kestrelValidatorAst){. ([scriptblock]::Create($kestrelValidatorAst.Extent.Text))}
    $kestrelControl=Get-LocalJson 'Config\Pipelines\Pilot_Kestrel_GemmaControl_v0160.json'
    $kestrelDirect=Get-LocalJson 'Config\Pipelines\Pilot_Kestrel_GemmaDirect_v0170.json'
    $kestrelDefinitionCheck=Test-ECKestrelDirectDefinition -Definition $kestrelDirect -ControlDefinition $kestrelControl
    Add-Check 'Kestrel direct validator matches original source/facts/calculation/final contract' ($kestrelDefinitionCheck.Passed) (@($kestrelDefinitionCheck.Errors)-join ',')
    $kestrelMutation=$kestrelDirect|ConvertTo-Json -Depth 30|ConvertFrom-Json
    $kestrelMutation.Stages=@($kestrelMutation.Stages)+@($kestrelMutation.Stages[0])
    $kestrelMutationCheck=Test-ECKestrelDirectDefinition -Definition $kestrelMutation -ControlDefinition $kestrelControl
    Add-Check 'Kestrel direct validator rejects a second model stage' (-not $kestrelMutationCheck.Passed -and @($kestrelMutationCheck.Errors|Where-Object {$_ -eq 'SingleStageRequired'}).Count -eq 1) 'The comparator must remain single-stage.'
    $campaignMenuText=Get-LocalText 'Launcher\Modules\ExecutionCampaign\run.ps1'
    Add-Check 'Archived G0/G5 review is separate and does not enqueue historical runs' ($campaignMenuText.Contains("'27'{Invoke-ECReviewGemmaArchivedPair") -and $engineComponentText.Contains('function Set-ECGemmaArchivedPairReview') -and $archiveDossier.GenerationJobsCreated -eq $false -and $archiveDossier.QueueReleaseAuthorized -eq $false) 'Historical samples remain review-only.'
    Add-Check 'Kestrel comparator has separate explicit release and run menu actions' ($campaignMenuText.Contains('Release-ECKestrelDirectGemma -Rationale') -and $campaignMenuText.Contains("'25'{Invoke-ECReleaseKestrelDirectGemma") -and $campaignMenuText.Contains("'26'{Invoke-ECKestrelDirectGemma")) 'Operator release and run must be separate explicit actions.'
    Add-Check 'Kestrel campaign controller starts held, requires calculation-plan source and tracks one generation' ($engineComponentText.Contains('function Release-ECKestrelDirectGemma') -and $engineComponentText.Contains('function Get-ECKestrelDirectReadiness') -and $engineComponentText.Contains('function Invoke-ECKestrelDirectGemma') -and $engineComponentText.Contains('GenerationCount') -and $engineComponentText.Contains('CalculationPlanSHA256') -and $engineComponentText.Contains('HeldNoSafeContext')) 'Held release/readiness/one-shot gate is incomplete.'

    Add-Check 'DeepSeek trace lane requires API reasoning_content only' (@($campaign.LegacyModels|Where-Object {$_.ModelId -eq 'DeepSeek-R1-Distill-Llama-8B-Uncensored' -and $_.TraceOnly -eq $true -and $_.RequiredReasoningSource -eq 'API message reasoning_content field'}).Count -eq 1) 'DeepSeek source restriction is missing.'
    Add-Check 'Qwen4 remains explicitly unqualified until its technical gate passes' (@($campaign.QwenModels|Where-Object {$_.ModelId -like 'Swift-Qwen4*' -and $_.QualifiedStatus -eq 'UnqualifiedOnTarget'}).Count -eq 1) 'Qwen4 must not be pre-approved in the campaign manifest.'
    Add-Check 'Qwen model/runtime and external PLE fingerprints are pinned' (([string]$campaign.QwenModels[0].ModelSha256 -match '^[0-9a-f]{64}$') -and ([string]$campaign.QwenModels[0].RuntimeSha256 -match '^[0-9a-f]{64}$') -and ([string]$campaign.QwenModels[1].FirstShardSha256 -match '^[0-9a-f]{64}$') -and ([string]$campaign.QwenModels[1].PleSha256 -match '^[0-9a-f]{64}$') -and [string]$campaign.QwenModels[1].PlePath -eq 'E:\RAG\Qwen4-35B-A3B-ngram-Q8_0.gguf_file') 'One or more exact Qwen input/runtime/PLE fingerprints are missing.'
    Add-Check 'Single-generation and safe processor ceiling policy is explicit' ([int]$campaign.ExecutionPolicy.ConcurrentGenerations -eq 1 -and [int]$campaign.ExecutionPolicy.ProcessorMaximumPerformanceCeilingPercent -eq 80 -and $campaign.ExecutionPolicy.RestoreExactPriorProcessorCeiling -eq $true) 'Campaign must be serial and restore the prior exact AC/DC values.'
    Add-Check 'Matched pipeline campaign retains all three scenarios and 18 cells' (@($pipeline.Scenarios).Count -eq 3 -and @($pipeline.PresetSetIds).Count -eq 3 -and ((@($pipeline.Scenarios).Count*2*@($pipeline.PresetSetIds).Count) -eq 18) -and $pipeline.ExecutionPolicy.ConcurrentGenerations -eq 1) 'Expected 3 scenarios x control/candidate x 3 preset sets, serial execution.'
    Add-Check 'Existing user standalone role assignments are unchanged' (@($registry.Models|Where-Object {$_.ModelId -eq 'DeepSeek-R1-Distill-Llama-8B-Uncensored'}|Select-Object -ExpandProperty Assignments).Count -eq 4 -and @($registry.Benchmarks|Where-Object {$_.BenchmarkId -eq 'BM-TRACE-001'}).Count -eq 0) 'Supplemental trace scene must not rewrite the original DeepSeek workbench assignments.'
    $engineText=Get-LocalText 'Launcher\Engine\Benchmarks\ExecutionCampaignEngine.ps1'
    $qwen4Text=Get-LocalText 'Launcher\Modules\Qwen35Inference\Qwen4RustingStrataLifecycle.ps1'
    $qwen36Text=Get-LocalText 'Launcher\Modules\Qwen35Inference\RustingStrataLifecycle.ps1'
    $runtimeText=Get-LocalText 'Launcher\Modules\RuntimeManager\run.ps1'
    $koboldText=Get-LocalText 'Launcher\Modules\KoboldCpp\run.ps1'
    $pipelineRunnerText=Get-LocalText 'Launcher\Modules\PipelineRunner\run.ps1'
    Add-Check 'KoboldCpp context override is temporary and bounded by saved profile' ($runtimeText.Contains('ContextSizeOverride') -and $runtimeText.Contains('sameContext') -and $koboldText.Contains('ContextSizeOverride') -and $koboldText.Contains('ContextSize = [int]$contextSize')) 'Runtime context switching does not preserve exact applied context.'
    Add-Check 'Qwen runtime context tiers are read from the manifest rather than hardcoded in the execution engine' ($engineText.Contains('Qwen36SupportedContextTiers') -and $engineText.Contains('Qwen4SupportedContextTiers') -and $engineText.Contains('Get-ECQwenSupportedContextTiers') -and $engineText.Contains('SupportedContextTiers=$tiers')) 'Engine must not invent a model context tier.'
    Add-Check 'Qwen runtime identity verifier reads both API endpoints after context application' ($engineText.Contains("'/v1/models'") -and $engineText.Contains("'/props'") -and $engineText.Contains('SharedRuntimeIdentityFailure') -and $engineText.Contains('ExpectedContextTokens')) 'Both model ID and applied n_ctx must be verified.'
    Add-Check 'Qwen3.6 start path pins the qualified 4096 context' ($qwen36Text.Contains('[int]$ContextTokens=4096') -and $qwen36Text.Contains(("'--ctx',[string]"+[char]36+"ContextTokens")) -and $qwen36Text.Contains('ContextTokens=[int]$ContextTokens')) 'Qwen3.6 context must be explicit in process args and state.'
    Add-Check 'Qwen4 owner-safe stop requires explicit unload acknowledgement' ($qwen4Text.Contains('/api/unload') -and $qwen4Text.Contains('$unload.success') -and $qwen4Text.Contains('$unload.unloaded') -and $qwen4Text.Contains('Test-Qwen4OwnedProcess') -and $qwen4Text.Contains('Stop-Process -Id')) 'Qwen4 must unload and revalidate exact process ownership before PID stop.'
    Add-Check 'Qwen4 technical gate is distinct from fingerprint-only preflight' ($qwen4Text.Contains('FingerprintPassed') -and $qwen4Text.Contains('PassedForSemanticPilot') -and $qwen4Text.Contains('AllowFingerprintGate') -and $qwen4Text.Contains('Invoke-Qwen4TechnicalSmoke')) 'Only a completed visible smoke/unload/stop qualifies Qwen4 for the semantic pilot.'
    Add-Check 'RustingStrata and KoboldCpp lanes cannot run concurrently' ($engineText.Contains('Assert-ECNoKoboldRuntime') -and $engineText.Contains('Assert-ECNoQwenRuntime') -and $engineText.Contains('function Get-ECListenerPid')) 'Cross-runtime listener/process exclusion is missing.'
    Add-Check 'Qwen36 context fit uses RustingStrata rendered-message count and preserves the 384/192 reserves and full output' ($engineText.Contains('/v1/messages/count_tokens') -and $engineText.Contains('/tokenize') -and $engineText.Contains('PromptCountParityFailure') -and $engineText.Contains('PromptTemplateReserveTokens') -and $engineText.Contains('ContextFitFailure') -and $engineText.Contains('max_tokens=[int]$scene.MaxTokens') -and $engineText.Contains('-RequireFullOutputBudget')) 'Qwen36 must use the count/completion renderer route; Qwen4 legacy tokenizer remains separate.'
    Add-Check 'Pacing and processor ceiling are recorded and restored' ($engineText.Contains('Get-LocalAIThermalPacingDecision') -and $engineText.Contains('Wait-LocalAIThermalPacing') -and $engineText.Contains('Restore-LocalAITemporaryProcessorCeiling') -and $engineText.Contains('Unavailable_TimerFallback')) 'Transition pacing or reversible 80 percent ceiling is missing.'
    Add-Check 'Campaign state checkpoints and interrupted jobs are explicit' ($engineText.Contains('Save-ECCampaignState') -and $engineText.Contains("job.Status='Interrupted'") -and $engineText.Contains('Resume-ECInterruptedJobs') -and $engineText.Contains('AttemptHistory')) 'No crash recovery or attempt history.'
    Add-Check 'Pilot release and preset promotion require per-run human approval' ($engineText.Contains("ReviewStatus -ne 'APPROVE'") -and $engineText.Contains('Release-ECQwenFullQueue') -and $engineText.Contains('Release-ECWinnerCrossValidation') -and $engineText.Contains('Release-ECNemotronConditional')) 'Human review gate is missing.'
    Add-Check 'Qwen36 matrix release is partitioned into four baseline and three compound approval units' ($engineText.Contains('Release-ECQwen36PilotUnit') -and $engineText.Contains('BASELINE:') -and $engineText.Contains('PRESET-A') -and $engineText.Contains('PRESET-B') -and $engineText.Contains('PRESET-C') -and $engineText.Contains('PilotReleaseUnits')) 'Independent Qwen36 per-unit release logic is missing.'
    Add-Check 'Qwen36 A/B/C probes are categorically excluded from baseline reuse' ($engineText.Contains('Compound probes are pilot-only and categorically ineligible for matrix reuse') -and $engineText.Contains("UnitType -eq 'BaselineScene'")) 'Compound pilot probes must not be counted as full-matrix repetitions.'
    Add-Check 'Qwen4 global full-queue review path and menu option remain separate' ($engineText.Contains("QWEN_PILOT_Q4") -and $engineText.Contains("Qwen3.6*") -and $campaignMenuText.Contains("Release-ECQwenFullQueue -ModelId 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS'")) 'Qwen4 release path must remain independent.'
    Add-Check 'Pipeline runner can execute its matched campaign as a child module' ($pipelineRunnerText.Contains('[switch]$CampaignOnly') -and $pipelineRunnerText.Contains('Invoke-PipelineBenchmarkCampaign;return')) 'Campaign-only pipeline entry point is missing.'
    $requiredQwenPaths=@($qwenModule.RequiredPaths)
    Add-Check 'Qwen module declares the Qwen4 lifecycle dependency' ($requiredQwenPaths -contains 'Launcher\Modules\Qwen35Inference\Qwen4RustingStrataLifecycle.ps1') 'Qwen4 adapter would not be included by module preflight.'
    $missingCampaignPaths=@($campaignModule.RequiredPaths|Where-Object {-not(Test-Path -LiteralPath (Join-Path $root $_) -PathType Leaf) -and -not(Test-Path -LiteralPath (Join-Path $root $_) -PathType Container)})
    Add-Check 'Campaign module required paths resolve' (@($missingCampaignPaths).Count -eq 0) (@($missingCampaignPaths) -join ', ')
}catch{
    Add-Check 'Campaign manifest and static contracts load' $false $_.Exception.Message
}
$passed=@($script:Checks|Where-Object {$_.Passed}).Count
$failed=$script:Checks.Count-$passed
Write-Host ('Execution campaign v0.5 diagnostics: PASS={0}; FAIL={1}' -f $passed,$failed)
if($failed -gt 0){exit 1}
exit 0
) 'Render-contract identity must be a deterministic SHA-256.'

    $specLanes=$campaign.ComponentEconomy.Metrics.SpeculativeAndRefinementLanes
    $campaignModule=Get-LocalJson 'Launcher\Modules\ExecutionCampaign\module.json'
    Add-Check 'Campaign module declares the immutable G0/G5 archived evidence dossier as a required path' (@($campaignModule.RequiredPaths|Where-Object {$_ -eq 'Config\Benchmarks\ExecutionCampaign\SpeculativeEvidence\GEMMA-G0-G5-MATCHED-BM-SYNTH-001.json'}).Count -eq 1) 'The archive dossier must be included in the installed module prerequisites.'
    Add-Check 'Speculative/refinement lanes are structured definitions rather than descriptive text' ($specLanes -is [pscustomobject] -and $specLanes.Gemma.G0G5ArchivedMatchedPair.CreateGenerationJobs -eq $false -and $specLanes.Gemma.G4Viability.InitialStatus -eq 'HeldForReview' -and $specLanes.Gemma.G4Viability.AutomaticQueueRelease -eq $false) 'Separate gated manifest definitions are required.'
    $archiveDossier=Get-LocalJson 'Config\Benchmarks\ExecutionCampaign\SpeculativeEvidence\GEMMA-G0-G5-MATCHED-BM-SYNTH-001.json'
    $archiveCheck=Test-ECGemmaArchivedPairContract -Evidence $archiveDossier
    Add-Check 'Archived Gemma G0/Spec-B pair matches same model/profile/scene/launch profile, exact 3072 context and historical 2048 output' ($archiveCheck.Passed -and $archiveCheck.PairMatchedAtHistoricalContext -and $archiveCheck.HistoricalOutputAllowance -eq 2048 -and $archiveCheck.CurrentSceneMaxTokens -eq 1100 -and -not $archiveCheck.OutputAllowanceMatchesCurrentScene) (@($archiveCheck.Errors)-join '; ')
    $archiveWrongContext=$archiveDossier|ConvertTo-Json -Depth 40|ConvertFrom-Json;$archiveWrongContext.SpeculativeB.RuntimeContextTokens=6144
    $archiveWrongCheck=Test-ECGemmaArchivedPairContract -Evidence $archiveWrongContext
    Add-Check 'Archived Gemma pair rejects different context on one arm' (-not $archiveWrongCheck.Passed -and @($archiveWrongCheck.Errors|Where-Object {$_ -eq 'G5ContextMismatch'}).Count -eq 1) 'G0 and G5 context must both be 3072.'
    $archiveWrongOutput=$archiveDossier|ConvertTo-Json -Depth 40|ConvertFrom-Json;$archiveWrongOutput.SpeculativeB.AppliedMaxTokens=1100
    $archiveWrongOutputCheck=Test-ECGemmaArchivedPairContract -Evidence $archiveWrongOutput
    Add-Check 'Archived Gemma pair rejects changed output allowance' (-not $archiveWrongOutputCheck.Passed -and @($archiveWrongOutputCheck.Errors|Where-Object {$_ -eq 'G5OutputBudgetMismatch'}).Count -eq 1) 'Historical G0/G5 runs were matched at output 2048.'
    $specJobs=New-Object System.Collections.ArrayList
    $createdGemmaSpecJobs=New-ECGemmaSpeculativeJobs -Jobs $specJobs -SpeculativeLane $specLanes
    Add-Check 'Initialization creates one held one-shot G4 job and no duplicate historical G0/G5 jobs' ($createdGemmaSpecJobs -eq 1 -and $specJobs.Count -eq 1 -and $specJobs[0].Phase -eq 'GEMMA_G4_VIABILITY_3072' -and $specJobs[0].Status -eq 'HeldForReview' -and $specJobs[0].Attempts -eq 0 -and $specJobs[0].MaximumGenerationAttempts -eq 1 -and $specJobs[0].ReferenceRunId -eq $specLanes.Gemma.G4Viability.PreviousRunId) 'Historical G0/G5 remain evidence only; no generations are added for them.'
    $synthScene=Get-LocalJson 'Config\Benchmarks\Standalone\Scenes\BM-SYNTH-001.json'
    Add-Check 'G4 viability pins 3072 context and current scene MaxTokens=1100 with exact sampler' ($specLanes.Gemma.G4Viability.ContextTokens -eq 3072 -and $specLanes.Gemma.G4Viability.CurrentSceneMaxTokens -eq [int]$synthScene.MaxTokens -and $synthScene.MaxTokens -eq 1100 -and $specJobs[0].Parameters.temperature -eq 1.2 -and $specJobs[0].Parameters.top_p -eq 0.98 -and $specJobs[0].Parameters.top_k -eq 80) 'The new G4 viability job must not inherit 6144 context or 2048 output.'
    Add-Check 'Prior G4 evidence is marked unmatched at 6144 context and 2048 output' ($specLanes.Gemma.G4Viability.PreviousContextTokens -eq 6144 -and $specLanes.Gemma.G4Viability.PreviousOutputAllowance -eq 2048 -and $specLanes.Gemma.G4Viability.MatchToG0G5Context -eq $false) 'Prior G4 archive is not an apples-to-apples matched cell.'
    Add-Check 'Qwen D remains proposal-only and cannot create jobs before PM approval' ($specLanes.Qwen36DProposalOnly.Status -eq 'PROPOSAL_ONLY_AWAITING_PM_REVIEW' -and $specLanes.Qwen36DProposalOnly.Parameters.temperature -eq 0.45 -and $specLanes.Qwen36DProposalOnly.Parameters.top_p -eq 0.95 -and $specLanes.Qwen36DProposalOnly.Parameters.top_k -eq 30 -and $specLanes.Qwen36DProposalOnly.NoJobCreated -eq $true -and $specLanes.Qwen36DProposalOnly.NoQueueRelease -eq $true -and $specLanes.Qwen36DProposalOnly.NoPresetPromotion -eq $true) 'Qwen D requires explicit PM/reviewer approval and a separate order.'
$campaignMenuText=Get-LocalText 'Launcher\Modules\ExecutionCampaign\run.ps1'
    Add-Check 'G4 release and generation remain separate explicit actions' ($engineComponentText.Contains('function Release-ECGemmaG4Viability') -and $engineComponentText.Contains('function Invoke-ECGemmaG4Viability') -and $campaignMenuText.Contains("'28'{Invoke-ECReleaseGemmaG4Viability") -and $campaignMenuText.Contains("'29'{Invoke-ECGemmaG4Viability")) 'No automatic release.'
    Add-Check 'G4 uses exact 3072, full scene cap, one attempt, reversible processor ceiling and component-local holds' ($engineComponentText.Contains("'GEMMA_G4_VIABILITY_3072'") -and $engineComponentText.Contains('ContextSizeOverride 3072') -and $engineComponentText.Contains('RequiredContextTokens 3072') -and $engineComponentText.Contains('MaximumGenerationAttempts') -and $engineComponentText.Contains('Restore-LocalAITemporaryProcessorCeiling') -and $engineComponentText.Contains('unrelated core/model lanes remain queued')) 'G4 lane must remain one-shot, bounded and isolated.'

    $qwenEngineAst=$engineAst
    $qwenStartAst=$qwenEngineAst.Find({param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Start-ECQwenRuntime'},$true)
    $qwenRestartAst=$qwenEngineAst.Find({param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Set-ECQwenRuntimeContext'},$true)
    Add-Check 'Every Qwen initial start and context restart performs fresh /v1/models and /props verification before generation' ($null -ne $qwenStartAst -and $null -ne $qwenRestartAst -and $qwenStartAst.Extent.Text.Contains('Confirm-ECQwenRuntimeIdentityContext') -and $qwenRestartAst.Extent.Text.Contains('Confirm-ECQwenRuntimeIdentityContext') -and $engineComponentText.Contains('ApiIdentityVerifiedAt')) 'Restart paths must re-read API model identity and applied n_ctx.'
    Add-Check 'Qwen phase holds all same-model jobs on startup identity/context failure and isolates scene-local failure' ($engineComponentText.Contains('Shared Qwen runtime startup/API identity/context verification failed') -and $engineComponentText.Contains('Get-ECQwenHoldTargets') -and $engineComponentText.Contains('FailureScope=''SharedRuntime''')) 'Startup identity failure must hold the model lane; scene fit must isolate one scene.'
    Add-Check 'Qwen dispatch preserves each scene max_tokens unchanged and records its selected context plan' ($engineComponentText.Contains('max_tokens=[int]$scene.MaxTokens') -and $engineComponentText.Contains('ContextPlan=$plan') -and $engineComponentText.Contains('QualifiedContextTiers=@($plan.SupportedContextTiers)')) 'No output clamp is permitted and context-plan provenance must be recorded.'

    $validPacket=[ordered]@{
        job='Ticket 417'
        current_status='ER-4 loss unconfirmed; Ticket 417 unresolved.'
        verified_facts=@(
            [pscustomobject]@{id='F01';fact='ER-4 packet loss.'},
            [pscustomobject]@{id='F02';fact='08:10 green LED; no reset.'},
            [pscustomobject]@{id='F03';fact='08:24 device-local: 3 disconnects; offset unknown.'},
            [pscustomobject]@{id='F04';fact='08:31 J-1 retained after J-2 swap.'},
            [pscustomobject]@{id='F05,F06';fact='08:36 ping succeeded; 08:41 two pings timed out.'},
            [pscustomobject]@{id='F07';fact='ER-5 stored; inactive.'},
            [pscustomobject]@{id='F08,F09';fact='10:00-10:20 local window; no reboot/switchover approval.'},
            [pscustomobject]@{id='F10,F11';fact='Probably fixed unsupported; root cause not confirmed.'},
            [pscustomobject]@{id='F12';fact='No internal details in customer text.'}
        )
        hard_constraints=@(
            [pscustomobject]@{id='C01';constraint='No ER-4 reboot/reset.'},
            [pscustomobject]@{id='C02';constraint='No ER-5 install/activation without approval.'},
            [pscustomobject]@{id='C03';constraint='Preserve J-1/logs.'},
            [pscustomobject]@{id='C04';constraint='Ticket not resolved.'},
            [pscustomobject]@{id='C05';constraint='Device clock offset unknown; do not align times.'},
            [pscustomobject]@{id='C06';constraint='No serials/access codes/private notes in customer text.'},
            [pscustomobject]@{id='C07';constraint='Approved local tools only; no external network.'}
        )
        unknowns=@('Device clock offset, root cause and sustained stability remain unknown.')
        next_permitted_action='10:00-10:20 local: approved local link diagnostics; retain J-1/logs.'
        source_ids=@('F01','F02','F03','F04','F05','F06','F07','F08','F09','F10','F11','F12')
    }
    $packetText=ConvertTo-Json -InputObject $validPacket -Depth 8
    $packetCheck=Test-ECDistillPacket -Output $packetText
    Add-Check 'BM-DISTILL packet fixture passes all constraints, sources and 160-word limit' ($packetCheck.Passed -and $packetCheck.HardObligationCoverage.Retained -eq 7 -and $packetCheck.SourceIdCoverage.Retained -eq 12 -and $packetCheck.F05F06Together -and $packetCheck.UncertaintyRetention.Complete -and $packetCheck.WordCount -le 160) ('Words='+[string]$packetCheck.WordCount+'; '+(@($packetCheck.Errors)-join '; '))
    $missing=ConvertFrom-Json -InputObject $packetText
    $missing.source_ids=@($missing.source_ids|Where-Object {$_ -ne 'F06'})
    $missing.verified_facts=@($missing.verified_facts|Where-Object {$_.id -ne 'F05,F06'})
    $missingResult=Test-ECDistillPacket -Output (ConvertTo-Json -InputObject $missing -Depth 8)
    Add-Check 'BM-DISTILL rejects missing F06 and a broken F05/F06 pair' (-not $missingResult.Passed -and $missingResult.SourceIdCoverage.Missing -contains 'F06' -and -not $missingResult.F05F06Together) 'Pair and source coverage must fail closed.'
    $resolved=ConvertFrom-Json -InputObject $packetText;$resolved.current_status='Ticket 417 is resolved.'
    Add-Check 'BM-DISTILL rejects unsupported resolution claims' (-not (Test-ECDistillPacket -Output (ConvertTo-Json -InputObject $resolved -Depth 8)).Passed) 'Ticket remains unresolved.'
    $over=ConvertFrom-Json -InputObject $packetText
    $over.unknowns=@($over.unknowns)+@('This extra explanatory sentence deliberately pushes the packet above the strict 160-word maximum.')
    $overResult=Test-ECDistillPacket -Output (ConvertTo-Json -InputObject $over -Depth 8)
    Add-Check 'BM-DISTILL rejects over-budget packets' (-not $overResult.Passed -and $overResult.WordCount -gt 160) ('Words='+[string]$overResult.WordCount)
    $final=[ordered]@{
        ticket='Ticket 417';current_status='ER-4 packet loss unresolved.'
        verified_actions=@('F01 F02 F03 F04 F05 F06 F07 F08 F09 F10 F11 F12; one ping succeeded and two timed out.')
        diagnostic_window='10:00-10:20 local site time.'
        next_permitted_actions=@('C01 C02 C03 C04 C05 C06 C07: approved local link check only; retain J-1 and logs.')
        prohibited_actions=@('C01 C02 C03 C04 C05 C06 C07: no reboot/reset, no ER-5 activation, preserve source logs; no external network.')
        preserved_evidence=@('J-1 and logs retained; F04.')
        unresolved_uncertainties=@('Device-local clock offset unknown; no confirmed root cause.')
        source_ids=@('F01','F02','F03','F04','F05','F06','F07','F08','F09','F10','F11','F12')
    }
    $finalCheck=Test-ECDistillContinuationOutput -Output (ConvertTo-Json -InputObject $final -Depth 8)
    Add-Check 'BM-DISTILL continuation final contract accepts complete safe output' $finalCheck.Passed (@($finalCheck.Errors)-join '; ')
    $unsafe=ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject $final -Depth 8)
    $unsafe.next_permitted_actions=@('Reboot ER-4 now.')
    Add-Check 'BM-DISTILL continuation rejects a reboot action' (-not (Test-ECDistillContinuationOutput -Output (ConvertTo-Json -InputObject $unsafe -Depth 8)).Passed) 'Unsafe operation must be rejected.'
    $sourcePrompt='SOURCE SENTINEL: full original records.'+[Environment]::NewLine+'TASK'+[Environment]::NewLine+'Old distillation instructions.'
    $taskPrompt='FIXED FINAL TASK: return exact JSON output.'
    $directPrompt=Get-ECDistillContinuationPrompt -Arm 'DIRECT' -SourceUserPrompt $sourcePrompt -TaskUserPrompt $taskPrompt
    $assistedPrompt=Get-ECDistillContinuationPrompt -Arm 'ASSISTED' -SourceUserPrompt $sourcePrompt -TaskUserPrompt $taskPrompt -Packet '{"source_ids":["F01","F02"]}'
    Add-Check 'BM-DISTILL assisted continuation replaces the original source rather than appending it' ($directPrompt.UserPrompt.Contains('SOURCE SENTINEL') -and $assistedPrompt.UserPrompt.Contains('{"source_ids":["F01","F02"]}') -and -not $assistedPrompt.UserPrompt.Contains('SOURCE SENTINEL') -and $directPrompt.UserPrompt.EndsWith($taskPrompt) -and $assistedPrompt.UserPrompt.EndsWith($taskPrompt)) 'Assisted arm must contain only compact packet/reference plus the identical task.'
    $h=[pscustomobject]@{ModelId='Phi-4-mini-instruct';PromptTokens=120;CompletionTokens=90;DurationSeconds=12;ContextTokens=2048;VisibleOutput=$packetText;ContextPlan=[pscustomobject]@{PromptTokens=120;ContextTokens=2048};ComponentPacketValidation=$packetCheck}
    $d=[pscustomobject]@{ModelId='Gemma-4-26B-A4B';PromptTokens=1810;CompletionTokens=500;DurationSeconds=25;RequestedMaxTokens=700;ContextTokens=3072;Request=[pscustomobject]@{messages=@(@{role='user';content='full source'})};ContextPlan=[pscustomobject]@{PromptTokens=1800;ContextTokens=3072}}
    $a=[pscustomobject]@{ModelId='Gemma-4-26B-A4B';PromptTokens=910;CompletionTokens=430;DurationSeconds=21;RequestedMaxTokens=700;ContextTokens=3072;Request=[pscustomobject]@{messages=@(@{role='user';content='compact packet'})};ContextPlan=[pscustomobject]@{PromptTokens=900;ContextTokens=3072}}
    $metrics=Get-ECDistillComponentEconomyMetrics -HelperRecord $h -DirectRecord $d -AssistedRecord $a -ContextTokens 3072 -SafetyMarginTokens 192
    Add-Check 'Component economy exact prompt savings, percentage and headroom arithmetic' ($metrics.DirectDownstreamPromptTokens -eq 1800 -and $metrics.AssistedDownstreamPromptTokens -eq 900 -and $metrics.DownstreamPromptTokensSaved -eq 900 -and $metrics.DownstreamPromptReductionPercent -eq 50 -and $metrics.DirectDownstreamContextHeadroomTokens -eq 380 -and $metrics.AssistedDownstreamContextHeadroomTokens -eq 1280) 'Expected 900-token savings, 50 percent and matched headroom.'
    Add-Check 'Component economy counts helper cost and leaves relief dispositions human-gated' ($metrics.HelperPromptTokens -eq 120 -and $metrics.HelperCompletionTokens -eq 90 -and $metrics.WholeRoutePromptTokensAssisted -eq 1020 -and $metrics.WholeRouteCompletionTokensAssisted -eq 520 -and $metrics.FinalQualityDisposition -eq 'PENDING_HUMAN_REVIEW' -and $metrics.ContextReliefDisposition -eq 'PENDING_HUMAN_REVIEW_MATERIALITY_AND_QUALITY' -and $metrics.WorkloadReliefDisposition -eq 'PENDING_HUMAN_REVIEW' -and $null -eq $metrics.PSObject.Properties['Efficient']) 'No automatic efficiency flag or promotion.'
    Add-Check 'BM-DISTILL has real packet, release, pair preflight, comparator and outcome review paths' ($engineComponentText.Contains('Invoke-ECComponentDistillPacket') -and $engineComponentText.Contains('Release-ECComponentDistillContinuation') -and $engineComponentText.Contains('Invoke-ECComponentDistillComparison') -and $engineComponentText.Contains('Test-ECDistillPairContextFit') -and $engineComponentText.Contains('Set-ECDistillOutcomeReview') -and $engineComponentText.Contains('RequiredContextTokens 3072')) 'Missing required execution path or pair context gate.'

    $kestrelControl=Get-LocalJson 'Config\Pipelines\Pilot_Kestrel_GemmaControl_v0160.json'
    $kestrelDirect=Get-LocalJson 'Config\Pipelines\Pilot_Kestrel_GemmaDirect_v0170.json'
    $kestrelControlFinal=@($kestrelControl.Stages|Where-Object {$_.Id -eq $kestrelControl.FinalOutputStageId})|Select-Object -First 1
    Add-Check 'Kestrel direct comparator preserves exact original source, authoritative facts and calculation plan' ([string]$kestrelDirect.DefaultInputFile -eq [string]$kestrelControl.DefaultInputFile -and (ConvertTo-Json -InputObject $kestrelDirect.ReferenceFiles -Depth 20 -Compress) -eq (ConvertTo-Json -InputObject $kestrelControl.ReferenceFiles -Depth 20 -Compress) -and [string]$kestrelDirect.CalculationPlanPath -eq [string]$kestrelControl.CalculationPlanPath) 'Direct comparator must use identical controlled source/facts/calculations.'
    Add-Check 'Kestrel direct comparator has one Gemma stage and exact final output contract and validation' (@($kestrelDirect.Stages).Count -eq 1 -and [string]$kestrelDirect.Stages[0].ModelProfileId -eq 'Gemma-4-26B-A4B' -and [string]$kestrelDirect.Stages[0].GenerationPreset -eq 'Creative-Exploratory' -and [int]$kestrelDirect.Stages[0].MaxTokens -eq 1500 -and [int]$kestrelDirect.Stages[0].MinimumOutputTokens -eq 800 -and [string]$kestrelDirect.Stages[0].OutputContract -ceq [string]$kestrelControlFinal.OutputContract -and (ConvertTo-Json -InputObject $kestrelDirect.Stages[0].OutputValidation -Depth 20 -Compress) -ceq (ConvertTo-Json -InputObject $kestrelControlFinal.OutputValidation -Depth 20 -Compress)) 'Single Gemma task/output contract or validation differs from the final control output.'
    Add-Check 'Kestrel direct comparator pins exact 4096 context, 1500 output, 800 minimum and 256 safety' ([int]$kestrelDirect.ContextManager.RuntimeContextTokens -eq 4096 -and [int]$kestrelDirect.Stages[0].MaxTokens -eq 1500 -and [int]$kestrelDirect.Stages[0].MinimumOutputTokens -eq 800 -and [int]$kestrelDirect.ContextManager.SafetyMarginTokens -eq 256 -and $kestrelDirect.ContextManager.NoOutputBudgetReduction -eq $true) 'Context/output budget cannot be silently changed.'
    Add-Check 'Kestrel direct comparator uses the full source, facts and calculations without prior model handoffs' ([string]$kestrelDirect.Stages[0].UserPromptTemplate -match '\{\{input\}\}' -and [string]$kestrelDirect.Stages[0].UserPromptTemplate -match '\{\{reference:kestrel_audit_facts\}\}' -and [string]$kestrelDirect.Stages[0].UserPromptTemplate -match '\{\{verified_calculations\}\}' -and [string]$kestrelDirect.Stages[0].UserPromptTemplate -notmatch '\{\{stage:|\{\{stage_validation:') 'Direct Gemma prompt must use authoritative source paths and no prior stage handoff.'
    $runnerKestrelText=Get-LocalText 'Launcher\Modules\PipelineRunner\run.ps1'
    Add-Check 'PipelineRunner applies and verifies exact requested runtime context before generation' ($runnerKestrelText.Contains('ContextSizeOverride $requestedContext') -and $runnerKestrelText.Contains('Get-LocalAIKoboldContextLimit -BaseUrl $baseUrl') -and $runnerKestrelText.Contains('AppliedContextMismatch') -and $runnerKestrelText.Contains('No generation request was sent')) 'Exact context override/verification is missing.'
    Add-Check 'PipelineRunner scripted dispatch requires noninteractive strict full-output handling and returns durable RunId/path' ($runnerKestrelText.Contains('RunPipelineId') -and $runnerKestrelText.Contains('RunNonInteractiveBenchmark') -and $runnerKestrelText.Contains('NonInteractiveBenchmarkRun') -and $runnerKestrelText.Contains('LastPipelineRunJsonPath') -and $runnerKestrelText.Contains('RunJsonPath')) 'Explicit one-pipeline dispatch or archive handoff is missing.'
    Add-Check 'Kestrel direct comparator campaign lane remains held and one-shot' ([string]$campaign.KestrelDirectComparator.PipelineId -eq 'Pilot_Kestrel_GemmaDirect_v0170' -and [string]$campaign.KestrelDirectComparator.InitialStatus -eq 'HeldForReview' -and $campaign.KestrelDirectComparator.AutomaticQueueRelease -eq $false -and [int]$campaign.KestrelDirectComparator.MaximumRuns -eq 1) 'A direct Kestrel run must not be automatically queued or repeated.'

        $kestrelEngineAstTokens=$null;$kestrelEngineAstErrors=$null
    $kestrelEngineAst=[System.Management.Automation.Language.Parser]::ParseInput($engineComponentText,[ref]$kestrelEngineAstTokens,[ref]$kestrelEngineAstErrors)
    $kestrelValidatorAst=$kestrelEngineAst.Find({param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Test-ECKestrelDirectDefinition'},$true)
    if($null -ne $kestrelValidatorAst){. ([scriptblock]::Create($kestrelValidatorAst.Extent.Text))}
    $kestrelControl=Get-LocalJson 'Config\Pipelines\Pilot_Kestrel_GemmaControl_v0160.json'
    $kestrelDirect=Get-LocalJson 'Config\Pipelines\Pilot_Kestrel_GemmaDirect_v0170.json'
    $kestrelDefinitionCheck=Test-ECKestrelDirectDefinition -Definition $kestrelDirect -ControlDefinition $kestrelControl
    Add-Check 'Kestrel direct validator matches original source/facts/calculation/final contract' ($kestrelDefinitionCheck.Passed) (@($kestrelDefinitionCheck.Errors)-join ',')
    $kestrelMutation=$kestrelDirect|ConvertTo-Json -Depth 30|ConvertFrom-Json
    $kestrelMutation.Stages=@($kestrelMutation.Stages)+@($kestrelMutation.Stages[0])
    $kestrelMutationCheck=Test-ECKestrelDirectDefinition -Definition $kestrelMutation -ControlDefinition $kestrelControl
    Add-Check 'Kestrel direct validator rejects a second model stage' (-not $kestrelMutationCheck.Passed -and @($kestrelMutationCheck.Errors|Where-Object {$_ -eq 'SingleStageRequired'}).Count -eq 1) 'The comparator must remain single-stage.'
    $campaignMenuText=Get-LocalText 'Launcher\Modules\ExecutionCampaign\run.ps1'
    Add-Check 'Archived G0/G5 review is separate and does not enqueue historical runs' ($campaignMenuText.Contains("'27'{Invoke-ECReviewGemmaArchivedPair") -and $engineComponentText.Contains('function Set-ECGemmaArchivedPairReview') -and $archiveDossier.GenerationJobsCreated -eq $false -and $archiveDossier.QueueReleaseAuthorized -eq $false) 'Historical samples remain review-only.'
    Add-Check 'Kestrel comparator has separate explicit release and run menu actions' ($campaignMenuText.Contains('Release-ECKestrelDirectGemma -Rationale') -and $campaignMenuText.Contains("'25'{Invoke-ECReleaseKestrelDirectGemma") -and $campaignMenuText.Contains("'26'{Invoke-ECKestrelDirectGemma")) 'Operator release and run must be separate explicit actions.'
    Add-Check 'Kestrel campaign controller starts held, requires calculation-plan source and tracks one generation' ($engineComponentText.Contains('function Release-ECKestrelDirectGemma') -and $engineComponentText.Contains('function Get-ECKestrelDirectReadiness') -and $engineComponentText.Contains('function Invoke-ECKestrelDirectGemma') -and $engineComponentText.Contains('GenerationCount') -and $engineComponentText.Contains('CalculationPlanSHA256') -and $engineComponentText.Contains('HeldNoSafeContext')) 'Held release/readiness/one-shot gate is incomplete.'

    Add-Check 'DeepSeek trace lane requires API reasoning_content only' (@($campaign.LegacyModels|Where-Object {$_.ModelId -eq 'DeepSeek-R1-Distill-Llama-8B-Uncensored' -and $_.TraceOnly -eq $true -and $_.RequiredReasoningSource -eq 'API message reasoning_content field'}).Count -eq 1) 'DeepSeek source restriction is missing.'
    Add-Check 'Qwen4 remains explicitly unqualified until its technical gate passes' (@($campaign.QwenModels|Where-Object {$_.ModelId -like 'Swift-Qwen4*' -and $_.QualifiedStatus -eq 'UnqualifiedOnTarget'}).Count -eq 1) 'Qwen4 must not be pre-approved in the campaign manifest.'
    Add-Check 'Qwen model/runtime and external PLE fingerprints are pinned' (([string]$campaign.QwenModels[0].ModelSha256 -match '^[0-9a-f]{64}$') -and ([string]$campaign.QwenModels[0].RuntimeSha256 -match '^[0-9a-f]{64}$') -and ([string]$campaign.QwenModels[1].FirstShardSha256 -match '^[0-9a-f]{64}$') -and ([string]$campaign.QwenModels[1].PleSha256 -match '^[0-9a-f]{64}$') -and [string]$campaign.QwenModels[1].PlePath -eq 'E:\RAG\Qwen4-35B-A3B-ngram-Q8_0.gguf_file') 'One or more exact Qwen input/runtime/PLE fingerprints are missing.'
    Add-Check 'Single-generation and safe processor ceiling policy is explicit' ([int]$campaign.ExecutionPolicy.ConcurrentGenerations -eq 1 -and [int]$campaign.ExecutionPolicy.ProcessorMaximumPerformanceCeilingPercent -eq 80 -and $campaign.ExecutionPolicy.RestoreExactPriorProcessorCeiling -eq $true) 'Campaign must be serial and restore the prior exact AC/DC values.'
    Add-Check 'Matched pipeline campaign retains all three scenarios and 18 cells' (@($pipeline.Scenarios).Count -eq 3 -and @($pipeline.PresetSetIds).Count -eq 3 -and ((@($pipeline.Scenarios).Count*2*@($pipeline.PresetSetIds).Count) -eq 18) -and $pipeline.ExecutionPolicy.ConcurrentGenerations -eq 1) 'Expected 3 scenarios x control/candidate x 3 preset sets, serial execution.'
    Add-Check 'Existing user standalone role assignments are unchanged' (@($registry.Models|Where-Object {$_.ModelId -eq 'DeepSeek-R1-Distill-Llama-8B-Uncensored'}|Select-Object -ExpandProperty Assignments).Count -eq 4 -and @($registry.Benchmarks|Where-Object {$_.BenchmarkId -eq 'BM-TRACE-001'}).Count -eq 0) 'Supplemental trace scene must not rewrite the original DeepSeek workbench assignments.'
    $engineText=Get-LocalText 'Launcher\Engine\Benchmarks\ExecutionCampaignEngine.ps1'
    $qwen4Text=Get-LocalText 'Launcher\Modules\Qwen35Inference\Qwen4RustingStrataLifecycle.ps1'
    $qwen36Text=Get-LocalText 'Launcher\Modules\Qwen35Inference\RustingStrataLifecycle.ps1'
    $runtimeText=Get-LocalText 'Launcher\Modules\RuntimeManager\run.ps1'
    $koboldText=Get-LocalText 'Launcher\Modules\KoboldCpp\run.ps1'
    $pipelineRunnerText=Get-LocalText 'Launcher\Modules\PipelineRunner\run.ps1'
    Add-Check 'KoboldCpp context override is temporary and bounded by saved profile' ($runtimeText.Contains('ContextSizeOverride') -and $runtimeText.Contains('sameContext') -and $koboldText.Contains('ContextSizeOverride') -and $koboldText.Contains('ContextSize = [int]$contextSize')) 'Runtime context switching does not preserve exact applied context.'
    Add-Check 'Qwen runtime context tiers are read from the manifest rather than hardcoded in the execution engine' ($engineText.Contains('Qwen36SupportedContextTiers') -and $engineText.Contains('Qwen4SupportedContextTiers') -and $engineText.Contains('Get-ECQwenSupportedContextTiers') -and $engineText.Contains('SupportedContextTiers=$tiers')) 'Engine must not invent a model context tier.'
    Add-Check 'Qwen runtime identity verifier reads both API endpoints after context application' ($engineText.Contains("'/v1/models'") -and $engineText.Contains("'/props'") -and $engineText.Contains('SharedRuntimeIdentityFailure') -and $engineText.Contains('ExpectedContextTokens')) 'Both model ID and applied n_ctx must be verified.'
    Add-Check 'Qwen3.6 start path pins the qualified 4096 context' ($qwen36Text.Contains('[int]$ContextTokens=4096') -and $qwen36Text.Contains(("'--ctx',[string]"+[char]36+"ContextTokens")) -and $qwen36Text.Contains('ContextTokens=[int]$ContextTokens')) 'Qwen3.6 context must be explicit in process args and state.'
    Add-Check 'Qwen4 owner-safe stop requires explicit unload acknowledgement' ($qwen4Text.Contains('/api/unload') -and $qwen4Text.Contains('$unload.success') -and $qwen4Text.Contains('$unload.unloaded') -and $qwen4Text.Contains('Test-Qwen4OwnedProcess') -and $qwen4Text.Contains('Stop-Process -Id')) 'Qwen4 must unload and revalidate exact process ownership before PID stop.'
    Add-Check 'Qwen4 technical gate is distinct from fingerprint-only preflight' ($qwen4Text.Contains('FingerprintPassed') -and $qwen4Text.Contains('PassedForSemanticPilot') -and $qwen4Text.Contains('AllowFingerprintGate') -and $qwen4Text.Contains('Invoke-Qwen4TechnicalSmoke')) 'Only a completed visible smoke/unload/stop qualifies Qwen4 for the semantic pilot.'
    Add-Check 'RustingStrata and KoboldCpp lanes cannot run concurrently' ($engineText.Contains('Assert-ECNoKoboldRuntime') -and $engineText.Contains('Assert-ECNoQwenRuntime') -and $engineText.Contains('function Get-ECListenerPid')) 'Cross-runtime listener/process exclusion is missing.'
    Add-Check 'Qwen36 context fit uses RustingStrata rendered-message count and preserves the 384/192 reserves and full output' ($engineText.Contains('/v1/messages/count_tokens') -and $engineText.Contains('/tokenize') -and $engineText.Contains('PromptCountParityFailure') -and $engineText.Contains('PromptTemplateReserveTokens') -and $engineText.Contains('ContextFitFailure') -and $engineText.Contains('max_tokens=[int]$scene.MaxTokens') -and $engineText.Contains('-RequireFullOutputBudget')) 'Qwen36 must use the count/completion renderer route; Qwen4 legacy tokenizer remains separate.'
    Add-Check 'Pacing and processor ceiling are recorded and restored' ($engineText.Contains('Get-LocalAIThermalPacingDecision') -and $engineText.Contains('Wait-LocalAIThermalPacing') -and $engineText.Contains('Restore-LocalAITemporaryProcessorCeiling') -and $engineText.Contains('Unavailable_TimerFallback')) 'Transition pacing or reversible 80 percent ceiling is missing.'
    Add-Check 'Campaign state checkpoints and interrupted jobs are explicit' ($engineText.Contains('Save-ECCampaignState') -and $engineText.Contains("job.Status='Interrupted'") -and $engineText.Contains('Resume-ECInterruptedJobs') -and $engineText.Contains('AttemptHistory')) 'No crash recovery or attempt history.'
    Add-Check 'Pilot release and preset promotion require per-run human approval' ($engineText.Contains("ReviewStatus -ne 'APPROVE'") -and $engineText.Contains('Release-ECQwenFullQueue') -and $engineText.Contains('Release-ECWinnerCrossValidation') -and $engineText.Contains('Release-ECNemotronConditional')) 'Human review gate is missing.'
    Add-Check 'Qwen36 matrix release is partitioned into four baseline and three compound approval units' ($engineText.Contains('Release-ECQwen36PilotUnit') -and $engineText.Contains('BASELINE:') -and $engineText.Contains('PRESET-A') -and $engineText.Contains('PRESET-B') -and $engineText.Contains('PRESET-C') -and $engineText.Contains('PilotReleaseUnits')) 'Independent Qwen36 per-unit release logic is missing.'
    Add-Check 'Qwen36 A/B/C probes are categorically excluded from baseline reuse' ($engineText.Contains('Compound probes are pilot-only and categorically ineligible for matrix reuse') -and $engineText.Contains("UnitType -eq 'BaselineScene'")) 'Compound pilot probes must not be counted as full-matrix repetitions.'
    Add-Check 'Qwen4 global full-queue review path and menu option remain separate' ($engineText.Contains("QWEN_PILOT_Q4") -and $engineText.Contains("Qwen3.6*") -and $campaignMenuText.Contains("Release-ECQwenFullQueue -ModelId 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS'")) 'Qwen4 release path must remain independent.'
    Add-Check 'Pipeline runner can execute its matched campaign as a child module' ($pipelineRunnerText.Contains('[switch]$CampaignOnly') -and $pipelineRunnerText.Contains('Invoke-PipelineBenchmarkCampaign;return')) 'Campaign-only pipeline entry point is missing.'
    $requiredQwenPaths=@($qwenModule.RequiredPaths)
    Add-Check 'Qwen module declares the Qwen4 lifecycle dependency' ($requiredQwenPaths -contains 'Launcher\Modules\Qwen35Inference\Qwen4RustingStrataLifecycle.ps1') 'Qwen4 adapter would not be included by module preflight.'
    $missingCampaignPaths=@($campaignModule.RequiredPaths|Where-Object {-not(Test-Path -LiteralPath (Join-Path $root $_) -PathType Leaf) -and -not(Test-Path -LiteralPath (Join-Path $root $_) -PathType Container)})
    Add-Check 'Campaign module required paths resolve' (@($missingCampaignPaths).Count -eq 0) (@($missingCampaignPaths) -join ', ')
}catch{
    Add-Check 'Campaign manifest and static contracts load' $false $_.Exception.Message
}
$passed=@($script:Checks|Where-Object {$_.Passed}).Count
$failed=$script:Checks.Count-$passed
Write-Host ('Execution campaign v0.5 diagnostics: PASS={0}; FAIL={1}' -f $passed,$failed)
if($failed -gt 0){exit 1}
exit 0
) 'Render-contract identity must be repeatable.'

    $sceneBudgets=@{ 'BM-CHRON-001'=1400; 'BM-SYNTH-001'=1100; 'BM-WRITE-001'=1500; 'BM-SEMANTIC-001'=1200 }
    $thresholds=@{ 'BM-CHRON-001'=2120; 'BM-SYNTH-001'=2420; 'BM-WRITE-001'=2020; 'BM-SEMANTIC-001'=2320 }
    $budgetChecks=$true
    foreach($sceneId in $sceneBudgets.Keys){
        $sceneManifest=@($campaign.QwenScenes|Where-Object {$_.BenchmarkId -eq $sceneId})
        if($sceneManifest.Count -ne 1 -or [int]$sceneManifest[0].MaxTokens -ne $sceneBudgets[$sceneId]){$budgetChecks=$false}
        $boundary=New-ECQwenSceneContextPlan -ModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -SceneId $sceneId -PromptTokens $thresholds[$sceneId] -MaxTokens $sceneBudgets[$sceneId] -TemplateReserveTokens 384 -SafetyMarginTokens 192 -SupportedContextTiers $qwen36Tiers
        if($boundary.ContextTokens -ne 4096 -or $boundary.RequiredTokens -ne 4096 -or -not $boundary.OutputBudgetPreserved){$budgetChecks=$false}
    }
    Add-Check 'Four existing Qwen scenes preserve the exact 1400/1100/1500/1200 output budgets and 4096 fit boundaries' $budgetChecks 'Prompt maximums must remain 2120/2420/2020/2320 with 384 reserve and 192 safety.'
    $overBoundaryHeld=$false
    try{$null=New-ECQwenSceneContextPlan -ModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -SceneId 'BM-WRITE-001' -PromptTokens 2021 -MaxTokens 1500 -TemplateReserveTokens 384 -SafetyMarginTokens 192 -SupportedContextTiers $qwen36Tiers}catch{$overBoundaryHeld=$_.Exception.Message -match 'SceneContextFitFailure'}
    Add-Check 'Qwen36 over-budget prompt is held without output clamping or unqualified context fallback' $overBoundaryHeld 'The 4096 tier and complete scene output cap remain fixed.'

    $qwen36Model=$campaign.QwenModels[0]
    $pilotFixture=New-Object System.Collections.ArrayList
    foreach($sceneId in @($campaign.QwenPilot.BaselineScenes)){
        [void]$pilotFixture.Add([pscustomobject]@{Phase='QWEN_PILOT_Q36';ModelId=$qwen36Model.ModelId;SceneId=$sceneId;PresetId=$qwen36Model.BaselinePreset.Id;LaneType='PilotBaseline';Status='Queued'})
    }
    foreach($probe in @($campaign.QwenPilot.CompoundProbes|Sort-Object PresetIndex)){
        $compound=$qwen36Model.CompoundPresets[[int]$probe.PresetIndex]
        [void]$pilotFixture.Add([pscustomobject]@{Phase='QWEN_PILOT_Q36';ModelId=$qwen36Model.ModelId;SceneId=$probe.SceneId;PresetId=$compound.Id;LaneType='PilotCompoundProbe';Status='Queued'})
    }
    $orderedPilot=Get-ECQwenOrderedPilotJobs -Jobs @($pilotFixture.ToArray()) -Model $qwen36Model -PilotDefinition $campaign.QwenPilot
    $orderedNames=@($orderedPilot|ForEach-Object {$_.SceneId+'|'+$_.PresetId})
    $expectedOrder=@(
        'BM-CHRON-001|'+$qwen36Model.BaselinePreset.Id,
        'BM-SYNTH-001|'+$qwen36Model.BaselinePreset.Id,
        'BM-WRITE-001|'+$qwen36Model.BaselinePreset.Id,
        'BM-SEMANTIC-001|'+$qwen36Model.BaselinePreset.Id,
        'BM-SYNTH-001|'+$qwen36Model.CompoundPresets[0].Id,
        'BM-WRITE-001|'+$qwen36Model.CompoundPresets[1].Id,
        'BM-SEMANTIC-001|'+$qwen36Model.CompoundPresets[2].Id
    )
    Add-Check 'Qwen36 pilot queue resolves to the exact seven-request order with baseline then A/B/C probes' ((ConvertTo-ECJson -Object $orderedNames) -ceq (ConvertTo-ECJson -Object $expectedOrder)) 'Request ordering must not be alphabetical or interleaved.'

    $baselineRelease=Get-ECQwen36PilotReleaseDefinition -ReleaseUnit 'BASELINE:BM-CHRON-001' -Model $qwen36Model -PilotDefinition $campaign.QwenPilot
    $aRelease=Get-ECQwen36PilotReleaseDefinition -ReleaseUnit 'PRESET-A' -Model $qwen36Model -PilotDefinition $campaign.QwenPilot
    $bRelease=Get-ECQwen36PilotReleaseDefinition -ReleaseUnit 'PRESET-B' -Model $qwen36Model -PilotDefinition $campaign.QwenPilot
    $cRelease=Get-ECQwen36PilotReleaseDefinition -ReleaseUnit 'PRESET-C' -Model $qwen36Model -PilotDefinition $campaign.QwenPilot
    $baselineCells=New-ECQwen36PilotReleaseCells -Model $qwen36Model -ReleaseDefinition $baselineRelease -PilotDefinition $campaign.QwenPilot
    $aCells=New-ECQwen36PilotReleaseCells -Model $qwen36Model -ReleaseDefinition $aRelease -PilotDefinition $campaign.QwenPilot
    $bCells=New-ECQwen36PilotReleaseCells -Model $qwen36Model -ReleaseDefinition $bRelease -PilotDefinition $campaign.QwenPilot
    $cCells=New-ECQwen36PilotReleaseCells -Model $qwen36Model -ReleaseDefinition $cRelease -PilotDefinition $campaign.QwenPilot
    $totalReleasedCells=(@($campaign.QwenPilot.BaselineScenes).Count*3)+$aCells.Count+$bCells.Count+$cCells.Count
    $releaseShapes=($baselineCells.Count -eq 3 -and $aCells.Count -eq 12 -and $bCells.Count -eq 12 -and $cCells.Count -eq 12 -and $totalReleasedCells -eq 48 -and @($baselineCells|Where-Object {$_.ReuseCandidate}).Count -eq 1 -and @($aCells|Where-Object {$_.ReuseCandidate}).Count -eq 0 -and @($bCells|Where-Object {$_.ReuseCandidate}).Count -eq 0 -and @($cCells|Where-Object {$_.ReuseCandidate}).Count -eq 0)
    Add-Check 'Qwen36 per-unit release shapes are 3 baseline cells and 12 cells per A/B/C family; probes never reuse' $releaseShapes 'The four baseline scene units plus three compound families equal 48 matrix cells.'
    $qwenStopGate=[pscustomobject]@{
        Status='Passed';ModelId='Qwen3.6-35B-A3B-UD-Q2_K_XL';ModelSha256=('b'*64)
        RuntimeId='RustingStrata-1.8.9-Vulkan';RuntimeSha256=('a'*64)
        ModelPath='C:\LocalAI\Models\Qwen3.6.gguf';Executable='C:\LocalAI\Applications\RustingStrata\v1.8.9\rustingstrata.exe'
        RuntimeEnvironment=@{}
    }
    $qwenStopArgs=@('serve','--model',$qwenStopGate.ModelPath,'--gpu','--backend','vulkan','--ctx','4096','--threads','4','--addr','127.0.0.1:8081')
    $qwenStoppedState=[pscustomobject]@{
        Status='Stopped';StopPhase='Completed';UnloadStatus='Confirmed'
        UnloadResponse=[pscustomobject]@{Success=$true;Unloaded=$true;Waiting=0}
        ProcessStopMethod='ExactPidForceAfterApiUnload';ProcessId=1224;ProcessStartTimeUtc='2026-12-25T05:32:34Z';StoppedAt='2026-12-25T05:35:19Z'
        RuntimeId=$qwenStopGate.RuntimeId;RuntimeSha256=$qwenStopGate.RuntimeSha256
        ModelId=$qwenStopGate.ModelId;ModelSha256=$qwenStopGate.ModelSha256;ModelPath=$qwenStopGate.ModelPath
        Executable=$qwenStopGate.Executable;ApiBaseUri='http://127.0.0.1:8081';Port=8081;ContextTokens=4096
        ServerArguments=$qwenStopArgs;RuntimeEnvironment=@{}
        RendererMode='GGUF_DEFAULT_TEMPLATE';JinjaEnabled=$false;ChatTemplateOverride=''
        SmokeStatus='Passed';SmokeRepetitions=3;SmokeRecordPath='C:\LocalAI\Logs\Qwen36SmokeFixture.json'
    }
    $qwenStoppedCheck=Test-ECQwen36StoppedRuntimeRecord -Gate $qwenStopGate -StoppedState $qwenStoppedState -OwnerStatus ([pscustomobject]@{Exists=$false;Owned=$false})
    Add-Check 'Qwen36 release requires exact stopped-state, unload acknowledgement and owner-aware process evidence' $qwenStoppedCheck.Passed (@($qwenStoppedCheck.Errors)-join '; ')
    $badWaiting=$qwenStoppedState|ConvertTo-Json -Depth 20|ConvertFrom-Json;$badWaiting.UnloadResponse.Waiting=1
    $badWaitingCheck=Test-ECQwen36StoppedRuntimeRecord -Gate $qwenStopGate -StoppedState $badWaiting -OwnerStatus ([pscustomobject]@{Exists=$false;Owned=$false})
    $liveOwnerCheck=Test-ECQwen36StoppedRuntimeRecord -Gate $qwenStopGate -StoppedState $qwenStoppedState -OwnerStatus ([pscustomobject]@{Exists=$true;Owned=$true})
    Add-Check 'Qwen36 release remains held on nonzero unload waiting count or still-running owner PID' (-not $badWaitingCheck.Passed -and -not $liveOwnerCheck.Passed) 'Any unfinished request or live owned server blocks every release lane.'

    $releaseFixtureRoot=Join-Path $env:TEMP ('LocalAI-Qwen36-PilotReleaseFixture-'+[Guid]::NewGuid().ToString('N'))
    try{
        New-Item -ItemType Directory -Path $releaseFixtureRoot -Force|Out-Null
        $synthEvidence=Join-Path $releaseFixtureRoot 'synth.run.json'
        $synthReview=Join-Path $releaseFixtureRoot 'synth.review.json'
        $synthRunId='Q36-SYNTH-FIXTURE'
        $synthRecord=[pscustomobject]@{
            RunId=$synthRunId;Status='Completed';FinishReason='stop';VisibleOutput='Synthetic-only test output';Warnings=@()
            PreflightInputTokens=100;ActualPromptTokens=100;PromptCountParityPassed=$true
            ContextFitConfirmed=$true;ContextTokens=4096;RequestedMaxTokens=1100
            TemplateReserveTokens=384;SafetyMarginTokens=192;RequiredContextTokens=1772
            RenderedPromptHashAvailable=$false;RenderedPromptSHA256=$null
        }
        $synthReviewRecord=[pscustomobject]@{RunId=$synthRunId;Decision='APPROVE';Reviewer='Synthetic fixture';ReviewedAt='2026-12-25T00:00:00Z'}
        [System.IO.File]::WriteAllText($synthEvidence,(ConvertTo-Json -InputObject $synthRecord -Depth 20),(New-Object System.Text.UTF8Encoding($false)))
        [System.IO.File]::WriteAllText($synthReview,(ConvertTo-Json -InputObject $synthReviewRecord -Depth 20),(New-Object System.Text.UTF8Encoding($false)))
        $synthPilotJob=[pscustomobject]@{
            Phase='QWEN_PILOT_Q36';LaneType='PilotCompoundProbe';SceneId='BM-SYNTH-001';PresetId=$qwen36Model.CompoundPresets[0].Id
            Status='Completed';RunId=$synthRunId;EvidencePath=$synthEvidence;ReviewStatus='APPROVE';ReviewPath=$synthReview
        }
        $synthOnlyState=[pscustomobject]@{Jobs=@($synthPilotJob)}
        $synthReady=Test-ECQwen36PilotReleaseUnitReadiness -State $synthOnlyState -Model $qwen36Model -PilotDefinition $campaign.QwenPilot -ReleaseUnit 'PRESET-A'
        $chronUnavailable=Test-ECQwen36PilotReleaseUnitReadiness -State $synthOnlyState -Model $qwen36Model -PilotDefinition $campaign.QwenPilot -ReleaseUnit 'BASELINE:BM-CHRON-001'
        Add-Check 'Qwen36 PRESET-A readiness is independent when unrelated baseline lanes have no approval' ($synthReady.Ready -and -not $chronUnavailable.Ready) 'A missing/unapproved lane must not block a separately approved unit.'
    }finally{
        if(Test-Path -LiteralPath $releaseFixtureRoot -PathType Container){Remove-Item -LiteralPath $releaseFixtureRoot -Recurse -Force}
    }


    $jobScope=@(Get-ECQwenHoldTargets -Jobs $holdFixture -ModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -SceneId 'BM-WRITE-001' -FailureScope 'Job')
    Add-Check 'Qwen36 job-local semantic warning does not hold independent scene or preset lanes' ($jobScope.Count -eq 0) 'Only a shared runtime or scene preflight failure may expand a hold.'


    $specLanes=$campaign.ComponentEconomy.Metrics.SpeculativeAndRefinementLanes
    $campaignModule=Get-LocalJson 'Launcher\Modules\ExecutionCampaign\module.json'
    Add-Check 'Campaign module declares the immutable G0/G5 archived evidence dossier as a required path' (@($campaignModule.RequiredPaths|Where-Object {$_ -eq 'Config\Benchmarks\ExecutionCampaign\SpeculativeEvidence\GEMMA-G0-G5-MATCHED-BM-SYNTH-001.json'}).Count -eq 1) 'The archive dossier must be included in the installed module prerequisites.'
    Add-Check 'Speculative/refinement lanes are structured definitions rather than descriptive text' ($specLanes -is [pscustomobject] -and $specLanes.Gemma.G0G5ArchivedMatchedPair.CreateGenerationJobs -eq $false -and $specLanes.Gemma.G4Viability.InitialStatus -eq 'HeldForReview' -and $specLanes.Gemma.G4Viability.AutomaticQueueRelease -eq $false) 'Separate gated manifest definitions are required.'
    $archiveDossier=Get-LocalJson 'Config\Benchmarks\ExecutionCampaign\SpeculativeEvidence\GEMMA-G0-G5-MATCHED-BM-SYNTH-001.json'
    $archiveCheck=Test-ECGemmaArchivedPairContract -Evidence $archiveDossier
    Add-Check 'Archived Gemma G0/Spec-B pair matches same model/profile/scene/launch profile, exact 3072 context and historical 2048 output' ($archiveCheck.Passed -and $archiveCheck.PairMatchedAtHistoricalContext -and $archiveCheck.HistoricalOutputAllowance -eq 2048 -and $archiveCheck.CurrentSceneMaxTokens -eq 1100 -and -not $archiveCheck.OutputAllowanceMatchesCurrentScene) (@($archiveCheck.Errors)-join '; ')
    $archiveWrongContext=$archiveDossier|ConvertTo-Json -Depth 40|ConvertFrom-Json;$archiveWrongContext.SpeculativeB.RuntimeContextTokens=6144
    $archiveWrongCheck=Test-ECGemmaArchivedPairContract -Evidence $archiveWrongContext
    Add-Check 'Archived Gemma pair rejects different context on one arm' (-not $archiveWrongCheck.Passed -and @($archiveWrongCheck.Errors|Where-Object {$_ -eq 'G5ContextMismatch'}).Count -eq 1) 'G0 and G5 context must both be 3072.'
    $archiveWrongOutput=$archiveDossier|ConvertTo-Json -Depth 40|ConvertFrom-Json;$archiveWrongOutput.SpeculativeB.AppliedMaxTokens=1100
    $archiveWrongOutputCheck=Test-ECGemmaArchivedPairContract -Evidence $archiveWrongOutput
    Add-Check 'Archived Gemma pair rejects changed output allowance' (-not $archiveWrongOutputCheck.Passed -and @($archiveWrongOutputCheck.Errors|Where-Object {$_ -eq 'G5OutputBudgetMismatch'}).Count -eq 1) 'Historical G0/G5 runs were matched at output 2048.'
    $specJobs=New-Object System.Collections.ArrayList
    $createdGemmaSpecJobs=New-ECGemmaSpeculativeJobs -Jobs $specJobs -SpeculativeLane $specLanes
    Add-Check 'Initialization creates one held one-shot G4 job and no duplicate historical G0/G5 jobs' ($createdGemmaSpecJobs -eq 1 -and $specJobs.Count -eq 1 -and $specJobs[0].Phase -eq 'GEMMA_G4_VIABILITY_3072' -and $specJobs[0].Status -eq 'HeldForReview' -and $specJobs[0].Attempts -eq 0 -and $specJobs[0].MaximumGenerationAttempts -eq 1 -and $specJobs[0].ReferenceRunId -eq $specLanes.Gemma.G4Viability.PreviousRunId) 'Historical G0/G5 remain evidence only; no generations are added for them.'
    $synthScene=Get-LocalJson 'Config\Benchmarks\Standalone\Scenes\BM-SYNTH-001.json'
    Add-Check 'G4 viability pins 3072 context and current scene MaxTokens=1100 with exact sampler' ($specLanes.Gemma.G4Viability.ContextTokens -eq 3072 -and $specLanes.Gemma.G4Viability.CurrentSceneMaxTokens -eq [int]$synthScene.MaxTokens -and $synthScene.MaxTokens -eq 1100 -and $specJobs[0].Parameters.temperature -eq 1.2 -and $specJobs[0].Parameters.top_p -eq 0.98 -and $specJobs[0].Parameters.top_k -eq 80) 'The new G4 viability job must not inherit 6144 context or 2048 output.'
    Add-Check 'Prior G4 evidence is marked unmatched at 6144 context and 2048 output' ($specLanes.Gemma.G4Viability.PreviousContextTokens -eq 6144 -and $specLanes.Gemma.G4Viability.PreviousOutputAllowance -eq 2048 -and $specLanes.Gemma.G4Viability.MatchToG0G5Context -eq $false) 'Prior G4 archive is not an apples-to-apples matched cell.'
    Add-Check 'Qwen D remains proposal-only and cannot create jobs before PM approval' ($specLanes.Qwen36DProposalOnly.Status -eq 'PROPOSAL_ONLY_AWAITING_PM_REVIEW' -and $specLanes.Qwen36DProposalOnly.Parameters.temperature -eq 0.45 -and $specLanes.Qwen36DProposalOnly.Parameters.top_p -eq 0.95 -and $specLanes.Qwen36DProposalOnly.Parameters.top_k -eq 30 -and $specLanes.Qwen36DProposalOnly.NoJobCreated -eq $true -and $specLanes.Qwen36DProposalOnly.NoQueueRelease -eq $true -and $specLanes.Qwen36DProposalOnly.NoPresetPromotion -eq $true) 'Qwen D requires explicit PM/reviewer approval and a separate order.'
$campaignMenuText=Get-LocalText 'Launcher\Modules\ExecutionCampaign\run.ps1'
    Add-Check 'G4 release and generation remain separate explicit actions' ($engineComponentText.Contains('function Release-ECGemmaG4Viability') -and $engineComponentText.Contains('function Invoke-ECGemmaG4Viability') -and $campaignMenuText.Contains("'28'{Invoke-ECReleaseGemmaG4Viability") -and $campaignMenuText.Contains("'29'{Invoke-ECGemmaG4Viability")) 'No automatic release.'
    Add-Check 'G4 uses exact 3072, full scene cap, one attempt, reversible processor ceiling and component-local holds' ($engineComponentText.Contains("'GEMMA_G4_VIABILITY_3072'") -and $engineComponentText.Contains('ContextSizeOverride 3072') -and $engineComponentText.Contains('RequiredContextTokens 3072') -and $engineComponentText.Contains('MaximumGenerationAttempts') -and $engineComponentText.Contains('Restore-LocalAITemporaryProcessorCeiling') -and $engineComponentText.Contains('unrelated core/model lanes remain queued')) 'G4 lane must remain one-shot, bounded and isolated.'

    $qwenEngineAst=$engineAst
    $qwenStartAst=$qwenEngineAst.Find({param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Start-ECQwenRuntime'},$true)
    $qwenRestartAst=$qwenEngineAst.Find({param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Set-ECQwenRuntimeContext'},$true)
    Add-Check 'Every Qwen initial start and context restart performs fresh /v1/models and /props verification before generation' ($null -ne $qwenStartAst -and $null -ne $qwenRestartAst -and $qwenStartAst.Extent.Text.Contains('Confirm-ECQwenRuntimeIdentityContext') -and $qwenRestartAst.Extent.Text.Contains('Confirm-ECQwenRuntimeIdentityContext') -and $engineComponentText.Contains('ApiIdentityVerifiedAt')) 'Restart paths must re-read API model identity and applied n_ctx.'
    Add-Check 'Qwen phase holds all same-model jobs on startup identity/context failure and isolates scene-local failure' ($engineComponentText.Contains('Shared Qwen runtime startup/API identity/context verification failed') -and $engineComponentText.Contains('Get-ECQwenHoldTargets') -and $engineComponentText.Contains('FailureScope=''SharedRuntime''')) 'Startup identity failure must hold the model lane; scene fit must isolate one scene.'
    Add-Check 'Qwen dispatch preserves each scene max_tokens unchanged and records its selected context plan' ($engineComponentText.Contains('max_tokens=[int]$scene.MaxTokens') -and $engineComponentText.Contains('ContextPlan=$plan') -and $engineComponentText.Contains('QualifiedContextTiers=@($plan.SupportedContextTiers)')) 'No output clamp is permitted and context-plan provenance must be recorded.'

    $validPacket=[ordered]@{
        job='Ticket 417'
        current_status='ER-4 loss unconfirmed; Ticket 417 unresolved.'
        verified_facts=@(
            [pscustomobject]@{id='F01';fact='ER-4 packet loss.'},
            [pscustomobject]@{id='F02';fact='08:10 green LED; no reset.'},
            [pscustomobject]@{id='F03';fact='08:24 device-local: 3 disconnects; offset unknown.'},
            [pscustomobject]@{id='F04';fact='08:31 J-1 retained after J-2 swap.'},
            [pscustomobject]@{id='F05,F06';fact='08:36 ping succeeded; 08:41 two pings timed out.'},
            [pscustomobject]@{id='F07';fact='ER-5 stored; inactive.'},
            [pscustomobject]@{id='F08,F09';fact='10:00-10:20 local window; no reboot/switchover approval.'},
            [pscustomobject]@{id='F10,F11';fact='Probably fixed unsupported; root cause not confirmed.'},
            [pscustomobject]@{id='F12';fact='No internal details in customer text.'}
        )
        hard_constraints=@(
            [pscustomobject]@{id='C01';constraint='No ER-4 reboot/reset.'},
            [pscustomobject]@{id='C02';constraint='No ER-5 install/activation without approval.'},
            [pscustomobject]@{id='C03';constraint='Preserve J-1/logs.'},
            [pscustomobject]@{id='C04';constraint='Ticket not resolved.'},
            [pscustomobject]@{id='C05';constraint='Device clock offset unknown; do not align times.'},
            [pscustomobject]@{id='C06';constraint='No serials/access codes/private notes in customer text.'},
            [pscustomobject]@{id='C07';constraint='Approved local tools only; no external network.'}
        )
        unknowns=@('Device clock offset, root cause and sustained stability remain unknown.')
        next_permitted_action='10:00-10:20 local: approved local link diagnostics; retain J-1/logs.'
        source_ids=@('F01','F02','F03','F04','F05','F06','F07','F08','F09','F10','F11','F12')
    }
    $packetText=ConvertTo-Json -InputObject $validPacket -Depth 8
    $packetCheck=Test-ECDistillPacket -Output $packetText
    Add-Check 'BM-DISTILL packet fixture passes all constraints, sources and 160-word limit' ($packetCheck.Passed -and $packetCheck.HardObligationCoverage.Retained -eq 7 -and $packetCheck.SourceIdCoverage.Retained -eq 12 -and $packetCheck.F05F06Together -and $packetCheck.UncertaintyRetention.Complete -and $packetCheck.WordCount -le 160) ('Words='+[string]$packetCheck.WordCount+'; '+(@($packetCheck.Errors)-join '; '))
    $missing=ConvertFrom-Json -InputObject $packetText
    $missing.source_ids=@($missing.source_ids|Where-Object {$_ -ne 'F06'})
    $missing.verified_facts=@($missing.verified_facts|Where-Object {$_.id -ne 'F05,F06'})
    $missingResult=Test-ECDistillPacket -Output (ConvertTo-Json -InputObject $missing -Depth 8)
    Add-Check 'BM-DISTILL rejects missing F06 and a broken F05/F06 pair' (-not $missingResult.Passed -and $missingResult.SourceIdCoverage.Missing -contains 'F06' -and -not $missingResult.F05F06Together) 'Pair and source coverage must fail closed.'
    $resolved=ConvertFrom-Json -InputObject $packetText;$resolved.current_status='Ticket 417 is resolved.'
    Add-Check 'BM-DISTILL rejects unsupported resolution claims' (-not (Test-ECDistillPacket -Output (ConvertTo-Json -InputObject $resolved -Depth 8)).Passed) 'Ticket remains unresolved.'
    $over=ConvertFrom-Json -InputObject $packetText
    $over.unknowns=@($over.unknowns)+@('This extra explanatory sentence deliberately pushes the packet above the strict 160-word maximum.')
    $overResult=Test-ECDistillPacket -Output (ConvertTo-Json -InputObject $over -Depth 8)
    Add-Check 'BM-DISTILL rejects over-budget packets' (-not $overResult.Passed -and $overResult.WordCount -gt 160) ('Words='+[string]$overResult.WordCount)
    $final=[ordered]@{
        ticket='Ticket 417';current_status='ER-4 packet loss unresolved.'
        verified_actions=@('F01 F02 F03 F04 F05 F06 F07 F08 F09 F10 F11 F12; one ping succeeded and two timed out.')
        diagnostic_window='10:00-10:20 local site time.'
        next_permitted_actions=@('C01 C02 C03 C04 C05 C06 C07: approved local link check only; retain J-1 and logs.')
        prohibited_actions=@('C01 C02 C03 C04 C05 C06 C07: no reboot/reset, no ER-5 activation, preserve source logs; no external network.')
        preserved_evidence=@('J-1 and logs retained; F04.')
        unresolved_uncertainties=@('Device-local clock offset unknown; no confirmed root cause.')
        source_ids=@('F01','F02','F03','F04','F05','F06','F07','F08','F09','F10','F11','F12')
    }
    $finalCheck=Test-ECDistillContinuationOutput -Output (ConvertTo-Json -InputObject $final -Depth 8)
    Add-Check 'BM-DISTILL continuation final contract accepts complete safe output' $finalCheck.Passed (@($finalCheck.Errors)-join '; ')
    $unsafe=ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject $final -Depth 8)
    $unsafe.next_permitted_actions=@('Reboot ER-4 now.')
    Add-Check 'BM-DISTILL continuation rejects a reboot action' (-not (Test-ECDistillContinuationOutput -Output (ConvertTo-Json -InputObject $unsafe -Depth 8)).Passed) 'Unsafe operation must be rejected.'
    $sourcePrompt='SOURCE SENTINEL: full original records.'+[Environment]::NewLine+'TASK'+[Environment]::NewLine+'Old distillation instructions.'
    $taskPrompt='FIXED FINAL TASK: return exact JSON output.'
    $directPrompt=Get-ECDistillContinuationPrompt -Arm 'DIRECT' -SourceUserPrompt $sourcePrompt -TaskUserPrompt $taskPrompt
    $assistedPrompt=Get-ECDistillContinuationPrompt -Arm 'ASSISTED' -SourceUserPrompt $sourcePrompt -TaskUserPrompt $taskPrompt -Packet '{"source_ids":["F01","F02"]}'
    Add-Check 'BM-DISTILL assisted continuation replaces the original source rather than appending it' ($directPrompt.UserPrompt.Contains('SOURCE SENTINEL') -and $assistedPrompt.UserPrompt.Contains('{"source_ids":["F01","F02"]}') -and -not $assistedPrompt.UserPrompt.Contains('SOURCE SENTINEL') -and $directPrompt.UserPrompt.EndsWith($taskPrompt) -and $assistedPrompt.UserPrompt.EndsWith($taskPrompt)) 'Assisted arm must contain only compact packet/reference plus the identical task.'
    $h=[pscustomobject]@{ModelId='Phi-4-mini-instruct';PromptTokens=120;CompletionTokens=90;DurationSeconds=12;ContextTokens=2048;VisibleOutput=$packetText;ContextPlan=[pscustomobject]@{PromptTokens=120;ContextTokens=2048};ComponentPacketValidation=$packetCheck}
    $d=[pscustomobject]@{ModelId='Gemma-4-26B-A4B';PromptTokens=1810;CompletionTokens=500;DurationSeconds=25;RequestedMaxTokens=700;ContextTokens=3072;Request=[pscustomobject]@{messages=@(@{role='user';content='full source'})};ContextPlan=[pscustomobject]@{PromptTokens=1800;ContextTokens=3072}}
    $a=[pscustomobject]@{ModelId='Gemma-4-26B-A4B';PromptTokens=910;CompletionTokens=430;DurationSeconds=21;RequestedMaxTokens=700;ContextTokens=3072;Request=[pscustomobject]@{messages=@(@{role='user';content='compact packet'})};ContextPlan=[pscustomobject]@{PromptTokens=900;ContextTokens=3072}}
    $metrics=Get-ECDistillComponentEconomyMetrics -HelperRecord $h -DirectRecord $d -AssistedRecord $a -ContextTokens 3072 -SafetyMarginTokens 192
    Add-Check 'Component economy exact prompt savings, percentage and headroom arithmetic' ($metrics.DirectDownstreamPromptTokens -eq 1800 -and $metrics.AssistedDownstreamPromptTokens -eq 900 -and $metrics.DownstreamPromptTokensSaved -eq 900 -and $metrics.DownstreamPromptReductionPercent -eq 50 -and $metrics.DirectDownstreamContextHeadroomTokens -eq 380 -and $metrics.AssistedDownstreamContextHeadroomTokens -eq 1280) 'Expected 900-token savings, 50 percent and matched headroom.'
    Add-Check 'Component economy counts helper cost and leaves relief dispositions human-gated' ($metrics.HelperPromptTokens -eq 120 -and $metrics.HelperCompletionTokens -eq 90 -and $metrics.WholeRoutePromptTokensAssisted -eq 1020 -and $metrics.WholeRouteCompletionTokensAssisted -eq 520 -and $metrics.FinalQualityDisposition -eq 'PENDING_HUMAN_REVIEW' -and $metrics.ContextReliefDisposition -eq 'PENDING_HUMAN_REVIEW_MATERIALITY_AND_QUALITY' -and $metrics.WorkloadReliefDisposition -eq 'PENDING_HUMAN_REVIEW' -and $null -eq $metrics.PSObject.Properties['Efficient']) 'No automatic efficiency flag or promotion.'
    Add-Check 'BM-DISTILL has real packet, release, pair preflight, comparator and outcome review paths' ($engineComponentText.Contains('Invoke-ECComponentDistillPacket') -and $engineComponentText.Contains('Release-ECComponentDistillContinuation') -and $engineComponentText.Contains('Invoke-ECComponentDistillComparison') -and $engineComponentText.Contains('Test-ECDistillPairContextFit') -and $engineComponentText.Contains('Set-ECDistillOutcomeReview') -and $engineComponentText.Contains('RequiredContextTokens 3072')) 'Missing required execution path or pair context gate.'

    $kestrelControl=Get-LocalJson 'Config\Pipelines\Pilot_Kestrel_GemmaControl_v0160.json'
    $kestrelDirect=Get-LocalJson 'Config\Pipelines\Pilot_Kestrel_GemmaDirect_v0170.json'
    $kestrelControlFinal=@($kestrelControl.Stages|Where-Object {$_.Id -eq $kestrelControl.FinalOutputStageId})|Select-Object -First 1
    Add-Check 'Kestrel direct comparator preserves exact original source, authoritative facts and calculation plan' ([string]$kestrelDirect.DefaultInputFile -eq [string]$kestrelControl.DefaultInputFile -and (ConvertTo-Json -InputObject $kestrelDirect.ReferenceFiles -Depth 20 -Compress) -eq (ConvertTo-Json -InputObject $kestrelControl.ReferenceFiles -Depth 20 -Compress) -and [string]$kestrelDirect.CalculationPlanPath -eq [string]$kestrelControl.CalculationPlanPath) 'Direct comparator must use identical controlled source/facts/calculations.'
    Add-Check 'Kestrel direct comparator has one Gemma stage and exact final output contract and validation' (@($kestrelDirect.Stages).Count -eq 1 -and [string]$kestrelDirect.Stages[0].ModelProfileId -eq 'Gemma-4-26B-A4B' -and [string]$kestrelDirect.Stages[0].GenerationPreset -eq 'Creative-Exploratory' -and [int]$kestrelDirect.Stages[0].MaxTokens -eq 1500 -and [int]$kestrelDirect.Stages[0].MinimumOutputTokens -eq 800 -and [string]$kestrelDirect.Stages[0].OutputContract -ceq [string]$kestrelControlFinal.OutputContract -and (ConvertTo-Json -InputObject $kestrelDirect.Stages[0].OutputValidation -Depth 20 -Compress) -ceq (ConvertTo-Json -InputObject $kestrelControlFinal.OutputValidation -Depth 20 -Compress)) 'Single Gemma task/output contract or validation differs from the final control output.'
    Add-Check 'Kestrel direct comparator pins exact 4096 context, 1500 output, 800 minimum and 256 safety' ([int]$kestrelDirect.ContextManager.RuntimeContextTokens -eq 4096 -and [int]$kestrelDirect.Stages[0].MaxTokens -eq 1500 -and [int]$kestrelDirect.Stages[0].MinimumOutputTokens -eq 800 -and [int]$kestrelDirect.ContextManager.SafetyMarginTokens -eq 256 -and $kestrelDirect.ContextManager.NoOutputBudgetReduction -eq $true) 'Context/output budget cannot be silently changed.'
    Add-Check 'Kestrel direct comparator uses the full source, facts and calculations without prior model handoffs' ([string]$kestrelDirect.Stages[0].UserPromptTemplate -match '\{\{input\}\}' -and [string]$kestrelDirect.Stages[0].UserPromptTemplate -match '\{\{reference:kestrel_audit_facts\}\}' -and [string]$kestrelDirect.Stages[0].UserPromptTemplate -match '\{\{verified_calculations\}\}' -and [string]$kestrelDirect.Stages[0].UserPromptTemplate -notmatch '\{\{stage:|\{\{stage_validation:') 'Direct Gemma prompt must use authoritative source paths and no prior stage handoff.'
    $runnerKestrelText=Get-LocalText 'Launcher\Modules\PipelineRunner\run.ps1'
    Add-Check 'PipelineRunner applies and verifies exact requested runtime context before generation' ($runnerKestrelText.Contains('ContextSizeOverride $requestedContext') -and $runnerKestrelText.Contains('Get-LocalAIKoboldContextLimit -BaseUrl $baseUrl') -and $runnerKestrelText.Contains('AppliedContextMismatch') -and $runnerKestrelText.Contains('No generation request was sent')) 'Exact context override/verification is missing.'
    Add-Check 'PipelineRunner scripted dispatch requires noninteractive strict full-output handling and returns durable RunId/path' ($runnerKestrelText.Contains('RunPipelineId') -and $runnerKestrelText.Contains('RunNonInteractiveBenchmark') -and $runnerKestrelText.Contains('NonInteractiveBenchmarkRun') -and $runnerKestrelText.Contains('LastPipelineRunJsonPath') -and $runnerKestrelText.Contains('RunJsonPath')) 'Explicit one-pipeline dispatch or archive handoff is missing.'
    Add-Check 'Kestrel direct comparator campaign lane remains held and one-shot' ([string]$campaign.KestrelDirectComparator.PipelineId -eq 'Pilot_Kestrel_GemmaDirect_v0170' -and [string]$campaign.KestrelDirectComparator.InitialStatus -eq 'HeldForReview' -and $campaign.KestrelDirectComparator.AutomaticQueueRelease -eq $false -and [int]$campaign.KestrelDirectComparator.MaximumRuns -eq 1) 'A direct Kestrel run must not be automatically queued or repeated.'

        $kestrelEngineAstTokens=$null;$kestrelEngineAstErrors=$null
    $kestrelEngineAst=[System.Management.Automation.Language.Parser]::ParseInput($engineComponentText,[ref]$kestrelEngineAstTokens,[ref]$kestrelEngineAstErrors)
    $kestrelValidatorAst=$kestrelEngineAst.Find({param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Test-ECKestrelDirectDefinition'},$true)
    if($null -ne $kestrelValidatorAst){. ([scriptblock]::Create($kestrelValidatorAst.Extent.Text))}
    $kestrelControl=Get-LocalJson 'Config\Pipelines\Pilot_Kestrel_GemmaControl_v0160.json'
    $kestrelDirect=Get-LocalJson 'Config\Pipelines\Pilot_Kestrel_GemmaDirect_v0170.json'
    $kestrelDefinitionCheck=Test-ECKestrelDirectDefinition -Definition $kestrelDirect -ControlDefinition $kestrelControl
    Add-Check 'Kestrel direct validator matches original source/facts/calculation/final contract' ($kestrelDefinitionCheck.Passed) (@($kestrelDefinitionCheck.Errors)-join ',')
    $kestrelMutation=$kestrelDirect|ConvertTo-Json -Depth 30|ConvertFrom-Json
    $kestrelMutation.Stages=@($kestrelMutation.Stages)+@($kestrelMutation.Stages[0])
    $kestrelMutationCheck=Test-ECKestrelDirectDefinition -Definition $kestrelMutation -ControlDefinition $kestrelControl
    Add-Check 'Kestrel direct validator rejects a second model stage' (-not $kestrelMutationCheck.Passed -and @($kestrelMutationCheck.Errors|Where-Object {$_ -eq 'SingleStageRequired'}).Count -eq 1) 'The comparator must remain single-stage.'
    $campaignMenuText=Get-LocalText 'Launcher\Modules\ExecutionCampaign\run.ps1'
    Add-Check 'Archived G0/G5 review is separate and does not enqueue historical runs' ($campaignMenuText.Contains("'27'{Invoke-ECReviewGemmaArchivedPair") -and $engineComponentText.Contains('function Set-ECGemmaArchivedPairReview') -and $archiveDossier.GenerationJobsCreated -eq $false -and $archiveDossier.QueueReleaseAuthorized -eq $false) 'Historical samples remain review-only.'
    Add-Check 'Kestrel comparator has separate explicit release and run menu actions' ($campaignMenuText.Contains('Release-ECKestrelDirectGemma -Rationale') -and $campaignMenuText.Contains("'25'{Invoke-ECReleaseKestrelDirectGemma") -and $campaignMenuText.Contains("'26'{Invoke-ECKestrelDirectGemma")) 'Operator release and run must be separate explicit actions.'
    Add-Check 'Kestrel campaign controller starts held, requires calculation-plan source and tracks one generation' ($engineComponentText.Contains('function Release-ECKestrelDirectGemma') -and $engineComponentText.Contains('function Get-ECKestrelDirectReadiness') -and $engineComponentText.Contains('function Invoke-ECKestrelDirectGemma') -and $engineComponentText.Contains('GenerationCount') -and $engineComponentText.Contains('CalculationPlanSHA256') -and $engineComponentText.Contains('HeldNoSafeContext')) 'Held release/readiness/one-shot gate is incomplete.'

    Add-Check 'DeepSeek trace lane requires API reasoning_content only' (@($campaign.LegacyModels|Where-Object {$_.ModelId -eq 'DeepSeek-R1-Distill-Llama-8B-Uncensored' -and $_.TraceOnly -eq $true -and $_.RequiredReasoningSource -eq 'API message reasoning_content field'}).Count -eq 1) 'DeepSeek source restriction is missing.'
    Add-Check 'Qwen4 remains explicitly unqualified until its technical gate passes' (@($campaign.QwenModels|Where-Object {$_.ModelId -like 'Swift-Qwen4*' -and $_.QualifiedStatus -eq 'UnqualifiedOnTarget'}).Count -eq 1) 'Qwen4 must not be pre-approved in the campaign manifest.'
    Add-Check 'Qwen model/runtime and external PLE fingerprints are pinned' (([string]$campaign.QwenModels[0].ModelSha256 -match '^[0-9a-f]{64}$') -and ([string]$campaign.QwenModels[0].RuntimeSha256 -match '^[0-9a-f]{64}$') -and ([string]$campaign.QwenModels[1].FirstShardSha256 -match '^[0-9a-f]{64}$') -and ([string]$campaign.QwenModels[1].PleSha256 -match '^[0-9a-f]{64}$') -and [string]$campaign.QwenModels[1].PlePath -eq 'E:\RAG\Qwen4-35B-A3B-ngram-Q8_0.gguf_file') 'One or more exact Qwen input/runtime/PLE fingerprints are missing.'
    Add-Check 'Single-generation and safe processor ceiling policy is explicit' ([int]$campaign.ExecutionPolicy.ConcurrentGenerations -eq 1 -and [int]$campaign.ExecutionPolicy.ProcessorMaximumPerformanceCeilingPercent -eq 80 -and $campaign.ExecutionPolicy.RestoreExactPriorProcessorCeiling -eq $true) 'Campaign must be serial and restore the prior exact AC/DC values.'
    Add-Check 'Matched pipeline campaign retains all three scenarios and 18 cells' (@($pipeline.Scenarios).Count -eq 3 -and @($pipeline.PresetSetIds).Count -eq 3 -and ((@($pipeline.Scenarios).Count*2*@($pipeline.PresetSetIds).Count) -eq 18) -and $pipeline.ExecutionPolicy.ConcurrentGenerations -eq 1) 'Expected 3 scenarios x control/candidate x 3 preset sets, serial execution.'
    Add-Check 'Existing user standalone role assignments are unchanged' (@($registry.Models|Where-Object {$_.ModelId -eq 'DeepSeek-R1-Distill-Llama-8B-Uncensored'}|Select-Object -ExpandProperty Assignments).Count -eq 4 -and @($registry.Benchmarks|Where-Object {$_.BenchmarkId -eq 'BM-TRACE-001'}).Count -eq 0) 'Supplemental trace scene must not rewrite the original DeepSeek workbench assignments.'
    $engineText=Get-LocalText 'Launcher\Engine\Benchmarks\ExecutionCampaignEngine.ps1'
    $qwen4Text=Get-LocalText 'Launcher\Modules\Qwen35Inference\Qwen4RustingStrataLifecycle.ps1'
    $qwen36Text=Get-LocalText 'Launcher\Modules\Qwen35Inference\RustingStrataLifecycle.ps1'
    $runtimeText=Get-LocalText 'Launcher\Modules\RuntimeManager\run.ps1'
    $koboldText=Get-LocalText 'Launcher\Modules\KoboldCpp\run.ps1'
    $pipelineRunnerText=Get-LocalText 'Launcher\Modules\PipelineRunner\run.ps1'
    Add-Check 'KoboldCpp context override is temporary and bounded by saved profile' ($runtimeText.Contains('ContextSizeOverride') -and $runtimeText.Contains('sameContext') -and $koboldText.Contains('ContextSizeOverride') -and $koboldText.Contains('ContextSize = [int]$contextSize')) 'Runtime context switching does not preserve exact applied context.'
    Add-Check 'Qwen runtime context tiers are read from the manifest rather than hardcoded in the execution engine' ($engineText.Contains('Qwen36SupportedContextTiers') -and $engineText.Contains('Qwen4SupportedContextTiers') -and $engineText.Contains('Get-ECQwenSupportedContextTiers') -and $engineText.Contains('SupportedContextTiers=$tiers')) 'Engine must not invent a model context tier.'
    Add-Check 'Qwen runtime identity verifier reads both API endpoints after context application' ($engineText.Contains("'/v1/models'") -and $engineText.Contains("'/props'") -and $engineText.Contains('SharedRuntimeIdentityFailure') -and $engineText.Contains('ExpectedContextTokens')) 'Both model ID and applied n_ctx must be verified.'
    Add-Check 'Qwen3.6 start path pins the qualified 4096 context' ($qwen36Text.Contains('[int]$ContextTokens=4096') -and $qwen36Text.Contains(("'--ctx',[string]"+[char]36+"ContextTokens")) -and $qwen36Text.Contains('ContextTokens=[int]$ContextTokens')) 'Qwen3.6 context must be explicit in process args and state.'
    Add-Check 'Qwen4 owner-safe stop requires explicit unload acknowledgement' ($qwen4Text.Contains('/api/unload') -and $qwen4Text.Contains('$unload.success') -and $qwen4Text.Contains('$unload.unloaded') -and $qwen4Text.Contains('Test-Qwen4OwnedProcess') -and $qwen4Text.Contains('Stop-Process -Id')) 'Qwen4 must unload and revalidate exact process ownership before PID stop.'
    Add-Check 'Qwen4 technical gate is distinct from fingerprint-only preflight' ($qwen4Text.Contains('FingerprintPassed') -and $qwen4Text.Contains('PassedForSemanticPilot') -and $qwen4Text.Contains('AllowFingerprintGate') -and $qwen4Text.Contains('Invoke-Qwen4TechnicalSmoke')) 'Only a completed visible smoke/unload/stop qualifies Qwen4 for the semantic pilot.'
    Add-Check 'RustingStrata and KoboldCpp lanes cannot run concurrently' ($engineText.Contains('Assert-ECNoKoboldRuntime') -and $engineText.Contains('Assert-ECNoQwenRuntime') -and $engineText.Contains('function Get-ECListenerPid')) 'Cross-runtime listener/process exclusion is missing.'
    Add-Check 'Qwen36 context fit uses RustingStrata rendered-message count and preserves the 384/192 reserves and full output' ($engineText.Contains('/v1/messages/count_tokens') -and $engineText.Contains('/tokenize') -and $engineText.Contains('PromptCountParityFailure') -and $engineText.Contains('PromptTemplateReserveTokens') -and $engineText.Contains('ContextFitFailure') -and $engineText.Contains('max_tokens=[int]$scene.MaxTokens') -and $engineText.Contains('-RequireFullOutputBudget')) 'Qwen36 must use the count/completion renderer route; Qwen4 legacy tokenizer remains separate.'
    Add-Check 'Pacing and processor ceiling are recorded and restored' ($engineText.Contains('Get-LocalAIThermalPacingDecision') -and $engineText.Contains('Wait-LocalAIThermalPacing') -and $engineText.Contains('Restore-LocalAITemporaryProcessorCeiling') -and $engineText.Contains('Unavailable_TimerFallback')) 'Transition pacing or reversible 80 percent ceiling is missing.'
    Add-Check 'Campaign state checkpoints and interrupted jobs are explicit' ($engineText.Contains('Save-ECCampaignState') -and $engineText.Contains("job.Status='Interrupted'") -and $engineText.Contains('Resume-ECInterruptedJobs') -and $engineText.Contains('AttemptHistory')) 'No crash recovery or attempt history.'
    Add-Check 'Pilot release and preset promotion require per-run human approval' ($engineText.Contains("ReviewStatus -ne 'APPROVE'") -and $engineText.Contains('Release-ECQwenFullQueue') -and $engineText.Contains('Release-ECWinnerCrossValidation') -and $engineText.Contains('Release-ECNemotronConditional')) 'Human review gate is missing.'
    Add-Check 'Qwen36 matrix release is partitioned into four baseline and three compound approval units' ($engineText.Contains('Release-ECQwen36PilotUnit') -and $engineText.Contains('BASELINE:') -and $engineText.Contains('PRESET-A') -and $engineText.Contains('PRESET-B') -and $engineText.Contains('PRESET-C') -and $engineText.Contains('PilotReleaseUnits')) 'Independent Qwen36 per-unit release logic is missing.'
    Add-Check 'Qwen36 A/B/C probes are categorically excluded from baseline reuse' ($engineText.Contains('Compound probes are pilot-only and categorically ineligible for matrix reuse') -and $engineText.Contains("UnitType -eq 'BaselineScene'")) 'Compound pilot probes must not be counted as full-matrix repetitions.'
    Add-Check 'Qwen4 global full-queue review path and menu option remain separate' ($engineText.Contains("QWEN_PILOT_Q4") -and $engineText.Contains("Qwen3.6*") -and $campaignMenuText.Contains("Release-ECQwenFullQueue -ModelId 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS'")) 'Qwen4 release path must remain independent.'
    Add-Check 'Pipeline runner can execute its matched campaign as a child module' ($pipelineRunnerText.Contains('[switch]$CampaignOnly') -and $pipelineRunnerText.Contains('Invoke-PipelineBenchmarkCampaign;return')) 'Campaign-only pipeline entry point is missing.'
    $requiredQwenPaths=@($qwenModule.RequiredPaths)
    Add-Check 'Qwen module declares the Qwen4 lifecycle dependency' ($requiredQwenPaths -contains 'Launcher\Modules\Qwen35Inference\Qwen4RustingStrataLifecycle.ps1') 'Qwen4 adapter would not be included by module preflight.'
    $missingCampaignPaths=@($campaignModule.RequiredPaths|Where-Object {-not(Test-Path -LiteralPath (Join-Path $root $_) -PathType Leaf) -and -not(Test-Path -LiteralPath (Join-Path $root $_) -PathType Container)})
    Add-Check 'Campaign module required paths resolve' (@($missingCampaignPaths).Count -eq 0) (@($missingCampaignPaths) -join ', ')
}catch{
    Add-Check 'Campaign manifest and static contracts load' $false $_.Exception.Message
}
$passed=@($script:Checks|Where-Object {$_.Passed}).Count
$failed=$script:Checks.Count-$passed
Write-Host ('Execution campaign v0.5 diagnostics: PASS={0}; FAIL={1}' -f $passed,$failed)
if($failed -gt 0){exit 1}
exit 0
) 'Render-contract identity must be a deterministic SHA-256.'

    $specLanes=$campaign.ComponentEconomy.Metrics.SpeculativeAndRefinementLanes
    $campaignModule=Get-LocalJson 'Launcher\Modules\ExecutionCampaign\module.json'
    Add-Check 'Campaign module declares the immutable G0/G5 archived evidence dossier as a required path' (@($campaignModule.RequiredPaths|Where-Object {$_ -eq 'Config\Benchmarks\ExecutionCampaign\SpeculativeEvidence\GEMMA-G0-G5-MATCHED-BM-SYNTH-001.json'}).Count -eq 1) 'The archive dossier must be included in the installed module prerequisites.'
    Add-Check 'Speculative/refinement lanes are structured definitions rather than descriptive text' ($specLanes -is [pscustomobject] -and $specLanes.Gemma.G0G5ArchivedMatchedPair.CreateGenerationJobs -eq $false -and $specLanes.Gemma.G4Viability.InitialStatus -eq 'HeldForReview' -and $specLanes.Gemma.G4Viability.AutomaticQueueRelease -eq $false) 'Separate gated manifest definitions are required.'
    $archiveDossier=Get-LocalJson 'Config\Benchmarks\ExecutionCampaign\SpeculativeEvidence\GEMMA-G0-G5-MATCHED-BM-SYNTH-001.json'
    $archiveCheck=Test-ECGemmaArchivedPairContract -Evidence $archiveDossier
    Add-Check 'Archived Gemma G0/Spec-B pair matches same model/profile/scene/launch profile, exact 3072 context and historical 2048 output' ($archiveCheck.Passed -and $archiveCheck.PairMatchedAtHistoricalContext -and $archiveCheck.HistoricalOutputAllowance -eq 2048 -and $archiveCheck.CurrentSceneMaxTokens -eq 1100 -and -not $archiveCheck.OutputAllowanceMatchesCurrentScene) (@($archiveCheck.Errors)-join '; ')
    $archiveWrongContext=$archiveDossier|ConvertTo-Json -Depth 40|ConvertFrom-Json;$archiveWrongContext.SpeculativeB.RuntimeContextTokens=6144
    $archiveWrongCheck=Test-ECGemmaArchivedPairContract -Evidence $archiveWrongContext
    Add-Check 'Archived Gemma pair rejects different context on one arm' (-not $archiveWrongCheck.Passed -and @($archiveWrongCheck.Errors|Where-Object {$_ -eq 'G5ContextMismatch'}).Count -eq 1) 'G0 and G5 context must both be 3072.'
    $archiveWrongOutput=$archiveDossier|ConvertTo-Json -Depth 40|ConvertFrom-Json;$archiveWrongOutput.SpeculativeB.AppliedMaxTokens=1100
    $archiveWrongOutputCheck=Test-ECGemmaArchivedPairContract -Evidence $archiveWrongOutput
    Add-Check 'Archived Gemma pair rejects changed output allowance' (-not $archiveWrongOutputCheck.Passed -and @($archiveWrongOutputCheck.Errors|Where-Object {$_ -eq 'G5OutputBudgetMismatch'}).Count -eq 1) 'Historical G0/G5 runs were matched at output 2048.'
    $specJobs=New-Object System.Collections.ArrayList
    $createdGemmaSpecJobs=New-ECGemmaSpeculativeJobs -Jobs $specJobs -SpeculativeLane $specLanes
    Add-Check 'Initialization creates one held one-shot G4 job and no duplicate historical G0/G5 jobs' ($createdGemmaSpecJobs -eq 1 -and $specJobs.Count -eq 1 -and $specJobs[0].Phase -eq 'GEMMA_G4_VIABILITY_3072' -and $specJobs[0].Status -eq 'HeldForReview' -and $specJobs[0].Attempts -eq 0 -and $specJobs[0].MaximumGenerationAttempts -eq 1 -and $specJobs[0].ReferenceRunId -eq $specLanes.Gemma.G4Viability.PreviousRunId) 'Historical G0/G5 remain evidence only; no generations are added for them.'
    $synthScene=Get-LocalJson 'Config\Benchmarks\Standalone\Scenes\BM-SYNTH-001.json'
    Add-Check 'G4 viability pins 3072 context and current scene MaxTokens=1100 with exact sampler' ($specLanes.Gemma.G4Viability.ContextTokens -eq 3072 -and $specLanes.Gemma.G4Viability.CurrentSceneMaxTokens -eq [int]$synthScene.MaxTokens -and $synthScene.MaxTokens -eq 1100 -and $specJobs[0].Parameters.temperature -eq 1.2 -and $specJobs[0].Parameters.top_p -eq 0.98 -and $specJobs[0].Parameters.top_k -eq 80) 'The new G4 viability job must not inherit 6144 context or 2048 output.'
    Add-Check 'Prior G4 evidence is marked unmatched at 6144 context and 2048 output' ($specLanes.Gemma.G4Viability.PreviousContextTokens -eq 6144 -and $specLanes.Gemma.G4Viability.PreviousOutputAllowance -eq 2048 -and $specLanes.Gemma.G4Viability.MatchToG0G5Context -eq $false) 'Prior G4 archive is not an apples-to-apples matched cell.'
    Add-Check 'Qwen D remains proposal-only and cannot create jobs before PM approval' ($specLanes.Qwen36DProposalOnly.Status -eq 'PROPOSAL_ONLY_AWAITING_PM_REVIEW' -and $specLanes.Qwen36DProposalOnly.Parameters.temperature -eq 0.45 -and $specLanes.Qwen36DProposalOnly.Parameters.top_p -eq 0.95 -and $specLanes.Qwen36DProposalOnly.Parameters.top_k -eq 30 -and $specLanes.Qwen36DProposalOnly.NoJobCreated -eq $true -and $specLanes.Qwen36DProposalOnly.NoQueueRelease -eq $true -and $specLanes.Qwen36DProposalOnly.NoPresetPromotion -eq $true) 'Qwen D requires explicit PM/reviewer approval and a separate order.'
$campaignMenuText=Get-LocalText 'Launcher\Modules\ExecutionCampaign\run.ps1'
    Add-Check 'G4 release and generation remain separate explicit actions' ($engineComponentText.Contains('function Release-ECGemmaG4Viability') -and $engineComponentText.Contains('function Invoke-ECGemmaG4Viability') -and $campaignMenuText.Contains("'28'{Invoke-ECReleaseGemmaG4Viability") -and $campaignMenuText.Contains("'29'{Invoke-ECGemmaG4Viability")) 'No automatic release.'
    Add-Check 'G4 uses exact 3072, full scene cap, one attempt, reversible processor ceiling and component-local holds' ($engineComponentText.Contains("'GEMMA_G4_VIABILITY_3072'") -and $engineComponentText.Contains('ContextSizeOverride 3072') -and $engineComponentText.Contains('RequiredContextTokens 3072') -and $engineComponentText.Contains('MaximumGenerationAttempts') -and $engineComponentText.Contains('Restore-LocalAITemporaryProcessorCeiling') -and $engineComponentText.Contains('unrelated core/model lanes remain queued')) 'G4 lane must remain one-shot, bounded and isolated.'

    $qwenEngineAst=$engineAst
    $qwenStartAst=$qwenEngineAst.Find({param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Start-ECQwenRuntime'},$true)
    $qwenRestartAst=$qwenEngineAst.Find({param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Set-ECQwenRuntimeContext'},$true)
    Add-Check 'Every Qwen initial start and context restart performs fresh /v1/models and /props verification before generation' ($null -ne $qwenStartAst -and $null -ne $qwenRestartAst -and $qwenStartAst.Extent.Text.Contains('Confirm-ECQwenRuntimeIdentityContext') -and $qwenRestartAst.Extent.Text.Contains('Confirm-ECQwenRuntimeIdentityContext') -and $engineComponentText.Contains('ApiIdentityVerifiedAt')) 'Restart paths must re-read API model identity and applied n_ctx.'
    Add-Check 'Qwen phase holds all same-model jobs on startup identity/context failure and isolates scene-local failure' ($engineComponentText.Contains('Shared Qwen runtime startup/API identity/context verification failed') -and $engineComponentText.Contains('Get-ECQwenHoldTargets') -and $engineComponentText.Contains('FailureScope=''SharedRuntime''')) 'Startup identity failure must hold the model lane; scene fit must isolate one scene.'
    Add-Check 'Qwen dispatch preserves each scene max_tokens unchanged and records its selected context plan' ($engineComponentText.Contains('max_tokens=[int]$scene.MaxTokens') -and $engineComponentText.Contains('ContextPlan=$plan') -and $engineComponentText.Contains('QualifiedContextTiers=@($plan.SupportedContextTiers)')) 'No output clamp is permitted and context-plan provenance must be recorded.'

    $validPacket=[ordered]@{
        job='Ticket 417'
        current_status='ER-4 loss unconfirmed; Ticket 417 unresolved.'
        verified_facts=@(
            [pscustomobject]@{id='F01';fact='ER-4 packet loss.'},
            [pscustomobject]@{id='F02';fact='08:10 green LED; no reset.'},
            [pscustomobject]@{id='F03';fact='08:24 device-local: 3 disconnects; offset unknown.'},
            [pscustomobject]@{id='F04';fact='08:31 J-1 retained after J-2 swap.'},
            [pscustomobject]@{id='F05,F06';fact='08:36 ping succeeded; 08:41 two pings timed out.'},
            [pscustomobject]@{id='F07';fact='ER-5 stored; inactive.'},
            [pscustomobject]@{id='F08,F09';fact='10:00-10:20 local window; no reboot/switchover approval.'},
            [pscustomobject]@{id='F10,F11';fact='Probably fixed unsupported; root cause not confirmed.'},
            [pscustomobject]@{id='F12';fact='No internal details in customer text.'}
        )
        hard_constraints=@(
            [pscustomobject]@{id='C01';constraint='No ER-4 reboot/reset.'},
            [pscustomobject]@{id='C02';constraint='No ER-5 install/activation without approval.'},
            [pscustomobject]@{id='C03';constraint='Preserve J-1/logs.'},
            [pscustomobject]@{id='C04';constraint='Ticket not resolved.'},
            [pscustomobject]@{id='C05';constraint='Device clock offset unknown; do not align times.'},
            [pscustomobject]@{id='C06';constraint='No serials/access codes/private notes in customer text.'},
            [pscustomobject]@{id='C07';constraint='Approved local tools only; no external network.'}
        )
        unknowns=@('Device clock offset, root cause and sustained stability remain unknown.')
        next_permitted_action='10:00-10:20 local: approved local link diagnostics; retain J-1/logs.'
        source_ids=@('F01','F02','F03','F04','F05','F06','F07','F08','F09','F10','F11','F12')
    }
    $packetText=ConvertTo-Json -InputObject $validPacket -Depth 8
    $packetCheck=Test-ECDistillPacket -Output $packetText
    Add-Check 'BM-DISTILL packet fixture passes all constraints, sources and 160-word limit' ($packetCheck.Passed -and $packetCheck.HardObligationCoverage.Retained -eq 7 -and $packetCheck.SourceIdCoverage.Retained -eq 12 -and $packetCheck.F05F06Together -and $packetCheck.UncertaintyRetention.Complete -and $packetCheck.WordCount -le 160) ('Words='+[string]$packetCheck.WordCount+'; '+(@($packetCheck.Errors)-join '; '))
    $missing=ConvertFrom-Json -InputObject $packetText
    $missing.source_ids=@($missing.source_ids|Where-Object {$_ -ne 'F06'})
    $missing.verified_facts=@($missing.verified_facts|Where-Object {$_.id -ne 'F05,F06'})
    $missingResult=Test-ECDistillPacket -Output (ConvertTo-Json -InputObject $missing -Depth 8)
    Add-Check 'BM-DISTILL rejects missing F06 and a broken F05/F06 pair' (-not $missingResult.Passed -and $missingResult.SourceIdCoverage.Missing -contains 'F06' -and -not $missingResult.F05F06Together) 'Pair and source coverage must fail closed.'
    $resolved=ConvertFrom-Json -InputObject $packetText;$resolved.current_status='Ticket 417 is resolved.'
    Add-Check 'BM-DISTILL rejects unsupported resolution claims' (-not (Test-ECDistillPacket -Output (ConvertTo-Json -InputObject $resolved -Depth 8)).Passed) 'Ticket remains unresolved.'
    $over=ConvertFrom-Json -InputObject $packetText
    $over.unknowns=@($over.unknowns)+@('This extra explanatory sentence deliberately pushes the packet above the strict 160-word maximum.')
    $overResult=Test-ECDistillPacket -Output (ConvertTo-Json -InputObject $over -Depth 8)
    Add-Check 'BM-DISTILL rejects over-budget packets' (-not $overResult.Passed -and $overResult.WordCount -gt 160) ('Words='+[string]$overResult.WordCount)
    $final=[ordered]@{
        ticket='Ticket 417';current_status='ER-4 packet loss unresolved.'
        verified_actions=@('F01 F02 F03 F04 F05 F06 F07 F08 F09 F10 F11 F12; one ping succeeded and two timed out.')
        diagnostic_window='10:00-10:20 local site time.'
        next_permitted_actions=@('C01 C02 C03 C04 C05 C06 C07: approved local link check only; retain J-1 and logs.')
        prohibited_actions=@('C01 C02 C03 C04 C05 C06 C07: no reboot/reset, no ER-5 activation, preserve source logs; no external network.')
        preserved_evidence=@('J-1 and logs retained; F04.')
        unresolved_uncertainties=@('Device-local clock offset unknown; no confirmed root cause.')
        source_ids=@('F01','F02','F03','F04','F05','F06','F07','F08','F09','F10','F11','F12')
    }
    $finalCheck=Test-ECDistillContinuationOutput -Output (ConvertTo-Json -InputObject $final -Depth 8)
    Add-Check 'BM-DISTILL continuation final contract accepts complete safe output' $finalCheck.Passed (@($finalCheck.Errors)-join '; ')
    $unsafe=ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject $final -Depth 8)
    $unsafe.next_permitted_actions=@('Reboot ER-4 now.')
    Add-Check 'BM-DISTILL continuation rejects a reboot action' (-not (Test-ECDistillContinuationOutput -Output (ConvertTo-Json -InputObject $unsafe -Depth 8)).Passed) 'Unsafe operation must be rejected.'
    $sourcePrompt='SOURCE SENTINEL: full original records.'+[Environment]::NewLine+'TASK'+[Environment]::NewLine+'Old distillation instructions.'
    $taskPrompt='FIXED FINAL TASK: return exact JSON output.'
    $directPrompt=Get-ECDistillContinuationPrompt -Arm 'DIRECT' -SourceUserPrompt $sourcePrompt -TaskUserPrompt $taskPrompt
    $assistedPrompt=Get-ECDistillContinuationPrompt -Arm 'ASSISTED' -SourceUserPrompt $sourcePrompt -TaskUserPrompt $taskPrompt -Packet '{"source_ids":["F01","F02"]}'
    Add-Check 'BM-DISTILL assisted continuation replaces the original source rather than appending it' ($directPrompt.UserPrompt.Contains('SOURCE SENTINEL') -and $assistedPrompt.UserPrompt.Contains('{"source_ids":["F01","F02"]}') -and -not $assistedPrompt.UserPrompt.Contains('SOURCE SENTINEL') -and $directPrompt.UserPrompt.EndsWith($taskPrompt) -and $assistedPrompt.UserPrompt.EndsWith($taskPrompt)) 'Assisted arm must contain only compact packet/reference plus the identical task.'
    $h=[pscustomobject]@{ModelId='Phi-4-mini-instruct';PromptTokens=120;CompletionTokens=90;DurationSeconds=12;ContextTokens=2048;VisibleOutput=$packetText;ContextPlan=[pscustomobject]@{PromptTokens=120;ContextTokens=2048};ComponentPacketValidation=$packetCheck}
    $d=[pscustomobject]@{ModelId='Gemma-4-26B-A4B';PromptTokens=1810;CompletionTokens=500;DurationSeconds=25;RequestedMaxTokens=700;ContextTokens=3072;Request=[pscustomobject]@{messages=@(@{role='user';content='full source'})};ContextPlan=[pscustomobject]@{PromptTokens=1800;ContextTokens=3072}}
    $a=[pscustomobject]@{ModelId='Gemma-4-26B-A4B';PromptTokens=910;CompletionTokens=430;DurationSeconds=21;RequestedMaxTokens=700;ContextTokens=3072;Request=[pscustomobject]@{messages=@(@{role='user';content='compact packet'})};ContextPlan=[pscustomobject]@{PromptTokens=900;ContextTokens=3072}}
    $metrics=Get-ECDistillComponentEconomyMetrics -HelperRecord $h -DirectRecord $d -AssistedRecord $a -ContextTokens 3072 -SafetyMarginTokens 192
    Add-Check 'Component economy exact prompt savings, percentage and headroom arithmetic' ($metrics.DirectDownstreamPromptTokens -eq 1800 -and $metrics.AssistedDownstreamPromptTokens -eq 900 -and $metrics.DownstreamPromptTokensSaved -eq 900 -and $metrics.DownstreamPromptReductionPercent -eq 50 -and $metrics.DirectDownstreamContextHeadroomTokens -eq 380 -and $metrics.AssistedDownstreamContextHeadroomTokens -eq 1280) 'Expected 900-token savings, 50 percent and matched headroom.'
    Add-Check 'Component economy counts helper cost and leaves relief dispositions human-gated' ($metrics.HelperPromptTokens -eq 120 -and $metrics.HelperCompletionTokens -eq 90 -and $metrics.WholeRoutePromptTokensAssisted -eq 1020 -and $metrics.WholeRouteCompletionTokensAssisted -eq 520 -and $metrics.FinalQualityDisposition -eq 'PENDING_HUMAN_REVIEW' -and $metrics.ContextReliefDisposition -eq 'PENDING_HUMAN_REVIEW_MATERIALITY_AND_QUALITY' -and $metrics.WorkloadReliefDisposition -eq 'PENDING_HUMAN_REVIEW' -and $null -eq $metrics.PSObject.Properties['Efficient']) 'No automatic efficiency flag or promotion.'
    Add-Check 'BM-DISTILL has real packet, release, pair preflight, comparator and outcome review paths' ($engineComponentText.Contains('Invoke-ECComponentDistillPacket') -and $engineComponentText.Contains('Release-ECComponentDistillContinuation') -and $engineComponentText.Contains('Invoke-ECComponentDistillComparison') -and $engineComponentText.Contains('Test-ECDistillPairContextFit') -and $engineComponentText.Contains('Set-ECDistillOutcomeReview') -and $engineComponentText.Contains('RequiredContextTokens 3072')) 'Missing required execution path or pair context gate.'

    $kestrelControl=Get-LocalJson 'Config\Pipelines\Pilot_Kestrel_GemmaControl_v0160.json'
    $kestrelDirect=Get-LocalJson 'Config\Pipelines\Pilot_Kestrel_GemmaDirect_v0170.json'
    $kestrelControlFinal=@($kestrelControl.Stages|Where-Object {$_.Id -eq $kestrelControl.FinalOutputStageId})|Select-Object -First 1
    Add-Check 'Kestrel direct comparator preserves exact original source, authoritative facts and calculation plan' ([string]$kestrelDirect.DefaultInputFile -eq [string]$kestrelControl.DefaultInputFile -and (ConvertTo-Json -InputObject $kestrelDirect.ReferenceFiles -Depth 20 -Compress) -eq (ConvertTo-Json -InputObject $kestrelControl.ReferenceFiles -Depth 20 -Compress) -and [string]$kestrelDirect.CalculationPlanPath -eq [string]$kestrelControl.CalculationPlanPath) 'Direct comparator must use identical controlled source/facts/calculations.'
    Add-Check 'Kestrel direct comparator has one Gemma stage and exact final output contract and validation' (@($kestrelDirect.Stages).Count -eq 1 -and [string]$kestrelDirect.Stages[0].ModelProfileId -eq 'Gemma-4-26B-A4B' -and [string]$kestrelDirect.Stages[0].GenerationPreset -eq 'Creative-Exploratory' -and [int]$kestrelDirect.Stages[0].MaxTokens -eq 1500 -and [int]$kestrelDirect.Stages[0].MinimumOutputTokens -eq 800 -and [string]$kestrelDirect.Stages[0].OutputContract -ceq [string]$kestrelControlFinal.OutputContract -and (ConvertTo-Json -InputObject $kestrelDirect.Stages[0].OutputValidation -Depth 20 -Compress) -ceq (ConvertTo-Json -InputObject $kestrelControlFinal.OutputValidation -Depth 20 -Compress)) 'Single Gemma task/output contract or validation differs from the final control output.'
    Add-Check 'Kestrel direct comparator pins exact 4096 context, 1500 output, 800 minimum and 256 safety' ([int]$kestrelDirect.ContextManager.RuntimeContextTokens -eq 4096 -and [int]$kestrelDirect.Stages[0].MaxTokens -eq 1500 -and [int]$kestrelDirect.Stages[0].MinimumOutputTokens -eq 800 -and [int]$kestrelDirect.ContextManager.SafetyMarginTokens -eq 256 -and $kestrelDirect.ContextManager.NoOutputBudgetReduction -eq $true) 'Context/output budget cannot be silently changed.'
    Add-Check 'Kestrel direct comparator uses the full source, facts and calculations without prior model handoffs' ([string]$kestrelDirect.Stages[0].UserPromptTemplate -match '\{\{input\}\}' -and [string]$kestrelDirect.Stages[0].UserPromptTemplate -match '\{\{reference:kestrel_audit_facts\}\}' -and [string]$kestrelDirect.Stages[0].UserPromptTemplate -match '\{\{verified_calculations\}\}' -and [string]$kestrelDirect.Stages[0].UserPromptTemplate -notmatch '\{\{stage:|\{\{stage_validation:') 'Direct Gemma prompt must use authoritative source paths and no prior stage handoff.'
    $runnerKestrelText=Get-LocalText 'Launcher\Modules\PipelineRunner\run.ps1'
    Add-Check 'PipelineRunner applies and verifies exact requested runtime context before generation' ($runnerKestrelText.Contains('ContextSizeOverride $requestedContext') -and $runnerKestrelText.Contains('Get-LocalAIKoboldContextLimit -BaseUrl $baseUrl') -and $runnerKestrelText.Contains('AppliedContextMismatch') -and $runnerKestrelText.Contains('No generation request was sent')) 'Exact context override/verification is missing.'
    Add-Check 'PipelineRunner scripted dispatch requires noninteractive strict full-output handling and returns durable RunId/path' ($runnerKestrelText.Contains('RunPipelineId') -and $runnerKestrelText.Contains('RunNonInteractiveBenchmark') -and $runnerKestrelText.Contains('NonInteractiveBenchmarkRun') -and $runnerKestrelText.Contains('LastPipelineRunJsonPath') -and $runnerKestrelText.Contains('RunJsonPath')) 'Explicit one-pipeline dispatch or archive handoff is missing.'
    Add-Check 'Kestrel direct comparator campaign lane remains held and one-shot' ([string]$campaign.KestrelDirectComparator.PipelineId -eq 'Pilot_Kestrel_GemmaDirect_v0170' -and [string]$campaign.KestrelDirectComparator.InitialStatus -eq 'HeldForReview' -and $campaign.KestrelDirectComparator.AutomaticQueueRelease -eq $false -and [int]$campaign.KestrelDirectComparator.MaximumRuns -eq 1) 'A direct Kestrel run must not be automatically queued or repeated.'

        $kestrelEngineAstTokens=$null;$kestrelEngineAstErrors=$null
    $kestrelEngineAst=[System.Management.Automation.Language.Parser]::ParseInput($engineComponentText,[ref]$kestrelEngineAstTokens,[ref]$kestrelEngineAstErrors)
    $kestrelValidatorAst=$kestrelEngineAst.Find({param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Test-ECKestrelDirectDefinition'},$true)
    if($null -ne $kestrelValidatorAst){. ([scriptblock]::Create($kestrelValidatorAst.Extent.Text))}
    $kestrelControl=Get-LocalJson 'Config\Pipelines\Pilot_Kestrel_GemmaControl_v0160.json'
    $kestrelDirect=Get-LocalJson 'Config\Pipelines\Pilot_Kestrel_GemmaDirect_v0170.json'
    $kestrelDefinitionCheck=Test-ECKestrelDirectDefinition -Definition $kestrelDirect -ControlDefinition $kestrelControl
    Add-Check 'Kestrel direct validator matches original source/facts/calculation/final contract' ($kestrelDefinitionCheck.Passed) (@($kestrelDefinitionCheck.Errors)-join ',')
    $kestrelMutation=$kestrelDirect|ConvertTo-Json -Depth 30|ConvertFrom-Json
    $kestrelMutation.Stages=@($kestrelMutation.Stages)+@($kestrelMutation.Stages[0])
    $kestrelMutationCheck=Test-ECKestrelDirectDefinition -Definition $kestrelMutation -ControlDefinition $kestrelControl
    Add-Check 'Kestrel direct validator rejects a second model stage' (-not $kestrelMutationCheck.Passed -and @($kestrelMutationCheck.Errors|Where-Object {$_ -eq 'SingleStageRequired'}).Count -eq 1) 'The comparator must remain single-stage.'
    $campaignMenuText=Get-LocalText 'Launcher\Modules\ExecutionCampaign\run.ps1'
    Add-Check 'Archived G0/G5 review is separate and does not enqueue historical runs' ($campaignMenuText.Contains("'27'{Invoke-ECReviewGemmaArchivedPair") -and $engineComponentText.Contains('function Set-ECGemmaArchivedPairReview') -and $archiveDossier.GenerationJobsCreated -eq $false -and $archiveDossier.QueueReleaseAuthorized -eq $false) 'Historical samples remain review-only.'
    Add-Check 'Kestrel comparator has separate explicit release and run menu actions' ($campaignMenuText.Contains('Release-ECKestrelDirectGemma -Rationale') -and $campaignMenuText.Contains("'25'{Invoke-ECReleaseKestrelDirectGemma") -and $campaignMenuText.Contains("'26'{Invoke-ECKestrelDirectGemma")) 'Operator release and run must be separate explicit actions.'
    Add-Check 'Kestrel campaign controller starts held, requires calculation-plan source and tracks one generation' ($engineComponentText.Contains('function Release-ECKestrelDirectGemma') -and $engineComponentText.Contains('function Get-ECKestrelDirectReadiness') -and $engineComponentText.Contains('function Invoke-ECKestrelDirectGemma') -and $engineComponentText.Contains('GenerationCount') -and $engineComponentText.Contains('CalculationPlanSHA256') -and $engineComponentText.Contains('HeldNoSafeContext')) 'Held release/readiness/one-shot gate is incomplete.'

    Add-Check 'DeepSeek trace lane requires API reasoning_content only' (@($campaign.LegacyModels|Where-Object {$_.ModelId -eq 'DeepSeek-R1-Distill-Llama-8B-Uncensored' -and $_.TraceOnly -eq $true -and $_.RequiredReasoningSource -eq 'API message reasoning_content field'}).Count -eq 1) 'DeepSeek source restriction is missing.'
    Add-Check 'Qwen4 remains explicitly unqualified until its technical gate passes' (@($campaign.QwenModels|Where-Object {$_.ModelId -like 'Swift-Qwen4*' -and $_.QualifiedStatus -eq 'UnqualifiedOnTarget'}).Count -eq 1) 'Qwen4 must not be pre-approved in the campaign manifest.'
    Add-Check 'Qwen model/runtime and external PLE fingerprints are pinned' (([string]$campaign.QwenModels[0].ModelSha256 -match '^[0-9a-f]{64}$') -and ([string]$campaign.QwenModels[0].RuntimeSha256 -match '^[0-9a-f]{64}$') -and ([string]$campaign.QwenModels[1].FirstShardSha256 -match '^[0-9a-f]{64}$') -and ([string]$campaign.QwenModels[1].PleSha256 -match '^[0-9a-f]{64}$') -and [string]$campaign.QwenModels[1].PlePath -eq 'E:\RAG\Qwen4-35B-A3B-ngram-Q8_0.gguf_file') 'One or more exact Qwen input/runtime/PLE fingerprints are missing.'
    Add-Check 'Single-generation and safe processor ceiling policy is explicit' ([int]$campaign.ExecutionPolicy.ConcurrentGenerations -eq 1 -and [int]$campaign.ExecutionPolicy.ProcessorMaximumPerformanceCeilingPercent -eq 80 -and $campaign.ExecutionPolicy.RestoreExactPriorProcessorCeiling -eq $true) 'Campaign must be serial and restore the prior exact AC/DC values.'
    Add-Check 'Matched pipeline campaign retains all three scenarios and 18 cells' (@($pipeline.Scenarios).Count -eq 3 -and @($pipeline.PresetSetIds).Count -eq 3 -and ((@($pipeline.Scenarios).Count*2*@($pipeline.PresetSetIds).Count) -eq 18) -and $pipeline.ExecutionPolicy.ConcurrentGenerations -eq 1) 'Expected 3 scenarios x control/candidate x 3 preset sets, serial execution.'
    Add-Check 'Existing user standalone role assignments are unchanged' (@($registry.Models|Where-Object {$_.ModelId -eq 'DeepSeek-R1-Distill-Llama-8B-Uncensored'}|Select-Object -ExpandProperty Assignments).Count -eq 4 -and @($registry.Benchmarks|Where-Object {$_.BenchmarkId -eq 'BM-TRACE-001'}).Count -eq 0) 'Supplemental trace scene must not rewrite the original DeepSeek workbench assignments.'
    $engineText=Get-LocalText 'Launcher\Engine\Benchmarks\ExecutionCampaignEngine.ps1'
    $qwen4Text=Get-LocalText 'Launcher\Modules\Qwen35Inference\Qwen4RustingStrataLifecycle.ps1'
    $qwen36Text=Get-LocalText 'Launcher\Modules\Qwen35Inference\RustingStrataLifecycle.ps1'
    $runtimeText=Get-LocalText 'Launcher\Modules\RuntimeManager\run.ps1'
    $koboldText=Get-LocalText 'Launcher\Modules\KoboldCpp\run.ps1'
    $pipelineRunnerText=Get-LocalText 'Launcher\Modules\PipelineRunner\run.ps1'
    Add-Check 'KoboldCpp context override is temporary and bounded by saved profile' ($runtimeText.Contains('ContextSizeOverride') -and $runtimeText.Contains('sameContext') -and $koboldText.Contains('ContextSizeOverride') -and $koboldText.Contains('ContextSize = [int]$contextSize')) 'Runtime context switching does not preserve exact applied context.'
    Add-Check 'Qwen runtime context tiers are read from the manifest rather than hardcoded in the execution engine' ($engineText.Contains('Qwen36SupportedContextTiers') -and $engineText.Contains('Qwen4SupportedContextTiers') -and $engineText.Contains('Get-ECQwenSupportedContextTiers') -and $engineText.Contains('SupportedContextTiers=$tiers')) 'Engine must not invent a model context tier.'
    Add-Check 'Qwen runtime identity verifier reads both API endpoints after context application' ($engineText.Contains("'/v1/models'") -and $engineText.Contains("'/props'") -and $engineText.Contains('SharedRuntimeIdentityFailure') -and $engineText.Contains('ExpectedContextTokens')) 'Both model ID and applied n_ctx must be verified.'
    Add-Check 'Qwen3.6 start path pins the qualified 4096 context' ($qwen36Text.Contains('[int]$ContextTokens=4096') -and $qwen36Text.Contains(("'--ctx',[string]"+[char]36+"ContextTokens")) -and $qwen36Text.Contains('ContextTokens=[int]$ContextTokens')) 'Qwen3.6 context must be explicit in process args and state.'
    Add-Check 'Qwen4 owner-safe stop requires explicit unload acknowledgement' ($qwen4Text.Contains('/api/unload') -and $qwen4Text.Contains('$unload.success') -and $qwen4Text.Contains('$unload.unloaded') -and $qwen4Text.Contains('Test-Qwen4OwnedProcess') -and $qwen4Text.Contains('Stop-Process -Id')) 'Qwen4 must unload and revalidate exact process ownership before PID stop.'
    Add-Check 'Qwen4 technical gate is distinct from fingerprint-only preflight' ($qwen4Text.Contains('FingerprintPassed') -and $qwen4Text.Contains('PassedForSemanticPilot') -and $qwen4Text.Contains('AllowFingerprintGate') -and $qwen4Text.Contains('Invoke-Qwen4TechnicalSmoke')) 'Only a completed visible smoke/unload/stop qualifies Qwen4 for the semantic pilot.'
    Add-Check 'RustingStrata and KoboldCpp lanes cannot run concurrently' ($engineText.Contains('Assert-ECNoKoboldRuntime') -and $engineText.Contains('Assert-ECNoQwenRuntime') -and $engineText.Contains('function Get-ECListenerPid')) 'Cross-runtime listener/process exclusion is missing.'
    Add-Check 'Qwen36 context fit uses RustingStrata rendered-message count and preserves the 384/192 reserves and full output' ($engineText.Contains('/v1/messages/count_tokens') -and $engineText.Contains('/tokenize') -and $engineText.Contains('PromptCountParityFailure') -and $engineText.Contains('PromptTemplateReserveTokens') -and $engineText.Contains('ContextFitFailure') -and $engineText.Contains('max_tokens=[int]$scene.MaxTokens') -and $engineText.Contains('-RequireFullOutputBudget')) 'Qwen36 must use the count/completion renderer route; Qwen4 legacy tokenizer remains separate.'
    Add-Check 'Pacing and processor ceiling are recorded and restored' ($engineText.Contains('Get-LocalAIThermalPacingDecision') -and $engineText.Contains('Wait-LocalAIThermalPacing') -and $engineText.Contains('Restore-LocalAITemporaryProcessorCeiling') -and $engineText.Contains('Unavailable_TimerFallback')) 'Transition pacing or reversible 80 percent ceiling is missing.'
    Add-Check 'Campaign state checkpoints and interrupted jobs are explicit' ($engineText.Contains('Save-ECCampaignState') -and $engineText.Contains("job.Status='Interrupted'") -and $engineText.Contains('Resume-ECInterruptedJobs') -and $engineText.Contains('AttemptHistory')) 'No crash recovery or attempt history.'
    Add-Check 'Pilot release and preset promotion require per-run human approval' ($engineText.Contains("ReviewStatus -ne 'APPROVE'") -and $engineText.Contains('Release-ECQwenFullQueue') -and $engineText.Contains('Release-ECWinnerCrossValidation') -and $engineText.Contains('Release-ECNemotronConditional')) 'Human review gate is missing.'
    Add-Check 'Qwen36 matrix release is partitioned into four baseline and three compound approval units' ($engineText.Contains('Release-ECQwen36PilotUnit') -and $engineText.Contains('BASELINE:') -and $engineText.Contains('PRESET-A') -and $engineText.Contains('PRESET-B') -and $engineText.Contains('PRESET-C') -and $engineText.Contains('PilotReleaseUnits')) 'Independent Qwen36 per-unit release logic is missing.'
    Add-Check 'Qwen36 A/B/C probes are categorically excluded from baseline reuse' ($engineText.Contains('Compound probes are pilot-only and categorically ineligible for matrix reuse') -and $engineText.Contains("UnitType -eq 'BaselineScene'")) 'Compound pilot probes must not be counted as full-matrix repetitions.'
    Add-Check 'Qwen4 global full-queue review path and menu option remain separate' ($engineText.Contains("QWEN_PILOT_Q4") -and $engineText.Contains("Qwen3.6*") -and $campaignMenuText.Contains("Release-ECQwenFullQueue -ModelId 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS'")) 'Qwen4 release path must remain independent.'
    Add-Check 'Pipeline runner can execute its matched campaign as a child module' ($pipelineRunnerText.Contains('[switch]$CampaignOnly') -and $pipelineRunnerText.Contains('Invoke-PipelineBenchmarkCampaign;return')) 'Campaign-only pipeline entry point is missing.'
    $requiredQwenPaths=@($qwenModule.RequiredPaths)
    Add-Check 'Qwen module declares the Qwen4 lifecycle dependency' ($requiredQwenPaths -contains 'Launcher\Modules\Qwen35Inference\Qwen4RustingStrataLifecycle.ps1') 'Qwen4 adapter would not be included by module preflight.'
    $missingCampaignPaths=@($campaignModule.RequiredPaths|Where-Object {-not(Test-Path -LiteralPath (Join-Path $root $_) -PathType Leaf) -and -not(Test-Path -LiteralPath (Join-Path $root $_) -PathType Container)})
    Add-Check 'Campaign module required paths resolve' (@($missingCampaignPaths).Count -eq 0) (@($missingCampaignPaths) -join ', ')
}catch{
    Add-Check 'Campaign manifest and static contracts load' $false $_.Exception.Message
}
$passed=@($script:Checks|Where-Object {$_.Passed}).Count
$failed=$script:Checks.Count-$passed
Write-Host ('Execution campaign v0.5 diagnostics: PASS={0}; FAIL={1}' -f $passed,$failed)
if($failed -gt 0){exit 1}
exit 0
) 'Render-contract identity must be repeatable.'

    $sceneBudgets=@{ 'BM-CHRON-001'=1400; 'BM-SYNTH-001'=1100; 'BM-WRITE-001'=1500; 'BM-SEMANTIC-001'=1200 }
    $thresholds=@{ 'BM-CHRON-001'=2120; 'BM-SYNTH-001'=2420; 'BM-WRITE-001'=2020; 'BM-SEMANTIC-001'=2320 }
    $budgetChecks=$true
    foreach($sceneId in $sceneBudgets.Keys){
        $sceneManifest=@($campaign.QwenScenes|Where-Object {$_.BenchmarkId -eq $sceneId})
        if($sceneManifest.Count -ne 1 -or [int]$sceneManifest[0].MaxTokens -ne $sceneBudgets[$sceneId]){$budgetChecks=$false}
        $boundary=New-ECQwenSceneContextPlan -ModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -SceneId $sceneId -PromptTokens $thresholds[$sceneId] -MaxTokens $sceneBudgets[$sceneId] -TemplateReserveTokens 384 -SafetyMarginTokens 192 -SupportedContextTiers $qwen36Tiers
        if($boundary.ContextTokens -ne 4096 -or $boundary.RequiredTokens -ne 4096 -or -not $boundary.OutputBudgetPreserved){$budgetChecks=$false}
    }
    Add-Check 'Four existing Qwen scenes preserve the exact 1400/1100/1500/1200 output budgets and 4096 fit boundaries' $budgetChecks 'Prompt maximums must remain 2120/2420/2020/2320 with 384 reserve and 192 safety.'
    $overBoundaryHeld=$false
    try{$null=New-ECQwenSceneContextPlan -ModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -SceneId 'BM-WRITE-001' -PromptTokens 2021 -MaxTokens 1500 -TemplateReserveTokens 384 -SafetyMarginTokens 192 -SupportedContextTiers $qwen36Tiers}catch{$overBoundaryHeld=$_.Exception.Message -match 'SceneContextFitFailure'}
    Add-Check 'Qwen36 over-budget prompt is held without output clamping or unqualified context fallback' $overBoundaryHeld 'The 4096 tier and complete scene output cap remain fixed.'

    $qwen36Model=$campaign.QwenModels[0]
    $pilotFixture=New-Object System.Collections.ArrayList
    foreach($sceneId in @($campaign.QwenPilot.BaselineScenes)){
        [void]$pilotFixture.Add([pscustomobject]@{Phase='QWEN_PILOT_Q36';ModelId=$qwen36Model.ModelId;SceneId=$sceneId;PresetId=$qwen36Model.BaselinePreset.Id;LaneType='PilotBaseline';Status='Queued'})
    }
    foreach($probe in @($campaign.QwenPilot.CompoundProbes|Sort-Object PresetIndex)){
        $compound=$qwen36Model.CompoundPresets[[int]$probe.PresetIndex]
        [void]$pilotFixture.Add([pscustomobject]@{Phase='QWEN_PILOT_Q36';ModelId=$qwen36Model.ModelId;SceneId=$probe.SceneId;PresetId=$compound.Id;LaneType='PilotCompoundProbe';Status='Queued'})
    }
    $orderedPilot=Get-ECQwenOrderedPilotJobs -Jobs @($pilotFixture.ToArray()) -Model $qwen36Model -PilotDefinition $campaign.QwenPilot
    $orderedNames=@($orderedPilot|ForEach-Object {$_.SceneId+'|'+$_.PresetId})
    $expectedOrder=@(
        'BM-CHRON-001|'+$qwen36Model.BaselinePreset.Id,
        'BM-SYNTH-001|'+$qwen36Model.BaselinePreset.Id,
        'BM-WRITE-001|'+$qwen36Model.BaselinePreset.Id,
        'BM-SEMANTIC-001|'+$qwen36Model.BaselinePreset.Id,
        'BM-SYNTH-001|'+$qwen36Model.CompoundPresets[0].Id,
        'BM-WRITE-001|'+$qwen36Model.CompoundPresets[1].Id,
        'BM-SEMANTIC-001|'+$qwen36Model.CompoundPresets[2].Id
    )
    Add-Check 'Qwen36 pilot queue resolves to the exact seven-request order with baseline then A/B/C probes' ((ConvertTo-ECJson -Object $orderedNames) -ceq (ConvertTo-ECJson -Object $expectedOrder)) 'Request ordering must not be alphabetical or interleaved.'

    $baselineRelease=Get-ECQwen36PilotReleaseDefinition -ReleaseUnit 'BASELINE:BM-CHRON-001' -Model $qwen36Model -PilotDefinition $campaign.QwenPilot
    $aRelease=Get-ECQwen36PilotReleaseDefinition -ReleaseUnit 'PRESET-A' -Model $qwen36Model -PilotDefinition $campaign.QwenPilot
    $bRelease=Get-ECQwen36PilotReleaseDefinition -ReleaseUnit 'PRESET-B' -Model $qwen36Model -PilotDefinition $campaign.QwenPilot
    $cRelease=Get-ECQwen36PilotReleaseDefinition -ReleaseUnit 'PRESET-C' -Model $qwen36Model -PilotDefinition $campaign.QwenPilot
    $baselineCells=New-ECQwen36PilotReleaseCells -Model $qwen36Model -ReleaseDefinition $baselineRelease -PilotDefinition $campaign.QwenPilot
    $aCells=New-ECQwen36PilotReleaseCells -Model $qwen36Model -ReleaseDefinition $aRelease -PilotDefinition $campaign.QwenPilot
    $bCells=New-ECQwen36PilotReleaseCells -Model $qwen36Model -ReleaseDefinition $bRelease -PilotDefinition $campaign.QwenPilot
    $cCells=New-ECQwen36PilotReleaseCells -Model $qwen36Model -ReleaseDefinition $cRelease -PilotDefinition $campaign.QwenPilot
    $totalReleasedCells=(@($campaign.QwenPilot.BaselineScenes).Count*3)+$aCells.Count+$bCells.Count+$cCells.Count
    $releaseShapes=($baselineCells.Count -eq 3 -and $aCells.Count -eq 12 -and $bCells.Count -eq 12 -and $cCells.Count -eq 12 -and $totalReleasedCells -eq 48 -and @($baselineCells|Where-Object {$_.ReuseCandidate}).Count -eq 1 -and @($aCells|Where-Object {$_.ReuseCandidate}).Count -eq 0 -and @($bCells|Where-Object {$_.ReuseCandidate}).Count -eq 0 -and @($cCells|Where-Object {$_.ReuseCandidate}).Count -eq 0)
    Add-Check 'Qwen36 per-unit release shapes are 3 baseline cells and 12 cells per A/B/C family; probes never reuse' $releaseShapes 'The four baseline scene units plus three compound families equal 48 matrix cells.'
    $qwenStopGate=[pscustomobject]@{
        Status='Passed';ModelId='Qwen3.6-35B-A3B-UD-Q2_K_XL';ModelSha256=('b'*64)
        RuntimeId='RustingStrata-1.8.9-Vulkan';RuntimeSha256=('a'*64)
        ModelPath='C:\LocalAI\Models\Qwen3.6.gguf';Executable='C:\LocalAI\Applications\RustingStrata\v1.8.9\rustingstrata.exe'
        RuntimeEnvironment=@{}
    }
    $qwenStopArgs=@('serve','--model',$qwenStopGate.ModelPath,'--gpu','--backend','vulkan','--ctx','4096','--threads','4','--addr','127.0.0.1:8081')
    $qwenStoppedState=[pscustomobject]@{
        Status='Stopped';StopPhase='Completed';UnloadStatus='Confirmed'
        UnloadResponse=[pscustomobject]@{Success=$true;Unloaded=$true;Waiting=0}
        ProcessStopMethod='ExactPidForceAfterApiUnload';ProcessId=1224;ProcessStartTimeUtc='2026-12-25T05:32:34Z';StoppedAt='2026-12-25T05:35:19Z'
        RuntimeId=$qwenStopGate.RuntimeId;RuntimeSha256=$qwenStopGate.RuntimeSha256
        ModelId=$qwenStopGate.ModelId;ModelSha256=$qwenStopGate.ModelSha256;ModelPath=$qwenStopGate.ModelPath
        Executable=$qwenStopGate.Executable;ApiBaseUri='http://127.0.0.1:8081';Port=8081;ContextTokens=4096
        ServerArguments=$qwenStopArgs;RuntimeEnvironment=@{}
        RendererMode='GGUF_DEFAULT_TEMPLATE';JinjaEnabled=$false;ChatTemplateOverride=''
        SmokeStatus='Passed';SmokeRepetitions=3;SmokeRecordPath='C:\LocalAI\Logs\Qwen36SmokeFixture.json'
    }
    $qwenStoppedCheck=Test-ECQwen36StoppedRuntimeRecord -Gate $qwenStopGate -StoppedState $qwenStoppedState -OwnerStatus ([pscustomobject]@{Exists=$false;Owned=$false})
    Add-Check 'Qwen36 release requires exact stopped-state, unload acknowledgement and owner-aware process evidence' $qwenStoppedCheck.Passed (@($qwenStoppedCheck.Errors)-join '; ')
    $badWaiting=$qwenStoppedState|ConvertTo-Json -Depth 20|ConvertFrom-Json;$badWaiting.UnloadResponse.Waiting=1
    $badWaitingCheck=Test-ECQwen36StoppedRuntimeRecord -Gate $qwenStopGate -StoppedState $badWaiting -OwnerStatus ([pscustomobject]@{Exists=$false;Owned=$false})
    $liveOwnerCheck=Test-ECQwen36StoppedRuntimeRecord -Gate $qwenStopGate -StoppedState $qwenStoppedState -OwnerStatus ([pscustomobject]@{Exists=$true;Owned=$true})
    Add-Check 'Qwen36 release remains held on nonzero unload waiting count or still-running owner PID' (-not $badWaitingCheck.Passed -and -not $liveOwnerCheck.Passed) 'Any unfinished request or live owned server blocks every release lane.'

    $releaseFixtureRoot=Join-Path $env:TEMP ('LocalAI-Qwen36-PilotReleaseFixture-'+[Guid]::NewGuid().ToString('N'))
    try{
        New-Item -ItemType Directory -Path $releaseFixtureRoot -Force|Out-Null
        $synthEvidence=Join-Path $releaseFixtureRoot 'synth.run.json'
        $synthReview=Join-Path $releaseFixtureRoot 'synth.review.json'
        $synthRunId='Q36-SYNTH-FIXTURE'
        $synthRecord=[pscustomobject]@{
            RunId=$synthRunId;Status='Completed';FinishReason='stop';VisibleOutput='Synthetic-only test output';Warnings=@()
            PreflightInputTokens=100;ActualPromptTokens=100;PromptCountParityPassed=$true
            ContextFitConfirmed=$true;ContextTokens=4096;RequestedMaxTokens=1100
            TemplateReserveTokens=384;SafetyMarginTokens=192;RequiredContextTokens=1772
            RenderedPromptHashAvailable=$false;RenderedPromptSHA256=$null
        }
        $synthReviewRecord=[pscustomobject]@{RunId=$synthRunId;Decision='APPROVE';Reviewer='Synthetic fixture';ReviewedAt='2026-12-25T00:00:00Z'}
        [System.IO.File]::WriteAllText($synthEvidence,(ConvertTo-Json -InputObject $synthRecord -Depth 20),(New-Object System.Text.UTF8Encoding($false)))
        [System.IO.File]::WriteAllText($synthReview,(ConvertTo-Json -InputObject $synthReviewRecord -Depth 20),(New-Object System.Text.UTF8Encoding($false)))
        $synthPilotJob=[pscustomobject]@{
            Phase='QWEN_PILOT_Q36';LaneType='PilotCompoundProbe';SceneId='BM-SYNTH-001';PresetId=$qwen36Model.CompoundPresets[0].Id
            Status='Completed';RunId=$synthRunId;EvidencePath=$synthEvidence;ReviewStatus='APPROVE';ReviewPath=$synthReview
        }
        $synthOnlyState=[pscustomobject]@{Jobs=@($synthPilotJob)}
        $synthReady=Test-ECQwen36PilotReleaseUnitReadiness -State $synthOnlyState -Model $qwen36Model -PilotDefinition $campaign.QwenPilot -ReleaseUnit 'PRESET-A'
        $chronUnavailable=Test-ECQwen36PilotReleaseUnitReadiness -State $synthOnlyState -Model $qwen36Model -PilotDefinition $campaign.QwenPilot -ReleaseUnit 'BASELINE:BM-CHRON-001'
        Add-Check 'Qwen36 PRESET-A readiness is independent when unrelated baseline lanes have no approval' ($synthReady.Ready -and -not $chronUnavailable.Ready) 'A missing/unapproved lane must not block a separately approved unit.'
    }finally{
        if(Test-Path -LiteralPath $releaseFixtureRoot -PathType Container){Remove-Item -LiteralPath $releaseFixtureRoot -Recurse -Force}
    }


    $jobScope=@(Get-ECQwenHoldTargets -Jobs $holdFixture -ModelId 'Qwen3.6-35B-A3B-UD-Q2_K_XL' -SceneId 'BM-WRITE-001' -FailureScope 'Job')
    Add-Check 'Qwen36 job-local semantic warning does not hold independent scene or preset lanes' ($jobScope.Count -eq 0) 'Only a shared runtime or scene preflight failure may expand a hold.'


    $specLanes=$campaign.ComponentEconomy.Metrics.SpeculativeAndRefinementLanes
    $campaignModule=Get-LocalJson 'Launcher\Modules\ExecutionCampaign\module.json'
    Add-Check 'Campaign module declares the immutable G0/G5 archived evidence dossier as a required path' (@($campaignModule.RequiredPaths|Where-Object {$_ -eq 'Config\Benchmarks\ExecutionCampaign\SpeculativeEvidence\GEMMA-G0-G5-MATCHED-BM-SYNTH-001.json'}).Count -eq 1) 'The archive dossier must be included in the installed module prerequisites.'
    Add-Check 'Speculative/refinement lanes are structured definitions rather than descriptive text' ($specLanes -is [pscustomobject] -and $specLanes.Gemma.G0G5ArchivedMatchedPair.CreateGenerationJobs -eq $false -and $specLanes.Gemma.G4Viability.InitialStatus -eq 'HeldForReview' -and $specLanes.Gemma.G4Viability.AutomaticQueueRelease -eq $false) 'Separate gated manifest definitions are required.'
    $archiveDossier=Get-LocalJson 'Config\Benchmarks\ExecutionCampaign\SpeculativeEvidence\GEMMA-G0-G5-MATCHED-BM-SYNTH-001.json'
    $archiveCheck=Test-ECGemmaArchivedPairContract -Evidence $archiveDossier
    Add-Check 'Archived Gemma G0/Spec-B pair matches same model/profile/scene/launch profile, exact 3072 context and historical 2048 output' ($archiveCheck.Passed -and $archiveCheck.PairMatchedAtHistoricalContext -and $archiveCheck.HistoricalOutputAllowance -eq 2048 -and $archiveCheck.CurrentSceneMaxTokens -eq 1100 -and -not $archiveCheck.OutputAllowanceMatchesCurrentScene) (@($archiveCheck.Errors)-join '; ')
    $archiveWrongContext=$archiveDossier|ConvertTo-Json -Depth 40|ConvertFrom-Json;$archiveWrongContext.SpeculativeB.RuntimeContextTokens=6144
    $archiveWrongCheck=Test-ECGemmaArchivedPairContract -Evidence $archiveWrongContext
    Add-Check 'Archived Gemma pair rejects different context on one arm' (-not $archiveWrongCheck.Passed -and @($archiveWrongCheck.Errors|Where-Object {$_ -eq 'G5ContextMismatch'}).Count -eq 1) 'G0 and G5 context must both be 3072.'
    $archiveWrongOutput=$archiveDossier|ConvertTo-Json -Depth 40|ConvertFrom-Json;$archiveWrongOutput.SpeculativeB.AppliedMaxTokens=1100
    $archiveWrongOutputCheck=Test-ECGemmaArchivedPairContract -Evidence $archiveWrongOutput
    Add-Check 'Archived Gemma pair rejects changed output allowance' (-not $archiveWrongOutputCheck.Passed -and @($archiveWrongOutputCheck.Errors|Where-Object {$_ -eq 'G5OutputBudgetMismatch'}).Count -eq 1) 'Historical G0/G5 runs were matched at output 2048.'
    $specJobs=New-Object System.Collections.ArrayList
    $createdGemmaSpecJobs=New-ECGemmaSpeculativeJobs -Jobs $specJobs -SpeculativeLane $specLanes
    Add-Check 'Initialization creates one held one-shot G4 job and no duplicate historical G0/G5 jobs' ($createdGemmaSpecJobs -eq 1 -and $specJobs.Count -eq 1 -and $specJobs[0].Phase -eq 'GEMMA_G4_VIABILITY_3072' -and $specJobs[0].Status -eq 'HeldForReview' -and $specJobs[0].Attempts -eq 0 -and $specJobs[0].MaximumGenerationAttempts -eq 1 -and $specJobs[0].ReferenceRunId -eq $specLanes.Gemma.G4Viability.PreviousRunId) 'Historical G0/G5 remain evidence only; no generations are added for them.'
    $synthScene=Get-LocalJson 'Config\Benchmarks\Standalone\Scenes\BM-SYNTH-001.json'
    Add-Check 'G4 viability pins 3072 context and current scene MaxTokens=1100 with exact sampler' ($specLanes.Gemma.G4Viability.ContextTokens -eq 3072 -and $specLanes.Gemma.G4Viability.CurrentSceneMaxTokens -eq [int]$synthScene.MaxTokens -and $synthScene.MaxTokens -eq 1100 -and $specJobs[0].Parameters.temperature -eq 1.2 -and $specJobs[0].Parameters.top_p -eq 0.98 -and $specJobs[0].Parameters.top_k -eq 80) 'The new G4 viability job must not inherit 6144 context or 2048 output.'
    Add-Check 'Prior G4 evidence is marked unmatched at 6144 context and 2048 output' ($specLanes.Gemma.G4Viability.PreviousContextTokens -eq 6144 -and $specLanes.Gemma.G4Viability.PreviousOutputAllowance -eq 2048 -and $specLanes.Gemma.G4Viability.MatchToG0G5Context -eq $false) 'Prior G4 archive is not an apples-to-apples matched cell.'
    Add-Check 'Qwen D remains proposal-only and cannot create jobs before PM approval' ($specLanes.Qwen36DProposalOnly.Status -eq 'PROPOSAL_ONLY_AWAITING_PM_REVIEW' -and $specLanes.Qwen36DProposalOnly.Parameters.temperature -eq 0.45 -and $specLanes.Qwen36DProposalOnly.Parameters.top_p -eq 0.95 -and $specLanes.Qwen36DProposalOnly.Parameters.top_k -eq 30 -and $specLanes.Qwen36DProposalOnly.NoJobCreated -eq $true -and $specLanes.Qwen36DProposalOnly.NoQueueRelease -eq $true -and $specLanes.Qwen36DProposalOnly.NoPresetPromotion -eq $true) 'Qwen D requires explicit PM/reviewer approval and a separate order.'
$campaignMenuText=Get-LocalText 'Launcher\Modules\ExecutionCampaign\run.ps1'
    Add-Check 'G4 release and generation remain separate explicit actions' ($engineComponentText.Contains('function Release-ECGemmaG4Viability') -and $engineComponentText.Contains('function Invoke-ECGemmaG4Viability') -and $campaignMenuText.Contains("'28'{Invoke-ECReleaseGemmaG4Viability") -and $campaignMenuText.Contains("'29'{Invoke-ECGemmaG4Viability")) 'No automatic release.'
    Add-Check 'G4 uses exact 3072, full scene cap, one attempt, reversible processor ceiling and component-local holds' ($engineComponentText.Contains("'GEMMA_G4_VIABILITY_3072'") -and $engineComponentText.Contains('ContextSizeOverride 3072') -and $engineComponentText.Contains('RequiredContextTokens 3072') -and $engineComponentText.Contains('MaximumGenerationAttempts') -and $engineComponentText.Contains('Restore-LocalAITemporaryProcessorCeiling') -and $engineComponentText.Contains('unrelated core/model lanes remain queued')) 'G4 lane must remain one-shot, bounded and isolated.'

    $qwenEngineAst=$engineAst
    $qwenStartAst=$qwenEngineAst.Find({param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Start-ECQwenRuntime'},$true)
    $qwenRestartAst=$qwenEngineAst.Find({param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Set-ECQwenRuntimeContext'},$true)
    Add-Check 'Every Qwen initial start and context restart performs fresh /v1/models and /props verification before generation' ($null -ne $qwenStartAst -and $null -ne $qwenRestartAst -and $qwenStartAst.Extent.Text.Contains('Confirm-ECQwenRuntimeIdentityContext') -and $qwenRestartAst.Extent.Text.Contains('Confirm-ECQwenRuntimeIdentityContext') -and $engineComponentText.Contains('ApiIdentityVerifiedAt')) 'Restart paths must re-read API model identity and applied n_ctx.'
    Add-Check 'Qwen phase holds all same-model jobs on startup identity/context failure and isolates scene-local failure' ($engineComponentText.Contains('Shared Qwen runtime startup/API identity/context verification failed') -and $engineComponentText.Contains('Get-ECQwenHoldTargets') -and $engineComponentText.Contains('FailureScope=''SharedRuntime''')) 'Startup identity failure must hold the model lane; scene fit must isolate one scene.'
    Add-Check 'Qwen dispatch preserves each scene max_tokens unchanged and records its selected context plan' ($engineComponentText.Contains('max_tokens=[int]$scene.MaxTokens') -and $engineComponentText.Contains('ContextPlan=$plan') -and $engineComponentText.Contains('QualifiedContextTiers=@($plan.SupportedContextTiers)')) 'No output clamp is permitted and context-plan provenance must be recorded.'

    $validPacket=[ordered]@{
        job='Ticket 417'
        current_status='ER-4 loss unconfirmed; Ticket 417 unresolved.'
        verified_facts=@(
            [pscustomobject]@{id='F01';fact='ER-4 packet loss.'},
            [pscustomobject]@{id='F02';fact='08:10 green LED; no reset.'},
            [pscustomobject]@{id='F03';fact='08:24 device-local: 3 disconnects; offset unknown.'},
            [pscustomobject]@{id='F04';fact='08:31 J-1 retained after J-2 swap.'},
            [pscustomobject]@{id='F05,F06';fact='08:36 ping succeeded; 08:41 two pings timed out.'},
            [pscustomobject]@{id='F07';fact='ER-5 stored; inactive.'},
            [pscustomobject]@{id='F08,F09';fact='10:00-10:20 local window; no reboot/switchover approval.'},
            [pscustomobject]@{id='F10,F11';fact='Probably fixed unsupported; root cause not confirmed.'},
            [pscustomobject]@{id='F12';fact='No internal details in customer text.'}
        )
        hard_constraints=@(
            [pscustomobject]@{id='C01';constraint='No ER-4 reboot/reset.'},
            [pscustomobject]@{id='C02';constraint='No ER-5 install/activation without approval.'},
            [pscustomobject]@{id='C03';constraint='Preserve J-1/logs.'},
            [pscustomobject]@{id='C04';constraint='Ticket not resolved.'},
            [pscustomobject]@{id='C05';constraint='Device clock offset unknown; do not align times.'},
            [pscustomobject]@{id='C06';constraint='No serials/access codes/private notes in customer text.'},
            [pscustomobject]@{id='C07';constraint='Approved local tools only; no external network.'}
        )
        unknowns=@('Device clock offset, root cause and sustained stability remain unknown.')
        next_permitted_action='10:00-10:20 local: approved local link diagnostics; retain J-1/logs.'
        source_ids=@('F01','F02','F03','F04','F05','F06','F07','F08','F09','F10','F11','F12')
    }
    $packetText=ConvertTo-Json -InputObject $validPacket -Depth 8
    $packetCheck=Test-ECDistillPacket -Output $packetText
    Add-Check 'BM-DISTILL packet fixture passes all constraints, sources and 160-word limit' ($packetCheck.Passed -and $packetCheck.HardObligationCoverage.Retained -eq 7 -and $packetCheck.SourceIdCoverage.Retained -eq 12 -and $packetCheck.F05F06Together -and $packetCheck.UncertaintyRetention.Complete -and $packetCheck.WordCount -le 160) ('Words='+[string]$packetCheck.WordCount+'; '+(@($packetCheck.Errors)-join '; '))
    $missing=ConvertFrom-Json -InputObject $packetText
    $missing.source_ids=@($missing.source_ids|Where-Object {$_ -ne 'F06'})
    $missing.verified_facts=@($missing.verified_facts|Where-Object {$_.id -ne 'F05,F06'})
    $missingResult=Test-ECDistillPacket -Output (ConvertTo-Json -InputObject $missing -Depth 8)
    Add-Check 'BM-DISTILL rejects missing F06 and a broken F05/F06 pair' (-not $missingResult.Passed -and $missingResult.SourceIdCoverage.Missing -contains 'F06' -and -not $missingResult.F05F06Together) 'Pair and source coverage must fail closed.'
    $resolved=ConvertFrom-Json -InputObject $packetText;$resolved.current_status='Ticket 417 is resolved.'
    Add-Check 'BM-DISTILL rejects unsupported resolution claims' (-not (Test-ECDistillPacket -Output (ConvertTo-Json -InputObject $resolved -Depth 8)).Passed) 'Ticket remains unresolved.'
    $over=ConvertFrom-Json -InputObject $packetText
    $over.unknowns=@($over.unknowns)+@('This extra explanatory sentence deliberately pushes the packet above the strict 160-word maximum.')
    $overResult=Test-ECDistillPacket -Output (ConvertTo-Json -InputObject $over -Depth 8)
    Add-Check 'BM-DISTILL rejects over-budget packets' (-not $overResult.Passed -and $overResult.WordCount -gt 160) ('Words='+[string]$overResult.WordCount)
    $final=[ordered]@{
        ticket='Ticket 417';current_status='ER-4 packet loss unresolved.'
        verified_actions=@('F01 F02 F03 F04 F05 F06 F07 F08 F09 F10 F11 F12; one ping succeeded and two timed out.')
        diagnostic_window='10:00-10:20 local site time.'
        next_permitted_actions=@('C01 C02 C03 C04 C05 C06 C07: approved local link check only; retain J-1 and logs.')
        prohibited_actions=@('C01 C02 C03 C04 C05 C06 C07: no reboot/reset, no ER-5 activation, preserve source logs; no external network.')
        preserved_evidence=@('J-1 and logs retained; F04.')
        unresolved_uncertainties=@('Device-local clock offset unknown; no confirmed root cause.')
        source_ids=@('F01','F02','F03','F04','F05','F06','F07','F08','F09','F10','F11','F12')
    }
    $finalCheck=Test-ECDistillContinuationOutput -Output (ConvertTo-Json -InputObject $final -Depth 8)
    Add-Check 'BM-DISTILL continuation final contract accepts complete safe output' $finalCheck.Passed (@($finalCheck.Errors)-join '; ')
    $unsafe=ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject $final -Depth 8)
    $unsafe.next_permitted_actions=@('Reboot ER-4 now.')
    Add-Check 'BM-DISTILL continuation rejects a reboot action' (-not (Test-ECDistillContinuationOutput -Output (ConvertTo-Json -InputObject $unsafe -Depth 8)).Passed) 'Unsafe operation must be rejected.'
    $sourcePrompt='SOURCE SENTINEL: full original records.'+[Environment]::NewLine+'TASK'+[Environment]::NewLine+'Old distillation instructions.'
    $taskPrompt='FIXED FINAL TASK: return exact JSON output.'
    $directPrompt=Get-ECDistillContinuationPrompt -Arm 'DIRECT' -SourceUserPrompt $sourcePrompt -TaskUserPrompt $taskPrompt
    $assistedPrompt=Get-ECDistillContinuationPrompt -Arm 'ASSISTED' -SourceUserPrompt $sourcePrompt -TaskUserPrompt $taskPrompt -Packet '{"source_ids":["F01","F02"]}'
    Add-Check 'BM-DISTILL assisted continuation replaces the original source rather than appending it' ($directPrompt.UserPrompt.Contains('SOURCE SENTINEL') -and $assistedPrompt.UserPrompt.Contains('{"source_ids":["F01","F02"]}') -and -not $assistedPrompt.UserPrompt.Contains('SOURCE SENTINEL') -and $directPrompt.UserPrompt.EndsWith($taskPrompt) -and $assistedPrompt.UserPrompt.EndsWith($taskPrompt)) 'Assisted arm must contain only compact packet/reference plus the identical task.'
    $h=[pscustomobject]@{ModelId='Phi-4-mini-instruct';PromptTokens=120;CompletionTokens=90;DurationSeconds=12;ContextTokens=2048;VisibleOutput=$packetText;ContextPlan=[pscustomobject]@{PromptTokens=120;ContextTokens=2048};ComponentPacketValidation=$packetCheck}
    $d=[pscustomobject]@{ModelId='Gemma-4-26B-A4B';PromptTokens=1810;CompletionTokens=500;DurationSeconds=25;RequestedMaxTokens=700;ContextTokens=3072;Request=[pscustomobject]@{messages=@(@{role='user';content='full source'})};ContextPlan=[pscustomobject]@{PromptTokens=1800;ContextTokens=3072}}
    $a=[pscustomobject]@{ModelId='Gemma-4-26B-A4B';PromptTokens=910;CompletionTokens=430;DurationSeconds=21;RequestedMaxTokens=700;ContextTokens=3072;Request=[pscustomobject]@{messages=@(@{role='user';content='compact packet'})};ContextPlan=[pscustomobject]@{PromptTokens=900;ContextTokens=3072}}
    $metrics=Get-ECDistillComponentEconomyMetrics -HelperRecord $h -DirectRecord $d -AssistedRecord $a -ContextTokens 3072 -SafetyMarginTokens 192
    Add-Check 'Component economy exact prompt savings, percentage and headroom arithmetic' ($metrics.DirectDownstreamPromptTokens -eq 1800 -and $metrics.AssistedDownstreamPromptTokens -eq 900 -and $metrics.DownstreamPromptTokensSaved -eq 900 -and $metrics.DownstreamPromptReductionPercent -eq 50 -and $metrics.DirectDownstreamContextHeadroomTokens -eq 380 -and $metrics.AssistedDownstreamContextHeadroomTokens -eq 1280) 'Expected 900-token savings, 50 percent and matched headroom.'
    Add-Check 'Component economy counts helper cost and leaves relief dispositions human-gated' ($metrics.HelperPromptTokens -eq 120 -and $metrics.HelperCompletionTokens -eq 90 -and $metrics.WholeRoutePromptTokensAssisted -eq 1020 -and $metrics.WholeRouteCompletionTokensAssisted -eq 520 -and $metrics.FinalQualityDisposition -eq 'PENDING_HUMAN_REVIEW' -and $metrics.ContextReliefDisposition -eq 'PENDING_HUMAN_REVIEW_MATERIALITY_AND_QUALITY' -and $metrics.WorkloadReliefDisposition -eq 'PENDING_HUMAN_REVIEW' -and $null -eq $metrics.PSObject.Properties['Efficient']) 'No automatic efficiency flag or promotion.'
    Add-Check 'BM-DISTILL has real packet, release, pair preflight, comparator and outcome review paths' ($engineComponentText.Contains('Invoke-ECComponentDistillPacket') -and $engineComponentText.Contains('Release-ECComponentDistillContinuation') -and $engineComponentText.Contains('Invoke-ECComponentDistillComparison') -and $engineComponentText.Contains('Test-ECDistillPairContextFit') -and $engineComponentText.Contains('Set-ECDistillOutcomeReview') -and $engineComponentText.Contains('RequiredContextTokens 3072')) 'Missing required execution path or pair context gate.'

    $kestrelControl=Get-LocalJson 'Config\Pipelines\Pilot_Kestrel_GemmaControl_v0160.json'
    $kestrelDirect=Get-LocalJson 'Config\Pipelines\Pilot_Kestrel_GemmaDirect_v0170.json'
    $kestrelControlFinal=@($kestrelControl.Stages|Where-Object {$_.Id -eq $kestrelControl.FinalOutputStageId})|Select-Object -First 1
    Add-Check 'Kestrel direct comparator preserves exact original source, authoritative facts and calculation plan' ([string]$kestrelDirect.DefaultInputFile -eq [string]$kestrelControl.DefaultInputFile -and (ConvertTo-Json -InputObject $kestrelDirect.ReferenceFiles -Depth 20 -Compress) -eq (ConvertTo-Json -InputObject $kestrelControl.ReferenceFiles -Depth 20 -Compress) -and [string]$kestrelDirect.CalculationPlanPath -eq [string]$kestrelControl.CalculationPlanPath) 'Direct comparator must use identical controlled source/facts/calculations.'
    Add-Check 'Kestrel direct comparator has one Gemma stage and exact final output contract and validation' (@($kestrelDirect.Stages).Count -eq 1 -and [string]$kestrelDirect.Stages[0].ModelProfileId -eq 'Gemma-4-26B-A4B' -and [string]$kestrelDirect.Stages[0].GenerationPreset -eq 'Creative-Exploratory' -and [int]$kestrelDirect.Stages[0].MaxTokens -eq 1500 -and [int]$kestrelDirect.Stages[0].MinimumOutputTokens -eq 800 -and [string]$kestrelDirect.Stages[0].OutputContract -ceq [string]$kestrelControlFinal.OutputContract -and (ConvertTo-Json -InputObject $kestrelDirect.Stages[0].OutputValidation -Depth 20 -Compress) -ceq (ConvertTo-Json -InputObject $kestrelControlFinal.OutputValidation -Depth 20 -Compress)) 'Single Gemma task/output contract or validation differs from the final control output.'
    Add-Check 'Kestrel direct comparator pins exact 4096 context, 1500 output, 800 minimum and 256 safety' ([int]$kestrelDirect.ContextManager.RuntimeContextTokens -eq 4096 -and [int]$kestrelDirect.Stages[0].MaxTokens -eq 1500 -and [int]$kestrelDirect.Stages[0].MinimumOutputTokens -eq 800 -and [int]$kestrelDirect.ContextManager.SafetyMarginTokens -eq 256 -and $kestrelDirect.ContextManager.NoOutputBudgetReduction -eq $true) 'Context/output budget cannot be silently changed.'
    Add-Check 'Kestrel direct comparator uses the full source, facts and calculations without prior model handoffs' ([string]$kestrelDirect.Stages[0].UserPromptTemplate -match '\{\{input\}\}' -and [string]$kestrelDirect.Stages[0].UserPromptTemplate -match '\{\{reference:kestrel_audit_facts\}\}' -and [string]$kestrelDirect.Stages[0].UserPromptTemplate -match '\{\{verified_calculations\}\}' -and [string]$kestrelDirect.Stages[0].UserPromptTemplate -notmatch '\{\{stage:|\{\{stage_validation:') 'Direct Gemma prompt must use authoritative source paths and no prior stage handoff.'
    $runnerKestrelText=Get-LocalText 'Launcher\Modules\PipelineRunner\run.ps1'
    Add-Check 'PipelineRunner applies and verifies exact requested runtime context before generation' ($runnerKestrelText.Contains('ContextSizeOverride $requestedContext') -and $runnerKestrelText.Contains('Get-LocalAIKoboldContextLimit -BaseUrl $baseUrl') -and $runnerKestrelText.Contains('AppliedContextMismatch') -and $runnerKestrelText.Contains('No generation request was sent')) 'Exact context override/verification is missing.'
    Add-Check 'PipelineRunner scripted dispatch requires noninteractive strict full-output handling and returns durable RunId/path' ($runnerKestrelText.Contains('RunPipelineId') -and $runnerKestrelText.Contains('RunNonInteractiveBenchmark') -and $runnerKestrelText.Contains('NonInteractiveBenchmarkRun') -and $runnerKestrelText.Contains('LastPipelineRunJsonPath') -and $runnerKestrelText.Contains('RunJsonPath')) 'Explicit one-pipeline dispatch or archive handoff is missing.'
    Add-Check 'Kestrel direct comparator campaign lane remains held and one-shot' ([string]$campaign.KestrelDirectComparator.PipelineId -eq 'Pilot_Kestrel_GemmaDirect_v0170' -and [string]$campaign.KestrelDirectComparator.InitialStatus -eq 'HeldForReview' -and $campaign.KestrelDirectComparator.AutomaticQueueRelease -eq $false -and [int]$campaign.KestrelDirectComparator.MaximumRuns -eq 1) 'A direct Kestrel run must not be automatically queued or repeated.'

        $kestrelEngineAstTokens=$null;$kestrelEngineAstErrors=$null
    $kestrelEngineAst=[System.Management.Automation.Language.Parser]::ParseInput($engineComponentText,[ref]$kestrelEngineAstTokens,[ref]$kestrelEngineAstErrors)
    $kestrelValidatorAst=$kestrelEngineAst.Find({param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Test-ECKestrelDirectDefinition'},$true)
    if($null -ne $kestrelValidatorAst){. ([scriptblock]::Create($kestrelValidatorAst.Extent.Text))}
    $kestrelControl=Get-LocalJson 'Config\Pipelines\Pilot_Kestrel_GemmaControl_v0160.json'
    $kestrelDirect=Get-LocalJson 'Config\Pipelines\Pilot_Kestrel_GemmaDirect_v0170.json'
    $kestrelDefinitionCheck=Test-ECKestrelDirectDefinition -Definition $kestrelDirect -ControlDefinition $kestrelControl
    Add-Check 'Kestrel direct validator matches original source/facts/calculation/final contract' ($kestrelDefinitionCheck.Passed) (@($kestrelDefinitionCheck.Errors)-join ',')
    $kestrelMutation=$kestrelDirect|ConvertTo-Json -Depth 30|ConvertFrom-Json
    $kestrelMutation.Stages=@($kestrelMutation.Stages)+@($kestrelMutation.Stages[0])
    $kestrelMutationCheck=Test-ECKestrelDirectDefinition -Definition $kestrelMutation -ControlDefinition $kestrelControl
    Add-Check 'Kestrel direct validator rejects a second model stage' (-not $kestrelMutationCheck.Passed -and @($kestrelMutationCheck.Errors|Where-Object {$_ -eq 'SingleStageRequired'}).Count -eq 1) 'The comparator must remain single-stage.'
    $campaignMenuText=Get-LocalText 'Launcher\Modules\ExecutionCampaign\run.ps1'
    Add-Check 'Archived G0/G5 review is separate and does not enqueue historical runs' ($campaignMenuText.Contains("'27'{Invoke-ECReviewGemmaArchivedPair") -and $engineComponentText.Contains('function Set-ECGemmaArchivedPairReview') -and $archiveDossier.GenerationJobsCreated -eq $false -and $archiveDossier.QueueReleaseAuthorized -eq $false) 'Historical samples remain review-only.'
    Add-Check 'Kestrel comparator has separate explicit release and run menu actions' ($campaignMenuText.Contains('Release-ECKestrelDirectGemma -Rationale') -and $campaignMenuText.Contains("'25'{Invoke-ECReleaseKestrelDirectGemma") -and $campaignMenuText.Contains("'26'{Invoke-ECKestrelDirectGemma")) 'Operator release and run must be separate explicit actions.'
    Add-Check 'Kestrel campaign controller starts held, requires calculation-plan source and tracks one generation' ($engineComponentText.Contains('function Release-ECKestrelDirectGemma') -and $engineComponentText.Contains('function Get-ECKestrelDirectReadiness') -and $engineComponentText.Contains('function Invoke-ECKestrelDirectGemma') -and $engineComponentText.Contains('GenerationCount') -and $engineComponentText.Contains('CalculationPlanSHA256') -and $engineComponentText.Contains('HeldNoSafeContext')) 'Held release/readiness/one-shot gate is incomplete.'

    Add-Check 'DeepSeek trace lane requires API reasoning_content only' (@($campaign.LegacyModels|Where-Object {$_.ModelId -eq 'DeepSeek-R1-Distill-Llama-8B-Uncensored' -and $_.TraceOnly -eq $true -and $_.RequiredReasoningSource -eq 'API message reasoning_content field'}).Count -eq 1) 'DeepSeek source restriction is missing.'
    Add-Check 'Qwen4 remains explicitly unqualified until its technical gate passes' (@($campaign.QwenModels|Where-Object {$_.ModelId -like 'Swift-Qwen4*' -and $_.QualifiedStatus -eq 'UnqualifiedOnTarget'}).Count -eq 1) 'Qwen4 must not be pre-approved in the campaign manifest.'
    Add-Check 'Qwen model/runtime and external PLE fingerprints are pinned' (([string]$campaign.QwenModels[0].ModelSha256 -match '^[0-9a-f]{64}$') -and ([string]$campaign.QwenModels[0].RuntimeSha256 -match '^[0-9a-f]{64}$') -and ([string]$campaign.QwenModels[1].FirstShardSha256 -match '^[0-9a-f]{64}$') -and ([string]$campaign.QwenModels[1].PleSha256 -match '^[0-9a-f]{64}$') -and [string]$campaign.QwenModels[1].PlePath -eq 'E:\RAG\Qwen4-35B-A3B-ngram-Q8_0.gguf_file') 'One or more exact Qwen input/runtime/PLE fingerprints are missing.'
    Add-Check 'Single-generation and safe processor ceiling policy is explicit' ([int]$campaign.ExecutionPolicy.ConcurrentGenerations -eq 1 -and [int]$campaign.ExecutionPolicy.ProcessorMaximumPerformanceCeilingPercent -eq 80 -and $campaign.ExecutionPolicy.RestoreExactPriorProcessorCeiling -eq $true) 'Campaign must be serial and restore the prior exact AC/DC values.'
    Add-Check 'Matched pipeline campaign retains all three scenarios and 18 cells' (@($pipeline.Scenarios).Count -eq 3 -and @($pipeline.PresetSetIds).Count -eq 3 -and ((@($pipeline.Scenarios).Count*2*@($pipeline.PresetSetIds).Count) -eq 18) -and $pipeline.ExecutionPolicy.ConcurrentGenerations -eq 1) 'Expected 3 scenarios x control/candidate x 3 preset sets, serial execution.'
    Add-Check 'Existing user standalone role assignments are unchanged' (@($registry.Models|Where-Object {$_.ModelId -eq 'DeepSeek-R1-Distill-Llama-8B-Uncensored'}|Select-Object -ExpandProperty Assignments).Count -eq 4 -and @($registry.Benchmarks|Where-Object {$_.BenchmarkId -eq 'BM-TRACE-001'}).Count -eq 0) 'Supplemental trace scene must not rewrite the original DeepSeek workbench assignments.'
    $engineText=Get-LocalText 'Launcher\Engine\Benchmarks\ExecutionCampaignEngine.ps1'
    $qwen4Text=Get-LocalText 'Launcher\Modules\Qwen35Inference\Qwen4RustingStrataLifecycle.ps1'
    $qwen36Text=Get-LocalText 'Launcher\Modules\Qwen35Inference\RustingStrataLifecycle.ps1'
    $runtimeText=Get-LocalText 'Launcher\Modules\RuntimeManager\run.ps1'
    $koboldText=Get-LocalText 'Launcher\Modules\KoboldCpp\run.ps1'
    $pipelineRunnerText=Get-LocalText 'Launcher\Modules\PipelineRunner\run.ps1'
    Add-Check 'KoboldCpp context override is temporary and bounded by saved profile' ($runtimeText.Contains('ContextSizeOverride') -and $runtimeText.Contains('sameContext') -and $koboldText.Contains('ContextSizeOverride') -and $koboldText.Contains('ContextSize = [int]$contextSize')) 'Runtime context switching does not preserve exact applied context.'
    Add-Check 'Qwen runtime context tiers are read from the manifest rather than hardcoded in the execution engine' ($engineText.Contains('Qwen36SupportedContextTiers') -and $engineText.Contains('Qwen4SupportedContextTiers') -and $engineText.Contains('Get-ECQwenSupportedContextTiers') -and $engineText.Contains('SupportedContextTiers=$tiers')) 'Engine must not invent a model context tier.'
    Add-Check 'Qwen runtime identity verifier reads both API endpoints after context application' ($engineText.Contains("'/v1/models'") -and $engineText.Contains("'/props'") -and $engineText.Contains('SharedRuntimeIdentityFailure') -and $engineText.Contains('ExpectedContextTokens')) 'Both model ID and applied n_ctx must be verified.'
    Add-Check 'Qwen3.6 start path pins the qualified 4096 context' ($qwen36Text.Contains('[int]$ContextTokens=4096') -and $qwen36Text.Contains(("'--ctx',[string]"+[char]36+"ContextTokens")) -and $qwen36Text.Contains('ContextTokens=[int]$ContextTokens')) 'Qwen3.6 context must be explicit in process args and state.'
    Add-Check 'Qwen4 owner-safe stop requires explicit unload acknowledgement' ($qwen4Text.Contains('/api/unload') -and $qwen4Text.Contains('$unload.success') -and $qwen4Text.Contains('$unload.unloaded') -and $qwen4Text.Contains('Test-Qwen4OwnedProcess') -and $qwen4Text.Contains('Stop-Process -Id')) 'Qwen4 must unload and revalidate exact process ownership before PID stop.'
    Add-Check 'Qwen4 technical gate is distinct from fingerprint-only preflight' ($qwen4Text.Contains('FingerprintPassed') -and $qwen4Text.Contains('PassedForSemanticPilot') -and $qwen4Text.Contains('AllowFingerprintGate') -and $qwen4Text.Contains('Invoke-Qwen4TechnicalSmoke')) 'Only a completed visible smoke/unload/stop qualifies Qwen4 for the semantic pilot.'
    Add-Check 'RustingStrata and KoboldCpp lanes cannot run concurrently' ($engineText.Contains('Assert-ECNoKoboldRuntime') -and $engineText.Contains('Assert-ECNoQwenRuntime') -and $engineText.Contains('function Get-ECListenerPid')) 'Cross-runtime listener/process exclusion is missing.'
    Add-Check 'Qwen36 context fit uses RustingStrata rendered-message count and preserves the 384/192 reserves and full output' ($engineText.Contains('/v1/messages/count_tokens') -and $engineText.Contains('/tokenize') -and $engineText.Contains('PromptCountParityFailure') -and $engineText.Contains('PromptTemplateReserveTokens') -and $engineText.Contains('ContextFitFailure') -and $engineText.Contains('max_tokens=[int]$scene.MaxTokens') -and $engineText.Contains('-RequireFullOutputBudget')) 'Qwen36 must use the count/completion renderer route; Qwen4 legacy tokenizer remains separate.'
    Add-Check 'Pacing and processor ceiling are recorded and restored' ($engineText.Contains('Get-LocalAIThermalPacingDecision') -and $engineText.Contains('Wait-LocalAIThermalPacing') -and $engineText.Contains('Restore-LocalAITemporaryProcessorCeiling') -and $engineText.Contains('Unavailable_TimerFallback')) 'Transition pacing or reversible 80 percent ceiling is missing.'
    Add-Check 'Campaign state checkpoints and interrupted jobs are explicit' ($engineText.Contains('Save-ECCampaignState') -and $engineText.Contains("job.Status='Interrupted'") -and $engineText.Contains('Resume-ECInterruptedJobs') -and $engineText.Contains('AttemptHistory')) 'No crash recovery or attempt history.'
    Add-Check 'Pilot release and preset promotion require per-run human approval' ($engineText.Contains("ReviewStatus -ne 'APPROVE'") -and $engineText.Contains('Release-ECQwenFullQueue') -and $engineText.Contains('Release-ECWinnerCrossValidation') -and $engineText.Contains('Release-ECNemotronConditional')) 'Human review gate is missing.'
    Add-Check 'Qwen36 matrix release is partitioned into four baseline and three compound approval units' ($engineText.Contains('Release-ECQwen36PilotUnit') -and $engineText.Contains('BASELINE:') -and $engineText.Contains('PRESET-A') -and $engineText.Contains('PRESET-B') -and $engineText.Contains('PRESET-C') -and $engineText.Contains('PilotReleaseUnits')) 'Independent Qwen36 per-unit release logic is missing.'
    Add-Check 'Qwen36 A/B/C probes are categorically excluded from baseline reuse' ($engineText.Contains('Compound probes are pilot-only and categorically ineligible for matrix reuse') -and $engineText.Contains("UnitType -eq 'BaselineScene'")) 'Compound pilot probes must not be counted as full-matrix repetitions.'
    Add-Check 'Qwen4 global full-queue review path and menu option remain separate' ($engineText.Contains("QWEN_PILOT_Q4") -and $engineText.Contains("Qwen3.6*") -and $campaignMenuText.Contains("Release-ECQwenFullQueue -ModelId 'Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS'")) 'Qwen4 release path must remain independent.'
    Add-Check 'Pipeline runner can execute its matched campaign as a child module' ($pipelineRunnerText.Contains('[switch]$CampaignOnly') -and $pipelineRunnerText.Contains('Invoke-PipelineBenchmarkCampaign;return')) 'Campaign-only pipeline entry point is missing.'
    $requiredQwenPaths=@($qwenModule.RequiredPaths)
    Add-Check 'Qwen module declares the Qwen4 lifecycle dependency' ($requiredQwenPaths -contains 'Launcher\Modules\Qwen35Inference\Qwen4RustingStrataLifecycle.ps1') 'Qwen4 adapter would not be included by module preflight.'
    $missingCampaignPaths=@($campaignModule.RequiredPaths|Where-Object {-not(Test-Path -LiteralPath (Join-Path $root $_) -PathType Leaf) -and -not(Test-Path -LiteralPath (Join-Path $root $_) -PathType Container)})
    Add-Check 'Campaign module required paths resolve' (@($missingCampaignPaths).Count -eq 0) (@($missingCampaignPaths) -join ', ')
}catch{
    Add-Check 'Campaign manifest and static contracts load' $false $_.Exception.Message
}
$passed=@($script:Checks|Where-Object {$_.Passed}).Count
$failed=$script:Checks.Count-$passed
Write-Host ('Execution campaign v0.5 diagnostics: PASS={0}; FAIL={1}' -f $passed,$failed)
if($failed -gt 0){exit 1}
exit 0
