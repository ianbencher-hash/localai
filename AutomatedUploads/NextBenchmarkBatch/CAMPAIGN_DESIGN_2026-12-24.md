# LocalAI Next Benchmark Campaign — Design v0.1.0

> **Execution decision supersedes open planning:** This document remains the conceptual campaign framework. Exact model-role assignments, exclusions, presets, run counts, Qwen base battery and the first pipeline are now finalized in [EXECUTION_CAMPAIGN_SPEC_2026-12-24_v0.2.md](EXECUTION_CAMPAIGN_SPEC_2026-12-24_v0.2.md). Do not follow the earlier statements below that defer the matrix or execution order; v0.2 is authoritative.


**Status:** Supporting conceptual framework and staged benchmark assets. The exact execution matrix is finalized in v0.2; this document is not a runnable queue.  
**Repository:** ianbencher-hash/localai  
**Branch:** uploaderworkaround  
**Purpose:** Design the next capability/role, context-budget, parameter, routing and matched Kestrel/Qwen benchmark campaign using existing evidence rather than repeating tests blindly.

---

## 1. Executive direction

The next campaign should answer a broader question than "which model is best?":

> For a specific task, input size, output requirement, runtime and reliability standard, which model/configuration can perform the role best, and what should the controller do when it cannot?

A model is not assigned a role merely because it is present. It earns a role through repeatable evidence. It may be qualified for one narrow job, remain unqualified for a neighbouring job, or be retired if it offers no useful capability relative to alternatives. A model that fails a complicated task may still succeed when another model decomposes or distils that task into a smaller, precise handoff.

The campaign therefore separates:

1. **Task capability:** what the model can do correctly.
2. **Role capability:** whether it can perform a narrow responsibility repeatedly.
3. **Context and output envelope:** how much input and output it can handle before quality or completion fails.
4. **Runtime capability:** whether the selected engine/backend can load and execute the exact model safely on this machine.
5. **Parameter sensitivity:** whether a controlled setting change improves that role.
6. **Pipeline utility:** whether using the model as a stage improves the final result enough to justify its runtime and complexity.
7. **Controller utility:** whether the system can select, reject, distil, reroute or stop correctly from evidence.

The objective is good output quality, not minimum runtime. Long serial pipelines are acceptable when each additional stage demonstrably improves the deliverable. Extra stages must earn their place; no model is entitled to a role.

The exact batch size, model-role matrix, presets and executor scope are now settled in the linked execution specification v0.2. This document remains a supporting framework for capability, provenance, context and scoring design.

## 2. Existing benchmark evidence to reuse

### 2.1 Older single-model records are already in GitHub

The uploaderworkaround branch contains 75 machine-readable JSON run records dated 2026-12-20 under:

AutomatedUploads/Logs/Benchmarks/StandaloneModel/

Filename-based counts:

| Model | JSON records |
|---|---:|
| Phi-4-mini-instruct | 20 |
| Nemotron-3-Nano-4B | 17 |
| DeepSeek-R1-Distill-Llama-8B-Uncensored | 12 |
| Stheno v3.2 | 12 |
| Gemma 4 26B A4B | 8 |
| Early records with no model identity in filename | 6 |
| **Total** | **75** |

The six unidentified filenames include early chronology and knowledge runs. Their model identity must be recovered from the JSON metadata before those records are included in any model comparison. Do not guess from the sequence or nearby filenames.

The older set covers these existing scene families:

- Chronology: BM-CHRON-001
- NPC knowledge: BM-KNOW-001
- Claim audit and semantic audit: BM-AUDIT-001, BM-SEMANTIC-001
- Planning, causal reasoning, hypotheses and consistency: BM-PLAN-001, BM-CAUSAL-001, BM-HYPOTHESIS-001, BM-CONSISTENCY-001
- Writing, integration, dialogue and revision: BM-WRITE-001, BM-INTEGRATE-001, BM-DIALOGUE-001, BM-REVISION-001
- Adjudication and evidence synthesis: BM-ADJ-001, BM-SYNTH-001

These are evidence assets, not automatically passing results. Reconcile each run's model identity, GGUF identity, scene hash, preset, runtime, effective request parameters, output budget, finish reason, output and provenance. Some earlier manual records do not contain complete per-request metadata. Preserve that limitation.

Related source files:
- AutomatedUploads/Documentation/LOCALAI_BENCHMARK_REVIEW_2026-12-20.txt
- AutomatedUploads/Documentation/Standalone_Specialist_Benchmark_Kit_v0.2.txt
- LocalAI/Config/Benchmarks/Standalone/Registry.json
- LocalAI/Config/Benchmarks/Standalone/Scenes/

The v0.2 specialist kit is particularly relevant to the older Phi/Nemotron chronology and NPC-knowledge comparisons. It explicitly separates launch settings from generation settings, recommends exact request-level logging, and warns that thinking/template state must not be inferred from a screenshot.

### 2.2 Existing tests should not be recreated under new names

The campaign should reuse and, where justified, improve the existing scenes. In particular:

| Capability | Existing evidence/test |
|---|---|
| Clock/event chronology and uncertainty | BM-CHRON-001 |
| NPC knowledge boundaries and player agency | BM-KNOW-001 |
| Claim-by-claim evidence audit | BM-AUDIT-001 |
| Detecting overclaims in a summary | BM-SEMANTIC-001 |
| Safe tool planning | BM-PLAN-001 |
| Causal reasoning and unknowns | BM-CAUSAL-001 |
| Competing explanations | BM-HYPOTHESIS-001 |
| Sequential fact consistency | BM-CONSISTENCY-001 |
| Evidence adjudication and synthesis | BM-ADJ-001, BM-SYNTH-001 |
| Constrained prose and dialogue | BM-WRITE-001, BM-DIALOGUE-001 |
| Integration and revision | BM-INTEGRATE-001, BM-REVISION-001 |

The next campaign adds three missing capabilities: narrow entity tracking, context distillation, and capability-aware routing. These are staged candidates, not active registry entries:

- AutomatedUploads/NextBenchmarkBatch/LocalAI/Config/Benchmarks/Standalone/Scenes/BM-TRACK-001.json
- AutomatedUploads/NextBenchmarkBatch/LocalAI/Config/Benchmarks/Standalone/Scenes/BM-DISTILL-001.json
- AutomatedUploads/NextBenchmarkBatch/LocalAI/Config/Benchmarks/Standalone/Scenes/BM-ROUTE-001.json

All three parse as JSON. They have not been run on the laptop and have no semantic scores yet.

### 2.3 What the older manual review does and does not say

The 2026-12-20 manual review found Nemotron's earlier/default NPC-knowledge output comparatively promising, while still noting clock and knowledge-boundary defects. Phi's chronology output had more serious clock-offset mistakes. That evidence must remain in the record.

The later 80-job replay matrix found repeated Nemotron knowledge schema/knowledge-boundary failures, but those failures do not prove that Nemotron cannot perform a narrower tracking role, a different decomposition, or a role under different settings. Likewise, the earlier promising NPC output does not establish repeatability. We need matched inputs, exact runtime/settings, repeated trials and a clear role contract.

Do not collapse different source versions, prompt revisions, quantizations or thinking/template states into one score.

## 3. Kestrel: preserve two distinct benchmark levels

There are two Kestrel source forms in the repository. They are related, but they are not interchangeable.

### A. Full original scene task

AutomatedUploads/benchmark1.txt and LocalAI/benchmark1.txt are identical (same Git blob SHA eb6e98a96c4675ebbe92c0b49474748fa524893c; 7,923 normalized text characters). The archived Kestrel_Shelf_Benchmark_Original_Source_v0.10.2.txt differs only by a trailing newline.

This is the fuller one-shot scene continuation task: next 450–700 words, three present NPCs, a five-minute scene-time limit, several competing records, source uncertainty, player agency and a natural decision point. It is a useful end-to-end writing/GM quality benchmark. It is more than a simple prose prompt.

The file is a **prompt/source**, not a machine-readable model output. No output corresponding to it was identified in the inspected repository trees.

### B. Shortened council input

AutomatedUploads/Documentation/Benchmarks/Kestrel_Shelf_Benchmark_Council_Input_v0.10.2.txt is 5,682 characters and has Git blob SHA e824228c73aa45dc8a63d714b9e8603f6f0c83b9.

This is the compact input used by the historical council pipeline records. Three December 19–20 pipeline run JSON records use exactly this same input:

- 20261219_073427_572: Gemma council.
- 20261220_075626_771: Gemma + Nemotron chronology + Phi NPC specialists.
- 20261220_080312_634: Gemma output-gated variant.

These runs are valuable historical controls, but not clean quality passes. The Gemma council completed with a final scene below the required word count; the mixed-specialist run completed all stages but its final output failed the output contract; the gated variant stopped at a truncated audit stage.

A separate one-shot output for this exact 5,682-character input has not been located in the inspected repository branches. It may exist in an older conversation or an uninspected historical archive. Do not invent it.

### Matched Kestrel comparisons

Use the shortened 5,682-character council input when comparing against those historical pipeline runs. Either recover the exact original one-shot result or generate a new clearly labelled one-shot control using that exact input, authoritative facts and scoring rubric. The source/input hash must be recorded.

Use the full 7,923-character scene task as a separate end-to-end single-model benchmark and as a later Qwen quality comparison. Do not claim it is a matched reproduction of the council pipeline input.

## 4. New role-focused scenes

### BM-TRACK-001 — one entity, mixed evidence, decoys

Tests whether a model can track one exact identifier through intake, planning, unsigned assignment, unreadable evidence, manifest, a later scan and decoy events for a similar identifier.

The correct result is deliberately narrow: AX-17 was last positively verified at Dock 3 at 08:34 with seal S-72 intact at that time. The later manifest and "probably left" note do not prove departure. AX-71 is a different entity. The current location after 08:34 is unknown.

This is a first-pass one-shot tracking test. It does not yet prove reliable multi-turn tracking. A later sequential version should feed incremental updates and corrections over multiple turns, testing whether the model preserves the same entity, rejects decoys, updates only when evidence warrants it, and never silently overwrites a confirmed state with a claim.

### BM-DISTILL-001 — compact, provenance-preserving handoff

Tests a model's ability to compress a mixed operational context into a strictly bounded handoff while retaining every hard constraint, unresolved issue, source ID, clock caveat and next permitted action.

A good distiller is not merely a fluent summarizer. It must preserve the information another model needs to perform the next task. A shortened packet that loses a constraint, source ID, uncertainty or forbidden action is a failure even if it reads beautifully.

The stand-alone score is necessary but not sufficient. The important paired test is downstream:

1. Give a specialist the full source/context.
2. Give the same specialist the distiller's packet.
3. Run the same specialist task with the same output budget and settings.
4. Compare final task success, source fidelity, constraint preservation, omissions and hallucinations.

This tells us whether the distillation actually helps, rather than merely whether it is compact.

### BM-ROUTE-001 — controller chooses or rejects a route

Tests capability-aware routing and exact token-budget arithmetic using explicitly synthetic model profiles. It is a controller logic test, not a claim about actual LocalAI model capabilities.

Scenario A requires a qualified distiller because the full audit prompt does not fit the qualified auditor's input + output + safety budget. Scenario B fits directly and should not pay for unnecessary distillation. A larger untested model and a retired model are deliberately present as traps.

In the real controller, model claims and qualification records must come from the evidence database. A model's self-reported capability is not authoritative. Deterministic code should do arithmetic, validate profile identity and enforce hard route constraints. A model can help interpret task requirements, but it must not invent capabilities or override a failed fit calculation.

## 5. Capability and role database: what each result must teach the controller

A single overall model score is insufficient. The evidence database should support a capability profile per exact model/runtime/configuration/role tuple.

### Identity and provenance

Record:
- Exact model name, GGUF filename, quantization, file size, modification time and a defensible file fingerprint. Use full SHA-256 when already available or practical; do not repeatedly reread very large models from the external SSD just to decorate every run.
- Runtime engine/build, backend, executable hash, API/model identifier and any model/template/Jinja thinking state. Unknown must remain unknown.
- Machine identity: CPU, GPU, VRAM, RAM, OS/driver, and relevant hardware state.
- Exact launch profile: context allocation, KV/cache, GPU layers/offload, batching, threading and other runtime settings.
- Exact request-level generation settings: temperature, top-p, top-k, min-p, repetition/presence/frequency penalties, seed, output allowance and other applied settings. Screenshots are supporting context, not proof of the actual request payload.
- Scene ID/version/hash, exact input hash, system/user prompt identity, run ID, repetition index, timestamp and source lineage.
- Actual prompt/completion tokens, requested/applied max tokens, finish reason, truncation, parse/format status, output path and raw response reference.

### Independent result dimensions

Record these independently; do not collapse them into a misleading pass/fail:

1. Runtime/load success.
2. Request completion and finish reason.
3. Raw-format compliance and schema validity.
4. Semantic task success against the scene rubric.
5. Factual/source fidelity and correct citation/provenance.
6. Hard-constraint and obligation retention.
7. Uncertainty calibration and resistance to unsupported inference.
8. Repeatability across fresh requests.
9. Context fit, output-budget fit and first observed quality-degradation point.
10. Latency/throughput and resource evidence, where measured.
11. Role-specific failure modes and recovery behaviour.
12. Whether an additional pipeline stage improves the final result.

A schema pass is not semantic success. A completed generation is not a task pass. A PossibleRepeatedLoop warning is not proof of truncation when finish_reason=stop. Preserve the actual evidence.

### Proposed qualification states

- NOT_TESTED: no evidence.
- SCREENING_CANDIDATE: at least one promising result, not repeatably qualified.
- CONDITIONALLY_QUALIFIED: reliable only under a named input size, runtime, role, parameter set and constraints.
- QUALIFIED: repeated passes against the role rubric and reliability threshold for a specified profile.
- NOT_QUALIFIED_FOR_ROLE: evidence currently fails that role; it may still qualify for another role.
- RETIRED: no useful role or unique contribution remains after adequate screening, or the role is better handled by another component with materially higher reliability.

Retirement should be evidence-based, not a reaction to one bad run. A model can be retired from one role while remaining useful elsewhere. Do not force every loaded model into the controller.

## 6. Context, output and task-size qualification

Context-window specification, effective context capacity and quality are different measurements.

### Input/context ladder

Use the exact runtime tokenizer/context-count path where available. Do not infer tokens from characters. For each selected model/runtime, use a controlled ladder that targets several prompt sizes, for example small, medium, large and near the configured runtime envelope. The final levels must be chosen from actual model/runtime capability and memory evidence, not from generic assumptions.

Include sentinel facts/constraints near the beginning, middle and end of the prompt. Add decoy facts and explicit exclusions. Score whether the model preserves:
- early facts,
- late facts,
- middle-of-context facts,
- cross-references,
- hard constraints,
- uncertainty,
- and the correct response format.

A request that technically fits but loses early or middle information is not a context-capacity pass. Record the actual token count, not just configured context size.

### Output-budget ladder

Measure output allowance separately from input size. For a fixed prompt and task, test increasing output caps only where needed. Record requested and applied token limits, completion count and finish reason. This distinguishes:
- prompt not fitting,
- context allocation/safety-margin rejection,
- output allowance exhaustion,
- model stopping early,
- valid compact output,
- and runaway or repetitive output.

Never respond to truncation by silently raising the limit and replacing the original evidence. Create a new explicitly labelled condition.

### Existing Task Scale / Sequential Drift module

The Task Scale / Sequential Drift design already provides a one-shot size ladder and a ten-turn continuity sequence, plus manual refusal calibration. Reuse it where the installed package/runtime identity is confirmed. The v0.1.3 documentation exists in staging, but the exact v0.1.3 package/install state was not confirmed in the previous review; do not assume its features are installed just because the documentation is present.

Its provisional qualification index is not yet an automatic pipeline selector. Keep human semantic review separate from its deterministic checks.

## 7. Parameter experiments

The registered 80-job batch used useful hypotheses, but not every comparison isolated one variable. The next campaign should favour interpretable comparisons:

1. Preserve an exact observed/baseline configuration.
2. Change one sampler parameter or one clearly defined group at a time.
3. Keep runtime launch settings fixed while testing generation parameters.
4. Keep generation parameters fixed while testing context/launch settings.
5. Re-test promising settings on the same task with fresh conversations.
6. Only then test a combined speculative profile, clearly labelled as such.

A parameter configuration is not "best" because it scores well once. It must improve repeatable role success without harming other required dimensions. Thinking/Jinja state must be controlled and verified before making any claim about its effect. If the installed runtime cannot expose/verify it, record the limitation and do not attribute differences to it.

The earlier Stheno CANDIDATE entry deliberately repeated the baseline, so it was not a sampler comparison. This distinction must be preserved in the controller evidence.

## 8. Pipeline and distillation comparison strategy

The campaign should ultimately measure not just individual model scores but whether a multi-stage route improves final task success.

For a chosen role/task:
- **Control A:** one qualified model receives the full source.
- **Control B:** a different qualified model receives the full source, where appropriate.
- **Candidate C:** qualified distiller → qualified specialist.
- **Candidate D:** qualified distiller → specialist → final writer, only if the task requires prose.
- **Candidate E:** deterministic processing plus one model, where the task can be partly solved without generation.

Keep the original task and scoring rubric identical. Change topology first. Keep the full source, output requirements and target final answer contract fixed. The distiller output itself must be scored, and the downstream stage must be tested against it.

Start with one narrow responsibility per stage and no more stages than required. A longer pipeline is allowed if each stage reduces errors or enables a task that otherwise fails. Measure stage success, final success, handoff loss, added tokens, latency, runtime-switch cost and recovery behaviour. A pipeline that adds an extra model but does not improve the final result should not be promoted.

Do not use a textual auditor PASS as proof. Deterministic gates should validate exact IDs, schema, word limits and required fields; human review assesses source accuracy, factual quality and whether the extra stages improved the output.

## 9. Qwen qualification and Kestrel baseline

Qwen 35B is a priority candidate for matched Kestrel evaluation, but its two variants are separate model/runtime tracks:

- Qwen3.6-35B-A3B-UD-Q2_K_XL: RustingStrata/Vulkan and llama.cpp/Vulkan candidates.
- Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS: PolyStrata AMD HIP candidate using a split GGUF and existing PLE path.

The Qwen runtime document explicitly says no live benchmark had yet been run on the user's laptop for that patch. RX 6600M/gfx1032 compatibility is not established by the desktop RX 6600 community report. The KoboldCpp Qwen-35B profile remains pending and disabled. Do not route these variants through KoboldCpp or the current KoboldCpp-only Runtime Manager by assumption.

Recommended Qwen test order after runtime smoke/benchmark qualification:
1. Same small role tests that identify basic structured extraction, tracking, distillation and evidence-audit ability.
2. The full Kestrel scene-continuation prompt (benchmark1.txt) as the end-to-end single-model writing/GM test.
3. The exact 5,682-character council input as the matched Kestrel one-shot control, then compare the same input against simple pipelines.
4. Only then compare Qwen variants or Qwen-containing pipelines, keeping runtime identity and prompt token counts explicit.

The two Qwen variants must not be treated as one interchangeable "Qwen" result. Their tokenizers, runtimes, context allocation and quantizations may differ. Compare final quality on identical source text and rubric, while retaining each runtime's actual token counts and settings.

The current Runtime Manager is KoboldCpp-only. Cross-runtime orchestration for llama.cpp/RustingStrata/PolyStrata is a separate engineering task. Do not conflate semantic benchmark design with runtime switching implementation.

## 10. Batch campaign waves (draft, not committed run counts)

The final wave sizes and exact queues should be estimated after existing logs are reconciled and before any queue is built.

| Wave | Main question | Existing/new evidence |
|---|---|---|
| 0. Evidence reconciliation | What have we already tested, and under what exact conditions? | 75 older JSON records, 80-job 2026-12-24 result set, older manual bundle/review, scene hashes, runtime and request metadata. |
| 1. Role screening | Which available models can pass narrow tasks at baseline? | Existing BM-CHRON/BM-KNOW/BM-AUDIT/BM-PLAN/BM-WRITE etc.; new BM-TRACK and BM-DISTILL. |
| 2. Specialist qualification | Which promising model/settings repeatedly pass a narrow role? | Two or more fresh runs per selected condition, then further repetitions where results disagree. |
| 3. Context and output envelope | What prompt/output sizes preserve reliable quality? | Exact tokenizer counts, sentinel facts, task-size ladder, output-budget ladder, finish reasons. |
| 4. Distillation and route selection | Does distilling rescue a task that does not fit or is too complex? | BM-DISTILL paired full-source vs distilled handoffs; BM-ROUTE plus real controller budget records. |
| 5. Kestrel and pipeline comparison | Does a short pipeline outperform the matched one-shot baseline? | 5,682-character input for historic pipeline matching; full 7,923-character scene as separate end-to-end task. |
| 6. Qwen semantic qualification | Does each Qwen runtime/model perform well on the same role and Kestrel tasks? | Only after exact runtime/engine/model preflight passes on the laptop. |
| 7. Sequential use / real-life tests | Does capability persist through actual multi-turn use? | Task Scale / Sequential Drift, then real RPG/workflow sessions with saved run evidence and incident reports. |

A batch can be large and consecutive. Jobs should remain serial, checkpointed and resumable. A broad run should not be used to hide unresolved source/provenance problems. The campaign should have explicit continue-vs-interrupt rules: a model's poor output, truncation, malformed schema or semantic failure is a result to record and the batch should usually continue; runtime identity changes, inference server failure, evidence persistence failure, queue/hash mismatch or unsafe processor-ceiling transaction are infrastructure stops.

## 11. Proposed controller evidence model

The controller should eventually query evidence using a tuple, not a model name alone:

model artifact + runtime/backend + machine + launch profile + generation profile + role + task/input class + input-token band + output-budget band

The database should return:
- exact tested configuration and source evidence;
- role status and number of repetitions;
- pass rate and failure categories;
- context range actually tested, not vendor maximum alone;
- reliable output budget range and finish-reason behaviour;
- parameter configurations tested and whether factors were isolated;
- runtime compatibility and memory/resource evidence;
- known hard limitations, unknown fields and warnings;
- whether distillation or a different model is required;
- whether the model is conditionally qualified, not qualified for this role, or retired.

If the current qualified specialist cannot accept the prompt plus requested output and safety margin:
1. Route to another qualified specialist that can fit, if one exists.
2. Otherwise select a qualified distiller and construct a provenance-preserving smaller packet.
3. Recount tokens on the distiller output using the next runtime's tokenizer.
4. Route to the best qualified specialist for the reduced input.
5. Verify that all original obligations and hard constraints survived the handoff.
6. If no qualified route exists, stop and report the missing capability rather than silently using an untested larger model.

The controller must distinguish "not tested" from "failed", and "failed under this condition" from "incapable in all conditions".

## 12. Resource and batch operating assumptions

The user reports that temperatures were broadly stable during the 80-run batch and that the GPU remained cool. The user also observed an 80% CPU-performance indicator at the start. The repository does not prove the exact processor-ceiling transaction was applied and restored for the complete run. Carry both facts without converting them into independent telemetry.

For the next long batch:
- Preserve the existing recovery-safe 80% Windows processor maximum-performance ceiling transaction where its use is appropriate; this is a processor power-policy ceiling, not a CPU-utilization cap or a watt/TDP setting.
- Record transaction/journal proof if available; if unavailable, keep the status unknown.
- Keep serial generation, per-job checkpointing, cooldowns and exact queue hashes.
- Continue recording thermal and VRAM values if a validated sensor path exists; missing telemetry should be reported as unavailable, not fabricated.
- Avoid changing OMEN Gaming Hub, BIOS, fan settings, GPU power or unrelated system configuration just to make the benchmark run.

The user is willing to trade runtime for output quality. The campaign should not optimize for throughput at the expense of correctness.

## 13. Acceptance criteria for a campaign-ready batch

Before constructing a real queue:
- Every task has an immutable source version/hash and a clear role rubric.
- Existing tests are reused rather than duplicated.
- New scene IDs do not collide with active registry IDs.
- Model assignments are based on candidates and explicit test hypotheses, not a requirement to test every model on every role.
- Every model/runtime pair has a verified exact artifact and runtime/launch preflight.
- The actual request settings and thinking/template state are captured or explicitly unknown.
- Context size, prompt tokens, output allowance and safety margin are validated independently.
- Repeat conditions and parameter comparisons are interpretable.
- Failure/continue/interrupt rules are explicit.
- The run schema captures enough evidence for future controller decisions.
- No existing queue, registry, installed model, runtime or generation profile is replaced as a side effect of preparing this campaign.

**Current state:** this document and the three new scenes are staged design assets only. No live queue has been created, no model has been loaded, no inference has been run, no active registry has been modified, and no Qwen runtime has been qualified by this campaign.

## Additive project policy confirmation (2026-12-25)

This design document and the exact queue decisions in EXECUTION_CAMPAIGN_SPEC_2026-12-24_v0.2.md remain authoritative for the existing first campaign. The user has again confirmed two persistent principles for later campaigns:

1. **Quality and successful task completion are the objective, not speed.** A slow model or multi-stage pipeline is acceptable when the final work is correct, complete, grounded and reliable. Token rate/time/resource use are feasibility and operational measurements, not a substitute quality score.
2. Suitable campaigns must include a baseline plus a notable set of speculative compound presets that vary multiple related parameters together. Test those bundles first, preserve exact settings/results, and refine promising bundles. One-factor tests may diagnose a bundle; they do not replace the established compound exploration.

The new Qwen-family extension is documented in [QWEN35_CAPABILITY_AND_SPECULATIVE_PRESETS_2026-12-25_v0.2.md](../Documentation/QWEN35_CAPABILITY_AND_SPECULATIVE_PRESETS_2026-12-25_v0.2.md). It preserves the approved base Qwen scenes and adds later role-focused comparisons for writing, reasoning, coding, RPG continuity, tools/RAG and full pipeline utility. It does not authorize semantic Qwen queues before exact runtime/API visible-completion and unload/stop gates pass.
