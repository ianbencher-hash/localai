# LocalAI Parameter Follow-up Hypotheses — 2026-12-24

> **Final execution decision:** The role matrix and next-wave parameter plan are now fixed in [EXECUTION_CAMPAIGN_SPEC_2026-12-24_v0.2.md](EXECUTION_CAMPAIGN_SPEC_2026-12-24_v0.2.md). Use that document as the authority for queue scope and exact presets. In particular, DeepSeek is a **reasoning-trace-only** candidate: evaluate the API message `reasoning_content` field, exclude ordinary assistant `content` from scoring, and never pass that ordinary final answer downstream. Missing extracted reasoning is TRACE_UNAVAILABLE, not a reason to substitute another field.


**Status:** Evidence-based follow-up design. These are test hypotheses, not promoted presets.  
**Repository:** `ianbencher-hash/localai`  
**Branch:** `uploaderworkaround`  
**Parent design:** [CAMPAIGN_DESIGN_2026-12-24.md](CAMPAIGN_DESIGN_2026-12-24.md)

## 1. What the December 24 batch actually tested

The completed queue had 80 slots across four models, four role-focused scenes per model and five conditions per scene. Aggregate status was 54 Completed and 26 CompletedWithWarnings, with no failed or interrupted jobs. One completed inference was recovered from a previously saved output; the other 79 were normal. Treat this as 80 completed queue slots, not as proof of 80 fresh successful generations.

Aggregate result by model:

| Model | Completed without warning | Completed with warning |
|---|---:|---:|
| Gemma 4 26B A4B | 15 | 5 |
| Stheno v3.2 | 20 | 0 |
| Nemotron 3 Nano 4B | 10 | 10 |
| Phi-4-mini-instruct | 9 | 11 |
| **Total** | **54** | **26** |

Warning categories: 11 PossibleRepeatedLoop, 8 SchemaFailed, 7 RawFormatNoncompliant.

These are operational/format signals, not semantic scores. The complete December 24 run archive is present in the repository at [StandaloneModel run records](https://github.com/ianbencher-hash/localai/tree/uploaderworkaround/AutomatedUploads/Logs/Benchmarks/StandaloneModel): 80 timestamped JSON records and matching text outputs. An initial search missed the 2026-12-24 filenames because it used the wrong path/date filter; that earlier absence claim was incorrect.

This cross-read retrieved and compared all 32 Speculative-A/Speculative-B outputs (four assigned scenes per model, two conditions each), alongside the existing condition-level human review in `ORCHESTRATOR_RECONCILIATION_NOTES_2026-12-24.md`. This is a qualitative comparison, not a formal numerical semantic score. The useful findings are:

- **Nemotron chronology:** Speculative B (`20261224_004325_701_df793a19`) produced the cleanest seven-event set, kept all corrected estimates null and put the one-time clock comparisons in ordering limits. It passed the deterministic schema. Speculative A (`20261224_004325_694_6a0324d1`) used the invalid certainty value `estimate`, mislabeled clock status and misused a comparison as if it were evidence for the event timeline. This is the clearest A/B distinction in the batch.
- **Gemma synthesis:** Speculative A (`20261224_004326_033_99299601`) incorrectly treats the calibrated primary 9% decline and lower-quality secondary 9–13% range as a substantive conflict. Speculative B (`20261224_004326_039_4285db40`) preserves the primary/secondary quality hierarchy more accurately, though its source list is padded with specialist restatements instead of relying primarily on F1.
- **Gemma semantic audit:** Speculative B (`20261224_004326_089_30696189`) correctly flags the 145.2 L claim as overstated nominal arithmetic; Speculative A (`20261224_004326_083_50cc9d9f`) accepts it. Both catch most other seeded errors but both suggest, too strongly, that lack of door activity points toward remote use rather than merely leaving remote operation possible.
- **Gemma adjudication/audit:** A and B are broadly similar and mostly sensible. B is more cautious about whether the silhouette can be linked to the operator. Both audit variants misuse the `global_limits` field by populating it with claim IDs rather than actual limits.
- **Nemotron knowledge/planning/audit:** Neither speculative setting qualifies those roles. Both knowledge outputs fail the contract: A is malformed JSON; B uses the wrong `player_control` type and crosses evidence boundaries. Both planning outputs have unsupported filesystem/path assumptions; A also contains JSON-breaking comments/missing punctuation. Both audit variants still misclassify absence-of-evidence as contradiction and omit the requested global limits.
- **Phi chronology/knowledge:** Neither A nor B qualifies chronology: they output seven records but replace required witness events with clock-comparison observations; both are Markdown-fenced despite JSON-only instructions. Both knowledge outputs cross-contaminate who knows what; A also gives Tamsin C-1/R-1 despite her explicitly not seeing them, while B transfers Mara's impact to Rin and spreads inaccessible evidence across characters.
- **Phi audit/semantic audit:** Speculative A is more complete on the claim-audit output, though it still misclassifies some claims and wraps JSON in Markdown. Speculative B has a missing evidence quote for C7. On the semantic audit, B catches the false player-suspicion claim that A contradictorily labels supported, but both miss the distinction between nominal arithmetic and measured delivery.
- **Stheno:** The aggressive A profile did not fix grounding or task-contract failures. On BM-WRITE, A returned 406 words vs B's 346, both below the 450-word minimum. On BM-INTEGRATE, A returned 323 words vs B's 256, but both disclosed sensor information the resident/technician was not established to know. On BM-DIALOGUE, A returned 194 words and failed the 250-word minimum; B returned 273 and met length but did not establish overall correctness. On BM-REVISION, A returned 117 words and B 159, both above the 100-word maximum. Higher temperature did not create a repeatable improvement.

**Interpretation:** there are useful task-specific differences, especially Nemotron chronology and Gemma source hierarchy, but no global A or B winner. The A condition changes both sampler and context (6144); B changes sampler and context (3072). Most prompts fit within 3072 tokens, but context remains a changed factor and runtime allocation condition. Treat these as compound candidate profiles, not isolated temperature tests. None of the queue's aggregate warning counts can be attributed to one speculative preset without reading its exact run record.

The user's observation was that temperatures remained broadly stable and the GPU stayed cool during the batch. The repository did not contain validated per-job temperature/VRAM telemetry. The 80% Windows processor maximum-performance ceiling was reportedly visible at startup, but exact transaction application/restoration across the whole run remains unverified. Preserve these as operator observations, not instrumented measurements.

## 2. Exact December 24 Speculative A/B values

The repair source records that the values below were captured from the actual KoboldCpp API Request payloads during successful preflight on 2026-12-23, PreflightId `20261223_165918_045_b7a6101f`. This proves the values prepared/applied by that preflight, not that they are optimal.

| Model | Speculative A: exploratory | Speculative B: conservative |
|---|---|---|
| Phi-4-mini-instruct | temp 1.2, top_p 0.98, top_k 40, rep_pen 1.0, presence 1.0 | temp 0.2, top_p 0.9, top_k 20, rep_pen 1.0, presence 0.5 |
| Nemotron-3-Nano-4B | temp 1.15, top_p 1.0, top_k 40, rep_pen 1.0, presence 0.5 | temp 0.3, top_p 0.9, top_k 40, rep_pen 1.05, presence 0.5 |
| Gemma-4-26B-A4B | temp 1.2, top_p 0.98, top_k 80 | temp 0.5, top_p 0.9, top_k 40 |
| Stheno v3.2 | temp 1.35, top_k 60, min_p 0.05, rep_pen 1.05 | temp 0.65, top_k 40, min_p 0.1, rep_pen 1.15 |

### Crucial design confound

The five conditions were not a pure sampler experiment:

- BASELINE: native launch profile and inherited context.
- CANDIDATE: prior best-supported candidate, or an explicit repeat where no distinct candidate existed.
- CONTROLLED-CTX3072: baseline sampler at context 3072.
- SPECULATIVE-A: context 6144 plus the model-specific exploratory sampler.
- SPECULATIVE-B: context 3072 plus the model-specific conservative sampler.

A-versus-baseline changes both context and sampler. B-versus-controlled-context is the cleaner comparison for the sampler at context 3072, provided the actual run records confirm all other launch/request fields stayed fixed. A-versus-B still changes both sampler and context. Do not attribute a difference to temperature alone.

Stheno's CANDIDATE explicitly repeats its baseline. It is not another sampler setting.

## 3. Interpretation of what is interesting so far

- **Gemma:** best current semantic evidence for adjudication/synthesis, with 15/20 aggregate clean completions. Five warnings remain important, but it is the strongest candidate for further structured review. Its official profile baseline is temperature 1.0, top_p 0.95, top_k 64. The registered G3-Temp07 candidate should be compared with that baseline on adjudication, synthesis and audit tasks. Retrieve the exact G3 preset JSON/hash before using it; do not infer all fields from its name.
- **Stheno:** 20/20 aggregate clean completions, but semantic review found material issues in all four tested scene families. This is the clearest example of operational cleanliness not equalling task quality. Its configured author-recommended baseline is temperature 1.12, top_k 50, min_p 0.075, repetition penalty 1.1. An existing analytical-conservative preset at temperature 0.8 changes only temperature and is a more interpretable follow-up than the compound A/B profiles.
- **Nemotron:** 10/20 clean and 10/20 warnings. It remains a narrow chronology/planning candidate, not a general knowledge/audit winner. Earlier manual NPC-knowledge results were promising but imperfect; the later queue's knowledge/audit problems do not retroactively erase the earlier result. A corrected, repeated knowledge-boundary test remains reasonable if it is still a desired role.
- **Phi:** 9/20 clean and 11/20 warnings. Retain only a bounded structured audit/extraction hypothesis, not a general chronology or knowledge role. Its conservative condition is worth a controlled follow-up, but the high exploratory condition has no demonstrated advantage.
- **DeepSeek R1 Distill 8B:** not included in the December 24 four-model batch. Keep its December 20 standalone and earlier pipeline evidence separate. Its most consequential pipeline failures were output-budget exhaustion while exposed reasoning was generated, not proven context-window failures. Do not use sampler changes to paper over a max-output/role-fit problem.

### Raw A/B examples worth opening directly

- [Nemotron chronology A](https://github.com/ianbencher-hash/localai/blob/uploaderworkaround/AutomatedUploads/Logs/Benchmarks/StandaloneModel/20261224_004325_694_6a0324d1_Nemotron-3-Nano-4B_BM-CHRON-001_N3-Speculative-A.json) / [B](https://github.com/ianbencher-hash/localai/blob/uploaderworkaround/AutomatedUploads/Logs/Benchmarks/StandaloneModel/20261224_004325_701_df793a19_Nemotron-3-Nano-4B_BM-CHRON-001_N4-Speculative-B.json).
- [Gemma synthesis A](https://github.com/ianbencher-hash/localai/blob/uploaderworkaround/AutomatedUploads/Logs/Benchmarks/StandaloneModel/20261224_004326_033_99299601_Gemma-4-26B-A4B_BM-SYNTH-001_G4-Speculative-A.json) / [B](https://github.com/ianbencher-hash/localai/blob/uploaderworkaround/AutomatedUploads/Logs/Benchmarks/StandaloneModel/20261224_004326_039_4285db40_Gemma-4-26B-A4B_BM-SYNTH-001_G5-Speculative-B.json).
- [Gemma semantic audit A](https://github.com/ianbencher-hash/localai/blob/uploaderworkaround/AutomatedUploads/Logs/Benchmarks/StandaloneModel/20261224_004326_083_50cc9d9f_Gemma-4-26B-A4B_BM-SEMANTIC-001_G4-Speculative-A.json) / [B](https://github.com/ianbencher-hash/localai/blob/uploaderworkaround/AutomatedUploads/Logs/Benchmarks/StandaloneModel/20261224_004326_089_30696189_Gemma-4-26B-A4B_BM-SEMANTIC-001_G5-Speculative-B.json).
- [Stheno writing A](https://github.com/ianbencher-hash/localai/blob/uploaderworkaround/AutomatedUploads/Logs/Benchmarks/StandaloneModel/20261224_004326_164_968042bc_L3-8B-Stheno-v3_2_BM-WRITE-001_S3-Speculative-A.json) / [B](https://github.com/ianbencher-hash/localai/blob/uploaderworkaround/AutomatedUploads/Logs/Benchmarks/StandaloneModel/20261224_004326_188_22bba627_L3-8B-Stheno-v3_2_BM-WRITE-001_S4-Speculative-B.json).

## 4. Role-specific follow-up by model

### Gemma 4 26B A4B

**Retain as the leading evidence-adjudication/synthesis candidate**, subject to further semantic review.

First compare exact baseline `Balanced` (1.0 / 0.95 / 64) with the registered `G3-Temp07` candidate on BM-ADJ-001, BM-SYNTH-001 and BM-AUDIT-001. Confirm the candidate's exact profile values and hashes from the installed/staged preset before queue construction.

The raw December 24 comparison gives B a modest edge on source hierarchy: B handled the calibrated-primary versus lower-quality-secondary distinction better on BM-SYNTH-001 and correctly treated nominal 145.2 L as not equivalent to measured delivery on BM-SEMANTIC-001. A and B were otherwise broadly similar on adjudication/audit, and both retained an inference-control weakness about remote operation. Next run a matched context-3072 series on BM-SYNTH-001 and BM-SEMANTIC-001, with all non-temperature fields pinned, comparing the official temperature 1.0 baseline with 0.5 and 1.2. Only then isolate top_p/top_k. Keep G3-Temp07 as a separate existing candidate after verifying its exact payload. The compound B result is worth retesting, but it does not establish that low temperature caused the improvement.

### Nemotron 3 Nano 4B

**Keep the narrow chronology candidate alive; do not treat planning as qualified.** The official reasoning profile is temperature 1.0, top_p 1.0. The older corrected specialist kit defines useful controlled comparisons:

- N1: temperature 1.0, top_p 1.0, thinking ON.
- N2: temperature 1.0, top_p 0.95, thinking ON. This isolates top_p against N1.
- N3: same sampler as N1, thinking OFF, only if the loaded KoboldCpp template genuinely supports and records the toggle.
- N4: conservative sampler 0.3 / 0.9 / top_k 40 / rep_pen 1.05 / presence 0.5.

The December 24 chronology comparison is the clearest result in the batch: A (1.15 / 1.0 / top_k 40 / rep 1.0 / presence 0.5) failed the certainty enum and misused clock-comparison evidence; B (0.3 / 0.9 / top_k 40 / rep 1.05 / presence 0.5) passed schema and produced the intended seven-event set with corrected estimates null. B is the same conservative sampler bundle described as N4 in the corrected kit; reuse this result rather than scheduling a duplicate. It is only one plausible sample, so repeat the exact B/N4 bundle at fixed context 3072 before qualification. Then isolate temperature (0.3 vs 1.0 with remaining values fixed) and top_p (0.9 vs 1.0) separately. Both speculative knowledge variants failed the access-boundary contract, both planning variants had major issues, and both audit variants repeated claim-classification errors. Treat chronology as the only current specific success signal.

Prioritize BM-CHRON-001. BM-TRACK-001 is a useful new narrow tracking hypothesis, but remains untested. Keep BM-PLAN-001 as a separate low-priority screen only if tool-plan quality is still strategically important: the observed plan had duplicate keys and inappropriate tool selection, while both speculative plans contained malformed JSON or ungrounded path assumptions. Do not treat planning as a qualified role. Revisit BM-KNOW-001 only after fixing the output-type contract and designing a clean access-boundary rubric; historical NPC knowledge is a narrow, imperfect signal, not a qualification. Do not restore broad NPC/audit qualification from one promising historical sample.

### Phi-4-mini-instruct

**Keep only as a bounded structured audit/extraction candidate.**

The profile's documented starting value is temperature 0.0. The corrected v0.2 specialist kit compares P2 at 0.2 and P3 at 0.4 while holding other samplers fixed. Historical records include a mismatch where P1 was planned at 0.0 but recorded P1 runs were labelled/observed at 0.1; preserve that distinction.

The raw A/B outputs do not show one universally stronger profile. On BM-AUDIT-001, A is more complete in evidence citation, while B leaves C7 without a source ID/quote; both still misclassify some claims. On BM-SEMANTIC-001, B catches the player-agency error that A self-contradictorily labels supported, but both miss the distinction between nominal arithmetic and measured delivery. Both chronology conditions fail the required event identity set, and both knowledge conditions leak evidence across character boundaries. Keep Phi as a bounded audit candidate only. Re-test BM-AUDIT-001 and BM-SEMANTIC-001 at fixed context 3072 using the existing P1 greedy, P2 0.2 and P3 0.4 ladder, then add one high-temperature 1.2 point only if the task gains are repeatable. Pin top_p/top_k/repetition/presence penalties while varying temperature; do not repeat the full compound A/B bundle as if it isolated temperature.

Use BM-AUDIT-001 first. BM-DISTILL-001 is a useful new hypothesis because a bounded, provenance-preserving compression task is materially different from chronology/knowledge extraction. Score the downstream specialist result too; a short handoff that loses source IDs or constraints is a failure. Keep Jinja/thinking state explicitly unknown unless the actual request/template proves it.

### Stheno v3.2

**Do not equate clean execution with writing qualification.** Keep it in the prose candidate pool but retain human scoring against BM-WRITE-001, BM-INTEGRATE-001, BM-DIALOGUE-001 and BM-REVISION-001.

The profile baseline is 1.12 / top_k 50 / min_p 0.075 / rep_pen 1.1. The existing Analytical-Conservative profile at temperature 0.8 changes only temperature and is the best immediate controlled experiment. Test it against the baseline on the same scene and output contract.

December 24 A and B did not solve Stheno's grounding or task-contract problems. A was closer to the word minimum on BM-WRITE (406 vs B's 346 against a 450 minimum) and passed the BM-INTEGRATE 300-word floor (323 vs B's 256), but it still leaked unproven sensor information. B met BM-DIALOGUE's 250-word floor (273 vs A's 194), while both failed BM-REVISION's 100-word maximum (117 and 159). These length differences are task-specific and not a general quality gain. Do not run another broad speculative sampler sweep. The one-factor Analytical-Conservative temperature-0.8 profile remains the more interpretable optional test, but only if a concrete bounded prose-review role is still desired.

### DeepSeek R1 Distill Llama 8B Uncensored

Not in the December 24 four-model batch. Keep the older BM-PLAN/BM-CAUSAL/BM-HYPOTHESIS/BM-CONSISTENCY records separate. The current model profile intentionally keeps all named modes at temperature 0.6 and top_p 0.95. Older standalone records use D0/D1/D2 labels; inspect the actual request payload for each run rather than infer exact settings from the preset name.

The Kestrel chronology specialist and recovery-council failures hit their applied completion caps with `finish_reason=length` while context headroom remained. This is an output-budget/role-fit warning, not a reason to tune temperature or judge the ordinary final answer. The final v0.2 decision is to test DeepSeek's extracted API message `reasoning_content` field as the sole work product, using BM-TRACE-001, the unchanged .6/.95 sampler baseline, 4096 context and a 2000-token output allowance with exact-tokenizer preflight. Score the trace itself for evidence fidelity, uncertainty, useful alternatives, discriminating checks and completeness. Archive assistant `content` for diagnosis only; never score or pass it downstream. If `reasoning_content` is absent, mark TRACE_UNAVAILABLE. Do not replace it with assistant content or regex-extracted `<think>`.

## 5. Pipeline benchmark implications

Pipeline tests have already been run. They have produced valuable operational evidence, but no current evidence establishes a fully quality-passing pipeline winner. See the December 19–20 Kestrel runs in the executor handoff and `PIPELINE_BENCHMARK_REVIEW_v0.15.0.txt`.

Next pipeline work should be a matched, short experiment:
1. One-shot control on the exact 5,682-character council input (recover the historical one-shot artifact, or create a clearly labelled new control).
2. A short distiller → specialist pipeline using the same source and final task/rubric.
3. Score the distiller packet and final specialist result independently.
4. Add a writer only if the required final task is prose and the two-stage path has earned it.

The full 7,923-character original Kestrel scene prompt is a separate end-to-end benchmark, not the same input as the shortened council prompt.

## 6. Queue design rules

- The 80 December 24 JSON records and matching text outputs are already present under `AutomatedUploads/Logs/Benchmarks/StandaloneModel/`. Reuse and re-review them; do not rerun the full matrix to recover files that are already archived. The 32 A/B records were directly compared in this cross-read, but this does not mean all 80 have a formal human semantic score.
- Reuse matching prior runs; do not duplicate them under a new scene or preset ID.
- Separate runtime/launch changes from sampler changes.
- Keep all factors fixed except the one being tested.
- Capture actual request payload, model/GGUF fingerprint, runtime build, prompt tokens, requested/applied output budget, completion tokens, finish reason, Jinja/thinking state, scene/input/preset hashes and raw output.
- Score runtime success, completion, JSON/raw-format validity and semantic correctness independently.
- Use at least three fresh repetitions for a configuration before claiming repeatability; increase repetitions if results disagree.
- Maintain unknown values as unknown. Do not fill gaps from screenshots or preset names.

## 7. Source locations

- [Older standalone JSON/text records](https://github.com/ianbencher-hash/localai/tree/uploaderworkaround/AutomatedUploads/Logs/Benchmarks/StandaloneModel/)
- [December 20 human review](https://github.com/ianbencher-hash/localai/blob/uploaderworkaround/AutomatedUploads/Documentation/LOCALAI_BENCHMARK_REVIEW_2026-12-20.txt)
- [Corrected standalone specialist kit v0.2](https://github.com/ianbencher-hash/localai/blob/uploaderworkaround/AutomatedUploads/Documentation/Standalone_Specialist_Benchmark_Kit_v0.2.txt)
- [Pipeline review v0.15.0](https://github.com/ianbencher-hash/localai/blob/uploaderworkaround/AutomatedUploads/Documentation/PIPELINE_BENCHMARK_REVIEW_v0.15.0.txt)
- [Full Kestrel prompt](https://github.com/ianbencher-hash/localai/blob/uploaderworkaround/AutomatedUploads/benchmark1.txt) and [identical LocalAI copy](https://github.com/ianbencher-hash/localai/blob/uploaderworkaround/LocalAI/benchmark1.txt)
- [Shortened council input](https://github.com/ianbencher-hash/localai/blob/uploaderworkaround/AutomatedUploads/Documentation/Benchmarks/Kestrel_Shelf_Benchmark_Council_Input_v0.10.2.txt)
- [Qwen runtime plan](https://github.com/ianbencher-hash/localai/blob/uploaderworkaround/AutomatedUploads/Documentation/QWEN35_INFERENCE_RUNTIME_BENCHMARKS_v0.1.0.txt)
- [Executor delta handoff](EXECUTOR_DELTA_HANDOFF_2026-12-24.md)

## 2026-12-25 policy reaffirmation: compound speculative presets remain mandatory

The user has explicitly reiterated an established LocalAI benchmark-design decision: suitable benchmark campaigns must not be limited to one-factor-at-a-time sweeps. Include a notable set of deliberately speculative, evidence-informed compound presets that vary several related parameters together. Evaluate those bundles first, preserve every exact result and effective setting, then refine only the bundles that show repeatable task-quality promise.

This is a persistent campaign-design rule, not a new alternative to the approved December 24 queue and not a reason to rewrite already-approved baselines. The existing EXECUTION_CAMPAIGN_SPEC_2026-12-24_v0.2.md remains authoritative for the already-defined first campaign. Its controlled one-factor experiments remain valid within their stated role-scoped questions. Later suitable waves must additionally include compound exploratory profiles.

Required pattern for future campaigns:
1. Keep the evidence-backed baseline unchanged.
2. Add several named speculative bundles with a stated hypothesis and target role.
3. Change multiple related sampler, reasoning-budget, context/output, runtime, cache or offload parameters together where the bundle hypothesis calls for it.
4. Record the exact serialized request, actual effective settings, runtime/build, model hash, context, output budget and resource observations. Mark unsupported or ignored controls explicitly.
5. Compare semantic/task success first. Speed and tokens/sec are diagnostics/feasibility observations, not the quality objective.
6. Repeat promising conditions with fresh requests, then use targeted one-factor follow-up or a small fractional design to identify which changes matter.
7. Preserve unsuccessful bundles as evidence and do not promote speculative settings to defaults without repeatable results.

The Qwen-family implementation is specified in [QWEN35_CAPABILITY_AND_SPECULATIVE_PRESETS_2026-12-25_v0.2.md](../Documentation/QWEN35_CAPABILITY_AND_SPECULATIVE_PRESETS_2026-12-25_v0.2.md). It extends the approved Qwen entry battery with role-focused writing, reasoning, coding, RPG continuity, tools/RAG and compound runtime/offload explorations. It does not replace the existing campaign or authorize semantic runs before the exact Qwen runtime/API path is qualified.

The project's acceptance criterion remains reliable, complete and correct output from the full task or pipeline. Long runs are acceptable when they produce the required result; a short/fast but incomplete or incorrect result fails.
