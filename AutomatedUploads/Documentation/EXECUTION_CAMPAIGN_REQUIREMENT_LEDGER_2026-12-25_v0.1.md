# LocalAI Integrated Execution Campaign v0.5 Requirement Ledger
Version: 0.1.0
Verified implementation checkpoint: `98b883da049456a059a7520f1ea516efc2ce42c1`
Controlling authority: Issue #5; PM checkpoint comment 8073524195; execution-control addendum 8073596555.
Repository branch: `execution-campaign-v0.5-integrated`

| Priority / requirement | Implementation and evidence | Status |
|---|---|---|
| Preserve approved 42-request legacy core and conditional Nemotron six | `Config/Benchmarks/ExecutionCampaign/ExecutionCampaign_v0.5.json`; campaign diagnostics verify the counts and N1/N4 gate. | DONE+VERIFIED |
| Preserve original standalone 18 as blocked until exact authoritative definition recovered | `ExecutionCampaign_v0.5.json` `Standalone18Recovery`; no substitute batch or jobs created. | BLOCKED |
| Keep Qwen3.6 1.8.8, Qwen3.6 1.8.9 and Qwen4 identity lanes separate | `Config/InferenceRuntimes/Qwen35RuntimeRegistry.json`, campaign manifest, `RustingStrataLifecycle.ps1`, `Qwen4RustingStrataLifecycle.ps1`; parser, manifest and lifecycle diagnostics. | IMPLEMENTED_NOT_TARGET_VERIFIED |
| DeepSeek exact API `reasoning_content` handoff with byte/source/SHA-256 proof; end-to-end stage attribution | `Engine/PipelineEngine.ps1`, `Modules/PipelineRunner/run.ps1`, `Test-MatchedPipelinePilot.ps1`; 26/26 matched-pipeline diagnostics. | DONE+VERIFIED |
| BM-TRACK-001 recurring field tracking pilot and independent candidate lane | `Standalone/Scenes/BM-TRACK-001.json`, campaign engine; separate job/lane, hard-gate and review requirements. | IMPLEMENTED_NOT_TARGET_VERIFIED |
| BM-ROUTE-001 synthetic routing pilot | `Standalone/Scenes/BM-ROUTE-001.json`, `Get-ECRouteFixtureResult` / `Invoke-ECRouteFixturePhase`; deterministic-only lane, zero inference calls. | IMPLEMENTED_NOT_TARGET_VERIFIED |
| BM-DISTILL-001 packet gate, replacement continuation, matched Gemma comparator and measured component-economy evidence | `Standalone/Scenes/BM-DISTILL-001.json`, `BM-DISTILL-CONTINUATION-001.json`, `ExecutionCampaignEngine.ps1`, `Test-ExecutionCampaignV05.ps1`, execution menu, installer and workflow payload list. CI: workflow 51832888352, exact head `98b883da049456a059a7520f1ea516efc2ce42c1`, SUCCESS. Campaign diagnostics 40/40; packet/continuation safety, source replacement, metrics and no-auto-promotion fixtures passed. | IMPLEMENTED_NOT_TARGET_VERIFIED |
| BM-DISTILL direct/assisted pair release | Both pair jobs remain held until selected helper packet is deterministic PASS and individually human-approved. Both prompts must fit exact 3072 context, 700 output and safety reserve before either dispatch. | HELD_FOR_REVIEW |
| Direct single-Gemma Kestrel comparator | No comparator implementation committed yet; next item in PM priority order after BM-DISTILL. | DEFERRED |
| Qwen per-scene isolation plus Qwen4 API identity refresh after context restarts | Existing identity/lifecycle foundations retained; restart-specific API identity refresh and regression gate remain to be completed. | DEFERRED |
| Independently gated speculative/refinement lanes | No automatic queue release; explicit lane design and test gate remain to be implemented after the preceding priority items. | DEFERRED |
| Main-based reconciliation with file-level provenance | Existing implementation branch and PR #4 preserved. No wholesale intake merge/rebase performed. | DEFERRED |
| Install idempotence, preserve-only and rollback tests | CI package build/preflight passes; target installation and rollback tests have not been run. | DEFERRED |

## Current verification boundary
- Latest completed Windows CI at this checkpoint: [workflow 51832888352](https://github.com/ianbencher-hash/localai/actions/runs/51832888352), SUCCESS, exact head match.
- Campaign diagnostics 40/40; v0.6 18/18; matched pipeline 26/26; selected-model presets 15/15; thermal pacing 9/9.
- Installer build and preflight PASS; uploaded artifact digest: `22246326ca710c4833c11f77218a51776103db44f73b260f826357e6101b4947` (artifact ID `17866143205`).
- Target installation: NOT PERFORMED. Model inference / semantic runs: NOT PERFORMED. Queue release: NOT AUTHORIZED. Preset promotion: NOT AUTHORIZED. `E:\RAG`: untouched.
- Package ZIP SHA-256: `b1e76689a595590f16762e9ab91450053d56de54d5276c258c16ceab832debca`. Package version: 0.5.0.

## Next action
Implement the direct single-Gemma Kestrel comparator as the next PM-priority increment. Preserve BM-DISTILL's independent gates and all current holds.
