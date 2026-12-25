# Executioner Delta Handoff: Benchmark Programme v0.5 Review Findings v0.1

**Date:** 2026-12-25  
**Repository:** ianbencher-hash/localai  
**Implementation target:** execution-campaign-v0.5-integrated / successor implementation branch  
**Evidence base:** uploaderworkaround snapshot 15b88a99ee8c5cce900d355c764481e07b74d148  
**Reviewer branch:** benchmark-review/2026-12-25  
**Purpose:** Translate the independent benchmark review into implementation acceptance requirements and narrowly scoped design amendments. This document supplements, and does not replace, the authoritative EXECUTION_CAMPAIGN_SPEC_2026-12-25_v0.5.md.

---

## 1. Controlling authority and scope boundary

Implement the integrated v0.5 campaign, not merely the 18-cell matched pipeline screen and not a pilot-only subset.

Read in this order:
1. AutomatedUploads/NextBenchmarkBatch/EXECUTION_CAMPAIGN_SPEC_2026-12-25_v0.5.md
2. AutomatedUploads/Documentation/STANDALONE_WORKBENCH_IMPLEMENTATION_GAP_REVIEW_v0.1.md
3. AutomatedUploads/Documentation/ORCHESTRATOR_EXECUTOR_RESET_AND_SCOPE_RECONCILIATION_2026-12-25_v0.1.md
4. AutomatedUploads/Documentation/INDEPENDENT_BENCHMARK_REVIEW_2026-12-25_v0.1.md
5. AutomatedUploads/Documentation/BENCHMARK_REVIEWER_CONTINUITY_HANDOVER_2026-12-25_v0.1.md
6. Current Qwen runtime handoff v0.2.8 and Qwen capability/preset documentation v0.2.

The raw records remain immutable. Do not edit the existing 80-run QualificationIndex, 18-cell pipeline result records, old Kestrel runs, source scenes or existing profile IDs to make results look cleaner.

The v0.5 programme is design authority; code presence, manifest presence or CI success is not evidence that it is installed on the user's laptop. Report staged, committed, packaged, installed and target-tested as distinct states.

## 2. Required integrated v0.5 implementation

The integrated package must contain:
- Qwen3.6 seven-request semantic viability pilot and 48-generation queue.
- Separate Qwen4 exact GGUF + read-only PLE + RustingStrata qualification, seven-request semantic pilot and 48-generation queue.
- Per-scene context planner, exact full-output fit and temporary journaled runtime context override.
- Independent queue lanes and cells, including core baseline, exploratory preset, scene/context and conditional lanes.
- Pilot approval and exact-identity reuse rules.
- Legacy 42 core + up to 6 conditional request batch (Gemma18, Phi15, Nemotron6 + optional6, DeepSeek3).
- The three-scenario matched support-model pipeline pilot and stage-level review.
- Per-profile launcher preset audit with versioned promotion only when supported by evidence.
- Append-only requests/responses, source and prompt hashes, model/runtime identity, per-stage tokens, finish reason, truncation, resource provenance, queue checkpoints and recovery.
- BAT-first Windows UI, numbered choices, rollback and regression tests.
- One model generation at a time. Apply the recovery-safe temporary 80% Windows processor maximum-performance ceiling only for sustained benchmark execution and restore exact previous AC/DC values. Use the configured 4 CPU threads and BelowNormal priority; do not change the global plan permanently.

A single bad preset/scene must not stop unrelated eligible lanes. A shared runtime identity, health, unload or process-ownership failure must stop all dependent lanes.

## 3. High-priority implementation corrections from review

### P0 — Qwen pilot scene isolation

Both current semantic-pilot scripts calculate context per scene but abort the entire pilot when any one scene is not Fit.

Affected source paths in the uploaded snapshot:
- LocalAI/Launcher/Modules/Qwen35Inference/Qwen36SemanticCampaign.ps1
- LocalAI/Launcher/Modules/Qwen4PleInference/Qwen4SemanticPilot.ps1

Current behaviour:
- Preflight all four scenes.
- If any scene is held for token count or context/memory approval, report no semantic generation started, stop the server and return.
- This makes one scene/context refusal block the other three scenes and all independent preset probes.

Required behaviour:
1. Persist preflight status per scene/cell.
2. A scene that fails exact token count, safe context or memory approval becomes HeldForRepair/HeldNoSafeContext for that scene and its dependent preset repetitions only.
3. Continue other independently Fit scenes and their eligible baseline/probe cells.
4. A failed preset probe holds only that preset lane; baseline and other passing presets remain eligible.
5. A shared server/model/runtime/process identity failure still stops all dependent jobs.
6. Preserve all held jobs and reasons. Do not silently mark skipped cells complete.
7. Human review and later queue release must show exactly which cells were run, held or pending.

Do not weaken strict output budget or reduce scene MaxTokens to force a fit.

### P0 — Qwen4 API model identity after context restart

In the uploaded Qwen4SemanticPilot.ps1, the initial 4096-context server startup captures ApiModelId. The per-job context-switch path stops and restarts the server at the selected context, but the inspected code does not refresh ApiModelId from the newly returned server state after that restart.

Required:
- Immediately after every Qwen4 context restart, refresh ApiModelId from the new server state.
- Revalidate exact model identity, exact two GGUF shards, external PLE identity/hash, runtime hash, context and owned process before dispatch.
- Refuse dispatch if API model identity changed or is unavailable.
- Record the actual API model ID and context in each request/run record.

Add a regression test that forces two context groups and confirms each request uses the API identity returned by the server instance for that context.

### P0 — Qwen3.6 and Qwen4 lane/cell recovery tests

Add fixtures for:
- one scene blocked while the other scenes continue;
- one exploratory preset held while core baseline remains approved;
- one scene/context cell held with its dependent repetitions retained;
- shared runtime failure stops all dependent cells;
- repaired cell creates a new versioned batch/RunId series;
- resume never overwrites previous attempts;
- only exact matching pilot identity can count as repetition 1.

### P0 — DeepSeek reasoning-only handoff byte provenance

Later PipelineRunner source records reasoning-only EffectiveHandoffOutput from result.ReasoningText with a SHA-256, but current diagnostics only test that the pipeline definition requires API message.reasoning_content.

Add a regression with an intentionally different assistant content and reasoning_content:
- EffectiveHandoffOutput must equal the exact reasoning_content string/bytes.
- EffectiveHandoffOutputSource must identify the API message reasoning_content field.
- EffectiveHandoffOutputSha256 must hash those exact bytes.
- The next-stage rendered prompt must contain the trace and must not contain the ordinary assistant content.
- Missing reasoning_content fails closed. No fallback to ordinary content or an extracted think block is allowed for this role.

Keep the historical December 25 raw records unchanged and flagged as a provenance-recording defect. The later source fix does not retroactively correct those records.

### P1 — direct single-Gemma Kestrel comparator

The existing Kestrel control in the matched pilot is a five-stage route, not a single-model baseline. It uses DeepSeek reasoning trace, Gemma adjudication, Stheno draft, Phi audit and Stheno integration.

Add a separate, single-stage Gemma Kestrel comparator as an independent lane:
- Same exact Kestrel input, calculation plan, authoritative facts and time/knowledge/player-agency constraints.
- Same final 450–700 word scene contract and deterministic checks.
- Gemma is the only generative model in the route. Deterministic calculation verification may remain available; do not add another LLM stage.
- Use exact token/context preflight. If 4096 is insufficient, select only a supported and target-memory-approved context at a safe launch boundary.
- If no feasible context is validated, mark the direct comparator HeldNoSafeContext; do not reduce MaxTokens and do not call it a Gemma quality failure.
- Start with one installed-baseline viability sample. Do not add another sampler ladder.
- If it fits and passes contract/human review, consider three same-condition repeats before making comparative claims.

This lane is necessary to answer whether a specialist route beats one capable model. Comparing the existing Gemma multi-stage route with Phi/Phi specialists alone cannot establish that.

Do not rewrite the existing v0.5 control/candidate pair to add this. Preserve it and add the comparator as a third, separately labelled route.

### P1 — Kestrel end-to-end acceptance and attribution

The matched Kestrel scenario must record:
- each stage's technical state;
- each stage's contract state;
- each stage's semantic score;
- each handoff's identity/provenance/coverage;
- final output semantic and deterministic acceptance;
- end-to-end completion state.

If Stheno's writer/integrator fails its word/agency/knowledge contract, do not mark the pipeline successful and do not blame the earlier Phi/Nemotron handoff without evidence. Earlier component scores remain usable.

Do not interpret a five-stage pipeline called “Gemma control” as a single-Gemma control.

### P1 — component-economy evaluation fields

Extend the pipeline and component result schema to support:
- helper prompt tokens;
- helper completion tokens;
- downstream prompt tokens with helper;
- matched direct downstream prompt tokens;
- downstream completion tokens with helper and direct;
- repair/verification prompt and completion tokens;
- source packet size and handoff size;
- retained source IDs/obligations;
- information omitted and whether omission was allowed;
- downstream reconstruction work;
- end-to-end semantic result and critical errors;
- total cost and incremental helper cost.

The controller must be able to distinguish:
- “helper reduced downstream completion tokens”;
- “helper reduced downstream prompt tokens”;
- “helper preserved quality but did not save token cost”;
- “helper improved quality at additional token cost”;
- “helper caused extra verification/repair and was net-negative”.

Never store a simple “efficient=true” based on output length alone.

## 4. Component Economy Pilot — small, separately gated v0.5 amendment

Use the staged scenes:
- BM-TRACK-001
- BM-DISTILL-001
- BM-ROUTE-001 (synthetic deterministic controller fixture only)

This pilot should use the v0.5 lane/cell infrastructure. It is not another broad model matrix and must not block the main approved lanes.

### 4.1 BM-TRACK-001: narrow state-tracking component

Purpose: track AX-17 / AX17-440 through source records; reject AX-71 decoys; distinguish schedule, unsigned assignment, camera with unreadable serial, manifest without loading scan and unsupported handwritten claim.

Hard requirements:
- exact target ID and serial;
- last confirmed evidence is E06 at Dock 3, 08:34;
- seal S-72 was intact at 08:34 only;
- no post-08:34 location is treated as confirmed;
- AX-71 E03/E10 never transferred to AX-17;
- no invented loading, driver action, departure or route;
- all relevant source IDs remain attached.

Pilot:
1. One Phi-4-mini run.
2. One Nemotron 3 Nano run (use its official baseline; do not transfer N4 chronology settings automatically).
3. Score component correctness and source/ID integrity separately.
4. If only one candidate passes all hard checks, that candidate gets three fresh same-condition repetitions.
5. If both fail, hold the role; do not soften the scene.
6. Compare against a deterministic exact-ID extraction baseline if implementation cost is modest.

### 4.2 BM-DISTILL-001: provenance-preserving context distillation

Purpose: compress Ticket 417 into a maximum 160-word carry-forward packet while retaining every hard constraint C01–C07, source IDs, F05 and F06 together, the unknown device-clock offset, no confirmed root cause/resolution, and no reboot/reset/ER-5 switchover.

First qualify the distillation packet itself using deterministic checks plus human semantic review. Only a packet that preserves all obligations can enter downstream testing.

Add one paired downstream continuation:
- Direct arm: Gemma receives the full source packet and a fixed final task.
- Assisted arm: a small-model distiller receives the same source packet; Gemma receives only the compact handoff plus the identical final task.
- The final task, output contract, Gemma profile, output cap and context policy must be identical.
- Score both final outputs against the original source and all original C01–C07 constraints.
- Count full prompt and completion tokens for the helper and downstream stages, plus repairs and verification.
- Do not claim a token win unless final quality is non-inferior and the end-to-end cost decreases. A quality improvement at extra cost is a different result.

Select the small-model candidate after BM-TRACK results and v0.5 Phi/Nemotron role evidence; do not assume one model wins both roles.

### 4.3 BM-ROUTE-001

This is a synthetic fixture. Use it to test controller routing arithmetic and policy:
- Scenario A routes DISTILL-4B then AUDIT-26B.
- Scenario B routes directly to AUDIT-26B.
- Do not choose the wide untested or retired fixtures.
- Do not add a writer to an audit-only task.

It does not qualify any real model. The synthetic capability registry must never be inserted into the real controller's active model-role database.

## 5. Legacy model batch and pipeline test boundaries

Keep the v0.5 batch exact:
- Gemma 18: BM-SYNTH temperature ladder, then BM-SEMANTIC cross-validation.
- Phi 15: BM-AUDIT temperature ladder, then BM-SEMANTIC cross-validation; exact IDs and quote integrity are hard gates.
- Nemotron 6: official reasoning baseline versus N4 chronology; up to six one-factor follow-ups only if N4 repeats and beats baseline.
- DeepSeek 3: BM-TRACE reasoning_content only.
- Total 42 core + up to 6 conditional.

No broad rerun of the December 24 80-job suite. No Stheno or Ornith addition to the immediate batch.

Keep the three v0.5 support scenarios, but only advance credible routes:
- Kestrel RPG: preserve existing definitions; score every stage and final route; add direct Gemma comparator separately.
- Causal: direct Gemma versus trace-only DeepSeek→Gemma. It has a promising quality signal but no efficiency win. Repeat P0 only if the user approves the quality/cost trade-off after seeing the actual answers.
- Semantic: direct Gemma versus Phi map→Gemma is already negative. Do not expand this route; Phi direct audit qualification remains separate.

## 6. Preset handling

- Existing named preset IDs and their numerical values are immutable.
- P0/P1/P2 from the December 25 pipeline screen are distinct sampler conditions, not repetitions.
- December 24 speculative A/B are context-confounded; do not claim single-parameter causation.
- The serialized request records show expected P0/P1/P2 values, but no field-by-field response echo confirms all sampler fields were applied.
- Do not promote based on token speed, output length, JSON validity or one sample.
- A promoted role preset requires three fresh exact-condition repetitions and manual semantic review, with no critical source/agency/contract error.

## 7. Minimum integrated acceptance matrix

| Area | Required acceptance result |
|---|---|
| Queue lane isolation | One held scene/preset does not stop unrelated approved lanes |
| Shared runtime failure | All dependent lanes stop; no unrelated runtime is assumed safe |
| Strict budget | Exact rendered prompt + full output + reserve; no silent MaxTokens reduction |
| Context switch | Exact model/API identity and applied context revalidated after each reload |
| Recovery | Exact prior profiles/runtime restored after success, failure or interruption |
| Trace handoff | Exact reasoning_content bytes, source and hash; ordinary content excluded |
| Claim map | One-to-one ID and source quote integrity |
| Tracking component | AX-17 exact identity, E06 state, unknown current location, no AX-71 leakage |
| Distillation | C01–C07 preserved within 160 words; downstream final task passes |
| Direct Gemma Kestrel | Same input/contract; one-model route; held if no safe context |
| Pipeline attribution | Stage and end-to-end scores separate; no retroactive model blame |
| Preset promotion | Three fresh same-condition semantic passes; old IDs unchanged |
| User controls | BAT launcher with numbered options, clear held states, no unnecessary mid-queue prompts |

The integrated release must include static diagnostics, a current benchmark, at least one optimization attempt, package hash checks, clean install and idempotent rerun, rollback, and a clear implementation handoff. Do not mark the whole campaign implemented because one pilot or menu entry works.

## 8. Output expected from executioner

Return:
- exact branch and commit SHA;
- exact package version and installer artifact hash;
- files changed and manifest hashes;
- tests run, with PASS/FAIL and evidence paths;
- which requirements are implemented, staged, installed and target-tested;
- known omissions or blockers;
- exact launch instructions in BAT-first form;
- current queue/campaign state and whether any semantic jobs were run.

Do not reinterpret model evidence or promote roles during implementation. Preserve the Orchestrator/reviewer disposition and report fresh evidence that contradicts it.

**End of executioner delta handoff v0.1.**