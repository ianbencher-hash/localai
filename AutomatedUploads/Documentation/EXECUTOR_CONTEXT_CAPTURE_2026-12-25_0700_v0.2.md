# LocalAI Executor Context Capture v0.2

Date: 2026-12-25  
Repository: `ianbencher-hash/localai`  
Branch: `uploaderworkaround`  
Supersedes as current operational snapshot: `EXECUTOR_CONTEXT_CAPTURE_2026-12-25_0550_v0.1.md`

This is a current-state pointer, not a replacement for append-only historical evidence. Read the current handoff and campaign first.

## Authoritative files

1. **Current Qwen executor handoff:** `AutomatedUploads/Documentation/QWEN35_EXECUTOR_DELTA_HANDOFF_2026-12-25_v0.2.7.md`
2. **Current campaign and implementation authority:** `AutomatedUploads/NextBenchmarkBatch/EXECUTION_CAMPAIGN_SPEC_2026-12-25_v0.4.md`
3. **Append-only target runtime evidence:** `AutomatedUploads/Documentation/QWEN35_INFERENCE_RUNTIME_BENCHMARKS_v0.1.0.txt`
4. **Capability, runtime and compound-preset notes:** `AutomatedUploads/Documentation/QWEN35_CAPABILITY_AND_SPECULATIVE_PRESETS_2026-12-25_v0.2.md`
5. **Runtime-kit user guide:** `AutomatedUploads/Tools/Qwen35RuntimeKit/README_Qwen35_RuntimeKit.txt`
6. **Earlier detailed capture:** `AutomatedUploads/Documentation/EXECUTOR_CONTEXT_CAPTURE_2026-12-25_0550_v0.1.md` (historical; use it for background only).

## Current Qwen3.6 target state

Exact model: Qwen3.6-35B-A3B-UD-Q2_K_XL  
Model SHA-256: `96b9c0af5c77a4ecaabe3983175112b5ece763261c1ece12b2494b692a70dad7`

Exact runtime: RustingStrata 1.8.9 Windows x64 / Vulkan  
Runtime SHA-256: `a5947afc4747dee51e3dd86ab2dfbcb212ec3aba84a6e8c799a03814d6ae38a6`  
API: `http://127.0.0.1:8081`

Technical gates passed on 2026-12-25:

- Three API smoke repetitions returned exact visible `QWEN36_RUNTIME_OK`, each with `finish_reason=stop`. RunId `20261225_064253_897_debbbe0a`.
- Model unload returned `success=true`, `unloaded=true`, `waiting=0`; exact owned server PID1224 was revalidated and stopped. StopPhase=Completed.
- Separate CLI benchmark completed with exit code0. RunId `20261225_064539_363_be43aee3`, duration116.83s, context4096, prompt512/2048, decode128, two reps, four threads. Prompt512: prefill44.4 tok/s / decode38.6 (31.5-45.8); prompt2048: prefill71.0 / decode45.6 (43.4-47.8).

The CLI result is an uncalibrated technical sample, not a semantic score or thermal qualification. Runtime-reported expert residency is not dedicated-VRAM telemetry. CPU temperature and dedicated GPU memory were not measured. Full values and resource snapshots are in the append-only runtime evidence file.

**Current next action:** four-scene baseline pilot (one thinking-enabled generation per scene), not the 48-job full queue. No semantic Qwen role has been qualified yet.

## Benchmark design correction: small pilot first, full queue only after review

The first 48-job approach showed that a single unsuitable context choice across every scene/preset can multiply one setup error into up to 48 failed tests. This is a design lesson, not a reason to abandon the four-scene comparison.

For every new model without a useful baseline for the exact model/runtime/task envelope:

1. Run a compact baseline pilot using that model's role-appropriate scenes.
2. For Qwen3.6/Qwen4, use the existing unchanged scenes `BM-CHRON-001`, `BM-SYNTH-001`, `BM-WRITE-001`, `BM-SEMANTIC-001`: one baseline generation each.
3. Determine context independently per scene. Use the exact rendered template/tokenizer; include prompt tokens, the scene's unchanged output cap, required reasoning allowance and runtime reserve. Select the smallest supported context tier that safely fits and is hardware-feasible.
4. Keep that scene's validated context/output cap fixed over its sampler-only presets. Different scenes may use different contexts. If context is server-start-only, group by context and unload/reload only at stage boundaries.
5. Do not silently shrink output caps. Stop a scene before the long queue if no feasible context fits.
6. Review the pilot output and require explicit approval before releasing the long queue.
7. A pilot response may count as baseline repetition1 only if model/runtime hashes, API identity, scene/prompt hashes, template, context, output cap, sampler/thinking settings and runner version match exactly.
8. Pause the affected queue group on overflow, truncation, wrong API identity, unapplied required request parameters or repeatable runtime/transport failure. Save exact request/response and partial evidence.

Full Qwen target remains 48 semantic jobs per model: four scenes × four profiles (baseline plus three compound sampler presets) × three fresh repetitions. If all four pilot responses are exact reusable matches, 44 additional generations remain after approval. Otherwise run the missing baseline repetitions.

**Release policy:** the pilot runner, per-scene context planner, human review gate, strict pilot reuse, complete 48-job runner, context grouping/reload, append-only evidence, recovery/checkpoint, circuit breaker, BAT menu and regression tests must ship together in one patch. Do not make a pilot-only mini-release and then spend days hotfixing the queue into it.

## Browser chat observation

The built-in RustingStrata browser chat did not open automatically. The user opened it manually after a manual model unload, then opened it manually again after a benchmark had automatically unloaded the model. Do not claim that LocalAI starts the browser automatically.

Keep server-process state distinct from model-loaded state. A future integrated UX patch should add an explicit owner-aware **Open Chat Window** action with state checks. It must not launch a browser as a side effect of smoke tests or unattended benchmark jobs. The exact usability of the UI while the server is unloaded/stopped has not yet been conclusively recorded.

## Qwen4 and wider work

Swift Qwen4-35B-A3B-GSQ-RCO IQ3_XXS remains a separate unqualified path. Its Q8_0 PLE at `E:\RAG\Qwen4-35B-A3B-ngram-Q8_0.gguf_file` is read-only. Implement its own RustingStrata 1.8.9 PLE-disk lifecycle, identity/memory gates, smoke, unload and recovery before its pilot. The technical PLE context4096 starting point does not prescribe semantic scene contexts.

After standalone model qualification, keep three benchmark sets distinct:
- standalone capabilities/presets;
- end-to-end multi-model pipelines;
- controller/orchestrator selection, streaming observation, failure classification, recovery and adapters.

Retain model-specific scene assignments for existing models. Do not force all standalone models into the shared Qwen scene set. Do not promote global winners; promote only repeatable model/runtime/role/task/preset combinations after human semantic review.

## Platform and implementation constraints to preserve

- Windows-first and user-facing BAT launchers with clear numbered options; do not require the user to write PowerShell.
- Existing KoboldCpp and Runtime Manager remain unchanged and available for established models.
- Only one inference runtime/model active at a time; use exact owner-aware process lifecycle, no broad process-name kills.
- Preserve append-only run records, exact model/runtime identity, serialized request, applied flags, prompt/output token counts, finish reason, raw output, checkpoints, errors and telemetry provenance.
- Long sustained batches: temporary recovery-safe 80% Windows processor maximum-performance ceiling; restore exact previous AC/DC values; four CPU threads; BelowNormal priority.
- Evaluate thermal cycling as well as peak temperature; no arbitrary long cooldowns in place of workload-aware pacing.
- Do not alter drivers, global PATH, OMEN Gaming Hub, global power plan, unrelated services, or files in `E:\RAG`.

