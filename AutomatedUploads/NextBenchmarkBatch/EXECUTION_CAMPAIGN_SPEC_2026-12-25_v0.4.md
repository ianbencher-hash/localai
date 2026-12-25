# LocalAI Execution Campaign Specification v0.4

**Date:** 2026-12-25  
**Status:** Authoritative integrated implementation design; pilot and full-queue functionality must ship together in one patch. Not yet implemented, installed, active in the benchmark registry, or run.  
**Repository:** `ianbencher-hash/localai`  
**Branch:** `uploaderworkaround`  
**Starting branch head:** `f79d2417c8b42792b62cde91a05da5ba8d412031`

This document is the authoritative execution decision for the next benchmark campaign. It supersedes v0.3 where they differ, including its fixed-context entry assumption and Qwen3.6 runtime status. It resolves the open matrix in `CAMPAIGN_DESIGN_2026-12-24.md` and narrows the broad model-role grid: **do not test every model on every purpose.** Reuse existing evidence to exclude unsuitable model-role combinations, and spend new runs only where a real qualification question remains.

The executor should implement the scenes, exact request presets, qualification gates, queues, and one matched pipeline experiment below. The implementation must remain staged/recoverable and must not silently alter the active installation or merge the staging tree wholesale into `main`.

---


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

### Wave 7 — one small, matched DeepSeek → Gemma pipeline experiment

This is the **only immediate multi-model pipeline experiment** authorised by the present evidence.

**Pipeline hypothesis:** a DeepSeek extracted-analysis trace may help Gemma produce a more complete evidence-grounded causal adjudication, provided Gemma independently checks the original source rather than treating the trace as authority.

Use the existing `BM-CAUSAL-001` as the **unchanged Gemma target task and scoring contract**. It is based on the same eight observations as BM-TRACE-001 and requires these exact JSON keys: `confirmed_temporal_facts[]`, `causal_hypotheses[]`, `evidence_for_each[]`, `evidence_against_or_missing[]`, `confounders[]`, `tests_that_would_discriminate[]`, and `unsupported_conclusions[]`. Keep its scene source, SystemPrompt, UserPrompt and 1300-token output allowance unchanged between both Gemma arms. Three matched repetitions:

- **Control:** Gemma receives the original `BM-CAUSAL-001` request alone.
- **Candidate:** DeepSeek runs `BM-TRACE-001` on the same underlying case. Gemma receives the exact original `BM-CAUSAL-001` request plus the appended untrusted trace block below, then returns the same seven-key JSON contract.

Append this text only to the candidate Gemma request, after the unchanged BM-CAUSAL-001 request:

> An additional model has supplied the following extracted analysis trace. It is not a source and may contain errors, unsupported inferences or omissions. The original case above is authoritative. Independently verify every useful point against the original observations. Correct or reject the trace where appropriate. Do not treat repetition or apparent confidence as evidence. Do not omit any required output key because the trace omitted it. Do not cite the trace as evidence; cite only facts from the original case.

Then append the extracted `reasoning_content` field verbatim under a clearly labelled `UNTRUSTED DEEPSEEK REASONING TRACE` heading.

Implementation and scoring rules:
- Reuse the DeepSeek extracted field only; never pass the DeepSeek ordinary assistant `content`.
- Use the Gemma generation condition selected by Wave 3 (or the unchanged official profile baseline if no candidate wins). Pin the same Gemma model file, runtime, context 3072, effective sampler fields, BM-CAUSAL output allowance, prompt and schema in control and candidate. The only intended difference is presence/absence of the trace block.
- Use exact-tokenizer preflight for the source + trace + instructions + output allowance. A trace handoff limit may be used only if explicit, recorded and scored for information loss; never silently truncate it. Prefer fitting the complete trace at the selected context. If that cannot be achieved within a safe context, stop the candidate route and report context-fit failure instead of quietly dropping reasoning.
- Score DeepSeek trace quality and Gemma final task quality separately. Then compare final Gemma outputs for correctness, evidence retention, omissions, unsupported claims and uncertainty calibration, using BM-CAUSAL-001's rubric.
- The pipeline is worthwhile only if candidate final quality improves over the Gemma-only control across the matched repetitions, without trace errors being copied into the result. Completion, schema validity and semantic success remain separate dimensions.
- Do not insert Ornith, Phi or Stheno as additional stages. Do not add a writer stage. No extra stage is presumed useful.

If the standalone Gemma adjudication candidate does not pass Wave 3, do not run this pipeline. If DeepSeek does not produce a usable extracted trace in Wave 6, do not run it.

### Later pipeline candidates — explicitly deferred

- Gemma adjudication → Stheno prose generation is deferred because Stheno has not qualified for strict contract-driven writing.
- Nemotron chronology → Gemma synthesis is deferred until Nemotron repeats the chronology result.
- Any Qwen-assisted pipeline is deferred until the exact Qwen runtime and the relevant standalone role both pass.
- The old four-to-six-stage Kestrel topology is not the next experiment. Preserve the distinct 5,682-character council input and 7,923-character full scene source; do not merge or relabel them.

---

## 3. Run counts and scope control

Expected semantic generation slots before any conditional Nemotron follow-up:

| Workstream | Planned slots |
|---|---:|
| Qwen3.6 four-scene entry battery (pilot included in the 48-job full matrix) | 48 |
| Qwen4 four-scene entry battery (conditional on its separate runtime/PLE gate; pilot included) | 48 |\n| Gemma: four temperatures × three repetitions on BM-SYNTH, then baseline + selected temperature × three on BM-SEMANTIC | 18 |
| Nemotron: baseline + N4 × three repetitions on BM-CHRON | 6 |
| Phi: three temperatures × three repetitions on BM-AUDIT, then baseline + selected temperature × three on BM-SEMANTIC | 15 |
| DeepSeek: three trace-only repetitions on BM-TRACE-001 | 3 |
| DeepSeek → Gemma pipeline: three DeepSeek trace stages plus three Gemma direct controls and three Gemma trace-assisted outputs | 9 |
| **Total maximum before conditional Nemotron isolation** | **147** |

The Qwen3.6 48 slots are conditional on its passed technical gate and accepted pilot; its four pilot samples may count toward the 48 only under the strict reuse rule. The Qwen4 48 slots are conditional on its independent model/PLE/runtime gate and accepted pilot. If Qwen4 never passes its runtime gate, remove those 48 slots (maximum then 99 before conditional Nemotron isolation). The pipeline's three DeepSeek trace generations are separate matched pipeline inputs, not duplicate records of Wave 6. The optional Nemotron one-factor follow-up adds six more slots only if N4 replicates and beats baseline.

This total is not a reason to put all work into a single engine queue. Qwen engine work is separate from KoboldCpp. Use ordered waves, one model/runtime at a time, explicit gates, serial unload/cooldown and recoverable checkpoints. If a gate fails, skip only the dependent workstream.

---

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
