# Delta Handoff to Existing LocalAI Executor — 2026-12-24

**Purpose:** Give the already-contextualized, previously successful executor only the material established after the December 24 benchmark results and this crossread. This is a delta handoff, not a replacement for the executor's existing project context.

**Repository:** `ianbencher-hash/localai`  
**Evidence/design branch:** `uploaderworkaround`  
**Important:** Do not assume this staging branch is the user's installed workspace or merge the whole `AutomatedUploads/` tree into `main`.

## 1. What changed since the earlier executor handoff

The orchestration/design review has now reconciled the completed December 24 80-slot run at aggregate level, identified its actual model-specific speculative sampler payloads, cross-read the older December 20 standalone corpus, re-read the corrected specialist kit and pipeline reviews, and staged three new benchmark scenes plus a campaign design.

New design assets:

- `AutomatedUploads/NextBenchmarkBatch/CAMPAIGN_DESIGN_2026-12-24.md`
- `AutomatedUploads/NextBenchmarkBatch/README.md`
- `AutomatedUploads/NextBenchmarkBatch/LocalAI/Config/Benchmarks/Standalone/Scenes/BM-TRACK-001.json`
- `AutomatedUploads/NextBenchmarkBatch/LocalAI/Config/Benchmarks/Standalone/Scenes/BM-DISTILL-001.json`
- `AutomatedUploads/NextBenchmarkBatch/LocalAI/Config/Benchmarks/Standalone/Scenes/BM-ROUTE-001.json`
- `AutomatedUploads/NextBenchmarkBatch/PARAMETER_FOLLOWUP_HYPOTHESES_2026-12-24.md`

These three scenes are design candidates only. They are not active registry entries and have not been run.

## 2. Completed December 24 standalone benchmark: what is known

The queue had 80 slots: four models × four assigned scenes × five conditions. Aggregate status was 54 Completed and 26 CompletedWithWarnings; no failed/interrupted jobs. One completed inference was recovered from previously saved output, so do not describe all 80 as guaranteed fresh inferences.

| Model | Clean completion | Completed with warning |
|---|---:|---:|
| Gemma 4 26B A4B | 15 | 5 |
| Stheno v3.2 | 20 | 0 |
| Nemotron 3 Nano 4B | 10 | 10 |
| Phi-4-mini-instruct | 9 | 11 |

Warnings: 11 PossibleRepeatedLoop, 8 SchemaFailed, 7 RawFormatNoncompliant.

The high-level semantic review supports these role hypotheses:
- Gemma: strongest current evidence-adjudication/synthesis candidate.
- Nemotron: narrow chronology/planning candidate; do not generalize to NPC knowledge or audit.
- Phi: bounded structured audit candidate; weaker chronology/knowledge evidence.
- Stheno: clean operationally, but semantic weaknesses appeared in all four tested scene families.
- DeepSeek R1 8B was not part of this four-model 80-slot batch.

**Correction to the first handoff draft:** the complete December 24 per-run archive does exist on this branch. All 80 timestamped JSON run records, with matching text outputs, are under [`AutomatedUploads/Logs/Benchmarks/StandaloneModel/`](https://github.com/ianbencher-hash/localai/tree/uploaderworkaround/AutomatedUploads/Logs/Benchmarks/StandaloneModel). The earlier statement that the records were missing came from an incorrect tree-path/date filter and is withdrawn.

This cross-read directly compared all 32 Speculative-A/Speculative-B outputs. The strongest condition-specific finding is Nemotron chronology: Spec B passed the schema with the correct seven-event set and conservative uncertainty treatment; Spec A failed the certainty enum and misused clock-comparison evidence. Gemma Spec B also handled evidence-source hierarchy and nominal-vs-measured output better than Spec A in synthesis/semantic audit. Neither Phi condition solved chronology; neither Stheno profile fixed grounding/task-contract failures. See `PARAMETER_FOLLOWUP_HYPOTHESES_2026-12-24.md` for per-model details and exact run links.

The full 80-output corpus has not been given a single formal semantic score for every output. The authoritative reconciliation note contains a human review of all 20 Stheno outputs, baseline examples, and selected condition-level failures/successes. Do not convert spot checks into a formal 80-output winner ranking. Do not rerun the full 80 merely to recover files that are already archived.

The user observed broadly stable temperatures and a cool GPU during this run. Do not turn that into unmeasured numeric telemetry. The 80% Windows processor maximum-performance ceiling appeared active at startup per user observation, but a complete apply/restore journal was not proven in the reviewed evidence.

## 3. The speculative settings are now known exactly

The sampler repair source records these actual request values captured during successful preflight (PreflightId `20261223_165918_045_b7a6101f`):

| Model | Speculative A | Speculative B |
|---|---|---|
| Phi | 1.2 / top_p .98 / top_k 40 / rep 1.0 / presence 1.0 | .2 / .9 / 20 / 1.0 / .5 |
| Nemotron | 1.15 / 1.0 / 40 / 1.0 / .5 | .3 / .9 / 40 / 1.05 / .5 |
| Gemma | 1.2 / .98 / 80 | .5 / .9 / 40 |
| Stheno | 1.35 / top_k 60 / min_p .05 / rep 1.05 | .65 / top_k 40 / min_p .1 / rep 1.15 |

These are not proven optimal. Spec A combines context 6144 with exploratory sampling; Spec B combines context 3072 with conservative sampling. A-versus-baseline is confounded by context. B-versus-the 3072 baseline-sampler control is the cleaner sampler comparison if all other fields match. Stheno's candidate condition repeats baseline and is not a sampling comparison.

The 32 A/B outputs have now been directly compared. There are task-specific differences, not a global winner: Nemotron B is the strongest chronology sample; Gemma B is better on primary-versus-secondary evidence hierarchy in synthesis and nominal-versus-measured output in semantic audit; Phi's A/B conditions both fail chronology/knowledge boundaries; Stheno's changes mostly affect length without fixing provenance/task-contract errors. See the dedicated parameter note for run IDs, per-model interpretation and one-factor follow-up recommendations. The A/B comparison remains confounded by both sampler and context changes.

## 4. Existing benchmark assets that the next executor should not overlook

### Older single-model runs and interpretations

- [75 machine-readable JSON records dated 2026-12-20](https://github.com/ianbencher-hash/localai/tree/uploaderworkaround/AutomatedUploads/Logs/Benchmarks/StandaloneModel)
- [Human interpretation, December 20](https://github.com/ianbencher-hash/localai/blob/uploaderworkaround/AutomatedUploads/Documentation/LOCALAI_BENCHMARK_REVIEW_2026-12-20.txt)
- [Corrected task/rubric/source kit v0.2](https://github.com/ianbencher-hash/localai/blob/uploaderworkaround/AutomatedUploads/Documentation/Standalone_Specialist_Benchmark_Kit_v0.2.txt)
- [Full December 24 80-run archive](https://github.com/ianbencher-hash/localai/tree/uploaderworkaround/AutomatedUploads/Logs/Benchmarks/StandaloneModel)
- [December 24 condition-level reconciliation and pipeline analysis](https://github.com/ianbencher-hash/localai/blob/uploaderworkaround/AutomatedUploads/Documentation/ORCHESTRATOR_RECONCILIATION_NOTES_2026-12-24.md)
- [December 24 per-model sampler hypotheses and A/B review](PARAMETER_FOLLOWUP_HYPOTHESES_2026-12-24.md)

Filename counts: Phi 20, Nemotron 17, DeepSeek 12, Stheno 12, Gemma 8 (75 total). The six records whose filenames omit the model name have now been identified from their JSON metadata: four Phi chronology presets (run IDs `20261220_160346_824_93d63688`, `20261220_160346_994_308fb694`, `20261220_160347_032_62683d54`, `20261220_160347_071_7fc03364`), one Phi knowledge run (`20261220_161336_717_5c2386d6`), and one Nemotron knowledge run (`20261220_161336_757_c8701362`). They are already included in the model totals above. Scenes represented: chronology, NPC knowledge, audit, semantic audit, planning, causal reasoning, hypotheses, consistency, adjudication, synthesis, writing, integration, dialogue and revision.

Older manual findings:
- Nemotron's earlier/default NPC knowledge result was the most promising in that specific batch, but it overstated clock synchronization and omitted one Ilya boundary. N1 had a minor clock overclaim; N2 misattributed an event's clock comparison; N3 malformed JSON and had extraction errors.
- Phi P3 chronology made clock correction errors, including applying later offsets backwards, and exceeded the original event cap.
- No reliable universal chronology model was established.
- v0.1 source contradictions (7 required events vs 6-event cap; 10-point rubric vs claimed 20 max) were corrected in v0.2. Do not retroactively grade v0.1 outputs under v0.2.
- Manual runs/screenshots do not contain consistent request-level token counts, finish reasons, timing and sampler payloads. Keep those metadata unknown.

### Pipeline evidence is real, but does not establish a quality-passing pipeline

Review documents:
- [Pipeline review v0.14.1](https://github.com/ianbencher-hash/localai/blob/uploaderworkaround/AutomatedUploads/Documentation/PIPELINE_BENCHMARK_REVIEW_v0.14.1.txt)
- [Pipeline review v0.15.0](https://github.com/ianbencher-hash/localai/blob/uploaderworkaround/AutomatedUploads/Documentation/PIPELINE_BENCHMARK_REVIEW_v0.15.0.txt)
- [Kestrel authoritative facts v0.10.2.4](https://github.com/ianbencher-hash/localai/blob/uploaderworkaround/AutomatedUploads/Documentation/Benchmarks/Kestrel_Shelf_Authoritative_Facts_v0.10.2.4.txt)

Kestrel council runs using the same 5,682-character input:
- `20261219_073427_572`: five stages completed, but final output 262 words vs 450–700; Phi auditor returned only “PASS”.
- `20261220_075626_771`: six stages completed, but final output 759 words vs 450–700 and failed deterministic output gate; Miro watch correction was wrong (the fast watch should put the estimated time earlier, about 02:22, not 02:14).
- `20261220_080312_634`: stopped at truncated Phi audit; only 441 output tokens could be applied from the requested 650.
- Other DeepSeek-first specialist/Kestrel and recovery-council attempts exhausted output caps with `finish_reason=length` while context headroom remained. This is output-budget/role-fit evidence, not demonstrated context-window failure.

The full original Kestrel task is 7,923 normalized characters and asks for a 450–700 word scene continuation. It is not the same input as the shortened 5,682-character council source. The repository did not contain a distinct one-shot result for the exact 5,682-character council input in the inspected branches. Recover it, or create a clearly labelled new one-shot baseline before matched pipeline claims.

The next pipeline research should start small: one-shot full-source control vs a provenance-preserving distiller → specialist route, and only add a writer if the final task needs prose. Score distiller loss and downstream output independently.

## 5. Three new benchmark capabilities staged

- **BM-TRACK-001:** track one exact entity through ambiguous custody, unverified claims and same-prefix decoys. Last confirmed state is deliberately limited; later location remains unknown. This is one-shot only; multi-turn tracking should be a later extension.
- **BM-DISTILL-001:** compress context while preserving hard constraints, source IDs, uncertainty and allowed next action. Pair its output with a downstream full-source control using the same specialist.
- **BM-ROUTE-001:** deterministic/capability-aware route decision test using synthetic fixtures. Must not be mistaken for proof of actual model qualifications.

See the campaign design and individual JSONs for exact rubrics. None is activated or executed.

## 6. Qwen runtime/model track: recommended sequencing

Qwen runtime specs and restrictions are documented in:
- [Inference runtime benchmarks v0.1.0](https://github.com/ianbencher-hash/localai/blob/uploaderworkaround/AutomatedUploads/Documentation/QWEN35_INFERENCE_RUNTIME_BENCHMARKS_v0.1.0.txt)
- [Runtime qualification v0.1](https://github.com/ianbencher-hash/localai/blob/uploaderworkaround/LocalAI/Documentation/QWEN35_RUNTIME_QUALIFICATION_v0.1.txt)

Keep these as two separate model/runtime families:
- Qwen3.6-35B-A3B-UD-Q2_K_XL: RustingStrata 1.8.8 Vulkan first candidate; llama.cpp b13515 pinned comparison; b13604 a separate newer comparison.
- Swift Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS: split GGUF plus explicit external Q8_0 PLE, PolyStrata v0.2.20-poly.16 AMD HIP first qualification candidate. Treat any RustingStrata compatibility probe as a separate experiment.

User hardware is RX 6600M/gfx1032. Compatibility is not established merely because a desktop RX 6600 report exists. The runtime documents are plans, not proof of target-machine installation or successful load. No live Qwen inference on the laptop has been demonstrated by those documents.

**Recommended sequence:**
1. Keep the successful executor's current context and reconcile only the exact new evidence above. Do not restart unrelated earlier implementation.
2. When assigned, implement/verify the Qwen runtime installers and independent engine lifecycle adapters without altering KoboldCpp. The existing Runtime Manager is KoboldCpp-only; do not allow pipeline auto-switching into llama.cpp/RustingStrata/PolyStrata until process identity, health checks, exact model path, stop/unload, crash handling and recovery are equally guarded.
3. Qualify each runtime/model independently: exact files/hash/path, binary hash/version, device capability check, load, short smoke, repeat same prompt three times, capture CPU/RAM/VRAM/paging/temperature where validated, prefill/decode and stability. Failure of a runtime check blocks that model/runtime's semantic queue only.
4. Build Qwen's technical and semantic benchmark packs after the runtime passes. First test short role scenes and structured output; then the full 7,923-char Kestrel task; separately test the exact 5,682-char matched council input.
5. Design one umbrella campaign plan and consolidate queue orchestration only after the runtime adapters and evidence schema are ready. Do not dump unqualified Qwen launches into a monolithic KoboldCpp-only 80/100-slot queue. Keep runtime qualification, standalone role tests, context/output ladders and pipeline comparison as ordered gated waves. This lets the overall campaign be batched without letting one unsupported backend compromise everything else.
6. Return the new source hashes, installed-target validation, runtime evidence and benchmark artifacts to the orchestrator for reconciliation before assigning pipeline qualification.

Do not promote Qwen generation presets based on vendor examples or performance claims. Establish a reproducible local baseline first; tune model-specific samplers only after exact runtime/model/tokenizer identity is established.

## 7. Current scope and safety of this handoff

- This handoff and parameter note add documentation only on `uploaderworkaround`.
- No active LocalAI registry or queue was modified.
- No model, runtime or inference process was started.
- No Qwen model/runtime was installed or qualified in this turn.
- `main` was not changed.
- Existing failed experiments should remain archived; do not delete or rewrite them.
- Keep the user's established operating constraints: Windows-native BAT wrapper for execution, serial long-running work, recovery-safe 80% processor ceiling transaction for substantial benchmark batches, exact prior AC/DC settings restored, and clear separation of facts, tests, claims and unknowns.

## 8. Expected executor return

Return only a bounded handoff update with:
- exact branch/starting commit and modified paths;
- exact file hashes and model/runtime identities;
- tests performed and whether they were static, Windows PowerShell, live inference or human semantic review;
- results and unresolved risks;
- what was not tested;
- rollback/recovery details;
- a concise next-step recommendation.

Do not claim the documentation design itself qualifies a model, runtime, setting or pipeline.


---

## 9. FINAL ORCHESTRATOR EXECUTION DESIGN — v0.2

The open-ended campaign planning in the earlier handoff is now resolved. The authoritative implementation target is [EXECUTION_CAMPAIGN_SPEC_2026-12-24_v0.2.md](EXECUTION_CAMPAIGN_SPEC_2026-12-24_v0.2.md). The executor should implement that specification as written rather than reopen the model/role matrix or ask the user to design presets.

New staged asset:
- [BM-TRACE-001 — extracted reasoning trace](LocalAI/Config/Benchmarks/Standalone/Scenes/BM-TRACE-001.json)

### Role disposition

- **Gemma 4 26B A4B:** primary evidence-adjudication/synthesis candidate. Controlled temperature ladder on BM-SYNTH, then baseline-vs-selected cross-check on BM-SEMANTIC.
- **Nemotron 3 Nano 4B:** chronology only. Repeat exact observed December 24 Spec-B/N4 against its baseline on BM-CHRON. Do not repeat NPC knowledge, audit or planning in this wave.
- **Phi-4-mini-instruct:** bounded structured claim audit only. Temperature-only 0.0/0.2/0.4 ladder on BM-AUDIT, then BM-SEMANTIC cross-check. Do not repeat chronology or NPC knowledge.
- **Stheno v3.2:** no next-wave strict prose/integration queue. Existing results justify withholding qualification for contract-driven writing. Keep as unqualified style use, not global retirement.
- **Ornith:** do not add as the DeepSeek auditor until its independent-audit role earns fresh qualification.
- **DeepSeek R1 8B:** evaluate only the extracted API message `reasoning_content` field. Its ordinary assistant `content` is archived for diagnosis only, excluded from scoring, and prohibited from downstream handoff. Missing `reasoning_content` means TRACE_UNAVAILABLE; do not substitute or regex-extract `<think>`.
- Do not build all-model × all-purpose coverage. Use prior failures to exclude those role combinations.

### Qwen base battery

The Qwen tracks remain separate from KoboldCpp and separate from each other. Complete each exact runtime/model technical gate first. Only a passed pair receives the 3-scene × 3-repetition semantic entry battery: BM-CHRON, BM-SYNTH and BM-WRITE. The specification defines distinct starting request presets for Qwen3.6 and Swift Qwen4, preserves thinking, and identifies unsupported request fields as unapplied rather than silently emulated. No Qwen semantic work before runtime qualification.

### First pipeline hypothesis

Only one small multi-model pipeline is authorized now: **DeepSeek extracted reasoning trace → Gemma independent evidence adjudication**, compared against Gemma receiving the source alone. Use three matched repetitions. Gemma must treat the trace as untrusted leads and verify every point against the original. Do not pass DeepSeek ordinary assistant content. Do not add Ornith, Phi, Stheno or a writer stage. Do not run the candidate pipeline unless Gemma's standalone adjudication role and DeepSeek's extracted trace both pass their gates.

### Execution scope and gates

The v0.2 spec gives exact sampler values, contexts, repetitions, order, runtime gates, score dimensions and conditional follow-ups. Execute as ordered waves, not a single mixed-engine queue. Qwen inference is an independent runtime workstream. The expected maximum is 69 semantic/pipeline slots before a conditional Nemotron one-factor follow-up; actual Qwen slots are conditional on the runtime checks.

This update is a design handoff only. It has not changed the active registry, installed workspace, current queue or `main`; no inference or runtime installation was performed.
