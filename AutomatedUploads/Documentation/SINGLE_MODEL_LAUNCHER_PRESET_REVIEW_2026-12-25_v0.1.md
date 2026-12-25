# Single-model Launcher Preset Review v0.1

Date: 2026-12-25  
Repository: ianbencher-hash/localai  
Branch: uploaderworkaround  
Decision: **NO_EVIDENCE / KEEP_AS_IS** for every currently active single-model launcher default.

## Evidence reviewed

Source: `AutomatedUploads/Logs/Benchmarks/StandaloneModel/QualificationIndex.json`

The index contains 80 records from the broad December 24 standalone campaign:

| Model | Indexed generations | Conditions | Completion state |
|---|---:|---:|---|
| Gemma 4 26B A4B | 20 | G0, G3, G4, G5, four assigned scenes | 20 stopped normally |
| Phi-4-mini-instruct | 20 | P0, P1, P4, P5, four assigned scenes | 20 stopped normally |
| Nemotron 3 Nano 4B | 20 | N0, N1, N3, N4, four assigned scenes | 20 stopped normally |
| Stheno v3.2 | 20 | S0, S3, S4, four assigned scenes | 20 stopped normally |
| **Total** | **80** |  | **80 stopped normally** |

Across all 80:
- `FinishReason=stop`: 80.
- `WasTruncated=false`: 80.
- `HumanSemanticReview=Pending`: 80.
- `TaskSuccess=NotScored`: 80.
- `QualificationStatus=UNQUALIFIED`: 80.
- `Confidence=INSUFFICIENT_SINGLE_RUN`: all records.
- `TelemetryStatus=Unavailable_TimerFallback`; temperature, CPU/GPU utilization and VRAM fields are null.

These runs establish that the corresponding requests completed without reported truncation. They do **not** establish correctness, semantic task success, preset superiority or model-role qualification. They must not be treated as 80 semantic passes.

The launch contexts included 3072, 4096 and 6144 tokens. Those are recorded experiment conditions, not proof that each scene's exact prompt plus unchanged output cap had a validated fit plan. The new campaign uses per-scene prompt/context fit and does not reuse a single global context assumption.

## Existing installed launcher defaults

The current GenerationProfiles were inspected directly.

| Model | Current default | Current disposition |
|---|---|---|
| Gemma 4 26B A4B | temperature 1.0, top_p 0.95, top_k 64 | Keep official model-card starting point as control; not locally qualified |
| Phi-4-mini-instruct | temperature 0.0 | Keep documented model-card example as control; not a universal vendor rule; thinking/template control remains unverified |
| Nemotron 3 Nano 4B | temperature 1.0, top_p 1.0 for reasoning | Keep reasoning baseline; tool-calling values are separate; exact KoboldCpp thinking/template behaviour remains unverified |
| DeepSeek R1 Distill Llama 8B | temperature 0.6, top_p 0.95 in all modes | Keep common model-specific baseline; new trace-only benchmark does not yet justify sampler tuning |
| Stheno v3.2 | temperature 1.12, top_k 50, min_p 0.075, repetition penalty 1.1 | Keep as the installed baseline; analytical temperature 0.8 remains explicitly Experimental, not a promoted default |
| Ornith 1.5 9B | Installed profile exists, but model is quarantined from active benchmark/pipeline work | Do not change; no new qualification is authorized |
| Qwen3.6 / Qwen4 | No approved KoboldCpp profile/default for these RustingStrata targets | Do not add a KoboldCpp preset from RustingStrata technical evidence |

## Decision

No installed launcher profile or default is changed by the current evidence.

Reasons:
1. All 80 indexed runs remain semantically unscored and unqualified.
2. Each condition has one recorded sample per assigned scene, not three independent task-successful repetitions.
3. Technical completion, finish_reason=stop and absence of truncation are necessary but insufficient.
4. Thinking/template controls are not consistently verified for Phi and Nemotron through the current KoboldCpp path.
5. Existing pipeline definitions refer to preset IDs. Editing their numeric settings in place would silently change established pipeline behaviour.

## What will justify a future update

The v0.5 campaign schedules role-specific tests rather than a repeat of the broad 60-job/all-active-pack queue:

- Gemma: 18 requests for evidence synthesis, four temperatures on BM-SYNTH plus selected-vs-baseline cross-validation on BM-SEMANTIC.
- Phi: 15 requests for bounded claim audit, three temperatures on BM-AUDIT plus selected-vs-baseline cross-validation on BM-SEMANTIC.
- Nemotron: 6 chronology requests comparing the official reasoning baseline to N4; optional six one-factor requests only if N4 repeats and beats baseline.
- DeepSeek: three reasoning_content-only trace requests; no ordinary-final-answer score and no automatic sampler promotion.
- Stheno and Ornith are not included in the immediate legacy batch because the current role evidence does not justify a broad rerun.

A launcher promotion requires at least three fresh independent generations in an exact role/task envelope, manual semantic review, no critical provenance/agency/contract violation, and repeatable improvement over the installed condition.

When justified:
- create a new versioned role-preset ID;
- preserve existing IDs and numeric values byte-for-byte;
- link exact supporting RunIds, prompt/scene hashes, model/runtime identity, applied request settings and review decision;
- only then update the single-model launcher default/selection;
- include backup, rollback and tests in the same package.

Valid outcomes are KEEP_AS_IS, ADD_VERSIONED_ROLE_PRESET, PROMOTE_VERSIONED_DEFAULT or NO_EVIDENCE. For this review, every current profile's outcome is NO_EVIDENCE / KEEP_AS_IS.

## Related authorities

- Campaign and implementation plan: `AutomatedUploads/NextBenchmarkBatch/EXECUTION_CAMPAIGN_SPEC_2026-12-25_v0.5.md`
- Source-level workbench review: `AutomatedUploads/Documentation/STANDALONE_WORKBENCH_IMPLEMENTATION_GAP_REVIEW_v0.1.md`
- Current executor handoff: `AutomatedUploads/Documentation/QWEN35_EXECUTOR_DELTA_HANDOFF_2026-12-25_v0.2.8.md`
- Raw qualification index: `AutomatedUploads/Logs/Benchmarks/StandaloneModel/QualificationIndex.json`
- Manual model review: `AutomatedUploads/Documentation/LOCALAI_BENCHMARK_REVIEW_2026-12-20.txt`
