# LocalAI Execution Campaign Specification v0.5

**Date:** 2026-12-25  
**Status:** Authoritative integrated programme and implementation design; pilot, independent queue lanes, fallback execution and full-queue functionality must ship together in one patch. Not yet implemented, installed, active in the benchmark registry, or run.  
**Repository:** `ianbencher-hash/localai`  
**Branch:** `uploaderworkaround`  
**Starting branch head:** `f79d2417c8b42792b62cde91a05da5ba8d412031`

This document is the authoritative execution decision for the next benchmark campaign. It supersedes v0.4 where they differ and reconciles the Qwen-specific rules from this chat with the orchestrator-chat task-graph and cumulative-engineering-benchmark plan. It replaces the monolithic long queue with independently gated lanes, sets the first targeted legacy-model batch and multi-scenario pipeline pilot, and adds a post-benchmark single-model preset promotion review. Reuse evidence to exclude unsuitable model-role combinations; do not test every model on every purpose.

The executor should implement the scenes, exact request presets, qualification gates, independently gated queue lanes, fallback execution, the multi-scenario pipeline pilot, and evidence-gated launcher preset review below. The implementation must remain staged/recoverable and must not silently alter the active installation or merge the staging tree wholesale into `main`.

---



## v0.5 programme amendment — fallback lanes, legacy batch, pipeline pilots and preset promotion

This amendment is authoritative wherever an older section below conflicts with it. It is the integrated programme design, not a second competing plan. The orchestrator-chat principles remain the architectural authority: one cumulative engineering benchmark; immutable original prompt obligations; bounded tasks with one role/objective; typed and provenance-bearing handoffs; deterministic validation; one planning pass plus at most one repair; one model-generation request at a time on this laptop; and stage-level as well as end-to-end scoring. Current task-graph code is a declarative contract and deterministic validator, not yet a dynamic live planner. Do not claim it can already plan and run arbitrary user prompts.

### 1. Long-queue fallback is a first-class execution path

The queue must not be one indivisible 48-job block. A bad context or one failed sampler configuration must not be allowed to replicate across the remaining queue, and it must not force a code hotfix before any unaffected work can run.

Every queue manifest must be divided into independently eligible **lanes** and smaller **cells**:

- **Core lane:** the approved baseline/control conditions and any established reference conditions.
- **Exploratory lane:** compound/speculative configurations, with each preset family independently gated.
- **Scene/context cells:** each model + scene + context + preset combination is separately identified and tracked. A scene-specific failure must not invalidate unrelated scenes.
- **Conditional lanes:** tests that are only justified after a prior result (for example, Nemotron one-factor isolation) remain separately held until their evidence gate is met.

Before the long queue, the small batch/pilot exercises every planned lane with a viability sample. A lane is approved, held or rejected based on the configured hard checks plus human review. A single pilot response is not enough to declare semantic qualification. Deterministic failures (context overflow, prompt truncation, wrong model identity, API rejection, required parameter not applied, empty/abnormal completion, output truncation or schema/contract breakage) may hold the affected lane immediately. One semantically weak but otherwise valid sample should normally mark the lane HeldForReview, not conclusively Rejected; use the human review and, where the decision would eliminate a substantial queue, one targeted repeat before discarding that lane. This avoids replacing a 48-run failure with a one-sample false negative.

**Fallback execution behaviour:**

1. Persist lane status and exact sample RunIds: `PilotPending`, `Approved`, `HeldForRepair`, `Rejected`, `Queued`, `Running`, `Completed`, or `Interrupted`.
2. If the core lane is viable but one or more exploratory lanes are not, the runner must still allow the core lane to execute.
3. If one compound preset lane is invalid, hold only that preset lane. The other eligible presets and the core lane remain runnable.
4. If one scene/context cell fails, hold that cell and its dependent repetitions only; other scenes and presets continue.
5. If the shared model/runtime identity, load/unload path, or server is invalid, stop every dependent lane. Do not try to run sampler variants on a broken runtime.
6. Before execution, provide a menu choice to run all approved lanes or only the remaining viable lanes. The normal unattended policy is `ContinueApprovedLanes`: once a lane fails, save its failure and continue with the next independent approved lane without stopping for a mid-queue Y/N prompt.
7. A held or rejected lane remains visible with its failure reason and retained queue jobs. Do not delete the jobs or silently relabel them as successful.
8. A repaired configuration becomes a new versioned batch/lane with a new RunId series. Never rewrite the failed sample or mutate the original queue manifest.

The fallback must be usable on the first implementation release. It cannot be deferred as a later convenience patch. It must also work for the legacy-model queue, not only Qwen.

### 2. Qwen workstream — small semantic pilot then full matched batch

The Qwen3.6 1.8.9 technical API, unload/stop and short CLI gates have passed on the target laptop. Its next action is the semantic pilot, not the 48-job queue. Qwen4 remains a separate, unqualified model/PLE/runtime track.

For each Qwen model, use the four existing scenes unchanged:
- `BM-CHRON-001`
- `BM-SYNTH-001`
- `BM-WRITE-001`
- `BM-SEMANTIC-001`

**Seven-request viability pilot per model:**
- One thinking-enabled baseline generation on each of the four scenes, with context selected independently per scene by the exact-fit planner.
- One sample of compound preset A (role-balanced reasoning) on `BM-SYNTH-001`.
- One sample of compound preset B (broader writing) on `BM-WRITE-001`.
- One sample of compound preset C (focused precision) on `BM-SEMANTIC-001`.

The probes are viability samples, not winners. They check whether the model/runtime accepts the actual request, completes the task without obvious contract failure, and produces material that is worth including in the larger comparison. The user reviews the four baseline outputs and the three preset probes before authorizing the full queue. A failing preset probe holds only that preset lane; it does not block baseline or other passing preset lanes.

The full comparison remains 48 generations per model: four scenes × four conditions (baseline plus three compound presets) × three fresh repetitions. The pilot samples may count as repetition 1 for their exact matching cells only if the complete identity rule in v0.4 is met. If all seven samples are reusable, 41 further requests finish the 48. Any nonmatching pilot is retained as pilot-only evidence and the missing full-queue cell is still run if approved.

Apply the per-scene context planner. The context may differ between the four scenes, but is constant across sampler-only presets for the same scene. If the engine fixes context at server start, group jobs by context and switch only at a safe unloaded stage boundary. If a scene does not fit any supported, hardware-feasible context with its unchanged output allowance, hold that scene/context group; do not truncate or silently reduce MaxTokens.

Qwen3.6 is first. Qwen4 gets its own exact GGUF+read-only PLE lifecycle, server smoke, unload, stop and recovery before it can enter its seven-request semantic pilot. A Qwen4 failure does not block Qwen3.6.

### 3. Legacy-model targeted batch — 42 core requests, up to 48 conditionally

The existing 60-job all-active-pack registry batch is not repeated wholesale. Keep the original model-specific assignments and prior outputs. The next legacy-model batch is deliberately narrower and uses the role hypotheses with the clearest unresolved value.

| Model | Exact retained question | Core requests | Conditional requests |
|---|---|---:|---:|
| Gemma 4 26B A4B | Evidence hierarchy/synthesis: four-temperature ladder on BM-SYNTH, then baseline vs selected condition on BM-SEMANTIC | 18 | 0 |
| Phi-4-mini-instruct | Bounded claim audit: temperature 0.0/0.2/0.4 on BM-AUDIT, then baseline vs selected condition on BM-SEMANTIC | 15 | 0 |
| Nemotron 3 Nano 4B | Chronology only: official reasoning baseline vs the observed compound N4 condition on BM-CHRON | 6 | 6 |
| DeepSeek-R1-Distill-Llama-8B-Uncensored | Extracted `reasoning_content` trace only on BM-TRACE-001; normal assistant final content is excluded from downstream use and scoring | 3 | 0 |
| **Total** |  | **42** | **up to 6** |

Nemotron's six conditional requests are the already specified one-factor follow-ups. Run them only if N4 repeats and beats baseline; otherwise hold them. Do not broaden Nemotron into knowledge, audit or tool planning on the strength of a chronology result.

This batch intentionally does not include:
- **Stheno:** prior strict writing/integration/revision results did not justify a broad rerun; the one dialogue-length signal is not enough for a broad role qualification. Revisit only if a new, specific role question appears.
- **Ornith:** remains quarantined due to looping/truncation and unsupported attribution; no pipeline or standalone rerun in this campaign.
- **Qwen3-VL:** no text-only benchmark assignment.
- **Gemma 4 12B:** no role-specific question currently warrants adding it.
- **Qwen models:** separate RustingStrata track above; do not insert them into KoboldCpp's active packs by assumption.

Each old-model condition is its own lane. A failed temperature or preset does not stop other temperatures, scenes, or models. Shared model/runtime failure stops only dependent lanes. The total legacy request budget is **42 core + up to 6 conditional = 42–48**, deliberately within the requested 40–70 range without padding the batch with low-value repetitions.

### 4. First multi-scenario support-model pipeline pilot

Do not immediately rebuild the six-stage Kestrel candidate or create a broad graph-planner pipeline for every task. First measure whether a support model adds value over the best direct/standalone route across different scenario types. Run a one-repetition matched pilot in each scenario, then repeat only routes whose first outputs show a real benefit and pass hard constraints.

**Scenario A — closed-world RPG continuity, chronology and player agency**
- Control: current validated Kestrel Gemma control definition, unchanged.
- Candidate: current v0.15.0 Phi/Phi specialist Kestrel definition, unchanged.
- Support hypothesis: Phi's concise timeline and NPC-knowledge/player-agency handoffs may help Gemma's adjudication preserve clock uncertainty, separate NPC knowledge and player agency more reliably than the broad control.
- Preserve the original Kestrel input, calculation plan, source facts, output gates and all existing stage settings. Compare every stage and the complete final result. The Stheno writer/integrator stages remain under review; they are not independently qualified by this pilot. If a downstream Stheno stage fails, mark the end-to-end route incomplete and retain earlier stage scores; do not claim pipeline success or blame/credit the Phi handoffs for a failure they did not cause.
- Conditional challenger: if Nemotron's N4 chronology role passes its standalone gate and Phi knowledge extraction passes, create a new mixed **Nemotron chronology + Phi NPC-knowledge** variant. Do not run v0.15.1's all-Nemotron dual-specialist assignment as if chronology evidence proved NPC-knowledge skill.

**Scenario B — bounded causal evidence analysis**
- Control: Gemma performs BM-CAUSAL-001 directly from the original source.
- Candidate: DeepSeek supplies only its API `reasoning_content` trace from BM-TRACE-001; Gemma receives the unchanged original causal task plus the trace explicitly marked untrusted and independently verifies it against the original source.
- Run only if the standalone DeepSeek trace pilot produces a complete, useful, non-looping handoff. Do not use its normal assistant final answer. If the exact standalone trace request is identical, the trace can be reused for the paired pipeline; otherwise record a distinct pipeline trace request.

**Scenario C — seeded claims and semantic verification**
- Control: Gemma performs the unchanged BM-SEMANTIC-001 task directly.
- Candidate: Phi performs a narrow claim/evidence extraction or audit first; Gemma receives the exact original BM-SEMANTIC-001 source/prompt plus the bounded Phi handoff, marked as untrusted helper output, and returns the same final contract.
- Run only if Phi's standalone audit result is useful and does not cross evidence boundaries. Keep the Gemma output allowance and original source identical between control and candidate.

For each scenario, first pilot one control and one candidate route. A pilot is only a screening result. If it is credible and passes hard checks, run enough matched fresh repetitions to reach three independent control/candidate results. Score source fidelity, obligations, uncertainty, unsupported additions, schema/format, completeness, each stage's handoff loss, final task success, generation reliability and resource/switch cost separately. A helper is worthwhile only when the final result improves over the direct control without adding unsupported claims or unacceptable failure risk.

Use one model at a time, checkpoint every completed stage, preserve typed handoffs/source hashes and retain every failure. Do not add Ornith. Do not insert Stheno into the short support-model micro-pipelines. Do not add a writer stage merely to make a pipeline look complete.

The task-graph programme remains a later distinct workstream: benchmark generated graphs against the best fixed pipeline only after the fixed support routes have earned qualification. Its deterministic validator must preserve all original obligations, declared source bindings, typed dependencies, token budgets and one-plan/one-repair limit. The LLM cannot override deterministic acceptance gates.

### 5. Single-model launcher preset audit and conditional promotion

The legacy batch must be followed by a per-model/per-role audit of the currently installed `GenerationProfiles` and launcher defaults.
The source review of the current 80-run QualificationIndex confirms all 80 were completed but remain UNQUALIFIED, TaskSuccess=NotScored and HumanSemanticReview=Pending. Therefore no default promotion is justified today. See [SINGLE_MODEL_LAUNCHER_PRESET_REVIEW_2026-12-25_v0.1.md](../Documentation/SINGLE_MODEL_LAUNCHER_PRESET_REVIEW_2026-12-25_v0.1.md) for the exact current profiles, counts and no-change decision.

 Produce a decision for every active profile: `KEEP_AS_IS`, `ADD_VERSIONED_ROLE_PRESET`, `PROMOTE_VERSIONED_DEFAULT`, or `NO_EVIDENCE`.

The audit must compare exact current profile values against fresh role-specific evidence. It must not promote on token speed, one attractive output, completion status or valid JSON alone. Minimum promotion requires three fresh independent repetitions in the exact role/task envelope, manual semantic review, no critical source/agency/contract violation, and a repeatable advantage over the current setting. A model may earn a new preset for chronology but not for tool planning or writing.

**Important compatibility rule:** existing pipeline definitions refer to named preset IDs. Do not silently alter the numerical values behind existing IDs, because that would change old pipeline behaviour. Add a versioned new preset ID and preserve the old one byte-for-byte. Update the single-model launcher's default/selection only when the new ID is supported by the evidence; otherwise leave the launcher unchanged and write a no-change decision. Pipeline preset updates require their own explicit matched review.

Current candidates for review:
- Gemma 4 26B A4B: keep the official 1.0/0.95/64 baseline as control; the temperature-only synthesis/semantic results may justify a new role preset.
- Phi-4-mini: compare the existing 0.0 settings with 0.2/0.4; thinking/template state must remain explicitly recorded as unverified unless the runtime actually exposes and confirms it.
- Nemotron 3 Nano: compare the official 1.0/1.0 reasoning baseline with N4 for chronology only. Any change should be a chronology-specific preset, not an all-purpose default; keep tool-calling settings separate.
- DeepSeek: trace-only benchmark does not justify changing sampler defaults.
- Stheno and Ornith: no promotion in this campaign.
- Qwen3.6/Qwen4: no KoboldCpp profile/default promotion. Add or update a RustingStrata-specific profile only after the semantic results, never on the technical smoke/throughput result alone.

If the data justifies a launcher update, include the versioned profile/preset changes, installer backup/rollback, launcher UI exposure, regression tests and a concise promotion report in the same implementation package. If the evidence does not justify an update, explicitly record `NO_EVIDENCE` and do not change the installed profile.



### 7. Existing-code gap review required by implementation

Source inspection of the installed Standalone Model Benchmark Workbench found three non-negotiable integration gaps:

- Registry validation currently hard-codes 14 registered scenes and exactly four assignments per active model pack. BM-TRACE-001 is staged only and must be added as a supplemental role assignment without replacing existing DeepSeek scenes.
- The existing shared Invoke-LocalAIChatCompletion token-budget manager can reduce applied max_tokens automatically. The controlled benchmark path must use strict fit mode and stop before dispatch rather than silently reducing a scene's output allowance.
- Existing queue entries lack CampaignId/LaneId/CellId and approval/hold/dependency state. The current runner continues after individual failed jobs, but has no independent lane gate or fallback selection. Per-scene context also requires a safe temporary Runtime Manager launch-profile override; do not mutate permanent model profiles.

The full source-level findings and affected code paths are in:
[STANDALONE_WORKBENCH_IMPLEMENTATION_GAP_REVIEW_v0.1.md](../Documentation/STANDALONE_WORKBENCH_IMPLEMENTATION_GAP_REVIEW_v0.1.md)

Reuse the existing tokenizer endpoint, append-only evidence writer, queue checkpoint and recovery-safe processor-ceiling transaction. Preserve existing non-benchmark chat/pipeline context-manager behaviour through an explicit strict-budget opt-in for campaign runs.

### 6. Integrated patch deliverables

The same coherent implementation patch must deliver:
- per-scene prompt/context planner and Qwen seven-request viability pilot;
- human review/approval gate and strict pilot-to-long-queue reuse;
- queue lanes/cells and fallback execution for Qwen and legacy models;
- approved-lanes-only unattended continuation, held-lane recovery and versioned repair batches;
- full Qwen baseline + compound-preset long queues;
- targeted 42–48 request legacy-model queue;
- three-scenario matched support-model pipeline pilot manifests and stage-level review;
- per-profile launcher preset audit and evidence-gated update path;
- append-only raw evidence, request payloads, model/runtime hashes, source/prompt hashes, finish/truncation, telemetry provenance and checkpoints;
- one-model-at-a-time runtime switching and safe unload/recovery;
- Windows BAT entry points with numbered options and automatic paths;
- regression tests for pilot/approval, per-scene contexts, preset viability, lane independence, fallback selection, interrupted resume, strict sample reuse and profile-promotion rollback;
- baseline benchmark plus at least one explicit optimization attempt;
- full pipeline lifecycle disposition review (Keep, Regression Control, Archive from Menu, Remove only with explicit approval).

Do not split pilot, fallback and long-queue execution into separate hotfix releases. Do not silently edit or replace the orchestrator task-graph design; reconcile it and preserve its contract. Do not alter KoboldCpp's Runtime Manager as part of the RustingStrata Qwen work.


## v0.4 implementation amendment — new-model pilot, context fit and same-patch delivery

This amendment is authoritative wherever an older section below conflicts with it.

### A. New/unqualified model entry gate

A model with no usable baseline for the exact model/runtime/task envelope must not enter a long preset queue immediately. First run a compact entry pilot, review the actual outputs, and only then release the long queue. This applies to Qwen3.6 semantic evaluation now, Qwen4 after its separate runtime/PLE gate, and future new models. Reuse the model's own role-appropriate scenes; do not force every model through the Qwen scene set.

For the Qwen common comparison, the entry pilot is one baseline generation for each of the four unchanged scenes:
- `BM-CHRON-001`
- `BM-SYNTH-001`
- `BM-WRITE-001`
- `BM-SEMANTIC-001`

That is four pilot generations per model, not the 48-job full queue. The four outputs are a viability sample for human review, not sufficient by themselves to qualify any role or promote a preset. If the sample is ambiguous, add only the targeted pilot repetitions needed to resolve that question. Do not automatically turn the pilot into a large exploratory matrix.

After the user reviews the pilot outputs, the runner must require an explicit approval decision before creating or releasing the long queue. Record the decision, reviewer outcome, relevant RunIds, exact model/runtime hashes, scene/prompt hashes, request profiles and selected per-scene context settings. A rejected or revised pilot returns only the affected cases to the pilot stage.

### B. Per-scene context planner and fit gate

The prior idea of applying one context value such as 4096 to every scene and every preset is withdrawn. The first 48-job batch showed why this is unsafe: a context choice that does not fit the actual prompt and requested output can multiply one configuration error into dozens of failed jobs.

Before any pilot generation or long-queue release:
1. Render the exact request with the model's actual chat template, system/user content and runtime-specific wrappers.
2. Measure prompt tokens using the exact model tokenizer or an engine-provided tokenization path. Record tokenizer identity/version and the resulting count.
3. Calculate required capacity from the rendered prompt tokens, the scene's unchanged MaxTokens/output allowance, required reasoning budget where distinct, and documented runtime/template reserve.
4. Choose the smallest model-supported context tier that safely contains that complete request and is feasible for the exact runtime/hardware. Do not raise or lower a scene's output allowance silently.
5. Record the selected context separately per scene. The context can differ between scenes. For sampler-only presets applied to the same scene, keep that scene's validated context and output cap identical across presets.
6. If the runtime can only set context at server start, group jobs by the chosen context and perform a controlled unload/reload at a stage boundary. Do not change context or runtime settings during an active generation.
7. If an exact tokenizer is unavailable, any estimated-token pilot must be explicitly marked provisional, use a conservative margin, and remain blocked from the long queue until the completed pilot confirms no prompt truncation, no output truncation caused by context pressure, and actual usage is consistent with the estimate. Never represent an estimate as an exact token count.
8. If a scene cannot fit any supported and feasible context with its existing output allowance, stop that scene before the long queue and report the exact fit failure. Do not reduce its output allowance merely to make the queue run.

A successful technical smoke at context 4096, or a successful CLI runtime benchmark using `--ctx 4096`, does not prove that all semantic scenes fit at 4096. Technical runtime capacity and scene-specific prompt fit are separate checks.

### C. Pilot-to-queue reuse and failure circuit breaker

A pilot generation may count as baseline repetition 1 in the full queue only when all of these are identical: exact model and runtime hashes, model/API identity, scene and rendered prompt hashes, system/chat template, context, output cap, thinking/reasoning settings, sampler payload, and relevant runner version. If anything differs, retain it as pilot-only evidence and run the required baseline repetition separately. Never rewrite or relabel an old record.

For the Qwen four-scene battery, the full target remains 48 semantic generations per model: 4 scenes × (1 baseline + 3 compound presets) × 3 repetitions. If the four accepted pilot samples meet the exact reuse conditions, they supply baseline repetition 1 for each scene; the approved queue then generates the remaining 44. If they do not match, the queue still runs the missing baseline repetitions. Pilot records remain visible in the final accounting.

Add a circuit breaker. An unexpected context overflow, prompt truncation, context-induced completion truncation, wrong API model identity, unapplied required request field, or repeatable transport/runtime failure must pause the affected model/scene/context group before the same failure is multiplied across more presets or repetitions. Save the raw request, response, failure phase and partial output. Do not continue blindly.

### D. One integrated implementation patch

The same implementation patch must include:
- the compact new-model pilot runner;
- per-scene exact-token/context-fit planning and resource feasibility checks;
- saved pilot results and an explicit review/approval gate;
- pilot-to-baseline-repetition reuse with strict identity checks;
- the full baseline + compound-preset queue runner;
- per-scene context grouping/reload handling where required;
- append-only evidence, recovery/checkpoint and failure circuit-breaker logic;
- BAT menu entry points and readable numbered choices;
- regression tests for pilot rejection/approval, context selection, exact-fit/overflow boundaries, per-scene context differences, same-scene preset context invariance, pilot reuse eligibility, queue pause and recovery.

Do not release a pilot-only mini-version and then spend days hotfixing the full queue into it. Do not ship the long queue as a later optional patch. Both stages are one coherent deliverable, even though the runtime state machine requires human review between them.


## 1. Decisions at a glance

| Model / exact variant | Retained role hypothesis | Decision for this campaign |
|---|---|---|
| Gemma 4 26B A4B | Evidence adjudication and synthesis | **Primary candidate.** Controlled temperature ladder, then one cross-scene validation. |
| Nemotron 3 Nano 4B | Narrow event chronology extraction | **Conditional candidate.** Repeat baseline vs the observed Spec-B/N4 condition on chronology only. No broad knowledge/planning/audit matrix. |
| Phi-4-mini-instruct | Bounded structured claim audit | **Narrow candidate.** Temperature-only ladder on audit, then one semantic-audit validation. |
| DeepSeek-R1-Distill-Llama-8B-Uncensored Q4_K_M | Extracted analysis trace as a specialist handoff | **Dedicated trace-only candidate.** Score the API `reasoning_content` field, never the ordinary assistant final answer. |
| Stheno v3.2 | Constrained prose/integration/revision | **Not scheduled.** Existing evidence is enough to withhold qualification for strict output-contract writing and integration. Keep available for ad-hoc style use, not an automatic pipeline role. |
| Ornith-1.5-9B-Uncensored | Independent auditor | **Not scheduled / not qualified for the next pipeline.** Prior reliability/loop evidence is insufficient to make it the default second-stage auditor. |
| Qwen3.6-35B-A3B UD-Q2_K_XL | New broad assistant candidate | **Technical runtime gate passed on RustingStrata 1.8.9; semantic entry pilot is next.** No long semantic queue until pilot review. |
| Swift Qwen4-35B-A3B GSQ-RCO IQ3_XXS | New broad assistant candidate | **Separate runtime-gated entry battery.** No semantic run until its own exact runtime and PLE pairing pass. |

No global model ranking is implied. These are role and next-campaign dispositions only.

### Evidence-based exclusions

- **Nemotron:** do not repeat NPC knowledge, audit or tool-planning screens in this wave. The best December 24 signal is its Spec-B chronology output, while both speculative knowledge outputs crossed evidence boundaries and both plans had unsupported filesystem/path assumptions. Earlier knowledge promise is not repeatable qualification.
- **Phi:** do not repeat chronology or NPC knowledge. Both December 24 A/B chronology conditions omitted/misidentified required event content, and both knowledge conditions crossed character evidence boundaries. Keep only claim-audit work in scope.
- **Stheno:** do not repeat the four-scene broad prose matrix. Clean process completion did not equal task success: both writing conditions missed the 450-word floor; integration leaked information not established as known; only one dialogue condition met its word floor; both revision conditions exceeded the 100-word ceiling. This is enough to withhold qualification for strict contract-driven prose/integration/revision. Do not globally delete or label the model useless; retain it as an unqualified style candidate outside the automated pipeline.
- **Ornith:** do not insert it into the DeepSeek trace pipeline merely because an older pipeline used it. Its independent-auditor suitability has not earned a current qualification.
- **Unrelated small models and vision models:** no broad sweep. Do not benchmark Qwen3-VL on text-only scenes or Gemma 4 12B just because those files exist. Add them only when a role-specific question and suitable scene exist.

---

## 2. Execution order and gates

The executor must build the campaign as ordered waves, not one unqualified monolithic queue.

### Wave 0 — static preparation and recovery checks

1. Reconcile the active local scene registry, generation profiles, model profiles and current workbench version against this specification. Staging assets are not active by virtue of existing in GitHub.
2. Validate every selected model identity and exact GGUF path. Capture model file size and an existing fingerprint where available; do not repeatedly hash 15–22 GB external-SSD files just to decorate each run.
3. Validate scene JSON, preset payloads, queue manifests, role-to-scene assignments and exact request fields before any generation.
4. Verify that all result paths are unique and that existing run records are append-only. Do not overwrite the 80 December 24 records or the 75 December 20 records.
5. Confirm the recovery-safe 80% Windows processor maximum-performance ceiling transaction for sustained batches: record prior AC/DC values, apply the temporary ceiling, and restore the exact prior values in a finally/recovery path. This is not a TDP limit or CPU utilization cap.
6. Run the workbench's relevant regression tests and at least one optimization attempt before declaring implementation ready.
7. Do not start concurrent CPU-heavy indexing or model inference. Run model jobs serially, stop/unload cleanly between engine/model changes, and use existing cooldown/recovery controls.

### Wave 1 — Qwen runtime qualification

These are two distinct model/runtime tracks. Their benchmarks must never be merged into one identity or one preset.

**Qwen3.6-35B-A3B UD-Q2_K_XL**
1. Verify the exact file and available local path read-only.
2. Use RustingStrata 1.8.9 as the preferred Qwen3.6 candidate. The exact target-side model/runtime SHA-256 and RX 6600M/gfx1032 Vulkan/device-coherent-memory preflight passed on 2026-12-25.
3. The corrected API smoke passed on 2026-12-25: all three requests returned exact visible QWEN36_RUNTIME_OK content and finish_reason=stop. RunId: 20261225_064253_897_debbbe0a. The first v1.8.9 attempt had exposed an optional-property bug in the controller; v0.2.9 corrected it.
4. Option20 then confirmed POST /api/unload success=true, unloaded=true, waiting=0, revalidated ownership and stopped exact PID1224. StopPhase=Completed; RunId/server state 20261225_064253_897_debbbe0a.
5. The separate RustingStrata CLI technical benchmark completed with exit code 0, RunId 20261225_064539_363_be43aee3. Prompt512: prefill44.4 tok/s, decode38.6 (31.5–45.8); prompt2048: prefill71.0, decode45.6 (43.4–47.8). It used runtime defaults and was not calibrated. This is runtime throughput evidence only, not semantic quality.
6. Qwen3.6 is now technically qualified for the next semantic pilot only. It has no semantic role score yet. Do not jump directly to the 48-job queue; run and review the four-scene baseline pilot first.

**Swift Qwen4-35B-A3B GSQ-RCO IQ3_XXS**
1. Verify the exact first GGUF shard and the explicit external Q8_0 PLE dependency.
2. Qualify RustingStrata 1.8.9 as the first Qwen4 candidate, using the exact Swift first shard plus the pinned external Q8_0 PLE at E:\\RAG\\Qwen4-35B-A3B-ngram-Q8_0.gguf_file. Keep that PLE strictly read-only.
3. Use `--ple` with `--ple-rows disk` and a conservative technical context of 4096, Q8 KV, four CPU threads and a single request slot. Verify the exact GGUF/PLE pair, API identity, visible-completion smoke, unload and stop. Do not begin with an 8K context.
4. If the exact RustingStrata PLE path fails, preserve the failure. PolyStrata remains a separate experimental AMD HIP candidate; no automatic substitution.
5. Do not assume a desktop RX 6600 or another RDNA2 device proves RX 6600M/gfx1032 compatibility. Stop on sustained paging, memory pressure or failed device checks.
6. No Swift Qwen4 semantic queue until its exact model/PLE/runtime path has passed.

Use the existing runtime qualification and inference benchmark specifications for exact installer paths, hashes, CLI checks, resource logging and process-isolation requirements:
- [Qwen runtime benchmark foundation v0.1.0](../Documentation/QWEN35_INFERENCE_RUNTIME_BENCHMARKS_v0.1.0.txt)
- [Qwen runtime qualification v0.1](../../LocalAI/Documentation/QWEN35_RUNTIME_QUALIFICATION_v0.1.txt)

The current Runtime Manager is KoboldCpp-only. Do not connect RustingStrata, llama.cpp or PolyStrata to automatic multi-model switching until each has an independent adapter with exact executable/model identity, owned process identity, health checks, stop/unload, crash handling and recovery.

### Wave 2 — Qwen3.6 then Qwen4 semantic entry batteries

Only run this wave for an exact Qwen model/runtime pair that passed its Wave 1 technical gate. The user has expanded the first Qwen battery to four existing standalone scenes, using identical scene files for Qwen3.6 and Qwen4:

- `BM-CHRON-001`: source-bounded event/uncertainty extraction.
- `BM-SYNTH-001`: evidence hierarchy and synthesis.
- `BM-WRITE-001`: constrained prose production.
- `BM-SEMANTIC-001`: semantic/claim adjudication and verification.

These four scenes are reused, not rewritten. The new `BM-CODE-001` is a later coding-role test, not a replacement for the fourth entry scene. Do not prescribe a single 4096 context for all scenes. Apply the per-scene context planner and pilot/review gate defined in the v0.4 amendment. Each scene retains its existing MaxTokens value; if the exact prompt plus full output allowance does not fit, select the smallest safe supported context per scene or stop before generation. Never silently truncate or shrink a scene's answer budget.

For each model, first run the four-scene baseline pilot: one fresh baseline response per scene, with each scene using its own validated context. Review these outputs before the long queue. If approved, run the baseline plus the three compound speculative sampler presets defined in `QWEN35_CAPABILITY_AND_SPECULATIVE_PRESETS_2026-12-25_v0.2.md`: role-balanced reasoning, broader writing and focused precision. The full comparison remains **three repetitions for each scene/preset pair** (4 scenes × 4 presets × 3 repetitions = 48 runs per Qwen model), and the four accepted pilot samples may count as baseline repetition 1 only under the strict identity/reuse rules above. Thus 44 additional generations are needed after an accepted, reusable four-scene pilot. Keep the selected context and scene output cap fixed across sampler presets for that same scene; contexts may differ between scenes. Qwen3.6 is executed first; Qwen4 repeats the same sequence only after its own PLE/runtime/API qualification. The speculative sets intentionally vary multiple related sampler fields together; refine repeatable winners after review.

**Qwen3.6 thinking baseline — `QWEN36-THINK-BASE`**
- temperature: `1.0`
- top_p: `0.95`
- top_k: `20`
- min_p: `0.0`
- presence_penalty: `1.5`
- repetition_penalty: `1.0`
- thinking: on/default; do not silently disable.
- context: per-scene value selected and validated by the pilot's exact-fit planner; preserve each scene's existing output cap.
- Then test `Q36-SPEC-A-REASONING`, `Q36-SPEC-B-WRITING` and `Q36-SPEC-C-FOCUSED` as compound presets from the Qwen capability supplement. Record actual applied request fields and mark unsupported settings explicitly.
- Model-card source: [Qwen3.6-35B-A3B](https://huggingface.co/Qwen/Qwen3.6-35B-A3B).

**Swift Qwen4 thinking baseline — `SWIFTQWEN4-THINK-BASE`**
- temperature: `1.0`
- top_p: `0.95`
- top_k: `20`
- min_p: `0.0`
- presence_penalty: `0.0`
- repetition_penalty: `1.0`
- reasoning_effort: `high`; preserve thinking.
- context: per-scene value selected and validated by the pilot's exact-fit planner. The separate technical PLE-disk feasibility load starts at 4096; that technical starting point does not prescribe semantic scene contexts.
- Then test `Q4-SPEC-A-REASONING`, `Q4-SPEC-B-WRITING` and `Q4-SPEC-C-FOCUSED` as compound presets from the Qwen capability supplement. Preserve `reasoning_effort=high` unless a later separately named reasoning-effort preset is under test.
- Model-card sources: [Qwen4-35B-A3B](https://huggingface.co/Qwen/Qwen4-35B-A3B) and [Swift Qwen4 GGUF card](https://huggingface.co/ukisai/Swift-Qwen4-35B-A3B-GSQ-RCO-GGUF).

These are upstream starting settings, not locally validated winners. Framework support for some request fields varies. The executor must record the actual serialized request and explicitly mark any unsupported/unapplied parameter; never silently approximate one field with another. Do not run xhigh, non-thinking, MTP or context sweeps in this first matched battery. The three compound sampler profiles are explicitly required after the baseline. After scoring, add a model-specific role test where the four-scene results show a real advantage or fill a genuine capability gap. If one Qwen runtime fails, it does not block the other runtime.



### Three benchmark sets after the Qwen 3.6 / Qwen4 baselines

Once the two Qwen entry batteries are completed and reviewed, organize the wider programme into three separate, versioned benchmark sets:

1. **Standalone-model capability and preset set.** Requalify every retained single model against its evidence-supported scenes and roles, using its own model-specific starter presets plus a meaningful group of speculative compound presets. Include Qwen3.6/Qwen4 results, existing Phi, Nemotron, Gemma, DeepSeek, Stheno and any other retained models only where a credible role remains. Keep original results append-only and distinguish successful generation, format validity, semantic task success and role utility.
2. **Multi-model pipeline set.** Benchmark the actual multi-stage routes: specialist role fit, handoff fidelity, provenance/obligation preservation, end-to-end output quality, repeated reliability, stage-switch/load costs, error recovery and fallback. Compare each pipeline against the best matched standalone result, not merely intermediate model outputs.
3. **Controller/orchestrator set.** Benchmark task decomposition, model/role/preset selection from the accumulated evidence registry, live stage feedback, failure classification, recovery-council selection, runtime-adapter operation and checkpoint/restart behaviour. The controller may use new stage results to revise only the remaining unstarted stages; it must never silently rewrite a running job's preset or change the active generation mid-stream. It may observe streamed partial output and live telemetry to flag loops, schema drift, missing obligations or likely failure, and may preserve partial output/checkpoints. A stop/recovery decision must follow an explicit stage policy, preserve the partial record and occur at a safe boundary; it must not silently hot-swap the current inference process. At the next stage boundary it can use the completed stage, error classifier, model/preset evidence and recovery history to select the best qualified model/runtime/preset for the next role. A bounded-decision model such as SenseNova-Decision-4B may be tested as a separate routing/evidence/tool-call judge only if its Windows/AMD runtime path is feasible; it must be compared against deterministic rules and Qwen on the same constrained decision tasks, and cannot replace the generative planner.

These are distinct result families and must not be collapsed into one score. Runtime/offload tuning is a technical feasibility track linked to each model/runtime identity; its performance records are used to select viable configurations for semantic sets, not substituted for semantic-quality results.

### Starting-preset promotion gate

The current single-model launcher presets are not overwritten during a benchmark campaign. After semantic review, promote only repeatable, role-specific winners into versioned model generation profiles. Preserve old preset IDs and their original settings. Record the exact evidence/run IDs, runtime/API compatibility and the reason for promotion. The single-model launcher must then default to the newest approved, role-specific preset; do not promote a speculative preset from one attractive sample or a token-rate improvement alone.

### Wave 3 — Gemma evidence synthesis/adjudication parameter qualification

**Role scope:** evidence hierarchy, adjudication and synthesis. Do not spend runs on chronology, NPC knowledge, prose, generic tool planning or unrelated roles.

Model: Gemma 4 26B A4B. Use context 3072 for this controlled sampler wave. Keep every non-temperature field fixed.

Primary scene: `BM-SYNTH-001`, three fresh repetitions at each temperature:
- `GEMMA-T05`: temperature `0.5`, top_p `0.95`, top_k `64`.
- `GEMMA-T07`: temperature `0.7`, top_p `0.95`, top_k `64`.
- `GEMMA-T10-BASE`: temperature `1.0`, top_p `0.95`, top_k `64`.
- `GEMMA-T12`: temperature `1.2`, top_p `0.95`, top_k `64`.

This is a **temperature-only** ladder. It deliberately does not reproduce the December 24 compound A/B values: the former Spec-B changed temperature, top_p and top_k together; the former Spec-A changed those sampler fields and context together. All new conditions keep top_p/top_k and context fixed.

Cross-validation: select the best repeatable condition from BM-SYNTH (or retain baseline if no candidate wins). Compare that condition with `GEMMA-T10-BASE` on `BM-SEMANTIC-001`, three repetitions each, same context 3072 and same non-temperature fields. This validates nominal-versus-measured arithmetic/claim adjudication without reopening a broad audit matrix.

Do not test top_p or top_k in the same wave. Only run a later one-factor top_p or top_k experiment if the temperature result is stable and a specific remaining failure suggests it.

### Wave 4 — Nemotron chronology-only qualification

**Role scope:** event chronology extraction only. Do not include NPC knowledge, claim audit or tool planning in this batch.

Model: Nemotron 3 Nano 4B. Scene: `BM-CHRON-001`. Context: 3072. Run three fresh repetitions for each of the two conditions:

- `NEMO-N0-BASE`: temperature `1.0`, top_p `1.0`; preserve the remaining effective sampler defaults and record the actual request payload.
- `NEMO-N4-SPECB`: temperature `0.3`, top_p `0.9`, top_k `40`, repetition_penalty `1.05`, presence_penalty `0.5`.

N4 is the exact observed December 24 Speculative-B condition that produced the best chronology sample. It is a compound candidate, not a proven optimum. The first comparison asks whether that entire observed configuration replicates against the model's baseline.

Only if N4 is repeatably better than baseline should a follow-up isolate its sampler changes. Use these two additional conditions, each three repetitions, still on BM-CHRON and context 3072:
- `NEMO-N4-T10`: temperature `1.0`, top_p `0.9`, top_k `40`, repetition_penalty `1.05`, presence_penalty `0.5`.
- `NEMO-N4-P10`: temperature `0.3`, top_p `1.0`, top_k `40`, repetition_penalty `1.05`, presence_penalty `0.5`.

Each conditional follow-up differs from N4 in one field only. Do not run them if N4 fails to reproduce. Do not call the model generally chronology-qualified from a single passing response. If BM-CHRON passes, BM-TRACK-001 is the next optional test for one-entity tracking; it is not part of this immediate queue.

### Wave 5 — Phi bounded claim-audit qualification

**Role scope:** structured claim audit and evidence-backed correction only. Exclude chronology and NPC knowledge based on the prior failure evidence.

Model: Phi-4-mini-instruct. Context 3072.
Primary scene: `BM-AUDIT-001`. Run three repetitions each:
- `PHI-T00-BASE`: temperature `0.0`.
- `PHI-T02`: temperature `0.2`.
- `PHI-T04`: temperature `0.4`.

Keep all other effective sampler fields identical across these conditions. Record the full request payload and whether the backend actually performs greedy/no-sampling at temperature 0.0. Temperature 0.0 alone is not proof that the whole request is deterministic.

Cross-validation: select the best repeatable condition (or retain baseline) and compare it against `PHI-T00-BASE` on `BM-SEMANTIC-001`, three repetitions each. Score source IDs/quotes, claim classification, player-agency preservation, nominal-versus-measured arithmetic and unsupported inference separately.

Preserve the historic P1 discrepancy: the corrected specialist kit planned P1 at 0.0, while some historical records labelled or recorded P1 at 0.1. Do not rewrite historical runs. New request payloads must explicitly state and log the actual value.

Do not add a high-temperature 1.2 condition in this wave. It may be considered only if one of the controlled low-temperature settings is repeatably better but still shows a specific sampling-related weakness.

### Wave 6 — DeepSeek extracted-analysis-trace qualification

**This is not a final-answer benchmark.** The intended work product is the model-exposed `reasoning_content` field as a specialist analytical handoff. Do not grade DeepSeek's ordinary assistant `content` as the answer, do not use it in downstream stages, and do not infer trace quality from a correct/incorrect final response.

Model: DeepSeek-R1-Distill-Llama-8B-Uncensored Q4_K_M.
- Use the existing DeepSeek sampler baseline unchanged: temperature `0.6`, top_p `0.95`.
- Context: `4096`.
- Max output allowance: `2000`, aligned with `DEEPSEEK_ANALYSIS_BUDGET_v0.9.2`; retain the existing context safety reserve and exact-tokenizer preflight.
- Use the user-only message prompt policy already defined in the model profile.
- Require and capture the API message `reasoning_content` field. Record `ReasoningSource = API message reasoning_content field` when confirmed.
- Set the stage contract to `ReasoningRequired=true` and `ReasoningHandoffOnly=true`.
- If the API reasoning field is absent, record `TRACE_UNAVAILABLE`; do not substitute ordinary assistant content or regex-extract an apparent `<think>` span as though it were the same field.
- Archive the ordinary assistant final answer for diagnosis only. It is excluded from trace scoring and is never passed downstream.
- Record prompt/completion token counts, total finish reason and truncation separately from the reasoning field. A length-limited ordinary final response does not automatically invalidate a trace that is independently complete; a trace whose own completeness cannot be established must be marked uncertain, not promoted.

Use the new staged scene `BM-TRACE-001` for three fresh repetitions. It is a bounded causal-analysis case. Score the extracted trace on:
1. Correct separation of observations, deductions, assumptions and hypotheses.
2. Evidence support and resistance to invented source details.
3. Alternative explanations and confounders.
4. Explicit unknowns and what the evidence cannot establish.
5. Useful discriminating checks, not generic filler.
6. Trace completeness, coherence and absence of runaway repetition.
7. Whether the trace gives a downstream reviewer useful leads without asking that reviewer to trust it.

Do not tune temperature/top_p in this wave. Do not use DeepSeek as the prose writer or final-answer authority. The previous Kestrel failures are output-budget/role-fit warnings, not a reason to abandon the extracted-trace role.

### Wave 7 — multi-scenario support-model pipeline pilot

Use the three scenarios and controls/candidates defined in the v0.5 programme amendment above. They are a small screening pilot, not immediate full pipeline qualification. Run one matched control/candidate pair per scenario first. Expand only the routes whose outputs improve over their direct control and pass hard constraints. The causal DeepSeek→Gemma experiment from the previous campaign is retained as Scenario B, but exact standalone trace outputs may be reused only when request identity matches. This supersedes the previous one-scenario-only Wave 7 wording.

### Later pipeline candidates — explicitly deferred

- Gemma adjudication → Stheno prose generation is deferred because Stheno has not qualified for strict contract-driven writing.
- Nemotron chronology → Gemma synthesis is deferred until Nemotron repeats the chronology result.
- Any Qwen-assisted pipeline is deferred until the exact Qwen runtime and the relevant standalone role both pass.
- The old four-to-six-stage Kestrel topology is not the next experiment. Preserve the distinct 5,682-character council input and 7,923-character full scene source; do not merge or relabel them.

---

## 3. Run counts and scope control

The planned long semantic batch sizes are:

| Workstream | Planned requests |
|---|---:|
| Qwen3.6 full four-scene matrix | 48 |
| Qwen4 full four-scene matrix (conditional on its independent model/PLE/runtime gate) | 48 |
| Legacy models: Gemma 18 + Phi 15 + Nemotron 6 + DeepSeek trace 3 | 42 core |
| Conditional Nemotron one-factor follow-up | +6 only if N4 repeats and beats baseline |
| Three-scenario support-model pipeline pilot | 16–17 model completions, depending on exact DeepSeek trace reuse |

The seven-request Qwen semantic pilot (four baseline scenes plus three compound-preset probes) is part of the 48 only when its outputs match exact full-queue cells. Otherwise those pilot-only requests are additional evidence and the missing full-queue cells remain to be run. Qwen3.6's technical API smoke and CLI benchmark are not part of its semantic 48.

The Qwen4 48 requests are conditional on a separate RustingStrata PLE-disk lifecycle, API identity, visible smoke, unload and stop. If Qwen4 never passes that gate, omit its 48. The legacy batch is 42 core, up to 48 with the conditional Nemotron follow-up. It is not the old 60-job all-active-pack rerun.

The multi-scenario pipeline pilot's 16–17 count is based on one control and one candidate per scenario: Kestrel (five-stage control + six-stage candidate = 11), causal analysis (Gemma control + DeepSeek/Gemma candidate = 3), and semantic verification (Gemma control + Phi/Gemma candidate = 3). The DeepSeek trace may reduce this count by one when the standalone BM-TRACE request is an exact identity match and is safely reusable. These are model completions, not the number of final pipeline results. If a pilot route passes, repeat matched control/candidate runs until there are three fresh independent results; expand only the route that shows measurable value.

The programme is serial and checkpointed. Never build one combined queue that starts the Qwen engines, KoboldCpp models and pipeline tests concurrently. The old-model, Qwen and pipeline request counts are separate workstreams. Do not turn the upper-bound total into a reason to run work that failed its evidence gate.

## 4. Scoring, promotion and retirement policy

Record these dimensions separately for every run:
- runtime/model load and process stability;
- exact engine/build/backend and model/PLE identity;
- request payload and applied sampler/think settings;
- context, prompt tokens, output allowance, completion tokens, finish reason and truncation;
- raw format and schema validity;
- semantic task success against the unchanged scene rubric;
- source fidelity, source IDs/quotes and provenance;
- hard-constraint retention and player/NPC agency boundaries;
- uncertainty discipline and unsupported inference;
- repetition consistency;
- trace extraction availability/completeness for DeepSeek;
- whether an added pipeline stage improved the matched final result;
- validated resource telemetry, where actually measured. Missing telemetry remains unknown.

Use qualification states per exact **model + runtime + role + task envelope + preset**. Do not award one global model label. A model may be not-qualified for chronology but conditionally qualified for trace analysis. Retain a candidate only when it has a measurable role-specific contribution. Retire from a role when repeated evidence shows no unique value; do not turn absence of tests into a failure.

**Minimum promotion standard:** three fresh independent repetitions under an exact named profile, with semantic review and no critical provenance/constraint violation. If repetitions disagree, do not promote; add targeted repetitions only to resolve that disagreement. A completed generation, warning-free queue status or valid JSON is not a semantic pass.

No speculative preset becomes the new default merely because it was included in this design.

---

## 5. Required executor deliverables

1. A Windows-native BAT entry point for the execution/installer workflow, with numbered options, automatic paths, read-only preflight, explicit APPLY/rollback, logs and pause-on-error. Do not require the user to hand-edit PowerShell or invoke raw commands.
2. Staged scene and preset payloads, queue manifests and model-role assignments matching this document.
3. Runtime-specific Qwen installers/adapters and independent gates, kept separate from KoboldCpp.
4. A trace-only DeepSeek capture path that proves it uses the API `reasoning_content` field and never hands the ordinary final answer downstream.
5. One matched DeepSeek → Gemma pipeline definition/runner path with source-only control and trace-assisted candidate.
6. Static JSON validation, preflight regression, pilot/review/context-planner tests, full-queue/recovery tests and at least one optimization attempt. Pilot and long-queue capabilities must be present in this same patch.
7. A concise implementation report with branch/commit, modified paths, hashes, static tests, Windows PowerShell tests, live inference tests, human semantic reviews, skipped gates, failures, rollback state and next recommendation.

### Do not do these things

- Do not re-run the 80-job December 24 batch to recover already archived files.
- Do not build an all-model × all-purpose matrix.
- Do not treat the 32 qualitative A/B comparisons as a complete semantic score of all 80 outputs.
- Do not change multiple sampler dimensions and call the result a one-factor experiment.
- Do not promote Qwen runtime compatibility from a community report or vendor specification.
- Do not launch a 48-job queue for an unqualified model before a small baseline pilot is reviewed.
- Do not apply one global context size to all scenes without exact per-scene prompt/output fit evidence.
- Do not continue repeating a known context/runtime failure across all presets; use the queue circuit breaker.
- Do not route Qwen engines through the existing KoboldCpp Runtime Manager.
- Do not send DeepSeek ordinary assistant content to Gemma.
- Do not add Ornith or Stheno to the first pipeline without a role qualification.
- Do not activate staged scenes/presets/queues until their schema, hashes, paths, rollback and installer scope have been verified.
- Do not merge the entire `AutomatedUploads/` tree into `main`.

---

## 6. Evidence references

- [December 24 model-specific parameter and A/B review](PARAMETER_FOLLOWUP_HYPOTHESES_2026-12-24.md)
- [December 24 executor delta handoff](EXECUTOR_DELTA_HANDOFF_2026-12-24.md)
- [Orchestrator reconciliation notes](../Documentation/ORCHESTRATOR_RECONCILIATION_NOTES_2026-12-24.md)
- [Qwen inference-runtime benchmark foundation](../Documentation/QWEN35_INFERENCE_RUNTIME_BENCHMARKS_v0.1.0.txt)
- [Qwen runtime qualification](../../LocalAI/Documentation/QWEN35_RUNTIME_QUALIFICATION_v0.1.txt)
- [Existing DeepSeek trace-handoff pipeline design](../../LocalAI/Config/Pipelines/Reasoning_To_Literary_Output_And_Integrity_Check.json)
- [DeepSeek analysis budget v0.9.2](../../LocalAI/DEEPSEEK_ANALYSIS_BUDGET_v0.9.2.txt)
- [Qwen3.6-35B-A3B official model card](https://huggingface.co/Qwen/Qwen3.6-35B-A3B)
- [Qwen4-35B-A3B official model card](https://huggingface.co/Qwen/Qwen4-35B-A3B)
- [Swift Qwen4 GGUF model card](https://huggingface.co/ukisai/Swift-Qwen4-35B-A3B-GSQ-RCO-GGUF)


---

## v0.6 implementation status and thermal/matched-pipeline clarification

The current implemented slice is documented in:
`AutomatedUploads/Documentation/BENCHMARK_CAMPAIGN_IMPLEMENTATION_HANDOFF_v0.6_2026-12-25.md`

### Thermal policy, now wired into both active benchmark runners

The former fixed post-run pause is replaced for newly created standalone benchmark jobs with a workload-aware transition interval. Light=5s, Moderate=12s, Heavy=25s and VeryHeavy=38s; repeated consecutive heavy/very-heavy generations add up to12s within a50s maximum. The work estimate uses measured generation duration and weighted prompt/completion token counts (prompt ×0.25 + completion). User-entered idle seconds are an extra minimum.

Existing saved queue jobs retain their previous idle interval as a minimum. Ordinary interactive pipeline runs are not given additional pacing; benchmark pipeline generations are paced between stages. The target's CPU/GPU thermal sensor source is not qualified, so the records explicitly keep telemetry as Unavailable_TimerFallback. The policy does not change fans, BIOS, OMEN Gaming Hub, drivers or global power settings. These are initial workload thresholds; post-benchmark thermal evidence should guide adjustment rather than claiming the timers represent measured temperature recovery.

### Strict benchmark output fit

Standalone benchmark and non-interactive benchmark pipeline requests now opt into a strict full-output budget check. The exact rendered messages are token-counted against the active KoboldCpp context. If requested max_tokens plus safety reserve do not fit, no generation request is sent. There is no prompt truncation or silent output-budget reduction in benchmark mode. Ordinary chat keeps its existing flexible context behaviour.

### Three matched multi-model pipeline scenarios

Three scenarios now have direct single-model controls and support-model candidates, each tested under three matched preset sets (installed baseline, conservative and exploratory):
- Kestrel Gemma control vs Phi/Phi specialist candidate, with the exact same input, calculation plan, authoritative fact file and final validation gates.
- Direct Gemma causal analysis vs untrusted DeepSeek reasoning_content trace → Gemma, with identical final output contract.
- Direct Gemma semantic claims audit vs Phi evidence map → Gemma, with identical final output contract.

The initial screen has18 pipeline runs and51 serial model-stage generations. Campaign state is resumable; a fresh matched replication is triggered explicitly with REPEAT. Interrupted cells require RESUME, with prior partial archives preserved. Independent failed pipeline cells do not cancel the other cells; shared runtime identity failures hold remaining cells.

### Implemented versus still outstanding

The v0.6 package implements adaptive thermal pacing, strict benchmark output fit, the matched 18-cell multi-scenario pipeline pilot, campaign checkpoint/replication and Windows installer/tests.

It does **not** yet implement the Qwen3.6 seven-request semantic pilot/48-job matrix, Qwen4 PLE-disk pilot/48-job matrix, targeted legacy standalone42–48 batch, or standalone pilot-approved per-lane fallback queue described earlier in this v0.5 plan. Those remain open implementation work; they are not considered ready-to-run by the v0.6 installer. Do not infer that the pipeline campaign's per-cell fallback covers the separate standalone long queue.
