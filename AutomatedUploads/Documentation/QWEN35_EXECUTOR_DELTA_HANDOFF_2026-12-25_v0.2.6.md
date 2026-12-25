# Qwen-family Executor Delta Handoff v0.2.6

Date: 2026-12-25
Repository: ianbencher-hash/localai
Branch: uploaderworkaround
Supersedes: QWEN35_EXECUTOR_DELTA_HANDOFF_2026-12-25_v0.2.5.md

## Executive state

RustingStrata 1.8.9 is downloaded, hash-verified and passed target RX 6600M/gfx1032 Vulkan preflight. It loaded Qwen3.6 successfully enough to reach the API smoke handler. The first smoke attempt then failed inside LocalAI PowerShell because it assumed the optional response property reasoning_content existed. Option20 successfully unloaded the model and stopped the exact revalidated process. Module v0.2.9 fixes the optional JSON property issue and passed Windows CI. The corrected smoke has not yet been run on target hardware. No Qwen semantic generation is yet qualified.

Latest handoff should be read alongside:
- EXECUTOR_CONTEXT_CAPTURE_2026-12-25_0550_v0.1.md (detailed chat-specific context, all source evidence and outstanding work).
- EXECUTION_CAMPAIGN_SPEC_2026-12-25_v0.3.md (Qwen four-scene order and three later benchmark sets).
- QWEN35_CAPABILITY_AND_SPECULATIVE_PRESETS_2026-12-25_v0.2.md (runtime switching, model support and compound preset strategy).
- QWEN35_INFERENCE_RUNTIME_BENCHMARKS_v0.1.0.txt (append-only historical runtime evidence).

## 1. Target model and runtime identities

Model: Qwen3.6-35B-A3B-UD-Q2_K_XL
Model path: C:\LocalAI\Models\GGUF\Qwen3.6-35B-A3B-UD-Q2_K_XL\Qwen3.6-35B-A3B-UD-Q2_K_XL.gguf
Model SHA-256: 96b9c0af5c77a4ecaabe3983175112b5ece763261c1ece12b2494b692a70dad7

Runtime: RustingStrata 1.8.9 Windows x64, Vulkan
Executable: C:\LocalAI\Applications\Other\RustingStrata\v1.8.9\rustingstrata.exe
Runtime SHA-256: a5947afc4747dee51e3dd86ab2dfbcb212ec3aba84a6e8c799a03814d6ae38a6
Runtime download manifest: C:\LocalAI\Applications\Other\Qwen35RuntimeDownloads.json

v1.8.8 remains installed and preserved as the prior technical baseline. Do not overwrite it.

## 2. Exact target-side v1.8.9 evidence

### Option18: Passed
- 64-bit PowerShell and OS.
- Free physical memory before model hash: 10.48 GiB of15.35 GiB; free virtual18.48 GiB.
- Model hash used an isolated bounded-memory worker, fixed1MiB buffer; 11.45GiB file hashed in13seconds.
- Runtime executable hash completed in~0.29seconds.
- External RustingStrata Vulkan/model preflight exit code0.
- RX6600M/gfx1032 Vulkan preflight Passed; device-coherent memory reported yes.
- Gate: C:\LocalAI\Launcher\State\Qwen36RustingStrata189Gate.json.
- Preflight CLI evidence: C:\LocalAI\Logs\Benchmarks\InferenceRuntimes\2026-12-25\20261225_053142_137_84769499.json.

This was a no-weight-upload/model capability preflight. It did not itself prove text generation.

### Option19: Load reached smoke; controller exception
- Server started at http://127.0.0.1:8081, PID9056.
- Qwen3.6 loaded successfully enough to enter Test-Qwen36SmokeResponse.
- Failure: PowerShell PropertyNotFoundException for missing optional reasoning_content property.
- Fault was at C:\LocalAI\Launcher\Modules\Qwen35Inference\RustingStrataLifecycle.ps1 line833 in v0.2.8.
- Stack trace: Test-Qwen36SmokeResponse -> Start-Qwen36Server -> Start-RustingStrata189Qwen36 -> menu action19.
- No exact content value or finish_reason was successfully recorded. Do not label this a visible generation or smoke pass.
- Active state had SmokeStatus=InProgress, SmokeRepetitions=0, ApiModelId blank.
- RunId 20261225_053234_135_06270cd7.

Classification: controller response-shape bug. It is not a Vulkan/device preflight failure or proof of RustingStrata generation failure.

### Option20: unload/stop passed
- /health status=ok and waiting=0.
- POST /api/unload returned success=true, unloaded=true.
- Ownership was rechecked against PID/executable/model path/port/start time.
- Exact PID9056 was stopped.
- StopPhase=Completed, UnloadStatus=Confirmed.
- ProcessStopMethod=ExactPidForceAfterApiUnload.
- Archive: C:\LocalAI\Launcher\State\Qwen36RustingStrata189Server.json.stopped-20261225_053519.json.
- Logs: C:\LocalAI\Logs\Benchmarks\InferenceRuntimes\2026-12-25\20261225_053234_135_06270cd7.server.stdout.log and matching .server.stderr.log.

Startup resource samples: working set mostly about0.65-1.1GB, peak recorded about7.19GB, private bytes about7.55GB at the last sample, last sample free physical memory about10.45GB. These are startup samples only, not a true full-load/inference peak; CPU/GPU temperature and dedicated VRAM telemetry were unavailable.

## 3. Module v0.2.9

Patch: Get-Qwen36OptionalPropertyValue safely reads optional properties from PSCustomObject and IDictionary response objects. Test-Qwen36SmokeResponse no longer directly dereferences message.content or message.reasoning_content. It treats missing reasoning_content as normal, but still requires exact visible assistant content and finish_reason=stop. Missing visible content, reasoning-only/truncated output, wrong marker, abnormal finish or request error remain failures.

Synthetic regression includes content-only response, dictionary-shaped response, missing visible content, reasoning-only/truncated response, wrong marker and request failure.

Windows CI passed:
- Run: 51728746455
- URL: https://github.com/ianbencher-hash/localai/actions/runs/51728746455
- Parser/regression suite: PASS
- Exact package assembly: PASS
- Artifact upload: PASS
- Artifact ID: 17825827940
- Artifact name: LocalAI_Qwen35Inference_v0.2.9
- Retention expiry: 2027-01-08
- Extracted installer ZIP size: 75,956 bytes
- SHA-256: fb6f7eaf0b661d1acb59a8077769a3ac95796b376dcd8af011a58845fa608664

The package is available to the user at sandbox:/mnt/data/LocalAI_Qwen35Inference_v0.2.9_install.zip. Windows CI uses synthetic API responses. It does not load Qwen on RX6600M or prove target generation.

## 4. Target next steps

1. Run Tools\Qwen35RuntimeKit\Install_Qwen35Inference_v0.2.9.bat; confirm C:\LocalAI and type INSTALL.
2. Restart Start_LocalAI.bat.
3. Confirm no old Qwen server remains active; option20 has already stopped PID9056, but option5 may confirm state/port.
4. Use option19 to rerun the corrected API smoke. Option18 need not be repeated unless the gate has been invalidated, hashes change or environment/device changes.
5. Pass requires three exact visible QWEN36_RUNTIME_OK completions, each finish_reason=stop.
6. On success, use option20 to verify unload and exact owned server stop.
7. On failure, use option20, then preserve the active/stopped state JSON, matching .api-smoke.json and server stdout/stderr. Do not start a semantic benchmark.

Do not run option21 or semantic queues until the corrected smoke passes.

## 5. Qwen4 status and PLE

Exact model: Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS.
First shard is already staged. External PLE remains read-only:
E:\RAG\Qwen4-35B-A3B-ngram-Q8_0.gguf_file
Size: 21,760,487,616 bytes.
SHA-256: 537fac733dd303202d4d13e517fd27eb0726b4e6452a45ae6540fa5db067ba0e.

Preferred first candidate is RustingStrata1.8.9 with --ple and --ple-rows disk. Start technical feasibility at context4096, Q8 KV, four CPU threads, one request slot. Verify exact shard/PLE pair, memory/page behaviour, API identity, visible smoke, unload and stop. No Qwen4 runnable LocalAI lifecycle is yet implemented/exposed. PolyStrata v0.2.20-poly.16 remains a separate experimental candidate; exact gfx1032 support must be verified.

## 6. Runtime architecture decisions

- RustingStrata is preferred for Qwen3.6/Qwen4 and possibly supported smaller Qwen architectures, conditional on exact model validation.
- KoboldCpp remains the established general-purpose runtime for existing models and workflows. Do not remove or reconfigure it.
- llama.cpp is a comparison/fallback; current CLI tests do not qualify its API server.
- RustingStrata supports some small Qwen models (Qwen3-4B, Qwen3.5-2B/9B listed in current docs). Do not assume compatibility for every existing model.
- Gemma4 is documented on a RustingStrata separate greedy-only CPU-attention code path. It cannot take the normal sampler temperature ladder there; consider fixed-decoding role test or a sampling-capable runtime.
- RustingStrata current upstream docs now describe native `--router FILE`: named TOML model sections with model-specific options, one loaded model at a time, and request selection by section alias. `/v1/models` exposes router aliases; POST `/api/load` also switches a model and options; POST `/api/unload` drains active requests; `--prompt-cache DIR` stores separate model caches. This may avoid restarting the server executable between compatible RustingStrata pipeline stages, but does not avoid model/PLE load and memory-transition costs. A dangerous edge case: an unknown model alias can be answered by the currently loaded model. The LocalAI adapter must prevalidate aliases against `/v1/models` and verify the active model identity before relying on routing. Native router mode is documented but not yet implemented or target-qualified in LocalAI.
- Cross-engine switching needs independent runtime adapters. The orchestrator changes only future stages after completed stage feedback; never mutate an active generation.

- Current upstream RustingStrata matched benchmarks on its RTX3060/32GB reference machine show Qwen3.6 Q2 around113-118 tok/s decode versus llama.cpp around68, and Qwen4 Q5 around67.5 versus43.9 without MTP. These are same-GGUF/prompt/greedy comparisons but not this RX6600M target. Qwen3.6 greedy top-1 agreement with llama.cpp was 98-99%; mismatches were near-ties attributed partly to adaptive expert placement, while MTP on/off gave identical greedy tokens in one test. These results support a matched local RustingStrata/llama-server comparison, not a target-side winner or evidence that slower token emission improves output.

## 7. Qwen semantic comparison and later three sets

Campaign authority: AutomatedUploads/NextBenchmarkBatch/EXECUTION_CAMPAIGN_SPEC_2026-12-25_v0.3.md.

The first Qwen comparison reuses four existing scenes unchanged for Qwen3.6 and Qwen4: BM-CHRON-001, BM-SYNTH-001, BM-WRITE-001 and BM-SEMANTIC-001. This is a shared cross-role Qwen comparison, not a claim that every older standalone model had the same four scene assignments. The existing standalone registry holds model-specific four-scene sets; preserve those in the later all-model benchmark.

Per qualified Qwen model: baseline first (3 fresh repetitions x4 scenes=12 jobs), then three compound speculative sampler presets (3 reps x4 scenes x3 presets=36 jobs), total48 semantic jobs. Qwen3.6 first; Qwen4 after its own PLE/runtime/API qualification. Initial context4096 and each scene's existing MaxTokens stay fixed within the first sampler comparison. Presets intentionally change multiple related sampler parameters together; refine promising bundles later.

After both Qwen baselines, split the larger programme into:
1. Standalone-model capability and preset set.
2. Multi-model pipeline set.
3. Controller/orchestrator set.

Runtime/offload qualification is separate technical data. Task quality, full obligation coverage, evidence quality, schema/tool correctness, repeatability, pipeline utility and latency/resources are distinct dimensions.

Promote new single-model launcher presets only after repeatable role-specific results and human review. Keep versioned profiles, prior IDs/settings, evidence links and rollback. Never overwrite the active campaign baseline.

## 8. External leads from this chat

SenseNova-Decision-4B is a Qwen3.5-4B-derived multimodal decision model, not an autoregressive text generator. The current official card explicitly lists intent classification, tool routing, evidence selection, content verification, tool-call validation and code-review decisions. It returns bounded structured outputs: choice/probabilities (1-255 candidates), Noul truth probability, ordinal score probabilities, bounding boxes and video temporal intervals. Its choice head always selects one supplied option, so decision tasks must include an explicit 'unknown' or 'none of the above' candidate when the correct answer might not be listed. This makes it a credible later controller/orchestrator-set candidate for bounded routing/selection/judging after deterministic code constructs the legal candidate set. It cannot generate an open-ended task graph, recovery explanation or RPG/final prose, and it evaluates questions independently using shared state.

Q8 GGUF (4.502GB) and Q4 GGUF (2.763GB) were published 2026-12-24; both require a shared F16 vision projector0.672GB even for text-only CLI requests. Official C++ GGUF instructions list NVIDIA CUDA on Windows/Linux or Metal on Apple, not AMD Vulkan. The Q4 card documents a two-file CLI invocation; its run.sh/HTTP launcher at that revision expects one model file, so LocalAI would need a dedicated CLI adapter or supported HTTP mode. Python/Safetensors supports CPU/CUDA/MPS but BF16 weights are about9.1GB before framework overhead. Neither route is qualified on this Windows RX6600M/16GB target. Do not assume CPU-only GGUF works or that it can coexist with Qwen35B in8GB VRAM. Only test it if a viable target runtime path exists and it beats deterministic routing and Qwen3.6 over the same bounded tasks. Keep hard ownership/safety gates deterministic. WCCFTech noted that the game footage was sped up and independent latency/unseen-game tests were unavailable; vendor Decision Index scores are not independent project evidence.

Reddit Qwen4 6GB GTX1660Ti post reports ~30tok/s decode/~250tok/s prefill with patched llama.cpp, preheat/early expert copy, GPU expert cache, MTP and Flash Attention. No copy-ready CLI bundle and no independent matched test. Commenter says RustingStrata was faster on a GTX1660 Super, but OP says they had not tested RustingStrata. Treat as hypotheses, not a direct performance result. RustingStrata docs say MTP can slow when many experts are CPU-side; its documented STRATA_STAGE_EARLY is HIP prefill, not proof of Vulkan decode preheat.

Token-rate question: artificial delay alone has no expected quality effect. Numerical execution path variation can change near-tie tokens. Slow-token experiment remains low priority and controlled.

## 9. Relevant current repository files

- Latest campaign: AutomatedUploads/NextBenchmarkBatch/EXECUTION_CAMPAIGN_SPEC_2026-12-25_v0.3.md
- Capability supplement: AutomatedUploads/Documentation/QWEN35_CAPABILITY_AND_SPECULATIVE_PRESETS_2026-12-25_v0.2.md
- This context capture: AutomatedUploads/Documentation/EXECUTOR_CONTEXT_CAPTURE_2026-12-25_0550_v0.1.md
- Runtime evidence history: AutomatedUploads/Documentation/QWEN35_INFERENCE_RUNTIME_BENCHMARKS_v0.1.0.txt
- Runtime kit guide: AutomatedUploads/Tools/Qwen35RuntimeKit/README_Qwen35_RuntimeKit.txt
- Orchestrator reconciliation: AutomatedUploads/Documentation/ORCHESTRATOR_RECONCILIATION_NOTES_2026-12-24.md
- Standalone model registry: LocalAI/Config/Benchmarks/Standalone/Registry.json
- Later coding scene: LocalAI/Config/Benchmarks/Standalone/Scenes/BM-CODE-001.json

## 10. Outstanding work

1. Install Qwen module v0.2.9 and rerun option19/20 until three visible completions pass.
2. Implement API-based semantic benchmark runner and records for Qwen3.6.
3. Run Qwen3.6 four-scene 48-job battery with baseline + compound preset bundles.
4. Implement separate Qwen4 RustingStrata PLE-disk lifecycle and smoke/recovery tests.
5. Run same four-scene 48-job Qwen4 battery after qualification.
6. Implement the three separate all-model standalone, pipeline and orchestrator benchmark sets.
7. Design and qualify generic runtime adapters and investigate RustingStrata dynamic /api/load switching only after fixed Qwen lifecycle is reliable.
8. Consider SenseNova only if a clear discrete action/ranking validation gap exists.
9. Evaluate Gemma only in supported decoding mode; preserve model-specific role evidence.
10. Promote single-model launcher defaults only after repeated quality review.
