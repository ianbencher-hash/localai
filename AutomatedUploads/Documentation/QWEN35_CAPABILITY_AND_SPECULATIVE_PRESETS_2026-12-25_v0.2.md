# Qwen-family Capability, Runtime and Benchmark Plan v0.2

Date: 2026-12-25
Repository: ianbencher-hash/localai
Branch: uploaderworkaround
Supersedes: QWEN35_CAPABILITY_AND_SPECULATIVE_PRESETS_2026-12-25_v0.1.md

## Objective

LocalAI is intended to be a highly capable system for RPG, writing, research/RAG, coding, tool use and multi-stage work. It is not a token-speed contest and not an attempt to make one small model do everything. Long generation and pipeline runs are acceptable when final output is correct, complete, grounded and useful. The existing 8B/9B models are retained only where they earn narrow specialist roles; they are not expected to be the broad capability ceiling.

Judge models by role, exact model file/quantization, runtime/build, applied generation settings, input/context and output budget. Do not create a global winner.

## Token speed is not a quality control

The time taken to emit a token, by itself, does not improve the next-token distribution. Artificially delaying token output gives the model no extra reasoning and is not an accuracy setting.

Small token differences can arise when the execution path changes: backend, precision, kernels, batch shape, parallel reduction order, random-number state, adaptive expert placement or cache state. Those are numerical/execution-path changes, not a benefit caused by a slower display or stream. RustingStrata's own Qwen3.6 measurements show close greedy top-token decisions can vary with adaptive expert placement; an MTP on/off test produced identical greedy tokens for that tested workload.

A slow-token experiment is low priority and should only be considered later under exact matched model/prompt/seed/settings, with two real execution paths that change decode throughput without changing logical generation parameters. Compare token sequences, semantic scores and repeatability. Without holding backend, precision, seed, batch shape and expert placement stable, do not claim causation. Do not add a normal slow-generation preset.

## Runtime strategy: multiple adapters, not one universal engine

### RustingStrata

RustingStrata 1.8.9 is the preferred Qwen-family runtime candidate. On 2026-12-25, the exact model/runtime hashes and RX 6600M/gfx1032 Vulkan/device-coherent-memory preflight passed. It started and loaded Qwen3.6 far enough to reach the API smoke code. The smoke controller then failed because it dereferenced an optional reasoning_content property absent from the response. The server was explicitly unloaded and the exact owned PID stopped. Thus preflight and load are proven; visible generation is still unproven until the corrected v0.2.9 smoke is rerun.

RustingStrata is not Qwen-only. Its current model documentation lists Qwen3/Qwen3.5/Qwen3.6, Qwen4, and smaller Qwen models including Qwen3-4B, Qwen3.5-2B and Qwen3.5-9B. Published rates are from different hardware and do not predict RX 6600M performance. Exact architecture/file/runtime compatibility must be checked before assigning any existing smaller model to it. It is not a separate Windows desktop application, but `serve` includes a browser-based chat page by default (`--no-webui` disables it). The current LocalAI launch does not pass `--no-webui`, so after the smoke test succeeds we can verify `http://127.0.0.1:8081/`. This is separate from the OpenAI-compatible API consumed by Open WebUI/LocalAI.

Gemma 4 is also listed, but its current model page describes greedy-only decoding and CPU attention; --kv, --chunk, --parallel and --cache-ram have no effect for that code path. Do not schedule a temperature ladder on RustingStrata Gemma expecting those controls to work. It may still be a fixed-decoding synthesis/adjudication candidate, or could be tested in a sampling-capable engine. No role is promoted without local output evidence.

### KoboldCpp

KoboldCpp remains the established general-purpose runtime/launcher for models and pipelines it already supports. Do not uninstall, overwrite or reconfigure it to make RustingStrata universal. Existing Llama/Stheno, Phi, Nemotron and DeepSeek GGUFs stay on their proven engine unless exact architecture-specific RustingStrata testing demonstrates support and practical advantage.

### llama.cpp

llama.cpp remains an independent comparison/fallback. Relative performance depends on architecture, quantization, backend, cache, prompt and offload configuration. The cited Reddit comment that RustingStrata was faster on a GTX1660 Super is not a matched test for this laptop. LocalAI option15's llama-bench CLI is not an API server/lifecycle qualification. There is no matched Qwen3.6 or Qwen4 llama-server comparison on this RX6600M yet.

### Model and runtime switching inside pipelines

Pipeline orchestration must switch only at stage boundaries after the active generation finishes or is explicitly checkpointed and stopped. New evidence from completed stages may change future, unstarted stages. Never silently change the model/preset of an active generation.

RustingStrata's current API documentation describes POST /api/load, POST /api/unload, model discovery at /v1/models, and per-model prompt-cache files under a directory path. This suggests a future design with one long-lived RustingStrata server and explicit model unload/load transitions between supported models, potentially avoiding a full process restart at every stage. It is not implemented or target-qualified in LocalAI. Test model identity, draining, load failure, memory cleanup, prompt-cache compatibility, ownership and recovery before pipeline use.

For stages needing a different engine, implement separate runtime adapters with executable/hash/model identity, process ownership, ports, health, request draining, unload/stop, crash recovery and checkpoint semantics. The current Runtime Manager is KoboldCpp-only. Do not bypass it with process-name kills.

## Qwen3.6 target status and v0.2.9 correction

Model: Qwen3.6-35B-A3B-UD-Q2_K_XL
Model SHA-256: 96b9c0af5c77a4ecaabe3983175112b5ece763261c1ece12b2494b692a70dad7
RustingStrata 1.8.9 path: C:\LocalAI\Applications\Other\RustingStrata\v1.8.9\rustingstrata.exe
Runtime SHA-256: a5947afc4747dee51e3dd86ab2dfbcb212ec3aba84a6e8c799a03814d6ae38a6

Target preflight passed on 2026-12-25. Option19 started server on port8081, PID9056, and Qwen3.6 loaded far enough to enter smoke. The controller crashed on an optional reasoning_content property access. Option20 then received success=true, unloaded=true, waiting=0, revalidated ownership and stopped PID9056. Archive: C:\LocalAI\Launcher\State\Qwen36RustingStrata189Server.json.stopped-20261225_053519.json. This is not a generation pass.

Qwen module v0.2.9 adds safe reads for optional JSON fields on PSCustomObject and IDictionary responses. Synthetic tests cover content-only responses without reasoning_content, dictionary responses, missing visible content, reasoning-only/truncated output, wrong marker and request errors. Windows CI passed. The corrected target smoke still needs to be rerun.

## Qwen4 first feasibility pilot

Model: Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS.
External PLE: E:\RAG\Qwen4-35B-A3B-ngram-Q8_0.gguf_file
PLE size: 21,760,487,616 bytes. SHA-256: 537fac733dd303202d4d13e517fd27eb0726b4e6452a45ae6540fa5db067ba0e.

The PLE is read-only. Never copy, move, rename, overwrite, rewrite or replace any file under E:\RAG. RustingStrata 1.8.9 is the preferred first feasibility candidate because its documentation supports Qwen4 and --ple-rows disk. Start with context4096, Q8 KV, four CPU threads, one request slot, explicit --ple path and disk rows. Verify exact shard/PLE identity, memory/page behaviour, API model identity, visible completion, unload and stop. Do not begin with an 8K context or speculative MTP/offload settings. PolyStrata v0.2.20-poly.16 remains a separate experimental candidate; check exact gfx1032 support.

## First Qwen semantic battery: four existing scenes

Reuse these existing scene files unchanged for both Qwen models:
- BM-CHRON-001: source-bounded chronology and uncertainty.
- BM-SYNTH-001: evidence hierarchy and synthesis.
- BM-WRITE-001: constrained writing.
- BM-SEMANTIC-001: semantic/claim adjudication and verification.

This is a shared cross-role Qwen comparison, not a claim that all older single models used these same four scenes. The existing standalone registry has model-specific assignments for Phi, Nemotron, Gemma, DeepSeek and Stheno. Preserve each model's evidence-supported assignments in the later all-model campaign; do not force every model through the Qwen suite.

Execution order:
1. Complete v0.2.9 target smoke for Qwen3.6: three exact visible completions, each finish_reason=stop, then unload/stop.
2. Run the Qwen3.6 baseline on all four scenes, three fresh repetitions each: 12 jobs.
3. Review baseline task success, completeness, factual grounding, instruction compliance, schema/output integrity and repeatability.
4. Run three compound speculative sampler presets across all four scenes, three fresh repetitions each: 36 jobs.
5. Total per model: 48 semantic generations. Qwen3.6 first. Qwen4 repeats only after its independent PLE/runtime/API qualification.

Initial matched Qwen comparison: context4096 for both models, subject to Qwen4 pilot memory feasibility. Preserve each scene's existing MaxTokens. Record the actual serialized request and mark fields unsupported/unapplied by the runtime.

Qwen3.6 baseline QWEN36-THINK-BASE: temperature1, top_p0.95, top_k20, min_p0, presence_penalty1.5, repetition_penalty1, thinking on/default.

Qwen4 baseline SWIFTQWEN4-THINK-BASE: temperature1, top_p0.95, top_k20, min_p0, presence_penalty0, repetition_penalty1, reasoning_effort high, thinking enabled.

After baseline, run three multi-parameter compound profiles per model: A reasoning-focused, B broader writing, C focused precision/planning/coding. The exact Qwen3.6/Qwen4 sampler-only compound values are defined in the First-wave Qwen compound sampler profiles section below; context/output caps remain fixed per scene during this first sampler comparison. Refine repeatable winners later.

## Three later benchmark sets

1. Standalone-model capability and presets: all retained single models, evidence-supported scenes and roles, model-specific starting presets plus a notable set of compound speculative presets. Preserve historic runs append-only; separate request completion, output validity, semantic task success and role utility.
2. Multi-model pipeline set: role contribution, handoff fidelity, provenance/obligation preservation, end-to-end quality, repeated reliability, stage-switch/load cost, recovery and fallback. Compare complete pipelines with matched standalone results.
3. Controller/orchestrator set: task decomposition, evidence-based role/model/preset selection, live feedback from completed stages, failure diagnosis, recovery-council selection, runtime adapters, checkpoints and resume. It may revise future unstarted stages, never an active generation.

Runtime/offload testing is a distinct technical qualification track feeding these semantic sets. Do not collapse runtime performance and semantic quality into one score.

Starting presets are promoted only after repeatable role-specific evidence and human semantic review. Create versioned model-specific profiles, preserve old IDs/settings and exact evidence/run references. Update single-model launcher defaults only after approval; never promote on one sample or token-speed alone.

## SenseNova-Decision-4B: controller specialist candidate

SenseNova-Decision-4B is a Qwen3.5-4B-derived multimodal decision model with specialized structured-output heads, not a normal autoregressive text generator. The current official model card explicitly lists intent classification, routing requests to tools, evidence selection and content verification. It also demonstrates bounded tool-call validation and code-review decisions. Its task outputs include:
- choice among 1-255 supplied candidates plus probabilities;
- true/false probability for a statement (Noul);
- ordinal score against 1-10 ordered levels;
- bounding boxes and video temporal intervals.

This is more directly relevant to the controller than the news article alone suggested. The useful project experiment is not to replace the orchestrator but to test whether SenseNova can make fast, calibrated bounded decisions after deterministic code (or a generative planner) has built the allowed candidate set. Candidate tasks include selecting a qualified model/role/preset, choosing among permitted tools, ranking retrieved evidence, checking whether a proposed tool call exceeds scope, or scoring a recovery action. It evaluates each question independently using shared state, so several unrelated decisions may be submitted together, but it does not construct their dependencies or an ordered task graph. The controller itself still owns the task graph, evidence registry, hard safety rules, checkpointing and process/runtime actions.

It cannot generate an open-ended plan, write a recovery explanation or produce the final RPG/writing/research response. The architecture evaluates questions independently using shared state; treat it as a selector/judge, not a multi-step planner. It is not a general-purpose replacement for Qwen3.6/Qwen4.

Quantized model files were released on 2026-12-24:
- Q8 GGUF: 4.502 GB.
- Q4 GGUF: 2.763 GB.
- Shared F16 vision projector: 0.672 GB, required by the CLI even for text-only requests.

Important target compatibility/integration gate: the official GGUF page documents NVIDIA CUDA on Windows/Linux or Metal on Apple, not AMD Vulkan. The Q4_K_M file is 2.763GB and shares a 0.672GB F16 projector with Q8. The Q8 card says it is expected to require just over6GB VRAM; that is a vendor estimate, not a target measurement. The Q4 example is documented/tested with an NVIDIA H100 CUDA build. The Python/Safetensors route documents CPU, CUDA or Apple MPS but uses the BF16 checkpoint (~9.11GB weights) and is a separate implementation, not a CPU fallback for the quantized Q4 GGUF. No AMD Vulkan or Q4 CPU path is currently documented/qualified for the target. Further, the current Q4 card uses a two-file CLI invocation; its run.sh/HTTP launcher at that revision expects a single model file. A future integration needs a dedicated SenseNova decision adapter/CLI wrapper or a supported single-file HTTP mode. The quantized GGUF and projector file sizes are not runtime memory usage. Do not assume it can coexist with 35B Qwen in8GB VRAM; the project's serial runtime policy means any future test unloads Qwen first.

Recommendation: include SenseNova only in the later controller/orchestrator benchmark as a separate bounded-decision candidate. Start with the Q4 GGUF only if a verified AMD runtime path is established; the documented C++ GGUF path names NVIDIA CUDA or Apple Metal, not AMD Vulkan. The alternative Python/Safetensors path supports CPU but uses the ~9.1GB BF16 checkpoint and has its own runtime/memory constraints. Use an explicit `unknown`/`none of the above` option because the choice head always selects one supplied candidate. Measure top-choice accuracy, Brier score/log loss or expected calibration error, false-allow rate, evidence-selection quality, latency and memory against deterministic rules and a Qwen3.6 prompt over the same candidate set. Include out-of-distribution and unanswerable cases. Do not integrate it until it beats a simpler control on the intended task.

## Reddit Qwen4 6GB/16GB report

The Reddit post claims Qwen4-35B-A3B Heretic v3 IQ3_XXS around30 tok/s decode and250 tok/s prefill on 4K prompts on a GTX1660Ti6GB laptop, Ryzen5 4600H, 16GB RAM, Windows11. The author describes early expert copying/preheat for decode and prefill, GPU expert cache, MTP and Flash Attention. No exact command-line bundle or directly comparable runtime test is provided. A commenter says RustingStrata was faster on a GTX1660 Super, but the post author explicitly says they had not tried RustingStrata.

Treat the report as a source of hypotheses, not as a ready-made profile or evidence of a RustingStrata result. Possible future questions: expert prefetch, cache budget, Flash Attention support and MTP when the exact GGUF contains an MTP head. RustingStrata docs warn MTP can slow when most experts execute on CPU. STRATA_STAGE_EARLY is currently documented for HIP prefill, not as a proven Vulkan decode-preheat switch. Probe the exact installed --help and supported backend before any test.

## Immediate next step

The target has RustingStrata 1.8.9 installed and hash-verified; option18 preflight passed. The v0.2.9 package is ready and Windows CI passed. Install Install_Qwen35Inference_v0.2.9.bat, restart LocalAI, confirm no server remains active (the prior server was stopped), then use option19. Option18 need not be repeated unless the gate is invalidated or hashes change. On a successful visible smoke, use option20 for unload/stop. On failure, use option20 and preserve smoke/state/server logs. No semantic benchmark until three visible completions pass.

Current four-scene campaign: AutomatedUploads/NextBenchmarkBatch/EXECUTION_CAMPAIGN_SPEC_2026-12-25_v0.3.md.
Chat-specific execution memory: AutomatedUploads/Documentation/EXECUTOR_CONTEXT_CAPTURE_2026-12-25_0545_v0.1.md.
## Upstream and community references reviewed in this chat

RustingStrata upstream:
- Usage, API load/unload, prompt caching, chunk/MTP/cache details: https://github.com/RustingStudio/RustingStrata/blob/main/docs/USAGE.md
- Model architecture/backend/decode support, smaller Qwen variants and Gemma 4 restrictions: https://github.com/RustingStudio/RustingStrata/blob/main/docs/MODELS.md
- Runtime-specific benchmark tables and numerical/throughput comparisons: https://github.com/RustingStudio/RustingStrata/blob/main/docs/BENCHMARKS.md

SenseNova-Decision-4B:
- Official project and request/output formats: https://github.com/OpenSenseNova/SenseNova-Decision
- WCCFTech article (2026-12-23): https://wccftech.com/chinas-new-qwen-based-4b-ai-model-can-play-games-without-generating-text-will-run-on-8-gb-gaming-gpus/

Community runtime hypothesis:
- Reddit Qwen4 35B on GTX1660Ti 6GB / 16GB RAM discussion: https://www.reddit.com/r/LowEndLocalAI/comments/1ys5ou1/qwen4_35b_at_30_toks_decode_on_a_6_gb_gtx_1660_ti/
- The reported ~30 tok/s result was obtained in a patched llama.cpp app; the post author had not yet tested RustingStrata. Treat it as a collection of ideas, not a benchmark result or RustingStrata configuration.
## First-wave Qwen compound sampler profiles (sampler-only bundle)

The initial 48-run battery described in EXECUTION_CAMPAIGN_SPEC_2026-12-25_v0.3.md uses the following exact sampler bundles. These are the first-wave profiles; the context/output values shown in the superseded v0.1 hypothesis document are deliberately not applied here.

Across all four scenes in this first comparison:
- Engine context is fixed at4096, if prompt-fit and memory preflight pass.
- Each scene keeps its existing MaxTokens cap.
- Thinking remains enabled for semantic runs (Qwen3.6 default/on; Qwen4 high/on).
- All other non-sampler request fields stay at baseline.
- Each field must be verified in the serialized request and marked as unsupported/unapplied if the selected engine does not actually apply it.

Qwen3.6:

| Preset | temperature | top_p | top_k | min_p | presence_penalty | repetition_penalty |
|---|---:|---:|---:|---:|---:|---:|
| Q36-SPEC-A-REASONING | 0.70 | 0.95 | 40 | 0.02 | 0.80 | 1.05 |
| Q36-SPEC-B-WRITING | 1.05 | 0.97 | 40 | 0.03 | 0.20 | 1.05 |
| Q36-SPEC-C-FOCUSED | 0.45 | 0.90 | 30 | 0.00 | 0.20 | 1.02 |

Qwen4:

| Preset | temperature | top_p | top_k | min_p | presence_penalty | repetition_penalty |
|---|---:|---:|---:|---:|---:|---:|
| Q4-SPEC-A-REASONING | 0.70 | 0.95 | 40 | 0.02 | 0.00 | 1.05 |
| Q4-SPEC-B-WRITING | 1.05 | 0.97 | 40 | 0.03 | 0.00 | 1.05 |
| Q4-SPEC-C-FOCUSED | 0.45 | 0.90 | 30 | 0.00 | 0.00 | 1.02 |

All bundles preserve thinking. Qwen4 keeps reasoning_effort=high. They change several sampler fields together by design, as requested for exploratory hypotheses. Three fresh repetitions per scene/preset are required. Only repeatably promising bundles enter a later refinement/ablation stage.

Keep context/output-budget/runtime/offload hypotheses separate from this sampler wave. In particular, the v0.1 proposal to combine context8192 and larger output caps with sampler changes is not part of this first battery. Once a sampler profile has been reviewed, context and runtime budget hypotheses can be tested in their own matched set.
## 12. Fresh upstream RustingStrata evidence: router, small models and matched benchmarks (2026-12-25)

### A native single-server model router exists

The current RustingStrata USAGE documentation describes a `--router FILE` server mode. A router TOML file defines multiple named model sections, each with its own model path and runtime options. Only one model is loaded at a time. A chat request whose `model` value names a router section switches to that model, applies the section settings and waits for it to load before answering. The router's models are listed in `/v1/models`. `--router` cannot be combined with `--model` or `--alias`; the router file owns those settings.

`POST /api/load` also accepts a path and model options (context, KV, cache RAM, VRAM margin, MTP, chunk, parallel, device, auto-unload, CPU threads, projector and PLE settings). `POST /api/unload` waits for requests already running to finish before it returns the positive unload response. With an API key configured, model load/unload operations require the admin key.

`--prompt-cache` can take a directory. It stores a separate prompt-cache file for each model path, so switching between models does not automatically discard the other model's cache. A cache is reusable only with the same model layout, KV type and device split. Incompatible files are left untouched.

**Important safety edge case:** the current docs say an unknown model name in a chat request is answered by whichever model is already loaded. A successful HTTP response is therefore not sufficient proof that the intended router section was selected. LocalAI must validate requested aliases against `/v1/models`, use immutable explicit aliases, record the expected active model identity, and verify the returned/active model before dispatching the next dependent stage. Do not let a typo silently route a task to the wrong model.

This native router may remove the need to restart the RustingStrata server executable between all-RustingStrata pipeline stages. It does not remove the model unload/load cost, disk reads, expert staging or memory transition. It still runs only one model at a time. A target experiment should compare server-process restart versus native router switching across Qwen3.6 and a supported smaller Qwen model, then add Qwen4 only after its PLE lifecycle passes. Measure server process uptime, model-switch latency, free RAM/VRAM, prompt-cache hit/miss, page-cache state, request-drain behaviour, exact model identity and recovery after a failed load.

### Architecture support is broader than Qwen35/Qwen4, but not universal

The current RustingStrata model table lists the `qwen3` and `qwen3moe` families, `qwen35`/`qwen35moe` (Qwen3.5 and Qwen3.6), and `qwen4exp` (Qwen4 and Qwen3.8-Flash-Next) as CUDA/Vulkan-capable with sampling. The Qwen examples explicitly include Qwen3.5-2B, Qwen3-4B-Instruct-2507 and Qwen3.5-9B. This creates a credible future option for small Qwen specialist models to run under the same RustingStrata router, if the exact local GGUF architecture and quantization pass preflight.

Do not infer that RustingStrata supports every existing GGUF merely because it supports several smaller Qwens. The model card lists some other architectures separately; for example, MiniCPM5-15B-A2.5B is CUDA-only with no Vulkan implementation, and Gemma4 is a separate greedy-only CPU-attention path. Keep unsupported/unsuitable existing models on KoboldCpp unless exact target evidence justifies a move.

### Official matched Qwen benchmarks support testing RustingStrata, not assuming a target win

RustingStrata's current BENCHMARKS documentation says its entries use the same machine, same GGUF file, same prompt length, greedy decoding and one session; llama.cpp is tuned per model. Its published reference machine is an RTX3060 12GB, Ryzen5 7600X and 32GB RAM, not this OMEN RX6600M/16GB laptop.

Selected published comparisons:
- Qwen3.6-35B-A3B UD-Q2_K_XL, ~4K prompt: RustingStrata decode 118.2 tok/s CUDA / 113.6 Vulkan versus llama.cpp 68.4; prefill ~2,216 / 2,154 versus ~2,236. This is an upstream reference result, not our target result.
- Qwen3.6-35B-A3B UD-Q5_K_M, 4,241-token prompt: RustingStrata 80.5 tok/s versus llama.cpp 64.4.
- Qwen4-35B-A3B UD-Q5_K_M, 8K prompt: RustingStrata 67.5 tok/s versus llama.cpp 43.9 without MTP. In a warm one-client server test with MTP, the best row was 61.1 versus 44.7. Draft counts were not monotonic: two RS drafts were slower than no drafts in one test.

The Qwen3.6 Q2 comparison also reports 98-99% greedy top-1 agreement across engines, with mismatches described as near-ties; adaptive expert placement can change greedy output near those ties. MTP on/off produced identical greedy tokens for that tested workload. This reinforces the distinction: generation speed does not improve an answer by itself, but a changed numerical/execution path can alter a tiny number of borderline tokens.

These reference numbers explain why RustingStrata is worth prioritizing for Qwen-family testing. They do not prove it is faster on an RX6600M, do not establish a quality advantage, and do not substitute for a matched local llama-server test. Our previous local option15 llama-bench run remains a CLI benchmark only.

### Sources

- RustingStrata usage/API/router/prompt-cache documentation: https://github.com/RustingStudio/RustingStrata/blob/main/docs/USAGE.md
- RustingStrata model architecture/backend table: https://github.com/RustingStudio/RustingStrata/blob/main/docs/MODELS.md
- RustingStrata matched engine benchmarks and caveats: https://github.com/RustingStudio/RustingStrata/blob/main/docs/BENCHMARKS.md


## New-model onboarding gate and 48-run protection (2026-12-25)

For a new model without usable baseline evidence for the exact model/runtime/task envelope, do not start the full preset matrix immediately. Use a small role-appropriate baseline pilot, inspect the actual outputs, and release the long queue only after explicit human review. This is a viability gate, not a substitute for the repeated full qualification matrix.

For the Qwen comparison the pilot uses one baseline generation for each existing scene: BM-CHRON-001, BM-SYNTH-001, BM-WRITE-001 and BM-SEMANTIC-001. Other models retain their own evidence-supported scene assignments.

**Choose context per scene, not once for the entire model.** Render the actual request through the exact model chat template and tokenizer, count prompt tokens, include the unchanged scene MaxTokens allowance and runtime reserve, then choose the smallest supported and hardware-feasible context tier that fits. The same scene keeps the same validated context/output cap across sampler-only presets; distinct scenes may use distinct contexts. If context is a server-start option, group by context and reload only at safe stage boundaries. Never silently lower a scene's output allowance. If exact tokenization cannot be obtained, mark the pilot estimate provisional and block the long queue until actual pilot token usage and truncation evidence support the estimate.

An accepted pilot sample can count as baseline repetition1 later only if model/runtime hashes, API identity, scene/prompt hashes, chat template, context, output cap, thinking/reasoning settings, effective sampler request and runner version all match exactly. Otherwise preserve it as pilot-only evidence and run the missing baseline repetition. Under a matching four-scene Qwen pilot, four of the 48 required jobs are reusable and the approved full queue needs 44 additional generations.

A queue circuit breaker pauses the affected model/scene/context group on context overflow, prompt or completion truncation, wrong model identity, missing required request fields or repeatable runtime/transport failure. It must save exact request/response and partial evidence rather than replicate a known fault across all presets.

**The pilot and long queue ship in one patch.** The same release must include pilot runner, per-scene context planner, explicit review gate, strict pilot reuse, complete baseline plus compound preset queue, context grouping/reload, append-only logs, checkpoint/recovery and circuit breaker, BAT interface and regression coverage. Do not release a pilot-only mini-version and hotfix the long queue into it later.

Authoritative implementation design:
`AutomatedUploads/NextBenchmarkBatch/EXECUTION_CAMPAIGN_SPEC_2026-12-25_v0.4.md`.

## Qwen3.6 RustingStrata 1.8.9 target qualification

On 2026-12-25 the exact Qwen3.6 model (SHA-256 `96b9c0af5c77a4ecaabe3983175112b5ece763261c1ece12b2494b692a70dad7`) passed three API smoke repetitions on RustingStrata 1.8.9 Vulkan (runtime SHA-256 `a5947afc4747dee51e3dd86ab2dfbcb212ec3aba84a6e8c799a03814d6ae38a6`). All returned exact visible `QWEN36_RUNTIME_OK` and `finish_reason=stop`. The same run's unload was confirmed and the exact server PID stopped. This qualifies the fixed model/runtime API lifecycle for semantic pilot entry, not semantic task quality or a final role.

Separate uncalibrated CLI runtime sample, context4096, prefill512/2048, decode128, two repetitions, four CPU threads:
- Prompt512: 44.4 tok/s prefill; 38.6 tok/s decode (31.5-45.8).
- Prompt2048: 71.0 tok/s prefill; 45.6 tok/s decode (43.4-47.8).
This is one short runtime performance record, not a semantic score, stable performance claim, memory-peak measurement or thermal qualification. CPU temperature and dedicated VRAM telemetry were unavailable. Full run details are in `QWEN35_INFERENCE_RUNTIME_BENCHMARKS_v0.1.0.txt`; current next action is the four-scene baseline pilot, not the 48-job queue.


## v0.5 integrated campaign: fallback lanes, legacy batch, pipelines and launcher profiles

Current programme authority: `AutomatedUploads/NextBenchmarkBatch/EXECUTION_CAMPAIGN_SPEC_2026-12-25_v0.5.md`.

The full queue must be split into independently eligible core, exploratory preset, scene/context and conditional lanes. A failed preset viability probe holds only that preset; a failed scene/context cell holds only that cell; a shared model/runtime identity or load/unload failure stops dependent work. The unattended runner continues with other approved lanes and records the failure/checkpoint. Repairs create new versioned lanes, never overwrite the failed run. One semantically weak sample is held for review, not automatically rejected; deterministic non-viability may hold immediately.

Qwen uses a seven-request pilot (four per-scene baseline outputs plus compound A/B/C probes on SYNTH/WRITE/SEMANTIC), followed by the complete 48-job matrix only after human review. Exact pilot-to-queue reuse remains subject to the complete identity match. The per-scene context planner and fallback-lane system are one integrated patch with the full long queue.

Legacy-model targeted batch is 42 core requests, up to48 with Nemotron's conditional six-run one-factor follow-up: Gemma18, Phi15, Nemotron6, DeepSeek trace3. Do not simply repeat the former 60-job all-active pack. Stheno/Ornith/Qwen3-VL/Gemma12B are not included without a new evidence-supported role question.

First pipeline pilot covers three scenarios: Gemma Kestrel control vs Phi/Phi specialist candidate; Gemma causal control vs untrusted DeepSeek reasoning-trace-assisted Gemma; Gemma semantic direct control vs Phi-audit-assisted Gemma. Each begins with one matched pair; only routes with real value advance to three independent matched results. Nemotron may challenge chronology only; an eventual mixed Nemotron chronology + Phi knowledge route requires both roles to qualify separately. Do not use the all-Nemotron v0.15.1 variant on chronology evidence alone.

The single-model launcher profile audit is an evidence gate, not an automatic retune. Keep existing IDs and numerical values intact. Add new versioned IDs only when three independent role-specific outputs and human review establish repeatable gain. No update is a valid `NO_EVIDENCE` result. In particular, Qwen technical smoke/throughput cannot justify sampler or launcher-default changes.
