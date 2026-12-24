# LocalAI Execution Campaign Specification v0.2

**Date:** 2026-12-24  
**Status:** Orchestrator-approved design for executor implementation; not installed, not active in the benchmark registry, and not yet run.  
**Repository:** `ianbencher-hash/localai`  
**Branch:** `uploaderworkaround`  
**Starting branch head:** `f79d2417c8b42792b62cde91a05da5ba8d412031`

This document is the authoritative execution decision for the next benchmark campaign. It resolves the open matrix in `CAMPAIGN_DESIGN_2026-12-24.md` and supersedes its "exact matrix remains undecided" language. It also narrows the broad model-role grid: **do not test every model on every purpose.** Reuse existing evidence to exclude unsuitable model-role combinations, and spend new runs only where a real qualification question remains.

The executor should implement the scenes, exact request presets, qualification gates, queues, and one matched pipeline experiment below. The implementation must remain staged/recoverable and must not silently alter the active installation or merge the staging tree wholesale into `main`.

---

## 1. Decisions at a glance

| Model / exact variant | Retained role hypothesis | Decision for this campaign |
|---|---|---|
| Gemma 4 26B A4B | Evidence adjudication and synthesis | **Primary candidate.** Controlled temperature ladder, then one cross-scene validation. |
| Nemotron 3 Nano 4B | Narrow event chronology extraction | **Conditional candidate.** Repeat baseline vs the observed Spec-B/N4 condition on chronology only. No broad knowledge/planning/audit matrix. |
| Phi-4-mini-instruct | Bounded structured claim audit | **Narrow candidate.** Temperature-only ladder on audit, then one semantic-audit validation. |
| DeepSeek-R1-Distill-Llama-8B-Uncensored Q4_K_M | Extracted analysis trace as a specialist handoff | **Dedicated trace-only candidate.** Score the API `reasoning_content` field, never the ordinary assistant final answer. |
| Stheno v3.2 | Constrained prose/integration/revision | **Not scheduled.** Existing evidence is enough to withhold qualification for strict output-contract writing and integration. Keep available for ad-hoc style use, not an automatic pipeline role. |
| Ornith-1.5-9B-Uncensored | Independent auditor | **Not scheduled / not qualified for the next pipeline.** Prior reliability/loop evidence is insufficient to make it the default second-stage auditor. |
| Qwen3.6-35B-A3B UD-Q2_K_XL | New broad assistant candidate | **Runtime-gated entry battery.** No semantic run until an exact runtime passes. |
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
2. Run the RustingStrata 1.8.8 Vulkan capability check on the RX 6600M/gfx1032.
3. Only if that check passes, run its short load/smoke test and three repeated identical short inference checks.
4. If RustingStrata fails its hard capability/load gate, record the precise failure and then test llama.cpp b13515 Vulkan as a separate fallback. b13604 remains an optional version comparison, not a silent replacement for b13515.
5. No Qwen3.6 semantic queue until one exact engine/model pair passes.

**Swift Qwen4-35B-A3B GSQ-RCO IQ3_XXS**
1. Verify the exact first GGUF shard and the explicit external Q8_0 PLE dependency.
2. Qualify PolyStrata v0.2.20-poly.16 AMD HIP as the first candidate, using the existing cautious 8K runtime configuration and separate port/lifecycle checks.
3. If the exact HIP build/load path fails, preserve that failure. Any RustingStrata compatibility probe is a separate experiment, not an automatic substitution.
4. Do not assume a desktop RX 6600 result proves RX 6600M/gfx1032 compatibility. Stop on sustained paging or failed memory/device checks.
5. No Swift Qwen4 semantic queue until its exact engine/model/PLE pairing passes.

Use the existing runtime qualification and inference benchmark specifications for exact installer paths, hashes, CLI checks, resource logging and process-isolation requirements:
- [Qwen runtime benchmark foundation v0.1.0](../Documentation/QWEN35_INFERENCE_RUNTIME_BENCHMARKS_v0.1.0.txt)
- [Qwen runtime qualification v0.1](../../LocalAI/Documentation/QWEN35_RUNTIME_QUALIFICATION_v0.1.txt)

The current Runtime Manager is KoboldCpp-only. Do not connect RustingStrata, llama.cpp or PolyStrata to automatic multi-model switching until each has an independent adapter with exact executable/model identity, owned process identity, health checks, stop/unload, crash handling and recovery.

### Wave 2 — Qwen base semantic entry battery

Only run this wave for a Qwen runtime/model pair that passed Wave 1. Both Qwen variants receive the same three existing scenes, not the full library:

- `BM-CHRON-001`: source-bounded event/uncertainty extraction.
- `BM-SYNTH-001`: evidence hierarchy and synthesis.
- `BM-WRITE-001`: constrained prose production.

Run **three fresh repetitions per scene per Qwen variant**. This is an entry battery, not a 3-model-purpose matrix or a sampler sweep. Reuse the existing scene JSON unchanged so results can be compared to prior models.

**Qwen3.6 thinking baseline — `QWEN36-THINK-BASE`**
- temperature: `1.0`
- top_p: `0.95`
- top_k: `20`
- min_p: `0.0`
- presence_penalty: `1.5`
- repetition_penalty: `1.0`
- thinking: on/default; do not silently disable.
- initial engine context: retain the qualified Qwen3.6 runtime baseline (the current runtime plan starts at 4096).
- Model-card source: [Qwen3.6-35B-A3B](https://huggingface.co/Qwen/Qwen3.6-35B-A3B).

**Swift Qwen4 thinking baseline — `SWIFTQWEN4-THINK-BASE`**
- temperature: `1.0`
- top_p: `0.95`
- top_k: `20`
- min_p: `0.0`
- presence_penalty: `0.0`
- repetition_penalty: `1.0`
- reasoning_effort: `high`; preserve thinking.
- initial engine context: retain the qualified PolyStrata baseline (the current runtime plan starts at 8192).
- Model-card sources: [Qwen4-35B-A3B](https://huggingface.co/Qwen/Qwen4-35B-A3B) and [Swift Qwen4 GGUF card](https://huggingface.co/ukisai/Swift-Qwen4-35B-A3B-GSQ-RCO-GGUF).

These are upstream starting settings, not locally validated winners. Framework support for some request fields varies. The executor must record the actual serialized request and explicitly mark any unsupported/unapplied parameter; never silently approximate one field with another. Do not run xhigh, non-thinking, MTP, context sweeps or sampler tuning in this base wave. After scoring, only add a model-specific role test where its base results show a real advantage or fill a genuine capability gap. If one Qwen runtime fails, it does not block the other runtime.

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
| Qwen base entry battery: two models × three scenes × three repetitions (only for runtime-qualified engines) | 18 |
| Gemma: four temperatures × three repetitions on BM-SYNTH, then baseline + selected temperature × three on BM-SEMANTIC | 18 |
| Nemotron: baseline + N4 × three repetitions on BM-CHRON | 6 |
| Phi: three temperatures × three repetitions on BM-AUDIT, then baseline + selected temperature × three on BM-SEMANTIC | 15 |
| DeepSeek: three trace-only repetitions on BM-TRACE-001 | 3 |
| DeepSeek → Gemma pipeline: three DeepSeek trace stages plus three Gemma direct controls and three Gemma trace-assisted outputs | 9 |
| **Total maximum before conditional Nemotron isolation** | **69** |

The 18 Qwen slots are conditional on both exact runtimes passing; failed runtime gates do not create semantic attempts. The pipeline's three DeepSeek trace generations are separate matched pipeline inputs, not duplicate records of Wave 6. The optional Nemotron one-factor follow-up adds six more slots only if N4 replicates and beats baseline.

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
6. Static JSON validation, preflight regression, queue/recovery tests and one optimization attempt.
7. A concise implementation report with branch/commit, modified paths, hashes, static tests, Windows PowerShell tests, live inference tests, human semantic reviews, skipped gates, failures, rollback state and next recommendation.

### Do not do these things

- Do not re-run the 80-job December 24 batch to recover already archived files.
- Do not build an all-model × all-purpose matrix.
- Do not treat the 32 qualitative A/B comparisons as a complete semantic score of all 80 outputs.
- Do not change multiple sampler dimensions and call the result a one-factor experiment.
- Do not promote Qwen runtime compatibility from a community report or vendor specification.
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
