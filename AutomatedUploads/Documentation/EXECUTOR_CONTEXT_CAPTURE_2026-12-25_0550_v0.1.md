# Executor Context Capture: Qwen Runtime and Benchmark Handoff

Date: 2026-12-25 (local time around 05:50)
Repository: ianbencher-hash/localai
Branch: uploaderworkaround
Purpose: preserve decision context, target evidence, implementation history and next actions from the 2026-12-25 executor conversation. This is a project-memory document, not a user-facing guide and not a replacement for the versioned specs.

## 1. Project intent and operating constraints

LocalAI's goal is a highly capable local assistant system for RPG/GM work, writing, research/RAG, coding, tools, and multi-model pipelines. Quality and complete task success dominate throughput. The user is willing to wait minutes for ordinary RPG rounds and hours for unusually difficult multi-stage responses if the final output is correct, complete and useful. Smaller 8B/9B models are not considered capable enough alone for the broad target; retain them only where they earn narrow specialist roles.

User hardware: HP OMEN 16-n0033dx, Ryzen7 5800H, 16GB RAM, AMD Radeon RX6600M mobile 8GB VRAM / gfx1032 (user reports 110-115W), Windows11 Home, PowerShell5.1. Workspace C:\LocalAI.

Implementation preferences and safety boundaries:
- Windows-first, with clear .bat wrappers and numbered menu actions. Avoid expecting the user to author raw PowerShell/code.
- Only one inference runtime at a time. Do not stop/switch a currently active model except through the owning verified lifecycle. Do not use broad process-name kills.
- Keep KoboldCpp, its install/runtime manager and Open WebUI functioning. Do not uninstall/reconfigure KoboldCpp as part of Qwen runtime work.
- E:\RAG and the Qwen4 PLE are strictly read-only. Never move, copy, rename, replace, rewrite or overwrite files there.
- Do not alter OMEN Gaming Hub, global PATH, unrelated Windows services, drivers or global power plan.
- Sustained benchmark batches should use the project's recovery-safe temporary 80% Windows processor maximum-performance ceiling, restore exact AC/DC values, use four CPU threads and BelowNormal priority. This is not a utilization/TDP cap.
- Manage thermal cycling, fan behaviour, memory/pagefile, VRAM and sustained temperatures; do not add arbitrary long cooldowns without evidence.
- Preserve exact model/runtime identity, hashes, effective flags, serialized request, queue, repetitions, resource samples and errors. Results must be append-only.

## 2. Decisions made in this chat

### Token generation speed
The user asked whether a slower actual token-generation rate could change output by a butterfly-effect-like chain. Conclusion: time delay alone does not make the model reason more carefully or change its distribution. Different execution paths may cause slight token variations through precision/kernels/backend/batching/reduction order/random state/expert placement/cache. That is not a benefit caused by slow token emission. A low-priority controlled study may compare two genuine execution configurations with different sustained decode rates while holding model/prompt/settings/context/seed constant; if other numerical conditions change, causal attribution is not possible. Do not create a standard slow-token preset.

### Runtime strategy
- RustingStrata is the preferred Qwen-family runtime candidate, conditional on exact target API and semantic validation. It is not a separate Windows desktop program, but upstream `serve` hosts a browser chat page by default unless `--no-webui` is set. The current LocalAI launch does not set that flag; after the visible smoke succeeds, verify `http://127.0.0.1:8081/`. LocalAI/Open WebUI can still use the OpenAI-compatible API.
- KoboldCpp stays the established general-purpose launcher/runtime for existing models/workflows; do not replace it.
- llama.cpp stays a separate comparison/fallback, not an automatic replacement. Existing llama-bench CLI tests are not API server qualification.
- PolyStrata stays experimental due unresolved Windows AMD gfx1032 compatibility for this target.
- RustingStrata supports Qwen3/Qwen3.5/Qwen3.6/Qwen4 and some small Qwens (docs list Qwen3-4B, Qwen3.5-2B and Qwen3.5-9B). It does not follow that every old GGUF is supported; verify architecture and exact model. Llama/Stheno, Phi, Nemotron and DeepSeek remain on their proven engines unless individually tested.
- RustingStrata current docs list Gemma4 but it is greedy-only and uses CPU attention; --kv, --chunk, --parallel and --cache-ram have no effect on that path. It can be a fixed-decoding synthesis/adjudication candidate, but a sampler ladder must use an engine that really supports sampling.

### Runtime switching for pipelines
The controller must select role/model/preset based on accumulated evidence for future stages. It may monitor streamed partial output for loops, schema drift, missing obligations and emerging failure, and preserve partial output/checkpoints. It must not hot-swap model/preset during an active generation. Any stop/recovery follows explicit policy at a safe boundary; completed-stage results select only future unstarted stages.

RustingStrata's current API documents POST /api/load, POST /api/unload, /v1/models identity, and per-model prompt-cache files. A future approach may retain one RustingStrata server process and explicitly unload/load different supported models within that server, avoiding process restarts between all-RustingStrata stages. This is not implemented or target-qualified. Test request draining, model identity, load/unload failures, memory cleanup, ownership, prompt-cache compatibility and recovery first. Other engines need separate adapters. Runtime Manager remains KoboldCpp-only today.

The current upstream docs now explicitly describe native `--router FILE` mode: named TOML model sections, one model loaded at a time, model selection by request alias, section-specific options, `POST /api/load` and `/api/unload`, and per-model prompt-cache files with `--prompt-cache DIR`. This is more concrete than a speculative generic API. However, an unknown model alias can be answered by the currently loaded model, so the LocalAI controller must validate all aliases via `/v1/models` and verify the active model identity; HTTP 200 alone is not sufficient. Router mode may reduce server executable restarts between RustingStrata stages, but model load/weight/PLE I/O and memory transitions remain. Test it on target only after fixed Qwen3.6 lifecycle and Qwen4 lifecycle are stable.

Official upstream benchmark tables now report RS > llama.cpp on the reference RTX3060/32GB test for Qwen3.6 Q2 (~113-118 tok/s decode vs ~68) and Qwen4 Q5 (~67.5 vs ~43.9 without MTP). The table uses same machine/GGUF/prompt/greedy and tuned llama flags, but is not the RX6600M target. Qwen3.6 top-1 agreement was 98-99%; disagreements are near-ties attributed partly to adaptive expert placement; MTP on/off produced same greedy tokens in one test. These are useful justification for a local matched RS-vs-llama test, not target claims.

### Benchmark sequence and scope
The user's requested plan is Qwen3.6 first, then Qwen4, then all-model/pipeline/control batches split into three sets. I accepted the order with a guard: correct API lifecycle first, then semantic tasks. The existing standalone registry has model-specific four-scene assignments; it does not have one common four-scene suite for every prior model. For direct Qwen3.6 vs Qwen4 comparison, use the same four already-existing cross-role scenes:
- BM-CHRON-001: source-bounded chronology/uncertainty.
- BM-SYNTH-001: evidence hierarchy/synthesis.
- BM-WRITE-001: constrained writing.
- BM-SEMANTIC-001: semantic/claim adjudication.

The same four scene files stay unchanged for both Qwen models. New BM-CODE-001 is a later coding-role test, not the fourth entry scene.

Initial matched battery per Qwen model: context4096 (subject to Qwen4 memory pilot), each scene's existing MaxTokens cap, baseline first (3 fresh repetitions x4 scenes =12 jobs), then three compound speculative sampler presets (3 fresh reps x4 scenes x3 presets =36 jobs). Total48 semantic generations per Qwen model. Qwen3.6 first. Qwen4 repeats only after its own PLE/runtime/API qualification. Compound sampler sets change multiple related sampler fields together; context/output are held fixed within this initial comparison to avoid confounding.

After both Qwen batteries, implement three separate benchmark sets:
1. Standalone model capability/preset benchmark for retained models using their own evidence-backed scene assignments and model-specific presets plus compound speculative bundles.
2. Multi-model pipeline benchmark for role composition, end-to-end output quality, handoff/provenance/obligation preservation, switch costs, recovery/fallback and comparison with matched standalone tasks.
3. Controller/orchestrator benchmark for task decomposition, evidence-based role/model/preset selection, stage feedback, deterministic failure classification, recovery-council selection, runtime adapters, checkpoint/restart/resume.

Runtime/offload is a distinct technical feasibility track. Keep results separate from semantic quality. Promote better starting presets only after repeatable role-specific evidence and human semantic review. Use versioned model-specific profiles, preserve old IDs/settings and evidence. Update single-model launcher default only after approval; never alter profiles mid-campaign.

## 3. Target-side RustingStrata 1.8.9 test (2026-12-25)

User confirms executable downloaded and SHA-256 verified:
C:\LocalAI\Applications\Other\RustingStrata\v1.8.9\rustingstrata.exe
Download manifest: C:\LocalAI\Applications\Other\Qwen35RuntimeDownloads.json

Version: RustingStrata 1.8.9 Windows x64
SHA-256: a5947afc4747dee51e3dd86ab2dfbcb212ec3aba84a6e8c799a03814d6ae38a6

### Option18 preflight
- 64-bit PowerShell/OS.
- Free RAM before hash 10.48GiB/15.35GiB; free virtual18.48GiB; PowerShell private90.09MiB.
- Exact Qwen3.6 model hash (11.45GiB) via isolated bounded-memory worker in13 sec.
- Exact RustingStrata exe SHA verified (38.27MiB, ~0.29sec).
- External runtime preflight exit0.
- RX6600M Vulkan/model preflight Passed; device-coherent memory yes.
- Gate `C:\LocalAI\Launcher\State\Qwen36RustingStrata189Gate.json`.
- Evidence JSON `C:\LocalAI\Logs\Benchmarks\InferenceRuntimes\2026-12-25\20261225_053142_137_84769499.json`.

### Option19 load and smoke failure
- RustingStrata server started at 127.0.0.1:8081, PID9056.
- Qwen3.6-35B-A3B-UD-Q2_K_XL loaded sufficiently to enter the smoke response handling.
- Controller threw PowerShell PropertyNotFoundException at RustingStrataLifecycle.ps1 line833 because response message lacked optional `reasoning_content`.
- Stack trace: Test-Qwen36SmokeResponse -> Start-Qwen36Server -> Start-RustingStrata189Qwen36 -> menu option19.
- This is a LocalAI controller compatibility bug, not a Vulkan/device/preflight failure. The visible content value had been read before the failing reasoning-content access, but no exact content/finish reason was saved, so do not infer a visible-answer pass.
- State archive is below; SmokeStatus InProgress, 0 repetitions, ApiModelId blank, SmokeRecordPath retained. This is not generation-qualified.

### Option20 stop
- GET /health reported status=ok; waiting=0.
- POST /api/unload returned status=ok, success=true, unloaded=true, waiting=0.
- Controller revalidated PID/executable/model path/port/start time, then stopped exact PID9056.
- StopPhase Completed; UnloadStatus Confirmed; `ProcessStopMethod=ExactPidForceAfterApiUnload`.
- Archive: `C:\LocalAI\Launcher\State\Qwen36RustingStrata189Server.json.stopped-20261225_053519.json`.
- Server stdout/stderr: `C:\LocalAI\Logs\Benchmarks\InferenceRuntimes\2026-12-25\20261225_053234_135_06270cd7.server.stdout.log` and `.server.stderr.log`.
- Load-time resource samples show working-set values mostly 0.65-1.1GB, peak up to about 7.19GB, private bytes up to ~7.55GB by last sample; free physical RAM last sample ~10.45GB. Not a clean full-run peak and no CPU/GPU temperature or dedicated VRAM telemetry.

## 4. Qwen module v0.2.9 patch/package

v0.2.8 smoke fix required exact visible QWEN36_RUNTIME_OK content and finish_reason=stop, but assumed reasoning_content existed. The user's 1.8.9 response lacked that optional field.

v0.2.9 changes `RustingStrataLifecycle.ps1` by adding `Get-Qwen36OptionalPropertyValue`, safe for PSCustomObject and IDictionary objects. The smoke classifier now safely handles missing reasoning_content/content, while still requiring exact visible output and normal stop. Regression cases cover content-only response, dictionary-shaped response, missing visible content, reasoning-only/truncated, wrong marker and request errors.

Windows CI run51728746455 passed all steps:
- Windows PowerShell parser and regression suite success.
- Exact v0.2.9 payload assembly success.
- Artifact upload success.
- Run: https://github.com/ianbencher-hash/localai/actions/runs/51728746455
- Artifact ID17825827940, `LocalAI_Qwen35Inference_v0.2.9`, expires2027-01-08.
- Extracted installer ZIP size75,956 bytes, SHA-256 `fb6f7eaf0b661d1acb59a8077769a3ac95796b376dcd8af011a58845fa608664`.
- Local download: `/mnt/data/LocalAI_Qwen35Inference_v0.2.9_install.zip`.

Next target step: run `Tools\Qwen35RuntimeKit\Install_Qwen35Inference_v0.2.9.bat`, restart Start_LocalAI.bat, confirm the old Qwen3.6 server is stopped (option20 did so; option5 status can check), then option19. Option18 need not be repeated unless gate invalidated/model/runtime hashes change. After successful exact visible smoke, use option20 to verify unload/stop. If smoke fails, use option20 and preserve new state, API smoke JSON and server stdout/stderr. No semantic batch until three visible completions pass.

## 5. Earlier lifecycle evidence and pitfalls

Prior RustingStrata1.8.8 run demonstrated `/health` ready, `/v1/models` expected API model ID, successful explicit `/api/unload`, ownership recheck, exact PID stop. Its old 3-call API smoke was falsely marked Passed because it accepted `reasoning_content` even when `message.content` was empty and `finish_reason=length` at max_tokens48. This is why transport success, model identity, visible generation, semantic task success and role utility are separate gates.

v0.2.7 fixed unload confirmation; v0.2.8 fixed smoke success criteria; v0.2.9 fixed optional property handling. Preserve this chain in later audit trail.

## 6. External leads reviewed

### SenseNova-Decision-4B
Article: https://wccftech.com/chinas-new-qwen-based-4b-ai-model-can-play-games-without-generating-text-will-run-on-8-gb-gaming-gpus/
Official repo: https://github.com/OpenSenseNova/SenseNova-Decision
Official model card: https://huggingface.co/sensenova/SenseNova-Decision-4B

Qwen3.5-4B-derived multimodal decision model, not a normal autoregressive text generator. The current official model card explicitly lists intent classification, tool routing, evidence selection, content verification, tool-call validation and code-review decisions. It can return a selection among1-255 candidates plus probabilities, Noul true/false probabilities, ordinal scores, bounding boxes and video temporal intervals. This makes it a concrete controller/orchestrator benchmark candidate as a bounded selector/judge after deterministic code constructs an allowed candidate set. It cannot generate an open-ended task graph, recovery explanation, RPG response or final prose; it evaluates questions independently using shared state.

Quantized files released 2026-12-24: Q8 GGUF4.502GB, Q4 GGUF2.763GB. Both require a shared F16 vision projector0.672GB even for text-only CLI requests. Official GGUF path documents NVIDIA CUDA on Windows/Linux or Metal on Apple, not AMD Vulkan. The Q4 card currently documents a two-file CLI invocation; its run.sh/HTTP launcher at that revision expects a single model file, so LocalAI would need a dedicated CLI adapter or a supported HTTP mode. Python/Safetensors supports CPU/CUDA/MPS but the BF16 weight file is about9.1GB before framework/runtime overhead. Neither route has been target-qualified on this Windows RX6600M/16GB system. Do not assume GGUF CPU-only or AMD support until verified. Do not assume it can coexist with Qwen35B in8GB VRAM; the project is serial.

Prototype only if a viable target runtime path exists and it beats deterministic routing and a Qwen3.6 prompt on the same bounded decisions. Keep ownership and hard safety gates deterministic. WCCFTech said gameplay footage was sped up and independent latency/unseen-game tests were not yet available. Treat Decision Index scores as vendor-reported, not independent project evidence.

### Reddit Qwen4 6GB GTX1660Ti report
Post: https://www.reddit.com/r/LowEndLocalAI/comments/1ys5ou1/qwen4_35b_at_30_toks_decode_on_a_6_gb_gtx_1660_ti/

OP claims around30 tok/s decode,250 tok/s prefill at4K on GTX1660Ti6GB, Ryzen5 4600H,16GB RAM, Win11, Qwen4-35B-A3B Heretic v3 IQ3_XXS27GB, patched llama.cpp. Describes early expert copying/preheat for decode+prefill, GPU expert cache, MTP, Flash Attention. No copy-ready CLI flags or fully reproducible command/profile shown. A commenter reports RustingStrata faster on GTX1660 Super, but OP says they had not tested RustingStrata yet. Thus the 30 tok/s result is not an RS measurement. Candidate ideas only; exact help/flag and backend support required before testing.

RustingStrata docs warn MTP needs a compatible MTP head and may slow down when many experts execute on CPU. A documented `STRATA_STAGE_EARLY` path is HIP prefill, not proof of Vulkan decode preheat. No Reddit setting is copied blindly.

## 7. Current GitHub documents and source-of-truth priority

- `AutomatedUploads/NextBenchmarkBatch/EXECUTION_CAMPAIGN_SPEC_2026-12-25_v0.3.md`: newest Qwen four-scene order and three-set plan. Supersedes v0.2 only for the Qwen-specific campaign scope.
- `AutomatedUploads/Documentation/QWEN35_CAPABILITY_AND_SPECULATIVE_PRESETS_2026-12-25_v0.2.md`: detailed runtime/capability/compound preset supplement.
- `AutomatedUploads/Documentation/QWEN35_EXECUTOR_DELTA_HANDOFF_2026-12-25_v0.2.5.md`: latest earlier handoff; needs v0.2.6 update.
- `AutomatedUploads/Documentation/QWEN35_INFERENCE_RUNTIME_BENCHMARKS_v0.1.0.txt`: historical target records, needs 1.8.9 appendix update.
- `AutomatedUploads/Documentation/ORCHESTRATOR_RECONCILIATION_NOTES_2026-12-24.md`: central orchestrator reconciliation doc, must link newest Qwen handoff/spec.
- `AutomatedUploads/Tools/Qwen35RuntimeKit/README_Qwen35_RuntimeKit.txt`: module and target execution notes.
- Existing standalone registry: `LocalAI/Config/Benchmarks/Standalone/Registry.json`; retain its model-specific assignments in later standalone wave.
- New coding scene exists: `LocalAI/Config/Benchmarks/Standalone/Scenes/BM-CODE-001.json`; not in first Qwen four-scene entry wave.

## 8. Work left for next executor

1. Install Qwen module v0.2.9 on target and repeat option19/20; capture complete visible smoke.
2. Implement API-based semantic benchmark runner for Qwen3.6 after smoke. Capture actual serialized request, prompt/output tokens, TTFT, decode speed, total latency, finish_reason, full response, resource samples and provenance. Semantic/manual scoring remains independent of throughput.
3. Execute Qwen3.6 four-scene baseline then three compound presets (48 jobs) serially; preserve results append-only, thermal safeguards and recovery.
4. Implement an independent Qwen4 RustingStrata PLE-disk lifecycle/state record and API smoke. Do not expose a runnable option until exact shard/PLE/path hashes, memory guards, model identity, start/stop/recovery are covered by tests.
5. Run identical four-scene Qwen4 battery only after it passes its own lifecycle.
6. Implement the three separate benchmark sets: standalone, pipelines, orchestrator/controller. Reuse model-specific scene assignments for old models; do not flatten into common Qwen suite.
7. Prototype generic RustingStrata dynamic model loading only after the fixed Qwen lifecycle is stable. Test model switching/host server separation and prompt-cache reuse. Keep actual runtime adapters separate for KoboldCpp/llama.cpp.
8. Consider SenseNova-Decision-4B only as a discrete action/choice validation specialist if a benchmarkable gap appears.
9. Keep Gemma possible but consider its greedy-only RustingStrata path when designing role tests.
10. Update single-model launcher starter presets only after evidence-led promotion. Preserve prior profiles, IDs and rollback.

Do not start broad runs simply because the runtime loads. Generation and output correctness are still the next gate.
